// The content of a stored line as a typed record. The store and the check of
// the ledger use the same functions, so they agree about each record.

///|
/// The outer schema version and JSON content of a stored event that this
/// version can read.
fn stored_content(
  stored : @eventing.StoredEvent[@eventing.Payload],
) -> (Int32, Json) raise LedgerCodecError {
  let outer = stored.schema_version().to_int()
  if outer < 1 {
    raise MalformedEnvelope(reason="schema_version \{outer} is not a version")
  }
  if outer > workflow_ledger_marker_schema_version {
    raise UnsupportedSchemaVersion(
      found=outer,
      supported=workflow_ledger_marker_schema_version,
    )
  }
  guard stored.data() is Json(content) else {
    raise MalformedEnvelope(reason="the content of the record is not JSON")
  }
  (outer, content)
}

///|
fn[T] stored_record(
  build : () -> T raise WorkflowLedgerError,
) -> T raise LedgerCodecError {
  build() catch {
    err => raise MalformedEnvelope(reason=err.message())
  }
}

///|
/// When the fact of a discovery event was recorded.
fn discovery_event_recorded_at(event : WorkflowLedgerEvent) -> @app.UnixMillis {
  match event {
    DiscoveryRecorded(recorded_at~, ..)
    | RevisionRecorded(recorded_at~, ..)
    | DiscoveryDeferred(recorded_at~, ..)
    | DiscoveryWithdrawn(recorded_at~, ..)
    | IntentHandoffRecorded(recorded_at~, ..) => recorded_at
    RecordSetAside(marker~) => marker.recorded_at()
  }
}

///|
/// When the fact of a link event was observed.
fn link_event_recorded_at(event : LedgerLinkEvent) -> @app.UnixMillis {
  match event {
    EffortRegistered(provenance~, ..)
    | LinkAdded(provenance~, ..)
    | LinkRemoved(provenance~, ..)
    | ObservationRecorded(provenance~, ..)
    | FactCorrected(provenance~, ..) => provenance.observed_at()
    RecordSetAside(marker~) => marker.recorded_at()
  }
}

///|
/// Reads a stored event of a discovery.
pub fn read_stored_ledger_event(
  stored : @eventing.StoredEvent[@eventing.Payload],
) -> StoredLedgerEvent raise LedgerCodecError {
  let (outer, content) = stored_content(stored)
  let event = decode_event_json(content)
  check_event_schema_version(
    outer,
    event_schema_version(event) == workflow_ledger_marker_schema_version,
  )
  stored_record(() => {
    StoredLedgerEvent(
      sequence=stored.stream_version().to_int64(),
      recorded_at=discovery_event_recorded_at(event),
      event~,
    )
  })
}

///|
/// Reads a stored event of the links of a project.
pub fn read_stored_link_event(
  stored : @eventing.StoredEvent[@eventing.Payload],
) -> StoredLinkEvent raise LedgerCodecError {
  let (outer, content) = stored_content(stored)
  let event = decode_link_event_json(content)
  check_event_schema_version(
    outer,
    link_event_schema_version(event) == workflow_ledger_marker_schema_version,
  )
  stored_record(() => {
    StoredLinkEvent(
      sequence=stored.stream_version().to_int64(),
      recorded_at=link_event_recorded_at(event),
      event~,
    )
  })
}

///|
/// Reads a stored event about archived runs.
pub fn read_stored_retention_event(
  stored : @eventing.StoredEvent[@eventing.Payload],
) -> StoredRetentionEvent raise LedgerCodecError {
  let (outer, content) = stored_content(stored)
  let event = decode_retention_event(content)
  check_event_schema_version(
    outer,
    retention_event_schema_version(event) ==
    workflow_ledger_marker_schema_version,
  )
  stored_record(() => {
    StoredRetentionEvent(
      sequence=stored.stream_version().to_int64(),
      recorded_at=retention_event_recorded_at(event),
      event~,
    )
  })
}
