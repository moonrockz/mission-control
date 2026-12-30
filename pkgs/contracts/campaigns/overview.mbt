// Campaign context, charter, scope, operations, federated Mission Control link
// contracts, and redaction-safe live operational rollups for `hunt-bundle.v1`.
//
// Strictly isolated in `pkgs/contracts/campaigns` (zero `@app` dependency) so
// both server and web UI share identical DTOs, URL/subject validators, and
// redaction-safe rollup calculations.

///|
/// Optional campaign schedule window (`YYYY-MM-DD` strings; empty when unset).
#derive(Eq, Debug)
pub(all) struct CampaignWindow {
  start : String
  end : String
  review_date : String
}

///|
pub fn CampaignWindow::empty() -> CampaignWindow {
  { start: "", end: "", review_date: "", }
}

///|
pub fn CampaignWindow::is_empty(self : CampaignWindow) -> Bool {
  self.start.trim().is_empty() &&
  self.end.trim().is_empty() &&
  self.review_date.trim().is_empty()
}

///|
/// Per-severity SLA / remediation expectation declared under `scope.severity_policy`.
#derive(Eq, Debug)
pub(all) struct SeveritySlaPolicy {
  severity : String
  sla_days : Int32
  action : String
}

///|
/// Declared scope ("What's Included") for a campaign.
#derive(Eq, Debug)
pub(all) struct CampaignScope {
  repos : Array[String]
  surfaces : Array[String]
  include_rules : Array[String]
  exclude_rules : Array[String]
  sources : Array[String]
  severity_policy : Array[SeveritySlaPolicy]
}

///|
pub fn CampaignScope::empty() -> CampaignScope {
  {
    repos: [],
    surfaces: [],
    include_rules: [],
    exclude_rules: [],
    sources: [],
    severity_policy: [],
  }
}

///|
pub fn CampaignScope::is_empty(self : CampaignScope) -> Bool {
  self.repos.is_empty() &&
  self.surfaces.is_empty() &&
  self.include_rules.is_empty() &&
  self.exclude_rules.is_empty() &&
  self.sources.is_empty() &&
  self.severity_policy.is_empty()
}

///|
/// Declared operations ("How It's Run") for a campaign.
/// Note: `max_risk_extensions` is enforced by contract (`2`) and never
/// overridden by YAML to prevent split-brain policy display.
#derive(Eq, Debug)
pub(all) struct CampaignOperations {
  cadence : String
  triage_policy : String
  skills : Array[String]
}

///|
pub fn CampaignOperations::empty() -> CampaignOperations {
  { cadence: "", triage_policy: "", skills: [], }
}

///|
pub fn CampaignOperations::is_empty(self : CampaignOperations) -> Bool {
  self.cadence.trim().is_empty() &&
  self.triage_policy.trim().is_empty() &&
  self.skills.is_empty()
}

///|
/// A federated reference from a campaign to an existing Mission Control
/// primitive or external URL, mirroring `PlanningLink { path, target? }`.
///
/// `kind`: `"roadmap" | "milestone" | "workstream" | "knowledge" | "runbook" | "intent" | "spec" | "product" | "automation" | "external"`
/// `status`: `"resolved" | "cross_workspace" | "unresolved" | "unavailable" | "external" | "blocked"`
/// `source`: `"declared" | "ledger"`
#derive(Eq, Debug)
pub(all) struct ResolvedCampaignLink {
  kind : String
  target_ref : String
  label : String
  status : String
  source : String
  workspace_project : String
  workspace_name : String
  bundle_label : String
  document_path : String
  target_id : String
  archived : Bool
  reason : String
}

///|
pub fn ResolvedCampaignLink::display_label(
  self : ResolvedCampaignLink,
) -> String {
  if !self.label.trim().is_empty() {
    self.label.trim().to_owned()
  } else {
    self.target_ref
  }
}

///|
pub fn ResolvedCampaignLink::is_navigable(self : ResolvedCampaignLink) -> Bool {
  self.status == "resolved" || self.status == "cross_workspace"
}

///|
/// Read-only live match linking a campaign to an active/tracked Mission Control
/// `LiveRunLevel::Campaign` run, `WireEffortKind::Campaign` effort, or trigger.
#derive(Eq, Debug)
pub(all) struct CampaignLiveMatch {
  kind : String
  id : String
  title : String
  status : String
  workspace_project : String
  workspace_name : String
}

///|
/// Aggregate count for one canonical triage stage lane.
#derive(Eq, Debug)
pub(all) struct StageCount {
  stage : String
  label : String
  count : Int32
}

///|
/// Aggregate count for one severity tier (strictly non-redacted items).
#derive(Eq, Debug)
pub(all) struct SeverityCount {
  severity : String
  count : Int32
}

///|
/// Aggregate count for one area/group or repository hotspot (strictly non-redacted).
#derive(Eq, Debug)
pub(all) struct BucketCount {
  name : String
  count : Int32
}

///|
/// Computed SLA, expiry, extension-cap, and blocking-rule rollup counts.
#derive(Eq, Debug)
pub(all) struct CampaignSlaRollup {
  overdue_count : Int32
  due_soon_count : Int32
  missing_expiry_count : Int32
  policy_overdue_count : Int32
  extensions_at_cap_count : Int32
  blocking_findings_count : Int32
  redacted_excluded_count : Int32
}

///|
pub fn CampaignSlaRollup::empty() -> CampaignSlaRollup {
  {
    overdue_count: 0,
    due_soon_count: 0,
    missing_expiry_count: 0,
    policy_overdue_count: 0,
    extensions_at_cap_count: 0,
    blocking_findings_count: 0,
    redacted_excluded_count: 0,
  }
}

///|
/// Latest triage/campaign git commit metadata (strictly omits author email and
/// withholds non-ID-only subjects when redacted items exist).
#derive(Eq, Debug)
pub(all) struct CampaignCommitInfo {
  sha_short : String
  committed_at : String
  author_name : String
  subject : String
  subject_redacted : Bool
}

///|
/// Computed operational rollups derived per request from campaign items & git.
#derive(Eq, Debug)
pub(all) struct CampaignOverviewRollups {
  by_stage : Array[StageCount]
  by_severity : Array[SeverityCount]
  by_group : Array[BucketCount]
  by_repo : Array[BucketCount]
  other_groups_count : Int32
  other_repos_count : Int32
  sla : CampaignSlaRollup
  explain_diff_agent_configured : Bool
  latest_commit : CampaignCommitInfo?
}

///|
pub fn CampaignOverviewRollups::empty() -> CampaignOverviewRollups {
  {
    by_stage: [],
    by_severity: [],
    by_group: [],
    by_repo: [],
    other_groups_count: 0,
    other_repos_count: 0,
    sla: CampaignSlaRollup::empty(),
    explain_diff_agent_configured: false,
    latest_commit: None,
  }
}

///|
/// Complete Campaign Context & Overview payload attached to `CampaignDetail`.
#derive(Eq, Debug)
pub(all) struct CampaignOverview {
  declared : Bool
  summary : String
  status : String
  phase : String
  owners : Array[String]
  window : CampaignWindow
  effort_id : String
  charter_source_path : String
  charter_markdown : String
  charter_has_frontmatter : Bool
  charter_truncated : Bool
  scope : CampaignScope
  operations : CampaignOperations
  links : Array[ResolvedCampaignLink]
  live_matches : Array[CampaignLiveMatch]
  rollups : CampaignOverviewRollups
  problems : Array[String]
}

///|
pub fn CampaignOverview::empty() -> CampaignOverview {
  {
    declared: false,
    summary: "",
    status: "",
    phase: "",
    owners: [],
    window: CampaignWindow::empty(),
    effort_id: "",
    charter_source_path: "",
    charter_markdown: "",
    charter_has_frontmatter: false,
    charter_truncated: false,
    scope: CampaignScope::empty(),
    operations: CampaignOperations::empty(),
    links: [],
    live_matches: [],
    rollups: CampaignOverviewRollups::empty(),
    problems: [],
  }
}

// ---------------------------------------------------------------------------
// Shared validators & pure redaction-safe rollup calculations
// ---------------------------------------------------------------------------

///|
/// Returns true iff `url` is a strictly safe `http://` or `https://` URL
/// with a non-empty host and no whitespace, control chars, or unsafe scheme.
pub fn is_safe_http_url(raw : String) -> Bool {
  let url = raw.trim().to_owned()
  if url.is_empty() {
    return false
  }
  for ch in url {
    let code = ch.to_int()
    if code <= 0x20 || code == 0x7f {
      return false
    }
  }
  let lower = url.to_lower()
  let rest = if lower.has_prefix("https://") {
    url[8:].to_owned()
  } else if lower.has_prefix("http://") {
    url[7:].to_owned()
  } else {
    return false
  }
  if rest.is_empty() || rest.has_prefix("/") || rest.has_prefix("@") {
    return false
  }
  let host = match rest.split_once("/") {
    Some((h, _)) => h.to_owned()
    None => rest
  }
  !host.is_empty() && !host.contains("..")
}

///|
/// Normalizes a declared campaign status. Unknown values return `""`.
pub fn normalize_campaign_status(raw : String) -> String {
  match raw.trim().to_lower() {
    "planned" => "planned"
    "active" | "in_progress" | "running" => "active"
    "paused" | "on_hold" => "paused"
    "completed" | "done" | "closed" => "completed"
    "archived" => "archived"
    _ => ""
  }
}

///|
/// Human-readable label for a canonical campaign status.
pub fn campaign_status_label(status : String) -> String {
  match status {
    "planned" => "Planned"
    "active" => "Active"
    "paused" => "Paused"
    "completed" => "Completed"
    "archived" => "Archived"
    _ => ""
  }
}

///|
/// Normalizes a declared context link kind (accepting intuitive aliases).
pub fn normalize_link_kind(raw : String) -> String {
  match raw.trim().to_lower() {
    "roadmap" | "plan" => "roadmap"
    "milestone" => "milestone"
    "workstream" | "effort" => "workstream"
    "knowledge" | "kb" | "doc" | "charter" => "knowledge"
    "runbook" | "playbook" => "runbook"
    "intent" | "change" => "intent"
    "spec" | "openspec" => "spec"
    "product" => "product"
    "automation" | "trigger" | "workflow" => "automation"
    "external" | "url" | "link" => "external"
    _ => ""
  }
}

///|
/// Human-readable short prefix for a link kind chip.
pub fn link_kind_label(kind : String) -> String {
  match kind {
    "roadmap" => "Roadmap"
    "milestone" => "Milestone"
    "workstream" => "Workstream"
    "knowledge" => "Doc"
    "runbook" => "Runbook"
    "intent" => "Intent"
    "spec" => "Spec"
    "product" => "Product"
    "automation" => "Automation"
    "external" => "Link"
    _ => "Ref"
  }
}

///|
/// Priority rank for choosing which links appear in the compact Context Strip.
pub fn link_kind_priority(kind : String) -> Int32 {
  match kind {
    "roadmap" => 1
    "milestone" => 2
    "workstream" => 3
    "intent" => 4
    "spec" => 5
    "automation" => 6
    "runbook" => 7
    "knowledge" => 8
    "product" => 9
    "external" => 10
    _ => 99
  }
}

///|
fn is_ascii_digit(ch : Char) -> Bool {
  ch >= '0' && ch <= '9'
}

///|
/// Returns true iff `raw` is a valid `YYYY-MM-DD` calendar date string.
pub fn is_iso_date(raw : String) -> Bool {
  let s = raw.trim().to_owned()
  if s.length() != 10 {
    return false
  }
  let chars = s.to_array()
  if chars[4] != '-' || chars[7] != '-' {
    return false
  }
  for idx in [0, 1, 2, 3, 5, 6, 8, 9] {
    if !is_ascii_digit(chars[idx]) {
      return false
    }
  }
  let m = (chars[5].to_int() - '0'.to_int()) * 10 +
    (chars[6].to_int() - '0'.to_int())
  let d = (chars[8].to_int() - '0'.to_int()) * 10 +
    (chars[9].to_int() - '0'.to_int())
  m >= 1 && m <= 12 && d >= 1 && d <= 31
}

///|
fn days_in_month(year : Int32, month : Int32) -> Int32 {
  match month {
    1 | 3 | 5 | 7 | 8 | 10 | 12 => 31
    4 | 6 | 9 | 11 => 30
    2 =>
      if (year % 4 == 0 && year % 100 != 0) || year % 400 == 0 {
        29
      } else {
        28
      }
    _ => 30
  }
}

///|
fn pad_2(n : Int32) -> String {
  if n < 10 {
    "0" + n.to_string()
  } else {
    n.to_string()
  }
}

///|
fn pad_4(n : Int32) -> String {
  n.to_string().pad_start(4, '0')
}

///|
/// Adds `delta_days` (>= 0) to a valid `YYYY-MM-DD` ISO date string.
pub fn add_days_iso(base_iso : String, delta_days : Int32) -> String {
  if !is_iso_date(base_iso) || delta_days <= 0 {
    return base_iso.trim().to_owned()
  }
  let c = base_iso.trim().to_owned().to_array()
  let mut y = (c[0].to_int() - '0'.to_int()) * 1000 +
    (c[1].to_int() - '0'.to_int()) * 100 +
    (c[2].to_int() - '0'.to_int()) * 10 +
    (c[3].to_int() - '0'.to_int())
  let mut m = (c[5].to_int() - '0'.to_int()) * 10 +
    (c[6].to_int() - '0'.to_int())
  let mut d = (c[8].to_int() - '0'.to_int()) * 10 +
    (c[9].to_int() - '0'.to_int())
  let mut rem = delta_days
  while rem > 0 {
    let dim = days_in_month(y, m)
    if d + rem <= dim {
      d = d + rem
      rem = 0
    } else {
      rem = rem - (dim - d + 1)
      d = 1
      m = m + 1
      if m > 12 {
        m = 1
        y = y + 1
      }
    }
  }
  "\{pad_4(y)}-\{pad_2(m)}-\{pad_2(d)}"
}

///|
fn is_safe_id_token_char(ch : Char) -> Bool {
  (ch >= 'A' && ch <= 'Z') ||
  (ch >= 'a' && ch <= 'z') ||
  (ch >= '0' && ch <= '9') ||
  ch == '-' ||
  ch == '_' ||
  ch == '.'
}

///|
/// Strictly verifies whether a git commit subject conforms to our ID-only
/// triage commit format (`triage(campaigns): update N item(s) (ID1, ID2, +M more)`).
/// Prevents hand-authored commits with redacted titles from leaking into Overview.
pub fn is_safe_id_only_subject(raw : String) -> Bool {
  let s = raw.trim().to_owned()
  let prefix = "triage(campaigns): update "
  guard s.strip_prefix(prefix) is Some(rest_v) else { return false }
  let rest = rest_v.to_owned()
  if rest == "0 items" {
    return true
  }
  guard rest.split_once(" ") is Some((num_v, after_num_v)) else { return false }
  let num_s = num_v.to_owned()
  if num_s.is_empty() || !num_s.iter().all(is_ascii_digit) {
    return false
  }
  let after_num = after_num_v.to_owned()
  let inner_opt = match after_num.strip_prefix("item (") {
    Some(v) => Some(v)
    None => after_num.strip_prefix("items (")
  }
  guard inner_opt is Some(inner_v) else { return false }
  guard inner_v.strip_suffix(")") is Some(body_v) else { return false }
  let body = body_v.to_owned()
  if body.is_empty() {
    return false
  }
  let parts = body.split(", ").to_array()
  if parts.is_empty() {
    return false
  }
  for i = 0; i < parts.length(); i = i + 1 {
    let part = parts[i].to_owned()
    if i == parts.length() - 1 &&
      part.has_prefix("+") &&
      part.has_suffix(" more") {
      let digits = part[1:part.length() - 5].to_owned()
      if digits.is_empty() || !digits.iter().all(is_ascii_digit) {
        return false
      }
      continue
    }
    if part.is_empty() || !part.iter().all(is_safe_id_token_char) {
      return false
    }
  }
  true
}

///|
/// Structural redaction projection: holds ONLY safe aggregate dimensions.
/// Intentionally omits `id`, `title`, `rel_path`, `symptom`, `impact`,
/// `owner`, and `reason` so sensitive text can never enter rollup output.
priv struct SignalRow {
  stage : String
  severity_bucket : String
  severity_rank : Int32
  group : String
  repo : String
  age_days : Int32
  redacted : Bool
  superseded : Bool
  blocking_findings : Int32
}

///|
fn canonical_severity_bucket(raw : String) -> (String, Int32) {
  match raw.trim().to_upper() {
    "CRITICAL" => ("CRITICAL", 4)
    "MAJOR" | "HIGH" => ("MAJOR", 3)
    "MINOR" | "MEDIUM" => ("MINOR", 2)
    "LOW" | "INFO" => ("LOW", 1)
    _ => ("UNSPECIFIED", 0)
  }
}

///|
fn top_buckets(
  counts : Map[String, Int32],
  limit : Int32,
) -> (Array[BucketCount], Int32) {
  let pairs : Array[BucketCount] = []
  for name, count in counts {
    pairs.push({ name, count, })
  }
  pairs.sort_by(fn(a, b) {
    let c = b.count.compare(a.count)
    if c != 0 {
      c
    } else {
      a.name.compare(b.name)
    }
  })
  let out : Array[BucketCount] = []
  let mut other : Int32 = 0
  for i = 0; i < pairs.length(); i = i + 1 {
    if i < limit {
      out.push(pairs[i])
    } else {
      other = other + pairs[i].count
    }
  }
  (out, other)
}

///|
/// Pure, redaction-safe rollup calculation shared by server and unit tests.
///
/// Redaction invariants:
/// - `by_stage` counts all non-superseded items (safe high-level lane totals).
/// - `by_severity`, `by_group`, `by_repo`, and `policy_overdue_count` strictly
///   exclude `redacted: true` rows (small-cell protection) and report the
///   exact excluded count in `sla.redacted_excluded_count`.
pub fn compute_overview_rollups(
  items : Array[CampaignItem],
  commitments : Array[CommitmentRow],
  scope : CampaignScope,
  today : String,
  explain_diff_agent_configured~ : Bool = false,
  latest_commit~ : CampaignCommitInfo? = None,
) -> CampaignOverviewRollups {
  let rows : Array[SignalRow] = []
  for item in items {
    let superseded = item.state.trim().to_lower() == "superseded" ||
      !item.merged_into.is_empty()
    let (sev_bucket, sev_rank) = canonical_severity_bucket(item.severity)
    let mut blocking : Int32 = 0
    for f in item.findings {
      if f.blocking {
        blocking = blocking + 1
      }
    }
    rows.push({
      stage: item.stage,
      severity_bucket: sev_bucket,
      severity_rank: sev_rank,
      group: item.group.trim().to_owned(),
      repo: item.repo.trim().to_owned(),
      age_days: item.age_days,
      redacted: item.redacted,
      superseded,
      blocking_findings: blocking,
    })
  }
  let stage_order : Array[String] = [
    "needs_decision", "approved", "in_progress", "accepted_risk", "deferred", "closed",
    "unmapped",
  ]
  let stage_counts : Map[String, Int32] = Map([])
  let sev_counts : Map[String, Int32] = Map([])
  let group_counts : Map[String, Int32] = Map([])
  let repo_counts : Map[String, Int32] = Map([])
  let policy_days_by_rank : Map[Int32, Int32] = Map([])
  for pol in scope.severity_policy {
    if pol.sla_days > 0 {
      let (_, r) = canonical_severity_bucket(pol.severity)
      if r > 0 {
        policy_days_by_rank[r] = pol.sla_days
      }
    }
  }
  let mut redacted_excluded_count : Int32 = 0
  let mut policy_overdue_count : Int32 = 0
  let mut blocking_findings_count : Int32 = 0
  for row in rows {
    if row.superseded {
      continue
    }
    stage_counts[row.stage] = stage_counts.get(row.stage).unwrap_or(0) + 1
    blocking_findings_count = blocking_findings_count + row.blocking_findings
    if row.redacted {
      redacted_excluded_count = redacted_excluded_count + 1
      continue
    }
    sev_counts[row.severity_bucket] = sev_counts
      .get(row.severity_bucket)
      .unwrap_or(0) +
      1
    if !row.group.is_empty() {
      group_counts[row.group] = group_counts.get(row.group).unwrap_or(0) + 1
    }
    if !row.repo.is_empty() {
      repo_counts[row.repo] = repo_counts.get(row.repo).unwrap_or(0) + 1
    }
    if row.stage != "closed" &&
      row.stage != "accepted_risk" &&
      row.stage != "deferred" {
      if policy_days_by_rank.get(row.severity_rank) is Some(limit_days) {
        if row.age_days > limit_days {
          policy_overdue_count = policy_overdue_count + 1
        }
      }
    }
  }
  let by_stage : Array[StageCount] = []
  for st in stage_order {
    let n = stage_counts.get(st).unwrap_or(0)
    if st != "unmapped" || n > 0 {
      by_stage.push({ stage: st, label: stage_label(st), count: n, })
    }
  }
  let sev_order : Array[String] = [
    "CRITICAL", "MAJOR", "MINOR", "LOW", "UNSPECIFIED",
  ]
  let by_severity : Array[SeverityCount] = []
  for sev in sev_order {
    let n = sev_counts.get(sev).unwrap_or(0)
    if n > 0 {
      by_severity.push({ severity: sev, count: n, })
    }
  }
  let (by_group, other_groups_count) = top_buckets(group_counts, 8)
  let (by_repo, other_repos_count) = top_buckets(repo_counts, 8)
  // Commitment SLA rollups against UTC today (YYYY-MM-DD)
  let has_today = is_iso_date(today)
  let clean_today = today.trim().to_owned()
  let soon_cutoff = if has_today { add_days_iso(clean_today, 14) } else { "" }
  let mut overdue_count : Int32 = 0
  let mut due_soon_count : Int32 = 0
  let mut missing_expiry_count : Int32 = 0
  let mut extensions_at_cap_count : Int32 = 0
  for row in commitments {
    if row.must_decide_again || row.extended_count >= max_risk_extensions {
      extensions_at_cap_count = extensions_at_cap_count + 1
    }
    let exp = row.expires_on.trim().to_owned()
    if exp.is_empty() {
      if row.kind == "accepted_risk" {
        missing_expiry_count = missing_expiry_count + 1
      }
    } else if has_today && is_iso_date(exp) {
      if exp < clean_today {
        overdue_count = overdue_count + 1
      } else if exp <= soon_cutoff {
        due_soon_count = due_soon_count + 1
      }
    }
  }
  {
    by_stage,
    by_severity,
    by_group,
    by_repo,
    other_groups_count,
    other_repos_count,
    sla: {
      overdue_count,
      due_soon_count,
      missing_expiry_count,
      policy_overdue_count,
      extensions_at_cap_count,
      blocking_findings_count,
      redacted_excluded_count,
    },
    explain_diff_agent_configured,
    latest_commit,
  }
}

// ---------------------------------------------------------------------------
// JSON serialization & deserialization (backwards-compatible defaults)
// ---------------------------------------------------------------------------

///|
fn json_str_array(obj : Map[String, Json], key : String) -> Array[String] {
  match obj.get(key) {
    Some(Array(arr)) => {
      let out : Array[String] = []
      for item in arr {
        if item is String(s) {
          out.push(s)
        }
      }
      out
    }
    _ => []
  }
}

///|
pub impl ToJson for CampaignWindow with fn to_json(self) {
  Json::object({
    "start": Json::string(self.start),
    "end": Json::string(self.end),
    "review_date": Json::string(self.review_date),
  })
}

///|
pub impl @json.FromJson for CampaignWindow with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for CampaignWindow")
  }
  {
    start: json_str_field(obj, "start", ""),
    end: json_str_field(obj, "end", ""),
    review_date: json_str_field(obj, "review_date", ""),
  }
}

///|
pub impl ToJson for SeveritySlaPolicy with fn to_json(self) {
  Json::object({
    "severity": Json::string(self.severity),
    "sla_days": @json.to_json(self.sla_days),
    "action": Json::string(self.action),
  })
}

///|
pub impl @json.FromJson for SeveritySlaPolicy with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for SeveritySlaPolicy")
  }
  {
    severity: json_str_field(obj, "severity", ""),
    sla_days: json_int_field(obj, "sla_days", 0),
    action: json_str_field(obj, "action", ""),
  }
}

///|
pub impl ToJson for CampaignScope with fn to_json(self) {
  Json::object({
    "repos": Json::array(self.repos.iter().map(Json::string).collect()),
    "surfaces": Json::array(self.surfaces.iter().map(Json::string).collect()),
    "include": Json::array(
      self.include_rules.iter().map(Json::string).collect(),
    ),
    "exclude": Json::array(
      self.exclude_rules.iter().map(Json::string).collect(),
    ),
    "sources": Json::array(self.sources.iter().map(Json::string).collect()),
    "severity_policy": Json::array(
      self.severity_policy.iter().map(p => p.to_json()).collect(),
    ),
  })
}

///|
pub impl @json.FromJson for CampaignScope with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for CampaignScope")
  }
  let severity_policy : Array[SeveritySlaPolicy] = match
    obj.get("severity_policy") {
    Some(v) => @json.from_json(v, path=path.add_key("severity_policy"))
    None => []
  }
  {
    repos: json_str_array(obj, "repos"),
    surfaces: json_str_array(obj, "surfaces"),
    include_rules: json_str_array(obj, "include"),
    exclude_rules: json_str_array(obj, "exclude"),
    sources: json_str_array(obj, "sources"),
    severity_policy,
  }
}

///|
pub impl ToJson for CampaignOperations with fn to_json(self) {
  Json::object({
    "cadence": Json::string(self.cadence),
    "triage_policy": Json::string(self.triage_policy),
    "skills": Json::array(self.skills.iter().map(Json::string).collect()),
  })
}

///|
pub impl @json.FromJson for CampaignOperations with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for CampaignOperations")
  }
  {
    cadence: json_str_field(obj, "cadence", ""),
    triage_policy: json_str_field(obj, "triage_policy", ""),
    skills: json_str_array(obj, "skills"),
  }
}

///|
pub impl ToJson for ResolvedCampaignLink with fn to_json(self) {
  Json::object({
    "kind": Json::string(self.kind),
    "target_ref": Json::string(self.target_ref),
    "label": Json::string(self.label),
    "status": Json::string(self.status),
    "source": Json::string(self.source),
    "workspace_project": Json::string(self.workspace_project),
    "workspace_name": Json::string(self.workspace_name),
    "bundle_label": Json::string(self.bundle_label),
    "document_path": Json::string(self.document_path),
    "target_id": Json::string(self.target_id),
    "archived": Json::boolean(self.archived),
    "reason": Json::string(self.reason),
  })
}

///|
pub impl @json.FromJson for ResolvedCampaignLink with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for ResolvedCampaignLink")
  }
  {
    kind: json_str_field(obj, "kind", ""),
    target_ref: json_str_field(obj, "target_ref", ""),
    label: json_str_field(obj, "label", ""),
    status: json_str_field(obj, "status", "unresolved"),
    source: json_str_field(obj, "source", "declared"),
    workspace_project: json_str_field(obj, "workspace_project", ""),
    workspace_name: json_str_field(obj, "workspace_name", ""),
    bundle_label: json_str_field(obj, "bundle_label", ""),
    document_path: json_str_field(obj, "document_path", ""),
    target_id: json_str_field(obj, "target_id", ""),
    archived: json_bool_field(obj, "archived", false),
    reason: json_str_field(obj, "reason", ""),
  }
}

///|
pub impl ToJson for CampaignLiveMatch with fn to_json(self) {
  Json::object({
    "kind": Json::string(self.kind),
    "id": Json::string(self.id),
    "title": Json::string(self.title),
    "status": Json::string(self.status),
    "workspace_project": Json::string(self.workspace_project),
    "workspace_name": Json::string(self.workspace_name),
  })
}

///|
pub impl @json.FromJson for CampaignLiveMatch with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for CampaignLiveMatch")
  }
  {
    kind: json_str_field(obj, "kind", ""),
    id: json_str_field(obj, "id", ""),
    title: json_str_field(obj, "title", ""),
    status: json_str_field(obj, "status", ""),
    workspace_project: json_str_field(obj, "workspace_project", ""),
    workspace_name: json_str_field(obj, "workspace_name", ""),
  }
}

///|
pub impl ToJson for StageCount with fn to_json(self) {
  Json::object({
    "stage": Json::string(self.stage),
    "label": Json::string(self.label),
    "count": @json.to_json(self.count),
  })
}

///|
pub impl @json.FromJson for StageCount with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for StageCount")
  }
  let stage = json_str_field(obj, "stage", "")
  {
    stage,
    label: json_str_field(obj, "label", stage_label(stage)),
    count: json_int_field(obj, "count", 0),
  }
}

///|
pub impl ToJson for SeverityCount with fn to_json(self) {
  Json::object({
    "severity": Json::string(self.severity),
    "count": @json.to_json(self.count),
  })
}

///|
pub impl @json.FromJson for SeverityCount with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for SeverityCount")
  }
  {
    severity: json_str_field(obj, "severity", ""),
    count: json_int_field(obj, "count", 0),
  }
}

///|
pub impl ToJson for BucketCount with fn to_json(self) {
  Json::object({
    "name": Json::string(self.name),
    "count": @json.to_json(self.count),
  })
}

///|
pub impl @json.FromJson for BucketCount with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for BucketCount")
  }
  {
    name: json_str_field(obj, "name", ""),
    count: json_int_field(obj, "count", 0),
  }
}

///|
pub impl ToJson for CampaignSlaRollup with fn to_json(self) {
  Json::object({
    "overdue_count": @json.to_json(self.overdue_count),
    "due_soon_count": @json.to_json(self.due_soon_count),
    "missing_expiry_count": @json.to_json(self.missing_expiry_count),
    "policy_overdue_count": @json.to_json(self.policy_overdue_count),
    "extensions_at_cap_count": @json.to_json(self.extensions_at_cap_count),
    "blocking_findings_count": @json.to_json(self.blocking_findings_count),
    "redacted_excluded_count": @json.to_json(self.redacted_excluded_count),
  })
}

///|
pub impl @json.FromJson for CampaignSlaRollup with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for CampaignSlaRollup")
  }
  {
    overdue_count: json_int_field(obj, "overdue_count", 0),
    due_soon_count: json_int_field(obj, "due_soon_count", 0),
    missing_expiry_count: json_int_field(obj, "missing_expiry_count", 0),
    policy_overdue_count: json_int_field(obj, "policy_overdue_count", 0),
    extensions_at_cap_count: json_int_field(obj, "extensions_at_cap_count", 0),
    blocking_findings_count: json_int_field(obj, "blocking_findings_count", 0),
    redacted_excluded_count: json_int_field(obj, "redacted_excluded_count", 0),
  }
}

///|
pub impl ToJson for CampaignCommitInfo with fn to_json(self) {
  Json::object({
    "sha_short": Json::string(self.sha_short),
    "committed_at": Json::string(self.committed_at),
    "author_name": Json::string(self.author_name),
    "subject": Json::string(self.subject),
    "subject_redacted": Json::boolean(self.subject_redacted),
  })
}

///|
pub impl @json.FromJson for CampaignCommitInfo with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for CampaignCommitInfo")
  }
  {
    sha_short: json_str_field(obj, "sha_short", ""),
    committed_at: json_str_field(obj, "committed_at", ""),
    author_name: json_str_field(obj, "author_name", ""),
    subject: json_str_field(obj, "subject", ""),
    subject_redacted: json_bool_field(obj, "subject_redacted", false),
  }
}

///|
pub impl ToJson for CampaignOverviewRollups with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    (
      "by_stage",
      Json::array(self.by_stage.iter().map(s => s.to_json()).collect()),
    ),
    (
      "by_severity",
      Json::array(self.by_severity.iter().map(s => s.to_json()).collect()),
    ),
    (
      "by_group",
      Json::array(self.by_group.iter().map(b => b.to_json()).collect()),
    ),
    (
      "by_repo",
      Json::array(self.by_repo.iter().map(b => b.to_json()).collect()),
    ),
    ("other_groups_count", @json.to_json(self.other_groups_count)),
    ("other_repos_count", @json.to_json(self.other_repos_count)),
    ("sla", self.sla.to_json()),
    (
      "explain_diff_agent_configured",
      Json::boolean(self.explain_diff_agent_configured),
    ),
  ])
  if self.latest_commit is Some(c) {
    obj["latest_commit"] = c.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for CampaignOverviewRollups with fn from_json(
  json,
  path,
) {
  guard json is Object(obj) else {
    raise path.error("expected object for CampaignOverviewRollups")
  }
  let by_stage : Array[StageCount] = match obj.get("by_stage") {
    Some(v) => @json.from_json(v, path=path.add_key("by_stage"))
    None => []
  }
  let by_severity : Array[SeverityCount] = match obj.get("by_severity") {
    Some(v) => @json.from_json(v, path=path.add_key("by_severity"))
    None => []
  }
  let by_group : Array[BucketCount] = match obj.get("by_group") {
    Some(v) => @json.from_json(v, path=path.add_key("by_group"))
    None => []
  }
  let by_repo : Array[BucketCount] = match obj.get("by_repo") {
    Some(v) => @json.from_json(v, path=path.add_key("by_repo"))
    None => []
  }
  let sla : CampaignSlaRollup = match obj.get("sla") {
    Some(v) => @json.from_json(v, path=path.add_key("sla"))
    None => CampaignSlaRollup::empty()
  }
  let latest_commit : CampaignCommitInfo? = match obj.get("latest_commit") {
    Some(Null) | None => None
    Some(v) => Some(@json.from_json(v, path=path.add_key("latest_commit")))
  }
  {
    by_stage,
    by_severity,
    by_group,
    by_repo,
    other_groups_count: json_int_field(obj, "other_groups_count", 0),
    other_repos_count: json_int_field(obj, "other_repos_count", 0),
    sla,
    explain_diff_agent_configured: json_bool_field(
      obj, "explain_diff_agent_configured", false,
    ),
    latest_commit,
  }
}

///|
pub impl ToJson for CampaignOverview with fn to_json(self) {
  Json::object({
    "declared": Json::boolean(self.declared),
    "summary": Json::string(self.summary),
    "status": Json::string(self.status),
    "phase": Json::string(self.phase),
    "owners": Json::array(self.owners.iter().map(Json::string).collect()),
    "window": self.window.to_json(),
    "effort_id": Json::string(self.effort_id),
    "charter_source_path": Json::string(self.charter_source_path),
    "charter_markdown": Json::string(self.charter_markdown),
    "charter_has_frontmatter": Json::boolean(self.charter_has_frontmatter),
    "charter_truncated": Json::boolean(self.charter_truncated),
    "scope": self.scope.to_json(),
    "operations": self.operations.to_json(),
    "links": Json::array(self.links.iter().map(l => l.to_json()).collect()),
    "live_matches": Json::array(
      self.live_matches.iter().map(m => m.to_json()).collect(),
    ),
    "rollups": self.rollups.to_json(),
    "problems": Json::array(self.problems.iter().map(Json::string).collect()),
  })
}

///|
pub impl @json.FromJson for CampaignOverview with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for CampaignOverview")
  }
  let window : CampaignWindow = match obj.get("window") {
    Some(v) => @json.from_json(v, path=path.add_key("window"))
    None => CampaignWindow::empty()
  }
  let scope : CampaignScope = match obj.get("scope") {
    Some(v) => @json.from_json(v, path=path.add_key("scope"))
    None => CampaignScope::empty()
  }
  let operations : CampaignOperations = match obj.get("operations") {
    Some(v) => @json.from_json(v, path=path.add_key("operations"))
    None => CampaignOperations::empty()
  }
  let links : Array[ResolvedCampaignLink] = match obj.get("links") {
    Some(v) => @json.from_json(v, path=path.add_key("links"))
    None => []
  }
  let live_matches : Array[CampaignLiveMatch] = match obj.get("live_matches") {
    Some(v) => @json.from_json(v, path=path.add_key("live_matches"))
    None => []
  }
  let rollups : CampaignOverviewRollups = match obj.get("rollups") {
    Some(v) => @json.from_json(v, path=path.add_key("rollups"))
    None => CampaignOverviewRollups::empty()
  }
  {
    declared: json_bool_field(obj, "declared", false),
    summary: json_str_field(obj, "summary", ""),
    status: json_str_field(obj, "status", ""),
    phase: json_str_field(obj, "phase", ""),
    owners: json_str_array(obj, "owners"),
    window,
    effort_id: json_str_field(obj, "effort_id", ""),
    charter_source_path: json_str_field(obj, "charter_source_path", ""),
    charter_markdown: json_str_field(obj, "charter_markdown", ""),
    charter_has_frontmatter: json_bool_field(
      obj, "charter_has_frontmatter", false,
    ),
    charter_truncated: json_bool_field(obj, "charter_truncated", false),
    scope,
    operations,
    links,
    live_matches,
    rollups,
    problems: json_str_array(obj, "problems"),
  }
}

///|
pub extend CampaignWindow with ToJson::{to_json}

///|
pub extend CampaignWindow with @json.FromJson::{from_json}

///|
pub extend SeveritySlaPolicy with ToJson::{to_json}

///|
pub extend SeveritySlaPolicy with @json.FromJson::{from_json}

///|
pub extend CampaignScope with ToJson::{to_json}

///|
pub extend CampaignScope with @json.FromJson::{from_json}

///|
pub extend CampaignOperations with ToJson::{to_json}

///|
pub extend CampaignOperations with @json.FromJson::{from_json}

///|
pub extend ResolvedCampaignLink with ToJson::{to_json}

///|
pub extend ResolvedCampaignLink with @json.FromJson::{from_json}

///|
pub extend CampaignLiveMatch with ToJson::{to_json}

///|
pub extend CampaignLiveMatch with @json.FromJson::{from_json}

///|
pub extend StageCount with ToJson::{to_json}

///|
pub extend StageCount with @json.FromJson::{from_json}

///|
pub extend SeverityCount with ToJson::{to_json}

///|
pub extend SeverityCount with @json.FromJson::{from_json}

///|
pub extend BucketCount with ToJson::{to_json}

///|
pub extend BucketCount with @json.FromJson::{from_json}

///|
pub extend CampaignSlaRollup with ToJson::{to_json}

///|
pub extend CampaignSlaRollup with @json.FromJson::{from_json}

///|
pub extend CampaignCommitInfo with ToJson::{to_json}

///|
pub extend CampaignCommitInfo with @json.FromJson::{from_json}

///|
pub extend CampaignOverviewRollups with ToJson::{to_json}

///|
pub extend CampaignOverviewRollups with @json.FromJson::{from_json}

///|
pub extend CampaignOverview with ToJson::{to_json}

///|
pub extend CampaignOverview with @json.FromJson::{from_json}
