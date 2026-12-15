///|
/// Metadata from one GitHub Discussion. No conversation text.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct DiscussionSnapshot {
  url : String
  node_id : String
  title : String
  answered : Bool
}

///|
/// A work item has exactly one observed source.
#derive(Eq, Debug)
pub(all) enum WorkSource {
  Issue(IssueSnapshot)
  Discussion(DiscussionSnapshot)
  Actions(ActionSnapshot)
}

///|
pub impl ToJson for WorkSource with fn to_json(self) {
  match self {
    Issue(i) => { "Issue": i.to_json() }
    Discussion(d) => { "Discussion": d.to_json() }
    Actions(a) => { "Actions": ToJson::to_json(a) }
  }
}

///|
pub impl @json.FromJson for WorkSource with fn from_json(json, path) {
  guard json is Object(fields) && fields.length() == 1 else {
    raise path.error("Expected one work source.")
  }
  match json {
    { "Issue": i, .. } => Issue(@json.from_json(i, path~))
    { "Discussion": d, .. } => Discussion(@json.from_json(d, path~))
    { "Actions": a, .. } => Actions(@json.from_json(a, path~))
    _ => raise path.error("Unknown work source.")
  }
}

///|
/// The opaque provider ID stays stable across a repository rename.
pub fn WorkSource::node_id(self : WorkSource) -> String? {
  match self {
    Issue(i) => Some(i.node_id)
    Discussion(d) => Some(d.node_id)
    Actions(_) => None
  }
}

///|
/// Use the link from the observation selected for promotion.
pub fn WorkSource::url(self : WorkSource) -> String {
  match self {
    Issue(i) => i.url
    Discussion(d) => d.url
    Actions(a) => a.url
  }
}

///|
/// Proposed title before the maintainer edits it.
pub fn WorkSource::title(self : WorkSource) -> String {
  match self {
    Issue(i) => i.title
    Discussion(d) => d.title
    Actions(a) => a.name
  }
}

///|
/// Common view for the work commands. An inspection has no local ID.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct WorkView {
  id : WorkItemRef?
  source : WorkSource
  observed_at : UnixMillis
  promotion : PromotionView?
  delivery : DeliveryView?
}

///|
/// Project the original issue reply for older clients and JSONL.
pub fn WorkView::as_issue(self : WorkView) -> IntakeView? {
  guard self.source is Issue(issue) else { return None }
  Some({
    id: self.id,
    issue,
    observed_at: self.observed_at,
    promotion: self.promotion,
    delivery: self.delivery,
  })
}

///|
/// A refusal carries a user-facing recovery hint.
#derive(Eq, Debug)
pub(all) enum WorkReply {
  Items(Array[WorkView])
  Refused(String)
}

///|
/// Inspect a URL, preview promotion or read saved work.
pub let query_work : @proton_contract.Command[QueryIntake, WorkReply] = @proton_contract.command(
  "query_work",
)

///|
/// Track, promote or publish the selected work.
pub let change_work : @proton_contract.Command[ChangeIntake, WorkReply] = @proton_contract.command(
  "change_work",
)

///|
pub extend DiscussionSnapshot with Eq::{equal, not_equal}

///|
pub extend DiscussionSnapshot with @debug.Debug::{to_repr}

///|
pub extend DiscussionSnapshot with ToJson::{to_json}

///|
pub extend DiscussionSnapshot with @json.FromJson::{from_json}

///|
pub extend WorkSource with Eq::{equal, not_equal}

///|
pub extend WorkSource with @debug.Debug::{to_repr}

///|
pub extend WorkView with Eq::{equal, not_equal}

///|
pub extend WorkView with @debug.Debug::{to_repr}

///|
pub extend WorkView with ToJson::{to_json}

///|
pub extend WorkView with @json.FromJson::{from_json}

///|
pub extend WorkReply with Eq::{equal, not_equal}

///|
pub extend WorkReply with @debug.Debug::{to_repr}

///|
pub impl ToJson for WorkReply with fn to_json(self) {
  match self {
    Items(rows) => { "Items": ToJson::to_json(rows) }
    Refused(reason) => { "Refused": Json::string(reason) }
  }
}

///|
pub impl @json.FromJson for WorkReply with fn from_json(json, path) {
  guard json is Object(fields) && fields.length() == 1 else {
    raise path.error("Expected one work reply.")
  }
  match json {
    { "Items": rows, .. } => Items(@json.from_json(rows, path~))
    { "Refused": String(reason), .. } => Refused(reason)
    _ => raise path.error("Invalid work reply.")
  }
}

///|
/// Projects and Actions use lowercase SHA-256 references for confirmed selections.
pub fn is_work_reference(text : String) -> Bool {
  text.length() == 64 && text.iter().all(is_lower_hex)
}
