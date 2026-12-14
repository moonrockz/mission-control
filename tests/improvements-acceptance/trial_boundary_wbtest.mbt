///|
/// Hold the first participant read after the preview has fixed its cutoff.
priv struct PreviewStore {
  inner : &@server.LiveRunStore
  participant : @app.LiveRunId
  reading : @aqueue.Queue[Unit]
  release : @aqueue.Queue[Unit]
  mut paused : Bool
}

///|
impl @server.LiveRunStore for PreviewStore with fn read_stream_from(
  self,
  project,
  run,
  start,
) {
  if run == self.participant && !self.paused {
    self.paused = true
    try {
      self.reading.put(())
      self.release.get()
    } catch {
      err =>
        raise @server.LiveRunStoreError::IoError(
          operation="preview",
          reason=err.to_string(),
        )
    }
  }
  self.inner.read_stream_from(project, run, start)
}

///|
impl @server.LiveRunStore for PreviewStore with fn definition(
  self,
  project,
  run,
  digest,
  value,
) {
  self.inner.definition(project, run, digest, value)
}

///|
impl @server.LiveRunStore for PreviewStore with fn with_project_lock(
  self,
  project,
  body,
) {
  self.inner.with_project_lock(project, body)
}

///|
impl @server.LiveRunStore for PreviewStore with fn append(
  self,
  project,
  run,
  version,
  events,
) {
  self.inner.append(project, run, version, events)
}

///|
impl @server.LiveRunStore for PreviewStore with fn stream_version(
  self,
  project,
  run,
) {
  self.inner.stream_version(project, run)
}

///|
impl @server.LiveRunStore for PreviewStore with fn list_project_runs(
  self,
  project,
) {
  self.inner.list_project_runs(project)
}

///|
impl @server.LiveRunStore for PreviewStore with fn close(self) {
  self.inner.close()
}

///|
async test "checks that finish at or after the preview cutoff leave baseline coverage missing" {
  for done in [2500L, 2501L] {
    isolated(f => {
      let c = f.trial_case("check")
      let id = c.queue(c.preview(), 0, "baseline", original=true)
      let store : PreviewStore = {
        inner: c.store,
        participant: f.run,
        reading: @aqueue.Queue(kind=Unbounded),
        release: @aqueue.Queue(kind=Unbounded),
        paused: false,
      }
      c.pause = true
      let preview = @async.with_timeout(10000, () => {
        @async.with_task_group(group => {
          let check = group.spawn(() => c.execution().dispatch(f.project, id))
          c.entered.get()
          f.now = @app.UnixMillis(2500L)
          c.runs.set_store(store)
          let pending = group.spawn(() => c.preview())
          store.reading.get()
          f.now = @app.UnixMillis(done)
          c.release.put(())
          guard check.wait() is Some(a) && a.status is Closed(Check(_, _)) else {
            fail("check did not finish during preview")
          }
          store.release.put(())
          pending.wait()
        })
      })
      c.approve(preview)
      let sample = c.report(preview).comparisons[0].baseline
      @expect.expect_all(s => {
        s.expect(sample.until).to_equal(@app.UnixMillis(2500L))
        s.expect(sample.requests).to_equal([id])
        s.expect(sample.completed.length()).to_equal(0)
        s.expect(sample.per_hour).to_equal(None)
      })
    })
  }
}

///|
async test "a deferred provider must recheck after cancellation, expiry or clock regression" {
  for order in 0..<3 {
    isolated(f => {
      let c = f.trial_case("issue")
      let p = c.start()
      f.now = @app.UnixMillis(8000L)
      let id = c.queue(p, 0, "deferred")
      c.deferred = true
      @async.with_timeout(10000, () => {
        @async.with_task_group(group => {
          let task = group.spawn(() => c.execution().dispatch(f.project, id))
          c.entered.get()
          match order {
            0 => c.trials().cancel(f.project, f.policy.owner_access, p.id)
            1 => f.now = c.request.window.end
            _ => f.now = @app.UnixMillis(7999L)
          }
          c.release.put(())
          @expect.expect(task.wait()).to_equal(None)
        })
      })
      @expect.expect(c.opens).to_equal(0)
      @expect.expect(c.report(p).results[0].status).to_equal(Closed(Obsolete))
    })
  }
}

///|
async test "a late sibling check cannot turn missing coverage into a measured improvement" {
  isolated(f => {
    let c = f.trial_case("issue")
    let check = c
      .trials()
      .preview(f.project, f.policy.owner_access, {
        ..c.request,
        change: change("check"),
      })
    let p = c.start()
    c.pause = true
    let id = c.queue(check, 0, "sibling", original=true)
    @async.with_timeout(10000, () => {
      @async.with_task_group(group => {
        let task = group.spawn(() => c.execution().dispatch(f.project, id))
        c.entered.get()
        f.now = @app.UnixMillis(5000L)
        c.trials().cancel(f.project, f.policy.owner_access, p.id)
        f.now = @app.UnixMillis(6000L)
        c.release.put(())
        ignore(task.wait())
      })
    })
    guard c.report(p).comparisons[0].observed is Some(sample) else {
      fail("missing period")
    }
    @expect.expect(sample.requests).to_equal([id])
    @expect.expect(sample.completed.length()).to_equal(0)
    @expect.expect(sample.per_hour).to_equal(None)
  })
}

///|
async test "replacement starts only on fresh approval and restores the excluded participant" {
  isolated(f => {
    let c = f.trial_case("check")
    let p = c.start()
    let req : @server.TrialRequest = {
      ..c.request,
      runs: [f.run],
      replaces: Some(p.id),
      change: change("check", cooldown="10s"),
    }
    let replacement = c.trials().preview(f.project, f.policy.owner_access, req)
    let svc = @server.ImprovementWorkbench(
      c.trials(),
      @server.ImprovementPorts(),
    )
    let report = f.command(svc, "change", PreviewTrial, [
      ("plan", req.plan.to_string()),
      ("runs", "first"),
      ("rule", req.change.canonical()),
      ("start", "3000"),
      ("end", "23000"),
      ("replaces", p.id.to_string()),
    ])
    @expect.expect(report.preview).to_equal(Some(replacement.id))
    @expect.expect(
      report.rows
      .iter()
      .any(r => {
        r.kind == Impact && r.title.contains("second · restore previous rule")
      }),
    ).to_equal(true)
    @expect.expect(
      report.rows
      .iter()
      .any(r => {
        r.kind == Impact && r.detail.contains("queued work will be suppressed")
      }),
    ).to_equal(true)
    c.reject(p, req)
    @expect.expect(c.report(p).trial.stopped).to_equal(None)
    c.trials().approve(f.project, f.policy.owner_access, req, replacement)
    @expect.expect(c.report(p).trial.stopped).to_equal(
      Some((Replaced(replacement.id), f.now)),
    )
    @expect.expect(c.report(replacement).trial.activated).to_equal(Some(f.now))
    let b = p.selection.pins[1]
    guard c.execution().current(f.project, b.participant.run) is Some(set) else {
      fail("missing participant")
    }
    @expect.expect(set.rules.contains(b.original)).to_equal(true)
  })
}

///|
async test "a tagged step uses the step source grant without requiring a separate run log grant" {
  isolated(f => {
    let run = @app.LiveRunId("step-only")
    let subject = step(run)
    let r = f.check("ci-step")
    f.current = Some(
      policy(f.project, f.run, extra=[Source(r.key.source, subject)]),
    )
    let fact = {
      ..r,
      key: { ..r.key, subject, },
      trial: Some({
        trial: ref_("trial-id"),
        participant: run,
        phase: ref_("trial"),
        action: r.key.occurrence,
      }),
    }
    f.service().collect(f.project, [fact])
    @expect.expect(f.review().observations.map(o => o.record)).to_equal([fact])
  })
}

///|
async test "completion of the origin fences a derived request on another run" {
  isolated(f => {
    let c = f.trial_case("check")
    let issue = c
      .trials()
      .preview(f.project, f.policy.owner_access, {
        ..c.request,
        change: change("issue"),
      })
    let p = c.start()
    let id = c.queue(p, 0, "check")
    ignore(c.execution().dispatch(f.project, id))
    let other = issue.selection.pins[1]
    let rule = other.original
    let svc = c.execution()
    let ids = svc.handoff(
      f.project,
      {
        occurrence: key("derived"),
        observed: f.now,
        event: Active,
        inputs: [],
        cause: FromAttempt(id),
      },
      [
        {
          run: other.participant.run,
          rule: rule.id,
          revision: rule.revision,
          source: rule.source,
          conditions: Match,
        },
      ],
    )
    guard svc.reserve_next(f.project) is Some(a) && a.status == Reserved else {
      fail("missing derived issue")
    }
    c.advance(f.run, CompleteRun)
    @expect.expect(svc.dispatch(f.project, ids[0])).to_equal(None)
    @expect.expect(c.opens).to_equal(0)
    @expect.expect(c.report(p).results[1].status).to_equal(Closed(Obsolete))
    // This journal also contains the original check. Neither its evidence
    // nor a later unrelated check may be lost to a cross-run attribution.
    f.service().collect_attempts(f.project, svc)
    let first = f.review().observations
    let derived = first
      .iter()
      .find_first(o => o.record.key.occurrence.text == ids[0].text)
      .unwrap().record
    @expect.expect(derived.key.subject).to_equal(Run(other.participant.run))
    @expect.expect(derived.trial.unwrap().participant).to_equal(f.run)
    @expect.expect(
      first.iter().any(o => o.record.key.occurrence.text == id.text),
    ).to_equal(true)
    let refused = try {
      f.service().collect(f.project, [derived])
      false
    } catch {
      @evidence.EvidenceError::InvalidObservation => true
      err => raise err
    }
    @expect.expect(refused).to_equal(true)
    f.service().collect(f.project, [f.check("independent")])
    f.service().collect_attempts(f.project, c.execution())
    let replay = f.review().observations
    @expect.expect(replay.length()).to_equal(first.length() + 1)
    @expect.expect(replay.iter().any(o => o.record == derived)).to_equal(true)
  })
}

///|
async test "a restored stream ignores unsynchronized stages and retains post-deadline events" {
  for offline in [false, true] {
    isolated(f => {
      let c = f.trial_case("check")
      let p = c.start()
      f.now = @app.UnixMillis(4000L)
      c.advance(
        f.run,
        AdvanceStage(
          stage=@app.WireStageId("deliver"),
          step=None,
          gate_satisfied=None,
        ),
      )
      if offline {
        f.now = c.request.window.end
      } else {
        c.trials().cancel(f.project, f.policy.owner_access, p.id)
      }
      c.advance(
        f.run,
        AdvanceStage(
          stage=@app.WireStageId("review"),
          step=None,
          gate_satisfied=None,
        ),
      )
      let svc = c.execution()
      let live = svc.sync_live_run(f.project, f.run)
      let rule = p.selection.pins[0].original
      guard live.plan().subscriptions
        .iter()
        .find_first(s => s.recipients.iter().any(r => r.rule == rule.id.text))
        is Some(sub) else {
        fail("missing restored subscription")
      }
      let checkpoint = @sources.Checkpoint(sub)
      @expect.expect(checkpoint.next_sequence()).to_equal(Some(3L))
      let records = @server.LiveRunStore::read_stream_from(
        c.store,
        f.project,
        f.run,
        3L,
      )
      let advanced = checkpoint.advance(sub, Records(records), f.now)
      guard advanced.pending() is Some(batch) else {
        fail("next stage was not delivered")
      }
      @expect.expect(batch.observation.occurrence).to_equal("stream/3")
      @expect.expect(svc.accept_trigger(batch).length()).to_equal(1)
      @expect.expect(advanced.ack(batch).pending()).to_equal(None)
    })
  }
}

///|
async test "a completed participant keeps the committed end even if the next read follows rollback" {
  for offline in [false, true] {
    isolated(f => {
      let c = f.trial_case("check")
      let p = c.start()
      let finished = @app.UnixMillis(4000L)
      f.now = finished
      c.advance(f.run, CompleteRun)
      f.now = if offline {
        c.request.window.end
      } else {
        @app.UnixMillis(5000L)
      }
      if !offline {
        c.trials().cancel(f.project, f.policy.owner_access, p.id)
      }
      let report = c.report(p)
      @expect.expect(report.comparisons[0].participation).to_equal(
        Some(Finished),
      )
      @expect.expect(report.comparisons[0].observed.map(o => o.until)).to_equal(
        Some(finished),
      )
      @expect.expect(report.comparisons[1].participation).to_equal(
        Some(Restored),
      )
    })
  }
}
