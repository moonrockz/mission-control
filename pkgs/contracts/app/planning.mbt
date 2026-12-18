// The planning data of a workspace (`add-planning-concepts`): the roadmaps, the
// milestones and the workstreams of the documents, with the work and the result
// of the workflow ledger. The view and `planning list` show this one reply, so
// they cannot disagree.

///|
/// The built-in types of planning documents.
#derive(Eq, Debug)
pub(all) enum PlanningType {
  Roadmap
  Milestone
  Workstream
}

///|
/// The name of the type, as a document writes it.
pub fn PlanningType::label(self : PlanningType) -> String {
  match self {
    Roadmap => "Roadmap"
    Milestone => "Milestone"
    Workstream => "Workstream"
  }
}

///|
/// Each built-in type, in the order in which the views show them.
pub fn PlanningType::all() -> ReadOnlyArray[PlanningType] {
  [Roadmap, Milestone, Workstream]
}

///|
pub impl ToJson for PlanningType with fn to_json(self) {
  Json::string(self.label())
}

///|
pub impl @json.FromJson for PlanningType with fn from_json(json, path) {
  case_of_name(json, path, PlanningType::all()[:], PlanningType::label)
}

///|
/// A type that the workspace declares below a built-in planning type.
#derive(Eq, Debug)
pub(all) struct PlanningSubtype {
  declared : DeclaredType
  builtin : PlanningType
}

///|
pub impl ToJson for PlanningSubtype with fn to_json(self) {
  Json::object({
    "declared": self.declared.to_json(),
    "builtin": self.builtin.to_json(),
  })
}

///|
pub impl @json.FromJson for PlanningSubtype with fn from_json(json, path) {
  {
    declared: required_field(json, path, "declared"),
    builtin: required_field(json, path, "builtin"),
  }
}

///|
/// One planning document.
#derive(Eq, Debug)
pub(all) struct PlanningDocument {
  title : String
  /// The text that names the document in a message and in a link, such as
  /// `kb/plans:/beta.md`.
  name : String
  bundle_label : String
  document_path : String
  owner : String?
  /// The declared type of the document, when its type is not a built-in type.
  declared_type : DeclaredType?
}

///|
pub impl ToJson for PlanningDocument with fn to_json(self) {
  let fields : Map[String, Json] = Map([
    ("title", Json::string(self.title)),
    ("name", Json::string(self.name)),
    ("bundle_label", Json::string(self.bundle_label)),
    ("document_path", Json::string(self.document_path)),
  ])
  if self.owner is Some(owner) {
    fields["owner"] = Json::string(owner)
  }
  if self.declared_type is Some(declared) {
    fields["declared_type"] = declared.to_json()
  }
  Json::object(fields)
}

///|
pub impl @json.FromJson for PlanningDocument with fn from_json(json, path) {
  {
    title: required_field(json, path, "title"),
    name: required_field(json, path, "name"),
    bundle_label: required_field(json, path, "bundle_label"),
    document_path: required_field(json, path, "document_path"),
    owner: optional_field(json, path, "owner"),
    declared_type: optional_field(json, path, "declared_type"),
  }
}

///|
/// The document that a link of a planning document names.
#derive(Eq, Debug)
pub(all) struct PlanningTarget {
  title : String
  name : String
  bundle_label : String
  document_path : String
  archived : Bool
}

///|
pub impl ToJson for PlanningTarget with fn to_json(self) {
  Json::object({
    "title": Json::string(self.title),
    "name": Json::string(self.name),
    "bundle_label": Json::string(self.bundle_label),
    "document_path": Json::string(self.document_path),
    "archived": Json::boolean(self.archived),
  })
}

///|
pub impl @json.FromJson for PlanningTarget with fn from_json(json, path) {
  {
    title: required_field(json, path, "title"),
    name: required_field(json, path, "name"),
    bundle_label: required_field(json, path, "bundle_label"),
    document_path: required_field(json, path, "document_path"),
    archived: required_field(json, path, "archived"),
  }
}

///|
/// A link of a planning document. `target` is absent when the workspace has no
/// document of the correct type at the path.
#derive(Eq, Debug)
pub(all) struct PlanningLink {
  /// The path as the document has it.
  path : String
  target : PlanningTarget?
}

///|
/// The text that names the target for a person: its title, or the path when the
/// target is not there.
pub fn PlanningLink::label(self : PlanningLink) -> String {
  match self.target {
    Some(target) => target.title
    None => self.path
  }
}

///|
pub impl ToJson for PlanningLink with fn to_json(self) {
  let fields : Map[String, Json] = Map([("path", Json::string(self.path))])
  if self.target is Some(target) {
    fields["target"] = target.to_json()
  }
  Json::object(fields)
}

///|
pub impl @json.FromJson for PlanningLink with fn from_json(json, path) {
  {
    path: required_field(json, path, "path"),
    target: optional_field(json, path, "target"),
  }
}

///|
/// One milestone of a roadmap, with the opinion of that roadmap about it.
#derive(Eq, Debug)
pub(all) struct PlanningEntry {
  milestone : PlanningLink
  /// `high`, `medium`, `low` or a word of the team.
  confidence : String?
}

///|
pub impl ToJson for PlanningEntry with fn to_json(self) {
  let fields : Map[String, Json] = Map([("milestone", self.milestone.to_json())])
  if self.confidence is Some(confidence) {
    fields["confidence"] = Json::string(confidence)
  }
  Json::object(fields)
}

///|
pub impl @json.FromJson for PlanningEntry with fn from_json(json, path) {
  {
    milestone: required_field(json, path, "milestone"),
    confidence: optional_field(json, path, "confidence"),
  }
}

///|
/// One roadmap. The entries have the order of the document.
#derive(Eq, Debug)
pub(all) struct PlanningRoadmap {
  document : PlanningDocument
  entries : ReadOnlyArray[PlanningEntry]
}

///|
pub impl ToJson for PlanningRoadmap with fn to_json(self) {
  Json::object({
    "document": self.document.to_json(),
    "entries": ToJson::to_json(self.entries),
  })
}

///|
pub impl @json.FromJson for PlanningRoadmap with fn from_json(json, path) {
  let entries : Array[PlanningEntry] = required_field(json, path, "entries")
  {
    document: required_field(json, path, "document"),
    entries: ReadOnlyArray::from_array(entries),
  }
}

///|
/// One effort that contributes to a milestone or to a workstream.
#derive(Eq, Debug)
pub(all) struct PlanningEffort {
  id : WireEffortId
  kind : WireEffortKind
  /// The registered title. Absent for an effort that only a link names.
  title : String?
}

///|
pub impl ToJson for PlanningEffort with fn to_json(self) {
  let fields : Map[String, Json] = Map([
    ("id", self.id.to_json()),
    ("kind", self.kind.to_json()),
  ])
  if self.title is Some(title) {
    fields["title"] = Json::string(title)
  }
  Json::object(fields)
}

///|
pub impl @json.FromJson for PlanningEffort with fn from_json(json, path) {
  {
    id: required_field(json, path, "id"),
    kind: required_field(json, path, "kind"),
    title: optional_field(json, path, "title"),
  }
}

///|
/// The distinct work that contributes to one item. The ledger knows the work
/// that a person linked, so these are counts and not a progress.
#derive(Eq, Debug)
pub(all) struct PlanningWorkCounts {
  efforts : ReadOnlyArray[PlanningEffort]
  work_items : Int32
  pull_requests : Int32
  /// The pull requests of `pull_requests` that are merged.
  merged_pull_requests : Int32
}

///|
/// True when nothing contributes to the item.
pub fn PlanningWorkCounts::is_empty(self : PlanningWorkCounts) -> Bool {
  self.efforts.is_empty() && self.work_items == 0 && self.pull_requests == 0
}

///|
pub impl ToJson for PlanningWorkCounts with fn to_json(self) {
  Json::object({
    "efforts": ToJson::to_json(self.efforts),
    "work_items": ToJson::to_json(self.work_items),
    "pull_requests": ToJson::to_json(self.pull_requests),
    "merged_pull_requests": ToJson::to_json(self.merged_pull_requests),
  })
}

///|
pub impl @json.FromJson for PlanningWorkCounts with fn from_json(json, path) {
  let efforts : Array[PlanningEffort] = required_field(json, path, "efforts")
  {
    efforts: ReadOnlyArray::from_array(efforts),
    work_items: required_non_negative_int32(json, path, "work_items"),
    pull_requests: required_non_negative_int32(json, path, "pull_requests"),
    merged_pull_requests: required_non_negative_int32(
      json, path, "merged_pull_requests",
    ),
  }
}

///|
/// The work of one item, or the reason why it is not known. An unknown number
/// is never zero.
#derive(Eq, Debug)
pub(all) enum PlanningWork {
  Counted(PlanningWorkCounts)
  Unknown(String)
}

///|
pub impl ToJson for PlanningWork with fn to_json(self) {
  match self {
    Counted(counts) => union_variant("Counted", counts.to_json())
    Unknown(reason) => union_variant("Unknown", Json::string(reason))
  }
}

///|
pub impl @json.FromJson for PlanningWork with fn from_json(json, path) {
  let (name, payload) = expect_union_object(json, path)
  let at = path.add_key(name)
  match name {
    "Counted" => Counted(@json.from_json(payload, path=at))
    "Unknown" => Unknown(@json.from_json(payload, path=at))
    other => raise at.error("\"\{other}\" is not Counted or Unknown")
  }
}

///|
/// The latest valid outcome that a person recorded for a milestone.
#derive(Eq, Debug)
pub(all) struct PlanningOutcome {
  status : WireGoalOutcomeStatus
  /// The name that the ledger has for the person or the program.
  producer : String
  recorded_at : UnixMillis
  summary : String
}

///|
pub impl ToJson for PlanningOutcome with fn to_json(self) {
  Json::object({
    "status": self.status.to_json(),
    "producer": Json::string(self.producer),
    "recorded_at": self.recorded_at.to_json(),
    "summary": Json::string(self.summary),
  })
}

///|
pub impl @json.FromJson for PlanningOutcome with fn from_json(json, path) {
  {
    status: required_field(json, path, "status"),
    producer: required_field(json, path, "producer"),
    recorded_at: required_field(json, path, "recorded_at"),
    summary: required_field(json, path, "summary"),
  }
}

///|
/// The state of a milestone. Only a recorded outcome makes it `Reached`.
#derive(Eq, Debug)
pub(all) enum MilestoneStatus {
  Open
  /// The target date is in the past and the milestone is not reached.
  Overdue
  Reached
  /// The ledger cannot tell if the milestone is reached.
  Unknown
}

///|
/// The text that a view shows.
pub fn MilestoneStatus::label(self : MilestoneStatus) -> String {
  match self {
    Open => "open"
    Overdue => "overdue"
    Reached => "reached"
    Unknown => "unknown"
  }
}

///|
/// Each state.
pub fn MilestoneStatus::all() -> ReadOnlyArray[MilestoneStatus] {
  [Open, Overdue, Reached, Unknown]
}

///|
pub impl ToJson for MilestoneStatus with fn to_json(self) {
  Json::string(self.label())
}

///|
pub impl @json.FromJson for MilestoneStatus with fn from_json(json, path) {
  case_of_name(json, path, MilestoneStatus::all()[:], MilestoneStatus::label)
}

///|
/// One active milestone.
#derive(Eq, Debug)
pub(all) struct PlanningMilestone {
  /// Individual items when requested by Delivery.
  attached : ReadOnlyArray[AttachedWork]
  document : PlanningDocument
  /// The identifier that the ledger uses. Absent when the document has no valid
  /// one.
  id : String?
  /// `YYYY-MM-DD` or `YYYY-MM`.
  target : String?
  conditions : ReadOnlyArray[String]
  workstream : PlanningLink?
  products : ReadOnlyArray[PlanningLink]
  /// The names of the active roadmaps that have this milestone.
  roadmaps : ReadOnlyArray[String]
  status : MilestoneStatus
  outcome : PlanningOutcome?
  /// The distinct work of the ledger and of the counterparts.
  work : PlanningWork
  /// The equivalents on outside platforms, in the order of the document. Most
  /// milestones have none.
  counterparts : ReadOnlyArray[PlanningCounterpart]
}

///|
pub impl ToJson for PlanningMilestone with fn to_json(self) {
  let fields : Map[String, Json] = Map([
    ("document", self.document.to_json()),
    ("conditions", ToJson::to_json(self.conditions)),
    ("products", ToJson::to_json(self.products)),
    ("roadmaps", ToJson::to_json(self.roadmaps)),
    ("status", self.status.to_json()),
    ("work", self.work.to_json()),
  ])
  if self.id is Some(id) {
    fields["id"] = Json::string(id)
  }
  if self.target is Some(target) {
    fields["target"] = Json::string(target)
  }
  if self.workstream is Some(workstream) {
    fields["workstream"] = workstream.to_json()
  }
  if self.outcome is Some(outcome) {
    fields["outcome"] = outcome.to_json()
  }
  if !self.attached.is_empty() {
    fields["attached"] = ToJson::to_json(self.attached)
  }
  if !self.counterparts.is_empty() {
    fields["counterparts"] = ToJson::to_json(self.counterparts)
  }
  Json::object(fields)
}

///|
pub impl @json.FromJson for PlanningMilestone with fn from_json(json, path) {
  let conditions : Array[String] = required_field(json, path, "conditions")
  let products : Array[PlanningLink] = required_field(json, path, "products")
  let roadmaps : Array[String] = required_field(json, path, "roadmaps")
  let attached : Array[AttachedWork]? = optional_field(json, path, "attached")
  let counterparts : Array[PlanningCounterpart]? = optional_field(
    json, path, "counterparts",
  )
  {
    document: required_field(json, path, "document"),
    id: optional_field(json, path, "id"),
    target: optional_field(json, path, "target"),
    conditions: ReadOnlyArray::from_array(conditions),
    workstream: optional_field(json, path, "workstream"),
    products: ReadOnlyArray::from_array(products),
    roadmaps: ReadOnlyArray::from_array(roadmaps),
    status: required_field(json, path, "status"),
    outcome: optional_field(json, path, "outcome"),
    work: required_field(json, path, "work"),
    attached: ReadOnlyArray::from_array(attached.unwrap_or([])),
    counterparts: ReadOnlyArray::from_array(counterparts.unwrap_or([])),
  }
}

///|
/// One workstream: a document, an effort of the ledger, or both with the same
/// identifier.
#derive(Eq, Debug)
pub(all) struct PlanningWorkstream {
  /// The title of the document, or else the registered title of the effort.
  title : String
  id : String?
  /// Absent for a workstream that only the ledger has.
  document : PlanningDocument?
  /// The kind of the effort. Absent for a workstream that the ledger does not
  /// have.
  kind : WireEffortKind?
  work : PlanningWork
}

///|
/// The declared type of a workstream: the type of its document, or else the
/// declared kind of its effort.
pub fn PlanningWorkstream::declared_type(
  self : PlanningWorkstream,
) -> DeclaredType? {
  match (self.document, self.kind) {
    (Some(document), _) => document.declared_type
    (None, Some(Declared(kind))) =>
      Some({ iri: kind.iri(), label: kind.label(), })
    _ => None
  }
}

///|
pub impl ToJson for PlanningWorkstream with fn to_json(self) {
  let fields : Map[String, Json] = Map([
    ("title", Json::string(self.title)),
    ("work", self.work.to_json()),
  ])
  if self.id is Some(id) {
    fields["id"] = Json::string(id)
  }
  if self.document is Some(document) {
    fields["document"] = document.to_json()
  }
  if self.kind is Some(kind) {
    fields["kind"] = kind.to_json()
  }
  Json::object(fields)
}

///|
pub impl @json.FromJson for PlanningWorkstream with fn from_json(json, path) {
  {
    title: required_field(json, path, "title"),
    id: optional_field(json, path, "id"),
    document: optional_field(json, path, "document"),
    kind: optional_field(json, path, "kind"),
    work: required_field(json, path, "work"),
  }
}

///|
/// Why the server cannot read a scope of the ledger.
#derive(Eq, Debug)
pub(all) enum LedgerFault {
  /// A stored record is not correct or not complete.
  Damaged
  /// A newer version of Mission Control wrote a record. The records are good.
  NewerVersion
  /// The scope is not configured, or the server cannot open it.
  NotAvailable
}

///|
/// The name of the fault in the data.
pub fn LedgerFault::label(self : LedgerFault) -> String {
  match self {
    Damaged => "Damaged"
    NewerVersion => "NewerVersion"
    NotAvailable => "NotAvailable"
  }
}

///|
/// Each fault.
pub fn LedgerFault::all() -> ReadOnlyArray[LedgerFault] {
  [Damaged, NewerVersion, NotAvailable]
}

///|
pub impl ToJson for LedgerFault with fn to_json(self) {
  Json::string(self.label())
}

///|
pub impl @json.FromJson for LedgerFault with fn from_json(json, path) {
  case_of_name(json, path, LedgerFault::all()[:], LedgerFault::label)
}

///|
/// What the planning data knows from the selected scope of the ledger.
#derive(Eq, Debug)
pub(all) enum PlanningLedger {
  /// The records of the scope. `missing` has the records that the server cannot
  /// read. `shared_has_records` is true when the private scope is selected and
  /// empty, and the shared journal has records. `set_aside_records` and
  /// `set_aside_discoveries` count the damaged records and discoveries that a
  /// person set aside.
  Read(
    missing~ : ReadOnlyArray[String],
    shared_has_records~ : Bool,
    set_aside_records~ : Int32,
    set_aside_discoveries~ : Int32,
  )
  /// The server cannot read the scope. The reason is a text for a person.
  Unread(fault~ : LedgerFault, reason~ : String)
}

///|
pub impl ToJson for PlanningLedger with fn to_json(self) {
  match self {
    Read(
      missing~,
      shared_has_records~,
      set_aside_records~,
      set_aside_discoveries~,
    ) =>
      union_variant(
        "Read",
        Json::object({
          "missing": ToJson::to_json(missing),
          "shared_has_records": Json::boolean(shared_has_records),
          "set_aside_records": @json.to_json(set_aside_records),
          "set_aside_discoveries": @json.to_json(set_aside_discoveries),
        }),
      )
    Unread(fault~, reason~) =>
      union_variant(
        "Unread",
        Json::object({
          "fault": fault.to_json(),
          "reason": Json::string(reason),
        }),
      )
  }
}

///|
pub impl @json.FromJson for PlanningLedger with fn from_json(json, path) {
  let (name, payload) = expect_union_object(json, path)
  let at = path.add_key(name)
  match name {
    "Read" => {
      let missing : Array[String] = required_field(payload, at, "missing")
      let set_aside_records : Int32 = optional_field(
        payload, at, "set_aside_records",
      ).unwrap_or(0)
      guard set_aside_records >= 0 else {
        raise at
          .add_key("set_aside_records")
          .error("set_aside_records must not be negative")
      }
      let set_aside_discoveries : Int32 = optional_field(
        payload, at, "set_aside_discoveries",
      ).unwrap_or(0)
      guard set_aside_discoveries >= 0 else {
        raise at
          .add_key("set_aside_discoveries")
          .error("set_aside_discoveries must not be negative")
      }
      Read(
        missing=ReadOnlyArray::from_array(missing),
        shared_has_records=required_field(payload, at, "shared_has_records"),
        set_aside_records~,
        set_aside_discoveries~,
      )
    }
    "Unread" =>
      Unread(
        fault=required_field(payload, at, "fault"),
        reason=required_field(payload, at, "reason"),
      )
    other => raise at.error("\"\{other}\" is not Read or Unread")
  }
}

///|
/// Request for `list_planning`.
#derive(Eq, Debug)
pub(all) struct ListPlanningRequest {
  /// Include the individual contributors for the Delivery views.
  attached : Bool
  workspace : WorkspaceRef
  /// The scope of the ledger that gives the work and the results.
  scope : WireReportScope
}

///|
pub impl ToJson for ListPlanningRequest with fn to_json(self) {
  let fields = Map([
    ("workspace", self.workspace.to_json()),
    ("scope", self.scope.to_json()),
  ])
  if self.attached {
    fields["attached"] = Json::boolean(true)
  }
  Json::object(fields)
}

///|
pub impl @json.FromJson for ListPlanningRequest with fn from_json(json, path) {
  {
    attached: optional_field(json, path, "attached").unwrap_or(false),
    workspace: required_field(json, path, "workspace"),
    scope: optional_field(json, path, "scope").unwrap_or(Private),
  }
}

///|
/// The planning data of one workspace.
#derive(Eq, Debug)
pub(all) struct PlanningReport {
  workspace : WorkspaceRef
  scope : WireReportScope
  /// The current date of the server in UTC, as `YYYY-MM-DD`. `Overdue` is for
  /// this date.
  today : String
  ledger : PlanningLedger
  roadmaps : ReadOnlyArray[PlanningRoadmap]
  /// The milestones of the roadmaps in their order, then the other ones.
  milestones : ReadOnlyArray[PlanningMilestone]
  workstreams : ReadOnlyArray[PlanningWorkstream]
  /// The types that the workspace declares below a planning type.
  subtypes : ReadOnlyArray[PlanningSubtype]
  /// The sources of documents that the server cannot read.
  problems : ReadOnlyArray[String]
}

///|
/// The milestone that a link names, when it is active.
pub fn PlanningReport::milestone_of(
  self : PlanningReport,
  link : PlanningLink,
) -> PlanningMilestone? {
  guard link.target is Some(target) else { return None }
  self.milestones
  .iter()
  .find_first(milestone => milestone.document.name == target.name)
}

///|
pub impl ToJson for PlanningReport with fn to_json(self) {
  Json::object({
    "workspace": self.workspace.to_json(),
    "scope": self.scope.to_json(),
    "today": Json::string(self.today),
    "ledger": self.ledger.to_json(),
    "roadmaps": ToJson::to_json(self.roadmaps),
    "milestones": ToJson::to_json(self.milestones),
    "workstreams": ToJson::to_json(self.workstreams),
    "subtypes": ToJson::to_json(self.subtypes),
    "problems": ToJson::to_json(self.problems),
  })
}

///|
pub impl @json.FromJson for PlanningReport with fn from_json(json, path) {
  let roadmaps : Array[PlanningRoadmap] = required_field(json, path, "roadmaps")
  let milestones : Array[PlanningMilestone] = required_field(
    json, path, "milestones",
  )
  let workstreams : Array[PlanningWorkstream] = required_field(
    json, path, "workstreams",
  )
  let subtypes : Array[PlanningSubtype] = required_field(json, path, "subtypes")
  let problems : Array[String] = required_field(json, path, "problems")
  {
    workspace: required_field(json, path, "workspace"),
    scope: required_field(json, path, "scope"),
    today: required_field(json, path, "today"),
    ledger: required_field(json, path, "ledger"),
    roadmaps: ReadOnlyArray::from_array(roadmaps),
    milestones: ReadOnlyArray::from_array(milestones),
    workstreams: ReadOnlyArray::from_array(workstreams),
    subtypes: ReadOnlyArray::from_array(subtypes),
    problems: ReadOnlyArray::from_array(problems),
  }
}

///|
/// Reply to `list_planning`.
#derive(Eq, Debug)
pub(all) enum WorkspacePlanning {
  Available(PlanningReport)
  /// The server cannot read the workspace. The text is the reason.
  Unavailable(String)
}

///|
pub impl ToJson for WorkspacePlanning with fn to_json(self) {
  match self {
    Available(report) => union_variant("Available", report.to_json())
    Unavailable(reason) => union_variant("Unavailable", Json::string(reason))
  }
}

///|
pub impl @json.FromJson for WorkspacePlanning with fn from_json(json, path) {
  let (name, payload) = expect_union_object(json, path)
  let at = path.add_key(name)
  match name {
    "Available" => Available(@json.from_json(payload, path=at))
    "Unavailable" => Unavailable(@json.from_json(payload, path=at))
    other => raise at.error("\"\{other}\" is not Available or Unavailable")
  }
}

///|
/// Gives the roadmaps, the milestones and the workstreams of a workspace, with
/// the work and the results of one scope of the workflow ledger.
pub let list_planning : @proton_contract.Command[
  ListPlanningRequest,
  WorkspacePlanning,
] = @proton_contract.command("list_planning")

///|
pub extend PlanningType with Eq::{equal, not_equal}

///|
pub extend PlanningType with @debug.Debug::{to_repr}

///|
pub extend PlanningType with ToJson::{to_json}

///|
pub extend PlanningType with @json.FromJson::{from_json}

///|
pub extend PlanningSubtype with Eq::{equal, not_equal}

///|
pub extend PlanningSubtype with @debug.Debug::{to_repr}

///|
pub extend PlanningSubtype with ToJson::{to_json}

///|
pub extend PlanningSubtype with @json.FromJson::{from_json}

///|
pub extend PlanningDocument with Eq::{equal, not_equal}

///|
pub extend PlanningDocument with @debug.Debug::{to_repr}

///|
pub extend PlanningDocument with ToJson::{to_json}

///|
pub extend PlanningDocument with @json.FromJson::{from_json}

///|
pub extend PlanningTarget with Eq::{equal, not_equal}

///|
pub extend PlanningTarget with @debug.Debug::{to_repr}

///|
pub extend PlanningTarget with ToJson::{to_json}

///|
pub extend PlanningTarget with @json.FromJson::{from_json}

///|
pub extend PlanningLink with Eq::{equal, not_equal}

///|
pub extend PlanningLink with @debug.Debug::{to_repr}

///|
pub extend PlanningLink with ToJson::{to_json}

///|
pub extend PlanningLink with @json.FromJson::{from_json}

///|
pub extend PlanningEntry with Eq::{equal, not_equal}

///|
pub extend PlanningEntry with @debug.Debug::{to_repr}

///|
pub extend PlanningEntry with ToJson::{to_json}

///|
pub extend PlanningEntry with @json.FromJson::{from_json}

///|
pub extend PlanningRoadmap with Eq::{equal, not_equal}

///|
pub extend PlanningRoadmap with @debug.Debug::{to_repr}

///|
pub extend PlanningRoadmap with ToJson::{to_json}

///|
pub extend PlanningRoadmap with @json.FromJson::{from_json}

///|
pub extend PlanningEffort with Eq::{equal, not_equal}

///|
pub extend PlanningEffort with @debug.Debug::{to_repr}

///|
pub extend PlanningEffort with ToJson::{to_json}

///|
pub extend PlanningEffort with @json.FromJson::{from_json}

///|
pub extend PlanningWorkCounts with Eq::{equal, not_equal}

///|
pub extend PlanningWorkCounts with @debug.Debug::{to_repr}

///|
pub extend PlanningWorkCounts with ToJson::{to_json}

///|
pub extend PlanningWorkCounts with @json.FromJson::{from_json}

///|
pub extend PlanningWork with Eq::{equal, not_equal}

///|
pub extend PlanningWork with @debug.Debug::{to_repr}

///|
pub extend PlanningWork with ToJson::{to_json}

///|
pub extend PlanningWork with @json.FromJson::{from_json}

///|
pub extend PlanningOutcome with Eq::{equal, not_equal}

///|
pub extend PlanningOutcome with @debug.Debug::{to_repr}

///|
pub extend PlanningOutcome with ToJson::{to_json}

///|
pub extend PlanningOutcome with @json.FromJson::{from_json}

///|
pub extend MilestoneStatus with Eq::{equal, not_equal}

///|
pub extend MilestoneStatus with @debug.Debug::{to_repr}

///|
pub extend MilestoneStatus with ToJson::{to_json}

///|
pub extend MilestoneStatus with @json.FromJson::{from_json}

///|
pub extend PlanningMilestone with Eq::{equal, not_equal}

///|
pub extend PlanningMilestone with @debug.Debug::{to_repr}

///|
pub extend PlanningMilestone with ToJson::{to_json}

///|
pub extend PlanningMilestone with @json.FromJson::{from_json}

///|
pub extend PlanningWorkstream with Eq::{equal, not_equal}

///|
pub extend PlanningWorkstream with @debug.Debug::{to_repr}

///|
pub extend PlanningWorkstream with ToJson::{to_json}

///|
pub extend PlanningWorkstream with @json.FromJson::{from_json}

///|
pub extend LedgerFault with Eq::{equal, not_equal}

///|
pub extend LedgerFault with @debug.Debug::{to_repr}

///|
pub extend LedgerFault with ToJson::{to_json}

///|
pub extend LedgerFault with @json.FromJson::{from_json}

///|
pub extend PlanningLedger with Eq::{equal, not_equal}

///|
pub extend PlanningLedger with @debug.Debug::{to_repr}

///|
pub extend PlanningLedger with ToJson::{to_json}

///|
pub extend PlanningLedger with @json.FromJson::{from_json}

///|
pub extend ListPlanningRequest with Eq::{equal, not_equal}

///|
pub extend ListPlanningRequest with @debug.Debug::{to_repr}

///|
pub extend ListPlanningRequest with ToJson::{to_json}

///|
pub extend ListPlanningRequest with @json.FromJson::{from_json}

///|
pub extend PlanningReport with Eq::{equal, not_equal}

///|
pub extend PlanningReport with @debug.Debug::{to_repr}

///|
pub extend PlanningReport with ToJson::{to_json}

///|
pub extend PlanningReport with @json.FromJson::{from_json}

///|
pub extend WorkspacePlanning with Eq::{equal, not_equal}

///|
pub extend WorkspacePlanning with @debug.Debug::{to_repr}

///|
pub extend WorkspacePlanning with ToJson::{to_json}

///|
pub extend WorkspacePlanning with @json.FromJson::{from_json}
