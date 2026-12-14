///|
/// One of the two lists of a contract.
#derive(Eq, Debug)
pub(all) enum ContractList {
  /// The kinds that the work of the stage needs.
  Requires
  /// The kinds that the stage makes before a work item leaves it.
  Produces
}

///|
/// The key of the list in a pack: `requires` or `produces`.
pub fn ContractList::key(self : ContractList) -> String {
  match self {
    Requires => "requires"
    Produces => "produces"
  }
}

///|
/// The status of one kind of a contract for one work item.
#derive(Eq, Debug)
pub(all) enum ContractStatus {
  /// A fact that counts for the entry is valid.
  Present
  /// Facts count for the entry, and none is valid.
  Stale
  /// No fact counts for the entry, and a source can state the kind.
  Missing
  /// No fact counts for the entry, and no source can state the kind.
  NotTracked
}

///|
/// The text of the status in a pack test: `present`, `stale`, `missing` or
/// `not-tracked`.
pub fn ContractStatus::key(self : ContractStatus) -> String {
  match self {
    Present => "present"
    Stale => "stale"
    Missing => "missing"
    NotTracked => "not-tracked"
  }
}

///|
/// The status that a text of a pack test names.
pub fn ContractStatus::parse(text : String) -> ContractStatus? {
  match text {
    "present" => Some(Present)
    "stale" => Some(Stale)
    "missing" => Some(Missing)
    "not-tracked" => Some(NotTracked)
    _ => None
  }
}

///|
/// The rule of the pack format that a pack breaks.
#derive(Eq, Debug)
pub(all) suberror PackProblem {
  /// The text is not valid YAML. The text states the cause.
  InvalidYaml(String)
  /// The text has no YAML document.
  Empty
  /// The value of `key` is not `expected`, such as `a mapping`.
  WrongShape(key~ : String, expected~ : String)
  /// The format does not have this key at this place.
  UnknownKey(String)
  /// One mapping has this key two times.
  DuplicateKey(String)
  /// A necessary key is absent.
  MissingKey(String)
  /// The value of the key is blank.
  BlankText(String)
  /// The text is not the name of a workflow.
  InvalidName(String)
  /// The text is not the identifier of a stage.
  InvalidStage(String)
  /// The text is not the identifier of a stage step.
  InvalidStep(String)
  /// The text is not the identifier of a transition exit gate.
  InvalidGate(String)
  /// Two stages of the pack have this identifier.
  DuplicateStage(String)
  /// Two steps of the stage have this identifier.
  DuplicateStep(stage~ : String, step~ : String)
  /// The text is not an artifact kind.
  InvalidKind(String)
  /// The text is not a role.
  InvalidRole(String)
  /// One role list of the stage names this role two times.
  DuplicateRole(stage~ : String, role~ : String)
  /// One role list of the step names this role two times.
  DuplicateStepRole(stage~ : String, step~ : String, role~ : String)
  /// One nested workflow list of the stage names this workflow two times.
  DuplicateNestedWorkflow(stage~ : String, workflow~ : String)
  /// A stage of a definition nests its own workflow.
  SelfNestedWorkflow(stage~ : String, workflow~ : String)
  /// The key `by` of the entry of `kind` in `stage` is not a valid OKF actor.
  InvalidProducerOf(stage~ : String, kind~ : String, text~ : String)
  /// An entry of the list of `stage` has no key `kind`.
  EntryWithoutKind(stage~ : String, list~ : ContractList)
  /// One list of `stage` has `kind` two times.
  DuplicateEntry(stage~ : String, list~ : ContractList, kind~ : String)
  /// The value of the score floor is not a whole number from 0 through 100.
  InvalidFloor(String)
  /// The key `score-floor` of a definition has no `value`.
  FloorWithoutValue
  /// A definition has no stage.
  NoStages
  /// `initial` or an end of a transition names no stage of the pack.
  UnknownStage(String)
  /// A transition has this stage as its two ends.
  SelfTransition(String)
  /// The list has this transition two times.
  DuplicateTransition(from~ : String, to~ : String)
  /// The stage cannot be reached from the initial stage.
  UnreachableStage(String)
  /// The initial stage of a definition is off.
  InitialStageOff(String)
  /// A change pack cannot have this key.
  NotInChangePack(String)
  /// An entry of a definition has `waive`.
  WaiveInDefinition(stage~ : String, kind~ : String)
  /// A test names a stage that the pack does not have.
  TestUnknownStage(test_name~ : String, stage~ : String)
  /// The key `by` of a fact of a test is not a valid OKF actor.
  TestInvalidProducer(test_name~ : String, text~ : String)
  /// The text is not a status of a pack test.
  InvalidStatus(String)
  InvalidTrigger(field~ : String, value~ : String, expected~ : String)
  DuplicateTrigger(String)
}

///|
/// A sentence for the problem.
pub fn PackProblem::message(self : PackProblem) -> String {
  match self {
    InvalidYaml(info) => "the text is not valid YAML: \{info}"
    Empty => "the text has no workflow pack"
    WrongShape(key~, expected~) => "`\{key}` must be \{expected}"
    UnknownKey(key) => "the format has no key `\{key}` here"
    DuplicateKey(key) => "the mapping has the key `\{key}` two times"
    MissingKey(key) => "the key `\{key}` is necessary"
    BlankText(key) => "`\{key}` must not be blank"
    InvalidName(text) =>
      "`\{text}` is not a workflow name: use 1 through 64 characters of a-z, digits and hyphens, with a letter first"
    InvalidStage(text) =>
      "`\{text}` is not a stage identifier: use 1 through 64 characters of a-z, digits and hyphens, with a letter first"
    InvalidStep(text) =>
      "`\{text}` is not a step identifier: use 1 through 64 characters of a-z, digits and hyphens, with a letter first"
    InvalidGate(text) =>
      "`\{text}` is not a gate identifier: use 1 through 64 characters of a-z, digits and hyphens, with a letter first"
    DuplicateStage(id) => "two stages have the identifier `\{id}`"
    DuplicateStep(stage~, step~) =>
      "the stage `\{stage}` has the step `\{step}` two times"
    InvalidKind(text) =>
      "`\{text}` is not an artifact kind: use a local name of lower-case letters, digits and hyphens, or an absolute IRI"
    InvalidRole(text) =>
      "`\{text}` is not a role: use a local name of lower-case letters, digits and hyphens, or an absolute IRI"
    DuplicateRole(stage~, role~) =>
      "the stage `\{stage}` has the role `\{role}` two times"
    DuplicateStepRole(stage~, step~, role~) =>
      if stage.is_empty() {
        "the step `\{step}` has the role `\{role}` two times"
      } else {
        "the step `\{step}` of the stage `\{stage}` has the role `\{role}` two times"
      }
    DuplicateNestedWorkflow(stage~, workflow~) =>
      "the stage `\{stage}` has the nested workflow `\{workflow}` two times"
    SelfNestedWorkflow(stage~, workflow~) =>
      "the stage `\{stage}` cannot nest its own workflow `\{workflow}`"
    InvalidProducerOf(stage~, kind~, text~) =>
      "the producer `\{text}` of `\{kind}` in the stage `\{stage}` is not a valid actor: use `<scheme>:<id>` or `<producer>/<version>`"
    EntryWithoutKind(stage~, list~) =>
      "an entry of `\{list.key()}` of the stage `\{stage}` has no `kind`"
    DuplicateEntry(stage~, list~, kind~) =>
      "`\{list.key()}` of the stage `\{stage}` has the kind `\{kind}` two times"
    InvalidFloor(text) =>
      "`\{text}` is not a score floor: use a whole number from 0 through 100"
    FloorWithoutValue => "`score-floor` of a definition needs `value`"
    NoStages => "a definition needs at least one stage"
    UnknownStage(id) => "the pack has no stage `\{id}`"
    SelfTransition(id) =>
      "a transition from `\{id}` to `\{id}` has two equal ends"
    DuplicateTransition(from~, to~) =>
      "the pack has the transition from `\{from}` to `\{to}` two times"
    UnreachableStage(id) =>
      "the stage `\{id}` cannot be reached from the initial stage"
    InitialStageOff(id) => "the initial stage `\{id}` cannot be off"
    NotInChangePack(key) =>
      "a change pack, which has `extends`, cannot have the key `\{key}`"
    WaiveInDefinition(stage~, kind~) =>
      "the entry `\{kind}` of the stage `\{stage}` has `waive`, which only a change pack can have"
    TestUnknownStage(test_name~, stage~) =>
      "the test `\{test_name}` names the stage `\{stage}`, which the pack does not have"
    TestInvalidProducer(test_name~, text~) =>
      "the producer `\{text}` of a fact of the test `\{test_name}` is not a valid actor"
    InvalidStatus(text) =>
      "`\{text}` is not a status: use present, stale, missing or not-tracked"
    InvalidTrigger(field~, value~, expected~) =>
      "trigger field `\{field}` needs \{expected}, got `\{value}`"
    DuplicateTrigger(id) => "duplicate trigger id `\{id}`"
  }
}

///|
/// A problem of a workflow pack text, with the line (1-based) where it is.
#derive(Eq, Debug)
pub(all) suberror WorkflowPackError {
  WorkflowPackError(line~ : Int32, problem~ : PackProblem)
}

///|
/// A sentence with the line and the problem.
pub fn WorkflowPackError::message(self : WorkflowPackError) -> String {
  let WorkflowPackError(line~, problem~) = self
  "line \{line}: \{problem.message()}"
}

///|
/// One entry of a contract of a definition.
#derive(Eq, Debug)
pub struct DefinedEntry {
  /// The kind of the artifact.
  kind : ArtifactKind
  /// Who makes the artifact, when the contract names a producer.
  producer : Producer?
  /// True when the workspace layer can waive the entry or change its producer.
  overridable : Bool
}

///|
/// Makes an entry of a contract of a definition.
pub fn DefinedEntry::DefinedEntry(
  kind : ArtifactKind,
  producer? : Producer,
  overridable~ : Bool = false,
) -> DefinedEntry {
  { kind, producer, overridable, }
}

///|
fn duplicate_role(roles : ArrayView[Role]) -> Role? {
  for i, role in roles {
    for j in 0..<i {
      if roles[j] == role {
        return Some(role)
      }
    }
  }
  None
}

///|
fn duplicate_workflow(workflows : ArrayView[WorkflowName]) -> WorkflowName? {
  for i, wf in workflows {
    for j in 0..<i {
      if workflows[j] == wf {
        return Some(wf)
      }
    }
  }
  None
}

///|
/// One ordered execution step inside a defined stage.
#derive(Eq, Debug)
pub struct DefinedStep {
  id : StepId
  /// The label of the step. It is the identifier when the pack gives none.
  label : String
  description : String?
  /// False when the step is off.
  enabled : Bool
  /// True when the workspace layer can turn the step off or remove its roles.
  overridable : Bool
  roles : ReadOnlyArray[Role]
  /// Optional raw `model:` policy YAML mapping text for downstream evaluation.
  model_policy_yaml : String?
}

///|
/// Makes a defined step of a stage. Raises `BlankText` for a blank label or
/// description, or `DuplicateStepRole` when the role list names one role two
/// times.
pub fn DefinedStep::DefinedStep(
  id : StepId,
  label? : String,
  description? : String,
  enabled~ : Bool = true,
  overridable~ : Bool = false,
  roles~ : ArrayView[Role] = [],
  model_policy_yaml? : String,
  stage? : StageId,
) -> DefinedStep raise PackProblem {
  if label is Some(text) && text.trim(chars=" \t").length() == 0 {
    raise BlankText("label")
  }
  if description is Some(text) && text.trim(chars=" \t").length() == 0 {
    raise BlankText("description")
  }
  if duplicate_role(roles) is Some(role) {
    raise DuplicateStepRole(
      stage=stage.map(s => s.to_string()).unwrap_or(""),
      step=id.to_string(),
      role=role.pack_text(),
    )
  }
  {
    id,
    label: label.unwrap_or(id.to_string()),
    description,
    enabled,
    overridable,
    roles: ReadOnlyArray::from_array(roles.to_owned()),
    model_policy_yaml,
  }
}

///|
/// One stage of a definition, with its contract, steps, roles, and nested
/// sub-workflows.
#derive(Eq, Debug)
pub struct DefinedStage {
  id : StageId
  /// The label of the stage. It is the identifier when the pack gives none.
  label : String
  /// False when the stage is off.
  enabled : Bool
  /// True when the workspace layer can turn the stage off or remove its roles
  /// or nested workflows.
  overridable : Bool
  requires : ReadOnlyArray[DefinedEntry]
  produces : ReadOnlyArray[DefinedEntry]
  /// Ordered execution steps inside this stage (`steps:` in YAML).
  stage_steps : ReadOnlyArray[DefinedStep]
  /// Participant roles assigned to this stage (`roles:` in YAML).
  roles : ReadOnlyArray[Role]
  /// Ordered child workflow names nested inside this stage (`workflows:` in YAML).
  nested_workflows : ReadOnlyArray[WorkflowName]
  /// Optional raw `model:` policy YAML mapping text for downstream evaluation.
  model_policy_yaml : String?
}

///|
fn duplicate_kind(kinds : ArrayView[ArtifactKind]) -> ArtifactKind? {
  for i, kind in kinds {
    for j in 0..<i {
      if kinds[j] == kind {
        return Some(kind)
      }
    }
  }
  None
}

///|
/// Makes a stage of a definition. Raises `DuplicateEntry`, `DuplicateStep`,
/// `DuplicateRole`, or `DuplicateNestedWorkflow` on duplicates.
pub fn DefinedStage::DefinedStage(
  id : StageId,
  label? : String,
  enabled~ : Bool = true,
  overridable~ : Bool = false,
  requires~ : ArrayView[DefinedEntry] = [],
  produces~ : ArrayView[DefinedEntry] = [],
  stage_steps~ : ArrayView[DefinedStep] = [],
  roles~ : ArrayView[Role] = [],
  nested_workflows~ : ArrayView[WorkflowName] = [],
  model_policy_yaml? : String,
) -> DefinedStage raise PackProblem {
  if label is Some(text) && text.trim(chars=" \t").length() == 0 {
    raise BlankText("label")
  }
  let lists : Array[(ContractList, ArrayView[DefinedEntry])] = [
    (Requires, requires),
    (Produces, produces),
  ]
  for pair in lists {
    let kinds = pair.1.iter().map(e => e.kind).collect()
    if duplicate_kind(kinds) is Some(kind) {
      raise DuplicateEntry(
        stage=id.to_string(),
        list=pair.0,
        kind=kind.pack_text(),
      )
    }
  }
  for i, step in stage_steps {
    for j in 0..<i {
      if stage_steps[j].id == step.id {
        raise DuplicateStep(stage=id.to_string(), step=step.id.to_string())
      }
    }
  }
  if duplicate_role(roles) is Some(role) {
    raise DuplicateRole(stage=id.to_string(), role=role.pack_text())
  }
  if duplicate_workflow(nested_workflows) is Some(wf) {
    raise DuplicateNestedWorkflow(stage=id.to_string(), workflow=wf.to_string())
  }
  {
    id,
    label: label.unwrap_or(id.to_string()),
    enabled,
    overridable,
    requires: ReadOnlyArray::from_array(requires.to_owned()),
    produces: ReadOnlyArray::from_array(produces.to_owned()),
    stage_steps: ReadOnlyArray::from_array(stage_steps.to_owned()),
    roles: ReadOnlyArray::from_array(roles.to_owned()),
    nested_workflows: ReadOnlyArray::from_array(nested_workflows.to_owned()),
    model_policy_yaml,
  }
}

///|
/// A transition from one stage to a different stage, with an optional exit gate.
#derive(Eq, Hash, Debug)
pub struct StageTransition {
  from : StageId
  to : StageId
  /// Optional exit gate that a work item must pass on this transition.
  gate : GateId?
}

///|
/// Makes a transition. Raises `SelfTransition` when the two ends are equal.
pub fn StageTransition::StageTransition(
  from~ : StageId,
  to~ : StageId,
  gate? : GateId,
) -> StageTransition raise PackProblem {
  guard from != to else { raise SelfTransition(from.to_string()) }
  { from, to, gate, }
}

///|
/// The score floor of a definition.
#derive(Eq, Debug)
pub struct FloorSetting {
  value : ScoreFloor
  /// True when the workspace layer can lower the score floor.
  overridable : Bool
}

///|
/// Makes the score floor of a definition.
pub fn FloorSetting::FloorSetting(
  value : ScoreFloor,
  overridable~ : Bool = false,
) -> FloorSetting {
  { value, overridable, }
}

///|
/// One fact of a test of a pack.
#derive(Eq, Debug)
pub struct TestFact {
  kind : ArtifactKind
  producer : Producer?
  /// True when the fact is not valid at the time of the test.
  stale : Bool
}

///|
/// Makes a fact of a test of a pack.
pub fn TestFact::TestFact(
  kind : ArtifactKind,
  producer? : Producer,
  stale~ : Bool = false,
) -> TestFact {
  { kind, producer, stale, }
}

///|
/// One test of a pack: the facts of one work item in one stage, and the
/// expected status of kinds of the contract of that stage.
#derive(Eq, Debug)
pub struct PackTest {
  /// The name of the test, for reports. It is not blank.
  name : String
  stage : StageId
  facts : ReadOnlyArray[TestFact]
  /// The kinds that no source of the test can state.
  not_tracked : ReadOnlyArray[ArtifactKind]
  expect_requires : ReadOnlyArray[(ArtifactKind, ContractStatus)]
  expect_produces : ReadOnlyArray[(ArtifactKind, ContractStatus)]
}

///|
/// Makes a test of a pack. Raises `BlankText` when the name is blank.
pub fn PackTest::PackTest(
  name~ : String,
  stage~ : StageId,
  facts~ : ArrayView[TestFact] = [],
  not_tracked~ : ArrayView[ArtifactKind] = [],
  expect_requires~ : ArrayView[(ArtifactKind, ContractStatus)] = [],
  expect_produces~ : ArrayView[(ArtifactKind, ContractStatus)] = [],
) -> PackTest raise PackProblem {
  guard name.trim(chars=" \t").length() > 0 else { raise BlankText("name") }
  {
    name,
    stage,
    facts: ReadOnlyArray::from_array(facts.to_owned()),
    not_tracked: ReadOnlyArray::from_array(not_tracked.to_owned()),
    expect_requires: ReadOnlyArray::from_array(expect_requires.to_owned()),
    expect_produces: ReadOnlyArray::from_array(expect_produces.to_owned()),
  }
}

///|
/// A workflow: its stages with their contracts, its transitions and its score
/// floor. A pack without the key `extends` is a definition.
#derive(Eq, Debug)
pub struct Definition {
  triggers : ReadOnlyArray[TriggerDeclaration]
  name : WorkflowName
  /// The title of the workflow. It is the name when the pack gives none.
  title : String
  description : String?
  score_floor : FloorSetting
  initial : StageId
  stages : ReadOnlyArray[DefinedStage]
  transitions : ReadOnlyArray[StageTransition]
  tests : ReadOnlyArray[PackTest]
  /// Optional raw `model:` policy YAML mapping text for downstream evaluation.
  model_policy_yaml : String?
}

///|
/// Makes a definition. Raises a `PackProblem` when the definition has no
/// stage, two stages have one identifier, `initial` or an end of a transition
/// names no stage, the list has one transition two times, a stage cannot be
/// reached from the initial stage, the initial stage is off, a stage directly
/// nests its own workflow, or a test names a stage that the definition does
/// not have.
pub fn Definition::Definition(
  name : WorkflowName,
  title? : String,
  description? : String,
  score_floor~ : FloorSetting = FloorSetting(ScoreFloor::default()),
  initial~ : StageId,
  stages~ : ArrayView[DefinedStage],
  transitions~ : ArrayView[StageTransition] = [],
  tests~ : ArrayView[PackTest] = [],
  triggers~ : ArrayView[TriggerDeclaration] = [],
  model_policy_yaml? : String,
) -> Definition raise PackProblem {
  check_trigger_ids(triggers.iter().map(t => t.rule.id))
  if title is Some(text) && text.trim(chars=" \t").length() == 0 {
    raise BlankText("title")
  }
  if description is Some(text) && text.trim(chars=" \t").length() == 0 {
    raise BlankText("description")
  }
  guard stages.length() > 0 else { raise NoStages }
  for i, stage in stages {
    for j in 0..<i {
      if stages[j].id == stage.id {
        raise DuplicateStage(stage.id.to_string())
      }
    }
    if stage.nested_workflows.contains(name) {
      raise SelfNestedWorkflow(
        stage=stage.id.to_string(),
        workflow=name.to_string(),
      )
    }
  }
  let has = (id : StageId) => stages.iter().any(s => s.id == id)
  guard has(initial) else { raise UnknownStage(initial.to_string()) }
  for i, t in transitions {
    guard has(t.from) else { raise UnknownStage(t.from.to_string()) }
    guard has(t.to) else { raise UnknownStage(t.to.to_string()) }
    for j in 0..<i {
      if transitions[j].from == t.from && transitions[j].to == t.to {
        raise DuplicateTransition(from=t.from.to_string(), to=t.to.to_string())
      }
    }
  }
  // Each stage is reached from the initial stage, also through a stage that
  // is off.
  let reached : Array[StageId] = [initial]
  let mut next = 0
  while next < reached.length() {
    let at = reached[next]
    next += 1
    for t in transitions {
      if t.from == at && !reached.contains(t.to) {
        reached.push(t.to)
      }
    }
  }
  for stage in stages {
    guard reached.contains(stage.id) else {
      raise UnreachableStage(stage.id.to_string())
    }
    if stage.id == initial && !stage.enabled {
      raise InitialStageOff(stage.id.to_string())
    }
  }
  for test_case in tests {
    guard has(test_case.stage) else {
      raise TestUnknownStage(
        test_name=test_case.name,
        stage=test_case.stage.to_string(),
      )
    }
  }
  {
    name,
    title: title.unwrap_or(name.to_string()),
    description,
    score_floor,
    initial,
    stages: ReadOnlyArray::from_array(stages.to_owned()),
    transitions: ReadOnlyArray::from_array(transitions.to_owned()),
    tests: ReadOnlyArray::from_array(tests.to_owned()),
    triggers: ReadOnlyArray::from_array(triggers.to_owned()),
    model_policy_yaml,
  }
}

///|
/// The stage of the definition with this identifier.
pub fn Definition::stage(self : Definition, id : StageId) -> DefinedStage? {
  self.stages.iter().find_first(s => s.id == id)
}

///|
/// A change of one entry of a contract, from a change pack.
#derive(Eq, Debug)
pub struct EntryChange {
  kind : ArtifactKind
  /// The producer that the pack gives to the entry.
  producer : Producer?
  /// The mark `overridable`, when the pack states it.
  overridable : Bool?
  /// True when the pack removes the entry from the contract.
  waive : Bool
}

///|
/// Makes a change of one entry of a contract.
pub fn EntryChange::EntryChange(
  kind : ArtifactKind,
  producer? : Producer,
  overridable? : Bool,
  waive~ : Bool = false,
) -> EntryChange {
  { kind, producer, overridable, waive, }
}

///|
/// A change to one stage step from a change pack (matches an existing step by
/// `id` or appends a new step).
#derive(Eq, Debug)
pub struct StageStepChange {
  id : StepId
  label : String?
  description : String?
  enabled : Bool?
  overridable : Bool?
  roles : ReadOnlyArray[Role]
  remove_roles : ReadOnlyArray[Role]
  model_policy_yaml : String?
}

///|
/// Makes a change to one stage step. Raises `BlankText` for a blank label or
/// description, or `DuplicateStepRole` when a role list names one role two
/// times.
pub fn StageStepChange::StageStepChange(
  id : StepId,
  label? : String,
  description? : String,
  enabled? : Bool,
  overridable? : Bool,
  roles~ : ArrayView[Role] = [],
  remove_roles~ : ArrayView[Role] = [],
  model_policy_yaml? : String,
  stage? : StageId,
) -> StageStepChange raise PackProblem {
  if label is Some(text) && text.trim(chars=" \t").length() == 0 {
    raise BlankText("label")
  }
  if description is Some(text) && text.trim(chars=" \t").length() == 0 {
    raise BlankText("description")
  }
  let stage_name = stage.map(s => s.to_string()).unwrap_or("")
  if duplicate_role(roles) is Some(role) {
    raise DuplicateStepRole(
      stage=stage_name,
      step=id.to_string(),
      role=role.pack_text(),
    )
  }
  if duplicate_role(remove_roles) is Some(role) {
    raise DuplicateStepRole(
      stage=stage_name,
      step=id.to_string(),
      role=role.pack_text(),
    )
  }
  {
    id,
    label,
    description,
    enabled,
    overridable,
    roles: ReadOnlyArray::from_array(roles.to_owned()),
    remove_roles: ReadOnlyArray::from_array(remove_roles.to_owned()),
    model_policy_yaml,
  }
}

///|
/// The changes of a change pack to one stage.
#derive(Eq, Debug)
pub struct StageChange {
  id : StageId
  /// The state of the stage, when the pack states it.
  enabled : Bool?
  /// The mark `overridable`, when the pack states it.
  overridable : Bool?
  requires : ReadOnlyArray[EntryChange]
  produces : ReadOnlyArray[EntryChange]
  /// Added or updated steps of the stage (`steps:` in YAML).
  stage_steps : ReadOnlyArray[StageStepChange]
  /// Roles to append to the stage (`roles:` in YAML).
  roles : ReadOnlyArray[Role]
  /// Roles to remove from the stage (`remove-roles:` in YAML).
  remove_roles : ReadOnlyArray[Role]
  /// Nested sub-workflows to append to the stage (`workflows:` in YAML).
  nested_workflows : ReadOnlyArray[WorkflowName]
  /// Nested sub-workflows to remove from the stage (`remove-workflows:` in YAML).
  remove_workflows : ReadOnlyArray[WorkflowName]
  /// Optional raw `model:` policy YAML mapping text for downstream evaluation.
  model_policy_yaml : String?
}

///|
/// Makes the changes to one stage. Raises `DuplicateEntry`, `DuplicateStep`,
/// `DuplicateRole`, or `DuplicateNestedWorkflow` on duplicates.
pub fn StageChange::StageChange(
  id : StageId,
  enabled? : Bool,
  overridable? : Bool,
  requires~ : ArrayView[EntryChange] = [],
  produces~ : ArrayView[EntryChange] = [],
  stage_steps~ : ArrayView[StageStepChange] = [],
  roles~ : ArrayView[Role] = [],
  remove_roles~ : ArrayView[Role] = [],
  nested_workflows~ : ArrayView[WorkflowName] = [],
  remove_workflows~ : ArrayView[WorkflowName] = [],
  model_policy_yaml? : String,
) -> StageChange raise PackProblem {
  let lists : Array[(ContractList, ArrayView[EntryChange])] = [
    (Requires, requires),
    (Produces, produces),
  ]
  for pair in lists {
    let kinds = pair.1.iter().map(e => e.kind).collect()
    if duplicate_kind(kinds) is Some(kind) {
      raise DuplicateEntry(
        stage=id.to_string(),
        list=pair.0,
        kind=kind.pack_text(),
      )
    }
  }
  for i, step in stage_steps {
    for j in 0..<i {
      if stage_steps[j].id == step.id {
        raise DuplicateStep(stage=id.to_string(), step=step.id.to_string())
      }
    }
  }
  if duplicate_role(roles) is Some(role) {
    raise DuplicateRole(stage=id.to_string(), role=role.pack_text())
  }
  if duplicate_role(remove_roles) is Some(role) {
    raise DuplicateRole(stage=id.to_string(), role=role.pack_text())
  }
  if duplicate_workflow(nested_workflows) is Some(wf) {
    raise DuplicateNestedWorkflow(stage=id.to_string(), workflow=wf.to_string())
  }
  if duplicate_workflow(remove_workflows) is Some(wf) {
    raise DuplicateNestedWorkflow(stage=id.to_string(), workflow=wf.to_string())
  }
  {
    id,
    enabled,
    overridable,
    requires: ReadOnlyArray::from_array(requires.to_owned()),
    produces: ReadOnlyArray::from_array(produces.to_owned()),
    stage_steps: ReadOnlyArray::from_array(stage_steps.to_owned()),
    roles: ReadOnlyArray::from_array(roles.to_owned()),
    remove_roles: ReadOnlyArray::from_array(remove_roles.to_owned()),
    nested_workflows: ReadOnlyArray::from_array(nested_workflows.to_owned()),
    remove_workflows: ReadOnlyArray::from_array(remove_workflows.to_owned()),
    model_policy_yaml,
  }
}

///|
/// The change of a change pack to the score floor.
#derive(Eq, Debug)
pub struct FloorChange {
  /// The value, when the pack states it.
  value : ScoreFloor?
  /// The mark `overridable`, when the pack states it.
  overridable : Bool?
}

///|
/// Makes a change of the score floor.
pub fn FloorChange::FloorChange(
  value? : ScoreFloor,
  overridable? : Bool,
) -> FloorChange {
  { value, overridable, }
}

///|
/// A pack with the key `extends`: the changes to the workflow that the key
/// names. It cannot add a stage or a transition.
#derive(Eq, Debug)
pub struct ChangePack {
  triggers : ReadOnlyArray[TriggerChange]
  name : WorkflowName
  /// The title of the workflow. It is the name when the pack gives none.
  title : String
  description : String?
  /// The workflow that the pack changes, from the key `extends`.
  base : WorkflowName
  score_floor : FloorChange?
  stages : ReadOnlyArray[StageChange]
  tests : ReadOnlyArray[PackTest]
  /// Optional raw `model:` policy YAML mapping text for downstream evaluation.
  model_policy_yaml : String?
}

///|
/// Makes a change pack. Raises `DuplicateStage` when the pack names one stage
/// two times.
pub fn ChangePack::ChangePack(
  name : WorkflowName,
  base~ : WorkflowName,
  title? : String,
  description? : String,
  score_floor? : FloorChange,
  stages~ : ArrayView[StageChange] = [],
  tests~ : ArrayView[PackTest] = [],
  triggers~ : ArrayView[TriggerChange] = [],
  model_policy_yaml? : String,
) -> ChangePack raise PackProblem {
  check_trigger_ids(triggers.iter().map(t => t.id()))
  if title is Some(text) && text.trim(chars=" \t").length() == 0 {
    raise BlankText("title")
  }
  if description is Some(text) && text.trim(chars=" \t").length() == 0 {
    raise BlankText("description")
  }
  for i, stage in stages {
    for j in 0..<i {
      if stages[j].id == stage.id {
        raise DuplicateStage(stage.id.to_string())
      }
    }
  }
  {
    name,
    title: title.unwrap_or(name.to_string()),
    description,
    base,
    score_floor,
    stages: ReadOnlyArray::from_array(stages.to_owned()),
    tests: ReadOnlyArray::from_array(tests.to_owned()),
    triggers: ReadOnlyArray::from_array(triggers.to_owned()),
    model_policy_yaml,
  }
}

///|
/// A workflow pack: a definition, or the changes to a workflow.
#derive(Eq, Debug)
pub(all) enum WorkflowPack {
  Defines(Definition)
  Changes(ChangePack)
}

///|
/// The name of the workflow of the pack.
pub fn WorkflowPack::name(self : WorkflowPack) -> WorkflowName {
  match self {
    Defines(d) => d.name
    Changes(c) => c.name
  }
}

///|
/// The title of the workflow of the pack.
pub fn WorkflowPack::title(self : WorkflowPack) -> String {
  match self {
    Defines(d) => d.title
    Changes(c) => c.title
  }
}

///|
/// The description of the pack.
pub fn WorkflowPack::description(self : WorkflowPack) -> String? {
  match self {
    Defines(d) => d.description
    Changes(c) => c.description
  }
}

///|
/// The tests of the pack.
pub fn WorkflowPack::tests(self : WorkflowPack) -> ReadOnlyArray[PackTest] {
  match self {
    Defines(d) => d.tests
    Changes(c) => c.tests
  }
}

///|
/// The optional raw `model:` policy YAML mapping text on the pack.
pub fn WorkflowPack::model_policy_yaml(self : WorkflowPack) -> String? {
  match self {
    Defines(d) => d.model_policy_yaml
    Changes(c) => c.model_policy_yaml
  }
}
