// Private outside-Git local JSONL attestation store and explicit digest-bound
// publication service targeting `attest/<YYYY>` on `__mission-control__`
// (Task 3.2, `ATT-1`, `STORE-2`).
//
// Reads never modify Git or disk. Unsupported targets (`wasm`) refuse journal
// publication with `AdapterUnavailable` and perform zero fallback writes.

///|
/// Typed failure raised by the local attestation JSONL store or publication
/// service.
#derive(Eq, Debug)
pub(all) suberror AttestationStoreError {
  InvalidProjectStorage(detail~ : String)
  DuplicateAttestationConflict(
    id~ : String,
    existing_digest~ : String,
    new_digest~ : String,
  )
  MalformedRecord(line~ : Int32, detail~ : String)
  StorageIoFailed(detail~ : String)
  SelectionDigestMismatch(expected~ : String, actual~ : String)
  NothingEligibleToPublish
  QuotaRefused(detail~ : String)
  JournalFailed(code~ : @app.WireLedgerRefusalCode, detail~ : String)
}

///|
/// Human-readable message for an `AttestationStoreError`.
pub fn AttestationStoreError::message(self : AttestationStoreError) -> String {
  match self {
    InvalidProjectStorage(detail~) => "invalid attestation storage: \{detail}"
    DuplicateAttestationConflict(id~, existing_digest~, new_digest~) =>
      "attestation '\{id}' already exists with different canonical_digest (\{existing_digest} != \{new_digest})"
    MalformedRecord(line~, detail~) =>
      "malformed local attestation JSONL record at line \{line}: \{detail}"
    StorageIoFailed(detail~) => "attestation storage I/O failed: \{detail}"
    SelectionDigestMismatch(expected~, actual~) =>
      "selection_digest mismatch: expected '\{expected}', got '\{actual}'; re-run preview before confirming"
    NothingEligibleToPublish => "no eligible attestations to publish"
    QuotaRefused(detail~) =>
      "state store governance quota refused write: \{detail}"
    JournalFailed(detail~, ..) => detail
  }
}

///|
/// Private outside-Git append-only JSONL store for local attestations under
/// `<instance>/attestations/<project_id>/attestations.jsonl`.
pub struct JsonlAttestationStore {
  priv root_dir : @core.FolderPath
}

///|
/// Constructs a `JsonlAttestationStore` rooted at `instance.attestations_dir()`.
pub fn JsonlAttestationStore::JsonlAttestationStore(
  root_dir : @core.FolderPath,
) -> JsonlAttestationStore {
  { root_dir, }
}

///|
fn JsonlAttestationStore::project_dir(
  self : JsonlAttestationStore,
  project : @app.ProjectId,
) -> @core.FolderPath {
  self.root_dir.child(project.short_id())
}

///|
fn JsonlAttestationStore::file_path(
  self : JsonlAttestationStore,
  project : @app.ProjectId,
) -> String {
  self.project_dir(project).child("attestations.jsonl").to_string()
}

///|
async fn path_exists_or_store_err(
  path : String,
) -> Bool raise AttestationStoreError {
  @fs.exists(path) catch {
    err => raise StorageIoFailed(detail=@debug.to_string(err))
  }
}

///|
/// Reads all locally stored attestations for `project` (read-only, returns empty
/// array when the private file does not exist yet).
pub async fn JsonlAttestationStore::read_all(
  self : JsonlAttestationStore,
  project : @app.ProjectId,
) -> ReadOnlyArray[@state_store.Attestation] raise AttestationStoreError {
  let path = self.file_path(project)
  if !path_exists_or_store_err(path) {
    return []
  }
  let raw = @fs.read_file(path).text() catch {
    err => raise StorageIoFailed(detail=@debug.to_string(err))
  }
  let out : Array[@state_store.Attestation] = []
  let mut line_no : Int32 = 0
  for raw_line in raw.split("\n") {
    line_no += 1
    let trimmed = raw_line.trim()
    if trimmed.length() == 0 {
      continue
    }
    let json = @json.parse(trimmed) catch {
      err => raise MalformedRecord(line=line_no, detail=@debug.to_string(err))
    }
    let wire : @app.WireAttestation = @json.from_json(json) catch {
      err => raise MalformedRecord(line=line_no, detail=@debug.to_string(err))
    }
    let att = @state_store.Attestation::from_wire(wire) catch {
      err => raise MalformedRecord(line=line_no, detail=err.message())
    }
    out.push(att)
  }
  ReadOnlyArray::from_array(out)
}

///|
let local_jsonl_mutexes : Map[String, @async.Mutex] = Map([])

///|
fn local_jsonl_mutex(lock_path : String) -> @async.Mutex {
  match local_jsonl_mutexes.get(lock_path) {
    Some(m) => m
    None => {
      let m = @async.Mutex()
      local_jsonl_mutexes[lock_path] = m
      m
    }
  }
}

///|
/// Serializes both in-process async tasks (`@async.Mutex`) and cross-process
/// writers (`store.lock` exclusive OS lock) for one project-scoped local JSONL
/// store directory.
async fn[T] with_local_jsonl_lock(
  root_dir : String,
  project_dir : String,
  body : async () -> T raise Refusal,
) -> T raise Refusal {
  make_private_folder(root_dir) catch {
    err =>
      raise Refusal("local store lock setup failed: \{@debug.to_string(err)}")
  }
  make_private_folder(project_dir) catch {
    err =>
      raise Refusal("local store lock setup failed: \{@debug.to_string(err)}")
  }
  let lock_path = project_dir + "/store.lock"
  let mutex = local_jsonl_mutex(lock_path)
  mutex.acquire()
  defer mutex.release()
  let lock_file = @fs.open(
    lock_path,
    mode=ReadWrite,
    create_mode=OpenOrCreate,
    permission=private_file_mode,
  ) catch {
    err =>
      raise Refusal("local store lock open failed: \{@debug.to_string(err)}")
  }
  defer lock_file.close()
  lock_file.lock(Exclusive) catch {
    err => raise Refusal("local store lock failed: \{@debug.to_string(err)}")
  }
  defer lock_file.unlock()
  body()
}

///|
/// Acquires the exclusive per-project lock for `JsonlAttestationStore`,
/// serializing complete read/check/sign/append transactions.
pub async fn[T] JsonlAttestationStore::with_project_lock(
  self : JsonlAttestationStore,
  project : @app.ProjectId,
  body : async () -> T raise Refusal,
) -> T raise Refusal {
  with_local_jsonl_lock(
    self.root_dir.to_string(),
    self.project_dir(project).to_string(),
    body,
  )
}

///|
async fn[T] JsonlAttestationStore::with_store_lock(
  self : JsonlAttestationStore,
  project : @app.ProjectId,
  body : async () -> T raise AttestationStoreError,
) -> T raise AttestationStoreError {
  let root_dir = self.root_dir.to_string()
  let project_dir = self.project_dir(project).to_string()
  make_private_folder(root_dir) catch {
    err => raise StorageIoFailed(detail=@debug.to_string(err))
  }
  make_private_folder(project_dir) catch {
    err => raise StorageIoFailed(detail=@debug.to_string(err))
  }
  let lock_path = project_dir + "/store.lock"
  let mutex = local_jsonl_mutex(lock_path)
  mutex.acquire()
  defer mutex.release()
  let lock_file = @fs.open(
    lock_path,
    mode=ReadWrite,
    create_mode=OpenOrCreate,
    permission=private_file_mode,
  ) catch {
    err => raise StorageIoFailed(detail=@debug.to_string(err))
  }
  defer lock_file.close()
  lock_file.lock(Exclusive) catch {
    err => raise StorageIoFailed(detail=@debug.to_string(err))
  }
  defer lock_file.unlock()
  body()
}

///|
/// Caller must hold `with_project_lock` / `with_store_lock`.
async fn JsonlAttestationStore::append_unlocked(
  self : JsonlAttestationStore,
  project : @app.ProjectId,
  att : @state_store.Attestation,
) -> Unit raise AttestationStoreError {
  let existing = self.read_all(project)
  for item in existing {
    if item.id() == att.id() {
      if item.canonical_digest() == att.canonical_digest() &&
        item.signature() == att.signature() {
        return
      }
      raise DuplicateAttestationConflict(
        id=att.id().as_str(),
        existing_digest=item.canonical_digest().as_str(),
        new_digest=att.canonical_digest().as_str(),
      )
    }
  }
  let dir = self.project_dir(project).to_string()
  make_private_folder(self.root_dir.to_string()) catch {
    err => raise StorageIoFailed(detail=@debug.to_string(err))
  }
  make_private_folder(dir) catch {
    err => raise StorageIoFailed(detail=@debug.to_string(err))
  }
  let path = self.file_path(project)
  let line = att.to_wire().to_json().stringify() + "\n"
  let prev = if path_exists_or_store_err(path) {
    @fs.read_file(path).text() catch {
      err => raise StorageIoFailed(detail=@debug.to_string(err))
    }
  } else {
    ""
  }
  // A reader does not take this lock, so it must never see half of the file.
  write_private(path, prev + line) catch {
    err => raise StorageIoFailed(detail=@debug.to_string(err))
  }
}

///|
/// Appends an immutable attestation to the private outside-Git JSONL store
/// inside the per-project exclusive lock.
pub async fn JsonlAttestationStore::append(
  self : JsonlAttestationStore,
  project : @app.ProjectId,
  att : @state_store.Attestation,
) -> Unit raise AttestationStoreError {
  self.with_store_lock(project, () => self.append_unlocked(project, att))
}

///|
/// Decodes all `attest/<YYYY>` records from an `eventing-git` `History`.
/// Malformed or future-variant records are tolerated gracefully (unknown
/// signature/scope variants decode cleanly into `UnrecognizedSignature` /
/// `UnrecognizedScope`, failing closed on gates without breaking sibling items).
pub fn decode_attestations_from_journal_history(
  history : @journal.History,
) -> (ReadOnlyArray[@state_store.Attestation], ReadOnlyArray[String]) {
  let out : Array[@state_store.Attestation] = []
  let warnings : Array[String] = []
  let seen : Map[@state_store.AttestationId, Bool] = Map([])
  for stream in history.streams() {
    if !stream.as_string().has_prefix("attest/") {
      continue
    }
    let entries = history.read(stream)
    for entry in entries {
      for ev in entry.batch.events {
        let text = @utf8.decode(ev.payload) catch {
          _ => {
            warnings.push(
              "invalid UTF-8 attestation event '\{ev.id.as_string()}' in stream '\{stream.as_string()}'",
            )
            continue
          }
        }
        let json = @json.parse(text) catch {
          _ => {
            warnings.push(
              "invalid JSON attestation event '\{ev.id.as_string()}' in stream '\{stream.as_string()}'",
            )
            continue
          }
        }
        let wire : @app.WireAttestation = @json.from_json(json) catch {
          err => {
            warnings.push(
              "invalid WireAttestation event '\{ev.id.as_string()}': \{@debug.to_string(err)}",
            )
            continue
          }
        }
        let att = @state_store.Attestation::from_wire(wire) catch {
          err => {
            warnings.push(
              "rejected attestation event '\{ev.id.as_string()}': \{err.message()}",
            )
            continue
          }
        }
        if !seen.contains(att.id()) {
          seen[att.id()] = true
          out.push(att)
        }
      }
    }
  }
  (ReadOnlyArray::from_array(out), ReadOnlyArray::from_array(warnings))
}

///|
/// Computes the exact UTF-8 byte length of an `eventing-git` encoded stream
/// blob (`s-<hash>.json`, base64-encoded payloads + JSON framing), matching
/// `eventing-git/tree.mbt::check_limits`.
pub fn encoded_stream_blob_bytes(batches : Array[@journal.Batch]) -> Int32 {
  if batches.is_empty() {
    return 0
  }
  let encoded = @journal.encode(batches)
  @utf8.encode(encoded).length()
}

///|
/// Computes the exact UTF-8 byte length of `manifest.json` matching
/// `eventing-git/tree.mbt`.
fn encoded_manifest_bytes(
  branch : String,
  history : @journal.History,
  archive_ids : ReadOnlyArray[String],
) -> Int32 {
  let streams_arr : Array[Json] = []
  for stream in history.streams() {
    streams_arr.push(
      Json::array([
        Json::string(stream.as_string()),
        Json::string(history.tail(stream).digest),
      ]),
    )
  }
  let arch_sorted : Array[String] = archive_ids.iter().collect()
  arch_sorted.sort()
  let arch_arr : Array[Json] = arch_sorted.map(id => Json::string(id))
  let manifest = Json::object({
    "format": Json::number(1.0),
    "branch": Json::string(branch),
    "streams": Json::array(streams_arr),
    "archives": Json::array(arch_arr),
  }).stringify()
  @utf8.encode(manifest).length()
}

///|
/// Measures exact encoded `eventing-git` tree usage from `history` plus
/// `manifest.json` and archive blobs for governance quota admission (`STORE-2`, P1-5).
pub fn estimate_journal_usage(
  history : @journal.History,
  branch~ : String = "__mission-control__",
  archive_count~ : Int32 = 0,
  archive_bytes~ : Int32 = 0,
  largest_archive_bytes~ : Int32 = 0,
  archive_ids~ : ReadOnlyArray[String] = [],
) -> @state_store.StateStoreUsage {
  let manifest_bytes = encoded_manifest_bytes(branch, history, archive_ids)
  let mut ng_files : Int32 = 1 + archive_count
  let mut ng_bytes_i64 : Int64 = manifest_bytes.to_int64() +
    archive_bytes.to_int64()
  let mut gov_files : Int32 = 0
  let mut gov_bytes_i64 : Int64 = 0L
  let mut largest_blob : Int32 = if manifest_bytes > largest_archive_bytes {
    manifest_bytes
  } else {
    largest_archive_bytes
  }
  for stream in history.streams() {
    let name = stream.as_string()
    let batches = history.read(stream).iter().map(e => e.batch).collect()
    let stream_bytes = encoded_stream_blob_bytes(batches)
    if stream_bytes > largest_blob {
      largest_blob = stream_bytes
    }
    let is_gov = name.has_prefix("attest/") ||
      name.has_prefix("flags/") ||
      name.has_prefix("release/")
    if is_gov {
      gov_files += 1
      gov_bytes_i64 += stream_bytes.to_int64()
    } else {
      ng_files += 1
      ng_bytes_i64 += stream_bytes.to_int64()
    }
  }
  let clamp_i32 = (v : Int64) => {
    if v > 2147483647L {
      2147483647
    } else {
      v.to_int()
    }
  }
  @state_store.StateStoreUsage(
    non_governance_files=ng_files,
    non_governance_bytes=clamp_i32(ng_bytes_i64),
    governance_files=gov_files,
    governance_bytes=clamp_i32(gov_bytes_i64),
    largest_blob_bytes=largest_blob,
  ) catch {
    _ => @state_store.StateStoreUsage::empty()
  }
}

///|
/// Measures exact encoded `eventing-git` tree usage from a `JournalRevisionSnapshot`
/// including `manifest.json` and every `a-<id>.json` archive blob.
pub fn estimate_snapshot_journal_usage(
  snap : JournalRevisionSnapshot,
  branch~ : String = "__mission-control__",
) -> @state_store.StateStoreUsage {
  estimate_journal_usage(
    snap.history,
    branch~,
    archive_count=snap.archive_count,
    archive_bytes=snap.archive_bytes,
    largest_archive_bytes=snap.largest_archive_bytes,
    archive_ids=snap.archive_ids,
  )
}

///|
/// Measures exact encoded `eventing-git` tree usage from a published snapshot
/// PLUS all already-queued `pending` batches (accounting for every pending
/// stream blob and manifest entry), returning both the combined `StateStoreUsage`
/// and the seeded `batches_by_stream` map for incremental batch admission.
pub fn effective_journal_usage_with_pending(
  snap : JournalRevisionSnapshot,
  pending : ReadOnlyArray[@journal.Batch],
  branch~ : String = "__mission-control__",
) -> (@state_store.StateStoreUsage, Map[String, Array[@journal.Batch]]) {
  let mut usage = estimate_snapshot_journal_usage(snap, branch~)
  let batches_by_stream : Map[String, Array[@journal.Batch]] = Map([])
  for stream in snap.history.streams() {
    batches_by_stream[stream.as_string()] = snap.history
      .read(stream)
      .iter()
      .map(e => e.batch)
      .collect()
  }
  for b in pending {
    let stream_name = b.stream.as_string()
    let prev_batches : Array[@journal.Batch] = match
      batches_by_stream.get(stream_name) {
      Some(existing) => existing
      None => []
    }
    let is_new_stream = prev_batches.is_empty()
    let prev_blob = encoded_stream_blob_bytes(prev_batches)
    let next_batches = prev_batches.copy()
    next_batches.push(b)
    let next_blob = encoded_stream_blob_bytes(next_batches)
    let manifest_delta = if is_new_stream {
      @utf8.encode(stream_name).length() + 74
    } else {
      0
    }
    let blob_delta = if next_blob > prev_blob {
      next_blob - prev_blob
    } else {
      0
    }
    let is_gov = stream_name.has_prefix("attest/") ||
      stream_name.has_prefix("flags/") ||
      stream_name.has_prefix("release/")
    let largest = if next_blob > usage.largest_blob_bytes() {
      next_blob
    } else {
      usage.largest_blob_bytes()
    }
    let clamp = (v : Int64) => {
      if v > 2147483647L {
        2147483647
      } else {
        v.to_int()
      }
    }
    let next_ng_files = usage.non_governance_files() +
      (if is_new_stream && !is_gov { 1 } else { 0 })
    let next_ng_bytes = clamp(
      usage.non_governance_bytes().to_int64() +
      (if !is_gov {
        blob_delta.to_int64() + manifest_delta.to_int64()
      } else {
        manifest_delta.to_int64()
      }),
    )
    let next_gov_files = usage.governance_files() +
      (if is_new_stream && is_gov { 1 } else { 0 })
    let next_gov_bytes = clamp(
      usage.governance_bytes().to_int64() +
      (if is_gov { blob_delta.to_int64() } else { 0L }),
    )
    usage = @state_store.StateStoreUsage(
      non_governance_files=next_ng_files,
      non_governance_bytes=next_ng_bytes,
      governance_files=next_gov_files,
      governance_bytes=next_gov_bytes,
      largest_blob_bytes=largest,
    ) catch {
      _ => usage
    }
    batches_by_stream[stream_name] = next_batches
  }
  (usage, batches_by_stream)
}

///|
/// Admits a planned `@journal.Batch` against `usage` using the exact encoded
/// `s-<hash>.json` blob size (via `@journal.encode`) plus `manifest.json`
/// entry growth for new streams, updating `batches_by_stream` on success.
pub fn admit_encoded_journal_batch(
  usage : @state_store.StateStoreUsage,
  history : @journal.History,
  batches_by_stream : Map[String, Array[@journal.Batch]],
  batch : @journal.Batch,
) -> @state_store.StateStoreUsage raise @state_store.StateStoreError {
  let stream_name = batch.stream.as_string()
  let state_stream = @state_store.StateStreamId(stream_name)
  let prev_batches : Array[@journal.Batch] = match
    batches_by_stream.get(stream_name) {
    Some(existing) => existing
    None => history.read(batch.stream).iter().map(e => e.batch).collect()
  }
  let is_new_stream = prev_batches.is_empty()
  let prev_blob_bytes = encoded_stream_blob_bytes(prev_batches)
  let next_batches : Array[@journal.Batch] = prev_batches.copy()
  next_batches.push(batch)
  let projected_blob_bytes = encoded_stream_blob_bytes(next_batches)
  // Adding a new stream appends `,["<stream>","<64-hex>"]` to `manifest.json`.
  let manifest_delta = if is_new_stream {
    @utf8.encode(stream_name).length() + 74
  } else {
    0
  }
  let blob_delta = projected_blob_bytes - prev_blob_bytes
  let delta_i64 = blob_delta.to_int64() + manifest_delta.to_int64()
  let delta_bytes = if delta_i64 < 0L {
    0
  } else if delta_i64 > 2147483647L {
    2147483647
  } else {
    delta_i64.to_int()
  }
  let next_usage = @state_store.admit_write(
    usage,
    state_stream,
    is_new_stream~,
    projected_blob_bytes~,
    delta_bytes~,
  )
  batches_by_stream[stream_name] = next_batches
  next_usage
}

///|
fn observed_attestation_stream_versions(
  history : @journal.History,
) -> Map[String, Int64] {
  let out : Map[String, Int64] = Map([])
  for stream in history.streams() {
    let name = stream.as_string()
    if !name.has_prefix("attest/") {
      continue
    }
    let count = match history.tail(stream).version {
      Some(v) => v.to_int64()
      None => 0L
    }
    out[name] = count
  }
  out
}

///|
/// Builds deterministic `@journal.Batch` objects grouped by `attest/<YYYY>` for
/// a validated `AttestationPublishPreview`.
pub fn build_attestation_journal_batches(
  preview : @state_store.AttestationPublishPreview,
  history : @journal.History,
  branch~ : String = "__mission-control__",
  archive_count~ : Int32 = 0,
  archive_bytes~ : Int32 = 0,
  largest_archive_bytes~ : Int32 = 0,
  archive_ids~ : ReadOnlyArray[String] = [],
  pending~ : ReadOnlyArray[@journal.Batch] = [],
) -> ReadOnlyArray[@journal.Batch] raise AttestationStoreError {
  if preview.eligible.length() == 0 {
    raise NothingEligibleToPublish
  }
  let grouped : Map[String, Array[@state_store.Attestation]] = Map([])
  for att in preview.eligible {
    let stream_id = @state_store.attestation_stream_id(att) catch {
      err => raise QuotaRefused(detail=err.message())
    }
    let key = stream_id.as_str()
    match grouped.get(key) {
      Some(arr) => arr.push(att)
      None => grouped[key] = [att]
    }
  }
  let stream_keys = grouped.keys().collect()
  stream_keys.sort()
  let digest_hex = preview.selection_digest.as_str()[7:23].to_owned()
  let snap_for_quota : JournalRevisionSnapshot = {
    commit_id: None,
    history,
    archive_count,
    archive_bytes,
    largest_archive_bytes,
    archive_ids,
  }
  let (initial_usage, batches_by_stream) = effective_journal_usage_with_pending(
    snap_for_quota,
    pending,
    branch~,
  )
  let mut usage = initial_usage
  let batches : Array[@journal.Batch] = []
  for key in stream_keys {
    let atts = match grouped.get(key) {
      Some(a) => a
      None => continue
    }
    let stream = @eventing.StreamId(key) catch {
      err =>
        raise JournalFailed(
          code=InvalidInput,
          detail="invalid stream id '\{key}': \{@debug.to_string(err)}",
        )
    }
    let events : Array[@journal.Event] = []
    for att in atts {
      let ev_id = @eventing.EventId("att:\{att.id().as_str()}") catch {
        err =>
          raise JournalFailed(
            code=InvalidInput,
            detail="invalid event id: \{@debug.to_string(err)}",
          )
      }
      let payload = @utf8.encode(att.to_wire().to_json().stringify())
      events.push(@journal.Event(ev_id, payload))
    }
    let year_suffix = key.replace_all(old="/", new="-")
    let batch_id = @journal.BatchId("attest-pub-\{year_suffix}-\{digest_hex}") catch {
      err =>
        raise JournalFailed(
          code=InvalidInput,
          detail="invalid batch id: \{@debug.to_string(err)}",
        )
    }
    let batch = @journal.Batch(
      batch_id,
      stream,
      history.tail(stream),
      events[:],
    ) catch {
      err => {
        let (code, detail) = journal_core_error_to_wire(err)
        raise JournalFailed(code~, detail~)
      }
    }
    usage = admit_encoded_journal_batch(
      usage, history, batches_by_stream, batch,
    ) catch {
      err => raise QuotaRefused(detail=err.message())
    }
    batches.push(batch)
  }
  ReadOnlyArray::from_array(batches)
}

///|
/// Confirmation receipt returned after appending attestation batches to the
/// Git journal.
#derive(Eq, Debug)
pub(all) struct AttestationPublishReceipt {
  branch : String
  selection_digest : @state_store.Sha256Digest
  published_count : Int32
  queued_batches : Int32
  committed_batches : Int32
}

///|
/// Explicit opt-in publication service connecting `JsonlAttestationStore` to
/// `&WorkflowLedgerGitJournal` (`attest/<YYYY>` on `__mission-control__`).
pub struct AttestationPublishService {
  priv store : JsonlAttestationStore
  priv journal : &WorkflowLedgerGitJournal
}

///|
pub fn AttestationPublishService::AttestationPublishService(
  store : JsonlAttestationStore,
  journal : &WorkflowLedgerGitJournal,
) -> AttestationPublishService {
  { store, journal, }
}

///|
/// Reads published attestations from the local Git journal snapshot (read-only,
/// zero network calls).
pub async fn AttestationPublishService::read_published(
  self : AttestationPublishService,
  repo_dir~ : @core.FolderPath,
  branch~ : @workflow_ledger.JournalBranchName,
) -> (ReadOnlyArray[@state_store.Attestation], ReadOnlyArray[String]) raise AttestationStoreError {
  if self.journal.adapter_available() is Err(reason) {
    raise JournalFailed(code=AdapterUnavailable, detail=reason)
  }
  let snap = self.journal.published(repo_dir~, branch~) catch {
    err =>
      raise JournalFailed(
        code=journal_error_to_wire_code(err),
        detail=err.message(),
      )
  }
  decode_attestations_from_journal_history(snap.history)
}

///|
/// Computes a digest-bound publication preview for `project` without mutating
/// Git refs or disk.
pub async fn AttestationPublishService::preview(
  self : AttestationPublishService,
  project~ : @app.ProjectId,
  repo_dir~ : @core.FolderPath,
  branch~ : @workflow_ledger.JournalBranchName,
  selected_ids~ : ReadOnlyArray[@state_store.AttestationId]? = None,
  allow_unsigned~ : Bool = false,
) -> @state_store.AttestationPublishPreview raise AttestationStoreError {
  if self.journal.adapter_available() is Err(reason) {
    raise JournalFailed(code=AdapterUnavailable, detail=reason)
  }
  let snap = self.journal.published(repo_dir~, branch~) catch {
    err =>
      raise JournalFailed(
        code=journal_error_to_wire_code(err),
        detail=err.message(),
      )
  }
  let (published, _) = decode_attestations_from_journal_history(snap.history)
  let published_ids : Map[@state_store.AttestationId, @state_store.Sha256Digest] = Map([],
  )
  for att in published {
    published_ids[att.id()] = att.canonical_digest()
  }
  let local_atts = self.store.read_all(project)
  let obs = observed_attestation_stream_versions(snap.history)
  @state_store.plan_attestation_publication(
    branch=branch.as_str(),
    local_attestations=local_atts,
    published_ids~,
    observed_stream_versions=obs,
    selected_ids~,
    allow_unsigned~,
  ) catch {
    err => raise JournalFailed(code=InvalidInput, detail=err.message())
  }
}

///|
/// Confirms and appends attestations to `attest/<YYYY>` only when
/// `expected_selection_digest` matches the fresh preview digest.
pub async fn AttestationPublishService::confirm(
  self : AttestationPublishService,
  project~ : @app.ProjectId,
  repo_dir~ : @core.FolderPath,
  branch~ : @workflow_ledger.JournalBranchName,
  expected_selection_digest~ : @state_store.Sha256Digest,
  selected_ids~ : ReadOnlyArray[@state_store.AttestationId]? = None,
  allow_unsigned~ : Bool = false,
) -> AttestationPublishReceipt raise AttestationStoreError {
  if self.journal.adapter_available() is Err(reason) {
    raise JournalFailed(code=AdapterUnavailable, detail=reason)
  }
  let snap = self.journal.published(repo_dir~, branch~) catch {
    err =>
      raise JournalFailed(
        code=journal_error_to_wire_code(err),
        detail=err.message(),
      )
  }
  let (published, _) = decode_attestations_from_journal_history(snap.history)
  let published_ids : Map[@state_store.AttestationId, @state_store.Sha256Digest] = Map([],
  )
  for att in published {
    published_ids[att.id()] = att.canonical_digest()
  }
  let local_atts = self.store.read_all(project)
  let obs = observed_attestation_stream_versions(snap.history)
  let preview = @state_store.plan_attestation_publication(
    branch=branch.as_str(),
    local_attestations=local_atts,
    published_ids~,
    observed_stream_versions=obs,
    selected_ids~,
    allow_unsigned~,
  ) catch {
    err => raise JournalFailed(code=InvalidInput, detail=err.message())
  }
  if preview.selection_digest != expected_selection_digest {
    raise SelectionDigestMismatch(
      expected=preview.selection_digest.as_str(),
      actual=expected_selection_digest.as_str(),
    )
  }
  let pending = self.journal.pending(repo_dir~, branch~) catch {
    err =>
      raise JournalFailed(
        code=journal_error_to_wire_code(err),
        detail=err.message(),
      )
  }
  let batches = build_attestation_journal_batches(
    preview,
    snap.history,
    branch=branch.as_str(),
    archive_count=snap.archive_count,
    archive_bytes=snap.archive_bytes,
    largest_archive_bytes=snap.largest_archive_bytes,
    archive_ids=snap.archive_ids,
    pending~,
  )
  let mut queued : Int32 = 0
  let mut committed : Int32 = 0
  for batch in batches {
    let receipt = self.journal.append(repo_dir~, branch~, batch~) catch {
      err =>
        raise JournalFailed(
          code=journal_error_to_wire_code(err),
          detail=err.message(),
        )
    }
    match receipt {
      Queued(_) => queued += 1
      Published(_) => committed += 1
    }
  }
  {
    branch: branch.as_str(),
    selection_digest: preview.selection_digest,
    published_count: preview.eligible.length(),
    queued_batches: queued,
    committed_batches: committed,
  }
}

///|
/// Validates the complete prepared merged history (`publication.plan.history` +
/// remote archives + exact `manifest.json` overhead) against the consolidated
/// state store quotas BEFORE pushing to `origin`.
///
/// Enforces the reserved 4 MiB / 64-file governance quota (`non_governance <= 28 MiB`
/// and `<= 960` files) whenever `additions` includes any non-governance stream
/// (`wf/`, `factory/`, etc.), and always enforces total tree (`<= 32 MiB`,
/// `<= 1024` files) and single-blob (`<= 8 MiB`) caps.
pub fn check_merged_sync_quota(
  history~ : @journal.History,
  additions~ : ReadOnlyArray[@journal.Batch],
  branch~ : String = "__mission-control__",
  archive_count~ : Int32 = 0,
  archive_bytes~ : Int32 = 0,
  largest_archive_bytes~ : Int32 = 0,
  archive_ids~ : ReadOnlyArray[String] = [],
  non_governance_max_bytes~ : Int32 = @state_store.non_governance_max_bytes,
) -> Result[@state_store.StateStoreUsage, String] {
  if additions.is_empty() {
    return Ok(
      estimate_journal_usage(
        history,
        branch~,
        archive_count~,
        archive_bytes~,
        largest_archive_bytes~,
        archive_ids~,
      ),
    )
  }
  let usage = estimate_journal_usage(
    history,
    branch~,
    archive_count~,
    archive_bytes~,
    largest_archive_bytes~,
    archive_ids~,
  )
  let max_blob_bytes : Int32 = 8_388_608
  let max_total_files : Int32 = @state_store.non_governance_max_files +
    @state_store.governance_reserved_files
  let max_total_bytes : Int32 = @state_store.non_governance_max_bytes +
    @state_store.governance_reserved_bytes
  let mut has_non_gov_addition = false
  for batch in additions {
    let sname = batch.stream.as_string()
    let is_gov = sname.has_prefix("attest/") ||
      sname.has_prefix("flags/") ||
      sname.has_prefix("release/")
    if !is_gov {
      has_non_gov_addition = true
      break
    }
  }
  if usage.largest_blob_bytes() > max_blob_bytes {
    return Err(
      "merged journal blob (\{usage.largest_blob_bytes()} bytes) exceeds 8 MiB single-blob limit",
    )
  }
  if usage.total_files() > max_total_files {
    return Err(
      "merged journal tree entries (\{usage.total_files()}) exceed 1024-file limit",
    )
  }
  if usage.total_bytes() > max_total_bytes {
    return Err(
      "merged journal tree size (\{usage.total_bytes()} bytes) exceeds 32 MiB limit",
    )
  }
  if has_non_gov_addition &&
    usage.non_governance_files() > @state_store.non_governance_max_files {
    return Err(
      "merged non-governance file count (\{usage.non_governance_files()}) exceeds 960-file cap (64 files reserved for governance)",
    )
  }
  if has_non_gov_addition &&
    usage.non_governance_bytes() > non_governance_max_bytes {
    return Err(
      "merged non-governance size (\{usage.non_governance_bytes()} bytes) exceeds the cap of \{non_governance_max_bytes} bytes (4 MiB reserved for governance)",
    )
  }
  Ok(usage)
}

///|
/// Shared namespace-dispatching replay policy for the consolidated
/// `__mission-control__` journal branch.
///
/// Because `journal.sync` replays the branch-wide pending queue regardless of
/// which subsystem triggered sync, each pending batch MUST be evaluated under
/// its own stream namespace's policy:
/// - `wf/...`: delegated to `@workflow_ledger.evaluate_publication_replay`
///   (rejecting discovery-stream replays and enforcing link-stream rules).
/// - `attest/...`, `flags/...`, `release/...`: append-only replay rejecting any
///   `EventId` collision with differing payload bytes.
/// - Any other namespace: fail closed with `RejectReplay`.
pub fn evaluate_state_store_replay(
  proposal : @journal.Batch,
  observed : ReadOnlyArray[@journal.Entry],
) -> @journal.Decision {
  let stream_name = proposal.stream.as_string()
  if stream_name.has_prefix("wf/") {
    return @workflow_ledger.evaluate_publication_replay(proposal, observed)
  }
  if stream_name.has_prefix("attest/") ||
    stream_name.has_prefix("flags/") ||
    stream_name.has_prefix("release/") {
    let remote_ids : Map[String, Bytes] = Map([])
    for entry in observed {
      for ev in entry.batch.events {
        remote_ids[ev.id.as_string()] = ev.payload
      }
    }
    for ev in proposal.events {
      match remote_ids.get(ev.id.as_string()) {
        Some(existing_payload) =>
          if existing_payload != ev.payload {
            return RejectReplay
          }
        None => ()
      }
    }
    return AcceptReplay
  }
  RejectReplay
}

///|
/// Synchronizes pending batches on `__mission-control__` with `origin`,
/// dispatching each queued batch to its stream namespace's replay policy.
pub async fn AttestationPublishService::sync(
  self : AttestationPublishService,
  repo_dir~ : @core.FolderPath,
  branch~ : @workflow_ledger.JournalBranchName,
  attempts~ : Int32 = 4,
) -> JournalSyncSnapshot raise AttestationStoreError {
  if self.journal.adapter_available() is Err(reason) {
    raise JournalFailed(code=AdapterUnavailable, detail=reason)
  }
  self.journal.sync(
    repo_dir~,
    branch~,
    attempts~,
    replay=evaluate_state_store_replay,
  ) catch {
    err =>
      raise JournalFailed(
        code=journal_error_to_wire_code(err),
        detail=err.message(),
      )
  }
}

///|
pub extend AttestationStoreError with Eq::{equal, not_equal}

///|
pub extend AttestationStoreError with @debug.Debug::{to_repr}

///|
pub extend AttestationPublishReceipt with Eq::{equal, not_equal}

///|
pub extend AttestationPublishReceipt with @debug.Debug::{to_repr}
