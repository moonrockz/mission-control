///|
/// Independent repository input-digest resolver and fail-closed owner policy
/// loader for `mission-control-tools factory`.

///|
/// Pinned toolchain and workspace configuration files whose raw bytes are
/// hashed explicitly alongside the filtered Git tree and working-tree diff.
let pinned_config_files : ReadOnlyArray[String] = [
  ".config/mise/config.toml", "moon.work", "moon.mod", "apps/tools/moon.mod", "pkgs/factory/moon.mod",
]

///|
fn sha256_bytes_hex(bytes : Bytes) -> String {
  @crypto.bytes_to_hex_string(@crypto.sha256(bytes))
}

///|
fn is_excluded_rel_path(rel : String, exclude : String?) -> Bool {
  match exclude {
    None => false
    Some(prefix) => rel == prefix || rel.has_prefix(prefix + "/")
  }
}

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
  let git_bin = resolve_git_bin(clean_env).text()
  let parts : Array[String] = []
  let (has_head_code, _, _) = @process.collect_output(
    git_bin,
    ["-C", repo_root, "rev-parse", "--verify", "--quiet", "HEAD"],
    inherit_env=false,
    extra_env=clean_env,
  )
  if has_head_code == 0 {
    // Derive committed input identity from the filtered tree (not raw HEAD SHA)
    // so commits touching ONLY the in-tree ledger store do not stale evidence!
    let (tree_code, tree_out, tree_err) = @process.collect_output(
      git_bin,
      [
        "-C", repo_root, "-c", "core.quotepath=false", "ls-tree", "-r", "-z", "HEAD",
      ],
      inherit_env=false,
      extra_env=clean_env,
    )
    if tree_code != 0 {
      fail(
        "git ls-tree HEAD failed in '\{repo_root}': \{tree_err.text().trim()}",
      )
    }
    let tree_entries : Array[String] = []
    for rec in tree_out.text().split("\u{0}") {
      let s = rec.to_owned()
      if s.is_empty() {
        continue
      }
      match s.find("\t") {
        Some(tab_idx) => {
          let meta = s[:tab_idx].to_owned()
          let path = s[tab_idx + 1:].to_owned()
          if !is_excluded_rel_path(path, canonical_exclude) {
            tree_entries.push("\{meta}\t\{path}")
          }
        }
        None => fail("malformed git ls-tree record in '\{repo_root}': \{s}")
      }
    }
    tree_entries.sort()
    parts.push("TREE=" + @extension.digest(tree_entries.join("\n")).text())
  } else {
    let (inside_code, _, inside_err) = @process.collect_output(
      git_bin,
      ["-C", repo_root, "rev-parse", "--is-inside-work-tree"],
      inherit_env=false,
      extra_env=clean_env,
    )
    if inside_code != 0 {
      fail(
        "failed to inspect Git repository at '\{repo_root}': \{inside_err.text().trim()}",
      )
    }
    parts.push("TREE=UNBORN")
  }

  let pathspecs : Array[String] = ["."]
  if canonical_exclude is Some(rel) {
    pathspecs.push(":(literal,exclude)\{rel}")
  }

  // Staged changes (raw binary diff bytes)
  let cached_args : Array[String] = [
    "-C", repo_root, "diff", "--cached", "--no-ext-diff", "--binary", "--",
  ]
  for p in pathspecs {
    cached_args.push(p)
  }
  let (cached_code, cached_out, cached_err) = @process.collect_output(
    git_bin,
    cached_args,
    inherit_env=false,
    extra_env=clean_env,
  )
  if cached_code != 0 {
    fail(
      "git diff --cached failed in '\{repo_root}': \{cached_err.text().trim()}",
    )
  }
  parts.push("CACHED=" + sha256_bytes_hex(cached_out.binary()))

  // Working-tree diff against HEAD (or index when unborn), raw binary diff bytes
  let diff_args : Array[String] = if has_head_code == 0 {
    ["-C", repo_root, "diff", "HEAD", "--no-ext-diff", "--binary", "--"]
  } else {
    ["-C", repo_root, "diff", "--no-ext-diff", "--binary", "--"]
  }
  for p in pathspecs {
    diff_args.push(p)
  }
  let (diff_code, diff_out, diff_err) = @process.collect_output(
    git_bin,
    diff_args,
    inherit_env=false,
    extra_env=clean_env,
  )
  if diff_code != 0 {
    fail("git diff failed in '\{repo_root}': \{diff_err.text().trim()}")
  }
  parts.push("DIFF=" + sha256_bytes_hex(diff_out.binary()))

  // Untracked non-ignored files: NUL-delimited with quotepath disabled so Unicode
  // and special-character filenames are never mangled.
  let (untracked_code, untracked_out, untracked_err) = @process.collect_output(
    git_bin,
    [
      "-C", repo_root, "-c", "core.quotepath=false", "ls-files", "--others", "--exclude-standard",
      "-z",
    ],
    inherit_env=false,
    extra_env=clean_env,
  )
  if untracked_code != 0 {
    fail(
      "git ls-files --others failed in '\{repo_root}': \{untracked_err.text().trim()}",
    )
  }
  let files : Array[String] = []
  for entry in untracked_out.text().split("\u{0}") {
    let rel = entry.to_owned()
    if !rel.is_empty() && !is_excluded_rel_path(rel, canonical_exclude) {
      files.push(rel)
    }
  }
  files.sort()
  for rel in files {
    let full = "\{repo_root}/\{rel}"
    let kind = @async_fs.kind(full, follow_symlink=false)
    if kind is Regular {
      let raw_bytes = @async_fs.read_file(full).binary()
      parts.push("UNTRACKED:\{rel}=" + sha256_bytes_hex(raw_bytes))
    } else {
      parts.push("UNTRACKED:\{rel}=NONREGULAR")
    }
  }

  // Explicitly hash raw bytes of pinned toolchain/workspace config files if present
  for rel in pinned_config_files {
    if is_excluded_rel_path(rel, canonical_exclude) {
      continue
    }
    let full = "\{repo_root}/\{rel}"
    if @async_fs.exists(full) {
      let kind = @async_fs.kind(full, follow_symlink=false)
      if kind is Regular {
        let raw_bytes = @async_fs.read_file(full).binary()
        parts.push("CONFIG:\{rel}=" + sha256_bytes_hex(raw_bytes))
      }
    }
  }

  let combined = parts.join("\n")
  let hex = @extension.digest(combined).text()
  @factory.InputDigest("sha256:" + hex)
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
  let check_names : Array[@factory.CheckName] = []
  let add_check = (c : @factory.CheckName) => {
    if !check_names.contains(c) {
      check_names.push(c)
    }
  }
  for c in extra_required_checks.checks() {
    add_check(c)
  }
  let active_opt : @factory.ActiveChange? = match state {
    Unopened => None
    Open(a) => Some(a)
    Closed(a, _) => Some(a)
  }
  match active_opt {
    Some(active) => {
      for c in active.required_checks().checks() {
        add_check(c)
      }
      for ev in active.evidences() {
        add_check(ev.check_name())
      }
      for f in active.findings() {
        if f.opened().expected_check() is Some(c) {
          add_check(c)
        }
      }
      for s in active.situations() {
        if s.check_name() is Some(c) {
          add_check(c)
        }
      }
      for ex in active.exceptions() {
        add_check(ex.check_name())
      }
    }
    None => ()
  }
  let pairs : Array[(@factory.CheckName, @factory.InputDigest)] = []
  for c in check_names {
    pairs.push((c, repo_digest))
  }
  for entry in overrides.entries() {
    pairs.push(entry)
  }
  @factory.CurrentInputs(ReadOnlyArray::from_array(pairs))
}

///|
/// Load optional repository owner policy from `<repo_root>/.config/factory-owners.json`
/// (`{"owners": ["damian", ...]}`).
///
/// Fails closed on ANY error other than confirmed `ENOENT` (missing `.config`
/// or missing `factory-owners.json`), and rejects symlinks on BOTH `.config`
/// and `factory-owners.json` (HAR-6).
pub async fn load_owner_policy(repo_root : String) -> @factory.OwnerPolicy {
  let config_dir = "\{repo_root}/.config"
  let dir_kind : @async_fs.FileKind? = Some(
    @async_fs.kind(config_dir, follow_symlink=false),
  ) catch {
    @os_error.OSError(_) as os_err if os_err.is_ENOENT() => None
    err =>
      fail("failed to inspect owner policy directory '\{config_dir}': \{err}")
  }
  match dir_kind {
    None => return AnyParsedOwner
    Some(SymLink) =>
      fail("refusing symlink owner policy directory: \{config_dir}")
    Some(Directory) => ()
    Some(_) =>
      fail("owner policy parent '.config' is not a directory: \{config_dir}")
  }

  let path = "\{config_dir}/factory-owners.json"
  let file_kind : @async_fs.FileKind? = Some(
    @async_fs.kind(path, follow_symlink=false),
  ) catch {
    @os_error.OSError(_) as os_err if os_err.is_ENOENT() => None
    err => fail("failed to inspect owner policy file '\{path}': \{err}")
  }
  match file_kind {
    None => return AnyParsedOwner
    Some(SymLink) => fail("refusing symlink owner policy file: \{path}")
    Some(Regular) => ()
    Some(_) => fail("owner policy path is not a regular file: \{path}")
  }

  let raw = @async_fs.read_file(path).text()
  let parsed = @json.parse(
    raw,
    reject_duplicate_keys=true,
    preserve_number_repr=true,
  )
  guard parsed is Object(obj) else {
    fail("owner policy file must be a JSON object: \{path}")
  }
  match obj.get("owners") {
    Some(Array(items)) => {
      let owners : Array[@factory.OwnerIdentity] = []
      for item in items {
        guard item is String(s) else {
          fail("owner policy 'owners' entries must be strings: \{path}")
        }
        owners.push(@factory.OwnerIdentity(s))
      }
      AllowList(owners=ReadOnlyArray::from_array(owners))
    }
    _ => fail("owner policy file must contain array field 'owners': \{path}")
  }
}
