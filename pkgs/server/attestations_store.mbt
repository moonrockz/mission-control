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
/// Appends an immutable attestation to the private outside-Git JSONL store.
/// Identical retries (same `id` and `canonical_digest`) are idempotent no-ops;
/// reusing an `id` with a different `canonical_digest` raises
/// `DuplicateAttestationConflict`.
pub async fn JsonlAttestationStore::append(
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
  @fs.write_file(path, prev + line) catch {
    err => raise StorageIoFailed(detail=@debug.to_string(err))
  }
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
/// Summarizes current `eventing-git` tree usage from `history` for governance
/// quota admission (`STORE-2`, P1-5).
pub fn estimate_journal_usage(
  history : @journal.History,
) -> @state_store.StateStoreUsage {
  let mut ng_files : Int32 = 1 // manifest.json
  let mut ng_bytes : Int32 = 512
  let mut gov_files : Int32 = 0
  let mut gov_bytes : Int32 = 0
  let mut largest_blob : Int32 = 512
  for stream in history.streams() {
    let name = stream.as_string()
    let mut stream_bytes : Int32 = 0
    for entry in history.read(stream) {
      for ev in entry.batch.events {
        stream_bytes += ev.payload.length() + 128
      }
    }
    if stream_bytes > largest_blob {
      largest_blob = stream_bytes
    }
    let is_gov = name.has_prefix("attest/") ||
      name.has_prefix("flags/") ||
      name.has_prefix("release/")
    if is_gov {
      gov_files += 1
      gov_bytes += stream_bytes
    } else {
      ng_files += 1
      ng_bytes += stream_bytes
    }
  }
  @state_store.StateStoreUsage(
    non_governance_files=ng_files,
    non_governance_bytes=ng_bytes,
    governance_files=gov_files,
    governance_bytes=gov_bytes,
    largest_blob_bytes=largest_blob,
  ) catch {
    _ => @state_store.StateStoreUsage::empty()
  }
}

///|
fn existing_stream_bytes(
  history : @journal.History,
  stream : @eventing.StreamId,
) -> Int32 {
  let mut total : Int64 = 0L
  for entry in history.read(stream) {
    for ev in entry.batch.events {
      total += ev.payload.length().to_int64()
    }
  }
  if total > 2147483647L {
    2147483647
  } else {
    total.to_int()
  }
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
  let mut usage = estimate_journal_usage(history)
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
    let mut batch_bytes : Int32 = 0
    for att in atts {
      let ev_id = @eventing.EventId("att:\{att.id().as_str()}") catch {
        err =>
          raise JournalFailed(
            code=InvalidInput,
            detail="invalid event id: \{@debug.to_string(err)}",
          )
      }
      let payload = @utf8.encode(att.to_wire().to_json().stringify())
      batch_bytes += payload.length()
      events.push(@journal.Event(ev_id, payload))
    }
    let is_new_stream = history.read(stream).length() == 0
    let existing_bytes = existing_stream_bytes(history, stream)
    let projected_blob_i64 = existing_bytes.to_int64() + batch_bytes.to_int64()
    let projected_blob_bytes = if projected_blob_i64 > 2147483647L {
      2147483647
    } else {
      projected_blob_i64.to_int()
    }
    let state_stream = @state_store.StateStreamId(key) catch {
      err => raise QuotaRefused(detail=err.message())
    }
    usage = @state_store.admit_write(
      usage,
      state_stream,
      is_new_stream~,
      projected_blob_bytes~,
      delta_bytes=batch_bytes,
    ) catch {
      err => raise QuotaRefused(detail=err.message())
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
  let batches = build_attestation_journal_batches(preview, snap.history)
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
