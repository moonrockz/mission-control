// Typed Phase 3 contracts for `Delivery > Campaigns`:
// - D17 per-kind post-deploy verification (`VerificationAttestation`, `verification_policy_for_kind`)
// - Health tab report (`CampaignHealthReport`, `compute_campaign_health`) strictly
//   excluding superseded items from closures and gating forecasts until >= 30 real closures
// - D8 Repo × Kind readiness matrix (`RepoKindCell`)
// - Redaction-safe CLI & Web briefing export (`CampaignBriefing`, `format_briefing_slack_json`,
//   `format_briefing_markdown`, `format_briefing_json`) — strictly IDs & counts only!

///|
/// Minimum real (non-superseded) closures required before showing a forecast.
pub let min_closures_for_forecast : Int32 = 30

///|
/// Human-owned post-deploy verification attestation persisted in `triage.verification:`.
#derive(Eq, Debug)
pub(all) struct VerificationAttestation {
  method_ : String
  validation_evidence : String
  verified_by : String
  verified_at : String
  deploy_sha : String
  note : String
}

///|
pub fn VerificationAttestation::empty() -> VerificationAttestation {
  {
    method_: "manual_attestation",
    validation_evidence: "",
    verified_by: "",
    verified_at: "",
    deploy_sha: "",
    note: "",
  }
}

///|
/// Returns `(required_method, policy_description)` for a campaign item kind (D17).
/// Observability & monitoring gaps require manual attestation + dashboard/alert evidence
/// URL because automated post-deploy telemetry cannot verify missing telemetry itself.
pub fn verification_policy_for_kind(kind : String) -> (String, String) {
  match kind.trim().to_lower() {
    "observability_gap" | "observability" =>
      (
        "manual_attestation", "Manual attestation + dashboard/telemetry evidence URL (https://)",
      )
    "monitoring_gap" | "monitoring" =>
      (
        "manual_attestation", "Manual attestation + alert rule / monitor URL (https://)",
      )
    "security" =>
      (
        "manual_attestation", "Security verification attestation + scan/retest evidence URL (https://)",
      )
    "bug" =>
      (
        "telemetry_or_attestation", "Post-deploy telemetry link or manual verification evidence URL (https://)",
      )
    _ =>
      (
        "manual_attestation", "Manual verification attestation + validation evidence URL (https://)",
      )
  }
}

///|
/// Validates a `VerificationAttestation` at write time.
/// Enforces strict `https://` evidence URL (never `javascript:` or blank)
/// and non-empty actor & note for manual attestations.
pub fn validate_verification(att : VerificationAttestation) -> Array[String] {
  let errors : Array[String] = []
  let url = att.validation_evidence.trim().to_owned()
  let method_ = att.method_.trim().to_lower().to_owned()
  if !url.has_prefix("https://") || url.length() <= 10 || url.contains(" ") {
    errors.push(
      "Verification requires a valid https:// validation_evidence URL.",
    )
  }
  if method_ != "manual_attestation" &&
    method_ != "telemetry_query" &&
    method_ != "telemetry_or_attestation" {
    errors.push("Unknown verification method '\{att.method_}'.")
  }
  if att.verified_by.trim().is_empty() {
    errors.push("Verification requires verified_by (actor name or handle).")
  }
  if method_ == "manual_attestation" && att.note.trim().is_empty() {
    errors.push("Manual attestation requires a short verification note.")
  }
  errors
}

///|
/// Per-kind closure and verification coverage row for the Health tab.
#derive(Eq, Debug)
pub(all) struct HealthKindRow {
  kind : String
  total : Int32
  closed : Int32
  verified : Int32
  verification_policy : String
}

///|
/// D8 Architect `repo × kind` readiness matrix cell.
#derive(Eq, Debug)
pub(all) struct RepoKindCell {
  repo : String
  kind : String
  open_count : Int32
  closed_count : Int32
  verified_count : Int32
}

///|
/// Honest Health tab report strictly excluding superseded items from closures
/// and gating forecasts until `real_closures >= 30`.
#derive(Eq, Debug)
pub(all) struct CampaignHealthReport {
  active_total : Int32
  superseded_excluded : Int32
  real_closures : Int32
  verified_closures : Int32
  open_active : Int32
  forecast_eligible : Bool
  min_closures_for_forecast : Int32
  forecast_message : String
  aging_ok : Int32
  aging_amber : Int32
  aging_red : Int32
  redacted_count : Int32
  by_kind : Array[HealthKindRow]
  repo_kind_matrix : Array[RepoKindCell]
}

///|
pub fn CampaignHealthReport::empty() -> CampaignHealthReport {
  {
    active_total: 0,
    superseded_excluded: 0,
    real_closures: 0,
    verified_closures: 0,
    open_active: 0,
    forecast_eligible: false,
    min_closures_for_forecast,
    forecast_message: "Forecast locked: 0 / 30 real closures required (superseded items excluded).",
    aging_ok: 0,
    aging_amber: 0,
    aging_red: 0,
    redacted_count: 0,
    by_kind: [],
    repo_kind_matrix: [],
  }
}

///|
/// Computes the Health report directly from campaign items.
/// Strictly excludes superseded items (`state == "superseded" || !merged_into.is_empty()`)
/// from `active_total`, `real_closures`, and `verified_closures`!
pub fn compute_campaign_health(
  items : Array[CampaignItem],
) -> CampaignHealthReport {
  let mut active_total = 0
  let mut superseded_excluded = 0
  let mut real_closures = 0
  let mut verified_closures = 0
  let mut aging_ok = 0
  let mut aging_amber = 0
  let mut aging_red = 0
  let mut redacted_count = 0
  let kind_counts : Map[String, (Int32, Int32, Int32)] = Map([])
  let rk_counts : Map[String, (String, String, Int32, Int32, Int32)] = Map([])
  for item in items {
    if item.redacted {
      redacted_count = redacted_count + 1
    }
    let is_superseded = item.state.trim().to_lower() == "superseded" ||
      !item.merged_into.trim().is_empty()
    if is_superseded {
      superseded_excluded = superseded_excluded + 1
      continue
    }
    active_total = active_total + 1
    let eff_stage = if !item.triage.status.trim().is_empty() {
      stage_of(item.triage.status)
    } else {
      item.stage
    }
    let is_closed = eff_stage == "closed"
    let is_verified = item.triage.verification is Some(_)
    if is_closed {
      real_closures = real_closures + 1
      if is_verified {
        verified_closures = verified_closures + 1
      }
    } else {
      match item.aging {
        Some(ag) =>
          match ag.level {
            "red" => aging_red = aging_red + 1
            "amber" => aging_amber = aging_amber + 1
            _ => aging_ok = aging_ok + 1
          }
        None => aging_ok = aging_ok + 1
      }
    }
    let kind_key = if item.kind.trim().is_empty() {
      "bug"
    } else {
      item.kind.trim().to_lower().to_owned()
    }
    let (kt, kc, kv) = kind_counts.get(kind_key).unwrap_or((0, 0, 0))
    kind_counts[kind_key] = (
      kt + 1,
      if is_closed {
        kc + 1
      } else {
        kc
      },
      if is_verified {
        kv + 1
      } else {
        kv
      },
    )
    let repo_key = if item.repo.trim().is_empty() {
      "(unassigned)"
    } else {
      item.repo.trim().to_owned()
    }
    let cell_key = repo_key + "\u{1f}" + kind_key
    let (_, _, ro, rc, rv) = rk_counts
      .get(cell_key)
      .unwrap_or((repo_key, kind_key, 0, 0, 0))
    rk_counts[cell_key] = (
      repo_key,
      kind_key,
      if is_closed {
        ro
      } else {
        ro + 1
      },
      if is_closed {
        rc + 1
      } else {
        rc
      },
      if is_verified {
        rv + 1
      } else {
        rv
      },
    )
  }
  let open_active = active_total - real_closures
  let forecast_eligible = real_closures >= min_closures_for_forecast
  let forecast_message = if forecast_eligible {
    let pct = if active_total > 0 {
      real_closures * 100 / active_total
    } else {
      100
    }
    "Forecast unlocked (\{real_closures} real closures, \{pct}% complete; \{superseded_excluded} superseded excluded)."
  } else {
    "Forecast locked: \{real_closures} / \{min_closures_for_forecast} real closures required (superseded items excluded)."
  }
  let by_kind : Array[HealthKindRow] = []
  for k, v in kind_counts {
    let (total, closed, verified) = v
    let (_, policy) = verification_policy_for_kind(k)
    by_kind.push({
      kind: k,
      total,
      closed,
      verified,
      verification_policy: policy,
    })
  }
  by_kind.sort_by((a, b) => {
    let t = b.total.compare(a.total)
    if t != 0 {
      t
    } else {
      a.kind.compare(b.kind)
    }
  })
  let repo_kind_matrix : Array[RepoKindCell] = []
  for _, v in rk_counts {
    let (repo, kind, open_count, closed_count, verified_count) = v
    repo_kind_matrix.push({
      repo,
      kind,
      open_count,
      closed_count,
      verified_count,
    })
  }
  repo_kind_matrix.sort_by((a, b) => {
    let r = a.repo.compare(b.repo)
    if r != 0 {
      r
    } else {
      a.kind.compare(b.kind)
    }
  })
  {
    active_total,
    superseded_excluded,
    real_closures,
    verified_closures,
    open_active,
    forecast_eligible,
    min_closures_for_forecast,
    forecast_message,
    aging_ok,
    aging_amber,
    aging_red,
    redacted_count,
    by_kind,
    repo_kind_matrix,
  }
}

///|
/// Redaction-safe Campaign Briefing DTO shared by the CLI (`mission-control campaign briefing`),
/// server endpoint (`GET /api/campaigns/:id/briefing`), and Web UI Health export bar.
/// Strictly carries IDs & counts ONLY — NEVER includes item titles or body text!
#derive(Eq, Debug)
pub(all) struct CampaignBriefing {
  campaign_id : String
  campaign_title : String
  generated_at : String
  active_items : Int32
  superseded_excluded : Int32
  needs_decision_count : Int32
  resurfaced_count : Int32
  expiring_soon_count : Int32
  stalled_prs_count : Int32
  real_closures : Int32
  verified_closures : Int32
  redacted_count : Int32
  unmatched_support_reports : Int32
  waiting_item_ids : Array[String]
  expiring_item_ids : Array[String]
  resurfaced_item_ids : Array[String]
  stalled_pr_item_ids : Array[String]
}

///|
/// Builds a strictly redaction-safe `CampaignBriefing` (IDs & counts only) from `CampaignDetail`.
pub fn build_campaign_briefing(detail : CampaignDetail) -> CampaignBriefing {
  let health = if detail.health.active_total > 0 ||
    detail.health.superseded_excluded > 0 {
    detail.health
  } else {
    compute_campaign_health(detail.items)
  }
  let waiting_item_ids : Array[String] = []
  let resurfaced_item_ids : Array[String] = []
  for item in detail.items {
    let is_superseded = item.state.trim().to_lower() == "superseded" ||
      !item.merged_into.trim().is_empty()
    if is_superseded {
      continue
    }
    if item.needs_decision {
      waiting_item_ids.push(item.id)
    }
    if item.resurfaced {
      resurfaced_item_ids.push(item.id)
    }
  }
  let expiring_item_ids = detail.commitments
    .iter()
    .map(c => c.item_id)
    .collect()
  let stalled_pr_item_ids = detail.history.stalled_prs
    .iter()
    .map(s => s.item_id)
    .collect()
  {
    campaign_id: detail.summary.id,
    campaign_title: detail.summary.title,
    generated_at: detail.history.generated_at,
    active_items: health.active_total,
    superseded_excluded: health.superseded_excluded,
    needs_decision_count: detail.summary.needs_decision_count,
    resurfaced_count: detail.summary.resurfaced_count,
    expiring_soon_count: detail.summary.expiring_soon_count,
    stalled_prs_count: stalled_pr_item_ids.length(),
    real_closures: health.real_closures,
    verified_closures: health.verified_closures,
    redacted_count: detail.summary.redacted_count,
    unmatched_support_reports: detail.summary.unmatched_support_reports,
    waiting_item_ids,
    expiring_item_ids,
    resurfaced_item_ids,
    stalled_pr_item_ids,
  }
}

///|
fn format_id_slice(ids : Array[String], limit : Int32) -> String {
  if ids.is_empty() {
    return "none"
  }
  let shown : Array[String] = []
  let max_n = if ids.length() > limit { limit } else { ids.length() }
  for i = 0; i < max_n; i = i + 1 {
    shown.push(ids[i])
  }
  let suffix = if ids.length() > limit {
    let extra = ids.length() - limit
    ", +\{extra} more"
  } else {
    ""
  }
  shown.join(", ") + suffix
}

///|
/// Formats a redaction-safe Slack Block Kit JSON payload (IDs & counts only).
pub fn format_briefing_slack_json(b : CampaignBriefing) -> String {
  let fallback = "[\{b.campaign_id}] Campaign Briefing: \{b.needs_decision_count} waiting, \{b.resurfaced_count} resurfaced, \{b.expiring_soon_count} expiring, \{b.real_closures}/\{b.active_items} closed (\{b.verified_closures} verified)"
  let summary_md = "*Active:* \{b.active_items} (\{b.superseded_excluded} superseded excluded)  |  *Waiting:* \{b.needs_decision_count}  |  *Resurfaced:* \{b.resurfaced_count}\n*Closed:* \{b.real_closures} (\{b.verified_closures} verified)  |  *Expiring:* \{b.expiring_soon_count}  |  *Stalled PRs:* \{b.stalled_prs_count}  |  *Redacted:* \{b.redacted_count}"
  let ids_md = "*Waiting IDs:* `\{format_id_slice(b.waiting_item_ids, 10)}`\n*Resurfaced IDs:* `\{format_id_slice(b.resurfaced_item_ids, 10)}`\n*Expiring IDs:* `\{format_id_slice(b.expiring_item_ids, 10)}`\n*Stalled PR IDs:* `\{format_id_slice(b.stalled_pr_item_ids, 10)}`"
  let blocks : Array[Json] = [
    Json::object({
      "type": Json::string("header"),
      "text": Json::object({
        "type": Json::string("plain_text"),
        "text": Json::string("Campaign Briefing · \{b.campaign_id}"),
      }),
    }),
    Json::object({
      "type": Json::string("section"),
      "text": Json::object({
        "type": Json::string("mrkdwn"),
        "text": Json::string(summary_md),
      }),
    }),
    Json::object({
      "type": Json::string("section"),
      "text": Json::object({
        "type": Json::string("mrkdwn"),
        "text": Json::string(ids_md),
      }),
    }),
    Json::object({
      "type": Json::string("context"),
      "elements": Json::array([
        Json::object({
          "type": Json::string("mrkdwn"),
          "text": Json::string(
            "IDs & counts only (redaction-safe) · Unmatched support reports: \{b.unmatched_support_reports}",
          ),
        }),
      ]),
    }),
  ]
  Json::object({ "text": Json::string(fallback), "blocks": Json::array(blocks) }).stringify()
}

///|
/// Formats a redaction-safe Markdown campaign briefing (IDs & counts only).
pub fn format_briefing_markdown(b : CampaignBriefing) -> String {
  let lines : Array[String] = [
    "# Campaign Briefing: \{b.campaign_id}",
    "",
    "- **Active items:** \{b.active_items} (excluding \{b.superseded_excluded} superseded)",
    "- **Waiting on decision:** \{b.needs_decision_count} (`\{format_id_slice(b.waiting_item_ids, 12)}`)",
    "- **Resurfaced (evidence upgraded):** \{b.resurfaced_count} (`\{format_id_slice(b.resurfaced_item_ids, 12)}`)",
    "- **Real closures:** \{b.real_closures} (\{b.verified_closures} post-deploy verified)",
    "- **Expiring commitments:** \{b.expiring_soon_count} (`\{format_id_slice(b.expiring_item_ids, 12)}`)",
    "- **Stalled open PRs (7d+):** \{b.stalled_prs_count} (`\{format_id_slice(b.stalled_pr_item_ids, 12)}`)",
    "- **Redacted items:** \{b.redacted_count} (titles withheld; IDs & counts only)",
    "- **Unmatched support reports:** \{b.unmatched_support_reports}",
  ]
  lines.join("\n")
}

///|
/// Formats the canonical JSON representation of a `CampaignBriefing`.
pub fn format_briefing_json(b : CampaignBriefing) -> String {
  b.to_json().stringify()
}

// ---------------------------------------------------------------------------
// JSON codecs
// ---------------------------------------------------------------------------

///|
pub impl ToJson for VerificationAttestation with fn to_json(self) {
  Json::object({
    "method": Json::string(self.method_),
    "validation_evidence": Json::string(self.validation_evidence),
    "verified_by": Json::string(self.verified_by),
    "verified_at": Json::string(self.verified_at),
    "deploy_sha": Json::string(self.deploy_sha),
    "note": Json::string(self.note),
  })
}

///|
pub impl @json.FromJson for VerificationAttestation with fn from_json(
  json,
  path,
) {
  guard json is Object(obj) else {
    raise path.error("expected object for VerificationAttestation")
  }
  {
    method_: json_str_field(obj, "method", "manual_attestation"),
    validation_evidence: json_str_field(obj, "validation_evidence", ""),
    verified_by: json_str_field(obj, "verified_by", ""),
    verified_at: json_str_field(obj, "verified_at", ""),
    deploy_sha: json_str_field(obj, "deploy_sha", ""),
    note: json_str_field(obj, "note", ""),
  }
}

///|
pub impl ToJson for HealthKindRow with fn to_json(self) {
  Json::object({
    "kind": Json::string(self.kind),
    "total": @json.to_json(self.total),
    "closed": @json.to_json(self.closed),
    "verified": @json.to_json(self.verified),
    "verification_policy": Json::string(self.verification_policy),
  })
}

///|
pub impl @json.FromJson for HealthKindRow with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for HealthKindRow")
  }
  {
    kind: json_str_field(obj, "kind", "bug"),
    total: json_int_field(obj, "total", 0),
    closed: json_int_field(obj, "closed", 0),
    verified: json_int_field(obj, "verified", 0),
    verification_policy: json_str_field(obj, "verification_policy", ""),
  }
}

///|
pub impl ToJson for RepoKindCell with fn to_json(self) {
  Json::object({
    "repo": Json::string(self.repo),
    "kind": Json::string(self.kind),
    "open_count": @json.to_json(self.open_count),
    "closed_count": @json.to_json(self.closed_count),
    "verified_count": @json.to_json(self.verified_count),
  })
}

///|
pub impl @json.FromJson for RepoKindCell with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for RepoKindCell")
  }
  {
    repo: json_str_field(obj, "repo", ""),
    kind: json_str_field(obj, "kind", ""),
    open_count: json_int_field(obj, "open_count", 0),
    closed_count: json_int_field(obj, "closed_count", 0),
    verified_count: json_int_field(obj, "verified_count", 0),
  }
}

///|
pub impl ToJson for CampaignHealthReport with fn to_json(self) {
  Json::object({
    "active_total": @json.to_json(self.active_total),
    "superseded_excluded": @json.to_json(self.superseded_excluded),
    "real_closures": @json.to_json(self.real_closures),
    "verified_closures": @json.to_json(self.verified_closures),
    "open_active": @json.to_json(self.open_active),
    "forecast_eligible": Json::boolean(self.forecast_eligible),
    "min_closures_for_forecast": @json.to_json(self.min_closures_for_forecast),
    "forecast_message": Json::string(self.forecast_message),
    "aging_ok": @json.to_json(self.aging_ok),
    "aging_amber": @json.to_json(self.aging_amber),
    "aging_red": @json.to_json(self.aging_red),
    "redacted_count": @json.to_json(self.redacted_count),
    "by_kind": Json::array(self.by_kind.iter().map(r => r.to_json()).collect()),
    "repo_kind_matrix": Json::array(
      self.repo_kind_matrix.iter().map(c => c.to_json()).collect(),
    ),
  })
}

///|
pub impl @json.FromJson for CampaignHealthReport with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for CampaignHealthReport")
  }
  let by_kind : Array[HealthKindRow] = match obj.get("by_kind") {
    Some(v) => @json.from_json(v, path=path.add_key("by_kind"))
    None => []
  }
  let repo_kind_matrix : Array[RepoKindCell] = match
    obj.get("repo_kind_matrix") {
    Some(v) => @json.from_json(v, path=path.add_key("repo_kind_matrix"))
    None => []
  }
  {
    active_total: json_int_field(obj, "active_total", 0),
    superseded_excluded: json_int_field(obj, "superseded_excluded", 0),
    real_closures: json_int_field(obj, "real_closures", 0),
    verified_closures: json_int_field(obj, "verified_closures", 0),
    open_active: json_int_field(obj, "open_active", 0),
    forecast_eligible: json_bool_field(obj, "forecast_eligible", false),
    min_closures_for_forecast: json_int_field(
      obj, "min_closures_for_forecast", min_closures_for_forecast,
    ),
    forecast_message: json_str_field(obj, "forecast_message", ""),
    aging_ok: json_int_field(obj, "aging_ok", 0),
    aging_amber: json_int_field(obj, "aging_amber", 0),
    aging_red: json_int_field(obj, "aging_red", 0),
    redacted_count: json_int_field(obj, "redacted_count", 0),
    by_kind,
    repo_kind_matrix,
  }
}

///|
pub impl ToJson for CampaignBriefing with fn to_json(self) {
  Json::object({
    "campaign_id": Json::string(self.campaign_id),
    "campaign_title": Json::string(self.campaign_title),
    "generated_at": Json::string(self.generated_at),
    "active_items": @json.to_json(self.active_items),
    "superseded_excluded": @json.to_json(self.superseded_excluded),
    "needs_decision_count": @json.to_json(self.needs_decision_count),
    "resurfaced_count": @json.to_json(self.resurfaced_count),
    "expiring_soon_count": @json.to_json(self.expiring_soon_count),
    "stalled_prs_count": @json.to_json(self.stalled_prs_count),
    "real_closures": @json.to_json(self.real_closures),
    "verified_closures": @json.to_json(self.verified_closures),
    "redacted_count": @json.to_json(self.redacted_count),
    "unmatched_support_reports": @json.to_json(self.unmatched_support_reports),
    "waiting_item_ids": Json::array(
      self.waiting_item_ids.iter().map(Json::string).collect(),
    ),
    "expiring_item_ids": Json::array(
      self.expiring_item_ids.iter().map(Json::string).collect(),
    ),
    "resurfaced_item_ids": Json::array(
      self.resurfaced_item_ids.iter().map(Json::string).collect(),
    ),
    "stalled_pr_item_ids": Json::array(
      self.stalled_pr_item_ids.iter().map(Json::string).collect(),
    ),
  })
}

///|
pub impl @json.FromJson for CampaignBriefing with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for CampaignBriefing")
  }
  let read_str_arr = fn(
    k : String,
  ) -> Array[String] raise @json.JsonDecodeError {
    match obj.get(k) {
      Some(v) => @json.from_json(v, path=path.add_key(k))
      None => []
    }
  }
  {
    campaign_id: json_str_field(obj, "campaign_id", ""),
    campaign_title: json_str_field(obj, "campaign_title", ""),
    generated_at: json_str_field(obj, "generated_at", ""),
    active_items: json_int_field(obj, "active_items", 0),
    superseded_excluded: json_int_field(obj, "superseded_excluded", 0),
    needs_decision_count: json_int_field(obj, "needs_decision_count", 0),
    resurfaced_count: json_int_field(obj, "resurfaced_count", 0),
    expiring_soon_count: json_int_field(obj, "expiring_soon_count", 0),
    stalled_prs_count: json_int_field(obj, "stalled_prs_count", 0),
    real_closures: json_int_field(obj, "real_closures", 0),
    verified_closures: json_int_field(obj, "verified_closures", 0),
    redacted_count: json_int_field(obj, "redacted_count", 0),
    unmatched_support_reports: json_int_field(
      obj, "unmatched_support_reports", 0,
    ),
    waiting_item_ids: read_str_arr("waiting_item_ids"),
    expiring_item_ids: read_str_arr("expiring_item_ids"),
    resurfaced_item_ids: read_str_arr("resurfaced_item_ids"),
    stalled_pr_item_ids: read_str_arr("stalled_pr_item_ids"),
  }
}

///|
pub extend VerificationAttestation with ToJson::{to_json}

///|
pub extend VerificationAttestation with @json.FromJson::{from_json}

///|
pub extend HealthKindRow with ToJson::{to_json}

///|
pub extend HealthKindRow with @json.FromJson::{from_json}

///|
pub extend RepoKindCell with ToJson::{to_json}

///|
pub extend RepoKindCell with @json.FromJson::{from_json}

///|
pub extend CampaignHealthReport with ToJson::{to_json}

///|
pub extend CampaignHealthReport with @json.FromJson::{from_json}

///|
pub extend CampaignBriefing with ToJson::{to_json}

///|
pub extend CampaignBriefing with @json.FromJson::{from_json}
