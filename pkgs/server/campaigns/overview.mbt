// Server-side `hunt-bundle.v1` campaign overview parser, confined charter
// Markdown loader (`CHARTER.md` / `README.md`), hardened `git log -1` reader,
// and redaction-safe rollup assembly.

///|
let max_charter_bytes : Int32 = 65536

///|
let max_overview_list : Int32 = 50

///|
let max_overview_owners : Int32 = 20

///|
let max_overview_scalar : Int32 = 2000

///|
fn clamp_scalar(
  raw : String,
  field : String,
  problems : Array[String],
) -> String {
  let trimmed = raw.trim().to_owned()
  if trimmed.length() <= max_overview_scalar {
    trimmed
  } else {
    problems.push(
      "Field '\{field}' exceeded \{max_overview_scalar} characters and was truncated.",
    )
    trimmed[:max_overview_scalar].to_owned()
  }
}

///|
fn yaml_str_list(
  map : Map[String, @yaml.Yaml],
  key : String,
  limit : Int32,
  problems : Array[String],
) -> Array[String] {
  let out : Array[String] = []
  match map.get(key) {
    Some(Array(items)) =>
      for item in items {
        if out.length() >= limit {
          problems.push(
            "List '\{key}' exceeded \{limit} entries and was truncated.",
          )
          break
        }
        let s = match item {
          String(v) => v
          Integer(n) => n.to_string()
          Boolean(b) => b.to_string()
          _ => ""
        }
        let clean = clamp_scalar(s, key, problems)
        if !clean.is_empty() {
          out.push(clean)
        }
      }
    Some(String(single)) => {
      let clean = clamp_scalar(single, key, problems)
      if !clean.is_empty() {
        out.push(clean)
      }
    }
    _ => ()
  }
  out
}

///|
/// Verifies that a campaign-level Markdown doc (`CHARTER.md`, `README.md`, or
/// declared `charter_doc`) is strictly confined inside `campaign_root`, has a
/// `.md` suffix, has no `..` / absolute / backslash path, and is not a symlink.
pub async fn verify_confined_campaign_doc(
  campaign_root : String,
  rel_path : String,
) -> Result[String, String] noraise {
  let clean = rel_path.trim().to_owned()
  if clean.is_empty() ||
    clean.has_prefix("/") ||
    clean.contains("\\") ||
    clean.contains("..") ||
    !clean.to_lower().has_suffix(".md") {
    return Err("Charter path '\{clean}' is outside confined *.md scope.")
  }
  let root_real = @async_fs.realpath(campaign_root) catch {
    _ => return Err("Campaign root '\{campaign_root}' could not be resolved.")
  }
  let target = join_path(root_real, clean)
  let kind = @async_fs.kind(target, follow_symlink=false) catch {
    _ => return Err("Charter file '\{clean}' was not found.")
  }
  if kind is SymLink {
    return Err("Symlinked charter file '\{clean}' is refused.")
  }
  let target_real = @async_fs.realpath(target) catch {
    _ => return Err("Charter file '\{clean}' could not be resolved.")
  }
  let prefix = if root_real.has_suffix("/") {
    root_real
  } else {
    root_real + "/"
  }
  if !target_real.has_prefix(prefix) {
    return Err("Charter path '\{clean}' escapes campaign root.")
  }
  Ok(target_real)
}

///|
/// Truncates UTF-8 Markdown cleanly at a line boundary when exceeding `limit`.
fn truncate_markdown(raw : String, limit : Int32) -> (String, Bool) {
  let bytes = @utf8.encode(raw)
  if bytes.length() <= limit {
    return (raw, false)
  }
  let lines = raw.split("\n").to_array()
  let out = StringBuilder()
  let mut used = 0
  for i = 0; i < lines.length(); i = i + 1 {
    let line = lines[i].to_owned()
    let seg = if i == 0 { line } else { "\n" + line }
    let seg_len = @utf8.encode(seg).length()
    if used + seg_len > limit {
      break
    }
    out.write_string(seg)
    used = used + seg_len
  }
  (out.to_string(), true)
}

///|
fn is_okf_doc_ref(raw : String) -> Bool {
  raw.contains(":/")
}

///|
async fn load_charter_markdown(
  campaign_root : String,
  declared_path : String,
  problems : Array[String],
) -> (String, String, Bool, Bool) noraise {
  let candidates : Array[(String, Bool)] = []
  let trimmed = declared_path.trim().to_owned()
  if !trimmed.is_empty() && !is_okf_doc_ref(trimmed) {
    candidates.push((trimmed, true))
  } else if trimmed.is_empty() {
    candidates.push(("CHARTER.md", false))
    candidates.push(("README.md", false))
  }
  for cand in candidates {
    let (rel, explicit) = cand
    match verify_confined_campaign_doc(campaign_root, rel) {
      Ok(abs) => {
        let raw_opt : String? = Some(@async_fs.read_file(abs).text()) catch {
          _ => None
        }
        if raw_opt is Some(text) {
          let has_fm = split_frontmatter(text) is Some(_)
          let (md, truncated) = truncate_markdown(text, max_charter_bytes)
          return (rel, md, has_fm, truncated)
        }
      }
      Err(err) => if explicit { problems.push(err) }
    }
  }
  ("", "", false, false)
}

///|
fn parse_severity_policy(
  scope_map : Map[String, @yaml.Yaml],
  problems : Array[String],
) -> Array[@camp.SeveritySlaPolicy] {
  let out : Array[@camp.SeveritySlaPolicy] = []
  guard scope_map.get("severity_policy") is Some(Array(entries)) else {
    return out
  }
  for entry in entries {
    if out.length() >= 20 {
      problems.push(
        "scope.severity_policy exceeded 20 entries and was truncated.",
      )
      break
    }
    guard entry is Map(m) else { continue }
    let severity = clamp_scalar(yaml_str(m, "severity"), "severity", problems)
    if severity.is_empty() {
      continue
    }
    let sla_days = {
      let s = yaml_int(m, "sla_days", 0)
      if s > 0 {
        s
      } else {
        let d = yaml_int(m, "decide_within_days", 0)
        if d > 0 {
          d
        } else {
          yaml_int(m, "fix_within_days", 0)
        }
      }
    }
    let action = clamp_scalar(yaml_str(m, "action"), "action", problems)
    out.push({ severity: severity.to_upper(), sla_days, action, })
  }
  out
}

///|
fn make_declared_link(
  kind : String,
  target_ref : String,
  label : String,
  bundle : String,
  workspace : String,
  problems : Array[String],
) -> @camp.ResolvedCampaignLink? {
  let norm_kind = @camp.normalize_link_kind(kind)
  let clean_ref = clamp_scalar(target_ref, "links.ref", problems)
  if norm_kind.is_empty() || clean_ref.is_empty() {
    if !kind.trim().is_empty() {
      problems.push("Ignored link with unknown kind '\{kind}'.")
    }
    return None
  }
  let clean_label = clamp_scalar(label, "links.label", problems)
  if norm_kind == "external" {
    if @camp.is_safe_http_url(clean_ref) {
      return Some({
        kind: "external",
        target_ref: clean_ref,
        label: if clean_label.is_empty() {
          clean_ref
        } else {
          clean_label
        },
        status: "external",
        source: "declared",
        workspace_project: "",
        workspace_name: "",
        bundle_label: "",
        document_path: "",
        target_id: "",
        archived: false,
        reason: "",
      })
    } else {
      problems.push("Blocked unsafe external link URL '\{clean_ref}'.")
      return Some({
        kind: "external",
        target_ref: clean_ref,
        label: if clean_label.is_empty() {
          clean_ref
        } else {
          clean_label
        },
        status: "blocked",
        source: "declared",
        workspace_project: "",
        workspace_name: "",
        bundle_label: "",
        document_path: "",
        target_id: "",
        archived: false,
        reason: "Blocked URL: only http:// and https:// links are allowed.",
      })
    }
  }
  let (ws_proj, ws_name) = match workspace.trim().to_owned().split_once("/") {
    Some((p, w)) => (p.to_owned(), w.to_owned())
    None => ("", workspace.trim().to_owned())
  }
  let (bundle_label, doc_path) = if !bundle.trim().is_empty() {
    (bundle.trim().to_owned(), clean_ref)
  } else {
    match clean_ref.split_once(":/") {
      Some((b, p)) => (b.to_owned(), "/" + p.to_owned())
      None => ("", "")
    }
  }
  Some({
    kind: norm_kind,
    target_ref: clean_ref,
    label: clean_label,
    status: "unresolved",
    source: "declared",
    workspace_project: ws_proj,
    workspace_name: ws_name,
    bundle_label,
    document_path: doc_path,
    target_id: "",
    archived: false,
    reason: "",
  })
}

///|
fn parse_links(
  src : Map[String, @yaml.Yaml],
  ops_map : Map[String, @yaml.Yaml],
  charter_raw : String,
  problems : Array[String],
) -> Array[@camp.ResolvedCampaignLink] {
  let links : Array[@camp.ResolvedCampaignLink] = []
  let push_link = fn(opt : @camp.ResolvedCampaignLink?) {
    if links.length() >= max_overview_list {
      return
    }
    if opt is Some(l) {
      links.push(l)
    }
  }
  // If charter points to an OKF doc (`bundle:/path.md`), register as knowledge link.
  if is_okf_doc_ref(charter_raw) {
    push_link(
      make_declared_link(
        "knowledge", charter_raw, "Campaign Charter", "", "", problems,
      ),
    )
  }
  // Canonical unified `links:` array
  if src.get("links") is Some(Array(entries)) {
    for entry in entries {
      if links.length() >= max_overview_list {
        problems.push(
          "links exceeded \{max_overview_list} entries and was truncated.",
        )
        break
      }
      guard entry is Map(m) else { continue }
      let raw_url = yaml_str(m, "url")
      let kind = {
        let k = yaml_str(m, "kind")
        if !k.is_empty() {
          k
        } else if !raw_url.is_empty() {
          "external"
        } else {
          ""
        }
      }
      let target_ref = {
        let r = yaml_str(m, "ref")
        if !r.is_empty() {
          r
        } else if !raw_url.is_empty() {
          raw_url
        } else {
          yaml_str(m, "path")
        }
      }
      let label = yaml_str(m, "label")
      let bundle = yaml_str(m, "bundle")
      let workspace = yaml_str(m, "workspace")
      push_link(
        make_declared_link(kind, target_ref, label, bundle, workspace, problems),
      )
    }
  }
  // Also accept structured shorthand sections (`planning`, `intent`, `products`,
  // `automations`, `operations.runbooks`) for smooth authoring ergonomics.
  let planning_map = yaml_submap(src, "planning")
  for r in yaml_str_list(planning_map, "roadmaps", 20, problems) {
    push_link(make_declared_link("roadmap", r, "", "", "", problems))
  }
  for m in yaml_str_list(planning_map, "milestones", 20, problems) {
    push_link(make_declared_link("milestone", m, "", "", "", problems))
  }
  let ws_ref = yaml_str(planning_map, "workstream")
  if !ws_ref.is_empty() {
    push_link(make_declared_link("workstream", ws_ref, "", "", "", problems))
  }
  let intent_map = yaml_submap(src, "intent")
  for ch in yaml_str_list(intent_map, "changes", 20, problems) {
    push_link(make_declared_link("intent", ch, "", "", "", problems))
  }
  for sp in yaml_str_list(intent_map, "specs", 20, problems) {
    push_link(make_declared_link("spec", sp, "", "", "", problems))
  }
  for pr in yaml_str_list(src, "products", 20, problems) {
    push_link(make_declared_link("product", pr, "", "", "", problems))
  }
  for au in yaml_str_list(src, "automations", 20, problems) {
    push_link(make_declared_link("automation", au, "", "", "", problems))
  }
  for rb in yaml_str_list(ops_map, "runbooks", 20, problems) {
    push_link(make_declared_link("runbook", rb, "", "", "", problems))
  }
  links
}

///|
/// Reads the latest git commit metadata for a campaign root using hardened git
/// flags (`core.fsmonitor=false`, `core.hooksPath=/dev/null`, no prompts).
/// Strictly omits author email and withholds non-ID-only subjects whenever
/// `redacted_count > 0`.
pub async fn read_latest_campaign_commit(
  campaign_root : String,
  redacted_count : Int32,
) -> @camp.CampaignCommitInfo? noraise {
  let (code, out, _) = run_git_cmd(campaign_root, [
    "-c", "core.fsmonitor=false", "-c", "core.hooksPath=/dev/null", "log", "-1",
    "--format=%h%x1f%cI%x1f%an%x1f%s", "--", ".",
  ])
  if code != 0 || out.is_empty() {
    return None
  }
  let parts = out.split("\u{1f}").to_array()
  if parts.length() < 4 {
    return None
  }
  let sha_short = parts[0].trim().to_owned()
  let committed_at = parts[1].trim().to_owned()
  let author_name = parts[2].trim().to_owned()
  let raw_subject = parts[3].trim().to_owned()
  if sha_short.is_empty() {
    return None
  }
  let safe = @camp.is_safe_id_only_subject(raw_subject)
  let (subject, subject_redacted) = if redacted_count > 0 && !safe {
    ("Subject withheld (ID-only triage log policy)", true)
  } else {
    (raw_subject, false)
  }
  Some({ sha_short, committed_at, author_name, subject, subject_redacted, })
}

///|
/// Loads full `CampaignOverview` from optional `campaign.yaml` metadata,
/// optional confined `CHARTER.md`/`README.md`, redaction-safe item rollups,
/// and latest git commit metadata.
pub async fn load_campaign_overview(
  campaign_root : String,
  campaign_id : String,
  items : Array[@camp.CampaignItem],
  commitments : Array[@camp.CommitmentRow],
  redacted_count : Int32,
  today : String,
) -> @camp.CampaignOverview noraise {
  let problems : Array[String] = []
  let meta_path = join_path(campaign_root, "campaign.yaml")
  let raw_yaml : String? = Some(@async_fs.read_file(meta_path).text()) catch {
    _ => None
  }
  let top_map : Map[String, @yaml.Yaml] = match raw_yaml {
    None => Map([])
    Some(text) =>
      match parse_yaml_map(text) {
        Some(m) => m
        None => {
          problems.push(
            "campaign.yaml could not be parsed cleanly (invalid YAML or unsupported aliases).",
          )
          Map([])
        }
      }
  }
  // Support both top-level keys and an optional nested `context:` map.
  let src : Map[String, @yaml.Yaml] = match top_map.get("context") {
    Some(Map(ctx_map)) => ctx_map
    Some(_) => {
      problems.push("campaign.yaml 'context' must be a mapping; ignored.")
      top_map
    }
    None => top_map
  }
  let summary = clamp_scalar(yaml_str(src, "summary"), "summary", problems)
  let raw_status = yaml_str(src, "status")
  let status = @camp.normalize_campaign_status(raw_status)
  if !raw_status.trim().is_empty() && status.is_empty() {
    problems.push("Unknown campaign status '\{raw_status}'; ignored.")
  }
  let phase = clamp_scalar(yaml_str(src, "phase"), "phase", problems)
  let owners : Array[String] = {
    let list = yaml_str_list(src, "owners", max_overview_owners, problems)
    if !list.is_empty() {
      list
    } else {
      let single = clamp_scalar(yaml_str(src, "owner"), "owner", problems)
      if single.is_empty() {
        []
      } else {
        [single]
      }
    }
  }
  let win_map = yaml_submap(src, "window")
  let parse_opt_date = fn(raw : String, label : String) -> String {
    let s = raw.trim().to_owned()
    if s.is_empty() {
      ""
    } else if @camp.is_iso_date(s) {
      s
    } else {
      problems.push(
        "Invalid ISO date for '\{label}': '\{s}' (expected YYYY-MM-DD).",
      )
      ""
    }
  }
  let start_raw = {
    let v = yaml_str(win_map, "start")
    if !v.is_empty() {
      v
    } else {
      yaml_str(src, "started_on")
    }
  }
  let end_raw = {
    let v = yaml_str(win_map, "end")
    if !v.is_empty() {
      v
    } else {
      yaml_str(src, "target_end_on")
    }
  }
  let review_raw = yaml_str(win_map, "review_date")
  let window : @camp.CampaignWindow = {
    start: parse_opt_date(start_raw, "window.start"),
    end: parse_opt_date(end_raw, "window.end"),
    review_date: parse_opt_date(review_raw, "window.review_date"),
  }
  let effort_id = {
    let v = clamp_scalar(yaml_str(src, "effort_id"), "effort_id", problems)
    if v.is_empty() {
      campaign_id
    } else {
      v
    }
  }
  let charter_decl = {
    let c1 = yaml_str(src, "charter_doc")
    if !c1.is_empty() {
      c1
    } else {
      yaml_str(src, "charter")
    }
  }
  let scope_map = yaml_submap(src, "scope")
  let scope : @camp.CampaignScope = {
    repos: yaml_str_list(scope_map, "repos", max_overview_list, problems),
    surfaces: yaml_str_list(scope_map, "surfaces", max_overview_list, problems),
    include_rules: {
      let a = yaml_str_list(scope_map, "include", max_overview_list, problems)
      if !a.is_empty() {
        a
      } else {
        yaml_str_list(scope_map, "includes", max_overview_list, problems)
      }
    },
    exclude_rules: {
      let a = yaml_str_list(scope_map, "exclude", max_overview_list, problems)
      if !a.is_empty() {
        a
      } else {
        yaml_str_list(scope_map, "excludes", max_overview_list, problems)
      }
    },
    sources: yaml_str_list(scope_map, "sources", max_overview_list, problems),
    severity_policy: parse_severity_policy(scope_map, problems),
  }
  let ops_map = yaml_submap(src, "operations")
  let operations : @camp.CampaignOperations = {
    cadence: clamp_scalar(
      yaml_str(ops_map, "cadence"),
      "operations.cadence",
      problems,
    ),
    triage_policy: {
      let tp = yaml_str(ops_map, "triage_policy")
      let raw_tp = if !tp.is_empty() {
        tp
      } else {
        yaml_str(ops_map, "commit_policy")
      }
      clamp_scalar(raw_tp, "operations.triage_policy", problems)
    },
    skills: yaml_str_list(ops_map, "skills", 20, problems),
  }
  let links = parse_links(src, ops_map, charter_decl, problems)
  let (
    charter_source_path,
    charter_markdown,
    charter_has_frontmatter,
    charter_truncated,
  ) = load_charter_markdown(campaign_root, charter_decl, problems)
  let latest_commit = read_latest_campaign_commit(campaign_root, redacted_count)
  let rollups = @camp.compute_overview_rollups(
    items,
    commitments,
    scope,
    today,
    explain_diff_agent_configured=is_explain_agent_configured(),
    latest_commit~,
  )
  let declared = !summary.is_empty() ||
    !status.is_empty() ||
    !phase.is_empty() ||
    !owners.is_empty() ||
    !window.is_empty() ||
    !charter_source_path.is_empty() ||
    !scope.is_empty() ||
    !operations.is_empty() ||
    !links.is_empty()
  {
    declared,
    summary,
    status,
    phase,
    owners,
    window,
    effort_id,
    charter_source_path,
    charter_markdown,
    charter_has_frontmatter,
    charter_truncated,
    scope,
    operations,
    links,
    live_matches: [],
    rollups,
    problems,
  }
}
