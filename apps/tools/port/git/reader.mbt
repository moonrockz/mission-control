///|
/// Isolated filesystem and Git shell for `mission-control-tools port status` and `port check`.
///
/// Safety guarantees:
/// - Refuses symbolic links on every segment inside `--repo` for both the port manifest
///   and every checked target `openspec/specs/<target>/spec.md` (`follow_symlink=false`).
/// - Resolves `git` strictly from absolute `PATH` directories via `@host.resolve_executable_with`
///   (on Windows, `git.exe` only).
/// - Strips repository-local `GIT_*` environment variables via `@git_env.filter_git_local_env`
///   and sets `GIT_ATTR_NOSYSTEM=1` and `GIT_CONFIG_NOSYSTEM=1` so caller hook variables
///   (such as `GIT_DIR` / `GIT_WORK_TREE`) never redirect `--source` reads.
/// - Verifies `--source` is the root of a Git repository (`--show-prefix == ""`).
/// - Passes `--no-replace-objects` before the subcommand on EVERY Git invocation, plus
///   `-c core.quotePath=false -c diff.renames=false -c diff.relative=false -c diff.ignoreSubmodules=none`,
///   `--end-of-options`, and `-z`.
/// - Enforces `git merge-base --is-ancestor <pin> <compare>` on `--compare`.
/// - Runs no network commands (`fetch`, `clone`, `pull`, `ls-remote`, etc.).

///|
/// Errors returned by the `port` filesystem/Git shell before a valid `PortReport` exists.
#derive(Debug)
pub(all) suberror PortReadError {
  ManifestNotFound(String)
  ManifestReadError(String)
  ManifestInvalid(@port.ManifestError)
  Symlink(String)
  CannotInspect(String)
  SourceNotGitRoot(String)
  CommitNotFound(String)
  CompareNotDescendant(rev~ : String, commit~ : String)
  GitNotStarted(String)
  GitFailed(String)
  UnreadableOutput(String)
}

///|
/// Human-readable error message for `PortReadError`.
pub fn PortReadError::message(self : PortReadError) -> String {
  match self {
    ManifestNotFound(path) => "port manifest not found: \{path}"
    ManifestReadError(reason) => "cannot read port manifest: \{reason}"
    ManifestInvalid(err) => err.message()
    Symlink(path) => "Refusing symlink path: \{path}"
    CannotInspect(reason) => "Cannot inspect \{reason}"
    SourceNotGitRoot(path) =>
      "--source '\{path}' must be the root of a Git repository"
    CommitNotFound(sha) =>
      "pinned commit '\{sha}' not found in source repository"
    CompareNotDescendant(rev~, commit~) =>
      "compared revision '\{rev}' is not equal to or a descendant of pinned commit '\{commit}'"
    GitNotStarted(reason) => "git did not start: \{reason}"
    GitFailed(reason) => reason
    UnreadableOutput(reason) => reason
  }
}

///|
/// Environment source for `PortReader`.
pub(all) enum PortGitEnvironment {
  /// Read the current process environment (`@env.get_env_vars()`).
  Caller
  /// Use exactly this environment map (for isolated tests, including caller `GIT_DIR` tests).
  Exactly(Map[String, String])
}

///|
/// Reader executing `port status` and `port check` against the local filesystem and Git.
pub struct PortReader {
  priv environment : PortGitEnvironment
}

///|
/// Construct a `PortReader`. Defaults to reading the caller's environment (while still
/// stripping local `GIT_*` variables before invoking Git on `--source`).
pub fn PortReader::PortReader(
  environment~ : PortGitEnvironment = Caller,
) -> PortReader {
  let env = match environment {
    Caller => Caller
    Exactly(vars) => Exactly(Map::from_iter(vars.iter()))
  }
  { environment: env, }
}

///|
priv enum PathKind {
  Missing
  Link
  Directory
  Regular
  Other
}

///|
fn env_host_of(platform : @types.Platform) -> @git_env.EnvHost {
  match platform {
    Windows => Windows
    _ => Posix
  }
}

///|
fn path_separator(platform : @types.Platform, root : String) -> String {
  if platform is Windows || root.has_prefix("\\\\?\\") {
    "\\"
  } else {
    "/"
  }
}

///|
fn join_segment(
  platform : @types.Platform,
  base : String,
  segment : String,
) -> String {
  let sep = path_separator(platform, base)
  if base.has_suffix(sep) || (sep == "\\" && base.has_suffix("/")) {
    base + segment
  } else {
    base + sep + segment
  }
}

///|
async fn inspect_path(path : String) -> PathKind raise PortReadError {
  inspect_with(p => @fs.kind(p, follow_symlink=false), path)
}

///|
async fn inspect_with(
  kind : async (String) -> @fs.FileKind,
  path : String,
) -> PathKind raise PortReadError {
  let found = kind(path) catch {
    @os_error.OSError(_) as error if error.is_ENOENT() => return Missing
    error => raise CannotInspect("\{path}: \{error}")
  }
  match found {
    SymLink => Link
    Directory => Directory
    Regular => Regular
    _ => Other
  }
}

///|
/// Inspect every segment inside `root` without following symlinks.
/// Returns `(full_path, leaf_kind)` or raises `Symlink` / `CannotInspect`.
async fn guard_segments(
  platform : @types.Platform,
  root : String,
  segments : Array[String],
  inspect : async (String) -> PathKind raise PortReadError,
) -> (String, PathKind) raise PortReadError {
  let mut current = root
  let mut leaf : PathKind = Missing
  for i, segment in segments {
    current = join_segment(platform, current, segment)
    match inspect(current) {
      Link => raise Symlink(current)
      Missing => {
        let mut full = current
        for j in (i + 1)..<segments.length() {
          full = join_segment(platform, full, segments[j])
        }
        return (full, Missing)
      }
      Directory => leaf = Directory
      Regular =>
        if i + 1 < segments.length() {
          let mut full = current
          for j in (i + 1)..<segments.length() {
            full = join_segment(platform, full, segments[j])
          }
          return (full, Missing)
        } else {
          leaf = Regular
        }
      Other =>
        if i + 1 < segments.length() {
          let mut full = current
          for j in (i + 1)..<segments.length() {
            full = join_segment(platform, full, segments[j])
          }
          return (full, Missing)
        } else {
          leaf = Other
        }
    }
  }
  (current, leaf)
}

///|
/// Safely read and parse the port manifest inside `repo_root`, refusing any symlink
/// along the manifest path or its parent segments inside `repo_root`.
async fn read_manifest_guarded(
  platform : @types.Platform,
  repo_root : String,
  manifest_path : @port.ManifestPath,
) -> @port.PortManifest raise PortReadError {
  let (full, kind) = guard_segments(
    platform,
    repo_root,
    manifest_path.segments(),
    inspect_path,
  )
  match kind {
    Missing => raise ManifestNotFound(full)
    Regular => ()
    Directory => raise ManifestReadError("\{full} is a directory")
    Other => raise ManifestReadError("\{full} is not a regular file")
    Link => raise Symlink(full)
  }
  let file = @fs.open(full, mode=ReadOnly) catch {
    @os_error.OSError(_) as error if error.is_ENOENT() =>
      raise ManifestNotFound(full)
    error => raise ManifestReadError("\{full}: \{error}")
  }
  defer file.close()
  let bytes = file.read_all().binary() catch {
      error => raise ManifestReadError("\{full}: \{error}")
    }
  let text = @utf8.decode(bytes) catch {
    _ => raise ManifestReadError("\{full}: invalid UTF-8")
  }
  @port.parse_manifest(text) catch {
    err => raise ManifestInvalid(err)
  }
}

///|
/// Inspect every required target capability spec (`openspec/specs/<target>/spec.md`)
/// inside `repo_root`, refusing symlinks on any segment.
async fn read_present_target_specs(
  platform : @types.Platform,
  repo_root : String,
  targets : ReadOnlyArray[@port.CapabilityId],
) -> ReadOnlyArray[@port.CapabilityId] raise PortReadError {
  let present : Array[@port.CapabilityId] = []
  for target in targets {
    let segments = ["openspec", "specs", ..target.segments(), "spec.md"]
    let (_, kind) = guard_segments(platform, repo_root, segments, inspect_path)
    if kind is Regular {
      present.push(target)
    }
  }
  ReadOnlyArray::from_array(present)
}

///|
/// Resolve `git` strictly from absolute `PATH` directories in `env` on `platform`
/// using `is_executable`. On Windows, accepts `git.exe` only.
async fn resolve_git(
  platform : @types.Platform,
  env : Map[String, String],
  is_executable : async (String) -> Bool noraise,
) -> String raise PortReadError {
  let program = @host.ProgramName("git") catch {
    err => raise GitNotStarted(err.message())
  }
  match @host.resolve_executable_with(platform, env, program, is_executable) {
    Some(found) => found.text()
    None => raise GitNotStarted("git was not found on PATH")
  }
}

///|
/// Build an isolated child environment for `--source` Git commands by stripping
/// repository-local `GIT_*` variables and setting `GIT_ATTR_NOSYSTEM=1` and
/// `GIT_CONFIG_NOSYSTEM=1`.
fn build_isolated_child_env(
  inherited : Map[String, String],
  local_names : ReadOnlyArray[String],
  host : @git_env.EnvHost,
) -> Map[String, String] {
  let filtered = @git_env.filter_git_local_env(inherited, local_names, host)
  @git_env.set_env_var(filtered, "GIT_ATTR_NOSYSTEM", "1", host)
  @git_env.set_env_var(filtered, "GIT_CONFIG_NOSYSTEM", "1", host)
  filtered
}

///|
/// Resolve `git` binary and build the stripped child environment once per `read_check`.
async fn PortReader::prepare_git(
  self : PortReader,
) -> (String, Map[String, String]) raise PortReadError {
  let inherited = match self.environment {
    Caller => @env.get_env_vars()
    Exactly(vars) => Map::from_iter(vars.iter())
  }
  let platform = @async.platform
  let git_bin = resolve_git(platform, inherited, path => {
    @host.is_executable_file(platform, path)
  })
  let (code, out, err) = @process.collect_output(
    git_bin,
    ["--no-replace-objects", "rev-parse", "--local-env-vars"],
    inherit_env=false,
    extra_env=inherited,
    no_console_window=true,
  ) catch {
    error => raise GitNotStarted("\{error}")
  }
  let out_text = @utf8.decode_lossy(out.binary())
  let local_names = match @git_env.parse_git_local_env_vars(code, out_text) {
    Ok(names) => names
    Err(msg) => {
      let err_text = @utf8.decode_lossy(err.binary()).trim().to_owned()
      raise GitFailed(if err_text.is_empty() { msg } else { err_text })
    }
  }
  let child_env = build_isolated_child_env(
    inherited,
    local_names,
    env_host_of(platform),
  )
  (git_bin, child_env)
}

///|
/// Run a Git command inside `cwd` with the isolated child environment.
/// Always prepends `--no-replace-objects` before `args`.
async fn run_git_raw(
  git_bin : String,
  child_env : Map[String, String],
  cwd : String,
  args : Array[String],
) -> (Int32, Bytes, String) raise PortReadError {
  let full_args = ["--no-replace-objects", ..args]
  let (code, out, err) = @process.collect_output(
    git_bin,
    full_args,
    inherit_env=false,
    extra_env=child_env,
    cwd~,
    no_console_window=true,
  ) catch {
    error => raise GitNotStarted("\{error}")
  }
  (code, out.binary(), @utf8.decode_lossy(err.binary()))
}

///|
/// Decode UTF-8 Git output or raise `UnreadableOutput`.
fn decode_git_utf8(
  args : Array[String],
  bytes : Bytes,
) -> String raise PortReadError {
  @utf8.decode(bytes) catch {
    _ =>
      raise UnreadableOutput("git \{args.join(" ")}: the output is not UTF-8")
  }
}

///|
/// Run a Git command requiring exit code 0 and UTF-8 stdout.
async fn run_git_ok(
  git_bin : String,
  child_env : Map[String, String],
  cwd : String,
  args : Array[String],
) -> String raise PortReadError {
  let (code, out, err) = run_git_raw(git_bin, child_env, cwd, args)
  guard code == 0 else {
    let trimmed = err.trim().to_owned()
    raise GitFailed(
      if trimmed.is_empty() {
        "git \{args.join(" ")} failed with exit code \{code}"
      } else {
        trimmed
      },
    )
  }
  decode_git_utf8(args, out)
}

///|
/// Deterministic Git `-c` overrides placed before `ls-tree` and `diff`.
let deterministic_git_config : ReadOnlyArray[String] = [
  "-c", "core.quotePath=false", "-c", "diff.renames=false", "-c", "diff.relative=false",
  "-c", "diff.ignoreSubmodules=none",
]

///|
/// List OpenSpec capabilities under `openspec/specs/` at `commit` in `source_dir`.
async fn list_capabilities_at(
  git_bin : String,
  child_env : Map[String, String],
  source_dir : String,
  commit : @port.CommitSha,
) -> ReadOnlyArray[@port.CapabilityId] raise PortReadError {
  let args : Array[String] = [
    ..deterministic_git_config,
    "ls-tree",
    "-r",
    "-z",
    "--name-only",
    commit.text(),
    "--",
    "openspec/specs",
  ]
  let raw = run_git_ok(git_bin, child_env, source_dir, args)
  @port.parse_ls_tree_capabilities_z(raw) catch {
    err =>
      raise UnreadableOutput(
        "source repository at commit \{commit.text()}: \{err.message()}",
      )
  }
}

///|
/// Execute `port status` offline (manifest + target specs only, no Git process).
pub async fn PortReader::read_status(
  self : PortReader,
  options : @port.PortStatusOptions,
) -> @port.PortReport raise PortReadError {
  ignore(self)
  let platform = @async.platform
  let repo_root = options.repo().text()
  let manifest = read_manifest_guarded(platform, repo_root, options.manifest())
  let present = read_present_target_specs(
    platform,
    repo_root,
    manifest.required_targets(),
  )
  @port.evaluate_status(
    repository=repo_root,
    manifest_path=options.manifest(),
    manifest~,
    present_target_specs=present,
  )
}

///|
/// Execute `port check` against `--repo` and `--source` (plus optional `--compare`).
pub async fn PortReader::read_check(
  self : PortReader,
  options : @port.PortCheckOptions,
) -> @port.PortReport raise PortReadError {
  let platform = @async.platform
  let repo_root = options.repo().text()
  let manifest = read_manifest_guarded(platform, repo_root, options.manifest())
  let present = read_present_target_specs(
    platform,
    repo_root,
    manifest.required_targets(),
  )

  let source_dir = options.source().text()
  let (git_bin, child_env) = self.prepare_git()

  // Verify `--source` is the root of a Git repository (`--show-prefix == ""`).
  let prefix = run_git_ok(git_bin, child_env, source_dir, [
    "rev-parse", "--show-prefix",
  ])
  guard prefix.trim().is_empty() else { raise SourceNotGitRoot(source_dir) }
  // Also refuse pointing `--source` directly at a non-bare `.git` metadata directory.
  let git_dir_flags = run_git_ok(git_bin, child_env, source_dir, [
    "rev-parse", "--is-inside-git-dir", "--is-bare-repository",
  ])
  let flag_lines = git_dir_flags
    .split("\n")
    .map(s => s.trim().to_owned())
    .filter(s => !s.is_empty())
    .collect()
  if flag_lines.length() >= 2 &&
    flag_lines[0] == "true" &&
    flag_lines[1] == "false" {
    raise SourceNotGitRoot(source_dir)
  }

  // Verify pinned commit exists as a commit object in `--source`.
  let pinned = manifest.source().commit()
  let (pin_code, _, _) = run_git_raw(git_bin, child_env, source_dir, [
    "rev-parse",
    "--verify",
    "--end-of-options",
    "\{pinned.text()}^{commit}",
  ])
  guard pin_code == 0 else { raise CommitNotFound(pinned.text()) }

  // Discover source capabilities at the pinned commit.
  let pinned_source_caps = list_capabilities_at(
    git_bin, child_env, source_dir, pinned,
  )

  // Optional `--compare` drift check.
  let compare_snapshot : @port.CompareSnapshot? = match options.compare() {
    None => None
    Some(compare_ref) => {
      let (cmp_code, resolved_raw, cmp_err) = run_git_raw(
        git_bin,
        child_env,
        source_dir,
        [
          "rev-parse",
          "--verify",
          "--end-of-options",
          "\{compare_ref.text()}^{commit}",
        ],
      )
      guard cmp_code == 0 else {
        let trimmed = cmp_err.trim().to_owned()
        let detail = if trimmed.is_empty() {
          "git rev-parse exited with code \{cmp_code}"
        } else {
          trimmed
        }
        raise GitFailed(
          "cannot resolve --compare '\{compare_ref.text()}': \{detail}",
        )
      }
      let resolved_text = @utf8.decode(resolved_raw) catch {
        _ =>
          raise UnreadableOutput(
            "git rev-parse output for --compare '\{compare_ref.text()}' is not UTF-8",
          )
      }
      let compare_commit = @port.CommitSha(resolved_text.trim().to_owned()) catch {
        err => raise UnreadableOutput(err.message())
      }
      // Enforce descendant ordering: pinned must be an ancestor of (or equal to) compare_commit.
      let (anc_code, _, anc_err) = run_git_raw(git_bin, child_env, source_dir, [
        "merge-base",
        "--is-ancestor",
        pinned.text(),
        compare_commit.text(),
      ])
      if anc_code == 1 {
        raise CompareNotDescendant(rev=compare_ref.text(), commit=pinned.text())
      }
      if anc_code != 0 {
        let trimmed = anc_err.trim().to_owned()
        raise GitFailed(
          if trimmed.is_empty() {
            "git merge-base --is-ancestor failed with exit code \{anc_code}"
          } else {
            trimmed
          },
        )
      }
      let info = @port.CompareInfo(
        rev=compare_ref,
        commit=compare_commit,
        pinned~,
      )
      if info.equals_pin() {
        Some(
          @port.CompareSnapshot(
            info~,
            compared_caps=ReadOnlyArray::from_array([]),
            changed_paths=ReadOnlyArray::from_array([]),
          ),
        )
      } else {
        let compared_caps = list_capabilities_at(
          git_bin, child_env, source_dir, compare_commit,
        )
        let diff_args : Array[String] = [
          ..deterministic_git_config,
          "diff",
          "--name-only",
          "--no-renames",
          "-z",
          pinned.text(),
          compare_commit.text(),
          "--",
          "openspec/specs",
        ]
        let diff_raw = run_git_ok(git_bin, child_env, source_dir, diff_args)
        let changed_paths = @port.parse_diff_paths_z(diff_raw)
        Some(@port.CompareSnapshot(info~, compared_caps~, changed_paths~))
      }
    }
  }

  @port.evaluate_check(
    repository=repo_root,
    manifest_path=options.manifest(),
    manifest~,
    present_target_specs=present,
    pinned_source_caps~,
    compare=compare_snapshot,
  )
}
