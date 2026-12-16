// Pure server rule-plan reply assembly, policy check/test runners, live
// findings grouping, work limits, and explicit wire mappers (SRV-1 through
// SRV-6, WIRE-1). Performs no I/O.

///|
/// Default maximum cumulative fixture files read during one `read_rule_plan`
/// request (SRV-6).
pub let default_max_fixture_files : Int32 = 2_000

///|
/// Default maximum cumulative fixture bytes read during one `read_rule_plan`
/// request (SRV-6, 16 MiB).
pub let default_max_fixture_bytes : Int64 = 16_777_216L

///|
/// Default maximum total Rego VM steps across all policy tests during one
/// `read_rule_plan` request (SRV-6).
pub let default_max_rego_test_steps : Int64 = 10_000_000L

///|
/// Default maximum encoded JSON byte length of a `read_rule_plan` reply
/// (SRV-6, 8 MiB).
pub let default_max_reply_bytes : Int64 = 8_388_608L

///|
/// Default maximum extension loads of the tests of the rule packs during one
/// `read_rule_plan` request (RUN-8). One load is one extension for one test case.
/// The number is a guess: no measurement of a request with many extension test
/// cases exists.
pub let default_max_extension_loads : Int32 = 32

///|
/// Which field of `RulePlanLimits` violated its domain constraint.
#derive(Eq, Debug)
pub(all) enum RulePlanLimitField {
  MaxFixtureFiles
  MaxFixtureBytes
  MaxRegoTestSteps
  MaxReplyBytes
  MaxExtensionLoads
}

///|
pub extend RulePlanLimitField with Eq::{not_equal, equal}

///|
pub extend RulePlanLimitField with @debug.Debug::{to_repr}

///|
/// Raised when constructing `RulePlanLimits` with an out-of-range value.
#derive(Eq, Debug)
pub(all) suberror RulePlanLimitsError {
  NegativeLimit(field~ : RulePlanLimitField, value~ : Int64)
  NonPositiveReplyLimit(value~ : Int64)
}

///|
pub extend RulePlanLimitsError with Eq::{not_equal, equal}

///|
pub extend RulePlanLimitsError with @debug.Debug::{to_repr}

///|
/// Validated request work limits for `read_rule_plan` (SRV-6).
#derive(Eq, Debug)
pub struct RulePlanLimits {
  priv max_fixture_files : Int32
  priv max_fixture_bytes : Int64
  priv max_rego_test_steps : Int64
  priv max_reply_bytes : Int64
  priv max_extension_loads : Int32
}

///|
pub extend RulePlanLimits with Eq::{not_equal, equal}

///|
pub extend RulePlanLimits with @debug.Debug::{to_repr}

///|
/// Constructs validated `RulePlanLimits`, rejecting negative work limits and
/// non-positive reply byte limits.
pub fn RulePlanLimits::RulePlanLimits(
  max_fixture_files~ : Int32 = default_max_fixture_files,
  max_fixture_bytes~ : Int64 = default_max_fixture_bytes,
  max_rego_test_steps~ : Int64 = default_max_rego_test_steps,
  max_reply_bytes~ : Int64 = default_max_reply_bytes,
  max_extension_loads~ : Int32 = default_max_extension_loads,
) -> RulePlanLimits raise RulePlanLimitsError {
  if max_fixture_files < 0 {
    raise NegativeLimit(
      field=MaxFixtureFiles,
      value=max_fixture_files.to_int64(),
    )
  }
  if max_fixture_bytes < 0L {
    raise NegativeLimit(field=MaxFixtureBytes, value=max_fixture_bytes)
  }
  if max_rego_test_steps < 0L {
    raise NegativeLimit(field=MaxRegoTestSteps, value=max_rego_test_steps)
  }
  if max_reply_bytes <= 0L {
    raise NonPositiveReplyLimit(value=max_reply_bytes)
  }
  if max_extension_loads < 0 {
    raise NegativeLimit(
      field=MaxExtensionLoads,
      value=max_extension_loads.to_int64(),
    )
  }
  {
    max_fixture_files,
    max_fixture_bytes,
    max_rego_test_steps,
    max_reply_bytes,
    max_extension_loads,
  }
}

///|
/// Returns the default SRV-6 request limits.
pub fn RulePlanLimits::default() -> RulePlanLimits {
  {
    max_fixture_files: default_max_fixture_files,
    max_fixture_bytes: default_max_fixture_bytes,
    max_rego_test_steps: default_max_rego_test_steps,
    max_reply_bytes: default_max_reply_bytes,
    max_extension_loads: default_max_extension_loads,
  }
}

///|
/// Raised when `build_workspace_rule_plan` receives a `Bundle(source~)` scope
/// that does not match any workspace-tree bundle in `bundles`.
#derive(Eq, Debug)
pub(all) suberror RulePlanScopeError {
  UnknownBundleScope(source~ : @app.SourceId)
}

///|
pub extend RulePlanScopeError with Eq::{not_equal, equal}

///|
pub extend RulePlanScopeError with @debug.Debug::{to_repr}

///|
/// Formats the refusal message for a `RulePlanScopeError`.
pub fn RulePlanScopeError::message(self : RulePlanScopeError) -> String {
  match self {
    UnknownBundleScope(source~) =>
      "Unknown workspace bundle source `\{source.to_string()}`: only bundles of the workspace tree have a rule plan."
  }
}

///|
/// Returns the maximum cumulative fixture files read during one `read_rule_plan`
/// request.
pub fn RulePlanLimits::max_fixture_files(self : RulePlanLimits) -> Int32 {
  self.max_fixture_files
}

///|
/// Returns the maximum cumulative fixture bytes read during one `read_rule_plan`
/// request.
pub fn RulePlanLimits::max_fixture_bytes(self : RulePlanLimits) -> Int64 {
  self.max_fixture_bytes
}

///|
/// Returns the maximum total Rego VM steps across all policy tests during one
/// `read_rule_plan` request.
pub fn RulePlanLimits::max_rego_test_steps(self : RulePlanLimits) -> Int64 {
  self.max_rego_test_steps
}

///|
/// Returns the maximum encoded JSON byte length of a `read_rule_plan` reply.
pub fn RulePlanLimits::max_reply_bytes(self : RulePlanLimits) -> Int64 {
  self.max_reply_bytes
}

///|
/// Returns the maximum extension loads of the tests of the rule packs during one
/// `read_rule_plan` request (RUN-8).
pub fn RulePlanLimits::max_extension_loads(self : RulePlanLimits) -> Int32 {
  self.max_extension_loads
}

///|
/// Pure snapshot of one YAML rule pack test's fixture directory supplied by
/// the shell after C14 bounded reads.
#derive(Eq, Debug)
pub(all) enum PackFixtureSnapshot {
  /// All fixture files were read within C14 and SRV-6 bounds:
  /// `(relative_path_inside_fixture, raw_utf8_text)`.
  Loaded(ReadOnlyArray[(String, String)])
  /// Reading the fixture folder or one of its files failed.
  Failed(path~ : String, reason~ : String)
  /// Cumulative SRV-6 fixture file or byte budget stopped reading before this
  /// fixture finished.
  LimitReached
}

///|
pub extend PackFixtureSnapshot with Eq::{not_equal, equal}

///|
pub extend PackFixtureSnapshot with @debug.Debug::{to_repr}

///|
/// Pure snapshot of the companion `<stem>_test.rego` file beside a standalone
/// Rego policy, supplied by the shell after C14 bounded reads.
#derive(Eq, Debug)
pub(all) enum CompanionRegoTest {
  /// No companion `<stem>_test.rego` file exists beside the policy.
  Absent
  /// The companion test file was read within C14 bounds.
  Loaded(path~ : String, raw_text~ : String)
  /// The companion test file broke a bounded read (outside root, non-regular,
  /// too large, or unreadable).
  Refused(path~ : String, reason~ : String)
}

///|
pub extend CompanionRegoTest with Eq::{not_equal, equal}

///|
pub extend CompanionRegoTest with @debug.Debug::{to_repr}

///|
/// Pure file-inspection input for one YAML rule pack or standalone Rego policy,
/// supplied by the shell.
#derive(Eq, Debug)
pub(all) enum PolicyFileInput {
  /// File was read within the 262,144-byte admission cap.
  Read(
    path~ : String,
    is_rego~ : Bool,
    raw_text~ : String,
    admission_refusal~ : String?,
    fixtures~ : ReadOnlyArray[(String, PackFixtureSnapshot)],
    companion_rego_test~ : CompanionRegoTest,
  )
  /// File size exceeded 262,144 bytes; zero bytes of content were read.
  TooLarge(
    path~ : String,
    is_rego~ : Bool,
    size_bytes~ : Int64,
    limit_bytes~ : Int64,
  )
  /// File was missing, symlink-refused, non-regular, or unreadable; zero bytes
  /// of content were read.
  Unreadable(path~ : String, is_rego~ : Bool, reason~ : String)
}

///|
pub extend PolicyFileInput with Eq::{not_equal, equal}

///|
pub extend PolicyFileInput with @debug.Debug::{to_repr}

///|
fn PolicyFileInput::path(self : PolicyFileInput) -> String {
  match self {
    Read(path~, ..) | TooLarge(path~, ..) | Unreadable(path~, ..) => path
  }
}

///|
fn PolicyFileInput::is_rego(self : PolicyFileInput) -> Bool {
  match self {
    Read(is_rego~, ..) | TooLarge(is_rego~, ..) | Unreadable(is_rego~, ..) =>
      is_rego
  }
}

///|
/// Pure description of one workspace-tree bundle passed to
/// `build_workspace_rule_plan`.
pub struct RulePlanBundleInput {
  /// Design selection of the live OpenSpec bundle, if present.
  designs : DesignSelection?
  /// Workspace-relative folder (`""` for workspace root, `"design"`, etc.).
  root_rel : String
  /// Deterministic workspace-tree `SourceId` (`workspace_bundle_source_id`).
  source : @app.SourceId
  /// Loaded OKF bundle.
  bundle : @okf.Bundle
  /// Merged rule plan for this bundle (policy root + optional bundle layer).
  plan : @packs.RulePlan
  /// True when the bundle has a readable, non-empty bundle layer.
  has_layer : Bool
  /// Workspace-relative path of the bundle's `index.md`.
  index_rel : String
  /// Decoded `x-mission-control` settings of the bundle (empty when absent or
  /// unreadable).
  own_settings : @packs.KbSettings
  /// Invalid setting problems from the bundle's `index.md`.
  own_problems : ReadOnlyArray[@packs.SettingProblem]
  /// Present when the bundle's root `index.md` could not be read or was
  /// refused under `Bundle layer that cannot be read`.
  index_failed : String?
  /// File inputs for each `PackPath` named in `own_settings.uses`, in order.
  file_inputs : ReadOnlyArray[PolicyFileInput]
}

///|
/// Constructs a `RulePlanBundleInput`.
pub fn RulePlanBundleInput::RulePlanBundleInput(
  designs? : DesignSelection,
  root_rel~ : String,
  source~ : @app.SourceId,
  bundle~ : @okf.Bundle,
  plan~ : @packs.RulePlan,
  has_layer~ : Bool = false,
  index_rel? : String,
  own_settings~ : @packs.KbSettings = @packs.KbSettings::empty(),
  own_problems~ : ArrayView[@packs.SettingProblem] = [],
  index_failed? : String,
  file_inputs~ : ArrayView[PolicyFileInput] = [],
) -> RulePlanBundleInput {
  let default_index = if root_rel.is_empty() {
    "index.md"
  } else {
    "\{root_rel}/index.md"
  }
  {
    root_rel,
    designs,
    source,
    bundle,
    plan,
    has_layer,
    index_rel: index_rel.unwrap_or(default_index),
    own_settings,
    own_problems: ReadOnlyArray::from_array(own_problems.to_owned()),
    index_failed,
    file_inputs: ReadOnlyArray::from_array(file_inputs.to_owned()),
  }
}

///|
/// Returns the canonical location key of a workspace-tree bundle (`"."` for the
/// workspace root, otherwise `root_rel`).
pub fn bundle_location_key(root_rel : String) -> String {
  if root_rel.is_empty() {
    "."
  } else {
    root_rel
  }
}

///|
/// Derives the deterministic workspace-tree bundle `SourceId` matching
/// `list_workspace_sources` and `list_workspace_knowledge`
/// (`container = Workspace`). Raises `@app.TreePathError` when a non-empty
/// `root_rel` violates `@app.TreePath` rules (such as exceeding 256 chars).
pub fn workspace_bundle_source_id(
  workspace_id : @app.WorkspaceId,
  root_rel : String,
) -> @app.SourceId raise @app.TreePathError {
  let (location, name) = if root_rel.is_empty() {
    (@app.BundleLocation::Root, source_name_of_slug("kb-root", "kb"))
  } else {
    let tp = @app.TreePath::TreePath(root_rel)
    let last_seg = tp.segments().last().unwrap_or(root_rel)
    (@app.BundleLocation::Subpath(tp), source_name_of_slug(last_seg, "kb"))
  }
  source_id_bundle(
    workspace_id,
    @app.BundleContainer::Workspace,
    location,
    name,
  )
}

///|
/// Compares two strings in strict Unicode code point order.
pub fn code_point_compare(a : String, b : String) -> Int32 {
  let ia = a.iter()
  let ib = b.iter()
  while true {
    match (ia.next(), ib.next()) {
      (Some(ca), Some(cb)) =>
        if ca != cb {
          return ca.to_int().compare(cb.to_int())
        }
      (None, None) => return 0
      (None, Some(_)) => return -1
      (Some(_), None) => return 1
    }
  }
  0
}

///|
/// Explicit mapper from `@knowledge.Severity` to `@app.WireRuleSeverity`.
pub fn rule_severity_to_wire(
  sev : @knowledge.Severity,
) -> @app.WireRuleSeverity {
  match sev {
    Error => Error
    Warning => Warning
    Info => Info
  }
}

///|
/// Explicit mapper from `@packs.LayerOrigin` to `@app.WireRuleLayer`.
pub fn rule_layer_to_wire(layer : @packs.LayerOrigin) -> @app.WireRuleLayer {
  match layer {
    PolicyRoot | CommandLine => PolicyRoot
    BundleLayer(label) => BundleLayer(label=label.to_string())
  }
}

///|
/// Explicit mapper from `@packs.CountedFacts` to `@app.WireCountedFacts`.
pub fn counted_facts_to_wire(
  counted : @packs.CountedFacts,
) -> @app.WireCountedFacts {
  match counted {
    TrustedBy(layer) => TrustedBy(rule_layer_to_wire(layer))
    EachFact => EachFact
    ClassifierProblems => ClassifierProblems
    MergeDecisions => MergeDecisions
  }
}

///|
/// Normalizes a setting file path such as `"design:/index.md"` or
/// `".:/index.md"` into a workspace-relative path (`"design/index.md"` or
/// `"index.md"`).
fn normalize_setting_file_path(file : String) -> String {
  match file.split_once(":/") {
    Some((label, rest)) =>
      if label == "." || label.is_empty() {
        rest.to_owned()
      } else {
        "\{label}/\{rest}"
      }
    None => file
  }
}

///|
/// Explicit mapper from `@packs.RuleChange` to `@app.WireRuleChange`.
pub fn rule_change_to_wire(change : @packs.RuleChange) -> @app.WireRuleChange {
  match change {
    SetSeverity(sev) => SetSeverity(severity=rule_severity_to_wire(sev))
    SetWeight(pts) => SetWeight(weight=pts.to_decimal())
    TurnOff => TurnOff
    MarkOverridable => MarkOverridable
    PermitLowerFacts => PermitLowerFacts
    ReplacedBy(name) => ReplacedBy(rule=name.to_string())
    Replaces(name) => Replaces(rule=name.to_string())
  }
}

///|
/// Explicit mapper from `@packs.ChangeSource` to `@app.WireChangeSource`.
pub fn change_source_to_wire(
  source : @packs.ChangeSource,
) -> @app.WireChangeSource {
  match source {
    Setting(file~, key~) =>
      Setting(file=normalize_setting_file_path(file), key~)
    CommandLineOption(option~) => CommandLineOption(option~)
    RuleDefinition(source~) => RuleDefinition(source~)
    Default(source~) => Default(source~)
  }
}

///|
/// Explicit mapper from `@packs.RefusalReason` to `@app.WireRefusalReason`.
pub fn refusal_reason_to_wire(
  reason : @packs.RefusalReason,
) -> @app.WireRefusalReason {
  match reason {
    NotOverridable => NotOverridable
    RuleOfTheMerge => RuleOfTheMerge
    NoWeightAtRoot => NoWeightAtRoot
    MergeRuleTakesNoPoints => MergeRuleTakesNoPoints
  }
}

///|
/// Explicit mapper from `@packs.NotAppliedReason` to
/// `@app.WireNotAppliedReason`.
pub fn not_applied_reason_to_wire(
  reason : @packs.NotAppliedReason,
) -> @app.WireNotAppliedReason {
  match reason {
    TargetAbsent => TargetAbsent
    TargetIsSelf => TargetIsSelf
    TargetLater => TargetLater
    TargetNotActive => TargetNotActive
    RuleNotActive => RuleNotActive
  }
}

///|
/// Explicit mapper from `@packs.ChangeResult` to `@app.WireChangeResult`.
pub fn change_result_to_wire(
  result : @packs.ChangeResult,
) -> @app.WireChangeResult {
  match result {
    Applied => Applied
    Refused(r) => Refused(refusal_reason_to_wire(r))
    NotApplied(r) => NotApplied(not_applied_reason_to_wire(r))
  }
}

///|
/// Explicit mapper from `@packs.StepChange` to `@app.WireStepChange`.
pub fn step_change_to_wire(sc : @packs.StepChange) -> @app.WireStepChange {
  {
    change: rule_change_to_wire(sc.change),
    source: change_source_to_wire(sc.source),
    result: change_result_to_wire(sc.result),
  }
}

///|
/// Explicit mapper from `@packs.LayerStep` to `@app.WireLayerStep`.
pub fn layer_step_to_wire(step : @packs.LayerStep) -> @app.WireLayerStep {
  {
    layer: rule_layer_to_wire(step.layer),
    changes: ReadOnlyArray::from_array(
      step.changes.iter().map(step_change_to_wire).collect(),
    ),
  }
}

///|
/// Explicit mapper from `@packs.MergeProblem` to `@app.WireRulePlanProblem`.
pub fn merge_problem_to_wire(
  problem : @packs.MergeProblem,
) -> @app.WireRulePlanProblem {
  match problem {
    DuplicateDefinition(rule~, source~, layer~) =>
      DuplicateDefinition(
        rule=rule.to_string(),
        source~,
        layer=rule_layer_to_wire(layer),
      )
    UnknownRule(rule~, source~, layer~) =>
      UnknownRule(
        rule=rule.to_string(),
        source=change_source_to_wire(source),
        layer=rule_layer_to_wire(layer),
      )
  }
}

///|
/// Explicit mapper from `@packs.PlannedRule` and its live findings to
/// `@app.WirePlannedRule`.
pub fn planned_rule_to_wire(
  rule : @packs.PlannedRule,
  policy_key~ : String,
  finding_count~ : Int32,
  findings~ : ReadOnlyArray[@app.WireRuleFinding],
) -> @app.WirePlannedRule {
  let state : @app.WireRuleState = match (rule.disabled_by, rule.replaced_by) {
    (Some(layer), _) => TurnedOff(by=rule_layer_to_wire(layer))
    (None, Some(by)) => Replaced(by=by.to_string())
    (None, None) => Active
  }
  {
    name: rule.name.to_string(),
    description: rule.description,
    policy: policy_key,
    defined_in: rule_layer_to_wire(rule.defined_in),
    default_severity: rule_severity_to_wire(rule.default_severity),
    severity: rule_severity_to_wire(rule.severity),
    severity_layer: rule.severity_layer.map(rule_layer_to_wire),
    default_weight: rule.default_weight.to_decimal(),
    weight: rule.weight.to_decimal(),
    weight_layer: rule.weight_layer.map(rule_layer_to_wire),
    state,
    overridable: rule.overridable,
    counted: counted_facts_to_wire(rule.counted()),
    scope_history: {
      // Last Applied index per ScopeField wins; value equality cannot distinguish
      // identical lists repeated across layers.
      let winning : Array[(@packs.ScopeField, Int32)] = []
      for idx in 0..<rule.scope_history.length() {
        let decision = rule.scope_history[idx]
        if decision.outcome is Applied {
          let field = decision.setting.field
          let mut updated = false
          for i in 0..<winning.length() {
            if winning[i].0 == field {
              winning[i] = (field, idx)
              updated = true
              break
            }
          }
          if !updated {
            winning.push((field, idx))
          }
        }
      }
      let out : Array[@app.WireScopeDecision] = []
      for idx in 0..<rule.scope_history.length() {
        let decision = rule.scope_history[idx]
        let setting = decision.setting
        let (field, owner) : (@app.WireScopeField, String?) = match
          setting.field {
          Shared => (SharedExclusions, None)
          Targets(name) => (Targets, Some(name.to_string()))
          Exclude(name) => (Exclusions, Some(name.to_string()))
        }
        let outcome : @app.WireScopeOutcome = match decision.outcome {
          Refused => Refused
          Applied => {
            let is_winner = winning
              .iter()
              .any(pair => pair.0 == setting.field && pair.1 == idx)
            if is_winner {
              Effective
            } else {
              Superseded
            }
          }
        }
        out.push({
          field,
          owner,
          selectors: setting.selectors.map(s => s.text()),
          origin: setting.origin.map(normalize_setting_file_path),
          layer: rule_layer_to_wire(decision.layer),
          outcome,
        })
      }
      ReadOnlyArray::from_array(out)
    },
    selector_text: rule.selector_text(),
    check_text: rule.check_text(),
    definition_kind: definition_kind_for_policy_key(policy_key),
    steps: ReadOnlyArray::from_array(
      rule.steps().iter().map(layer_step_to_wire).collect(),
    ),
    finding_count,
    findings,
  }
}

///|
fn make_pack_origin(path : String) -> @packs.PackOrigin {
  @packs.PackOrigin(path) catch {
    _ =>
      @packs.PackOrigin("pack") catch {
        _ => abort("fallback pack origin is invalid")
      }
  }
}

///|
fn text_digest_of(raw_text : String) -> String {
  @text.fingerprint(@text.document_text(raw_text)).as_str()
}

///|
fn push_unique_problem(
  problems : Array[@app.WireRulePlanProblem],
  prob : @app.WireRulePlanProblem,
) -> Unit {
  if !problems.contains(prob) {
    problems.push(prob)
  }
}

///|
fn push_unique_string(items : Array[String], value : String) -> Unit {
  if !items.contains(value) {
    items.push(value)
  }
}

///|
/// The inputs of the test cases of the rule packs of a request that the shell gives
/// (RUN-7): the source of the extensions that it read, and the Rego classifier limits
/// of its rule plans.
priv struct PackTestEnv {
  extensions : @packs.ExtensionSource
  classifier_limits : @packs.RegoClassifierLimits
  /// The extension loads that remain for the request (RUN-8). One load is one
  /// extension for one test case.
  remaining_loads : Ref[Int32]
  /// True after a test case needed more loads than remained. No later test case of a
  /// pack that names an extension runs then, also not one of a pack that the merge
  /// refuses and that needs no load (RUN-8).
  limit_reached : Ref[Bool]
}

///|
/// The inputs of a run of the test cases of the rule packs of a request (RUN-7, RUN-8).
fn PackTestEnv::new(
  extensions : @packs.ExtensionSource,
  classifier_limits : @packs.RegoClassifierLimits,
  max_extension_loads : Int32,
) -> PackTestEnv {
  {
    extensions,
    classifier_limits,
    remaining_loads: Ref(max_extension_loads),
    limit_reached: Ref(false),
  }
}

///|
/// The inputs of a run without extensions, with the default classifier limits. A source
/// without extensions loads no module, so the run has no limit of the loads: a test case
/// of a pack that names an extension is an error with the reason of the source, and not
/// a test that did not run.
fn PackTestEnv::none() -> PackTestEnv {
  PackTestEnv::new(
    @packs.ExtensionSource::none(),
    @packs.RegoClassifierLimits::default(),
    2147483647,
  )
}

///|
/// The uses of the extensions of the test cases of the rule pack files that the shell
/// read, in the layer that the caller gives: each name of each admitted pack that has
/// a test case. A pack without a test case uses no extension in its tests, so the shell
/// reads no file for it (RUN-7).
pub fn pack_test_extension_uses(
  inputs : ArrayView[PolicyFileInput],
  layer : @packs.LayerOrigin,
) -> Array[@packs.ExtensionUse] {
  let uses : Array[@packs.ExtensionUse] = []
  for input in inputs {
    guard input
      is Read(path~, is_rego=false, raw_text~, admission_refusal=None, ..) else {
      continue
    }
    guard @packs.PackLoad::read(make_pack_origin(path), raw_text)
      is Loaded(pack) &&
      !pack.tests().is_empty() else {
      continue
    }
    for name in pack.extension_names() {
      let use_ = @packs.ExtensionUse(name, layer)
      if !uses.contains(use_) {
        uses.push(use_)
      }
    }
  }
  uses
}

///|
/// Runs all fixture test cases of a loaded YAML `RulePack` using the shell's
/// pre-read `PackFixtureSnapshot` entries and the shared SRV-6 Rego step
/// budget (SRV-3, SRV-4, SRV-6). A test case of a pack that names an extension
/// runs the pack alone with the extensions of the request, and a test case with
/// an extension fault is an error with one problem for each fault (RUN-7).
fn run_pack_tests_pure(
  policy_key : String,
  pack : @packs.RulePack,
  fixtures : ReadOnlyArray[(String, PackFixtureSnapshot)],
  clock : &@okf.Clock,
  remaining_steps : Ref[Int64],
  problems : Array[@app.WireRulePlanProblem],
  omitted_test_keys : Array[String],
  env : PackTestEnv,
) -> @app.WirePolicyTests {
  let tests = pack.tests()
  if tests.is_empty() {
    return NoTests
  }
  let uses_rego = pack.has_rego()
  let mut passed = 0
  let mut failed = 0
  let mut errors = 0
  let mut not_run : @app.WireTestsNotRun? = None
  let names_extension = !pack.extension_names().is_empty()
  for idx, test_case in tests {
    if (uses_rego && remaining_steps.val <= 0L) ||
      (names_extension && env.limit_reached.val) {
      push_unique_string(omitted_test_keys, policy_key)
      if idx == 0 {
        return NotRun(LimitReached)
      }
      not_run = Some({ count: tests.length() - idx, reason: LimitReached, })
      break
    }
    let fixture_name = test_case.fixture()
    let snapshot : PackFixtureSnapshot = match
      fixtures.iter().find_first(p => p.0 == fixture_name) {
      Some((_, snap)) => snap
      None =>
        Failed(
          path=fixture_name,
          reason="fixture `\{fixture_name}` was not loaded",
        )
    }
    match snapshot {
      LimitReached => {
        push_unique_string(omitted_test_keys, policy_key)
        if idx == 0 {
          return NotRun(LimitReached)
        }
        not_run = Some({ count: tests.length() - idx, reason: LimitReached, })
        break
      }
      Failed(path~, reason~) => {
        errors += 1
        push_unique_problem(problems, File(path~, reason~))
      }
      Loaded(files) => {
        let set_res : Result[@okf.DocumentSet, String] = Ok(
          @okf.DocumentSet::of_texts(files[:]),
        ) catch {
          err => Err(@debug.to_string(err))
        }
        match set_res {
          Err(reason) => {
            errors += 1
            push_unique_problem(problems, File(path=fixture_name, reason~))
          }
          Ok(set) => {
            let knowledge = @okf.discover(set)
            if knowledge.bundles().is_empty() {
              let reason = "the fixture `\{fixture_name}` has no OKF bundle"
              errors += 1
              push_unique_problem(problems, File(path=fixture_name, reason~))
              continue
            }
            // A test case spends the extension loads of its fixture plan, which a
            // pack without an extension and a refused pack do not have (RUN-8).
            let loads = test_case.extension_loads(pack)
            if loads > env.remaining_loads.val {
              env.remaining_loads.val = 0
              env.limit_reached.val = true
              push_unique_string(omitted_test_keys, policy_key)
              if idx == 0 {
                return NotRun(LimitReached)
              }
              not_run = Some({
                count: tests.length() - idx,
                reason: LimitReached,
              })
              break
            }
            env.remaining_loads.val -= loads
            let step_budget = if uses_rego {
              let start_steps = if remaining_steps.val < 0L {
                0L
              } else {
                remaining_steps.val
              }
              let budget = @packs.PackStepBudget(start_steps) catch {
                _ => {
                  push_unique_string(omitted_test_keys, policy_key)
                  if idx == 0 {
                    return NotRun(LimitReached)
                  }
                  not_run = Some({
                    count: tests.length() - idx,
                    reason: LimitReached,
                  })
                  break
                }
              }
              Some(budget)
            } else {
              None
            }
            let run = test_case.run(
              pack,
              knowledge,
              clock,
              extensions=env.extensions,
              limits=env.classifier_limits,
              step_budget?,
            )
            if step_budget is Some(budget) {
              remaining_steps.val = budget.remaining()
              if budget.limit_reached() {
                remaining_steps.val = 0L
                push_unique_string(omitted_test_keys, policy_key)
                if idx == 0 {
                  return NotRun(LimitReached)
                }
                not_run = Some({
                  count: tests.length() - idx,
                  reason: LimitReached,
                })
                break
              }
            }
            // An extension fault makes the test case an error, whatever its findings
            // are, and each fault is a problem that names the fixture (RUN-5, RUN-7).
            let faults = run.fault_messages()
            if !faults.is_empty() {
              errors += 1
              for reason in faults {
                push_unique_problem(problems, File(path=fixture_name, reason~))
              }
            } else if run.outcome.passed() {
              passed += 1
            } else {
              failed += 1
            }
          }
        }
      }
    }
  }
  Ran(passed~, failed~, skipped=0, errors~, not_run~)
}

///|
fn join_rego_data_path(segments : ArrayView[String]) -> String {
  let buf = StringBuilder()
  buf.write_string("data")
  for seg in segments {
    buf.write_char('.')
    buf.write_string(seg)
  }
  buf.to_string()
}

///|
/// Runs `test_*` and `todo_test_*` rules of a standalone Rego policy (plus its
/// optional companion `<stem>_test.rego`) under the per-test 100,000-step
/// budget and the request-wide SRV-6 total step budget.
fn run_rego_policy_tests_pure(
  policy_key : String,
  raw_text : String,
  companion : CompanionRegoTest,
  clock : &@okf.Clock,
  remaining_steps : Ref[Int64],
  problems : Array[@app.WireRulePlanProblem],
  omitted_test_keys : Array[String],
) -> @app.WirePolicyTests {
  let sources : Array[String] = [raw_text]
  match companion {
    Absent => ()
    Loaded(raw_text=test_text, ..) => sources.push(test_text)
    Refused(path~, reason~) => {
      push_unique_problem(problems, File(path~, reason~))
      return NotRun(InputUnavailable)
    }
  }
  let compiled = @rego.compile_sources(sources[:]) catch {
    err => return SuiteError(message="\{err}")
  }
  // Discover every `test_*` and `todo_test_*` rule in the exact same sorted
  // order as `@rego.run_tests`.
  let discovered : Array[(String, String, ReadOnlyArray[String])] = []
  for path in compiled.rule_paths() {
    if path.length() < 2 {
      continue
    }
    let rule_name = path[path.length() - 1]
    if !rule_name.has_prefix("test_") && !rule_name.has_prefix("todo_test_") {
      continue
    }
    if compiled.lookup_node(path[:]) is Some(Function(..)) {
      continue
    }
    let pkg_segs : Array[String] = []
    for i in 0..<(path.length() - 1) {
      pkg_segs.push(path[i])
    }
    let qualified = "\{join_rego_data_path(pkg_segs[:])}.\{rule_name}"
    discovered.push((qualified, rule_name, path))
  }
  if discovered.is_empty() {
    return NoTests
  }
  discovered.sort_by((a, b) => a.0.lexical_compare(b.0))

  let per_test_limit = @rego_vm.StepBudget::default().limit()
  let base_opts = @rego_vm.EngineOptions::default().with_clock(
    @rego_builtins.Clock::from_unix_nanos(clock.now().millis() * 1_000_000L),
  )

  let mut passed = 0
  let mut failed = 0
  let mut skipped = 0
  let mut errors = 0
  let mut not_run : @app.WireTestsNotRun? = None

  for idx, entry in discovered {
    let (_, rule_name, path) = entry
    if rule_name.has_prefix("todo_test_") {
      skipped += 1
      continue
    }
    if remaining_steps.val <= 0L {
      push_unique_string(omitted_test_keys, policy_key)
      if idx == 0 {
        return NotRun(LimitReached)
      }
      not_run = Some({ count: discovered.length() - idx, reason: LimitReached, })
      break
    }
    let cap_int : Int32 = if remaining_steps.val < per_test_limit.to_int64() {
      remaining_steps.val.to_int()
    } else {
      per_test_limit
    }
    let step_budget = @rego_vm.StepBudget(cap_int) catch {
      _ => @rego_vm.StepBudget::default()
    }
    let opts = base_opts.with_step_budget(step_budget)
    let (res, used) = @rego_vm.eval_rule_counted(
      compiled,
      path[:],
      options=opts,
    )
    let next_remaining = remaining_steps.val - used.to_int64()
    remaining_steps.val = if next_remaining < 0L { 0L } else { next_remaining }
    match res {
      Err(@rego_vm.BudgetExceeded(_)) if cap_int < per_test_limit => {
        remaining_steps.val = 0L
        push_unique_string(omitted_test_keys, policy_key)
        if idx == 0 {
          return NotRun(LimitReached)
        }
        not_run = Some({
          count: discovered.length() - idx,
          reason: LimitReached,
        })
        break
      }
      Ok(Some(Bool(false))) | Ok(None) => failed += 1
      Ok(Some(_)) => passed += 1
      Err(_) => errors += 1
    }
  }
  Ran(passed~, failed~, skipped~, errors~, not_run~)
}

///|
/// Evaluates one `PolicyFileInput` into `(declared_rule_count, WirePolicyFile)`,
/// appending any check/file/fixture problems and updating SRV-6 test trackers.
fn evaluate_policy_file_input(
  policy_key : String,
  input : PolicyFileInput,
  clock : &@okf.Clock,
  remaining_steps : Ref[Int64],
  problems : Array[@app.WireRulePlanProblem],
  omitted_test_keys : Array[String],
  pack_tests : PackTestEnv,
) -> (Int32, @app.WirePolicyFile) {
  match input {
    TooLarge(path~, size_bytes~, limit_bytes~, ..) => {
      push_unique_problem(
        problems,
        File(
          path~,
          reason="\{path}: source is \{size_bytes} bytes, which exceeds the limit of \{limit_bytes} bytes",
        ),
      )
      (0, TooLarge(path~, size_bytes~, limit_bytes~))
    }
    Unreadable(path~, reason~, ..) => {
      push_unique_problem(problems, File(path~, reason~))
      (0, Unreadable(path~, reason~))
    }
    Read(
      path~,
      is_rego~,
      raw_text~,
      admission_refusal~,
      fixtures~,
      companion_rego_test~,
    ) => {
      let digest = text_digest_of(raw_text)
      if admission_refusal is Some(msg) {
        push_unique_problem(problems, File(path~, reason=msg))
        return (
          0,
          Read(
            check=Failed(line=1, message=msg),
            tests=NotRun(CheckFailed),
            digest~,
          ),
        )
      }
      let origin = make_pack_origin(path)
      if is_rego {
        match @packs.RegoPolicyLoad::read(origin, raw_text) {
          Loaded(policy) => {
            let tests = run_rego_policy_tests_pure(
              policy_key, raw_text, companion_rego_test, clock, remaining_steps,
              problems, omitted_test_keys,
            )
            (policy.rules().length(), Read(check=Passed, tests~, digest~))
          }
          Invalid(_, PackError(line~, problem~)) => {
            let msg = problem.message()
            push_unique_problem(problems, File(path~, reason=msg))
            (
              0,
              Read(
                check=Failed(line~, message=msg),
                tests=NotRun(CheckFailed),
                digest~,
              ),
            )
          }
        }
      } else {
        match @packs.PackLoad::read(origin, raw_text) {
          Loaded(pack) => {
            let tests = run_pack_tests_pure(
              policy_key, pack, fixtures, clock, remaining_steps, problems, omitted_test_keys,
              pack_tests,
            )
            (pack.rules().length(), Read(check=Passed, tests~, digest~))
          }
          Invalid(_, PackError(line~, problem~)) => {
            let msg = problem.message()
            push_unique_problem(problems, File(path~, reason=msg))
            (
              0,
              Read(
                check=Failed(line~, message=msg),
                tests=NotRun(CheckFailed),
                digest~,
              ),
            )
          }
        }
      }
    }
  }
}

///|
/// Counts distinct rules in `plan` (including merge rules) that have at least
/// one `StepChange` from a `Setting` source in `target_layer`.
fn count_setting_changes_for_layer(
  plan : @packs.RulePlan,
  target_layer : @packs.LayerOrigin,
) -> Int32 {
  let mut count = 0
  let check_rule = (rule : @packs.PlannedRule) => {
    let mut matched = rule.scope_history
      .iter()
      .any(item => item.layer == target_layer)
    for step in rule.steps() {
      if step.layer == target_layer {
        for sc in step.changes {
          if sc.source is Setting(..) {
            matched = true
            break
          }
        }
      }
      if matched {
        break
      }
    }
    if matched {
      count += 1
    }
  }
  for r in plan.merge_rules() {
    check_rule(r)
  }
  for r in plan.rules() {
    check_rule(r)
  }
  count
}

///|
/// Computes the scoring rules replaced in an applied step by rules defined in
/// `source_path` of `bundle_layer`.
fn replaced_scoring_for_bundle_source(
  plan : @packs.RulePlan,
  bundle_layer : @packs.LayerOrigin,
  source_path : String,
) -> ReadOnlyArray[@app.WireReplacedScoring] {
  let out : Array[@app.WireReplacedScoring] = []
  let seen : Map[String, Bool] = Map([])
  for rule in plan.rules() {
    guard rule.defined_in == bundle_layer && rule.source == source_path else {
      continue
    }
    for step in rule.steps() {
      if step.layer != bundle_layer {
        continue
      }
      for sc in step.changes {
        if sc.result is Applied && sc.change is Replaces(target_name) {
          let target_key = target_name.to_string()
          if seen.contains(target_key) {
            continue
          }
          if plan.rule(target_name) is Some(target_rule) {
            if target_rule.weight.is_positive() &&
              !@packs.is_merge_rule(target_rule.name) {
              seen[target_key] = true
              out.push({
                rule: target_key,
                weight: target_rule.weight.to_decimal(),
              })
            }
          }
        }
      }
    }
  }
  ReadOnlyArray::from_array(out)
}

///|
fn plan_has_source(plan : @packs.RulePlan, source_name : String) -> Bool {
  plan.rules().iter().any(r => r.source == source_name)
}

///|
fn profile_declared_rule_count(profile : &@knowledge.Profile) -> Int32 {
  let sets = profile.rule_sets() catch { _ => [] }
  let mut count = 0
  for s in sets {
    count += s.rules().length()
  }
  count
}

///|
fn unique_policy_key(seen : Map[String, Bool], base : String) -> String {
  if !seen.contains(base) {
    seen[base] = true
    return base
  }
  let mut n = 2
  while true {
    let cand = "\{base}#\{n}"
    if !seen.contains(cand) {
      seen[cand] = true
      return cand
    }
    n += 1
  }
  base
}

///|
/// Maps `(rule.defined_in, rule.source)` of a `PlannedRule` to its `WirePolicy`
/// key.
fn policy_key_for_planned_rule(
  rule : @packs.PlannedRule,
  root_source_keys : Map[String, String],
  bundle_source_ids : Map[String, @app.SourceId],
  bundle_source_keys : Map[String, String],
) -> String {
  if @packs.is_merge_rule(rule.name) || rule.source == "merge" {
    return "root:merge"
  }
  match rule.defined_in {
    PolicyRoot | CommandLine =>
      match rule.source {
        "openspec" => "root:profile:openspec"
        "openspec-quality" => "root:set:openspec-quality"
        "dictionary" => "root:profile:dictionary"
        "okf-v0.3" => "root:set:okf-v0.3"
        "okf-v0.2" => "root:set:okf-v0.2"
        "okf-advisory" | "advisory" => "root:set:advisory"
        other =>
          match root_source_keys.get(other) {
            Some(k) => k
            None =>
              if other.has_suffix(".rego") {
                "root:rego:\{other}"
              } else {
                "root:pack:\{other}"
              }
          }
      }
    BundleLayer(label) => {
      let label_str = label.to_string()
      let lookup_key = "\{label_str}\u{0}\{rule.source}"
      match bundle_source_keys.get(lookup_key) {
        Some(k) => k
        None => {
          let sid = match bundle_source_ids.get(label_str) {
            Some(id) => id.to_string()
            None => label_str
          }
          match rule.source {
            "openspec" => "bundle:\{sid}:profile:openspec"
            "openspec-quality" => "bundle:\{sid}:set:openspec-quality"
            other =>
              if other.has_suffix(".rego") {
                "bundle:\{sid}:rego:\{other}"
              } else {
                "bundle:\{sid}:pack:\{other}"
              }
          }
        }
      }
    }
  }
}

///|
fn finding_subject_sort_text(subject : @app.WireFindingSubject) -> String {
  match subject {
    Document(path~) | PolicyFile(path~) | Configuration(path~) => path
    Other(label~) => label
  }
}

///|
fn compare_optional_line(a : Int32?, b : Int32?) -> Int32 {
  match (a, b) {
    (None, None) => 0
    (None, Some(_)) => -1
    (Some(_), None) => 1
    (Some(x), Some(y)) => x.compare(y)
  }
}

///|
fn compare_wire_scope(a : @app.WireRuleScope, b : @app.WireRuleScope) -> Int32 {
  match (a, b) {
    (PolicyRoot, PolicyRoot) => 0
    (PolicyRoot, Bundle(_)) => -1
    (Bundle(_), PolicyRoot) => 1
    (Bundle(source=sa), Bundle(source=sb)) =>
      code_point_compare(sa.to_string(), sb.to_string())
  }
}

///|
fn compare_wire_finding(
  a : @app.WireRuleFinding,
  b : @app.WireRuleFinding,
) -> Int32 {
  let c0 = code_point_compare(
    finding_subject_sort_text(a.subject),
    finding_subject_sort_text(b.subject),
  )
  if c0 != 0 {
    return c0
  }
  let c1 = compare_optional_line(a.line, b.line)
  if c1 != 0 {
    return c1
  }
  let c2 = code_point_compare(a.message, b.message)
  if c2 != 0 {
    return c2
  }
  let c3 = compare_wire_scope(a.evaluated_in, b.evaluated_in)
  if c3 != 0 {
    return c3
  }
  // Two findings of an extension check can differ only in their points.
  a.points.compare(b.points)
}

///|
fn config_subject_path_of(
  plan : @packs.RulePlan,
  finding : @knowledge.Finding,
  fallback_config_file : String,
) -> String {
  let issues = plan.issues()
  for idx, pair in issues {
    let (rule_name, issue) = pair
    if rule_name == finding.rule &&
      issue.subject is ConfigSubject &&
      issue.message == finding.message {
      if plan.issue_file(idx) is Some(file) {
        return normalize_setting_file_path(file)
      }
    }
  }
  fallback_config_file
}

///|
fn finding_subject_to_wire(
  finding : @knowledge.Finding,
  bundle : @okf.Bundle?,
  plan : @packs.RulePlan,
  fallback_config_file : String,
) -> @app.WireFindingSubject {
  match finding.subject {
    InBundle(_, bp) =>
      match bundle {
        Some(b) => Document(path=b.store_path_of(bp).to_string())
        None => Document(path=bp.to_string())
      }
    Stray(sp) => Document(path=sp.to_string())
    PackSubject(path) => PolicyFile(path~)
    ConfigSubject =>
      Configuration(
        path=config_subject_path_of(plan, finding, fallback_config_file),
      )
    ProfileSubject(label) => Other(label~)
  }
}

///|
fn is_non_document_subject(subject : @knowledge.FindingSubject) -> Bool {
  match subject {
    PackSubject(_) | ConfigSubject | ProfileSubject(_) => true
    InBundle(_, _) | Stray(_) => false
  }
}

///|
fn non_doc_dedup_key(f : @knowledge.Finding) -> String {
  let subj = match f.subject {
    PackSubject(p) => "pack:\{p}"
    ConfigSubject => "config"
    ProfileSubject(p) => "profile:\{p}"
    InBundle(b, p) => "bundle:\{b}:\{p}"
    Stray(p) => "stray:\{p}"
  }
  let line_s = match f.line {
    Some(l) => "\{l}"
    None => "-"
  }
  "\{f.rule}\u{0}\{subj}\u{0}\{line_s}\u{0}\{f.message}"
}

///|
fn lookup_planned_rule_in(
  plan : @packs.RulePlan,
  name : @knowledge.RuleName,
) -> @packs.PlannedRule? {
  if @packs.is_merge_rule(name) {
    return plan.merge_rules().iter().find_first(r => r.name == name)
  }
  plan.rule(name)
}

///|
fn build_or_get_rule_plan_view(
  designs? : DesignSelection,
  workspace : @app.WorkspaceId,
  rel_path : String,
  raw_text : String,
  plan : @packs.RulePlan,
  bundle : @okf.Bundle?,
  doc : @okf.Document?,
  lexicon : @ears.Lexicon?,
  limits : @packs.RegoClassifierLimits,
  view_cache : Map[String, (@text.DocumentText, @view.ResourceView)],
) -> (@text.DocumentText, @view.ResourceView) {
  match view_cache.get(rel_path) {
    Some(pair) => pair
    None => {
      let text = @text.document_text(raw_text)
      let subject = make_unbound_subject(rel_path)
      let caller_facts : Array[(@view.Fact, @view.FactOrigin)] = match
        live_intent_id_for_path(workspace, rel_path, designs?) {
        Some(id) =>
          match
            (Some(@scoring.ContainerRef(id=Show::to_string(id))) catch {
              _ => None
            }) {
            Some(container) => [@scoring.containment_fact(container)]
            None => []
          }
        None => []
      }
      let extra_cls = extra_classifiers_from_plan(
        plan,
        bundle?,
        doc?,
        limits~,
        include_openspec=should_include_openspec_classifiers(rel_path, bundle?),
      )
      let ctx = ViewContext(
        subject~,
        classifiers=extra_cls[:],
        lexicon?,
        caller_facts=caller_facts[:],
        limits~,
        classifier_mode=PlanOrdered,
      )
      let view = match (Some(resource_view_of(text, ctx)) catch { _ => None }) {
        Some(out) => out.view
        None => {
          let empty_ol = @view.Outline::empty_for(text)
          @view.build_view(subject~, text~, outline=empty_ol) catch {
            _ => abort("empty fallback view failed")
          }
        }
      }
      let entry = (text, view)
      view_cache[rel_path] = entry
      entry
    }
  }
}

///|
fn encoded_reply_bytes(reply : @app.WireRulePlanReply) -> Int64 {
  @utf8.encode(reply.to_json().stringify()).length().to_int64()
}

///|
fn make_completeness(
  omitted_test_keys : Array[String],
  omitted_findings : Bool,
) -> @app.WireCompleteness {
  let omitted : Array[@app.WireOmittedWork] = []
  if !omitted_test_keys.is_empty() {
    omitted.push(Tests(ReadOnlyArray::from_array(omitted_test_keys)))
  }
  if omitted_findings {
    omitted.push(Findings)
  }
  if omitted.is_empty() {
    Complete
  } else {
    Incomplete(omitted=ReadOnlyArray::from_array(omitted))
  }
}

///|
/// Builds a copy of `plan` keeping at most `budget` total findings across all
/// rules in rule order, preserving every rule's `finding_count`.
fn plan_with_finding_budget(
  base : @app.WorkspaceRulePlan,
  budget : Int32,
  omitted_test_keys : Array[String],
) -> @app.WorkspaceRulePlan {
  let mut remaining = budget
  let next_rules : Array[@app.WirePlannedRule] = []
  for r in base.rules {
    let take = if remaining <= 0 {
      0
    } else if r.findings.length() <= remaining {
      r.findings.length()
    } else {
      remaining
    }
    remaining -= take
    let trimmed : Array[@app.WireRuleFinding] = []
    for i in 0..<take {
      trimmed.push(r.findings[i])
    }
    next_rules.push({ ..r, findings: ReadOnlyArray::from_array(trimmed), })
  }
  {
    ..base,
    rules: ReadOnlyArray::from_array(next_rules),
    completeness: make_completeness(omitted_test_keys, true),
  }
}

///|
/// Strips all findings and executed test results from `base` so the size check
/// can determine whether the structural plan alone exceeds `max_reply_bytes`.
fn plan_without_findings_or_tests(
  base : @app.WorkspaceRulePlan,
  omitted_test_keys : Array[String],
  had_findings : Bool,
) -> @app.WorkspaceRulePlan {
  let keys = omitted_test_keys.copy()
  let next_policies : Array[@app.WirePolicy] = []
  for p in base.policies {
    let next_file : @app.WirePolicyFile? = match p.file {
      Some(Read(check~, tests~, digest~)) =>
        match tests {
          Ran(..) | SuiteError(..) => {
            push_unique_string(keys, p.key)
            Some(Read(check~, tests=NotRun(LimitReached), digest~))
          }
          NoTests | NotRun(_) => Some(Read(check~, tests~, digest~))
        }
      other => other
    }
    next_policies.push({ ..p, file: next_file, })
  }
  let next_rules : Array[@app.WirePlannedRule] = []
  for r in base.rules {
    next_rules.push({ ..r, findings: [], })
  }
  {
    ..base,
    policies: ReadOnlyArray::from_array(next_policies),
    rules: ReadOnlyArray::from_array(next_rules),
    completeness: make_completeness(keys, had_findings),
  }
}

///|
/// Enforces the SRV-6 reply byte limit on `plan`: keeps everything if it fits,
/// progressively trims findings via binary search if trimming findings makes
/// it fit, strips test results if needed, and returns `TooLarge` when even the
/// stripped plan without findings and test results exceeds `max_reply_bytes`.
fn enforce_reply_size_limit(
  plan : @app.WorkspaceRulePlan,
  omitted_test_keys : Array[String],
  max_reply_bytes : Int64,
) -> @app.WireRulePlanReply {
  let full_reply = @app.WireRulePlanReply::Plan(plan)
  if encoded_reply_bytes(full_reply) <= max_reply_bytes {
    return full_reply
  }
  let mut total_findings = 0
  for r in plan.rules {
    total_findings += r.findings.length()
  }
  if total_findings > 0 {
    let zero_plan = plan_with_finding_budget(plan, 0, omitted_test_keys)
    let zero_reply = @app.WireRulePlanReply::Plan(zero_plan)
    if encoded_reply_bytes(zero_reply) <= max_reply_bytes {
      let mut lo = 0
      let mut hi = total_findings - 1
      let mut best_plan = zero_plan
      while lo <= hi {
        let mid = lo + (hi - lo) / 2
        let cand_plan = plan_with_finding_budget(plan, mid, omitted_test_keys)
        if encoded_reply_bytes(Plan(cand_plan)) <= max_reply_bytes {
          best_plan = cand_plan
          lo = mid + 1
        } else {
          hi = mid - 1
        }
      }
      return Plan(best_plan)
    }
  }
  let stripped = plan_without_findings_or_tests(
    plan,
    omitted_test_keys,
    total_findings > 0,
  )
  let stripped_size = encoded_reply_bytes(Plan(stripped))
  if stripped_size <= max_reply_bytes {
    return Plan(stripped)
  }
  TooLarge(
    limit_bytes=max_reply_bytes,
    size_bytes=stripped_size,
    policies=plan.policies.length(),
    rules=plan.rules.length(),
  )
}

///|
/// The configuration file that a problem of the policy root names when the
/// problem names no file: the last of the committed configuration files with
/// a `kb` setting or a problem, or `mission-control.toml` when no file has
/// one.
fn default_config_file_of(config_files : Array[String]) -> String {
  if config_files.is_empty() {
    default_root_config_file
  } else {
    config_files[config_files.length() - 1]
  }
}

///|
/// The configuration file of the policy root for a problem that names no
/// file, from the settings of the committed configuration, their problems and
/// the file that did not load. The rule plan reply and the list of problems
/// use the same file.
pub fn root_config_file_of(
  settings : @packs.KbSettings,
  problems : ReadOnlyArray[@packs.SettingProblem],
  config_failure : (String, String)?,
) -> String {
  default_config_file_of(
    committed_config_files_with_settings(settings, problems, config_failure),
  )
}

///|
/// Collects the committed project configuration files that contributed at
/// least one `kb` setting or problem, in committed-file precedence order.
fn committed_config_files_with_settings(
  settings : @packs.KbSettings,
  problems : ReadOnlyArray[@packs.SettingProblem],
  config_failure : (String, String)?,
) -> Array[String] {
  let raw_files : Array[String] = []
  for setting in settings.scopes {
    if setting.origin is Some(file) {
      push_unique_string(raw_files, file)
    }
  }
  for pair in settings.origins {
    if pair.1 is Setting(file~, ..) {
      push_unique_string(raw_files, file)
    }
  }
  for p in problems {
    if p.origin is Some(file) {
      push_unique_string(raw_files, file)
    }
  }
  if config_failure is Some((file, _)) {
    push_unique_string(raw_files, file)
  }
  // Order by `committed_project_config_files` precedence, then any remaining
  // custom names in code point order.
  let ordered : Array[String] = []
  for known in committed_project_config_files {
    if raw_files.contains(known) {
      ordered.push(known)
    }
  }
  let extra : Array[String] = []
  for f in raw_files {
    if !ordered.contains(f) {
      extra.push(f)
    }
  }
  extra.sort_by(code_point_compare)
  for f in extra {
    ordered.push(f)
  }
  ordered
}

///|
/// Pure assembly of a `WireRulePlanReply` for `scope` (`PolicyRoot` or a

///|
/// Immutable evaluation inputs shared across the phases of
/// `build_workspace_rule_plan`.
priv struct RulePlanEvalEnv {
  workspace : @app.WorkspaceId
  scope : @app.WireRuleScope
  root_plan : @packs.RulePlan
  sorted_bundles : Array[RulePlanBundleInput]
  lexicon : @ears.Lexicon?
  classifier_limits : @packs.RegoClassifierLimits
  clock : &@okf.Clock
  /// The inputs of the test cases of the rule packs (RUN-7).
  pack_tests : PackTestEnv
}

///|
/// Mutable accumulators threaded across the phases of
/// `build_workspace_rule_plan`. Keeping `env` and `state` separate keeps
/// struct-construction and call-site register pressure low on all native
/// targets (including Windows x86_64 debug).
priv struct RulePlanBuildState {
  all_bundle_ids : ReadOnlyArray[@app.SourceId]
  bundle_source_ids : Map[String, @app.SourceId]
  default_config_name : String
  problems : Array[@app.WireRulePlanProblem]
  omitted_test_keys : Array[String]
  remaining_rego_steps : Ref[Int64]
  policies : Array[@app.WirePolicy]
  seen_policy_keys : Map[String, Bool]
  root_source_keys : Map[String, String]
  bundle_source_keys : Map[String, String]
}

///|
fn RulePlanBuildState::new(
  all_bundle_ids : ReadOnlyArray[@app.SourceId],
  bundle_source_ids : Map[String, @app.SourceId],
  default_config_name : String,
  max_rego_test_steps : Int64,
) -> RulePlanBuildState {
  {
    all_bundle_ids,
    bundle_source_ids,
    default_config_name,
    problems: [],
    omitted_test_keys: [],
    remaining_rego_steps: Ref(max_rego_test_steps),
    policies: [],
    seen_policy_keys: Map([]),
    root_source_keys: Map([]),
    bundle_source_keys: Map([]),
  }
}

///|
priv struct RulePlanBuildCtx {
  env : RulePlanEvalEnv
  state : RulePlanBuildState
}

///|
fn RulePlanBuildCtx::bundle_plans_having(
  self : RulePlanBuildCtx,
  source_name : String,
) -> ReadOnlyArray[@app.SourceId] {
  let ids : Array[@app.SourceId] = []
  for b in self.env.sorted_bundles {
    if plan_has_source(b.plan, source_name) {
      ids.push(b.source)
    }
  }
  ReadOnlyArray::from_array(ids)
}

///|
fn collect_scope_problems(
  ctx : RulePlanBuildCtx,
  config_failure : (String, String)?,
  extra_problems : ArrayView[@app.WireRulePlanProblem],
  root_setting_problems : ArrayView[@packs.SettingProblem],
) -> Unit {
  if config_failure is Some((file, reason)) {
    push_unique_problem(ctx.state.problems, File(path=file, reason~))
  }
  for ep in extra_problems {
    push_unique_problem(ctx.state.problems, ep)
  }
  for sp in root_setting_problems {
    push_unique_problem(
      ctx.state.problems,
      Setting(
        path=sp.origin.unwrap_or(ctx.state.default_config_name),
        key=sp.key,
        message=sp.message,
      ),
    )
  }
  for b in ctx.env.sorted_bundles {
    let in_scope = match ctx.env.scope {
      PolicyRoot => true
      Bundle(source~) => b.source == source
    }
    if in_scope {
      if b.index_failed is Some(reason) {
        push_unique_problem(ctx.state.problems, File(path=b.index_rel, reason~))
      }
      for sp in b.own_problems {
        push_unique_problem(
          ctx.state.problems,
          Setting(path=b.index_rel, key=sp.key, message=sp.message),
        )
      }
    }
  }
}

///|
fn push_root_builtin_policy(
  ctx : RulePlanBuildCtx,
  base_key : String,
  name : String,
  kind : @app.WirePolicyKind,
  declared_rule_count : Int32,
  in_root_plan : Bool,
  in_bundle_plans : ReadOnlyArray[@app.SourceId],
) -> Unit {
  guard in_root_plan || !in_bundle_plans.is_empty() else { return }
  let key = unique_policy_key(ctx.state.seen_policy_keys, base_key)
  ctx.state.policies.push({
    key,
    name,
    kind,
    layer: PolicyRoot,
    declared_rule_count,
    change_count: None,
    files: None,
    rules_can_have_weight: true,
    replaces_scoring: [],
    in_root_plan,
    in_bundle_plans,
    file: None,
  })
}

///|
/// The number of rules that each built-in profile declares.
priv struct DeclaredRuleCounts {
  openspec : Int32
  openspec_quality : Int32
  product : Int32
  planning : Int32
}

///|
fn assemble_root_policies(
  ctx : RulePlanBuildCtx,
  config_files : Array[String],
  root_file_inputs : ArrayView[PolicyFileInput],
) -> DeclaredRuleCounts {
  // 2a. Policy root: Configuration
  let config_key = unique_policy_key(ctx.state.seen_policy_keys, "root:config")
  ctx.state.policies.push({
    key: config_key,
    name: ctx.state.default_config_name,
    kind: Configuration,
    layer: PolicyRoot,
    declared_rule_count: 0,
    change_count: Some(
      count_setting_changes_for_layer(ctx.env.root_plan, PolicyRoot),
    ),
    files: Some(ReadOnlyArray::from_array(config_files)),
    rules_can_have_weight: true,
    replaces_scoring: [],
    in_root_plan: true,
    in_bundle_plans: ctx.state.all_bundle_ids,
    file: None,
  })

  let openspec_profile = @openspec.OpenSpecProfile(lexicon?=ctx.env.lexicon)
  let openspec_declared = profile_declared_rule_count(openspec_profile)
  let openspec_quality_declared = profile_declared_rule_count(
    @openspec.OpenSpecQualityProfile(profile=openspec_profile),
  )
  let product_declared = profile_declared_rule_count(@product.ProductProfile())
  let planning_declared = profile_declared_rule_count(
    @planning.PlanningProfile(),
  )
  let dict_declared = profile_declared_rule_count(
    DictionaryProfile(findings=[], audited_paths=[]),
  )

  // 2b. Policy root: openspec, openspec-quality, product and planning (opt-in),
  // dictionary
  push_root_builtin_policy(
    ctx,
    "root:profile:openspec",
    "openspec",
    Profile,
    openspec_declared,
    plan_has_source(ctx.env.root_plan, "openspec"),
    ctx.bundle_plans_having("openspec"),
  )
  push_root_builtin_policy(
    ctx,
    "root:set:openspec-quality",
    "openspec-quality",
    BuiltInRuleSet,
    openspec_quality_declared,
    plan_has_source(ctx.env.root_plan, "openspec-quality"),
    ctx.bundle_plans_having("openspec-quality"),
  )
  push_root_builtin_policy(
    ctx,
    "root:profile:product",
    "product",
    Profile,
    product_declared,
    plan_has_source(ctx.env.root_plan, "product"),
    ctx.bundle_plans_having("product"),
  )
  push_root_builtin_policy(
    ctx,
    "root:profile:planning",
    "planning",
    Profile,
    planning_declared,
    plan_has_source(ctx.env.root_plan, "planning"),
    ctx.bundle_plans_having("planning"),
  )
  push_root_builtin_policy(
    ctx,
    "root:profile:dictionary",
    "dictionary",
    Profile,
    dict_declared,
    plan_has_source(ctx.env.root_plan, "dictionary"),
    ctx.bundle_plans_having("dictionary"),
  )

  // 2c. Built-in OKF rule sets present in any plan of the workspace.
  push_root_builtin_policy(
    ctx,
    "root:set:okf-v0.3",
    "okf-v0.3",
    BuiltInRuleSet,
    @knowledge.okf_v03_conformance().rules().length(),
    plan_has_source(ctx.env.root_plan, "okf-v0.3"),
    ctx.bundle_plans_having("okf-v0.3"),
  )
  push_root_builtin_policy(
    ctx,
    "root:set:okf-v0.2",
    "okf-v0.2",
    BuiltInRuleSet,
    @knowledge.okf_v02_conformance().rules().length(),
    plan_has_source(ctx.env.root_plan, "okf-v0.2"),
    ctx.bundle_plans_having("okf-v0.2"),
  )

  let adv_in_root = plan_has_source(ctx.env.root_plan, "okf-advisory") ||
    plan_has_source(ctx.env.root_plan, "advisory")
  let adv_in_bundles_arr : Array[@app.SourceId] = []
  for b in ctx.env.sorted_bundles {
    if plan_has_source(b.plan, "okf-advisory") ||
      plan_has_source(b.plan, "advisory") {
      adv_in_bundles_arr.push(b.source)
    }
  }
  push_root_builtin_policy(
    ctx,
    "root:set:advisory",
    "advisory",
    BuiltInRuleSet,
    @knowledge.advisory().rules().length(),
    adv_in_root,
    ReadOnlyArray::from_array(adv_in_bundles_arr),
  )

  // 2d. Policy root: Merge rules (from RulePlan::merge_rules()).
  let merge_key = unique_policy_key(ctx.state.seen_policy_keys, "root:merge")
  ctx.state.policies.push({
    key: merge_key,
    name: "merge",
    kind: MergeRules,
    layer: PolicyRoot,
    declared_rule_count: ctx.env.root_plan.merge_rules().length(),
    change_count: None,
    files: None,
    rules_can_have_weight: false,
    replaces_scoring: [],
    in_root_plan: true,
    in_bundle_plans: ctx.state.all_bundle_ids,
    file: None,
  })

  // 2e. Policy root: YAML rule packs and standalone Rego policies.
  for fin in root_file_inputs {
    let path = fin.path()
    let is_rego = fin.is_rego()
    let base_key = if is_rego {
      "root:rego:\{path}"
    } else {
      "root:pack:\{path}"
    }
    let key = unique_policy_key(ctx.state.seen_policy_keys, base_key)
    if !ctx.state.root_source_keys.contains(path) {
      ctx.state.root_source_keys[path] = key
    }
    let (declared_rule_count, wire_file) = evaluate_policy_file_input(
      key,
      fin,
      ctx.env.clock,
      ctx.state.remaining_rego_steps,
      ctx.state.problems,
      ctx.state.omitted_test_keys,
      ctx.env.pack_tests,
    )
    let kind : @app.WirePolicyKind = if is_rego { RegoPolicy } else { RulePack }
    ctx.state.policies.push({
      key,
      name: path,
      kind,
      layer: PolicyRoot,
      declared_rule_count,
      change_count: None,
      files: None,
      rules_can_have_weight: true,
      replaces_scoring: [],
      in_root_plan: true,
      in_bundle_plans: ctx.state.all_bundle_ids,
      file: Some(wire_file),
    })
  }
  {
    openspec: openspec_declared,
    openspec_quality: openspec_quality_declared,
    product: product_declared,
    planning: planning_declared,
  }
}

///|
fn assemble_bundle_and_gate_policies(
  ctx : RulePlanBuildCtx,
  declared : DeclaredRuleCounts,
) -> Unit {
  // 2f. Bundle layers (only bundles with `has_layer == true`, in `bundles` order).
  for b in ctx.env.sorted_bundles {
    if !b.has_layer {
      continue
    }
    let label_str = b.bundle.label().to_string()
    let bundle_layer = @packs.LayerOrigin::BundleLayer(b.bundle.label())
    let wire_layer : @app.WireRuleLayer = BundleLayer(label=label_str)
    let sid_str = b.source.to_string()
    let has_own_rule_settings = !b.own_settings.severities.is_empty() ||
      !b.own_settings.scopes.is_empty() ||
      !b.own_settings.weights.is_empty() ||
      !b.own_settings.disabled.is_empty()
    if has_own_rule_settings {
      let key = unique_policy_key(
        ctx.state.seen_policy_keys,
        "bundle:\{sid_str}:settings",
      )
      ctx.state.policies.push({
        key,
        name: b.index_rel,
        kind: BundleSettings,
        layer: wire_layer,
        declared_rule_count: 0,
        change_count: Some(
          count_setting_changes_for_layer(b.plan, bundle_layer),
        ),
        files: Some([b.index_rel]),
        rules_can_have_weight: false,
        replaces_scoring: [],
        in_root_plan: false,
        in_bundle_plans: [b.source],
        file: None,
      })
    }
    let mut file_idx = 0
    for src_ref in b.own_settings.uses {
      match src_ref {
        Builtin(OpenSpec) => {
          let key = unique_policy_key(
            ctx.state.seen_policy_keys,
            "bundle:\{sid_str}:profile:openspec",
          )
          let lookup = "\{label_str}\u{0}openspec"
          if !ctx.state.bundle_source_keys.contains(lookup) {
            ctx.state.bundle_source_keys[lookup] = key
          }
          ctx.state.policies.push({
            key,
            name: "openspec",
            kind: Profile,
            layer: wire_layer,
            declared_rule_count: declared.openspec,
            change_count: None,
            files: None,
            rules_can_have_weight: false,
            replaces_scoring: [],
            in_root_plan: false,
            in_bundle_plans: [b.source],
            file: None,
          })
        }
        Builtin(Product | Planning as profile) => {
          let name = profile.name()
          let key = unique_policy_key(
            ctx.state.seen_policy_keys,
            "bundle:\{sid_str}:profile:\{name}",
          )
          let lookup = "\{label_str}\u{0}\{name}"
          if !ctx.state.bundle_source_keys.contains(lookup) {
            ctx.state.bundle_source_keys[lookup] = key
          }
          ctx.state.policies.push({
            key,
            name,
            kind: Profile,
            layer: wire_layer,
            declared_rule_count: if profile is Planning {
              declared.planning
            } else {
              declared.product
            },
            change_count: None,
            files: None,
            rules_can_have_weight: false,
            replaces_scoring: [],
            in_root_plan: false,
            in_bundle_plans: [b.source],
            file: None,
          })
        }
        BuiltinRuleSet(OpenSpecQuality) => {
          let key = unique_policy_key(
            ctx.state.seen_policy_keys,
            "bundle:\{sid_str}:set:openspec-quality",
          )
          let lookup = "\{label_str}\u{0}openspec-quality"
          if !ctx.state.bundle_source_keys.contains(lookup) {
            ctx.state.bundle_source_keys[lookup] = key
          }
          ctx.state.policies.push({
            key,
            name: "openspec-quality",
            kind: BuiltInRuleSet,
            layer: wire_layer,
            declared_rule_count: declared.openspec_quality,
            change_count: None,
            files: None,
            rules_can_have_weight: false,
            replaces_scoring: [],
            in_root_plan: false,
            in_bundle_plans: [b.source],
            file: None,
          })
        }
        PackPath(path) => {
          let fin : PolicyFileInput = if file_idx < b.file_inputs.length() {
            let f = b.file_inputs[file_idx]
            file_idx += 1
            f
          } else {
            match b.file_inputs.iter().find_first(f => f.path() == path) {
              Some(f) => f
              None =>
                Unreadable(
                  path~,
                  is_rego=path.has_suffix(".rego"),
                  reason="file not loaded",
                )
            }
          }
          let is_rego = fin.is_rego()
          let base_key = if is_rego {
            "bundle:\{sid_str}:rego:\{path}"
          } else {
            "bundle:\{sid_str}:pack:\{path}"
          }
          let key = unique_policy_key(ctx.state.seen_policy_keys, base_key)
          let lookup = "\{label_str}\u{0}\{path}"
          if !ctx.state.bundle_source_keys.contains(lookup) {
            ctx.state.bundle_source_keys[lookup] = key
          }
          let (declared_rule_count, wire_file) = evaluate_policy_file_input(
            key,
            fin,
            ctx.env.clock,
            ctx.state.remaining_rego_steps,
            ctx.state.problems,
            ctx.state.omitted_test_keys,
            ctx.env.pack_tests,
          )
          let kind : @app.WirePolicyKind = if is_rego {
            RegoPolicy
          } else {
            RulePack
          }
          let replaces_scoring = replaced_scoring_for_bundle_source(
            b.plan,
            bundle_layer,
            path,
          )
          ctx.state.policies.push({
            key,
            name: path,
            kind,
            layer: wire_layer,
            declared_rule_count,
            change_count: None,
            files: None,
            rules_can_have_weight: false,
            replaces_scoring,
            in_root_plan: false,
            in_bundle_plans: [b.source],
            file: Some(wire_file),
          })
        }
      }
    }
  }

  // 2g. Gate policy
  let gates_key = unique_policy_key(ctx.state.seen_policy_keys, "root:gates")
  ctx.state.policies.push({
    key: gates_key,
    name: "mc.gates",
    kind: GatePolicy,
    layer: PolicyRoot,
    declared_rule_count: 0,
    change_count: None,
    files: None,
    rules_can_have_weight: false,
    replaces_scoring: [],
    in_root_plan: true,
    in_bundle_plans: ctx.state.all_bundle_ids,
    file: None,
  })
}

///|
fn record_scope_finding(
  ctx : RulePlanBuildCtx,
  findings_by_rule : Map[String, Array[@app.WireRuleFinding]],
  eval_plan : @packs.RulePlan,
  bundle_opt : @okf.Bundle?,
  evaluated_in : @app.WireRuleScope,
  fallback_cfg : String,
  f : @knowledge.Finding,
) -> Unit {
  guard lookup_planned_rule_in(eval_plan, f.rule) is Some(planned) else {
    return
  }
  let pkey = policy_key_for_planned_rule(
    planned,
    ctx.state.root_source_keys,
    ctx.state.bundle_source_ids,
    ctx.state.bundle_source_keys,
  )
  let group_key = "\{pkey}\u{0}\{planned.name.to_string()}"
  let wire_f : @app.WireRuleFinding = {
    subject: finding_subject_to_wire(f, bundle_opt, eval_plan, fallback_cfg),
    line: f.line,
    evaluated_in,
    severity: rule_severity_to_wire(f.severity),
    message: f.message,
    // The points that a scorecard takes for the finding.
    points: @scoring.finding_points(planned, f).to_decimal(),
  }
  match findings_by_rule.get(group_key) {
    Some(arr) => arr.push(wire_f)
    None => findings_by_rule[group_key] = [wire_f]
  }
}

///|
fn evaluate_bundle_scope_findings(
  ctx : RulePlanBuildCtx,
  b : RulePlanBundleInput,
  view_cache : Map[String, (@text.DocumentText, @view.ResourceView)],
  findings_by_rule : Map[String, Array[@app.WireRuleFinding]],
  root_non_doc_counts : Map[String, Int32]?,
) -> Unit {
  let lookup_view = (bnd : @okf.Bundle, doc : @okf.Document) => {
    let rel = doc.store_path().to_string()
    build_or_get_rule_plan_view(
      designs?=b.designs,
      ctx.env.workspace,
      rel,
      doc.text(),
      b.plan,
      Some(bnd),
      Some(doc),
      ctx.env.lexicon,
      ctx.env.classifier_limits,
      view_cache,
    ).1
  }
  let b_val = b.plan.validate_with_selections(
    @okf.Knowledge([b.bundle]),
    ctx.env.clock,
    views=lookup_view,
  )
  let eval_scope : @app.WireRuleScope = Bundle(source=b.source)
  let remaining_root_skip = root_non_doc_counts.map(m => m.copy())
  for f in b_val.report().findings() {
    if remaining_root_skip is Some(skip_map) &&
      is_non_document_subject(f.subject) {
      let k = non_doc_dedup_key(f)
      let rem = skip_map.get(k).unwrap_or(0)
      if rem > 0 {
        skip_map[k] = rem - 1
        continue
      }
    }
    record_scope_finding(
      ctx,
      findings_by_rule,
      b.plan,
      Some(b.bundle),
      eval_scope,
      b.index_rel,
      f,
    )
  }
}

///|
fn evaluate_scope_findings(
  ctx : RulePlanBuildCtx,
  target_bundle : RulePlanBundleInput?,
  stray_docs : ArrayView[(String, String)],
  precomputed_views : Map[String, (@text.DocumentText, @view.ResourceView)]?,
) -> Map[String, Array[@app.WireRuleFinding]] {
  let view_cache : Map[String, (@text.DocumentText, @view.ResourceView)] = Map([])
  if precomputed_views is Some(pre) {
    for rel, pair in pre {
      view_cache[rel] = pair
    }
  }
  let findings_by_rule : Map[String, Array[@app.WireRuleFinding]] = Map([])
  match target_bundle {
    None => {
      // PolicyRoot scope: evaluate root_plan once against stray documents plus
      // deduplicated root_plan non-document findings, then each bundle plan.
      let stray_paths : Array[@okf.StorePath] = []
      let stray_entries : Array[
        (@okf.StorePath, @view.ResourceView, @text.DocumentText),
      ] = []
      for pair in stray_docs {
        let (rel, raw_text) = pair
        let (text, view) = build_or_get_rule_plan_view(
          ctx.env.workspace,
          rel,
          raw_text,
          ctx.env.root_plan,
          None,
          None,
          ctx.env.lexicon,
          ctx.env.classifier_limits,
          view_cache,
        )
        if (Some(@okf.StorePath(rel)) catch { _ => None }) is Some(sp) {
          stray_paths.push(sp)
          stray_entries.push((sp, view, text))
        }
      }
      let root_knowledge = @okf.Knowledge([], strays=stray_paths[:])
      let root_val = ctx.env.root_plan.validate_with_selections(
        root_knowledge,
        ctx.env.clock,
        strays=stray_entries[:],
      )
      let root_non_doc_counts : Map[String, Int32] = Map([])
      for f in root_val.report().findings() {
        if is_non_document_subject(f.subject) {
          let k = non_doc_dedup_key(f)
          root_non_doc_counts[k] = root_non_doc_counts.get(k).unwrap_or(0) + 1
        }
        record_scope_finding(
          ctx,
          findings_by_rule,
          ctx.env.root_plan,
          None,
          PolicyRoot,
          ctx.state.default_config_name,
          f,
        )
      }
      for b in ctx.env.sorted_bundles {
        evaluate_bundle_scope_findings(
          ctx,
          b,
          view_cache,
          findings_by_rule,
          Some(root_non_doc_counts),
        )
      }
    }
    Some(b) =>
      evaluate_bundle_scope_findings(ctx, b, view_cache, findings_by_rule, None)
  }
  findings_by_rule
}

///|
fn push_wire_planned_rule(
  ctx : RulePlanBuildCtx,
  findings_by_rule : Map[String, Array[@app.WireRuleFinding]],
  wire_rules : Array[@app.WirePlannedRule],
  rule : @packs.PlannedRule,
) -> Unit {
  let pkey = policy_key_for_planned_rule(
    rule,
    ctx.state.root_source_keys,
    ctx.state.bundle_source_ids,
    ctx.state.bundle_source_keys,
  )
  // Ensure policy key exists in `policies` (defensive fallback for custom
  // unit-test plans that pass an ad-hoc built-in RuleSet).
  if !ctx.state.seen_policy_keys.contains(pkey) {
    ctx.state.seen_policy_keys[pkey] = true
    ctx.state.policies.push({
      key: pkey,
      name: rule.source,
      kind: BuiltInRuleSet,
      layer: rule_layer_to_wire(rule.defined_in),
      declared_rule_count: 1,
      change_count: None,
      files: None,
      rules_can_have_weight: rule.defined_in is PolicyRoot,
      replaces_scoring: [],
      in_root_plan: ctx.env.scope is PolicyRoot,
      in_bundle_plans: match ctx.env.scope {
        PolicyRoot => []
        Bundle(source~) => [source]
      },
      file: None,
    })
  }
  let group_key = "\{pkey}\u{0}\{rule.name.to_string()}"
  let all_findings = match findings_by_rule.get(group_key) {
    Some(arr) => {
      let sorted = arr.copy()
      sorted.sort_by(compare_wire_finding)
      sorted
    }
    None => []
  }
  let finding_count = all_findings.length()
  let cap = if finding_count < @app.max_rule_findings {
    finding_count
  } else {
    @app.max_rule_findings
  }
  let capped : Array[@app.WireRuleFinding] = []
  for i in 0..<cap {
    capped.push(all_findings[i])
  }
  wire_rules.push(
    planned_rule_to_wire(
      rule,
      policy_key=pkey,
      finding_count~,
      findings=ReadOnlyArray::from_array(capped),
    ),
  )
}

///|
/// Policy-root inputs for `build_workspace_rule_plan`: the root plan,
/// committed settings, root setting/config problems, extra shell problems,
/// and policy file snapshots.
pub struct RulePlanRootInput {
  plan : @packs.RulePlan
  settings : @packs.KbSettings
  setting_problems : ReadOnlyArray[@packs.SettingProblem]
  config_failure : (String, String)?
  extra_problems : ReadOnlyArray[@app.WireRulePlanProblem]
  file_inputs : ReadOnlyArray[PolicyFileInput]
}

///|
/// Constructs a `RulePlanRootInput`.
pub fn RulePlanRootInput::RulePlanRootInput(
  plan~ : @packs.RulePlan,
  settings~ : @packs.KbSettings = @packs.KbSettings::empty(),
  setting_problems~ : ReadOnlyArray[@packs.SettingProblem] = [],
  config_failure? : (String, String),
  extra_problems~ : ReadOnlyArray[@app.WireRulePlanProblem] = [],
  file_inputs~ : ReadOnlyArray[PolicyFileInput] = [],
) -> RulePlanRootInput {
  {
    plan,
    settings,
    setting_problems,
    config_failure,
    extra_problems,
    file_inputs,
  }
}

///|
/// Optional evaluation inputs and limits for `build_workspace_rule_plan`.
pub struct RulePlanEvalOptions {
  lexicon : @ears.Lexicon?
  precomputed_views : Map[String, (@text.DocumentText, @view.ResourceView)]?
  classifier_limits : @packs.RegoClassifierLimits
  limits : RulePlanLimits
  clock : &@okf.Clock
  /// The extensions of the test cases of the rule packs (RUN-7). The shell gives the
  /// source of the extensions that it read for the request.
  test_extensions : @packs.ExtensionSource
}

///|
/// Constructs a `RulePlanEvalOptions`.
pub fn RulePlanEvalOptions::RulePlanEvalOptions(
  lexicon? : @ears.Lexicon,
  precomputed_views? : Map[String, (@text.DocumentText, @view.ResourceView)],
  classifier_limits~ : @packs.RegoClassifierLimits = @packs.RegoClassifierLimits::default(),
  limits~ : RulePlanLimits = RulePlanLimits::default(),
  clock~ : &@okf.Clock = @okf.FixedClock(
    @okf.Instant::parse("2026-01-01T00:00:00Z").unwrap(),
  ),
  test_extensions~ : @packs.ExtensionSource = @packs.ExtensionSource::none(),
) -> RulePlanEvalOptions {
  {
    lexicon,
    precomputed_views,
    classifier_limits,
    limits,
    clock,
    test_extensions,
  }
}

///|
/// Pure core assembly of `read_rule_plan` for one scope (`PolicyRoot` or one
/// workspace-tree `Bundle`) from pre-loaded rule plans, policy file snapshots,
/// live gate policy, and work limits (SRV-1 through SRV-6).
///
/// Raises `RulePlanScopeError::UnknownBundleScope` when a `Bundle(source~)`
/// scope does not match any entry in `bundles`.
pub fn build_workspace_rule_plan(
  workspace~ : @app.WorkspaceId,
  scope~ : @app.WireRuleScope,
  root~ : RulePlanRootInput,
  gates~ : @app.WireGatePolicy,
  bundles~ : ReadOnlyArray[RulePlanBundleInput] = [],
  stray_docs~ : ReadOnlyArray[(String, String)] = [],
  options~ : RulePlanEvalOptions = RulePlanEvalOptions(),
) -> @app.WireRulePlanReply raise RulePlanScopeError {
  // 1. Sort workspace-tree bundles by location key in code point order (SRV-1).
  let sorted_bundles : Array[RulePlanBundleInput] = bundles.iter().collect()
  sorted_bundles.sort_by((a, b) => {
    code_point_compare(
      bundle_location_key(a.root_rel),
      bundle_location_key(b.root_rel),
    )
  })
  let target_bundle : RulePlanBundleInput? = match scope {
    PolicyRoot => None
    Bundle(source~) =>
      match sorted_bundles.iter().find_first(b => b.source == source) {
        Some(b) => Some(b)
        None => raise UnknownBundleScope(source~)
      }
  }
  let wire_bundles : Array[@app.WireRuleBundle] = sorted_bundles.map(b => {
    source: b.source,
    location: bundle_location_key(b.root_rel),
    label: b.bundle.label().to_string(),
    has_layer: b.has_layer,
  })
  let bundle_source_ids : Map[String, @app.SourceId] = Map([])
  for b in sorted_bundles {
    bundle_source_ids[b.bundle.label().to_string()] = b.source
  }
  let config_files = committed_config_files_with_settings(
    root.settings,
    root.setting_problems,
    root.config_failure,
  )
  let default_config_name = default_config_file_of(config_files)
  let env : RulePlanEvalEnv = {
    workspace,
    scope,
    root_plan: root.plan,
    sorted_bundles,
    lexicon: options.lexicon,
    classifier_limits: options.classifier_limits,
    clock: options.clock,
    pack_tests: PackTestEnv::new(
      options.test_extensions,
      options.classifier_limits,
      options.limits.max_extension_loads(),
    ),
  }
  let state = RulePlanBuildState::new(
    ReadOnlyArray::from_array(wire_bundles.map(b => b.source)),
    bundle_source_ids,
    default_config_name,
    options.limits.max_rego_test_steps(),
  )
  let ctx : RulePlanBuildCtx = { env, state, }

  // 2. Collect problems and assemble the workspace-wide policy list (SRV-3, SRV-4).
  collect_scope_problems(
    ctx,
    root.config_failure,
    root.extra_problems[:],
    root.setting_problems[:],
  )
  let declared = assemble_root_policies(ctx, config_files, root.file_inputs[:])
  assemble_bundle_and_gate_policies(ctx, declared)

  // 3. Scope plan merge problems and merge issues (SRV-4, LIB-1).
  let scope_plan : @packs.RulePlan = match target_bundle {
    Some(b) => b.plan
    None => root.plan
  }
  for mp in scope_plan.problems() {
    push_unique_problem(ctx.state.problems, merge_problem_to_wire(mp))
  }
  for pair in scope_plan.issues() {
    push_unique_problem(
      ctx.state.problems,
      Merge(rule=pair.0.to_string(), message=pair.1.message),
    )
  }
  // A used extension that is unavailable or has no declaration is a problem of the rule
  // plan of the scope. The path names the extension, and the reason says why.
  for problem in scope_plan.unusable_extensions() {
    let named = @packs.PlanProblem::of_extension(problem)
    push_unique_problem(
      ctx.state.problems,
      File(path=named.file, reason=named.reason),
    )
  }

  // 4. Evaluate live findings for the requested scope (Task 4.2, SRV-2).
  let findings_by_rule = evaluate_scope_findings(
    ctx,
    target_bundle,
    stray_docs[:],
    options.precomputed_views,
  )

  // 5. Assemble rules in merge order: merge_rules FIRST, then plan rules.
  let wire_rules : Array[@app.WirePlannedRule] = []
  for mr in scope_plan.merge_rules() {
    push_wire_planned_rule(ctx, findings_by_rule, wire_rules, mr)
  }
  for r in scope_plan.rules() {
    push_wire_planned_rule(ctx, findings_by_rule, wire_rules, r)
  }

  let base_plan : @app.WorkspaceRulePlan = {
    scope,
    bundles: ReadOnlyArray::from_array(wire_bundles),
    policies: ReadOnlyArray::from_array(ctx.state.policies),
    rules: ReadOnlyArray::from_array(wire_rules),
    gates,
    problems: ReadOnlyArray::from_array(ctx.state.problems),
    completeness: make_completeness(ctx.state.omitted_test_keys, false),
  }
  enforce_reply_size_limit(
    base_plan,
    ctx.state.omitted_test_keys,
    options.limits.max_reply_bytes(),
  )
}
