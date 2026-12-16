///|
struct Retry {
  original : @app.WorkItemRef
  reply : @app.WorkItemRef
  count : Int32
  offline_title : String
}

///|
impl @moonspec.World for Retry with fn configure(self, setup) {
  setup.given1("I tracked issue 42 from {string} in this workspace", (
    repo : String,
  ) => {
    assert_eq(repo, "example/calendar")
    assert_true(self.original.to_string().length() > 0)
  })
  setup.given0("the reply was lost after the work item was saved", () => {
    assert_eq(self.offline_title, "Missing reminder")
  })
  setup.when0("I track the same issue again", () => {
    assert_true(self.reply.to_string().length() > 0)
  })
  setup.then0("I receive the original work item", () => {
    assert_eq(self.reply, self.original)
  })
  setup.then0("exactly one work item tracks that issue in this workspace", () => {
    assert_eq(self.count, 1)
  })
}

///|
async test "R1 survives a lost reply, restart and offline inspection" {
  let platform = @server.machine_platform()
  let tmp = @core.FolderPath(
    @fs.realpath(@fs.tmpdir(prefix="work-intake-")),
    platform,
  )
  defer @server.remove_tree(tmp)
  let root = tmp.child("calendar")
  @fs.mkdir(root.to_string())
  let home = @core.BaseFolder::of_env(platform, {
    "MISSION_CONTROL_HOME": tmp.child("home").to_string(),
  }).instance(@app.InstanceName::dev())
  let fixture : @fixture.Fixture = { online: true, node: "I_42", }
  let mut target = None
  let mut saved = None
  @fixture.serve_once(home, fixture, server => {
    let project = server.call(@app.add_project, {
        path: root.to_string(),
        title: Some(@app.ProjectTitle("Calendar")),
        caption: None,
      }).project.id
    guard server.call(@app.list_workspaces, project) is Populated(set) else {
      fail("workspace")
    }
    let ws : @app.WorkspaceRef = { project, workspace: set.default_id(), }
    target = Some(ws)
    fixture.node = "I_changed"
    assert_true(
      server.call(@app.change_intake, {
        target: ws,
        change: Track(@fixture.url, "I_42"),
      })
      is Refused(_),
    )
    fixture.node = "I_42"
    guard server.call(@app.query_intake, {
        target: ws,
        query: Inspect(@fixture.url),
      })
      is Items(preview) else {
      fail("preview")
    }
    assert_true(preview[0].id is None)
    assert_eq(
      server.call(@app.query_intake, { target: ws, query: List, }),
      Items([]),
    )
    guard server.call(@app.change_intake, {
        target: ws,
        change: Track(@fixture.url, preview[0].issue.node_id),
      })
      is Items(items) else {
      fail("track")
    }
    saved = items[0].id
  })
  @fixture.serve_once(home, fixture, server => {
    let ws = target.unwrap()
    guard server.call(@app.change_intake, {
        target: ws,
        change: Track(@fixture.url, "I_42"),
      })
      is Items(retry) else {
      fail("retry")
    }
    fixture.online = false
    guard server.call(@app.query_intake, { target: ws, query: List, })
      is Items(items) else {
      fail("list")
    }
    guard server.call(@app.query_intake, {
        target: ws,
        query: Show(saved.unwrap()),
      })
      is Items(shown) else {
      fail("offline")
    }
    let negative = @moonspec.run(
      () => Retry::{
        original: saved.unwrap(),
        reply: retry[0].id.unwrap(),
        count: items.length() + 1,
        offline_title: shown[0].issue.title,
      },
      @moonspec.RunOptions::RunOptions([
        @moonspec.FeatureSource::File(
          "work-intake-acceptance/features/retry.feature",
        ),
      ]),
    )
    assert_eq(negative.summary.failed, 1)
    @moonspec.run_or_fail(
      () => Retry::{
        original: saved.unwrap(),
        reply: retry[0].id.unwrap(),
        count: items.length(),
        offline_title: shown[0].issue.title,
      },
      @moonspec.RunOptions::RunOptions([
        @moonspec.FeatureSource::File(
          "work-intake-acceptance/features/retry.feature",
        ),
      ]),
    )
  })
}
