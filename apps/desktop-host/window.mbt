///|
/// Gives the server of one instance. It starts this program for a server that does not
/// run, so the app does not need the CLI.
priv struct ServerSource {
  folder : @core.InstanceFolder
  starter : @server.Starter
}

///|
/// Finds the server, or starts one that continues when the app ends. This can need 20
/// seconds.
async fn ServerSource::get(
  self : ServerSource,
) -> @server.RunningServer raise AppFailure {
  @server.find_or_start(self.folder, self.starter) catch {
    error => raise start_failure(error)
  }
}

///|
/// A link that opens the UI in a window, with the project when there is one.
async fn window_link(
  server : @server.RunningServer,
  project : @app.ProjectId?,
) -> String raise AppFailure {
  server.link(Desktop, project) catch {
    error => raise call_failure(error)
  }
}

///|
/// Records that the user opens the project, and shows it in a window that is open.
async fn show_folder(
  server : @server.RunningServer,
  folder : @core.FolderPath,
) -> @app.ProjectId raise AppFailure {
  try {
    let added = server.call(@app.add_project, {
      path: folder.to_string(),
      title: None,
      caption: None,
    })
    let project = server.call(@app.open_project, added.project.id)
    server.call(@app.show_project, { project: project.id, surface: Desktop, })
    |> ignore
    project.id
  } catch {
    error => raise call_failure(error)
  }
}

///|
/// The project of a start without a folder: the nearest project that contains the
/// working directory, or else the project that the user opened last.
async fn usual_project(
  server : @server.RunningServer,
  reads : @async.TaskGroup[Unit],
) -> @app.ProjectId? raise AppFailure {
  let projects = server.call(@app.list_projects, @proton_contract.EmptyRequest::{
  }) catch {
    error => raise call_failure(error)
  }
  let project = match working_folder() {
    Some(current) => {
      let path = @server.real_folder(current, reads~)
      let target = server.call(@app.resolve_launch_target, path.to_string()) catch {
        error => raise call_failure(error)
      }
      target.map(target => target.project)
    }
    None => None
  }
  match project {
    Some(project) => Some(project)
    None => @core.last_opened(projects).map(project => project.id)
  }
}

///|
/// The working directory, if it is a path that a project can have.
fn working_folder() -> @core.FolderPath? {
  guard @env.current_dir() is Some(text) else { None }
  Some(@core.FolderPath::FolderPath(text, platform)) catch {
    _ => None
  }
}

///|
/// Makes the home folder of the user the working directory. The window can be open for
/// days, and on Windows nobody can delete its working directory in this time.
extern "C" fn go_home() = "mission_control_go_home"

///|
/// Opens the window of an instance and waits until the user closes it. When the instance
/// has a window, the function shows the folder in it, brings it to the front and returns.
async fn open_window(
  option : @app.InstanceName?,
  folder : @core.FolderPath?,
  reads : @async.TaskGroup[Unit],
) -> ExitCode raise AppFailure {
  let program = program_path()
  let instance = select_instance(option, program) catch {
    error => raise AppFailure(error.message())
  }
  // The message box of a failure has the name also.
  name_program(instance)
  let source : ServerSource = {
    folder: instance_folder(instance),
    starter: {
      program: program.to_string(),
      args: @desktop.DesktopCommand::Serve(instance).to_arguments(),
    },
  }
  let server = source.get()
  // The server comes first, so it does not get the variable.
  select_helper(program)
  let start : WindowStart = match folder {
    Some(folder) => Recorded(show_folder(server, folder))
    None => Usual(usual_project(server, reads))
  }
  // Only `usual_project` reads the working directory of the user.
  go_home()
  let end = @async.now() + first_app_limit_millis
  for server = server {
    match run_app(instance, source, server, start, reads) {
      Ended(exit) => break exit
      NotReached(reason) => {
        guard @async.now() < end else {
          raise AppFailure("The window did not open. \{reason}")
        }
        @async.sleep(first_app_delay_millis)
      }
    }
    // The server can end in this time, and a link works only for its own server.
    continue source.get()
  }
}

///|
/// How long a start tries to reach the first app of the instance, or to become it. An app
/// that ends needs some seconds after its window closed, and refuses other starts until
/// then. One try can need 5 seconds.
let first_app_limit_millis : Int64 = 15_000L

///|
/// The time between two tries.
let first_app_delay_millis : Int32 = 200

///|
/// The project of a start.
priv enum WindowStart {
  /// The project of a folder. The server has the time of this open.
  Recorded(@app.ProjectId)
  /// The project of a start without a folder. The time of its open is recorded only
  /// when a window opens for it.
  Usual(@app.ProjectId?)
}

///|
/// The end of one try to open the window.
priv enum AppEnd {
  /// The user closed the window, another app has it, or it failed and the user knows it.
  Ended(ExitCode)
  /// Another app is the first one of the instance, and did not take this start. The text
  /// is the reason.
  NotReached(String)
}

///|
/// Runs the app of Proton one time, with a new link.
async fn run_app(
  instance : @app.InstanceName,
  source : ServerSource,
  server : @server.RunningServer,
  start : WindowStart,
  tasks : @async.TaskGroup[Unit],
) -> AppEnd raise AppFailure {
  let window = MainWindow(instance, source, server, tasks)
  let project = match start {
    Recorded(project) => Some(project)
    Usual(_) => None
  }
  let link = window_link(server, project)
  // Only the first app of an instance runs its setup. A later one brings the window of the
  // first one to the front and opens no project.
  let mut is_first = false
  let app = @proton.App(window_config(instance, server, link, tasks))
  app
  ..identifier(@desktop.app_identifier(instance))
  ..single_instance()
  ..commands(registrar => registrar.bind(@app.choose_folder, choose_folder), targets=[
    @proton.RendererTarget::entry_prefix(window_prefix),
  ])
  ..on_window_created(_ => set_window_icons())
  ..on_window_event((_, event) => {
    // A window that opens with the focus has no event `Focus`.
    if event is StateChanged({ focused: true, .. }) {
      focus_page()
    }
  })
  ..setup(_ => {
    is_first = true
    // The start of GTK changes the class, and no window is open yet.
    name_program(instance)
    watch_focus()
    if start is Usual(Some(project)) {
      // The window is more important than the time of the last open.
      ignore(server.call(@app.open_project, project)) catch {
        error => write_line(call_text(error))
      }
    }
  })
  .on_launch_input((context, _) => window.renew(context))
  if platform is MacOs {
    // macOS gives the shortcuts for the clipboard only to an app with this menu.
    app.menu(
      MenuBar(menus=[@proton.Menu::role(Edit), @proton.Menu::role(Window)]),
    )
  }
  app.run() catch {
    // After the setup, Proton shows its failure in a dialog.
    error if is_first => {
      write_line(error.message())
      return Ended(Failure)
    }
    // Proton has no other sign for this failure. `AppRunError` is the same for each
    // reason why the first app did not take the start.
    RuntimeOperationFailed(action="acquire app instance", ..) as error =>
      return NotReached(error.message())
    error => raise AppFailure("The window did not open. \{error.message()}")
  }
  Ended(Success)
}

///|
/// Opens the folder dialog of the system. `None` says that the user cancelled it.
async fn choose_folder(
  context : @command.CommandContext,
  _ : @proton_contract.EmptyRequest,
) -> @app.ChosenFolder {
  guard context.window() is Some(window) else {
    raise AppFailure("The window is closed.")
  }
  { path: window.choose_directory(Some("Select a project folder"), None), }
}

///|
/// The window with the UI of a server.
fn window_config(
  instance : @app.InstanceName,
  server : @server.RunningServer,
  link : String,
  tasks : @async.TaskGroup[Unit],
) -> @proton.WindowConfig {
  let pages = "\{server.address()}/"
  @proton.WindowConfig(
    @desktop.window_title(instance),
    Url(link),
    width=1200,
    height=800,
    web_contents_policy=WebContentsPolicy(
      new_window_handler=(_, request) => {
        // No external page ever runs in the privileged renderer.
        if @desktop.github_device_page(
            request.url,
            user_gesture=request.user_gesture,
          )
          is Some(page) {
          open_device_page(page, tasks) catch {
            _ => ()
          }
        }
        Deny
      },
      navigation_handler=(_, request) => {
        // The page has native rights, so no other page opens in the window.
        if request.url.has_prefix(pages) {
          Allow
        } else {
          Deny
        }
      },
    ),
  )
}

///|
/// The approval view also shows the address if no browser is installed.
async fn open_device_page(
  page : String,
  tasks : @async.TaskGroup[Unit],
) -> Unit {
  let (program, args) = match platform {
    Windows => {
      guard @env.get_env_var("SystemRoot") is Some(root) else { return }
      let folder = @core.FolderPath(root, platform)
      let exe = @core.FolderPath::resolve("System32\\rundll32.exe", folder)
      (exe.to_string(), ["url.dll,FileProtocolHandler", page])
    }
    MacOs => ("/usr/bin/open", [page])
    Linux => ("/usr/bin/xdg-open", [page])
  }
  let null_device = if platform is Windows { "NUL" } else { "/dev/null" }
  let input = @process.redirect_from_file(null_device)
  let output = @process.redirect_to_file(null_device)
  let pid = @process.spawn_orphan(
    program,
    args,
    stdin=input,
    stdout=output,
    stderr=output,
    no_console_window=true,
  )
  // Unix keeps the exit status until the parent collects it. xdg-open can
  // live as long as the browser, so the window must not wait for it.
  if platform is (MacOs | Linux) {
    tasks.spawn_bg(no_wait=true, allow_failure=true, () => {
      ignore(@process.wait_pid(pid))
    })
  }
}

///|
/// Gives the windows of this app the icon of its program on Windows. macOS takes the icon
/// from the package, and `name_program` gives it on Linux.
extern "C" fn set_window_icons() = "mission_control_set_window_icons"

///|
/// Gives the windows on Linux the identifier of the app as their class and as the name of
/// their icon. The desktop finds the `.desktop` file of an instance with it. The default is
/// the name of the program, which is the same for each instance. It changes only windows that
/// open later, and does nothing on the other systems.
fn name_program(instance : @app.InstanceName) -> Unit {
  set_program_name(@utf8.encode("\{@desktop.app_identifier(instance)}\u{0}"))
}

///|
#borrow(name)
extern "C" fn set_program_name(name : Bytes) = "mission_control_set_program_name"

///|
/// Gives the keyboard to the page of the window that has the focus. On Linux, the page has
/// its own window in the one of GTK, and Proton leaves the focus on the outer one. The page
/// then gets a key only while the pointer is over it. It does nothing on the other systems.
extern "C" fn focus_page() = "mission_control_focus_page"

///|
/// Gives the keyboard to the page each time when the outer window gets it on Linux. Proton
/// has no event for this when the window had the focus before. Call it one time, after the
/// start of GTK. It does nothing on the other systems.
extern "C" fn watch_focus() = "mission_control_watch_focus"

///|
/// The start of the ID of each window. Each such window has the folder dialog.
let window_prefix : String = "main"

///|
/// The window of this app and the server that gave its page.
priv struct MainWindow {
  instance : @app.InstanceName
  source : ServerSource
  tasks : @async.TaskGroup[Unit]
  mut server : @server.RunningServer
  /// Proton gives the first window the ID `main`.
  mut id : String
  mut number : Int32
  mut is_busy : Bool
}

///|
fn MainWindow::MainWindow(
  instance : @app.InstanceName,
  source : ServerSource,
  server : @server.RunningServer,
  tasks : @async.TaskGroup[Unit],
) -> MainWindow {
  {
    instance,
    source,
    server,
    tasks,
    id: window_prefix,
    number: 1,
    is_busy: false,
  }
}

///|
/// Gives a page that works after the user starts the app again. Proton already brought
/// the window to the front.
///
/// When the server of the page ended, the page says so and does not change. The function
/// then opens a window on the server that runs now, because Proton gives the folder
/// dialog only to the address with which a window opens.
async fn MainWindow::renew(
  self : MainWindow,
  context : @proton.ApplicationContext,
) -> Unit noraise {
  // Two starts at the same time need one new window.
  guard !self.is_busy else { return }
  self.is_busy = true
  defer {
    self.is_busy = false
  }
  let is_alive = try self.server.views() catch {
    _ => false
  } noraise {
    _ => true
  }
  guard !is_alive else { return }
  self.replace(context) catch {
    AppFailure(text) => show_failure(text)
    // The user closed the app.
    @proton.WindowSessionError::ApplicationQuitting
    | @proton.WindowSessionError::Cancelled => ()
    error => show_failure("The window did not open. \{error}")
  }
}

///|
/// Opens a window on the server that runs now, and closes the old one.
async fn MainWindow::replace(
  self : MainWindow,
  context : @proton.ApplicationContext,
) -> Unit {
  let server = self.source.get()
  let projects = server.call(@app.list_projects, @proton_contract.EmptyRequest::{
  }) catch {
    error => raise call_failure(error)
  }
  // A start with a folder recorded that the user opened its project.
  let project = @core.last_opened(projects).map(project => project.id)
  let link = window_link(server, project)
  let number = self.number + 1
  let id = "\{window_prefix}-\{number}"
  let windows = context.windows()
  let window = windows.create(
    id,
    window_config(self.instance, server, link, self.tasks),
  )
  let old = windows.find(self.id)
  self.server = server
  self.id = id
  self.number = number
  window.show()
  window.focus()
  if old is Some(old) {
    old.close()
  }
}
