///|
fn metadata_map_get(
  mv : @ast.MetadataValue?,
  key : String,
) -> @ast.MetadataValue? {
  match mv {
    Some(@ast.Mapping(entries)) =>
      entries.iter().find_first(e => e.0 == key).map(e => e.1)
    _ => None
  }
}

///|
fn lower_error_line(err : @ast.LowerError) -> Int32 {
  match err {
    @ast.SyntaxErrors(diags) =>
      if diags.is_empty() {
        1
      } else {
        diags[0].span().start().line()
      }
    @ast.AnnotationFailure(ae) =>
      match ae {
        @ast.InvalidYaml(span~, ..)
        | @ast.NotAMapping(span~)
        | @ast.InvalidScope(span~, ..)
        | @ast.InvalidFieldShape(span~, ..) => span.start().line()
      }
    @ast.InvalidTree(span~, ..) => span.start().line()
  }
}

///|
fn compile_error_line(err : @compile.CompileError) -> Int32 {
  match err {
    @compile.DuplicateImportAlias(span~, ..)
    | @compile.InvalidImport(span~, ..)
    | @compile.ConflictingRuleKind(span~, ..)
    | @compile.UnsafeVar(span~, ..)
    | @compile.CyclicRule(span~, ..)
    | @compile.UnstratifiedNegation(span~, ..)
    | @compile.DuplicateDefault(span~, ..)
    | @compile.InvalidDefault(span~, ..)
    | @compile.InvalidRuleHead(span~, ..)
    | @compile.UndefinedFunction(span~, ..)
    | @compile.WrongArity(span~, ..)
    | @compile.InvalidNumber(span~, ..)
    | @compile.DuplicateLocalVar(span~, ..)
    | @compile.InvalidWithTarget(span~, ..) => span.start().line()
  }
}

///|
fn rule_head_static_path(head : @ast.RuleHead) -> Array[String]? {
  let ref_head = match head {
    @ast.Complete(ref_head~, ..)
    | @ast.PartialSet(ref_head~, ..)
    | @ast.PartialObject(ref_head~, ..)
    | @ast.Function(ref_head~, ..)
    | @ast.Default(ref_head~, ..) => ref_head
  }
  let out : Array[String] = []
  match ref_head.base().kind() {
    @ast.Var(id) => out.push(id.to_string())
    _ => return None
  }
  for seg in ref_head.segments() {
    match seg {
      @ast.Dot(k) => out.push(k.to_string())
      @ast.Bracket(t) =>
        match t.kind() {
          @ast.String(s) => out.push(s)
          _ => return None
        }
    }
  }
  Some(out)
}

///|
fn parse_rego_vocabulary(
  okf_meta : @ast.MetadataValue?,
  origin_name : String,
  line : Int32,
) -> Array[@okf.KeyDefinition] raise PackError {
  let out : Array[@okf.KeyDefinition] = []
  guard metadata_map_get(okf_meta, "vocabulary") is Some(vocab_val) else {
    return out
  }
  guard vocab_val is @ast.Seq(items) else {
    raise problem_at(
      line,
      InvalidRego(origin_name, "`custom.okf.vocabulary` must be a list"),
    )
  }
  for item in items {
    guard item is @ast.Mapping(_) else {
      raise problem_at(
        line,
        InvalidRego(
          origin_name, "each item in `custom.okf.vocabulary` must be a mapping",
        ),
      )
    }
    guard metadata_map_get(Some(item), "key") is Some(@ast.String(k_text)) else {
      raise problem_at(
        line,
        InvalidRego(
          origin_name, "vocabulary entry in `custom.okf.vocabulary` is missing string `key`",
        ),
      )
    }
    let key = @okf.FieldKey::FieldKey(k_text) catch {
      _ => raise problem_at(line, InvalidFieldKey(k_text))
    }
    let description = match metadata_map_get(Some(item), "description") {
      Some(@ast.String(d)) => d
      None => ""
      Some(_) =>
        raise problem_at(
          line,
          InvalidRego(origin_name, "vocabulary `description` must be a string"),
        )
    }
    let values : Array[String] = match metadata_map_get(Some(item), "values") {
      None => []
      Some(@ast.Seq(vs)) => {
        let arr : Array[String] = []
        for v in vs {
          guard v is @ast.String(s) else {
            raise problem_at(
              line,
              InvalidRego(
                origin_name, "vocabulary `values` elements must be strings",
              ),
            )
          }
          arr.push(s)
        }
        arr
      }
      Some(_) =>
        raise problem_at(
          line,
          InvalidRego(origin_name, "vocabulary `values` must be a list"),
        )
    }
    out.push(@okf.KeyDefinition::KeyDefinition(key, values~, description~))
  }
  out
}

///|
/// One OKF rule exported by a standalone `.rego` policy via rule-scope
/// `# METADATA` (`custom.okf.rule`).
#derive(Eq, Debug)
struct RegoExportedRule {
  name : @knowledge.RuleName
  severity : @knowledge.Severity
  /// Free text for people.
  description : String?
  overridable : Bool
  replaces : @knowledge.RuleName?
  budget : @vm.StepBudget
  rego_path : ReadOnlyArray[String]
  line : Int32
}

///|
/// Returns the exported kebab-case OKF rule name.
pub fn RegoExportedRule::name(self : RegoExportedRule) -> @knowledge.RuleName {
  self.name
}

///|
/// Returns the default severity declared by this exported Rego rule.
pub fn RegoExportedRule::severity(
  self : RegoExportedRule,
) -> @knowledge.Severity {
  self.severity
}

///|
/// Returns the human-readable description or title from `# METADATA`, if any.
pub fn RegoExportedRule::description(self : RegoExportedRule) -> String? {
  self.description
}

///|
/// Reports whether the policy root allows lower layers to weaken or disable this rule.
pub fn RegoExportedRule::overridable(self : RegoExportedRule) -> Bool {
  self.overridable
}

///|
/// Returns the inherited rule name that this rule replaces, if any.
pub fn RegoExportedRule::replaces(
  self : RegoExportedRule,
) -> @knowledge.RuleName? {
  self.replaces
}

///|
/// Returns the validated positive step budget for evaluating this rule.
pub fn RegoExportedRule::budget(self : RegoExportedRule) -> @vm.StepBudget {
  self.budget
}

///|
/// Returns the 1-based line number of the rule's `# METADATA` block.
pub fn RegoExportedRule::line(self : RegoExportedRule) -> Int32 {
  self.line
}

///|
/// One OKF classifier exported by a standalone `.rego` policy via rule-scope
/// `# METADATA` (`custom.okf.classifier`).
struct RegoExportedClassifier {
  name : @knowledge.RuleName
  /// Free text for people.
  description : String?
  budget : @vm.StepBudget
  rego_path : ReadOnlyArray[String]
  line : Int32
  compiled : CompiledRegoClassifier
}

///|
pub impl Eq for RegoExportedClassifier with fn equal(self, other) {
  self.name == other.name &&
  self.description == other.description &&
  self.budget == other.budget &&
  self.rego_path == other.rego_path &&
  self.line == other.line
}

///|
pub impl @debug.Debug for RegoExportedClassifier with fn to_repr(self) {
  @debug.Repr::ctor("RegoExportedClassifier", [
    (Some("name"), @debug.Repr(self.name)),
    (Some("description"), @debug.Repr(self.description)),
    (Some("budget"), @debug.Repr(self.budget)),
    (Some("rego_path"), @debug.Repr(self.rego_path)),
    (Some("line"), @debug.Repr(self.line)),
  ])
}

///|
/// Returns the exported kebab-case OKF classifier name.
pub fn RegoExportedClassifier::name(
  self : RegoExportedClassifier,
) -> @knowledge.RuleName {
  self.name
}

///|
/// Returns the human-readable description or title from `# METADATA`, if any.
pub fn RegoExportedClassifier::description(
  self : RegoExportedClassifier,
) -> String? {
  self.description
}

///|
/// Returns the validated positive step budget for evaluating this classifier.
pub fn RegoExportedClassifier::budget(
  self : RegoExportedClassifier,
) -> @vm.StepBudget {
  self.budget
}

///|
/// Returns the full Rego rule path (`[...package_segments, rule_name]`).
pub fn RegoExportedClassifier::rego_path(
  self : RegoExportedClassifier,
) -> ReadOnlyArray[String] {
  self.rego_path
}

///|
/// Returns the 1-based line number of the classifier's `# METADATA` block.
pub fn RegoExportedClassifier::line(self : RegoExportedClassifier) -> Int32 {
  self.line
}

///|
/// Returns the pre-validated `CompiledRegoClassifier` ready to be bound to a
/// document view.
pub fn RegoExportedClassifier::compiled(
  self : RegoExportedClassifier,
) -> CompiledRegoClassifier {
  self.compiled
}

///|
/// A validated, pre-compiled standalone `.rego` policy exporting one or more
/// OKF rules or classifiers via `# METADATA` (`custom.okf.*`).
struct RegoPolicy {
  origin : PackOrigin
  package_name : String
  source : String
  vocabulary : ReadOnlyArray[@okf.KeyDefinition]
  rules : ReadOnlyArray[RegoExportedRule]
  classifiers : ReadOnlyArray[RegoExportedClassifier]
  compiled : @compile.CompiledPolicy
}

///|
pub impl Eq for RegoPolicy with fn equal(self, other) {
  self.origin == other.origin &&
  self.package_name == other.package_name &&
  self.source == other.source &&
  self.vocabulary == other.vocabulary &&
  self.rules == other.rules &&
  self.classifiers == other.classifiers
}

///|
pub impl @debug.Debug for RegoPolicy with fn to_repr(self) {
  @debug.Repr::ctor("RegoPolicy", [
    (Some("origin"), @debug.Repr(self.origin)),
    (Some("package_name"), @debug.Repr(self.package_name)),
    (Some("rules"), @debug.Repr(self.rules)),
    (Some("classifiers"), @debug.Repr(self.classifiers)),
  ])
}

///|
fn parse_rego_metadata_budget(
  okf_meta : @ast.MetadataValue?,
  rule_label : String,
  ann_line : Int32,
) -> @vm.StepBudget raise PackError {
  match metadata_map_get(okf_meta, "budget") {
    None => @vm.StepBudget::default()
    Some(@ast.Int(n)) => {
      if n <= 0L || n > 2_147_483_647L {
        raise problem_at(
          ann_line,
          InvalidRego(
            rule_label, "step budget must be a positive 32-bit integer",
          ),
        )
      }
      @vm.StepBudget(n.to_int()) catch {
        err => raise problem_at(ann_line, InvalidRego(rule_label, "\{err}"))
      }
    }
    Some(_) =>
      raise problem_at(
        ann_line,
        InvalidRego(
          rule_label, "`custom.okf.budget` must be a positive integer",
        ),
      )
  }
}

///|
fn extract_annotation_description(ann : @ast.Annotation) -> String? {
  match ann.description() {
    Some(d) if !d.trim(chars=" \t\r\n").is_empty() => Some(d)
    _ =>
      match ann.title() {
        Some(t) if !t.trim(chars=" \t\r\n").is_empty() => Some(t)
        _ => None
      }
  }
}

///|
fn resolve_exported_rule_path(
  pkg_segs : Array[String],
  ast_rule : @ast.Rule,
  compiled : @compile.CompiledPolicy,
  raw_name : String,
  ann_line : Int32,
) -> ReadOnlyArray[String] raise PackError {
  guard rule_head_static_path(ast_rule.head()) is Some(head_segs) else {
    raise problem_at(
      ann_line,
      InvalidRego(raw_name, "exported OKF rule must have a static rule name"),
    )
  }
  let full_path : Array[String] = []
  for s in pkg_segs {
    full_path.push(s)
  }
  for s in head_segs {
    full_path.push(s)
  }
  if compiled.lookup_node(full_path[:]) is Some(Function(..)) {
    raise problem_at(
      ann_line,
      InvalidRego(
        raw_name, "exported OKF rule cannot be a parameterized function",
      ),
    )
  }
  ReadOnlyArray::from_array(full_path)
}

///|
/// Parses and compiles a standalone `.rego` policy source, discovering exported
/// OKF check rules (`custom.okf.rule`) and classifiers (`custom.okf.classifier`)
/// from rule-scope `# METADATA` and vocabulary keys from `# METADATA`
/// (`custom.okf.vocabulary`).
pub fn RegoPolicy::RegoPolicy(
  origin : PackOrigin,
  source : String,
) -> RegoPolicy raise PackError {
  let origin_str = origin.to_string()
  if source.trim(chars=" \t\r\n").is_empty() {
    raise problem_at(1, Empty)
  }
  let mod = @rego.parse_module(source) catch {
    err =>
      raise problem_at(lower_error_line(err), InvalidRego(origin_str, "\{err}"))
  }
  guard module_package_segments(mod) is Some(pkg_segs) else {
    raise problem_at(
      1,
      InvalidRego(origin_str, "package path must use static segments"),
    )
  }
  let compiled = @rego.compile([mod]) catch {
    err =>
      raise problem_at(
        compile_error_line(err),
        InvalidRego(origin_str, "\{err}"),
      )
  }

  let vocab : Array[@okf.KeyDefinition] = []
  for ann in mod.package_annotations() {
    let okf_meta = metadata_map_get(ann.custom(), "okf")
    for
      def in parse_rego_vocabulary(
        okf_meta,
        origin_str,
        ann.span().start().line(),
      ) {
      vocab.push(def)
    }
  }

  let exported : Array[RegoExportedRule] = []
  let exported_classifiers : Array[RegoExportedClassifier] = []
  let seen_names : Array[@knowledge.RuleName] = []
  let rule_paths : Array[ReadOnlyArray[String]] = []
  let classifier_paths : Array[ReadOnlyArray[String]] = []
  for ast_rule in mod.rules() {
    // Collect all rule-scope annotations on this ast_rule so conflicts across
    // multiple `# METADATA` blocks on the same rule cannot slip through.
    let rule_anns : Array[(@ast.Annotation, @ast.MetadataValue?, Int32)] = []
    let mut rule_label_on_rule : (String, Int32)? = None
    let mut cls_label_on_rule : (String, Int32)? = None
    let mut forbidden_on_rule : (String, Int32)? = None
    for ann in ast_rule.annotations() {
      let okf_meta = metadata_map_get(ann.custom(), "okf")
      let ann_line = ann.span().start().line()
      // Also accept vocabulary declared on rule annotations if present.
      for def in parse_rego_vocabulary(okf_meta, origin_str, ann_line) {
        vocab.push(def)
      }
      if ann.scope() != @ast.AnnotationScope::Rule {
        continue
      }
      rule_anns.push((ann, okf_meta, ann_line))
      if metadata_map_get(okf_meta, "rule") is Some(rule_val) &&
        rule_label_on_rule is None {
        let label = match rule_val {
          @ast.String(s) if !s.trim(chars=" \t\r\n").is_empty() => s
          _ => origin_str
        }
        rule_label_on_rule = Some((label, ann_line))
      }
      if metadata_map_get(okf_meta, "classifier") is Some(cls_val) &&
        cls_label_on_rule is None {
        let label = match cls_val {
          @ast.String(s) if !s.trim(chars=" \t\r\n").is_empty() => s
          _ => origin_str
        }
        cls_label_on_rule = Some((label, ann_line))
      }
      for forbidden in ["severity", "overridable", "replaces"] {
        if metadata_map_get(okf_meta, forbidden) is Some(_) &&
          forbidden_on_rule is None {
          forbidden_on_rule = Some((forbidden, ann_line))
        }
      }
    }
    if rule_label_on_rule is Some((r_label, r_line)) &&
      cls_label_on_rule is Some(_) {
      raise problem_at(
        r_line,
        InvalidRego(
          r_label, "rule cannot declare both `custom.okf.rule` and `custom.okf.classifier`",
        ),
      )
    }
    if cls_label_on_rule is Some((c_label, _)) &&
      forbidden_on_rule is Some((key, f_line)) {
      raise problem_at(
        f_line,
        InvalidRego(c_label, "classifier cannot declare `custom.okf.\{key}`"),
      )
    }

    for entry in rule_anns {
      let (ann, okf_meta, ann_line) = entry
      let rule_opt = metadata_map_get(okf_meta, "rule")
      let cls_opt = metadata_map_get(okf_meta, "classifier")
      match (rule_opt, cls_opt) {
        (None, Some(cls_val)) => {
          guard cls_val is @ast.String(raw_name) else {
            raise problem_at(
              ann_line,
              InvalidRego(
                origin_str, "`custom.okf.classifier` must be a string",
              ),
            )
          }
          let name = @knowledge.RuleName::RuleName(raw_name) catch {
            _ => raise problem_at(ann_line, InvalidRuleName(raw_name))
          }
          if seen_names.contains(name) {
            raise problem_at(ann_line, DuplicateRule(raw_name))
          }
          let budget = parse_rego_metadata_budget(okf_meta, raw_name, ann_line)
          let description = extract_annotation_description(ann)
          let full_path = resolve_exported_rule_path(
            pkg_segs, ast_rule, compiled, raw_name, ann_line,
          )
          if rule_paths.contains(full_path) {
            raise problem_at(
              ann_line,
              InvalidRego(
                raw_name, "rule cannot be exported as both `custom.okf.rule` and `custom.okf.classifier`",
              ),
            )
          }
          let compiled_cls = CompiledRegoClassifier::from_compiled(
            name~,
            source=RegoClassifierSource::rule_file(origin),
            policy=compiled,
            rule_path=full_path[:],
            own_budget=budget,
            line=ann_line,
          )
          seen_names.push(name)
          classifier_paths.push(full_path)
          exported_classifiers.push({
            name,
            description,
            budget,
            rego_path: full_path,
            line: ann_line,
            compiled: compiled_cls,
          })
        }
        (Some(rule_val), None) => {
          guard rule_val is @ast.String(raw_name) else {
            raise problem_at(
              ann_line,
              InvalidRego(origin_str, "`custom.okf.rule` must be a string"),
            )
          }
          let name = @knowledge.RuleName::RuleName(raw_name) catch {
            _ => raise problem_at(ann_line, InvalidRuleName(raw_name))
          }
          if seen_names.contains(name) {
            raise problem_at(ann_line, DuplicateRule(raw_name))
          }
          let sev : @knowledge.Severity = match
            metadata_map_get(okf_meta, "severity") {
            None => Warning
            Some(@ast.String("error")) => Error
            Some(@ast.String("warn")) => Warning
            Some(@ast.String("info")) => Info
            Some(@ast.String(other)) =>
              raise problem_at(ann_line, InvalidSeverity(other))
            Some(_) =>
              raise problem_at(
                ann_line,
                InvalidRego(
                  origin_str, "`custom.okf.severity` must be a string",
                ),
              )
          }
          let overridable = match metadata_map_get(okf_meta, "overridable") {
            None => false
            Some(@ast.Bool(b)) => b
            Some(_) =>
              raise problem_at(
                ann_line,
                InvalidRego(
                  origin_str, "`custom.okf.overridable` must be a boolean",
                ),
              )
          }
          let replaces : @knowledge.RuleName? = match
            metadata_map_get(okf_meta, "replaces") {
            None => None
            Some(@ast.String(rep_text)) => {
              let r = @knowledge.RuleName::RuleName(rep_text) catch {
                _ => raise problem_at(ann_line, InvalidRuleName(rep_text))
              }
              Some(r)
            }
            Some(_) =>
              raise problem_at(
                ann_line,
                InvalidRego(
                  origin_str, "`custom.okf.replaces` must be a string",
                ),
              )
          }
          let budget = parse_rego_metadata_budget(okf_meta, raw_name, ann_line)
          let description = extract_annotation_description(ann)
          let full_path = resolve_exported_rule_path(
            pkg_segs, ast_rule, compiled, raw_name, ann_line,
          )
          if classifier_paths.contains(full_path) {
            raise problem_at(
              ann_line,
              InvalidRego(
                raw_name, "rule cannot be exported as both `custom.okf.rule` and `custom.okf.classifier`",
              ),
            )
          }
          seen_names.push(name)
          rule_paths.push(full_path)
          exported.push({
            name,
            severity: sev,
            description,
            overridable,
            replaces,
            budget,
            rego_path: full_path,
            line: ann_line,
          })
        }
        _ => continue
      }
    }
  }

  if exported.is_empty() && exported_classifiers.is_empty() {
    raise problem_at(
      1,
      InvalidRego(
        origin_str, "policy exports no rules or classifiers with `custom.okf.rule` or `custom.okf.classifier` metadata",
      ),
    )
  }

  {
    origin,
    package_name: mod.package_path().to_string(),
    source,
    vocabulary: ReadOnlyArray::from_array(vocab),
    rules: ReadOnlyArray::from_array(exported),
    classifiers: ReadOnlyArray::from_array(exported_classifiers),
    compiled,
  }
}

///|
/// Returns the display origin path of this Rego policy.
pub fn RegoPolicy::origin(self : RegoPolicy) -> PackOrigin {
  self.origin
}

///|
/// Returns the Rego package path declared by this policy.
pub fn RegoPolicy::package_name(self : RegoPolicy) -> String {
  self.package_name
}

///|
/// Returns the original Rego source text of this policy.
pub fn RegoPolicy::source(self : RegoPolicy) -> String {
  self.source
}

///|
/// Returns the vocabulary keys declared via package-scope `custom.okf.vocabulary`.
pub fn RegoPolicy::vocabulary(
  self : RegoPolicy,
) -> ReadOnlyArray[@okf.KeyDefinition] {
  self.vocabulary
}

///|
/// Returns all OKF rules exported by this Rego policy.
pub fn RegoPolicy::rules(self : RegoPolicy) -> ReadOnlyArray[RegoExportedRule] {
  self.rules
}

///|
/// Returns all OKF classifiers exported by this Rego policy, in source line order.
pub fn RegoPolicy::classifiers(
  self : RegoPolicy,
) -> ReadOnlyArray[RegoExportedClassifier] {
  self.classifiers
}

///|
/// Returns all pre-compiled OKF classifiers exported by this Rego policy, in
/// source line order.
pub fn RegoPolicy::compiled_classifiers(
  self : RegoPolicy,
) -> ReadOnlyArray[CompiledRegoClassifier] {
  let out = self.classifiers.map(c => c.compiled)
  ReadOnlyArray::from_array(out)
}

///|
/// Returns the compiled Rego policy for evaluation or unit testing.
pub fn RegoPolicy::compiled(self : RegoPolicy) -> @compile.CompiledPolicy {
  self.compiled
}

///|
/// Converts one exported Rego rule into an executable `@knowledge.Rule`, optionally
/// scoped to a single bundle layer.
pub fn RegoPolicy::rule_to_okf(
  self : RegoPolicy,
  exported : RegoExportedRule,
  bundle_scope? : @okf.BundleLabel,
) -> @knowledge.Rule {
  let compiled = self.compiled
  let origin_path = self.origin.to_string()
  let rule_label = exported.name.to_string()
  let default_msg = exported.description.unwrap_or(
    "rego rule `\{rule_label}` failed",
  )
  @knowledge.Rule::Rule(exported.name, exported.severity, ctx => {
    let input = rego_input_of_context(ctx, bundle_scope?)
    eval_rego_rule_issues(
      ctx,
      compiled,
      exported.rego_path[:],
      input,
      exported.budget,
      origin_path,
      rule_label,
      None,
      default_msg,
      bundle_scope?,
    )
  })
}

///|
priv struct RegoPolicyProfile {
  policy : RegoPolicy
}

///|
impl @knowledge.Profile for RegoPolicyProfile with fn name(self) {
  self.policy.package_name
}

///|
impl @knowledge.Profile for RegoPolicyProfile with fn vocabulary(self) {
  self.policy.vocabulary.iter().collect()
}

///|
impl @knowledge.Profile for RegoPolicyProfile with fn rule_sets(self) {
  let rules = self.policy.rules
    .iter()
    .map(r => self.policy.rule_to_okf(r))
    .collect()
  [@knowledge.RuleSet(self.policy.package_name, rules)]
}

///|
/// Exposes this Rego policy as an OKF profile (package vocabulary and exported rules).
pub fn RegoPolicy::profile(self : RegoPolicy) -> &@knowledge.Profile {
  ({ policy: self, } : RegoPolicyProfile)
}

///|
/// The result of reading a standalone `.rego` policy source.
pub(all) enum RegoPolicyLoad {
  Loaded(RegoPolicy)
  Invalid(PackOrigin, PackError)
}

///|
/// Parses and compiles a standalone `.rego` policy without raising; errors
/// become `Invalid(origin, error)`.
pub fn RegoPolicyLoad::read(
  origin : PackOrigin,
  source : String,
) -> RegoPolicyLoad {
  try RegoPolicy::RegoPolicy(origin, source) catch {
    e => Invalid(origin, e)
  } noraise {
    policy => Loaded(policy)
  }
}

///|
/// Returns the profile for this load: either the compiled Rego policy or a
/// single `rule-pack-invalid` diagnostic rule.
pub fn RegoPolicyLoad::profile(self : RegoPolicyLoad) -> &@knowledge.Profile {
  match self {
    Loaded(policy) => policy.profile()
    Invalid(origin, error) => ({ origin, error, } : InvalidPackProfile)
  }
}
