///|
/// Wire DTO for the baseline of a requirements specification: `Proposed`
/// when a change proposes the specification, `Current` when it is accepted.
#derive(Eq, Debug)
pub(all) enum WireSpecificationBaseline {
  Proposed
  Current
}

///|
fn WireSpecificationBaseline::json_name(
  self : WireSpecificationBaseline,
) -> String {
  match self {
    Proposed => "Proposed"
    Current => "Current"
  }
}

///|
/// Human-readable display label of a baseline: `Proposed` or `Current`.
pub fn WireSpecificationBaseline::label(
  self : WireSpecificationBaseline,
) -> String {
  self.json_name()
}

///|
pub impl ToJson for WireSpecificationBaseline with fn to_json(self) {
  Json::string(self.json_name())
}

///|
pub impl @json.FromJson for WireSpecificationBaseline with fn from_json(
  json,
  path,
) {
  case_of_name(
    json,
    path,
    [Proposed, Current],
    WireSpecificationBaseline::json_name,
  )
}

///|
/// Wire DTO for the role of a document inside a reading packet. A
/// requirements specification holds its baseline.
#derive(Eq, Debug)
pub(all) enum WireArtifactRole {
  Proposal
  Design
  RequirementsSpecification(WireSpecificationBaseline)
  Tasks
  Custom(String)
}

///|
/// Human-readable display label of a wire artifact role. A requirements
/// specification has the label `Requirements specification` for each
/// baseline; `WireArtifactRole::baseline` gives the baseline.
pub fn WireArtifactRole::label(self : WireArtifactRole) -> String {
  match self {
    Proposal => "Proposal"
    Design => "Design"
    RequirementsSpecification(_) => "Requirements specification"
    Tasks => "Tasks"
    Custom(id) => id
  }
}

///|
/// The baseline of a requirements specification, and `None` for each other
/// role.
pub fn WireArtifactRole::baseline(
  self : WireArtifactRole,
) -> WireSpecificationBaseline? {
  match self {
    RequirementsSpecification(baseline) => Some(baseline)
    Proposal | Design | Tasks | Custom(_) => None
  }
}

///|
pub impl ToJson for WireArtifactRole with fn to_json(self) {
  match self {
    Proposal => Json::string("Proposal")
    Design => Json::string("Design")
    RequirementsSpecification(baseline) =>
      union_variant("RequirementsSpecification", baseline.to_json())
    Tasks => Json::string("Tasks")
    Custom(id) => union_variant("Custom", Json::string(id))
  }
}

///|
pub impl @json.FromJson for WireArtifactRole with fn from_json(json, path) {
  match json {
    String("Proposal") => Proposal
    String("Design") => Design
    String("Tasks") => Tasks
    String(other) =>
      raise path.error("\"\{other}\" is not one of: Proposal, Design, Tasks")
    Object(_) => {
      let (ctor, payload) = expect_union_object(json, path)
      let inner = path.add_key(ctor)
      match ctor {
        "RequirementsSpecification" =>
          RequirementsSpecification(@json.from_json(payload, path=inner))
        "Custom" => Custom(@json.from_json(payload, path=inner))
        other =>
          raise inner.error(
            "\"\{other}\" is not one of: RequirementsSpecification, Custom",
          )
      }
    }
    _ =>
      raise path.error("expected a WireArtifactRole string or wrapper object")
  }
}

///|
/// Wire DTO for the change that a document states for a requirement.
/// `Renamed` holds the earlier title of the requirement.
#derive(Eq, Debug)
pub(all) enum WireRequirementChange {
  Added
  Modified
  Removed
  Renamed(from~ : String)
}

///|
/// Human-readable display label of a requirement change, such as `Modified`.
pub fn WireRequirementChange::label(self : WireRequirementChange) -> String {
  match self {
    Added => "Added"
    Modified => "Modified"
    Removed => "Removed"
    Renamed(..) => "Renamed"
  }
}

///|
pub impl ToJson for WireRequirementChange with fn to_json(self) {
  match self {
    Added => Json::string("Added")
    Modified => Json::string("Modified")
    Removed => Json::string("Removed")
    Renamed(from~) =>
      union_variant("Renamed", Json::object({ "from": Json::string(from) }))
  }
}

///|
pub impl @json.FromJson for WireRequirementChange with fn from_json(json, path) {
  match json {
    String("Added") => Added
    String("Modified") => Modified
    String("Removed") => Removed
    String(other) =>
      raise path.error("\"\{other}\" is not one of: Added, Modified, Removed")
    Object(_) => {
      let (ctor, payload) = expect_union_object(json, path)
      let inner = path.add_key(ctor)
      match ctor {
        "Renamed" => Renamed(from=required_field(payload, inner, "from"))
        other => raise inner.error("\"\{other}\" is not Renamed")
      }
    }
    _ =>
      raise path.error(
        "expected a WireRequirementChange string or wrapper object",
      )
  }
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
/// Wire DTO for a single requirement. `change` is `None` when the document
/// states no change for the requirement; the JSON then has no member
/// `change`. A decode refuses the member `kind` of an earlier version,
/// because a reader that ignores it gives a requirement with no change.
#derive(Eq, Debug)
pub(all) struct WireRequirement {
  change : WireRequirementChange?
  title : String
  text : String
  scenarios : ReadOnlyArray[WireScenario]
}

///|
pub impl ToJson for WireRequirement with fn to_json(self) {
  let fields : Map[String, Json] = Map([])
  if self.change is Some(change) {
    fields["change"] = change.to_json()
  }
  fields["title"] = Json::string(self.title)
  fields["text"] = Json::string(self.text)
  fields["scenarios"] = Json::array(
    self.scenarios.iter().map(s => s.to_json()).collect(),
  )
  Json::object(fields)
}

///|
pub impl @json.FromJson for WireRequirement with fn from_json(json, path) {
  if json is Object(members) && members.contains("kind") {
    raise path
      .add_key("kind")
      .error(
        "the member `kind` is of an earlier version: use the member `change`",
      )
  }
  let scenarios : Array[WireScenario] = required_field(json, path, "scenarios")
  {
    change: optional_field(json, path, "change"),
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
/// The selected OpenSpec document owns this revision. The other design,
/// when present, is a related file and has no packet step.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct PacketReview {
  snapshot : String?
  media_type : String
  revision : String
  related_design : String?
}

///|
/// Wire DTO for one document inside a reading packet or the collection of the
/// current requirements specifications.
#derive(Eq, Debug)
pub(all) struct WirePacketDocument {
  review : PacketReview?
  step : Int32
  role : WireArtifactRole
  title : String
  path : String
  summary : String
  source_lines : ReadOnlyArray[String]
  requirements : ReadOnlyArray[WireRequirement]
  tasks : ReadOnlyArray[WireTaskItem]
}

///|
pub impl ToJson for WirePacketDocument with fn to_json(self) {
  let fields : Map[String, Json] = {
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
  }
  if self.review is Some(review) {
    fields["review"] = @json.to_json(review)
  }
  Json::object(fields)
}

///|
pub impl @json.FromJson for WirePacketDocument with fn from_json(json, path) {
  let source_lines : Array[String] = required_field(json, path, "source_lines")
  let requirements : Array[WireRequirement] = required_field(
    json, path, "requirements",
  )
  let tasks : Array[WireTaskItem] = required_field(json, path, "tasks")
  {
    review: optional_field(json, path, "review"),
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
pub extend WireSpecificationBaseline with Eq::{not_equal, equal}

///|
pub extend WireSpecificationBaseline with @debug.Debug::{to_repr}

///|
pub extend WireSpecificationBaseline with ToJson::{to_json}

///|
pub extend WireSpecificationBaseline with @json.FromJson::{from_json}

///|
pub extend WireRequirementChange with Eq::{not_equal, equal}

///|
pub extend WireRequirementChange with @debug.Debug::{to_repr}

///|
pub extend WireRequirementChange with ToJson::{to_json}

///|
pub extend WireRequirementChange with @json.FromJson::{from_json}

///|
pub extend WireScenario with Eq::{not_equal, equal}

///|
pub extend WireScenario with @debug.Debug::{to_repr}

///|
pub extend WireScenario with ToJson::{to_json}

///|
pub extend WireScenario with @json.FromJson::{from_json}

///|
pub extend WireRequirement with Eq::{not_equal, equal}

///|
pub extend WireRequirement with @debug.Debug::{to_repr}

///|
pub extend WireRequirement with ToJson::{to_json}

///|
pub extend WireRequirement with @json.FromJson::{from_json}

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
