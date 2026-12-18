// Pure event-sourced decider and immutable projections for one project's
// relationship, execution, artifact, release outcome, feedback, and
// correction/dispute stream (`add-workflow-ledger` Group 2).
//
// Zero I/O; builds and passes tests on all four MoonBit targets.

///|
/// Single owning stream name inside a project's private workflow ledger store
/// for relationship, observation, and correction decisions (`design.md` PUB-1).
pub let project_links_stream_name : String = "g_links"

///|
/// Immutable domain event persisted in a project's link/observation stream.
#derive(Eq, Debug)
pub(all) enum LedgerLinkEvent {
  EffortRegistered(
    fact_id~ : FactId,
    project~ : @app.ProjectId,
    effort_id~ : EffortId,
    kind~ : EffortKind,
    title~ : DiscoveryTitle,
    provenance~ : ObservationProvenance,
  )
  LinkAdded(
    fact_id~ : FactId,
    link_id~ : LinkId,
    from_ref~ : LedgerEntityRef,
    to_ref~ : LedgerEntityRef,
    relation~ : LinkRelation,
    provenance~ : ObservationProvenance,
  )
  LinkRemoved(
    fact_id~ : FactId,
    link_id~ : LinkId,
    provenance~ : ObservationProvenance,
  )
  ObservationRecorded(
    fact_id~ : FactId,
    observation~ : LedgerObservationPayload,
    provenance~ : ObservationProvenance,
  )
  FactCorrected(
    fact_id~ : FactId,
    corrects_fact~ : FactId,
    resolution~ : CorrectionResolution,
    provenance~ : ObservationProvenance,
  )
  RecordSetAside(marker~ : SetAsideMarker)
}

///|
/// One committed link-stream event paired with its 1-based stream sequence.
#derive(Eq, Debug)
pub struct StoredLinkEvent {
  priv sequence : Int64
  priv recorded_at : @app.UnixMillis
  priv event : LedgerLinkEvent
}

///|
pub fn StoredLinkEvent::StoredLinkEvent(
  sequence~ : Int64,
  recorded_at~ : @app.UnixMillis,
  event~ : LedgerLinkEvent,
) -> StoredLinkEvent raise WorkflowLedgerError {
  guard sequence >= 1L else {
    raise InvalidSequence(input=sequence, rule="must be at least 1")
  }
  { sequence, recorded_at, event, }
}

///|
pub fn StoredLinkEvent::sequence(self : StoredLinkEvent) -> Int64 {
  self.sequence
}

///|
pub fn StoredLinkEvent::recorded_at(self : StoredLinkEvent) -> @app.UnixMillis {
  self.recorded_at
}

///|
pub fn StoredLinkEvent::event(self : StoredLinkEvent) -> LedgerLinkEvent {
  self.event
}

///|
/// Typed command accepted by `decide_links`.
#derive(Eq, Debug)
pub(all) enum LedgerLinkCommand {
  RegisterEffort(
    fact_id~ : FactId,
    project~ : @app.ProjectId,
    effort_id~ : EffortId,
    kind~ : EffortKind,
    title~ : DiscoveryTitle,
    provenance~ : ObservationProvenance,
  )
  AddLink(
    fact_id~ : FactId,
    link_id~ : LinkId,
    from_ref~ : LedgerEntityRef,
    to_ref~ : LedgerEntityRef,
    relation~ : LinkRelation,
    provenance~ : ObservationProvenance,
  )
  RemoveLink(
    fact_id~ : FactId,
    link_id~ : LinkId,
    provenance~ : ObservationProvenance,
  )
  RecordObservation(
    fact_id~ : FactId,
    observation~ : LedgerObservationPayload,
    provenance~ : ObservationProvenance,
  )
  CorrectFact(
    fact_id~ : FactId,
    corrects_fact~ : FactId,
    resolution~ : CorrectionResolution,
    provenance~ : ObservationProvenance,
  )
}

///|
/// Typed refusal returned by `decide_links` with zero events emitted.
#derive(Eq, Debug)
pub(all) enum LedgerLinkRejection {
  CrossProjectBoundary(
    expected_project~ : @app.ProjectId,
    actual_project~ : @app.ProjectId,
  )
  EffortAlreadyExists(effort_id~ : EffortId)
  /// The command gives a registered effort a kind that it does not have.
  EffortKindMismatch(
    effort_id~ : EffortId,
    registered~ : EffortKind,
    given~ : EffortKind,
  )
  /// The kind is not a built-in kind, and the project does not declare it.
  UnknownEffortKind(
    name~ : String,
    accepted~ : ReadOnlyArray[String],
    reason~ : String?,
  )
  /// The command names a feature push that no record of the project has.
  NoNewFeaturePush(effort_id~ : EffortId, accepted~ : ReadOnlyArray[String])
  /// The link does not say that work contributes to a milestone.
  InvalidMilestoneLink(reason~ : String)
  /// The project does not have exactly one active document of the milestone.
  UnknownMilestone(milestone_id~ : MilestoneId, reason~ : String)
  LinkAlreadyExists(link_id~ : LinkId)
  LinkNotFound(link_id~ : LinkId)
  LinkAlreadyRemoved(link_id~ : LinkId)
  FactNotFound(fact_id~ : FactId)
  DuplicateFactId(fact_id~ : FactId)
}

///|
pub fn LedgerLinkRejection::message(self : LedgerLinkRejection) -> String {
  match self {
    CrossProjectBoundary(expected_project~, actual_project~) =>
      "Cross-project boundary violation: stream belongs to project '\{expected_project.to_string()}', not '\{actual_project.to_string()}'."
    EffortAlreadyExists(effort_id~) =>
      "Effort '\{effort_id}' already exists in this project."
    EffortKindMismatch(effort_id~, registered~, given~) =>
      "Effort '\{effort_id}' has the kind '\{registered.label()}' and not '\{given.label()}'."
    UnknownEffortKind(name~, accepted~, reason~) => {
      let detail = match reason {
        Some(text) => " \{text}"
        None => ""
      }
      "The project has no kind of effort '\{name}'. The accepted kinds are: \{accepted.iter().join(", ")}.\{detail}"
    }
    NoNewFeaturePush(effort_id~, accepted~) =>
      "The kind 'feature-push' accepts no new effort, and the project has no feature push '\{effort_id}'. Use 'epic' or 'campaign'. The accepted kinds are: \{accepted.iter().join(", ")}."
    InvalidMilestoneLink(reason~) | UnknownMilestone(reason~, ..) => reason
    LinkAlreadyExists(link_id~) =>
      "Link '\{link_id}' already exists with different endpoints or relation."
    LinkNotFound(link_id~) =>
      "Link '\{link_id}' does not exist in this project."
    LinkAlreadyRemoved(link_id~) => "Link '\{link_id}' is already removed."
    FactNotFound(fact_id~) =>
      "Fact '\{fact_id}' does not exist in this project."
    DuplicateFactId(fact_id~) =>
      "Fact '\{fact_id}' has already been recorded in this project."
  }
}

///|
/// Lifecycle state of one recorded link (history is retained after removal).
#derive(Eq, Debug)
pub(all) enum LinkLifecycle {
  Active
  Removed(
    removed_fact_id~ : FactId,
    removed_at~ : @app.UnixMillis,
    producer~ : ProducerRef,
    rationale~ : Rationale,
  )
}

///|
/// Immutable projected record of a registered planning effort.
#derive(Eq, Debug)
pub struct EffortRecord {
  priv fact_id : FactId
  priv project : @app.ProjectId
  priv effort_id : EffortId
  priv kind : EffortKind
  priv title : DiscoveryTitle
  priv provenance : ObservationProvenance
}

///|
pub fn EffortRecord::fact_id(self : EffortRecord) -> FactId {
  self.fact_id
}

///|
pub fn EffortRecord::project(self : EffortRecord) -> @app.ProjectId {
  self.project
}

///|
pub fn EffortRecord::effort_id(self : EffortRecord) -> EffortId {
  self.effort_id
}

///|
pub fn EffortRecord::kind(self : EffortRecord) -> EffortKind {
  self.kind
}

///|
pub fn EffortRecord::title(self : EffortRecord) -> DiscoveryTitle {
  self.title
}

///|
pub fn EffortRecord::provenance(self : EffortRecord) -> ObservationProvenance {
  self.provenance
}

///|
pub fn EffortRecord::entity_ref(self : EffortRecord) -> LedgerEntityRef {
  Effort(project=self.project, effort_id=self.effort_id, kind=self.kind)
}

///|
/// Immutable projected record of one relationship link and its lifecycle.
#derive(Eq, Debug)
pub struct LinkRecord {
  priv fact_id : FactId
  priv link_id : LinkId
  priv from_ref : LedgerEntityRef
  priv to_ref : LedgerEntityRef
  priv relation : LinkRelation
  priv lifecycle : LinkLifecycle
  priv provenance : ObservationProvenance
}

///|
pub fn LinkRecord::fact_id(self : LinkRecord) -> FactId {
  self.fact_id
}

///|
pub fn LinkRecord::link_id(self : LinkRecord) -> LinkId {
  self.link_id
}

///|
pub fn LinkRecord::from_ref(self : LinkRecord) -> LedgerEntityRef {
  self.from_ref
}

///|
pub fn LinkRecord::to_ref(self : LinkRecord) -> LedgerEntityRef {
  self.to_ref
}

///|
pub fn LinkRecord::relation(self : LinkRecord) -> LinkRelation {
  self.relation
}

///|
pub fn LinkRecord::lifecycle(self : LinkRecord) -> LinkLifecycle {
  self.lifecycle
}

///|
pub fn LinkRecord::provenance(self : LinkRecord) -> ObservationProvenance {
  self.provenance
}

///|
/// Immutable projected record of one observation fact.
#derive(Eq, Debug)
pub struct ObservationRecord {
  priv fact_id : FactId
  priv observation : LedgerObservationPayload
  priv provenance : ObservationProvenance
}

///|
pub fn ObservationRecord::fact_id(self : ObservationRecord) -> FactId {
  self.fact_id
}

///|
pub fn ObservationRecord::observation(
  self : ObservationRecord,
) -> LedgerObservationPayload {
  self.observation
}

///|
pub fn ObservationRecord::provenance(
  self : ObservationRecord,
) -> ObservationProvenance {
  self.provenance
}

///|
/// Immutable projected record of a correction or dispute fact.
#derive(Eq, Debug)
pub struct CorrectionRecord {
  priv fact_id : FactId
  priv corrects_fact : FactId
  priv resolution : CorrectionResolution
  priv provenance : ObservationProvenance
}

///|
pub fn CorrectionRecord::fact_id(self : CorrectionRecord) -> FactId {
  self.fact_id
}

///|
pub fn CorrectionRecord::corrects_fact(self : CorrectionRecord) -> FactId {
  self.corrects_fact
}

///|
pub fn CorrectionRecord::resolution(
  self : CorrectionRecord,
) -> CorrectionResolution {
  self.resolution
}

///|
pub fn CorrectionRecord::provenance(
  self : CorrectionRecord,
) -> ObservationProvenance {
  self.provenance
}

///|
/// Discrepancy exposed when a recorded claim conflicts with authoritative forge
/// evidence or an explicit dispute. A discrepancy NEVER authorizes any workflow
/// gate (`can_authorize_gate` is always `false`).
#derive(Eq, Debug)
pub struct ObservationDiscrepancy {
  priv subject : LedgerEntityRef
  priv claim_fact_id : FactId
  priv authoritative_fact_id : FactId?
  priv reason : String
}

///|
pub fn ObservationDiscrepancy::subject(
  self : ObservationDiscrepancy,
) -> LedgerEntityRef {
  self.subject
}

///|
pub fn ObservationDiscrepancy::claim_fact_id(
  self : ObservationDiscrepancy,
) -> FactId {
  self.claim_fact_id
}

///|
pub fn ObservationDiscrepancy::authoritative_fact_id(
  self : ObservationDiscrepancy,
) -> FactId? {
  self.authoritative_fact_id
}

///|
pub fn ObservationDiscrepancy::reason(self : ObservationDiscrepancy) -> String {
  self.reason
}

///|
/// A discrepancy or dispute can NEVER authorize a workflow gate.
pub fn ObservationDiscrepancy::can_authorize_gate(
  _self : ObservationDiscrepancy,
) -> Bool {
  false
}

///|
/// Projected summary of a release's goal outcome and linked post-release
/// feedback discoveries.
#derive(Eq, Debug)
pub struct ReleaseOutcomeSummary {
  priv release : ReleaseRef
  priv delivered_revision : DiscoveryRevisionRef?
  priv outcome : GoalOutcomeStatus
  priv feedback_discoveries : ReadOnlyArray[DiscoveryId]
}

///|
/// Qualified release reference for this outcome summary.
pub fn ReleaseOutcomeSummary::release(
  self : ReleaseOutcomeSummary,
) -> ReleaseRef {
  self.release
}

///|
/// Delivered discovery revision linked to this release, when recorded.
pub fn ReleaseOutcomeSummary::delivered_revision(
  self : ReleaseOutcomeSummary,
) -> DiscoveryRevisionRef? {
  self.delivered_revision
}

///|
pub fn ReleaseOutcomeSummary::outcome(
  self : ReleaseOutcomeSummary,
) -> GoalOutcomeStatus {
  self.outcome
}

///|
pub fn ReleaseOutcomeSummary::feedback_discoveries(
  self : ReleaseOutcomeSummary,
) -> ReadOnlyArray[DiscoveryId] {
  self.feedback_discoveries
}

///|
/// Immutable folded projection of one project's relationship, observation, and
/// correction stream.
#derive(Eq, Debug)
pub struct LedgerLinkState {
  priv project : @app.ProjectId
  priv efforts : ReadOnlyArray[EffortRecord]
  priv links : ReadOnlyArray[LinkRecord]
  /// The removals whose link did not come yet. In the shared journal, a person
  /// can publish the removal of a link before the link.
  priv early_removals : ReadOnlyArray[(LinkId, LinkLifecycle)]
  priv observations : ReadOnlyArray[ObservationRecord]
  priv corrections : ReadOnlyArray[CorrectionRecord]
  priv known_facts : ReadOnlyArray[FactId]
  priv fact_sequences : ReadOnlyArray[(FactId, Int64)]
  priv set_aside_markers : ReadOnlyArray[PositionedSetAsideMarker]
  priv last_sequence : Int64
}

///|
/// Initial empty link graph state scoped to `project`.
pub fn LedgerLinkState::initial(project : @app.ProjectId) -> LedgerLinkState {
  {
    project,
    efforts: [],
    links: [],
    early_removals: [],
    observations: [],
    corrections: [],
    known_facts: [],
    fact_sequences: [],
    set_aside_markers: [],
    last_sequence: 0L,
  }
}

///|
pub fn LedgerLinkState::project(self : LedgerLinkState) -> @app.ProjectId {
  self.project
}

///|
pub fn LedgerLinkState::efforts(
  self : LedgerLinkState,
) -> ReadOnlyArray[EffortRecord] {
  self.efforts
}

///|
pub fn LedgerLinkState::links(
  self : LedgerLinkState,
) -> ReadOnlyArray[LinkRecord] {
  self.links
}

///|
/// Returns only currently active links (excluding both explicitly removed links
/// and `LinkAdded` facts that have been retracted or superseded by an effective
/// correction). Full creation and removal history remains preserved in `links()`.
pub fn LedgerLinkState::active_links(
  self : LedgerLinkState,
) -> ReadOnlyArray[LinkRecord] {
  let inactive = self.retracted_or_superseded_set()
  ReadOnlyArray::from_array(
    self.links
    .iter()
    .filter(l => l.lifecycle is Active && !inactive.contains(l.fact_id))
    .collect(),
  )
}

///|
pub fn LedgerLinkState::observations(
  self : LedgerLinkState,
) -> ReadOnlyArray[ObservationRecord] {
  self.observations
}

///|
pub fn LedgerLinkState::corrections(
  self : LedgerLinkState,
) -> ReadOnlyArray[CorrectionRecord] {
  self.corrections
}

///|
pub fn LedgerLinkState::last_sequence(self : LedgerLinkState) -> Int64 {
  self.last_sequence
}

///|
pub fn LedgerLinkState::set_aside_markers(
  self : LedgerLinkState,
) -> ReadOnlyArray[PositionedSetAsideMarker] {
  self.set_aside_markers
}

///|
/// Returns the 1-based stream sequence at which `fact_id` was recorded, if
/// present in this link stream.
pub fn LedgerLinkState::fact_sequence(
  self : LedgerLinkState,
  fact_id : FactId,
) -> Int64? {
  for pair in self.fact_sequences {
    if pair.0 == fact_id {
      return Some(pair.1)
    }
  }
  None
}

///|
fn observation_subject_display(obs : LedgerObservationPayload) -> String {
  match obs {
    PullRequestStateObserved(pr~, ..) => pr.to_entity_ref().display()
    RunOutcomeObserved(run~, ..) => run.to_entity_ref().display()
    ReleasePublished(release~, ..) => release.to_entity_ref().display()
    OutcomeAssessed(subject~, ..) => subject.display()
    ReleaseFeedbackRecorded(release~, ..) => release.to_entity_ref().display()
  }
}

///|
/// Returns `true` if there are no set-aside markers in this link stream, or if
/// `fact_id` was recorded after the latest set-aside marker (`RPR-3`, `P1-3`).
fn LedgerLinkState::is_recorded_after_latest_marker(
  self : LedgerLinkState,
  fact_id : FactId,
) -> Bool {
  if self.set_aside_markers.is_empty() {
    return true
  }
  let latest = self.set_aside_markers[self.set_aside_markers.length() - 1]
  match self.fact_sequence(fact_id) {
    Some(seq) => seq > latest.sequence()
    None => false
  }
}

///|
/// Checks whether any evidence reference cites a fact or entity subject
/// recorded in `g_links` before a set-aside marker (`RPR-3`, finding 5). A
/// lost record after that fact may have disputed or withdrawn it; recording a
/// new fact after the marker and citing the new record (or updating the
/// subject's observation after the marker) satisfies this check.
pub fn LedgerLinkState::check_evidence_against_markers(
  self : LedgerLinkState,
  evidence_refs : ArrayView[EvidenceRef],
) -> Result[Unit, String] {
  if self.set_aside_markers.is_empty() {
    return Ok(())
  }
  let latest = self.set_aside_markers[self.set_aside_markers.length() - 1]
  // Track the latest stream sequence observed for each entity subject (PR,
  // run, release, outcome subject, link, and effort) so entity-style evidence
  // references are refused when their only records pre-date the marker, and
  // permitted once a fresh record is recorded after the marker (`P1-3`).
  let inactive = self.retracted_or_superseded_set()
  let latest_subject_seq : Map[String, Int64] = Map([])
  fn record_subject(subj : String, seq : Int64) -> Unit {
    match latest_subject_seq.get(subj) {
      Some(prev) if prev >= seq => ()
      _ => latest_subject_seq[subj] = seq
    }
  }
  for obs in self.observations {
    if !inactive.contains(obs.fact_id) &&
      self.fact_sequence(obs.fact_id) is Some(seq) {
      record_subject(observation_subject_display(obs.observation), seq)
    }
  }
  for link in self.links {
    if link.lifecycle is Active &&
      !inactive.contains(link.fact_id) &&
      self.fact_sequence(link.fact_id) is Some(seq) {
      record_subject("link:\{link.link_id.as_str()}", seq)
    }
  }
  for effort in self.efforts {
    if !inactive.contains(effort.fact_id) &&
      self.fact_sequence(effort.fact_id) is Some(seq) {
      record_subject(effort.entity_ref().display(), seq)
      record_subject("effort:\{effort.effort_id.as_str()}", seq)
    }
  }
  for ev in evidence_refs {
    let raw = ev.as_str()
    for pair in self.fact_sequences {
      let (fid, seq) = pair
      if seq < latest.sequence() && evidence_matches_token(raw, fid.as_str()) {
        return Err(
          "Evidence '\{fid.as_str()}' was recorded at position \{seq}, before set-aside marker at position \{latest.sequence()} (repair '\{latest.marker().repair_id().as_str()}'), which may have disputed or withdrawn it. Record a new fact after the marker and cite that new record first.",
        )
      }
    }
    for subj, max_seq in latest_subject_seq {
      if max_seq < latest.sequence() && evidence_matches_token(raw, subj) {
        return Err(
          "Evidence for '\{subj}' was last recorded at position \{max_seq}, before set-aside marker at position \{latest.sequence()} (repair '\{latest.marker().repair_id().as_str()}'), which may have disputed or withdrawn it. Record a new observation after the marker first.",
        )
      }
    }
  }
  Ok(())
}

///|
pub fn LedgerLinkState::find_effort(
  self : LedgerLinkState,
  effort_id : EffortId,
) -> EffortRecord? {
  for e in self.efforts {
    if e.effort_id == effort_id {
      return Some(e)
    }
  }
  None
}

///|
pub fn LedgerLinkState::find_link(
  self : LedgerLinkState,
  link_id : LinkId,
) -> LinkRecord? {
  for l in self.links {
    if l.link_id == link_id {
      return Some(l)
    }
  }
  None
}

///|
pub fn LedgerLinkState::has_fact(
  self : LedgerLinkState,
  fact_id : FactId,
) -> Bool {
  self.known_facts.contains(fact_id)
}

///|
/// Applies one `LedgerLinkEvent` with sequence number `seq`.
pub fn LedgerLinkState::apply_event(
  self : LedgerLinkState,
  seq : Int64,
  event : LedgerLinkEvent,
) -> LedgerLinkState {
  match event {
    EffortRegistered(fact_id~, project~, effort_id~, kind~, title~, provenance~) => {
      // Replace an existing effort entry with the same `effort_id` when
      // re-confirmed after a set-aside marker (`P1-1`), keeping `efforts`
      // deduplicated while preserving full `known_facts`/`fact_sequences`.
      let efforts : Array[EffortRecord] = []
      let mut replaced = false
      for e in self.efforts {
        if e.effort_id == effort_id {
          efforts.push({ fact_id, project, effort_id, kind, title, provenance, })
          replaced = true
        } else {
          efforts.push(e)
        }
      }
      if !replaced {
        efforts.push({ fact_id, project, effort_id, kind, title, provenance, })
      }
      let known = self.known_facts.iter().collect()
      known.push(fact_id)
      let fseqs = self.fact_sequences.iter().collect()
      fseqs.push((fact_id, seq))
      {
        ..self,
        efforts: ReadOnlyArray::from_array(efforts),
        known_facts: ReadOnlyArray::from_array(known),
        fact_sequences: ReadOnlyArray::from_array(fseqs),
        last_sequence: seq,
      }
    }
    LinkAdded(fact_id~, link_id~, from_ref~, to_ref~, relation~, provenance~) => {
      // One removal is for one link, so a later link with the same identifier
      // is active.
      let early_removals = self.early_removals.iter().collect()
      let lifecycle = match
        early_removals.search_by(removal => removal.0 == link_id) {
        Some(index) => early_removals.remove(index).1
        None => Active
      }
      let new_rec : LinkRecord = {
        fact_id,
        link_id,
        from_ref,
        to_ref,
        relation,
        lifecycle,
        provenance,
      }
      // If re-confirming an active identical link after a set-aside marker
      // (`P1-1`), refresh its `LinkRecord` in place so `active_links()` never
      // emits duplicate entries for the same `link_id`.
      let links : Array[LinkRecord] = []
      let mut replaced = false
      for l in self.links {
        if l.link_id == link_id &&
          l.lifecycle is Active &&
          lifecycle is Active &&
          l.from_ref == from_ref &&
          l.to_ref == to_ref &&
          l.relation == relation {
          links.push(new_rec)
          replaced = true
        } else {
          links.push(l)
        }
      }
      if !replaced {
        links.push(new_rec)
      }
      let known = self.known_facts.iter().collect()
      known.push(fact_id)
      let fseqs = self.fact_sequences.iter().collect()
      fseqs.push((fact_id, seq))
      {
        ..self,
        links: ReadOnlyArray::from_array(links),
        early_removals: ReadOnlyArray::from_array(early_removals),
        known_facts: ReadOnlyArray::from_array(known),
        fact_sequences: ReadOnlyArray::from_array(fseqs),
        last_sequence: seq,
      }
    }
    LinkRemoved(fact_id~, link_id~, provenance~) => {
      let lifecycle : LinkLifecycle = Removed(
        removed_fact_id=fact_id,
        removed_at=provenance.observed_at(),
        producer=provenance.producer(),
        rationale=provenance.rationale(),
      )
      let links = self.links
        .iter()
        .map(l => if l.link_id == link_id { { ..l, lifecycle, } } else { l })
        .collect()
      let early_removals = self.early_removals.iter().collect()
      if !self.links.iter().any(l => l.link_id == link_id) {
        early_removals.push((link_id, lifecycle))
      }
      let known = self.known_facts.iter().collect()
      known.push(fact_id)
      let fseqs = self.fact_sequences.iter().collect()
      fseqs.push((fact_id, seq))
      {
        ..self,
        links: ReadOnlyArray::from_array(links),
        early_removals: ReadOnlyArray::from_array(early_removals),
        known_facts: ReadOnlyArray::from_array(known),
        fact_sequences: ReadOnlyArray::from_array(fseqs),
        last_sequence: seq,
      }
    }
    ObservationRecorded(fact_id~, observation~, provenance~) => {
      let observations = self.observations.iter().collect()
      observations.push({ fact_id, observation, provenance, })
      let known = self.known_facts.iter().collect()
      known.push(fact_id)
      let fseqs = self.fact_sequences.iter().collect()
      fseqs.push((fact_id, seq))
      {
        ..self,
        observations: ReadOnlyArray::from_array(observations),
        known_facts: ReadOnlyArray::from_array(known),
        fact_sequences: ReadOnlyArray::from_array(fseqs),
        last_sequence: seq,
      }
    }
    FactCorrected(fact_id~, corrects_fact~, resolution~, provenance~) => {
      let corrections = self.corrections.iter().collect()
      corrections.push({ fact_id, corrects_fact, resolution, provenance, })
      let known = self.known_facts.iter().collect()
      known.push(fact_id)
      let fseqs = self.fact_sequences.iter().collect()
      fseqs.push((fact_id, seq))
      {
        ..self,
        corrections: ReadOnlyArray::from_array(corrections),
        known_facts: ReadOnlyArray::from_array(known),
        fact_sequences: ReadOnlyArray::from_array(fseqs),
        last_sequence: seq,
      }
    }
    RecordSetAside(marker~) => {
      let markers = self.set_aside_markers.iter().collect()
      let positioned = PositionedSetAsideMarker(sequence=seq, marker~) catch {
        _ => abort("link stream sequence is positive")
      }
      markers.push(positioned)
      {
        ..self,
        set_aside_markers: ReadOnlyArray::from_array(markers),
        last_sequence: seq,
      }
    }
  }
}

///|
/// Applies one `StoredLinkEvent` with strict monotonic sequence checking.
pub fn LedgerLinkState::apply_checked(
  self : LedgerLinkState,
  stored : StoredLinkEvent,
) -> LedgerLinkState raise WorkflowLedgerError {
  let seq = stored.sequence
  if seq <= self.last_sequence {
    raise InvalidEventOrder(
      sequence=seq,
      reason="link stream sequence \{seq} is not greater than previous sequence \{self.last_sequence}",
    )
  }
  self.apply_event(seq, stored.event)
}

///|
/// Folds an ordered slice of `StoredLinkEvent`s with strict sequence checking.
pub fn LedgerLinkState::fold_checked(
  project : @app.ProjectId,
  events : ArrayView[StoredLinkEvent],
) -> LedgerLinkState raise WorkflowLedgerError {
  let mut state = LedgerLinkState::initial(project)
  for ev in events {
    state = state.apply_checked(ev)
  }
  state
}

///|
/// Resolves which correction facts are currently effective in chronological
/// order, excluding any correction that has itself been retracted or superseded
/// by a later effective correction (handled in O(N) reverse pass over the
/// chronological correction DAG).
fn LedgerLinkState::effective_corrections(
  self : LedgerLinkState,
) -> ReadOnlyArray[CorrectionRecord] {
  let cancelled : Map[FactId, Unit] = Map([])
  let rev_effective : Array[CorrectionRecord] = []
  let mut i = self.corrections.length() - 1
  while i >= 0 {
    let c = self.corrections[i]
    if !cancelled.contains(c.fact_id) {
      rev_effective.push(c)
      if c.resolution is Retracted || c.resolution is Superseded {
        cancelled[c.corrects_fact] = ()
      }
    }
    i -= 1
  }
  ReadOnlyArray::from_array(rev_effective.rev())
}

///|
/// Returns the set of fact IDs that have been explicitly retracted or superseded
/// by an effective correction fact.
fn LedgerLinkState::retracted_or_superseded_set(
  self : LedgerLinkState,
) -> Map[FactId, Unit] {
  let inactive : Map[FactId, Unit] = Map([])
  for c in self.effective_corrections() {
    if c.resolution is Retracted || c.resolution is Superseded {
      inactive[c.corrects_fact] = ()
    }
  }
  inactive
}

///|
/// Returns the set of fact IDs explicitly marked `Disputed` by an effective
/// correction (and not subsequently retracted/superseded).
fn LedgerLinkState::explicitly_disputed_set(
  self : LedgerLinkState,
  inactive : Map[FactId, Unit],
) -> Map[FactId, Unit] {
  let disputed : Map[FactId, Unit] = Map([])
  for c in self.effective_corrections() {
    if c.resolution is Disputed(..) && !inactive.contains(c.corrects_fact) {
      disputed[c.corrects_fact] = ()
    }
  }
  disputed
}

///|
/// Returns the latest active (non-retracted, non-superseded, non-disputed)
/// authoritative forge observation for each qualified pull request.
fn LedgerLinkState::latest_active_auth_pr_states(
  self : LedgerLinkState,
  inactive : Map[FactId, Unit],
  explicitly_disputed : Map[FactId, Unit],
) -> Map[PullRequestRef, (FactId, PullRequestObservedState)] {
  let latest_auth : Map[PullRequestRef, (FactId, PullRequestObservedState)] = Map([],
  )
  for obs in self.observations {
    if obs.observation
      is PullRequestStateObserved(pr~, state~, authoritative=true) &&
      !inactive.contains(obs.fact_id) &&
      !explicitly_disputed.contains(obs.fact_id) {
      latest_auth[pr] = (obs.fact_id, state)
    }
  }
  latest_auth
}

///|
/// Returns all open discrepancies between active non-authoritative claims and
/// active authoritative forge evidence, plus explicit `Disputed` corrections
/// whose target facts have not been retracted or superseded.
pub fn LedgerLinkState::discrepancies(
  self : LedgerLinkState,
) -> ReadOnlyArray[ObservationDiscrepancy] {
  let out : Array[ObservationDiscrepancy] = []
  let inactive = self.retracted_or_superseded_set()
  let explicitly_disputed = self.explicitly_disputed_set(inactive)
  let latest_auth = self.latest_active_auth_pr_states(
    inactive, explicitly_disputed,
  )
  // 1. Automatic detection of conflicting active PullRequestStateObserved claims
  //    vs latest active authoritative forge evidence for the same qualified PR.
  for obs in self.observations {
    if obs.observation
      is PullRequestStateObserved(pr~, state=claimed, authoritative=false) &&
      !inactive.contains(obs.fact_id) {
      if latest_auth.get(pr) is Some((auth_fact, auth_state)) &&
        auth_state != claimed {
        let claim_label = match claimed {
          Open => "Open"
          Merged => "Merged"
          ClosedUnmerged => "ClosedUnmerged"
        }
        let auth_label = match auth_state {
          Open => "Open"
          Merged => "Merged"
          ClosedUnmerged => "ClosedUnmerged"
        }
        out.push({
          subject: pr.to_entity_ref(),
          claim_fact_id: obs.fact_id,
          authoritative_fact_id: Some(auth_fact),
          reason: "Recorded claim '\{claim_label}' conflicts with authoritative forge state '\{auth_label}'",
        })
      }
    }
  }
  // 2. Explicit effective `Disputed` corrections on facts not retracted or superseded.
  for corr in self.effective_corrections() {
    if corr.resolution is Disputed(authoritative_fact~) &&
      !inactive.contains(corr.corrects_fact) {
      let already = out.iter().any(d => d.claim_fact_id == corr.corrects_fact)
      if !already {
        let subject = self.subject_of_fact(corr.corrects_fact)
        out.push({
          subject,
          claim_fact_id: corr.corrects_fact,
          authoritative_fact_id: authoritative_fact,
          reason: corr.provenance.rationale().as_str(),
        })
      }
    }
  }
  ReadOnlyArray::from_array(out)
}

///|
fn LedgerLinkState::subject_of_fact(
  self : LedgerLinkState,
  fact_id : FactId,
) -> LedgerEntityRef {
  for obs in self.observations {
    if obs.fact_id == fact_id {
      match obs.observation {
        PullRequestStateObserved(pr~, ..) => return pr.to_entity_ref()
        RunOutcomeObserved(run~, ..) => return run.to_entity_ref()
        ReleasePublished(release~, ..) => return release.to_entity_ref()
        OutcomeAssessed(subject~, ..) => return subject
        ReleaseFeedbackRecorded(release~, ..) => return release.to_entity_ref()
      }
    }
  }
  for l in self.links {
    if l.fact_id == fact_id {
      return l.from_ref
    }
  }
  for e in self.efforts {
    if e.fact_id == fact_id {
      return e.entity_ref()
    }
  }
  Artifact(
    project=self.project,
    source=SourceAuthorityId("ledger:fact") catch {
      _ => abort("ledger:fact is valid")
    },
    source_ref=SourceRef(fact_id.as_str()) catch {
      _ => abort("fact_id is valid SourceRef")
    },
  )
}

///|
/// Computes the full set of disputed, retracted, or superseded fact IDs once
/// so projections avoid repeated O(N^2) discrepancy scans.
fn LedgerLinkState::inactive_or_disputed_fact_set(
  self : LedgerLinkState,
) -> Map[FactId, Unit] {
  let blocked = self.retracted_or_superseded_set()
  for d in self.discrepancies() {
    blocked[d.claim_fact_id] = ()
  }
  blocked
}

///|
/// Returns `true` if `fact_id` is currently disputed, retracted, or superseded.
pub fn LedgerLinkState::is_disputed_or_retracted(
  self : LedgerLinkState,
  fact_id : FactId,
) -> Bool {
  self.inactive_or_disputed_fact_set().contains(fact_id)
}

///|
fn is_fact_id_boundary_char(c : Char) -> Bool {
  (c >= 'a' && c <= 'z') ||
  (c >= 'A' && c <= 'Z') ||
  (c >= '0' && c <= '9') ||
  c == '_' ||
  c == '-' ||
  c == '.' ||
  c == ':'
}

///|
/// Boundary-aware token check: matches `raw == token`, `raw == "fact:<token>"`,
/// or a structured occurrence of `token` in `raw` delimited by non-identifier
/// characters (such as `/`, whitespace, or URI punctuation) so `"obs-1"` never
/// falsely matches `"obs-10"`.
fn evidence_matches_token(raw : String, token : String) -> Bool {
  if raw == token || raw == "fact:\{token}" {
    return true
  }
  let hay = raw.to_array()
  let needle = token.to_array()
  let n_len = needle.length()
  if n_len == 0 || hay.length() < n_len {
    return false
  }
  for start in 0..<=(hay.length() - n_len) {
    let mut matched = true
    for j in 0..<n_len {
      if hay[start + j] != needle[j] {
        matched = false
        break
      }
    }
    if matched {
      let left_ok = if start == 0 {
        true
      } else {
        let prev = hay[start - 1]
        prev == '/' || prev == ':' || !is_fact_id_boundary_char(prev)
      }
      let right_ok = if start + n_len == hay.length() {
        true
      } else {
        !is_fact_id_boundary_char(hay[start + n_len])
      }
      if left_ok && right_ok {
        return true
      }
    }
  }
  false
}

///|
/// Returns `Some(fact_id)` when `evidence_ref` cites a disputed or retracted
/// fact, a dispute/retraction correction's own fact ID, or an entity with an
/// open discrepancy in this project's link stream; otherwise returns `None`.
/// A disputed or retracted fact can NEVER authorize a workflow gate.
pub fn LedgerLinkState::references_disputed_fact(
  self : LedgerLinkState,
  evidence_ref : EvidenceRef,
) -> FactId? {
  let raw = evidence_ref.as_str()
  let discs = self.discrepancies()
  for d in discs {
    if evidence_matches_token(raw, d.claim_fact_id.as_str()) {
      return Some(d.claim_fact_id)
    }
    if evidence_matches_token(raw, d.subject.display()) {
      return Some(d.claim_fact_id)
    }
  }
  for c in self.effective_corrections() {
    if c.resolution is Disputed(..) || c.resolution is Retracted {
      if evidence_matches_token(raw, c.corrects_fact.as_str()) {
        return Some(c.corrects_fact)
      }
      if evidence_matches_token(raw, c.fact_id.as_str()) {
        return Some(c.fact_id)
      }
    }
  }
  None
}

///|
/// Collects the transitive set of active contributing entities feeding into
/// `root_effort` (including nested campaigns/efforts, work items, runs, and
/// produced artifacts/PRs), deduplicated by qualified identity.
fn LedgerLinkState::reachable_entities_for_effort(
  self : LedgerLinkState,
  effort_id : EffortId,
) -> Array[LedgerEntityRef] {
  guard self.find_effort(effort_id) is Some(effort) else { return [] }
  self.work_graph().reachable(effort.entity_ref())
}

///|
/// Returns all active `EffortRecord`s that `entity` contributes to (directly or
/// transitively through nested groups).
pub fn LedgerLinkState::groups_for_entity(
  self : LedgerLinkState,
  entity : LedgerEntityRef,
) -> ReadOnlyArray[EffortRecord] {
  let out : Array[EffortRecord] = []
  let graph = self.work_graph()
  let key = entity.work_key()
  for e in self.efforts {
    if graph
      .reachable(e.entity_ref())
      .iter()
      .any(found => found.work_key() == key) {
      out.push(e)
    }
  }
  ReadOnlyArray::from_array(out)
}

///|
/// Distinct work items belonging to `effort_id` across all overlapping paths.
pub fn LedgerLinkState::distinct_work_items_for_effort(
  self : LedgerLinkState,
  effort_id : EffortId,
) -> ReadOnlyArray[WorkItemKey] {
  let out : Array[WorkItemKey] = []
  for entity in self.reachable_entities_for_effort(effort_id) {
    if entity is WorkItem(work_item_id~, ..) && !out.contains(work_item_id) {
      out.push(work_item_id)
    }
  }
  ReadOnlyArray::from_array(out)
}

///|
/// Distinct live runs linked to `effort_id` across all overlapping paths
/// (preserving all attempts without modifying live run parents).
pub fn LedgerLinkState::distinct_runs_for_effort(
  self : LedgerLinkState,
  effort_id : EffortId,
) -> ReadOnlyArray[@app.LiveRunId] {
  let out : Array[@app.LiveRunId] = []
  for entity in self.reachable_entities_for_effort(effort_id) {
    if entity is LiveRun(run_id~, ..) && !out.contains(run_id) {
      out.push(run_id)
    }
  }
  ReadOnlyArray::from_array(out)
}

///|
/// Distinct pull requests linked to `effort_id` across all overlapping paths
/// and repositories (PR #12 in `org/lib` and PR #12 in `org/cli` remain distinct;
/// PR #12 linked via two campaigns counts once).
pub fn LedgerLinkState::distinct_pull_requests_for_effort(
  self : LedgerLinkState,
  effort_id : EffortId,
) -> ReadOnlyArray[LedgerEntityRef] {
  let out : Array[LedgerEntityRef] = []
  for entity in self.reachable_entities_for_effort(effort_id) {
    if entity is PullRequest(..) && !out.contains(entity) {
      out.push(entity)
    }
  }
  ReadOnlyArray::from_array(out)
}

///|
/// Evaluates whether `pr` is currently merged using the latest active
/// authoritative forge observation (when present) or otherwise the latest
/// active undisputed claim. Retracted, superseded, and disputed facts are
/// excluded, and a newer authoritative `Open`/`ClosedUnmerged` overrides an
/// earlier `Merged`.
pub fn LedgerLinkState::is_pull_request_merged_undisputed(
  self : LedgerLinkState,
  pr : PullRequestRef,
) -> Bool {
  self.pull_request_states().get(pr.to_entity_ref().work_key()) is Some(Merged)
}

///|
/// Distinct count of undisputed merged pull requests contributing to `effort_id`.
pub fn LedgerLinkState::distinct_merged_prs_for_effort(
  self : LedgerLinkState,
  effort_id : EffortId,
) -> ReadOnlyArray[LedgerEntityRef] {
  let states = self.pull_request_states()
  ReadOnlyArray::from_array(
    self
    .distinct_pull_requests_for_effort(effort_id)
    .iter()
    .filter(pr => states.get(pr.work_key()) is Some(Merged))
    .collect(),
  )
}

///|
/// Returns the active (non-disputed, non-retracted, non-superseded) observed
/// outcomes recorded for `run_id`.
pub fn LedgerLinkState::outcomes_for_run(
  self : LedgerLinkState,
  run_id : @app.LiveRunId,
) -> ReadOnlyArray[RunObservedOutcome] {
  let blocked = self.inactive_or_disputed_fact_set()
  let out : Array[RunObservedOutcome] = []
  for obs in self.observations {
    if obs.observation is RunOutcomeObserved(run~, outcome~) &&
      run.run_id() == run_id &&
      !blocked.contains(obs.fact_id) {
      out.push(outcome)
    }
  }
  ReadOnlyArray::from_array(out)
}

///|
/// Returns the explicit goal outcome of `subject` (`Unknown` when no active
/// non-retracted, non-superseded assessment has been recorded, even after
/// release or merge).
pub fn LedgerLinkState::goal_outcome_for(
  self : LedgerLinkState,
  subject : LedgerEntityRef,
) -> GoalOutcomeStatus {
  self.latest_outcome(subject).map(outcome => outcome.status).unwrap_or(Unknown)
}

///|
/// Summarizes every active recorded release with its latest delivered intent
/// revision, explicit goal outcome (`Unknown` until assessed), and linked
/// feedback discoveries.
pub fn LedgerLinkState::release_outcomes(
  self : LedgerLinkState,
) -> ReadOnlyArray[ReleaseOutcomeSummary] {
  let blocked = self.inactive_or_disputed_fact_set()
  let releases : Array[(ReleaseRef, DiscoveryRevisionRef?)] = []
  for obs in self.observations {
    if obs.observation is ReleasePublished(release~, delivered_revision~) &&
      !blocked.contains(obs.fact_id) {
      let mut found_idx = -1
      for idx, pair in releases {
        if pair.0 == release {
          found_idx = idx
          break
        }
      }
      if found_idx < 0 {
        releases.push((release, delivered_revision))
      } else if delivered_revision is Some(_) {
        releases[found_idx] = (release, delivered_revision)
      }
    }
  }
  let out : Array[ReleaseOutcomeSummary] = []
  for pair in releases {
    let (release, delivered_revision) = pair
    let feedback : Array[DiscoveryId] = []
    for obs in self.observations {
      if obs.observation
        is ReleaseFeedbackRecorded(release=r, followup_discovery~, ..) &&
        r == release &&
        !blocked.contains(obs.fact_id) &&
        !feedback.contains(followup_discovery) {
        feedback.push(followup_discovery)
      }
    }
    let mut status : GoalOutcomeStatus = Unknown
    let rel_entity = release.to_entity_ref()
    for obs in self.observations {
      if obs.observation is OutcomeAssessed(subject=s, status=st, ..) &&
        s == rel_entity &&
        !blocked.contains(obs.fact_id) {
        status = st
      }
    }
    out.push({
      release,
      delivered_revision,
      outcome: status,
      feedback_discoveries: ReadOnlyArray::from_array(feedback),
    })
  }
  ReadOnlyArray::from_array(out)
}

///|
fn check_project_boundary(
  expected : @app.ProjectId,
  actual : @app.ProjectId,
) -> LedgerLinkRejection? {
  if expected != actual {
    Some(CrossProjectBoundary(expected_project=expected, actual_project=actual))
  } else {
    None
  }
}

///|
fn validate_observation_projects(
  project : @app.ProjectId,
  observation : LedgerObservationPayload,
) -> LedgerLinkRejection? {
  match observation {
    PullRequestStateObserved(pr~, ..) =>
      check_project_boundary(project, pr.project())
    RunOutcomeObserved(run~, ..) =>
      check_project_boundary(project, run.project())
    ReleasePublished(release~, delivered_revision~) => {
      if check_project_boundary(project, release.project()) is Some(err) {
        return Some(err)
      }
      if delivered_revision is Some(rev) {
        return check_project_boundary(project, rev.project())
      }
      None
    }
    OutcomeAssessed(subject~, ..) =>
      check_project_boundary(project, subject.project())
    ReleaseFeedbackRecorded(release~, ..) =>
      check_project_boundary(project, release.project())
  }
}

///|
/// Refuses a command that names an entity of another project.
fn command_project_error(
  project : @app.ProjectId,
  command : LedgerLinkCommand,
) -> LedgerLinkRejection? {
  match command {
    RegisterEffort(project=actual, ..) =>
      check_project_boundary(project, actual)
    AddLink(from_ref~, to_ref~, ..) =>
      match check_project_boundary(project, from_ref.project()) {
        Some(err) => Some(err)
        None => check_project_boundary(project, to_ref.project())
      }
    RecordObservation(observation~, ..) =>
      validate_observation_projects(project, observation)
    RemoveLink(..) | CorrectFact(..) => None
  }
}

///|
/// Pure decider for one project's relationship, observation, and correction
/// stream. Enforces project boundaries, unique fact IDs, idempotent suppression
/// of repeated identical facts, preserved removal history, and
/// provenance-tracked corrections. `kinds` gives the kinds of effort that the
/// project declares. Without it, only the built-in kinds are accepted for an
/// effort that the project did not register. `milestones` gives the milestone
/// documents, and a new record can name only an active one. A command that
/// repeats a record stays accepted when its document is gone.
pub fn decide_links(
  state : LedgerLinkState,
  command : LedgerLinkCommand,
  kinds~ : EffortKinds = EffortKinds(),
  milestones~ : MilestoneDocuments = MilestoneDocuments(),
) -> Result[ReadOnlyArray[LedgerLinkEvent], LedgerLinkRejection] {
  if command_project_error(state.project, command) is Some(err) {
    return Err(err)
  }
  if milestone_link_error(command) is Some(err) {
    return Err(err)
  }
  let command = match state.with_known_kinds(command, kinds) {
    Ok(known) => known
    Err(rejection) => return Err(rejection)
  }
  match state.decide_known(command) {
    Ok(events) if !events.is_empty() =>
      match milestones.record_error(command) {
        Some(err) => Err(err)
        None => Ok(events)
      }
    answer => answer
  }
}

///|
/// Decides the commands in their order, each one on the links that the earlier
/// ones give. When the ledger refuses one command, there is no event for any of
/// them.
pub fn decide_all_links(
  state : LedgerLinkState,
  commands : ReadOnlyArray[LedgerLinkCommand],
  kinds~ : EffortKinds = EffortKinds(),
  milestones~ : MilestoneDocuments = MilestoneDocuments(),
) -> Result[ReadOnlyArray[LedgerLinkEvent], LedgerLinkRejection] {
  let events : Array[LedgerLinkEvent] = []
  let mut current = state
  for command in commands {
    match decide_links(current, command, kinds~, milestones~) {
      Err(rejection) => return Err(rejection)
      Ok(decided) =>
        for event in decided {
          current = current.apply_event(current.last_sequence + 1L, event)
          events.push(event)
        }
    }
  }
  Ok(ReadOnlyArray::from_array(events))
}

///|
/// The decision for a command with the kinds that the ledger stores.
fn LedgerLinkState::decide_known(
  state : LedgerLinkState,
  command : LedgerLinkCommand,
) -> Result[ReadOnlyArray[LedgerLinkEvent], LedgerLinkRejection] {
  match command {
    RegisterEffort(fact_id~, project~, effort_id~, kind~, title~, provenance~) => {
      if state.find_effort(effort_id) is Some(existing) {
        let same_def = existing.kind == kind && existing.title == title
        if same_def && !state.is_recorded_after_latest_marker(existing.fact_id) {
          // Permit post-marker re-confirmation of an identical effort (`P1-1`).
          if state.has_fact(fact_id) {
            return Err(DuplicateFactId(fact_id~))
          }
          return Ok([
            EffortRegistered(
              fact_id~,
              project~,
              effort_id~,
              kind~,
              title~,
              provenance~,
            ),
          ])
        }
        // Idempotent re-registration of the exact same effort definition
        if same_def &&
          existing.provenance.source() == provenance.source() &&
          existing.provenance.source_revision() == provenance.source_revision() {
          return Ok([])
        }
        return Err(EffortAlreadyExists(effort_id~))
      }
      if state.has_fact(fact_id) {
        return Err(DuplicateFactId(fact_id~))
      }
      Ok([
        EffortRegistered(
          fact_id~,
          project~,
          effort_id~,
          kind~,
          title~,
          provenance~,
        ),
      ])
    }
    AddLink(fact_id~, link_id~, from_ref~, to_ref~, relation~, provenance~) => {
      // Idempotent suppression if the exact same active semantic link from the
      // same source + source_revision already exists (excluding retracted or
      // superseded link facts, and only when recorded after any set-aside marker).
      let inactive = state.retracted_or_superseded_set()
      for existing in state.links {
        if existing.lifecycle is Active &&
          !inactive.contains(existing.fact_id) &&
          state.is_recorded_after_latest_marker(existing.fact_id) &&
          existing.from_ref == from_ref &&
          existing.to_ref == to_ref &&
          existing.relation == relation &&
          existing.provenance.source() == provenance.source() &&
          existing.provenance.source_revision() == provenance.source_revision() {
          return Ok([])
        }
      }
      if state.find_link(link_id) is Some(existing) {
        let same_active = existing.lifecycle is Active &&
          !inactive.contains(existing.fact_id) &&
          existing.from_ref == from_ref &&
          existing.to_ref == to_ref &&
          existing.relation == relation
        if same_active {
          if state.is_recorded_after_latest_marker(existing.fact_id) {
            return Ok([])
          }
          // Re-confirming an active pre-marker link emits a new post-marker
          // `LinkAdded` event (`P1-1`).
        } else {
          return Err(LinkAlreadyExists(link_id~))
        }
      }
      if state.has_fact(fact_id) {
        return Err(DuplicateFactId(fact_id~))
      }
      Ok([
        LinkAdded(
          fact_id~,
          link_id~,
          from_ref~,
          to_ref~,
          relation~,
          provenance~,
        ),
      ])
    }
    RemoveLink(fact_id~, link_id~, provenance~) => {
      guard state.find_link(link_id) is Some(existing) else {
        return Err(LinkNotFound(link_id~))
      }
      if !(existing.lifecycle is Active) {
        return Err(LinkAlreadyRemoved(link_id~))
      }
      if state.has_fact(fact_id) {
        return Err(DuplicateFactId(fact_id~))
      }
      Ok([LinkRemoved(fact_id~, link_id~, provenance~)])
    }
    RecordObservation(fact_id~, observation~, provenance~) => {
      let inactive = state.retracted_or_superseded_set()
      // Suppress repeated identical active facts from the same source +
      // source_revision while permitting state cycles (e.g., Open ->
      // ClosedUnmerged -> Open) even when a default local revision is reused.
      let is_idempotent_dup = match observation {
        PullRequestStateObserved(pr~, authoritative~, ..) => {
          let mut latest : ObservationRecord? = None
          for existing in state.observations {
            if !inactive.contains(existing.fact_id) &&
              existing.observation
              is PullRequestStateObserved(pr=p, authoritative=a, ..) &&
              p == pr &&
              a == authoritative {
              latest = Some(existing)
            }
          }
          match latest {
            Some(last) =>
              state.is_recorded_after_latest_marker(last.fact_id) &&
              last.observation == observation &&
              last.provenance.source() == provenance.source() &&
              last.provenance.source_revision() == provenance.source_revision()
            None => false
          }
        }
        RunOutcomeObserved(run~, ..) => {
          let mut latest : ObservationRecord? = None
          for existing in state.observations {
            if !inactive.contains(existing.fact_id) &&
              existing.observation is RunOutcomeObserved(run=r, ..) &&
              r == run {
              latest = Some(existing)
            }
          }
          match latest {
            Some(last) =>
              state.is_recorded_after_latest_marker(last.fact_id) &&
              last.observation == observation &&
              last.provenance.source() == provenance.source() &&
              last.provenance.source_revision() == provenance.source_revision()
            None => false
          }
        }
        OutcomeAssessed(subject~, ..) => {
          let mut latest : ObservationRecord? = None
          for existing in state.observations {
            if !inactive.contains(existing.fact_id) &&
              existing.observation is OutcomeAssessed(subject=s, ..) &&
              s == subject {
              latest = Some(existing)
            }
          }
          match latest {
            Some(last) =>
              state.is_recorded_after_latest_marker(last.fact_id) &&
              last.observation == observation &&
              last.provenance.source() == provenance.source() &&
              last.provenance.source_revision() == provenance.source_revision()
            None => false
          }
        }
        ReleasePublished(..) | ReleaseFeedbackRecorded(..) => {
          let mut dup = false
          for existing in state.observations {
            if !inactive.contains(existing.fact_id) &&
              state.is_recorded_after_latest_marker(existing.fact_id) &&
              existing.observation == observation &&
              existing.provenance.source() == provenance.source() &&
              existing.provenance.source_revision() ==
              provenance.source_revision() {
              dup = true
              break
            }
          }
          dup
        }
      }
      if is_idempotent_dup {
        return Ok([])
      }
      if state.has_fact(fact_id) {
        return Err(DuplicateFactId(fact_id~))
      }
      Ok([ObservationRecorded(fact_id~, observation~, provenance~)])
    }
    CorrectFact(fact_id~, corrects_fact~, resolution~, provenance~) => {
      if !state.has_fact(corrects_fact) {
        return Err(FactNotFound(fact_id=corrects_fact))
      }
      if resolution is Disputed(authoritative_fact=Some(auth_fid)) &&
        !state.has_fact(auth_fid) {
        return Err(FactNotFound(fact_id=auth_fid))
      }
      // Suppress identical duplicate active correction from the same source + revision
      // (only when recorded after the latest set-aside marker, `P1-3`).
      for existing in state.effective_corrections() {
        if state.is_recorded_after_latest_marker(existing.fact_id) &&
          existing.corrects_fact == corrects_fact &&
          existing.resolution == resolution &&
          existing.provenance.source() == provenance.source() &&
          existing.provenance.source_revision() == provenance.source_revision() {
          return Ok([])
        }
      }
      if state.has_fact(fact_id) {
        return Err(DuplicateFactId(fact_id~))
      }
      Ok([FactCorrected(fact_id~, corrects_fact~, resolution~, provenance~)])
    }
  }
}
