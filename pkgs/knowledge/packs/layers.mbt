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
  ProfileSource(&@knowledge.Profile)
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
/// The problem of an extension of a rule plan. It names the extension in the
/// place of a file.
pub fn PlanProblem::of_extension(problem : ExtensionProblem) -> PlanProblem {
  { file: "extension \{problem.extension()}", reason: problem.reason(), }
}

///|
/// The policy root: the configuration. Only this layer marks rules as
/// overridable or grants the lower-facts permit by rule name, and it can
/// change any rule.
struct PolicyLayer {
  sources : ReadOnlyArray[RuleSource]
  severities : ReadOnlyArray[(@knowledge.RuleName, @knowledge.Severity)]
  scopes : ReadOnlyArray[ScopeSetting]
  weights : ReadOnlyArray[(@knowledge.RuleName, @knowledge.Points)]
  disabled : ReadOnlyArray[@knowledge.RuleName]
  overridable : ReadOnlyArray[@knowledge.RuleName]
  trust_lower_facts : ReadOnlyArray[@knowledge.RuleName]
  provenance : ReadOnlyArray[(String, SettingOrigin)]
}

///|
pub fn PolicyLayer::PolicyLayer(
  sources~ : ArrayView[RuleSource] = [],
  severities~ : ArrayView[(@knowledge.RuleName, @knowledge.Severity)] = [],
  scopes~ : ArrayView[ScopeSetting] = [],
  weights~ : ArrayView[(@knowledge.RuleName, @knowledge.Points)] = [],
  disabled~ : ArrayView[@knowledge.RuleName] = [],
  overridable~ : ArrayView[@knowledge.RuleName] = [],
  trust_lower_facts~ : ArrayView[@knowledge.RuleName] = [],
  provenance~ : ArrayView[(String, SettingOrigin)] = [],
) -> PolicyLayer {
  {
    sources: ReadOnlyArray::from_array(sources.to_owned()),
    severities: ReadOnlyArray::from_array(severities.to_owned()),
    scopes: ReadOnlyArray::from_array(scopes.to_owned()),
    weights: ReadOnlyArray::from_array(weights.to_owned()),
    disabled: ReadOnlyArray::from_array(disabled.to_owned()),
    overridable: ReadOnlyArray::from_array(overridable.to_owned()),
    trust_lower_facts: ReadOnlyArray::from_array(trust_lower_facts.to_owned()),
    provenance: ReadOnlyArray::from_array(provenance.to_owned()),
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
  severities : ReadOnlyArray[(@knowledge.RuleName, @knowledge.Severity)]
  scopes : ReadOnlyArray[ScopeSetting]
  weights : ReadOnlyArray[(@knowledge.RuleName, @knowledge.Points)]
  disabled : ReadOnlyArray[@knowledge.RuleName]
  provenance : ReadOnlyArray[(String, SettingOrigin)]
}

///|
/// The bundle layer of one bundle.
pub fn Layer::bundle(
  label : @okf.BundleLabel,
  sources~ : ArrayView[RuleSource] = [],
  severities~ : ArrayView[(@knowledge.RuleName, @knowledge.Severity)] = [],
  scopes~ : ArrayView[ScopeSetting] = [],
  weights~ : ArrayView[(@knowledge.RuleName, @knowledge.Points)] = [],
  disabled~ : ArrayView[@knowledge.RuleName] = [],
  provenance~ : ArrayView[(String, SettingOrigin)] = [],
) -> Layer {
  {
    origin: BundleLayer(label),
    sources: ReadOnlyArray::from_array(sources.to_owned()),
    severities: ReadOnlyArray::from_array(severities.to_owned()),
    scopes: ReadOnlyArray::from_array(scopes.to_owned()),
    weights: ReadOnlyArray::from_array(weights.to_owned()),
    disabled: ReadOnlyArray::from_array(disabled.to_owned()),
    provenance: ReadOnlyArray::from_array(provenance.to_owned()),
  }
}

///|
/// The command-line layer.
pub fn Layer::command_line(
  sources~ : ArrayView[RuleSource] = [],
  severities~ : ArrayView[(@knowledge.RuleName, @knowledge.Severity)] = [],
  scopes~ : ArrayView[ScopeSetting] = [],
  weights~ : ArrayView[(@knowledge.RuleName, @knowledge.Points)] = [],
  disabled~ : ArrayView[@knowledge.RuleName] = [],
  provenance~ : ArrayView[(String, SettingOrigin)] = [],
) -> Layer {
  {
    origin: CommandLine,
    sources: ReadOnlyArray::from_array(sources.to_owned()),
    severities: ReadOnlyArray::from_array(severities.to_owned()),
    scopes: ReadOnlyArray::from_array(scopes.to_owned()),
    weights: ReadOnlyArray::from_array(weights.to_owned()),
    disabled: ReadOnlyArray::from_array(disabled.to_owned()),
    provenance: ReadOnlyArray::from_array(provenance.to_owned()),
  }
}

///|
/// The origin of this rule layer.
pub fn Layer::origin(self : Layer) -> LayerOrigin {
  self.origin
}

///|
/// One change that a layer asked for one rule.
#derive(Eq, Debug)
pub(all) enum RuleChange {
  SetSeverity(@knowledge.Severity)
  SetWeight(@knowledge.Points)
  TurnOff
  MarkOverridable
  PermitLowerFacts
  /// A rule of this layer asked to replace this rule.
  ReplacedBy(@knowledge.RuleName)
  /// This rule asked to replace the named rule.
  Replaces(@knowledge.RuleName)
}

///|
/// Who asked for a rule change.
#derive(Eq, Debug)
pub(all) enum ChangeSource {
  /// A key of a settings file, such as `kb.weight` of `mission-control.toml`.
  Setting(file~ : String, key~ : String)
  /// An option of the command line of the CLI, such as `--severity`.
  CommandLineOption(option~ : String)
  /// A key of the rule definition in a pack or a policy, such as
  /// `overridable: true`, `trust-lower-facts: true`, or `replaces:`.
  RuleDefinition(source~ : String)
  /// A default of a built-in policy, such as the overridable mark that
  /// `RulePlan::merge` gives each rule of a built-in rule set.
  Default(source~ : String)
}

///|
/// Why a layer was not permitted to make a change.
#derive(Eq, Debug)
pub(all) enum RefusalReason {
  /// The policy root does not mark the rule as overridable.
  NotOverridable
  /// Only the policy root changes a rule of the merge itself.
  RuleOfTheMerge
  /// A lower layer cannot give a weight to a rule whose root weight is zero.
  NoWeightAtRoot
  /// A rule of the merge itself keeps the weight zero.
  MergeRuleTakesNoPoints
}

///|
/// Why a change could not be applied to a rule.
#derive(Eq, Debug)
pub(all) enum NotAppliedReason {
  /// No rule in the plan has the name that `replaces` gives.
  TargetAbsent
  /// `replaces` names the rule that asks.
  TargetIsSelf
  /// The named rule is later in the merge order.
  TargetLater
  /// The named rule is turned off or replaced.
  TargetNotActive
  /// The change is for a rule that is turned off or replaced.
  RuleNotActive
}

///|
/// Outcome of one requested change in a layer step.
#derive(Eq, Debug)
pub(all) enum ChangeResult {
  Applied
  /// The layer does not have the permit.
  Refused(RefusalReason)
  /// The change names no rule that it can act on.
  NotApplied(NotAppliedReason)
}

///|
/// One recorded change of a layer step, with its source and outcome.
#derive(Eq, Debug)
pub struct StepChange {
  change : RuleChange
  source : ChangeSource
  result : ChangeResult
}

///|
/// Constructs a `StepChange`.
pub fn StepChange::StepChange(
  change~ : RuleChange,
  source~ : ChangeSource,
  result~ : ChangeResult,
) -> StepChange {
  { change, source, result, }
}

///|
/// All changes requested for one rule by one layer in the merge.
#derive(Eq, Debug)
pub struct LayerStep {
  layer : LayerOrigin
  changes : ReadOnlyArray[StepChange]
}

///|
/// Constructs a `LayerStep`.
pub fn LayerStep::LayerStep(
  layer~ : LayerOrigin,
  changes~ : ArrayView[StepChange] = [],
) -> LayerStep {
  { layer, changes: ReadOnlyArray::from_array(changes.to_owned()), }
}

///|
/// A decision of the merge that has no planned rule to own its step.
#derive(Eq, Debug)
pub(all) enum MergeProblem {
  DuplicateDefinition(
    rule~ : @knowledge.RuleName,
    source~ : String,
    layer~ : LayerOrigin,
  )
  UnknownRule(
    rule~ : @knowledge.RuleName,
    source~ : ChangeSource,
    layer~ : LayerOrigin,
  )
}

///|
/// The facts that a planned rule counts.
#derive(Eq, Debug)
pub(all) enum CountedFacts {
  /// The facts that this layer trusts: the resource, built-in code, this
  /// layer, and each layer above it.
  TrustedBy(LayerOrigin)
  /// Each fact of the view, for a rule with the lower-facts permit.
  EachFact
  /// The `classifier-problem` facts of each origin that is not the resource,
  /// with no test of trust, for `rego-classifier-failed`.
  ClassifierProblems
  /// The decisions of the merge, for each other rule of the merge itself.
  MergeDecisions
}

///|
/// One rule of a plan, with where it comes from and what the layers did to it.
#derive(Debug)
pub struct PlannedRule {
  name : @knowledge.RuleName
  /// Free text for people.
  description : String?
  /// The severity that the rule source gives.
  default_severity : @knowledge.Severity
  /// The severity after the layers.
  severity : @knowledge.Severity
  /// The layer that set the severity, or `None` for the default.
  severity_layer : LayerOrigin?
  /// The weight that the rule source gives (zero when unset).
  default_weight : @knowledge.Points
  /// The effective weight after the layers.
  weight : @knowledge.Points
  /// The layer that set the effective weight, or `None` for the default.
  weight_layer : LayerOrigin?
  /// The rule set, profile or pack path that defines the rule. Display text.
  source : String
  /// The layer that defines the rule.
  defined_in : LayerOrigin
  overridable : Bool
  /// True when the rule counts facts from layers below `defined_in`.
  trusts_lower_facts : Bool
  replaces : @knowledge.RuleName?
  /// The rule that replaces this one; it then does not run.
  replaced_by : @knowledge.RuleName?
  /// The layer that turned the rule off; it then does not run.
  disabled_by : LayerOrigin?
  scope_history : ReadOnlyArray[ScopeDecision]
  priv steps : ReadOnlyArray[LayerStep]
  priv counted : CountedFacts
  priv selector_text : String?
  priv check_text : String
}

///|
/// True when the rule runs: no layer turned it off and no rule replaces it.
pub fn PlannedRule::active(self : PlannedRule) -> Bool {
  self.replaced_by is None && self.disabled_by is None
}

///|
/// The steps of the rule: one for the policy root and one for each more
/// specific layer of this merge, in layer order.
pub fn PlannedRule::steps(self : PlannedRule) -> ReadOnlyArray[LayerStep] {
  self.steps
}

///|
/// The kind of facts that this planned rule counts.
pub fn PlannedRule::counted(self : PlannedRule) -> CountedFacts {
  self.counted
}

///|
/// Canonical YAML flow form of a pack rule's selector, or `None` for a
/// non-pack rule.
pub fn PlannedRule::selector_text(self : PlannedRule) -> String? {
  self.selector_text
}

///|
/// Canonical YAML flow form of a pack rule's check, or a human-readable
/// description of the check kind for non-pack rules.
pub fn PlannedRule::check_text(self : PlannedRule) -> String {
  self.check_text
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
  rule : @knowledge.Rule
  pack_rule : (PackRule, PackOrigin)?
  is_rego : Bool
  rego_bundle_scope : @okf.BundleLabel?
  description : String?
  default_severity : @knowledge.Severity
  mut severity : @knowledge.Severity
  mut severity_layer : LayerOrigin?
  default_weight : @knowledge.Points
  mut root_weight : @knowledge.Points
  mut weight : @knowledge.Points
  mut weight_layer : LayerOrigin?
  source : String
  defined_in : LayerOrigin
  mut overridable : Bool
  mut trusts_lower_facts : Bool
  replaces : @knowledge.RuleName?
  mut replaced_by : @knowledge.RuleName?
  mut disabled_by : LayerOrigin?
  step_changes : Array[Array[StepChange]]
  selector_text : String?
  check_text : String
}

///|
fn Draft::active(self : Draft) -> Bool {
  self.replaced_by is None && self.disabled_by is None
}

///|
/// Mutable state for one of the four built-in merge rules during a merge.
/// Merge rules never carry a weight above zero, are never overridable by lower
/// layers, and never trust lower document facts.
priv struct MergeRuleDraft {
  name : @knowledge.RuleName
  description : String?
  default_severity : @knowledge.Severity
  mut severity : @knowledge.Severity
  mut severity_layer : LayerOrigin?
  mut replaced_by : @knowledge.RuleName?
  mut disabled_by : LayerOrigin?
  step_changes : Array[Array[StepChange]]
}

///|
fn MergeRuleDraft::active(self : MergeRuleDraft) -> Bool {
  self.replaced_by is None && self.disabled_by is None
}

///|
fn build_layer_steps(
  layer_origins : Array[LayerOrigin],
  step_changes : Array[Array[StepChange]],
) -> ReadOnlyArray[LayerStep] {
  let out : Array[LayerStep] = Array::makei(layer_origins.length(), i => {
    layer: layer_origins[i],
    changes: ReadOnlyArray::from_array(step_changes[i]),
  })
  ReadOnlyArray::from_array(out)
}

///|
fn MergeRuleDraft::to_planned_rule(
  self : MergeRuleDraft,
  layer_origins : Array[LayerOrigin],
) -> PlannedRule {
  let counted : CountedFacts = if self.name == rule_rego_classifier_failed() {
    ClassifierProblems
  } else {
    MergeDecisions
  }
  {
    name: self.name,
    description: self.description,
    default_severity: self.default_severity,
    severity: self.severity,
    severity_layer: self.severity_layer,
    default_weight: @knowledge.Points::zero(),
    weight: @knowledge.Points::zero(),
    weight_layer: None,
    source: "merge",
    defined_in: PolicyRoot,
    overridable: false,
    trusts_lower_facts: false,
    replaces: None,
    replaced_by: self.replaced_by,
    disabled_by: self.disabled_by,
    scope_history: [],
    steps: build_layer_steps(layer_origins, self.step_changes),
    counted,
    selector_text: None,
    check_text: "Check in the code of merge",
  }
}

///|
/// A replacement whose target rule was not yet defined when the asking rule
/// was added; resolved to `TargetLater` if a later rule defines that name,
/// otherwise stays `TargetAbsent`.
priv struct PendingReplacement {
  asker_idx : Int32
  asker_name : @knowledge.RuleName
  target_name : @knowledge.RuleName
  step_idx : Int32
  change_idx : Int32
  source : ChangeSource
}

///|
/// A policy-root `overridable` or `trust_lower_facts` entry whose named rule
/// has not yet been defined; resolved if a lower layer defines the rule, or
/// reported as `UnknownRule` at the end of the merge.
priv struct PendingRootFlag {
  rule : @knowledge.RuleName
  source : ChangeSource
  mut resolved : Bool
}

///|
/// An active rule entry stored inside `RulePlan` so validation and selection
/// recording share the same view lookup and trust-filtered vocabulary.
priv struct ActiveEntry {
  rule : @knowledge.Rule
  pack_rule : (PackRule, PackOrigin)?
  is_rego : Bool
  rego_bundle_scope : @okf.BundleLabel?
  severity : @knowledge.Severity
  weight : @knowledge.Points
  defined_in : LayerOrigin
  trusts_lower_facts : Bool
  vocabulary : @knowledge.Vocabulary
}

///|
/// The rules that a plan runs, the profiles that give vocabulary and other
/// definitions, and the findings of the merge.
struct RulePlan {
  selection_root : @okf.StoreDir?
  rules : ReadOnlyArray[PlannedRule]
  /// The rules of the merge itself, in merge order, with their steps.
  merge_rules : ReadOnlyArray[PlannedRule]
  /// Typed merge problems that have no planned rule to own a step.
  problems : ReadOnlyArray[MergeProblem]
  /// Active rule entries with effective severity, weight, and trusted vocabulary.
  active_entries : ReadOnlyArray[ActiveEntry]
  profiles : ReadOnlyArray[&@knowledge.Profile]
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
  passed_severities : ReadOnlyArray[(@knowledge.RuleName, @knowledge.Severity)]
  passed_disabled : ReadOnlyArray[@knowledge.RuleName]
  /// The merge findings, by rule name.
  issues : ReadOnlyArray[(@knowledge.RuleName, @knowledge.Issue)]
  /// Known setting file origin for each entry in `issues` (1-to-1 with `issues`).
  issue_files : ReadOnlyArray[String?]
  /// Policy-root rule packs or standalone Rego policies that did not load.
  failed_root_sources : ReadOnlyArray[PlanProblem]
  /// Configuration files that could not be read or parsed.
  config_problems : ReadOnlyArray[PlanProblem]
  /// The extensions that the plan uses, in the order of the names, with the
  /// answer of the source for each pair of a name and a rule layer.
  extensions : ReadOnlyArray[PlannedExtension]
  /// The bundles for whose documents the plan calls an extension, or `None`
  /// for each document.
  scope : ReadOnlyArray[@okf.BundleLabel]?
  /// The stops of the call ports of an earlier rule plan that this plan
  /// replaces, from `RulePlan::with_stops_of`. A pair of an extension and a
  /// rule layer is in the list one time.
  earlier_stops : ReadOnlyArray[(ExtensionUse, @extension.StopReason)]
  /// The budget of Rego steps that the Rego rule checks and the Rego
  /// classifiers of the plan share (RUN-4 of the change
  /// `run-extensions-in-rule-tests`). Only the fixture plan of a test case
  /// has one: PackTest::run sets it, and RulePlan::merge does not.
  step_budget : PackStepBudget?
}

///|
/// The result of validating knowledge with a rule plan: the validation report
/// and the selections recorded for each scoring rule on each document.
struct PlanValidation {
  report : @knowledge.Report
  doc_selections : Map[@okf.DocKey, ReadOnlyArray[@knowledge.RuleSelection]]
  stray_selections : Map[
    @okf.StorePath,
    ReadOnlyArray[@knowledge.RuleSelection],
  ]
}

///|
/// The sorted validation report of the run.
pub fn PlanValidation::report(self : PlanValidation) -> @knowledge.Report {
  self.report
}

///|
/// The recorded selections of every scoring rule for the given bundle document.
pub fn PlanValidation::selections_for(
  self : PlanValidation,
  key : @okf.DocKey,
) -> ReadOnlyArray[@knowledge.RuleSelection] {
  self.doc_selections.get(key).unwrap_or([])
}

///|
/// The recorded selections of every scoring rule for a stray document outside
/// any bundle.
pub fn PlanValidation::selections_for_stray(
  self : PlanValidation,
  path : @okf.StorePath,
) -> ReadOnlyArray[@knowledge.RuleSelection] {
  self.stray_selections.get(path).unwrap_or([])
}

///|
fn builtin_name(text : String) -> @knowledge.RuleName {
  @knowledge.RuleName::RuleName(text) catch {
    _ => panic()
  }
}

///|
/// The rule that reports a change that a layer may not make.
pub fn rule_override_refused() -> @knowledge.RuleName {
  builtin_name("rule-override-refused")
}

///|
/// The rule that reports a rule that a layer turned off.
pub fn rule_disabled() -> @knowledge.RuleName {
  builtin_name("rule-disabled")
}

///|
/// The rule that reports a Rego classifier that failed to run.
pub fn rule_rego_classifier_failed() -> @knowledge.RuleName {
  builtin_name("rego-classifier-failed")
}

///|
/// The rules of the merge itself. Only the policy root can change them.
fn policy_rules() -> Array[(@knowledge.RuleName, @knowledge.Severity)] {
  [
    (rule_override_refused(), Warning),
    (rule_disabled(), Info),
    (rule_pack_invalid(), Error),
    (rule_rego_classifier_failed(), Error),
    (rule_extension_unavailable(), Error),
    // The last rule of the last rule set: it asks each call port after each
    // other rule of the plan ran.
    (rule_extension_stopped(), Error),
  ]
}

///|
/// True when `name` is one of the rules of the merge itself
/// (`rule-override-refused`, `rule-disabled`, `rule-pack-invalid`,
/// `rego-classifier-failed`, `extension-unavailable`, or `extension-stopped`).
/// Such rules never become scoring rules, never take points, and never create
/// rule problems from their findings.
pub fn is_merge_rule(name : @knowledge.RuleName) -> Bool {
  name == rule_override_refused() ||
  name == rule_disabled() ||
  name == rule_pack_invalid() ||
  name == rule_rego_classifier_failed() ||
  name == rule_extension_unavailable() ||
  name == rule_extension_stopped()
}

///|
fn is_policy_rule(name : @knowledge.RuleName) -> Bool {
  is_merge_rule(name)
}

///|
/// 0 for the most severe.
fn rank(s : @knowledge.Severity) -> Int32 {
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
  inner : &@knowledge.Profile
}

///|
impl @knowledge.Profile for DefinitionsOnly with fn name(self) {
  self.inner.name()
}

///|
impl @knowledge.Profile for DefinitionsOnly with fn vocabulary(self) {
  self.inner.vocabulary()
}

///|
impl @knowledge.Profile for DefinitionsOnly with fn bundle_keys(self) {
  self.inner.bundle_keys()
}

///|
impl @knowledge.Profile for DefinitionsOnly with fn treats_as_asset(self, path) {
  self.inner.treats_as_asset(path)
}

///|
impl @knowledge.Profile for DefinitionsOnly with fn derive_metadata(self, doc) {
  self.inner.derive_metadata(doc)
}

///|
impl @knowledge.Profile for DefinitionsOnly with fn registers(self) {
  self.inner.registers()
}

///|
impl @knowledge.Profile for DefinitionsOnly with fn reference_fields(self) {
  self.inner.reference_fields()
}

///|
impl @knowledge.Profile for DefinitionsOnly with fn templates(self) {
  self.inner.templates()
}

///|
impl @knowledge.Profile for DefinitionsOnly with fn rule_sets(self) {
  self.inner.rule_sets() |> ignore
  []
}

///|
impl @knowledge.Profile for DefinitionsOnly with fn options(self) {
  self.inner.options()
}

///|
impl @knowledge.Profile for DefinitionsOnly with fn relations(self, bundle, doc) {
  self.inner.relations(bundle, doc)
}

///|
impl @knowledge.Profile for DefinitionsOnly with fn severities(self) {
  self.inner.severities() |> ignore
  []
}

///|
fn merge_rule_description(name : @knowledge.RuleName) -> String? {
  if name == rule_override_refused() {
    Some("Reports a change that a layer is not permitted to make.")
  } else if name == rule_disabled() {
    Some("Reports a rule that a layer turned off.")
  } else if name == rule_pack_invalid() {
    Some("Reports a rule pack or policy file that is not valid.")
  } else if name == rule_rego_classifier_failed() {
    Some("Reports a Rego classifier that failed to run.")
  } else if name == rule_extension_unavailable() {
    Some("Reports an extension that the rules use and that is unavailable.")
  } else if name == rule_extension_stopped() {
    Some("Reports an extension that its host stopped.")
  } else {
    None
  }
}

///|
fn normalize_setting_key(key : String) -> String {
  for
    section in [
      "kb.severity", "kb.weight", "kb.disable", "kb.overridable", "kb.trust_lower_facts",
      "x-mission-control.severity", "x-mission-control.weight", "x-mission-control.disable",
    ] {
    if key == section || key.has_prefix(section + ".") {
      return section
    }
  }
  key
}

///|
fn setting_origin_to_change_source(origin : SettingOrigin) -> ChangeSource {
  match origin {
    Setting(file~, key~) =>
      ChangeSource::Setting(file~, key=normalize_setting_key(key))
    CommandLineOption(option~) => ChangeSource::CommandLineOption(option~)
  }
}

///|
fn lookup_provenance(
  provenance : ReadOnlyArray[(String, SettingOrigin)],
  section : String,
  rule : @knowledge.RuleName,
) -> SettingOrigin? {
  let rule_str = rule.to_string()
  let candidates = [
    "kb.\{section}.\{rule_str}",
    "x-mission-control.\{section}.\{rule_str}",
    "kb.\{section}",
    "x-mission-control.\{section}",
  ]
  for key in candidates {
    if provenance.iter().find_first(p => p.0 == key) is Some(found) {
      return Some(found.1)
    }
  }
  None
}

///|
fn change_source_for(
  origin : LayerOrigin,
  provenance : ReadOnlyArray[(String, SettingOrigin)],
  section : String,
  rule : @knowledge.RuleName,
) -> ChangeSource {
  match lookup_provenance(provenance, section, rule) {
    Some(found) => setting_origin_to_change_source(found)
    None =>
      match origin {
        PolicyRoot => Setting(file="mission-control.toml", key="kb.\{section}")
        BundleLayer(label) =>
          Setting(file="\{label}:/index.md", key="x-mission-control.\{section}")
        CommandLine => {
          let option = match section {
            "severity" => "--severity"
            "weight" => "--weight"
            "disable" => "--skip"
            _ => "--\{section}"
          }
          CommandLineOption(option~)
        }
      }
  }
}

///|
fn setting_file_of(source : ChangeSource) -> String? {
  match source {
    Setting(file~, ..) => Some(file)
    CommandLineOption(_) | RuleDefinition(_) | Default(_) => None
  }
}

///|
/// The state of a merge.
priv struct Merge {
  layer_count : Int32
  drafts : Array[Draft]
  merge_drafts : Array[MergeRuleDraft]
  profiles : Array[&@knowledge.Profile]
  /// Vocabulary sources tagged with their trust origin (`BuiltIn` for product
  /// profiles; `layer.fact_origin()` for rule packs and standalone Rego).
  vocab_sources : Array[(&@knowledge.Profile, @view.FactOrigin)]
  classifiers : Array[PlannedClassifier]
  pending_root_overridable : Array[PendingRootFlag]
  pending_root_trust_lower_facts : Array[PendingRootFlag]
  pending_replacements : Array[PendingReplacement]
  replaced_policy_rules : Array[@knowledge.RuleName]
  passed_severities : Array[(@knowledge.RuleName, @knowledge.Severity)]
  passed_disabled : Array[@knowledge.RuleName]
  issues : Array[(@knowledge.RuleName, @knowledge.Issue)]
  issue_files : Array[String?]
  problems : Array[MergeProblem]
  failed_root_sources : Array[PlanProblem]
  mut source_slots : Int32
  mut total_rego_classifiers : Int32
  mut total_extension_classifiers : Int32
  mut total_extension_checks : Int32
  /// The uses of the classifier rules of the rule packs that the merge
  /// admitted and of the active rules with an extension check, each one time.
  admitted_uses : Array[ExtensionUse]
  /// The uses of the rule packs that the merge refused, and of the rules with
  /// an extension check that are not active.
  refused_uses : Array[ExtensionUse]
}

///|
fn Merge::find(self : Merge, name : @knowledge.RuleName) -> Draft? {
  self.drafts.iter().find_first(d => d.rule.name() == name)
}

///|
fn Merge::find_merge_rule(
  self : Merge,
  name : @knowledge.RuleName,
) -> MergeRuleDraft? {
  self.merge_drafts.iter().find_first(d => d.name == name)
}

///|
fn Merge::push_issue(
  self : Merge,
  rule : @knowledge.RuleName,
  issue : @knowledge.Issue,
  file~ : String? = None,
) -> Unit {
  self.issues.push((rule, issue))
  self.issue_files.push(file)
}

///|
fn Merge::refuse(
  self : Merge,
  message : String,
  file~ : String? = None,
) -> Unit {
  self.push_issue(
    rule_override_refused(),
    @knowledge.Issue::config(message),
    file~,
  )
}

///|
fn Merge::resolve_pending_replacements(self : Merge) -> Unit {
  let remaining : Array[PendingReplacement] = []
  for pending in self.pending_replacements {
    match self.find(pending.target_name) {
      Some(target) => {
        let asker = self.drafts[pending.asker_idx]
        asker.step_changes[pending.step_idx][pending.change_idx] = {
          change: Replaces(pending.target_name),
          source: pending.source,
          result: NotApplied(TargetLater),
        }
        target.step_changes[pending.step_idx].push({
          change: ReplacedBy(pending.asker_name),
          source: pending.source,
          result: NotApplied(TargetLater),
        })
      }
      None => remaining.push(pending)
    }
  }
  self.pending_replacements.clear()
  for p in remaining {
    self.pending_replacements.push(p)
  }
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
  rule : @knowledge.Rule,
  layer : LayerOrigin,
  step_idx : Int32,
  source : String,
  selector_text~ : String? = None,
  check_text~ : String,
  pack_rule~ : (PackRule, PackOrigin)? = None,
  is_rego~ : Bool = false,
  rego_bundle_scope~ : @okf.BundleLabel? = None,
  default_severity~ : @knowledge.Severity = rule.severity(),
  default_weight~ : @knowledge.Points = rule.weight(),
  description~ : String? = None,
  overridable~ : Bool = false,
  overridable_default~ : Bool = false,
  trust_lower_facts~ : Bool = false,
  replaces~ : @knowledge.RuleName? = None,
  pack~ : String? = None,
) -> Unit {
  let name = rule.name()
  if is_policy_rule(name) {
    self.problems.push(DuplicateDefinition(rule=name, source~, layer~))
    self.refuse(
      "\{layer.describe()} cannot define `\{name}` in \{source}: `\{name}` is a built-in policy rule",
    )
    return
  }
  if self.find(name) is Some(existing) {
    self.problems.push(DuplicateDefinition(rule=name, source~, layer~))
    self.refuse(
      "\{layer.describe()} defines the rule `\{name}` again in \{source}; \{existing.source} already defines it. Use `replaces` to replace a rule.",
    )
    return
  }
  let step_changes : Array[Array[StepChange]] = Array::makei(self.layer_count, _ => {
    []
  })
  let mut is_overridable = overridable
  if overridable {
    let mark_source : ChangeSource = if overridable_default {
      Default(source~)
    } else {
      RuleDefinition(source~)
    }
    step_changes[step_idx].push({
      change: MarkOverridable,
      source: mark_source,
      result: Applied,
    })
  }
  for pending in self.pending_root_overridable {
    if pending.rule == name {
      is_overridable = true
      pending.resolved = true
      step_changes[0].push({
        change: MarkOverridable,
        source: pending.source,
        result: Applied,
      })
    }
  }
  let mut is_trust_lower = trust_lower_facts
  if trust_lower_facts {
    step_changes[step_idx].push({
      change: PermitLowerFacts,
      source: RuleDefinition(source~),
      result: Applied,
    })
  }
  for pending in self.pending_root_trust_lower_facts {
    if pending.rule == name {
      is_trust_lower = true
      pending.resolved = true
      step_changes[0].push({
        change: PermitLowerFacts,
        source: pending.source,
        result: Applied,
      })
    }
  }
  let asker_idx = self.drafts.length()
  let mut effective_replaces : @knowledge.RuleName? = None
  if replaces is Some(old) {
    let rep_source : ChangeSource = RuleDefinition(source~)
    if old == name {
      let message = "the rule `\{name}` replaces `\{old}`, but no active rule earlier in the merge order has that name"
      let issue = match pack {
        Some(path) => @knowledge.Issue::pack(path, message)
        None => @knowledge.Issue::config(message)
      }
      self.push_issue(rule_pack_invalid(), issue)
      step_changes[step_idx].push({
        change: Replaces(old),
        source: rep_source,
        result: NotApplied(TargetIsSelf),
      })
    } else if is_policy_rule(old) {
      match self.find_merge_rule(old) {
        Some(md) =>
          if !md.active() {
            let message = "the rule `\{name}` replaces `\{old}`, but no active rule earlier in the merge order has that name"
            let issue = match pack {
              Some(path) => @knowledge.Issue::pack(path, message)
              None => @knowledge.Issue::config(message)
            }
            self.push_issue(rule_pack_invalid(), issue)
            step_changes[step_idx].push({
              change: Replaces(old),
              source: rep_source,
              result: NotApplied(TargetNotActive),
            })
            md.step_changes[step_idx].push({
              change: ReplacedBy(name),
              source: rep_source,
              result: NotApplied(TargetNotActive),
            })
          } else if layer is PolicyRoot {
            md.replaced_by = Some(name)
            self.replaced_policy_rules.push(old)
            if !self.passed_disabled.contains(old) {
              self.passed_disabled.push(old)
            }
            effective_replaces = Some(old)
            step_changes[step_idx].push({
              change: Replaces(old),
              source: rep_source,
              result: Applied,
            })
            md.step_changes[step_idx].push({
              change: ReplacedBy(name),
              source: rep_source,
              result: Applied,
            })
          } else {
            self.refuse(
              "\{layer.describe()} cannot replace `\{old}` with `\{name}`: only the configuration can replace a policy rule",
            )
            step_changes[step_idx].push({
              change: Replaces(old),
              source: rep_source,
              result: Refused(RuleOfTheMerge),
            })
            md.step_changes[step_idx].push({
              change: ReplacedBy(name),
              source: rep_source,
              result: Refused(RuleOfTheMerge),
            })
          }
        None => ()
      }
    } else {
      match self.find(old) {
        Some(target) =>
          if target.active() {
            let permitted = layer is PolicyRoot ||
              target.overridable ||
              target.defined_in == layer
            if permitted {
              target.replaced_by = Some(name)
              effective_replaces = Some(old)
              step_changes[step_idx].push({
                change: Replaces(old),
                source: rep_source,
                result: Applied,
              })
              target.step_changes[step_idx].push({
                change: ReplacedBy(name),
                source: rep_source,
                result: Applied,
              })
            } else {
              self.refuse(
                "\{layer.describe()} cannot replace `\{old}` with `\{name}`: the configuration does not mark `\{old}` as overridable",
              )
              step_changes[step_idx].push({
                change: Replaces(old),
                source: rep_source,
                result: Refused(NotOverridable),
              })
              target.step_changes[step_idx].push({
                change: ReplacedBy(name),
                source: rep_source,
                result: Refused(NotOverridable),
              })
            }
          } else {
            let message = "the rule `\{name}` replaces `\{old}`, but no active rule earlier in the merge order has that name"
            let issue = match pack {
              Some(path) => @knowledge.Issue::pack(path, message)
              None => @knowledge.Issue::config(message)
            }
            self.push_issue(rule_pack_invalid(), issue)
            step_changes[step_idx].push({
              change: Replaces(old),
              source: rep_source,
              result: NotApplied(TargetNotActive),
            })
            target.step_changes[step_idx].push({
              change: ReplacedBy(name),
              source: rep_source,
              result: NotApplied(TargetNotActive),
            })
          }
        None => {
          let message = "the rule `\{name}` replaces `\{old}`, but no active rule earlier in the merge order has that name"
          let issue = match pack {
            Some(path) => @knowledge.Issue::pack(path, message)
            None => @knowledge.Issue::config(message)
          }
          self.push_issue(rule_pack_invalid(), issue)
          let change_idx = step_changes[step_idx].length()
          step_changes[step_idx].push({
            change: Replaces(old),
            source: rep_source,
            result: NotApplied(TargetAbsent),
          })
          self.pending_replacements.push({
            asker_idx,
            asker_name: name,
            target_name: old,
            step_idx,
            change_idx,
            source: rep_source,
          })
        }
      }
    }
  }
  let initial_weight = match layer {
    PolicyRoot =>
      if is_policy_rule(name) {
        @knowledge.Points::zero()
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
        step_changes[step_idx].push({
          change: SetWeight(default_weight),
          source: RuleDefinition(source~),
          result: Refused(NoWeightAtRoot),
        })
      }
      @knowledge.Points::zero()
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
    overridable: is_overridable,
    trusts_lower_facts: is_trust_lower,
    replaces: effective_replaces,
    replaced_by: None,
    disabled_by: None,
    step_changes,
    selector_text,
    check_text,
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
  let prof : &@knowledge.Profile = ({ origin, error: err, } : InvalidPackProfile)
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
/// admitted (and updates `total_rego_classifiers`,
/// `total_extension_classifiers` and `total_extension_checks`).
fn Merge::admit_loaded_source(
  self : Merge,
  origin : PackOrigin,
  layer : LayerOrigin,
  slot_index : Int32,
  source_bytes : Int64,
  classifier_count : Int32,
  extension_classifier_count~ : Int32 = 0,
  extension_check_count~ : Int32 = 0,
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
  // A source has at most 262144 bytes, so the sum is far below the range of
  // the type.
  let projected_extensions = self.total_extension_classifiers +
    extension_classifier_count
  if projected_extensions > admission_max_extension_classifiers {
    self.record_admission_refusal(
      origin,
      layer,
      TooManyExtensionClassifiers(
        count=projected_extensions,
        limit=admission_max_extension_classifiers,
      ),
    )
    return false
  }
  let projected_checks = self.total_extension_checks + extension_check_count
  if projected_checks > admission_max_extension_checks {
    self.record_admission_refusal(
      origin,
      layer,
      TooManyExtensionChecks(
        count=projected_checks,
        limit=admission_max_extension_checks,
      ),
    )
    return false
  }
  self.total_rego_classifiers += classifier_count
  self.total_extension_classifiers = projected_extensions
  self.total_extension_checks = projected_checks
  true
}

///|
/// Records the use of an extension for each rule with an extension check: an
/// active rule is a use of its extension in the rule layer of its rule pack,
/// and a rule that a layer turned off or replaced is not.
fn Merge::record_check_uses(self : Merge) -> Unit {
  for draft in self.drafts {
    guard draft.pack_rule is Some((rule, _)) &&
      rule.extension_name() is Some(name) else {
      continue
    }
    let use_ = ExtensionUse(name, draft.defined_in)
    let uses = if draft.active() {
      self.admitted_uses
    } else {
      self.refused_uses
    }
    if !uses.contains(use_) {
      uses.push(use_)
    }
  }
}

///|
/// Adds the rules and classifiers of each source of a layer.
fn Merge::add_sources(
  self : Merge,
  sources : ReadOnlyArray[RuleSource],
  layer : LayerOrigin,
  step_idx : Int32,
) -> Unit {
  let bundle_scope : @okf.BundleLabel? = match layer {
    BundleLayer(label) => Some(label)
    PolicyRoot | CommandLine => None
  }
  for source in sources {
    match source {
      ProfileSource(profile) => {
        let defs : &@knowledge.Profile = ({ inner: profile, } : DefinitionsOnly)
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
        let prof_name = profile.name()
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
              step_idx,
              prof_name,
              selector_text=None,
              check_text="Check in the code of the profile \{prof_name}",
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
            extension_classifier_count=pack.extension_classifier_count(),
            extension_check_count=pack.extension_check_count(),
          ) {
          for name in pack.extension_names() {
            self.refused_uses.push(ExtensionUse(name, layer))
          }
          continue
        }
        // A classifier rule always runs, so it is a use of its extension. A
        // rule with an extension check is a use only when it is active after
        // the merge (`Merge::record_check_uses`).
        for name in pack.classifier_extension_names() {
          let use_ = ExtensionUse(name, layer)
          if !self.admitted_uses.contains(use_) {
            self.admitted_uses.push(use_)
          }
        }
        let defs : &@knowledge.Profile = (
          { inner: pack.profile(), } : DefinitionsOnly)
        self.profiles.push(defs)
        let fact_origin = layer.fact_origin()
        self.vocab_sources.push((defs, fact_origin))
        for cr in pack.classifiers {
          self.classifiers.push(PackClassifierRule(cr, layer, bundle_scope))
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
            step_idx,
            pack.origin.to_string(),
            selector_text=Some(selector_flow_text(rule.selector)),
            check_text=check_flow_text(rule.check),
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
        let defs : &@knowledge.Profile = (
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
            step_idx,
            policy.origin.to_string(),
            selector_text=None,
            check_text=rego_policy_check_text(policy, rule),
            is_rego=true,
            rego_bundle_scope=bundle_scope,
            default_weight=@knowledge.Points::zero(),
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
fn Merge::apply_layer(self : Merge, layer : Layer, step_idx : Int32) -> Unit {
  let who = layer.origin.describe()
  for pair in layer.severities {
    let (name, severity) = pair
    let src = change_source_for(
      layer.origin,
      layer.provenance,
      "severity",
      name,
    )
    let file = setting_file_of(src)
    if is_policy_rule(name) {
      if self.find_merge_rule(name) is Some(md) {
        md.step_changes[step_idx].push({
          change: SetSeverity(severity),
          source: src,
          result: Refused(RuleOfTheMerge),
        })
      }
      self.refuse(
        "\{who} cannot change `\{name}`; only the configuration can",
        file~,
      )
      continue
    }
    match self.find(name) {
      None => {
        self.problems.push(
          UnknownRule(rule=name, source=src, layer=layer.origin),
        )
        self.refuse(
          "\{who} changes `\{name}`, but no active rule has that name",
          file~,
        )
      }
      Some(draft) =>
        if !draft.active() {
          draft.step_changes[step_idx].push({
            change: SetSeverity(severity),
            source: src,
            result: NotApplied(RuleNotActive),
          })
          self.refuse(
            "\{who} changes `\{name}`, but no active rule has that name",
            file~,
          )
        } else if rank(severity) <= rank(draft.severity) || draft.overridable {
          draft.severity = severity
          draft.severity_layer = Some(layer.origin)
          draft.step_changes[step_idx].push({
            change: SetSeverity(severity),
            source: src,
            result: Applied,
          })
        } else {
          draft.step_changes[step_idx].push({
            change: SetSeverity(severity),
            source: src,
            result: Refused(NotOverridable),
          })
          self.refuse(
            "\{who} cannot lower `\{name}` from \{draft.severity.to_string()} to \{severity.to_string()}: the configuration does not mark it as overridable",
            file~,
          )
        }
    }
  }
  for pair in layer.weights {
    let (name, weight) = pair
    let src = change_source_for(layer.origin, layer.provenance, "weight", name)
    let file = setting_file_of(src)
    if is_policy_rule(name) {
      if self.find_merge_rule(name) is Some(md) {
        md.step_changes[step_idx].push({
          change: SetWeight(weight),
          source: src,
          result: Refused(MergeRuleTakesNoPoints),
        })
      }
      self.refuse(
        "\{who} cannot change `\{name}`; only the configuration can",
        file~,
      )
      continue
    }
    match self.find(name) {
      None => {
        self.problems.push(
          UnknownRule(rule=name, source=src, layer=layer.origin),
        )
        self.refuse(
          "\{who} sets the weight of `\{name}`, but no active rule has that name",
          file~,
        )
      }
      Some(draft) =>
        if !draft.active() {
          draft.step_changes[step_idx].push({
            change: SetWeight(weight),
            source: src,
            result: NotApplied(RuleNotActive),
          })
          self.refuse(
            "\{who} sets the weight of `\{name}`, but no active rule has that name",
            file~,
          )
        } else if draft.root_weight.is_zero() {
          draft.step_changes[step_idx].push({
            change: SetWeight(weight),
            source: src,
            result: Refused(NoWeightAtRoot),
          })
          if weight.is_positive() {
            self.refuse(
              "\{who} cannot give `\{name}` a weight of \{weight}: the configuration gives it weight 0",
              file~,
            )
          }
        } else if weight >= draft.weight || draft.overridable {
          draft.weight = weight
          draft.weight_layer = Some(layer.origin)
          draft.step_changes[step_idx].push({
            change: SetWeight(weight),
            source: src,
            result: Applied,
          })
        } else {
          draft.step_changes[step_idx].push({
            change: SetWeight(weight),
            source: src,
            result: Refused(NotOverridable),
          })
          self.refuse(
            "\{who} cannot lower the weight of `\{name}` from \{draft.weight} to \{weight}: the configuration does not mark it as overridable",
            file~,
          )
        }
    }
  }
  for name in layer.disabled {
    let src = change_source_for(layer.origin, layer.provenance, "disable", name)
    let file = setting_file_of(src)
    if is_policy_rule(name) {
      if self.find_merge_rule(name) is Some(md) {
        md.step_changes[step_idx].push({
          change: TurnOff,
          source: src,
          result: Refused(RuleOfTheMerge),
        })
      }
      self.refuse(
        "\{who} cannot turn off `\{name}`; only the configuration can",
        file~,
      )
      continue
    }
    match self.find(name) {
      None => {
        self.problems.push(
          UnknownRule(rule=name, source=src, layer=layer.origin),
        )
        self.refuse(
          "\{who} turns off `\{name}`, but no active rule has that name",
          file~,
        )
      }
      Some(draft) =>
        if !draft.active() {
          draft.step_changes[step_idx].push({
            change: TurnOff,
            source: src,
            result: NotApplied(RuleNotActive),
          })
          self.refuse(
            "\{who} turns off `\{name}`, but no active rule has that name",
            file~,
          )
        } else if draft.overridable {
          draft.disabled_by = Some(layer.origin)
          draft.step_changes[step_idx].push({
            change: TurnOff,
            source: src,
            result: Applied,
          })
          self.push_issue(
            rule_disabled(),
            @knowledge.Issue::config("\{who} turns off `\{name}`"),
            file~,
          )
        } else {
          draft.step_changes[step_idx].push({
            change: TurnOff,
            source: src,
            result: Refused(NotOverridable),
          })
          self.refuse(
            "\{who} cannot turn off `\{name}`: the configuration does not mark it as overridable",
            file~,
          )
        }
    }
  }
}

///|
/// Builds the trust-filtered vocabulary for one rule (RULE-2).
fn vocabulary_for_rule(
  vocab_sources : Array[(&@knowledge.Profile, @view.FactOrigin)],
  defined_in : LayerOrigin,
  trusts_lower_facts : Bool,
) -> @knowledge.Vocabulary {
  let rule_origin = defined_in.fact_origin()
  let trusted : Array[&@knowledge.Profile] = []
  for pair in vocab_sources {
    let (profile, origin) = pair
    if trusts_lower_facts || rule_origin.trusts(origin) {
      trusted.push(profile)
    }
  }
  @knowledge.Vocabulary::of_profiles(trusted[:])
}

///|
/// Merges rule layers from the policy root to the most specific layer.
/// `builtin` are the rule sets that always run, such as OKF conformance and
/// the advisory rules; they are overridable. The same input always gives the
/// same plan.
///
/// `extension_uses` are the pairs of an extension and a rule layer that the
/// caller found in the rule sources. The merge asks `extensions` one time for
/// each pair. A plan with a `scope` calls an extension only for a document of
/// a bundle of the scope.
pub fn RulePlan::merge(
  builtin : ArrayView[@knowledge.RuleSet],
  root : PolicyLayer,
  layers : ArrayView[Layer],
  registry~ : @view.ProviderRegistry = @markdown.default_registry(),
  caller_facts~ : (@okf.Bundle, @okf.Document) -> ReadOnlyArray[
    (@view.Fact, @view.FactOrigin),
  ] = (_, _) => [],
  limits~ : RegoClassifierLimits = RegoClassifierLimits::default(),
  extensions~ : ExtensionSource = ExtensionSource::none(),
  extension_uses~ : ArrayView[ExtensionUse] = [],
  scope? : ArrayView[@okf.BundleLabel],
  selection_root? : @okf.StoreDir,
) -> RulePlan {
  let layer_origins : Array[LayerOrigin] = [PolicyRoot]
  for layer in layers {
    layer_origins.push(layer.origin)
  }
  let layer_count = layer_origins.length()
  let merge_drafts : Array[MergeRuleDraft] = policy_rules().map(pair => {
    let (name, sev) = pair
    {
      name,
      description: merge_rule_description(name),
      default_severity: sev,
      severity: sev,
      severity_layer: None,
      replaced_by: None,
      disabled_by: None,
      step_changes: Array::makei(layer_count, _ => []),
    }
  })
  let m : Merge = {
    layer_count,
    drafts: [],
    merge_drafts,
    profiles: [],
    vocab_sources: [],
    classifiers: [],
    pending_root_overridable: [],
    pending_root_trust_lower_facts: [],
    pending_replacements: [],
    replaced_policy_rules: [],
    passed_severities: [],
    passed_disabled: [],
    issues: [],
    issue_files: [],
    problems: [],
    failed_root_sources: [],
    source_slots: 0,
    total_rego_classifiers: 0,
    total_extension_classifiers: 0,
    total_extension_checks: 0,
    admitted_uses: [],
    refused_uses: [],
  }
  for set in builtin {
    let set_name = set.name()
    for rule in set.rules() {
      m.add(
        rule,
        PolicyRoot,
        0,
        set_name,
        selector_text=None,
        check_text="Check in the code of \{set_name}",
        default_weight=rule.weight(),
        overridable=true,
        overridable_default=true,
      )
    }
  }
  m.add_sources(root.sources, PolicyRoot, 0)
  m.resolve_pending_replacements()
  // Policy-root overridable marks and lower-facts permits.
  for rname in root.overridable {
    let src = change_source_for(
      PolicyRoot,
      root.provenance,
      "overridable",
      rname,
    )
    if is_policy_rule(rname) {
      if m.find_merge_rule(rname) is Some(md) {
        md.step_changes[0].push({
          change: MarkOverridable,
          source: src,
          result: Refused(RuleOfTheMerge),
        })
      }
    } else if m.find(rname) is Some(draft) {
      draft.overridable = true
      draft.step_changes[0].push({
        change: MarkOverridable,
        source: src,
        result: Applied,
      })
    } else {
      m.pending_root_overridable.push({
        rule: rname,
        source: src,
        resolved: false,
      })
    }
  }
  for rname in root.trust_lower_facts {
    let src = change_source_for(
      PolicyRoot,
      root.provenance,
      "trust_lower_facts",
      rname,
    )
    if is_policy_rule(rname) {
      if m.find_merge_rule(rname) is Some(md) {
        md.step_changes[0].push({
          change: PermitLowerFacts,
          source: src,
          result: Refused(RuleOfTheMerge),
        })
      }
    } else if m.find(rname) is Some(draft) {
      draft.trusts_lower_facts = true
      draft.step_changes[0].push({
        change: PermitLowerFacts,
        source: src,
        result: Applied,
      })
    } else {
      m.pending_root_trust_lower_facts.push({
        rule: rname,
        source: src,
        resolved: false,
      })
    }
  }
  // The policy root can change any rule.
  for pair in root.severities {
    let (rname, sev) = pair
    let src = change_source_for(PolicyRoot, root.provenance, "severity", rname)
    if is_policy_rule(rname) {
      if m.find_merge_rule(rname) is Some(md) {
        if md.active() {
          md.severity = sev
          md.severity_layer = Some(PolicyRoot)
          m.passed_severities.push(pair)
          md.step_changes[0].push({
            change: SetSeverity(sev),
            source: src,
            result: Applied,
          })
        } else {
          md.step_changes[0].push({
            change: SetSeverity(sev),
            source: src,
            result: NotApplied(RuleNotActive),
          })
        }
      }
    } else {
      match m.find(rname) {
        Some(draft) =>
          if draft.active() {
            draft.severity = sev
            draft.severity_layer = Some(PolicyRoot)
            draft.step_changes[0].push({
              change: SetSeverity(sev),
              source: src,
              result: Applied,
            })
          } else {
            draft.step_changes[0].push({
              change: SetSeverity(sev),
              source: src,
              result: NotApplied(RuleNotActive),
            })
          }
        None => {
          m.passed_severities.push(pair)
          m.problems.push(UnknownRule(rule=rname, source=src, layer=PolicyRoot))
        }
      }
    }
  }
  for pair in root.weights {
    let (rname, w) = pair
    let src = change_source_for(PolicyRoot, root.provenance, "weight", rname)
    if is_policy_rule(rname) {
      if m.find_merge_rule(rname) is Some(md) {
        md.step_changes[0].push({
          change: SetWeight(w),
          source: src,
          result: Refused(MergeRuleTakesNoPoints),
        })
      }
      continue
    }
    match m.find(rname) {
      Some(draft) =>
        if draft.active() {
          draft.weight = w
          draft.root_weight = w
          draft.weight_layer = Some(PolicyRoot)
          draft.step_changes[0].push({
            change: SetWeight(w),
            source: src,
            result: Applied,
          })
        } else {
          draft.step_changes[0].push({
            change: SetWeight(w),
            source: src,
            result: NotApplied(RuleNotActive),
          })
        }
      None =>
        m.problems.push(UnknownRule(rule=rname, source=src, layer=PolicyRoot))
    }
  }
  for name in root.disabled {
    let src = change_source_for(PolicyRoot, root.provenance, "disable", name)
    if is_policy_rule(name) {
      if m.find_merge_rule(name) is Some(md) {
        if md.active() {
          md.disabled_by = Some(PolicyRoot)
          if !m.passed_disabled.contains(name) {
            m.passed_disabled.push(name)
          }
          md.step_changes[0].push({
            change: TurnOff,
            source: src,
            result: Applied,
          })
        } else {
          md.step_changes[0].push({
            change: TurnOff,
            source: src,
            result: NotApplied(RuleNotActive),
          })
        }
      }
    } else {
      match m.find(name) {
        Some(draft) =>
          if draft.active() {
            draft.disabled_by = Some(PolicyRoot)
            draft.step_changes[0].push({
              change: TurnOff,
              source: src,
              result: Applied,
            })
          } else {
            draft.step_changes[0].push({
              change: TurnOff,
              source: src,
              result: NotApplied(RuleNotActive),
            })
          }
        None => {
          if !m.passed_disabled.contains(name) {
            m.passed_disabled.push(name)
          }
          m.problems.push(UnknownRule(rule=name, source=src, layer=PolicyRoot))
        }
      }
    }
  }
  for idx, layer in layers {
    let step_idx = idx + 1
    m.add_sources(layer.sources, layer.origin, step_idx)
    m.resolve_pending_replacements()
    m.apply_layer(layer, step_idx)
  }
  for pending in m.pending_root_overridable {
    if !pending.resolved {
      m.problems.push(
        UnknownRule(rule=pending.rule, source=pending.source, layer=PolicyRoot),
      )
    }
  }
  for pending in m.pending_root_trust_lower_facts {
    if !pending.resolved {
      m.problems.push(
        UnknownRule(rule=pending.rule, source=pending.source, layer=PolicyRoot),
      )
    }
  }
  let history : Map[@knowledge.RuleName, Array[ScopeDecision]] = Map([])
  for d in m.drafts {
    history[d.rule.name()] = []
  }
  let record_unknown_scope = (
    layer_origin : LayerOrigin,
    provenance : ReadOnlyArray[(String, SettingOrigin)],
    setting : ScopeSetting,
    rname : @knowledge.RuleName,
  ) => {
    let key = match setting.field {
      Targets(_) => "kb.scope." + rname.to_string() + ".targets"
      Exclude(_) => "kb.scope." + rname.to_string() + ".exclude"
      Shared => "kb.exclude"
    }
    let src : ChangeSource = match setting.origin {
      Some(file) => Setting(file~, key~)
      None => change_source_for(layer_origin, provenance, "scope", rname)
    }
    m.problems.push(UnknownRule(rule=rname, source=src, layer=layer_origin))
  }
  for setting in root.scopes {
    match setting.field {
      Shared =>
        for d in m.drafts {
          if history.get(d.rule.name()) is Some(decisions) {
            decisions.push({ setting, layer: PolicyRoot, outcome: Applied, })
          }
        }
      Targets(name) | Exclude(name) =>
        if is_policy_rule(name) {
          m.refuse(
            PolicyRoot.describe() +
            " cannot change the scope of merge rule " +
            name.to_string(),
            file=setting.origin,
          )
        } else if history.get(name) is Some(decisions) {
          decisions.push({ setting, layer: PolicyRoot, outcome: Applied, })
        } else {
          record_unknown_scope(PolicyRoot, root.provenance, setting, name)
        }
    }
  }
  for layer in layers {
    for setting in layer.scopes {
      match setting.field {
        Shared => {
          m.refuse(
            layer.origin.describe() + " cannot change shared exclusions",
            file=setting.origin,
          )
          for d in m.drafts {
            if history.get(d.rule.name()) is Some(decisions) {
              decisions.push({ setting, layer: layer.origin, outcome: Refused, })
            }
          }
        }
        Targets(name) | Exclude(name) =>
          if is_policy_rule(name) {
            m.refuse(
              layer.origin.describe() +
              " cannot change the scope of merge rule " +
              name.to_string(),
              file=setting.origin,
            )
          } else if m.find(name) is Some(d) {
            let is_bundle_stray = layer.origin is BundleLayer(_) &&
              name.to_string() == "stray-markdown"
            let refused = is_bundle_stray ||
              (!d.overridable && d.defined_in != layer.origin)
            if refused {
              m.refuse(
                layer.origin.describe() +
                " cannot change the scope of " +
                name.to_string(),
                file=setting.origin,
              )
            }
            if history.get(name) is Some(decisions) {
              decisions.push({
                setting,
                layer: layer.origin,
                outcome: if refused {
                  Refused
                } else {
                  Applied
                },
              })
            }
          } else {
            record_unknown_scope(layer.origin, layer.provenance, setting, name)
          }
      }
    }
  }
  m.record_check_uses()
  let classifiers = ReadOnlyArray::from_array(m.classifiers[:])
  let rules = m.drafts.map(d => {
    let counted : CountedFacts = if d.trusts_lower_facts {
      EachFact
    } else {
      TrustedBy(d.defined_in)
    }
    {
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
      scope_history: replacement_history(d.rule.name(), history, m.drafts),
      steps: build_layer_steps(layer_origins, d.step_changes),
      counted,
      selector_text: d.selector_text,
      check_text: d.check_text,
    }
  })
  let merge_rules = m.merge_drafts.map(md => md.to_planned_rule(layer_origins))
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
    merge_rules: ReadOnlyArray::from_array(merge_rules),
    problems: ReadOnlyArray::from_array(m.problems),
    active_entries: ReadOnlyArray::from_array(active_entries),
    profiles: ReadOnlyArray::from_array(m.profiles),
    classifiers,
    registry,
    limits,
    caller_facts,
    passed_severities: ReadOnlyArray::from_array(m.passed_severities),
    passed_disabled: ReadOnlyArray::from_array(m.passed_disabled),
    issues: ReadOnlyArray::from_array(m.issues),
    issue_files: ReadOnlyArray::from_array(m.issue_files),
    failed_root_sources: ReadOnlyArray::from_array(m.failed_root_sources),
    config_problems: [],
    extensions: plan_extensions(
      extensions,
      uses_of_plan(extension_uses, m.admitted_uses, m.refused_uses),
    ),
    selection_root,
    scope: scope.map(labels => ReadOnlyArray::from_array(labels)),
    earlier_stops: [],
    step_budget: None,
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
) -> @knowledge.DocumentViewOutcome {
  build_document_view(
    bundle,
    doc,
    self.classifiers[:],
    self.registry,
    self.caller_facts,
    limits=limits.unwrap_or(self.limits),
    step_budget?=self.step_budget,
    plan=self,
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
      PackClassifierRule(rule, layer, scope) => {
        let applies = match (scope, bundle) {
          (None, _) => true
          (Some(lbl), Some(b)) => b.label() == lbl
          (Some(_), None) => false
        }
        if applies {
          let extension_call : ExtensionCall = {
            plan: self,
            layer,
            bundle: bundle.map(b => b.label()),
          }
          out.push(
            (
              without_classifier_problems(
                rule.to_classifier_with_step_budget(
                  bundle?,
                  doc?,
                  view_budget~,
                  extension_call~,
                ),
              ),
              layer.fact_origin(),
            ),
          )
        }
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
/// True when `self` has any Rego classifier (from a pack or standalone
/// policy), extension classifier or built-in profile classifier scoped to
/// `bundle`: a classifier that can fail, so validation makes the view of each
/// document of the bundle and reports each fact `classifier-problem`.
fn RulePlan::has_rego_or_profile_classifier_for(
  self : RulePlan,
  bundle : @okf.Bundle,
) -> Bool {
  for entry in self.classifiers {
    match entry {
      PackClassifierRule(rule, _, scope) if rule.is_rego() ||
        rule.extension_name() is Some(_) =>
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
/// True when the plan has an extension classifier for a document of `bundle`.
fn RulePlan::has_extension_classifier_for(
  self : RulePlan,
  bundle : @okf.Bundle,
) -> Bool {
  for entry in self.classifiers {
    if entry is PackClassifierRule(rule, _, scope) &&
      rule.extension_name() is Some(_) &&
      (scope is None || scope == Some(bundle.label())) {
      return true
    }
  }
  false
}

///|
/// The documents whose views a validation makes before its first rule runs
/// (ORD-1 of the change `add-classifier-extensions`): each document of the
/// scope of the plan that is in a bundle for which the plan has an extension
/// classifier, in the order of the bundles and then of the paths.
///
/// The calls of the extension classifiers of a validation thus depend on the
/// knowledge, the plan and its scope, and not on the rule that asks first for
/// a view.
fn RulePlan::documents_of_extension_classifiers(
  self : RulePlan,
  knowledge : @okf.Knowledge,
) -> Array[(@okf.Bundle, @okf.Document)] {
  let out : Array[(@okf.Bundle, @okf.Document)] = []
  for bundle in knowledge.bundles() {
    guard self.in_scope(bundle.label()) &&
      self.has_extension_classifier_for(bundle) else {
      continue
    }
    for doc in bundle.documents() {
      out.push((bundle, doc))
    }
  }
  out.sort_by((a, b) => {
    @okf.DocKey::of(a.0, a.1).compare(@okf.DocKey::of(b.0, b.1))
  })
  out
}

///|
/// Every rule of the plan, in the order the layers defined them, with the
/// rules that do not run. Does not include the rules of the merge itself
/// (see `RulePlan::merge_rules`).
pub fn RulePlan::rules(self : RulePlan) -> ReadOnlyArray[PlannedRule] {
  self.rules
}

///|
/// The rules of the merge itself (`rule-override-refused`, `rule-disabled`,
/// `rule-pack-invalid`, `rego-classifier-failed`, `extension-unavailable`, and
/// `extension-stopped`), in merge order, with their policy-root and
/// lower-layer steps.
pub fn RulePlan::merge_rules(self : RulePlan) -> ReadOnlyArray[PlannedRule] {
  self.merge_rules
}

///|
/// Typed merge problems that have no planned rule to own a step (duplicate
/// rule definitions and changes naming unknown rules).
pub fn RulePlan::problems(self : RulePlan) -> ReadOnlyArray[MergeProblem] {
  self.problems
}

///|
/// True for a scoring rule: an active rule with an effective weight above
/// zero that is not a rule of the merge itself.
pub fn PlannedRule::is_scoring(self : PlannedRule) -> Bool {
  self.active() && self.weight.is_positive() && !is_merge_rule(self.name)
}

///|
/// Every scoring rule of the plan: each active rule with an effective weight
/// above zero, excluding rules of the merge itself.
pub fn RulePlan::scoring_rules(self : RulePlan) -> ReadOnlyArray[PlannedRule] {
  ReadOnlyArray::from_array(
    self.rules.iter().filter(r => r.is_scoring()).collect(),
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
/// All plan-level problems: failed policy-root sources, then configuration
/// problems, then each used extension that is unavailable, then each call port
/// that its host stopped. The last group is empty before a validation ran.
pub fn RulePlan::plan_problems(self : RulePlan) -> ReadOnlyArray[PlanProblem] {
  let out : Array[PlanProblem] = []
  for p in self.failed_root_sources {
    out.push(p)
  }
  for p in self.config_problems {
    out.push(p)
  }
  for problem in self.unusable_extensions() {
    out.push(PlanProblem::of_extension(problem))
  }
  for problem in self.stopped_extensions() {
    out.push(PlanProblem::of_extension(problem))
  }
  ReadOnlyArray::from_array(out)
}

///|
/// The rule with that name.
pub fn RulePlan::rule(
  self : RulePlan,
  name : @knowledge.RuleName,
) -> PlannedRule? {
  self.rules.iter().find_first(r => r.name == name)
}

///|
/// The findings of the merge, as rule names and issues.
pub fn RulePlan::issues(
  self : RulePlan,
) -> ReadOnlyArray[(@knowledge.RuleName, @knowledge.Issue)] {
  self.issues
}

///|
/// Known setting file origin for each entry in `RulePlan::issues()` (1-to-1
/// with `issues()`), or `None` when the issue did not come from a named
/// setting file.
pub fn RulePlan::issue_files(self : RulePlan) -> ReadOnlyArray[String?] {
  self.issue_files
}

///|
/// Known setting file origin for the merge issue at `index`, if any.
pub fn RulePlan::issue_file(self : RulePlan, index : Int32) -> String? {
  self.issue_files.get(index).unwrap_or(None)
}

///|
fn RulePlan::rule_sets_with_views(
  self : RulePlan,
  view_of : (@okf.Bundle, @okf.Document) -> @view.ResourceView,
  cached_view : (@okf.Bundle, @okf.Document) -> @view.ResourceView?,
) -> Array[@knowledge.RuleSet] {
  // The first rule that runs makes the views of the documents of the
  // extension classifiers, in their fixed order (ORD-1).
  let prepared : Ref[Bool] = Ref(false)
  let prepare = (knowledge : @okf.Knowledge) => {
    guard !prepared.val else { return }
    prepared.val = true
    for pair in self.documents_of_extension_classifiers(knowledge) {
      view_of(pair.0, pair.1) |> ignore
    }
  }
  let active = self.active_entries
    .iter()
    .map(entry => {
      let base = match entry.pack_rule {
        Some((pr, origin)) =>
          pr.to_planned_rule(
            origin,
            entry.defined_in,
            entry.trusts_lower_facts,
            self,
            view_of,
            step_budget?=self.step_budget,
          )
        None => entry.rule
      }
      let vocab = entry.vocabulary
      let scoped = match self.rule(entry.rule.name()) {
        Some(rule) if !rule.scope_history.is_empty() =>
          base.restricted(
            (b, d) => rule.includes_document(b, d, self.selection_root),
            p => rule.includes_stray_path(p, self.selection_root),
          )
        _ => base
      }
      scoped
      .with_severity(entry.severity)
      .with_weight(entry.weight)
      .map_context(ctx => {
        prepare(ctx.knowledge)
        ctx.with_vocabulary(vocab).with_views(view_of)
      })
    })
    .collect()
  let issues = self.issues
  let policy = policy_rules().map(pair => {
    let (name, severity) = pair
    if name == rule_rego_classifier_failed() {
      @knowledge.Rule::Rule(name, severity, ctx => {
        prepare(ctx.knowledge)
        let out : Array[@knowledge.Issue] = []
        for doc_pair in ctx.knowledge.documents() {
          let (bundle, doc) = doc_pair
          let view_opt = if self.has_rego_or_profile_classifier_for(bundle) {
            Some(view_of(bundle, doc))
          } else {
            cached_view(bundle, doc)
          }
          if view_opt is Some(view) {
            for prob in classifier_problems_of_view(view) {
              out.push(@knowledge.Issue::at(bundle, doc, prob.0))
            }
          }
        }
        out
      })
    } else if name == rule_extension_unavailable() {
      @knowledge.Rule::Rule(name, severity, _ => {
        self
        .unusable_extensions()
        .iter()
        .map(problem => @knowledge.Issue::config(problem.message()))
        .collect()
      })
    } else if name == rule_extension_stopped() {
      @knowledge.Rule::Rule(name, severity, _ => {
        self
        .stopped_extensions()
        .iter()
        .map(problem => @knowledge.Issue::config(problem.message()))
        .collect()
      })
    } else {
      @knowledge.Rule::Rule(name, severity, _ => {
        issues.iter().filter(p => p.0 == name).map(p => p.1).collect()
      })
    }
  })
  [@knowledge.RuleSet("plan", active), @knowledge.RuleSet("policy", policy)]
}

///|
/// The rule sets to validate with: the active rules at their effective
/// severities and weights with trust-filtered vocabularies, and the rules that
/// report the merge findings.
pub fn RulePlan::rule_sets(self : RulePlan) -> Array[@knowledge.RuleSet] {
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
) -> ReadOnlyArray[@knowledge.RuleSelection] {
  let out : Array[@knowledge.RuleSelection] = []
  for entry in self.active_entries {
    let name = entry.rule.name()
    guard entry.weight.is_positive() && !is_merge_rule(name) else { continue }
    if self.rule(name) is Some(rule) &&
      !rule.includes_document(bundle, doc, self.selection_root) {
      out.push(@knowledge.RuleSelection(rule=name, selection=NotSelected))
      continue
    }
    let counted = counted_facts_for(
      entry.defined_in,
      entry.trusts_lower_facts,
      full_view,
    )
    let selection : @knowledge.Selection = match entry.pack_rule {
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
                Parts(@knowledge.PartKeys(matched[0].key(), rest=rest[:]))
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
    out.push(@knowledge.RuleSelection(rule=name, selection~))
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
  stray_path? : @okf.StorePath,
) -> ReadOnlyArray[@knowledge.RuleSelection] {
  let out : Array[@knowledge.RuleSelection] = []
  for entry in self.active_entries {
    let name = entry.rule.name()
    guard entry.weight.is_positive() && !is_merge_rule(name) else { continue }
    let selection : @knowledge.Selection = match entry.pack_rule {
      _ if stray_path is Some(p) &&
        self.rule(name) is Some(r) &&
        !r.includes_stray_path(p, self.selection_root) => NotSelected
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
    out.push(@knowledge.RuleSelection(rule=name, selection~))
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
  // ORD-1: the views of the documents of the extension classifiers, in their
  // fixed order, before a rule runs.
  for pair in self.documents_of_extension_classifiers(knowledge) {
    view_of(pair.0, pair.1) |> ignore
  }
  let report = @knowledge.validate(
    knowledge,
    self.rule_sets_with_views(view_of, cached_view),
    clock,
    config=self.config(),
    resolver?,
    profiles=self.profiles(),
  )
  let doc_selections : Map[@okf.DocKey, ReadOnlyArray[@knowledge.RuleSelection]] = Map([],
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
  let stray_selections : Map[
    @okf.StorePath,
    ReadOnlyArray[@knowledge.RuleSelection],
  ] = Map([])
  for item in strays {
    let (path, full_view, text) = item
    stray_selections[path] = self.selections_for_stray(
      full_view,
      text,
      stray_path=path,
    )
  }
  { report, doc_selections, stray_selections, }
}

///|
/// The profiles to validate with. They give definitions such as vocabulary;
/// the plan's rule sets hold their rules.
pub fn RulePlan::profiles(self : RulePlan) -> Array[&@knowledge.Profile] {
  self.profiles.iter().collect()
}

///|
/// The validation config: the policy root's changes to rules that the plan
/// does not hold, such as the built-in rules of `validate`.
pub fn RulePlan::config(self : RulePlan) -> @knowledge.ValidationConfig {
  @knowledge.ValidationConfig(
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
pub extend RuleChange with Eq::{not_equal, equal}

///|
pub extend RuleChange with @debug.Debug::{to_repr}

///|
pub extend ChangeSource with Eq::{not_equal, equal}

///|
pub extend ChangeSource with @debug.Debug::{to_repr}

///|
pub extend RefusalReason with Eq::{not_equal, equal}

///|
pub extend RefusalReason with @debug.Debug::{to_repr}

///|
pub extend NotAppliedReason with Eq::{not_equal, equal}

///|
pub extend NotAppliedReason with @debug.Debug::{to_repr}

///|
pub extend ChangeResult with Eq::{not_equal, equal}

///|
pub extend ChangeResult with @debug.Debug::{to_repr}

///|
pub extend StepChange with Eq::{not_equal, equal}

///|
pub extend StepChange with @debug.Debug::{to_repr}

///|
pub extend LayerStep with Eq::{not_equal, equal}

///|
pub extend LayerStep with @debug.Debug::{to_repr}

///|
pub extend MergeProblem with Eq::{not_equal, equal}

///|
pub extend MergeProblem with @debug.Debug::{to_repr}

///|
pub extend CountedFacts with Eq::{not_equal, equal}

///|
pub extend CountedFacts with @debug.Debug::{to_repr}

///|
pub extend PlannedRule with @debug.Debug::{to_repr}
