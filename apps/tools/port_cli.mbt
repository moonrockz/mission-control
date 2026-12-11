///|
/// `mission-control-tools port`: CLI parsing and outcome rendering for
/// `port status` and `port check`. The pure core lives in `apps/tools/port`,
/// and the isolated filesystem/Git reader lives in `apps/tools/port/git`.

///|
let port_problem_prefix : String = "mission-control-tools port: "

///|
fn map_port_usage_error(error : @port.PortUsageError) -> UsageError {
  match error {
    UnknownOption(name) => UnknownOption(name)
    UnexpectedArgument(text) => UnexpectedFactoryArgument(text)
    MissingValue(name) => MissingOptionValue(name)
    RepeatedOption(name) => RepeatedOption(name)
    MissingRequiredOption(name) => MissingRequiredOption(name)
    InvalidCompareRef(_) as err =>
      InvalidFactoryArgument(field="--compare", message=err.message())
    InvalidManifestPath(_) as err =>
      InvalidFactoryArgument(field="--manifest", message=err.message())
    InvalidRepository(msg) => InvalidRepository(msg)
  }
}

///|
fn parse_port_status(
  args : ArrayView[String],
) -> @port.PortStatusOptions raise UsageError {
  @port.PortStatusOptions::parse(args) catch {
    err => raise map_port_usage_error(err)
  }
}

///|
fn parse_port_check(
  args : ArrayView[String],
) -> @port.PortCheckOptions raise UsageError {
  @port.PortCheckOptions::parse(args) catch {
    err => raise map_port_usage_error(err)
  }
}

///|
fn port_failure_outcome(lines : Array[String]) -> Outcome {
  {
    stdout: [],
    stderr: lines.map(line => port_problem_prefix + line),
    exit_code: Failure,
  }
}

///|
fn port_outcome(report : @port.PortReport, form : @port.PortForm) -> Outcome {
  let exit_code : ExitCode = if report.ok() { Success } else { Failure }
  match form {
    TextForm =>
      {
        stdout: [@port.render_text(report)],
        stderr: report
        .problems()
        .iter()
        .map(problem => port_problem_prefix + problem.message())
        .collect(),
        exit_code,
      }
    JsonForm =>
      {
        stdout: [@port.render_json(report, tool()).stringify()],
        stderr: [],
        exit_code,
      }
  }
}

///|
fn port_command_form(command : @port.PortCommand) -> @port.PortForm {
  match command {
    PortStatus(opts) => opts.form()
    PortCheck(opts) => opts.form()
  }
}

///|
/// Execute a parsed `PortCommand` using an injected reader function so unit tests
/// run without starting Git or touching the filesystem. Any `PortReadError` (file I/O,
/// YAML/schema error, symlink refusal, or Git error) writes nothing to stdout, prints
/// `mission-control-tools port: <error>` to stderr, and exits with code 1 in both
/// text and `--json` modes.
async fn execute_port(
  command : @port.PortCommand,
  read : async (@port.PortCommand) -> @port.PortReport raise @port_git.PortReadError,
) -> Outcome {
  let report = read(command) catch {
    error => return port_failure_outcome([error.message()])
  }
  port_outcome(report, port_command_form(command))
}
