///|
/// The environment variable with the name of the instance.
let instance_variable : String = "MISSION_CONTROL_INSTANCE"

///|
/// The instance that a command uses.
priv struct Selection {
  name : @app.InstanceName
  /// What a command in a hint needs to use the same instance: ` --instance NAME`, or no
  /// text when the command selects it without the option.
  option : String
}

///|
/// The instance that a command uses without the option: the one of the variable, or the
/// one with the name of the channel of this build.
fn default_instance(
  env_vars : Map[String, String],
) -> @app.InstanceName raise @request.UsageError {
  match env_vars.get(instance_variable) {
    Some("") | None =>
      @app.InstanceName::of_channel(@contracts.Channel::current())
    Some(text) => @request.parse_instance(instance_variable, text)
  }
}

///|
/// Selects the instance: the option, the variable, and then the channel of this build.
/// The option wins over a variable that has a wrong value.
fn Selection::of(
  option : @app.InstanceName?,
  env_vars : Map[String, String],
) -> Selection raise @request.UsageError {
  guard option is Some(name) else {
    return { name: default_instance(env_vars), option: "", }
  }
  let is_default = try default_instance(env_vars) catch {
    _ => false
  } noraise {
    other => other == name
  }
  {
    name,
    option: if is_default {
      ""
    } else {
      " --instance \{name.to_string()}"
    },
  }
}

///|
/// The port for a new server of an instance.
fn port_choice(
  port : @request.PortOption?,
  name : @app.InstanceName,
) -> @core.PortChoice {
  match port {
    Some(AnyPort) => Free
    Some(OnPort(port)) => Fixed(port)
    None => @core.PortChoice::for_command(name)
  }
}

///|
/// The platform whose rules read the paths of the user.
fn Host::path_platform(self : Host) -> @core.Platform {
  match self.platform {
    Some(Windows) => Windows
    Some(MacOs) => MacOs
    Some(Linux) | None => Linux
  }
}

///|
/// The working directory as the user sees it, if it is a path that a project can have.
fn Host::working_folder(self : Host) -> @core.FolderPath? {
  Some(@core.FolderPath::FolderPath(self.working_dir, self.path_platform())) catch {
    _ => None
  }
}

///|
/// The nearest project (and matched workspace ID when inside a repository checkout)
/// that contains the working directory, checking linked worktrees for VCS projects.
async fn Host::current_project_target(
  self : Host,
  server : ServerInfo,
  projects : ArrayView[@app.Project],
) -> (@app.Project, @app.WorkspaceId?)? raise LaunchFailure {
  guard self.working_folder() is Some(raw_current) else { return None }
  let current = (self.real_folder)(raw_current)
  if projects.iter().all(p => p.backend == @app.BackendId::folder()) {
    return @core.nearest_project(projects, current).map(p => (p, None))
  }
  let resolved = self.call(
    server,
    @app.resolve_launch_target,
    current.to_string(),
  ) catch {
    failure =>
      raise Refused(
        "\{failure_text(failure)} If this instance runs an older server, upgrade and restart it before resolving workspaces.",
      )
  }
  guard resolved is Some(target) else { return None }
  projects
  .iter()
  .find_first(p => p.id == target.project)
  .map(p => {
    (
      p,
      if p.backend == @app.BackendId::folder() {
        None
      } else {
        Some(target.workspace)
      },
    )
  })
}

///|
/// The absolute path of a folder that the user gave. Only the server looks if the folder
/// exists.
fn Host::folder(
  self : Host,
  target : @request.TargetPath,
) -> @core.FolderPath raise @request.UsageError {
  let text = target.to_string()
  try {
    match self.working_folder() {
      Some(base) => @core.FolderPath::resolve(text, base)
      None => @core.FolderPath::FolderPath(text, self.path_platform())
    }
  } catch {
    _ =>
      raise InvalidValue(
        "folder", text, "give an absolute path, or a path from the current folder",
      )
  }
}

///|
/// Does a command of the server and gives its reply.
async fn[Req : ToJson, Res : @json.FromJson] Host::call(
  self : Host,
  server : ServerInfo,
  command : @proton_contract.Command[Req, Res],
  request : Req,
) -> Res raise LaunchFailure {
  let name = command.name()
  let reply = self.launcher.call(server, name, request.to_json())
  @json.from_json(reply) catch {
    _ =>
      raise NotReachable(
        "The server gave a reply to \{name} that this version does not know.",
      )
  }
}

///|
/// Finds or starts the server of an instance. A person who waits for it gets a line.
async fn Host::start(
  self : Host,
  selection : Selection,
  choice : @core.PortChoice,
) -> ServerInfo raise LaunchFailure {
  self.launcher.start(selection.name, choice, late=() => self.starts())
}

///|
/// Tells a person who waits that the start needs some time.
async fn Host::starts(self : Host) -> Unit noraise {
  (self.write)(Stderr("Starting Mission Control..."))
}

///|
/// Opens the project (and matched workspace when inside or passing a checkout root)
/// for a new view, and gives its project ID: the folder that the user gave, the nearest
/// project/workspace of the current folder, or the project that the user opened last.
async fn Host::open_project(
  self : Host,
  server : ServerInfo,
  folder : @core.FolderPath?,
) -> @app.ProjectId? raise LaunchFailure {
  let target : (@app.ProjectId, @app.WorkspaceId?)? = match folder {
    Some(folder) => {
      let request = @app.AddProject::{
        path: folder.to_string(),
        title: None,
        caption: None,
      }
      let added = self.call(server, @app.add_project, request)
      let ws = match added.target {
        WorkspaceRoot(ws_id) => Some(ws_id)
        RepositoryOnly => None
      }
      Some((added.project.id, ws))
    }
    None => {
      let projects = self.call(server, @app.list_projects, @proton_contract.EmptyRequest::{
      })
      match self.current_project_target(server, projects) {
        Some((project, ws)) => Some((project.id, ws))
        // The server owns demo resumption, including a saved exit. A
        // fallback open here would count as an explicit request to resume.
        None =>
          @core.last_opened(projects)
          .filter(p => !p.demo)
          .map(project => (project.id, None))
      }
    }
  }
  match target {
    None => None
    Some((project_id, Some(workspace_id))) => {
      ignore(
        self.call(server, @app.open_workspace, {
          project: project_id,
          workspace: workspace_id,
        }),
      )
      Some(project_id)
    }
    Some((project_id, None)) =>
      Some(self.call(server, @app.open_project, project_id).id)
  }
}

///|
/// Makes the link to a server, with the project that a new view opens.
async fn Host::ready_record(
  self : Host,
  server : ServerInfo,
  folder : @core.FolderPath?,
) -> @output.WebReadyRecord raise LaunchFailure {
  let project = self.open_project(server, folder)
  {
    instance: server.instance,
    version: server.version,
    address: server.port.address(),
    link: self.launcher.link(
      server,
      Browser,
      if folder is None {
        None
      } else {
        project
      },
    ),
    project,
  }
}

///|
/// The line that says which version runs. It names the commands that change the version
/// when this program has another one.
fn version_line(server : ServerInfo, selection : Selection) -> String {
  let own = @contracts.version()
  let running = server.version.to_string()
  if server.version == own {
    "Mission Control \{running} is running."
  } else {
    let option = selection.option
    "\{running} is running. To use \{own.to_string()}: mission-control stop\{option}, then mission-control web\{option}."
  }
}

///|
/// `web`: finds or starts the server, prints a link and opens it.
async fn web(
  host : Host,
  request : @request.WebRequest,
) -> Outcome raise @request.UsageError {
  let selection = Selection::of(request.instance, host.env_vars)
  let folder = match request.folder {
    Some(target) => Some(host.folder(target))
    None => None
  }
  let writer = Writer::new(request.format)
  let (server, ready) = try {
    let server = host.start(
      selection,
      port_choice(request.port, selection.name),
    )
    if request.port is Some(OnPort(port)) && port != server.port {
      return writer.fail(other_port(server, port, selection))
    }
    (server, host.ready_record(server, folder))
  } catch {
    failure => return writer.launch_failure(failure, option=selection.option)
  } noraise {
    result => result
  }
  writer.message(version_line(server, selection))
  writer.record(WebReady(ready), ready.link)
  let stop = "To stop Mission Control: mission-control stop\{selection.option}"
  let browser = match request.browser {
    OpenBrowser => Some(host.launcher.open_browser(ready.link))
    NoBrowser => None
  }
  match browser {
    Some(Opened) => writer.message("Opened your browser. \{stop}")
    Some(Skipped(place)) => {
      writer.message("No browser opened, because this is \{place}.")
      writer.message(stop)
    }
    Some(NotOpened(reason)) => {
      writer.message(
        "The browser did not open: \{reason}. Open the link in a browser.",
      )
      writer.message(stop)
    }
    None => writer.message(stop)
  }
  writer.done(ExitCode::success())
}

///|
/// `token`: finds or starts the server, issues a short-lived 8-digit access
/// code, and copies it to the system clipboard unless `--no-copy` is set.
async fn token(
  host : Host,
  request : @request.TokenRequest,
) -> Outcome raise @request.UsageError {
  let selection = Selection::of(request.instance, host.env_vars)
  let writer = Writer::new(request.format)
  let (server, issued) = try {
    let server = host.start(selection, port_choice(None, selection.name))
    let issued = host.launcher.code(server, Browser)
    (server, issued)
  } catch {
    failure => return writer.launch_failure(failure, option=selection.option)
  } noraise {
    result => result
  }
  let code_text = issued.code.to_text()
  let clipboard = match request.clipboard {
    CopyToClipboard => Some(host.launcher.copy_to_clipboard(code_text))
    NoClipboard => None
  }
  let copied = clipboard is Some(Copied)
  let expires = @output.Count(issued.expires_in_seconds) catch {
    _ => @output.Count::of_length(([] : Array[Unit]))
  }
  let minutes = issued.expires_in_seconds / 60
  let expiry_hint = if minutes > 0 {
    "expires in \{minutes} minutes"
  } else {
    "expires in \{issued.expires_in_seconds} seconds"
  }
  writer.message(version_line(server, selection))
  writer.record(
    TokenIssued({
      instance: server.instance,
      version: server.version,
      address: server.port.address(),
      code: issued.code,
      expires_in_seconds: expires,
      copied,
    }),
    code_text,
  )
  match clipboard {
    Some(Copied) =>
      writer.message(
        "Copied access code to clipboard. Enter it in the reconnect window (\{expiry_hint}).",
      )
    Some(Skipped(place)) =>
      writer.message(
        "Did not copy to clipboard, because this is \{place}. Enter the code above in the reconnect window (\{expiry_hint}).",
      )
    Some(NotCopied(reason)) =>
      writer.message(
        "Could not copy to clipboard: \{reason}. Enter the code above in the reconnect window (\{expiry_hint}).",
      )
    None =>
      writer.message(
        "Enter the code above in the reconnect window (\{expiry_hint}).",
      )
  }
  writer.done(ExitCode::success())
}

///|
/// `desktop`: opens a window of the desktop app, which starts the server when none runs.
///
/// The app adds the folder to the project list also, which changes nothing then. The
/// command adds it too, so that the list has it when the command ends.
async fn desktop(
  host : Host,
  request : @request.DesktopRequest,
) -> Outcome raise @request.UsageError {
  let selection = Selection::of(request.instance, host.env_vars)
  let folder = request.folder.map(target => host.folder(target))
  let writer = Writer::new(request.format)
  let (server, project) = try {
    let server = host.launcher.start_desktop(selection.name, folder~, late=() => {
      host.starts()
    })
    let project = match folder {
      Some(folder) => {
        let request = @app.AddProject::{
          path: folder.to_string(),
          title: None,
          caption: None,
        }
        Some(host.call(server, @app.add_project, request).project.id)
      }
      None => None
    }
    (server, project)
  } catch {
    failure => return writer.launch_failure(failure, option=selection.option)
  } noraise {
    result => result
  }
  let address = server.port.address()
  writer.message(
    "Mission Control \{server.version.to_string()} is running at \{address.to_string()}.",
  )
  writer.record(
    DesktopStarted({
      instance: server.instance,
      version: server.version,
      address,
      project,
    }),
    "Started the desktop app.",
  )
  writer.message(
    "It continues when you close the window. To stop it: mission-control stop\{selection.option}",
  )
  writer.done(ExitCode::success())
}

///|
/// The text for a server that has another port than the user asked for.
fn other_port(
  server : ServerInfo,
  port : @core.Port,
  selection : Selection,
) -> String {
  let name = server.instance.to_string()
  let wanted = port.to_int()
  let option = selection.option
  "the instance \{name} already runs on port \{server.port.to_int()}, not on port \{wanted}. To use port \{wanted}: mission-control stop\{option}, then mission-control web\{option} --port \{wanted}"
}

///|
/// `status`: shows the instances that run.
async fn status(host : Host, request : @request.InstanceRequest) -> Outcome {
  let writer = Writer::new(request.format)
  let found = host.launcher.running(request.instance) catch {
    failure => return writer.launch_failure(failure)
  }
  let rows = []
  let problems = []
  for instance in found {
    match instance {
      Running(server, views~) => {
        let count = views.to_int()
        rows.push(
          (
            @output.Record::ServerStatus({
              instance: server.instance,
              version: server.version,
              address: server.port.address(),
              views,
            }),
            [
              server.instance.to_string(),
              server.version.to_string(),
              server.port.address().to_string(),
              if count == 1 {
                "1 view"
              } else {
                "\{count} views"
              },
            ],
          ),
        )
      }
      NoAnswer(reason~) => problems.push(reason)
    }
  }
  for i, line in columns(rows.map(row => row.1)) {
    writer.record(rows[i].0, line)
  }
  if !problems.is_empty() {
    return writer.fail(problems.join(" "))
  }
  if rows.is_empty() {
    writer.message("Mission Control is not running.")
  }
  writer.done(ExitCode::success())
}

///|
/// Lines of cells, with each column lined up and two spaces between the columns.
fn columns(rows : Array[Array[String]]) -> Array[String] {
  let widths : Array[Int32] = []
  for row in rows {
    for i, cell in row {
      if i == widths.length() {
        widths.push(0)
      }
      widths[i] = widths[i].max(cell.length())
    }
  }
  rows.map(row => {
    row
    .mapi((i, cell) => cell + " ".repeat(widths[i] - cell.length()))
    .join("  ")
    .trim_end()
    .to_owned()
  })
}

///|
/// `stop`: stops the server of an instance.
async fn stop(
  host : Host,
  request : @request.InstanceRequest,
) -> Outcome raise @request.UsageError {
  let instance = Selection::of(request.instance, host.env_vars).name
  let writer = Writer::new(request.format)
  let stopped = host.launcher.stop(instance) catch {
    failure => return writer.launch_failure(failure)
  }
  match stopped {
    WasStopped =>
      writer.record(
        ServerStopped({ instance, was_running: true, }),
        "Mission Control stopped.",
      )
    WasNotRunning =>
      writer.record(
        ServerStopped({ instance, was_running: false, }),
        "Mission Control is not running.",
      )
  }
  writer.done(ExitCode::success())
}

///|
/// `serve`: runs the server until somebody stops it. It writes its lines while the
/// server runs. After a stop with Ctrl+C the process can write nothing, so a success has
/// no lines.
async fn serve(
  host : Host,
  request : @request.ServeRequest,
) -> Outcome raise @request.UsageError {
  let selection = Selection::of(request.instance, host.env_vars)
  let choice = port_choice(request.port, selection.name)
  let is_background = host.env_vars.get("MISSION_CONTROL_BACKGROUND") ==
    Some("1")
  let (permit, permit_warnings) = project_permit(host)
  // A server loads the extensions of each workspace with this permit, so the user learns
  // here that a setting of the permit has no effect.
  let place = host.search_place()
  for problem in permit_warnings {
    (host.write)(Stderr("Warning: \{place.format_problem(problem)}"))
  }
  host.launcher.serve(
    selection.name,
    choice,
    permit~,
    extension_host=host.extension_host,
    ready=server => {
      let version = server.version.to_string()
      // The output of a server in the background goes to its log, and the link gives
      // access to the server. So there is no link.
      if is_background {
        (host.write)(
          Stderr(
            "Mission Control \{version} is running at \{server.port.address().to_string()}.",
          ),
        )
        return
      }
      (host.write)(
        Stderr(
          "Mission Control \{version} is running. To stop it, press Ctrl+C.",
        ),
      )
      let writer = Writer::new(request.format)
      try host.ready_record(server, None) catch {
        // The server runs, and `web` can still make a link.
        failure => writer.message("mission-control: \{failure_text(failure)}")
      } noraise {
        ready => writer.record(WebReady(ready), ready.link)
      }
      for line in writer.lines {
        (host.write)(line)
      }
    },
  ) catch {
    failure =>
      return Writer::new(request.format).launch_failure(
        failure,
        command="serve",
        option=selection.option,
      )
  }
  { lines: [], exit: ExitCode::success(), }
}

///|
/// The text for a failure that needs no hint.
fn failure_text(failure : LaunchFailure) -> String {
  match failure {
    PortInUse(port) => "another program uses port \{port.to_int()}"
    NotStarted(reason~, ..) => "the server did not start. \{reason}"
    Refused(text)
    | UnsupportedCommand(text)
    | OwnedByOtherInstance(message=text, ..)
    | NotReachable(text)
    | NoRuntime(text) => text
    AlreadyRunning(server) =>
      "the instance \{server.instance.to_string()} already runs at \{server.port.address().to_string()}"
    Ended(reason) => "the server ended. \{reason}"
    NoBaseFolder(MissingVariable(variable)) =>
      "the environment variable \{variable} is not set"
    NoBaseFolder(NotAbsolute(variable~, value~)) =>
      "the environment variable \{variable} has the value '\{value}', which is not an absolute path"
    NotReadable(path~, reason~) => "\{path} cannot be read: \{reason}"
    DesktopMissing(..) => "the desktop app is not installed"
    DesktopNotStarted(path~, reason~) =>
      "the desktop app \{path} did not start: \{reason}"
  }
}

///|
/// The end of a command that a launcher could not do. `command` and `option` are for
/// the hints of a command that starts a server: `web` or `serve`.
fn Writer::launch_failure(
  self : Writer,
  failure : LaunchFailure,
  command~ : String = "web",
  option~ : String = "",
) -> Outcome {
  let text = failure_text(failure)
  match failure {
    PortInUse(_) =>
      self.fail(
        "\{text}. To use a free port: mission-control \{command}\{option} --port 0",
      )
    NoRuntime(_) =>
      self.fail(
        "\{text} To run the server in this terminal: mission-control serve\{option}",
      )
    DesktopMissing(asked~) => {
      self.fail(text) |> ignore
      if asked is Some(value) {
        self.message(
          "\{@core.desktop_variable} has the value '\{value}', and no app is there. It must be a complete path.",
        )
      }
      self.message("To install it: mission-control desktop install")
      self.message(
        "Use the same UI in your browser: mission-control web\{option}",
      )
      self.done(ExitCode::failure())
    }
    NotStarted(log=Some(log), ..) => {
      self.fail(text, path=log.path) |> ignore
      if log.last_lines.is_empty() {
        self.message("\{log.path} has no lines.")
      } else {
        self.message("The last lines of \{log.path}:")
        for line in log.last_lines {
          self.message("  \{line}")
        }
      }
      self.done(ExitCode::failure())
    }
    _ => self.fail(text)
  }
}
