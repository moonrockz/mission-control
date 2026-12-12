///|
/// The exit code of the tools CLI: 0 for success, 1 for a failure and 2 for a usage error.
#derive(Eq)
pub(all) enum ExitCode {
  Success
  Failure
  Usage
}

///|
#deprecated
pub extend ExitCode with Eq::{equal, not_equal}

///|
/// The number that the process exits with.
pub fn ExitCode::to_int(self : ExitCode) -> Int32 {
  match self {
    Success => 0
    Failure => 1
    Usage => 2
  }
}

///|
/// Text for a person, or one JSON object for an agent or CI.
#derive(Eq)
pub(all) enum Format {
  Text
  JsonReport
}

///|
#deprecated
pub extend Format with Eq::{equal, not_equal}

///|
/// What `openspec check` compares a repository with.
#derive(Eq)
pub(all) enum CheckScope {
  /// The lock digests only. The result does not depend on the tool version.
  Snapshot
  /// The lock digests, the tool version in the lock and the bundle in this binary.
  Bundle
}

///|
#deprecated
pub extend CheckScope with Eq::{equal, not_equal}

///|
/// A command of the `openspec` group. `Install` has the schema of `--schema`, if any.
pub enum OpenSpecCommand {
  Check(CheckScope, Format)
  Install(@extension.SchemaName?)
  Setup
}

///|
/// A parsed command line. Parsing happens once, before any file is read.
pub enum Command {
  Help
  FactoryHelp
  PortHelp
  InspectStandards(@extension.RepositoryPath)
  Standards(@host.StandardsAction, @extension.RepositoryPath)
  Version(Format)
  OpenSpec(OpenSpecCommand, @extension.RepositoryPath)
  Factory(FactoryCommand)
  /// `factory converge`. It reads only Git, so it has no `FactoryContext`, and `execute` runs it
  /// before and without the ledger setup.
  FactoryConverge(@converge.Options)
  FactoryBundle(FactoryBundleCommand, @extension.RepositoryPath)
  Port(@port.PortCommand)
}

///|
/// Why the arguments are not a valid use of the tools CLI.
pub suberror UsageError {
  UnknownCommand(String)
  UnknownOption(String)
  RepeatedOption(String)
  ExtraArgument(String)
  UnexpectedArgument(String)
  MissingCommand
  MissingFactoryCommand
  MissingPortCommand
  MissingOptionValue(String)
  MissingRequiredOption(String)
  MissingRequiredArgument(String)
  UnexpectedFactoryArgument(String)
  InvalidFactoryArgument(field~ : String, message~ : String)
  InvalidRepository(String)
  UnknownSchema(String)
  UnknownProfile(String)
  AgentList(@factory_bundle.AgentListError)
}

///|
/// The message that follows `mission-control-tools: ` on standard error.
pub fn UsageError::message(self : UsageError) -> String {
  match self {
    UnknownCommand(name) => "unknown command '\{name}'"
    UnknownOption(name) => "unknown option '\{name}'"
    RepeatedOption(name) => "option '\{name}' is given more than one time"
    ExtraArgument(text) =>
      "expected at most one repository path, found '\{text}'"
    UnexpectedArgument(text) => "version takes no argument, found '\{text}'"
    MissingCommand => "openspec needs a command: check, install or setup"
    MissingFactoryCommand => "factory needs a command: \{factory_commands()}"
    MissingPortCommand => "port needs a command: status or check"
    MissingOptionValue(name) => "option '\{name}' requires a value"
    MissingRequiredOption(name) => "missing required option '\{name}'"
    MissingRequiredArgument(name) => "missing required argument '\{name}'"
    UnexpectedFactoryArgument(text) => "unexpected argument '\{text}'"
    InvalidFactoryArgument(field~, message~) => "invalid \{field}: \{message}"
    InvalidRepository(message) => message
    UnknownSchema(name) => "unknown schema '\{name}'"
    UnknownProfile(name) => "unknown profile '\{name}'"
    AgentList(error) => error.message()
  }
}

///|
/// The help text. It comes from the command table.
pub fn usage() -> String {
  @commands.usage()
}

///|
/// The subcommands of `factory`, bundle verbs and checks first, from the command table.
fn factory_commands() -> String {
  let names = []
  for row in @commands.table() {
    let path = row.path()
    if path[0] == "factory" && path[1] != "help" {
      names.push(path[1])
    }
  }
  let last = names.pop().unwrap_or("")
  "\{names.iter().join(", ")} or \{last}"
}

///|
/// Options and at most one path, in any order. `allowed` names the options that the command takes.
fn options_and_path(
  args : ArrayView[String],
  allowed : Array[String],
) -> (Array[String], String?) raise UsageError {
  let options = []
  let mut path = None
  for arg in args {
    if arg.has_prefix("-") {
      guard allowed.contains(arg) else { raise UnknownOption(arg) }
      guard !options.contains(arg) else { raise RepeatedOption(arg) }
      options.push(arg)
    } else {
      guard path is None else { raise ExtraArgument(arg) }
      path = Some(arg)
    }
  }
  (options, path)
}

///|
fn repository(path : String?) -> @extension.RepositoryPath raise UsageError {
  @extension.RepositoryPath::RepositoryPath(path.unwrap_or(".")) catch {
    error => raise InvalidRepository("\{error}")
  }
}

///|
fn format_of(options : Array[String]) -> Format {
  if options.contains("--json") {
    JsonReport
  } else {
    Text
  }
}

///|
/// Take `--schema NAME` out of the arguments of `openspec install`, and parse the name.
fn schema_option(
  args : ArrayView[String],
) -> (Array[String], @extension.SchemaName?) raise UsageError {
  let rest = []
  let mut schema = None
  let mut i = 0
  while i < args.length() {
    if args[i] == "--schema" {
      guard schema is None else { raise RepeatedOption("--schema") }
      guard i + 1 < args.length() else { raise MissingOptionValue("--schema") }
      let name = args[i + 1]
      guard @extension.SchemaName::parse(name) is Some(parsed) else {
        raise UnknownSchema(name)
      }
      schema = Some(parsed)
      i += 2
    } else {
      rest.push(args[i])
      i += 1
    }
  }
  (rest, schema)
}

///|
/// Parse the arguments after the program name.
pub fn parse(args : ArrayView[String]) -> Command raise UsageError {
  match args {
    [] | ["help"] | ["--help"] | ["-h"] => Help
    ["version", .. rest] | ["--version", .. rest] => {
      let (options, path) = options_and_path(rest, ["--json"])
      if path is Some(extra) {
        raise UnexpectedArgument(extra)
      }
      Version(format_of(options))
    }
    ["openspec"] => raise MissingCommand
    ["openspec", "help" | "--help" | "-h"] => Help
    ["openspec", name, .. rest] => {
      let (rest, schema) = if name == "install" {
        schema_option(rest)
      } else {
        ([..rest], None)
      }
      let (command, allowed) = match name {
        "check" => (None, ["--bundle", "--json"])
        "install" => (Some(Install(schema)), [])
        "setup" => (Some(Setup), [])
        _ => raise UnknownCommand("openspec \{name}")
      }
      let (options, path) = options_and_path(rest, allowed)
      let command = match command {
        Some(command) => command
        None =>
          Check(
            if options.contains("--bundle") {
              Bundle
            } else {
              Snapshot
            },
            format_of(options),
          )
      }
      OpenSpec(command, repository(path))
    }
    ["factory"] => raise MissingFactoryCommand
    ["factory", "help" | "--help" | "-h"] => FactoryHelp
    ["factory", "install" | "check" as verb, .. rest] =>
      parse_factory_bundle(verb, rest)
    ["factory", "converge", .. rest] => FactoryConverge(parse_converge(rest))
    ["factory", .. rest] => Factory(parse_factory(rest))
    ["standards", "help" | "--help" | "-h"] => Help
    ["standards", "inspect", .. rest] => {
      let (_, path) = options_and_path(rest, [])
      guard path is Some(_) else { raise MissingRequiredArgument("DIR") }
      InspectStandards(repository(path))
    }
    ["standards", "check", .. rest] => {
      let (_, path) = options_and_path(rest, [])
      Standards(Check, repository(path))
    }
    ["standards", "install" | "update" as verb, .. rest] => {
      let flags = parse_flag_set(rest, ["--selection"], [], [], 1)
      let path = flags.positionals.get(0)
      let source = match flags.singles.get("--selection") {
        Some(dir) if dir.has_prefix("-") =>
          raise MissingOptionValue("--selection")
        Some(dir) => Some(repository(Some(dir)))
        None => None
      }
      if verb == "install" {
        Standards(Install(source), repository(path))
      } else {
        guard source is Some(dir) else {
          raise MissingRequiredOption("--selection")
        }
        Standards(Update(dir), repository(path))
      }
    }
    ["port"] => raise MissingPortCommand
    ["port", "help" | "--help" | "-h"] => PortHelp
    ["port", "status", .. rest] => Port(PortStatus(parse_port_status(rest)))
    ["port", "check", .. rest] => Port(PortCheck(parse_port_check(rest)))
    ["port", name, ..] => raise UnknownCommand("port \{name}")
    [name, ..] => raise UnknownCommand(name)
  }
}

///|
/// What the shell prints and how it exits. The core decides; `main` only writes. The fields are
/// private, so only this package makes an outcome.
pub struct Outcome {
  priv stdout : Array[String]
  priv stderr : Array[String]
  priv exit_code : ExitCode
}

///|
/// A copy of the lines for standard output.
pub fn Outcome::stdout(self : Outcome) -> Array[String] {
  self.stdout.copy()
}

///|
/// A copy of the lines for standard error.
pub fn Outcome::stderr(self : Outcome) -> Array[String] {
  self.stderr.copy()
}

///|
/// The exit code.
pub fn Outcome::exit_code(self : Outcome) -> ExitCode {
  self.exit_code
}

///|
/// The prefix of problem and failure lines. It is the prefix of the bundled script, so logs and
/// documentation that search for it keep working.
let problem_prefix : String = "openspec-ext: "

///|
/// A usage error: the message and the help text on standard error, exit code 2.
pub fn usage_outcome(error : UsageError) -> Outcome {
  {
    stdout: [],
    stderr: ["mission-control-tools: \{error.message()}", usage()],
    exit_code: Usage,
  }
}

///|
/// The help text on standard output.
pub fn help_outcome() -> Outcome {
  { stdout: [usage()], stderr: [], exit_code: Success, }
}

///|
/// The help text of the factory commands on standard output.
pub fn factory_help_outcome() -> Outcome {
  { stdout: [@commands.factory_help()], stderr: [], exit_code: Success, }
}

///|
/// The help text of the port commands on standard output.
pub fn port_help_outcome() -> Outcome {
  { stdout: [@commands.port_help()], stderr: [], exit_code: Success, }
}

///|
/// The version, as text or as one JSON object.
pub fn version_outcome(format : Format) -> Outcome {
  let t = tool()
  let line = match format {
    Text => "\{t.name()} \{t.version()}"
    JsonReport => {
      let json : Json = {
        "tool": t.name(),
        "version": t.version().to_string(),
        "bundle": "html-design",
        "bundles": ["html-design", "moonrockz-design", "factory"],
      }
      json.stringify()
    }
  }
  { stdout: [line], stderr: [], exit_code: Success, }
}

///|
/// A failure with one or more message lines, each after the problem prefix.
pub fn failure_outcome(lines : Array[String]) -> Outcome {
  {
    stdout: [],
    stderr: lines.map(line => problem_prefix + line),
    exit_code: Failure,
  }
}

///|
fn problem_json(problem : @extension.SchemaProblem) -> Json {
  {
    "code": Json(problem.code()),
    "path": Json(problem.path()),
    "message": Json(problem.message()),
  }
}

///|
/// A check that could not read the repository, such as a missing directory or a symlink
/// destination. In JSON the report has `"ok": false` and one problem with the code `error`.
pub fn check_error_outcome(
  repository : String,
  message : String,
  scope : CheckScope,
  format : Format,
) -> Outcome {
  match format {
    Text => failure_outcome([message])
    JsonReport => {
      let t = tool()
      let report : Json = {
        "tool": t.name(),
        "version": t.version().to_string(),
        "command": "openspec check",
        "level": match scope {
          Snapshot => "snapshot"
          Bundle => "bundle"
        },
        "repository": repository,
        "ok": false,
        "problems": [{ "code": "error", "message": message }],
      }
      { stdout: [report.stringify()], stderr: [], exit_code: Failure, }
    }
  }
}

///|
/// The outcome of a check of `schema` in the repository at `root`.
pub fn check_outcome(
  root : String,
  schema : @extension.SchemaName,
  problems : Array[@extension.SchemaProblem],
  scope : CheckScope,
  format : Format,
) -> Outcome {
  let exit_code = if problems.is_empty() { Success } else { Failure }
  match format {
    Text =>
      if problems.is_empty() {
        { stdout: ["\{schema.text()} snapshot: OK"], stderr: [], exit_code, }
      } else {
        failure_outcome(problems.map(p => p.message()))
      }
    JsonReport => {
      let t = tool()
      let report : Json = {
        "tool": t.name(),
        "version": t.version().to_string(),
        "command": "openspec check",
        "level": match scope {
          Snapshot => "snapshot"
          Bundle => "bundle"
        },
        "repository": root,
        "ok": problems.is_empty(),
        "problems": Json(problems.map(problem_json)),
      }
      { stdout: [report.stringify()], stderr: [], exit_code, }
    }
  }
}

///|
/// The success line of an install of `schema`.
pub fn install_outcome(schema : @extension.SchemaName) -> Outcome {
  let t = tool()
  {
    stdout: ["\{schema.text()}: OK (\{t.name()} \{t.version()})"],
    stderr: [],
    exit_code: Success,
  }
}

///|
/// The success line of setup, which is the line of the snapshot check of `schema`.
pub fn setup_outcome(schema : @extension.SchemaName) -> Outcome {
  { stdout: ["\{schema.text()} snapshot: OK"], stderr: [], exit_code: Success, }
}

///|
/// The text of an error of a check. A check that meets a link names it as a path, not as a
/// destination, because a check writes nothing.
pub fn check_error_text(error : Error) -> String {
  match error {
    @host.Symlink(path) => "Refusing symlink path: \{path}"
    error => "\{error}"
  }
}

///|
/// The check level of the extension for a scope of this CLI.
pub fn check_level(scope : CheckScope) -> @extension.CheckLevel {
  match scope {
    Snapshot => Snapshot
    Bundle => Bundle(tool())
  }
}

///|
pub impl Show for UsageError with fn output(self, logger) {
  logger.write_string(self.message())
}

///|
#deprecated
pub extend UsageError with Show::{output, to_string}
