// Tests of the wire types of the effective workflow and of the contract of an
// item. Each test names the scenario of the delta `contracts/commands` that it
// covers.

///|
fn wire_workflow_name(text : String) -> @app.WireWorkflowName raise {
  @app.WireWorkflowName::WireWorkflowName(text)
}

///|
fn wire_stage_id(text : String) -> @app.WireStageId raise {
  @app.WireStageId::WireStageId(text)
}

///|
fn wire_floor(value : Int32) -> @app.WireScoreFloor raise {
  @app.WireScoreFloor::WireScoreFloor(value)
}

///|
fn wire_kind(name : String, label : String) -> @app.WireArtifactKind raise {
  {
    iri: @app.WireIri::WireIri(
      "https://mission-control.local/ns/artifact-kind#" + name,
    ),
    label,
  }
}

///|
fn preset_step(pack : String) -> @app.WireWorkflowStep raise {
  {
    layer: Preset,
    source: BuiltIn(wire_workflow_name(pack)),
    change: Defined,
    result: Applied,
  }
}

///|
fn workflow_setting(key : String) -> @app.WireWorkflowSource {
  Setting(file=".mission-control/workflow.toml", key~)
}

///|
fn wire_entry(
  name : String,
  label : String,
  producer? : String,
) -> @app.WireContractEntry raise {
  {
    artifact_kind: wire_kind(name, label),
    producer,
    overridable: false,
    waived: false,
    steps: [preset_step("regulated-bpmn-v1")],
  }
}

///|
fn wire_stage(
  id : String,
  label : String,
  enabled~ : Bool = true,
  steps~ : Array[@app.WireWorkflowStep] = [],
  requires~ : Array[@app.WireContractEntry] = [],
  produces~ : Array[@app.WireContractEntry] = [],
) -> @app.WireWorkflowStage raise {
  {
    id: wire_stage_id(id),
    label,
    enabled,
    overridable: id == "security",
    steps: ReadOnlyArray::from_array(steps),
    requires: ReadOnlyArray::from_array(requires),
    produces: ReadOnlyArray::from_array(produces),
    stage_steps: [],
    roles: [],
    nested_workflows: [],
  }
}

///|
fn wire_transition(
  start : String,
  end : String,
  gate? : @app.WireGateId,
) -> @app.WireStageTransition raise {
  { from: wire_stage_id(start), to: wire_stage_id(end), gate, }
}

///|
fn wire_problem(
  code : @app.WireWorkflowProblemCode,
  source? : @app.WireWorkflowSource,
) -> @app.WireWorkflowProblem {
  { code, message: "the change of \{code.to_string()} has no effect", source, }
}

///|
/// The regulated workflow with the stage `security` off, a score floor that
/// the workspace cannot lower, and one problem for each given code.
fn regulated_wire_workflow(
  problems : Array[@app.WireWorkflowProblem],
) -> @app.WireEffectiveWorkflow raise {
  let security_off : @app.WireWorkflowStep = {
    layer: Workspace,
    source: workflow_setting("require_security_gate"),
    change: StageTurnedOff,
    result: Applied,
  }
  let floor_refused : @app.WireWorkflowStep = {
    layer: Workspace,
    source: workflow_setting("min_scorecard"),
    change: ScoreFloorSet(wire_floor(60)),
    result: Refused(NotOverridable),
  }
  @app.WireEffectiveWorkflow::WireEffectiveWorkflow(
    name=wire_workflow_name("regulated-bpmn-v1"),
    title="Regulated BPMN v1",
    score_floor={
      value: wire_floor(90),
      overridable: false,
      steps: [preset_step("regulated-bpmn-v1"), floor_refused],
    },
    stages=[
      wire_stage("explore", "Explore"),
      wire_stage(
        "propose",
        "Propose",
        requires=[wire_entry("issue", "Issue")],
        produces=[
          wire_entry("proposal", "Proposal"),
          wire_entry("requirements-specification", "Requirements specification"),
        ],
      ),
      wire_stage("security", "Security", enabled=false, steps=[security_off], produces=[
        wire_entry(
          "security-sign-off",
          "Security sign off",
          producer="team:security",
        ),
      ]),
      wire_stage("implement", "Implement"),
      wire_stage("verify", "Verify"),
      wire_stage("archive", "Archive"),
    ],
    transitions=[
      wire_transition("explore", "propose"),
      wire_transition("propose", "implement"),
      wire_transition("implement", "verify"),
      wire_transition("verify", "implement"),
      wire_transition("verify", "archive"),
    ],
    gates=[
      { name: "Scorecard Floor", in_allow: true, },
      { name: "Error Findings", in_allow: true, },
      { name: "Reading Packet Artifacts", in_allow: true, },
      { name: "Data Dictionary Hygiene", in_allow: true, },
      { name: "Task Completion", in_allow: true, },
    ],
    problems=ReadOnlyArray::from_array(problems),
  )
}

///|
fn wire_sdlc_reply(
  workflow : @app.WireEffectiveWorkflow,
  contract : @app.WireItemContract,
) -> @app.WorkspaceSdlc raise {
  {
    workspace: main_ws_id(),
    rollup_outcome: Unscored,
    workflow: {
      preset: "regulated-bpmn-v1",
      min_scorecard: 60,
      require_security_gate: false,
      source_origin: ".mission-control/workflow.toml",
    },
    effective_workflow: workflow,
    evaluations: [
      {
        item_id: "urn:mc:intent:add-status-11111111",
        slug: "add-status",
        stage: "propose",
        outcome: Unscored,
        lowest_member_score: None,
        member_count: 0,
        error_findings: 0,
        rule_problems: 0,
        rubric_digest: "fnv1a64:5d0c9a1b7e3f2a44",
        next_stage: Some("implement"),
        gates_passed: true,
        gates: [],
        documents: [],
        contract,
        gate_facts: None,
      },
    ],
    policy_notes: [],
  }
}

///|
/// The JSON text of a reply without one field of the top level or of the
/// first item evaluation, as the release before this change writes it.
fn reply_text_without(
  reply : @app.WorkspaceSdlc,
  top? : String,
  item? : String,
) -> String raise {
  guard reply.to_json() is Object(fields) else {
    fail("the reply is an object")
  }
  if top is Some(key) {
    fields.remove(key)
  }
  if item is Some(key) {
    guard fields.get("evaluations") is Some(Array([Object(first), ..])) else {
      fail("the reply has one item evaluation")
    }
    first.remove(key)
  }
  Json::object(fields).stringify()
}

///|
test "effective workflow round-trip: six stages, one stage off, five transitions, five gates and one problem" {
  let workflow = regulated_wire_workflow([
    wire_problem(OverrideRefused, source=workflow_setting("min_scorecard")),
  ])
  let reply = wire_sdlc_reply(workflow, StageNotInWorkflow)
  let decoded : @app.WorkspaceSdlc = @json.from_json(
    @json.parse(reply.to_json().stringify()),
  )
  assert_eq(decoded, reply)
  assert_eq(decoded.effective_workflow.stages.length(), 6)
  assert_eq(
    decoded.effective_workflow.stages
    .iter()
    .filter(stage => !stage.enabled)
    .map(stage => stage.id.to_string())
    .collect(),
    ["security"],
  )
  assert_eq(decoded.effective_workflow.transitions.length(), 5)
  assert_eq(decoded.effective_workflow.gates.length(), 5)
  assert_eq(decoded.effective_workflow.problems.length(), 1)
  assert_eq(
    decoded.effective_workflow
    .stage(wire_stage_id("propose"))
    .map(stage => stage.label),
    Some("Propose"),
  )
  assert_eq(decoded.effective_workflow.stage(wire_stage_id("review")), None)
}

///|
test "reply of the release before this change: a reply without an effective workflow is refused" {
  let reply = wire_sdlc_reply(regulated_wire_workflow([]), StageNotInWorkflow)
  assert_true(
    !refuses(reply.to_json().stringify(), (_ : @app.WorkspaceSdlc) => ()),
  )
  assert_true(
    refuses(reply_text_without(reply, top="effective_workflow"), (
      _ : @app.WorkspaceSdlc,
    ) => ()),
  )
}

///|
test "item evaluation of the release before this change: an evaluation without a contract is refused" {
  let reply = wire_sdlc_reply(regulated_wire_workflow([]), StageNotInWorkflow)
  assert_true(
    refuses(reply_text_without(reply, item="contract"), (_ : @app.WorkspaceSdlc) => {
      ()
    }),
  )
}

///|
test "entry with a producer: the JSON has the kind, the producer and the two marks" {
  let entry = wire_entry(
    "security-sign-off",
    "Security sign off",
    producer="team:security",
  )
  assert_json(
    entry, "{\"artifact_kind\":{\"iri\":\"https://mission-control.local/ns/artifact-kind#security-sign-off\",\"label\":\"Security sign off\"},\"producer\":\"team:security\",\"overridable\":false,\"waived\":false,\"steps\":[{\"layer\":\"Preset\",\"source\":{\"BuiltIn\":\"regulated-bpmn-v1\"},\"change\":\"Defined\",\"result\":\"Applied\"}]}",
  )
}

///|
test "entry without a producer: the JSON has no producer" {
  let entry : @app.WireContractEntry = {
    ..wire_entry("proposal", "Proposal"),
    steps: [],
  }
  assert_json(
    entry, "{\"artifact_kind\":{\"iri\":\"https://mission-control.local/ns/artifact-kind#proposal\",\"label\":\"Proposal\"},\"overridable\":false,\"waived\":false,\"steps\":[]}",
  )
  let decoded : @app.WireContractEntry = @json.from_json(
    @json.parse(entry.to_json().stringify()),
  )
  assert_eq(decoded.producer, None)
}

///|
test "step of a refused setting: the JSON uses the union encoding" {
  let step : @app.WireWorkflowStep = {
    layer: Workspace,
    source: workflow_setting("min_scorecard"),
    change: ScoreFloorSet(wire_floor(60)),
    result: Refused(NotOverridable),
  }
  assert_json(
    step, "{\"layer\":\"Workspace\",\"source\":{\"Setting\":{\"file\":\".mission-control/workflow.toml\",\"key\":\"min_scorecard\"}},\"change\":{\"ScoreFloorSet\":60},\"result\":{\"Refused\":\"NotOverridable\"}}",
  )
}

///|
test "step of a built-in pack: the JSON names the pack" {
  assert_json(
    preset_step("openspec-sdlc-v1"),
    "{\"layer\":\"Preset\",\"source\":{\"BuiltIn\":\"openspec-sdlc-v1\"},\"change\":\"Defined\",\"result\":\"Applied\"}",
  )
}

///|
test "step with a tag field: a source with the field kind is refused" {
  assert_true(
    refuses(
      "{\"kind\":\"setting\",\"file\":\".mission-control/workflow.toml\",\"key\":\"min_scorecard\"}",
      (_ : @app.WireWorkflowSource) => (),
    ),
  )
  assert_true(
    refuses(
      "{\"layer\":\"Workspace\",\"source\":{\"kind\":\"setting\",\"file\":\".mission-control/workflow.toml\",\"key\":\"min_scorecard\"},\"change\":\"Waived\",\"result\":\"Applied\"}",
      (_ : @app.WireWorkflowStep) => (),
    ),
  )
  assert_true(
    refuses("{\"type\":\"Refused\",\"reason\":\"NotOverridable\"}", (
      _ : @app.WireWorkflowResult,
    ) => ()),
  )
}

///|
test "refused mark of the workspace layer: the change is MarkSet and the reason is MarkNotPermitted" {
  let step : @app.WireWorkflowStep = {
    layer: Workspace,
    source: PackFile(".mission-control/workflows/team.yaml"),
    change: MarkSet(true),
    result: Refused(MarkNotPermitted),
  }
  assert_json(
    step, "{\"layer\":\"Workspace\",\"source\":{\"PackFile\":\".mission-control/workflows/team.yaml\"},\"change\":{\"MarkSet\":true},\"result\":{\"Refused\":\"MarkNotPermitted\"}}",
  )
}

///|
test "setting with the same value: the result is NotApplied with SameValue" {
  let step : @app.WireWorkflowStep = {
    layer: Workspace,
    source: workflow_setting("min_scorecard"),
    change: ScoreFloorSet(wire_floor(85)),
    result: NotApplied(SameValue),
  }
  assert_json(
    step, "{\"layer\":\"Workspace\",\"source\":{\"Setting\":{\"file\":\".mission-control/workflow.toml\",\"key\":\"min_scorecard\"}},\"change\":{\"ScoreFloorSet\":85},\"result\":{\"NotApplied\":\"SameValue\"}}",
  )
}

///|
test "each change and each reason of a merge step round-trips" {
  let changes : Array[(@app.WireWorkflowChange, String)] = [
    (Defined, "\"Defined\""),
    (EntryAdded, "\"EntryAdded\""),
    (ProducerSet("team:security"), "{\"ProducerSet\":\"team:security\"}"),
    (Waived, "\"Waived\""),
    (ScoreFloorSet(wire_floor(0)), "{\"ScoreFloorSet\":0}"),
    (StageTurnedOn, "\"StageTurnedOn\""),
    (StageTurnedOff, "\"StageTurnedOff\""),
    (MarkSet(false), "{\"MarkSet\":false}"),
  ]
  for change in changes {
    assert_json(change.0, change.1)
  }
  let results : Array[(@app.WireWorkflowResult, String)] = [
    (Applied, "\"Applied\""),
    (Refused(NotOverridable), "{\"Refused\":\"NotOverridable\"}"),
    (Refused(MarkNotPermitted), "{\"Refused\":\"MarkNotPermitted\"}"),
    (Refused(InitialStage), "{\"Refused\":\"InitialStage\"}"),
    (NotApplied(SameValue), "{\"NotApplied\":\"SameValue\"}"),
  ]
  for result in results {
    assert_json(result.0, result.1)
  }
  let layers : Array[(@app.WireWorkflowLayer, String)] = [
    (Preset, "\"Preset\""),
    (PolicyRoot, "\"PolicyRoot\""),
    (Workspace, "\"Workspace\""),
  ]
  for layer in layers {
    assert_json(layer.0, layer.1)
  }
}

///|
test "change that is not known: a step with the change Removed is refused" {
  assert_true(refuses("\"Removed\"", (_ : @app.WireWorkflowChange) => ()))
  assert_true(
    refuses(
      "{\"layer\":\"Preset\",\"source\":{\"BuiltIn\":\"openspec-sdlc-v1\"},\"change\":\"Removed\",\"result\":\"Applied\"}",
      (_ : @app.WireWorkflowStep) => (),
    ),
  )
  assert_true(
    refuses("{\"ScoreFloorSet\":150}", (_ : @app.WireWorkflowChange) => ()),
  )
  assert_true(
    refuses("{\"Refused\":\"RuleOfTheMerge\"}", (_ : @app.WireWorkflowResult) => {
      ()
    }),
  )
  assert_true(
    refuses("{\"NotApplied\":\"TargetAbsent\"}", (_ : @app.WireWorkflowResult) => {
      ()
    }),
  )
  assert_true(refuses("\"Organization\"", (_ : @app.WireWorkflowLayer) => ()))
  assert_true(
    refuses("{\"BuiltIn\":\"OpenSpec SDLC\"}", (_ : @app.WireWorkflowSource) => {
      ()
    }),
  )
}

///|
test "problems round-trip: each code keeps its message and its source" {
  let codes : Array[@app.WireWorkflowProblemCode] = [
    OverrideRefused,
    ChangeRefused,
    ChangeNotApplied,
    NameConflict,
    NotUsable,
    PolicyNotApplied,
    PackInvalid,
    NestedWorkflowUnknown,
    NestedWorkflowCycle,
    NestedWorkflowLimitExceeded,
  ]
  let problems : Array[@app.WireWorkflowProblem] = []
  for index, code in codes {
    let source : @app.WireWorkflowSource? = match index % 3 {
      0 => Some(PackFile(".mission-control/workflows/team.yaml"))
      1 => Some(workflow_setting("preset"))
      _ => None
    }
    problems.push({ code, message: "problem \{index}", source, })
  }
  let workflow = regulated_wire_workflow(problems)
  let decoded : @app.WireEffectiveWorkflow = @json.from_json(
    @json.parse(workflow.to_json().stringify()),
  )
  assert_eq(decoded.problems.length(), 10)
  for index, problem in decoded.problems {
    assert_eq(problem, problems[index])
  }
  assert_eq(codes.map(code => code.to_json().stringify()), [
    "\"OverrideRefused\"", "\"ChangeRefused\"", "\"ChangeNotApplied\"", "\"NameConflict\"",
    "\"NotUsable\"", "\"PolicyNotApplied\"", "\"PackInvalid\"", "\"NestedWorkflowUnknown\"",
    "\"NestedWorkflowCycle\"", "\"NestedWorkflowLimitExceeded\"",
  ])
  let without_source : @app.WireWorkflowProblem = {
    code: NotUsable,
    message: "the workflow `team` is not usable",
    source: None,
  }
  assert_json(
    without_source, "{\"code\":\"NotUsable\",\"message\":\"the workflow `team` is not usable\"}",
  )
}

///|
test "forward-compatible problem code: unrecognized non-empty code decodes to Unknown and round-trips, empty or non-string refused" {
  let future : @app.WireWorkflowProblem = @json.from_json(
    @json.parse("{\"code\":\"FutureWorkflowProblem\",\"message\":\"m\"}"),
  )
  assert_eq(future.code, Unknown("FutureWorkflowProblem"))
  assert_eq(
    future.to_json().stringify(),
    "{\"code\":\"FutureWorkflowProblem\",\"message\":\"m\"}",
  )
  let workflow = regulated_wire_workflow([wire_problem(NotUsable)])
  let text = workflow
    .to_json()
    .stringify()
    .replace(
      old="\"code\":\"NotUsable\"",
      new="\"code\":\"FutureWorkflowProblem\"",
    )
  let decoded : @app.WireEffectiveWorkflow = @json.from_json(@json.parse(text))
  assert_eq(decoded.problems[0].code, Unknown("FutureWorkflowProblem"))
  assert_eq(
    decoded.problems[0].code.to_json(),
    Json::string("FutureWorkflowProblem"),
  )
  // Empty string or non-string codes are still refused.
  assert_true(
    refuses("{\"code\":\"\",\"message\":\"m\"}", (_ : @app.WireWorkflowProblem) => {
      ()
    }),
  )
  assert_true(
    refuses("{\"code\":42,\"message\":\"m\"}", (_ : @app.WireWorkflowProblem) => {
      ()
    }),
  )
}

///|
test "evaluated contract: the JSON has the status and the artifacts of each kind" {
  let contract : @app.WireItemContract = Evaluated(
    requires=[
      {
        artifact_kind: wire_kind("proposal", "Proposal"),
        status: Present,
        artifacts: [
          {
            iri: @app.WireIri::WireIri(
              "https://mission-control.local/files/workspace/openspec/changes/add-status/proposal.md",
            ),
            path: Some("openspec/changes/add-status/proposal.md"),
            origin: BuiltIn,
          },
        ],
      },
    ],
    produces=[],
  )
  assert_json(
    contract, "{\"Evaluated\":{\"requires\":[{\"artifact_kind\":{\"iri\":\"https://mission-control.local/ns/artifact-kind#proposal\",\"label\":\"Proposal\"},\"status\":\"Present\",\"artifacts\":[{\"iri\":\"https://mission-control.local/files/workspace/openspec/changes/add-status/proposal.md\",\"path\":\"openspec/changes/add-status/proposal.md\",\"origin\":\"BuiltIn\"}]}],\"produces\":[]}}",
  )
  let reply = wire_sdlc_reply(regulated_wire_workflow([]), contract)
  let decoded : @app.WorkspaceSdlc = @json.from_json(
    @json.parse(reply.to_json().stringify()),
  )
  assert_eq(decoded.evaluations[0].contract, contract)
}

///|
test "stage that the workflow does not have: the JSON is the string StageNotInWorkflow" {
  let contract : @app.WireItemContract = StageNotInWorkflow
  assert_json(contract, "\"StageNotInWorkflow\"")
  assert_true(refuses("\"NotEvaluated\"", (_ : @app.WireItemContract) => ()))
  assert_true(
    refuses("{\"kind\":\"Evaluated\",\"requires\":[],\"produces\":[]}", (
      _ : @app.WireItemContract,
    ) => ()),
  )
}

///|
test "missing entry with an expected producer: the JSON has the detail ProducerExpected" {
  let entry : @app.WireStatusEntry = {
    artifact_kind: wire_kind("security-sign-off", "Security sign off"),
    status: Missing(Some(ProducerExpected("team:security"))),
    artifacts: [],
  }
  assert_json(
    entry, "{\"artifact_kind\":{\"iri\":\"https://mission-control.local/ns/artifact-kind#security-sign-off\",\"label\":\"Security sign off\"},\"status\":\"Missing\",\"artifacts\":[],\"detail\":{\"ProducerExpected\":\"team:security\"}}",
  )
}

///|
test "status entry without a detail: the JSON has no detail for each status" {
  let statuses : Array[(@app.WireContractStatus, String)] = [
    (Present, "Present"),
    (Stale, "Stale"),
    (Missing(None), "Missing"),
    (NotTracked, "NotTracked"),
  ]
  for status in statuses {
    let entry : @app.WireStatusEntry = {
      artifact_kind: wire_kind("task-list", "Task list"),
      status: status.0,
      artifacts: [],
    }
    assert_json(
      entry,
      "{\"artifact_kind\":{\"iri\":\"https://mission-control.local/ns/artifact-kind#task-list\",\"label\":\"Task list\"},\"status\":\"\{status.1}\",\"artifacts\":[]}",
    )
  }
}

///|
test "detail with a status that is not missing: the status entry is refused" {
  for status in ["Present", "Stale", "NotTracked"] {
    assert_true(
      refuses(
        "{\"artifact_kind\":{\"iri\":\"https://mission-control.local/ns/artifact-kind#security-sign-off\",\"label\":\"Security sign off\"},\"status\":\"\{status}\",\"artifacts\":[],\"detail\":{\"ProducerExpected\":\"team:security\"}}",
        (_ : @app.WireStatusEntry) => (),
      ),
    )
  }
  assert_true(
    refuses(
      "{\"artifact_kind\":{\"iri\":\"https://mission-control.local/ns/artifact-kind#proposal\",\"label\":\"Proposal\"},\"status\":\"Waived\",\"artifacts\":[]}",
      (_ : @app.WireStatusEntry) => (),
    ),
  )
  assert_true(
    refuses(
      "{\"artifact_kind\":{\"iri\":\"https://mission-control.local/ns/artifact-kind#proposal\",\"label\":\"Proposal\"},\"status\":\"Missing\",\"artifacts\":[],\"detail\":{\"KindExpected\":\"proposal\"}}",
      (_ : @app.WireStatusEntry) => (),
    ),
  )
}

///|
test "artifact that is not a file of the workspace: the JSON has no path" {
  let artifact : @app.WireContractArtifact = {
    iri: @app.WireIri::WireIri("https://example.org/pull/12"),
    path: None,
    origin: PolicyRoot,
  }
  assert_json(
    artifact, "{\"iri\":\"https://example.org/pull/12\",\"origin\":\"PolicyRoot\"}",
  )
  let layered : @app.WireContractArtifact = {
    iri: @app.WireIri::WireIri("urn:mc:res:01JABCDEFGHJKMNPQRSTVWXYZ0"),
    path: Some("docs/design.md"),
    origin: BundleLayer(label="team"),
  }
  assert_json(
    layered, "{\"iri\":\"urn:mc:res:01JABCDEFGHJKMNPQRSTVWXYZ0\",\"path\":\"docs/design.md\",\"origin\":{\"BundleLayer\":{\"label\":\"team\"}}}",
  )
}

///|
test "origin that is not valid: an artifact with the origin Adapter is refused" {
  assert_true(
    refuses(
      "{\"iri\":\"https://example.org/pull/12\",\"origin\":\"Adapter\"}",
      (_ : @app.WireContractArtifact) => (),
    ),
  )
  assert_true(
    refuses("{\"iri\":\"pull/12\",\"origin\":\"PolicyRoot\"}", (
      _ : @app.WireContractArtifact,
    ) => ()),
  )
}

///|
/// The JSON text of an effective workflow with two stages, for the decode
/// refusals. The caller gives the text of each part that a test changes.
fn small_workflow_text(
  name~ : String = "team-delivery",
  first~ : String = "explore",
  second~ : String = "propose",
  floor~ : String = "85",
  end~ : String = "propose",
  kind~ : String = "https://mission-control.local/ns/artifact-kind#task-list",
) -> String {
  "{\"name\":\"\{name}\",\"title\":\"Team delivery\",\"score_floor\":{\"value\":\{floor},\"overridable\":true,\"steps\":[]},\"stages\":[{\"id\":\"\{first}\",\"label\":\"Explore\",\"enabled\":true,\"overridable\":false,\"steps\":[],\"requires\":[],\"produces\":[]},{\"id\":\"\{second}\",\"label\":\"Propose\",\"enabled\":true,\"overridable\":false,\"steps\":[],\"requires\":[{\"artifact_kind\":{\"iri\":\"\{kind}\",\"label\":\"Task list\"},\"overridable\":false,\"waived\":false,\"steps\":[]}],\"produces\":[]}],\"transitions\":[{\"from\":\"explore\",\"to\":\"\{end}\"}],\"gates\":[],\"problems\":[]}"
}

///|
test "validation of an effective workflow on decode: pre-change JSON without new fields decodes with empty defaults" {
  let workflow : @app.WireEffectiveWorkflow = @json.from_json(
    @json.parse(small_workflow_text()),
  )
  assert_eq(workflow.name.to_string(), "team-delivery")
  assert_eq(workflow.score_floor.value.to_int(), 85)
  assert_eq(workflow.children.length(), 0)
  assert_eq(workflow.stages[0].stage_steps.length(), 0)
  assert_eq(workflow.stages[0].roles.length(), 0)
  assert_eq(workflow.stages[0].nested_workflows.length(), 0)
  assert_eq(workflow.transitions[0].gate, None)
  let round_tripped : @app.WireEffectiveWorkflow = @json.from_json(
    @json.parse(workflow.to_json().stringify()),
  )
  assert_eq(round_tripped, workflow)
}

///|
test "transition to a stage that the workflow does not have: the workflow is refused" {
  assert_true(
    refuses(small_workflow_text(end="review"), (_ : @app.WireEffectiveWorkflow) => {
      ()
    }),
  )
  assert_true(
    refuses(small_workflow_text(first="start"), (_ : @app.WireEffectiveWorkflow) => {
      ()
    }),
  )
}

///|
test "score floor out of range: the workflow is refused" {
  for floor in ["150", "101", "-1"] {
    assert_true(
      refuses(small_workflow_text(floor~), (_ : @app.WireEffectiveWorkflow) => {
        ()
      }),
    )
  }
  for floor in ["0", "100"] {
    assert_true(
      !refuses(small_workflow_text(floor~), (_ : @app.WireEffectiveWorkflow) => {
        ()
      }),
    )
  }
}

///|
test "kind that is not an IRI: a contract entry with the kind `task list` is refused" {
  assert_true(
    refuses(
      "{\"artifact_kind\":{\"iri\":\"task list\",\"label\":\"Task list\"},\"overridable\":false,\"waived\":false,\"steps\":[]}",
      (_ : @app.WireContractEntry) => (),
    ),
  )
  for kind in ["task list", "task-list", ":task-list", "1bad:kind"] {
    assert_true(
      refuses(small_workflow_text(kind~), (_ : @app.WireEffectiveWorkflow) => ()),
    )
  }
  assert_true(
    !refuses(small_workflow_text(kind="urn:example:kind:runbook"), (
      _ : @app.WireEffectiveWorkflow,
    ) => ()),
  )
}

///|
test "names that are not valid and two stages with one identifier: the workflow is refused" {
  for name in ["Team Delivery", "", "1team", "team_delivery"] {
    assert_true(
      refuses(small_workflow_text(name~), (_ : @app.WireEffectiveWorkflow) => ()),
    )
  }
  assert_true(
    refuses(small_workflow_text(second="Propose", end="explore"), (
      _ : @app.WireEffectiveWorkflow,
    ) => ()),
  )
  assert_true(
    refuses(small_workflow_text(second="explore", end="explore"), (
      _ : @app.WireEffectiveWorkflow,
    ) => ()),
  )
}

///|
test "the constructors of the wire values give the problem of a refused value" {
  let problem = (make : () -> Unit raise @app.WireWorkflowError) => {
    try make() catch {
      err => Some(err)
    } noraise {
      _ => None
    }
  }
  let long = "a".repeat(65)
  assert_eq(
    problem(() => ignore(@app.WireWorkflowName::WireWorkflowName(long))),
    Some(WorkflowNameNotValid(long)),
  )
  assert_eq(
    problem(() => {
      ignore(@app.WireWorkflowName::WireWorkflowName("a".repeat(64)))
    }),
    None,
  )
  assert_eq(
    problem(() => ignore(@app.WireStageId::WireStageId("-propose"))),
    Some(StageIdNotValid("-propose")),
  )
  assert_eq(
    problem(() => ignore(@app.WireScoreFloor::WireScoreFloor(101))),
    Some(ScoreFloorNotInRange(101)),
  )
  assert_eq(
    problem(() => ignore(@app.WireIri::WireIri("no scheme"))),
    Some(IriNotAbsolute("no scheme")),
  )
  let explore = wire_stage_id("explore")
  let review = wire_stage_id("review")
  let make_workflow = (
    stages : Array[@app.WireWorkflowStage],
    transitions : Array[@app.WireStageTransition],
  ) => {
    @app.WireEffectiveWorkflow::WireEffectiveWorkflow(
      name=@app.WireWorkflowName::WireWorkflowName("team-delivery"),
      title="Team delivery",
      score_floor={
        value: @app.WireScoreFloor::WireScoreFloor(85),
        overridable: true,
        steps: [],
      },
      stages=ReadOnlyArray::from_array(stages),
      transitions=ReadOnlyArray::from_array(transitions),
      gates=[],
      problems=[],
    )
    |> ignore
  }
  let stage = wire_stage("explore", "Explore")
  let transition = wire_transition("explore", "review")
  assert_eq(
    problem(() => make_workflow([stage, stage], [])),
    Some(StageTwice(explore)),
  )
  assert_eq(
    problem(() => make_workflow([stage], [transition])),
    Some(TransitionEndNotStage(review)),
  )
  assert_true(
    @app.WireWorkflowError::TransitionEndNotStage(review)
    .message()
    .contains("review"),
  )
}

///|
test "extended WireEffectiveWorkflow round-trips steps, roles, gates, nested children, and enforces caps" {
  let role_po : @app.WireWorkflowRole = {
    iri: @app.WireIri("https://mission-control.local/ns/role#product-owner"),
    label: "Product owner",
  }
  let step : @app.WireStageStep = {
    id: @app.WireStepId("adversarial-review"),
    label: "Adversarial review",
    description: Some("Prove the proposal wrong"),
    enabled: true,
    overridable: false,
    roles: [role_po],
    steps: [preset_step("product-lifecycle-v1")],
  }
  let child_wf = @app.WireEffectiveWorkflow(
    name=wire_workflow_name("openspec-sdlc-v1"),
    title="OpenSpec SDLC v1",
    score_floor={ value: wire_floor(85), overridable: true, steps: [], },
    stages=[wire_stage("explore", "Explore")],
    transitions=[],
    gates=[],
    problems=[],
  )
  let refine : @app.WireWorkflowStage = {
    ..wire_stage("refine", "Refine"),
    stage_steps: [step],
    roles: [role_po],
  }
  let deliver : @app.WireWorkflowStage = {
    ..wire_stage("deliver", "Deliver"),
    nested_workflows: [wire_workflow_name("openspec-sdlc-v1")],
  }
  let root = @app.WireEffectiveWorkflow(
    name=wire_workflow_name("product-lifecycle-v1"),
    title="Product Lifecycle v1",
    score_floor={ value: wire_floor(85), overridable: true, steps: [], },
    stages=[refine, deliver],
    transitions=[
      wire_transition("refine", "deliver", gate=@app.WireGateId("ready")),
    ],
    gates=[],
    problems=[],
    children=[
      { name: wire_workflow_name("openspec-sdlc-v1"), workflow: child_wf, },
    ],
  )
  let decoded : @app.WireEffectiveWorkflow = @json.from_json(
    @json.parse(root.to_json().stringify()),
  )
  assert_eq(decoded, root)
  assert_eq(decoded.transitions[0].gate.map(g => g.to_string()), Some("ready"))
  assert_eq(decoded.children.length(), 1)
  // Cap check: 64 children (65 total workflows including root) is refused.
  let too_many_children : Array[@app.WireWorkflowChild] = []
  for i in 1..<=64 {
    let cname = wire_workflow_name("c\{i}")
    let cwf = @app.WireEffectiveWorkflow(
      name=cname,
      title="c\{i}",
      score_floor={ value: wire_floor(85), overridable: true, steps: [], },
      stages=[wire_stage("work", "Work")],
      transitions=[],
      gates=[],
      problems=[],
    )
    too_many_children.push({ name: cname, workflow: cwf, })
  }
  let root_name = wire_workflow_name("root")
  let root_floor = wire_floor(85)
  let root_stage = wire_stage("work", "Work")
  let cap_err : @app.WireWorkflowError? = try {
    ignore(
      @app.WireEffectiveWorkflow(
        name=root_name,
        title="Root",
        score_floor={ value: root_floor, overridable: true, steps: [], },
        stages=[root_stage],
        transitions=[],
        gates=[],
        problems=[],
        children=ReadOnlyArray::from_array(too_many_children),
      ),
    )
    None
  } catch {
    err => Some(err)
  }
  assert_eq(cap_err, Some(TooManyWorkflows(65)))
}

///|
test "shared workflow command request and reply DTOs round-trip" {
  let ws = main_ws_id()
  let list_reply : @app.WorkspaceWorkflows = Ready(
    workspace=ws,
    active_workflow=wire_workflow_name("product-lifecycle-v1"),
    packs=[
      {
        name: wire_workflow_name("product-lifecycle-v1"),
        title: "Product Lifecycle v1",
        description: Some("Overarching lifecycle"),
        kind: Definition,
        extends: None,
        layer: Preset,
        source: BuiltIn(wire_workflow_name("product-lifecycle-v1")),
        active: true,
        stage_count: 6,
        nested_count: 4,
      },
    ],
  )
  let decoded_list : @app.WorkspaceWorkflows = @json.from_json(
    @json.parse(list_reply.to_json().stringify()),
  )
  assert_eq(decoded_list, list_reply)
  let unavail : @app.WorkspaceWorkflows = Unavailable(
    workspace=ws,
    reason="folder missing",
  )
  let decoded_unavail : @app.WorkspaceWorkflows = @json.from_json(
    @json.parse(unavail.to_json().stringify()),
  )
  assert_eq(decoded_unavail, unavail)
  let validation : @app.WorkflowValidationReply = Ready(
    workspace=ws,
    packs_checked=5,
    findings=[
      {
        pack: Some("flow-a"),
        stage: Some("deliver"),
        code: "workflow-nested-cycle",
        message: "cycle detected",
        source: Some(PackFile(".mission-control/workflows/a.yaml")),
      },
    ],
  )
  let decoded_val : @app.WorkflowValidationReply = @json.from_json(
    @json.parse(validation.to_json().stringify()),
  )
  assert_eq(decoded_val, validation)
  let ws_ref : @app.WorkspaceRef = {
    project: @app.ProjectId("urn:mc:proj:demo-11223344"),
    workspace: ws,
  }
  let show_req : @app.ShowWorkflowRequest = {
    workspace: ws_ref,
    name: wire_workflow_name("product-lifecycle-v1"),
  }
  let decoded_show_req : @app.ShowWorkflowRequest = @json.from_json(
    @json.parse(show_req.to_json().stringify()),
  )
  assert_eq(decoded_show_req, show_req)
  let inspect_req : @app.InspectWorkflowRequest = {
    workspace: ws_ref,
    preset: Some(wire_workflow_name("product-lifecycle-v1")),
  }
  let decoded_req : @app.InspectWorkflowRequest = @json.from_json(
    @json.parse(inspect_req.to_json().stringify()),
  )
  assert_eq(decoded_req, inspect_req)
}

///|
test "WireEffectiveWorkflow rejects nested child tables and oversized JSON eagerly" {
  // 1. Constructor rejects non-flat child containing its own children (`ChildHasChildren`).
  let grandchild = @app.WireEffectiveWorkflow(
    name=wire_workflow_name("gc"),
    title="GC",
    score_floor={ value: wire_floor(85), overridable: true, steps: [], },
    stages=[wire_stage("work", "Work")],
    transitions=[],
    gates=[],
    problems=[],
  )
  let middle = @app.WireEffectiveWorkflow(
    name=wire_workflow_name("mid"),
    title="Mid",
    score_floor={ value: wire_floor(85), overridable: true, steps: [], },
    stages=[wire_stage("work", "Work")],
    transitions=[],
    gates=[],
    problems=[],
    children=[{ name: wire_workflow_name("gc"), workflow: grandchild, }],
  )
  let top_name = wire_workflow_name("top")
  let top_floor = wire_floor(85)
  let top_stage = wire_stage("work", "Work")
  let mid_name = wire_workflow_name("mid")
  let nested_err : @app.WireWorkflowError? = try {
    ignore(
      @app.WireEffectiveWorkflow(
        name=top_name,
        title="Top",
        score_floor={ value: top_floor, overridable: true, steps: [], },
        stages=[top_stage],
        transitions=[],
        gates=[],
        problems=[],
        children=[{ name: mid_name, workflow: middle, }],
      ),
    )
    None
  } catch {
    err => Some(err)
  }
  assert_eq(nested_err, Some(ChildHasChildren(wire_workflow_name("mid"))))

  // 2. Deeply nested JSON (depth 25) is rejected immediately at depth 2 without recursing.
  fn make_wf_json(
    wf_name : String,
    stages_json : Array[Json],
    children_json : Array[Json],
  ) -> Json {
    Json::object({
      "name": Json::string(wf_name),
      "title": Json::string(wf_name),
      "score_floor": Json::object({
        "value": Json::number(85.0),
        "overridable": Json::boolean(true),
        "steps": Json::array([]),
      }),
      "stages": Json::array(stages_json),
      "transitions": Json::array([]),
      "gates": Json::array([]),
      "problems": Json::array([]),
      "children": Json::array(children_json),
    })
  }
  fn make_stage_json(id : String, step_count : Int32) -> Json {
    let steps_arr : Array[Json] = []
    for i in 0..<step_count {
      steps_arr.push(
        Json::object({
          "id": Json::string("t\{i}"),
          "label": Json::string("Step \{i}"),
          "enabled": Json::boolean(true),
          "overridable": Json::boolean(true),
          "roles": Json::array([]),
          "steps": Json::array([]),
        }),
      )
    }
    Json::object({
      "id": Json::string(id),
      "label": Json::string(id),
      "enabled": Json::boolean(true),
      "overridable": Json::boolean(true),
      "steps": Json::array([]),
      "requires": Json::array([]),
      "produces": Json::array([]),
      "stage_steps": Json::array(steps_arr),
      "roles": Json::array([]),
      "nested_workflows": Json::array([]),
    })
  }
  let mut deep = make_wf_json("d25", [make_stage_json("s0", 0)], [])
  for d = 24; d >= 0; d = d - 1 {
    deep = make_wf_json("d\{d}", [make_stage_json("s0", 0)], [
      Json::object({ "name": Json::string("d\{d + 1}"), "workflow": deep }),
    ])
  }
  let deep_res : Result[@app.WireEffectiveWorkflow, @json.JsonDecodeError] = Ok(
    @json.from_json(deep),
  ) catch {
    err => Err(err)
  }
  assert_true(deep_res is Err(_))

  // 3. Oversized workflows (65 total) rejected eagerly.
  let too_many_wfs : Array[Json] = []
  for i in 1..<=64 {
    too_many_wfs.push(
      Json::object({
        "name": Json::string("c\{i}"),
        "workflow": make_wf_json("c\{i}", [make_stage_json("s0", 0)], []),
      }),
    )
  }
  let over_wfs_json = make_wf_json(
    "root",
    [make_stage_json("s0", 0)],
    too_many_wfs,
  )
  let over_wfs_res : Result[@app.WireEffectiveWorkflow, @json.JsonDecodeError] = Ok(
    @json.from_json(over_wfs_json),
  ) catch {
    err => Err(err)
  }
  assert_true(over_wfs_res is Err(_))

  // 4. Oversized stages (513 total across root + child) rejected eagerly.
  let root_stages_json : Array[Json] = []
  for i in 0..<300 {
    root_stages_json.push(make_stage_json("r\{i}", 0))
  }
  let child_stages_json : Array[Json] = []
  for i in 0..<213 {
    child_stages_json.push(make_stage_json("c\{i}", 0))
  }
  let over_stages_json = make_wf_json("root", root_stages_json, [
    Json::object({
      "name": Json::string("c1"),
      "workflow": make_wf_json("c1", child_stages_json, []),
    }),
  ])
  let over_stages_res : Result[
    @app.WireEffectiveWorkflow,
    @json.JsonDecodeError,
  ] = Ok(@json.from_json(over_stages_json)) catch { err => Err(err) }
  assert_true(over_stages_res is Err(_))

  // 5. Oversized steps (2049 total across root + child) rejected eagerly.
  let over_steps_json = make_wf_json("root", [make_stage_json("r0", 1025)], [
    Json::object({
      "name": Json::string("c1"),
      "workflow": make_wf_json("c1", [make_stage_json("c0", 1024)], []),
    }),
  ])
  let over_steps_res : Result[@app.WireEffectiveWorkflow, @json.JsonDecodeError] = Ok(
    @json.from_json(over_steps_json),
  ) catch {
    err => Err(err)
  }
  assert_true(over_steps_res is Err(_))
}
