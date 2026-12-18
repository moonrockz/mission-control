///|
/// A server that answers, as a command sees it.
#derive(Eq, Debug)
pub(all) struct ServerInfo {
  instance : @app.InstanceName
  /// The version of the server. It can be another version than this program has.
  version : @contracts.Version
  port : @core.Port
}

///|
/// An instance that `status` finds.
#derive(Eq, Debug)
pub(all) enum FoundInstance {
  /// The server answers, and this number of views is connected.
  Running(ServerInfo, views~ : @output.Count)
  /// The server runs, but this program cannot use it. The reason is a sentence for
  /// people, and it names the instance.
  NoAnswer(reason~ : String)
}

///|
/// The log of a server that did not start.
#derive(Eq, Debug)
pub(all) struct ServerLog {
  /// The path of the log. Text for people.
  path : String
  /// The last lines, without their line ends.
  last_lines : ReadOnlyArray[String]
}

///|
/// The reason why a launcher did not do its work. Each text is a sentence for people.
#derive(Eq, Debug)
pub(all) suberror LaunchFailure {
  /// Another program uses the port.
  PortInUse(@core.Port)
  /// The server ended during its start, or it did not answer in time. There is no log
  /// when the server runs in the foreground.
  NotStarted(reason~ : String, log~ : ServerLog?)
  /// The server does not do the command.
  Refused(String)
  /// The server is an earlier version that does not know this command.
  UnsupportedCommand(String)
  /// The agent session is actively owned by another live server instance.
  OwnedByOtherInstance(instance_id~ : String, message~ : String)
  /// A server runs, but it did not answer, or this version does not know its answer.
  NotReachable(String)
  /// The server that runs now, so `serve` cannot run another one.
  AlreadyRunning(ServerInfo)
  /// A server that ran in the foreground ended, and nobody stopped it.
  Ended(String)
  /// The wasm command finds no program that can run a server in the background.
  NoRuntime(String)
  /// The environment gives no folder for the files of the instances.
  NoBaseFolder(@core.BaseFolderError)
  /// The folder of all instances cannot be read.
  NotReadable(path~ : String, reason~ : String)
  /// No desktop app is installed. `asked` is the value of `MISSION_CONTROL_DESKTOP`, when
  /// it has one and no app is there. It is the text of the user, for the message only.
  DesktopMissing(asked~ : String?)
  /// The system did not start the desktop app. The reason has no period.
  DesktopNotStarted(path~ : String, reason~ : String)
}

///|
/// What a launcher did with a link for the browser.
#derive(Eq, Debug)
pub(all) enum BrowserOutcome {
  Opened
  /// No browser can open here. The text completes "this is", such as `an SSH session`.
  Skipped(String)
  /// The start of the browser failed. The text is the reason, without a period.
  NotOpened(String)
}

///|
/// What a launcher did when copying text to the system clipboard.
#derive(Eq, Debug)
pub(all) enum ClipboardOutcome {
  Copied
  /// No clipboard is available here. The text completes "this is", such as `an SSH session`.
  Skipped(String)
  /// Copying failed. The text is the reason, without a period.
  NotCopied(String)
}

///|
/// A short-lived 8-digit access code issued by a server.
#derive(Eq, Debug)
pub(all) struct IssuedCode {
  code : @core.AccessCode
  expires_in_seconds : Int32
}

///|
/// Reply returned by `Launcher::post_tool_json` against `POST /api/tools/*`.
#derive(Eq, Debug)
pub(all) enum ToolPostReply {
  /// Structured JSON response from `/api/tools/*` (HTTP 200 or structured
  /// `ToolError` JSON reply on 400/404/413/422/500).
  JsonReply(status~ : Int32, body~ : Json)
  /// Plain non-tool HTTP 404 returned by an older running server that does not
  /// implement `/api/tools/*`.
  OlderServerUnsupported
}

///|
/// What `stop` found.
#derive(Eq, Debug)
pub(all) enum StopOutcome {
  /// A server ran, and it has ended.
  WasStopped
  WasNotRunning
}

///|
/// The servers, the browser and the desktop app of the machine. The shell gives the real ones, and tests
/// give a launcher in memory.
pub(open) trait Launcher {
  /// Wait for a confirmed suggestion, or return None on terminal cancellation.
  async fn wait_for_issue(
    Self,
    async () -> @app.IssuePlanReply raise LaunchFailure,
    (async () -> StdinLine?)?,
  ) -> @app.IssuePlanReply? raise LaunchFailure = _
  /// The interactive terminal can cancel a pending setup request. Scripted
  /// clients leave their next answer in the input stream until review.
  async fn wait_for_setup(
    Self,
    async () -> @app.SetupAssistOffer raise LaunchFailure,
    (async () -> StdinLine?)?,
  ) -> @app.SetupAssistOffer? raise LaunchFailure = _
  /// A private interaction. The host owns protected input and review handles.
  async fn github(Self, ServerInfo) -> GitHubSession raise LaunchFailure = _
  /// Finds the server of an instance, or starts one in the background, and waits until
  /// it answers. The port is only for a new server. The launcher calls `late` one time
  /// when this needs more than a second and a person looks at the terminal.
  async fn start(
    Self,
    @app.InstanceName,
    @core.PortChoice,
    late~ : async () -> Unit noraise,
  ) -> ServerInfo raise LaunchFailure
  /// Starts the desktop app of an instance, with a folder that the app opens, and waits
  /// until the server answers. It does not wait for the window. The app starts the server
  /// when none runs. A folder that does not exist is `Refused`, and no app starts then.
  /// The launcher calls `late` as `start` does.
  async fn start_desktop(
    Self,
    @app.InstanceName,
    folder~ : @core.FolderPath?,
    late~ : async () -> Unit noraise,
  ) -> ServerInfo raise LaunchFailure
  /// Finds one instance or all instances that run, in the order of their names.
  async fn running(Self, @app.InstanceName?) -> Array[FoundInstance] raise LaunchFailure
  /// Makes a link that opens the UI. It gives access to the server, so a command writes
  /// it for the user only, and never to a log.
  async fn link(Self, ServerInfo, @app.Surface, @app.ProjectId?) -> String raise LaunchFailure
  /// Issues a short-lived single-use 8-digit access code for reconnecting a view.
  async fn code(Self, ServerInfo, @app.Surface) -> IssuedCode raise LaunchFailure
  /// Does a command of the server, such as `add_project`.
  async fn call(Self, ServerInfo, String, Json) -> Json raise LaunchFailure
  /// Sends a JSON POST request to a `/api/tools/*` endpoint on the server.
  async fn post_tool_json(Self, ServerInfo, String, Json) -> ToolPostReply raise LaunchFailure
  /// Sends a JSON POST request to a loopback `/api/tools/*` endpoint using a
  /// hosted turn-scoped `X-Mission-Control-Tool-Token`.
  async fn post_hosted_tool_json(
    Self,
    server_url~ : @app.LoopbackServerUrl,
    token~ : String,
    path~ : String,
    body~ : Json,
  ) -> ToolPostReply raise LaunchFailure
  /// Streams cursor-ordered committed `AgentSessionEvent` lines from the
  /// server's authenticated local HTTP NDJSON endpoint.
  async fn stream_agent_session(
    Self,
    ServerInfo,
    session_id~ : String,
    after~ : Int64,
    turn_id~ : String?,
    on_event~ : async (@app.AgentSessionEvent) -> Unit noraise,
  ) -> Unit raise LaunchFailure
  /// Probes built-in local CLI agent providers (`claude`, `codex`) against
  /// trusted `[agents]` configuration for `mission-control doctor`.
  async fn probe_agent_providers(Self, @core.AgentsConfigResult) -> Array[
    @app.AgentProviderStatus,
  ] noraise
  /// Stops the server of an instance, and waits for its end.
  async fn stop(Self, @app.InstanceName) -> StopOutcome raise LaunchFailure
  /// Runs the server in this process until somebody stops it. `ready` runs when the
  /// server answers. The server reads no permit: it gets the permit `extensions.project`
  /// that the command read, and the extension host of the program.
  async fn serve(
    Self,
    @app.InstanceName,
    @core.PortChoice,
    ready~ : async (ServerInfo) -> Unit noraise,
    permit~ : @core.ProjectExtensions,
    extension_host~ : &@extension.ExtensionHost?,
  ) -> Unit raise LaunchFailure
  /// Opens a link in the browser of the user.
  async fn open_browser(Self, String) -> BrowserOutcome noraise
  /// Copies text to the system clipboard.
  async fn copy_to_clipboard(Self, String) -> ClipboardOutcome noraise
}

///|
pub extend ServerInfo with Eq::{not_equal, equal}

///|
/// A key pressed during approval, or the next poll when no key was pressed.
#derive(Eq, Debug)
pub(all) enum DevicePromptAction {
  Cancel
  Poll
  Copy
  CopyAndOpen
}

///|
/// Private setup channel. Only the shell handles protected token input.
pub(all) struct GitHubSession {
  prompt : (@app.GitHubUserCode, Int32) -> DevicePromptAction
  send : async (@app.GitHubIntent) -> @app.GitHubAnswer raise LaunchFailure
}

///|
impl Launcher with fn github(_, _) {
  raise Refused("GitHub verification is unavailable. Continue locally.")
}

///|
pub extend ServerInfo with @debug.Debug::{to_repr}

///|
pub extend FoundInstance with Eq::{not_equal, equal}

///|
pub extend FoundInstance with @debug.Debug::{to_repr}

///|
pub extend ServerLog with Eq::{not_equal, equal}

///|
pub extend ServerLog with @debug.Debug::{to_repr}

///|
pub extend LaunchFailure with Eq::{not_equal, equal}

///|
pub extend LaunchFailure with @debug.Debug::{to_repr}

///|
pub extend BrowserOutcome with Eq::{not_equal, equal}

///|
pub extend BrowserOutcome with @debug.Debug::{to_repr}

///|
pub extend StopOutcome with Eq::{not_equal, equal}

///|
pub extend StopOutcome with @debug.Debug::{to_repr}

///|
pub extend ClipboardOutcome with Eq::{not_equal, equal}

///|
pub extend ClipboardOutcome with @debug.Debug::{to_repr}

///|
pub extend IssuedCode with Eq::{not_equal, equal}

///|
pub extend IssuedCode with @debug.Debug::{to_repr}

///|
pub extend ToolPostReply with Eq::{not_equal, equal}

///|
pub extend ToolPostReply with @debug.Debug::{to_repr}

///|
impl Launcher with fn wait_for_setup(_, send, _) {
  Some(send())
}

///|
impl Launcher with fn wait_for_issue(_, send, _) {
  Some(send())
}
