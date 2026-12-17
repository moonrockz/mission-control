// Tests of the workflow of a workspace. Each test names the scenario of the
// delta `app/scorecards-and-sdlc` of the change `add-workflow-contracts` that
// it covers.

///|
let team_pack_file : String = ".mission-control/workflows/team.yaml"

///|
let settings_file : String = ".mission-control/workflow.toml"

///|
/// The files of a workspace, from the text of the settings file, the texts of
/// the committed project configuration files and the pack files.
fn workflow_files(
  settings? : String,
  config~ : Array[(String, String)] = [],
  policy_packs~ : Array[@core.WorkflowPackFile] = [],
  workspace_packs~ : Array[@core.WorkflowPackFile] = [],
  folder_file_count? : Int32,
) -> @core.WorkflowFiles {
  {
    settings_text: settings,
    policy: @core.parse_committed_project_workflow_policy(config[:]),
    policy_packs: ReadOnlyArray::from_array(policy_packs),
    workspace_packs: ReadOnlyArray::from_array(workspace_packs),
    folder_file_count,
  }
}

///|
fn no_dictionary(workspace : @app.WorkspaceId) -> @app.WorkspaceDictionary {
  {
    workspace,
    graphs: [],
    concepts: [],
    findings: [],
    ambiguities: [],
    problems: [],
  }
}

///|
fn flows_workspace() -> @app.WorkspaceId raise {
  @app.WorkspaceId("urn:mc:ws:flows-11223344")
}

///|
/// The effective workflow of the reply for the files, with the default labels.
fn effective_of(
  files : @core.WorkflowFiles,
) -> @app.WireEffectiveWorkflow raise {
  @core.WorkspaceWorkflow::of_files(files).to_wire(
    label=@core.artifact_kind_labels(no_dictionary(flows_workspace())),
  )
}

///|
fn workflow_stage(
  workflow : @app.WireEffectiveWorkflow,
  id : String,
) -> @app.WireWorkflowStage raise {
  guard workflow.stage(@app.WireStageId::WireStageId(id)) is Some(stage) else {
    fail("the workflow \{workflow.name} has no stage \{id}")
  }
  stage
}

///|
/// Each merge step of the workflow: of the score floor, of each stage and of
/// each entry.
fn all_steps(
  workflow : @app.WireEffectiveWorkflow,
) -> Array[@app.WireWorkflowStep] {
  let steps : Array[@app.WireWorkflowStep] = workflow.score_floor.steps
    .iter()
    .collect()
  for stage in workflow.stages {
    steps.append(stage.steps.iter().collect())
    for entry in stage.requires {
      steps.append(entry.steps.iter().collect())
    }
    for entry in stage.produces {
      steps.append(entry.steps.iter().collect())
    }
  }
  steps
}

///|
fn problem_codes(workflow : @app.WireEffectiveWorkflow) -> Array[String] {
  workflow.problems.iter().map(problem => problem.code.to_string()).collect()
}

///|
fn stage_ids(workflow : @app.WireEffectiveWorkflow) -> Array[String] {
  workflow.stages.iter().map(stage => stage.id.to_string()).collect()
}

///|
fn kind_names(entries : ReadOnlyArray[@app.WireContractEntry]) -> Array[String] {
  entries.iter().map(entry => local_name(entry.artifact_kind.iri)).collect()
}

///|
fn local_name(iri : @app.WireIri) -> String {
  let text = iri.to_string()
  match text.rev_find("#") {
    Some(at) => text[at + 1:].to_owned()
    None => text
  }
}

///|
let team_strict_pack : String =
  #|workflow: team-strict
  #|title: Team strict
  #|extends: openspec-sdlc-v1
  #|stages:
  #|  - id: implement
  #|    requires:
  #|      - kind: design
  #|

///|
let team_delivery_pack : String =
  #|workflow: team-delivery
  #|title: Team delivery
  #|initial: explore
  #|stages:
  #|  - id: explore
  #|    label: Explore
  #|  - id: propose
  #|    label: Propose
  #|    requires:
  #|      - kind: proposal
  #|  - id: proposal-review
  #|    label: Proposal review
  #|    requires:
  #|      - kind: proposal
  #|    produces:
  #|      - kind: review-verdict
  #|  - id: implement
  #|    label: Implement
  #|  - id: done
  #|    label: Done
  #|transitions:
  #|  - { from: explore, to: propose }
  #|  - { from: propose, to: proposal-review }
  #|  - { from: proposal-review, to: implement }
  #|  - { from: implement, to: done }
  #|

///|
let delivery_policy_pack : String =
  #|workflow: org-delivery
  #|extends: openspec-sdlc-v1
  #|score-floor: { value: 90, overridable: false }
  #|

///|
/// A document of a packet with this role and this workspace path.
fn packet_document(
  step : Int32,
  role : @app.WireArtifactRole,
  path : String,
) -> @app.WirePacketDocument {
  {
    step,
    role,
    title: path,
    path,
    summary: "",
    review: None,
    source_lines: ["# Add status", "", "The change adds a status line."],
    requirements: [],
    tasks: [],
  }
}

///|
/// The live change `add-status` in this stage, with a packet of the documents
/// of these roles.
fn add_status_item(
  stage : String,
  roles : Array[@app.WireArtifactRole],
) -> @app.WireIntentItem raise {
  let documents : Array[@app.WirePacketDocument] = []
  for index, role in roles {
    let file = match role {
      Proposal => "proposal.md"
      Design => "design.md"
      Tasks => "tasks.md"
      RequirementsSpecification(Proposed) => "specs/status/spec.md"
      RequirementsSpecification(Current) => "main/spec.md"
      Custom(name) => "\{name}.md"
    }
    documents.push(
      packet_document(index + 1, role, "openspec/changes/add-status/\{file}"),
    )
  }
  let id = Show::to_string(
    @core.live_intent_id_for_path(
      flows_workspace(),
      "openspec/changes/add-status/proposal.md",
    ).unwrap(),
  )
  {
    id,
    slug: "add-status",
    title: "Add status",
    adapter: @app.AdapterId::openspec(),
    stage,
    status: Active,
    origin_path: "openspec/changes/add-status",
    task_progress: { completed: 0, total: 0, },
    packet: { documents: ReadOnlyArray::from_array(documents), },
  }
}

///|
/// The reply of the evaluation of a workspace with one live item.
fn sdlc_reply(
  item : @app.WireIntentItem,
  files : @core.WorkflowFiles,
  dict? : @app.WorkspaceDictionary,
) -> @app.WorkspaceSdlc raise {
  let workspace = flows_workspace()
  let intent : @app.WorkspaceIntent = {
    workspace,
    items: [item],
    specs: [],
    diagnostics: [],
  }
  @core.evaluate_sdlc_pure(
    workspace,
    intent,
    dict.unwrap_or(no_dictionary(workspace)),
    @core.WorkspaceWorkflow::of_files(files),
  ).sdlc
}

///|
fn status_of(
  entries : ReadOnlyArray[@app.WireStatusEntry],
  name : String,
) -> @app.WireContractStatus raise {
  for entry in entries {
    if local_name(entry.artifact_kind.iri) == name {
      return entry.status
    }
  }
  fail("the contract has no kind \{name}")
}

///|
test "section workflow: the keys preset and use" {
  guard @core.parse_committed_project_workflow_policy([
      (
        "mission-control.toml", "[workflow]\npreset = \"regulated-bpmn-v1\"\nuse = [\"policies/delivery.yaml\", \"policies/audit.yaml\"]\n",
      ),
    ])
    is Loaded(preset~, uses~, problems~) else {
    fail("expected Loaded policy")
  }
  assert_eq(
    preset,
    Stated(text="regulated-bpmn-v1", file="mission-control.toml"),
  )
  assert_eq(uses.iter().collect(), [
    "policies/delivery.yaml", "policies/audit.yaml",
  ])
  assert_eq(problems.length(), 0)
  guard @core.parse_committed_project_workflow_policy([
      (
        ".mission-control/mission-control.yaml", "workflow:\n  preset: lid-v1\n  use:\n    - policies/delivery.yaml\n",
      ),
    ])
    is Loaded(preset=yaml_preset, uses=yaml_uses, ..) else {
    fail("expected Loaded YAML policy")
  }
  assert_eq(
    yaml_preset,
    Stated(text="lid-v1", file=".mission-control/mission-control.yaml"),
  )
  assert_eq(yaml_uses.iter().collect(), ["policies/delivery.yaml"])
  assert_eq(
    @core.parse_committed_project_workflow_policy([]),
    @core.CommittedWorkflowPolicy::none(),
  )
  assert_eq(
    @core.parse_committed_project_workflow_policy([
      ("mission-control.toml", "[kb]\nuse = [\"openspec\"]\n"),
    ]),
    @core.CommittedWorkflowPolicy::none(),
  )
}

///|
test "section workflow: a file of higher precedence gives the key" {
  guard @core.parse_committed_project_workflow_policy([
      (
        ".config/mission-control/config.toml", "[workflow]\npreset = \"lid-v1\"\n",
      ),
      ("mission-control.toml", "[workflow]\npreset = \"regulated-bpmn-v1\"\n"),
    ])
    is Loaded(preset~, ..) else {
    fail("expected Loaded policy")
  }
  assert_eq(
    preset,
    Stated(text="regulated-bpmn-v1", file="mission-control.toml"),
  )
}

///|
test "key that the section does not have: the problem names the key and the file" {
  guard @core.parse_committed_project_workflow_policy([
      ("mission-control.toml", "[workflow]\npresets = [\"lid-v1\"]\n"),
    ])
    is Loaded(preset~, problems~, ..) else {
    fail("expected Loaded policy")
  }
  assert_eq(preset, NotStated)
  assert_eq(problems.length(), 1)
  assert_eq(problems[0].key, "workflow.presets")
  assert_eq(problems[0].file, "mission-control.toml")
  let workflow = effective_of(
    workflow_files(config=[
      ("mission-control.toml", "[workflow]\npresets = [\"lid-v1\"]\n"),
    ]),
  )
  assert_eq(workflow.name.to_string(), "openspec-sdlc-v1")
  assert_eq(problem_codes(workflow), ["PackInvalid"])
  assert_true(workflow.problems[0].message.contains("`workflow.presets`"))
  assert_true(workflow.problems[0].message.contains("`mission-control.toml`"))
  assert_eq(
    workflow.problems[0].source,
    Some(Setting(file="mission-control.toml", key="workflow.presets")),
  )
}

///|
test "section workflow: a value of the wrong type and a file that does not parse give a problem" {
  guard @core.parse_committed_project_workflow_policy([
      ("mission-control.toml", "[workflow]\npreset = 3\nuse = \"packs.yaml\"\n"),
    ])
    is Loaded(preset=wrong_preset, uses=wrong_uses, problems=wrong_problems) else {
    fail("expected Loaded policy")
  }
  // The policy keeps the fact that the section states the key `preset`.
  assert_eq(wrong_preset, NotText(file="mission-control.toml"))
  assert_eq(wrong_uses.length(), 0)
  assert_eq(wrong_problems.iter().map(problem => problem.key).collect(), [
    "workflow.preset", "workflow.use",
  ])
  // A file that does not parse: the policy is NotReadable.
  guard @core.parse_committed_project_workflow_policy([
      ("mission-control.toml", "[workflow\npreset = \n"),
    ])
    is NotReadable(file=broken_file, problem=broken_problem, cause=LoadFailed) else {
    fail("expected NotReadable policy")
  }
  assert_eq(broken_file, "mission-control.toml")
  assert_eq(broken_problem.key, "workflow")
  assert_eq(broken_problem.file, "mission-control.toml")
  // A key `workflow` that is not a section gives the same fact.
  guard @core.parse_committed_project_workflow_policy([
      ("mission-control.toml", "workflow = \"regulated-bpmn-v1\"\n"),
    ])
    is NotReadable(file=scalar_file, problem=scalar_problem, cause=SchemaError) else {
    fail("expected NotReadable policy")
  }
  assert_eq(scalar_file, "mission-control.toml")
  assert_eq(scalar_problem.key, "workflow")
  assert_true(scalar_problem.message.contains("must be a section"))
  let not_a_name = effective_of(
    workflow_files(config=[
      ("mission-control.toml", "[workflow]\npreset = \"Regulated Flow\"\n"),
    ]),
  )
  assert_eq(not_a_name.name.to_string(), "openspec-sdlc-v1")
  assert_eq(problem_codes(not_a_name), ["PackInvalid", "NotUsable"])
  for problem in not_a_name.problems {
    assert_true(problem.message.contains("`Regulated Flow`"))
  }
  assert_eq(
    not_a_name.problems[0].source,
    Some(Setting(file="mission-control.toml", key="workflow.preset")),
  )
}

///|
/// A change pack of the workspace that gives the default workflow the score
/// floor 0.
let team_loose_pack : String =
  #|workflow: team-loose
  #|extends: openspec-sdlc-v1
  #|score-floor: { value: 0 }
  #|

///|
/// The names of the packs that the merge of the files applied, in its order.
fn applied_names(files : @core.WorkflowFiles) -> Array[String] {
  @core.WorkspaceWorkflow::of_files(files).effective.applied
  .iter()
  .map(pack => pack.name.to_string())
  .collect()
}

///|
/// The values of the key `workflow.preset` that are not the name of a
/// workflow: a wrong case, a space before the name, an empty text, and a
/// value that is not a text.
let invalid_policy_presets : Array[String] = [
  "\"Regulated-BPMN-v1\"", "\" regulated-bpmn-v1\"", "\"\"", "3", "[\"lid-v1\"]",
]

///|
test "preset of the policy root that is not a workflow name: a workspace pack does not take the place of the workflow" {
  for value in invalid_policy_presets {
    let config = [("mission-control.toml", "[workflow]\npreset = \{value}\n")]
    let files = workflow_files(
      settings="[workflow]\npreset = \"team-loose\"\n",
      config~,
      workspace_packs=[
        PackText(
          path=".mission-control/workflows/loose.yaml",
          text=team_loose_pack,
        ),
      ],
    )
    let workflow = effective_of(files)
    assert_eq(workflow.name.to_string(), "openspec-sdlc-v1")
    assert_eq(workflow.score_floor.value.to_int(), 85)
    assert_eq(applied_names(files), ["openspec-sdlc-v1"])
    assert_eq(problem_codes(workflow), [
      "PackInvalid", "NotUsable", "OverrideRefused",
    ])
    assert_eq(
      workflow.problems[0].source,
      Some(Setting(file="mission-control.toml", key="workflow.preset")),
    )
    assert_true(workflow.problems[2].message.contains("`team-loose`"))
    // The save of the settings does not accept the pack of the workspace.
    assert_false(files.accepts_preset("team-loose"))
    assert_true(files.accepts_preset("openspec-sdlc-v1"))
    // The same files without the key give the workflow of the workspace.
    let free = effective_of({
      ..files,
      policy: @core.CommittedWorkflowPolicy::none(),
    })
    assert_eq(free.name.to_string(), "team-loose")
    assert_eq(free.score_floor.value.to_int(), 0)
  }
}

///|
test "preset of the policy root that is not a workflow name: a workspace pack does not make a policy pack eligible" {
  // The pack `org-exempt` of the policy root extends the workspace pack
  // `team-flow` and waives an entry that only the policy root can waive.
  let exempt =
    #|workflow: org-exempt
    #|extends: team-flow
    #|stages:
    #|  - id: propose
    #|    requires:
    #|      - kind: proposal
    #|        waive: true
    #|
  let packs = (config : String) => {
    workflow_files(
      settings="[workflow]\npreset = \"team-flow\"\n",
      config=[("mission-control.toml", config)],
      policy_packs=[PackText(path="policies/exempt.yaml", text=exempt)],
      workspace_packs=[
        PackText(
          path=".mission-control/workflows/flow.yaml",
          text="workflow: team-flow\nextends: openspec-sdlc-v1\n",
        ),
      ],
    )
  }
  let proposal_waived = (workflow : @app.WireEffectiveWorkflow) => {
    let propose = workflow_stage(workflow, "propose")
    for entry in propose.requires {
      if local_name(entry.artifact_kind.iri) == "proposal" {
        return entry.waived
      }
    }
    fail("the stage propose requires no proposal")
  }
  for value in invalid_policy_presets {
    let files = packs(
      "[workflow]\npreset = \{value}\nuse = [\"policies/exempt.yaml\"]\n",
    )
    let workflow = effective_of(files)
    assert_eq(workflow.name.to_string(), "openspec-sdlc-v1")
    assert_eq(proposal_waived(workflow), false)
    assert_eq(applied_names(files), ["openspec-sdlc-v1"])
    assert_eq(problem_codes(workflow), [
      "PackInvalid", "NotUsable", "OverrideRefused", "PolicyNotApplied",
    ])
  }
  // With no key `preset`, the policy pack changes the pack that the workspace
  // selects.
  let free = effective_of(
    packs("[workflow]\nuse = [\"policies/exempt.yaml\"]\n"),
  )
  assert_eq(free.name.to_string(), "team-flow")
  assert_eq(proposal_waived(free), true)
  assert_eq(problem_codes(free), [])
}

///|
/// The committed project configurations whose section `workflow` the server
/// cannot read: a file that does not parse, and a key `workflow` that is a
/// text, a number and a list.
let unreadable_workflow_configs : Array[String] = [
  "[workflow\npreset = \n", "workflow = \"x\"\n", "workflow = 1\n", "workflow = [\"lid-v1\"]\n",
]

///|
test "section workflow that the server cannot read: a workspace pack does not take the place of the workflow" {
  for text in unreadable_workflow_configs {
    let files = workflow_files(
      settings="[workflow]\npreset = \"team-loose\"\n",
      config=[("mission-control.toml", text)],
      workspace_packs=[
        PackText(
          path=".mission-control/workflows/loose.yaml",
          text=team_loose_pack,
        ),
      ],
    )
    assert_true(files.policy is NotReadable(file="mission-control.toml", ..))
    let workflow = effective_of(files)
    assert_eq(workflow.name.to_string(), "openspec-sdlc-v1")
    assert_eq(workflow.score_floor.value.to_int(), 85)
    assert_eq(applied_names(files), ["openspec-sdlc-v1"])
    assert_eq(problem_codes(workflow), [
      "PackInvalid", "NotUsable", "OverrideRefused",
    ])
    // The first problem is the problem of the configuration.
    assert_eq(
      workflow.problems[0].source,
      Some(Setting(file="mission-control.toml", key="workflow")),
    )
    assert_true(workflow.problems[0].message.contains("`mission-control.toml`"))
    assert_true(workflow.problems[1].message.contains("cannot be read"))
    assert_true(workflow.problems[2].message.contains("`team-loose`"))
    // The save of the settings does not accept the pack of the workspace.
    assert_false(files.accepts_preset("team-loose"))
    assert_true(files.accepts_preset("openspec-sdlc-v1"))
    let refused = try {
      let _ = @core.serialize_workflow_toml(
        preset="team-loose",
        min_scorecard=85,
        require_security_gate=false,
        files~,
      )
      false
    } catch {
      InvalidPreset("team-loose") => true
      _ => false
    }
    assert_true(refused)
    // A workspace that selects no workflow has the two problems of the
    // configuration.
    let quiet = effective_of(
      workflow_files(config=[("mission-control.toml", text)]),
    )
    assert_eq(quiet.name.to_string(), "openspec-sdlc-v1")
    assert_eq(problem_codes(quiet), ["PackInvalid", "NotUsable"])
  }
}

///|
test "section workflow that the server cannot read: a workspace pack does not make a policy pack eligible" {
  // The key `workflow` of the file of higher precedence is not a section, and
  // a file of lower precedence names the pack `org-exempt` of the policy root.
  // The server reads no pack of the key `use` then.
  let files = workflow_files(
    settings="[workflow]\npreset = \"team-flow\"\n",
    config=[
      (
        ".config/mission-control/config.toml", "[workflow]\nuse = [\"policies/exempt.yaml\"]\n",
      ),
      ("mission-control.toml", "workflow = 1\n"),
    ],
    workspace_packs=[
      PackText(
        path=".mission-control/workflows/flow.yaml",
        text="workflow: team-flow\nextends: openspec-sdlc-v1\n",
      ),
    ],
  )
  assert_true(files.policy is NotReadable(file="mission-control.toml", ..))
  let workflow = effective_of(files)
  assert_eq(workflow.name.to_string(), "openspec-sdlc-v1")
  assert_eq(applied_names(files), ["openspec-sdlc-v1"])
  assert_eq(problem_codes(workflow), [
    "PackInvalid", "NotUsable", "OverrideRefused",
  ])
}

///|
test "section workflow that the server cannot read: a file of lower precedence with a key workflow that is not a section" {
  // The file of higher precedence has a section. The file of lower precedence
  // has a key `workflow` that is not a section, and the server cannot know
  // what that file states.
  let files = workflow_files(
    settings="[workflow]\npreset = \"team-loose\"\n",
    config=[
      (".config/mission-control/config.toml", "workflow = \"lid-v1\"\n"),
      ("mission-control.toml", "[workflow]\nuse = []\n"),
    ],
    workspace_packs=[
      PackText(
        path=".mission-control/workflows/loose.yaml",
        text=team_loose_pack,
      ),
    ],
  )
  assert_true(
    files.policy is NotReadable(file=".config/mission-control/config.toml", ..),
  )
  let workflow = effective_of(files)
  assert_eq(workflow.name.to_string(), "openspec-sdlc-v1")
  assert_eq(workflow.score_floor.value.to_int(), 85)
  assert_eq(problem_codes(workflow), [
    "PackInvalid", "NotUsable", "OverrideRefused",
  ])
  assert_eq(
    workflow.problems[0].source,
    Some(Setting(file=".config/mission-control/config.toml", key="workflow")),
  )
}

///|
test "workspace without a committed project configuration: the workspace selects its pack" {
  // No committed file: the policy root states no workflow policy.
  let files = workflow_files(settings="[workflow]\npreset = \"team-loose\"\n", workspace_packs=[
    PackText(path=".mission-control/workflows/loose.yaml", text=team_loose_pack),
  ])
  assert_eq(files.policy, @core.CommittedWorkflowPolicy::none())
  let workflow = effective_of(files)
  assert_eq(workflow.name.to_string(), "team-loose")
  assert_eq(workflow.score_floor.value.to_int(), 0)
  assert_eq(problem_codes(workflow), [])
  assert_true(files.accepts_preset("team-loose"))
  // A file with no key `workflow`, an empty file, and a key `workflow` with
  // no value or with no key give the same policy.
  let no_policy = [
    ("mission-control.toml", "[kb]\nuse = [\"openspec\"]\n"),
    ("mission-control.toml", ""),
    ("mission-control.toml", "[workflow]\n"),
    (".mission-control/mission-control.yaml", "workflow:\n"),
    (".mission-control/mission-control.yaml", "workflow: {}\n"),
  ]
  for file in no_policy {
    assert_eq(
      @core.parse_committed_project_workflow_policy([file]),
      @core.CommittedWorkflowPolicy::none(),
    )
  }
}

///|
test "valid preset of a save: a name that the policy root names and that only the workspace defines is not accepted" {
  // The policy root names `corp-flow`, and no pack of the policy root has the
  // name. The definition of the workspace has no right to the name.
  let corp_flow = team_delivery_pack.replace(
    old="workflow: team-delivery",
    new="workflow: corp-flow",
  )
  let files = workflow_files(
    config=[("mission-control.toml", "[workflow]\npreset = \"corp-flow\"\n")],
    workspace_packs=[
      PackText(path=".mission-control/workflows/corp.yaml", text=corp_flow),
      PackText(path=team_pack_file, text=team_strict_pack),
    ],
  )
  let workflow = effective_of(files)
  assert_eq(workflow.name.to_string(), "openspec-sdlc-v1")
  assert_eq(problem_codes(workflow), ["NameConflict", "NotUsable"])
  assert_false(files.accepts_preset("corp-flow"))
  // The workspace selects no pack of its own when the merge cannot use the
  // workflow of the policy root.
  assert_false(files.accepts_preset("team-strict"))
  assert_true(files.accepts_preset("openspec-sdlc-v1"))
  let refused = try {
    let _ = @core.serialize_workflow_toml(
      preset="corp-flow",
      min_scorecard=85,
      require_security_gate=false,
      files~,
    )
    false
  } catch {
    InvalidPreset("corp-flow") => true
    _ => false
  }
  assert_true(refused)
  // With no workflow of the policy root, the definition of the workspace is
  // a valid preset.
  let free : @core.WorkflowFiles = {
    ..files,
    policy: @core.CommittedWorkflowPolicy::none(),
  }
  assert_true(free.accepts_preset("corp-flow"))
  // A workflow of the policy root that the merge can use: the server accepts
  // that workflow and a pack that extends it, and no other pack.
  let pinned = workflow_files(
    config=[
      ("mission-control.toml", "[workflow]\npreset = \"regulated-bpmn-v1\"\n"),
    ],
    workspace_packs=[
      PackText(path=team_pack_file, text=team_strict_pack),
      PackText(
        path=".mission-control/workflows/regulated.yaml",
        text="workflow: team-regulated\nextends: regulated-bpmn-v1\n",
      ),
    ],
  )
  assert_true(pinned.accepts_preset("team-regulated"))
  assert_false(pinned.accepts_preset("team-strict"))
}

///|
test "project file with the section workflow: the read of the section kb accepts it" {
  let with_section = @core.parse_committed_project_kb_settings([
    (
      "mission-control.toml", "[workflow]\npreset = \"lid-v1\"\nuse = [\"policies/delivery.yaml\"]\n\n[kb]\nuse = [\"openspec\"]\n",
    ),
  ])
  let without_section = @core.parse_committed_project_kb_settings([
    ("mission-control.toml", "[kb]\nuse = [\"openspec\"]\n"),
  ])
  guard with_section is Loaded(settings~, problems~, structure_problems~, ..) else {
    fail("the configuration with the section loads")
  }
  guard without_section is Loaded(settings=plain, ..) else {
    fail("the configuration without the section loads")
  }
  assert_eq(problems.length(), 0)
  assert_eq(structure_problems.length(), 0)
  assert_eq(settings.uses, plain.uses)
}

///|
test "local override file: the committed files do not have it" {
  assert_false(
    @core.committed_project_config_files
    .iter()
    .any(file => file.contains("local")),
  )
}

///|
test "workspace without a workflow file: openspec-sdlc-v1 with the floor 85 and security off" {
  let workspace_workflow = @core.WorkspaceWorkflow::of_files(workflow_files())
  assert_eq(workspace_workflow.config_to_wire(), {
    preset: "openspec-sdlc-v1",
    min_scorecard: 85,
    require_security_gate: false,
    source_origin: "default",
  })
  let workflow = effective_of(workflow_files())
  assert_eq(workflow.name.to_string(), "openspec-sdlc-v1")
  assert_eq(workflow.title, "OpenSpec SDLC v1")
  assert_eq(workflow.score_floor.value.to_int(), 85)
  assert_false(workflow_stage(workflow, "security").enabled)
  assert_eq(workflow.problems.length(), 0)
  let steps = all_steps(workflow)
  assert_true(steps.length() > 0)
  for step in steps {
    assert_eq(step.layer, Preset)
    assert_eq(step.change, Defined)
    assert_eq(step.result, Applied)
  }
  assert_eq(workflow, effective_of(@core.WorkflowFiles::none()))
}

///|
test "pack of the workspace: the change pack adds a required kind with a step of the workspace layer" {
  let workflow = effective_of(
    workflow_files(settings="[workflow]\npreset = \"team-strict\"\n", workspace_packs=[
      PackText(path=team_pack_file, text=team_strict_pack),
    ]),
  )
  assert_eq(workflow.name.to_string(), "team-strict")
  assert_eq(workflow.title, "Team strict")
  assert_eq(workflow.problems.length(), 0)
  let implement = workflow_stage(workflow, "implement")
  assert_eq(kind_names(implement.requires), [
    "requirements-specification", "task-list", "design",
  ])
  assert_eq(implement.requires[2].steps.iter().collect(), [
    {
      layer: Workspace,
      source: PackFile(team_pack_file),
      change: EntryAdded,
      result: Applied,
    },
  ])
}

///|
test "security gate turned on: the stage is on with a step of the setting, and propose goes to security" {
  let files = workflow_files(
    settings="[workflow]\npreset = \"openspec-sdlc-v1\"\nrequire_security_gate = true\n",
  )
  let workflow = effective_of(files)
  let security = workflow_stage(workflow, "security")
  assert_true(security.enabled)
  assert_eq(security.steps[security.steps.length() - 1], {
    layer: Workspace,
    source: Setting(file=settings_file, key="require_security_gate"),
    change: StageTurnedOn,
    result: Applied,
  })
  assert_eq(workflow.problems.length(), 0)
  let workspace_workflow = @core.WorkspaceWorkflow::of_files(files)
  assert_eq(workspace_workflow.next_stage("propose"), Some("security"))
  assert_eq(workspace_workflow.next_stage("security"), Some("implement"))
  assert_true(workspace_workflow.config_to_wire().require_security_gate)
}

///|
test "security gate turned off for the regulated preset: propose goes to implement" {
  let files = workflow_files(
    settings="[workflow]\npreset = \"regulated-bpmn-v1\"\nrequire_security_gate = false\n",
  )
  let workflow = effective_of(files)
  assert_eq(workflow.name.to_string(), "regulated-bpmn-v1")
  assert_false(workflow_stage(workflow, "security").enabled)
  let workspace_workflow = @core.WorkspaceWorkflow::of_files(files)
  assert_eq(workspace_workflow.next_stage("propose"), Some("implement"))
  assert_eq(workspace_workflow.next_stage("security"), None)
  assert_false(workspace_workflow.config_to_wire().require_security_gate)
}

///|
test "regulated preset without the setting: security is on, and its only step has the preset layer" {
  let files = workflow_files(
    settings="[workflow]\npreset = \"regulated-bpmn-v1\"\n",
  )
  let workflow = effective_of(files)
  let security = workflow_stage(workflow, "security")
  assert_true(security.enabled)
  assert_eq(security.steps.iter().collect(), [
    {
      layer: Preset,
      source: BuiltIn(
        @app.WireWorkflowName::WireWorkflowName("regulated-bpmn-v1"),
      ),
      change: Defined,
      result: Applied,
    },
  ])
  // The settings of the reply have the state of the effective workflow for a
  // key that the file does not state.
  let config = @core.WorkspaceWorkflow::of_files(files).config_to_wire()
  assert_true(config.require_security_gate)
  assert_eq(config.min_scorecard, workflow.score_floor.value.to_int())
  assert_eq(config.source_origin, settings_file)
}

///|
test "security gate for a workflow without the stage: a problem names security and the key" {
  let workflow = effective_of(
    workflow_files(
      settings="[workflow]\npreset = \"lid-v1\"\nrequire_security_gate = true\n",
    ),
  )
  assert_eq(workflow.name.to_string(), "lid-v1")
  assert_eq(problem_codes(workflow), ["ChangeNotApplied"])
  assert_true(workflow.problems[0].message.contains("`security`"))
  assert_true(workflow.problems[0].message.contains("`require_security_gate`"))
  assert_eq(
    workflow.problems[0].source,
    Some(Setting(file=settings_file, key="require_security_gate")),
  )
}

///|
test "no security gate for a workflow without the stage: no problem for the setting" {
  let workflow = effective_of(
    workflow_files(
      settings="[workflow]\npreset = \"lid-v1\"\nmin_scorecard = 85\nrequire_security_gate = false\n",
    ),
  )
  assert_eq(workflow.name.to_string(), "lid-v1")
  assert_eq(workflow.problems.length(), 0)
}

///|
test "workspace with the preset custom-file: the settings keep the name, and the stages are of openspec-sdlc-v1" {
  let files = workflow_files(settings="[workflow]\npreset = \"custom-file\"\n")
  let workspace_workflow = @core.WorkspaceWorkflow::of_files(files)
  assert_eq(workspace_workflow.config_to_wire().preset, "custom-file")
  let workflow = effective_of(files)
  assert_eq(workflow.name.to_string(), "openspec-sdlc-v1")
  assert_eq(stage_ids(workflow), stage_ids(effective_of(workflow_files())))
  assert_eq(workflow.problems.length(), 0)
}

///|
test "pack with the name custom-file: the server uses no pack of the file and names the file" {
  let workflow = effective_of(
    workflow_files(settings="[workflow]\npreset = \"custom-file\"\n", workspace_packs=[
      PackText(
        path=team_pack_file,
        text="workflow: custom-file\ninitial: start\nstages:\n  - id: start\n",
      ),
    ]),
  )
  assert_eq(workflow.name.to_string(), "openspec-sdlc-v1")
  assert_eq(problem_codes(workflow), ["NameConflict"])
  assert_true(workflow.problems[0].message.contains("`\{team_pack_file}`"))
  assert_eq(workflow.problems[0].source, Some(PackFile(team_pack_file)))
}

///|
test "pack of the workspace layer: a definition of the workspace has steps of the preset layer with the file" {
  let workflow = effective_of(
    workflow_files(settings="[workflow]\npreset = \"team-delivery\"\n", workspace_packs=[
      PackText(path=team_pack_file, text=team_delivery_pack),
    ]),
  )
  assert_eq(workflow.name.to_string(), "team-delivery")
  assert_eq(stage_ids(workflow), [
    "explore", "propose", "proposal-review", "implement", "done",
  ])
  assert_eq(workflow.problems.length(), 0)
  for step in all_steps(workflow) {
    assert_eq(step.layer, Preset)
    assert_eq(step.source, PackFile(team_pack_file))
  }
}

///|
test "more than 64 files: the server reads the first 64 names, and the workflow has a problem" {
  let names : Array[String] = ["notes.md"]
  for index in 0..<70 {
    // The names are not in order in the folder.
    let number = (index * 37 % 70 + 100).to_string()
    names.push("pack-\{number}.yaml")
  }
  let (selected, count) = @core.workflow_pack_file_names(names[:])
  assert_eq(count, Some(70))
  assert_eq(selected.length(), 64)
  assert_eq(selected[0], "pack-100.yaml")
  assert_eq(selected[63], "pack-163.yaml")
  let workflow = effective_of(workflow_files(folder_file_count=70))
  assert_eq(problem_codes(workflow), ["PackInvalid"])
  assert_true(
    workflow.problems[0].message.contains("`.mission-control/workflows`"),
  )
  assert_true(workflow.problems[0].message.contains("64"))
  assert_true(workflow.problems[0].message.contains("70"))
}

///|
test "file with a different extension: the server does not read it as a pack" {
  let (selected, count) = @core.workflow_pack_file_names([
    "notes.md", "team.yaml", "README", "archive.yml", "a.yaml",
  ])
  assert_eq(selected, ["a.yaml", "team.yaml"])
  assert_eq(count, None)
  assert_eq(@core.workflow_pack_file_names([]), ([], None))
}

///|
test "pack that does not parse: openspec-sdlc-v1 with a problem that names the file, the line and the text" {
  let workflow = effective_of(
    workflow_files(workspace_packs=[
      PackText(
        path=team_pack_file,
        text="workflow: team-strict\ninitial: propose\nstages:\n  - id: Propose Stage\n",
      ),
    ]),
  )
  assert_eq(workflow.name.to_string(), "openspec-sdlc-v1")
  assert_eq(problem_codes(workflow), ["PackInvalid"])
  let message = workflow.problems[0].message
  assert_true(message.contains("`\{team_pack_file}`"))
  assert_true(message.contains("line 4"))
  assert_true(message.contains("Propose Stage"))
  assert_eq(workflow.problems[0].source, Some(PackFile(team_pack_file)))
}

///|
test "pack that the server did not read: the problem names the file and the reason" {
  let workflow = effective_of(
    workflow_files(
      config=[
        (
          "mission-control.toml", "[workflow]\nuse = [\"policies/delivery.yaml\"]\n",
        ),
      ],
      policy_packs=[
        PackRefused(
          path="policies/delivery.yaml",
          reason="the file has 3145728 bytes, and the limit is 2097152 bytes",
        ),
      ],
      workspace_packs=[
        PackRefused(
          path=team_pack_file,
          reason="the real path is outside the workspace root",
        ),
      ],
    ),
  )
  assert_eq(workflow.name.to_string(), "openspec-sdlc-v1")
  assert_eq(problem_codes(workflow), ["PackInvalid", "PackInvalid"])
  assert_true(workflow.problems[0].message.contains("`policies/delivery.yaml`"))
  assert_true(workflow.problems[0].message.contains("2097152"))
  assert_true(workflow.problems[1].message.contains("`\{team_pack_file}`"))
  assert_true(workflow.problems[1].message.contains("outside"))
}

///|
test "selected pack that does not parse: one pack-invalid problem and one not-usable problem" {
  let files = workflow_files(
    settings="[workflow]\npreset = \"team-strict\"\n",
    workspace_packs=[
      PackText(path=team_pack_file, text="workflow: team-strict\nextends: [\n"),
    ],
  )
  let workflow = effective_of(files)
  assert_eq(workflow.name.to_string(), "openspec-sdlc-v1")
  assert_eq(problem_codes(workflow), ["PackInvalid", "NotUsable"])
  assert_true(workflow.problems[1].message.contains("`team-strict`"))
  // The settings of the reply keep the name that the file has.
  assert_eq(
    @core.WorkspaceWorkflow::of_files(files).config_to_wire().preset,
    "team-strict",
  )
}

///|
test "preset that is not a workflow name: the default workflow with a not-usable problem" {
  let files = workflow_files(settings="[workflow]\npreset = \"My Flow\"\n")
  let workflow = effective_of(files)
  assert_eq(workflow.name.to_string(), "openspec-sdlc-v1")
  assert_eq(problem_codes(workflow), ["NotUsable"])
  assert_true(workflow.problems[0].message.contains("`My Flow`"))
  assert_eq(
    workflow.problems[0].source,
    Some(Setting(file=settings_file, key="preset")),
  )
  assert_eq(
    @core.WorkspaceWorkflow::of_files(files).config_to_wire().preset,
    "openspec-sdlc-v1",
  )
}

///|
test "score floor that the policy root fixes: the floor is 90 with a refused step of the setting" {
  let files = workflow_files(
    settings="[workflow]\nmin_scorecard = 60\n",
    config=[
      (
        "mission-control.toml", "[workflow]\nuse = [\"policies/delivery.yaml\"]\n",
      ),
    ],
    policy_packs=[
      PackText(path="policies/delivery.yaml", text=delivery_policy_pack),
    ],
  )
  let workflow = effective_of(files)
  assert_eq(workflow.name.to_string(), "openspec-sdlc-v1")
  assert_eq(workflow.score_floor.value.to_int(), 90)
  assert_false(workflow.score_floor.overridable)
  let steps = workflow.score_floor.steps
  assert_eq(steps[steps.length() - 1], {
    layer: Workspace,
    source: Setting(file=settings_file, key="min_scorecard"),
    change: ScoreFloorSet(@app.WireScoreFloor::WireScoreFloor(60)),
    result: Refused(NotOverridable),
  })
  assert_true(
    steps
    .iter()
    .any(step => {
      step.layer == PolicyRoot &&
      step.source == PackFile("policies/delivery.yaml") &&
      step.result == Applied
    }),
  )
  assert_eq(problem_codes(workflow), ["OverrideRefused"])
  let workspace_workflow = @core.WorkspaceWorkflow::of_files(files)
  // The settings keep what the file has, and the gates use the effective floor.
  assert_eq(workspace_workflow.config_to_wire().min_scorecard, 60)
  assert_eq(workspace_workflow.score_floor(), 90)
}

///|
test "workflow that the policy root names: the workspace cannot select a different workflow" {
  let workflow = effective_of(
    workflow_files(settings="[workflow]\npreset = \"lightweight-rfc-v1\"\n", config=[
      ("mission-control.toml", "[workflow]\npreset = \"regulated-bpmn-v1\"\n"),
    ]),
  )
  assert_eq(workflow.name.to_string(), "regulated-bpmn-v1")
  assert_eq(problem_codes(workflow), ["OverrideRefused"])
  assert_true(workflow.problems[0].message.contains("`regulated-bpmn-v1`"))
  assert_true(workflow.problems[0].message.contains("`lightweight-rfc-v1`"))
}

///|
test "definition of the workspace that the policy root names: one pack of the policy root and no name conflict" {
  let org_pack = team_delivery_pack.replace(
    old="workflow: team-delivery",
    new="workflow: org-flow",
  )
  let org_file = ".mission-control/workflows/org-flow.yaml"
  let workflow = effective_of(
    workflow_files(
      config=[
        (
          "mission-control.toml",
          "[workflow]\npreset = \"org-flow\"\nuse = [\"\{org_file}\"]\n",
        ),
      ],
      policy_packs=[PackText(path=org_file, text=org_pack)],
    ),
  )
  assert_eq(workflow.name.to_string(), "org-flow")
  assert_eq(workflow.problems.length(), 0)
  for step in all_steps(workflow) {
    assert_eq(step.source, PackFile(org_file))
  }
}

///|
test "gates of the default policy: the effective workflow lists the five gates, and allow needs each" {
  let workflow = effective_of(workflow_files())
  assert_eq(workflow.gates.iter().map(gate => gate.name).collect(), [
    "Scorecard Floor", "Error Findings", "Reading Packet Artifacts", "Data Dictionary Hygiene",
    "Task Completion",
  ])
  assert_true(workflow.gates.iter().all(gate => gate.in_allow))
}

///|
test "presets of the earlier releases and a pack of a workspace: the next stage is of the effective workflow" {
  let lightweight = @core.WorkspaceWorkflow::of_files(
    workflow_files(settings="[workflow]\npreset = \"lightweight-rfc-v1\"\n"),
  )
  assert_eq(lightweight.next_stage("verify"), Some("archived"))
  assert_eq(lightweight.next_stage("archived"), None)
  assert_eq(lightweight.next_stage("Not A Stage"), None)
  let team = @core.WorkspaceWorkflow::of_files(
    workflow_files(settings="[workflow]\npreset = \"team-delivery\"\n", workspace_packs=[
      PackText(path=team_pack_file, text=team_delivery_pack),
    ]),
  )
  assert_eq(team.next_stage("propose"), Some("proposal-review"))
}

///|
test "documents of a live change: four artifact facts with the kinds of the roles" {
  let item = add_status_item("propose", [
    Proposal,
    Design,
    Tasks,
    RequirementsSpecification(Proposed),
  ])
  let observed = @okf.Instant::of_millis(0L)
  let facts = @core.packet_artifact_facts(
    item,
    subject_iri=path => {
      @rdf.Iri::Iri("https://mission-control.local/files/workspace/" + path) catch {
        _ => @rdf.Iri::rdf_type()
      }
    },
    observed~,
  )
  assert_eq(facts.map(fact => fact.fact.kind.pack_text()), [
    "proposal", "design", "task-list", "requirements-specification",
  ])
  assert_eq(facts.map(fact => fact.path), [
    "openspec/changes/add-status/proposal.md", "openspec/changes/add-status/design.md",
    "openspec/changes/add-status/tasks.md", "openspec/changes/add-status/specs/status/spec.md",
  ])
  for fact in facts {
    assert_eq(fact.fact.work_item.as_str(), item.id)
    assert_eq(fact.fact.origin, BuiltIn)
    assert_eq(fact.fact.producer, None)
    assert_eq(fact.fact.valid_until, None)
  }
  assert_eq(@core.packet_tracked_kinds().map(kind => kind.pack_text()), [
    "proposal", "design", "requirements-specification", "task-list",
  ])
}

///|
test "document with a different role: the server states no artifact fact for it" {
  let item = add_status_item("propose", [
    Proposal,
    Custom("runbook"),
    RequirementsSpecification(Current),
  ])
  let facts = @core.packet_artifact_facts(
    item,
    subject_iri=_ => @rdf.Iri::rdf_type(),
    observed=@okf.Instant::of_millis(0L),
  )
  assert_eq(facts.map(fact => fact.fact.kind.pack_text()), ["proposal"])
}

///|
test "change in the stage propose: the contract has the status of each kind, and a document without a binding has the file IRI" {
  let item = add_status_item("propose", [
    Proposal,
    RequirementsSpecification(Proposed),
  ])
  let reply = sdlc_reply(item, workflow_files())
  assert_eq(reply.effective_workflow.name.to_string(), "openspec-sdlc-v1")
  let evaluation = reply.evaluations[0]
  assert_eq(evaluation.stage, "propose")
  assert_eq(evaluation.next_stage, Some("implement"))
  guard evaluation.contract is Evaluated(requires~, produces~) else {
    fail("the stage propose has a contract")
  }
  assert_eq(status_of(requires, "proposal"), Present)
  assert_eq(status_of(produces, "requirements-specification"), Present)
  assert_eq(status_of(produces, "design"), Missing(None))
  assert_eq(status_of(produces, "task-list"), Missing(None))
  assert_eq(requires[0].artifacts.iter().collect(), [
    {
      iri: @app.WireIri::WireIri(
        "https://mission-control.local/files/workspace/openspec/changes/add-status/proposal.md",
      ),
      path: Some("openspec/changes/add-status/proposal.md"),
      origin: BuiltIn,
    },
  ])
  assert_eq(requires[0].artifact_kind.label, "Proposal")
}

///|
test "kinds that no source states: code and test of the stage implement are not tracked" {
  let item = add_status_item("implement", [
    Proposal,
    RequirementsSpecification(Proposed),
    Tasks,
  ])
  let reply = sdlc_reply(item, workflow_files())
  guard reply.evaluations[0].contract is Evaluated(requires~, produces~) else {
    fail("the stage implement has a contract")
  }
  assert_eq(status_of(produces, "code"), NotTracked)
  assert_eq(status_of(produces, "test"), NotTracked)
  assert_eq(status_of(requires, "requirements-specification"), Present)
  assert_eq(status_of(requires, "task-list"), Present)
  assert_eq(reply.evaluations[0].next_stage, Some("verify"))
}

///|
test "stage that the workflow does not have: stage not in workflow, no next stage, and the same score and gates" {
  let item = add_status_item("propose", [
    Proposal,
    RequirementsSpecification(Proposed),
  ])
  let with_lid = sdlc_reply(
    item,
    workflow_files(settings="[workflow]\npreset = \"lid-v1\"\n"),
  )
  let with_default = sdlc_reply(item, workflow_files())
  assert_eq(with_lid.effective_workflow.name.to_string(), "lid-v1")
  let evaluation = with_lid.evaluations[0]
  assert_eq(evaluation.contract, StageNotInWorkflow)
  assert_eq(evaluation.next_stage, None)
  assert_eq(evaluation.stage, "propose")
  assert_eq(evaluation.outcome, with_default.evaluations[0].outcome)
  assert_eq(evaluation.gates, with_default.evaluations[0].gates)
  assert_eq(evaluation.gates_passed, with_default.evaluations[0].gates_passed)
  // A stage that is off gives the same result.
  let in_security = sdlc_reply(
    add_status_item("security", [Proposal, Design]),
    workflow_files(),
  )
  assert_eq(in_security.evaluations[0].contract, StageNotInWorkflow)
  assert_eq(in_security.evaluations[0].next_stage, None)
}

///|
test "labels of artifact kinds: the preferred label of the dictionary, or the default label of the kind" {
  let workspace = flows_workspace()
  let concept : @app.WireDictionaryConcept = {
    iri: "https://mission-control.local/ns/artifact-kind#task-list",
    kind: Concept,
    source_graph: None,
    graph_id: "artifact-kinds",
    graph_name: "Artifact kinds",
    origin: Local,
    access: ReadWrite,
    pref_label: "Task list of the team",
    definition: "The tasks of a change.",
    alt_labels: [],
    deprecated: false,
    broader: [],
    narrower: [],
    related: [],
    exact_matches: [],
    different_from: [],
    builtin_ancestor: None,
    constraints: [],
    turtle: "",
    jsonld: "",
  }
  let dict : @app.WorkspaceDictionary = {
    ..no_dictionary(workspace),
    concepts: [concept],
  }
  let workflow = @core.WorkspaceWorkflow::default().to_wire(
    label=@core.artifact_kind_labels(dict),
  )
  let propose = workflow_stage(workflow, "propose")
  let labels : Map[String, String] = Map([])
  for entry in propose.produces {
    labels[local_name(entry.artifact_kind.iri)] = entry.artifact_kind.label
  }
  assert_eq(labels.get("task-list"), Some("Task list of the team"))
  assert_eq(
    labels.get("requirements-specification"),
    Some("Requirements specification"),
  )
  let reply = sdlc_reply(
    add_status_item("propose", [Proposal]),
    workflow_files(),
    dict~,
  )
  guard reply.evaluations[0].contract is Evaluated(produces~, ..) else {
    fail("the stage propose has a contract")
  }
  assert_eq(
    produces
    .iter()
    .find_first(entry => local_name(entry.artifact_kind.iri) == "task-list")
    .map(entry => entry.artifact_kind.label),
    Some("Task list of the team"),
  )
}

///|
test "score floor that the workspace cannot lower: the gate input has the floor 90, and the floor gate fails" {
  let workspace = flows_workspace()
  let item = add_status_item("propose", [Proposal])
  let dict : @app.WorkspaceDictionary = {
    ..no_dictionary(workspace),
    findings: [
      {
        id: "audit-1",
        kind: "deprecated_synonym",
        term: "status line",
        suggested_label: "Status",
        suggested_iri: "https://org.example/status",
        document_path: "openspec/changes/add-status/proposal.md",
        excerpt: "status line",
      },
    ],
  }
  let fixed_floor = workflow_files(
    settings="[workflow]\nmin_scorecard = 60\n",
    config=[
      (
        "mission-control.toml", "[workflow]\nuse = [\"policies/delivery.yaml\"]\n",
      ),
    ],
    policy_packs=[
      PackText(path="policies/delivery.yaml", text=delivery_policy_pack),
    ],
  )
  let floor_gate = (reply : @app.WorkspaceSdlc) => {
    reply.evaluations[0].gates
    .iter()
    .find_first(gate => gate.name == "Scorecard Floor")
    .unwrap()
  }
  let refused = sdlc_reply(item, fixed_floor, dict~)
  // The one member has the score 85: 100 less 15 for the deprecated synonym.
  assert_eq(refused.evaluations[0].outcome, Scored(score=dec("85"), grade=B))
  assert_eq(refused.workflow.min_scorecard, 60)
  assert_eq(refused.effective_workflow.score_floor.value.to_int(), 90)
  assert_false(floor_gate(refused).passed)
  assert_true(floor_gate(refused).detail.contains(">= 90"))
  assert_false(refused.evaluations[0].gates_passed)
  // Without the policy of the policy root, the workspace lowers the floor.
  let lowered = sdlc_reply(
    item,
    workflow_files(settings="[workflow]\nmin_scorecard = 60\n"),
    dict~,
  )
  assert_eq(lowered.effective_workflow.score_floor.value.to_int(), 60)
  assert_true(floor_gate(lowered).passed)
  assert_true(floor_gate(lowered).detail.contains(">= 60"))
}

///|
test "valid preset of a save: a built-in name, custom-file and a usable pack of the files" {
  let files = workflow_files(
    policy_packs=[
      PackText(path="policies/delivery.yaml", text=delivery_policy_pack),
    ],
    workspace_packs=[
      PackText(path=team_pack_file, text=team_strict_pack),
      PackText(
        path=".mission-control/workflows/broken.yaml",
        text="workflow: broken-flow\nextends: no-such-flow\n",
      ),
    ],
  )
  for
    preset in [
      "openspec-sdlc-v1", "regulated-bpmn-v1", "lightweight-rfc-v1", "lid-v1", "custom-file",
      "team-strict", "org-delivery",
    ] {
    assert_true(files.accepts_preset(preset))
  }
  for preset in ["no-such-flow", "broken-flow", "Team Strict", ""] {
    assert_false(files.accepts_preset(preset))
  }
  assert_false(@core.WorkflowFiles::none().accepts_preset("team-strict"))
  let saved = @core.serialize_workflow_toml(
    preset="team-strict",
    min_scorecard=60,
    require_security_gate=false,
    files~,
  )
  assert_eq(
    @core.parse_workflow_settings(saved).0.preset,
    Some(Named(@workflows.WorkflowName("team-strict"))),
  )
  let refused = try {
    let _ = @core.serialize_workflow_toml(
      preset="no-such-flow",
      min_scorecard=60,
      require_security_gate=false,
      files~,
    )
    false
  } catch {
    InvalidPreset("no-such-flow") => true
    _ => false
  }
  assert_true(refused)
}

///|
test "workflow settings: a key that the file does not state has no value" {
  let (stated, notes) = @core.parse_workflow_settings(
    "[workflow]\nmin_scorecard = 70\n",
  )
  assert_eq(stated, {
    preset: None,
    min_scorecard: Some(@workflows.ScoreFloor(70)),
    require_security_gate: None,
    origin: settings_file,
  })
  assert_eq(notes.length(), 0)
  let (out_of_range, range_notes) = @core.parse_workflow_settings(
    "preset = \"lid-v1\"\nmin_scorecard = 150\nrequire_security_gate = true\n",
  )
  assert_eq(out_of_range, {
    preset: Some(Named(@workflows.WorkflowName("lid-v1"))),
    min_scorecard: None,
    require_security_gate: Some(true),
    origin: settings_file,
  })
  assert_eq(range_notes.length(), 1)
  let (broken, broken_notes) = @core.parse_workflow_settings("[workflow\n")
  assert_eq(broken, { ..@core.WorkflowSettings::none(), origin: settings_file, })
  assert_eq(broken_notes.length(), 1)
}

///|
test "workflow settings: the preset is a workflow name, custom-file, or a text that is not a name" {
  let preset_of = (text : String) => {
    @core.parse_workflow_settings("[workflow]\npreset = \"\{text}\"\n").0.preset
  }
  let team = @workflows.WorkflowName("team-strict")
  assert_eq(preset_of("team-strict"), Some(Named(team)))
  assert_eq(preset_of("custom-file"), Some(CustomFile))
  assert_eq(preset_of("My Flow"), Some(Invalid("My Flow")))
  assert_eq(@core.parse_workflow_settings("[workflow]\n").0.preset, None)
  // The text is the text of the file, and only a name selects a workflow.
  let cases : Array[(@core.PresetSetting, String, @workflows.WorkflowName?)] = [
    (Named(team), "team-strict", Some(team)),
    (CustomFile, "custom-file", Some(@workflows.default_workflow_name())),
    (Invalid("My Flow"), "My Flow", None),
  ]
  for entry in cases {
    let (preset, text, selected) = entry
    assert_eq(preset.text(), text)
    assert_eq(preset.workflow_name(), selected)
    assert_eq(@core.PresetSetting::parse(text), preset)
  }
  // A score floor is a value from 0 through 100: each other number gives a
  // note and no setting.
  for text in ["-1", "101", "4294967381"] {
    let (stated, notes) = @core.parse_workflow_settings(
      "[workflow]\nmin_scorecard = \{text}\n",
    )
    assert_eq(stated.min_scorecard, None)
    assert_eq(notes.length(), 1)
  }
  for value in [0, 100] {
    let (stated, notes) = @core.parse_workflow_settings(
      "[workflow]\nmin_scorecard = \{value}\n",
    )
    assert_eq(stated.min_scorecard, Some(@workflows.ScoreFloor(value)))
    assert_eq(notes.length(), 0)
  }
}

///|
test "workflow files that change: the digest changes with the text of a pack, of the settings and of the section" {
  let files = workflow_files(
    settings="[workflow]\npreset = \"team-strict\"\n",
    workspace_packs=[PackText(path=team_pack_file, text=team_strict_pack)],
  )
  let edited = workflow_files(
    settings="[workflow]\npreset = \"team-strict\"\n",
    workspace_packs=[
      PackText(
        path=team_pack_file,
        text=team_strict_pack + "      - kind: owner-approval\n",
      ),
    ],
  )
  assert_eq(
    files.digest(),
    workflow_files(settings="[workflow]\npreset = \"team-strict\"\n", workspace_packs=[
      PackText(path=team_pack_file, text=team_strict_pack),
    ]).digest(),
  )
  assert_true(files.digest() != edited.digest())
  assert_true(files.digest() != @core.WorkflowFiles::none().digest())
  assert_true(
    files.digest() !=
    workflow_files(
      settings="[workflow]\npreset = \"team-strict\"\nmin_scorecard = 70\n",
      workspace_packs=[PackText(path=team_pack_file, text=team_strict_pack)],
    ).digest(),
  )
  assert_true(
    workflow_files(config=[
      ("mission-control.toml", "[workflow]\npreset = \"lid-v1\"\n"),
    ]).digest() !=
    @core.WorkflowFiles::none().digest(),
  )
  // A configuration that the server cannot read, and its reason.
  let not_readable = (reason : String) => {
    let files : @core.WorkflowFiles = {
      ..@core.WorkflowFiles::none(),
      policy: @core.CommittedWorkflowPolicy::not_readable(
        "mission-control.toml", reason,
      ),
    }
    files.digest()
  }
  assert_true(not_readable("too large") != @core.WorkflowFiles::none().digest())
  assert_true(not_readable("too large") != not_readable("outside"))
  assert_true(
    workflow_files(config=[("mission-control.toml", "workflow = 1\n")]).digest() !=
    @core.WorkflowFiles::none().digest(),
  )
  assert_true(
    workflow_files(workspace_packs=[
      PackRefused(path=team_pack_file, reason="too large"),
    ]).digest() !=
    workflow_files(workspace_packs=[
      PackRefused(path=team_pack_file, reason="outside"),
    ]).digest(),
  )
  // The stage `implement` of the workflow of the edited pack requires the
  // added kind.
  let implement = workflow_stage(effective_of(edited), "implement")
  assert_true(kind_names(implement.requires).contains("owner-approval"))
}

///|
test "P1-1: top-level workflow set to nan/inf/-inf in TOML or YAML fails closed" {
  let cases : Array[(String, String)] = [
    ("mission-control.toml", "workflow = nan\n"),
    ("mission-control.toml", "workflow = inf\n"),
    ("mission-control.toml", "workflow = -inf\n"),
    ("mission-control.yaml", "workflow: .nan\n"),
    ("mission-control.yaml", "workflow: .inf\n"),
    ("mission-control.yaml", "workflow: -.inf\n"),
  ]
  for entry in cases {
    let (file, text) = entry
    let files = workflow_files(
      settings="[workflow]\npreset = \"team-loose\"\n",
      config=[(file, text)],
      workspace_packs=[
        PackText(
          path=".mission-control/workflows/loose.yaml",
          text=team_loose_pack,
        ),
      ],
    )
    assert_true(
      files.policy is NotReadable(file=got, ..) && got == file,
      msg="expected NotReadable for \{file}: \{text}",
    )
    let workflow = effective_of(files)
    assert_eq(workflow.name.to_string(), "openspec-sdlc-v1")
    assert_eq(workflow.score_floor.value.to_int(), 85)
    assert_eq(problem_codes(workflow), [
      "PackInvalid", "NotUsable", "OverrideRefused",
    ])
    assert_false(files.accepts_preset("team-loose"))
  }
  // Multi-file: higher-precedence `nan` fails closed instead of wiping a
  // lower-precedence pin, and lower-precedence `nan` fails closed too.
  let high_nan = workflow_files(
    settings="[workflow]\npreset = \"team-loose\"\n",
    config=[
      (
        ".config/mission-control/config.toml", "[workflow]\npreset = \"lid-v1\"\n",
      ),
      ("mission-control.toml", "workflow = nan\n"),
    ],
    workspace_packs=[
      PackText(
        path=".mission-control/workflows/loose.yaml",
        text=team_loose_pack,
      ),
    ],
  )
  assert_true(high_nan.policy is NotReadable(file="mission-control.toml", ..))
  assert_eq(effective_of(high_nan).name.to_string(), "openspec-sdlc-v1")
  assert_eq(effective_of(high_nan).score_floor.value.to_int(), 85)
  let low_nan = workflow_files(
    settings="[workflow]\npreset = \"team-loose\"\n",
    config=[
      (".config/mission-control/config.yaml", "workflow: .nan\n"),
      ("mission-control.toml", "[workflow]\npreset = \"lid-v1\"\n"),
    ],
    workspace_packs=[
      PackText(
        path=".mission-control/workflows/loose.yaml",
        text=team_loose_pack,
      ),
    ],
  )
  assert_true(
    low_nan.policy
    is NotReadable(file=".config/mission-control/config.yaml", ..),
  )
  assert_eq(effective_of(low_nan).name.to_string(), "openspec-sdlc-v1")
  assert_eq(effective_of(low_nan).score_floor.value.to_int(), 85)
}

///|
test "P1-2: YAML null fields inside workflow section fail closed while empty workflow section stays NoPreset" {
  // Empty top-level `workflow:` remains NoPreset (Loaded(NotStated)).
  assert_eq(
    @core.parse_committed_project_workflow_policy([
      ("mission-control.yaml", "workflow:\n"),
    ]),
    @core.CommittedWorkflowPolicy::none(),
  )
  // Null `preset` values (`preset:`, `preset: null`, `preset: ~`) are stated
  // invalid values (`NotText` + `workflow-pack-invalid`), never `NotStated`.
  for
    text in [
      "workflow:\n  preset:\n", "workflow:\n  preset: null\n", "workflow:\n  preset: ~\n",
    ] {
    let files = workflow_files(
      settings="[workflow]\npreset = \"team-loose\"\n",
      config=[("mission-control.yaml", text)],
      workspace_packs=[
        PackText(
          path=".mission-control/workflows/loose.yaml",
          text=team_loose_pack,
        ),
      ],
    )
    guard files.policy is Loaded(preset~, problems~, ..) else {
      fail("expected Loaded policy for \{text}")
    }
    assert_eq(preset, NotText(file="mission-control.yaml"))
    assert_eq(problems.length(), 1)
    assert_eq(problems[0].key, "workflow.preset")
    assert_eq(problems[0].file, "mission-control.yaml")
    let workflow = effective_of(files)
    assert_eq(workflow.name.to_string(), "openspec-sdlc-v1")
    assert_eq(workflow.score_floor.value.to_int(), 85)
    assert_eq(problem_codes(workflow), [
      "PackInvalid", "NotUsable", "OverrideRefused",
    ])
    assert_false(files.accepts_preset("team-loose"))
  }
  // `use: null` and unknown key `presets: null` each produce a problem.
  guard @core.parse_committed_project_workflow_policy([
      ("mission-control.yaml", "workflow:\n  use: null\n"),
    ])
    is Loaded(uses~, problems=use_problems, ..) else {
    fail("expected Loaded policy for use: null")
  }
  assert_eq(uses.length(), 0)
  assert_eq(use_problems.length(), 1)
  assert_eq(use_problems[0].key, "workflow.use")
  assert_eq(use_problems[0].file, "mission-control.yaml")
  guard @core.parse_committed_project_workflow_policy([
      ("mission-control.yaml", "workflow:\n  presets: null\n"),
    ])
    is Loaded(problems=unknown_problems, ..) else {
    fail("expected Loaded policy for presets: null")
  }
  assert_eq(unknown_problems.length(), 1)
  assert_eq(unknown_problems[0].key, "workflow.presets")
  assert_eq(unknown_problems[0].file, "mission-control.yaml")
}

///|
test "P3: empty subtable [workflow.preset] attributes to its own file and TOML dates are rejected as non-text" {
  // Multi-file `[workflow.preset]` must attribute to `mission-control.toml`,
  // not to the lower-precedence `files[0].0`.
  guard @core.parse_committed_project_workflow_policy([
      (
        ".config/mission-control/config.toml", "[workflow]\nuse = [\"policies/a.yaml\"]\n",
      ),
      ("mission-control.toml", "[workflow.preset]\n"),
    ])
    is Loaded(preset~, problems~, ..) else {
    fail("expected Loaded policy for [workflow.preset]")
  }
  assert_eq(preset, NotText(file="mission-control.toml"))
  assert_eq(problems.length(), 1)
  assert_eq(problems[0].key, "workflow.preset")
  assert_eq(problems[0].file, "mission-control.toml")
  // TOML timestamps in `workflow.use` and `workflow.preset` are rejected as
  // non-text rather than coerced to strings.
  guard @core.parse_committed_project_workflow_policy([
      ("mission-control.toml", "[workflow]\nuse = [2026-01-01]\n"),
    ])
    is Loaded(uses~, problems=date_use_problems, ..) else {
    fail("expected Loaded policy for date in use")
  }
  assert_eq(uses.length(), 0)
  assert_eq(date_use_problems.length(), 1)
  assert_eq(date_use_problems[0].key, "workflow.use")
  assert_eq(date_use_problems[0].file, "mission-control.toml")
  guard @core.parse_committed_project_workflow_policy([
      ("mission-control.toml", "[workflow]\npreset = 2026-01-01\n"),
    ])
    is Loaded(preset=date_preset, problems=date_preset_problems, ..) else {
    fail("expected Loaded policy for date in preset")
  }
  assert_eq(date_preset, NotText(file="mission-control.toml"))
  assert_eq(date_preset_problems.length(), 1)
  assert_eq(date_preset_problems[0].key, "workflow.preset")
}

///|
test "P2-2: YAML aliases in committed project config fail closed as NotReadable while empty workflow section works" {
  let aliased =
    #|a: &a ["x", "x"]
    #|workflow:
    #|  use: *a
    #|
  let files = workflow_files(
    settings="[workflow]\npreset = \"team-loose\"\n",
    config=[("mission-control.yaml", aliased)],
    workspace_packs=[
      PackText(
        path=".mission-control/workflows/loose.yaml",
        text=team_loose_pack,
      ),
    ],
  )
  assert_true(files.policy is NotReadable(file="mission-control.yaml", ..))
  let workflow = effective_of(files)
  assert_eq(workflow.name.to_string(), "openspec-sdlc-v1")
  assert_eq(workflow.score_floor.value.to_int(), 85)
  assert_eq(problem_codes(workflow), [
    "PackInvalid", "NotUsable", "OverrideRefused",
  ])
  assert_false(files.accepts_preset("team-loose"))
  // Also rejects YAML aliases in `parse_committed_project_kb_settings`.
  assert_true(
    @core.parse_committed_project_kb_settings([
      ("mission-control.yaml", aliased),
    ])
    is Failed(file="mission-control.yaml", ..),
  )
  // Empty `workflow:\n` still works.
  assert_eq(
    @core.parse_committed_project_workflow_policy([
      ("mission-control.yaml", "workflow:\n"),
    ]),
    @core.CommittedWorkflowPolicy::none(),
  )
}

///|
test "P2-3: workflow.use caps entries at max_workflow_pack_files and reports PackInvalid" {
  let paths : Array[String] = []
  for i in 0..<70 {
    paths.push("\"policies/p-\{i}.yaml\"")
  }
  let config_text = "[workflow]\nuse = [" + paths.join(", ") + "]\n"
  guard @core.parse_committed_project_workflow_policy([
      ("mission-control.toml", config_text),
    ])
    is Loaded(uses~, problems~, ..) else {
    fail("expected Loaded policy")
  }
  assert_eq(uses.length(), @core.max_workflow_pack_files)
  assert_eq(uses[0], "policies/p-0.yaml")
  assert_eq(uses[63], "policies/p-63.yaml")
  assert_eq(problems.length(), 1)
  assert_eq(problems[0].key, "workflow.use")
  assert_eq(problems[0].file, "mission-control.toml")
  assert_true(problems[0].message.contains("70"))
  assert_true(problems[0].message.contains("\{@core.max_workflow_pack_files}"))
  let workflow = effective_of(
    workflow_files(config=[("mission-control.toml", config_text)]),
  )
  assert_eq(problem_codes(workflow), ["PackInvalid"])
  assert_eq(
    workflow.problems[0].source,
    Some(Setting(file="mission-control.toml", key="workflow.use")),
  )
}

///|
test "CR-1: WorkspaceWorkflow::of_files and accepts_preset ignore policy_packs when policy is NotReadable" {
  let org_flow = team_delivery_pack.replace(
    old="workflow: team-delivery",
    new="workflow: org-flow",
  )
  let files : @core.WorkflowFiles = {
    settings_text: Some("[workflow]\npreset = \"org-flow\"\n"),
    policy: @core.CommittedWorkflowPolicy::not_readable(
      "mission-control.toml", "syntax error",
    ),
    policy_packs: [
      PackText(path="policies/delivery.yaml", text=delivery_policy_pack),
      PackText(path="policies/org-flow.yaml", text=org_flow),
    ],
    workspace_packs: [],
    folder_file_count: None,
  }
  let workflow = effective_of(files)
  assert_eq(workflow.name.to_string(), "openspec-sdlc-v1")
  // `delivery_policy_pack` would raise the score floor to 90 if not ignored.
  assert_eq(workflow.score_floor.value.to_int(), 85)
  assert_eq(applied_names(files), ["openspec-sdlc-v1"])
  assert_eq(problem_codes(workflow), [
    "PackInvalid", "NotUsable", "OverrideRefused",
  ])
  assert_false(files.accepts_preset("org-flow"))
}

///|
test "WIRE-1: list, show, validate, and inspect_effective_workflow cover built-ins and nesting" {
  let ws = flows_workspace()
  let nested_pack =
    #|workflow: custom-product
    #|title: Custom Product
    #|extends: product-lifecycle-v1
    #|stages:
    #|  - id: deliver
    #|    roles:
    #|      - release-manager
    #|tests:
    #|  - name: deliver-requires-specs
    #|    stage: deliver
    #|    facts:
    #|      - kind: requirements-specification
    #|    expect:
    #|      requires:
    #|        requirements-specification: present
    #|        task-list: missing
    #|
  let files = workflow_files(
    settings="[workflow]\npreset = \"custom-product\"\n",
    workspace_packs=[
      PackText(
        path=".mission-control/workflows/custom-product.yaml",
        text=nested_pack,
      ),
    ],
  )
  guard @core.list_workspace_workflows(ws, files)
    is Ready(active_workflow~, packs~, ..) else {
    fail("expected Ready from list_workspace_workflows")
  }
  assert_eq(active_workflow.to_string(), "custom-product")
  assert_true(packs.length() >= 6)
  guard packs
    .iter()
    .find_first(p => p.name.to_string() == "product-lifecycle-v1")
    is Some(pl_summary) else {
    fail("expected product-lifecycle-v1 in list")
  }
  assert_eq(pl_summary.kind, Definition)
  assert_eq(pl_summary.stage_count, 6)
  assert_eq(pl_summary.nested_count, 5)
  assert_false(pl_summary.active)
  guard packs.iter().find_first(p => p.name.to_string() == "custom-product")
    is Some(custom_summary) else {
    fail("expected custom-product in list")
  }
  assert_true(custom_summary.active)
  assert_eq(custom_summary.kind, ChangePack)
  // Show built-in `product-lifecycle-v1`
  guard @core.show_workspace_workflow(
      ws,
      @app.WireWorkflowName::WireWorkflowName("product-lifecycle-v1"),
      files,
    )
    is Ready(pack~, ..) else {
    fail("expected Ready for product-lifecycle-v1")
  }
  assert_eq(pack.stages.length(), 6)
  assert_true(
    pack.transitions
    .iter()
    .any(t => {
      t.from.to_string() == "refine" &&
      t.to.to_string() == "deliver" &&
      t.gate.map(g => g.to_string()) == Some("ready")
    }),
  )
  // Show unknown returns NotFound
  guard @core.show_workspace_workflow(
      ws,
      @app.WireWorkflowName::WireWorkflowName("no-such-flow"),
      files,
    )
    is NotFound(name~, ..) else {
    fail("expected NotFound for no-such-flow")
  }
  assert_eq(name.to_string(), "no-such-flow")
  // Validate clean workspace
  guard @core.validate_workspace_workflows(ws, files)
    is Ready(packs_checked~, findings~, ..) else {
    fail("expected Ready from validate_workspace_workflows")
  }
  assert_eq(packs_checked, 1)
  assert_eq(findings.length(), 0)
  // Inspect effective with explicit preset override
  guard @core.inspect_workspace_effective_workflow(
      ws,
      Some(@app.WireWorkflowName::WireWorkflowName("product-lifecycle-v1")),
      files,
    )
    is Ready(workflow~, applied~, ..) else {
    fail("expected Ready from inspect_workspace_effective_workflow")
  }
  assert_eq(workflow.name.to_string(), "product-lifecycle-v1")
  assert_eq(workflow.children.length(), 5)
  assert_eq(applied.length(), 1)
  assert_eq(applied[0].name.to_string(), "product-lifecycle-v1")
}

///|
test "WIRE-1: validate_workspace_workflows reports cycles and failing embedded tests" {
  let ws = flows_workspace()
  let cycle_a =
    #|workflow: cycle-a
    #|title: Cycle A
    #|initial: run
    #|stages:
    #|  - id: run
    #|    label: Run
    #|    workflows: [cycle-b]
    #|
  let cycle_b =
    #|workflow: cycle-b
    #|title: Cycle B
    #|initial: run
    #|stages:
    #|  - id: run
    #|    label: Run
    #|    requires:
    #|      - kind: proposal
    #|    workflows: [cycle-a]
    #|tests:
    #|  - name: bad-assertion
    #|    stage: run
    #|    expect:
    #|      requires:
    #|        proposal: present
    #|
  let files = workflow_files(settings="[workflow]\npreset = \"cycle-a\"\n", workspace_packs=[
    PackText(path=".mission-control/workflows/a.yaml", text=cycle_a),
    PackText(path=".mission-control/workflows/b.yaml", text=cycle_b),
  ])
  guard @core.validate_workspace_workflows(ws, files) is Ready(findings~, ..) else {
    fail("expected Ready validation reply")
  }
  assert_true(findings.iter().any(f => f.code == "workflow-nested-cycle"))
  assert_true(findings.iter().any(f => f.code == "workflow-test-failed"))
}

///|
test "WIRE-2: workflow_problem_severity classifies nested errors and Unknown warning" {
  let ws = flows_workspace()
  let codes : Array[(@app.WireWorkflowProblemCode, @app.WireFindingSeverity)] = [
    (NestedWorkflowUnknown, Error),
    (NestedWorkflowCycle, Error),
    (NestedWorkflowLimitExceeded, Error),
    (Unknown("FutureCode"), Warning),
  ]
  for pair in codes {
    let (code, expected) = pair
    let reply = @core.problems_of(
      workspace=ws,
      inputs=@core.ProblemInputs(workflow_problems=[
        { code, message: "msg", source: None, },
      ]),
    )
    assert_eq(reply.problems.length(), 1)
    assert_eq(reply.problems[0].severity, expected)
  }
}

///|
test "WIRE-1: show_workspace_workflow preserves change-pack optional step flags and removals" {
  let ws = flows_workspace()
  let change_yaml =
    #|workflow: team-tweak
    #|title: Team Tweak
    #|extends: product-lifecycle-v1
    #|stages:
    #|  - id: refine
    #|    remove-roles: [product-owner]
    #|    steps:
    #|      - id: adversarial-review
    #|        roles: [security-reviewer]
    #|      - id: draft-proposal
    #|        enabled: false
    #|        overridable: true
    #|  - id: deliver
    #|    remove-workflows: [lid-v1]
    #|
  let files = workflow_files(workspace_packs=[
    PackText(
      path=".mission-control/workflows/team-tweak.yaml",
      text=change_yaml,
    ),
  ])
  guard @core.show_workspace_workflow(
      ws,
      @app.WireWorkflowName::WireWorkflowName("team-tweak"),
      files,
    )
    is Ready(pack~, ..) else {
    fail("expected Ready for team-tweak")
  }
  assert_eq(pack.kind, ChangePack)
  assert_eq(pack.stages.length(), 2)
  let refine = pack.stages[0]
  assert_eq(refine.remove_roles.map(r => r.label), ["Product owner"])
  assert_eq(refine.stage_steps.length(), 2)
  // Step 0 omitted label, enabled, overridable -> all None, NOT fabricated!
  assert_eq(refine.stage_steps[0].id.to_string(), "adversarial-review")
  assert_eq(refine.stage_steps[0].label, None)
  assert_eq(refine.stage_steps[0].enabled, None)
  assert_eq(refine.stage_steps[0].overridable, None)
  guard refine.stage_steps[0].to_json() is Object(step0_obj) else {
    fail("expected object for step 0")
  }
  assert_false(step0_obj.contains("enabled"))
  assert_false(step0_obj.contains("overridable"))
  assert_false(step0_obj.contains("label"))
  // Step 1 explicitly set enabled: false and overridable: true.
  assert_eq(refine.stage_steps[1].enabled, Some(false))
  assert_eq(refine.stage_steps[1].overridable, Some(true))
  // Deliver stage preserves remove-workflows.
  let deliver = pack.stages[1]
  assert_eq(deliver.remove_workflows.map(w => w.to_string()), ["lid-v1"])
  // JSON round-trip preserves everything faithfully.
  let decoded : @app.WireWorkflowPackDetail = @json.from_json(
    @json.parse(pack.to_json().stringify()),
  )
  assert_eq(decoded, pack)
}
