///|
fn stable(
  original : @app.WorkItemRef?,
  reply : @app.WorkItemRef?,
  count : Int32,
  expected : Int32,
) -> Bool {
  original is Some(_) && original == reply && count == expected
}

///|
async test "R1 generated retries preserve both identity and cardinality" {
  let platform = @server.machine_platform()
  let tmp = @core.FolderPath(
    @fs.realpath(@fs.tmpdir(prefix="intake-laws-")),
    platform,
  )
  defer @server.remove_tree(tmp)
  let root = tmp.child("calendar")
  @fs.mkdir(root.to_string())
  let home = @core.BaseFolder::of_env(platform, {
    "MISSION_CONTROL_HOME": tmp.child("home").to_string(),
  }).instance(@app.InstanceName::dev())
  let fixture : @fixture.Fixture = { online: true, node: "I_42", }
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
    let mut seed = 47U
    for i in 1..<9 {
      seed = seed * 1664525U + 1013904223U
      fixture.node = "I_\{seed}"
      let mut original = None
      for attempt in 0..<(2 + (seed % 5U).reinterpret_as_int()) {
        let url = "https://github.com/example/repo-\{i}-\{attempt}/issues/42"
        guard server.call(@app.change_intake, {
            target,
            change: Track(url, fixture.node),
          })
          is Items(reply) else {
          fail("confirmation")
        }
        if attempt == 0 {
          original = reply[0].id
        }
        guard server.call(@app.query_intake, { target, query: List, })
          is Items(records) else {
          fail("list")
        }
        assert_true(stable(original, reply[0].id, records.length(), i))
        assert_eq(reply[0].issue.url, url)
        let thread_url = "https://github.com/example/other-\{i}-\{attempt}/discussions/42"
        guard server.call(@app.change_work, {
            target,
            change: Track(thread_url, fixture.node),
          })
          is Items([thread]) &&
          thread.source is Discussion(observation) else {
          fail("Discussion retry")
        }
        let expected = @core.DiscussionKey(target, fixture.node).work_item()
        assert_eq(observation.url, thread_url)
        guard server.call(@app.query_work, { target, query: List, })
          is Items(all) else {
          fail("mixed list")
        }
        assert_true(stable(Some(expected), thread.id, all.length(), 2 * i))
        all.push(thread)
        assert_false(stable(Some(expected), thread.id, all.length(), 2 * i))
        records.push(reply[0])
        assert_false(stable(original, reply[0].id, records.length(), i))
      }
    }
  })
}

///|
test "generated R1 key sequences preserve identity, count and workspace separation" {
  let project = @app.ProjectId("urn:mc:proj:calendar-12345678")
  let a : @app.WorkspaceRef = {
    project,
    workspace: @app.WorkspaceId("urn:mc:ws:calendar-12345678"),
  }
  let b : @app.WorkspaceRef = {
    project,
    workspace: @app.WorkspaceId("urn:mc:ws:other-12345678"),
  }
  @expect.for_all(
    (seeds : (UInt32, UInt32)) => {
      let node = "I_\{seeds.0}"
      let original = @core.IssueKey(a, node).work_item()
      let discussion = @core.DiscussionKey(a, node).work_item()
      assert_not_eq(original, discussion)
      assert_not_eq(discussion, @core.DiscussionKey(b, node).work_item())
      let threads : Map[@app.WorkItemRef, String] = Map([])
      let rows : Map[@app.WorkItemRef, String] = Map([])
      assert_not_eq(original, @core.IssueKey(b, node).work_item())
      for i in 0..<(2 + (seeds.1 % 15U).reinterpret_as_int()) {
        let reply = @core.IssueKey(a, node).work_item()
        let retried = @core.DiscussionKey(a, node).work_item()
        threads[retried] = "https://github.com/example/repo-\{i}/discussions/42"
        assert_true(
          stable(Some(discussion), Some(retried), threads.length(), 1),
        )
        rows[reply] = "https://github.com/example/repo-\{i}/issues/42"
        assert_true(stable(Some(original), Some(reply), rows.length(), 1))
      }
      threads[@core.DiscussionKey(a, node + "duplicate").work_item()] = threads[discussion]
      assert_false(
        stable(Some(discussion), Some(discussion), threads.length(), 1),
      )
      rows[@core.IssueKey(a, node + "duplicate").work_item()] = rows[original]
      assert_false(stable(Some(original), Some(original), rows.length(), 1))
    },
    count=100,
    seed=7301,
    max_size=20,
    max_shrinks=100,
  )
}
