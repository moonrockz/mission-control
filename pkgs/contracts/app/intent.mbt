///|
/// Wire DTO for the role of a document inside a reading packet.
#derive(Eq, Debug)
pub(all) enum WireArtifactRole {
  Proposal
  Design
  SpecDelta
  Tasks
  MainSpec
  Custom(String)
}

///|
/// Human-readable display label of a wire artifact role.
pub fn WireArtifactRole::label(self : WireArtifactRole) -> String {
  match self {
    Proposal => "Proposal"
    Design => "Design"
    SpecDelta => "Spec Delta"
    Tasks => "Tasks"
    MainSpec => "Main Spec"
    Custom(id) => id
  }
}

///|
pub impl ToJson for WireArtifactRole with fn to_json(self) {
  match self {
    Proposal => Json::string("Proposal")
    Design => Json::string("Design")
    SpecDelta => Json::string("SpecDelta")
    Tasks => Json::string("Tasks")
    MainSpec => Json::string("MainSpec")
    Custom(id) => union_variant("Custom", Json::string(id))
  }
}

///|
pub impl @json.FromJson for WireArtifactRole with fn from_json(json, path) {
  match json {
    String("Proposal") => Proposal
    String("Design") => Design
    String("SpecDelta") => SpecDelta
    String("Tasks") => Tasks
    String("MainSpec") => MainSpec
    String(other) =>
      raise path.error(
        "\"\{other}\" is not one of: Proposal, Design, SpecDelta, Tasks, MainSpec",
      )
    Object(_) => {
      let (ctor, payload) = expect_union_object(json, path)
      let inner = path.add_key(ctor)
      match ctor {
        "Custom" => Custom(@json.from_json(payload, path=inner))
        other => raise inner.error("\"\{other}\" is not Custom")
      }
    }
    _ =>
      raise path.error("expected a WireArtifactRole string or wrapper object")
  }
}

///|
/// Wire DTO for the requirement delta operation kind.
#derive(Eq, Debug)
pub(all) enum WireRequirementDeltaKind {
  Added
  Modified
  Removed
  Renamed
}

///|
fn WireRequirementDeltaKind::json_name(
  self : WireRequirementDeltaKind,
) -> String {
  match self {
    Added => "Added"
    Modified => "Modified"
    Removed => "Removed"
    Renamed => "Renamed"
  }
}

///|
pub impl ToJson for WireRequirementDeltaKind with fn to_json(self) {
  Json::string(self.json_name())
}

///|
pub impl @json.FromJson for WireRequirementDeltaKind with fn from_json(
  json,
  path,
) {
  case_of_name(
    json,
    path,
    [Added, Modified, Removed, Renamed],
    WireRequirementDeltaKind::json_name,
  )
}

///|
/// Wire DTO for a requirement scenario (`WHEN` / `THEN`).
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct WireScenario {
  title : String
  when_text : String
  then_text : String
}

///|
/// Wire DTO for a single requirement delta entry.
#derive(Eq, Debug)
pub(all) struct WireRequirementDelta {
  kind : WireRequirementDeltaKind
  title : String
  text : String
  scenarios : ReadOnlyArray[WireScenario]
}

///|
pub impl ToJson for WireRequirementDelta with fn to_json(self) {
  Json::object({
    "kind": self.kind.to_json(),
    "title": Json::string(self.title),
    "text": Json::string(self.text),
    "scenarios": Json::array(
      self.scenarios.iter().map(s => s.to_json()).collect(),
    ),
  })
}

///|
pub impl @json.FromJson for WireRequirementDelta with fn from_json(json, path) {
  let scenarios : Array[WireScenario] = required_field(json, path, "scenarios")
  {
    kind: required_field(json, path, "kind"),
    title: required_field(json, path, "title"),
    text: required_field(json, path, "text"),
    scenarios: ReadOnlyArray::from_array(scenarios),
  }
}

///|
/// Wire DTO for a single checklist task item.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct WireTaskItem {
  code : String
  label : String
  completed : Bool
}

///|
/// Wire DTO for computed task completion progress.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct WireTaskProgress {
  completed : Int32
  total : Int32
}

///|
/// Completion percentage (0 to 100) for a wire task progress value.
pub fn WireTaskProgress::percent(self : WireTaskProgress) -> Int32 {
  if self.total <= 0 {
    0
  } else {
    self.completed * 100 / self.total
  }
}

///|
/// Wire DTO for one document inside a reading packet or main spec collection.
#derive(Eq, Debug)
pub(all) struct WirePacketDocument {
  step : Int32
  role : WireArtifactRole
  title : String
  path : String
  summary : String
  source_lines : ReadOnlyArray[String]
  requirements : ReadOnlyArray[WireRequirementDelta]
  tasks : ReadOnlyArray[WireTaskItem]
}

///|
pub impl ToJson for WirePacketDocument with fn to_json(self) {
  Json::object({
    "step": @json.to_json(self.step),
    "role": self.role.to_json(),
    "title": Json::string(self.title),
    "path": Json::string(self.path),
    "summary": Json::string(self.summary),
    "source_lines": Json::array(
      self.source_lines.iter().map(l => Json::string(l)).collect(),
    ),
    "requirements": Json::array(
      self.requirements.iter().map(r => r.to_json()).collect(),
    ),
    "tasks": Json::array(self.tasks.iter().map(t => t.to_json()).collect()),
  })
}

///|
pub impl @json.FromJson for WirePacketDocument with fn from_json(json, path) {
  let source_lines : Array[String] = required_field(json, path, "source_lines")
  let requirements : Array[WireRequirementDelta] = required_field(
    json, path, "requirements",
  )
  let tasks : Array[WireTaskItem] = required_field(json, path, "tasks")
  {
    step: required_field(json, path, "step"),
    role: required_field(json, path, "role"),
    title: required_field(json, path, "title"),
    path: required_field(json, path, "path"),
    summary: required_field(json, path, "summary"),
    source_lines: ReadOnlyArray::from_array(source_lines),
    requirements: ReadOnlyArray::from_array(requirements),
    tasks: ReadOnlyArray::from_array(tasks),
  }
}

///|
/// Wire DTO for an ordered reading packet of documents.
#derive(Eq, Debug)
pub(all) struct WireReadingPacket {
  documents : ReadOnlyArray[WirePacketDocument]
}

///|
pub impl ToJson for WireReadingPacket with fn to_json(self) {
  Json::object({
    "documents": Json::array(
      self.documents.iter().map(d => d.to_json()).collect(),
    ),
  })
}

///|
pub impl @json.FromJson for WireReadingPacket with fn from_json(json, path) {
  let documents : Array[WirePacketDocument] = required_field(
    json, path, "documents",
  )
  { documents: ReadOnlyArray::from_array(documents), }
}

///|
/// Wire DTO for the lifecycle status of an intent item.
#derive(Eq, Debug)
pub(all) enum WireIntentStatus {
  Active
  ReadyToVerify
  Archived
  Blocked(String)
}

///|
pub impl ToJson for WireIntentStatus with fn to_json(self) {
  match self {
    Active => Json::string("Active")
    ReadyToVerify => Json::string("ReadyToVerify")
    Archived => Json::string("Archived")
    Blocked(reason) => union_variant("Blocked", Json::string(reason))
  }
}

///|
pub impl @json.FromJson for WireIntentStatus with fn from_json(json, path) {
  match json {
    String("Active") => Active
    String("ReadyToVerify") => ReadyToVerify
    String("Archived") => Archived
    String(other) =>
      raise path.error(
        "\"\{other}\" is not one of: Active, ReadyToVerify, Archived",
      )
    Object(_) => {
      let (ctor, payload) = expect_union_object(json, path)
      let inner = path.add_key(ctor)
      match ctor {
        "Blocked" => Blocked(@json.from_json(payload, path=inner))
        other => raise inner.error("\"\{other}\" is not Blocked")
      }
    }
    _ =>
      raise path.error("expected a WireIntentStatus string or wrapper object")
  }
}

///|
/// Wire DTO for a canonical intent item projected from a workspace adapter.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct WireIntentItem {
  id : String
  slug : String
  title : String
  adapter : AdapterId
  stage : String
  status : WireIntentStatus
  origin_path : String
  task_progress : WireTaskProgress
  packet : WireReadingPacket
}

///|
/// Wire DTO for an adapter projection diagnostic.
#derive(Eq, Debug, ToJson)
pub(all) struct WireIntentDiagnostic {
  kind : String
  path : String?
  message : String
}

///|
pub impl @json.FromJson for WireIntentDiagnostic with fn from_json(json, path) {
  {
    kind: required_field(json, path, "kind"),
    path: optional_field(json, path, "path"),
    message: required_field(json, path, "message"),
  }
}

///|
/// Wire reply to `list_workspace_intent`.
#derive(Eq, Debug)
pub(all) struct WorkspaceIntent {
  workspace : WorkspaceId
  items : ReadOnlyArray[WireIntentItem]
  specs : ReadOnlyArray[WirePacketDocument]
  diagnostics : ReadOnlyArray[WireIntentDiagnostic]
}

///|
pub impl ToJson for WorkspaceIntent with fn to_json(self) {
  Json::object({
    "workspace": self.workspace.to_json(),
    "items": Json::array(self.items.iter().map(i => i.to_json()).collect()),
    "specs": Json::array(self.specs.iter().map(s => s.to_json()).collect()),
    "diagnostics": Json::array(
      self.diagnostics.iter().map(d => d.to_json()).collect(),
    ),
  })
}

///|
pub impl @json.FromJson for WorkspaceIntent with fn from_json(json, path) {
  let items : Array[WireIntentItem] = required_field(json, path, "items")
  let specs : Array[WirePacketDocument] = required_field(json, path, "specs")
  let diagnostics : Array[WireIntentDiagnostic] = required_field(
    json, path, "diagnostics",
  )
  {
    workspace: required_field(json, path, "workspace"),
    items: ReadOnlyArray::from_array(items),
    specs: ReadOnlyArray::from_array(specs),
    diagnostics: ReadOnlyArray::from_array(diagnostics),
  }
}

///|
pub extend WireArtifactRole with Eq::{not_equal, equal}

///|
pub extend WireArtifactRole with @debug.Debug::{to_repr}

///|
pub extend WireArtifactRole with ToJson::{to_json}

///|
pub extend WireArtifactRole with @json.FromJson::{from_json}

///|
pub extend WireRequirementDeltaKind with Eq::{not_equal, equal}

///|
pub extend WireRequirementDeltaKind with @debug.Debug::{to_repr}

///|
pub extend WireRequirementDeltaKind with ToJson::{to_json}

///|
pub extend WireRequirementDeltaKind with @json.FromJson::{from_json}

///|
pub extend WireScenario with Eq::{not_equal, equal}

///|
pub extend WireScenario with @debug.Debug::{to_repr}

///|
pub extend WireScenario with ToJson::{to_json}

///|
pub extend WireScenario with @json.FromJson::{from_json}

///|
pub extend WireRequirementDelta with Eq::{not_equal, equal}

///|
pub extend WireRequirementDelta with @debug.Debug::{to_repr}

///|
pub extend WireRequirementDelta with ToJson::{to_json}

///|
pub extend WireRequirementDelta with @json.FromJson::{from_json}

///|
pub extend WireTaskItem with Eq::{not_equal, equal}

///|
pub extend WireTaskItem with @debug.Debug::{to_repr}

///|
pub extend WireTaskItem with ToJson::{to_json}

///|
pub extend WireTaskItem with @json.FromJson::{from_json}

///|
pub extend WireTaskProgress with Eq::{not_equal, equal}

///|
pub extend WireTaskProgress with @debug.Debug::{to_repr}

///|
pub extend WireTaskProgress with ToJson::{to_json}

///|
pub extend WireTaskProgress with @json.FromJson::{from_json}

///|
pub extend WirePacketDocument with Eq::{not_equal, equal}

///|
pub extend WirePacketDocument with @debug.Debug::{to_repr}

///|
pub extend WirePacketDocument with ToJson::{to_json}

///|
pub extend WirePacketDocument with @json.FromJson::{from_json}

///|
pub extend WireReadingPacket with Eq::{not_equal, equal}

///|
pub extend WireReadingPacket with @debug.Debug::{to_repr}

///|
pub extend WireReadingPacket with ToJson::{to_json}

///|
pub extend WireReadingPacket with @json.FromJson::{from_json}

///|
pub extend WireIntentStatus with Eq::{not_equal, equal}

///|
pub extend WireIntentStatus with @debug.Debug::{to_repr}

///|
pub extend WireIntentStatus with ToJson::{to_json}

///|
pub extend WireIntentStatus with @json.FromJson::{from_json}

///|
pub extend WireIntentItem with Eq::{not_equal, equal}

///|
pub extend WireIntentItem with @debug.Debug::{to_repr}

///|
pub extend WireIntentItem with ToJson::{to_json}

///|
pub extend WireIntentItem with @json.FromJson::{from_json}

///|
pub extend WireIntentDiagnostic with Eq::{not_equal, equal}

///|
pub extend WireIntentDiagnostic with @debug.Debug::{to_repr}

///|
pub extend WireIntentDiagnostic with ToJson::{to_json}

///|
pub extend WireIntentDiagnostic with @json.FromJson::{from_json}

///|
pub extend WorkspaceIntent with Eq::{not_equal, equal}

///|
pub extend WorkspaceIntent with @debug.Debug::{to_repr}

///|
pub extend WorkspaceIntent with ToJson::{to_json}

///|
pub extend WorkspaceIntent with @json.FromJson::{from_json}
