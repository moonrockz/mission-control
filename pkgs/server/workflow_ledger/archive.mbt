// Pure four-target retention, verified archive summary, late-correction
// overlay, and trial-rebuild verification domain core for `add-workflow-ledger`
// Group 5 (`ARC-1` & `workflow-history/spec.md`).
//
// Zero I/O, zero ambient clocks, runs identically on wasm, wasm-gc, js, and
// native.

///|
/// Single owning stream name inside a project's private workflow ledger store
/// for completion dispositions, retention holds, sealed archive summaries,
/// local compaction markers, and restoration events (`ARC-1`).
pub let project_retention_stream_name : String = "g_retention"

///|
/// Current schema version of sealed `WireArchiveSummaryRecord` entries.
pub let workflow_ledger_archive_schema_version : Int32 = 1

///|
/// Pure retention policy input evaluated by `evaluate_retention_preview`.
/// Mirrors `[workflow_ledger.retention]` without coupling the pure domain
/// package to workspace config I/O.
#derive(Eq, Debug)
pub(all) struct RetentionPolicyInput {
  configured : Bool
  allow_archive : Bool
  allow_local_compaction : Bool
  allow_withdrawn_without_delivery : Bool
  min_completed_age_ms : Int64
  allowed_scopes : ReadOnlyArray[@app.WireReportScope]
  allowed_detail_classes : ReadOnlyArray[@app.WireRetentionDetailClass]
}

///|
/// Returns the default unconfigured policy (`configured: false`) under which
/// zero archiving or local compaction is permitted (`Scenario: No policy`).
pub fn RetentionPolicyInput::none() -> RetentionPolicyInput {
  {
    configured: false,
    allow_archive: false,
    allow_local_compaction: false,
    allow_withdrawn_without_delivery: false,
    min_completed_age_ms: 0L,
    allowed_scopes: [],
    allowed_detail_classes: [],
  }
}

///|
/// Immutable event persisted in a project's `g_retention` stream (`ARC-1`).
#derive(Eq, Debug)
pub(all) enum LedgerRetentionEvent {
  CompletionRecorded(
    fact_id~ : FactId,
    subject~ : @app.WireRetentionSubject,
    disposition~ : @app.WireDisposition,
    producer~ : ProducerRef,
    rationale~ : Rationale,
    recorded_at~ : @app.UnixMillis,
  )
  RetentionHoldPlaced(
    fact_id~ : FactId,
    hold_id~ : @app.WireRetentionHoldId,
    subject~ : @app.WireRetentionSubject,
    producer~ : ProducerRef,
    rationale~ : Rationale,
    recorded_at~ : @app.UnixMillis,
  )
  RetentionHoldReleased(
    fact_id~ : FactId,
    hold_id~ : @app.WireRetentionHoldId,
    subject~ : @app.WireRetentionSubject,
    producer~ : ProducerRef,
    rationale~ : Rationale,
    recorded_at~ : @app.UnixMillis,
  )
  WorkArchived(fact_id~ : FactId, summary~ : @app.WireArchiveSummaryRecord)
  LocalDetailCompacted(
    fact_id~ : FactId,
    archive_id~ : @app.WireArchiveId,
    subject~ : @app.WireRetentionSubject,
    detail_class~ : @app.WireRetentionDetailClass,
    removed_items~ : ReadOnlyArray[String],
    verified_sources~ : ReadOnlyArray[@app.WireRetainedSourceLocator],
    compacted_at~ : @app.UnixMillis,
  )
  LocalDetailRestored(
    fact_id~ : FactId,
    archive_id~ : @app.WireArchiveId,
    subject~ : @app.WireRetentionSubject,
    restored_attempts_count~ : Int32,
    verified_source~ : @app.WireRetainedSourceLocator,
    restored_at~ : @app.UnixMillis,
  )
  RecordSetAside(marker~ : SetAsideMarker)
}

///|
/// One committed `g_retention` event paired with its 1-based stream sequence.
#derive(Eq, Debug)
pub struct StoredRetentionEvent {
  priv sequence : Int64
  priv recorded_at : @app.UnixMillis
  priv event : LedgerRetentionEvent
}

///|
/// Constructs a `StoredRetentionEvent`, enforcing `sequence >= 1`.
pub fn StoredRetentionEvent::StoredRetentionEvent(
  sequence~ : Int64,
  recorded_at~ : @app.UnixMillis,
  event~ : LedgerRetentionEvent,
) -> StoredRetentionEvent raise WorkflowLedgerError {
  guard sequence >= 1L else {
    raise InvalidSequence(input=sequence, rule="must be at least 1")
  }
  { sequence, recorded_at, event, }
}

///|
/// Returns the 1-based stream sequence number of this stored retention event.
pub fn StoredRetentionEvent::sequence(self : StoredRetentionEvent) -> Int64 {
  self.sequence
}

///|
/// Returns the UTC timestamp when this retention event was recorded.
pub fn StoredRetentionEvent::recorded_at(
  self : StoredRetentionEvent,
) -> @app.UnixMillis {
  self.recorded_at
}

///|
/// Returns the decoded `LedgerRetentionEvent` payload.
pub fn StoredRetentionEvent::event(
  self : StoredRetentionEvent,
) -> LedgerRetentionEvent {
  self.event
}

///|
/// Schema version expected on the wire and in the JSON envelope for `event`.
pub fn retention_event_schema_version(event : LedgerRetentionEvent) -> Int32 {
  match event {
    RecordSetAside(..) => workflow_ledger_marker_schema_version
    _ => workflow_ledger_event_schema_version
  }
}

///|
/// Returns the recording timestamp of a `LedgerRetentionEvent`.
pub fn retention_event_recorded_at(
  event : LedgerRetentionEvent,
) -> @app.UnixMillis {
  match event {
    CompletionRecorded(recorded_at~, ..) => recorded_at
    RetentionHoldPlaced(recorded_at~, ..) => recorded_at
    RetentionHoldReleased(recorded_at~, ..) => recorded_at
    WorkArchived(summary~, ..) => summary.sealed_at
    LocalDetailCompacted(compacted_at~, ..) => compacted_at
    LocalDetailRestored(restored_at~, ..) => restored_at
    RecordSetAside(marker~) => marker.recorded_at()
  }
}

///|
/// Encodes a `LedgerRetentionEvent` into canonical constructor-wrapper JSON.
pub fn encode_retention_event(event : LedgerRetentionEvent) -> Json {
  if event is RecordSetAside(marker~) {
    return encode_set_aside_marker_json(marker)
  }
  let inner = match event {
    CompletionRecorded(
      fact_id~,
      subject~,
      disposition~,
      producer~,
      rationale~,
      recorded_at~,
    ) =>
      Json::object({
        "CompletionRecorded": Json::object({
          "fact_id": Json::string(fact_id.as_str()),
          "subject": subject.to_json(),
          "disposition": disposition.to_json(),
          "producer": Json::string(producer.as_str()),
          "rationale": Json::string(rationale.as_str()),
          "recorded_at": recorded_at.to_json(),
        }),
      })
    RetentionHoldPlaced(
      fact_id~,
      hold_id~,
      subject~,
      producer~,
      rationale~,
      recorded_at~,
    ) =>
      Json::object({
        "RetentionHoldPlaced": Json::object({
          "fact_id": Json::string(fact_id.as_str()),
          "hold_id": hold_id.to_json(),
          "subject": subject.to_json(),
          "producer": Json::string(producer.as_str()),
          "rationale": Json::string(rationale.as_str()),
          "recorded_at": recorded_at.to_json(),
        }),
      })
    RetentionHoldReleased(
      fact_id~,
      hold_id~,
      subject~,
      producer~,
      rationale~,
      recorded_at~,
    ) =>
      Json::object({
        "RetentionHoldReleased": Json::object({
          "fact_id": Json::string(fact_id.as_str()),
          "hold_id": hold_id.to_json(),
          "subject": subject.to_json(),
          "producer": Json::string(producer.as_str()),
          "rationale": Json::string(rationale.as_str()),
          "recorded_at": recorded_at.to_json(),
        }),
      })
    WorkArchived(fact_id~, summary~) =>
      Json::object({
        "WorkArchived": Json::object({
          "fact_id": Json::string(fact_id.as_str()),
          "summary": summary.to_json(),
        }),
      })
    LocalDetailCompacted(
      fact_id~,
      archive_id~,
      subject~,
      detail_class~,
      removed_items~,
      verified_sources~,
      compacted_at~,
    ) =>
      Json::object({
        "LocalDetailCompacted": Json::object({
          "fact_id": Json::string(fact_id.as_str()),
          "archive_id": archive_id.to_json(),
          "subject": subject.to_json(),
          "detail_class": detail_class.to_json(),
          "removed_items": Json::array(
            removed_items.iter().map(Json::string).collect(),
          ),
          "verified_sources": Json::array(
            verified_sources.iter().map(s => s.to_json()).collect(),
          ),
          "compacted_at": compacted_at.to_json(),
        }),
      })
    LocalDetailRestored(
      fact_id~,
      archive_id~,
      subject~,
      restored_attempts_count~,
      verified_source~,
      restored_at~,
    ) =>
      Json::object({
        "LocalDetailRestored": Json::object({
          "fact_id": Json::string(fact_id.as_str()),
          "archive_id": archive_id.to_json(),
          "subject": subject.to_json(),
          "restored_attempts_count": @json.to_json(restored_attempts_count),
          "verified_source": verified_source.to_json(),
          "restored_at": restored_at.to_json(),
        }),
      })
    RecordSetAside(..) => abort("handled before payload encoding")
  }
  Json::object({
    "schema_version": @json.to_json(workflow_ledger_event_schema_version),
    "event": inner,
  })
}

///|
/// Refuses an unknown name in the values that the contract decodes. Its
/// decoders give one error for an unknown name and for a wrong value.
fn check_retention_names(
  fields : Map[String, Json],
) -> Unit raise LedgerCodecError {
  let sources : ReadOnlyArray[String] = ["GitJournal", "RetainedArchiveCopy"]
  check_known_field(fields, "subject", "retention subject", [
    "Discovery", "Effort",
  ])
  check_known_field(fields, "disposition", "disposition", [
    "Delivered", "Withdrawn", "Deferred", "Cancelled", "Superseded",
  ])
  check_known_field(fields, "detail_class", "detail class", [
    "SummaryOnly", "LocalAttemptDetail", "LocalDetailMirror",
  ])
  check_known_field(fields, "scope", "report scope", ["Private", "Published"])
  check_known_field(fields, "stage", "retention stage", [
    "Active", "Completed", "Archived", "LocallyCompacted",
  ])
  check_known_field(fields, "verified_source", "retained source", sources[:])
  check_known_items(fields, "verified_sources", "retained source", sources[:])
  check_known_items(fields, "retained_sources", "retained source", sources[:])
  check_known_items(fields, "covered_prefixes", "stream progress", [
    "LocalStream", "PublishedStream",
  ])
  if fields.get("outcomes") is Some(Array(outcomes)) {
    for outcome in outcomes {
      if outcome is Object({ "status": status, .. }) {
        check_known_name(status, "goal outcome", [
          "Unknown", "Achieved", "PartiallyAchieved", "NotAchieved",
        ])
      }
    }
  }
}

///|
/// Decodes a `LedgerRetentionEvent` from canonical JSON, rejecting unsupported
/// schema versions and malformed payloads.
pub fn decode_retention_event(
  json : Json,
) -> LedgerRetentionEvent raise LedgerCodecError {
  guard json is Object(root) else {
    raise MalformedEnvelope(
      reason="retention event envelope must be a JSON object",
    )
  }
  let schema_v : Int32 = match root.get("schema_version") {
    Some(v) =>
      @json.from_json(v) catch {
        err =>
          raise MalformedEnvelope(
            reason="invalid schema_version: \{err.to_string()}",
          )
      }
    None =>
      raise MalformedEnvelope(
        reason="missing schema_version in retention envelope",
      )
  }
  if schema_v < 1 {
    raise MalformedEnvelope(
      reason="schema_version \{schema_v} is not a version",
    )
  }
  if schema_v > workflow_ledger_marker_schema_version {
    raise UnsupportedSchemaVersion(
      found=schema_v,
      supported=workflow_ledger_marker_schema_version,
    )
  }
  guard root.get("event") is Some(event_json) else {
    raise MalformedEnvelope(reason="missing retention event")
  }
  let (ctor, fields) = expect_known_wrapper(event_json, "retention event", [
    "CompletionRecorded", "RetentionHoldPlaced", "RetentionHoldReleased", "WorkArchived",
    "LocalDetailCompacted", "LocalDetailRestored", "RecordSetAside",
  ])
  check_event_schema_version(schema_v, ctor == "RecordSetAside")
  if ctor == "RecordSetAside" {
    return RecordSetAside(marker=decode_set_aside_marker_body(fields))
  }
  check_retention_names(fields)
  if fields.get("summary") is Some(Object(summary)) {
    check_retention_names(summary)
  }
  let req_str = fn(key : String) -> String raise LedgerCodecError {
    match fields.get(key) {
      Some(String(s)) => s
      _ => raise MalformedEnvelope(reason="missing string field '\{key}'")
    }
  }
  let parse_fact_id = fn(raw : String) -> FactId raise LedgerCodecError {
    FactId(raw) catch {
      err => raise MalformedEnvelope(reason=err.message())
    }
  }
  let parse_producer = fn(raw : String) -> ProducerRef raise LedgerCodecError {
    ProducerRef(raw) catch {
      err => raise MalformedEnvelope(reason=err.message())
    }
  }
  let parse_rationale = fn(raw : String) -> Rationale raise LedgerCodecError {
    Rationale(raw) catch {
      err => raise MalformedEnvelope(reason=err.message())
    }
  }
  match ctor {
    "CompletionRecorded" => {
      let fact_id = parse_fact_id(req_str("fact_id"))
      let subject : @app.WireRetentionSubject = match fields.get("subject") {
        Some(v) =>
          @json.from_json(v) catch {
            err => raise MalformedEnvelope(reason=err.to_string())
          }
        None => raise MalformedEnvelope(reason="missing subject")
      }
      let disposition : @app.WireDisposition = match fields.get("disposition") {
        Some(v) =>
          @json.from_json(v) catch {
            err => raise MalformedEnvelope(reason=err.to_string())
          }
        None => raise MalformedEnvelope(reason="missing disposition")
      }
      let producer = parse_producer(req_str("producer"))
      let rationale = parse_rationale(req_str("rationale"))
      let recorded_at : @app.UnixMillis = match fields.get("recorded_at") {
        Some(v) =>
          @json.from_json(v) catch {
            err => raise MalformedEnvelope(reason=err.to_string())
          }
        None => raise MalformedEnvelope(reason="missing recorded_at")
      }
      CompletionRecorded(
        fact_id~,
        subject~,
        disposition~,
        producer~,
        rationale~,
        recorded_at~,
      )
    }
    "RetentionHoldPlaced" => {
      let fact_id = parse_fact_id(req_str("fact_id"))
      let hold_id : @app.WireRetentionHoldId = match fields.get("hold_id") {
        Some(v) =>
          @json.from_json(v) catch {
            err => raise MalformedEnvelope(reason=err.to_string())
          }
        None => raise MalformedEnvelope(reason="missing hold_id")
      }
      let subject : @app.WireRetentionSubject = match fields.get("subject") {
        Some(v) =>
          @json.from_json(v) catch {
            err => raise MalformedEnvelope(reason=err.to_string())
          }
        None => raise MalformedEnvelope(reason="missing subject")
      }
      let producer = parse_producer(req_str("producer"))
      let rationale = parse_rationale(req_str("rationale"))
      let recorded_at : @app.UnixMillis = match fields.get("recorded_at") {
        Some(v) =>
          @json.from_json(v) catch {
            err => raise MalformedEnvelope(reason=err.to_string())
          }
        None => raise MalformedEnvelope(reason="missing recorded_at")
      }
      RetentionHoldPlaced(
        fact_id~,
        hold_id~,
        subject~,
        producer~,
        rationale~,
        recorded_at~,
      )
    }
    "RetentionHoldReleased" => {
      let fact_id = parse_fact_id(req_str("fact_id"))
      let hold_id : @app.WireRetentionHoldId = match fields.get("hold_id") {
        Some(v) =>
          @json.from_json(v) catch {
            err => raise MalformedEnvelope(reason=err.to_string())
          }
        None => raise MalformedEnvelope(reason="missing hold_id")
      }
      let subject : @app.WireRetentionSubject = match fields.get("subject") {
        Some(v) =>
          @json.from_json(v) catch {
            err => raise MalformedEnvelope(reason=err.to_string())
          }
        None => raise MalformedEnvelope(reason="missing subject")
      }
      let producer = parse_producer(req_str("producer"))
      let rationale = parse_rationale(req_str("rationale"))
      let recorded_at : @app.UnixMillis = match fields.get("recorded_at") {
        Some(v) =>
          @json.from_json(v) catch {
            err => raise MalformedEnvelope(reason=err.to_string())
          }
        None => raise MalformedEnvelope(reason="missing recorded_at")
      }
      RetentionHoldReleased(
        fact_id~,
        hold_id~,
        subject~,
        producer~,
        rationale~,
        recorded_at~,
      )
    }
    "WorkArchived" => {
      let fact_id = parse_fact_id(req_str("fact_id"))
      let summary : @app.WireArchiveSummaryRecord = match
        fields.get("summary") {
        Some(v) =>
          @json.from_json(v) catch {
            err => raise MalformedEnvelope(reason=err.to_string())
          }
        None => raise MalformedEnvelope(reason="missing summary")
      }
      WorkArchived(fact_id~, summary~)
    }
    "LocalDetailCompacted" => {
      let fact_id = parse_fact_id(req_str("fact_id"))
      let archive_id : @app.WireArchiveId = match fields.get("archive_id") {
        Some(v) =>
          @json.from_json(v) catch {
            err => raise MalformedEnvelope(reason=err.to_string())
          }
        None => raise MalformedEnvelope(reason="missing archive_id")
      }
      let subject : @app.WireRetentionSubject = match fields.get("subject") {
        Some(v) =>
          @json.from_json(v) catch {
            err => raise MalformedEnvelope(reason=err.to_string())
          }
        None => raise MalformedEnvelope(reason="missing subject")
      }
      let detail_class : @app.WireRetentionDetailClass = match
        fields.get("detail_class") {
        Some(v) =>
          @json.from_json(v) catch {
            err => raise MalformedEnvelope(reason=err.to_string())
          }
        None => raise MalformedEnvelope(reason="missing detail_class")
      }
      let removed_items : Array[String] = match fields.get("removed_items") {
        Some(v) =>
          @json.from_json(v) catch {
            err => raise MalformedEnvelope(reason=err.to_string())
          }
        None => raise MalformedEnvelope(reason="missing removed_items")
      }
      let verified_sources : Array[@app.WireRetainedSourceLocator] = match
        fields.get("verified_sources") {
        Some(v) =>
          @json.from_json(v) catch {
            err => raise MalformedEnvelope(reason=err.to_string())
          }
        None => raise MalformedEnvelope(reason="missing verified_sources")
      }
      let compacted_at : @app.UnixMillis = match fields.get("compacted_at") {
        Some(v) =>
          @json.from_json(v) catch {
            err => raise MalformedEnvelope(reason=err.to_string())
          }
        None => raise MalformedEnvelope(reason="missing compacted_at")
      }
      LocalDetailCompacted(
        fact_id~,
        archive_id~,
        subject~,
        detail_class~,
        removed_items=ReadOnlyArray::from_array(removed_items),
        verified_sources=ReadOnlyArray::from_array(verified_sources),
        compacted_at~,
      )
    }
    "LocalDetailRestored" => {
      let fact_id = parse_fact_id(req_str("fact_id"))
      let archive_id : @app.WireArchiveId = match fields.get("archive_id") {
        Some(v) =>
          @json.from_json(v) catch {
            err => raise MalformedEnvelope(reason=err.to_string())
          }
        None => raise MalformedEnvelope(reason="missing archive_id")
      }
      let subject : @app.WireRetentionSubject = match fields.get("subject") {
        Some(v) =>
          @json.from_json(v) catch {
            err => raise MalformedEnvelope(reason=err.to_string())
          }
        None => raise MalformedEnvelope(reason="missing subject")
      }
      let restored_attempts_count : Int32 = match
        fields.get("restored_attempts_count") {
        Some(v) =>
          @json.from_json(v) catch {
            err => raise MalformedEnvelope(reason=err.to_string())
          }
        None =>
          raise MalformedEnvelope(reason="missing restored_attempts_count")
      }
      guard restored_attempts_count >= 0 else {
        raise MalformedEnvelope(
          reason="restored_attempts_count must be >= 0, got \{restored_attempts_count}",
        )
      }
      let verified_source : @app.WireRetainedSourceLocator = match
        fields.get("verified_source") {
        Some(v) =>
          @json.from_json(v) catch {
            err => raise MalformedEnvelope(reason=err.to_string())
          }
        None => raise MalformedEnvelope(reason="missing verified_source")
      }
      let restored_at : @app.UnixMillis = match fields.get("restored_at") {
        Some(v) =>
          @json.from_json(v) catch {
            err => raise MalformedEnvelope(reason=err.to_string())
          }
        None => raise MalformedEnvelope(reason="missing restored_at")
      }
      LocalDetailRestored(
        fact_id~,
        archive_id~,
        subject~,
        restored_attempts_count~,
        verified_source~,
        restored_at~,
      )
    }
    other => raise unknown_name("retention event", other)
  }
}

///|
/// Immutable folded projection of a project's `g_retention` event stream.
#derive(Eq, Debug)
pub struct LedgerRetentionState {
  priv project : @app.ProjectId
  priv last_sequence : Int64
  priv completions : Map[String, @app.WireCompletionRecordView]
  priv holds : Map[String, @app.WireRetentionHoldView]
  priv archives : Map[String, @app.WireArchiveSummaryRecord]
  priv archive_by_subject : Map[String, @app.WireArchiveId]
  priv compacted_archives : Map[
    String,
    (@app.WireRetentionDetailClass, ReadOnlyArray[String], @app.UnixMillis),
  ]
  priv set_aside_markers : ReadOnlyArray[PositionedSetAsideMarker]
  priv subject_decision_seq : Map[String, Int64]
}

///|
/// Creates an empty `LedgerRetentionState` for `project`.
pub fn LedgerRetentionState::initial(
  project : @app.ProjectId,
) -> LedgerRetentionState {
  {
    project,
    last_sequence: 0L,
    completions: Map([]),
    holds: Map([]),
    archives: Map([]),
    archive_by_subject: Map([]),
    compacted_archives: Map([]),
    set_aside_markers: [],
    subject_decision_seq: Map([]),
  }
}

///|
/// Folds committed `g_retention` events into a `LedgerRetentionState`.
pub fn LedgerRetentionState::fold(
  project : @app.ProjectId,
  events : ArrayView[StoredRetentionEvent],
) -> LedgerRetentionState raise @app.WorkflowLedgerWireError {
  let mut st = LedgerRetentionState::initial(project)
  for ev in events {
    st = st.apply_event(ev.sequence(), ev.event())
  }
  st
}

///|
fn scope_subject_key(
  scope : @app.WireReportScope,
  subject : @app.WireRetentionSubject,
) -> String {
  "\{scope.label()}:\{subject.key()}"
}

///|
/// Applies one `LedgerRetentionEvent` immutably. Sealed archive summaries are
/// never overwritten once recorded (`Late observation` immutability invariant).
pub fn LedgerRetentionState::apply_event(
  self : LedgerRetentionState,
  sequence : Int64,
  event : LedgerRetentionEvent,
) -> LedgerRetentionState raise @app.WorkflowLedgerWireError {
  let completions = self.completions.copy()
  let holds = self.holds.copy()
  let archives = self.archives.copy()
  let archive_by_subject = self.archive_by_subject.copy()
  let compacted_archives = self.compacted_archives.copy()
  let subject_decision_seq = self.subject_decision_seq.copy()
  let mut set_aside_markers = self.set_aside_markers
  match event {
    CompletionRecorded(
      subject~,
      disposition~,
      producer~,
      rationale~,
      recorded_at~,
      ..
    ) => {
      let sk = subject.key()
      subject_decision_seq[sk] = sequence
      let stage : @app.WireRetentionStage = match
        archive_by_subject.get(scope_subject_key(Private, subject)) {
        Some(aid) =>
          if compacted_archives.contains(aid.to_string()) {
            LocallyCompacted
          } else {
            Archived
          }
        None => Completed
      }
      completions[sk] = {
        project: self.project,
        subject,
        stage,
        disposition,
        producer: @app.WireProducerRef(producer.as_str()),
        rationale: @app.WireRationale(rationale.as_str()),
        completed_at: recorded_at,
      }
    }
    RetentionHoldPlaced(
      hold_id~,
      subject~,
      producer~,
      rationale~,
      recorded_at~,
      ..
    ) => {
      subject_decision_seq[subject.key()] = sequence
      holds[hold_id.to_string()] = {
        hold_id,
        subject,
        status: Active,
        producer: @app.WireProducerRef(producer.as_str()),
        rationale: @app.WireRationale(rationale.as_str()),
        placed_at: recorded_at,
      }
    }
    RetentionHoldReleased(
      hold_id~,
      subject~,
      producer~,
      rationale~,
      recorded_at~,
      ..
    ) => {
      ignore(subject)
      let hk = hold_id.to_string()
      if holds.get(hk) is Some(prev) {
        holds[hk] = {
          ..prev,
          status: Released(
            released_at=recorded_at,
            released_by=@app.WireProducerRef(producer.as_str()),
            release_rationale=@app.WireRationale(rationale.as_str()),
          ),
        }
      }
    }
    WorkArchived(summary~, ..) => {
      let aid = summary.archive_id.to_string()
      // Sealed summaries are strictly immutable once recorded.
      if !archives.contains(aid) {
        archives[aid] = { ..summary, stage: Archived, }
        archive_by_subject[scope_subject_key(summary.scope, summary.subject)] = summary.archive_id
      }
    }
    LocalDetailCompacted(
      archive_id~,
      detail_class~,
      removed_items~,
      compacted_at~,
      ..
    ) =>
      compacted_archives[archive_id.to_string()] = (
        detail_class, removed_items, compacted_at,
      )
    LocalDetailRestored(archive_id~, ..) =>
      ignore(compacted_archives.remove(archive_id.to_string()))
    RecordSetAside(marker~) => {
      let markers = self.set_aside_markers.iter().collect()
      let positioned = PositionedSetAsideMarker(sequence~, marker~) catch {
        _ => abort("retention stream sequence is positive")
      }
      markers.push(positioned)
      set_aside_markers = ReadOnlyArray::from_array(markers)
    }
  }
  {
    project: self.project,
    last_sequence: if sequence > self.last_sequence {
      sequence
    } else {
      self.last_sequence
    },
    completions,
    holds,
    archives,
    archive_by_subject,
    compacted_archives,
    set_aside_markers,
    subject_decision_seq,
  }
}

///|
/// Returns the highest `g_retention` stream sequence folded into this state.
pub fn LedgerRetentionState::last_sequence(
  self : LedgerRetentionState,
) -> Int64 {
  self.last_sequence
}

///|
/// Returns all set-aside markers recorded in `g_retention`.
pub fn LedgerRetentionState::set_aside_markers(
  self : LedgerRetentionState,
) -> ReadOnlyArray[PositionedSetAsideMarker] {
  self.set_aside_markers
}

///|
/// Returns the latest set-aside marker in `g_retention` that blocks local
/// detail compaction for `subject` until a new completion disposition or
/// retention hold is recorded after that marker (`RPR-3`, finding 5).
pub fn LedgerRetentionState::marker_blocking_compaction(
  self : LedgerRetentionState,
  subject : @app.WireRetentionSubject,
) -> PositionedSetAsideMarker? {
  if self.set_aside_markers.is_empty() {
    return None
  }
  let latest = self.set_aside_markers[self.set_aside_markers.length() - 1]
  let last_decision = self.subject_decision_seq.get(subject.key()).unwrap_or(0L)
  if last_decision < latest.sequence() {
    Some(latest)
  } else {
    None
  }
}

///|
/// Returns the current retention stage (`Active`, `Completed`, `Archived`, or
/// `LocallyCompacted`) of `subject` within `scope`.
pub fn LedgerRetentionState::stage_of(
  self : LedgerRetentionState,
  subject : @app.WireRetentionSubject,
  scope~ : @app.WireReportScope = Private,
) -> @app.WireRetentionStage {
  let sk = subject.key()
  match self.archive_by_subject.get(scope_subject_key(scope, subject)) {
    Some(aid) =>
      if self.compacted_archives.contains(aid.to_string()) {
        LocallyCompacted
      } else {
        Archived
      }
    None => if self.completions.contains(sk) { Completed } else { Active }
  }
}

///|
/// Returns the recorded completion disposition for `subject`, if any.
pub fn LedgerRetentionState::completion_for(
  self : LedgerRetentionState,
  subject : @app.WireRetentionSubject,
) -> @app.WireCompletionRecordView? {
  self.completions.get(subject.key())
}

///|
/// Returns all active retention holds attached to `subject` in deterministic
/// `hold_id` order.
pub fn LedgerRetentionState::active_holds_for(
  self : LedgerRetentionState,
  subject : @app.WireRetentionSubject,
) -> ReadOnlyArray[@app.WireRetentionHoldView] {
  let out : Array[@app.WireRetentionHoldView] = []
  for h in self.holds.values() {
    if h.status.is_active() && h.subject == subject {
      out.push(h)
    }
  }
  out.sort_by((a, b) => a.hold_id.to_string().compare(b.hold_id.to_string()))
  ReadOnlyArray::from_array(out)
}

///|
/// Returns a hold by its ID, whether active or released.
pub fn LedgerRetentionState::hold_by_id(
  self : LedgerRetentionState,
  hold_id : @app.WireRetentionHoldId,
) -> @app.WireRetentionHoldView? {
  self.holds.get(hold_id.to_string())
}

///|
/// Returns the immutable sealed archive summary for `archive_id` (reflecting
/// current stage `Archived` vs `LocallyCompacted` without mutating the sealed
/// payload or digest).
pub fn LedgerRetentionState::archive_by_id(
  self : LedgerRetentionState,
  archive_id : @app.WireArchiveId,
) -> @app.WireArchiveSummaryRecord? {
  self.archives.get(archive_id.to_string())
}

///|
/// Returns the immutable sealed archive summary for `subject` within `scope`,
/// if archived.
pub fn LedgerRetentionState::archive_for_subject(
  self : LedgerRetentionState,
  subject : @app.WireRetentionSubject,
  scope~ : @app.WireReportScope = Private,
) -> @app.WireArchiveSummaryRecord? {
  match self.archive_by_subject.get(scope_subject_key(scope, subject)) {
    Some(aid) => self.archives.get(aid.to_string())
    None => None
  }
}

///|
/// Returns all sealed archive summaries in deterministic `archive_id` order.
pub fn LedgerRetentionState::all_archives(
  self : LedgerRetentionState,
) -> ReadOnlyArray[@app.WireArchiveSummaryRecord] {
  let out = self.archives.values().collect()
  out.sort_by((a, b) => {
    a.archive_id.to_string().compare(b.archive_id.to_string())
  })
  ReadOnlyArray::from_array(out)
}

///|
/// True when local detail for `archive_id` is currently compacted.
pub fn LedgerRetentionState::is_locally_compacted(
  self : LedgerRetentionState,
  archive_id : @app.WireArchiveId,
) -> Bool {
  self.compacted_archives.contains(archive_id.to_string())
}

///|
/// Returns the set of compacted archive IDs.
pub fn LedgerRetentionState::compacted_archive_ids(
  self : LedgerRetentionState,
) -> ReadOnlyArray[@app.WireArchiveId] {
  let out : Array[@app.WireArchiveId] = []
  for aid_str in self.compacted_archives.keys() {
    if self.archives.get(aid_str) is Some(sum) {
      out.push(sum.archive_id)
    }
  }
  out.sort_by((a, b) => a.to_string().compare(b.to_string()))
  ReadOnlyArray::from_array(out)
}

///|
/// Structured payload input for computing a deterministic archive summary
/// SHA-256 digest without high-arity call frames.
pub(all) struct ArchiveSummaryDigestInput {
  archive_id : @app.WireArchiveId
  project : @app.ProjectId
  subject : @app.WireRetentionSubject
  scope : @app.WireReportScope
  disposition : @app.WireDisposition
  title : @app.WireDiscoveryTitle
  rationale : @app.WireRationale
  source_refs : ReadOnlyArray[@app.WireSourceRef]
  revision_links : ReadOnlyArray[@app.WireDiscoveryRevisionRef]
  workflow_digests : ReadOnlyArray[@app.WorkflowDigest]
  evidence_refs : ReadOnlyArray[@app.WireEvidenceRef]
  decision_fact_ids : ReadOnlyArray[@app.WireFactId]
  distinct_pull_requests : ReadOnlyArray[@app.WirePullRequestRef]
  distinct_runs : ReadOnlyArray[@app.WireLiveRunRef]
  distinct_work_items : ReadOnlyArray[@app.WireWorkItemKey]
  distinct_releases : ReadOnlyArray[@app.WireReleaseRef]
  outcomes : ReadOnlyArray[@app.WireOutcomeAssessmentItem]
  missing_evidence : ReadOnlyArray[String]
  covered_prefixes : ReadOnlyArray[@app.WireStreamSourceProgress]
  projection_schema_version : Int32
  retained_sources : ReadOnlyArray[@app.WireRetainedSourceLocator]
}

///|
/// Computes the deterministic SHA-256 digest of a canonical archive summary
/// payload bound to its covered stream prefixes, projection schema version, and
/// retained source locators.
pub fn compute_archive_summary_digest(
  input : ArchiveSummaryDigestInput,
) -> @app.WirePreviewDigest raise @app.WorkflowLedgerWireError {
  let obj : Map[String, Json] = Map([], capacity=22)
  obj["archive_schema_version"] = @json.to_json(
    workflow_ledger_archive_schema_version,
  )
  obj["archive_id"] = input.archive_id.to_json()
  obj["project"] = input.project.to_json()
  obj["subject"] = input.subject.to_json()
  obj["scope"] = input.scope.to_json()
  obj["disposition"] = input.disposition.to_json()
  obj["title"] = input.title.to_json()
  obj["rationale"] = input.rationale.to_json()
  obj["source_refs"] = Json::array(
    input.source_refs.iter().map(x => x.to_json()).collect(),
  )
  obj["revision_links"] = Json::array(
    input.revision_links.iter().map(x => x.to_json()).collect(),
  )
  obj["workflow_digests"] = Json::array(
    input.workflow_digests.iter().map(x => x.to_json()).collect(),
  )
  obj["evidence_refs"] = Json::array(
    input.evidence_refs.iter().map(x => x.to_json()).collect(),
  )
  obj["decision_fact_ids"] = Json::array(
    input.decision_fact_ids.iter().map(x => x.to_json()).collect(),
  )
  obj["distinct_pull_requests"] = Json::array(
    input.distinct_pull_requests.iter().map(x => x.to_json()).collect(),
  )
  obj["distinct_runs"] = Json::array(
    input.distinct_runs.iter().map(x => x.to_json()).collect(),
  )
  obj["distinct_work_items"] = Json::array(
    input.distinct_work_items.iter().map(x => x.to_json()).collect(),
  )
  obj["distinct_releases"] = Json::array(
    input.distinct_releases.iter().map(x => x.to_json()).collect(),
  )
  obj["outcomes"] = Json::array(
    input.outcomes.iter().map(x => x.to_json()).collect(),
  )
  obj["missing_evidence"] = Json::array(
    input.missing_evidence.iter().map(Json::string).collect(),
  )
  obj["covered_prefixes"] = Json::array(
    input.covered_prefixes.iter().map(x => x.to_json()).collect(),
  )
  obj["projection_schema_version"] = @json.to_json(
    input.projection_schema_version,
  )
  obj["retained_sources"] = Json::array(
    input.retained_sources.iter().map(x => x.to_json()).collect(),
  )
  let payload = Json::object(obj)
  let hex = @digest.sha256_hex(@utf8.encode(payload.stringify()))
  @app.WirePreviewDigest("sha256:" + hex)
}

///|
/// Recomputes the deterministic SHA-256 digest of an existing
/// `WireArchiveSummaryRecord` from its immutable payload fields.
pub fn compute_archive_summary_digest_for_record(
  summary : @app.WireArchiveSummaryRecord,
) -> @app.WirePreviewDigest raise @app.WorkflowLedgerWireError {
  compute_archive_summary_digest({
    archive_id: summary.archive_id,
    project: summary.project,
    subject: summary.subject,
    scope: summary.scope,
    disposition: summary.disposition,
    title: summary.title,
    rationale: summary.rationale,
    source_refs: summary.source_refs,
    revision_links: summary.revision_links,
    workflow_digests: summary.workflow_digests,
    evidence_refs: summary.evidence_refs,
    decision_fact_ids: summary.decision_fact_ids,
    distinct_pull_requests: summary.distinct_pull_requests,
    distinct_runs: summary.distinct_runs,
    distinct_work_items: summary.distinct_work_items,
    distinct_releases: summary.distinct_releases,
    outcomes: summary.outcomes,
    missing_evidence: summary.missing_evidence,
    covered_prefixes: summary.covered_prefixes,
    projection_schema_version: summary.projection_schema_version,
    retained_sources: summary.retained_sources,
  })
}

///|
/// Computes a collision-free, cross-platform, case-insensitive-safe storage
/// filename for an archive ID (`arc_<32-hex-sha256>.json`), avoiding Windows
/// reserved device names and lossy `:` -> `_` collisions.
pub fn archive_storage_file_name(archive_id : @app.WireArchiveId) -> String {
  let hex = @digest.sha256_hex(@utf8.encode(archive_id.to_string()))
  let prefix = hex.clamped_view(start=0, end=32).to_owned()
  "arc_\{prefix}.json"
}

///|
/// Verifies that `summary.summary_digest` matches the deterministic SHA-256
/// digest recomputed from `summary`'s immutable payload fields.
pub fn verify_archive_summary_digest(
  summary : @app.WireArchiveSummaryRecord,
) -> Result[Unit, String] {
  let computed = compute_archive_summary_digest_for_record(summary) catch {
    err =>
      return Err("Failed to compute archive summary digest: \{err.message()}")
  }
  if computed != summary.summary_digest {
    return Err(
      "Archive summary digest mismatch for '\{summary.archive_id.to_string()}': recorded \{summary.summary_digest.to_string()}, computed \{computed.to_string()}.",
    )
  }
  Ok(())
}

///|
/// Returns the scope-isolated `(LedgerLinkState, ReadOnlyArray[StoredLinkEvent])`
/// derived strictly from `sources` (`PrivateSources` uses local `g_links`;
/// `PublishedSources` uses only verified published `wf/links`).
pub fn fold_links_for_report_sources(
  sources : ReportSourceBundle,
) -> (LedgerLinkState, ReadOnlyArray[StoredLinkEvent]) {
  let folded = fold_report_sources(sources)
  (folded.links_state, folded.link_events)
}

///|
/// Computes the deterministic SHA-256 preview digest binding a retention
/// preview's subject, scope, detail class, eligibility, compaction decision,
/// and current covered stream prefixes for digest-bound confirmation.
fn compute_candidate_preview_digest(
  project : @app.ProjectId,
  scope : @app.WireReportScope,
  detail_class : @app.WireRetentionDetailClass,
  subject : @app.WireRetentionSubject,
  stage : @app.WireRetentionStage,
  eligibility : @app.WireRetentionEligibility,
  compaction : @app.WireCompactionEligibility,
  covered_prefixes : ArrayView[@app.WireStreamSourceProgress],
) -> @app.WirePreviewDigest raise @app.WorkflowLedgerWireError {
  // Exclude volatile `sealed_at` wall-clock timestamps from `preview_digest`
  // so a confirmation run seconds later against unchanged ledger state matches;
  // `summary_digest` already commits deterministically to every summary field.
  let elig_json = match eligibility {
    Eligible(proposed_summary~) =>
      Json::object({
        "Eligible": Json::object({
          "archive_id": proposed_summary.archive_id.to_json(),
          "summary_digest": proposed_summary.summary_digest.to_json(),
        }),
      })
    Blocked(blockers~) =>
      Json::object({
        "Blocked": Json::array(blockers.iter().map(b => b.to_json()).collect()),
      })
  }
  let payload = Json::object({
    "project": project.to_json(),
    "scope": scope.to_json(),
    "detail_class": detail_class.to_json(),
    "subject": subject.to_json(),
    "stage": stage.to_json(),
    "eligibility": elig_json,
    "compaction": compaction.to_json(),
    "covered_prefixes": Json::array(
      covered_prefixes.iter().map(p => p.to_json()).collect(),
    ),
  })
  let hex = @digest.sha256_hex(@utf8.encode(payload.stringify()))
  @app.WirePreviewDigest("sha256:" + hex)
}

///|
fn sanitize_archive_slug(raw : String) -> String {
  let out = StringBuilder()
  let mut count = 0
  for c in raw {
    if count >= 48 {
      break
    }
    if (c >= 'a' && c <= 'z') ||
      (c >= 'A' && c <= 'Z') ||
      (c >= '0' && c <= '9') ||
      c == '-' ||
      c == '_' {
      out.write_char(c)
    } else {
      out.write_char('-')
    }
    count += 1
  }
  let res = out.to_string()
  if res.is_empty() {
    "item"
  } else {
    res
  }
}

///|
fn make_deterministic_archive_id(
  subject : @app.WireRetentionSubject,
  covered_prefixes : ArrayView[@app.WireStreamSourceProgress],
) -> @app.WireArchiveId raise @app.WorkflowLedgerWireError {
  let prefix_json = Json::array(
    covered_prefixes.iter().map(p => p.to_json()).collect(),
  )
  let h = @digest.sha256_hex(
    @utf8.encode(subject.key() + "|" + prefix_json.stringify()),
  )
  let short_h = h.clamped_view(start=0, end=8).to_owned()
  let slug = match subject {
    Discovery(discovery_id~) =>
      "disc-" + sanitize_archive_slug(discovery_id.to_string())
    Effort(effort_id~) => "eff-" + sanitize_archive_slug(effort_id.to_string())
  }
  @app.WireArchiveId("arc-\{slug}-\{short_h}")
}

///|
fn collect_retained_sources_for_streams(
  relevant_pub_streams : ArrayView[String],
  published_branch : @app.WireJournalBranchName?,
  published_commit_id : @app.WireGitCommitId?,
  stream_progress : ArrayView[@app.WireStreamSourceProgress],
  retained_copy : @app.WireRetainedSourceLocator?,
) -> ReadOnlyArray[@app.WireRetainedSourceLocator] {
  let out : Array[@app.WireRetainedSourceLocator] = []
  if published_branch is Some(branch) && published_commit_id is Some(commit_id) {
    for sp in stream_progress {
      if sp is PublishedStream(stream_id~, version~, digest~) {
        if version.to_int64() > 0L &&
          relevant_pub_streams.contains(stream_id.to_string()) {
          out.push(
            GitJournal(branch~, commit_id~, stream_id~, version~, digest~),
          )
        }
      }
    }
  }
  if retained_copy is Some(loc) {
    out.push(loc)
  }
  ReadOnlyArray::from_array(out)
}

///|
/// Evaluates retention eligibility, blockers, and proposed verified archive
/// summaries for all discoveries and efforts (or `filter_subject`) without
/// mutating any state (`Independent retention` & `Verified archive`).
pub fn evaluate_retention_preview(
  sources : ReportSourceBundle,
  retention_state~ : LedgerRetentionState,
  policy~ : RetentionPolicyInput,
  scope~ : @app.WireReportScope,
  detail_class~ : @app.WireRetentionDetailClass,
  filter_subject~ : @app.WireRetentionSubject? = None,
  pending_batches~ : ArrayView[@journal.Batch] = [],
  published_branch~ : @app.WireJournalBranchName? = None,
  retained_copies~ : Map[String, @app.WireRetainedSourceLocator] = Map([]),
  tampered_archives~ : Map[String, String] = Map([]),
  evaluated_at~ : @app.UnixMillis,
) -> @app.WireRetentionPreviewView raise @app.WorkflowLedgerWireError {
  let folded = fold_report_sources(sources)
  let outcomes_rep = build_outcomes_report_from_folded(
    folded,
    filter_release=None,
    filter_effort=None,
    index_backend=PortableFold,
    verified_at=evaluated_at,
  )
  let (progress_items, _) = build_effort_progress_items(folded, None)
  let progress_by_eid : Map[String, @app.WireEffortProgressItem] = Map([])
  for item in progress_items {
    progress_by_eid[item.effort_id.to_string()] = item
  }
  let outcomes_by_eid : Map[String, @app.WireEffortOutcomeItem] = Map([])
  for item in outcomes_rep.efforts {
    outcomes_by_eid[item.effort_id.to_string()] = item
  }
  // Map discovery_id -> WorkflowLedgerState for quick lookup.
  let disc_map : Map[String, WorkflowLedgerState] = Map([])
  for pair in folded.discoveries {
    disc_map[pair.0.as_str()] = pair.1
  }
  // Collect committed published event IDs per published stream so unpublished
  // local shareable events are detected by identity membership (never fooled
  // by remote clones publishing more events on the same stream).
  let pub_event_ids : Map[String, Map[String, Unit]] = Map([])
  let pub_hist_opt : @journal.History? = match sources {
    PrivateSources(published_history~, ..) => published_history
    PublishedSources(published_history~, ..) => published_history
  }
  if pub_hist_opt is Some(hist) {
    for sid in hist.streams() {
      let id_set : Map[String, Unit] = Map([])
      for entry in hist.read(sid) {
        for ev in entry.batch.events {
          id_set[ev.id.as_string()] = ()
        }
      }
      pub_event_ids[sid.as_string()] = id_set
    }
  }
  let has_unpublished_discovery_fact = fn(
    disc_id : DiscoveryId,
    pub_sid : String,
  ) -> Int32 {
    let committed = pub_event_ids.get(pub_sid)
    let target_sid = published_discovery_stream_id(disc_id)
    let mut missing = 0
    for pair_ev in folded.discovery_events {
      if pair_ev.0 == disc_id {
        for sev in pair_ev.1 {
          if project_discovery_event_for_export(sev.event()) is Ok(payload) {
            let fid = payload.fact_id()
            let payload_bytes = encode_shareable_fact_bytes(payload)
            let eid_payload = export_event_id_for_payload(
              target_sid, fid, payload_bytes,
            ).as_string()
            let eid_legacy = export_event_id_for_fact(fid).as_string()
            let found = match committed {
              Some(set) => set.contains(eid_payload) || set.contains(eid_legacy)
              None => false
            }
            if !found {
              missing += 1
            }
          }
        }
      }
    }
    missing
  }
  let has_unpublished_link_fact = fn(pub_links_sid : String) -> Int32 {
    let committed = pub_event_ids.get(pub_links_sid)
    let target_sid = published_links_stream_id()
    let mut missing = 0
    for lev in folded.link_events {
      if project_link_event_for_export(lev.event()) is Ok(payload) {
        let fid = payload.fact_id()
        let payload_bytes = encode_shareable_fact_bytes(payload)
        let eid_payload = export_event_id_for_payload(
          target_sid, fid, payload_bytes,
        ).as_string()
        let eid_legacy = export_event_id_for_fact(fid).as_string()
        let found = match committed {
          Some(set) => set.contains(eid_payload) || set.contains(eid_legacy)
          None => false
        }
        if !found {
          missing += 1
        }
      }
    }
    missing
  }
  let candidates : Array[@app.WireRetentionCandidatePreview] = []

  // Helper to check policy scope/class/archive/compaction gates.
  let policy_archive_blockers = fn() -> Array[@app.WireRetentionBlocker] {
    let bs : Array[@app.WireRetentionBlocker] = []
    if !policy.configured {
      bs.push(
        NoPolicy(
          reason="No [workflow_ledger.retention] policy is configured; all local detail remains available.",
        ),
      )
      return bs
    }
    if !policy.allow_archive {
      bs.push(
        NoPolicy(
          reason="Configured [workflow_ledger.retention] policy does not allow archiving (allow_archive = false).",
        ),
      )
    }
    if !policy.allowed_scopes.contains(scope) {
      bs.push(
        NoPolicy(
          reason="Configured retention policy does not allow scope '\{scope.label()}'.",
        ),
      )
    }
    if !policy.allowed_detail_classes.contains(detail_class) {
      bs.push(
        NoPolicy(
          reason="Configured retention policy does not allow detail class '\{detail_class.label()}'.",
        ),
      )
    }
    bs
  }

  // --- 1. Evaluate Discoveries ---
  for pair in folded.discoveries {
    let (disc_id, dstate) = pair
    let wire_did = @app.WireDiscoveryId(disc_id.as_str())
    let subject : @app.WireRetentionSubject = Discovery(discovery_id=wire_did)
    if filter_subject is Some(fs) && fs != subject {
      continue
    }
    let base_stage = retention_state.stage_of(subject, scope~)
    let stage : @app.WireRetentionStage = if base_stage is Active &&
      dstate.lifecycle() is Withdrawn(..) {
      Completed
    } else {
      base_stage
    }
    let holds = retention_state.active_holds_for(subject)
    let completion = retention_state.completion_for(subject)
    let blockers = policy_archive_blockers()

    // Determine effective disposition & completion timestamp.
    let (effective_disp, completed_at_opt) : (
      @app.WireDisposition?,
      @app.UnixMillis?,
    ) = match completion {
      Some(c) => (Some(c.disposition), Some(c.completed_at))
      None =>
        match dstate.lifecycle() {
          Withdrawn(withdrawn_at~, ..) =>
            if policy.allow_withdrawn_without_delivery {
              (Some(Withdrawn), Some(withdrawn_at))
            } else {
              (Some(Withdrawn), None)
            }
          _ => (None, None)
        }
    }

    // Check Draft refinement unconditionally for non-Withdrawn discoveries so
    // an explicit completion record cannot bypass an open Draft revision.
    let is_withdrawn = effective_disp is Some(Withdrawn) ||
      dstate.lifecycle() is Withdrawn(..)
    if !is_withdrawn &&
      dstate.current_revision() is Some(cur) &&
      cur.status() is Draft {
      blockers.push(
        LinkedIntentInRefinement(
          discovery_id=wire_did,
          revision=@app.WireRevisionNumber(cur.revision().to_int()),
          reason="Discovery '\{disc_id.as_str()}' revision r\{cur.revision().to_int()} is still in Draft refinement.",
        ),
      )
    }

    // Check completion & minimum age.
    match (effective_disp, completed_at_opt) {
      (Some(Withdrawn), None) =>
        blockers.push(
          NoPolicy(
            reason="Retention policy requires explicit completion or allow_withdrawn_without_delivery = true for withdrawn discovery '\{disc_id.as_str()}'.",
          ),
        )
      (None, _) | (_, None) =>
        if !(dstate.current_revision() is Some(cur) && cur.status() is Draft) {
          blockers.push(
            NotCompleted(
              subject=subject.key(),
              reason="Discovery '\{disc_id.as_str()}' is still Active; record an explicit completion disposition or withdraw it before archiving.",
            ),
          )
        }
      (Some(_), Some(comp_ts)) => {
        let age = evaluated_at.to_int64() - comp_ts.to_int64()
        let safe_age = if age < 0L { 0L } else { age }
        if policy.min_completed_age_ms > 0L &&
          safe_age < policy.min_completed_age_ms {
          blockers.push(
            MinimumAgeNotMet(
              required_age_ms=policy.min_completed_age_ms,
              actual_age_ms=safe_age,
            ),
          )
        }
      }
    }

    // Check active holds.
    for h in holds {
      blockers.push(
        ActiveHold(
          hold_id=h.hold_id,
          reason="Retention hold '\{h.hold_id.to_string()}' is active: \{h.rationale.to_string()}",
        ),
      )
    }

    // Check unresolved conflicts and pending exports on this discovery's stream.
    let pub_sid = published_discovery_stream_id(disc_id).as_string()
    for c in folded.pending_conflicts {
      if c.proposal.stream.as_string() == pub_sid {
        blockers.push(
          UnresolvedConflict(
            stream=pub_sid,
            reason="Unresolved publication conflict on stream '\{pub_sid}' must be reconciled before archiving.",
          ),
        )
      }
    }
    for b in pending_batches {
      if b.stream.as_string() == pub_sid {
        let eid_opt = Some(@app.WireExportId(b.id.as_string())) catch {
          _ => None
        }
        blockers.push(
          PendingExport(
            stream=pub_sid,
            export_id=eid_opt,
            reason="Pending export batch '\{b.id.as_string()}' is queued on stream '\{pub_sid}'.",
          ),
        )
      }
    }
    // Check unpublished shareable events when a shared journal is configured.
    if published_branch is Some(_) && scope is Private {
      let missing_count = has_unpublished_discovery_fact(disc_id, pub_sid)
      if missing_count > 0 {
        blockers.push(
          PendingExport(
            stream=pub_sid,
            export_id=None,
            reason="Discovery '\{disc_id.as_str()}' has \{missing_count} unpublished shareable event(s) on '\{pub_sid}'.",
          ),
        )
      }
    }

    // Check unresolved evidence (discrepancies on this discovery's revisions).
    let disc_prefix = "discovery:\{disc_id.as_str()}@"
    for disc in folded.links_state.discrepancies() {
      let subj = disc.subject().display()
      if subj.has_prefix(disc_prefix) {
        blockers.push(
          UnresolvedEvidence(
            subject=subj,
            reason="Unresolved observation discrepancy on \{subj}: \{disc.reason()}",
          ),
        )
      }
    }

    // Build covered prefixes for this discovery (including links stream
    // watermark so pre-archive g_links corrections are not misclassified as late).
    let local_stream = discovery_stream_name(disc_id)
    let pub_links_sid = published_links_stream_id().as_string()
    let covered : Array[@app.WireStreamSourceProgress] = []
    for sp in folded.stream_progress {
      match sp {
        LocalStream(stream~, ..) if stream.to_string() == local_stream ||
          stream.to_string() == project_links_stream_name => covered.push(sp)
        PublishedStream(stream_id~, ..) if stream_id.to_string() == pub_sid ||
          stream_id.to_string() == pub_links_sid => covered.push(sp)
        _ => ()
      }
    }
    let existing_arc = retention_state.archive_for_subject(subject, scope~)
    let retained_copy : @app.WireRetainedSourceLocator? = match existing_arc {
      Some(existing) =>
        match retained_copies.get(existing.archive_id.to_string()) {
          Some(loc) => Some(loc)
          None => retained_copies.get(subject.key())
        }
      None => retained_copies.get(subject.key())
    }
    let retained_sources = collect_retained_sources_for_streams(
      [pub_sid],
      published_branch,
      folded.published_commit_id,
      folded.stream_progress[:],
      retained_copy,
    )

    // Evaluate compaction blockers independently (compaction requires stage == Archived).
    let comp_blockers : Array[@app.WireRetentionBlocker] = []
    for b in blockers {
      comp_blockers.push(b)
    }
    match stage {
      Archived => ()
      LocallyCompacted =>
        comp_blockers.push(
          NoPolicy(
            reason="Discovery '\{disc_id.as_str()}' is already LocallyCompacted.",
          ),
        )
      Active | Completed =>
        comp_blockers.push(
          NotCompleted(
            subject=subject.key(),
            reason="Discovery '\{disc_id.as_str()}' must be sealed into an Archived summary before local compaction.",
          ),
        )
    }
    if policy.configured && !policy.allow_local_compaction {
      comp_blockers.push(
        NoPolicy(
          reason="Configured [workflow_ledger.retention] policy does not allow local compaction (allow_local_compaction = false).",
        ),
      )
    }
    if detail_class is SummaryOnly {
      comp_blockers.push(
        NoPolicy(
          reason="Detail class 'SummaryOnly' seals a verified summary without compacting local detail.",
        ),
      )
    }
    if existing_arc is Some(ex) &&
      tampered_archives.get(ex.archive_id.to_string()) is Some(tamper_reason) {
      comp_blockers.push(RetainedSourceMismatch(reason=tamper_reason))
    } else if retained_sources.is_empty() {
      comp_blockers.push(
        NoRetainedSource(
          reason="No verified retained source exists outside the local eviction set for discovery '\{disc_id.as_str()}'; local detail stays intact.",
        ),
      )
    }
    if retention_state.marker_blocking_compaction(subject) is Some(marker) {
      comp_blockers.push(
        UnresolvedEvidence(
          subject=subject.key(),
          reason="Record \{marker.sequence()} of archived runs was set aside in repair '\{marker.marker().repair_id().as_str()}', so a retention hold may be missing. Record a new completion disposition or retention hold for '\{subject.key()}' before removing local data.",
        ),
      )
    }

    let wire_title = @app.WireDiscoveryTitle(
      match dstate.title() {
        Some(t) => t.as_str()
        None => disc_id.as_str()
      },
    )
    let wire_rationale = @app.WireRationale(
      match completion {
        Some(c) => c.rationale.to_string()
        None =>
          match dstate.lifecycle() {
            Withdrawn(rationale~, ..) => rationale.as_str()
            Deferred(rationale~, ..) => rationale.as_str()
            Active =>
              match dstate.rationale() {
                Some(r) => r.as_str()
                None => "Archived discovery"
              }
          }
      },
    )
    let eligibility : @app.WireRetentionEligibility = if blockers.is_empty() {
      let disp = effective_disp.unwrap_or(Withdrawn)
      let summary = build_discovery_archive_summary(
        project=folded.project,
        disc_id~,
        dstate~,
        scope~,
        disposition=disp,
        title=wire_title,
        rationale=wire_rationale,
        covered_prefixes=covered[:],
        retained_sources=retained_sources[:],
        existing_archive=existing_arc,
        sealed_at=evaluated_at,
      )
      Eligible(proposed_summary=summary)
    } else {
      Blocked(blockers=ReadOnlyArray::from_array(blockers))
    }
    let compaction : @app.WireCompactionEligibility = if comp_blockers.is_empty() {
      Eligible
    } else {
      Blocked(blockers=ReadOnlyArray::from_array(comp_blockers))
    }
    let preview_digest = compute_candidate_preview_digest(
      folded.project,
      scope,
      detail_class,
      subject,
      stage,
      eligibility,
      compaction,
      covered[:],
    )
    candidates.push({
      subject,
      title: wire_title,
      current_stage: stage,
      disposition: effective_disp,
      active_holds: holds,
      eligibility,
      compaction,
      preview_digest,
    })
  }

  // --- 2. Evaluate Efforts ---
  let sorted_efforts = folded.links_state.efforts().iter().collect()
  sorted_efforts.sort_by((a, b) => {
    a.effort_id().as_str().compare(b.effort_id().as_str())
  })
  for effort in sorted_efforts {
    let eid = effort.effort_id()
    let wire_eid = @app.WireEffortId(eid.as_str())
    let subject : @app.WireRetentionSubject = Effort(effort_id=wire_eid)
    if filter_subject is Some(fs) && fs != subject {
      continue
    }
    let stage = retention_state.stage_of(subject, scope~)
    let holds = retention_state.active_holds_for(subject)
    let completion = retention_state.completion_for(subject)
    let blockers = policy_archive_blockers()

    let effective_disp = completion.map(c => c.disposition)
    match completion {
      None =>
        blockers.push(
          NotCompleted(
            subject=subject.key(),
            reason="Effort '\{eid.as_str()}' is still Active; merges alone do not archive an effort — record an explicit completion disposition first.",
          ),
        )
      Some(c) => {
        let age = evaluated_at.to_int64() - c.completed_at.to_int64()
        let safe_age = if age < 0L { 0L } else { age }
        if policy.min_completed_age_ms > 0L &&
          safe_age < policy.min_completed_age_ms {
          blockers.push(
            MinimumAgeNotMet(
              required_age_ms=policy.min_completed_age_ms,
              actual_age_ms=safe_age,
            ),
          )
        }
      }
    }

    // Check open child efforts (`child --ContributesTo--> effort`).
    let prog_opt = progress_by_eid.get(eid.as_str())
    let pub_links_sid = published_links_stream_id().as_string()
    let relevant_pub : Array[String] = [pub_links_sid]
    let relevant_local : Array[String] = [project_links_stream_name]
    let delivered_disc_ids : Array[DiscoveryId] = []
    if prog_opt is Some(prog) {
      for child_eid in prog.contributing_efforts {
        let child_stage = retention_state.stage_of(
          Effort(effort_id=child_eid),
          scope~,
        )
        if child_stage is Active {
          blockers.push(
            OpenChildEffort(
              effort_id=child_eid,
              reason="Contributing child effort '\{child_eid.to_string()}' is still Active.",
            ),
          )
        }
      }
      // Check linked delivered intent revisions that remain in Draft
      // refinement (`ARC-1`: a closed campaign delivering Ready r3 is NOT
      // blocked by a later Draft r4 opened for follow-up work, whereas a
      // delivered revision still in Draft IS blocked).
      for dr in prog.delivered_revisions {
        let d_res : DiscoveryId? = Some(
          DiscoveryId(dr.discovery_id.to_string()),
        ) catch {
          _ => None
        }
        if d_res is Some(did) {
          if !delivered_disc_ids.contains(did) {
            delivered_disc_ids.push(did)
          }
          let ps = published_discovery_stream_id(did).as_string()
          if !relevant_pub.contains(ps) {
            relevant_pub.push(ps)
          }
          let ls = discovery_stream_name(did)
          if !relevant_local.contains(ls) {
            relevant_local.push(ls)
          }
        }
        if disc_map.get(dr.discovery_id.to_string()) is Some(ds) {
          for rev in ds.revisions() {
            if rev.revision().to_int() == dr.revision.to_int() &&
              rev.status() is Draft {
              blockers.push(
                LinkedIntentInRefinement(
                  discovery_id=dr.discovery_id,
                  revision=dr.revision,
                  reason="Linked revision \{dr.discovery_id.to_string()}@r\{dr.revision.to_int()} is still in Draft refinement.",
                ),
              )
            }
          }
        }
      }
      // Check unresolved discrepancies & non-terminal/unknown/failed run outcomes.
      for disc in prog.discrepancies {
        blockers.push(
          UnresolvedEvidence(
            subject=disc.subject.display(),
            reason="Unresolved observation discrepancy on \{disc.subject.display()}: \{disc.reason}",
          ),
        )
      }
      for run_id in prog.distinct_runs {
        let run_outcomes = folded.links_state.outcomes_for_run(run_id)
        if run_outcomes.is_empty() {
          blockers.push(
            UnresolvedEvidence(
              subject="run:\{run_id.to_string()}",
              reason="Linked live run '\{run_id.to_string()}' has no recorded terminal outcome yet.",
            ),
          )
        } else {
          match run_outcomes[run_outcomes.length() - 1] {
            Failed =>
              blockers.push(
                UnresolvedEvidence(
                  subject="run:\{run_id.to_string()}",
                  reason="Linked live run '\{run_id.to_string()}' last outcome is Failed.",
                ),
              )
            Running =>
              blockers.push(
                UnresolvedEvidence(
                  subject="run:\{run_id.to_string()}",
                  reason="Linked live run '\{run_id.to_string()}' is still Running.",
                ),
              )
            Unknown =>
              blockers.push(
                UnresolvedEvidence(
                  subject="run:\{run_id.to_string()}",
                  reason="Linked live run '\{run_id.to_string()}' has Unknown outcome.",
                ),
              )
            Succeeded | Cancelled => ()
          }
        }
      }
    }

    // Check active holds.
    for h in holds {
      blockers.push(
        ActiveHold(
          hold_id=h.hold_id,
          reason="Retention hold '\{h.hold_id.to_string()}' is active: \{h.rationale.to_string()}",
        ),
      )
    }

    // Check unresolved conflicts, pending exports, and unpublished shareable
    // events across ALL relevant published streams (`wf/links` AND delivered
    // discovery streams `wf/d/<disc_id>`).
    for c in folded.pending_conflicts {
      let c_sid = c.proposal.stream.as_string()
      if relevant_pub.contains(c_sid) {
        blockers.push(
          UnresolvedConflict(
            stream=c_sid,
            reason="Unresolved publication conflict on '\{c_sid}' must be reconciled before archiving effort '\{eid.as_str()}'.",
          ),
        )
      }
    }
    for b in pending_batches {
      let b_sid = b.stream.as_string()
      if relevant_pub.contains(b_sid) {
        let eid_opt = Some(@app.WireExportId(b.id.as_string())) catch {
          _ => None
        }
        blockers.push(
          PendingExport(
            stream=b_sid,
            export_id=eid_opt,
            reason="Pending export batch '\{b.id.as_string()}' is queued on '\{b_sid}'.",
          ),
        )
      }
    }
    if published_branch is Some(_) && scope is Private {
      let missing_links = has_unpublished_link_fact(pub_links_sid)
      if missing_links > 0 {
        blockers.push(
          PendingExport(
            stream=pub_links_sid,
            export_id=None,
            reason="Project links stream has \{missing_links} unpublished shareable event(s) on '\{pub_links_sid}'.",
          ),
        )
      }
      for did in delivered_disc_ids {
        let d_pub_sid = published_discovery_stream_id(did).as_string()
        let missing_d = has_unpublished_discovery_fact(did, d_pub_sid)
        if missing_d > 0 {
          blockers.push(
            PendingExport(
              stream=d_pub_sid,
              export_id=None,
              reason="Delivered discovery '\{did.as_str()}' has \{missing_d} unpublished shareable event(s) on '\{d_pub_sid}'.",
            ),
          )
        }
      }
    }

    let covered : Array[@app.WireStreamSourceProgress] = []
    for sp in folded.stream_progress {
      match sp {
        LocalStream(stream~, ..) if relevant_local.contains(stream.to_string()) =>
          covered.push(sp)
        PublishedStream(stream_id~, ..) if relevant_pub.contains(
            stream_id.to_string(),
          ) => covered.push(sp)
        _ => ()
      }
    }
    let existing_arc = retention_state.archive_for_subject(subject, scope~)
    let retained_copy : @app.WireRetainedSourceLocator? = match existing_arc {
      Some(existing) =>
        match retained_copies.get(existing.archive_id.to_string()) {
          Some(loc) => Some(loc)
          None => retained_copies.get(subject.key())
        }
      None => retained_copies.get(subject.key())
    }
    let retained_sources = collect_retained_sources_for_streams(
      relevant_pub[:],
      published_branch,
      folded.published_commit_id,
      folded.stream_progress[:],
      retained_copy,
    )

    let comp_blockers : Array[@app.WireRetentionBlocker] = []
    for b in blockers {
      comp_blockers.push(b)
    }
    match stage {
      Archived => ()
      LocallyCompacted =>
        comp_blockers.push(
          NoPolicy(
            reason="Effort '\{eid.as_str()}' is already LocallyCompacted.",
          ),
        )
      Active | Completed =>
        comp_blockers.push(
          NotCompleted(
            subject=subject.key(),
            reason="Effort '\{eid.as_str()}' must be sealed into an Archived summary before local compaction.",
          ),
        )
    }
    if policy.configured && !policy.allow_local_compaction {
      comp_blockers.push(
        NoPolicy(
          reason="Configured [workflow_ledger.retention] policy does not allow local compaction (allow_local_compaction = false).",
        ),
      )
    }
    if detail_class is SummaryOnly {
      comp_blockers.push(
        NoPolicy(
          reason="Detail class 'SummaryOnly' seals a verified summary without compacting local detail.",
        ),
      )
    }
    if existing_arc is Some(ex) &&
      tampered_archives.get(ex.archive_id.to_string()) is Some(tamper_reason) {
      comp_blockers.push(RetainedSourceMismatch(reason=tamper_reason))
    } else if retained_sources.is_empty() {
      comp_blockers.push(
        NoRetainedSource(
          reason="No verified retained source exists outside the local eviction set for effort '\{eid.as_str()}'; local detail stays intact.",
        ),
      )
    }
    if retention_state.marker_blocking_compaction(subject) is Some(marker) {
      comp_blockers.push(
        UnresolvedEvidence(
          subject=subject.key(),
          reason="Record \{marker.sequence()} of archived runs was set aside in repair '\{marker.marker().repair_id().as_str()}', so a retention hold may be missing. Record a new completion disposition or retention hold for '\{subject.key()}' before removing local data.",
        ),
      )
    }

    let wire_title = @app.WireDiscoveryTitle(effort.title().as_str())
    let wire_rationale = @app.WireRationale(
      match completion {
        Some(c) => c.rationale.to_string()
        None => effort.provenance().rationale().as_str()
      },
    )
    let eligibility : @app.WireRetentionEligibility = if blockers.is_empty() {
      let disp = effective_disp.unwrap_or(Delivered)
      let summary = build_effort_archive_summary({
        folded,
        effort,
        prog_opt,
        outcome_opt: outcomes_by_eid.get(eid.as_str()),
        outcomes_rep,
        disc_map,
        scope,
        disposition: disp,
        title: wire_title,
        rationale: wire_rationale,
        covered_prefixes: ReadOnlyArray::from_array(covered),
        retained_sources: ReadOnlyArray::from_array(retained_sources),
        existing_archive: existing_arc,
        sealed_at: evaluated_at,
      })
      Eligible(proposed_summary=summary)
    } else {
      Blocked(blockers=ReadOnlyArray::from_array(blockers))
    }
    let compaction : @app.WireCompactionEligibility = if comp_blockers.is_empty() {
      Eligible
    } else {
      Blocked(blockers=ReadOnlyArray::from_array(comp_blockers))
    }
    let preview_digest = compute_candidate_preview_digest(
      folded.project,
      scope,
      detail_class,
      subject,
      stage,
      eligibility,
      compaction,
      covered[:],
    )
    candidates.push({
      subject,
      title: wire_title,
      current_stage: stage,
      disposition: effective_disp,
      active_holds: holds,
      eligibility,
      compaction,
      preview_digest,
    })
  }

  candidates.sort_by((a, b) => a.subject.key().compare(b.subject.key()))
  {
    project: folded.project,
    scope,
    detail_class,
    policy_configured: policy.configured,
    candidates: ReadOnlyArray::from_array(candidates),
    evaluated_at,
  }
}

///|
fn build_discovery_archive_summary(
  project~ : @app.ProjectId,
  disc_id~ : DiscoveryId,
  dstate~ : WorkflowLedgerState,
  scope~ : @app.WireReportScope,
  disposition~ : @app.WireDisposition,
  title~ : @app.WireDiscoveryTitle,
  rationale~ : @app.WireRationale,
  covered_prefixes~ : ArrayView[@app.WireStreamSourceProgress],
  retained_sources~ : ArrayView[@app.WireRetainedSourceLocator],
  existing_archive~ : @app.WireArchiveSummaryRecord?,
  sealed_at~ : @app.UnixMillis,
) -> @app.WireArchiveSummaryRecord raise @app.WorkflowLedgerWireError {
  if existing_archive is Some(ex) {
    return ex
  }
  let wire_did = @app.WireDiscoveryId(disc_id.as_str())
  let subject : @app.WireRetentionSubject = Discovery(discovery_id=wire_did)
  let source_refs : Array[@app.WireSourceRef] = []
  if dstate.source_ref() is Some(sr) {
    source_refs.push(@app.WireSourceRef(sr.as_str()))
  }
  let rev_links : Array[@app.WireDiscoveryRevisionRef] = []
  for r in dstate.revisions() {
    let wsr = @app.WireSourceRef(r.source_ref().as_str())
    if !source_refs.contains(wsr) {
      source_refs.push(wsr)
    }
    rev_links.push({
      project,
      discovery_id: wire_did,
      revision: @app.WireRevisionNumber(r.revision().to_int()),
    })
  }
  let wf_digests : Array[@app.WorkflowDigest] = []
  let ev_refs : Array[@app.WireEvidenceRef] = []
  for h in dstate.handoffs() {
    if !wf_digests.contains(h.workflow_digest()) {
      wf_digests.push(h.workflow_digest())
    }
    for er in h.evidence_refs() {
      let wer = @app.WireEvidenceRef(er.as_str())
      if !ev_refs.contains(wer) {
        ev_refs.push(wer)
      }
    }
  }
  let fact_ids : Array[@app.WireFactId] = []
  for d in dstate.decisions() {
    fact_ids.push(@app.WireFactId(d.fact_id().as_str()))
  }
  let archive_id = make_deterministic_archive_id(subject, covered_prefixes)
  let source_refs_ro = ReadOnlyArray::from_array(source_refs)
  let rev_links_ro = ReadOnlyArray::from_array(rev_links)
  let wf_digests_ro = ReadOnlyArray::from_array(wf_digests)
  let ev_refs_ro = ReadOnlyArray::from_array(ev_refs)
  let fact_ids_ro = ReadOnlyArray::from_array(fact_ids)
  let covered_ro = ReadOnlyArray::from_array(covered_prefixes.iter().collect())
  let retained_ro = ReadOnlyArray::from_array(retained_sources.iter().collect())
  let summary_digest = compute_archive_summary_digest({
    archive_id,
    project,
    subject,
    scope,
    disposition,
    title,
    rationale,
    source_refs: source_refs_ro,
    revision_links: rev_links_ro,
    workflow_digests: wf_digests_ro,
    evidence_refs: ev_refs_ro,
    decision_fact_ids: fact_ids_ro,
    distinct_pull_requests: [],
    distinct_runs: [],
    distinct_work_items: [],
    distinct_releases: [],
    outcomes: [],
    missing_evidence: [],
    covered_prefixes: covered_ro,
    projection_schema_version: workflow_ledger_report_schema_version,
    retained_sources: retained_ro,
  })
  {
    archive_schema_version: workflow_ledger_archive_schema_version,
    archive_id,
    project,
    subject,
    scope,
    stage: Archived,
    disposition,
    title,
    rationale,
    source_refs: source_refs_ro,
    revision_links: rev_links_ro,
    workflow_digests: wf_digests_ro,
    evidence_refs: ev_refs_ro,
    decision_fact_ids: fact_ids_ro,
    distinct_pull_requests: [],
    distinct_runs: [],
    distinct_work_items: [],
    distinct_releases: [],
    outcomes: [],
    missing_evidence: [],
    distinct_work_count: 0,
    distinct_artifact_count: 0,
    covered_prefixes: covered_ro,
    projection_schema_version: workflow_ledger_report_schema_version,
    retained_sources: retained_ro,
    summary_digest,
    sealed_at,
  }
}

///|
priv struct EffortArchiveBuildInput {
  folded : FoldedReportInput
  effort : EffortRecord
  prog_opt : @app.WireEffortProgressItem?
  outcome_opt : @app.WireEffortOutcomeItem?
  outcomes_rep : @app.WireOutcomeReportView
  disc_map : Map[String, WorkflowLedgerState]
  scope : @app.WireReportScope
  disposition : @app.WireDisposition
  title : @app.WireDiscoveryTitle
  rationale : @app.WireRationale
  covered_prefixes : ReadOnlyArray[@app.WireStreamSourceProgress]
  retained_sources : ReadOnlyArray[@app.WireRetainedSourceLocator]
  existing_archive : @app.WireArchiveSummaryRecord?
  sealed_at : @app.UnixMillis
}

///|
fn build_effort_archive_summary(
  input : EffortArchiveBuildInput,
) -> @app.WireArchiveSummaryRecord raise @app.WorkflowLedgerWireError {
  if input.existing_archive is Some(ex) {
    return ex
  }
  let folded = input.folded
  let effort = input.effort
  let prog_opt = input.prog_opt
  let outcome_opt = input.outcome_opt
  let outcomes_rep = input.outcomes_rep
  let disc_map = input.disc_map
  let scope = input.scope
  let disposition = input.disposition
  let title = input.title
  let rationale = input.rationale
  let covered_prefixes = input.covered_prefixes
  let retained_sources = input.retained_sources
  let sealed_at = input.sealed_at
  let project = folded.project
  let wire_eid = @app.WireEffortId(effort.effort_id().as_str())
  let subject : @app.WireRetentionSubject = Effort(effort_id=wire_eid)
  let source_refs : Array[@app.WireSourceRef] = []
  let rev_links : Array[@app.WireDiscoveryRevisionRef] = []
  let wf_digests : Array[@app.WorkflowDigest] = []
  let ev_refs : Array[@app.WireEvidenceRef] = []
  let fact_ids : Array[@app.WireFactId] = [
    @app.WireFactId(effort.fact_id().as_str()),
  ]
  let prs : Array[@app.WirePullRequestRef] = []
  let runs : Array[@app.WireLiveRunRef] = []
  let work_items : Array[@app.WireWorkItemKey] = []
  let releases : Array[@app.WireReleaseRef] = []
  let outcomes : Array[@app.WireOutcomeAssessmentItem] = []
  let missing_evidence : Array[String] = []

  if prog_opt is Some(prog) {
    for pr_item in prog.distinct_prs {
      prs.push(pr_item.pr)
    }
    for run_id in prog.distinct_runs {
      runs.push({ project, run_id, })
    }
    for wi in prog.distinct_work_items {
      work_items.push(wi)
    }
    for dr in prog.delivered_revisions {
      let dr_ref : @app.WireDiscoveryRevisionRef = {
        project,
        discovery_id: dr.discovery_id,
        revision: dr.revision,
      }
      rev_links.push(dr_ref)
      // Pull source refs, workflow digests, evidence refs, and handoff facts from the delivered discovery revision.
      if disc_map.get(dr.discovery_id.to_string()) is Some(ds) {
        for r in ds.revisions() {
          if r.revision().to_int() == dr.revision.to_int() {
            let wsr = @app.WireSourceRef(r.source_ref().as_str())
            if !source_refs.contains(wsr) {
              source_refs.push(wsr)
            }
          }
        }
        for h in ds.handoffs() {
          if h.revision().to_int() == dr.revision.to_int() {
            if !wf_digests.contains(h.workflow_digest()) {
              wf_digests.push(h.workflow_digest())
            }
            for er in h.evidence_refs() {
              let wer = @app.WireEvidenceRef(er.as_str())
              if !ev_refs.contains(wer) {
                ev_refs.push(wer)
              }
            }
            let hfid = @app.WireFactId(h.fact_id().as_str())
            if !fact_ids.contains(hfid) {
              fact_ids.push(hfid)
            }
          }
        }
      }
      // Match releases delivering this revision.
      for rel_item in outcomes_rep.releases {
        if rel_item.delivered_revision == Some(dr_ref) {
          if !releases.contains(rel_item.release) {
            releases.push(rel_item.release)
          }
          for a in rel_item.assessments {
            if !outcomes.contains(a) {
              outcomes.push(a)
            }
          }
          for m in rel_item.missing_evidence {
            if !missing_evidence.contains(m) {
              missing_evidence.push(m)
            }
          }
        }
      }
    }
  }
  if outcome_opt is Some(eo) {
    for a in eo.assessments {
      if !outcomes.contains(a) {
        outcomes.push(a)
      }
    }
    for m in eo.missing_evidence {
      if !missing_evidence.contains(m) {
        missing_evidence.push(m)
      }
    }
  }
  // Collect ONLY link, observation, and pre-archive correction fact IDs scoped
  // strictly to this effort's reachable entities (zero cross-effort pollution,
  // and captures LinkAdded/LinkRemoved + pre-archive FactCorrected chains).
  let scoped_entity_keys : Map[String, Unit] = Map([])
  scoped_entity_keys[effort.effort_id().as_str()] = ()
  scoped_entity_keys["effort:\{effort.effort_id().as_str()}"] = ()
  if prog_opt is Some(prog) {
    for child in prog.contributing_efforts {
      scoped_entity_keys[child.to_string()] = ()
      scoped_entity_keys["effort:\{child.to_string()}"] = ()
    }
  }
  let scoped_pr_keys : Map[String, Unit] = Map([])
  for p in prs {
    scoped_pr_keys["\{p.forge.to_string()}/\{p.repository.to_string()}#\{p.number.to_int()}"] = ()
  }
  let scoped_run_keys : Map[String, Unit] = Map([])
  for r in runs {
    scoped_run_keys[r.run_id.to_string()] = ()
  }
  let scoped_work_keys : Map[String, Unit] = Map([])
  for w in work_items {
    scoped_work_keys[w.to_string()] = ()
  }
  let scoped_rel_keys : Map[String, Unit] = Map([])
  for rel in releases {
    scoped_rel_keys["\{rel.forge.to_string()}/\{rel.repository.to_string()}@\{rel.tag.to_string()}"] = ()
  }
  let scoped_rev_keys : Map[String, Unit] = Map([])
  for rv in rev_links {
    scoped_rev_keys["\{rv.discovery_id.to_string()}@r\{rv.revision.to_int()}"] = ()
  }
  let entity_in_scope = fn(ent : LedgerEntityRef) -> Bool {
    match ent {
      Effort(effort_id~, ..) => scoped_entity_keys.contains(effort_id.as_str())
      PullRequest(forge~, repository~, number~, ..) =>
        scoped_pr_keys.contains(
          "\{forge.as_str()}/\{repository.as_str()}#\{number.to_int()}",
        )
      LiveRun(run_id~, ..) => scoped_run_keys.contains(run_id.to_string())
      Release(forge~, repository~, tag~, ..) =>
        scoped_rel_keys.contains(
          "\{forge.as_str()}/\{repository.as_str()}@\{tag.as_str()}",
        )
      DiscoveryRevision(discovery_id~, revision~, ..) =>
        scoped_rev_keys.contains(
          "\{discovery_id.as_str()}@r\{revision.to_int()}",
        )
      WorkItem(work_item_id~, ..) =>
        scoped_work_keys.contains(work_item_id.as_str())
      // A link to a milestone is in scope through its work.
      Artifact(..) | Milestone(..) => false
    }
  }
  let fact_id_set : Map[String, Unit] = Map([])
  for f in fact_ids {
    fact_id_set[f.to_string()] = ()
  }
  let push_scoped_fid = fn(fid : FactId) raise @app.WorkflowLedgerWireError {
    let s = fid.as_str()
    if !fact_id_set.contains(s) {
      fact_id_set[s] = ()
      fact_ids.push(@app.WireFactId(s))
    }
  }
  // 1. Add LinkAdded / LinkRemoved fact IDs touching this effort's entities.
  //    A published removal can come before its link, so the first pass finds
  //    the links.
  let scoped_link_ids : Map[String, Unit] = Map([])
  for sev in folded.link_events {
    if sev.event() is LinkAdded(link_id~, from_ref~, to_ref~, ..) &&
      (entity_in_scope(from_ref) || entity_in_scope(to_ref)) {
      scoped_link_ids[link_id.as_str()] = ()
    }
  }
  for sev in folded.link_events {
    match sev.event() {
      LinkAdded(fact_id~, from_ref~, to_ref~, ..) =>
        if entity_in_scope(from_ref) || entity_in_scope(to_ref) {
          push_scoped_fid(fact_id)
        }
      LinkRemoved(fact_id~, link_id~, ..) =>
        if scoped_link_ids.contains(link_id.as_str()) {
          push_scoped_fid(fact_id)
        }
      _ => ()
    }
  }
  // 2. Add ObservationRecorded fact IDs scoped to this effort's entities.
  for obs in folded.links_state.observations() {
    let in_scope = match obs.observation() {
      PullRequestStateObserved(pr~, ..) =>
        scoped_pr_keys.contains(
          "\{pr.forge().as_str()}/\{pr.repository().as_str()}#\{pr.number().to_int()}",
        )
      RunOutcomeObserved(run~, ..) =>
        scoped_run_keys.contains(run.run_id().to_string())
      ReleasePublished(release~, delivered_revision~) =>
        scoped_rel_keys.contains(
          "\{release.forge().as_str()}/\{release.repository().as_str()}@\{release.tag().as_str()}",
        ) ||
        (match delivered_revision {
          Some(dr) =>
            scoped_rev_keys.contains(
              "\{dr.discovery_id().as_str()}@r\{dr.revision().to_int()}",
            )
          None => false
        })
      OutcomeAssessed(subject~, ..) => entity_in_scope(subject)
      ReleaseFeedbackRecorded(release~, origin_discovery~, origin_revision~, ..) =>
        scoped_rel_keys.contains(
          "\{release.forge().as_str()}/\{release.repository().as_str()}@\{release.tag().as_str()}",
        ) ||
        scoped_rev_keys.contains(
          "\{origin_discovery.as_str()}@r\{origin_revision.to_int()}",
        )
    }
    if in_scope {
      push_scoped_fid(obs.fact_id())
    }
  }
  // 3. Include pre-archive FactCorrected fact IDs targeting any scoped fact ID
  //    so post-archive chained corrections onto pre-archive corrections match.
  for sev in folded.link_events {
    if sev.event() is FactCorrected(fact_id~, corrects_fact~, ..) {
      if fact_id_set.contains(corrects_fact.as_str()) {
        push_scoped_fid(fact_id)
      }
    }
  }

  let archive_id = make_deterministic_archive_id(subject, covered_prefixes[:])
  let source_refs_ro = ReadOnlyArray::from_array(source_refs)
  let rev_links_ro = ReadOnlyArray::from_array(rev_links)
  let wf_digests_ro = ReadOnlyArray::from_array(wf_digests)
  let ev_refs_ro = ReadOnlyArray::from_array(ev_refs)
  let fact_ids_ro = ReadOnlyArray::from_array(fact_ids)
  let prs_ro = ReadOnlyArray::from_array(prs)
  let runs_ro = ReadOnlyArray::from_array(runs)
  let work_items_ro = ReadOnlyArray::from_array(work_items)
  let releases_ro = ReadOnlyArray::from_array(releases)
  let outcomes_ro = ReadOnlyArray::from_array(outcomes)
  let missing_evidence_ro = ReadOnlyArray::from_array(missing_evidence)
  let summary_digest = compute_archive_summary_digest({
    archive_id,
    project,
    subject,
    scope,
    disposition,
    title,
    rationale,
    source_refs: source_refs_ro,
    revision_links: rev_links_ro,
    workflow_digests: wf_digests_ro,
    evidence_refs: ev_refs_ro,
    decision_fact_ids: fact_ids_ro,
    distinct_pull_requests: prs_ro,
    distinct_runs: runs_ro,
    distinct_work_items: work_items_ro,
    distinct_releases: releases_ro,
    outcomes: outcomes_ro,
    missing_evidence: missing_evidence_ro,
    covered_prefixes,
    projection_schema_version: workflow_ledger_report_schema_version,
    retained_sources,
  })
  {
    archive_schema_version: workflow_ledger_archive_schema_version,
    archive_id,
    project,
    subject,
    scope,
    stage: Archived,
    disposition,
    title,
    rationale,
    source_refs: source_refs_ro,
    revision_links: rev_links_ro,
    workflow_digests: wf_digests_ro,
    evidence_refs: ev_refs_ro,
    decision_fact_ids: fact_ids_ro,
    distinct_pull_requests: prs_ro,
    distinct_runs: runs_ro,
    distinct_work_items: work_items_ro,
    distinct_releases: releases_ro,
    outcomes: outcomes_ro,
    missing_evidence: missing_evidence_ro,
    distinct_work_count: work_items_ro.length(),
    distinct_artifact_count: prs_ro.length() + releases_ro.length(),
    covered_prefixes,
    projection_schema_version: workflow_ledger_report_schema_version,
    retained_sources,
    summary_digest,
    sealed_at,
  }
}

///|
/// Collects late corrections arriving strictly after `summary.covered_prefixes`
/// so the historical sealed summary stays immutable and each late correction
/// is overlaid **once** (`Scenario: Late observation`). Never compares local
/// sequences against published versions (`IDX-1` clock isolation).
pub fn collect_late_corrections_for_summary(
  summary : @app.WireArchiveSummaryRecord,
  link_events : ArrayView[StoredLinkEvent],
) -> ReadOnlyArray[@app.WireLateCorrectionOverlay] raise @app.WorkflowLedgerWireError {
  // Match watermark strictly to the stream clock of `summary.scope` — NEVER
  // compare `LocalStream.sequence` with `PublishedStream.version`.
  let mut sealed_links_seq = 0L
  let stream_key_str = match summary.scope {
    Private => project_links_stream_name
    Published => published_links_stream_id().as_string()
  }
  for sp in summary.covered_prefixes {
    match (summary.scope, sp) {
      (Private, LocalStream(stream~, sequence~)) if stream.to_string() ==
        project_links_stream_name => sealed_links_seq = sequence.to_int64()
      (Published, PublishedStream(stream_id~, version~, ..)) if stream_id.to_string() ==
        published_links_stream_id().as_string() =>
        sealed_links_seq = version.to_int64()
      _ => ()
    }
  }
  let wire_stream_key = @app.WireStreamKey(stream_key_str)
  let covered_fact_ids : Map[String, Unit] = Map([])
  for fid in summary.decision_fact_ids {
    covered_fact_ids[fid.to_string()] = ()
  }
  let seen_late : Map[String, Unit] = Map([])
  let overlays : Array[@app.WireLateCorrectionOverlay] = []
  for sev in link_events {
    if sev.sequence() <= sealed_links_seq {
      continue
    }
    if sev.event()
      is FactCorrected(fact_id~, corrects_fact~, resolution~, provenance~) {
      let target_str = corrects_fact.as_str()
      let late_str = fact_id.as_str()
      if (
          covered_fact_ids.contains(target_str) ||
          seen_late.contains(target_str)
        ) &&
        !seen_late.contains(late_str) {
        seen_late[late_str] = ()
        overlays.push({
          fact_id: @app.WireFactId(late_str),
          corrects_fact: @app.WireFactId(target_str),
          stream_key: wire_stream_key,
          sequence: @app.WireStreamPosition(sev.sequence()),
          resolution: wire_correction_resolution_of(resolution),
          rationale: @app.WireRationale(provenance.rationale().as_str()),
          recorded_at: provenance.observed_at(),
        })
      }
    }
  }
  ReadOnlyArray::from_array(overlays)
}

///|
fn wire_correction_resolution_of(
  res : CorrectionResolution,
) -> @app.WireCorrectionResolution raise @app.WorkflowLedgerWireError {
  match res {
    Superseded => Superseded
    Retracted => Retracted
    Disputed(authoritative_fact~) =>
      Disputed(
        authoritative_fact=match authoritative_fact {
          Some(f) => Some(@app.WireFactId(f.as_str()))
          None => None
        },
      )
  }
}

///|
/// Collects execution-attempt detail records associated with `summary` from
/// the current links stream (`Missing detail` / restoration payload).
pub fn collect_attempts_for_summary(
  summary : @app.WireArchiveSummaryRecord,
  links_state : LedgerLinkState,
) -> ReadOnlyArray[@app.WireArchivedAttemptDetail] raise @app.WorkflowLedgerWireError {
  let run_ids : Map[String, Unit] = Map([])
  for r in summary.distinct_runs {
    run_ids[r.run_id.to_string()] = ()
  }
  let out : Array[@app.WireArchivedAttemptDetail] = []
  for obs in links_state.observations() {
    if obs.observation() is RunOutcomeObserved(run~, outcome~) {
      if run_ids.contains(run.run_id().to_string()) {
        out.push({
          run: { project: run.project(), run_id: run.run_id(), },
          outcome: match outcome {
            Running => Running
            Succeeded => Succeeded
            Failed => Failed
            Cancelled => Cancelled
            Unknown => Unknown
          },
          recorded_at: obs.provenance().observed_at(),
          source_revision: @app.WireSourceRevision(
            obs.provenance().source_revision().as_str(),
          ),
          rationale: @app.WireRationale(obs.provenance().rationale().as_str()),
        })
      }
    }
  }
  ReadOnlyArray::from_array(out)
}

///|
/// Verifies exact equivalence between pre-compaction and trial-rebuild reports
/// across all four supported report views before local eviction is allowed
/// (`Retention limits -> Unrecoverable input`).
pub fn verify_compaction_trial_rebuild(
  pre~ : MaterializedReportBundle,
  trial~ : MaterializedReportBundle,
  summary~ : @app.WireArchiveSummaryRecord,
) -> Result[Unit, (String, String)] {
  if pre.handoffs != trial.handoffs {
    return Err(
      (
        "handoffs", "trial rebuild handoffs report diverged from pre-compaction report",
      ),
    )
  }
  if pre.progress != trial.progress {
    return Err(
      (
        "progress", "trial rebuild progress report diverged from pre-compaction report (distinct counts or paths changed)",
      ),
    )
  }
  if pre.outcomes != trial.outcomes {
    return Err(
      (
        "outcomes", "trial rebuild outcomes report diverged from pre-compaction report",
      ),
    )
  }
  if pre.history != trial.history {
    return Err(
      (
        "history", "trial rebuild history report diverged from pre-compaction report",
      ),
    )
  }
  // Verify summary distinct counts still agree with the trial progress item
  // when archiving an Effort.
  if summary.subject is Effort(effort_id~) {
    match
      trial.progress.efforts.iter().find_first(e => e.effort_id == effort_id) {
      Some(item) => {
        if item.distinct_pr_count != summary.distinct_pull_requests.length() {
          return Err(
            (
              "progress",
              "sealed summary PR count (\{summary.distinct_pull_requests.length()}) disagrees with trial rebuild (\{item.distinct_pr_count})",
            ),
          )
        }
        if item.distinct_run_count != summary.distinct_runs.length() {
          return Err(
            (
              "progress",
              "sealed summary run count (\{summary.distinct_runs.length()}) disagrees with trial rebuild (\{item.distinct_run_count})",
            ),
          )
        }
        if item.distinct_work_count != summary.distinct_work_count ||
          summary.distinct_work_count != summary.distinct_work_items.length() {
          return Err(
            (
              "progress",
              "sealed summary work count (\{summary.distinct_work_count}) disagrees with trial rebuild (\{item.distinct_work_count})",
            ),
          )
        }
      }
      None =>
        return Err(
          (
            "progress",
            "archived effort '\{effort_id.to_string()}' missing from trial rebuild progress report",
          ),
        )
    }
  }
  Ok(())
}

///|
/// Computes a canonical `sha256:<64 hex>` digest for raw retained-snapshot bytes.
pub fn compute_bytes_sha256_digest(
  bytes : Bytes,
) -> @app.WirePreviewDigest raise @app.WorkflowLedgerWireError {
  @app.WirePreviewDigest("sha256:" + @digest.sha256_hex(bytes))
}

///|
/// Builds the canonical `WireCompactionScopeReport` (`Scope of savings` —
/// strictly `remote_storage_reclaimed = false`).
pub fn build_compaction_scope_report(
  project~ : @app.ProjectId,
  archive_id~ : @app.WireArchiveId,
  subject~ : @app.WireRetentionSubject,
  detail_class~ : @app.WireRetentionDetailClass,
  local_detail_removed~ : ReadOnlyArray[String],
  retained_sources_verified~ : ReadOnlyArray[@app.WireRetainedSourceLocator],
  compacted_at~ : @app.UnixMillis,
) -> @app.WireCompactionScopeReport {
  {
    project,
    archive_id,
    subject,
    detail_class,
    local_detail_removed,
    retained_sources_verified,
    trial_rebuild_verified: true,
    remote_storage_reclaimed: false,
    scope_note: "Local compaction removed recoverable local detail only; authoritative events, Git history, live run audit records, and required factory evidence remain intact, and no remote or Git storage was reclaimed.",
    compacted_at,
  }
}
