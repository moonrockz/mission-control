///|
/// What is wrong with a rule pack text.
#derive(Eq, Debug)
pub(all) enum PackProblem {
  /// The text is not YAML. The text is the parser message.
  InvalidYaml(String)
  /// The text has no YAML document.
  Empty
  /// A value has the wrong shape: the key and the expected shape.
  WrongShape(String, String)
  /// A key that the format does not define.
  UnknownKey(String)
  /// A key that the format requires.
  MissingKey(String)
  /// A text that must not be blank, by its key.
  BlankText(String)
  /// A rule name that is not kebab case.
  InvalidRuleName(String)
  /// A second rule with the same name.
  DuplicateRule(String)
  /// A severity other than `error`, `warn` or `info`.
  InvalidSeverity(String)
  /// A frontmatter key that is not a field key.
  InvalidFieldKey(String)
  /// A selector value that is not valid for its key: the key and the value.
  InvalidSelectorValue(String, String)
  /// A rule with no check, by name.
  NoCheck(String)
  /// A rule with more than one check: the name and the check keys.
  SeveralChecks(String, Array[String])
  /// `field` without `one-of`, or `one-of` without `field`, by rule name.
  IncompleteOneOf(String)
  /// A count that is not a whole number from 0: the key and the value.
  InvalidCount(String, String)
  /// `min` greater than `max`, by rule name.
  InvalidRange(String)
  /// A bundle path that is not valid.
  InvalidBundlePath(String)
  /// A Rego check or policy is not valid: the rule or policy name and the diagnostic.
  InvalidRego(String, String)
  /// A template in a classifier rule is not valid: the rule name and the detail.
  InvalidTemplate(String, String)
  /// A classifier rule references an undeclared capture: the rule name and capture name.
  UnknownCapture(String, String)
  /// A rule with a part selector uses a check that cannot read parts: rule name and check key.
  UnsupportedPartCheck(String, String)
  /// A rule key has an invalid value: rule name, key name, and detail.
  InvalidRuleKey(String, String, String)
  /// A fact key is not valid.
  InvalidFactKey(String)
  /// The pack file cannot be read. The text says why.
  Unreadable(String)
  /// The source was refused by an admission limit (`ADMIT-1`). The text names
  /// the source and the limit.
  AdmissionRefused(String)
}

///|
/// The problem in words.
pub fn PackProblem::message(self : PackProblem) -> String {
  match self {
    InvalidYaml(text) => "the text is not YAML: \{text}"
    Empty => "the pack is empty"
    WrongShape(key, shape) => "`\{key}` must be \{shape}"
    UnknownKey(key) => "the key `\{key}` is not part of the rule pack format"
    MissingKey(key) => "the key `\{key}` is missing"
    BlankText(key) => "`\{key}` must not be blank"
    InvalidRuleName(name) => "`\{name}` is not a rule name in kebab case"
    DuplicateRule(name) => "the rule `\{name}` is defined two times"
    InvalidSeverity(text) => "`\{text}` is not error, warn or info"
    InvalidFieldKey(key) => "`\{key}` is not a frontmatter key"
    InvalidSelectorValue(key, value) => "`\{value}` is not a valid `\{key}`"
    NoCheck(name) =>
      "the rule `\{name}` has no check (require, one-of, links, unique, section, parts or rego)"
    SeveralChecks(name, keys) =>
      "the rule `\{name}` has more than one check: \{keys.join(", ")}"
    IncompleteOneOf(name) =>
      "the rule `\{name}` must give both `field` and `one-of`"
    InvalidCount(key, value) =>
      "`\{key}` must be a whole number from 0, not `\{value}`"
    InvalidRange(name) => "the rule `\{name}` has `min` greater than `max`"
    InvalidBundlePath(text) => "`\{text}` is not a bundle path"
    InvalidRego(name, detail) => "rego rule `\{name}` is not valid: \{detail}"
    InvalidTemplate(name, detail) =>
      "classifier rule `\{name}` has an invalid template: \{detail}"
    UnknownCapture(name, cap) =>
      "classifier rule `\{name}` references unknown capture `\{cap}`"
    UnsupportedPartCheck(name, check_key) =>
      "the rule `\{name}` has a part selector, which check `\{check_key}` does not support"
    InvalidRuleKey(name, key, detail) =>
      "the rule `\{name}` has an invalid `\{key}`: \{detail}"
    InvalidFactKey(key) => "`\{key}` is not a valid fact key"
    Unreadable(why) => "the pack file cannot be read: \{why}"
    AdmissionRefused(detail) => detail
  }
}

///|
/// Raised when a text is not a valid rule pack. The line counts from 1.
#derive(Eq, Debug)
pub(all) suberror PackError {
  PackError(line~ : Int32, problem~ : PackProblem)
}

///|
/// The path of a rule pack, as the user or the configuration gave it. It is
/// display text for reports: it can be relative and can point outside a store.
#derive(Eq, Hash, Debug)
struct PackOrigin {
  text : String
}

///|
/// A pack origin from a path text that is not blank.
pub fn PackOrigin::PackOrigin(
  text : String,
) -> PackOrigin raise @okf.ValueError {
  guard text.trim(chars=" \t").length() > 0 else { raise BlankName(text) }
  { text, }
}

///|
pub fn PackOrigin::to_string(self : PackOrigin) -> String {
  self.text
}

///|
/// Documents (and optionally parts) that a pack rule applies to: documents
/// that match every filter, and when `part` is present, parts that carry every
/// listed fact. An empty selector matches every concept.
#derive(Eq, Debug)
struct Selector {
  filters : ReadOnlyArray[@okf.Filter]
  part : ReadOnlyArray[(@view.FactKey, String)]?
}

///|
pub fn Selector::filters(self : Selector) -> ReadOnlyArray[@okf.Filter] {
  self.filters
}

///|
/// The part-level fact requirements when the selector has a `part:` mapping.
pub fn Selector::part(
  self : Selector,
) -> ReadOnlyArray[(@view.FactKey, String)]? {
  self.part
}

///|
/// True when the concept matches every document filter of the selector.
pub fn Selector::matches(
  self : Selector,
  bundle : @okf.Bundle,
  doc : @okf.Document,
) -> Bool {
  doc.is_concept() && self.filters.iter().all(f => f.matches(bundle, doc))
}

///|
/// True when the concept matches every document filter via `Filter::matches`
/// OR via an asserted full-resource fact in `counted_view` (RULE-1).
pub fn Selector::matches_with_view(
  self : Selector,
  bundle : @okf.Bundle,
  doc : @okf.Document,
  counted_view : @view.ResourceView,
) -> Bool {
  selector_matches_with_asserted(self, bundle, doc, k => {
    counted_view.asserted_values(k)
  })
}

///|
/// A validated, pre-compiled inline Rego v1 check embedded in a YAML rule pack.
struct RegoCheck {
  source : String
  libraries : ReadOnlyArray[String]
  markdown : Bool
  rule_name : String
  rule_path : ReadOnlyArray[String]
  budget : @vm.StepBudget
  policy : @compile.CompiledPolicy
}

///|
pub impl Eq for RegoCheck with fn equal(self, other) {
  self.source == other.source &&
  self.libraries == other.libraries &&
  self.markdown == other.markdown &&
  self.rule_name == other.rule_name &&
  self.budget == other.budget
}

///|
pub impl @debug.Debug for RegoCheck with fn to_repr(self) {
  @debug.Repr::ctor("RegoCheck", [
    (Some("rule_name"), @debug.Repr(self.rule_name)),
    (Some("library_count"), @debug.Repr(self.libraries.length())),
    (Some("markdown"), @debug.Repr(self.markdown)),
    (Some("budget"), @debug.Repr(self.budget)),
  ])
}

///|
/// Returns the entry module of this embedded check. See `library_sources` for imports.
pub fn RegoCheck::source(self : RegoCheck) -> String {
  self.source
}

///|
/// Returns the imported library sources in first-import order, once per package.
pub fn RegoCheck::library_sources(self : RegoCheck) -> ReadOnlyArray[String] {
  self.libraries
}

///|
/// Returns the target Rego rule name evaluated for each selected document.
pub fn RegoCheck::rule_name(self : RegoCheck) -> String {
  self.rule_name
}

///|
/// Returns the validated positive step budget for this Rego check.
pub fn RegoCheck::budget(self : RegoCheck) -> @vm.StepBudget {
  self.budget
}

///|
fn compile_rego_check(
  pack_rule_name : String,
  line : Int32,
  source : String,
  markdown : Bool,
  target_rule : String,
  budget : @vm.StepBudget,
  libraries : PackLibraries?,
) -> RegoCheck raise PackError {
  let mod = @rego.parse_module(source) catch {
    err => raise problem_at(line, InvalidRego(pack_rule_name, "\{err}"))
  }
  guard module_package_segments(mod) is Some(pkg_segs) else {
    raise problem_at(
      line,
      InvalidRego(pack_rule_name, "package path must use static segments"),
    )
  }
  let (modules, sources) : (Array[@ast.Module], ReadOnlyArray[String]) = match
    libraries {
    None => ([mod], [])
    Some(catalog) => {
      if pkg_segs.get(0) == Some("lib") {
        raise problem_at(
          line,
          InvalidRego(pack_rule_name, "package lib is reserved for libraries"),
        )
      }
      catalog.link(mod, pack_rule_name, line)
    }
  }
  let policy = @rego.compile(modules[:]) catch {
    err => raise problem_at(line, InvalidRego(pack_rule_name, "\{err}"))
  }
  let rule_path : Array[String] = pkg_segs
  rule_path.push(target_rule)
  match policy.lookup_node(rule_path[:]) {
    None =>
      raise problem_at(
        line,
        InvalidRego(
          pack_rule_name,
          "target rule `\{target_rule}` is not defined in package `\{mod.package_path().to_string()}`",
        ),
      )
    Some(Function(..)) =>
      raise problem_at(
        line,
        InvalidRego(
          pack_rule_name,
          "target rule `\{target_rule}` must be a rule, not a parameterized function",
        ),
      )
    Some(_) => ()
  }
  {
    source,
    libraries: sources,
    markdown,
    rule_name: target_rule,
    rule_path: ReadOnlyArray::from_array(rule_path),
    budget,
    policy,
  }
}

///|
/// The check of a pack rule. Each rule has exactly one.
#derive(Eq, Debug)
pub enum Check {
  /// Each listed field has a non-empty value.
  Require(ReadOnlyArray[@okf.FieldKey])
  /// Each value of the field is one of the allowed values, without letter case.
  OneOf(@okf.FieldKey, ReadOnlyArray[String])
  /// The number of documents that match `to` and that the document links to
  /// is from `min` to `max` (no limit when `max` is `None`).
  Links(to~ : Selector, min~ : Int32, max~ : Int32?)
  /// No other selected document has a value of the field that this document has.
  Unique(@okf.FieldKey)
  /// The document has a heading with this text.
  Section(String)
  /// The number of matching parts inside the target (document or part) is from
  /// `min` to `max` (no limit when `max` is `None`).
  Parts(
    of~ : ReadOnlyArray[(@view.FactKey, String)],
    min~ : Int32,
    max~ : Int32?,
  )
  /// A compiled inline Rego v1 policy check evaluated for each selected document.
  Rego(RegoCheck)
  /// The extension with this name gives the findings of each selected
  /// document (KEY-1 of the change `add-check-extensions`).
  Extension(@extension.ExtensionName)
}

///|
/// One rule of a pack.
#derive(Eq, Debug)
struct PackRule {
  name : @knowledge.RuleName
  severity : @knowledge.Severity
  weight : @knowledge.Points
  /// Free text for people.
  description : String?
  selector : Selector
  check : Check
  overridable : Bool
  trust_lower_facts : Bool
  replaces : @knowledge.RuleName?
  line : Int32
}

///|
pub fn PackRule::name(self : PackRule) -> @knowledge.RuleName {
  self.name
}

///|
pub fn PackRule::severity(self : PackRule) -> @knowledge.Severity {
  self.severity
}

///|
/// The default weight of this rule in points (zero when the pack gives no `weight`).
pub fn PackRule::weight(self : PackRule) -> @knowledge.Points {
  self.weight
}

///|
pub fn PackRule::description(self : PackRule) -> String? {
  self.description
}

///|
pub fn PackRule::selector(self : PackRule) -> Selector {
  self.selector
}

///|
pub fn PackRule::check(self : PackRule) -> Check {
  self.check
}

///|
/// True when the pack lets a more specific layer lower or turn off the rule.
pub fn PackRule::overridable(self : PackRule) -> Bool {
  self.overridable
}

///|
/// True when the rule counts facts from layers below its own layer.
pub fn PackRule::trust_lower_facts(self : PackRule) -> Bool {
  self.trust_lower_facts
}

///|
/// The rule that this rule replaces in the layers below its pack.
pub fn PackRule::replaces(self : PackRule) -> @knowledge.RuleName? {
  self.replaces
}

///|
/// The line of the rule in the pack file.
pub fn PackRule::line(self : PackRule) -> Int32 {
  self.line
}

///|
/// A finding that a test case expects.
#derive(Eq, Debug)
pub(all) struct ExpectedFinding {
  rule : @knowledge.RuleName
  path : @okf.BundlePath
  line : Int32?
}

///|
/// One test case of a pack: a fixture bundle and the findings of the pack
/// rules that it must give.
#derive(Eq, Debug)
struct PackTest {
  /// The fixture directory, relative to the pack file. Display text.
  fixture : String
  expect : ReadOnlyArray[ExpectedFinding]
  line : Int32
}

///|
pub fn PackTest::fixture(self : PackTest) -> String {
  self.fixture
}

///|
pub fn PackTest::expect(self : PackTest) -> ReadOnlyArray[ExpectedFinding] {
  self.expect
}

///|
pub fn PackTest::line(self : PackTest) -> Int32 {
  self.line
}

///|
/// A parsed rule pack. Only the parser makes one, so its rules are valid.
#derive(Eq, Debug)
struct RulePack {
  origin : PackOrigin
  name : String
  /// Free text for people.
  description : String?
  vocabulary : ReadOnlyArray[@okf.KeyDefinition]
  classifiers : ReadOnlyArray[ClassifierRule]
  rules : ReadOnlyArray[PackRule]
  tests : ReadOnlyArray[PackTest]
  source_bytes : Int64
}

///|
/// UTF-8 byte length of the rule pack source text (`ADMIT-1`).
pub fn RulePack::source_bytes(self : RulePack) -> Int64 {
  self.source_bytes
}

///|
/// Number of Rego classifier rules declared in this pack (`ADMIT-1`).
pub fn RulePack::rego_classifier_count(self : RulePack) -> Int32 {
  let mut count = 0
  for cr in self.classifiers {
    if cr.is_rego() {
      count += 1
    }
  }
  count
}

///|
/// Number of classifier rules of this pack that name an extension (LIM-1 of
/// the change `add-classifier-extensions`).
pub fn RulePack::extension_classifier_count(self : RulePack) -> Int32 {
  let mut count = 0
  for rule in self.classifiers {
    if rule.extension_name() is Some(_) {
      count += 1
    }
  }
  count
}

///|
/// The extension that the check of this rule names, when the rule has the
/// check `extension`, else `None`.
pub fn PackRule::extension_name(self : PackRule) -> @extension.ExtensionName? {
  match self.check {
    Extension(name) => Some(name)
    _ => None
  }
}

///|
/// Number of rules of this pack that have an extension check (LIM-1 of the
/// change `add-check-extensions`).
pub fn RulePack::extension_check_count(self : RulePack) -> Int32 {
  let mut count = 0
  for rule in self.rules {
    if rule.extension_name() is Some(_) {
      count += 1
    }
  }
  count
}

///|
/// The extensions that the classifier rules of this pack name: each name one
/// time, in the order of the rules.
fn RulePack::classifier_extension_names(
  self : RulePack,
) -> Array[@extension.ExtensionName] {
  let names : Array[@extension.ExtensionName] = []
  for rule in self.classifiers {
    if rule.extension_name() is Some(name) && !names.contains(name) {
      names.push(name)
    }
  }
  names
}

///|
/// The extensions that this pack names: the extensions of its classifier
/// rules, and then the extensions of the checks of its rules, each name one
/// time.
///
/// A rule plan uses the extension of a check only when the rule is active
/// after the merge, so this list can have a name that no rule plan uses.
/// `RulePlan::extension_uses` gives the uses of a merge.
pub fn RulePack::extension_names(
  self : RulePack,
) -> ReadOnlyArray[@extension.ExtensionName] {
  let names = self.classifier_extension_names()
  for rule in self.rules {
    if rule.extension_name() is Some(name) && !names.contains(name) {
      names.push(name)
    }
  }
  ReadOnlyArray::from_array(names)
}

///|
pub fn RulePack::origin(self : RulePack) -> PackOrigin {
  self.origin
}

///|
/// The pack name, from the key `pack`.
pub fn RulePack::name(self : RulePack) -> String {
  self.name
}

///|
pub fn RulePack::description(self : RulePack) -> String? {
  self.description
}

///|
pub fn RulePack::vocabulary(
  self : RulePack,
) -> ReadOnlyArray[@okf.KeyDefinition] {
  self.vocabulary
}

///|
/// The classifier rules declared under `classify`, in pack order.
pub fn RulePack::classifiers(self : RulePack) -> ReadOnlyArray[ClassifierRule] {
  self.classifiers
}

///|
pub fn RulePack::rules(self : RulePack) -> ReadOnlyArray[PackRule] {
  self.rules
}

///|
pub fn RulePack::tests(self : RulePack) -> ReadOnlyArray[PackTest] {
  self.tests
}

// The parser.

///|
fn problem_at(line : Int32, problem : PackProblem) -> PackError {
  PackError(line~, problem~)
}

///|
fn mapping(
  node : Node,
  key : String,
) -> Array[(String, Int32, Node)] raise PackError {
  match node {
    Mapping(entries, _) => entries
    // An empty value reads as an empty mapping.
    Scalar("", true, _) => []
    _ => raise problem_at(node.line(), WrongShape(key, "a mapping"))
  }
}

///|
fn sequence(node : Node, key : String) -> Array[Node] raise PackError {
  match node {
    Seq(items, _) => items
    Scalar("", true, _) => []
    _ => raise problem_at(node.line(), WrongShape(key, "a list"))
  }
}

///|
fn text(node : Node, key : String) -> String raise PackError {
  match node {
    Scalar(t, _, line) =>
      if t.trim(chars=" \t").length() == 0 {
        raise problem_at(line, BlankText(key))
      } else {
        t
      }
    _ => raise problem_at(node.line(), WrongShape(key, "a text"))
  }
}

///|
fn texts(node : Node, key : String) -> Array[String] raise PackError {
  match node {
    Scalar(_) => [text(node, key)]
    _ => sequence(node, key).map(item => text(item, key))
  }
}

///|
fn boolean(node : Node, key : String) -> Bool raise PackError {
  match node {
    Scalar("true", true, _) => true
    Scalar("false", true, _) => false
    _ => raise problem_at(node.line(), WrongShape(key, "true or false"))
  }
}

///|
fn count(node : Node, key : String) -> Int32 raise PackError {
  guard node is Scalar(t, true, line) else {
    raise problem_at(node.line(), WrongShape(key, "a whole number"))
  }
  guard t.length() > 0 &&
    t.length() <= 9 &&
    t.iter().all(c => c >= '0' && c <= '9') else {
    raise problem_at(line, InvalidCount(key, t))
  }
  let mut n = 0
  for c in t {
    n = n * 10 + (c.to_int() - '0'.to_int())
  }
  n
}

///|
/// Refuses each key that is not in `allowed`.
fn only_keys(
  entries : Array[(String, Int32, Node)],
  allowed : Array[String],
) -> Unit raise PackError {
  for entry in entries {
    if !allowed.contains(entry.0) {
      raise problem_at(entry.1, UnknownKey(entry.0))
    }
  }
}

///|
fn get_with_line(
  entries : Array[(String, Int32, Node)],
  key : String,
) -> (Int32, Node)? {
  entries.iter().find_first(e => e.0 == key).map(e => (e.1, e.2))
}

///|
fn get(entries : Array[(String, Int32, Node)], key : String) -> Node? {
  entries.iter().find_first(e => e.0 == key).map(e => e.2)
}

///|
fn require(
  entries : Array[(String, Int32, Node)],
  key : String,
  line : Int32,
) -> Node raise PackError {
  match get(entries, key) {
    Some(node) => node
    None => raise problem_at(line, MissingKey(key))
  }
}

///|
fn field_key(node : Node, key : String) -> @okf.FieldKey raise PackError {
  let t = text(node, key)
  @okf.FieldKey::FieldKey(t) catch {
    _ => raise problem_at(node.line(), InvalidFieldKey(t))
  }
}

///|
fn rule_name(node : Node, key : String) -> @knowledge.RuleName raise PackError {
  let t = text(node, key)
  @knowledge.RuleName::RuleName(t) catch {
    _ => raise problem_at(node.line(), InvalidRuleName(t))
  }
}

///|
fn severity(node : Node) -> @knowledge.Severity raise PackError {
  match text(node, "severity") {
    "error" => Error
    "warn" => Warning
    "info" => Info
    other => raise problem_at(node.line(), InvalidSeverity(other))
  }
}

///|
/// The filter for one selector entry: `type`, `status`, `tag` and `bundle`
/// match the concept type, the effective status, a tag and the bundle label;
/// any other key matches a frontmatter field. `None` when the key or the value
/// is not valid for its kind. `kb validate --select` and pack selectors share
/// this rule.
pub fn selector_filter(key : String, value : String) -> @okf.Filter? {
  match key {
    "type" =>
      Some(@okf.Filter::TypeIs(@okf.ConceptType::ConceptType(value))) catch {
        _ => None
      }
    "status" =>
      match @okf.Status::parse(value) {
        Some(s) => Some(StatusIs(s))
        None => None
      }
    "tag" =>
      if value.trim(chars=" \t").length() == 0 {
        None
      } else {
        Some(HasTag(value))
      }
    "bundle" =>
      Some(@okf.Filter::InBundle(@okf.BundleLabel::BundleLabel(value))) catch {
        _ => None
      }
    _ =>
      Some(@okf.Filter::FieldIs(@okf.FieldKey::FieldKey(key), value)) catch {
        _ => None
      }
  }
}

///|
/// A document-only selector (for `links.to` and classifier `in`), where `part`
/// with a mapping value is not allowed.
fn selector_doc_only(node : Node, key : String) -> Selector raise PackError {
  let filters = []
  for entry in mapping(node, key) {
    let (k, line, value) = entry
    let v = text(value, k)
    match selector_filter(k, v) {
      Some(filter) => filters.push(filter)
      None =>
        if ["type", "status", "tag", "bundle"].contains(k) {
          raise problem_at(line, InvalidSelectorValue(k, v))
        } else {
          raise problem_at(line, InvalidFieldKey(k))
        }
    }
  }
  { filters: ReadOnlyArray::from_array(filters), part: None, }
}

///|
/// A rule selector from a mapping of filter keys and an optional `part:`
/// mapping of required part facts. A scalar `part:` stays a frontmatter field.
fn selector(node : Node, key : String) -> Selector raise PackError {
  let filters = []
  let mut part : ReadOnlyArray[(@view.FactKey, String)]? = None
  for entry in mapping(node, key) {
    let (k, line, value) = entry
    if k == "part" && value is Mapping(_, _) {
      part = Some(parse_fact_mapping(value, "part"))
      continue
    }
    let v = text(value, k)
    match selector_filter(k, v) {
      Some(filter) => filters.push(filter)
      None =>
        if ["type", "status", "tag", "bundle"].contains(k) {
          raise problem_at(line, InvalidSelectorValue(k, v))
        } else {
          raise problem_at(line, InvalidFieldKey(k))
        }
    }
  }
  { filters: ReadOnlyArray::from_array(filters), part, }
}

///|
let rule_keys : Array[String] = [
  "name", "description", "severity", "weight", "select", "overridable", "trust-lower-facts",
  "replaces", "require", "field", "one-of", "links", "unique", "section", "parts",
  "rego", "extension",
]

///|
let check_keys : Array[String] = [
  "require", "one-of", "links", "unique", "section", "parts", "rego", "extension",
]

///|
fn check(
  name : String,
  entries : Array[(String, Int32, Node)],
  line : Int32,
  libraries : PackLibraries?,
) -> Check raise PackError {
  let present = check_keys.filter(k => get(entries, k) is Some(_))
  if get(entries, "field") is Some(_) && get(entries, "one-of") is None {
    raise problem_at(line, IncompleteOneOf(name))
  }
  match present {
    [] => raise problem_at(line, NoCheck(name))
    [_, _, ..] => raise problem_at(line, SeveralChecks(name, present))
    ["require"] => {
      let node = require(entries, "require", line)
      let spec = mapping(node, "require")
      only_keys(spec, ["fields"])
      let fields_node = require(spec, "fields", node.line())
      let fields = match fields_node {
        Scalar(_) => [field_key(fields_node, "fields")]
        _ =>
          sequence(fields_node, "fields").map(item => field_key(item, "fields"))
      }
      guard fields.length() > 0 else {
        raise problem_at(
          fields_node.line(),
          WrongShape("fields", "a list that is not empty"),
        )
      }
      Require(ReadOnlyArray::from_array(fields))
    }
    ["one-of"] => {
      guard get(entries, "field") is Some(field_node) else {
        raise problem_at(line, IncompleteOneOf(name))
      }
      let values_node = require(entries, "one-of", line)
      let values = texts(values_node, "one-of")
      guard values.length() > 0 else {
        raise problem_at(
          values_node.line(),
          WrongShape("one-of", "a list that is not empty"),
        )
      }
      OneOf(field_key(field_node, "field"), ReadOnlyArray::from_array(values))
    }
    ["links"] => {
      let node = require(entries, "links", line)
      let spec = mapping(node, "links")
      only_keys(spec, ["to", "min", "max"])
      let to = selector_doc_only(require(spec, "to", node.line()), "to")
      let min = match get(spec, "min") {
        Some(n) => count(n, "min")
        None => 1
      }
      let max = match get(spec, "max") {
        Some(n) => Some(count(n, "max"))
        None => None
      }
      if max is Some(m) && m < min {
        raise problem_at(node.line(), InvalidRange(name))
      }
      Links(to~, min~, max~)
    }
    ["unique"] => Unique(field_key(require(entries, "unique", line), "unique"))
    ["section"] => Section(text(require(entries, "section", line), "section"))
    ["parts"] => {
      let node = require(entries, "parts", line)
      let spec = mapping(node, "parts")
      only_keys(spec, ["of", "min", "max"])
      let of = parse_fact_mapping(require(spec, "of", node.line()), "of")
      let min = match get(spec, "min") {
        Some(n) => count(n, "min")
        None => 1
      }
      let max = match get(spec, "max") {
        Some(n) => Some(count(n, "max"))
        None => None
      }
      if max is Some(m) && m < min {
        raise problem_at(node.line(), InvalidRange(name))
      }
      Parts(of~, min~, max~)
    }
    ["rego"] => {
      let node = require(entries, "rego", line)
      let (source, target_rule, budget, markdown) : (
        String,
        String,
        @vm.StepBudget,
        Bool,
      ) = match node {
        Scalar(_) =>
          (text(node, "rego"), "deny", @vm.StepBudget::default(), false)
        Mapping(_) => {
          let spec = mapping(node, "rego")
          only_keys(spec, ["module", "rule", "budget", "markdown"])
          let markdown = match get(spec, "markdown") {
            Some(n) => boolean(n, "markdown")
            None => false
          }
          let src = text(require(spec, "module", node.line()), "module")
          let r_name = match get(spec, "rule") {
            Some(rn) => text(rn, "rule")
            None => "deny"
          }
          let b = match get(spec, "budget") {
            Some(bn) => {
              let raw_n = count(bn, "budget")
              @vm.StepBudget(raw_n) catch {
                err => raise problem_at(bn.line(), InvalidRego(name, "\{err}"))
              }
            }
            None => @vm.StepBudget::default()
          }
          (src, r_name, b, markdown)
        }
        _ =>
          raise problem_at(
            node.line(),
            WrongShape("rego", "a Rego source string or a mapping"),
          )
      }
      Rego(
        compile_rego_check(
          name,
          node.line(),
          source,
          markdown,
          target_rule,
          budget,
          libraries,
        ),
      )
    }
    ["extension"] => {
      let node = require(entries, "extension", line)
      let value = match node {
        Scalar(scalar, _, _) => scalar
        _ =>
          raise problem_at(
            node.line(),
            InvalidRuleKey(
              name, "extension", "must be the name of an extension",
            ),
          )
      }
      let extension = @extension.ExtensionName(value) catch {
        _ =>
          raise problem_at(
            node.line(),
            InvalidRuleKey(
              name,
              "extension",
              "`\{value}` is not an extension name: lower-case letters, digits and single hyphens, with a letter first",
            ),
          )
      }
      Extension(extension)
    }
    _ => raise problem_at(line, NoCheck(name))
  }
}

///|
fn check_key_name(c : Check) -> String {
  match c {
    Require(_) => "require"
    OneOf(_, _) => "one-of"
    Links(..) => "links"
    Unique(_) => "unique"
    Section(_) => "section"
    Parts(..) => "parts"
    Rego(_) => "rego"
    Extension(_) => "extension"
  }
}

///|
fn pack_rule(
  node : Node,
  libraries : PackLibraries?,
) -> PackRule raise PackError {
  let line = node.line()
  let entries = mapping(node, "rules")
  only_keys(entries, rule_keys)
  let name = rule_name(require(entries, "name", line), "name")
  let name_str = name.to_string()
  let sel : Selector = match get(entries, "select") {
    Some(n) => selector(n, "select")
    None => { filters: [], part: None, }
  }
  let rule_check = check(name_str, entries, line, libraries)
  // The checks `parts` and `extension` can read a part.
  if sel.part is Some(_) && !(rule_check is (Parts(..) | Extension(_))) {
    raise problem_at(
      line,
      UnsupportedPartCheck(name_str, check_key_name(rule_check)),
    )
  }
  let trust_lower_facts = match get(entries, "trust-lower-facts") {
    Some(n) =>
      match n {
        Scalar("true", true, _) => true
        Scalar("false", true, _) => false
        _ =>
          raise problem_at(
            n.line(),
            InvalidRuleKey(
              name_str, "trust-lower-facts", "must be true or false",
            ),
          )
      }
    None => false
  }
  let weight = match get(entries, "weight") {
    Some(n) =>
      match n {
        Scalar(t, _, w_line) =>
          @knowledge.Points::Points(t) catch {
            err =>
              raise problem_at(
                w_line,
                InvalidRuleKey(name_str, "weight", "\{err}"),
              )
          }
        _ =>
          raise problem_at(
            n.line(),
            InvalidRuleKey(name_str, "weight", "must be a points value"),
          )
      }
    None => @knowledge.Points::zero()
  }
  {
    name,
    severity: match get(entries, "severity") {
      Some(n) => severity(n)
      None => Warning
    },
    weight,
    description: match get(entries, "description") {
      Some(n) => Some(text(n, "description"))
      None => None
    },
    selector: sel,
    check: rule_check,
    overridable: match get(entries, "overridable") {
      Some(n) => boolean(n, "overridable")
      None => false
    },
    trust_lower_facts,
    replaces: match get(entries, "replaces") {
      Some(n) => Some(rule_name(n, "replaces"))
      None => None
    },
    line,
  }
}

///|
fn key_definition(node : Node) -> @okf.KeyDefinition raise PackError {
  let entries = mapping(node, "vocabulary")
  only_keys(entries, ["key", "values", "description"])
  let key = field_key(require(entries, "key", node.line()), "key")
  let values = match get(entries, "values") {
    Some(n) => texts(n, "values")
    None => []
  }
  let description = match get(entries, "description") {
    Some(n) => text(n, "description")
    None => ""
  }
  @okf.KeyDefinition::KeyDefinition(key, values~, description~)
}

///|
fn expected_finding(node : Node) -> ExpectedFinding raise PackError {
  let entries = mapping(node, "expect")
  only_keys(entries, ["rule", "path", "line"])
  let path_node = require(entries, "path", node.line())
  let path_text = text(path_node, "path")
  {
    rule: rule_name(require(entries, "rule", node.line()), "rule"),
    path: @okf.BundlePath::BundlePath(path_text) catch {
      _ => raise problem_at(path_node.line(), InvalidBundlePath(path_text))
    },
    line: match get(entries, "line") {
      Some(n) => Some(count(n, "line"))
      None => None
    },
  }
}

///|
fn pack_test(node : Node) -> PackTest raise PackError {
  let entries = mapping(node, "tests")
  only_keys(entries, ["fixture", "expect"])
  let expect = match get(entries, "expect") {
    Some(n) => sequence(n, "expect").map(expected_finding)
    None => []
  }
  {
    fixture: text(require(entries, "fixture", node.line()), "fixture"),
    expect: ReadOnlyArray::from_array(expect),
    line: node.line(),
  }
}

///|
/// Parses the YAML text of a rule pack. Raises `PackError` with the line and
/// the problem for the first rule of the format that the text breaks.
///
/// Pass `classifier_source` to identify a built-in profile pack (so its Rego
/// classifiers draw zero steps from the view total and report `profile <name>`
/// on failure); otherwise classifiers report `origin`.
pub fn RulePack::RulePack(
  origin : PackOrigin,
  source : String,
  classifier_source? : RegoClassifierSource,
) -> RulePack raise PackError {
  let source_bytes = loader_utf8_byte_len(source)
  let cls_source = classifier_source.unwrap_or(
    RegoClassifierSource::rule_file(origin),
  )
  let tree = parse_tree(source) catch {
    @yaml.YamlError(mark~, info~) =>
      raise problem_at(mark.line, InvalidYaml(info))
  }
  guard tree is Some(root) else { raise problem_at(1, Empty) }
  guard root is Mapping(entries, _) else {
    raise problem_at(root.line(), WrongShape("the pack", "a mapping"))
  }
  only_keys(entries, [
    "pack", "description", "vocabulary", "classify", "rules", "tests", "rego-libraries",
  ])
  let name = text(require(entries, "pack", root.line()), "pack")
  let libraries = read_libraries(entries)
  let seen_names : Array[@knowledge.RuleName] = []
  let classifiers : Array[ClassifierRule] = []
  if get(entries, "classify") is Some(node) {
    for item in sequence(node, "classify") {
      let cr = parse_classifier_rule(item, cls_source, libraries is Some(_))
      if seen_names.contains(cr.name) {
        raise problem_at(cr.line, DuplicateRule(cr.name.to_string()))
      }
      seen_names.push(cr.name)
      classifiers.push(cr)
    }
  }
  let rules : Array[PackRule] = []
  if get(entries, "rules") is Some(node) {
    for item in sequence(node, "rules") {
      let rule = pack_rule(item, libraries)
      if seen_names.contains(rule.name) {
        raise problem_at(rule.line, DuplicateRule(rule.name.to_string()))
      }
      seen_names.push(rule.name)
      rules.push(rule)
    }
  }
  let vocabulary = match get(entries, "vocabulary") {
    Some(node) => sequence(node, "vocabulary").map(key_definition)
    None => []
  }
  let tests = match get(entries, "tests") {
    Some(node) => sequence(node, "tests").map(pack_test)
    None => []
  }
  {
    origin,
    name,
    description: match get(entries, "description") {
      Some(n) => Some(text(n, "description"))
      None => None
    },
    vocabulary: ReadOnlyArray::from_array(vocabulary),
    classifiers: ReadOnlyArray::from_array(classifiers),
    rules: ReadOnlyArray::from_array(rules),
    tests: ReadOnlyArray::from_array(tests),
    source_bytes,
  }
}
