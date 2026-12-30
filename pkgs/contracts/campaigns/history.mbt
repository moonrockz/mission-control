// Typed Phase 2 contracts for `Delivery > Campaigns`:
// - D9 commit-pinned code locations (`CodeLocation`)
// - D11 HEAD-SHA-cached git-history indexer (`CampaignJournalEvent`, `SinceLastLookedDelta`, `CampaignHistoryIndex`)
// - D14 exported rank rubric (`RankRubric`)
// - D18 LiveRunService linkage & confirmed fix-run launch (`ItemLiveRunLink`, `FixRunLaunchRequest/Result`)
// - Honest time-in-state aging (`StaleLimits`, `ItemAging`) & full Commitments (`StalledPrRow`, `StuckClusterRow`)

///|
/// Commit-pinned source code location (D9) preventing deep-link line drift.
#derive(Eq, Debug)
pub(all) struct CodeLocation {
  file : String
  line : Int32
  commit : String
  repo : String
  url : String
}

///|
/// Exported rank rubric formula & weights (D14) powering honest "Why this rank?".
#derive(Eq, Debug)
pub(all) struct RankRubric {
  formula : String
  weights : Array[(String, String)]
}

///|
pub fn RankRubric::empty() -> RankRubric {
  { formula: "", weights: [], }
}

///|
/// Per-campaign stage stale limits in days (`campaign.yaml` with code defaults).
#derive(Eq, Debug)
pub(all) struct StaleLimits {
  needs_decision : Int32
  approved : Int32
  in_progress : Int32
  accepted_risk : Int32
  deferred : Int32
}

///|
pub fn StaleLimits::defaults() -> StaleLimits {
  {
    needs_decision: 7,
    approved: 14,
    in_progress: 14,
    accepted_risk: 30,
    deferred: 30,
  }
}

///|
pub fn StaleLimits::limit_for(self : StaleLimits, stage : String) -> Int32 {
  match stage {
    "needs_decision" => self.needs_decision
    "approved" => self.approved
    "in_progress" => self.in_progress
    "accepted_risk" => self.accepted_risk
    "deferred" => self.deferred
    _ => 0
  }
}

///|
/// Honest git-derived time-in-state and aging classification for one item.
/// Always carries an explicit `reason` string alongside `level` ("ok" | "amber" | "red")
/// so the UI never communicates staleness by color alone.
#derive(Eq, Debug)
pub(all) struct ItemAging {
  days_in_state : Int32
  since_date : String
  limit_days : Int32
  level : String
  reason : String
}

///|
/// Live workflow run linked to a campaign item via `LiveRunService` (D18).
#derive(Eq, Debug)
pub(all) struct ItemLiveRunLink {
  run_id : String
  workflow : String
  stage : String
  status : String
  branch : String
  open_blocked_count : Int32
  updated_at : String
}

///|
/// One reverse-chronological transition event derived from `git log -p -- items/`.
/// Redaction-safe: never embeds withheld titles for `redacted: true` items.
#derive(Eq, Debug)
pub(all) struct CampaignJournalEvent {
  commit_sha : String
  short_sha : String
  committed_at : String
  author : String
  item_id : String
  kind : String
  from_stage : String
  to_stage : String
  summary : String
  redacted : Bool
}

///|
/// Per-person "Since you last looked" delta summary anchored to cursor SHA
/// (stored outside git) with fallback toggle to "Since last export".
#derive(Eq, Debug)
pub(all) struct SinceLastLookedDelta {
  cursor_sha : String
  head_sha : String
  compare_mode : String
  new_items : Int32
  stage_transitions : Int32
  resurfaced_items : Int32
  triage_commits : Int32
  has_changes : Bool
}

///|
pub fn SinceLastLookedDelta::empty() -> SinceLastLookedDelta {
  {
    cursor_sha: "",
    head_sha: "",
    compare_mode: "cursor",
    new_items: 0,
    stage_transitions: 0,
    resurfaced_items: 0,
    triage_commits: 0,
    has_changes: false,
  }
}

///|
/// Stalled open PR row (7d+ idle) for the Commitments tab.
#derive(Eq, Debug)
pub(all) struct StalledPrRow {
  item_id : String
  title : String
  redacted : Bool
  pr_url : String
  days_idle : Int32
  owner : String
  pr_status : PrStatusSnapshot?
}

///|
/// "Where work is stuck" cluster grouped strictly by real `group` or `repo` field.
#derive(Eq, Debug)
pub(all) struct StuckClusterRow {
  bucket_kind : String
  bucket_name : String
  stale_count : Int32
  red_count : Int32
  amber_count : Int32
  item_ids : Array[String]
}

///|
/// Complete Phase 2 git-history index attached to `CampaignDetail`.
#derive(Eq, Debug)
pub(all) struct CampaignHistoryIndex {
  head_sha : String
  generated_at : String
  events : Array[CampaignJournalEvent]
  delta : SinceLastLookedDelta
  stale_limits : StaleLimits
  rank_rubric : RankRubric
  stalled_prs : Array[StalledPrRow]
  stuck_clusters : Array[StuckClusterRow]
}

///|
pub fn CampaignHistoryIndex::empty() -> CampaignHistoryIndex {
  {
    head_sha: "",
    generated_at: "",
    events: [],
    delta: SinceLastLookedDelta::empty(),
    stale_limits: StaleLimits::defaults(),
    rank_rubric: RankRubric::empty(),
    stalled_prs: [],
    stuck_clusters: [],
  }
}

///|
/// Request payload for `POST /api/campaigns/:id/cursor`.
#derive(Eq, Debug)
pub(all) struct CursorUpdateRequest {
  head_sha : String
  compare_mode : String
}

///|
/// Response payload for `POST /api/campaigns/:id/cursor`.
#derive(Eq, Debug)
pub(all) struct CursorUpdateResponse {
  ok : Bool
  cursor_sha : String
  compare_mode : String
  delta : SinceLastLookedDelta
}

///|
/// Request payload for `POST /api/campaigns/:id/items/:itemId/fix-run`.
#derive(Eq, Debug)
pub(all) struct FixRunLaunchRequest {
  confirmed : Bool
  workflow : String
}

///|
/// Response payload for `POST /api/campaigns/:id/items/:itemId/fix-run`.
#derive(Eq, Debug)
pub(all) struct FixRunLaunchResult {
  ok : Bool
  run_id : String
  workflow : String
  stage : String
  status : String
  error : String
}

// ---------------------------------------------------------------------------
// JSON codecs
// ---------------------------------------------------------------------------

///|
pub impl ToJson for CodeLocation with fn to_json(self) {
  Json::object({
    "file": Json::string(self.file),
    "line": @json.to_json(self.line),
    "commit": Json::string(self.commit),
    "repo": Json::string(self.repo),
    "url": Json::string(self.url),
  })
}

///|
pub impl @json.FromJson for CodeLocation with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for CodeLocation")
  }
  {
    file: json_str_field(obj, "file", ""),
    line: json_int_field(obj, "line", 0),
    commit: json_str_field(obj, "commit", ""),
    repo: json_str_field(obj, "repo", ""),
    url: json_str_field(obj, "url", ""),
  }
}

///|
pub impl ToJson for RankRubric with fn to_json(self) {
  let w_arr = self.weights
    .iter()
    .map(pair => {
      Json::object({
        "factor": Json::string(pair.0),
        "weight": Json::string(pair.1),
      })
    })
    .collect()
  Json::object({
    "formula": Json::string(self.formula),
    "weights": Json::array(w_arr),
  })
}

///|
pub impl @json.FromJson for RankRubric with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for RankRubric")
  }
  let weights : Array[(String, String)] = []
  if obj.get("weights") is Some(Array(arr)) {
    for el in arr {
      if el is Object(wobj) {
        let factor = json_str_field(wobj, "factor", "")
        let weight = json_str_field(wobj, "weight", "")
        if !factor.is_empty() {
          weights.push((factor, weight))
        }
      }
    }
  }
  { formula: json_str_field(obj, "formula", ""), weights, }
}

///|
pub impl ToJson for StaleLimits with fn to_json(self) {
  Json::object({
    "needs_decision": @json.to_json(self.needs_decision),
    "approved": @json.to_json(self.approved),
    "in_progress": @json.to_json(self.in_progress),
    "accepted_risk": @json.to_json(self.accepted_risk),
    "deferred": @json.to_json(self.deferred),
  })
}

///|
pub impl @json.FromJson for StaleLimits with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for StaleLimits")
  }
  let d = StaleLimits::defaults()
  {
    needs_decision: json_int_field(obj, "needs_decision", d.needs_decision),
    approved: json_int_field(obj, "approved", d.approved),
    in_progress: json_int_field(obj, "in_progress", d.in_progress),
    accepted_risk: json_int_field(obj, "accepted_risk", d.accepted_risk),
    deferred: json_int_field(obj, "deferred", d.deferred),
  }
}

///|
pub impl ToJson for ItemAging with fn to_json(self) {
  Json::object({
    "days_in_state": @json.to_json(self.days_in_state),
    "since_date": Json::string(self.since_date),
    "limit_days": @json.to_json(self.limit_days),
    "level": Json::string(self.level),
    "reason": Json::string(self.reason),
  })
}

///|
pub impl @json.FromJson for ItemAging with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for ItemAging")
  }
  {
    days_in_state: json_int_field(obj, "days_in_state", 0),
    since_date: json_str_field(obj, "since_date", ""),
    limit_days: json_int_field(obj, "limit_days", 0),
    level: json_str_field(obj, "level", "ok"),
    reason: json_str_field(obj, "reason", ""),
  }
}

///|
pub impl ToJson for ItemLiveRunLink with fn to_json(self) {
  Json::object({
    "run_id": Json::string(self.run_id),
    "workflow": Json::string(self.workflow),
    "stage": Json::string(self.stage),
    "status": Json::string(self.status),
    "branch": Json::string(self.branch),
    "open_blocked_count": @json.to_json(self.open_blocked_count),
    "updated_at": Json::string(self.updated_at),
  })
}

///|
pub impl @json.FromJson for ItemLiveRunLink with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for ItemLiveRunLink")
  }
  {
    run_id: json_str_field(obj, "run_id", ""),
    workflow: json_str_field(obj, "workflow", ""),
    stage: json_str_field(obj, "stage", ""),
    status: json_str_field(obj, "status", ""),
    branch: json_str_field(obj, "branch", ""),
    open_blocked_count: json_int_field(obj, "open_blocked_count", 0),
    updated_at: json_str_field(obj, "updated_at", ""),
  }
}

///|
pub impl ToJson for CampaignJournalEvent with fn to_json(self) {
  Json::object({
    "commit_sha": Json::string(self.commit_sha),
    "short_sha": Json::string(self.short_sha),
    "committed_at": Json::string(self.committed_at),
    "author": Json::string(self.author),
    "item_id": Json::string(self.item_id),
    "kind": Json::string(self.kind),
    "from_stage": Json::string(self.from_stage),
    "to_stage": Json::string(self.to_stage),
    "summary": Json::string(self.summary),
    "redacted": Json::boolean(self.redacted),
  })
}

///|
pub impl @json.FromJson for CampaignJournalEvent with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for CampaignJournalEvent")
  }
  {
    commit_sha: json_str_field(obj, "commit_sha", ""),
    short_sha: json_str_field(obj, "short_sha", ""),
    committed_at: json_str_field(obj, "committed_at", ""),
    author: json_str_field(obj, "author", ""),
    item_id: json_str_field(obj, "item_id", ""),
    kind: json_str_field(obj, "kind", "state_changed"),
    from_stage: json_str_field(obj, "from_stage", ""),
    to_stage: json_str_field(obj, "to_stage", ""),
    summary: json_str_field(obj, "summary", ""),
    redacted: json_bool_field(obj, "redacted", false),
  }
}

///|
pub impl ToJson for SinceLastLookedDelta with fn to_json(self) {
  Json::object({
    "cursor_sha": Json::string(self.cursor_sha),
    "head_sha": Json::string(self.head_sha),
    "compare_mode": Json::string(self.compare_mode),
    "new_items": @json.to_json(self.new_items),
    "stage_transitions": @json.to_json(self.stage_transitions),
    "resurfaced_items": @json.to_json(self.resurfaced_items),
    "triage_commits": @json.to_json(self.triage_commits),
    "has_changes": Json::boolean(self.has_changes),
  })
}

///|
pub impl @json.FromJson for SinceLastLookedDelta with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for SinceLastLookedDelta")
  }
  {
    cursor_sha: json_str_field(obj, "cursor_sha", ""),
    head_sha: json_str_field(obj, "head_sha", ""),
    compare_mode: json_str_field(obj, "compare_mode", "cursor"),
    new_items: json_int_field(obj, "new_items", 0),
    stage_transitions: json_int_field(obj, "stage_transitions", 0),
    resurfaced_items: json_int_field(obj, "resurfaced_items", 0),
    triage_commits: json_int_field(obj, "triage_commits", 0),
    has_changes: json_bool_field(obj, "has_changes", false),
  }
}

///|
pub impl ToJson for StalledPrRow with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("item_id", Json::string(self.item_id)),
    ("title", Json::string(self.title)),
    ("redacted", Json::boolean(self.redacted)),
    ("pr_url", Json::string(self.pr_url)),
    ("days_idle", @json.to_json(self.days_idle)),
    ("owner", Json::string(self.owner)),
  ])
  if self.pr_status is Some(ps) {
    obj["pr_status"] = ps.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for StalledPrRow with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for StalledPrRow")
  }
  let pr_status : PrStatusSnapshot? = match obj.get("pr_status") {
    Some(Null) | None => None
    Some(v) => Some(@json.from_json(v, path=path.add_key("pr_status")))
  }
  {
    item_id: json_str_field(obj, "item_id", ""),
    title: json_str_field(obj, "title", ""),
    redacted: json_bool_field(obj, "redacted", false),
    pr_url: json_str_field(obj, "pr_url", ""),
    days_idle: json_int_field(obj, "days_idle", 0),
    owner: json_str_field(obj, "owner", ""),
    pr_status,
  }
}

///|
pub impl ToJson for StuckClusterRow with fn to_json(self) {
  Json::object({
    "bucket_kind": Json::string(self.bucket_kind),
    "bucket_name": Json::string(self.bucket_name),
    "stale_count": @json.to_json(self.stale_count),
    "red_count": @json.to_json(self.red_count),
    "amber_count": @json.to_json(self.amber_count),
    "item_ids": Json::array(self.item_ids.iter().map(Json::string).collect()),
  })
}

///|
pub impl @json.FromJson for StuckClusterRow with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for StuckClusterRow")
  }
  let item_ids : Array[String] = match obj.get("item_ids") {
    Some(v) => @json.from_json(v, path=path.add_key("item_ids"))
    None => []
  }
  {
    bucket_kind: json_str_field(obj, "bucket_kind", "group"),
    bucket_name: json_str_field(obj, "bucket_name", ""),
    stale_count: json_int_field(obj, "stale_count", 0),
    red_count: json_int_field(obj, "red_count", 0),
    amber_count: json_int_field(obj, "amber_count", 0),
    item_ids,
  }
}

///|
pub impl ToJson for CampaignHistoryIndex with fn to_json(self) {
  Json::object({
    "head_sha": Json::string(self.head_sha),
    "generated_at": Json::string(self.generated_at),
    "events": Json::array(self.events.iter().map(e => e.to_json()).collect()),
    "delta": self.delta.to_json(),
    "stale_limits": self.stale_limits.to_json(),
    "rank_rubric": self.rank_rubric.to_json(),
    "stalled_prs": Json::array(
      self.stalled_prs.iter().map(r => r.to_json()).collect(),
    ),
    "stuck_clusters": Json::array(
      self.stuck_clusters.iter().map(c => c.to_json()).collect(),
    ),
  })
}

///|
pub impl @json.FromJson for CampaignHistoryIndex with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for CampaignHistoryIndex")
  }
  let events : Array[CampaignJournalEvent] = match obj.get("events") {
    Some(v) => @json.from_json(v, path=path.add_key("events"))
    None => []
  }
  let delta : SinceLastLookedDelta = match obj.get("delta") {
    Some(Null) | None => SinceLastLookedDelta::empty()
    Some(v) => @json.from_json(v, path=path.add_key("delta"))
  }
  let stale_limits : StaleLimits = match obj.get("stale_limits") {
    Some(Null) | None => StaleLimits::defaults()
    Some(v) => @json.from_json(v, path=path.add_key("stale_limits"))
  }
  let rank_rubric : RankRubric = match obj.get("rank_rubric") {
    Some(Null) | None => RankRubric::empty()
    Some(v) => @json.from_json(v, path=path.add_key("rank_rubric"))
  }
  let stalled_prs : Array[StalledPrRow] = match obj.get("stalled_prs") {
    Some(v) => @json.from_json(v, path=path.add_key("stalled_prs"))
    None => []
  }
  let stuck_clusters : Array[StuckClusterRow] = match
    obj.get("stuck_clusters") {
    Some(v) => @json.from_json(v, path=path.add_key("stuck_clusters"))
    None => []
  }
  {
    head_sha: json_str_field(obj, "head_sha", ""),
    generated_at: json_str_field(obj, "generated_at", ""),
    events,
    delta,
    stale_limits,
    rank_rubric,
    stalled_prs,
    stuck_clusters,
  }
}

///|
pub impl ToJson for CursorUpdateRequest with fn to_json(self) {
  Json::object({
    "head_sha": Json::string(self.head_sha),
    "compare_mode": Json::string(self.compare_mode),
  })
}

///|
pub impl @json.FromJson for CursorUpdateRequest with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for CursorUpdateRequest")
  }
  {
    head_sha: json_str_field(obj, "head_sha", ""),
    compare_mode: json_str_field(obj, "compare_mode", "cursor"),
  }
}

///|
pub impl ToJson for CursorUpdateResponse with fn to_json(self) {
  Json::object({
    "ok": Json::boolean(self.ok),
    "cursor_sha": Json::string(self.cursor_sha),
    "compare_mode": Json::string(self.compare_mode),
    "delta": self.delta.to_json(),
  })
}

///|
pub impl @json.FromJson for CursorUpdateResponse with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for CursorUpdateResponse")
  }
  let delta : SinceLastLookedDelta = match obj.get("delta") {
    Some(Null) | None => SinceLastLookedDelta::empty()
    Some(v) => @json.from_json(v, path=path.add_key("delta"))
  }
  {
    ok: json_bool_field(obj, "ok", false),
    cursor_sha: json_str_field(obj, "cursor_sha", ""),
    compare_mode: json_str_field(obj, "compare_mode", "cursor"),
    delta,
  }
}

///|
pub impl ToJson for FixRunLaunchRequest with fn to_json(self) {
  Json::object({
    "confirmed": Json::boolean(self.confirmed),
    "workflow": Json::string(self.workflow),
  })
}

///|
pub impl @json.FromJson for FixRunLaunchRequest with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for FixRunLaunchRequest")
  }
  {
    confirmed: json_bool_field(obj, "confirmed", false),
    workflow: json_str_field(obj, "workflow", ""),
  }
}

///|
pub impl ToJson for FixRunLaunchResult with fn to_json(self) {
  Json::object({
    "ok": Json::boolean(self.ok),
    "run_id": Json::string(self.run_id),
    "workflow": Json::string(self.workflow),
    "stage": Json::string(self.stage),
    "status": Json::string(self.status),
    "error": Json::string(self.error),
  })
}

///|
pub impl @json.FromJson for FixRunLaunchResult with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for FixRunLaunchResult")
  }
  {
    ok: json_bool_field(obj, "ok", false),
    run_id: json_str_field(obj, "run_id", ""),
    workflow: json_str_field(obj, "workflow", ""),
    stage: json_str_field(obj, "stage", ""),
    status: json_str_field(obj, "status", ""),
    error: json_str_field(obj, "error", ""),
  }
}

///|
pub extend CodeLocation with ToJson::{to_json}

///|
pub extend CodeLocation with @json.FromJson::{from_json}

///|
pub extend RankRubric with ToJson::{to_json}

///|
pub extend RankRubric with @json.FromJson::{from_json}

///|
pub extend StaleLimits with ToJson::{to_json}

///|
pub extend StaleLimits with @json.FromJson::{from_json}

///|
pub extend ItemAging with ToJson::{to_json}

///|
pub extend ItemAging with @json.FromJson::{from_json}

///|
pub extend ItemLiveRunLink with ToJson::{to_json}

///|
pub extend ItemLiveRunLink with @json.FromJson::{from_json}

///|
pub extend CampaignJournalEvent with ToJson::{to_json}

///|
pub extend CampaignJournalEvent with @json.FromJson::{from_json}

///|
pub extend SinceLastLookedDelta with ToJson::{to_json}

///|
pub extend SinceLastLookedDelta with @json.FromJson::{from_json}

///|
pub extend StalledPrRow with ToJson::{to_json}

///|
pub extend StalledPrRow with @json.FromJson::{from_json}

///|
pub extend StuckClusterRow with ToJson::{to_json}

///|
pub extend StuckClusterRow with @json.FromJson::{from_json}

///|
pub extend CampaignHistoryIndex with ToJson::{to_json}

///|
pub extend CampaignHistoryIndex with @json.FromJson::{from_json}

///|
pub extend CursorUpdateRequest with ToJson::{to_json}

///|
pub extend CursorUpdateRequest with @json.FromJson::{from_json}

///|
pub extend CursorUpdateResponse with ToJson::{to_json}

///|
pub extend CursorUpdateResponse with @json.FromJson::{from_json}

///|
pub extend FixRunLaunchRequest with ToJson::{to_json}

///|
pub extend FixRunLaunchRequest with @json.FromJson::{from_json}

///|
pub extend FixRunLaunchResult with ToJson::{to_json}

///|
pub extend FixRunLaunchResult with @json.FromJson::{from_json}
