///|
/// Shared repository skills, factory bundle, OpenSpec schema, and
/// `.gitattributes` inspection, preview, apply, and repair operations used by
/// both `pkgs/server` (guided setup) and `apps/cli/shell` (`mission-control
/// doctor [--fix] [--force]`).

///|
/// The tool identity that `mission-control` records when writing managed locks.
pub fn mission_control_tool() -> @bundle.Tool {
  @bundle.Tool("moonrockz/mission-control", @contracts.version()) catch {
    error => abort("mission-control tool: \{error}")
  }
}

///|
/// Public OpenSpec extension tool matching `mission_control_tool()`.
fn mission_control_extension_tool() -> @extension.Tool {
  let t = mission_control_tool()
  @extension.Tool(t.module_name(), t.version()) catch {
    error => abort("mission-control extension tool: \{error}")
  }
}

///|
/// Whether a lock was written by an official Mission Control binary
/// (`moonrockz/mission-control` or `moonrockz/mission-control-tools`).
fn is_official_writer(writer : @bundle.Tool) -> Bool {
  writer.module_name() == "moonrockz/mission-control" ||
  writer.module_name() == "moonrockz/mission-control-tools"
}

///|
/// The kind of change a repository setup preview schedules for one path.
#derive(Eq, Debug)
pub(all) enum RepoFileChangeKind {
  Create
  Update
  Delete
}

///|
/// One planned file change in a repository setup preview.
#derive(Eq, Debug)
pub(all) struct RepoFileChange {
  path : String
  kind : RepoFileChangeKind
}

///|
/// Health of one managed bundle (`factory` or `openspec`) in a repository.
#derive(Eq, Debug)
pub(all) enum BundleHealth {
  /// No lock file and no interrupted `.next` staging file exist.
  NotInstalled
  /// Lock and all managed files agree with both the lock and the embedded bundle.
  Healthy(writer~ : String, version~ : String)
  /// Lock and all managed files agree on disk, but the embedded bundle has newer bytes or files.
  Outdated(recorded~ : String, expected~ : String)
  /// Older pre-profile factory lock omitting `"profile"` or with invalid profile cardinality.
  MissingProfile(String)
  /// No committed lock exists, but a `.next` staging lock file was left behind by an interrupted install.
  InterruptedInstall(String)
  /// Lock file is unreadable, malformed JSON, or unsupported.
  CorruptLock(String)
  /// One or more managed files are missing, have CRLF endings, drifted, or violate schema config.
  Broken(ReadOnlyArray[String])
  /// A symlink was encountered along a guarded path.
  SymlinkBlocked(String)
}

///|
/// Health of `.gitattributes` LF rules for installed managed bundles.
#derive(Eq, Debug)
pub(all) enum GitattributesHealth {
  /// No managed factory or OpenSpec lock is installed in this repository.
  NotRequired
  /// All required LF rules are satisfied.
  Healthy
  /// One or more required LF rules are missing or overridden.
  MissingRules(ReadOnlyArray[String])
  /// `<repo>/.gitattributes` is a symlink or unreadable directory.
  SymlinkBlocked(String)
}

///|
/// Read-only diagnostic summary of a repository's managed Mission Control setup.
#derive(Eq, Debug)
pub(all) struct RepoSetupDiagnostic {
  root : String
  factory : BundleHealth
  factory_agents : ReadOnlyArray[@factory_bundle.Agent]
  factory_profile : @factory_bundle.Profile?
  openspec : BundleHealth
  openspec_schema : @extension.SchemaName?
  gitattributes : GitattributesHealth
  has_crlf_drift : Bool
}

///|
/// User choices for previewing or applying repository skills and factory setup.
#derive(Eq, Debug)
pub(all) struct RepoSetupSelection {
  agents : ReadOnlyArray[@factory_bundle.Agent]
  profile : @factory_bundle.Profile
  openspec_schema : @extension.SchemaName?
  update_gitattributes : Bool
  run_openspec_init : Bool
}

///|
/// Read-only preview of a repository setup operation, bound by `digest`.
#derive(Eq, Debug)
pub(all) struct RepoSetupPreview {
  changes : ReadOnlyArray[RepoFileChange]
  refusals : ReadOnlyArray[String]
  notes : ReadOnlyArray[String]
  digest : String
}

///|
/// Result of applying a reviewed repository setup.
#derive(Eq, Debug)
pub(all) struct RepoSetupApplyResult {
  diagnostic : RepoSetupDiagnostic
  written_count : Int32
  deleted_count : Int32
  gitattributes_updated : Bool
  openspec_init_notice : String?
}

///|
/// Result of repairing a repository's broken managed setup (`doctor --fix`).
#derive(Eq, Debug)
pub(all) struct RepoSetupRepairResult {
  repaired_actions : ReadOnlyArray[String]
  refusals : ReadOnlyArray[String]
  local_edit_paths : ReadOnlyArray[String]
  diagnostic : RepoSetupDiagnostic
}

///|
/// Errors raised when applying a reviewed repository setup fails before writing.
pub suberror RepoSetupError {
  PreviewStale
  PreflightRefused(ReadOnlyArray[String])
  HostFailed(String)
}

///|
/// Format the error as a user-facing message.
pub fn RepoSetupError::message(self : RepoSetupError) -> String {
  match self {
    PreviewStale =>
      "Repository files changed after preview. Re-run preview before applying."
    PreflightRefused(reasons) => reasons.iter().join("; ")
    HostFailed(reason) => reason
  }
}

///|
/// Map selected factory agents to the OpenSpec CLI `--tools` list.
/// Always includes `agents` when at least one agent is selected.
pub fn openspec_init_tools(agents : ArrayView[@factory_bundle.Agent]) -> String {
  let names : Array[String] = ["agents"]
  for agent in @factory_bundle.Agent::all() {
    if !agents.contains(agent) {
      continue
    }
    let mapped : String? = match agent {
      Codex => Some("codex")
      Claude => Some("claude")
      GithubCopilot => Some("github-copilot")
      Cursor => Some("cursor")
      Grok => Some("grok")
      Gemini => Some("gemini")
      Opencode => Some("opencode")
      Antigravity | Muse => None
    }
    if mapped is Some(tool_name) && !names.contains(tool_name) {
      names.push(tool_name)
    }
  }
  names.join(",")
}

///|
/// Build `openspec init` arguments restricted to the user's selected agents.
pub fn init_arguments_for_agents(
  openspec : @extension.SupportedOpenSpec,
  agents : ArrayView[@factory_bundle.Agent],
) -> Array[String] {
  [
    "init",
    ..openspec.scope_arguments(),
    "--tools",
    openspec_init_tools(agents),
    "--profile",
    "core",
    "--no-animation",
  ]
}

///|
/// Server-safe optional `openspec init` runner: restricts `--tools` to the
/// selected agents, captures child stdout/stderr (never writing to server
/// stdio), and enforces a bounded timeout across both version probing and
/// `openspec init` execution. Returns `None` on success or a human-readable
/// non-fatal notice explaining how to run `openspec init` later.
pub async fn run_openspec_init_safe(
  root : String,
  agents : ArrayView[@factory_bundle.Agent],
  timeout_ms~ : Int32 = 30_000,
) -> String? noraise {
  run_openspec_init_safe_with(
    root,
    agents,
    timeout_ms~,
    probe=async fn() {
      let (bin, ver) = openspec_version_in_env(root, @env.get_env_vars())
      (bin.map(p => p.text()), ver)
    },
    exec=async fn(program, arguments) {
      isolated_init(async fn(_home, environment) {
        let (code, _, _) = @process.collect_output(
          program,
          arguments,
          cwd=root,
          extra_env=environment,
        )
        code
      })
    },
  )
}

///|
async fn run_openspec_init_safe_with(
  _root : String,
  agents : ArrayView[@factory_bundle.Agent],
  timeout_ms~ : Int32 = 30_000,
  probe~ : async () -> (String?, String?),
  exec~ : async (String, Array[String]) -> Unit,
) -> String? noraise {
  let run_result : Result[Unit, String] = try {
    @async.with_timeout(timeout_ms, async fn() {
      let (bin, version) = probe() catch { _ => (None, None) }
      match (bin, version) {
        (Some(program), Some(text)) => {
          let openspec = @extension.SupportedOpenSpec(text) catch {
            _ => raise OpenSpecVersion
          }
          let arguments = init_arguments_for_agents(openspec, agents)
          exec(program, arguments)
        }
        _ =>
          raise CannotInspect(
            "Skipped OpenSpec core skill generation: `openspec` CLI is not installed on PATH. Install OpenSpec (\{@extension.supported_openspec}) and run `openspec init` later if needed.",
          )
      }
    })
    Ok(())
  } catch {
    @async.TimeoutError =>
      Err(
        "Skipped OpenSpec core skill generation: `openspec init` timed out after \{timeout_ms / 1000}s. Run `openspec init` manually later.",
      )
    OpenSpecVersion =>
      Err(
        "Skipped OpenSpec core skill generation: found unsupported `openspec` version; requires \{@extension.supported_openspec}. Run `openspec init` manually later.",
      )
    SetupFailed(code) =>
      Err(
        "OpenSpec core skill generation exited with code \{code}; managed schema files and locks remain installed. Run `openspec init` manually to inspect details.",
      )
    CannotInspect(notice) => Err(notice)
    error =>
      Err(
        "Skipped OpenSpec core skill generation: \{error}. Managed schema files and locks remain installed.",
      )
  }
  match run_result {
    Ok(_) => None
    Err(notice) => Some(notice)
  }
}

///|
/// Inspect a repository's factory bundle, OpenSpec schema, and `.gitattributes`
/// health without writing any file or following any symlink.
pub async fn inspect_repo_setup(
  repository : @extension.RepositoryPath,
  tool~ : @bundle.Tool = mission_control_tool(),
) -> RepoSetupDiagnostic {
  inspect_repo_setup_with(@async.platform, repository, tool, inspect_path)
}

///|
async fn inspect_repo_setup_with(
  platform : @types.Platform,
  repository : @extension.RepositoryPath,
  tool : @bundle.Tool,
  inspect : async (String) -> PathKind,
) -> RepoSetupDiagnostic {
  let root = @fs.realpath(repository.text())
  let mut has_crlf_drift = false

  // 1. Inspect factory bundle.
  let factory_layout = @factory_bundle.layout()
  let factory_lock_path = factory_layout.path()
  let mut factory_agents : Array[@factory_bundle.Agent] = []
  let mut factory_profile : @factory_bundle.Profile? = None
  let factory : BundleHealth = try {
    let lock_bytes = read_guarded(platform, root, factory_lock_path, inspect)
    match lock_bytes {
      None => {
        let next_kind = guard_path(
          platform,
          root,
          factory_lock_path.next(),
          inspect,
        )
        match next_kind {
          Missing => NotInstalled
          _ =>
            InterruptedInstall(
              "Found leftover \{factory_lock_path.next().text()} without \{factory_lock_path.text()}; run `mission-control setup` to complete installation.",
            )
        }
      }
      Some(bytes) => {
        let lock_text = @utf8.decode_lossy(bytes)
        match @bundle.read_lock(factory_layout, Some(lock_text)) {
          NoLock => NotInstalled
          Unsupported(reason) =>
            CorruptLock(
              "Unsupported factory lock (\{reason.message()}); restore \{factory_lock_path.text()} from version control or re-run `mission-control setup`.",
            )
          Locked(lock) =>
            if lock.name() != Factory {
              CorruptLock(
                "Factory lock names unexpected bundle \{lock.name().text()}.",
              )
            } else if lock.unknown().get(0) is Some(choice) {
              CorruptLock(
                @factory_bundle.refusal_message(UnknownSelection(choice), tool),
              )
            } else {
              factory_agents = @factory_bundle.agents_of(lock.selection())
              let profile_values = lock.selection().get("profile")
              let profile_opt = @factory_bundle.profile_of(lock.selection())
              factory_profile = profile_opt
              // Read all locked files through the guard.
              let files : Map[@bundle.ManagedPath, Bytes?] = Map([])
              for
                path in @bundle.check_reads(
                  layout=factory_layout,
                  bundle=@factory_bundle.factory_bundle,
                  expected=Factory,
                  lock=Some(lock_text),
                  level=SnapshotLevel,
                ) {
                files.set(path, read_guarded(platform, root, path, inspect))
              }
              let snapshot_problems = @bundle.check(
                layout=factory_layout,
                bundle=@factory_bundle.factory_bundle,
                expected=Factory,
                lock=Some(lock_text),
                file=path => files.get(path).unwrap_or(None),
                level=SnapshotLevel,
              )
              for p in snapshot_problems {
                if p is LineEndings(_) {
                  has_crlf_drift = true
                }
              }
              if !snapshot_problems.is_empty() {
                Broken(
                  ReadOnlyArray::from_array(
                    snapshot_problems.map(@factory_bundle.problem_message),
                  ),
                )
              } else if profile_values is None ||
                profile_opt is None ||
                (profile_values is Some(vals) && vals.length() != 1) {
                MissingProfile(
                  "Factory lock omits a valid language profile; run `mission-control setup` or `mission-control-tools factory install --profile <profile>`.",
                )
              } else {
                // Snapshot digests match on disk; compare file set and bytes
                // against the embedded bundle for this selection.
                let embedded = @factory_bundle.factory_bundle(lock.selection())
                let wanted = embedded.files().map(f => f.path())
                let have = lock.files().map(entry => entry.0)
                wanted.sort()
                have.sort()
                let mut matches_embedded = wanted == have
                if matches_embedded {
                  for f in embedded.files() {
                    if files.get(f.path()).unwrap_or(None) != Some(f.content()) {
                      matches_embedded = false
                      break
                    }
                  }
                }
                match lock.writer() {
                  WrittenBy(recorded) =>
                    if matches_embedded && is_official_writer(recorded) {
                      Healthy(
                        writer=recorded.name(),
                        version=recorded.version().to_string(),
                      )
                    } else if recorded == tool {
                      // Same tool + version but relocked or file set differs.
                      let bundle_problems = @bundle.check(
                        layout=factory_layout,
                        bundle=@factory_bundle.factory_bundle,
                        expected=Factory,
                        lock=Some(lock_text),
                        file=path => files.get(path).unwrap_or(None),
                        level=BundleLevel(tool),
                      )
                      if bundle_problems.is_empty() {
                        Healthy(
                          writer=recorded.name(),
                          version=recorded.version().to_string(),
                        )
                      } else {
                        Broken(
                          ReadOnlyArray::from_array(
                            bundle_problems.map(@factory_bundle.problem_message),
                          ),
                        )
                      }
                    } else {
                      Outdated(
                        recorded="\{recorded.name()} \{recorded.version()}",
                        expected="\{tool.name()} \{tool.version()}",
                      )
                    }
                  Script =>
                    CorruptLock(
                      "Factory lock uses an unsupported legacy script format.",
                    )
                }
              }
            }
        }
      }
    }
  } catch {
    Symlink(path) => SymlinkBlocked("Refusing symlink path: \{path}")
    error => CorruptLock("\{error}")
  }

  // 2. Inspect OpenSpec extension bundle.
  let os_layout = @bundle.openspec_layout()
  let os_lock_path = os_layout.path()
  let config_path = fixed(@extension.config_path)
  let mut openspec_schema : @extension.SchemaName? = None
  let openspec : BundleHealth = try {
    let lock_bytes = read_guarded(platform, root, os_lock_path, inspect)
    match lock_bytes {
      None => {
        let next_kind = guard_path(platform, root, os_lock_path.next(), inspect)
        match next_kind {
          Missing => NotInstalled
          _ =>
            InterruptedInstall(
              "Found leftover \{os_lock_path.next().text()} without \{os_lock_path.text()}; run `mission-control setup` to complete installation.",
            )
        }
      }
      Some(bytes) => {
        let lock_text = @utf8.decode_lossy(bytes)
        let config_text = read_guarded(platform, root, config_path, inspect).map(b => {
            @utf8.decode_lossy(b)
          },
        )
        match @bundle.read_lock(os_layout, Some(lock_text)) {
          NoLock => NotInstalled
          Unsupported(reason) =>
            CorruptLock(
              "Unsupported OpenSpec lock (\{reason.message()}); restore \{os_lock_path.text()} from version control or re-run `mission-control setup`.",
            )
          Locked(lock) => {
            let schema_opt : @extension.SchemaName? = match lock.name() {
              HtmlDesign => Some(HtmlDesign)
              MoonrockzDesign => Some(MoonrockzDesign)
              Factory => None
            }
            match schema_opt {
              None =>
                CorruptLock(
                  "OpenSpec lock names unexpected bundle \{lock.name().text()}.",
                )
              Some(schema) => {
                openspec_schema = Some(schema)
                let schema_bundle = @extension.schema_bundle(schema)
                let files : Map[@bundle.ManagedPath, Bytes?] = Map([])
                let to_read = @bundle.check_reads(
                  layout=os_layout,
                  bundle=_ => schema_bundle,
                  expected=schema_bundle.name(),
                  lock=Some(lock_text),
                  level=SnapshotLevel,
                )
                for path in to_read {
                  files.set(path, read_guarded(platform, root, path, inspect))
                }
                let snap_problems = @extension.check_schema(
                  schema,
                  lock=Some(lock_text),
                  config=config_text,
                  file=path => files.get(path).unwrap_or(None),
                  level=SnapshotLevel,
                )
                for p in snap_problems {
                  if p is Found(LineEndings(_)) {
                    has_crlf_drift = true
                  }
                }
                if !snap_problems.is_empty() {
                  Broken(
                    ReadOnlyArray::from_array(
                      snap_problems.map(p => p.message()),
                    ),
                  )
                } else {
                  let wanted = schema_bundle.files().map(f => f.path())
                  let have = lock.files().map(entry => entry.0)
                  wanted.sort()
                  have.sort()
                  let mut matches_embedded = wanted == have
                  if matches_embedded {
                    for f in schema_bundle.files() {
                      if files.get(f.path()).unwrap_or(None) !=
                        Some(f.content()) {
                        matches_embedded = false
                        break
                      }
                    }
                  }
                  match lock.writer() {
                    WrittenBy(recorded) =>
                      if matches_embedded && is_official_writer(recorded) {
                        Healthy(
                          writer=recorded.name(),
                          version=recorded.version().to_string(),
                        )
                      } else if recorded == tool {
                        let bundle_problems = @extension.check_schema(
                          schema,
                          lock=Some(lock_text),
                          config=config_text,
                          file=path => files.get(path).unwrap_or(None),
                          level=BundleLevel(tool),
                        )
                        if bundle_problems.is_empty() {
                          Healthy(
                            writer=recorded.name(),
                            version=recorded.version().to_string(),
                          )
                        } else {
                          Broken(
                            ReadOnlyArray::from_array(
                              bundle_problems.map(p => p.message()),
                            ),
                          )
                        }
                      } else {
                        Outdated(
                          recorded="\{recorded.name()} \{recorded.version()}",
                          expected="\{tool.name()} \{tool.version()}",
                        )
                      }
                    Script =>
                      Outdated(
                        recorded="moonrockz/openspec-ext (legacy script)",
                        expected="\{tool.name()} \{tool.version()}",
                      )
                  }
                }
              }
            }
          }
        }
      }
    }
  } catch {
    Symlink(path) => SymlinkBlocked("Refusing symlink path: \{path}")
    error => CorruptLock("\{error}")
  }

  // 3. Inspect `.gitattributes` LF rules when any managed bundle is locked.
  let has_factory_lock = !(factory is NotInstalled) &&
    !(factory is InterruptedInstall(_)) &&
    !(factory is CorruptLock(_)) &&
    !(factory is SymlinkBlocked(_))
  let has_openspec_lock = openspec_schema is Some(_)
  let gitattributes : GitattributesHealth = if !has_factory_lock &&
    !has_openspec_lock {
    NotRequired
  } else {
    let required = @factory_bundle.required_lf_rules(
      factory_agents,
      openspec_schema~,
      include_factory=has_factory_lock,
    )
    try {
      let existing = read_gitattributes_guarded(platform, root, inspect)
      let missing = @factory_bundle.missing_lf_rules(existing, required)
      if missing.is_empty() {
        Healthy
      } else {
        MissingRules(ReadOnlyArray::from_array(missing.map(r => r.line())))
      }
    } catch {
      Symlink(path) => SymlinkBlocked("Refusing symlink path: \{path}")
      error => SymlinkBlocked("\{error}")
    }
  }

  {
    root,
    factory,
    factory_agents: ReadOnlyArray::from_array(factory_agents),
    factory_profile,
    openspec,
    openspec_schema,
    gitattributes,
    has_crlf_drift,
  }
}

///|
/// Verify every segment of a directory path is `Missing` or `Directory`
/// (refusing symlinks and regular files that would block directory creation).
async fn preflight_dir_path(
  platform : @types.Platform,
  root : String,
  path : @bundle.ManagedPath,
  inspect : async (String) -> PathKind,
) -> Unit {
  let mut current = root
  for segment in path.segments() {
    current = join_segment(platform, current, segment)
    match inspect(current) {
      Missing => return
      Directory => ()
      Link => raise Symlink(current)
      NonDirectory =>
        raise CannotInspect("expected directory at \{current}, found file")
    }
  }
}

///|
/// Verify every parent directory of a planned file write is `Missing` or
/// `Directory` and that the destination itself is not a symlink or directory.
async fn preflight_write_path(
  platform : @types.Platform,
  root : String,
  path : @bundle.ManagedPath,
  inspect : async (String) -> PathKind,
) -> Unit {
  if parent_managed(path) is Some(parent) {
    preflight_dir_path(platform, root, parent, inspect)
  }
  match guard_path(platform, root, path, inspect) {
    Directory =>
      raise CannotInspect(
        "expected file at \{join_managed(platform, root, path)}, found directory",
      )
    Missing | NonDirectory => ()
  }
}

///|
/// Format a bundle refusal for factory or OpenSpec previews.
fn format_factory_refusal(
  refusal : @bundle.Refusal,
  tool : @bundle.Tool,
) -> String {
  @factory_bundle.refusal_message(refusal, tool)
}

///|
/// Compute a deterministic SHA-256 preview digest over the exact planned writes,
/// deletes, lock texts, `.gitattributes` output, and `run_openspec_init` flag.
fn compute_preview_digest(
  changes : Array[RepoFileChange],
  parts : Array[String],
  run_openspec_init : Bool,
) -> String {
  let buf = StringBuilder()
  buf.write_string("v1\n")
  buf.write_string(if run_openspec_init { "init:1\n" } else { "init:0\n" })
  for change in changes {
    let tag = match change.kind {
      Create => "+"
      Update => "~"
      Delete => "-"
    }
    buf.write_string("\{tag}\{change.path}\n")
  }
  for part in parts {
    buf.write_string("---\n")
    buf.write_string(part)
    buf.write_string("\n")
  }
  @bundle.Digest::of(@utf8.encode(buf.to_string())).text()
}

///|
/// Compute a read-only, digest-bound preview of installing the selected factory
/// bundle, optional OpenSpec schema, and `.gitattributes` LF rules into
/// `repository`. Never writes any file.
pub async fn preview_repo_setup(
  repository : @extension.RepositoryPath,
  selection : RepoSetupSelection,
  tool~ : @bundle.Tool = mission_control_tool(),
) -> RepoSetupPreview {
  preview_repo_setup_with(
    @async.platform, repository, selection, tool, inspect_path,
  )
}

///|
async fn preview_repo_setup_with(
  platform : @types.Platform,
  repository : @extension.RepositoryPath,
  selection : RepoSetupSelection,
  tool : @bundle.Tool,
  inspect : async (String) -> PathKind,
) -> RepoSetupPreview {
  let changes : Array[RepoFileChange] = []
  let refusals : Array[String] = []
  let notes : Array[String] = []
  let digest_parts : Array[String] = []

  if selection.agents.is_empty() {
    refusals.push("Select at least one agent tool before installing skills.")
    return {
      changes: ReadOnlyArray::from_array(changes),
      refusals: ReadOnlyArray::from_array(refusals),
      notes: ReadOnlyArray::from_array(notes),
      digest: "",
    }
  }

  let root = @fs.realpath(repository.text()) catch {
    error => {
      refusals.push("Cannot inspect repository: \{error}")
      return {
        changes: ReadOnlyArray::from_array(changes),
        refusals: ReadOnlyArray::from_array(refusals),
        notes: ReadOnlyArray::from_array(notes),
        digest: "",
      }
    }
  }

  // 1. Preflight factory bundle (Strict policy).
  let factory_layout = @factory_bundle.layout()
  let factory_lock_path = factory_layout.path()
  let factory_sel = @factory_bundle.selection(
    selection.agents,
    selection.profile,
  )
  let factory_bundle = @factory_bundle.factory_bundle(factory_sel)
  try {
    let _ = guard_path(platform, root, factory_lock_path, inspect)
    let _ = guard_path(platform, root, factory_lock_path.next(), inspect)
    let lock_bytes = read_guarded(platform, root, factory_lock_path, inspect)
    let lock_text = lock_bytes.map(b => @utf8.decode_lossy(b))
    let previous = @bundle.read_lock(factory_layout, lock_text)
    if previous is Unsupported(reason) {
      refusals.push(format_factory_refusal(UnsupportedLock(reason), tool))
    } else if @bundle.lock_refusal(factory_bundle, previous) is Some(refusal) {
      refusals.push(format_factory_refusal(refusal, tool))
    } else {
      let target = @bundle.LockTarget(
        factory_layout, factory_bundle, factory_sel,
      )
      let current : Map[@bundle.ManagedPath, Bytes?] = Map([])
      for path in @bundle.install_reads(factory_bundle, previous) {
        current.set(path, read_guarded(platform, root, path, inspect))
      }
      let plan = @bundle.plan_install(
        target~,
        tool~,
        previous~,
        current=p => current.get(p).unwrap_or(None),
        policy=Strict,
      )
      for file in plan.writes() {
        preflight_write_path(platform, root, file.path(), inspect)
        let kind : RepoFileChangeKind = if current
          .get(file.path())
          .unwrap_or(None)
          is None {
          Create
        } else {
          Update
        }
        changes.push({ path: file.path().text(), kind, })
        digest_parts.push(
          "f:\{file.path().text()}:\{@bundle.Digest::of(file.content()).text()}",
        )
      }
      for del in plan.deletes() {
        changes.push({ path: del.text(), kind: Delete, })
        digest_parts.push("d:\{del.text()}")
      }
      if lock_text != Some(plan.lock()) {
        preflight_write_path(platform, root, factory_lock_path, inspect)
        changes.push({
          path: factory_lock_path.text(),
          kind: if lock_text is None {
            Create
          } else {
            Update
          },
        })
      }
      digest_parts.push(
        "fl:\{@bundle.Digest::of(@utf8.encode(plan.lock())).text()}",
      )
    }
  } catch {
    @bundle.LocalEdit(p) =>
      refusals.push(format_factory_refusal(LocalEdit(p), tool))
    @bundle.LineEndings(p) =>
      refusals.push(format_factory_refusal(LineEndings(p), tool))
    @bundle.EditedRetired(p) =>
      refusals.push(format_factory_refusal(EditedRetired(p), tool))
    @bundle.UnknownLockedPath(p) =>
      refusals.push(format_factory_refusal(UnknownLockedPath(p), tool))
    @bundle.UnsupportedLock(e) =>
      refusals.push(format_factory_refusal(UnsupportedLock(e), tool))
    @bundle.UnknownSelection(c) =>
      refusals.push(format_factory_refusal(UnknownSelection(c), tool))
    @bundle.SchemaChange(locked~, selected~) =>
      refusals.push(
        format_factory_refusal(SchemaChange(locked~, selected~), tool),
      )
    @bundle.FirstInstallNeedsAgents =>
      refusals.push(format_factory_refusal(FirstInstallNeedsAgents, tool))
    Symlink(path) => refusals.push("Refusing symlink destination: \{path}")
    error => refusals.push("\{error}")
  }

  // 2. Preflight optional OpenSpec schema (Strict policy).
  if selection.openspec_schema is Some(schema) {
    let os_layout = @bundle.openspec_layout()
    let os_lock_path = os_layout.path()
    let config_path = fixed(@extension.config_path)
    let schema_bundle = @extension.schema_bundle(schema)
    try {
      let _ = guard_path(platform, root, os_lock_path, inspect)
      let _ = guard_path(platform, root, os_lock_path.next(), inspect)
      let _ = guard_path(platform, root, config_path, inspect)
      for dir in openspec_dirs() {
        preflight_dir_path(platform, root, dir, inspect)
      }
      let lock_bytes = read_guarded(platform, root, os_lock_path, inspect)
      let lock_text = lock_bytes.map(b => @utf8.decode_lossy(b))
      let previous = @bundle.read_lock(os_layout, lock_text)
      if previous is Unsupported(reason) {
        refusals.push(
          @extension.schema_refusal_message(UnsupportedLock(reason), tool),
        )
      } else if @bundle.lock_refusal(schema_bundle, previous) is Some(refusal) {
        refusals.push(@extension.schema_refusal_message(refusal, tool))
      } else {
        let config_bytes = read_guarded(platform, root, config_path, inspect)
        let config_source = config_bytes.map(b => @utf8.decode_lossy(b))
        let new_config = match config_source {
          Some(text) => @extension.configure_schema(text, schema)
          None => @extension.schema_config(schema)
        }
        let target = @bundle.LockTarget(
          os_layout,
          schema_bundle,
          @bundle.Selection::empty(),
        )
        let current : Map[@bundle.ManagedPath, Bytes?] = Map([])
        for path in @bundle.install_reads(schema_bundle, previous) {
          current.set(path, read_guarded(platform, root, path, inspect))
        }
        let plan = @bundle.plan_install(
          target~,
          tool~,
          previous~,
          current=p => current.get(p).unwrap_or(None),
          policy=Strict,
        )
        for file in plan.writes() {
          preflight_write_path(platform, root, file.path(), inspect)
          let kind : RepoFileChangeKind = if current
            .get(file.path())
            .unwrap_or(None)
            is None {
            Create
          } else {
            Update
          }
          changes.push({ path: file.path().text(), kind, })
          digest_parts.push(
            "o:\{file.path().text()}:\{@bundle.Digest::of(file.content()).text()}",
          )
        }
        for del in plan.deletes() {
          changes.push({ path: del.text(), kind: Delete, })
          digest_parts.push("od:\{del.text()}")
        }
        let new_config_bytes = @utf8.encode(new_config)
        if config_bytes != Some(new_config_bytes) {
          preflight_write_path(platform, root, config_path, inspect)
          changes.push({
            path: config_path.text(),
            kind: if config_bytes is None {
              Create
            } else {
              Update
            },
          })
        }
        digest_parts.push("oc:\{@bundle.Digest::of(new_config_bytes).text()}")
        if lock_text != Some(plan.lock()) {
          preflight_write_path(platform, root, os_lock_path, inspect)
          changes.push({
            path: os_lock_path.text(),
            kind: if lock_text is None {
              Create
            } else {
              Update
            },
          })
        }
        digest_parts.push(
          "ol:\{@bundle.Digest::of(@utf8.encode(plan.lock())).text()}",
        )
        if selection.run_openspec_init {
          notes.push(
            "Will run `openspec init --tools \{openspec_init_tools(selection.agents)} --profile core` if a supported OpenSpec CLI is available.",
          )
        }
      }
    } catch {
      @bundle.LocalEdit(p) =>
        refusals.push(@extension.schema_refusal_message(LocalEdit(p), tool))
      @bundle.LineEndings(p) =>
        refusals.push(@extension.schema_refusal_message(LineEndings(p), tool))
      @bundle.EditedRetired(p) =>
        refusals.push(@extension.schema_refusal_message(EditedRetired(p), tool))
      @bundle.UnknownLockedPath(p) =>
        refusals.push(
          @extension.schema_refusal_message(UnknownLockedPath(p), tool),
        )
      @bundle.UnsupportedLock(e) =>
        refusals.push(
          @extension.schema_refusal_message(UnsupportedLock(e), tool),
        )
      @bundle.UnknownSelection(c) =>
        refusals.push(
          @extension.schema_refusal_message(UnknownSelection(c), tool),
        )
      @bundle.SchemaChange(locked~, selected~) =>
        refusals.push(
          @extension.schema_refusal_message(
            SchemaChange(locked~, selected~),
            tool,
          ),
        )
      @bundle.FirstInstallNeedsAgents =>
        refusals.push(
          @extension.schema_refusal_message(FirstInstallNeedsAgents, tool),
        )
      Symlink(path) => refusals.push("Refusing symlink destination: \{path}")
      error => refusals.push("\{error}")
    }
  }

  // 3. Preflight `.gitattributes` LF rules (using dedicated symlink-guarded helper).
  if selection.update_gitattributes {
    let required = @factory_bundle.required_lf_rules(
      selection.agents,
      openspec_schema=selection.openspec_schema,
      include_factory=true,
    )
    try {
      let existing = read_gitattributes_guarded(platform, root, inspect)
      match @factory_bundle.merge_lf_rules(existing, required) {
        None =>
          digest_parts.push(
            "ga:keep:\{existing.map(t => @bundle.Digest::of(@utf8.encode(t)).text()).unwrap_or("")}",
          )
        Some(updated) => {
          changes.push({
            path: gitattributes_filename,
            kind: if existing is None {
              Create
            } else {
              Update
            },
          })
          digest_parts.push(
            "ga:write:\{@bundle.Digest::of(@utf8.encode(updated)).text()}",
          )
        }
      }
    } catch {
      Symlink(path) => refusals.push("Refusing symlink destination: \{path}")
      error => refusals.push("\{error}")
    }
  }

  changes.sort_by((a, b) => Compare::compare(a.path, b.path))
  let digest = if refusals.is_empty() {
    compute_preview_digest(changes, digest_parts, selection.run_openspec_init)
  } else {
    ""
  }
  {
    changes: ReadOnlyArray::from_array(changes),
    refusals: ReadOnlyArray::from_array(refusals),
    notes: ReadOnlyArray::from_array(notes),
    digest,
  }
}

///|
/// Apply a reviewed repository setup after re-running full preflight across
/// factory bundle, optional OpenSpec schema, and `.gitattributes`, verifying
/// that no refusal exists and that the recomputed preview digest matches
/// `expected_digest` before any file is written.
pub async fn apply_repo_setup(
  repository : @extension.RepositoryPath,
  selection : RepoSetupSelection,
  expected_digest : String,
  tool~ : @bundle.Tool = mission_control_tool(),
) -> RepoSetupApplyResult raise RepoSetupError {
  apply_repo_setup_with(
    @async.platform,
    repository,
    selection,
    expected_digest,
    tool,
    inspect_path,
    (root, agents) => run_openspec_init_safe(root, agents),
  )
}

///|
async fn apply_repo_setup_with(
  platform : @types.Platform,
  repository : @extension.RepositoryPath,
  selection : RepoSetupSelection,
  expected_digest : String,
  tool : @bundle.Tool,
  inspect : async (String) -> PathKind,
  openspec_init : async (String, ArrayView[@factory_bundle.Agent]) -> String? noraise,
) -> RepoSetupApplyResult raise RepoSetupError {
  let preview = preview_repo_setup_with(
    platform, repository, selection, tool, inspect,
  ) catch {
    error => raise HostFailed("\{error}")
  }
  guard preview.refusals.is_empty() else {
    raise PreflightRefused(preview.refusals)
  }
  guard !expected_digest.is_empty() && preview.digest == expected_digest else {
    raise PreviewStale
  }
  let factory_sel = @factory_bundle.selection(
    selection.agents,
    selection.profile,
  )
  let factory_bundle = @factory_bundle.factory_bundle(factory_sel)
  try {
    let _ = install_bundle_with(
      platform,
      repository,
      @factory_bundle.layout(),
      tool,
      reads=[],
      dirs=[],
      policy=Strict,
      choose=(_, _) => Choice(factory_bundle, selection=factory_sel),
      inspect,
    )
  } catch {
    error => raise HostFailed("\{error}")
  }
  if selection.openspec_schema is Some(schema) {
    let ext_tool = @extension.Tool(tool.module_name(), tool.version()) catch {
      _ => mission_control_extension_tool()
    }
    try {
      let _ = install_schema_with(
        platform,
        repository,
        ext_tool,
        Some(schema),
        inspect,
        policy=Strict,
      )
    } catch {
      error => raise HostFailed("\{error}")
    }
  }
  let root = @fs.realpath(repository.text()) catch {
    error => raise HostFailed("\{error}")
  }
  let mut gitattributes_updated = false
  if selection.update_gitattributes {
    let required = @factory_bundle.required_lf_rules(
      selection.agents,
      openspec_schema=selection.openspec_schema,
      include_factory=true,
    )
    try {
      let existing = read_gitattributes_guarded(platform, root, inspect)
      if @factory_bundle.merge_lf_rules(existing, required) is Some(updated) {
        write_gitattributes_guarded(
          platform,
          root,
          @utf8.encode(updated),
          inspect,
        )
        gitattributes_updated = true
      }
    } catch {
      error => raise HostFailed("\{error}")
    }
  }
  let openspec_init_notice = if selection.run_openspec_init &&
    selection.openspec_schema is Some(_) {
    openspec_init(root, selection.agents)
  } else {
    None
  }
  let mut written_count = 0
  let mut deleted_count = 0
  for change in preview.changes {
    match change.kind {
      Create | Update => written_count += 1
      Delete => deleted_count += 1
    }
  }
  let diagnostic = inspect_repo_setup_with(platform, repository, tool, inspect) catch {
    error => raise HostFailed("\{error}")
  }
  {
    diagnostic,
    written_count,
    deleted_count,
    gitattributes_updated,
    openspec_init_notice,
  }
}

///|
/// Repair broken managed repository setup according to `policy` (`SafeRepair`
/// by default for `doctor --fix`, or `ForceRepair` when `--force` is passed).
/// Never creates locks in uninitialized repositories and never guesses a
/// selection for corrupt or pre-profile locks.
pub async fn repair_repo_setup(
  repository : @extension.RepositoryPath,
  policy : @bundle.InstallPolicy,
  tool~ : @bundle.Tool = mission_control_tool(),
) -> RepoSetupRepairResult {
  repair_repo_setup_with(
    @async.platform, repository, policy, tool, inspect_path,
  )
}

///|
async fn repair_repo_setup_with(
  platform : @types.Platform,
  repository : @extension.RepositoryPath,
  policy : @bundle.InstallPolicy,
  tool : @bundle.Tool,
  inspect : async (String) -> PathKind,
) -> RepoSetupRepairResult {
  let repaired_actions : Array[String] = []
  let refusals : Array[String] = []
  let local_edit_paths : Array[String] = []

  let before = inspect_repo_setup_with(platform, repository, tool, inspect)

  // 1. Repair factory bundle when locked and repairable.
  match before.factory {
    NotInstalled | Healthy(..) => ()
    MissingProfile(msg)
    | InterruptedInstall(msg)
    | CorruptLock(msg)
    | SymlinkBlocked(msg) => refusals.push(msg)
    Outdated(..) | Broken(_) =>
      match before.factory_profile {
        None =>
          refusals.push(
            "Factory lock omits a valid language profile; run `mission-control setup` or `mission-control-tools factory install --profile <profile>`.",
          )
        Some(profile) => {
          let sel = @factory_bundle.selection(before.factory_agents, profile)
          let bundle = @factory_bundle.factory_bundle(sel)
          try {
            let _ = install_bundle_with(
              platform,
              repository,
              @factory_bundle.layout(),
              tool,
              reads=[],
              dirs=[],
              policy~,
              choose=(_, _) => Choice(bundle, selection=sel),
              inspect,
            )
            repaired_actions.push(
              "Repaired factory bundle (.config/factory.lock.json)",
            )
          } catch {
            Refused(LocalEdit(p), _) => {
              local_edit_paths.push(p.text())
              refusals.push(
                "Refused to overwrite locally edited managed file: \{p.text()} (move it aside or re-run with `mission-control doctor --fix --force`).",
              )
            }
            Refused(EditedRetired(p), _) => {
              local_edit_paths.push(p.text())
              refusals.push(
                "Refused to delete locally edited retired file: \{p.text()} (review and remove it or re-run with `mission-control doctor --fix --force`).",
              )
            }
            Refused(other, t) =>
              refusals.push(@factory_bundle.refusal_message(other, t))
            Symlink(path) => refusals.push("Refusing symlink path: \{path}")
            error => refusals.push("Factory repair failed: \{error}")
          }
        }
      }
  }

  // 2. Repair OpenSpec schema bundle when locked and repairable.
  match before.openspec {
    NotInstalled | Healthy(..) => ()
    MissingProfile(msg)
    | InterruptedInstall(msg)
    | CorruptLock(msg)
    | SymlinkBlocked(msg) => refusals.push(msg)
    Outdated(..) | Broken(_) =>
      if before.openspec_schema is Some(schema) {
        let ext_tool = @extension.Tool(tool.module_name(), tool.version()) catch {
          _ => mission_control_extension_tool()
        }
        try {
          let _ = install_schema_with(
            platform,
            repository,
            ext_tool,
            Some(schema),
            inspect,
            policy~,
          )
          repaired_actions.push(
            "Repaired OpenSpec schema \{schema.text()} (openspec/extensions.lock.json)",
          )
        } catch {
          Refused(LocalEdit(p), _) => {
            local_edit_paths.push(p.text())
            refusals.push(
              "Refused to overwrite locally edited managed file: \{p.text()} (move it aside or re-run with `mission-control doctor --fix --force`).",
            )
          }
          Refused(EditedRetired(p), _) => {
            local_edit_paths.push(p.text())
            refusals.push(
              "Refused to delete locally edited retired file: \{p.text()} (review and remove it or re-run with `mission-control doctor --fix --force`).",
            )
          }
          Refused(other, t) =>
            refusals.push(@extension.schema_refusal_message(other, t))
          Symlink(path) => refusals.push("Refusing symlink path: \{path}")
          error => refusals.push("OpenSpec repair failed: \{error}")
        }
      }
  }

  // 3. Repair missing `.gitattributes` LF rules when installed bundles need them.
  match before.gitattributes {
    NotRequired | Healthy => ()
    SymlinkBlocked(msg) => refusals.push(msg)
    MissingRules(_) => {
      let has_factory_lock = !(before.factory is NotInstalled) &&
        !(before.factory is InterruptedInstall(_)) &&
        !(before.factory is CorruptLock(_)) &&
        !(before.factory is SymlinkBlocked(_))
      let required = @factory_bundle.required_lf_rules(
        before.factory_agents,
        openspec_schema=before.openspec_schema,
        include_factory=has_factory_lock,
      )
      try {
        let existing = read_gitattributes_guarded(
          platform,
          before.root,
          inspect,
        )
        if @factory_bundle.merge_lf_rules(existing, required) is Some(updated) {
          write_gitattributes_guarded(
            platform,
            before.root,
            @utf8.encode(updated),
            inspect,
          )
          repaired_actions.push(
            "Updated .gitattributes with missing LF rules for managed paths",
          )
        }
      } catch {
        Symlink(path) => refusals.push("Refusing symlink path: \{path}")
        error => refusals.push(".gitattributes repair failed: \{error}")
      }
    }
  }

  let diagnostic = inspect_repo_setup_with(platform, repository, tool, inspect)
  {
    repaired_actions: ReadOnlyArray::from_array(repaired_actions),
    refusals: ReadOnlyArray::from_array(refusals),
    local_edit_paths: ReadOnlyArray::from_array(local_edit_paths),
    diagnostic,
  }
}
