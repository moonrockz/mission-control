// Pure event-sourced decider and immutable projections for one discovery's
// workflow ledger stream (`add-workflow-ledger` Group 1).
//
// Zero I/O; builds and passes tests on all four MoonBit targets.

///|
/// Immutable domain event persisted in one discovery's private ledger stream.
#derive(Eq, Debug)
pub(all) enum WorkflowLedgerEvent {
  DiscoveryRecorded(
    fact_id~ : FactId,
    project~ : @app.ProjectId,
    discovery_id~ : DiscoveryId,
    title~ : DiscoveryTitle,
    producer~ : ProducerRef,
    source_ref~ : SourceRef,
    rationale~ : Rationale,
    recorded_at~ : @app.UnixMillis,
  )
  RevisionRecorded(
    fact_id~ : FactId,
    revision~ : RevisionNumber,
    supersedes~ : RevisionNumber?,
    intent_uri~ : @intent.PortableIntentUri?,
    source_ref~ : SourceRef,
    source_digest~ : SourceDigest,
    status~ : RevisionStatus,
    producer~ : ProducerRef,
    rationale~ : Rationale,
    recorded_at~ : @app.UnixMillis,
  )
  DiscoveryDeferred(
    fact_id~ : FactId,
    producer~ : ProducerRef,
    rationale~ : Rationale,
    recorded_at~ : @app.UnixMillis,
  )
  DiscoveryWithdrawn(
    fact_id~ : FactId,
    producer~ : ProducerRef,
    rationale~ : Rationale,
    recorded_at~ : @app.UnixMillis,
  )
  IntentHandoffRecorded(
    workspace~ : @app.WorkspaceRef?,
    fact_id~ : FactId,
    revision~ : RevisionNumber,
    intent_uri~ : @intent.PortableIntentUri,
    source_digest~ : SourceDigest,
    workflow~ : @app.WireWorkflowName,
    workflow_digest~ : @app.WorkflowDigest,
    gate~ : GateName,
    evidence_refs~ : ReadOnlyArray[EvidenceRef],
    producer~ : ProducerRef,
    rationale~ : Rationale,
    recorded_at~ : @app.UnixMillis,
  )
  RecordSetAside(marker~ : SetAsideMarker)
}

///|
/// One committed ledger event paired with its 1-based stream sequence number
/// and recording timestamp.
#derive(Eq, Debug)
pub struct StoredLedgerEvent {
  priv sequence : Int64
  priv recorded_at : @app.UnixMillis
  priv event : WorkflowLedgerEvent
}

///|
/// Constructs a `StoredLedgerEvent`, enforcing a positive 1-based sequence.
pub fn StoredLedgerEvent::StoredLedgerEvent(
  sequence~ : Int64,
  recorded_at~ : @app.UnixMillis,
  event~ : WorkflowLedgerEvent,
) -> StoredLedgerEvent raise WorkflowLedgerError {
  guard sequence >= 1L else {
    raise InvalidSequence(input=sequence, rule="must be at least 1")
  }
  { sequence, recorded_at, event, }
}

///|
pub fn StoredLedgerEvent::sequence(self : StoredLedgerEvent) -> Int64 {
  self.sequence
}

///|
pub fn StoredLedgerEvent::recorded_at(
  self : StoredLedgerEvent,
) -> @app.UnixMillis {
  self.recorded_at
}

///|
pub fn StoredLedgerEvent::event(
  self : StoredLedgerEvent,
) -> WorkflowLedgerEvent {
  self.event
}

///|
/// Typed command accepted by `WorkflowLedgerDecider::decide`.
#derive(Eq, Debug)
pub(all) enum WorkflowLedgerCommand {
  RecordDiscovery(
    fact_id~ : FactId,
    project~ : @app.ProjectId,
    discovery_id~ : DiscoveryId,
    title~ : DiscoveryTitle,
    producer~ : ProducerRef,
    source_ref~ : SourceRef,
    rationale~ : Rationale,
    recorded_at~ : @app.UnixMillis,
  )
  RecordRevision(
    fact_id~ : FactId,
    intent_uri~ : @intent.PortableIntentUri?,
    source_ref~ : SourceRef,
    source_digest~ : SourceDigest,
    status~ : RevisionStatus,
    producer~ : ProducerRef,
    rationale~ : Rationale,
    recorded_at~ : @app.UnixMillis,
  )
  DeferDiscovery(
    fact_id~ : FactId,
    producer~ : ProducerRef,
    rationale~ : Rationale,
    recorded_at~ : @app.UnixMillis,
  )
  WithdrawDiscovery(
    fact_id~ : FactId,
    producer~ : ProducerRef,
    rationale~ : Rationale,
    recorded_at~ : @app.UnixMillis,
  )
  RecordIntentHandoff(
    workspace~ : @app.WorkspaceRef?,
    fact_id~ : FactId,
    revision~ : RevisionNumber,
    intent_uri~ : @intent.PortableIntentUri,
    expected_source_digest~ : SourceDigest?,
    live_digests~ : LiveSourceDigests,
    current_status~ : RevisionStatus,
    workflow~ : @app.WireWorkflowName,
    workflow_digest~ : @app.WorkflowDigest,
    gate_check~ : GateEvidenceStatus,
    producer~ : ProducerRef,
    rationale~ : Rationale,
    recorded_at~ : @app.UnixMillis,
  )
}

///|
/// Typed refusal returned by `WorkflowLedgerDecider::decide` with zero events
/// emitted.
#derive(Eq, Debug)
pub(all) enum WorkflowLedgerRejection {
  DiscoveryAlreadyExists(discovery_id~ : DiscoveryId)
  DiscoveryNotFound
  DiscoveryNotActive(lifecycle~ : DiscoveryLifecycle)
  RevisionNotFound(requested~ : RevisionNumber)
  StaleRevision(requested~ : RevisionNumber, current~ : RevisionNumber)
  StaleSourceDigest(
    revision~ : RevisionNumber,
    recorded~ : SourceDigest,
    current~ : SourceDigest,
  )
  IntentIdentityMismatch(
    revision~ : RevisionNumber,
    recorded~ : @intent.PortableIntentUri,
    current~ : @intent.PortableIntentUri,
  )
  IntentNotReady(revision~ : RevisionNumber, status~ : RevisionStatus)
  GateNotSatisfied(gate~ : GateName, unmet_condition~ : String)
  MissingGateEvidence(gate~ : GateName)
  HandoffAlreadyRecorded(revision~ : RevisionNumber)
  RevisionLimitReached(current~ : RevisionNumber)
  DiscoveryKeyMismatch(expected~ : DiscoveryId, actual~ : DiscoveryId)
  /// A set-aside marker stands after the last readable decision, so a
  /// withdrawal, deferral, or handoff may be missing (`RPR-3`, finding 5).
  MissingRecordAfterRepair(
    marker_position~ : Int64,
    repair_id~ : RepairId,
    needed~ : String,
  )
}

///|
/// Human-readable message for a `WorkflowLedgerRejection`.
pub fn WorkflowLedgerRejection::message(
  self : WorkflowLedgerRejection,
) -> String {
  match self {
    DiscoveryAlreadyExists(discovery_id~) =>
      "Discovery '\{discovery_id}' already exists in this project."
    DiscoveryNotFound => "Discovery does not exist in this project."
    DiscoveryNotActive(lifecycle~) => {
      let label = match lifecycle {
        Active => "Active"
        Deferred(..) => "Deferred"
        Withdrawn(..) => "Withdrawn"
      }
      "Discovery is \{label} and cannot accept this decision."
    }
    RevisionNotFound(requested~) =>
      "Revision \{requested} does not exist for this discovery."
    StaleRevision(requested~, current~) =>
      "Stale input: revision \{requested} has been replaced by revision \{current}; record a readiness handoff for revision \{current} instead."
    StaleSourceDigest(revision~, recorded~, current~) =>
      "Stale source digest for revision \{revision}: recorded '\{recorded}' does not match current source '\{current}'."
    IntentIdentityMismatch(revision~, recorded~, current~) =>
      "Intent identity mismatch for revision \{revision}: recorded '\{recorded.as_str()}' does not match live document '\{current.as_str()}'."
    IntentNotReady(revision~, status~) => {
      let label = match status {
        Draft => "Draft"
        Ready => "Ready"
      }
      "Revision \{revision} has status '\{label}' and must be 'Ready' before handoff."
    }
    GateNotSatisfied(gate~, unmet_condition~) =>
      "Workflow gate '\{gate}' is not satisfied: \{unmet_condition}"
    MissingGateEvidence(gate~) =>
      "Workflow gate '\{gate}' requires at least one evidence reference."
    HandoffAlreadyRecorded(revision~) =>
      "Revision \{revision} already has a recorded intent handoff."
    RevisionLimitReached(current~) =>
      "Revision \{current} reached the maximum supported revision number."
    DiscoveryKeyMismatch(expected~, actual~) =>
      "Discovery key mismatch: command targeted stream '\{expected}', not '\{actual}'."
    MissingRecordAfterRepair(marker_position~, repair_id~, needed~) =>
      "Record \{marker_position} was set aside in repair '\{repair_id.as_str()}', so an earlier withdrawal, deferral, or handoff may be missing. \{needed}"
  }
}

///|
/// Immutable projected record of one intent handoff.
#derive(Eq, Debug)
pub struct IntentHandoffRecord {
  priv workspace : @app.WorkspaceRef?
  priv fact_id : FactId
  priv revision : RevisionNumber
  priv intent_uri : @intent.PortableIntentUri
  priv source_digest : SourceDigest
  priv workflow : @app.WireWorkflowName
  priv workflow_digest : @app.WorkflowDigest
  priv gate : GateName
  priv evidence_refs : ReadOnlyArray[EvidenceRef]
  priv producer : ProducerRef
  priv rationale : Rationale
  priv recorded_at : @app.UnixMillis
}

///|
pub fn IntentHandoffRecord::workspace(
  self : IntentHandoffRecord,
) -> @app.WorkspaceRef? {
  self.workspace
}

///|
pub fn IntentHandoffRecord::fact_id(self : IntentHandoffRecord) -> FactId {
  self.fact_id
}

///|
pub fn IntentHandoffRecord::revision(
  self : IntentHandoffRecord,
) -> RevisionNumber {
  self.revision
}

///|
pub fn IntentHandoffRecord::intent_uri(
  self : IntentHandoffRecord,
) -> @intent.PortableIntentUri {
  self.intent_uri
}

///|
pub fn IntentHandoffRecord::source_digest(
  self : IntentHandoffRecord,
) -> SourceDigest {
  self.source_digest
}

///|
pub fn IntentHandoffRecord::workflow(
  self : IntentHandoffRecord,
) -> @app.WireWorkflowName {
  self.workflow
}

///|
pub fn IntentHandoffRecord::workflow_digest(
  self : IntentHandoffRecord,
) -> @app.WorkflowDigest {
  self.workflow_digest
}

///|
pub fn IntentHandoffRecord::gate(self : IntentHandoffRecord) -> GateName {
  self.gate
}

///|
pub fn IntentHandoffRecord::evidence_refs(
  self : IntentHandoffRecord,
) -> ReadOnlyArray[EvidenceRef] {
  self.evidence_refs
}

///|
pub fn IntentHandoffRecord::producer(self : IntentHandoffRecord) -> ProducerRef {
  self.producer
}

///|
pub fn IntentHandoffRecord::rationale(self : IntentHandoffRecord) -> Rationale {
  self.rationale
}

///|
pub fn IntentHandoffRecord::recorded_at(
  self : IntentHandoffRecord,
) -> @app.UnixMillis {
  self.recorded_at
}

///|
/// Immutable projected record of one addressable intent revision.
#derive(Eq, Debug)
pub struct RevisionRecord {
  priv fact_id : FactId
  priv revision : RevisionNumber
  priv supersedes : RevisionNumber?
  priv intent_uri : @intent.PortableIntentUri?
  priv source_ref : SourceRef
  priv source_digest : SourceDigest
  priv status : RevisionStatus
  priv producer : ProducerRef
  priv rationale : Rationale
  priv recorded_at : @app.UnixMillis
  priv handoff : IntentHandoffRecord?
}

///|
pub fn RevisionRecord::fact_id(self : RevisionRecord) -> FactId {
  self.fact_id
}

///|
pub fn RevisionRecord::revision(self : RevisionRecord) -> RevisionNumber {
  self.revision
}

///|
pub fn RevisionRecord::supersedes(self : RevisionRecord) -> RevisionNumber? {
  self.supersedes
}

///|
pub fn RevisionRecord::intent_uri(
  self : RevisionRecord,
) -> @intent.PortableIntentUri? {
  self.intent_uri
}

///|
pub fn RevisionRecord::source_ref(self : RevisionRecord) -> SourceRef {
  self.source_ref
}

///|
pub fn RevisionRecord::source_digest(self : RevisionRecord) -> SourceDigest {
  self.source_digest
}

///|
pub fn RevisionRecord::status(self : RevisionRecord) -> RevisionStatus {
  self.status
}

///|
pub fn RevisionRecord::producer(self : RevisionRecord) -> ProducerRef {
  self.producer
}

///|
pub fn RevisionRecord::rationale(self : RevisionRecord) -> Rationale {
  self.rationale
}

///|
pub fn RevisionRecord::recorded_at(self : RevisionRecord) -> @app.UnixMillis {
  self.recorded_at
}

///|
pub fn RevisionRecord::handoff(self : RevisionRecord) -> IntentHandoffRecord? {
  self.handoff
}

///|
/// Category of one chronological decision entry in the discovery projection.
#derive(Eq, Debug)
pub(all) enum LedgerDecisionKind {
  DiscoveryRecorded
  RevisionRecorded
  DiscoveryDeferred
  DiscoveryWithdrawn
  IntentHandoffRecorded
}

///|
/// One chronological decision entry in a discovery's projected history.
#derive(Eq, Debug)
pub struct LedgerDecisionRecord {
  priv sequence : Int64
  priv fact_id : FactId
  priv kind : LedgerDecisionKind
  priv revision : RevisionNumber?
  priv producer : ProducerRef
  priv rationale : Rationale
  priv source_ref : SourceRef?
  priv recorded_at : @app.UnixMillis
}

///|
pub fn LedgerDecisionRecord::sequence(self : LedgerDecisionRecord) -> Int64 {
  self.sequence
}

///|
pub fn LedgerDecisionRecord::fact_id(self : LedgerDecisionRecord) -> FactId {
  self.fact_id
}

///|
pub fn LedgerDecisionRecord::kind(
  self : LedgerDecisionRecord,
) -> LedgerDecisionKind {
  self.kind
}

///|
pub fn LedgerDecisionRecord::revision(
  self : LedgerDecisionRecord,
) -> RevisionNumber? {
  self.revision
}

///|
pub fn LedgerDecisionRecord::producer(
  self : LedgerDecisionRecord,
) -> ProducerRef {
  self.producer
}

///|
pub fn LedgerDecisionRecord::rationale(
  self : LedgerDecisionRecord,
) -> Rationale {
  self.rationale
}

///|
pub fn LedgerDecisionRecord::source_ref(
  self : LedgerDecisionRecord,
) -> SourceRef? {
  self.source_ref
}

///|
pub fn LedgerDecisionRecord::recorded_at(
  self : LedgerDecisionRecord,
) -> @app.UnixMillis {
  self.recorded_at
}

///|
/// Immutable projected state of an existing recorded discovery. All required
/// identity and timestamp fields are guaranteed present by construction.
#derive(Eq, Debug)
pub struct RecordedDiscovery {
  priv project : @app.ProjectId
  priv discovery_id : DiscoveryId
  priv title : DiscoveryTitle
  priv producer : ProducerRef
  priv source_ref : SourceRef
  priv rationale : Rationale
  priv lifecycle : DiscoveryLifecycle
  priv revisions : ReadOnlyArray[RevisionRecord]
  priv handoffs : ReadOnlyArray[IntentHandoffRecord]
  priv decisions : ReadOnlyArray[LedgerDecisionRecord]
  priv set_aside_markers : ReadOnlyArray[PositionedSetAsideMarker]
  priv last_revision_sequence : Int64
  priv created_at : @app.UnixMillis
  priv updated_at : @app.UnixMillis
  priv last_sequence : Int64
}

///|
pub fn RecordedDiscovery::project(self : RecordedDiscovery) -> @app.ProjectId {
  self.project
}

///|
pub fn RecordedDiscovery::discovery_id(self : RecordedDiscovery) -> DiscoveryId {
  self.discovery_id
}

///|
pub fn RecordedDiscovery::title(self : RecordedDiscovery) -> DiscoveryTitle {
  self.title
}

///|
pub fn RecordedDiscovery::producer(self : RecordedDiscovery) -> ProducerRef {
  self.producer
}

///|
pub fn RecordedDiscovery::source_ref(self : RecordedDiscovery) -> SourceRef {
  self.source_ref
}

///|
pub fn RecordedDiscovery::rationale(self : RecordedDiscovery) -> Rationale {
  self.rationale
}

///|
pub fn RecordedDiscovery::lifecycle(
  self : RecordedDiscovery,
) -> DiscoveryLifecycle {
  self.lifecycle
}

///|
pub fn RecordedDiscovery::revisions(
  self : RecordedDiscovery,
) -> ReadOnlyArray[RevisionRecord] {
  self.revisions
}

///|
pub fn RecordedDiscovery::handoffs(
  self : RecordedDiscovery,
) -> ReadOnlyArray[IntentHandoffRecord] {
  self.handoffs
}

///|
pub fn RecordedDiscovery::decisions(
  self : RecordedDiscovery,
) -> ReadOnlyArray[LedgerDecisionRecord] {
  self.decisions
}

///|
pub fn RecordedDiscovery::set_aside_markers(
  self : RecordedDiscovery,
) -> ReadOnlyArray[PositionedSetAsideMarker] {
  self.set_aside_markers
}

///|
/// Set-aside markers recorded after the latest readable revision (`RPR-3`,
/// finding 5).
pub fn RecordedDiscovery::markers_after_last_revision(
  self : RecordedDiscovery,
) -> ReadOnlyArray[PositionedSetAsideMarker] {
  ReadOnlyArray::from_array(
    self.set_aside_markers
    .iter()
    .filter(m => m.sequence() > self.last_revision_sequence)
    .collect(),
  )
}

///|
pub fn RecordedDiscovery::created_at(
  self : RecordedDiscovery,
) -> @app.UnixMillis {
  self.created_at
}

///|
pub fn RecordedDiscovery::updated_at(
  self : RecordedDiscovery,
) -> @app.UnixMillis {
  self.updated_at
}

///|
pub fn RecordedDiscovery::last_sequence(self : RecordedDiscovery) -> Int64 {
  self.last_sequence
}

///|
/// Returns the latest recorded revision, if any.
pub fn RecordedDiscovery::current_revision(
  self : RecordedDiscovery,
) -> RevisionRecord? {
  let len = self.revisions.length()
  if len == 0 {
    None
  } else {
    Some(self.revisions[len - 1])
  }
}

///|
/// Looks up a specific revision by its `RevisionNumber`.
pub fn RecordedDiscovery::find_revision(
  self : RecordedDiscovery,
  revision : RevisionNumber,
) -> RevisionRecord? {
  for rev in self.revisions {
    if rev.revision == revision {
      return Some(rev)
    }
  }
  None
}

///|
/// Immutable folded projection of one discovery's workflow ledger stream.
/// Discriminates an unrecorded stream (`Empty`) from a recorded discovery
/// (`Recorded`) so partial-presence states are unrepresentable.
#derive(Eq, Debug)
pub(all) enum WorkflowLedgerState {
  Empty
  Recorded(RecordedDiscovery)
}

///|
/// Initial empty state before any event has been applied.
pub fn WorkflowLedgerState::initial() -> WorkflowLedgerState {
  Empty
}

///|
pub fn WorkflowLedgerState::exists(self : WorkflowLedgerState) -> Bool {
  self is Recorded(_)
}

///|
pub fn WorkflowLedgerState::recorded(
  self : WorkflowLedgerState,
) -> RecordedDiscovery? {
  match self {
    Empty => None
    Recorded(rec) => Some(rec)
  }
}

///|
pub fn WorkflowLedgerState::project(
  self : WorkflowLedgerState,
) -> @app.ProjectId? {
  match self {
    Empty => None
    Recorded(rec) => Some(rec.project)
  }
}

///|
pub fn WorkflowLedgerState::discovery_id(
  self : WorkflowLedgerState,
) -> DiscoveryId? {
  match self {
    Empty => None
    Recorded(rec) => Some(rec.discovery_id)
  }
}

///|
pub fn WorkflowLedgerState::title(
  self : WorkflowLedgerState,
) -> DiscoveryTitle? {
  match self {
    Empty => None
    Recorded(rec) => Some(rec.title)
  }
}

///|
pub fn WorkflowLedgerState::producer(
  self : WorkflowLedgerState,
) -> ProducerRef? {
  match self {
    Empty => None
    Recorded(rec) => Some(rec.producer)
  }
}

///|
pub fn WorkflowLedgerState::source_ref(
  self : WorkflowLedgerState,
) -> SourceRef? {
  match self {
    Empty => None
    Recorded(rec) => Some(rec.source_ref)
  }
}

///|
pub fn WorkflowLedgerState::rationale(self : WorkflowLedgerState) -> Rationale? {
  match self {
    Empty => None
    Recorded(rec) => Some(rec.rationale)
  }
}

///|
pub fn WorkflowLedgerState::lifecycle(
  self : WorkflowLedgerState,
) -> DiscoveryLifecycle {
  match self {
    Empty => Active
    Recorded(rec) => rec.lifecycle
  }
}

///|
pub fn WorkflowLedgerState::revisions(
  self : WorkflowLedgerState,
) -> ReadOnlyArray[RevisionRecord] {
  match self {
    Empty => []
    Recorded(rec) => rec.revisions
  }
}

///|
pub fn WorkflowLedgerState::handoffs(
  self : WorkflowLedgerState,
) -> ReadOnlyArray[IntentHandoffRecord] {
  match self {
    Empty => []
    Recorded(rec) => rec.handoffs
  }
}

///|
pub fn WorkflowLedgerState::decisions(
  self : WorkflowLedgerState,
) -> ReadOnlyArray[LedgerDecisionRecord] {
  match self {
    Empty => []
    Recorded(rec) => rec.decisions
  }
}

///|
pub fn WorkflowLedgerState::set_aside_markers(
  self : WorkflowLedgerState,
) -> ReadOnlyArray[PositionedSetAsideMarker] {
  match self {
    Empty => []
    Recorded(rec) => rec.set_aside_markers
  }
}

///|
pub fn WorkflowLedgerState::created_at(
  self : WorkflowLedgerState,
) -> @app.UnixMillis? {
  match self {
    Empty => None
    Recorded(rec) => Some(rec.created_at)
  }
}

///|
pub fn WorkflowLedgerState::updated_at(
  self : WorkflowLedgerState,
) -> @app.UnixMillis? {
  match self {
    Empty => None
    Recorded(rec) => Some(rec.updated_at)
  }
}

///|
pub fn WorkflowLedgerState::last_sequence(self : WorkflowLedgerState) -> Int64 {
  match self {
    Empty => 0L
    Recorded(rec) => rec.last_sequence
  }
}

///|
/// Returns the latest recorded revision, if any.
pub fn WorkflowLedgerState::current_revision(
  self : WorkflowLedgerState,
) -> RevisionRecord? {
  match self {
    Empty => None
    Recorded(rec) => rec.current_revision()
  }
}

///|
/// Looks up a specific revision by its `RevisionNumber`, preserving historical
/// addressability after later revisions are added.
pub fn WorkflowLedgerState::find_revision(
  self : WorkflowLedgerState,
  revision : RevisionNumber,
) -> RevisionRecord? {
  match self {
    Empty => None
    Recorded(rec) => rec.find_revision(revision)
  }
}

///|
/// Applies one committed `StoredLedgerEvent` to produce the next immutable
/// `WorkflowLedgerState`.
pub fn WorkflowLedgerState::apply(
  self : WorkflowLedgerState,
  stored : StoredLedgerEvent,
) -> WorkflowLedgerState {
  let seq = stored.sequence
  match (self, stored.event) {
    (
      Empty,
      DiscoveryRecorded(
        fact_id~,
        project~,
        discovery_id~,
        title~,
        producer~,
        source_ref~,
        rationale~,
        recorded_at~,
      ),
    ) =>
      Recorded({
        project,
        discovery_id,
        title,
        producer,
        source_ref,
        rationale,
        lifecycle: Active,
        revisions: [],
        handoffs: [],
        decisions: [
          {
            sequence: seq,
            fact_id,
            kind: DiscoveryRecorded,
            revision: None,
            producer,
            rationale,
            source_ref: Some(source_ref),
            recorded_at,
          },
        ],
        set_aside_markers: [],
        last_revision_sequence: 0L,
        created_at: recorded_at,
        updated_at: recorded_at,
        last_sequence: seq,
      })
    (
      Recorded(rec),
      RevisionRecorded(
        fact_id~,
        revision~,
        supersedes~,
        intent_uri~,
        source_ref~,
        source_digest~,
        status~,
        producer~,
        rationale~,
        recorded_at~,
      ),
    ) => {
      let revisions = rec.revisions.iter().collect()
      revisions.push({
        fact_id,
        revision,
        supersedes,
        intent_uri,
        source_ref,
        source_digest,
        status,
        producer,
        rationale,
        recorded_at,
        handoff: None,
      })
      let decisions = rec.decisions.iter().collect()
      decisions.push({
        sequence: seq,
        fact_id,
        kind: RevisionRecorded,
        revision: Some(revision),
        producer,
        rationale,
        source_ref: Some(source_ref),
        recorded_at,
      })
      Recorded({
        ..rec,
        revisions: ReadOnlyArray::from_array(revisions),
        decisions: ReadOnlyArray::from_array(decisions),
        last_revision_sequence: seq,
        updated_at: recorded_at,
        last_sequence: seq,
      })
    }
    (
      Recorded(rec),
      DiscoveryDeferred(fact_id~, producer~, rationale~, recorded_at~),
    ) => {
      let decisions = rec.decisions.iter().collect()
      decisions.push({
        sequence: seq,
        fact_id,
        kind: DiscoveryDeferred,
        revision: None,
        producer,
        rationale,
        source_ref: None,
        recorded_at,
      })
      Recorded({
        ..rec,
        lifecycle: Deferred(rationale~, producer~, deferred_at=recorded_at),
        decisions: ReadOnlyArray::from_array(decisions),
        updated_at: recorded_at,
        last_sequence: seq,
      })
    }
    (
      Recorded(rec),
      DiscoveryWithdrawn(fact_id~, producer~, rationale~, recorded_at~),
    ) => {
      let decisions = rec.decisions.iter().collect()
      decisions.push({
        sequence: seq,
        fact_id,
        kind: DiscoveryWithdrawn,
        revision: None,
        producer,
        rationale,
        source_ref: None,
        recorded_at,
      })
      Recorded({
        ..rec,
        lifecycle: Withdrawn(rationale~, producer~, withdrawn_at=recorded_at),
        decisions: ReadOnlyArray::from_array(decisions),
        updated_at: recorded_at,
        last_sequence: seq,
      })
    }
    (
      Recorded(rec),
      IntentHandoffRecorded(
        workspace~,
        fact_id~,
        revision~,
        intent_uri~,
        source_digest~,
        workflow~,
        workflow_digest~,
        gate~,
        evidence_refs~,
        producer~,
        rationale~,
        recorded_at~,
      ),
    ) => {
      let handoff : IntentHandoffRecord = {
        workspace,
        fact_id,
        revision,
        intent_uri,
        source_digest,
        workflow,
        workflow_digest,
        gate,
        evidence_refs,
        producer,
        rationale,
        recorded_at,
      }
      let revisions = rec.revisions
        .iter()
        .map(rev => {
          if rev.revision == revision {
            { ..rev, handoff: Some(handoff), }
          } else {
            rev
          }
        })
        .collect()
      let handoffs = rec.handoffs.iter().collect()
      handoffs.push(handoff)
      let decisions = rec.decisions.iter().collect()
      decisions.push({
        sequence: seq,
        fact_id,
        kind: IntentHandoffRecorded,
        revision: Some(revision),
        producer,
        rationale,
        source_ref: None,
        recorded_at,
      })
      Recorded({
        ..rec,
        revisions: ReadOnlyArray::from_array(revisions),
        handoffs: ReadOnlyArray::from_array(handoffs),
        decisions: ReadOnlyArray::from_array(decisions),
        updated_at: recorded_at,
        last_sequence: seq,
      })
    }
    (Recorded(rec), RecordSetAside(marker~)) => {
      let markers = rec.set_aside_markers.iter().collect()
      let positioned = PositionedSetAsideMarker(sequence=seq, marker~) catch {
        _ => abort("stored ledger event sequence is positive")
      }
      markers.push(positioned)
      Recorded({
        ..rec,
        set_aside_markers: ReadOnlyArray::from_array(markers),
        last_sequence: seq,
      })
    }
    _ => self
  }
}

///|
/// Applies one committed `StoredLedgerEvent` with strict lifecycle and sequence
/// ordering checks, raising `WorkflowLedgerError::InvalidEventOrder` if the
/// stream is corrupt.
pub fn WorkflowLedgerState::apply_checked(
  self : WorkflowLedgerState,
  stored : StoredLedgerEvent,
) -> WorkflowLedgerState raise WorkflowLedgerError {
  let seq = stored.sequence
  match (self, stored.event) {
    (Empty, DiscoveryRecorded(..)) => self.apply(stored)
    (Empty, _) =>
      raise InvalidEventOrder(
        sequence=seq,
        reason="first event in stream must be DiscoveryRecorded",
      )
    (Recorded(rec), DiscoveryRecorded(..)) =>
      raise InvalidEventOrder(
        sequence=seq,
        reason="duplicate DiscoveryRecorded after discovery '\{rec.discovery_id}' was already created",
      )
    (Recorded(rec), _) => {
      if seq <= rec.last_sequence {
        raise InvalidEventOrder(
          sequence=seq,
          reason="sequence \{seq} is not greater than previous sequence \{rec.last_sequence}",
        )
      }
      self.apply(stored)
    }
  }
}

///|
/// Folds an ordered slice of `StoredLedgerEvent`s into a `WorkflowLedgerState`.
pub fn WorkflowLedgerState::fold(
  events : ArrayView[StoredLedgerEvent],
) -> WorkflowLedgerState {
  let mut state = WorkflowLedgerState::initial()
  for ev in events {
    state = state.apply(ev)
  }
  state
}

///|
/// Folds an ordered slice of `StoredLedgerEvent`s with strict ordering and
/// monotonicity verification.
pub fn WorkflowLedgerState::fold_checked(
  events : ArrayView[StoredLedgerEvent],
) -> WorkflowLedgerState raise WorkflowLedgerError {
  let mut state = WorkflowLedgerState::initial()
  for ev in events {
    state = state.apply_checked(ev)
  }
  state
}

///|
/// Pure decider for one discovery's workflow ledger stream.
pub fn decide(
  state : WorkflowLedgerState,
  command : WorkflowLedgerCommand,
) -> Result[ReadOnlyArray[WorkflowLedgerEvent], WorkflowLedgerRejection] {
  match (state, command) {
    (Recorded(existing), RecordDiscovery(..)) =>
      Err(DiscoveryAlreadyExists(discovery_id=existing.discovery_id))
    (
      Empty,
      RecordDiscovery(
        fact_id~,
        project~,
        discovery_id~,
        title~,
        producer~,
        source_ref~,
        rationale~,
        recorded_at~,
      ),
    ) =>
      Ok([
        DiscoveryRecorded(
          fact_id~,
          project~,
          discovery_id~,
          title~,
          producer~,
          source_ref~,
          rationale~,
          recorded_at~,
        ),
      ])
    (Empty, _) => Err(DiscoveryNotFound)
    (
      Recorded(rec),
      RecordRevision(
        fact_id~,
        intent_uri~,
        source_ref~,
        source_digest~,
        status~,
        producer~,
        rationale~,
        recorded_at~,
      ),
    ) => {
      if !(rec.lifecycle is Active) {
        return Err(DiscoveryNotActive(lifecycle=rec.lifecycle))
      }
      // RPR-3 (finding 5): skip one additional revision number for each
      // set-aside marker recorded after the last readable revision so the new
      // revision number can never collide with a lost revision.
      let skipped = rec.markers_after_last_revision().length()
      let (next_rev, supersedes) = match rec.current_revision() {
        None => {
          let next = RevisionNumber(1 + skipped) catch {
            _ =>
              return Err(RevisionLimitReached(current=RevisionNumber::first()))
          }
          (next, None)
        }
        Some(prev) => {
          let next = RevisionNumber(prev.revision.to_int() + 1 + skipped) catch {
            _ => return Err(RevisionLimitReached(current=prev.revision))
          }
          (next, Some(prev.revision))
        }
      }
      Ok([
        RevisionRecorded(
          fact_id~,
          revision=next_rev,
          supersedes~,
          intent_uri~,
          source_ref~,
          source_digest~,
          status~,
          producer~,
          rationale~,
          recorded_at~,
        ),
      ])
    }
    (
      Recorded(rec),
      DeferDiscovery(fact_id~, producer~, rationale~, recorded_at~),
    ) => {
      if rec.lifecycle is Withdrawn(..) {
        return Err(DiscoveryNotActive(lifecycle=rec.lifecycle))
      }
      Ok([DiscoveryDeferred(fact_id~, producer~, rationale~, recorded_at~)])
    }
    (
      Recorded(rec),
      WithdrawDiscovery(fact_id~, producer~, rationale~, recorded_at~),
    ) => {
      if rec.lifecycle is Withdrawn(..) {
        return Err(DiscoveryNotActive(lifecycle=rec.lifecycle))
      }
      Ok([DiscoveryWithdrawn(fact_id~, producer~, rationale~, recorded_at~)])
    }
    (
      Recorded(rec),
      RecordIntentHandoff(
        workspace~,
        fact_id~,
        revision~,
        intent_uri~,
        expected_source_digest~,
        live_digests~,
        current_status~,
        workflow~,
        workflow_digest~,
        gate_check~,
        producer~,
        rationale~,
        recorded_at~,
      ),
    ) => {
      if !(rec.lifecycle is Active) {
        return Err(DiscoveryNotActive(lifecycle=rec.lifecycle))
      }
      let trailing_markers = rec.markers_after_last_revision()
      if !trailing_markers.is_empty() {
        let last_m = trailing_markers[trailing_markers.length() - 1]
        return Err(
          MissingRecordAfterRepair(
            marker_position=last_m.sequence(),
            repair_id=last_m.marker().repair_id(),
            needed="Record a new revision of this discovery before handing it off.",
          ),
        )
      }
      guard rec.find_revision(revision) is Some(target_rev) else {
        return Err(RevisionNotFound(requested=revision))
      }
      guard rec.current_revision() is Some(current_rev) else {
        return Err(RevisionNotFound(requested=revision))
      }
      if current_rev.revision != revision {
        return Err(
          StaleRevision(requested=revision, current=current_rev.revision),
        )
      }
      if target_rev.handoff is Some(_) {
        return Err(HandoffAlreadyRecorded(revision~))
      }
      if target_rev.intent_uri is Some(recorded_uri) &&
        recorded_uri != intent_uri {
        return Err(
          IntentIdentityMismatch(
            revision~,
            recorded=recorded_uri,
            current=intent_uri,
          ),
        )
      }
      if expected_source_digest is Some(expected) {
        let live_for_expected = live_digests.for_algorithm(expected.algorithm())
        if expected != live_for_expected {
          return Err(
            StaleSourceDigest(
              revision~,
              recorded=expected,
              current=live_for_expected,
            ),
          )
        }
      }
      let live_for_target = live_digests.for_algorithm(
        target_rev.source_digest.algorithm(),
      )
      if target_rev.source_digest != live_for_target {
        return Err(
          StaleSourceDigest(
            revision~,
            recorded=target_rev.source_digest,
            current=live_for_target,
          ),
        )
      }
      if !(current_status is Ready) {
        return Err(IntentNotReady(revision~, status=current_status))
      }
      match gate_check {
        Unsatisfied(gate~, unmet_condition~) =>
          Err(GateNotSatisfied(gate~, unmet_condition~))
        Satisfied(gate~, evidence_refs~) => {
          if evidence_refs.is_empty() {
            return Err(MissingGateEvidence(gate~))
          }
          Ok([
            IntentHandoffRecorded(
              workspace~,
              fact_id~,
              revision~,
              intent_uri~,
              source_digest=live_for_target,
              workflow~,
              workflow_digest~,
              gate~,
              evidence_refs~,
              producer~,
              rationale~,
              recorded_at~,
            ),
          ])
        }
      }
    }
  }
}

///|
/// Encodes a `DiscoveryId` into a bijective lowercase-only ASCII key so
/// mixed-case discovery IDs never collide on case-insensitive filesystems
/// (macOS APFS / Windows NTFS):
/// - `a`..`z`, `0`..`9`, `-` -> literal
/// - `_` -> `__`
/// - `A`..`Z` -> `_<lowercase>`
pub fn encode_discovery_key(discovery_id : DiscoveryId) -> String {
  let sb = StringBuilder()
  for c in discovery_id.as_str() {
    if c == '_' {
      sb.write_string("__")
    } else if c >= 'A' && c <= 'Z' {
      sb.write_char('_')
      sb.write_char(c.to_ascii_lowercase())
    } else {
      sb.write_char(c)
    }
  }
  sb.to_string()
}

///|
/// Exact inverse of `encode_discovery_key`. Returns `None` if `encoded` is not
/// a canonical encoding of a `DiscoveryId`.
pub fn decode_discovery_key(encoded : String) -> DiscoveryId? {
  let chars : Array[Char] = encoded.iter().collect()
  let sb = StringBuilder()
  let mut i = 0
  while i < chars.length() {
    let c = chars[i]
    if c == '_' {
      if i + 1 >= chars.length() {
        return None
      }
      let next = chars[i + 1]
      if next == '_' {
        sb.write_char('_')
      } else if next >= 'a' && next <= 'z' {
        sb.write_char(next.to_ascii_uppercase())
      } else {
        return None
      }
      i += 2
    } else if (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '-' {
      sb.write_char(c)
      i += 1
    } else {
      return None
    }
  }
  let raw = sb.to_string()
  Some(DiscoveryId(raw)) catch {
    _ => None
  }
}

///|
/// Case-safe stream name in the private event store for one discovery:
/// `d_<encode_discovery_key(discovery_id)>`.
pub fn discovery_stream_name(discovery_id : DiscoveryId) -> String {
  "d_\{encode_discovery_key(discovery_id)}"
}

///|
/// Exact inverse of `discovery_stream_name`.
pub fn decode_discovery_stream_name(stream_name : String) -> DiscoveryId? {
  guard stream_name.has_prefix("d_") else { return None }
  decode_discovery_key(stream_name[2:].to_owned())
}

///|
/// Project-scoped directory name for private workflow ledger storage outside
/// Git repositories: `p_<project_short_id>`.
pub fn project_store_dir_name(project_id : @app.ProjectId) -> String {
  "p_\{project_id.short_id()}"
}
