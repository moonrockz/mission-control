///|
/// Keep the work providers together when a server starts an app.
priv struct WorkSources {
  issue_source : &@core.IssueSource
  action_source : &@core.ActionSource
  discussion_source : &@core.DiscussionSource
  project_item_source : &@core.ProjectItemSource
  /// The platforms that have an equivalent of a milestone.
  counterparts : @core.CounterpartSources
}

///|
fn WorkSources::WorkSources(
  issue_source~ : &@core.IssueSource = @core.GhCliSource::{ },
  action_source~ : &@core.ActionSource = @core.GhCliSource::{ },
  discussion_source~ : &@core.DiscussionSource = @core.GhCliSource::{ },
  project_item_source~ : &@core.ProjectItemSource = @core.GhCliSource::{ },
  counterparts~ : @core.CounterpartSources = @core.CounterpartSources::standard(),
) -> WorkSources {
  {
    issue_source,
    action_source,
    discussion_source,
    project_item_source,
    counterparts,
  }
}

///|
/// A call that the app does not do. The text is for people, and a client shows
/// it as it is.
#derive(Eq, Debug)
pub(all) suberror Refusal {
  Refusal(String)
}

///|
/// Raised when a mutating agent command targets a session actively owned by
/// another live Mission Control server instance.
priv suberror AgentOwnershipConflict {
  AgentOwnedByOtherInstance(instance_id~ : String, message~ : String)
}

///|
/// A call that is not correct. The client has an error, and not the user.
priv suberror CallError {
  /// The app has no command with this name.
  UnknownCommand(String)
  /// The request does not have the shape that the command needs.
  BadRequest(String)
}

///|
/// The state of an instance, and the commands that read and change it. It knows
/// nothing about HTTP or the hub.
priv struct App {
  folder : @core.InstanceFolder
  version : @contracts.Version
  /// Sends an event to each view. The name is the name in the contract.
  publish : (String, Json) -> Unit
  /// Publishes a live redacted diagnostic entry to connected views.
  publish_diagnostic : (@app.DiagnosticEntry) -> Unit
  /// Whether a view of this kind is connected.
  has_view : (@app.Surface) -> Bool
  /// Current connected view count for diagnostics snapshots.
  view_count : () -> Int32
  /// Lists running server instances and connected local views for Activity Monitor.
  list_activity_fn : async () -> @app.ActivityMonitorSnapshot noraise
  /// Gracefully stops a running Mission Control server instance by name.
  stop_instance_fn : async (@app.InstanceName) -> @app.StopInstanceResult noraise
  /// Mints a short-lived authenticated browser launch URL for a running instance.
  instance_launch_link_fn : async (@app.InstanceName) -> String raise Refusal
  /// Asks for the stop of the server. It returns before the server stops.
  stop : () -> Unit
  now : () -> @app.UnixMillis
  /// Wall-clock source for diagnostic timestamps and RPC durations.
  diagnostic_now : () -> @app.UnixMillis
  /// Bounded pure ring buffer of recent server diagnostics.
  mut diagnostics : @core.DiagnosticLog
  /// A call holds the lock only while it changes the list, writes the file and
  /// sends the event. It never waits for the state of a folder with the lock.
  membership_locks : Map[@app.ProjectId, @async.Mutex]
  lock : @async.Mutex
  /// Per-workspace locks serializing local dictionary read-modify-write calls.
  dictionary_locks : Map[@app.WorkspaceId, @async.Mutex]
  /// Canonical location of this instance's local samples.
  demo_area : @core.FolderPath
  repository_setup_lock : @async.Mutex
  /// Lock serializing configuration file read-modify-write calls.
  config_write_lock : @async.Mutex
  github_vault : GitHubVault
  /// The clients of this run that can act for the owner.
  sessions : SessionGate
  replace_setup : async (String, String) -> Unit nocancel
  /// One request at a time builds resource views, for all the workspaces of
  /// the server, because the builds share one processor thread. See
  /// `App::prebuild_request_views`.
  view_build_lock : @async.Mutex
  /// Per-workspace locks: the server appends to the logs of the comments of one
  /// workspace one command at a time.
  comments_locks : Map[@app.WorkspaceId, @async.Mutex]
  /// Per-workspace locks: the server serializes `.mission-control/reviews-history.jsonl`
  /// reads and appends for one workspace one submission at a time.
  reviews_locks : Map[@app.WorkspaceId, @async.Mutex]
  /// The last identifier of the one identifier source of the server, for all
  /// workspaces. A command that writes comments first takes the largest
  /// identifier of this value and of the logs that it reads.
  mut last_id : @resource.Ulid?
  /// The source of random bytes for identifiers.
  random : (Int32) -> Bytes?
  /// The limits of the search for moved documents.
  search_limits : SearchLimits
  /// No project registry existed at startup.
  fresh_instance : Bool
  /// The list that is in the file. Only `App::save` changes it.
  mut projects : @core.ProjectList
  /// The states of the folders. Each folder in `projects` has a known state when
  /// `App::save` sends an event: a call reads the folders that are not known
  /// before it takes the lock, and `add_project` records the new folder.
  states : FolderStates
  /// Single async I/O boundary answering backend and deriver `Inquiry` trees.
  machine : &Machine
  /// Registered VCS backends (`GitBackend` by default).
  backends : @core.Backends
  /// Registered metadata derivers (`GitMetadataDeriver`, `FolderPathDeriver`).
  derivers : @core.MetadataDerivers
  /// Registered in-tree workspace source adapters.
  source_adapters : @core.SourceAdapters
  /// Registered configured mount providers.
  mount_providers : @core.MountProviders
  /// Explicit host environment snapshot captured at server startup.
  host_env : @core.HostEnv
  /// Last observed wire workspace state per project ID so branch, revision,
  /// folder-availability, and unavailable-state transitions publish
  /// `workspaces_changed` even when the persisted `Entry` did not change.
  observed_workspaces : Map[@app.ProjectId, @app.ProjectWorkspaces]
  /// The port for GitHub (design GH-1). `GhCliSource` by default.
  work_sources : WorkSources
  github : &@core.GitHubSource
  /// The pull requests of each project for 60 seconds after each read.
  pull_request_cache : PullRequestCache
  /// The latest known facts of the counterparts of milestones.
  counterparts : CounterpartStore
  milestone_reviews : Map[String, MilestoneReview]
  /// Check the session and the reviewed project membership on the live site.
  milestone_active : (@app.ProjectId, String) -> Bool
  milestone_client : @core.ClientId?
  mut milestone_api : async (MilestoneCall) -> String
  /// The last reply of `list_profiles` and its time, for 5 minutes.
  mut profiles_cache : (@app.UnixMillis, @app.Profiles)?
  /// The project that the next window must show. `show_project` sets it, and
  /// `App::greeting` takes it.
  mut waiting : @core.WaitingProject
  /// True after the first `stop_app`.
  mut stopping : Bool
  /// Optional white-box test hook to inject a `@scoring.ScoringError` for a
  /// specific workspace-relative document path.
  scoring_error_hook : Ref[((String) -> @scoring.ScoringError?)?]
  /// Host limits for Rego classifiers in views built by this server instance.
  classifier_limits : Ref[@packs.RegoClassifierLimits]
  /// Optional white-box test hook invoked whenever a policy pack or standalone
  /// `.rego` file's content bytes are opened and read from disk.
  on_policy_file_read : Ref[((String) -> Unit)?]
  /// Request work limits for `read_rule_plan` (SRV-6); configurable in tests.
  rule_plan_limits : Ref[@core.RulePlanLimits]
  /// The permit and the host for the extensions of the workspaces, from the program that
  /// started the server.
  extensions : ServerExtensions
  /// Durable AI agent session runtime, provider prober, and stream fan-out.
  agents : AgentService
  /// Durable event-sourced live workflow run service (design LRUN-1..5).
  live_runs : LiveRunService
  /// Private event-sourced workflow ledger service (`add-workflow-ledger`).
  workflow_ledger : WorkflowLedgerService
  /// Online GitHub Actions per-job verifier for `CiRunJobRef` attestations.
  ci_job_verifier : Ref[&CiRunJobVerifier]
  /// Online GitHub collaborator permission verifier for SSH-backed attestations.
  authority_verifier : Ref[&ActorAuthorityVerifier]
  agent_feedback : Ref[ImprovementService?]
  trigger_session : &TriggerSession?
  /// Snapshot of registered project roots kept in sync for live-run store
  /// real-path Git containment checks.
  registered_roots : Ref[ReadOnlyArray[@core.FolderPath]]
  /// Bounded two-layer analysis cache used by `InProcessAnalysisExecutor`.
  in_process_cache : AnalysisCache
  /// Optional supervised child worker pool; when `Some`, all analysis RPCs
  /// execute out-of-process through `PooledWorkerExecutor`.
  worker_pool : Ref[WorkerPool?]
  /// Per-workspace mutation generation and pending `force_rehash` flag.
  workspace_generations : Map[@app.WorkspaceId, @core.WorkspaceRefresh]
  /// Per-workspace read/write authorization policy for intent sync commands.
  workspace_access_policy : Ref[@core.WorkspaceAccessPolicy]
  /// Optional white-box hook invoked under lock after staging and before pre-publish verification.
  intent_sync_before_publish_hook : Ref[(async (String) -> Unit noraise)?]
  /// Optional white-box hook naming a relative path whose publish fails before opening/renaming.
  intent_sync_fail_write_path : Ref[String?]
  /// Optional white-box hook naming a relative CreateNew path whose write fails AFTER file creation.
  intent_sync_fail_after_create_path : Ref[String?]
  /// Optional white-box hook naming a relative path whose post-failure cleanup unlink fails.
  intent_sync_fail_cleanup_path : Ref[String?]
  /// Optional white-box hook invoked right after each individual file is published in a batch.
  intent_sync_after_file_published_hook : Ref[(async (String) -> Unit noraise)?]
  /// Optional white-box hook altering a recomputed reconcile write output under lock.
  intent_sync_draft_tamper_hook : Ref[((String) -> String)?]
}

///|
/// An app with a project list that was read from the file of the instance. The
/// folder of the instance must exist, and the task group of `states` must live
/// longer than the last call.
fn App::App(
  folder : @core.InstanceFolder,
  version : @contracts.Version,
  projects : @core.ProjectList,
  demo_area? : @core.FolderPath,
  fresh_instance~ : Bool = false,
  states~ : FolderStates,
  machine~ : &Machine,
  backends~ : @core.Backends = default_backends(),
  derivers~ : @core.MetadataDerivers = default_derivers(),
  source_adapters~ : @core.SourceAdapters = @core.default_source_adapters(),
  mount_providers~ : @core.MountProviders = @core.default_mount_providers(),
  host_env~ : @core.HostEnv = @core.HostEnv::empty(machine_platform()),
  work_sources~ : WorkSources = WorkSources(),
  github~ : &@core.GitHubSource = @core.GhCliSource::{ },
  extensions~ : ServerExtensions = ServerExtensions(),
  workflow_ledger_git_journal~ : &WorkflowLedgerGitJournal = default_workflow_ledger_git_journal(),
  authority_verifier~ : &ActorAuthorityVerifier = default_actor_authority_verifier(),
  trigger_session? : &TriggerSession,
  publish~ : (String, Json) -> Unit,
  publish_diagnostic~ : (@app.DiagnosticEntry) -> Unit = _ => (),
  has_view~ : (@app.Surface) -> Bool,
  view_count~ : () -> Int32 = () => 0,
  list_activity~ : (async () -> @app.ActivityMonitorSnapshot noraise)? = None,
  stop_instance~ : (async (@app.InstanceName) -> @app.StopInstanceResult noraise)? = None,
  instance_launch_link~ : (async (@app.InstanceName) -> String raise Refusal)? = None,
  stop~ : () -> Unit,
  now~ : () -> @app.UnixMillis,
  diagnostic_now~ : (() -> @app.UnixMillis)? = None,
  random~ : (Int32) -> Bytes? = @env.rand,
  github_vault~ : GitHubVault = GitHubVault(),
  replace_setup~ : async (String, String) -> Unit nocancel = write_private,
  search_limits~ : SearchLimits = standard_search_limits,
) -> App {
  let diag_clock = match diagnostic_now {
    Some(clock) => clock
    None => () => @app.UnixMillis(0L) catch { _ => abort("zero millis") }
  }
  let default_list_activity : async () -> @app.ActivityMonitorSnapshot noraise = () => {
    current_instance: folder.name(),
    servers: [],
    clients: [],
  }
  let default_stop_instance : async (@app.InstanceName) -> @app.StopInstanceResult noraise = target => {
    if target == folder.name() {
      stop()
      {
        instance: target,
        stopped: true,
        message: "Stopping current server instance \{target.to_string()}.",
      }
    } else {
      {
        instance: target,
        stopped: false,
        message: "Instance control is unavailable in this runtime.",
      }
    }
  }
  let default_launch_link : async (@app.InstanceName) -> String raise Refusal = _ => {
    raise Refusal("Launching browser links is unavailable in this runtime.")
  }
  let initial_roots : Ref[ReadOnlyArray[@core.FolderPath]] = Ref(
    projects.registered_roots(),
  )
  let live_run_store : &LiveRunStore = JsonlLiveRunStore(
    runs_dir=folder.runs_dir(),
    workspace_roots=() => initial_roots.val,
    now~,
  )
  let workflow_ledger_store : &WorkflowLedgerStore = JsonlWorkflowLedgerStore(
    ledger_dir=folder.workflow_ledger_dir(),
    workspace_roots=() => initial_roots.val,
    now~,
  )
  let workflow_ledger_report_index : &WorkflowLedgerReportIndex = default_workflow_ledger_report_index(
    ledger_dir=folder.workflow_ledger_dir(),
    workspace_roots=() => initial_roots.val,
  )
  let app : App = {
    folder,
    version,
    publish,
    fresh_instance,
    publish_diagnostic,
    has_view,
    view_count,
    list_activity_fn: list_activity.unwrap_or(default_list_activity),
    stop_instance_fn: stop_instance.unwrap_or(default_stop_instance),
    instance_launch_link_fn: instance_launch_link.unwrap_or(default_launch_link),
    stop,
    now,
    diagnostic_now: diag_clock,
    diagnostics: @core.DiagnosticLog(),
    membership_locks: Map([]),
    lock: @async.Mutex(),
    dictionary_locks: Map([]),
    demo_area: demo_area.unwrap_or(folder.demos()),
    repository_setup_lock: @async.Mutex(),
    config_write_lock: @async.Mutex(),
    github_vault,
    sessions: SessionGate(),
    replace_setup,
    view_build_lock: @async.Mutex(),
    comments_locks: Map([]),
    reviews_locks: Map([]),
    last_id: None,
    random,
    search_limits,
    projects,
    states,
    machine,
    backends,
    derivers,
    source_adapters,
    mount_providers,
    host_env,
    observed_workspaces: Map([]),
    work_sources,
    github,
    pull_request_cache: PullRequestCache(),
    counterparts: CounterpartStore(),
    milestone_reviews: Map([]),
    milestone_active: (_, _) => true,
    milestone_client: None,
    milestone_api: call => run_milestone_api(folder.path(), call),
    profiles_cache: None,
    waiting: @core.WaitingProject::none(),
    stopping: false,
    scoring_error_hook: Ref(None),
    classifier_limits: Ref(@packs.RegoClassifierLimits::default()),
    on_policy_file_read: Ref(None),
    rule_plan_limits: Ref(@core.RulePlanLimits::default()),
    extensions,
    agents: AgentService::new(folder, host_env, now, publish, random),
    live_runs: LiveRunService(store=live_run_store, now~, publish~, random~),
    workflow_ledger: WorkflowLedgerService(
      store=workflow_ledger_store,
      now~,
      git_journal=workflow_ledger_git_journal,
      report_index=workflow_ledger_report_index,
    ),
    ci_job_verifier: Ref(default_ci_run_job_verifier()),
    authority_verifier: Ref(authority_verifier),
    agent_feedback: Ref(None),
    trigger_session,
    registered_roots: initial_roots,
    in_process_cache: AnalysisCache(now~),
    worker_pool: Ref(None),
    workspace_generations: Map([]),
    workspace_access_policy: Ref(@core.WorkspaceAccessPolicy::allow_all()),
    intent_sync_before_publish_hook: Ref(None),
    intent_sync_fail_write_path: Ref(None),
    intent_sync_fail_after_create_path: Ref(None),
    intent_sync_fail_cleanup_path: Ref(None),
    intent_sync_after_file_published_hook: Ref(None),
    intent_sync_draft_tamper_hook: Ref(None),
  }
  app.workflow_ledger.set_on_read_failure(project => {
    app.schedule_auto_ledger_check(project)
  })
  app
}

///|
/// Returns the active `AnalysisExecutor` boundary (`PooledWorkerExecutor` when
/// a worker pool is attached, else `InProcessAnalysisExecutor` with cooperative
/// per-document yielding).
fn App::analysis_executor(self : App) -> &AnalysisExecutor {
  match self.worker_pool.val {
    Some(pool) =>
      PooledWorkerExecutor::{ app: self, pool, } as &AnalysisExecutor
    None => InProcessAnalysisExecutor::{ app: self, } as &AnalysisExecutor
  }
}

///|
/// Increments the workspace mutation generation and marks `force_rehash = true`
/// so the next analysis call re-hashes affected files (CACHE-2, P3-2).
fn App::bump_workspace_generation(
  self : App,
  workspace : @app.WorkspaceId,
) -> Unit {
  self.workspace_generations[workspace] = self
    .workspace_refresh(workspace)
    .edited()
}

///|
fn App::workspace_refresh(
  self : App,
  workspace : @app.WorkspaceId,
) -> @core.WorkspaceRefresh {
  self.workspace_generations
  .get(workspace)
  .unwrap_or(@core.WorkspaceRefresh::initial())
}

///|
fn App::peek_workspace_generation(
  self : App,
  workspace : @app.WorkspaceId,
) -> (@core.WorkerGeneration, Bool) {
  let current = self.workspace_refresh(workspace)
  (current.generation, current.pending)
}

///|
/// The in-process executor has no admission or handoff step.
fn App::take_workspace_generation(
  self : App,
  workspace : @app.WorkspaceId,
) -> (@core.WorkerGeneration, Bool) {
  let current = self.workspace_refresh(workspace)
  if current.pending {
    self.workspace_generations[workspace] = current.acknowledge(current)
  }
  (current.generation, current.pending)
}

///|
/// A command in the table: JSON in, JSON out.
priv struct Operation {
  name : String
  /// Raises `Refusal` or `BadRequest`.
  run : async (App, Json) -> Json
}

///|
/// Connects a command of the contract to its handler. A handler raises only
/// `Refusal`, so each failure of it has a text for people.
fn[Req : @json.FromJson, Res : ToJson] on(
  command : @proton_contract.Command[Req, Res],
  handler : async (App, Req) -> Res raise Refusal,
) -> Operation {
  {
    name: command.name(),
    run: async fn(app, json) {
      let request : Req = @json.from_json(json) catch {
        JsonDecodeError((path, message)) =>
          match path.to_string() {
            "" => raise BadRequest(message)
            place => raise BadRequest("\{place}: \{message}")
          }
      }
      handler(app, request).to_json()
    },
  }
}

///|
/// Connects an agent command that may raise `Refusal` or `AgentOwnershipConflict`.
fn[Req : @json.FromJson, Res : ToJson] on_agent(
  command : @proton_contract.Command[Req, Res],
  handler : async (App, Req) -> Res,
) -> Operation {
  {
    name: command.name(),
    run: async fn(app, json) {
      let request : Req = @json.from_json(json) catch {
        JsonDecodeError((path, message)) =>
          match path.to_string() {
            "" => raise BadRequest(message)
            place => raise BadRequest("\{place}: \{message}")
          }
      }
      handler(app, request).to_json()
    },
  }
}

///|
/// Forward raw worker JSON to SignalR only when it is the public reply.
fn[Req : @json.FromJson + ToJson, Res : ToJson] on_analysis(
  command : @proton_contract.Command[Req, Res],
  op : @core.WorkerOp,
  workspace_of : (Req) -> @app.WorkspaceRef,
  priority_of : (Req) -> @core.CallPriority,
  fallback : async (App, Req) -> Res raise Refusal,
) -> Operation {
  // Studio needs the hub's Assist precondition checks and only the draft.
  // The typed handler still uses the pool, but keeps setup's index text private.
  if op is PreviewProductDraft {
    return on(command, fallback)
  }
  {
    name: command.name(),
    run: async fn(app, json) {
      let request : Req = @json.from_json(json) catch {
        JsonDecodeError((path, message)) =>
          match path.to_string() {
            "" => raise BadRequest(message)
            place => raise BadRequest("\{place}: \{message}")
          }
      }
      match app.worker_pool.val {
        Some(pool) => {
          let exec = PooledWorkerExecutor::{ app, pool, }
          exec.dispatch_raw(
            workspace_of(request),
            op,
            priority_of(request),
            ToJson::to_json(request),
          )
        }
        None => fallback(app, request).to_json()
      }
    },
  }
}

///|
/// Each command of the server, in the order of `@app.server_commands`.
let operations : ReadOnlyArray[Operation] = [
  on(@app.app_info, (app, _) => app.info()),
  on(@app.list_projects, (app, _) => app.list_projects()),
  on(@app.guided_setup, App::public_setup),
  on(@app.repository_setup, App::repository_setup),
  on(@app.setup_assist, App::setup_assist),
  on(@app.issue_plan, App::issue_plan),
  on(@app.claude_preferences, App::claude_preferences),
  on(@app.add_project, App::add_project),
  on(@app.open_project, App::open_project),
  on(@app.remove_project, App::remove_project),
  on(@app.show_project, App::show_project),
  on(@app.list_workspaces, App::list_workspaces),
  on(@app.resolve_launch_target, App::resolve_launch_target),
  on(@app.read_workspace_choices, App::read_workspace_choices),
  on(@app.bind_workspace, App::bind_workspace),
  on(@app.bind_existing_branch, App::bind_existing_branch),
  on(@app.confirm_workspaces, App::confirm_workspaces),
  on(@app.forget_workspace, App::forget_workspace),
  on(@app.list_tracked_runs, App::list_tracked_runs),
  on(@app.list_runs, App::list_runs),
  on(@app.start_live_run, App::start_live_run),
  on(@app.advance_live_run, App::advance_live_run),
  on(@app.record_run_step, App::record_run_step),
  on(@app.show_live_run, App::show_live_run),
  on(@app.list_run_audit, App::list_run_audit),
  on(@app.improvements, App::improvements),
  on(@app.contribute_feedback, App::contribute_feedback),
  on(@app.read_triggers, App::read_triggers),
  on(@app.preview_trigger_edit, App::preview_trigger_edit),
  on(@app.save_trigger_edit, App::save_trigger_edit),
  on(@app.preview_adoption, App::preview_adoption),
  on(@app.simulate_trigger, App::simulate_trigger),
  on(@app.evaluate_trigger, App::evaluate_trigger),
  on(@app.control_trigger, App::control_trigger),
  on_analysis(
    @app.list_products,
    ListProducts,
    req => req,
    _ => @core.priority_for_op(ListProducts),
    App::list_products,
  ),
  on(@app.list_planning, (app, req) => app.list_planning(req)),
  on(@app.read_milestone_work, (app, req) => app.read_milestone_work(req)),
  on(@app.change_milestone_work, (app, req) => app.change_milestone_work(req)),
  on(@app.record_milestone_result, (app, req) => {
    app.record_milestone_result(req)
  }),
  on(@app.refresh_counterparts, (app, req) => app.refresh_counterparts(req)),
  on(@app.list_counterpart_choices, (app, req) => {
    app.list_counterpart_choices(req)
  }),
  on(@app.preview_milestone_mapping, (app, req) => {
    app.preview_milestone_mapping(req)
  }),
  on(@app.save_milestone_mapping, (app, req) => app.save_milestone_mapping(req)),
  on(@app.create_github_milestone, (app, req) => {
    app.create_github_milestone(req)
  }),
  on_analysis(
    @app.preview_product_draft,
    PreviewProductDraft,
    req => req.workspace,
    _ => Interactive,
    App::preview_product_draft,
  ),
  on(@app.save_product_resource, App::save_product_resource),
  on(@app.archive_product_resource, App::archive_product_resource),
  on(@app.restore_product_resource, App::restore_product_resource),
  on(@app.bin_product_resource, App::bin_product_resource),
  on(@app.purge_product_trash, App::purge_product_trash),
  on(@app.list_profiles, (app, _) => app.list_profiles()),
  on(@app.open_workspace, App::open_workspace),
  on(@app.list_workspace_sources, App::list_workspace_sources),
  on_analysis(
    @app.list_workspace_intent,
    ListWorkspaceIntent,
    req => req,
    _ => Batch,
    App::list_workspace_intent,
  ),
  on(@app.intent_sync_status, (app, req) => app.intent_sync_status(req)),
  on(@app.adopt_intent, (app, req) => app.adopt_intent(req)),
  on(@app.materialize_intent, (app, req) => app.materialize_intent(req)),
  on(@app.plan_intent_reconcile, (app, req) => app.plan_intent_reconcile(req)),
  on(@app.apply_intent_reconcile, (app, req) => app.apply_intent_reconcile(req)),
  on_analysis(
    @app.list_workspace_dictionary,
    ListWorkspaceDictionary,
    req => req,
    _ => Batch,
    App::list_workspace_dictionary,
  ),
  on_analysis(
    @app.list_workspace_knowledge,
    ListWorkspaceKnowledge,
    req => req,
    _ => Batch,
    App::list_workspace_knowledge,
  ),
  on(@app.add_dictionary_concept, App::add_dictionary_concept),
  on_analysis(
    @app.evaluate_workspace_sdlc,
    EvaluateWorkspaceSdlc,
    req => req,
    _ => Batch,
    App::evaluate_workspace_sdlc,
  ),
  on(@app.save_workspace_workflow, App::save_workspace_workflow),
  on(@app.list_workflows, (app, req) => app.list_workflows(req)),
  on(@app.show_workflow, (app, req) => app.show_workflow(req)),
  on(@app.validate_workflows, (app, req) => app.validate_workflows(req)),
  on(@app.inspect_effective_workflow, (app, req) => {
    app.inspect_effective_workflow(req)
  }),
  on(@app.list_workspace_comments, App::list_workspace_comments),
  on(@app.read_workspace_source, App::read_workspace_source),
  on(@app.read_document_text, App::read_document_text),
  on(@app.read_review_files, App::read_review_files),
  on_analysis(
    @app.read_resource_view,
    ReadResourceView,
    req => req.workspace,
    _ => Interactive,
    App::read_resource_view,
  ),
  on_analysis(
    @app.read_scorecard,
    ReadScorecard,
    req => req.workspace,
    req => {
      @core.priority_for_op(
        ReadScorecard,
        is_document_scorecard=req.target is Document(..),
      )
    },
    App::read_scorecard,
  ),
  on_analysis(
    @app.read_rule_plan,
    ReadRulePlan,
    req => req.workspace,
    _ => Batch,
    App::read_rule_plan,
  ),
  on(@app.read_rule_definition, App::read_rule_definition),
  on_analysis(
    @app.list_workspace_problems,
    ListWorkspaceProblems,
    req => req,
    _ => Batch,
    App::list_workspace_problems,
  ),
  on(@app.add_comment, App::add_comment),
  on(@app.set_thread_state, App::set_thread_state),
  on(@app.attach_resource, App::attach_resource),
  on(@app.convert_notes_log, App::convert_notes_log),
  on(@app.create_workspace, App::create_workspace),
  on(@app.rename_workspace, App::rename_workspace),
  on(@app.reset_workspace, App::reset_workspace),
  on(@app.delete_workspace, App::delete_workspace),
  on(@app.list_diagnostics, (app, _) => app.list_diagnostics()),
  on(@app.list_activity, (app, _) => app.list_activity()),
  on(@app.list_process_activity, (app, _) => app.process_activity()),
  on(@app.stop_instance, (app, req) => app.stop_instance(req)),
  on(@app.instance_launch_link, (app, req) => app.instance_launch_link(req)),
  on(@app.get_ui_config, App::get_ui_config),
  on(@app.save_ui_config, App::save_ui_config),
  on(@app.list_config_files, App::list_config_files),
  on(@app.save_config_file, App::save_config_file),
  on(@app.list_agent_providers, App::list_agent_providers),
  on(@app.list_agent_actions, (app, req) => app.list_agent_actions(req)),
  on(@app.list_agent_sessions, App::list_agent_sessions),
  on(@app.read_agent_session, App::read_agent_session),
  on(@app.start_agent_session, App::start_agent_session),
  on_agent(@app.send_agent_turn, App::send_agent_turn),
  on_agent(@app.cancel_agent_session, App::cancel_agent_session),
  on_agent(@app.apply_agent_proposal, App::apply_agent_proposal),
  on(@app.stop_app, (app, _) => app.stop_app()),
  on(@app.list_workspace_work, App::list_workspace_work),
  on(@app.list_workspace_reviews, App::list_workspace_reviews),
  on(@app.submit_review_response, App::submit_review_response),
  on(@app.read_workspace_decision, App::read_workspace_decision),
  on(@app.record_ledger_discovery, (app, req) => {
    app.record_ledger_discovery(req)
  }),
  on(@app.record_ledger_revision, (app, req) => app.record_ledger_revision(req)),
  on(@app.defer_ledger_discovery, (app, req) => app.defer_ledger_discovery(req)),
  on(@app.withdraw_ledger_discovery, (app, req) => {
    app.withdraw_ledger_discovery(req)
  }),
  on(@app.record_ledger_handoff, (app, req) => app.record_ledger_handoff(req)),
  on(@app.show_ledger_discovery, (app, req) => app.show_ledger_discovery(req)),
  on(@app.list_ledger_discoveries, (app, req) => {
    app.list_ledger_discoveries(req)
  }),
  on(@app.check_ledger_records, (app, req) => app.check_ledger_records(req)),
  on(@app.preview_ledger_repair, (app, req) => app.preview_ledger_repair(req)),
  on(@app.confirm_ledger_repair, (app, req) => app.confirm_ledger_repair(req)),
  on(@app.undo_ledger_repair, (app, req) => app.undo_ledger_repair(req)),
  on(@app.prepare_repair_records_prompt, (app, req) => {
    app.prepare_repair_records_prompt(req)
  }),
  on(@app.apply_repair_suggestion, (app, req) => {
    app.apply_repair_suggestion(req)
  }),
  on(@app.register_ledger_effort, (app, req) => app.register_ledger_effort(req)),
  on(@app.add_ledger_link, (app, req) => app.add_ledger_link(req)),
  on(@app.remove_ledger_link, (app, req) => app.remove_ledger_link(req)),
  on(@app.record_ledger_observation, (app, req) => {
    app.record_ledger_observation(req)
  }),
  on(@app.correct_ledger_fact, (app, req) => app.correct_ledger_fact(req)),
  on(@app.show_ledger_links, (app, req) => app.show_ledger_links(req)),
  on(@app.preview_ledger_publication, (app, req) => {
    app.preview_ledger_publication(req)
  }),
  on(@app.confirm_ledger_publication, (app, req) => {
    app.confirm_ledger_publication(req)
  }),
  on(@app.sync_ledger_publication, (app, req) => {
    app.sync_ledger_publication(req)
  }),
  on(@app.show_ledger_publication_status, (app, req) => {
    app.show_ledger_publication_status(req)
  }),
  on(@app.query_ledger_handoffs_report, (app, req) => {
    app.query_ledger_handoffs_report(req)
  }),
  on(@app.query_ledger_progress_report, (app, req) => {
    app.query_ledger_progress_report(req)
  }),
  on(@app.query_ledger_outcomes_report, (app, req) => {
    app.query_ledger_outcomes_report(req)
  }),
  on(@app.query_ledger_history_report, (app, req) => {
    app.query_ledger_history_report(req)
  }),
  on(@app.rebuild_ledger_report_index, (app, req) => {
    app.rebuild_ledger_report_index(req)
  }),
  on(@app.record_ledger_completion, (app, req) => {
    app.record_ledger_completion(req)
  }),
  on(@app.manage_ledger_retention_hold, (app, req) => {
    app.manage_ledger_retention_hold(req)
  }),
  on(@app.preview_ledger_retention, (app, req) => {
    app.preview_ledger_retention(req)
  }),
  on(@app.confirm_ledger_archive, (app, req) => app.confirm_ledger_archive(req)),
  on(@app.compact_ledger_detail, (app, req) => app.compact_ledger_detail(req)),
  on(@app.show_ledger_archive_detail, (app, req) => {
    app.show_ledger_archive_detail(req)
  }),
  on(@app.restore_ledger_detail, (app, req) => app.restore_ledger_detail(req)),
  on(@app.state_store_status, (app, req) => app.state_store_status(req)),
  on(@app.attest_list, (app, req) => app.attest_list(req)),
  on(@app.attest_show, (app, req) => app.attest_show(req)),
  on(@app.attest_verify, (app, req) => app.attest_verify(req)),
  on(@app.attest_record, (app, req) => app.attest_record(req)),
  on(@app.attest_revoke, (app, req) => app.attest_revoke(req)),
  on(@app.attest_publish, (app, req) => app.attest_publish(req)),
  on(@app.release_status, (app, req) => app.release_status(req)),
  on(@app.release_channels, (app, req) => app.release_channels(req)),
  on(@app.release_promote, (app, req) => app.release_promote(req)),
  on(@app.release_verify_post_release, (app, req) => {
    app.release_verify_post_release(req)
  }),
  on(@app.flag_list, (app, req) => app.flag_list(req)),
  on(@app.flag_show, (app, req) => app.flag_show(req)),
  on(@app.flag_evaluate, (app, req) => app.flag_evaluate(req)),
  on(@app.flag_set, (app, req) => app.flag_set(req)),
  on(@app.flag_enable, (app, req) => app.flag_enable(req)),
  on(@app.flag_disable, (app, req) => app.flag_disable(req)),
  on(@app.flag_publish, (app, req) => app.flag_publish(req)),
  on(@app.query_intake, (app, req) => app.query_intake(req)),
  on(@app.change_intake, (app, req) => app.change_intake(req)),
  on(@app.query_work, (app, req) => app.query_work(req)),
  on(@app.change_work, (app, req) => app.change_work(req)),
  on(@app.query_mixed_work, (app, req) => app.query_work(req, actions=true)),
  on(@app.change_mixed_work, (app, req) => app.change_work(req, actions=true)),
  on(@app.query_work_projects, (app, req) => app.query_work_projects(req)),
  on(@app.link_work_project, (app, req) => app.link_work_project(req)),
]

///|
/// The names of the commands, in the order of `@app.server_commands`.
fn App::operation_names(_ : App) -> Array[String] {
  operations.iter().map(operation => operation.name).collect()
}

///|
/// True when the server has a command with this name.
fn has_operation(name : String) -> Bool {
  operations.iter().any(operation => operation.name == name)
}

///|
/// Records one non-recursive diagnostic entry in the server's bounded ring buffer
/// and pushes `diagnostic_recorded` to connected views.
fn App::record_diagnostic(
  self : App,
  source~ : @app.DiagnosticSource,
  severity~ : @app.DiagnosticSeverity,
  name~ : String,
  summary~ : String,
  duration_ms~ : @app.DiagnosticDuration? = None,
  ok~ : Bool = true,
) -> Unit {
  guard !@core.is_diagnostic_self_traffic(name) else { return }
  let (next, entry) = self.diagnostics.record(
    source~,
    severity~,
    name=@app.DiagnosticName::sanitized(name),
    summary~,
    duration_ms~,
    ok~,
    at=(self.diagnostic_now)(),
  )
  self.diagnostics = next
  (self.publish_diagnostic)(entry)
}

///|
/// Records one redacted authentication or session lifecycle event.
fn App::record_auth_diagnostic(
  self : App,
  event : @core.AuthDiagnosticEvent,
) -> Unit {
  let (next, entry) = self.diagnostics.record_auth(
    event,
    (self.diagnostic_now)(),
  )
  self.diagnostics = next
  (self.publish_diagnostic)(entry)
}

///|
/// Publishes a domain event to connected views and records a corresponding
/// `ServerEvent` diagnostic entry (never self-recording `diagnostic_recorded`).
fn App::emit_domain_event(
  self : App,
  name : String,
  payload : Json,
  summary~ : String,
) -> Unit {
  (self.publish)(name, payload)
  self.record_diagnostic(source=ServerEvent, severity=Info, name~, summary~)
}

///|
/// Returns the server's recent redacted diagnostic snapshot.
fn App::list_diagnostics(self : App) -> @app.DiagnosticsSnapshot {
  let active_views = @app.ViewCount((self.view_count)()) catch {
    _ => @app.ViewCount::zero()
  }
  self.diagnostics.snapshot(
    instance=self.folder.name(),
    version=self.version,
    active_views~,
  )
}

///|
/// Lists all discovered running Mission Control server instances on this machine
/// and live connected Desktop/Browser views on the current server.
async fn App::list_activity(self : App) -> @app.ActivityMonitorSnapshot noraise {
  (self.list_activity_fn)()
}

///|
/// Gracefully stops a running Mission Control server instance by name.
async fn App::stop_instance(
  self : App,
  request : @app.StopInstanceRequest,
) -> @app.StopInstanceResult noraise {
  let result = (self.stop_instance_fn)(request.instance)
  self.record_diagnostic(
    source=ServerLifecycle,
    severity=if result.stopped { Info } else { Warn },
    name=if result.stopped {
      "instance_stopped"
    } else {
      "instance_stop_failed"
    },
    summary=result.message,
    ok=result.stopped,
  )
  result
}

///|
/// Mints a short-lived authenticated browser launch URL for a running instance.
async fn App::instance_launch_link(
  self : App,
  request : @app.LaunchInstanceLinkRequest,
) -> @app.LaunchInstanceLinkResult raise Refusal {
  let url = (self.instance_launch_link_fn)(request.instance)
  { instance: request.instance, url, }
}

///|
/// Does a command. Raises `Refusal` when the app does not do it, and
/// `CallError` when the name or the request is not correct.
async fn App::call(self : App, name : String, request : Json) -> Json {
  if name == @app.contribute_feedback.name() {
    raise Refusal("Use a permitted feedback tool call.")
  }
  self.invoke_operation(name, request)
}

///|
/// Only a prepared tool may invoke worker-only operations. Ordinary app
/// transports enter through call, which rejects them before decoding.
async fn App::invoke_operation(
  self : App,
  name : String,
  request : Json,
) -> Json {
  self.guard_demo_operation(name, request)
  let started = (self.diagnostic_now)()
  match operations.iter().find_first(operation => operation.name == name) {
    Some(operation) =>
      try (operation.run)(self, request) catch {
        Refusal(message) as err => {
          let elapsed = @app.DiagnosticDuration::of_elapsed(
            (self.diagnostic_now)().to_int64() - started.to_int64(),
          )
          self.record_diagnostic(
            source=RpcCommand,
            severity=Warn,
            name~,
            summary=message,
            duration_ms=Some(elapsed),
            ok=false,
          )
          raise err
        }
        BadRequest(message) as err => {
          let elapsed = @app.DiagnosticDuration::of_elapsed(
            (self.diagnostic_now)().to_int64() - started.to_int64(),
          )
          self.record_diagnostic(
            source=RpcCommand,
            severity=Error,
            name~,
            summary=message,
            duration_ms=Some(elapsed),
            ok=false,
          )
          raise err
        }
        err => {
          let elapsed = @app.DiagnosticDuration::of_elapsed(
            (self.diagnostic_now)().to_int64() - started.to_int64(),
          )
          self.record_diagnostic(
            source=RpcCommand,
            severity=Error,
            name~,
            summary=reason_of(err),
            duration_ms=Some(elapsed),
            ok=false,
          )
          raise err
        }
      } noraise {
        result => {
          let elapsed = @app.DiagnosticDuration::of_elapsed(
            (self.diagnostic_now)().to_int64() - started.to_int64(),
          )
          self.record_diagnostic(
            source=RpcCommand,
            severity=Info,
            name~,
            summary="ok",
            duration_ms=Some(elapsed),
            ok=true,
          )
          result
        }
      }
    None => {
      self.record_diagnostic(
        source=RpcCommand,
        severity=Error,
        name~,
        summary="Unknown command",
        ok=false,
      )
      raise UnknownCommand(name)
    }
  }
}

///|
fn App::info(self : App) -> @app.AppInfo {
  {
    instance: self.folder.name(),
    version: self.version,
    workflow_contract_version: Some(@app.workflow_contract_version),
  }
}

///|
/// Gives the list as it is after the wait for the states, so the reply is not
/// older than an event that was sent before it.
async fn App::list_projects(self : App) -> Array[@app.Project] noraise {
  self.states.refresh(self.folders())
  self.describe(self.projects)
}

///|
async fn App::add_project(
  self : App,
  request : @app.AddProject,
) -> @app.AddedProject raise Refusal {
  let folder = self.states.find_folder(request.path)
  let validated = @core.ValidatedFolder::of_path(folder)
  let located = answer(self.backends.locate(validated), self.machine)
  let membership = self.membership_lock(
    @core.project_id_of(located.to_anchor()),
  )
  membership.acquire()
  defer membership.release()
  let explicit : @core.DerivedMetadata = {
    title: request.title,
    caption: request.caption,
  }
  let (title, caption) = answer(
    self.derivers.resolve(located, explicit~),
    self.machine,
  )
  self.states.refresh(self.folders())
  let (project, addition, target, notify_workspaces) = self.admit_locked(
    located,
    title~,
    caption~,
  )
  if notify_workspaces is Some(entry) {
    let linked = []
    let obs = self.registered_observation(entry, linked~)
    self.lock.acquire()
    defer self.lock.release()
    match (Some(self.projects.entry(entry.id)) catch { _ => None }) {
      Some(current) => {
        let (updated, domain_ws, _) = current.reconcile(obs)
        let wire_ws = membership_wire(entry, domain_ws, linked)
        if updated != current {
          self.save(self.projects.replace_entry(updated)) |> ignore
        }
        self.publish_workspaces(current.id, wire_ws, force=true)
      }
      None => ()
    }
  }
  { project, addition, target, }
}

///|
async fn App::admit_locked(
  self : App,
  located : @core.Located,
  title~ : @app.ProjectTitle,
  caption~ : @app.ProjectCaption?,
) -> (@app.Project, @app.Addition, @app.AddedTarget, @core.Entry?) raise Refusal {
  self.lock.acquire()
  defer self.lock.release()
  let before = self.projects
  let (next, admission, _) = self.projects.admit(
    located,
    title~,
    caption~,
    (self.now)(),
  )
  let (entry, addition, target) : (@core.Entry, @app.Addition, @app.AddedTarget) = match
    admission {
    Added(entry, target) => (entry, New, target)
    Existing(entry, target) => (entry, AlreadyListed, target)
  }
  let entry = if entry.anchor is Repository(..) {
    entry.with_registrations(pin_store(entry))
  } else {
    entry
  }
  let next = next.replace_entry(entry)
  let mut notify_workspaces : @core.Entry? = None
  let projects = if next != before {
    if addition is AlreadyListed {
      notify_workspaces = Some(entry)
    }
    self.save(next, found=entry.check_folder())
  } else {
    self.states.record_present(entry.check_folder())
    self.describe(next)
  }
  (project_of(projects, entry.id), addition, target, notify_workspaces)
}

///|
/// Sets the time of the last open. The time is in the list, so this is a change
/// of the list.
async fn App::open_project(
  self : App,
  id : @app.ProjectId,
) -> @app.Project raise Refusal {
  let folder = self.folder_of(id)
  let unknown = self
    .folders()
    .filter(other => other != folder && !self.states.is_known(other))
  self.states.refresh([folder, ..unknown])
  self.lock.acquire()
  defer self.lock.release()
  let (next, _) = self.projects.open(id, (self.now)()) catch {
    UnknownProject(id) => raise no_project(id)
  }
  let project = project_of(self.save(next), id)
  self.resume_demo(id)
  self.maybe_schedule_first_open_ledger_check(id)
  project
}

///|
/// Gives the project as it was in the list.
async fn App::remove_project(
  self : App,
  id : @app.ProjectId,
) -> @app.Project raise Refusal {
  let membership = self.membership_lock(id)
  membership.acquire()
  defer membership.release()
  self.folder_of(id) |> ignore
  self.states.refresh(self.folders())
  self.lock.acquire()
  defer self.lock.release()
  let (next, _) = self.projects.remove(id) catch {
    UnknownProject(id) => raise no_project(id)
  }
  let removed = project_of(self.describe(self.projects), id)
  self.observed_workspaces.remove(id)
  self.save(next) |> ignore
  removed
}

///|
/// Tells the views of one kind to show a project.
async fn App::show_project(
  self : App,
  shown : @app.ShownProject,
) -> @app.Project raise Refusal {
  self.states.refresh([self.folder_of(shown.project)])
  let project = project_of(self.describe(self.projects), shown.project)
  if shown.surface is Desktop && !(self.has_view)(Desktop) {
    self.waiting = WaitingProject(shown.project, (self.now)())
  }
  self.emit_domain_event(
    @app.project_shown.name(),
    shown.to_json(),
    summary="Focused project \{shown.project.short_id()}",
  )
  project
}

///|
/// Records the latest observed workspace state for `id` and publishes
/// `workspaces_changed` whenever it changed (or when `force` is true).
fn App::publish_workspaces(
  self : App,
  id : @app.ProjectId,
  wire_ws : @app.ProjectWorkspaces,
  force~ : Bool = false,
) -> Unit {
  let changed = self.observed_workspaces.get(id) != Some(wire_ws)
  self.observed_workspaces[id] = wire_ws
  if force || changed {
    let payload : @app.WorkspacesChanged = { project: id, workspaces: wire_ws, }
    self.emit_domain_event(
      @app.workspaces_changed.name(),
      payload.to_json(),
      summary="Updated workspaces for \{id.short_id()}",
    )
  }
}

///|
/// Observes and returns the live peer workspaces of one project. Updates
/// `projects.toml` when remembered roots change, and publishes
/// `workspaces_changed` whenever the observed workspace state changes.
async fn App::list_workspaces(
  self : App,
  id : @app.ProjectId,
) -> @app.ProjectWorkspaces raise Refusal {
  let membership = self.membership_lock(id)
  membership.acquire()
  defer membership.release()
  let entry = self.entry_of(id)
  let unknown = self.folders().filter(other => !self.states.is_known(other))
  if !unknown.is_empty() {
    self.states.refresh(unknown)
  }
  let linked = []
  let obs = self.registered_observation(entry, linked~)
  self.lock.acquire()
  defer self.lock.release()
  let current = self.projects.entry(id) catch {
    UnknownProject(missing) => raise no_project(missing)
  }
  let (updated, domain_ws, _) = current.reconcile(obs)
  let wire_ws = membership_wire(entry, domain_ws, linked)
  let persisted_changed = updated != current
  if persisted_changed {
    self.save(self.projects.replace_entry(updated)) |> ignore
  }
  self.publish_workspaces(id, wire_ws, force=persisted_changed)
  wire_ws
}

///|
/// Derives the runs of one project from its repository and its pull requests
/// (spec `app/runs`), concurrently loading durable live workflow runs outside
/// Git and overlaying them non-destructively (design LRUN-4).
async fn App::list_runs(
  self : App,
  id : @app.ProjectId,
) -> @app.ProjectRuns raise Refusal {
  let entry = self.entry_of(id)
  guard same_store(entry) else { return Unavailable("Repository unavailable.") }
  self.project_activity(id, entry.folder(), None)
}

///|
async fn App::list_tracked_runs(
  self : App,
  id : @app.ProjectId,
) -> @app.TrackedRuns raise Refusal {
  let entry = self.entry_of(id)
  guard entry.anchor is Repository(store~, seen~, ..) &&
    !seen.items().is_empty() else {
    return Empty
  }
  guard self.registered_observation(entry) is Checkouts(all) else {
    return Unavailable("Repository unavailable.")
  }
  let tips : Array[(@app.LineName, @app.RevisionId)] = []
  for checkout in all {
    if checkout.folder == Present &&
      checkout.position is OnLine(line~, revision~) &&
      !tips.iter().any(t => t.0 == line) {
      tips.push((line, revision))
    }
  }
  if tips.is_empty() {
    return Empty
  }
  let result = self.project_activity(
    id,
    store,
    Some(ReadOnlyArray::from_array(tips)),
  )
  guard self.entry_of(id).membership_revision() == entry.membership_revision() else {
    return Unavailable("Registrations changed. Refresh activity.")
  }
  match result {
    Available(report) => Available(report)
    Unavailable(reason) => Unavailable(reason)
  }
}

///|
async fn App::project_activity(
  self : App,
  id : @app.ProjectId,
  folder : @core.FolderPath,
  tips : ReadOnlyArray[(@app.LineName, @app.RevisionId)]?,
) -> @app.ProjectRuns noraise {
  if self.is_demo(id) {
    return orbit_activity()
  }
  let now = (self.now)()
  let (derived, live_state) = @async.with_task_group(group => {
    let git_task = group.spawn(() => {
      derive_runs(self.machine, folder, now~, tips?, pull_requests=() => {
        match self.pull_request_cache.fresh(id, now) {
          Some(report) => report
          None => {
            let report = answer(
              @core.pull_request_report(self.github, folder),
              self.machine,
            )
            self.pull_request_cache.keep(id, now, report)
            report
          }
        }
      })
    })
    let live_task = group.spawn(() => self.live_runs.list_project_summaries(id))
    (git_task.wait(), live_task.wait())
  }) catch {
    error =>
      return Unavailable("The runs could not be read: \{reason_of(error)}")
  }
  match derived {
    Available(report) => {
      let scoped = match (tips, live_state) {
        (Some(selected), Known(items)) =>
          @app.LiveRunsState::Known(
            items.filter(item => {
              selected.iter().any(t => item.binding.branch() == Some(t.0))
            }),
          )
        _ => live_state
      }
      Available(@runs.overlay_live_runs(report, scoped))
    }
    Unavailable(reason) => Unavailable(reason)
  }
}

///|
/// Atomically records the last-opened timestamp on both the workspace and its
/// owning project, saves `projects.toml`, and publishes `projects_changed` and
/// `workspaces_changed`.
async fn App::open_workspace(
  self : App,
  target : @app.WorkspaceRef,
) -> @app.Workspace raise Refusal {
  let membership = self.membership_lock(target.project)
  membership.acquire()
  defer membership.release()
  let entry = self.entry_of(target.project)
  guard entry
    .known_roots()
    .iter()
    .any(root => @core.workspace_id_of(root) == target.workspace) else {
    raise Refusal(
      "No workspace has the ID \{target.workspace.to_string()} in project \{target.project.to_string()}.",
    )
  }
  let unknown = self.folders().filter(other => !self.states.is_known(other))
  if !unknown.is_empty() {
    self.states.refresh(unknown)
  }
  let linked = []
  let obs = self.registered_observation(entry, linked~)
  self.lock.acquire()
  defer self.lock.release()
  let (next_list, updated_entry, updated_ws, _) = self.projects.open_workspace(
    target.project,
    target.workspace,
    obs,
    (self.now)(),
  ) catch {
    UnknownProject(id) => raise no_project(id)
    UnknownWorkspace(proj_id, ws_id) =>
      raise Refusal(
        "No workspace has the ID \{ws_id.to_string()} in project \{proj_id.to_string()}.",
      )
  }
  let (_, domain_ws, _) = updated_entry.reconcile(obs)
  self.save(next_list) |> ignore
  self.resume_demo(target.project)
  self.publish_workspaces(
    target.project,
    membership_wire(entry, domain_ws, linked),
    force=true,
  )
  self.maybe_schedule_first_open_ledger_check(target.project)
  updated_ws.to_wire()
}

///|
/// Resolves the root folder of a peer workspace (live or remembered), refusing
/// unknown project or workspace IDs.
async fn App::resolve_workspace_root(
  self : App,
  target : @app.WorkspaceRef,
) -> @core.FolderPath raise Refusal {
  let entry = self.entry_of(target.project)
  guard entry
    .known_roots()
    .iter()
    .find_first(root => @core.workspace_id_of(root) == target.workspace)
    is Some(root) else {
    raise Refusal(
      "No workspace has the ID \{target.workspace.to_string()} in project \{target.project.to_string()}.",
    )
  }
  match entry.anchor {
    Folder(_) => {
      guard self.machine.real_path(root) is Resolved(actual) &&
        actual.same_folder(root) else {
        raise Refusal("Workspace folder is missing or has moved.")
      }
    }
    Repository(..) => {
      guard answer(
          @core.checkout_role(root, require_git_store(entry)),
          self.machine,
        )
        is Some(_) else {
        raise Refusal("Workspace checkout is missing or has moved.")
      }
    }
  }
  guard self.entry_of(target.project).membership_revision() ==
    entry.membership_revision() else {
    raise Refusal("Workspace registrations changed.")
  }
  root
}

///|
/// Composes and returns the live in-tree and configured mounted sources of one
/// peer workspace, together with any configuration problems encountered.
async fn App::list_workspace_sources(
  self : App,
  target : @app.WorkspaceRef,
) -> @app.WorkspaceSources raise Refusal {
  let entry = self.entry_of(target.project)
  let ws_root = match entry.anchor {
    Folder(root) if @core.workspace_id_of(root) == target.workspace &&
      self.machine.look(root) is Missing => root
    _ => self.resolve_workspace_root(target)
  }
  let cfg = answer(
    @core.load_workspace_mounts(
      Some(target.workspace),
      Some(ws_root),
      self.workspace_environment(Some(ws_root)),
    ),
    self.machine,
  )
  let (generation, force_rehash) = self.peek_workspace_generation(
    target.workspace,
  )
  let (composed, _) = self.in_process_cache.compose_workspace_sources_cached(
    workspace_id=target.workspace,
    ws_root~,
    adapters=if self.is_demo(target.project) {
      @core.default_source_adapters()
    } else {
      self.source_adapters
    },
    providers=if self.is_demo(target.project) {
      @core.default_mount_providers()
    } else {
      self.mount_providers
    },
    mounts=cfg.mounts,
    problems=cfg.source_problems(),
    plan=cfg.plan,
    committed_only=false,
    generation~,
    force_rehash~,
    machine=self.machine,
  )
  composed.to_wire()
}

///|
/// Inspects connected personal work sources (`[work]` in `mission-control.toml`
/// / `mission-control.local.toml`) for one peer workspace.
async fn App::list_workspace_work(
  self : App,
  target : @app.WorkspaceRef,
) -> @app.WorkspaceWorkReport raise Refusal {
  if self.is_demo(target.project) {
    ignore(self.orbit_workspace(target))
    return orbit_assignment(target.workspace)
  }
  let ws_root = self.resolve_workspace_root(target)
  answer(@core.inspect_workspace_work(target.workspace, ws_root), self.machine)
}

///|
/// Inspects the live OpenSpec intent items, main specifications, and
/// diagnostics of one peer workspace through the `AnalysisExecutor` boundary.
async fn App::list_workspace_intent(
  self : App,
  target : @app.WorkspaceRef,
) -> @app.WorkspaceIntent raise Refusal {
  self.analysis_executor().list_workspace_intent(target)
}

///|
/// Composes and returns the live RDF/SKOS Data Dictionary (named graphs,
/// concepts, and Prose Term Audit findings) through `AnalysisExecutor`.
async fn App::list_workspace_dictionary(
  self : App,
  target : @app.WorkspaceRef,
) -> @app.WorkspaceDictionary raise Refusal {
  self.analysis_executor().list_workspace_dictionary(target)
}

///|
/// Composes and returns the live Knowledge Base bundles, Markdown documents,
/// outlines, and resolved link neighborhood through `AnalysisExecutor`.
async fn App::list_workspace_knowledge(
  self : App,
  target : @app.WorkspaceRef,
) -> @app.WorkspaceKnowledge raise Refusal {
  self.analysis_executor().list_workspace_knowledge(target)
}

///|
/// Composes and returns the declared products, product suites, components,
/// charters, requirements, connections, and validation findings through
/// `AnalysisExecutor`.
async fn App::list_products(
  self : App,
  target : @app.WorkspaceRef,
) -> @app.WorkspaceProducts raise Refusal {
  self.analysis_executor().list_products(target, Normal)
}

///|
/// Previews a product create/edit draft in memory through `AnalysisExecutor`
/// (`Interactive` priority) without writing any file.
async fn App::preview_product_draft(
  self : App,
  request : @app.PreviewProductDraftRequest,
) -> @app.ProductDraftPreview raise Refusal {
  match request.precondition {
    None => self.analysis_executor().preview_product_draft(request).0
    Some(precond) => {
      // Enforce assist precondition BEFORE analysis, bypassing stale cached
      // reads, then run analysis and recheck AFTER analysis (`CHECK-1`, task 3.6).
      let ws_root = self.resolve_workspace_root(request.workspace)
      let binding_before = self.capture_workspace_binding_stamp(
        request.workspace,
        ws_root,
      )
      let (loaded_before, fps_before) = self.load_fresh_workspace_products(
        request.workspace,
        ws_root,
      )
      match
        verify_product_preview_precondition(
          precond,
          binding_before,
          loaded_before,
          fps_before,
          mode=Some(request.mode),
        ) {
        Err(msg) => return Unavailable(msg)
        Ok(_) => ()
      }
      let (preview, _) = self.analysis_executor().preview_product_draft(request)
      let binding_after = self.capture_workspace_binding_stamp(
        request.workspace,
        ws_root,
      )
      let (loaded_after, fps_after) = self.load_fresh_workspace_products(
        request.workspace,
        ws_root,
      )
      match
        verify_product_preview_precondition(
          precond,
          binding_after,
          loaded_after,
          fps_after,
          mode=Some(request.mode),
        ) {
        Err(msg) => Unavailable(msg)
        Ok(_) => preview
      }
    }
  }
}

///|
async fn ensure_folder(path : String) -> Unit {
  @fs.mkdir(path, permission=0o755) catch {
    @os_error.OSError(_) as err if err.is_EEXIST() => ()
    err => raise err
  }
}

///|
/// Returns the workspace-scoped mutex serializing dictionary file mutations.
fn App::dictionary_lock_for(
  self : App,
  workspace : @app.WorkspaceId,
) -> @async.Mutex {
  match self.dictionary_locks.get(workspace) {
    Some(mutex) => mutex
    None => {
      let mutex = @async.Mutex()
      self.dictionary_locks[workspace] = mutex
      mutex
    }
  }
}

///|
/// Validates and appends a new local SKOS concept into
/// `<workspace>/.mission-control/dictionary/local.ttl`, enforcing workspace
/// symlink containment, and returns the refreshed `WorkspaceDictionary`.
async fn App::add_dictionary_concept(
  self : App,
  request : @app.AddDictionaryConcept,
) -> @app.WorkspaceDictionary raise Refusal {
  let ws_root = self.resolve_workspace_root(request.workspace)
  let dict_lock = self.dictionary_lock_for(request.workspace.workspace)
  dict_lock.acquire()
  defer dict_lock.release()
  let real_root = match self.machine.real_path(ws_root) {
    Resolved(r) => r
    Missing =>
      raise Refusal("Workspace folder is missing: \{ws_root.to_string()}.")
    TimedOut =>
      raise Refusal(
        "Timed out resolving workspace folder: \{ws_root.to_string()}.",
      )
    Failed(reason) =>
      raise Refusal("Cannot access workspace folder: \{reason}.")
  }
  let mc_tp = @app.TreePath(".mission-control") catch {
    _ => abort(".mission-control is a valid TreePath")
  }
  let dict_tp = @app.TreePath(".mission-control/dictionary") catch {
    _ => abort(".mission-control/dictionary is a valid TreePath")
  }
  let ttl_tp = @app.TreePath(".mission-control/dictionary/local.ttl") catch {
    _ => abort(".mission-control/dictionary/local.ttl is a valid TreePath")
  }
  let mc_dir = ws_root.join_tree(mc_tp)
  let dict_dir = ws_root.join_tree(dict_tp)
  let local_ttl = ws_root.join_tree(ttl_tp)
  // Verify symlink confinement for existing ancestors and target file BEFORE any read or mkdir.
  match self.machine.real_path(mc_dir) {
    Resolved(real_mc) =>
      if !real_root.contains(real_mc) {
        raise Refusal(
          "Refused to access outside workspace root: .mission-control escapes workspace.",
        )
      }
    Missing => ()
    TimedOut =>
      raise Refusal("Timed out verifying canonical path of .mission-control.")
    Failed(reason) =>
      raise Refusal(
        "Could not verify canonical path of .mission-control: \{reason}.",
      )
  }
  match self.machine.real_path(dict_dir) {
    Resolved(real_dict) =>
      if !real_root.contains(real_dict) {
        raise Refusal(
          "Refused to access outside workspace root: .mission-control/dictionary escapes workspace.",
        )
      }
    Missing => ()
    TimedOut =>
      raise Refusal(
        "Timed out verifying canonical path of .mission-control/dictionary.",
      )
    Failed(reason) =>
      raise Refusal(
        "Could not verify canonical path of .mission-control/dictionary: \{reason}.",
      )
  }
  match self.machine.real_path(local_ttl) {
    Resolved(real_ttl) =>
      if !real_root.contains(real_ttl) {
        raise Refusal(
          "Refused to access outside workspace root: local.ttl escapes workspace.",
        )
      }
    Missing => ()
    TimedOut =>
      raise Refusal(
        "Timed out verifying canonical path of .mission-control/dictionary/local.ttl.",
      )
    Failed(reason) =>
      raise Refusal(
        "Could not verify canonical path of .mission-control/dictionary/local.ttl: \{reason}.",
      )
  }
  let existing_ttl : String = match
    self.machine.read_file(local_ttl, @core.ReadLimit::standard()) {
    Found(content) => content
    Missing => ""
    TooLarge =>
      raise Refusal("Local dictionary file exceeds 1 MiB and cannot be edited.")
    TimedOut => raise Refusal("Timed out reading local dictionary file.")
    Failed(reason) =>
      raise Refusal("Failed reading local dictionary file: \{reason}.")
  }
  let updated_ttl = @core.merge_local_concept_turtle(
    existing_ttl,
    pref_label=request.pref_label,
    definition=request.definition,
    alt_labels=request.alt_labels,
  ) catch {
    err => raise Refusal(err.message())
  }
  ensure_folder(mc_dir.to_string()) catch {
    err =>
      raise Refusal(
        "Could not create .mission-control folder: \{reason_of(err)}",
      )
  }
  match self.machine.real_path(mc_dir) {
    Resolved(real_mc) =>
      if !real_root.contains(real_mc) {
        raise Refusal(
          "Refused to write outside workspace root: .mission-control escapes workspace.",
        )
      }
    Missing | TimedOut | Failed(_) =>
      raise Refusal("Could not verify canonical path of .mission-control.")
  }
  ensure_folder(dict_dir.to_string()) catch {
    err =>
      raise Refusal(
        "Could not create .mission-control/dictionary folder: \{reason_of(err)}",
      )
  }
  match self.machine.real_path(dict_dir) {
    Resolved(real_dict) =>
      if !real_root.contains(real_dict) {
        raise Refusal(
          "Refused to write outside workspace root: .mission-control/dictionary escapes workspace.",
        )
      }
    Missing | TimedOut | Failed(_) =>
      raise Refusal(
        "Could not verify canonical path of .mission-control/dictionary.",
      )
  }
  write_private(local_ttl.to_string(), updated_ttl) catch {
    err =>
      raise Refusal("Failed writing local dictionary Turtle: \{reason_of(err)}")
  }
  self.bump_workspace_generation(request.workspace.workspace)
  self.list_workspace_dictionary(request.workspace)
}

///|
/// Evaluates live document scorecards and Rego v1 transition gates for one peer
/// workspace through `AnalysisExecutor`.
async fn App::evaluate_workspace_sdlc(
  self : App,
  target : @app.WorkspaceRef,
) -> @app.WorkspaceSdlc raise Refusal {
  self.analysis_executor().evaluate_workspace_sdlc(target)
}

///|
/// Validates and persists `.mission-control/workflow.toml` inside the workspace
/// root under symlink containment, then returns the freshly evaluated `WorkspaceSdlc`.
async fn App::save_workspace_workflow(
  self : App,
  request : @app.SaveWorkspaceWorkflow,
) -> @app.WorkspaceSdlc raise Refusal {
  let ws_root = self.resolve_workspace_root(request.workspace)
  let real_root = match self.machine.real_path(ws_root) {
    Resolved(r) => r
    Missing =>
      raise Refusal("Workspace folder is missing: \{ws_root.to_string()}.")
    TimedOut =>
      raise Refusal(
        "Timed out resolving workspace folder: \{ws_root.to_string()}.",
      )
    Failed(reason) =>
      raise Refusal("Cannot access workspace folder: \{reason}.")
  }
  // The name of a usable workflow pack of the workspace or of the policy root
  // is a valid preset, so the save reads the workflow files. The server writes
  // the settings also when a layer refuses one: the reply then has the refused
  // step and its problem (SRV-2).
  let workflow_paths = CommentsPaths(ws_root)
  let workflow_files = read_workspace_workflow_files(
    workflow_paths,
    Listings(workflow_paths),
  )
  let toml = @core.serialize_workflow_toml(
    preset=request.preset,
    min_scorecard=request.min_scorecard,
    require_security_gate=request.require_security_gate,
    files=workflow_files,
  ) catch {
    err => raise Refusal(err.message())
  }
  let mc_tp = @app.TreePath(".mission-control") catch {
    _ => abort(".mission-control is a valid TreePath")
  }
  let wf_tp = @app.TreePath(".mission-control/workflow.toml") catch {
    _ => abort(".mission-control/workflow.toml is a valid TreePath")
  }
  let mc_dir = ws_root.join_tree(mc_tp)
  let wf_file = ws_root.join_tree(wf_tp)
  ensure_folder(mc_dir.to_string()) catch {
    err =>
      raise Refusal(
        "Could not create .mission-control folder: \{reason_of(err)}",
      )
  }
  match self.machine.real_path(mc_dir) {
    Resolved(real_mc) =>
      if !real_root.contains(real_mc) {
        raise Refusal(
          "Refused to write outside workspace root: .mission-control escapes workspace.",
        )
      }
    Missing | TimedOut | Failed(_) =>
      raise Refusal("Could not verify canonical path of .mission-control.")
  }
  write_private(wf_file.to_string(), toml) catch {
    err =>
      raise Refusal(
        "Failed writing .mission-control/workflow.toml: \{reason_of(err)}",
      )
  }
  self.bump_workspace_generation(request.workspace.workspace)
  self.evaluate_workspace_sdlc(request.workspace) catch {
    Refusal(msg) =>
      raise Refusal(
        "Workflow settings were saved to .mission-control/workflow.toml, but scores are not available: \{msg}",
      )
  }
}

///|
/// Re-observes a project after a workspace lifecycle mutation, saves updated
/// `projects.toml` if needed, publishes `workspaces_changed`, and returns the
/// fresh wire `ProjectWorkspaces`.
async fn App::refresh_after_mutation(
  self : App,
  project_id : @app.ProjectId,
  invalidate~ : Bool = false,
) -> @app.ProjectWorkspaces raise Refusal {
  let entry = self.entry_of(project_id)
  let linked = []
  let obs = self.registered_observation(entry, linked~)
  self.lock.acquire()
  defer self.lock.release()
  let current = self.projects.entry(project_id) catch {
    UnknownProject(missing) => raise no_project(missing)
  }
  let (updated, domain_ws, _) = current.reconcile(obs)
  let updated = if invalidate {
    updated.with_registrations(registrations(updated).invalidate())
  } else {
    updated
  }
  let wire_ws = membership_wire(updated, domain_ws, linked)
  if updated != current {
    self.save(self.projects.replace_entry(updated)) |> ignore
  }
  self.publish_workspaces(project_id, wire_ws, force=true)
  wire_ws
}

///|
/// Requires that `entry` is anchored at a Git repository store, returning that
/// store path or raising a clear `Refusal`.
async fn require_git_store(
  entry : @core.Entry,
) -> @core.FolderPath raise Refusal {
  guard same_store(entry) else {
    raise Refusal(
      "The registered repository is unavailable or has been replaced.",
    )
  }
  match entry.anchor {
    Repository(backend~, store~, ..) if backend == @app.BackendId::git() =>
      store
    _ =>
      raise Refusal(
        "Workspace lifecycle operations require a Git repository project.",
      )
  }
}

///|
/// Creates a new linked Git worktree for a Git project and publishes
/// `workspaces_changed`.
async fn App::create_workspace(
  self : App,
  request : @app.CreateWorkspace,
) -> @app.WorkspaceMutation raise Refusal {
  let membership = self.membership_lock(request.project)
  membership.acquire()
  defer membership.release()
  let entry = self.entry_of(request.project)
  let store = require_git_store(entry)
  let outcome = answer(
    @core.git_create_worktree(
      store,
      request.path,
      request.branch,
      start_point=request.start_point,
    ),
    self.machine,
  )
  let detail = match outcome {
    Succeeded(msg) => msg
    Refused(msg) => raise Refusal(msg)
  }
  let result = self.bind_root(
    entry,
    request.path,
    Some(request.branch),
    None,
    Created,
  ) catch {
    Refusal(msg) =>
      raise Refusal(
        "Git created \{request.path}. Add it to recover the registration. \{msg}",
      )
  }
  { ..result, action: "create", detail, }
}

///|
/// Renames the active Git branch of a workspace and publishes `workspaces_changed`.
async fn App::rename_workspace(
  self : App,
  request : @app.RenameWorkspace,
) -> @app.WorkspaceMutation raise Refusal {
  let membership = self.membership_lock(request.workspace.project)
  membership.acquire()
  defer membership.release()
  let entry = self.entry_of(request.workspace.project)
  let _ = require_git_store(entry)
  let ws_root = self.resolve_workspace_root(request.workspace)
  let outcome = answer(
    @core.git_rename_worktree(ws_root, request.new_branch),
    self.machine,
  )
  let detail = match outcome {
    Succeeded(msg) => msg
    Refused(msg) => raise Refusal(msg)
  }
  self.bump_workspace_generation(request.workspace.workspace)
  let workspaces = self.refresh_after_mutation(request.workspace.project)
  {
    project: request.workspace.project,
    workspace: Some(request.workspace.workspace),
    action: "rename",
    detail,
    workspaces,
  }
}

///|
/// Resets a Git workspace to a target commit or `HEAD`, refusing dirty trees
/// unless `hard = true`, and publishes `workspaces_changed`.
async fn App::reset_workspace(
  self : App,
  request : @app.ResetWorkspace,
) -> @app.WorkspaceMutation raise Refusal {
  let membership = self.membership_lock(request.workspace.project)
  membership.acquire()
  defer membership.release()
  let entry = self.entry_of(request.workspace.project)
  let _ = require_git_store(entry)
  let ws_root = self.resolve_workspace_root(request.workspace)
  let outcome = answer(
    @core.git_reset_worktree(ws_root, target=request.target, hard=request.hard),
    self.machine,
  )
  let detail = match outcome {
    Succeeded(msg) => msg
    Refused(msg) => raise Refusal(msg)
  }
  self.bump_workspace_generation(request.workspace.workspace)
  let workspaces = self.refresh_after_mutation(
    request.workspace.project,
    invalidate=true,
  )
  {
    project: request.workspace.project,
    workspace: Some(request.workspace.workspace),
    action: "reset",
    detail,
    workspaces,
  }
}

///|
/// Removes a non-default linked Git worktree and publishes `workspaces_changed`.
/// Refuses deleting the default/main workspace.
async fn App::delete_workspace(
  self : App,
  request : @app.DeleteWorkspace,
) -> @app.WorkspaceMutation raise Refusal {
  let membership = self.membership_lock(request.workspace.project)
  membership.acquire()
  defer membership.release()
  let entry = self.entry_of(request.workspace.project)
  let store = require_git_store(entry)
  let linked = []
  let obs = self.registered_observation(entry, linked~)
  let (_, domain_ws, _) = entry.reconcile(obs)
  let ws_root : @core.FolderPath = match domain_ws {
    Populated(set) => {
      if set.default_id() == request.workspace.workspace {
        raise Refusal(
          "Refused to delete the default workspace of this repository.",
        )
      }
      match set.get(request.workspace.workspace) {
        Some(ws) if ws.folder == Present &&
          linked.contains(ws.id) &&
          answer(@core.checkout_role(ws.root, store), self.machine) ==
          Some(false) => ws.root
        Some(_) =>
          raise Refusal(
            "Only a linked, present, non-default checkout can be deleted.",
          )
        None =>
          raise Refusal(
            "No workspace has the ID \{request.workspace.workspace.to_string()} in project \{request.workspace.project.to_string()}.",
          )
      }
    }
    _ =>
      raise Refusal(
        "No workspace has the ID \{request.workspace.workspace.to_string()} in project \{request.workspace.project.to_string()}.",
      )
  }
  let outcome = answer(
    @core.git_delete_worktree(store, ws_root, force=request.force),
    self.machine,
  )
  let detail = match outcome {
    Succeeded(msg) => msg
    Refused(msg) => raise Refusal(msg)
  }
  self.commit_membership(
    entry,
    registrations(entry).forget(request.workspace.workspace),
    "delete",
    detail,
    None,
  ) catch {
    Refusal(msg) =>
      raise Refusal(
        "Git removed \{ws_root.to_string()}. Forget the missing registration. \{msg}",
      )
  }
}

///|
/// Resolves effective UI layout configuration via `moon-lander-config`
/// conventions for the optional active workspace.
async fn App::get_ui_config(
  self : App,
  request : @app.UiConfigRequest,
) -> @app.WorkspaceUiConfig raise Refusal {
  let ws_root : @core.FolderPath? = match request.workspace {
    Some(ws_ref) => Some(self.resolve_workspace_root(ws_ref))
    None => None
  }
  answer(
    @core.resolve_ui_config(ws_root, self.workspace_environment(ws_root)),
    self.machine,
  ).wire
}

///|

///|
/// Verifies that `target` and its nearest existing ancestor resolve strictly
/// inside `root`, refusing symlink escapes before or after directory creation.
async fn App::verify_workspace_config_containment(
  self : App,
  root : @core.FolderPath,
  target : @core.FolderPath,
) -> Unit raise Refusal {
  let real_root = match self.machine.real_path(root) {
    Resolved(r) => r
    Missing =>
      raise Refusal("Workspace folder is missing: \{root.to_string()}.")
    TimedOut =>
      raise Refusal(
        "Timed out resolving workspace folder: \{root.to_string()}.",
      )
    Failed(reason) =>
      raise Refusal("Cannot access workspace folder: \{reason}.")
  }
  // Check the target's parent (walking up to the nearest existing ancestor if
  // intermediate subdirectories do not yet exist).
  let mut cursor : @core.FolderPath? = target.parent()
  while cursor is Some(dir) {
    match self.machine.real_path(dir) {
      Resolved(real_dir) => {
        if !real_root.contains(real_dir) {
          raise Refusal(
            "Refused to write outside workspace root: \{dir.to_string()} escapes workspace.",
          )
        }
        break
      }
      Missing => {
        if dir == root {
          break
        }
        cursor = dir.parent()
      }
      TimedOut =>
        raise Refusal("Timed out verifying workspace configuration folder.")
      Failed(reason) =>
        raise Refusal(
          "Could not verify workspace configuration folder: \{reason}.",
        )
    }
  }
  match self.machine.real_path(target) {
    Resolved(real_target) =>
      if !real_root.contains(real_target) {
        raise Refusal(
          "Refused to write outside workspace root: \{target.to_string()} escapes workspace.",
        )
      }
    Missing => ()
    TimedOut =>
      raise Refusal("Timed out verifying workspace configuration file.")
    Failed(reason) =>
      raise Refusal("Could not verify workspace configuration file: \{reason}.")
  }
}

///|
/// Persists a UI layout setting (`[ui.panels]` or `[ui] nav_panel`) to the
/// requested `moon-lander-config` scope (`LocalProject`, `User`, or `Global`)
/// and returns the freshly resolved `WorkspaceUiConfig`.
async fn App::save_ui_config(
  self : App,
  request : @app.SaveUiConfigRequest,
) -> @app.WorkspaceUiConfig raise Refusal {
  self.config_write_lock.acquire()
  defer self.config_write_lock.release()
  let ws_root : @core.FolderPath? = match request.workspace {
    Some(ws_ref) => Some(self.resolve_workspace_root(ws_ref))
    None =>
      if request.scope == LocalProject {
        raise Refusal(
          "Open a project workspace before saving settings at the Local Project level.",
        )
      } else {
        None
      }
  }
  let resolved = answer(
    @core.resolve_ui_config(ws_root, self.host_env),
    self.machine,
  )
  let target = match resolved.target_for(request.scope) {
    Some(path) => path
    None =>
      raise Refusal(
        "Could not resolve a configuration file path for \{request.scope.label()} scope.",
      )
  }
  // Enforce workspace symlink containment when writing at Local Project level.
  if request.scope == LocalProject && ws_root is Some(root) {
    self.verify_workspace_config_containment(root, target)
  }
  let existing : String = match
    self.machine.read_file(target, @core.ReadLimit::standard()) {
    Found(content) => content
    Missing => ""
    TooLarge =>
      raise Refusal(
        "Configuration file \{target.to_string()} exceeds 1 MiB and cannot be edited automatically.",
      )
    TimedOut =>
      raise Refusal(
        "Timed out reading configuration file \{target.to_string()}.",
      )
    Failed(reason) =>
      raise Refusal(
        "Could not read configuration file \{target.to_string()}: \{reason}.",
      )
  }
  let has_dictionary = match request.dictionary {
    Some(d) => !d.is_empty()
    None => false
  }
  if request.panels is None && request.nav_panel is None && !has_dictionary {
    raise Refusal(
      "At least one UI configuration section (`nav_panel`, `panels`, or `dictionary`) must be provided.",
    )
  }
  let mut updated = existing
  match request.panels {
    Some(panels) => updated = @core.upsert_ui_panels_toml(updated, panels)
    None =>
      if request.nav_panel is Some(nav_panel) {
        updated = @core.upsert_ui_nav_panel_toml(updated, nav_panel)
      }
  }
  if request.dictionary is Some(dictionary) {
    updated = @core.upsert_ui_dictionary_toml(updated, dictionary)
  }
  @core.validate_config_file_content(target, updated) catch {
    InvalidSyntax(message~, ..) =>
      raise Refusal(
        "Refused to write invalid TOML to \{target.name()}: \{message}",
      )
  }
  if target.parent() is Some(parent_dir) {
    @fs.mkdir(
      parent_dir.to_string(),
      permission=0o755,
      recursive=true,
      allow_exist=true,
    ) catch {
      err =>
        raise Refusal(
          "Could not create configuration folder \{parent_dir.to_string()}: \{reason_of(err)}",
        )
    }
    if request.scope == LocalProject && ws_root is Some(root) {
      self.verify_workspace_config_containment(root, target)
    }
  }
  write_config_file(target.to_string(), updated) catch {
    err =>
      raise Refusal(
        "Could not save \{request.scope.label()} configuration to \{target.to_string()}: \{reason_of(err)}",
      )
  }
  answer(@core.resolve_ui_config(ws_root, self.host_env), self.machine).wire
}

///|
/// Lists all resolved configuration files across Local Override, Project, User,
/// and Global scopes for the Settings Config Editor.
async fn App::list_config_files(
  self : App,
  request : @app.ListConfigFilesRequest,
) -> @app.WorkspaceConfigFiles raise Refusal {
  let ws_root : @core.FolderPath? = match request.workspace {
    Some(ws_ref) => Some(self.resolve_workspace_root(ws_ref))
    None => None
  }
  answer(
    @core.resolve_config_files(ws_root, self.workspace_environment(ws_root)),
    self.machine,
  ).wire
}

///|
/// Validates raw TOML/YAML text via `moon-lander-config`, writes it atomically
/// to the target scope file (enforcing workspace containment for Project and
/// Local Override scopes), and returns the refreshed `WorkspaceConfigFiles`.
async fn App::save_config_file(
  self : App,
  request : @app.SaveConfigFileRequest,
) -> @app.WorkspaceConfigFiles raise Refusal {
  self.config_write_lock.acquire()
  defer self.config_write_lock.release()
  let needs_workspace = request.scope == Project ||
    request.scope == LocalOverride
  let ws_root : @core.FolderPath? = match request.workspace {
    Some(ws_ref) => Some(self.resolve_workspace_root(ws_ref))
    None =>
      if needs_workspace {
        raise Refusal(
          "Open a project workspace before editing \{request.scope.label()} configuration.",
        )
      } else {
        None
      }
  }
  let resolved = answer(
    @core.resolve_config_files(ws_root, self.host_env),
    self.machine,
  )
  let target = match resolved.target_for(request.scope) {
    Some(path) => path
    None =>
      raise Refusal(
        "Could not resolve a configuration file path for \{request.scope.label()} scope.",
      )
  }
  let target_str = target.to_string()
  @core.validate_config_file_content(target, request.content) catch {
    InvalidSyntax(message~, ..) =>
      raise Refusal("Syntax error in \{target.name()}: \{message}")
  }
  if needs_workspace && ws_root is Some(root) {
    self.verify_workspace_config_containment(root, target)
  }
  if target.parent() is Some(parent_dir) {
    @fs.mkdir(
      parent_dir.to_string(),
      permission=0o755,
      recursive=true,
      allow_exist=true,
    ) catch {
      err =>
        raise Refusal(
          "Could not create configuration folder \{parent_dir.to_string()}: \{reason_of(err)}",
        )
    }
    if needs_workspace && ws_root is Some(root) {
      self.verify_workspace_config_containment(root, target)
    }
  }
  write_config_file(target_str, request.content) catch {
    err =>
      raise Refusal(
        "Could not save \{request.scope.label()} configuration to \{target_str}: \{reason_of(err)}",
      )
  }
  answer(@core.resolve_config_files(ws_root, self.host_env), self.machine).wire
}

///|
/// The event `project_shown` for a view that connects now, if a project waits for it.
/// Only the first window gets it.
fn App::greeting(self : App, surface : @app.Surface) -> @app.ShownProject? {
  guard surface is Desktop else { return None }
  let (project, waiting) = self.waiting.take((self.now)())
  self.waiting = waiting
  project.map(project => { project, surface, })
}

///|
/// Tells the views that the server stops, and asks for the stop. Two views can
/// do this at the same time, and the second call then only gets the reply.
fn App::stop_app(self : App) -> @app.Stopping {
  if !self.stopping {
    self.stopping = true
    self.emit_domain_event(
      @app.app_stopping.name(),
      @app.Stopping::{ }.to_json(),
      summary="Server stopping",
    )
    (self.stop)()
  }
  @app.Stopping::{ }
}

///|
/// Writes a new list to the file, makes it the list of the app, and publishes
/// it. The caller holds the lock. `found` is a folder that the call checked.
/// Gives the details of the projects.
async fn App::save(
  self : App,
  next : @core.ProjectList,
  found? : @core.FolderPath,
) -> Array[@app.Project] raise Refusal {
  let path = self.folder.projects()
  save_registrations(path, self.projects, next, self.folder.platform()) catch {
    error =>
      raise Refusal(
        "The project list is not saved in \{path}: \{reason_of(error)}",
      )
  }
  // Include project removal, rebind and lifecycle changes in the generation
  // used by both executors. Recording an opening time does not invalidate it.
  for previous in self.projects.entries() {
    let replacement = next.entries().iter().find_first(p => p.id == previous.id)
    if replacement.map(p => p.membership_revision()) !=
      Some(previous.membership_revision()) {
      for root in previous.known_roots() {
        self.bump_workspace_generation(@core.workspace_id_of(root))
      }
    }
  }
  self.projects = next
  self.registered_roots.val = next.registered_roots()
  if found is Some(folder) {
    self.states.record_present(folder)
  }
  let projects = self.describe(next)
  self.emit_domain_event(
    @app.projects_changed.name(),
    ToJson::to_json(projects),
    summary="Updated project list (\{projects.length()} listed)",
  )
  projects
}

///|
/// The details of each project, with the last known state of its folder. It does
/// not wait.
fn App::describe(self : App, list : @core.ProjectList) -> Array[@app.Project] {
  list.describe(
    entry => self.states.state_of(entry.check_folder()),
    demo_area=self.demo_area,
  )
}

///|
/// The folders of the list checked for presence.
fn App::folders(self : App) -> Array[@core.FolderPath] {
  self.projects.entries().iter().map(entry => entry.check_folder()).collect()
}

///|
fn App::entry_of(self : App, id : @app.ProjectId) -> @core.Entry raise Refusal {
  self.projects.entry(id) catch {
    UnknownProject(missing) => raise no_project(missing)
  }
}

///|
/// The folder of a project in the list.
fn App::folder_of(
  self : App,
  id : @app.ProjectId,
) -> @core.FolderPath raise Refusal {
  self.entry_of(id).check_folder()
}

///|
fn project_of(
  projects : ArrayView[@app.Project],
  id : @app.ProjectId,
) -> @app.Project raise Refusal {
  match projects.iter().find_first(project => project.id == id) {
    Some(project) => project
    None => raise no_project(id)
  }
}

///|
fn no_project(id : @app.ProjectId) -> Refusal {
  Refusal("No project has the ID \{id.to_string()}.")
}

///|
pub extend Refusal with Eq::{not_equal, equal}

///|
pub extend Refusal with @debug.Debug::{to_repr}
