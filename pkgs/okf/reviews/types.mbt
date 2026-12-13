// Pure four-target domain types and smart constructors for scoped RACI review
// routing, participation rules, authority snapshots, and three-valued reviewer
// independence (`REV-1`, `GOV-1`).

///|
/// Errors raised when constructing validated review domain identifiers.
#derive(Eq, Debug)
pub(all) suberror ReviewValueError {
  EmptyReviewValue(field~ : String)
  InvalidReviewValue(field~ : String, raw~ : String, reason~ : String)
}

///|
pub impl Show for ReviewValueError with fn output(self, logger) {
  match self {
    EmptyReviewValue(field~) =>
      logger.write_string("\{field} must not be empty")
    InvalidReviewValue(field~, raw~, reason~) =>
      logger.write_string("\{field} '\{raw}' is invalid: \{reason}")
  }
}

///|
fn has_control_char(text : String) -> Bool {
  for ch in text {
    let code = ch.to_int()
    if code < 0x20 || code == 0x7f {
      return true
    }
  }
  false
}

///|
fn parse_non_empty_token(
  field : String,
  raw : String,
  max_len~ : Int32 = 128,
) -> String raise ReviewValueError {
  let trimmed = raw.trim(chars=" ").to_owned()
  guard !trimmed.is_empty() else { raise EmptyReviewValue(field~) }
  guard trimmed.length() <= max_len else {
    raise InvalidReviewValue(
      field~,
      raw~,
      reason="exceeds maximum length of \{max_len}",
    )
  }
  guard !has_control_char(trimmed) else {
    raise InvalidReviewValue(
      field~,
      raw~,
      reason="must not contain control characters",
    )
  }
  trimmed
}

///|
/// Validated actor identifier (human or AI agent).
#derive(Eq, Hash, Compare, Debug)
pub struct ActorId {
  priv value : String
}

///|
pub fn ActorId::ActorId(raw : String) -> ActorId raise ReviewValueError {
  { value: parse_non_empty_token("actor_id", raw), }
}

///|
pub fn ActorId::to_string(self : ActorId) -> String {
  self.value
}

///|
/// Validated team identifier.
#derive(Eq, Hash, Compare, Debug)
pub struct TeamId {
  priv value : String
}

///|
pub fn TeamId::TeamId(raw : String) -> TeamId raise ReviewValueError {
  { value: parse_non_empty_token("team_id", raw), }
}

///|
pub fn TeamId::to_string(self : TeamId) -> String {
  self.value
}

///|
/// Validated organizational role identifier.
#derive(Eq, Hash, Compare, Debug)
pub struct OrgRoleId {
  priv value : String
}

///|
pub fn OrgRoleId::OrgRoleId(raw : String) -> OrgRoleId raise ReviewValueError {
  { value: parse_non_empty_token("org_role_id", raw), }
}

///|
pub fn OrgRoleId::to_string(self : OrgRoleId) -> String {
  self.value
}

///|
/// Validated workflow activity identifier.
#derive(Eq, Hash, Compare, Debug)
pub struct ActivityId {
  priv value : String
}

///|
pub fn ActivityId::ActivityId(
  raw : String,
) -> ActivityId raise ReviewValueError {
  { value: parse_non_empty_token("activity_id", raw), }
}

///|
pub fn ActivityId::to_string(self : ActivityId) -> String {
  self.value
}

///|
/// Validated artifact reference (document ID, path, or PR key).
#derive(Eq, Hash, Compare, Debug)
pub struct ArtifactRef {
  priv value : String
}

///|
pub fn ArtifactRef::ArtifactRef(
  raw : String,
) -> ArtifactRef raise ReviewValueError {
  { value: parse_non_empty_token("artifact_ref", raw, max_len=512), }
}

///|
pub fn ArtifactRef::to_string(self : ArtifactRef) -> String {
  self.value
}

///|
/// Validated revision identifier (`v3`, `v4`, `r2`, or commit SHA).
#derive(Eq, Hash, Compare, Debug)
pub struct ArtifactRevision {
  priv value : String
}

///|
pub fn ArtifactRevision::ArtifactRevision(
  raw : String,
) -> ArtifactRevision raise ReviewValueError {
  { value: parse_non_empty_token("artifact_revision", raw), }
}

///|
pub fn ArtifactRevision::to_string(self : ArtifactRevision) -> String {
  self.value
}

///|
/// Validated review request identifier.
#derive(Eq, Hash, Compare, Debug)
pub struct ReviewRequestId {
  priv value : String
}

///|
pub fn ReviewRequestId::ReviewRequestId(
  raw : String,
) -> ReviewRequestId raise ReviewValueError {
  { value: parse_non_empty_token("review_request_id", raw), }
}

///|
pub fn ReviewRequestId::to_string(self : ReviewRequestId) -> String {
  self.value
}

///|
/// Validated client idempotency key for duplicate-safe response submission.
#derive(Eq, Hash, Compare, Debug)
pub struct IdempotencyKey {
  priv value : String
}

///|
pub fn IdempotencyKey::IdempotencyKey(
  raw : String,
) -> IdempotencyKey raise ReviewValueError {
  { value: parse_non_empty_token("idempotency_key", raw, max_len=256), }
}

///|
pub fn IdempotencyKey::to_string(self : IdempotencyKey) -> String {
  self.value
}

///|
/// Validated delegation identifier.
#derive(Eq, Hash, Compare, Debug)
pub struct DelegationId {
  priv value : String
}

///|
pub fn DelegationId::DelegationId(
  raw : String,
) -> DelegationId raise ReviewValueError {
  { value: parse_non_empty_token("delegation_id", raw), }
}

///|
pub fn DelegationId::to_string(self : DelegationId) -> String {
  self.value
}

///|
/// Validated governing policy version identifier.
#derive(Eq, Hash, Compare, Debug)
pub struct PolicyVersion {
  priv value : String
}

///|
pub fn PolicyVersion::PolicyVersion(
  raw : String,
) -> PolicyVersion raise ReviewValueError {
  { value: parse_non_empty_token("policy_version", raw), }
}

///|
pub fn PolicyVersion::to_string(self : PolicyVersion) -> String {
  self.value
}

///|
/// Validated non-empty isolation / fresh-context proof reference.
#derive(Eq, Hash, Compare, Debug)
pub struct ProofRef {
  priv value : String
}

///|
pub fn ProofRef::ProofRef(raw : String) -> ProofRef raise ReviewValueError {
  { value: parse_non_empty_token("proof_ref", raw, max_len=256), }
}

///|
pub fn ProofRef::to_string(self : ProofRef) -> String {
  self.value
}

///|
/// Whether an actor is a human participant or an AI agent.
#derive(Eq, Hash, Debug)
pub(all) enum ActorKind {
  Human
  AiAgent
}

///|
/// RACI role assigned to a workflow review activity.
#derive(Eq, Hash, Debug)
pub(all) enum RaciRole {
  Responsible
  Accountable
  Consulted
  Informed
}

///|
/// Requested response type derived from a `RaciRole`.
#derive(Eq, Hash, Debug)
pub(all) enum RequestedResponse {
  ReviewVerdict
  ExplicitApproval
  Advice
  NoticeOnly
}

///|
/// Canonical requested response for each RACI role.
pub fn RaciRole::requested_response(self : RaciRole) -> RequestedResponse {
  match self {
    Responsible => ReviewVerdict
    Accountable => ExplicitApproval
    Consulted => Advice
    Informed => NoticeOnly
  }
}

///|
/// Concrete response action submitted by a participant.
#derive(Eq, Hash, Debug)
pub(all) enum ReviewResponseKind {
  Advise
  Approve
  RequestChanges
  ReturnForRevision
}

///|
/// Whether `kind` is syntactically permitted for this `RaciRole`.
pub fn RaciRole::is_response_kind_compatible(
  self : RaciRole,
  kind : ReviewResponseKind,
) -> Bool {
  match (self, kind) {
    (Consulted, Advise) => true
    (Responsible, Approve) | (Responsible, RequestChanges) => true
    (Accountable, Approve) | (Accountable, ReturnForRevision) => true
    _ => false
  }
}

///|
/// Whether `kind` positively credits participation for this `RaciRole`.
pub fn RaciRole::is_creditable_response(
  self : RaciRole,
  kind : ReviewResponseKind,
) -> Bool {
  match (self, kind) {
    (Consulted, Advise) => true
    (Responsible, Approve) => true
    (Accountable, Approve) => true
    _ => false
  }
}

///|
/// Whether `kind` is an outstanding blocking response for this `RaciRole`.
pub fn RaciRole::is_blocking_response(
  self : RaciRole,
  kind : ReviewResponseKind,
) -> Bool {
  match (self, kind) {
    (Responsible, RequestChanges) => true
    (Accountable, ReturnForRevision) => true
    _ => false
  }
}

///|
/// Target of a RACI assignment rule.
#derive(Eq, Hash, Debug)
pub(all) enum ParticipantTarget {
  NamedPerson(ActorId)
  Team(TeamId)
  OrganizationalRole(OrgRoleId)
  AiAgent(ActorId)
}

///|
/// Scope selector matching an activity/artifact context (`None` matches any).
#derive(Eq, Debug)
pub(all) struct AssignmentScope {
  organization : String?
  suite : String?
  product : String?
  component : String?
  capability : String?
  stage : String?
  step : String?
  artifact_kind : String?
  artifact_ref : ArtifactRef?
}

///|
/// Scope matching any activity context.
pub fn AssignmentScope::any() -> AssignmentScope {
  {
    organization: None,
    suite: None,
    product: None,
    component: None,
    capability: None,
    stage: None,
    step: None,
    artifact_kind: None,
    artifact_ref: None,
  }
}

///|
fn opt_eq_ci(filter : String?, value : String?) -> Bool {
  match filter {
    None => true
    Some(f) =>
      match value {
        Some(v) =>
          f.trim().to_owned().to_lower() == v.trim().to_owned().to_lower()
        None => false
      }
  }
}

///|
/// Context of one workflow activity and artifact revision being routed.
#derive(Eq, Debug)
pub(all) struct ActivityContext {
  organization : String?
  suite : String?
  product : String?
  component : String?
  capability : String?
  stage : String?
  step : String?
  artifact_kind : String?
  artifact_ref : ArtifactRef
  activity_id : ActivityId
}

///|
/// Whether every non-`None` constraint in `self` matches `context`.
pub fn AssignmentScope::matches(
  self : AssignmentScope,
  context : ActivityContext,
) -> Bool {
  opt_eq_ci(self.organization, context.organization) &&
  opt_eq_ci(self.suite, context.suite) &&
  opt_eq_ci(self.product, context.product) &&
  opt_eq_ci(self.component, context.component) &&
  opt_eq_ci(self.capability, context.capability) &&
  opt_eq_ci(self.stage, context.stage) &&
  opt_eq_ci(self.step, context.step) &&
  opt_eq_ci(self.artifact_kind, context.artifact_kind) &&
  (match self.artifact_ref {
    None => true
    Some(r) => r == context.artifact_ref
  })
}

///|
/// Directory entry for a known human or AI actor.
#derive(Eq, Debug)
pub(all) struct ActorRecord {
  id : ActorId
  display_name : String
  kind : ActorKind
  active : Bool
}

///|
/// Membership of an actor in a team.
#derive(Eq, Debug)
pub(all) struct TeamMember {
  team : TeamId
  actor : ActorId
  is_designated_contact : Bool
}

///|
/// Assignment of an actor to an organizational role within an optional scope.
#derive(Eq, Debug)
pub(all) struct RoleHolder {
  role : OrgRoleId
  actor : ActorId
  scope : AssignmentScope
}

///|
/// Scoped, time-bounded delegation from `principal` to `delegate`.
#derive(Eq, Debug)
pub(all) struct DelegationRecord {
  id : DelegationId
  principal : ActorId
  delegate : ActorId
  role_filter : OrgRoleId?
  scope : AssignmentScope
  valid_until_ms : Int64?
}

///|
/// Whether a delegation is active at `at_ms` and covers `context` and optional `role`.
pub fn DelegationRecord::is_valid_for(
  self : DelegationRecord,
  context : ActivityContext,
  role : OrgRoleId?,
  at_ms : Int64,
) -> Bool {
  if self.valid_until_ms is Some(until) && at_ms >= until {
    return false
  }
  if !self.scope.matches(context) {
    return false
  }
  match (self.role_filter, role) {
    (None, _) => true
    (Some(rf), Some(r)) => rf == r
    (Some(_), None) => false
  }
}

///|
/// Permitted participant directory used to resolve assignments and check authority.
#derive(Eq, Debug)
pub(all) struct ParticipantDirectory {
  workflow_owner : ActorId
  actors : ReadOnlyArray[ActorRecord]
  team_members : ReadOnlyArray[TeamMember]
  role_holders : ReadOnlyArray[RoleHolder]
  delegations : ReadOnlyArray[DelegationRecord]
}

///|
/// Look up an actor record by ID.
pub fn ParticipantDirectory::find_actor(
  self : ParticipantDirectory,
  id : ActorId,
) -> ActorRecord? {
  self.actors.iter().find_first(a => a.id == id)
}

///|
/// True when `id` exists in the directory and is currently active.
pub fn ParticipantDirectory::is_active_actor(
  self : ParticipantDirectory,
  id : ActorId,
) -> Bool {
  match self.find_actor(id) {
    Some(a) => a.active
    None => false
  }
}

///|
/// Participation rule controlling how many distinct actors/roles satisfy a request.
#derive(Eq, Hash, Debug)
pub(all) enum ParticipationRule {
  Designated
  AnyMember
  AllMembers
  Quorum(required~ : Int32)
  RoleCombination(
    required_roles~ : ReadOnlyArray[OrgRoleId],
    require_distinct_actors~ : Bool,
  )
}

///|
/// Additional separation-of-duties conditions beyond cumulative assurance tiers.
#derive(Eq, Hash, Compare, Debug)
pub(all) enum IndependenceCondition {
  SeparateModelFamily
  SeparateProvider
  SeparateSupervisor
  RequireHumanApproval
}

///|
/// Scoped RACI rule declared for workflow routing.
#derive(Eq, Debug)
pub(all) struct RaciRule {
  id : String
  policy_version : PolicyVersion
  scope : AssignmentScope
  role : RaciRole
  target : ParticipantTarget
  participation : ParticipationRule
  required_tier : @product.AssuranceTier
  extra_conditions : ReadOnlyArray[IndependenceCondition]
  rationale : String?
}

///|
/// How an AI reviewer's session context was prepared.
#derive(Eq, Debug)
pub(all) enum ContextPreparationKind {
  FreshContext(proof_ref~ : ProofRef)
  InheritedContext(parent_session~ : String?)
  UnknownContext
}

///|
/// Reasoning-free AI reviewer provenance attached to a review response.
#derive(Eq, Debug)
pub(all) struct AgentEvidence {
  session_id : String
  provider_id : String
  model_id : String?
  model_family : String?
  context_preparation : ContextPreparationKind
  supervisor : ActorId?
  authored_revisions : ReadOnlyArray[ArtifactRevision]
  restricted_evidence_refs : ReadOnlyArray[String]
}

///|
/// Verified authorship metadata for the revision under review.
/// Missing authorship is explicitly represented as `UnknownAuthor` and yields
/// `Unverified` separation of duties rather than passing silently.
#derive(Eq, Debug)
pub(all) enum AuthorshipEvidence {
  VerifiedAuthor(
    actor~ : ActorId,
    revision~ : ArtifactRevision,
    model_family~ : String?,
    provider_id~ : String?,
    supervisor~ : ActorId?,
  )
  UnknownAuthor
}

///|
/// Three-valued verdict for a single independence condition.
#derive(Eq, Debug)
pub(all) enum ConditionVerdict {
  Verified(evidence_ref~ : String)
  Failed(reason~ : String, evidence_ref~ : String?)
  Unverified(reason~ : String)
}

///|
/// One evaluated independence condition and its verdict.
#derive(Eq, Debug)
pub(all) struct ConditionCheck {
  condition_name : String
  verdict : ConditionVerdict
}

///|
/// Aggregate independence outcome across all required conditions.
#derive(Eq, Hash, Debug)
pub(all) enum IndependenceStatus {
  Verified
  Failed
  Unverified
}

///|
/// Full independence evaluation for one response.
#derive(Eq, Debug)
pub(all) struct IndependenceEvaluation {
  status : IndependenceStatus
  required_tier : @product.AssuranceTier
  checks : ReadOnlyArray[ConditionCheck]
}

///|
/// Explicit delegation bridge preserved alongside `pkgs/okf/workflows/evaluate.mbt`.
#derive(Eq, Debug)
pub(all) struct DelegationEvidence {
  delegation_id : DelegationId
  principal : ActorId
  delegate : ActorId
  basis : String
}

///|
/// Authority determination captured at response submission time.
#derive(Eq, Debug)
pub(all) enum AuthoritySnapshot {
  Authorized(
    basis~ : String,
    principal~ : ActorId,
    delegation_id~ : DelegationId?,
    held_roles~ : ReadOnlyArray[OrgRoleId],
  )
  AuthorityDenied(reason~ : String)
}

///|
/// How the submitting actor's identity was established on the host.
#derive(Eq, Hash, Debug)
pub(all) enum ActorAuthorityKind {
  Authenticated
  Configured
}

///|
/// Immutable response record persisted with its response-time authority and
/// independence evaluation.
#derive(Eq, Debug)
pub(all) struct ReviewResponse {
  request_id : ReviewRequestId
  artifact_revision : ArtifactRevision
  policy_version : PolicyVersion
  idempotency_key : IdempotencyKey
  actual_actor : ActorId
  actual_actor_kind : ActorKind
  actor_authority_kind : ActorAuthorityKind
  authority_snapshot : AuthoritySnapshot
  response_kind : ReviewResponseKind
  independence : IndependenceEvaluation
  agent_evidence : AgentEvidence?
  note : String
  recorded_at_ms : Int64
}

///|
/// Outcome of resolving a RACI target against the directory.
#derive(Eq, Debug)
pub(all) enum AssignmentResolution {
  Resolved(
    eligible_principals~ : ReadOnlyArray[ActorId],
    eligible_actors~ : ReadOnlyArray[ActorId],
    delegations~ : ReadOnlyArray[DelegationEvidence],
    selection_reason~ : String,
  )
  UnresolvedFallback(owner~ : ActorId, reason~ : String)
}

///|
/// Resolved assignment produced by matching one `RaciRule` to an activity.
#derive(Eq, Debug)
pub(all) struct ResolvedAssignment {
  rule_id : String
  policy_version : PolicyVersion
  role : RaciRole
  requested_response : RequestedResponse
  target : ParticipantTarget
  participation : ParticipationRule
  required_tier : @product.AssuranceTier
  extra_conditions : ReadOnlyArray[IndependenceCondition]
  resolution : AssignmentResolution
}

///|
/// Outcome of evaluating participation across recorded responses.
#derive(Eq, Debug)
pub(all) enum ParticipationOutcome {
  Satisfied
  Pending(
    reason~ : String,
    outstanding_roles~ : ReadOnlyArray[OrgRoleId],
    remaining_count~ : Int32,
  )
  BlockedByResponse(blocking_actors~ : ReadOnlyArray[ActorId], reason~ : String)
  NoticeOnly
}

///|
/// Complete participation evaluation separating active credited, historical,
/// and unverified/failed responses, plus distinct credited/required counts.
#derive(Eq, Debug)
pub(all) struct ParticipationEvaluation {
  outcome : ParticipationOutcome
  credited_count : Int32
  required_count : Int32
  credited_responses : ReadOnlyArray[ReviewResponse]
  historical_responses : ReadOnlyArray[ReviewResponse]
  uncredited_responses : ReadOnlyArray[ReviewResponse]
}

///|
/// Result of attempting to record a new review response.
#derive(Eq, Debug)
pub(all) enum RecordOutcome {
  Accepted(ReviewResponse)
  Duplicate(ReviewResponse)
  IdempotencyConflict(existing_key~ : IdempotencyKey)
  StaleRevision(expected~ : ArtifactRevision, received~ : ArtifactRevision)
  AuthorityDenied(reason~ : String)
  IncompatibleResponseKind(role~ : RaciRole, kind~ : ReviewResponseKind)
  NoticeOnlyRole
}
