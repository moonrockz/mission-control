///|
/// `mission-control-tools factory converge`: the convergence facts of the
/// branch of the current folder. The core is in `converge`, and the Git reader
/// is in `converge/git`. This file changes their values into an `Outcome`.

///|
/// Parses the arguments after `factory converge`. A usage error of the core
/// becomes a usage error of the tools CLI, so its message, the usage text and
/// exit code 2 are the same as for each other command.
fn parse_converge(
  args : ArrayView[String],
) -> @converge.Options raise UsageError {
  @converge.Options::parse(args) catch {
    UnknownOption(name) => raise UnknownOption(name)
    UnexpectedArgument(text) => raise UnexpectedFactoryArgument(text)
    MissingValue(name) => raise MissingOptionValue(name)
    RepeatedOption(name) => raise RepeatedOption(name)
    InvalidBudget(_) as error =>
      raise InvalidFactoryArgument(field="budget", message=error.message())
    InvalidBase(_) as error =>
      raise InvalidFactoryArgument(field="--base", message=error.message())
  }
}

///|
/// The outcome of a report. The text form has the base line and the report
/// lines on standard output, and one line for each exceeded budget on standard
/// error. The JSON form has one line on standard output and nothing on
/// standard error. An exceeded budget gives exit code 1.
fn converge_outcome(
  report : @converge.Report,
  options : @converge.Options,
) -> Outcome {
  let exceeded = report.exceeded(options)
  let exit_code = if exceeded.is_empty() { Success } else { Failure }
  match options.form {
    TextForm =>
      {
        stdout: [
          "factory converge: base \{options.base.text()}",
          report.render(),
        ],
        stderr: exceeded.map(budget => {
          factory_problem_prefix + budget.describe()
        }),
        exit_code,
      }
    JsonForm =>
      {
        stdout: [@converge.report_json(report, options, tool()).stringify()],
        stderr: [],
        exit_code,
      }
  }
}

///|
/// Reads the branch with `read` and gives the outcome. `main` gives the
/// `read_report` method of a `GitReader` for the current folder. A read error
/// gives its text on standard error, nothing on standard output and exit code
/// 1, in the text form and in the JSON form.
async fn execute_converge(
  options : @converge.Options,
  read : async (@converge.BaseRef) -> @converge.Report raise @converge_git.ConvergeReadError,
) -> Outcome {
  let report = read(options.base) catch {
    error => return factory_failure_outcome([error.message()])
  }
  converge_outcome(report, options)
}
