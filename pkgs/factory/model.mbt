///|
/// Review category tracked by the ledger.
#derive(Compare, Eq, Hash, @debug.Debug)
pub(all) enum ReviewKind {
  Adversarial
  Code
}

///|
/// Severity of a review finding.
#derive(Eq, Hash, @debug.Debug)
pub(all) enum FindingSeverity {
  Blocker
  Normal
}

///|
/// Evidence requirement declared when a finding is opened.
#derive(Eq, Hash, @debug.Debug)
pub(all) enum RequiredEvidenceKind {
  Structural
  Behavioral(require_reproduction~ : Bool)
  Proof(obligation~ : ObligationId)
}

///|
/// Evidence category carried by an `EvidenceRecorded` event.
///
/// For `Proof`, discharge is determined strictly by `EvidenceOutcome::Passed`
/// so a proof cannot carry contradictory outcome and discharge flags.
#derive(Eq, Hash, @debug.Debug)
pub(all) enum RecordedEvidenceKind {
  Structural
  Behavioral(reproduced_before_fix~ : EvidenceId?)
  Proof(obligation~ : ObligationId)
}

///|
/// Observed outcome of a verification check.
#derive(Eq, @debug.Debug)
pub(all) enum EvidenceOutcome {
  Passed
  Failed(detail~ : String)
  Unresolved(reason~ : String)
}

///|
/// Category of a tracked delivery situation.
#derive(Compare, Eq, Hash, @debug.Debug)
pub(all) enum SituationKind {
  Blocker
  FlakyCheck
  EnvironmentFault
  ExternalWait
  ScopeConflict
}

///|
/// Outcome recorded for one attempt against an active situation.
#derive(Eq, @debug.Debug)
pub(all) enum AttemptOutcome {
  Failed(detail~ : String)
  Progress(detail~ : String)
  Passed(evidence_id~ : EvidenceId)
}

///|
/// Reason a delivery situation was escalated.
#derive(Eq, @debug.Debug)
pub(all) enum EscalationReason {
  NonConvergingLoop(failures~ : Int32, input_digest~ : InputDigest)
  OwnerDecisionNeeded(question~ : NonEmptyText)
  ExternalBlocked(detail~ : NonEmptyText)
}

///|
/// How a delivery situation was resolved.
#derive(Eq, @debug.Debug)
pub(all) enum SituationResolution {
  ClosedByEvidence(evidence_id~ : EvidenceId)
  Mitigated(note~ : NonEmptyText)
  WaivedByOwner(authorized_by~ : OwnerIdentity, reason~ : NonEmptyText)
}

///|
/// Terminal outcome of a tracked change.
#derive(Eq, @debug.Debug)
pub(all) enum ChangeCloseOutcome {
  Merged(commit~ : Revision, pr_url~ : String?)
  Abandoned(reason~ : NonEmptyText)
}

///|
/// Reason recorded when a finding exception is explicitly invalidated.
#derive(Eq, @debug.Debug)
pub(all) enum ExceptionInvalidationReason {
  Expired
  ScopeChanged(new_digest~ : InputDigest)
  Revoked(by~ : OwnerIdentity, note~ : NonEmptyText)
}

///|
/// Evaluated lifecycle status of a finding exception against `CurrentInputs`
/// and `now_ms`.
#derive(Eq, @debug.Debug)
pub(all) enum ExceptionStatus {
  Active
  Expired(expired_at_ms~ : Int64)
  InvalidatedByScopeChange(
    recorded_digest~ : InputDigest,
    current_digest~ : InputDigest,
  )
  UnknownInputs(check_name~ : CheckName)
  Revoked(by~ : OwnerIdentity, note~ : NonEmptyText)
}

///|
/// Policy governing which `OwnerIdentity` values may attest overrides and waivers.
///
/// During the CLI trial, overrides and waivers are auditable trusted-writer
/// attestations rather than cryptographic signatures.
#derive(Eq, @debug.Debug)
pub(all) enum OwnerPolicy {
  AnyParsedOwner
  AllowList(owners~ : ReadOnlyArray[OwnerIdentity])
}

///|
/// Return whether `owner` satisfies this `OwnerPolicy`.
pub fn OwnerPolicy::permits(self : OwnerPolicy, owner : OwnerIdentity) -> Bool {
  match self {
    AnyParsedOwner => true
    AllowList(owners~) => {
      for allowed in owners {
        if allowed == owner {
          return true
        }
      }
      false
    }
  }
}

///|
/// Immutable description of one review finding opened during a review.
#derive(Eq, @debug.Debug)
pub struct FindingOpened {
  priv finding_id : FindingId
  priv severity : FindingSeverity
  priv required_evidence : RequiredEvidenceKind
  priv expected_check : CheckName?
  priv closure_condition : NonEmptyText
  priv summary : NonEmptyText
}

///|
/// Construct a `FindingOpened` record.
pub fn FindingOpened::FindingOpened(
  finding_id~ : FindingId,
  severity~ : FindingSeverity,
  required_evidence~ : RequiredEvidenceKind,
  expected_check~ : CheckName? = None,
  closure_condition~ : NonEmptyText,
  summary~ : NonEmptyText,
) -> FindingOpened {
  {
    finding_id,
    severity,
    required_evidence,
    expected_check,
    closure_condition,
    summary,
  }
}

///|
/// Return the finding identifier.
pub fn FindingOpened::finding_id(self : FindingOpened) -> FindingId {
  self.finding_id
}

///|
/// Return the finding severity.
pub fn FindingOpened::severity(self : FindingOpened) -> FindingSeverity {
  self.severity
}

///|
/// Return the evidence kind required to close this finding.
pub fn FindingOpened::required_evidence(
  self : FindingOpened,
) -> RequiredEvidenceKind {
  self.required_evidence
}

///|
/// Return the optional check name required to close this finding.
pub fn FindingOpened::expected_check(self : FindingOpened) -> CheckName? {
  self.expected_check
}

///|
/// Return the concrete closure condition text.
pub fn FindingOpened::closure_condition(self : FindingOpened) -> NonEmptyText {
  self.closure_condition
}

///|
/// Return the short finding summary text.
pub fn FindingOpened::summary(self : FindingOpened) -> NonEmptyText {
  self.summary
}

///|
/// Immutable event vocabulary of a change situation and verification stream.
#derive(Eq, @debug.Debug)
pub(all) enum FactoryEvent {
  ChangeOpened(
    change_id~ : ChangeId,
    base_branch~ : BranchName,
    openspec_change~ : ChangeId?,
    required_checks~ : RequiredCheckSet,
    loop_threshold~ : LoopThreshold,
  )
  ChangeClosed(outcome~ : ChangeCloseOutcome)
  ReviewRecorded(
    review_id~ : ReviewId,
    kind~ : ReviewKind,
    scope_id~ : ReviewScopeId,
    revision~ : Revision,
    reviewer~ : ReviewerIdentity,
    findings~ : ReadOnlyArray[FindingOpened],
  )
  AdditionalReviewAuthorized(
    kind~ : ReviewKind,
    scope_id~ : ReviewScopeId,
    authorized_by~ : OwnerIdentity,
    reason~ : NonEmptyText,
  )
  FindingClosed(
    finding_id~ : FindingId,
    evidence_id~ : EvidenceId,
    note~ : String,
  )
  EvidenceRecorded(
    evidence_id~ : EvidenceId,
    check_name~ : CheckName,
    kind~ : RecordedEvidenceKind,
    revision~ : Revision,
    input_digest~ : InputDigest,
    target_env~ : String,
    command_or_location~ : String,
    addresses_findings~ : ReadOnlyArray[FindingId],
    addresses_situations~ : ReadOnlyArray[SituationId],
    outcome~ : EvidenceOutcome,
  )
  SituationOpened(
    situation_id~ : SituationId,
    kind~ : SituationKind,
    summary~ : NonEmptyText,
    input_digest~ : InputDigest,
    check_name~ : CheckName?,
  )
  AttemptRecorded(
    situation_id~ : SituationId,
    input_digest~ : InputDigest,
    outcome~ : AttemptOutcome,
  )
  SituationEscalated(situation_id~ : SituationId, reason~ : EscalationReason)
  SituationResolved(
    situation_id~ : SituationId,
    resolution~ : SituationResolution,
  )
  ExceptionRecorded(
    exception_id~ : ExceptionId,
    finding_id~ : FindingId,
    scope~ : NonEmptyText,
    rationale~ : NonEmptyText,
    evidence_ref~ : NonEmptyText,
    authorized_by~ : OwnerIdentity,
    author_actor~ : ReviewerIdentity,
    check_name~ : CheckName,
    input_digest~ : InputDigest,
    recorded_at_ms~ : Int64,
    expires_at_ms~ : Int64?,
  )
  ExceptionInvalidated(
    exception_id~ : ExceptionId,
    reason~ : ExceptionInvalidationReason,
    invalidated_at_ms~ : Int64,
  )
}

///|
/// Commands accepted by the pure situation and verification decider.
#derive(Eq, @debug.Debug)
pub(all) enum FactoryCommand {
  OpenChange(
    change_id~ : ChangeId,
    base_branch~ : BranchName,
    openspec_change~ : ChangeId?,
    required_checks~ : RequiredCheckSet,
    loop_threshold~ : LoopThreshold,
  )
  CloseChange(outcome~ : ChangeCloseOutcome)
  RecordReview(
    review_id~ : ReviewId,
    kind~ : ReviewKind,
    scope_id~ : ReviewScopeId,
    revision~ : Revision,
    reviewer~ : ReviewerIdentity,
    findings~ : ReadOnlyArray[FindingOpened],
  )
  AuthorizeAdditionalReview(
    kind~ : ReviewKind,
    scope_id~ : ReviewScopeId,
    authorized_by~ : OwnerIdentity,
    reason~ : NonEmptyText,
  )
  CloseFinding(
    finding_id~ : FindingId,
    evidence_id~ : EvidenceId,
    current_inputs~ : CurrentInputs,
    note~ : String,
  )
  RecordEvidence(
    evidence_id~ : EvidenceId,
    check_name~ : CheckName,
    kind~ : RecordedEvidenceKind,
    revision~ : Revision,
    input_digest~ : InputDigest,
    target_env~ : String,
    command_or_location~ : String,
    addresses_findings~ : ReadOnlyArray[FindingId],
    addresses_situations~ : ReadOnlyArray[SituationId],
    outcome~ : EvidenceOutcome,
  )
  OpenSituation(
    situation_id~ : SituationId,
    kind~ : SituationKind,
    summary~ : NonEmptyText,
    input_digest~ : InputDigest,
    check_name~ : CheckName?,
  )
  RecordAttempt(
    situation_id~ : SituationId,
    input_digest~ : InputDigest,
    outcome~ : AttemptOutcome,
  )
  EscalateSituation(situation_id~ : SituationId, reason~ : EscalationReason)
  ResolveSituation(
    situation_id~ : SituationId,
    resolution~ : SituationResolution,
    current_inputs~ : CurrentInputs,
  )
  RecordException(
    exception_id~ : ExceptionId,
    finding_id~ : FindingId,
    scope~ : NonEmptyText,
    rationale~ : NonEmptyText,
    evidence_ref~ : NonEmptyText,
    authorized_by~ : OwnerIdentity,
    author_actor~ : ReviewerIdentity,
    check_name~ : CheckName,
    input_digest~ : InputDigest,
    recorded_at_ms~ : Int64,
    expires_at_ms~ : Int64?,
  )
  InvalidateException(
    exception_id~ : ExceptionId,
    reason~ : ExceptionInvalidationReason,
    invalidated_at_ms~ : Int64,
  )
}

///|
/// Typed domain rejections returned by `factory_decider` and `can_attempt`.
#derive(Eq, @debug.Debug)
pub(all) enum FactoryRejection {
  ChangeNotOpen
  ChangeAlreadyOpen
  ChangeAlreadyClosed
  DuplicateReviewId(review_id~ : ReviewId)
  DuplicateFindingId(finding_id~ : FindingId)
  DuplicateEvidenceId(evidence_id~ : EvidenceId)
  DuplicateSituationId(situation_id~ : SituationId)
  DuplicateExceptionId(exception_id~ : ExceptionId)
  ReviewBudgetReached(kind~ : ReviewKind, scope_id~ : ReviewScopeId)
  UnauthorizedOwner(owner~ : OwnerIdentity)
  FindingNotFound(finding_id~ : FindingId)
  FindingAlreadyClosed(finding_id~ : FindingId)
  EvidenceNotFound(evidence_id~ : EvidenceId)
  EvidenceDidNotPass(evidence_id~ : EvidenceId)
  EvidenceDoesNotAddressFinding(
    finding_id~ : FindingId,
    evidence_id~ : EvidenceId,
  )
  EvidenceDoesNotAddressSituation(
    situation_id~ : SituationId,
    evidence_id~ : EvidenceId,
  )
  CheckMismatch(expected~ : CheckName, actual~ : CheckName)
  InsufficientEvidenceKind(finding_id~ : FindingId, evidence_id~ : EvidenceId)
  MissingReproductionReference(
    finding_id~ : FindingId,
    evidence_id~ : EvidenceId,
  )
  InvalidReproductionReference(reproduction_id~ : EvidenceId)
  StaleEvidence(
    evidence_id~ : EvidenceId,
    check_name~ : CheckName,
    recorded_digest~ : InputDigest,
    current_digest~ : InputDigest,
  )
  SupersededEvidence(evidence_id~ : EvidenceId, check_name~ : CheckName)
  UnknownCurrentInputs(check_name~ : CheckName)
  SituationNotFound(situation_id~ : SituationId)
  SituationAlreadyResolved(situation_id~ : SituationId)
  ManualLoopEscalationNotAllowed(situation_id~ : SituationId)
  LoopBlockedUntilInputsChange(
    situation_id~ : SituationId,
    input_digest~ : InputDigest,
  )
  BlockerRequiresEvidenceOrWaiver(situation_id~ : SituationId)
  ExceptionNotFound(exception_id~ : ExceptionId)
  ExceptionAlreadyInvalidated(exception_id~ : ExceptionId)
  ExceptionRequiresIndependentApprover(
    authorized_by~ : OwnerIdentity,
    author_actor~ : ReviewerIdentity,
  )
  InvalidExceptionExpiry(recorded_at_ms~ : Int64, expires_at_ms~ : Int64)
}

///|
/// Freshness classification of one check against `CurrentInputs`.
#derive(Eq, @debug.Debug)
pub(all) enum CheckFreshness {
  Missing
  Failed(evidence_id~ : EvidenceId, detail~ : String)
  Unresolved(evidence_id~ : EvidenceId, reason~ : String)
  UnknownInputs(evidence_id~ : EvidenceId)
  Stale(
    evidence_id~ : EvidenceId,
    recorded_digest~ : InputDigest,
    current_digest~ : InputDigest,
  )
  Fresh(evidence_id~ : EvidenceId, digest~ : InputDigest)
}

///|
/// Concrete reason preventing a change from landing.
#derive(Eq, @debug.Debug)
pub(all) enum LandingBlockReason {
  ChangeNotOpen
  OpenBlockerFinding(finding_id~ : FindingId, closure_condition~ : NonEmptyText)
  StaleClosureEvidence(
    finding_id~ : FindingId,
    evidence_id~ : EvidenceId,
    check_name~ : CheckName,
  )
  OpenBlockerSituation(situation_id~ : SituationId, summary~ : NonEmptyText)
  EscalatedSituation(situation_id~ : SituationId, reason~ : EscalationReason)
  RequiredCheckNotFresh(check_name~ : CheckName, status~ : CheckFreshness)
  ExpiredException(
    exception_id~ : ExceptionId,
    finding_id~ : FindingId,
    expired_at_ms~ : Int64,
  )
  InvalidatedException(
    exception_id~ : ExceptionId,
    finding_id~ : FindingId,
    status~ : ExceptionStatus,
  )
  ExceptionInputsUnknown(
    exception_id~ : ExceptionId,
    finding_id~ : FindingId,
    check_name~ : CheckName,
  )
}

///|
/// Result of evaluating landing readiness against required checks and current inputs.
#derive(Eq, @debug.Debug)
pub(all) enum LandingReadiness {
  Ready
  Blocked(reasons~ : ReadOnlyArray[LandingBlockReason])
}

///|
/// Pure pre-flight result telling a caller whether a retry attempt is permitted.
#derive(Eq, @debug.Debug)
pub(all) enum AttemptDecision {
  Allowed
  Blocked(reason~ : FactoryRejection)
}

///|
/// Downstream advisory reaction emitted by the stateless escalation reactor.
#derive(Eq, @debug.Debug)
pub(all) enum FactoryReaction {
  PauseAndNotifyOwner(situation_id~ : SituationId, reason~ : EscalationReason)
}
