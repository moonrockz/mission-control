// Server-side `hunt-bundle.v1` Markdown/YAML parser, inline hardening rule
// evaluator (zero 50-finding cap), and lossless `triage:` frontmatter patcher.
//
// Strictly server-only: never ships a YAML parser into the web JS bundle.

///|
priv struct AliasGuard {
  mut alias_found : Bool
}

///|
impl @yaml.MarkedEventReceiver for AliasGuard with fn on_event(
  self,
  event,
  mark,
) {
  if event is Alias(_) {
    self.alias_found = true
    raise @yaml.YamlError(mark~, info="YAML aliases are not supported")
  }
}

///|
/// Computes lowercase SHA-256 hex digest of raw UTF-8 text (optimistic concurrency).
pub fn sha256_hex(text : String) -> String {
  @crypto.bytes_to_hex_string(@crypto.sha256(@utf8.encode(text)))
}

///|
/// Splits a Markdown document into `(open_delim, frontmatter, close_delim, body)`
/// preserving line endings and body text byte-for-byte.
pub fn split_frontmatter(raw : String) -> (String, String, String, String)? {
  let (open_delim, rest_start) = if raw.has_prefix("---\r\n") {
    ("---\r\n", 5)
  } else if raw.has_prefix("---\n") {
    ("---\n", 4)
  } else {
    return None
  }
  let rest = raw[rest_start:]
  let lines = rest.split("\n").to_array()
  let mut offset = 0
  for i = 0; i < lines.length(); i = i + 1 {
    let line = lines[i]
    let trimmed = line.trim_end(chars="\r")
    if trimmed == "---" {
      let fm = rest[:offset].to_owned()
      let has_nl = i + 1 < lines.length()
      let close_len = line.length() + (if has_nl { 1 } else { 0 })
      let close_delim = rest[offset:offset + close_len].to_owned()
      let body = rest[offset + close_len:].to_owned()
      return Some((open_delim, fm, close_delim, body))
    }
    offset = offset + line.length() + 1
  }
  None
}

///|
fn parse_yaml_map(yaml_text : String) -> Map[String, @yaml.Yaml]? {
  let guard_ : AliasGuard = { alias_found: false, }
  @yaml.Parser::Parser(yaml_text[:]).load(guard_, true) catch {
    _ => return None
  }
  if guard_.alias_found {
    return None
  }
  let docs = @yaml.Yaml::load_from_string(yaml_text[:]) catch {
    _ => return None
  }
  match docs {
    [Map(fields), ..] => Some(fields)
    _ => None
  }
}

///|
fn yaml_str(map : Map[String, @yaml.Yaml], key : String) -> String {
  match map.get(key) {
    Some(String(s)) => s
    Some(Integer(n)) => n.to_string()
    Some(Real(r, ..)) => r.to_string()
    Some(Boolean(b)) => b.to_string()
    _ => ""
  }
}

///|
fn parse_int_or(raw : String, default_val : Int32) -> Int32 {
  let s = raw.trim().to_owned()
  if s.is_empty() {
    return default_val
  }
  let mut neg = false
  let mut idx = 0
  if s.has_prefix("-") {
    neg = true
    idx = 1
  }
  if idx >= s.length() {
    return default_val
  }
  let mut acc = 0
  for ch in s[idx:] {
    if ch < '0' || ch > '9' {
      return default_val
    }
    acc = acc * 10 + (ch.to_int() - '0'.to_int())
  }
  if neg {
    -acc
  } else {
    acc
  }
}

///|
fn yaml_int(
  map : Map[String, @yaml.Yaml],
  key : String,
  default_val : Int32,
) -> Int32 {
  match map.get(key) {
    Some(Integer(n)) => n.to_int()
    Some(String(s)) => parse_int_or(s, default_val)
    _ => default_val
  }
}

///|
fn yaml_bool(
  map : Map[String, @yaml.Yaml],
  key : String,
  default_val : Bool,
) -> Bool {
  match map.get(key) {
    Some(Boolean(b)) => b
    Some(String(s)) =>
      match s.trim().to_lower() {
        "true" | "yes" | "1" => true
        "false" | "no" | "0" => false
        _ => default_val
      }
    _ => default_val
  }
}

///|
fn yaml_submap(
  map : Map[String, @yaml.Yaml],
  key : String,
) -> Map[String, @yaml.Yaml] {
  match map.get(key) {
    Some(Map(m)) => m
    _ => Map([])
  }
}

///|
/// Extracts `## Symptom`, `## Impact`, and `## Proposed Fix` / `## Fix` sections
/// from Markdown body text, falling back cleanly to empty strings when absent.
pub fn extract_h2_sections(body : String) -> (String, String, String) {
  let mut current = ""
  let symptom_lines : Array[String] = []
  let impact_lines : Array[String] = []
  let fix_lines : Array[String] = []
  for raw_line in body.split("\n") {
    let line = raw_line.trim_end(chars="\r").to_owned()
    if line.has_prefix("## ") {
      let heading = line[3:].trim().to_lower()
      current = if heading.contains("symptom") {
        "symptom"
      } else if heading.contains("impact") {
        "impact"
      } else if heading.contains("fix") || heading.contains("remediation") {
        "fix"
      } else {
        ""
      }
      continue
    }
    match current {
      "symptom" => symptom_lines.push(line)
      "impact" => impact_lines.push(line)
      "fix" => fix_lines.push(line)
      _ => ()
    }
  }
  (
    symptom_lines.join("\n").trim().to_owned(),
    impact_lines.join("\n").trim().to_owned(),
    fix_lines.join("\n").trim().to_owned(),
  )
}

///|
fn item_id_from_rel_path(rel_path : String) -> String {
  let base = match rel_path.rev_split_once("/") {
    Some((_, name)) => name.to_owned()
    None => rel_path
  }
  match base.strip_suffix(".md") {
    Some(stem) => stem.to_owned()
    None => base
  }
}

///|
/// Evaluates inline hardening rules for one item (never capped at 50 across a bundle).
pub fn evaluate_item_rules(
  id : String,
  redacted : Bool,
  tier : String,
  severity : String,
  support_weight : Int32,
  triage : @camp.TriageState,
) -> (Array[@camp.RuleFinding], Bool, String) {
  let findings : Array[@camp.RuleFinding] = []
  let mut evidence_upgraded = false
  let mut resurfaced_reason = ""
  if redacted {
    findings.push({
      rule_id: "security/redacted-lock",
      severity: "warning",
      message: "Redacted item (\{id}): title withheld and fix-agent launch is hard-blocked.",
      blocking: false,
    })
  }
  let status = triage.status.trim().to_lower()
  if status == "accepted_risk" {
    if triage.reason.trim().is_empty() {
      findings.push({
        rule_id: "hardening/accepted-risk-reason",
        severity: "error",
        message: "Accepted risk requires a written reason.",
        blocking: true,
      })
    }
    if triage.expires_on.trim().is_empty() {
      findings.push({
        rule_id: "hardening/accepted-risk-expiry",
        severity: "error",
        message: "Accepted risk requires an explicit expires_on date.",
        blocking: true,
      })
    }
    if triage.extended_count >= @camp.max_risk_extensions {
      findings.push({
        rule_id: "hardening/extension-cap",
        severity: "warning",
        message: "Extended \{triage.extended_count}/\{@camp.max_risk_extensions} times: must Decide again on next review.",
        blocking: false,
      })
    }
  }
  if status == "duplicate" && triage.duplicate_of.trim().is_empty() {
    findings.push({
      rule_id: "hardening/duplicate-target",
      severity: "error",
      message: "Duplicate status requires human-owned triage.duplicate_of target ID.",
      blocking: true,
    })
  }
  if (status == "rejected" || status == "deferred") &&
    triage.decided_on is Some(snap) {
    if snap.is_upgraded_by(tier, severity, support_weight) {
      evidence_upgraded = true
      let changes : Array[String] = []
      if tier.trim().to_upper() != snap.tier.trim().to_upper() &&
        !snap.tier.trim().is_empty() {
        changes.push("tier \{snap.tier} → \{tier}")
      }
      if severity.trim().to_upper() != snap.severity.trim().to_upper() &&
        !snap.severity.trim().is_empty() {
        changes.push("severity \{snap.severity} → \{severity}")
      }
      if support_weight > snap.support_weight {
        changes.push("support \{snap.support_weight} → \{support_weight}")
      }
      resurfaced_reason = if changes.is_empty() {
        "Evidence upgraded since prior \{status} decision."
      } else {
        "Evidence upgraded since prior \{status} decision: " +
        changes.join(", ")
      }
      findings.push({
        rule_id: "hardening/evidence-upgraded",
        severity: "warning",
        message: resurfaced_reason,
        blocking: false,
      })
    }
  }
  (findings, evidence_upgraded, resurfaced_reason)
}

///|
/// Parses one `hunt-bundle.v1` Markdown item file into a typed `CampaignItem`.
pub fn parse_campaign_item(
  rel_path : String,
  raw : String,
) -> @camp.CampaignItem {
  let fp = sha256_hex(raw)
  let fallback_id = item_id_from_rel_path(rel_path)
  let (fm_map, body) = match split_frontmatter(raw) {
    Some((_, fm, _, b)) => (parse_yaml_map(fm).unwrap_or(Map([])), b)
    None => (Map([]), raw)
  }
  let hunt = yaml_submap(fm_map, "hunt")
  let triage_map = yaml_submap(fm_map, "triage")
  let id_raw = yaml_str(hunt, "id")
  let id = if id_raw.is_empty() {
    let top_id = yaml_str(fm_map, "id")
    if top_id.is_empty() {
      fallback_id
    } else {
      top_id
    }
  } else {
    id_raw
  }
  let redacted = yaml_bool(hunt, "redacted", false) ||
    yaml_bool(fm_map, "redacted", false)
  let raw_title = {
    let h = yaml_str(hunt, "title")
    if !h.is_empty() {
      h
    } else {
      let t = yaml_str(fm_map, "title")
      if !t.is_empty() {
        t
      } else {
        id
      }
    }
  }
  let title = if redacted { "REDACTED" } else { raw_title }
  let access_request_url = yaml_str(hunt, "access_request_url")
  let kind = {
    let k = yaml_str(hunt, "kind")
    if k.is_empty() {
      "bug"
    } else {
      k
    }
  }
  let severity = {
    let s = yaml_str(hunt, "severity")
    if s.is_empty() {
      "MINOR"
    } else {
      s
    }
  }
  let tier = {
    let t = yaml_str(hunt, "tier")
    if t.is_empty() {
      "PLAUSIBLE"
    } else {
      t
    }
  }
  let hunt_state = {
    let st = yaml_str(hunt, "state")
    if st.is_empty() {
      "needs_decision"
    } else {
      st
    }
  }
  let group = yaml_str(hunt, "group")
  let repo = yaml_str(hunt, "repo")
  let rank = yaml_int(hunt, "rank", 9999)
  let support_weight = yaml_int(hunt, "support_weight", 0)
  let age_days = yaml_int(hunt, "age_days", 0)
  let fix_pr = yaml_str(hunt, "fix_pr")
  let merged_into = yaml_str(hunt, "merged_into")
  let decided_map = yaml_submap(triage_map, "decided_on")
  let decided_on : @camp.EvidenceSnapshot? = if decided_map.is_empty() {
    None
  } else {
    Some({
      tier: yaml_str(decided_map, "tier"),
      severity: yaml_str(decided_map, "severity"),
      support_weight: yaml_int(decided_map, "support_weight", 0),
    })
  }
  let ver_map = yaml_submap(triage_map, "verification")
  let verification : @camp.VerificationAttestation? = if ver_map.is_empty() {
    None
  } else {
    Some({
      method_: {
        let m = yaml_str(ver_map, "method")
        if m.is_empty() {
          "manual_attestation"
        } else {
          m
        }
      },
      validation_evidence: yaml_str(ver_map, "validation_evidence"),
      verified_by: yaml_str(ver_map, "verified_by"),
      verified_at: yaml_str(ver_map, "verified_at"),
      deploy_sha: yaml_str(ver_map, "deploy_sha"),
      note: yaml_str(ver_map, "note"),
    })
  }
  let triage : @camp.TriageState = {
    status: yaml_str(triage_map, "status"),
    owner: yaml_str(triage_map, "owner"),
    jira_key: yaml_str(triage_map, "jira_key"),
    duplicate_of: yaml_str(triage_map, "duplicate_of"),
    reason: yaml_str(triage_map, "reason"),
    expires_on: yaml_str(triage_map, "expires_on"),
    extended_count: yaml_int(triage_map, "extended_count", 0),
    decided_on,
    verification,
  }
  let (findings, evidence_upgraded, resurfaced_reason) = evaluate_item_rules(
    id, redacted, tier, severity, support_weight, triage,
  )
  let locations : Array[@camp.CodeLocation] = []
  if !redacted {
    if hunt.get("locations") is Some(Array(loc_arr)) {
      for entry in loc_arr {
        if entry is Map(lm) {
          let file = yaml_str(lm, "file")
          if !file.is_empty() {
            locations.push({
              file,
              line: yaml_int(lm, "line", 0),
              commit: yaml_str(lm, "commit"),
              repo: {
                let r = yaml_str(lm, "repo")
                if r.is_empty() {
                  repo
                } else {
                  r
                }
              },
              url: yaml_str(lm, "url"),
            })
          }
        }
      }
    }
  }
  let effective_state = if !triage.status.trim().is_empty() {
    triage.status.trim().to_owned()
  } else {
    hunt_state
  }
  let base_stage = @camp.stage_of(effective_state)
  let is_superseded = hunt_state.trim().to_lower() == "superseded" ||
    !merged_into.is_empty()
  let stage = if is_superseded {
    "closed"
  } else if evidence_upgraded {
    "needs_decision"
  } else {
    base_stage
  }
  let needs_decision = !is_superseded &&
    (stage == "needs_decision" || evidence_upgraded)
  let root_cause_id = if redacted {
    ""
  } else {
    yaml_str(hunt, "root_cause_id")
  }
  let root_cause_tier = if redacted {
    ""
  } else {
    yaml_str(hunt, "root_cause_tier")
  }
  let defect_class = if redacted { "" } else { yaml_str(hunt, "defect_class") }
  let components : Array[String] = []
  if !redacted {
    if hunt.get("components") is Some(Array(carr)) {
      for entry in carr {
        if entry is String(cs) && !cs.trim().is_empty() {
          components.push(cs.trim().to_owned())
        }
      }
    }
  }
  let (symptom, impact, proposed_fix) = if redacted {
    ("Details withheld pending access approval.", "", "")
  } else {
    extract_h2_sections(body)
  }
  {
    id,
    rel_path,
    title,
    redacted,
    access_request_url,
    kind,
    severity,
    tier,
    state: hunt_state,
    stage,
    group,
    repo,
    rank,
    support_weight,
    age_days,
    fix_pr,
    merged_into,
    symptom,
    impact,
    proposed_fix,
    raw_body: if redacted {
      ""
    } else {
      body
    },
    fingerprint: fp,
    triage,
    findings,
    needs_decision,
    fix_launch_allowed: !redacted,
    pr_status: None,
    resurfaced: !is_superseded && evidence_upgraded,
    resurfaced_reason: if !is_superseded && evidence_upgraded {
      resurfaced_reason
    } else {
      ""
    },
    locations,
    aging: None,
    live_runs: [],
    root_cause_id,
    root_cause_tier,
    defect_class,
    components,
  }
}

///|
fn yaml_quote_scalar(value : String) -> String {
  let escaped = value
    .replace_all(old="\\", new="\\\\")
    .replace_all(old="\"", new="\\\"")
    .replace_all(old="\n", new="\\n")
    .replace_all(old="\r", new="")
  "\"\{escaped}\""
}

///|
/// Formats the human-owned `triage:` YAML block deterministically.
/// Never emits or modifies any `hunt:` key (including `hunt.merged_into`).
pub fn render_triage_yaml_block(
  triage : @camp.TriageState,
  eol : String,
) -> String {
  let lines : Array[String] = ["triage:"]
  if !triage.status.trim().is_empty() {
    lines.push("  status: " + triage.status.trim().to_owned())
  }
  if !triage.owner.trim().is_empty() {
    lines.push("  owner: " + yaml_quote_scalar(triage.owner.trim().to_owned()))
  }
  if !triage.jira_key.trim().is_empty() {
    lines.push(
      "  jira_key: " + yaml_quote_scalar(triage.jira_key.trim().to_owned()),
    )
  }
  if !triage.duplicate_of.trim().is_empty() {
    lines.push(
      "  duplicate_of: " +
      yaml_quote_scalar(triage.duplicate_of.trim().to_owned()),
    )
  }
  if !triage.reason.trim().is_empty() {
    lines.push(
      "  reason: " + yaml_quote_scalar(triage.reason.trim().to_owned()),
    )
  }
  if !triage.expires_on.trim().is_empty() {
    lines.push(
      "  expires_on: " + yaml_quote_scalar(triage.expires_on.trim().to_owned()),
    )
  }
  if triage.extended_count > 0 {
    lines.push("  extended_count: " + triage.extended_count.to_string())
  }
  if triage.decided_on is Some(snap) {
    lines.push("  decided_on:")
    lines.push("    tier: " + snap.tier)
    lines.push("    severity: " + snap.severity)
    lines.push("    support_weight: " + snap.support_weight.to_string())
  }
  if triage.verification is Some(ver) {
    lines.push("  verification:")
    lines.push(
      "    method: " + yaml_quote_scalar(ver.method_.trim().to_owned()),
    )
    lines.push(
      "    validation_evidence: " +
      yaml_quote_scalar(ver.validation_evidence.trim().to_owned()),
    )
    if !ver.verified_by.trim().is_empty() {
      lines.push(
        "    verified_by: " +
        yaml_quote_scalar(ver.verified_by.trim().to_owned()),
      )
    }
    if !ver.verified_at.trim().is_empty() {
      lines.push(
        "    verified_at: " +
        yaml_quote_scalar(ver.verified_at.trim().to_owned()),
      )
    }
    if !ver.deploy_sha.trim().is_empty() {
      lines.push(
        "    deploy_sha: " + yaml_quote_scalar(ver.deploy_sha.trim().to_owned()),
      )
    }
    if !ver.note.trim().is_empty() {
      lines.push("    note: " + yaml_quote_scalar(ver.note.trim().to_owned()))
    }
  }
  lines.join(eol) + eol
}

///|
/// Losslessly patches ONLY the top-level `triage:` block in a Markdown file's
/// YAML frontmatter. Every `hunt:` key, YAML comment, and the entire Markdown
/// body after the closing `---` are preserved byte-for-byte.
pub fn patch_triage_frontmatter(
  raw : String,
  triage : @camp.TriageState,
) -> Result[String, String] {
  guard split_frontmatter(raw) is Some((open_delim, fm, close_delim, body)) else {
    return Err("Document does not begin with valid YAML frontmatter ('---').")
  }
  let eol = if open_delim.contains("\r\n") { "\r\n" } else { "\n" }
  let new_block = render_triage_yaml_block(triage, eol)
  // Scan frontmatter line-by-line to locate any existing top-level `triage:` block.
  let fm_lines : Array[String] = []
  let mut cursor = 0
  let fm_len = fm.length()
  while cursor < fm_len {
    match fm[cursor:].find("\n") {
      Some(rel_nl) => {
        fm_lines.push(fm[cursor:cursor + rel_nl + 1].to_owned())
        cursor = cursor + rel_nl + 1
      }
      None => {
        fm_lines.push(fm[cursor:].to_owned())
        cursor = fm_len
      }
    }
  }
  let out = StringBuilder()
  out.write_string(open_delim)
  let mut i = 0
  let mut replaced = false
  while i < fm_lines.length() {
    let line = fm_lines[i]
    let clean = line.trim_end(chars="\r\n")
    if !replaced && (clean == "triage:" || clean.has_prefix("triage: ")) {
      out.write_string(new_block)
      replaced = true
      i = i + 1
      // Skip indented lines belonging to the existing `triage:` block.
      while i < fm_lines.length() {
        let next_line = fm_lines[i]
        let next_clean = next_line.trim_end(chars="\r\n")
        if next_clean.is_empty() ||
          next_line.has_prefix(" ") ||
          next_line.has_prefix("\t") {
          i = i + 1
        } else {
          break
        }
      }
      continue
    }
    out.write_string(line)
    i = i + 1
  }
  if !replaced {
    if !fm.is_empty() && !fm.has_suffix("\n") {
      out.write_string(eol)
    }
    out.write_string(new_block)
  }
  out.write_string(close_delim)
  out.write_string(body)
  Ok(out.to_string())
}

///|
/// Generates a compact unified-style diff showing only the changed lines in the
/// frontmatter for the live modal YAML preview.
pub fn unified_diff_preview(
  rel_path : String,
  before : String,
  after : String,
) -> String {
  if before == after {
    return "--- a/\{rel_path}\n+++ b/\{rel_path}\n(no changes)"
  }
  let old_lines = before
    .split("\n")
    .map(s => s.trim_end(chars="\r").to_owned())
    .to_array()
  let new_lines = after
    .split("\n")
    .map(s => s.trim_end(chars="\r").to_owned())
    .to_array()
  let mut prefix = 0
  while prefix < old_lines.length() &&
        prefix < new_lines.length() &&
        old_lines[prefix] == new_lines[prefix] {
    prefix = prefix + 1
  }
  let mut old_end = old_lines.length()
  let mut new_end = new_lines.length()
  while old_end > prefix &&
        new_end > prefix &&
        old_lines[old_end - 1] == new_lines[new_end - 1] {
    old_end = old_end - 1
    new_end = new_end - 1
  }
  let out : Array[String] = [
    "--- a/\{rel_path}",
    "+++ b/\{rel_path}",
    "@@ -\{prefix + 1},\{old_end - prefix} +\{prefix + 1},\{new_end - prefix} @@",
  ]
  if prefix > 0 {
    out.push(" " + old_lines[prefix - 1])
  }
  for idx = prefix; idx < old_end; idx = idx + 1 {
    out.push("-" + old_lines[idx])
  }
  for idx = prefix; idx < new_end; idx = idx + 1 {
    out.push("+" + new_lines[idx])
  }
  if old_end < old_lines.length() {
    out.push(" " + old_lines[old_end])
  }
  out.join("\n")
}
