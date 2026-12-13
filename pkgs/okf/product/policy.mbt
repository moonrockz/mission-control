// Pure four-target policy inheritance and applicability engine (design POL-1).
//
// Separates organizational authority from category and scope selectors,
// distinguishes `Active` from `Proposed` policies, computes the monotone join
// of minimum assurance tiers and mandatory obligations, flags weakening
// attempts across overlapping scopes and explicit contradictions, and reports
// missing required risk classifications as `MissingRequired` (never low risk).

///|
/// Raised when a policy domain value breaks its smart-constructor rules.
#derive(Eq, Debug)
pub(all) suberror PolicyValueError {
  EmptyConditionId(input~ : String)
  InvalidConditionId(input~ : String)
  EmptySchemeId(input~ : String)
  EmptyRiskCategory(input~ : String)
  InvalidAssuranceTier(input~ : String)
  InvalidObligation(input~ : String)
}

///|
/// Cumulative minimum review independence assurance tier.
#derive(Eq, Debug)
pub(all) enum AssuranceTier {
  /// Tier 1: separate actors perform work and review.
  SeparateActors
  /// Tier 2: independent review (with fresh context for AI reviewers).
  IndependentReview
  /// Tier 3: explicit approval by an independent authorized human.
  IndependentHumanApproval
}

///|
/// Numeric tier rank (`1`, `2`, or `3`) matching the trial scheme notation.
pub fn AssuranceTier::rank(self : AssuranceTier) -> Int32 {
  match self {
    SeparateActors => 1
    IndependentReview => 2
    IndependentHumanApproval => 3
  }
}

///|
/// Canonical short slug for display and serialization.
pub fn AssuranceTier::label(self : AssuranceTier) -> String {
  match self {
    SeparateActors => "separate-actors"
    IndependentReview => "independent-review"
    IndependentHumanApproval => "independent-human-approval"
  }
}

///|
/// Human-readable title for UI explanations.
pub fn AssuranceTier::title(self : AssuranceTier) -> String {
  match self {
    SeparateActors => "Separate actors"
    IndependentReview => "Independent review"
    IndependentHumanApproval => "Independent human approval"
  }
}

///|
/// Parses an `AssuranceTier` from an integer level (`1`, `2`, `3`).
pub fn AssuranceTier::of_level(level : Int32) -> AssuranceTier? {
  match level {
    1 => Some(SeparateActors)
    2 => Some(IndependentReview)
    3 => Some(IndependentHumanApproval)
    _ => None
  }
}

///|
/// Parses an `AssuranceTier` from a canonical slug, numeric text, or title.
pub fn AssuranceTier::of_text(text : String) -> AssuranceTier? {
  match text.trim().to_owned().to_lower() {
    "1" | "separate-actors" | "separate_actors" | "separate actors" =>
      Some(SeparateActors)
    "2" | "independent-review" | "independent_review" | "independent review" =>
      Some(IndependentReview)
    "3"
    | "independent-human-approval"
    | "independent_human_approval"
    | "independent human approval" => Some(IndependentHumanApproval)
    _ => None
  }
}

///|
/// Monotone join of two assurance tiers (strongest minimum wins).
pub fn AssuranceTier::join(
  self : AssuranceTier,
  other : AssuranceTier,
) -> AssuranceTier {
  if self.rank() >= other.rank() {
    self
  } else {
    other
  }
}

///|
pub impl Compare for AssuranceTier with fn compare(self, other) {
  self.rank().compare(other.rank())
}

///|
/// Whether a policy rule or risk classification is currently active or proposed.
#derive(Eq, Debug)
pub(all) enum PolicyStatus {
  Active
  Proposed
}

///|
/// Parses a policy status text (`active` or `proposed`).
pub fn PolicyStatus::of_text(text : String) -> PolicyStatus? {
  match text.trim().to_owned().to_lower() {
    "active" | "enforced" => Some(Active)
    "proposed" | "draft" | "trial" => Some(Proposed)
    _ => None
  }
}

///|
/// Canonical short label of a `PolicyStatus`.
pub fn PolicyStatus::label(self : PolicyStatus) -> String {
  match self {
    Active => "active"
    Proposed => "proposed"
  }
}

///|
/// Whether a catalog or work relationship was explicitly declared or discovered.
#derive(Eq, Debug)
pub(all) enum LinkProvenance {
  Declared
  Discovered
}

///|
/// Validated non-empty trimmed scheme identifier (for example
/// `mission-control-impact-v1`).
#derive(Eq, Debug)
pub struct SchemeId {
  priv text : String
}

///|
/// Smart constructor for `SchemeId`.
pub fn SchemeId::SchemeId(text : String) -> SchemeId raise PolicyValueError {
  let trimmed = text.trim().to_owned()
  guard !trimmed.is_empty() else { raise EmptySchemeId(input=text) }
  { text: trimmed, }
}

///|
/// Default scheme identifier (`"default"`).
pub fn SchemeId::default_scheme() -> SchemeId {
  { text: "default", }
}

///|
/// Underlying trimmed scheme text.
pub fn SchemeId::to_string(self : SchemeId) -> String {
  self.text
}

///|
pub impl Compare for SchemeId with fn compare(self, other) {
  self.text.lexical_compare(other.text)
}

///|
/// Validated non-empty normalized risk category (for example `local`,
/// `shared`, or `critical`).
#derive(Eq, Debug)
pub struct RiskCategory {
  priv text : String
}

///|
/// Smart constructor for `RiskCategory` (trims and lowercases).
pub fn RiskCategory::RiskCategory(
  text : String,
) -> RiskCategory raise PolicyValueError {
  let normalized = text.trim().to_owned().to_lower()
  guard !normalized.is_empty() else { raise EmptyRiskCategory(input=text) }
  { text: normalized, }
}

///|
/// Canonical lowercase category text.
pub fn RiskCategory::to_string(self : RiskCategory) -> String {
  self.text
}

///|
pub impl Compare for RiskCategory with fn compare(self, other) {
  self.text.lexical_compare(other.text)
}

///|
/// Validated non-empty condition identifier (such as `quorum` or
/// `security-sign-off`).
#derive(Eq, Debug)
pub struct ConditionId {
  priv text : String
}

///|
/// Smart constructor for `ConditionId`: non-empty trimmed lowercase ASCII
/// letters, digits, `-`, `_`, `.`, or `/`.
pub fn ConditionId::ConditionId(
  text : String,
) -> ConditionId raise PolicyValueError {
  let normalized = text.trim().to_owned().to_lower()
  guard !normalized.is_empty() else { raise EmptyConditionId(input=text) }
  let valid = normalized
    .iter()
    .all(c => c is ('a'..<='z' | '0'..<='9' | '-' | '_' | '.' | '/'))
  guard valid else { raise InvalidConditionId(input=text) }
  { text: normalized, }
}

///|
/// Canonical condition identifier text.
pub fn ConditionId::to_string(self : ConditionId) -> String {
  self.text
}

///|
pub impl Compare for ConditionId with fn compare(self, other) {
  self.text.lexical_compare(other.text)
}

///|
/// Typed mandatory obligation carried by a policy rule. `Require(c)` and
/// `Prohibit(c)` for the same `ConditionId` form an explicit contradiction.
#derive(Eq, Debug)
pub(all) enum PolicyObligation {
  Require(ConditionId)
  Prohibit(ConditionId)
}

///|
/// Parses a `PolicyObligation` from `"require:<id>"`, `"prohibit:<id>"`, or a
/// bare `"<id>"` (defaulting to `Require`).
pub fn PolicyObligation::of_text(
  text : String,
) -> PolicyObligation raise PolicyValueError {
  let trimmed = text.trim().to_owned()
  guard !trimmed.is_empty() else { raise InvalidObligation(input=text) }
  let lower = trimmed.to_lower()
  if lower.has_prefix("prohibit:") {
    let rest = trimmed[9:].to_owned()
    Prohibit(ConditionId(rest))
  } else if lower.has_prefix("forbid:") {
    let rest = trimmed[7:].to_owned()
    Prohibit(ConditionId(rest))
  } else if lower.has_prefix("require:") {
    let rest = trimmed[8:].to_owned()
    Require(ConditionId(rest))
  } else {
    Require(ConditionId(trimmed))
  }
}

///|
/// Condition identifier referenced by this obligation.
pub fn PolicyObligation::condition(self : PolicyObligation) -> ConditionId {
  match self {
    Require(c) | Prohibit(c) => c
  }
}

///|
/// Canonical text representation (`"require:<id>"` or `"prohibit:<id>"`).
pub fn PolicyObligation::to_text(self : PolicyObligation) -> String {
  match self {
    Require(c) => "require:\{c.to_string()}"
    Prohibit(c) => "prohibit:\{c.to_string()}"
  }
}

///|
pub impl Compare for PolicyObligation with fn compare(self, other) {
  let c = self.condition().compare(other.condition())
  if c != 0 {
    return c
  }
  match (self, other) {
    (Require(_), Prohibit(_)) => -1
    (Prohibit(_), Require(_)) => 1
    _ => 0
  }
}

///|
/// Organizational or catalog authority that declared a policy rule or
/// classification. Higher rank authorities establish floors that lower rank
/// authorities cannot weaken.
#derive(Eq, Debug)
pub(all) enum AuthorityScope {
  OrganizationBaseline
  WorkflowAuthority(String)
  SuiteAuthority(String)
  ProductAuthority(String)
  ComponentAuthority(String)
  CapabilityAuthority(String)
  InstalledBundle(String)
}

///|
/// Authority precedence rank used for non-weakening checks.
pub fn AuthorityScope::rank(self : AuthorityScope) -> Int32 {
  match self {
    OrganizationBaseline => 5
    WorkflowAuthority(_) => 5
    SuiteAuthority(_) => 4
    ProductAuthority(_) => 3
    ComponentAuthority(_) => 2
    CapabilityAuthority(_) => 2
    InstalledBundle(_) => 1
  }
}

///|
/// Human-readable label identifying the authority.
pub fn AuthorityScope::label(self : AuthorityScope) -> String {
  match self {
    OrganizationBaseline => "Organization baseline"
    WorkflowAuthority(name) => "Workflow: \{name}"
    SuiteAuthority(name) => "Suite: \{name}"
    ProductAuthority(name) => "Product: \{name}"
    ComponentAuthority(name) => "Component: \{name}"
    CapabilityAuthority(name) => "Capability: \{name}"
    InstalledBundle(name) => "Installed bundle: \{name}"
  }
}

///|
pub impl Compare for AuthorityScope with fn compare(self, other) {
  let r = other.rank().compare(self.rank())
  if r != 0 {
    return r
  }
  self.label().lexical_compare(other.label())
}

///|
/// A risk classification declared on a resource under a named scheme.
#derive(Eq, Debug)
pub(all) struct DeclaredRiskClassification {
  scheme : SchemeId
  category : RiskCategory
  status : PolicyStatus
  reason : String?
  authority : AuthorityScope
}

///|
/// Resolved classification state for an evaluated target.
#derive(Eq, Debug)
pub(all) enum RiskClassificationState {
  Classified(
    scheme~ : SchemeId,
    category~ : RiskCategory,
    status~ : PolicyStatus,
    reason~ : String?,
    provenance~ : LinkProvenance,
  )
  MissingRequired(scheme~ : SchemeId, reason~ : String)
  NotRequired
}

///|
/// Independent applicability selector for a `PolicyRule`. Each `Some(...)`
/// field restricts which targets match; `categories` empty matches any
/// category.
#derive(Eq, Debug)
pub(all) struct PolicySelector {
  suite : String?
  product : String?
  component : String?
  capability : String?
  source_prefix : String?
  activity : String?
  categories : ReadOnlyArray[RiskCategory]
}

///|
/// Empty selector matching every target.
pub fn PolicySelector::any() -> PolicySelector {
  {
    suite: None,
    product: None,
    component: None,
    capability: None,
    source_prefix: None,
    activity: None,
    categories: [],
  }
}

///|
/// One declared or configured policy rule.
#derive(Eq, Debug)
pub(all) struct PolicyRule {
  id : String
  scheme : SchemeId
  status : PolicyStatus
  authority : AuthorityScope
  selector : PolicySelector
  minimum : AssuranceTier
  obligations : ReadOnlyArray[PolicyObligation]
  requires_classification : Bool
  rationale : String?
}

///|
/// Target context evaluated against applicable policy rules.
#derive(Eq, Debug)
pub(all) struct PolicyTarget {
  suite : String?
  product : String?
  component : String?
  capability : String?
  source_paths : ReadOnlyArray[String]
  activity : String?
  classifications : ReadOnlyArray[DeclaredRiskClassification]
}

///|
/// Explicit policy conflict discovered during evaluation.
#derive(Eq, Debug)
pub(all) enum PolicyConflict {
  WeakeningAttempted(
    higher_authority~ : AuthorityScope,
    higher_minimum~ : AssuranceTier,
    lower_authority~ : AuthorityScope,
    lower_minimum~ : AssuranceTier,
    rule_id~ : String,
  )
  ObligationContradiction(
    condition~ : ConditionId,
    require_authority~ : AuthorityScope,
    prohibit_authority~ : AuthorityScope,
  )
  CategoryContradiction(
    scheme~ : SchemeId,
    first_category~ : RiskCategory,
    first_authority~ : AuthorityScope,
    second_category~ : RiskCategory,
    second_authority~ : AuthorityScope,
  )
}

///|
fn PolicyConflict::compare(
  self : PolicyConflict,
  other : PolicyConflict,
) -> Int32 {
  let kind_rank = (c : PolicyConflict) => {
    match c {
      ObligationContradiction(..) => 0
      CategoryContradiction(..) => 1
      WeakeningAttempted(..) => 2
    }
  }
  let kr = kind_rank(self).compare(kind_rank(other))
  if kr != 0 {
    return kr
  }
  match (self, other) {
    (
      ObligationContradiction(
        condition=c1,
        require_authority=r1,
        prohibit_authority=p1,
      ),
      ObligationContradiction(
        condition=c2,
        require_authority=r2,
        prohibit_authority=p2,
      ),
    ) => {
      let cc = c1.compare(c2)
      if cc != 0 {
        return cc
      }
      let rc = r1.compare(r2)
      if rc != 0 {
        return rc
      }
      p1.compare(p2)
    }
    (
      CategoryContradiction(
        scheme=s1,
        first_category=fc1,
        first_authority=fa1,
        second_category=sc1,
        second_authority=sa1,
      ),
      CategoryContradiction(
        scheme=s2,
        first_category=fc2,
        first_authority=fa2,
        second_category=sc2,
        second_authority=sa2,
      ),
    ) => {
      let sc = s1.compare(s2)
      if sc != 0 {
        return sc
      }
      let fcc = fc1.compare(fc2)
      if fcc != 0 {
        return fcc
      }
      let scc = sc1.compare(sc2)
      if scc != 0 {
        return scc
      }
      let fac = fa1.compare(fa2)
      if fac != 0 {
        return fac
      }
      sa1.compare(sa2)
    }
    (
      WeakeningAttempted(
        higher_authority=ha1,
        higher_minimum=hm1,
        lower_authority=la1,
        lower_minimum=lm1,
        rule_id=id1,
      ),
      WeakeningAttempted(
        higher_authority=ha2,
        higher_minimum=hm2,
        lower_authority=la2,
        lower_minimum=lm2,
        rule_id=id2,
      ),
    ) => {
      let hac = ha1.compare(ha2)
      if hac != 0 {
        return hac
      }
      let lac = la1.compare(la2)
      if lac != 0 {
        return lac
      }
      let hmc = hm1.compare(hm2)
      if hmc != 0 {
        return hmc
      }
      let lmc = lm1.compare(lm2)
      if lmc != 0 {
        return lmc
      }
      id1.lexical_compare(id2)
    }
    _ => 0
  }
}

///|
/// Summary of one policy rule that matched the evaluated target.
#derive(Eq, Debug)
pub(all) struct MatchedPolicyRule {
  rule_id : String
  scheme : SchemeId
  status : PolicyStatus
  authority : AuthorityScope
  minimum : AssuranceTier
  obligations : ReadOnlyArray[PolicyObligation]
  rationale : String?
}

///|
fn MatchedPolicyRule::compare(
  self : MatchedPolicyRule,
  other : MatchedPolicyRule,
) -> Int32 {
  let ac = self.authority.compare(other.authority)
  if ac != 0 {
    return ac
  }
  let sc = self.scheme.compare(other.scheme)
  if sc != 0 {
    return sc
  }
  let mc = other.minimum.compare(self.minimum)
  if mc != 0 {
    return mc
  }
  let ic = self.rule_id.lexical_compare(other.rule_id)
  if ic != 0 {
    return ic
  }
  let st = match (self.status, other.status) {
    (Active, Proposed) => -1
    (Proposed, Active) => 1
    _ => 0
  }
  if st != 0 {
    return st
  }
  let olen = self.obligations.length().compare(other.obligations.length())
  if olen != 0 {
    return olen
  }
  for i in 0..<self.obligations.length() {
    let oc = self.obligations[i].compare(other.obligations[i])
    if oc != 0 {
      return oc
    }
  }
  match (self.rationale, other.rationale) {
    (None, None) => 0
    (None, Some(_)) => -1
    (Some(_), None) => 1
    (Some(a), Some(b)) => a.lexical_compare(b)
  }
}

///|
/// Deterministic policy applicability and inheritance result for one target.
#derive(Eq, Debug)
pub(all) struct PolicyEvaluation {
  effective_minimum : AssuranceTier
  proposed_minimum : AssuranceTier?
  obligations : ReadOnlyArray[PolicyObligation]
  proposed_obligations : ReadOnlyArray[PolicyObligation]
  classification : RiskClassificationState
  unknown_classification : Bool
  matched_rules : ReadOnlyArray[MatchedPolicyRule]
  conflicts : ReadOnlyArray[PolicyConflict]
}

///|
fn normalize_source_path(path : String) -> String {
  let trimmed = path.trim().to_owned().replace_all(old="\\", new="/")
  let mut out = trimmed
  while out.has_prefix("./") {
    out = out[2:].to_owned()
  }
  while out.has_prefix("/") {
    out = out[1:].to_owned()
  }
  while out.has_suffix("/") && out.length() > 1 {
    out = out[:out.length() - 1].to_owned()
  }
  out
}

///|
fn source_matches_prefix(path : String, prefix : String) -> Bool {
  let p = normalize_source_path(path)
  let pre = normalize_source_path(prefix)
  if pre.is_empty() {
    return true
  }
  p == pre || p.has_prefix("\{pre}/")
}

///|
fn target_matches_rule(rule : PolicyRule, target : PolicyTarget) -> Bool {
  let sel = rule.selector
  if sel.suite is Some(expected) && target.suite != Some(expected) {
    return false
  }
  if sel.product is Some(expected) && target.product != Some(expected) {
    return false
  }
  if sel.component is Some(expected) && target.component != Some(expected) {
    return false
  }
  if sel.capability is Some(expected) && target.capability != Some(expected) {
    return false
  }
  if sel.activity is Some(expected) {
    match target.activity {
      Some(actual) if actual.trim().to_owned().to_lower() ==
        expected.trim().to_owned().to_lower() => ()
      _ => return false
    }
  }
  if sel.source_prefix is Some(prefix) {
    if !target.source_paths.iter().any(p => source_matches_prefix(p, prefix)) {
      return false
    }
  }
  if !sel.categories.is_empty() {
    let matched_cat = target.classifications
      .iter()
      .any(cls => {
        cls.scheme == rule.scheme &&
        (rule.status is Proposed || cls.status is Active) &&
        sel.categories.iter().any(cat => cat == cls.category)
      })
    if !matched_cat {
      return false
    }
  }
  true
}

///|
fn push_unique_obligation(
  list : Array[PolicyObligation],
  item : PolicyObligation,
) -> Unit {
  if !list.contains(item) {
    list.push(item)
  }
}

///|
fn push_unique_conflict(
  list : Array[PolicyConflict],
  item : PolicyConflict,
) -> Unit {
  if !list.contains(item) {
    list.push(item)
  }
}

///|
/// Evaluates all applicable `rules` against `target`.
///
/// The result is deterministic and order-invariant:
/// - `effective_minimum` is the monotone join of all matching `Active` rules
///   (defaulting to `SeparateActors` when no active rule matches).
/// - `proposed_minimum` is `Some(tier)` when matching `Proposed` rules require
///   a higher tier than `effective_minimum`, or when no active rule matched and
///   at least one `Proposed` rule matched.
/// - All mandatory obligations are preserved in canonical sorted order.
/// - Lower-authority rules that specify a lower minimum than a higher-authority
///   rule matching the same target emit `WeakeningAttempted`.
/// - Conflicting `Require(c)`/`Prohibit(c)` obligations or conflicting active
///   categories for the same scheme emit `ObligationContradiction` or
///   `CategoryContradiction`.
/// - Missing active classification for any matching active rule with
///   `requires_classification == true` produces `MissingRequired` and
///   `unknown_classification = true`.

///|
fn push_unique_rule(out : Array[PolicyRule], rule : PolicyRule) -> Unit {
  if !out.contains(rule) {
    out.push(rule)
  }
}

///|
fn push_unique_classification(
  out : Array[DeclaredRiskClassification],
  cls : DeclaredRiskClassification,
) -> Unit {
  if !out.contains(cls) {
    out.push(cls)
  }
}

///|
fn compare_declared_classification(
  a : DeclaredRiskClassification,
  b : DeclaredRiskClassification,
) -> Int32 {
  let sc = a.scheme.compare(b.scheme)
  if sc != 0 {
    return sc
  }
  let cc = a.category.compare(b.category)
  if cc != 0 {
    return cc
  }
  let ac = a.authority.compare(b.authority)
  if ac != 0 {
    return ac
  }
  match (a.reason, b.reason) {
    (None, None) => 0
    (None, Some(_)) => -1
    (Some(_), None) => 1
    (Some(r1), Some(r2)) => r1.lexical_compare(r2)
  }
}

///|
/// Evaluates `rules` across one or more `PolicyTarget` scopes (such as a
/// capability spanning multiple products and components) in a strictly
/// order-invariant, monotone way:
/// - Matches every rule applicable to any target in `targets`.
/// - Joins active minimum tiers and unions active obligations across all
///   matching scopes so component ordering never alters the result.
/// - Checks per-target `CategoryContradiction` and `MissingRequired` so two
///   distinct components with different categories (`local` vs `shared`) do
///   not trigger a false contradiction on a shared capability.
pub fn evaluate_policy_across_targets(
  rules : ReadOnlyArray[PolicyRule],
  targets : ReadOnlyArray[PolicyTarget],
) -> PolicyEvaluation {
  let effective_targets : ReadOnlyArray[PolicyTarget] = if targets.is_empty() {
    [
      {
        suite: None,
        product: None,
        component: None,
        capability: None,
        source_paths: [],
        activity: None,
        classifications: [],
      },
    ]
  } else {
    targets
  }
  let matched_active : Array[PolicyRule] = []
  let matched_proposed : Array[PolicyRule] = []
  let matched_wire : Array[MatchedPolicyRule] = []
  let conflicts : Array[PolicyConflict] = []
  let missing_schemes : Array[SchemeId] = []
  let all_active_classes : Array[DeclaredRiskClassification] = []
  let all_proposed_classes : Array[DeclaredRiskClassification] = []

  let check_weakenings = (group : Array[PolicyRule]) => {
    for hi in group {
      for lo in group {
        if hi.authority.rank() > lo.authority.rank() &&
          lo.minimum.rank() < hi.minimum.rank() {
          push_unique_conflict(
            conflicts,
            WeakeningAttempted(
              higher_authority=hi.authority,
              higher_minimum=hi.minimum,
              lower_authority=lo.authority,
              lower_minimum=lo.minimum,
              rule_id=lo.id,
            ),
          )
        }
      }
    }
  }

  for target in effective_targets {
    let target_active_classes : Array[DeclaredRiskClassification] = target.classifications
      .iter()
      .filter(c => c.status is Active)
      .collect()
    for c in target_active_classes {
      push_unique_classification(all_active_classes, c)
    }
    for c in target.classifications {
      if c.status is Proposed {
        push_unique_classification(all_proposed_classes, c)
      }
    }

    // Detect contradictory active risk classifications within this single target.
    for i in 0..<target_active_classes.length() {
      for j in (i + 1)..<target_active_classes.length() {
        let a = target_active_classes[i]
        let b = target_active_classes[j]
        if a.scheme == b.scheme && a.category != b.category {
          let (first, second) = if a.category.compare(b.category) <= 0 {
            (a, b)
          } else {
            (b, a)
          }
          push_unique_conflict(
            conflicts,
            CategoryContradiction(
              scheme=a.scheme,
              first_category=first.category,
              first_authority=first.authority,
              second_category=second.category,
              second_authority=second.authority,
            ),
          )
        }
      }
    }

    let target_required_schemes : Array[SchemeId] = []
    let target_matched_active : Array[PolicyRule] = []
    let target_matched_proposed : Array[PolicyRule] = []
    for rule in rules {
      guard target_matches_rule(rule, target) else { continue }
      let sorted_obs = rule.obligations.iter().collect()
      sorted_obs.sort_by(PolicyObligation::compare)
      let dedup_obs : Array[PolicyObligation] = []
      for ob in sorted_obs {
        push_unique_obligation(dedup_obs, ob)
      }
      let summary : MatchedPolicyRule = {
        rule_id: rule.id,
        scheme: rule.scheme,
        status: rule.status,
        authority: rule.authority,
        minimum: rule.minimum,
        obligations: ReadOnlyArray::from_array(dedup_obs),
        rationale: rule.rationale,
      }
      if !matched_wire.contains(summary) {
        matched_wire.push(summary)
      }
      match rule.status {
        Active => {
          push_unique_rule(matched_active, rule)
          push_unique_rule(target_matched_active, rule)
          if rule.requires_classification &&
            !target_required_schemes.contains(rule.scheme) {
            target_required_schemes.push(rule.scheme)
          }
        }
        Proposed => {
          push_unique_rule(matched_proposed, rule)
          push_unique_rule(target_matched_proposed, rule)
        }
      }
    }

    // Detect weakening attempts only among rules that overlap on this target.
    check_weakenings(target_matched_active)
    check_weakenings(target_matched_proposed)

    for scheme in target_required_schemes {
      let has_active_for_scheme = target_active_classes
        .iter()
        .any(c => c.scheme == scheme)
      if !has_active_for_scheme && !missing_schemes.contains(scheme) {
        missing_schemes.push(scheme)
      }
    }
  }
  matched_wire.sort_by(MatchedPolicyRule::compare)

  // Compute active floor and obligations.
  let mut effective_minimum : AssuranceTier = SeparateActors
  let active_obligations : Array[PolicyObligation] = []
  for rule in matched_active {
    effective_minimum = effective_minimum.join(rule.minimum)
    for ob in rule.obligations {
      push_unique_obligation(active_obligations, ob)
    }
  }
  active_obligations.sort_by(PolicyObligation::compare)

  // Compute proposed floor and additional proposed obligations.
  let mut has_proposed = false
  let mut proposed_join : AssuranceTier = SeparateActors
  let proposed_obligations : Array[PolicyObligation] = []
  for rule in matched_proposed {
    if !has_proposed {
      has_proposed = true
      proposed_join = rule.minimum
    } else {
      proposed_join = proposed_join.join(rule.minimum)
    }
    for ob in rule.obligations {
      if !active_obligations.contains(ob) {
        push_unique_obligation(proposed_obligations, ob)
      }
    }
  }
  proposed_obligations.sort_by(PolicyObligation::compare)
  let proposed_minimum : AssuranceTier? = if has_proposed &&
    (
      matched_active.is_empty() ||
      proposed_join.rank() > effective_minimum.rank()
    ) {
    Some(proposed_join)
  } else {
    None
  }

  // Detect Require(c) vs Prohibit(c) contradictions across active rules.
  for r1 in matched_active {
    for ob1 in r1.obligations {
      if ob1 is Require(c1) {
        for r2 in matched_active {
          for ob2 in r2.obligations {
            if ob2 is Prohibit(c2) && c1 == c2 {
              push_unique_conflict(
                conflicts,
                ObligationContradiction(
                  condition=c1,
                  require_authority=r1.authority,
                  prohibit_authority=r2.authority,
                ),
              )
            }
          }
        }
      }
    }
  }
  conflicts.sort_by(PolicyConflict::compare)

  // Determine classification state: missing required active classification wins.
  missing_schemes.sort_by(SchemeId::compare)
  let missing_scheme : SchemeId? = if missing_schemes.is_empty() {
    None
  } else {
    Some(missing_schemes[0])
  }

  let classification : RiskClassificationState = match missing_scheme {
    Some(scheme) =>
      MissingRequired(
        scheme~,
        reason="Required risk classification for scheme `\{scheme.to_string()}` is missing.",
      )
    None =>
      if !all_active_classes.is_empty() {
        let sorted = all_active_classes.copy()
        sorted.sort_by(compare_declared_classification)
        let top = sorted[0]
        Classified(
          scheme=top.scheme,
          category=top.category,
          status=Active,
          reason=top.reason,
          provenance=Declared,
        )
      } else if !all_proposed_classes.is_empty() {
        let sorted = all_proposed_classes.copy()
        sorted.sort_by(compare_declared_classification)
        let top = sorted[0]
        Classified(
          scheme=top.scheme,
          category=top.category,
          status=Proposed,
          reason=top.reason,
          provenance=Declared,
        )
      } else {
        NotRequired
      }
  }
  let unknown_classification = classification is MissingRequired(..)

  {
    effective_minimum,
    proposed_minimum,
    obligations: ReadOnlyArray::from_array(active_obligations),
    proposed_obligations: ReadOnlyArray::from_array(proposed_obligations),
    classification,
    unknown_classification,
    matched_rules: ReadOnlyArray::from_array(matched_wire),
    conflicts: ReadOnlyArray::from_array(conflicts),
  }
}

///|
/// Evaluates `rules` against `target`, enforcing monotone inheritance and
/// obligation preservation.
pub fn evaluate_policy(
  rules : ReadOnlyArray[PolicyRule],
  target : PolicyTarget,
) -> PolicyEvaluation {
  evaluate_policy_across_targets(rules, [target])
}

///|
fn parse_obligations_value(val : @okf.Value) -> Array[PolicyObligation] {
  let out : Array[PolicyObligation] = []
  for raw in val.as_texts() {
    match (Some(PolicyObligation::of_text(raw)) catch { _ => None }) {
      Some(ob) => push_unique_obligation(out, ob)
      None => ()
    }
  }
  out.sort_by(PolicyObligation::compare)
  out
}

///|
fn parse_bool_text(val : @okf.Value?) -> Bool {
  match val.bind(@okf.Value::as_text) {
    Some(raw) => raw.trim().to_owned().to_lower() == "true"
    None => false
  }
}

///|
/// Decodes `risk_classification` (preferred) or trial `x-risk-classification`
/// frontmatter from `doc`.
pub fn parse_risk_classification(
  doc : @okf.Document,
  authority~ : AuthorityScope,
) -> DeclaredRiskClassification? {
  let meta = doc.metadata()
  let selected = match meta.get("risk_classification") {
    Some(v) => Some(v)
    None => meta.get("x-risk-classification")
  }
  guard selected is Some(Mapping(fields)) else { return None }
  let scheme_raw = fields
    .get("scheme")
    .bind(@okf.Value::as_text)
    .unwrap_or("default")
  let scheme = SchemeId(scheme_raw) catch { _ => SchemeId::default_scheme() }
  let category_raw = match fields.get("category").bind(@okf.Value::as_text) {
    Some(c) => c
    None => return None
  }
  let category = RiskCategory(category_raw) catch { _ => return None }
  let status = match fields.get("status").bind(@okf.Value::as_text) {
    Some(s) => PolicyStatus::of_text(s).unwrap_or(Active)
    None => Active
  }
  let reason = match fields.get("reason").bind(@okf.Value::as_text) {
    Some(r) if !r.trim().is_empty() => Some(r.trim().to_owned())
    _ => None
  }
  Some({ scheme, category, status, reason, authority, })
}

///|
/// Decodes `risk_policy` (preferred) or trial `x-risk-policy` frontmatter from
/// `doc` into one or more `PolicyRule` values scoped by `base_selector`.
///
/// Supports category-keyed `minimum-assurance` / `minimum_assurance` mappings
/// (such as `{local: 1, shared: 2, critical: 3}`) as well as single-tier
/// defaults, `status: active | proposed`, `requires_classification`, and
/// `mandatory-conditions` / `mandatory_conditions`.
pub fn parse_risk_policy_rules(
  doc : @okf.Document,
  authority~ : AuthorityScope,
  base_selector~ : PolicySelector = PolicySelector::any(),
  id_prefix~ : String = "policy",
) -> ReadOnlyArray[PolicyRule] {
  let meta = doc.metadata()
  let selected = match meta.get("risk_policy") {
    Some(v) => Some(v)
    None => meta.get("x-risk-policy")
  }
  guard selected is Some(Mapping(fields)) else { return [] }
  let scheme_raw = fields
    .get("scheme")
    .bind(@okf.Value::as_text)
    .unwrap_or("default")
  let scheme = SchemeId(scheme_raw) catch { _ => SchemeId::default_scheme() }
  let status = match fields.get("status").bind(@okf.Value::as_text) {
    Some(s) => PolicyStatus::of_text(s).unwrap_or(Active)
    None => Active
  }
  let requires_classification = parse_bool_text(
    match fields.get("requires_classification") {
      Some(v) => Some(v)
      None => fields.get("requires-classification")
    },
  )
  let rationale = match fields.get("reason").bind(@okf.Value::as_text) {
    Some(r) if !r.trim().is_empty() => Some(r.trim().to_owned())
    _ => None
  }
  let cond_field = match fields.get("mandatory-conditions") {
    Some(v) => Some(v)
    None => fields.get("mandatory_conditions")
  }
  let global_obs : Array[PolicyObligation] = []
  let per_cat_obs : Map[String, Array[PolicyObligation]] = Map([])
  match cond_field {
    Some(Mapping(cat_map)) =>
      for entry in cat_map.entries() {
        per_cat_obs[entry.0.trim().to_owned().to_lower()] = parse_obligations_value(
          entry.1,
        )
      }
    Some(other) =>
      for ob in parse_obligations_value(other) {
        push_unique_obligation(global_obs, ob)
      }
    None => ()
  }

  let min_field = match fields.get("minimum-assurance") {
    Some(v) => Some(v)
    None => fields.get("minimum_assurance")
  }
  let rules : Array[PolicyRule] = []
  let emitted_cat_obs : Array[String] = []
  let mut fallback_tier_for_cat_obs : AssuranceTier = SeparateActors
  match min_field {
    Some(Mapping(cat_map)) => {
      let entries = cat_map.entries().iter().collect()
      entries.sort_by((a, b) => a.0.lexical_compare(b.0))
      for entry in entries {
        let (raw_cat, raw_tier) = entry
        let cat = RiskCategory(raw_cat) catch { _ => continue }
        let tier = match raw_tier.as_text().bind(AssuranceTier::of_text) {
          Some(t) => t
          None => continue
        }
        let obs = global_obs.copy()
        match per_cat_obs.get(cat.to_string()) {
          Some(extra) => {
            emitted_cat_obs.push(cat.to_string())
            for ob in extra {
              push_unique_obligation(obs, ob)
            }
          }
          None => ()
        }
        obs.sort_by(PolicyObligation::compare)
        rules.push({
          id: "\{id_prefix}:\{scheme.to_string()}:\{cat.to_string()}",
          scheme,
          status,
          authority,
          selector: { ..base_selector, categories: [cat], },
          minimum: tier,
          obligations: ReadOnlyArray::from_array(obs),
          requires_classification: false,
          rationale,
        })
      }
      if requires_classification {
        rules.push({
          id: "\{id_prefix}:\{scheme.to_string()}:classification-required",
          scheme,
          status,
          authority,
          selector: { ..base_selector, categories: [], },
          minimum: SeparateActors,
          obligations: ReadOnlyArray::from_array(global_obs),
          requires_classification: true,
          rationale,
        })
      }
    }
    Some(Scalar(raw_tier)) =>
      if AssuranceTier::of_text(raw_tier) is Some(tier) {
        fallback_tier_for_cat_obs = tier
        rules.push({
          id: "\{id_prefix}:\{scheme.to_string()}",
          scheme,
          status,
          authority,
          selector: base_selector,
          minimum: tier,
          obligations: ReadOnlyArray::from_array(global_obs),
          requires_classification,
          rationale,
        })
      } else if requires_classification || !global_obs.is_empty() {
        rules.push({
          id: "\{id_prefix}:\{scheme.to_string()}",
          scheme,
          status,
          authority,
          selector: base_selector,
          minimum: SeparateActors,
          obligations: ReadOnlyArray::from_array(global_obs),
          requires_classification,
          rationale,
        })
      }
    _ =>
      if requires_classification || !global_obs.is_empty() {
        rules.push({
          id: "\{id_prefix}:\{scheme.to_string()}",
          scheme,
          status,
          authority,
          selector: base_selector,
          minimum: SeparateActors,
          obligations: ReadOnlyArray::from_array(global_obs),
          requires_classification,
          rationale,
        })
      }
  }
  // Emit any category-specific mandatory obligations not already attached to a
  // mapped minimum-assurance entry (covers scalar, omitted, and partial maps).
  let extra_cat_entries : Array[(String, Array[PolicyObligation])] = per_cat_obs
    .iter()
    .collect()
  extra_cat_entries.sort_by((a, b) => a.0.lexical_compare(b.0))
  for entry in extra_cat_entries {
    let (raw_cat, extra_obs) = entry
    if extra_obs.is_empty() || emitted_cat_obs.contains(raw_cat) {
      continue
    }
    let cat = RiskCategory(raw_cat) catch { _ => continue }
    let obs = global_obs.copy()
    for ob in extra_obs {
      push_unique_obligation(obs, ob)
    }
    obs.sort_by(PolicyObligation::compare)
    rules.push({
      id: "\{id_prefix}:\{scheme.to_string()}:\{cat.to_string()}:obligations",
      scheme,
      status,
      authority,
      selector: { ..base_selector, categories: [cat], },
      minimum: fallback_tier_for_cat_obs,
      obligations: ReadOnlyArray::from_array(obs),
      requires_classification: false,
      rationale,
    })
  }
  ReadOnlyArray::from_array(rules)
}

///|
pub extend PolicyValueError with Eq::{not_equal, equal}

///|
pub extend PolicyValueError with @debug.Debug::{to_repr}

///|
pub extend AssuranceTier with Eq::{not_equal, equal}

///|
pub extend AssuranceTier with Compare::{compare}

///|
pub extend AssuranceTier with @debug.Debug::{to_repr}

///|
pub extend PolicyStatus with Eq::{not_equal, equal}

///|
pub extend PolicyStatus with @debug.Debug::{to_repr}

///|
pub extend LinkProvenance with Eq::{not_equal, equal}

///|
pub extend LinkProvenance with @debug.Debug::{to_repr}

///|
pub extend SchemeId with Eq::{not_equal, equal}

///|
pub extend SchemeId with Compare::{compare}

///|
pub extend SchemeId with @debug.Debug::{to_repr}

///|
pub extend RiskCategory with Eq::{not_equal, equal}

///|
pub extend RiskCategory with Compare::{compare}

///|
pub extend RiskCategory with @debug.Debug::{to_repr}

///|
pub extend ConditionId with Eq::{not_equal, equal}

///|
pub extend ConditionId with Compare::{compare}

///|
pub extend ConditionId with @debug.Debug::{to_repr}

///|
pub extend PolicyObligation with Eq::{not_equal, equal}

///|
pub extend PolicyObligation with Compare::{compare}

///|
pub extend PolicyObligation with @debug.Debug::{to_repr}

///|
pub extend AuthorityScope with Eq::{not_equal, equal}

///|
pub extend AuthorityScope with Compare::{compare}

///|
pub extend AuthorityScope with @debug.Debug::{to_repr}

///|
pub extend DeclaredRiskClassification with Eq::{not_equal, equal}

///|
pub extend DeclaredRiskClassification with @debug.Debug::{to_repr}

///|
pub extend RiskClassificationState with Eq::{not_equal, equal}

///|
pub extend RiskClassificationState with @debug.Debug::{to_repr}

///|
pub extend PolicySelector with Eq::{not_equal, equal}

///|
pub extend PolicySelector with @debug.Debug::{to_repr}

///|
pub extend PolicyRule with Eq::{not_equal, equal}

///|
pub extend PolicyRule with @debug.Debug::{to_repr}

///|
pub extend PolicyTarget with Eq::{not_equal, equal}

///|
pub extend PolicyTarget with @debug.Debug::{to_repr}

///|
pub extend PolicyConflict with Eq::{not_equal, equal}

///|
pub extend PolicyConflict with @debug.Debug::{to_repr}

///|
pub extend MatchedPolicyRule with Eq::{not_equal, equal}

///|
pub extend MatchedPolicyRule with @debug.Debug::{to_repr}

///|
pub extend PolicyEvaluation with Eq::{not_equal, equal}

///|
pub extend PolicyEvaluation with @debug.Debug::{to_repr}
