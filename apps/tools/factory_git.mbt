///|
/// Git worktree management, isolated hooks/environment execution, shared
/// worktree locking, crash-safe isolated-index merges, and the 4-phase
/// domain-validated `factory sync` protocol for dedicated orphan
/// `factory-ledger` branches.

///|
/// Host OS policy derived from the current runtime platform.
pub fn current_env_host() -> EnvHost {
  if @async.platform is Windows {
    Windows
  } else {
    Posix
  }
}

///|
/// Monotonic counter combined with OS-unique `tmpdir` entropy for cross-process
/// unique invocation refs and staging paths (HAR-9).
let sync_token_counter : Ref[Int32] = { val: 0, }

///|
async fn next_sync_token(salt : String) -> String {
  sync_token_counter.val = sync_token_counter.val + 1
  let now = @async.now()
  let entropy_dir = @async_fs.tmpdir(prefix="mc-sync-tok")
  defer (@async_fs.rmdir(entropy_dir) catch { _ => () })
  let h = @extension.digest(
    "\{salt}-\{now}-\{sync_token_counter.val}-\{entropy_dir}",
  ).text()
  h[:20].to_owned()
}

///|
/// Resolve the `git` executable strictly from absolute `PATH` directories in
/// `env` so Windows `CreateProcessW` never falls back to searching the current
/// working directory for a planted `git.exe`.
async fn resolve_git_bin(env : Map[String, String]) -> @host.ProgramPath {
  let program = @host.ProgramName("git") catch { err => fail(err.message()) }
  match @host.resolve_executable(program, env~) {
    Some(found) => found
    None => fail("git was not found on PATH")
  }
}

///|
/// Build a clean child environment for ledger Git commands by querying Git for
/// its own `--local-env-vars` list and stripping them (case-insensitively on
/// Windows). Preserves `PATH` and all non-repository-local variables.
pub async fn clean_git_environment() -> Map[String, String] {
  let inherited = @env.get_env_vars()
  let git_bin = resolve_git_bin(inherited)
  let (code, stdout, _) = @process.collect_output(
    git_bin.text(),
    ["rev-parse", "--local-env-vars"],
    inherit_env=false,
    extra_env=inherited,
  )
  let names = match parse_git_local_env_vars(code, stdout.text()) {
    Ok(list) => list
    Err(msg) => fail(msg)
  }
  filter_git_local_env(inherited, names, current_env_host())
}

///|
/// Resolved paths for a dedicated orphan `factory-ledger` worktree anchored
/// beneath the repository's absolute `git-common-dir`.
pub struct LedgerWorktree {
  priv common_dir : String
  priv worktree_dir : String
  priv hooks_dir : String
  priv lock_file : String
  priv pending_file : String
  priv branch_suffix : String
  priv branch_name : @factory.BranchName
}

///|
/// Return the ledger worktree directory path (the `<store-root>` in `branch` mode).
pub fn LedgerWorktree::worktree_dir(self : LedgerWorktree) -> String {
  self.worktree_dir
}

///|
/// Return the shared exclusive lock file path under `git-common-dir`.
pub fn LedgerWorktree::lock_file(self : LedgerWorktree) -> String {
  self.lock_file
}

///|
/// Return the empty hooks directory passed via `-c core.hooksPath=...`.
pub fn LedgerWorktree::hooks_dir(self : LedgerWorktree) -> String {
  self.hooks_dir
}

///|
fn sanitize_branch_dir_suffix(branch : @factory.BranchName) -> String {
  let raw = branch.as_string()
  if raw == "factory-ledger" {
    return "factory-ledger"
  }
  let hash = @extension.digest(raw).text()
  "factory-ledger-" + hash[:12].to_owned()
}

///|
/// Reject symlinks or non-regular files on ledger metadata files (`lock_file`,
/// `pending_file`) before opening them (HAR-7).
async fn verify_metadata_regular_or_missing(
  path : String,
  label : String,
) -> Unit {
  let kind : @async_fs.FileKind? = Some(
    @async_fs.kind(path, follow_symlink=false),
  ) catch {
    @os_error.OSError(_) as os_err if os_err.is_ENOENT() => None
    err => fail("containment error: cannot inspect \{label} '\{path}': \{err}")
  }
  match kind {
    None | Some(Regular) => ()
    Some(SymLink) =>
      fail("containment error: refusing symlink \{label}: \{path}")
    Some(_) =>
      fail("containment error: \{label} is not a regular file: \{path}")
  }
}

///|
/// Verify that `hooks_dir` is a non-symlink directory and is completely EMPTY
/// so no rogue hook can ever execute under `-c core.hooksPath=...` (HAR-7).
async fn verify_empty_hooks_dir(hooks_dir : String) -> Unit {
  let kind : @async_fs.FileKind? = Some(
    @async_fs.kind(hooks_dir, follow_symlink=false),
  ) catch {
    @os_error.OSError(_) as os_err if os_err.is_ENOENT() => None
    err =>
      fail(
        "containment error: cannot inspect ledger hooks dir '\{hooks_dir}': \{err}",
      )
  }
  match kind {
    None => @async_fs.mkdir(hooks_dir, recursive=true, allow_exist=true)
    Some(SymLink) =>
      fail("containment error: refusing symlink ledger hooks dir: \{hooks_dir}")
    Some(Directory) => ()
    Some(_) =>
      fail(
        "containment error: ledger hooks path is not a directory: \{hooks_dir}",
      )
  }
  let entries = @async_fs.readdir(
    hooks_dir,
    include_hidden=true,
    include_special=false,
  )
  if !entries.is_empty() {
    fail(
      "containment error: ledger hooks dir '\{hooks_dir}' must be empty (found \{entries.length()} entries)",
    )
  }
}

///|
/// Acquire an exclusive OS advisory lock on `lock_path` (bounded by 30s) after
/// verifying `lock_path` is not a symlink, releasing unconditionally in `defer`.
pub async fn[T] with_ledger_lock(lock_path : String, body : async () -> T) -> T {
  verify_metadata_regular_or_missing(lock_path, "ledger lock file")
  let file = @async_fs.open(lock_path, mode=ReadWrite, create_mode=OpenOrCreate)
  defer file.close()
  let acquired = @async.with_timeout_opt(30_000, () => file.lock(Exclusive))
  guard acquired is Some(_) else {
    fail("timed out waiting for factory-ledger lock: \{lock_path}")
  }
  defer file.unlock()
  body()
}

///|
/// Run a Git command with clean environment.
async fn run_git(
  args : Array[String],
  clean_env : Map[String, String],
) -> (Int32, String, String) {
  let git_bin = resolve_git_bin(clean_env)
  let (code, stdout, stderr) = @process.collect_output(
    git_bin.text(),
    args,
    inherit_env=false,
    extra_env=clean_env,
  )
  (code, stdout.text(), stderr.text())
}

///|
/// Run a Git command targeting `repo_root` with an isolated empty
/// `-c core.hooksPath=<hooks_dir>` so repository hooks (including
/// `reference-transaction`, `pre-commit`, `post-checkout`) never execute.
async fn run_repo_git_isolated(
  repo_root : String,
  hooks_dir : String,
  sub_args : Array[String],
  clean_env : Map[String, String],
) -> (Int32, String, String) {
  let args : Array[String] = ledger_git_prefix_args(repo_root, hooks_dir)
    .iter()
    .collect()
  for a in sub_args {
    args.push(a)
  }
  run_git(args, clean_env)
}

///|
/// Run a Git command inside a dedicated ledger worktree with isolated
/// `-C <worktree> -c core.hooksPath=<empty_hooks_dir>`.
async fn run_ledger_git(
  wt : LedgerWorktree,
  sub_args : Array[String],
  clean_env : Map[String, String],
) -> (Int32, String, String) {
  run_repo_git_isolated(wt.worktree_dir, wt.hooks_dir, sub_args, clean_env)
}

///|
/// Run a Git command in `wt` and raise on non-zero exit.
async fn must_ledger_git(
  wt : LedgerWorktree,
  sub_args : Array[String],
  clean_env : Map[String, String],
) -> String {
  let (code, stdout, stderr) = run_ledger_git(wt, sub_args, clean_env)
  if code != 0 {
    let cmd = sub_args.join(" ")
    fail("git \{cmd} failed (\{code}): \{stderr.trim()}")
  }
  stdout
}

///|
/// Resolve the absolute `git-common-dir` for `repo_root` and validate metadata
/// paths (`hooks_dir` non-symlink & empty, `lock_file` & `pending_file` non-symlink).
pub async fn resolve_ledger_worktree_paths(
  repo_root : String,
  branch_name : @factory.BranchName,
  clean_env : Map[String, String],
) -> LedgerWorktree {
  let (code, out, err) = run_git(
    ["-C", repo_root, "rev-parse", "--path-format=absolute", "--git-common-dir"],
    clean_env,
  )
  if code != 0 {
    fail("failed to resolve git-common-dir for '\{repo_root}': \{err.trim()}")
  }
  let common_dir = out.trim().to_owned()
  let branch_suffix = sanitize_branch_dir_suffix(branch_name)
  let worktree_dir = "\{common_dir}/\{branch_suffix}"
  let hooks_dir = "\{common_dir}/\{branch_suffix}-hooks"
  let lock_file = "\{common_dir}/\{branch_suffix}.lock"
  let pending_file = "\{common_dir}/\{branch_suffix}.sync-pending"
  verify_empty_hooks_dir(hooks_dir)
  verify_metadata_regular_or_missing(lock_file, "ledger lock file")
  verify_metadata_regular_or_missing(pending_file, "sync pending sentinel")
  {
    common_dir,
    worktree_dir,
    hooks_dir,
    lock_file,
    pending_file,
    branch_suffix,
    branch_name,
  }
}

///|
/// Ensure `<dir>/.gitignore` and `<dir>/.factory-ledger` exist.
async fn ensure_ledger_metadata_files(dir : String) -> Unit {
  let gitignore = "\{dir}/.gitignore"
  if !@async_fs.exists(gitignore) {
    @async_fs.write_file(gitignore, "*.lock\n.lock\nstore.lock\n")
  }
  let marker = "\{dir}/.factory-ledger"
  if !@async_fs.exists(marker) {
    @async_fs.write_file(marker, "factory-ledger-v1\n")
  }
}

///|
/// Verify that an existing worktree directory belongs to `wt.common_dir` and
/// has its symbolic `HEAD` attached to `refs/heads/<branch>` (HAR-4).
async fn verify_existing_worktree_identity(
  wt : LedgerWorktree,
  clean_env : Map[String, String],
) -> Unit {
  let wt_kind = @async_fs.kind(wt.worktree_dir, follow_symlink=false)
  if !(wt_kind is Directory) {
    fail(
      "containment error: ledger worktree path is not a regular directory: \{wt.worktree_dir}",
    )
  }
  let (cd_code, cd_out, cd_err) = run_ledger_git(
    wt,
    ["rev-parse", "--path-format=absolute", "--git-common-dir"],
    clean_env,
  )
  if cd_code != 0 {
    fail(
      "failed to verify ledger worktree common dir at '\{wt.worktree_dir}': \{cd_err.trim()}",
    )
  }
  let host = current_env_host()
  let actual_common = normalize_canonical_path(cd_out.trim().to_owned(), host)
  let expected_common = normalize_canonical_path(wt.common_dir, host)
  if actual_common != expected_common {
    fail(
      "ledger checkout mismatch: '\{wt.worktree_dir}' belongs to '\{actual_common}', expected '\{expected_common}'",
    )
  }
  let expected_ref = "refs/heads/\{wt.branch_name.as_string()}"
  let (head_code, head_out, head_err) = run_ledger_git(
    wt,
    ["symbolic-ref", "-q", "HEAD"],
    clean_env,
  )
  if head_code != 0 || head_out.trim().to_owned() != expected_ref {
    fail(
      "ledger checkout mismatch: '\{wt.worktree_dir}' HEAD is '\{head_out.trim()}' (err: \{head_err.trim()}), expected '\{expected_ref}'",
    )
  }
}

///|
/// Sweep leftover `sync-stage.<branch_suffix>.*` / `sync-index.<branch_suffix>.*`
/// artifacts in `wt.common_dir` left behind by hard-terminated (`SIGKILL`)
/// invocations for this ledger branch only (HAR-9).
/// Dot-delimited prefixes prevent `factory-ledger` from colliding with
/// `factory-ledger-<hash>` when two branches run concurrently under separate
/// lock files. Safe only while holding the exclusive `wt.lock_file`.
async fn sweep_stale_sync_artifacts_locked(wt : LedgerWorktree) -> Unit {
  let entries = @async_fs.readdir(
    wt.common_dir,
    include_hidden=false,
    include_special=false,
  ) catch {
    _ => return
  }
  let stage_prefix = "sync-stage.\{wt.branch_suffix}."
  let index_prefix = "sync-index.\{wt.branch_suffix}."
  for name in entries {
    if name.has_prefix(stage_prefix) {
      @async_fs.rmdir("\{wt.common_dir}/\{name}", recursive=true) catch {
        _ => ()
      }
    } else if name.has_prefix(index_prefix) {
      @async_fs.remove("\{wt.common_dir}/\{name}") catch {
        _ => ()
      }
    }
  }
}

///|
/// Complete any interrupted post-`update-ref` / pre-`reset` checkout recorded
/// in `wt.pending_file` AND sweep leftover staging artifacts before any read,
/// write, or Phase A commit runs (HAR-2 & HAR-9).
/// Retains `wt.pending_file` if `git clean -fd` fails so the next run retries!
/// Must be called while holding `wt.lock_file`.
pub async fn recover_pending_checkout_locked(
  wt : LedgerWorktree,
  clean_env : Map[String, String],
) -> Unit {
  sweep_stale_sync_artifacts_locked(wt)
  verify_metadata_regular_or_missing(wt.pending_file, "sync pending sentinel")
  if !@async_fs.exists(wt.pending_file) {
    return
  }
  let pending_sha = @async_fs.read_file(wt.pending_file)
    .text()
    .trim()
    .to_owned()
  if !pending_sha.is_empty() && @async_fs.exists("\{wt.worktree_dir}/.git") {
    verify_existing_worktree_identity(wt, clean_env)
    let branch = wt.branch_name.as_string()
    let (ref_code, cur_ref_out, _) = run_ledger_git(
      wt,
      ["rev-parse", "--verify", "refs/heads/\{branch}"],
      clean_env,
    )
    if ref_code == 0 && cur_ref_out.trim().to_owned() == pending_sha {
      ignore(must_ledger_git(wt, ["reset", "--hard", pending_sha], clean_env))
      // HAR-9: require `git clean -fd` to succeed BEFORE removing sentinel!
      ignore(must_ledger_git(wt, ["clean", "-fd"], clean_env))
    }
  }
  @async_fs.remove(wt.pending_file)
}

///|
priv struct GitTreeEntry {
  mode : String
  path : String
}

///|
/// List every tracked file entry (with Git mode) in commit/ref `rev` using
/// NUL-delimited `ls-tree -r -z`. Rejects malformed records (HAR-5).
async fn list_tree_entries_in_rev(
  repo_root : String,
  hooks_dir : String,
  rev : String,
  clean_env : Map[String, String],
) -> ReadOnlyArray[GitTreeEntry] {
  let (code, out, err) = run_repo_git_isolated(
    repo_root,
    hooks_dir,
    ["-c", "core.quotepath=false", "ls-tree", "-r", "-z", rev],
    clean_env,
  )
  if code != 0 {
    fail("failed to inspect Git tree '\{rev}': \{err.trim()}")
  }
  let entries : Array[GitTreeEntry] = []
  for rec in out.split("\u{0}") {
    let s = rec.to_owned()
    if s.is_empty() {
      continue
    }
    guard s.find("\t") is Some(tab_idx) else {
      fail("malformed git ls-tree entry in '\{rev}': \{s}")
    }
    let meta = s[:tab_idx].to_owned()
    let path = s[tab_idx + 1:].to_owned()
    let mode = match meta.find(" ") {
      Some(sp) => meta[:sp].to_owned()
      None => fail("malformed git ls-tree mode in '\{rev}': \{meta}")
    }
    entries.push({ mode, path, })
  }
  ReadOnlyArray::from_array(entries)
}

///|
/// Verify that every entry in `rev` has regular file mode `100644` (rejecting
/// symlinks `120000`, submodules `160000`, executables `100755`) AND passes
/// `is_ledger_branch_tree` (HAR-4 & HAR-5).
async fn verify_ledger_tree_entries(
  repo_root : String,
  hooks_dir : String,
  rev : String,
  branch_label : String,
  clean_env : Map[String, String],
) -> Result[ReadOnlyArray[GitTreeEntry], String] {
  let entries = list_tree_entries_in_rev(repo_root, hooks_dir, rev, clean_env)
  let paths : Array[String] = []
  for entry in entries {
    if entry.mode != "100644" {
      return Err(
        "refusing non-regular Git mode '\{entry.mode}' for '\{entry.path}' in ledger branch '\{branch_label}'",
      )
    }
    paths.push(entry.path)
  }
  if !is_ledger_branch_tree(ReadOnlyArray::from_array(paths)) {
    return Err(
      "refusing to use non-ledger Git branch '\{branch_label}' (must contain dedicated factory-ledger layout)",
    )
  }
  Ok(entries)
}

///|
/// Read raw bytes of a blob guaranteed to exist in `sha` (listed by `ls-tree`);
/// any non-zero `git show` exit is treated as a hard error, never absence (HAR-5).
async fn must_read_blob_from_rev(
  repo_root : String,
  hooks_dir : String,
  sha : String,
  rel_path : String,
  clean_env : Map[String, String],
) -> Bytes {
  let git_bin = resolve_git_bin(clean_env)
  let spec = "\{sha}:\{rel_path}"
  let (code, stdout, stderr) = @process.collect_output(
    git_bin.text(),
    ["-C", repo_root, "-c", "core.hooksPath=\{hooks_dir}", "show", spec],
    inherit_env=false,
    extra_env=clean_env,
  )
  if code != 0 {
    fail("failed to read ledger blob '\{spec}': \{stderr.text().trim()}")
  }
  stdout.binary()
}

///|
/// Extract change IDs present in `entries` together with whether each change
/// has `events.jsonl` and/or `manifest.json`.
fn extract_changes_from_entries(
  entries : ReadOnlyArray[GitTreeEntry],
) -> Array[(@factory.ChangeId, Bool, Bool)] {
  let has_events : Map[@factory.ChangeId, Bool] = Map([])
  let has_manifest : Map[@factory.ChangeId, Bool] = Map([])
  let order : Array[@factory.ChangeId] = []
  for entry in entries {
    if entry.path.has_prefix("changes/") {
      let rest = entry.path[8:].to_owned()
      let parts = rest.split("/").map(s => s.to_owned()).collect()
      if parts.length() == 2 {
        let parsed = Some(@factory.ChangeId(parts[0])) catch { _ => None }
        if parsed is Some(cid) {
          if !order.contains(cid) {
            order.push(cid)
          }
          if parts[1] == "events.jsonl" {
            has_events[cid] = true
          } else if parts[1] == "manifest.json" {
            has_manifest[cid] = true
          }
        }
      }
    }
  }
  let out : Array[(@factory.ChangeId, Bool, Bool)] = []
  for cid in order {
    out.push(
      (
        cid,
        has_events.get(cid).unwrap_or(false),
        has_manifest.get(cid).unwrap_or(false),
      ),
    )
  }
  out
}

///|
/// Validate `manifest.json` bytes via `@jsonl_core.decode_manifest`, requiring
/// `SingleLog` layout and `current_format_version` (HAR-5).
pub fn validate_manifest_bytes(raw : Bytes) -> Result[Unit, String] {
  let text = decode_utf8_lossless(raw[:]) catch {
    err => return Err("invalid UTF-8 in manifest.json: \{err}")
  }
  let manifest = @jsonl_core.decode_manifest(text) catch {
    err => return Err("invalid manifest.json: " + @debug.to_string(err))
  }
  if manifest.layout() != @jsonl.JsonlLayout::SingleLog {
    return Err(
      "incompatible manifest.json layout: expected SingleLog, found \{manifest.layout()}",
    )
  }
  if manifest.format_version() != @jsonl_core.current_format_version {
    return Err(
      "incompatible manifest.json format_version: expected \{@jsonl_core.current_format_version}, found \{manifest.format_version()}",
    )
  }
  Ok(())
}

///|
/// Validate that `commit_sha` has only `100644` dedicated ledger entries,
/// valid `SingleLog` `manifest.json` files, valid `events.jsonl` stream
/// invariants (`stream_id`, contiguous `stream_version`, monotonic
/// `global_position`), and passes domain + `owner_policy` admission (AR-5 & HAR-5).
/// Returns a map from `ChangeId` to its validated `IdentifiedEvent` array.
async fn validate_commit_ledger_streams(
  repo_root : String,
  hooks_dir : String,
  commit_sha : String,
  branch_label : String,
  owner_policy : @factory.OwnerPolicy,
  clean_env : Map[String, String],
  source_label~ : String = "remote",
) -> Result[
  Map[@factory.ChangeId, ReadOnlyArray[@factory.IdentifiedEvent]],
  String,
] {
  let entries = match
    verify_ledger_tree_entries(
      repo_root, hooks_dir, commit_sha, branch_label, clean_env,
    ) {
    Err(msg) => return Err(msg)
    Ok(e) => e
  }
  let streams : Map[@factory.ChangeId, ReadOnlyArray[@factory.IdentifiedEvent]] = Map([],
  )
  for info in extract_changes_from_entries(entries) {
    let (cid, has_ev, has_man) = info
    if has_man {
      let man_bytes = must_read_blob_from_rev(
        repo_root,
        hooks_dir,
        commit_sha,
        "\{change_dir_relative_path(cid)}/manifest.json",
        clean_env,
      )
      match validate_manifest_bytes(man_bytes) {
        Err(msg) =>
          return Err(
            "\{source_label} change '\{cid}' has incompatible store metadata (aborted): \{msg}",
          )
        Ok(_) => ()
      }
    }
    if has_ev {
      let bytes = must_read_blob_from_rev(
        repo_root,
        hooks_dir,
        commit_sha,
        change_log_relative_path(cid),
        clean_env,
      )
      let events = match decode_jsonl_bytes_to_identified(cid, bytes) {
        Ok(evs) => evs
        Err(msg) =>
          return Err(
            "\{source_label} change '\{cid}' decode failed (aborted): \{msg}",
          )
      }
      match @factory.validate_change_stream(events, owner_policy~) {
        Err(conflict) =>
          return Err(
            "\{source_label} change '\{cid}' rejected by policy/invariants (aborted; local preserved): \{format_merge_conflict(conflict)}",
          )
        Ok(_) => streams[cid] = events
      }
    }
  }
  Ok(streams)
}

///|
/// Collect explicit validated relative ledger file paths inside `dir` so
/// `git add -f -- <paths>` stages them regardless of `.git/info/exclude` or
/// global Git ignore rules (HAR-1).
async fn collect_explicit_ledger_files(
  dir : String,
) -> (Array[String], Array[@factory.ChangeId]) {
  let files : Array[String] = [".gitignore", ".factory-ledger"]
  let change_ids : Array[@factory.ChangeId] = []
  let changes_dir = "\{dir}/changes"
  if @async_fs.exists(changes_dir) {
    let ch_kind = @async_fs.kind(changes_dir, follow_symlink=false)
    if ch_kind is SymLink {
      fail(
        "containment error: 'changes' directory is a symbolic link: \{changes_dir}",
      )
    }
    if ch_kind is Directory {
      let entries = @async_fs.readdir(
        changes_dir,
        include_hidden=false,
        include_special=false,
        sort=true,
      )
      for entry in entries {
        let parsed = Some(@factory.ChangeId(entry)) catch { _ => None }
        if parsed is Some(cid) {
          let cdir = verify_contained_change_dir(dir, cid, false)
          let mut added_change = false
          for fname in ["manifest.json", "events.jsonl"] {
            let fpath = "\{cdir}/\{fname}"
            if @async_fs.exists(fpath) {
              files.push("\{change_dir_relative_path(cid)}/\{fname}")
              if fname == "events.jsonl" {
                added_change = true
              }
            }
          }
          if added_change {
            change_ids.push(cid)
          }
        }
      }
    }
  }
  (files, change_ids)
}

///|
/// Build an initial orphan root commit directly containing `.gitignore` and
/// `.factory-ledger` (never an empty tree, HAR-4) inside an isolated temp index.
async fn create_initial_orphan_commit(
  wt : LedgerWorktree,
  clean_env : Map[String, String],
) -> String {
  let token = next_sync_token("orphan-init")
  let stage_dir = "\{wt.common_dir}/sync-stage.\{wt.branch_suffix}.\{token}"
  let temp_index = "\{wt.common_dir}/sync-index.\{wt.branch_suffix}.\{token}"
  @async_fs.mkdir(stage_dir, recursive=true, allow_exist=true)
  defer (@async_fs.rmdir(stage_dir, recursive=true) catch { _ => () })
  defer (@async_fs.remove(temp_index) catch { _ => () })

  ensure_ledger_metadata_files(stage_dir)
  let index_env : Map[String, String] = Map([])
  for k, v in clean_env {
    index_env[k] = v
  }
  index_env["GIT_INDEX_FILE"] = temp_index
  let (add_code, _, add_err) = run_git(
    [
      "--git-dir",
      wt.common_dir,
      "--work-tree",
      stage_dir,
      "-c",
      "core.hooksPath=\{wt.hooks_dir}",
      "add",
      "-f",
      "--",
      ".gitignore",
      ".factory-ledger",
    ],
    index_env,
  )
  if add_code != 0 {
    fail("orphan ledger init staging failed: \{add_err.trim()}")
  }
  let (tree_code, tree_out, tree_err) = run_git(
    [
      "--git-dir",
      wt.common_dir,
      "-c",
      "core.hooksPath=\{wt.hooks_dir}",
      "write-tree",
    ],
    index_env,
  )
  if tree_code != 0 {
    fail("orphan ledger init write-tree failed: \{tree_err.trim()}")
  }
  let tree_sha = tree_out.trim().to_owned()
  let (commit_code, commit_out, commit_err) = run_git(
    [
      "--git-dir",
      wt.common_dir,
      "-c",
      "core.hooksPath=\{wt.hooks_dir}",
      "-c",
      "user.name=Mission Control Factory",
      "-c",
      "user.email=factory@mission-control.local",
      "commit-tree",
      tree_sha,
      "-m",
      "chore(factory): initialize factory ledger",
    ],
    clean_env,
  )
  if commit_code != 0 {
    fail("orphan ledger init commit-tree failed: \{commit_err.trim()}")
  }
  commit_out.trim().to_owned()
}

///|
/// Ensure the dedicated orphan branch worktree is checked out once per clone
/// under `<abs-git-common-dir>`. Must be called while holding `wt.lock_file`.
pub async fn ensure_ledger_worktree_locked(
  repo_root : String,
  wt : LedgerWorktree,
  owner_policy : @factory.OwnerPolicy,
  clean_env : Map[String, String],
  create_if_absent~ : Bool = true,
) -> Unit {
  recover_pending_checkout_locked(wt, clean_env)
  let dot_git = "\{wt.worktree_dir}/.git"
  if @async_fs.exists(dot_git) {
    // HAR-4: verify worktree belongs to this repo's common dir and expected branch!
    verify_existing_worktree_identity(wt, clean_env)
    ensure_ledger_metadata_files(wt.worktree_dir)
    return
  }
  let branch = wt.branch_name.as_string()
  let local_ref = "refs/heads/\{branch}"
  let (has_local, _, _) = run_repo_git_isolated(
    repo_root,
    wt.hooks_dir,
    ["show-ref", "--verify", "--quiet", local_ref],
    clean_env,
  )
  if has_local == 0 {
    match
      verify_ledger_tree_entries(
        repo_root,
        wt.hooks_dir,
        local_ref,
        branch,
        clean_env,
      ) {
      Err(msg) => fail(msg)
      Ok(_) => ()
    }
    let (code, _, err) = run_repo_git_isolated(
      repo_root,
      wt.hooks_dir,
      ["worktree", "add", wt.worktree_dir, branch],
      clean_env,
    )
    if code != 0 {
      fail(
        "failed to check out existing ledger branch '\{branch}': \{err.trim()}",
      )
    }
    verify_existing_worktree_identity(wt, clean_env)
    ensure_ledger_metadata_files(wt.worktree_dir)
    return
  }

  let remote_ref = "refs/remotes/origin/\{branch}"
  let (has_remote, remote_sha_out, _) = run_repo_git_isolated(
    repo_root,
    wt.hooks_dir,
    ["rev-parse", "--verify", "--quiet", remote_ref],
    clean_env,
  )
  if has_remote == 0 {
    let remote_sha = remote_sha_out.trim().to_owned()
    // AR-5, S2CR-2, HAR-5: validate ledger tree, modes, manifests, and every
    // stream under owner_policy BEFORE creating local ref or worktree!
    match
      validate_commit_ledger_streams(
        repo_root,
        wt.hooks_dir,
        remote_sha,
        branch,
        owner_policy,
        clean_env,
      ) {
      Err(msg) => fail(msg)
      Ok(_) => ()
    }
    let (code, _, err) = run_repo_git_isolated(
      repo_root,
      wt.hooks_dir,
      ["worktree", "add", "-b", branch, wt.worktree_dir, remote_sha],
      clean_env,
    )
    if code != 0 {
      fail("failed to adopt remote ledger branch '\{branch}': \{err.trim()}")
    }
    verify_existing_worktree_identity(wt, clean_env)
    ensure_ledger_metadata_files(wt.worktree_dir)
    return
  }

  if !create_if_absent {
    return
  }

  // Create initial orphan root commit directly containing `.gitignore` and
  // `.factory-ledger` (never an empty tree, HAR-4) with isolated hooksPath.
  let root_commit = create_initial_orphan_commit(wt, clean_env)
  let (ref_code, _, ref_err) = run_repo_git_isolated(
    repo_root,
    wt.hooks_dir,
    ["update-ref", local_ref, root_commit],
    clean_env,
  )
  if ref_code != 0 {
    fail("failed to create ref '\{local_ref}': \{ref_err.trim()}")
  }
  let (wt_code, _, wt_err) = run_repo_git_isolated(
    repo_root,
    wt.hooks_dir,
    ["worktree", "add", wt.worktree_dir, branch],
    clean_env,
  )
  if wt_code != 0 {
    fail("failed to add orphan ledger worktree: \{wt_err.trim()}")
  }
  verify_existing_worktree_identity(wt, clean_env)
  ensure_ledger_metadata_files(wt.worktree_dir)
}

///|
/// Force-stage explicit validated ledger files (`git add -f -- ...`) so
/// `.git/info/exclude` or global ignore rules NEVER drop accepted events (HAR-1),
/// commit if staged changes exist, and verify every discovered change log is
/// present in the resulting `HEAD` tree. Must be called while holding `wt.lock_file`.
async fn commit_pending_ledger_changes_locked(
  wt : LedgerWorktree,
  clean_env : Map[String, String],
) -> String {
  recover_pending_checkout_locked(wt, clean_env)
  verify_existing_worktree_identity(wt, clean_env)
  ensure_ledger_metadata_files(wt.worktree_dir)
  let (explicit_files, expected_cids) = collect_explicit_ledger_files(
    wt.worktree_dir,
  )
  let add_args : Array[String] = ["add", "-f", "--"]
  for f in explicit_files {
    add_args.push(f)
  }
  ignore(must_ledger_git(wt, add_args, clean_env))
  let diff_cached = run_ledger_git(
    wt,
    ["diff", "--cached", "--quiet"],
    clean_env,
  )
  if diff_cached.0 != 0 {
    ignore(
      must_ledger_git(
        wt,
        [
          "-c", "user.name=Mission Control Factory", "-c", "user.email=factory@mission-control.local",
          "commit", "-m", "chore(factory): record ledger events",
        ],
        clean_env,
      ),
    )
  }
  let head_sha = must_ledger_git(wt, ["rev-parse", "HEAD"], clean_env)
    .trim()
    .to_owned()
  // HAR-1 verification: confirm every expected change log is actually in HEAD!
  let entries = list_tree_entries_in_rev(
    wt.worktree_dir,
    wt.hooks_dir,
    head_sha,
    clean_env,
  )
  for cid in expected_cids {
    let want = change_log_relative_path(cid)
    if !entries.iter().any(e => e.path == want) {
      fail(
        "ledger commit '\{head_sha}' is missing expected change log '\{want}'",
      )
    }
  }
  head_sha
}

///|
/// Strictly decode raw `events.jsonl` bytes for `expected_change_id` into
/// `IdentifiedEvent`s, verifying:
/// 1. `eventing-jsonl` framing & line/batch scan (`Complete`),
/// 2. Exact `stream_id == expected_change_id.to_stream_id()` on every record,
/// 3. Strictly contiguous `stream_version` starting at `1`,
/// 4. Strictly increasing `global_position`,
/// 5. Strict RFC 8259 raw JSON check (duplicate keys & exact integer tokens),
/// 6. Domain decoding via `factory_event_codec()`.
pub fn decode_jsonl_bytes_to_identified(
  expected_change_id : @factory.ChangeId,
  raw_bytes : Bytes,
) -> Result[ReadOnlyArray[@factory.IdentifiedEvent], String] {
  if raw_bytes.is_empty() {
    return Ok([])
  }
  let scan = @jsonl_core.scan_log_bytes(raw_bytes[:])
  let records = match scan {
    Complete(records~, ..) => records
    TornTail(reason~, ..) => return Err("torn tail in events.jsonl: \{reason}")
    MidFileCorruption(line_number~, reason~, ..) =>
      return Err("corrupt events.jsonl at line \{line_number}: \{reason}")
  }
  let expected_stream = expected_change_id.to_stream_id()
  let codec = @factory.factory_event_codec()
  let out : Array[@factory.IdentifiedEvent] = []
  let mut expected_version : Int64 = 1L
  let mut last_global_pos : Int64 = 0L
  for rec in records {
    let stored = rec.event()
    if stored.stream_id() != expected_stream {
      return Err(
        "stream identity mismatch in events.jsonl: expected '\{expected_stream}', found '\{stored.stream_id()}'",
      )
    }
    let ver = stored.stream_version().to_int64()
    if ver != expected_version {
      return Err(
        "noncontiguous stream_version in '\{expected_change_id}': expected \{expected_version}, found \{ver}",
      )
    }
    let gpos = stored.global_position().to_int64()
    if gpos <= last_global_pos {
      return Err(
        "non-monotonic global_position in '\{expected_change_id}': \{gpos} after \{last_global_pos}",
      )
    }
    expected_version += 1L
    last_global_pos = gpos

    let slice_start = rec.byte_offset().as_int64().to_int()
    let slice_len = rec.byte_length().as_int32()
    if slice_start >= 0 && slice_start + slice_len <= raw_bytes.length() {
      let line_str = decode_utf8_lossless(
        raw_bytes[slice_start:slice_start + slice_len],
      ) catch {
        err => return Err("invalid UTF-8 in events.jsonl: \{err}")
      }
      let line_json = @json.parse(
        line_str.trim(),
        reject_duplicate_keys=true,
        preserve_number_repr=true,
      ) catch {
        err => return Err("strict JSON check failed on events.jsonl: \{err}")
      }
      match line_json {
        Object(env_obj) =>
          match env_obj.get("payload") {
            Some(Object(union_obj)) =>
              match union_obj.get("json") {
                Some(payload_json) => {
                  let ev = codec.decode(
                    stored.event_type(),
                    @eventing.Payload::Json(payload_json),
                  ) catch {
                    err =>
                      return Err(
                        "event decode failed: " + @debug.to_string(err),
                      )
                  }
                  out.push(
                    @factory.IdentifiedEvent(
                      event_id=stored.event_id(),
                      event=ev,
                    ),
                  )
                  continue
                }
                _ => ()
              }
            _ => ()
          }
        _ => ()
      }
    }
    let decoded = codec.decode_stored(stored) catch {
      err => return Err("event decode failed: " + @debug.to_string(err))
    }
    out.push(
      @factory.IdentifiedEvent(event_id=stored.event_id(), event=decoded.data()),
    )
  }
  Ok(ReadOnlyArray::from_array(out))
}

///|
fn decode_utf8_lossless(bytes : BytesView) -> String raise {
  let buf = StringBuilder()
  let mut i = 0
  while i < bytes.length() {
    let b0 = bytes[i].to_int()
    if b0 < 0x80 {
      buf.write_char(b0.unsafe_to_char())
      i += 1
    } else if (b0 & 0xE0) == 0xC0 && i + 1 < bytes.length() {
      let b1 = bytes[i + 1].to_int()
      let cp = ((b0 & 0x1F) << 6) | (b1 & 0x3F)
      buf.write_char(cp.unsafe_to_char())
      i += 2
    } else if (b0 & 0xF0) == 0xE0 && i + 2 < bytes.length() {
      let b1 = bytes[i + 1].to_int()
      let b2 = bytes[i + 2].to_int()
      let cp = ((b0 & 0x0F) << 12) | ((b1 & 0x3F) << 6) | (b2 & 0x3F)
      buf.write_char(cp.unsafe_to_char())
      i += 3
    } else if (b0 & 0xF8) == 0xF0 && i + 3 < bytes.length() {
      let b1 = bytes[i + 1].to_int()
      let b2 = bytes[i + 2].to_int()
      let b3 = bytes[i + 3].to_int()
      let cp = ((b0 & 0x07) << 18) |
        ((b1 & 0x3F) << 12) |
        ((b2 & 0x3F) << 6) |
        (b3 & 0x3F)
      buf.write_char(cp.unsafe_to_char())
      i += 4
    } else {
      fail("invalid UTF-8 byte sequence at offset \{i}")
    }
  }
  buf.to_string()
}

///|
/// Write a validated change stream into an isolated staging directory via
/// `eventing-jsonl`'s `SingleLog` adapter so monotonic `StreamVersion`s,
/// `GlobalPosition`s, and `manifest.json` are generated cleanly.
async fn write_change_store_into_staging(
  staging_root : String,
  change_id : @factory.ChangeId,
  events : ReadOnlyArray[@factory.IdentifiedEvent],
) -> Unit {
  let change_dir = verify_contained_change_dir(staging_root, change_id, true)
  let clock = system_clock()
  let config = @jsonl.JsonlConfig::directory(
    @jsonl.JsonlRootDir(change_dir),
    clock~,
    layout=@jsonl.JsonlLayout::SingleLog,
  )
  let store = @jsonl.JsonlStore::open(config)
  let codec = @factory.factory_event_codec()
  let stream_id = change_id.to_stream_id()
  let stream_type = @eventing.StreamType("factory-change")
  let proposed : Array[@eventing.ProposedEvent] = []
  for item in events {
    let encoded = codec.encode(item.event())
    proposed.push(
      @eventing.ProposedEvent(
        event_id=item.event_id(),
        event_type=encoded.event_type(),
        schema_version=encoded.schema_version(),
        payload=encoded.payload(),
      ),
    )
  }
  if !proposed.is_empty() {
    ignore(
      store
      .event_store()
      .append(
        stream_id,
        NoStream,
        ReadOnlyArray::from_array(proposed),
        stream_type=Some(stream_type),
      ),
    )
  }
  store.close()
  let lock_file = "\{change_dir}/store.lock"
  if @async_fs.exists(lock_file) {
    @async_fs.remove(lock_file) catch {
      _ => ()
    }
  }
}

///|
/// Build a 2-parent merge commit inside an isolated temporary staging tree and
/// temporary `GIT_INDEX_FILE` using explicit `git add -f -- <files>` (immune to
/// `.git/info/exclude`, HAR-1) without modifying ANY file in the live ledger
/// worktree before the commit exists (S2CR-1).
async fn build_merged_commit_isolated(
  wt : LedgerWorktree,
  local_head : String,
  remote_head : String,
  merged_changes : Array[
    (@factory.ChangeId, ReadOnlyArray[@factory.IdentifiedEvent]),
  ],
  clean_env : Map[String, String],
) -> String {
  let token = next_sync_token("merge")
  let stage_dir = "\{wt.common_dir}/sync-stage.\{wt.branch_suffix}.\{token}"
  let temp_index = "\{wt.common_dir}/sync-index.\{wt.branch_suffix}.\{token}"
  @async_fs.mkdir(stage_dir, recursive=true, allow_exist=true)
  defer (@async_fs.rmdir(stage_dir, recursive=true) catch { _ => () })
  defer (@async_fs.remove(temp_index) catch { _ => () })

  ensure_ledger_metadata_files(stage_dir)
  for pair in merged_changes {
    let (cid, events) = pair
    write_change_store_into_staging(stage_dir, cid, events)
  }
  let (explicit_files, expected_cids) = collect_explicit_ledger_files(stage_dir)

  let index_env : Map[String, String] = Map([])
  for k, v in clean_env {
    index_env[k] = v
  }
  index_env["GIT_INDEX_FILE"] = temp_index
  let add_args : Array[String] = [
    "--git-dir",
    wt.common_dir,
    "--work-tree",
    stage_dir,
    "-c",
    "core.hooksPath=\{wt.hooks_dir}",
    "add",
    "-f",
    "--",
  ]
  for f in explicit_files {
    add_args.push(f)
  }
  let (add_code, _, add_err) = run_git(add_args, index_env)
  if add_code != 0 {
    fail("isolated merge staging failed: \{add_err.trim()}")
  }
  let (tree_code, tree_out, tree_err) = run_git(
    [
      "--git-dir",
      wt.common_dir,
      "-c",
      "core.hooksPath=\{wt.hooks_dir}",
      "write-tree",
    ],
    index_env,
  )
  if tree_code != 0 {
    fail("isolated merge write-tree failed: \{tree_err.trim()}")
  }
  let tree_sha = tree_out.trim().to_owned()
  let (commit_code, commit_out, commit_err) = run_git(
    [
      "--git-dir",
      wt.common_dir,
      "-c",
      "core.hooksPath=\{wt.hooks_dir}",
      "-c",
      "user.name=Mission Control Factory",
      "-c",
      "user.email=factory@mission-control.local",
      "commit-tree",
      tree_sha,
      "-p",
      local_head,
      "-p",
      remote_head,
      "-m",
      "chore(factory): sync and merge factory ledger",
    ],
    clean_env,
  )
  if commit_code != 0 {
    fail("isolated merge commit-tree failed: \{commit_err.trim()}")
  }
  let merge_commit = commit_out.trim().to_owned()
  // HAR-1 verification: verify every expected change log is in the merge tree!
  let entries = list_tree_entries_in_rev(
    wt.worktree_dir,
    wt.hooks_dir,
    merge_commit,
    clean_env,
  )
  for cid in expected_cids {
    let want = change_log_relative_path(cid)
    if !entries.iter().any(e => e.path == want) {
      fail(
        "merged ledger commit '\{merge_commit}' is missing expected change log '\{want}'",
      )
    }
  }
  merge_commit
}

///|
/// Outcome summary of `factory sync`.
pub struct SyncSummary {
  priv branch : String
  priv remote : String
  priv commit : String
  priv status : String
}

///|
/// Return the synced commit SHA.
pub fn SyncSummary::commit(self : SyncSummary) -> String {
  self.commit
}

///|
/// Return the sync status label.
pub fn SyncSummary::status(self : SyncSummary) -> String {
  self.status
}

///|
/// Render `SyncSummary` as human-readable text or one JSON object.
pub fn SyncSummary::to_outcome(self : SyncSummary, format : Format) -> Outcome {
  match format {
    Text =>
      {
        stdout: [
          "factory sync: \{self.status} (\{self.remote}/\{self.branch} @ \{self.commit})",
        ],
        stderr: [],
        exit_code: Success,
      }
    JsonReport => {
      let json : Json = {
        "ok": true,
        "command": "factory sync",
        "remote": self.remote,
        "branch": self.branch,
        "commit": self.commit,
        "status": self.status,
      }
      { stdout: [json.stringify()], stderr: [], exit_code: Success, }
    }
  }
}

///|
/// Package-internal fault/interleaving hooks used by whitebox concurrency and
/// crash-recovery tests. Always empty (`SyncHooks::none()`) in production.
struct SyncHooks {
  after_phase_b : (async (Int32, String?) -> Unit)?
  before_update_ref : (async (String) -> Unit)?
  after_update_ref_before_reset : (async (String) -> Unit)?
  before_phase_d : (async (Int32, String) -> Unit)?
}

///|
fn SyncHooks::none() -> SyncHooks {
  {
    after_phase_b: None,
    before_update_ref: None,
    after_update_ref_before_reset: None,
    before_phase_d: None,
  }
}

///|
/// Execute the locked 4-phase `factory sync` protocol.
pub async fn sync_factory_ledger(
  repo_root : String,
  branch_name : @factory.BranchName,
  remote : @factory.BranchName,
  owner_policy : @factory.OwnerPolicy,
  clean_env : Map[String, String],
) -> Result[SyncSummary, String] {
  sync_factory_ledger_with_hooks(
    repo_root,
    branch_name,
    remote,
    owner_policy,
    clean_env,
    SyncHooks::none(),
  )
}

///|
async fn sync_factory_ledger_with_hooks(
  repo_root : String,
  branch_name : @factory.BranchName,
  remote : @factory.BranchName,
  owner_policy : @factory.OwnerPolicy,
  clean_env : Map[String, String],
  hooks : SyncHooks,
) -> Result[SyncSummary, String] {
  let wt = resolve_ledger_worktree_paths(repo_root, branch_name, clean_env)
  let branch = branch_name.as_string()
  let remote_name = remote.as_string()
  let local_ref = "refs/heads/\{branch}"

  // Phase A (under lock): if local ledger branch or checkout already exists,
  // recover any pending checkout and commit pending local appends.
  with_ledger_lock(wt.lock_file, () => {
    recover_pending_checkout_locked(wt, clean_env)
    let (has_local, _, _) = run_repo_git_isolated(
      repo_root,
      wt.hooks_dir,
      ["show-ref", "--verify", "--quiet", local_ref],
      clean_env,
    )
    if @async_fs.exists("\{wt.worktree_dir}/.git") || has_local == 0 {
      ensure_ledger_worktree_locked(
        repo_root,
        wt,
        owner_policy,
        clean_env,
        create_if_absent=false,
      )
      ignore(commit_pending_ledger_changes_locked(wt, clean_env))
    }
  })

  let max_attempts = 3
  for attempt in 0..<max_attempts {
    // Phase B (NO lock, network): inspect remote and fetch into a cross-process
    // unique invocation-scoped ref (S2CR-3 & HAR-9).
    let (ls_code, ls_out, ls_err) = run_repo_git_isolated(
      repo_root,
      wt.hooks_dir,
      ["ls-remote", "--heads", remote_name, branch],
      clean_env,
    )
    if ls_code != 0 {
      return Err(
        "failed to contact remote '\{remote_name}' (local events preserved): \{ls_err.trim()}",
      )
    }
    let remote_missing = ls_out.trim().is_empty()
    let token = next_sync_token("\{remote_name}-\{branch}-\{attempt}")
    let sync_ref = "refs/factory-ledger-sync/\{branch}-\{token}"
    let mut fetched_remote_sha : String? = None
    if !remote_missing {
      let (fetch_code, _, fetch_err) = run_repo_git_isolated(
        repo_root,
        wt.hooks_dir,
        ["fetch", remote_name, "+refs/heads/\{branch}:\{sync_ref}"],
        clean_env,
      )
      if fetch_code != 0 {
        return Err(
          "failed to fetch '\{remote_name}/\{branch}' (local events preserved): \{fetch_err.trim()}",
        )
      }
      let (rev_code, rev_out, rev_err) = run_repo_git_isolated(
        repo_root,
        wt.hooks_dir,
        ["rev-parse", "--verify", sync_ref],
        clean_env,
      )
      if rev_code != 0 {
        return Err(
          "failed to resolve fetched ref '\{sync_ref}': \{rev_err.trim()}",
        )
      }
      fetched_remote_sha = Some(rev_out.trim().to_owned())
    }
    defer (if fetched_remote_sha is Some(_) {
      @async.protect_from_cancel(() => {
        ignore(
          run_repo_git_isolated(
            repo_root,
            wt.hooks_dir,
            ["update-ref", "-d", sync_ref],
            clean_env,
          ) catch {
            _ => (0, "", "")
          },
        )
      })
    })

    if hooks.after_phase_b is Some(cb) {
      cb(attempt, fetched_remote_sha)
    }

    // Phase C (under lock): recover pending checkout, commit newly arrived
    // local appends, validate remote tree/modes/manifests/streams, and reconcile.
    let phase_c : Result[(String, Bool, String), String] = with_ledger_lock(
      wt.lock_file,
      () => {
        recover_pending_checkout_locked(wt, clean_env)
        let (has_local, _, _) = run_repo_git_isolated(
          repo_root,
          wt.hooks_dir,
          ["show-ref", "--verify", "--quiet", local_ref],
          clean_env,
        )
        let has_wt = @async_fs.exists("\{wt.worktree_dir}/.git")

        // Case 1: Fresh / single-branch clone with no local ledger branch yet!
        if !has_wt && has_local != 0 {
          match fetched_remote_sha {
            Some(remote_head) => {
              match
                validate_commit_ledger_streams(
                  repo_root,
                  wt.hooks_dir,
                  remote_head,
                  branch,
                  owner_policy,
                  clean_env,
                ) {
                Err(msg) => return Err(msg)
                Ok(_) => ()
              }
              let (wt_code, _, wt_err) = run_repo_git_isolated(
                repo_root,
                wt.hooks_dir,
                ["worktree", "add", "-b", branch, wt.worktree_dir, remote_head],
                clean_env,
              )
              if wt_code != 0 {
                return Err(
                  "failed to adopt remote ledger branch '\{branch}': \{wt_err.trim()}",
                )
              }
              verify_existing_worktree_identity(wt, clean_env)
              ensure_ledger_metadata_files(wt.worktree_dir)
              return Ok((remote_head, false, "adopted"))
            }
            None => {
              ensure_ledger_worktree_locked(
                repo_root,
                wt,
                owner_policy,
                clean_env,
                create_if_absent=true,
              )
              let head = commit_pending_ledger_changes_locked(wt, clean_env)
              match
                validate_commit_ledger_streams(
                  repo_root,
                  wt.hooks_dir,
                  head,
                  branch,
                  owner_policy,
                  clean_env,
                  source_label="local",
                ) {
                Err(msg) => return Err(msg)
                Ok(_) => ()
              }
              return Ok((head, true, "published"))
            }
          }
        }

        ensure_ledger_worktree_locked(
          repo_root,
          wt,
          owner_policy,
          clean_env,
          create_if_absent=false,
        )
        let local_head = commit_pending_ledger_changes_locked(wt, clean_env)
        let remote_head = match fetched_remote_sha {
          None => {
            match
              validate_commit_ledger_streams(
                repo_root,
                wt.hooks_dir,
                local_head,
                branch,
                owner_policy,
                clean_env,
                source_label="local",
              ) {
              Err(msg) => return Err(msg)
              Ok(_) => ()
            }
            return Ok((local_head, true, "published"))
          }
          Some(sha) => sha
        }
        if local_head == remote_head {
          return Ok((local_head, false, "up-to-date"))
        }

        let (local_anc, _, _) = run_ledger_git(
          wt,
          ["merge-base", "--is-ancestor", local_head, remote_head],
          clean_env,
        )
        if local_anc == 0 {
          // HAR-3 & HAR-5: validate remote tree/modes/manifests/streams AND
          // verify remote preserves EVERY committed local event in order before
          // fast-forwarding!
          let local_streams = match
            validate_commit_ledger_streams(
              repo_root,
              wt.hooks_dir,
              local_head,
              branch,
              owner_policy,
              clean_env,
              source_label="local",
            ) {
            Err(msg) => return Err(msg)
            Ok(m) => m
          }
          let remote_streams = match
            validate_commit_ledger_streams(
              repo_root,
              wt.hooks_dir,
              remote_head,
              branch,
              owner_policy,
              clean_env,
            ) {
            Err(msg) => return Err(msg)
            Ok(m) => m
          }
          for cid, l_evs in local_streams {
            match remote_streams.get(cid) {
              None =>
                return Err(
                  "remote fast-forward drops committed change '\{cid}' (aborted; local preserved)",
                )
              Some(r_evs) =>
                if !remote_preserves_local_events(l_evs, r_evs) {
                  return Err(
                    "remote fast-forward omits or mutates committed events for '\{cid}' (aborted; local preserved)",
                  )
                }
            }
          }
          for cid, _ in remote_streams {
            ignore(verify_contained_change_dir(wt.worktree_dir, cid, false))
          }
          ignore(
            must_ledger_git(wt, ["merge", "--ff-only", remote_head], clean_env),
          )
          return Ok((remote_head, false, "fast-forwarded"))
        }

        let (remote_anc, _, _) = run_ledger_git(
          wt,
          ["merge-base", "--is-ancestor", remote_head, local_head],
          clean_env,
        )
        if remote_anc == 0 {
          match
            validate_commit_ledger_streams(
              repo_root,
              wt.hooks_dir,
              local_head,
              branch,
              owner_policy,
              clean_env,
              source_label="local",
            ) {
            Err(msg) => return Err(msg)
            Ok(_) => ()
          }
          return Ok((local_head, true, "pushed"))
        }

        // Diverged or unrelated orphan roots: validate BOTH commits completely
        // (modes, manifests, stream invariants, owner policy) BEFORE mutating!
        let local_streams = match
          validate_commit_ledger_streams(
            repo_root,
            wt.hooks_dir,
            local_head,
            branch,
            owner_policy,
            clean_env,
            source_label="local",
          ) {
          Err(msg) => return Err(msg)
          Ok(m) => m
        }
        let remote_streams = match
          validate_commit_ledger_streams(
            repo_root,
            wt.hooks_dir,
            remote_head,
            branch,
            owner_policy,
            clean_env,
          ) {
          Err(msg) => return Err(msg)
          Ok(m) => m
        }
        let all_ids : Array[@factory.ChangeId] = []
        for cid, _ in local_streams {
          if !all_ids.contains(cid) {
            all_ids.push(cid)
          }
        }
        for cid, _ in remote_streams {
          if !all_ids.contains(cid) {
            all_ids.push(cid)
          }
        }
        let merged_changes : Array[
          (@factory.ChangeId, ReadOnlyArray[@factory.IdentifiedEvent]),
        ] = []
        for cid in all_ids {
          ignore(verify_contained_change_dir(wt.worktree_dir, cid, false))
          match (local_streams.get(cid), remote_streams.get(cid)) {
            (Some(l_events), Some(r_events)) =>
              match
                @factory.merge_change_streams(l_events, r_events, owner_policy~) {
                Err(conflict) =>
                  return Err(
                    "same-change merge conflict on '\{cid}' (aborted; local and remote preserved at \{local_head} and \{remote_head}): \{format_merge_conflict(conflict)}",
                  )
                Ok(combined) => merged_changes.push((cid, combined))
              }
            (Some(l_events), None) => merged_changes.push((cid, l_events))
            (None, Some(r_events)) => merged_changes.push((cid, r_events))
            (None, None) => ()
          }
        }

        let merge_commit = build_merged_commit_isolated(
          wt, local_head, remote_head, merged_changes, clean_env,
        )
        if hooks.before_update_ref is Some(cb) {
          cb(merge_commit)
        }
        verify_metadata_regular_or_missing(
          wt.pending_file,
          "sync pending sentinel",
        )
        @async_fs.write_file(wt.pending_file, merge_commit + "\n")
        ignore(
          must_ledger_git(
            wt,
            ["update-ref", local_ref, merge_commit, local_head],
            clean_env,
          ),
        )
        if hooks.after_update_ref_before_reset is Some(cb) {
          cb(merge_commit)
        }
        ignore(
          must_ledger_git(wt, ["reset", "--hard", merge_commit], clean_env),
        )
        // HAR-9: require `git clean -fd` to succeed before removing sentinel!
        ignore(must_ledger_git(wt, ["clean", "-fd"], clean_env))
        @async_fs.remove(wt.pending_file)
        Ok((merge_commit, true, "merged"))
      },
    )
    let (push_sha, needs_push, status_label) = match phase_c {
      Err(msg) => return Err(msg)
      Ok(v) => v
    }

    if !needs_push {
      return Ok({
        branch,
        remote: remote_name,
        commit: push_sha,
        status: status_label,
      })
    }

    if hooks.before_phase_d is Some(cb) {
      cb(attempt, push_sha)
    }

    let (push_code, push_out, push_err) = run_ledger_git(
      wt,
      ["push", "--porcelain", remote_name, "\{push_sha}:refs/heads/\{branch}"],
      clean_env,
    )
    if push_code == 0 {
      return Ok({
        branch,
        remote: remote_name,
        commit: push_sha,
        status: status_label,
      })
    }
    let is_race = is_porcelain_push_rejected(push_out)
    if !is_race || attempt + 1 >= max_attempts {
      return Err(
        "failed to push '\{push_sha}' to '\{remote_name}/\{branch}' (local events preserved): \{push_err.trim()}",
      )
    }
  }
  Err("factory sync exceeded maximum retry attempts")
}
