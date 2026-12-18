///|
/// What `--port` asks for.
#derive(Eq, Debug)
pub(all) enum PortOption {
  /// `--port 0`: each free port.
  AnyPort
  OnPort(@core.Port)
}

///|
/// Whether `web` opens the browser.
#derive(Eq, Debug)
pub(all) enum BrowserOption {
  OpenBrowser
  /// `--no-open`
  NoBrowser
}

///|
/// `web`: opens the UI in the browser.
#derive(Eq, Debug)
pub(all) struct WebRequest {
  /// The folder to add and to open.
  folder : TargetPath?
  instance : @app.InstanceName?
  port : PortOption?
  browser : BrowserOption
  format : OutputFormat
}

///|
/// Whether `token` copies the issued access code to the clipboard.
#derive(Eq, Debug)
pub(all) enum ClipboardOption {
  CopyToClipboard
  /// `--no-copy`
  NoClipboard
}

///|
/// `token`: issues a short-lived access code for reconnecting a browser view.
#derive(Eq, Debug)
pub(all) struct TokenRequest {
  instance : @app.InstanceName?
  clipboard : ClipboardOption
  format : OutputFormat
}

///|
/// `desktop`: opens the UI in a window of the desktop app.
#derive(Eq, Debug)
pub(all) struct DesktopRequest {
  /// The folder to add and to open.
  folder : TargetPath?
  instance : @app.InstanceName?
  format : OutputFormat
}

///|
/// Where the steps of an installation go, besides the log file.
#derive(Eq, Debug)
pub(all) enum StepOutput {
  LogFileOnly
  /// `--verbose`: also to standard error.
  Verbose
}

///|
/// The release channel explicitly requested via `--channel`.
#derive(Eq, Debug)
pub(all) enum DesktopChannel {
  Stable
  FastTrack(@contracts.FastTrackChannel)
}

///|
/// The lowercase CLI name of the requested channel.
pub fn DesktopChannel::name(self : DesktopChannel) -> String {
  match self {
    Stable => "stable"
    FastTrack(ch) => ch.name()
  }
}

///|
/// The runtime channel corresponding to this `--channel` option.
pub fn DesktopChannel::to_channel(self : DesktopChannel) -> @contracts.Channel {
  match self {
    Stable => Stable
    FastTrack(ch) => ch.to_channel()
  }
}

///|
/// `desktop install`: installs the desktop app.
#derive(Eq, Debug)
pub(all) struct DesktopInstallRequest {
  instance : @app.InstanceName?
  version : @contracts.Version?
  /// Explicit `--channel` selection (`None` when omitted).
  channel : DesktopChannel?
  /// The folder with the files of a release.
  from : TargetPath?
  steps : StepOutput
  format : OutputFormat
}

///|
/// `desktop update`: replaces the desktop app with the newest release.
#derive(Eq, Debug)
pub(all) struct DesktopUpdateRequest {
  instance : @app.InstanceName?
  /// Explicit `--channel` selection (`None` stays on the installed app's channel or stable).
  channel : DesktopChannel?
  steps : StepOutput
  format : OutputFormat
}

///|
/// `serve`: runs the server in the foreground.
#derive(Eq, Debug)
pub(all) struct ServeRequest {
  instance : @app.InstanceName?
  port : PortOption?
  format : OutputFormat
}

///|
/// The options of `status`, `stop` and the `project` commands.
#derive(Eq, Debug)
pub(all) struct InstanceRequest {
  instance : @app.InstanceName?
  format : OutputFormat
}

///|
/// Parses the name of an instance. `source` is the option or the variable that has the
/// text, for the error.
pub fn parse_instance(
  source : String,
  text : String,
) -> @app.InstanceName raise UsageError {
  @app.InstanceName::InstanceName(text) catch {
    InvalidInstanceName(..) =>
      raise InvalidValue(
        source, text, "a name has 1 to 32 lower-case letters, digits and hyphens, and starts with a letter",
      )
  }
}

///|
fn parse_port(option : String, text : String) -> PortOption raise UsageError {
  let error = InvalidValue(
    option, text, "use a port from 1 to 65535, or 0 for a free port",
  )
  // Each port has 5 digits at most, and each number of 5 digits is an `Int32`.
  guard text.length() is (1..<=5) && text.iter().all(c => c is ('0'..<='9')) else {
    raise error
  }
  match
    text.iter().fold(init=0, (n, c) => n * 10 + (c.to_int() - '0'.to_int())) {
    0 => AnyPort
    number => OnPort(@core.Port(number)) catch { _ => raise error }
  }
}

///|
/// The options that a launch command knows, besides `--instance` and `--format`.
priv enum LaunchOptions {
  InstanceOnly
  WithPort
  WithFolder
  /// A port, a folder and `--no-open`.
  WithView
}

///|
/// Parses the options of a launch command. A command that does not know an option gets
/// its default.
fn parse_launch(
  args : ArrayView[String],
  known : LaunchOptions,
) -> WebRequest raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut folder = None
  let mut instance = None
  let mut port = None
  let mut browser = OpenBrowser
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--format" => format = parse_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      "--port" if known is (WithPort | WithView) =>
        port = Some(parse_port(arg, r.value(arg, inline)))
      "--no-open" if known is WithView => {
        if inline is Some(value) {
          raise UnexpectedArgument("\{arg}=\{value}")
        }
        browser = NoBrowser
      }
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if known is (WithFolder | WithView) && folder is None =>
        folder = Some(TargetPath(arg))
      _ => raise UnexpectedArgument(arg)
    }
  }
  { folder, instance, port, browser, format, }
}

///|
fn parse_web(args : ArrayView[String]) -> WebRequest raise UsageError {
  parse_launch(args, WithView)
}

///|
fn parse_token(args : ArrayView[String]) -> TokenRequest raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut instance = None
  let mut clipboard = CopyToClipboard
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--format" => format = parse_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      "--no-copy" => {
        if inline is Some(value) {
          raise UnexpectedArgument("\{arg}=\{value}")
        }
        clipboard = NoClipboard
      }
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  { instance, clipboard, format, }
}

///|
fn parse_desktop(args : ArrayView[String]) -> DesktopRequest raise UsageError {
  let { folder, instance, format, .. } = parse_launch(args, WithFolder)
  { folder, instance, format, }
}

///|
fn parse_desktop_channel(
  option : String,
  text : String,
) -> DesktopChannel raise UsageError {
  match text {
    "stable" => Stable
    "insiders" => FastTrack(Insiders)
    "dev" => FastTrack(Dev)
    _ => raise InvalidValue(option, text, "use stable, insiders or dev")
  }
}

///|
fn parse_desktop_install(
  args : ArrayView[String],
) -> DesktopInstallRequest raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut instance = None
  let mut version = None
  let mut channel = None
  let mut from = None
  let mut steps = LogFileOnly
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--format" => format = parse_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      "--channel" =>
        channel = Some(parse_desktop_channel(arg, r.value(arg, inline)))
      "--version" => {
        let text = r.value(arg, inline)
        version = Some(
          @contracts.Version::Version(text) catch {
            InvalidVersion(_) =>
              raise InvalidValue(arg, text, "use a version such as 1.2.3")
          },
        )
      }
      "--from" => from = Some(TargetPath(r.value(arg, inline)))
      "--verbose" => steps = parse_verbose(arg, inline)
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  if channel is Some(ch) {
    if version is Some(_) {
      raise InvalidValue(
        "--channel",
        ch.name(),
        "cannot be combined with --version",
      )
    }
    if from is Some(_) {
      raise InvalidValue(
        "--channel",
        ch.name(),
        "cannot be combined with --from",
      )
    }
  }
  { instance, version, channel, from, steps, format, }
}

///|
fn parse_desktop_update(
  args : ArrayView[String],
) -> DesktopUpdateRequest raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut instance = None
  let mut channel = None
  let mut steps = LogFileOnly
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--format" => format = parse_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      "--channel" =>
        channel = Some(parse_desktop_channel(arg, r.value(arg, inline)))
      "--verbose" => steps = parse_verbose(arg, inline)
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  { instance, channel, steps, format, }
}

///|
/// `--verbose` has no value.
fn parse_verbose(arg : String, inline : String?) -> StepOutput raise UsageError {
  if inline is Some(value) {
    raise UnexpectedArgument("\{arg}=\{value}")
  }
  Verbose
}

///|
fn parse_serve(args : ArrayView[String]) -> ServeRequest raise UsageError {
  let { instance, port, format, .. } = parse_launch(args, WithPort)
  { instance, port, format, }
}

///|
fn parse_instance_only(
  args : ArrayView[String],
) -> InstanceRequest raise UsageError {
  let { instance, format, .. } = parse_launch(args, InstanceOnly)
  { instance, format, }
}

///|
pub extend PortOption with Eq::{not_equal, equal}

///|
pub extend PortOption with @debug.Debug::{to_repr}

///|
pub extend BrowserOption with Eq::{not_equal, equal}

///|
pub extend BrowserOption with @debug.Debug::{to_repr}

///|
pub extend ClipboardOption with Eq::{not_equal, equal}

///|
pub extend ClipboardOption with @debug.Debug::{to_repr}

///|
pub extend TokenRequest with Eq::{not_equal, equal}

///|
pub extend TokenRequest with @debug.Debug::{to_repr}

///|
pub extend WebRequest with Eq::{not_equal, equal}

///|
pub extend WebRequest with @debug.Debug::{to_repr}

///|
pub extend DesktopRequest with Eq::{not_equal, equal}

///|
pub extend DesktopRequest with @debug.Debug::{to_repr}

///|
pub extend DesktopChannel with Eq::{not_equal, equal}

///|
pub extend DesktopChannel with @debug.Debug::{to_repr}

///|
pub extend DesktopInstallRequest with Eq::{not_equal, equal}

///|
pub extend DesktopInstallRequest with @debug.Debug::{to_repr}

///|
pub extend ServeRequest with Eq::{not_equal, equal}

///|
pub extend ServeRequest with @debug.Debug::{to_repr}

///|
pub extend StepOutput with Eq::{not_equal, equal}

///|
pub extend StepOutput with @debug.Debug::{to_repr}

///|
pub extend DesktopUpdateRequest with Eq::{not_equal, equal}

///|
pub extend DesktopUpdateRequest with @debug.Debug::{to_repr}

///|
pub extend InstanceRequest with Eq::{not_equal, equal}

///|
pub extend InstanceRequest with @debug.Debug::{to_repr}
