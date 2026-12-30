// Typed `hunt-bundle.v1` DTOs, validation predicates, and ID-only git subject
// formatting for the isolated `Delivery > Campaigns` vertical slice.
//
// Zero upstream `WorkItem` or `JiraFixtureWorkSource` dependency: all items
// and inline rule findings flow through these contracts without top-20 or
// 50-finding truncation and without bogus "Jira" labels.

///|
/// Maximum number of times an `accepted_risk` decision may be extended before
/// the triager must run "Decide again".
pub let max_risk_extensions : Int32 = 2

///|
/// Projects all 13 canonical `hunt.state` values (plus human triage statuses)
/// into 7 display lanes without dropping unmapped states.
pub fn stage_of(raw_state : String) -> String {
  match raw_state.trim().to_lower() {
    "new"
    | "untriaged"
    | "needs_decision"
    | "needs-decision"
    | "open"
    | "reopened" => "needs_decision"
    "approved" | "triaged" | "queued" => "approved"
    "in_progress" | "in-progress" | "fix_open" | "pr_open" | "in_review" =>
      "in_progress"
    "accepted_risk" | "accepted-risk" => "accepted_risk"
    "deferred" | "snoozed" => "deferred"
    "resolved"
    | "verified"
    | "closed"
    | "rejected"
    | "duplicate"
    | "superseded" => "closed"
    _ => "unmapped"
  }
}

///|
/// Returns the human-readable lane label for a canonical stage key.
pub fn stage_label(stage : String) -> String {
  match stage {
    "needs_decision" => "Needs decision"
    "approved" => "Approved"
    "in_progress" => "In progress"
    "accepted_risk" => "Accepted risk"
    "deferred" => "Deferred"
    "closed" => "Closed"
    _ => "Unmapped"
  }
}

///|
/// Evidence snapshot recorded in `triage.decided_on` so rejected or deferred
/// items automatically resurface when later exports upgrade evidence.
#derive(Eq, Debug)
pub(all) struct EvidenceSnapshot {
  tier : String
  severity : String
  support_weight : Int32
}

///|
pub fn EvidenceSnapshot::empty() -> EvidenceSnapshot {
  { tier: "", severity: "", support_weight: 0, }
}

///|
fn tier_rank(tier : String) -> Int32 {
  match tier.trim().to_upper() {
    "CODE_VERIFIED" => 3
    "CONFIRMED" => 2
    "PLAUSIBLE" => 1
    _ => 0
  }
}

///|
fn severity_rank(severity : String) -> Int32 {
  match severity.trim().to_upper() {
    "CRITICAL" => 4
    "MAJOR" | "HIGH" => 3
    "MINOR" | "MEDIUM" => 2
    "LOW" | "INFO" => 1
    _ => 0
  }
}

///|
/// True when current item evidence has strictly upgraded compared to the
/// snapshot recorded when the previous decision was made.
pub fn EvidenceSnapshot::is_upgraded_by(
  self : EvidenceSnapshot,
  tier : String,
  severity : String,
  support_weight : Int32,
) -> Bool {
  tier_rank(tier) > tier_rank(self.tier) ||
  severity_rank(severity) > severity_rank(self.severity) ||
  support_weight > self.support_weight
}

///|
/// Human-owned `triage:` frontmatter state. Never overwrites exporter-owned
/// `hunt:` fields (such as `hunt.merged_into`).
#derive(Eq, Debug)
pub(all) struct TriageState {
  status : String
  owner : String
  jira_key : String
  duplicate_of : String
  reason : String
  expires_on : String
  extended_count : Int32
  decided_on : EvidenceSnapshot?
  verification : VerificationAttestation?
}

///|
pub fn TriageState::empty() -> TriageState {
  {
    status: "",
    owner: "",
    jira_key: "",
    duplicate_of: "",
    reason: "",
    expires_on: "",
    extended_count: 0,
    decided_on: None,
    verification: None,
  }
}

///|
/// Inline hardening or policy rule finding attached directly to an item.
/// Never subject to Mission Control's core 50-finding truncation cap.
#derive(Eq, Debug)
pub(all) struct RuleFinding {
  rule_id : String
  severity : String
  message : String
  blocking : Bool
}

///|
/// Full typed representation of one `hunt-bundle.v1` item (`items/*.md`).
#derive(Eq, Debug)
pub(all) struct CampaignItem {
  id : String
  rel_path : String
  title : String
  redacted : Bool
  access_request_url : String
  kind : String
  severity : String
  tier : String
  state : String
  stage : String
  group : String
  repo : String
  rank : Int32
  support_weight : Int32
  age_days : Int32
  fix_pr : String
  merged_into : String
  symptom : String
  impact : String
  proposed_fix : String
  raw_body : String
  fingerprint : String
  triage : TriageState
  findings : Array[RuleFinding]
  needs_decision : Bool
  fix_launch_allowed : Bool
  pr_status : PrStatusSnapshot?
  resurfaced : Bool
  resurfaced_reason : String
  locations : Array[CodeLocation]
  aging : ItemAging?
  live_runs : Array[ItemLiveRunLink]
  root_cause_id : String
  root_cause_tier : String
  defect_class : String
  components : Array[String]
}

///|
/// Chronological expiry or stalled-work row for the Commitments tab.
#derive(Eq, Debug)
pub(all) struct CommitmentRow {
  item_id : String
  title : String
  redacted : Bool
  kind : String
  expires_on : String
  owner : String
  reason : String
  extended_count : Int32
  must_decide_again : Bool
  pr_url : String
  pr_status : PrStatusSnapshot?
}

///|
/// Top-level summary of a discovered `hunt-bundle.v1` campaign.
#derive(Eq, Debug)
pub(all) struct CampaignSummary {
  id : String
  title : String
  root_path : String
  write_mode : String
  total_items : Int32
  active_items : Int32
  superseded_items : Int32
  needs_decision_count : Int32
  expiring_soon_count : Int32
  redacted_count : Int32
  unmatched_support_reports : Int32
  resurfaced_count : Int32
}

///|
/// Complete detail payload for `GET /api/campaigns/:id`.
#derive(Eq, Debug)
pub(all) struct CampaignDetail {
  summary : CampaignSummary
  items : Array[CampaignItem]
  commitments : Array[CommitmentRow]
  overview : CampaignOverview
  history : CampaignHistoryIndex
  health : CampaignHealthReport
}

///|
/// One human decision staged in the browser session prior to batched commit.
#derive(Eq, Debug)
pub(all) struct StagedDecision {
  item_id : String
  rel_path : String
  expected_fingerprint : String
  triage : TriageState
}

///|
/// Request payload for `POST /api/campaigns/:id/stage-preview`.
#derive(Eq, Debug)
pub(all) struct StagePreviewRequest {
  decisions : Array[StagedDecision]
}

///|
/// Per-file diff and validation result returned by stage preview.
#derive(Eq, Debug)
pub(all) struct FileDiffPreview {
  item_id : String
  rel_path : String
  diff : String
  validation_errors : Array[String]
}

///|
/// Response payload for `POST /api/campaigns/:id/stage-preview`.
#derive(Eq, Debug)
pub(all) struct StagePreviewResponse {
  previews : Array[FileDiffPreview]
  proposed_commit_subject : String
  valid : Bool
}

///|
/// Request payload for `POST /api/campaigns/:id/commit`.
#derive(Eq, Debug)
pub(all) struct CommitSessionRequest {
  decisions : Array[StagedDecision]
  write_mode : String
}

///|
/// Response payload for `POST /api/campaigns/:id/commit`.
#derive(Eq, Debug)
pub(all) struct CommitSessionResult {
  ok : Bool
  commit_sha : String
  commit_subject : String
  updated_ids : Array[String]
  write_mode : String
  branch_name : String
  error : String
}

///|
/// Write-time hardening validation shared by server and web UI.
/// Enforces:
/// - `accepted_risk` requires a non-empty `reason` and `expires_on` date.
/// - `extended_count` cannot exceed `max_risk_extensions` (2); extending beyond
///   2 extensions forces "Decide again".
/// - `duplicate` requires a human-owned `triage.duplicate_of` pointing to a
///   different item ID (never mutating exporter-owned `hunt.merged_into`).
/// - `rejected` and `deferred` require a short `reason`.
pub fn validate_decision(
  item : CampaignItem,
  triage : TriageState,
  is_extension~ : Bool = false,
) -> Array[String] {
  let errors : Array[String] = []
  let status = triage.status.trim().to_lower()
  let reason = triage.reason.trim()
  let expires = triage.expires_on.trim()
  let dup = triage.duplicate_of.trim()
  if triage.extended_count < 0 {
    errors.push("extended_count cannot be negative.")
  }
  if is_extension {
    if triage.extended_count > max_risk_extensions {
      errors.push(
        "Extension limit reached (2/2): must Decide again instead of extending.",
      )
    }
    if reason.is_empty() {
      errors.push("A short reason is required when extending an accepted risk.")
    }
  } else if triage.extended_count > max_risk_extensions {
    errors.push(
      "Extension limit reached (2/2): must Decide again instead of extending.",
    )
  }
  match status {
    "accepted_risk" => {
      if reason.is_empty() {
        errors.push("Accepted risk requires a reason.")
      }
      if expires.is_empty() {
        errors.push("Accepted risk requires an expires_on date (YYYY-MM-DD).")
      }
    }
    "deferred" =>
      if reason.is_empty() {
        errors.push("Deferring an item requires a short reason.")
      }
    "rejected" =>
      if reason.is_empty() {
        errors.push("Rejecting an item requires a short reason.")
      }
    "duplicate" =>
      if dup.is_empty() {
        errors.push("Duplicate requires triage.duplicate_of item ID.")
      } else if dup == item.id {
        errors.push("Item cannot be marked duplicate of itself.")
      }
    "approved" | "verified" | "resolved" | "" => ()
    other => errors.push("Unknown triage status '\{other}'.")
  }
  if triage.verification is Some(ver) {
    let ver_errs = validate_verification(ver)
    for ve in ver_errs {
      errors.push(ve)
    }
  }
  errors
}

///|
/// Formats an ID-only git commit subject so redacted or security item titles
/// can never leak into git commit history.
pub fn format_id_only_commit_subject(ids : Array[String]) -> String {
  let unique : Array[String] = []
  for raw in ids {
    let id = raw.trim().to_owned()
    if !id.is_empty() && !unique.contains(id) {
      unique.push(id)
    }
  }
  let count = unique.length()
  if count == 0 {
    return "triage(campaigns): update 0 items"
  }
  let shown : Array[String] = []
  let limit = if count > 6 { 6 } else { count }
  for i = 0; i < limit; i = i + 1 {
    shown.push(unique[i])
  }
  let noun = if count == 1 { "item" } else { "items" }
  let suffix = if count > 6 {
    let extra = count - 6
    ", +\{extra} more"
  } else {
    ""
  }
  let joined = shown.join(", ")
  "triage(campaigns): update \{count} \{noun} (\{joined}\{suffix})"
}

///|
/// Builds a safe, prefilled Jira issue creation URL (zero Jira REST API in MVP).
pub fn jira_prefill_url(base_url : String, item : CampaignItem) -> String {
  let root = if base_url.trim().is_empty() {
    "https://jira.example.invalid/secure/CreateIssueDetails!init.jspa"
  } else {
    base_url.trim().to_owned()
  }
  let summary = if item.redacted {
    "Hunt item \{item.id} (redacted)"
  } else {
    "[\{item.id}] \{item.title}"
  }
  let encoded = summary
    .replace_all(old="%", new="%25")
    .replace_all(old=" ", new="%20")
    .replace_all(old="[", new="%5B")
    .replace_all(old="]", new="%5D")
    .replace_all(old="&", new="%26")
    .replace_all(old="#", new="%23")
  "\{root}?summary=\{encoded}"
}

// ---------------------------------------------------------------------------
// JSON serialization & deserialization helpers
// ---------------------------------------------------------------------------

///|
fn json_str_field(
  obj : Map[String, Json],
  key : String,
  default_val : String,
) -> String {
  match obj.get(key) {
    Some(String(s)) => s
    _ => default_val
  }
}

///|
fn json_int_field(
  obj : Map[String, Json],
  key : String,
  default_val : Int32,
) -> Int32 {
  match obj.get(key) {
    Some(Number(n, ..)) => n.to_int()
    _ => default_val
  }
}

///|
fn json_bool_field(
  obj : Map[String, Json],
  key : String,
  default_val : Bool,
) -> Bool {
  match obj.get(key) {
    Some(True) => true
    Some(False) => false
    _ => default_val
  }
}

///|
pub impl ToJson for EvidenceSnapshot with fn to_json(self) {
  Json::object({
    "tier": Json::string(self.tier),
    "severity": Json::string(self.severity),
    "support_weight": @json.to_json(self.support_weight),
  })
}

///|
pub impl @json.FromJson for EvidenceSnapshot with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for EvidenceSnapshot")
  }
  {
    tier: json_str_field(obj, "tier", ""),
    severity: json_str_field(obj, "severity", ""),
    support_weight: json_int_field(obj, "support_weight", 0),
  }
}

///|
pub impl ToJson for TriageState with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("status", Json::string(self.status)),
    ("owner", Json::string(self.owner)),
    ("jira_key", Json::string(self.jira_key)),
    ("duplicate_of", Json::string(self.duplicate_of)),
    ("reason", Json::string(self.reason)),
    ("expires_on", Json::string(self.expires_on)),
    ("extended_count", @json.to_json(self.extended_count)),
  ])
  if self.decided_on is Some(snap) {
    obj["decided_on"] = snap.to_json()
  }
  if self.verification is Some(ver) {
    obj["verification"] = ver.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for TriageState with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for TriageState")
  }
  let decided_on : EvidenceSnapshot? = match obj.get("decided_on") {
    Some(Null) | None => None
    Some(v) => Some(@json.from_json(v, path=path.add_key("decided_on")))
  }
  let verification : VerificationAttestation? = match obj.get("verification") {
    Some(Null) | None => None
    Some(v) => Some(@json.from_json(v, path=path.add_key("verification")))
  }
  {
    status: json_str_field(obj, "status", ""),
    owner: json_str_field(obj, "owner", ""),
    jira_key: json_str_field(obj, "jira_key", ""),
    duplicate_of: json_str_field(obj, "duplicate_of", ""),
    reason: json_str_field(obj, "reason", ""),
    expires_on: json_str_field(obj, "expires_on", ""),
    extended_count: json_int_field(obj, "extended_count", 0),
    decided_on,
    verification,
  }
}

///|
pub impl ToJson for RuleFinding with fn to_json(self) {
  Json::object({
    "rule_id": Json::string(self.rule_id),
    "severity": Json::string(self.severity),
    "message": Json::string(self.message),
    "blocking": Json::boolean(self.blocking),
  })
}

///|
pub impl @json.FromJson for RuleFinding with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for RuleFinding")
  }
  {
    rule_id: json_str_field(obj, "rule_id", ""),
    severity: json_str_field(obj, "severity", "info"),
    message: json_str_field(obj, "message", ""),
    blocking: json_bool_field(obj, "blocking", false),
  }
}

///|
pub impl ToJson for CampaignItem with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("id", Json::string(self.id)),
    ("rel_path", Json::string(self.rel_path)),
    ("title", Json::string(self.title)),
    ("redacted", Json::boolean(self.redacted)),
    ("access_request_url", Json::string(self.access_request_url)),
    ("kind", Json::string(self.kind)),
    ("severity", Json::string(self.severity)),
    ("tier", Json::string(self.tier)),
    ("state", Json::string(self.state)),
    ("stage", Json::string(self.stage)),
    ("group", Json::string(self.group)),
    ("repo", Json::string(self.repo)),
    ("rank", @json.to_json(self.rank)),
    ("support_weight", @json.to_json(self.support_weight)),
    ("age_days", @json.to_json(self.age_days)),
    ("fix_pr", Json::string(self.fix_pr)),
    ("merged_into", Json::string(self.merged_into)),
    ("symptom", Json::string(self.symptom)),
    ("impact", Json::string(self.impact)),
    ("proposed_fix", Json::string(self.proposed_fix)),
    ("raw_body", Json::string(self.raw_body)),
    ("fingerprint", Json::string(self.fingerprint)),
    ("triage", self.triage.to_json()),
    (
      "findings",
      Json::array(self.findings.iter().map(f => f.to_json()).collect()),
    ),
    ("needs_decision", Json::boolean(self.needs_decision)),
    ("fix_launch_allowed", Json::boolean(self.fix_launch_allowed)),
  ])
  if self.pr_status is Some(ps) {
    obj["pr_status"] = ps.to_json()
  }
  if self.resurfaced {
    obj["resurfaced"] = Json::boolean(true)
  }
  if !self.resurfaced_reason.is_empty() {
    obj["resurfaced_reason"] = Json::string(self.resurfaced_reason)
  }
  if !self.locations.is_empty() {
    obj["locations"] = Json::array(
      self.locations.iter().map(l => l.to_json()).collect(),
    )
  }
  if self.aging is Some(ag) {
    obj["aging"] = ag.to_json()
  }
  if !self.live_runs.is_empty() {
    obj["live_runs"] = Json::array(
      self.live_runs.iter().map(r => r.to_json()).collect(),
    )
  }
  if !self.root_cause_id.is_empty() {
    obj["root_cause_id"] = Json::string(self.root_cause_id)
  }
  if !self.root_cause_tier.is_empty() {
    obj["root_cause_tier"] = Json::string(self.root_cause_tier)
  }
  if !self.defect_class.is_empty() {
    obj["defect_class"] = Json::string(self.defect_class)
  }
  if !self.components.is_empty() {
    obj["components"] = Json::array(
      self.components.iter().map(Json::string).collect(),
    )
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for CampaignItem with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for CampaignItem")
  }
  let triage : TriageState = match obj.get("triage") {
    Some(v) => @json.from_json(v, path=path.add_key("triage"))
    None => TriageState::empty()
  }
  let findings : Array[RuleFinding] = match obj.get("findings") {
    Some(v) => @json.from_json(v, path=path.add_key("findings"))
    None => []
  }
  let pr_status : PrStatusSnapshot? = match obj.get("pr_status") {
    Some(Null) | None => None
    Some(v) => Some(@json.from_json(v, path=path.add_key("pr_status")))
  }
  let locations : Array[CodeLocation] = match obj.get("locations") {
    Some(v) => @json.from_json(v, path=path.add_key("locations"))
    None => []
  }
  let aging : ItemAging? = match obj.get("aging") {
    Some(Null) | None => None
    Some(v) => Some(@json.from_json(v, path=path.add_key("aging")))
  }
  let live_runs : Array[ItemLiveRunLink] = match obj.get("live_runs") {
    Some(v) => @json.from_json(v, path=path.add_key("live_runs"))
    None => []
  }
  let components : Array[String] = match obj.get("components") {
    Some(v) => @json.from_json(v, path=path.add_key("components"))
    None => []
  }
  let redacted = json_bool_field(obj, "redacted", false)
  let state = json_str_field(obj, "state", "needs_decision")
  {
    id: json_str_field(obj, "id", ""),
    rel_path: json_str_field(obj, "rel_path", ""),
    title: json_str_field(obj, "title", ""),
    redacted,
    access_request_url: json_str_field(obj, "access_request_url", ""),
    kind: json_str_field(obj, "kind", "bug"),
    severity: json_str_field(obj, "severity", "MINOR"),
    tier: json_str_field(obj, "tier", "PLAUSIBLE"),
    state,
    stage: json_str_field(obj, "stage", stage_of(state)),
    group: json_str_field(obj, "group", ""),
    repo: json_str_field(obj, "repo", ""),
    rank: json_int_field(obj, "rank", 0),
    support_weight: json_int_field(obj, "support_weight", 0),
    age_days: json_int_field(obj, "age_days", 0),
    fix_pr: json_str_field(obj, "fix_pr", ""),
    merged_into: json_str_field(obj, "merged_into", ""),
    symptom: json_str_field(obj, "symptom", ""),
    impact: json_str_field(obj, "impact", ""),
    proposed_fix: json_str_field(obj, "proposed_fix", ""),
    raw_body: json_str_field(obj, "raw_body", ""),
    fingerprint: json_str_field(obj, "fingerprint", ""),
    triage,
    findings,
    needs_decision: json_bool_field(obj, "needs_decision", false),
    fix_launch_allowed: json_bool_field(obj, "fix_launch_allowed", !redacted),
    pr_status,
    resurfaced: json_bool_field(obj, "resurfaced", false),
    resurfaced_reason: json_str_field(obj, "resurfaced_reason", ""),
    locations,
    aging,
    live_runs,
    root_cause_id: json_str_field(obj, "root_cause_id", ""),
    root_cause_tier: json_str_field(obj, "root_cause_tier", ""),
    defect_class: json_str_field(obj, "defect_class", ""),
    components,
  }
}

///|
pub impl ToJson for CommitmentRow with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("item_id", Json::string(self.item_id)),
    ("title", Json::string(self.title)),
    ("redacted", Json::boolean(self.redacted)),
    ("kind", Json::string(self.kind)),
    ("expires_on", Json::string(self.expires_on)),
    ("owner", Json::string(self.owner)),
    ("reason", Json::string(self.reason)),
    ("extended_count", @json.to_json(self.extended_count)),
    ("must_decide_again", Json::boolean(self.must_decide_again)),
    ("pr_url", Json::string(self.pr_url)),
  ])
  if self.pr_status is Some(ps) {
    obj["pr_status"] = ps.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for CommitmentRow with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for CommitmentRow")
  }
  let ext = json_int_field(obj, "extended_count", 0)
  let pr_status : PrStatusSnapshot? = match obj.get("pr_status") {
    Some(Null) | None => None
    Some(v) => Some(@json.from_json(v, path=path.add_key("pr_status")))
  }
  {
    item_id: json_str_field(obj, "item_id", ""),
    title: json_str_field(obj, "title", ""),
    redacted: json_bool_field(obj, "redacted", false),
    kind: json_str_field(obj, "kind", "accepted_risk"),
    expires_on: json_str_field(obj, "expires_on", ""),
    owner: json_str_field(obj, "owner", ""),
    reason: json_str_field(obj, "reason", ""),
    extended_count: ext,
    must_decide_again: json_bool_field(
      obj,
      "must_decide_again",
      ext >= max_risk_extensions,
    ),
    pr_url: json_str_field(obj, "pr_url", ""),
    pr_status,
  }
}

///|
pub impl ToJson for CampaignSummary with fn to_json(self) {
  Json::object({
    "id": Json::string(self.id),
    "title": Json::string(self.title),
    "root_path": Json::string(self.root_path),
    "write_mode": Json::string(self.write_mode),
    "total_items": @json.to_json(self.total_items),
    "active_items": @json.to_json(self.active_items),
    "superseded_items": @json.to_json(self.superseded_items),
    "needs_decision_count": @json.to_json(self.needs_decision_count),
    "expiring_soon_count": @json.to_json(self.expiring_soon_count),
    "redacted_count": @json.to_json(self.redacted_count),
    "unmatched_support_reports": @json.to_json(self.unmatched_support_reports),
    "resurfaced_count": @json.to_json(self.resurfaced_count),
  })
}

///|
pub impl @json.FromJson for CampaignSummary with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for CampaignSummary")
  }
  {
    id: json_str_field(obj, "id", ""),
    title: json_str_field(obj, "title", ""),
    root_path: json_str_field(obj, "root_path", ""),
    write_mode: json_str_field(obj, "write_mode", "local-commit"),
    total_items: json_int_field(obj, "total_items", 0),
    active_items: json_int_field(obj, "active_items", 0),
    superseded_items: json_int_field(obj, "superseded_items", 0),
    needs_decision_count: json_int_field(obj, "needs_decision_count", 0),
    expiring_soon_count: json_int_field(obj, "expiring_soon_count", 0),
    redacted_count: json_int_field(obj, "redacted_count", 0),
    unmatched_support_reports: json_int_field(
      obj, "unmatched_support_reports", 0,
    ),
    resurfaced_count: json_int_field(obj, "resurfaced_count", 0),
  }
}

///|
pub impl ToJson for CampaignDetail with fn to_json(self) {
  Json::object({
    "summary": self.summary.to_json(),
    "items": Json::array(self.items.iter().map(i => i.to_json()).collect()),
    "commitments": Json::array(
      self.commitments.iter().map(c => c.to_json()).collect(),
    ),
    "overview": self.overview.to_json(),
    "history": self.history.to_json(),
    "health": self.health.to_json(),
  })
}

///|
pub impl @json.FromJson for CampaignDetail with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for CampaignDetail")
  }
  let summary : CampaignSummary = match obj.get("summary") {
    Some(v) => @json.from_json(v, path=path.add_key("summary"))
    None => raise path.error("missing summary")
  }
  let items : Array[CampaignItem] = match obj.get("items") {
    Some(v) => @json.from_json(v, path=path.add_key("items"))
    None => []
  }
  let commitments : Array[CommitmentRow] = match obj.get("commitments") {
    Some(v) => @json.from_json(v, path=path.add_key("commitments"))
    None => []
  }
  let overview : CampaignOverview = match obj.get("overview") {
    Some(Null) | None => CampaignOverview::empty()
    Some(v) => @json.from_json(v, path=path.add_key("overview"))
  }
  let history : CampaignHistoryIndex = match obj.get("history") {
    Some(Null) | None => CampaignHistoryIndex::empty()
    Some(v) => @json.from_json(v, path=path.add_key("history"))
  }
  let health : CampaignHealthReport = match obj.get("health") {
    Some(Null) | None => compute_campaign_health(items)
    Some(v) => @json.from_json(v, path=path.add_key("health"))
  }
  { summary, items, commitments, overview, history, health, }
}

///|
pub impl ToJson for StagedDecision with fn to_json(self) {
  Json::object({
    "item_id": Json::string(self.item_id),
    "rel_path": Json::string(self.rel_path),
    "expected_fingerprint": Json::string(self.expected_fingerprint),
    "triage": self.triage.to_json(),
  })
}

///|
pub impl @json.FromJson for StagedDecision with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for StagedDecision")
  }
  let triage : TriageState = match obj.get("triage") {
    Some(v) => @json.from_json(v, path=path.add_key("triage"))
    None => TriageState::empty()
  }
  {
    item_id: json_str_field(obj, "item_id", ""),
    rel_path: json_str_field(obj, "rel_path", ""),
    expected_fingerprint: json_str_field(obj, "expected_fingerprint", ""),
    triage,
  }
}

///|
pub impl ToJson for StagePreviewRequest with fn to_json(self) {
  Json::object({
    "decisions": Json::array(
      self.decisions.iter().map(d => d.to_json()).collect(),
    ),
  })
}

///|
pub impl @json.FromJson for StagePreviewRequest with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for StagePreviewRequest")
  }
  let decisions : Array[StagedDecision] = match obj.get("decisions") {
    Some(v) => @json.from_json(v, path=path.add_key("decisions"))
    None => []
  }
  { decisions, }
}

///|
pub impl ToJson for FileDiffPreview with fn to_json(self) {
  Json::object({
    "item_id": Json::string(self.item_id),
    "rel_path": Json::string(self.rel_path),
    "diff": Json::string(self.diff),
    "validation_errors": Json::array(
      self.validation_errors.iter().map(Json::string).collect(),
    ),
  })
}

///|
pub impl @json.FromJson for FileDiffPreview with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for FileDiffPreview")
  }
  let validation_errors : Array[String] = match obj.get("validation_errors") {
    Some(v) => @json.from_json(v, path=path.add_key("validation_errors"))
    None => []
  }
  {
    item_id: json_str_field(obj, "item_id", ""),
    rel_path: json_str_field(obj, "rel_path", ""),
    diff: json_str_field(obj, "diff", ""),
    validation_errors,
  }
}

///|
pub impl ToJson for StagePreviewResponse with fn to_json(self) {
  Json::object({
    "previews": Json::array(
      self.previews.iter().map(p => p.to_json()).collect(),
    ),
    "proposed_commit_subject": Json::string(self.proposed_commit_subject),
    "valid": Json::boolean(self.valid),
  })
}

///|
pub impl @json.FromJson for StagePreviewResponse with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for StagePreviewResponse")
  }
  let previews : Array[FileDiffPreview] = match obj.get("previews") {
    Some(v) => @json.from_json(v, path=path.add_key("previews"))
    None => []
  }
  {
    previews,
    proposed_commit_subject: json_str_field(obj, "proposed_commit_subject", ""),
    valid: json_bool_field(obj, "valid", false),
  }
}

///|
pub impl ToJson for CommitSessionRequest with fn to_json(self) {
  Json::object({
    "decisions": Json::array(
      self.decisions.iter().map(d => d.to_json()).collect(),
    ),
    "write_mode": Json::string(self.write_mode),
  })
}

///|
pub impl @json.FromJson for CommitSessionRequest with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for CommitSessionRequest")
  }
  let decisions : Array[StagedDecision] = match obj.get("decisions") {
    Some(v) => @json.from_json(v, path=path.add_key("decisions"))
    None => []
  }
  { decisions, write_mode: json_str_field(obj, "write_mode", "local-commit"), }
}

///|
pub impl ToJson for CommitSessionResult with fn to_json(self) {
  Json::object({
    "ok": Json::boolean(self.ok),
    "commit_sha": Json::string(self.commit_sha),
    "commit_subject": Json::string(self.commit_subject),
    "updated_ids": Json::array(
      self.updated_ids.iter().map(Json::string).collect(),
    ),
    "write_mode": Json::string(self.write_mode),
    "branch_name": Json::string(self.branch_name),
    "error": Json::string(self.error),
  })
}

///|
pub impl @json.FromJson for CommitSessionResult with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for CommitSessionResult")
  }
  let updated_ids : Array[String] = match obj.get("updated_ids") {
    Some(v) => @json.from_json(v, path=path.add_key("updated_ids"))
    None => []
  }
  {
    ok: json_bool_field(obj, "ok", false),
    commit_sha: json_str_field(obj, "commit_sha", ""),
    commit_subject: json_str_field(obj, "commit_subject", ""),
    updated_ids,
    write_mode: json_str_field(obj, "write_mode", "local-commit"),
    branch_name: json_str_field(obj, "branch_name", ""),
    error: json_str_field(obj, "error", ""),
  }
}

///|
pub extend EvidenceSnapshot with ToJson::{to_json}

///|
pub extend EvidenceSnapshot with @json.FromJson::{from_json}

///|
pub extend TriageState with ToJson::{to_json}

///|
pub extend TriageState with @json.FromJson::{from_json}

///|
pub extend RuleFinding with ToJson::{to_json}

///|
pub extend RuleFinding with @json.FromJson::{from_json}

///|
pub extend CampaignItem with ToJson::{to_json}

///|
pub extend CampaignItem with @json.FromJson::{from_json}

///|
pub extend CommitmentRow with ToJson::{to_json}

///|
pub extend CommitmentRow with @json.FromJson::{from_json}

///|
pub extend CampaignSummary with ToJson::{to_json}

///|
pub extend CampaignSummary with @json.FromJson::{from_json}

///|
pub extend CampaignDetail with ToJson::{to_json}

///|
pub extend CampaignDetail with @json.FromJson::{from_json}

///|
pub extend StagedDecision with ToJson::{to_json}

///|
pub extend StagedDecision with @json.FromJson::{from_json}

///|
pub extend StagePreviewRequest with ToJson::{to_json}

///|
pub extend StagePreviewRequest with @json.FromJson::{from_json}

///|
pub extend FileDiffPreview with ToJson::{to_json}

///|
pub extend FileDiffPreview with @json.FromJson::{from_json}

///|
pub extend StagePreviewResponse with ToJson::{to_json}

///|
pub extend StagePreviewResponse with @json.FromJson::{from_json}

///|
pub extend CommitSessionRequest with ToJson::{to_json}

///|
pub extend CommitSessionRequest with @json.FromJson::{from_json}

///|
pub extend CommitSessionResult with ToJson::{to_json}

///|
pub extend CommitSessionResult with @json.FromJson::{from_json}
