///|
async fn TrialCase::reject(
  self : TrialCase,
  p : @server.TrialPreview,
  request : @server.TrialRequest,
) -> Unit {
  let denied = try {
    self
    .trials()
    .approve(self.f.project, self.f.policy.owner_access, request, p)
    false
  } catch {
    @server.TrialError::_ | @server.ImprovementError::Denied => true
    err => raise err
  }
  @expect.expect(denied).to_equal(true)
}

///|
async fn TrialCase::advance(
  self : TrialCase,
  run : @app.LiveRunId,
  action : @app.LiveRunAdvanceAction,
) -> Unit {
  ignore(
    self.runs.advance_live_run(
      { project: self.f.project, run_id: run, action, expected_version: None, },
      self.f.folder,
    ),
  )
}

///|
async test "approval binds the plan, complete selection, window, original rules and authority" {
  isolated(f => {
    let c = f.trial_case("check")
    let p = c.preview()
    let req = c.request
    c.reject(p, { ..req, change: change("check", cooldown="2s"), })
    c.reject(p, { ..req, change: change("protected"), })
    c.reject(p, { ..req, change: change("check", cooldown="500ms"), })
    c.reject(p, { ..req, runs: [f.run], })
    c.reject(p, { ..req, runs: [f.run, f.run], })
    c.reject(p, { ..req, plan: f.run, })
    c.reject(p, {
      ..req,
      window: @execution.TrialWindow(
        start=req.window.start,
        end=@app.UnixMillis(23001L),
        duration_ms=20001L,
      ),
    })
    for duration in [0L, -1L, 20001L] {
      let invalid = try {
        ignore(
          @execution.TrialWindow(
            start=req.window.start,
            end=req.window.end,
            duration_ms=duration,
          ),
        )
        false
      } catch {
        @execution.InvalidVersion => true
        err => raise err
      }
      @expect.expect(invalid).to_equal(true)
    }
    let denied = try {
      c.trials().approve(f.project, f.policy.worker, req, p)
      false
    } catch {
      @server.ImprovementError::Denied => true
      err => raise err
    }
    @expect.expect(denied).to_equal(true)
    c.advance(
      f.run,
      AdvanceStage(
        stage=@app.WireStageId("deliver"),
        step=None,
        gate_satisfied=None,
      ),
    )
    c.reject(p, req)
    let next = c.preview()
    c.approve(next)
    c.advance(req.plan, CancelRun(reason=None))
    f.now = req.window.start
    c.trials().recover(f.project)
    @expect.expect(c.report(next).trial.stopped).to_equal(
      Some((Invalidated, f.now)),
    )
  })
}

///|
async test "recovery fences an unprojected decision across a policy change without blocking the project" {
  isolated(f => {
    let c = f.trial_case("check")
    let p = c.preview()
    // Restore a snapshot taken just before approval. The execution journal
    // survives, but the live projection did not reach this copy.
    let store = @server.InMemoryLiveRunStore(now=() => f.now)
    for id in @server.LiveRunStore::list_project_runs(c.store, f.project) {
      let events = @server.LiveRunStore::read_stream_from(
        c.store,
        f.project,
        id,
        1L,
      )
      guard events[0].event is RunStarted(workflow_digest~, ..) else {
        fail("missing start")
      }
      let definition = @server.LiveRunStore::definition(
        c.store,
        f.project,
        id,
        workflow_digest,
        None,
      )
      ignore(
        @server.LiveRunStore::definition(
          store,
          f.project,
          id,
          workflow_digest,
          definition,
        ),
      )
      ignore(
        @server.LiveRunStore::append(
          store,
          f.project,
          id,
          NoStream,
          events.map(e => e.event),
        ),
      )
    }
    c.approve(p)
    let replay = {
      ..c,
      store,
      runs: @server.LiveRunService(store~, now=() => f.now, publish=(_, _) => ()),
    }
    replay.advance(
      c.request.plan,
      NarrowPolicy(policy={
        default_model: None,
        allow: [],
        exclude: [@app.WireModelMatcher(id="*-preview*")],
        different_family_from: [],
        different_model_from: [],
        rego_source: None,
      }),
    ) catch {
      @server.Refusal(reason) => fail(reason)
      err => raise err
    }
    f.now = c.request.window.start
    replay.trials().recover(f.project)
    @expect.expect(replay.report(p).trial.stopped).to_equal(
      Some((Invalidated, f.now)),
    )
    replay.trials().recover(f.project)
    let fresh = replay.preview()
    replay.approve(fresh)
    @expect.expect(replay.report(fresh).trial.activated).to_equal(Some(f.now))
  })
}

///|
async test "revocation and stale participants invalidate the whole pending selection" {
  for revoked in [true, false] {
    isolated(f => {
      let c = f.trial_case("check")
      let p = c.preview()
      c.approve(p)
      if revoked {
        f.current = Some(f.policy)
      } else {
        c.advance(f.run, CancelRun(reason=None))
      }
      f.now = c.request.window.start
      c.trials().recover(f.project)
      c.grant()
      let report = c.report(p)
      @expect.expect(report.trial.activated).to_equal(None)
      @expect.expect(report.trial.stopped).to_equal(Some((Invalidated, f.now)))
      let b = p.selection.pins[1]
      guard c.execution().current(f.project, b.participant.run)
        is Some(snapshot) else {
        fail("missing participant")
      }
      @expect.expect(snapshot.rules.contains(b.original)).to_equal(true)
    })
  }
}

///|
async test "selected checks share a comparable measure and leave the third run and YAML untouched" {
  isolated(f => {
    let c = f.trial_case("check")
    let req = c.request
    let svc = c.trials()
    let third = @app.LiveRunId("third")
    let file = f.folder
      .child(".mission-control")
      .child("workflows")
      .child("trial-flow.yaml")
      .to_string()
    let src = @fs.read_file(file).binary()
    let other = svc.preview(f.project, f.policy.owner_access, {
      ..req,
      runs: [third],
    })
    let first = c.preview()
    let key = c.queue(first, 0, "baseline", original=true)
    ignore(c.execution().dispatch(f.project, key))
    f.now = @app.UnixMillis(2500L)
    let p = c.preview()
    c.approve(p)
    f.now = @app.UnixMillis(2999L)
    svc.recover(f.project)
    @expect.expect(c.report(p).trial.activated).to_equal(None)
    f.now = req.window.start
    svc.recover(f.project)
    let conflict = try {
      ignore(c.preview())
      false
    } catch {
      @server.TrialError::Conflict(run) => run == f.run
      err => raise err
    }
    @expect.expect(conflict).to_equal(true)
    let attempt = c.queue(p, 0, "trial")
    ignore(c.execution().dispatch(f.project, attempt))
    let queued = c.queue(p, 1, "cancel-me")
    f.now = @app.UnixMillis(4500L)
    let report = c.report(p)
    let a = report.comparisons[0]
    @expect.expect(a.baseline.requests).to_equal([key])
    @expect.expect(a.baseline.per_hour).to_equal(Some(2400.0))
    guard a.observed is Some(sample) &&
      report.comparisons[1].observed is Some(missing) else {
      fail("missing comparison")
    }
    @expect.expect(sample.completed).to_equal([attempt])
    @expect.expect(sample.per_hour).to_equal(a.baseline.per_hour)
    @expect.expect(missing.per_hour).to_equal(None)
    c.grant(sources=false)
    let refused = try {
      ignore(c.report(p))
      false
    } catch {
      @server.ImprovementError::Denied => true
      err => raise err
    }
    @expect.expect(refused).to_equal(true)
    c.grant()
    c.advance(f.run, CompleteRun)
    @expect.expect(c.report(p).comparisons[0].participation).to_equal(
      Some(Finished),
    )
    svc.cancel(f.project, f.policy.owner_access, p.id)
    @expect.expect(c.execution().dispatch(f.project, queued)).to_equal(None)
    @expect.expect(c.report(p).results[1].status).to_equal(Closed(Obsolete))
    guard c.execution().current(f.project, third) is Some(unselected) else {
      fail("missing third run")
    }
    @expect.expect(unselected.generation).to_equal(
      other.selection.pins[0].participant.generation,
    )
    @expect.expect(unselected.rules.contains(other.selection.pins[0].original)).to_equal(
      true,
    )
    @expect.expect(@fs.read_file(file).binary()).to_equal(src)
  })
}
