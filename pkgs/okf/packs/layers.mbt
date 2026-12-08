///|
/// Where a layer of rules comes from, from the broadest to the most specific.
#derive(Eq, Debug)
pub(all) enum LayerOrigin {
  /// The configuration: the merged configuration files. It is the policy root.
  PolicyRoot
  /// The bundle layer of one bundle: the key `x-mission-control` of its root
  /// `index.md`.
  BundleLayer(@okf.BundleLabel)
  /// The options of one command.
  CommandLine
}

///|
/// A name for the layer in messages, such as `the bundle design`.
pub fn LayerOrigin::describe(self : LayerOrigin) -> String {
  match self {
    PolicyRoot => "the configuration"
    BundleLayer(label) => "the bundle \{label}"
    CommandLine => "the command line"
  }
}

///|
/// Converts this rule layer into its corresponding `@view.FactOrigin` (TRUST-1).
pub fn LayerOrigin::fact_origin(self : LayerOrigin) -> @view.FactOrigin {
  match self {
    PolicyRoot => @view.FactOrigin::PolicyRoot
    BundleLayer(label) => {
      let layer_label = @view.LayerLabel(label.to_string()) catch {
        _ => abort("bundle labels are non-empty without line breaks")
      }
      @view.FactOrigin::BundleLayer(layer_label)
    }
    CommandLine => @view.FactOrigin::CommandLine
  }
}

///|
/// Where the rules of a layer come from: a profile, a YAML rule pack, or a
/// standalone `.rego` policy.
pub(all) enum RuleSource {
  /// A profile, such as the built-in `openspec` profile.
  ProfileSource(&@okf.Profile)
  /// A YAML rule pack, parsed or not.
  PackSource(PackLoad)
  /// A standalone `.rego` policy file, compiled or not.
  RegoSource(RegoPolicyLoad)
}

///|
/// The policy root: the configuration. Only this layer marks rules as
/// overridable or grants the lower-facts permit by rule name, and it can
/// change any rule.
struct PolicyLayer {
  sources : ReadOnlyArray[RuleSource]
  severities : ReadOnlyArray[(@okf.RuleName, @okf.Severity)]
  disabled : ReadOnlyArray[@okf.RuleName]
  overridable : ReadOnlyArray[@okf.RuleName]
  trust_lower_facts : ReadOnlyArray[@okf.RuleName]
}

///|
pub fn PolicyLayer::PolicyLayer(
  sources~ : ArrayView[RuleSource] = [],
  severities~ : ArrayView[(@okf.RuleName, @okf.Severity)] = [],
  disabled~ : ArrayView[@okf.RuleName] = [],
  overridable~ : ArrayView[@okf.RuleName] = [],
  trust_lower_facts~ : ArrayView[@okf.RuleName] = [],
) -> PolicyLayer {
  {
    sources: ReadOnlyArray::from_array(sources.to_owned()),
    severities: ReadOnlyArray::from_array(severities.to_owned()),
    disabled: ReadOnlyArray::from_array(disabled.to_owned()),
    overridable: ReadOnlyArray::from_array(overridable.to_owned()),
    trust_lower_facts: ReadOnlyArray::from_array(trust_lower_facts.to_owned()),
  }
}

///|
/// A layer below the policy root: a bundle layer or the command line. It can
/// add rules, raise severities and replace rules. It can lower a severity or
/// turn off a rule only when the policy root marks the rule as overridable.
struct Layer {
  origin : LayerOrigin
  sources : ReadOnlyArray[RuleSource]
  severities : ReadOnlyArray[(@okf.RuleName, @okf.Severity)]
  disabled : ReadOnlyArray[@okf.RuleName]
}

///|
/// The bundle layer of one bundle.
pub fn Layer::bundle(
  label : @okf.BundleLabel,
  sources~ : ArrayView[RuleSource] = [],
  severities~ : ArrayView[(@okf.RuleName, @okf.Severity)] = [],
  disabled~ : ArrayView[@okf.RuleName] = [],
) -> Layer {
  {
    origin: BundleLayer(label),
    sources: ReadOnlyArray::from_array(sources.to_owned()),
    severities: ReadOnlyArray::from_array(severities.to_owned()),
    disabled: ReadOnlyArray::from_array(disabled.to_owned()),
  }
}

///|
/// The command-line layer.
pub fn Layer::command_line(
  sources~ : ArrayView[RuleSource] = [],
  severities~ : ArrayView[(@okf.RuleName, @okf.Severity)] = [],
  disabled~ : ArrayView[@okf.RuleName] = [],
) -> Layer {
  {
    origin: CommandLine,
    sources: ReadOnlyArray::from_array(sources.to_owned()),
    severities: ReadOnlyArray::from_array(severities.to_owned()),
    disabled: ReadOnlyArray::from_array(disabled.to_owned()),
  }
}

///|
pub fn Layer::origin(self : Layer) -> LayerOrigin {
  self.origin
}

///|
/// One rule of a plan, with where it comes from and what the layers did to it.
#derive(Debug)
pub struct PlannedRule {
  name : @okf.RuleName
  /// Free text for people.
  description : String?
  /// The severity that the rule source gives.
  default_severity : @okf.Severity
  /// The severity after the layers.
  severity : @okf.Severity
  /// The layer that set the severity, or `None` for the default.
  severity_layer : LayerOrigin?
  /// The rule set, profile or pack path that defines the rule. Display text.
  source : String
  /// The layer that defines the rule.
  defined_in : LayerOrigin
  overridable : Bool
  /// True when the rule counts facts from layers below `defined_in`.
  trusts_lower_facts : Bool
  replaces : @okf.RuleName?
  /// The rule that replaces this one; it then does not run.
  replaced_by : @okf.RuleName?
  /// The layer that turned the rule off; it then does not run.
  disabled_by : LayerOrigin?
}

///|
/// True when the rule runs: no layer turned it off and no rule replaces it.
pub fn PlannedRule::active(self : PlannedRule) -> Bool {
  self.replaced_by is None && self.disabled_by is None
}

///|
/// The one effective trust filter of a planned rule: all facts of `view` when
/// `self.trusts_lower_facts` is true, or `view.trusted_by(self.defined_in.fact_origin())`.
pub fn PlannedRule::counted_facts(
  self : PlannedRule,
  view : @view.ResourceView,
) -> @view.ResourceView {
  counted_facts_for(self.defined_in, self.trusts_lower_facts, view)
}

///|
/// A rule while the plan is built.
priv struct Draft {
  rule : @okf.Rule
  pack_rule : (PackRule, PackOrigin)?
  description : String?
  default_severity : @okf.Severity
  mut severity : @okf.Severity
  mut severity_layer : LayerOrigin?
  source : String
  defined_in : LayerOrigin
  overridable : Bool
  trusts_lower_facts : Bool
  replaces : @okf.RuleName?
  mut replaced_by : @okf.RuleName?
  mut disabled_by : LayerOrigin?
}

///|
fn Draft::active(self : Draft) -> Bool {
  self.replaced_by is None && self.disabled_by is None
}

///|
/// The rules that a plan runs, the profiles that give vocabulary and other
/// definitions, and the findings of the merge.
struct RulePlan {
  rules : ReadOnlyArray[PlannedRule]
  /// Each active rule with its effective severity.
  active : ReadOnlyArray[@okf.Rule]
  profiles : ReadOnlyArray[&@okf.Profile]
  /// Ordered classifiers collected from all layers in layer order.
  classifiers : ReadOnlyArray[PlannedClassifier]
  /// Provider registry used to build document views for this plan.
  registry : @view.ProviderRegistry
  /// Optional extra caller facts per document.
  caller_facts : (@okf.Bundle, @okf.Document) -> ReadOnlyArray[
    (@view.Fact, @view.FactOrigin),
  ]
  /// Severity changes and disabled names of the policy root for rules that are
  /// not in the plan, such as the built-in rules of `validate`.
  passed_severities : ReadOnlyArray[(@okf.RuleName, @okf.Severity)]
  passed_disabled : ReadOnlyArray[@okf.RuleName]
  /// The merge findings, by rule name.
  issues : ReadOnlyArray[(@okf.RuleName, @okf.Issue)]
}

///|
fn builtin_name(text : String) -> @okf.RuleName {
  @okf.RuleName::RuleName(text) catch {
    _ => panic()
  }
}

///|
/// The rule that reports a change that a layer may not make.
pub fn rule_override_refused() -> @okf.RuleName {
  builtin_name("rule-override-refused")
}

///|
/// The rule that reports a rule that a layer turned off.
pub fn rule_disabled() -> @okf.RuleName {
  builtin_name("rule-disabled")
}

///|
/// The rules of the merge itself. Only the policy root can change them.
fn policy_rules() -> Array[(@okf.RuleName, @okf.Severity)] {
  [
    (rule_override_refused(), Warning),
    (rule_disabled(), Info),
    (rule_pack_invalid(), Error),
  ]
}

///|
fn is_policy_rule(name : @okf.RuleName) -> Bool {
  policy_rules().iter().any(p => p.0 == name)
}

///|
/// 0 for the most severe.
fn rank(s : @okf.Severity) -> Int32 {
  match s {
    Error => 0
    Warning => 1
    Info => 2
  }
}

///|
/// A profile that gives validation its definitions but no rules: the plan runs
/// the rules itself. A method that raises still raises, so validation reports
/// the profile as invalid.
priv struct DefinitionsOnly {
  inner : &@okf.Profile
}

///|
impl @okf.Profile for DefinitionsOnly with fn name(self) {
  self.inner.name()
}

///|
impl @okf.Profile for DefinitionsOnly with fn vocabulary(self) {
  self.inner.vocabulary()
}

///|
impl @okf.Profile for DefinitionsOnly with fn bundle_keys(self) {
  self.inner.bundle_keys()
}

///|
impl @okf.Profile for DefinitionsOnly with fn treats_as_asset(self, path) {
  self.inner.treats_as_asset(path)
}

///|
impl @okf.Profile for DefinitionsOnly with fn derive_metadata(self, doc) {
  self.inner.derive_metadata(doc)
}

///|
impl @okf.Profile for DefinitionsOnly with fn registers(self) {
  self.inner.registers()
}

///|
impl @okf.Profile for DefinitionsOnly with fn reference_fields(self) {
  self.inner.reference_fields()
}

///|
impl @okf.Profile for DefinitionsOnly with fn templates(self) {
  self.inner.templates()
}

///|
impl @okf.Profile for DefinitionsOnly with fn rule_sets(self) {
  self.inner.rule_sets() |> ignore
  []
}

///|
impl @okf.Profile for DefinitionsOnly with fn options(self) {
  self.inner.options()
}

///|
impl @okf.Profile for DefinitionsOnly with fn relations(self, bundle, doc) {
  self.inner.relations(bundle, doc)
}

///|
impl @okf.Profile for DefinitionsOnly with fn severities(self) {
  self.inner.severities() |> ignore
  []
}

///|
/// The state of a merge.
priv struct Merge {
  drafts : Array[Draft]
  profiles : Array[&@okf.Profile]
  classifiers : Array[PlannedClassifier]
  overridable : Array[@okf.RuleName]
  trust_lower_facts : Array[@okf.RuleName]
  passed_severities : Array[(@okf.RuleName, @okf.Severity)]
  passed_disabled : Array[@okf.RuleName]
  issues : Array[(@okf.RuleName, @okf.Issue)]
}

///|
fn Merge::find(self : Merge, name : @okf.RuleName) -> Draft? {
  self.drafts.iter().find_first(d => d.rule.name() == name)
}

///|
fn Merge::refuse(self : Merge, message : String) -> Unit {
  self.issues.push((rule_override_refused(), @okf.Issue::config(message)))
}

///|
/// Adds one rule of a layer. A rule with `replaces` turns off the named rule; a
/// rule whose name is already in the plan is refused.
fn Merge::add(
  self : Merge,
  rule : @okf.Rule,
  layer : LayerOrigin,
  source : String,
  pack_rule~ : (PackRule, PackOrigin)? = None,
  default_severity~ : @okf.Severity = rule.severity(),
  description~ : String? = None,
  overridable~ : Bool = false,
  trust_lower_facts~ : Bool = false,
  replaces~ : @okf.RuleName? = None,
  pack~ : String? = None,
) -> Unit {
  let name = rule.name()
  if self.find(name) is Some(existing) {
    self.refuse(
      "\{layer.describe()} defines the rule `\{name}` again in \{source}; \{existing.source} already defines it. Use `replaces` to replace a rule.",
    )
    return
  }
  if replaces is Some(old) {
    match self.find(old) {
      Some(target) if target.active() => target.replaced_by = Some(name)
      _ => {
        let message = "the rule `\{name}` replaces `\{old}`, but no active rule in a layer below has that name"
        let issue = match pack {
          Some(path) => @okf.Issue::pack(path, message)
          None => @okf.Issue::config(message)
        }
        self.issues.push((rule_pack_invalid(), issue))
      }
    }
  }
  self.drafts.push({
    rule,
    pack_rule,
    description,
    default_severity,
    severity: default_severity,
    severity_layer: None,
    source,
    defined_in: layer,
    overridable: overridable || self.overridable.contains(name),
    trusts_lower_facts: trust_lower_facts ||
    self.trust_lower_facts.contains(name),
    replaces,
    replaced_by: None,
    disabled_by: None,
  })
}

///|
/// Adds the rules and classifiers of each source of a layer.
fn Merge::add_sources(
  self : Merge,
  sources : ReadOnlyArray[RuleSource],
  layer : LayerOrigin,
) -> Unit {
  let bundle_scope : @okf.BundleLabel? = match layer {
    BundleLayer(label) => Some(label)
    PolicyRoot | CommandLine => None
  }
  for source in sources {
    match source {
      ProfileSource(profile) => {
        self.profiles.push(({ inner: profile, } : DefinitionsOnly))
        // A profile of the product always emits BuiltIn facts, even when named
        // only by a bundle layer (TRUST-1).
        for c in profile.classifiers() {
          self.classifiers.push(CodeClassifier(c, BuiltIn, bundle_scope))
        }
        // A profile that raises here is reported as invalid by validation.
        let sets = profile.rule_sets() catch { _ => [] }
        let preferred = profile.severities() catch { _ => [] }
        for set in sets {
          for rule in set.rules() {
            let default_severity = preferred
              .iter()
              .find_first(p => p.0 == rule.name())
              .map(p => p.1)
              .unwrap_or(rule.severity())
            self.add(rule, layer, profile.name(), default_severity~)
          }
        }
      }
      PackSource(Loaded(pack)) => {
        self.profiles.push(({ inner: pack.profile(), } : DefinitionsOnly))
        let fact_origin = layer.fact_origin()
        for cr in pack.classifiers {
          self.classifiers.push(
            PackClassifierRule(cr, fact_origin, bundle_scope),
          )
        }
        for rule in pack.rules {
          // A bundle layer's rules select only from that bundle.
          let scoped = match layer {
            BundleLayer(label) => rule.in_bundle(label)
            PolicyRoot | CommandLine => rule
          }
          self.add(
            scoped.to_rule_with_origin(pack.origin, pack.classifiers),
            layer,
            pack.origin.to_string(),
            pack_rule=Some((scoped, pack.origin)),
            description=scoped.description,
            // Only the policy root grants overridability; a pack of a lower
            // layer cannot mark its own rule overridable.
            overridable=layer is PolicyRoot && scoped.overridable,
            // Each layer can open its own rule to lower layers (TRUST-1).
            trust_lower_facts=scoped.trust_lower_facts,
            replaces=scoped.replaces,
            pack=Some(pack.origin.to_string()),
          )
        }
      }
      // An invalid pack keeps its own rule, which reports the problem.
      PackSource(Invalid(_, _) as load) => self.profiles.push(load.profile())
      RegoSource(Loaded(policy)) => {
        self.profiles.push(({ inner: policy.profile(), } : DefinitionsOnly))
        for rule in policy.rules {
          self.add(
            policy.rule_to_okf(rule, bundle_scope?),
            layer,
            policy.origin.to_string(),
            description=rule.description,
            overridable=layer is PolicyRoot && rule.overridable,
            replaces=rule.replaces,
            pack=Some(policy.origin.to_string()),
          )
        }
      }
      RegoSource(Invalid(_, _) as load) => self.profiles.push(load.profile())
    }
  }
}

///|
/// Applies the severity changes and the disabled rules of a layer below the
/// policy root.
fn Merge::apply_layer(self : Merge, layer : Layer) -> Unit {
  let who = layer.origin.describe()
  for pair in layer.severities {
    let (name, severity) = pair
    if is_policy_rule(name) {
      self.refuse("\{who} cannot change `\{name}`; only the configuration can")
      continue
    }
    guard self.find(name) is Some(draft) else {
      self.refuse("\{who} changes `\{name}`, but no active rule has that name")
      continue
    }
    if rank(severity) <= rank(draft.severity) || draft.overridable {
      draft.severity = severity
      draft.severity_layer = Some(layer.origin)
    } else {
      self.refuse(
        "\{who} cannot lower `\{name}` from \{draft.severity.to_string()} to \{severity.to_string()}: the configuration does not mark it as overridable",
      )
    }
  }
  for name in layer.disabled {
    if is_policy_rule(name) {
      self.refuse(
        "\{who} cannot turn off `\{name}`; only the configuration can",
      )
      continue
    }
    guard self.find(name) is Some(draft) && draft.active() else {
      self.refuse(
        "\{who} turns off `\{name}`, but no active rule has that name",
      )
      continue
    }
    if draft.overridable {
      draft.disabled_by = Some(layer.origin)
      self.issues.push(
        (rule_disabled(), @okf.Issue::config("\{who} turns off `\{name}`")),
      )
    } else {
      self.refuse(
        "\{who} cannot turn off `\{name}`: the configuration does not mark it as overridable",
      )
    }
  }
}

///|
/// Merges rule layers from the policy root to the most specific layer.
/// `builtin` are the rule sets that always run, such as OKF conformance and
/// the advisory rules; they are overridable. The same input always gives the
/// same plan.
pub fn RulePlan::merge(
  builtin : ArrayView[@okf.RuleSet],
  root : PolicyLayer,
  layers : ArrayView[Layer],
  registry~ : @view.ProviderRegistry = @markdown.default_registry(),
  caller_facts~ : (@okf.Bundle, @okf.Document) -> ReadOnlyArray[
    (@view.Fact, @view.FactOrigin),
  ] = (_, _) => [],
) -> RulePlan {
  let m : Merge = {
    drafts: [],
    profiles: [],
    classifiers: [],
    overridable: root.overridable.iter().collect(),
    trust_lower_facts: root.trust_lower_facts.iter().collect(),
    passed_severities: [],
    passed_disabled: [],
    issues: [],
  }
  for set in builtin {
    for rule in set.rules() {
      m.add(rule, PolicyRoot, set.name(), overridable=true)
    }
  }
  m.add_sources(root.sources, PolicyRoot)
  // The policy root can change any rule.
  for pair in root.severities {
    match m.find(pair.0) {
      Some(draft) => {
        draft.severity = pair.1
        draft.severity_layer = Some(PolicyRoot)
      }
      None => m.passed_severities.push(pair)
    }
  }
  for name in root.disabled {
    match m.find(name) {
      Some(draft) => draft.disabled_by = Some(PolicyRoot)
      None => m.passed_disabled.push(name)
    }
  }
  for layer in layers {
    m.add_sources(layer.sources, layer.origin)
    m.apply_layer(layer)
  }
  let classifiers = ReadOnlyArray::from_array(m.classifiers[:])
  let cache : Map[@okf.DocKey, @view.ResourceView] = Map([])
  let view_of = (bundle : @okf.Bundle, doc : @okf.Document) => {
    let key = @okf.DocKey::of(bundle, doc)
    match cache.get(key) {
      Some(v) => v
      None => {
        let v = build_document_view(
          bundle,
          doc,
          classifiers[:],
          registry,
          caller_facts,
        ).view()
        cache[key] = v
        v
      }
    }
  }
  let rules = m.drafts.map(d => {
    name: d.rule.name(),
    description: d.description,
    default_severity: d.default_severity,
    severity: d.severity,
    severity_layer: d.severity_layer,
    source: d.source,
    defined_in: d.defined_in,
    overridable: d.overridable,
    trusts_lower_facts: d.trusts_lower_facts,
    replaces: d.replaces,
    replaced_by: d.replaced_by,
    disabled_by: d.disabled_by,
  })
  let active = m.drafts
    .iter()
    .filter(d => d.active())
    .map(d => {
      let base = match d.pack_rule {
        Some((pr, origin)) =>
          pr.to_planned_rule(
            origin,
            d.defined_in,
            d.trusts_lower_facts,
            view_of,
          )
        None => d.rule
      }
      base.with_severity(d.severity)
    })
    .collect()
  {
    rules: ReadOnlyArray::from_array(rules),
    active: ReadOnlyArray::from_array(active),
    profiles: ReadOnlyArray::from_array(m.profiles),
    classifiers,
    registry,
    caller_facts,
    passed_severities: ReadOnlyArray::from_array(m.passed_severities),
    passed_disabled: ReadOnlyArray::from_array(m.passed_disabled),
    issues: ReadOnlyArray::from_array(m.issues),
  }
}

///|
/// Builds the resource view of `(bundle, doc)` using the ordered classifiers
/// of this plan.
pub fn RulePlan::view_of(
  self : RulePlan,
  bundle : @okf.Bundle,
  doc : @okf.Document,
) -> @okf.DocumentViewOutcome {
  build_document_view(
    bundle,
    doc,
    self.classifiers[:],
    self.registry,
    self.caller_facts,
  )
}

///|
/// Every rule of the plan, in the order the layers defined them, with the
/// rules that do not run.
pub fn RulePlan::rules(self : RulePlan) -> ReadOnlyArray[PlannedRule] {
  self.rules
}

///|
/// The rule with that name.
pub fn RulePlan::rule(self : RulePlan, name : @okf.RuleName) -> PlannedRule? {
  self.rules.iter().find_first(r => r.name == name)
}

///|
/// The findings of the merge, as rule names and issues.
pub fn RulePlan::issues(
  self : RulePlan,
) -> ReadOnlyArray[(@okf.RuleName, @okf.Issue)] {
  self.issues
}

///|
/// The rule sets to validate with: the active rules at their effective
/// severities, and the rules that report the merge findings.
pub fn RulePlan::rule_sets(self : RulePlan) -> Array[@okf.RuleSet] {
  let issues = self.issues
  let policy = policy_rules().map(pair => {
    let (name, severity) = pair
    @okf.Rule::Rule(name, severity, _ => {
      issues.iter().filter(p => p.0 == name).map(p => p.1).collect()
    })
  })
  [
    @okf.RuleSet("plan", self.active.iter().collect()),
    @okf.RuleSet("policy", policy),
  ]
}

///|
/// The profiles to validate with. They give definitions such as vocabulary;
/// the plan's rule sets hold their rules.
pub fn RulePlan::profiles(self : RulePlan) -> Array[&@okf.Profile] {
  self.profiles.iter().collect()
}

///|
/// The validation config: the policy root's changes to rules that the plan
/// does not hold, such as the built-in rules of `validate`.
pub fn RulePlan::config(self : RulePlan) -> @okf.ValidationConfig {
  @okf.ValidationConfig(
    overrides=self.passed_severities.iter().collect(),
    disabled=self.passed_disabled.iter().collect(),
  )
}

///|
pub extend LayerOrigin with Eq::{not_equal, equal}

///|
pub extend LayerOrigin with @debug.Debug::{to_repr}

///|
pub extend PlannedRule with @debug.Debug::{to_repr}
