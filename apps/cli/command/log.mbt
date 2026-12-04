///|
/// What the log of a run gets.
#derive(Eq, Debug)
pub(all) struct LogPlan {
  /// The lowest level in the log file.
  file : @logging.Level
  /// The lowest level on standard error. Without it, standard error has no steps.
  terminal : @logging.Level?
}

///|
/// What became of the log file of a run.
#derive(Eq, Debug)
pub(all) enum LogEnd {
  /// The run had no step for the file.
  NoSteps
  /// The steps are in a file in this folder.
  InLogFolder(@core.FolderPath)
  /// The file does not have all steps. The text has the path and the cause, as sentences.
  NotComplete(String)
}

///|
/// Runs the work of a command with a log. The steps of the work and each failure go there.
async fn Host::with_log(
  self : Host,
  writer : Writer,
  steps : @request.StepOutput,
  level : @logging.Level,
  work : async (Writer) -> Outcome noraise,
) -> Outcome noraise {
  let plan : LogPlan = {
    file: level,
    terminal: if steps is Verbose {
      Some(Debug)
    } else {
      None
    },
  }
  let (outcome, end) = (self.log)(plan, logger => work({ ..writer, logger, }))
  let line = match end {
    NotComplete(text) => Some("Warning: \{text}")
    InLogFolder(folder) if outcome.exit != ExitCode::success() =>
      Some("The log is in \{folder.to_string()}")
    InLogFolder(_) | NoSteps => None
  }
  match line {
    Some(line) => { ..outcome, lines: [..outcome.lines, Stderr(line)], }
    None => outcome
  }
}

///|
pub extend LogPlan with Eq::{not_equal, equal}

///|
pub extend LogPlan with @debug.Debug::{to_repr}

///|
pub extend LogEnd with Eq::{not_equal, equal}

///|
pub extend LogEnd with @debug.Debug::{to_repr}
