///|
priv struct AdoptForTest {
  run : @app.LiveRunId
  evidence : @execution.Reference
}

///|
impl TriggerDecisionPort for AdoptForTest with fn decide(self, _, operation) {
  match operation {
    Adopt(preview) if preview.before.run == self.run => Allow(self.evidence)
    _ => Unavailable
  }
}

///|
impl TriggerDecisionPort for AdoptForTest with fn conditions(_, _, _) {
  Unknown
}

///|
async test "run start pins local rules atomically without changing the stage digest" {
  let root = live_run_temp_folder("mc-trigger-bind-")
  defer remove_tree(root)
  let ws = root.child("ws")
  let dir = ws.child(".mission-control").child("workflows")
  @fs.mkdir(dir.to_string(), recursive=true, allow_exist=true)
  let path = dir.child("budget-flow.yaml").to_string()
  let yaml =
    #|workflow: budget-flow
    #|title: Budget flow
    #|initial: propose
    #|stages:
    #|  - id: propose
    #|    label: Propose
    #|  - id: deliver
    #|    label: Deliver
    #|transitions:
    #|  - from: propose
    #|    to: deliver
    #|triggers:
    #|  - id: original-rule
    #|    on:
    #|      event: run.health_changed
    #|      to: OffPlan
    #|    action:
    #|      kind: enlist_agent
    #|      role: delivery-manager
    #|    policy: automatic
    #|  - id: files
    #|    on: {event: filesystem.changed, root: worktree, patterns: ["**/*.md"], changes: [added]}
    #|    action: {kind: run_check, check: lint}
    #|    policy: automatic
    #|  - id: sibling
    #|    on: {event: filesystem.changed, root: worktree, patterns: ["**/*.md"], changes: [added]}
    #|    action: {kind: run_check, check: lint}
    #|    policy: automatic
  @fs.write_file(path, yaml, create_mode=CreateOrTruncate)
  let clock = wb_fixed_clock(1_700_000_000_000L)
  let project = @app.ProjectId("urn:mc:proj:trigger-test")
  let first = @app.LiveRunId("lr-first")
  let second = @app.LiveRunId("lr-second")
  let open_store = () => {
    let store : &LiveRunStore = JsonlLiveRunStore(
      runs_dir=root.child("runs"),
      workspace_roots=() => [ws],
      now=clock,
    )
    store
  }
  let store = open_store()
  let service = LiveRunService(store~, now=clock, publish=(_, _) => ())
  let request : @app.StartLiveRunRequest = {
    project,
    run_id: Some(first),
    binding: @app.LiveRunBinding(
      level=Change,
      branch=@app.LineName("feat/budget"),
    ),
    workflow: @app.WireWorkflowName("budget-flow"),
    stage: @app.WireStageId("propose"),
    step: None,
    policy: None,
  }
  let refused = try {
    ignore(
      service.start_live_run(
        { ..request, stage: @app.WireStageId("missing"), },
        ws,
      ),
    )
    false
  } catch {
    Refusal(_) => true
    e => raise e
  }
  @expect.expect(refused).to_equal(true)
  @expect.expect(store.stream_version(project, first)).to_equal(None)
  ignore(service.start_live_run(request, ws))
  @expect.expect(store.stream_version(project, first)).to_equal(Some(1L))
  service.close()
  @fs.write_file(
    path,
    yaml
    .replace_all(old="original-rule", new="revised-rule")
    .replace_all(old="sibling", new="replacement"),
    create_mode=CreateOrTruncate,
  )
  let reopened = LiveRunService(store=open_store(), now=clock, publish=(_, _) => {
    ()
  })
  defer @async.protect_from_cancel(() => reopened.close())
  ignore(reopened.start_live_run({ ..request, run_id: Some(second), }, ws))
  let advanced = reopened.advance_live_run(
    {
      project,
      run_id: first,
      action: AdvanceStage(
        stage=@app.WireStageId("deliver"),
        step=None,
        gate_satisfied=None,
      ),
      expected_version: None,
    },
    ws,
  )
  @expect.expect(advanced.workflow_drifted).to_equal(false)
  let original = reopened.trigger_binding(project, first)
  let revised = reopened.trigger_binding(project, second)
  let before = original.rules
  let after = revised.rules
  @expect.expect(before.length()).to_equal(3)
  @expect.expect(after.length()).to_equal(3)
  @expect.expect(before[0].id.to_string()).to_equal("original-rule")
  @expect.expect(after[0].id.to_string()).to_equal("revised-rule")
  @expect.expect(original.summary.workflow_digest).to_equal(
    revised.summary.workflow_digest,
  )
  let journal = TriggerExecution(
    dir=root.child("triggers"),
    live_runs=reopened,
    workspace_roots=() => [ws],
    now=clock,
  )
  let current = journal.sync_live_run(project, first)
  let saved = current.snapshot
  let latest = journal.sync_live_run(project, second).snapshot
  @expect.expect(saved.version).to_equal(advanced.summary.version)
  @expect.expect(saved.rules[0].canonical).to_equal(Some(before[0].canonical()))
  @expect.expect(saved.baseline(saved.rules[0].id)).to_equal(Some(1L))
  @expect.expect(latest.rules[0].canonical).to_equal(Some(after[0].canonical()))
  @expect.expect(journal.sync_live_run(project, first).snapshot).to_equal(saved)
  @expect.expect(saved.rules[0].action).to_equal(
    EnlistAgent(@execution.Reference("delivery-manager")),
  )
  let plan = current.plan()
  guard plan.subscriptions.iter().filter(s => s.source is Files(_)).next()
    is Some(sub) &&
    sub.source is Files(filter) else {
    fail("missing file subscription")
  }
  let initial = @trigger_sources.Snapshot(filter, {})
  let sample = @trigger_sources.Snapshot(filter, { "a file.md": "a".repeat(64) })
  let checkpoint = @trigger_sources.Checkpoint(sub)
    .advance(sub, Complete(initial), clock())
    .advance(sub, Complete(sample), clock())
  guard checkpoint.pending() is Some(handoff) else {
    fail("missing file handoff")
  }
  let ids = journal.accept_trigger(handoff)
  @expect.expect(ids.length()).to_equal(2)
  @expect.expect(journal.accept_trigger(handoff)).to_equal(ids)
  guard journal.reserve_next(project) is Some(attempt) else {
    fail("missing request")
  }
  @expect.expect(attempt.request.id).to_equal(ids[0])
  let write = trigger_file_write(
    current.summary,
    Worktree,
    "a file.md",
    "a".repeat(64),
  )
  @expect.expect(attempt.request.observation.cause).to_equal(
    Write(write.artifact, write.fingerprint),
  )
  guard journal.reserve_next(project) is Some(other) else {
    fail("missing sibling")
  }
  @expect.expect(other.request.id).to_equal(ids[1])
  @expect.expect(journal.reserve_next(project)).to_equal(None)
  let preview : @execution.Preview = { before: saved, after: latest.rules, }
  let decision = journal.adopt(project, [preview], _ => latest.rules)
  @expect.expect(decision).to_equal([Refused])
  @expect.expect(journal.sync_live_run(project, first).snapshot).to_equal(saved)
  let authority : AdoptForTest = {
    run: first,
    evidence: @execution.Reference("approved-adoption"),
  }
  let approved = TriggerExecution(
    dir=root.child("triggers"),
    live_runs=reopened,
    workspace_roots=() => [ws],
    now=clock,
    decision=authority,
  )
  let broken = @execution.Rule(
    id=latest.rules[0].id,
    revision=latest.rules[0].revision,
    action=RunCheck(@execution.Reference("other")),
    source=latest.rules[0].source,
    policy=Automatic,
    cooldown_ms=0L,
    canonical=after[0].canonical(),
  )
  let invalid : @execution.Preview = { before: saved, after: [broken], }
  @expect.expect(approved.adopt(project, [invalid], _ => [broken])).to_equal([
    Refused,
  ])
  @expect.expect(approved.sync_live_run(project, first).snapshot).to_equal(
    saved,
  )
  let detached = TriggerExecution(
    dir=root.child("triggers"),
    workspace_roots=() => [ws],
    now=clock,
    decision=authority,
  )
  try detached.adopt(project, [preview], _ => latest.rules) catch {
    TriggerExecutionError::ControlRefused => ()
    err => raise err
  } noraise {
    _ => fail("a detached journal must not adopt rules for a live run")
  }
  let adopted = approved.adopt(project, [preview], _ => latest.rules)
  @expect.expect(adopted).to_equal([Adopted])
  let replay = journal.sync_live_run(project, first).snapshot
  @expect.expect(replay.rules).to_equal(latest.rules)
  @expect.expect(journal.sync_live_run(project, second).snapshot).to_equal(
    latest,
  )
  @expect.expect(reopened.trigger_binding(project, first).rules).to_equal(
    before,
  )
  let resumed = journal.sync_live_run(project, first)
  guard resumed.plan().subscriptions.iter().find_first(s => s.key == sub.key)
    is Some(unchanged) else {
    fail("the unchanged file rule lost its shared checkpoint")
  }
  let pending = @trigger_sources.Checkpoint::restore(
    unchanged,
    checkpoint.encode(),
  )
  guard pending.pending() is Some(retry) else {
    fail("lost an unacknowledged observation")
  }
  @expect.expect(journal.accept_trigger(retry)).to_equal([ids[0]])
  @expect.expect(journal.reserve_next(project)).to_equal(None)
  let stale : @execution.Preview = { before: replay, after: saved.rules, }
  ignore(
    reopened.advance_live_run(
      { project, run_id: first, action: CompleteRun, expected_version: None, },
      ws,
    ),
  )
  @expect.expect(approved.adopt(project, [stale], _ => saved.rules)).to_equal([
    Stale,
  ])
  @expect.expect(approved.dispatch(project, ids[0])).to_equal(None)
  let terminal = journal.sync_live_run(project, first)
  @expect.expect(terminal.snapshot.life).to_equal(Completed)
  @expect.expect(terminal.plan().subscriptions.is_empty()).to_equal(true)
  let audit = reopened.list_run_audit({ project, run_id: first, })
  @expect.expect(audit.to_json().stringify().contains("original-rule")).to_equal(
    false,
  )
}

///|
async test "trigger identity uses the committed stage path and rejects broken ancestry" {
  let project = @app.ProjectId("urn:mc:proj:nested")
  let clock = wb_fixed_clock(1_700_000_000_000L)
  let store : &LiveRunStore = InMemoryLiveRunStore(now=clock)
  let service = LiveRunService(store~, now=clock, publish=(_, _) => ())
  defer @async.protect_from_cancel(() => service.close())
  let text =
    #|id: validate
    #|on: {event: run.started}
    #|action: {kind: run_check, check: lint}
    #|policy: automatic
  let rule = @workflows.Trigger::parse(text)
  let root = @app.LiveRunId("root")
  ignore(
    store.append(project, root, NoStream, [
      wb_sample_start_event(project, root, clock()),
    ]),
  )
  for
    (name, parent, stage) in [
      ("middle", "root", "review"),
      ("first", "middle", "ui"),
      ("second", "middle", "server"),
      ("cycle", "cycle", "ui"),
      ("orphan", "missing", "ui"),
    ] {
    let id = @app.LiveRunId(name)
    let child : @runs.LiveRunEvent = RunStarted(
      project~,
      run_id=id,
      binding=@app.LiveRunBinding(
        level=SubWorkflow,
        parent_run_id=@app.LiveRunId(parent),
        parent_stage_id=@app.WireStageId(stage),
      ),
      workflow=@app.WireWorkflowName("checks"),
      workflow_digest=@app.WorkflowDigest("sha256:" + "b".repeat(64)),
      initial_triggers=[rule],
      stage=@app.WireStageId("verify"),
      step=None,
      policy=None,
      started_at=clock(),
    )
    ignore(store.append(project, id, NoStream, [child]))
  }
  let first = service.trigger_binding(project, @app.LiveRunId("first"))
  let second = service.trigger_binding(project, @app.LiveRunId("second"))
  let expected = @workflows.TriggerIdentity(
    @rdf.Iri(project.to_string()),
    @workflows.WorkflowName("checks"),
    rule.id,
    parents=[
      (
        @workflows.WorkflowName("openspec-sdlc-v1"),
        @workflows.StageId("review"),
      ),
      (@workflows.WorkflowName("checks"), @workflows.StageId("ui")),
    ],
  )
  @expect.expect(first.identity(rule.id)).to_equal(expected)
  @expect.expect(second.identity(rule.id) == expected).to_equal(false)
  @expect.expect(service.trigger_binding(project, root).rules.is_empty()).to_equal(
    true,
  )
  for invalid in ["cycle", "orphan"] {
    let run = @app.LiveRunId(invalid)
    let refused = try {
      ignore(service.trigger_binding(project, run))
      false
    } catch {
      Refusal(_) => true
    }
    @expect.expect(refused).to_equal(true)
  }
}

///|
async test "file observer recovers a lost journal acknowledgment after a denied scan" {
  let root = live_run_temp_folder("mc-trigger-observer-")
  defer remove_tree(root)
  let ws = root.child("worktree")
  @fs.mkdir(ws.to_string())
  let clock = wb_fixed_clock(100000L)
  let project = @app.ProjectId("urn:mc:proj:reports")
  let run = @app.LiveRunId("report-run")
  let store : &LiveRunStore = InMemoryLiveRunStore(now=clock)
  let service = LiveRunService(store~, now=clock, publish=(_, _) => ())
  defer @async.protect_from_cancel(() => service.close())
  let yaml =
    #|id: reports
    #|on: {event: filesystem.changed, root: worktree, patterns: ["**/*.md"], changes: [added], debounce: 1s}
    #|action: {kind: run_check, check: lint}
    #|policy: automatic
  let start : @runs.LiveRunEvent = RunStarted(
    project~,
    run_id=run,
    binding=@app.LiveRunBinding(
      level=Change,
      branch=@app.LineName("feat/reports"),
    ),
    workflow=@app.WireWorkflowName("reports"),
    workflow_digest=@app.WorkflowDigest("sha256:" + "c".repeat(64)),
    initial_triggers=[@workflows.Trigger::parse(yaml)],
    stage=@app.WireStageId("verify"),
    step=None,
    policy=None,
    started_at=clock(),
  )
  ignore(store.append(project, run, NoStream, [start]))
  let open_journal = () => {
    TriggerExecution(
      dir=root.child("journal"),
      live_runs=service,
      workspace_roots=() => [ws],
      now=wb_fixed_clock(200000L),
    )
  }
  let permitted = Ref(true)
  let coverage : Array[TriggerCoverage] = []
  let receipts : Array[ReadOnlyArray[@execution.Reference]] = []
  let observer = fn(journal : TriggerExecution, fresh : Bool) {
    let ports = TriggerSourcePorts(
      bindings=() => {
        let plan = journal.sync_live_run(project, run).plan()
        plan.subscriptions.map(subscription => TriggerBinding::{
          subscription,
          worktree: ws,
          fresh,
        })
      },
      permit=(binding, observed_root) => {
        if permitted.val && observed_root is Worktree {
          Some(binding.worktree)
        } else {
          None
        }
      },
      accept=batch => {
        guard permitted.val else { return false }
        receipts.push(journal.accept_trigger(batch))
        receipts.length() > 1
      },
      report=(_, status) => coverage.push(status),
    )
    TriggerObserver(ports, store, root.child("instance"), FakeMachine(), roots=() => {
      [ws]
    })
  }
  let journal = open_journal()
  let first = observer(journal, true)
  first.poll(clock())
  @expect.expect(coverage).to_equal([Current(Some(clock()))])
  @fs.write_file(ws.child("report.md").to_string(), "report bytes")
  @fs.write_file(ws.child("unrelated.txt").to_string(), "unrelated")
  permitted.val = false
  first.poll(@app.UnixMillis(102000L))
  @expect.expect(coverage[1] is ScanFailed(Refused, _, _)).to_equal(true)
  @expect.expect(journal.reserve_next(project)).to_equal(None)
  permitted.val = true
  first.poll(@app.UnixMillis(140000L))
  @expect.expect(receipts.length()).to_equal(0)
  first.poll(@app.UnixMillis(142000L))
  @expect.expect(coverage[3]).to_equal(AwaitingReceipt)
  guard journal.reserve_next(project) is Some(attempt) else {
    fail("absent reservation")
  }
  @expect.expect(receipts[0]).to_equal([attempt.request.id])
  let recovered = open_journal()
  let restarted = observer(recovered, false)
  restarted.poll(@app.UnixMillis(160000L))
  restarted.poll(@app.UnixMillis(162000L))
  @expect.expect(receipts.length()).to_equal(2)
  @expect.expect(receipts[1]).to_equal(receipts[0])
  @expect.expect(recovered.reserve_next(project)).to_equal(None)
  @expect.expect(recovered.history(project).length()).to_equal(1)
  @expect.expect(recovered.dispatch(project, attempt.request.id)).to_equal(None)
  let write = trigger_file_write(
    recovered.sync_live_run(project, run).summary,
    Worktree,
    "report.md",
    @runs.sha256_hex(b"report bytes"),
  )
  @expect.expect(attempt.request.observation.cause).to_equal(
    Write(write.artifact, write.fingerprint),
  )
}
