// Tests of the `State Machine` and `BPMN 2.0` views of Process for a live
// workspace (UI-1). Each test names the scenario of the delta
// `app/scorecards-and-sdlc` of the change `add-workflow-contracts` that it
// covers.

///|
fn plan_kind(name : String, label : String) -> @app.WireArtifactKind {
  {
    iri: try! @app.WireIri(
      "https://mission-control.local/ns/artifact-kind#" + name,
    ),
    label,
  }
}

///|
fn plan_step(pack : String) -> @app.WireWorkflowStep {
  {
    layer: Preset,
    source: BuiltIn(try! @app.WireWorkflowName(pack)),
    change: Defined,
    result: Applied,
  }
}

///|
/// A stage of the pack `pack`, with the kinds `(name, label)` that it requires
/// and produces.
fn plan_stage(
  pack : String,
  id : String,
  label : String,
  enabled~ : Bool = true,
  requires~ : Array[(String, String)] = [],
  produces~ : Array[(String, String)] = [],
) -> @app.WireWorkflowStage {
  let entries = (kinds : Array[(String, String)]) => {
    ReadOnlyArray::from_array(
      kinds.map(kind => {
        let entry : @app.WireContractEntry = {
          artifact_kind: plan_kind(kind.0, kind.1),
          producer: None,
          overridable: false,
          waived: false,
          steps: [plan_step(pack)],
        }
        entry
      }),
    )
  }
  {
    id: try! @app.WireStageId(id),
    label,
    enabled,
    overridable: false,
    steps: [plan_step(pack)],
    requires: entries(requires),
    produces: entries(produces),
    stage_steps: [],
    roles: [],
    nested_workflows: [],
  }
}

///|
/// An effective workflow with these stages, as one chain of the stages that
/// are on.
fn plan_workflow(
  name : String,
  title : String,
  stages : Array[@app.WireWorkflowStage],
  problems~ : Array[@app.WireWorkflowProblem] = [],
) -> @app.WireEffectiveWorkflow {
  let on = stages.filter(stage => stage.enabled)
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
      steps: [plan_step(name)],
    },
    stages=ReadOnlyArray::from_array(stages),
    transitions=ReadOnlyArray::from_array(transitions),
    gates=[],
    problems=ReadOnlyArray::from_array(problems),
  )
}

///|
/// The effective workflow `openspec-sdlc-v1` of a workspace without a
/// workflow file: the stage `security` is off.
fn openspec_workflow(
  problems~ : Array[@app.WireWorkflowProblem] = [],
) -> @app.WireEffectiveWorkflow {
  let pack = "openspec-sdlc-v1"
  plan_workflow(
    pack,
    "OpenSpec SDLC v1",
    [
      plan_stage(pack, "explore", "Explore", produces=[("proposal", "Proposal")]),
      plan_stage(
        pack,
        "propose",
        "Propose",
        requires=[("proposal", "Proposal")],
        produces=[
          ("design", "Design"),
          ("requirements-specification", "Requirements specification"),
          ("task-list", "Task list"),
        ],
      ),
      plan_stage(
        pack,
        "security",
        "Security Gate",
        enabled=false,
        requires=[("proposal", "Proposal"), ("design", "Design")],
        produces=[("security-sign-off", "Security sign-off")],
      ),
      plan_stage(
        pack,
        "implement",
        "Implement",
        requires=[
          ("requirements-specification", "Requirements specification"),
          ("task-list", "Task list"),
        ],
        produces=[("code", "Code"), ("test", "Test")],
      ),
      plan_stage(
        pack,
        "verify",
        "Verify Gate",
        requires=[("code", "Code"), ("test", "Test")],
        produces=[
          ("check-result", "Check result"),
          ("review-verdict", "Review verdict"),
        ],
      ),
      plan_stage(pack, "archived", "Archived"),
    ],
    problems~,
  )
}

///|
fn plan_status(
  name : String,
  label : String,
  status : @app.WireContractStatus,
  path? : String,
) -> @app.WireStatusEntry {
  let artifacts : Array[@app.WireContractArtifact] = match path {
    Some(path) =>
      [
        {
          iri: try! @app.WireIri(
            "https://mission-control.local/files/workspace/" + path,
          ),
          path: Some(path),
          origin: BuiltIn,
        },
      ]
    None => []
  }
  {
    artifact_kind: plan_kind(name, label),
    status,
    artifacts: ReadOnlyArray::from_array(artifacts),
  }
}

///|
fn plan_item(slug : String, stage : String) -> @app.WireIntentItem {
  let proposal : @app.WirePacketDocument = {
    step: 1,
    role: Proposal,
    title: "Proposal",
    path: "openspec/changes/\{slug}/proposal.md",
    summary: "The proposal of \{slug}",
    review: None,
    source_lines: ["# \{slug}"],
    requirements: [],
    tasks: [],
  }
  {
    id: "urn:mc:intent:\{slug}",
    slug,
    title: slug,
    adapter: @app.AdapterId::openspec(),
    stage,
    status: Active,
    origin_path: "openspec/changes/\{slug}",
    task_progress: { completed: 0, total: 2, },
    packet: { documents: [proposal], },
  }
}

///|
fn plan_evaluation(
  item : @app.WireIntentItem,
  contract : @app.WireItemContract,
  next_stage? : String,
) -> @app.WireItemEvaluation {
  {
    item_id: item.id,
    slug: item.slug,
    stage: item.stage,
    next_stage,
    outcome: Unscored,
    lowest_member_score: None,
    member_count: 0,
    error_findings: 0,
    rule_problems: 0,
    rubric_digest: "sha256:test",
    documents: [],
    gates: [],
    gates_passed: true,
    contract,
    gate_facts: None,
  }
}

///|
fn plan_workspace_id() -> @app.WorkspaceId {
  try! @app.WorkspaceId("urn:mc:ws:w-00000001")
}

///|
fn plan_intent(items : Array[@app.WireIntentItem]) -> @app.WorkspaceIntent {
  {
    workspace: plan_workspace_id(),
    items: ReadOnlyArray::from_array(items),
    specs: [],
    diagnostics: [],
  }
}

///|
fn plan_sdlc(
  workflow : @app.WireEffectiveWorkflow,
  evaluations : Array[@app.WireItemEvaluation],
) -> @app.WorkspaceSdlc {
  {
    workspace: plan_workspace_id(),
    rollup_outcome: Unscored,
    workflow: {
      preset: workflow.name.to_string(),
      min_scorecard: 85,
      require_security_gate: false,
      source_origin: "default",
    },
    effective_workflow: workflow,
    evaluations: ReadOnlyArray::from_array(evaluations),
    policy_notes: [],
  }
}

///|
/// The model of a live workspace of `sample_project`, with this reply of
/// `evaluate_workspace_sdlc` when there is one.
fn plan_live_model(sdlc? : @app.WorkspaceSdlc) -> @state.Model {
  let project = sample_project()
  let ws_id = plan_workspace_id()
  let workspace : @app.Workspace = {
    id: ws_id,
    name: try! @app.WorkspaceName("main"),
    path: "/tmp/demo",
    position: OnLine(
      line=try! @app.LineName("main"),
      revision=try! @app.RevisionId("0123456789abcdef0123456789abcdef01234567"),
    ),
    backend: @app.BackendId::git(),
    folder: Present,
    opened: None,
  }
  let mut model = @state.Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    window=Wide,
  )
  model = @state.step(model, ProjectsListed([project])).0
  model = @state.step(
      model,
      WorkspacesListed(
        project.id,
        Populated(try! @app.WorkspaceSet([workspace], default_id=ws_id)),
      ),
    ).0
  model = @state.step(
      model,
      HashChanged(@state.WorkspaceRoute(project.id, ws_id)),
    ).0
  if sdlc is Some(reply) {
    model = @state.step(model, SdlcEvaluated(ws_id, reply)).0
  }
  model
}

///|
/// The text of the two diagram views of Process for this live workspace.
fn plan_diagram_texts(
  intent : @app.WorkspaceIntent,
  model : @state.Model,
) -> Array[String] {
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  let loaded = @state.step(model, IntentListed(intent.workspace, intent)).0
  [@state.PlanView::StateMachine, Bpmn].map(view => {
    let moved = @state.step(loaded, PlanViewChosen(view)).0
    @plan.workflow_view(moved, emit).render_to_string()
  })
}

///|
/// The texts that the demonstration data shows in the State Contract panel.
let demonstration_texts : Array[String] = [
  "Intent or Problem Note", "Exploration notes", "Scope decisions", "Linked Intent (INT-*)",
  "EARS specs", "Approved Proposal", "Code &amp; Tests", "Dictionary/ADR updates",
  "Tasks checked", "100% Tasks", "Verification Sign-off", "Spec Sync Plan", "Merged Canonical OKF Specs",
]

///|
fn assert_no_demonstration_text(html : String) -> Unit raise {
  for text in demonstration_texts {
    assert_false(html.contains(text), msg="demonstration text: \{text}")
  }
}

///|
/// The contract of `add-status` in the stage `propose`: `proposal.md` is in
/// the change, and `tasks.md` is not.
fn add_status_contract() -> @app.WireItemContract {
  Evaluated(
    requires=[
      plan_status(
        "proposal",
        "Proposal",
        Present,
        path="openspec/changes/add-status/proposal.md",
      ),
    ],
    produces=[
      plan_status("design", "Design", Missing(None)),
      plan_status(
        "requirements-specification",
        "Requirements specification",
        Missing(None),
      ),
      plan_status("task-list", "Task list", Missing(None)),
    ],
  )
}

///|
test "change in the stage propose: the panel shows the contract of the reply and no demonstration text" {
  let item = plan_item("add-status", "propose")
  let intent = plan_intent([item])
  let sdlc = plan_sdlc(openspec_workflow(), [
    plan_evaluation(item, add_status_contract(), next_stage="implement"),
  ])
  let model = plan_live_model(sdlc~)
  // The typed panel: the entries of the stage, with the status of the item.
  guard @plan.live_contract_panel(Some(sdlc), Some(item), None)
    is StageContract(stage_title~, inputs~, outputs~) else {
    fail("expected the contract of the stage")
  }
  assert_eq(stage_title, "Propose")
  assert_eq(inputs.map(row => row.label), ["Proposal"])
  assert_eq(outputs.map(row => row.label), [
    "Design", "Requirements specification", "Task list",
  ])
  assert_eq(inputs[0].status.map(status => status.text()), Some("Present"))
  assert_eq(inputs[0].paths, ["openspec/changes/add-status/proposal.md"])
  assert_eq(outputs[2].status.map(status => status.text()), Some("Missing"))
  for html in plan_diagram_texts(intent, model) {
    assert_true(html.contains(">Inputs<"))
    assert_true(html.contains(">Outputs<"))
    for
      label in ["Proposal", "Design", "Requirements specification", "Task list"] {
      assert_true(html.contains(label), msg="label: \{label}")
    }
    assert_true(html.contains("Present"))
    assert_true(html.contains("openspec/changes/add-status/proposal.md"))
    assert_true(html.contains("Missing"))
    assert_no_demonstration_text(html)
  }
}

///|
test "reply that is not loaded: the panel shows no entry and no demonstration text" {
  let item = plan_item("add-status", "propose")
  let intent = plan_intent([item])
  let model = plan_live_model()
  assert_true(@plan.live_contract_panel(None, Some(item), None) is NoContract)
  for html in plan_diagram_texts(intent, model) {
    assert_true(html.contains("Loading workflow…"))
    assert_false(html.contains("Required Inputs"))
    assert_false(html.contains("Expected Outputs"))
    assert_no_demonstration_text(html)
  }
}

///|
test "workflow of the workspace: the diagram has the stages of the definition in order, with the labels of the pack" {
  let pack = "team-delivery"
  let workflow = plan_workflow(pack, "Team delivery", [
    plan_stage(pack, "explore", "Find the problem"),
    plan_stage(pack, "propose", "Write the proposal"),
    plan_stage(pack, "proposal-review", "Review the proposal"),
    plan_stage(pack, "implement", "Build"),
    plan_stage(pack, "done", "Done"),
  ])
  let item = plan_item("add-status", "propose")
  let intent = plan_intent([item, plan_item("add-export", "propose")])
  let sdlc = plan_sdlc(workflow, [])
  let model = plan_live_model(sdlc~)
  let nodes = @ui.workflow_diagram_nodes(workflow, count_in=stage => {
    let key = stage.to_string()
    intent.items.iter().filter(item => item.stage == key).count()
  })
  assert_eq(nodes.map(node => node.title), [
    "Find the problem", "Write the proposal", "Review the proposal", "Build", "Done",
  ])
  assert_eq(nodes.map(node => node.count_in), [0, 2, 0, 0, 0])
  // Each view has one stage control for each stage, in the order of the reply,
  // with the label of the stage and the number of items in it.
  let controls = [
    "Find the problem", "Write the proposal (2)", "Review the proposal", "Build",
    "Done",
  ]
  let texts = plan_diagram_texts(intent, model)
  assert_true(texts[1].contains("mc-flow-track bpmn"))
  assert_true(texts[1].contains("Team delivery stages"))
  for html in texts {
    let mut last = -1
    for control in controls {
      guard html.find("aria-label=\"\{control}\"") is Some(at) else {
        fail("no stage control: \{control}")
      }
      assert_true(at > last, msg="order of \{control}")
      last = at
    }
    // The stages of the settings are not in the view.
    assert_false(html.contains("Verify Gate"))
    assert_false(html.contains("Archived"))
  }
}

///|
test "stage without an item: the control of the stage shows its contract with no status" {
  let item = plan_item("add-status", "propose")
  let intent = plan_intent([item])
  let sdlc = plan_sdlc(openspec_workflow(), [
    plan_evaluation(item, add_status_contract(), next_stage="implement"),
  ])
  let verify = try! @app.WireStageId("verify")
  let model = @state.step(plan_live_model(sdlc~), PlanStageChosen(verify)).0
  assert_eq(
    @plan.live_active_stage(sdlc, Some(item), Some(verify)).map(stage => {
      stage.label
    }),
    Some("Verify Gate"),
  )
  guard @plan.live_contract_panel(Some(sdlc), Some(item), Some(verify))
    is StageContract(stage_title~, inputs~, outputs~) else {
    fail("expected the contract of the stage")
  }
  assert_eq(stage_title, "Verify Gate")
  assert_eq(inputs.map(row => row.label), ["Code", "Test"])
  assert_eq(outputs.map(row => row.label), ["Check result", "Review verdict"])
  for row in [..inputs, ..outputs] {
    assert_true(row.status is None)
    assert_eq(row.paths, [])
  }
  for html in plan_diagram_texts(intent, model) {
    assert_true(html.contains(">Inputs<"))
    assert_true(html.contains(">Verify Gate</h3>"))
    for status in ["Present", "Missing", "Stale", "Not tracked"] {
      assert_false(html.contains(status), msg="status: \{status}")
    }
    assert_no_demonstration_text(html)
  }
  // A stage that the workflow does not have selects nothing: the panel keeps
  // the contract of the selected item.
  let absent = try! @app.WireStageId("proposal-review")
  guard @plan.live_contract_panel(Some(sdlc), Some(item), Some(absent))
    is StageContract(stage_title~, ..) else {
    fail("expected the contract of the item")
  }
  assert_eq(stage_title, "Propose")
}

///|
test "stage that is off: the diagram has no node and no control for it" {
  let workflow = openspec_workflow()
  let item = plan_item("add-status", "propose")
  let intent = plan_intent([item])
  let sdlc = plan_sdlc(workflow, [
    plan_evaluation(item, add_status_contract(), next_stage="implement"),
  ])
  let model = plan_live_model(sdlc~)
  let nodes = @ui.workflow_diagram_nodes(workflow, count_in=_ => 0)
  assert_eq(nodes.map(node => node.title), [
    "Explore", "Propose", "Implement", "Verify Gate", "Archived",
  ])
  for html in plan_diagram_texts(intent, model) {
    assert_false(html.contains("Security Gate"))
    assert_true(html.contains("aria-label=\"Verify Gate\""))
  }
  // A control cannot select a stage that is off.
  let security = try! @app.WireStageId("security")
  assert_true(@plan.live_active_stage(sdlc, None, Some(security)) is None)
}

///|
test "OpenSpec change in a workflow for LID: the panel names the stage and the workflow, and has no entry" {
  let pack = "lid-v1"
  let workflow = plan_workflow(pack, "Linked-Intent Development v1", [
    plan_stage(pack, "intent", "Intent", produces=[("design", "Design")]),
    plan_stage(pack, "build", "Build", requires=[("design", "Design")]),
  ])
  let item = plan_item("add-status", "propose")
  let intent = plan_intent([item])
  let sdlc = plan_sdlc(workflow, [plan_evaluation(item, StageNotInWorkflow)])
  let model = plan_live_model(sdlc~)
  guard @plan.live_contract_panel(Some(sdlc), Some(item), None)
    is StageNotInWorkflow(stage~, workflow=name) else {
    fail("expected that the workflow does not have the stage")
  }
  assert_eq(stage, "propose")
  assert_eq(name, "lid-v1")
  assert_true(@plan.live_active_stage(sdlc, Some(item), None) is None)
  for html in plan_diagram_texts(intent, model) {
    assert_true(
      html.contains(
        "The workflow lid-v1 has no stage propose, so this item has no contract in it.",
      ),
    )
    assert_false(html.contains("Required Inputs"))
    assert_false(html.contains("Expected Outputs"))
    // The diagram has the stages of the workflow, and no stage is active.
    assert_true(html.contains("aria-label=\"Intent\""))
    assert_true(html.contains("aria-label=\"Build\""))
    assert_false(html.contains("(0)"))
  }
}

///|
test "refused setting: the views show the number of problems, the message, the file and the key" {
  let message = "The workspace cannot lower the score floor of lid-v1 to 70."
  let workflow = openspec_workflow(problems=[
    {
      code: OverrideRefused,
      message,
      source: Some(
        Setting(file=".mission-control/workflow.toml", key="min_scorecard"),
      ),
    },
  ])
  let item = plan_item("add-status", "propose")
  let intent = plan_intent([item])
  let sdlc = plan_sdlc(workflow, [
    plan_evaluation(item, add_status_contract(), next_stage="implement"),
  ])
  for html in plan_diagram_texts(intent, plan_live_model(sdlc~)) {
    assert_true(html.contains("Workflow problems: 1 problem"))
    assert_true(html.contains(message))
    assert_true(html.contains(".mission-control/workflow.toml"))
    assert_true(html.contains("min_scorecard"))
  }
  // A workflow without a problem shows no such part.
  let clean = plan_sdlc(openspec_workflow(), [
    plan_evaluation(item, add_status_contract(), next_stage="implement"),
  ])
  for html in plan_diagram_texts(intent, plan_live_model(sdlc=clean)) {
    assert_false(html.contains("Workflow problems"))
  }
}

///|
test "an evaluation for another item or an earlier stage cannot supply status" {
  let original = plan_item("original", "propose")
  let other = plan_item("other", "verify")
  let stale = plan_evaluation(original, add_status_contract())
  let sdlc = plan_sdlc(openspec_workflow(), [
    { ..stale, stage: "verify", },
    plan_evaluation(other, add_status_contract()),
  ])
  for chosen in [None, Some(try! @app.WireStageId("verify"))] {
    guard @plan.live_contract_panel(Some(sdlc), Some(original), chosen)
      is StageContract(inputs~, outputs~, ..) else {
      fail("expected the inspected stage's contract")
    }
    for row in [..inputs, ..outputs] {
      assert_true(row.status is None)
      assert_eq(row.paths, [])
    }
  }
}

///|
test "a failed workflow read shows its message without demonstration stages" {
  let model = @state.step(
      @state.step(plan_live_model(), ConnectionChanged(Connected)).0,
      SdlcFailed(plan_workspace_id(), "No workflow reply"),
    ).0
  for html in plan_diagram_texts(plan_intent([]), model) {
    assert_true(html.contains("Could not load workflow"))
    assert_true(html.contains("No workflow reply"))
    assert_false(html.contains("mc-flow-stage"))
    assert_no_demonstration_text(html)
  }
}
