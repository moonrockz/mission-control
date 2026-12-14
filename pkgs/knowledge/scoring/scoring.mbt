///|
/// Pure scoring core for OKF resources, scored parts, and containers.
///
/// Computes exact decimal scores, grades, scorecards, rule problems,
/// containment membership, and rubrics without I/O across all four targets
/// (`wasm`, `wasm-gc`, `js`, `native`).
pub let base_score_value : @numerics.Decimal = @numerics.Decimal::from_int(100)

///|
let zero_decimal : @numerics.Decimal = @numerics.Decimal::zero()

///|
let band_a_min : @numerics.Decimal = @numerics.Decimal::from_int(90)

///|
let band_b_min : @numerics.Decimal = @numerics.Decimal::from_int(80)

///|
let band_c_min : @numerics.Decimal = @numerics.Decimal::from_int(70)

///|
let band_d_min : @numerics.Decimal = @numerics.Decimal::from_int(60)

///|
/// Raised when constructing a `ContainerRef` from a blank identifier.
#derive(Eq, Debug)
pub(all) suberror ContainerRefError {
  BlankContainerId(String)
}

///|
pub impl Show for ContainerRefError with fn output(self, logger) {
  let BlankContainerId(raw) = self
  logger.write_string("container identifier `\{raw}` must not be blank")
}

///|
/// Raised when scoring cannot produce an exact scorecard.
#derive(Eq, Debug)
pub(all) suberror ScoringError {
  /// The supplied text does not match the fingerprint of the resource view.
  StaleView(
    target~ : String,
    expected~ : @text.Fingerprint,
    actual~ : @text.Fingerprint,
  )
  /// A decimal arithmetic operation failed (for example `TooManyDigits`).
  Arithmetic(target~ : String, error~ : @numerics.DecimalError)
  /// A container identifier was invalid (for example blank).
  InvalidContainer(ContainerRefError)
}

///|
pub impl Show for ScoringError with fn output(self, logger) {
  match self {
    StaleView(target~, expected~, actual~) =>
      logger.write_string(
        "cannot score `\{target}`: view fingerprint \{expected} does not match text fingerprint \{actual}",
      )
    Arithmetic(target~, error~) =>
      logger.write_string("cannot score `\{target}`: \{error}")
    InvalidContainer(err) =>
      logger.write_string("cannot score container: \{err}")
  }
}

///|
/// Executes every decimal arithmetic operation in scoring through one checked
/// boundary so `score_resource` and `score_container` never return a partial
/// score on arithmetic failure (SCORE-5).
fn checked_decimal(
  target : String,
  op : () -> @numerics.Decimal raise @numerics.DecimalError,
) -> @numerics.Decimal raise ScoringError {
  op() catch {
    error => raise ScoringError::Arithmetic(target~, error~)
  }
}

///|
/// Computes the exact sum of `values` and rounds `sum / count` in one single
/// operation to 2 decimal places, half away from zero (SCORE-5).
fn mean_rounded(
  target : String,
  values : ArrayView[@numerics.Decimal],
) -> @numerics.Decimal raise ScoringError {
  let mut sum = zero_decimal
  for v in values {
    sum = checked_decimal(target, () => sum.add(v))
  }
  let count = @numerics.Decimal::from_int(values.length())
  checked_decimal(target, () => sum.div_round(count, places=2))
}

///|
/// Subtracts `deduction` from `base`, clamping negative results to zero.
fn subtract_clamped(
  target : String,
  base : @numerics.Decimal,
  deduction : @numerics.Decimal,
) -> @numerics.Decimal raise ScoringError {
  let diff = checked_decimal(target, () => base.sub(deduction))
  if diff < zero_decimal {
    zero_decimal
  } else {
    diff
  }
}

///|
/// An exact score from 0 through 100 with at most 6 decimal places.
/// Has no `ToJson`; wire mappers convert it explicitly (SCORE-1, WIRE-1).
#derive(Eq, Compare, Hash, Debug)
struct Score {
  value : @numerics.Decimal
}

///|
/// The base score (100).
pub fn Score::base() -> Score {
  { value: base_score_value, }
}

///|
/// Zero score (0).
pub fn Score::zero() -> Score {
  { value: zero_decimal, }
}

///|
/// Converts an exact `Points` value (0..=100, <= 6 decimal places) into a `Score`.
pub fn Score::from_points(points : @knowledge.Points) -> Score {
  { value: points.to_decimal(), }
}

///|
fn Score::of_clamped(value : @numerics.Decimal) -> Score {
  if value < zero_decimal {
    { value: zero_decimal, }
  } else if value > base_score_value {
    { value: base_score_value, }
  } else {
    { value, }
  }
}

///|
/// The exact `Decimal` value of this score.
pub fn Score::to_decimal(self : Score) -> @numerics.Decimal {
  self.value
}

///|
/// Canonical plain decimal text of this score (never raises, no exponent).
pub fn Score::to_string(self : Score) -> String {
  self.value.to_string()
}

///|
pub impl Show for Score with fn output(self, logger) {
  logger.write_string(self.to_string())
}

///|
/// Letter grade assigned from an exact score against the rubric grade bands.
#derive(Eq, Compare, Hash, Debug)
pub(all) enum Grade {
  A
  B
  C
  D
  F
}

///|
/// The single-letter text of this grade (`A`, `B`, `C`, `D`, or `F`).
pub fn Grade::to_string(self : Grade) -> String {
  match self {
    A => "A"
    B => "B"
    C => "C"
    D => "D"
    F => "F"
  }
}

///|
pub impl Show for Grade with fn output(self, logger) {
  logger.write_string(self.to_string())
}

///|
/// Assigns a grade by comparing the exact score with the grade bands:
/// A from 90, B from 80, C from 70, D from 60, F below 60 (SCORE-5).
pub fn Grade::of_score(score : Score) -> Grade {
  let v = score.value
  if v >= band_a_min {
    A
  } else if v >= band_b_min {
    B
  } else if v >= band_c_min {
    C
  } else if v >= band_d_min {
    D
  } else {
    F
  }
}

///|
/// One band of the rubric grade scale.
#derive(Eq, Debug)
pub struct GradeBand {
  grade : Grade
  min_score : Score
}

///|
/// The standard Mission Control grade bands (single source of truth).
pub fn default_grade_bands() -> ReadOnlyArray[GradeBand] {
  [
    { grade: A, min_score: { value: band_a_min, }, },
    { grade: B, min_score: { value: band_b_min, }, },
    { grade: C, min_score: { value: band_c_min, }, },
    { grade: D, min_score: { value: band_d_min, }, },
    { grade: F, min_score: { value: zero_decimal, }, },
  ]
}

///|
/// Whether a target has a score or no scoring rule applied to it (SCORE-4).
#derive(Eq, Debug)
pub(all) enum Outcome {
  Scored(Score, Grade)
  Unscored
}

///|
/// The opaque identifier and display label of a container (such as a live
/// intent item or workspace).
#derive(Eq, Compare, Hash, Debug)
struct ContainerRef {
  id : String
  label : String
}

///|
/// Constructs a `ContainerRef` from a non-blank container identifier and an
/// optional display label (defaulting to `id`).
pub fn ContainerRef::ContainerRef(
  id~ : String,
  label? : String,
) -> ContainerRef raise ContainerRefError {
  let trimmed = id.trim(chars=" \t\r\n").to_owned()
  guard !trimmed.is_empty() else { raise BlankContainerId(id) }
  let disp = match label {
    Some(l) if !l.trim(chars=" \t\r\n").is_empty() => l
    _ => trimmed
  }
  { id: trimmed, label: disp, }
}

///|
/// The container identifier (for example an `IntentId` URN).
pub fn ContainerRef::id(self : ContainerRef) -> String {
  self.id
}

///|
/// Display label of the container.
pub fn ContainerRef::label(self : ContainerRef) -> String {
  self.label
}

///|
/// What a scorecard is about: a resource or a container.
#derive(Eq, Compare, Hash, Debug)
pub(all) enum ScoreTarget {
  Resource(@view.Subject)
  Container(ContainerRef)
}

///|
fn ScoreTarget::display_name(self : ScoreTarget) -> String {
  match self {
    Resource(subject) => "\{subject.workspace_path()}"
    Container(c) => c.label
  }
}

///|
/// The fact key used for built-in containment facts (`urn:mc:fact:member-of`).
pub fn containment_fact_key() -> @view.FactKey {
  @view.FactKey::FactKey("member-of") catch {
    _ => abort("`member-of` is always a valid fact key")
  }
}

///|
/// Creates the built-in `member-of` containment fact on the full resource for
/// `container` (CONT-1).
pub fn containment_fact(
  container : ContainerRef,
) -> (@view.Fact, @view.FactOrigin) {
  (
    @view.Fact(
      target=@view.Target::Whole,
      key=containment_fact_key(),
      value=container.id,
    ),
    @view.FactOrigin::BuiltIn,
  )
}

///|
/// Returns the resource views that have a built-in `member-of` fact naming
/// `container`, in canonical subject order (CONT-1). Facts from frontmatter or
/// any non-built-in origin are ignored.
pub fn members_of(
  container : ContainerRef,
  views : ArrayView[@view.ResourceView],
) -> Array[@view.ResourceView] {
  let key = containment_fact_key()
  let out : Array[@view.ResourceView] = []
  for view in views {
    let origins = view.origins_of(@view.Target::Whole, key, container.id)
    if origins.iter().any(o => o is @view.FactOrigin::BuiltIn) {
      out.push(view)
    }
  }
  out.sort_by((a, b) => a.subject().compare(b.subject()))
  out
}

///|
/// A finding annotated with the points it costs on its target.
#derive(Eq, Debug)
pub struct ScoredFinding {
  rule : @knowledge.RuleName
  severity : @knowledge.Severity
  points : @knowledge.Points
  line : Int32?
  part : @view.PartKey?
  message : String
}

///|
fn severity_rank(s : @knowledge.Severity) -> Int32 {
  match s {
    Error => 0
    Warning => 1
    Info => 2
  }
}

///|
fn compare_scored_findings(a : ScoredFinding, b : ScoredFinding) -> Int32 {
  let c = severity_rank(a.severity).compare(severity_rank(b.severity))
  if c != 0 {
    return c
  }
  let c = a.rule.compare(b.rule)
  if c != 0 {
    return c
  }
  let c = a.line.unwrap_or(0).compare(b.line.unwrap_or(0))
  if c != 0 {
    return c
  }
  let c = match (a.part, b.part) {
    (None, None) => 0
    (None, Some(_)) => -1
    (Some(_), None) => 1
    (Some(pa), Some(pb)) => pa.compare(pb)
  }
  if c != 0 {
    return c
  }
  let c = @okf.lexical_compare(a.message, b.message)
  if c != 0 {
    return c
  }
  a.points.compare(b.points)
}

///|
/// Whether a scorecard entry represents a part of a resource or a member of a
/// container.
#derive(Eq, Compare, Debug)
pub(all) enum EntryKind {
  PartEntry(@view.PartKey)
  MemberEntry(ScoreTarget)
}

///|
/// One part or member listed in a scorecard.
#derive(Eq, Debug)
pub struct ScorecardEntry {
  kind : EntryKind
  label : String
  /// 1-based starting file line for a part with a text range; `None` for
  /// named-scheme parts and container members.
  line : Int32?
  outcome : Outcome
  findings : ReadOnlyArray[ScoredFinding]
}

///|
/// The lowest-scoring scored entry of a scorecard.
#derive(Eq, Debug)
pub struct LowestEntry {
  label : String
  score : Score
}

///|
/// A scoring rule that could not produce a target-level result, or a
/// policy-root source / configuration file that failed to load (SCORE-6).
#derive(Eq, Debug)
pub struct RuleProblem {
  /// The scoring rule name, or `None` for a failed root source or configuration file.
  rule : @knowledge.RuleName?
  /// Display text of the policy file, pack, profile, or configuration.
  subject : String
  /// First message in lexicographical order for determinism.
  message : String
  /// Number of findings collapsed into this problem entry.
  finding_count : Int32
}

///|
/// Raised when constructing a `RuleProblem` with a blank subject or a
/// non-positive finding count.
#derive(Eq, Debug)
pub(all) suberror RuleProblemError {
  BlankRuleProblemSubject(String)
  NonPositiveFindingCount(Int32)
}

///|
pub impl Show for RuleProblemError with fn output(self, logger) {
  match self {
    BlankRuleProblemSubject(raw) =>
      logger.write_string("rule problem subject `\{raw}` must not be blank")
    NonPositiveFindingCount(n) =>
      logger.write_string(
        "rule problem finding count must be positive, got \{n}",
      )
  }
}

///|
/// Constructs a validated `RuleProblem` requiring a non-blank `subject` and
/// `finding_count >= 1`.
pub fn RuleProblem::RuleProblem(
  rule? : @knowledge.RuleName,
  subject~ : String,
  message~ : String,
  finding_count~ : Int32 = 1,
) -> RuleProblem raise RuleProblemError {
  guard !subject.trim(chars=" \t\r\n").is_empty() else {
    raise BlankRuleProblemSubject(subject)
  }
  guard finding_count >= 1 else { raise NonPositiveFindingCount(finding_count) }
  { rule, subject, message, finding_count, }
}

///|
/// Converts a `PlanProblem` (failed policy-root source or configuration error)
/// into a `RuleProblem` with no rule name.
pub fn RuleProblem::of_plan_problem(p : @packs.PlanProblem) -> RuleProblem {
  { rule: None, subject: p.file, message: p.reason, finding_count: 1, }
}

///|
fn compare_rule_problems(a : RuleProblem, b : RuleProblem) -> Int32 {
  let c = match (a.rule, b.rule) {
    (None, None) => 0
    (None, Some(_)) => -1
    (Some(_), None) => 1
    (Some(ra), Some(rb)) => ra.compare(rb)
  }
  if c != 0 {
    return c
  }
  let c = @okf.lexical_compare(a.subject, b.subject)
  if c != 0 {
    return c
  }
  @okf.lexical_compare(a.message, b.message)
}

///|
fn subject_display_text(subject : @knowledge.FindingSubject) -> String {
  match subject {
    PackSubject(path) => path
    ProfileSubject(name) => "profile \{name}"
    ConfigSubject => "configuration"
    InBundle(label, path) => "\{label}:\{path}"
    Stray(path) => path.to_string()
  }
}

///|
/// Deduplicates rule problems by `(rule, subject)`, keeping the
/// lexicographically smallest message so input ordering never changes output.
fn collapse_rule_problems(
  problems : ArrayView[RuleProblem],
) -> ReadOnlyArray[RuleProblem] {
  let grouped : Array[RuleProblem] = []
  for p in problems {
    let mut found = false
    for i in 0..<grouped.length() {
      let existing = grouped[i]
      if existing.rule == p.rule && existing.subject == p.subject {
        let best_msg = if @okf.lexical_compare(p.message, existing.message) < 0 {
          p.message
        } else {
          existing.message
        }
        let best_count = if p.finding_count > existing.finding_count {
          p.finding_count
        } else {
          existing.finding_count
        }
        grouped[i] = {
          ..existing,
          message: best_msg,
          finding_count: best_count,
        }
        found = true
        break
      }
    }
    if !found {
      grouped.push(p)
    }
  }
  grouped.sort_by(compare_rule_problems)
  ReadOnlyArray::from_array(grouped)
}

///|
/// The complete scorecard of a resource or a container.
#derive(Eq, Debug)
pub struct Scorecard {
  target : ScoreTarget
  /// Fingerprint of the scored text for a resource; `None` for a container.
  fingerprint : @text.Fingerprint?
  outcome : Outcome
  /// Findings attributed to the target itself (not to a part or member).
  findings : ReadOnlyArray[ScoredFinding]
  /// Part entries (for a resource) or member entries (for a container).
  entries : ReadOnlyArray[ScorecardEntry]
  /// Lowest-scoring scored entry, if any.
  lowest : LowestEntry?
  /// Count of scored entries (unscored entries are excluded).
  scored_count : Int32
  /// Total error findings across target, parts/members, plus rule problems.
  error_findings : Int32
  /// Deduplicated rule problems for this scorecard's plan.
  rule_problems : ReadOnlyArray[RuleProblem]
  /// Digest of the rubric that produced this scorecard.
  rubric_digest : RubricDigest
}

///|
/// True when the scorecard has no rule problems.
pub fn Scorecard::is_complete(self : Scorecard) -> Bool {
  self.rule_problems.is_empty()
}

///|
/// Line span (1-based inclusive start and end lines) and UTF-16 length of a
/// part whose selector is a `TextSpan`.
priv struct PartLineSpan {
  start_line : Int32
  end_line : Int32
  range_len : Int32
}

///|
fn part_line_span(
  text : @text.DocumentText,
  part : @view.Part,
) -> PartLineSpan? {
  match part.selector() {
    Scheme(_, _) => None
    TextSpan(range) => {
      let start_lc = text.line_column_of(range.start()) catch {
        _ => return None
      }
      let end_offset = if range.end() > range.start() {
        let last = range.end() - 1
        let raw = text.as_str()
        let last_u16 = text.utf16_offset(last) catch { _ => -1 }
        if last_u16 >= 0 &&
          last_u16 < raw.length() &&
          raw.code_unit_at(last_u16) == 10 {
          if last > range.start() {
            last - 1
          } else {
            range.start()
          }
        } else {
          last
        }
      } else {
        range.start()
      }
      let end_lc = text.line_column_of(end_offset) catch { _ => start_lc }
      Some({
        start_line: start_lc.line + 1,
        end_line: end_lc.line + 1,
        range_len: range.length(),
      })
    }
  }
}

///|
fn part_label(view : @view.ResourceView, part : @view.Part) -> String {
  let target = @view.Target::Part(part.key())
  let type_val = view.value_of(target, @view.FactKey::type_key())
  let name_key = @view.FactKey("name") catch {
    _ => abort("`name` is a valid fact key")
  }
  let name_val = view.value_of(target, name_key)
  match (type_val, name_val) {
    (Some(ty), Some(nm)) => "\{ty}: \{nm}"
    (Some(ty), None) =>
      match part.title() {
        Some(t) if !t.is_empty() => "\{ty}: \{t}"
        _ => "\{ty} (\{part.key()})"
      }
    (None, Some(nm)) => nm
    (None, None) =>
      match part.title() {
        Some(t) if !t.is_empty() => t
        _ => "\{part.kind().kind_name()} (\{part.key()})"
      }
  }
}

///|
/// The lower of the weight of a scoring rule and the points that its check
/// gave (PTS-1 of the change `add-check-extensions`). The weight is thus the
/// most that one finding of a rule costs.
fn points_of_finding(
  weight : @knowledge.Points,
  given : @knowledge.Points?,
) -> @knowledge.Points {
  match given {
    Some(points) if points < weight => points
    _ => weight
  }
}

///|
/// The points that a finding costs in a score (the requirement "Scoring
/// rules"). `rule` is the planned rule of the finding in the rule plan that
/// evaluated it. The points are zero when the rule is not a scoring rule, and
/// when the subject of the finding is not a resource. Otherwise they are the
/// weight of the rule, or the points that its check gave when these are
/// lower. The scorecard of a resource and each other reply that shows the
/// points of a finding take them from this function.
pub fn finding_points(
  rule : @packs.PlannedRule,
  finding : @knowledge.Finding,
) -> @knowledge.Points {
  guard rule.is_scoring() && finding.subject is (InBundle(_, _) | Stray(_)) else {
    return @knowledge.Points::zero()
  }
  points_of_finding(rule.weight, finding.points)
}

///|
/// Scores a single resource from its rule plan, resource view, text,
/// validation findings (resource findings + non-resource plan findings), and
/// recorded rule selections from the validation run (SCORE-2, SCORE-3, SCORE-6).
pub fn score_resource(
  plan : @packs.RulePlan,
  view : @view.ResourceView,
  text : @text.DocumentText,
  findings : ArrayView[@knowledge.Finding],
  selections : ArrayView[@knowledge.RuleSelection],
) -> Scorecard raise ScoringError {
  let target_name = "\{view.subject().workspace_path()}"
  let actual_fp = @text.fingerprint(text)
  guard view.is_current(actual_fp) else {
    raise ScoringError::StaleView(
      target=target_name,
      expected=view.fingerprint(),
      actual=actual_fp,
    )
  }
  let rubric = Rubric::of_plan(plan)
  let scoring_rules : Map[@knowledge.RuleName, @packs.PlannedRule] = Map([])
  for r in plan.scoring_rules() {
    scoring_rules[r.name] = r
  }
  // Index outline parts and their 1-based line spans.
  let outline = view.outline()
  let part_spans : Map[@view.PartKey, PartLineSpan] = Map([])
  for p in outline.all_parts() {
    if part_line_span(text, p) is Some(span) {
      part_spans[p.key()] = span
    }
  }
  let line_count = text.lines().length()

  // Step 1: Read selections recorded by validation.
  let mut resource_selected = false
  let selected_parts_map : Map[@view.PartKey, Unit] = Map([])
  let rule_selected_parts : Map[@knowledge.RuleName, Array[@view.PartKey]] = Map([],
  )
  for rs in selections {
    guard scoring_rules.contains(rs.rule) else { continue }
    match rs.selection {
      NotSelected => ()
      Resource => resource_selected = true
      Parts(pks) => {
        let valid_keys : Array[@view.PartKey] = []
        for pk in pks.to_array() {
          if outline.part(pk) is Some(_) {
            selected_parts_map[pk] = ()
            if !valid_keys.contains(pk) {
              valid_keys.push(pk)
            }
          }
        }
        if !valid_keys.is_empty() {
          match rule_selected_parts.get(rs.rule) {
            Some(existing) =>
              for pk in valid_keys {
                if !existing.contains(pk) {
                  existing.push(pk)
                }
              }
            None => rule_selected_parts[rs.rule] = valid_keys
          }
        }
      }
    }
  }

  // Step 2: Partition findings into resource findings vs rule problems, and
  // attribute resource findings to parts or the resource.
  let part_findings : Map[@view.PartKey, Array[ScoredFinding]] = Map([])
  let resource_findings : Array[ScoredFinding] = []
  // Group non-resource findings of scoring rules by (rule, subject_display).
  let non_doc_groups : Map[(@knowledge.RuleName, String), (String, Int32)] = Map([],
  )
  for f in findings {
    match f.subject {
      ProfileSubject(_) | ConfigSubject | PackSubject(_) => {
        // Merge rules and weight-0 rules never create rule problems.
        guard scoring_rules.contains(f.rule) && !@packs.is_merge_rule(f.rule) else {
          continue
        }
        let subj = subject_display_text(f.subject)
        let key = (f.rule, subj)
        match non_doc_groups.get(key) {
          Some((best_msg, cnt)) => {
            let next_msg = if @okf.lexical_compare(f.message, best_msg) < 0 {
              f.message
            } else {
              best_msg
            }
            non_doc_groups[key] = (next_msg, cnt + 1)
          }
          None => non_doc_groups[key] = (f.message, 1)
        }
      }
      InBundle(_, _) | Stray(_) => {
        let is_merge = @packs.is_merge_rule(f.rule)
        let (points, is_scoring) = if is_merge {
          (@knowledge.Points::zero(), false)
        } else {
          match scoring_rules.get(f.rule) {
            Some(rule) => (finding_points(rule, f), true)
            None => (@knowledge.Points::zero(), false)
          }
        }
        let sf : ScoredFinding = {
          rule: f.rule,
          severity: f.severity,
          points,
          line: f.line,
          part: f.part,
          message: f.message,
        }
        if !is_scoring {
          resource_findings.push(sf)
          continue
        }
        // Attribute finding of a scoring rule:
        // 1. Explicit part key if selected by this rule.
        // 2. Innermost selected part of this rule containing finding's line.
        // 3. Otherwise the resource itself (and mark resource_selected = true).
        let mut target_part : @view.PartKey? = None
        if rule_selected_parts.get(f.rule) is Some(rule_pks) {
          if f.part is Some(pk) && rule_pks.contains(pk) {
            target_part = Some(pk)
          } else if f.part is None &&
            f.line is Some(ln) &&
            ln >= 1 &&
            ln <= line_count {
            let mut best : (@view.PartKey, Int32, Int32)? = None
            for pk in rule_pks {
              if part_spans.get(pk) is Some(span) &&
                ln >= span.start_line &&
                ln <= span.end_line {
                let depth = pk.depth()
                match best {
                  None => best = Some((pk, depth, span.range_len))
                  Some((bpk, bdepth, blen)) =>
                    if depth > bdepth ||
                      (depth == bdepth && span.range_len < blen) ||
                      (
                        depth == bdepth &&
                        span.range_len == blen &&
                        pk.compare(bpk) < 0
                      ) {
                      best = Some((pk, depth, span.range_len))
                    }
                }
              }
            }
            if best is Some((pk, _, _)) {
              target_part = Some(pk)
            }
          }
        }
        match target_part {
          Some(pk) =>
            match part_findings.get(pk) {
              Some(arr) => arr.push(sf)
              None => part_findings[pk] = [sf]
            }
          None => {
            // Late step (SCORE-2): a finding of a scoring rule on a resource
            // that the record did not select makes this resource a target.
            resource_selected = true
            resource_findings.push(sf)
          }
        }
      }
    }
  }

  // Assemble rule problems from non-resource findings + plan problems.
  let raw_problems : Array[RuleProblem] = []
  for key, val in non_doc_groups {
    raw_problems.push({
      rule: Some(key.0),
      subject: key.1,
      message: val.0,
      finding_count: val.1,
    })
  }
  for pp in plan.plan_problems() {
    raw_problems.push(RuleProblem::of_plan_problem(pp))
  }
  let rule_problems = collapse_rule_problems(raw_problems[:])

  // Step 3: Score each selected part in canonical PartKey order.
  let part_keys : Array[@view.PartKey] = []
  for pk, _ in selected_parts_map {
    part_keys.push(pk)
  }
  part_keys.sort_by((a, b) => a.compare(b))

  let entries : Array[ScorecardEntry] = []
  let part_decimals : Array[@numerics.Decimal] = []
  let mut lowest : LowestEntry? = None
  let mut error_count = 0
  for pk in part_keys {
    let p_findings = part_findings.get(pk).unwrap_or([])
    p_findings.sort_by(compare_scored_findings)
    let mut sum_pts = zero_decimal
    for sf in p_findings {
      if sf.severity is Error {
        error_count += 1
      }
      if sf.points.is_positive() {
        sum_pts = checked_decimal(target_name, () => {
          sum_pts.add(sf.points.to_decimal())
        })
      }
    }
    let part_dec = subtract_clamped(target_name, base_score_value, sum_pts)
    let score = Score::of_clamped(part_dec)
    let grade = Grade::of_score(score)
    part_decimals.push(score.value)
    let part = outline.part(pk).unwrap()
    let label = part_label(view, part)
    let line = part_spans.get(pk).map(s => s.start_line)
    entries.push({
      kind: PartEntry(pk),
      label,
      line,
      outcome: Scored(score, grade),
      findings: ReadOnlyArray::from_array(p_findings),
    })
    match lowest {
      None => lowest = Some({ label, score, })
      Some(cur) if score < cur.score => lowest = Some({ label, score, })
      _ => ()
    }
  }

  // Step 4: Score the resource itself.
  resource_findings.sort_by(compare_scored_findings)
  let mut res_pts = zero_decimal
  for sf in resource_findings {
    if sf.severity is Error {
      error_count += 1
    }
    if sf.points.is_positive() {
      res_pts = checked_decimal(target_name, () => {
        res_pts.add(sf.points.to_decimal())
      })
    }
  }
  let outcome : Outcome = if !part_decimals.is_empty() {
    let mean = mean_rounded(target_name, part_decimals[:])
    let final_dec = subtract_clamped(target_name, mean, res_pts)
    let score = Score::of_clamped(final_dec)
    Scored(score, Grade::of_score(score))
  } else if resource_selected {
    let final_dec = subtract_clamped(target_name, base_score_value, res_pts)
    let score = Score::of_clamped(final_dec)
    Scored(score, Grade::of_score(score))
  } else {
    Unscored
  }

  error_count += rule_problems.length()
  {
    target: Resource(view.subject()),
    fingerprint: Some(view.fingerprint()),
    outcome,
    findings: ReadOnlyArray::from_array(resource_findings),
    entries: ReadOnlyArray::from_array(entries),
    lowest,
    scored_count: part_decimals.length(),
    error_findings: error_count,
    rule_problems,
    rubric_digest: rubric.digest(),
  }
}

///|
/// Scores a container (such as a live intent item or workspace) from its
/// rubric, member scorecards, any findings on the container itself, and any
/// plan-level problems (SCORE-3, SCORE-4, SCORE-6).
pub fn score_container(
  rubric : Rubric,
  container : ContainerRef,
  members : ArrayView[Scorecard],
  findings : ArrayView[@knowledge.Finding],
  plan_problems : ArrayView[RuleProblem],
) -> Scorecard raise ScoringError {
  let target_name = container.label
  let scoring_weights : Map[@knowledge.RuleName, @knowledge.Points] = Map([])
  for wr in rubric.rules() {
    scoring_weights[wr.rule] = wr.weight
  }
  // Sort members deterministically by target so member order never changes scorecard.
  let sorted_members = members.to_owned()
  sorted_members.sort_by((a, b) => a.target.compare(b.target))

  let entries : Array[ScorecardEntry] = []
  let member_decimals : Array[@numerics.Decimal] = []
  let mut lowest : LowestEntry? = None
  let mut member_target_errors = 0
  let all_problems : Array[RuleProblem] = []
  for p in plan_problems {
    all_problems.push(p)
  }
  for m in sorted_members {
    for p in m.rule_problems {
      all_problems.push(p)
    }
    // Count only member's non-rule-problem error findings; shared rule problems
    // are added once after deduplication.
    let m_target_errors = m.error_findings - m.rule_problems.length()
    if m_target_errors > 0 {
      member_target_errors += m_target_errors
    }
    let label = m.target.display_name()
    entries.push({
      kind: MemberEntry(m.target),
      label,
      line: None,
      outcome: m.outcome,
      findings: m.findings,
    })
    match m.outcome {
      Scored(score, _) => {
        member_decimals.push(score.value)
        match lowest {
          None => lowest = Some({ label, score, })
          Some(cur) if score < cur.score => lowest = Some({ label, score, })
          _ => ()
        }
      }
      Unscored => ()
    }
  }

  // Container's own findings (plus any non-document findings passed directly).
  let container_findings : Array[ScoredFinding] = []
  let non_doc_groups : Map[(@knowledge.RuleName, String), (String, Int32)] = Map([],
  )
  let mut container_pts = zero_decimal
  let mut container_selected = false
  let mut container_own_errors = 0
  for f in findings {
    match f.subject {
      ProfileSubject(_) | ConfigSubject | PackSubject(_) =>
        if scoring_weights.contains(f.rule) && !@packs.is_merge_rule(f.rule) {
          let subj = subject_display_text(f.subject)
          let key = (f.rule, subj)
          match non_doc_groups.get(key) {
            Some((best_msg, cnt)) => {
              let next_msg = if @okf.lexical_compare(f.message, best_msg) < 0 {
                f.message
              } else {
                best_msg
              }
              non_doc_groups[key] = (next_msg, cnt + 1)
            }
            None => non_doc_groups[key] = (f.message, 1)
          }
        }
      InBundle(_, _) | Stray(_) => {
        let is_merge = @packs.is_merge_rule(f.rule)
        let points = if is_merge {
          @knowledge.Points::zero()
        } else {
          match scoring_weights.get(f.rule) {
            Some(w) => {
              container_selected = true
              points_of_finding(w, f.points)
            }
            None => @knowledge.Points::zero()
          }
        }
        if f.severity is Error {
          container_own_errors += 1
        }
        if points.is_positive() {
          container_pts = checked_decimal(target_name, () => {
            container_pts.add(points.to_decimal())
          })
        }
        container_findings.push({
          rule: f.rule,
          severity: f.severity,
          points,
          line: f.line,
          part: f.part,
          message: f.message,
        })
      }
    }
  }
  for key, val in non_doc_groups {
    let (rule, subj) = key
    let (best_msg, cnt) = val
    all_problems.push({
      rule: Some(rule),
      subject: subj,
      message: best_msg,
      finding_count: cnt,
    })
  }
  container_findings.sort_by(compare_scored_findings)
  let rule_problems = collapse_rule_problems(all_problems[:])
  let outcome : Outcome = if !member_decimals.is_empty() {
    let mean = mean_rounded(target_name, member_decimals[:])
    let final_dec = subtract_clamped(target_name, mean, container_pts)
    let score = Score::of_clamped(final_dec)
    Scored(score, Grade::of_score(score))
  } else if container_selected {
    let final_dec = subtract_clamped(
      target_name, base_score_value, container_pts,
    )
    let score = Score::of_clamped(final_dec)
    Scored(score, Grade::of_score(score))
  } else {
    Unscored
  }
  {
    target: Container(container),
    fingerprint: None,
    outcome,
    findings: ReadOnlyArray::from_array(container_findings),
    entries: ReadOnlyArray::from_array(entries),
    lowest,
    scored_count: member_decimals.length(),
    error_findings: member_target_errors +
    container_own_errors +
    rule_problems.length(),
    rule_problems,
    rubric_digest: rubric.digest(),
  }
}

///|
pub extend ContainerRefError with Eq::{not_equal, equal}

///|
pub extend ScoringError with Eq::{not_equal, equal}

///|
pub extend Score with Eq::{not_equal, equal}

///|
pub extend Score with Compare::{op_lt, op_le, op_ge, compare, op_gt}

///|
pub extend Score with Hash::{hash, hash_combine}

///|
pub extend Grade with Eq::{not_equal, equal}

///|
pub extend Grade with Compare::{op_lt, op_le, op_ge, compare, op_gt}

///|
pub extend Grade with Hash::{hash, hash_combine}

///|
pub extend GradeBand with Eq::{not_equal, equal}

///|
pub extend Outcome with Eq::{not_equal, equal}

///|
pub extend ContainerRef with Eq::{not_equal, equal}

///|
pub extend ContainerRef with Compare::{op_lt, op_le, op_ge, compare, op_gt}

///|
pub extend ContainerRef with Hash::{hash, hash_combine}

///|
pub extend ScoreTarget with Eq::{not_equal, equal}

///|
pub extend ScoreTarget with Compare::{op_lt, op_le, op_ge, compare, op_gt}

///|
pub extend ScoreTarget with Hash::{hash, hash_combine}

///|
pub extend ScoredFinding with Eq::{not_equal, equal}

///|
pub extend EntryKind with Eq::{not_equal, equal}

///|
pub extend EntryKind with Compare::{op_lt, op_le, op_ge, compare, op_gt}

///|
pub extend ScorecardEntry with Eq::{not_equal, equal}

///|
pub extend LowestEntry with Eq::{not_equal, equal}

///|
pub extend RuleProblem with Eq::{not_equal, equal}

///|
pub extend Scorecard with Eq::{not_equal, equal}
