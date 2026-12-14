// Unit tests for pure live-run decider, key codecs, workflow binding,
// Change 2 model-policy integration, schema v1 JSONL envelope codec, and
// read-only RunsReport overlay.

///|
fn make_sample_workflow() -> @workflows.EffectiveWorkflow raise {
  let yaml =
    #|workflow: standard-flow
    #|title: Standard flow
    #|initial: propose
    #|stages:
    #|  - id: propose
    #|    label: Propose
    #|    steps:
    #|      - id: design
    #|        label: Design
    #|  - id: refine
    #|    label: Refine
    #|    steps:
    #|      - id: implement
    #|        label: Implement
    #|  - id: deliver
    #|    label: Deliver
    #|    workflows:
    #|      - openspec-sdlc-v1
    #|    steps:
    #|      - id: review
    #|        label: Review
    #|        model:
    #|          different-family-from: implement
    #|transitions:
    #|  - from: propose
    #|    to: refine
    #|  - from: refine
    #|    to: deliver
    #|    gate: ready
  let pack = @workflows.WorkflowPack::parse(yaml)
  match pack {
    Defines(def) => def.effective()
    Changes(_) => fail("expected definition")
  }
}

///|
test "sha256_hex matches FIPS 180-4 test vectors and workflow_digest is deterministic" {
  assert_eq(
    @runs.sha256_hex(b""),
    "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
  )
  assert_eq(
    @runs.sha256_hex(b"abc"),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  )
  let wf = make_sample_workflow()
  let d1 = @runs.workflow_digest(wf)
  let d2 = @runs.workflow_digest(wf)
  assert_eq(d1, d2)
  assert_true(d1.to_string().has_prefix("sha256:"))
}

///|
test "bijective key codecs avoid hyphen, case, and reserved-name collisions" {
  let p_a = @app.ProjectId("urn:mc:proj:a")
  let p_ab = @app.ProjectId("urn:mc:proj:a-b")
  let r_bc = @app.LiveRunId("b-c")
  let r_c = @app.LiveRunId("c")
  assert_not_eq(
    @runs.encode_composite_run_key(p_a, r_bc),
    @runs.encode_composite_run_key(p_ab, r_c),
  )
  assert_eq(
    @runs.decode_composite_run_key(@runs.encode_composite_run_key(p_a, r_bc)),
    Some((p_a, r_bc)),
  )
  assert_eq(
    @runs.decode_composite_run_key(@runs.encode_composite_run_key(p_ab, r_c)),
    Some((p_ab, r_c)),
  )

  let upper = @app.LiveRunId("RunA")
  let lower = @app.LiveRunId("runa")
  let k_upper = @runs.run_stream_name(upper)
  let k_lower = @runs.run_stream_name(lower)
  assert_not_eq(k_upper, k_lower)
  assert_eq(k_upper.to_lower(), k_upper)
  assert_eq(@runs.decode_run_stream_name(k_upper), Some(upper))
  assert_eq(@runs.decode_run_stream_name(k_lower), Some(lower))

  let with_under = @app.LiveRunId("A_b-1")
  assert_eq(
    @runs.decode_run_key(@runs.encode_run_key(with_under)),
    Some(with_under),
  )

  // Windows reserved names get p_ / r_ prefixes.
  let p_con = @app.ProjectId("urn:mc:proj:con")
  assert_eq(@runs.project_store_dir_name(p_con), "p_con")
  assert_eq(@runs.run_stream_name(@app.LiveRunId("nul")), "r_nul")
}

///|
test "decider validates transitions, ready gate, undeclared sub-workflow, and open children" {
  let wf = make_sample_workflow()
  let proj = @app.ProjectId("urn:mc:proj:payments-11223344")
  let run_id = @app.LiveRunId("lr-campaign-1")
  let binding = @app.LiveRunBinding(
    level=Campaign,
    work_item=@app.WorkItemRef("issue#117"),
  )
  let catalog = @runs.default_model_catalog()
  let now = @app.UnixMillis(1_700_000_000_000L)

  let started = @runs.live_run_decide(
    StartRun(
      project=proj,
      run_id~,
      binding~,
      workflow_name=@app.WireWorkflowName("standard-flow"),
      effective_workflow=wf,
      stage=@app.WireStageId("propose"),
      step=Some(@app.WireStepId("design")),
      policy=None,
      catalog~,
      upper_stack=@model_policy.PolicyStack::empty(),
      hierarchy=@runs.HierarchyContext::empty(),
      now~,
    ),
    @runs.LiveRunState::initial(),
  )
  guard started is Ok(ev1) else { fail("expected start ok") }
  let s1 = @runs.fold_live_run_events(ev1[:])
  assert_eq(s1.status(), Active)
  assert_eq(s1.workflow_digest(), Some(@runs.workflow_digest(wf)))

  // Undeclared jump propose -> deliver fails with InvalidStageTransition.
  let bad_jump = @runs.live_run_decide(
    AdvanceStage(
      effective_workflow=wf,
      stage=@app.WireStageId("deliver"),
      step=None,
      gate_satisfied=None,
      now~,
    ),
    s1,
  )
  assert_true(bad_jump is Err(InvalidStageTransition(..)))

  // Valid propose -> refine succeeds.
  let to_refine = @runs.live_run_decide(
    AdvanceStage(
      effective_workflow=wf,
      stage=@app.WireStageId("refine"),
      step=Some(@app.WireStepId("implement")),
      gate_satisfied=None,
      now~,
    ),
    s1,
  )
  guard to_refine is Ok(ev2) else { fail("expected refine ok") }
  let s2 = @runs.fold_live_run_events_from(s1, ev2[:])

  // Gated refine -> deliver without gate fails with GateNotSatisfied.
  let no_gate = @runs.live_run_decide(
    AdvanceStage(
      effective_workflow=wf,
      stage=@app.WireStageId("deliver"),
      step=None,
      gate_satisfied=None,
      now~,
    ),
    s2,
  )
  assert_true(no_gate is Err(GateNotSatisfied(required_gate="ready", ..)))

  // With gate_satisfied = ready succeeds.
  let with_gate = @runs.live_run_decide(
    AdvanceStage(
      effective_workflow=wf,
      stage=@app.WireStageId("deliver"),
      step=Some(@app.WireStepId("review")),
      gate_satisfied=Some(@app.WireGateId("ready")),
      now~,
    ),
    s2,
  )
  guard with_gate is Ok(ev3) else { fail("expected gated transition ok") }
  let s3 = @runs.fold_live_run_events_from(s2, ev3[:])
  assert_eq(s3.stage(), Some(@app.WireStageId("deliver")))

  // Undeclared SubWorkflow is refused with UndeclaredSubWorkflow.
  let parent_snap : @runs.ParentRunSnapshot = {
    project: proj,
    run_id,
    level: Campaign,
    status: Active,
    workflow: wf,
    ancestor_ids: [],
  }
  let sub_binding = @app.LiveRunBinding(
    level=SubWorkflow,
    parent_run_id=run_id,
    parent_stage_id=@app.WireStageId("deliver"),
  )
  let bad_sub = @runs.live_run_decide(
    StartRun(
      project=proj,
      run_id=@app.LiveRunId("lr-sub-1"),
      binding=sub_binding,
      workflow_name=@app.WireWorkflowName("standard-flow"),
      effective_workflow=wf,
      stage=@app.WireStageId("propose"),
      step=None,
      policy=None,
      catalog~,
      upper_stack=@model_policy.PolicyStack::empty(),
      hierarchy={ parent: Some(parent_snap), open_child_count: 0, },
      now~,
    ),
    @runs.LiveRunState::initial(),
  )
  assert_true(bad_sub is Err(UndeclaredSubWorkflow(..)))

  // Completion with open children fails with OpenChildrenRemain.
  let blocked_complete = @runs.live_run_decide(
    CompleteRun(hierarchy={ parent: None, open_child_count: 1, }, now~),
    s3,
  )
  assert_eq(blocked_complete, Err(OpenChildrenRemain(open_child_count=1)))
}

///|
test "model policy narrowing, authoritative step evaluation, and multi-block resolution" {
  let wf = make_sample_workflow()
  let proj = @app.ProjectId("urn:mc:proj:payments-11223344")
  let run_id = @app.LiveRunId("lr-change-3")
  let binding = @app.LiveRunBinding(
    level=Change,
    branch=@app.LineName("feat/live-runs"),
  )
  let catalog = @runs.default_model_catalog()
  let now = @app.UnixMillis(1_700_000_000_000L)

  // Workspace excludes *-preview* and sets default claude/claude-sonnet-4.6.
  let ws_layer = @runs.parse_policy_layer_yaml(
    "workspace", "default: claude/claude-sonnet-4.6\nexclude:\n  - id: \"*-preview*\"\n",
  )
  let upper_stack = @runs.compose_policy_stack(workspace=ws_layer)

  // Attempt to re-allow a preview model is rejected with ModelPolicyWidening.
  let widening = @model_policy.parse_level_policy_yaml(
    "allow:\n  - id: \"gpt-5-preview\"\n",
  )
  let rej = @runs.live_run_decide(
    StartRun(
      project=proj,
      run_id~,
      binding~,
      workflow_name=@app.WireWorkflowName("standard-flow"),
      effective_workflow=wf,
      stage=@app.WireStageId("refine"),
      step=Some(@app.WireStepId("implement")),
      policy=Some(widening),
      catalog~,
      upper_stack~,
      hierarchy=@runs.HierarchyContext::empty(),
      now~,
    ),
    @runs.LiveRunState::initial(),
  )
  assert_true(rej is Err(ModelPolicyWidening(..)))

  // Valid narrowing allowing provider: claude succeeds.
  let run_policy = @model_policy.parse_level_policy_yaml(
    "allow:\n  - provider: claude\n",
  )
  let started = @runs.live_run_decide(
    StartRun(
      project=proj,
      run_id~,
      binding~,
      workflow_name=@app.WireWorkflowName("standard-flow"),
      effective_workflow=wf,
      stage=@app.WireStageId("refine"),
      step=Some(@app.WireStepId("implement")),
      policy=Some(run_policy),
      catalog~,
      upper_stack~,
      hierarchy=@runs.HierarchyContext::empty(),
      now~,
    ),
    @runs.LiveRunState::initial(),
  )
  guard started is Ok(ev1) else { fail("expected start ok") }
  let s1 = @runs.fold_live_run_events(ev1[:])

  // Authoritative step recording selects claude/claude-sonnet-4.6.
  let full_stack = @runs.compose_policy_stack(workspace=ws_layer, run_layers=[
    @runs.make_policy_layer("run:lr-change-3", run_policy),
  ])
  let all_avail = @model_policy.all_catalog_available(catalog)
  let step1 = @runs.live_run_decide(
    RecordStep(
      effective_workflow=wf,
      stage=@app.WireStageId("refine"),
      step=@app.WireStepId("implement"),
      actor=Some(@app.ActorRef("role:engineer")),
      outcome=Succeeded,
      detail=None,
      catalog~,
      available=all_avail,
      full_stack~,
      next_action_item_id=@app.ActionItemId("blk-1"),
      now~,
    ),
    s1,
  )
  guard step1 is Ok(ev2) else { fail("expected step ok") }
  assert_true(ev2[0] is StepExecutionRecorded(..))
  let s2 = @runs.fold_live_run_events_from(s1, ev2[:])
  assert_eq(s2.status(), Active)

  // Unavailable default blocks fail-closed without fallback even when another allowed model is available!
  let only_opus = [
    @model_policy.ExactModelSelector::parse_shorthand("claude/claude-opus-4.6"),
  ]
  let blocked1 = @runs.live_run_decide(
    RecordStep(
      effective_workflow=wf,
      stage=@app.WireStageId("refine"),
      step=@app.WireStepId("implement"),
      actor=None,
      outcome=Succeeded,
      detail=None,
      catalog~,
      available=ReadOnlyArray::from_array(only_opus),
      full_stack~,
      next_action_item_id=@app.ActionItemId("blk-1"),
      now~,
    ),
    s2,
  )
  guard blocked1 is Ok(ev3) else { fail("expected StepBlocked") }
  assert_true(ev3[0] is StepBlocked(..))
  let s3 = @runs.fold_live_run_events_from(s2, ev3[:])
  assert_eq(s3.status(), Blocked)
  assert_eq(s3.open_blocked().length(), 1)

  // Second block keeps status Blocked with 2 open items.
  let blocked2 = @runs.live_run_decide(
    RecordStep(
      effective_workflow=wf,
      stage=@app.WireStageId("refine"),
      step=@app.WireStepId("implement"),
      actor=None,
      outcome=Succeeded,
      detail=None,
      catalog~,
      available=ReadOnlyArray::from_array(only_opus),
      full_stack~,
      next_action_item_id=@app.ActionItemId("blk-2"),
      now~,
    ),
    s3,
  )
  guard blocked2 is Ok(ev4) else { fail("expected second StepBlocked") }
  let s4 = @runs.fold_live_run_events_from(s3, ev4[:])
  assert_eq(s4.open_blocked().length(), 2)

  // Resolving 1 of 2 keeps Blocked; resolving 2nd returns to Active.
  let res1 = @runs.live_run_decide(
    ResolveBlockedAction(
      action_item_id=@app.ActionItemId("blk-1"),
      resolution="Fixed first",
      now~,
    ),
    s4,
  )
  guard res1 is Ok(ev5) else { fail("expected resolve 1 ok") }
  let s5 = @runs.fold_live_run_events_from(s4, ev5[:])
  assert_eq(s5.status(), Blocked)
  assert_eq(s5.open_blocked().length(), 1)

  let res2 = @runs.live_run_decide(
    ResolveBlockedAction(
      action_item_id=@app.ActionItemId("blk-2"),
      resolution="Fixed second",
      now~,
    ),
    s5,
  )
  guard res2 is Ok(ev6) else { fail("expected resolve 2 ok") }
  let s6 = @runs.fold_live_run_events_from(s5, ev6[:])
  assert_eq(s6.status(), Active)
  assert_eq(s6.open_blocked().length(), 0)
}

///|
test "schema_version 1 codec round-trips, handles omitted optional fields, and refuses schema_version 2" {
  let proj = @app.ProjectId("urn:mc:proj:payments-11223344")
  let run_id = @app.LiveRunId("lr-v1-test")
  let now = @app.UnixMillis(1_775_044_800_123L)
  let iso = @runs.unix_millis_to_iso8601(now)
  assert_eq(@runs.iso8601_to_unix_millis(iso), Some(now))

  let stored : @runs.StoredLiveRunEvent = {
    sequence: 1L,
    recorded_at: now,
    event: RunStarted(
      project=proj,
      run_id~,
      binding=@app.LiveRunBinding(
        level=Campaign,
        work_item=@app.WorkItemRef("issue#117"),
      ),
      workflow=@app.WireWorkflowName("standard-flow"),
      workflow_digest=@app.WorkflowDigest("sha256:" + "a".repeat(64)),
      initial_triggers=[],
      stage=@app.WireStageId("propose"),
      step=None,
      policy=None,
      started_at=now,
    ),
  }
  let encoded = @runs.encode_live_run_envelope_string(stored)
  assert_true(encoded.contains("\"schema_version\":1"))
  assert_true(encoded.contains("\"RunStarted\""))
  assert_false(encoded.contains("\"kind\""))
  assert_false(encoded.contains("\"type\""))
  let decoded = @runs.decode_live_run_envelope_string(encoded, stream="s1")
  assert_eq(decoded, stored)

  // Older v1 envelope omitting optional fields (`step`, `policy`, `started_at`).
  let minimal_v1 =
    #|{"schema_version":1,"sequence":1,"recorded_at":"2026-04-01T12:00:00.000Z","event":{"RunStarted":{"project":"urn:mc:proj:payments-11223344","run_id":"lr-v1-test","binding":{"level":"Campaign","work_item":"issue#117"},"workflow":"standard-flow","workflow_digest":"sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","stage":"propose"}}}
  let decoded_min = @runs.decode_live_run_envelope_string(
    minimal_v1,
    stream="s1",
  )
  assert_eq(decoded_min.sequence, 1L)
  assert_true(decoded_min.event is RunStarted(step=None, policy=None, ..))
  assert_true(
    @runs.fold_live_run_events([decoded_min.event])
    .initial_triggers()
    .is_empty(),
  )
  assert_false(encoded.contains("trigger_snapshot"))

  // Unknown future schema_version: 2 fails closed with UnsupportedEventSchemaVersion.
  let future_v2 =
    #|{"schema_version":2,"sequence":4,"recorded_at":"2026-04-01T12:00:00.000Z","event":{"RunCompleted":{}}}
  let refused = try
    @runs.decode_live_run_envelope_string(future_v2, stream="s1")
  catch {
    UnsupportedEventSchemaVersion(found=2, supported=1, sequence=4L, ..) => true
    _ => false
  } noraise {
    _ => false
  }
  assert_true(refused)
}

///|
test "overlay_live_runs matches by branch then change and degrades gracefully when unavailable" {
  let proj = @app.ProjectId("urn:mc:proj:payments-11223344")
  let branch = @app.LineName("feat/live-runs")
  let change = @app.ChangeName("add-live-workflow-runs")
  let now = @app.UnixMillis(5000L)
  let branch_run = @app.Run::Run(
    name=@app.RunName::of_branch(branch),
    kind=Change,
    branch=Some(branch),
    changes=[@app.ChangeTasks::no_file(change)],
    size=Some(
      @app.RunSize::RunSize(
        commits=1,
        requirement_lines=10,
        delivery_lines=20,
        commits_after_delivery=0,
        requirement_lines_after_delivery=0,
      ),
    ),
    last_commit_at=now,
    pull_request=None,
    health=OnPlan,
  )
  let base_report = @app.RunsReport::RunsReport(
    base=@app.LineName("main"),
    base_updated_at=now,
    base_time_source=TipCommit,
    pull_requests=Unknown("offline"),
    open_pull_requests=[],
    runs=[branch_run],
    parked=[],
    recent_merges=[],
  )
  let live_change : @app.LiveRunSummary = {
    project: proj,
    run_id: @app.LiveRunId("lr-change-3"),
    binding: @app.LiveRunBinding(level=Change, branch~),
    workflow: @app.WireWorkflowName("standard-flow"),
    workflow_digest: @app.WorkflowDigest("sha256:" + "b".repeat(64)),
    stage: @app.WireStageId("implement"),
    step: None,
    status: Active,
    version: 2L,
    open_blocked_count: 0,
    audit_count: 2,
    last_model_audit: None,
    created_at: now,
    updated_at: now,
  }
  let live_campaign : @app.LiveRunSummary = {
    project: proj,
    run_id: @app.LiveRunId("lr-campaign-1"),
    binding: @app.LiveRunBinding(
      level=Campaign,
      work_item=@app.WorkItemRef("issue#117"),
    ),
    workflow: @app.WireWorkflowName("product-lifecycle"),
    workflow_digest: @app.WorkflowDigest("sha256:" + "c".repeat(64)),
    stage: @app.WireStageId("deliver"),
    step: None,
    status: Active,
    version: 1L,
    open_blocked_count: 0,
    audit_count: 1,
    last_model_audit: None,
    created_at: now,
    updated_at: now,
  }
  let enriched = @runs.overlay_live_runs(
    base_report,
    Known([live_change, live_campaign]),
  )
  assert_eq(enriched.runs.length(), 1)
  assert_eq(enriched.runs[0].health, OnPlan)
  assert_true(
    enriched.runs[0].live is Some({ run_id, .. }) &&
    run_id == @app.LiveRunId("lr-change-3"),
  )
  assert_true(enriched.live_runs is Known(items) && items.length() == 2)

  // Degraded store preserves derived runs intact.
  let degraded = @runs.overlay_live_runs(
    base_report,
    Unavailable("UnsupportedEventSchemaVersion"),
  )
  assert_eq(degraded.runs.length(), 1)
  assert_eq(degraded.runs[0].live, None)
  assert_eq(degraded.live_runs, Unavailable("UnsupportedEventSchemaVersion"))
}

///|
test "RecordStep requires an enabled declared step on every stage (empty stage, unknown step, disabled step)" {
  let yaml =
    #|workflow: step-strict-flow
    #|title: Step strict flow
    #|initial: empty-stage
    #|stages:
    #|  - id: empty-stage
    #|    label: Empty stage
    #|  - id: with-steps
    #|    label: With steps
    #|    steps:
    #|      - id: active-step
    #|        label: Active step
    #|      - id: disabled-step
    #|        label: Disabled step
    #|        enabled: false
    #|transitions:
    #|  - from: empty-stage
    #|    to: with-steps
  let pack = @workflows.WorkflowPack::parse(yaml)
  let wf = match pack {
    Defines(def) => def.effective()
    Changes(_) => fail("expected definition")
  }
  let catalog = @runs.default_model_catalog()
  let available = @model_policy.all_catalog_available(catalog)
  let now = @app.UnixMillis(1_700_000_000_000L)
  let default_pol = @runs.level_policy_from_wire({
    default_model: Some(
      @app.WireExactModelSelector(provider="claude", id="claude-sonnet-4.6"),
    ),
    allow: [],
    exclude: [],
    different_family_from: [],
    different_model_from: [],
    rego_source: None,
  })
  let full_stack = @runs.compose_policy_stack(run_layers=[
    @runs.make_policy_layer("run", default_pol),
  ])
  let start_events = match
    @runs.live_run_decide(
      StartRun(
        project=@app.ProjectId("urn:mc:proj:payments-a1b2c3d4"),
        run_id=@app.LiveRunId("lr-strict"),
        binding=@app.LiveRunBinding(
          level=Change,
          branch=@app.LineName("feat/steps"),
        ),
        workflow_name=@app.WireWorkflowName("step-strict-flow"),
        effective_workflow=wf,
        stage=@app.WireStageId("empty-stage"),
        step=None,
        policy=Some(default_pol),
        catalog~,
        upper_stack=@runs.compose_policy_stack(),
        hierarchy=@runs.HierarchyContext::empty(),
        now~,
      ),
      @runs.LiveRunState::initial(),
    ) {
    Ok(evs) => evs
    Err(rej) => fail("unexpected start failure: \{rej.message()}")
  }
  let state = @runs.fold_live_run_events(start_events[:])

  // 1. Stage with NO declared steps rejects any step ID.
  let empty_res = @runs.live_run_decide(
    RecordStep(
      effective_workflow=wf,
      stage=@app.WireStageId("empty-stage"),
      step=@app.WireStepId("anything"),
      actor=None,
      outcome=Succeeded,
      detail=None,
      catalog~,
      available~,
      full_stack~,
      next_action_item_id=state.next_action_item_id(),
      now~,
    ),
    state,
  )
  assert_true(empty_res is Err(UnknownOrDisabledStep(..)))

  // Advance from `empty-stage` to `with-steps` before testing steps in `with-steps`.
  let adv_events = match
    @runs.live_run_decide(
      AdvanceStage(
        effective_workflow=wf,
        stage=@app.WireStageId("with-steps"),
        step=None,
        gate_satisfied=None,
        now~,
      ),
      state,
    ) {
    Ok(evs) => evs
    Err(rej) => fail("unexpected advance failure: \{rej.message()}")
  }
  let all_events : Array[@runs.LiveRunEvent] = []
  for ev in start_events {
    all_events.push(ev)
  }
  for ev in adv_events {
    all_events.push(ev)
  }
  let with_steps_state = @runs.fold_live_run_events(all_events[:])

  // 2. Unknown step on a stage with steps is rejected.
  let unknown_res = @runs.live_run_decide(
    RecordStep(
      effective_workflow=wf,
      stage=@app.WireStageId("with-steps"),
      step=@app.WireStepId("nonexistent"),
      actor=None,
      outcome=Succeeded,
      detail=None,
      catalog~,
      available~,
      full_stack~,
      next_action_item_id=with_steps_state.next_action_item_id(),
      now~,
    ),
    with_steps_state,
  )
  assert_true(unknown_res is Err(UnknownOrDisabledStep(..)))

  // 3. Disabled step (`enabled: false`) is rejected.
  let disabled_res = @runs.live_run_decide(
    RecordStep(
      effective_workflow=wf,
      stage=@app.WireStageId("with-steps"),
      step=@app.WireStepId("disabled-step"),
      actor=None,
      outcome=Succeeded,
      detail=None,
      catalog~,
      available~,
      full_stack~,
      next_action_item_id=with_steps_state.next_action_item_id(),
      now~,
    ),
    with_steps_state,
  )
  assert_true(disabled_res is Err(UnknownOrDisabledStep(..)))

  // 4. Enabled declared step succeeds.
  let ok_res = @runs.live_run_decide(
    RecordStep(
      effective_workflow=wf,
      stage=@app.WireStageId("with-steps"),
      step=@app.WireStepId("active-step"),
      actor=None,
      outcome=Succeeded,
      detail=None,
      catalog~,
      available~,
      full_stack~,
      next_action_item_id=with_steps_state.next_action_item_id(),
      now~,
    ),
    with_steps_state,
  )
  assert_true(ok_res is Ok(_))
}

///|
test "AdvanceStage and RecordStep reject drifted workflows whose digest disagrees with pinned digest, and CancelRun rejects open children" {
  let wf_v1 = make_sample_workflow()
  let yaml_v2 =
    #|workflow: standard-flow
    #|title: Standard flow EDITED
    #|initial: propose
    #|stages:
    #|  - id: propose
    #|    label: Propose
    #|    steps:
    #|      - id: design
    #|        label: Design
    #|  - id: refine
    #|    label: Refine
    #|transitions:
    #|  - from: propose
    #|    to: refine
  let wf_v2 = match @workflows.WorkflowPack::parse(yaml_v2) {
    Defines(def) => def.effective()
    Changes(_) => fail("expected definition")
  }
  let catalog = @runs.default_model_catalog()
  let available = @model_policy.all_catalog_available(catalog)
  let now = @app.UnixMillis(1_700_000_000_000L)
  let start_events = match
    @runs.live_run_decide(
      StartRun(
        project=@app.ProjectId("urn:mc:proj:payments-a1b2c3d4"),
        run_id=@app.LiveRunId("lr-pin"),
        binding=@app.LiveRunBinding(
          level=Change,
          branch=@app.LineName("feat/pin"),
        ),
        workflow_name=@app.WireWorkflowName("standard-flow"),
        effective_workflow=wf_v1,
        stage=@app.WireStageId("propose"),
        step=None,
        policy=None,
        catalog~,
        upper_stack=@runs.compose_policy_stack(),
        hierarchy=@runs.HierarchyContext::empty(),
        now~,
      ),
      @runs.LiveRunState::initial(),
    ) {
    Ok(evs) => evs
    Err(rej) => fail("unexpected start failure: \{rej.message()}")
  }
  let state = @runs.fold_live_run_events(start_events[:])

  // AdvanceStage with edited workflow fails with WorkflowDigestMismatch.
  let adv_drift = @runs.live_run_decide(
    AdvanceStage(
      effective_workflow=wf_v2,
      stage=@app.WireStageId("refine"),
      step=None,
      gate_satisfied=None,
      now~,
    ),
    state,
  )
  assert_true(adv_drift is Err(WorkflowDigestMismatch(..)))

  // RecordStep with edited workflow fails with WorkflowDigestMismatch.
  let step_drift = @runs.live_run_decide(
    RecordStep(
      effective_workflow=wf_v2,
      stage=@app.WireStageId("propose"),
      step=@app.WireStepId("design"),
      actor=None,
      outcome=Succeeded,
      detail=None,
      catalog~,
      available~,
      full_stack=@runs.compose_policy_stack(),
      next_action_item_id=state.next_action_item_id(),
      now~,
    ),
    state,
  )
  assert_true(step_drift is Err(WorkflowDigestMismatch(..)))

  // CancelRun refuses when open_child_count > 0.
  let cancel_open = @runs.live_run_decide(
    CancelRun(
      reason=Some("abort"),
      hierarchy={ parent: None, open_child_count: 1, },
      now~,
    ),
    state,
  )
  assert_true(cancel_open is Err(OpenChildrenRemain(open_child_count=1)))
}

///|
test "RecordStep rejects a step from an inactive stage until the run advances through the gated transition" {
  let yaml =
    #|workflow: gated-two-stage
    #|title: Gated Two Stage Flow
    #|initial: propose
    #|stages:
    #|  - id: propose
    #|    label: Propose
    #|    steps:
    #|      - id: draft
    #|        label: Draft
    #|  - id: deliver
    #|    label: Deliver
    #|    steps:
    #|      - id: ship
    #|        label: Ship
    #|transitions:
    #|  - from: propose
    #|    to: deliver
    #|    gate: ready-for-delivery
  let wf = match @workflows.WorkflowPack::parse(yaml) {
    Defines(def) => def.effective()
    Changes(_) => fail("expected definition")
  }
  let catalog = @runs.default_model_catalog()
  let available = @model_policy.all_catalog_available(catalog)
  let now = @app.UnixMillis(1_700_000_000_000L)
  let start_events = match
    @runs.live_run_decide(
      StartRun(
        project=@app.ProjectId("urn:mc:proj:payments-a1b2c3d4"),
        run_id=@app.LiveRunId("lr-active-stage"),
        binding=@app.LiveRunBinding(
          level=Change,
          branch=@app.LineName("feat/active-stage"),
        ),
        workflow_name=@app.WireWorkflowName("gated-two-stage"),
        effective_workflow=wf,
        stage=@app.WireStageId("propose"),
        step=None,
        policy=None,
        catalog~,
        upper_stack=@runs.compose_policy_stack(),
        hierarchy=@runs.HierarchyContext::empty(),
        now~,
      ),
      @runs.LiveRunState::initial(),
    ) {
    Ok(evs) => evs
    Err(rej) => fail("unexpected start failure: \{rej.message()}")
  }
  let state = @runs.fold_live_run_events(start_events[:])
  let full_stack = @runs.compose_policy_stack()

  // Recording an enabled step from the inactive `deliver` stage while in `propose` is rejected.
  let wrong_stage = @runs.live_run_decide(
    RecordStep(
      effective_workflow=wf,
      stage=@app.WireStageId("deliver"),
      step=@app.WireStepId("ship"),
      actor=None,
      outcome=Succeeded,
      detail=None,
      catalog~,
      available~,
      full_stack~,
      next_action_item_id=state.next_action_item_id(),
      now~,
    ),
    state,
  )
  assert_true(
    wrong_stage
    is Err(
      StageNotActive(
        workflow="gated-two-stage",
        active_stage="propose",
        requested_stage="deliver",
      ),
    ),
  )

  // Advancing without satisfying the gate is rejected, keeping `propose` active.
  let blocked_adv = @runs.live_run_decide(
    AdvanceStage(
      effective_workflow=wf,
      stage=@app.WireStageId("deliver"),
      step=None,
      gate_satisfied=None,
      now~,
    ),
    state,
  )
  assert_true(blocked_adv is Err(GateNotSatisfied(..)))

  // After advancing with the required gate satisfied, recording `deliver/ship` succeeds
  // and recording `propose/draft` is now rejected as inactive.
  let adv_events = match
    @runs.live_run_decide(
      AdvanceStage(
        effective_workflow=wf,
        stage=@app.WireStageId("deliver"),
        step=None,
        gate_satisfied=Some(@app.WireGateId("ready-for-delivery")),
        now~,
      ),
      state,
    ) {
    Ok(evs) => evs
    Err(rej) => fail("unexpected gated advance failure: \{rej.message()}")
  }
  let all_events : Array[@runs.LiveRunEvent] = []
  for ev in start_events {
    all_events.push(ev)
  }
  for ev in adv_events {
    all_events.push(ev)
  }
  let delivered_state = @runs.fold_live_run_events(all_events[:])

  let deliver_ok = @runs.live_run_decide(
    RecordStep(
      effective_workflow=wf,
      stage=@app.WireStageId("deliver"),
      step=@app.WireStepId("ship"),
      actor=None,
      outcome=Succeeded,
      detail=None,
      catalog~,
      available~,
      full_stack~,
      next_action_item_id=delivered_state.next_action_item_id(),
      now~,
    ),
    delivered_state,
  )
  assert_true(deliver_ok is Ok(_))

  let old_stage_rejected = @runs.live_run_decide(
    RecordStep(
      effective_workflow=wf,
      stage=@app.WireStageId("propose"),
      step=@app.WireStepId("draft"),
      actor=None,
      outcome=Succeeded,
      detail=None,
      catalog~,
      available~,
      full_stack~,
      next_action_item_id=delivered_state.next_action_item_id(),
      now~,
    ),
    delivered_state,
  )
  assert_true(
    old_stage_rejected
    is Err(
      StageNotActive(
        workflow="gated-two-stage",
        active_stage="deliver",
        requested_stage="propose",
      ),
    ),
  )
}
