///|
/// Why an install, a check or a setup stopped. Each case gives its own message.
pub suberror InstallError {
  Symlink(String)
  LocalEdit(@extension.BundleFile)
  EditedRetired(@extension.RetiredFile)
  UnsupportedLock(@extension.LockError)
  OpenSpecVersion
  SetupFailed(Int32)
  CheckFailed(Array[@extension.Problem])
  /// A managed html-design file differs from the bundle or its recorded digest only by CRLF in
  /// place of LF.
  LineEndings(@extension.BundleFile)
  /// The kind of a guarded path cannot be read for a reason other than that it does not exist:
  /// the path, `: ` and the reason.
  CannotInspect(String)
  /// The install engine refused an install. The message is the OpenSpec text; the factory
  /// commands give their own text.
  Refused(@bundle.Refusal, @bundle.Tool)
  /// The snapshot check of a schema before setup found problems.
  SchemaCheckFailed(Array[@extension.SchemaProblem])
}

///|
/// The message of the error, as the CLI prints it.
pub fn InstallError::message(self : InstallError) -> String {
  match self {
    Symlink(path) => "Refusing symlink destination: \{path}"
    LocalEdit(file) =>
      "Local or unmanaged file: \{file.path()}. Review and move it aside before installing."
    EditedRetired(file) =>
      "Edited retired file: \{file.path()}. Review it and remove it before installing."
    UnsupportedLock(reason) =>
      "Unsupported extension lock (\{reason.message()}); restore it from version control"
    OpenSpecVersion =>
      "Setup requires OpenSpec \{@extension.supported_openspec}"
    SetupFailed(code) => "OpenSpec integration setup failed: \{code}"
    CheckFailed(problems) => problems.map(p => p.message()).iter().join("\n")
    LineEndings(file) => @extension.line_endings_message(fixed(file.path()))
    CannotInspect(text) => "Cannot inspect \{text}"
    Refused(refusal, tool) => @extension.schema_refusal_message(refusal, tool)
    SchemaCheckFailed(problems) =>
      problems.map(p => p.message()).iter().join("\n")
  }
}

///|
/// The result of a check: the resolved repository root and the problems, in report order. The
/// fields are private, so a report cannot change after the check.
pub struct CheckReport {
  priv root : String
  priv problems : Array[@extension.Problem]
}

///|
/// The absolute repository root that the check resolved. It is the operating system's answer to
/// `realpath` of the given path, so it has no rules of its own to parse.
pub fn CheckReport::root(self : CheckReport) -> String {
  self.root
}

///|
/// A copy of the problems, in report order.
pub fn CheckReport::problems(self : CheckReport) -> Array[@extension.Problem] {
  self.problems.copy()
}

///|
/// Read the lock, the config and the managed html-design files through the guard, and check them.
/// This never writes files.
pub async fn check(
  repository : @extension.RepositoryPath,
  level : @extension.CheckLevel,
) -> CheckReport {
  check_with(repository, level, inspect_path)
}

///|
async fn check_with(
  repository : @extension.RepositoryPath,
  level : @extension.CheckLevel,
  inspect : async (String) -> PathKind,
) -> CheckReport {
  let platform = @async.platform
  let config_path = fixed(@extension.config_path)
  let html_design = @extension.schema_bundle(HtmlDesign)
  let report = check_bundle_with(
    platform,
    repository,
    @bundle.openspec_layout(),
    bundle=_ => html_design,
    expected=HtmlDesign,
    level=SnapshotLevel,
    reads=[config_path],
    inspect,
  )
  let texts : Map[String, String?] = Map([])
  for file in @extension.files() {
    let path = fixed(file.path())
    texts.set(
      file.path(),
      read_guarded(platform, report.root, path, inspect).map(b => {
        @utf8.decode_lossy(b)
      }),
    )
  }
  let problems = @extension.check_snapshot(
    lock=report.lock,
    config=report.extra(config_path).map(b => @utf8.decode_lossy(b)),
    file=wanted => texts.get(wanted.path()).unwrap_or(None),
    level~,
  )
  { root: report.root, problems, }
}

///|
/// Preflight all ownership and config checks before writing any destination.
/// A failed I/O write leaves the old lock in place; rerunning repairs partial installs.
pub async fn install(
  repository : @extension.RepositoryPath,
  tool : @extension.Tool,
) -> Unit {
  install_with(repository, tool, inspect_path)
}

///|
async fn install_with(
  repository : @extension.RepositoryPath,
  tool : @extension.Tool,
  inspect : async (String) -> PathKind,
) -> Unit {
  let file_at = (path : @bundle.ManagedPath) => {
    @extension.files().iter().find_first(file => file.path() == path.text())
  }
  let retired_at = (path : @bundle.ManagedPath) => {
    @extension.retired_files()
    .iter()
    .find_first(file => file.path() == path.text())
  }
  let _ = install_schema_with(
    @async.platform,
    repository,
    tool,
    Some(HtmlDesign),
    inspect,
  ) catch {
    Refused(LocalEdit(path), _) if file_at(path) is Some(file) =>
      raise LocalEdit(file)
    Refused(LineEndings(path), _) if file_at(path) is Some(file) =>
      raise LineEndings(file)
    Refused(EditedRetired(path), _) if retired_at(path) is Some(file) =>
      raise EditedRetired(file)
    Refused(UnsupportedLock(UnknownTopLevelField(_)), _) as error => raise error
    Refused(UnsupportedLock(reason), _) =>
      raise UnsupportedLock(@extension.lock_error_of(reason))
    error => raise error
  }
}

///|
/// The global OpenSpec preferences that setup uses, whatever the user's own preferences are.
pub fn setup_preferences() -> Json {
  {
    "profile": "core",
    "delivery": "skills",
    "telemetry": { "noticeSeen": true },
  }
}

///|
/// Own the lifetime of a temporary configuration directory and pass it explicitly to
/// `run_init` as its home and its environment. The directory is removed after `run_init` returns.
pub async fn isolated_init(
  run_init : async (String, Map[String, String]) -> Int32,
) -> Unit {
  let home = @fs.tmpdir(prefix="openspec-ext")
  defer @fs.rmdir(home, recursive=true)
  let openspec_dir = join_segment(@async.platform, home, "openspec")
  @fs.mkdir(openspec_dir)
  @fs.write_file(
    join_segment(@async.platform, openspec_dir, "config.json"),
    setup_preferences().stringify(),
  )
  let code = run_init(home, {
    "XDG_CONFIG_HOME": home,
    "OPENSPEC_TELEMETRY": "0",
  })
  guard code == 0 else { raise SetupFailed(code) }
}

///|
/// The agents that setup generates skills for.
let setup_tools : String = "agents,codex,claude,github-copilot,cursor,grok,gemini,opencode"

///|
/// Resolves the `openspec` executable strictly from absolute `PATH` entries in
/// `env` so Windows never falls back to searching the repository directory.
async fn resolve_openspec_in_env(
  env : Map[String, String],
) -> ProgramPath? noraise {
  let program = ProgramName("openspec") catch { _ => return None }
  resolve_executable(program, env~)
}

///|
/// Runs `<program> --version` in `root` and returns the trimmed version text,
/// or `None` when the command cannot run or exits non-zero.
async fn openspec_version_with_program(
  root : String,
  program : ProgramPath,
) -> String? {
  let (code, output, _) = @process.collect_output(
    program.text(),
    ["--version"],
    cwd=root,
  ) catch {
    _ => return None
  }
  if code == 0 {
    Some(output.text().trim().to_owned())
  } else {
    None
  }
}

///|
/// The version that `openspec --version` prints in `root` using `env` for
/// absolute `PATH` resolution, or `None` when `openspec` is absent from
/// absolute `PATH` directories or cannot run. Also returns the resolved
/// `ProgramPath` when found so `setup` reuses the exact same executable.
async fn openspec_version_in_env(
  root : String,
  env : Map[String, String],
) -> (ProgramPath?, String?) {
  guard resolve_openspec_in_env(env) is Some(program) else {
    return (None, None)
  }
  (Some(program), openspec_version_with_program(root, program))
}

///|
/// Creates a paired `(version_in, run_init)` runner set that resolves
/// `openspec` once from absolute `PATH` entries and reuses that resolved
/// executable for both `--version` and `init`.
fn openspec_setup_runners() -> (
  async (String) -> String?,
  async (String, String, Map[String, String], Array[String]) -> Int32,
) {
  let resolved : Ref[ProgramPath?] = { val: None, }
  let version_in : async (String) -> String? = root => {
    let (bin, version) = openspec_version_in_env(root, @env.get_env_vars())
    resolved.val = bin
    version
  }
  let run_init : async (String, String, Map[String, String], Array[String]) -> Int32 = (
    root,
    _,
    environment,
    arguments,
  ) => {
    let program = match resolved.val {
      Some(p) => p
      None =>
        match resolve_openspec_in_env(@env.get_env_vars()) {
          Some(p) => p
          None => raise OpenSpecVersion
        }
    }
    @process.run(
      program.text(),
      arguments,
      cwd=root,
      extra_env=environment,
      stdout=@stdio.stdout,
      stderr=@stdio.stderr,
    )
  }
  (version_in, run_init)
}

///|
/// The `openspec init` arguments that generate the core skills in the repository for `openspec`.
pub fn init_arguments(openspec : @extension.SupportedOpenSpec) -> Array[String] {
  [
    "init",
    ..openspec.scope_arguments(),
    "--tools",
    setup_tools,
    "--profile",
    "core",
    "--no-animation",
  ]
}

///|
/// Check the snapshot, require a supported OpenSpec CLI (1.14.3, 1.16.x, 2.2.x or 2.3.x), and generate
/// the core skills in the repository with isolated preferences. User preferences are untouched.
/// Setup does not install.
pub async fn setup(repository : @extension.RepositoryPath) -> Unit {
  let (version_in, run_init) = openspec_setup_runners()
  setup_with(repository, version_in, run_init)
}

///|
/// `setup` with its two processes passed in: `version_in(root)` gives the OpenSpec CLI version,
/// and `run_init(root, home, environment, arguments)` runs `openspec` with the `init_arguments`
/// for that version. Tests pass both.
pub async fn setup_with(
  repository : @extension.RepositoryPath,
  version_in : async (String) -> String?,
  run_init : async (String, String, Map[String, String], Array[String]) -> Int32,
) -> Unit {
  let report = check(repository, Snapshot)
  guard report.problems.is_empty() else { raise CheckFailed(report.problems) }
  run_setup(report.root, version_in, run_init)
}

///|
/// Require a supported OpenSpec CLI in `root` and run `openspec init` for the core profile with
/// isolated preferences.
async fn run_setup(
  root : String,
  version_in : async (String) -> String?,
  run_init : async (String, String, Map[String, String], Array[String]) -> Int32,
) -> Unit {
  // Parse the version text at the process boundary; a text that is not supported stops setup.
  let openspec : @extension.SupportedOpenSpec = match version_in(root) {
    Some(text) =>
      @extension.SupportedOpenSpec(text) catch {
        _ => raise OpenSpecVersion
      }
    None => raise OpenSpecVersion
  }
  let arguments = init_arguments(openspec)
  isolated_init((home, environment) => {
    run_init(root, home, environment, arguments)
  })
}

///|
pub impl Show for InstallError with fn output(self, logger) {
  logger.write_string(self.message())
}

///|
#deprecated
pub extend InstallError with Show::{output, to_string}
