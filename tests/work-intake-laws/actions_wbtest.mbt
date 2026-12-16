///|
/// Vary the repository and attempt independently while the commit stays fixed.
async test "Actions retries have one identity per scope and failed attempt" {
  let platform = @server.machine_platform()
  let tmp = @core.FolderPath(
    @fs.realpath(@fs.tmpdir(prefix="attempt-laws-")),
    platform,
  )
  defer @server.remove_tree(tmp)
  let root = tmp.child("calendar")
  @fs.mkdir(root.to_string())
  let home = @core.BaseFolder::of_env(platform, {
    "MISSION_CONTROL_HOME": tmp.child("home").to_string(),
  }).instance(@app.InstanceName::dev())
  let fixture : @fixture.Fixture = { online: true, node: "I_42", }
  let actions : @fixture.Attempts = { page: None, calls: 0, }
  let url = "https://github.com/example/calendar/actions/runs/9001"
  @fixture.serve_once(home, fixture, actions~, server => {
    let project = server.call(@app.add_project, {
        path: root.to_string(),
        title: None,
        caption: None,
      }).project.id
    guard server.call(@app.list_workspaces, project) is Populated(set) else {
      fail("workspace")
    }
    let target : @app.WorkspaceRef = { project, workspace: set.default_id(), }
    let seen : Map[String, Bool] = Map([])
    let mut seed = 9001U
    for n in 1..<13 {
      seed = seed * 1664525U + 1013904223U
      let pinned = url + "/attempts/" + n.to_string()
      let page = @fixture.failed_check.replace(
        old="\"run_attempt\":1",
        new="\"run_attempt\":" + n.to_string(),
      )
      actions.page = Some(page)
      guard server.call(@app.query_mixed_work, { target, query: Inspect(url), })
        is Items([preview]) &&
        preview.source is Actions(row) &&
        row.confirmation is Some(reference) else {
        fail("inspect")
      }
      let save : @app.ChangeIntake = { target, change: Track(url, reference), }
      for
        replacement in [
          page.replace(old="9007199254740993", new=seed.to_string()),
          page.replace(old="Calendar", new="Other"),
          page.replace(
            old="\"run_attempt\":" + n.to_string(),
            new="\"run_attempt\":99",
          ),
          page.replace(old="aaaaaaaa", new="bbbbbbbb"),
          page.replace(old="failure", new="success"),
          page.replace(old="\"workflow_id\":8", new="\"workflow_id\":78"),
        ] {
        actions.page = Some(replacement)
        assert_true(server.call(@app.change_mixed_work, save) is Refused(_))
      }
      actions.page = Some(page.replace(old="old", new="node-\{seed}"))
      guard server.call(@app.change_mixed_work, save) is Items([saved]) &&
        saved.id is Some(item) else {
        fail("track")
      }
      assert_false(seen.contains(item.to_string()))
      seen[item.to_string()] = true
      guard server.call(@app.query_mixed_work, {
          target,
          query: Inspect(pinned),
        })
        is Items([again]) else {
        fail("inspect pinned")
      }
      assert_eq(again.source, preview.source)
      assert_eq(
        server.call(@app.change_mixed_work, {
          target,
          change: Track(pinned, reference),
        }),
        Items([saved]),
      )
      let other = {
        ..target,
        workspace: @app.WorkspaceId("urn:mc:ws:other-11223344"),
      }
      assert_not_eq(@core.action_work_id(other, @core.FailedAttempt(row)), item)
      assert_true(
        server.call(@app.change_mixed_work, { ..save, target: other, })
        is Refused(_),
      )
      assert_true(
        server.call(@app.query_work_projects, { target, item, inspect: true, })
        is Refused(_),
      )
      guard server.call(@app.query_mixed_work, { target, query: List, })
        is Items(items) else {
        fail("list")
      }
      assert_eq(items.length(), n)
    }
  })
}
