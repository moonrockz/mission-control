///|
async test "torn tail preserves queued work and a workspace cannot contain the store" {
  isolated(f => {
    let service = @server.TriggerExecution(
      dir=f.folder,
      workspace_roots=() => [f.folder],
      now=() => @app.UnixMillis::zero(),
    )
    let refused = try {
      service.bind(project(), run_id(), token("flow"), 1L, Legacy)
      false
    } catch {
      @server.LiveRunStoreError::StoreInsideGitRepository(..) => true
      err => raise err
    }
    @expect.expect(refused).to_equal(true)
    let rule = rule("check", RunCheck(token("lint")))
    let id = f.queue([rule])[0]
    let file = f.folder
      .child("projects")
      .child(@runs.project_store_dir_name(project()))
      .child("events.jsonl")
      .to_string()
    let before = @fs.read_file(file).binary()
    @fs.write_file(
      file,
      "{\"interrupted\":",
      append=true,
      create_mode=OpenOrCreate,
    )
    @expect.expect(f.statuses()).to_equal([Reserved])
    @expect.expect(@fs.read_file(file).binary()).to_equal(before)
    ignore(f.service().dispatch(project(), id))
    @expect.expect(f.calls).to_equal(1)
  })
}

///|
async test "adoption at version one excludes the original start event" {
  isolated(f => {
    let service = f.service()
    let original = rule("old", RunCheck(token("lint")))
    let added = rule("new", RunCheck(token("lint")))
    let changed = rule("old", RunCheck(token("lint")), rev="B")
    service.bind(project(), run_id(), token("flow"), 1L, Confirmed([original]))
    guard service.current(project(), run_id()) is Some(before) else {
      fail("no snapshot")
    }
    let after : ReadOnlyArray[@execution.Rule] = [changed, added]
    let preview : @execution.Preview = { before, after, }
    f.now = @app.UnixMillis(1234L)
    @expect.expect(service.adopt(project(), [preview], _ => [original])).to_equal([
        Stale,
      ],
    )
    @expect.expect(service.adopt(project(), [preview], _ => after)).to_equal([
      Adopted,
    ])
    guard f.service().current(project(), run_id()) is Some(current) else {
      fail("no adoption")
    }
    @expect.expect_all(s => {
      s.expect(before.baseline(original.id)).to_equal(Some(1L))
      s.expect(current.baseline(changed.id)).to_equal(Some(2L))
      s.expect(current.baseline(added.id)).to_equal(Some(2L))
      s.expect(before.adopted_at(original.id)).to_equal(None)
      s.expect(current.adopted_at(changed.id)).to_equal(Some(f.now))
      s.expect(current.adopted_at(added.id)).to_equal(Some(f.now))
    })
    let first = f.now
    f.now = @app.UnixMillis(5678L)
    let next : ReadOnlyArray[@execution.Rule] = [original, added]
    ignore(
      service.adopt(project(), [{ before: current, after: next, }], _ => next),
    )
    guard f.service().current(project(), run_id()) is Some(replayed) else {
      fail("lost adoption")
    }
    @expect.expect_all(s => {
      s.expect(replayed.adopted_at(added.id)).to_equal(Some(first))
      s.expect(replayed.adopted_at(original.id)).to_equal(Some(f.now))
    })
  })
}

///|
async test "no decision, missing trusted IDs, disallowed model and exhausted budget perform no work" {
  isolated(f => {
    let role = @execution.Action::EnlistAgent(token("delivery-manager"))
    let ids = f.queue([
      rule("no-approval", RunCheck(token("lint"))),
      rule("no-check", RunCheck(token("unregistered"))),
      rule("no-issue", OpenIssue(token("unconfigured"), "title")),
      rule("no-agent", EnlistAgent(token("other"))),
      rule("new", role),
      rule("resume", role),
      rule("budget", role),
      rule("denied", role),
      rule("never", role, policy=Prohibited),
    ])
    let disabled = @server.TriggerExecution(
      dir=f.folder,
      workspace_roots=() => [],
      now=() => @app.UnixMillis::zero(),
    )
    ignore(disabled.dispatch(project(), ids[0]))
    for i in 1..<ids.length() {
      f.available = i != 4 && i != 5
      f.resuming = i == 5
      f.remaining = if i == 6 { 0 } else { 1 }
      if i == 7 {
        f.decision = Deny(token("revoked"))
      }
      ignore(f.service().dispatch(project(), ids[i]))
    }
    @expect.expect(f.statuses()).to_equal([
      Reserved,
      Closed(Unavailable),
      Closed(Unavailable),
      Closed(Unavailable),
      Closed(Forbidden),
      Closed(Forbidden),
      Closed(Forbidden),
      Closed(Forbidden),
      Suppressed(Prohibited),
    ])
    @expect.expect(f.calls).to_equal(0)
  })
}

///|
async test "a second instance recovers a started call and accepts the late receipt once" {
  isolated(f => {
    let id = f.queue([rule("lint", RunCheck(token("lint")))])[0]
    f.on_call = () => {
      ignore(f.service().recover(project(), id))
      @expect.expect(f.statuses()).to_equal([Uncertain])
      ignore(f.service().dispatch(project(), id))
    }
    ignore(f.service().dispatch(project(), id))
    ignore(f.service().dispatch(project(), id))
    @expect.expect(f.calls).to_equal(1)
    @expect.expect(f.statuses()).to_equal([Closed(Check(true, token("report")))])
  })
}

///|
async test "a verified issue receipt closes a lost reply without another request" {
  isolated(f => {
    let id = f.queue([rule("issue", OpenIssue(token("project"), "title"))])[0]
    ignore(f.service().dispatch(project(), id))
    f.evidence = Verified(Issue(token("issue-1"), token("verified")), [])
    ignore(f.service().recover(project(), id))
    ignore(f.service().dispatch(project(), id))
    @expect.expect(f.calls).to_equal(1)
    @expect.expect(f.statuses()).to_equal([
      Closed(Issue(token("issue-1"), token("verified"))),
    ])
  })
}

///|
async test "missing snapshots fail closed, legacy starts empty, terminal events match only their run" {
  isolated(f => {
    let service = f.service()
    let legacy = run_id(name="legacy")
    service.bind(project(), legacy, token("flow"), 1L, Legacy)
    let missing = try {
      service.bind(project(), run_id(), token("flow"), 1L, Missing)
      false
    } catch {
      @execution.ExecutionError::MissingSnapshot(_) => true
      err => raise err
    }
    @expect.expect(missing).to_equal(true)
    @expect.expect(service.current(project(), run_id())).to_equal(None)
    guard service.current(project(), legacy) is Some(snapshot) else {
      fail("legacy")
    }
    @expect.expect(snapshot.rules.length()).to_equal(0)
    let check = rule("lint", RunCheck(token("lint")))
    let queued = f.queue([check])
    service.advance(project(), run_id(), 2L, Completed)
    ignore(service.dispatch(project(), queued[0]))
    for i, life in [@execution.Life::Active, Cancelled, Completed] {
      let obs = { ..crossing(index=i + 2), event: life, }
      let ids = service.handoff(project(), obs, [recipient(check)])
      ignore(service.reserve_next(project()))
      ignore(service.dispatch(project(), ids[0]))
    }
    @expect.expect(f.statuses()).to_equal([
      Closed(Obsolete),
      Suppressed(Inactive),
      Suppressed(Inactive),
      Closed(Check(true, token("report"))),
    ])
    @expect.expect(f.calls).to_equal(1)
  })
}
