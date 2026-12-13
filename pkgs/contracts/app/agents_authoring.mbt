// Authoring action target, verification report, exact decimal score delta,
// proposal admission state, and typed `apply_agent_proposal` wire contracts.
// Every union uses constructor-wrapper JSON encoding across all four targets.

///|
/// Server-resolvable target reference bound to an AI agent authoring action.
#derive(Eq, Debug)
pub(all) enum AgentActionTargetDto {
  WorkspaceTarget(workspace_id~ : String)
  DocumentPath(workspace_id~ : String, path~ : String)
  ResourceTarget(workspace_id~ : String, resource_id~ : String)
  PartRange(workspace_id~ : String, path~ : String, part_id~ : String)
  FindingRef(
    workspace_id~ : String,
    document_path~ : String,
    document_fingerprint~ : String,
    rule_id~ : String,
    part_id_or_ordinal~ : String,
    occurrence_index~ : Int32,
  )
  DictionaryTarget(workspace_id~ : String, graph_id~ : String?)
  RulePackTarget(workspace_id~ : String, pack_path~ : String)
  ProductForm(ProductFormTarget)
}

///|
pub impl ToJson for AgentActionTargetDto with fn to_json(self) {
  match self {
    WorkspaceTarget(workspace_id~) =>
      { "WorkspaceTarget": { "workspace_id": Json::string(workspace_id) } }
    DocumentPath(workspace_id~, path~) =>
      {
        "DocumentPath": {
          "workspace_id": Json::string(workspace_id),
          "path": Json::string(path),
        },
      }
    ResourceTarget(workspace_id~, resource_id~) =>
      {
        "ResourceTarget": {
          "workspace_id": Json::string(workspace_id),
          "resource_id": Json::string(resource_id),
        },
      }
    PartRange(workspace_id~, path~, part_id~) =>
      {
        "PartRange": {
          "workspace_id": Json::string(workspace_id),
          "path": Json::string(path),
          "part_id": Json::string(part_id),
        },
      }
    FindingRef(
      workspace_id~,
      document_path~,
      document_fingerprint~,
      rule_id~,
      part_id_or_ordinal~,
      occurrence_index~,
    ) =>
      {
        "FindingRef": {
          "workspace_id": Json::string(workspace_id),
          "document_path": Json::string(document_path),
          "document_fingerprint": Json::string(document_fingerprint),
          "rule_id": Json::string(rule_id),
          "part_id_or_ordinal": Json::string(part_id_or_ordinal),
          "occurrence_index": Json::number(occurrence_index.to_double()),
        },
      }
    DictionaryTarget(workspace_id~, graph_id~) =>
      {
        "DictionaryTarget": {
          "workspace_id": Json::string(workspace_id),
          "graph_id": match graph_id {
            Some(g) => Json::string(g)
            None => Json::null()
          },
        },
      }
    RulePackTarget(workspace_id~, pack_path~) =>
      {
        "RulePackTarget": {
          "workspace_id": Json::string(workspace_id),
          "pack_path": Json::string(pack_path),
        },
      }
    ProductForm(form) => { "ProductForm": form.to_json() }
  }
}

///|
pub impl @json.FromJson for AgentActionTargetDto with fn from_json(json, path) {
  guard json is Object(outer) && outer.length() == 1 else {
    raise path.error("expected single-key AgentActionTargetDto object")
  }
  match outer.get("WorkspaceTarget") {
    Some(Object(b)) => {
      let p = path.add_key("WorkspaceTarget")
      return WorkspaceTarget(workspace_id=agent_req_str(b, p, "workspace_id"))
    }
    _ => ()
  }
  match outer.get("DocumentPath") {
    Some(Object(b)) => {
      let p = path.add_key("DocumentPath")
      return DocumentPath(
        workspace_id=agent_req_str(b, p, "workspace_id"),
        path=agent_req_str(b, p, "path"),
      )
    }
    _ => ()
  }
  match outer.get("ResourceTarget") {
    Some(Object(b)) => {
      let p = path.add_key("ResourceTarget")
      return ResourceTarget(
        workspace_id=agent_req_str(b, p, "workspace_id"),
        resource_id=agent_req_str(b, p, "resource_id"),
      )
    }
    _ => ()
  }
  match outer.get("PartRange") {
    Some(Object(b)) => {
      let p = path.add_key("PartRange")
      return PartRange(
        workspace_id=agent_req_str(b, p, "workspace_id"),
        path=agent_req_str(b, p, "path"),
        part_id=agent_req_str(b, p, "part_id"),
      )
    }
    _ => ()
  }
  match outer.get("FindingRef") {
    Some(Object(b)) => {
      let p = path.add_key("FindingRef")
      let occ = agent_req_int32(b, p, "occurrence_index")
      if occ < 0 {
        raise p
          .add_key("occurrence_index")
          .error("occurrence_index must be non-negative")
      }
      return FindingRef(
        workspace_id=agent_req_str(b, p, "workspace_id"),
        document_path=agent_req_str(b, p, "document_path"),
        document_fingerprint=agent_req_str(b, p, "document_fingerprint"),
        rule_id=agent_req_str(b, p, "rule_id"),
        part_id_or_ordinal=agent_req_str(b, p, "part_id_or_ordinal"),
        occurrence_index=occ,
      )
    }
    _ => ()
  }
  match outer.get("DictionaryTarget") {
    Some(Object(b)) => {
      let p = path.add_key("DictionaryTarget")
      return DictionaryTarget(
        workspace_id=agent_req_str(b, p, "workspace_id"),
        graph_id=agent_opt_str(b, p, "graph_id"),
      )
    }
    _ => ()
  }
  match outer.get("RulePackTarget") {
    Some(Object(b)) => {
      let p = path.add_key("RulePackTarget")
      return RulePackTarget(
        workspace_id=agent_req_str(b, p, "workspace_id"),
        pack_path=agent_req_str(b, p, "pack_path"),
      )
    }
    _ => ()
  }
  match outer.get("ProductForm") {
    Some(v) =>
      return ProductForm(@json.from_json(v, path=path.add_key("ProductForm")))
    None => ()
  }
  raise path.error("unknown AgentActionTargetDto variant")
}

///|
/// Target kind tag declared in an `AgentActionDescriptorDto`.
#derive(Eq, Debug)
pub(all) enum AgentActionTargetKindDto {
  WorkspaceKind
  DocumentPathKind
  ResourceIdKind
  PartRangeKind
  FindingRefKind
  DictionaryTargetKind
  RulePackTargetKind
  ProductFormKind
}

///|
pub impl ToJson for AgentActionTargetKindDto with fn to_json(self) {
  match self {
    WorkspaceKind => Json::string("WorkspaceKind")
    DocumentPathKind => Json::string("DocumentPathKind")
    ResourceIdKind => Json::string("ResourceIdKind")
    PartRangeKind => Json::string("PartRangeKind")
    FindingRefKind => Json::string("FindingRefKind")
    DictionaryTargetKind => Json::string("DictionaryTargetKind")
    RulePackTargetKind => Json::string("RulePackTargetKind")
    ProductFormKind => Json::string("ProductFormKind")
  }
}

///|
pub impl @json.FromJson for AgentActionTargetKindDto with fn from_json(
  json,
  path,
) {
  match json {
    String("WorkspaceKind") => WorkspaceKind
    String("DocumentPathKind") => DocumentPathKind
    String("ResourceIdKind") => ResourceIdKind
    String("PartRangeKind") => PartRangeKind
    String("FindingRefKind") => FindingRefKind
    String("DictionaryTargetKind") => DictionaryTargetKind
    String("RulePackTargetKind") => RulePackTargetKind
    String("ProductFormKind") => ProductFormKind
    _ => raise path.error("expected AgentActionTargetKindDto")
  }
}

///|
/// Descriptor for one registered authoring action returned by
/// `list_agent_actions`.
#derive(Eq, Debug)
pub(all) struct AgentActionDescriptorDto {
  id : String
  display_name : String
  description : String
  supported_targets : Array[AgentActionTargetKindDto]
  default_mutation_policy : AgentMutationPolicyDto
}

///|
pub impl ToJson for AgentActionDescriptorDto with fn to_json(self) {
  {
    "id": Json::string(self.id),
    "display_name": Json::string(self.display_name),
    "description": Json::string(self.description),
    "supported_targets": Json::array(
      self.supported_targets.map(k => k.to_json()),
    ),
    "default_mutation_policy": self.default_mutation_policy.to_json(),
  }
}

///|
pub impl @json.FromJson for AgentActionDescriptorDto with fn from_json(
  json,
  path,
) {
  guard json is Object(obj) else {
    raise path.error("expected AgentActionDescriptorDto object")
  }
  let supported_targets : Array[AgentActionTargetKindDto] = match
    obj.get("supported_targets") {
    Some(v) => @json.from_json(v, path=path.add_key("supported_targets"))
    None => raise path.add_key("supported_targets").error("missing field")
  }
  let default_mutation_policy : AgentMutationPolicyDto = match
    obj.get("default_mutation_policy") {
    Some(v) => @json.from_json(v, path=path.add_key("default_mutation_policy"))
    None => raise path.add_key("default_mutation_policy").error("missing field")
  }
  {
    id: agent_req_str(obj, path, "id"),
    display_name: agent_req_str(obj, path, "display_name"),
    description: agent_req_str(obj, path, "description"),
    supported_targets,
    default_mutation_policy,
  }
}

///|
/// Replayable admission state for a `ReadOnly` single-file agent proposal.
#derive(Eq, Debug)
pub(all) enum ProposalAdmissionStateDto {
  PendingVerification
  Eligible
  BlockedByVerification(reason~ : String)
  Applying
  Applied
  Stale
  Superseded
}

///|
pub impl ToJson for ProposalAdmissionStateDto with fn to_json(self) {
  match self {
    PendingVerification => Json::string("PendingVerification")
    Eligible => Json::string("Eligible")
    BlockedByVerification(reason~) =>
      { "BlockedByVerification": { "reason": Json::string(reason) } }
    Applying => Json::string("Applying")
    Applied => Json::string("Applied")
    Stale => Json::string("Stale")
    Superseded => Json::string("Superseded")
  }
}

///|
pub impl @json.FromJson for ProposalAdmissionStateDto with fn from_json(
  json,
  path,
) {
  match json {
    String("PendingVerification") => PendingVerification
    String("Eligible") => Eligible
    String("Applying") => Applying
    String("Applied") => Applied
    String("Stale") => Stale
    String("Superseded") => Superseded
    Object(outer) => {
      if outer.length() != 1 {
        raise path.error("expected single-key ProposalAdmissionStateDto")
      }
      match outer.get("BlockedByVerification") {
        Some(Object(b)) =>
          return BlockedByVerification(
            reason=agent_req_str(
              b,
              path.add_key("BlockedByVerification"),
              "reason",
            ),
          )
        _ => ()
      }
      raise path.error("unknown ProposalAdmissionStateDto variant")
    }
    _ => raise path.error("expected ProposalAdmissionStateDto")
  }
}

///|
/// Overall outcome status of an agent verification check or report.
#derive(Eq, Debug)
pub(all) enum AgentVerificationStatusDto {
  Passed
  PassedWithWarnings
  Failed
}

///|
pub impl ToJson for AgentVerificationStatusDto with fn to_json(self) {
  match self {
    Passed => Json::string("Passed")
    PassedWithWarnings => Json::string("PassedWithWarnings")
    Failed => Json::string("Failed")
  }
}

///|
pub impl @json.FromJson for AgentVerificationStatusDto with fn from_json(
  json,
  path,
) {
  match json {
    String("Passed") => Passed
    String("PassedWithWarnings") => PassedWithWarnings
    String("Failed") => Failed
    _ => raise path.error("expected AgentVerificationStatusDto")
  }
}

///|
/// Domain validator that emitted a verification check.
#derive(Eq, Debug)
pub(all) enum AgentVerificationDomainDto {
  Okf
  Ears
  Rdf
  Rego
  Rubric
}

///|
pub impl ToJson for AgentVerificationDomainDto with fn to_json(self) {
  match self {
    Okf => Json::string("Okf")
    Ears => Json::string("Ears")
    Rdf => Json::string("Rdf")
    Rego => Json::string("Rego")
    Rubric => Json::string("Rubric")
  }
}

///|
pub impl @json.FromJson for AgentVerificationDomainDto with fn from_json(
  json,
  path,
) {
  match json {
    String("Okf") => Okf
    String("Ears") => Ears
    String("Rdf") => Rdf
    String("Rego") => Rego
    String("Rubric") => Rubric
    _ => raise path.error("expected AgentVerificationDomainDto")
  }
}

///|
/// One check item inside an `AgentVerificationReportDto`.
#derive(Eq, Debug)
pub(all) struct AgentVerificationCheckDto {
  id : String
  domain : AgentVerificationDomainDto
  status : AgentVerificationStatusDto
  message : String
  path : String?
}

///|
pub impl ToJson for AgentVerificationCheckDto with fn to_json(self) {
  {
    "id": Json::string(self.id),
    "domain": self.domain.to_json(),
    "status": self.status.to_json(),
    "message": Json::string(self.message),
    "path": match self.path {
      Some(p) => Json::string(p)
      None => Json::null()
    },
  }
}

///|
pub impl @json.FromJson for AgentVerificationCheckDto with fn from_json(
  json,
  path,
) {
  guard json is Object(obj) else {
    raise path.error("expected AgentVerificationCheckDto object")
  }
  let domain : AgentVerificationDomainDto = match obj.get("domain") {
    Some(v) => @json.from_json(v, path=path.add_key("domain"))
    None => raise path.add_key("domain").error("missing field")
  }
  let status : AgentVerificationStatusDto = match obj.get("status") {
    Some(v) => @json.from_json(v, path=path.add_key("status"))
    None => raise path.add_key("status").error("missing field")
  }
  {
    id: agent_req_str(obj, path, "id"),
    domain,
    status,
    message: agent_req_str(obj, path, "message"),
    path: agent_opt_str(obj, path, "path"),
  }
}

///|
/// Exact string-encoded decimal rubric score comparison across an authoring
/// turn (preserving exact `@numerics.Decimal` precision across JS/Wasm/native).
#derive(Eq, Debug)
pub(all) struct AgentScoreDeltaDto {
  before : String
  after : String
  delta : String
  resolved_findings : Int32
  new_findings : Int32
}

///|
pub impl ToJson for AgentScoreDeltaDto with fn to_json(self) {
  {
    "before": Json::string(self.before),
    "after": Json::string(self.after),
    "delta": Json::string(self.delta),
    "resolved_findings": Json::number(self.resolved_findings.to_double()),
    "new_findings": Json::number(self.new_findings.to_double()),
  }
}

///|
pub impl @json.FromJson for AgentScoreDeltaDto with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected AgentScoreDeltaDto object")
  }
  let before = agent_req_str(obj, path, "before")
  let after = agent_req_str(obj, path, "after")
  let delta = agent_req_str(obj, path, "delta")
  let _ = @numerics.Decimal(before) catch {
    _ => raise path.add_key("before").error("invalid exact decimal '\{before}'")
  }
  let _ = @numerics.Decimal(after) catch {
    _ => raise path.add_key("after").error("invalid exact decimal '\{after}'")
  }
  let _ = @numerics.Decimal(delta) catch {
    _ => raise path.add_key("delta").error("invalid exact decimal '\{delta}'")
  }
  let resolved_findings = agent_req_int32(obj, path, "resolved_findings")
  let new_findings = agent_req_int32(obj, path, "new_findings")
  if resolved_findings < 0 {
    raise path
      .add_key("resolved_findings")
      .error("resolved_findings must be non-negative")
  }
  if new_findings < 0 {
    raise path
      .add_key("new_findings")
      .error("new_findings must be non-negative")
  }
  { before, after, delta, resolved_findings, new_findings, }
}

///|
/// Post-turn domain verification report attached to a turn or proposal.
#derive(Eq, Debug)
pub(all) struct AgentVerificationReportDto {
  status : AgentVerificationStatusDto
  checks : Array[AgentVerificationCheckDto]
  score_delta : AgentScoreDeltaDto?
}

///|
pub impl ToJson for AgentVerificationReportDto with fn to_json(self) {
  {
    "status": self.status.to_json(),
    "checks": Json::array(self.checks.map(c => c.to_json())),
    "score_delta": match self.score_delta {
      Some(sd) => sd.to_json()
      None => Json::null()
    },
  }
}

///|
pub impl @json.FromJson for AgentVerificationReportDto with fn from_json(
  json,
  path,
) {
  guard json is Object(obj) else {
    raise path.error("expected AgentVerificationReportDto object")
  }
  let status : AgentVerificationStatusDto = match obj.get("status") {
    Some(v) => @json.from_json(v, path=path.add_key("status"))
    None => raise path.add_key("status").error("missing field")
  }
  let checks : Array[AgentVerificationCheckDto] = match obj.get("checks") {
    Some(v) => @json.from_json(v, path=path.add_key("checks"))
    None => raise path.add_key("checks").error("missing field")
  }
  let score_delta : AgentScoreDeltaDto? = match obj.get("score_delta") {
    None | Some(Null) => None
    Some(v) => Some(@json.from_json(v, path=path.add_key("score_delta")))
  }
  { status, checks, score_delta, }
}

///|
/// Single-file `ReadOnly` draft proposal bound to a turn and pre-turn raw-byte
/// base fingerprint.
#derive(Eq, Debug)
pub(all) struct AgentProposalDto {
  proposal_id : String
  turn_id : String
  target_path : String
  base_fingerprint : String?
  content_digest : String
  summary : String
  proposed_content : String
  admission : ProposalAdmissionStateDto
}

///|
pub impl ToJson for AgentProposalDto with fn to_json(self) {
  {
    "proposal_id": Json::string(self.proposal_id),
    "turn_id": Json::string(self.turn_id),
    "target_path": Json::string(self.target_path),
    "base_fingerprint": match self.base_fingerprint {
      Some(fp) => Json::string(fp)
      None => Json::null()
    },
    "content_digest": Json::string(self.content_digest),
    "summary": Json::string(self.summary),
    "proposed_content": Json::string(self.proposed_content),
    "admission": self.admission.to_json(),
  }
}

///|
pub impl @json.FromJson for AgentProposalDto with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected AgentProposalDto object")
  }
  let admission : ProposalAdmissionStateDto = match obj.get("admission") {
    Some(v) => @json.from_json(v, path=path.add_key("admission"))
    None => raise path.add_key("admission").error("missing field")
  }
  {
    proposal_id: agent_req_str(obj, path, "proposal_id"),
    turn_id: agent_req_str(obj, path, "turn_id"),
    target_path: agent_req_str(obj, path, "target_path"),
    base_fingerprint: agent_opt_str(obj, path, "base_fingerprint"),
    content_digest: agent_req_str(obj, path, "content_digest"),
    summary: agent_req_str(obj, path, "summary"),
    proposed_content: agent_req_str(obj, path, "proposed_content"),
    admission,
  }
}

///|
/// Request to list registered AI agent authoring actions for an open workspace.
#derive(Eq, Debug)
pub(all) struct ListAgentActionsRequest {
  workspace_id : String?
}

///|
pub impl ToJson for ListAgentActionsRequest with fn to_json(self) {
  {
    "workspace_id": match self.workspace_id {
      Some(v) => Json::string(v)
      None => Json::null()
    },
  }
}

///|
pub impl @json.FromJson for ListAgentActionsRequest with fn from_json(
  json,
  path,
) {
  guard json is Object(obj) else {
    raise path.error("expected ListAgentActionsRequest object")
  }
  { workspace_id: agent_opt_str(obj, path, "workspace_id"), }
}

///|
/// Request to atomically apply one verified `ReadOnly` single-file proposal.
#derive(Eq, Debug)
pub(all) struct ApplyAgentProposalRequest {
  session_id : String
  turn_id : String
  proposal_id : String
  expected_fingerprint : String?
}

///|
pub impl ToJson for ApplyAgentProposalRequest with fn to_json(self) {
  {
    "session_id": Json::string(self.session_id),
    "turn_id": Json::string(self.turn_id),
    "proposal_id": Json::string(self.proposal_id),
    "expected_fingerprint": match self.expected_fingerprint {
      Some(fp) => Json::string(fp)
      None => Json::null()
    },
  }
}

///|
pub impl @json.FromJson for ApplyAgentProposalRequest with fn from_json(
  json,
  path,
) {
  guard json is Object(obj) else {
    raise path.error("expected ApplyAgentProposalRequest object")
  }
  {
    session_id: agent_req_str(obj, path, "session_id"),
    turn_id: agent_req_str(obj, path, "turn_id"),
    proposal_id: agent_req_str(obj, path, "proposal_id"),
    expected_fingerprint: agent_opt_str(obj, path, "expected_fingerprint"),
  }
}

///|
/// Typed outcome returned by `apply_agent_proposal` over the hub and control
/// endpoint (constructor-wrapper JSON union).
#derive(Eq, Debug)
pub(all) enum ApplyAgentProposalReply {
  Applied(
    session_id~ : String,
    turn_id~ : String,
    proposal_id~ : String,
    target_path~ : String,
    applied_fingerprint~ : String,
  )
  StaleConflict(
    target_path~ : String,
    expected_fingerprint~ : String?,
    current_fingerprint~ : String?,
    reason~ : String,
  )
  BlockedByVerification(proposal_id~ : String, reason~ : String)
  AlreadyApplied(proposal_id~ : String, target_path~ : String)
  NotFound(reason~ : String)
  OutOfScope(target_path~ : String, reason~ : String)
  ApplyFailed(reason~ : String)
}

///|
pub impl ToJson for ApplyAgentProposalReply with fn to_json(self) {
  match self {
    Applied(
      session_id~,
      turn_id~,
      proposal_id~,
      target_path~,
      applied_fingerprint~,
    ) =>
      {
        "Applied": {
          "session_id": Json::string(session_id),
          "turn_id": Json::string(turn_id),
          "proposal_id": Json::string(proposal_id),
          "target_path": Json::string(target_path),
          "applied_fingerprint": Json::string(applied_fingerprint),
        },
      }
    StaleConflict(
      target_path~,
      expected_fingerprint~,
      current_fingerprint~,
      reason~,
    ) =>
      {
        "StaleConflict": {
          "target_path": Json::string(target_path),
          "expected_fingerprint": match expected_fingerprint {
            Some(v) => Json::string(v)
            None => Json::null()
          },
          "current_fingerprint": match current_fingerprint {
            Some(v) => Json::string(v)
            None => Json::null()
          },
          "reason": Json::string(reason),
        },
      }
    BlockedByVerification(proposal_id~, reason~) =>
      {
        "BlockedByVerification": {
          "proposal_id": Json::string(proposal_id),
          "reason": Json::string(reason),
        },
      }
    AlreadyApplied(proposal_id~, target_path~) =>
      {
        "AlreadyApplied": {
          "proposal_id": Json::string(proposal_id),
          "target_path": Json::string(target_path),
        },
      }
    NotFound(reason~) => { "NotFound": { "reason": Json::string(reason) } }
    OutOfScope(target_path~, reason~) =>
      {
        "OutOfScope": {
          "target_path": Json::string(target_path),
          "reason": Json::string(reason),
        },
      }
    ApplyFailed(reason~) =>
      { "ApplyFailed": { "reason": Json::string(reason) } }
  }
}

///|
pub impl @json.FromJson for ApplyAgentProposalReply with fn from_json(
  json,
  path,
) {
  guard json is Object(outer) && outer.length() == 1 else {
    raise path.error("expected single-key ApplyAgentProposalReply object")
  }
  match outer.get("Applied") {
    Some(Object(b)) => {
      let p = path.add_key("Applied")
      return Applied(
        session_id=agent_req_str(b, p, "session_id"),
        turn_id=agent_req_str(b, p, "turn_id"),
        proposal_id=agent_req_str(b, p, "proposal_id"),
        target_path=agent_req_str(b, p, "target_path"),
        applied_fingerprint=agent_req_str(b, p, "applied_fingerprint"),
      )
    }
    _ => ()
  }
  match outer.get("StaleConflict") {
    Some(Object(b)) => {
      let p = path.add_key("StaleConflict")
      return StaleConflict(
        target_path=agent_req_str(b, p, "target_path"),
        expected_fingerprint=agent_opt_str(b, p, "expected_fingerprint"),
        current_fingerprint=agent_opt_str(b, p, "current_fingerprint"),
        reason=agent_req_str(b, p, "reason"),
      )
    }
    _ => ()
  }
  match outer.get("BlockedByVerification") {
    Some(Object(b)) => {
      let p = path.add_key("BlockedByVerification")
      return BlockedByVerification(
        proposal_id=agent_req_str(b, p, "proposal_id"),
        reason=agent_req_str(b, p, "reason"),
      )
    }
    _ => ()
  }
  match outer.get("AlreadyApplied") {
    Some(Object(b)) => {
      let p = path.add_key("AlreadyApplied")
      return AlreadyApplied(
        proposal_id=agent_req_str(b, p, "proposal_id"),
        target_path=agent_req_str(b, p, "target_path"),
      )
    }
    _ => ()
  }
  match outer.get("NotFound") {
    Some(Object(b)) => {
      let p = path.add_key("NotFound")
      return NotFound(reason=agent_req_str(b, p, "reason"))
    }
    _ => ()
  }
  match outer.get("OutOfScope") {
    Some(Object(b)) => {
      let p = path.add_key("OutOfScope")
      return OutOfScope(
        target_path=agent_req_str(b, p, "target_path"),
        reason=agent_req_str(b, p, "reason"),
      )
    }
    _ => ()
  }
  match outer.get("ApplyFailed") {
    Some(Object(b)) => {
      let p = path.add_key("ApplyFailed")
      return ApplyFailed(reason=agent_req_str(b, p, "reason"))
    }
    _ => ()
  }
  raise path.error("unknown ApplyAgentProposalReply variant")
}

///|
/// Lists available built-in AI agent authoring actions and their target scopes.
pub let list_agent_actions : @proton_contract.Command[
  ListAgentActionsRequest,
  Array[AgentActionDescriptorDto],
] = @proton_contract.command("list_agent_actions")

///|
/// Atomically applies one verified `ReadOnly` single-file agent proposal.
pub let apply_agent_proposal : @proton_contract.Command[
  ApplyAgentProposalRequest,
  ApplyAgentProposalReply,
] = @proton_contract.command("apply_agent_proposal")

///|
pub extend AgentActionTargetDto with Eq::{not_equal, equal}

///|
pub extend AgentActionTargetDto with @debug.Debug::{to_repr}

///|
pub extend AgentActionTargetDto with ToJson::{to_json}

///|
pub extend AgentActionTargetDto with @json.FromJson::{from_json}

///|
pub extend AgentActionTargetKindDto with Eq::{not_equal, equal}

///|
pub extend AgentActionTargetKindDto with @debug.Debug::{to_repr}

///|
pub extend AgentActionTargetKindDto with ToJson::{to_json}

///|
pub extend AgentActionTargetKindDto with @json.FromJson::{from_json}

///|
pub extend AgentActionDescriptorDto with Eq::{not_equal, equal}

///|
pub extend AgentActionDescriptorDto with @debug.Debug::{to_repr}

///|
pub extend AgentActionDescriptorDto with ToJson::{to_json}

///|
pub extend AgentActionDescriptorDto with @json.FromJson::{from_json}

///|
pub extend ProposalAdmissionStateDto with Eq::{not_equal, equal}

///|
pub extend ProposalAdmissionStateDto with @debug.Debug::{to_repr}

///|
pub extend ProposalAdmissionStateDto with ToJson::{to_json}

///|
pub extend ProposalAdmissionStateDto with @json.FromJson::{from_json}

///|
pub extend AgentVerificationStatusDto with Eq::{not_equal, equal}

///|
pub extend AgentVerificationStatusDto with @debug.Debug::{to_repr}

///|
pub extend AgentVerificationStatusDto with ToJson::{to_json}

///|
pub extend AgentVerificationStatusDto with @json.FromJson::{from_json}

///|
pub extend AgentVerificationDomainDto with Eq::{not_equal, equal}

///|
pub extend AgentVerificationDomainDto with @debug.Debug::{to_repr}

///|
pub extend AgentVerificationDomainDto with ToJson::{to_json}

///|
pub extend AgentVerificationDomainDto with @json.FromJson::{from_json}

///|
pub extend AgentVerificationCheckDto with Eq::{not_equal, equal}

///|
pub extend AgentVerificationCheckDto with @debug.Debug::{to_repr}

///|
pub extend AgentVerificationCheckDto with ToJson::{to_json}

///|
pub extend AgentVerificationCheckDto with @json.FromJson::{from_json}

///|
pub extend AgentScoreDeltaDto with Eq::{not_equal, equal}

///|
pub extend AgentScoreDeltaDto with @debug.Debug::{to_repr}

///|
pub extend AgentScoreDeltaDto with ToJson::{to_json}

///|
pub extend AgentScoreDeltaDto with @json.FromJson::{from_json}

///|
pub extend AgentVerificationReportDto with Eq::{not_equal, equal}

///|
pub extend AgentVerificationReportDto with @debug.Debug::{to_repr}

///|
pub extend AgentVerificationReportDto with ToJson::{to_json}

///|
pub extend AgentVerificationReportDto with @json.FromJson::{from_json}

///|
pub extend AgentProposalDto with Eq::{not_equal, equal}

///|
pub extend AgentProposalDto with @debug.Debug::{to_repr}

///|
pub extend AgentProposalDto with ToJson::{to_json}

///|
pub extend AgentProposalDto with @json.FromJson::{from_json}

///|
pub extend ListAgentActionsRequest with Eq::{not_equal, equal}

///|
pub extend ListAgentActionsRequest with @debug.Debug::{to_repr}

///|
pub extend ListAgentActionsRequest with ToJson::{to_json}

///|
pub extend ListAgentActionsRequest with @json.FromJson::{from_json}

///|
pub extend ApplyAgentProposalRequest with Eq::{not_equal, equal}

///|
pub extend ApplyAgentProposalRequest with @debug.Debug::{to_repr}

///|
pub extend ApplyAgentProposalRequest with ToJson::{to_json}

///|
pub extend ApplyAgentProposalRequest with @json.FromJson::{from_json}

///|
pub extend ApplyAgentProposalReply with Eq::{not_equal, equal}

///|
pub extend ApplyAgentProposalReply with @debug.Debug::{to_repr}

///|
pub extend ApplyAgentProposalReply with ToJson::{to_json}

///|
pub extend ApplyAgentProposalReply with @json.FromJson::{from_json}
