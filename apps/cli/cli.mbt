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
pub fn ExitCode::to_int(self : ExitCode) -> Int32 {
  self.value
}

///|
/// What `run` decided to do with the arguments.
pub enum Run {
  /// Text to print on standard output.
  Text(String)
  /// The words name no command.
  Unknown(String)
  /// The words name a noun without a verb. The text is the usage of the noun.
  MissingVerb(String)
  /// A command that this version cannot run yet.
  Pending(@contracts.Command)
}

///|
/// The exit code of the result: success for text, a usage error for an
/// unknown command or a missing verb, and a failure for a pending command.
pub fn Run::exit_code(self : Run) -> ExitCode {
  match self {
    Text(_) => ExitCode::success()
    Unknown(_) | MissingVerb(_) => ExitCode::usage()
    Pending(_) => ExitCode::failure()
  }
}

///|
/// Lines of `name    description`, with the descriptions lined up and at
/// least four spaces between the columns.
fn table(rows : Array[(String, String)]) -> Array[String] {
  let width = rows.fold(init=7, (w, row) => {
    let n = row.0.length()
    if n > w {
      n
    } else {
      w
    }
  })
  rows.map(row => {
    let pad = " ".repeat(width + 4 - row.0.length())
    "  \{row.0}\{pad}\{row.1}"
  })
}

///|
/// The help text: the nouns and the single commands.
pub fn usage() -> String {
  let rows = @contracts.nouns
    .iter()
    .map(n => (n.path_text(), n.description()))
    .collect()
  for command in @contracts.commands {
    if command.noun() is None {
      rows.push((command.path_text(), command.description()))
    }
  }
  (["Usage: mission-control <command>", "", "Commands:"] + table(rows)).join(
    "\n",
  )
}

///|
/// The help text of one noun: its commands.
pub fn noun_usage(noun : @contracts.Noun) -> String {
  let path = noun.path_text()
  let rows = noun.commands().map(c => (c.path_text(), c.description()))
  ([
    "Usage: mission-control \{path} <command>",
    "",
    noun.description(),
    "",
    "Commands:",
  ] +
  table(rows)).join("\n")
}

///|
/// Run one invocation. `args` does not include the program name.
pub fn run(args : Array[String]) -> Run {
  try @contracts.Command::parse(args) catch {
    UnknownCommand(words) => Unknown(words)
    MissingVerb(noun) => MissingVerb(noun_usage(noun))
  } noraise {
    (Help, _) => Text(usage())
    (Version, _) => Text("mission-control " + @contracts.version().to_string())
    (command, _) => Pending(command)
  }
}
