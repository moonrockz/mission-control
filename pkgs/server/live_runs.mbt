// Server-side `LiveRunService`: coordinates `LiveRunStore`, incremental
// projection caching (`stream_version` + `read_stream_from`), project-scoped
// cross-stream locking, Change 1 `EffectiveWorkflow` loading, Change 2
// authoritative `evaluate_model_policy` / `check_narrowing_compatible`,
// SignalR `live_run_changed` broadcasts, and `App` handlers (design LRUN-1..5).

///|
priv struct CachedLiveRun {
  version : Int64
  state : @runs.LiveRunState
  events : Array[@runs.StoredLiveRunEvent]
}

///|
/// Stateful server service for durable live workflow runs.
pub struct LiveRunService {
  priv source_wake : @cond_var.Cond
  priv store : Ref[&LiveRunStore]
  priv now : () -> @app.UnixMillis
  priv publish : (String, Json) -> Unit
  priv random : (Int32) -> Bytes?
  priv cache_mutex : @async.Mutex
  priv cache : Map[(@app.ProjectId, @app.LiveRunId), CachedLiveRun]
  priv mut id_counter : Int64
  priv model_catalog : Ref[@model_policy.ModelCatalog]
  priv workspace_policy_override : Ref[@model_policy.PolicyLayer?]
  /// Optional white-box test hook invoked after an initial pre-lock read and
  /// before acquiring `with_project_lock` so concurrency tests can deterministically
  /// force two conflicting cross-stream operations to race.
  priv before_lock_hook : Ref[(async (String) -> Unit noraise)?]
  /// Counter of incremental `read_stream_from` calls (for white-box cache tests).
  priv read_stream_calls : Ref[Int32]
}

///|
/// Creates a `LiveRunService` backed by `store`.
pub fn LiveRunService::LiveRunService(
  store~ : &LiveRunStore,
  now~ : () -> @app.UnixMillis,
  publish~ : (String, Json) -> Unit,
  random~ : (Int32) -> Bytes? = @env.rand,
) -> LiveRunService {
  {
    store: Ref(store),
    source_wake: @cond_var.Cond(),
    now,
    publish,
    random,
    cache_mutex: @async.Mutex(),
    cache: Map([]),
    id_counter: 0L,
    model_catalog: Ref(@runs.default_model_catalog()),
    workspace_policy_override: Ref(None),
    before_lock_hook: Ref(None),
    read_stream_calls: Ref(0),
  }
}

///|
fn LiveRunService::new_run_id(self : LiveRunService) -> @app.LiveRunId {
  self.id_counter += 1L
  let ts = (self.now)().to_int64()
  let suffix = match (self.random)(4) {
    Some(bytes) => {
      let hex = "0123456789abcdef"
      let sb = StringBuilder()
      for b in bytes {
        sb.write_char(hex[(b.to_int() >> 4) & 0x0f].to_int().unsafe_to_char())
        sb.write_char(hex[b.to_int() & 0x0f].to_int().unsafe_to_char())
      }
      sb.to_string()
    }
    None => "seq\{self.id_counter}"
  }
  let raw = "lr-\{ts}-\{suffix}-\{self.id_counter}"
  @app.LiveRunId(raw) catch {
    _ => abort("generated LiveRunId must be valid")
  }
}

///|
/// Replaces the underlying `LiveRunStore` and clears cached projections
/// (used by tests to inject custom stores or in-memory doubles).
pub fn LiveRunService::set_store(
  self : LiveRunService,
  store : &LiveRunStore,
) -> Unit {
  self.store.val = store
  self.cache.clear()
}

///|
/// Sets a custom trusted `ModelCatalog` on this service.
pub fn LiveRunService::set_model_catalog(
  self : LiveRunService,
  catalog : @model_policy.ModelCatalog,
) -> Unit {
  self.model_catalog.val = catalog
}

///|
/// Closes the underlying `LiveRunStore`.
pub async fn LiveRunService::close(self : LiveRunService) -> Unit noraise {
  self.store.val.close() catch {
    _ => ()
  }
}

///|
/// Loads or incrementally refreshes one live run stream into the projection
/// cache using `stream_version` and `read_stream_from(project, run, cached + 1)`.
async fn LiveRunService::load_run_cached(
  self : LiveRunService,
  project_id : @app.ProjectId,
  run_id : @app.LiveRunId,
) -> CachedLiveRun? raise LiveRunStoreError {
  let store = self.store.val
  let latest = store.stream_version(project_id, run_id)
  let key = (project_id, run_id)
  match latest {
    None => {
      self.cache_mutex.acquire()
      defer self.cache_mutex.release()
      self.cache.remove(key)
      None
    }
    Some(latest_ver) => {
      let existing : CachedLiveRun? = {
        self.cache_mutex.acquire()
        defer self.cache_mutex.release()
        self.cache.get(key)
      }
      match existing {
        Some(cached) if cached.version == latest_ver => Some(cached)
        Some(cached) if cached.version < latest_ver => {
          self.read_stream_calls.val += 1
          let delta = store.read_stream_from(
            project_id,
            run_id,
            cached.version + 1L,
          )
          let events_copy = cached.events.copy()
          let mut state = cached.state
          let mut ver = cached.version
          for stored in delta {
            if stored.sequence > ver {
              events_copy.push(stored)
              state = @runs.live_run_evolve(state, stored.event)
              ver = stored.sequence
            }
          }
          let updated : CachedLiveRun = {
            version: ver,
            state,
            events: events_copy,
          }
          self.cache_mutex.acquire()
          defer self.cache_mutex.release()
          self.cache[key] = updated
          Some(updated)
        }
        _ => {
          self.read_stream_calls.val += 1
          let all = store.read_stream_from(project_id, run_id, 1L)
          if all.is_empty() {
            return None
          }
          let events : Array[@runs.StoredLiveRunEvent] = []
          let mut state = @runs.LiveRunState::initial()
          let mut ver = 0L
          for stored in all {
            events.push(stored)
            state = @runs.live_run_evolve(state, stored.event)
            ver = stored.sequence
          }
          let fresh : CachedLiveRun = { version: ver, state, events, }
          self.cache_mutex.acquire()
          defer self.cache_mutex.release()
          self.cache[key] = fresh
          Some(fresh)
        }
      }
    }
  }
}

///|
/// Lists projected `LiveRunSummary` values for every live run of `project_id`,
/// degrading gracefully to `LiveRunsState::Unavailable(reason)` on store or
/// schema-version errors without affecting derived Git runs (design LRUN-4).
pub async fn LiveRunService::list_project_summaries(
  self : LiveRunService,
  project_id : @app.ProjectId,
) -> @app.LiveRunsState noraise {
  try {
    let run_ids = self.store.val.list_project_runs(project_id)
    let summaries : Array[@app.LiveRunSummary] = []
    for rid in run_ids {
      if self.load_run_cached(project_id, rid) is Some(cached) {
        if cached.state.to_summary() is Some(summary) {
          summaries.push(summary)
        }
      }
    }
    Known(ReadOnlyArray::from_array(summaries))
  } catch {
    err => Unavailable(err.message())
  }
}

///|
/// Reads optional workspace-level `.mission-control/model-policy.yaml` if
/// present in `project_folder`.
async fn read_workspace_model_policy(
  project_folder : @core.FolderPath,
) -> @model_policy.PolicyLayer? raise Refusal {
  let path = project_folder
    .child(".mission-control")
    .child("model-policy.yaml")
    .to_string()
  let exists = @fs.exists(path) catch { _ => false }
  if !exists {
    return None
  }
  let bytes = @fs.read_file(path) catch {
    err =>
      raise Refusal(
        "Could not read workspace model policy '\{path}': \{reason_of(err)}",
      )
  }
  let text = @utf8.decode(bytes.binary()[:]) catch {
    _ => raise Refusal("Workspace model policy '\{path}' is not valid UTF-8.")
  }
  let layer = @runs.parse_policy_layer_yaml("workspace", text) catch {
    err => raise Refusal(err.message())
  }
  Some(layer)
}

///|
/// Reads the workspace `WorkflowFiles` for a project root folder.
async fn read_project_workflow_files(
  project_folder : @core.FolderPath,
) -> @core.WorkflowFiles noraise {
  let workflow_paths = CommentsPaths(project_folder) catch {
    _ => return @core.WorkflowFiles::none()
  }
  read_workspace_workflow_files(workflow_paths, Listings(workflow_paths))
}

///|
/// Resolves a named Change 1 `EffectiveWorkflow` from `files` (supporting
/// built-ins, policy-root packs, workspace packs, and nested child workflows).
fn resolve_named_effective_workflow(
  files : @core.WorkflowFiles,
  workflow_name : @app.WireWorkflowName,
  builtins~ : ReadOnlyArray[@workflows.Definition] = @workflows.builtin_definitions(),
) -> @workflows.EffectiveWorkflow raise Refusal {
  let wanted_str = workflow_name.to_string()
  let wanted = @workflows.WorkflowName(wanted_str) catch {
    _ => raise Refusal("Invalid workflow name '\{wanted_str}'.")
  }
  // 1. Check active workspace workflow (and its normalized children).
  let default_ws = @core.WorkspaceWorkflow::of_files(files, builtins~)
  if default_ws.effective.name == wanted {
    return default_ws.effective
  }
  if default_ws.effective.child(wanted) is Some(child_wf) {
    return child_wf
  }
  // 2. Merge with explicit preset = wanted (resolves built-in, policy-root, and workspace packs).
  let (base_settings, notes) = match files.settings_text {
    Some(text) => @core.parse_workflow_settings(text)
    None => (@core.WorkflowSettings::none(), [])
  }
  let policy_packs : Array[@workflows.SourcedPack] = []
  let workspace_packs : Array[@workflows.SourcedPack] = []
  let collect_packs = (
    raw_files : ReadOnlyArray[@core.WorkflowPackFile],
    dest : Array[@workflows.SourcedPack],
  ) => {
    for f in raw_files {
      if f is PackText(path~, text~) {
        let parsed : @workflows.WorkflowPack? = Some(
          @workflows.WorkflowPack::parse(text),
        ) catch {
          _ => None
        }
        let pack_path : @workflows.PackPath? = Some(@workflows.PackPath(path)) catch {
          _ => None
        }
        match (parsed, pack_path) {
          (Some(pack), Some(pp)) => dest.push(@workflows.SourcedPack(pack, pp))
          _ => ()
        }
      }
    }
  }
  ignore((base_settings, notes))
  collect_packs(files.policy_packs, policy_packs)
  collect_packs(files.workspace_packs, workspace_packs)
  let merged = @workflows.merge(
    builtins~,
    policy=@workflows.PolicyLayer(preset=NoPreset, packs=policy_packs[:]),
    workspace=@workflows.WorkspaceLayer(preset=wanted, packs=workspace_packs[:]),
  )
  if merged.name == wanted {
    return merged
  }
  // 3. Direct built-in fallback.
  if builtins.iter().find_first(d => d.name == wanted) is Some(def) {
    return def.effective()
  }
  raise Refusal("Unknown workflow '\{wanted_str}'.")
}

///|
/// Builds nested `LiveRunChildNode` trees beneath `parent_id` from all project
/// summaries.
fn build_child_tree(
  parent_id : @app.LiveRunId,
  all : Array[@app.LiveRunSummary],
  visited : Array[@app.LiveRunId],
) -> ReadOnlyArray[@app.LiveRunChildNode] {
  let children : Array[@app.LiveRunChildNode] = []
  for item in all {
    if item.binding.parent_run_id() == Some(parent_id) &&
      !visited.contains(item.run_id) {
      let next_visited = visited.copy()
      next_visited.push(item.run_id)
      children.push({
        summary: item,
        children: build_child_tree(item.run_id, all, next_visited),
      })
    }
  }
  children.sort_by((a, b) => {
    Compare::compare(a.summary.run_id, b.summary.run_id)
  })
  ReadOnlyArray::from_array(children)
}

///|
/// Loads ancestor chain (from root down to immediate parent) and direct open
/// child count for `run_id` inside `with_project_lock`.
async fn LiveRunService::collect_lineage(
  self : LiveRunService,
  project_id : @app.ProjectId,
  parent_run_id : @app.LiveRunId?,
  files : @core.WorkflowFiles,
) -> (
  @runs.ParentRunSnapshot?,
  Array[@workflows.EffectiveWorkflow],
  Array[@model_policy.PolicyLayer],
) raise Refusal {
  guard parent_run_id is Some(immediate_parent_id) else {
    return (None, [], [])
  }
  let chain_rev : Array[(@app.LiveRunId, @runs.LiveRunState)] = []
  let seen : Array[@app.LiveRunId] = []
  let mut cursor : @app.LiveRunId? = Some(immediate_parent_id)
  while cursor is Some(cid) {
    if seen.contains(cid) {
      raise Refusal("Cyclic live run parent chain.")
    }
    seen.push(cid)
    let loaded = self.load_run_cached(project_id, cid) catch {
      err => raise Refusal(err.message())
    }
    match loaded {
      Some(cached) if cached.state.is_started() => {
        chain_rev.push((cid, cached.state))
        cursor = match cached.state.binding() {
          Some(b) => b.parent_run_id()
          None => None
        }
      }
      _ => break
    }
  }
  guard !chain_rev.is_empty() else { return (None, [], []) }
  // Reverse into root -> ... -> immediate parent order.
  let ancestor_wfs : Array[@workflows.EffectiveWorkflow] = []
  let parent_run_layers : Array[@model_policy.PolicyLayer] = []
  let ancestor_ids : Array[@app.LiveRunId] = []
  let mut idx = chain_rev.length() - 1
  while idx >= 0 {
    let (aid, astate) = chain_rev[idx]
    ancestor_ids.push(aid)
    if astate.workflow() is Some(wf_name) {
      let wf = self.pinned(project_id, aid, astate, files, wf_name)
      ancestor_wfs.push(wf)
    }
    for l_idx, layer_policy in astate.policy_layers() {
      let layer = @runs.make_policy_layer(
        "run:\{aid.to_string()}:\{l_idx}",
        layer_policy,
      ) catch {
        err => raise Refusal(err.message())
      }
      parent_run_layers.push(layer)
    }
    idx -= 1
  }
  let (_, pstate) = chain_rev[0]
  guard pstate.project() is Some(p_proj) &&
    pstate.binding() is Some(p_binding) &&
    ancestor_wfs.last() is Some(p_wf) else {
    return (None, [], [])
  }
  let snap : @runs.ParentRunSnapshot = {
    project: p_proj,
    run_id: immediate_parent_id,
    level: p_binding.level(),
    status: pstate.status(),
    workflow: p_wf,
    ancestor_ids: ReadOnlyArray::from_array(ancestor_ids),
  }
  (Some(snap), ancestor_wfs, parent_run_layers)
}

///|
/// Counts direct children of `run_id` in `project_id` whose status is `Active`
/// or `Blocked` (must be called under `with_project_lock`).
async fn LiveRunService::count_open_children(
  self : LiveRunService,
  project_id : @app.ProjectId,
  run_id : @app.LiveRunId,
) -> Int32 raise LiveRunStoreError {
  let all_ids = self.store.val.list_project_runs(project_id)
  let mut count = 0
  for cid in all_ids {
    if cid == run_id {
      continue
    }
    if self.load_run_cached(project_id, cid) is Some(cached) {
      if cached.state.binding() is Some(b) &&
        b.parent_run_id() == Some(run_id) &&
        !cached.state.is_terminal() {
        count += 1
      }
    }
  }
  count
}

///|
/// Builds `LiveRunDetail` for `run_id` in `project_id`.
async fn LiveRunService::build_detail(
  self : LiveRunService,
  project_id : @app.ProjectId,
  run_id : @app.LiveRunId,
  files : @core.WorkflowFiles,
) -> @app.LiveRunDetail raise Refusal {
  let cached = match
    (self.load_run_cached(project_id, run_id) catch {
      err => raise Refusal(err.message())
    }) {
    Some(c) if c.state.is_started() => c
    _ =>
      raise Refusal(
        "Live run '\{run_id.to_string()}' does not exist in project '\{project_id.to_string()}'.",
      )
  }
  guard cached.state.to_summary() is Some(summary) else {
    raise Refusal("Live run '\{run_id.to_string()}' has no summary state.")
  }
  let all_ids = self.store.val.list_project_runs(project_id) catch {
    err => raise Refusal(err.message())
  }
  let all_summaries : Array[@app.LiveRunSummary] = []
  for cid in all_ids {
    if (self.load_run_cached(project_id, cid) catch { _ => None })
      is Some(other) {
      if other.state.to_summary() is Some(s) {
        all_summaries.push(s)
      }
    }
  }
  let children = build_child_tree(run_id, all_summaries, [run_id])
  let workflow_drifted = match
    (Some(resolve_named_effective_workflow(files, summary.workflow)) catch {
      _ => None
    }) {
    Some(current_wf) =>
      @runs.workflow_digest(current_wf) != summary.workflow_digest
    None => true
  }
  {
    summary,
    policy: cached.state.latest_policy().map(@runs.level_policy_to_wire),
    open_blocked_items: ReadOnlyArray::from_array(
      cached.state.open_blocked().iter().map(i => i.to_wire()).collect(),
    ),
    resolved_blocked_items: ReadOnlyArray::from_array(
      cached.state.resolved_blocked().iter().map(i => i.to_wire()).collect(),
    ),
    children,
    workflow_drifted,
  }
}

///|
fn LiveRunService::broadcast_changed(
  self : LiveRunService,
  project : @app.ProjectId,
  run_id : @app.LiveRunId,
  version : Int64,
  status : @app.LiveRunStatus,
) -> Unit {
  let payload : @app.LiveRunChanged = { project, run_id, version, status, }
  self.source_wake.signal()
  (self.publish)(@app.live_run_changed.name(), payload.to_json())
}

///|
/// Helper running `body` inside `store.with_project_lock(project_id)` while
/// preserving typed `Refusal` errors cleanly.
async fn[T] LiveRunService::run_locked(
  self : LiveRunService,
  project_id : @app.ProjectId,
  tag : String,
  body : async () -> T raise Refusal,
) -> T raise Refusal {
  if self.before_lock_hook.val is Some(hook) {
    hook(tag)
  }
  let out : Ref[Result[T, Refusal]?] = Ref(None)
  self.store.val.with_project_lock(project_id, () => {
    let res : Result[T, Refusal] = Ok(body()) catch { err => Err(err) }
    out.val = Some(res)
  }) catch {
    err => raise Refusal(err.message())
  }
  match out.val {
    Some(Ok(v)) => v
    Some(Err(err)) => raise err
    None => raise Refusal("Project lock exited without producing a result.")
  }
}

///|
/// Starts a durable live workflow run (`start_live_run`).
pub async fn LiveRunService::start_live_run(
  self : LiveRunService,
  request : @app.StartLiveRunRequest,
  project_folder : @core.FolderPath,
) -> @app.LiveRunDetail raise Refusal {
  self.start_bound(request, project_folder, None)
}

///|
fn improvement_definition(wf : @workflows.EffectiveWorkflow) -> Bool {
  wf.definition.to_string() == "improvement-v1" &&
  wf.applied
  .iter()
  .any(pack => pack.source is BuiltIn(name) && name == wf.definition)
}

///|
priv struct DraftGuard {
  start : PlanStart
  allowed : () -> Bool
  trigger : DraftCommit?
}

///|
async fn LiveRunService::start_bound(
  self : LiveRunService,
  request : @app.StartLiveRunRequest,
  project_folder : @core.FolderPath,
  draft : DraftGuard?,
) -> @app.LiveRunDetail raise Refusal {
  let files = read_project_workflow_files(project_folder)
  let ws_policy = match self.workspace_policy_override.val {
    Some(p) => Some(p)
    None => read_workspace_model_policy(project_folder)
  }
  let parsed_policy : @model_policy.LevelPolicy? = match request.policy {
    Some(wp) =>
      Some(
        @runs.level_policy_from_wire(wp) catch {
          err => raise Refusal(err.message())
        },
      )
    None => None
  }
  let run_id = match request.run_id {
    Some(id) => id
    None => self.new_run_id()
  }
  let (new_version, status) = self.run_locked(
    request.project,
    "start:\{run_id.to_string()}",
    () => {
      let existing_state = match
        (self.load_run_cached(request.project, run_id) catch {
          err => raise Refusal(err.message())
        }) {
        Some(c) => c.state
        None => @runs.LiveRunState::initial()
      }
      if draft is Some(check) {
        guard (check.allowed)() else {
          raise Refusal("Draft access is no longer available.")
        }
        if existing_state.to_summary() is Some(saved) {
          guard saved.workflow == request.workflow &&
            saved.binding == request.binding else {
            raise Refusal("Draft run identity conflict.")
          }
          return (saved.version, saved.status)
        }
        if check.start is Child(parent, version) {
          let loaded = self.load_run_cached(request.project, parent) catch {
            err => raise Refusal(err.message())
          }
          guard loaded is Some(cached) &&
            cached.version == version &&
            cached.state.to_summary() is Some(summary) &&
            summary.project == request.project &&
            summary.status is Active &&
            summary.stage.to_string() == "improve" else {
            raise Refusal(
              "Refresh the parent. It must still be active in Improve at the selected version.",
            )
          }
        }
      }
      let (parent_snap, ancestor_wfs, parent_run_layers) = self.collect_lineage(
        request.project,
        request.binding.parent_run_id(),
        files,
      )
      if draft is Some({ start: Child(_, _), .. }) {
        guard parent_snap is Some(parent) &&
          (
            parent.workflow.definition.to_string() == "product-lifecycle-v1" ||
            parent.workflow.definition.to_string() == "product-lifecycle"
          ) else {
          raise Refusal("Choose an active product lifecycle parent.")
        }
      }
      let eff_wf = resolve_named_effective_workflow(files, request.workflow)
      guard improvement_definition(eff_wf) == (draft is Some(_)) else {
        raise Refusal(
          "Start an improvement draft with accepted learning revisions.",
        )
      }
      let wf_chain = ancestor_wfs.copy()
      wf_chain.push(eff_wf)
      let stage_id = @workflows.StageId(request.stage.to_string()) catch {
        _ => raise Refusal("Invalid stage id '\{request.stage}'.")
      }
      let step_id : @workflows.StepId? = match request.step {
        Some(s) =>
          Some(
            @workflows.StepId(s.to_string()) catch {
              _ => raise Refusal("Invalid step id '\{s}'.")
            },
          )
        None => None
      }
      let (wf_layers, stage_layer, step_layer) = @runs.extract_workflow_policy_layers(
        wf_chain[:],
        stage_id,
        step_id,
      ) catch {
        err => raise Refusal(err.message())
      }
      let upper_stack = @runs.compose_policy_stack(
        workspace?=ws_policy,
        workflow_chain=wf_layers[:],
        stage?=stage_layer,
        step?=step_layer,
        parent_run_chain=parent_run_layers[:],
      )
      let now = (self.now)()
      let decision = @runs.live_run_decide(
        StartRun(
          project=request.project,
          run_id~,
          binding=request.binding,
          workflow_name=request.workflow,
          effective_workflow=eff_wf,
          stage=request.stage,
          step=request.step,
          policy=parsed_policy,
          catalog=self.model_catalog.val,
          upper_stack~,
          hierarchy={ parent: parent_snap, open_child_count: 0, },
          now~,
        ),
        existing_state,
      )
      guard decision is Ok(events) else {
        match decision {
          Err(rej) => raise Refusal(rej.message())
          Ok(_) => abort("unreachable")
        }
      }
      self.retain(
        definition_archive(
          request.project,
          run_id,
          request.workflow,
          @runs.workflow_digest(eff_wf),
          files,
        ),
      )
      let append = async fn() -> Int64 raise Refusal {
        if draft is Some(check) && !(check.allowed)() {
          raise Refusal("Draft access is no longer available.")
        }
        self.store.val.append(request.project, run_id, NoStream, events) catch {
          err => raise Refusal(err.message())
        }
      }
      let ver = match draft {
        Some({ trigger: Some(check), .. }) =>
          check.commit(request.project, append)
        _ => append()
      }
      let next_state = @runs.fold_live_run_events_from(
        existing_state,
        events[:],
      )
      (ver, next_state.status())
    },
  )
  self.broadcast_changed(request.project, run_id, new_version, status)
  self.build_detail(request.project, run_id, files)
}

///|
/// Advances, narrows policy, resolves a blocked action item, completes, or
/// cancels a live workflow run (`advance_live_run`).
pub async fn LiveRunService::advance_live_run(
  self : LiveRunService,
  request : @app.AdvanceLiveRunRequest,
  project_folder : @core.FolderPath,
) -> @app.LiveRunDetail raise Refusal {
  self.advance_checked(request, project_folder, () => true)
}

///|
async fn LiveRunService::advance_checked(
  self : LiveRunService,
  request : @app.AdvanceLiveRunRequest,
  project_folder : @core.FolderPath,
  allowed : () -> Bool,
) -> @app.LiveRunDetail raise Refusal {
  let files = read_project_workflow_files(project_folder)
  let ws_policy = match self.workspace_policy_override.val {
    Some(p) => Some(p)
    None => read_workspace_model_policy(project_folder)
  }
  let (new_version, status) = self.run_locked(
    request.project,
    "advance:\{request.run_id.to_string()}",
    () => {
      let cached = match
        (self.load_run_cached(request.project, request.run_id) catch {
          err => raise Refusal(err.message())
        }) {
        Some(c) if c.state.is_started() => c
        _ =>
          raise Refusal(
            "Live run '\{request.run_id.to_string()}' does not exist in project '\{request.project.to_string()}'.",
          )
      }
      let state = cached.state
      let expected_ver : @eventing.ExpectedVersion = match
        request.expected_version {
        Some(v) =>
          @eventing.ExpectedVersion::Exact(
            @eventing.StreamVersion(v) catch {
              _ => raise Refusal("expected_version must be >= 1, got \{v}.")
            },
          )
        None =>
          @eventing.ExpectedVersion::Exact(
            @eventing.StreamVersion(cached.version) catch {
              _ => raise Refusal("corrupt cached version \{cached.version}.")
            },
          )
      }
      let now = (self.now)()
      let cmd : @runs.LiveRunCommand = match request.action {
        AdvanceStage(stage~, step~, gate_satisfied~) => {
          guard state.workflow() is Some(wf_name) else {
            raise Refusal("Live run has no bound workflow.")
          }
          let eff_wf = self.pinned(
            request.project,
            request.run_id,
            state,
            files,
            wf_name,
          )
          if improvement_definition(eff_wf) &&
            stage.to_string() != "trial-decision" {
            raise Refusal(
              "Trial and promotion require a separate human decision.",
            )
          }
          AdvanceStage(
            effective_workflow=eff_wf,
            stage~,
            step~,
            gate_satisfied~,
            now~,
          )
        }
        NarrowPolicy(policy~) => {
          let parsed = @runs.level_policy_from_wire(policy) catch {
            err => raise Refusal(err.message())
          }
          guard state.workflow() is Some(wf_name) &&
            state.stage() is Some(cur_stage) else {
            raise Refusal("Live run has no bound workflow or stage.")
          }
          let eff_wf = self.pinned(
            request.project,
            request.run_id,
            state,
            files,
            wf_name,
          )
          let parent_id = match state.binding() {
            Some(b) => b.parent_run_id()
            None => None
          }
          let (_, ancestor_wfs, parent_run_layers) = self.collect_lineage(
            request.project,
            parent_id,
            files,
          )
          let wf_chain = ancestor_wfs.copy()
          wf_chain.push(eff_wf)
          let stage_id = @workflows.StageId(cur_stage.to_string()) catch {
            _ => raise Refusal("Invalid stage id '\{cur_stage}'.")
          }
          let step_id : @workflows.StepId? = match state.step() {
            Some(s) =>
              Some(
                @workflows.StepId(s.to_string()) catch {
                  _ => raise Refusal("Invalid step id '\{s}'.")
                },
              )
            None => None
          }
          let (wf_layers, stage_layer, step_layer) = @runs.extract_workflow_policy_layers(
            wf_chain[:],
            stage_id,
            step_id,
          ) catch {
            err => raise Refusal(err.message())
          }
          let upper_stack = @runs.compose_policy_stack(
            workspace?=ws_policy,
            workflow_chain=wf_layers[:],
            stage?=stage_layer,
            step?=step_layer,
            parent_run_chain=parent_run_layers[:],
          )
          NarrowPolicy(
            policy=parsed,
            catalog=self.model_catalog.val,
            upper_stack~,
            now~,
          )
        }
        ResolveBlockedAction(action_item_id~, resolution~) =>
          ResolveBlockedAction(action_item_id~, resolution~, now~)
        CompleteRun => {
          let open_children = self.count_open_children(
            request.project,
            request.run_id,
          ) catch {
            err => raise Refusal(err.message())
          }
          CompleteRun(
            hierarchy={ parent: None, open_child_count: open_children, },
            now~,
          )
        }
        CancelRun(reason~) => {
          let open_children = self.count_open_children(
            request.project,
            request.run_id,
          ) catch {
            err => raise Refusal(err.message())
          }
          CancelRun(
            reason~,
            hierarchy={ parent: None, open_child_count: open_children, },
            now~,
          )
        }
      }
      let decision = @runs.live_run_decide(cmd, state)
      guard decision is Ok(events) else {
        match decision {
          Err(rej) => raise Refusal(rej.message())
          Ok(_) => abort("unreachable")
        }
      }
      guard allowed() else {
        raise Refusal("Draft access is no longer available.")
      }
      let ver = self.store.val.append(
        request.project,
        request.run_id,
        expected_ver,
        events,
      ) catch {
        err => raise Refusal(err.message())
      }
      let next_state = @runs.fold_live_run_events_from(state, events[:])
      (ver, next_state.status())
    },
  )
  self.broadcast_changed(request.project, request.run_id, new_version, status)
  self.build_detail(request.project, request.run_id, files)
}

///|
/// Records a step execution after authoritative server-side model-policy
/// evaluation (`record_run_step`, design LRUN-3).
pub async fn LiveRunService::record_run_step(
  self : LiveRunService,
  request : @app.RecordRunStepRequest,
  project_folder : @core.FolderPath,
) -> @app.LiveRunDetail raise Refusal {
  let files = read_project_workflow_files(project_folder)
  let ws_policy = match self.workspace_policy_override.val {
    Some(p) => Some(p)
    None => read_workspace_model_policy(project_folder)
  }
  let available : ReadOnlyArray[@model_policy.ExactModelSelector] = match
    request.available_models {
    Some(list) => {
      let out : Array[@model_policy.ExactModelSelector] = []
      for item in list {
        let sel = @runs.exact_selector_from_wire(item) catch {
          err => raise Refusal(err.message())
        }
        out.push(sel)
      }
      ReadOnlyArray::from_array(out)
    }
    None => @model_policy.all_catalog_available(self.model_catalog.val)
  }
  let (new_version, status) = self.run_locked(
    request.project,
    "record-step:\{request.run_id.to_string()}",
    () => {
      let cached = match
        (self.load_run_cached(request.project, request.run_id) catch {
          err => raise Refusal(err.message())
        }) {
        Some(c) if c.state.is_started() => c
        _ =>
          raise Refusal(
            "Live run '\{request.run_id.to_string()}' does not exist in project '\{request.project.to_string()}'.",
          )
      }
      let state = cached.state
      guard state.workflow() is Some(wf_name) else {
        raise Refusal("Live run has no bound workflow.")
      }
      let eff_wf = self.pinned(
        request.project,
        request.run_id,
        state,
        files,
        wf_name,
      )
      let parent_id = match state.binding() {
        Some(b) => b.parent_run_id()
        None => None
      }
      // Dynamically reload ancestor policy chain under the project lock so any
      // parent PolicyNarrowed update applies immediately to subsequent child steps.
      let (_, ancestor_wfs, parent_run_layers) = self.collect_lineage(
        request.project,
        parent_id,
        files,
      )
      let wf_chain = ancestor_wfs.copy()
      wf_chain.push(eff_wf)
      let stage_id = @workflows.StageId(request.stage.to_string()) catch {
        _ => raise Refusal("Invalid stage id '\{request.stage}'.")
      }
      let step_id = @workflows.StepId(request.step.to_string()) catch {
        _ => raise Refusal("Invalid step id '\{request.step}'.")
      }
      let (wf_layers, stage_layer, step_layer) = @runs.extract_workflow_policy_layers(
        wf_chain[:],
        stage_id,
        Some(step_id),
      ) catch {
        err => raise Refusal(err.message())
      }
      let own_run_layers : Array[@model_policy.PolicyLayer] = []
      for idx, p in state.policy_layers() {
        let layer = @runs.make_policy_layer(
          "run:\{request.run_id.to_string()}:\{idx}",
          p,
        ) catch {
          err => raise Refusal(err.message())
        }
        own_run_layers.push(layer)
      }
      let full_stack = @runs.compose_policy_stack(
        workspace?=ws_policy,
        workflow_chain=wf_layers[:],
        stage?=stage_layer,
        step?=step_layer,
        parent_run_chain=parent_run_layers[:],
        run_layers=own_run_layers[:],
      )
      let expected_ver : @eventing.ExpectedVersion = match
        request.expected_version {
        Some(v) =>
          @eventing.ExpectedVersion::Exact(
            @eventing.StreamVersion(v) catch {
              _ => raise Refusal("expected_version must be >= 1, got \{v}.")
            },
          )
        None =>
          @eventing.ExpectedVersion::Exact(
            @eventing.StreamVersion(cached.version) catch {
              _ => raise Refusal("corrupt cached version \{cached.version}.")
            },
          )
      }
      let now = (self.now)()
      let decision = @runs.live_run_decide(
        RecordStep(
          effective_workflow=eff_wf,
          stage=request.stage,
          step=request.step,
          actor=request.actor,
          outcome=request.outcome,
          detail=request.detail,
          catalog=self.model_catalog.val,
          available~,
          full_stack~,
          next_action_item_id=state.next_action_item_id(),
          now~,
        ),
        state,
      )
      guard decision is Ok(events) else {
        match decision {
          Err(rej) => raise Refusal(rej.message())
          Ok(_) => abort("unreachable")
        }
      }
      let ver = self.store.val.append(
        request.project,
        request.run_id,
        expected_ver,
        events,
      ) catch {
        err => raise Refusal(err.message())
      }
      let next_state = @runs.fold_live_run_events_from(state, events[:])
      (ver, next_state.status())
    },
  )
  self.broadcast_changed(request.project, request.run_id, new_version, status)
  self.build_detail(request.project, request.run_id, files)
}

///|
/// Inspects one live workflow run (`show_live_run`) without mutating state.
pub async fn LiveRunService::show_live_run(
  self : LiveRunService,
  request : @app.ShowLiveRunRequest,
  project_folder : @core.FolderPath,
) -> @app.LiveRunDetail raise Refusal {
  let files = read_project_workflow_files(project_folder)
  self.build_detail(request.project, request.run_id, files)
}

///|
/// Lists the ordered event-sourced audit trail of one live workflow run
/// (`list_run_audit`) without mutating state.
pub async fn LiveRunService::list_run_audit(
  self : LiveRunService,
  request : @app.ListRunAuditRequest,
) -> @app.RunAuditReport raise Refusal {
  let cached = match
    (self.load_run_cached(request.project, request.run_id) catch {
      err => raise Refusal(err.message())
    }) {
    Some(c) if c.state.is_started() => c
    _ =>
      raise Refusal(
        "Live run '\{request.run_id.to_string()}' does not exist in project '\{request.project.to_string()}'.",
      )
  }
  let entries : Array[@app.LiveRunAuditEntry] = cached.events.map(
    @runs.stored_event_to_wire_audit,
  )
  {
    project: request.project,
    run_id: request.run_id,
    version: cached.version,
    entries: ReadOnlyArray::from_array(entries),
  }
}

// App handlers bridging `pkgs/server/operations.mbt` to `LiveRunService`.

///|
async fn App::start_live_run(
  self : App,
  request : @app.StartLiveRunRequest,
) -> @app.LiveRunDetail raise Refusal {
  let folder = self.entry_of(request.project).folder()
  self.live_runs.start_live_run(request, folder)
}

///|
async fn App::advance_live_run(
  self : App,
  request : @app.AdvanceLiveRunRequest,
) -> @app.LiveRunDetail raise Refusal {
  let folder = self.entry_of(request.project).folder()
  self.live_runs.advance_live_run(request, folder)
}

///|
async fn App::record_run_step(
  self : App,
  request : @app.RecordRunStepRequest,
) -> @app.LiveRunDetail raise Refusal {
  let folder = self.entry_of(request.project).folder()
  self.live_runs.record_run_step(request, folder)
}

///|
async fn App::show_live_run(
  self : App,
  request : @app.ShowLiveRunRequest,
) -> @app.LiveRunDetail raise Refusal {
  let folder = self.entry_of(request.project).folder()
  self.live_runs.show_live_run(request, folder)
}

///|
async fn App::list_run_audit(
  self : App,
  request : @app.ListRunAuditRequest,
) -> @app.RunAuditReport raise Refusal {
  ignore(self.entry_of(request.project))
  self.live_runs.list_run_audit(request)
}
