// Portable `mission-control campaign briefing` CLI command (Phase 3).
// Reads `campaign.yaml` + `items/*.md` through `host.store` (works identically
// on native, wasm, and js) and formats strictly redaction-safe IDs & counts
// using the exact shared `@camp.build_campaign_briefing` contract.

///|
fn parse_simple_int(raw : String, fallback : Int32) -> Int32 {
  let s = raw.trim().trim(chars="\"'").to_owned()
  if s.is_empty() {
    return fallback
  }
  let mut acc = 0
  for ch in s {
    if ch < '0' || ch > '9' {
      return fallback
    }
    acc = acc * 10 + (ch.to_int() - '0'.to_int())
  }
  acc
}

///|
fn parse_frontmatter_kv(
  raw : String,
) -> (Map[String, String], Map[String, String], Bool, Bool) {
  let hunt : Map[String, String] = Map([])
  let triage : Map[String, String] = Map([])
  let mut has_verification = false
  let mut has_decided_on = false
  let lines = raw.split("\n").to_array()
  guard !lines.is_empty() && lines[0].trim_end(chars="\r") == "---" else {
    return (hunt, triage, false, false)
  }
  let mut section = ""
  let mut subsection = ""
  for i = 1; i < lines.length(); i = i + 1 {
    let line = lines[i].trim_end(chars="\r").to_owned()
    if line == "---" {
      break
    }
    let trimmed = line.trim().to_owned()
    if trimmed.is_empty() || trimmed.has_prefix("#") {
      continue
    }
    if !line.has_prefix(" ") && !line.has_prefix("\t") {
      subsection = ""
      if trimmed == "hunt:" {
        section = "hunt"
      } else if trimmed == "triage:" {
        section = "triage"
      } else {
        section = ""
        if trimmed.split_once(":") is Some((k, v)) {
          let key = k.trim().to_owned()
          let val = v.trim().trim(chars="\"'").to_owned()
          if !val.is_empty() && !hunt.contains(key) {
            hunt[key] = val
          }
        }
      }
      continue
    }
    if line.has_prefix("  ") && !line.has_prefix("    ") {
      if trimmed == "verification:" && section == "triage" {
        subsection = "verification"
        has_verification = true
        continue
      }
      if trimmed == "decided_on:" && section == "triage" {
        subsection = "decided_on"
        has_decided_on = true
        continue
      }
      subsection = ""
      if trimmed.split_once(":") is Some((k, v)) {
        let key = k.trim().to_owned()
        let val = v.trim().trim(chars="\"'").to_owned()
        if section == "hunt" {
          hunt[key] = val
        } else if section == "triage" {
          triage[key] = val
        }
      }
      continue
    }
    if line.has_prefix("    ") && section == "triage" {
      if trimmed.split_once(":") is Some((k, v)) {
        let key = k.trim().to_owned()
        let val = v.trim().trim(chars="\"'").to_owned()
        if subsection == "decided_on" {
          triage["decided_on." + key] = val
        } else if subsection == "verification" {
          triage["verification." + key] = val
        }
      }
    }
  }
  (hunt, triage, has_verification, has_decided_on)
}

///|
fn parse_campaign_yaml_brief(raw : String) -> (String, String, Int32) {
  let mut id = ""
  let mut title = ""
  let mut unmatched = 0
  for raw_line in raw.split("\n") {
    let line = raw_line.trim_end(chars="\r").to_owned()
    if line.has_prefix(" ") || line.has_prefix("\t") || line.has_prefix("#") {
      continue
    }
    if line.split_once(":") is Some((k, v)) {
      let key = k.trim().to_owned()
      let val = v.trim().trim(chars="\"'").to_owned()
      match key {
        "id" => id = val
        "title" => title = val
        "unmatched_support_reports" => unmatched = parse_simple_int(val, 0)
        _ => ()
      }
    }
  }
  (id, title, unmatched)
}

///|
fn cli_item_from_markdown(
  rel_path : String,
  raw : String,
) -> @camp.CampaignItem {
  let (hunt, triage_map, has_ver, has_dec) = parse_frontmatter_kv(raw)
  let base_name = match rel_path.rev_split_once("/") {
    Some((_, n)) => n.to_owned()
    None => rel_path
  }
  let fallback_id = match base_name.strip_suffix(".md") {
    Some(stem) => stem.to_owned()
    None => base_name
  }
  let id = match hunt.get("id") {
    Some(v) if !v.is_empty() => v
    _ => fallback_id
  }
  let redacted = match hunt.get("redacted") {
    Some(v) => v.to_lower() == "true" || v == "1"
    None => false
  }
  let kind = hunt.get("kind").unwrap_or("bug")
  let severity = hunt.get("severity").unwrap_or("MINOR")
  let tier = hunt.get("tier").unwrap_or("PLAUSIBLE")
  let state = hunt.get("state").unwrap_or("needs_decision")
  let repo = hunt.get("repo").unwrap_or("")
  let group = hunt.get("group").unwrap_or("")
  let merged_into = hunt.get("merged_into").unwrap_or("")
  let support_weight = parse_simple_int(
    hunt.get("support_weight").unwrap_or("0"),
    0,
  )
  let triage_status = triage_map.get("status").unwrap_or("")
  let expires_on = triage_map.get("expires_on").unwrap_or("")
  let decided_on : @camp.EvidenceSnapshot? = if has_dec {
    Some({
      tier: triage_map.get("decided_on.tier").unwrap_or(""),
      severity: triage_map.get("decided_on.severity").unwrap_or(""),
      support_weight: parse_simple_int(
        triage_map.get("decided_on.support_weight").unwrap_or("0"),
        0,
      ),
    })
  } else {
    None
  }
  let verification : @camp.VerificationAttestation? = if has_ver {
    Some({
      method_: triage_map
      .get("verification.method")
      .unwrap_or("manual_attestation"),
      validation_evidence: triage_map
      .get("verification.validation_evidence")
      .unwrap_or(""),
      verified_by: triage_map.get("verification.verified_by").unwrap_or(""),
      verified_at: triage_map.get("verification.verified_at").unwrap_or(""),
      deploy_sha: triage_map.get("verification.deploy_sha").unwrap_or(""),
      note: triage_map.get("verification.note").unwrap_or(""),
    })
  } else {
    None
  }
  let status_low = triage_status.trim().to_lower()
  let resurfaced = match decided_on {
    Some(snap) if status_low == "rejected" || status_low == "deferred" =>
      snap.is_upgraded_by(tier, severity, support_weight)
    _ => false
  }
  let is_superseded = state.trim().to_lower() == "superseded" ||
    !merged_into.trim().is_empty()
  let eff_state = if !triage_status.trim().is_empty() {
    triage_status
  } else {
    state
  }
  let stage = if is_superseded {
    "closed"
  } else if resurfaced {
    "needs_decision"
  } else {
    @camp.stage_of(eff_state)
  }
  let needs_decision = !is_superseded &&
    (stage == "needs_decision" || resurfaced)
  let triage : @camp.TriageState = {
    status: triage_status,
    owner: triage_map.get("owner").unwrap_or(""),
    jira_key: triage_map.get("jira_key").unwrap_or(""),
    duplicate_of: triage_map.get("duplicate_of").unwrap_or(""),
    reason: triage_map.get("reason").unwrap_or(""),
    expires_on,
    extended_count: parse_simple_int(
      triage_map.get("extended_count").unwrap_or("0"),
      0,
    ),
    decided_on,
    verification,
  }
  {
    id,
    rel_path,
    title: if redacted {
      "REDACTED"
    } else {
      id
    },
    redacted,
    access_request_url: "",
    kind,
    severity,
    tier,
    state,
    stage,
    group,
    repo,
    rank: 0,
    support_weight,
    age_days: 0,
    fix_pr: hunt.get("fix_pr").unwrap_or(""),
    merged_into,
    symptom: "",
    impact: "",
    proposed_fix: "",
    raw_body: "",
    fingerprint: "",
    triage,
    findings: [],
    needs_decision,
    fix_launch_allowed: !redacted,
    pr_status: None,
    resurfaced,
    resurfaced_reason: "",
    locations: [],
    aging: None,
    live_runs: [],
    root_cause_id: "",
    root_cause_tier: "",
    defect_class: "",
    components: [],
  }
}

///|
/// Runs `mission-control campaign briefing [--path DIR] [--format slack-json|json|markdown]`.
async fn campaign_briefing_cmd(
  host : Host,
  req : @request.CampaignBriefingCliRequest,
) -> Outcome noraise {
  let paths = kb_paths(host, Text) catch {
    Stop(msg) | Failure(msg) | FailureAt(msg, _) =>
      return {
        lines: [Stderr("mission-control: \{msg}")],
        exit: ExitCode::failure(),
      }
  }
  let target_dir = match req.path {
    Some(p) =>
      paths.resolve(p) catch {
        Stop(msg) | Failure(msg) | FailureAt(msg, _) =>
          return {
            lines: [Stderr("mission-control: \{msg}")],
            exit: ExitCode::failure(),
          }
      }
    None => paths.working()
  }
  let dir_str = paths.shown(target_dir)
  let fallback_id = match dir_str.trim_end(chars="/").rev_split_once("/") {
    Some((_, name)) if !name.is_empty() => name.to_owned()
    _ => "campaign"
  }
  let (meta_id, meta_title, unmatched_support_reports) = match
    (Ok(paths.file(target_dir.child("campaign.yaml"))) catch { _ => Err(()) }) {
    Ok(meta_store_path) =>
      match (Ok(host.store.read_text(meta_store_path)) catch { _ => Err(()) }) {
        Ok(text) => parse_campaign_yaml_brief(text)
        Err(_) => ("", "", 0)
      }
    Err(_) => ("", "", 0)
  }
  let campaign_id = if meta_id.is_empty() { fallback_id } else { meta_id }
  let campaign_title = if meta_title.is_empty() {
    campaign_id
  } else {
    meta_title
  }
  let items_dir = target_dir.child("items")
  let items_store = paths.dir(items_dir) catch {
    Stop(msg) | Failure(msg) | FailureAt(msg, _) =>
      return {
        lines: [Stderr("mission-control: \{msg}")],
        exit: ExitCode::failure(),
      }
  }
  let entries = host.store.list(items_store) catch {
    _ =>
      return {
        lines: [
          Stderr(
            "mission-control: could not list items/ under '\{dir_str}' (pass --path to a hunt-bundle.v1 campaign directory).",
          ),
        ],
        exit: ExitCode::failure(),
      }
  }
  let md_names : Array[String] = []
  for entry in entries {
    let name = entry.name.to_string()
    if name.has_suffix(".md") {
      md_names.push(name)
    }
  }
  md_names.sort()
  let items : Array[@camp.CampaignItem] = []
  let commitments : Array[@camp.CommitmentRow] = []
  let mut active_items = 0
  let mut superseded_items = 0
  let mut needs_decision_count = 0
  let mut expiring_soon_count = 0
  let mut redacted_count = 0
  let mut resurfaced_count = 0
  for name in md_names {
    let file_store = paths.file(items_dir.child(name)) catch { _ => continue }
    let raw = host.store.read_text(file_store) catch { _ => continue }
    let item = cli_item_from_markdown("items/" + name, raw)
    let is_sup = item.state.trim().to_lower() == "superseded" ||
      !item.merged_into.trim().is_empty()
    if is_sup {
      superseded_items = superseded_items + 1
    } else {
      active_items = active_items + 1
    }
    if item.needs_decision {
      needs_decision_count = needs_decision_count + 1
    }
    if item.redacted {
      redacted_count = redacted_count + 1
    }
    if item.resurfaced {
      resurfaced_count = resurfaced_count + 1
    }
    if item.triage.status == "accepted_risk" ||
      !item.triage.expires_on.trim().is_empty() {
      expiring_soon_count = expiring_soon_count + 1
      commitments.push({
        item_id: item.id,
        title: item.title,
        redacted: item.redacted,
        kind: if item.triage.status.is_empty() {
          "accepted_risk"
        } else {
          item.triage.status
        },
        expires_on: item.triage.expires_on,
        owner: item.triage.owner,
        reason: item.triage.reason,
        extended_count: item.triage.extended_count,
        must_decide_again: item.triage.extended_count >=
        @camp.max_risk_extensions,
        pr_url: item.fix_pr,
        pr_status: None,
      })
    }
    items.push(item)
  }
  let health = @camp.compute_campaign_health(items)
  let detail : @camp.CampaignDetail = {
    summary: {
      id: campaign_id,
      title: campaign_title,
      root_path: dir_str,
      write_mode: "local-commit",
      total_items: items.length(),
      active_items,
      superseded_items,
      needs_decision_count,
      expiring_soon_count,
      redacted_count,
      unmatched_support_reports,
      resurfaced_count,
    },
    items,
    commitments,
    overview: @camp.CampaignOverview::empty(),
    history: @camp.CampaignHistoryIndex::empty(),
    health,
  }
  let briefing = @camp.build_campaign_briefing(detail)
  let output_text = match req.briefing_format {
    "json" => @camp.format_briefing_json(briefing)
    "markdown" | "md" => @camp.format_briefing_markdown(briefing)
    _ => @camp.format_briefing_slack_json(briefing)
  }
  { lines: [Stdout(output_text)], exit: ExitCode::success(), }
}
