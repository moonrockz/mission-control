// Hub/worker analysis boundary (`AnalysisExecutor`), in-process cooperative
// executor (`InProcessAnalysisExecutor`), pooled child-worker executor
// (`PooledWorkerExecutor`), and the child worker stdio loop
// (`run_analysis_worker`) (BND-1, IPC-1, CACHE-1, CACHE-2).

///|
/// A snapshot independently rehashes the catalog. It must not acknowledge a
/// refresh owed to the next ordinary workspace analysis.
priv enum AnalysisRead {
  Normal
  FreshSnapshot
}

///|
/// Boundary trait separating hub RPC handlers from the workspace-scaling
/// analysis operations (BND-1, P1-1, P2-1). `resolve_effort_kinds` and
/// `list_planning_documents` are no RPC: the workflow ledger calls them before a
/// decision.
priv trait AnalysisExecutor {
  async fn list_workspace_intent(Self, @app.WorkspaceRef) -> @app.WorkspaceIntent raise Refusal
  async fn list_workspace_dictionary(Self, @app.WorkspaceRef) -> @app.WorkspaceDictionary raise Refusal
  async fn evaluate_workspace_sdlc(Self, @app.WorkspaceRef) -> @app.WorkspaceSdlc raise Refusal
  async fn read_scorecard(Self, @app.ReadScorecardRequest) -> @app.ScorecardReply raise Refusal
  async fn read_resource_view(Self, @app.ReadResourceView) -> @app.ResourceViewReply raise Refusal
  async fn read_rule_plan(Self, @app.ReadRulePlan) -> @app.WireRulePlanReply raise Refusal
  async fn list_workspace_knowledge(Self, @app.WorkspaceRef) -> @app.WorkspaceKnowledge raise Refusal
  async fn list_products(Self, @app.WorkspaceRef, AnalysisRead) -> @app.WorkspaceProducts raise Refusal
  async fn preview_product_draft(Self, @app.PreviewProductDraftRequest) -> (
    @app.ProductDraftPreview,
    String?,
  ) raise Refusal
  async fn list_workspace_problems(Self, @app.WorkspaceRef) -> @app.WorkspaceProblems raise Refusal
  async fn resolve_effort_kinds(Self, @core.ResolveEffortKindsRequest) -> @core.ResolvedEffortKinds raise Refusal
  async fn list_planning_documents(Self, @app.WorkspaceRef) -> @core.PlanningDocuments raise Refusal
}

///|
/// Explicit execution inputs for one workspace analysis operation, shared by
/// both `InProcessAnalysisExecutor` and the child worker process.
priv struct AnalysisRuntime {
  machine : &Machine
  source_adapters : @core.SourceAdapters
  mount_providers : @core.MountProviders
  host_env : @core.HostEnv
  extensions : ServerExtensions
  classifier_limits : @packs.RegoClassifierLimits
  rule_plan_limits : @core.RulePlanLimits
  search_limits : SearchLimits
  view_build_lock : @async.Mutex
  scoring_error_hook : ((String) -> @scoring.ScoringError?)?
  on_policy_file_read : ((String) -> Unit)?
  in_process_yield : Bool
  generation : @core.WorkerGeneration
  force_rehash : Bool
  cache : AnalysisCache
}

///|
fn search_limits_of_worker(limits : @core.WorkerSearchLimits) -> SearchLimits {
  { levels: limits.levels(), folders: limits.folders(), files: limits.files(), }
}

///|
fn worker_search_limits_of(limits : SearchLimits) -> @core.WorkerSearchLimits {
  @core.WorkerSearchLimits(
    levels=limits.levels,
    folders=limits.folders,
    files=limits.files,
  ) catch {
    _ => @core.WorkerSearchLimits::default()
  }
}

///|
/// Runs `list_workspace_intent` against a resolved workspace root using the
/// two-layer `AnalysisCache`.
async fn exec_list_workspace_intent(
  rt : AnalysisRuntime,
  workspace : @app.WorkspaceId,
  ws_root : @core.FolderPath,
) -> @app.WorkspaceIntent raise Refusal {
  let paths = CommentsPaths(ws_root)
  let listings = Listings(paths)
  let (loaded, ws_state) = rt.cache.load_or_refresh_workspace(
    workspace_id=workspace,
    paths,
    listings,
    limits=rt.classifier_limits,
    extensions=rt.extensions,
    generation=rt.generation,
    force_rehash=rt.force_rehash,
    on_policy_file_read?=rt.on_policy_file_read,
  )
  let can_cache_intent = match ws_state {
    Some(ws) => !ws.has_any_wasm_extension
    None => false
  }
  let intent_digest = match ws_state {
    Some(ws) if can_cache_intent => Some(openspec_snapshot_digest(ws))
    _ => None
  }
  match (ws_state, intent_digest) {
    (Some(ws), Some(digest)) if ws.intent_digest == Some(digest) =>
      if ws.intent is Some(cached_intent) {
        return cached_intent
      }
    _ => ()
  }
  let key = match (ws_state, intent_digest) {
    (Some(ws), Some(digest)) => Some(verified_read(ws, digest))
    _ => None
  }
  let intent = rt.cache.intent_reads.read(key, async fn() -> @app.WorkspaceIntent noraise {
    let shared_views = rt.cache.prebuild_views_cached(
      workspace,
      loaded,
      ws_state,
      rt.view_build_lock,
      in_process_yield=rt.in_process_yield,
    )
    let adapter_ctx = make_server_intent_adapter_context(
      workspace,
      loaded,
      shared_views~,
    )
    let adapters : Array[&@intent.IntentAdapter] = [
      @core.OpenSpecIntentAdapter(context=adapter_ctx) as &@intent.IntentAdapter,
    ]
    rt.cache.stats.intent_computations += 1
    let intent = answer(
      @core.inspect_workspace_intent(workspace, ws_root, adapters~),
      rt.machine,
    )
    intent
  })
  match (ws_state, intent_digest) {
    (Some(ws), Some(digest)) => {
      ws.intent_digest = Some(digest)
      ws.intent = Some(intent)
    }
    _ => ()
  }
  intent
}

///|
/// Composes the RDF/SKOS Data Dictionary using an already projected `intent`
/// and full mount resolution (not cached across requests in v1 — P2-5), with
/// the types that its files declare.
async fn exec_list_workspace_dictionary_with_intent(
  rt : AnalysisRuntime,
  workspace : @app.WorkspaceId,
  ws_root : @core.FolderPath,
  intent : @app.WorkspaceIntent,
) -> (@core.LoadedDictionary, Bool) noraise {
  let cfg = answer(
    @core.load_workspace_mounts(Some(workspace), Some(ws_root), rt.host_env),
    rt.machine,
  )
  let has_external_mounts = !cfg.mounts.is_empty()
  let (composed, _) = rt.cache.compose_workspace_sources_cached(
    workspace_id=workspace,
    ws_root~,
    adapters=rt.source_adapters,
    providers=rt.mount_providers,
    mounts=cfg.mounts,
    problems=cfg.source_problems(),
    plan=cfg.plan,
    committed_only=false,
    generation=rt.generation,
    force_rehash=rt.force_rehash,
    machine=rt.machine,
  )
  let dict = answer(
    @core.load_workspace_dictionary(workspace, ws_root, composed, intent),
    rt.machine,
  )
  (dict, has_external_mounts)
}

///|
/// Composes the committed-only Data Dictionary (no local/user/system mounts).
async fn exec_list_workspace_dictionary_committed_only(
  rt : AnalysisRuntime,
  workspace : @app.WorkspaceId,
  ws_root : @core.FolderPath,
  intent : @app.WorkspaceIntent,
) -> @core.LoadedDictionary noraise {
  let (composed, _) = rt.cache.compose_workspace_sources_cached(
    workspace_id=workspace,
    ws_root~,
    adapters=rt.source_adapters,
    providers=rt.mount_providers,
    mounts=ReadOnlyArray::from_array([]),
    problems=ReadOnlyArray::from_array([]),
    plan=@core.DiscoveryPlan::default(),
    committed_only=true,
    generation=rt.generation,
    force_rehash=rt.force_rehash,
    machine=rt.machine,
  )
  answer(
    @core.load_workspace_dictionary(workspace, ws_root, composed, intent),
    rt.machine,
  )
}

///|
/// Runs `list_workspace_dictionary`, reusing cached `loaded_base` and `intent`
/// inside the worker while re-reading external mounts per call (P2-5).
async fn exec_list_workspace_dictionary(
  rt : AnalysisRuntime,
  workspace : @app.WorkspaceId,
  ws_root : @core.FolderPath,
) -> @app.WorkspaceDictionary raise Refusal {
  let intent = exec_list_workspace_intent(rt, workspace, ws_root)
  let (loaded, _) = exec_list_workspace_dictionary_with_intent(
    rt, workspace, ws_root, intent,
  )
  loaded.dictionary
}

///|
/// Runs `resolve_effort_kinds` with the dictionary that the catalog of the
/// workspace also uses.
async fn exec_resolve_effort_kinds(
  rt : AnalysisRuntime,
  ws_root : @core.FolderPath,
  request : @core.ResolveEffortKindsRequest,
) -> @core.ResolvedEffortKinds noraise {
  let workspace = request.workspace.workspace
  let cfg = answer(
    @core.load_workspace_mounts(Some(workspace), Some(ws_root), rt.host_env),
    rt.machine,
  )
  let (composed, _) = rt.cache.compose_workspace_sources_cached(
    workspace_id=workspace,
    ws_root~,
    adapters=rt.source_adapters,
    providers=rt.mount_providers,
    mounts=cfg.mounts,
    problems=cfg.source_problems(),
    plan=cfg.plan,
    committed_only=false,
    generation=rt.generation,
    force_rehash=rt.force_rehash,
    machine=rt.machine,
  )
  let types = rt.cache.declared_types(workspace, ws_root, composed, rt.machine)
  @core.resolve_effort_kinds(types, request.names)
}

///|
/// Runs `list_workspace_knowledge` against a resolved workspace root (not
/// cached across requests in v1 — P2-5).
async fn exec_list_workspace_knowledge(
  rt : AnalysisRuntime,
  workspace : @app.WorkspaceId,
  ws_root : @core.FolderPath,
) -> @app.WorkspaceKnowledge noraise {
  let cfg = answer(
    @core.load_workspace_mounts(Some(workspace), Some(ws_root), rt.host_env),
    rt.machine,
  )
  let (composed, _) = rt.cache.compose_workspace_sources_cached(
    workspace_id=workspace,
    ws_root~,
    adapters=rt.source_adapters,
    providers=rt.mount_providers,
    mounts=cfg.mounts,
    problems=cfg.source_problems(),
    plan=cfg.plan,
    committed_only=false,
    generation=rt.generation,
    force_rehash=rt.force_rehash,
    machine=rt.machine,
  )
  let types = rt.cache.declared_types(workspace, ws_root, composed, rt.machine)
  answer(
    @core.inspect_workspace_knowledge(workspace, ws_root, composed, types~),
    rt.machine,
  )
}

///|
/// Reads raw file bytes directly from disk up to `max_bytes`, returning `None`
/// if missing, non-regular, larger than `max_bytes`, or unreadable.
async fn read_raw_file_bytes_capped(
  path : @core.FolderPath,
  max_bytes : Int64,
) -> Bytes? noraise {
  read_regular_file_bytes_capped(path, max_bytes) catch {
    _ => None
  }
}

///|
/// Preserve I/O errors for callers that retry sharing violations.
async fn read_regular_file_bytes_capped(
  path : @core.FolderPath,
  max_bytes : Int64,
) -> Bytes? {
  let kind = @fs.kind(path.to_string(), follow_symlink=false)
  guard kind is Regular else { return None }
  let file = @fs.open(path.to_string(), mode=ReadOnly)
  defer file.close()
  if file.size() > max_bytes {
    return None
  }
  let buf = Buffer()
  let mut total : Int64 = 0L
  while true {
    match file.read_some(max_len=16384) {
      None => break
      Some(chunk) => {
        total += chunk.length().to_int64()
        if total > max_bytes {
          return None
        }
        buf.write_bytesview(chunk[:])
      }
    }
  }
  Some(buf.to_bytes())
}

///|
/// Typed physical confinement failure for product authoring and Recycle Bin
/// filesystem checks so refusal codes never rely on matching error text.
priv enum ConfinementFailure {
  Symlink(String)
  EscapesWorkspace(String)
  WrongKind(String)
  InvalidPath(String)
  Io(String)
}

///|
fn ConfinementFailure::message(self : ConfinementFailure) -> String {
  match self {
    Symlink(m) | EscapesWorkspace(m) | WrongKind(m) | InvalidPath(m) | Io(m) =>
      m
  }
}

///|
fn ConfinementFailure::to_refusal_code(
  self : ConfinementFailure,
  non_escape~ : @app.ProductMutationRefusalCode,
) -> @app.ProductMutationRefusalCode {
  match self {
    Symlink(_) | EscapesWorkspace(_) => PathEscapesWorkspace
    WrongKind(_) | InvalidPath(_) | Io(_) => non_escape
  }
}

///|
/// Verifies one path under `.mission-control/` without following symlinks and
/// confirms its physical `real_path` stays inside `real_root`.
async fn check_trash_path_contained(
  real_root : @core.FolderPath,
  path : @core.FolderPath,
  want_dir : Bool,
  label : String,
) -> Result[Bool, ConfinementFailure] noraise {
  let kind = @fs.kind(path.to_string(), follow_symlink=false) catch {
    err if is_missing(err) => return Ok(false)
    err => return Err(Io("Cannot inspect \{label}: \{reason_of(err)}."))
  }
  match (want_dir, kind) {
    (true, Directory) | (false, Regular) => ()
    (_, SymLink) =>
      return Err(
        Symlink(
          "Refused to read \{label}: it is a symlink. Recycle bin never follows symlinks.",
        ),
      )
    (true, _) =>
      return Err(WrongKind("Refused to read \{label}: it is not a folder."))
    (false, _) =>
      return Err(
        WrongKind("Refused to read \{label}: it is not a regular file."),
      )
  }
  let real = real_path(path) catch {
    err =>
      return Err(
        Io("Could not verify canonical path of \{label}: \{reason_of(err)}."),
      )
  }
  if !real_root.contains(real) {
    return Err(
      EscapesWorkspace(
        "Refused to access \{label}: path escapes workspace root.",
      ),
    )
  }
  Ok(true)
}

///|
/// Joins a single validated child segment onto `base`.
fn child_folder_path(base : @core.FolderPath, seg : String) -> @core.FolderPath {
  @core.FolderPath::resolve(seg, base) catch {
    _ => abort("invalid child segment '\{seg}'")
  }
}

///|
/// Shell-level reader for `.mission-control/trash/manifest.json` using
/// `follow_symlink=false` + `real_root.contains(real)` on every segment and
/// payload file (design `SRV-BIN-1`, never relying on `Machine::look`).
async fn read_workspace_trash_for_report(
  ws_root : @core.FolderPath,
) -> (ReadOnlyArray[@app.TrashedProductEntry], ReadOnlyArray[String]) noraise {
  let real_root = real_path(ws_root) catch { _ => return ([], []) }
  let mc_dir = child_folder_path(ws_root, ".mission-control")
  match
    check_trash_path_contained(real_root, mc_dir, true, ".mission-control") {
    Ok(false) => return ([], [])
    Ok(true) => ()
    Err(err) => return ([], [err.message()])
  }
  let trash_dir = child_folder_path(mc_dir, "trash")
  match
    check_trash_path_contained(
      real_root, trash_dir, true, ".mission-control/trash",
    ) {
    Ok(false) => return ([], [])
    Ok(true) => ()
    Err(err) => return ([], [err.message()])
  }
  let manifest_path = child_folder_path(trash_dir, "manifest.json")
  match
    check_trash_path_contained(
      real_root, manifest_path, false, ".mission-control/trash/manifest.json",
    ) {
    Ok(false) => return ([], [])
    Ok(true) => ()
    Err(err) => return ([], [err.message()])
  }
  let raw = match
    read_raw_file_bytes_capped(
      manifest_path,
      @core.max_product_trash_manifest_bytes.to_int64(),
    ) {
    Some(bytes) => bytes
    None =>
      return (
        [],
        [
          "Recycle bin manifest could not be read or exceeds \{@core.max_product_trash_manifest_bytes} bytes.",
        ],
      )
  }
  let text = match @core.decode_lossless_utf8(raw) {
    Some(t) => t
    None => return ([], ["Recycle bin manifest has invalid UTF-8 encoding."])
  }
  let manifest = match @core.parse_and_validate_trash_manifest(text) {
    Ok(m) => m
    Err(msg) => return ([], ["Recycle bin manifest invalid: \{msg}"])
  }
  if !manifest.entries.is_empty() {
    let entries_dir = child_folder_path(trash_dir, "entries")
    match
      check_trash_path_contained(
        real_root, entries_dir, true, ".mission-control/trash/entries",
      ) {
      Ok(true) => ()
      Ok(false) =>
        return (
          [],
          ["Recycle bin entries folder is missing while manifest has entries."],
        )
      Err(err) => return ([], [err.message()])
    }
    for entry in manifest.entries {
      let ed = child_folder_path(entries_dir, entry.id)
      match
        check_trash_path_contained(
          real_root,
          ed,
          true,
          ".mission-control/trash/entries/\{entry.id}",
        ) {
        Ok(true) => ()
        Ok(false) =>
          return (
            [],
            ["Recycle bin payload folder missing for entry '\{entry.id}'."],
          )
        Err(err) => return ([], [err.message()])
      }
      for fidx, _ in entry.files {
        let pf = child_folder_path(ed, "\{fidx}.md")
        match
          check_trash_path_contained(
            real_root,
            pf,
            false,
            ".mission-control/trash/entries/\{entry.id}/\{fidx}.md",
          ) {
          Ok(true) => ()
          Ok(false) =>
            return (
              [],
              [
                "Recycle bin payload file missing for entry '\{entry.id}' file \{fidx}.",
              ],
            )
          Err(err) => return ([], [err.message()])
        }
      }
    }
  }
  (@core.trash_entries_to_wire(manifest), [])
}

///|
/// Computes raw-byte FNV-1a fingerprints for loaded workspace product files
/// BEFORE lossy UTF-8 decode (design `SRV-AUTH-1`). Falls back to the text
/// fingerprint map only when a file is not physically on disk (e.g. `FakeMachine`).
async fn compute_raw_product_fingerprints(
  loaded : @core.LoadedWorkspaceProducts,
) -> Map[(@okf.BundleLabel, String), String] noraise {
  let out : Map[(@okf.BundleLabel, String), String] = Map([])
  for key, real_fp in loaded.file_paths {
    if read_raw_file_bytes_capped(
        real_fp,
        @core.max_product_authoring_file_bytes.to_int64(),
      )
      is Some(raw) {
      out[key] = @core.raw_byte_fingerprint(raw)
    }
  }
  out
}

///|
/// Runs `list_products` against a resolved workspace root inside the analysis
/// boundary, computing raw-byte fingerprints before lossy UTF-8 decode and
/// reading `.mission-control/trash/manifest.json` with `follow_symlink=false`.
async fn exec_list_products(
  rt : AnalysisRuntime,
  workspace : @app.WorkspaceId,
  ws_root : @core.FolderPath,
  associations~ : Bool,
) -> @app.WorkspaceProducts noraise {
  let cfg = answer(
    @core.load_workspace_mounts(Some(workspace), Some(ws_root), rt.host_env),
    rt.machine,
  )
  let (loaded, raw_fingerprints) = rt.cache.load_workspace_products_cached(
    workspace_id=workspace,
    ws_root~,
    adapters=rt.source_adapters,
    providers=rt.mount_providers,
    mounts=cfg.mounts,
    problems=cfg.source_problems(),
    plan=cfg.plan,
    generation=rt.generation,
    force_rehash=rt.force_rehash,
    machine=rt.machine,
  )
  let (trashed_items, trash_problems) = read_workspace_trash_for_report(ws_root)
  @core.project_loaded_workspace_products(
    workspace,
    loaded,
    raw_fingerprints~,
    associations~,
    trashed_items~,
    extra_problems=trash_problems,
  )
}

///|
/// Runs `list_planning_documents` with the bundles and the mounts that the
/// product catalog also uses.
async fn exec_list_planning_documents(
  rt : AnalysisRuntime,
  workspace : @app.WorkspaceId,
  ws_root : @core.FolderPath,
) -> @core.PlanningDocuments noraise {
  let cfg = answer(
    @core.load_workspace_mounts(Some(workspace), Some(ws_root), rt.host_env),
    rt.machine,
  )
  let (loaded, _) = rt.cache.load_workspace_products_cached(
    workspace_id=workspace,
    ws_root~,
    adapters=rt.source_adapters,
    providers=rt.mount_providers,
    mounts=cfg.mounts,
    problems=cfg.source_problems(),
    plan=cfg.plan,
    generation=rt.generation,
    force_rehash=rt.force_rehash,
    machine=rt.machine,
  )
  loaded.planning_documents()
}

///|
/// Runs `preview_product_draft` against a resolved workspace root inside the
/// analysis boundary (`Interactive` priority) without writing any file.
async fn exec_preview_product_draft(
  rt : AnalysisRuntime,
  workspace : @app.WorkspaceId,
  ws_root : @core.FolderPath,
  request : @app.PreviewProductDraftRequest,
) -> (@app.ProductDraftPreview, String?) noraise {
  let cfg = answer(
    @core.load_workspace_mounts(Some(workspace), Some(ws_root), rt.host_env),
    rt.machine,
  )
  let (loaded, _) = rt.cache.load_workspace_products_cached(
    workspace_id=workspace,
    ws_root~,
    adapters=rt.source_adapters,
    providers=rt.mount_providers,
    mounts=cfg.mounts,
    problems=cfg.source_problems(),
    plan=cfg.plan,
    generation=rt.generation,
    force_rehash=rt.force_rehash || request.precondition is Some(_),
    machine=rt.machine,
  )
  @core.preview_product_draft_with_index(loaded, request.mode)
}

///|
/// Derives the `WorkspaceProducts` report for a resolved workspace root using
/// `machine` and `host_env` (used by acceptance tests and the `product list`
/// CLI command).
pub async fn derive_products(
  machine : &Machine,
  ws_root : @core.FolderPath,
  host_env : @core.HostEnv,
) -> @app.WorkspaceProducts noraise {
  let workspace = @core.workspace_id_of(ws_root)
  let cfg = answer(
    @core.load_workspace_mounts(Some(workspace), Some(ws_root), host_env),
    machine,
  )
  let composed = answer(
    @core.compose_workspace_sources(
      workspace,
      ws_root,
      @core.default_source_adapters(),
      @core.default_mount_providers(),
      cfg.mounts,
      cfg.source_problems(),
      plan=cfg.plan,
    ),
    machine,
  )
  let loaded = answer(
    @core.load_workspace_product_bundles(ws_root, composed),
    machine,
  )
  let raw_fingerprints = compute_raw_product_fingerprints(loaded)
  let (trashed_items, trash_problems) = read_workspace_trash_for_report(ws_root)
  @core.project_loaded_workspace_products(
    workspace,
    loaded,
    raw_fingerprints~,
    trashed_items~,
    extra_problems=trash_problems,
  )
}

///|
/// Derives the `WorkspaceDictionary` for a resolved workspace root using
/// `machine` and `host_env` (used by acceptance tests).
pub async fn derive_dictionary(
  machine : &Machine,
  ws_root : @core.FolderPath,
  host_env : @core.HostEnv,
) -> @app.WorkspaceDictionary noraise {
  let workspace = @core.workspace_id_of(ws_root)
  let cfg = answer(
    @core.load_workspace_mounts(Some(workspace), Some(ws_root), host_env),
    machine,
  )
  let composed = answer(
    @core.compose_workspace_sources(
      workspace,
      ws_root,
      @core.default_source_adapters(),
      @core.default_mount_providers(),
      cfg.mounts,
      cfg.source_problems(),
      plan=cfg.plan,
    ),
    machine,
  )
  answer(
    @core.inspect_workspace_dictionary(workspace, ws_root, composed, {
      workspace,
      items: [],
      specs: [],
      diagnostics: [],
    }),
    machine,
  )
}

///|
/// The bundles and mounts in which the planning rules look, when a rule plan of
/// the workspace uses the profile `planning`.
async fn AnalysisRuntime::planning_workspace(
  self : AnalysisRuntime,
  workspace : @app.WorkspaceId,
  ws_root : @core.FolderPath,
  loaded : LoadedWorkspaceRulePlans,
  mounts : @core.MountConfigResult,
) -> @planning.PlanningWorkspace? noraise {
  guard loaded.uses_planning() else { return None }
  let (products, _) = self.cache.load_workspace_products_cached(
    workspace_id=workspace,
    ws_root~,
    adapters=self.source_adapters,
    providers=self.mount_providers,
    mounts=mounts.mounts,
    problems=mounts.source_problems(),
    plan=mounts.plan,
    generation=self.generation,
    force_rehash=self.force_rehash,
    machine=self.machine,
  )
  Some(
    products.planning_workspace(run_dir=folder => {
      @core.workspace_run_dir(ws_root, folder)
    }),
  )
}

///|
/// Evaluates all workspace scorecards using Layer 1 rule plans, Layer 2 views,
/// cached `intent`, and cached in-workspace scorecards when sound.
async fn exec_evaluate_all_scorecards(
  rt : AnalysisRuntime,
  workspace : @app.WorkspaceId,
  ws_root : @core.FolderPath,
  extra_stray? : (String, String),
) -> @core.WorkspaceScorecards raise Refusal {
  let paths = CommentsPaths(ws_root)
  let listings = Listings(paths)
  let (loaded_base, ws_state) = rt.cache.load_or_refresh_workspace(
    workspace_id=workspace,
    paths,
    listings,
    limits=rt.classifier_limits,
    extensions=rt.extensions,
    generation=rt.generation,
    force_rehash=rt.force_rehash,
    on_policy_file_read?=rt.on_policy_file_read,
  )
  let can_cache_scorecards = match ws_state {
    Some(ws) =>
      !ws.has_any_wasm_extension &&
      extra_stray is None &&
      rt.scoring_error_hook is None
    None => false
  }

  // Re-check mounts and workflow config so every dictionary source (local
  // dictionary folder, workspace knowledge bundles, and external mounts) plus
  // workflow.toml invalidates scorecards when modified (P2-5 cache completeness).
  let mount_cfg = answer(
    @core.load_workspace_mounts(Some(workspace), Some(ws_root), rt.host_env),
    rt.machine,
  )
  // The workflow files are one snapshot for the key of the cache and for the
  // evaluation: the settings file, the section `workflow` of the committed
  // project configuration and each workflow pack file (SRV-6).
  let workflow_files = read_workspace_workflow_files(paths, listings)
  let workflow_digest = if can_cache_scorecards {
    workflow_files.digest()
  } else {
    ""
  }

  // Reuse cached intent if still valid for this workspace snapshot; build
  // shared views lazily only if intent or scorecards actually miss.
  let mut shared_views_opt : Map[
    String,
    (@text.DocumentText, @view.ResourceView),
  ]? = None
  let intent_digest = match ws_state {
    Some(ws) if !ws.has_any_wasm_extension => Some(openspec_snapshot_digest(ws))
    _ => None
  }
  let intent = match (ws_state, intent_digest) {
    (Some(ws), Some(digest)) if ws.intent_digest == Some(digest) =>
      match ws.intent {
        Some(hit) => hit
        None => {
          let views = rt.cache.prebuild_views_cached(
            workspace,
            loaded_base,
            ws_state,
            rt.view_build_lock,
            in_process_yield=rt.in_process_yield,
          )
          shared_views_opt = Some(views)
          let adapter_ctx = make_server_intent_adapter_context(
            workspace,
            loaded_base,
            shared_views=views,
          )
          let adapters : Array[&@intent.IntentAdapter] = [
            @core.OpenSpecIntentAdapter(context=adapter_ctx)
            as &@intent.IntentAdapter,
          ]
          rt.cache.stats.intent_computations += 1
          let built = answer(
            @core.inspect_workspace_intent(workspace, ws_root, adapters~),
            rt.machine,
          )
          ws.intent_digest = Some(digest)
          ws.intent = Some(built)
          built
        }
      }
    _ => {
      let views = rt.cache.prebuild_views_cached(
        workspace,
        loaded_base,
        ws_state,
        rt.view_build_lock,
        in_process_yield=rt.in_process_yield,
      )
      shared_views_opt = Some(views)
      let adapter_ctx = make_server_intent_adapter_context(
        workspace,
        loaded_base,
        shared_views=views,
      )
      let adapters : Array[&@intent.IntentAdapter] = [
        @core.OpenSpecIntentAdapter(context=adapter_ctx)
        as &@intent.IntentAdapter,
      ]
      rt.cache.stats.intent_computations += 1
      let built = answer(
        @core.inspect_workspace_intent(workspace, ws_root, adapters~),
        rt.machine,
      )
      match (ws_state, intent_digest) {
        (Some(ws), Some(digest)) => {
          ws.intent_digest = Some(digest)
          ws.intent = Some(built)
        }
        _ => ()
      }
      built
    }
  }

  let (composed, _) = rt.cache.compose_workspace_sources_cached(
    workspace_id=workspace,
    ws_root~,
    adapters=rt.source_adapters,
    providers=rt.mount_providers,
    mounts=mount_cfg.mounts,
    problems=mount_cfg.source_problems(),
    plan=mount_cfg.plan,
    committed_only=false,
    generation=rt.generation,
    force_rehash=rt.force_rehash,
    machine=rt.machine,
  )
  let loaded_dict = answer(
    @core.load_workspace_dictionary(workspace, ws_root, composed, intent),
    rt.machine,
  )
  let dict = loaded_dict.dictionary
  let types = loaded_dict.types
  let planning = rt.planning_workspace(
    workspace, ws_root, loaded_base, mount_cfg,
  )
  let dict_digest = if can_cache_scorecards {
    let planning_text = match planning {
      Some(found) => found.canonical_text(types~)
      None => ""
    }
    @core.raw_byte_fingerprint(
      @utf8.encode(
        "\{dict.to_json().stringify()}\n\{types.canonical_text()}\n\{planning_text}",
      ),
    )
  } else {
    ""
  }
  // The sources of the list of problems that no bundle has: the Markdown
  // files outside the bundles, and the problems of the configuration. A change
  // of one of them gives a new evaluation (design SRV-1 of
  // `add-problems-panel`).
  let outside_bundles = markdown_paths_outside_bundles(
    paths, listings, loaded_base,
  )
  let configuration_problems = @core.configuration_problems_of(
    mount_cfg,
    composed.problems,
    ws_root,
  )
  let problems_digest = if can_cache_scorecards {
    problem_sources_digest(outside_bundles, configuration_problems)
  } else {
    ""
  }
  if can_cache_scorecards {
    if ws_state is Some(ws) {
      let digest = scorecards_snapshot_digest(
        ws, workflow_digest, dict_digest, problems_digest,
      )
      if ws.scorecards_digest == Some(digest) {
        if ws.scorecards is Some(hit) {
          return hit
        }
      }
    }
  }

  let key = match ws_state {
    Some(ws) if can_cache_scorecards =>
      Some(
        verified_read(
          ws,
          scorecards_snapshot_digest(
            ws, workflow_digest, dict_digest, problems_digest,
          ),
        ),
      )
    _ => None
  }
  let result = rt.cache.score_reads.read(key, async fn() -> @core.WorkspaceScorecards raise Refusal {
    let shared_views = match shared_views_opt {
      Some(views) => views
      None =>
        rt.cache.prebuild_views_cached(
          workspace,
          loaded_base,
          ws_state,
          rt.view_build_lock,
          in_process_yield=rt.in_process_yield,
        )
    }

    let t_score = (rt.cache.now)().to_int64()
    let workflow = @core.WorkspaceWorkflow::of_files(workflow_files)
    let dictionary = @core.DictionaryProfile::of_workspace(dict, intent)
    let loaded = loaded_base.with_dictionary(dictionary, types~, planning?)
    let stray_docs : Array[(String, String)] = match extra_stray {
      Some(pair) => [pair]
      None => []
    }
    rt.cache.stats.scorecard_computations += 1
    let host_roots : ReadOnlyArray[@core.FolderPath] = if paths.real_root ==
      ws_root {
      [ws_root]
    } else {
      [ws_root, paths.real_root]
    }
    let result = @core.evaluate_workspace_scorecards(
      workspace~,
      intent~,
      dict~,
      workflow~,
      root_plan=loaded.root_plan,
      bundles=loaded.bundles[:],
      stray_docs=stray_docs[:],
      lexicon?=loaded.lexicon,
      precomputed_views=shared_views,
      limits=loaded.limits,
      root_extra_problems=loaded.root_extra_problems[:],
      inject_error?=rt.scoring_error_hook,
      problem_sources=problem_sources_of(
        loaded, outside_bundles, configuration_problems, host_roots,
      ),
    ) catch {
      err => raise Refusal("scoring failed: \{err}")
    }
    rt.cache.stats.score_ms += (rt.cache.now)().to_int64() - t_score
    result
  })
  if can_cache_scorecards {
    if ws_state is Some(ws) {
      let digest = scorecards_snapshot_digest(
        ws, workflow_digest, dict_digest, problems_digest,
      )
      ws.scorecards_digest = Some(digest)
      ws.scorecards = Some(result)
    }
  }
  result
}

///|
/// Runs `read_scorecard`, always reading the target document directly for
/// `Document` targets (CACHE-2).
async fn exec_read_scorecard(
  rt : AnalysisRuntime,
  ws_root : @core.FolderPath,
  request : @app.ReadScorecardRequest,
) -> @app.ScorecardReply raise Refusal {
  match request.target {
    Document(path~) => {
      let paths = CommentsPaths(ws_root)
      let listings = Listings(paths)
      let ws_path = request_path(path)
      // Direct read + force_rehash guarantees exact fnv1a64 fingerprint
      // agreement with read_document_text even for cached bundle documents (CACHE-2).
      let raw = command_document_raw(paths, listings, ws_path)
      let rel = ws_path.to_text()
      let doc_rt : AnalysisRuntime = { ..rt, force_rehash: true, }
      let result = exec_evaluate_all_scorecards(
        doc_rt,
        request.workspace.workspace,
        ws_root,
        extra_stray=(rel, raw),
      )
      match result.doc_replies.get(rel) {
        Some(reply) => reply
        None => raise Refusal("No scorecard found for document '\{rel}'.")
      }
    }
    Item(item_id~) => {
      let result = exec_evaluate_all_scorecards(
        rt,
        request.workspace.workspace,
        ws_root,
      )
      match result.item_replies.get(item_id) {
        Some(reply) => reply
        None => raise Refusal("Unknown intent item '\{item_id}' in workspace.")
      }
    }
    Workspace =>
      exec_evaluate_all_scorecards(rt, request.workspace.workspace, ws_root).workspace_reply
  }
}

///|
/// Runs `read_resource_view`, always reading the target document directly from
/// disk (CACHE-2) while reusing Layer 1 compiled rule plans (bypassing Layer 2
/// when a bundle uses a Wasm extension).
async fn exec_read_resource_view(
  rt : AnalysisRuntime,
  ws_root : @core.FolderPath,
  request : @app.ReadResourceView,
) -> @app.ResourceViewReply raise Refusal {
  let paths = CommentsPaths(ws_root)
  let listings = Listings(paths)
  let path = request_path(request.path)
  // Direct read guarantees exact fnv1a64 fingerprint agreement with read_document_text.
  let (text, _) = command_document(paths, listings, path)
  let problems : Array[@app.WireViewProblem] = []
  let subject = resolve_view_subject(
    paths,
    listings,
    path,
    limits=rt.search_limits,
    problems,
  )
  let (loaded, _) = rt.cache.load_or_refresh_workspace(
    workspace_id=request.workspace.workspace,
    paths,
    listings,
    limits=rt.classifier_limits,
    extensions=rt.extensions,
    generation=rt.generation,
    force_rehash=true,
    on_policy_file_read?=rt.on_policy_file_read,
  )
  if path.to_text().has_prefix("openspec/") {
    for p in loaded.lexicon_problems {
      problems.push(p)
    }
  }
  let (plan, extra_plan_probs, enclosing_bundle, enclosing_doc) = loaded.plan_for_path(
    path.to_text(),
  )
  for pp in plan.plan_problems() {
    problems.push(InputNotUsed(path=pp.file, reason=pp.reason))
  }
  for ep in extra_plan_probs {
    problems.push(InputNotUsed(path=path.to_text(), reason=ep))
  }
  let plan_classifiers = @core.extra_classifiers_from_plan(
    plan,
    bundle?=enclosing_bundle,
    doc?=enclosing_doc,
    limits=loaded.limits,
    include_openspec=@core.should_include_openspec_classifiers(
      path.to_text(),
      bundle?=enclosing_bundle,
    ),
  )
  let caller_facts : Array[(@view.Fact, @view.FactOrigin)] = match
    @core.live_intent_id_for_path(
      request.workspace.workspace,
      path.to_text(),
      designs?=@core.workspace_designs(loaded.bundles[:]),
    ) {
    Some(id) =>
      match
        (Some(@scoring.ContainerRef(id=Show::to_string(id))) catch {
          _ => None
        }) {
        Some(container) => [@scoring.containment_fact(container)]
        None => []
      }
    None => []
  }
  let lexicon = if @core.should_include_openspec_classifiers(
      path.to_text(),
      bundle?=enclosing_bundle,
    ) {
    loaded.lexicon
  } else {
    None
  }
  let structure = @packs.structure_plan(loaded.extensions.declarations[:])
  let refused_structure = match structure.extension_for(path) {
    Some(name) => {
      loaded.extensions.read_used(
        paths,
        [@packs.ExtensionUse(name, PolicyRoot)],
        on_file_read?=rt.on_policy_file_read,
      )
      None
    }
    None => structure.refusal_for(path)
  }
  let extensions = loaded.extensions
  let registry = structure.registry(
    @extension.ExtensionSet(name => extensions.state(name)),
  )
  let ctx = @core.ViewContext(
    subject~,
    registry~,
    refused_structure?,
    classifiers=plan_classifiers[:],
    lexicon?,
    caller_facts=caller_facts[:],
    limits=loaded.limits,
    classifier_mode=PlanOrdered,
  )
  let outcome = @core.resource_view_of(text, ctx) catch {
    e => raise Refusal("could not build resource view: \{@debug.to_string(e)}")
  }
  @core.resource_view_to_wire(outcome, extra_problems=problems[:])
}

///|
/// Runs `read_rule_plan` against a resolved workspace root using the two-layer
/// `AnalysisCache`.
async fn exec_read_rule_plan(
  rt : AnalysisRuntime,
  ws_root : @core.FolderPath,
  request : @app.ReadRulePlan,
) -> @app.WireRulePlanReply raise Refusal {
  let paths = CommentsPaths(ws_root)
  let listings = Listings(paths)
  let (loaded_base, ws_state) = rt.cache.load_or_refresh_workspace(
    workspace_id=request.workspace.workspace,
    paths,
    listings,
    limits=rt.classifier_limits,
    extensions=rt.extensions,
    generation=rt.generation,
    force_rehash=rt.force_rehash,
    on_policy_file_read?=rt.on_policy_file_read,
  )
  if request.scope is Bundle(source~) {
    let found = loaded_base.bundles
      .iter()
      .any(b => {
        (Some(
          @core.workspace_bundle_source_id(
            request.workspace.workspace,
            b.root_rel,
          ),
        ) catch {
          _ => None
        }) ==
        Some(source)
      })
    if !found {
      raise Refusal(
        "Unknown workspace bundle source `\{source.to_string()}`: only bundles of the workspace tree have a rule plan.",
      )
    }
  }
  let shared_views = rt.cache.prebuild_views_cached(
    request.workspace.workspace,
    loaded_base,
    ws_state,
    rt.view_build_lock,
    in_process_yield=rt.in_process_yield,
  )
  let adapter_ctx = make_server_intent_adapter_context(
    request.workspace.workspace,
    loaded_base,
    shared_views~,
  )
  let adapters : Array[&@intent.IntentAdapter] = [
    @core.OpenSpecIntentAdapter(context=adapter_ctx) as &@intent.IntentAdapter,
  ]
  let intent = answer(
    @core.inspect_workspace_intent(
      request.workspace.workspace,
      ws_root,
      adapters~,
    ),
    rt.machine,
  )
  let loaded_dict = exec_list_workspace_dictionary_committed_only(
    rt,
    request.workspace.workspace,
    ws_root,
    intent,
  )
  let dict = loaded_dict.dictionary
  let workflow = read_workspace_workflow(paths, listings)
  let dictionary = @core.DictionaryProfile::of_workspace(dict, intent)
  // The page shows the findings of the scorecards, so the planning rules look in
  // the same mounts.
  let mount_cfg = answer(
    @core.load_workspace_mounts(
      Some(request.workspace.workspace),
      Some(ws_root),
      rt.host_env,
    ),
    rt.machine,
  )
  let planning = rt.planning_workspace(
    request.workspace.workspace,
    ws_root,
    loaded_base,
    mount_cfg,
  )
  let loaded = loaded_base.with_dictionary(
    dictionary,
    types=loaded_dict.types,
    planning?,
  )
  let stray_docs : Array[(String, String)] = if !loaded.has_okf_bundle() ||
    loaded.all_skip_dirs.contains("") {
    []
  } else {
    let (strays, _) = read_bundle_markdown_files(
      paths,
      listings,
      "",
      loaded.all_skip_dirs[:],
      max_files=loaded.max_bundle_files,
      descend=dir => loaded.root_plan.may_contain_strays(dir),
      accept=path => loaded.root_plan.includes_stray(path),
      read_text=false,
    )
    strays
  }
  let gate_eval : Result[@core.WorkspaceScorecards, String] = Ok(
    @core.evaluate_workspace_scorecards(
      workspace=request.workspace.workspace,
      intent~,
      dict~,
      workflow~,
      root_plan=loaded.root_plan,
      bundles=loaded.bundles[:],
      stray_docs=stray_docs[:],
      lexicon?=loaded.lexicon,
      precomputed_views=shared_views,
      limits=loaded.limits,
      root_extra_problems=loaded.root_extra_problems[:],
      inject_error?=rt.scoring_error_hook,
    ),
  ) catch {
    err => Err("\{err}")
  }
  let gates = @core.wire_gate_policy_of(gate_eval)
  let limits = rt.rule_plan_limits
  let fixture_budget : FixtureReadBudget = {
    files_read: 0,
    dirs_scanned: 0,
    bytes_read: 0L,
  }
  let root_file_inputs : Array[@core.PolicyFileInput] = []
  for pair in loaded.root_file_metas {
    root_file_inputs.push(
      hydrate_policy_file_input(pair.0, pair.1, limits, fixture_budget),
    )
  }
  let test_uses = @core.pack_test_extension_uses(
    root_file_inputs[:],
    PolicyRoot,
  )
  let ordered_bundles = loaded.bundles.copy()
  ordered_bundles.sort_by((a, b) => {
    @core.code_point_compare(
      @core.bundle_location_key(a.root_rel),
      @core.bundle_location_key(b.root_rel),
    )
  })
  let bundle_inputs : Array[@core.RulePlanBundleInput] = []
  let extra_problems : Array[@app.WireRulePlanProblem] = []
  for b in ordered_bundles {
    let source = @core.workspace_bundle_source_id(
      request.workspace.workspace,
      b.root_rel,
    ) catch {
      err => {
        if request.scope is PolicyRoot {
          let index_path = if b.root_rel.is_empty() {
            "index.md"
          } else {
            "\{b.root_rel}/index.md"
          }
          extra_problems.push(
            File(
              path=index_path,
              reason="bundle path `\{b.root_rel}` cannot form a workspace bundle source ID: \{@debug.to_string(err)}",
            ),
          )
        }
        continue
      }
    }
    let meta_opt = loaded.bundle_rule_metas.get(b.root_rel)
    let (has_layer, index_rel, own_settings, own_problems, index_failed, fmetas) = match
      meta_opt {
      Some(m) =>
        (
          m.has_layer,
          m.index_rel,
          m.own_settings,
          m.own_problems,
          m.index_failed,
          m.file_metas,
        )
      None =>
        (
          false,
          if b.root_rel.is_empty() {
            "index.md"
          } else {
            "\{b.root_rel}/index.md"
          },
          @packs.KbSettings::empty(),
          ReadOnlyArray::from_array([]),
          None,
          ReadOnlyArray::from_array([]),
        )
    }
    let b_file_inputs : Array[@core.PolicyFileInput] = []
    for pair in fmetas {
      b_file_inputs.push(
        hydrate_policy_file_input(pair.0, pair.1, limits, fixture_budget),
      )
    }
    bundle_inputs.push(
      @core.RulePlanBundleInput(
        root_rel=b.root_rel,
        designs?=b.designs,
        source~,
        bundle=b.bundle,
        plan=b.plan,
        has_layer~,
        index_rel~,
        own_settings~,
        own_problems=own_problems[:],
        index_failed?,
        file_inputs=b_file_inputs[:],
      ),
    )
    test_uses.append(
      @core.pack_test_extension_uses(
        b_file_inputs[:],
        BundleLayer(b.bundle.label()),
      ),
    )
  }
  // A test case of a rule pack runs the pack alone, so it uses each extension that its
  // pack names, also one of a rule that the configuration turns off. Only a pack with a
  // test case uses an extension here, and only an admitted pack, whose names the loaded
  // rule plans keep. The server reads the file of each such extension at most one time
  // for the request, with the permit and the checks of the file of the other reads
  // (RUN-7).
  let admitted : Array[@extension.ExtensionName] = loaded.root_uses
    .iter()
    .map(use_ => use_.name)
    .collect()
  for b in loaded.bundles {
    for use_ in loaded.bundle_uses.get(b.root_rel).unwrap_or([]) {
      admitted.push(use_.name)
    }
  }
  let used = test_uses.filter(use_ => admitted.contains(use_.name))
  if !used.is_empty() {
    loaded.extensions.read_used(
      paths,
      used[:],
      on_file_read?=rt.on_policy_file_read,
    )
  }
  @core.build_workspace_rule_plan(
    workspace=request.workspace.workspace,
    scope=request.scope,
    root=@core.RulePlanRootInput(
      plan=loaded.root_plan,
      settings=loaded.effective_settings,
      setting_problems=ReadOnlyArray::from_array(loaded.root_setting_problems),
      config_failure?=loaded.config_failure,
      extra_problems=ReadOnlyArray::from_array(extra_problems),
      file_inputs=ReadOnlyArray::from_array(root_file_inputs),
    ),
    gates~,
    bundles=ReadOnlyArray::from_array(bundle_inputs),
    stray_docs=ReadOnlyArray::from_array(stray_docs),
    options=@core.RulePlanEvalOptions(
      lexicon?=loaded.lexicon,
      precomputed_views=shared_views,
      classifier_limits=loaded.limits,
      limits~,
      test_extensions=loaded.extensions.source(),
    ),
  ) catch {
    err => raise Refusal(err.message())
  }
}

///|
/// Builds an `AnalysisRuntime` from hub `App` state (used by
/// `InProcessAnalysisExecutor` with `in_process_yield = true`).
fn App::in_process_analysis_runtime(
  self : App,
  workspace : @app.WorkspaceId,
  read~ : AnalysisRead = Normal,
) -> AnalysisRuntime {
  let demo = self.projects
    .entries()
    .iter()
    .any(entry => {
      self.demo_area.contains(entry.check_folder()) &&
      entry
      .known_roots()
      .iter()
      .any(root => @core.workspace_id_of(root) == workspace)
    })
  let (generation, force_rehash) = match read {
    Normal => self.take_workspace_generation(workspace)
    FreshSnapshot => (self.workspace_refresh(workspace).generation, true)
  }
  {
    machine: self.machine,
    source_adapters: if demo {
      @core.default_source_adapters()
    } else {
      self.source_adapters
    },
    mount_providers: if demo {
      @core.default_mount_providers()
    } else {
      self.mount_providers
    },
    host_env: if demo {
      @core.HostEnv::empty(self.host_env.platform)
    } else {
      self.host_env
    },
    extensions: if demo {
      ServerExtensions()
    } else {
      self.extensions
    },
    classifier_limits: self.classifier_limits.val,
    rule_plan_limits: self.rule_plan_limits.val,
    search_limits: self.search_limits,
    view_build_lock: self.view_build_lock,
    scoring_error_hook: self.scoring_error_hook.val,
    on_policy_file_read: self.on_policy_file_read.val,
    in_process_yield: true,
    generation,
    force_rehash,
    cache: self.in_process_cache,
  }
}

///|
/// In-process implementation of `AnalysisExecutor` keeping PR #112's
/// cooperative per-document yielding and white-box test hooks intact (P2-2).
priv struct InProcessAnalysisExecutor {
  app : App
}

///|
impl AnalysisExecutor for InProcessAnalysisExecutor with fn list_workspace_intent(
  self,
  target,
) {
  let ws_root = self.app.resolve_workspace_root(target)
  let rt = self.app.in_process_analysis_runtime(target.workspace)
  exec_review_packet(rt, target, ws_root)
}

///|
impl AnalysisExecutor for InProcessAnalysisExecutor with fn list_workspace_dictionary(
  self,
  target,
) {
  let ws_root = self.app.resolve_workspace_root(target)
  let rt = self.app.in_process_analysis_runtime(target.workspace)
  exec_list_workspace_dictionary(rt, target.workspace, ws_root)
}

///|
impl AnalysisExecutor for InProcessAnalysisExecutor with fn evaluate_workspace_sdlc(
  self,
  target,
) {
  let ws_root = self.app.resolve_workspace_root(target)
  let rt = self.app.in_process_analysis_runtime(target.workspace)
  exec_evaluate_all_scorecards(rt, target.workspace, ws_root).sdlc
}

///|
impl AnalysisExecutor for InProcessAnalysisExecutor with fn read_scorecard(
  self,
  request,
) {
  let ws_root = self.app.resolve_workspace_root(request.workspace)
  let rt = self.app.in_process_analysis_runtime(request.workspace.workspace)
  exec_read_scorecard(rt, ws_root, request)
}

///|
impl AnalysisExecutor for InProcessAnalysisExecutor with fn read_resource_view(
  self,
  request,
) {
  let ws_root = self.app.resolve_workspace_root(request.workspace)
  let rt = self.app.in_process_analysis_runtime(request.workspace.workspace)
  exec_read_resource_view(rt, ws_root, request)
}

///|
impl AnalysisExecutor for InProcessAnalysisExecutor with fn read_rule_plan(
  self,
  request,
) {
  let ws_root = self.app.resolve_workspace_root(request.workspace)
  let rt = self.app.in_process_analysis_runtime(request.workspace.workspace)
  exec_read_rule_plan(rt, ws_root, request)
}

///|
impl AnalysisExecutor for InProcessAnalysisExecutor with fn list_workspace_knowledge(
  self,
  target,
) {
  let ws_root = self.app.resolve_workspace_root(target)
  let rt = self.app.in_process_analysis_runtime(target.workspace)
  exec_list_workspace_knowledge(rt, target.workspace, ws_root)
}

///|
impl AnalysisExecutor for InProcessAnalysisExecutor with fn list_products(
  self,
  target,
  read,
) {
  let ws_root = self.app.resolve_workspace_root(target)
  let rt = self.app.in_process_analysis_runtime(target.workspace, read~)
  exec_list_products(
    rt,
    target.workspace,
    ws_root,
    associations=read is FreshSnapshot,
  )
}

///|
impl AnalysisExecutor for InProcessAnalysisExecutor with fn preview_product_draft(
  self,
  request,
) {
  let ws_root = self.app.resolve_workspace_root(request.workspace)
  let rt = self.app.in_process_analysis_runtime(request.workspace.workspace)
  exec_preview_product_draft(rt, request.workspace.workspace, ws_root, request)
}

///|
impl AnalysisExecutor for InProcessAnalysisExecutor with fn list_workspace_problems(
  self,
  target,
) {
  let ws_root = self.app.resolve_workspace_root(target)
  let rt = self.app.in_process_analysis_runtime(target.workspace)
  exec_evaluate_all_scorecards(rt, target.workspace, ws_root).problems
}

///|
impl AnalysisExecutor for InProcessAnalysisExecutor with fn resolve_effort_kinds(
  self,
  request,
) {
  let ws_root = self.app.resolve_workspace_root(request.workspace)
  let rt = self.app.in_process_analysis_runtime(request.workspace.workspace)
  exec_resolve_effort_kinds(rt, ws_root, request)
}

///|
impl AnalysisExecutor for InProcessAnalysisExecutor with fn list_planning_documents(
  self,
  target,
) {
  let ws_root = self.app.resolve_workspace_root(target)
  let rt = self.app.in_process_analysis_runtime(target.workspace)
  exec_list_planning_documents(rt, target.workspace, ws_root)
}

///|
/// Worker-pool implementation of `AnalysisExecutor`: resolves hub-owned
/// workspace root, startup `HostEnv`, `ProjectExtensions`, limits, and mutation
/// generation, sends the call over `WorkerPool`, and decodes the wire reply
/// (IPC-1, BND-1, P1-3).
priv struct PooledWorkerExecutor {
  app : App
  pool : WorkerPool
}

///|
async fn PooledWorkerExecutor::dispatch_raw(
  self : PooledWorkerExecutor,
  workspace_ref : @app.WorkspaceRef,
  op : @core.WorkerOp,
  priority : @core.CallPriority,
  payload : Json,
  read~ : AnalysisRead = Normal,
) -> Json raise Refusal {
  let deadline = @workers.Deadline::after(self.pool.spec.call_timeout())
  let root = @async.with_timeout_opt(deadline.remaining_ms(), () => {
    self.resolve_root(workspace_ref)
  }) catch {
    Refusal(_) as error => raise error
    _ => raise Refusal(WorkerPoolError::Cancelled.message())
  }
  guard root is Some(real_root) && !deadline.expired() else {
    raise Refusal(WorkerPoolError::PreparationTimedOut.message())
  }
  let (generation, force_rehash) = self.app.peek_workspace_generation(
    workspace_ref.workspace,
  )
  let call_req : @core.WorkerCallRequest = {
    op,
    workspace_id: workspace_ref.workspace,
    real_root,
    host_env: self.app.workspace_environment(Some(real_root)),
    project_extensions: if self.app.is_demo(workspace_ref.project) {
      Deny
    } else {
      self.app.extensions.permit
    },
    classifier_limits: self.app.classifier_limits.val,
    rule_plan_limits: self.app.rule_plan_limits.val,
    search_limits: worker_search_limits_of(self.app.search_limits),
    generation,
    force_rehash,
    payload,
  }
  let reply = self.pool.submit(
    priority,
    call_req,
    deadline,
    Some(self.app),
    read~,
    retry=idempotent_analysis_retry(),
  ) catch {
    err => raise Refusal(err.message())
  }
  match reply {
    Ok(json) => json
    Refusal(msg) => raise Refusal(msg)
    Error(msg) => raise Refusal(msg)
  }
}

///|
async fn PooledWorkerExecutor::resolve_root(
  self : PooledWorkerExecutor,
  workspace_ref : @app.WorkspaceRef,
) -> @core.FolderPath raise Refusal {
  let ws_root = self.app.resolve_workspace_root(workspace_ref)
  match self.app.machine.real_path(ws_root) {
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
}

///|
fn[T : @json.FromJson] decode_worker_ok(json : Json) -> T raise Refusal {
  @json.from_json(json) catch {
    err => raise Refusal("Invalid analysis worker reply: \{err}")
  }
}

///|
impl AnalysisExecutor for PooledWorkerExecutor with fn list_workspace_intent(
  self,
  target,
) {
  let json = self.dispatch_raw(
    target,
    ListWorkspaceIntent,
    Batch,
    target.to_json(),
  )
  decode_worker_ok(json)
}

///|
impl AnalysisExecutor for PooledWorkerExecutor with fn list_workspace_dictionary(
  self,
  target,
) {
  let json = self.dispatch_raw(
    target,
    ListWorkspaceDictionary,
    Batch,
    target.to_json(),
  )
  decode_worker_ok(json)
}

///|
impl AnalysisExecutor for PooledWorkerExecutor with fn evaluate_workspace_sdlc(
  self,
  target,
) {
  let json = self.dispatch_raw(
    target,
    EvaluateWorkspaceSdlc,
    Batch,
    target.to_json(),
  )
  decode_worker_ok(json)
}

///|
impl AnalysisExecutor for PooledWorkerExecutor with fn read_scorecard(
  self,
  request,
) {
  let priority = @core.priority_for_op(
    ReadScorecard,
    is_document_scorecard=request.target is Document(..),
  )
  let json = self.dispatch_raw(
    request.workspace,
    ReadScorecard,
    priority,
    request.to_json(),
  )
  decode_worker_ok(json)
}

///|
impl AnalysisExecutor for PooledWorkerExecutor with fn read_resource_view(
  self,
  request,
) {
  let json = self.dispatch_raw(
    request.workspace,
    ReadResourceView,
    Interactive,
    request.to_json(),
  )
  decode_worker_ok(json)
}

///|
impl AnalysisExecutor for PooledWorkerExecutor with fn read_rule_plan(
  self,
  request,
) {
  let json = self.dispatch_raw(
    request.workspace,
    ReadRulePlan,
    Batch,
    request.to_json(),
  )
  decode_worker_ok(json)
}

///|
impl AnalysisExecutor for PooledWorkerExecutor with fn list_workspace_knowledge(
  self,
  target,
) {
  let json = self.dispatch_raw(
    target,
    ListWorkspaceKnowledge,
    Batch,
    target.to_json(),
  )
  decode_worker_ok(json)
}

///|
impl AnalysisExecutor for PooledWorkerExecutor with fn list_products(
  self,
  target,
  read,
) {
  let json = self.dispatch_raw(
    target,
    ListProducts,
    @core.priority_for_op(ListProducts),
    match read {
      Normal => target.to_json()
      FreshSnapshot => Json::object({ "associations": target.to_json() })
    },
    read~,
  )
  decode_worker_ok(json)
}

///|
impl AnalysisExecutor for PooledWorkerExecutor with fn preview_product_draft(
  self,
  request,
) {
  let json = self.dispatch_raw(
    request.workspace,
    PreviewProductDraft,
    Interactive,
    request.to_json(),
  )
  decode_worker_ok(json)
}

///|
impl AnalysisExecutor for PooledWorkerExecutor with fn list_workspace_problems(
  self,
  target,
) {
  let json = self.dispatch_raw(
    target,
    ListWorkspaceProblems,
    Batch,
    target.to_json(),
  )
  decode_worker_ok(json)
}

///|
impl AnalysisExecutor for PooledWorkerExecutor with fn resolve_effort_kinds(
  self,
  request,
) {
  let json = self.dispatch_raw(
    request.workspace,
    ResolveEffortKinds,
    @core.priority_for_op(ResolveEffortKinds),
    ToJson::to_json(request),
  )
  decode_worker_ok(json)
}

///|
impl AnalysisExecutor for PooledWorkerExecutor with fn list_planning_documents(
  self,
  target,
) {
  let json = self.dispatch_raw(
    target,
    ListPlanningDocuments,
    @core.priority_for_op(ListPlanningDocuments),
    target.to_json(),
  )
  decode_worker_ok(json)
}

///|
/// Dispatches one decoded `WorkerCallRequest` inside a worker process using
/// the worker's long-lived `AnalysisCache` (`in_process_yield = false`).
async fn dispatch_worker_call(
  req : @core.WorkerCallRequest,
  machine : &Machine,
  cache : AnalysisCache,
  extension_host : &@extension.ExtensionHost?,
) -> @core.WorkerReply noraise {
  let ws_root = req.real_root
  let rt : AnalysisRuntime = {
    machine,
    source_adapters: @core.default_source_adapters(),
    mount_providers: @core.default_mount_providers(),
    host_env: req.host_env,
    extensions: ServerExtensions(
      permit=req.project_extensions,
      host?=extension_host,
    ),
    classifier_limits: req.classifier_limits,
    rule_plan_limits: req.rule_plan_limits,
    search_limits: search_limits_of_worker(req.search_limits),
    view_build_lock: @async.Mutex(),
    scoring_error_hook: None,
    on_policy_file_read: None,
    in_process_yield: false,
    generation: req.generation,
    force_rehash: req.force_rehash,
    cache,
  }
  try {
    match req.op {
      ListWorkspaceIntent => {
        let target : @app.WorkspaceRef = @json.from_json(req.payload)
        let res = exec_review_packet(rt, target, ws_root)
        Ok(res.to_json())
      }
      ListWorkspaceDictionary => {
        let target : @app.WorkspaceRef = @json.from_json(req.payload)
        let res = exec_list_workspace_dictionary(rt, target.workspace, ws_root)
        Ok(res.to_json())
      }
      EvaluateWorkspaceSdlc => {
        let target : @app.WorkspaceRef = @json.from_json(req.payload)
        let res = exec_evaluate_all_scorecards(rt, target.workspace, ws_root).sdlc
        Ok(res.to_json())
      }
      ReadScorecard => {
        let request : @app.ReadScorecardRequest = @json.from_json(req.payload)
        let res = exec_read_scorecard(rt, ws_root, request)
        Ok(res.to_json())
      }
      ReadResourceView => {
        let request : @app.ReadResourceView = @json.from_json(req.payload)
        let res = exec_read_resource_view(rt, ws_root, request)
        Ok(res.to_json())
      }
      ReadRulePlan => {
        let request : @app.ReadRulePlan = @json.from_json(req.payload)
        let res = exec_read_rule_plan(rt, ws_root, request)
        Ok(res.to_json())
      }
      ListWorkspaceKnowledge => {
        let target : @app.WorkspaceRef = @json.from_json(req.payload)
        let res = exec_list_workspace_knowledge(rt, target.workspace, ws_root)
        Ok(res.to_json())
      }
      ListProducts => {
        let (input, associations) = match req.payload {
          { "associations": target, .. } => (target, true)
          _ => (req.payload, false)
        }
        let target : @app.WorkspaceRef = @json.from_json(input)
        let res = exec_list_products(
          rt,
          target.workspace,
          ws_root,
          associations~,
        )
        Ok(res.to_json())
      }
      PreviewProductDraft => {
        let request : @app.PreviewProductDraftRequest = @json.from_json(
          req.payload,
        )
        let res = exec_preview_product_draft(
          rt,
          request.workspace.workspace,
          ws_root,
          request,
        )
        Ok(ToJson::to_json(res))
      }
      ListWorkspaceProblems => {
        let target : @app.WorkspaceRef = @json.from_json(req.payload)
        let res = exec_evaluate_all_scorecards(rt, target.workspace, ws_root).problems
        Ok(res.to_json())
      }
      ResolveEffortKinds => {
        let request : @core.ResolveEffortKindsRequest = @json.from_json(
          req.payload,
        )
        let res = exec_resolve_effort_kinds(rt, ws_root, request)
        Ok(ToJson::to_json(res))
      }
      ListPlanningDocuments => {
        let target : @app.WorkspaceRef = @json.from_json(req.payload)
        let res = exec_list_planning_documents(rt, target.workspace, ws_root)
        Ok(ToJson::to_json(res))
      }
    }
  } catch {
    Refusal(msg) => Refusal(msg)
    err => Error("Worker call failed: \{reason_of(err)}")
  }
}

///|
/// Runs the child analysis worker loop over any `@io.Reader` / `@io.Writer`
/// pair, verifying `FrameByteLimit` before writing `Ok` frames and returning
/// `Error` without recycling when a reply exceeds the limit (IPC-1, P2-3).
async fn[R : @io.Reader, W : @io.Writer, X] run_analysis_worker_io(
  reader : R,
  writer : W,
  reads~ : @async.TaskGroup[X],
  app_version~ : String = @contracts.version().to_string(),
  extension_host? : &@extension.ExtensionHost,
  frame_limit~ : @core.FrameByteLimit = @core.FrameByteLimit::default(),
  codec~ : &@core.WorkerCodec = @core.JsonWorkerCodec() as &@core.WorkerCodec,
) -> Unit noraise {
  let machine = RealMachine::RealMachine(reads) as &Machine
  let cache = AnalysisCache()
  for ;; {
    let raw_frame = read_length_prefixed_frame(reader, frame_limit) catch {
      Closed => break
      err => {
        write_log("worker frame read error: \{err.message()}")
        break
      }
    }
    let req_env = codec.decode_request(raw_frame[:]) catch {
      err => {
        write_log("worker invalid request envelope: \{@debug.to_string(err)}")
        break
      }
    }
    let reply_env : @core.WorkerReplyEnvelope = match req_env {
      Hello(..) =>
        HelloAck(
          protocol_version=@core.ProtocolVersion::current(),
          app_version~,
        )
      Call(id~, request=call_req) => {
        let start = if measure_journeys { @async.now() } else { 0L }
        let reply = dispatch_worker_call(
          call_req, machine, cache, extension_host,
        )
        if measure_journeys {
          write_log(
            "journey analysis_ms=\{@async.now() - start} built=\{cache.stats.views_built} reused=\{cache.stats.views_reused} parsed=\{cache.stats.docs_reparsed}",
          )
        }
        Reply(id~, reply~)
      }
    }
    let encoded = codec.encode_reply(reply_env) catch {
      err =>
        match req_env {
          Call(id~, ..) => {
            let fallback : @core.WorkerReplyEnvelope = Reply(
              id~,
              reply=Error("failed to encode reply: \{@debug.to_string(err)}"),
            )
            codec.encode_reply(fallback) catch {
              _ => break
            }
          }
          Hello(..) => break
        }
    }
    // Check reply byte length against FrameByteLimit before writing (P2-3):
    // send Error envelope and remain Ready without recycling the worker.
    let to_send = if encoded.length() > frame_limit.to_int() {
      match req_env {
        Call(id~, ..) => {
          let err_env : @core.WorkerReplyEnvelope = Reply(
            id~,
            reply=Error(
              "Analysis reply exceeded frame limit of \{frame_limit.to_int()} bytes (\{encoded.length()} bytes).",
            ),
          )
          codec.encode_reply(err_env) catch {
            _ => break
          }
        }
        Hello(..) => break
      }
    } else {
      encoded
    }
    write_length_prefixed_frame(writer, to_send, frame_limit) catch {
      _ => break
    }
  }
  if cache.stats.rule_plan_loads > 0 ||
    cache.stats.source_compositions > 0 ||
    cache.stats.product_bundle_loads > 0 {
    write_log(cache.stats.summary())
  }
}

///|
/// Runs the child analysis worker process over standard input and standard
/// output pipes, exiting cleanly when stdin reaches EOF (IPC-1).
pub async fn[X] run_analysis_worker(
  reads~ : @async.TaskGroup[X],
  app_version~ : String = @contracts.version().to_string(),
  extension_host? : &@extension.ExtensionHost,
  frame_limit~ : @core.FrameByteLimit = @core.FrameByteLimit::default(),
) -> Unit noraise {
  run_analysis_worker_io(
    @stdio.stdin,
    @stdio.stdout,
    reads~,
    app_version~,
    extension_host?,
    frame_limit~,
  )
}
