// Set-aside marker domain type, identifier, and version-2 codec
// (`repair-ledger-records` RPR-1).
//
// A set-aside marker stands at the position of a damaged record that a person
// set aside. It keeps the positions of all other records and carries schema
// version 2 so earlier versions report that a newer version wrote the record.
// It never carries the damaged text, which stays in the private repair copy.

///|
/// Persisted schema version for `RecordSetAside` marker envelopes.
pub let workflow_ledger_marker_schema_version : Int32 = 2

///|
/// Event type tag used by `moonrockz/eventing` envelopes for set-aside markers.
pub let record_set_aside_event_type_name : String = "workflow_ledger.record_set_aside.v2"

///|
/// Stable identifier for one ledger repair operation (`1..64` ASCII
/// `[A-Za-z0-9_-]`, starting with `[A-Za-z0-9]`).
#derive(Eq, Compare, Hash, Debug)
pub struct RepairId {
  priv text : String
}

///|
/// Parses a `RepairId`.
pub fn RepairId::RepairId(text : String) -> RepairId raise WorkflowLedgerError {
  if check_compact_slug(text, 64) is Some(rule) {
    raise InvalidRepairId(input=text, rule~)
  }
  { text, }
}

///|
/// Returns the canonical string value of this `RepairId`.
pub fn RepairId::as_str(self : RepairId) -> String {
  self.text
}

///|
pub impl Show for RepairId with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// Immutable marker stored at the position of a damaged record that a person
/// set aside (`RPR-1`). It carries the repair identifier, person, reason, and
/// timestamp, and never stores the damaged text.
#derive(Eq, Debug)
pub struct SetAsideMarker {
  priv repair_id : RepairId
  priv producer : ProducerRef
  priv reason : Rationale
  priv recorded_at : @app.UnixMillis
}

///|
/// Constructs a `SetAsideMarker`.
pub fn SetAsideMarker::SetAsideMarker(
  repair_id~ : RepairId,
  producer~ : ProducerRef,
  reason~ : Rationale,
  recorded_at~ : @app.UnixMillis,
) -> SetAsideMarker {
  { repair_id, producer, reason, recorded_at, }
}

///|
/// Identifier of the repair that placed this marker.
pub fn SetAsideMarker::repair_id(self : SetAsideMarker) -> RepairId {
  self.repair_id
}

///|
/// Person who confirmed setting the damaged record aside.
pub fn SetAsideMarker::producer(self : SetAsideMarker) -> ProducerRef {
  self.producer
}

///|
/// Reason recorded when setting the damaged record aside.
pub fn SetAsideMarker::reason(self : SetAsideMarker) -> Rationale {
  self.reason
}

///|
/// UTC timestamp when the marker was recorded.
pub fn SetAsideMarker::recorded_at(self : SetAsideMarker) -> @app.UnixMillis {
  self.recorded_at
}

///|
/// Encodes a `SetAsideMarker` as a version-2 JSON event envelope using
/// constructor-wrapper encoding (`{"RecordSetAside": {...}}`).
pub fn encode_set_aside_marker_json(marker : SetAsideMarker) -> Json {
  Json::object({
    "schema_version": @json.to_json(workflow_ledger_marker_schema_version),
    "event": Json::object({
      "RecordSetAside": Json::object({
        "repair_id": Json::string(marker.repair_id.as_str()),
        "producer": Json::string(marker.producer.as_str()),
        "reason": Json::string(marker.reason.as_str()),
        "recorded_at": @json.to_json(marker.recorded_at),
      }),
    }),
  })
}

///|
/// Decodes the body of a `RecordSetAside` constructor wrapper.
fn decode_set_aside_marker_body(
  body : Map[String, Json],
) -> SetAsideMarker raise LedgerCodecError {
  let repair_raw = req_str(body, "repair_id")
  let producer_raw = req_str(body, "producer")
  let reason_raw = req_str(body, "reason")
  let recorded_at = req_unix_millis(body, "recorded_at")
  let repair_id = RepairId(repair_raw) catch {
    err => raise MalformedEnvelope(reason=err.message())
  }
  let producer = ProducerRef(producer_raw) catch {
    err => raise MalformedEnvelope(reason=err.message())
  }
  let reason = Rationale(reason_raw) catch {
    err => raise MalformedEnvelope(reason=err.message())
  }
  SetAsideMarker(repair_id~, producer~, reason~, recorded_at~)
}

///|
/// Verifies that `schema_version` matches the expected version for either a
/// version-2 `RecordSetAside` marker or a version-1 ledger event.
fn check_event_schema_version(
  schema_version : Int32,
  is_marker : Bool,
) -> Unit raise LedgerCodecError {
  if schema_version < 1 {
    raise MalformedEnvelope(
      reason="schema_version \{schema_version} is not a version",
    )
  }
  if is_marker {
    if schema_version > workflow_ledger_marker_schema_version {
      raise UnsupportedSchemaVersion(
        found=schema_version,
        supported=workflow_ledger_marker_schema_version,
      )
    }
    if schema_version != workflow_ledger_marker_schema_version {
      raise MalformedEnvelope(
        reason="RecordSetAside requires schema_version \{workflow_ledger_marker_schema_version}, got \{schema_version}",
      )
    }
  } else {
    check_schema_version(schema_version, workflow_ledger_event_schema_version)
  }
}

///|
/// Builds a `@eventing.StoredEvent` carrying a version-2 `RecordSetAside`
/// marker at `sequence` and `global_position` inside `stream_id`.
pub fn encode_set_aside_stored_event(
  stream_id~ : @eventing.StreamId,
  sequence~ : Int64,
  global_position~ : Int64,
  event_id~ : @eventing.EventId,
  marker~ : SetAsideMarker,
) -> @eventing.StoredEvent[@eventing.Payload] raise WorkflowLedgerError {
  let stream_version = @eventing.StreamVersion(sequence) catch {
    err => raise InvalidSequence(input=sequence, rule=@debug.to_string(err))
  }
  let gpos = @eventing.GlobalPosition(global_position) catch {
    err =>
      raise InvalidSequence(input=global_position, rule=@debug.to_string(err))
  }
  let event_type = @eventing.EventType(record_set_aside_event_type_name) catch {
    _ => abort("record_set_aside_event_type_name is valid")
  }
  let schema_version = @eventing.SchemaVersion(
    workflow_ledger_marker_schema_version,
  ) catch {
    _ => abort("workflow_ledger_marker_schema_version is valid")
  }
  let recorded_at = @eventing.Timestamp(marker.recorded_at.to_int64()) catch {
    _ => abort("marker recorded_at is a valid timestamp")
  }
  @eventing.StoredEvent(
    event_id~,
    stream_id~,
    stream_version~,
    global_position=gpos,
    event_type~,
    schema_version~,
    data=@eventing.Payload::Json(encode_set_aside_marker_json(marker)),
    metadata=@eventing.EventMetadata::empty(),
    recorded_at~,
  )
}

///|
/// Latest repair or undo applied to a project's private ledger. Including this
/// in the report index fingerprint forces a refresh after an in-place repair or
/// undo even when the last sequence of each stream is unchanged (`SAFE-1`,
/// finding 4).
#derive(Eq, Debug)
pub(all) enum RepairRevision {
  Repaired(RepairId)
  Undone(RepairId)
}

///|
/// Stable fingerprint token for a `RepairRevision`.
pub fn RepairRevision::token(self : RepairRevision) -> String {
  match self {
    Repaired(id) => "repaired:\{id.as_str()}"
    Undone(id) => "undone:\{id.as_str()}"
  }
}

///|
/// Summary of repairs affecting a project's private reports and planning data.
#derive(Eq, Debug)
pub struct PrivateRepairState {
  priv set_aside_discoveries : Int32
  priv retention_set_aside_records : Int32
  priv last_revision : RepairRevision?
}

///|
/// Empty repair state for a project with no set-aside discoveries or repairs.
pub fn PrivateRepairState::none() -> PrivateRepairState {
  {
    set_aside_discoveries: 0,
    retention_set_aside_records: 0,
    last_revision: None,
  }
}

///|
/// Constructs a `PrivateRepairState`, enforcing non-negative counts.
pub fn PrivateRepairState::PrivateRepairState(
  set_aside_discoveries~ : Int32 = 0,
  retention_set_aside_records~ : Int32 = 0,
  last_revision~ : RepairRevision? = None,
) -> PrivateRepairState raise WorkflowLedgerError {
  guard set_aside_discoveries >= 0 else {
    raise InvalidSequence(
      input=set_aside_discoveries.to_int64(),
      rule="set_aside_discoveries must not be negative",
    )
  }
  guard retention_set_aside_records >= 0 else {
    raise InvalidSequence(
      input=retention_set_aside_records.to_int64(),
      rule="retention_set_aside_records must not be negative",
    )
  }
  { set_aside_discoveries, retention_set_aside_records, last_revision, }
}

///|
/// Number of discoveries set aside as one unit across active repairs.
pub fn PrivateRepairState::set_aside_discoveries(
  self : PrivateRepairState,
) -> Int32 {
  self.set_aside_discoveries
}

///|
/// Number of set-aside markers in the project's archived-runs retention stream.
pub fn PrivateRepairState::retention_set_aside_records(
  self : PrivateRepairState,
) -> Int32 {
  self.retention_set_aside_records
}

///|
/// Latest repair or undo revision recorded for this project, if any.
pub fn PrivateRepairState::last_revision(
  self : PrivateRepairState,
) -> RepairRevision? {
  self.last_revision
}

///|
/// Encodes a `RecordSetAside` marker as one canonical `eventing-jsonl` line.
/// Pass `batch` when the damaged record belonged to a multi-record group so
/// the group stays valid (`RPR-1`, finding 1).
pub fn encode_set_aside_line(
  stream_id~ : @eventing.StreamId,
  sequence~ : Int64,
  global_position~ : Int64,
  event_id~ : @eventing.EventId,
  marker~ : SetAsideMarker,
  batch? : @jsonl.BatchPosition,
) -> String raise WorkflowLedgerError {
  let stored = encode_set_aside_stored_event(
    stream_id~,
    sequence~,
    global_position~,
    event_id~,
    marker~,
  )
  match batch {
    Some(pos) => @jsonl.encode_event_line(stored, batch=pos)
    None => @jsonl.encode_event_line(stored)
  }
}

///|
/// Deterministic synthetic fact identity for a set-aside marker in history
/// reports and SQLite index identity tables (never published).
fn marker_report_fact_id(marker : SetAsideMarker, sequence : Int64) -> FactId {
  let raw = "set-aside:\{marker.repair_id.as_str()}:\{sequence}"
  FactId(raw) catch {
    _ => {
      let hash = @digest.sha256_hex(@utf8.encode(raw))
      let short = hash[0:24].to_owned()
      FactId("set-aside:\{short}") catch {
        _ => abort("synthetic marker FactId must be valid")
      }
    }
  }
}

///|
/// One marker paired with its 1-based stream position.
#derive(Eq, Debug)
pub struct PositionedSetAsideMarker {
  priv sequence : Int64
  priv marker : SetAsideMarker
}

///|
/// Constructs a `PositionedSetAsideMarker`.
pub fn PositionedSetAsideMarker::PositionedSetAsideMarker(
  sequence~ : Int64,
  marker~ : SetAsideMarker,
) -> PositionedSetAsideMarker raise WorkflowLedgerError {
  guard sequence >= 1L else {
    raise InvalidSequence(input=sequence, rule="must be at least 1")
  }
  { sequence, marker, }
}

///|
/// 1-based stream sequence number where this marker stands.
pub fn PositionedSetAsideMarker::sequence(
  self : PositionedSetAsideMarker,
) -> Int64 {
  self.sequence
}

///|
/// Marker payload stored at `sequence`.
pub fn PositionedSetAsideMarker::marker(
  self : PositionedSetAsideMarker,
) -> SetAsideMarker {
  self.marker
}
