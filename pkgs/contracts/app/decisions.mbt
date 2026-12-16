// Wire DTOs and commands for extended Rego decision replay and Delivery Review
// DRY explanation (`read_workspace_decision`, Wave 7 DEC-1..DEC-3).

///|
/// Outcome of replaying a recorded `DecisionReplayEvidence` against a policy.
#derive(Eq, Debug)
pub(all) enum DecisionReplayVerification {
  Verified
  PolicyVersionMismatch(recorded~ : String, current~ : String)
  InputDigestMismatch(recorded~ : String, computed~ : String)
  VerdictDrift(details~ : ReadOnlyArray[String])
}

///|
pub fn DecisionReplayVerification::label(
  self : DecisionReplayVerification,
) -> String {
  match self {
    Verified => "Verified"
    PolicyVersionMismatch(..) => "Policy version mismatch"
    InputDigestMismatch(..) => "Input digest mismatch"
    VerdictDrift(..) => "Verdict drift"
  }
}

///|
pub impl ToJson for DecisionReplayVerification with fn to_json(self) {
  match self {
    Verified => Json::string("Verified")
    PolicyVersionMismatch(recorded~, current~) =>
      Json::object({
        "PolicyVersionMismatch": Json::object({
          "recorded": Json::string(recorded),
          "current": Json::string(current),
        }),
      })
    InputDigestMismatch(recorded~, computed~) =>
      Json::object({
        "InputDigestMismatch": Json::object({
          "recorded": Json::string(recorded),
          "computed": Json::string(computed),
        }),
      })
    VerdictDrift(details~) =>
      Json::object({
        "VerdictDrift": Json::object({
          "details": Json::array(details.iter().map(Json::string).collect()),
        }),
      })
  }
}

///|
pub impl @json.FromJson for DecisionReplayVerification with fn from_json(
  json,
  path,
) {
  match json {
    String("Verified") => Verified
    Object(obj) if obj.length() == 1 =>
      match obj.get("PolicyVersionMismatch") {
        Some(payload) => {
          let p = path.add_key("PolicyVersionMismatch")
          PolicyVersionMismatch(
            recorded=required_field(payload, p, "recorded"),
            current=required_field(payload, p, "current"),
          )
        }
        None =>
          match obj.get("InputDigestMismatch") {
            Some(payload) => {
              let p = path.add_key("InputDigestMismatch")
              InputDigestMismatch(
                recorded=required_field(payload, p, "recorded"),
                computed=required_field(payload, p, "computed"),
              )
            }
            None =>
              match obj.get("VerdictDrift") {
                Some(payload) => {
                  let p = path.add_key("VerdictDrift")
                  let arr : Array[String] = required_field(
                    payload, p, "details",
                  )
                  VerdictDrift(details=ReadOnlyArray::from_array(arr))
                }
                None =>
                  raise @json.JsonDecodeError(
                    (path, "Unknown DecisionReplayVerification constructor"),
                  )
              }
          }
      }
    _ =>
      raise @json.JsonDecodeError(
        (path, "Expected DecisionReplayVerification string or wrapper object"),
      )
  }
}

///|
/// One evaluated Rego decision check (mandatory or advisory).
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct DecisionCheckDto {
  name : String
  rego_rule : String
  passed : Bool
  mandatory : Bool
  detail : String
}

///|
/// Actor-independent review gate summary embedded in a decision replay.
#derive(Eq, Debug)
pub(all) struct DecisionReviewsSummaryDto {
  configured : Bool
  problem_count : Int32
  required_count : Int32
  satisfied_count : Int32
  pending_count : Int32
  blocked_count : Int32
  approvals_complete : Bool
  effective_tier : Int32
  missing_approvals : ReadOnlyArray[String]
}

///|
pub impl ToJson for DecisionReviewsSummaryDto with fn to_json(self) {
  Json::object({
    "configured": Json::boolean(self.configured),
    "problem_count": @json.to_json(self.problem_count),
    "required_count": @json.to_json(self.required_count),
    "satisfied_count": @json.to_json(self.satisfied_count),
    "pending_count": @json.to_json(self.pending_count),
    "blocked_count": @json.to_json(self.blocked_count),
    "approvals_complete": Json::boolean(self.approvals_complete),
    "effective_tier": @json.to_json(self.effective_tier),
    "missing_approvals": Json::array(
      self.missing_approvals.iter().map(Json::string).collect(),
    ),
  })
}

///|
pub impl @json.FromJson for DecisionReviewsSummaryDto with fn from_json(
  json,
  path,
) {
  let missing : Array[String] = required_field(json, path, "missing_approvals")
  {
    configured: required_field(json, path, "configured"),
    problem_count: required_field(json, path, "problem_count"),
    required_count: required_field(json, path, "required_count"),
    satisfied_count: required_field(json, path, "satisfied_count"),
    pending_count: required_field(json, path, "pending_count"),
    blocked_count: required_field(json, path, "blocked_count"),
    approvals_complete: required_field(json, path, "approvals_complete"),
    effective_tier: required_field(json, path, "effective_tier"),
    missing_approvals: ReadOnlyArray::from_array(missing),
  }
}

///|
/// Self-contained Rego decision replay evidence (for drift detection across CLI
/// and server).
#derive(Eq, Debug)
pub(all) struct DecisionReplayEvidence {
  policy_id : String
  policy_digest : String
  input_digest : String
  canonical_input_json : String
  allow : Bool
  advisory_only_dry : Bool
  mandatory_checks : ReadOnlyArray[DecisionCheckDto]
  advisory_checks : ReadOnlyArray[DecisionCheckDto]
  blocking_reasons : ReadOnlyArray[String]
  advisory_reasons : ReadOnlyArray[String]
  reviews_summary : DecisionReviewsSummaryDto
}

///|
pub impl ToJson for DecisionReplayEvidence with fn to_json(self) {
  Json::object({
    "policy_id": Json::string(self.policy_id),
    "policy_digest": Json::string(self.policy_digest),
    "input_digest": Json::string(self.input_digest),
    "canonical_input_json": Json::string(self.canonical_input_json),
    "allow": Json::boolean(self.allow),
    "advisory_only_dry": Json::boolean(self.advisory_only_dry),
    "mandatory_checks": Json::array(
      self.mandatory_checks.iter().map(c => c.to_json()).collect(),
    ),
    "advisory_checks": Json::array(
      self.advisory_checks.iter().map(c => c.to_json()).collect(),
    ),
    "blocking_reasons": Json::array(
      self.blocking_reasons.iter().map(Json::string).collect(),
    ),
    "advisory_reasons": Json::array(
      self.advisory_reasons.iter().map(Json::string).collect(),
    ),
    "reviews_summary": self.reviews_summary.to_json(),
  })
}

///|
pub impl @json.FromJson for DecisionReplayEvidence with fn from_json(json, path) {
  let mandatory : Array[DecisionCheckDto] = required_field(
    json, path, "mandatory_checks",
  )
  let advisory : Array[DecisionCheckDto] = required_field(
    json, path, "advisory_checks",
  )
  let blocking : Array[String] = required_field(json, path, "blocking_reasons")
  let adv_reasons : Array[String] = required_field(
    json, path, "advisory_reasons",
  )
  {
    policy_id: required_field(json, path, "policy_id"),
    policy_digest: required_field(json, path, "policy_digest"),
    input_digest: required_field(json, path, "input_digest"),
    canonical_input_json: required_field(json, path, "canonical_input_json"),
    allow: required_field(json, path, "allow"),
    advisory_only_dry: required_field(json, path, "advisory_only_dry"),
    mandatory_checks: ReadOnlyArray::from_array(mandatory),
    advisory_checks: ReadOnlyArray::from_array(advisory),
    blocking_reasons: ReadOnlyArray::from_array(blocking),
    advisory_reasons: ReadOnlyArray::from_array(adv_reasons),
    reviews_summary: required_field(json, path, "reviews_summary"),
  }
}

///|
/// Per-intent-item Rego decision replay result.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct ItemDecisionReplay {
  item_id : String
  slug : String
  title : String
  stage : String
  replay : DecisionReplayEvidence
}

///|
/// One line of a snapshot-derived source comparison snippet.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct DrySnippetLine {
  line_number : Int32
  text : String
  highlighted : Bool
}

///|
/// One code location (candidate or target) in a DRY finding comparison.
#derive(Eq, Debug)
pub(all) struct DryCodeSite {
  file : String
  name : String
  revision : String
  start_line : Int32
  end_line : Int32
  start_offset : Int32
  end_offset : Int32
  caller_count : Int32?
  reference_coverage : String
  snippet_lines : ReadOnlyArray[DrySnippetLine]
  snippet_note : String?
}

///|
pub impl ToJson for DryCodeSite with fn to_json(self) {
  let obj : Map[String, Json] = {
    "file": Json::string(self.file),
    "name": Json::string(self.name),
    "revision": Json::string(self.revision),
    "start_line": @json.to_json(self.start_line),
    "end_line": @json.to_json(self.end_line),
    "start_offset": @json.to_json(self.start_offset),
    "end_offset": @json.to_json(self.end_offset),
    "reference_coverage": Json::string(self.reference_coverage),
    "snippet_lines": Json::array(
      self.snippet_lines.iter().map(l => l.to_json()).collect(),
    ),
  }
  if self.caller_count is Some(c) {
    obj["caller_count"] = @json.to_json(c)
  }
  if self.snippet_note is Some(n) {
    obj["snippet_note"] = Json::string(n)
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for DryCodeSite with fn from_json(json, path) {
  let lines : Array[DrySnippetLine] = required_field(
    json, path, "snippet_lines",
  )
  {
    file: required_field(json, path, "file"),
    name: required_field(json, path, "name"),
    revision: required_field(json, path, "revision"),
    start_line: required_field(json, path, "start_line"),
    end_line: required_field(json, path, "end_line"),
    start_offset: required_field(json, path, "start_offset"),
    end_offset: required_field(json, path, "end_offset"),
    caller_count: optional_field(json, path, "caller_count"),
    reference_coverage: required_field(json, path, "reference_coverage"),
    snippet_lines: ReadOnlyArray::from_array(lines),
    snippet_note: optional_field(json, path, "snippet_note"),
  }
}

///|
/// One real analyzer contribution line for match or reuse confidence.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct DryContributionEntry {
  factor : String
  points : Int32
  max_points : Int32
  detail : String
}

///|
/// Transparent assessment status for one rubric dimension (never inventing
/// points for unassessed dimensions).
#derive(Eq, Debug)
pub(all) enum DryDimensionStatus {
  Assessed(points~ : Int32, max_points~ : Int32, detail~ : String)
  Incomplete(reason~ : String)
  NotAssessed(reason~ : String)
}

///|
pub impl ToJson for DryDimensionStatus with fn to_json(self) {
  match self {
    Assessed(points~, max_points~, detail~) =>
      Json::object({
        "Assessed": Json::object({
          "points": @json.to_json(points),
          "max_points": @json.to_json(max_points),
          "detail": Json::string(detail),
        }),
      })
    Incomplete(reason~) =>
      Json::object({
        "Incomplete": Json::object({ "reason": Json::string(reason) }),
      })
    NotAssessed(reason~) =>
      Json::object({
        "NotAssessed": Json::object({ "reason": Json::string(reason) }),
      })
  }
}

///|
pub impl @json.FromJson for DryDimensionStatus with fn from_json(json, path) {
  guard json is Object(obj) && obj.length() == 1 else {
    raise @json.JsonDecodeError(
      (path, "Expected DryDimensionStatus constructor wrapper"),
    )
  }
  match obj.get("Assessed") {
    Some(payload) => {
      let p = path.add_key("Assessed")
      Assessed(
        points=required_field(payload, p, "points"),
        max_points=required_field(payload, p, "max_points"),
        detail=required_field(payload, p, "detail"),
      )
    }
    None =>
      match obj.get("Incomplete") {
        Some(payload) => {
          let p = path.add_key("Incomplete")
          Incomplete(reason=required_field(payload, p, "reason"))
        }
        None =>
          match obj.get("NotAssessed") {
            Some(payload) => {
              let p = path.add_key("NotAssessed")
              NotAssessed(reason=required_field(payload, p, "reason"))
            }
            None =>
              raise @json.JsonDecodeError(
                (path, "Unknown DryDimensionStatus constructor"),
              )
          }
      }
  }
}

///|
/// One rubric dimension row displayed in the `Results` tab of `Delivery checks`.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct DryDimensionEntry {
  name : String
  status : DryDimensionStatus
}

///|
/// Versioned DRY analyzer rubric weights from `pkgs/resource/analysis`.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct DryRubricSummary {
  version : String
  body : Int32
  signature : Int32
  visibility : Int32
  dependency : Int32
  targets : Int32
  compatible : Int32
  debit : Int32
  require_references : Bool
}

///|
/// Detailed DRY finding for the `Repeated code` and `Compare source` tabs of
/// `Delivery checks`.
#derive(Eq, Debug)
pub(all) struct DryFindingDetail {
  id : String
  status : String
  title : String
  explanation : String
  action : String
  match_confidence : Int32
  reuse_confidence : Int32
  debit : Int32
  candidate_site : DryCodeSite
  target_site : DryCodeSite
  evidence_bullets : ReadOnlyArray[String]
  contrary_facts : ReadOnlyArray[String]
  missing_checks : ReadOnlyArray[String]
  contributions : ReadOnlyArray[DryContributionEntry]
}

///|
pub impl ToJson for DryFindingDetail with fn to_json(self) {
  Json::object({
    "id": Json::string(self.id),
    "status": Json::string(self.status),
    "title": Json::string(self.title),
    "explanation": Json::string(self.explanation),
    "action": Json::string(self.action),
    "match_confidence": @json.to_json(self.match_confidence),
    "reuse_confidence": @json.to_json(self.reuse_confidence),
    "debit": @json.to_json(self.debit),
    "candidate_site": self.candidate_site.to_json(),
    "target_site": self.target_site.to_json(),
    "evidence_bullets": Json::array(
      self.evidence_bullets.iter().map(Json::string).collect(),
    ),
    "contrary_facts": Json::array(
      self.contrary_facts.iter().map(Json::string).collect(),
    ),
    "missing_checks": Json::array(
      self.missing_checks.iter().map(Json::string).collect(),
    ),
    "contributions": Json::array(
      self.contributions.iter().map(c => c.to_json()).collect(),
    ),
  })
}

///|
pub impl @json.FromJson for DryFindingDetail with fn from_json(json, path) {
  let ev : Array[String] = required_field(json, path, "evidence_bullets")
  let contrary : Array[String] = required_field(json, path, "contrary_facts")
  let missing : Array[String] = required_field(json, path, "missing_checks")
  let contribs : Array[DryContributionEntry] = required_field(
    json, path, "contributions",
  )
  {
    id: required_field(json, path, "id"),
    status: required_field(json, path, "status"),
    title: required_field(json, path, "title"),
    explanation: required_field(json, path, "explanation"),
    action: required_field(json, path, "action"),
    match_confidence: required_field(json, path, "match_confidence"),
    reuse_confidence: required_field(json, path, "reuse_confidence"),
    debit: required_field(json, path, "debit"),
    candidate_site: required_field(json, path, "candidate_site"),
    target_site: required_field(json, path, "target_site"),
    evidence_bullets: ReadOnlyArray::from_array(ev),
    contrary_facts: ReadOnlyArray::from_array(contrary),
    missing_checks: ReadOnlyArray::from_array(missing),
    contributions: ReadOnlyArray::from_array(contribs),
  }
}

///|
/// Assessed DRY summary for Delivery -> Review.
#derive(Eq, Debug)
pub(all) struct DryDecisionSummary {
  change_score : Int32?
  score_complete : Bool
  coverage : String
  advisory_only : Bool
  rubric : DryRubricSummary
  dimensions : ReadOnlyArray[DryDimensionEntry]
  findings : ReadOnlyArray[DryFindingDetail]
  missing : ReadOnlyArray[String]
  diagnostic : String?
}

///|
pub impl ToJson for DryDecisionSummary with fn to_json(self) {
  let obj : Map[String, Json] = {
    "score_complete": Json::boolean(self.score_complete),
    "coverage": Json::string(self.coverage),
    "advisory_only": Json::boolean(self.advisory_only),
    "rubric": self.rubric.to_json(),
    "dimensions": Json::array(
      self.dimensions.iter().map(d => d.to_json()).collect(),
    ),
    "findings": Json::array(
      self.findings.iter().map(f => f.to_json()).collect(),
    ),
    "missing": Json::array(self.missing.iter().map(Json::string).collect()),
  }
  if self.change_score is Some(sc) {
    obj["change_score"] = @json.to_json(sc)
  }
  if self.diagnostic is Some(diag) {
    obj["diagnostic"] = Json::string(diag)
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for DryDecisionSummary with fn from_json(json, path) {
  let dims : Array[DryDimensionEntry] = required_field(json, path, "dimensions")
  let findings : Array[DryFindingDetail] = required_field(
    json, path, "findings",
  )
  let missing : Array[String] = required_field(json, path, "missing")
  {
    change_score: optional_field(json, path, "change_score"),
    score_complete: required_field(json, path, "score_complete"),
    coverage: required_field(json, path, "coverage"),
    advisory_only: required_field(json, path, "advisory_only"),
    rubric: required_field(json, path, "rubric"),
    dimensions: ReadOnlyArray::from_array(dims),
    findings: ReadOnlyArray::from_array(findings),
    missing: ReadOnlyArray::from_array(missing),
    diagnostic: optional_field(json, path, "diagnostic"),
  }
}

///|
/// Reply payload for `read_workspace_decision`.
#derive(Eq, Debug)
pub(all) struct WorkspaceDecisionReport {
  workspace : WorkspaceId
  configured_dry : Bool
  configured_reviews : Bool
  dry_report : DryDecisionSummary?
  items : ReadOnlyArray[ItemDecisionReplay]
  workspace_replay : DecisionReplayEvidence
  problems : ReadOnlyArray[String]
}

///|
pub impl ToJson for WorkspaceDecisionReport with fn to_json(self) {
  let obj : Map[String, Json] = {
    "workspace": self.workspace.to_json(),
    "configured_dry": Json::boolean(self.configured_dry),
    "configured_reviews": Json::boolean(self.configured_reviews),
    "items": Json::array(self.items.iter().map(i => i.to_json()).collect()),
    "workspace_replay": self.workspace_replay.to_json(),
    "problems": Json::array(self.problems.iter().map(Json::string).collect()),
  }
  if self.dry_report is Some(dr) {
    obj["dry_report"] = dr.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WorkspaceDecisionReport with fn from_json(
  json,
  path,
) {
  let items : Array[ItemDecisionReplay] = required_field(json, path, "items")
  let problems : Array[String] = required_field(json, path, "problems")
  {
    workspace: required_field(json, path, "workspace"),
    configured_dry: required_field(json, path, "configured_dry"),
    configured_reviews: required_field(json, path, "configured_reviews"),
    dry_report: optional_field(json, path, "dry_report"),
    items: ReadOnlyArray::from_array(items),
    workspace_replay: required_field(json, path, "workspace_replay"),
    problems: ReadOnlyArray::from_array(problems),
  }
}

///|
/// Reads per-item and workspace-level Rego decision replay evidence together
/// with optional workspace-confined DRY findings, snapshot source excerpts, and
/// honest analyzer rubric contributions.
pub let read_workspace_decision : @proton_contract.Command[
  WorkspaceRef,
  WorkspaceDecisionReport,
] = @proton_contract.command("read_workspace_decision")

///|
pub extend DecisionReplayVerification with Eq::{not_equal, equal}

///|
pub extend DecisionReplayVerification with @debug.Debug::{to_repr}

///|
pub extend DecisionReplayVerification with ToJson::{to_json}

///|
pub extend DecisionReplayVerification with @json.FromJson::{from_json}

///|
pub extend DecisionCheckDto with Eq::{not_equal, equal}

///|
pub extend DecisionCheckDto with @debug.Debug::{to_repr}

///|
pub extend DecisionCheckDto with ToJson::{to_json}

///|
pub extend DecisionCheckDto with @json.FromJson::{from_json}

///|
pub extend DecisionReviewsSummaryDto with Eq::{not_equal, equal}

///|
pub extend DecisionReviewsSummaryDto with @debug.Debug::{to_repr}

///|
pub extend DecisionReviewsSummaryDto with ToJson::{to_json}

///|
pub extend DecisionReviewsSummaryDto with @json.FromJson::{from_json}

///|
pub extend DecisionReplayEvidence with Eq::{not_equal, equal}

///|
pub extend DecisionReplayEvidence with @debug.Debug::{to_repr}

///|
pub extend DecisionReplayEvidence with ToJson::{to_json}

///|
pub extend DecisionReplayEvidence with @json.FromJson::{from_json}

///|
pub extend ItemDecisionReplay with Eq::{not_equal, equal}

///|
pub extend ItemDecisionReplay with @debug.Debug::{to_repr}

///|
pub extend ItemDecisionReplay with ToJson::{to_json}

///|
pub extend ItemDecisionReplay with @json.FromJson::{from_json}

///|
pub extend DrySnippetLine with Eq::{not_equal, equal}

///|
pub extend DrySnippetLine with @debug.Debug::{to_repr}

///|
pub extend DrySnippetLine with ToJson::{to_json}

///|
pub extend DrySnippetLine with @json.FromJson::{from_json}

///|
pub extend DryCodeSite with Eq::{not_equal, equal}

///|
pub extend DryCodeSite with @debug.Debug::{to_repr}

///|
pub extend DryCodeSite with ToJson::{to_json}

///|
pub extend DryCodeSite with @json.FromJson::{from_json}

///|
pub extend DryContributionEntry with Eq::{not_equal, equal}

///|
pub extend DryContributionEntry with @debug.Debug::{to_repr}

///|
pub extend DryContributionEntry with ToJson::{to_json}

///|
pub extend DryContributionEntry with @json.FromJson::{from_json}

///|
pub extend DryDimensionStatus with Eq::{not_equal, equal}

///|
pub extend DryDimensionStatus with @debug.Debug::{to_repr}

///|
pub extend DryDimensionStatus with ToJson::{to_json}

///|
pub extend DryDimensionStatus with @json.FromJson::{from_json}

///|
pub extend DryDimensionEntry with Eq::{not_equal, equal}

///|
pub extend DryDimensionEntry with @debug.Debug::{to_repr}

///|
pub extend DryDimensionEntry with ToJson::{to_json}

///|
pub extend DryDimensionEntry with @json.FromJson::{from_json}

///|
pub extend DryRubricSummary with Eq::{not_equal, equal}

///|
pub extend DryRubricSummary with @debug.Debug::{to_repr}

///|
pub extend DryRubricSummary with ToJson::{to_json}

///|
pub extend DryRubricSummary with @json.FromJson::{from_json}

///|
pub extend DryFindingDetail with Eq::{not_equal, equal}

///|
pub extend DryFindingDetail with @debug.Debug::{to_repr}

///|
pub extend DryFindingDetail with ToJson::{to_json}

///|
pub extend DryFindingDetail with @json.FromJson::{from_json}

///|
pub extend DryDecisionSummary with Eq::{not_equal, equal}

///|
pub extend DryDecisionSummary with @debug.Debug::{to_repr}

///|
pub extend DryDecisionSummary with ToJson::{to_json}

///|
pub extend DryDecisionSummary with @json.FromJson::{from_json}

///|
pub extend WorkspaceDecisionReport with Eq::{not_equal, equal}

///|
pub extend WorkspaceDecisionReport with @debug.Debug::{to_repr}

///|
pub extend WorkspaceDecisionReport with ToJson::{to_json}

///|
pub extend WorkspaceDecisionReport with @json.FromJson::{from_json}
