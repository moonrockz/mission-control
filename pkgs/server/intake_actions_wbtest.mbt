///|
priv struct CountAttempts {
  mut calls : Int32
  mut reply : @core.FailedAttempt?
}

///|
impl @core.ActionSource for CountAttempts with fn failed_attempt(self, _, _) {
  self.calls += 1
  match self.reply {
    Some(row) => Done(Ok(row))
    None => Done(Err(NotInstalled))
  }
}

///|
async test "Actions require local access and a supported RPC before reading" {
  with_product_test_app(fn(_, _) { () }, async fn(original, target, _, _) {
    let counter : CountAttempts = { calls: 0, reply: None, }
    let app = { ..original, work_sources: WorkSources(action_source=counter), }
    guard app.resolve_sync_workspace(target) is Ok(ws) else {
      fail("workspace")
    }
    let url = "https://github.com/example/calendar/actions/runs/9001"
    let read : @app.QueryIntake = { target, query: Inspect(url), }
    let write : @app.ChangeIntake = {
      target,
      change: Track(url, "a".repeat(64)),
    }
    assert_true(app.query_intake(read) is Refused(_))
    assert_true(app.change_intake(write) is Refused(_))
    assert_true(app.query_work(read) is Refused(_))
    assert_true(app.change_work(write) is Refused(_))
    app.workspace_access_policy.val = @core.WorkspaceAccessPolicy(denied_reads=[
      ws.name,
    ])
    assert_true(app.query_work(read, actions=true) is Refused(_))
    assert_true(app.change_work(write, actions=true) is Refused(_))
    app.workspace_access_policy.val = @core.WorkspaceAccessPolicy(denied_writes=[
      ws.name,
    ])
    assert_true(app.change_work(write, actions=true) is Refused(_))
    assert_eq(counter.calls, 0)
    app.workspace_access_policy.val = @core.WorkspaceAccessPolicy::allow_all()
    assert_true(app.query_work(read, actions=true) is Refused(_))
    assert_eq(counter.calls, 1)
    let row : @app.ActionSnapshot = {
      url: url + "/attempts/1",
      repository_id: "12",
      run_id: "9001",
      attempt: "1",
      workflow_id: "8",
      name: "Calendar",
      head_sha: "a".repeat(40),
      status: "completed",
      conclusion: "failure",
      confirmation: None,
    }
    make_private_folder(app.folder.path())
    for
      bad in [
        {
          ..row,
          url: "https://github.com/other/calendar/actions/runs/9001/attempts/1",
        },
        {
          ..row,
          run_id: "9002",
          url: "https://github.com/example/calendar/actions/runs/9002/attempts/1",
        },
      ] {
      let failure = @core.FailedAttempt(bad)
      counter.reply = Some(failure)
      let id = @core.action_work_id(target, failure)
      let reference = @core.action_reference(app.folder, id, failure)
      assert_true(app.query_work(read, actions=true) is Refused(_))
      assert_true(
        app.change_work(
          { target, change: Track(url, reference), },
          actions=true,
        )
        is Refused(_),
      )
      assert_false(@fs.exists(app.folder.file(tracked_name(target, id))))
    }
  })
}
