// The changes that the planning view makes to the workflow ledger
// (`add-planning-concepts`, design UI-2): the work that a person can link to a
// milestone, one change of its links, and its result. No request has the name of
// the person, because the server finds it.

///|
/// The largest number of links that one change adds and removes.
pub let max_milestone_work_changes : Int32 = 100

///|
/// One effort, work item or pull request that the project knows.
#derive(Eq, Debug)
pub(all) struct LinkCandidate {
  entity : WireLedgerEntityRef
  /// Absent for work that only a link names.
  title : String?
  /// The source of the work for a person, such as `GitHub issue`.
  source : String?
  url : String?
  /// The active links from this work to the milestone. With no link, the work
  /// does not contribute to it directly.
  links : ReadOnlyArray[WireLinkId]
  /// The other milestones to which the work contributes directly.
  other_milestones : ReadOnlyArray[WireMilestoneId]
}

///|
/// The text that names the work for a person.
pub fn LinkCandidate::label(self : LinkCandidate) -> String {
  if self.title is Some(title) {
    return title
  }
  match self.entity {
    Effort(effort_id~, ..) => effort_id.to_string()
    WorkItem(work_item_id~, ..) => work_item_id.to_string()
    PullRequest(repository~, number~, ..) =>
      "\{repository.to_string()}#\{number.to_int()}"
    entity => entity.display()
  }
}

///|
/// True when the work contributes directly to the milestone.
pub fn LinkCandidate::is_linked(self : LinkCandidate) -> Bool {
  !self.links.is_empty()
}

///|
pub impl ToJson for LinkCandidate with fn to_json(self) {
  let fields : Map[String, Json] = Map([
    ("entity", self.entity.to_json()),
    ("links", ToJson::to_json(self.links)),
    ("other_milestones", ToJson::to_json(self.other_milestones)),
  ])
  if self.title is Some(title) {
    fields["title"] = Json::string(title)
  }
  if self.source is Some(source) {
    fields["source"] = Json::string(source)
  }
  if self.url is Some(url) {
    fields["url"] = Json::string(url)
  }
  Json::object(fields)
}

///|
pub impl @json.FromJson for LinkCandidate with fn from_json(json, path) {
  let links : Array[WireLinkId] = required_field(json, path, "links")
  let others : Array[WireMilestoneId] = required_field(
    json, path, "other_milestones",
  )
  {
    entity: required_field(json, path, "entity"),
    title: optional_field(json, path, "title"),
    source: optional_field(json, path, "source"),
    url: optional_field(json, path, "url"),
    links: ReadOnlyArray::from_array(links),
    other_milestones: ReadOnlyArray::from_array(others),
  }
}

///|
/// Request for `read_milestone_work`.
#derive(Eq, Debug)
pub(all) struct ReadMilestoneWorkRequest {
  workspace : WorkspaceRef
  milestone_id : WireMilestoneId
}

///|
pub impl ToJson for ReadMilestoneWorkRequest with fn to_json(self) {
  Json::object({
    "workspace": self.workspace.to_json(),
    "milestone_id": self.milestone_id.to_json(),
  })
}

///|
pub impl @json.FromJson for ReadMilestoneWorkRequest with fn from_json(
  json,
  path,
) {
  {
    workspace: required_field(json, path, "workspace"),
    milestone_id: required_field(json, path, "milestone_id"),
  }
}

///|
/// The work that a person can link to one milestone.
#derive(Eq, Debug)
pub(all) struct MilestoneWork {
  milestone_id : WireMilestoneId
  /// The name that the ledger gets for a change from this view.
  recorded_as : String
  /// Each item one time: the efforts, then the work items, then the pull
  /// requests.
  candidates : ReadOnlyArray[LinkCandidate]
  /// The sources that the server cannot read, with the reason.
  missing : ReadOnlyArray[String]
}

///|
pub impl ToJson for MilestoneWork with fn to_json(self) {
  Json::object({
    "milestone_id": self.milestone_id.to_json(),
    "recorded_as": Json::string(self.recorded_as),
    "candidates": ToJson::to_json(self.candidates),
    "missing": ToJson::to_json(self.missing),
  })
}

///|
pub impl @json.FromJson for MilestoneWork with fn from_json(json, path) {
  let candidates : Array[LinkCandidate] = required_field(
    json, path, "candidates",
  )
  let missing : Array[String] = required_field(json, path, "missing")
  {
    milestone_id: required_field(json, path, "milestone_id"),
    recorded_as: required_field(json, path, "recorded_as"),
    candidates: ReadOnlyArray::from_array(candidates),
    missing: ReadOnlyArray::from_array(missing),
  }
}

///|
/// Reply to `read_milestone_work`.
#derive(Eq, Debug)
pub(all) enum MilestoneWorkReply {
  Ready(MilestoneWork)
  /// The server cannot read the ledger of the project. The text is the reason.
  Unavailable(String)
}

///|
pub impl ToJson for MilestoneWorkReply with fn to_json(self) {
  match self {
    Ready(work) => union_variant("Ready", work.to_json())
    Unavailable(reason) => union_variant("Unavailable", Json::string(reason))
  }
}

///|
pub impl @json.FromJson for MilestoneWorkReply with fn from_json(json, path) {
  let (name, payload) = expect_union_object(json, path)
  let at = path.add_key(name)
  match name {
    "Ready" => Ready(@json.from_json(payload, path=at))
    "Unavailable" => Unavailable(@json.from_json(payload, path=at))
    other => raise at.error("\"\{other}\" is not Ready or Unavailable")
  }
}

///|
/// Request for `change_milestone_work`. The server makes each part of the
/// change or no part of it.
#derive(Eq, Debug)
pub(all) struct ChangeMilestoneWorkRequest {
  workspace : WorkspaceRef
  milestone_id : WireMilestoneId
  /// The work that gets a link to the milestone.
  add : ReadOnlyArray[WireLedgerEntityRef]
  /// The links to remove. Each one must go to the milestone.
  remove : ReadOnlyArray[WireLinkId]
  /// The title of a campaign that the server registers and links.
  new_campaign : WireDiscoveryTitle?
  rationale : WireRationale
}

///|
/// The number of links that the request adds and removes.
pub fn ChangeMilestoneWorkRequest::size(
  self : ChangeMilestoneWorkRequest,
) -> Int32 {
  let campaign = if self.new_campaign is Some(_) { 1 } else { 0 }
  self.add.length() + self.remove.length() + campaign
}

///|
pub impl ToJson for ChangeMilestoneWorkRequest with fn to_json(self) {
  let fields : Map[String, Json] = Map([
    ("workspace", self.workspace.to_json()),
    ("milestone_id", self.milestone_id.to_json()),
    ("add", ToJson::to_json(self.add)),
    ("remove", ToJson::to_json(self.remove)),
    ("rationale", self.rationale.to_json()),
  ])
  if self.new_campaign is Some(title) {
    fields["new_campaign"] = title.to_json()
  }
  Json::object(fields)
}

///|
pub impl @json.FromJson for ChangeMilestoneWorkRequest with fn from_json(
  json,
  path,
) {
  let add : Array[WireLedgerEntityRef] = required_field(json, path, "add")
  let remove : Array[WireLinkId] = required_field(json, path, "remove")
  {
    workspace: required_field(json, path, "workspace"),
    milestone_id: required_field(json, path, "milestone_id"),
    add: ReadOnlyArray::from_array(add),
    remove: ReadOnlyArray::from_array(remove),
    new_campaign: optional_field(json, path, "new_campaign"),
    rationale: required_field(json, path, "rationale"),
  }
}

///|
/// A change that the ledger has. A request that removes `added` and adds
/// `removed` gives the links as they were before.
#derive(Eq, Debug)
pub(all) struct MilestoneWorkChange {
  added : ReadOnlyArray[WireLinkId]
  /// The work whose link the change removed, each item one time.
  removed : ReadOnlyArray[WireLedgerEntityRef]
}

///|
pub impl ToJson for MilestoneWorkChange with fn to_json(self) {
  Json::object({
    "added": ToJson::to_json(self.added),
    "removed": ToJson::to_json(self.removed),
  })
}

///|
pub impl @json.FromJson for MilestoneWorkChange with fn from_json(json, path) {
  let added : Array[WireLinkId] = required_field(json, path, "added")
  let removed : Array[WireLedgerEntityRef] = required_field(
    json, path, "removed",
  )
  {
    added: ReadOnlyArray::from_array(added),
    removed: ReadOnlyArray::from_array(removed),
  }
}

///|
/// Reply to `change_milestone_work`.
#derive(Eq, Debug)
pub(all) enum ChangeMilestoneWorkReply {
  Changed(MilestoneWorkChange)
  /// The ledger has no new record. The text is the reason.
  Refused(String)
}

///|
pub impl ToJson for ChangeMilestoneWorkReply with fn to_json(self) {
  match self {
    Changed(change) => union_variant("Changed", change.to_json())
    Refused(reason) => union_variant("Refused", Json::string(reason))
  }
}

///|
pub impl @json.FromJson for ChangeMilestoneWorkReply with fn from_json(
  json,
  path,
) {
  let (name, payload) = expect_union_object(json, path)
  let at = path.add_key(name)
  match name {
    "Changed" => Changed(@json.from_json(payload, path=at))
    "Refused" => Refused(@json.from_json(payload, path=at))
    other => raise at.error("\"\{other}\" is not Changed or Refused")
  }
}

///|
/// Request for `record_milestone_result`.
#derive(Eq, Debug)
pub(all) struct RecordMilestoneResultRequest {
  workspace : WorkspaceRef
  milestone_id : WireMilestoneId
  status : WireGoalOutcomeStatus
  /// How the person checked the conditions of the milestone.
  summary : WireRationale
}

///|
pub impl ToJson for RecordMilestoneResultRequest with fn to_json(self) {
  Json::object({
    "workspace": self.workspace.to_json(),
    "milestone_id": self.milestone_id.to_json(),
    "status": self.status.to_json(),
    "summary": self.summary.to_json(),
  })
}

///|
pub impl @json.FromJson for RecordMilestoneResultRequest with fn from_json(
  json,
  path,
) {
  {
    workspace: required_field(json, path, "workspace"),
    milestone_id: required_field(json, path, "milestone_id"),
    status: required_field(json, path, "status"),
    summary: required_field(json, path, "summary"),
  }
}

///|
/// Reply to `record_milestone_result`.
#derive(Eq, Debug)
pub(all) enum RecordMilestoneResultReply {
  Recorded(PlanningOutcome)
  /// The ledger has no new record. The text is the reason.
  Refused(String)
}

///|
pub impl ToJson for RecordMilestoneResultReply with fn to_json(self) {
  match self {
    Recorded(outcome) => union_variant("Recorded", outcome.to_json())
    Refused(reason) => union_variant("Refused", Json::string(reason))
  }
}

///|
pub impl @json.FromJson for RecordMilestoneResultReply with fn from_json(
  json,
  path,
) {
  let (name, payload) = expect_union_object(json, path)
  let at = path.add_key(name)
  match name {
    "Recorded" => Recorded(@json.from_json(payload, path=at))
    "Refused" => Refused(@json.from_json(payload, path=at))
    other => raise at.error("\"\{other}\" is not Recorded or Refused")
  }
}

///|
/// Gives the work that the project knows, for the links of one milestone.
pub let read_milestone_work : @proton_contract.Command[
  ReadMilestoneWorkRequest,
  MilestoneWorkReply,
] = @proton_contract.command("read_milestone_work")

///|
/// Adds and removes links of one milestone in the private ledger, in one step.
pub let change_milestone_work : @proton_contract.Command[
  ChangeMilestoneWorkRequest,
  ChangeMilestoneWorkReply,
] = @proton_contract.command("change_milestone_work")

///|
/// Records the result of one milestone in the private ledger.
pub let record_milestone_result : @proton_contract.Command[
  RecordMilestoneResultRequest,
  RecordMilestoneResultReply,
] = @proton_contract.command("record_milestone_result")

///|
/// One link that an agent suggests for a milestone. The server took the work from
/// its own list, so the agent cannot invent it. Only a person makes the link.
#derive(Eq, Debug)
pub(all) struct LinkSuggestion {
  work : LinkCandidate
  /// Why the work moves the milestone, in the words of the agent.
  reason : String
  /// What the agent looked at.
  sources : ReadOnlyArray[String]
}

///|
pub impl ToJson for LinkSuggestion with fn to_json(self) {
  Json::object({
    "work": self.work.to_json(),
    "reason": Json::string(self.reason),
    "sources": ToJson::to_json(self.sources),
  })
}

///|
pub impl @json.FromJson for LinkSuggestion with fn from_json(json, path) {
  let sources : Array[String] = required_field(json, path, "sources")
  {
    work: required_field(json, path, "work"),
    reason: required_field(json, path, "reason"),
    sources: ReadOnlyArray::from_array(sources),
  }
}

///|
/// The structured output of one turn of the action `link-work`.
#derive(Eq, Debug)
pub(all) struct LinkSuggestions {
  milestone_id : WireMilestoneId
  suggestions : ReadOnlyArray[LinkSuggestion]
  /// The number of suggestions that the server removed, because the work is not
  /// in its list or is linked already.
  removed : Int32
  /// True when the answer has suggestions that the server cannot read.
  unreadable : Bool
}

///|
pub impl ToJson for LinkSuggestions with fn to_json(self) {
  Json::object({
    "milestone_id": self.milestone_id.to_json(),
    "suggestions": ToJson::to_json(self.suggestions),
    "removed": ToJson::to_json(self.removed),
    "unreadable": Json::boolean(self.unreadable),
  })
}

///|
pub impl @json.FromJson for LinkSuggestions with fn from_json(json, path) {
  let suggestions : Array[LinkSuggestion] = required_field(
    json, path, "suggestions",
  )
  {
    milestone_id: required_field(json, path, "milestone_id"),
    suggestions: ReadOnlyArray::from_array(suggestions),
    removed: required_non_negative_int32(json, path, "removed"),
    unreadable: required_field(json, path, "unreadable"),
  }
}

///|
/// Divides an answer of the action `link-work` into the text for the person and
/// the content of its ```` ```links ```` blocks. A block without an end goes to
/// the end of the answer, so a view can use this function while the answer
/// arrives.
pub fn split_link_answer(answer : String) -> (String, ReadOnlyArray[String]) {
  let text : Array[String] = []
  let blocks : Array[String] = []
  let mut block : Array[String]? = None
  for line in answer.split("\n") {
    let trimmed = line.trim()
    match block {
      Some(lines) =>
        if trimmed == "```" {
          blocks.push(lines.join("\n"))
          block = None
        } else {
          lines.push(line.to_owned())
        }
      None =>
        if trimmed == "```links" {
          block = Some([])
        } else {
          text.push(line.to_owned())
        }
    }
  }
  if block is Some(lines) {
    blocks.push(lines.join("\n"))
  }
  (text.join("\n").trim().to_owned(), ReadOnlyArray::from_array(blocks))
}

///|
pub extend LinkCandidate with Eq::{equal, not_equal}

///|
pub extend LinkCandidate with @debug.Debug::{to_repr}

///|
pub extend LinkCandidate with ToJson::{to_json}

///|
pub extend LinkCandidate with @json.FromJson::{from_json}

///|
pub extend ReadMilestoneWorkRequest with Eq::{equal, not_equal}

///|
pub extend ReadMilestoneWorkRequest with @debug.Debug::{to_repr}

///|
pub extend ReadMilestoneWorkRequest with ToJson::{to_json}

///|
pub extend ReadMilestoneWorkRequest with @json.FromJson::{from_json}

///|
pub extend MilestoneWork with Eq::{equal, not_equal}

///|
pub extend MilestoneWork with @debug.Debug::{to_repr}

///|
pub extend MilestoneWork with ToJson::{to_json}

///|
pub extend MilestoneWork with @json.FromJson::{from_json}

///|
pub extend MilestoneWorkReply with Eq::{equal, not_equal}

///|
pub extend MilestoneWorkReply with @debug.Debug::{to_repr}

///|
pub extend MilestoneWorkReply with ToJson::{to_json}

///|
pub extend MilestoneWorkReply with @json.FromJson::{from_json}

///|
pub extend ChangeMilestoneWorkRequest with Eq::{equal, not_equal}

///|
pub extend ChangeMilestoneWorkRequest with @debug.Debug::{to_repr}

///|
pub extend ChangeMilestoneWorkRequest with ToJson::{to_json}

///|
pub extend ChangeMilestoneWorkRequest with @json.FromJson::{from_json}

///|
pub extend MilestoneWorkChange with Eq::{equal, not_equal}

///|
pub extend MilestoneWorkChange with @debug.Debug::{to_repr}

///|
pub extend MilestoneWorkChange with ToJson::{to_json}

///|
pub extend MilestoneWorkChange with @json.FromJson::{from_json}

///|
pub extend ChangeMilestoneWorkReply with Eq::{equal, not_equal}

///|
pub extend ChangeMilestoneWorkReply with @debug.Debug::{to_repr}

///|
pub extend ChangeMilestoneWorkReply with ToJson::{to_json}

///|
pub extend ChangeMilestoneWorkReply with @json.FromJson::{from_json}

///|
pub extend RecordMilestoneResultRequest with Eq::{equal, not_equal}

///|
pub extend RecordMilestoneResultRequest with @debug.Debug::{to_repr}

///|
pub extend RecordMilestoneResultRequest with ToJson::{to_json}

///|
pub extend RecordMilestoneResultRequest with @json.FromJson::{from_json}

///|
pub extend RecordMilestoneResultReply with Eq::{equal, not_equal}

///|
pub extend RecordMilestoneResultReply with @debug.Debug::{to_repr}

///|
pub extend RecordMilestoneResultReply with ToJson::{to_json}

///|
pub extend RecordMilestoneResultReply with @json.FromJson::{from_json}

///|
pub extend LinkSuggestion with Eq::{equal, not_equal}

///|
pub extend LinkSuggestion with @debug.Debug::{to_repr}

///|
pub extend LinkSuggestion with ToJson::{to_json}

///|
pub extend LinkSuggestion with @json.FromJson::{from_json}

///|
pub extend LinkSuggestions with Eq::{equal, not_equal}

///|
pub extend LinkSuggestions with @debug.Debug::{to_repr}

///|
pub extend LinkSuggestions with ToJson::{to_json}

///|
pub extend LinkSuggestions with @json.FromJson::{from_json}
