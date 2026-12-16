// Open `WorkflowLedgerStore` trait, private outside-Git
// `JsonlWorkflowLedgerStore` backed by `moonrockz/eventing-jsonl/core` +
// `PrivateOsFileSystem`, and `InMemoryWorkflowLedgerStore` for shared contract
// testing (`add-workflow-ledger` PUB-1).

///|
/// Typed failure raised by `WorkflowLedgerStore` operations.
#derive(Eq, Debug)
pub(all) suberror WorkflowLedgerStoreError {
  LedgerStoreInsideGitRepository(store_path~ : String, git_root~ : String)
  LedgerStorePathEscapesRoot(store_path~ : String, expected_root~ : String)
  LedgerUnsupportedEventSchemaVersion(
    stream~ : String,
    sequence~ : Int64,
    found~ : Int32,
    supported~ : Int32,
  )
  LedgerVersionConflict(
    discovery_id~ : @workflow_ledger.DiscoveryId,
    expected~ : @eventing.ExpectedVersion,
    actual~ : Int64?,
  )
  LedgerLinksVersionConflict(
    expected~ : @eventing.ExpectedVersion,
    actual~ : Int64?,
  )
  LedgerCorruptEvent(stream~ : String, sequence~ : Int64, reason~ : String)
  /// A file of the store is damaged. `file` is its name without its folder.
  LedgerCorruptFile(file~ : String, reason~ : String)
  LedgerIoError(operation~ : String, reason~ : String)
}

///|
/// Human-readable message for a `WorkflowLedgerStoreError`.
pub fn WorkflowLedgerStoreError::message(
  self : WorkflowLedgerStoreError,
) -> String {
  match self {
    LedgerStoreInsideGitRepository(store_path~, git_root~) =>
      "StoreInsideGitRepository: workflow ledger store path '\{store_path}' resolves inside Git repository or workspace root '\{git_root}'"
    LedgerStorePathEscapesRoot(store_path~, expected_root~) =>
      "StorePathEscapesRoot: workflow ledger store path '\{store_path}' resolves outside canonical workflow ledger root '\{expected_root}'"
    LedgerUnsupportedEventSchemaVersion(stream~, sequence~, found~, supported~) =>
      "UnsupportedEventSchemaVersion: stream '\{stream}' sequence \{sequence} has schema_version \{found} (supported: \{supported})"
    LedgerVersionConflict(discovery_id~, expected~, actual~) =>
      "VersionConflict on discovery '\{discovery_id}': expected \{Repr(expected)}, actual \{Repr(actual)}"
    LedgerLinksVersionConflict(expected~, actual~) =>
      "VersionConflict on project links stream: expected \{Repr(expected)}, actual \{Repr(actual)}"
    LedgerCorruptEvent(stream~, sequence~, reason~) =>
      "Corrupt workflow ledger event in stream '\{stream}' at sequence \{sequence}: \{reason}"
    LedgerCorruptFile(file~, reason~) =>
      "The file '\{file}' of the workflow ledger is damaged: \{reason}"
    LedgerIoError(operation~, reason~) =>
      "Workflow ledger store I/O failure during \{operation}: \{reason}"
  }
}

///|
/// The name of the file at the end of a path.
fn last_segment(path : String) -> String {
  let parts = path.replace_all(old="\\", new="/").split("/").collect()
  parts[parts.length() - 1].to_owned()
}

///|
/// What the fault is, with a text for a person. The text has no path of the
/// machine. A newer version is not damage, so it has its own text.
fn WorkflowLedgerStoreError::for_person(
  self : WorkflowLedgerStoreError,
) -> (@app.LedgerFault, String) {
  match self {
    LedgerUnsupportedEventSchemaVersion(..) =>
      (
        NewerVersion,
        "A newer version of Mission Control wrote the private records of this project. The records are good. Update Mission Control to read them.",
      )
    LedgerCorruptEvent(sequence~, reason~, ..) if sequence > 0L =>
      (
        Damaged,
        "Record \{sequence} of the private records of this project is damaged: \{reason}",
      )
    LedgerCorruptEvent(reason~, ..) =>
      (Damaged, "The private records of this project are damaged: \{reason}")
    LedgerCorruptFile(file~, reason~) =>
      (
        Damaged,
        "The private records of this project are damaged in the file \{file}: \{reason}",
      )
    _ =>
      (
        NotAvailable,
        "Mission Control cannot open the private records of this project. The command `mission-control ledger links` shows the cause.",
      )
  }
}

///|
/// Open async storage trait for private event-sourced workflow ledger streams
/// (`add-workflow-ledger` PUB-1).
pub(open) trait WorkflowLedgerStore {
  async fn with_project_lock(
    Self,
    @app.ProjectId,
    async () -> Unit raise WorkflowLedgerStoreError,
  ) -> Unit raise WorkflowLedgerStoreError
  async fn append(
    Self,
    @app.ProjectId,
    @workflow_ledger.DiscoveryId,
    @eventing.ExpectedVersion,
    ReadOnlyArray[@workflow_ledger.WorkflowLedgerEvent],
  ) -> Int64 raise WorkflowLedgerStoreError
  async fn stream_version(Self, @app.ProjectId, @workflow_ledger.DiscoveryId) -> Int64? raise WorkflowLedgerStoreError
  async fn read_stream(Self, @app.ProjectId, @workflow_ledger.DiscoveryId) -> ReadOnlyArray[
    @workflow_ledger.StoredLedgerEvent,
  ] raise WorkflowLedgerStoreError
  async fn list_project_discoveries(Self, @app.ProjectId) -> ReadOnlyArray[
    @workflow_ledger.DiscoveryId,
  ] raise WorkflowLedgerStoreError
  async fn append_links(
    Self,
    @app.ProjectId,
    @eventing.ExpectedVersion,
    ReadOnlyArray[@workflow_ledger.LedgerLinkEvent],
  ) -> Int64 raise WorkflowLedgerStoreError
  async fn read_links_stream(Self, @app.ProjectId) -> ReadOnlyArray[
    @workflow_ledger.StoredLinkEvent,
  ] raise WorkflowLedgerStoreError
  async fn read_export_receipts(Self, @app.ProjectId) -> ReadOnlyArray[
    @workflow_ledger.ExportReceiptRecord,
  ] raise WorkflowLedgerStoreError
  async fn save_export_receipts(
    Self,
    @app.ProjectId,
    ReadOnlyArray[@workflow_ledger.ExportReceiptRecord],
  ) -> Unit raise WorkflowLedgerStoreError
  async fn append_retention(
    Self,
    @app.ProjectId,
    @eventing.ExpectedVersion,
    ReadOnlyArray[@workflow_ledger.LedgerRetentionEvent],
  ) -> Int64 raise WorkflowLedgerStoreError
  async fn read_retention_stream(Self, @app.ProjectId) -> ReadOnlyArray[
    @workflow_ledger.StoredRetentionEvent,
  ] raise WorkflowLedgerStoreError
  async fn save_retained_archive_snapshot(
    Self,
    @app.ProjectId,
    @app.WireArchiveId,
    Bytes,
  ) -> String raise WorkflowLedgerStoreError
  async fn read_retained_archive_snapshot(
    Self,
    @app.ProjectId,
    @app.WireArchiveId,
  ) -> Bytes? raise WorkflowLedgerStoreError
  async fn write_local_attempt_detail(
    Self,
    @app.ProjectId,
    @app.WireArchiveId,
    Bytes,
  ) -> String raise WorkflowLedgerStoreError
  async fn read_local_attempt_detail(Self, @app.ProjectId, @app.WireArchiveId) -> Bytes? raise WorkflowLedgerStoreError
  async fn remove_local_attempt_detail(Self, @app.ProjectId, @app.WireArchiveId) -> String? raise WorkflowLedgerStoreError
  async fn discard_uncommitted_retained_snapshot(
    Self,
    @app.ProjectId,
    @app.WireArchiveId,
  ) -> Unit raise WorkflowLedgerStoreError
  async fn close(Self) -> Unit
}

///|
fn map_containment_err(err : LiveRunStoreError) -> WorkflowLedgerStoreError {
  match err {
    StoreInsideGitRepository(store_path~, git_root~) =>
      LedgerStoreInsideGitRepository(store_path~, git_root~)
    StorePathEscapesRoot(store_path~, expected_root~) =>
      LedgerStorePathEscapesRoot(store_path~, expected_root~)
    IoError(operation~, reason~) => LedgerIoError(operation~, reason~)
    other => LedgerIoError(operation="containment", reason=other.message())
  }
}

///|
fn event_recorded_at(
  event : @workflow_ledger.WorkflowLedgerEvent,
) -> @app.UnixMillis {
  match event {
    DiscoveryRecorded(recorded_at~, ..) => recorded_at
    RevisionRecorded(recorded_at~, ..) => recorded_at
    DiscoveryDeferred(recorded_at~, ..) => recorded_at
    DiscoveryWithdrawn(recorded_at~, ..) => recorded_at
    IntentHandoffRecorded(recorded_at~, ..) => recorded_at
  }
}

///|
/// Private outside-Git JSONL implementation of `WorkflowLedgerStore` under
/// `<InstanceFolder>/workflow-ledger/projects/p_<project_short_id>/`.
pub struct JsonlWorkflowLedgerStore {
  priv ledger_dir : @core.FolderPath
  priv workspace_roots_fn : () -> ReadOnlyArray[@core.FolderPath]
  priv now : () -> @app.UnixMillis
  priv probe : Ref[ContainmentProbe]
  priv stores_mutex : @async.Mutex
  priv project_locks : Map[@app.ProjectId, @async.Mutex]
  priv project_stores : Map[
    @app.ProjectId,
    @jsonl_core.JsonlStore[LedgerFileSystem],
  ]
  priv mut event_counter : Int64
  priv mut closed : Bool
}

///|
/// Constructs a lazy `JsonlWorkflowLedgerStore` rooted at `ledger_dir`. No
/// directory or file is created until verified outside Git on first write.
pub fn JsonlWorkflowLedgerStore::JsonlWorkflowLedgerStore(
  ledger_dir~ : @core.FolderPath,
  workspace_roots~ : () -> ReadOnlyArray[@core.FolderPath] = () => [],
  now~ : () -> @app.UnixMillis,
) -> JsonlWorkflowLedgerStore {
  {
    ledger_dir,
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
fn JsonlWorkflowLedgerStore::project_dir(
  self : JsonlWorkflowLedgerStore,
  project_id : @app.ProjectId,
) -> @core.FolderPath {
  self.ledger_dir
  .child("projects")
  .child(@workflow_ledger.project_store_dir_name(project_id))
}

///|
fn JsonlWorkflowLedgerStore::project_mutex(
  self : JsonlWorkflowLedgerStore,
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
fn JsonlWorkflowLedgerStore::clock(
  self : JsonlWorkflowLedgerStore,
) -> @eventing.Clock {
  @eventing.Clock(() => {
    @eventing.Timestamp((self.now)().to_int64()) catch {
      _ => abort("workflow ledger clock timestamp must be valid")
    }
  })
}

///|
fn JsonlWorkflowLedgerStore::next_event_id(
  self : JsonlWorkflowLedgerStore,
  discovery_id : @workflow_ledger.DiscoveryId,
  sequence : Int64,
) -> @eventing.EventId {
  self.event_counter += 1L
  let ts = (self.now)().to_int64()
  let raw = "wl-\{discovery_id.as_str()}-v\{sequence}-\{ts}-\{self.event_counter}"
  @eventing.EventId(raw) catch {
    _ => abort("generated workflow ledger event id is valid")
  }
}

///|
fn ledger_stream_id(
  discovery_id : @workflow_ledger.DiscoveryId,
) -> @eventing.StreamId raise WorkflowLedgerStoreError {
  let name = @workflow_ledger.discovery_stream_name(discovery_id)
  @eventing.StreamId(name) catch {
    err =>
      raise LedgerIoError(
        operation="StreamId(\{name})",
        reason=@debug.to_string(err),
      )
  }
}

///|
async fn JsonlWorkflowLedgerStore::verify_project_subtree(
  self : JsonlWorkflowLedgerStore,
  project_id : @app.ProjectId,
) -> (@core.FolderPath, @core.FolderPath) raise WorkflowLedgerStoreError {
  let ws_roots = (self.workspace_roots_fn)()
  let probe = self.probe.val
  let resolved_root = verify_folder_outside_git_with(
    self.ledger_dir,
    ws_roots,
    probe,
  ) catch {
    err => raise map_containment_err(err)
  }
  let projects_dir = self.ledger_dir.child("projects")
  let resolved_projects = verify_folder_outside_git_with(
    projects_dir, ws_roots, probe,
  ) catch {
    err => raise map_containment_err(err)
  }
  if !resolved_root.contains(resolved_projects) {
    raise LedgerStorePathEscapesRoot(
      store_path=resolved_projects.to_string(),
      expected_root=resolved_root.to_string(),
    )
  }
  let proj_dir = self.project_dir(project_id)
  let resolved_proj = verify_folder_outside_git_with(proj_dir, ws_roots, probe) catch {
    err => raise map_containment_err(err)
  }
  if !resolved_projects.contains(resolved_proj) {
    raise LedgerStorePathEscapesRoot(
      store_path=resolved_proj.to_string(),
      expected_root=resolved_root.to_string(),
    )
  }
  for
    child_name in [
      "project.lock", "store.lock", "manifest.json", "streams", "publication_receipts.json",
      "publication_receipts.json.tmp", "retained_archives", "local_detail", "repairs",
    ] {
    let child_path = proj_dir.child(child_name)
    let resolved_child = verify_folder_outside_git_with(
      child_path, ws_roots, probe,
    ) catch {
      err => raise map_containment_err(err)
    }
    if !resolved_proj.contains(resolved_child) {
      raise LedgerStorePathEscapesRoot(
        store_path=resolved_child.to_string(),
        expected_root=resolved_proj.to_string(),
      )
    }
  }
  (resolved_root, resolved_proj)
}

///|
async fn JsonlWorkflowLedgerStore::verify_streams_entries(
  self : JsonlWorkflowLedgerStore,
  project_id : @app.ProjectId,
) -> Unit raise WorkflowLedgerStoreError {
  let (_, resolved_proj) = self.verify_project_subtree(project_id)
  let streams_dir = self.project_dir(project_id).child("streams")
  let streams_raw = streams_dir.to_string()
  let has_streams = (self.probe.val.path_exists)(streams_raw) catch {
    err => raise map_containment_err(err)
  }
  if !has_streams {
    return
  }
  let entries = @fs.readdir(streams_raw) catch {
    err =>
      raise LedgerIoError(
        operation="readdir(\{streams_raw})",
        reason=reason_of(err),
      )
  }
  let ws_roots = (self.workspace_roots_fn)()
  let probe = self.probe.val
  for name in entries {
    let entry_path = streams_dir.child(name)
    let resolved_entry = verify_folder_outside_git_with(
      entry_path, ws_roots, probe,
    ) catch {
      err => raise map_containment_err(err)
    }
    if !resolved_proj.contains(resolved_entry) {
      raise LedgerStorePathEscapesRoot(
        store_path=resolved_entry.to_string(),
        expected_root=resolved_proj.to_string(),
      )
    }
  }
}

///|
async fn JsonlWorkflowLedgerStore::verify_stream_path(
  self : JsonlWorkflowLedgerStore,
  project_id : @app.ProjectId,
  discovery_id : @workflow_ledger.DiscoveryId,
) -> Unit raise WorkflowLedgerStoreError {
  self.verify_streams_entries(project_id)
  let (_, resolved_proj) = self.verify_project_subtree(project_id)
  let streams_dir = self.project_dir(project_id).child("streams")
  let sid = ledger_stream_id(discovery_id)
  let stem = @jsonl_core.SafeFileStem::for_stream(sid).as_string()
  let stream_file = streams_dir.child("\{stem}.jsonl")
  let resolved_stream = verify_folder_outside_git_with(
    stream_file,
    (self.workspace_roots_fn)(),
    self.probe.val,
  ) catch {
    err => raise map_containment_err(err)
  }
  if !resolved_proj.contains(resolved_stream) {
    raise LedgerStorePathEscapesRoot(
      store_path=resolved_stream.to_string(),
      expected_root=resolved_proj.to_string(),
    )
  }
}

///|
/// The error of the ledger for a store that does not open.
fn ledger_open_error(
  files : LedgerFileSystem,
  folder : String,
  err : @jsonl_core.JsonlOpenError,
) -> WorkflowLedgerStoreError {
  if files.take_refusal() is Some(refused) {
    return refused
  }
  match err {
    CorruptLog(path~, reason~) =>
      LedgerCorruptFile(file=last_segment(path.as_string()), reason~)
    CorruptManifest(reason~) => LedgerCorruptFile(file="manifest.json", reason~)
    UnsupportedFormatVersion(found~, max_supported~) =>
      LedgerUnsupportedEventSchemaVersion(
        stream="manifest",
        sequence=0L,
        found~,
        supported=max_supported,
      )
    err =>
      LedgerIoError(
        operation="JsonlStore::open(\{folder})",
        reason=@debug.to_string(err),
      )
  }
}

///|
async fn JsonlWorkflowLedgerStore::open_project_store(
  self : JsonlWorkflowLedgerStore,
  project_id : @app.ProjectId,
  create_if_missing~ : Bool,
) -> @jsonl_core.JsonlStore[LedgerFileSystem]? raise WorkflowLedgerStoreError {
  if self.closed {
    raise LedgerIoError(
      operation="open_project_store",
      reason="store is closed",
    )
  }
  let (_, resolved_proj) = self.verify_project_subtree(project_id)
  self.verify_streams_entries(project_id)
  self.stores_mutex.acquire()
  defer self.stores_mutex.release()
  match self.project_stores.get(project_id) {
    Some(existing) if !existing.is_closed() => return Some(existing)
    _ => ()
  }
  let raw_dir = resolved_proj.to_string()
  if !create_if_missing {
    let manifest_raw = resolved_proj.child("manifest.json").to_string()
    let has_manifest = (self.probe.val.path_exists)(manifest_raw) catch {
      err => raise map_containment_err(err)
    }
    if !has_manifest {
      return None
    }
  }
  let root = @jsonl_core.JsonlRootDir(raw_dir) catch {
    err =>
      raise LedgerIoError(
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
  let files = LedgerFileSystem(
    copies=resolved_proj.child("repairs"),
    now=self.now,
  )
  let opened = @jsonl_core.JsonlStore::open(files, config) catch {
    // The ledger completed the last line, so the file is good now.
    _ if files.take_completed() =>
      @jsonl_core.JsonlStore::open(files, config) catch {
        err => raise ledger_open_error(files, raw_dir, err)
      }
    err => raise ledger_open_error(files, raw_dir, err)
  }
  self.project_stores[project_id] = opened
  Some(opened)
}

///|
/// Reads from the store of the project. `None` when the project has no store.
///
/// A store that is open reports each change of its files from outside with the
/// same general error. Thus a failed read opens the store again and reads once
/// more. The new store says exactly which record is damaged, and it reads the
/// records when the files are good again.
async fn[T] JsonlWorkflowLedgerStore::read_project(
  self : JsonlWorkflowLedgerStore,
  project_id : @app.ProjectId,
  operation : String,
  read : async (@jsonl_core.JsonlStore[LedgerFileSystem]) -> T raise @eventing.EventStoreError,
) -> T? raise WorkflowLedgerStoreError {
  guard self.read_fresh(project_id, operation, create_if_missing=false, read)
    is Some((_, value)) else {
    return None
  }
  Some(value)
}

///|
/// `read_project`, with the store that gave the value.
async fn[T] JsonlWorkflowLedgerStore::read_fresh(
  self : JsonlWorkflowLedgerStore,
  project_id : @app.ProjectId,
  operation : String,
  create_if_missing~ : Bool,
  read : async (@jsonl_core.JsonlStore[LedgerFileSystem]) -> T raise @eventing.EventStoreError,
) -> (@jsonl_core.JsonlStore[LedgerFileSystem], T)? raise WorkflowLedgerStoreError {
  guard self.open_project_store(project_id, create_if_missing~) is Some(store) else {
    return None
  }
  let first = read(store) catch {
    // Another process has the lock. The store is good, so it stays open.
    StorageError(reason~) if reason.contains("LockTimeoutExceeded") =>
      raise LedgerIoError(operation~, reason~)
    _ => {
      store.close() catch {
        _ => ()
      }
      guard self.open_project_store(project_id, create_if_missing~)
        is Some(fresh) else {
        return None
      }
      let value = read(fresh) catch {
        err => raise LedgerIoError(operation~, reason=@debug.to_string(err))
      }
      return Some((fresh, value))
    }
  }
  Some((store, first))
}

///|
/// The store for a new record, with the position of the last record of the
/// stream, or 0. A damaged file gives its exact error and gets no record.
async fn JsonlWorkflowLedgerStore::open_for_append(
  self : JsonlWorkflowLedgerStore,
  project_id : @app.ProjectId,
  stream : @eventing.StreamId,
  operation : String,
) -> (@jsonl_core.JsonlStore[LedgerFileSystem], Int64) raise WorkflowLedgerStoreError {
  guard self.read_fresh(
      project_id,
      "stream_version(\{stream})",
      create_if_missing=true,
      store => store.event_store().stream_version(stream),
    )
    is Some((store, version)) else {
    raise LedgerIoError(operation~, reason="could not open project store")
  }
  (store, version.map(v => v.to_int64()).unwrap_or(0L))
}

///|
fn decode_stored_ledger_event(
  stream_name : String,
  stored : @eventing.StoredEvent[@eventing.Payload],
) -> @workflow_ledger.StoredLedgerEvent raise WorkflowLedgerStoreError {
  let seq = stored.stream_version().to_int64()
  let outer_schema = stored.schema_version().to_int()
  if outer_schema != @workflow_ledger.workflow_ledger_event_schema_version {
    raise LedgerUnsupportedEventSchemaVersion(
      stream=stream_name,
      sequence=seq,
      found=outer_schema,
      supported=@workflow_ledger.workflow_ledger_event_schema_version,
    )
  }
  let payload_json : Json = match stored.data() {
    Json(j) => j
    _ =>
      raise LedgerCorruptEvent(
        stream=stream_name,
        sequence=seq,
        reason="unexpected non-JSON payload in workflow ledger event stream",
      )
  }
  let event = @workflow_ledger.decode_event_json(payload_json) catch {
    UnsupportedSchemaVersion(found~, supported~) =>
      raise LedgerUnsupportedEventSchemaVersion(
        stream=stream_name,
        sequence=seq,
        found~,
        supported~,
      )
    MalformedEnvelope(reason~) =>
      raise LedgerCorruptEvent(stream=stream_name, sequence=seq, reason~)
  }
  @workflow_ledger.StoredLedgerEvent(
    sequence=seq,
    recorded_at=event_recorded_at(event),
    event~,
  ) catch {
    err =>
      raise LedgerCorruptEvent(
        stream=stream_name,
        sequence=seq,
        reason=err.message(),
      )
  }
}

///|
pub impl WorkflowLedgerStore for JsonlWorkflowLedgerStore with fn with_project_lock(
  self,
  project_id,
  body,
) {
  if self.closed {
    raise LedgerIoError(operation="with_project_lock", reason="store is closed")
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
    err =>
      raise LedgerIoError(operation="mkdir(\{raw_dir})", reason=reason_of(err))
  }
  let lock_path = resolved_proj.child("project.lock").to_string()
  let lock_file = @fs.open(
    lock_path,
    mode=ReadWrite,
    create_mode=OpenOrCreate,
    permission=private_file_mode,
  ) catch {
    err =>
      raise LedgerIoError(operation="open(\{lock_path})", reason=reason_of(err))
  }
  defer lock_file.close()
  lock_file.lock(Exclusive) catch {
    err =>
      raise LedgerIoError(operation="lock(\{lock_path})", reason=reason_of(err))
  }
  defer lock_file.unlock()
  body()
}

///|
pub impl WorkflowLedgerStore for JsonlWorkflowLedgerStore with fn append(
  self,
  project_id,
  discovery_id,
  expected_version,
  events,
) {
  self.verify_stream_path(project_id, discovery_id)
  let sid = ledger_stream_id(discovery_id)
  let (store, base_seq) = self.open_for_append(project_id, sid, "append")
  let proposed : Array[@eventing.ProposedEvent] = []
  for idx, ev in events {
    let seq = base_seq + idx.to_int64() + 1L
    let envelope = @workflow_ledger.encode_event_json(ev)
    let event_type = @eventing.EventType(@workflow_ledger.event_type_name(ev)) catch {
      _ => abort("event type name is valid")
    }
    let schema_version = @eventing.SchemaVersion(
      @workflow_ledger.workflow_ledger_event_schema_version,
    ) catch {
      _ => abort("schema version 1 is valid")
    }
    proposed.push(
      @eventing.ProposedEvent(
        event_id=self.next_event_id(discovery_id, seq),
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
        raise LedgerVersionConflict(
          discovery_id~,
          expected~,
          actual=actual.map(v => v.to_int64()),
        )
      err =>
        raise LedgerIoError(
          operation="append(\{sid})",
          reason=@debug.to_string(err),
        )
    }
  match res.next_expected_version() {
    Some(v) => v.to_int64()
    None => base_seq
  }
}

///|
pub impl WorkflowLedgerStore for JsonlWorkflowLedgerStore with fn stream_version(
  self,
  project_id,
  discovery_id,
) {
  self.verify_stream_path(project_id, discovery_id)
  let sid = ledger_stream_id(discovery_id)
  guard self.read_project(project_id, "stream_version(\{sid})", store => {
      store.event_store().stream_version(sid)
    })
    is Some(version) else {
    return None
  }
  version.map(v => v.to_int64())
}

///|
pub impl WorkflowLedgerStore for JsonlWorkflowLedgerStore with fn read_stream(
  self,
  project_id,
  discovery_id,
) {
  self.verify_stream_path(project_id, discovery_id)
  let sid = ledger_stream_id(discovery_id)
  let opts = @eventing.ReadStreamOptions::default().with_from_version(
    Some(@eventing.StreamVersion::first()),
  )
  guard self.read_project(project_id, "read_stream(\{sid})", store => {
      store.event_store().read_stream(sid, options=opts)
    })
    is Some(raw_events) else {
    return []
  }
  let out : Array[@workflow_ledger.StoredLedgerEvent] = []
  let stream_name = sid.as_string()
  for ev in raw_events {
    out.push(decode_stored_ledger_event(stream_name, ev))
  }
  ReadOnlyArray::from_array(out)
}

///|
pub impl WorkflowLedgerStore for JsonlWorkflowLedgerStore with fn list_project_discoveries(
  self,
  project_id,
) {
  self.verify_streams_entries(project_id)
  guard self.read_project(project_id, "read_all(\{project_id})", store => {
      store.event_store().read_all()
    })
    is Some(all_events) else {
    return []
  }
  let seen : Map[@workflow_ledger.DiscoveryId, Unit] = Map([])
  let out : Array[@workflow_ledger.DiscoveryId] = []
  for ev in all_events {
    let raw_stream = ev.stream_id().as_string()
    if @workflow_ledger.decode_discovery_stream_name(raw_stream) is Some(id) {
      if !seen.contains(id) {
        seen[id] = ()
        out.push(id)
      }
    }
  }
  out.sort()
  ReadOnlyArray::from_array(out)
}

///|
fn link_event_recorded_at(
  event : @workflow_ledger.LedgerLinkEvent,
) -> @app.UnixMillis {
  match event {
    EffortRegistered(provenance~, ..)
    | LinkAdded(provenance~, ..)
    | LinkRemoved(provenance~, ..)
    | ObservationRecorded(provenance~, ..)
    | FactCorrected(provenance~, ..) => provenance.observed_at()
  }
}

///|
fn project_links_stream_id() -> @eventing.StreamId raise WorkflowLedgerStoreError {
  let name = @workflow_ledger.project_links_stream_name
  @eventing.StreamId(name) catch {
    err =>
      raise LedgerIoError(
        operation="StreamId(\{name})",
        reason=@debug.to_string(err),
      )
  }
}

///|
fn JsonlWorkflowLedgerStore::next_links_event_id(
  self : JsonlWorkflowLedgerStore,
  sequence : Int64,
) -> @eventing.EventId {
  self.event_counter += 1L
  let ts = (self.now)().to_int64()
  let raw = "wll-v\{sequence}-\{ts}-\{self.event_counter}"
  @eventing.EventId(raw) catch {
    _ => abort("generated workflow ledger link event id is valid")
  }
}

///|
async fn JsonlWorkflowLedgerStore::verify_links_stream_path(
  self : JsonlWorkflowLedgerStore,
  project_id : @app.ProjectId,
) -> Unit raise WorkflowLedgerStoreError {
  self.verify_streams_entries(project_id)
  let (_, resolved_proj) = self.verify_project_subtree(project_id)
  let streams_dir = self.project_dir(project_id).child("streams")
  let sid = project_links_stream_id()
  let stem = @jsonl_core.SafeFileStem::for_stream(sid).as_string()
  let stream_file = streams_dir.child("\{stem}.jsonl")
  let resolved_stream = verify_folder_outside_git_with(
    stream_file,
    (self.workspace_roots_fn)(),
    self.probe.val,
  ) catch {
    err => raise map_containment_err(err)
  }
  if !resolved_proj.contains(resolved_stream) {
    raise LedgerStorePathEscapesRoot(
      store_path=resolved_stream.to_string(),
      expected_root=resolved_proj.to_string(),
    )
  }
}

///|
fn decode_stored_link_event(
  stream_name : String,
  stored : @eventing.StoredEvent[@eventing.Payload],
) -> @workflow_ledger.StoredLinkEvent raise WorkflowLedgerStoreError {
  let seq = stored.stream_version().to_int64()
  let outer_schema = stored.schema_version().to_int()
  if outer_schema != @workflow_ledger.workflow_ledger_event_schema_version {
    raise LedgerUnsupportedEventSchemaVersion(
      stream=stream_name,
      sequence=seq,
      found=outer_schema,
      supported=@workflow_ledger.workflow_ledger_event_schema_version,
    )
  }
  let payload_json : Json = match stored.data() {
    Json(j) => j
    _ =>
      raise LedgerCorruptEvent(
        stream=stream_name,
        sequence=seq,
        reason="unexpected non-JSON payload in workflow ledger link event stream",
      )
  }
  let event = @workflow_ledger.decode_link_event_json(payload_json) catch {
    UnsupportedSchemaVersion(found~, supported~) =>
      raise LedgerUnsupportedEventSchemaVersion(
        stream=stream_name,
        sequence=seq,
        found~,
        supported~,
      )
    MalformedEnvelope(reason~) =>
      raise LedgerCorruptEvent(stream=stream_name, sequence=seq, reason~)
  }
  @workflow_ledger.StoredLinkEvent(
    sequence=seq,
    recorded_at=link_event_recorded_at(event),
    event~,
  ) catch {
    err =>
      raise LedgerCorruptEvent(
        stream=stream_name,
        sequence=seq,
        reason=err.message(),
      )
  }
}

///|
pub impl WorkflowLedgerStore for JsonlWorkflowLedgerStore with fn append_links(
  self,
  project_id,
  expected_version,
  events,
) {
  self.verify_links_stream_path(project_id)
  let sid = project_links_stream_id()
  let (store, base_seq) = self.open_for_append(project_id, sid, "append_links")
  let proposed : Array[@eventing.ProposedEvent] = []
  for idx, ev in events {
    let seq = base_seq + idx.to_int64() + 1L
    let envelope = @workflow_ledger.encode_link_event_json(ev)
    let event_type = @eventing.EventType(
      @workflow_ledger.link_event_type_name(ev),
    ) catch {
      _ => abort("link event type name is valid")
    }
    let schema_version = @eventing.SchemaVersion(
      @workflow_ledger.workflow_ledger_event_schema_version,
    ) catch {
      _ => abort("schema version 1 is valid")
    }
    proposed.push(
      @eventing.ProposedEvent(
        event_id=self.next_links_event_id(seq),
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
        raise LedgerLinksVersionConflict(
          expected~,
          actual=actual.map(v => v.to_int64()),
        )
      err =>
        raise LedgerIoError(
          operation="append_links(\{sid})",
          reason=@debug.to_string(err),
        )
    }
  match res.next_expected_version() {
    Some(v) => v.to_int64()
    None => base_seq
  }
}

///|
pub impl WorkflowLedgerStore for JsonlWorkflowLedgerStore with fn read_links_stream(
  self,
  project_id,
) {
  self.verify_links_stream_path(project_id)
  let sid = project_links_stream_id()
  let opts = @eventing.ReadStreamOptions::default().with_from_version(
    Some(@eventing.StreamVersion::first()),
  )
  guard self.read_project(project_id, "read_links_stream(\{sid})", store => {
      store.event_store().read_stream(sid, options=opts)
    })
    is Some(raw_events) else {
    return []
  }
  let out : Array[@workflow_ledger.StoredLinkEvent] = []
  let stream_name = sid.as_string()
  for ev in raw_events {
    out.push(decode_stored_link_event(stream_name, ev))
  }
  ReadOnlyArray::from_array(out)
}

///|
pub impl WorkflowLedgerStore for JsonlWorkflowLedgerStore with fn read_export_receipts(
  self,
  project_id,
) {
  if self.closed {
    raise LedgerIoError(
      operation="read_export_receipts",
      reason="store is closed",
    )
  }
  let (_, resolved_proj) = self.verify_project_subtree(project_id)
  let path = resolved_proj.child("publication_receipts.json").to_string()
  let exists = (self.probe.val.path_exists)(path) catch {
    err => raise map_containment_err(err)
  }
  if !exists {
    return []
  }
  let text = @fs.read_file(path).text() catch {
    err =>
      raise LedgerIoError(
        operation="read_export_receipts(\{path})",
        reason=reason_of(err),
      )
  }
  let parsed = @json.parse(text) catch {
    err =>
      raise LedgerCorruptEvent(
        stream="publication_receipts",
        sequence=0L,
        reason="invalid JSON in publication_receipts.json: \{err}",
      )
  }
  @workflow_ledger.decode_export_receipts_json(parsed) catch {
    UnsupportedSchemaVersion(found~, supported~) =>
      raise LedgerUnsupportedEventSchemaVersion(
        stream="publication_receipts",
        sequence=0L,
        found~,
        supported~,
      )
    MalformedEnvelope(reason~) =>
      raise LedgerCorruptEvent(
        stream="publication_receipts",
        sequence=0L,
        reason~,
      )
  }
}

///|
pub impl WorkflowLedgerStore for JsonlWorkflowLedgerStore with fn save_export_receipts(
  self,
  project_id,
  records,
) {
  if self.closed {
    raise LedgerIoError(
      operation="save_export_receipts",
      reason="store is closed",
    )
  }
  let (_, resolved_proj) = self.verify_project_subtree(project_id)
  let raw_dir = resolved_proj.to_string()
  @fs.mkdir(
    raw_dir,
    recursive=true,
    allow_exist=true,
    permission=private_folder_mode,
  ) catch {
    err =>
      raise LedgerIoError(operation="mkdir(\{raw_dir})", reason=reason_of(err))
  }
  let payload = @workflow_ledger.encode_export_receipts_json(records[:]).stringify()
  let final_path = resolved_proj.child("publication_receipts.json").to_string()
  write_private(final_path, payload) catch {
    err =>
      raise LedgerIoError(
        operation="write_private(\{final_path})",
        reason=reason_of(err),
      )
  }
}

///|
fn project_retention_stream_id() -> @eventing.StreamId {
  @eventing.StreamId(@workflow_ledger.project_retention_stream_name) catch {
    _ => abort("project retention stream id must be valid")
  }
}

///|
fn retention_event_type_name(
  ev : @workflow_ledger.LedgerRetentionEvent,
) -> String {
  match ev {
    CompletionRecorded(..) => "workflow_ledger.retention.completion_recorded"
    RetentionHoldPlaced(..) => "workflow_ledger.retention.hold_placed"
    RetentionHoldReleased(..) => "workflow_ledger.retention.hold_released"
    WorkArchived(..) => "workflow_ledger.retention.work_archived"
    LocalDetailCompacted(..) =>
      "workflow_ledger.retention.local_detail_compacted"
    LocalDetailRestored(..) => "workflow_ledger.retention.local_detail_restored"
  }
}

///|
fn JsonlWorkflowLedgerStore::next_retention_event_id(
  self : JsonlWorkflowLedgerStore,
  seq : Int64,
) -> @eventing.EventId {
  self.event_counter += 1L
  let ts = (self.now)().to_int64()
  @eventing.EventId("wlret-\{ts}-\{seq}-\{self.event_counter}") catch {
    _ => abort("generated retention event id must be valid")
  }
}

///|
fn decode_stored_retention_event(
  stream_name : String,
  stored : @eventing.StoredEvent[@eventing.Payload],
) -> @workflow_ledger.StoredRetentionEvent raise WorkflowLedgerStoreError {
  let seq = stored.stream_version().to_int64()
  let outer_schema = stored.schema_version().to_int()
  if outer_schema != @workflow_ledger.workflow_ledger_event_schema_version {
    raise LedgerUnsupportedEventSchemaVersion(
      stream=stream_name,
      sequence=seq,
      found=outer_schema,
      supported=@workflow_ledger.workflow_ledger_event_schema_version,
    )
  }
  let raw_json : Json = match stored.data() {
    Json(j) => j
    _ =>
      raise LedgerCorruptEvent(
        stream=stream_name,
        sequence=seq,
        reason="expected JSON payload in retention stream",
      )
  }
  let event = @workflow_ledger.decode_retention_event(raw_json) catch {
    UnsupportedSchemaVersion(found~, supported~) =>
      raise LedgerUnsupportedEventSchemaVersion(
        stream=stream_name,
        sequence=seq,
        found~,
        supported~,
      )
    MalformedEnvelope(reason~) =>
      raise LedgerCorruptEvent(stream=stream_name, sequence=seq, reason~)
  }
  @workflow_ledger.StoredRetentionEvent(
    sequence=seq,
    recorded_at=@workflow_ledger.retention_event_recorded_at(event),
    event~,
  ) catch {
    err =>
      raise LedgerCorruptEvent(
        stream=stream_name,
        sequence=seq,
        reason=err.message(),
      )
  }
}

///|
pub impl WorkflowLedgerStore for JsonlWorkflowLedgerStore with fn append_retention(
  self,
  project_id,
  expected_version,
  events,
) {
  let _ = self.verify_project_subtree(project_id)
  let sid = project_retention_stream_id()
  let (store, base_seq) = self.open_for_append(
    project_id, sid, "append_retention",
  )
  let proposed : Array[@eventing.ProposedEvent] = []
  for idx, ev in events {
    let seq = base_seq + idx.to_int64() + 1L
    let envelope = @workflow_ledger.encode_retention_event(ev)
    let event_type = @eventing.EventType(retention_event_type_name(ev)) catch {
      _ => abort("retention event type name is valid")
    }
    let schema_version = @eventing.SchemaVersion(
      @workflow_ledger.workflow_ledger_event_schema_version,
    ) catch {
      _ => abort("schema version 1 is valid")
    }
    proposed.push(
      @eventing.ProposedEvent(
        event_id=self.next_retention_event_id(seq),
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
        raise LedgerLinksVersionConflict(
          expected~,
          actual=actual.map(v => v.to_int64()),
        )
      err =>
        raise LedgerIoError(
          operation="append_retention(\{sid})",
          reason=@debug.to_string(err),
        )
    }
  match res.next_expected_version() {
    Some(v) => v.to_int64()
    None => base_seq
  }
}

///|
pub impl WorkflowLedgerStore for JsonlWorkflowLedgerStore with fn read_retention_stream(
  self,
  project_id,
) {
  let _ = self.verify_project_subtree(project_id)
  let sid = project_retention_stream_id()
  let opts = @eventing.ReadStreamOptions::default().with_from_version(
    Some(@eventing.StreamVersion::first()),
  )
  guard self.read_project(project_id, "read_retention_stream(\{sid})", store => {
      store.event_store().read_stream(sid, options=opts)
    })
    is Some(raw_events) else {
    return []
  }
  let out : Array[@workflow_ledger.StoredRetentionEvent] = []
  let stream_name = sid.as_string()
  for ev in raw_events {
    out.push(decode_stored_retention_event(stream_name, ev))
  }
  ReadOnlyArray::from_array(out)
}

///|
async fn JsonlWorkflowLedgerStore::verify_archive_file_path(
  self : JsonlWorkflowLedgerStore,
  project_id : @app.ProjectId,
  subdir : String,
  archive_id : @app.WireArchiveId,
) -> (@core.FolderPath, @core.FolderPath, String) raise WorkflowLedgerStoreError {
  let (_, resolved_proj) = self.verify_project_subtree(project_id)
  let ws_roots = (self.workspace_roots_fn)()
  let probe = self.probe.val
  let dir = resolved_proj.child(subdir)
  let resolved_dir = verify_folder_outside_git_with(dir, ws_roots, probe) catch {
    err => raise map_containment_err(err)
  }
  if !resolved_proj.contains(resolved_dir) {
    raise LedgerStorePathEscapesRoot(
      store_path=resolved_dir.to_string(),
      expected_root=resolved_proj.to_string(),
    )
  }
  let fname = @workflow_ledger.archive_storage_file_name(archive_id)
  let target = resolved_dir.child(fname)
  let resolved_target = verify_folder_outside_git_with(target, ws_roots, probe) catch {
    err => raise map_containment_err(err)
  }
  if !resolved_proj.contains(resolved_target) {
    raise LedgerStorePathEscapesRoot(
      store_path=resolved_target.to_string(),
      expected_root=resolved_proj.to_string(),
    )
  }
  (resolved_dir, target, fname)
}

///|
pub impl WorkflowLedgerStore for JsonlWorkflowLedgerStore with fn save_retained_archive_snapshot(
  self,
  project_id,
  archive_id,
  bytes,
) {
  if self.closed {
    raise LedgerIoError(
      operation="save_retained_archive_snapshot",
      reason="store is closed",
    )
  }
  let (dir, _, _) = self.verify_archive_file_path(
    project_id, "retained_archives", archive_id,
  )
  @fs.mkdir(
    dir.to_string(),
    recursive=true,
    allow_exist=true,
    permission=private_folder_mode,
  ) catch {
    err =>
      raise LedgerIoError(
        operation="mkdir(\{dir.to_string()})",
        reason=reason_of(err),
      )
  }
  let (_, verified_target, verified_fname) = self.verify_archive_file_path(
    project_id, "retained_archives", archive_id,
  )
  let final_path = verified_target.to_string()
  let text = @utf8.decode_lossy(bytes[:])
  write_private(final_path, text) catch {
    err =>
      raise LedgerIoError(
        operation="write_private(\{final_path})",
        reason=reason_of(err),
      )
  }
  "retained_archives/\{verified_fname}"
}

///|
pub impl WorkflowLedgerStore for JsonlWorkflowLedgerStore with fn read_retained_archive_snapshot(
  self,
  project_id,
  archive_id,
) {
  if self.closed {
    raise LedgerIoError(
      operation="read_retained_archive_snapshot",
      reason="store is closed",
    )
  }
  let (_, target, _) = self.verify_archive_file_path(
    project_id, "retained_archives", archive_id,
  )
  let path = target.to_string()
  let exists = @fs.exists(path) catch { _ => false }
  if !exists {
    return None
  }
  let data = @fs.read_file(path).binary() catch {
    err =>
      raise LedgerIoError(
        operation="read_retained_archive_snapshot(\{path})",
        reason=reason_of(err),
      )
  }
  Some(data)
}

///|
pub impl WorkflowLedgerStore for JsonlWorkflowLedgerStore with fn write_local_attempt_detail(
  self,
  project_id,
  archive_id,
  bytes,
) {
  if self.closed {
    raise LedgerIoError(
      operation="write_local_attempt_detail",
      reason="store is closed",
    )
  }
  let (dir, _, _) = self.verify_archive_file_path(
    project_id, "local_detail", archive_id,
  )
  @fs.mkdir(
    dir.to_string(),
    recursive=true,
    allow_exist=true,
    permission=private_folder_mode,
  ) catch {
    err =>
      raise LedgerIoError(
        operation="mkdir(\{dir.to_string()})",
        reason=reason_of(err),
      )
  }
  let (_, verified_target, verified_fname) = self.verify_archive_file_path(
    project_id, "local_detail", archive_id,
  )
  let final_path = verified_target.to_string()
  let text = @utf8.decode_lossy(bytes[:])
  write_private(final_path, text) catch {
    err =>
      raise LedgerIoError(
        operation="write_private(\{final_path})",
        reason=reason_of(err),
      )
  }
  "local_detail/\{verified_fname}"
}

///|
pub impl WorkflowLedgerStore for JsonlWorkflowLedgerStore with fn read_local_attempt_detail(
  self,
  project_id,
  archive_id,
) {
  if self.closed {
    raise LedgerIoError(
      operation="read_local_attempt_detail",
      reason="store is closed",
    )
  }
  let (_, target, _) = self.verify_archive_file_path(
    project_id, "local_detail", archive_id,
  )
  let path = target.to_string()
  let exists = @fs.exists(path) catch { _ => false }
  if !exists {
    return None
  }
  let data = @fs.read_file(path).binary() catch {
    err =>
      raise LedgerIoError(
        operation="read_local_attempt_detail(\{path})",
        reason=reason_of(err),
      )
  }
  Some(data)
}

///|
pub impl WorkflowLedgerStore for JsonlWorkflowLedgerStore with fn remove_local_attempt_detail(
  self,
  project_id,
  archive_id,
) {
  if self.closed {
    raise LedgerIoError(
      operation="remove_local_attempt_detail",
      reason="store is closed",
    )
  }
  let (_, target, fname) = self.verify_archive_file_path(
    project_id, "local_detail", archive_id,
  )
  let path = target.to_string()
  let exists = @fs.exists(path) catch { _ => false }
  if !exists {
    return None
  }
  @fs.remove(path) catch {
    err =>
      raise LedgerIoError(
        operation="remove_local_attempt_detail(\{path})",
        reason=reason_of(err),
      )
  }
  Some("local_detail/\{fname}")
}

///|
pub impl WorkflowLedgerStore for JsonlWorkflowLedgerStore with fn discard_uncommitted_retained_snapshot(
  self,
  project_id,
  archive_id,
) {
  if self.closed {
    return
  }
  let (_, target, _) = self.verify_archive_file_path(
    project_id, "retained_archives", archive_id,
  )
  let path = target.to_string()
  let exists = @fs.exists(path) catch { _ => false }
  if exists {
    @fs.remove(path) catch {
      err =>
        raise LedgerIoError(
          operation="discard_uncommitted_retained_snapshot(\{path})",
          reason=reason_of(err),
        )
    }
  }
}

///|
pub impl WorkflowLedgerStore for JsonlWorkflowLedgerStore with fn close(self) {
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
/// In-memory `WorkflowLedgerStore` for pure contract and unit testing.
pub struct InMemoryWorkflowLedgerStore {
  priv now : () -> @app.UnixMillis
  priv streams : Map[
    (@app.ProjectId, @workflow_ledger.DiscoveryId),
    Array[@workflow_ledger.StoredLedgerEvent],
  ]
  priv link_streams : Map[
    @app.ProjectId,
    Array[@workflow_ledger.StoredLinkEvent],
  ]
  priv export_receipts : Map[
    @app.ProjectId,
    ReadOnlyArray[@workflow_ledger.ExportReceiptRecord],
  ]
  priv retention_streams : Map[
    @app.ProjectId,
    Array[@workflow_ledger.StoredRetentionEvent],
  ]
  priv retained_snapshots : Map[(@app.ProjectId, @app.WireArchiveId), Bytes]
  priv local_details : Map[(@app.ProjectId, @app.WireArchiveId), Bytes]
  priv locks : Map[@app.ProjectId, @async.Mutex]
}

///|
pub fn InMemoryWorkflowLedgerStore::InMemoryWorkflowLedgerStore(
  now~ : () -> @app.UnixMillis,
) -> InMemoryWorkflowLedgerStore {
  {
    now,
    streams: Map([]),
    link_streams: Map([]),
    export_receipts: Map([]),
    retention_streams: Map([]),
    retained_snapshots: Map([]),
    local_details: Map([]),
    locks: Map([]),
  }
}

///|
pub impl WorkflowLedgerStore for InMemoryWorkflowLedgerStore with fn with_project_lock(
  self,
  project_id,
  body,
) {
  let m = match self.locks.get(project_id) {
    Some(m) => m
    None => {
      let m = @async.Mutex()
      self.locks[project_id] = m
      m
    }
  }
  m.acquire()
  defer m.release()
  body()
}

///|
pub impl WorkflowLedgerStore for InMemoryWorkflowLedgerStore with fn append(
  self,
  project_id,
  discovery_id,
  expected_version,
  events,
) {
  let key = (project_id, discovery_id)
  let current = self.streams.get(key).unwrap_or([])
  let actual : Int64? = if current.is_empty() {
    None
  } else {
    Some(current.length().to_int64())
  }
  let ok = match expected_version {
    Any => true
    NoStream => actual is None
    Exact(v) => actual == Some(v.to_int64())
    StreamExists => actual is Some(_)
  }
  if !ok {
    raise LedgerVersionConflict(
      discovery_id~,
      expected=expected_version,
      actual~,
    )
  }
  let next = current.copy()
  let ts = (self.now)()
  for ev in events {
    let seq = next.length().to_int64() + 1L
    let stored = @workflow_ledger.StoredLedgerEvent(
      sequence=seq,
      recorded_at=ts,
      event=ev,
    ) catch {
      err =>
        raise LedgerCorruptEvent(
          stream=@workflow_ledger.discovery_stream_name(discovery_id),
          sequence=seq,
          reason=err.message(),
        )
    }
    next.push(stored)
  }
  self.streams[key] = next
  next.length().to_int64()
}

///|
pub impl WorkflowLedgerStore for InMemoryWorkflowLedgerStore with fn stream_version(
  self,
  project_id,
  discovery_id,
) {
  match self.streams.get((project_id, discovery_id)) {
    Some(items) if !items.is_empty() => Some(items.length().to_int64())
    _ => None
  }
}

///|
pub impl WorkflowLedgerStore for InMemoryWorkflowLedgerStore with fn read_stream(
  self,
  project_id,
  discovery_id,
) {
  match self.streams.get((project_id, discovery_id)) {
    Some(items) => ReadOnlyArray::from_array(items.copy())
    None => []
  }
}

///|
pub impl WorkflowLedgerStore for InMemoryWorkflowLedgerStore with fn list_project_discoveries(
  self,
  project_id,
) {
  let ids : Array[@workflow_ledger.DiscoveryId] = []
  for key, items in self.streams {
    if key.0 == project_id && !items.is_empty() {
      ids.push(key.1)
    }
  }
  ids.sort()
  ReadOnlyArray::from_array(ids)
}

///|
pub impl WorkflowLedgerStore for InMemoryWorkflowLedgerStore with fn append_links(
  self,
  project_id,
  expected_version,
  events,
) {
  let current = self.link_streams.get(project_id).unwrap_or([])
  let actual : Int64? = if current.is_empty() {
    None
  } else {
    Some(current.length().to_int64())
  }
  let ok = match expected_version {
    Any => true
    NoStream => actual is None
    Exact(v) => actual == Some(v.to_int64())
    StreamExists => actual is Some(_)
  }
  if !ok {
    raise LedgerLinksVersionConflict(expected=expected_version, actual~)
  }
  let next = current.copy()
  let ts = (self.now)()
  for ev in events {
    let seq = next.length().to_int64() + 1L
    let stored = @workflow_ledger.StoredLinkEvent(
      sequence=seq,
      recorded_at=ts,
      event=ev,
    ) catch {
      err =>
        raise LedgerCorruptEvent(
          stream=@workflow_ledger.project_links_stream_name,
          sequence=seq,
          reason=err.message(),
        )
    }
    next.push(stored)
  }
  self.link_streams[project_id] = next
  next.length().to_int64()
}

///|
pub impl WorkflowLedgerStore for InMemoryWorkflowLedgerStore with fn read_links_stream(
  self,
  project_id,
) {
  match self.link_streams.get(project_id) {
    Some(items) => ReadOnlyArray::from_array(items.copy())
    None => []
  }
}

///|
pub impl WorkflowLedgerStore for InMemoryWorkflowLedgerStore with fn read_export_receipts(
  self,
  project_id,
) {
  self.export_receipts.get(project_id).unwrap_or([])
}

///|
pub impl WorkflowLedgerStore for InMemoryWorkflowLedgerStore with fn save_export_receipts(
  self,
  project_id,
  records,
) {
  self.export_receipts[project_id] = records
}

///|
pub impl WorkflowLedgerStore for InMemoryWorkflowLedgerStore with fn append_retention(
  self,
  project_id,
  expected_version,
  events,
) {
  let current = self.retention_streams.get(project_id).unwrap_or([])
  let actual : Int64? = if current.is_empty() {
    None
  } else {
    Some(current.length().to_int64())
  }
  let ok = match expected_version {
    Any => true
    NoStream => actual is None
    Exact(v) => actual == Some(v.to_int64())
    StreamExists => actual is Some(_)
  }
  if !ok {
    raise LedgerLinksVersionConflict(expected=expected_version, actual~)
  }
  let next = current.copy()
  let ts = (self.now)()
  for ev in events {
    let seq = next.length().to_int64() + 1L
    let stored = @workflow_ledger.StoredRetentionEvent(
      sequence=seq,
      recorded_at=ts,
      event=ev,
    ) catch {
      err =>
        raise LedgerCorruptEvent(
          stream=@workflow_ledger.project_retention_stream_name,
          sequence=seq,
          reason=err.message(),
        )
    }
    next.push(stored)
  }
  self.retention_streams[project_id] = next
  next.length().to_int64()
}

///|
pub impl WorkflowLedgerStore for InMemoryWorkflowLedgerStore with fn read_retention_stream(
  self,
  project_id,
) {
  match self.retention_streams.get(project_id) {
    Some(items) => ReadOnlyArray::from_array(items.copy())
    None => []
  }
}

///|
pub impl WorkflowLedgerStore for InMemoryWorkflowLedgerStore with fn save_retained_archive_snapshot(
  self,
  project_id,
  archive_id,
  bytes,
) {
  self.retained_snapshots[(project_id, archive_id)] = bytes
  let fname = @workflow_ledger.archive_storage_file_name(archive_id)
  "retained_archives/\{fname}"
}

///|
pub impl WorkflowLedgerStore for InMemoryWorkflowLedgerStore with fn read_retained_archive_snapshot(
  self,
  project_id,
  archive_id,
) {
  self.retained_snapshots.get((project_id, archive_id))
}

///|
pub impl WorkflowLedgerStore for InMemoryWorkflowLedgerStore with fn write_local_attempt_detail(
  self,
  project_id,
  archive_id,
  bytes,
) {
  self.local_details[(project_id, archive_id)] = bytes
  let fname = @workflow_ledger.archive_storage_file_name(archive_id)
  "local_detail/\{fname}"
}

///|
pub impl WorkflowLedgerStore for InMemoryWorkflowLedgerStore with fn read_local_attempt_detail(
  self,
  project_id,
  archive_id,
) {
  self.local_details.get((project_id, archive_id))
}

///|
pub impl WorkflowLedgerStore for InMemoryWorkflowLedgerStore with fn remove_local_attempt_detail(
  self,
  project_id,
  archive_id,
) {
  let key = (project_id, archive_id)
  let existed = self.local_details.contains(key)
  self.local_details.remove(key)
  if existed {
    let fname = @workflow_ledger.archive_storage_file_name(archive_id)
    Some("local_detail/\{fname}")
  } else {
    None
  }
}

///|
pub impl WorkflowLedgerStore for InMemoryWorkflowLedgerStore with fn discard_uncommitted_retained_snapshot(
  self,
  project_id,
  archive_id,
) {
  self.retained_snapshots.remove((project_id, archive_id))
}

///|
pub impl WorkflowLedgerStore for InMemoryWorkflowLedgerStore with fn close(
  _self,
) {
  ()
}
