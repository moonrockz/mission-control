// Pure state, projection, selection reconciliation, and keyboard navigation
// for the `Rules` view of the Knowledge perspective (`read_rule_plan`,
// UI-1 to UI-6, VIEW-1 to VIEW-12).

///|
/// Error raised when a raw string cannot form a `PolicyKey`.
#derive(Eq, Debug)
pub suberror PolicyKeyError {
  Empty
  ContainsControlChar(String)
}

///|
pub extend PolicyKeyError with Eq::{equal, not_equal}

///|
pub extend PolicyKeyError with @debug.Debug::{to_repr}

///|
/// Stable key identifying one policy entry across all scopes of a workspace
/// rule plan reply (SRV-3, UI-2).
#derive(Eq, Debug)
pub struct PolicyKey {
  priv value : String
}

///|
pub extend PolicyKey with Eq::{equal, not_equal}

///|
pub extend PolicyKey with @debug.Debug::{to_repr}

///|
/// Parses a non-empty policy key without control characters.
pub fn PolicyKey::PolicyKey(raw : String) -> PolicyKey raise PolicyKeyError {
  guard !raw.trim().is_empty() else { raise Empty }
  guard !has_control_char(raw) else { raise ContainsControlChar(raw) }
  { value: raw, }
}

///|
/// Parses a `PolicyKey` from a decoded wire value, returning `None` when blank
/// or containing control characters.
pub fn PolicyKey::of_wire(raw : String) -> PolicyKey? {
  Some(PolicyKey(raw)) catch {
    _ => None
  }
}

///|
/// Returns the raw policy key string.
pub fn PolicyKey::as_str(self : PolicyKey) -> String {
  self.value
}

///|
/// Error raised when a raw string cannot form a `RuleName`.
#derive(Eq, Debug)
pub suberror RuleNameError {
  Empty
  ContainsControlChar(String)
}

///|
pub extend RuleNameError with Eq::{equal, not_equal}

///|
pub extend RuleNameError with @debug.Debug::{to_repr}

///|
/// Validated name identifying one rule in a rule plan (UI-2).
#derive(Eq, Debug)
pub struct RuleName {
  priv value : String
}

///|
pub extend RuleName with Eq::{equal, not_equal}

///|
pub extend RuleName with @debug.Debug::{to_repr}

///|
/// Parses a non-empty rule name without control characters.
pub fn RuleName::RuleName(raw : String) -> RuleName raise RuleNameError {
  guard !raw.trim().is_empty() else { raise Empty }
  guard !has_control_char(raw) else { raise ContainsControlChar(raw) }
  { value: raw, }
}

///|
/// Parses a `RuleName` from a decoded wire value, returning `None` when blank
/// or containing control characters.
pub fn RuleName::of_wire(raw : String) -> RuleName? {
  Some(RuleName(raw)) catch {
    _ => None
  }
}

///|
/// Returns the raw rule name string.
pub fn RuleName::as_str(self : RuleName) -> String {
  self.value
}

///|
/// Error raised when a raw string cannot form a `GateName`.
#derive(Eq, Debug)
pub suberror GateNameError {
  Empty
  ContainsControlChar(String)
}

///|
pub extend GateNameError with Eq::{equal, not_equal}

///|
pub extend GateNameError with @debug.Debug::{to_repr}

///|
/// Validated name identifying one gate in a gate policy (UI-2).
#derive(Eq, Debug)
pub struct GateName {
  priv value : String
}

///|
pub extend GateName with Eq::{equal, not_equal}

///|
pub extend GateName with @debug.Debug::{to_repr}

///|
/// Parses a non-empty gate name without control characters.
pub fn GateName::GateName(raw : String) -> GateName raise GateNameError {
  guard !raw.trim().is_empty() else { raise Empty }
  guard !has_control_char(raw) else { raise ContainsControlChar(raw) }
  { value: raw, }
}

///|
/// Parses a `GateName` from a decoded wire value, returning `None` when blank
/// or containing control characters.
pub fn GateName::of_wire(raw : String) -> GateName? {
  Some(GateName(raw)) catch {
    _ => None
  }
}

///|
/// Returns the raw gate name string.
pub fn GateName::as_str(self : GateName) -> String {
  self.value
}

///|
/// Plain-English notice shown when the UI cannot decode a `read_rule_plan`
/// reply (UI-2). Names the command and asks the user to load the page again.
pub fn rule_plan_decode_notice() -> String {
  "Could not read the reply of read_rule_plan. Load the page again."
}

///|
/// Loading state of `read_rule_plan` for one `(workspace, scope)` pair (UI-2).
#derive(Eq, Debug)
pub(all) enum RulePlanLoad {
  RulePlanLoading
  RulePlanReady(@app.WorkspaceRulePlan)
  RulePlanTooLarge(
    limit_bytes~ : Int64,
    size_bytes~ : Int64,
    policies~ : Int32,
    rules~ : Int32,
  )
  RulePlanRefused(String)
  RulePlanUndecodable
}

///|
pub extend RulePlanLoad with Eq::{equal, not_equal}

///|
pub extend RulePlanLoad with @debug.Debug::{to_repr}

///|
/// Selected policy entry in the `Rules` view policy list (UI-2).
#derive(Eq, Debug)
pub(all) enum PolicyChoice {
  AllRules
  Policy(PolicyKey)
}

///|
pub extend PolicyChoice with Eq::{equal, not_equal}

///|
pub extend PolicyChoice with @debug.Debug::{to_repr}

///|
/// Active filter chip in the `Rules` view rule list (UI-2, VIEW-12).
#derive(Eq, Debug)
pub(all) enum RuleFilter {
  AnyRule
  ScoringRules
  ChangedRules
  WithDefinitionRules
  InactiveRules
}

///|
pub extend RuleFilter with Eq::{equal, not_equal}

///|
pub extend RuleFilter with @debug.Debug::{to_repr}

///|
/// Returns all five rule filter chips in display order.
pub fn RuleFilter::all() -> ReadOnlyArray[RuleFilter] {
  [AnyRule, ScoringRules, ChangedRules, WithDefinitionRules, InactiveRules]
}

///|
/// Returns the visible chip label for a rule filter.
pub fn RuleFilter::label(self : RuleFilter) -> String {
  match self {
    AnyRule => "All"
    ScoringRules => "Scoring"
    ChangedRules => "Changed"
    WithDefinitionRules => "With definition"
    InactiveRules => "Not active"
  }
}

///|
/// Active detail tab in the `Rules` view rule detail pane (UI-2).
#derive(Eq, Debug)
pub(all) enum RuleTab {
  RuleTab
  DefinitionTab
  LayersTab
  FindingsTab
}

///|
pub extend RuleTab with Eq::{equal, not_equal}

///|
pub extend RuleTab with @debug.Debug::{to_repr}

///|
/// Returns all four rule detail tabs in display order.
pub fn RuleTab::all() -> ReadOnlyArray[RuleTab] {
  [RuleTab, DefinitionTab, LayersTab, FindingsTab]
}

///|
/// Returns the visible rule detail tabs for a rule, including `DefinitionTab`
/// only when `has_definition` is true.
pub fn RuleTab::for_rule(has_definition~ : Bool) -> ReadOnlyArray[RuleTab] {
  if has_definition {
    [RuleTab, DefinitionTab, LayersTab, FindingsTab]
  } else {
    [RuleTab, LayersTab, FindingsTab]
  }
}

///|
/// Maps `self` to a visible tab for a rule (`DefinitionTab` falls back to
/// `RuleTab` when the rule has no declarative definition).
pub fn RuleTab::effective(self : RuleTab, has_definition~ : Bool) -> RuleTab {
  if self is DefinitionTab && !has_definition {
    RuleTab
  } else {
    self
  }
}

///|
/// Returns the base label for a rule detail tab.
pub fn RuleTab::label(self : RuleTab) -> String {
  match self {
    RuleTab => "Rule"
    DefinitionTab => "Definition"
    LayersTab => "Layers"
    FindingsTab => "Findings"
  }
}

///|
/// Returns the next tab when pressing an arrow, Home, or End key in the detail
/// tab list (UI-3).
pub fn RuleTab::move_tab(
  self : RuleTab,
  key : String,
  has_definition~ : Bool = false,
) -> RuleTab? {
  let tabs = RuleTab::for_rule(has_definition~)
  let current = self.effective(has_definition~)
  let len = tabs.length()
  let idx = tabs.search(current).unwrap_or(0)
  match key {
    "ArrowRight" => Some(tabs[(idx + 1) % len])
    "ArrowLeft" => Some(tabs[(idx + len - 1) % len])
    "Home" => Some(tabs[0])
    "End" => Some(tabs[len - 1])
    _ => None
  }
}

///|
/// Active detail tab in the `Rules` view gate detail pane (`mc.gates`).
#derive(Eq, Debug)
pub(all) enum GateTab {
  GateInfoTab
  GateDefinitionTab
}

///|
pub extend GateTab with Eq::{equal, not_equal}

///|
pub extend GateTab with @debug.Debug::{to_repr}

///|
/// Returns both gate detail tabs in display order.
pub fn GateTab::all() -> ReadOnlyArray[GateTab] {
  [GateInfoTab, GateDefinitionTab]
}

///|
/// Returns the visible label for a gate detail tab.
pub fn GateTab::label(self : GateTab) -> String {
  match self {
    GateInfoTab => "Gate"
    GateDefinitionTab => "Definition"
  }
}

///|
/// Returns the next gate detail tab for arrow, Home, or End keys.
pub fn GateTab::move_tab(self : GateTab, key : String) -> GateTab? {
  match key {
    "ArrowRight" | "ArrowLeft" =>
      Some(
        match self {
          GateInfoTab => GateDefinitionTab
          GateDefinitionTab => GateInfoTab
        },
      )
    "Home" => Some(GateInfoTab)
    "End" => Some(GateDefinitionTab)
    _ => None
  }
}

///|
/// Cache key identifying one on-demand `read_rule_definition` entry.
#derive(Eq, Debug)
pub struct RuleDefinitionCacheKey {
  workspace : @app.WorkspaceId
  target : @app.WireRuleDefinitionTarget
}

///|
pub extend RuleDefinitionCacheKey with Eq::{equal, not_equal}

///|
pub extend RuleDefinitionCacheKey with @debug.Debug::{to_repr}

///|
/// On-demand loading state of `read_rule_definition` for one rule or gate.
#derive(Eq, Debug)
pub(all) enum RuleDefinitionLoad {
  RuleDefinitionLoading
  RuleDefinitionReady(@app.WireRuleDefinitionReply)
  RuleDefinitionRefused(String)
  RuleDefinitionUndecodable
}

///|
pub extend RuleDefinitionLoad with Eq::{equal, not_equal}

///|
pub extend RuleDefinitionLoad with @debug.Debug::{to_repr}

///|
/// Identity of one selected rule in a rule plan (policy key and rule name).
#derive(Eq, Debug)
pub struct SelectedRule {
  policy : PolicyKey
  name : RuleName
}

///|
pub extend SelectedRule with Eq::{equal, not_equal}

///|
pub extend SelectedRule with @debug.Debug::{to_repr}

///|
/// Constructs a `SelectedRule` from a policy key and rule name.
pub fn SelectedRule::SelectedRule(
  policy~ : PolicyKey,
  name~ : RuleName,
) -> SelectedRule {
  { policy, name, }
}

///|
/// Parses a `SelectedRule` from a planned wire rule, returning `None` when
/// either the policy key or rule name is invalid.
pub fn SelectedRule::of_rule(rule : @app.WirePlannedRule) -> SelectedRule? {
  match (PolicyKey::of_wire(rule.policy), RuleName::of_wire(rule.name)) {
    (Some(policy), Some(name)) => Some({ policy, name, })
    _ => None
  }
}

///|
/// Reports whether this identity refers to `rule`.
pub fn SelectedRule::matches(
  self : SelectedRule,
  rule : @app.WirePlannedRule,
) -> Bool {
  self.policy.as_str() == rule.policy && self.name.as_str() == rule.name
}

///|
/// Which listbox in the `Rules` view currently holds keyboard focus (UI-3).
#derive(Eq, Debug)
pub(all) enum RulesListFocus {
  NoRulesListFocus
  PolicyListFocus
  RuleListFocus
}

///|
pub extend RulesListFocus with Eq::{equal, not_equal}

///|
pub extend RulesListFocus with @debug.Debug::{to_repr}

///|
/// Key identifying one cached `(workspace, scope)` rule plan entry.
#derive(Eq, Debug)
pub struct RulePlanScopeKey {
  workspace : @app.WorkspaceId
  scope : @app.WireRuleScope
}

///|
pub extend RulePlanScopeKey with Eq::{equal, not_equal}

///|
pub extend RulePlanScopeKey with @debug.Debug::{to_repr}

///|
/// Counts shown on the five filter chips of the `Rules` view rule list.
#derive(Eq, Debug)
pub struct RuleChipCounts {
  all : Int32
  scoring : Int32
  changed : Int32
  with_definition : Int32
  inactive : Int32
}

///|
pub extend RuleChipCounts with Eq::{equal, not_equal}

///|
pub extend RuleChipCounts with @debug.Debug::{to_repr}

///|
/// Returns the count corresponding to `filter`.
pub fn RuleChipCounts::for_filter(
  self : RuleChipCounts,
  filter : RuleFilter,
) -> Int32 {
  match filter {
    AnyRule => self.all
    ScoringRules => self.scoring
    ChangedRules => self.changed
    WithDefinitionRules => self.with_definition
    InactiveRules => self.inactive
  }
}

///|
/// Result of projecting a workspace rule plan through a `PolicyChoice` and
/// `RuleFilter`: visible rows in merge order and the matching chip counts.
#derive(Eq, Debug)
pub struct RuleListProjection {
  rows : ReadOnlyArray[@app.WirePlannedRule]
  counts : RuleChipCounts
}

///|
pub extend RuleListProjection with Eq::{equal, not_equal}

///|
pub extend RuleListProjection with @debug.Debug::{to_repr}

///|
/// One named section group in the `Rules` view policy list and narrow picker.
#derive(Eq, Debug)
pub struct PolicyGroup {
  id : String
  label : String
  policies : ReadOnlyArray[@app.WirePolicy]
}

///|
pub extend PolicyGroup with Eq::{equal, not_equal}

///|
pub extend PolicyGroup with @debug.Debug::{to_repr}

///|
/// Reports whether `rule` is a scoring rule under the rubric predicate: active
/// with an effective weight above zero (UI-2).
pub fn is_scoring_rule(rule : @app.WirePlannedRule) -> Bool {
  rule.state is Active && rule.weight > @numerics.Decimal::zero()
}

///|
/// Reports whether `rule` belongs in the `Changed` chip: at least one step
/// change came from a `Setting` (applied or refused) or is a `Replaces` /
/// `ReplacedBy` change (applied, refused, or not applied). `RuleDefinition`
/// marks (`overridable`, `trust-lower-facts`) and `Default` marks do not count
/// (VIEW-12).
pub fn is_changed_rule(rule : @app.WirePlannedRule) -> Bool {
  for step in rule.steps {
    for sc in step.changes {
      if sc.source is Setting(..) ||
        sc.change is (Replaces(..) | ReplacedBy(..)) {
        return true
      }
    }
  }
  false
}

///|
/// Reports whether `rule` has a viewable declarative YAML or Rego definition.
pub fn is_rule_with_definition(rule : @app.WirePlannedRule) -> Bool {
  rule.definition_kind is Some(_)
}

///|
/// Reports whether `rule` is turned off or replaced (not active).
pub fn is_inactive_rule(rule : @app.WirePlannedRule) -> Bool {
  !(rule.state is Active)
}

///|
/// Reports whether the merge refused a replacement involving `rule`.
pub fn rule_has_refused_replacement(rule : @app.WirePlannedRule) -> Bool {
  for step in rule.steps {
    for sc in step.changes {
      if sc.change is (Replaces(..) | ReplacedBy(..)) && sc.result is Refused(_) {
        return true
      }
    }
  }
  false
}

///|
/// Reports whether `rule` has a `Setting` change in `layer`.
fn rule_has_setting_in_layer(
  rule : @app.WirePlannedRule,
  layer : @app.WireRuleLayer,
) -> Bool {
  for step in rule.steps {
    if step.layer == layer {
      for sc in step.changes {
        if sc.source is Setting(..) {
          return true
        }
      }
    }
  }
  false
}

///|
/// Reports whether `filter` matches `rule`.
pub fn RuleFilter::matches(
  self : RuleFilter,
  rule : @app.WirePlannedRule,
) -> Bool {
  match self {
    AnyRule => true
    ScoringRules => is_scoring_rule(rule)
    ChangedRules => is_changed_rule(rule)
    WithDefinitionRules => is_rule_with_definition(rule)
    InactiveRules => is_inactive_rule(rule)
  }
}

///|
/// Returns the base rules (in merge order) that belong to `choice` in `plan`.
fn base_rules_for_choice(
  plan : @app.WorkspaceRulePlan,
  choice : PolicyChoice,
) -> Array[@app.WirePlannedRule] {
  match choice {
    AllRules => plan.rules.iter().collect()
    Policy(key) =>
      match plan.policies.iter().find_first(p => p.key == key.as_str()) {
        None => []
        Some(policy) =>
          match policy.kind {
            Configuration =>
              plan.rules
              .iter()
              .filter(r => rule_has_setting_in_layer(r, PolicyRoot))
              .collect()
            BundleSettings =>
              plan.rules
              .iter()
              .filter(r => rule_has_setting_in_layer(r, policy.layer))
              .collect()
            GatePolicy => []
            Profile | BuiltInRuleSet | MergeRules | RulePack | RegoPolicy =>
              plan.rules.iter().filter(r => r.policy == policy.key).collect()
          }
      }
  }
}

///|
/// Computes the visible rule rows and all five filter chip counts in a single
/// pure pass so counts and rows can never disagree (UI-2, VIEW-12).
pub fn project_rule_list(
  plan : @app.WorkspaceRulePlan,
  choice : PolicyChoice,
  filter : RuleFilter,
) -> RuleListProjection {
  let base = base_rules_for_choice(plan, choice)
  let rows : Array[@app.WirePlannedRule] = []
  let mut all = 0
  let mut scoring = 0
  let mut changed = 0
  let mut with_definition = 0
  let mut inactive = 0
  for rule in base {
    all += 1
    if is_scoring_rule(rule) {
      scoring += 1
    }
    if is_changed_rule(rule) {
      changed += 1
    }
    if is_rule_with_definition(rule) {
      with_definition += 1
    }
    if is_inactive_rule(rule) {
      inactive += 1
    }
    if filter.matches(rule) {
      rows.push(rule)
    }
  }
  {
    rows: ReadOnlyArray::from_array(rows[:]),
    counts: { all, scoring, changed, with_definition, inactive, },
  }
}

///|
/// Groups the policies of `plan` in canonical display order: `Policy root`,
/// one group per bundle with a bundle layer (in `plan.bundles` order), and
/// `Gates` (UI-1, UI-4).
pub fn policy_groups(
  plan : @app.WorkspaceRulePlan,
) -> ReadOnlyArray[PolicyGroup] {
  let groups : Array[PolicyGroup] = []
  let root_policies : Array[@app.WirePolicy] = []
  let gate_policies : Array[@app.WirePolicy] = []
  let bundle_policies : Array[@app.WirePolicy] = []
  for p in plan.policies {
    if p.kind is GatePolicy {
      gate_policies.push(p)
    } else if p.layer is PolicyRoot {
      root_policies.push(p)
    } else {
      bundle_policies.push(p)
    }
  }
  if !root_policies.is_empty() {
    groups.push({
      id: "policy-root",
      label: "Policy root",
      policies: ReadOnlyArray::from_array(root_policies[:]),
    })
  }
  let assigned : Array[String] = []
  for bundle in plan.bundles {
    let items : Array[@app.WirePolicy] = []
    for p in bundle_policies {
      if assigned.contains(p.key) {
        continue
      }
      let matches_bundle = match p.layer {
        BundleLayer(label~) =>
          p.in_bundle_plans.contains(bundle.source) ||
          p.key.contains(bundle.source.to_string()) ||
          label == bundle.label
        PolicyRoot => false
      }
      if matches_bundle {
        items.push(p)
        assigned.push(p.key)
      }
    }
    if !items.is_empty() {
      groups.push({
        id: "bundle-\{sanitize_action_key(bundle.source.to_string())}",
        label: bundle.label,
        policies: ReadOnlyArray::from_array(items[:]),
      })
    }
  }
  // Preserve any bundle-layer policies whose bundle label did not appear in `bundles`.
  let leftover_labels : Array[String] = []
  for p in bundle_policies {
    if !assigned.contains(p.key) {
      if p.layer is BundleLayer(label~) && !leftover_labels.contains(label) {
        leftover_labels.push(label)
      }
    }
  }
  for label in leftover_labels {
    let items = bundle_policies
      .iter()
      .filter(p => !assigned.contains(p.key) && p.layer == BundleLayer(label~))
      .collect()
    if !items.is_empty() {
      groups.push({
        id: "bundle-\{sanitize_action_key(label)}",
        label,
        policies: ReadOnlyArray::from_array(items[:]),
      })
    }
  }
  if !gate_policies.is_empty() {
    groups.push({
      id: "gates",
      label: "Gates",
      policies: ReadOnlyArray::from_array(gate_policies[:]),
    })
  }
  ReadOnlyArray::from_array(groups[:])
}

///|
/// Returns every selectable policy option of `plan` in display order, starting
/// with `AllRules`.
pub fn policy_options(
  plan : @app.WorkspaceRulePlan,
) -> ReadOnlyArray[PolicyChoice] {
  let opts : Array[PolicyChoice] = [AllRules]
  for group in policy_groups(plan) {
    for p in group.policies {
      if PolicyKey::of_wire(p.key) is Some(pk) {
        opts.push(Policy(pk))
      }
    }
  }
  ReadOnlyArray::from_array(opts[:])
}

///|
/// Resolves the target `WireRuleScope` to read when a user selects `policy`
/// while currently viewing `current_scope` (UI-2, VIEW-11).
pub fn target_scope_for_policy(
  plan : @app.WorkspaceRulePlan,
  policy : @app.WirePolicy,
  current_scope : @app.WireRuleScope,
) -> @app.WireRuleScope {
  match policy.layer {
    BundleLayer(label~) => {
      for b in plan.bundles {
        if policy.in_bundle_plans.contains(b.source) {
          return Bundle(source=b.source)
        }
      }
      match policy.in_bundle_plans.get(0) {
        Some(source) => Bundle(source~)
        None => {
          // Match by source ID embedded in key first, then by bundle label.
          for b in plan.bundles {
            if policy.key.contains(b.source.to_string()) {
              return Bundle(source=b.source)
            }
          }
          for b in plan.bundles {
            if b.label == label {
              return Bundle(source=b.source)
            }
          }
          current_scope
        }
      }
    }
    PolicyRoot =>
      if policy.in_root_plan || policy.kind is (Configuration | GatePolicy) {
        PolicyRoot
      } else {
        // VIEW-11: policy is absent from the root plan (e.g. `okf-v0.2`).
        // Open the first bundle in `plan.bundles` order whose plan has this
        // policy, falling back to `in_bundle_plans[0]` and then `PolicyRoot`.
        for b in plan.bundles {
          if policy.in_bundle_plans.contains(b.source) {
            return Bundle(source=b.source)
          }
        }
        match policy.in_bundle_plans.get(0) {
          Some(first) => Bundle(source=first)
          None => PolicyRoot
        }
      }
  }
}

///|
/// Returns the deterministic DOM element ID for a policy option in the listbox.
pub fn rules_policy_option_id(choice : PolicyChoice) -> String {
  match choice {
    AllRules => "mc-rules-policy-all"
    Policy(key) => "mc-rules-policy-\{sanitize_action_key(key.as_str())}"
  }
}

///|
/// Returns the deterministic DOM element ID for a rule option in the listbox.
pub fn rules_rule_option_id(selected : SelectedRule) -> String {
  "mc-rules-rule-\{sanitize_action_key(selected.policy.as_str() + "::" + selected.name.as_str())}"
}

///|
/// Returns the deterministic DOM element ID for a gate option in the listbox.
pub fn rules_gate_option_id(name : GateName) -> String {
  "mc-rules-gate-\{sanitize_action_key(name.as_str())}"
}

///|
/// Returns the deterministic DOM element ID for a rule detail tab.
pub fn rules_detail_tab_id(tab : RuleTab) -> String {
  match tab {
    RuleTab => "mc-rules-tab-rule"
    DefinitionTab => "mc-rules-tab-definition"
    LayersTab => "mc-rules-tab-layers"
    FindingsTab => "mc-rules-tab-findings"
  }
}

///|
/// Returns the deterministic DOM element ID for a rule detail tabpanel.
pub fn rules_detail_panel_id(tab : RuleTab) -> String {
  match tab {
    RuleTab => "mc-rules-panel-rule"
    DefinitionTab => "mc-rules-panel-definition"
    LayersTab => "mc-rules-panel-layers"
    FindingsTab => "mc-rules-panel-findings"
  }
}

///|
/// Returns the deterministic DOM element ID for a gate detail tab.
pub fn rules_gate_tab_id(tab : GateTab) -> String {
  match tab {
    GateInfoTab => "mc-rules-gate-tab-info"
    GateDefinitionTab => "mc-rules-gate-tab-definition"
  }
}

///|
/// Returns the deterministic DOM element ID for a gate detail tabpanel.
pub fn rules_gate_panel_id(tab : GateTab) -> String {
  match tab {
    GateInfoTab => "mc-rules-gate-panel-info"
    GateDefinitionTab => "mc-rules-gate-panel-definition"
  }
}

///|
/// Returns a sanitized DOM element ID for the `Definition` tab Copy button.
pub fn rules_definition_copy_id(
  target : @app.WireRuleDefinitionTarget,
) -> String {
  match target {
    Rule(policy~, name~) =>
      "mc-rules-def-copy-rule-\{sanitize_action_key(policy.as_str() + "::" + name.as_str())}"
    Gate(name~) =>
      "mc-rules-def-copy-gate-\{sanitize_action_key(name.as_str())}"
  }
}

///|
/// DOM ID of the rule list heading, focused when a filter or reply empties the
/// focused list (UI-3).
pub let rules_list_heading_id : String = "mc-rules-list-heading"

///|
/// DOM ID of the rule (or gate) detail heading (`tabindex="-1"`), focused when
/// the user presses Enter on a rule row (UI-3).
pub let rules_detail_heading_id : String = "mc-rules-detail-heading"

///|
/// Pure key handler for the `Rules` view policy listbox (UI-3).
pub fn rules_policy_key_msg(
  key~ : String,
  composing~ : Bool,
  ctrl~ : Bool,
  alt~ : Bool,
  meta~ : Bool,
  shift~ : Bool,
  options : ReadOnlyArray[PolicyChoice],
  current : PolicyChoice,
) -> Msg? {
  guard !composing && !ctrl && !alt && !meta && !shift else { return None }
  guard !options.is_empty() else { return None }
  let len = options.length()
  let idx = options.search(current).unwrap_or(0)
  let next_idx = match key {
    "ArrowDown" => if idx + 1 < len { idx + 1 } else { len - 1 }
    "ArrowUp" => if idx > 0 { idx - 1 } else { 0 }
    "Home" => 0
    "End" => len - 1
    _ => return None
  }
  Some(RulesPolicyKeyMoved(options[next_idx]))
}

///|
/// Pure key handler for the `Rules` view rule listbox (UI-3).
pub fn rules_rule_key_msg(
  key~ : String,
  composing~ : Bool,
  ctrl~ : Bool,
  alt~ : Bool,
  meta~ : Bool,
  shift~ : Bool,
  options : ReadOnlyArray[SelectedRule],
  current : SelectedRule?,
) -> Msg? {
  guard !composing && !ctrl && !alt && !meta && !shift else { return None }
  guard !options.is_empty() else { return None }
  if key == "Enter" {
    return Some(RulesDetailFocused)
  }
  let len = options.length()
  let idx = match current {
    Some(cur) => options.search(cur).unwrap_or(0)
    None => 0
  }
  let next_idx = match key {
    "ArrowDown" => if idx + 1 < len { idx + 1 } else { len - 1 }
    "ArrowUp" => if idx > 0 { idx - 1 } else { 0 }
    "Home" => 0
    "End" => len - 1
    _ => return None
  }
  Some(RulesRuleKeyMoved(options[next_idx]))
}

///|
/// Pure key handler for the `Rules` view gate listbox (UI-3).
pub fn rules_gate_key_msg(
  key~ : String,
  composing~ : Bool,
  ctrl~ : Bool,
  alt~ : Bool,
  meta~ : Bool,
  shift~ : Bool,
  options : ReadOnlyArray[GateName],
  current : GateName?,
) -> Msg? {
  guard !composing && !ctrl && !alt && !meta && !shift else { return None }
  guard !options.is_empty() else { return None }
  if key == "Enter" {
    return Some(RulesDetailFocused)
  }
  let len = options.length()
  let idx = match current {
    Some(cur) => options.search(cur).unwrap_or(0)
    None => 0
  }
  let next_idx = match key {
    "ArrowDown" => if idx + 1 < len { idx + 1 } else { len - 1 }
    "ArrowUp" => if idx > 0 { idx - 1 } else { 0 }
    "Home" => 0
    "End" => len - 1
    _ => return None
  }
  Some(RulesGateKeyMoved(options[next_idx]))
}

///|
/// Pure key handler for the `Rules` view detail tablist (UI-3).
pub fn rules_tab_key_msg(
  key~ : String,
  composing~ : Bool,
  ctrl~ : Bool,
  alt~ : Bool,
  meta~ : Bool,
  shift~ : Bool,
  current : RuleTab,
  has_definition~ : Bool = false,
) -> Msg? {
  guard !composing && !ctrl && !alt && !meta && !shift else { return None }
  current.move_tab(key, has_definition~).map(next => RulesTabKeyMoved(next))
}

///|
/// Pure key handler for the `Rules` view gate detail tablist.
pub fn rules_gate_tab_key_msg(
  key~ : String,
  composing~ : Bool,
  ctrl~ : Bool,
  alt~ : Bool,
  meta~ : Bool,
  shift~ : Bool,
  current : GateTab,
) -> Msg? {
  guard !composing && !ctrl && !alt && !meta && !shift else { return None }
  current.move_tab(key).map(next => RulesGateTabKeyMoved(next))
}

///|
/// Specific policy and/or rule target inside `Knowledge -> Rules` when opening
/// a `RulePlan` or `PolicyFile` problem (design NAV-3).
#derive(Eq, Debug)
pub(all) enum RulesTarget {
  PolicyOnly(path~ : String)
  RuleOnly(name~ : String)
  /// Rule name paired with the originating problem's subject so bundle-layer
  /// rules can switch to the owning bundle scope when absent from `PolicyRoot`.
  RuleWithSubject(name~ : String, subject~ : @app.WireFindingSubject)
  PolicyAndRule(path~ : String, name~ : String)
}

///|
pub extend RulesTarget with Eq::{equal, not_equal}

///|
pub extend RulesTarget with @debug.Debug::{to_repr}

///|
/// Pending `RulesTarget` bound to a `(workspace, scope)` rule-plan load so a
/// late or cross-workspace reply can never apply a stale target.
#derive(Eq, Debug)
pub(all) struct PendingRulesTarget {
  key : RulePlanScopeKey
  target : RulesTarget
}

///|
pub extend PendingRulesTarget with Eq::{equal, not_equal}

///|
pub extend PendingRulesTarget with @debug.Debug::{to_repr}

///|
/// Complete pure sub-state for the `Rules` view of the active workspace (UI-2).
#derive(Eq, Debug)
pub struct RulePlansState {
  workspace : @app.WorkspaceId?
  loads : ReadOnlyArray[(RulePlanScopeKey, RulePlanLoad)]
  generations : ReadOnlyArray[(RulePlanScopeKey, Int32)]
  /// Most recent decoded plan for the active workspace, kept so the policy
  /// list remains interactive while another scope loads or refreshes.
  known_plan : @app.WorkspaceRulePlan?
  scope : @app.WireRuleScope
  policy : PolicyChoice
  selected_rule : SelectedRule?
  selected_gate : GateName?
  filter : RuleFilter
  tab : RuleTab
  gate_tab : GateTab
  focused_list : RulesListFocus
  /// Pending scoped policy/rule target from activating a problem row, applied
  /// once the matching `(workspace, scope)` rule plan is ready.
  pending_target : PendingRulesTarget?
  /// Cached on-demand `read_rule_definition` replies keyed by `(workspace, target)`.
  definitions : ReadOnlyArray[(RuleDefinitionCacheKey, RuleDefinitionLoad)]
  /// Monotonic per-key request generations for stale `read_rule_definition` discard.
  definition_generations : ReadOnlyArray[(RuleDefinitionCacheKey, Int32)]
}

///|
pub extend RulePlansState with Eq::{equal, not_equal}

///|
pub extend RulePlansState with @debug.Debug::{to_repr}

///|
fn RulePlansState::initial() -> RulePlansState {
  {
    workspace: None,
    loads: [],
    generations: [],
    known_plan: None,
    scope: PolicyRoot,
    policy: AllRules,
    selected_rule: None,
    selected_gate: None,
    filter: AnyRule,
    tab: RuleTab,
    gate_tab: GateInfoTab,
    focused_list: NoRulesListFocus,
    pending_target: None,
    definitions: [],
    definition_generations: [],
  }
}

///|
/// Resets cached loads and selection when switching or closing workspaces while
/// bumping per-`(workspace, scope)` and per-`(workspace, target)` request
/// generations for the outgoing workspace so delayed replies from an earlier
/// visit cannot reuse a generation and poison the cache after an `A -> B -> A`
/// switch.
fn RulePlansState::reset_for_workspace(
  self : RulePlansState,
  workspace : @app.WorkspaceId?,
) -> RulePlansState {
  let mut bumped = self
  if self.workspace is Some(prev_ws) && Some(prev_ws) != workspace {
    let plan_keys : Array[RulePlanScopeKey] = []
    for pair in bumped.generations {
      if pair.0.workspace == prev_ws {
        plan_keys.push(pair.0)
      }
    }
    for key in plan_keys {
      let (next, _) = bumped.bump_generation(key)
      bumped = next
    }
    let def_keys : Array[RuleDefinitionCacheKey] = []
    for pair in bumped.definition_generations {
      if pair.0.workspace == prev_ws {
        def_keys.push(pair.0)
      }
    }
    for key in def_keys {
      let (next, _) = bumped.bump_definition_generation(key)
      bumped = next
    }
  }
  {
    ..RulePlansState::initial(),
    workspace,
    generations: bumped.generations,
    definition_generations: bumped.definition_generations,
  }
}

///|
fn RulePlansState::load_of(
  self : RulePlansState,
  key : RulePlanScopeKey,
) -> RulePlanLoad? {
  self.loads.iter().find_first(pair => pair.0 == key).map(pair => pair.1)
}

///|
fn RulePlansState::generation_of(
  self : RulePlansState,
  key : RulePlanScopeKey,
) -> Int32 {
  self.generations
  .iter()
  .find_first(pair => pair.0 == key)
  .map(pair => pair.1)
  .unwrap_or(0)
}

///|
fn RulePlansState::with_load(
  self : RulePlansState,
  key : RulePlanScopeKey,
  load : RulePlanLoad,
) -> RulePlansState {
  let next : Array[(RulePlanScopeKey, RulePlanLoad)] = []
  let mut replaced = false
  for pair in self.loads {
    if pair.0 == key {
      next.push((key, load))
      replaced = true
    } else {
      next.push(pair)
    }
  }
  if !replaced {
    next.push((key, load))
  }
  let known_plan = match load {
    RulePlanReady(plan) => Some(plan)
    _ => self.known_plan
  }
  { ..self, loads: ReadOnlyArray::from_array(next[:]), known_plan, }
}

///|
fn RulePlansState::bump_generation(
  self : RulePlansState,
  key : RulePlanScopeKey,
) -> (RulePlansState, Int32) {
  let next_gen = self.generation_of(key) + 1
  let next : Array[(RulePlanScopeKey, Int32)] = []
  let mut replaced = false
  for pair in self.generations {
    if pair.0 == key {
      next.push((key, next_gen))
      replaced = true
    } else {
      next.push(pair)
    }
  }
  if !replaced {
    next.push((key, next_gen))
  }
  ({ ..self, generations: ReadOnlyArray::from_array(next[:]), }, next_gen)
}

///|
fn RulePlansState::definition_load_of(
  self : RulePlansState,
  key : RuleDefinitionCacheKey,
) -> RuleDefinitionLoad? {
  self.definitions.iter().find_first(pair => pair.0 == key).map(pair => pair.1)
}

///|
fn RulePlansState::definition_generation_of(
  self : RulePlansState,
  key : RuleDefinitionCacheKey,
) -> Int32 {
  self.definition_generations
  .iter()
  .find_first(pair => pair.0 == key)
  .map(pair => pair.1)
  .unwrap_or(0)
}

///|
fn RulePlansState::with_definition_load(
  self : RulePlansState,
  key : RuleDefinitionCacheKey,
  load : RuleDefinitionLoad,
) -> RulePlansState {
  let next : Array[(RuleDefinitionCacheKey, RuleDefinitionLoad)] = []
  let mut replaced = false
  for pair in self.definitions {
    if pair.0 == key {
      next.push((key, load))
      replaced = true
    } else {
      next.push(pair)
    }
  }
  if !replaced {
    next.push((key, load))
  }
  { ..self, definitions: ReadOnlyArray::from_array(next[:]), }
}

///|
fn RulePlansState::bump_definition_generation(
  self : RulePlansState,
  key : RuleDefinitionCacheKey,
) -> (RulePlansState, Int32) {
  let next_gen = self.definition_generation_of(key) + 1
  let next : Array[(RuleDefinitionCacheKey, Int32)] = []
  let mut replaced = false
  for pair in self.definition_generations {
    if pair.0 == key {
      next.push((key, next_gen))
      replaced = true
    } else {
      next.push(pair)
    }
  }
  if !replaced {
    next.push((key, next_gen))
  }
  (
    { ..self, definition_generations: ReadOnlyArray::from_array(next[:]), },
    next_gen,
  )
}

///|
fn RulePlansState::clear_definitions_for_workspace(
  self : RulePlansState,
  workspace : @app.WorkspaceId,
) -> RulePlansState {
  let kept = self.definitions
    .iter()
    .filter(pair => pair.0.workspace != workspace)
    .collect()
  let mut next : RulePlansState = {
    ..self,
    definitions: ReadOnlyArray::from_array(kept[:]),
  }
  let keys_to_bump : Array[RuleDefinitionCacheKey] = []
  for pair in self.definition_generations {
    if pair.0.workspace == workspace {
      keys_to_bump.push(pair.0)
    }
  }
  for pair in self.definitions {
    if pair.0.workspace == workspace && !keys_to_bump.contains(pair.0) {
      keys_to_bump.push(pair.0)
    }
  }
  for key in keys_to_bump {
    let (bumped, _) = next.bump_definition_generation(key)
    next = bumped
  }
  next
}

///|
fn RulePlansState::clear_in_flight(self : RulePlansState) -> RulePlansState {
  let kept : Array[(RulePlanScopeKey, RulePlanLoad)] = []
  let dropped_plan_keys : Array[RulePlanScopeKey] = []
  for pair in self.loads {
    if pair.1 is RulePlanLoading {
      dropped_plan_keys.push(pair.0)
    } else {
      kept.push(pair)
    }
  }
  let kept_defs : Array[(RuleDefinitionCacheKey, RuleDefinitionLoad)] = []
  let dropped_def_keys : Array[RuleDefinitionCacheKey] = []
  for pair in self.definitions {
    if pair.1 is RuleDefinitionLoading {
      dropped_def_keys.push(pair.0)
    } else {
      kept_defs.push(pair)
    }
  }
  let mut next : RulePlansState = {
    ..self,
    loads: ReadOnlyArray::from_array(kept[:]),
    definitions: ReadOnlyArray::from_array(kept_defs[:]),
  }
  for key in dropped_plan_keys {
    let (bumped, _) = next.bump_generation(key)
    next = bumped
  }
  for key in dropped_def_keys {
    let (bumped, _) = next.bump_definition_generation(key)
    next = bumped
  }
  next
}

///|
/// Invalidates every cached `read_rule_plan` scope (both `PolicyRoot` and all
/// `Bundle` scopes) and cached rule definitions for `workspace`, clearing
/// `known_plan` when matching and bumping request generations so stale
/// in-flight replies are discarded (`UI-2`).
pub fn RulePlansState::invalidate_workspace(
  self : RulePlansState,
  workspace : @app.WorkspaceId,
) -> RulePlansState {
  let cleared_defs = self.clear_definitions_for_workspace(workspace)
  let kept_loads = cleared_defs.loads
    .iter()
    .filter(pair => pair.0.workspace != workspace)
    .collect()
  let mut next : RulePlansState = {
    ..cleared_defs,
    loads: ReadOnlyArray::from_array(kept_loads[:]),
    known_plan: if cleared_defs.workspace == Some(workspace) {
      None
    } else {
      cleared_defs.known_plan
    },
    pending_target: match cleared_defs.pending_target {
      Some(pending) if pending.key.workspace == workspace => None
      other => other
    },
  }
  // Bump generation for every tracked key belonging to `workspace`.
  let keys_to_bump : Array[RulePlanScopeKey] = []
  for pair in self.generations {
    if pair.0.workspace == workspace {
      keys_to_bump.push(pair.0)
    }
  }
  for pair in self.loads {
    if pair.0.workspace == workspace && !keys_to_bump.contains(pair.0) {
      keys_to_bump.push(pair.0)
    }
  }
  let root_key : RulePlanScopeKey = { workspace, scope: PolicyRoot, }
  if !keys_to_bump.contains(root_key) {
    keys_to_bump.push(root_key)
  }
  let active_key : RulePlanScopeKey = { workspace, scope: self.scope, }
  if !keys_to_bump.contains(active_key) {
    keys_to_bump.push(active_key)
  }
  for key in keys_to_bump {
    let (bumped, _) = next.bump_generation(key)
    next = bumped
  }
  next
}

///|
/// Returns the current `RulePlanLoad` for the active workspace and selected
/// scope, if any.
pub fn Model::active_rule_plan_load(self : Model) -> RulePlanLoad? {
  guard self.active_workspace_ref() is Some(ws_ref) else { return None }
  self.rule_plans.load_of({
    workspace: ws_ref.workspace,
    scope: self.rule_plans.scope,
  })
}

///|
/// Returns the cached `RulePlanLoad` for a specific `(workspace, scope)` pair.
pub fn Model::rule_plan_load(
  self : Model,
  workspace : @app.WorkspaceId,
  scope : @app.WireRuleScope,
) -> RulePlanLoad? {
  self.rule_plans.load_of({ workspace, scope, })
}

///|
/// Returns the most recent known `WorkspaceRulePlan` for the active workspace,
/// used to keep the policy list interactive while another scope loads.
pub fn Model::known_rule_plan(self : Model) -> @app.WorkspaceRulePlan? {
  guard self.active_workspace_ref() is Some(ws_ref) else { return None }
  match
    self.rule_plans.load_of({
      workspace: ws_ref.workspace,
      scope: self.rule_plans.scope,
    }) {
    Some(RulePlanReady(plan)) => Some(plan)
    _ => self.rule_plans.known_plan
  }
}

///|
/// Returns the currently selected `WirePolicy` entry in `plan`, if a specific
/// policy (not `AllRules`) is selected and present in `plan`.
pub fn selected_policy_entry(
  plan : @app.WorkspaceRulePlan,
  choice : PolicyChoice,
) -> @app.WirePolicy? {
  match choice {
    AllRules => None
    Policy(key) => plan.policies.iter().find_first(p => p.key == key.as_str())
  }
}

///|
/// Returns the currently selected `WirePlannedRule` from `rows` (falling back
/// to the first row when absent).
pub fn selected_rule_entry(
  rows : ReadOnlyArray[@app.WirePlannedRule],
  selected : SelectedRule?,
) -> @app.WirePlannedRule? {
  match selected {
    Some(sel) =>
      match rows.iter().find_first(r => sel.matches(r)) {
        Some(found) => Some(found)
        None => rows.get(0)
      }
    None => rows.get(0)
  }
}

///|
/// Reconciles `selected_rule` and `selected_gate` against `plan` for `policy`
/// and `filter`, returning the updated `RulePlansState` and whether the
/// previously selected rule or gate disappeared.
fn reconcile_selection_with_plan(
  state : RulePlansState,
  plan : @app.WorkspaceRulePlan,
  policy : PolicyChoice,
  filter : RuleFilter,
) -> (RulePlansState, Bool, Bool) {
  let (next_policy, policy_removed) : (PolicyChoice, Bool) = match policy {
    AllRules => (AllRules, false)
    Policy(pk) =>
      if plan.policies.iter().any(p => p.key == pk.as_str()) {
        (Policy(pk), false)
      } else {
        (AllRules, true)
      }
  }
  let is_gate_policy = match selected_policy_entry(plan, next_policy) {
    Some(p) => p.kind is GatePolicy
    None => false
  }
  if is_gate_policy {
    let had_gate = state.selected_gate is Some(_)
    let next_gate : GateName? = match state.selected_gate {
      Some(name) if plan.gates.gates.iter().any(g => g.name == name.as_str()) =>
        Some(name)
      _ => {
        let mut first : GateName? = None
        for g in plan.gates.gates {
          if GateName::of_wire(g.name) is Some(gn) {
            first = Some(gn)
            break
          }
        }
        first
      }
    }
    let gate_removed = had_gate && next_gate != state.selected_gate
    (
      { ..state, policy: next_policy, filter, selected_gate: next_gate, },
      policy_removed,
      gate_removed,
    )
  } else {
    let proj = project_rule_list(plan, next_policy, filter)
    let had_rule = state.selected_rule is Some(_)
    let next_rule : SelectedRule? = match state.selected_rule {
      Some(sr) if proj.rows.iter().any(r => sr.matches(r)) => Some(sr)
      _ => {
        let mut first : SelectedRule? = None
        for r in proj.rows {
          if SelectedRule::of_rule(r) is Some(sr) {
            first = Some(sr)
            break
          }
        }
        first
      }
    }
    let rule_removed = had_rule && next_rule != state.selected_rule
    (
      { ..state, policy: next_policy, filter, selected_rule: next_rule, },
      policy_removed,
      rule_removed,
    )
  }
}

///|
/// Returns the cached `RuleDefinitionLoad` for `target` in the active
/// workspace, if any.
pub fn Model::active_rule_definition_load(
  self : Model,
  target : @app.WireRuleDefinitionTarget,
) -> RuleDefinitionLoad? {
  guard self.active_workspace_ref() is Some(ws_ref) else { return None }
  self.rule_plans.definition_load_of({ workspace: ws_ref.workspace, target, })
}

///|
/// Returns the active rule or gate target that needs an on-demand
/// `read_rule_definition` fetch right now, if the user is viewing a
/// `Definition` tab for a rule with declarative source or a built-in gate.
fn active_definition_target_for_plan(
  rp : RulePlansState,
  plan : @app.WorkspaceRulePlan,
) -> @app.WireRuleDefinitionTarget? {
  let is_gate_policy = match selected_policy_entry(plan, rp.policy) {
    Some(p) => p.kind is GatePolicy
    None => false
  }
  if is_gate_policy {
    guard rp.gate_tab is GateDefinitionTab else { return None }
    let active_gate = match rp.selected_gate {
      Some(n) =>
        match plan.gates.gates.iter().find_first(g => g.name == n.as_str()) {
          Some(found) => Some(found)
          None => plan.gates.gates.get(0)
        }
      None => plan.gates.gates.get(0)
    }
    active_gate.bind(g => {
      Some(@app.WireRuleDefinitionTarget::gate(name=g.name)) catch {
        _ => None
      }
    })
  } else {
    guard rp.tab is DefinitionTab else { return None }
    let proj = project_rule_list(plan, rp.policy, rp.filter)
    guard selected_rule_entry(proj.rows, rp.selected_rule) is Some(rule) else {
      return None
    }
    guard is_rule_with_definition(rule) else { return None }
    Some(
      @app.WireRuleDefinitionTarget::rule(policy=rule.policy, name=rule.name),
    ) catch {
      _ => None
    }
  }
}

///|
/// Starts an on-demand `read_rule_definition` RPC for `(ws_ref, target)` with a
/// fresh generation number.
fn Model::start_rule_definition_read(
  self : Model,
  ws_ref : @app.WorkspaceRef,
  target : @app.WireRuleDefinitionTarget,
) -> (Model, Array[Effect]) {
  let key : RuleDefinitionCacheKey = { workspace: ws_ref.workspace, target, }
  let (rp, gen) = self.rule_plans.bump_definition_generation(key)
  let rp = rp.with_definition_load(key, RuleDefinitionLoading)
  ({ ..self, rule_plans: rp, }, [Call(ReadRuleDefinition(ws_ref, target, gen))])
}

///|
/// Handles an incoming `read_rule_definition` reply (Source, BuiltInEngine,
/// NotFound, Unavailable, Refused, or Undecodable).
fn Model::apply_rule_definition_reply(
  self : Model,
  workspace : @app.WorkspaceId,
  target : @app.WireRuleDefinitionTarget,
  generation : Int32,
  load : RuleDefinitionLoad,
) -> (Model, Array[Effect]) {
  guard self.active_workspace_ref() is Some(ws_ref) &&
    ws_ref.workspace == workspace else {
    return (self, [])
  }
  let key : RuleDefinitionCacheKey = { workspace, target, }
  guard generation == self.rule_plans.definition_generation_of(key) else {
    return (self, [])
  }
  ({ ..self, rule_plans: self.rule_plans.with_definition_load(key, load), }, [])
}

///|
/// Starts a `read_rule_plan` RPC for `(ws_ref, scope)` with a fresh
/// generation number.
fn Model::start_rule_plan_read(
  self : Model,
  ws_ref : @app.WorkspaceRef,
  scope : @app.WireRuleScope,
) -> (Model, Array[Effect]) {
  let key : RulePlanScopeKey = { workspace: ws_ref.workspace, scope, }
  let (rp, gen) = self.rule_plans.bump_generation(key)
  let rp = rp.with_load(key, RulePlanLoading)
  ({ ..self, rule_plans: rp, }, [Call(ReadRulePlan(ws_ref, scope, gen))])
}

///|
/// Synchronizes `rule_plans` after any state transition: drops cached loads
/// when the active workspace changes, issues `read_rule_plan` when the `Rules`
/// view is visible for a live workspace whose active scope has no load, and
/// fetches `read_rule_definition` on demand when a `Definition` tab is active.
fn Model::sync_rule_plan_after_step(self : Model) -> (Model, Array[Effect]) {
  guard self.active_workspace_ref() is Some(ws_ref) else {
    if self.rule_plans.workspace is Some(_) || !self.rule_plans.loads.is_empty() {
      return (
        { ..self, rule_plans: self.rule_plans.reset_for_workspace(None), },
        [],
      )
    }
    return (self, [])
  }
  let base = if self.rule_plans.workspace != Some(ws_ref.workspace) {
    {
      ..self,
      rule_plans: self.rule_plans.reset_for_workspace(Some(ws_ref.workspace)),
    }
  } else {
    self
  }
  let rules_open = base.perspective is Knowledge &&
    base.knowledge_view is Rules &&
    base.main_surface is PerspectiveSurface
  guard rules_open && base.connection is Connected else { return (base, []) }
  let key : RulePlanScopeKey = {
    workspace: ws_ref.workspace,
    scope: base.rule_plans.scope,
  }
  match base.rule_plans.load_of(key) {
    None => base.start_rule_plan_read(ws_ref, base.rule_plans.scope)
    Some(RulePlanReady(plan)) =>
      match active_definition_target_for_plan(base.rule_plans, plan) {
        Some(target) => {
          let def_key : RuleDefinitionCacheKey = {
            workspace: ws_ref.workspace,
            target,
          }
          match base.rule_plans.definition_load_of(def_key) {
            None => base.start_rule_definition_read(ws_ref, target)
            Some(_) => (base, [])
          }
        }
        None => (base, [])
      }
    Some(_) => (base, [])
  }
}

///|
/// Handles selecting a policy choice (from click, picker, or keyboard).
fn Model::choose_rule_policy(
  self : Model,
  choice : PolicyChoice,
  move_focus~ : Bool,
) -> (Model, Array[Effect]) {
  let rp = self.rule_plans
  if choice == rp.policy {
    if move_focus {
      return (
        {
          ..self,
          rule_plans: {
            ..rp,
            focused_list: PolicyListFocus,
            pending_target: None,
          },
        },
        [Focus(RulesPolicyOption(choice))],
      )
    }
    return ({ ..self, rule_plans: { ..rp, pending_target: None, }, }, [])
  }
  let target_scope : @app.WireRuleScope = match choice {
    AllRules => rp.scope
    Policy(pk) =>
      match self.known_rule_plan() {
        Some(plan) =>
          match plan.policies.iter().find_first(p => p.key == pk.as_str()) {
            Some(p) => target_scope_for_policy(plan, p, rp.scope)
            None => rp.scope
          }
        None => rp.scope
      }
  }
  let scope_changed = target_scope != rp.scope
  let next_rp_base : RulePlansState = {
    ..rp,
    scope: target_scope,
    policy: choice,
    selected_rule: if scope_changed {
      None
    } else {
      rp.selected_rule
    },
    selected_gate: if scope_changed {
      None
    } else {
      rp.selected_gate
    },
    focused_list: if move_focus {
      PolicyListFocus
    } else {
      rp.focused_list
    },
    pending_target: None,
  }
  let target_load = match self.active_workspace_ref() {
    Some(ws_ref) =>
      next_rp_base.load_of({ workspace: ws_ref.workspace, scope: target_scope, })
    None => None
  }
  let final_rp = match target_load {
    Some(RulePlanReady(plan)) => {
      let (reconciled, _, _) = reconcile_selection_with_plan(
        next_rp_base,
        plan,
        choice,
        next_rp_base.filter,
      )
      reconciled
    }
    _ => next_rp_base
  }
  let effects : Array[Effect] = if move_focus {
    [Focus(RulesPolicyOption(choice))]
  } else {
    []
  }
  ({ ..self, rule_plans: final_rp, }, effects)
}

///|
/// Handles changing the scope from the header scope picker.
fn Model::choose_rule_scope(
  self : Model,
  scope : @app.WireRuleScope,
) -> (Model, Array[Effect]) {
  let rp = self.rule_plans
  if scope == rp.scope {
    return ({ ..self, rule_plans: { ..rp, pending_target: None, }, }, [])
  }
  let next_rp_base : RulePlansState = {
    ..rp,
    scope,
    selected_rule: None,
    selected_gate: None,
    pending_target: None,
  }
  let target_load = match self.active_workspace_ref() {
    Some(ws_ref) =>
      next_rp_base.load_of({ workspace: ws_ref.workspace, scope, })
    None => None
  }
  let final_rp = match target_load {
    Some(RulePlanReady(plan)) => {
      let (reconciled, _, _) = reconcile_selection_with_plan(
        next_rp_base,
        plan,
        next_rp_base.policy,
        next_rp_base.filter,
      )
      reconciled
    }
    _ => next_rp_base
  }
  ({ ..self, rule_plans: final_rp, }, [])
}

///|
/// Handles changing the filter chip in the rule list.
fn Model::choose_rule_filter(
  self : Model,
  filter : RuleFilter,
) -> (Model, Array[Effect]) {
  let rp = self.rule_plans
  match self.active_rule_plan_load() {
    Some(RulePlanReady(plan)) => {
      let (reconciled, _, item_removed) = reconcile_selection_with_plan(
        rp,
        plan,
        rp.policy,
        filter,
      )
      let effects : Array[Effect] = if item_removed {
        match reconciled.selected_rule {
          Some(sr) => [Focus(RulesRuleOption(sr))]
          None => [Focus(RulesListHeading)]
        }
      } else {
        []
      }
      ({ ..self, rule_plans: reconciled, }, effects)
    }
    _ => ({ ..self, rule_plans: { ..rp, filter, }, }, [])
  }
}

///|
fn normalize_policy_path(raw : String) -> String {
  let slash = raw.replace_all(old="\\", new="/")
  let mut view = slash[:]
  while view.has_prefix("./") {
    view = view[2:]
  }
  view.to_owned()
}

///|
fn policy_matches_path(policy : @app.WirePolicy, target_path : String) -> Bool {
  let norm_target = normalize_policy_path(target_path)
  if normalize_policy_path(policy.name) == norm_target {
    return true
  }
  if policy.files is Some(files) &&
    files.iter().any(f => normalize_policy_path(f) == norm_target) {
    return true
  }
  match policy.file {
    Some(TooLarge(path~, ..) | Unreadable(path~, ..)) =>
      normalize_policy_path(path) == norm_target
    _ => false
  }
}

///|
fn find_target_policy_entry(
  plan : @app.WorkspaceRulePlan,
  policy_path : String?,
) -> @app.WirePolicy? {
  guard policy_path is Some(path) else { return None }
  match plan.policies.iter().find_first(p => policy_matches_path(p, path)) {
    Some(p) => Some(p)
    None =>
      if config_scope_for_subject(Configuration(path~)) is Some(_) {
        plan.policies.iter().find_first(p => p.kind is Configuration)
      } else {
        None
      }
  }
}

///|
/// Resolves the most specific workspace bundle whose location owns `subject`,
/// used when a `RuleWithSubject` target names a bundle-layer rule absent from
/// the current scope.
fn bundle_for_finding_subject(
  plan : @app.WorkspaceRulePlan,
  subject : @app.WireFindingSubject,
) -> @app.WireRuleBundle? {
  let raw_path = match subject {
    Document(path~) | PolicyFile(path~) | Configuration(path~) => path
    Other(_) => return None
  }
  let norm = normalize_policy_path(raw_path)
  let mut best : @app.WireRuleBundle? = None
  let mut best_len = -1
  for b in plan.bundles {
    let loc = normalize_policy_path(b.location)
    let matches = if loc.is_empty() || loc == "." {
      true
    } else {
      norm == loc || norm.has_prefix("\{loc}/")
    }
    if matches && loc.length() > best_len {
      best = Some(b)
      best_len = loc.length()
    }
  }
  best
}

///|
/// Applies a problem-navigation `RulesTarget` against a loaded
/// `WorkspaceRulePlan`, selecting the matching policy and/or rule and
/// resetting the filter to `AnyRule` when the target rule would otherwise be
/// hidden (design NAV-3).
fn apply_rules_problem_target(
  state : RulePlansState,
  plan : @app.WorkspaceRulePlan,
  target : RulesTarget,
) -> (RulePlansState, Array[Effect]) {
  let (policy_path, rule_name) : (String?, String?) = match target {
    PolicyOnly(path~) => (Some(path), None)
    RuleOnly(name~) | RuleWithSubject(name~, ..) => (None, Some(name))
    PolicyAndRule(path~, name~) => (Some(path), Some(name))
  }
  let matched_policy : PolicyChoice? = match
    find_target_policy_entry(plan, policy_path) {
    Some(p) => PolicyKey::of_wire(p.key).map(pk => Policy(pk))
    None => None
  }
  let mut next_policy = matched_policy.unwrap_or(state.policy)
  let mut next_filter = state.filter
  let mut next_rule = state.selected_rule
  let effects : Array[Effect] = []
  if rule_name is Some(rn) {
    let matched_rule = match matched_policy {
      Some(Policy(pk)) =>
        plan.rules
        .iter()
        .find_first(r => r.name == rn && r.policy == pk.as_str())
      _ => {
        next_policy = AllRules
        plan.rules.iter().find_first(r => r.name == rn)
      }
    }
    if matched_rule is Some(rule) &&
      SelectedRule::of_rule(rule) is Some(selected) {
      if !next_filter.matches(rule) {
        next_filter = AnyRule
      }
      next_rule = Some(selected)
      effects.push(ShowElement(rules_rule_option_id(selected)))
    }
  }
  let base : RulePlansState = {
    ..state,
    policy: next_policy,
    filter: next_filter,
    selected_rule: next_rule,
    pending_target: None,
  }
  let (reconciled, _, _) = reconcile_selection_with_plan(
    base,
    plan,
    base.policy,
    base.filter,
  )
  ({ ..reconciled, pending_target: None, }, effects)
}

///|
/// Applies `target` against `plan` for `ws_ref`, switching to the matched
/// policy's `WireRuleScope` (and loading its plan if not yet ready) when a
/// bundle-layer policy lives outside the active scope (design NAV-3).
fn Model::apply_or_switch_rules_target(
  self : Model,
  ws_ref : @app.WorkspaceRef,
  plan : @app.WorkspaceRulePlan,
  target : RulesTarget,
) -> (Model, Array[Effect]) {
  let policy_path : String? = match target {
    PolicyOnly(path~) | PolicyAndRule(path~, ..) => Some(path)
    RuleOnly(..) | RuleWithSubject(..) => None
  }
  if target is RuleWithSubject(name~, subject~) &&
    bundle_for_finding_subject(plan, subject) is Some(bundle) {
    let target_scope : @app.WireRuleScope = Bundle(source=bundle.source)
    let needs_bundle_scope = match self.rule_plans.scope {
      Bundle(source~) => source != bundle.source
      PolicyRoot =>
        !plan.rules.iter().any(r => r.name == name) || bundle.has_layer
    }
    if needs_bundle_scope {
      let target_key : RulePlanScopeKey = {
        workspace: ws_ref.workspace,
        scope: target_scope,
      }
      match self.rule_plans.load_of(target_key) {
        Some(RulePlanReady(scoped_plan)) => {
          let switched : RulePlansState = {
            ..self.rule_plans,
            scope: target_scope,
            policy: AllRules,
            selected_rule: None,
            selected_gate: None,
            pending_target: None,
          }
          let (targeted, target_effects) = apply_rules_problem_target(
            switched, scoped_plan, target,
          )
          return ({ ..self, rule_plans: targeted, }, target_effects)
        }
        existing => {
          let switched : Model = {
            ..self,
            rule_plans: {
              ..self.rule_plans,
              scope: target_scope,
              policy: AllRules,
              selected_rule: None,
              selected_gate: None,
              pending_target: Some({ key: target_key, target, }),
            },
          }
          if existing is Some(RulePlanLoading) ||
            !(self.connection is Connected) {
            return (switched, [])
          }
          return switched.start_rule_plan_read(ws_ref, target_scope)
        }
      }
    }
  }
  if find_target_policy_entry(plan, policy_path) is Some(entry) {
    let target_scope = target_scope_for_policy(
      plan,
      entry,
      self.rule_plans.scope,
    )
    if target_scope != self.rule_plans.scope {
      let target_key : RulePlanScopeKey = {
        workspace: ws_ref.workspace,
        scope: target_scope,
      }
      let next_policy = PolicyKey::of_wire(entry.key)
        .map(pk => Policy(pk))
        .unwrap_or(self.rule_plans.policy)
      match self.rule_plans.load_of(target_key) {
        Some(RulePlanReady(scoped_plan)) => {
          let switched : RulePlansState = {
            ..self.rule_plans,
            scope: target_scope,
            policy: next_policy,
            selected_rule: None,
            selected_gate: None,
            pending_target: None,
          }
          let (targeted, target_effects) = apply_rules_problem_target(
            switched, scoped_plan, target,
          )
          return ({ ..self, rule_plans: targeted, }, target_effects)
        }
        existing => {
          let switched : Model = {
            ..self,
            rule_plans: {
              ..self.rule_plans,
              scope: target_scope,
              policy: next_policy,
              selected_rule: None,
              selected_gate: None,
              pending_target: Some({ key: target_key, target, }),
            },
          }
          if existing is Some(RulePlanLoading) ||
            !(self.connection is Connected) {
            return (switched, [])
          }
          return switched.start_rule_plan_read(ws_ref, target_scope)
        }
      }
    }
  }
  let (targeted, target_effects) = apply_rules_problem_target(
    self.rule_plans,
    plan,
    target,
  )
  ({ ..self, rule_plans: targeted, }, target_effects)
}

///|
/// Handles an incoming `read_rule_plan` reply (Plan, TooLarge, Refused, or
/// Undecodable) for `(workspace, scope, generation)` (UI-2, UI-3).
fn Model::apply_rule_plan_reply(
  self : Model,
  workspace : @app.WorkspaceId,
  scope : @app.WireRuleScope,
  generation : Int32,
  load : RulePlanLoad,
) -> (Model, Array[Effect]) {
  guard self.active_workspace_ref() is Some(ws_ref) &&
    ws_ref.workspace == workspace else {
    return (self, [])
  }
  let key : RulePlanScopeKey = { workspace, scope, }
  guard generation == self.rule_plans.generation_of(key) else {
    return (self, [])
  }
  let stored = self.rule_plans.with_load(key, load)
  // A reply for a non-selected scope stores in cache without changing
  // selection or focus (UI-2).
  guard scope == self.rule_plans.scope else {
    return ({ ..self, rule_plans: stored, }, [])
  }
  let notice = match load {
    RulePlanUndecodable => Some(rule_plan_decode_notice())
    RulePlanReady(_) =>
      if self.notice == Some(rule_plan_decode_notice()) {
        None
      } else {
        self.notice
      }
    _ => self.notice
  }
  match load {
    RulePlanReady(plan) => {
      if stored.pending_target is Some(pending) && pending.key == key {
        let base_model : Model = { ..self, rule_plans: stored, notice, }
        return base_model.apply_or_switch_rules_target(
          ws_ref,
          plan,
          pending.target,
        )
      }
      let (reconciled, policy_removed, item_removed) = reconcile_selection_with_plan(
        stored,
        plan,
        stored.policy,
        stored.filter,
      )
      let effects : Array[Effect] = []
      let is_gate_policy = match
        selected_policy_entry(plan, reconciled.policy) {
        Some(p) => p.kind is GatePolicy
        None => false
      }
      match stored.focused_list {
        PolicyListFocus =>
          if policy_removed {
            effects.push(Focus(RulesPolicyOption(reconciled.policy)))
          }
        RuleListFocus | NoRulesListFocus =>
          if item_removed {
            if is_gate_policy {
              match reconciled.selected_gate {
                Some(gate_name) =>
                  effects.push(Focus(RulesGateOption(gate_name)))
                None => effects.push(Focus(RulesListHeading))
              }
            } else {
              match reconciled.selected_rule {
                Some(sr) => effects.push(Focus(RulesRuleOption(sr)))
                None => effects.push(Focus(RulesListHeading))
              }
            }
          } else if policy_removed {
            effects.push(Focus(RulesPolicyOption(reconciled.policy)))
          }
      }
      ({ ..self, rule_plans: reconciled, notice, }, effects)
    }
    RulePlanTooLarge(..) | RulePlanRefused(_) | RulePlanUndecodable => {
      let cleared_pending = match stored.pending_target {
        Some(pending) if pending.key == key => None
        other => other
      }
      (
        {
          ..self,
          rule_plans: { ..stored, pending_target: cleared_pending, },
          notice,
        },
        [],
      )
    }
    RulePlanLoading => ({ ..self, rule_plans: stored, notice, }, [])
  }
}
