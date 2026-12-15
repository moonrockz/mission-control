///|
/// Compute a deterministic SHA-256 content digest representing the current
/// state of the repository at `repo_root`, consistently excluding
/// `exclude_rel_path` across committed tree entries, staged/unstaged diffs,
/// untracked files, and pinned config files (HAR-8):
/// 1. Committed tree entries from `git ls-tree -r -z HEAD` excluding
///    `exclude_rel_path` (so ledger-only commits do not invalidate evidence!),
/// 2. Raw bytes of staged + unstaged diffs using `:(literal,exclude)<rel>`,
/// 3. NUL-delimited (`-z`, `core.quotepath=false`) non-ignored untracked files
///    hashed from raw bytes (excluding `exclude_rel_path`),
/// 4. Raw bytes of pinned toolchain/workspace configuration files when present.
///
/// Fails closed if any Git probe or file read fails.
pub async fn compute_repo_input_digest(
  repo_root : String,
  clean_env : Map[String, String],
  exclude_rel_path~ : String? = None,
) -> @factory.InputDigest {
  let canonical_exclude = match exclude_rel_path {
    None => None
    Some(raw) => canonicalize_relative_path(raw, current_env_host())
  }
  @factory_reader.compute_repo_input_digest(
    repo_root,
    clean_env,
    resolve_git_bin(clean_env).text(),
    exclude_rel_path=canonical_exclude,
  )
}

///|
/// Build `CurrentInputs` for evaluating a `ChangeState` by assigning
/// `repo_digest` to every check referenced by the change (declared required
/// checks, extra required checks, recorded evidence checks, finding expected
/// checks, and situation checks), then overlaying explicit CLI overrides.
pub fn resolve_current_inputs(
  state : @factory.ChangeState,
  extra_required_checks : @factory.RequiredCheckSet,
  repo_digest : @factory.InputDigest,
  overrides : @factory.CurrentInputs,
) -> @factory.CurrentInputs {
  @factory_reader.resolve_current_inputs(
    state, extra_required_checks, repo_digest, overrides,
  )
}

///|
/// Load optional repository owner policy from `<repo_root>/.config/factory-owners.json`
/// (`{"owners": ["damian", ...]}`).
///
/// Fails closed on ANY error other than confirmed `ENOENT` (missing `.config`
/// or missing `factory-owners.json`), and rejects symlinks on BOTH `.config`
/// and `factory-owners.json` (HAR-6).
pub async fn load_owner_policy(repo_root : String) -> @factory.OwnerPolicy {
  @factory_reader.load_owner_policy(repo_root)
}
