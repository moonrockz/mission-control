// The counterparts of a milestone: its equivalents on outside platforms, such as
// a GitHub milestone (`map-github-milestones`, design APP-1). No type here knows
// a platform. A platform gives its own word and its own reasons.

///|
/// The state of a counterpart on its platform. It never decides the state of the
/// milestone.
#derive(Eq, Debug)
pub(all) enum CounterpartState {
  Open
  Closed
}

///|
/// The text that a view shows.
pub fn CounterpartState::label(self : CounterpartState) -> String {
  match self {
    Open => "open"
    Closed => "closed"
  }
}

///|
pub impl ToJson for CounterpartState with fn to_json(self) {
  Json::string(self.label())
}

///|
pub impl @json.FromJson for CounterpartState with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [CounterpartState::Open, Closed][:],
    CounterpartState::label,
  )
}

///|
/// The totals that the platform gives for a counterpart.
#derive(Eq, Debug)
pub(all) struct CounterpartTotals {
  work_items : Int32
  /// The work items of `work_items` that are closed.
  closed_work_items : Int32
  pull_requests : Int32
  /// The pull requests of `pull_requests` that are merged.
  merged_pull_requests : Int32
}

///|
pub impl ToJson for CounterpartTotals with fn to_json(self) {
  Json::object({
    "work_items": ToJson::to_json(self.work_items),
    "closed_work_items": ToJson::to_json(self.closed_work_items),
    "pull_requests": ToJson::to_json(self.pull_requests),
    "merged_pull_requests": ToJson::to_json(self.merged_pull_requests),
  })
}

///|
pub impl @json.FromJson for CounterpartTotals with fn from_json(json, path) {
  {
    work_items: required_non_negative_int32(json, path, "work_items"),
    closed_work_items: required_non_negative_int32(
      json, path, "closed_work_items",
    ),
    pull_requests: required_non_negative_int32(json, path, "pull_requests"),
    merged_pull_requests: required_non_negative_int32(
      json, path, "merged_pull_requests",
    ),
  }
}

///|
/// What the latest read that worked says about a counterpart.
#derive(Eq, Debug)
pub(all) struct CounterpartFacts {
  title : String
  /// The current address, which can be different from the one in the document.
  address : String
  state : CounterpartState
  totals : CounterpartTotals
  read_at : UnixMillis
  /// Why the milestone counts none of its items, when it has too many.
  uncounted : String?
  /// Why a later read failed.
  problem : String?
}

///|
pub impl ToJson for CounterpartFacts with fn to_json(self) {
  let fields : Map[String, Json] = Map([
    ("title", Json::string(self.title)),
    ("address", Json::string(self.address)),
    ("state", self.state.to_json()),
    ("totals", self.totals.to_json()),
    ("read_at", self.read_at.to_json()),
  ])
  if self.uncounted is Some(reason) {
    fields["uncounted"] = Json::string(reason)
  }
  if self.problem is Some(reason) {
    fields["problem"] = Json::string(reason)
  }
  Json::object(fields)
}

///|
pub impl @json.FromJson for CounterpartFacts with fn from_json(json, path) {
  {
    title: required_field(json, path, "title"),
    address: required_field(json, path, "address"),
    state: required_field(json, path, "state"),
    totals: required_field(json, path, "totals"),
    read_at: required_field(json, path, "read_at"),
    uncounted: optional_field(json, path, "uncounted"),
    problem: optional_field(json, path, "problem"),
  }
}

///|
/// What the server knows about a counterpart. Only `Read` can add work to the
/// counts of the milestone.
#derive(Eq, Debug)
pub(all) enum CounterpartReading {
  Read(CounterpartFacts)
  /// No read worked. The text is the reason, for a person.
  NotRead(String)
  NotReadYet
  /// Mission Control has no reader for the platform of the address.
  NoReader
}

///|
pub impl ToJson for CounterpartReading with fn to_json(self) {
  match self {
    Read(facts) => union_variant("Read", facts.to_json())
    NotRead(reason) => union_variant("NotRead", Json::string(reason))
    NotReadYet => Json::string("NotReadYet")
    NoReader => Json::string("NoReader")
  }
}

///|
pub impl @json.FromJson for CounterpartReading with fn from_json(json, path) {
  match json {
    String("NotReadYet") => NotReadYet
    String("NoReader") => NoReader
    _ => {
      let (name, payload) = expect_union_object(json, path)
      let at = path.add_key(name)
      match name {
        "Read" => Read(@json.from_json(payload, path=at))
        "NotRead" => NotRead(@json.from_json(payload, path=at))
        other => raise at.error("\"\{other}\" is not a state of a counterpart")
      }
    }
  }
}

///|
/// One counterpart of a milestone.
#derive(Eq, Debug)
pub(all) struct PlanningCounterpart {
  /// The standard address for a known platform, otherwise the document text.
  address : String
  /// The word of the platform for its concept, such as `GitHub milestone`.
  /// Absent for a platform that Mission Control does not know.
  platform : String?
  reading : CounterpartReading
}

///|
/// The text that names the counterpart: its title, or its address when the title
/// is not known.
pub fn PlanningCounterpart::label(self : PlanningCounterpart) -> String {
  match self.reading {
    Read(facts) => facts.title
    _ => self.address
  }
}

///|
/// True when the counts of the milestone have the work of this counterpart.
pub fn PlanningCounterpart::is_counted(self : PlanningCounterpart) -> Bool {
  self.reading is Read({ uncounted: None, .. })
}

///|
/// What a person must know about the facts, or `None` when they are complete and
/// from the latest read. The view and the command show the same text.
pub fn PlanningCounterpart::notice(self : PlanningCounterpart) -> String? {
  match self.reading {
    Read({ uncounted, problem, read_at, .. }) => {
      let parts = [
        uncounted,
        problem.map(reason => {
          "\{reason} These facts are from the earlier read at \{read_at.iso8601()}."
        }),
      ].filter_map(part => part)
      if parts.is_empty() {
        None
      } else {
        Some(parts.join(" "))
      }
    }
    NotRead(reason) => Some("\{reason} Its work is not counted.")
    NotReadYet =>
      Some(
        "Mission Control did not read it since the server started, so its work is not counted.",
      )
    NoReader =>
      Some(
        "Mission Control cannot read this address, so it cannot count its work.",
      )
  }
}

///|
pub impl ToJson for PlanningCounterpart with fn to_json(self) {
  let fields : Map[String, Json] = Map([
    ("address", Json::string(self.address)),
    ("reading", self.reading.to_json()),
  ])
  if self.platform is Some(platform) {
    fields["platform"] = Json::string(platform)
  }
  Json::object(fields)
}

///|
pub impl @json.FromJson for PlanningCounterpart with fn from_json(json, path) {
  {
    address: required_field(json, path, "address"),
    platform: optional_field(json, path, "platform"),
    reading: required_field(json, path, "reading"),
  }
}

///|
/// Which counterparts a refresh reads.
#derive(Eq, Debug)
pub(all) enum CounterpartRefresh {
  /// Each one.
  Every
  /// Only the ones with no read in the last minute.
  Old
}

///|
/// The name in the data.
fn CounterpartRefresh::name(self : CounterpartRefresh) -> String {
  match self {
    Every => "Every"
    Old => "Old"
  }
}

///|
pub impl ToJson for CounterpartRefresh with fn to_json(self) {
  Json::string(self.name())
}

///|
pub impl @json.FromJson for CounterpartRefresh with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [CounterpartRefresh::Every, Old][:],
    CounterpartRefresh::name,
  )
}

///|
/// Request for `refresh_counterparts`.
#derive(Eq, Debug)
pub(all) struct RefreshCounterpartsRequest {
  workspace : WorkspaceRef
  which : CounterpartRefresh
}

///|
pub impl ToJson for RefreshCounterpartsRequest with fn to_json(self) {
  Json::object({
    "workspace": self.workspace.to_json(),
    "which": self.which.to_json(),
  })
}

///|
pub impl @json.FromJson for RefreshCounterpartsRequest with fn from_json(
  json,
  path,
) {
  {
    workspace: required_field(json, path, "workspace"),
    which: required_field(json, path, "which"),
  }
}

///|
/// Reply to `refresh_counterparts`. The facts are in the next reply to
/// `list_planning`, with the reason for each counterpart that has none.
#derive(Eq, Debug)
pub(all) enum CounterpartsRefreshed {
  Done
  /// The server cannot read the plan. The text is the reason.
  Unavailable(String)
}

///|
pub impl ToJson for CounterpartsRefreshed with fn to_json(self) {
  match self {
    Done => Json::string("Done")
    Unavailable(reason) => union_variant("Unavailable", Json::string(reason))
  }
}

///|
pub impl @json.FromJson for CounterpartsRefreshed with fn from_json(json, path) {
  if json is String("Done") {
    return Done
  }
  let (name, payload) = expect_union_object(json, path)
  guard name == "Unavailable" else {
    raise path.add_key(name).error("\"\{name}\" is not Done or Unavailable")
  }
  Unavailable(@json.from_json(payload, path=path.add_key(name)))
}

///|
/// One open counterpart that a platform offers.
#derive(Eq, Debug)
pub(all) struct CounterpartChoice {
  address : String
  title : String
  /// `YYYY-MM-DD`.
  due : String?
}

///|
pub impl ToJson for CounterpartChoice with fn to_json(self) {
  let fields : Map[String, Json] = Map([
    ("address", Json::string(self.address)),
    ("title", Json::string(self.title)),
  ])
  if self.due is Some(due) {
    fields["due"] = Json::string(due)
  }
  Json::object(fields)
}

///|
pub impl @json.FromJson for CounterpartChoice with fn from_json(json, path) {
  {
    address: required_field(json, path, "address"),
    title: required_field(json, path, "title"),
    due: optional_field(json, path, "due"),
  }
}

///|
/// What one platform offers for a project.
#derive(Eq, Debug)
pub(all) enum CounterpartOffer {
  /// `more` is true when the place has more open counterparts than the list.
  Offered(
    place~ : String,
    choices~ : ReadOnlyArray[CounterpartChoice],
    more~ : Bool,
  )
  /// The platform gives no list. The text is the reason.
  NotOffered(String)
}

///|
pub impl ToJson for CounterpartOffer with fn to_json(self) {
  match self {
    Offered(place~, choices~, more~) =>
      union_variant(
        "Offered",
        Json::object({
          "place": Json::string(place),
          "choices": ToJson::to_json(choices),
          "more": Json::boolean(more),
        }),
      )
    NotOffered(reason) => union_variant("NotOffered", Json::string(reason))
  }
}

///|
pub impl @json.FromJson for CounterpartOffer with fn from_json(json, path) {
  let (name, payload) = expect_union_object(json, path)
  let at = path.add_key(name)
  match name {
    "Offered" => {
      let choices : Array[CounterpartChoice] = required_field(
        payload, at, "choices",
      )
      Offered(
        place=required_field(payload, at, "place"),
        choices=ReadOnlyArray::from_array(choices),
        more=required_field(payload, at, "more"),
      )
    }
    "NotOffered" => NotOffered(@json.from_json(payload, path=at))
    other => raise at.error("\"\{other}\" is not Offered or NotOffered")
  }
}

///|
/// One platform with its offer.
#derive(Eq, Debug)
pub(all) struct CounterpartPlatform {
  /// The word of the platform for its concept, such as `GitHub milestone`.
  platform : String
  offer : CounterpartOffer
}

///|
pub impl ToJson for CounterpartPlatform with fn to_json(self) {
  Json::object({
    "platform": Json::string(self.platform),
    "offer": self.offer.to_json(),
  })
}

///|
pub impl @json.FromJson for CounterpartPlatform with fn from_json(json, path) {
  {
    platform: required_field(json, path, "platform"),
    offer: required_field(json, path, "offer"),
  }
}

///|
/// Request for `list_counterpart_choices`.
#derive(Eq, Debug)
pub(all) struct ListCounterpartChoicesRequest {
  workspace : WorkspaceRef
  /// A place of a platform, such as `<owner>/<name>` for GitHub. With none, each
  /// platform uses the place of the project.
  from : String?
}

///|
pub impl ToJson for ListCounterpartChoicesRequest with fn to_json(self) {
  let fields : Map[String, Json] = Map([("workspace", self.workspace.to_json())])
  if self.from is Some(place) {
    fields["from"] = Json::string(place)
  }
  Json::object(fields)
}

///|
pub impl @json.FromJson for ListCounterpartChoicesRequest with fn from_json(
  json,
  path,
) {
  {
    workspace: required_field(json, path, "workspace"),
    from: optional_field(json, path, "from"),
  }
}

///|
/// Reply to `list_counterpart_choices`.
#derive(Eq, Debug)
pub(all) enum CounterpartChoices {
  Platforms(ReadOnlyArray[CounterpartPlatform])
  Unavailable(String)
}

///|
pub impl ToJson for CounterpartChoices with fn to_json(self) {
  match self {
    Platforms(platforms) =>
      union_variant("Platforms", ToJson::to_json(platforms))
    Unavailable(reason) => union_variant("Unavailable", Json::string(reason))
  }
}

///|
pub impl @json.FromJson for CounterpartChoices with fn from_json(json, path) {
  let (name, payload) = expect_union_object(json, path)
  let at = path.add_key(name)
  match name {
    "Platforms" => {
      let platforms : Array[CounterpartPlatform] = @json.from_json(
        payload,
        path=at,
      )
      Platforms(ReadOnlyArray::from_array(platforms))
    }
    "Unavailable" => Unavailable(@json.from_json(payload, path=at))
    other => raise at.error("\"\{other}\" is not Platforms or Unavailable")
  }
}

///|
/// One change of the field `maps_to` of a milestone document.
#derive(Eq, Debug)
pub(all) struct MilestoneMappingRequest {
  workspace : WorkspaceRef
  /// The name of the milestone document, as the plan has it.
  milestone : String
  add : ReadOnlyArray[String]
  remove : ReadOnlyArray[String]
}

///|
pub impl ToJson for MilestoneMappingRequest with fn to_json(self) {
  Json::object({
    "workspace": self.workspace.to_json(),
    "milestone": Json::string(self.milestone),
    "add": ToJson::to_json(self.add),
    "remove": ToJson::to_json(self.remove),
  })
}

///|
pub impl @json.FromJson for MilestoneMappingRequest with fn from_json(
  json,
  path,
) {
  let add : Array[String] = required_field(json, path, "add")
  let remove : Array[String] = required_field(json, path, "remove")
  {
    workspace: required_field(json, path, "workspace"),
    milestone: required_field(json, path, "milestone"),
    add: ReadOnlyArray::from_array(add),
    remove: ReadOnlyArray::from_array(remove),
  }
}

///|
/// The result of the check of one new address on its platform.
#derive(Eq, Debug)
pub(all) enum CounterpartCheck {
  Found(title~ : String, state~ : CounterpartState)
  /// Nobody could check the address. The text is the reason. The change is
  /// still possible.
  NotChecked(String)
}

///|
pub impl ToJson for CounterpartCheck with fn to_json(self) {
  match self {
    Found(title~, state~) =>
      union_variant(
        "Found",
        Json::object({ "title": Json::string(title), "state": state.to_json() }),
      )
    NotChecked(reason) => union_variant("NotChecked", Json::string(reason))
  }
}

///|
pub impl @json.FromJson for CounterpartCheck with fn from_json(json, path) {
  let (name, payload) = expect_union_object(json, path)
  let at = path.add_key(name)
  match name {
    "Found" =>
      Found(
        title=required_field(payload, at, "title"),
        state=required_field(payload, at, "state"),
      )
    "NotChecked" => NotChecked(@json.from_json(payload, path=at))
    other => raise at.error("\"\{other}\" is not Found or NotChecked")
  }
}

///|
/// One new address of a preview.
#derive(Eq, Debug)
pub(all) struct CheckedCounterpart {
  /// The address as the document will have it.
  address : String
  platform : String?
  check : CounterpartCheck
}

///|
pub impl ToJson for CheckedCounterpart with fn to_json(self) {
  let fields : Map[String, Json] = Map([
    ("address", Json::string(self.address)),
    ("check", self.check.to_json()),
  ])
  if self.platform is Some(platform) {
    fields["platform"] = Json::string(platform)
  }
  Json::object(fields)
}

///|
pub impl @json.FromJson for CheckedCounterpart with fn from_json(json, path) {
  {
    address: required_field(json, path, "address"),
    platform: optional_field(json, path, "platform"),
    check: required_field(json, path, "check"),
  }
}

///|
/// The exact change that a save writes.
#derive(Eq, Debug)
pub(all) struct MilestoneMappingPreview {
  /// The file, as a path from the root of the workspace.
  file : String
  /// The text of the document that the change is for.
  fingerprint : String
  /// The lines of the field in the document now. Empty when it has none.
  before : ReadOnlyArray[String]
  /// The lines of the field after the change. Empty when the field goes away.
  after : ReadOnlyArray[String]
  added : ReadOnlyArray[CheckedCounterpart]
}

///|
pub impl ToJson for MilestoneMappingPreview with fn to_json(self) {
  Json::object({
    "file": Json::string(self.file),
    "fingerprint": Json::string(self.fingerprint),
    "before": ToJson::to_json(self.before),
    "after": ToJson::to_json(self.after),
    "added": ToJson::to_json(self.added),
  })
}

///|
pub impl @json.FromJson for MilestoneMappingPreview with fn from_json(
  json,
  path,
) {
  let before : Array[String] = required_field(json, path, "before")
  let after : Array[String] = required_field(json, path, "after")
  let added : Array[CheckedCounterpart] = required_field(json, path, "added")
  {
    file: required_field(json, path, "file"),
    fingerprint: required_field(json, path, "fingerprint"),
    before: ReadOnlyArray::from_array(before),
    after: ReadOnlyArray::from_array(after),
    added: ReadOnlyArray::from_array(added),
  }
}

///|
/// Reply to `preview_milestone_mapping`.
#derive(Eq, Debug)
pub(all) enum MilestoneMapping {
  Ready(MilestoneMappingPreview)
  /// The document already has the result of the change.
  Unchanged
  /// Mission Control cannot change the document. A person can add the lines.
  ReadOnly(reason~ : String, lines~ : ReadOnlyArray[String])
  Refused(String)
}

///|
pub impl ToJson for MilestoneMapping with fn to_json(self) {
  match self {
    Ready(preview) => union_variant("Ready", preview.to_json())
    Unchanged => Json::string("Unchanged")
    ReadOnly(reason~, lines~) =>
      union_variant(
        "ReadOnly",
        Json::object({
          "reason": Json::string(reason),
          "lines": ToJson::to_json(lines),
        }),
      )
    Refused(reason) => union_variant("Refused", Json::string(reason))
  }
}

///|
pub impl @json.FromJson for MilestoneMapping with fn from_json(json, path) {
  if json is String("Unchanged") {
    return Unchanged
  }
  let (name, payload) = expect_union_object(json, path)
  let at = path.add_key(name)
  match name {
    "Ready" => Ready(@json.from_json(payload, path=at))
    "ReadOnly" => {
      let lines : Array[String] = required_field(payload, at, "lines")
      ReadOnly(
        reason=required_field(payload, at, "reason"),
        lines=ReadOnlyArray::from_array(lines),
      )
    }
    "Refused" => Refused(@json.from_json(payload, path=at))
    other => raise at.error("\"\{other}\" is not a result of a preview")
  }
}

///|
/// Request for `save_milestone_mapping`: the change of a preview with the
/// fingerprint that the person saw.
#derive(Eq, Debug)
pub(all) struct SaveMilestoneMappingRequest {
  change : MilestoneMappingRequest
  expected_fingerprint : String
}

///|
pub impl ToJson for SaveMilestoneMappingRequest with fn to_json(self) {
  Json::object({
    "change": self.change.to_json(),
    "expected_fingerprint": Json::string(self.expected_fingerprint),
  })
}

///|
pub impl @json.FromJson for SaveMilestoneMappingRequest with fn from_json(
  json,
  path,
) {
  {
    change: required_field(json, path, "change"),
    expected_fingerprint: required_field(json, path, "expected_fingerprint"),
  }
}

///|
/// Reply to `save_milestone_mapping`.
#derive(Eq, Debug)
pub(all) enum MilestoneMappingSaved {
  /// The document has the change. The text is its file.
  Saved(String)
  /// Nothing was written. With `Ready`, the document changed after the preview
  /// and this is the new one.
  NotSaved(MilestoneMapping)
}

///|
pub impl ToJson for MilestoneMappingSaved with fn to_json(self) {
  match self {
    Saved(file) => union_variant("Saved", Json::string(file))
    NotSaved(reply) => union_variant("NotSaved", reply.to_json())
  }
}

///|
pub impl @json.FromJson for MilestoneMappingSaved with fn from_json(json, path) {
  let (name, payload) = expect_union_object(json, path)
  let at = path.add_key(name)
  match name {
    "Saved" => Saved(@json.from_json(payload, path=at))
    "NotSaved" => NotSaved(@json.from_json(payload, path=at))
    other => raise at.error("\"\{other}\" is not Saved or NotSaved")
  }
}

///|
/// Reads the counterparts of a workspace from their platforms. The facts are in
/// the next reply to `list_planning`.
pub let refresh_counterparts : @proton_contract.Command[
  RefreshCounterpartsRequest,
  CounterpartsRefreshed,
] = @proton_contract.command("refresh_counterparts")

///|
/// Gives the open counterparts that each platform offers for a project.
pub let list_counterpart_choices : @proton_contract.Command[
  ListCounterpartChoicesRequest,
  CounterpartChoices,
] = @proton_contract.command("list_counterpart_choices")

///|
/// Gives the exact change of a milestone document, and writes nothing.
pub let preview_milestone_mapping : @proton_contract.Command[
  MilestoneMappingRequest,
  MilestoneMapping,
] = @proton_contract.command("preview_milestone_mapping")

///|
/// Writes the change of a preview when the document is still the same.
pub let save_milestone_mapping : @proton_contract.Command[
  SaveMilestoneMappingRequest,
  MilestoneMappingSaved,
] = @proton_contract.command("save_milestone_mapping")

///|
pub extend CounterpartState with Eq::{equal, not_equal}

///|
pub extend CounterpartState with @debug.Debug::{to_repr}

///|
pub extend CounterpartState with ToJson::{to_json}

///|
pub extend CounterpartState with @json.FromJson::{from_json}

///|
pub extend CounterpartTotals with Eq::{equal, not_equal}

///|
pub extend CounterpartTotals with @debug.Debug::{to_repr}

///|
pub extend CounterpartTotals with ToJson::{to_json}

///|
pub extend CounterpartTotals with @json.FromJson::{from_json}

///|
pub extend CounterpartFacts with Eq::{equal, not_equal}

///|
pub extend CounterpartFacts with @debug.Debug::{to_repr}

///|
pub extend CounterpartFacts with ToJson::{to_json}

///|
pub extend CounterpartFacts with @json.FromJson::{from_json}

///|
pub extend CounterpartReading with Eq::{equal, not_equal}

///|
pub extend CounterpartReading with @debug.Debug::{to_repr}

///|
pub extend CounterpartReading with ToJson::{to_json}

///|
pub extend CounterpartReading with @json.FromJson::{from_json}

///|
pub extend PlanningCounterpart with Eq::{equal, not_equal}

///|
pub extend PlanningCounterpart with @debug.Debug::{to_repr}

///|
pub extend PlanningCounterpart with ToJson::{to_json}

///|
pub extend PlanningCounterpart with @json.FromJson::{from_json}

///|
pub extend CounterpartRefresh with Eq::{equal, not_equal}

///|
pub extend CounterpartRefresh with @debug.Debug::{to_repr}

///|
pub extend CounterpartRefresh with ToJson::{to_json}

///|
pub extend CounterpartRefresh with @json.FromJson::{from_json}

///|
pub extend RefreshCounterpartsRequest with Eq::{equal, not_equal}

///|
pub extend RefreshCounterpartsRequest with @debug.Debug::{to_repr}

///|
pub extend RefreshCounterpartsRequest with ToJson::{to_json}

///|
pub extend RefreshCounterpartsRequest with @json.FromJson::{from_json}

///|
pub extend CounterpartsRefreshed with Eq::{equal, not_equal}

///|
pub extend CounterpartsRefreshed with @debug.Debug::{to_repr}

///|
pub extend CounterpartsRefreshed with ToJson::{to_json}

///|
pub extend CounterpartsRefreshed with @json.FromJson::{from_json}

///|
pub extend CounterpartChoice with Eq::{equal, not_equal}

///|
pub extend CounterpartChoice with @debug.Debug::{to_repr}

///|
pub extend CounterpartChoice with ToJson::{to_json}

///|
pub extend CounterpartChoice with @json.FromJson::{from_json}

///|
pub extend CounterpartOffer with Eq::{equal, not_equal}

///|
pub extend CounterpartOffer with @debug.Debug::{to_repr}

///|
pub extend CounterpartOffer with ToJson::{to_json}

///|
pub extend CounterpartOffer with @json.FromJson::{from_json}

///|
pub extend CounterpartPlatform with Eq::{equal, not_equal}

///|
pub extend CounterpartPlatform with @debug.Debug::{to_repr}

///|
pub extend CounterpartPlatform with ToJson::{to_json}

///|
pub extend CounterpartPlatform with @json.FromJson::{from_json}

///|
pub extend ListCounterpartChoicesRequest with Eq::{equal, not_equal}

///|
pub extend ListCounterpartChoicesRequest with @debug.Debug::{to_repr}

///|
pub extend ListCounterpartChoicesRequest with ToJson::{to_json}

///|
pub extend ListCounterpartChoicesRequest with @json.FromJson::{from_json}

///|
pub extend CounterpartChoices with Eq::{equal, not_equal}

///|
pub extend CounterpartChoices with @debug.Debug::{to_repr}

///|
pub extend CounterpartChoices with ToJson::{to_json}

///|
pub extend CounterpartChoices with @json.FromJson::{from_json}

///|
pub extend MilestoneMappingRequest with Eq::{equal, not_equal}

///|
pub extend MilestoneMappingRequest with @debug.Debug::{to_repr}

///|
pub extend MilestoneMappingRequest with ToJson::{to_json}

///|
pub extend MilestoneMappingRequest with @json.FromJson::{from_json}

///|
pub extend CounterpartCheck with Eq::{equal, not_equal}

///|
pub extend CounterpartCheck with @debug.Debug::{to_repr}

///|
pub extend CounterpartCheck with ToJson::{to_json}

///|
pub extend CounterpartCheck with @json.FromJson::{from_json}

///|
pub extend CheckedCounterpart with Eq::{equal, not_equal}

///|
pub extend CheckedCounterpart with @debug.Debug::{to_repr}

///|
pub extend CheckedCounterpart with ToJson::{to_json}

///|
pub extend CheckedCounterpart with @json.FromJson::{from_json}

///|
pub extend MilestoneMappingPreview with Eq::{equal, not_equal}

///|
pub extend MilestoneMappingPreview with @debug.Debug::{to_repr}

///|
pub extend MilestoneMappingPreview with ToJson::{to_json}

///|
pub extend MilestoneMappingPreview with @json.FromJson::{from_json}

///|
pub extend MilestoneMapping with Eq::{equal, not_equal}

///|
pub extend MilestoneMapping with @debug.Debug::{to_repr}

///|
pub extend MilestoneMapping with ToJson::{to_json}

///|
pub extend MilestoneMapping with @json.FromJson::{from_json}

///|
pub extend SaveMilestoneMappingRequest with Eq::{equal, not_equal}

///|
pub extend SaveMilestoneMappingRequest with @debug.Debug::{to_repr}

///|
pub extend SaveMilestoneMappingRequest with ToJson::{to_json}

///|
pub extend SaveMilestoneMappingRequest with @json.FromJson::{from_json}

///|
pub extend MilestoneMappingSaved with Eq::{equal, not_equal}

///|
pub extend MilestoneMappingSaved with @debug.Debug::{to_repr}

///|
pub extend MilestoneMappingSaved with ToJson::{to_json}

///|
pub extend MilestoneMappingSaved with @json.FromJson::{from_json}
