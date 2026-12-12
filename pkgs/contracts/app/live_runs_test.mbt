// Unit tests for live-run wire DTOs, smart constructors, constructor-wrapper
// JSON union encoding (no `"kind"` / `"type"` fields), backward-compatible
// defaults on `Run` and `RunsReport`, and binding validation rules.

///|
test "live run smart constructors validate boundaries" {
  assert_eq(@app.LiveRunId("lr-1_A").to_string(), "lr-1_A")
  assert_eq(@app.LiveRunId("a".repeat(64)).to_string(), "a".repeat(64))
  for bad in ["", "-bad", "_bad", "bad/id", "bad id", "a".repeat(65)] {
    let failed = try @app.LiveRunId(bad) catch {
      InvalidLiveRunId(..) => true
      _ => false
    } noraise {
      _ => false
    }
    assert_true(failed, msg=bad)
  }
  assert_eq(@app.WorkItemRef("issue#117").to_string(), "issue#117")
  assert_eq(@app.RunProductRef("prod-billing").to_string(), "prod-billing")
  assert_eq(@app.ActionItemId("blk_1").to_string(), "blk_1")
  assert_eq(@app.ActorRef("role:architect").to_string(), "role:architect")
  assert_eq(
    @app.WorkflowDigest("sha256:" + "a".repeat(64)).to_string(),
    "sha256:" + "a".repeat(64),
  )
  for
    bad_digest in [
      "sha256:short",
      "SHA256:" + "a".repeat(64),
      "nope",
      "sha256:" + "g".repeat(64),
    ] {
    let failed = try @app.WorkflowDigest(bad_digest) catch {
      InvalidWorkflowDigest(..) => true
      _ => false
    } noraise {
      _ => false
    }
    assert_true(failed, msg=bad_digest)
  }
}

///|
test "live run binding rules match spec across Campaign, Wave, Change, and SubWorkflow" {
  let branch = @app.LineName("feat/live-runs")
  let parent = @app.LiveRunId("lr-campaign-1")
  let stage = @app.WireStageId("deliver")

  // Campaign requires explicit target and forbids parent.
  let camp_ok = @app.LiveRunBinding(
    level=Campaign,
    work_item=@app.WorkItemRef("issue#117"),
  )
  assert_eq(camp_ok.level(), Campaign)
  assert_eq(camp_ok.parent_run_id(), None)

  let camp_unbound = try @app.LiveRunBinding(level=Campaign) catch {
    InvalidLiveRunBinding(..) => true
    _ => false
  } noraise {
    _ => false
  }
  assert_true(camp_unbound)

  let camp_with_parent = try
    @app.LiveRunBinding(level=Campaign, branch~, parent_run_id=parent)
  catch {
    InvalidLiveRunBinding(..) => true
    _ => false
  } noraise {
    _ => false
  }
  assert_true(camp_with_parent)

  // Wave and Change allow parent-only binding without explicit target.
  let wave_child = @app.LiveRunBinding(level=Wave, parent_run_id=parent)
  assert_eq(wave_child.parent_run_id(), Some(parent))
  assert_eq(wave_child.branch(), None)

  let change_child = @app.LiveRunBinding(level=Change, parent_run_id=parent)
  assert_eq(change_child.parent_run_id(), Some(parent))

  // Wave or Change without parent requires explicit target.
  let wave_orphan = try @app.LiveRunBinding(level=Wave) catch {
    InvalidLiveRunBinding(..) => true
    _ => false
  } noraise {
    _ => false
  }
  assert_true(wave_orphan)

  // SubWorkflow requires parent_run_id AND parent_stage_id; targets optional.
  let sub_ok = @app.LiveRunBinding(
    level=SubWorkflow,
    parent_run_id=parent,
    parent_stage_id=stage,
  )
  assert_eq(sub_ok.parent_stage_id(), Some(stage))

  let sub_no_stage = try
    @app.LiveRunBinding(level=SubWorkflow, parent_run_id=parent)
  catch {
    InvalidLiveRunBinding(..) => true
    _ => false
  } noraise {
    _ => false
  }
  assert_true(sub_no_stage)
}

///|
test "live run unions use constructor-wrapper JSON without kind or type discriminators" {
  let action : @app.LiveRunAdvanceAction = CompleteRun
  assert_eq(action.to_json().stringify(), "\"CompleteRun\"")
  let decoded_complete : @app.LiveRunAdvanceAction = @json.from_json(
    action.to_json(),
  )
  assert_eq(decoded_complete, CompleteRun)

  let stage_action : @app.LiveRunAdvanceAction = AdvanceStage(
    stage=@app.WireStageId("deliver"),
    step=Some(@app.WireStepId("implement")),
    gate_satisfied=Some(@app.WireGateId("ready")),
  )
  let stage_json = stage_action.to_json().stringify()
  assert_true(stage_json.contains("\"AdvanceStage\""))
  assert_false(stage_json.contains("\"kind\""))
  assert_false(stage_json.contains("\"type\""))
  let decoded_stage : @app.LiveRunAdvanceAction = @json.from_json(
    @json.parse(stage_json),
  )
  assert_eq(decoded_stage, stage_action)

  let state_unavail : @app.LiveRunsState = Unavailable("store inside git")
  assert_eq(
    state_unavail.to_json().stringify(),
    "{\"Unavailable\":\"store inside git\"}",
  )
  let decoded_state : @app.LiveRunsState = @json.from_json(
    state_unavail.to_json(),
  )
  assert_eq(decoded_state, state_unavail)
}

///|
test "Run and RunsReport omit absent live fields and decode legacy payloads cleanly" {
  let change = @app.ChangeName("add-live-workflow-runs")
  let run = @app.Run::Run(
    name=@app.RunName::of_change(change),
    kind=Change,
    branch=None,
    changes=[@app.ChangeTasks::no_file(change)],
    size=None,
    last_commit_at=@app.UnixMillis(1000L),
    pull_request=None,
    health=Idle,
  )
  let run_text = run.to_json().stringify()
  assert_false(run_text.contains("\"live\""))
  let round_run : @app.Run = @json.from_json(@json.parse(run_text))
  assert_eq(round_run.live, None)

  let overlay : @app.LiveRunOverlay = {
    run_id: @app.LiveRunId("lr-change-3"),
    parent_run_id: Some(@app.LiveRunId("lr-wave-a")),
    level: Change,
    workflow: @app.WireWorkflowName("standard-flow"),
    stage: @app.WireStageId("propose"),
    step: Some(@app.WireStepId("design")),
    status: Active,
    open_blocked_count: 0,
    audit_count: 1,
    last_model_audit: Some({
      provider: Some("claude"),
      model: Some("claude-sonnet-4.6"),
      family: Some("claude-sonnet"),
      version: Some("4.6"),
      outcome: Selected,
      blocked_reason: None,
      recorded_at: @app.UnixMillis(2000L),
    }),
  }
  let enriched = run.with_live(Some(overlay))
  let enriched_text = enriched.to_json().stringify()
  assert_true(enriched_text.contains("\"live\""))
  let round_enriched : @app.Run = @json.from_json(@json.parse(enriched_text))
  assert_eq(round_enriched.live, Some(overlay))

  let report = @app.RunsReport::RunsReport(
    base=@app.LineName("main"),
    base_updated_at=@app.UnixMillis(1000L),
    base_time_source=TipCommit,
    pull_requests=Unknown("offline"),
    open_pull_requests=[],
    runs=[run],
    parked=[],
    recent_merges=[],
  )
  let report_text = report.to_json().stringify()
  assert_false(report_text.contains("\"live_runs\""))
  let round_report : @app.RunsReport = @json.from_json(@json.parse(report_text))
  assert_eq(round_report.live_runs, Known([]))
}

///|
test "WirePolicyLayer and RecordRunStepRequest JSON round-trip" {
  let matcher = @app.WireModelMatcher(id="*-preview*")
  let default_sel = @app.WireExactModelSelector::parse_shorthand(
    "claude/claude-sonnet-4.6",
  )
  let policy : @app.WirePolicyLayer = {
    default_model: Some(default_sel),
    allow: [@app.WireModelMatcher(provider="claude")],
    exclude: [matcher],
    different_family_from: ["implement"],
    different_model_from: [],
    rego_source: None,
  }
  let policy_round : @app.WirePolicyLayer = @json.from_json(policy.to_json())
  assert_eq(policy_round, policy)

  let step_req : @app.RecordRunStepRequest = {
    project: @app.ProjectId("urn:mc:proj:payments-11223344"),
    run_id: @app.LiveRunId("lr-change-3"),
    stage: @app.WireStageId("propose"),
    step: @app.WireStepId("design"),
    actor: Some(@app.ActorRef("role:architect")),
    available_models: Some([default_sel]),
    outcome: Succeeded,
    detail: Some("completed design"),
    expected_version: Some(3L),
  }
  let step_round : @app.RecordRunStepRequest = @json.from_json(
    step_req.to_json(),
  )
  assert_eq(step_round, step_req)
}

///|
test "server_commands includes all five live run commands" {
  for
    cmd in [
      "start_live_run", "advance_live_run", "record_run_step", "show_live_run", "list_run_audit",
    ] {
    assert_true(@app.server_commands.contains(cmd), msg=cmd)
  }
}
