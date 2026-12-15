// Open `LiveRunStore` trait, default `JsonlLiveRunStore` backed by
// `moonrockz/eventing-jsonl/core` + `PrivateOsFileSystem`, and
// `InMemoryLiveRunStore` for shared contract testing (design LRUN-1).

///|
/// Typed failure raised by `LiveRunStore` operations.
#derive(Eq, Debug)
pub(all) suberror LiveRunStoreError {
  StoreInsideGitRepository(store_path~ : String, git_root~ : String)
  StorePathEscapesRoot(store_path~ : String, expected_root~ : String)
  UnsupportedEventSchemaVersion(
    stream~ : String,
    sequence~ : Int64,
    found~ : Int32,
    supported~ : Int32,
  )
  VersionConflict(
    run_id~ : @app.LiveRunId,
    expected~ : @eventing.ExpectedVersion,
    actual~ : Int64?,
  )
  CorruptEvent(stream~ : String, sequence~ : Int64, reason~ : String)
  IoError(operation~ : String, reason~ : String)
}

///|
/// Human-readable message for a `LiveRunStoreError`.
pub fn LiveRunStoreError::message(self : LiveRunStoreError) -> String {
  match self {
    StoreInsideGitRepository(store_path~, git_root~) =>
      "StoreInsideGitRepository: live run store path '\{store_path}' resolves inside Git repository or workspace root '\{git_root}'"
    StorePathEscapesRoot(store_path~, expected_root~) =>
      "StorePathEscapesRoot: live run store path '\{store_path}' resolves outside canonical runs root '\{expected_root}'"
    UnsupportedEventSchemaVersion(stream~, sequence~, found~, supported~) =>
      "UnsupportedEventSchemaVersion: stream '\{stream}' sequence \{sequence} has schema_version \{found} (supported: \{supported})"
    VersionConflict(run_id~, expected~, actual~) =>
      "VersionConflict on live run '\{run_id}': expected \{Repr(expected)}, actual \{Repr(actual)}"
    CorruptEvent(stream~, sequence~, reason~) =>
      "Corrupt live run event in stream '\{stream}' at sequence \{sequence}: \{reason}"
    IoError(operation~, reason~) =>
      "Live run store I/O failure during \{operation}: \{reason}"
  }
}

///|
/// Open async storage trait for durable event-sourced live workflow runs
/// (design LRUN-1). Alternate or remote backends implement this trait directly
/// without modifying domain logic or `LiveRunService`.
pub(open) trait LiveRunStore {
  /// Read a definition or install it once while holding the project lock.
  async fn definition(
    Self,
    @app.ProjectId,
    @app.LiveRunId,
    @app.WorkflowDigest,
    Json?,
  ) -> Json? raise LiveRunStoreError
  async fn with_project_lock(
    Self,
    @app.ProjectId,
    async () -> Unit raise LiveRunStoreError,
  ) -> Unit raise LiveRunStoreError
  async fn append(
    Self,
    @app.ProjectId,
    @app.LiveRunId,
    @eventing.ExpectedVersion,
    ReadOnlyArray[@runs.LiveRunEvent],
  ) -> Int64 raise LiveRunStoreError
  async fn stream_version(Self, @app.ProjectId, @app.LiveRunId) -> Int64? raise LiveRunStoreError
  async fn read_stream_from(Self, @app.ProjectId, @app.LiveRunId, Int64) -> ReadOnlyArray[
    @runs.StoredLiveRunEvent,
  ] raise LiveRunStoreError
  async fn list_project_runs(Self, @app.ProjectId) -> ReadOnlyArray[
    @app.LiveRunId,
  ] raise LiveRunStoreError
  async fn close(Self) -> Unit
}

///|
/// Filesystem probe interface used by physical containment verification so
/// permission and I/O errors always fail closed and can be tested deterministically.
priv struct ContainmentProbe {
  path_exists : async (String) -> Bool raise LiveRunStoreError
  realpath : async (String) -> String raise LiveRunStoreError
}

///|
fn os_containment_probe() -> ContainmentProbe {
  {
    path_exists: async fn(raw : String) -> Bool raise LiveRunStoreError {
      let _ = @fs.kind(raw, follow_symlink=false) catch {
        @os_error.OSError(_) as err if err.is_ENOENT() || err.is_ENOTDIR() =>
          return false
        err => raise IoError(operation="stat(\{raw})", reason=reason_of(err))
      }
      true
    },
    realpath: async fn(raw : String) -> String raise LiveRunStoreError {
      @fs.realpath(raw) catch {
        err =>
          raise IoError(operation="realpath(\{raw})", reason=reason_of(err))
      }
    },
  }
}

///|
/// Resolves the physical real path of `path` even when trailing directories do
/// not yet exist: walks up to the nearest existing ancestor, calls `realpath`,
/// and rejoins missing segments via `@core.rejoin_real_path`. Any non-ENOENT
/// probe error or broken-symlink `realpath` failure fails closed with `IoError`.
async fn resolve_physical_folder_with(
  path : @core.FolderPath,
  probe : ContainmentProbe,
) -> @core.FolderPath raise LiveRunStoreError {
  let platform = path.platform()
  let missing : Array[String] = []
  let mut cur : @core.FolderPath? = Some(path)
  while cur is Some(folder) {
    let raw = folder.to_string()
    let exists = (probe.path_exists)(raw)
    if exists {
      let real_raw = (probe.realpath)(raw)
      let resolved_base = @core.FolderPath(real_raw, platform) catch {
        err =>
          raise IoError(
            operation="parse_real_path(\{real_raw})",
            reason=@debug.to_string(err),
          )
      }
      let rev : Array[String] = []
      let mut i = missing.length() - 1
      while i >= 0 {
        rev.push(missing[i])
        i -= 1
      }
      return @core.rejoin_real_path(resolved_base, rev[:])
    }
    missing.push(folder.name())
    cur = folder.parent()
  }
  path
}

///|
/// Performs the pre-open physical real-path containment check ensuring `target`
/// resolves strictly outside every `.git` ancestor and every registered project
/// workspace root before creating or opening any directory or file. Fails
/// closed on any unexpected filesystem/permission error.
async fn verify_folder_outside_git_with(
  target : @core.FolderPath,
  workspace_roots : ReadOnlyArray[@core.FolderPath],
  probe : ContainmentProbe,
) -> @core.FolderPath raise LiveRunStoreError {
  let resolved_target = resolve_physical_folder_with(target, probe)
  let git_roots : Array[@core.FolderPath] = []
  for ancestor in @core.ancestor_folders(resolved_target) {
    let git_marker = ancestor.child(".git").to_string()
    if (probe.path_exists)(git_marker) {
      git_roots.push(ancestor)
    }
  }
  let resolved_workspaces : Array[@core.FolderPath] = []
  for ws in workspace_roots {
    let resolved_ws = resolve_physical_folder_with(ws, probe)
    resolved_workspaces.push(resolved_ws)
  }
  match
    @core.check_store_outside_git(
      resolved_target,
      ReadOnlyArray::from_array(git_roots),
      ReadOnlyArray::from_array(resolved_workspaces),
    ) {
    Ok(_) => resolved_target
    Err(containing) =>
      raise StoreInsideGitRepository(
        store_path=resolved_target.to_string(),
        git_root=containing.to_string(),
      )
  }
}

///|
/// Default local JSONL implementation of `LiveRunStore` under
/// `<InstanceFolder>/runs/projects/p_<project_short_id>/`, reusing
/// `PrivateOsFileSystem` (`0700`/`0600`), `PerStream` layout, `RepairTornTail`
/// recovery, `Data` sync, and per-project Tier-1 + Tier-2 locking.
pub struct JsonlLiveRunStore {
  priv runs_dir : @core.FolderPath
  priv workspace_roots_fn : () -> ReadOnlyArray[@core.FolderPath]
  priv now : () -> @app.UnixMillis
  priv probe : Ref[ContainmentProbe]
  priv stores_mutex : @async.Mutex
  priv project_locks : Map[@app.ProjectId, @async.Mutex]
  priv project_stores : Map[
    @app.ProjectId,
    @jsonl_core.JsonlStore[PrivateOsFileSystem],
  ]
  priv mut event_counter : Int64
  priv mut closed : Bool
}

///|
/// Constructs a lazy `JsonlLiveRunStore` rooted at `runs_dir`. No directory or
/// file is created until verified outside Git on first write.
pub fn JsonlLiveRunStore::JsonlLiveRunStore(
  runs_dir~ : @core.FolderPath,
  workspace_roots~ : () -> ReadOnlyArray[@core.FolderPath] = () => [],
  now~ : () -> @app.UnixMillis,
) -> JsonlLiveRunStore {
  {
    runs_dir,
    workspace_roots_fn: workspace_roots,
    now,
    probe: Ref(os_containment_probe()),
    stores_mutex: @async.Mutex(),
    project_locks: Map([]),
    project_stores: Map([]),
    event_counter: 0L,
    closed: false,
  }
}

///|
/// Validates physical containment (outside every Git repo & workspace root, AND
/// strictly inside the canonical `runs_dir` root) for `runs_dir`,
/// `runs/projects`, `runs/projects/p_<id>`, `project.lock`, `manifest.json`,
/// and `streams/` before creating or opening any file or directory.
async fn JsonlLiveRunStore::verify_project_subtree(
  self : JsonlLiveRunStore,
  project_id : @app.ProjectId,
) -> (@core.FolderPath, @core.FolderPath) raise LiveRunStoreError {
  let ws_roots = (self.workspace_roots_fn)()
  let probe = self.probe.val
  let resolved_root = verify_folder_outside_git_with(
    self.runs_dir,
    ws_roots,
    probe,
  )
  let projects_dir = self.runs_dir.child("projects")
  let resolved_projects = verify_folder_outside_git_with(
    projects_dir, ws_roots, probe,
  )
  if !resolved_root.contains(resolved_projects) {
    raise StorePathEscapesRoot(
      store_path=resolved_projects.to_string(),
      expected_root=resolved_root.to_string(),
    )
  }
  let proj_dir = projects_dir.child(@runs.project_store_dir_name(project_id))
  let resolved_proj = verify_folder_outside_git_with(proj_dir, ws_roots, probe)
  if !resolved_projects.contains(resolved_proj) {
    raise StorePathEscapesRoot(
      store_path=resolved_proj.to_string(),
      expected_root=resolved_root.to_string(),
    )
  }
  for child_name in ["project.lock", "manifest.json", "streams"] {
    let child_path = proj_dir.child(child_name)
    let resolved_child = verify_folder_outside_git_with(
      child_path, ws_roots, probe,
    )
    if !resolved_proj.contains(resolved_child) {
      raise StorePathEscapesRoot(
        store_path=resolved_child.to_string(),
        expected_root=resolved_proj.to_string(),
      )
    }
  }
  (resolved_root, resolved_proj)
}

///|
/// Validates containment of a specific run stream file inside `streams/`.
async fn JsonlLiveRunStore::verify_stream_path(
  self : JsonlLiveRunStore,
  project_id : @app.ProjectId,
  run_id : @app.LiveRunId,
) -> Unit raise LiveRunStoreError {
  let (_, resolved_proj) = self.verify_project_subtree(project_id)
  let streams_dir = self.project_dir(project_id).child("streams")
  let stream_file = streams_dir.child("\{@runs.run_stream_name(run_id)}.jsonl")
  let resolved_stream = verify_folder_outside_git_with(
    stream_file,
    (self.workspace_roots_fn)(),
    self.probe.val,
  )
  if !resolved_proj.contains(resolved_stream) {
    raise StorePathEscapesRoot(
      store_path=resolved_stream.to_string(),
      expected_root=resolved_proj.to_string(),
    )
  }
}

///|
fn JsonlLiveRunStore::project_dir(
  self : JsonlLiveRunStore,
  project_id : @app.ProjectId,
) -> @core.FolderPath {
  self.runs_dir
  .child("projects")
  .child(@runs.project_store_dir_name(project_id))
}

///|
fn JsonlLiveRunStore::project_mutex(
  self : JsonlLiveRunStore,
  project_id : @app.ProjectId,
) -> @async.Mutex {
  match self.project_locks.get(project_id) {
    Some(m) => m
    None => {
      let m = @async.Mutex()
      self.project_locks[project_id] = m
      m
    }
  }
}

///|
fn JsonlLiveRunStore::clock(self : JsonlLiveRunStore) -> @eventing.Clock {
  @eventing.Clock(() => {
    @eventing.Timestamp((self.now)().to_int64()) catch {
      _ => abort("live run clock timestamp must be valid")
    }
  })
}

///|
fn JsonlLiveRunStore::next_event_id(
  self : JsonlLiveRunStore,
  run_id : @app.LiveRunId,
  sequence : Int64,
) -> @eventing.EventId {
  self.event_counter += 1L
  let ts = (self.now)().to_int64()
  let raw = "lr-\{run_id.to_string()}-v\{sequence}-\{ts}-\{self.event_counter}"
  @eventing.EventId(raw) catch {
    _ => abort("generated live run event id is valid")
  }
}

///|
fn live_stream_id(
  run_id : @app.LiveRunId,
) -> @eventing.StreamId raise LiveRunStoreError {
  let name = @runs.run_stream_name(run_id)
  @eventing.StreamId(name) catch {
    err =>
      raise IoError(operation="StreamId(\{name})", reason=@debug.to_string(err))
  }
}

///|
/// Verifies containment outside Git before touching the filesystem, then
/// ensures the project's `JsonlStore` is open. If `create_if_missing` is false
/// and the project store directory does not exist yet, returns `None` without
/// creating any directory or file.
async fn JsonlLiveRunStore::open_project_store(
  self : JsonlLiveRunStore,
  project_id : @app.ProjectId,
  create_if_missing~ : Bool,
) -> @jsonl_core.JsonlStore[PrivateOsFileSystem]? raise LiveRunStoreError {
  if self.closed {
    raise IoError(operation="open_project_store", reason="store is closed")
  }
  let (_, resolved_proj) = self.verify_project_subtree(project_id)
  self.stores_mutex.acquire()
  defer self.stores_mutex.release()
  match self.project_stores.get(project_id) {
    Some(existing) if !existing.is_closed() => return Some(existing)
    _ => ()
  }
  let raw_dir = resolved_proj.to_string()
  if !create_if_missing {
    let manifest_raw = resolved_proj.child("manifest.json").to_string()
    let has_manifest = (self.probe.val.path_exists)(manifest_raw)
    if !has_manifest {
      return None
    }
  }
  let root = @jsonl_core.JsonlRootDir(raw_dir) catch {
    err =>
      raise IoError(
        operation="JsonlRootDir(\{raw_dir})",
        reason=@debug.to_string(err),
      )
  }
  let config = @jsonl_core.JsonlConfig::directory(
      root,
      clock=self.clock(),
      layout=@jsonl_core.JsonlLayout::PerStream,
    )
    .with_recovery_policy(@jsonl_core.RecoveryPolicy::RepairTornTail)
    .with_sync_policy(@jsonl_core.SyncPolicy::Data)
  let opened = @jsonl_core.JsonlStore::open(PrivateOsFileSystem(), config) catch {
    err =>
      raise IoError(
        operation="JsonlStore::open(\{raw_dir})",
        reason=@debug.to_string(err),
      )
  }
  self.project_stores[project_id] = opened
  Some(opened)
}

///|
fn decode_stored_event(
  stream_name : String,
  stored : @eventing.StoredEvent[@eventing.Payload],
) -> @runs.StoredLiveRunEvent raise LiveRunStoreError {
  let seq = stored.stream_version().to_int64()
  let outer_schema = stored.schema_version().to_int()
  if outer_schema != @runs.live_run_event_schema_version {
    raise UnsupportedEventSchemaVersion(
      stream=stream_name,
      sequence=seq,
      found=outer_schema,
      supported=@runs.live_run_event_schema_version,
    )
  }
  let payload_json : Json = match stored.data() {
    Json(j) => j
    _ =>
      raise CorruptEvent(
        stream=stream_name,
        sequence=seq,
        reason="unexpected non-JSON payload in live run event stream",
      )
  }
  let decoded = @runs.decode_live_run_envelope_json(
    payload_json,
    stream=stream_name,
    fallback_sequence=seq,
  ) catch {
    UnsupportedEventSchemaVersion(stream~, sequence~, found~, supported~) =>
      raise UnsupportedEventSchemaVersion(
        stream~,
        sequence~,
        found~,
        supported~,
      )
    InvalidJson(stream~, sequence~, reason~)
    | MalformedEvent(stream~, sequence~, reason~) =>
      raise CorruptEvent(stream~, sequence~, reason~)
  }
  { ..decoded, sequence: seq, }
}

///|
pub impl LiveRunStore for JsonlLiveRunStore with fn with_project_lock(
  self,
  project_id,
  body,
) {
  if self.closed {
    raise IoError(operation="with_project_lock", reason="store is closed")
  }
  let (_, resolved_proj) = self.verify_project_subtree(project_id)
  let mutex = self.project_mutex(project_id)
  mutex.acquire()
  defer mutex.release()

  let raw_dir = resolved_proj.to_string()
  @fs.mkdir(
    raw_dir,
    recursive=true,
    allow_exist=true,
    permission=private_folder_mode,
  ) catch {
    err => raise IoError(operation="mkdir(\{raw_dir})", reason=reason_of(err))
  }
  let lock_path = resolved_proj.child("project.lock").to_string()
  let lock_file = @fs.open(
    lock_path,
    mode=ReadWrite,
    create_mode=OpenOrCreate,
    permission=private_file_mode,
  ) catch {
    err => raise IoError(operation="open(\{lock_path})", reason=reason_of(err))
  }
  defer lock_file.close()
  lock_file.lock(Exclusive) catch {
    err => raise IoError(operation="lock(\{lock_path})", reason=reason_of(err))
  }
  defer lock_file.unlock()
  body()
}

///|
pub impl LiveRunStore for JsonlLiveRunStore with fn append(
  self,
  project_id,
  run_id,
  expected_version,
  events,
) {
  self.verify_stream_path(project_id, run_id)
  guard self.open_project_store(project_id, create_if_missing=true)
    is Some(store) else {
    raise IoError(operation="append", reason="could not open project store")
  }
  let sid = live_stream_id(run_id)
  let current_ver = store.event_store().stream_version(sid) catch {
      err =>
        raise IoError(
          operation="stream_version(\{sid})",
          reason=@debug.to_string(err),
        )
    }
  let base_seq : Int64 = match current_ver {
    Some(v) => v.to_int64()
    None => 0L
  }
  let recorded_at = (self.now)()
  let proposed : Array[@eventing.ProposedEvent] = []
  for idx, ev in events {
    let seq = base_seq + idx.to_int64() + 1L
    let envelope = @runs.encode_live_run_envelope_json({
      sequence: seq,
      recorded_at,
      event: ev,
    })
    let event_type = @eventing.EventType(@runs.live_run_event_type_name(ev)) catch {
      _ => abort("event type name is valid")
    }
    let schema_version = @eventing.SchemaVersion(
      @runs.live_run_event_schema_version,
    ) catch {
      _ => abort("schema version 1 is valid")
    }
    proposed.push(
      @eventing.ProposedEvent(
        event_id=self.next_event_id(run_id, seq),
        event_type~,
        schema_version~,
        payload=@eventing.Payload::Json(envelope),
      ),
    )
  }
  let res = store
    .event_store()
    .append(sid, expected_version, ReadOnlyArray::from_array(proposed)) catch {
      @eventing.EventStoreError::ConcurrencyConflict(expected~, actual~, ..) =>
        raise VersionConflict(
          run_id~,
          expected~,
          actual=actual.map(v => v.to_int64()),
        )
      err =>
        raise IoError(operation="append(\{sid})", reason=@debug.to_string(err))
    }
  match res.next_expected_version() {
    Some(v) => v.to_int64()
    None => base_seq
  }
}

///|
pub impl LiveRunStore for JsonlLiveRunStore with fn stream_version(
  self,
  project_id,
  run_id,
) {
  self.verify_stream_path(project_id, run_id)
  guard self.open_project_store(project_id, create_if_missing=false)
    is Some(store) else {
    return None
  }
  let sid = live_stream_id(run_id)
  let ver = store.event_store().stream_version(sid) catch {
      err =>
        raise IoError(
          operation="stream_version(\{sid})",
          reason=@debug.to_string(err),
        )
    }
  ver.map(v => v.to_int64())
}

///|
pub impl LiveRunStore for JsonlLiveRunStore with fn read_stream_from(
  self,
  project_id,
  run_id,
  from_version,
) {
  self.verify_stream_path(project_id, run_id)
  guard self.open_project_store(project_id, create_if_missing=false)
    is Some(store) else {
    return []
  }
  let sid = live_stream_id(run_id)
  let start_ver : @eventing.StreamVersion = if from_version <= 1L {
    @eventing.StreamVersion::first()
  } else {
    @eventing.StreamVersion(from_version) catch {
      _ => @eventing.StreamVersion::first()
    }
  }
  let opts = @eventing.ReadStreamOptions::default().with_from_version(
    Some(start_ver),
  )
  let raw_events = store.event_store().read_stream(sid, options=opts) catch {
      err =>
        raise IoError(
          operation="read_stream(\{sid})",
          reason=@debug.to_string(err),
        )
    }
  let out : Array[@runs.StoredLiveRunEvent] = []
  let stream_name = sid.as_string()
  for ev in raw_events {
    out.push(decode_stored_event(stream_name, ev))
  }
  ReadOnlyArray::from_array(out)
}

///|
pub impl LiveRunStore for JsonlLiveRunStore with fn list_project_runs(
  self,
  project_id,
) {
  guard self.open_project_store(project_id, create_if_missing=false)
    is Some(store) else {
    return []
  }
  let all_events = store.event_store().read_all() catch {
      err =>
        raise IoError(
          operation="read_all(\{project_id})",
          reason=@debug.to_string(err),
        )
    }
  let seen : Map[@app.LiveRunId, Unit] = Map([])
  let out : Array[@app.LiveRunId] = []
  for ev in all_events {
    let raw_stream = ev.stream_id().as_string()
    if @runs.decode_run_stream_name(raw_stream) is Some(run_id) {
      if !seen.contains(run_id) {
        seen[run_id] = ()
        out.push(run_id)
      }
    }
  }
  out.sort()
  ReadOnlyArray::from_array(out)
}

///|
pub impl LiveRunStore for JsonlLiveRunStore with fn close(self) {
  self.stores_mutex.acquire()
  defer self.stores_mutex.release()
  self.closed = true
  for store in self.project_stores.values() {
    store.close() catch {
      _ => ()
    }
  }
  self.project_stores.clear()
}

///|
/// Pure in-memory `LiveRunStore` test double sharing the exact same contract
/// semantics (per-project locking, optimistic concurrency, incremental
/// `stream_version` / `read_stream_from`, and sorted `list_project_runs`).
pub struct InMemoryLiveRunStore {
  priv pins : Map[(@app.ProjectId, @app.LiveRunId, @app.WorkflowDigest), Json]
  priv now : () -> @app.UnixMillis
  priv project_locks : Map[@app.ProjectId, @async.Mutex]
  priv streams : Map[
    (@app.ProjectId, @app.LiveRunId),
    Array[@runs.StoredLiveRunEvent],
  ]
  priv mut closed : Bool
}

///|
pub fn InMemoryLiveRunStore::InMemoryLiveRunStore(
  now~ : () -> @app.UnixMillis,
) -> InMemoryLiveRunStore {
  {
    now,
    pins: Map([]),
    project_locks: Map([]),
    streams: Map([]),
    closed: false,
  }
}

///|
fn InMemoryLiveRunStore::project_mutex(
  self : InMemoryLiveRunStore,
  project_id : @app.ProjectId,
) -> @async.Mutex {
  match self.project_locks.get(project_id) {
    Some(m) => m
    None => {
      let m = @async.Mutex()
      self.project_locks[project_id] = m
      m
    }
  }
}

///|
pub impl LiveRunStore for InMemoryLiveRunStore with fn with_project_lock(
  self,
  project_id,
  body,
) {
  if self.closed {
    raise IoError(operation="with_project_lock", reason="store is closed")
  }
  let mutex = self.project_mutex(project_id)
  mutex.acquire()
  defer mutex.release()
  body()
}

///|
pub impl LiveRunStore for InMemoryLiveRunStore with fn append(
  self,
  project_id,
  run_id,
  expected_version,
  events,
) {
  if self.closed {
    raise IoError(operation="append", reason="store is closed")
  }
  let key = (project_id, run_id)
  let existing = match self.streams.get(key) {
    Some(arr) => arr
    None => {
      let arr : Array[@runs.StoredLiveRunEvent] = []
      self.streams[key] = arr
      arr
    }
  }
  let actual_ver : @eventing.StreamVersion? = if existing.is_empty() {
    None
  } else {
    Some(
      @eventing.StreamVersion(existing.length().to_int64()) catch {
        _ => abort("in-memory stream version positive")
      },
    )
  }
  if !expected_version.matches(actual_ver) {
    raise VersionConflict(
      run_id~,
      expected=expected_version,
      actual=actual_ver.map(v => v.to_int64()),
    )
  }
  let recorded_at = (self.now)()
  for ev in events {
    let seq = existing.length().to_int64() + 1L
    existing.push({ sequence: seq, recorded_at, event: ev, })
  }
  existing.length().to_int64()
}

///|
pub impl LiveRunStore for InMemoryLiveRunStore with fn stream_version(
  self,
  project_id,
  run_id,
) {
  if self.closed {
    raise IoError(operation="stream_version", reason="store is closed")
  }
  match self.streams.get((project_id, run_id)) {
    Some(arr) if !arr.is_empty() => Some(arr.length().to_int64())
    _ => None
  }
}

///|
pub impl LiveRunStore for InMemoryLiveRunStore with fn read_stream_from(
  self,
  project_id,
  run_id,
  from_version,
) {
  if self.closed {
    raise IoError(operation="read_stream_from", reason="store is closed")
  }
  match self.streams.get((project_id, run_id)) {
    Some(arr) => {
      let out : Array[@runs.StoredLiveRunEvent] = []
      for item in arr {
        if item.sequence >= from_version {
          out.push(item)
        }
      }
      ReadOnlyArray::from_array(out)
    }
    None => []
  }
}

///|
pub impl LiveRunStore for InMemoryLiveRunStore with fn list_project_runs(
  self,
  project_id,
) {
  if self.closed {
    raise IoError(operation="list_project_runs", reason="store is closed")
  }
  let out : Array[@app.LiveRunId] = []
  for key, arr in self.streams {
    if key.0 == project_id && !arr.is_empty() {
      out.push(key.1)
    }
  }
  out.sort()
  ReadOnlyArray::from_array(out)
}

///|
pub impl LiveRunStore for InMemoryLiveRunStore with fn close(self) {
  self.closed = true
}

///|
pub extend LiveRunStoreError with Eq::{not_equal, equal}

///|
pub extend LiveRunStoreError with @debug.Debug::{to_repr}
