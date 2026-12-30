// Filesystem discovery, confinement + SHA-256 verification, workspace lockfile,
// and session-batched isolated-index Git committer for `hunt-bundle.v1`.
//
// Safety invariants:
// - NEVER uses demo identity (`Orbit Calendar Demo`). Requires real git
//   `user.name` and `user.email` (fail-closed if unset).
// - NEVER sweeps unrelated staged files from `.git/index` (commits via
//   `git commit --only` / isolated index over ONLY the patched item paths).
// - ALWAYS uses ID-only commit subjects so redacted titles never leak to git.
// - Supports `write_mode: "local-commit"` (default) and `"branch-and-pr"`.

///|
/// Feature flag gate `hunt_campaigns`. Defaults to enabled and can be disabled
/// cleanly via `MC_FLAG_HUNT_CAMPAIGNS=false|0|off`.
pub fn is_hunt_campaigns_enabled() -> Bool {
  match @env.get_env_var("MC_FLAG_HUNT_CAMPAIGNS") {
    Some(v) =>
      match v.trim().to_lower() {
        "0" | "false" | "off" | "disabled" => false
        _ => true
      }
    None => true
  }
}

///|
fn join_path(a : String, b : String) -> String {
  if a.has_suffix("/") {
    a + b
  } else {
    a + "/" + b
  }
}

///|
fn campaign_id_from_dir(root : String) -> String {
  let trimmed = root.trim_end(chars="/").to_owned()
  match trimmed.rev_split_once("/") {
    Some((_, name)) if !name.is_empty() => name.to_owned()
    _ => "campaign"
  }
}

///|
/// Reads optional `campaign.yaml` metadata from a `hunt-bundle.v1` root.
async fn read_campaign_meta(
  root : String,
) -> (String, String, String, Int32) noraise {
  let fallback_id = campaign_id_from_dir(root)
  let meta_path = join_path(root, "campaign.yaml")
  let raw : String? = Some(@async_fs.read_file(meta_path).text()) catch {
    _ => None
  }
  match raw {
    None => (fallback_id, fallback_id, "local-commit", 0)
    Some(text) =>
      match parse_yaml_map(text) {
        None => (fallback_id, fallback_id, "local-commit", 0)
        Some(m) => {
          let id = {
            let v = yaml_str(m, "id")
            if v.is_empty() {
              fallback_id
            } else {
              v
            }
          }
          let title = {
            let v = yaml_str(m, "title")
            if v.is_empty() {
              id
            } else {
              v
            }
          }
          let write_mode = {
            let v = yaml_str(m, "write_mode")
            if v == "branch-and-pr" {
              "branch-and-pr"
            } else {
              "local-commit"
            }
          }
          let unmatched = yaml_int(m, "unmatched_support_reports", 0)
          (id, title, write_mode, unmatched)
        }
      }
  }
}

///|
/// Verifies that `rel_path` is strictly confined under `campaign_root/items/`
/// with no `..`, no absolute path, and no symlink escaping `campaign_root`.
pub async fn verify_confined_item_path(
  campaign_root : String,
  rel_path : String,
) -> Result[String, String] noraise {
  if rel_path.is_empty() ||
    rel_path.has_prefix("/") ||
    rel_path.contains("\\") ||
    rel_path.contains("..") ||
    !rel_path.has_prefix("items/") ||
    !rel_path.has_suffix(".md") {
    return Err("Item path '\{rel_path}' is outside confined items/*.md scope.")
  }
  let root_real = @async_fs.realpath(campaign_root) catch {
    _ => return Err("Campaign root '\{campaign_root}' could not be resolved.")
  }
  let target = join_path(root_real, rel_path)
  let kind = @async_fs.kind(target, follow_symlink=false) catch {
    _ => return Err("Item file '\{rel_path}' was not found.")
  }
  if kind is SymLink {
    return Err("Symlinked item file '\{rel_path}' is refused.")
  }
  let target_real = @async_fs.realpath(target) catch {
    _ => return Err("Item path '\{rel_path}' could not be resolved.")
  }
  let prefix = if root_real.has_suffix("/") {
    root_real
  } else {
    root_real + "/"
  }
  if !target_real.has_prefix(prefix) {
    return Err("Item path '\{rel_path}' escapes campaign root.")
  }
  Ok(target_real)
}

///|
/// Returns true if `dir` looks like a `hunt-bundle.v1` campaign directory.
async fn is_campaign_dir(dir : String) -> Bool noraise {
  let items_dir = join_path(dir, "items")
  let has_items = match
    (Some(@async_fs.kind(items_dir, follow_symlink=false)) catch { _ => None }) {
    Some(Directory) => true
    _ => false
  }
  if !has_items {
    return false
  }
  let has_meta = @async_fs.exists(join_path(dir, "campaign.yaml")) catch {
    _ => false
  }
  if has_meta {
    return true
  }
  let entries = @async_fs.readdir(items_dir) catch { _ => return false }
  for name in entries {
    if name.has_suffix(".md") {
      return true
    }
  }
  false
}

///|
/// Collects candidate campaign root directories from workspace roots and
/// optional `MC_CAMPAIGNS_DIR` environment variable.
pub async fn find_campaign_roots(
  workspace_roots : Array[String],
) -> Array[String] noraise {
  let candidates : Array[String] = []
  let seen : Map[String, Bool] = Map([])
  let add_if_campaign = async fn(dir : String) noraise {
    if is_campaign_dir(dir) {
      let real = @async_fs.realpath(dir) catch { _ => dir }
      if !seen.contains(real) {
        seen[real] = true
        candidates.push(real)
      }
    }
  }
  if @env.get_env_var("MC_CAMPAIGNS_DIR") is Some(env_dir) {
    let d = env_dir.trim().to_owned()
    if !d.is_empty() {
      add_if_campaign(d)
      let subs = @async_fs.readdir(d) catch { _ => [] }
      for sub in subs {
        add_if_campaign(join_path(d, sub))
      }
    }
  }
  for root in workspace_roots {
    add_if_campaign(root)
    let nested = join_path(root, "campaigns")
    let subs = @async_fs.readdir(nested) catch { _ => [] }
    for sub in subs {
      add_if_campaign(join_path(nested, sub))
    }
  }
  candidates
}

///|
/// Loads a complete `hunt-bundle.v1` campaign with ALL items (zero top-20 cap,
/// zero 50-finding cap), chronologically sorted commitments, and redaction-safe
/// overview metadata & operational rollups.
pub async fn load_campaign_detail(
  campaign_root : String,
  today~ : String = "",
) -> Result[@camp.CampaignDetail, String] noraise {
  let (id, title, write_mode, unmatched_support_reports) = read_campaign_meta(
    campaign_root,
  )
  let items_dir = join_path(campaign_root, "items")
  let names = @async_fs.readdir(items_dir) catch {
    _ => return Err("Could not read items/ directory in '\{campaign_root}'.")
  }
  names.sort()
  let items : Array[@camp.CampaignItem] = []
  let commitments : Array[@camp.CommitmentRow] = []
  let mut active_items = 0
  let mut superseded_items = 0
  let mut needs_decision_count = 0
  let mut expiring_soon_count = 0
  let mut redacted_count = 0
  let mut resurfaced_count = 0
  for name in names {
    if !name.has_suffix(".md") {
      continue
    }
    let rel_path = "items/" + name
    let abs_path = match verify_confined_item_path(campaign_root, rel_path) {
      Ok(p) => p
      Err(_) => continue
    }
    let raw = @async_fs.read_file(abs_path).text() catch { _ => continue }
    let item = parse_campaign_item(rel_path, raw)
    if item.state.trim().to_lower() == "superseded" ||
      !item.merged_into.is_empty() {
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
  // Sort items by rank ascending, then id ascending.
  items.sort_by(fn(a, b) {
    let r = a.rank.compare(b.rank)
    if r != 0 {
      r
    } else {
      a.id.compare(b.id)
    }
  })
  // Sort commitments chronologically by expires_on ascending (empty last).
  commitments.sort_by(fn(a, b) {
    match (a.expires_on.is_empty(), b.expires_on.is_empty()) {
      (true, false) => 1
      (false, true) => -1
      _ => {
        let d = a.expires_on.compare(b.expires_on)
        if d != 0 {
          d
        } else {
          a.item_id.compare(b.item_id)
        }
      }
    }
  })
  let summary : @camp.CampaignSummary = {
    id,
    title,
    root_path: campaign_root,
    write_mode,
    total_items: items.length(),
    active_items,
    superseded_items,
    needs_decision_count,
    expiring_soon_count,
    redacted_count,
    unmatched_support_reports,
    resurfaced_count,
  }
  let overview = load_campaign_overview(
    campaign_root, id, items, commitments, redacted_count, today,
  )
  let detail : @camp.CampaignDetail = {
    summary,
    items,
    commitments,
    overview,
    history: @camp.CampaignHistoryIndex::empty(),
    health: @camp.CampaignHealthReport::empty(),
  }
  let with_pr = enrich_detail_with_cached_pr_statuses(campaign_root, detail)
  let with_hist = enrich_detail_with_history(campaign_root, with_pr, today)
  let health = @camp.compute_campaign_health(with_hist.items)
  Ok({ ..with_hist, health, })
}

///|
/// Lists summaries for all discovered campaigns.
pub async fn discover_campaigns(
  workspace_roots : Array[String],
) -> Array[@camp.CampaignSummary] noraise {
  let roots = find_campaign_roots(workspace_roots)
  let out : Array[@camp.CampaignSummary] = []
  for root in roots {
    if load_campaign_detail(root) is Ok(detail) {
      out.push(detail.summary)
    }
  }
  out
}

///|
/// Finds a campaign root directory by campaign ID.
pub async fn find_campaign_by_id(
  workspace_roots : Array[String],
  campaign_id : String,
) -> String? noraise {
  let roots = find_campaign_roots(workspace_roots)
  for root in roots {
    let (id, _, _, _) = read_campaign_meta(root)
    if id == campaign_id {
      return Some(root)
    }
  }
  None
}

///|
/// Generates live YAML diff previews and runs write-time validation without
/// mutating disk or git.
pub async fn preview_campaign_session(
  campaign_root : String,
  req : @camp.StagePreviewRequest,
) -> Result[@camp.StagePreviewResponse, String] noraise {
  let previews : Array[@camp.FileDiffPreview] = []
  let ids : Array[String] = []
  let mut all_valid = true
  for dec in req.decisions {
    let abs_path = match
      verify_confined_item_path(campaign_root, dec.rel_path) {
      Ok(p) => p
      Err(msg) => {
        all_valid = false
        previews.push({
          item_id: dec.item_id,
          rel_path: dec.rel_path,
          diff: "",
          validation_errors: [msg],
        })
        continue
      }
    }
    let raw = @async_fs.read_file(abs_path).text() catch {
      _ => {
        all_valid = false
        previews.push({
          item_id: dec.item_id,
          rel_path: dec.rel_path,
          diff: "",
          validation_errors: ["Could not read '\{dec.rel_path}'."],
        })
        continue
      }
    }
    let item = parse_campaign_item(dec.rel_path, raw)
    let is_ext = item.triage.status == "accepted_risk" &&
      dec.triage.status == "accepted_risk" &&
      dec.triage.extended_count > item.triage.extended_count
    let errs = @camp.validate_decision(item, dec.triage, is_extension=is_ext)
    if !dec.expected_fingerprint.is_empty() &&
      dec.expected_fingerprint != item.fingerprint {
      errs.push(
        "File '\{dec.rel_path}' changed on disk since last load (SHA-256 mismatch).",
      )
    }
    let diff = match patch_triage_frontmatter(raw, dec.triage) {
      Ok(patched) => unified_diff_preview(dec.rel_path, raw, patched)
      Err(err) => {
        errs.push(err)
        ""
      }
    }
    if !errs.is_empty() {
      all_valid = false
    } else {
      ids.push(item.id)
    }
    previews.push({
      item_id: item.id,
      rel_path: dec.rel_path,
      diff,
      validation_errors: errs,
    })
  }
  Ok({
    previews,
    proposed_commit_subject: @camp.format_id_only_commit_subject(ids),
    valid: all_valid && !req.decisions.is_empty(),
  })
}

///|
/// Runs git inside `repo_root` preserving user git config (for real identity)
/// while setting `GIT_TERMINAL_PROMPT=0` and optional `GIT_INDEX_FILE`.
async fn run_git_cmd(
  repo_root : String,
  args : Array[String],
  extra_env~ : Map[String, String] = Map([]),
  isolate_global_config~ : Bool = false,
) -> (Int32, String, String) noraise {
  let env : Map[String, String] = Map([("GIT_TERMINAL_PROMPT", "0")])
  if isolate_global_config {
    env["GIT_CONFIG_NOSYSTEM"] = "1"
    env["GIT_CONFIG_GLOBAL"] = "/dev/null"
  }
  for k, v in extra_env {
    env[k] = v
  }
  let (code, out, err) = @process.collect_output(
    "git",
    args,
    cwd=repo_root,
    inherit_env=true,
    extra_env=env,
  ) catch {
    _ => return (1, "", "Failed to invoke git.")
  }
  let out_text = out.text() catch { _ => "" }
  let err_text = err.text() catch { _ => "" }
  (code, out_text.trim().to_owned(), err_text.trim().to_owned())
}

///|
/// Acquires an exclusive advisory lockfile under `<campaign_root>/.mc-campaign.lock`
/// so exporter writes and human triage sessions never race.
async fn acquire_campaign_lock(
  campaign_root : String,
) -> Result[String, String] noraise {
  let lock_path = join_path(campaign_root, ".mc-campaign.lock")
  for _attempt = 0; _attempt < 20; _attempt = _attempt + 1 {
    let created = try {
      let file = @async_fs.open(
        lock_path,
        mode=WriteOnly,
        create_mode=CreateNew,
        permission=0o600,
      )
      file.close()
      true
    } catch {
      _ => false
    }
    if created {
      return Ok(lock_path)
    }
    @async.sleep(100)
  }
  Err("Campaign workspace is locked by another writer (.mc-campaign.lock).")
}

///|
async fn release_campaign_lock(lock_path : String) -> Unit noraise {
  @async_fs.remove(lock_path) catch {
    _ => ()
  }
}

///|
/// Verifies that real git `user.name` and `user.email` are configured.
/// Fails closed if unset — NEVER falls back to `Orbit Calendar Demo`.
pub async fn verify_real_git_identity(
  repo_root : String,
  isolate_global_config~ : Bool = false,
) -> Result[(String, String), String] noraise {
  let (c1, name, _) = run_git_cmd(
    repo_root,
    ["config", "--get", "user.name"],
    isolate_global_config~,
  )
  let (c2, email, _) = run_git_cmd(
    repo_root,
    ["config", "--get", "user.email"],
    isolate_global_config~,
  )
  if c1 != 0 || name.is_empty() || c2 != 0 || email.is_empty() {
    return Err(
      "Git identity is unset: configure git user.name and user.email before committing triage decisions.",
    )
  }
  if name == "Orbit Calendar Demo" || email == "demo@example.invalid" {
    return Err("Refusing to commit with demo git identity.")
  }
  Ok((name, email))
}

///|
/// Executes a session-batched commit of all staged triage decisions:
/// 1. Acquires exclusive campaign workspace lockfile.
/// 2. Verifies real git `user.name`/`user.email` (fail-closed if unset).
/// 3. Validates every decision & checks SHA-256 fingerprint before touching disk.
/// 4. Losslessly patches ONLY `triage:` blocks in confined `items/*.md` files.
/// 5. Commits ONLY the patched paths via an isolated temporary `GIT_INDEX_FILE`
///    seeded from `HEAD` + `git commit --only -- <paths>` so unrelated staged
///    changes in `.git/index` are NEVER swept into the commit!
/// 6. Uses a strictly ID-only commit subject (zero title / redaction leakage).
pub async fn commit_campaign_session(
  campaign_root : String,
  req : @camp.CommitSessionRequest,
  isolate_global_config~ : Bool = false,
) -> @camp.CommitSessionResult noraise {
  let fail_result = fn(msg : String) -> @camp.CommitSessionResult {
    {
      ok: false,
      commit_sha: "",
      commit_subject: "",
      updated_ids: [],
      write_mode: req.write_mode,
      branch_name: "",
      error: msg,
    }
  }
  if req.decisions.is_empty() {
    return fail_result("No staged decisions to commit.")
  }
  let (_, _, default_mode, _) = read_campaign_meta(campaign_root)
  let mode = if req.write_mode.trim().is_empty() {
    default_mode
  } else {
    req.write_mode.trim().to_owned()
  }
  if mode != "local-commit" && mode != "branch-and-pr" {
    return fail_result("Unsupported write_mode '\{mode}'.")
  }
  let lock_path = match acquire_campaign_lock(campaign_root) {
    Ok(p) => p
    Err(msg) => return fail_result(msg)
  }
  defer (@async.protect_from_cancel(() => release_campaign_lock(lock_path)) catch {
    _ => ()
  })
  // 1. Fail-closed git identity check BEFORE writing any file.
  match verify_real_git_identity(campaign_root, isolate_global_config~) {
    Err(msg) => return fail_result(msg)
    Ok(_) => ()
  }
  // 2. Validate & prepare all patched buffers in memory before touching disk.
  let prepared : Array[(String, String, String, String)] = [] // (item_id, rel_path, abs_path, patched)
  let updated_ids : Array[String] = []
  for dec in req.decisions {
    let abs_path = match
      verify_confined_item_path(campaign_root, dec.rel_path) {
      Ok(p) => p
      Err(msg) => return fail_result(msg)
    }
    let raw = @async_fs.read_file(abs_path).text() catch {
      _ => return fail_result("Could not read '\{dec.rel_path}'.")
    }
    let item = parse_campaign_item(dec.rel_path, raw)
    if !dec.expected_fingerprint.is_empty() &&
      dec.expected_fingerprint != item.fingerprint {
      return fail_result(
        "Fingerprint conflict on '\{dec.rel_path}': file changed on disk since last load.",
      )
    }
    let is_ext = item.triage.status == "accepted_risk" &&
      dec.triage.status == "accepted_risk" &&
      dec.triage.extended_count > item.triage.extended_count
    let errs = @camp.validate_decision(item, dec.triage, is_extension=is_ext)
    if !errs.is_empty() {
      return fail_result("Validation failed for \{item.id}: " + errs.join("; "))
    }
    // Automatically snapshot evidence into triage.decided_on if not provided.
    let triage_with_snap : @camp.TriageState = match dec.triage.decided_on {
      Some(_) => dec.triage
      None =>
        {
          ..dec.triage,
          decided_on: Some({
            tier: item.tier,
            severity: item.severity,
            support_weight: item.support_weight,
          }),
        }
    }
    let patched = match patch_triage_frontmatter(raw, triage_with_snap) {
      Ok(p) => p
      Err(err) => return fail_result(err)
    }
    prepared.push((item.id, dec.rel_path, abs_path, patched))
    updated_ids.push(item.id)
  }
  // 3. If branch-and-pr mode, create/switch to a clean triage branch from HEAD.
  let mut branch_name = ""
  if mode == "branch-and-pr" {
    let (_, short_head, _) = run_git_cmd(
      campaign_root,
      ["rev-parse", "--short", "HEAD"],
      isolate_global_config~,
    )
    let suffix = if short_head.is_empty() { "session" } else { short_head }
    let first_id = updated_ids[0].to_lower()
    branch_name = "triage/campaigns-\{first_id}-\{suffix}"
    let (bc, _, berr) = run_git_cmd(
      campaign_root,
      ["checkout", "-B", branch_name],
      isolate_global_config~,
    )
    if bc != 0 {
      return fail_result("Could not create triage branch: \{berr}")
    }
  }
  // 4. Write patched files atomically (temp sibling + rename).
  let rel_paths : Array[String] = []
  for entry in prepared {
    let (_, rel_path, abs_path, patched) = entry
    let tmp_path = abs_path + ".mc-tmp"
    let write_ok = try {
      let file = @async_fs.open(
        tmp_path,
        mode=WriteOnly,
        create_mode=CreateOrTruncate,
        permission=0o644,
      )
      defer file.close()
      file.write(@utf8.encode(patched))
      @async_fs.rename(tmp_path, abs_path, replace=true)
      true
    } catch {
      _ => false
    }
    if !write_ok {
      @async_fs.remove(tmp_path) catch {
        _ => ()
      }
      return fail_result("Failed to write patched file '\{rel_path}'.")
    }
    rel_paths.push(rel_path)
  }
  // 5. Commit ONLY the patched paths using an isolated GIT_INDEX_FILE seeded from
  //    HEAD, plus `git commit --only -- <paths>`, so unrelated staged files in
  //    `.git/index` are NEVER swept into the commit!
  let subject = @camp.format_id_only_commit_subject(updated_ids)
  let (git_dir_code, git_dir_out, _) = run_git_cmd(
    campaign_root,
    ["rev-parse", "--git-dir"],
    isolate_global_config~,
  )
  let git_dir_abs = if git_dir_code == 0 && !git_dir_out.is_empty() {
    if git_dir_out.has_prefix("/") {
      git_dir_out
    } else {
      join_path(campaign_root, git_dir_out)
    }
  } else {
    join_path(campaign_root, ".git")
  }
  let tmp_index = join_path(git_dir_abs, "mc-campaigns-index.tmp")
  defer (@async_fs.remove(tmp_index) catch { _ => () })
  let iso_env : Map[String, String] = Map([("GIT_INDEX_FILE", tmp_index)])
  let (has_head, _, _) = run_git_cmd(
    campaign_root,
    ["rev-parse", "--verify", "--quiet", "HEAD"],
    isolate_global_config~,
  )
  if has_head == 0 {
    let (rt_code, _, rt_err) = run_git_cmd(
      campaign_root,
      ["read-tree", "HEAD"],
      extra_env=iso_env,
      isolate_global_config~,
    )
    if rt_code != 0 {
      return fail_result("Failed to seed isolated git index: \{rt_err}")
    }
  }
  let add_args : Array[String] = ["add", "--"]
  for rp in rel_paths {
    add_args.push(rp)
  }
  let (add_code, _, add_err) = run_git_cmd(
    campaign_root,
    add_args,
    extra_env=iso_env,
    isolate_global_config~,
  )
  if add_code != 0 {
    return fail_result("Failed to stage patched item files: \{add_err}")
  }
  let commit_args : Array[String] = ["commit", "--only", "-m", subject, "--"]
  for rp in rel_paths {
    commit_args.push(rp)
  }
  let (commit_code, _, commit_err) = run_git_cmd(
    campaign_root,
    commit_args,
    extra_env=iso_env,
    isolate_global_config~,
  )
  if commit_code != 0 {
    return fail_result("Git commit failed: \{commit_err}")
  }
  // Sync ONLY the committed paths into the user's real `.git/index` so git status
  // shows the newly committed files as clean while leaving all other staged
  // changes in `.git/index` untouched!
  let sync_args : Array[String] = ["add", "--"]
  for rp in rel_paths {
    sync_args.push(rp)
  }
  let _ = run_git_cmd(campaign_root, sync_args, isolate_global_config~)
  let (_, sha, _) = run_git_cmd(
    campaign_root,
    ["rev-parse", "HEAD"],
    isolate_global_config~,
  )
  {
    ok: true,
    commit_sha: sha,
    commit_subject: subject,
    updated_ids,
    write_mode: mode,
    branch_name,
    error: "",
  }
}
