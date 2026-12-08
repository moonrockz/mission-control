// Reusable EARS classifier for resource views (CLS-3).
// Cleans requirement text with `ears_line` rules while keeping a UTF-16 offset
// map back to the document text, parses with `@ears.parse_block`, and emits
// `ears-pattern`, `ears-problem`, and `ears-role` facts in document code points.

///|
/// The canonical kebab-case name of an EARS pattern.
pub fn ears_pattern_name(pattern : @ears.Pattern) -> String {
  match pattern {
    Ubiquitous => "ubiquitous"
    StateDriven => "state-driven"
    EventDriven => "event-driven"
    OptionalFeature => "optional-feature"
    UnwantedBehaviour => "unwanted-behaviour"
    Complex => "complex"
  }
}

///|
/// The canonical kebab-case name of an EARS parse error.
pub fn ears_problem_name(error : @ears.ParseError) -> String {
  match error {
    EmptyRequirement => "empty-requirement"
    ExpectedSystem(..) => "expected-system"
    MissingShall(..) => "missing-shall"
    MissingResponse(..) => "missing-response"
    EmptyClause(..) => "empty-clause"
    MissingSeparator(..) => "missing-separator"
    MissingThen(..) => "missing-then"
    InvalidClauseOrder(..) => "invalid-clause-order"
    UnresolvedPronoun(..) => "unresolved-pronoun"
  }
}

///|
priv struct CleanedText {
  cleaned : String
  /// For each UTF-16 code unit in `cleaned`, its inclusive start UTF-16 offset
  /// in the original document text.
  doc_start : Array[Int32]
  /// For each UTF-16 code unit in `cleaned`, its exclusive end UTF-16 offset
  /// in the original document text.
  doc_end : Array[Int32]
  /// Bounds of the requirement text slice in the original document UTF-16 text.
  slice_u_start : Int32
  slice_u_end : Int32
}

///|
/// Cleans `raw[u_start:u_end]` using `ears_line` rules (strips leading list
/// markers `- `, `* `, `+ `, `<digits>. ` and removes `**` / `__` marks) while
/// recording the exact original UTF-16 offset of every output code unit.
fn clean_for_ears(raw : String, u_start : Int32, u_end : Int32) -> CleanedText {
  let buf = StringBuilder()
  let doc_start : Array[Int32] = []
  let doc_end : Array[Int32] = []
  let mut pos = u_start
  while pos <= u_end {
    let line_start = pos
    let mut line_end = pos
    while line_end < u_end &&
          raw.code_unit_at(line_end) != 10 &&
          raw.code_unit_at(line_end) != 13 {
      line_end += 1
    }
    let eol_start = line_end
    let eol_len = if line_end < u_end {
      if raw.code_unit_at(line_end) == 13 &&
        line_end + 1 < u_end &&
        raw.code_unit_at(line_end + 1) == 10 {
        2
      } else {
        1
      }
    } else {
      0
    }
    // Skip leading spaces and tabs to locate any list marker.
    let mut indent = line_start
    while indent < line_end &&
          (raw.code_unit_at(indent) == 32 || raw.code_unit_at(indent) == 9) {
      indent += 1
    }
    let marker : Int32 = if indent + 2 <= line_end &&
      (
        raw.code_unit_at(indent) == 45 || // '-'
        raw.code_unit_at(indent) == 42 || // '*'
        raw.code_unit_at(indent) == // '+'
        43
      ) &&
      raw.code_unit_at(indent + 1) == 32 {
      2
    } else {
      let mut d = indent
      while d < line_end &&
            raw.code_unit_at(d) >= 48 &&
            raw.code_unit_at(d) <= 57 {
        d += 1
      }
      if d > indent &&
        d + 2 <= line_end &&
        raw.code_unit_at(d) == 46 && // '.'
        raw.code_unit_at(d + 1) == 32 {
        d - indent + 2
      } else {
        0
      }
    }
    let mut i = indent + marker
    while i < line_end {
      let cu = raw.code_unit_at(i)
      if i + 1 < line_end &&
        (
          (cu == 42 && raw.code_unit_at(i + 1) == 42) || // "**"
          (
            cu == 95 &&
            raw.code_unit_at(i + 1) == // "__"
            95
          )
        ) {
        i += 2
        continue
      }
      if cu >= 0xD800 && cu <= 0xDBFF && i + 1 < line_end {
        let low = raw.code_unit_at(i + 1)
        if low >= 0xDC00 && low <= 0xDFFF {
          let cp = 0x10000 +
            ((cu.to_int() - 0xD800) << 10) +
            (low.to_int() - 0xDC00)
          buf.write_char(cp.unsafe_to_char())
          doc_start.push(i)
          doc_end.push(i + 2)
          doc_start.push(i)
          doc_end.push(i + 2)
          i += 2
          continue
        }
      }
      buf.write_char(cu.to_int().unsafe_to_char())
      doc_start.push(i)
      doc_end.push(i + 1)
      i += 1
    }
    if eol_len > 0 {
      buf.write_char('\n')
      doc_start.push(eol_start)
      doc_end.push(eol_start + eol_len)
      pos = eol_start + eol_len
    } else {
      break
    }
  }
  {
    cleaned: buf.to_string(),
    doc_start,
    doc_end,
    slice_u_start: u_start,
    slice_u_end: u_end,
  }
}

///|
/// Counts non-overlapping occurrences of the 2-code-unit delimiter `(ch, ch)`
/// in `raw[start:end]`.
fn count_double_mark(
  raw : String,
  start : Int32,
  end : Int32,
  ch : UInt16,
) -> Int32 {
  let mut count = 0
  let mut i = start
  while i + 1 < end {
    if raw.code_unit_at(i) == ch && raw.code_unit_at(i + 1) == ch {
      count += 1
      i += 2
    } else {
      i += 1
    }
  }
  count
}

///|
/// Balances an odd count of `**` or `__` inside `[u_start, u_end)` by
/// including an immediately adjacent matching mark inside `[min_u, max_u]`.
fn balance_mark(
  raw : String,
  u_start : Int32,
  u_end : Int32,
  min_u : Int32,
  max_u : Int32,
  ch : UInt16,
) -> (Int32, Int32) {
  if count_double_mark(raw, u_start, u_end, ch) % 2 == 0 {
    return (u_start, u_end)
  }
  if u_start >= min_u + 2 &&
    raw.code_unit_at(u_start - 2) == ch &&
    raw.code_unit_at(u_start - 1) == ch {
    return (u_start - 2, u_end)
  }
  if u_end + 2 <= max_u &&
    raw.code_unit_at(u_end) == ch &&
    raw.code_unit_at(u_end + 1) == ch {
    return (u_start, u_end + 2)
  }
  (u_start, u_end)
}

///|
fn map_cleaned_span(
  text : @text.DocumentText,
  cleaned : CleanedText,
  c_start : Int32,
  c_end : Int32,
) -> @text.TextRange? {
  if c_start < 0 || c_end <= c_start || c_end > cleaned.doc_start.length() {
    return None
  }
  let raw = text.as_str()
  let mut u_start = cleaned.doc_start[c_start]
  let mut u_end = cleaned.doc_end[c_end - 1]
  let (s1, e1) = balance_mark(
    raw,
    u_start,
    u_end,
    cleaned.slice_u_start,
    cleaned.slice_u_end,
    42, // '*'
  )
  u_start = s1
  u_end = e1
  let (s2, e2) = balance_mark(
    raw,
    u_start,
    u_end,
    cleaned.slice_u_start,
    cleaned.slice_u_end,
    95, // '_'
  )
  u_start = s2
  u_end = e2
  let cp_start = text.code_point_offset(u_start) catch { _ => return None }
  let cp_end = text.code_point_offset(u_end) catch { _ => return None }
  try @text.TextRange(start=cp_start, end=cp_end) catch {
    _ => None
  } noraise {
    r => Some(r)
  }
}

///|
/// Finds the deepest descendant of `root_key` in `outline` whose `TextSpan`
/// completely contains `range`, falling back to `root_key`.
fn deepest_enclosing_part(
  outline : @view.Outline?,
  root_key : @view.PartKey,
  range : @text.TextRange,
) -> @view.PartKey {
  guard outline is Some(ol) else { return root_key }
  guard ol.part(root_key) is Some(root_part) else { return root_key }
  fn descend(part : @view.Part) -> @view.PartKey {
    for child in part.parts() {
      if child.selector() is TextSpan(cr) &&
        cr.start() <= range.start() &&
        cr.end() >= range.end() {
        return descend(child)
      }
    }
    part.key()
  }
  descend(root_part)
}

///|
fn fact_key_unchecked(name : String) -> @view.FactKey {
  @view.FactKey(name) catch {
    _ => abort("invalid built-in fact key: \{name}")
  }
}

///|
/// Computes the summary EARS pattern of a requirement part from its parsed
/// sentence patterns: `complex` if any sentence is complex, else the first
/// non-ubiquitous pattern, else `ubiquitous`; `None` if no sentence parsed.
fn summary_ears_pattern(patterns : Array[@ears.Pattern]) -> String? {
  if patterns.is_empty() {
    return None
  }
  for p in patterns {
    if p is Complex {
      return Some("complex")
    }
  }
  for p in patterns {
    if !(p is Ubiquitous) {
      return Some(ears_pattern_name(p))
    }
  }
  Some("ubiquitous")
}

///|
/// Classifies the requirement text in `range` of `part` with `dialects`.
///
/// Emits:
/// - `Within(target_part, sent_range)` -> `ears-pattern` for each parsed sentence
/// - `Within(target_part, role_range)` -> `ears-role` for each role of each parsed sentence
/// - `Within(target_part, diag_range)` -> `ears-problem` for each unparsed sentence
/// - `Part(part)` -> `ears-pattern` summary when at least one sentence parses
///
/// When `outline` is given, each `Within` fact targets the deepest part inside
/// `part` whose text span encloses the range (for example, the paragraph part
/// inside a requirement section).
pub fn classify_ears_range(
  text : @text.DocumentText,
  part : @view.PartKey,
  range : @text.TextRange,
  dialects : ArrayView[&@ears.Dialect],
  outline? : @view.Outline,
) -> ReadOnlyArray[@view.Fact] {
  let u_start = text.utf16_offset(range.start()) catch { _ => return [] }
  let u_end = text.utf16_offset(range.end()) catch { _ => return [] }
  if u_end <= u_start {
    return []
  }
  let cleaned = clean_for_ears(text.as_str(), u_start, u_end)
  let spec = @ears.parse_block(cleaned.cleaned, dialects~)
  let pattern_key = fact_key_unchecked("ears-pattern")
  let problem_key = fact_key_unchecked("ears-problem")
  let role_key = fact_key_unchecked("ears-role")
  let facts : Array[@view.Fact] = []
  let sentence_patterns : Array[@ears.Pattern] = []
  for occ in spec.requirements() {
    let pattern = occ.requirement().pattern()
    sentence_patterns.push(pattern)
    if occ.origin() is Text(span) {
      if map_cleaned_span(text, cleaned, span.start_offset(), span.end_offset())
        is Some(sent_range) {
        let target_part = deepest_enclosing_part(outline, part, sent_range)
        facts.push(
          @view.Fact(
            target=Within(target_part, sent_range),
            key=pattern_key,
            value=ears_pattern_name(pattern),
          ),
        )
      }
      for role_span in occ.role_ranges().spans() {
        let r = role_span.range()
        if map_cleaned_span(text, cleaned, r.start(), r.end())
          is Some(role_range) {
          let target_part = deepest_enclosing_part(outline, part, role_range)
          facts.push(
            @view.Fact(
              target=Within(target_part, role_range),
              key=role_key,
              value=role_span.role().as_str(),
            ),
          )
        }
      }
    }
  }
  for diag in spec.diagnostics() {
    if diag.origin() is Text(span) {
      if map_cleaned_span(text, cleaned, span.start_offset(), span.end_offset())
        is Some(diag_range) {
        let target_part = deepest_enclosing_part(outline, part, diag_range)
        facts.push(
          @view.Fact(
            target=Within(target_part, diag_range),
            key=problem_key,
            value=ears_problem_name(diag.error()),
          ),
        )
      }
    }
  }
  if summary_ears_pattern(sentence_patterns) is Some(summary) {
    facts.push(
      @view.Fact(
        target=@view.Target::Part(part),
        key=pattern_key,
        value=summary,
      ),
    )
  }
  ReadOnlyArray::from_array(facts[:])
}

///|
/// A reusable `@view.Classifier` that runs `classify_ears_range` over
/// requirement text ranges selected from each resource's `ClassifierInput`.
pub struct EarsClassifier {
  priv classifier_name : String
  priv dialects : ReadOnlyArray[&@ears.Dialect]
  priv select_ranges : (@view.ClassifierInput) -> Array[
    (@view.PartKey, @text.TextRange),
  ]
}

///|
/// Builds an `EarsClassifier` with `dialects` and a range-selection function.
pub fn EarsClassifier::EarsClassifier(
  name~ : String = "ears",
  dialects : ArrayView[&@ears.Dialect],
  select_ranges : (@view.ClassifierInput) -> Array[
    (@view.PartKey, @text.TextRange),
  ],
) -> EarsClassifier {
  {
    classifier_name: name,
    dialects: ReadOnlyArray::from_array(dialects),
    select_ranges,
  }
}

///|
pub impl @view.Classifier for EarsClassifier with fn name(self) {
  self.classifier_name
}

///|
pub impl @view.Classifier for EarsClassifier with fn classify(self, input) {
  let ranges = (self.select_ranges)(input)
  let out : Array[@view.Fact] = []
  let outline = input.outline()
  let text = input.text()
  for pair in ranges {
    let (part, range) = pair
    let facts = classify_ears_range(
      text,
      part,
      range,
      self.dialects[:],
      outline~,
    )
    for f in facts {
      out.push(f)
    }
  }
  ReadOnlyArray::from_array(out[:])
}
