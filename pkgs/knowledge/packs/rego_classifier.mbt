// Rego classifier tier core: host limits, classifier-problem hiding wrapper,
// single-document input encoder, output decoder, and executable RegoClassifier
// (TIER-2, TIER-3, TIER-5, LIMIT-1).

///|
/// Reserved fact key recorded on `Target::Whole` when a Rego classifier fails
/// during evaluation, returns invalid output, or hits a host limit (TIER-5).
let classifier_problem_key_name : String = "classifier-problem"

///|
/// Returns the validated `FactKey` for `classifier-problem`.
pub fn classifier_problem_key() -> @view.FactKey {
  @view.FactKey(classifier_problem_key_name) catch {
    _ => abort("classifier-problem is a valid fact key")
  }
}

///|
/// Extracts every `(message, origin)` pair for full-resource `classifier-problem`
/// facts in `view` whose origin is not `OfResource`, with no trust filtering
/// (TIER-5, ADP-1).
///
/// One entry is returned per distinct non-`OfResource` origin of each distinct
/// `classifier-problem` value, so a frontmatter field `classifier-problem` is
/// ignored, a frontmatter field equal to a failure produces one entry, and
/// identical problems from two rule layers produce two entries.
pub fn classifier_problems_of_view(
  view : @view.ResourceView,
) -> ReadOnlyArray[(String, @view.FactOrigin)] {
  let prob_key = classifier_problem_key()
  let out : Array[(String, @view.FactOrigin)] = []
  for val in view.values_of(Whole, prob_key) {
    for origin in view.origins_of(Whole, prob_key, val) {
      if origin != OfResource {
        out.push((val, origin))
      }
    }
  }
  ReadOnlyArray::from_array(out[:])
}

///|
/// Which field of `RegoClassifierLimits` broke its positive-value rule.
#derive(Eq, Debug)
pub(all) enum RegoClassifierLimitField {
  PerClassifierSteps
  TotalViewSteps
  MaxFactObjectsBase
  MaxCodePointsBase
}

///|
pub extend RegoClassifierLimitField with Eq::{equal, not_equal}

///|
pub extend RegoClassifierLimitField with @debug.Debug::{to_repr}

///|
pub impl Show for RegoClassifierLimitField with fn output(self, logger) {
  match self {
    PerClassifierSteps => logger.write_string("per_classifier_steps")
    TotalViewSteps => logger.write_string("total_view_steps")
    MaxFactObjectsBase => logger.write_string("max_fact_objects_base")
    MaxCodePointsBase => logger.write_string("max_code_points_base")
  }
}

///|
/// Raised when constructing `RegoClassifierLimits` with a non-positive value.
#derive(Eq, Debug)
pub(all) suberror RegoClassifierLimitsError {
  NonPositiveLimit(field~ : RegoClassifierLimitField, value~ : Int64)
}

///|
pub extend RegoClassifierLimitsError with Eq::{equal, not_equal}

///|
pub extend RegoClassifierLimitsError with @debug.Debug::{to_repr}

///|
pub impl Show for RegoClassifierLimitsError with fn output(self, logger) {
  match self {
    NonPositiveLimit(field~, value~) =>
      logger.write_string(
        "host limit `\{field}` must be positive, got \{value}",
      )
  }
}

///|
/// Host limits for the Rego classifiers of a resource view (LIMIT-1).
///
/// The caller sets these values; no rule pack, standalone policy, or rule layer
/// can change them. The two output values are floors that scale with the
/// resource text (4 per line for fact objects, 4 per code point for keys and
/// values).
#derive(Eq, Debug)
pub struct RegoClassifierLimits {
  priv per_classifier_steps : Int32
  priv total_view_steps : Int64
  priv max_fact_objects_base : Int32
  priv max_code_points_base : Int32
}

///|
pub extend RegoClassifierLimits with Eq::{equal, not_equal}

///|
pub extend RegoClassifierLimits with @debug.Debug::{to_repr}

///|
/// Constructs validated `RegoClassifierLimits`, rejecting any non-positive
/// value.
pub fn RegoClassifierLimits::RegoClassifierLimits(
  per_classifier_steps~ : Int32 = 1000000,
  total_view_steps~ : Int64 = 4000000L,
  max_fact_objects_base~ : Int32 = 10000,
  max_code_points_base~ : Int32 = 1048576,
) -> RegoClassifierLimits raise RegoClassifierLimitsError {
  if per_classifier_steps <= 0 {
    raise NonPositiveLimit(
      field=PerClassifierSteps,
      value=per_classifier_steps.to_int64(),
    )
  }
  if total_view_steps <= 0L {
    raise NonPositiveLimit(field=TotalViewSteps, value=total_view_steps)
  }
  if max_fact_objects_base <= 0 {
    raise NonPositiveLimit(
      field=MaxFactObjectsBase,
      value=max_fact_objects_base.to_int64(),
    )
  }
  if max_code_points_base <= 0 {
    raise NonPositiveLimit(
      field=MaxCodePointsBase,
      value=max_code_points_base.to_int64(),
    )
  }
  {
    per_classifier_steps,
    total_view_steps,
    max_fact_objects_base,
    max_code_points_base,
  }
}

///|
/// Returns the default host limits (1,000,000 steps per classifier, 4,000,000
/// total steps per view, base 10,000 fact objects, base 1,048,576 code points).
pub fn RegoClassifierLimits::default() -> RegoClassifierLimits {
  {
    per_classifier_steps: 1000000,
    total_view_steps: 4000000L,
    max_fact_objects_base: 10000,
    max_code_points_base: 1048576,
  }
}

///|
/// Maximum VM steps permitted for one Rego classifier evaluation.
pub fn RegoClassifierLimits::per_classifier_steps(
  self : RegoClassifierLimits,
) -> Int32 {
  self.per_classifier_steps
}

///|
/// Maximum total granted VM steps across all non-built-in Rego classifiers for
/// one document view.
pub fn RegoClassifierLimits::total_view_steps(
  self : RegoClassifierLimits,
) -> Int64 {
  self.total_view_steps
}

///|
/// Base floor for the maximum number of fact objects in one classifier output.
pub fn RegoClassifierLimits::max_fact_objects_base(
  self : RegoClassifierLimits,
) -> Int32 {
  self.max_fact_objects_base
}

///|
/// Base floor for the maximum total code points across keys and values in one
/// classifier output.
pub fn RegoClassifierLimits::max_code_points_base(
  self : RegoClassifierLimits,
) -> Int32 {
  self.max_code_points_base
}

///|
/// Computes the effective fact-object limit for a document with `line_count`
/// lines: `max(max_fact_objects_base, 4 * line_count)`.
pub fn RegoClassifierLimits::fact_object_limit(
  self : RegoClassifierLimits,
  line_count : Int32,
) -> Int64 {
  let base = self.max_fact_objects_base.to_int64()
  let scaled = if line_count > 0 { 4L * line_count.to_int64() } else { 0L }
  if scaled > base {
    scaled
  } else {
    base
  }
}

///|
/// Computes the effective code-point limit for keys and values of a classifier
/// output on a document with `text_code_points` code points:
/// `max(max_code_points_base, 4 * text_code_points)`.
pub fn RegoClassifierLimits::code_point_limit(
  self : RegoClassifierLimits,
  text_code_points : Int32,
) -> Int64 {
  let base = self.max_code_points_base.to_int64()
  let scaled = if text_code_points > 0 {
    4L * text_code_points.to_int64()
  } else {
    0L
  }
  if scaled > base {
    scaled
  } else {
    base
  }
}

///|
/// Mutable per-view remaining step tracker shared across the Rego classifiers of
/// one document view (LIMIT-1).
///
/// Construct a fresh `ViewStepBudget` for each document. Built-in profile
/// classifiers take 0 steps from this tracker; non-built-in classifiers draw
/// their granted budget in pass order and keep their grant even if they fail.
pub struct ViewStepBudget {
  priv limits : RegoClassifierLimits
  priv mut remaining : Int64
}

///|
/// Creates a fresh per-view step budget initialized to `limits.total_view_steps()`.
pub fn ViewStepBudget::ViewStepBudget(
  limits : RegoClassifierLimits,
) -> ViewStepBudget {
  { limits, remaining: limits.total_view_steps(), }
}

///|
/// The host limits governing this document view.
pub fn ViewStepBudget::limits(self : ViewStepBudget) -> RegoClassifierLimits {
  self.limits
}

///|
/// The initial total step limit for this document view.
pub fn ViewStepBudget::total(self : ViewStepBudget) -> Int64 {
  self.limits.total_view_steps()
}

///|
/// The remaining step budget available to later non-built-in Rego classifiers
/// in this document view.
pub fn ViewStepBudget::remaining(self : ViewStepBudget) -> Int64 {
  self.remaining
}

///|
/// The total steps granted so far in this document view.
pub fn ViewStepBudget::used(self : ViewStepBudget) -> Int64 {
  self.limits.total_view_steps() - self.remaining
}

///|
/// Draws up to `requested` positive 32-bit steps from `self`, returning the
/// actual number of steps granted (0 when exhausted). The grant is kept even
/// if the classifier fails.
fn ViewStepBudget::take(self : ViewStepBudget, requested : Int32) -> Int32 {
  if self.remaining <= 0L || requested <= 0 {
    return 0
  }
  let req64 = requested.to_int64()
  if req64 <= self.remaining {
    self.remaining = self.remaining - req64
    requested
  } else {
    let granted = self.remaining.to_int()
    self.remaining = 0L
    granted
  }
}

///|
/// Classifier adapter that strips all `classifier-problem` facts from its input
/// before invoking the inner classifier (TIER-5).
priv struct HideClassifierProblems {
  inner : &@view.Classifier
}

///|
impl @view.Classifier for HideClassifierProblems with fn name(self) {
  self.inner.name()
}

///|
impl @view.Classifier for HideClassifierProblems with fn classify(self, input) {
  self.inner.classify(input.without_key(classifier_problem_key()))
}

///|
/// Wraps any `@view.Classifier` so that its `classify` call receives a copy of
/// `ClassifierInput` without any `classifier-problem` facts, leaving the
/// original input unchanged (TIER-5).
pub fn without_classifier_problems(
  classifier : &@view.Classifier,
) -> &@view.Classifier {
  ({ inner: classifier, } : HideClassifierProblems)
}

///|
fn is_high_surrogate_u16(unit : UInt16) -> Bool {
  unit >= 0xD800 && unit <= 0xDBFF
}

///|
fn is_low_surrogate_u16(unit : UInt16) -> Bool {
  unit >= 0xDC00 && unit <= 0xDFFF
}

///|
fn cp_width_at(s : String, index : Int32) -> Int32 {
  if is_high_surrogate_u16(s.code_unit_at(index)) &&
    index + 1 < s.length() &&
    is_low_surrogate_u16(s.code_unit_at(index + 1)) {
    2
  } else {
    1
  }
}

///|
/// Counts Unicode code points in `s` (a surrogate pair counts as 1, matching
/// `@text.DocumentText::length()`).
fn code_point_count(s : String) -> Int32 {
  let len = s.length()
  let mut i = 0
  let mut count = 0
  while i < len {
    i += cp_width_at(s, i)
    count += 1
  }
  count
}

///|
/// One line of a normalized `DocumentText` with 1-based line number and
/// code-point range `[start, end)` excluding the terminating LF.
priv struct LineSpan {
  number : Int32
  start : Int32
  end : Int32
  text : String
}

///|
/// Splits `text` into lines without emitting a phantom empty line after a
/// trailing LF. An empty document produces 0 lines.
fn extract_line_spans(text : @text.DocumentText) -> Array[LineSpan] {
  let raw = text.as_str()
  let len = raw.length()
  let out : Array[LineSpan] = []
  let mut u = 0
  let mut cp = 0
  let mut line_start_u = 0
  let mut line_start_cp = 0
  let mut line_num = 1
  while u < len {
    let unit = raw.code_unit_at(u)
    if unit == '\n' {
      out.push({
        number: line_num,
        start: line_start_cp,
        end: cp,
        text: raw.unsafe_substring(start=line_start_u, end=u),
      })
      u += 1
      cp += 1
      line_num += 1
      line_start_u = u
      line_start_cp = cp
    } else {
      u += cp_width_at(raw, u)
      cp += 1
    }
  }
  if line_start_u < len {
    out.push({
      number: line_num,
      start: line_start_cp,
      end: cp,
      text: raw.unsafe_substring(start=line_start_u, end=len),
    })
  }
  out
}

///|
/// Counts lines of `text` without a phantom trailing line after a final LF.
fn count_document_lines(text : @text.DocumentText) -> Int32 {
  let raw = text.as_str()
  let len = raw.length()
  if len == 0 {
    return 0
  }
  let mut count = 0
  let mut line_start = 0
  for i in 0..<len {
    if raw.code_unit_at(i) == '\n' {
      count += 1
      line_start = i + 1
    }
  }
  if line_start < len {
    count += 1
  }
  count
}

///|
/// Returns the 1-based line number containing code-point position `cp` in
/// `lines`, matching `DocumentText::line_column_of(cp).line + 1` in O(log L).
fn line_number_at_cp(lines : Array[LineSpan], cp : Int32) -> Int32 {
  let n = lines.length()
  if n == 0 {
    return 1
  }
  if cp > lines[n - 1].end {
    return n + 1
  }
  let mut lo = 0
  let mut hi = n - 1
  let mut ans = 0
  while lo <= hi {
    let mid = lo + (hi - lo) / 2
    if lines[mid].start <= cp {
      ans = mid
      lo = mid + 1
    } else {
      hi = mid - 1
    }
  }
  ans + 1
}

///|
/// Computes `(first_line, last_line)` (1-based, inclusive) for a `TextRange`.
fn range_line_bounds(
  lines : Array[LineSpan],
  range : @text.TextRange,
) -> (Int32, Int32) {
  let first = line_number_at_cp(lines, range.start())
  let last = if range.end() > range.start() {
    line_number_at_cp(lines, range.end() - 1)
  } else {
    first
  }
  (first, last)
}

///|
/// Indexed outline node enabling O(depth * log K) deepest-part lookup for
/// `TextSpan` trees while preserving exact search when `Scheme` parts exist.
priv struct IndexedPart {
  key : @view.PartKey
  depth : Int32
  span : @text.TextRange?
  has_scheme_in_subtree : Bool
  children : ReadOnlyArray[IndexedPart]
  all_children_pure_span : Bool
}

///|
fn index_part(part : @view.Part) -> IndexedPart {
  let children_arr : Array[IndexedPart] = []
  let mut has_scheme = match part.selector() {
    TextSpan(_) => false
    Scheme(_, _) => true
  }
  let mut all_pure = true
  for child in part.parts() {
    let idx_child = index_part(child)
    if idx_child.has_scheme_in_subtree {
      has_scheme = true
      all_pure = false
    } else if idx_child.span is None {
      all_pure = false
    }
    children_arr.push(idx_child)
  }
  let span : @text.TextRange? = match part.selector() {
    TextSpan(r) => Some(r)
    Scheme(_, _) => None
  }
  {
    key: part.key(),
    depth: part.key().depth(),
    span,
    has_scheme_in_subtree: has_scheme,
    children: ReadOnlyArray::from_array(children_arr[:]),
    all_children_pure_span: all_pure,
  }
}

///|
priv struct IndexedOutline {
  roots : ReadOnlyArray[IndexedPart]
  all_roots_pure_span : Bool
}

///|
fn index_outline(outline : @view.Outline) -> IndexedOutline {
  let roots_arr : Array[IndexedPart] = []
  let mut all_pure = true
  for root in outline.parts() {
    let idx = index_part(root)
    if idx.has_scheme_in_subtree || idx.span is None {
      all_pure = false
    }
    roots_arr.push(idx)
  }
  {
    roots: ReadOnlyArray::from_array(roots_arr[:]),
    all_roots_pure_span: all_pure,
  }
}

///|
/// Checks whether half-open `TextRange [r.start(), r.end())` contains a line.
/// An empty line (`line_start == line_end`) sits at its newline code point
/// `line_start`, so it belongs to `r` only when `r.start() <= line_start < r.end()`.
fn span_contains_line(
  r : @text.TextRange,
  line_start : Int32,
  line_end : Int32,
) -> Bool {
  if line_start == line_end {
    r.start() <= line_start && line_start < r.end()
  } else {
    r.start() <= line_start && line_end <= r.end()
  }
}

///|
/// Searches `nodes` for the deepest `TextSpan` part containing `[line_start, line_end]`.
fn search_deepest_part(
  nodes : ReadOnlyArray[IndexedPart],
  all_pure_span : Bool,
  line_start : Int32,
  line_end : Int32,
  best_depth : Ref[Int32],
  best_key : Ref[@view.PartKey?],
) -> Unit {
  if nodes.is_empty() {
    return
  }
  if all_pure_span {
    // Sibling TextSpans are non-overlapping and sorted, so `end` is monotonic.
    let n = nodes.length()
    let is_empty_line = line_start == line_end
    let mut lo = 0
    let mut hi = n
    while lo < hi {
      let mid = lo + (hi - lo) / 2
      match nodes[mid].span {
        Some(r) if (is_empty_line && r.end() <= line_start) ||
          (!is_empty_line && r.end() < line_end) => lo = mid + 1
        _ => hi = mid
      }
    }
    let mut i = lo
    while i < n {
      let node = nodes[i]
      guard node.span is Some(r) else { break }
      if r.start() > line_start {
        break
      }
      if span_contains_line(r, line_start, line_end) {
        if node.depth > best_depth.val {
          best_depth.val = node.depth
          best_key.val = Some(node.key)
        }
        search_deepest_part(
          node.children,
          node.all_children_pure_span,
          line_start,
          line_end,
          best_depth,
          best_key,
        )
      }
      i += 1
    }
    return
  }
  for node in nodes {
    match node.span {
      Some(r) =>
        if span_contains_line(r, line_start, line_end) {
          if node.depth > best_depth.val {
            best_depth.val = node.depth
            best_key.val = Some(node.key)
          }
          search_deepest_part(
            node.children,
            node.all_children_pure_span,
            line_start,
            line_end,
            best_depth,
            best_key,
          )
        } else if node.has_scheme_in_subtree {
          search_deepest_part(
            node.children,
            node.all_children_pure_span,
            line_start,
            line_end,
            best_depth,
            best_key,
          )
        }
      None =>
        search_deepest_part(
          node.children,
          node.all_children_pure_span,
          line_start,
          line_end,
          best_depth,
          best_key,
        )
    }
  }
}

///|
fn find_deepest_part_for_line(
  indexed : IndexedOutline,
  line_start : Int32,
  line_end : Int32,
) -> @view.PartKey? {
  let best_depth : Ref[Int32] = { val: 0, }
  let best_key : Ref[@view.PartKey?] = { val: None, }
  search_deepest_part(
    indexed.roots,
    indexed.all_roots_pure_span,
    line_start,
    line_end,
    best_depth,
    best_key,
  )
  best_key.val
}

///|
fn push_fact_value(
  bucket : Map[String, Array[String]],
  key : String,
  value : String,
) -> Unit {
  match bucket.get(key) {
    Some(arr) => arr.push(value)
    None => bucket[key] = [value]
  }
}

///|
/// Encodes a map of `key -> values` into a sorted Rego object whose arrays are
/// sorted lexicographically and deduplicated.
fn encode_facts_map(bucket : Map[String, Array[String]]?) -> @value.Value {
  guard bucket is Some(map) else { return @value.Value::string_object([]) }
  let pairs : Array[(String, @value.Value)] = []
  for key, raw_vals in map {
    let vals = raw_vals.copy()
    vals.sort_by((a, b) => a.lexical_compare(b))
    let dedup : Array[@value.Value] = []
    let mut prev : String? = None
    for v in vals {
      if prev != Some(v) {
        dedup.push(@value.Value::String(v))
        prev = Some(v)
      }
    }
    pairs.push((key, @value.Value::array(dedup)))
  }
  @value.Value::string_object(pairs)
}

///|
/// Builds the deterministic single-document Rego `input` value for a Rego
/// classifier from `input` (TIER-2).
///
/// The encoded object has the shape:
/// `{"resource": {"facts": {...}}, "parts": [...], "lines": [...], "ranges": [...]}`
/// with sorted object keys, sorted fact-value arrays, and no `null` values.
/// Optional keys (`parent`, `level`, `title`, `start`/`end`/`first_line`/`last_line`,
/// and `part` on lines) are omitted when absent. No path, identifier, origin,
/// link, or second document is included.
pub fn build_rego_classifier_input(
  input : @view.ClassifierInput,
) -> @value.Value {
  let whole_facts : Map[String, Array[String]] = Map([])
  let part_facts : Map[@view.PartKey, Map[String, Array[String]]] = Map([])
  let range_facts : Map[
    (@view.PartKey, @text.TextRange),
    Map[String, Array[String]],
  ] = Map([])

  for fact in input.facts() {
    let k = fact.key().as_str()
    let v = fact.value()
    match fact.target() {
      Whole => push_fact_value(whole_facts, k, v)
      Part(pk) =>
        match part_facts.get(pk) {
          Some(m) => push_fact_value(m, k, v)
          None => {
            let m : Map[String, Array[String]] = Map([])
            push_fact_value(m, k, v)
            part_facts[pk] = m
          }
        }
      Within(pk, range) => {
        let rk = (pk, range)
        match range_facts.get(rk) {
          Some(m) => push_fact_value(m, k, v)
          None => {
            let m : Map[String, Array[String]] = Map([])
            push_fact_value(m, k, v)
            range_facts[rk] = m
          }
        }
      }
    }
  }

  let outline = input.outline()
  let lines = extract_line_spans(input.text())
  let indexed = index_outline(outline)

  let parts_out : Array[@value.Value] = []
  for part in outline.all_parts() {
    let fields : Array[(String, @value.Value)] = []
    let pk = part.key()
    fields.push(("key", @value.Value::String(pk.as_str())))
    if pk.parent() is Some(parent_key) {
      fields.push(("parent", @value.Value::String(parent_key.as_str())))
    }
    fields.push(("kind", @value.Value::String(part.kind().kind_name())))
    match part.kind() {
      Section(level~) | Heading(level~) =>
        fields.push(("level", @value.Value::int(level)))
      _ => ()
    }
    if part.title() is Some(title) {
      fields.push(("title", @value.Value::String(title)))
    }
    if part.selector() is TextSpan(range) {
      let (first_line, last_line) = range_line_bounds(lines, range)
      fields.push(("start", @value.Value::int(range.start())))
      fields.push(("end", @value.Value::int(range.end())))
      fields.push(("first_line", @value.Value::int(first_line)))
      fields.push(("last_line", @value.Value::int(last_line)))
    }
    fields.push(("facts", encode_facts_map(part_facts.get(pk))))
    parts_out.push(@value.Value::string_object(fields))
  }

  let lines_out : Array[@value.Value] = []
  for line in lines {
    let fields : Array[(String, @value.Value)] = []
    fields.push(("number", @value.Value::int(line.number)))
    if find_deepest_part_for_line(indexed, line.start, line.end) is Some(pk) {
      fields.push(("part", @value.Value::String(pk.as_str())))
    }
    fields.push(("start", @value.Value::int(line.start)))
    fields.push(("end", @value.Value::int(line.end)))
    fields.push(("text", @value.Value::String(line.text)))
    lines_out.push(@value.Value::string_object(fields))
  }

  let range_keys : Array[(@view.PartKey, @text.TextRange)] = []
  for rk, _ in range_facts {
    range_keys.push(rk)
  }
  range_keys.sort_by((a, b) => {
    let c = a.0.compare(b.0)
    if c != 0 {
      c
    } else {
      a.1.compare(b.1)
    }
  })
  let ranges_out : Array[@value.Value] = []
  for rk in range_keys {
    let (pk, range) = rk
    ranges_out.push(
      @value.Value::string_object([
        ("part", @value.Value::String(pk.as_str())),
        ("start", @value.Value::int(range.start())),
        ("end", @value.Value::int(range.end())),
        ("facts", encode_facts_map(range_facts.get(rk))),
      ]),
    )
  }

  @value.Value::string_object([
    (
      "resource",
      @value.Value::string_object([
        ("facts", encode_facts_map(Some(whole_facts))),
      ]),
    ),
    ("parts", @value.Value::array(parts_out)),
    ("lines", @value.Value::array(lines_out)),
    ("ranges", @value.Value::array(ranges_out)),
  ])
}

///|
/// Typed failure raised or returned when a Rego classifier target rule value
/// breaks output schema, outline containment, or host output limits (TIER-3,
/// TIER-5, LIMIT-1).
#derive(Eq, Debug)
pub(all) suberror RegoClassifierDecodeError {
  /// The target rule value was neither a Rego set nor a Rego array.
  NotCollection(actual_type~ : String)
  /// The output contained more fact objects than the host limit allows.
  TooManyFactObjects(limit~ : Int64)
  /// The keys and values of the fact objects exceeded the host code-point limit.
  TooManyCodePoints(limit~ : Int64)
  /// One element of the output collection was not an object.
  EntryNotObject(index~ : Int32, actual_type~ : String)
  /// A fact object contained a non-string key.
  NonStringFieldKey(index~ : Int32, actual_type~ : String)
  /// A fact object contained a key outside `part`, `start`, `end`, `key`, `value`.
  UnknownField(index~ : Int32, key~ : String)
  /// A fact object omitted a required key (`part`, `key`, or `value`).
  MissingField(index~ : Int32, key~ : String)
  /// A fact object field did not have the required Rego value type.
  InvalidFieldType(
    index~ : Int32,
    key~ : String,
    expected~ : String,
    actual_type~ : String,
  )
  /// The `part` string could not be parsed as a canonical `PartKey`.
  InvalidPartKey(index~ : Int32, value~ : String)
  /// The `part` key did not exist in the document outline.
  UnknownPart(index~ : Int32, part~ : String)
  /// The `key` string could not be parsed as a valid `FactKey`.
  InvalidFactKey(index~ : Int32, value~ : String)
  /// The `value` string was empty.
  EmptyValue(index~ : Int32)
  /// The fact object provided only one of `start` and `end`.
  IncompleteRange(index~ : Int32, present~ : String, missing~ : String)
  /// `start` or `end` was not an exact 32-bit integer number.
  InvalidRangeBound(index~ : Int32, key~ : String)
  /// `start` and `end` did not form a valid non-negative ordered range.
  InvalidRange(index~ : Int32, start~ : Int32, end~ : Int32)
  /// A range fact targeted a part whose selector is not a `TextSpan`.
  PartHasNoTextRange(index~ : Int32, part~ : String)
  /// A range fact extended outside the `TextSpan` of its part or text.
  RangeOutsidePart(index~ : Int32, part~ : String, start~ : Int32, end~ : Int32)
}

///|
pub extend RegoClassifierDecodeError with Eq::{equal, not_equal}

///|
pub extend RegoClassifierDecodeError with @debug.Debug::{to_repr}

///|
/// Plain-English cause text used inside `classifier-problem` facts.
pub fn RegoClassifierDecodeError::message(
  self : RegoClassifierDecodeError,
) -> String {
  match self {
    NotCollection(actual_type~) =>
      "target rule output must be a set or an array, got \{actual_type}"
    TooManyFactObjects(limit~) => "output has more than \{limit} fact objects"
    TooManyCodePoints(limit~) => "output has more than \{limit} code points"
    EntryNotObject(actual_type~, ..) =>
      "fact entry must be an object, got \{actual_type}"
    NonStringFieldKey(actual_type~, ..) =>
      "fact object key must be a string, got \{actual_type}"
    UnknownField(key~, ..) => "unknown key `\{key}` in fact object"
    MissingField(key~, ..) => "fact object is missing required key `\{key}`"
    InvalidFieldType(key~, expected~, actual_type~, ..) =>
      "fact object key `\{key}` must be \{expected}, got \{actual_type}"
    InvalidPartKey(value~, ..) => "invalid part key `\{value}`"
    UnknownPart(part~, ..) => "unknown part `\{part}`"
    InvalidFactKey(value~, ..) => "invalid fact key `\{value}`"
    EmptyValue(..) => "fact `value` must have at least one character"
    IncompleteRange(present~, missing~, ..) =>
      "fact object has `\{present}` without `\{missing}`"
    InvalidRangeBound(key~, ..) =>
      "fact object key `\{key}` must be a 32-bit integer"
    InvalidRange(start~, end~, ..) => "invalid text range \{start}..\{end}"
    PartHasNoTextRange(part~, ..) => "part `\{part}` has no text range"
    RangeOutsidePart(part~, start~, end~, ..) =>
      "range \{start}..\{end} is outside part `\{part}`"
  }
}

///|
pub impl Show for RegoClassifierDecodeError with fn output(self, logger) {
  logger.write_string(self.message())
}

///|
fn decode_fact_object(
  index : Int32,
  item : @value.Value,
  outline : @view.Outline,
  text_length : Int32,
) -> (@view.Fact, Int32) raise RegoClassifierDecodeError {
  guard item is Object(obj) else {
    raise EntryNotObject(index~, actual_type=item.type_name())
  }
  let mut part_val : @value.Value? = None
  let mut key_val : @value.Value? = None
  let mut value_val : @value.Value? = None
  let mut start_val : @value.Value? = None
  let mut end_val : @value.Value? = None

  for entry in obj.entries() {
    let (k_raw, v_raw) = entry
    guard k_raw is String(k) else {
      raise NonStringFieldKey(index~, actual_type=k_raw.type_name())
    }
    match k {
      "part" => part_val = Some(v_raw)
      "key" => key_val = Some(v_raw)
      "value" => value_val = Some(v_raw)
      "start" => start_val = Some(v_raw)
      "end" => end_val = Some(v_raw)
      _ => raise UnknownField(index~, key=k)
    }
  }

  let part_str = match part_val {
    None => raise MissingField(index~, key="part")
    Some(String(s)) => s
    Some(other) =>
      raise InvalidFieldType(
        index~,
        key="part",
        expected="a string",
        actual_type=other.type_name(),
      )
  }
  let key_str = match key_val {
    None => raise MissingField(index~, key="key")
    Some(String(s)) => s
    Some(other) =>
      raise InvalidFieldType(
        index~,
        key="key",
        expected="a string",
        actual_type=other.type_name(),
      )
  }
  let val_str = match value_val {
    None => raise MissingField(index~, key="value")
    Some(String(s)) => s
    Some(other) =>
      raise InvalidFieldType(
        index~,
        key="value",
        expected="a string",
        actual_type=other.type_name(),
      )
  }

  let part_key = @view.PartKey(part_str) catch {
    _ => raise InvalidPartKey(index~, value=part_str)
  }
  guard outline.part(part_key) is Some(part) else {
    raise UnknownPart(index~, part=part_str)
  }

  let fact_key = @view.FactKey(key_str) catch {
    _ => raise InvalidFactKey(index~, value=key_str)
  }
  if val_str.is_empty() {
    raise EmptyValue(index~)
  }

  let target : @view.Target = match (start_val, end_val) {
    (None, None) => @view.Target::Part(part_key)
    (Some(_), None) =>
      raise IncompleteRange(index~, present="start", missing="end")
    (None, Some(_)) =>
      raise IncompleteRange(index~, present="end", missing="start")
    (Some(s_raw), Some(e_raw)) => {
      let start = match s_raw {
        Number(d) =>
          match d.to_int() {
            Some(n) => n
            None => raise InvalidRangeBound(index~, key="start")
          }
        other =>
          raise InvalidFieldType(
            index~,
            key="start",
            expected="an integer",
            actual_type=other.type_name(),
          )
      }
      let end = match e_raw {
        Number(d) =>
          match d.to_int() {
            Some(n) => n
            None => raise InvalidRangeBound(index~, key="end")
          }
        other =>
          raise InvalidFieldType(
            index~,
            key="end",
            expected="an integer",
            actual_type=other.type_name(),
          )
      }
      let range = @text.TextRange(start~, end~) catch {
        _ => raise InvalidRange(index~, start~, end~)
      }
      match part.selector() {
        TextSpan(part_range) =>
          if range.start() < part_range.start() ||
            range.end() > part_range.end() ||
            range.end() > text_length {
            raise RangeOutsidePart(index~, part=part_str, start~, end~)
          }
        Scheme(_, _) => raise PartHasNoTextRange(index~, part=part_str)
      }
      @view.Target::Within(part_key, range)
    }
  }

  let entry_cps = code_point_count(key_str) + code_point_count(val_str)
  (@view.Fact(target~, key=fact_key, value=val_str), entry_cps)
}

///|
/// Decodes and validates the target rule value of a Rego classifier into
/// `@view.Fact` values against `outline`, `text`, and `limits` (TIER-3, TIER-5,
/// LIMIT-1).
///
/// Validation is all-or-nothing: any invalid entry or output limit violation
/// rejects the entire result without emitting partial facts.
pub fn decode_rego_classifier_output(
  raw : @value.Value,
  outline : @view.Outline,
  text : @text.DocumentText,
  limits : RegoClassifierLimits,
) -> ReadOnlyArray[@view.Fact] raise RegoClassifierDecodeError {
  let items : ReadOnlyArray[@value.Value] = match raw {
    Array(arr) => arr
    Set(set) => set.items()
    other => raise NotCollection(actual_type=other.type_name())
  }

  let line_count = count_document_lines(text)
  let max_objs = limits.fact_object_limit(line_count)
  if items.length().to_int64() > max_objs {
    raise TooManyFactObjects(limit=max_objs)
  }

  let text_len = text.length()
  let max_cps = limits.code_point_limit(text_len)
  let out : Array[@view.Fact] = []
  let mut total_cps : Int64 = 0L

  for index, item in items {
    let (fact, entry_cps) = decode_fact_object(index, item, outline, text_len)
    total_cps = total_cps + entry_cps.to_int64()
    if total_cps > max_cps {
      raise TooManyCodePoints(limit=max_cps)
    }
    out.push(fact)
  }

  ReadOnlyArray::from_array(out[:])
}

///|
/// Raised when constructing a built-in profile classifier source with a blank
/// or multiline profile name.
#derive(Eq, Debug)
pub(all) suberror ProfileNameError {
  BlankProfileName(String)
  MultilineProfileName(String)
}

///|
pub extend ProfileNameError with Eq::{equal, not_equal}

///|
pub extend ProfileNameError with @debug.Debug::{to_repr}

///|
/// Identifies the rule source of a Rego classifier for `classifier-problem`
/// messages and view step accounting (TIER-5, LIMIT-1).
#derive(Eq, Debug)
pub enum RegoClassifierSource {
  /// A rule pack or standalone policy file at its rule-plan origin path.
  RuleFile(PackOrigin)
  /// A built-in profile of the product (takes no steps from the view total).
  BuiltInProfile(String)
}

///|
pub extend RegoClassifierSource with Eq::{equal, not_equal}

///|
pub extend RegoClassifierSource with @debug.Debug::{to_repr}

///|
/// Constructs a `RuleFile` classifier source from a validated `PackOrigin`.
pub fn RegoClassifierSource::rule_file(
  origin : PackOrigin,
) -> RegoClassifierSource {
  RuleFile(origin)
}

///|
/// Constructs a validated `BuiltInProfile` classifier source, rejecting blank
/// or multiline profile names.
pub fn RegoClassifierSource::built_in_profile(
  name : String,
) -> RegoClassifierSource raise ProfileNameError {
  if name.contains("\n") || name.contains("\r") {
    raise MultilineProfileName(name)
  }
  if name.trim(chars=" \t").is_empty() {
    raise BlankProfileName(name)
  }
  BuiltInProfile(name)
}

///|
/// Returns the display source label used after `<name> in ` in
/// `classifier-problem` values (`<origin>` or `profile <name>`).
pub fn RegoClassifierSource::label(self : RegoClassifierSource) -> String {
  match self {
    RuleFile(origin) => origin.to_string()
    BuiltInProfile(profile_name) => "profile \{profile_name}"
  }
}

///|
/// True when this classifier belongs to a built-in profile and therefore draws
/// zero steps from `ViewStepBudget`.
pub fn RegoClassifierSource::is_built_in(self : RegoClassifierSource) -> Bool {
  match self {
    RuleFile(_) => false
    BuiltInProfile(_) => true
  }
}

///|
fn validate_classifier_rule_path(
  policy : @compile.CompiledPolicy,
  rule_path : ArrayView[String],
  name_str : String,
  line : Int32,
) -> String raise PackError {
  if rule_path.is_empty() {
    raise problem_at(
      line,
      InvalidRego(name_str, "target rule path must not be empty"),
    )
  }
  let target_rule = rule_path[rule_path.length() - 1]
  if target_rule.trim(chars=" \t\r\n").is_empty() {
    raise problem_at(
      line,
      InvalidRego(name_str, "target rule must not be empty"),
    )
  }
  match policy.lookup_node(rule_path) {
    None =>
      raise problem_at(
        line,
        InvalidRego(
          name_str,
          "target rule `\{target_rule}` is not defined in compiled policy",
        ),
      )
    Some(Function(..)) =>
      raise problem_at(
        line,
        InvalidRego(
          name_str,
          "target rule `\{target_rule}` must be a rule, not a parameterized function",
        ),
      )
    Some(_) => target_rule
  }
}

///|
/// A compiled, immutable Rego classifier definition ready to be bound to
/// document views via `RegoClassifier`.
pub struct CompiledRegoClassifier {
  priv name : @knowledge.RuleName
  priv source : RegoClassifierSource
  priv policy : @compile.CompiledPolicy
  priv rule_path : ReadOnlyArray[String]
  priv target_rule : String
  priv own_budget : @vm.StepBudget
}

///|
pub impl Eq for CompiledRegoClassifier with fn equal(self, other) {
  self.name == other.name &&
  self.source == other.source &&
  self.rule_path == other.rule_path &&
  self.target_rule == other.target_rule &&
  self.own_budget == other.own_budget
}

///|
pub impl @debug.Debug for CompiledRegoClassifier with fn to_repr(self) {
  @debug.Repr::ctor("CompiledRegoClassifier", [
    (Some("name"), @debug.Repr(self.name)),
    (Some("source"), @debug.Repr(self.source)),
    (Some("rule_path"), @debug.Repr(self.rule_path)),
    (Some("target_rule"), @debug.Repr(self.target_rule)),
    (Some("own_budget"), @debug.Repr(self.own_budget)),
  ])
}

///|
pub extend CompiledRegoClassifier with Eq::{equal, not_equal}

///|
pub extend CompiledRegoClassifier with @debug.Debug::{to_repr}

///|
/// Parses, compiles, and verifies a Rego classifier module once (TIER-1).
///
/// Raises `PackError` with `InvalidRego` if the module fails parsing or
/// compilation, or if `target_rule` is missing or is a parameterized function.
pub fn CompiledRegoClassifier::compile(
  name~ : @knowledge.RuleName,
  source~ : RegoClassifierSource,
  module_source~ : String,
  target_rule~ : String = "facts",
  own_budget~ : @vm.StepBudget = @vm.StepBudget::default(),
  line~ : Int32 = 1,
) -> CompiledRegoClassifier raise PackError {
  compile_classifier_module(
    name~,
    source~,
    module_source~,
    target_rule~,
    own_budget~,
    line~,
    has_libraries=false,
  )
}

///|
fn compile_classifier_module(
  name~ : @knowledge.RuleName,
  source~ : RegoClassifierSource,
  module_source~ : String,
  target_rule~ : String,
  own_budget~ : @vm.StepBudget,
  line~ : Int32,
  has_libraries~ : Bool,
) -> CompiledRegoClassifier raise PackError {
  let name_str = name.to_string()
  let step_budget = own_budget
  if target_rule.trim(chars=" \t\r\n").is_empty() {
    raise problem_at(
      line,
      InvalidRego(name_str, "target rule must not be empty"),
    )
  }
  let mod = @rego.parse_module(module_source) catch {
    err => raise problem_at(line, InvalidRego(name_str, "\{err}"))
  }
  guard module_package_segments(mod) is Some(pkg_segs) else {
    raise problem_at(
      line,
      InvalidRego(name_str, "package path must use static segments"),
    )
  }
  if has_libraries {
    reject_library_imports(mod, name_str, line)
  }
  let policy = @rego.compile([mod]) catch {
    err => raise problem_at(line, InvalidRego(name_str, "\{err}"))
  }
  let rule_path : Array[String] = pkg_segs
  rule_path.push(target_rule)
  let validated_target = validate_classifier_rule_path(
    policy,
    rule_path[:],
    name_str,
    line,
  )
  {
    name,
    source,
    policy,
    rule_path: ReadOnlyArray::from_array(rule_path[:]),
    target_rule: validated_target,
    own_budget: step_budget,
  }
}

///|
/// Wraps an already-compiled `@compile.CompiledPolicy` and static `rule_path`
/// as a `CompiledRegoClassifier` (for callers that compile a whole policy file
/// once and export multiple rules and classifiers), verifying that `rule_path`
/// resolves to a non-function rule in `policy`.
pub fn CompiledRegoClassifier::from_compiled(
  name~ : @knowledge.RuleName,
  source~ : RegoClassifierSource,
  policy~ : @compile.CompiledPolicy,
  rule_path~ : ArrayView[String],
  own_budget~ : @vm.StepBudget = @vm.StepBudget::default(),
  line~ : Int32 = 1,
) -> CompiledRegoClassifier raise PackError {
  let target_rule = validate_classifier_rule_path(
    policy,
    rule_path,
    name.to_string(),
    line,
  )
  {
    name,
    source,
    policy,
    rule_path: ReadOnlyArray::from_array(rule_path),
    target_rule,
    own_budget,
  }
}

///|
/// The validated kebab-case name of this classifier.
pub fn CompiledRegoClassifier::name(
  self : CompiledRegoClassifier,
) -> @knowledge.RuleName {
  self.name
}

///|
/// The rule source of this classifier.
pub fn CompiledRegoClassifier::source(
  self : CompiledRegoClassifier,
) -> RegoClassifierSource {
  self.source
}

///|
/// The formatted source label used in `classifier-problem` values.
pub fn CompiledRegoClassifier::source_label(
  self : CompiledRegoClassifier,
) -> String {
  self.source.label()
}

///|
/// True when this classifier belongs to a built-in profile.
pub fn CompiledRegoClassifier::is_built_in(
  self : CompiledRegoClassifier,
) -> Bool {
  self.source.is_built_in()
}

///|
/// The compiled Rego policy.
pub fn CompiledRegoClassifier::policy(
  self : CompiledRegoClassifier,
) -> @compile.CompiledPolicy {
  self.policy
}

///|
/// The full Rego rule path (`[...package_segments, target_rule]`).
pub fn CompiledRegoClassifier::rule_path(
  self : CompiledRegoClassifier,
) -> ReadOnlyArray[String] {
  self.rule_path
}

///|
/// The target rule name (default `"facts"`).
pub fn CompiledRegoClassifier::target_rule(
  self : CompiledRegoClassifier,
) -> String {
  self.target_rule
}

///|
/// The classifier's own positive 32-bit step budget.
pub fn CompiledRegoClassifier::own_budget(
  self : CompiledRegoClassifier,
) -> @vm.StepBudget {
  self.own_budget
}

///|
/// Binds this compiled classifier to a per-view `view_budget` (which carries
/// the document's `RegoClassifierLimits`) and an optional document selector
/// predicate for one document view.
pub fn CompiledRegoClassifier::for_view(
  self : CompiledRegoClassifier,
  view_budget~ : ViewStepBudget = ViewStepBudget(
    RegoClassifierLimits::default(),
  ),
  matches_document? : (@view.ClassifierInput) -> Bool,
) -> RegoClassifier {
  RegoClassifier(self, view_budget~, matches_document?)
}

///|
/// Executable Rego classifier implementing `@view.Classifier` (TIER-2, TIER-3,
/// TIER-5, LIMIT-1).
///
/// Evaluates its compiled Rego policy with a fixed Unix-epoch clock, a fixed
/// random seed, and the effective step budget. Any evaluation error, invalid
/// output, or host limit violation yields zero normal facts and one
/// `classifier-problem` fact on `Target::Whole`.
pub struct RegoClassifier {
  priv compiled : CompiledRegoClassifier
  priv view_budget : ViewStepBudget
  priv matches_document : ((@view.ClassifierInput) -> Bool)?
  priv pack_budget : PackStepBudget?
}

///|
/// Constructs a `RegoClassifier` from a compiled definition, a per-view step
/// budget (carrying its `RegoClassifierLimits`), and an optional document
/// selector predicate.
pub fn RegoClassifier::RegoClassifier(
  compiled : CompiledRegoClassifier,
  view_budget~ : ViewStepBudget = ViewStepBudget(
    RegoClassifierLimits::default(),
  ),
  matches_document? : (@view.ClassifierInput) -> Bool,
) -> RegoClassifier {
  { compiled, view_budget, matches_document, pack_budget: None, }
}

///|
fn RegoClassifier::with_pack_budget(
  self : RegoClassifier,
  pack_budget : PackStepBudget?,
) -> RegoClassifier {
  { ..self, pack_budget, }
}

///|
/// Compiles `module_source` and constructs a `RegoClassifier` in one step.
pub fn RegoClassifier::from_source(
  name~ : @knowledge.RuleName,
  source~ : RegoClassifierSource,
  module_source~ : String,
  target_rule~ : String = "facts",
  own_budget~ : @vm.StepBudget = @vm.StepBudget::default(),
  view_budget~ : ViewStepBudget = ViewStepBudget(
    RegoClassifierLimits::default(),
  ),
  matches_document? : (@view.ClassifierInput) -> Bool,
) -> RegoClassifier raise PackError {
  let compiled = CompiledRegoClassifier::compile(
    name~,
    source~,
    module_source~,
    target_rule~,
    own_budget~,
  )
  RegoClassifier(compiled, view_budget~, matches_document?)
}

///|
/// The compiled classifier definition.
pub fn RegoClassifier::compiled(
  self : RegoClassifier,
) -> CompiledRegoClassifier {
  self.compiled
}

///|
/// The rule source of this classifier.
pub fn RegoClassifier::source(self : RegoClassifier) -> RegoClassifierSource {
  self.compiled.source
}

///|
/// The display source label used in `classifier-problem` values.
pub fn RegoClassifier::source_label(self : RegoClassifier) -> String {
  self.compiled.source.label()
}

///|
/// True when this classifier belongs to a built-in profile.
pub fn RegoClassifier::is_built_in(self : RegoClassifier) -> Bool {
  self.compiled.source.is_built_in()
}

///|
/// The classifier's own positive 32-bit step budget.
pub fn RegoClassifier::own_budget(self : RegoClassifier) -> @vm.StepBudget {
  self.compiled.own_budget
}

///|
/// The host limits applied to this classifier (from its bound `ViewStepBudget`).
pub fn RegoClassifier::limits(self : RegoClassifier) -> RegoClassifierLimits {
  self.view_budget.limits()
}

///|
/// The per-view step budget tracker bound to this classifier.
pub fn RegoClassifier::view_budget(self : RegoClassifier) -> ViewStepBudget {
  self.view_budget
}

///|
/// Tracks which limit capped the granted VM step budget so `BudgetExceeded`
/// produces the exact `LIMIT-1` problem message.
priv enum BudgetCap {
  OwnBudget(Int32)
  HostPerClassifier(Int32)
  HostPerView(Int64)
}

///|
fn RegoClassifier::problem_fact(
  self : RegoClassifier,
  cause : String,
) -> ReadOnlyArray[@view.Fact] {
  let msg = "\{self.compiled.name} in \{self.compiled.source.label()}: \{cause}"
  [@view.Fact(target=Whole, key=classifier_problem_key(), value=msg)]
}

///|
fn format_budget_exceeded(cap : BudgetCap) -> String {
  match cap {
    OwnBudget(n) => "step budget of \{n} exceeded"
    HostPerClassifier(n) =>
      "host limit of \{n} steps for one classifier exceeded"
    HostPerView(total) => "host limit of \{total} steps for one view exceeded"
  }
}

///|
pub impl @view.Classifier for RegoClassifier with fn name(self) {
  self.compiled.name.to_string()
}

///|
pub impl @view.Classifier for RegoClassifier with fn classify(self, input) {
  if self.matches_document is Some(pred) {
    if !pred(input) {
      return []
    }
  }

  let limits = self.view_budget.limits()
  let own = self.compiled.own_budget.limit()
  let host_one = limits.per_classifier_steps
  let (effective, base_cap) : (Int32, BudgetCap) = if host_one < own {
    (host_one, HostPerClassifier(host_one))
  } else {
    (own, OwnBudget(own))
  }

  let (granted, cap) : (Int32, BudgetCap) = if self.compiled.source.is_built_in() {
    (effective, base_cap)
  } else {
    let rest = self.view_budget.remaining()
    let total = self.view_budget.total()
    if rest <= 0L {
      return self.problem_fact(format_budget_exceeded(HostPerView(total)))
    }
    let taken = self.view_budget.take(effective)
    if taken < effective {
      (taken, HostPerView(total))
    } else {
      (taken, base_cap)
    }
  }

  let vm_budget = @vm.StepBudget(granted) catch {
    _ => abort("granted step budget is positive")
  }
  let (eff_budget, capped_by_pack) = match self.pack_budget {
    Some(sb) =>
      match sb.effective_cap(vm_budget) {
        Some(pair) => pair
        None => return []
      }
    None => (vm_budget, false)
  }
  let rego_input = build_rego_classifier_input(input)
  let opts = @vm.EngineOptions::default()
    .with_clock(@builtins.Clock::epoch())
    .with_random_seed(@builtins.RandomSeed::default())
    .with_step_budget(eff_budget)

  let eval_res : Result[@value.Value?, @vm.EvalError] = match self.pack_budget {
    Some(sb) => {
      let (res, used) = @vm.eval_rule_counted(
        self.compiled.policy,
        self.compiled.rule_path[:],
        input=Some(rego_input),
        options=opts,
      )
      if sb.record_usage(
          used,
          res is Err(@vm.BudgetExceeded(_)),
          capped_by_pack,
        ) {
        return []
      }
      res
    }
    None =>
      Ok(
        @vm.eval_rule(
          self.compiled.policy,
          self.compiled.rule_path[:],
          input=Some(rego_input),
          options=opts,
        ),
      ) catch {
        err => Err(err)
      }
  }

  match eval_res {
    Err(BudgetExceeded(_)) => self.problem_fact(format_budget_exceeded(cap))
    Err(err) => self.problem_fact("\{err}")
    Ok(None) => []
    Ok(Some(raw)) =>
      decode_rego_classifier_output(raw, input.outline(), input.text(), limits) catch {
        err => self.problem_fact(err.message())
      }
  }
}

///|
pub extend RegoClassifier with @view.Classifier::{name, classify}
