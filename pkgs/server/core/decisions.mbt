// Pure four-target extended Rego decision engine (`package mc.decisions`),
// canonical drift-detection digests, snapshot-derived DRY source comparison
// excerpts, honest analyzer rubric breakdown, and per-item workspace decision
// projection (Wave 7 DEC-1..DEC-3).
// Reads no files directly and imports no I/O packages.

///|
/// Stable identifier of the built-in Wave 7 Rego decision policy.
pub let default_decision_policy_id : String = "mc.decisions/1"

///|
let default_rego_decision_policy : String =
  #|package mc.decisions
  #|
  #|default score_floor_ok := false
  #|score_floor_ok if {
  #|  not input.scored
  #|}
  #|score_floor_ok if {
  #|  input.scored
  #|  input.score >= input.min_scorecard
  #|}
  #|
  #|default error_findings_ok := false
  #|error_findings_ok if {
  #|  input.error_findings == 0
  #|}
  #|
  #|default artifacts_ok := false
  #|artifacts_ok if {
  #|  input.stage == "workspace"
  #|}
  #|artifacts_ok if {
  #|  input.artifact_count >= 2
  #|}
  #|
  #|default dictionary_clean := false
  #|dictionary_clean if {
  #|  input.audit_findings == 0
  #|}
  #|
  #|default tasks_ok := false
  #|tasks_ok if {
  #|  input.stage != "verify"
  #|}
  #|tasks_ok if {
  #|  input.tasks_total == 0
  #|}
  #|tasks_ok if {
  #|  input.tasks_completed == input.tasks_total
  #|}
  #|
  #|default approvals_ok := false
  #|approvals_ok if {
  #|  input.reviews.problem_count == 0
  #|  input.reviews.required_count == 0
  #|}
  #|approvals_ok if {
  #|  input.reviews.problem_count == 0
  #|  input.reviews.required_count > 0
  #|  input.reviews.pending_count == 0
  #|  input.reviews.blocked_count == 0
  #|  input.reviews.approvals_complete
  #|}
  #|
  #|default allow := false
  #|allow if {
  #|  score_floor_ok
  #|  error_findings_ok
  #|  artifacts_ok
  #|  dictionary_clean
  #|  tasks_ok
  #|  approvals_ok
  #|}
  #|
  #|default dry_decision_requested := false
  #|dry_decision_requested if {
  #|  input.dry.present
  #|  input.dry.actionable_finding_count > 0
  #|}
  #|
  #|default dry_score_incomplete := false
  #|dry_score_incomplete if {
  #|  input.dry.present
  #|  not input.dry.score_complete
  #|}
  #|
  #|default dry_partial_references := false
  #|dry_partial_references if {
  #|  input.dry.present
  #|  input.dry.coverage == "partial"
  #|}

///|
/// Returns the Rego v1 source text of the built-in `mc.decisions` policy.
pub fn default_decision_policy_text() -> String {
  default_rego_decision_policy
}

///|
/// Computes a deterministic FNV-1a 64-bit drift-detection digest (`fnv1a64:...`)
/// for normalized text. Used for deterministic replay drift detection (not
/// cryptographic tamper proofing).
pub fn decision_digest(text : String) -> String {
  @text.fingerprint(@text.document_text(text)).as_str()
}

///|
/// Returns the FNV-1a 64-bit drift-detection digest of the built-in
/// `mc.decisions` Rego policy text.
pub fn default_decision_policy_digest() -> String {
  decision_digest(default_rego_decision_policy)
}

///|
/// DRY facts projected into Rego `input.dry` (DEC-2 / F4 / F12).
#derive(Eq, Debug)
pub(all) struct DryDecisionFacts {
  present : Bool
  change_score : Int32?
  score_complete : Bool
  coverage : String
  finding_count : Int32
  actionable_finding_count : Int32
  max_match_confidence : Int32
  max_reuse_confidence : Int32
  missing_count : Int32
  advisory_only : Bool
}

///|
/// Default DRY facts when no DRY snapshot is configured or assessed.
pub fn DryDecisionFacts::absent() -> DryDecisionFacts {
  {
    present: false,
    change_score: None,
    score_complete: true,
    coverage: "none",
    finding_count: 0,
    actionable_finding_count: 0,
    max_match_confidence: 0,
    max_reuse_confidence: 0,
    missing_count: 0,
    advisory_only: true,
  }
}

///|
/// True when one DRY finding requests a review decision (`debit > 0` OR
/// `action == "consider reuse"`), explicitly excluding intentional parity and
/// no-action historical findings (DEC-2 / F4).
pub fn is_actionable_dry_finding(finding : @app.DryFindingDetail) -> Bool {
  if finding.action == "preserve intentional parity" ||
    finding.action == "no action" {
    return false
  }
  finding.debit > 0 || finding.action == "consider reuse"
}

///|
/// Projects an optional `DryDecisionSummary` into Rego `input.dry` facts.
pub fn dry_decision_facts_of(
  dry : @app.DryDecisionSummary?,
) -> DryDecisionFacts {
  guard dry is Some(summary) else { return DryDecisionFacts::absent() }
  let mut actionable = 0
  let mut max_match = 0
  let mut max_reuse = 0
  for f in summary.findings {
    if is_actionable_dry_finding(f) {
      actionable += 1
    }
    if f.match_confidence > max_match {
      max_match = f.match_confidence
    }
    if f.reuse_confidence > max_reuse {
      max_reuse = f.reuse_confidence
    }
  }
  {
    present: true,
    change_score: summary.change_score,
    score_complete: summary.score_complete,
    coverage: summary.coverage,
    finding_count: summary.findings.length(),
    actionable_finding_count: actionable,
    max_match_confidence: max_match,
    max_reuse_confidence: max_reuse,
    missing_count: summary.missing.length(),
    advisory_only: summary.advisory_only,
  }
}

///|
/// Builds the canonical Rego input value for `package mc.decisions` from
/// per-item `WireRegoGateFacts`, actor-independent review gate facts, and
/// advisory DRY facts.
pub fn rego_decision_input_of(
  gate_facts : @app.WireRegoGateFacts,
  reviews : @app.DecisionReviewsSummaryDto,
  dry : DryDecisionFacts,
) -> @rego_value.Value {
  let reviews_obj = @rego_value.Value::string_object([
    ("configured", Bool(reviews.configured)),
    ("problem_count", @rego_value.Value::int(reviews.problem_count)),
    ("required_count", @rego_value.Value::int(reviews.required_count)),
    ("satisfied_count", @rego_value.Value::int(reviews.satisfied_count)),
    ("pending_count", @rego_value.Value::int(reviews.pending_count)),
    ("blocked_count", @rego_value.Value::int(reviews.blocked_count)),
    ("approvals_complete", Bool(reviews.approvals_complete)),
    ("effective_tier", @rego_value.Value::int(reviews.effective_tier)),
    (
      "missing_approvals",
      @rego_value.Value::array(
        reviews.missing_approvals
        .iter()
        .map(s => @rego_value.Value::String(s))
        .collect(),
      ),
    ),
  ])
  let dry_score_val : @rego_value.Value = match dry.change_score {
    Some(sc) => @rego_value.Value::int(sc)
    None => Null
  }
  let dry_obj = @rego_value.Value::string_object([
    ("present", Bool(dry.present)),
    ("change_score", dry_score_val),
    ("score_complete", Bool(dry.score_complete)),
    ("coverage", String(dry.coverage)),
    ("finding_count", @rego_value.Value::int(dry.finding_count)),
    (
      "actionable_finding_count",
      @rego_value.Value::int(dry.actionable_finding_count),
    ),
    ("max_match_confidence", @rego_value.Value::int(dry.max_match_confidence)),
    ("max_reuse_confidence", @rego_value.Value::int(dry.max_reuse_confidence)),
    ("missing_count", @rego_value.Value::int(dry.missing_count)),
    ("advisory_only", Bool(dry.advisory_only)),
  ])
  let fields : Array[(String, @rego_value.Value)] = []
  fields.push(("scored", Bool(gate_facts.scored)))
  if gate_facts.score is Some(sc) {
    fields.push(("score", Number(sc)))
  }
  if gate_facts.lowest_member_score is Some(low) {
    fields.push(("lowest_member_score", Number(low)))
  }
  fields.push(("member_count", @rego_value.Value::int(gate_facts.member_count)))
  fields.push(
    ("error_findings", @rego_value.Value::int(gate_facts.error_findings)),
  )
  fields.push(
    ("rule_problems", @rego_value.Value::int(gate_facts.rule_problems)),
  )
  fields.push(
    ("min_scorecard", @rego_value.Value::int(gate_facts.min_scorecard)),
  )
  fields.push(("stage", String(gate_facts.stage)))
  fields.push(
    ("artifact_count", @rego_value.Value::int(gate_facts.artifact_count)),
  )
  fields.push(
    ("tasks_completed", @rego_value.Value::int(gate_facts.tasks_completed)),
  )
  fields.push(("tasks_total", @rego_value.Value::int(gate_facts.tasks_total)))
  fields.push(
    ("audit_findings", @rego_value.Value::int(gate_facts.audit_findings)),
  )
  fields.push(("require_security_gate", Bool(gate_facts.require_security_gate)))
  fields.push(("reviews", reviews_obj))
  fields.push(("dry", dry_obj))
  @rego_value.Value::string_object(fields)
}

///|
fn rego_get_field(val : @rego_value.Value, key : String) -> @rego_value.Value? {
  match val {
    Object(obj) => obj.get_string(key)
    _ => None
  }
}

///|
fn rego_bool_field(
  val : @rego_value.Value,
  key : String,
  default : Bool,
) -> Bool {
  match rego_get_field(val, key) {
    Some(Bool(b)) => b
    _ => default
  }
}

///|
fn rego_int_field(
  val : @rego_value.Value,
  key : String,
  default : Int32,
) -> Int32 {
  match rego_get_field(val, key) {
    Some(Number(d)) =>
      d
      .to_string()
      .split(".")
      .head()
      .bind(s => {
        let mut neg = false
        let mut acc = 0
        let raw = s.to_owned()
        let mut idx = 0
        if raw.has_prefix("-") {
          neg = true
          idx = 1
        }
        if idx >= raw.length() {
          return None
        }
        for i in idx..<raw.length() {
          let code = raw.code_unit_at(i).to_int()
          if code < '0'.to_int() || code > '9'.to_int() {
            return None
          }
          acc = acc * 10 + (code - '0'.to_int())
        }
        Some(if neg { -acc } else { acc })
      })
      .unwrap_or(default)
    _ => default
  }
}

///|
fn rego_string_field(
  val : @rego_value.Value,
  key : String,
  default : String,
) -> String {
  match rego_get_field(val, key) {
    Some(String(s)) => s
    _ => default
  }
}

///|
fn rego_string_array_field(
  val : @rego_value.Value,
  key : String,
) -> ReadOnlyArray[String] {
  match rego_get_field(val, key) {
    Some(Array(items)) => {
      let out : Array[String] = []
      for item in items {
        if item is String(s) {
          out.push(s)
        }
      }
      ReadOnlyArray::from_array(out)
    }
    _ => []
  }
}

///|
fn extract_reviews_summary_from_rego(
  input_val : @rego_value.Value,
) -> @app.DecisionReviewsSummaryDto {
  match rego_get_field(input_val, "reviews") {
    Some(rev) =>
      {
        configured: rego_bool_field(rev, "configured", false),
        problem_count: rego_int_field(rev, "problem_count", 0),
        required_count: rego_int_field(rev, "required_count", 0),
        satisfied_count: rego_int_field(rev, "satisfied_count", 0),
        pending_count: rego_int_field(rev, "pending_count", 0),
        blocked_count: rego_int_field(rev, "blocked_count", 0),
        approvals_complete: rego_bool_field(rev, "approvals_complete", true),
        effective_tier: rego_int_field(rev, "effective_tier", 0),
        missing_approvals: rego_string_array_field(rev, "missing_approvals"),
      }
    None =>
      {
        configured: false,
        problem_count: 0,
        required_count: 0,
        satisfied_count: 0,
        pending_count: 0,
        blocked_count: 0,
        approvals_complete: true,
        effective_tier: 0,
        missing_approvals: [],
      }
  }
}

///|
/// Pure four-target Rego evaluator producing self-contained
/// `DecisionReplayEvidence`. Reuses `@rego_value.Value::to_json_string` for
/// canonical input serialization and FNV-1a 64-bit digests for drift detection.
pub fn evaluate_decision_replay(
  input_val : @rego_value.Value,
  policy_source~ : String = default_rego_decision_policy,
  policy_id~ : String = default_decision_policy_id,
) -> Result[@app.DecisionReplayEvidence, String] {
  let compiled = @rego.compile_sources([policy_source]) catch {
    err => return Err("Failed to compile Rego decision policy: \{err}")
  }
  let canonical_input_json = input_val.to_json_string()
  let policy_digest = decision_digest(policy_source)
  let input_digest = decision_digest(canonical_input_json)

  let score_floor_ok = eval_rego_bool(
    compiled,
    ["mc", "decisions", "score_floor_ok"],
    input_val,
  )
  let error_findings_ok = eval_rego_bool(
    compiled,
    ["mc", "decisions", "error_findings_ok"],
    input_val,
  )
  let artifacts_ok = eval_rego_bool(
    compiled,
    ["mc", "decisions", "artifacts_ok"],
    input_val,
  )
  let dictionary_clean = eval_rego_bool(
    compiled,
    ["mc", "decisions", "dictionary_clean"],
    input_val,
  )
  let tasks_ok = eval_rego_bool(
    compiled,
    ["mc", "decisions", "tasks_ok"],
    input_val,
  )
  let approvals_ok = eval_rego_bool(
    compiled,
    ["mc", "decisions", "approvals_ok"],
    input_val,
  )
  let allow = eval_rego_bool(compiled, ["mc", "decisions", "allow"], input_val)

  let dry_decision_requested = eval_rego_bool(
    compiled,
    ["mc", "decisions", "dry_decision_requested"],
    input_val,
  )
  let dry_score_incomplete = eval_rego_bool(
    compiled,
    ["mc", "decisions", "dry_score_incomplete"],
    input_val,
  )
  let dry_partial_references = eval_rego_bool(
    compiled,
    ["mc", "decisions", "dry_partial_references"],
    input_val,
  )

  let scored = rego_bool_field(input_val, "scored", false)
  let score_text = match rego_get_field(input_val, "score") {
    Some(Number(d)) => d.to_string()
    _ => "0"
  }
  let min_scorecard = rego_int_field(input_val, "min_scorecard", 85)
  let error_findings = rego_int_field(input_val, "error_findings", 0)
  let artifact_count = rego_int_field(input_val, "artifact_count", 0)
  let stage = rego_string_field(input_val, "stage", "")
  let audit_findings = rego_int_field(input_val, "audit_findings", 0)
  let tasks_completed = rego_int_field(input_val, "tasks_completed", 0)
  let tasks_total = rego_int_field(input_val, "tasks_total", 0)
  let reviews_summary = extract_reviews_summary_from_rego(input_val)

  let dry_node = rego_get_field(input_val, "dry")
  let advisory_only_dry = match dry_node {
    Some(d) => rego_bool_field(d, "advisory_only", true)
    None => true
  }
  let actionable_dry = match dry_node {
    Some(d) => rego_int_field(d, "actionable_finding_count", 0)
    None => 0
  }
  let dry_missing = match dry_node {
    Some(d) => rego_int_field(d, "missing_count", 0)
    None => 0
  }

  let score_detail = if !scored {
    "Unscored item passes scorecard floor."
  } else if score_floor_ok {
    "Score \{score_text} meets minimum floor \{min_scorecard}."
  } else {
    "Score \{score_text} is below minimum floor \{min_scorecard}."
  }
  let error_detail = if error_findings_ok {
    "Zero error findings."
  } else {
    "\{error_findings} error finding(s) must be resolved."
  }
  let artifacts_detail = if stage == "workspace" {
    "Workspace-level fallback evaluation (no intent packet required)."
  } else if artifacts_ok {
    "\{artifact_count} reading packet artifact(s) present (minimum 2)."
  } else {
    "Only \{artifact_count} reading packet artifact(s) present (minimum 2 required)."
  }
  let dict_detail = if dictionary_clean {
    "Zero prose term audit findings."
  } else {
    "\{audit_findings} prose term audit finding(s) open."
  }
  let tasks_detail = if tasks_ok {
    if stage == "verify" && tasks_total > 0 {
      "All \{tasks_completed}/\{tasks_total} tasks completed."
    } else {
      "Task completion gate satisfied for stage \{stage}."
    }
  } else {
    "\{tasks_completed}/\{tasks_total} tasks completed in verify stage."
  }
  let approvals_detail = if reviews_summary.problem_count > 0 {
    "\{reviews_summary.problem_count} review configuration or history problem(s) fail closed."
  } else if reviews_summary.required_count == 0 {
    if reviews_summary.configured {
      "No required review obligations match this subject."
    } else {
      "Reviews are not configured for this workspace."
    }
  } else if approvals_ok {
    "All \{reviews_summary.satisfied_count}/\{reviews_summary.required_count} required review obligation(s) satisfied."
  } else if !reviews_summary.missing_approvals.is_empty() {
    let joined = reviews_summary.missing_approvals.iter().collect().join("; ")
    if reviews_summary.blocked_count > 0 {
      "\{reviews_summary.blocked_count} review obligation(s) blocked — \{joined}"
    } else {
      "\{reviews_summary.pending_count} of \{reviews_summary.required_count} required review obligation(s) pending — \{joined}"
    }
  } else if reviews_summary.blocked_count > 0 {
    "\{reviews_summary.blocked_count} review obligation(s) blocked by review response."
  } else {
    "\{reviews_summary.pending_count} of \{reviews_summary.required_count} required review obligation(s) still pending."
  }

  let mandatory_checks : ReadOnlyArray[@app.DecisionCheckDto] = [
    {
      name: "Scorecard Floor",
      rego_rule: "data.mc.decisions.score_floor_ok",
      passed: score_floor_ok,
      mandatory: true,
      detail: score_detail,
    },
    {
      name: "Error Findings",
      rego_rule: "data.mc.decisions.error_findings_ok",
      passed: error_findings_ok,
      mandatory: true,
      detail: error_detail,
    },
    {
      name: "Reading Packet Artifacts",
      rego_rule: "data.mc.decisions.artifacts_ok",
      passed: artifacts_ok,
      mandatory: true,
      detail: artifacts_detail,
    },
    {
      name: "Data Dictionary Hygiene",
      rego_rule: "data.mc.decisions.dictionary_clean",
      passed: dictionary_clean,
      mandatory: true,
      detail: dict_detail,
    },
    {
      name: "Task Completion",
      rego_rule: "data.mc.decisions.tasks_ok",
      passed: tasks_ok,
      mandatory: true,
      detail: tasks_detail,
    },
    {
      name: "Review Approvals",
      rego_rule: "data.mc.decisions.approvals_ok",
      passed: approvals_ok,
      mandatory: true,
      detail: approvals_detail,
    },
  ]

  let dry_req_detail = if dry_decision_requested {
    "\{actionable_dry} actionable DRY finding(s) request a review decision (advisory only)."
  } else {
    "No actionable DRY findings request a review decision."
  }
  let dry_incomplete_detail = if dry_score_incomplete {
    "DRY assessment is incomplete (\{dry_missing} missing required check(s)); score withheld (advisory only)."
  } else {
    "DRY assessment score is complete (or no snapshot configured)."
  }
  let dry_partial_detail = if dry_partial_references {
    "DRY reference coverage is partial; caller counts are incomplete (advisory only)."
  } else {
    "DRY reference coverage is not partial."
  }

  let advisory_checks : ReadOnlyArray[@app.DecisionCheckDto] = [
    {
      name: "DRY Review Decision Requested",
      rego_rule: "data.mc.decisions.dry_decision_requested",
      passed: dry_decision_requested,
      mandatory: false,
      detail: dry_req_detail,
    },
    {
      name: "DRY Score Incomplete",
      rego_rule: "data.mc.decisions.dry_score_incomplete",
      passed: dry_score_incomplete,
      mandatory: false,
      detail: dry_incomplete_detail,
    },
    {
      name: "DRY Partial References",
      rego_rule: "data.mc.decisions.dry_partial_references",
      passed: dry_partial_references,
      mandatory: false,
      detail: dry_partial_detail,
    },
  ]

  let blocking_reasons : Array[String] = []
  for chk in mandatory_checks {
    if !chk.passed {
      blocking_reasons.push("\{chk.name}: \{chk.detail}")
    }
  }
  if !allow && blocking_reasons.is_empty() {
    blocking_reasons.push(
      "Rego policy data.mc.decisions.allow evaluated to false.",
    )
  }

  let advisory_reasons : Array[String] = []
  if dry_decision_requested {
    advisory_reasons.push(dry_req_detail)
  }
  if dry_score_incomplete {
    advisory_reasons.push(dry_incomplete_detail)
  }
  if dry_partial_references {
    advisory_reasons.push(dry_partial_detail)
  }

  Ok({
    policy_id,
    policy_digest,
    input_digest,
    canonical_input_json,
    allow,
    advisory_only_dry,
    mandatory_checks,
    advisory_checks,
    blocking_reasons: ReadOnlyArray::from_array(blocking_reasons),
    advisory_reasons: ReadOnlyArray::from_array(advisory_reasons),
    reviews_summary,
  })
}

///|
/// Deterministically replays a recorded `DecisionReplayEvidence` against
/// `current_policy` (defaulting to the built-in `mc.decisions` policy) and
/// distinguishes `Verified`, `PolicyVersionMismatch`, `InputDigestMismatch`,
/// and `VerdictDrift` (DEC-2 / F8).
pub fn verify_decision_replay(
  recorded : @app.DecisionReplayEvidence,
  current_policy~ : String = default_rego_decision_policy,
) -> @app.DecisionReplayVerification {
  let current_digest = decision_digest(current_policy)
  if recorded.policy_digest != current_digest {
    return PolicyVersionMismatch(
      recorded=recorded.policy_digest,
      current=current_digest,
    )
  }
  let computed_input_digest = decision_digest(recorded.canonical_input_json)
  if recorded.input_digest != computed_input_digest {
    return InputDigestMismatch(
      recorded=recorded.input_digest,
      computed=computed_input_digest,
    )
  }
  let parsed_input = @rego_value.Value::from_json_string(
    recorded.canonical_input_json,
  ) catch {
    err =>
      return VerdictDrift(details=[
        "Recorded canonical_input_json failed to parse: \{err}",
      ])
  }
  let recomputed = match
    evaluate_decision_replay(
      parsed_input,
      policy_source=current_policy,
      policy_id=recorded.policy_id,
    ) {
    Ok(ev) => ev
    Err(reason) => return VerdictDrift(details=[reason])
  }
  let diffs : Array[String] = []
  if recorded.allow != recomputed.allow {
    diffs.push(
      "allow drifted: recorded `\{recorded.allow}`, recomputed `\{recomputed.allow}`",
    )
  }
  if recorded.mandatory_checks.length() != recomputed.mandatory_checks.length() {
    diffs.push(
      "mandatory_checks count drifted: recorded \{recorded.mandatory_checks.length()}, recomputed \{recomputed.mandatory_checks.length()}",
    )
  } else {
    for i in 0..<recorded.mandatory_checks.length() {
      let a = recorded.mandatory_checks[i]
      let b = recomputed.mandatory_checks[i]
      if a != b {
        diffs.push(
          "mandatory check \{b.rego_rule} drifted: recorded (name=\{a.name}, rule=\{a.rego_rule}, passed=\{a.passed}, mandatory=\{a.mandatory}, detail=\{a.detail}), recomputed (name=\{b.name}, rule=\{b.rego_rule}, passed=\{b.passed}, mandatory=\{b.mandatory}, detail=\{b.detail})",
        )
      }
    }
  }
  if recorded.advisory_checks.length() != recomputed.advisory_checks.length() {
    diffs.push(
      "advisory_checks count drifted: recorded \{recorded.advisory_checks.length()}, recomputed \{recomputed.advisory_checks.length()}",
    )
  } else {
    for i in 0..<recorded.advisory_checks.length() {
      let a = recorded.advisory_checks[i]
      let b = recomputed.advisory_checks[i]
      if a != b {
        diffs.push(
          "advisory check \{b.rego_rule} drifted: recorded (name=\{a.name}, rule=\{a.rego_rule}, passed=\{a.passed}, mandatory=\{a.mandatory}, detail=\{a.detail}), recomputed (name=\{b.name}, rule=\{b.rego_rule}, passed=\{b.passed}, mandatory=\{b.mandatory}, detail=\{b.detail})",
        )
      }
    }
  }
  if diffs.is_empty() {
    Verified
  } else {
    VerdictDrift(details=ReadOnlyArray::from_array(diffs))
  }
}

///|
/// Slices line-numbered source excerpts directly from a parsed snapshot
/// `@text.DocumentText` using Unicode code-point offsets (`start`, `end`)
/// without reading disk files (DEC-3 / F5).
pub fn extract_snapshot_snippet(
  doc : @text.DocumentText,
  start : Int32,
  end : Int32,
  max_lines~ : Int32 = 24,
) -> (Int32, Int32, ReadOnlyArray[@app.DrySnippetLine], String?) {
  let doc_len = doc.length()
  let safe_start = if start < 0 {
    0
  } else if start > doc_len {
    doc_len
  } else {
    start
  }
  let safe_end_inclusive = if end > safe_start {
    let e = end - 1
    if e >= doc_len && doc_len > 0 {
      doc_len - 1
    } else {
      e
    }
  } else if safe_start >= doc_len && doc_len > 0 {
    doc_len - 1
  } else {
    safe_start
  }
  let start_line_0 = (doc.line_column_of(safe_start) catch {
      _ => { line: 0, utf16_column: 0, }
    }).line
  let end_line_0 = (doc.line_column_of(safe_end_inclusive) catch {
      _ => { line: start_line_0, utf16_column: 0, }
    }).line
  let lines = doc.lines()
  if lines.is_empty() {
    return (1, 1, [], Some("Snapshot source text is empty."))
  }
  let clamped_start = if start_line_0 < 0 {
    0
  } else if start_line_0 >= lines.length() {
    lines.length() - 1
  } else {
    start_line_0
  }
  let clamped_end = if end_line_0 < clamped_start {
    clamped_start
  } else if end_line_0 >= lines.length() {
    lines.length() - 1
  } else {
    end_line_0
  }
  let ctx_before = if clamped_start >= 2 { clamped_start - 2 } else { 0 }
  let ctx_after = if clamped_end + 2 < lines.length() {
    clamped_end + 2
  } else {
    lines.length() - 1
  }
  let limit = if max_lines < 4 { 4 } else { max_lines }
  let total_window = ctx_after - ctx_before + 1
  let shown_end = if total_window > limit {
    ctx_before + limit - 1
  } else {
    ctx_after
  }
  let out : Array[@app.DrySnippetLine] = []
  for idx in ctx_before..<=shown_end {
    out.push({
      line_number: idx + 1,
      text: lines[idx],
      highlighted: idx >= clamped_start && idx <= clamped_end,
    })
  }
  let note : String? = if total_window > limit {
    Some("Excerpt trimmed to \{limit} of \{total_window} lines from snapshot.")
  } else {
    None
  }
  (clamped_start + 1, clamped_end + 1, ReadOnlyArray::from_array(out), note)
}

///|
fn json_int_or(obj : Map[String, Json], key : String, default : Int32) -> Int32 {
  match obj.get(key) {
    Some(Number(n, ..)) => n.to_int()
    _ => default
  }
}

///|
fn json_opt_int(obj : Map[String, Json], key : String) -> Int32? {
  match obj.get(key) {
    Some(Number(n, ..)) => Some(n.to_int())
    _ => None
  }
}

///|
fn json_bool_or(obj : Map[String, Json], key : String, default : Bool) -> Bool {
  match obj.get(key) {
    Some(True) => true
    Some(False) => false
    _ => default
  }
}

///|
fn json_str_or(
  obj : Map[String, Json],
  key : String,
  default : String,
) -> String {
  match obj.get(key) {
    Some(String(s)) => s
    _ => default
  }
}

///|
fn lookup_symbol_observation(
  symbols : Array[Json],
  file_idx : Int32,
  start_offset : Int32,
  end_offset : Int32,
) -> (Int32?, String) {
  for sym in symbols {
    if sym is Object(so) &&
      so.get("definition") is Some(Object(def)) &&
      json_int_or(def, "file", -1) == file_idx &&
      json_int_or(def, "start", -1) == start_offset &&
      json_int_or(def, "end", -1) == end_offset {
      let callers = json_opt_int(so, "caller_count")
      let cov = json_str_or(so, "reference_coverage", "partial")
      return (callers, cov)
    }
  }
  (None, "partial")
}

///|
fn build_dry_code_site(
  collection : @analysis.Collection,
  files_json : Array[Json],
  symbols_json : Array[Json],
  loc : Json,
) -> @app.DryCodeSite {
  guard loc is Object(obj) else {
    return {
      file: "",
      name: "",
      revision: "",
      start_line: 1,
      end_line: 1,
      start_offset: 0,
      end_offset: 0,
      caller_count: None,
      reference_coverage: "partial",
      snippet_lines: [],
      snippet_note: Some("Location metadata unavailable."),
    }
  }
  let file_idx = json_int_or(obj, "file", -1)
  let name = json_str_or(obj, "name", "")
  let start_offset = json_int_or(obj, "start", 0)
  let end_offset = json_int_or(obj, "end", start_offset)
  let (file_path, revision) : (String, String) = match
    files_json.get(file_idx) {
    Some(Object(fobj)) =>
      (json_str_or(fobj, "path", ""), json_str_or(fobj, "revision", ""))
    _ => ("", "")
  }
  let (caller_count, reference_coverage) = lookup_symbol_observation(
    symbols_json, file_idx, start_offset, end_offset,
  )
  let (start_line, end_line, snippet_lines, snippet_note) = match
    collection.sources.get(file_idx) {
    Some(src) =>
      extract_snapshot_snippet(src.document, start_offset, end_offset)
    None => (1, 1, [], Some("Snapshot source index \{file_idx} not found."))
  }
  {
    file: file_path,
    name,
    revision,
    start_line,
    end_line,
    start_offset,
    end_offset,
    caller_count,
    reference_coverage,
    snippet_lines,
    snippet_note,
  }
}

///|
fn build_dry_finding_detail(
  collection : @analysis.Collection,
  rubric : @app.DryRubricSummary,
  files_json : Array[Json],
  symbols_json : Array[Json],
  finding_json : Json,
) -> @app.DryFindingDetail? {
  guard finding_json is Object(obj) else { return None }
  let id = json_str_or(obj, "id", "")
  let status = json_str_or(obj, "status", "unchanged")
  let action = json_str_or(obj, "action", "review differences")
  let match_confidence = json_int_or(obj, "match_confidence", 0)
  let reuse_confidence = json_int_or(obj, "reuse_confidence", 0)
  let debit = json_int_or(obj, "debit", 0)
  let candidate_site = build_dry_code_site(
    collection,
    files_json,
    symbols_json,
    obj.get("focus").unwrap_or(Json::null()),
  )
  let target_site = build_dry_code_site(
    collection,
    files_json,
    symbols_json,
    obj.get("target").unwrap_or(Json::null()),
  )
  let ev_obj : Map[String, Json] = match obj.get("evidence") {
    Some(Object(m)) => m
    _ => {}
  }
  let contrib_obj : Map[String, Json] = match ev_obj.get("contributions") {
    Some(Object(m)) => m
    _ => {}
  }
  let equal_tokens = json_bool_or(ev_obj, "equal_tokens", false)
  let equal_sig = json_bool_or(ev_obj, "equal_signature", false)
  let visible = json_bool_or(ev_obj, "visible", false)
  let targets_covered = json_bool_or(ev_obj, "targets_covered", false)
  let dependency = json_str_or(ev_obj, "dependency", "unknown")
  let citation : String? = match ev_obj.get("citation") {
    Some(String(s)) if !s.trim().is_empty() => Some(s)
    _ => None
  }

  let body_pts = json_int_or(contrib_obj, "body", 0)
  let sig_pts = json_int_or(contrib_obj, "signature", 0)
  let vis_pts = json_int_or(contrib_obj, "visibility", 0)
  let dep_pts = json_int_or(contrib_obj, "dependency", 0)
  let tgt_pts = json_int_or(contrib_obj, "targets", 0)
  let compat_pts = json_int_or(contrib_obj, "compatible", 0)

  let contributions : ReadOnlyArray[@app.DryContributionEntry] = [
    {
      factor: "Body structure",
      points: body_pts,
      max_points: rubric.body,
      detail: if equal_tokens {
        "Normalized implementation tokens match."
      } else {
        "Normalized implementation tokens differ."
      },
    },
    {
      factor: "Signature match",
      points: sig_pts,
      max_points: rubric.signature,
      detail: if equal_sig {
        "Same language and matching function signature."
      } else {
        "Signatures differ or are unavailable."
      },
    },
    {
      factor: "Target visibility",
      points: vis_pts,
      max_points: rubric.visibility,
      detail: if visible {
        "Target symbol is exported/visible."
      } else {
        "Target symbol is private to its module."
      },
    },
    {
      factor: "Dependency direction",
      points: dep_pts,
      max_points: rubric.dependency,
      detail: match citation {
        Some(c) => "Dependency is \{dependency} (\{c})."
        None => "Dependency direction is \{dependency}."
      },
    },
    {
      factor: "Target coverage",
      points: tgt_pts,
      max_points: rubric.targets,
      detail: if targets_covered {
        "Target builds on every required caller target."
      } else {
        "Target does not cover every caller build target."
      },
    },
    {
      factor: "Type compatibility",
      points: compat_pts,
      max_points: rubric.compatible,
      detail: if equal_sig {
        "Signatures are structurally compatible."
      } else {
        "Signature compatibility could not be confirmed."
      },
    },
  ]

  let evidence_bullets : Array[String] = []
  if equal_tokens {
    evidence_bullets.push(
      "Normalized bodies of \{candidate_site.name} and \{target_site.name} match.",
    )
  }
  if equal_sig {
    evidence_bullets.push("Function signatures match in the same language.")
  }
  if visible {
    evidence_bullets.push("\{target_site.name} is visible for reuse.")
  }
  if dependency == "allowed" {
    let via = match citation {
      Some(c) => " (\{c})"
      None => ""
    }
    evidence_bullets.push("Dependency edge to target is allowed\{via}.")
  }
  if targets_covered {
    evidence_bullets.push("Target covers all build targets of the candidate.")
  }

  let contrary_facts : Array[String] = []
  if action == "preserve intentional parity" {
    contrary_facts.push(
      "Tagged for intentional parity; debit is 0 and reuse is not requested.",
    )
  }
  if !visible {
    contrary_facts.push(
      "\{target_site.name} is not exported; reuse requires widening visibility.",
    )
  }
  if dependency == "forbidden" {
    let via = match citation {
      Some(c) => " (\{c})"
      None => ""
    }
    contrary_facts.push("Dependency direction is forbidden\{via}.")
  } else if dependency == "unknown" {
    contrary_facts.push("Dependency direction between packages is unknown.")
  }
  if !targets_covered {
    contrary_facts.push("Target does not build on every caller target.")
  }
  if status == "unchanged" {
    contrary_facts.push(
      "Duplication already existed in base revision (unchanged debt, debit 0).",
    )
  }

  let missing_checks : Array[String] = []
  if json_str_or(ev_obj, "behavior_tests", "unknown") == "unknown" {
    missing_checks.push(
      "Behavior equivalence tests: not run in structural pass.",
    )
  }
  if json_str_or(ev_obj, "substitution", "unknown") == "unknown" {
    missing_checks.push(
      "Automated substitution check: not run in structural pass.",
    )
  }
  if candidate_site.reference_coverage == "partial" ||
    target_site.reference_coverage == "partial" {
    missing_checks.push(
      "Reference counts are partial (structural scanner without full compiler index).",
    )
  }

  let title = if action == "preserve intentional parity" {
    "Intentional parity: \{candidate_site.name} ↔ \{target_site.name}"
  } else if action == "consider reuse" {
    "Possible reuse of \{target_site.name} from \{candidate_site.name}"
  } else {
    "Review similarity: \{candidate_site.name} ↔ \{target_site.name}"
  }
  let explanation = if action == "preserve intentional parity" {
    "Bodies match, but intentional parity is recorded. No debit is charged."
  } else if status == "unchanged" {
    "Existing similarity carried over unchanged from base; debit is 0."
  } else if action == "consider reuse" {
    "New or expanded code matches visible target \{target_site.name} along an allowed dependency edge."
  } else {
    "Similar implementation detected; inspect visibility, dependency edge, and signatures before reusing."
  }

  Some({
    id,
    status,
    title,
    explanation,
    action,
    match_confidence,
    reuse_confidence,
    debit,
    candidate_site,
    target_site,
    evidence_bullets: ReadOnlyArray::from_array(evidence_bullets),
    contrary_facts: ReadOnlyArray::from_array(contrary_facts),
    missing_checks: ReadOnlyArray::from_array(missing_checks),
    contributions,
  })
}

///|
/// Pure four-target parser and assessor for a format-1 DRY snapshot JSON
/// string (`pkgs/resource/analysis`), producing an honest `DryDecisionSummary`
/// with snapshot-derived code-point excerpts and zero invented dimension
/// points (DEC-3 / F5 / F7 / F12).
pub fn assess_dry_snapshot_text(
  snapshot_text : String,
) -> Result[@app.DryDecisionSummary, String] {
  let bytes = @utf8.encode(snapshot_text)
  if bytes.length() > @analysis.MAX_INPUT {
    return Err(
      "DRY snapshot exceeds the 2 MiB limit (\{bytes.length()} bytes > \{@analysis.MAX_INPUT} bytes).",
    )
  }
  let collection = @analysis.Collection::parse(bytes) catch {
    err => return Err("Invalid DRY snapshot: \{err}")
  }
  let report = collection.assess() catch {
    err => return Err("DRY assessment failed: \{err}")
  }
  guard report is Object(root) else {
    return Err("DRY assessment returned non-object payload.")
  }
  let rubric_obj : Map[String, Json] = match root.get("rubric") {
    Some(Object(m)) => m
    _ => {}
  }
  let rubric : @app.DryRubricSummary = {
    version: json_str_or(rubric_obj, "version", "dry-trial/1"),
    body: json_int_or(rubric_obj, "body", 60),
    signature: json_int_or(rubric_obj, "signature", 20),
    visibility: json_int_or(rubric_obj, "visibility", 30),
    dependency: json_int_or(rubric_obj, "dependency", 30),
    targets: json_int_or(rubric_obj, "targets", 20),
    compatible: json_int_or(rubric_obj, "compatible", 12),
    debit: json_int_or(rubric_obj, "debit", 10),
    require_references: json_bool_or(rubric_obj, "require_references", false),
  }
  let files_json : Array[Json] = match root.get("files") {
    Some(Array(a)) => a
    _ => []
  }
  let symbols_json : Array[Json] = match root.get("symbols") {
    Some(Array(a)) => a
    _ => []
  }
  let findings_json : Array[Json] = match root.get("findings") {
    Some(Array(a)) => a
    _ => []
  }
  let missing_json : Array[Json] = match root.get("missing") {
    Some(Array(a)) => a
    _ => []
  }
  let missing : Array[String] = []
  for gap in missing_json {
    if gap is Object(g) {
      let reason = json_str_or(g, "reason", "missing check")
      match g.get("file") {
        Some(Number(idx, ..)) =>
          match files_json.get(idx.to_int()) {
            Some(Object(fobj)) =>
              missing.push(
                "\{json_str_or(fobj, "path", "")}@\{json_str_or(fobj, "revision", "")}: \{reason}",
              )
            _ => missing.push(reason)
          }
        _ => missing.push(reason)
      }
    }
  }
  let findings : Array[@app.DryFindingDetail] = []
  let mut total_debit = 0
  for fj in findings_json {
    if build_dry_finding_detail(
        collection, rubric, files_json, symbols_json, fj,
      )
      is Some(detail) {
      total_debit += detail.debit
      findings.push(detail)
    }
  }
  let change_score = json_opt_int(root, "change_score")
  let coverage = json_str_or(root, "coverage", "partial")
  let diagnostic : String? = match root.get("diagnostic") {
    Some(String(s)) if !s.trim().is_empty() => Some(s)
    _ => None
  }
  let score_complete = change_score is Some(_) && missing.is_empty()
  let impl_status : @app.DryDimensionStatus = match change_score {
    Some(sc) if missing.is_empty() =>
      Assessed(
        points=sc,
        max_points=100,
        detail="100 base minus \{total_debit} debit across \{findings.length()} finding(s).",
      )
    _ =>
      Incomplete(
        reason=if missing.is_empty() {
          "Required checks incomplete; numeric score withheld."
        } else {
          missing.join("; ")
        },
      )
  }
  let not_assessed_reason = "Not assessed in \{rubric.version}"
  let dimensions : ReadOnlyArray[@app.DryDimensionEntry] = [
    { name: "Implementation", status: impl_status, },
    {
      name: "Abstraction reuse",
      status: NotAssessed(reason=not_assessed_reason),
    },
    {
      name: "Component reuse",
      status: NotAssessed(reason=not_assessed_reason),
    },
    {
      name: "Domain knowledge",
      status: NotAssessed(reason=not_assessed_reason),
    },
    { name: "Resolution", status: NotAssessed(reason=not_assessed_reason), },
  ]
  Ok({
    change_score,
    score_complete,
    coverage,
    advisory_only: true,
    rubric,
    dimensions,
    findings: ReadOnlyArray::from_array(findings),
    missing: ReadOnlyArray::from_array(missing),
    diagnostic,
  })
}

///|
fn normalize_rel_path(path : String) -> String {
  let trimmed = path.trim().to_owned()
  if trimmed.has_prefix("./") {
    trimmed[2:].to_owned()
  } else if trimmed.has_prefix("/") {
    trimmed[1:].to_owned()
  } else {
    trimmed
  }
}

///|
/// True when one evaluated review obligation targets a specific intent item
/// (DEC-2 review-to-item scoping rule).
pub fn obligation_matches_item(
  ob : EvaluatedReviewObligation,
  item : @app.WireIntentItem,
) -> Bool {
  if ob.artifact_id == item.slug ||
    ob.artifact_id == item.id ||
    ob.scope_artifact_ref == item.slug ||
    ob.scope_artifact_ref == item.id {
    return true
  }
  if ob.artifact_path is Some(raw_path) {
    let norm = normalize_rel_path(raw_path)
    let change_prefix = "openspec/changes/\{item.slug}/"
    if norm.has_prefix(change_prefix) {
      return true
    }
    for doc in item.packet.documents {
      if normalize_rel_path(doc.path) == norm {
        return true
      }
    }
  }
  false
}

///|
fn fallback_gate_facts_of_eval(
  item_eval : @app.WireItemEvaluation,
  workflow : @app.WireWorkflowConfig,
) -> @app.WireRegoGateFacts {
  match item_eval.gate_facts {
    Some(facts) => facts
    None => {
      let (scored, score) : (Bool, @numerics.Decimal?) = match
        item_eval.outcome {
        Scored(score=s, ..) => (true, Some(s))
        Unscored => (false, None)
      }
      {
        scored,
        score,
        lowest_member_score: item_eval.lowest_member_score,
        member_count: item_eval.member_count,
        error_findings: item_eval.error_findings,
        rule_problems: item_eval.rule_problems,
        min_scorecard: workflow.min_scorecard,
        stage: item_eval.stage,
        artifact_count: item_eval.documents.length(),
        tasks_completed: 0,
        tasks_total: 0,
        audit_findings: 0,
        require_security_gate: workflow.require_security_gate,
      }
    }
  }
}

///|
/// Pure projection assembling `WorkspaceDecisionReport` from `WorkspaceSdlc`
/// (with `AnalysisExecutor` `gate_facts`), `WorkspaceIntent`, actor-independent
/// review obligations, and optional `DryDecisionSummary`.
pub fn build_workspace_decision_report(
  workspace_id : @app.WorkspaceId,
  sdlc : @app.WorkspaceSdlc,
  intent : @app.WorkspaceIntent,
  reviews_inputs : WorkspaceReviewsInputs,
  persisted_history : ReadOnlyArray[PersistedReviewResponse],
  history_problems : ReadOnlyArray[String],
  configured_dry : Bool,
  dry_report : @app.DryDecisionSummary?,
  dry_problems : ReadOnlyArray[String],
  now_ms : Int64,
) -> @app.WorkspaceDecisionReport {
  let problems : Array[String] = []
  for p in reviews_inputs.problems {
    problems.push(p)
  }
  for p in history_problems {
    problems.push(p)
  }
  for p in dry_problems {
    problems.push(p)
  }
  let (all_obligations, review_problem_count, configured_reviews) = evaluate_workspace_review_obligations(
    reviews_inputs, persisted_history, history_problems, now_ms,
  )
  let dry_facts = dry_decision_facts_of(dry_report)

  // Partition obligations into scoped (matching >= 1 intent item) and unscoped
  // (matching no specific intent item, so they apply to all items and workspace_replay).
  let unscoped_obligations : Array[EvaluatedReviewObligation] = []
  for ob in all_obligations {
    let matches_any = intent.items
      .iter()
      .any(item => obligation_matches_item(ob, item))
    if !matches_any {
      unscoped_obligations.push(ob)
    }
  }

  let items_out : Array[@app.ItemDecisionReplay] = []
  let mut ws_any_scored = false
  let mut ws_min_score : @numerics.Decimal? = None
  let mut ws_min_low : @numerics.Decimal? = None
  let mut ws_members = 0
  let mut ws_errors = 0
  let mut ws_rule_problems = 0
  let mut ws_audit = 0
  let mut ws_tasks_completed = 0
  let mut ws_tasks_total = 0
  let mut ws_has_verify_incomplete = false
  let mut ws_min_artifacts : Int32? = None

  for item_eval in sdlc.evaluations {
    let matched_intent = intent.items
      .iter()
      .find_first(i => i.id == item_eval.item_id || i.slug == item_eval.slug)
    let title = match matched_intent {
      Some(it) => it.title
      None => item_eval.slug
    }
    let item_obligations : Array[EvaluatedReviewObligation] = []
    for ob in unscoped_obligations {
      item_obligations.push(ob)
    }
    if matched_intent is Some(it) {
      for ob in all_obligations {
        if obligation_matches_item(ob, it) {
          item_obligations.push(ob)
        }
      }
    }
    let item_reviews = summarize_review_obligations(
      configured_reviews,
      review_problem_count,
      ReadOnlyArray::from_array(item_obligations),
    )
    let gate_facts = fallback_gate_facts_of_eval(item_eval, sdlc.workflow)
    if gate_facts.scored {
      ws_any_scored = true
      if gate_facts.score is Some(sc) {
        ws_min_score = match ws_min_score {
          Some(cur) if cur <= sc => Some(cur)
          _ => Some(sc)
        }
      }
      if gate_facts.lowest_member_score is Some(low) {
        ws_min_low = match ws_min_low {
          Some(cur) if cur <= low => Some(cur)
          _ => Some(low)
        }
      }
    }
    ws_members += gate_facts.member_count
    ws_errors += gate_facts.error_findings
    ws_rule_problems += gate_facts.rule_problems
    ws_audit += gate_facts.audit_findings
    ws_min_artifacts = match ws_min_artifacts {
      Some(cur) if cur <= gate_facts.artifact_count => Some(cur)
      _ => Some(gate_facts.artifact_count)
    }
    if gate_facts.stage == "verify" &&
      gate_facts.tasks_total > 0 &&
      gate_facts.tasks_completed < gate_facts.tasks_total {
      ws_has_verify_incomplete = true
      ws_tasks_completed += gate_facts.tasks_completed
      ws_tasks_total += gate_facts.tasks_total
    }
    let input_val = rego_decision_input_of(gate_facts, item_reviews, dry_facts)
    let replay = match evaluate_decision_replay(input_val) {
      Ok(ev) => ev
      Err(reason) => {
        problems.push(
          "Decision evaluation failed for `\{item_eval.slug}`: \{reason}",
        )
        continue
      }
    }
    items_out.push({
      item_id: item_eval.item_id,
      slug: item_eval.slug,
      title,
      stage: item_eval.stage,
      replay,
    })
  }

  let ws_reviews = summarize_review_obligations(
    configured_reviews, review_problem_count, all_obligations,
  )
  let ws_gate_facts : @app.WireRegoGateFacts = {
    scored: ws_any_scored,
    score: if ws_any_scored {
      ws_min_score
    } else {
      None
    },
    lowest_member_score: if ws_any_scored {
      ws_min_low
    } else {
      None
    },
    member_count: ws_members,
    error_findings: ws_errors,
    rule_problems: ws_rule_problems,
    min_scorecard: sdlc.workflow.min_scorecard,
    stage: if ws_has_verify_incomplete {
      "verify"
    } else if sdlc.evaluations.is_empty() {
      "workspace"
    } else {
      "item"
    },
    artifact_count: ws_min_artifacts.unwrap_or(0),
    tasks_completed: ws_tasks_completed,
    tasks_total: ws_tasks_total,
    audit_findings: ws_audit,
    require_security_gate: sdlc.workflow.require_security_gate,
  }
  let ws_input = rego_decision_input_of(ws_gate_facts, ws_reviews, dry_facts)
  let workspace_replay = match evaluate_decision_replay(ws_input) {
    Ok(ev) => ev
    Err(reason) => {
      problems.push("Workspace decision evaluation failed: \{reason}")
      {
        policy_id: default_decision_policy_id,
        policy_digest: default_decision_policy_digest(),
        input_digest: decision_digest(ws_input.to_json_string()),
        canonical_input_json: ws_input.to_json_string(),
        allow: false,
        advisory_only_dry: true,
        mandatory_checks: [],
        advisory_checks: [],
        blocking_reasons: [reason],
        advisory_reasons: [],
        reviews_summary: ws_reviews,
      }
    }
  }

  {
    workspace: workspace_id,
    configured_dry,
    configured_reviews,
    dry_report,
    items: ReadOnlyArray::from_array(items_out),
    workspace_replay,
    problems: ReadOnlyArray::from_array(problems),
  }
}

///|
/// Pure `Inquiry` reading workspace-confined `[dry] snapshot` (symlink-safe,
/// capped at `@analysis.MAX_INPUT` = 2 MiB) from layered workspace config.
pub fn load_workspace_dry_snapshot(
  workspace_root : FolderPath,
) -> Inquiry[(WorkspaceDryConfig, String?, ReadOnlyArray[String])] {
  read_workspace_layered_config_files(workspace_root).then(files => {
    let dry_config = parse_workspace_dry_config(files[:])
    let problems : Array[String] = []
    for p in dry_config.problems {
      problems.push(p)
    }
    match dry_config.snapshot {
      None => Done((dry_config, None, ReadOnlyArray::from_array(problems)))
      Some(rel_path) => {
        let tree_path = match
          parse_relative_workspace_tree_path(rel_path, "DRY snapshot path") {
          Ok(p) => p
          Err(reason) => {
            problems.push(
              "DRY snapshot path `\{rel_path}` is invalid: \{reason}",
            )
            return Done((dry_config, None, ReadOnlyArray::from_array(problems)))
          }
        }
        let target = workspace_root.join_tree(tree_path)
        RealPath(workspace_root, root_ans => {
          guard root_ans is Resolved(real_root) else {
            problems.push(
              "Workspace root could not be resolved to verify DRY snapshot containment.",
            )
            return Done((dry_config, None, ReadOnlyArray::from_array(problems)))
          }
          RealPath(target, target_ans => {
            match target_ans {
              Missing => {
                problems.push("DRY snapshot `\{rel_path}` was not found.")
                Done((dry_config, None, ReadOnlyArray::from_array(problems)))
              }
              TimedOut => {
                problems.push("Timed out resolving DRY snapshot `\{rel_path}`.")
                Done((dry_config, None, ReadOnlyArray::from_array(problems)))
              }
              Failed(err) => {
                problems.push(
                  "Cannot resolve DRY snapshot `\{rel_path}`: \{err}",
                )
                Done((dry_config, None, ReadOnlyArray::from_array(problems)))
              }
              Resolved(real_target) => {
                guard real_root.contains(real_target) else {
                  problems.push(
                    "DRY snapshot `\{rel_path}` escapes the workspace root.",
                  )
                  return Done(
                    (dry_config, None, ReadOnlyArray::from_array(problems)),
                  )
                }
                ReadFileUpTo(
                  real_target,
                  ReadLimit::locked(@analysis.MAX_INPUT),
                  read_ans => {
                    match read_ans {
                      Found(content) =>
                        Done(
                          (
                            dry_config,
                            Some(content),
                            ReadOnlyArray::from_array(problems),
                          ),
                        )
                      Missing => {
                        problems.push(
                          "DRY snapshot `\{rel_path}` was not found.",
                        )
                        Done(
                          (
                            dry_config,
                            None,
                            ReadOnlyArray::from_array(problems),
                          ),
                        )
                      }
                      TooLarge => {
                        problems.push(
                          "DRY snapshot `\{rel_path}` exceeds the 2 MiB read limit.",
                        )
                        Done(
                          (
                            dry_config,
                            None,
                            ReadOnlyArray::from_array(problems),
                          ),
                        )
                      }
                      TimedOut => {
                        problems.push(
                          "Timed out reading DRY snapshot `\{rel_path}`.",
                        )
                        Done(
                          (
                            dry_config,
                            None,
                            ReadOnlyArray::from_array(problems),
                          ),
                        )
                      }
                      Failed(err) => {
                        problems.push(
                          "Cannot read DRY snapshot `\{rel_path}`: \{err}",
                        )
                        Done(
                          (
                            dry_config,
                            None,
                            ReadOnlyArray::from_array(problems),
                          ),
                        )
                      }
                    }
                  },
                )
              }
            }
          })
        })
      }
    }
  })
}

///|
pub extend DryDecisionFacts with Eq::{not_equal, equal}

///|
pub extend DryDecisionFacts with @debug.Debug::{to_repr}
