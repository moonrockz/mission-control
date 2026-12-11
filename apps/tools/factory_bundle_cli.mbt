///|
/// A bundle verb of the `factory` group. It acts on the files of the factory bundle, takes no
/// change identifier and opens no ledger store.
pub enum FactoryBundleCommand {
  /// `factory install [--agents LIST]`. `None` keeps the selection of the lock.
  FactoryInstall(ReadOnlyArray[@factory_bundle.Agent]?)
  /// `factory check [--bundle] [--json]`.
  FactoryCheck(CheckScope, Format)
}

///|
/// Parse the arguments after `factory install` or `factory check`. The ledger options and a
/// positional argument are refused, so a bundle verb cannot reach the ledger store.
fn parse_factory_bundle(
  verb : String,
  args : ArrayView[String],
) -> Command raise UsageError {
  let mut agents : ReadOnlyArray[@factory_bundle.Agent]? = None
  let mut repo : String? = None
  let flags : Array[String] = []
  let mut i = 0
  while i < args.length() {
    let arg = args[i]
    match arg {
      "--agents" | "--repo" if verb == "install" || arg == "--repo" => {
        guard i + 1 < args.length() else { raise MissingOptionValue(arg) }
        let value = args[i + 1]
        if arg == "--repo" {
          guard repo is None else { raise RepeatedOption(arg) }
          repo = Some(value)
        } else {
          guard agents is None else { raise RepeatedOption(arg) }
          let parsed = @factory_bundle.parse_agents(value) catch {
            error => raise AgentList(error)
          }
          agents = Some(ReadOnlyArray::from_array(parsed))
        }
        i += 2
      }
      "--bundle" | "--json" if verb == "check" => {
        guard !flags.contains(arg) else { raise RepeatedOption(arg) }
        flags.push(arg)
        i += 1
      }
      _ =>
        if arg.has_prefix("-") {
          raise UnknownOption(arg)
        } else {
          raise UnexpectedFactoryArgument(arg)
        }
    }
  }
  let command = if verb == "install" {
    FactoryInstall(agents)
  } else {
    FactoryCheck(
      if flags.contains("--bundle") {
        Bundle
      } else {
        Snapshot
      },
      format_of(flags),
    )
  }
  FactoryBundle(command, repository(repo))
}

///|
/// The tool of the install engine for this binary.
fn engine_tool() -> @bundle.Tool {
  let t = tool()
  @bundle.Tool(t.module_name(), t.version()) catch {
    error => abort("tool \{t.module_name()}: \{error}")
  }
}

///|
/// The text of an error of a factory install or check, after the factory prefix.
fn factory_error_text(error : Error, writes : Bool) -> String {
  match error {
    @host.Refused(refusal, tool) =>
      @factory_bundle.refusal_message(refusal, tool)
    @bundle.FirstInstallNeedsAgents =>
      @factory_bundle.refusal_message(FirstInstallNeedsAgents, engine_tool())
    @bundle.UnsupportedLock(reason) =>
      @factory_bundle.refusal_message(UnsupportedLock(reason), engine_tool())
    @bundle.SchemaChange(locked~, selected~) =>
      @factory_bundle.refusal_message(
        SchemaChange(locked~, selected~),
        engine_tool(),
      )
    @bundle.UnknownSelection(choice) =>
      @factory_bundle.refusal_message(UnknownSelection(choice), engine_tool())
    @host.Symlink(path) =>
      if writes {
        "Refusing symlink destination: \{path}"
      } else {
        "Refusing symlink path: \{path}"
      }
    error => "\{error}"
  }
}

///|
/// Install or update the factory bundle in `repository`. Without `agents`, the install keeps the
/// selection of the lock, and a repository without a lock stops before it writes a file.
pub async fn install_factory(
  repository : @extension.RepositoryPath,
  agents : ReadOnlyArray[@factory_bundle.Agent]?,
  bundle~ : (@bundle.Selection) -> @bundle.Bundle = @factory_bundle.factory_bundle,
) -> Outcome {
  let tool = engine_tool()
  let _ = @host.install_bundle(repository, @factory_bundle.layout(), tool, choose=(
    previous,
    _,
  ) => {
    let selected : ArrayView[@factory_bundle.Agent] = match (agents, previous) {
      (_, Unsupported(reason)) => raise @bundle.UnsupportedLock(reason)
      (_, Locked(lock)) if lock.name() != Factory =>
        raise @bundle.SchemaChange(locked=lock.name(), selected=Factory)
      (_, Locked(lock)) if lock.unknown().get(0) is Some(choice) =>
        raise @bundle.UnknownSelection(choice)
      (Some(list), _) => list[:]
      (None, Locked(lock)) => @factory_bundle.agents_of(lock.selection())[:]
      (None, NoLock) => raise @bundle.FirstInstallNeedsAgents
    }
    let selection = @factory_bundle.selection(selected)
    @host.Choice(bundle(selection), selection~)
  }) catch {
    error => return factory_failure_outcome([factory_error_text(error, true)])
  }
  {
    stdout: ["factory: OK (\{tool.name()} \{tool.version()})"],
    stderr: [],
    exit_code: Success,
  }
}

///|
fn factory_problem_json(problem : @bundle.Problem) -> Json {
  let fields : Map[String, Json] = {
    "code": Json(problem.code()),
    "message": Json(@factory_bundle.problem_message(problem)),
  }
  if problem.file_path() is Some(path) {
    fields["path"] = Json(path.text())
  }
  Json::object(fields)
}

///|
/// The JSON report of a factory check.
fn factory_report(
  scope : CheckScope,
  repository : String,
  problems : Array[Json],
) -> String {
  let t = tool()
  let report : Json = {
    "tool": t.name(),
    "version": t.version().to_string(),
    "command": "factory check",
    "level": match scope {
      Snapshot => "snapshot"
      Bundle => "bundle"
    },
    "repository": repository,
    "ok": problems.is_empty(),
    "problems": Json(problems),
  }
  report.stringify()
}

///|
/// Check the factory files of `repository` without writing. The snapshot level compares each
/// file of the lock with its digest; the bundle level also compares the tool version and, at the
/// same version, the file set and the bytes of this binary.
pub async fn check_factory(
  repository : @extension.RepositoryPath,
  scope : CheckScope,
  format : Format,
  bundle~ : (@bundle.Selection) -> @bundle.Bundle = @factory_bundle.factory_bundle,
) -> Outcome {
  let level : @bundle.CheckLevel = match scope {
    Snapshot => SnapshotLevel
    Bundle => BundleLevel(engine_tool())
  }
  let report = @host.check_bundle(
    repository,
    @factory_bundle.layout(),
    bundle~,
    expected=Factory,
    level~,
  ) catch {
    error => {
      let message = factory_error_text(error, false)
      return match format {
        Text => factory_failure_outcome([message])
        JsonReport =>
          {
            stdout: [
              factory_report(scope, repository.text(), [
                { "code": "error", "message": Json(message) },
              ]),
            ],
            stderr: [],
            exit_code: Failure,
          }
      }
    }
  }
  let problems = report.problems()
  let exit_code = if problems.is_empty() { Success } else { Failure }
  match format {
    Text =>
      if problems.is_empty() {
        { stdout: ["factory snapshot: OK"], stderr: [], exit_code, }
      } else {
        factory_failure_outcome(problems.map(@factory_bundle.problem_message))
      }
    JsonReport =>
      {
        stdout: [
          factory_report(
            scope,
            report.root(),
            problems.map(factory_problem_json),
          ),
        ],
        stderr: [],
        exit_code,
      }
  }
}
