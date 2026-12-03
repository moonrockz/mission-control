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
  name : @okf.RuleName
  severity : @okf.Severity
  /// Free text for people.
  description : String?
  overridable : Bool
  replaces : @okf.RuleName?
  budget : @vm.StepBudget
  rego_path : ReadOnlyArray[String]
  line : Int32
}

///|
/// Returns the exported kebab-case OKF rule name.
pub fn RegoExportedRule::name(self : RegoExportedRule) -> @okf.RuleName {
  self.name
}

///|
/// Returns the default severity declared by this exported Rego rule.
pub fn RegoExportedRule::severity(self : RegoExportedRule) -> @okf.Severity {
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
pub fn RegoExportedRule::replaces(self : RegoExportedRule) -> @okf.RuleName? {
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
/// A validated, pre-compiled standalone `.rego` policy exporting one or more
/// OKF rules via `# METADATA` (`custom.okf.*`).
struct RegoPolicy {
  origin : PackOrigin
  package_name : String
  source : String
  vocabulary : ReadOnlyArray[@okf.KeyDefinition]
  rules : ReadOnlyArray[RegoExportedRule]
  compiled : @compile.CompiledPolicy
}

///|
pub impl Eq for RegoPolicy with fn equal(self, other) {
  self.origin == other.origin &&
  self.package_name == other.package_name &&
  self.source == other.source &&
  self.vocabulary == other.vocabulary &&
  self.rules == other.rules
}

///|
pub impl @debug.Debug for RegoPolicy with fn to_repr(self) {
  @debug.Repr::ctor("RegoPolicy", [
    (Some("origin"), @debug.Repr(self.origin)),
    (Some("package_name"), @debug.Repr(self.package_name)),
    (Some("rules"), @debug.Repr(self.rules)),
  ])
}

///|
/// Parses and compiles a standalone `.rego` policy source, discovering exported
/// OKF rules from rule-scope `# METADATA` (`custom.okf.rule`) and vocabulary
/// keys from package-scope `# METADATA` (`custom.okf.vocabulary`).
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
  let seen_names : Array[@okf.RuleName] = []
  for ast_rule in mod.rules() {
    for ann in ast_rule.annotations() {
      let okf_meta = metadata_map_get(ann.custom(), "okf")
      let ann_line = ann.span().start().line()
      // Also accept vocabulary declared on rule annotations if present.
      for def in parse_rego_vocabulary(okf_meta, origin_str, ann_line) {
        vocab.push(def)
      }
      guard metadata_map_get(okf_meta, "rule") is Some(rule_val) else {
        continue
      }
      guard rule_val is @ast.String(raw_name) else {
        raise problem_at(
          ann_line,
          InvalidRego(origin_str, "`custom.okf.rule` must be a string"),
        )
      }
      let name = @okf.RuleName::RuleName(raw_name) catch {
        _ => raise problem_at(ann_line, InvalidRuleName(raw_name))
      }
      if seen_names.contains(name) {
        raise problem_at(ann_line, DuplicateRule(raw_name))
      }
      let sev : @okf.Severity = match metadata_map_get(okf_meta, "severity") {
        None => Warning
        Some(@ast.String("error")) => Error
        Some(@ast.String("warn")) => Warning
        Some(@ast.String("info")) => Info
        Some(@ast.String(other)) =>
          raise problem_at(ann_line, InvalidSeverity(other))
        Some(_) =>
          raise problem_at(
            ann_line,
            InvalidRego(origin_str, "`custom.okf.severity` must be a string"),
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
      let replaces : @okf.RuleName? = match
        metadata_map_get(okf_meta, "replaces") {
        None => None
        Some(@ast.String(rep_text)) => {
          let r = @okf.RuleName::RuleName(rep_text) catch {
            _ => raise problem_at(ann_line, InvalidRuleName(rep_text))
          }
          Some(r)
        }
        Some(_) =>
          raise problem_at(
            ann_line,
            InvalidRego(origin_str, "`custom.okf.replaces` must be a string"),
          )
      }
      let budget : @vm.StepBudget = match metadata_map_get(okf_meta, "budget") {
        None => @vm.StepBudget::default()
        Some(@ast.Int(n)) => {
          if n <= 0L || n > 2_147_483_647L {
            raise problem_at(
              ann_line,
              InvalidRego(
                raw_name, "step budget must be a positive 32-bit integer",
              ),
            )
          }
          @vm.StepBudget(n.to_int()) catch {
            err => raise problem_at(ann_line, InvalidRego(raw_name, "\{err}"))
          }
        }
        Some(_) =>
          raise problem_at(
            ann_line,
            InvalidRego(
              raw_name, "`custom.okf.budget` must be a positive integer",
            ),
          )
      }
      let description : String? = match ann.description() {
        Some(d) if !d.trim(chars=" \t\r\n").is_empty() => Some(d)
        _ =>
          match ann.title() {
            Some(t) if !t.trim(chars=" \t\r\n").is_empty() => Some(t)
            _ => None
          }
      }
      guard rule_head_static_path(ast_rule.head()) is Some(head_segs) else {
        raise problem_at(
          ann_line,
          InvalidRego(
            raw_name, "exported OKF rule must have a static rule name",
          ),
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
      seen_names.push(name)
      exported.push({
        name,
        severity: sev,
        description,
        overridable,
        replaces,
        budget,
        rego_path: ReadOnlyArray::from_array(full_path),
        line: ann_line,
      })
    }
  }

  if exported.is_empty() {
    raise problem_at(
      1,
      InvalidRego(
        origin_str, "policy exports no rules with `custom.okf.rule` metadata",
      ),
    )
  }

  {
    origin,
    package_name: mod.package_path().to_string(),
    source,
    vocabulary: ReadOnlyArray::from_array(vocab),
    rules: ReadOnlyArray::from_array(exported),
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
/// Returns the compiled Rego policy for evaluation or unit testing.
pub fn RegoPolicy::compiled(self : RegoPolicy) -> @compile.CompiledPolicy {
  self.compiled
}

///|
/// Converts one exported Rego rule into an executable `@okf.Rule`, optionally
/// scoped to a single bundle layer.
pub fn RegoPolicy::rule_to_okf(
  self : RegoPolicy,
  exported : RegoExportedRule,
  bundle_scope? : @okf.BundleLabel,
) -> @okf.Rule {
  let compiled = self.compiled
  let origin_path = self.origin.to_string()
  let rule_label = exported.name.to_string()
  let default_msg = exported.description.unwrap_or(
    "rego rule `\{rule_label}` failed",
  )
  @okf.Rule::Rule(exported.name, exported.severity, ctx => {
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
impl @okf.Profile for RegoPolicyProfile with fn name(self) {
  self.policy.package_name
}

///|
impl @okf.Profile for RegoPolicyProfile with fn vocabulary(self) {
  self.policy.vocabulary.iter().collect()
}

///|
impl @okf.Profile for RegoPolicyProfile with fn rule_sets(self) {
  let rules = self.policy.rules
    .iter()
    .map(r => self.policy.rule_to_okf(r))
    .collect()
  [@okf.RuleSet(self.policy.package_name, rules)]
}

///|
/// Exposes this Rego policy as an OKF profile (package vocabulary and exported rules).
pub fn RegoPolicy::profile(self : RegoPolicy) -> &@okf.Profile {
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
pub fn RegoPolicyLoad::profile(self : RegoPolicyLoad) -> &@okf.Profile {
  match self {
    Loaded(policy) => policy.profile()
    Invalid(origin, error) => ({ origin, error, } : InvalidPackProfile)
  }
}
