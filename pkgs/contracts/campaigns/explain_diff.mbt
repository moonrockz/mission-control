// Typed contracts and route-ID validation for per-item `/explain-diff-html`
// visual diff explainers inside `Delivery > Campaigns`.

///|
/// Validates a route segment (`:id` or `:itemId`) strictly so path traversal,
/// query smuggling, and cache-key ambiguity are impossible.
/// Allows `^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$` with no `..` sequence.
pub fn is_safe_route_id(raw : String) -> Bool {
  let len = raw.length()
  if len == 0 || len > 128 || raw.contains("..") {
    return false
  }
  let mut idx = 0
  for ch in raw {
    let is_alnum = (ch >= 'a' && ch <= 'z') ||
      (ch >= 'A' && ch <= 'Z') ||
      (ch >= '0' && ch <= '9')
    if idx == 0 {
      if !is_alnum {
        return false
      }
    } else if !is_alnum && ch != '.' && ch != '_' && ch != '-' {
      return false
    }
    idx = idx + 1
  }
  true
}

///|
/// Request payload for `POST /api/campaigns/:id/items/:itemId/explain-diff`.
#derive(Eq, Debug)
pub(all) struct ExplainDiffRequest {
  /// `"auto"` | `"deterministic"` | `"agent"` (defaults to `"deterministic"`).
  mode : String
  /// When true, bypasses cached entry and regenerates the report.
  force : Bool
  /// When true (default), degrades `"agent"` failures cleanly to `"deterministic"`.
  allow_fallback : Bool
  /// Optional SHA-256 item fingerprint currently displayed in the UI.
  expected_fingerprint : String
  /// Optional unsaved staged triage decision to include its YAML diff.
  staged_triage : TriageState?
}

///|
pub fn ExplainDiffRequest::default_deterministic(
  force~ : Bool = false,
  expected_fingerprint~ : String = "",
  staged_triage~ : TriageState? = None,
) -> ExplainDiffRequest {
  {
    mode: "deterministic",
    force,
    allow_fallback: true,
    expected_fingerprint,
    staged_triage,
  }
}

///|
/// Summary diff statistics surfaced in the viewer header and KPI strip.
#derive(Eq, Debug)
pub(all) struct ExplainDiffStats {
  files_changed : Int32
  additions : Int32
  deletions : Int32
  hunks : Int32
  /// `"low"` | `"medium"` | `"high"` | `"critical"`.
  risk_level : String
  truncated : Bool
}

///|
pub fn ExplainDiffStats::empty() -> ExplainDiffStats {
  {
    files_changed: 0,
    additions: 0,
    deletions: 0,
    hunks: 0,
    risk_level: "low",
    truncated: false,
  }
}

///|
/// Complete response payload for both `GET` (lookup) and `POST` (generate)
/// on `/api/campaigns/:id/items/:itemId/explain-diff`.
#derive(Eq, Debug)
pub(all) struct ExplainDiffReport {
  campaign_id : String
  item_id : String
  /// `"ready"` | `"absent"`.
  status : String
  /// Actual mode that produced `html`: `"deterministic"` | `"agent"` | `""`.
  mode : String
  /// Mode requested by the caller.
  requested_mode : String
  /// `"git_commit"` | `"git_range"` | `"git_diff_ref"` | `"fenced_diff"` | `"staged_triage"` | `"evidence"`.
  source_kind : String
  source_label : String
  diff_sha : String
  item_fingerprint : String
  cache_key : String
  cache_hit : Bool
  agent_available : Bool
  fallback_reason : String
  template_version : String
  stats : ExplainDiffStats
  /// Complete sanitized self-contained HTML document (`""` unless `status == "ready"`).
  html : String
  /// Safe ID-and-ref-only `/explain-diff-html` prompt for external agent handoff.
  skill_prompt : String
}

///|
pub impl ToJson for ExplainDiffRequest with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("mode", Json::string(self.mode)),
    ("force", Json::boolean(self.force)),
    ("allow_fallback", Json::boolean(self.allow_fallback)),
    ("expected_fingerprint", Json::string(self.expected_fingerprint)),
  ])
  if self.staged_triage is Some(t) {
    obj["staged_triage"] = t.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for ExplainDiffRequest with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for ExplainDiffRequest")
  }
  let staged_triage : TriageState? = match obj.get("staged_triage") {
    Some(Null) | None => None
    Some(v) => Some(@json.from_json(v, path=path.add_key("staged_triage")))
  }
  {
    mode: json_str_field(obj, "mode", "deterministic"),
    force: json_bool_field(obj, "force", false),
    allow_fallback: json_bool_field(obj, "allow_fallback", true),
    expected_fingerprint: json_str_field(obj, "expected_fingerprint", ""),
    staged_triage,
  }
}

///|
pub impl ToJson for ExplainDiffStats with fn to_json(self) {
  Json::object({
    "files_changed": @json.to_json(self.files_changed),
    "additions": @json.to_json(self.additions),
    "deletions": @json.to_json(self.deletions),
    "hunks": @json.to_json(self.hunks),
    "risk_level": Json::string(self.risk_level),
    "truncated": Json::boolean(self.truncated),
  })
}

///|
pub impl @json.FromJson for ExplainDiffStats with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for ExplainDiffStats")
  }
  {
    files_changed: json_int_field(obj, "files_changed", 0),
    additions: json_int_field(obj, "additions", 0),
    deletions: json_int_field(obj, "deletions", 0),
    hunks: json_int_field(obj, "hunks", 0),
    risk_level: json_str_field(obj, "risk_level", "low"),
    truncated: json_bool_field(obj, "truncated", false),
  }
}

///|
pub impl ToJson for ExplainDiffReport with fn to_json(self) {
  Json::object({
    "campaign_id": Json::string(self.campaign_id),
    "item_id": Json::string(self.item_id),
    "status": Json::string(self.status),
    "mode": Json::string(self.mode),
    "requested_mode": Json::string(self.requested_mode),
    "source_kind": Json::string(self.source_kind),
    "source_label": Json::string(self.source_label),
    "diff_sha": Json::string(self.diff_sha),
    "item_fingerprint": Json::string(self.item_fingerprint),
    "cache_key": Json::string(self.cache_key),
    "cache_hit": Json::boolean(self.cache_hit),
    "agent_available": Json::boolean(self.agent_available),
    "fallback_reason": Json::string(self.fallback_reason),
    "template_version": Json::string(self.template_version),
    "stats": self.stats.to_json(),
    "html": Json::string(self.html),
    "skill_prompt": Json::string(self.skill_prompt),
  })
}

///|
pub impl @json.FromJson for ExplainDiffReport with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for ExplainDiffReport")
  }
  let stats : ExplainDiffStats = match obj.get("stats") {
    Some(v) => @json.from_json(v, path=path.add_key("stats"))
    None => ExplainDiffStats::empty()
  }
  {
    campaign_id: json_str_field(obj, "campaign_id", ""),
    item_id: json_str_field(obj, "item_id", ""),
    status: json_str_field(obj, "status", "absent"),
    mode: json_str_field(obj, "mode", ""),
    requested_mode: json_str_field(obj, "requested_mode", ""),
    source_kind: json_str_field(obj, "source_kind", "evidence"),
    source_label: json_str_field(obj, "source_label", ""),
    diff_sha: json_str_field(obj, "diff_sha", ""),
    item_fingerprint: json_str_field(obj, "item_fingerprint", ""),
    cache_key: json_str_field(obj, "cache_key", ""),
    cache_hit: json_bool_field(obj, "cache_hit", false),
    agent_available: json_bool_field(obj, "agent_available", false),
    fallback_reason: json_str_field(obj, "fallback_reason", ""),
    template_version: json_str_field(obj, "template_version", ""),
    stats,
    html: json_str_field(obj, "html", ""),
    skill_prompt: json_str_field(obj, "skill_prompt", ""),
  }
}

///|
pub extend ExplainDiffRequest with ToJson::{to_json}

///|
pub extend ExplainDiffRequest with @json.FromJson::{from_json}

///|
pub extend ExplainDiffStats with ToJson::{to_json}

///|
pub extend ExplainDiffStats with @json.FromJson::{from_json}

///|
pub extend ExplainDiffReport with ToJson::{to_json}

///|
pub extend ExplainDiffReport with @json.FromJson::{from_json}
