// View tests of the State Contract panel and of the problems of a workflow
// (UI-1). Each test names the scenario of the delta `app/scorecards-and-sdlc`
// of the change `add-workflow-contracts` that it covers.

///|
fn wd_kind(name : String, label : String) -> @app.WireArtifactKind {
  {
    iri: try! @app.WireIri(
      "https://mission-control.local/ns/artifact-kind#" + name,
    ),
    label,
  }
}

///|
fn wd_preset_step(pack : String) -> @app.WireWorkflowStep {
  {
    layer: Preset,
    source: BuiltIn(try! @app.WireWorkflowName(pack)),
    change: Defined,
    result: Applied,
  }
}

///|
fn wd_entry(
  name : String,
  label : String,
  producer? : String,
  waived~ : Bool = false,
  steps~ : Array[@app.WireWorkflowStep] = [wd_preset_step("openspec-sdlc-v1")],
) -> @app.WireContractEntry {
  {
    artifact_kind: wd_kind(name, label),
    producer,
    overridable: false,
    waived,
    steps: ReadOnlyArray::from_array(steps),
  }
}

///|
fn wd_status(
  name : String,
  label : String,
  status : @app.WireContractStatus,
  paths~ : Array[String] = [],
) -> @app.WireStatusEntry {
  {
    artifact_kind: wd_kind(name, label),
    status,
    artifacts: ReadOnlyArray::from_array(
      paths.map(path => {
        let artifact : @app.WireContractArtifact = {
          iri: try! @app.WireIri(
            "https://mission-control.local/files/workspace/" + path,
          ),
          path: Some(path),
          origin: BuiltIn,
        }
        artifact
      }),
    ),
  }
}

///|
/// The text of the panel for a contract with these lists.
fn wd_panel_text(
  inputs : ReadOnlyArray[ContractRow],
  outputs : ReadOnlyArray[ContractRow],
) -> String {
  contract_panel_view(StageContract(stage_title="Propose", inputs~, outputs~)).render_to_string()
}

///|
test "entry with a producer: the panel shows the label with the producer" {
  let rows = contract_rows([
    wd_entry("security-sign-off", "Security sign-off", producer="team:security"),
  ])
  assert_eq(rows.length(), 1)
  assert_eq(rows[0].label, "Security sign-off")
  assert_eq(rows[0].producer, Some("team:security"))
  assert_eq(rows[0].status, None)
  let html = wd_panel_text([], rows)
  assert_true(html.contains("Security sign-off"))
  assert_true(html.contains("team:security"))
}

///|
test "each list of the panel has a heading element, and the heading names the list" {
  let html = wd_panel_text(
    contract_rows([wd_entry("proposal", "Proposal")]),
    contract_rows([wd_entry("design", "Design")]),
  )
  let headings = [
    (contract_inputs_heading_id, "State Contract: Propose — Required Inputs"),
    (
      contract_outputs_heading_id, "State Contract: Propose — Expected Outputs",
    ),
  ]
  for entry in headings {
    let (id, text) = entry
    guard html.find("<h3") is Some(_) else { fail("a heading element") }
    guard html.find("id=\"\{id}\"") is Some(at) else {
      fail("the heading \{id}")
    }
    // The heading element has the identifier and the text.
    guard html.find(text) is Some(text_at) else { fail("the text \{text}") }
    assert_true(text_at > at)
    // The list names the heading, and each identifier is one time in the page.
    assert_true(html.contains("<ul aria-labelledby=\"\{id}\""))
    assert_eq(html.split("id=\"\{id}\"").count(), 2)
  }
  assert_not_eq(contract_inputs_heading_id, contract_outputs_heading_id)
  // An empty list has the heading and no list element.
  let empty = wd_panel_text([], [])
  assert_true(empty.contains("id=\"\{contract_inputs_heading_id}\""))
  assert_false(empty.contains("<ul"))
}

///|
test "stage without an entry: each empty list states that the stage has no artifact" {
  let html = wd_panel_text([], [])
  assert_true(html.contains("Required Inputs"))
  assert_true(html.contains("This stage requires no artifact."))
  assert_true(html.contains("Expected Outputs"))
  assert_true(html.contains("This stage produces no artifact."))
  // A list with an entry has no such sentence.
  let with_input = wd_panel_text(
    contract_rows([wd_entry("proposal", "Proposal")]),
    [],
  )
  assert_false(with_input.contains("This stage requires no artifact."))
  assert_true(with_input.contains("This stage produces no artifact."))
}

///|
test "waived entry: the panel does not show it as a required input or an expected output" {
  let rows = contract_rows([
    wd_entry("proposal", "Proposal"),
    wd_entry("design", "Design", waived=true),
  ])
  assert_eq(rows.map(row => row.label).iter().collect(), ["Proposal"])
}

///|
test "present and missing entries: the panel shows each status as text, with the path of a file" {
  let inputs = contract_rows([wd_entry("proposal", "Proposal")], statuses=[
    wd_status("proposal", "Proposal", Present, paths=[
      "openspec/changes/add-status/proposal.md",
    ]),
  ])
  let outputs = contract_rows(
    [
      wd_entry("design", "Design"),
      wd_entry("task-list", "Task list"),
      wd_entry("check-result", "Check result"),
    ],
    statuses=[
      wd_status("task-list", "Task list", Missing(None)),
      wd_status("check-result", "Check result", Stale),
    ],
  )
  assert_eq(inputs[0].status, Some(Present))
  assert_eq(inputs[0].paths.iter().collect(), [
    "openspec/changes/add-status/proposal.md",
  ])
  // A kind that the contract of the item does not have has no status.
  assert_eq(outputs.map(row => row.status).iter().collect(), [
    None,
    Some(Missing(expected_producer=None)),
    Some(Stale),
  ])
  let html = wd_panel_text(inputs, outputs)
  assert_true(html.contains("Present"))
  assert_true(html.contains("openspec/changes/add-status/proposal.md"))
  assert_true(html.contains("Missing"))
  assert_true(html.contains("Stale"))
}

///|
test "entry that no source states: the panel shows Not tracked" {
  let rows = contract_rows([wd_entry("code", "Code")], statuses=[
    wd_status("code", "Code", NotTracked),
  ])
  assert_eq(rows[0].status, Some(NotTracked))
  assert_true(wd_panel_text([], rows).contains("Not tracked"))
  assert_eq(
    [
      ContractRowStatus::Present,
      Stale,
      Missing(expected_producer=None),
      NotTracked,
    ].map(status => status.text()),
    ["Present", "Stale", "Missing", "Not tracked"],
  )
}

///|
test "missing entry with an expected producer: the panel names the producer that the stage expects" {
  let rows = contract_rows(
    [
      wd_entry(
        "security-sign-off",
        "Security sign-off",
        producer="team:security",
      ),
    ],
    statuses=[
      wd_status(
        "security-sign-off",
        "Security sign-off",
        Missing(Some(ProducerExpected("team:security"))),
      ),
    ],
  )
  assert_eq(
    rows[0].status,
    Some(Missing(expected_producer=Some("team:security"))),
  )
  let html = wd_panel_text([], rows)
  assert_true(html.contains("Security sign-off"))
  assert_true(html.contains("Missing: needs team:security"))
}

///|
test "entry of a preset: the panel shows the layer and the source of the step that set the entry" {
  let rows = contract_rows([wd_entry("proposal", "Proposal")])
  assert_eq(rows[0].set_by, Some(wd_preset_step("openspec-sdlc-v1")))
  assert_eq(rows[0].refused.length(), 0)
  let html = wd_panel_text(rows, [])
  assert_true(html.contains("Preset · openspec-sdlc-v1"))
  assert_eq(
    [@app.WireWorkflowLayer::Preset, PolicyRoot, Workspace].map(
      workflow_layer_label,
    ),
    ["Preset", "Policy root", "Workspace"],
  )
  assert_eq(
    workflow_source_text(
      Setting(file=".mission-control/workflow.toml", key="min_scorecard"),
    ),
    "min_scorecard in .mission-control/workflow.toml",
  )
}

///|
test "entry with a refused waiver: the panel shows the layer, the file and the reason" {
  let refused : @app.WireWorkflowStep = {
    layer: Workspace,
    source: PackFile(".mission-control/workflows/team.yaml"),
    change: Waived,
    result: Refused(NotOverridable),
  }
  let not_applied : @app.WireWorkflowStep = {
    layer: Workspace,
    source: PackFile(".mission-control/workflows/team.yaml"),
    change: EntryAdded,
    result: NotApplied(SameValue),
  }
  let rows = contract_rows([
    wd_entry("proposal", "Proposal", steps=[
      wd_preset_step("openspec-sdlc-v1"),
      not_applied,
      refused,
    ]),
  ])
  assert_eq(rows[0].set_by, Some(wd_preset_step("openspec-sdlc-v1")))
  assert_eq(rows[0].refused.iter().collect(), [refused])
  assert_eq(workflow_refusal_text(not_applied), None)
  assert_eq(
    workflow_refusal_text(refused),
    Some(
      "Workspace layer tried to waive this entry in .mission-control/workflows/team.yaml: the item is not overridable.",
    ),
  )
  let html = wd_panel_text(rows, [])
  assert_true(html.contains("Workspace layer tried to waive this entry"))
  assert_true(html.contains(".mission-control/workflows/team.yaml"))
  assert_true(html.contains("not overridable"))
}

///|
test "item whose stage the workflow does not have: the panel names the stage and the workflow and has no entry" {
  let html = contract_panel_view(
    StageNotInWorkflow(stage="propose", workflow="lid-v1"),
  ).render_to_string()
  assert_true(html.contains("The workflow lid-v1 has no stage propose"))
  assert_false(html.contains("Required Inputs"))
  assert_false(html.contains("Expected Outputs"))
}

///|
test "reply that is not loaded: the panel has no entry" {
  let html = contract_panel_view(NoContract).render_to_string()
  assert_true(html.contains("not loaded"))
  assert_false(html.contains("Required Inputs"))
  assert_false(html.contains("Expected Outputs"))
}

///|
test "refused setting: the view shows the number of problems and each problem with its message and source" {
  let problem : @app.WireWorkflowProblem = {
    code: OverrideRefused,
    message: "the setting `min_scorecard` cannot give the value 60 to the score floor",
    source: Some(
      Setting(file=".mission-control/workflow.toml", key="min_scorecard"),
    ),
  }
  let html = workflow_problems_view([problem]).render_to_string()
  assert_true(html.contains("Workflow problems: 1 problem"))
  assert_true(html.contains("cannot give the value 60 to the score floor"))
  assert_true(html.contains("min_scorecard in .mission-control/workflow.toml"))
  let two = workflow_problems_view([
    problem,
    { code: NotUsable, message: "no pack has the name", source: None, },
  ]).render_to_string()
  assert_true(two.contains("Workflow problems: 2 problems"))
  assert_true(two.contains("no pack has the name"))
  // A workflow without a problem has no problems card.
  assert_false(
    workflow_problems_view([]).render_to_string().contains("Workflow problems"),
  )
}

///|
test "layout of the diagram: a workflow with more than six stages gets a wider drawing that scrolls" {
  // Through six nodes, the drawing keeps its width.
  assert_eq(WorkflowDiagramLayout::of_count(0), { step_x: 200, width: 960, })
  assert_eq(WorkflowDiagramLayout::of_count(6), { step_x: 136, width: 960, })
  assert_false(WorkflowDiagramLayout::of_count(6).is_wide())
  // The eight stages of a delivery flow keep the distance between two nodes.
  let wide = WorkflowDiagramLayout::of_count(8)
  assert_eq(wide, { step_x: 132, width: 1116, })
  assert_true(wide.is_wide())
  assert_eq(wide.centre(7), 1020)
  let node = (title : String) => {
    let node : WorkflowDiagramNode = {
      title,
      subtitle: "0 item(s)",
      count_in: 0,
      is_gate: false,
      active: false,
      accent: "var(--mc-brand)",
    }
    node
  }
  let panel = (count : Int32) => {
    workflow_diagram_panel(
      project_name="demo",
      preset_id="standard-flow",
      floor_val=85,
      is_bpmn=true,
      active_label="Active: none",
      nodes=ReadOnlyArray::makei(count, index => node("Stage \{index}")),
      stage_buttons=[],
      contract=NoContract,
    ).render_to_string()
  }
  let short = panel(6)
  assert_true(short.contains("0 0 960 236"))
  assert_false(short.contains("Workflow diagram"))
  let long = panel(8)
  assert_true(long.contains("0 0 1116 236"))
  assert_true(long.contains("min-width:1116px"))
  // The region that scrolls has a name and takes the focus.
  assert_true(long.contains("aria-label=\"Workflow diagram\""))
  assert_true(long.contains("tabindex=\"0\""))
  assert_true(long.contains("Stage 7"))
}

///|
test "CR-5: ContractRow::of_entry picks the last Applied Defined/EntryAdded step and falls back to steps[0]" {
  let defined = wd_preset_step("openspec-sdlc-v1")
  let waived : @app.WireWorkflowStep = {
    layer: PolicyRoot,
    source: PackFile("policies/waive.yaml"),
    change: Waived,
    result: Applied,
  }
  let readded : @app.WireWorkflowStep = {
    layer: PolicyRoot,
    source: PackFile("policies/readd.yaml"),
    change: EntryAdded,
    result: Applied,
  }
  let refused_add : @app.WireWorkflowStep = {
    layer: Workspace,
    source: PackFile(".mission-control/workflows/team.yaml"),
    change: EntryAdded,
    result: Refused(NotOverridable),
  }
  let producer_set : @app.WireWorkflowStep = {
    layer: Workspace,
    source: PackFile(".mission-control/workflows/team.yaml"),
    change: ProducerSet("team:platform"),
    result: Applied,
  }
  let row = ContractRow::of_entry(
    wd_entry("design", "Design", steps=[
      defined, waived, readded, refused_add, producer_set,
    ]),
  )
  assert_eq(row.set_by, Some(readded))
  assert_eq(row.refused.iter().collect(), [refused_add])
  // When no Applied Defined or EntryAdded step exists, fall back to steps[0].
  let fallback = ContractRow::of_entry(
    wd_entry("design", "Design", steps=[producer_set, refused_add]),
  )
  assert_eq(fallback.set_by, Some(producer_set))
}
