// Pure four-target on-disk repair archive record, undo record, repair history
// summary, and undo eligibility checks (`repair-ledger-records` Tasks 3.3 & 3.4,
// SAFE-1, AUTO-1, finding 4, finding 10).
//
// Zero I/O, zero ambient clocks — runs identically on wasm, wasm-gc, js, and
// native.

///|
/// Schema version of `repairs/<repair_id>/plan.json` and `undone.json`.
pub let workflow_ledger_repair_record_schema_version : Int32 = 1

///|
/// One file affected by a confirmed repair, stored in `plan.json` (`SAFE-1`).
#derive(Eq, Debug)
pub(all) struct RepairFileRecord {
  slot : RepairFileSlot
  /// Relative filename inside `repairs/<repair_id>/before/` when the file
  /// existed before the repair (`None` if the file was newly created, such as a
  /// rebuilt missing `manifest.json`).
  before_copy : String?
  /// SHA-256 digest (`sha256:...`) before the repair, or `None` if absent.
  before_digest : String?
  /// SHA-256 digest (`sha256:...`) after the repair, or `None` if removed.
  after_digest : String?
  /// Discovery identifier when this action set a discovery aside as one unit.
  set_aside_discovery : DiscoveryId?
}

///|
/// Immutable record written to `repairs/<repair_id>/plan.json` before the first
/// file change (`SAFE-1`). Never modified or deleted after creation.
#derive(Eq, Debug)
pub(all) struct RepairArchiveRecord {
  schema_version : Int32
  repair_id : RepairId
  project : @app.ProjectId
  producer : ProducerRef
  recorded_at : @app.UnixMillis
  automatic : Bool
  preview_digest : PreviewDigest
  records_restored : Int32
  records_set_aside : Int32
  files : ReadOnlyArray[RepairFileRecord]
}

///|
/// Immutable record written to `repairs/<repair_id>/undone.json` when a repair
/// is undone (`SAFE-1`, `AUTO-1`).
#derive(Eq, Debug)
pub(all) struct RepairUndoRecord {
  schema_version : Int32
  repair_id : RepairId
  producer : ProducerRef
  undone_at : @app.UnixMillis
}

///|
/// Safe flat filename inside `repairs/<repair_id>/before/` for one file slot.
pub fn repair_before_copy_name(slot : RepairFileSlot) -> String {
  match slot {
    DescriptionFile => "manifest.json"
    ReceiptsFile => "publication_receipts.json"
    StreamFileSlot(name~) => "stream__\{name}"
  }
}

///|
/// Builds the immutable `RepairArchiveRecord` for a `LedgerRepairPlan`.
pub fn repair_archive_record_of_plan(
  plan : LedgerRepairPlan,
) -> RepairArchiveRecord {
  let files : Array[RepairFileRecord] = []
  for change in plan.file_changes {
    match change {
      WriteFile(slot~, before_digest~, after_digest~, ..) =>
        files.push({
          slot,
          before_copy: if before_digest is Some(_) {
            Some(repair_before_copy_name(slot))
          } else {
            None
          },
          before_digest,
          after_digest: Some(after_digest),
          set_aside_discovery: None,
        })
      RemoveFile(slot~, before_digest~, set_aside_discovery~, ..) =>
        files.push({
          slot,
          before_copy: Some(repair_before_copy_name(slot)),
          before_digest: Some(before_digest),
          after_digest: None,
          set_aside_discovery,
        })
    }
  }
  {
    schema_version: workflow_ledger_repair_record_schema_version,
    repair_id: plan.repair_id,
    project: plan.project,
    producer: plan.producer,
    recorded_at: plan.recorded_at,
    automatic: plan.mode is Automatic,
    preview_digest: plan.preview_digest,
    records_restored: plan.result.records_restored,
    records_set_aside: plan.result.records_set_aside,
    files: ReadOnlyArray::from_array(files),
  }
}

///|
/// Undo state of a recorded repair on disk (`SAFE-1`, `AUTO-1`).
/// Distinguishes an absent `undone.json` from a present-but-unreadable/newer
/// `undone.json` so a corrupt undo marker never causes `AUTO-1` to repeat an
/// undone repair or reports to count a rolled-back/undone discovery.
#derive(Eq, Debug)
pub(all) enum RepairUndoState {
  NotUndone
  Undone(RepairUndoRecord)
  UndoneUnreadable
}

///|
/// Safe single-segment filename check rejecting path separators, parent
/// traversal, drive colons, NUL, and control characters (`SAFE-1`).
pub fn is_safe_single_segment_filename(name : String) -> Bool {
  if name.is_empty() || name == "." || name == ".." {
    return false
  }
  for c in name {
    if c == '/' || c == '\\' || c == ':' || c < ' ' || c == '\u{7f}' {
      return false
    }
  }
  true
}

///|
/// Safe stream filename check (`<single-segment>.jsonl`).
pub fn is_safe_stream_filename(name : String) -> Bool {
  is_safe_single_segment_filename(name) &&
  name.has_suffix(".jsonl") &&
  name.length() > ".jsonl".length()
}

///|
fn encode_file_slot_json(slot : RepairFileSlot) -> Json {
  match slot {
    DescriptionFile => Json::string("DescriptionFile")
    ReceiptsFile => Json::string("ReceiptsFile")
    StreamFileSlot(name~) =>
      Json::object({
        "StreamFileSlot": Json::object({ "name": Json::string(name) }),
      })
  }
}

///|
fn decode_file_slot_json(json : Json) -> RepairFileSlot raise LedgerCodecError {
  match json {
    String("DescriptionFile") => DescriptionFile
    String("ReceiptsFile") => ReceiptsFile
    Object(root) if root.length() == 1 =>
      match root.get("StreamFileSlot") {
        Some(Object(body)) => {
          let name = req_str(body, "name")
          guard is_safe_stream_filename(name) else {
            raise MalformedEnvelope(
              reason="invalid stream file slot name '\{name}'",
            )
          }
          StreamFileSlot(name~)
        }
        _ => raise MalformedEnvelope(reason="invalid repair file slot")
      }
    _ => raise MalformedEnvelope(reason="invalid repair file slot")
  }
}

///|
/// Encodes a `RepairArchiveRecord` to canonical constructor-wrapper JSON.
pub fn encode_repair_archive_json(record : RepairArchiveRecord) -> Json {
  let file_items : Array[Json] = []
  for f in record.files {
    let obj : Map[String, Json] = Map([("slot", encode_file_slot_json(f.slot))])
    if f.before_copy is Some(bc) {
      obj["before_copy"] = Json::string(bc)
    }
    if f.before_digest is Some(bd) {
      obj["before_digest"] = Json::string(bd)
    }
    if f.after_digest is Some(ad) {
      obj["after_digest"] = Json::string(ad)
    }
    if f.set_aside_discovery is Some(did) {
      obj["set_aside_discovery"] = Json::string(did.as_str())
    }
    file_items.push(Json::object(obj))
  }
  Json::object({
    "schema_version": @json.to_json(record.schema_version),
    "repair_id": Json::string(record.repair_id.as_str()),
    "project": Json::string(record.project.to_string()),
    "producer": Json::string(record.producer.as_str()),
    "recorded_at": @json.to_json(record.recorded_at),
    "automatic": Json::boolean(record.automatic),
    "preview_digest": Json::string(record.preview_digest.as_str()),
    "records_restored": @json.to_json(record.records_restored),
    "records_set_aside": @json.to_json(record.records_set_aside),
    "files": Json::array(file_items),
  })
}

///|
/// Decodes a `RepairArchiveRecord` from JSON.
pub fn decode_repair_archive_json(
  json : Json,
) -> RepairArchiveRecord raise LedgerCodecError {
  guard json is Object(root) else {
    raise MalformedEnvelope(reason="repair plan record must be a JSON object")
  }
  let schema_version = req_int32(root, "schema_version")
  check_schema_version(
    schema_version, workflow_ledger_repair_record_schema_version,
  )
  let repair_id = req_str_ledger(root, "repair_id", s => RepairId(s))
  let project = @app.ProjectId(req_str(root, "project")) catch {
    err => raise MalformedEnvelope(reason=@debug.to_string(err))
  }
  let producer = req_str_ledger(root, "producer", s => ProducerRef(s))
  let recorded_at = req_unix_millis(root, "recorded_at")
  let automatic = req_bool(root, "automatic")
  let preview_digest = req_str_ledger(root, "preview_digest", s => {
    PreviewDigest(s)
  })
  let records_restored = req_int32(root, "records_restored")
  let records_set_aside = req_int32(root, "records_set_aside")
  guard records_restored >= 0 && records_set_aside >= 0 else {
    raise MalformedEnvelope(reason="repair counts must not be negative")
  }
  guard root.get("files") is Some(Array(raw_files)) else {
    raise MalformedEnvelope(reason="missing 'files' array in repair plan")
  }
  let files : Array[RepairFileRecord] = []
  for item in raw_files {
    guard item is Object(obj) else {
      raise MalformedEnvelope(reason="repair file entry must be an object")
    }
    guard obj.get("slot") is Some(slot_json) else {
      raise MalformedEnvelope(reason="missing 'slot' in repair file entry")
    }
    let slot = decode_file_slot_json(slot_json)
    let before_copy = opt_str(obj, "before_copy")
    if before_copy is Some(bc) {
      guard is_safe_single_segment_filename(bc) &&
        bc == repair_before_copy_name(slot) else {
        raise MalformedEnvelope(
          reason="invalid before_copy '\{bc}' for slot '\{slot.file_name()}'",
        )
      }
    }
    let before_digest = opt_str(obj, "before_digest")
    let after_digest = opt_str(obj, "after_digest")
    let set_aside_discovery : DiscoveryId? = match
      opt_str(obj, "set_aside_discovery") {
      None => None
      Some(raw) =>
        Some(
          DiscoveryId(raw) catch {
            err => raise MalformedEnvelope(reason=err.message())
          },
        )
    }
    files.push({
      slot,
      before_copy,
      before_digest,
      after_digest,
      set_aside_discovery,
    })
  }
  {
    schema_version,
    repair_id,
    project,
    producer,
    recorded_at,
    automatic,
    preview_digest,
    records_restored,
    records_set_aside,
    files: ReadOnlyArray::from_array(files),
  }
}

///|
/// Encodes a `RepairUndoRecord` to canonical JSON.
pub fn encode_repair_undo_json(record : RepairUndoRecord) -> Json {
  Json::object({
    "schema_version": @json.to_json(record.schema_version),
    "repair_id": Json::string(record.repair_id.as_str()),
    "producer": Json::string(record.producer.as_str()),
    "undone_at": @json.to_json(record.undone_at),
  })
}

///|
/// Decodes a `RepairUndoRecord` from JSON.
pub fn decode_repair_undo_json(
  json : Json,
) -> RepairUndoRecord raise LedgerCodecError {
  guard json is Object(root) else {
    raise MalformedEnvelope(reason="repair undo record must be a JSON object")
  }
  let schema_version = req_int32(root, "schema_version")
  check_schema_version(
    schema_version, workflow_ledger_repair_record_schema_version,
  )
  let repair_id = req_str_ledger(root, "repair_id", s => RepairId(s))
  let producer = req_str_ledger(root, "producer", s => ProducerRef(s))
  let undone_at = req_unix_millis(root, "undone_at")
  { schema_version, repair_id, producer, undone_at, }
}

///|
/// Summarizes all recorded repairs and undos of a project into the
/// `PrivateRepairState` used by reports, planning data, and SQLite report index
/// invalidation (`RPR-3`, `SAFE-1`, finding 4).
pub fn summarize_repair_history(
  records : ArrayView[(RepairArchiveRecord, RepairUndoState)],
  retention_set_aside_records~ : Int32 = 0,
) -> PrivateRepairState {
  let mut set_aside_discoveries : Int32 = 0
  let mut latest_ts : Int64 = -1L
  let mut latest_is_undo = false
  let mut latest_id_str = ""
  let mut latest_rev : RepairRevision? = None
  for pair in records {
    let (archive, undo_state) = pair
    let rep_ts = archive.recorded_at.to_int64()
    let rep_id_str = archive.repair_id.as_str()
    if rep_ts > latest_ts ||
      (
        rep_ts == latest_ts &&
        (
          rep_id_str > latest_id_str ||
          (rep_id_str == latest_id_str && !latest_is_undo)
        )
      ) {
      latest_ts = rep_ts
      latest_is_undo = false
      latest_id_str = rep_id_str
      latest_rev = Some(Repaired(archive.repair_id))
    }
    match undo_state {
      NotUndone =>
        for f in archive.files {
          if f.set_aside_discovery is Some(_) {
            set_aside_discoveries += 1
          }
        }
      Undone(undo) => {
        let u_ts = undo.undone_at.to_int64()
        let u_id_str = undo.repair_id.as_str()
        if u_ts > latest_ts ||
          (
            u_ts == latest_ts &&
            (
              u_id_str > latest_id_str ||
              (u_id_str == latest_id_str && !latest_is_undo)
            )
          ) {
          latest_ts = u_ts
          latest_is_undo = true
          latest_id_str = u_id_str
          latest_rev = Some(Undone(undo.repair_id))
        }
      }
      UndoneUnreadable => {
        let u_ts = archive.recorded_at.to_int64()
        let u_id_str = archive.repair_id.as_str()
        if u_ts > latest_ts ||
          (
            u_ts == latest_ts &&
            (
              u_id_str > latest_id_str ||
              (u_id_str == latest_id_str && !latest_is_undo)
            )
          ) {
          latest_ts = u_ts
          latest_is_undo = true
          latest_id_str = u_id_str
          latest_rev = Some(Undone(archive.repair_id))
        }
      }
    }
  }
  PrivateRepairState(
    set_aside_discoveries~,
    retention_set_aside_records~,
    last_revision=latest_rev,
  ) catch {
    _ => PrivateRepairState::none()
  }
}

///|
/// Returns `true` when an automatic repair (`AUTO-1`) with the exact
/// `preview_digest` OR ANY planned `(slot, before_digest)` target was
/// previously applied automatically and later undone by a user, so the server
/// never repeats an undone automatic repair even when unrelated files change
/// or another file also has an `AUTO-1` fault (`P1-4`, `P1-2`).
pub fn was_automatic_repair_undone(
  records : ArrayView[(RepairArchiveRecord, RepairUndoState)],
  preview_digest : PreviewDigest,
  file_changes~ : ArrayView[PlannedFileAction] = [],
) -> Bool {
  let undone_slots : Array[(RepairFileSlot, String?)] = []
  for pair in records {
    let (archive, undo_state) = pair
    if !archive.automatic || undo_state is NotUndone {
      continue
    }
    if archive.preview_digest == preview_digest {
      return true
    }
    for f in archive.files {
      undone_slots.push((f.slot, f.before_digest))
    }
  }
  if !file_changes.is_empty() && !undone_slots.is_empty() {
    for ch in file_changes {
      let slot = ch.slot()
      let before = ch.before_digest()
      if undone_slots.iter().any(u => u.0 == slot && u.1 == before) {
        return true
      }
    }
  }
  false
}

///|
/// Typed refusal reason returned when a repair cannot be safely undone
/// (`SAFE-1`, finding 10).
#derive(Eq, Debug)
pub(all) enum UndoRefusalReason {
  InconsistentPlanMetadata(repair_id~ : RepairId, file~ : String)
  FileChangedAfterRepair(repair_id~ : RepairId, file~ : String)
}

///|
pub fn UndoRefusalReason::message(self : UndoRefusalReason) -> String {
  match self {
    InconsistentPlanMetadata(repair_id~, file~) =>
      "Cannot undo repair '\{repair_id.as_str()}': saved plan for '\{file}' has inconsistent before metadata."
    FileChangedAfterRepair(repair_id~, file~) =>
      "Cannot undo repair '\{repair_id.as_str()}': '\{file}' changed after the repair (a new record or another edit exists)."
  }
}

///|
/// Per-file action required to undo a repair cleanly.
#derive(Eq, Debug)
pub(all) enum UndoFileAction {
  RestoreFromCopy(
    slot~ : RepairFileSlot,
    before_copy~ : String,
    before_digest~ : String,
  )
  RemoveCreatedFile(slot~ : RepairFileSlot)
  AlreadyAtBeforeState(slot~ : RepairFileSlot)
}

///|
/// Verifies whether `record` can be safely undone against `current_files`
/// (`SAFE-1`, finding 10).
///
/// Each file must match EITHER its `after_digest` (repaired state) OR its
/// `before_digest` (an interrupted repair that stopped before writing that
/// file). Any file with a different digest refuses the entire undo before any
/// file is modified.
pub fn check_undo_eligibility(
  record : RepairArchiveRecord,
  current_files : Map[RepairFileSlot, Bytes?],
) -> Result[ReadOnlyArray[UndoFileAction], UndoRefusalReason] {
  let actions : Array[UndoFileAction] = []
  for f in record.files {
    let cur_digest : String? = match current_files.get(f.slot) {
      Some(Some(bytes)) => Some(bytes_sha256_digest(bytes))
      _ => None
    }
    if cur_digest == f.before_digest {
      // Interrupted repair never reached this file (or no-op); already at pre-repair bytes.
      actions.push(AlreadyAtBeforeState(slot=f.slot))
    } else if cur_digest == f.after_digest {
      match (f.before_copy, f.before_digest) {
        (Some(copy_name), Some(bd)) =>
          actions.push(
            RestoreFromCopy(
              slot=f.slot,
              before_copy=copy_name,
              before_digest=bd,
            ),
          )
        (None, None) => actions.push(RemoveCreatedFile(slot=f.slot))
        _ =>
          return Err(
            InconsistentPlanMetadata(
              repair_id=record.repair_id,
              file=f.slot.file_name(),
            ),
          )
      }
    } else {
      return Err(
        FileChangedAfterRepair(
          repair_id=record.repair_id,
          file=f.slot.file_name(),
        ),
      )
    }
  }
  Ok(ReadOnlyArray::from_array(actions))
}
