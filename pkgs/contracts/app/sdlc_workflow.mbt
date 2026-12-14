// Wire DTOs for the effective workflow of a workspace and for the contract of
// the stage of an intent item (WIRE-1, WIRE-2).
//
// This package does not import `moonrockz/okf`. So the name of a workflow, the
// identifier of a stage, the score floor and an IRI have their own checks
// here. A law in `tests/server-laws` compares these checks with the checks of
// `moonrockz/mission-control-knowledge/workflows` and of `moonrockz/rdf`. Each union uses the union
// encoding of the coding standards: `{"Variant":payload}` for a case with a
// payload and `"Variant"` for a case without one.

///|
/// Workflow wire contract revision advertised in `AppInfo.workflow_contract_version`.
/// Incremented whenever the workflow wire DTOs or shared workflow commands evolve
/// within a workspace version (base `0.15.0` omits this field).
pub let workflow_contract_version : Int32 = 2

///|
/// Maximum total workflows in a `WireEffectiveWorkflow` (root plus `children`).
pub let max_wire_workflows : Int32 = 64

///|
/// Maximum total stages across root and `children` in a `WireEffectiveWorkflow`.
pub let max_wire_stages : Int32 = 512

///|
/// Maximum total stage steps across root and `children` in a `WireEffectiveWorkflow`.
pub let max_wire_steps : Int32 = 2048

///|
/// A value that an effective workflow on the wire cannot have.
#derive(Eq, Debug)
pub(all) suberror WireWorkflowError {
  /// The text is not a workflow name.
  WorkflowNameNotValid(String)
  /// The text is not a stage identifier.
  StageIdNotValid(String)
  /// The text is not a stage step identifier.
  StepIdNotValid(String)
  /// The text is not a transition exit gate identifier.
  GateIdNotValid(String)
  /// The number is not from 0 through 100.
  ScoreFloorNotInRange(Int32)
  /// The text is not an absolute IRI.
  IriNotAbsolute(String)
  /// Two stages of the workflow have this identifier.
  StageTwice(WireStageId)
  /// Two steps of a stage have this identifier.
  StepTwice(stage~ : WireStageId, step~ : WireStepId)
  /// A transition has this end, and the workflow has no stage with it.
  TransitionEndNotStage(WireStageId)
  /// Two entries in `children` have this workflow name.
  ChildTwice(WireWorkflowName)
  /// A child entry in `children` itself declares nested `children` instead of a flat normalized table.
  ChildHasChildren(WireWorkflowName)
  /// Total workflows (root plus `children`) exceeds `max_wire_workflows`.
  TooManyWorkflows(Int32)
  /// Total stages across root and `children` exceeds `max_wire_stages`.
  TooManyStages(Int32)
  /// Total stage steps across root and `children` exceeds `max_wire_steps`.
  TooManySteps(Int32)
}

///|
/// A sentence that says why the value is refused.
pub fn WireWorkflowError::message(self : WireWorkflowError) -> String {
  match self {
    WorkflowNameNotValid(text) =>
      "the workflow name \"\{text}\" must have 1 through 64 characters of a-z, digits and hyphens, and must start with a letter"
    StageIdNotValid(text) =>
      "the stage identifier \"\{text}\" must have 1 through 64 characters of a-z, digits and hyphens, and must start with a letter"
    StepIdNotValid(text) =>
      "the step identifier \"\{text}\" must have 1 through 64 characters of a-z, digits and hyphens, and must start with a letter"
    GateIdNotValid(text) =>
      "the gate identifier \"\{text}\" must have 1 through 64 characters of a-z, digits and hyphens, and must start with a letter"
    ScoreFloorNotInRange(value) =>
      "the score floor \{value} must be from 0 through 100"
    IriNotAbsolute(text) => "\"\{text}\" is not an absolute IRI"
    StageTwice(id) => "two stages have the identifier \"\{id}\""
    StepTwice(stage~, step~) =>
      "the stage \"\{stage}\" has two steps with the identifier \"\{step}\""
    TransitionEndNotStage(id) =>
      "a transition has the end \"\{id}\", which is not a stage of the workflow"
    ChildTwice(name) =>
      "two entries in children have the workflow name \"\{name}\""
    ChildHasChildren(name) =>
      "the nested child workflow \"\{name}\" cannot declare its own children; children must be normalized on the root workflow"
    TooManyWorkflows(count) =>
      "the workflow payload has \{count} workflows, exceeding the limit of \{max_wire_workflows}"
    TooManyStages(count) =>
      "the workflow payload has \{count} stages, exceeding the limit of \{max_wire_stages}"
    TooManySteps(count) =>
      "the workflow payload has \{count} stage steps, exceeding the limit of \{max_wire_steps}"
  }
}

///|
/// The check of a workflow name and of a stage identifier: 1 through 64
/// characters of `a`-`z`, digits and hyphens, with a letter as the first one.
fn is_workflow_name_text(text : String) -> Bool {
  let mut count = 0
  for c in text {
    let letter = c >= 'a' && c <= 'z'
    let rest = (c >= '0' && c <= '9') || c == '-'
    if !(letter || (count > 0 && rest)) {
      return false
    }
    count += 1
  }
  count >= 1 && count <= 64
}

///|
/// The check of an absolute IRI, with the rules of `Iri` of `moonrockz/rdf`: a
/// scheme of a letter and then letters, digits, `+`, `-` and `.` before the
/// first `:`, and no space, control character or one of `<>"{}|^` and the
/// grave accent and the backslash.
fn is_absolute_iri_text(text : String) -> Bool {
  let mut index = 0
  let mut has_scheme = false
  for c in text {
    let code = c.to_int()
    if code <= 0x20 ||
      code == 0x7F ||
      c == '<' ||
      c == '>' ||
      c == '"' ||
      c == '{' ||
      c == '}' ||
      c == '|' ||
      c == '^' ||
      c == '`' ||
      c == '\\' {
      return false
    }
    if !has_scheme {
      let letter = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
      if c == ':' {
        if index == 0 {
          return false
        }
        has_scheme = true
      } else if index == 0 {
        if !letter {
          return false
        }
      } else if !(letter ||
        (c >= '0' && c <= '9') ||
        c == '+' ||
        c == '-' ||
        c == '.') {
        return false
      }
    }
    index += 1
  }
  has_scheme
}

///|
/// The name of a workflow on the wire, such as `openspec-sdlc-v1`.
#derive(Eq, Compare, Hash, Debug)
struct WireWorkflowName {
  text : String
}

///|
/// Makes a workflow name. Raises `WorkflowNameNotValid` when the text is not 1
/// through 64 characters of `a`-`z`, digits and hyphens that start with a
/// letter.
pub fn WireWorkflowName::WireWorkflowName(
  text : String,
) -> WireWorkflowName raise WireWorkflowError {
  guard is_workflow_name_text(text) else { raise WorkflowNameNotValid(text) }
  { text, }
}

///|
/// The text of the name.
pub fn WireWorkflowName::to_string(self : WireWorkflowName) -> String {
  self.text
}

///|
pub impl Show for WireWorkflowName with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl ToJson for WireWorkflowName with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for WireWorkflowName with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  WireWorkflowName::WireWorkflowName(text) catch {
    err => raise path.error(err.message())
  }
}

///|
/// The identifier of a stage on the wire, such as `propose`.
#derive(Eq, Compare, Hash, Debug)
struct WireStageId {
  text : String
}

///|
/// Makes a stage identifier. Raises `StageIdNotValid` when the text is not 1
/// through 64 characters of `a`-`z`, digits and hyphens that start with a
/// letter.
pub fn WireStageId::WireStageId(
  text : String,
) -> WireStageId raise WireWorkflowError {
  guard is_workflow_name_text(text) else { raise StageIdNotValid(text) }
  { text, }
}

///|
/// The text of the identifier.
pub fn WireStageId::to_string(self : WireStageId) -> String {
  self.text
}

///|
pub impl Show for WireStageId with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl ToJson for WireStageId with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for WireStageId with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  WireStageId::WireStageId(text) catch {
    err => raise path.error(err.message())
  }
}

///|
/// The identifier of a stage step on the wire, such as `adversarial-review`.
#derive(Eq, Compare, Hash, Debug)
struct WireStepId {
  text : String
}

///|
/// Makes a step identifier. Raises `StepIdNotValid` when the text is not 1
/// through 64 characters of `a`-`z`, digits and hyphens that start with a
/// letter.
pub fn WireStepId::WireStepId(
  text : String,
) -> WireStepId raise WireWorkflowError {
  guard is_workflow_name_text(text) else { raise StepIdNotValid(text) }
  { text, }
}

///|
/// The text of the step identifier.
pub fn WireStepId::to_string(self : WireStepId) -> String {
  self.text
}

///|
pub impl Show for WireStepId with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl ToJson for WireStepId with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for WireStepId with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  WireStepId::WireStepId(text) catch {
    err => raise path.error(err.message())
  }
}

///|
/// The identifier of a transition exit gate on the wire, such as `ready`.
#derive(Eq, Compare, Hash, Debug)
struct WireGateId {
  text : String
}

///|
/// Makes a gate identifier. Raises `GateIdNotValid` when the text is not 1
/// through 64 characters of `a`-`z`, digits and hyphens that start with a
/// letter.
pub fn WireGateId::WireGateId(
  text : String,
) -> WireGateId raise WireWorkflowError {
  guard is_workflow_name_text(text) else { raise GateIdNotValid(text) }
  { text, }
}

///|
/// The text of the gate identifier.
pub fn WireGateId::to_string(self : WireGateId) -> String {
  self.text
}

///|
pub impl Show for WireGateId with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl ToJson for WireGateId with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for WireGateId with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  WireGateId::WireGateId(text) catch {
    err => raise path.error(err.message())
  }
}

///|
/// A score floor on the wire: a whole number from 0 through 100.
#derive(Eq, Compare, Hash, Debug)
struct WireScoreFloor {
  value : Int32
}

///|
/// Makes a score floor. Raises `ScoreFloorNotInRange` when the number is not
/// from 0 through 100.
pub fn WireScoreFloor::WireScoreFloor(
  value : Int32,
) -> WireScoreFloor raise WireWorkflowError {
  guard value >= 0 && value <= 100 else { raise ScoreFloorNotInRange(value) }
  { value, }
}

///|
/// The number of the score floor.
pub fn WireScoreFloor::to_int(self : WireScoreFloor) -> Int32 {
  self.value
}

///|
pub impl ToJson for WireScoreFloor with fn to_json(self) {
  ToJson::to_json(self.value)
}

///|
pub impl @json.FromJson for WireScoreFloor with fn from_json(json, path) {
  let value : Int32 = @json.from_json(json, path~)
  WireScoreFloor::WireScoreFloor(value) catch {
    err => raise path.error(err.message())
  }
}

///|
/// An absolute IRI on the wire: the IRI of an artifact kind or of an artifact.
#derive(Eq, Compare, Hash, Debug)
struct WireIri {
  text : String
}

///|
/// Makes an IRI. Raises `IriNotAbsolute` when the text is not an absolute IRI.
pub fn WireIri::WireIri(text : String) -> WireIri raise WireWorkflowError {
  guard is_absolute_iri_text(text) else { raise IriNotAbsolute(text) }
  { text, }
}

///|
/// The text of the IRI.
pub fn WireIri::to_string(self : WireIri) -> String {
  self.text
}

///|
pub impl Show for WireIri with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl ToJson for WireIri with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for WireIri with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  WireIri::WireIri(text) catch {
    err => raise path.error(err.message())
  }
}

///|
/// Reads the one case of a union that has a payload: an object with one key.
fn workflow_union_case(
  json : Json,
  path : @json.JsonPath,
  type_name : String,
) -> (String, Json, @json.JsonPath) raise @json.JsonDecodeError {
  guard json is Object(cases) else {
    raise path.error("expected an object with one key for \{type_name}")
  }
  single_case(cases, path, type_name)
}

///|
/// The layer of a merge step on the wire: `"Preset"`, `"PolicyRoot"` or
/// `"Workspace"`.
#derive(Eq, Debug)
pub(all) enum WireWorkflowLayer {
  Preset
  PolicyRoot
  Workspace
}

///|
pub impl ToJson for WireWorkflowLayer with fn to_json(self) {
  match self {
    Preset => Json::string("Preset")
    PolicyRoot => Json::string("PolicyRoot")
    Workspace => Json::string("Workspace")
  }
}

///|
pub impl @json.FromJson for WireWorkflowLayer with fn from_json(json, path) {
  match json {
    String("Preset") => WireWorkflowLayer::Preset
    String("PolicyRoot") => WireWorkflowLayer::PolicyRoot
    String("Workspace") => WireWorkflowLayer::Workspace
    _ =>
      raise path.error(
        "expected \"Preset\", \"PolicyRoot\" or \"Workspace\" for WireWorkflowLayer",
      )
  }
}

///|
/// The source of a merge step or of a problem on the wire:
/// `{"BuiltIn":"openspec-sdlc-v1"}`,
/// `{"PackFile":".mission-control/workflows/team.yaml"}` or
/// `{"Setting":{"file":".mission-control/workflow.toml","key":"min_scorecard"}}`.
#derive(Eq, Debug)
pub(all) enum WireWorkflowSource {
  BuiltIn(WireWorkflowName)
  PackFile(String)
  Setting(file~ : String, key~ : String)
}

///|
pub impl ToJson for WireWorkflowSource with fn to_json(self) {
  match self {
    BuiltIn(name) => Json::object({ "BuiltIn": name.to_json() })
    PackFile(file) => Json::object({ "PackFile": Json::string(file) })
    Setting(file~, key~) =>
      Json::object({
        "Setting": Json::object({
          "file": Json::string(file),
          "key": Json::string(key),
        }),
      })
  }
}

///|
pub impl @json.FromJson for WireWorkflowSource with fn from_json(json, path) {
  let (name, payload, at) = workflow_union_case(
    json, path, "WireWorkflowSource",
  )
  match name {
    "BuiltIn" => WireWorkflowSource::BuiltIn(@json.from_json(payload, path=at))
    "PackFile" => PackFile(@json.from_json(payload, path=at))
    "Setting" =>
      Setting(
        file=required_field(payload, at, "file"),
        key=required_field(payload, at, "key"),
      )
    _ => raise at.error("unknown WireWorkflowSource variant \"\{name}\"")
  }
}

///|
/// The change of a merge step on the wire: `"Defined"`, `"EntryAdded"`,
/// `{"ProducerSet":"team:security"}`, `"Waived"`, `{"ScoreFloorSet":60}`,
/// `"StageTurnedOn"`, `"StageTurnedOff"` or `{"MarkSet":true}`.
#derive(Eq, Debug)
pub(all) enum WireWorkflowChange {
  Defined
  EntryAdded
  ProducerSet(String)
  Waived
  ScoreFloorSet(WireScoreFloor)
  StageTurnedOn
  StageTurnedOff
  MarkSet(Bool)
  StepAdded
  StepTurnedOn
  StepTurnedOff
  RoleAdded(WireIri)
  RoleRemoved(WireIri)
  NestedWorkflowAdded(WireWorkflowName)
  NestedWorkflowRemoved(WireWorkflowName)
}

///|
pub impl ToJson for WireWorkflowChange with fn to_json(self) {
  match self {
    Defined => Json::string("Defined")
    EntryAdded => Json::string("EntryAdded")
    ProducerSet(producer) =>
      Json::object({ "ProducerSet": Json::string(producer) })
    Waived => Json::string("Waived")
    ScoreFloorSet(floor) => Json::object({ "ScoreFloorSet": floor.to_json() })
    StageTurnedOn => Json::string("StageTurnedOn")
    StageTurnedOff => Json::string("StageTurnedOff")
    MarkSet(mark) => Json::object({ "MarkSet": Json::boolean(mark) })
    StepAdded => Json::string("StepAdded")
    StepTurnedOn => Json::string("StepTurnedOn")
    StepTurnedOff => Json::string("StepTurnedOff")
    RoleAdded(role) => Json::object({ "RoleAdded": role.to_json() })
    RoleRemoved(role) => Json::object({ "RoleRemoved": role.to_json() })
    NestedWorkflowAdded(wf) =>
      Json::object({ "NestedWorkflowAdded": wf.to_json() })
    NestedWorkflowRemoved(wf) =>
      Json::object({ "NestedWorkflowRemoved": wf.to_json() })
  }
}

///|
pub impl @json.FromJson for WireWorkflowChange with fn from_json(json, path) {
  match json {
    String("Defined") => Defined
    String("EntryAdded") => EntryAdded
    String("Waived") => Waived
    String("StageTurnedOn") => StageTurnedOn
    String("StageTurnedOff") => StageTurnedOff
    String("StepAdded") => StepAdded
    String("StepTurnedOn") => StepTurnedOn
    String("StepTurnedOff") => StepTurnedOff
    String(name) =>
      raise path.error("unknown WireWorkflowChange variant \"\{name}\"")
    _ => {
      let (name, payload, at) = workflow_union_case(
        json, path, "WireWorkflowChange",
      )
      match name {
        "ProducerSet" => ProducerSet(@json.from_json(payload, path=at))
        "ScoreFloorSet" => ScoreFloorSet(@json.from_json(payload, path=at))
        "MarkSet" => MarkSet(@json.from_json(payload, path=at))
        "RoleAdded" => RoleAdded(@json.from_json(payload, path=at))
        "RoleRemoved" => RoleRemoved(@json.from_json(payload, path=at))
        "NestedWorkflowAdded" =>
          NestedWorkflowAdded(@json.from_json(payload, path=at))
        "NestedWorkflowRemoved" =>
          NestedWorkflowRemoved(@json.from_json(payload, path=at))
        _ => raise at.error("unknown WireWorkflowChange variant \"\{name}\"")
      }
    }
  }
}

///|
/// The reason of a refused merge step on the wire: `"NotOverridable"`,
/// `"MarkNotPermitted"` or `"InitialStage"`.
#derive(Eq, Debug)
pub(all) enum WireWorkflowRefusal {
  NotOverridable
  MarkNotPermitted
  InitialStage
}

///|
pub impl ToJson for WireWorkflowRefusal with fn to_json(self) {
  match self {
    NotOverridable => Json::string("NotOverridable")
    MarkNotPermitted => Json::string("MarkNotPermitted")
    InitialStage => Json::string("InitialStage")
  }
}

///|
pub impl @json.FromJson for WireWorkflowRefusal with fn from_json(json, path) {
  match json {
    String("NotOverridable") => NotOverridable
    String("MarkNotPermitted") => MarkNotPermitted
    String("InitialStage") => InitialStage
    _ =>
      raise path.error(
        "expected \"NotOverridable\", \"MarkNotPermitted\" or \"InitialStage\" for WireWorkflowRefusal",
      )
  }
}

///|
/// The reason of a merge step that is not applied on the wire: `"SameValue"`.
#derive(Eq, Debug)
pub(all) enum WireWorkflowNotApplied {
  SameValue
}

///|
pub impl ToJson for WireWorkflowNotApplied with fn to_json(self) {
  match self {
    SameValue => Json::string("SameValue")
  }
}

///|
pub impl @json.FromJson for WireWorkflowNotApplied with fn from_json(json, path) {
  match json {
    String("SameValue") => SameValue
    _ => raise path.error("expected \"SameValue\" for WireWorkflowNotApplied")
  }
}

///|
/// The result of a merge step on the wire: `"Applied"`,
/// `{"Refused":"NotOverridable"}` or `{"NotApplied":"SameValue"}`.
#derive(Eq, Debug)
pub(all) enum WireWorkflowResult {
  Applied
  Refused(WireWorkflowRefusal)
  NotApplied(WireWorkflowNotApplied)
}

///|
pub impl ToJson for WireWorkflowResult with fn to_json(self) {
  match self {
    Applied => Json::string("Applied")
    Refused(reason) => Json::object({ "Refused": reason.to_json() })
    NotApplied(reason) => Json::object({ "NotApplied": reason.to_json() })
  }
}

///|
pub impl @json.FromJson for WireWorkflowResult with fn from_json(json, path) {
  match json {
    String("Applied") => Applied
    String(name) =>
      raise path.error("unknown WireWorkflowResult variant \"\{name}\"")
    _ => {
      let (name, payload, at) = workflow_union_case(
        json, path, "WireWorkflowResult",
      )
      match name {
        "Refused" => Refused(@json.from_json(payload, path=at))
        "NotApplied" => NotApplied(@json.from_json(payload, path=at))
        _ => raise at.error("unknown WireWorkflowResult variant \"\{name}\"")
      }
    }
  }
}

///|
/// One merge step of a score floor, of a stage or of a contract entry.
#derive(Eq, Debug)
pub(all) struct WireWorkflowStep {
  layer : WireWorkflowLayer
  source : WireWorkflowSource
  change : WireWorkflowChange
  result : WireWorkflowResult
}

///|
pub impl ToJson for WireWorkflowStep with fn to_json(self) {
  Json::object({
    "layer": self.layer.to_json(),
    "source": self.source.to_json(),
    "change": self.change.to_json(),
    "result": self.result.to_json(),
  })
}

///|
pub impl @json.FromJson for WireWorkflowStep with fn from_json(json, path) {
  {
    layer: required_field(json, path, "layer"),
    source: required_field(json, path, "source"),
    change: required_field(json, path, "change"),
    result: required_field(json, path, "result"),
  }
}

///|
fn workflow_steps_json(steps : ReadOnlyArray[WireWorkflowStep]) -> Json {
  Json::array(steps.iter().map(step => step.to_json()).collect())
}

///|
fn[T : @json.FromJson] required_list(
  json : Json,
  path : @json.JsonPath,
  key : String,
) -> ReadOnlyArray[T] raise @json.JsonDecodeError {
  let values : Array[T] = required_field(json, path, key)
  ReadOnlyArray::from_array(values)
}

///|
fn[T : @json.FromJson] optional_list(
  json : Json,
  path : @json.JsonPath,
  key : String,
) -> ReadOnlyArray[T] raise @json.JsonDecodeError {
  match optional_field(json, path, key) {
    Some(values) => ReadOnlyArray::from_array(values)
    None => []
  }
}

///|
/// A participant role on the wire: its IRI and its label.
#derive(Eq, Debug)
pub(all) struct WireWorkflowRole {
  iri : WireIri
  label : String
}

///|
pub impl ToJson for WireWorkflowRole with fn to_json(self) {
  Json::object({ "iri": self.iri.to_json(), "label": Json::string(self.label) })
}

///|
pub impl @json.FromJson for WireWorkflowRole with fn from_json(json, path) {
  {
    iri: required_field(json, path, "iri"),
    label: required_field(json, path, "label"),
  }
}

///|
/// One ordered execution step inside a workflow stage on the wire.
#derive(Eq, Debug)
pub(all) struct WireStageStep {
  id : WireStepId
  label : String
  description : String?
  enabled : Bool
  overridable : Bool
  roles : ReadOnlyArray[WireWorkflowRole]
  steps : ReadOnlyArray[WireWorkflowStep]
}

///|
pub impl ToJson for WireStageStep with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("id", self.id.to_json()),
    ("label", Json::string(self.label)),
  ])
  if self.description is Some(desc) {
    obj["description"] = Json::string(desc)
  }
  obj["enabled"] = Json::boolean(self.enabled)
  obj["overridable"] = Json::boolean(self.overridable)
  obj["roles"] = Json::array(
    self.roles.iter().map(role => role.to_json()).collect(),
  )
  obj["steps"] = workflow_steps_json(self.steps)
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireStageStep with fn from_json(json, path) {
  {
    id: required_field(json, path, "id"),
    label: required_field(json, path, "label"),
    description: optional_field(json, path, "description"),
    enabled: required_field(json, path, "enabled"),
    overridable: required_field(json, path, "overridable"),
    roles: optional_list(json, path, "roles"),
    steps: optional_list(json, path, "steps"),
  }
}

///|
/// An artifact kind on the wire: its IRI and its label.
#derive(Eq, Debug)
pub(all) struct WireArtifactKind {
  iri : WireIri
  label : String
}

///|
pub impl ToJson for WireArtifactKind with fn to_json(self) {
  Json::object({ "iri": self.iri.to_json(), "label": Json::string(self.label) })
}

///|
pub impl @json.FromJson for WireArtifactKind with fn from_json(json, path) {
  {
    iri: required_field(json, path, "iri"),
    label: required_field(json, path, "label"),
  }
}

///|
/// One entry of a contract of a stage. The producer is the text of an OKF
/// actor, such as `team:security`.
#derive(Eq, Debug)
pub(all) struct WireContractEntry {
  artifact_kind : WireArtifactKind
  producer : String?
  overridable : Bool
  waived : Bool
  steps : ReadOnlyArray[WireWorkflowStep]
}

///|
pub impl ToJson for WireContractEntry with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("artifact_kind", self.artifact_kind.to_json()),
  ])
  if self.producer is Some(producer) {
    obj["producer"] = Json::string(producer)
  }
  obj["overridable"] = Json::boolean(self.overridable)
  obj["waived"] = Json::boolean(self.waived)
  obj["steps"] = workflow_steps_json(self.steps)
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireContractEntry with fn from_json(json, path) {
  {
    artifact_kind: required_field(json, path, "artifact_kind"),
    producer: optional_field(json, path, "producer"),
    overridable: required_field(json, path, "overridable"),
    waived: required_field(json, path, "waived"),
    steps: required_list(json, path, "steps"),
  }
}

///|
/// One stage of an effective workflow, with the entries of its contract,
/// ordered stage steps, roles, and ordered nested sub-workflow references.
#derive(Eq, Debug)
pub(all) struct WireWorkflowStage {
  id : WireStageId
  label : String
  enabled : Bool
  overridable : Bool
  steps : ReadOnlyArray[WireWorkflowStep]
  requires : ReadOnlyArray[WireContractEntry]
  produces : ReadOnlyArray[WireContractEntry]
  stage_steps : ReadOnlyArray[WireStageStep]
  roles : ReadOnlyArray[WireWorkflowRole]
  nested_workflows : ReadOnlyArray[WireWorkflowName]
}

///|
pub impl ToJson for WireWorkflowStage with fn to_json(self) {
  Json::object({
    "id": self.id.to_json(),
    "label": Json::string(self.label),
    "enabled": Json::boolean(self.enabled),
    "overridable": Json::boolean(self.overridable),
    "steps": workflow_steps_json(self.steps),
    "requires": Json::array(
      self.requires.iter().map(entry => entry.to_json()).collect(),
    ),
    "produces": Json::array(
      self.produces.iter().map(entry => entry.to_json()).collect(),
    ),
    "stage_steps": Json::array(
      self.stage_steps.iter().map(step => step.to_json()).collect(),
    ),
    "roles": Json::array(
      self.roles.iter().map(role => role.to_json()).collect(),
    ),
    "nested_workflows": Json::array(
      self.nested_workflows.iter().map(wf => wf.to_json()).collect(),
    ),
  })
}

///|
pub impl @json.FromJson for WireWorkflowStage with fn from_json(json, path) {
  {
    id: required_field(json, path, "id"),
    label: required_field(json, path, "label"),
    enabled: required_field(json, path, "enabled"),
    overridable: required_field(json, path, "overridable"),
    steps: required_list(json, path, "steps"),
    requires: required_list(json, path, "requires"),
    produces: required_list(json, path, "produces"),
    stage_steps: optional_list(json, path, "stage_steps"),
    roles: optional_list(json, path, "roles"),
    nested_workflows: optional_list(json, path, "nested_workflows"),
  }
}

///|
/// The score floor of an effective workflow, with its mark and its steps.
#derive(Eq, Debug)
pub(all) struct WireEffectiveFloor {
  value : WireScoreFloor
  overridable : Bool
  steps : ReadOnlyArray[WireWorkflowStep]
}

///|
pub impl ToJson for WireEffectiveFloor with fn to_json(self) {
  Json::object({
    "value": self.value.to_json(),
    "overridable": Json::boolean(self.overridable),
    "steps": workflow_steps_json(self.steps),
  })
}

///|
pub impl @json.FromJson for WireEffectiveFloor with fn from_json(json, path) {
  {
    value: required_field(json, path, "value"),
    overridable: required_field(json, path, "overridable"),
    steps: required_list(json, path, "steps"),
  }
}

///|
/// One transition of an effective workflow, with an optional exit gate.
#derive(Eq, Debug)
pub(all) struct WireStageTransition {
  from : WireStageId
  to : WireStageId
  gate : WireGateId?
}

///|
pub impl ToJson for WireStageTransition with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("from", self.from.to_json()),
    ("to", self.to.to_json()),
  ])
  if self.gate is Some(gate) {
    obj["gate"] = gate.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireStageTransition with fn from_json(json, path) {
  {
    from: required_field(json, path, "from"),
    to: required_field(json, path, "to"),
    gate: optional_field(json, path, "gate"),
  }
}

///|
/// One gate of the gate policy, with the fact whether the rule `allow` of the
/// policy uses it.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct WireWorkflowGate {
  name : String
  in_allow : Bool
}

///|
/// The code of a problem of an effective workflow on the wire. Unrecognized
/// non-empty strings decode forward-compatibly to `Unknown(raw)`.
#derive(Eq, Debug)
pub(all) enum WireWorkflowProblemCode {
  OverrideRefused
  ChangeRefused
  ChangeNotApplied
  NameConflict
  NotUsable
  PolicyNotApplied
  PackInvalid
  NestedWorkflowUnknown
  NestedWorkflowCycle
  NestedWorkflowLimitExceeded
  Unknown(String)
}

///|
/// The text of the code on the wire, such as `OverrideRefused`.
pub fn WireWorkflowProblemCode::to_string(
  self : WireWorkflowProblemCode,
) -> String {
  match self {
    OverrideRefused => "OverrideRefused"
    ChangeRefused => "ChangeRefused"
    ChangeNotApplied => "ChangeNotApplied"
    NameConflict => "NameConflict"
    NotUsable => "NotUsable"
    PolicyNotApplied => "PolicyNotApplied"
    PackInvalid => "PackInvalid"
    NestedWorkflowUnknown => "NestedWorkflowUnknown"
    NestedWorkflowCycle => "NestedWorkflowCycle"
    NestedWorkflowLimitExceeded => "NestedWorkflowLimitExceeded"
    Unknown(raw) => raw
  }
}

///|
pub impl ToJson for WireWorkflowProblemCode with fn to_json(self) {
  Json::string(self.to_string())
}

///|
pub impl @json.FromJson for WireWorkflowProblemCode with fn from_json(
  json,
  path,
) {
  match json {
    String("OverrideRefused") => OverrideRefused
    String("ChangeRefused") => ChangeRefused
    String("ChangeNotApplied") => ChangeNotApplied
    String("NameConflict") => NameConflict
    String("NotUsable") => NotUsable
    String("PolicyNotApplied") => PolicyNotApplied
    String("PackInvalid") => PackInvalid
    String("NestedWorkflowUnknown") => NestedWorkflowUnknown
    String("NestedWorkflowCycle") => NestedWorkflowCycle
    String("NestedWorkflowLimitExceeded") => NestedWorkflowLimitExceeded
    String(raw) if !raw.is_empty() => Unknown(raw)
    String(_) => raise path.error("WireWorkflowProblemCode cannot be empty")
    _ =>
      raise path.error(
        "expected a non-empty string for WireWorkflowProblemCode",
      )
  }
}

///|
/// One problem of an effective workflow, with the source of the change when
/// the problem has one.
#derive(Eq, Debug)
pub(all) struct WireWorkflowProblem {
  code : WireWorkflowProblemCode
  message : String
  source : WireWorkflowSource?
}

///|
pub impl ToJson for WireWorkflowProblem with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("code", self.code.to_json()),
    ("message", Json::string(self.message)),
  ])
  if self.source is Some(source) {
    obj["source"] = source.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireWorkflowProblem with fn from_json(json, path) {
  {
    code: required_field(json, path, "code"),
    message: required_field(json, path, "message"),
    source: optional_field(json, path, "source"),
  }
}

///|
/// One resolved nested child workflow entry in the normalized `children` table.
#derive(Eq, Debug)
pub(all) struct WireWorkflowChild {
  name : WireWorkflowName
  workflow : WireEffectiveWorkflow
}

///|
pub impl ToJson for WireWorkflowChild with fn to_json(self) {
  Json::object({
    "name": self.name.to_json(),
    "workflow": self.workflow.to_json(),
  })
}

///|
pub impl @json.FromJson for WireWorkflowChild with fn from_json(json, path) {
  guard json is Object(fields) else {
    raise path.error("expected an object for WireWorkflowChild")
  }
  let name : WireWorkflowName = required_field(json, path, "name")
  let wf_json = match fields.get("workflow") {
    Some(v) => v
    None => raise path.add_key("workflow").error("is missing")
  }
  let workflow = decode_wire_effective_workflow(
    wf_json,
    path.add_key("workflow"),
    false,
    { workflows: 1, stages: 0, steps: 0, },
  )
  { name, workflow, }
}

///|
/// The effective workflow of a workspace on the wire. Each stage has a
/// different identifier, each end of a transition is a stage, and cumulative
/// workflow, stage, and step counts stay within `max_wire_workflows`,
/// `max_wire_stages`, and `max_wire_steps`.
#derive(Eq, Debug)
pub struct WireEffectiveWorkflow {
  name : WireWorkflowName
  title : String
  score_floor : WireEffectiveFloor
  stages : ReadOnlyArray[WireWorkflowStage]
  transitions : ReadOnlyArray[WireStageTransition]
  gates : ReadOnlyArray[WireWorkflowGate]
  problems : ReadOnlyArray[WireWorkflowProblem]
  children : ReadOnlyArray[WireWorkflowChild]
}

///|
/// Makes an effective workflow. Raises `StageTwice`, `StepTwice`,
/// `TransitionEndNotStage`, `ChildTwice`, `ChildHasChildren`,
/// `TooManyWorkflows`, `TooManyStages`, or `TooManySteps` on invalid
/// structure or cap violations.
pub fn WireEffectiveWorkflow::WireEffectiveWorkflow(
  name~ : WireWorkflowName,
  title~ : String,
  score_floor~ : WireEffectiveFloor,
  stages~ : ReadOnlyArray[WireWorkflowStage],
  transitions~ : ReadOnlyArray[WireStageTransition],
  gates~ : ReadOnlyArray[WireWorkflowGate],
  problems~ : ReadOnlyArray[WireWorkflowProblem],
  children~ : ReadOnlyArray[WireWorkflowChild] = [],
) -> WireEffectiveWorkflow raise WireWorkflowError {
  let ids : Array[WireStageId] = []
  let mut total_steps = 0
  for stage in stages {
    if ids.contains(stage.id) {
      raise StageTwice(stage.id)
    }
    ids.push(stage.id)
    let step_ids : Array[WireStepId] = []
    for st in stage.stage_steps {
      if step_ids.contains(st.id) {
        raise StepTwice(stage=stage.id, step=st.id)
      }
      step_ids.push(st.id)
    }
    total_steps += stage.stage_steps.length()
  }
  for transition in transitions {
    for end in [transition.from, transition.to] {
      if !ids.contains(end) {
        raise TransitionEndNotStage(end)
      }
    }
  }
  let child_names : Array[WireWorkflowName] = []
  let mut total_workflows = 1
  let mut total_stages = stages.length()
  for child in children {
    if child_names.contains(child.name) {
      raise ChildTwice(child.name)
    }
    if !child.workflow.children.is_empty() {
      raise ChildHasChildren(child.name)
    }
    child_names.push(child.name)
    total_workflows += 1
    total_stages += child.workflow.stages.length()
    for st in child.workflow.stages {
      total_steps += st.stage_steps.length()
    }
  }
  guard total_workflows <= max_wire_workflows else {
    raise TooManyWorkflows(total_workflows)
  }
  guard total_stages <= max_wire_stages else {
    raise TooManyStages(total_stages)
  }
  guard total_steps <= max_wire_steps else { raise TooManySteps(total_steps) }
  { name, title, score_floor, stages, transitions, gates, problems, children, }
}

///|
/// The stage with this identifier, when the workflow has it.
pub fn WireEffectiveWorkflow::stage(
  self : WireEffectiveWorkflow,
  id : WireStageId,
) -> WireWorkflowStage? {
  self.stages.iter().find_first(stage => stage.id == id)
}

///|
pub impl ToJson for WireEffectiveWorkflow with fn to_json(self) {
  Json::object({
    "name": self.name.to_json(),
    "title": Json::string(self.title),
    "score_floor": self.score_floor.to_json(),
    "stages": Json::array(
      self.stages.iter().map(stage => stage.to_json()).collect(),
    ),
    "transitions": Json::array(
      self.transitions.iter().map(transition => transition.to_json()).collect(),
    ),
    "gates": Json::array(
      self.gates.iter().map(gate => gate.to_json()).collect(),
    ),
    "problems": Json::array(
      self.problems.iter().map(problem => problem.to_json()).collect(),
    ),
    "children": Json::array(
      self.children.iter().map(child => child.to_json()).collect(),
    ),
  })
}

///|
priv struct WireDecodeBudget {
  mut workflows : Int32
  mut stages : Int32
  mut steps : Int32
}

///|
/// Decodes one `WireEffectiveWorkflow` while eagerly enforcing flat normalized
/// `children` (depth <= 1) and cumulative `max_wire_workflows`, `max_wire_stages`,
/// and `max_wire_steps` budgets before descending into arrays or child entries.
fn decode_wire_effective_workflow(
  json : Json,
  path : @json.JsonPath,
  allow_children : Bool,
  budget : WireDecodeBudget,
) -> WireEffectiveWorkflow raise @json.JsonDecodeError {
  guard json is Object(fields) else {
    raise path.error("expected an object for WireEffectiveWorkflow")
  }
  budget.workflows += 1
  if budget.workflows > max_wire_workflows {
    raise path.error(
      "the workflow payload has more than \{max_wire_workflows} workflows",
    )
  }
  // Eagerly check stage and step array budgets before decoding stage elements.
  match fields.get("stages") {
    Some(Array(raw_stages)) => {
      budget.stages += raw_stages.length()
      if budget.stages > max_wire_stages {
        raise path
          .add_key("stages")
          .error(
            "the workflow payload has \{budget.stages} stages, exceeding the limit of \{max_wire_stages}",
          )
      }
      for i, raw_stage in raw_stages {
        if raw_stage is Object(s_fields) &&
          s_fields.get("stage_steps") is Some(Array(raw_steps)) {
          budget.steps += raw_steps.length()
          if budget.steps > max_wire_steps {
            raise path
              .add_key("stages")
              .add_index(i)
              .add_key("stage_steps")
              .error(
                "the workflow payload has \{budget.steps} stage steps, exceeding the limit of \{max_wire_steps}",
              )
          }
        }
      }
    }
    _ => ()
  }
  // Eagerly validate and bound `children` before decoding any child workflow.
  let raw_children : Array[Json] = match fields.get("children") {
    None | Some(Null) => []
    Some(Array(items)) => {
      if !allow_children && !items.is_empty() {
        raise path
          .add_key("children")
          .error(
            "nested child workflow cannot declare its own children; children must be normalized on the root workflow",
          )
      }
      if budget.workflows + items.length() > max_wire_workflows {
        raise path
          .add_key("children")
          .error(
            "the workflow payload has \{budget.workflows + items.length()} workflows, exceeding the limit of \{max_wire_workflows}",
          )
      }
      items
    }
    Some(_) =>
      raise path
        .add_key("children")
        .error("expected an array for WireEffectiveWorkflow.children")
  }
  let name : WireWorkflowName = required_field(json, path, "name")
  let title : String = required_field(json, path, "title")
  let score_floor : WireEffectiveFloor = required_field(
    json, path, "score_floor",
  )
  let stages : ReadOnlyArray[WireWorkflowStage] = required_list(
    json, path, "stages",
  )
  let transitions : ReadOnlyArray[WireStageTransition] = required_list(
    json, path, "transitions",
  )
  let gates : ReadOnlyArray[WireWorkflowGate] = required_list(
    json, path, "gates",
  )
  let problems : ReadOnlyArray[WireWorkflowProblem] = required_list(
    json, path, "problems",
  )
  let decoded_children : Array[WireWorkflowChild] = []
  let children_path = path.add_key("children")
  for i, raw_child in raw_children {
    let child_path = children_path.add_index(i)
    guard raw_child is Object(c_fields) else {
      raise child_path.error("expected an object for WireWorkflowChild")
    }
    let child_name : WireWorkflowName = required_field(
      raw_child, child_path, "name",
    )
    let child_wf_json = match c_fields.get("workflow") {
      Some(v) => v
      None => raise child_path.add_key("workflow").error("is missing")
    }
    let child_wf = decode_wire_effective_workflow(
      child_wf_json,
      child_path.add_key("workflow"),
      false,
      budget,
    )
    decoded_children.push({ name: child_name, workflow: child_wf, })
  }
  WireEffectiveWorkflow::WireEffectiveWorkflow(
    name~,
    title~,
    score_floor~,
    stages~,
    transitions~,
    gates~,
    problems~,
    children=ReadOnlyArray::from_array(decoded_children),
  ) catch {
    err => raise path.error(err.message())
  }
}

///|
pub impl @json.FromJson for WireEffectiveWorkflow with fn from_json(json, path) {
  decode_wire_effective_workflow(json, path, true, {
    workflows: 0,
    stages: 0,
    steps: 0,
  })
}

///|
/// The detail of a missing status entry on the wire:
/// `{"ProducerExpected":"team:security"}`.
#derive(Eq, Debug)
pub(all) enum WireStatusDetail {
  ProducerExpected(String)
}

///|
pub impl ToJson for WireStatusDetail with fn to_json(self) {
  match self {
    ProducerExpected(producer) =>
      Json::object({ "ProducerExpected": Json::string(producer) })
  }
}

///|
pub impl @json.FromJson for WireStatusDetail with fn from_json(json, path) {
  let (name, payload, at) = workflow_union_case(json, path, "WireStatusDetail")
  match name {
    "ProducerExpected" => ProducerExpected(@json.from_json(payload, path=at))
    _ => raise at.error("unknown WireStatusDetail variant \"\{name}\"")
  }
}

///|
/// The status of one kind of a contract. Only a missing kind can have a
/// detail, so the detail is a part of the case `Missing`. On the wire the
/// status is `"Present"`, `"Stale"`, `"Missing"` or `"NotTracked"`, and the
/// detail is the field `detail` of the status entry.
#derive(Eq, Debug)
pub(all) enum WireContractStatus {
  Present
  Stale
  Missing(WireStatusDetail?)
  NotTracked
}

///|
/// The text of the status on the wire, such as `NotTracked`.
pub fn WireContractStatus::to_string(self : WireContractStatus) -> String {
  match self {
    Present => "Present"
    Stale => "Stale"
    Missing(_) => "Missing"
    NotTracked => "NotTracked"
  }
}

///|
/// One artifact that counts for a status entry: its IRI, its workspace path
/// when it is a file of the workspace, and the origin of its fact.
#derive(Eq, Debug)
pub(all) struct WireContractArtifact {
  iri : WireIri
  path : String?
  origin : WireFactOrigin
}

///|
pub impl ToJson for WireContractArtifact with fn to_json(self) {
  let obj : Map[String, Json] = Map([("iri", self.iri.to_json())])
  if self.path is Some(file) {
    obj["path"] = Json::string(file)
  }
  obj["origin"] = self.origin.to_json()
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireContractArtifact with fn from_json(json, path) {
  {
    iri: required_field(json, path, "iri"),
    path: optional_field(json, path, "path"),
    origin: required_field(json, path, "origin"),
  }
}

///|
/// The status of one kind of the contract of the stage of an item.
#derive(Eq, Debug)
pub(all) struct WireStatusEntry {
  artifact_kind : WireArtifactKind
  status : WireContractStatus
  artifacts : ReadOnlyArray[WireContractArtifact]
}

///|
pub impl ToJson for WireStatusEntry with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("artifact_kind", self.artifact_kind.to_json()),
    ("status", Json::string(self.status.to_string())),
    (
      "artifacts",
      Json::array(
        self.artifacts.iter().map(artifact => artifact.to_json()).collect(),
      ),
    ),
  ])
  if self.status is Missing(Some(detail)) {
    obj["detail"] = detail.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireStatusEntry with fn from_json(json, path) {
  let text : String = required_field(json, path, "status")
  let detail : WireStatusDetail? = optional_field(json, path, "detail")
  let status : WireContractStatus = match (text, detail) {
    ("Missing", _) => Missing(detail)
    (_, Some(_)) =>
      raise path
        .add_key("detail")
        .error("only the status \"Missing\" can have a detail")
    ("Present", None) => Present
    ("Stale", None) => Stale
    ("NotTracked", None) => NotTracked
    _ =>
      raise path
        .add_key("status")
        .error(
          "expected \"Present\", \"Stale\", \"Missing\" or \"NotTracked\" for the status",
        )
  }
  {
    artifact_kind: required_field(json, path, "artifact_kind"),
    status,
    artifacts: required_list(json, path, "artifacts"),
  }
}

///|
/// The contract of the stage of an item on the wire: `"StageNotInWorkflow"` or
/// `{"Evaluated":{"requires":[...],"produces":[...]}}`.
#derive(Eq, Debug)
pub(all) enum WireItemContract {
  StageNotInWorkflow
  Evaluated(
    requires~ : ReadOnlyArray[WireStatusEntry],
    produces~ : ReadOnlyArray[WireStatusEntry],
  )
}

///|
pub impl ToJson for WireItemContract with fn to_json(self) {
  match self {
    StageNotInWorkflow => Json::string("StageNotInWorkflow")
    Evaluated(requires~, produces~) =>
      Json::object({
        "Evaluated": Json::object({
          "requires": Json::array(
            requires.iter().map(entry => entry.to_json()).collect(),
          ),
          "produces": Json::array(
            produces.iter().map(entry => entry.to_json()).collect(),
          ),
        }),
      })
  }
}

///|
pub impl @json.FromJson for WireItemContract with fn from_json(json, path) {
  match json {
    String("StageNotInWorkflow") => StageNotInWorkflow
    String(name) =>
      raise path.error("unknown WireItemContract variant \"\{name}\"")
    _ => {
      let (name, payload, at) = workflow_union_case(
        json, path, "WireItemContract",
      )
      match name {
        "Evaluated" =>
          Evaluated(
            requires=required_list(payload, at, "requires"),
            produces=required_list(payload, at, "produces"),
          )
        _ => raise at.error("unknown WireItemContract variant \"\{name}\"")
      }
    }
  }
}

///|
pub extend WireWorkflowError with Eq::{not_equal, equal}

///|
pub extend WireWorkflowError with @debug.Debug::{to_repr}

///|
pub extend WireWorkflowName with Eq::{not_equal, equal}

///|
pub extend WireWorkflowName with Compare::{compare, op_lt, op_le, op_gt, op_ge}

///|
pub extend WireWorkflowName with Hash::{hash, hash_combine}

///|
pub extend WireWorkflowName with @debug.Debug::{to_repr}

///|
pub extend WireWorkflowName with Show::{output}

///|
pub extend WireWorkflowName with ToJson::{to_json}

///|
pub extend WireWorkflowName with @json.FromJson::{from_json}

///|
pub extend WireStageId with Eq::{not_equal, equal}

///|
pub extend WireStageId with Compare::{compare, op_lt, op_le, op_gt, op_ge}

///|
pub extend WireStageId with Hash::{hash, hash_combine}

///|
pub extend WireStageId with @debug.Debug::{to_repr}

///|
pub extend WireStageId with Show::{output}

///|
pub extend WireStageId with ToJson::{to_json}

///|
pub extend WireStageId with @json.FromJson::{from_json}

///|
pub extend WireIri with Eq::{not_equal, equal}

///|
pub extend WireIri with Compare::{compare, op_lt, op_le, op_gt, op_ge}

///|
pub extend WireIri with Hash::{hash, hash_combine}

///|
pub extend WireIri with @debug.Debug::{to_repr}

///|
pub extend WireIri with Show::{output}

///|
pub extend WireIri with ToJson::{to_json}

///|
pub extend WireIri with @json.FromJson::{from_json}

///|
pub extend WireScoreFloor with Eq::{not_equal, equal}

///|
pub extend WireScoreFloor with Compare::{compare, op_lt, op_le, op_gt, op_ge}

///|
pub extend WireScoreFloor with Hash::{hash, hash_combine}

///|
pub extend WireScoreFloor with @debug.Debug::{to_repr}

///|
pub extend WireScoreFloor with ToJson::{to_json}

///|
pub extend WireScoreFloor with @json.FromJson::{from_json}

///|
pub extend WireWorkflowLayer with Eq::{not_equal, equal}

///|
pub extend WireWorkflowLayer with @debug.Debug::{to_repr}

///|
pub extend WireWorkflowLayer with ToJson::{to_json}

///|
pub extend WireWorkflowLayer with @json.FromJson::{from_json}

///|
pub extend WireWorkflowSource with Eq::{not_equal, equal}

///|
pub extend WireWorkflowSource with @debug.Debug::{to_repr}

///|
pub extend WireWorkflowSource with ToJson::{to_json}

///|
pub extend WireWorkflowSource with @json.FromJson::{from_json}

///|
pub extend WireWorkflowChange with Eq::{not_equal, equal}

///|
pub extend WireWorkflowChange with @debug.Debug::{to_repr}

///|
pub extend WireWorkflowChange with ToJson::{to_json}

///|
pub extend WireWorkflowChange with @json.FromJson::{from_json}

///|
pub extend WireWorkflowRefusal with Eq::{not_equal, equal}

///|
pub extend WireWorkflowRefusal with @debug.Debug::{to_repr}

///|
pub extend WireWorkflowRefusal with ToJson::{to_json}

///|
pub extend WireWorkflowRefusal with @json.FromJson::{from_json}

///|
pub extend WireWorkflowNotApplied with Eq::{not_equal, equal}

///|
pub extend WireWorkflowNotApplied with @debug.Debug::{to_repr}

///|
pub extend WireWorkflowNotApplied with ToJson::{to_json}

///|
pub extend WireWorkflowNotApplied with @json.FromJson::{from_json}

///|
pub extend WireWorkflowResult with Eq::{not_equal, equal}

///|
pub extend WireWorkflowResult with @debug.Debug::{to_repr}

///|
pub extend WireWorkflowResult with ToJson::{to_json}

///|
pub extend WireWorkflowResult with @json.FromJson::{from_json}

///|
pub extend WireWorkflowStep with Eq::{not_equal, equal}

///|
pub extend WireWorkflowStep with @debug.Debug::{to_repr}

///|
pub extend WireWorkflowStep with ToJson::{to_json}

///|
pub extend WireWorkflowStep with @json.FromJson::{from_json}

///|
pub extend WireArtifactKind with Eq::{not_equal, equal}

///|
pub extend WireArtifactKind with @debug.Debug::{to_repr}

///|
pub extend WireArtifactKind with ToJson::{to_json}

///|
pub extend WireArtifactKind with @json.FromJson::{from_json}

///|
pub extend WireContractEntry with Eq::{not_equal, equal}

///|
pub extend WireContractEntry with @debug.Debug::{to_repr}

///|
pub extend WireContractEntry with ToJson::{to_json}

///|
pub extend WireContractEntry with @json.FromJson::{from_json}

///|
pub extend WireWorkflowStage with Eq::{not_equal, equal}

///|
pub extend WireWorkflowStage with @debug.Debug::{to_repr}

///|
pub extend WireWorkflowStage with ToJson::{to_json}

///|
pub extend WireWorkflowStage with @json.FromJson::{from_json}

///|
pub extend WireEffectiveFloor with Eq::{not_equal, equal}

///|
pub extend WireEffectiveFloor with @debug.Debug::{to_repr}

///|
pub extend WireEffectiveFloor with ToJson::{to_json}

///|
pub extend WireEffectiveFloor with @json.FromJson::{from_json}

///|
pub extend WireStageTransition with Eq::{not_equal, equal}

///|
pub extend WireStageTransition with @debug.Debug::{to_repr}

///|
pub extend WireStageTransition with ToJson::{to_json}

///|
pub extend WireStageTransition with @json.FromJson::{from_json}

///|
pub extend WireWorkflowGate with Eq::{not_equal, equal}

///|
pub extend WireWorkflowGate with @debug.Debug::{to_repr}

///|
pub extend WireWorkflowGate with ToJson::{to_json}

///|
pub extend WireWorkflowGate with @json.FromJson::{from_json}

///|
pub extend WireWorkflowProblemCode with Eq::{not_equal, equal}

///|
pub extend WireWorkflowProblemCode with @debug.Debug::{to_repr}

///|
pub extend WireWorkflowProblemCode with ToJson::{to_json}

///|
pub extend WireWorkflowProblemCode with @json.FromJson::{from_json}

///|
pub extend WireWorkflowProblem with Eq::{not_equal, equal}

///|
pub extend WireWorkflowProblem with @debug.Debug::{to_repr}

///|
pub extend WireWorkflowProblem with ToJson::{to_json}

///|
pub extend WireWorkflowProblem with @json.FromJson::{from_json}

///|
pub extend WireEffectiveWorkflow with Eq::{not_equal, equal}

///|
pub extend WireEffectiveWorkflow with @debug.Debug::{to_repr}

///|
pub extend WireEffectiveWorkflow with ToJson::{to_json}

///|
pub extend WireEffectiveWorkflow with @json.FromJson::{from_json}

///|
pub extend WireStatusDetail with Eq::{not_equal, equal}

///|
pub extend WireStatusDetail with @debug.Debug::{to_repr}

///|
pub extend WireStatusDetail with ToJson::{to_json}

///|
pub extend WireStatusDetail with @json.FromJson::{from_json}

///|
pub extend WireContractArtifact with Eq::{not_equal, equal}

///|
pub extend WireContractArtifact with @debug.Debug::{to_repr}

///|
pub extend WireContractArtifact with ToJson::{to_json}

///|
pub extend WireContractArtifact with @json.FromJson::{from_json}

///|
pub extend WireStatusEntry with Eq::{not_equal, equal}

///|
pub extend WireStatusEntry with @debug.Debug::{to_repr}

///|
pub extend WireStatusEntry with ToJson::{to_json}

///|
pub extend WireStatusEntry with @json.FromJson::{from_json}

///|
pub extend WireItemContract with Eq::{not_equal, equal}

///|
pub extend WireItemContract with @debug.Debug::{to_repr}

///|
pub extend WireItemContract with ToJson::{to_json}

///|
pub extend WireItemContract with @json.FromJson::{from_json}

///|
pub extend WireContractStatus with Eq::{not_equal, equal}

///|
pub extend WireContractStatus with @debug.Debug::{to_repr}

///|
pub extend WireStepId with Eq::{not_equal, equal}

///|
pub extend WireStepId with Compare::{compare, op_lt, op_le, op_gt, op_ge}

///|
pub extend WireStepId with Hash::{hash, hash_combine}

///|
pub extend WireStepId with @debug.Debug::{to_repr}

///|
pub extend WireStepId with Show::{output}

///|
pub extend WireStepId with ToJson::{to_json}

///|
pub extend WireStepId with @json.FromJson::{from_json}

///|
pub extend WireGateId with Eq::{not_equal, equal}

///|
pub extend WireGateId with Compare::{compare, op_lt, op_le, op_gt, op_ge}

///|
pub extend WireGateId with Hash::{hash, hash_combine}

///|
pub extend WireGateId with @debug.Debug::{to_repr}

///|
pub extend WireGateId with Show::{output}

///|
pub extend WireGateId with ToJson::{to_json}

///|
pub extend WireGateId with @json.FromJson::{from_json}

///|
pub extend WireWorkflowRole with Eq::{not_equal, equal}

///|
pub extend WireWorkflowRole with @debug.Debug::{to_repr}

///|
pub extend WireWorkflowRole with ToJson::{to_json}

///|
pub extend WireWorkflowRole with @json.FromJson::{from_json}

///|
pub extend WireStageStep with Eq::{not_equal, equal}

///|
pub extend WireStageStep with @debug.Debug::{to_repr}

///|
pub extend WireStageStep with ToJson::{to_json}

///|
pub extend WireStageStep with @json.FromJson::{from_json}

///|
pub extend WireWorkflowChild with Eq::{not_equal, equal}

///|
pub extend WireWorkflowChild with @debug.Debug::{to_repr}

///|
pub extend WireWorkflowChild with ToJson::{to_json}

///|
pub extend WireWorkflowChild with @json.FromJson::{from_json}
