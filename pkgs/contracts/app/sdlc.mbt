///|
/// Wire DTO for a single finding emitted by a `DocumentScorer`.
#derive(Eq, Debug, ToJson)
pub(all) struct WireScoreFinding {
  scorer : String
  severity : String
  message : String
  document_path : String?
}

///|
pub impl @json.FromJson for WireScoreFinding with fn from_json(json, path) {
  {
    scorer: required_field(json, path, "scorer"),
    severity: required_field(json, path, "severity"),
    message: required_field(json, path, "message"),
    document_path: optional_field(json, path, "document_path"),
  }
}

///|
/// Wire DTO for the quality scorecard of one document in a reading packet.
#derive(Eq, Debug)
pub(all) struct WireDocumentScorecard {
  document_path : String
  score : Int32
  grade : String
  findings : ReadOnlyArray[WireScoreFinding]
}

///|
pub impl ToJson for WireDocumentScorecard with fn to_json(self) {
  Json::object({
    "document_path": Json::string(self.document_path),
    "score": @json.to_json(self.score),
    "grade": Json::string(self.grade),
    "findings": Json::array(
      self.findings.iter().map(f => f.to_json()).collect(),
    ),
  })
}

///|
pub impl @json.FromJson for WireDocumentScorecard with fn from_json(json, path) {
  let findings : Array[WireScoreFinding] = required_field(
    json, path, "findings",
  )
  {
    document_path: required_field(json, path, "document_path"),
    score: required_field(json, path, "score"),
    grade: required_field(json, path, "grade"),
    findings: ReadOnlyArray::from_array(findings),
  }
}

///|
/// Wire DTO for a single Rego policy gate check on an intent item.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct WireGateCheck {
  name : String
  source : String
  passed : Bool
  detail : String
}

///|
/// Wire DTO for the full scorecard and Rego gate evaluation of one intent item.
#derive(Eq, Debug)
pub(all) struct WireItemEvaluation {
  item_id : String
  slug : String
  stage : String
  score : Int32
  grade : String
  next_stage : String?
  gates_passed : Bool
  gates : ReadOnlyArray[WireGateCheck]
  documents : ReadOnlyArray[WireDocumentScorecard]
}

///|
pub impl ToJson for WireItemEvaluation with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("item_id", Json::string(self.item_id)),
    ("slug", Json::string(self.slug)),
    ("stage", Json::string(self.stage)),
    ("score", @json.to_json(self.score)),
    ("grade", Json::string(self.grade)),
    ("gates_passed", Json::boolean(self.gates_passed)),
    ("gates", Json::array(self.gates.iter().map(g => g.to_json()).collect())),
    (
      "documents",
      Json::array(self.documents.iter().map(d => d.to_json()).collect()),
    ),
  ])
  if self.next_stage is Some(ns) {
    obj["next_stage"] = Json::string(ns)
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireItemEvaluation with fn from_json(json, path) {
  let gates : Array[WireGateCheck] = required_field(json, path, "gates")
  let documents : Array[WireDocumentScorecard] = required_field(
    json, path, "documents",
  )
  {
    item_id: required_field(json, path, "item_id"),
    slug: required_field(json, path, "slug"),
    stage: required_field(json, path, "stage"),
    score: required_field(json, path, "score"),
    grade: required_field(json, path, "grade"),
    next_stage: optional_field(json, path, "next_stage"),
    gates_passed: required_field(json, path, "gates_passed"),
    gates: ReadOnlyArray::from_array(gates),
    documents: ReadOnlyArray::from_array(documents),
  }
}

///|
/// Wire DTO for the active workspace SDLC workflow configuration.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct WireWorkflowConfig {
  preset : String
  min_scorecard : Int32
  require_security_gate : Bool
  source_origin : String
}

///|
/// Wire reply to `evaluate_workspace_sdlc` and `save_workspace_workflow`.
#derive(Eq, Debug)
pub(all) struct WorkspaceSdlc {
  workspace : WorkspaceId
  rollup_score : Int32
  rollup_grade : String
  workflow : WireWorkflowConfig
  evaluations : ReadOnlyArray[WireItemEvaluation]
  policy_notes : ReadOnlyArray[String]
}

///|
pub impl ToJson for WorkspaceSdlc with fn to_json(self) {
  Json::object({
    "workspace": self.workspace.to_json(),
    "rollup_score": @json.to_json(self.rollup_score),
    "rollup_grade": Json::string(self.rollup_grade),
    "workflow": self.workflow.to_json(),
    "evaluations": Json::array(
      self.evaluations.iter().map(e => e.to_json()).collect(),
    ),
    "policy_notes": Json::array(
      self.policy_notes.iter().map(n => Json::string(n)).collect(),
    ),
  })
}

///|
pub impl @json.FromJson for WorkspaceSdlc with fn from_json(json, path) {
  let evaluations : Array[WireItemEvaluation] = required_field(
    json, path, "evaluations",
  )
  let policy_notes : Array[String] = required_field(json, path, "policy_notes")
  {
    workspace: required_field(json, path, "workspace"),
    rollup_score: required_field(json, path, "rollup_score"),
    rollup_grade: required_field(json, path, "rollup_grade"),
    workflow: required_field(json, path, "workflow"),
    evaluations: ReadOnlyArray::from_array(evaluations),
    policy_notes: ReadOnlyArray::from_array(policy_notes),
  }
}

///|
/// Wire request to `save_workspace_workflow`.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct SaveWorkspaceWorkflow {
  workspace : WorkspaceRef
  preset : String
  min_scorecard : Int32
  require_security_gate : Bool
}

///|
pub extend WireScoreFinding with Eq::{not_equal, equal}

///|
pub extend WireScoreFinding with @debug.Debug::{to_repr}

///|
pub extend WireScoreFinding with ToJson::{to_json}

///|
pub extend WireScoreFinding with @json.FromJson::{from_json}

///|
pub extend WireDocumentScorecard with Eq::{not_equal, equal}

///|
pub extend WireDocumentScorecard with @debug.Debug::{to_repr}

///|
pub extend WireDocumentScorecard with ToJson::{to_json}

///|
pub extend WireDocumentScorecard with @json.FromJson::{from_json}

///|
pub extend WireGateCheck with Eq::{not_equal, equal}

///|
pub extend WireGateCheck with @debug.Debug::{to_repr}

///|
pub extend WireGateCheck with ToJson::{to_json}

///|
pub extend WireGateCheck with @json.FromJson::{from_json}

///|
pub extend WireItemEvaluation with Eq::{not_equal, equal}

///|
pub extend WireItemEvaluation with @debug.Debug::{to_repr}

///|
pub extend WireItemEvaluation with ToJson::{to_json}

///|
pub extend WireItemEvaluation with @json.FromJson::{from_json}

///|
pub extend WireWorkflowConfig with Eq::{not_equal, equal}

///|
pub extend WireWorkflowConfig with @debug.Debug::{to_repr}

///|
pub extend WireWorkflowConfig with ToJson::{to_json}

///|
pub extend WireWorkflowConfig with @json.FromJson::{from_json}

///|
pub extend WorkspaceSdlc with Eq::{not_equal, equal}

///|
pub extend WorkspaceSdlc with @debug.Debug::{to_repr}

///|
pub extend WorkspaceSdlc with ToJson::{to_json}

///|
pub extend WorkspaceSdlc with @json.FromJson::{from_json}

///|
pub extend SaveWorkspaceWorkflow with Eq::{not_equal, equal}

///|
pub extend SaveWorkspaceWorkflow with @debug.Debug::{to_repr}

///|
pub extend SaveWorkspaceWorkflow with ToJson::{to_json}

///|
pub extend SaveWorkspaceWorkflow with @json.FromJson::{from_json}
