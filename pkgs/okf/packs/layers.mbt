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
/// A policy-root source or configuration file that could not be loaded for a
/// rule plan.
#derive(Eq, Debug)
pub struct PlanProblem {
  /// The display path of the file that failed to load.
  file : String
  /// Why the file failed to load. Free text for people.
  reason : String
}

///|
pub fn PlanProblem::PlanProblem(
  file~ : String,
  reason~ : String,
) -> PlanProblem {
  { file, reason, }
}

///|
/// The policy root: the configuration. Only this layer marks rules as
/// overridable or grants the lower-facts permit by rule name, and it can
/// change any rule.
struct PolicyLayer {
  sources : ReadOnlyArray[RuleSource]
  severities : ReadOnlyArray[(@okf.RuleName, @okf.Severity)]
  weights : ReadOnlyArray[(@okf.RuleName, @okf.Points)]
  disabled : ReadOnlyArray[@okf.RuleName]
  overridable : ReadOnlyArray[@okf.RuleName]
  trust_lower_facts : ReadOnlyArray[@okf.RuleName]
}

///|
pub fn PolicyLayer::PolicyLayer(
  sources~ : ArrayView[RuleSource] = [],
  severities~ : ArrayView[(@okf.RuleName, @okf.Severity)] = [],
  weights~ : ArrayView[(@okf.RuleName, @okf.Points)] = [],
  disabled~ : ArrayView[@okf.RuleName] = [],
  overridable~ : ArrayView[@okf.RuleName] = [],
  trust_lower_facts~ : ArrayView[@okf.RuleName] = [],
) -> PolicyLayer {
  {
    sources: ReadOnlyArray::from_array(sources.to_owned()),
    severities: ReadOnlyArray::from_array(severities.to_owned()),
    weights: ReadOnlyArray::from_array(weights.to_owned()),
    disabled: ReadOnlyArray::from_array(disabled.to_owned()),
    overridable: ReadOnlyArray::from_array(overridable.to_owned()),
    trust_lower_facts: ReadOnlyArray::from_array(trust_lower_facts.to_owned()),
  }
}

///|
/// A layer below the policy root: a bundle layer or the command line. It can
/// add rules (with weight zero), raise severities, raise weights of rules that
/// are scoring rules at the policy root, and replace rules of the same layer.
/// It can lower a severity, lower a weight, turn off a rule, or replace an
/// inherited rule only when the policy root marks the rule as overridable.
struct Layer {
  origin : LayerOrigin
  sources : ReadOnlyArray[RuleSource]
  severities : ReadOnlyArray[(@okf.RuleName, @okf.Severity)]
  weights : ReadOnlyArray[(@okf.RuleName, @okf.Points)]
  disabled : ReadOnlyArray[@okf.RuleName]
}

///|
/// The bundle layer of one bundle.
pub fn Layer::bundle(
  label : @okf.BundleLabel,
  sources~ : ArrayView[RuleSource] = [],
  severities~ : ArrayView[(@okf.RuleName, @okf.Severity)] = [],
  weights~ : ArrayView[(@okf.RuleName, @okf.Points)] = [],
  disabled~ : ArrayView[@okf.RuleName] = [],
) -> Layer {
  {
    origin: BundleLayer(label),
    sources: ReadOnlyArray::from_array(sources.to_owned()),
    severities: ReadOnlyArray::from_array(severities.to_owned()),
    weights: ReadOnlyArray::from_array(weights.to_owned()),
    disabled: ReadOnlyArray::from_array(disabled.to_owned()),
  }
}

///|
/// The command-line layer.
pub fn Layer::command_line(
  sources~ : ArrayView[RuleSource] = [],
  severities~ : ArrayView[(@okf.RuleName, @okf.Severity)] = [],
  weights~ : ArrayView[(@okf.RuleName, @okf.Points)] = [],
  disabled~ : ArrayView[@okf.RuleName] = [],
) -> Layer {
  {
    origin: CommandLine,
    sources: ReadOnlyArray::from_array(sources.to_owned()),
    severities: ReadOnlyArray::from_array(severities.to_owned()),
    weights: ReadOnlyArray::from_array(weights.to_owned()),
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
  /// The weight that the rule source gives (zero when unset).
  default_weight : @okf.Points
  /// The effective weight after the layers.
  weight : @okf.Points
  /// The layer that set the effective weight, or `None` for the default.
  weight_layer : LayerOrigin?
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
  is_rego : Bool
  rego_bundle_scope : @okf.BundleLabel?
  description : String?
  default_severity : @okf.Severity
  mut severity : @okf.Severity
  mut severity_layer : LayerOrigin?
  default_weight : @okf.Points
  mut root_weight : @okf.Points
  mut weight : @okf.Points
  mut weight_layer : LayerOrigin?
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
/// An active rule entry stored inside `RulePlan` so validation and selection
/// recording share the same view lookup and trust-filtered vocabulary.
priv struct ActiveEntry {
  rule : @okf.Rule
  pack_rule : (PackRule, PackOrigin)?
  is_rego : Bool
  rego_bundle_scope : @okf.BundleLabel?
  severity : @okf.Severity
  weight : @okf.Points
  defined_in : LayerOrigin
  trusts_lower_facts : Bool
  vocabulary : @okf.Vocabulary
}

///|
/// The rules that a plan runs, the profiles that give vocabulary and other
/// definitions, and the findings of the merge.
struct RulePlan {
  rules : ReadOnlyArray[PlannedRule]
  /// Active rule entries with effective severity, weight, and trusted vocabulary.
  active_entries : ReadOnlyArray[ActiveEntry]
  profiles : ReadOnlyArray[&@okf.Profile]
  /// Ordered classifiers collected from all layers in layer order.
  classifiers : ReadOnlyArray[PlannedClassifier]
  /// Provider registry used to build document views for this plan.
  registry : @view.ProviderRegistry
  /// Host limits governing Rego classifiers in views built by this plan.
  limits : RegoClassifierLimits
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
  /// Policy-root rule packs or standalone Rego policies that did not load.
  failed_root_sources : ReadOnlyArray[PlanProblem]
  /// Configuration files that could not be read or parsed.
  config_problems : ReadOnlyArray[PlanProblem]
}

///|
/// The result of validating knowledge with a rule plan: the validation report
/// and the selections recorded for each scoring rule on each document.
struct PlanValidation {
  report : @okf.Report
  doc_selections : Map[@okf.DocKey, ReadOnlyArray[@okf.RuleSelection]]
  stray_selections : Map[@okf.StorePath, ReadOnlyArray[@okf.RuleSelection]]
}

///|
/// The sorted validation report of the run.
pub fn PlanValidation::report(self : PlanValidation) -> @okf.Report {
  self.report
}

///|
/// The recorded selections of every scoring rule for the given bundle document.
pub fn PlanValidation::selections_for(
  self : PlanValidation,
  key : @okf.DocKey,
) -> ReadOnlyArray[@okf.RuleSelection] {
  self.doc_selections.get(key).unwrap_or([])
}

///|
/// The recorded selections of every scoring rule for a stray document outside
/// any bundle.
pub fn PlanValidation::selections_for_stray(
  self : PlanValidation,
  path : @okf.StorePath,
) -> ReadOnlyArray[@okf.RuleSelection] {
  self.stray_selections.get(path).unwrap_or([])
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
/// The rule that reports a Rego classifier that failed to run.
pub fn rule_rego_classifier_failed() -> @okf.RuleName {
  builtin_name("rego-classifier-failed")
}

///|
/// The rules of the merge itself. Only the policy root can change them.
fn policy_rules() -> Array[(@okf.RuleName, @okf.Severity)] {
  [
    (rule_override_refused(), Warning),
    (rule_disabled(), Info),
    (rule_pack_invalid(), Error),
    (rule_rego_classifier_failed(), Error),
  ]
}

///|
/// True when `name` is one of the rules of the merge itself
/// (`rule-override-refused`, `rule-disabled`, `rule-pack-invalid`, or
/// `rego-classifier-failed`). Such rules never become scoring rules, never take
/// points, and never create rule problems.
pub fn is_merge_rule(name : @okf.RuleName) -> Bool {
  name == rule_override_refused() ||
  name == rule_disabled() ||
  name == rule_pack_invalid() ||
  name == rule_rego_classifier_failed()
}

///|
fn is_policy_rule(name : @okf.RuleName) -> Bool {
  is_merge_rule(name)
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
  /// Vocabulary sources tagged with their trust origin (`BuiltIn` for product
  /// profiles; `layer.fact_origin()` for rule packs and standalone Rego).
  vocab_sources : Array[(&@okf.Profile, @view.FactOrigin)]
  classifiers : Array[PlannedClassifier]
  overridable : Array[@okf.RuleName]
  trust_lower_facts : Array[@okf.RuleName]
  replaced_policy_rules : Array[@okf.RuleName]
  passed_severities : Array[(@okf.RuleName, @okf.Severity)]
  passed_disabled : Array[@okf.RuleName]
  issues : Array[(@okf.RuleName, @okf.Issue)]
  failed_root_sources : Array[PlanProblem]
  mut source_slots : Int32
  mut total_rego_classifiers : Int32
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
/// Adds one rule of a layer.
///
/// Replacement follows RULE-4 in two steps:
/// 1. The target must be an active rule earlier in the merge order (policy
///    rules, built-in rule sets, policy root sources, then each lower layer's
///    sources in order); otherwise `rule-pack-invalid` is reported.
/// 2. The policy root may replace any active rule (including a policy rule);
///    a lower layer may replace only a rule that the policy root marked as
///    overridable or that the same layer defines, and never a policy rule.
///    A refused replacement keeps the target active, adds the new rule with
///    `replaces = None`, and reports `rule-override-refused`.
fn Merge::add(
  self : Merge,
  rule : @okf.Rule,
  layer : LayerOrigin,
  source : String,
  pack_rule~ : (PackRule, PackOrigin)? = None,
  is_rego~ : Bool = false,
  rego_bundle_scope~ : @okf.BundleLabel? = None,
  default_severity~ : @okf.Severity = rule.severity(),
  default_weight~ : @okf.Points = rule.weight(),
  description~ : String? = None,
  overridable~ : Bool = false,
  trust_lower_facts~ : Bool = false,
  replaces~ : @okf.RuleName? = None,
  pack~ : String? = None,
) -> Unit {
  let name = rule.name()
  if is_policy_rule(name) {
    self.refuse(
      "\{layer.describe()} cannot define `\{name}` in \{source}: `\{name}` is a built-in policy rule",
    )
    return
  }
  if self.find(name) is Some(existing) {
    self.refuse(
      "\{layer.describe()} defines the rule `\{name}` again in \{source}; \{existing.source} already defines it. Use `replaces` to replace a rule.",
    )
    return
  }
  let mut effective_replaces : @okf.RuleName? = None
  if replaces is Some(old) {
    if is_policy_rule(old) {
      if self.replaced_policy_rules.contains(old) ||
        self.passed_disabled.contains(old) {
        let message = "the rule `\{name}` replaces `\{old}`, but no active rule earlier in the merge order has that name"
        let issue = match pack {
          Some(path) => @okf.Issue::pack(path, message)
          None => @okf.Issue::config(message)
        }
        self.issues.push((rule_pack_invalid(), issue))
      } else if layer is PolicyRoot {
        self.replaced_policy_rules.push(old)
        if !self.passed_disabled.contains(old) {
          self.passed_disabled.push(old)
        }
        effective_replaces = Some(old)
      } else {
        self.refuse(
          "\{layer.describe()} cannot replace `\{old}` with `\{name}`: only the configuration can replace a policy rule",
        )
      }
    } else {
      match self.find(old) {
        Some(target) if target.active() => {
          let permitted = layer is PolicyRoot ||
            target.overridable ||
            target.defined_in == layer
          if permitted {
            target.replaced_by = Some(name)
            effective_replaces = Some(old)
          } else {
            self.refuse(
              "\{layer.describe()} cannot replace `\{old}` with `\{name}`: the configuration does not mark `\{old}` as overridable",
            )
          }
        }
        _ => {
          let message = "the rule `\{name}` replaces `\{old}`, but no active rule earlier in the merge order has that name"
          let issue = match pack {
            Some(path) => @okf.Issue::pack(path, message)
            None => @okf.Issue::config(message)
          }
          self.issues.push((rule_pack_invalid(), issue))
        }
      }
    }
  }
  let initial_weight = match layer {
    PolicyRoot =>
      if is_policy_rule(name) {
        @okf.Points::zero()
      } else {
        default_weight
      }
    BundleLayer(_) | CommandLine => {
      // Built-in profile rules carry default weights for when the policy root
      // activates them; activating a built-in profile from a lower layer must
      // not emit spurious `rule-override-refused` findings (keep weight 0).
      if default_weight.is_positive() && pack_rule is Some(_) {
        self.refuse(
          "\{layer.describe()} cannot give `\{name}` a weight of \{default_weight}: only the configuration can make a scoring rule",
        )
      }
      @okf.Points::zero()
    }
  }
  self.drafts.push({
    rule,
    pack_rule,
    is_rego,
    rego_bundle_scope,
    description,
    default_severity,
    severity: default_severity,
    severity_layer: None,
    default_weight,
    root_weight: initial_weight,
    weight: initial_weight,
    weight_layer: None,
    source,
    defined_in: layer,
    overridable: overridable || self.overridable.contains(name),
    trusts_lower_facts: trust_lower_facts ||
    self.trust_lower_facts.contains(name),
    replaces: effective_replaces,
    replaced_by: None,
    disabled_by: None,
  })
}

///|
fn Merge::record_admission_refusal(
  self : Merge,
  origin : PackOrigin,
  layer : LayerOrigin,
  refusal : AdmissionRefusal,
) -> Unit {
  let msg = refusal.message(origin)
  let err = PackError(line=1, problem=AdmissionRefused(msg))
  let prof : &@okf.Profile = ({ origin, error: err, } : InvalidPackProfile)
  self.profiles.push(prof)
  if layer is PolicyRoot {
    self.failed_root_sources.push(
      PlanProblem(file=origin.to_string(), reason=msg),
    )
  }
}

///|
/// Checks `ADMIT-1` limits defensively for a `PackSource` or `RegoSource`
/// passed directly to `RulePlan::merge`. Returns `true` when the source is
/// admitted (and updates `total_rego_classifiers`).
fn Merge::admit_loaded_source(
  self : Merge,
  origin : PackOrigin,
  layer : LayerOrigin,
  slot_index : Int32,
  source_bytes : Int64,
  classifier_count : Int32,
) -> Bool {
  if slot_index >= admission_max_sources {
    self.record_admission_refusal(
      origin,
      layer,
      TooManySources(limit=admission_max_sources),
    )
    return false
  }
  if source_bytes > admission_max_source_bytes {
    let size : SourceByteSize = { bytes: source_bytes, }
    self.record_admission_refusal(
      origin,
      layer,
      SourceTooLarge(size~, limit_bytes=admission_max_source_bytes),
    )
    return false
  }
  let projected = self.total_rego_classifiers.to_int64() +
    classifier_count.to_int64()
  if projected > admission_max_rego_classifiers.to_int64() {
    let reported = if projected > 2147483647L {
      2147483647
    } else {
      projected.to_int()
    }
    self.record_admission_refusal(
      origin,
      layer,
      TooManyRegoClassifiers(
        count=reported,
        limit=admission_max_rego_classifiers,
      ),
    )
    return false
  }
  self.total_rego_classifiers += classifier_count
  true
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
        let defs : &@okf.Profile = ({ inner: profile, } : DefinitionsOnly)
        self.profiles.push(defs)
        // A profile of the product always provides BuiltIn vocabulary and facts,
        // even when named only by a bundle layer (RULE-2, TRUST-1).
        self.vocab_sources.push((defs, @view.FactOrigin::BuiltIn))
        self.classifiers.push(
          ProfileClassifiers(profile, BuiltIn, bundle_scope),
        )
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
            self.add(
              rule,
              layer,
              profile.name(),
              default_severity~,
              default_weight=rule.weight(),
            )
          }
        }
      }
      PackSource(Loaded(pack)) => {
        let slot = self.source_slots
        self.source_slots += 1
        if !self.admit_loaded_source(
            pack.origin,
            layer,
            slot,
            pack.source_bytes,
            pack.rego_classifier_count(),
          ) {
          continue
        }
        let defs : &@okf.Profile = ({ inner: pack.profile(), } : DefinitionsOnly)
        self.profiles.push(defs)
        let fact_origin = layer.fact_origin()
        self.vocab_sources.push((defs, fact_origin))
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
            default_weight=scoped.weight,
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
      PackSource(Invalid(origin, PackError(problem~, ..)) as load) => {
        let slot = self.source_slots
        self.source_slots += 1
        if slot >= admission_max_sources && !(problem is AdmissionRefused(_)) {
          self.record_admission_refusal(
            origin,
            layer,
            TooManySources(limit=admission_max_sources),
          )
        } else {
          self.profiles.push(load.profile())
          if layer is PolicyRoot {
            self.failed_root_sources.push(
              PlanProblem(file=origin.to_string(), reason=problem.message()),
            )
          }
        }
      }
      RegoSource(Loaded(policy)) => {
        let slot = self.source_slots
        self.source_slots += 1
        let source_bytes = loader_utf8_byte_len(policy.source)
        let cls_count = policy.classifiers.length()
        if !self.admit_loaded_source(
            policy.origin,
            layer,
            slot,
            source_bytes,
            cls_count,
          ) {
          continue
        }
        let defs : &@okf.Profile = (
          { inner: policy.profile(), } : DefinitionsOnly)
        self.profiles.push(defs)
        let fact_origin = layer.fact_origin()
        self.vocab_sources.push((defs, fact_origin))
        for compiled_cls in policy.compiled_classifiers() {
          self.classifiers.push(
            RegoPolicyClassifier(compiled_cls, fact_origin, bundle_scope),
          )
        }
        for rule in policy.rules {
          self.add(
            policy.rule_to_okf(rule, bundle_scope?),
            layer,
            policy.origin.to_string(),
            is_rego=true,
            rego_bundle_scope=bundle_scope,
            default_weight=@okf.Points::zero(),
            description=rule.description,
            overridable=layer is PolicyRoot && rule.overridable,
            replaces=rule.replaces,
            pack=Some(policy.origin.to_string()),
          )
        }
      }
      RegoSource(Invalid(origin, PackError(problem~, ..)) as load) => {
        let slot = self.source_slots
        self.source_slots += 1
        if slot >= admission_max_sources && !(problem is AdmissionRefused(_)) {
          self.record_admission_refusal(
            origin,
            layer,
            TooManySources(limit=admission_max_sources),
          )
        } else {
          self.profiles.push(load.profile())
          if layer is PolicyRoot {
            self.failed_root_sources.push(
              PlanProblem(file=origin.to_string(), reason=problem.message()),
            )
          }
        }
      }
    }
  }
}

///|
/// Applies the severity changes, weight changes, and disabled rules of a layer
/// below the policy root.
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
  for pair in layer.weights {
    let (name, weight) = pair
    if is_policy_rule(name) {
      self.refuse("\{who} cannot change `\{name}`; only the configuration can")
      continue
    }
    guard self.find(name) is Some(draft) && draft.active() else {
      self.refuse(
        "\{who} sets the weight of `\{name}`, but no active rule has that name",
      )
      continue
    }
    if draft.root_weight.is_zero() {
      if weight.is_positive() {
        self.refuse(
          "\{who} cannot give `\{name}` a weight of \{weight}: the configuration gives it weight 0",
        )
      }
      continue
    }
    if weight >= draft.weight || draft.overridable {
      draft.weight = weight
      draft.weight_layer = Some(layer.origin)
    } else {
      self.refuse(
        "\{who} cannot lower the weight of `\{name}` from \{draft.weight} to \{weight}: the configuration does not mark it as overridable",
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
/// Builds the trust-filtered vocabulary for one rule (RULE-2).
fn vocabulary_for_rule(
  vocab_sources : Array[(&@okf.Profile, @view.FactOrigin)],
  defined_in : LayerOrigin,
  trusts_lower_facts : Bool,
) -> @okf.Vocabulary {
  let rule_origin = defined_in.fact_origin()
  let trusted : Array[&@okf.Profile] = []
  for pair in vocab_sources {
    let (profile, origin) = pair
    if trusts_lower_facts || rule_origin.trusts(origin) {
      trusted.push(profile)
    }
  }
  @okf.Vocabulary::of_profiles(trusted[:])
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
  limits~ : RegoClassifierLimits = RegoClassifierLimits::default(),
) -> RulePlan {
  let m : Merge = {
    drafts: [],
    profiles: [],
    vocab_sources: [],
    classifiers: [],
    overridable: root.overridable.iter().collect(),
    trust_lower_facts: root.trust_lower_facts.iter().collect(),
    replaced_policy_rules: [],
    passed_severities: [],
    passed_disabled: [],
    issues: [],
    failed_root_sources: [],
    source_slots: 0,
    total_rego_classifiers: 0,
  }
  for set in builtin {
    for rule in set.rules() {
      m.add(
        rule,
        PolicyRoot,
        set.name(),
        default_weight=rule.weight(),
        overridable=true,
      )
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
  for pair in root.weights {
    let (rname, w) = pair
    if is_policy_rule(rname) {
      continue
    }
    if m.find(rname) is Some(draft) {
      draft.weight = w
      draft.root_weight = w
      draft.weight_layer = Some(PolicyRoot)
    }
  }
  for name in root.disabled {
    match m.find(name) {
      Some(draft) => draft.disabled_by = Some(PolicyRoot)
      None =>
        if !m.passed_disabled.contains(name) {
          m.passed_disabled.push(name)
        }
    }
  }
  for layer in layers {
    m.add_sources(layer.sources, layer.origin)
    m.apply_layer(layer)
  }
  let classifiers = ReadOnlyArray::from_array(m.classifiers[:])
  let rules = m.drafts.map(d => {
    name: d.rule.name(),
    description: d.description,
    default_severity: d.default_severity,
    severity: d.severity,
    severity_layer: d.severity_layer,
    default_weight: d.default_weight,
    weight: d.weight,
    weight_layer: d.weight_layer,
    source: d.source,
    defined_in: d.defined_in,
    overridable: d.overridable,
    trusts_lower_facts: d.trusts_lower_facts,
    replaces: d.replaces,
    replaced_by: d.replaced_by,
    disabled_by: d.disabled_by,
  })
  let active_entries = m.drafts
    .iter()
    .filter(d => d.active())
    .map(d => {
      let vocab = vocabulary_for_rule(
        m.vocab_sources,
        d.defined_in,
        d.trusts_lower_facts,
      )
      {
        rule: d.rule,
        pack_rule: d.pack_rule,
        is_rego: d.is_rego,
        rego_bundle_scope: d.rego_bundle_scope,
        severity: d.severity,
        weight: d.weight,
        defined_in: d.defined_in,
        trusts_lower_facts: d.trusts_lower_facts,
        vocabulary: vocab,
      }
    })
    .collect()
  {
    rules: ReadOnlyArray::from_array(rules),
    active_entries: ReadOnlyArray::from_array(active_entries),
    profiles: ReadOnlyArray::from_array(m.profiles),
    classifiers,
    registry,
    limits,
    caller_facts,
    passed_severities: ReadOnlyArray::from_array(m.passed_severities),
    passed_disabled: ReadOnlyArray::from_array(m.passed_disabled),
    issues: ReadOnlyArray::from_array(m.issues),
    failed_root_sources: ReadOnlyArray::from_array(m.failed_root_sources),
    config_problems: [],
  }
}

///|
/// The host limits governing Rego classifiers in views built by this plan.
pub fn RulePlan::limits(self : RulePlan) -> RegoClassifierLimits {
  self.limits
}

///|
/// Builds the resource view of `(bundle, doc)` using the ordered classifiers
/// of this plan and a fresh `ViewStepBudget` from `limits` (or `self.limits()`).
pub fn RulePlan::view_of(
  self : RulePlan,
  bundle : @okf.Bundle,
  doc : @okf.Document,
  limits? : RegoClassifierLimits,
) -> @okf.DocumentViewOutcome {
  build_document_view(
    bundle,
    doc,
    self.classifiers[:],
    self.registry,
    self.caller_facts,
    limits=limits.unwrap_or(self.limits),
  )
}

///|
/// Returns the ordered `(classifier, origin)` pairs of this plan that apply to
/// `bundle` and `doc` (or all unscoped classifiers when `bundle` is `None`),
/// each wrapped with `without_classifier_problems` and sharing one fresh
/// `ViewStepBudget` from `limits` (or `self.limits()`).
pub fn RulePlan::classifiers_for(
  self : RulePlan,
  bundle? : @okf.Bundle,
  doc? : @okf.Document,
  limits? : RegoClassifierLimits,
  exclude_profiles~ : ArrayView[String] = [],
) -> Array[(&@view.Classifier, @view.FactOrigin)] {
  let effective_limits = limits.unwrap_or(self.limits)
  let okf_limits = to_okf_host_limits(effective_limits)
  let view_budget = ViewStepBudget(effective_limits)
  let out : Array[(&@view.Classifier, @view.FactOrigin)] = []
  for entry in self.classifiers {
    match entry {
      ProfileClassifiers(profile, origin, scope) => {
        if exclude_profiles.contains(profile.name()) {
          continue
        }
        let matches = match (scope, bundle) {
          (None, _) => true
          (Some(lbl), Some(b)) if b.label() == lbl => true
          _ => false
        }
        if matches {
          for c in profile.classifiers_with_limits(okf_limits) {
            out.push((without_classifier_problems(c), origin))
          }
        }
      }
      PackClassifierRule(rule, origin, scope) =>
        match (scope, bundle) {
          (None, _) =>
            out.push(
              (
                without_classifier_problems(
                  rule.to_classifier(bundle?, doc?, view_budget~),
                ),
                origin,
              ),
            )
          (Some(lbl), Some(b)) if b.label() == lbl =>
            out.push(
              (
                without_classifier_problems(
                  rule.to_classifier(bundle?, doc?, view_budget~),
                ),
                origin,
              ),
            )
          _ => ()
        }
      RegoPolicyClassifier(compiled, origin, scope) =>
        match (scope, bundle) {
          (None, _) =>
            out.push(
              (
                without_classifier_problems(compiled.for_view(view_budget~)),
                origin,
              ),
            )
          (Some(lbl), Some(b)) if b.label() == lbl =>
            out.push(
              (
                without_classifier_problems(compiled.for_view(view_budget~)),
                origin,
              ),
            )
          _ => ()
        }
    }
  }
  out
}

///|
/// True when `self` has any Rego classifier (from a pack or standalone policy)
/// or built-in profile classifier scoped to `bundle`.
fn RulePlan::has_rego_or_profile_classifier_for(
  self : RulePlan,
  bundle : @okf.Bundle,
) -> Bool {
  for entry in self.classifiers {
    match entry {
      PackClassifierRule(rule, _, scope) if rule.is_rego() =>
        if scope is None || scope == Some(bundle.label()) {
          return true
        }
      RegoPolicyClassifier(_, _, scope) | ProfileClassifiers(_, _, scope) =>
        if scope is None || scope == Some(bundle.label()) {
          return true
        }
      PackClassifierRule(_, _, _) => ()
    }
  }
  false
}

///|
/// Every rule of the plan, in the order the layers defined them, with the
/// rules that do not run.
pub fn RulePlan::rules(self : RulePlan) -> ReadOnlyArray[PlannedRule] {
  self.rules
}

///|
/// Every active rule of the plan with an effective weight above zero, excluding
/// rules of the merge itself.
pub fn RulePlan::scoring_rules(self : RulePlan) -> ReadOnlyArray[PlannedRule] {
  ReadOnlyArray::from_array(
    self.rules
    .iter()
    .filter(r => r.active() && r.weight.is_positive() && !is_merge_rule(r.name))
    .collect(),
  )
}

///|
/// Each rule pack or standalone Rego policy of the policy root that failed to
/// load, parse, or compile.
pub fn RulePlan::failed_root_sources(
  self : RulePlan,
) -> ReadOnlyArray[PlanProblem] {
  self.failed_root_sources
}

///|
/// Returns a copy of this plan recording a configuration file that could not
/// be read or parsed.
pub fn RulePlan::with_configuration_problem(
  self : RulePlan,
  file : String,
  reason : String,
) -> RulePlan {
  let problem = PlanProblem(file~, reason~)
  let next = self.config_problems.iter().collect()
  if !next.contains(problem) {
    next.push(problem)
  }
  { ..self, config_problems: ReadOnlyArray::from_array(next), }
}

///|
/// All plan-level loading problems: failed policy-root sources followed by
/// configuration problems.
pub fn RulePlan::plan_problems(self : RulePlan) -> ReadOnlyArray[PlanProblem] {
  let out : Array[PlanProblem] = []
  for p in self.failed_root_sources {
    out.push(p)
  }
  for p in self.config_problems {
    out.push(p)
  }
  ReadOnlyArray::from_array(out)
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
fn RulePlan::rule_sets_with_views(
  self : RulePlan,
  view_of : (@okf.Bundle, @okf.Document) -> @view.ResourceView,
  cached_view : (@okf.Bundle, @okf.Document) -> @view.ResourceView?,
) -> Array[@okf.RuleSet] {
  let active = self.active_entries
    .iter()
    .map(entry => {
      let base = match entry.pack_rule {
        Some((pr, origin)) =>
          pr.to_planned_rule(
            origin,
            entry.defined_in,
            entry.trusts_lower_facts,
            view_of,
          )
        None => entry.rule
      }
      let vocab = entry.vocabulary
      base
      .with_severity(entry.severity)
      .with_weight(entry.weight)
      .map_context(ctx => ctx.with_vocabulary(vocab).with_views(view_of))
    })
    .collect()
  let issues = self.issues
  let policy = policy_rules().map(pair => {
    let (name, severity) = pair
    if name == rule_rego_classifier_failed() {
      @okf.Rule::Rule(name, severity, ctx => {
        let out : Array[@okf.Issue] = []
        for doc_pair in ctx.knowledge.documents() {
          let (bundle, doc) = doc_pair
          let view_opt = if self.has_rego_or_profile_classifier_for(bundle) {
            Some(view_of(bundle, doc))
          } else {
            cached_view(bundle, doc)
          }
          if view_opt is Some(view) {
            for prob in classifier_problems_of_view(view) {
              out.push(@okf.Issue::at(bundle, doc, prob.0))
            }
          }
        }
        out
      })
    } else {
      @okf.Rule::Rule(name, severity, _ => {
        issues.iter().filter(p => p.0 == name).map(p => p.1).collect()
      })
    }
  })
  [@okf.RuleSet("plan", active), @okf.RuleSet("policy", policy)]
}

///|
/// The rule sets to validate with: the active rules at their effective
/// severities and weights with trust-filtered vocabularies, and the rules that
/// report the merge findings.
pub fn RulePlan::rule_sets(self : RulePlan) -> Array[@okf.RuleSet] {
  let cache : Map[@okf.DocKey, @view.ResourceView] = Map([])
  let view_of = (bundle : @okf.Bundle, doc : @okf.Document) => {
    let key = @okf.DocKey::of(bundle, doc)
    match cache.get(key) {
      Some(v) => v
      None => {
        let v = self.view_of(bundle, doc).view()
        cache[key] = v
        v
      }
    }
  }
  let cached_view = (bundle : @okf.Bundle, doc : @okf.Document) => {
    cache.get(@okf.DocKey::of(bundle, doc))
  }
  self.rule_sets_with_views(view_of, cached_view)
}

///|
/// Computes the `RuleSelection` of every scoring rule in this plan for one
/// document of a bundle, given its full view and text.
pub fn RulePlan::selections_for_document(
  self : RulePlan,
  bundle : @okf.Bundle,
  doc : @okf.Document,
  full_view : @view.ResourceView,
  text : @text.DocumentText,
) -> ReadOnlyArray[@okf.RuleSelection] {
  let out : Array[@okf.RuleSelection] = []
  for entry in self.active_entries {
    let name = entry.rule.name()
    guard entry.weight.is_positive() && !is_merge_rule(name) else { continue }
    let counted = counted_facts_for(
      entry.defined_in,
      entry.trusts_lower_facts,
      full_view,
    )
    let selection : @okf.Selection = match entry.pack_rule {
      Some((pr, _)) =>
        if !pr.selector.matches_with_view(bundle, doc, counted) {
          NotSelected
        } else {
          match pr.selector.part {
            None => Resource
            Some(part_facts) => {
              let matched = counted.parts_matching(part_facts[:])
              if matched.is_empty() {
                NotSelected
              } else {
                let rest : Array[@view.PartKey] = []
                for i in 1..<matched.length() {
                  rest.push(matched[i].key())
                }
                Parts(@okf.PartKeys(matched[0].key(), rest=rest[:]))
              }
            }
          }
        }
      None =>
        if entry.is_rego {
          match entry.rego_bundle_scope {
            Some(lbl) if lbl != bundle.label() => NotSelected
            _ => Resource
          }
        } else {
          entry.rule.scored_parts(counted, text)
        }
    }
    out.push(@okf.RuleSelection(rule=name, selection~))
  }
  ReadOnlyArray::from_array(out)
}

///|
/// Computes the `RuleSelection` of every scoring rule in this plan for a stray
/// document outside every bundle.
pub fn RulePlan::selections_for_stray(
  self : RulePlan,
  full_view : @view.ResourceView,
  text : @text.DocumentText,
) -> ReadOnlyArray[@okf.RuleSelection] {
  let out : Array[@okf.RuleSelection] = []
  for entry in self.active_entries {
    let name = entry.rule.name()
    guard entry.weight.is_positive() && !is_merge_rule(name) else { continue }
    let selection : @okf.Selection = match entry.pack_rule {
      Some(_) => NotSelected
      None =>
        if entry.is_rego {
          NotSelected
        } else if entry.rule.has_scored_parts() {
          let counted = counted_facts_for(
            entry.defined_in,
            entry.trusts_lower_facts,
            full_view,
          )
          entry.rule.scored_parts(counted, text)
        } else {
          NotSelected
        }
    }
    out.push(@okf.RuleSelection(rule=name, selection~))
  }
  ReadOnlyArray::from_array(out)
}

///|
/// Runs validation with this plan and records the `RuleSelection` of every
/// scoring rule for every document, using a single view evaluation per document
/// (or the caller-supplied `views` lookup).
pub fn RulePlan::validate_with_selections(
  self : RulePlan,
  knowledge : @okf.Knowledge,
  clock : &@okf.Clock,
  resolver? : &@okf.LinkResolver,
  views? : (@okf.Bundle, @okf.Document) -> @view.ResourceView,
  strays~ : ArrayView[(@okf.StorePath, @view.ResourceView, @text.DocumentText)] = [],
) -> PlanValidation {
  let cache : Map[@okf.DocKey, @view.ResourceView] = Map([])
  let view_of = (bundle : @okf.Bundle, doc : @okf.Document) => {
    let key = @okf.DocKey::of(bundle, doc)
    match cache.get(key) {
      Some(v) => v
      None => {
        let v = match views {
          Some(lookup) => lookup(bundle, doc)
          None => self.view_of(bundle, doc).view()
        }
        cache[key] = v
        v
      }
    }
  }
  let cached_view = (bundle : @okf.Bundle, doc : @okf.Document) => {
    cache.get(@okf.DocKey::of(bundle, doc))
  }
  let report = @okf.validate(
    knowledge,
    self.rule_sets_with_views(view_of, cached_view),
    clock,
    config=self.config(),
    resolver?,
    profiles=self.profiles(),
  )
  let doc_selections : Map[@okf.DocKey, ReadOnlyArray[@okf.RuleSelection]] = Map([],
  )
  for pair in knowledge.documents() {
    let (bundle, doc) = pair
    let key = @okf.DocKey::of(bundle, doc)
    let full_view = view_of(bundle, doc)
    let text = @text.document_text(doc.text())
    doc_selections[key] = self.selections_for_document(
      bundle, doc, full_view, text,
    )
  }
  let stray_selections : Map[@okf.StorePath, ReadOnlyArray[@okf.RuleSelection]] = Map([],
  )
  for item in strays {
    let (path, full_view, text) = item
    stray_selections[path] = self.selections_for_stray(full_view, text)
  }
  { report, doc_selections, stray_selections, }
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
pub extend PlanProblem with Eq::{not_equal, equal}

///|
pub extend PlanProblem with @debug.Debug::{to_repr}

///|
pub extend PlannedRule with @debug.Debug::{to_repr}
