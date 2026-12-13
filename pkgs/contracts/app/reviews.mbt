// Wire DTOs, deterministic comparators, JSON codecs, and command declarations
// for workspace review routing and response submission
// (`list_workspace_reviews`, `submit_review_response`, design REV-1 / GOV-1).
//
// Every discriminated union uses the coding-standards wrapper encoding: a
// single-key JSON object `{"ConstructorName": payload}` for variants with
// payloads, or a bare JSON string `"ConstructorName"` for payload-free
// variants.

///|
/// RACI role carried on a workspace review request or notice.
#derive(Eq, Debug)
pub(all) enum ReviewRaciRole {
  Responsible
  Accountable
  Consulted
  Informed
}

///|
/// Human-readable role label.
pub fn ReviewRaciRole::label(self : ReviewRaciRole) -> String {
  match self {
    Responsible => "Responsible"
    Accountable => "Accountable"
    Consulted => "Consulted"
    Informed => "Informed"
  }
}

///|
/// Short action verb badge rendered in `Home / My reviews`.
pub fn ReviewRaciRole::action_label(self : ReviewRaciRole) -> String {
  match self {
    Responsible => "Review"
    Accountable => "Decide"
    Consulted => "Advise"
    Informed => "Notice"
  }
}

///|
pub impl ToJson for ReviewRaciRole with fn to_json(self) {
  Json::string(self.label())
}

///|
pub impl @json.FromJson for ReviewRaciRole with fn from_json(json, path) {
  match json {
    String("Responsible") => Responsible
    String("Accountable") => Accountable
    String("Consulted") => Consulted
    String("Informed") => Informed
    String(other) =>
      raise path.error("unknown ReviewRaciRole variant \"\{other}\"")
    _ => raise path.error("expected a string for ReviewRaciRole")
  }
}

///|
/// Response kind submitted by a reviewer, approver, or consulted contact.
#derive(Eq, Debug)
pub(all) enum ReviewResponseKindDto {
  Approve
  RequestChanges
  ReturnForRevision
  Advise
}

///|
/// Human-readable action label.
pub fn ReviewResponseKindDto::label(self : ReviewResponseKindDto) -> String {
  match self {
    Approve => "Approve"
    RequestChanges => "Request changes"
    ReturnForRevision => "Return for revision"
    Advise => "Advise"
  }
}

///|
pub impl ToJson for ReviewResponseKindDto with fn to_json(self) {
  match self {
    Approve => Json::string("Approve")
    RequestChanges => Json::string("RequestChanges")
    ReturnForRevision => Json::string("ReturnForRevision")
    Advise => Json::string("Advise")
  }
}

///|
pub impl @json.FromJson for ReviewResponseKindDto with fn from_json(json, path) {
  match json {
    String("Approve") => Approve
    String("RequestChanges") => RequestChanges
    String("ReturnForRevision") => ReturnForRevision
    String("Advise") => Advise
    String(other) =>
      raise path.error("unknown ReviewResponseKindDto variant \"\{other}\"")
    _ => raise path.error("expected a string for ReviewResponseKindDto")
  }
}

///|
/// Three-valued independence classification (`Verified`, `Failed`, `Unverified`).
#derive(Eq, Debug)
pub(all) enum ReviewIndependenceStatusDto {
  Verified
  Failed
  Unverified
}

///|
pub fn ReviewIndependenceStatusDto::label(
  self : ReviewIndependenceStatusDto,
) -> String {
  match self {
    Verified => "Verified"
    Failed => "Failed"
    Unverified => "Unverified"
  }
}

///|
pub impl ToJson for ReviewIndependenceStatusDto with fn to_json(self) {
  Json::string(self.label())
}

///|
pub impl @json.FromJson for ReviewIndependenceStatusDto with fn from_json(
  json,
  path,
) {
  match json {
    String("Verified") => Verified
    String("Failed") => Failed
    String("Unverified") => Unverified
    String(other) =>
      raise path.error(
        "unknown ReviewIndependenceStatusDto variant \"\{other}\"",
      )
    _ => raise path.error("expected a string for ReviewIndependenceStatusDto")
  }
}

///|
/// One evaluated independence condition row with its verdict and evidence ref.
#derive(Eq, Debug)
pub(all) struct ReviewConditionResultDto {
  condition : String
  status : ReviewIndependenceStatusDto
  detail : String
  evidence_ref : String?
}

///|
pub impl ToJson for ReviewConditionResultDto with fn to_json(self) {
  let obj : Map[String, Json] = {
    "condition": Json::string(self.condition),
    "status": self.status.to_json(),
    "detail": Json::string(self.detail),
  }
  if self.evidence_ref is Some(ev) {
    obj["evidence_ref"] = Json::string(ev)
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for ReviewConditionResultDto with fn from_json(
  json,
  path,
) {
  {
    condition: required_field(json, path, "condition"),
    status: required_field(json, path, "status"),
    detail: required_field(json, path, "detail"),
    evidence_ref: optional_field(json, path, "evidence_ref"),
  }
}

///|
/// Independence status card summary for a review request.
#derive(Eq, Debug)
pub(all) struct ReviewIndependenceSummary {
  required_tier : Int32
  required_tier_label : String
  policy_enforced : Bool
  status : ReviewIndependenceStatusDto
  summary : String
  conditions : ReadOnlyArray[ReviewConditionResultDto]
}

///|
pub impl ToJson for ReviewIndependenceSummary with fn to_json(self) {
  Json::object({
    "required_tier": @json.to_json(self.required_tier),
    "required_tier_label": Json::string(self.required_tier_label),
    "policy_enforced": Json::boolean(self.policy_enforced),
    "status": self.status.to_json(),
    "summary": Json::string(self.summary),
    "conditions": Json::array(
      self.conditions.iter().map(c => c.to_json()).collect(),
    ),
  })
}

///|
pub impl @json.FromJson for ReviewIndependenceSummary with fn from_json(
  json,
  path,
) {
  let conditions : Array[ReviewConditionResultDto] = required_field(
    json, path, "conditions",
  )
  {
    required_tier: required_non_negative_int32(json, path, "required_tier"),
    required_tier_label: required_field(json, path, "required_tier_label"),
    policy_enforced: required_field(json, path, "policy_enforced"),
    status: required_field(json, path, "status"),
    summary: required_field(json, path, "summary"),
    conditions: ReadOnlyArray::from_array(conditions),
  }
}

///|
/// Participation satisfaction summary for a review request on its active revision.
#derive(Eq, Debug)
pub(all) struct ReviewParticipationSummary {
  rule_label : String
  satisfied : Bool
  blocked : Bool
  credited_count : Int32
  required_count : Int32
  outstanding_roles : ReadOnlyArray[String]
  summary : String
}

///|
pub impl ToJson for ReviewParticipationSummary with fn to_json(self) {
  Json::object({
    "rule_label": Json::string(self.rule_label),
    "satisfied": Json::boolean(self.satisfied),
    "blocked": Json::boolean(self.blocked),
    "credited_count": @json.to_json(self.credited_count),
    "required_count": @json.to_json(self.required_count),
    "outstanding_roles": Json::array(
      self.outstanding_roles.iter().map(Json::string).collect(),
    ),
    "summary": Json::string(self.summary),
  })
}

///|
pub impl @json.FromJson for ReviewParticipationSummary with fn from_json(
  json,
  path,
) {
  let outstanding_roles : Array[String] = required_field(
    json, path, "outstanding_roles",
  )
  {
    rule_label: required_field(json, path, "rule_label"),
    satisfied: required_field(json, path, "satisfied"),
    blocked: required_field(json, path, "blocked"),
    credited_count: required_non_negative_int32(json, path, "credited_count"),
    required_count: required_non_negative_int32(json, path, "required_count"),
    outstanding_roles: ReadOnlyArray::from_array(outstanding_roles),
    summary: required_field(json, path, "summary"),
  }
}

///|
/// How the responding actor identity was resolved when a decision was recorded.
#derive(Eq, Debug)
pub(all) enum ReviewActorAuthorityKind {
  Authenticated
  Configured
}

///|
pub fn ReviewActorAuthorityKind::label(
  self : ReviewActorAuthorityKind,
) -> String {
  match self {
    Authenticated => "Authenticated"
    Configured => "Configured"
  }
}

///|
pub impl ToJson for ReviewActorAuthorityKind with fn to_json(self) {
  Json::string(self.label())
}

///|
pub impl @json.FromJson for ReviewActorAuthorityKind with fn from_json(
  json,
  path,
) {
  match json {
    String("Authenticated") => Authenticated
    String("Configured") => Configured
    String(other) =>
      raise path.error("unknown ReviewActorAuthorityKind variant \"\{other}\"")
    _ => raise path.error("expected a string for ReviewActorAuthorityKind")
  }
}

///|
/// One recorded review decision (either active-revision or prior-revision
/// historical decision).
#derive(Eq, Debug)
pub(all) struct ReviewDecisionRecord {
  idempotency_key : String
  request_id : String
  artifact_revision : String
  policy_version : String
  actual_actor : String
  actor_display_name : String
  actor_authority_kind : ReviewActorAuthorityKind
  represented_principal : String
  delegation_id : String?
  selection_reason : String
  authority_basis : String
  response_kind : ReviewResponseKindDto
  independence_status : ReviewIndependenceStatusDto
  independence_summary : String
  note : String
  recorded_at_ms : Int64
  is_historical : Bool
  trusted_writer_source : String
}

///|
pub impl ToJson for ReviewDecisionRecord with fn to_json(self) {
  let obj : Map[String, Json] = {
    "idempotency_key": Json::string(self.idempotency_key),
    "request_id": Json::string(self.request_id),
    "artifact_revision": Json::string(self.artifact_revision),
    "policy_version": Json::string(self.policy_version),
    "actual_actor": Json::string(self.actual_actor),
    "actor_display_name": Json::string(self.actor_display_name),
    "actor_authority_kind": self.actor_authority_kind.to_json(),
    "represented_principal": Json::string(self.represented_principal),
    "selection_reason": Json::string(self.selection_reason),
    "authority_basis": Json::string(self.authority_basis),
    "response_kind": self.response_kind.to_json(),
    "independence_status": self.independence_status.to_json(),
    "independence_summary": Json::string(self.independence_summary),
    "note": Json::string(self.note),
    "recorded_at_ms": @json.to_json(self.recorded_at_ms),
    "is_historical": Json::boolean(self.is_historical),
    "trusted_writer_source": Json::string(self.trusted_writer_source),
  }
  if self.delegation_id is Some(d) {
    obj["delegation_id"] = Json::string(d)
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for ReviewDecisionRecord with fn from_json(json, path) {
  {
    idempotency_key: required_field(json, path, "idempotency_key"),
    request_id: required_field(json, path, "request_id"),
    artifact_revision: required_field(json, path, "artifact_revision"),
    policy_version: required_field(json, path, "policy_version"),
    actual_actor: required_field(json, path, "actual_actor"),
    actor_display_name: required_field(json, path, "actor_display_name"),
    actor_authority_kind: required_field(json, path, "actor_authority_kind"),
    represented_principal: required_field(json, path, "represented_principal"),
    delegation_id: optional_field(json, path, "delegation_id"),
    selection_reason: required_field(json, path, "selection_reason"),
    authority_basis: required_field(json, path, "authority_basis"),
    response_kind: required_field(json, path, "response_kind"),
    independence_status: required_field(json, path, "independence_status"),
    independence_summary: required_field(json, path, "independence_summary"),
    note: required_field(json, path, "note"),
    recorded_at_ms: required_non_negative_int64(json, path, "recorded_at_ms"),
    is_historical: required_field(json, path, "is_historical"),
    trusted_writer_source: required_field(json, path, "trusted_writer_source"),
  }
}

///|
/// One routed review request surfaced in `Home / My reviews` and the Approval
/// revision-comparison view.
#derive(Eq, Debug)
pub(all) struct ReviewRequestSummary {
  id : String
  artifact_id : String
  artifact_title : String
  artifact_kind : String
  artifact_path : String?
  revision : String
  raci_role : ReviewRaciRole
  action_label : String
  workflow_trail : String
  requester : String
  author : String?
  selection_reason : String
  assignment_source : String
  authority_statement : String
  policy_version : String
  question : String
  progress_effect : String
  previous_revision_label : String?
  previous_revision_summary : String
  requested_change_summary : String
  linked_product : String?
  linked_capability : String?
  linked_component : String?
  can_respond : Bool
  cannot_respond_reason : String?
  participation : ReviewParticipationSummary
  independence : ReviewIndependenceSummary
  decisions : ReadOnlyArray[ReviewDecisionRecord]
}

///|
pub fn ReviewRequestSummary::compare(
  self : ReviewRequestSummary,
  other : ReviewRequestSummary,
) -> Int32 {
  let c1 = compare_code_points(self.id, other.id)
  if c1 != 0 {
    return c1
  }
  compare_code_points(self.artifact_id, other.artifact_id)
}

///|
pub impl ToJson for ReviewRequestSummary with fn to_json(self) {
  let obj : Map[String, Json] = {
    "id": Json::string(self.id),
    "artifact_id": Json::string(self.artifact_id),
    "artifact_title": Json::string(self.artifact_title),
    "artifact_kind": Json::string(self.artifact_kind),
    "revision": Json::string(self.revision),
    "raci_role": self.raci_role.to_json(),
    "action_label": Json::string(self.action_label),
    "workflow_trail": Json::string(self.workflow_trail),
    "requester": Json::string(self.requester),
    "selection_reason": Json::string(self.selection_reason),
    "assignment_source": Json::string(self.assignment_source),
    "authority_statement": Json::string(self.authority_statement),
    "policy_version": Json::string(self.policy_version),
    "question": Json::string(self.question),
    "progress_effect": Json::string(self.progress_effect),
    "previous_revision_summary": Json::string(self.previous_revision_summary),
    "requested_change_summary": Json::string(self.requested_change_summary),
    "can_respond": Json::boolean(self.can_respond),
    "participation": self.participation.to_json(),
    "independence": self.independence.to_json(),
    "decisions": Json::array(
      self.decisions.iter().map(d => d.to_json()).collect(),
    ),
  }
  if self.artifact_path is Some(v) {
    obj["artifact_path"] = Json::string(v)
  }
  if self.author is Some(v) {
    obj["author"] = Json::string(v)
  }
  if self.previous_revision_label is Some(v) {
    obj["previous_revision_label"] = Json::string(v)
  }
  if self.linked_product is Some(v) {
    obj["linked_product"] = Json::string(v)
  }
  if self.linked_capability is Some(v) {
    obj["linked_capability"] = Json::string(v)
  }
  if self.linked_component is Some(v) {
    obj["linked_component"] = Json::string(v)
  }
  if self.cannot_respond_reason is Some(v) {
    obj["cannot_respond_reason"] = Json::string(v)
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for ReviewRequestSummary with fn from_json(json, path) {
  let decisions : Array[ReviewDecisionRecord] = required_field(
    json, path, "decisions",
  )
  {
    id: required_field(json, path, "id"),
    artifact_id: required_field(json, path, "artifact_id"),
    artifact_title: required_field(json, path, "artifact_title"),
    artifact_kind: required_field(json, path, "artifact_kind"),
    artifact_path: optional_field(json, path, "artifact_path"),
    revision: required_field(json, path, "revision"),
    raci_role: required_field(json, path, "raci_role"),
    action_label: required_field(json, path, "action_label"),
    workflow_trail: required_field(json, path, "workflow_trail"),
    requester: required_field(json, path, "requester"),
    author: optional_field(json, path, "author"),
    selection_reason: required_field(json, path, "selection_reason"),
    assignment_source: required_field(json, path, "assignment_source"),
    authority_statement: required_field(json, path, "authority_statement"),
    policy_version: required_field(json, path, "policy_version"),
    question: required_field(json, path, "question"),
    progress_effect: required_field(json, path, "progress_effect"),
    previous_revision_label: optional_field(
      json, path, "previous_revision_label",
    ),
    previous_revision_summary: required_field(
      json, path, "previous_revision_summary",
    ),
    requested_change_summary: required_field(
      json, path, "requested_change_summary",
    ),
    linked_product: optional_field(json, path, "linked_product"),
    linked_capability: optional_field(json, path, "linked_capability"),
    linked_component: optional_field(json, path, "linked_component"),
    can_respond: required_field(json, path, "can_respond"),
    cannot_respond_reason: optional_field(json, path, "cannot_respond_reason"),
    participation: required_field(json, path, "participation"),
    independence: required_field(json, path, "independence"),
    decisions: ReadOnlyArray::from_array(decisions),
  }
}

///|
/// Non-blocking `Informed` notice rendered under `Recent` with zero pending actions.
#derive(Eq, Debug)
pub(all) struct ReviewNotice {
  id : String
  artifact_id : String
  artifact_title : String
  artifact_kind : String
  artifact_path : String?
  revision : String
  workflow_trail : String
  selection_reason : String
  summary : String
  recorded_at_ms : Int64
}

///|
pub fn ReviewNotice::compare(
  self : ReviewNotice,
  other : ReviewNotice,
) -> Int32 {
  if self.recorded_at_ms != other.recorded_at_ms {
    return if self.recorded_at_ms > other.recorded_at_ms { -1 } else { 1 }
  }
  compare_code_points(self.id, other.id)
}

///|
pub impl ToJson for ReviewNotice with fn to_json(self) {
  let obj : Map[String, Json] = {
    "id": Json::string(self.id),
    "artifact_id": Json::string(self.artifact_id),
    "artifact_title": Json::string(self.artifact_title),
    "artifact_kind": Json::string(self.artifact_kind),
    "revision": Json::string(self.revision),
    "workflow_trail": Json::string(self.workflow_trail),
    "selection_reason": Json::string(self.selection_reason),
    "summary": Json::string(self.summary),
    "recorded_at_ms": @json.to_json(self.recorded_at_ms),
  }
  if self.artifact_path is Some(v) {
    obj["artifact_path"] = Json::string(v)
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for ReviewNotice with fn from_json(json, path) {
  {
    id: required_field(json, path, "id"),
    artifact_id: required_field(json, path, "artifact_id"),
    artifact_title: required_field(json, path, "artifact_title"),
    artifact_kind: required_field(json, path, "artifact_kind"),
    artifact_path: optional_field(json, path, "artifact_path"),
    revision: required_field(json, path, "revision"),
    workflow_trail: required_field(json, path, "workflow_trail"),
    selection_reason: required_field(json, path, "selection_reason"),
    summary: required_field(json, path, "summary"),
    recorded_at_ms: required_non_negative_int64(json, path, "recorded_at_ms"),
  }
}

///|
/// Reply to `list_workspace_reviews`.
#derive(Eq, Debug)
pub(all) struct WorkspaceReviewsReport {
  workspace : WorkspaceId
  configured : Bool
  actor : WorkActorSummary
  requests : ReadOnlyArray[ReviewRequestSummary]
  recent_notices : ReadOnlyArray[ReviewNotice]
  problems : ReadOnlyArray[String]
}

///|
pub impl ToJson for WorkspaceReviewsReport with fn to_json(self) {
  Json::object({
    "workspace": self.workspace.to_json(),
    "configured": Json::boolean(self.configured),
    "actor": self.actor.to_json(),
    "requests": Json::array(
      self.requests.iter().map(r => r.to_json()).collect(),
    ),
    "recent_notices": Json::array(
      self.recent_notices.iter().map(n => n.to_json()).collect(),
    ),
    "problems": Json::array(self.problems.iter().map(Json::string).collect()),
  })
}

///|
pub impl @json.FromJson for WorkspaceReviewsReport with fn from_json(json, path) {
  let requests : Array[ReviewRequestSummary] = required_field(
    json, path, "requests",
  )
  let recent_notices : Array[ReviewNotice] = required_field(
    json, path, "recent_notices",
  )
  let problems : Array[String] = required_field(json, path, "problems")
  {
    workspace: required_field(json, path, "workspace"),
    configured: required_field(json, path, "configured"),
    actor: required_field(json, path, "actor"),
    requests: ReadOnlyArray::from_array(requests),
    recent_notices: ReadOnlyArray::from_array(recent_notices),
    problems: ReadOnlyArray::from_array(problems),
  }
}

///|
/// Request payload for `submit_review_response`.
#derive(Eq, Debug)
pub(all) struct SubmitReviewResponse {
  workspace : WorkspaceRef
  request_id : String
  expected_revision : String
  idempotency_key : String
  response_kind : ReviewResponseKindDto
  note : String
}

///|
pub impl ToJson for SubmitReviewResponse with fn to_json(self) {
  Json::object({
    "workspace": self.workspace.to_json(),
    "request_id": Json::string(self.request_id),
    "expected_revision": Json::string(self.expected_revision),
    "idempotency_key": Json::string(self.idempotency_key),
    "response_kind": self.response_kind.to_json(),
    "note": Json::string(self.note),
  })
}

///|
pub impl @json.FromJson for SubmitReviewResponse with fn from_json(json, path) {
  {
    workspace: required_field(json, path, "workspace"),
    request_id: required_field(json, path, "request_id"),
    expected_revision: required_field(json, path, "expected_revision"),
    idempotency_key: required_field(json, path, "idempotency_key"),
    response_kind: required_field(json, path, "response_kind"),
    note: required_field(json, path, "note"),
  }
}

///|
/// Typed reply to `submit_review_response`.
#derive(Eq, Debug)
pub(all) enum SubmitReviewResponseReply {
  Accepted(record~ : ReviewDecisionRecord, report~ : WorkspaceReviewsReport)
  Duplicate(record~ : ReviewDecisionRecord, report~ : WorkspaceReviewsReport)
  StaleRevision(
    expected~ : String,
    received~ : String,
    report~ : WorkspaceReviewsReport,
  )
  IdempotencyConflict(idempotency_key~ : String, reason~ : String)
  AuthorityDenied(reason~ : String)
  Unavailable(reason~ : String)
}

///|
pub impl ToJson for SubmitReviewResponseReply with fn to_json(self) {
  match self {
    Accepted(record~, report~) =>
      Json::object({
        "Accepted": Json::object({
          "record": record.to_json(),
          "report": report.to_json(),
        }),
      })
    Duplicate(record~, report~) =>
      Json::object({
        "Duplicate": Json::object({
          "record": record.to_json(),
          "report": report.to_json(),
        }),
      })
    StaleRevision(expected~, received~, report~) =>
      Json::object({
        "StaleRevision": Json::object({
          "expected": Json::string(expected),
          "received": Json::string(received),
          "report": report.to_json(),
        }),
      })
    IdempotencyConflict(idempotency_key~, reason~) =>
      Json::object({
        "IdempotencyConflict": Json::object({
          "idempotency_key": Json::string(idempotency_key),
          "reason": Json::string(reason),
        }),
      })
    AuthorityDenied(reason~) =>
      Json::object({
        "AuthorityDenied": Json::object({ "reason": Json::string(reason) }),
      })
    Unavailable(reason~) =>
      Json::object({
        "Unavailable": Json::object({ "reason": Json::string(reason) }),
      })
  }
}

///|
pub impl @json.FromJson for SubmitReviewResponseReply with fn from_json(
  json,
  path,
) {
  guard json is Object(cases) else {
    raise path.error(
      "expected a single-key object for SubmitReviewResponseReply",
    )
  }
  let (name, payload, at) = single_case(
    cases, path, "SubmitReviewResponseReply",
  )
  match name {
    "Accepted" =>
      Accepted(
        record=required_field(payload, at, "record"),
        report=required_field(payload, at, "report"),
      )
    "Duplicate" =>
      Duplicate(
        record=required_field(payload, at, "record"),
        report=required_field(payload, at, "report"),
      )
    "StaleRevision" =>
      StaleRevision(
        expected=required_field(payload, at, "expected"),
        received=required_field(payload, at, "received"),
        report=required_field(payload, at, "report"),
      )
    "IdempotencyConflict" =>
      IdempotencyConflict(
        idempotency_key=required_field(payload, at, "idempotency_key"),
        reason=required_field(payload, at, "reason"),
      )
    "AuthorityDenied" =>
      AuthorityDenied(reason=required_field(payload, at, "reason"))
    "Unavailable" => Unavailable(reason=required_field(payload, at, "reason"))
    _ => raise at.error("unknown SubmitReviewResponseReply variant \"\{name}\"")
  }
}

///|
/// List routed review requests, recent `Informed` notices, and actor authority
/// summary for one workspace (`[reviews]` in `mission-control.toml` /
/// `mission-control.local.toml`).
pub let list_workspace_reviews : @proton_contract.Command[
  WorkspaceRef,
  WorkspaceReviewsReport,
] = @proton_contract.command("list_workspace_reviews")

///|
/// Submit a revision-bound, idempotent response to a routed review request.
/// Registered as `InternalRpcOnly` so hosted agents and external tool surfaces
/// cannot forge human review approvals.
pub let submit_review_response : @proton_contract.Command[
  SubmitReviewResponse,
  SubmitReviewResponseReply,
] = @proton_contract.command("submit_review_response")

///|
pub extend ReviewRaciRole with Eq::{not_equal, equal}

///|
pub extend ReviewRaciRole with @debug.Debug::{to_repr}

///|
pub extend ReviewRaciRole with ToJson::{to_json}

///|
pub extend ReviewRaciRole with @json.FromJson::{from_json}

///|
pub extend ReviewResponseKindDto with Eq::{not_equal, equal}

///|
pub extend ReviewResponseKindDto with @debug.Debug::{to_repr}

///|
pub extend ReviewResponseKindDto with ToJson::{to_json}

///|
pub extend ReviewResponseKindDto with @json.FromJson::{from_json}

///|
pub extend ReviewIndependenceStatusDto with Eq::{not_equal, equal}

///|
pub extend ReviewIndependenceStatusDto with @debug.Debug::{to_repr}

///|
pub extend ReviewIndependenceStatusDto with ToJson::{to_json}

///|
pub extend ReviewIndependenceStatusDto with @json.FromJson::{from_json}

///|
pub extend ReviewConditionResultDto with Eq::{not_equal, equal}

///|
pub extend ReviewConditionResultDto with @debug.Debug::{to_repr}

///|
pub extend ReviewConditionResultDto with ToJson::{to_json}

///|
pub extend ReviewConditionResultDto with @json.FromJson::{from_json}

///|
pub extend ReviewIndependenceSummary with Eq::{not_equal, equal}

///|
pub extend ReviewIndependenceSummary with @debug.Debug::{to_repr}

///|
pub extend ReviewIndependenceSummary with ToJson::{to_json}

///|
pub extend ReviewIndependenceSummary with @json.FromJson::{from_json}

///|
pub extend ReviewParticipationSummary with Eq::{not_equal, equal}

///|
pub extend ReviewParticipationSummary with @debug.Debug::{to_repr}

///|
pub extend ReviewParticipationSummary with ToJson::{to_json}

///|
pub extend ReviewParticipationSummary with @json.FromJson::{from_json}

///|
pub extend ReviewActorAuthorityKind with Eq::{not_equal, equal}

///|
pub extend ReviewActorAuthorityKind with @debug.Debug::{to_repr}

///|
pub extend ReviewActorAuthorityKind with ToJson::{to_json}

///|
pub extend ReviewActorAuthorityKind with @json.FromJson::{from_json}

///|
pub extend ReviewDecisionRecord with Eq::{not_equal, equal}

///|
pub extend ReviewDecisionRecord with @debug.Debug::{to_repr}

///|
pub extend ReviewDecisionRecord with ToJson::{to_json}

///|
pub extend ReviewDecisionRecord with @json.FromJson::{from_json}

///|
pub extend ReviewRequestSummary with Eq::{not_equal, equal}

///|
pub extend ReviewRequestSummary with @debug.Debug::{to_repr}

///|
pub extend ReviewRequestSummary with ToJson::{to_json}

///|
pub extend ReviewRequestSummary with @json.FromJson::{from_json}

///|
pub extend ReviewNotice with Eq::{not_equal, equal}

///|
pub extend ReviewNotice with @debug.Debug::{to_repr}

///|
pub extend ReviewNotice with ToJson::{to_json}

///|
pub extend ReviewNotice with @json.FromJson::{from_json}

///|
pub extend WorkspaceReviewsReport with Eq::{not_equal, equal}

///|
pub extend WorkspaceReviewsReport with @debug.Debug::{to_repr}

///|
pub extend WorkspaceReviewsReport with ToJson::{to_json}

///|
pub extend WorkspaceReviewsReport with @json.FromJson::{from_json}

///|
pub extend SubmitReviewResponse with Eq::{not_equal, equal}

///|
pub extend SubmitReviewResponse with @debug.Debug::{to_repr}

///|
pub extend SubmitReviewResponse with ToJson::{to_json}

///|
pub extend SubmitReviewResponse with @json.FromJson::{from_json}

///|
pub extend SubmitReviewResponseReply with Eq::{not_equal, equal}

///|
pub extend SubmitReviewResponseReply with @debug.Debug::{to_repr}

///|
pub extend SubmitReviewResponseReply with ToJson::{to_json}

///|
pub extend SubmitReviewResponseReply with @json.FromJson::{from_json}
