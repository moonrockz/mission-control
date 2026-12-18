///|
/// Admit the committed start through the authorized ports. The improvement
/// tests do not depend on the background poller's scan deadlines.
async fn TriggerRuntime::admit_committed_start(
  self : TriggerRuntime,
  project : @app.ProjectId,
  run : @app.LiveRunId,
) -> Unit {
  let ports = self.ports()
  guard (ports.bindings)() is [binding] &&
    binding.subscription.project == project &&
    binding.subscription.run == run &&
    (ports.recheck)(binding) else {
    fail("expected one authorized start subscription")
  }
  let sub = binding.subscription
  let checkpoint = @trigger_sources.Checkpoint(sub)
  guard checkpoint.next_sequence() is Some(next) else {
    fail("expected a run stream")
  }
  let records = self.app.live_runs.store.val.read_stream_from(
    project, run, next,
  )
  let sample = checkpoint.advance(sub, Records(records), (self.app.now)())
  guard sample.pending() is Some(batch) &&
    batch.observation.event is Started &&
    (ports.recheck)(binding) &&
    (ports.accept)(batch) else {
    fail("the committed start was not admitted")
  }
}

///|
async test "authorized runtime projects committed starts and closed checks once across restart" {
  with_case(c => {
    let ws = install_host_workflow(c.folder)
    let project = c.add(ws.to_string()).project.id
    let run = @app.LiveRunId("live")
    let checks = ControlledChecks()
    checks.configure(project, run, improvements=true)
    let host = checks.host(ws)
    let runtime = TriggerRuntime(c.app, host)
    ignore(c.call(@app.start_live_run, host_start(project, run)))
    runtime.admit_committed_start(project, run)
    runtime.pump()
    runtime.collect_improvements(project)
    let external : @evidence.Attempt = {
      provider: @evidence.Reference("provider"),
      repository: @evidence.Reference("repo"),
      check: @evidence.Reference("lint"),
      attempt: @evidence.Reference("second"),
    }
    let resumed = TriggerRuntime(c.app, {
      ..host,
      check_attempt: (_, _) => Some(external),
    })
    let first = resumed.service.history(project)[0].request
    let rule = first.rule
    ignore(
      resumed.service.handoff(
        project,
        { ..first.observation, occurrence: @execution.Reference("second"), },
        [
          {
            run,
            rule: rule.id,
            revision: rule.revision,
            source: rule.source,
            conditions: Match,
          },
        ],
      ),
    )
    ignore(TriggerObservationHost::watches(resumed))
    resumed.pump()
    resumed.collect_improvements(project)
    resumed.collect_improvements(project)
    guard checks.owner is Some(reader) else { fail("missing reader") }
    let view = resumed.improvements.review(project, reader)
    @expect.expect(view.observations.length()).to_equal(3)
    @expect.expect(view.observations[0].record.fact is Started(_)).to_equal(
      true,
    )
    @expect.expect(
      view.observations[1].record.fact
      is Check({ passed: true, attempt: None, }),
    ).to_equal(true)
    @expect.expect(view.observations[2].record.fact).to_equal(
      Check({ passed: true, attempt: Some(external), }),
    )
    @expect.expect(checks.calls.length()).to_equal(2)
  })
}

///|
async test "delivery evidence retains an unacknowledged sample without a matching action" {
  with_case(c => {
    let ws = install_host_workflow(c.folder)
    let project = c.add(ws.to_string()).project.id
    let run = @app.LiveRunId("delivery")
    let checks = ControlledChecks()
    checks.configure(project, run, improvements=true)
    let host = checks.host(ws)
    let runtime = TriggerRuntime(c.app, host)
    ignore(c.call(@app.start_live_run, host_start(project, run)))
    let observer = runtime.improvement_observer()
    let bindings = (observer.ports.bindings)()
    guard bindings
      .iter()
      .find_first(b => b.subscription.recipients[0].rule == "health")
      is Some(binding) else {
      fail("missing independent binding")
    }
    let sub = binding.subscription
    let size = @app.RunSize(
      commits=1,
      requirement_lines=0,
      delivery_lines=1,
      commits_after_delivery=0,
      requirement_lines_after_delivery=0,
    )
    let now = (c.app.now)()
    let checkpoint = @trigger_sources.Checkpoint(sub)
      .advance(sub, Metrics(@trigger_sources.Branch(OnPlan, size)), now)
      .advance(sub, Metrics(@trigger_sources.Branch(OffPlan, size)), now)
    guard checkpoint.pending() is Some(pending) else {
      fail("no health change")
    }
    let path = observer.checkpoint_path(binding)
    observer.save(path, checkpoint)
    let blocked = runtime.improvements.locks.runs_dir.to_string()
    @fs.write_file(blocked, "blocked", create_mode=CreateOrTruncate)
    observer.poll(now)
    @expect.expect(observer.read_checkpoint(binding, path).pending()).to_equal(
      Some(pending),
    )
    @fs.remove(blocked)
    let resumed = TriggerRuntime(c.app, host)
    let recovered = resumed.improvement_observer()
    recovered.poll(now)
    recovered.poll(now)
    @expect.expect(recovered.read_checkpoint(binding, path).pending()).to_equal(
      None,
    )
    guard checks.owner is Some(reader) else { fail("no owner") }
    let records = resumed.improvements.review(project, reader).observations
    @expect.expect(records.length()).to_equal(1)
    @expect.expect(records[0].record.fact).to_equal(Health(OffPlan))
    @expect.expect(checks.calls.length()).to_equal(0)
  })
}

///|
async test "a verdict retains its commit time after the run ended and the service restarted" {
  with_case(c => {
    let ws = install_host_workflow(c.folder)
    let project = c.add(ws.to_string()).project.id
    let run = @app.LiveRunId("late")
    let checks = ControlledChecks()
    checks.configure(project, run, improvements=true)
    let host = checks.host(ws)
    let runtime = TriggerRuntime(c.app, host)
    let now = Ref(@app.UnixMillis(1000L))
    let svc = TriggerExecution(
      dir=runtime.service.locks.runs_dir,
      workspace_roots=() => [ws],
      now=() => now.val,
    )
    let rule_id = @workflows.TriggerIdentity(
      @rdf.Iri(project.to_string()),
      @workflows.WorkflowName("host-flow"),
      @workflows.Trigger::parse(
        "{id: start, on: {event: run.started}, action: {kind: run_check, check: lint}, policy: automatic}",
      ).id,
    )
    let ref_ = @execution.Reference("v1")
    let rule = @execution.Rule(
      id=@execution.Reference(rule_id.to_string()),
      revision=ref_,
      source=ref_,
      action=EnlistAgent(@execution.Reference("delivery-manager")),
      cooldown_ms=0L,
      policy=Automatic,
    )
    svc.bind(project, run, ref_, 1L, Confirmed([rule]))
    let ids = svc.handoff(
      project,
      {
        observed: now.val,
        occurrence: ref_,
        inputs: [],
        event: Active,
        cause: Independent,
      },
      [{ run, rule: rule.id, revision: ref_, source: ref_, conditions: Match, }],
    )
    ignore(svc.reserve_next(project))
    ignore(svc.transact(project, _ => Some(Decided(ids[0], Allow(ref_)))))
    now.val = @app.UnixMillis(2000L)
    svc.advance(project, run, 2L, Completed)
    now.val = @app.UnixMillis(3000L)
    let verdict = @execution.verdict({
      "verdict": "continue",
      "reason": "ready",
    })
    ignore(
      svc.transact(project, _ => Some(Finished(ids[0], Role(ref_, verdict), []))),
    )
    let resumed = TriggerRuntime(c.app, host)
    resumed.collect_improvements(project)
    guard checks.owner is Some(reader) else { fail("no owner") }
    let records = resumed.improvements.review(project, reader).observations
    @expect.expect(records.length()).to_equal(1)
    @expect.expect(records[0].record.at).to_equal(now.val)
    @expect.expect(records[0].record.fact).to_equal(Verdict(Continue))
  })
}
