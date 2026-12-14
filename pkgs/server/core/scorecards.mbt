// Pure workspace scoring pipeline, Rego transition gates, and explicit wire
// mappers (SRV-1, SRV-2, GATE-1, CONT-1, SCORE-3, SCORE-5, SCORE-6).
// Reads no files and imports no I/O packages.

///|
/// Raised when saving a workspace workflow configuration fails validation.
#derive(Eq, Debug)
pub(all) suberror WorkflowConfigError {
  InvalidPreset(String)
  ScorecardOutOfRange(Int32)
}

///|
pub extend WorkflowConfigError with Eq::{not_equal, equal}

///|
pub extend WorkflowConfigError with @debug.Debug::{to_repr}

///|
/// Human-readable error message for a `WorkflowConfigError`.
pub fn WorkflowConfigError::message(self : WorkflowConfigError) -> String {
  match self {
    InvalidPreset(preset) =>
      "Unknown workflow preset '\{preset}'. Expected the name of a built-in workflow pack, custom-file, or the name of a workflow pack that the server can use."
    ScorecardOutOfRange(score) =>
      "Minimum scorecard floor \{score} is out of range (expected 0 to 100)."
  }
}

///|
/// Validates and serializes a workspace workflow configuration to TOML for
/// `.mission-control/workflow.toml`. The preset must be a name that
/// `files.accepts_preset` accepts: a built-in workflow pack, `custom-file`, or
/// a workflow pack of the files that the server can use.
pub fn serialize_workflow_toml(
  preset~ : String,
  min_scorecard~ : Int32,
  require_security_gate~ : Bool,
  files~ : WorkflowFiles = WorkflowFiles::none(),
) -> String raise WorkflowConfigError {
  guard files.accepts_preset(preset) else { raise InvalidPreset(preset) }
  guard min_scorecard >= 0 && min_scorecard <= 100 else {
    raise ScorecardOutOfRange(min_scorecard)
  }
  let sec = if require_security_gate { "true" } else { "false" }
  (
    $|[workflow]
    $|preset = "\{preset}"
    $|min_scorecard = \{min_scorecard}
    $|require_security_gate = \{sec}
    $|
  )
}

///|
/// Explicit mapper from domain `@scoring.Grade` to closed wire `WireGrade`.
pub fn grade_to_wire(grade : @scoring.Grade) -> @app.WireGrade {
  match grade {
    A => A
    B => B
    C => C
    D => D
    F => F
  }
}

///|
/// Explicit mapper from domain `@scoring.Outcome` to wire `WireScoreOutcome`.
pub fn outcome_to_wire(outcome : @scoring.Outcome) -> @app.WireScoreOutcome {
  match outcome {
    Scored(score, grade) =>
      Scored(score=score.to_decimal(), grade=grade_to_wire(grade))
    Unscored => Unscored
  }
}

///|
/// Explicit mapper from domain `@knowledge.Severity` to wire `WireFindingSeverity`.
pub fn severity_to_wire(
  severity : @knowledge.Severity,
) -> @app.WireFindingSeverity {
  match severity {
    Error => Error
    Warning => Warning
    Info => Info
  }
}

///|
/// Explicit mapper from domain `@scoring.ScoredFinding` to wire `WireScoreFinding`.
pub fn scored_finding_to_wire(
  finding : @scoring.ScoredFinding,
  document_path? : String,
) -> @app.WireScoreFinding {
  {
    rule: finding.rule.to_string(),
    severity: severity_to_wire(finding.severity),
    points: finding.points.to_decimal(),
    line: finding.line,
    message: finding.message,
    document_path,
  }
}

///|
/// Explicit mapper from domain `@scoring.RuleProblem` to wire `WireRuleProblem`.
pub fn rule_problem_to_wire(
  problem : @scoring.RuleProblem,
) -> @app.WireRuleProblem {
  {
    rule: problem.rule.map(r => r.to_string()),
    subject: problem.subject,
    message: problem.message,
    count: problem.finding_count,
  }
}

///|
/// Explicit mapper from domain `@scoring.Rubric` to wire `WireRubric`.
pub fn rubric_to_wire(rubric : @scoring.Rubric) -> @app.WireRubric {
  {
    digest: rubric.digest().to_string(),
    base: rubric.base().to_decimal(),
    bands: ReadOnlyArray::from_array(
      rubric
      .bands()
      .iter()
      .map(b => @app.WireGradeBand::{
        grade: grade_to_wire(b.grade),
        min_score: b.min_score.to_decimal(),
      })
      .collect(),
    ),
    formula: ReadOnlyArray::from_array(
      rubric
      .formula()
      .iter()
      .map(f => @app.WireFormulaLine::{
        level: f.level.to_string(),
        text: f.text,
      })
      .collect(),
    ),
    rules: ReadOnlyArray::from_array(
      rubric
      .rules()
      .iter()
      .map(r => @app.WireWeightedRule::{
        rule: r.rule.to_string(),
        weight: r.weight.to_decimal(),
        default_weight: r.default_weight.to_decimal(),
        source: r.source,
        defined_in: r.defined_in.describe(),
        weight_layer: r.weight_layer.map(l => l.describe()),
      })
      .collect(),
    ),
  }
}

///|
/// Explicit mapper from a domain `@scoring.Scorecard` and its `@scoring.Rubric`
/// to a wire `ScorecardReply`.
pub fn scorecard_to_wire(
  target~ : @app.ScorecardTarget,
  card~ : @scoring.Scorecard,
  rubric~ : @scoring.Rubric,
  container? : @app.WireContainerSummary,
  problems~ : ArrayView[String] = [],
) -> @app.ScorecardReply {
  let fingerprint = match target {
    Document(_) => card.fingerprint.map(fp => fp.as_str())
    Item(_) | Workspace => None
  }
  let entries = card.entries
    .iter()
    .map(e => @app.WireScorecardEntry::{
      label: e.label,
      line: e.line,
      outcome: outcome_to_wire(e.outcome),
      findings: ReadOnlyArray::from_array(
        e.findings.iter().map(f => scored_finding_to_wire(f)).collect(),
      ),
    })
    .collect()
  let findings = card.findings
    .iter()
    .map(f => scored_finding_to_wire(f))
    .collect()
  let rule_problems = card.rule_problems
    .iter()
    .map(rule_problem_to_wire)
    .collect()
  {
    target,
    fingerprint,
    outcome: outcome_to_wire(card.outcome),
    lowest: card.lowest.map(l => @app.WireLowestEntry::{
      label: l.label,
      score: l.score.to_decimal(),
    }),
    scored_count: card.scored_count,
    error_findings: card.error_findings,
    entries: ReadOnlyArray::from_array(entries),
    findings: ReadOnlyArray::from_array(findings),
    container,
    rule_problems: ReadOnlyArray::from_array(rule_problems),
    problems: ReadOnlyArray::from_array(problems.to_owned()),
    rubric: rubric_to_wire(rubric),
  }
}

///|
fn all_scored_findings_of_doc(
  card : @scoring.Scorecard,
  document_path : String,
) -> ReadOnlyArray[@app.WireScoreFinding] {
  let out : Array[@app.WireScoreFinding] = []
  for entry in card.entries {
    for f in entry.findings {
      out.push(scored_finding_to_wire(f, document_path~))
    }
  }
  for f in card.findings {
    out.push(scored_finding_to_wire(f, document_path~))
  }
  ReadOnlyArray::from_array(out)
}

///|
let default_rego_gate_policy : String =
  #|package mc.gates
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
  #|default allow := false
  #|allow if {
  #|  score_floor_ok
  #|  error_findings_ok
  #|  artifacts_ok
  #|  dictionary_clean
  #|  tasks_ok
  #|}

///|
/// Static metadata for one Rego gate declared in `default_rego_gate_policy`.
#derive(Eq, Debug)
pub struct GateSpec {
  /// Rego rule name under `package mc.gates`.
  rego_rule : String
  /// Display name reported in wire gate checks and rule plan replies.
  name : String
  /// Human-readable description of the requirement enforced by this gate.
  description : String
  /// True when `mc.gates.allow` requires this gate to pass.
  in_allow : Bool
}

///|
pub extend GateSpec with Eq::{not_equal, equal}

///|
pub extend GateSpec with @debug.Debug::{to_repr}

///|
/// Ordered catalog of every gate rule in `default_rego_gate_policy`.
pub let default_gate_specs : ReadOnlyArray[GateSpec] = [
  {
    rego_rule: "score_floor_ok",
    name: "Scorecard Floor",
    description: "Every scored item must meet or exceed the workspace minimum scorecard floor.",
    in_allow: true,
  },
  {
    rego_rule: "error_findings_ok",
    name: "Error Findings",
    description: "An item must have zero error findings, including error findings from rules of the merge.",
    in_allow: true,
  },
  {
    rego_rule: "artifacts_ok",
    name: "Reading Packet Artifacts",
    description: "An item must have at least two reading packet artifacts.",
    in_allow: true,
  },
  {
    rego_rule: "dictionary_clean",
    name: "Data Dictionary Hygiene",
    description: "An item must have zero open Prose Term Audit findings.",
    in_allow: true,
  },
  {
    rego_rule: "tasks_ok",
    name: "Task Completion",
    description: "An item in the verify stage must have all tasks completed.",
    in_allow: true,
  },
]

///|
/// Returns the Rego v1 source text of the built-in `mc.gates` policy.
pub fn default_gate_policy_text() -> String {
  default_rego_gate_policy
}

///|
/// Returns the `read_document_text`-compatible FNV-1a 64-bit digest of the
/// built-in `mc.gates` policy text.
pub fn default_gate_policy_digest() -> String {
  @text.fingerprint(@text.document_text(default_rego_gate_policy)).as_str()
}

///|
/// Builds the `WireGatePolicy` summary from either a completed workspace
/// scorecard evaluation (`Ok`) or an evaluation failure reason (`Err`).
pub fn wire_gate_policy_of(
  evaluation : Result[WorkspaceScorecards, String],
) -> @app.WireGatePolicy {
  let gates : Array[@app.WireGateEntry] = []
  for spec in default_gate_specs {
    let failing : @app.WireGateFailures = match evaluation {
      Err(reason) => Unavailable(reason~)
      Ok(ws_sc) => {
        let failing_ids : Array[String] = []
        for item_eval in ws_sc.sdlc.evaluations {
          if item_eval.gates.iter().any(g => g.name == spec.name && !g.passed) {
            failing_ids.push(item_eval.item_id)
          }
        }
        Evaluated(ReadOnlyArray::from_array(failing_ids))
      }
    }
    gates.push({
      name: spec.name,
      description: spec.description,
      in_allow: spec.in_allow,
      failing,
    })
  }
  {
    digest: default_gate_policy_digest(),
    gates: ReadOnlyArray::from_array(gates),
  }
}

///|
fn eval_rego_bool(
  compiled : @rego.CompiledPolicy,
  rule : Array[String],
  input : @rego_value.Value,
) -> Bool {
  let ans = @rego.eval_rule(compiled, rule, input=Some(input)) catch {
    _ => None
  }
  match ans {
    Some(@rego_value.Value::Bool(b)) => b
    _ => false
  }
}

///|
/// Builds the Rego gate input object for one live intent item from its
/// container scorecard, the workflow of the workspace, and Prose Term Audit
/// count. The score floor is the score floor of the effective workflow
/// (SRV-5).
pub fn rego_gate_input_of(
  item : @app.WireIntentItem,
  card : @scoring.Scorecard,
  workflow : WorkspaceWorkflow,
  audit_findings : Int32,
) -> @rego_value.Value {
  let fields : Array[(String, @rego_value.Value)] = []
  match card.outcome {
    Scored(score, _) => {
      fields.push(("score", Number(score.to_decimal())))
      fields.push(("scored", Bool(true)))
    }
    Unscored => fields.push(("scored", Bool(false)))
  }
  if card.lowest is Some(low) {
    fields.push(("lowest_member_score", Number(low.score.to_decimal())))
  }
  fields.push(
    ("member_count", Number(@numerics.Decimal::from_int(card.scored_count))),
  )
  fields.push(
    ("error_findings", Number(@numerics.Decimal::from_int(card.error_findings))),
  )
  fields.push(
    (
      "rule_problems",
      Number(@numerics.Decimal::from_int(card.rule_problems.length())),
    ),
  )
  fields.push(
    (
      "min_scorecard",
      Number(@numerics.Decimal::from_int(workflow.score_floor())),
    ),
  )
  fields.push(("stage", String(item.stage)))
  fields.push(
    (
      "artifact_count",
      Number(@numerics.Decimal::from_int(item.packet.documents.length())),
    ),
  )
  fields.push(
    (
      "tasks_completed",
      Number(@numerics.Decimal::from_int(item.task_progress.completed)),
    ),
  )
  fields.push(
    (
      "tasks_total",
      Number(@numerics.Decimal::from_int(item.task_progress.total)),
    ),
  )
  fields.push(
    ("audit_findings", Number(@numerics.Decimal::from_int(audit_findings))),
  )
  fields.push(("require_security_gate", Bool(workflow.security_gate())))
  @rego_value.Value::Object(@rego_value.RegoObject::from_strings(fields))
}

///|
/// One in-workspace OKF bundle prepared by the shell for scoring.
pub struct ScoringBundleInput {
  /// Selection from the same files as the scoring bundle.
  designs : DesignSelection?
  /// Workspace-relative directory of the bundle root (`""` for workspace root,
  /// `"openspec"`, `"docs"`, etc.).
  root_rel : String
  /// Loaded OKF bundle (with OpenSpec profile when `root_rel == "openspec"` or
  /// the bundle enables it).
  bundle : @okf.Bundle
  /// Merged rule plan for this bundle (policy root + optional bundle layer).
  plan : @packs.RulePlan
  /// Additional merge/index/settings problems to attach to replies for this
  /// bundle.
  extra_problems : ReadOnlyArray[String]
  /// Workspace-relative path of the `index.md` of the bundle. The list of
  /// problems gives it as the subject of a finding about the settings of the
  /// bundle that names no file.
  index_rel : String
}

///|
/// `index_rel` is `index.md` in the folder of the bundle when the caller gives
/// no path.
pub fn ScoringBundleInput::ScoringBundleInput(
  designs? : DesignSelection,
  root_rel~ : String,
  bundle~ : @okf.Bundle,
  plan~ : @packs.RulePlan,
  extra_problems~ : ArrayView[String] = [],
  index_rel? : String,
) -> ScoringBundleInput {
  {
    designs,
    root_rel,
    bundle,
    plan,
    extra_problems: ReadOnlyArray::from_array(extra_problems.to_owned()),
    index_rel: match index_rel {
      Some(path) => path
      None =>
        if root_rel.is_empty() {
          "index.md"
        } else {
          "\{root_rel}/index.md"
        }
    },
  }
}

///|
/// Complete pure evaluation result of a workspace: `WorkspaceSdlc` plus full
/// `ScorecardReply` values for the workspace, every live intent item, and every
/// scored document.
pub struct WorkspaceScorecards {
  sdlc : @app.WorkspaceSdlc
  workspace_reply : @app.ScorecardReply
  item_replies : Map[String, @app.ScorecardReply]
  doc_replies : Map[String, @app.ScorecardReply]
  /// The problems of the workspace from each check of the evaluation
  /// (`list_workspace_problems`).
  problems : @app.WorkspaceProblems
}

///|
fn make_unbound_subject(path : String) -> @view.Subject {
  let wp = @resource.WorkspacePath(path) catch {
    _ =>
      @resource.WorkspacePath("document.md") catch {
        _ => abort("fallback workspace path is invalid")
      }
  }
  @view.Subject::Unbound(at=@resource.Location::InWorkspace(wp))
}

///|
fn plan_rule_problems_of(plan : @packs.RulePlan) -> Array[@scoring.RuleProblem] {
  plan
  .plan_problems()
  .iter()
  .map(@scoring.RuleProblem::of_plan_problem)
  .collect()
}

///|
fn score_with_hook(
  plan : @packs.RulePlan,
  view : @view.ResourceView,
  text : @text.DocumentText,
  findings : ArrayView[@knowledge.Finding],
  selections : ArrayView[@knowledge.RuleSelection],
  target_path : String,
  inject_error : ((String) -> @scoring.ScoringError?)?,
) -> @scoring.Scorecard raise @scoring.ScoringError {
  if inject_error is Some(hook) {
    if hook(target_path) is Some(err) {
      raise err
    }
  }
  @scoring.score_resource(plan, view, text, findings, selections)
}

///|
/// Evaluates all document, live-item, and workspace scorecards and Rego gates
/// in SRV-1 order:
/// 1. Map each workspace path to its live intent item via `live_intent_id_for_path`.
/// 2. Build each document's `ResourceView` ONCE via `resource_view_of` with its
///    plan's classifiers and built-in `member-of` caller fact (live changes only).
/// 3. Validate each bundle with `RulePlan::validate_with_selections` reusing
///    the single per-request view cache.
/// 4. Score each document with `@scoring.score_resource`.
/// 5. Resolve each live intent item's members via `@scoring.members_of` and
///    score each item and the workspace via `@scoring.score_container`.
/// 6. Evaluate Rego gates (`mc.gates`) and map to wire DTOs.
/// 7. State the artifact facts of the packet of each live intent item, and
///    evaluate the contract of its stage in the effective workflow (SRV-3,
///    SRV-4).
///
/// 7. Make the list of the problems of the workspace with `problems_of`, from
///    the findings of each validation, the problems of each plan, the Prose
///    Term Audit findings, and `problem_sources`. The findings of the files
///    outside the bundles and the findings that are about no document come
///    from one validation of the policy root, which has no document.
///
/// Raises `@scoring.ScoringError` on any scoring error so no partial score is
/// returned.
pub fn evaluate_workspace_scorecards(
  workspace~ : @app.WorkspaceId,
  intent~ : @app.WorkspaceIntent,
  dict~ : @app.WorkspaceDictionary,
  workflow~ : WorkspaceWorkflow,
  root_plan~ : @packs.RulePlan,
  bundles~ : ArrayView[ScoringBundleInput],
  stray_docs~ : ArrayView[(String, String)] = [],
  lexicon? : @ears.Lexicon,
  subjects? : Map[String, @view.Subject],
  precomputed_views? : Map[String, (@text.DocumentText, @view.ResourceView)],
  limits~ : @packs.RegoClassifierLimits = @packs.RegoClassifierLimits::default(),
  root_extra_problems~ : ArrayView[String] = [],
  initial_notes~ : Array[String] = [],
  clock~ : &@okf.Clock = @okf.FixedClock(
    @okf.Instant::parse("2026-01-01T00:00:00Z").unwrap(),
  ),
  inject_error? : (String) -> @scoring.ScoringError?,
  problem_sources~ : ProblemSources = ProblemSources(),
) -> WorkspaceScorecards raise @scoring.ScoringError {
  let notes : Array[String] = []
  for n in initial_notes {
    notes.push(n)
  }
  for n in workflow.notes {
    notes.push(n)
  }
  let compiled_opt : @rego.CompiledPolicy? = Some(
    @rego.compile_sources([default_rego_gate_policy]),
  ) catch {
    err => {
      notes.push("Rego gate policy failed to compile: \{err}")
      None
    }
  }
  if compiled_opt is Some(_) {
    notes.push("Evaluated transition gates with Rego v1 package mc.gates.")
  }

  // Step 1 & 2: Build each document's ResourceView ONCE for this request
  // (reusing any precomputed views supplied by the caller).
  let view_cache : Map[String, (@text.DocumentText, @view.ResourceView)] = Map([])
  let all_views : Array[@view.ResourceView] = []
  if precomputed_views is Some(pre) {
    for rel, pair in pre {
      view_cache[rel] = pair
      all_views.push(pair.1)
    }
  }
  let designs = workspace_designs(bundles)
  let build_or_get_view = (
    rel_path : String,
    raw_text : String,
    plan : @packs.RulePlan,
    bundle : @okf.Bundle?,
    doc : @okf.Document?,
  ) => {
    match view_cache.get(rel_path) {
      Some(pair) => pair
      None => {
        let text = @text.document_text(raw_text)
        let subject = match subjects.bind(m => m.get(rel_path)) {
          Some(s) => s
          None => make_unbound_subject(rel_path)
        }
        let caller_facts : Array[(@view.Fact, @view.FactOrigin)] = match
          live_intent_id_for_path(workspace, rel_path, designs?) {
          Some(id) =>
            match
              (Some(@scoring.ContainerRef(id=Show::to_string(id))) catch {
                _ => None
              }) {
              Some(container) => [@scoring.containment_fact(container)]
              None => []
            }
          None => []
        }
        let extra_cls = extra_classifiers_from_plan(
          plan,
          bundle?,
          doc?,
          limits~,
          include_openspec=should_include_openspec_classifiers(
            rel_path,
            bundle?,
          ),
        )
        let ctx = ViewContext(
          subject~,
          classifiers=extra_cls[:],
          lexicon?,
          caller_facts=caller_facts[:],
          limits~,
          classifier_mode=PlanOrdered,
        )
        let view = match
          (Some(resource_view_of(text, ctx)) catch { _ => None }) {
          Some(out) => out.view
          None => {
            let empty_ol = @view.Outline::empty_for(text)
            @view.build_view(subject~, text~, outline=empty_ol) catch {
              _ => abort("empty fallback view failed")
            }
          }
        }
        let entry = (text, view)
        view_cache[rel_path] = entry
        all_views.push(view)
        entry
      }
    }
  }

  // Pre-build views for every bundle document and stray document once.
  for b_in in bundles {
    for doc in b_in.bundle.documents() {
      let rel = doc.store_path().to_string()
      build_or_get_view(
        rel,
        doc.text(),
        b_in.plan,
        Some(b_in.bundle),
        Some(doc),
      )
      |> ignore
    }
  }
  let stray_entries : Array[
    (@okf.StorePath, @view.ResourceView, @text.DocumentText),
  ] = []
  for pair in stray_docs {
    let (rel, raw_text) = pair
    if !view_cache.contains(rel) {
      let (text, view) = build_or_get_view(rel, raw_text, root_plan, None, None)
      if (Some(@okf.StorePath(rel)) catch { _ => None }) is Some(sp) {
        stray_entries.push((sp, view, text))
      }
    }
  }

  // Step 3 & 4: Validate each bundle with its plan (reusing cached views) and
  // score every document.
  let doc_cards : Map[
    String,
    (@scoring.Scorecard, @packs.RulePlan, Array[String]),
  ] = Map([])
  let validations : Array[ValidationFindings] = []
  let plan_problems : Array[RulePlanProblemInput] = problem_sources.plan_problems
    .iter()
    .collect()
  for b_in in bundles {
    let knowledge = @okf.Knowledge([b_in.bundle])
    let lookup_view = (b : @okf.Bundle, d : @okf.Document) => {
      let rel = d.store_path().to_string()
      build_or_get_view(rel, d.text(), b_in.plan, Some(b), Some(d)).1
    }
    let validation = b_in.plan.validate_with_selections(
      knowledge,
      clock,
      views=lookup_view,
    )
    let all_findings = validation.report().findings()
    validations.push(
      ValidationFindings::of_bundle(
        all_findings,
        bundle=b_in.bundle,
        plan=b_in.plan,
        index_file=b_in.index_rel,
      ),
    )
    for problem in b_in.plan.problems() {
      plan_problems.push(Merge(problem))
    }
    let merge_probs = format_plan_merge_problems(b_in.plan)
    for f in all_findings {
      if f.rule == @packs.rule_pack_invalid() {
        let where_ = match f.subject.path_text() {
          Some(p) => " (\{p})"
          None => ""
        }
        let msg = "\{f.rule}\{where_}: \{f.message}"
        if !merge_probs.contains(msg) {
          merge_probs.push(msg)
        }
      }
    }
    for ep in b_in.extra_problems {
      merge_probs.push(ep)
    }
    for doc in b_in.bundle.documents() {
      let rel = doc.store_path().to_string()
      let (text, view) = build_or_get_view(
        rel,
        doc.text(),
        b_in.plan,
        Some(b_in.bundle),
        Some(doc),
      )
      let key = @okf.DocKey::of(b_in.bundle, doc)
      let selections = validation.selections_for(key)
      let doc_findings = all_findings
        .iter()
        .filter(f => {
          match f.subject {
            InBundle(bl, bp) => bl == b_in.bundle.label() && bp == doc.path()
            Stray(sp) => sp == doc.store_path()
            ProfileSubject(_) | ConfigSubject | PackSubject(_) => true
          }
        })
        .collect()
      let card = score_with_hook(
        b_in.plan,
        view,
        text,
        doc_findings[:],
        selections,
        rel,
        inject_error,
      )
      doc_cards[rel] = (card, b_in.plan, merge_probs)
    }
  }

  // Validate and score stray documents (outside every bundle) with root_plan.
  if !stray_entries.is_empty() {
    let empty_knowledge = @okf.Knowledge([])
    let stray_validation = root_plan.validate_with_selections(
      empty_knowledge,
      clock,
      strays=stray_entries[:],
    )
    let stray_all_findings = stray_validation.report().findings()
    let root_merge_probs = format_plan_merge_problems(root_plan)
    for ep in root_extra_problems {
      root_merge_probs.push(ep)
    }
    for entry in stray_entries {
      let (sp, view, text) = entry
      let rel = sp.to_string()
      let selections = stray_validation.selections_for_stray(sp)
      let doc_findings = stray_all_findings
        .iter()
        .filter(f => {
          match f.subject {
            Stray(p) => p == sp
            ProfileSubject(_) | ConfigSubject | PackSubject(_) => true
            InBundle(_, _) => false
          }
        })
        .collect()
      let card = score_with_hook(
        root_plan,
        view,
        text,
        doc_findings[:],
        selections,
        rel,
        inject_error,
      )
      doc_cards[rel] = (card, root_plan, root_merge_probs)
    }
  }

  // Step 5 & 6: Score live intent items (via members_of) and workspace container.
  let root_rubric = @scoring.Rubric::of_plan(root_plan)
  let root_plan_problems = plan_rule_problems_of(root_plan)
  let root_merge_probs = format_plan_merge_problems(root_plan)
  for ep in root_extra_problems {
    root_merge_probs.push(ep)
  }

  let evals : Array[@app.WireItemEvaluation] = []
  let kind_label = artifact_kind_labels(dict)
  let contract_time = clock.now()
  // The IRI of the subject of the resource view that the evaluation has for
  // a document, and the IRI of an unbound subject for a document without one.
  let subject_iri = (path : String) => {
    match view_cache.get(path) {
      Some((_, view)) => view.subject().iri()
      None => make_unbound_subject(path).iri()
    }
  }
  let item_cards : Array[@scoring.Scorecard] = []
  let item_replies : Map[String, @app.ScorecardReply] = Map([])
  let container_by_item : Map[String, @app.WireContainerSummary] = Map([])

  for item in intent.items {
    let container = @scoring.ContainerRef(id=item.id, label=item.slug) catch {
      err => raise @scoring.ScoringError::InvalidContainer(err)
    }
    let member_views = @scoring.members_of(container, all_views[:])
    let member_cards : Array[@scoring.Scorecard] = []
    let scored_member_paths : Map[String, Bool] = Map([])
    for mv in member_views {
      let mpath = match mv.subject().location() {
        InWorkspace(wp) => wp.to_text()
      }
      if doc_cards.get(mpath) is Some((mc, _, _)) {
        member_cards.push(mc)
        scored_member_paths[mpath] = true
      }
    }
    let item_plan_problems = root_plan_problems.copy()
    let item_merge_probs = root_merge_probs.copy()
    for pdoc in item.packet.documents {
      if pdoc.path.has_suffix(".md") && !scored_member_paths.contains(pdoc.path) {
        let missing_msg = "reading packet document `\{pdoc.path}` was not loaded for scoring"
        item_plan_problems.push(
          @scoring.RuleProblem::of_plan_problem(
            @packs.PlanProblem(file=pdoc.path, reason=missing_msg),
          ),
        )
        if !item_merge_probs.contains(missing_msg) {
          item_merge_probs.push(missing_msg)
        }
      }
    }
    let item_card = @scoring.score_container(
      root_rubric,
      container,
      member_cards[:],
      [],
      item_plan_problems[:],
    )
    item_cards.push(item_card)
    item_replies[item.id] = scorecard_to_wire(
      target=Item(item_id=item.id),
      card=item_card,
      rubric=root_rubric,
      problems=item_merge_probs[:],
    )
    container_by_item[item.id] = {
      item_id: item.id,
      label: item.slug,
      outcome: outcome_to_wire(item_card.outcome),
      member_count: item_card.scored_count,
      lowest_member_score: item_card.lowest.map(l => l.score.to_decimal()),
    }

    // Count Prose Term Audit findings affecting documents of this item.
    let mut item_audit_count = 0
    for f in dict.findings {
      if item.packet.documents.iter().any(d => d.path == f.document_path) {
        item_audit_count += 1
      }
    }

    let rego_input = rego_gate_input_of(
      item, item_card, workflow, item_audit_count,
    )
    let (score_ok, err_ok, art_ok, dict_ok, tasks_ok, allow_ok) = match
      compiled_opt {
      Some(compiled) =>
        (
          eval_rego_bool(
            compiled,
            ["mc", "gates", "score_floor_ok"],
            rego_input,
          ),
          eval_rego_bool(
            compiled,
            ["mc", "gates", "error_findings_ok"],
            rego_input,
          ),
          eval_rego_bool(compiled, ["mc", "gates", "artifacts_ok"], rego_input),
          eval_rego_bool(
            compiled,
            ["mc", "gates", "dictionary_clean"],
            rego_input,
          ),
          eval_rego_bool(compiled, ["mc", "gates", "tasks_ok"], rego_input),
          eval_rego_bool(compiled, ["mc", "gates", "allow"], rego_input),
        )
      None => (false, false, false, false, false, false)
    }

    let floor_detail = match item_card.outcome {
      Scored(score, _) => "\{score} vs floor >= \{workflow.score_floor()}"
      Unscored => "no score"
    }
    let err_count = item_card.error_findings
    let rp_count = item_card.rule_problems.length()
    let err_detail = "\{err_count} error finding(s), \{rp_count} rule problem(s)"

    let gates : Array[@app.WireGateCheck] = [
      {
        name: "Scorecard Floor",
        source: "Rego",
        passed: score_ok,
        detail: floor_detail,
      },
      {
        name: "Error Findings",
        source: "Rego",
        passed: err_ok,
        detail: err_detail,
      },
      {
        name: "Reading Packet Artifacts",
        source: "Rego",
        passed: art_ok,
        detail: "\{item.packet.documents.length()} artifact(s) present (min 2)",
      },
      {
        name: "Data Dictionary Hygiene",
        source: "Rego + RDF",
        passed: dict_ok,
        detail: if dict_ok {
          "0 open Prose Term Audit findings"
        } else {
          "\{item_audit_count} open Prose Term Audit finding(s)"
        },
      },
      {
        name: "Task Completion",
        source: "Rego",
        passed: tasks_ok,
        detail: "\{item.task_progress.completed}/\{item.task_progress.total} tasks completed",
      },
    ]

    let wire_docs : Array[@app.WireDocumentScorecard] = []
    for doc in item.packet.documents {
      match doc_cards.get(doc.path) {
        Some((dc, _, _)) =>
          wire_docs.push({
            document_path: doc.path,
            outcome: outcome_to_wire(dc.outcome),
            findings: all_scored_findings_of_doc(dc, doc.path),
          })
        None =>
          wire_docs.push({
            document_path: doc.path,
            outcome: Unscored,
            findings: [],
          })
      }
    }

    let packet_facts = packet_artifact_facts(
      item,
      subject_iri~,
      observed=contract_time,
    )
    let (scored_flag, item_score_dec) : (Bool, @numerics.Decimal?) = match
      item_card.outcome {
      Scored(score, _) => (true, Some(score.to_decimal()))
      Unscored => (false, None)
    }
    let gate_facts : @app.WireRegoGateFacts = {
      scored: scored_flag,
      score: item_score_dec,
      lowest_member_score: item_card.lowest.map(l => l.score.to_decimal()),
      member_count: item_card.scored_count,
      error_findings: item_card.error_findings,
      rule_problems: item_card.rule_problems.length(),
      min_scorecard: workflow.score_floor(),
      stage: item.stage,
      artifact_count: item.packet.documents.length(),
      tasks_completed: item.task_progress.completed,
      tasks_total: item.task_progress.total,
      audit_findings: item_audit_count,
      require_security_gate: workflow.security_gate(),
    }
    evals.push({
      item_id: item.id,
      slug: item.slug,
      stage: item.stage,
      outcome: outcome_to_wire(item_card.outcome),
      lowest_member_score: item_card.lowest.map(l => l.score.to_decimal()),
      member_count: item_card.scored_count,
      error_findings: item_card.error_findings,
      rule_problems: item_card.rule_problems.length(),
      rubric_digest: item_card.rubric_digest.to_string(),
      next_stage: workflow.next_stage(item.stage),
      gates_passed: allow_ok,
      gates: ReadOnlyArray::from_array(gates),
      documents: ReadOnlyArray::from_array(wire_docs),
      contract: workflow.item_contract(
        item,
        facts=packet_facts[:],
        time=contract_time,
        label=kind_label,
      ),
      gate_facts: Some(gate_facts),
    })
  }

  let ws_container = @scoring.ContainerRef(
    id=workspace.to_string(),
    label="Workspace",
  ) catch {
    _ => abort("workspace id is non-empty")
  }
  let ws_card = @scoring.score_container(
    root_rubric,
    ws_container,
    item_cards[:],
    [],
    root_plan_problems[:],
  )
  let workspace_reply = scorecard_to_wire(
    target=Workspace,
    card=ws_card,
    rubric=root_rubric,
    problems=root_merge_probs[:],
  )

  // Build document replies with container summaries where applicable.
  let doc_replies : Map[String, @app.ScorecardReply] = Map([])
  for rel, triple in doc_cards {
    let (card, plan, probs) = triple
    let container = match live_intent_id_for_path(workspace, rel, designs?) {
      Some(id) => container_by_item.get(Show::to_string(id))
      None => None
    }
    doc_replies[rel] = scorecard_to_wire(
      target=Document(path=rel),
      card~,
      rubric=@scoring.Rubric::of_plan(plan),
      container?,
      problems=probs[:],
    )
  }

  let sdlc : @app.WorkspaceSdlc = {
    workspace,
    rollup_outcome: outcome_to_wire(ws_card.outcome),
    workflow: workflow.config_to_wire(),
    effective_workflow: workflow.to_wire(label=kind_label),
    evaluations: ReadOnlyArray::from_array(evals),
    policy_notes: ReadOnlyArray::from_array(notes),
  }

  // Step 7: the list of the problems of the workspace. The validation of the
  // policy root has no document, so it reports the findings that are about no
  // document also for a workspace with no bundle. Its knowledge has the paths
  // of the Markdown files outside the bundles, as the validation of
  // `read_rule_plan` has, so it reports the findings of these files.
  let outside_bundles : Array[@okf.StorePath] = []
  for path in problem_sources.stray_paths {
    if (Some(@okf.StorePath(path)) catch { _ => None }) is Some(store_path) {
      outside_bundles.push(store_path)
    }
  }
  let root_validation = root_plan.validate_with_selections(
    @okf.Knowledge([], strays=outside_bundles[:]),
    clock,
  )
  validations.push(
    ValidationFindings::of_policy_root(
      root_validation.report().findings(),
      plan=root_plan,
      config_file=problem_sources.root_config_file,
    ),
  )
  for problem in root_plan.problems() {
    plan_problems.push(Merge(problem))
  }
  let problems = problems_of(
    workspace~,
    inputs=ProblemInputs(
      validations=ReadOnlyArray::from_array(validations),
      plan_problems=ReadOnlyArray::from_array(plan_problems),
      configuration=problem_sources.configuration,
      scan_limits=problem_sources.scan_limits,
      term_audit=dict.findings,
      workflow_name=Some(sdlc.effective_workflow.name),
      workflow_problems=sdlc.effective_workflow.problems,
      unloaded_workflow_file=workflow.unloaded_policy_file,
      host_roots=problem_sources.host_roots,
    ),
  )
  { sdlc, workspace_reply, item_replies, doc_replies, problems, }
}

///|
/// Convenience wrapper for pure unit tests and default evaluations: builds an
/// OpenSpec bundle from `docs` (or from `intent.items` packet documents when
/// `docs` is omitted) and runs `evaluate_workspace_scorecards` with the default
/// server policy root (`openspec`, `openspec-quality`, `dictionary`). The list
/// of problems of the result uses `problem_sources` when the caller gives it.
pub fn evaluate_sdlc_pure(
  workspace : @app.WorkspaceId,
  intent : @app.WorkspaceIntent,
  dict : @app.WorkspaceDictionary,
  workflow : WorkspaceWorkflow,
  docs~ : ArrayView[(String, String)] = [],
  settings~ : @packs.KbSettings = @packs.KbSettings::empty(),
  loaded_root_sources~ : Map[String, @packs.RuleSource] = Map([]),
  config_failure? : (String, String),
  lexicon? : @ears.Lexicon,
  initial_notes~ : Array[String] = [],
  inject_error? : (String) -> @scoring.ScoringError?,
  problem_sources? : ProblemSources,
) -> WorkspaceScorecards raise @scoring.ScoringError {
  let all_docs : Array[(String, String)] = []
  let seen : Map[String, Bool] = Map([])
  for pair in docs {
    if !seen.contains(pair.0) {
      seen[pair.0] = true
      all_docs.push(pair)
    }
  }
  for item in intent.items {
    for d in item.packet.documents {
      if !seen.contains(d.path) {
        seen[d.path] = true
        all_docs.push((d.path, d.source_lines.iter().collect().join("\n")))
      }
    }
  }
  let openspec = @openspec.OpenSpecProfile(lexicon?)
  let dictionary = DictionaryProfile::of_workspace(dict, intent)
  let effective_settings = match config_failure {
    Some(_) => @packs.KbSettings::empty()
    None => settings
  }
  let policy = build_server_policy_layer(
    effective_settings,
    openspec~,
    dictionary~,
    loaded_root_sources~,
  )
  let mut root_plan = @packs.RulePlan::merge([], policy, [])
  if config_failure is Some((file, reason)) {
    root_plan = root_plan.with_configuration_problem(file, reason)
  }
  let bundles : Array[ScoringBundleInput] = []
  let openspec_files = all_docs
    .iter()
    .filter(p => p.0.has_prefix("openspec/"))
    .collect()
  if !openspec_files.is_empty() {
    if (Some(@okf.DocumentSet::of_texts(openspec_files[:])) catch { _ => None })
      is Some(set) {
      if (Some(
          @knowledge.load_bundle(
            set,
            root=@okf.StoreDir("openspec"),
            label=@okf.BundleLabel("openspec") catch {
              _ => abort("openspec is a valid BundleLabel")
            },
            profiles=[openspec],
          ),
        ) catch {
          _ => None
        })
        is Some(os_bundle) {
        bundles.push(
          ScoringBundleInput(
            root_rel="openspec",
            bundle=os_bundle,
            plan=root_plan,
          ),
        )
      }
    }
  }
  let stray_docs = all_docs
    .iter()
    .filter(p => !p.0.has_prefix("openspec/"))
    .collect()
  evaluate_workspace_scorecards(
    workspace~,
    intent~,
    dict~,
    workflow~,
    root_plan~,
    bundles=bundles[:],
    stray_docs=stray_docs[:],
    lexicon?,
    initial_notes~,
    inject_error?,
    // Without sources from the caller, the list of problems has the documents
    // outside `openspec/` as the Markdown files outside the bundles.
    problem_sources=match problem_sources {
      Some(sources) => sources
      None =>
        ProblemSources(
          stray_paths=ReadOnlyArray::from_array(
            stray_docs.iter().map(pair => pair.0).collect(),
          ),
        )
    },
  )
}
