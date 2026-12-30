// Server-side live GitHub PR status reader & clean-tree last-good cache
// for `Delivery > Campaigns` (Phase 1c).
//
// Architectural invariants:
// - NEVER writes ephemeral PR status into tracked git files (`items/*.md`).
// - Stores last-good snapshots atomically under `<git_dir>/mc-pr-status-cache/v1/`
//   (`0o700` dir, `0o600` files, symlink-refused) so `git status --porcelain`
//   stays 100% clean and GitHub outages preserve last-good chips with honest
//   `observed_at` + `stale: true`.
// - Mirrors `pkgs/server/trigger_source_poll.mbt::trigger_checks` semantics for
//   `statusCheckRollup`, extended with `state`, `isDraft`, `reviewDecision`,
//   `mergedAt`, `updatedAt`, and `headRefOid`.
// - Hard-blocks PR fetching/caching for `redacted: true` items.

///|
/// Reduces GitHub's `statusCheckRollup` array using the exact strict semantics
/// of `trigger_source_poll.mbt::trigger_checks` (rejecting unknown states rather
/// than silently treating them as passed).
pub fn reduce_status_check_rollup(checks : Array[Json]) -> String {
  if checks.is_empty() {
    return "UNKNOWN"
  }
  let mut pending = false
  let mut failed = false
  let mut cancelled = false
  let mut passed = false
  for item in checks {
    let value = match item {
      { "state": String(state), .. } => state
      { "status": "COMPLETED", "conclusion": String(result), .. } => result
      { "status": String(status), .. } => status
      _ => return "UNKNOWN"
    }
    match value {
      "FAILURE"
      | "TIMED_OUT"
      | "ERROR"
      | "ACTION_REQUIRED"
      | "STALE"
      | "STARTUP_FAILURE" => failed = true
      "PENDING"
      | "EXPECTED"
      | "IN_PROGRESS"
      | "WAITING"
      | "QUEUED"
      | "REQUESTED" => pending = true
      "CANCELLED" => cancelled = true
      "SUCCESS" => passed = true
      "SKIPPED" | "NEUTRAL" => ()
      _ => return "UNKNOWN"
    }
  }
  if failed {
    "FAILED"
  } else if cancelled {
    "CANCELLED"
  } else if pending {
    "PENDING"
  } else if passed {
    "PASSED"
  } else {
    "SKIPPED"
  }
}

///|
/// Parses JSON output from `gh pr view --json headRefOid,state,isDraft,reviewDecision,mergedAt,updatedAt,statusCheckRollup`.
pub fn parse_gh_pr_view_json(
  pr_url : String,
  raw_json : String,
  observed_at : String,
) -> @camp.PrStatusSnapshot? {
  let parsed = @json.parse(raw_json) catch { _ => return None }
  guard parsed is Object(obj) else { return None }
  let get_str = fn(k : String) -> String {
    match obj.get(k) {
      Some(String(s)) => s
      _ => ""
    }
  }
  let state = {
    let s = get_str("state").trim().to_upper().to_owned()
    if s.is_empty() {
      "UNKNOWN"
    } else {
      s
    }
  }
  let is_draft = match obj.get("isDraft") {
    Some(True) => true
    _ => false
  }
  let review_decision = get_str("reviewDecision").trim().to_upper().to_owned()
  let head_ref_oid = get_str("headRefOid").trim().to_owned()
  let merged_at = get_str("mergedAt").trim().to_owned()
  let updated_at = get_str("updatedAt").trim().to_owned()
  let checks_state = match obj.get("statusCheckRollup") {
    Some(Array(arr)) => reduce_status_check_rollup(arr)
    _ => "UNKNOWN"
  }
  Some({
    pr_url,
    state,
    is_draft,
    review_decision,
    checks_state,
    head_ref_oid,
    merged_at,
    updated_at,
    observed_at,
    stale: false,
    error: "",
  })
}

///|
/// Resolves `<git_dir>/mc-pr-status-cache/v1` for clean-tree caching.
async fn pr_status_cache_dir(campaign_root : String) -> String? noraise {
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
  Some(join_path(join_path(git_dir, "mc-pr-status-cache"), "v1"))
}

///|
fn pr_cache_filename(pr_url : String) -> String {
  sha256_hex(pr_url.trim().to_owned()) + ".json"
}

///|
async fn ensure_private_dir(dir : String) -> Bool noraise {
  match (Some(@async_fs.kind(dir, follow_symlink=false)) catch { _ => None }) {
    Some(SymLink) => return false
    Some(Directory) => return true
    Some(_) => return false
    None => ()
  }
  @async_fs.mkdir(dir, recursive=true, allow_exist=true, permission=0o700) catch {
    _ => return false
  }
  true
}

///|
/// Reads a last-good PR status snapshot from the clean-tree cache if present.
pub async fn load_cached_pr_status(
  campaign_root : String,
  pr_url : String,
) -> @camp.PrStatusSnapshot? noraise {
  guard pr_status_cache_dir(campaign_root) is Some(cache_dir) else {
    return None
  }
  let path = join_path(cache_dir, pr_cache_filename(pr_url))
  match (Some(@async_fs.kind(path, follow_symlink=false)) catch { _ => None }) {
    Some(Regular) => ()
    _ => return None
  }
  let text = @async_fs.read_file(path).text() catch { _ => return None }
  let json = @json.parse(text) catch { _ => return None }
  let snap : @camp.PrStatusSnapshot = @json.from_json(json) catch {
    _ => return None
  }
  Some(snap)
}

///|
/// Atomically persists a PR status snapshot under `<git_dir>/mc-pr-status-cache/v1/`.
pub async fn save_cached_pr_status(
  campaign_root : String,
  snap : @camp.PrStatusSnapshot,
) -> Unit noraise {
  guard pr_status_cache_dir(campaign_root) is Some(cache_dir) else { return }
  guard ensure_private_dir(cache_dir) else { return }
  let target = join_path(cache_dir, pr_cache_filename(snap.pr_url))
  match
    (Some(@async_fs.kind(target, follow_symlink=false)) catch { _ => None }) {
    Some(SymLink) => return
    _ => ()
  }
  let tmp = target + ".tmp"
  let payload = snap.to_json().stringify()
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

///|
/// Removes any cached PR snapshot (e.g., if an item becomes `redacted: true`).
pub async fn purge_cached_pr_status(
  campaign_root : String,
  pr_url : String,
) -> Unit noraise {
  if pr_url.trim().is_empty() {
    return
  }
  guard pr_status_cache_dir(campaign_root) is Some(cache_dir) else { return }
  let target = join_path(cache_dir, pr_cache_filename(pr_url))
  @async_fs.remove(target) catch {
    _ => ()
  }
}

///|
/// Joins cached PR status snapshots onto loaded campaign items & commitments
/// without performing blocking network I/O on initial page load.
pub async fn enrich_detail_with_cached_pr_statuses(
  campaign_root : String,
  detail : @camp.CampaignDetail,
) -> @camp.CampaignDetail noraise {
  let cache : Map[String, @camp.PrStatusSnapshot] = Map([])
  let enriched_items : Array[@camp.CampaignItem] = []
  for item in detail.items {
    if item.redacted {
      if !item.fix_pr.trim().is_empty() {
        purge_cached_pr_status(campaign_root, item.fix_pr)
      }
      enriched_items.push({ ..item, pr_status: None, })
      continue
    }
    let url = item.fix_pr.trim().to_owned()
    if url.is_empty() {
      enriched_items.push(item)
      continue
    }
    let snap = match cache.get(url) {
      Some(s) => Some(s)
      None =>
        match load_cached_pr_status(campaign_root, url) {
          Some(s) => {
            cache[url] = s
            Some(s)
          }
          None => None
        }
    }
    enriched_items.push({ ..item, pr_status: snap, })
  }
  let enriched_commitments : Array[@camp.CommitmentRow] = []
  for row in detail.commitments {
    if row.redacted || row.pr_url.trim().is_empty() {
      enriched_commitments.push({ ..row, pr_status: None, })
      continue
    }
    let url = row.pr_url.trim().to_owned()
    let snap = match cache.get(url) {
      Some(s) => Some(s)
      None => load_cached_pr_status(campaign_root, url)
    }
    enriched_commitments.push({ ..row, pr_status: snap, })
  }
  { ..detail, items: enriched_items, commitments: enriched_commitments, }
}

///|
/// Default live PR fetcher invoking `gh pr view` directly (argv-only, no shell).
async fn default_gh_pr_fetcher(
  campaign_root : String,
  owner : String,
  repo : String,
  pr_number : Int32,
) -> Result[String, String] noraise {
  let (code, out, err) = @process.collect_output(
    "gh",
    [
      "pr",
      "view",
      pr_number.to_string(),
      "--repo",
      "\{owner}/\{repo}",
      "--json",
      "headRefOid,state,isDraft,reviewDecision,mergedAt,updatedAt,statusCheckRollup",
    ],
    cwd=campaign_root,
    inherit_env=true,
    extra_env=Map([("GH_PROMPT_DISABLED", "1")]),
  ) catch {
    _ => return Err("GitHub CLI (gh) could not be invoked.")
  }
  let out_text = out.text() catch { _ => "" }
  let err_text = err.text() catch { _ => "" }
  if code != 0 {
    let msg = err_text.trim().to_owned()
    return Err(
      if msg.is_empty() {
        "gh pr view exited with code \{code}."
      } else {
        msg
      },
    )
  }
  Ok(out_text)
}

///|
/// Refreshes live PR status for non-redacted campaign items, updating the
/// clean-tree disk cache and falling back honestly to last-good cached chips
/// (`stale: true`, preserving original `observed_at`) on GitHub outages.
pub async fn refresh_campaign_pr_statuses(
  campaign_root : String,
  detail : @camp.CampaignDetail,
  req : @camp.PrStatusRefreshRequest,
  observed_at : String,
  fetcher? : async (String, String, Int32) -> Result[String, String] noraise,
) -> @camp.PrStatusRefreshResponse noraise {
  let allow_filter : Map[String, Bool] = Map([])
  for u in req.pr_urls {
    let clean = u.trim().to_owned()
    if !clean.is_empty() {
      allow_filter[clean] = true
    }
  }
  let targets : Array[String] = []
  let seen : Map[String, Bool] = Map([])
  for item in detail.items {
    if item.redacted {
      if !item.fix_pr.trim().is_empty() {
        purge_cached_pr_status(campaign_root, item.fix_pr)
      }
      continue
    }
    let url = item.fix_pr.trim().to_owned()
    if url.is_empty() || seen.contains(url) {
      continue
    }
    if !allow_filter.is_empty() && !allow_filter.contains(url) {
      continue
    }
    seen[url] = true
    targets.push(url)
  }
  let statuses : Map[String, @camp.PrStatusSnapshot] = Map([])
  let mut any_live = false
  let mut last_err = ""
  for url in targets {
    let existing = load_cached_pr_status(campaign_root, url)
    match @camp.parse_github_pr_url(url) {
      None => {
        if existing is Some(cached) {
          statuses[url] = {
            ..cached,
            stale: true,
            error: "Unsupported non-GitHub PR URL.",
          }
        }
        continue
      }
      Some((owner, repo, pr_num)) => {
        let fetched = match fetcher {
          Some(f) => f(owner, repo, pr_num)
          None => default_gh_pr_fetcher(campaign_root, owner, repo, pr_num)
        }
        match fetched {
          Ok(raw_json) =>
            match parse_gh_pr_view_json(url, raw_json, observed_at) {
              Some(snap) => {
                any_live = true
                save_cached_pr_status(campaign_root, snap)
                statuses[url] = snap
              }
              None => {
                last_err = "Could not parse GitHub PR status JSON."
                if existing is Some(cached) {
                  statuses[url] = { ..cached, stale: true, error: last_err, }
                }
              }
            }
          Err(msg) => {
            last_err = msg
            match existing {
              Some(cached) =>
                // Preserve last-good snapshot & original observed_at without clobbering disk!
                statuses[url] = { ..cached, stale: true, error: msg, }
              None =>
                statuses[url] = {
                  ..@camp.PrStatusSnapshot::empty(url),
                  stale: true,
                  error: msg,
                }
            }
          }
        }
      }
    }
  }
  {
    statuses,
    observed_at,
    live_available: any_live || targets.is_empty(),
    error: if any_live {
      ""
    } else {
      last_err
    },
  }
}
