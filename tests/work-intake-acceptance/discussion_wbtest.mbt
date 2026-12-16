///|
let discussion_url = "https://github.com/example/calendar/discussions/73"

///|
async test "a lost Discussion reply survives restart alongside an offline issue" {
  let platform = @server.machine_platform()
  let tmp = @core.FolderPath(
    @fs.realpath(@fs.tmpdir(prefix="discussion-")),
    platform,
  )
  defer @server.remove_tree(tmp)
  let root = tmp.child("calendar")
  @fs.mkdir(root.to_string())
  let home = @core.BaseFolder::of_env(platform, {
    "MISSION_CONTROL_HOME": tmp.child("home").to_string(),
  }).instance(@app.InstanceName::dev())
  let fixture : @fixture.Fixture = { online: true, node: "D_73", }
  let mut workspace = None
  let mut original = None
  let mut issue = None
  @fixture.serve_once(home, fixture, server => {
    let project = server.call(@app.add_project, {
        path: root.to_string(),
        title: Some(@app.ProjectTitle("Calendar")),
        caption: None,
      }).project.id
    guard server.call(@app.list_workspaces, project) is Populated(set) else {
      fail("workspace")
    }
    let target : @app.WorkspaceRef = { project, workspace: set.default_id(), }
    workspace = Some(target)
    guard server.call(@app.query_work, {
        target,
        query: Inspect(discussion_url),
      })
      is Items([preview]) &&
      preview.source is Discussion(d) else {
      fail("inspect Discussion")
    }
    assert_true(d.answered)
    assert_true(preview.id is None)
    assert_eq(server.call(@app.query_work, { target, query: List, }), Items([]))
    let track : @app.ChangeIntake = {
      target,
      change: Track(discussion_url, d.node_id),
    }
    assert_true(server.call(@app.change_intake, track) is Refused(_))
    guard server.call(@app.change_work, track) is Items([item]) else {
      fail("track")
    }
    original = item.id
    assert_true(item.promotion is None && item.delivery is None)
    // Even identical opaque IDs in two fixture sources must stay separate.
    guard server.call(@app.change_intake, {
        target,
        change: Track(
          "https://github.com/example/other/issues/73",
          fixture.node,
        ),
      })
      is Items([old]) else {
      fail("issue")
    }
    issue = old.id
    assert_not_eq(original, issue)
  })
  @fixture.serve_once(home, fixture, server => {
    let target = workspace.unwrap()
    let id = original.unwrap()
    let track : @app.ChangeIntake = {
      target,
      change: Track(discussion_url, "D_73"),
    }
    fixture.node = "D_changed"
    assert_true(server.call(@app.change_work, track) is Refused(_))
    fixture.node = "D_73"
    guard server.call(@app.change_work, track) is Items([retry]) else {
      fail("retry")
    }
    assert_eq(retry.id, original)
    fixture.online = false
    assert_true(server.call(@app.change_work, track) is Refused(_))
    assert_true(
      server.call(@app.query_intake, { target, query: Show(id), }) is Refused(_),
    )
    guard server.call(@app.query_intake, { target, query: List, })
      is Items([old]) else {
      fail("legacy list")
    }
    assert_eq(old.id, issue)
    guard server.call(@app.query_work, { target, query: List, })
      is Items([a, b]) else {
      fail("mixed list")
    }
    assert_eq(a, retry)
    assert_eq(b.id, issue)
    assert_true(b.source is Issue(_))
    for row in [a, b] {
      assert_eq(
        server.call(@app.query_work, { target, query: Show(row.id.unwrap()), }),
        Items([row]),
      )
    }
  })
}
