///|
async test "a check that completes during repository lookup requires fresh approval" {
  isolated(f => {
    let c = f.trial_case("check")
    let repo = c.repo()
    let t = c.start()
    let id = c.queue(t, 0, "during-review")
    let owner = f.policy.owner_access
    let p = repo.service().preview(f.project, owner, t.id)
    repo.finish_check = Some(id)
    let stale = try {
      repo.service().approve(f.project, owner, p)
      false
    } catch {
      @server.PromotionError::ChangedPreview => true
      err => raise err
    }
    @expect.expect(stale).to_equal(true)
    let current = repo.service().preview(f.project, owner, t.id)
    @expect.expect(current.decision.comparison != p.decision.comparison).to_equal(
      true,
    )
    @expect.expect(c.report(t).results[0].status is Closed(Check(true, _))).to_equal(
      true,
    )
    let absent = try {
      repo.service().prepare(f.project, owner, p.id)
      false
    } catch {
      @server.PromotionError::UnknownDecision => true
      err => raise err
    }
    @expect.expect(absent).to_equal(true)
  })
}

///|
async test "a different original pin restores independently and delegated rule authority survives replay" {
  isolated(f => {
    let c = f.trial_case("check", mixed=true)
    let repo = c.repo()
    let t = c.start()
    let p = repo.approve(t)
    @expect.expect(p.runs[0].eligibility).to_equal(Skip(Incompatible))
    ignore(repo.merged())
    let done = repo.finish(p.id)
    @expect.expect(outcome(done, f.run)).to_equal(Skipped(Incompatible))
    @expect.expect(outcome(done, c.request.runs[1])).to_equal(Applied)
    f.now = c.request.window.end
    let restored = c.execution().sync_live_run(f.project, f.run).snapshot
    @expect.expect(restored.rules[0].cooldown_ms).to_equal(2000L)
    c.grant(location=repo.location, delegated=true)
    let third = @app.LiveRunId("third")
    let fresh = repo.select_runs(p.id, [third])
    @expect.expect(outcome(repo.finish(fresh.id), third)).to_equal(Applied)
    let audit = repo
      .service()
      .report(f.project, f.policy.owner_access, fresh.id)
    guard audit.outcomes[0].grants is Some(grants) &&
      grants.rule is Some(person) else {
      fail("lost delegated rule grant")
    }
    @expect.expect(grants.run).to_equal(None)
    @expect.expect(person.subject.text).to_equal("worker")
  })
}
