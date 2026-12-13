// Tests of the workflow of a live workspace in the web state (UI-1, UI-2),
// and the effective workflow that the tests of this package give to a reply.

///|
/// An effective workflow of a reply, for the tests: one chain of the stages
/// `(identifier, label, on)`, with no entry.
fn test_workflow(
  name : String,
  title : String,
  stages : Array[(String, String, Bool)],
) -> @app.WireEffectiveWorkflow {
  let step : @app.WireWorkflowStep = {
    layer: Preset,
    source: BuiltIn(try! @app.WireWorkflowName(name)),
    change: Defined,
    result: Applied,
  }
  let wire_stages : Array[@app.WireWorkflowStage] = stages.map(stage => {
    id: try! @app.WireStageId(stage.0),
    label: stage.1,
    enabled: stage.2,
    overridable: false,
    steps: [step],
    requires: [],
    produces: [],
    stage_steps: [],
    roles: [],
    nested_workflows: [],
  })
  let on = wire_stages.filter(stage => stage.enabled)
  let transitions : Array[@app.WireStageTransition] = []
  for index in 1..<on.length() {
    transitions.push({ from: on[index - 1].id, to: on[index].id, gate: None, })
  }
  try! @app.WireEffectiveWorkflow(
    name=try! @app.WireWorkflowName(name),
    title~,
    score_floor={
      value: try! @app.WireScoreFloor(85),
      overridable: true,
      steps: [step],
    },
    stages=ReadOnlyArray::from_array(wire_stages),
    transitions=ReadOnlyArray::from_array(transitions),
    gates=[],
    problems=[],
  )
}

///|
/// The effective workflow of a workspace without a workflow file.
fn default_test_workflow() -> @app.WireEffectiveWorkflow {
  test_workflow("openspec-sdlc-v1", "OpenSpec SDLC v1", [
    ("explore", "Explore", true),
    ("propose", "Propose", true),
    ("security", "Security Gate", false),
    ("implement", "Implement", true),
    ("verify", "Verify Gate", true),
    ("archived", "Archived", true),
  ])
}

///|
test "workflow preset of the settings of a reply: a name that Settings does not list stays that name" {
  assert_eq(
    WorkflowPreset::of_settings_name("openspec-sdlc-v1"),
    OpenSpecSdlcV1,
  )
  assert_eq(
    WorkflowPreset::of_settings_name("regulated-bpmn-v1"),
    RegulatedBpmnV1,
  )
  assert_eq(
    WorkflowPreset::of_settings_name("lightweight-rfc-v1"),
    LightweightRfcV1,
  )
  assert_eq(WorkflowPreset::of_settings_name("custom-file"), CustomProjectFile)
  let standard = WorkflowPreset::of_settings_name("standard-flow")
  assert_eq(
    standard,
    NamedWorkflow(try! @app.WireWorkflowName("standard-flow")),
  )
  assert_eq(standard.id(), "standard-flow")
  assert_eq(standard.title(), "standard-flow")
  assert_eq(WorkflowPreset::of_settings_name("lid-v1").id(), "lid-v1")
  // A text that is not a workflow name gives the default preset.
  assert_eq(WorkflowPreset::of_settings_name("My Flow"), OpenSpecSdlcV1)
  // Settings lists the four presets, and a different selected workflow first.
  assert_eq(WorkflowPreset::choices(RegulatedBpmnV1), WorkflowPreset::all())
  assert_eq(WorkflowPreset::choices(standard).map(preset => preset.id()), [
    "standard-flow", "openspec-sdlc-v1", "regulated-bpmn-v1", "lightweight-rfc-v1",
    "custom-file",
  ])
  // The stages of the demonstration data do not change for such a workflow.
  let ws = MockupWorkspace::seed()
  assert_eq(ws.with_preset(standard).stages(), ws.stages())
  assert_eq(ws.with_preset(standard).preset(), standard)
}

///|
test "workflow pack of the workspace: a save of a changed score floor sends the name of the pack" {
  let (view, ws) = comments_view()
  view.send(ActionChosen(SetPerspective(Build)))
  let reply : @app.WorkspaceSdlc = {
    workspace: ws,
    rollup_outcome: Unscored,
    workflow: {
      preset: "standard-flow",
      min_scorecard: 85,
      require_security_gate: false,
      source_origin: ".mission-control/workflow.toml",
    },
    effective_workflow: test_workflow("standard-flow", "Standard flow", [
      ("propose", "Propose", true),
      ("land", "Land", true),
    ]),
    evaluations: [],
    policy_notes: [],
  }
  view.reply("evaluate_workspace_sdlc", reply)
  assert_eq(view.model.active_mockup().preset().id(), "standard-flow")
  assert_eq(
    view.model.active_live_sdlc().map(sdlc => sdlc.effective_workflow.title),
    Some("Standard flow"),
  )
  // The user changes the minimum scorecard in Settings.
  let (next, effects) = step(view.model, MinScorecardChosen(Score::clamped(90)))
  assert_eq(next.active_mockup().preset().id(), "standard-flow")
  let requests : Array[@app.SaveWorkspaceWorkflow] = []
  for effect in effects {
    if effect is Call(PersistWorkspaceWorkflow(request)) {
      requests.push(request)
    }
  }
  assert_eq(requests.length(), 1)
  assert_eq(requests[0].preset, "standard-flow")
  assert_eq(requests[0].min_scorecard, 90)
  assert_false(requests[0].require_security_gate)
  // The reply of the save keeps the name.
  view.send(MinScorecardChosen(Score::clamped(90)))
  view.reply("save_workspace_workflow", {
    ..reply,
    workflow: { ..reply.workflow, min_scorecard: 90, },
  })
  assert_eq(view.model.active_mockup().preset().id(), "standard-flow")
  assert_eq(view.model.active_mockup().min_scorecard().value(), 90)
}

///|
test "stage of the Plan diagram: a stage control selects the stage, and an item clears it" {
  let (view, _) = comments_view()
  assert_eq(view.model.plan_diagram_stage, None)
  let verify = try! @app.WireStageId("verify")
  view.send(PlanStageChosen(verify))
  assert_eq(view.model.plan_diagram_stage, Some(verify))
  assert_eq(view.take_page(), [])
  view.send(
    LiveIntentOpened("urn:mc:intent:add-thing-11111111", "live-trigger-plan"),
  )
  assert_eq(view.model.plan_diagram_stage, None)
  view.send(PlanStageChosen(verify))
  view.send(LiveIntentSelected("urn:mc:intent:add-thing-11111111"))
  assert_eq(view.model.plan_diagram_stage, None)
}

///|
test "CR-2: LivePacketOpened and switching workspace/project clear plan_diagram_stage" {
  let (view, _) = comments_view()
  let verify = try! @app.WireStageId("verify")
  view.send(PlanStageChosen(verify))
  assert_eq(view.model.plan_diagram_stage, Some(verify))
  view.send(LivePacketOpened("urn:mc:intent:add-thing-11111111", 0))
  assert_eq(view.model.plan_diagram_stage, None)
  // Switching to another workspace (place_changed) clears plan_diagram_stage.
  let delivery = delivery_view()
  delivery.send(PlanStageChosen(verify))
  assert_eq(delivery.model.plan_diagram_stage, Some(verify))
  delivery.send(
    ActionChosen(
      OpenWorkspace(
        project(1, "/code/research"),
        sample_workspace(
          2,
          "shell-home",
          "/worktrees/shell-home",
          branch="feat/shell-home",
        ),
      ),
    ),
  )
  assert_eq(delivery.model.plan_diagram_stage, None)
}
