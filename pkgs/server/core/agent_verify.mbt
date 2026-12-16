// Pure four-target post-turn authoring verification:
// - Coherent before/after document & finding workspace-overlay scoring using
//   the Wave B/C `evaluate_workspace_scorecards` pipeline (`AuthorDocument` &
//   `ResolveFindings`), including moved-finding matching and exact decimal
//   `ScoreDelta`.
// - Bounded Rego rule-pack / policy verification reusing
//   `evaluate_policy_file_input` (`AuthorRegoRule`), preserving `NoTests`,
//   `SkippedOnly`, `BudgetTruncated`, `SuiteError`, and `PlanRefusal`.
// - Honest RDF/SKOS Data Dictionary verification (`AuthorDataDictionary`) with
//   explicit `ShaclConformanceNotEvaluated` reporting.
// - Pre/post file manifest diffing for `WorkspaceWrite` / `IsolatedWorktree`.

///|
/// Outcome returned by pure authoring verification: the report DTO plus the
/// resulting replayable `ProposalAdmissionStateDto` (for `ReadOnly` proposals).
#derive(Eq, Debug)
pub(all) struct AuthoringVerificationOutcome {
  report : @app.AgentVerificationReportDto
  admission : @app.ProposalAdmissionStateDto
}

///|
pub extend AuthoringVerificationOutcome with Eq::{not_equal, equal}

///|
pub extend AuthoringVerificationOutcome with @debug.Debug::{to_repr}

///|
/// Normalized finding key `(rule_id, subject_key, message)` independent of raw
/// line numbers so moved findings within the same part match cleanly across
/// edits while findings moving to a different part are distinguished.
fn finding_identity_key(
  subject_key : String,
  f : @app.WireScoreFinding,
) -> String {
  "\{f.rule}|\{subject_key}|\{f.message}"
}

///|
fn count_reply_finding_keys(reply : @app.ScorecardReply) -> Map[String, Int32] {
  let counts : Map[String, Int32] = Map([])
  // Track exact finding occurrences already attributed to a scored part entry
  // so document-level findings are counted symmetrically without double-counting.
  let entry_seen : Map[String, Int32] = Map([])
  let exact_key = (f : @app.WireScoreFinding) => {
    let ln = match f.line {
      Some(l) => l.to_string()
      None => "-"
    }
    "\{f.rule}|\{ln}|\{f.message}"
  }
  for entry in reply.entries {
    for f in entry.findings {
      let k = finding_identity_key(entry.label, f)
      counts[k] = counts.get(k).unwrap_or(0) + 1
      let ek = exact_key(f)
      entry_seen[ek] = entry_seen.get(ek).unwrap_or(0) + 1
    }
  }
  for f in reply.findings {
    let ek = exact_key(f)
    let rem = entry_seen.get(ek).unwrap_or(0)
    if rem > 0 {
      entry_seen[ek] = rem - 1
    } else {
      let subject = f.document_path.unwrap_or("")
      let k = finding_identity_key(subject, f)
      counts[k] = counts.get(k).unwrap_or(0) + 1
    }
  }
  counts
}

///|
fn diff_finding_multisets(
  before : @app.ScorecardReply,
  after : @app.ScorecardReply,
) -> (Int32, Int32) {
  let b_map = count_reply_finding_keys(before)
  let a_map = count_reply_finding_keys(after)
  let mut resolved = 0
  b_map.each((k, b_cnt) => {
    let a_cnt = a_map.get(k).unwrap_or(0)
    if b_cnt > a_cnt {
      resolved += b_cnt - a_cnt
    }
  })
  let mut added = 0
  a_map.each((k, a_cnt) => {
    let b_cnt = b_map.get(k).unwrap_or(0)
    if a_cnt > b_cnt {
      added += a_cnt - b_cnt
    }
  })
  (resolved, added)
}

///|
/// Pure helper resolving a `FindingRef` against a document's `ScorecardReply`
/// and raw text, returning the exact matching `ResolvedFindingContext` (or
/// `None` if no matching finding occurrence exists).
pub fn resolve_finding_ref_in_scorecard(
  reply : @app.ScorecardReply,
  document_text : String,
  rule_id~ : String,
  part_id_or_ordinal~ : String,
  occurrence_index~ : Int32,
) -> ResolvedFindingContext? {
  if occurrence_index < 0 {
    return None
  }
  let lines = document_text.split("\n").map(l => l.to_owned()).collect()
  let extract_excerpt = (line_opt : Int32?) => {
    match line_opt {
      Some(ln) if ln >= 1 && !lines.is_empty() => {
        let idx = ln - 1
        let start = if idx >= 3 { idx - 3 } else { 0 }
        let end_excl = if idx + 6 < lines.length() {
          idx + 6
        } else {
          lines.length()
        }
        let sb = StringBuilder()
        for i = start; i < end_excl; i = i + 1 {
          sb.write_string("\{i + 1}: \{lines[i]}\n")
        }
        sb.to_string()
      }
      _ => document_text
    }
  }
  // 1. Match unambiguous `"entry:<0-based-idx>"` first, then exact non-empty entry label
  //    for legacy/CLI callers. Never conflate 0-based and 1-based bare numeric indices.
  let matched_part : @app.WireScorecardEntry? = match
    part_id_or_ordinal.strip_prefix("entry:") {
    Some(raw_idx) => {
      let parsed : Int32? = Some(@string.parse_int(raw_idx.to_owned())) catch {
        _ => None
      }
      match parsed {
        Some(idx) if idx >= 0 && idx < reply.entries.length() =>
          Some(reply.entries[idx])
        _ => None
      }
    }
    None =>
      if part_id_or_ordinal.trim().is_empty() ||
        part_id_or_ordinal == "document" {
        None
      } else {
        let mut found : @app.WireScorecardEntry? = None
        for entry in reply.entries {
          if !entry.label.is_empty() && entry.label == part_id_or_ordinal {
            found = Some(entry)
            break
          }
        }
        found
      }
  }
  match matched_part {
    Some(entry) => {
      let mut seen = 0
      for f in entry.findings {
        if f.rule == rule_id {
          if seen == occurrence_index {
            let line_opt = match f.line {
              Some(l) => Some(l)
              None => entry.line
            }
            return Some(
              ResolvedFindingContext(
                rule_id=f.rule,
                part_label=entry.label,
                message=f.message,
                points=f.points,
                line=line_opt,
                part_excerpt=extract_excerpt(line_opt),
              ),
            )
          }
          seen += 1
        }
      }
    }
    None => ()
  }
  // 2. Fallback to document-level findings when part_id_or_ordinal is empty or "document".
  if part_id_or_ordinal.is_empty() || part_id_or_ordinal == "document" {
    let mut seen = 0
    for f in reply.findings {
      if f.rule == rule_id {
        if seen == occurrence_index {
          return Some(
            ResolvedFindingContext(
              rule_id=f.rule,
              part_label="document",
              message=f.message,
              points=f.points,
              line=f.line,
              part_excerpt=extract_excerpt(f.line),
            ),
          )
        }
        seen += 1
      }
    }
  }
  None
}

///|
/// Pure snapshot of one workspace bundle's source text files for coherent
/// before/after overlay verification.
pub struct OverlayBundleSnapshot {
  root_rel : String
  label : String
  files : ReadOnlyArray[(String, String)]
  plan : @packs.RulePlan
}

///|
pub fn OverlayBundleSnapshot::OverlayBundleSnapshot(
  root_rel~ : String,
  label~ : String,
  files~ : ArrayView[(String, String)],
  plan~ : @packs.RulePlan,
) -> OverlayBundleSnapshot {
  { root_rel, label, files: ReadOnlyArray::from_array(files.to_owned()), plan, }
}

///|
fn canonical_bundle_file_path(root_rel : String, raw_path : String) -> String {
  let prefix = if root_rel.is_empty() { "" } else { "\{root_rel}/" }
  if prefix.is_empty() || raw_path.has_prefix(prefix) {
    raw_path
  } else {
    "\{prefix}\{raw_path}"
  }
}

///|
fn overlay_bundle_files(
  snap : OverlayBundleSnapshot,
  edited_rel : String?,
  edited_content : String?,
) -> Array[(String, String)] {
  let out : Array[(String, String)] = []
  let mut replaced = false
  let prefix = if snap.root_rel.is_empty() { "" } else { "\{snap.root_rel}/" }
  for pair in snap.files {
    let full_rel = canonical_bundle_file_path(snap.root_rel, pair.0)
    match (edited_rel, edited_content) {
      (Some(target), Some(new_text)) if full_rel == target => {
        out.push((full_rel, new_text))
        replaced = true
      }
      _ => out.push((full_rel, pair.1))
    }
  }
  match (edited_rel, edited_content) {
    (Some(target), Some(new_text)) if !replaced =>
      if prefix.is_empty() || target.has_prefix(prefix) {
        out.push((target, new_text))
      }
    _ => ()
  }
  out
}

///|
fn build_scoring_bundle_from_files(
  snap : OverlayBundleSnapshot,
  files : Array[(String, String)],
  override_plan : @packs.RulePlan?,
  lexicon : @ears.Lexicon?,
) -> Result[ScoringBundleInput, String] {
  let set = @okf.DocumentSet::of_texts(files[:]) catch {
    err =>
      return Err(
        "Failed constructing overlay DocumentSet for bundle '\{snap.root_rel}': \{@debug.to_string(err)}",
      )
  }
  let label_str = if snap.label.is_empty() { "." } else { snap.label }
  let label = @okf.BundleLabel(label_str) catch {
    _ =>
      @okf.BundleLabel("workspace") catch {
        _ => abort("fallback bundle label is valid")
      }
  }
  let root = if snap.root_rel.is_empty() {
    @okf.StoreDir::root()
  } else {
    @okf.StoreDir(snap.root_rel) catch {
      _ => @okf.StoreDir::root()
    }
  }
  let plain = @okf.load_bundle(set, root~, label~)
  let bundle = if bundle_uses_openspec_profile(snap.root_rel, plain) {
    @knowledge.load_bundle(set, root~, label~, profiles=[
      @openspec.OpenSpecProfile(lexicon?),
    ])
  } else {
    plain
  }
  let plan = override_plan.unwrap_or(snap.plan)
  Ok(ScoringBundleInput(root_rel=snap.root_rel, bundle~, plan~))
}

///|
fn empty_workspace_intent(workspace : @app.WorkspaceId) -> @app.WorkspaceIntent {
  { workspace, items: [], specs: [], diagnostics: [], }
}

///|
fn empty_workspace_dictionary(
  workspace : @app.WorkspaceId,
) -> @app.WorkspaceDictionary {
  {
    workspace,
    graphs: [],
    concepts: [],
    findings: [],
    ambiguities: [],
    problems: [],
  }
}

///|
/// Runs coherent before/after workspace-overlay verification for
/// `AuthorDocument` and `ResolveFindings` using the exact Wave B/C
/// `evaluate_workspace_scorecards` pipeline.
///
/// - Overlays `(target_rel_path, proposed_content)` onto the frozen pre-turn
///   workspace bundle snapshot (optionally using `after_root_plan` /
///   `after_bundle_plans` when an edit modifies a rule pack or bundle `index.md`).
/// - Matches moved findings by `(rule_id, subject_key, message)`.
/// - Computes exact decimal `AgentScoreDeltaDto` (`after - before`) when both
///   before and after endpoints are `Scored`, and emits explicit unscored
///   diagnostics when either endpoint is `Unscored`.
pub fn verify_document_overlay(
  workspace~ : @app.WorkspaceId,
  target_rel_path~ : String,
  proposed_content~ : String,
  root_plan~ : @packs.RulePlan,
  after_root_plan~ : @packs.RulePlan? = None,
  bundles~ : ArrayView[OverlayBundleSnapshot],
  before_stray_text~ : String? = None,
  after_bundle_plans~ : Map[String, @packs.RulePlan] = Map([]),
  intent? : @app.WorkspaceIntent,
  dict? : @app.WorkspaceDictionary,
  workflow? : WorkspaceWorkflow,
  lexicon? : @ears.Lexicon,
  platform~ : Platform = Linux,
  clock~ : &@okf.Clock = @okf.FixedClock(
    @okf.Instant::parse("2026-01-01T00:00:00Z").unwrap(),
  ),
) -> AuthoringVerificationOutcome {
  let clean_target = (AuthoringRelPath(target_rel_path, platform) catch {
    err => {
      let msg = err.message()
      return {
        report: {
          status: Failed,
          checks: [
            {
              id: "document.path",
              domain: Okf,
              status: Failed,
              message: msg,
              path: Some(target_rel_path),
            },
          ],
          score_delta: None,
        },
        admission: BlockedByVerification(reason=msg),
      }
    }
  }).as_str()
  let before_inputs : Array[ScoringBundleInput] = []
  let after_inputs : Array[ScoringBundleInput] = []
  let mut target_in_bundle = false
  for snap in bundles {
    let b_files = overlay_bundle_files(snap, None, None)
    for pair in b_files {
      if pair.0 == clean_target {
        target_in_bundle = true
      }
    }
    let prefix = if snap.root_rel.is_empty() { "" } else { "\{snap.root_rel}/" }
    if prefix.is_empty() || clean_target.has_prefix(prefix) {
      target_in_bundle = true
    }
    match build_scoring_bundle_from_files(snap, b_files, None, lexicon) {
      Ok(bi) => before_inputs.push(bi)
      Err(msg) =>
        return {
          report: {
            status: Failed,
            checks: [
              {
                id: "okf.overlay_build",
                domain: Okf,
                status: Failed,
                message: msg,
                path: Some(clean_target),
              },
            ],
            score_delta: None,
          },
          admission: BlockedByVerification(reason=msg),
        }
    }
    let a_files = overlay_bundle_files(
      snap,
      Some(clean_target),
      Some(proposed_content),
    )
    match
      build_scoring_bundle_from_files(
        snap,
        a_files,
        after_bundle_plans.get(snap.root_rel),
        lexicon,
      ) {
      Ok(ai) => after_inputs.push(ai)
      Err(msg) =>
        return {
          report: {
            status: Failed,
            checks: [
              {
                id: "okf.overlay_build",
                domain: Okf,
                status: Failed,
                message: msg,
                path: Some(clean_target),
              },
            ],
            score_delta: None,
          },
          admission: BlockedByVerification(reason=msg),
        }
    }
  }
  let before_stray : Array[(String, String)] = []
  let after_stray : Array[(String, String)] = []
  if !target_in_bundle {
    if before_stray_text is Some(prev) {
      before_stray.push((clean_target, prev))
    }
    after_stray.push((clean_target, proposed_content))
  }
  let intent = intent.unwrap_or(empty_workspace_intent(workspace))
  let dict = dict.unwrap_or(empty_workspace_dictionary(workspace))
  let workflow = workflow.unwrap_or(WorkspaceWorkflow::default())
  let before_eval = evaluate_workspace_scorecards(
    workspace~,
    intent~,
    dict~,
    workflow~,
    root_plan~,
    bundles=before_inputs[:],
    stray_docs=before_stray[:],
    lexicon?,
    clock~,
  ) catch {
    err => {
      let msg = "Pre-turn scorecard evaluation failed: \{@debug.to_string(err)}"
      return {
        report: {
          status: Failed,
          checks: [
            {
              id: "rubric.before_evaluation",
              domain: Rubric,
              status: Failed,
              message: msg,
              path: Some(clean_target),
            },
          ],
          score_delta: None,
        },
        admission: BlockedByVerification(reason=msg),
      }
    }
  }
  let after_eval = evaluate_workspace_scorecards(
    workspace~,
    intent~,
    dict~,
    workflow~,
    root_plan=after_root_plan.unwrap_or(root_plan),
    bundles=after_inputs[:],
    stray_docs=after_stray[:],
    lexicon?,
    clock~,
  ) catch {
    err => {
      let msg = "Post-turn scorecard evaluation failed: \{@debug.to_string(err)}"
      return {
        report: {
          status: Failed,
          checks: [
            {
              id: "rubric.after_evaluation",
              domain: Rubric,
              status: Failed,
              message: msg,
              path: Some(clean_target),
            },
          ],
          score_delta: None,
        },
        admission: BlockedByVerification(reason=msg),
      }
    }
  }
  let before_doc = before_eval.doc_replies.get(clean_target)
  let after_doc = after_eval.doc_replies.get(clean_target)
  let checks : Array[@app.AgentVerificationCheckDto] = []
  let mut has_error = false
  let mut has_warning = false
  let score_delta : @app.AgentScoreDeltaDto? = match (before_doc, after_doc) {
    (Some(b_reply), Some(a_reply)) => {
      let (resolved, added) = diff_finding_multisets(b_reply, a_reply)
      // Inspect post-edit findings for blocking errors vs warnings.
      let mut err_count = 0
      let mut warn_count = 0
      for f in a_reply.findings {
        match f.severity {
          Error => err_count += 1
          Warning => warn_count += 1
          Info => ()
        }
      }
      if !a_reply.problems.is_empty() {
        has_error = true
        for prob in a_reply.problems {
          checks.push({
            id: "okf.rule_problem",
            domain: Okf,
            status: Failed,
            message: prob,
            path: Some(clean_target),
          })
        }
      }
      if err_count > 0 {
        has_error = true
        checks.push({
          id: "okf.findings",
          domain: Okf,
          status: Failed,
          message: "\{err_count} error finding(s) remain after overlay (\{resolved} resolved, \{added} new).",
          path: Some(clean_target),
        })
      } else if warn_count > 0 {
        has_warning = true
        checks.push({
          id: "okf.findings",
          domain: Okf,
          status: PassedWithWarnings,
          message: "0 errors, \{warn_count} warning(s) after overlay (\{resolved} resolved, \{added} new).",
          path: Some(clean_target),
        })
      } else {
        checks.push({
          id: "okf.findings",
          domain: Okf,
          status: Passed,
          message: "0 errors and 0 warnings after overlay (\{resolved} resolved, \{added} new).",
          path: Some(clean_target),
        })
      }
      match (b_reply.outcome, a_reply.outcome) {
        (Scored(score=b_score, ..), Scored(score=a_score, ..)) => {
          let delta_opt : @numerics.Decimal? = Some(a_score.sub(b_score)) catch {
            _ => None
          }
          match delta_opt {
            Some(delta_dec) => {
              checks.push({
                id: "rubric.score_delta",
                domain: Rubric,
                status: Passed,
                message: "Score changed from \{b_score.to_string()} to \{a_score.to_string()} (delta \{delta_dec.to_string()}).",
                path: Some(clean_target),
              })
              Some({
                before: b_score.to_string(),
                after: a_score.to_string(),
                delta: delta_dec.to_string(),
                resolved_findings: resolved,
                new_findings: added,
              })
            }
            None => {
              has_warning = true
              checks.push({
                id: "rubric.score_delta",
                domain: Rubric,
                status: PassedWithWarnings,
                message: "Exact decimal score delta exceeded precision limits.",
                path: Some(clean_target),
              })
              None
            }
          }
        }
        _ => {
          has_warning = true
          checks.push({
            id: "rubric.unscored",
            domain: Rubric,
            status: PassedWithWarnings,
            message: "One or both before/after scorecard endpoints are Unscored; no numeric score delta reported.",
            path: Some(clean_target),
          })
          None
        }
      }
    }
    (_, Some(a_reply)) => {
      // Newly created document with no pre-turn scorecard.
      let mut err_count = 0
      for f in a_reply.findings {
        if f.severity == Error {
          err_count += 1
        }
      }
      if err_count > 0 {
        has_error = true
        checks.push({
          id: "okf.findings",
          domain: Okf,
          status: Failed,
          message: "New document has \{err_count} error finding(s).",
          path: Some(clean_target),
        })
      } else {
        checks.push({
          id: "okf.findings",
          domain: Okf,
          status: Passed,
          message: "New document passed validation with 0 errors.",
          path: Some(clean_target),
        })
      }
      None
    }
    _ => {
      has_error = true
      checks.push({
        id: "okf.target_unscored",
        domain: Okf,
        status: Failed,
        message: "Target document '\{clean_target}' could not be evaluated by the workspace scorecard.",
        path: Some(clean_target),
      })
      None
    }
  }
  let status : @app.AgentVerificationStatusDto = if has_error {
    Failed
  } else if has_warning {
    PassedWithWarnings
  } else {
    Passed
  }
  let admission : @app.ProposalAdmissionStateDto = if has_error {
    BlockedByVerification(
      reason="Document verification reported blocking error findings.",
    )
  } else {
    Eligible
  }
  { report: { status, checks, score_delta, }, admission, }
}

///|
/// Verifies an `AuthorRegoRule` proposal by running the exact Wave B/C
/// `evaluate_policy_file_input` admission + bounded test-suite evaluator.
///
/// Guarantees:
/// - `TooLarge` / admission refusal / compile error / `SuiteError` / failing
///   tests / `BudgetTruncated` (`LimitReached`) -> `Failed` +
///   `BlockedByVerification` (NEVER reported as a verified pass).
/// - `NoTests` and `SkippedOnly` -> `PassedWithWarnings` with explicit status
///   check IDs (`rego.tests.no_tests` / `rego.tests.skipped_only`), never a
///   silent verified `Passed`.
pub fn verify_rego_rule_overlay(
  policy_input : PolicyFileInput,
  limits~ : RulePlanLimits = RulePlanLimits::default(),
  clock~ : &@okf.Clock = @okf.FixedClock(
    @okf.Instant::parse("2026-01-01T00:00:00Z").unwrap(),
  ),
) -> AuthoringVerificationOutcome {
  let target_path = policy_input.path()
  let remaining_steps : Ref[Int64] = Ref(limits.max_rego_test_steps())
  let problems : Array[@app.WireRulePlanProblem] = []
  let omitted_keys : Array[String] = []
  let (_, wire_file) = evaluate_policy_file_input(
    target_path,
    policy_input,
    clock,
    remaining_steps,
    problems,
    omitted_keys,
    // A test case of a proposal runs without extensions, so a test case of a
    // pack that names an extension is an error (RUN-7).
    PackTestEnv::none(),
  )
  let checks : Array[@app.AgentVerificationCheckDto] = []
  match wire_file {
    TooLarge(path~, size_bytes~, limit_bytes~) => {
      let msg = "PlanRefusal: \{path} is \{size_bytes} bytes, exceeding admission limit of \{limit_bytes} bytes."
      checks.push({
        id: "rego.admission.too_large",
        domain: Rego,
        status: Failed,
        message: msg,
        path: Some(path),
      })
      return {
        report: { status: Failed, checks, score_delta: None, },
        admission: BlockedByVerification(reason=msg),
      }
    }
    Unreadable(path~, reason~) => {
      let msg = "PlanRefusal: \{path} unreadable: \{reason}"
      checks.push({
        id: "rego.admission.unreadable",
        domain: Rego,
        status: Failed,
        message: msg,
        path: Some(path),
      })
      return {
        report: { status: Failed, checks, score_delta: None, },
        admission: BlockedByVerification(reason=msg),
      }
    }
    Read(check~, tests~, ..) => {
      match check {
        Passed =>
          checks.push({
            id: "rego.compile",
            domain: Rego,
            status: Passed,
            message: "Rule pack / Rego policy parsed and compiled cleanly.",
            path: Some(target_path),
          })
        Failed(line~, message~) => {
          let msg = "Compile or admission failure on line \{line}: \{message}"
          checks.push({
            id: "rego.compile",
            domain: Rego,
            status: Failed,
            message: msg,
            path: Some(target_path),
          })
          return {
            report: { status: Failed, checks, score_delta: None, },
            admission: BlockedByVerification(reason=msg),
          }
        }
      }
      match tests {
        NoTests => {
          checks.push({
            id: "rego.tests.no_tests",
            domain: Rego,
            status: PassedWithWarnings,
            message: "NoTests: no sibling Rego test suite or pack fixtures were found.",
            path: Some(target_path),
          })
          {
            report: { status: PassedWithWarnings, checks, score_delta: None, },
            admission: Eligible,
          }
        }
        SuiteError(message~) => {
          let msg = "SuiteError: \{message}"
          checks.push({
            id: "rego.tests.suite_error",
            domain: Rego,
            status: Failed,
            message: msg,
            path: Some(target_path),
          })
          {
            report: { status: Failed, checks, score_delta: None, },
            admission: BlockedByVerification(reason=msg),
          }
        }
        NotRun(LimitReached) => {
          let msg = "BudgetTruncated: Rego test evaluation exceeded the configured step budget."
          checks.push({
            id: "rego.tests.budget_truncated",
            domain: Rego,
            status: Failed,
            message: msg,
            path: Some(target_path),
          })
          {
            report: { status: Failed, checks, score_delta: None, },
            admission: BlockedByVerification(reason=msg),
          }
        }
        NotRun(reason) => {
          let msg = "PlanRefusal: tests were not run (\{@debug.to_string(reason)})."
          checks.push({
            id: "rego.tests.not_run",
            domain: Rego,
            status: Failed,
            message: msg,
            path: Some(target_path),
          })
          {
            report: { status: Failed, checks, score_delta: None, },
            admission: BlockedByVerification(reason=msg),
          }
        }
        Ran(passed~, failed~, skipped~, errors~, not_run~) => {
          if not_run is Some(nr) {
            let msg = "BudgetTruncated: \{nr.count} test(s) were not run (\{@debug.to_string(nr.reason)})."
            checks.push({
              id: "rego.tests.budget_truncated",
              domain: Rego,
              status: Failed,
              message: msg,
              path: Some(target_path),
            })
            return {
              report: { status: Failed, checks, score_delta: None, },
              admission: BlockedByVerification(reason=msg),
            }
          }
          if failed > 0 || errors > 0 {
            let msg = "Rego test suite failed (\{passed} passed, \{failed} failed, \{errors} errors, \{skipped} skipped)."
            checks.push({
              id: "rego.tests.failed",
              domain: Rego,
              status: Failed,
              message: msg,
              path: Some(target_path),
            })
            return {
              report: { status: Failed, checks, score_delta: None, },
              admission: BlockedByVerification(reason=msg),
            }
          }
          if passed == 0 && skipped > 0 {
            checks.push({
              id: "rego.tests.skipped_only",
              domain: Rego,
              status: PassedWithWarnings,
              message: "SkippedOnly: all \{skipped} test(s) were skipped; no assertions executed.",
              path: Some(target_path),
            })
            return {
              report: { status: PassedWithWarnings, checks, score_delta: None, },
              admission: Eligible,
            }
          }
          let suite_status : @app.AgentVerificationStatusDto = if skipped > 0 {
            PassedWithWarnings
          } else {
            Passed
          }
          checks.push({
            id: "rego.tests.passed",
            domain: Rego,
            status: suite_status,
            message: "Rego tests passed (\{passed} passed, \{skipped} skipped).",
            path: Some(target_path),
          })
          {
            report: { status: suite_status, checks, score_delta: None, },
            admission: Eligible,
          }
        }
      }
    }
  }
}

///|
/// Verifies an `AuthorDataDictionary` proposal using `@rdf.parse_rdf`,
/// `@rdf.extract_vocabulary_terms`, and `audit_intent_prose`.
///
/// Always emits an explicit `ShaclConformanceNotEvaluated` check so users are
/// never led to believe full SHACL data-graph conformance ran in v1.
pub fn verify_data_dictionary_overlay(
  target_rel_path~ : String,
  proposed_content~ : String,
  intent~ : @app.WorkspaceIntent,
  platform~ : Platform = Linux,
) -> AuthoringVerificationOutcome {
  let clean_path = (AuthoringRelPath(target_rel_path, platform) catch {
    err => {
      let msg = err.message()
      return {
        report: {
          status: Failed,
          checks: [
            {
              id: "rdf.path",
              domain: Rdf,
              status: Failed,
              message: msg,
              path: Some(target_rel_path),
            },
          ],
          score_delta: None,
        },
        admission: BlockedByVerification(reason=msg),
      }
    }
  }).as_str()
  guard @rdf.RdfFormat::of_path(clean_path) is Some(format) else {
    let msg = "Unsupported RDF file extension for '\{clean_path}'."
    return {
      report: {
        status: Failed,
        checks: [
          {
            id: "rdf.format",
            domain: Rdf,
            status: Failed,
            message: msg,
            path: Some(clean_path),
          },
        ],
        score_delta: None,
      },
      admission: BlockedByVerification(reason=msg),
    }
  }
  let base_iri = @rdf.Iri("https://mission-control.local/dict/\{clean_path}") catch {
    _ =>
      @rdf.Iri("https://mission-control.local/dict/") catch {
        _ => abort("fallback dictionary base IRI is valid")
      }
  }
  let dataset = @rdf.parse_rdf(
    proposed_content,
    format,
    base=base_iri,
    contexts=@rdf.ContextDocuments::empty(),
  ) catch {
    err => {
      let msg = "RDF parse error on line \{err.line()}: \{err.message()}"
      return {
        report: {
          status: Failed,
          checks: [
            {
              id: "rdf.parse",
              domain: Rdf,
              status: Failed,
              message: msg,
              path: Some(clean_path),
            },
          ],
          score_delta: None,
        },
        admission: BlockedByVerification(reason=msg),
      }
    }
  }
  let terms = @rdf.extract_vocabulary_terms(dataset)
  let prefixes = local_dictionary_prefixes()
  let concepts : Array[@app.WireDictionaryConcept] = []
  for term in terms {
    let triples : Array[@rdf.Triple] = term
      .to_quads()
      .iter()
      .map(q => q.triple())
      .collect()
    let ro_triples = ReadOnlyArray::from_array(triples)
    concepts.push({
      iri: term.iri().as_str(),
      kind: term_kind_wire(term.kind()),
      source_graph: None,
      graph_id: "https://mission-control.local/dict/local",
      graph_name: "Local Dictionary",
      origin: Local,
      access: ReadWrite,
      pref_label: term.label(),
      definition: term.definition(),
      alt_labels: term.alt_labels(),
      deprecated: term.deprecated(),
      broader: ReadOnlyArray::from_array(
        term.broader().iter().map(i => i.as_str()).collect(),
      ),
      narrower: ReadOnlyArray::from_array(
        term.narrower().iter().map(i => i.as_str()).collect(),
      ),
      related: ReadOnlyArray::from_array(
        term.related().iter().map(i => i.as_str()).collect(),
      ),
      exact_matches: [],
      different_from: [],
      builtin_ancestor: None,
      constraints: ReadOnlyArray::from_array(
        term.constraints().iter().map(c => c.summary()).collect(),
      ),
      turtle: @rdf.serialize_turtle(ro_triples, prefixes~),
      jsonld: @rdf.serialize_jsonld(ro_triples, prefixes~),
    })
  }
  let replaced : Map[String, Array[String]] = Map([])
  collect_replacements(terms, replaced)
  let prose_findings = audit_intent_prose(
    ReadOnlyArray::from_array(concepts),
    intent,
    replaced_by=read_only_replacements(replaced),
  )
  let checks : Array[@app.AgentVerificationCheckDto] = [
    {
      id: "rdf.parse",
      domain: Rdf,
      status: Passed,
      message: "Parsed \{format} successfully (\{dataset.quads().length()} quad(s)).",
      path: Some(clean_path),
    },
    {
      id: "rdf.vocabulary_projection",
      domain: Rdf,
      status: Passed,
      message: "Projected \{terms.length()} vocabulary term(s) via pkgs/rdf.",
      path: Some(clean_path),
    },
    {
      id: "rdf.prose_audit",
      domain: Rdf,
      status: if prose_findings.is_empty() {
        Passed
      } else {
        PassedWithWarnings
      },
      message: "Prose terminology audit reported \{prose_findings.length()} finding(s).",
      path: Some(clean_path),
    },
    {
      id: "rdf.shacl_conformance_not_evaluated",
      domain: Rdf,
      status: PassedWithWarnings,
      message: "ShaclConformanceNotEvaluated: v1 validates RDF syntax, vocabulary projection, and prose terminology audit; full SHACL data-graph conformance is not evaluated.",
      path: Some(clean_path),
    },
  ]
  {
    report: { status: PassedWithWarnings, checks, score_delta: None, },
    admission: Eligible,
  }
}

///|
/// One observed file change detected between pre-turn and post-turn checkout
/// manifests (`WorkspaceWrite` / `IsolatedWorktree`).
#derive(Eq, Debug)
pub(all) enum ManifestFileChange {
  Added(path~ : String, fingerprint~ : String)
  Modified(
    path~ : String,
    before_fingerprint~ : String,
    after_fingerprint~ : String,
  )
  Deleted(path~ : String, fingerprint~ : String)
  Renamed(from_path~ : String, to_path~ : String, fingerprint~ : String)
}

///|
pub extend ManifestFileChange with Eq::{not_equal, equal}

///|
pub extend ManifestFileChange with @debug.Debug::{to_repr}

///|
/// Closed origin classification for a direct-write checkout manifest diff.
#derive(Eq, Debug)
pub(all) enum ManifestOrigin {
  ObservedWorkspaceChanges
  IsolatedWorktreeChanges
}

///|
pub extend ManifestOrigin with Eq::{not_equal, equal}

///|
pub extend ManifestOrigin with @debug.Debug::{to_repr}

///|
pub fn ManifestOrigin::label(self : ManifestOrigin) -> String {
  match self {
    ObservedWorkspaceChanges => "observed workspace changes"
    IsolatedWorktreeChanges => "isolated worktree changes"
  }
}

///|
/// Whether checkout manifest capture covered every eligible file or hit its
/// bounded scan limit.
#derive(Eq, Debug)
pub(all) enum ManifestScanStatus {
  Complete
  Truncated(limit~ : Int32)
}

///|
pub extend ManifestScanStatus with Eq::{not_equal, equal}

///|
pub extend ManifestScanStatus with @debug.Debug::{to_repr}

///|
/// Summary of observed workspace changes isolated from pre-existing dirty files.
#derive(Eq, Debug)
pub struct CheckoutManifestDiff {
  priv origin : ManifestOrigin
  priv status : ManifestScanStatus
  priv changes : ReadOnlyArray[ManifestFileChange]
}

///|
pub extend CheckoutManifestDiff with Eq::{not_equal, equal}

///|
pub extend CheckoutManifestDiff with @debug.Debug::{to_repr}

///|
pub fn CheckoutManifestDiff::CheckoutManifestDiff(
  origin~ : ManifestOrigin,
  status~ : ManifestScanStatus = Complete,
  changes~ : ArrayView[ManifestFileChange],
) -> CheckoutManifestDiff {
  { origin, status, changes: ReadOnlyArray::from_array(changes.to_owned()), }
}

///|
pub fn CheckoutManifestDiff::origin(
  self : CheckoutManifestDiff,
) -> ManifestOrigin {
  self.origin
}

///|
pub fn CheckoutManifestDiff::label(self : CheckoutManifestDiff) -> String {
  self.origin.label()
}

///|
pub fn CheckoutManifestDiff::status(
  self : CheckoutManifestDiff,
) -> ManifestScanStatus {
  self.status
}

///|
pub fn CheckoutManifestDiff::changes(
  self : CheckoutManifestDiff,
) -> ReadOnlyArray[ManifestFileChange] {
  self.changes
}

///|
/// Computes the deterministic diff between pre-turn and post-turn file
/// manifests (`relative_path -> raw_byte_fingerprint`), isolating changes made
/// during the turn from untouched pre-existing dirty files and pairing exact
/// fingerprint deletions + additions as `Renamed`.
pub fn diff_checkout_manifests(
  pre : Map[String, String],
  post : Map[String, String],
  origin~ : ManifestOrigin = ObservedWorkspaceChanges,
  status~ : ManifestScanStatus = Complete,
) -> CheckoutManifestDiff {
  let raw_added : Array[(String, String)] = []
  let raw_deleted : Array[(String, String)] = []
  let modified : Array[ManifestFileChange] = []
  let post_keys = post.keys().collect()
  post_keys.sort()
  for path in post_keys {
    guard post.get(path) is Some(after_fp) else { continue }
    match pre.get(path) {
      None => raw_added.push((path, after_fp))
      Some(before_fp) =>
        if before_fp != after_fp {
          modified.push(
            Modified(
              path~,
              before_fingerprint=before_fp,
              after_fingerprint=after_fp,
            ),
          )
        }
    }
  }
  let pre_keys = pre.keys().collect()
  pre_keys.sort()
  for path in pre_keys {
    if !post.contains(path) {
      if pre.get(path) is Some(before_fp) {
        raw_deleted.push((path, before_fp))
      }
    }
  }
  // Pair identical-fingerprint deletions with additions as renames.
  let matched_added : Map[Int32, Bool] = Map([])
  let out : Array[ManifestFileChange] = []
  for del in raw_deleted {
    let mut found_idx : Int32? = None
    for idx = 0; idx < raw_added.length(); idx = idx + 1 {
      if !matched_added.contains(idx) && raw_added[idx].1 == del.1 {
        found_idx = Some(idx)
        break
      }
    }
    match found_idx {
      Some(idx) => {
        matched_added[idx] = true
        out.push(
          Renamed(from_path=del.0, to_path=raw_added[idx].0, fingerprint=del.1),
        )
      }
      None => out.push(Deleted(path=del.0, fingerprint=del.1))
    }
  }
  for idx = 0; idx < raw_added.length(); idx = idx + 1 {
    if !matched_added.contains(idx) {
      out.push(Added(path=raw_added[idx].0, fingerprint=raw_added[idx].1))
    }
  }
  for m in modified {
    out.push(m)
  }
  CheckoutManifestDiff(origin~, status~, changes=out[:])
}
