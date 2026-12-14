///|
/// One bounded line read from standard input for interactive stdio protocols
/// (`mission-control mcp`).
#derive(Eq, Debug)
pub(all) enum StdinLine {
  Line(String)
  Oversized
}

///|
/// What a command needs from the world. The shell gives the real file system,
/// working directory, environment and standard input; tests give an in-memory
/// store.
pub(all) struct Host {
  /// The file system of the whole machine: the store path `w/a.md` is `/w/a.md`, and on
  /// Windows `C:/w/a.md` is `C:\w\a.md`.
  store : &@provider.DocumentStore
  /// The configuration files, with the paths of the platform.
  config_files : &@settings.ConfigFiles
  /// The absolute working directory, in the form of the platform, such as `/w` or `C:\w`.
  working_dir : String
  env_vars : Map[String, String]
  platform : @config.Platform?
  /// Reads all of standard input.
  read_stdin : async () -> String
  /// Optional incremental line reader for interactive stdio protocols (`mission-control mcp`).
  /// When `None` (e.g. in-memory tests), commands split `read_stdin()` by newline.
  read_stdin_line : (async () -> StdinLine?)?
  clock : &@okf.Clock
  /// The servers of Mission Control and the browser.
  launcher : &Launcher
  /// Gives what installs the desktop app, with the files from this source. Its steps go to
  /// the logger.
  desktop_app : async (AppSource, &@logging.Logger) -> &@desktop.DesktopProvider raise @desktop.ProviderError
  /// Runs the work of a command with a log, and closes the log after it.
  log : async (LogPlan, async (&@logging.Logger) -> Outcome noraise) -> (
    Outcome,
    LogEnd,
  ) noraise
  /// The path that the project list has for a folder of the user: the server follows each
  /// link when it adds a folder. A folder that cannot be read keeps its path.
  real_folder : async (@core.FolderPath) -> @core.FolderPath noraise
  /// Strictly resolves the canonical real path of an existing file or folder,
  /// failing closed (`None`) on any error or timeout for policy containment.
  real_folder_strict : async (@core.FolderPath) -> @core.FolderPath? noraise
  /// Writes a line at once, while a command runs. The lines of the outcome come after
  /// it.
  write : async (Out) -> Unit noraise
  /// True when a person sees the standard error in a terminal.
  stderr_is_terminal : Bool
  /// The host that loads the module of an extension. A form of the program without an engine
  /// has none, and each extension is then unavailable.
  extension_host : &@extension.ExtensionHost?
  /// The files of a workspace, with the paths of the platform. The dictionary commands read
  /// and write through them.
  workspace_files : &WorkspaceFiles
  /// Inspects and repairs managed repository setup (`mission-control doctor`).
  repo_setup : &RepoSetupHost
}

///|
/// How the command gets a release, from the settings and the variables of the shell.
#derive(Eq, Debug)
pub(all) struct ReleaseAccess {
  proxy : @desktop.ProxyRules
  /// The file with the certificates that the command trusts. Without it, the system has them.
  ca_file : @core.FolderPath?
  site : @desktop.ReleaseSite
}

///|
/// Where an installation gets the desktop app.
#derive(Eq, Debug)
pub(all) enum AppSource {
  /// The releases of Mission Control.
  Releases(ReleaseAccess)
  /// The files of a release in this folder.
  InFolder(@core.FolderPath)
}

///|
/// Output of a command, to standard output or standard error.
#derive(Eq, Debug)
pub(all) enum Out {
  /// A line.
  Stdout(String)
  /// Text without the end of a line, for live streaming deltas.
  StdoutText(String)
  /// A line.
  Stderr(String)
  /// Text without the end of a line, for a line that changes in a terminal.
  StderrText(String)
}

///|
/// What a command decided: the lines to write and the exit code.
#derive(Eq, Debug)
pub(all) struct Outcome {
  lines : Array[Out]
  exit : ExitCode
}

///|
/// The output of a command while it runs. Records go to standard output and
/// messages for people to standard error. The text of each record and each failure also
/// goes to the log.
priv struct Writer {
  format : @request.OutputFormat
  lines : Array[Out]
  logger : &@logging.Logger
}

///|
fn Writer::new(format : @request.OutputFormat) -> Writer {
  { format, lines: [], logger: @logging.null_logger(), }
}

///|
/// A record in JSONL mode, or its text form in text mode.
fn Writer::record(
  self : Writer,
  record : @output.Record,
  text : String,
) -> Unit {
  self.logger.info("{Result}", [text])
  match self.format {
    Jsonl => self.lines.push(Stdout(@output.Line::Line(record).to_text()))
    Text => self.lines.push(Stdout(text))
  }
}

///|
fn Writer::message(self : Writer, text : String) -> Unit {
  self.lines.push(Stderr(text))
}

///|
/// A diagnostic record: written as JSONL on stdout in JSONL mode, or as text
/// on stderr in text mode.
fn Writer::stderr_record(
  self : Writer,
  record : @output.Record,
  text : String,
) -> Unit {
  self.logger.warn("{Diagnostic}", [text])
  match self.format {
    Jsonl => self.lines.push(Stdout(@output.Line::Line(record).to_text()))
    Text => self.lines.push(Stderr(text))
  }
}

///|
/// A failure after the command started: an `error` record as the last JSONL
/// line, and a message.
fn Writer::fail(
  self : Writer,
  message : String,
  path? : String,
  record? : String,
) -> Outcome {
  self.logger.error("{Failure}", [message])
  if self.format is Jsonl {
    let message = record.unwrap_or(message)
    self.lines.push(
      Stdout(
        @output.Line::Line(
          Error({ message, path, partial_sync_failure: None, }),
        ).to_text(),
      ),
    )
  }
  self.message("mission-control: \{message}")
  { lines: self.lines, exit: ExitCode::failure(), }
}

///|
fn Writer::done(self : Writer, exit : ExitCode) -> Outcome {
  { lines: self.lines, exit, }
}

///|
pub extend StdinLine with Eq::{not_equal, equal}

///|
pub extend StdinLine with @debug.Debug::{to_repr}

///|
pub extend ReleaseAccess with Eq::{not_equal, equal}

///|
pub extend ReleaseAccess with @debug.Debug::{to_repr}

///|
pub extend AppSource with Eq::{not_equal, equal}

///|
pub extend AppSource with @debug.Debug::{to_repr}

///|
pub extend Out with Eq::{not_equal, equal}

///|
pub extend Out with @debug.Debug::{to_repr}

///|
pub extend Outcome with Eq::{not_equal, equal}

///|
pub extend Outcome with @debug.Debug::{to_repr}
