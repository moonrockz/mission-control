// Server-side per-item `/explain-diff-html` resolution, hardened git runner,
// untracked artifact cache, optional AI skill runner (`MC_EXPLAIN_DIFF_CMD`),
// and fail-closed redaction enforcement.

///|
let explain_cache_schema : String = "mc-explain-diff-cache.v1"

///|
let max_explain_diff_bytes : Int32 = 262_144

///|
let max_agent_stdout_bytes : Int32 = 524_288

///|
let max_agent_stderr_bytes : Int32 = 16_384

///|
/// Typed error returned by `lookup_item_explain_diff` / `generate_item_explain_diff`
/// for clean HTTP status mapping in `pkgs/server/campaigns_http.mbt`.
pub(all) enum ExplainDiffError {
  BadRequest(String)
  Forbidden(String)
  NotFound(String)
  StaleItem(String)
  AgentFailed(String)
  Internal(String)
}

///|
/// True when an external `/explain-diff-html` skill command is configured via
/// `MC_EXPLAIN_DIFF_CMD`.
pub fn is_explain_agent_configured() -> Bool {
  match @env.get_env_var("MC_EXPLAIN_DIFF_CMD") {
    Some(v) => !v.trim().is_empty()
    None => false
  }
}

///|
priv struct ExplainFrontmatterSources {
  commit : String
  base_ref : String
  head_ref : String
  diff_ref : String
  files : Array[String]
}

///|
fn parse_explain_frontmatter_sources(raw : String) -> ExplainFrontmatterSources {
  let empty : ExplainFrontmatterSources = {
    commit: "",
    base_ref: "",
    head_ref: "",
    diff_ref: "",
    files: [],
  }
  guard split_frontmatter(raw) is Some((_, fm, _, _)) else { return empty }
  guard parse_yaml_map(fm) is Some(fm_map) else { return empty }
  let hunt = yaml_submap(fm_map, "hunt")
  let files : Array[String] = []
  match hunt.get("files") {
    Some(Array(arr)) =>
      for entry in arr {
        if files.length() >= 50 {
          break
        }
        if entry is String(s) && validate_git_pathspec(s) {
          files.push(s.trim().to_owned())
        }
      }
    _ => ()
  }
  {
    commit: yaml_str(hunt, "commit").trim().to_owned(),
    base_ref: yaml_str(hunt, "base_ref").trim().to_owned(),
    head_ref: yaml_str(hunt, "head_ref").trim().to_owned(),
    diff_ref: yaml_str(hunt, "diff_ref").trim().to_owned(),
    files,
  }
}

///|
/// Runs git with strict isolation flags neutralizing hooks, fsmonitor,
/// external diff drivers, textconv filters, and user/system gitconfig.
async fn run_hardened_git(
  repo_root : String,
  args : Array[String],
) -> (Int32, String, String) noraise {
  let full_args : Array[String] = [
    "-c", "core.fsmonitor=false", "-c", "core.hooksPath=/dev/null", "-c", "core.pager=cat",
    "-c", "diff.external=", "-c", "core.attributesfile=/dev/null",
  ]
  for a in args {
    full_args.push(a)
  }
  let extra_env : Map[String, String] = Map([
    ("GIT_TERMINAL_PROMPT", "0"),
    ("GIT_CONFIG_NOSYSTEM", "1"),
    ("GIT_CONFIG_GLOBAL", "/dev/null"),
    ("GIT_OPTIONAL_LOCKS", "0"),
    ("GIT_LITERAL_PATHSPECS", "1"),
    ("GIT_NO_REPLACE_OBJECTS", "1"),
  ])
  let res : (Int32, String, String)? = @async.with_timeout_opt(8_000, () => {
    let (code, out, err) = @process.collect_output(
      "git",
      full_args,
      cwd=repo_root,
      inherit_env=true,
      extra_env~,
    ) catch {
      _ => return (1, "", "git invocation failed")
    }
    let out_text = out.text() catch { _ => "" }
    let err_text = err.text() catch { _ => "" }
    (code, out_text, err_text)
  }) catch {
    _ => None
  }
  match res {
    Some(r) => r
    None => (124, "", "git timed out")
  }
}

///|
/// Resolves an untracked cache directory for one campaign item:
/// - Inside `<git_dir>/mc-explain-diff-cache/v1/<item_hash>` when campaign_root
///   is in a git repo (never polluting `git status --porcelain`).
/// - Under `<TMPDIR or /tmp>/mc-explain-diff-cache/<repo_hash>/v1/<item_hash>`
///   for non-git campaign directories.
async fn explain_item_cache_dir(
  campaign_root : String,
  item_id : String,
) -> String noraise {
  let root_real = @async_fs.realpath(campaign_root) catch { _ => campaign_root }
  let item_hash = sha256_hex(item_id)[:16].to_owned()
  let (code, git_dir_raw, _) = run_hardened_git(root_real, [
    "rev-parse", "--git-dir",
  ])
  let git_dir = git_dir_raw.trim().to_owned()
  if code == 0 && !git_dir.is_empty() {
    let abs_git = if git_dir.has_prefix("/") {
      git_dir
    } else {
      join_path(root_real, git_dir)
    }
    return join_path(
      join_path(join_path(abs_git, "mc-explain-diff-cache"), "v1"),
      item_hash,
    )
  }
  let tmp_base = match @env.get_env_var("TMPDIR") {
    Some(v) if !v.trim().is_empty() => v.trim().to_owned()
    _ => "/tmp"
  }
  let repo_hash = sha256_hex(root_real)[:16].to_owned()
  join_path(
    join_path(
      join_path(join_path(tmp_base, "mc-explain-diff-cache"), repo_hash),
      "v1",
    ),
    item_hash,
  )
}

///|
async fn is_symlink_path(path : String) -> Bool noraise {
  match (Some(@async_fs.kind(path, follow_symlink=false)) catch { _ => None }) {
    Some(SymLink) => true
    _ => false
  }
}

///|
/// Purges any cached explain-diff artifacts for `item_id` (called immediately
/// when a redacted item hits the fail-closed 403 gate).
async fn purge_item_explain_cache(
  campaign_root : String,
  item_id : String,
) -> Unit noraise {
  let dir = explain_item_cache_dir(campaign_root, item_id)
  if is_symlink_path(dir) {
    return
  }
  let entries = @async_fs.readdir(dir) catch { _ => return }
  for name in entries {
    let p = join_path(dir, name)
    if !is_symlink_path(p) {
      @async_fs.remove(p) catch {
        _ => ()
      }
    }
  }
  @async_fs.rmdir(dir) catch {
    _ => ()
  }
}

///|
/// Finds a specific item by `item_id` inside `campaign_root`, re-reading from
/// confined `items/*.md` on disk, and also collects the map of all redacted
/// item paths in the campaign (to withhold them from cross-item diffs).
async fn load_item_and_redacted_paths(
  campaign_root : String,
  item_id : String,
) -> Result[(@camp.CampaignItem, String, Map[String, Bool]), ExplainDiffError] noraise {
  let items_dir = join_path(campaign_root, "items")
  let names = @async_fs.readdir(items_dir) catch {
    _ => return Err(NotFound("Campaign items directory could not be read."))
  }
  names.sort()
  let redacted_paths : Map[String, Bool] = Map([])
  let mut found : (@camp.CampaignItem, String)? = None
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
    let parsed = parse_campaign_item(rel_path, raw)
    if parsed.redacted {
      redacted_paths[rel_path] = true
    }
    if parsed.id == item_id && found is None {
      found = Some((parsed, raw))
    }
  }
  match found {
    Some((item, raw)) => Ok((item, raw, redacted_paths))
    None => Err(NotFound("Campaign item '\{item_id}' was not found."))
  }
}

///|
fn dir_basename(path : String) -> String {
  let trimmed = path.trim_end(chars="/").to_owned()
  match trimmed.rev_split_once("/") {
    Some((_, name)) => name.to_owned()
    None => trimmed
  }
}

///|
/// Returns candidate git repo directories strictly confined to `campaign_root`
/// and registered workspace roots matching `item.repo`.
async fn candidate_git_repos(
  campaign_root : String,
  workspace_roots : Array[String],
  repo_name : String,
) -> Array[String] noraise {
  let out : Array[String] = []
  let seen : Map[String, Bool] = Map([])
  let push_unique = async fn(dir : String) noraise {
    let real = @async_fs.realpath(dir) catch { _ => return }
    if !seen.contains(real) {
      seen[real] = true
      out.push(real)
    }
  }
  let want = match repo_name.trim().rev_split_once("/") {
    Some((_, tail)) => tail.to_owned()
    None => repo_name.trim().to_owned()
  }
  // First check matching registered workspaces when item.repo is specified.
  if !want.is_empty() {
    for ws in workspace_roots {
      if dir_basename(ws) == want {
        push_unique(ws)
      }
    }
  }
  // Always include the campaign root itself as a candidate.
  push_unique(campaign_root)
  out
}

///|
fn truncate_diff_at_line_boundary(raw : String, cap : Int32) -> (String, Bool) {
  if raw.length() <= cap {
    return (raw, false)
  }
  let sliced = raw[:cap].to_owned()
  match sliced.rev_split_once("\n") {
    Some((prefix, _)) => (prefix.to_owned() + "\n", true)
    None => (sliced, true)
  }
}

///|
async fn resolve_git_commit_sha(
  repo : String,
  ref_str : String,
) -> String? noraise {
  guard validate_git_ref(ref_str) else { return None }
  let (code, out, _) = run_hardened_git(repo, [
    "rev-parse",
    "--verify",
    "--quiet",
    "--end-of-options",
    ref_str + "^{commit}",
  ])
  let sha = out.trim().to_owned()
  if code == 0 && sha.length() >= 7 && sha.length() <= 64 {
    Some(sha)
  } else {
    None
  }
}

///|
/// Resolves primary diff text, source kind/label, and truncation flag without
/// ever performing outbound network calls.
async fn resolve_primary_diff(
  campaign_root : String,
  workspace_roots : Array[String],
  item : @camp.CampaignItem,
  raw : String,
) -> (String, String, String, Bool) noraise {
  let sources = parse_explain_frontmatter_sources(raw)
  let repos = candidate_git_repos(campaign_root, workspace_roots, item.repo)
  // 1. Explicit `hunt.base_ref` + `hunt.head_ref`
  if !sources.base_ref.is_empty() && !sources.head_ref.is_empty() {
    for repo in repos {
      if resolve_git_commit_sha(repo, sources.base_ref) is Some(base_sha) &&
        resolve_git_commit_sha(repo, sources.head_ref) is Some(head_sha) {
        let args : Array[String] = [
          "diff", "--no-ext-diff", "--no-textconv", "--no-color", "--find-renames",
          "--unified=3", "--end-of-options", base_sha, head_sha, "--",
        ]
        for f in sources.files {
          args.push(f)
        }
        let (code, out, _) = run_hardened_git(repo, args)
        if code == 0 && !out.trim().is_empty() {
          let (bounded, trunc) = truncate_diff_at_line_boundary(
            out, max_explain_diff_bytes,
          )
          let label = "\{base_sha[:8].to_owned()}..\{head_sha[:8].to_owned()}"
          return ("git_range", label, bounded, trunc)
        }
      }
    }
  }
  // 2. Explicit `hunt.commit`
  if !sources.commit.is_empty() {
    for repo in repos {
      if resolve_git_commit_sha(repo, sources.commit) is Some(sha) {
        let args : Array[String] = [
          "show", "--no-ext-diff", "--no-textconv", "--no-color", "--format=", "--unified=3",
          "--end-of-options", sha, "--",
        ]
        for f in sources.files {
          args.push(f)
        }
        let (code, out, _) = run_hardened_git(repo, args)
        if code == 0 && !out.trim().is_empty() {
          let (bounded, trunc) = truncate_diff_at_line_boundary(
            out, max_explain_diff_bytes,
          )
          let short = if sha.length() > 8 { sha[:8].to_owned() } else { sha }
          return ("git_commit", short, bounded, trunc)
        }
      }
    }
  }
  // 3. Explicit `hunt.diff_ref` (single ref or `A..B` / `A...B` range)
  if !sources.diff_ref.is_empty() {
    let sep_pair : (String, String)? = match
      sources.diff_ref.split_once("...") {
      Some((a, b)) => Some((a.to_owned(), b.to_owned()))
      None =>
        match sources.diff_ref.split_once("..") {
          Some((a, b)) => Some((a.to_owned(), b.to_owned()))
          None => None
        }
    }
    match sep_pair {
      Some((lhs, rhs)) =>
        for repo in repos {
          if resolve_git_commit_sha(repo, lhs) is Some(base_sha) &&
            resolve_git_commit_sha(repo, rhs) is Some(head_sha) {
            let args : Array[String] = [
              "diff", "--no-ext-diff", "--no-textconv", "--no-color", "--find-renames",
              "--unified=3", "--end-of-options", base_sha, head_sha, "--",
            ]
            for f in sources.files {
              args.push(f)
            }
            let (code, out, _) = run_hardened_git(repo, args)
            if code == 0 && !out.trim().is_empty() {
              let (bounded, trunc) = truncate_diff_at_line_boundary(
                out, max_explain_diff_bytes,
              )
              let label = "\{base_sha[:8].to_owned()}..\{head_sha[:8].to_owned()}"
              return ("git_diff_ref", label, bounded, trunc)
            }
          }
        }
      None =>
        for repo in repos {
          if resolve_git_commit_sha(repo, sources.diff_ref) is Some(sha) {
            let args : Array[String] = [
              "show", "--no-ext-diff", "--no-textconv", "--no-color", "--format=",
              "--unified=3", "--end-of-options", sha, "--",
            ]
            for f in sources.files {
              args.push(f)
            }
            let (code, out, _) = run_hardened_git(repo, args)
            if code == 0 && !out.trim().is_empty() {
              let (bounded, trunc) = truncate_diff_at_line_boundary(
                out, max_explain_diff_bytes,
              )
              let short = if sha.length() > 8 {
                sha[:8].to_owned()
              } else {
                sha
              }
              return ("git_diff_ref", short, bounded, trunc)
            }
          }
        }
    }
  }
  // 4. Embedded fenced ```diff / ```patch blocks in Markdown body
  let fenced = extract_fenced_diffs(item.raw_body)
  if !fenced.trim().is_empty() {
    let (bounded, trunc) = truncate_diff_at_line_boundary(
      fenced, max_explain_diff_bytes,
    )
    return ("fenced_diff", "body diff", bounded, trunc)
  }
  // 5. Fallback to structured item evidence
  ("evidence", "item evidence", "", false)
}

///|
fn compute_diff_sha(
  source_kind : String,
  source_label : String,
  item_fingerprint : String,
  primary_diff : String,
  staged_triage_diff : String,
) -> String {
  sha256_hex(
    explain_diff_template_version +
    "\n" +
    source_kind +
    "\n" +
    source_label +
    "\n" +
    item_fingerprint +
    "\n" +
    primary_diff +
    "\n" +
    staged_triage_diff,
  )
}

///|
fn compute_cache_key(
  campaign_id : String,
  item_id : String,
  diff_sha : String,
  mode : String,
) -> String {
  sha256_hex(
    explain_cache_schema +
    "\n" +
    campaign_id +
    "\n" +
    item_id +
    "\n" +
    diff_sha +
    "\n" +
    mode +
    "\n" +
    explain_diff_template_version,
  )
}

///|
async fn read_cached_report(
  campaign_root : String,
  item_id : String,
  cache_key : String,
) -> @camp.ExplainDiffReport? noraise {
  let dir = explain_item_cache_dir(campaign_root, item_id)
  if is_symlink_path(dir) {
    return None
  }
  let path = join_path(dir, cache_key + ".json")
  if is_symlink_path(path) {
    return None
  }
  let raw = @async_fs.read_file(path).text() catch { _ => return None }
  let parsed : @camp.ExplainDiffReport? = Some(
    @json.from_json(@json.parse(raw)),
  ) catch {
    _ => None
  }
  match parsed {
    Some(rep) if rep.status == "ready" &&
      rep.template_version == explain_diff_template_version &&
      rep.cache_key == cache_key => Some({ ..rep, cache_hit: true, })
    _ => None
  }
}

///|
async fn write_cached_report(
  campaign_root : String,
  item_id : String,
  report : @camp.ExplainDiffReport,
) -> Unit noraise {
  let dir = explain_item_cache_dir(campaign_root, item_id)
  if is_symlink_path(dir) {
    return
  }
  @async_fs.mkdir(dir, recursive=true, allow_exist=true, permission=0o700) catch {
    _ => return
  }
  if is_symlink_path(dir) {
    return
  }
  let final_path = join_path(dir, report.cache_key + ".json")
  let tmp_path = final_path + ".mc-tmp"
  if is_symlink_path(final_path) || is_symlink_path(tmp_path) {
    return
  }
  let to_store : @camp.ExplainDiffReport = { ..report, cache_hit: false, }
  let ok = try {
    let f = @async_fs.open(
      tmp_path,
      mode=WriteOnly,
      create_mode=CreateOrTruncate,
      permission=0o600,
    )
    defer f.close()
    f.write(@utf8.encode(to_store.to_json().stringify()))
    @async_fs.rename(tmp_path, final_path, replace=true)
    true
  } catch {
    _ => false
  }
  if !ok {
    @async_fs.remove(tmp_path) catch {
      _ => ()
    }
  }
}

///|
async fn read_bounded_pipe(
  pipe : @process.ReadFromProcess,
  limit : Int32,
) -> (String, Bool) noraise {
  let buf = Buffer()
  let mut total = 0
  let mut exceeded = false
  let chunk = FixedArray::make(4096, b'\x00')
  while true {
    let n = pipe.read(chunk) catch { _ => break }
    if n <= 0 {
      break
    }
    if total + n > limit {
      exceeded = true
      let rem = limit - total
      if rem > 0 {
        for i = 0; i < rem; i = i + 1 {
          buf.write_byte(chunk[i])
        }
        total = limit
      }
      // Drain remaining bytes without storing so child doesn't block.
      continue
    }
    for i = 0; i < n; i = i + 1 {
      buf.write_byte(chunk[i])
    }
    total = total + n
  }
  let text = @utf8.decode_lossy(buf.to_bytes()[:])
  (text, exceeded)
}

///|
fn split_cmd_argv(raw : String) -> Array[String] {
  let out : Array[String] = []
  for tok in raw.trim().split(" ") {
    let s = tok.trim().to_owned()
    if !s.is_empty() {
      out.push(s)
    }
  }
  out
}

///|
/// Invokes an external `/explain-diff-html` skill command configured in
/// `MC_EXPLAIN_DIFF_CMD` (direct argv exec, zero `sh -c`), passing structured
/// JSON on stdin and sanitizing stdout HTML through `sanitize_agent_html`.
async fn invoke_explain_agent(
  campaign_root : String,
  item : @camp.CampaignItem,
  campaign_id : String,
  source_kind : String,
  source_label : String,
  diff_sha : String,
  diff_text : String,
) -> Result[String, String] noraise {
  let raw_cmd = match @env.get_env_var("MC_EXPLAIN_DIFF_CMD") {
    Some(v) if !v.trim().is_empty() => v.trim().to_owned()
    _ => return Err("agent_not_configured")
  }
  let argv = split_cmd_argv(raw_cmd)
  guard !argv.is_empty() else { return Err("agent_not_configured") }
  let program = argv[0]
  let args : Array[String] = []
  for i = 1; i < argv.length(); i = i + 1 {
    args.push(argv[i])
  }
  let timeout_ms : Int32 = match
    @env.get_env_var("MC_EXPLAIN_DIFF_TIMEOUT_MS") {
    Some(v) => {
      let parsed = parse_int_or(v, 60_000)
      if parsed < 2_000 {
        2_000
      } else if parsed > 180_000 {
        180_000
      } else {
        parsed
      }
    }
    None => 60_000
  }
  let payload = Json::object({
    "schema": Json::string("mc-explain-diff-input.v1"),
    "campaign_id": Json::string(campaign_id),
    "item_id": Json::string(item.id),
    "title": Json::string(item.title),
    "kind": Json::string(item.kind),
    "severity": Json::string(item.severity),
    "tier": Json::string(item.tier),
    "repo": Json::string(item.repo),
    "source_kind": Json::string(source_kind),
    "source_label": Json::string(source_label),
    "diff_sha": Json::string(diff_sha),
    "diff_text": Json::string(diff_text),
    "symptom": Json::string(item.symptom),
    "impact": Json::string(item.impact),
    "proposed_fix": Json::string(item.proposed_fix),
    "findings": Json::array(
      item.findings.iter().map(f => f.to_json()).collect(),
    ),
  }).stringify()
  let run_res : Result[String, String]? = @async.with_timeout_opt(timeout_ms, () => {
    let (input, writer) = @process.write_to_process() catch {
      _ => return Err("agent_spawn_failed")
    }
    let (out_r, out_w) = @process.read_from_process() catch {
      _ => return Err("agent_spawn_failed")
    }
    let (err_r, err_w) = @process.read_from_process() catch {
      _ => return Err("agent_spawn_failed")
    }
    @async.with_task_group(group => {
      let child = group.spawn(() => {
        @process.run(
          program,
          args,
          cwd=campaign_root,
          stdin=input,
          stdout=out_w,
          stderr=err_w,
          inherit_env=true,
          no_console_window=true,
        ) catch {
          _ => -1
        }
      })
      let stdout_task = group.spawn(() => {
        read_bounded_pipe(out_r, max_agent_stdout_bytes)
      })
      let stderr_task = group.spawn(() => {
        read_bounded_pipe(err_r, max_agent_stderr_bytes)
      })
      {
        defer writer.close()
        writer.write(@utf8.encode(payload)) catch {
          _ => ()
        }
      }
      let code = child.wait()
      let (stdout_text, stdout_exceeded) = stdout_task.wait()
      let _ = stderr_task.wait()
      if stdout_exceeded {
        return Err("agent_output_too_large")
      }
      if code != 0 {
        return Err("agent_exit_nonzero")
      }
      let trimmed = stdout_text.trim().to_owned()
      if trimmed.is_empty() {
        return Err("agent_output_empty")
      }
      // Accept either JSON `{ "html": "..." }` or raw HTML on stdout.
      let raw_html = if trimmed.has_prefix("{") {
        let extracted : String? = match
          (@json.parse(trimmed) catch { _ => Json::null() }) {
          Object(obj) =>
            match obj.get("html") {
              Some(String(h)) => Some(h)
              _ => None
            }
          _ => None
        }
        match extracted {
          Some(h) => h
          None => return Err("agent_output_rejected")
        }
      } else {
        trimmed
      }
      match sanitize_agent_html(raw_html) {
        Ok(safe_body) =>
          Ok(
            wrap_canonical_html_shell(
              "Diff Explainer — \{item.id}",
              safe_body,
            ),
          )
        Err(_) => Err("agent_output_rejected")
      }
    }) catch {
      _ => Err("agent_spawn_failed")
    }
  }) catch {
    _ => None
  }
  match run_res {
    Some(r) => r
    None => Err("agent_timeout")
  }
}

///|
/// Read-only cache lookup for `GET /api/campaigns/:id/items/:itemId/explain-diff`.
/// Enforces fail-closed 403 + cache purge for redacted items before any git or
/// cache read. Returns `status: "ready"` on hit or `status: "absent"` on miss.
pub async fn lookup_item_explain_diff(
  campaign_root : String,
  workspace_roots : Array[String],
  campaign_id : String,
  item_id : String,
) -> Result[@camp.ExplainDiffReport, ExplainDiffError] noraise {
  if !@camp.is_safe_route_id(campaign_id) || !@camp.is_safe_route_id(item_id) {
    return Err(NotFound("Invalid campaign or item identifier."))
  }
  let (item, raw, _) = match
    load_item_and_redacted_paths(campaign_root, item_id) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if item.redacted {
    purge_item_explain_cache(campaign_root, item_id)
    return Err(Forbidden("Explain Diff is disabled for redacted items."))
  }
  let (source_kind, source_label, primary_diff, truncated) = resolve_primary_diff(
    campaign_root, workspace_roots, item, raw,
  )
  let diff_sha = compute_diff_sha(
    source_kind,
    source_label,
    item.fingerprint,
    primary_diff,
    "",
  )
  let agent_avail = is_explain_agent_configured()
  let skill_prompt = build_safe_skill_prompt(
    campaign_id, item, source_kind, source_label,
  )
  // Prefer cached agent report if present for current diff_sha, else deterministic.
  let agent_key = compute_cache_key(campaign_id, item_id, diff_sha, "agent")
  if read_cached_report(campaign_root, item_id, agent_key) is Some(rep) {
    return Ok({ ..rep, agent_available: agent_avail, })
  }
  let det_key = compute_cache_key(
    campaign_id, item_id, diff_sha, "deterministic",
  )
  if read_cached_report(campaign_root, item_id, det_key) is Some(rep) {
    return Ok({ ..rep, agent_available: agent_avail, })
  }
  Ok({
    campaign_id,
    item_id,
    status: "absent",
    mode: "",
    requested_mode: "",
    source_kind,
    source_label,
    diff_sha,
    item_fingerprint: item.fingerprint,
    cache_key: det_key,
    cache_hit: false,
    agent_available: agent_avail,
    fallback_reason: "",
    template_version: explain_diff_template_version,
    stats: { ..@camp.ExplainDiffStats::empty(), truncated, },
    html: "",
    skill_prompt,
  })
}

///|
/// Generates (or returns cached) visual HTML diff explainer for
/// `POST /api/campaigns/:id/items/:itemId/explain-diff`.
pub async fn generate_item_explain_diff(
  campaign_root : String,
  workspace_roots : Array[String],
  campaign_id : String,
  item_id : String,
  req : @camp.ExplainDiffRequest,
) -> Result[@camp.ExplainDiffReport, ExplainDiffError] noraise {
  if !@camp.is_safe_route_id(campaign_id) || !@camp.is_safe_route_id(item_id) {
    return Err(NotFound("Invalid campaign or item identifier."))
  }
  let requested_mode = req.mode.trim().to_lower().to_owned()
  if requested_mode != "auto" &&
    requested_mode != "deterministic" &&
    requested_mode != "agent" {
    return Err(
      BadRequest(
        "Unsupported mode '\{requested_mode}'. Use 'auto', 'deterministic', or 'agent'.",
      ),
    )
  }
  let (item, raw, redacted_paths) = match
    load_item_and_redacted_paths(campaign_root, item_id) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  // Fail-closed redaction gate BEFORE any git, cache, or agent work.
  if item.redacted {
    purge_item_explain_cache(campaign_root, item_id)
    return Err(Forbidden("Explain Diff is disabled for redacted items."))
  }
  if !req.expected_fingerprint.trim().is_empty() &&
    req.expected_fingerprint.trim() != item.fingerprint {
    return Err(
      StaleItem(
        "Item '\{item_id}' changed on disk since last load (SHA-256 mismatch).",
      ),
    )
  }
  let (primary_kind, primary_label, primary_diff, truncated) = resolve_primary_diff(
    campaign_root, workspace_roots, item, raw,
  )
  let staged_triage_diff = match req.staged_triage {
    Some(t) =>
      match patch_triage_frontmatter(raw, t) {
        Ok(patched) if patched != raw =>
          unified_diff_preview(item.rel_path, raw, patched)
        _ => ""
      }
    None => ""
  }
  let (source_kind, source_label) = if primary_kind == "evidence" &&
    !staged_triage_diff.is_empty() {
    ("staged_triage", "staged YAML diff")
  } else {
    (primary_kind, primary_label)
  }
  let diff_sha = compute_diff_sha(
    source_kind,
    source_label,
    item.fingerprint,
    primary_diff,
    staged_triage_diff,
  )
  let agent_avail = is_explain_agent_configured()
  let target_mode = if requested_mode == "auto" {
    if agent_avail {
      "agent"
    } else {
      "deterministic"
    }
  } else {
    requested_mode
  }
  let target_key = compute_cache_key(
    campaign_id, item_id, diff_sha, target_mode,
  )
  if !req.force {
    if read_cached_report(campaign_root, item_id, target_key) is Some(cached) {
      return Ok({
        ..cached,
        requested_mode,
        agent_available: agent_avail,
        cache_hit: true,
      })
    }
  }
  let skill_prompt = build_safe_skill_prompt(
    campaign_id, item, source_kind, source_label,
  )
  // Always compute deterministic stats (and fallback HTML if needed).
  let (det_html, stats) = render_deterministic_explain_html(
    campaign_id, item, source_kind, source_label, diff_sha, primary_diff, staged_triage_diff,
    redacted_paths, truncated,
  )
  if target_mode == "agent" {
    let combined_diff = if primary_diff.is_empty() {
      staged_triage_diff
    } else if staged_triage_diff.is_empty() {
      primary_diff
    } else {
      primary_diff + "\n" + staged_triage_diff
    }
    match
      invoke_explain_agent(
        campaign_root, item, campaign_id, source_kind, source_label, diff_sha, combined_diff,
      ) {
      Ok(agent_html) => {
        let rep : @camp.ExplainDiffReport = {
          campaign_id,
          item_id,
          status: "ready",
          mode: "agent",
          requested_mode,
          source_kind,
          source_label,
          diff_sha,
          item_fingerprint: item.fingerprint,
          cache_key: target_key,
          cache_hit: false,
          agent_available: agent_avail,
          fallback_reason: "",
          template_version: explain_diff_template_version,
          stats,
          html: agent_html,
          skill_prompt,
        }
        write_cached_report(campaign_root, item_id, rep)
        return Ok(rep)
      }
      Err(reason) => {
        if !req.allow_fallback {
          return Err(AgentFailed(reason))
        }
        // Store under deterministic cache key ONLY (never poison the "agent" cache slot).
        let det_key = compute_cache_key(
          campaign_id, item_id, diff_sha, "deterministic",
        )
        let rep : @camp.ExplainDiffReport = {
          campaign_id,
          item_id,
          status: "ready",
          mode: "deterministic",
          requested_mode,
          source_kind,
          source_label,
          diff_sha,
          item_fingerprint: item.fingerprint,
          cache_key: det_key,
          cache_hit: false,
          agent_available: agent_avail,
          fallback_reason: reason,
          template_version: explain_diff_template_version,
          stats,
          html: det_html,
          skill_prompt,
        }
        write_cached_report(campaign_root, item_id, rep)
        return Ok(rep)
      }
    }
  }
  let det_rep : @camp.ExplainDiffReport = {
    campaign_id,
    item_id,
    status: "ready",
    mode: "deterministic",
    requested_mode,
    source_kind,
    source_label,
    diff_sha,
    item_fingerprint: item.fingerprint,
    cache_key: target_key,
    cache_hit: false,
    agent_available: agent_avail,
    fallback_reason: "",
    template_version: explain_diff_template_version,
    stats,
    html: det_html,
    skill_prompt,
  }
  write_cached_report(campaign_root, item_id, det_rep)
  Ok(det_rep)
}
