// Artifact facts and the evaluation of a contract (MODEL-1, MODEL-3, MODEL-4,
// MODEL-5).

///|
/// Why a value is not an artifact fact.
#derive(Eq, Debug)
pub(all) suberror ArtifactFactError {
  /// The fact stops being valid before the source observed the artifact.
  EndsBeforeObservation(observed~ : @okf.Instant, valid_until~ : @okf.Instant)
}

///|
/// A statement of a source about one artifact: its kind, the work item that
/// it is for, and who made it.
#derive(Eq, Debug)
pub struct ArtifactFact {
  /// The IRI of the artifact, such as the IRI of a file or of a pull request.
  artifact : @rdf.Iri
  kind : ArtifactKind
  /// The IRI of the work item of the artifact.
  work_item : @rdf.Iri
  producer : Producer?
  /// Who stated the fact.
  origin : @view.FactOrigin
  /// The time at which the source observed the artifact.
  observed : @okf.Instant
  /// The time at which the fact stops being valid. `None` when it has no end.
  valid_until : @okf.Instant?
}

///|
/// Makes an artifact fact. Raises `EndsBeforeObservation` when `valid_until`
/// is before `observed`.
pub fn ArtifactFact::ArtifactFact(
  artifact~ : @rdf.Iri,
  kind~ : ArtifactKind,
  work_item~ : @rdf.Iri,
  producer? : Producer,
  origin~ : @view.FactOrigin,
  observed~ : @okf.Instant,
  valid_until? : @okf.Instant,
) -> ArtifactFact raise ArtifactFactError {
  if valid_until is Some(end) && end.millis() < observed.millis() {
    raise EndsBeforeObservation(observed~, valid_until=end)
  }
  { artifact, kind, work_item, producer, origin, observed, valid_until, }
}

///|
/// True when the fact is valid at `time`: it has no end of validity, or the
/// time is before that end.
pub fn ArtifactFact::is_valid_at(
  self : ArtifactFact,
  time : @okf.Instant,
) -> Bool {
  match self.valid_until {
    None => true
    Some(end) => time.millis() < end.millis()
  }
}

///|
/// More about a status.
#derive(Eq, Debug)
pub(all) enum StatusDetail {
  /// The entry needs a fact of this producer, and no fact of the kind for the
  /// item has it.
  ProducerExpected(Producer)
}

///|
/// The status of one entry of a contract for one work item.
#derive(Eq, Debug)
pub struct EntryStatus {
  kind : ArtifactKind
  /// The producer that the entry needs.
  producer : Producer?
  status : ContractStatus
  /// The artifacts of the facts that count for the entry, in the order of the
  /// facts.
  artifacts : ReadOnlyArray[ArtifactFact]
  detail : StatusDetail?
}

///|
/// The statuses of the two lists of a contract.
#derive(Eq, Debug)
pub struct ContractStatuses {
  requires : ReadOnlyArray[EntryStatus]
  produces : ReadOnlyArray[EntryStatus]
}

///|
/// The statuses of one list of the contract.
pub fn ContractStatuses::entries(
  self : ContractStatuses,
  list : ContractList,
) -> ReadOnlyArray[EntryStatus] {
  match list {
    Requires => self.requires
    Produces => self.produces
  }
}

///|
/// The result of the evaluation of the contract of one stage.
#derive(Eq, Debug)
pub(all) enum ContractEvaluation {
  /// The effective workflow does not have the stage, or the stage is off.
  StageNotInWorkflow
  Evaluated(ContractStatuses)
}

///|
fn entry_status(
  entry : EffectiveEntry,
  facts : ArrayView[ArtifactFact],
  work_item : @rdf.Iri,
  tracked : ArrayView[ArtifactKind],
  time : @okf.Instant,
) -> EntryStatus {
  let of_kind = facts
    .iter()
    .filter(f => f.kind == entry.kind && f.work_item == work_item)
    .collect()
  let counted = match entry.producer {
    None => of_kind
    Some(producer) => of_kind.filter(f => f.producer == Some(producer))
  }
  let is_tracked = tracked.contains(entry.kind)
  let (status, detail) : (ContractStatus, StatusDetail?) = if counted
    .iter()
    .any(f => f.is_valid_at(time)) {
    (Present, None)
  } else if !counted.is_empty() {
    (Stale, None)
  } else {
    match entry.producer {
      Some(producer) if is_tracked || !of_kind.is_empty() =>
        (Missing, Some(ProducerExpected(producer)))
      _ => if is_tracked { (Missing, None) } else { (NotTracked, None) }
    }
  }
  {
    kind: entry.kind,
    producer: entry.producer,
    status,
    artifacts: ReadOnlyArray::from_array(counted),
    detail,
  }
}

///|
/// Evaluates the contract of a stage for one work item at a time, without
/// I/O. Each entry that is not waived gets one status:
///
/// - `Present`: a fact that counts for the entry is valid at `time`.
/// - `Stale`: facts count for the entry, and none is valid.
/// - `Missing`: no fact counts, and the kind is in `tracked`. For an entry
///   with a producer, also when the item has a fact of the kind from a
///   different producer; the detail then names the expected producer.
/// - `NotTracked`: each other case.
///
/// A fact counts for an entry when it has the kind of the entry and the work
/// item and, when the entry has a producer, the same producer.
pub fn EffectiveWorkflow::evaluate(
  self : EffectiveWorkflow,
  stage : StageId,
  work_item~ : @rdf.Iri,
  facts~ : ArrayView[ArtifactFact],
  tracked~ : ArrayView[ArtifactKind],
  time~ : @okf.Instant,
) -> ContractEvaluation {
  guard self.stage(stage) is Some(found) && found.enabled else {
    return StageNotInWorkflow
  }
  let statuses = (entries : ReadOnlyArray[EffectiveEntry]) => {
    ReadOnlyArray::from_array(
      entries
      .iter()
      .filter(e => !e.waived)
      .map(e => entry_status(e, facts, work_item, tracked, time))
      .collect(),
    )
  }
  Evaluated({
    requires: statuses(found.requires),
    produces: statuses(found.produces),
  })
}
