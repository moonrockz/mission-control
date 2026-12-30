// Typed live GitHub PR status snapshots for `Delivery > Campaigns` (Phase 1c).
//
// PR state is read live by the server and cached cleanly outside tracked git
// files (never committed into `items/*.md`), preserving last-good chips with
// visible `observed_at` + `stale: true` when GitHub is unreachable.

///|
/// Live or cached GitHub Pull Request status joined to a campaign item's `fix_pr`.
#derive(Eq, Debug)
pub(all) struct PrStatusSnapshot {
  pr_url : String
  state : String
  is_draft : Bool
  review_decision : String
  checks_state : String
  head_ref_oid : String
  merged_at : String
  updated_at : String
  observed_at : String
  stale : Bool
  error : String
}

///|
pub fn PrStatusSnapshot::empty(pr_url : String) -> PrStatusSnapshot {
  {
    pr_url,
    state: "UNKNOWN",
    is_draft: false,
    review_decision: "",
    checks_state: "UNKNOWN",
    head_ref_oid: "",
    merged_at: "",
    updated_at: "",
    observed_at: "",
    stale: false,
    error: "",
  }
}

///|
/// Human-readable PR lifecycle label (`Merged`, `Draft`, `Open`, `Closed`).
pub fn PrStatusSnapshot::state_label(self : PrStatusSnapshot) -> String {
  match self.state.trim().to_upper() {
    "MERGED" => "Merged"
    "CLOSED" => "Closed"
    "OPEN" => if self.is_draft { "Draft" } else { "Open" }
    _ => "PR"
  }
}

///|
/// Compact CI check rollup label (`CI pass`, `CI fail`, `CI pending`, etc.).
pub fn PrStatusSnapshot::checks_label(self : PrStatusSnapshot) -> String {
  match self.checks_state.trim().to_upper() {
    "PASSED" => "CI pass"
    "FAILED" => "CI fail"
    "PENDING" => "CI pending"
    "CANCELLED" => "CI cancelled"
    "SKIPPED" => "CI skipped"
    _ => ""
  }
}

///|
/// Compact PR review decision label (`Approved`, `Changes req`, `Needs review`).
pub fn PrStatusSnapshot::review_label(self : PrStatusSnapshot) -> String {
  match self.review_decision.trim().to_upper() {
    "APPROVED" => "Approved"
    "CHANGES_REQUESTED" => "Changes req"
    "REVIEW_REQUIRED" => "Needs review"
    _ => ""
  }
}

///|
/// Validates and parses a strict GitHub pull request URL of the form
/// `https://github.com/<owner>/<repo>/pull/<number>` (with optional trailing
/// slash, query, or fragment). Rejects flag injection, traversal, and non-GitHub hosts.
pub fn parse_github_pr_url(url : String) -> (String, String, Int32)? {
  let trimmed = url.trim().to_owned()
  let rest = match trimmed.strip_prefix("https://github.com/") {
    Some(r) => r.to_owned()
    None => return None
  }
  let without_frag = match rest.split_once("#") {
    Some((head, _)) => head.to_owned()
    None => rest
  }
  let without_query = match without_frag.split_once("?") {
    Some((head, _)) => head.to_owned()
    None => without_frag
  }
  let clean = without_query.trim_end(chars="/").to_owned()
  let parts : Array[String] = []
  for part in clean.split("/") {
    parts.push(part.to_owned())
  }
  guard parts.length() == 4 && parts[2] == "pull" else { return None }
  let owner = parts[0]
  let repo = parts[1]
  let num_str = parts[3]
  guard is_safe_github_segment(owner) &&
    is_safe_github_segment(repo) &&
    !num_str.is_empty() &&
    num_str.length() <= 9 else {
    return None
  }
  let mut num = 0
  for ch in num_str {
    if ch < '0' || ch > '9' {
      return None
    }
    num = num * 10 + (ch.to_int() - '0'.to_int())
  }
  if num <= 0 {
    return None
  }
  Some((owner, repo, num))
}

///|
fn is_safe_github_segment(seg : String) -> Bool {
  if seg.is_empty() ||
    seg.length() > 100 ||
    seg.has_prefix("-") ||
    seg.contains("..") {
    return false
  }
  for ch in seg {
    let ok = (ch >= 'a' && ch <= 'z') ||
      (ch >= 'A' && ch <= 'Z') ||
      (ch >= '0' && ch <= '9') ||
      ch == '-' ||
      ch == '_' ||
      ch == '.'
    if !ok {
      return false
    }
  }
  true
}

///|
/// Request payload for `POST /api/campaigns/:id/pr-status`.
#derive(Eq, Debug)
pub(all) struct PrStatusRefreshRequest {
  force : Bool
  pr_urls : Array[String]
}

///|
/// Response payload for `POST /api/campaigns/:id/pr-status`.
#derive(Eq, Debug)
pub(all) struct PrStatusRefreshResponse {
  statuses : Map[String, PrStatusSnapshot]
  observed_at : String
  live_available : Bool
  error : String
}

///|
pub impl ToJson for PrStatusSnapshot with fn to_json(self) {
  Json::object({
    "pr_url": Json::string(self.pr_url),
    "state": Json::string(self.state),
    "is_draft": Json::boolean(self.is_draft),
    "review_decision": Json::string(self.review_decision),
    "checks_state": Json::string(self.checks_state),
    "head_ref_oid": Json::string(self.head_ref_oid),
    "merged_at": Json::string(self.merged_at),
    "updated_at": Json::string(self.updated_at),
    "observed_at": Json::string(self.observed_at),
    "stale": Json::boolean(self.stale),
    "error": Json::string(self.error),
  })
}

///|
pub impl @json.FromJson for PrStatusSnapshot with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for PrStatusSnapshot")
  }
  {
    pr_url: json_str_field(obj, "pr_url", ""),
    state: json_str_field(obj, "state", "UNKNOWN"),
    is_draft: json_bool_field(obj, "is_draft", false),
    review_decision: json_str_field(obj, "review_decision", ""),
    checks_state: json_str_field(obj, "checks_state", "UNKNOWN"),
    head_ref_oid: json_str_field(obj, "head_ref_oid", ""),
    merged_at: json_str_field(obj, "merged_at", ""),
    updated_at: json_str_field(obj, "updated_at", ""),
    observed_at: json_str_field(obj, "observed_at", ""),
    stale: json_bool_field(obj, "stale", false),
    error: json_str_field(obj, "error", ""),
  }
}

///|
pub impl ToJson for PrStatusRefreshRequest with fn to_json(self) {
  Json::object({
    "force": Json::boolean(self.force),
    "pr_urls": Json::array(self.pr_urls.iter().map(Json::string).collect()),
  })
}

///|
pub impl @json.FromJson for PrStatusRefreshRequest with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for PrStatusRefreshRequest")
  }
  let pr_urls : Array[String] = match obj.get("pr_urls") {
    Some(v) => @json.from_json(v, path=path.add_key("pr_urls"))
    None => []
  }
  { force: json_bool_field(obj, "force", false), pr_urls, }
}

///|
pub impl ToJson for PrStatusRefreshResponse with fn to_json(self) {
  let map_obj : Map[String, Json] = Map([])
  for k, v in self.statuses {
    map_obj[k] = v.to_json()
  }
  Json::object({
    "statuses": Json::object(map_obj),
    "observed_at": Json::string(self.observed_at),
    "live_available": Json::boolean(self.live_available),
    "error": Json::string(self.error),
  })
}

///|
pub impl @json.FromJson for PrStatusRefreshResponse with fn from_json(
  json,
  path,
) {
  guard json is Object(obj) else {
    raise path.error("expected object for PrStatusRefreshResponse")
  }
  let statuses : Map[String, PrStatusSnapshot] = Map([])
  if obj.get("statuses") is Some(Object(smap)) {
    for k, v in smap {
      statuses[k] = @json.from_json(v, path=path.add_key("statuses").add_key(k))
    }
  }
  {
    statuses,
    observed_at: json_str_field(obj, "observed_at", ""),
    live_available: json_bool_field(obj, "live_available", false),
    error: json_str_field(obj, "error", ""),
  }
}

///|
pub extend PrStatusSnapshot with ToJson::{to_json}

///|
pub extend PrStatusSnapshot with @json.FromJson::{from_json}

///|
pub extend PrStatusRefreshRequest with ToJson::{to_json}

///|
pub extend PrStatusRefreshRequest with @json.FromJson::{from_json}

///|
pub extend PrStatusRefreshResponse with ToJson::{to_json}

///|
pub extend PrStatusRefreshResponse with @json.FromJson::{from_json}
