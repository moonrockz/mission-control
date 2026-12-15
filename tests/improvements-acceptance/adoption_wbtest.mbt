///|
fn outcome(
  report : @server.PromotionReport,
  run : @app.LiveRunId,
) -> @execution.TransitionResult raise {
  guard report.outcomes.iter().find_first(record => record.run == run)
    is Some(row) else {
    fail("missing audited decision")
  }
  row.result
}

///|
async test "selective adoption isolates conflicts, revocation, stale previews and recovery" {
  isolated(f => {
    let c = f.trial_case("check")
    let repo = c.repo()
    let trial = c.start()
    let p = repo.approve(trial)
    let a = @app.LiveRunId("aa")
    let b = @app.LiveRunId("bb")
    let other = @app.LiveRunId("cc")
    let stale = @app.LiveRunId("dd")
    let third = @app.LiveRunId("third")
    let others : ReadOnlyArray[@app.LiveRunId] = [a, b, other, stale]
    for run in [a, b, stale] {
      ignore(c.another(run))
    }
    repo.write(pack().replace(old="template: Hello", new="template: Different"))
    let different = c.another(other)
    let proof = repo.merged()
    c.grant(location=repo.location, others~, revoke=c.request.runs[1])
    let automatic = repo.finish(p.id)
    @expect.expect(outcome(automatic, f.run)).to_equal(Applied)
    @expect.expect(
      automatic.outcomes.iter().any(r => r.run == c.request.runs[1]),
    ).to_equal(false)
    c.grant(location=repo.location, others~)
    @expect.expect(outcome(repo.finish(p.id), c.request.runs[1])).to_equal(
      Skipped(Unauthorized),
    )
    let selection = repo.select_runs(p.id, others)
    let owner = f.policy.owner_access
    let partial = repo
      .service()
      .reconcile(f.project, owner, selection.id, limit=1)
    @expect.expect(outcome(partial, a)).to_equal(Applied)
    c.advance(stale, deliver())
    c.grant(location=repo.location, others~, revoke=b)
    ignore(repo.finish(selection.id))
    c.grant(location=repo.location, others~)
    let done = repo.finish(selection.id)
    @expect.expect(done.outcomes.length()).to_equal(7)
    @expect.expect(outcome(done, b)).to_equal(Skipped(Unauthorized))
    @expect.expect(outcome(done, stale)).to_equal(Skipped(Stale))
    @expect.expect(outcome(done, other)).to_equal(Skipped(Incompatible))
    @expect.expect(outcome(done, third)).to_equal(Skipped(Excluded))
    @expect.expect(c.execution().sync_live_run(f.project, other).snapshot).to_equal(
      different,
    )
    @expect.expect(repo.finish(selection.id).outcomes).to_equal(done.outcomes)
    let fresh = repo.select_runs(p.id, [stale])
    @expect.expect(outcome(repo.finish(fresh.id), stale)).to_equal(Applied)
    let waiting = repo.select_runs(p.id, [b])
    repo.head = {
      ..repo.head,
      commit: rev("e"),
      files: { ..proof.merged_files, workspace_packs: [], },
    }
    @expect.expect(outcome(repo.finish(waiting.id), b)).to_equal(
      Skipped(Superseded),
    )
    f.now = c.request.window.end
    let original = trial.selection.pins[0].original
    @expect.expect(
      c.execution().sync_live_run(f.project, c.request.runs[1]).snapshot.rules.contains(
        original,
      ),
    ).to_equal(true)
    repo.write(pack().replace(old="deliver", new="ship"))
    let restarted = @server.LiveRunService(store=c.store, now=() => f.now, publish=(
      _,
      _,
    ) => ())
    let detail = restarted.advance_live_run(
      {
        project: f.project,
        run_id: third,
        action: deliver(),
        expected_version: None,
      },
      f.folder,
    )
    @expect.expect(detail.summary.stage.to_string()).to_equal("deliver")
    @expect.expect(
      c.execution().sync_live_run(f.project, third).snapshot.rules.contains(
        original,
      ),
    ).to_equal(true)
  })
}
