// Wire DTOs for workspace SDLC evaluation and `read_scorecard` (SRV-2, WIRE-1).
//
// Scores, points values, and weights use `@numerics.Decimal` in canonical
// string JSON form (plain notation with no exponent for values in 0..100 with
// at most 6 decimal places). Unions use the coding-standards union encoding:
// `{"Variant":{...}}` for payload variants and `"Variant"` for unit variants.

///|
fn is_plain_score_decimal_text(raw : String) -> Bool {
  if raw.is_empty() {
    return false
  }
  let n = raw.length()
  let mut dot = -1
  for i = 0; i < n; i = i + 1 {
    let cu = raw.code_unit_at(i)
    if cu == 46 {
      if dot >= 0 {
        return false
      }
      dot = i
    } else if cu < 48 || cu > 57 {
      return false
    }
  }
  let int_len = if dot >= 0 { dot } else { n }
  if int_len == 0 {
    return false
  }
  // Reject leading zeros such as "00" or "005".
  if int_len > 1 && raw.code_unit_at(0) == 48 {
    return false
  }
  if dot >= 0 {
    let frac_len = n - dot - 1
    if frac_len == 0 || frac_len > 6 {
      return false
    }
  }
  true
}

///|
fn parse_plain_score_decimal(
  raw : String,
  path : @json.JsonPath,
) -> @numerics.Decimal raise @json.JsonDecodeError {
  if !is_plain_score_decimal_text(raw) {
    raise path.error(
      "decimal value \"\{raw}\" must use plain notation in 0..100 with at most 6 decimal places",
    )
  }
  let d = @numerics.Decimal::Decimal(raw) catch {
    err => raise path.error("invalid decimal value \"\{raw}\": \{err}")
  }
  require_score_decimal(d, path)
}

///|
fn require_score_decimal(
  d : @numerics.Decimal,
  path : @json.JsonPath,
) -> @numerics.Decimal raise @json.JsonDecodeError {
  if d.is_negative() || d > @numerics.Decimal::from_int(100) {
    raise path.error("decimal value \{d} is outside 0..100")
  }
  if d != d.trunc(places=6) {
    raise path.error("decimal value \{d} has more than 6 decimal places")
  }
  d
}

///|
fn required_score_decimal(
  json : Json,
  path : @json.JsonPath,
  key : String,
) -> @numerics.Decimal raise @json.JsonDecodeError {
  let raw : String = required_field(json, path, key)
  parse_plain_score_decimal(raw, path.add_key(key))
}

///|
fn optional_score_decimal(
  json : Json,
  path : @json.JsonPath,
  key : String,
) -> @numerics.Decimal? raise @json.JsonDecodeError {
  match optional_field(json, path, key) {
    Some(raw) => Some(parse_plain_score_decimal(raw, path.add_key(key)))
    None => None
  }
}

///|
/// Severity of a scored validation finding on the wire: `"Error"`, `"Warning"`,
/// or `"Info"`.
#derive(Eq, Debug)
pub(all) enum WireFindingSeverity {
  Error
  Warning
  Info
}

///|
pub impl ToJson for WireFindingSeverity with fn to_json(self) {
  match self {
    Error => Json::string("Error")
    Warning => Json::string("Warning")
    Info => Json::string("Info")
  }
}

///|
pub impl @json.FromJson for WireFindingSeverity with fn from_json(json, path) {
  match json {
    String("Error") => Error
    String("Warning") => Warning
    String("Info") => Info
    _ =>
      raise path.error(
        "expected \"Error\", \"Warning\", or \"Info\" for WireFindingSeverity",
      )
  }
}

///|
/// Closed letter grade on the wire (`"A"`, `"B"`, `"C"`, `"D"`, or `"F"`).
#derive(Eq, Debug)
pub(all) enum WireGrade {
  A
  B
  C
  D
  F
}

///|
/// Returns the canonical uppercase letter for this wire grade.
pub fn WireGrade::to_string(self : WireGrade) -> String {
  match self {
    A => "A"
    B => "B"
    C => "C"
    D => "D"
    F => "F"
  }
}

///|
pub impl Show for WireGrade with fn output(self, logger) {
  logger.write_string(self.to_string())
}

///|
pub impl ToJson for WireGrade with fn to_json(self) {
  Json::string(self.to_string())
}

///|
pub extend WireGrade with Eq::{not_equal, equal}

///|
pub extend WireGrade with @debug.Debug::{to_repr}

///|
pub extend WireGrade with ToJson::{to_json}

///|
pub extend WireGrade with @json.FromJson::{from_json}

///|
pub impl @json.FromJson for WireGrade with fn from_json(json, path) {
  match json {
    String("A") => A
    String("B") => B
    String("C") => C
    String("D") => D
    String("F") => F
    _ =>
      raise path.error(
        "expected WireGrade \"A\", \"B\", \"C\", \"D\", or \"F\"",
      )
  }
}

///|
/// Outcome of scoring a target on the wire:
/// `{"Scored":{"score":"97.17","grade":"A"}}` or `"Unscored"`.
#derive(Eq, Debug)
pub(all) enum WireScoreOutcome {
  Scored(score~ : @numerics.Decimal, grade~ : WireGrade)
  Unscored
}

///|
pub impl ToJson for WireScoreOutcome with fn to_json(self) {
  match self {
    Scored(score~, grade~) =>
      Json::object({
        "Scored": Json::object({
          "score": score.to_json(),
          "grade": grade.to_json(),
        }),
      })
    Unscored => Json::string("Unscored")
  }
}

///|
pub impl @json.FromJson for WireScoreOutcome with fn from_json(json, path) {
  match json {
    String("Unscored") => Unscored
    Object(cases) => {
      guard cases.length() == 1 && cases.iter().head() is Some((name, payload)) else {
        raise path.error(
          "expected an object with one key or \"Unscored\" for WireScoreOutcome",
        )
      }
      let at = path.add_key(name)
      match name {
        "Scored" =>
          Scored(
            score=required_score_decimal(payload, at, "score"),
            grade=required_field(payload, at, "grade"),
          )
        _ => raise at.error("unknown WireScoreOutcome variant \"\{name}\"")
      }
    }
    _ =>
      raise path.error(
        "expected {\"Scored\":...} or \"Unscored\" for WireScoreOutcome",
      )
  }
}

///|
/// Wire DTO for a single scored finding.
#derive(Eq, Debug)
pub(all) struct WireScoreFinding {
  rule : String
  severity : WireFindingSeverity
  points : @numerics.Decimal
  line : Int32?
  message : String
  document_path : String?
}

///|
pub impl ToJson for WireScoreFinding with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("rule", Json::string(self.rule)),
    ("severity", self.severity.to_json()),
    ("points", self.points.to_json()),
    ("message", Json::string(self.message)),
  ])
  if self.line is Some(l) {
    obj["line"] = @json.to_json(l)
  }
  if self.document_path is Some(p) {
    obj["document_path"] = Json::string(p)
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireScoreFinding with fn from_json(json, path) {
  {
    rule: required_field(json, path, "rule"),
    severity: required_field(json, path, "severity"),
    points: required_score_decimal(json, path, "points"),
    line: optional_field(json, path, "line"),
    message: required_field(json, path, "message"),
    document_path: optional_field(json, path, "document_path"),
  }
}

///|
/// Wire DTO for the scorecard summary of one document in a reading packet.
#derive(Eq, Debug)
pub(all) struct WireDocumentScorecard {
  document_path : String
  outcome : WireScoreOutcome
  findings : ReadOnlyArray[WireScoreFinding]
}

///|
pub impl ToJson for WireDocumentScorecard with fn to_json(self) {
  Json::object({
    "document_path": Json::string(self.document_path),
    "outcome": self.outcome.to_json(),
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
    outcome: required_field(json, path, "outcome"),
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
/// Wire DTO for the exact structured Rego gate input facts evaluated by
/// `mc.gates` inside `AnalysisExecutor` for one live intent item (DEC-2).
#derive(Eq, Debug)
pub(all) struct WireRegoGateFacts {
  scored : Bool
  score : @numerics.Decimal?
  lowest_member_score : @numerics.Decimal?
  member_count : Int32
  error_findings : Int32
  rule_problems : Int32
  min_scorecard : Int32
  stage : String
  artifact_count : Int32
  tasks_completed : Int32
  tasks_total : Int32
  audit_findings : Int32
  require_security_gate : Bool
}

///|
pub impl ToJson for WireRegoGateFacts with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("scored", Json::boolean(self.scored)),
    ("member_count", @json.to_json(self.member_count)),
    ("error_findings", @json.to_json(self.error_findings)),
    ("rule_problems", @json.to_json(self.rule_problems)),
    ("min_scorecard", @json.to_json(self.min_scorecard)),
    ("stage", Json::string(self.stage)),
    ("artifact_count", @json.to_json(self.artifact_count)),
    ("tasks_completed", @json.to_json(self.tasks_completed)),
    ("tasks_total", @json.to_json(self.tasks_total)),
    ("audit_findings", @json.to_json(self.audit_findings)),
    ("require_security_gate", Json::boolean(self.require_security_gate)),
  ])
  if self.score is Some(sc) {
    obj["score"] = sc.to_json()
  }
  if self.lowest_member_score is Some(low) {
    obj["lowest_member_score"] = low.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireRegoGateFacts with fn from_json(json, path) {
  {
    scored: required_field(json, path, "scored"),
    score: optional_score_decimal(json, path, "score"),
    lowest_member_score: optional_score_decimal(
      json, path, "lowest_member_score",
    ),
    member_count: required_field(json, path, "member_count"),
    error_findings: required_field(json, path, "error_findings"),
    rule_problems: required_field(json, path, "rule_problems"),
    min_scorecard: required_field(json, path, "min_scorecard"),
    stage: required_field(json, path, "stage"),
    artifact_count: required_field(json, path, "artifact_count"),
    tasks_completed: required_field(json, path, "tasks_completed"),
    tasks_total: required_field(json, path, "tasks_total"),
    audit_findings: required_field(json, path, "audit_findings"),
    require_security_gate: required_field(json, path, "require_security_gate"),
  }
}

///|
/// Wire DTO for the full scorecard summary and Rego gate evaluation of one
/// intent item.
#derive(Eq, Debug)
pub(all) struct WireItemEvaluation {
  item_id : String
  slug : String
  stage : String
  outcome : WireScoreOutcome
  lowest_member_score : @numerics.Decimal?
  member_count : Int32
  error_findings : Int32
  rule_problems : Int32
  rubric_digest : String
  next_stage : String?
  gates_passed : Bool
  gates : ReadOnlyArray[WireGateCheck]
  documents : ReadOnlyArray[WireDocumentScorecard]
  /// The contract of the stage of the item in the effective workflow.
  contract : WireItemContract
  /// Exact structured `mc.gates` Rego input facts emitted by `AnalysisExecutor`.
  gate_facts : WireRegoGateFacts?
}

///|
pub impl ToJson for WireItemEvaluation with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("item_id", Json::string(self.item_id)),
    ("slug", Json::string(self.slug)),
    ("stage", Json::string(self.stage)),
    ("outcome", self.outcome.to_json()),
    ("member_count", @json.to_json(self.member_count)),
    ("error_findings", @json.to_json(self.error_findings)),
    ("rule_problems", @json.to_json(self.rule_problems)),
    ("rubric_digest", Json::string(self.rubric_digest)),
    ("gates_passed", Json::boolean(self.gates_passed)),
    ("gates", Json::array(self.gates.iter().map(g => g.to_json()).collect())),
    (
      "documents",
      Json::array(self.documents.iter().map(d => d.to_json()).collect()),
    ),
    ("contract", self.contract.to_json()),
  ])
  if self.lowest_member_score is Some(low) {
    obj["lowest_member_score"] = low.to_json()
  }
  if self.next_stage is Some(ns) {
    obj["next_stage"] = Json::string(ns)
  }
  if self.gate_facts is Some(gf) {
    obj["gate_facts"] = gf.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireItemEvaluation with fn from_json(json, path) {
  let gates : Array[WireGateCheck] = required_field(json, path, "gates")
  let documents : Array[WireDocumentScorecard] = required_field(
    json, path, "documents",
  )
  let gate_facts : WireRegoGateFacts? = optional_field(json, path, "gate_facts")
  {
    item_id: required_field(json, path, "item_id"),
    slug: required_field(json, path, "slug"),
    stage: required_field(json, path, "stage"),
    outcome: required_field(json, path, "outcome"),
    lowest_member_score: optional_score_decimal(
      json, path, "lowest_member_score",
    ),
    member_count: required_field(json, path, "member_count"),
    error_findings: required_field(json, path, "error_findings"),
    rule_problems: required_field(json, path, "rule_problems"),
    rubric_digest: required_field(json, path, "rubric_digest"),
    next_stage: optional_field(json, path, "next_stage"),
    gates_passed: required_field(json, path, "gates_passed"),
    gates: ReadOnlyArray::from_array(gates),
    documents: ReadOnlyArray::from_array(documents),
    contract: required_field(json, path, "contract"),
    gate_facts,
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
  rollup_outcome : WireScoreOutcome
  /// The settings that the workflow file of the workspace has.
  workflow : WireWorkflowConfig
  /// The workflow that the server uses, after the merge of the layers.
  effective_workflow : WireEffectiveWorkflow
  evaluations : ReadOnlyArray[WireItemEvaluation]
  policy_notes : ReadOnlyArray[String]
}

///|
pub impl ToJson for WorkspaceSdlc with fn to_json(self) {
  Json::object({
    "workspace": self.workspace.to_json(),
    "rollup_outcome": self.rollup_outcome.to_json(),
    "workflow": self.workflow.to_json(),
    "effective_workflow": self.effective_workflow.to_json(),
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
    rollup_outcome: required_field(json, path, "rollup_outcome"),
    workflow: required_field(json, path, "workflow"),
    effective_workflow: required_field(json, path, "effective_workflow"),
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
/// Target of `read_scorecard`: a workspace document, a live intent item, or
/// the workspace container.
#derive(Eq, Debug)
pub(all) enum ScorecardTarget {
  Document(path~ : String)
  Item(item_id~ : String)
  Workspace
}

///|
pub impl ToJson for ScorecardTarget with fn to_json(self) {
  match self {
    Document(path~) =>
      Json::object({ "Document": Json::object({ "path": Json::string(path) }) })
    Item(item_id~) =>
      Json::object({
        "Item": Json::object({ "item_id": Json::string(item_id) }),
      })
    Workspace => Json::string("Workspace")
  }
}

///|
pub impl @json.FromJson for ScorecardTarget with fn from_json(json, path) {
  match json {
    String("Workspace") => Workspace
    Object(cases) => {
      guard cases.length() == 1 && cases.iter().head() is Some((name, payload)) else {
        raise path.error(
          "expected an object with one key or \"Workspace\" for ScorecardTarget",
        )
      }
      let at = path.add_key(name)
      match name {
        "Document" => Document(path=required_field(payload, at, "path"))
        "Item" => Item(item_id=required_field(payload, at, "item_id"))
        _ => raise at.error("unknown ScorecardTarget variant \"\{name}\"")
      }
    }
    _ =>
      raise path.error(
        "expected {\"Document\":...}, {\"Item\":...}, or \"Workspace\" for ScorecardTarget",
      )
  }
}

///|
/// Wire request to `read_scorecard`.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct ReadScorecardRequest {
  workspace : WorkspaceRef
  target : ScorecardTarget
}

///|
/// Wire DTO for the lowest scored entry of a scorecard.
#derive(Eq, Debug)
pub(all) struct WireLowestEntry {
  label : String
  score : @numerics.Decimal
}

///|
pub impl ToJson for WireLowestEntry with fn to_json(self) {
  Json::object({
    "label": Json::string(self.label),
    "score": self.score.to_json(),
  })
}

///|
pub impl @json.FromJson for WireLowestEntry with fn from_json(json, path) {
  {
    label: required_field(json, path, "label"),
    score: required_score_decimal(json, path, "score"),
  }
}

///|
/// Wire DTO for one part or member entry inside a `ScorecardReply`.
#derive(Eq, Debug)
pub(all) struct WireScorecardEntry {
  label : String
  line : Int32?
  outcome : WireScoreOutcome
  findings : ReadOnlyArray[WireScoreFinding]
}

///|
pub impl ToJson for WireScorecardEntry with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("label", Json::string(self.label)),
    ("outcome", self.outcome.to_json()),
    (
      "findings",
      Json::array(self.findings.iter().map(f => f.to_json()).collect()),
    ),
  ])
  if self.line is Some(l) {
    obj["line"] = @json.to_json(l)
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireScorecardEntry with fn from_json(json, path) {
  let findings : Array[WireScoreFinding] = required_field(
    json, path, "findings",
  )
  {
    label: required_field(json, path, "label"),
    line: optional_field(json, path, "line"),
    outcome: required_field(json, path, "outcome"),
    findings: ReadOnlyArray::from_array(findings),
  }
}

///|
/// Wire DTO for the enclosing container summary line of a document scorecard.
#derive(Eq, Debug)
pub(all) struct WireContainerSummary {
  item_id : String
  label : String
  outcome : WireScoreOutcome
  member_count : Int32
  lowest_member_score : @numerics.Decimal?
}

///|
pub impl ToJson for WireContainerSummary with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("item_id", Json::string(self.item_id)),
    ("label", Json::string(self.label)),
    ("outcome", self.outcome.to_json()),
    ("member_count", @json.to_json(self.member_count)),
  ])
  if self.lowest_member_score is Some(low) {
    obj["lowest_member_score"] = low.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireContainerSummary with fn from_json(json, path) {
  {
    item_id: required_field(json, path, "item_id"),
    label: required_field(json, path, "label"),
    outcome: required_field(json, path, "outcome"),
    member_count: required_field(json, path, "member_count"),
    lowest_member_score: optional_score_decimal(
      json, path, "lowest_member_score",
    ),
  }
}

///|
/// Wire DTO for one rule problem (a scoring rule failure on a non-document
/// subject, or a failed policy-root source / configuration file without a rule
/// name).
#derive(Eq, Debug)
pub(all) struct WireRuleProblem {
  rule : String?
  subject : String
  message : String
  count : Int32
}

///|
pub impl ToJson for WireRuleProblem with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("subject", Json::string(self.subject)),
    ("message", Json::string(self.message)),
    ("count", @json.to_json(self.count)),
  ])
  if self.rule is Some(r) {
    obj["rule"] = Json::string(r)
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireRuleProblem with fn from_json(json, path) {
  {
    rule: optional_field(json, path, "rule"),
    subject: required_field(json, path, "subject"),
    message: required_field(json, path, "message"),
    count: required_field(json, path, "count"),
  }
}

///|
/// Wire DTO for one grade band of a rubric.
#derive(Eq, Debug)
pub(all) struct WireGradeBand {
  grade : WireGrade
  min_score : @numerics.Decimal
}

///|
pub impl ToJson for WireGradeBand with fn to_json(self) {
  Json::object({
    "grade": self.grade.to_json(),
    "min_score": self.min_score.to_json(),
  })
}

///|
pub impl @json.FromJson for WireGradeBand with fn from_json(json, path) {
  {
    grade: required_field(json, path, "grade"),
    min_score: required_score_decimal(json, path, "min_score"),
  }
}

///|
/// Wire DTO for one formula line of a rubric.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct WireFormulaLine {
  level : String
  text : String
}

///|
/// Wire DTO for one weighted scoring rule of a rubric.
#derive(Eq, Debug)
pub(all) struct WireWeightedRule {
  rule : String
  weight : @numerics.Decimal
  default_weight : @numerics.Decimal
  source : String
  defined_in : String
  weight_layer : String?
}

///|
pub impl ToJson for WireWeightedRule with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("rule", Json::string(self.rule)),
    ("weight", self.weight.to_json()),
    ("default_weight", self.default_weight.to_json()),
    ("source", Json::string(self.source)),
    ("defined_in", Json::string(self.defined_in)),
  ])
  if self.weight_layer is Some(layer) {
    obj["weight_layer"] = Json::string(layer)
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireWeightedRule with fn from_json(json, path) {
  {
    rule: required_field(json, path, "rule"),
    weight: required_score_decimal(json, path, "weight"),
    default_weight: required_score_decimal(json, path, "default_weight"),
    source: required_field(json, path, "source"),
    defined_in: required_field(json, path, "defined_in"),
    weight_layer: optional_field(json, path, "weight_layer"),
  }
}

///|
/// Wire DTO for the full scoring rubric returned by `read_scorecard`.
#derive(Eq, Debug)
pub(all) struct WireRubric {
  digest : String
  base : @numerics.Decimal
  bands : ReadOnlyArray[WireGradeBand]
  formula : ReadOnlyArray[WireFormulaLine]
  rules : ReadOnlyArray[WireWeightedRule]
}

///|
pub impl ToJson for WireRubric with fn to_json(self) {
  Json::object({
    "digest": Json::string(self.digest),
    "base": self.base.to_json(),
    "bands": Json::array(self.bands.iter().map(b => b.to_json()).collect()),
    "formula": Json::array(self.formula.iter().map(f => f.to_json()).collect()),
    "rules": Json::array(self.rules.iter().map(r => r.to_json()).collect()),
  })
}

///|
pub impl @json.FromJson for WireRubric with fn from_json(json, path) {
  let bands : Array[WireGradeBand] = required_field(json, path, "bands")
  let formula : Array[WireFormulaLine] = required_field(json, path, "formula")
  let rules : Array[WireWeightedRule] = required_field(json, path, "rules")
  {
    digest: required_field(json, path, "digest"),
    base: required_score_decimal(json, path, "base"),
    bands: ReadOnlyArray::from_array(bands),
    formula: ReadOnlyArray::from_array(formula),
    rules: ReadOnlyArray::from_array(rules),
  }
}

///|
/// Wire reply to `read_scorecard`.
#derive(Eq, Debug)
pub(all) struct ScorecardReply {
  target : ScorecardTarget
  fingerprint : String?
  outcome : WireScoreOutcome
  lowest : WireLowestEntry?
  scored_count : Int32
  error_findings : Int32
  entries : ReadOnlyArray[WireScorecardEntry]
  findings : ReadOnlyArray[WireScoreFinding]
  container : WireContainerSummary?
  rule_problems : ReadOnlyArray[WireRuleProblem]
  problems : ReadOnlyArray[String]
  rubric : WireRubric
}

///|
pub impl ToJson for ScorecardReply with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("target", self.target.to_json()),
    ("outcome", self.outcome.to_json()),
    ("scored_count", @json.to_json(self.scored_count)),
    ("error_findings", @json.to_json(self.error_findings)),
    (
      "entries",
      Json::array(self.entries.iter().map(e => e.to_json()).collect()),
    ),
    (
      "findings",
      Json::array(self.findings.iter().map(f => f.to_json()).collect()),
    ),
    (
      "rule_problems",
      Json::array(self.rule_problems.iter().map(p => p.to_json()).collect()),
    ),
    ("problems", Json::array(self.problems.iter().map(Json::string).collect())),
    ("rubric", self.rubric.to_json()),
  ])
  if self.fingerprint is Some(fp) {
    obj["fingerprint"] = Json::string(fp)
  }
  if self.lowest is Some(low) {
    obj["lowest"] = low.to_json()
  }
  if self.container is Some(c) {
    obj["container"] = c.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for ScorecardReply with fn from_json(json, path) {
  let entries : Array[WireScorecardEntry] = required_field(
    json, path, "entries",
  )
  let findings : Array[WireScoreFinding] = required_field(
    json, path, "findings",
  )
  let rule_problems : Array[WireRuleProblem] = required_field(
    json, path, "rule_problems",
  )
  let problems : Array[String] = required_field(json, path, "problems")
  {
    target: required_field(json, path, "target"),
    fingerprint: optional_field(json, path, "fingerprint"),
    outcome: required_field(json, path, "outcome"),
    lowest: optional_field(json, path, "lowest"),
    scored_count: required_field(json, path, "scored_count"),
    error_findings: required_field(json, path, "error_findings"),
    entries: ReadOnlyArray::from_array(entries),
    findings: ReadOnlyArray::from_array(findings),
    container: optional_field(json, path, "container"),
    rule_problems: ReadOnlyArray::from_array(rule_problems),
    problems: ReadOnlyArray::from_array(problems),
    rubric: required_field(json, path, "rubric"),
  }
}

///|
pub extend WireFindingSeverity with Eq::{not_equal, equal}

///|
pub extend WireFindingSeverity with @debug.Debug::{to_repr}

///|
pub extend WireFindingSeverity with ToJson::{to_json}

///|
pub extend WireFindingSeverity with @json.FromJson::{from_json}

///|
pub extend WireScoreOutcome with Eq::{not_equal, equal}

///|
pub extend WireScoreOutcome with @debug.Debug::{to_repr}

///|
pub extend WireScoreOutcome with ToJson::{to_json}

///|
pub extend WireScoreOutcome with @json.FromJson::{from_json}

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
pub extend WireRegoGateFacts with Eq::{not_equal, equal}

///|
pub extend WireRegoGateFacts with @debug.Debug::{to_repr}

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

///|
pub extend ScorecardTarget with Eq::{not_equal, equal}

///|
pub extend ScorecardTarget with @debug.Debug::{to_repr}

///|
pub extend ScorecardTarget with ToJson::{to_json}

///|
pub extend ScorecardTarget with @json.FromJson::{from_json}

///|
pub extend ReadScorecardRequest with Eq::{not_equal, equal}

///|
pub extend ReadScorecardRequest with @debug.Debug::{to_repr}

///|
pub extend ReadScorecardRequest with ToJson::{to_json}

///|
pub extend ReadScorecardRequest with @json.FromJson::{from_json}

///|
pub extend WireLowestEntry with Eq::{not_equal, equal}

///|
pub extend WireLowestEntry with @debug.Debug::{to_repr}

///|
pub extend WireLowestEntry with ToJson::{to_json}

///|
pub extend WireLowestEntry with @json.FromJson::{from_json}

///|
pub extend WireScorecardEntry with Eq::{not_equal, equal}

///|
pub extend WireScorecardEntry with @debug.Debug::{to_repr}

///|
pub extend WireScorecardEntry with ToJson::{to_json}

///|
pub extend WireScorecardEntry with @json.FromJson::{from_json}

///|
pub extend WireContainerSummary with Eq::{not_equal, equal}

///|
pub extend WireContainerSummary with @debug.Debug::{to_repr}

///|
pub extend WireContainerSummary with ToJson::{to_json}

///|
pub extend WireContainerSummary with @json.FromJson::{from_json}

///|
pub extend WireRuleProblem with Eq::{not_equal, equal}

///|
pub extend WireRuleProblem with @debug.Debug::{to_repr}

///|
pub extend WireRuleProblem with ToJson::{to_json}

///|
pub extend WireRuleProblem with @json.FromJson::{from_json}

///|
pub extend WireGradeBand with Eq::{not_equal, equal}

///|
pub extend WireGradeBand with @debug.Debug::{to_repr}

///|
pub extend WireGradeBand with ToJson::{to_json}

///|
pub extend WireGradeBand with @json.FromJson::{from_json}

///|
pub extend WireFormulaLine with Eq::{not_equal, equal}

///|
pub extend WireFormulaLine with @debug.Debug::{to_repr}

///|
pub extend WireFormulaLine with ToJson::{to_json}

///|
pub extend WireFormulaLine with @json.FromJson::{from_json}

///|
pub extend WireWeightedRule with Eq::{not_equal, equal}

///|
pub extend WireWeightedRule with @debug.Debug::{to_repr}

///|
pub extend WireWeightedRule with ToJson::{to_json}

///|
pub extend WireWeightedRule with @json.FromJson::{from_json}

///|
pub extend WireRubric with Eq::{not_equal, equal}

///|
pub extend WireRubric with @debug.Debug::{to_repr}

///|
pub extend WireRubric with ToJson::{to_json}

///|
pub extend WireRubric with @json.FromJson::{from_json}

///|
pub extend ScorecardReply with Eq::{not_equal, equal}

///|
pub extend ScorecardReply with @debug.Debug::{to_repr}

///|
pub extend ScorecardReply with ToJson::{to_json}

///|
pub extend WireRegoGateFacts with ToJson::{to_json}

///|
pub extend WireRegoGateFacts with @json.FromJson::{from_json}

///|
pub extend ScorecardReply with @json.FromJson::{from_json}
