///|
/// Immutable summary of a recorded review stored in `ChangeState`.
#derive(Eq, @debug.Debug)
pub struct RecordedReview {
  priv review_id : ReviewId
  priv kind : ReviewKind
  priv scope_id : ReviewScopeId
  priv revision : Revision
  priv reviewer : ReviewerIdentity
  priv finding_ids : ReadOnlyArray[FindingId]
}

///|
/// Return the review identifier.
pub fn RecordedReview::review_id(self : RecordedReview) -> ReviewId {
  self.review_id
}

///|
/// Return the review kind.
pub fn RecordedReview::kind(self : RecordedReview) -> ReviewKind {
  self.kind
}

///|
/// Return the logical review scope identifier.
pub fn RecordedReview::scope_id(self : RecordedReview) -> ReviewScopeId {
  self.scope_id
}

///|
/// Return the revision checked by this review.
pub fn RecordedReview::revision(self : RecordedReview) -> Revision {
  self.revision
}

///|
/// Return the reviewer identity.
pub fn RecordedReview::reviewer(self : RecordedReview) -> ReviewerIdentity {
  self.reviewer
}

///|
/// Return the identifiers of findings opened by this review.
pub fn RecordedReview::finding_ids(
  self : RecordedReview,
) -> ReadOnlyArray[FindingId] {
  self.finding_ids
}

///|
/// Immutable record of an owner authorization for an additional review round.
#derive(Eq, @debug.Debug)
pub struct ReviewAuthorization {
  priv kind : ReviewKind
  priv scope_id : ReviewScopeId
  priv authorized_by : OwnerIdentity
  priv reason : NonEmptyText
  priv consumed : Bool
}

///|
/// Return the authorized review kind.
pub fn ReviewAuthorization::kind(self : ReviewAuthorization) -> ReviewKind {
  self.kind
}

///|
/// Return the authorized logical review scope.
pub fn ReviewAuthorization::scope_id(
  self : ReviewAuthorization,
) -> ReviewScopeId {
  self.scope_id
}

///|
/// Return the attesting owner identity.
pub fn ReviewAuthorization::authorized_by(
  self : ReviewAuthorization,
) -> OwnerIdentity {
  self.authorized_by
}

///|
/// Return the recorded reason for this authorization.
pub fn ReviewAuthorization::reason(self : ReviewAuthorization) -> NonEmptyText {
  self.reason
}

///|
/// Return whether this authorization has already been consumed by a review.
pub fn ReviewAuthorization::is_consumed(self : ReviewAuthorization) -> Bool {
  self.consumed
}

///|
/// Lifecycle state of a tracked finding.
#derive(Eq, @debug.Debug)
pub(all) enum FindingStatus {
  Open
  Closed(evidence_id~ : EvidenceId, note~ : String)
}

///|
/// Immutable tracked finding inside `ChangeState`.
#derive(Eq, @debug.Debug)
pub struct TrackedFinding {
  priv opened : FindingOpened
  priv source_review : ReviewKind
  priv status : FindingStatus
}

///|
/// Return the opening details of this finding.
pub fn TrackedFinding::opened(self : TrackedFinding) -> FindingOpened {
  self.opened
}

///|
/// Return the review kind that opened this finding.
pub fn TrackedFinding::source_review(self : TrackedFinding) -> ReviewKind {
  self.source_review
}

///|
/// Return the current lifecycle status of this finding.
pub fn TrackedFinding::status(self : TrackedFinding) -> FindingStatus {
  self.status
}

///|
/// Immutable recorded evidence item inside `ChangeState`.
#derive(Eq, @debug.Debug)
pub struct RecordedEvidence {
  priv evidence_id : EvidenceId
  priv check_name : CheckName
  priv kind : RecordedEvidenceKind
  priv revision : Revision
  priv input_digest : InputDigest
  priv target_env : String
  priv command_or_location : String
  priv addresses_findings : ReadOnlyArray[FindingId]
  priv addresses_situations : ReadOnlyArray[SituationId]
  priv outcome : EvidenceOutcome
}

///|
/// Return the evidence identifier.
pub fn RecordedEvidence::evidence_id(self : RecordedEvidence) -> EvidenceId {
  self.evidence_id
}

///|
/// Return the check name.
pub fn RecordedEvidence::check_name(self : RecordedEvidence) -> CheckName {
  self.check_name
}

///|
/// Return the recorded evidence kind.
pub fn RecordedEvidence::kind(self : RecordedEvidence) -> RecordedEvidenceKind {
  self.kind
}

///|
/// Return the checked revision.
pub fn RecordedEvidence::revision(self : RecordedEvidence) -> Revision {
  self.revision
}

///|
/// Return the recorded input digest.
pub fn RecordedEvidence::input_digest(self : RecordedEvidence) -> InputDigest {
  self.input_digest
}

///|
/// Return the target environment string.
pub fn RecordedEvidence::target_env(self : RecordedEvidence) -> String {
  self.target_env
}

///|
/// Return the command or inspected location string.
pub fn RecordedEvidence::command_or_location(self : RecordedEvidence) -> String {
  self.command_or_location
}

///|
/// Return the findings addressed by this evidence item.
pub fn RecordedEvidence::addresses_findings(
  self : RecordedEvidence,
) -> ReadOnlyArray[FindingId] {
  self.addresses_findings
}

///|
/// Return the situations addressed by this evidence item.
pub fn RecordedEvidence::addresses_situations(
  self : RecordedEvidence,
) -> ReadOnlyArray[SituationId] {
  self.addresses_situations
}

///|
/// Return the recorded outcome.
pub fn RecordedEvidence::outcome(self : RecordedEvidence) -> EvidenceOutcome {
  self.outcome
}

///|
/// Lifecycle state of a tracked delivery situation.
#derive(Eq, @debug.Debug)
pub(all) enum SituationStatus {
  Open
  Escalated(reason~ : EscalationReason)
  Resolved(resolution~ : SituationResolution)
}

///|
/// Immutable tracked delivery situation inside `ChangeState`.
#derive(Eq, @debug.Debug)
pub struct TrackedSituation {
  priv situation_id : SituationId
  priv kind : SituationKind
  priv summary : NonEmptyText
  priv input_digest : InputDigest
  priv check_name : CheckName?
  priv status : SituationStatus
  priv loop_blocked_digest : InputDigest?
  priv consecutive_failures_digest : InputDigest?
  priv consecutive_failures_count : Int32
}

///|
/// Return the situation identifier.
pub fn TrackedSituation::situation_id(self : TrackedSituation) -> SituationId {
  self.situation_id
}

///|
/// Return the situation kind.
pub fn TrackedSituation::kind(self : TrackedSituation) -> SituationKind {
  self.kind
}

///|
/// Return the situation summary text.
pub fn TrackedSituation::summary(self : TrackedSituation) -> NonEmptyText {
  self.summary
}

///|
/// Return the opening input digest of this situation.
pub fn TrackedSituation::input_digest(self : TrackedSituation) -> InputDigest {
  self.input_digest
}

///|
/// Return the optional associated check name.
pub fn TrackedSituation::check_name(self : TrackedSituation) -> CheckName? {
  self.check_name
}

///|
/// Return the current lifecycle status of this situation.
pub fn TrackedSituation::status(self : TrackedSituation) -> SituationStatus {
  self.status
}

///|
/// Return the input digest currently blocked by a `NonConvergingLoop` escalation, if any.
pub fn TrackedSituation::loop_blocked_digest(
  self : TrackedSituation,
) -> InputDigest? {
  self.loop_blocked_digest
}

///|
/// Return the count of consecutive failed attempts on `digest`.
pub fn TrackedSituation::consecutive_failures_on(
  self : TrackedSituation,
  digest : InputDigest,
) -> Int32 {
  match self.consecutive_failures_digest {
    Some(d) if d == digest => self.consecutive_failures_count
    _ => 0
  }
}

///|
/// Immutable tracked finding exception inside `ChangeState`.
#derive(Eq, @debug.Debug)
pub struct TrackedException {
  priv exception_id : ExceptionId
  priv finding_id : FindingId
  priv scope : NonEmptyText
  priv rationale : NonEmptyText
  priv evidence_ref : NonEmptyText
  priv authorized_by : OwnerIdentity
  priv author_actor : ReviewerIdentity
  priv check_name : CheckName
  priv input_digest : InputDigest
  priv recorded_at_ms : Int64
  priv expires_at_ms : Int64?
  priv invalidation_reason : ExceptionInvalidationReason?
  priv invalidated_at_ms : Int64?
}

///|
/// Return the exception identifier.
pub fn TrackedException::exception_id(self : TrackedException) -> ExceptionId {
  self.exception_id
}

///|
/// Return the waived finding identifier.
pub fn TrackedException::finding_id(self : TrackedException) -> FindingId {
  self.finding_id
}

///|
/// Return the scope description of this exception.
pub fn TrackedException::scope(self : TrackedException) -> NonEmptyText {
  self.scope
}

///|
/// Return the recorded rationale.
pub fn TrackedException::rationale(self : TrackedException) -> NonEmptyText {
  self.rationale
}

///|
/// Return the evidence reference recorded with this exception.
pub fn TrackedException::evidence_ref(self : TrackedException) -> NonEmptyText {
  self.evidence_ref
}

///|
/// Return the independent owner identity that authorized this exception.
pub fn TrackedException::authorized_by(
  self : TrackedException,
) -> OwnerIdentity {
  self.authorized_by
}

///|
/// Return the finding author identity recorded for independence checks.
pub fn TrackedException::author_actor(
  self : TrackedException,
) -> ReviewerIdentity {
  self.author_actor
}

///|
/// Return the check name to which this exception's scope is bound.
pub fn TrackedException::check_name(self : TrackedException) -> CheckName {
  self.check_name
}

///|
/// Return the input digest recorded when this exception was approved.
pub fn TrackedException::input_digest(self : TrackedException) -> InputDigest {
  self.input_digest
}

///|
/// Return the epoch millisecond timestamp when this exception was recorded.
pub fn TrackedException::recorded_at_ms(self : TrackedException) -> Int64 {
  self.recorded_at_ms
}

///|
/// Return the optional epoch millisecond expiration timestamp.
pub fn TrackedException::expires_at_ms(self : TrackedException) -> Int64? {
  self.expires_at_ms
}

///|
/// Return the explicit invalidation reason when permanently invalidated.
pub fn TrackedException::invalidation_reason(
  self : TrackedException,
) -> ExceptionInvalidationReason? {
  self.invalidation_reason
}

///|
/// Return the explicit invalidation timestamp when permanently invalidated.
pub fn TrackedException::invalidated_at_ms(self : TrackedException) -> Int64? {
  self.invalidated_at_ms
}

///|
/// Return whether an explicit `ExceptionInvalidated` event has permanently
/// invalidated this exception.
pub fn TrackedException::is_permanently_invalidated(
  self : TrackedException,
) -> Bool {
  self.invalidation_reason is Some(_)
}

///|
/// Evaluated pairing of a `TrackedException` and its `ExceptionStatus` at one
/// replay point `(current_inputs, now_ms)`.
#derive(Eq, @debug.Debug)
pub struct EvaluatedException {
  priv exception : TrackedException
  priv status : ExceptionStatus
}

///|
/// Return the underlying `TrackedException`.
pub fn EvaluatedException::exception(
  self : EvaluatedException,
) -> TrackedException {
  self.exception
}

///|
/// Return the evaluated `ExceptionStatus`.
pub fn EvaluatedException::status(self : EvaluatedException) -> ExceptionStatus {
  self.status
}

///|
/// Folded state of an opened or closed change.
#derive(Eq, @debug.Debug)
pub struct ActiveChange {
  priv change_id : ChangeId
  priv base_branch : BranchName
  priv openspec_change : ChangeId?
  priv required_checks : RequiredCheckSet
  priv loop_threshold : LoopThreshold
  priv reviews : ReadOnlyArray[RecordedReview]
  priv authorizations : ReadOnlyArray[ReviewAuthorization]
  priv findings : ReadOnlyArray[TrackedFinding]
  priv evidences : ReadOnlyArray[RecordedEvidence]
  priv situations : ReadOnlyArray[TrackedSituation]
  priv exceptions : ReadOnlyArray[TrackedException]
  priv event_count : Int32
  priv loop_escalation_count : Int32
}

///|
/// Return the change identifier.
pub fn ActiveChange::change_id(self : ActiveChange) -> ChangeId {
  self.change_id
}

///|
/// Return the base branch name.
pub fn ActiveChange::base_branch(self : ActiveChange) -> BranchName {
  self.base_branch
}

///|
/// Return the optional OpenSpec change identifier.
pub fn ActiveChange::openspec_change(self : ActiveChange) -> ChangeId? {
  self.openspec_change
}

///|
/// Return the configured required checks.
pub fn ActiveChange::required_checks(self : ActiveChange) -> RequiredCheckSet {
  self.required_checks
}

///|
/// Return the configured loop-breaker threshold.
pub fn ActiveChange::loop_threshold(self : ActiveChange) -> LoopThreshold {
  self.loop_threshold
}

///|
/// Return all recorded reviews in append order.
pub fn ActiveChange::reviews(
  self : ActiveChange,
) -> ReadOnlyArray[RecordedReview] {
  self.reviews
}

///|
/// Return all owner review authorizations in append order.
pub fn ActiveChange::authorizations(
  self : ActiveChange,
) -> ReadOnlyArray[ReviewAuthorization] {
  self.authorizations
}

///|
/// Return all tracked findings in append order.
pub fn ActiveChange::findings(
  self : ActiveChange,
) -> ReadOnlyArray[TrackedFinding] {
  self.findings
}

///|
/// Return all recorded evidence items in append order.
pub fn ActiveChange::evidences(
  self : ActiveChange,
) -> ReadOnlyArray[RecordedEvidence] {
  self.evidences
}

///|
/// Return all tracked situations in append order.
pub fn ActiveChange::situations(
  self : ActiveChange,
) -> ReadOnlyArray[TrackedSituation] {
  self.situations
}

///|
/// Return all tracked finding exceptions in append order.
pub fn ActiveChange::exceptions(
  self : ActiveChange,
) -> ReadOnlyArray[TrackedException] {
  self.exceptions
}

///|
/// Return the total number of persisted events folded into this change.
pub fn ActiveChange::event_count(self : ActiveChange) -> Int32 {
  self.event_count
}

///|
/// Return the total number of `NonConvergingLoop` escalations recorded.
pub fn ActiveChange::loop_escalation_count(self : ActiveChange) -> Int32 {
  self.loop_escalation_count
}

///|
/// Folded lifecycle state of one change event stream.
#derive(Eq, @debug.Debug)
pub(all) enum ChangeState {
  Unopened
  Open(ActiveChange)
  Closed(ActiveChange, ChangeCloseOutcome)
}

///|
fn find_evidence(
  evidences : ReadOnlyArray[RecordedEvidence],
  evidence_id : EvidenceId,
) -> RecordedEvidence? {
  for ev in evidences {
    if ev.evidence_id == evidence_id {
      return Some(ev)
    }
  }
  None
}

///|
fn latest_evidence_for_check(
  evidences : ReadOnlyArray[RecordedEvidence],
  check_name : CheckName,
) -> RecordedEvidence? {
  let mut latest : RecordedEvidence? = None
  for ev in evidences {
    if ev.check_name == check_name {
      latest = Some(ev)
    }
  }
  latest
}

///|
fn find_finding(
  findings : ReadOnlyArray[TrackedFinding],
  finding_id : FindingId,
) -> TrackedFinding? {
  for f in findings {
    if f.opened.finding_id() == finding_id {
      return Some(f)
    }
  }
  None
}

///|
fn find_situation(
  situations : ReadOnlyArray[TrackedSituation],
  situation_id : SituationId,
) -> TrackedSituation? {
  for s in situations {
    if s.situation_id == situation_id {
      return Some(s)
    }
  }
  None
}

///|
fn find_exception(
  exceptions : ReadOnlyArray[TrackedException],
  exception_id : ExceptionId,
) -> TrackedException? {
  for ex in exceptions {
    if ex.exception_id == exception_id {
      return Some(ex)
    }
  }
  None
}

///|
/// Shared admission check for recording a finding exception, used identically
/// by both `decide_open` and `validate_replayed_event`.
fn validate_record_exception(
  active : ActiveChange,
  owner_policy : OwnerPolicy,
  exception_id : ExceptionId,
  finding_id : FindingId,
  authorized_by : OwnerIdentity,
  author_actor : ReviewerIdentity,
  recorded_at_ms : Int64,
  expires_at_ms : Int64?,
) -> Result[Unit, FactoryRejection] {
  if find_exception(active.exceptions, exception_id) is Some(_) {
    return Err(DuplicateExceptionId(exception_id~))
  }
  if find_finding(active.findings, finding_id) is None {
    return Err(FindingNotFound(finding_id~))
  }
  if !owner_policy.permits(authorized_by) {
    return Err(UnauthorizedOwner(owner=authorized_by))
  }
  if authorized_by.as_string() == author_actor.as_string() {
    return Err(
      ExceptionRequiresIndependentApprover(authorized_by~, author_actor~),
    )
  }
  match expires_at_ms {
    Some(exp) if exp <= recorded_at_ms =>
      return Err(InvalidExceptionExpiry(recorded_at_ms~, expires_at_ms=exp))
    _ => ()
  }
  Ok(())
}

///|
/// Shared admission check for invalidating a finding exception, used
/// identically by both `decide_open` and `validate_replayed_event`.
fn validate_invalidate_exception(
  active : ActiveChange,
  owner_policy : OwnerPolicy,
  exception_id : ExceptionId,
  reason : ExceptionInvalidationReason,
) -> Result[Unit, FactoryRejection] {
  let tracked = match find_exception(active.exceptions, exception_id) {
    None => return Err(ExceptionNotFound(exception_id~))
    Some(ex) => ex
  }
  match reason {
    Revoked(by~, ..) if !owner_policy.permits(by) =>
      return Err(UnauthorizedOwner(owner=by))
    _ => ()
  }
  if tracked.is_permanently_invalidated() {
    return Err(ExceptionAlreadyInvalidated(exception_id~))
  }
  Ok(())
}

///|
fn has_review_id(
  reviews : ReadOnlyArray[RecordedReview],
  review_id : ReviewId,
) -> Bool {
  for r in reviews {
    if r.review_id == review_id {
      return true
    }
  }
  false
}

///|
fn has_completed_review_for_scope(
  reviews : ReadOnlyArray[RecordedReview],
  kind : ReviewKind,
  scope_id : ReviewScopeId,
) -> Bool {
  for r in reviews {
    if r.kind == kind && r.scope_id == scope_id {
      return true
    }
  }
  false
}

///|
fn has_unconsumed_authorization(
  authorizations : ReadOnlyArray[ReviewAuthorization],
  kind : ReviewKind,
  scope_id : ReviewScopeId,
) -> Bool {
  for a in authorizations {
    if a.kind == kind && a.scope_id == scope_id && !a.consumed {
      return true
    }
  }
  false
}

///|
fn contains_finding_id(
  ids : ReadOnlyArray[FindingId],
  target : FindingId,
) -> Bool {
  for id in ids {
    if id == target {
      return true
    }
  }
  false
}

///|
fn contains_situation_id(
  ids : ReadOnlyArray[SituationId],
  target : SituationId,
) -> Bool {
  for id in ids {
    if id == target {
      return true
    }
  }
  false
}

///|
/// Verify that `evidence` is `Passed`, matches `current_inputs`, and has not
/// been superseded by a later non-passing result for its check.
fn verify_fresh_passing_evidence(
  active : ActiveChange,
  evidence : RecordedEvidence,
  current_inputs : CurrentInputs,
) -> Result[Unit, FactoryRejection] {
  if !(evidence.outcome is Passed) {
    return Err(EvidenceDidNotPass(evidence_id=evidence.evidence_id))
  }
  let mut seen_target = false
  for ev in active.evidences {
    if ev.evidence_id == evidence.evidence_id {
      seen_target = true
    } else if seen_target && ev.check_name == evidence.check_name {
      if !(ev.outcome is Passed) {
        return Err(
          SupersededEvidence(
            evidence_id=evidence.evidence_id,
            check_name=evidence.check_name,
          ),
        )
      }
    }
  }
  match current_inputs.get(evidence.check_name) {
    None => Err(UnknownCurrentInputs(check_name=evidence.check_name))
    Some(current_digest) =>
      if current_digest != evidence.input_digest {
        Err(
          StaleEvidence(
            evidence_id=evidence.evidence_id,
            check_name=evidence.check_name,
            recorded_digest=evidence.input_digest,
            current_digest~,
          ),
        )
      } else {
        Ok(())
      }
  }
}

///|
/// Verify that `evidence` satisfies every closure requirement for `opened`:
/// addressed finding, expected check, evidence kind / discharged proof
/// obligation, behavioral reproduction provenance, and freshness.
fn verify_evidence_closes_finding(
  active : ActiveChange,
  opened : FindingOpened,
  evidence : RecordedEvidence,
  current_inputs : CurrentInputs,
) -> Result[Unit, FactoryRejection] {
  let finding_id = opened.finding_id()
  let evidence_id = evidence.evidence_id
  if !contains_finding_id(evidence.addresses_findings, finding_id) {
    return Err(EvidenceDoesNotAddressFinding(finding_id~, evidence_id~))
  }
  match opened.expected_check() {
    Some(expected) if expected != evidence.check_name =>
      return Err(EvidenceDoesNotAddressFinding(finding_id~, evidence_id~))
    _ => ()
  }
  match (opened.required_evidence(), evidence.kind) {
    (Structural, Structural) => ()
    (Behavioral(require_reproduction~), Behavioral(reproduced_before_fix~)) =>
      if require_reproduction {
        match reproduced_before_fix {
          None =>
            return Err(MissingReproductionReference(finding_id~, evidence_id~))
          Some(repro_id) =>
            match find_evidence(active.evidences, repro_id) {
              Some(repro) => {
                let is_behavioral_fail = repro.kind is Behavioral(..) &&
                  repro.outcome is Failed(..)
                let addresses_same = contains_finding_id(
                  repro.addresses_findings,
                  finding_id,
                )
                let check_ok = match opened.expected_check() {
                  Some(expected) => repro.check_name == expected
                  None => repro.check_name == evidence.check_name
                }
                if !is_behavioral_fail || !addresses_same || !check_ok {
                  return Err(
                    InvalidReproductionReference(reproduction_id=repro_id),
                  )
                }
              }
              None =>
                return Err(
                  InvalidReproductionReference(reproduction_id=repro_id),
                )
            }
        }
      }
    (Proof(obligation=expected_ob), Proof(obligation=actual_ob)) =>
      if expected_ob != actual_ob || !(evidence.outcome is Passed) {
        return Err(InsufficientEvidenceKind(finding_id~, evidence_id~))
      }
    _ => return Err(InsufficientEvidenceKind(finding_id~, evidence_id~))
  }
  verify_fresh_passing_evidence(active, evidence, current_inputs)
}

///|
/// Return whether a closed finding has fresh, non-superseded qualifying
/// evidence (either its recorded closing evidence or a later qualifying fresh
/// evidence item recorded for that finding).
fn has_fresh_closure_evidence(
  active : ActiveChange,
  opened : FindingOpened,
  recorded_closing_id : EvidenceId,
  current_inputs : CurrentInputs,
) -> Bool {
  match find_evidence(active.evidences, recorded_closing_id) {
    Some(ev) =>
      if verify_evidence_closes_finding(active, opened, ev, current_inputs)
        is Ok(_) {
        return true
      }
    None => ()
  }
  // Allow later fresh qualifying evidence recorded after the original closure to restore readiness.
  let mut seen_recorded = false
  for ev in active.evidences {
    if ev.evidence_id == recorded_closing_id {
      seen_recorded = true
    } else if seen_recorded {
      if verify_evidence_closes_finding(active, opened, ev, current_inputs)
        is Ok(_) {
        return true
      }
    }
  }
  false
}

///|
/// Pure pre-flight check telling callers whether an attempt against
/// `situation_id` on `input_digest` is currently allowed.
pub fn can_attempt(
  state : ChangeState,
  situation_id : SituationId,
  input_digest : InputDigest,
) -> AttemptDecision {
  match state {
    Unopened => Blocked(reason=ChangeNotOpen)
    Closed(_, _) => Blocked(reason=ChangeAlreadyClosed)
    Open(active) =>
      match find_situation(active.situations, situation_id) {
        None => Blocked(reason=SituationNotFound(situation_id~))
        Some(situation) =>
          match situation.status {
            Resolved(_) =>
              Blocked(reason=SituationAlreadyResolved(situation_id~))
            _ =>
              match situation.loop_blocked_digest {
                Some(blocked_digest) if blocked_digest == input_digest =>
                  Blocked(
                    reason=LoopBlockedUntilInputsChange(
                      situation_id~,
                      input_digest~,
                    ),
                  )
                _ => Allowed
              }
          }
      }
  }
}

///|
/// Evaluate the freshness of `check_name` from the latest recorded evidence in
/// `state` against `current_inputs`.
pub fn evaluate_check(
  state : ChangeState,
  check_name : CheckName,
  current_inputs : CurrentInputs,
) -> CheckFreshness {
  let active = match state {
    Unopened => return Missing
    Open(a) => a
    Closed(a, _) => a
  }
  match latest_evidence_for_check(active.evidences, check_name) {
    None => Missing
    Some(ev) =>
      match ev.outcome {
        Failed(detail~) => Failed(evidence_id=ev.evidence_id, detail~)
        Unresolved(reason~) => Unresolved(evidence_id=ev.evidence_id, reason~)
        Passed =>
          match current_inputs.get(check_name) {
            None => UnknownInputs(evidence_id=ev.evidence_id)
            Some(current_digest) =>
              if current_digest == ev.input_digest {
                Fresh(evidence_id=ev.evidence_id, digest=ev.input_digest)
              } else {
                Stale(
                  evidence_id=ev.evidence_id,
                  recorded_digest=ev.input_digest,
                  current_digest~,
                )
              }
          }
      }
  }
}

///|
fn evaluate_single_exception(
  ex : TrackedException,
  current_inputs : CurrentInputs,
  now_ms : Int64,
) -> ExceptionStatus {
  // Explicit ExceptionInvalidated events are permanent: reverting digests or
  // clock values never reactivates an explicitly invalidated exception.
  match (ex.invalidation_reason, ex.invalidated_at_ms) {
    (Some(Expired), Some(ts)) => return Expired(expired_at_ms=ts)
    (Some(Expired), None) =>
      return Expired(expired_at_ms=ex.expires_at_ms.unwrap_or(now_ms))
    (Some(ScopeChanged(new_digest~)), _) =>
      return InvalidatedByScopeChange(
        recorded_digest=ex.input_digest,
        current_digest=new_digest,
      )
    (Some(Revoked(by~, note~)), _) => return Revoked(by~, note~)
    (None, _) => ()
  }
  match ex.expires_at_ms {
    Some(exp) if now_ms >= exp => return Expired(expired_at_ms=exp)
    _ => ()
  }
  match current_inputs.get(ex.check_name) {
    None => UnknownInputs(check_name=ex.check_name)
    Some(curr) if curr != ex.input_digest =>
      InvalidatedByScopeChange(
        recorded_digest=ex.input_digest,
        current_digest=curr,
      )
    Some(_) => Active
  }
}

///|
/// Evaluate every tracked finding exception in `state` against `current_inputs`
/// and `now_ms`, preserving full historical records in append order.
pub fn evaluate_exceptions(
  state : ChangeState,
  current_inputs : CurrentInputs,
  now_ms~ : Int64 = 0L,
) -> ReadOnlyArray[EvaluatedException] {
  let active = match state {
    Unopened => return []
    Open(a) => a
    Closed(a, _) => a
  }
  let out : Array[EvaluatedException] = []
  for ex in active.exceptions {
    out.push({
      exception: ex,
      status: evaluate_single_exception(ex, current_inputs, now_ms),
    })
  }
  ReadOnlyArray::from_array(out)
}

///|
/// Evaluate landing readiness against the change's configured `RequiredCheckSet`
/// (plus any `extra_required_checks`), `current_inputs`, and `now_ms`.
pub fn evaluate_readiness(
  state : ChangeState,
  current_inputs : CurrentInputs,
  extra_required_checks~ : RequiredCheckSet = RequiredCheckSet::empty(),
  now_ms~ : Int64 = 0L,
) -> LandingReadiness {
  let active = match state {
    Unopened => return Blocked(reasons=[ChangeNotOpen])
    Open(a) => a
    Closed(a, _) => a
  }
  let evaluated_exceptions = evaluate_exceptions(state, current_inputs, now_ms~)
  let reasons : Array[LandingBlockReason] = []
  // 1. Findings: open blockers (unless covered by an Active exception) and
  // stale/superseded closure evidence.
  for finding in active.findings {
    let opened = finding.opened
    match finding.status {
      Open => {
        let mut has_active_exception = false
        let non_active : Array[EvaluatedException] = []
        for ev_ex in evaluated_exceptions {
          if ev_ex.exception.finding_id == opened.finding_id() {
            if ev_ex.status == Active {
              has_active_exception = true
            } else {
              non_active.push(ev_ex)
            }
          }
        }
        if !has_active_exception {
          if opened.severity() == Blocker {
            reasons.push(
              OpenBlockerFinding(
                finding_id=opened.finding_id(),
                closure_condition=opened.closure_condition(),
              ),
            )
          }
          for ev_ex in non_active {
            let ex_id = ev_ex.exception.exception_id
            let fid = opened.finding_id()
            match ev_ex.status {
              Active => ()
              Expired(expired_at_ms~) =>
                reasons.push(
                  ExpiredException(
                    exception_id=ex_id,
                    finding_id=fid,
                    expired_at_ms~,
                  ),
                )
              UnknownInputs(check_name~) =>
                reasons.push(
                  ExceptionInputsUnknown(
                    exception_id=ex_id,
                    finding_id=fid,
                    check_name~,
                  ),
                )
              InvalidatedByScopeChange(..) | Revoked(..) =>
                reasons.push(
                  InvalidatedException(
                    exception_id=ex_id,
                    finding_id=fid,
                    status=ev_ex.status,
                  ),
                )
            }
          }
        }
      }
      Closed(evidence_id~, ..) =>
        if !has_fresh_closure_evidence(
            active, opened, evidence_id, current_inputs,
          ) {
          match find_evidence(active.evidences, evidence_id) {
            Some(ev) =>
              reasons.push(
                StaleClosureEvidence(
                  finding_id=opened.finding_id(),
                  evidence_id~,
                  check_name=ev.check_name,
                ),
              )
            None =>
              reasons.push(
                OpenBlockerFinding(
                  finding_id=opened.finding_id(),
                  closure_condition=opened.closure_condition(),
                ),
              )
          }
        }
    }
  }
  // 2. Active situations: any open Blocker or any Escalated situation blocks landing.
  for situation in active.situations {
    match situation.status {
      Open =>
        if situation.kind == Blocker {
          reasons.push(
            OpenBlockerSituation(
              situation_id=situation.situation_id,
              summary=situation.summary,
            ),
          )
        }
      Escalated(reason~) =>
        reasons.push(
          EscalatedSituation(situation_id=situation.situation_id, reason~),
        )
      Resolved(_) => ()
    }
  }
  // 3. Required checks: union of change required checks and extra required checks.
  let combined_arr : Array[CheckName] = []
  for c in active.required_checks.checks() {
    combined_arr.push(c)
  }
  for c in extra_required_checks.checks() {
    combined_arr.push(c)
  }
  let all_required = RequiredCheckSet(ReadOnlyArray::from_array(combined_arr))
  for check_name in all_required.checks() {
    let status = evaluate_check(state, check_name, current_inputs)
    if !(status is Fresh(..)) {
      reasons.push(RequiredCheckNotFresh(check_name~, status~))
    }
  }
  if reasons.length() == 0 {
    Ready
  } else {
    Blocked(reasons=ReadOnlyArray::from_array(reasons))
  }
}

///|
fn decide_open(
  active : ActiveChange,
  cmd : FactoryCommand,
  owner_policy : OwnerPolicy,
) -> Result[ReadOnlyArray[FactoryEvent], FactoryRejection] {
  match cmd {
    OpenChange(..) => Err(ChangeAlreadyOpen)
    CloseChange(outcome~) => Ok([ChangeClosed(outcome~)])
    AuthorizeAdditionalReview(kind~, scope_id~, authorized_by~, reason~) => {
      if !owner_policy.permits(authorized_by) {
        return Err(UnauthorizedOwner(owner=authorized_by))
      }
      Ok([AdditionalReviewAuthorized(kind~, scope_id~, authorized_by~, reason~)])
    }
    RecordReview(review_id~, kind~, scope_id~, revision~, reviewer~, findings~) => {
      if has_review_id(active.reviews, review_id) {
        return Err(DuplicateReviewId(review_id~))
      }
      if has_completed_review_for_scope(active.reviews, kind, scope_id) &&
        !has_unconsumed_authorization(active.authorizations, kind, scope_id) {
        return Err(ReviewBudgetReached(kind~, scope_id~))
      }
      let seen_in_cmd : Array[FindingId] = []
      for f in findings {
        let fid = f.finding_id()
        if find_finding(active.findings, fid) is Some(_) {
          return Err(DuplicateFindingId(finding_id=fid))
        }
        for existing in seen_in_cmd {
          if existing == fid {
            return Err(DuplicateFindingId(finding_id=fid))
          }
        }
        seen_in_cmd.push(fid)
      }
      Ok([
        ReviewRecorded(
          review_id~,
          kind~,
          scope_id~,
          revision~,
          reviewer~,
          findings~,
        ),
      ])
    }
    RecordEvidence(
      evidence_id~,
      check_name~,
      kind~,
      revision~,
      input_digest~,
      target_env~,
      command_or_location~,
      addresses_findings~,
      addresses_situations~,
      outcome~,
    ) => {
      if find_evidence(active.evidences, evidence_id) is Some(_) {
        return Err(DuplicateEvidenceId(evidence_id~))
      }
      match kind {
        Behavioral(reproduced_before_fix=Some(repro_id)) =>
          match find_evidence(active.evidences, repro_id) {
            Some(repro) if repro.kind is Behavioral(..) &&
              repro.outcome is Failed(..) => ()
            _ =>
              return Err(InvalidReproductionReference(reproduction_id=repro_id))
          }
        _ => ()
      }
      Ok([
        EvidenceRecorded(
          evidence_id~,
          check_name~,
          kind~,
          revision~,
          input_digest~,
          target_env~,
          command_or_location~,
          addresses_findings~,
          addresses_situations~,
          outcome~,
        ),
      ])
    }
    CloseFinding(finding_id~, evidence_id~, current_inputs~, note~) => {
      let tracked = match find_finding(active.findings, finding_id) {
        None => return Err(FindingNotFound(finding_id~))
        Some(f) => f
      }
      match tracked.status {
        Open => ()
        Closed(evidence_id=prev_ev_id, ..) =>
          // Permit refreshing closure evidence when the previous closure is stale or superseded.
          if has_fresh_closure_evidence(
              active,
              tracked.opened,
              prev_ev_id,
              current_inputs,
            ) {
            return Err(FindingAlreadyClosed(finding_id~))
          }
      }
      let evidence = match find_evidence(active.evidences, evidence_id) {
        None => return Err(EvidenceNotFound(evidence_id~))
        Some(ev) => ev
      }
      match
        verify_evidence_closes_finding(
          active,
          tracked.opened,
          evidence,
          current_inputs,
        ) {
        Err(rej) => return Err(rej)
        Ok(_) => ()
      }
      Ok([FindingClosed(finding_id~, evidence_id~, note~)])
    }
    OpenSituation(situation_id~, kind~, summary~, input_digest~, check_name~) => {
      if find_situation(active.situations, situation_id) is Some(_) {
        return Err(DuplicateSituationId(situation_id~))
      }
      Ok([
        SituationOpened(
          situation_id~,
          kind~,
          summary~,
          input_digest~,
          check_name~,
        ),
      ])
    }
    RecordAttempt(situation_id~, input_digest~, outcome~) => {
      match can_attempt(Open(active), situation_id, input_digest) {
        Blocked(reason~) => return Err(reason)
        Allowed => ()
      }
      let situation = match find_situation(active.situations, situation_id) {
        None => return Err(SituationNotFound(situation_id~))
        Some(s) => s
      }
      match outcome {
        Passed(evidence_id~) =>
          match find_evidence(active.evidences, evidence_id) {
            None => return Err(EvidenceNotFound(evidence_id~))
            Some(ev) if !(ev.outcome is Passed) =>
              return Err(EvidenceDidNotPass(evidence_id~))
            Some(_) => ()
          }
        _ => ()
      }
      match outcome {
        Failed(_) => {
          let next_failures = situation.consecutive_failures_on(input_digest) +
            1
          if next_failures >= active.loop_threshold.to_int() {
            Ok([
              AttemptRecorded(situation_id~, input_digest~, outcome~),
              SituationEscalated(
                situation_id~,
                reason=NonConvergingLoop(failures=next_failures, input_digest~),
              ),
            ])
          } else {
            Ok([AttemptRecorded(situation_id~, input_digest~, outcome~)])
          }
        }
        _ => Ok([AttemptRecorded(situation_id~, input_digest~, outcome~)])
      }
    }
    EscalateSituation(situation_id~, reason~) => {
      if reason is NonConvergingLoop(..) {
        return Err(ManualLoopEscalationNotAllowed(situation_id~))
      }
      let situation = match find_situation(active.situations, situation_id) {
        None => return Err(SituationNotFound(situation_id~))
        Some(s) => s
      }
      if situation.status is Resolved(_) {
        return Err(SituationAlreadyResolved(situation_id~))
      }
      Ok([SituationEscalated(situation_id~, reason~)])
    }
    ResolveSituation(situation_id~, resolution~, current_inputs~) => {
      let situation = match find_situation(active.situations, situation_id) {
        None => return Err(SituationNotFound(situation_id~))
        Some(s) => s
      }
      if situation.status is Resolved(_) {
        return Err(SituationAlreadyResolved(situation_id~))
      }
      match resolution {
        ClosedByEvidence(evidence_id~) => {
          let evidence = match find_evidence(active.evidences, evidence_id) {
            None => return Err(EvidenceNotFound(evidence_id~))
            Some(ev) => ev
          }
          if situation.kind == Blocker &&
            !contains_situation_id(evidence.addresses_situations, situation_id) {
            return Err(
              EvidenceDoesNotAddressSituation(situation_id~, evidence_id~),
            )
          }
          match situation.check_name {
            Some(expected) if expected != evidence.check_name =>
              return Err(CheckMismatch(expected~, actual=evidence.check_name))
            _ => ()
          }
          match
            verify_fresh_passing_evidence(active, evidence, current_inputs) {
            Err(rej) => return Err(rej)
            Ok(_) => ()
          }
          Ok([SituationResolved(situation_id~, resolution~)])
        }
        Mitigated(_) =>
          if situation.kind == Blocker {
            Err(BlockerRequiresEvidenceOrWaiver(situation_id~))
          } else {
            Ok([SituationResolved(situation_id~, resolution~)])
          }
        WaivedByOwner(authorized_by~, ..) => {
          if !owner_policy.permits(authorized_by) {
            return Err(UnauthorizedOwner(owner=authorized_by))
          }
          Ok([SituationResolved(situation_id~, resolution~)])
        }
      }
    }
    RecordException(
      exception_id~,
      finding_id~,
      scope~,
      rationale~,
      evidence_ref~,
      authorized_by~,
      author_actor~,
      check_name~,
      input_digest~,
      recorded_at_ms~,
      expires_at_ms~,
    ) =>
      match
        validate_record_exception(
          active, owner_policy, exception_id, finding_id, authorized_by, author_actor,
          recorded_at_ms, expires_at_ms,
        ) {
        Err(rej) => Err(rej)
        Ok(_) =>
          Ok([
            ExceptionRecorded(
              exception_id~,
              finding_id~,
              scope~,
              rationale~,
              evidence_ref~,
              authorized_by~,
              author_actor~,
              check_name~,
              input_digest~,
              recorded_at_ms~,
              expires_at_ms~,
            ),
          ])
      }
    InvalidateException(exception_id~, reason~, invalidated_at_ms~) =>
      match
        validate_invalidate_exception(
          active, owner_policy, exception_id, reason,
        ) {
        Err(rej) => Err(rej)
        Ok(_) =>
          Ok([ExceptionInvalidated(exception_id~, reason~, invalidated_at_ms~)])
      }
  }
}

///|
fn evolve_state(state : ChangeState, event : FactoryEvent) -> ChangeState {
  match (state, event) {
    (
      Unopened,
      ChangeOpened(
        change_id~,
        base_branch~,
        openspec_change~,
        required_checks~,
        loop_threshold~,
      ),
    ) =>
      Open({
        change_id,
        base_branch,
        openspec_change,
        required_checks,
        loop_threshold,
        reviews: [],
        authorizations: [],
        findings: [],
        evidences: [],
        situations: [],
        exceptions: [],
        event_count: 1,
        loop_escalation_count: 0,
      })
    (Open(active), ChangeClosed(outcome~)) =>
      Closed({ ..active, event_count: active.event_count + 1, }, outcome)
    (
      Open(active),
      AdditionalReviewAuthorized(kind~, scope_id~, authorized_by~, reason~),
    ) => {
      let next_auths = active.authorizations.iter().collect()
      next_auths.push({
        kind,
        scope_id,
        authorized_by,
        reason,
        consumed: false,
      })
      Open({
        ..active,
        authorizations: ReadOnlyArray::from_array(next_auths),
        event_count: active.event_count + 1,
      })
    }
    (
      Open(active),
      ReviewRecorded(
        review_id~,
        kind~,
        scope_id~,
        revision~,
        reviewer~,
        findings~,
      ),
    ) => {
      let is_extra_round = has_completed_review_for_scope(
        active.reviews,
        kind,
        scope_id,
      )
      let mut consumed_one = false
      let next_auths : Array[ReviewAuthorization] = []
      for auth in active.authorizations {
        if is_extra_round &&
          !consumed_one &&
          auth.kind == kind &&
          auth.scope_id == scope_id &&
          !auth.consumed {
          consumed_one = true
          next_auths.push({ ..auth, consumed: true, })
        } else {
          next_auths.push(auth)
        }
      }
      let fids : Array[FindingId] = []
      let next_findings = active.findings.iter().collect()
      for opened in findings {
        fids.push(opened.finding_id())
        next_findings.push({ opened, source_review: kind, status: Open, })
      }
      let next_reviews = active.reviews.iter().collect()
      next_reviews.push({
        review_id,
        kind,
        scope_id,
        revision,
        reviewer,
        finding_ids: ReadOnlyArray::from_array(fids),
      })
      Open({
        ..active,
        reviews: ReadOnlyArray::from_array(next_reviews),
        authorizations: ReadOnlyArray::from_array(next_auths),
        findings: ReadOnlyArray::from_array(next_findings),
        event_count: active.event_count + 1,
      })
    }
    (Open(active), FindingClosed(finding_id~, evidence_id~, note~)) => {
      let next_findings : Array[TrackedFinding] = []
      for f in active.findings {
        if f.opened.finding_id() == finding_id {
          next_findings.push({ ..f, status: Closed(evidence_id~, note~), })
        } else {
          next_findings.push(f)
        }
      }
      Open({
        ..active,
        findings: ReadOnlyArray::from_array(next_findings),
        event_count: active.event_count + 1,
      })
    }
    (
      Open(active),
      EvidenceRecorded(
        evidence_id~,
        check_name~,
        kind~,
        revision~,
        input_digest~,
        target_env~,
        command_or_location~,
        addresses_findings~,
        addresses_situations~,
        outcome~,
      ),
    ) => {
      let next_ev = active.evidences.iter().collect()
      next_ev.push({
        evidence_id,
        check_name,
        kind,
        revision,
        input_digest,
        target_env,
        command_or_location,
        addresses_findings,
        addresses_situations,
        outcome,
      })
      Open({
        ..active,
        evidences: ReadOnlyArray::from_array(next_ev),
        event_count: active.event_count + 1,
      })
    }
    (
      Open(active),
      SituationOpened(
        situation_id~,
        kind~,
        summary~,
        input_digest~,
        check_name~,
      ),
    ) => {
      let next_sits = active.situations.iter().collect()
      next_sits.push({
        situation_id,
        kind,
        summary,
        input_digest,
        check_name,
        status: SituationStatus::Open,
        loop_blocked_digest: None,
        consecutive_failures_digest: None,
        consecutive_failures_count: 0,
      })
      Open({
        ..active,
        situations: ReadOnlyArray::from_array(next_sits),
        event_count: active.event_count + 1,
      })
    }
    (Open(active), AttemptRecorded(situation_id~, input_digest~, outcome~)) => {
      let next_sits : Array[TrackedSituation] = []
      for s in active.situations {
        if s.situation_id == situation_id {
          let (next_status, next_blocked) = match s.loop_blocked_digest {
            Some(blocked_d) if blocked_d != input_digest =>
              (SituationStatus::Open, None)
            other => (s.status, other)
          }
          let (next_digest, next_count) = match outcome {
            Failed(_) =>
              (Some(input_digest), s.consecutive_failures_on(input_digest) + 1)
            Progress(_) | Passed(_) => (None, 0)
          }
          next_sits.push({
            ..s,
            status: next_status,
            loop_blocked_digest: next_blocked,
            consecutive_failures_digest: next_digest,
            consecutive_failures_count: next_count,
          })
        } else {
          next_sits.push(s)
        }
      }
      Open({
        ..active,
        situations: ReadOnlyArray::from_array(next_sits),
        event_count: active.event_count + 1,
      })
    }
    (Open(active), SituationEscalated(situation_id~, reason~)) => {
      let next_sits : Array[TrackedSituation] = []
      for s in active.situations {
        if s.situation_id == situation_id {
          let next_blocked = match reason {
            NonConvergingLoop(input_digest~, ..) => Some(input_digest)
            // Manual escalations preserve any active loop block until inputs change.
            OwnerDecisionNeeded(..) | ExternalBlocked(..) =>
              s.loop_blocked_digest
          }
          next_sits.push({
            ..s,
            status: Escalated(reason~),
            loop_blocked_digest: next_blocked,
          })
        } else {
          next_sits.push(s)
        }
      }
      let next_loop_count = match reason {
        NonConvergingLoop(..) => active.loop_escalation_count + 1
        _ => active.loop_escalation_count
      }
      Open({
        ..active,
        situations: ReadOnlyArray::from_array(next_sits),
        event_count: active.event_count + 1,
        loop_escalation_count: next_loop_count,
      })
    }
    (Open(active), SituationResolved(situation_id~, resolution~)) => {
      let next_sits : Array[TrackedSituation] = []
      for s in active.situations {
        if s.situation_id == situation_id {
          next_sits.push({
            ..s,
            status: Resolved(resolution~),
            loop_blocked_digest: None,
          })
        } else {
          next_sits.push(s)
        }
      }
      Open({
        ..active,
        situations: ReadOnlyArray::from_array(next_sits),
        event_count: active.event_count + 1,
      })
    }
    (
      Open(active),
      ExceptionRecorded(
        exception_id~,
        finding_id~,
        scope~,
        rationale~,
        evidence_ref~,
        authorized_by~,
        author_actor~,
        check_name~,
        input_digest~,
        recorded_at_ms~,
        expires_at_ms~,
      ),
    ) => {
      let next_ex = active.exceptions.iter().collect()
      next_ex.push({
        exception_id,
        finding_id,
        scope,
        rationale,
        evidence_ref,
        authorized_by,
        author_actor,
        check_name,
        input_digest,
        recorded_at_ms,
        expires_at_ms,
        invalidation_reason: None,
        invalidated_at_ms: None,
      })
      Open({
        ..active,
        exceptions: ReadOnlyArray::from_array(next_ex),
        event_count: active.event_count + 1,
      })
    }
    (
      Open(active),
      ExceptionInvalidated(exception_id~, reason~, invalidated_at_ms~),
    ) => {
      let next_ex : Array[TrackedException] = []
      for ex in active.exceptions {
        if ex.exception_id == exception_id {
          next_ex.push({
            ..ex,
            invalidation_reason: Some(reason),
            invalidated_at_ms: Some(invalidated_at_ms),
          })
        } else {
          next_ex.push(ex)
        }
      }
      Open({
        ..active,
        exceptions: ReadOnlyArray::from_array(next_ex),
        event_count: active.event_count + 1,
      })
    }
    (other, _) => other
  }
}

///|
/// Construct the pure event-sourced `Decider` for a change situation and
/// verification stream.
pub fn factory_decider(
  owner_policy~ : OwnerPolicy = AnyParsedOwner,
) -> @eventing.Decider[
  FactoryCommand,
  ChangeState,
  FactoryEvent,
  FactoryRejection,
] {
  @eventing.Decider(
    initial=Unopened,
    decide=(cmd, state) => {
      match state {
        Unopened =>
          match cmd {
            OpenChange(
              change_id~,
              base_branch~,
              openspec_change~,
              required_checks~,
              loop_threshold~,
            ) =>
              Ok([
                ChangeOpened(
                  change_id~,
                  base_branch~,
                  openspec_change~,
                  required_checks~,
                  loop_threshold~,
                ),
              ])
            _ => Err(ChangeNotOpen)
          }
        Closed(_, _) => Err(ChangeAlreadyClosed)
        Open(active) => decide_open(active, cmd, owner_policy)
      }
    },
    evolve=evolve_state,
    is_terminal=state => state is Closed(_, _),
  )
}

///|
/// Construct the stateless reactor mapping `SituationEscalated` events to
/// downstream advisory reactions.
pub fn escalation_reactor() -> @eventing.Reactor[FactoryEvent, FactoryReaction] {
  @eventing.Reactor(react=event => {
    match event {
      SituationEscalated(situation_id~, reason~) =>
        [PauseAndNotifyOwner(situation_id~, reason~)]
      _ => []
    }
  })
}
