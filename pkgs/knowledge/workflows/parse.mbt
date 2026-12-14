// The parser of a workflow pack (PACK-1, PACK-2, PACK-4).

///|
fn problem_at(line : Int32, problem : PackProblem) -> WorkflowPackError {
  WorkflowPackError(line~, problem~)
}

///|
fn mapping(
  node : Node,
  key : String,
) -> Array[(String, Int32, Node)] raise WorkflowPackError {
  match node {
    Mapping(entries, _) => entries
    // An empty value reads as an empty mapping.
    Scalar("", true, None, _) => []
    _ => raise problem_at(node.line(), WrongShape(key~, expected="a mapping"))
  }
}

///|
fn sequence(node : Node, key : String) -> Array[Node] raise WorkflowPackError {
  match node {
    Seq(items, _) => items
    Scalar("", true, None, _) => []
    _ => raise problem_at(node.line(), WrongShape(key~, expected="a list"))
  }
}

///|
/// The text of a scalar, which can be blank.
fn raw_text(node : Node, key : String) -> String raise WorkflowPackError {
  match node {
    Scalar(t, _, _, _) => t
    _ => raise problem_at(node.line(), WrongShape(key~, expected="a text"))
  }
}

///|
fn text(node : Node, key : String) -> String raise WorkflowPackError {
  let t = raw_text(node, key)
  if t.trim(chars=" \t").length() == 0 {
    raise problem_at(node.line(), BlankText(key))
  }
  t
}

///|
fn boolean(node : Node, key : String) -> Bool raise WorkflowPackError {
  match node {
    Scalar("true", true, None, _) => true
    Scalar("false", true, None, _) => false
    _ =>
      raise problem_at(node.line(), WrongShape(key~, expected="true or false"))
  }
}

///|
/// Refuses each key that is not in `allowed`.
fn only_keys(
  entries : Array[(String, Int32, Node)],
  allowed : Array[String],
) -> Unit raise WorkflowPackError {
  for entry in entries {
    if !allowed.contains(entry.0) {
      raise problem_at(entry.1, UnknownKey(entry.0))
    }
  }
}

///|
fn get(entries : Array[(String, Int32, Node)], key : String) -> Node? {
  entries.iter().find_first(e => e.0 == key).map(e => e.2)
}

///|
fn require(
  entries : Array[(String, Int32, Node)],
  key : String,
  line : Int32,
) -> Node raise WorkflowPackError {
  match get(entries, key) {
    Some(node) => node
    None => raise problem_at(line, MissingKey(key))
  }
}

///|
fn optional_bool(
  entries : Array[(String, Int32, Node)],
  key : String,
) -> Bool? raise WorkflowPackError {
  match get(entries, key) {
    Some(node) => Some(boolean(node, key))
    None => None
  }
}

///|
fn optional_text(
  entries : Array[(String, Int32, Node)],
  key : String,
) -> String? raise WorkflowPackError {
  match get(entries, key) {
    Some(node) => Some(text(node, key))
    None => None
  }
}

///|
fn workflow_name(
  node : Node,
  key : String,
) -> WorkflowName raise WorkflowPackError {
  let t = raw_text(node, key)
  WorkflowName(t) catch {
    _ => raise problem_at(node.line(), InvalidName(t))
  }
}

///|
fn stage_id(node : Node, key : String) -> StageId raise WorkflowPackError {
  let t = raw_text(node, key)
  StageId(t) catch {
    _ => raise problem_at(node.line(), InvalidStage(t))
  }
}

///|
fn step_id(node : Node, key : String) -> StepId raise WorkflowPackError {
  let t = raw_text(node, key)
  StepId(t) catch {
    _ => raise problem_at(node.line(), InvalidStep(t))
  }
}

///|
fn gate_id(node : Node, key : String) -> GateId raise WorkflowPackError {
  let t = raw_text(node, key)
  GateId(t) catch {
    _ => raise problem_at(node.line(), InvalidGate(t))
  }
}

///|
fn artifact_kind(
  node : Node,
  key : String,
) -> ArtifactKind raise WorkflowPackError {
  let t = raw_text(node, key)
  ArtifactKind(t) catch {
    _ => raise problem_at(node.line(), InvalidKind(t))
  }
}

///|
fn role_value(node : Node, key : String) -> Role raise WorkflowPackError {
  let t = raw_text(node, key)
  Role(t) catch {
    _ => raise problem_at(node.line(), InvalidRole(t))
  }
}

///|
let model_policy_keys : Array[String] = [
  "default", "allow", "exclude", "different-family-from", "different-model-from",
  "rego",
]

///|
/// Validates an optional `model:` YAML mapping key set and preserves its
/// canonical YAML mapping text for downstream model-policy evaluation.
fn optional_model_policy(
  entries : Array[(String, Int32, Node)],
) -> String? raise WorkflowPackError {
  match get(entries, "model") {
    None => None
    Some(node) => {
      let model_entries = mapping(node, "model")
      only_keys(model_entries, model_policy_keys)
      Some(node_to_yaml(Mapping(model_entries, node.line())))
    }
  }
}

///|
fn optional_roles(
  entries : Array[(String, Int32, Node)],
  key : String,
) -> Array[Role] raise WorkflowPackError {
  match get(entries, key) {
    Some(node) => sequence(node, key).map(item => role_value(item, key))
    None => []
  }
}

///|
fn optional_workflows(
  entries : Array[(String, Int32, Node)],
  key : String,
) -> Array[WorkflowName] raise WorkflowPackError {
  match get(entries, key) {
    Some(node) => sequence(node, key).map(item => workflow_name(item, key))
    None => []
  }
}

///|
fn floor_value(node : Node) -> ScoreFloor raise WorkflowPackError {
  guard node is Scalar(t, true, None, line) else {
    raise problem_at(
      node.line(),
      WrongShape(key="value", expected="a whole number"),
    )
  }
  guard t.length() > 0 &&
    t.length() <= 3 &&
    t.iter().all(c => c >= '0' && c <= '9') else {
    raise problem_at(line, InvalidFloor(t))
  }
  let mut n = 0
  for c in t {
    n = n * 10 + (c.to_int() - '0'.to_int())
  }
  ScoreFloor(n) catch {
    _ => raise problem_at(line, InvalidFloor(t))
  }
}

///|
/// The raw values of one entry of a contract.
priv struct RawEntry {
  kind : ArtifactKind
  producer : Producer?
  overridable : Bool?
  waive : Bool?
  line : Int32
}

///|
fn raw_entry(
  node : Node,
  stage : StageId,
  list : ContractList,
) -> RawEntry raise WorkflowPackError {
  let entries = mapping(node, list.key())
  only_keys(entries, ["kind", "by", "overridable", "waive"])
  let kind = match get(entries, "kind") {
    Some(n) => artifact_kind(n, "kind")
    None =>
      raise problem_at(
        node.line(),
        EntryWithoutKind(stage=stage.to_string(), list~),
      )
  }
  let producer = match get(entries, "by") {
    Some(n) => {
      let t = raw_text(n, "by")
      Some(Producer(t)) catch {
        _ =>
          raise problem_at(
            n.line(),
            InvalidProducerOf(
              stage=stage.to_string(),
              kind=kind.pack_text(),
              text=t,
            ),
          )
      }
    }
    None => None
  }
  {
    kind,
    producer,
    overridable: optional_bool(entries, "overridable"),
    waive: optional_bool(entries, "waive"),
    line: node.line(),
  }
}

///|
fn raw_entries(
  entries : Array[(String, Int32, Node)],
  stage : StageId,
  list : ContractList,
) -> Array[RawEntry] raise WorkflowPackError {
  match get(entries, list.key()) {
    Some(node) =>
      sequence(node, list.key()).map(item => raw_entry(item, stage, list))
    None => []
  }
}

///|
fn defined_entries(
  raw : Array[RawEntry],
  stage : StageId,
) -> Array[DefinedEntry] raise WorkflowPackError {
  raw.map(e => {
    if e.waive is Some(_) {
      raise problem_at(
        e.line,
        WaiveInDefinition(stage=stage.to_string(), kind=e.kind.pack_text()),
      )
    }
    DefinedEntry(
      e.kind,
      producer?=e.producer,
      overridable=e.overridable.unwrap_or(false),
    )
  })
}

///|
fn entry_changes(raw : Array[RawEntry]) -> Array[EntryChange] {
  raw.map(e => {
    EntryChange(
      e.kind,
      producer?=e.producer,
      overridable?=e.overridable,
      waive=e.waive.unwrap_or(false),
    )
  })
}

///|
let defined_step_keys : Array[String] = [
  "id", "label", "description", "enabled", "overridable", "roles", "model",
]

///|
let step_change_keys : Array[String] = [
  "id", "label", "description", "enabled", "overridable", "roles", "remove-roles",
  "model",
]

///|
fn defined_step(
  node : Node,
  stage : StageId,
) -> DefinedStep raise WorkflowPackError {
  let entries = mapping(node, "steps")
  only_keys(entries, defined_step_keys)
  let id = step_id(require(entries, "id", node.line()), "id")
  let label = optional_text(entries, "label")
  let description = optional_text(entries, "description")
  let enabled = optional_bool(entries, "enabled").unwrap_or(true)
  let overridable = optional_bool(entries, "overridable").unwrap_or(false)
  let roles = optional_roles(entries, "roles")
  let model_policy_yaml = optional_model_policy(entries)
  DefinedStep(
    id,
    label?,
    description?,
    enabled~,
    overridable~,
    roles~,
    model_policy_yaml?,
    stage~,
  ) catch {
    problem => raise problem_at(node.line(), problem)
  }
}

///|
fn stage_step_change(
  node : Node,
  stage : StageId,
) -> StageStepChange raise WorkflowPackError {
  let entries = mapping(node, "steps")
  only_keys(entries, step_change_keys)
  let id = step_id(require(entries, "id", node.line()), "id")
  let label = optional_text(entries, "label")
  let description = optional_text(entries, "description")
  let enabled = optional_bool(entries, "enabled")
  let overridable = optional_bool(entries, "overridable")
  let roles = optional_roles(entries, "roles")
  let remove_roles = optional_roles(entries, "remove-roles")
  let model_policy_yaml = optional_model_policy(entries)
  StageStepChange(
    id,
    label?,
    description?,
    enabled?,
    overridable?,
    roles~,
    remove_roles~,
    model_policy_yaml?,
    stage~,
  ) catch {
    problem => raise problem_at(node.line(), problem)
  }
}

///|
let defined_stage_keys : Array[String] = [
  "id", "label", "enabled", "overridable", "requires", "produces", "steps", "roles",
  "workflows", "model",
]

///|
let stage_change_keys : Array[String] = [
  "id", "label", "enabled", "overridable", "requires", "produces", "steps", "roles",
  "remove-roles", "workflows", "remove-workflows", "model",
]

///|
fn defined_stage(node : Node) -> DefinedStage raise WorkflowPackError {
  let entries = mapping(node, "stages")
  only_keys(entries, defined_stage_keys)
  let id = stage_id(require(entries, "id", node.line()), "id")
  let requires = defined_entries(raw_entries(entries, id, Requires), id)
  let produces = defined_entries(raw_entries(entries, id, Produces), id)
  let label = optional_text(entries, "label")
  let enabled = optional_bool(entries, "enabled").unwrap_or(true)
  let overridable = optional_bool(entries, "overridable").unwrap_or(false)
  let stage_steps = match get(entries, "steps") {
    Some(n) => sequence(n, "steps").map(item => defined_step(item, id))
    None => []
  }
  let roles = optional_roles(entries, "roles")
  let nested_workflows = optional_workflows(entries, "workflows")
  let model_policy_yaml = optional_model_policy(entries)
  DefinedStage(
    id,
    label?,
    enabled~,
    overridable~,
    requires~,
    produces~,
    stage_steps~,
    roles~,
    nested_workflows~,
    model_policy_yaml?,
  ) catch {
    problem => raise problem_at(node.line(), problem)
  }
}

///|
fn stage_change(node : Node) -> StageChange raise WorkflowPackError {
  let entries = mapping(node, "stages")
  only_keys(entries, stage_change_keys)
  if entries.iter().find_first(e => e.0 == "label") is Some(entry) {
    raise problem_at(entry.1, NotInChangePack("label"))
  }
  let id = stage_id(require(entries, "id", node.line()), "id")
  let enabled = optional_bool(entries, "enabled")
  let overridable = optional_bool(entries, "overridable")
  let requires = entry_changes(raw_entries(entries, id, Requires))
  let produces = entry_changes(raw_entries(entries, id, Produces))
  let stage_steps = match get(entries, "steps") {
    Some(n) => sequence(n, "steps").map(item => stage_step_change(item, id))
    None => []
  }
  let roles = optional_roles(entries, "roles")
  let remove_roles = optional_roles(entries, "remove-roles")
  let nested_workflows = optional_workflows(entries, "workflows")
  let remove_workflows = optional_workflows(entries, "remove-workflows")
  let model_policy_yaml = optional_model_policy(entries)
  StageChange(
    id,
    enabled?,
    overridable?,
    requires~,
    produces~,
    stage_steps~,
    roles~,
    remove_roles~,
    nested_workflows~,
    remove_workflows~,
    model_policy_yaml?,
  ) catch {
    problem => raise problem_at(node.line(), problem)
  }
}

///|
fn stage_transition(node : Node) -> StageTransition raise WorkflowPackError {
  let entries = mapping(node, "transitions")
  only_keys(entries, ["from", "to", "gate"])
  let from = stage_id(require(entries, "from", node.line()), "from")
  let to = stage_id(require(entries, "to", node.line()), "to")
  let gate = match get(entries, "gate") {
    Some(n) => Some(gate_id(n, "gate"))
    None => None
  }
  StageTransition(from~, to~, gate?) catch {
    problem => raise problem_at(node.line(), problem)
  }
}

///|
fn expected_statuses(
  entries : Array[(String, Int32, Node)],
  list : ContractList,
) -> Array[(ArtifactKind, ContractStatus)] raise WorkflowPackError {
  guard get(entries, list.key()) is Some(node) else { return [] }
  mapping(node, list.key()).map(entry => {
    let (kind_text, line, value) = entry
    let kind = ArtifactKind(kind_text) catch {
      _ => raise problem_at(line, InvalidKind(kind_text))
    }
    let status_text = raw_text(value, kind_text)
    match ContractStatus::parse(status_text) {
      Some(status) => (kind, status)
      None => raise problem_at(value.line(), InvalidStatus(status_text))
    }
  })
}

///|
fn test_fact(
  node : Node,
  test_name : String,
) -> TestFact raise WorkflowPackError {
  let entries = mapping(node, "facts")
  only_keys(entries, ["kind", "by", "stale"])
  let kind = artifact_kind(require(entries, "kind", node.line()), "kind")
  let producer = match get(entries, "by") {
    Some(n) => {
      let t = raw_text(n, "by")
      Some(Producer(t)) catch {
        _ => raise problem_at(n.line(), TestInvalidProducer(test_name~, text=t))
      }
    }
    None => None
  }
  TestFact(
    kind,
    producer?,
    stale=optional_bool(entries, "stale").unwrap_or(false),
  )
}

///|
fn pack_test(node : Node) -> (PackTest, Int32) raise WorkflowPackError {
  let entries = mapping(node, "tests")
  only_keys(entries, ["name", "stage", "facts", "not-tracked", "expect"])
  let name = text(require(entries, "name", node.line()), "name")
  let stage = stage_id(require(entries, "stage", node.line()), "stage")
  let facts = match get(entries, "facts") {
    Some(n) => sequence(n, "facts").map(item => test_fact(item, name))
    None => []
  }
  let not_tracked = match get(entries, "not-tracked") {
    Some(n) =>
      sequence(n, "not-tracked").map(item => artifact_kind(item, "not-tracked"))
    None => []
  }
  let expect = match get(entries, "expect") {
    Some(n) => {
      let expect = mapping(n, "expect")
      only_keys(expect, ["requires", "produces"])
      expect
    }
    None => []
  }
  let expect_requires = expected_statuses(expect, Requires)
  let expect_produces = expected_statuses(expect, Produces)
  let made = PackTest(
    name~,
    stage~,
    facts~,
    not_tracked~,
    expect_requires~,
    expect_produces~,
  ) catch {
    problem => raise problem_at(node.line(), problem)
  }
  (made, node.line())
}

///|
/// The lines of the parts of a definition, to give a line to a problem that
/// the constructor of the definition reports.
priv struct DefinitionLines {
  root : Int32
  initial : Int32
  stages : Array[(StageId, Int32)]
  transitions : Array[(StageTransition, Int32)]
  tests : Array[(String, Int32)]
}

///|
fn DefinitionLines::stage_line(self : DefinitionLines, id : String) -> Int32 {
  let mut line = self.root
  for pair in self.stages {
    if pair.0.to_string() == id {
      // The last stage with the identifier: the second one of a duplicate.
      line = pair.1
    }
  }
  line
}

///|
fn DefinitionLines::line_of(
  self : DefinitionLines,
  problem : PackProblem,
) -> Int32 {
  match problem {
    DuplicateStage(id) | UnreachableStage(id) | InitialStageOff(id) =>
      self.stage_line(id)
    SelfNestedWorkflow(stage~, ..) => self.stage_line(stage)
    UnknownStage(id) => {
      for pair in self.transitions {
        if pair.0.from.to_string() == id || pair.0.to.to_string() == id {
          return pair.1
        }
      }
      self.initial
    }
    DuplicateTransition(from~, to~) => {
      let mut line = self.root
      for pair in self.transitions {
        if pair.0.from.to_string() == from && pair.0.to.to_string() == to {
          line = pair.1
        }
      }
      line
    }
    TestUnknownStage(test_name~, ..) => {
      for pair in self.tests {
        if pair.0 == test_name {
          return pair.1
        }
      }
      self.root
    }
    _ => self.root
  }
}

///|
let pack_keys : Array[String] = [
  "workflow", "title", "description", "extends", "score-floor", "initial", "stages",
  "transitions", "tests", "model", "triggers",
]

///|
/// Parses the YAML text of a workflow pack, without I/O. A pack with the key
/// `extends` is a change pack, and each other pack is a definition. Raises
/// `WorkflowPackError` with the line and the problem for the first rule of the
/// format that the text breaks.
pub fn WorkflowPack::parse(
  text : String,
) -> WorkflowPack raise WorkflowPackError {
  let tree = parse_tree(text) catch {
    @yaml.YamlError(mark~, info~) =>
      raise problem_at(mark.line, InvalidYaml(info))
  }
  guard tree is Some(root) else { raise problem_at(1, Empty) }
  if root.duplicate_key() is Some((key, line)) {
    raise problem_at(line, DuplicateKey(key))
  }
  guard root is Mapping(entries, _) else {
    raise problem_at(
      root.line(),
      WrongShape(key="the pack", expected="a mapping"),
    )
  }
  only_keys(entries, pack_keys)
  let name = workflow_name(
    require(entries, "workflow", root.line()),
    "workflow",
  )
  let title = optional_text(entries, "title")
  let description = optional_text(entries, "description")
  let model_policy_yaml = optional_model_policy(entries)
  let tests_with_lines = match get(entries, "tests") {
    Some(node) => sequence(node, "tests").map(pack_test)
    None => []
  }
  let tests = tests_with_lines.map(pair => pair.0)
  let floor = match get(entries, "score-floor") {
    Some(node) => {
      let floor = mapping(node, "score-floor")
      only_keys(floor, ["value", "overridable"])
      let value = match get(floor, "value") {
        Some(n) => Some(floor_value(n))
        None => None
      }
      Some((value, optional_bool(floor, "overridable"), node.line()))
    }
    None => None
  }
  match get(entries, "extends") {
    Some(base_node) => {
      for key in ["initial", "transitions"] {
        if entries.iter().find_first(e => e.0 == key) is Some(entry) {
          raise problem_at(entry.1, NotInChangePack(key))
        }
      }
      let stages = match get(entries, "stages") {
        Some(node) => sequence(node, "stages").map(stage_change)
        None => []
      }
      let score_floor = match floor {
        Some((value, overridable, _)) => Some(FloorChange(value?, overridable?))
        None => None
      }
      let base = workflow_name(base_node, "extends")
      let triggers = parse_triggers(get(entries, "triggers"), true)
      let pack = ChangePack(
        name,
        base~,
        title?,
        description?,
        score_floor?,
        stages~,
        tests~,
        triggers~,
        model_policy_yaml?,
      ) catch {
        problem => raise problem_at(root.line(), problem)
      }
      Changes(pack)
    }
    None => {
      let initial_node = require(entries, "initial", root.line())
      let initial = stage_id(initial_node, "initial")
      let stage_nodes = sequence(
        require(entries, "stages", root.line()),
        "stages",
      )
      let stages = stage_nodes.map(defined_stage)
      let transition_nodes = match get(entries, "transitions") {
        Some(node) => sequence(node, "transitions")
        None => []
      }
      let transitions = transition_nodes.map(stage_transition)
      let score_floor = match floor {
        Some((Some(value), overridable, _)) =>
          FloorSetting(value, overridable=overridable.unwrap_or(false))
        Some((None, _, line)) => raise problem_at(line, FloorWithoutValue)
        None => FloorSetting(ScoreFloor::default())
      }
      let lines : DefinitionLines = {
        root: root.line(),
        initial: initial_node.line(),
        stages: stages.mapi((i, s) => (s.id, stage_nodes[i].line())),
        transitions: transitions.mapi((i, t) => (t, transition_nodes[i].line())),
        tests: tests_with_lines.map(pair => (pair.0.name, pair.1)),
      }
      let triggers = parse_triggers(get(entries, "triggers"), false).map(t => {
        guard t is Declare(d) else {
          raise problem_at(root.line(), MissingKey("on"))
        }
        d
      })
      let definition = Definition(
        name,
        title?,
        description?,
        score_floor~,
        initial~,
        stages~,
        transitions~,
        tests~,
        triggers~,
        model_policy_yaml?,
      ) catch {
        problem => raise problem_at(lines.line_of(problem), problem)
      }
      Defines(definition)
    }
  }
}
