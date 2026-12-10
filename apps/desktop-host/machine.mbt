///|
/// The rules for the paths of this machine.
let platform : @core.Platform = match @async.platform {
  Windows => Windows
  MacOS => MacOs
  Linux => Linux
}

///|
/// The folder with the files of an instance.
fn instance_folder(
  instance : @app.InstanceName,
) -> @core.InstanceFolder raise AppFailure {
  let base = @core.BaseFolder::of_env(platform, @env.get_env_vars()) catch {
    error => raise base_failure(error)
  }
  base.instance(instance)
}

///|
/// The complete path of this program. The first argument can have only its name.
async fn program_path() -> @core.FolderPath raise AppFailure {
  let path = current_program()
  let real = @fs.realpath(path) catch { _ => path }
  @core.FolderPath::FolderPath(real, platform) catch {
    _ => raise AppFailure("The system gave '\{path}' as the path of this app.")
  }
}

///|
#cfg(platform="windows")
extern "C" fn current_program() -> String = "moonbit_rt_get_current_exe"

///|
#cfg(not(platform="windows"))
fn current_program() -> String {
  @utf8.decode_lossy(current_program_bytes())
}

///|
#cfg(not(platform="windows"))
extern "C" fn current_program_bytes() -> Bytes = "moonbit_rt_get_current_exe"

///|
/// The text of a file, or `None` without the file.
async fn read_if_there(
  path : @core.FolderPath,
) -> String? raise @desktop.InstanceError {
  Some(@fs.read_file(path.to_string()).text()) catch {
    @os_error.OSError(_) as error if error.is_ENOENT() => None
    error => raise FileNotReadable(path~, reason="\{error}")
  }
}

///|
/// The instance of this start: the one that the user asks for, or else the one that the
/// app was installed for, or else the one of its channel.
async fn select_instance(
  option : @app.InstanceName?,
  program : @core.FolderPath,
) -> @app.InstanceName raise @desktop.InstanceError {
  if @desktop.asked_instance(option, @env.get_env_vars()) is Some(instance) {
    return instance
  }
  let path = @desktop.installed_instance_path(program, platform)
  match read_if_there(path) {
    Some(text) =>
      @desktop.installed_instance(text) catch {
        error => raise InFile(path~, error)
      }
    None => @app.InstanceName::of_channel(@contracts.Channel::current())
  }
}

///|
/// Runs the server of an instance until a program stops it.
async fn serve(
  instance : @app.InstanceName,
  reads : @async.TaskGroup[Unit],
) -> Unit raise AppFailure {
  let options : @server.ServeOptions = {
    folder: instance_folder(instance),
    port: @core.PortChoice::for_desktop(instance),
    version: @contracts.version(),
  }
  let worker_starter : @server.Starter? = Some({
    program: program_path().to_string(),
    args: @desktop.DesktopCommand::AnalysisWorker.to_arguments(),
  }) catch {
    _ => None
  }
  @server.serve(options, reads~, worker_starter?, server => {
    write_line(
      "Mission Control \{server.version().to_string()} is running at \{server.address()}.",
    )
  }) catch {
    AlreadyRunning =>
      raise AppFailure("The instance \{instance.to_string()} already runs.")
    NotStarted(PortInUse(port)) =>
      raise AppFailure("Another program uses port \{port.to_int()}.")
    NotStarted(BadProjectFile(path~, message~)) =>
      raise AppFailure("\{path} cannot be used. \{message}")
    NotStarted(Other(reason)) | Ended(reason) => raise AppFailure(reason)
  }
}

///|
/// Tells Proton where its helper is on macOS. Proton makes the path from the file name of
/// the bundle, and the installation gives the bundle the name of its instance. A user can
/// also change the name.
async fn select_helper(program : @core.FolderPath) -> Unit noraise {
  guard @desktop.bundle_contents(program, platform) is Some(contents) &&
    @env.get_env_var(@desktop.subprocess_variable) is (None | Some("")) else {
    return
  }
  let names = @fs.readdir("\{contents.to_string()}/Frameworks") catch {
    // Proton says that it has no helper.
    _ => return
  }
  if @desktop.bundle_helper(contents, names) is Some(helper) {
    @env.set_env_var(@desktop.subprocess_variable, helper.to_string())
  }
}
