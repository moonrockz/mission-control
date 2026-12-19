///|
/// The reason why a server ended when nobody stopped it.
#derive(Eq, Debug)
pub(all) suberror ServeError {
  /// Another server of the instance runs. It did not change.
  AlreadyRunning
  /// The server did not start. `server.json` has the same reason, if the server
  /// could write it.
  NotStarted(@core.StartFailure)
  /// The server ran, and then the system gave no new connection for a minute. The
  /// text is the reason of the system.
  Ended(String)
}

///|
/// How to run a server.
#derive(Eq, Debug)
pub(all) struct ServeOptions {
  folder : @core.InstanceFolder
  port : @core.PortChoice
  version : @contracts.Version
}

///|
/// What a server gets from the machine, and its limits.
priv struct ServerRuntime {
  github_store : GitHubStore?
  states : FolderStates
  work_sources : WorkSources
  machine : &Machine
  backends : @core.Backends
  derivers : @core.MetadataDerivers
  source_adapters : @core.SourceAdapters
  mount_providers : @core.MountProviders
  host_env : @core.HostEnv
  /// The permit and the host for the extensions of the workspaces.
  extensions : ServerExtensions
  /// Optional starter for supervised child analysis worker processes.
  worker_starter : Starter?
  /// Optional starter for the native `mission-control mcp` child adapter (CFG-1).
  mcp_starter : Starter?
  worker_policy : @core.AnalysisPoolPolicy
  now : () -> @app.UnixMillis
  /// Writes a line of the log.
  log : async (String) -> Unit noraise
  /// How long a start waits for the lock of the instance.
  lock_limit : Duration
  /// How long a stop waits for the open calls.
  drain_limit : Duration
  /// Optional white-box test hook invoked right after staging a proposal temp
  /// file and before the final pre-rename containment/fingerprint verification.
  after_proposal_staged_hook : (async (String) -> Unit raise Refusal)?
  /// Optional white-box test hook invoked right after atomic proposal rename
  /// and before committing `ProposalApplied` to simulate mid-apply crashes.
  after_proposal_rename_hook : ((String) -> Unit raise Refusal)?
  /// Shared in-memory table of turn-scoped hosted tool tokens (SEC-1).
  tool_tokens : ToolTokens
  /// Optional white-box test provider runner hook for deterministic MCP /
  /// Non-MCP bridge testing.
  test_provider_runner : (async (
    @agents_core.TurnRequest,
    (@agents_core.AgentStreamItem) -> Unit,
    async () -> Unit,
  ) -> @agents_core.TurnOutcome)?
}

///|
/// How long a stop waits for the last replies to control requests. The HTTP server
/// does not say when a reply went out, and its end cuts a reply that did not.
let reply_limit : Duration = Duration(100)

///|
/// Runs the server of an instance, and returns after its stop. A view, a control
/// request or a cancellation, such as Ctrl+C, stops the server. The open calls
/// have 5 seconds to finish. Then the server releases its port, removes
/// `server.json` and releases its lock.
///
/// `ready` gets the server when it answers requests. The stop cancels `ready`.
///
/// `reads` is the task group of the folder reads. The system can need 40 seconds
/// for a folder on a network share that is off, and nothing can cancel the read.
/// `serve` does not wait for it, but the group does, and so does the end of
/// `main`. So the caller ends the process with `@env.exit` when `serve` returns:
///
/// ```mbt nocheck
/// @async.with_task_group(reads => {
///   serve(options, reads~, running => {
///     @stdio.stdout.write("\{running.address()}\n") catch { _ => () }
///   })
///   @env.exit(0)
/// })
/// ```
///
/// Do not use `println` in `ready`. A native program keeps its text while the output
/// is a file or a pipe.
///
/// With `MISSION_CONTROL_BACKGROUND=1` in the environment, only `SIGTERM` cancels
/// the program. `find_or_start` starts it so that it ignores the signals of a terminal.
/// If another signal comes, the system ends the process at once, as in a crash, and the
/// next start removes the old files.
///
/// `extensions` has the permit `extensions.project` and the extension host of the program
/// that starts the server. The options are a value, and a host is not, so it is not in
/// them. Without it, the server has the permit `deny` and no host.
///
/// Supply `worker_pool_size` for fixed modulo routing. Otherwise the server
/// uses `worker_policy`. Without a starter, analysis remains in-process.
/// The host may supply its own managed `github_store`. Keep it stable for
/// the lifetime of the instance. Without one, verification is temporary.
pub async fn[X] serve(
  options : ServeOptions,
  ready : async (RunningServer) -> Unit noraise,
  reads~ : @async.TaskGroup[X],
  github_store? : GitHubStore,
  issue_source~ : &@core.IssueSource = @core.GhCliSource::{ },
  action_source~ : &@core.ActionSource = @core.GhCliSource::{ },
  discussion_source~ : &@core.DiscussionSource = @core.GhCliSource::{ },
  project_item_source~ : &@core.ProjectItemSource = @core.GhCliSource::{ },
  counterpart_sources~ : @core.CounterpartSources = @core.CounterpartSources::standard(),
  trigger_sources~ : TriggerSourcePorts = TriggerSourcePorts(),
  trigger_host? : TriggerHost,
  trigger_session? : &TriggerSession,
  extensions~ : ServerExtensions = ServerExtensions(),
  worker_starter? : Starter,
  mcp_starter? : Starter,
  worker_pool_size? : @core.PoolSize,
  worker_policy~ : @core.AnalysisPoolPolicy = @core.AnalysisPoolPolicy::default(),
  authority_verifier~ : &ActorAuthorityVerifier = default_actor_authority_verifier(),
) -> Unit raise ServeError {
  if @env.get_env_var("MISSION_CONTROL_BACKGROUND") == Some("1") {
    @signal.set_global_cancellation_signals([SIGTERM])
  }
  let runtime : ServerRuntime = {
    github_store,
    work_sources: WorkSources(
      issue_source~,
      action_source~,
      discussion_source~,
      project_item_source~,
      counterparts=counterpart_sources,
    ),
    states: FolderStates(reads),
    machine: RealMachine::RealMachine(reads) as &Machine,
    backends: default_backends(),
    derivers: default_derivers(),
    source_adapters: @core.default_source_adapters(),
    mount_providers: @core.default_mount_providers(),
    host_env: host_env_snapshot(),
    extensions,
    worker_starter,
    mcp_starter,
    worker_policy: analysis_pool_policy(worker_policy, worker_pool_size),
    now: system_time,
    log: write_log,
    lock_limit: Duration(1000),
    drain_limit: Duration(5000),
    after_proposal_staged_hook: None,
    after_proposal_rename_hook: None,
    tool_tokens: ToolTokens::empty(),
    test_provider_runner: None,
  }
  serve_with(
    options,
    runtime,
    ready,
    trigger_sources~,
    trigger_host?,
    trigger_session?,
    authority_verifier~,
  )
}

///|
/// Snapshots the host platform and environment variables once at server startup.
fn host_env_snapshot() -> @core.HostEnv {
  {
    platform: machine_platform(),
    system_config_dir: None,
    user_config_dir: None,
    env_vars: ReadOnlyArray::from_iter(@env.get_env_vars().iter()),
  }
}

///|
/// The time of the system.
fn system_time() -> @app.UnixMillis {
  @app.UnixMillis::UnixMillis(@env.now().reinterpret_as_int64()) catch {
    _ => abort("the clock is before 1970")
  }
}

///|
/// Writes a line to the standard error. The system has it at once, also when the
/// process ends without a stop. `println` keeps its text for a time when the output
/// is a file, so the last lines of `server.log` would not be there.
async fn write_log(text : String) -> Unit noraise {
  @stdio.stderr.write("\{text}\n") catch {
    // There is no other place to write to.
    _ => ()
  }
}

///|
/// Runs a server on a machine.
async fn serve_with(
  options : ServeOptions,
  machine : ServerRuntime,
  ready : async (RunningServer) -> Unit noraise,
  trigger_sources~ : TriggerSourcePorts = TriggerSourcePorts(),
  trigger_host? : TriggerHost,
  trigger_session? : &TriggerSession,
  authority_verifier~ : &ActorAuthorityVerifier = default_actor_authority_verifier(),
) -> Unit raise ServeError {
  // After a cancellation, `handle_cancellation` gives `None`, so this function
  // returns, and the caller can end the process.
  (@async.handle_cancellation(() => {
    serve_instance(
      options,
      machine,
      ready,
      trigger_sources,
      trigger_host?,
      trigger_session?,
      authority_verifier~,
    )
  })
  |> ignore) catch {
    AlreadyRunning => raise AlreadyRunning
    NotStarted(failure) => raise NotStarted(failure)
    Ended(reason) => raise Ended(reason)
    error => raise NotStarted(Other(reason_of(error)))
  }
}

///|
async fn serve_instance(
  options : ServeOptions,
  machine : ServerRuntime,
  ready : async (RunningServer) -> Unit noraise,
  trigger_sources : TriggerSourcePorts,
  trigger_host? : TriggerHost,
  trigger_session? : &TriggerSession,
  authority_verifier~ : &ActorAuthorityVerifier = default_actor_authority_verifier(),
) -> Unit {
  let folder = options.folder
  make_private_folder(folder.path())
  let lock = take_lock(folder, machine.lock_limit)
  defer lock.close()
  // Release ownership after record cleanup, even if another descriptor still
  // refers to the same open file when the server returns.
  defer lock.unlock()
  let (site, hub) = open_server(
    options,
    machine,
    trigger_host?,
    trigger_session?,
    authority_verifier~,
  ) catch {
    error => raise record_failure(folder, machine, error)
  }
  defer @async.protect_from_cancel(() => remove_record(folder, machine.log))
  let running = {
    folder,
    version: options.version,
    port: hub.port,
    secret: site.login.secret,
  }
  @async.with_task_group(group => {
    // Only the stop ends this task. The group waits for it, also when the group is
    // cancelled.
    group.spawn_bg(() => {
      @async.protect_from_cancel(() => {
        run_until_stop(
          site,
          hub,
          machine.drain_limit,
          trigger_sources~,
          worker_starter=machine.worker_starter,
          worker_policy=machine.worker_policy,
        )
      })
    })
    group.spawn_bg(no_wait=true, () => {
      // A cancellation ends the wait and then asks for the stop.
      defer site.stop.request()
      site.stop.wait()
    })
    group.spawn_bg(no_wait=true, () => ready(running))
  })
}

///|
/// Writes the failure of a start to the record, and gives it as the error of
/// `serve`. A program that waits for the server then knows the reason at once.
async fn record_failure(
  folder : @core.InstanceFolder,
  machine : ServerRuntime,
  error : Error,
) -> ServeError noraise {
  let failure : @core.StartFailure = match error {
    NotStarted(failure) => failure
    InUse(port) => PortInUse(port)
    NoBind(reason) => Other(reason)
    error => Other(reason_of(error))
  }
  let record : @core.ServerRecord = Failed(at=(machine.now)(), failure~)
  write_private(folder.record(), record.to_text()) catch {
    error =>
      (machine.log)("\{folder.record()} is not written: \{reason_of(error)}")
  }
  NotStarted(failure)
}

///|
/// Removes the record of a server that ended.
async fn remove_record(
  folder : @core.InstanceFolder,
  log : async (String) -> Unit noraise,
) -> Unit noraise {
  remove_made(folder.record()) catch {
    error => log("\{folder.record()} is not removed: \{reason_of(error)}")
  }
}

///|
/// Takes the lock of an instance. The server unlocks it on shutdown. The system
/// also releases it after a crash. A start waits briefly for a server that stops. It
/// does not wait for a server that answers: a second start would then become the server
/// when the user stops the first one.
async fn take_lock(folder : @core.InstanceFolder, limit : Duration) -> @fs.File {
  let file = @fs.open(
    folder.lock(),
    mode=ReadWrite,
    create_mode=OpenOrCreate,
    permission=private_file_mode,
  )
  errdefer file.close()
  let end = limit.after(@async.now())
  while !file.try_lock(Exclusive) {
    // A look can need a second, and the server can end in that time. So the loop tries
    // the lock after each look, also when the time is over.
    guard @async.now() < end && !(look_at(folder) is Found(Answers(_))) else {
      raise AlreadyRunning
    }
    @async.sleep(look_delay.millis())
  }
  file
}

///|
/// Reads the files of the instance, listens on the port, and writes the record. The
/// caller has the lock.
async fn open_server(
  options : ServeOptions,
  machine : ServerRuntime,
  trigger_host? : TriggerHost,
  trigger_session? : &TriggerSession,
  authority_verifier~ : &ActorAuthorityVerifier = default_actor_authority_verifier(),
) -> (Site, HubServer) {
  let folder = options.folder
  remove_left_files(folder, machine.log)
  // The record of the last server is not correct now.
  remove_made(folder.record())
  let projects = read_projects(folder)
  let fresh_instance = projects.entries().is_empty() &&
    !(@fs.exists(folder.projects()) catch { _ => true })
  let secret = new_secret()
  let views = Views()
  let stop = StopRequest()
  let bound_address : Ref[String] = Ref("")
  let site : Ref[Site?] = Ref(None)
  let view_count_of = (n : Int32) => {
    @app.ViewCount(n) catch {
      _ => @app.ViewCount::zero()
    }
  }
  let list_activity_cb : async () -> @app.ActivityMonitorSnapshot noraise = () => {
    let self_name = folder.name()
    let servers : Array[@app.RunningInstanceEntry] = [
      {
        instance: self_name,
        is_current: true,
        state: Running(
          version=options.version,
          address=bound_address.val,
          total_views=view_count_of(views.count()),
          browser_views=view_count_of(views.count_of(Browser)),
          desktop_views=view_count_of(views.count_of(Desktop)),
        ),
      },
    ]
    let found = find_all(folder.base()) catch { _ => [] }
    for item in found {
      match item {
        Answers(srv) => {
          let name = srv.instance()
          if name == self_name {
            continue
          }
          let (total, browser, desktop) = srv.view_counts() catch {
            _ => (0, 0, 0)
          }
          servers.push({
            instance: name,
            is_current: false,
            state: Running(
              version=srv.version(),
              address=srv.address(),
              total_views=view_count_of(total),
              browser_views=view_count_of(browser),
              desktop_views=view_count_of(desktop),
            ),
          })
        }
        Silent(name) =>
          if name != self_name {
            servers.push({ instance: name, is_current: false, state: Silent, })
          }
        NewerFormat(name, fmt) =>
          if name != self_name {
            servers.push({
              instance: name,
              is_current: false,
              state: NewerFormat(fmt),
            })
          }
      }
    }
    {
      current_instance: self_name,
      servers: ReadOnlyArray::from_array(servers),
      clients: views.clients(),
    }
  }
  let stop_instance_cb : async (@app.InstanceName) -> @app.StopInstanceResult noraise = target => {
    if target == folder.name() {
      views.publish(@app.app_stopping.name(), @app.Stopping::{ }.to_json())
      stop.request()
      return {
        instance: target,
        stopped: true,
        message: "Stopping current server instance \{target.to_string()}.",
      }
    }
    match find(folder.base().instance(target)) {
      None =>
        {
          instance: target,
          stopped: true,
          message: "Instance \{target.to_string()} is already stopped.",
        }
      Some(Answers(srv)) =>
        try {
          srv.stop()
          {
            instance: target,
            stopped: true,
            message: "Stopped server instance \{target.to_string()}.",
          }
        } catch {
          Refused(reason)
          | UnsupportedCommand(reason)
          | OwnedByOtherInstance(message=reason, ..)
          | NotReachable(reason)
          | BadReply(reason) =>
            {
              instance: target,
              stopped: false,
              message: "Could not stop \{target.to_string()}: \{reason}",
            }
        }
      Some(Silent(_)) =>
        {
          instance: target,
          stopped: false,
          message: "Instance \{target.to_string()} holds the lock but did not respond to control requests.",
        }
      Some(NewerFormat(_, fmt)) =>
        {
          instance: target,
          stopped: false,
          message: "Instance \{target.to_string()} uses newer server.json format \{fmt}.",
        }
    }
  }
  let launch_link_cb : async (@app.InstanceName) -> String raise Refusal = target => {
    if target == folder.name() {
      match site.val {
        Some(current_site) => {
          let url = current_site.login.issue({
            surface: Browser,
            project: None,
          }) catch {
            err =>
              raise Refusal("Could not create launch link: \{reason_of(err)}")
          }
          current_site.app.record_auth_diagnostic(LinkIssued(Browser))
          url
        }
        None => raise Refusal("Server is still starting.")
      }
    } else {
      match find(folder.base().instance(target)) {
        Some(Answers(srv)) =>
          srv.link(Browser, None) catch {
            Refused(reason)
            | UnsupportedCommand(reason)
            | OwnedByOtherInstance(message=reason, ..)
            | NotReachable(reason)
            | BadReply(reason) =>
              raise Refusal("Could not open \{target.to_string()}: \{reason}")
          }
        Some(Silent(_)) =>
          raise Refusal(
            "Instance \{target.to_string()} holds the lock but did not respond.",
          )
        Some(NewerFormat(_, fmt)) =>
          raise Refusal(
            "Instance \{target.to_string()} uses newer server.json format \{fmt}.",
          )
        None => raise Refusal("Instance \{target.to_string()} is not running.")
      }
    }
  }
  let app = App(
    folder,
    options.version,
    projects,
    demo_area=repository_area(folder.demos()),
    github_vault=GitHubVault(store?=machine.github_store),
    fresh_instance~,
    states=machine.states,
    trigger_session?,
    work_sources=machine.work_sources,
    machine=machine.machine,
    backends=machine.backends,
    derivers=machine.derivers,
    source_adapters=machine.source_adapters,
    mount_providers=machine.mount_providers,
    host_env=machine.host_env,
    extensions=machine.extensions,
    authority_verifier~,
    publish=(name, payload) => views.publish(name, payload),
    publish_diagnostic=entry => {
      views.publish(@app.diagnostic_recorded.name(), entry.to_json())
    },
    has_view=surface => views.has(surface),
    view_count=() => views.count(),
    list_activity=Some(list_activity_cb),
    stop_instance=Some(stop_instance_cb),
    instance_launch_link=Some(launch_link_cb),
    stop=() => stop.request(),
    now=machine.now,
    diagnostic_now=Some(machine.now),
  )
  let triggers = match trigger_host {
    None => None
    Some(host) => {
      guard trigger_session is None else { raise ControlRefused }
      let runtime = TriggerRuntime(app, host)
      app.agent_feedback.val = Some(runtime.improvements)
      Some(runtime)
    }
  }
  app.agents.after_proposal_staged_hook.val = machine.after_proposal_staged_hook
  app.agents.after_proposal_rename_hook.val = machine.after_proposal_rename_hook
  app.agents.tool_tokens.val = machine.tool_tokens
  app.agents.mcp_starter.val = machine.mcp_starter
  app.agents.bound_address.val = bound_address
  app.agents.record_diagnostic_cb.val = Some((name, summary) => {
    app.record_diagnostic(
      source=ServerLifecycle,
      severity=Warn,
      name~,
      summary~,
    )
  })
  app.agents.call_tool_cb.val = Some(async fn(name, wire_req) {
    app.invoke_operation(name, wire_req)
  })
  app.agents.test_provider_runner.val = machine.test_provider_runner
  app.agents.publish_run_nonce()
  let hub = listen(options.port, port => {
    HubServer::bind(port, views~, commands=app.operation_names(), handlers=port => {
      bound_address.val = port.address().to_string()
      let made = Site::{
        app,
        github: GitHubAttempts(),
        triggers,
        login: Login(
          folder.name(),
          port~,
          secret~,
          now=machine.now,
          tool_tokens=machine.tool_tokens,
        ),
        views,
        stop,
        log: machine.log,
        calls: 0,
        idle: Cond(),
      }
      site.val = Some(made)
      made.handlers()
    })
  })
  errdefer @async.protect_from_cancel(() => hub.stop(Duration(0)))
  app.record_diagnostic(
    source=ServerLifecycle,
    severity=Info,
    name="server_started",
    summary="Listening on \{hub.port.address().to_string()}",
  )
  let record : @core.ServerRecord = Running(
    port=hub.port,
    version=options.version,
    secret~,
  )
  write_private(folder.record(), record.to_text())
  (site.val.unwrap(), hub)
}

///|
/// Listens on the port that the options choose.
async fn listen(
  choice : @core.PortChoice,
  bind : async (@core.Port?) -> HubServer,
) -> HubServer {
  match choice {
    Free => bind(None)
    Fixed(port) => bind(Some(port))
    Preferred(port) =>
      bind(Some(port)) catch {
        InUse(_) | NoBind(_) => bind(None)
        error => raise error
      }
  }
}

///|
/// Reads the project file. The list is empty when there is no file. This function
/// never changes the file.
async fn read_projects(folder : @core.InstanceFolder) -> @core.ProjectList {
  let path = folder.projects()
  let bad = message => ServeError::NotStarted(BadProjectFile(path~, message~))
  let text = @fs.read_file(path).text() catch {
    @os_error.OSError(_) as error if error.is_ENOENT() =>
      return @core.ProjectList::empty()
    @os_error.OSError(_) as error => raise bad(reason_of(error))
    _ => raise bad("The file is not UTF-8 text.")
  }
  @core.ProjectList::of_file_text(text, folder.platform()) catch {
    Damaged(reason) => raise bad("The file is damaged: \{reason}")
    NewerFormat(format) =>
      raise bad(
        "The file has the format \{format}, which this version does not know.",
      )
  }
}

///|
/// Handles requests until the stop. Then it lets the open calls finish, and closes
/// the server.
async fn run_until_stop(
  site : Site,
  hub : HubServer,
  drain_limit : Duration,
  trigger_sources~ : TriggerSourcePorts = TriggerSourcePorts(),
  worker_starter~ : Starter? = None,
  worker_policy~ : @core.AnalysisPoolPolicy = @core.AnalysisPoolPolicy::default(),
) -> Unit {
  let failure : Ref[Error?] = Ref(None)
  @async.with_task_group(group => {
    site.app.agents.set_spawner(task => group.spawn_bg(no_wait=true, task))
    site.app.capture_legacy_pins()
    if site.triggers is Some(runtime) {
      for entry in site.app.projects.entries() {
        ignore(runtime.recover_trials(entry.id))
      }
    }
    let observer = group.spawn(no_wait=true, () => {
      site.app.observe_triggers(trigger_sources, runtime?=site.triggers)
    })
    // A slow provider cannot interrupt the observer's elapsed-time samples.
    // A single worker also keeps recovery separate from in-flight calls.
    let evidence_worker = group.spawn(no_wait=true, () => {
      if site.triggers is Some(runtime) {
        runtime.observe_improvements()
      }
    })
    let trigger_worker = group.spawn(no_wait=true, () => {
      guard site.triggers is Some(runtime) else { return }
      while !@async.is_being_cancelled() {
        runtime.wake.wait()
        runtime.pump()
      }
    })
    let worker_pool : WorkerPool? = match worker_starter {
      Some(starter) => {
        let pool = WorkerPool::from_starter(
          group,
          starter,
          app_version=site.app.version.to_string(),
          policy=worker_policy,
          now=site.app.now,
          log=site.log,
        )
        site.app.worker_pool.val = Some(pool)
        Some(pool)
      }
      None => None
    }
    group.spawn_bg(() => {
      hub.run(site.log) catch {
        error => failure.val = Some(error)
      }
      site.stop.request()
    })
    // Drop idle reviews and credentials even when the initiating tab closed.
    // Cleanup may wait for a locked keyring. Serve local requests meanwhile.
    let recovery = group.spawn(no_wait=true, () => {
      ignore(site.app.cleanup_github_store())
    })
    let expiry = group.spawn(no_wait=true, () => {
      while !@async.is_being_cancelled() {
        @async.sleep(1000)
        site.github.expire()
      }
    })
    site.stop.wait()
    recovery.cancel()
    expiry.cancel()
    site.github.live.clear()
    observer.cancel()
    evidence_worker.cancel()
    trigger_worker.cancel()
    evidence_worker.wait() catch {
      @async.WaitedTaskAlreadyCancelled => ()
      err => failure.val = Some(err)
    }
    trigger_worker.wait() catch {
      @async.WaitedTaskAlreadyCancelled => ()
      err => failure.val = Some(err)
    }
    observer.wait() catch {
      @async.WaitedTaskAlreadyCancelled => ()
      err => failure.val = Some(err)
    }
    if failure.val is Some(error) {
      site.app.agents.shutdown(drain_limit)
      site.app.live_runs.close()
      site.app.workflow_ledger.close()
      if worker_pool is Some(pool) {
        pool.shutdown()
      }
      raise Ended(reason_of(error))
    }
    let end = drain_limit.after(@async.now())
    site.app.agents.shutdown(drain_limit)
    site.app.live_runs.close()
    site.app.workflow_ledger.close()
    site.finish_calls(Duration::between(@async.now(), end))
    if worker_pool is Some(pool) {
      pool.shutdown()
    }
    @async.sleep(reply_limit.millis())
    hub.stop(Duration::between(@async.now(), end))
  })
}

///|
pub extend ServeError with Eq::{not_equal, equal}

///|
pub extend ServeError with @debug.Debug::{to_repr}

///|
pub extend ServeOptions with Eq::{not_equal, equal}

///|
pub extend ServeOptions with @debug.Debug::{to_repr}
