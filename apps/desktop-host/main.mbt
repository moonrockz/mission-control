///|
/// Keeps `windows_subsystem.c` in the program.
extern "C" fn link_windows_subsystem() = "mission_control_link_windows_subsystem"

///|
/// How the program ends.
priv enum ExitCode {
  Success
  Failure
  Usage
}

///|
fn ExitCode::to_int(self : ExitCode) -> Int32 {
  match self {
    Success => 0
    Failure => 1
    Usage => 2
  }
}

///|
/// Runs the server or the window.
///
/// The end is always `@env.exit`. The search for a folder can need 40 seconds, and
/// nothing can cancel it, so the group `reads` would wait for it.
async fn main {
  link_windows_subsystem()
  if @env.args()[1:] is ["--build-identity"] {
    println(@contracts.build_description())
    return
  }
  @async.with_task_group(reads => {
    let exit = run(@env.args()[1:], reads)
    @env.exit(exit.to_int())
  })
}

///|
/// Does what the arguments say. The app has no console, so a failure of the window shows
/// in a message box. The server has nobody who looks at it, so its failure is a line for
/// its log.
async fn run(
  args : ArrayView[String],
  reads : @async.TaskGroup[Unit],
) -> ExitCode noraise {
  let command = @desktop.DesktopCommand::parse(args, platform) catch {
    error => {
      show_failure(error.message())
      return Usage
    }
  }
  match command {
    AnalysisWorker => {
      @server.run_analysis_worker(
        reads~,
        app_version=@contracts.version().to_string(),
      )
      Success
    }
    Serve(instance) => {
      serve(instance, reads) catch {
        AppFailure(text) => {
          write_line(text)
          return Failure
        }
      }
      Success
    }
    OpenWindow(instance~, folder~) =>
      open_window(instance, folder, reads) catch {
        AppFailure(text) => {
          show_failure(text)
          Failure
        }
      }
  }
}
