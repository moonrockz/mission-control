// Classifier rules in YAML rule packs: templates, part patterns, parsing,
// and execution as @view.Classifier (CLS-1, CLS-2, TRUST-1).

///|
/// A literal-and-capture template such as `Step {number}: {name}`.
///
/// `literals` always has `captures.length() + 1` elements:
/// `literals[0] + {captures[0]} + literals[1] + ... + literals[k]`.
#derive(Eq, Debug)
pub struct Template {
  priv raw : String
  priv literals : ReadOnlyArray[String]
  priv captures : ReadOnlyArray[String]
}

///|
pub extend Template with Eq::{equal, not_equal}

///|
pub extend Template with @debug.Debug::{to_repr}

///|
/// The original template text.
pub fn Template::raw(self : Template) -> String {
  self.raw
}

///|
/// The capture names declared in the template, in order.
pub fn Template::captures(self : Template) -> ReadOnlyArray[String] {
  self.captures
}

///|
fn is_capture_name_char(ch : Char) -> Bool {
  (ch >= 'a' && ch <= 'z') ||
  (ch >= 'A' && ch <= 'Z') ||
  (ch >= '0' && ch <= '9') ||
  ch == '-' ||
  ch == '_'
}

///|
fn parse_template(
  rule_name : String,
  raw : String,
  line : Int32,
) -> Template raise PackError {
  let literals : Array[String] = []
  let captures : Array[String] = []
  let len = raw.length()
  let mut i = 0
  let mut lit_start = 0
  while i < len {
    let ch = raw.code_unit_at(i)
    if ch == '{' {
      literals.push(raw[lit_start:i].to_owned())
      let start = i + 1
      let mut end = start
      while end < len && raw.code_unit_at(end) != '}' {
        if raw.code_unit_at(end) == '{' {
          raise problem_at(
            line,
            InvalidTemplate(rule_name, "nested `{` in template `\{raw}`"),
          )
        }
        end += 1
      }
      if end >= len {
        raise problem_at(
          line,
          InvalidTemplate(rule_name, "unclosed `{` in template `\{raw}`"),
        )
      }
      let name = raw[start:end].to_owned()
      if name.is_empty() || !name.iter().all(is_capture_name_char) {
        raise problem_at(
          line,
          InvalidTemplate(
            rule_name,
            "invalid capture name `{\{name}}` in template `\{raw}`",
          ),
        )
      }
      captures.push(name)
      i = end + 1
      lit_start = i
    } else if ch == '}' {
      raise problem_at(
        line,
        InvalidTemplate(rule_name, "unexpected `}` in template `\{raw}`"),
      )
    } else {
      i += 1
    }
  }
  literals.push(raw[lit_start:len].to_owned())
  {
    raw,
    literals: ReadOnlyArray::from_array(literals[:]),
    captures: ReadOnlyArray::from_array(captures[:]),
  }
}

///|
fn match_captures_from(
  input : String,
  haystack : String,
  literals : ReadOnlyArray[String],
  captures : ReadOnlyArray[String],
  cap_idx : Int32,
  pos : Int32,
  out : Map[String, String],
) -> Bool {
  let k = captures.length()
  let next_lit = literals[cap_idx + 1]
  if cap_idx == k - 1 {
    if next_lit.is_empty() {
      let val = input[pos:].trim(chars=" \t\r\n").to_owned()
      out[captures[cap_idx]] = val
      return true
    }
    let end = input.length() - next_lit.length()
    if end < pos {
      return false
    }
    if haystack[end:].to_owned() != next_lit {
      return false
    }
    let val = input[pos:end].trim(chars=" \t\r\n").to_owned()
    out[captures[cap_idx]] = val
    return true
  }
  // Middle capture: search leftmost occurrences of `next_lit` from `pos` onward
  // so the shortest capture wins from the first capture to the last.
  if next_lit.is_empty() {
    for split in pos..<=input.length() {
      let val = input[pos:split].trim(chars=" \t\r\n").to_owned()
      out[captures[cap_idx]] = val
      if match_captures_from(
          input,
          haystack,
          literals,
          captures,
          cap_idx + 1,
          split,
          out,
        ) {
        return true
      }
    }
    return false
  }
  let mut search = pos
  while search + next_lit.length() <= haystack.length() {
    match haystack[search:].find(next_lit) {
      None => return false
      Some(rel) => {
        let hit = search + rel
        let val = input[pos:hit].trim(chars=" \t\r\n").to_owned()
        out[captures[cap_idx]] = val
        if match_captures_from(
            input,
            haystack,
            literals,
            captures,
            cap_idx + 1,
            hit + next_lit.length(),
            out,
          ) {
          return true
        }
        search = hit + 1
      }
    }
  }
  false
}

///|
/// Matches `input` against this template. Returns captured values (trimmed of
/// surrounding white space) when the full input matches, or `None` otherwise.
/// Shortest capture wins from first capture to last.
pub fn Template::match_text(
  self : Template,
  input : String,
  ignore_case~ : Bool = false,
) -> Map[String, String]? {
  let haystack = if ignore_case { input.to_lower() } else { input }
  let folded_lits : ReadOnlyArray[String] = if ignore_case {
    ReadOnlyArray::from_array(
      self.literals.iter().map(s => s.to_lower()).collect()[:],
    )
  } else {
    self.literals
  }
  let l0 = folded_lits[0]
  if !haystack.has_prefix(l0) {
    return None
  }
  if self.captures.is_empty() {
    if haystack.length() == l0.length() {
      return Some(Map([]))
    } else {
      return None
    }
  }
  let out : Map[String, String] = Map([])
  if match_captures_from(
      input,
      haystack,
      folded_lits,
      self.captures,
      0,
      l0.length(),
      out,
    ) {
    Some(out)
  } else {
    None
  }
}

///|
/// Substitutes captured values into an assert template. Returns `None` if any
/// referenced capture is empty (CLS-2 empty-capture rule).
fn Template::render(self : Template, captures : Map[String, String]) -> String? {
  let out = StringBuilder()
  out.write_string(self.literals[0])
  for i, name in self.captures {
    match captures.get(name) {
      Some(val) if !val.is_empty() => out.write_string(val)
      _ => return None
    }
    out.write_string(self.literals[i + 1])
  }
  Some(out.to_string())
}

///|
/// Which part kind a classifier pattern matches.
#derive(Eq, Debug)
pub(all) enum KindPattern {
  Section
  Heading
  Paragraph
  List
  ListItem
  Table
  CodeBlock
  Quote
  Custom(String)
}

///|
pub extend KindPattern with Eq::{equal, not_equal}

///|
pub extend KindPattern with @debug.Debug::{to_repr}

///|
fn parse_kind_pattern(text : String) -> KindPattern {
  match text {
    "section" => Section
    "heading" => Heading
    "paragraph" => Paragraph
    "list" => List
    "list-item" => ListItem
    "table" => Table
    "code-block" => CodeBlock
    "quote" => Quote
    other => Custom(other)
  }
}

///|
fn KindPattern::matches(self : KindPattern, kind : @view.PartKind) -> Bool {
  match (self, kind) {
    (Section, Section(..)) => true
    (Heading, Heading(..)) => true
    (Paragraph, Paragraph) => true
    (List, List) => true
    (ListItem, ListItem) => true
    (Table, Table) => true
    (CodeBlock, CodeBlock) => true
    (Quote, Quote) => true
    (Custom(a), Custom(b)) => a == b
    _ => false
  }
}

///|
/// The part-matching pattern of a classifier rule (`match`).
#derive(Eq, Debug)
pub struct PartPattern {
  priv kind : KindPattern?
  priv level : Int32?
  priv title : Template?
  priv text : Template?
  priv inside : ReadOnlyArray[(@view.FactKey, String)]
}

///|
pub extend PartPattern with Eq::{equal, not_equal}

///|
pub extend PartPattern with @debug.Debug::{to_repr}

///|
/// Required part kind for the pattern, if any.
pub fn PartPattern::kind(self : PartPattern) -> KindPattern? {
  self.kind
}

///|
/// Required section or heading level for the pattern, if any.
pub fn PartPattern::level(self : PartPattern) -> Int32? {
  self.level
}

///|
/// Template that must match the part title, if any.
pub fn PartPattern::title(self : PartPattern) -> Template? {
  self.title
}

///|
/// Template that must match the part source text, if any.
pub fn PartPattern::text(self : PartPattern) -> Template? {
  self.text
}

///|
/// Enclosing ancestor facts required by the `inside` clause.
pub fn PartPattern::inside(
  self : PartPattern,
) -> ReadOnlyArray[(@view.FactKey, String)] {
  self.inside
}

///|
/// The pattern-matching body of a pattern classifier rule (`match`, `assert`,
/// `where`, `ignore-case`).
#derive(Eq, Debug)
pub struct PatternClassifierBody {
  priv pattern : PartPattern
  priv ignore_case : Bool
  priv where_clauses : ReadOnlyArray[(String, ReadOnlyArray[String])]
  priv assertions : ReadOnlyArray[(@view.FactKey, Template)]
}

///|
pub extend PatternClassifierBody with Eq::{equal, not_equal}

///|
pub extend PatternClassifierBody with @debug.Debug::{to_repr}

///|
/// Part pattern matched against parts of the document outline.
pub fn PatternClassifierBody::pattern(
  self : PatternClassifierBody,
) -> PartPattern {
  self.pattern
}

///|
/// Whether template matching ignores ASCII letter case.
pub fn PatternClassifierBody::ignore_case(self : PatternClassifierBody) -> Bool {
  self.ignore_case
}

///|
/// Allowed values for named captures declared under `where`.
pub fn PatternClassifierBody::where_clauses(
  self : PatternClassifierBody,
) -> ReadOnlyArray[(String, ReadOnlyArray[String])] {
  self.where_clauses
}

///|
/// Fact key and template pairs asserted for each matching part.
pub fn PatternClassifierBody::assertions(
  self : PatternClassifierBody,
) -> ReadOnlyArray[(@view.FactKey, Template)] {
  self.assertions
}

///|
/// The body of a classifier rule that asks an extension for its facts (KEY-1
/// of the change `add-classifier-extensions`).
#derive(Eq, Debug)
pub struct ExtensionClassifierBody {
  priv extension : @extension.ExtensionName
  /// The rule pack of the rule, for the message of a failed call.
  priv source : RegoClassifierSource
}

///|
pub extend ExtensionClassifierBody with Eq::{equal, not_equal}

///|
pub extend ExtensionClassifierBody with @debug.Debug::{to_repr}

///|
/// The extension that the rule names.
pub fn ExtensionClassifierBody::extension(
  self : ExtensionClassifierBody,
) -> @extension.ExtensionName {
  self.extension
}

///|
/// The body of a YAML `classify` rule: a part pattern with assertions, a
/// compiled Rego classifier module (TIER-1), or the name of an extension.
#derive(Eq, Debug)
pub enum ClassifierBody {
  Pattern(PatternClassifierBody)
  Rego(CompiledRegoClassifier)
  Extension(ExtensionClassifierBody)
}

///|
pub extend ClassifierBody with Eq::{equal, not_equal}

///|
pub extend ClassifierBody with @debug.Debug::{to_repr}

///|
/// One classifier rule parsed from the `classify` section of a YAML rule pack.
#derive(Eq, Debug)
pub struct ClassifierRule {
  priv name : @knowledge.RuleName
  priv in_selector : Selector?
  priv body : ClassifierBody
  priv line : Int32
}

///|
pub extend ClassifierRule with Eq::{equal, not_equal}

///|
pub extend ClassifierRule with @debug.Debug::{to_repr}

///|
/// The unique kebab-case name of this classifier rule.
pub fn ClassifierRule::name(self : ClassifierRule) -> @knowledge.RuleName {
  self.name
}

///|
/// Document selector restricting which resources this rule runs on, if any.
pub fn ClassifierRule::in_selector(self : ClassifierRule) -> Selector? {
  self.in_selector
}

///|
/// The classifier body: either a part pattern or a compiled Rego classifier.
pub fn ClassifierRule::body(self : ClassifierRule) -> ClassifierBody {
  self.body
}

///|
/// True when this classifier rule uses a Rego module (`rego:`).
pub fn ClassifierRule::is_rego(self : ClassifierRule) -> Bool {
  self.body is Rego(_)
}

///|
/// The compiled Rego classifier when this rule uses `rego:`, else `None`.
pub fn ClassifierRule::compiled_rego(
  self : ClassifierRule,
) -> CompiledRegoClassifier? {
  match self.body {
    Rego(compiled) => Some(compiled)
    Pattern(_) | Extension(_) => None
  }
}

///|
/// The pattern classifier body when this rule uses `match`/`assert`, else `None`.
pub fn ClassifierRule::pattern_body(
  self : ClassifierRule,
) -> PatternClassifierBody? {
  match self.body {
    Pattern(b) => Some(b)
    Rego(_) | Extension(_) => None
  }
}

///|
/// The extension that this rule asks for its facts, when it has the key
/// `extension`, else `None`.
pub fn ClassifierRule::extension_name(
  self : ClassifierRule,
) -> @extension.ExtensionName? {
  match self.body {
    Extension(body) => Some(body.extension)
    Pattern(_) | Rego(_) => None
  }
}

///|
/// One-based source line where this classifier rule is declared in its pack.
pub fn ClassifierRule::line(self : ClassifierRule) -> Int32 {
  self.line
}

///|
fn parse_fact_mapping(
  node : Node,
  key : String,
) -> ReadOnlyArray[(@view.FactKey, String)] raise PackError {
  let entries = mapping(node, key)
  if entries.is_empty() {
    raise problem_at(node.line(), WrongShape(key, "a non-empty mapping"))
  }
  let out : Array[(@view.FactKey, String)] = []
  for entry in entries {
    let (k, line, val_node) = entry
    let fk = @view.FactKey(k) catch {
      _ => raise problem_at(line, InvalidFactKey(k))
    }
    let v = text(val_node, k)
    out.push((fk, v))
  }
  ReadOnlyArray::from_array(out[:])
}

///|
fn parse_classifier_rule(
  node : Node,
  classifier_source : RegoClassifierSource,
  has_libraries : Bool,
) -> ClassifierRule raise PackError {
  let line = node.line()
  let entries = mapping(node, "classify")
  only_keys(entries, [
    "name", "in", "match", "where", "ignore-case", "assert", "rego", "extension",
  ])
  let name = rule_name(require(entries, "name", line), "name")
  let name_str = name.to_string()
  let in_selector = match get(entries, "in") {
    Some(n) => Some(selector_doc_only(n, "in"))
    None => None
  }
  if get_with_line(entries, "extension") is Some((extension_line, node)) {
    for conflict in ["match", "where", "ignore-case", "assert", "rego"] {
      if get(entries, conflict) is Some(_) {
        raise problem_at(
          extension_line,
          InvalidRuleKey(
            name_str,
            "extension",
            "cannot be combined with `\{conflict}`",
          ),
        )
      }
    }
    let value = match node {
      Scalar(scalar, _, _) => scalar
      _ =>
        raise problem_at(
          extension_line,
          InvalidRuleKey(
            name_str, "extension", "must be the name of an extension",
          ),
        )
    }
    let extension = @extension.ExtensionName(value) catch {
      _ =>
        raise problem_at(
          extension_line,
          InvalidRuleKey(
            name_str,
            "extension",
            "`\{value}` is not an extension name: lower-case letters, digits and single hyphens, with a letter first",
          ),
        )
    }
    return {
      name,
      in_selector,
      body: Extension({ extension, source: classifier_source, }),
      line,
    }
  }
  if get_with_line(entries, "rego") is Some((rego_line, rego_node)) {
    for conflict in ["match", "assert", "where", "ignore-case"] {
      if get(entries, conflict) is Some(_) {
        raise problem_at(
          rego_line,
          InvalidRuleKey(
            name_str,
            "rego",
            "cannot be combined with `\{conflict}`",
          ),
        )
      }
    }
    let (module_source, target_rule, own_budget) : (
      String,
      String,
      @vm.StepBudget,
    ) = match rego_node {
      Scalar(_) => (text(rego_node, "rego"), "facts", @vm.StepBudget::default())
      Mapping(_) => {
        let spec = mapping(rego_node, "rego")
        only_keys(spec, ["module", "rule", "budget"])
        let src = text(require(spec, "module", rego_node.line()), "module")
        let r_name = match get(spec, "rule") {
          Some(rn) => text(rn, "rule")
          None => "facts"
        }
        let b = match get(spec, "budget") {
          Some(bn) => {
            let raw_n = count(bn, "budget")
            @vm.StepBudget(raw_n) catch {
              err =>
                raise problem_at(bn.line(), InvalidRego(name_str, "\{err}"))
            }
          }
          None => @vm.StepBudget::default()
        }
        (src, r_name, b)
      }
      _ =>
        raise problem_at(
          rego_node.line(),
          WrongShape("rego", "a Rego source string or a mapping"),
        )
    }
    let compiled = compile_classifier_module(
      has_libraries~,
      name~,
      source=classifier_source,
      module_source~,
      target_rule~,
      own_budget~,
      line=rego_line,
    )
    return { name, in_selector, body: Rego(compiled), line, }
  }
  let match_node = require(entries, "match", line)
  let match_entries = mapping(match_node, "match")
  only_keys(match_entries, ["kind", "level", "title", "text", "inside"])
  let kind = match get(match_entries, "kind") {
    Some(n) => Some(parse_kind_pattern(text(n, "kind")))
    None => None
  }
  let level = match get(match_entries, "level") {
    Some(n) => {
      let lv = count(n, "level")
      if lv < 1 {
        raise problem_at(n.line(), InvalidCount("level", lv.to_string()))
      }
      Some(lv)
    }
    None => None
  }
  let title = match get(match_entries, "title") {
    Some(n) => Some(parse_template(name_str, text(n, "title"), n.line()))
    None => None
  }
  let text_tpl = match get(match_entries, "text") {
    Some(n) => Some(parse_template(name_str, text(n, "text"), n.line()))
    None => None
  }
  let inside : ReadOnlyArray[(@view.FactKey, String)] = match
    get(match_entries, "inside") {
    Some(n) => parse_fact_mapping(n, "inside")
    None => []
  }
  let declared_captures : Array[String] = []
  if title is Some(t) {
    for c in t.captures() {
      if !declared_captures.contains(c) {
        declared_captures.push(c)
      }
    }
  }
  if text_tpl is Some(t) {
    for c in t.captures() {
      if !declared_captures.contains(c) {
        declared_captures.push(c)
      }
    }
  }
  let ignore_case = match get(entries, "ignore-case") {
    Some(n) => boolean(n, "ignore-case")
    None => false
  }
  let where_clauses : Array[(String, ReadOnlyArray[String])] = []
  if get(entries, "where") is Some(wn) {
    for entry in mapping(wn, "where") {
      let (cap, cap_line, vals_node) = entry
      if !declared_captures.contains(cap) {
        raise problem_at(cap_line, UnknownCapture(name_str, cap))
      }
      let allowed = texts(vals_node, cap)
      if allowed.is_empty() {
        raise problem_at(
          vals_node.line(),
          WrongShape(cap, "a list that is not empty"),
        )
      }
      where_clauses.push((cap, ReadOnlyArray::from_array(allowed[:])))
    }
  }
  let assert_node = require(entries, "assert", line)
  let assert_entries = mapping(assert_node, "assert")
  if assert_entries.is_empty() {
    raise problem_at(
      assert_node.line(),
      WrongShape("assert", "a non-empty mapping"),
    )
  }
  let assertions : Array[(@view.FactKey, Template)] = []
  for entry in assert_entries {
    let (k, k_line, val_node) = entry
    let fk = @view.FactKey(k) catch {
      _ => raise problem_at(k_line, InvalidFactKey(k))
    }
    let tpl = parse_template(name_str, text(val_node, k), val_node.line())
    for cap in tpl.captures() {
      if !declared_captures.contains(cap) {
        raise problem_at(val_node.line(), UnknownCapture(name_str, cap))
      }
    }
    assertions.push((fk, tpl))
  }
  {
    name,
    in_selector,
    body: Pattern({
      pattern: { kind, level, title, text: text_tpl, inside, },
      ignore_case,
      where_clauses: ReadOnlyArray::from_array(where_clauses[:]),
      assertions: ReadOnlyArray::from_array(assertions[:]),
    }),
    line,
  }
}

///|
fn part_level(kind : @view.PartKind) -> Int32? {
  match kind {
    Section(level~) | Heading(level~) => Some(level)
    _ => None
  }
}

///|
fn ancestor_has_all(
  input : @view.ClassifierInput,
  part_key : @view.PartKey,
  required : ReadOnlyArray[(@view.FactKey, String)],
) -> Bool {
  if required.is_empty() {
    return true
  }
  for anc in input.outline().ancestors_of(part_key) {
    let target = @view.Target::Part(anc.key())
    let mut ok = true
    for pair in required {
      if !input.has_fact(target, pair.0, pair.1) {
        ok = false
        break
      }
    }
    if ok {
      return true
    }
  }
  false
}

///|
fn where_matches(
  where_clauses : ReadOnlyArray[(String, ReadOnlyArray[String])],
  captures : Map[String, String],
  ignore_case : Bool,
) -> Bool {
  for clause in where_clauses {
    let (cap, allowed) = clause
    guard captures.get(cap) is Some(val) else { return false }
    let ok = if ignore_case {
      let lv = val.to_lower()
      allowed.iter().any(a => a.to_lower() == lv)
    } else {
      allowed.iter().any(a => a == val)
    }
    if !ok {
      return false
    }
  }
  true
}

///|
fn filter_matches_values(
  filter : @okf.Filter,
  values_of : (@view.FactKey) -> ReadOnlyArray[String],
) -> Bool {
  let eq = (a : String, b : String) => a.to_lower() == b.to_lower()
  match filter {
    TypeIs(ct) =>
      values_of(@view.FactKey::type_key())
      .iter()
      .any(v => eq(v, ct.to_string()))
    StatusIs(st) => {
      let key = @view.FactKey("status") catch { _ => return false }
      values_of(key).iter().any(v => eq(v, st.to_string()))
    }
    Current => {
      let key = @view.FactKey("status") catch { _ => return false }
      values_of(key).iter().any(v => eq(v, "stable") || eq(v, "draft"))
    }
    HasTag(tag) => {
      let key = @view.FactKey("tag") catch { _ => return false }
      values_of(key).iter().any(v => eq(v, tag))
    }
    InBundle(label) => {
      let key = @view.FactKey("bundle") catch { _ => return false }
      values_of(key)
      .iter()
      .any(v => {
        if eq(v, label.to_string()) {
          true
        } else if label.is_bare() {
          match v.rev_find("/") {
            Some(idx) => eq(v[idx + 1:].to_owned(), label.name())
            None => eq(v, label.name())
          }
        } else {
          false
        }
      })
    }
    FieldIs(fk, expected) => {
      let key = @view.FactKey(fk.to_string()) catch { _ => return false }
      values_of(key).iter().any(v => eq(v, expected))
    }
  }
}

///|
fn selector_matches_with_asserted(
  selector : Selector,
  bundle : @okf.Bundle,
  doc : @okf.Document,
  asserted_values : (@view.FactKey) -> ReadOnlyArray[String],
) -> Bool {
  if !doc.is_concept() {
    return false
  }
  for filter in selector.filters {
    if filter.matches(bundle, doc) {
      continue
    }
    if filter_matches_values(filter, asserted_values) {
      continue
    }
    return false
  }
  true
}

///|
fn selector_matches_input_only(
  selector : Selector,
  input : @view.ClassifierInput,
) -> Bool {
  for filter in selector.filters {
    if !filter_matches_values(filter, k => input.values_of(Whole, k)) {
      return false
    }
  }
  true
}

///|
fn selector_targets_classifier_problem(selector : Selector) -> Bool {
  for filter in selector.filters {
    if filter is @okf.Filter::FieldIs(fk, _) &&
      fk.to_string() == classifier_problem_key_name {
      return true
    }
  }
  false
}

///|
fn selector_matches_for_classifier(
  selector : Selector,
  doc_context : (@okf.Bundle, @okf.Document)?,
  input : @view.ClassifierInput,
) -> Bool {
  if selector_targets_classifier_problem(selector) {
    return false
  }
  match doc_context {
    Some((bundle, doc)) =>
      selector_matches_with_asserted(selector, bundle, doc, k => {
        input.asserted_values(k)
      })
    None => selector_matches_input_only(selector, input)
  }
}

///|
/// Runtime `@view.Classifier` backed by one YAML pattern `ClassifierRule`.
priv struct PackClassifier {
  name : @knowledge.RuleName
  in_selector : Selector?
  body : PatternClassifierBody
  doc_context : (@okf.Bundle, @okf.Document)?
}

///|
impl @view.Classifier for PackClassifier with fn name(self) {
  self.name.to_string()
}

///|
impl @view.Classifier for PackClassifier with fn classify(self, input) {
  if self.in_selector is Some(sel) {
    if !selector_matches_for_classifier(sel, self.doc_context, input) {
      return []
    }
  }
  let out : Array[@view.Fact] = []
  let pattern = self.body.pattern
  for part in input.outline().all_parts() {
    if pattern.kind is Some(kp) && !kp.matches(part.kind()) {
      continue
    }
    if pattern.level is Some(lv) && part_level(part.kind()) != Some(lv) {
      continue
    }
    if !ancestor_has_all(input, part.key(), pattern.inside) {
      continue
    }
    let captures : Map[String, String] = Map([])
    if pattern.title is Some(title_tpl) {
      guard part.title() is Some(part_title) else { continue }
      guard title_tpl.match_text(part_title, ignore_case=self.body.ignore_case)
        is Some(caps) else {
        continue
      }
      for k, v in caps {
        captures[k] = v
      }
    }
    if pattern.text is Some(text_tpl) {
      guard part.selector() is TextSpan(range) else { continue }
      let part_text = input.text().slice(range) catch { _ => continue }
      guard text_tpl.match_text(part_text, ignore_case=self.body.ignore_case)
        is Some(caps) else {
        continue
      }
      for k, v in caps {
        captures[k] = v
      }
    }
    if !where_matches(self.body.where_clauses, captures, self.body.ignore_case) {
      continue
    }
    let target = @view.Target::Part(part.key())
    for assertion in self.body.assertions {
      if assertion.1.render(captures) is Some(val) {
        out.push(@view.Fact(target~, key=assertion.0, value=val))
      }
    }
  }
  ReadOnlyArray::from_array(out[:])
}

///|
/// Converts this classifier rule into a `@view.Classifier`, optionally bound
/// to `(bundle, doc)` for `in:` document selection with effective status,
/// bundle label, and asserted full-resource facts, and to `view_budget` when
/// this rule is a Rego classifier.
///
/// A rule that names an extension gives no fact through this function,
/// because only a rule plan has the call port of an extension.
pub fn ClassifierRule::to_classifier(
  self : ClassifierRule,
  bundle? : @okf.Bundle,
  doc? : @okf.Document,
  view_budget~ : ViewStepBudget = ViewStepBudget(
    RegoClassifierLimits::default(),
  ),
) -> &@view.Classifier {
  self.to_classifier_with_step_budget(bundle?, doc?, view_budget~)
}

///|
fn ClassifierRule::to_classifier_with_step_budget(
  self : ClassifierRule,
  bundle? : @okf.Bundle,
  doc? : @okf.Document,
  view_budget~ : ViewStepBudget = ViewStepBudget(
    RegoClassifierLimits::default(),
  ),
  step_budget? : PackStepBudget,
  extension_call? : ExtensionCall,
) -> &@view.Classifier {
  let doc_context = match (bundle, doc) {
    (Some(b), Some(d)) => Some((b, d))
    _ => None
  }
  match self.body {
    Pattern(body) => {
      let c : PackClassifier = {
        name: self.name,
        in_selector: self.in_selector,
        body,
        doc_context,
      }
      (c : &@view.Classifier)
    }
    Rego(compiled) => {
      let c : RegoClassifier = match self.in_selector {
        Some(sel) =>
          compiled.for_view(view_budget~, matches_document=input => {
            selector_matches_for_classifier(sel, doc_context, input)
          })
        None => compiled.for_view(view_budget~)
      }
      (c.with_pack_budget(step_budget) : &@view.Classifier)
    }
    Extension(body) => {
      let c : ExtensionClassifier = {
        name: self.name,
        in_selector: self.in_selector,
        body,
        doc_context,
        limits: view_budget.limits(),
        call: extension_call,
      }
      (c : &@view.Classifier)
    }
  }
}
