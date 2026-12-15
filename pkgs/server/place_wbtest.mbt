///|
/// A home folder, and the machine that the servers of a test get. The clock stands
/// still until the test changes it.
priv struct Place {
  /// The folder of the test. The home folder and the projects are in it.
  folder : String
  machine : ServerRuntime
  /// The time in milliseconds.
  clock : Ref[Int64]
  /// The folder checks and the searches. A held folder does not answer, also when
  /// its task is cancelled.
  checks : Checks
  searches : Checks
  logs : Array[String]
}

///|
/// A folder action that a cancellation does not end, as an action of the system.
async fn slow(
  checks : Checks,
  folder : @core.FolderPath,
) -> @app.FolderState noraise {
  @async.protect_from_cancel(() => checks.check(folder)) catch {
    _ => Missing
  }
}

///|
/// Runs a test with an empty home folder.
async fn with_place(
  run : async (Place) -> Unit,
  drain_limit~ : Duration = Duration(5000),
) -> Unit {
  with_limited_folder("mc-serve-", async fn(folder) {
    @async.with_task_group(async fn(group) {
      let clock = Ref(1_764_720_000_000L)
      let checks = Checks()
      let searches = Checks()
      defer {
        checks.held.clear()
        searches.held.clear()
      }
      let logs = []
      run({
        folder,
        clock,
        checks,
        searches,
        logs,
        machine: {
          issue_source: @core.GhCliSource::{ },
          action_source: @core.GhCliSource::{ },
          discussion_source: @core.GhCliSource::{ },
          project_item_source: @core.GhCliSource::{ },
          states: FolderStates(
            group,
            check=folder => slow(checks, folder),
            find=async fn(text) raise Refusal {
              let path = @core.FolderPath(text, test_platform()) catch {
                _ => raise Refusal("no path")
              }
              ignore(slow(searches, path))
              canonical_folder(text)
            },
            limit=Duration(100),
          ),
          machine: FakeMachine::FakeMachine() as &Machine,
          backends: default_backends(),
          derivers: default_derivers(),
          source_adapters: @core.default_source_adapters(),
          mount_providers: @core.default_mount_providers(),
          host_env: @core.HostEnv::empty(test_platform()),
          extensions: ServerExtensions(),
          worker_starter: None,
          mcp_starter: None,
          worker_policy: @core.AnalysisPoolPolicy::default(),
          now: () => {
            @app.UnixMillis::UnixMillis(clock.val) catch {
              _ => abort("not a time")
            }
          },
          log: text => logs.push(text),
          lock_limit: Duration(100),
          drain_limit,
          after_proposal_staged_hook: None,
          after_proposal_rename_hook: None,
          tool_tokens: ToolTokens::empty(),
          test_provider_runner: None,
        },
      })
    })
  })
}

///|
/// The options of a server in the home folder of the place.
fn Place::options(
  self : Place,
  instance~ : String = "dev",
  port~ : @core.PortChoice = Free,
) -> ServeOptions raise {
  let home = { "MISSION_CONTROL_HOME": below(self.folder, "home") }
  {
    folder: @core.BaseFolder::of_env(test_platform(), home).instance(
      @app.InstanceName::InstanceName(instance),
    ),
    port,
    version: @contracts.Version::Version("1.2.3"),
  }
}

///|
/// Runs a server while `run` runs. `run` gets the server and the task of `serve`.
/// Then the server ends as after Ctrl+C.
async fn Place::serve(
  self : Place,
  options : ServeOptions,
  run : async (RunningServer, @async.Task[Unit]) -> Unit,
) -> Unit {
  let started : @aqueue.Queue[RunningServer] = @aqueue.Queue(kind=Unbounded)
  @async.with_task_group(group => {
    let serving = group.spawn(() => {
      serve_with(options, self.machine, running => {
        ignore(started.try_put(running) catch { _ => false })
      })
    })
    run(started.get(), serving)
    serving.cancel()
  })
}

///|
/// Runs a test with one server of the instance `dev`.
async fn with_server(run : async (Place, RunningServer) -> Unit) -> Unit {
  with_place(place => {
    place.serve(place.options(), (running, _) => run(place, running))
  })
}

///|
/// The failure of a server that does not start.
async fn Place::start_failure(
  self : Place,
  options : ServeOptions,
) -> ServeError {
  try serve_with(options, self.machine, _ => ()) catch {
    error => error
  } noraise {
    _ => fail("the server started and stopped")
  }
}

///|
/// The record in `server.json`.
async fn record_of(options : ServeOptions) -> @core.ServerRecord {
  @core.ServerRecord::of_text(@fs.read_file(options.folder.record()).text())
}

///|
/// Makes a folder for a project, and gives its path.
async fn Place::make(self : Place, name : String) -> String {
  let path = below(self.folder, name)
  @fs.mkdir(path)
  path
}
