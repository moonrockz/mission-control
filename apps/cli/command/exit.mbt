///|
/// Raised when a number is not an exit code.
#derive(Eq, Debug)
pub(all) suberror ExitCodeError {
  /// The number is outside 0 to 255.
  InvalidExitCode(Int32)
}

///|
/// The exit code of a process: a number from 0 to 255.
#derive(Eq, Hash, Debug)
struct ExitCode {
  value : Int32
}

///|
pub fn ExitCode::ExitCode(value : Int32) -> ExitCode raise ExitCodeError {
  if value < 0 || value > 255 {
    raise InvalidExitCode(value)
  }
  { value, }
}

///|
/// 0: the command did what it was asked.
pub fn ExitCode::success() -> ExitCode {
  { value: 0, }
}

///|
/// 1: the command failed.
pub fn ExitCode::failure() -> ExitCode {
  { value: 1, }
}

///|
/// 2: the arguments are not a valid use of the command.
pub fn ExitCode::usage() -> ExitCode {
  { value: 2, }
}

///|
/// 130: the operation was cancelled.
pub fn ExitCode::cancelled() -> ExitCode {
  { value: 130, }
}

///|
pub fn ExitCode::to_int(self : ExitCode) -> Int32 {
  self.value
}

///|
pub extend ExitCodeError with Eq::{not_equal, equal}

///|
pub extend ExitCodeError with @debug.Debug::{to_repr}

///|
pub extend ExitCode with Eq::{not_equal, equal}

///|
pub extend ExitCode with @debug.Debug::{to_repr}
