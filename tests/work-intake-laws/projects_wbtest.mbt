///|
async test "P42 generated retries and board refreshes preserve one link per project" {
  let platform = @server.machine_platform()
  let tmp = @core.FolderPath(
    @fs.realpath(@fs.tmpdir(prefix="project-laws-")),
    platform,
  )
  defer @server.remove_tree(tmp)
  let root = tmp.child("calendar")
  @fs.mkdir(root.to_string())
  let home = @core.BaseFolder::of_env(platform, {
    "MISSION_CONTROL_HOME": tmp.child("home").to_string(),
  }).instance(@app.InstanceName::dev())
  let fixture : @fixture.Fixture = { online: true, node: "I_42", }
  let boards : @fixture.Boards = { page: None, calls: 0, }
  @fixture.serve_once(home, fixture, boards~, server => {
    let project = server.call(@app.add_project, {
        path: root.to_string(),
        title: None,
        caption: None,
      }).project.id
    guard server.call(@app.list_workspaces, project) is Populated(set) else {
      fail("workspace")
    }
    let target : @app.WorkspaceRef = { project, workspace: set.default_id(), }
    guard server.call(@app.change_work, {
        target,
        change: Track(@fixture.url, fixture.node),
      })
      is Items([tracked]) else {
      fail("issue")
    }
    let item = tracked.id.unwrap()
    let query : @app.QueryWorkProjects = { target, item, inspect: true, }
    let mut seed = 42073U
    let mut last = None
    let support = @fixture.board(2, "In progress")
    for i in 0..<12 {
      seed = seed * 1664525U + 1013904223U
      let release = @fixture.board(
        1,
        "Done",
        item="IT_\{seed}",
        title="Release \{i}",
      )
      boards.page = Some(@fixture.page([release, support]))
      guard server.call(@app.query_work_projects, query) is Projects([a, b]) else {
        fail("inspect")
      }
      if last is Some(previous) {
        assert_eq(a.replaces, Some(previous))
      }
      last = Some(a.project.item_id)
      let req : @app.LinkWorkProject = {
        target,
        item,
        expected: a.confirmation.unwrap(),
      }
      // No local save. A change and reversal between reads is unobservable.
      boards.page = Some(@fixture.page([@fixture.board(1, "Open"), support]))
      assert_true(server.call(@app.link_work_project, req) is Refused(_))
      boards.page = Some(@fixture.page([support, release]))
      guard server.call(@app.link_work_project, req) is Projects([one]) else {
        fail("save release")
      }
      let other : @app.LinkWorkProject = {
        target,
        item,
        expected: b.confirmation.unwrap(),
      }
      guard server.call(@app.link_work_project, other) is Projects([two]) else {
        fail("save support")
      }
      for _ in 0..<(1 + (seed % 3U).reinterpret_as_int()) {
        assert_eq(server.call(@app.link_work_project, req), Projects([one]))
      }
      guard server.call(@app.query_work_projects, query)
        is Projects([prior, ..]) else {
        fail("preview")
      }
      boards.page = Some(
        @fixture.page([release.replace(old="Done", new="Open"), support]),
      )
      guard server.call(@app.query_work_projects, query)
        is Projects([changed, ..]) else {
        fail("change")
      }
      guard server.call(@app.link_work_project, {
          ..req,
          expected: changed.confirmation.unwrap(),
        })
        is Projects([updated]) else {
        fail("refresh")
      }
      boards.page = Some(@fixture.page([support, release]))
      assert_true(
        server.call(@app.link_work_project, {
          ..req,
          expected: prior.confirmation.unwrap(),
        })
        is Refused(_),
      )
      assert_eq(
        server.call(@app.query_work_projects, { ..query, inspect: false, }),
        Projects([updated, two]),
      )
      assert_eq(
        server.call(@app.query_work, { target, query: List, }),
        Items([tracked]),
      )
    }
  })
}
