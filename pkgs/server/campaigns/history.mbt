// HEAD-SHA-cached git-history indexer for `Delivery > Campaigns` (Phase 2 / D11).
//
// Derives directly from the bundle repo's `git log -p -- items/` (zero second
// ledger!) and caches parsed commit transitions atomically under
// `<git_dir>/mc-history-index/v1/<head_sha>.json` (`0o700`/`0o600`, symlink-refused)
// so `git status --porcelain` stays 100% clean.
//
// Powers:
// - Per-person "Since you last looked" cursor (stored outside git in `cursor.json`)
//   with fallback toggle to "Since last export"
// - Honest git-derived time-in-state & Board aging pills (per-campaign `stale_limits`)
// - Filterable reverse-chronological Journal feed (redaction-safe)
// - Full Commitments: stalled open PRs (7d+) & "Where work is stuck" clusters
// - D14 exported rank rubric (`campaign.yaml::rank_rubric`)

///|
fn parse_iso_ymd(raw : String) -> (Int32, Int32, Int32)? {
  let clean = raw.trim().to_owned()
  guard clean.length() >= 10 else { return None }
  let date_part = clean[:10].to_owned()
  let parts : Array[String] = []
  for p in date_part.split("-") {
    parts.push(p.to_owned())
  }
  guard parts.length() == 3 else { return None }
  let y = parse_int_or(parts[0], -1)
  let m = parse_int_or(parts[1], -1)
  let d = parse_int_or(parts[2], -1)
  if y < 1970 || m < 1 || m > 12 || d < 1 || d > 31 {
    return None
  }
  Some((y, m, d))
}

///|
/// Civil date to days since Unix epoch (Howard Hinnant algorithm).
fn days_from_civil(y0 : Int32, m : Int32, d : Int32) -> Int32 {
  let y = if m <= 2 { y0 - 1 } else { y0 }
  let era = if y >= 0 { y / 400 } else { (y - 399) / 400 }
  let yoe = y - era * 400
  let mp = if m > 2 { m - 3 } else { m + 9 }
  let doy = (153 * mp + 2) / 5 + d - 1
  let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
  era * 146097 + doe - 719468
}

///|
/// Computes non-negative calendar days between `from_iso` and `to_iso`.
pub fn calendar_days_between(from_iso : String, to_iso : String) -> Int32? {
  guard parse_iso_ymd(from_iso) is Some((fy, fm, fd)) &&
    parse_iso_ymd(to_iso) is Some((ty, tm, td)) else {
    return None
  }
  let diff = days_from_civil(ty, tm, td) - days_from_civil(fy, fm, fd)
  Some(if diff < 0 { 0 } else { diff })
}

///|
/// Reads optional `stale_limits` and `rank_rubric` from `campaign.yaml`.
pub async fn read_campaign_phase2_meta(
  campaign_root : String,
) -> (@camp.StaleLimits, @camp.RankRubric) noraise {
  let defaults = @camp.StaleLimits::defaults()
  let meta_path = join_path(campaign_root, "campaign.yaml")
  let raw : String? = Some(@async_fs.read_file(meta_path).text()) catch {
    _ => None
  }
  let text = match raw {
    Some(t) => t
    None => return (defaults, @camp.RankRubric::empty())
  }
  let map = match parse_yaml_map(text) {
    Some(m) => m
    None => return (defaults, @camp.RankRubric::empty())
  }
  let sl_map = yaml_submap(map, "stale_limits")
  let stale_limits : @camp.StaleLimits = {
    needs_decision: {
      let v = yaml_int(sl_map, "needs_decision", defaults.needs_decision)
      if v > 0 {
        v
      } else {
        defaults.needs_decision
      }
    },
    approved: {
      let v = yaml_int(sl_map, "approved", defaults.approved)
      if v > 0 {
        v
      } else {
        defaults.approved
      }
    },
    in_progress: {
      let v = yaml_int(sl_map, "in_progress", defaults.in_progress)
      if v > 0 {
        v
      } else {
        defaults.in_progress
      }
    },
    accepted_risk: {
      let v = yaml_int(sl_map, "accepted_risk", defaults.accepted_risk)
      if v > 0 {
        v
      } else {
        defaults.accepted_risk
      }
    },
    deferred: {
      let v = yaml_int(sl_map, "deferred", defaults.deferred)
      if v > 0 {
        v
      } else {
        defaults.deferred
      }
    },
  }
  let rr_map = yaml_submap(map, "rank_rubric")
  let formula = yaml_str(rr_map, "formula")
  let weights : Array[(String, String)] = []
  match rr_map.get("weights") {
    Some(Map(wmap)) =>
      for k, v in wmap {
        let val_str = match v {
          String(s) => s
          Integer(n) => n.to_string()
          Real(r, ..) => r.to_string()
          Boolean(b) => b.to_string()
          _ => ""
        }
        if !k.is_empty() && !val_str.is_empty() {
          weights.push((k, val_str))
        }
      }
    Some(Array(warr)) =>
      for entry in warr {
        if entry is Map(em) {
          let f = yaml_str(em, "factor")
          let w = yaml_str(em, "weight")
          if !f.is_empty() {
            weights.push((f, w))
          }
        }
      }
    _ => ()
  }
  weights.sort_by((a, b) => a.0.compare(b.0))
  (stale_limits, { formula, weights, })
}

///|
/// Pure parser for `git log --format=__MC_COMMIT__%H%x1f%h%x1f%cI%x1f%an%x1f%s -p -- items/`.
/// Produces reverse-chronological structured events plus per-item latest stage-change date.
pub fn parse_git_history_log(
  log_text : String,
  redacted_ids : Map[String, Bool],
) -> (Array[@camp.CampaignJournalEvent], Map[String, String]) {
  let events : Array[@camp.CampaignJournalEvent] = []
  let stage_since : Map[String, String] = Map([])
  let mut cur_sha = ""
  let mut cur_short = ""
  let mut cur_date = ""
  let mut cur_author = ""
  let mut cur_item = ""
  let mut cur_new_file = false
  let mut old_triage_status = ""
  let mut new_triage_status = ""
  let mut old_hunt_state = ""
  let mut new_hunt_state = ""
  let mut evidence_changed = false
  let flush_item = fn() {
    if cur_sha.is_empty() || cur_item.is_empty() {
      return
    }
    let is_red = redacted_ids.contains(cur_item)
    let date_ymd = if cur_date.length() >= 10 {
      cur_date[:10].to_owned()
    } else {
      cur_date
    }
    if cur_new_file {
      let to_st = if !new_triage_status.is_empty() {
        @camp.stage_of(new_triage_status)
      } else if !new_hunt_state.is_empty() {
        @camp.stage_of(new_hunt_state)
      } else {
        "needs_decision"
      }
      if !stage_since.contains(cur_item) && !date_ymd.is_empty() {
        stage_since[cur_item] = date_ymd
      }
      events.push({
        commit_sha: cur_sha,
        short_sha: cur_short,
        committed_at: cur_date,
        author: cur_author,
        item_id: cur_item,
        kind: "created",
        from_stage: "",
        to_stage: to_st,
        summary: "Added \{cur_item} in \{@camp.stage_label(to_st)}",
        redacted: is_red,
      })
    } else if !new_triage_status.is_empty() &&
      new_triage_status != old_triage_status {
      let from_st = if old_triage_status.is_empty() {
        "needs_decision"
      } else {
        @camp.stage_of(old_triage_status)
      }
      let to_st = @camp.stage_of(new_triage_status)
      if !stage_since.contains(cur_item) && !date_ymd.is_empty() {
        stage_since[cur_item] = date_ymd
      }
      events.push({
        commit_sha: cur_sha,
        short_sha: cur_short,
        committed_at: cur_date,
        author: cur_author,
        item_id: cur_item,
        kind: "triage_changed",
        from_stage: from_st,
        to_stage: to_st,
        summary: "Triaged \{cur_item}: \{@camp.stage_label(from_st)} → \{@camp.stage_label(to_st)}",
        redacted: is_red,
      })
    } else if !new_hunt_state.is_empty() && new_hunt_state != old_hunt_state {
      let from_st = if old_hunt_state.is_empty() {
        "needs_decision"
      } else {
        @camp.stage_of(old_hunt_state)
      }
      let to_st = @camp.stage_of(new_hunt_state)
      if !stage_since.contains(cur_item) && !date_ymd.is_empty() {
        stage_since[cur_item] = date_ymd
      }
      events.push({
        commit_sha: cur_sha,
        short_sha: cur_short,
        committed_at: cur_date,
        author: cur_author,
        item_id: cur_item,
        kind: "state_changed",
        from_stage: from_st,
        to_stage: to_st,
        summary: "Updated \{cur_item} state: \{@camp.stage_label(from_st)} → \{@camp.stage_label(to_st)}",
        redacted: is_red,
      })
    } else if evidence_changed {
      events.push({
        commit_sha: cur_sha,
        short_sha: cur_short,
        committed_at: cur_date,
        author: cur_author,
        item_id: cur_item,
        kind: "evidence_updated",
        from_stage: "",
        to_stage: "",
        summary: "Updated evidence metadata on \{cur_item}",
        redacted: is_red,
      })
    }
    cur_item = ""
    cur_new_file = false
    old_triage_status = ""
    new_triage_status = ""
    old_hunt_state = ""
    new_hunt_state = ""
    evidence_changed = false
  }
  for raw_line in log_text.split("\n") {
    let line = raw_line.trim_end(chars="\r").to_owned()
    if line.strip_prefix("__MC_COMMIT__") is Some(meta_view) {
      flush_item()
      let parts : Array[String] = []
      for p in meta_view.split("\u{1f}") {
        parts.push(p.to_owned())
      }
      if parts.length() >= 4 {
        cur_sha = parts[0]
        cur_short = parts[1]
        cur_date = parts[2]
        cur_author = parts[3]
      }
      continue
    }
    if line.has_prefix("diff --git ") {
      flush_item()
      // Format: diff --git a/items/HUNT-001.md b/items/HUNT-001.md
      if line.rev_split_once(" b/") is Some((_, bpath)) {
        let bp = bpath.to_owned()
        if bp.has_prefix("items/") && bp.has_suffix(".md") {
          cur_item = item_id_from_rel_path(bp)
        }
      }
      continue
    }
    if cur_item.is_empty() {
      continue
    }
    if line.has_prefix("new file mode ") {
      cur_new_file = true
      continue
    }
    if line.has_prefix("-  status:") {
      let val = line[10:].trim().trim(chars="\"'").to_owned()
      if !val.is_empty() {
        old_triage_status = val
      }
    } else if line.has_prefix("+  status:") {
      let val = line[10:].trim().trim(chars="\"'").to_owned()
      if !val.is_empty() {
        new_triage_status = val
      }
    } else if line.has_prefix("-  state:") {
      let val = line[9:].trim().trim(chars="\"'").to_owned()
      if !val.is_empty() {
        old_hunt_state = val
      }
    } else if line.has_prefix("+  state:") {
      let val = line[9:].trim().trim(chars="\"'").to_owned()
      if !val.is_empty() {
        new_hunt_state = val
      }
    } else if line.has_prefix("+  tier:") ||
      line.has_prefix("+  severity:") ||
      line.has_prefix("+  support_weight:") {
      evidence_changed = true
    }
  }
  flush_item()
  (events, stage_since)
}

///|
/// Computes honest time-in-state aging classification for one item.
pub fn compute_item_aging(
  stage : String,
  since_date : String,
  fallback_age_days : Int32,
  today : String,
  limits : @camp.StaleLimits,
) -> @camp.ItemAging {
  let days = match calendar_days_between(since_date, today) {
    Some(d) => d
    None => if fallback_age_days > 0 { fallback_age_days } else { 0 }
  }
  let limit = limits.limit_for(stage)
  if limit <= 0 || stage == "closed" {
    return {
      days_in_state: days,
      since_date,
      limit_days: limit,
      level: "ok",
      reason: "\{days}d in \{@camp.stage_label(stage)}",
    }
  }
  let level = if days >= limit * 2 {
    "red"
  } else if days >= limit {
    "amber"
  } else {
    "ok"
  }
  let reason = match level {
    "red" =>
      "Overdue \{days}d in \{@camp.stage_label(stage)} (>= 2× \{limit}d limit)"
    "amber" =>
      "Stale \{days}d in \{@camp.stage_label(stage)} (>= \{limit}d limit)"
    _ => "\{days}d in \{@camp.stage_label(stage)} (limit \{limit}d)"
  }
  { days_in_state: days, since_date, limit_days: limit, level, reason, }
}

///|
/// Computes "Since you last looked" delta pills from reverse-chronological events.
pub fn compute_since_last_looked(
  events : Array[@camp.CampaignJournalEvent],
  head_sha : String,
  cursor_sha : String,
  compare_mode : String,
  resurfaced_items : Int32,
) -> @camp.SinceLastLookedDelta {
  let mode = if compare_mode == "last_export" {
    "last_export"
  } else {
    "cursor"
  }
  let mut new_items = 0
  let mut stage_transitions = 0
  let triage_shas : Map[String, Bool] = Map([])
  // Determine effective cutoff commit SHA.
  let cutoff_sha = if mode == "last_export" {
    // Stop at the first non-triage commit older than HEAD (last exporter snapshot).
    let mut found = ""
    let mut saw_head = false
    for ev in events {
      if ev.commit_sha == head_sha {
        saw_head = true
        continue
      }
      if saw_head && ev.kind != "triage_changed" {
        found = ev.commit_sha
        break
      }
    }
    found
  } else {
    cursor_sha
  }
  if cutoff_sha == head_sha && !head_sha.is_empty() {
    return {
      cursor_sha,
      head_sha,
      compare_mode: mode,
      new_items: 0,
      stage_transitions: 0,
      resurfaced_items,
      triage_commits: 0,
      has_changes: resurfaced_items > 0,
    }
  }
  for ev in events {
    if !cutoff_sha.is_empty() && ev.commit_sha == cutoff_sha {
      break
    }
    match ev.kind {
      "created" => new_items = new_items + 1
      "triage_changed" => {
        stage_transitions = stage_transitions + 1
        triage_shas[ev.commit_sha] = true
      }
      "state_changed" => stage_transitions = stage_transitions + 1
      _ => ()
    }
  }
  let triage_commits = triage_shas.length()
  let has_changes = new_items > 0 ||
    stage_transitions > 0 ||
    resurfaced_items > 0 ||
    triage_commits > 0
  {
    cursor_sha,
    head_sha,
    compare_mode: mode,
    new_items,
    stage_transitions,
    resurfaced_items,
    triage_commits,
    has_changes,
  }
}

///|
/// Clean-tree history cache directory under `<git_dir>/mc-history-index/v1`.
async fn history_cache_dir(campaign_root : String) -> String? noraise {
  let (code, git_dir_out, _) = run_git_cmd(campaign_root, [
    "rev-parse", "--git-dir",
  ])
  if code != 0 || git_dir_out.is_empty() {
    return None
  }
  let git_dir = if git_dir_out.has_prefix("/") {
    git_dir_out
  } else {
    join_path(campaign_root, git_dir_out)
  }
  Some(join_path(join_path(git_dir, "mc-history-index"), "v1"))
}

///|
async fn read_cursor_state(campaign_root : String) -> (String, String) noraise {
  guard history_cache_dir(campaign_root) is Some(dir) else {
    return ("", "cursor")
  }
  let path = join_path(dir, "cursor.json")
  match (Some(@async_fs.kind(path, follow_symlink=false)) catch { _ => None }) {
    Some(Regular) => ()
    _ => return ("", "cursor")
  }
  let text = @async_fs.read_file(path).text() catch {
    _ => return ("", "cursor")
  }
  let json = @json.parse(text) catch { _ => return ("", "cursor") }
  guard json is Object(obj) else { return ("", "cursor") }
  let sha = match obj.get("cursor_sha") {
    Some(String(s)) => s
    _ => ""
  }
  let mode = match obj.get("compare_mode") {
    Some(String(s)) if s == "last_export" => "last_export"
    _ => "cursor"
  }
  (sha, mode)
}

///|
/// Atomically persists per-person "Since you last looked" cursor outside git.
pub async fn save_campaign_cursor(
  campaign_root : String,
  req : @camp.CursorUpdateRequest,
  detail : @camp.CampaignDetail,
) -> @camp.CursorUpdateResponse noraise {
  let mode = if req.compare_mode == "last_export" {
    "last_export"
  } else {
    "cursor"
  }
  let target_sha = if !req.head_sha.trim().is_empty() {
    req.head_sha.trim().to_owned()
  } else {
    detail.history.head_sha
  }
  if history_cache_dir(campaign_root) is Some(dir) && ensure_private_dir(dir) {
    let target = join_path(dir, "cursor.json")
    let is_sym = match
      (Some(@async_fs.kind(target, follow_symlink=false)) catch { _ => None }) {
      Some(SymLink) => true
      _ => false
    }
    if !is_sym {
      let payload = Json::object({
        "cursor_sha": Json::string(target_sha),
        "compare_mode": Json::string(mode),
      }).stringify()
      let tmp = target + ".tmp"
      try {
        let f = @async_fs.open(
          tmp,
          mode=WriteOnly,
          create_mode=CreateOrTruncate,
          permission=0o600,
        )
        defer f.close()
        f.write(@utf8.encode(payload))
        @async_fs.rename(tmp, target, replace=true)
      } catch {
        _ => @async_fs.remove(tmp) catch { _ => () }
      }
    }
  }
  let delta = compute_since_last_looked(
    detail.history.events,
    detail.history.head_sha,
    target_sha,
    mode,
    detail.summary.resurfaced_count,
  )
  { ok: true, cursor_sha: target_sha, compare_mode: mode, delta, }
}

///|
/// Builds or loads the HEAD-SHA-cached git history index, attaches honest
/// `ItemAging`, stalled PRs (7d+), and "Where work is stuck" clusters.
pub async fn enrich_detail_with_history(
  campaign_root : String,
  detail : @camp.CampaignDetail,
  today : String,
) -> @camp.CampaignDetail noraise {
  let (stale_limits, rank_rubric) = read_campaign_phase2_meta(campaign_root)
  let (head_code, head_sha, _) = run_git_cmd(campaign_root, [
    "rev-parse", "HEAD",
  ])
  let clean_head = if head_code == 0 { head_sha.trim().to_owned() } else { "" }
  let redacted_ids : Map[String, Bool] = Map([])
  for item in detail.items {
    if item.redacted {
      redacted_ids[item.id] = true
    }
  }
  let mut events : Array[@camp.CampaignJournalEvent] = []
  let mut stage_since : Map[String, String] = Map([])
  let mut loaded_from_cache = false
  if !clean_head.is_empty() &&
    history_cache_dir(campaign_root) is Some(cache_dir) {
    let cache_path = join_path(cache_dir, clean_head + ".json")
    if (Some(@async_fs.kind(cache_path, follow_symlink=false)) catch {
        _ => None
      })
      is Some(Regular) {
      let cached_text = @async_fs.read_file(cache_path).text() catch { _ => "" }
      let cached_json : Json? = Some(@json.parse(cached_text)) catch {
        _ => None
      }
      if cached_json is Some(Object(obj)) {
        let evs : Array[@camp.CampaignJournalEvent]? = match obj.get("events") {
          Some(v) => Some(@json.from_json(v)) catch { _ => None }
          None => None
        }
        let ss : Map[String, String] = Map([])
        if obj.get("stage_since") is Some(Object(smap)) {
          for k, v in smap {
            if v is String(d) {
              ss[k] = d
            }
          }
        }
        if evs is Some(parsed_evs) {
          events = parsed_evs
          stage_since = ss
          loaded_from_cache = true
        }
      }
    }
  }
  if !loaded_from_cache && !clean_head.is_empty() {
    let (log_code, log_out, _) = run_git_cmd(campaign_root, [
      "log", "--no-merges", "-n", "250", "--date=iso-strict", "--format=__MC_COMMIT__%H%x1f%h%x1f%cI%x1f%an%x1f%s",
      "-p", "--", "items/",
    ])
    if log_code == 0 {
      let (parsed_evs, parsed_ss) = parse_git_history_log(log_out, redacted_ids)
      events = parsed_evs
      stage_since = parsed_ss
      if history_cache_dir(campaign_root) is Some(cache_dir) &&
        ensure_private_dir(cache_dir) {
        let cache_path = join_path(cache_dir, clean_head + ".json")
        let is_sym = match
          (Some(@async_fs.kind(cache_path, follow_symlink=false)) catch {
            _ => None
          }) {
          Some(SymLink) => true
          _ => false
        }
        if !is_sym {
          let ss_obj : Map[String, Json] = Map([])
          for k, v in stage_since {
            ss_obj[k] = Json::string(v)
          }
          let payload = Json::object({
            "head_sha": Json::string(clean_head),
            "events": Json::array(events.iter().map(e => e.to_json()).collect()),
            "stage_since": Json::object(ss_obj),
          }).stringify()
          let tmp = cache_path + ".tmp"
          try {
            let f = @async_fs.open(
              tmp,
              mode=WriteOnly,
              create_mode=CreateOrTruncate,
              permission=0o600,
            )
            defer f.close()
            f.write(@utf8.encode(payload))
            @async_fs.rename(tmp, cache_path, replace=true)
          } catch {
            _ => @async_fs.remove(tmp) catch { _ => () }
          }
        }
      }
    }
  }
  // Attach honest ItemAging to every item and compute stalled PRs & stuck clusters.
  let enriched_items : Array[@camp.CampaignItem] = []
  let stalled_prs : Array[@camp.StalledPrRow] = []
  let group_stuck : Map[String, (Int32, Int32, Array[String])] = Map([])
  let repo_stuck : Map[String, (Int32, Int32, Array[String])] = Map([])
  for item in detail.items {
    let since = stage_since.get(item.id).unwrap_or("")
    let aging = compute_item_aging(
      item.stage,
      since,
      item.age_days,
      today,
      stale_limits,
    )
    let updated_item : @camp.CampaignItem = { ..item, aging: Some(aging), }
    enriched_items.push(updated_item)
    // Stalled open PRs (7d+ idle, non-redacted)
    if !item.redacted &&
      !item.fix_pr.trim().is_empty() &&
      item.stage != "closed" {
      let is_merged_or_closed = match item.pr_status {
        Some(ps) => {
          let st = ps.state.trim().to_upper()
          st == "MERGED" || st == "CLOSED"
        }
        None => false
      }
      if !is_merged_or_closed {
        let pr_idle = match item.pr_status {
          Some(ps) if !ps.updated_at.trim().is_empty() =>
            calendar_days_between(ps.updated_at, today).unwrap_or(
              aging.days_in_state,
            )
          _ => aging.days_in_state
        }
        if pr_idle >= 7 {
          stalled_prs.push({
            item_id: item.id,
            title: item.title,
            redacted: false,
            pr_url: item.fix_pr,
            days_idle: pr_idle,
            owner: item.triage.owner,
            pr_status: item.pr_status,
          })
        }
      }
    }
    // Stuck clusters (only real group / repo fields, amber or red aging)
    if aging.level == "amber" || aging.level == "red" {
      let is_red = aging.level == "red"
      if !item.group.trim().is_empty() {
        let k = item.group.trim().to_owned()
        let (r, a, ids) = group_stuck.get(k).unwrap_or((0, 0, []))
        ids.push(item.id)
        group_stuck[k] = (
          if is_red {
            r + 1
          } else {
            r
          },
          if is_red {
            a
          } else {
            a + 1
          },
          ids,
        )
      }
      if !item.repo.trim().is_empty() {
        let k = item.repo.trim().to_owned()
        let (r, a, ids) = repo_stuck.get(k).unwrap_or((0, 0, []))
        ids.push(item.id)
        repo_stuck[k] = (
          if is_red {
            r + 1
          } else {
            r
          },
          if is_red {
            a
          } else {
            a + 1
          },
          ids,
        )
      }
    }
  }
  stalled_prs.sort_by((a, b) => {
    let d = b.days_idle.compare(a.days_idle)
    if d != 0 {
      d
    } else {
      a.item_id.compare(b.item_id)
    }
  })
  let stuck_clusters : Array[@camp.StuckClusterRow] = []
  for k, v in group_stuck {
    let (red_c, amb_c, ids) = v
    if ids.length() >= 2 {
      stuck_clusters.push({
        bucket_kind: "group",
        bucket_name: k,
        stale_count: ids.length(),
        red_count: red_c,
        amber_count: amb_c,
        item_ids: ids,
      })
    }
  }
  for k, v in repo_stuck {
    let (red_c, amb_c, ids) = v
    if ids.length() >= 2 {
      stuck_clusters.push({
        bucket_kind: "repo",
        bucket_name: k,
        stale_count: ids.length(),
        red_count: red_c,
        amber_count: amb_c,
        item_ids: ids,
      })
    }
  }
  stuck_clusters.sort_by((a, b) => {
    let r = b.red_count.compare(a.red_count)
    if r != 0 {
      r
    } else {
      let s = b.stale_count.compare(a.stale_count)
      if s != 0 {
        s
      } else {
        a.bucket_name.compare(b.bucket_name)
      }
    }
  })
  let (cursor_sha, compare_mode) = read_cursor_state(campaign_root)
  let delta = compute_since_last_looked(
    events,
    clean_head,
    cursor_sha,
    compare_mode,
    detail.summary.resurfaced_count,
  )
  let history : @camp.CampaignHistoryIndex = {
    head_sha: clean_head,
    generated_at: today,
    events,
    delta,
    stale_limits,
    rank_rubric,
    stalled_prs,
    stuck_clusters,
  }
  { ..detail, items: enriched_items, history, }
}
