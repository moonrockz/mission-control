///|
/// Effective narrowing ceiling computed from ancestor policy layers over a
/// trusted `ModelCatalog`, used by `check_narrowing_compatible`.
///
/// Tracks surviving candidates, explicitly excluded/denied models (from YAML
/// `exclude`, cross-step relations, and strict Rego denials), active allowlist
/// status, and the shared aggregate Rego VM step budget.
#derive(Eq, Debug)
pub struct EffectiveCeiling {
  priv catalog : ModelCatalog
  priv surviving : ReadOnlyArray[@agents_core.ModelDescriptor]
  priv excluded : ReadOnlyArray[@agents_core.ModelDescriptor]
  priv has_active_allowlist : Bool
  priv initial_budget_limit : Int32
  priv remaining_steps : Int32
  priv steps_consumed : Int32
}

///|
/// Starts an unrestricted `EffectiveCeiling` from a trusted `ModelCatalog`
/// with one shared aggregate Rego `step_budget`.
pub fn EffectiveCeiling::from_catalog(
  catalog : ModelCatalog,
  step_budget~ : @rego_vm.StepBudget = @rego_vm.StepBudget::default(),
) -> EffectiveCeiling {
  let limit = step_budget.limit()
  {
    catalog,
    surviving: catalog.entries(),
    excluded: [],
    has_active_allowlist: false,
    initial_budget_limit: limit,
    remaining_steps: limit,
    steps_consumed: 0,
  }
}

///|
/// Returns the trusted catalog backing this ceiling.
pub fn EffectiveCeiling::catalog(self : EffectiveCeiling) -> ModelCatalog {
  self.catalog
}

///|
/// Returns the canonical surviving candidates permitted by ancestor layers.
pub fn EffectiveCeiling::surviving(
  self : EffectiveCeiling,
) -> ReadOnlyArray[@agents_core.ModelDescriptor] {
  self.surviving
}

///|
/// Returns the catalog models explicitly excluded or denied by ancestor layers
/// (via YAML `exclude`, cross-step relations, or strict Rego policies).
pub fn EffectiveCeiling::excluded(
  self : EffectiveCeiling,
) -> ReadOnlyArray[@agents_core.ModelDescriptor] {
  self.excluded
}

///|
/// Reports whether any ancestor layer established an active `allow` list.
pub fn EffectiveCeiling::has_active_allowlist(self : EffectiveCeiling) -> Bool {
  self.has_active_allowlist
}

///|
/// Returns the remaining shared aggregate Rego VM step budget for this ceiling.
pub fn EffectiveCeiling::remaining_steps(self : EffectiveCeiling) -> Int32 {
  self.remaining_steps
}

///|
/// Returns the total Rego VM steps consumed while constructing this ceiling.
pub fn EffectiveCeiling::steps_consumed(self : EffectiveCeiling) -> Int32 {
  self.steps_consumed
}

///|
fn descriptor_in_list(
  list : ReadOnlyArray[@agents_core.ModelDescriptor],
  target : @agents_core.ModelDescriptor,
) -> Bool {
  for d in list {
    if d.provider() == target.provider() && d.id() == target.id() {
      return true
    }
  }
  false
}

///|
fn descriptor_in_array(
  list : Array[@agents_core.ModelDescriptor],
  target : @agents_core.ModelDescriptor,
) -> Bool {
  for d in list {
    if d.provider() == target.provider() && d.id() == target.id() {
      return true
    }
  }
  false
}

///|
fn find_prior_step(
  prior_steps : ArrayView[PriorStepSelection],
  reference : StepReference,
) -> @agents_core.ModelDescriptor? {
  // Scan in reverse so the most recent selection for a repeated stage/step name wins.
  let mut idx = prior_steps.length() - 1
  while idx >= 0 {
    if prior_steps[idx].reference() == reference {
      return Some(prior_steps[idx].descriptor())
    }
    idx -= 1
  }
  None
}

///|
/// Result of applying all four narrowing steps of a single `LevelPolicy`
/// (YAML `allow`, fail-closed YAML `exclude`, cross-step relations, and strict
/// aggregate-budgeted Rego) onto a surviving candidate set.
priv struct LayerNarrowResult {
  surviving : Array[@agents_core.ModelDescriptor]
  denied_models : Array[@agents_core.ModelDescriptor]
  matched_excludes : Array[String]
  cross_step_denials : Array[String]
  rego_denials : Array[String]
  layer_steps : Int32
  blocked : BlockReason?
}

///|
/// Shared single source of truth for narrowing one policy layer across both
/// `resolve_model` and `EffectiveCeiling` / `check_narrowing_compatible`.
fn narrow_one_layer(
  initial_surviving : Array[@agents_core.ModelDescriptor],
  policy : LevelPolicy,
  level : PolicyLevel,
  context : ResolutionContext,
  prior_steps : ArrayView[PriorStepSelection],
  initial_limit : Int32,
  remaining_steps : Ref[Int32],
  total_consumed : Ref[Int32],
) -> LayerNarrowResult {
  let matched_excludes : Array[String] = []
  let cross_step_denials : Array[String] = []
  let rego_denials : Array[String] = []
  let denied_models : Array[@agents_core.ModelDescriptor] = []
  let layer_steps : Ref[Int32] = { val: 0, }

  // 1. YAML `allow`
  let after_allow : Array[@agents_core.ModelDescriptor] = if policy
    .allow()
    .is_empty() {
    initial_surviving
  } else {
    let kept : Array[@agents_core.ModelDescriptor] = []
    for desc in initial_surviving {
      let mut allowed = false
      for m in policy.allow() {
        if m.matches_allow(desc) {
          allowed = true
          break
        }
      }
      if allowed {
        kept.push(desc)
      }
    }
    kept
  }

  // 2. YAML fail-closed `exclude`
  let mut surviving : Array[@agents_core.ModelDescriptor] = []
  for desc in after_allow {
    let mut is_excluded = false
    for m in policy.exclude() {
      if m.matches_exclude(desc) {
        is_excluded = true
        let label = "exclude \{m.describe()} matched \{desc.provider()}/\{desc.id()}"
        if !matched_excludes.contains(label) {
          matched_excludes.push(label)
        }
      }
    }
    if is_excluded {
      if !descriptor_in_array(denied_models, desc) {
        denied_models.push(desc)
      }
    } else {
      surviving.push(desc)
    }
  }

  // 3. Cross-step relations (`different-family-from`, `different-model-from`)
  let family_priors : Array[(StepReference, @agents_core.ModelDescriptor)] = []
  for step_ref in policy.different_family_from() {
    match find_prior_step(prior_steps, step_ref) {
      Some(prior_desc) => family_priors.push((step_ref, prior_desc))
      None =>
        return {
          surviving,
          denied_models,
          matched_excludes,
          cross_step_denials,
          rego_denials,
          layer_steps: layer_steps.val,
          blocked: Some(PriorStepMissing(level~, reference=step_ref)),
        }
    }
  }
  let model_priors : Array[(StepReference, @agents_core.ModelDescriptor)] = []
  for step_ref in policy.different_model_from() {
    match find_prior_step(prior_steps, step_ref) {
      Some(prior_desc) => model_priors.push((step_ref, prior_desc))
      None =>
        return {
          surviving,
          denied_models,
          matched_excludes,
          cross_step_denials,
          rego_denials,
          layer_steps: layer_steps.val,
          blocked: Some(PriorStepMissing(level~, reference=step_ref)),
        }
    }
  }
  if !family_priors.is_empty() || !model_priors.is_empty() {
    let after_cross : Array[@agents_core.ModelDescriptor] = []
    for desc in surviving {
      let mut denied = false
      for pair in family_priors {
        let (step_ref, prior_desc) = pair
        match (desc.family(), prior_desc.family()) {
          (Some(cf), Some(pf)) if cf != pf => ()
          (None, _) | (_, None) => {
            denied = true
            let msg = "different-family-from: \{step_ref} (unknown family)"
            if !cross_step_denials.contains(msg) {
              cross_step_denials.push(msg)
            }
          }
          _ => {
            denied = true
            let msg = "different-family-from: \{step_ref}"
            if !cross_step_denials.contains(msg) {
              cross_step_denials.push(msg)
            }
          }
        }
      }
      for pair in model_priors {
        let (step_ref, prior_desc) = pair
        if desc.provider() == prior_desc.provider() &&
          desc.id() == prior_desc.id() {
          denied = true
          let msg = "different-model-from: \{step_ref}"
          if !cross_step_denials.contains(msg) {
            cross_step_denials.push(msg)
          }
        }
      }
      if denied {
        if !descriptor_in_array(denied_models, desc) {
          denied_models.push(desc)
        }
      } else {
        after_cross.push(desc)
      }
    }
    surviving = after_cross
  }

  // 4. Strict aggregate-budgeted OPA Rego policy on surviving candidates
  if policy.rego() is Some(rego_policy) {
    let after_rego : Array[@agents_core.ModelDescriptor] = []
    for desc in surviving {
      match
        evaluate_rego_candidate(
          rego_policy, desc, level, context, prior_steps, initial_limit, remaining_steps,
          total_consumed, layer_steps,
        ) {
        Allowed => after_rego.push(desc)
        Denied(reasons) => {
          for r in reasons {
            if !rego_denials.contains(r) {
              rego_denials.push(r)
            }
          }
          if !descriptor_in_array(denied_models, desc) {
            denied_models.push(desc)
          }
        }
        Failed(detail) =>
          return {
            surviving,
            denied_models,
            matched_excludes,
            cross_step_denials,
            rego_denials,
            layer_steps: layer_steps.val,
            blocked: Some(RegoEvaluationError(level~, detail~)),
          }
      }
    }
    surviving = after_rego
  }

  {
    surviving,
    denied_models,
    matched_excludes,
    cross_step_denials,
    rego_denials,
    layer_steps: layer_steps.val,
    blocked: None,
  }
}

///|
/// Applies one `LevelPolicy` onto an `EffectiveCeiling` using the exact same
/// YAML allow/exclude, cross-step relation, and strict aggregate-budgeted Rego
/// narrowing semantics as `resolve_model`.
///
/// Fails closed with `EvaluationBlocked` if a cross-step reference is missing
/// or if Rego evaluation raises an error or exhausts the shared step budget.
pub fn EffectiveCeiling::apply_layer(
  self : EffectiveCeiling,
  policy : LevelPolicy,
  level~ : PolicyLevel = Run,
  prior_steps~ : ArrayView[PriorStepSelection] = [],
  context~ : ResolutionContext = ResolutionContext(),
) -> EffectiveCeiling raise WideningError {
  let remaining : Ref[Int32] = { val: self.remaining_steps, }
  let total : Ref[Int32] = { val: self.steps_consumed, }
  let res = narrow_one_layer(
    self.surviving.iter().collect(),
    policy,
    level,
    context,
    prior_steps,
    self.initial_budget_limit,
    remaining,
    total,
  )
  if res.blocked is Some(reason) {
    raise EvaluationBlocked(reason~)
  }
  let next_excluded : Array[@agents_core.ModelDescriptor] = self.excluded
    .iter()
    .collect()
  // Record catalog models excluded by YAML `exclude`.
  for desc in self.catalog.entries() {
    let mut excl = false
    for m in policy.exclude() {
      if m.matches_exclude(desc) {
        excl = true
        break
      }
    }
    if excl && !descriptor_in_array(next_excluded, desc) {
      next_excluded.push(desc)
    }
  }
  // Record models denied by cross-step relations or Rego rules in this layer.
  for desc in res.denied_models {
    if !descriptor_in_array(next_excluded, desc) {
      next_excluded.push(desc)
    }
  }
  {
    catalog: self.catalog,
    surviving: ReadOnlyArray::from_array(res.surviving),
    excluded: ReadOnlyArray::from_array(next_excluded),
    has_active_allowlist: self.has_active_allowlist ||
    !policy.allow().is_empty(),
    initial_budget_limit: self.initial_budget_limit,
    remaining_steps: remaining.val,
    steps_consumed: total.val,
  }
}

///|
/// Computes the `EffectiveCeiling` produced by applying a sequence of ancestor
/// layers over a trusted `ModelCatalog`, including YAML allow/exclude,
/// cross-step relations, and strict Rego rules sharing one aggregate
/// `step_budget`.
pub fn EffectiveCeiling::from_layers(
  catalog : ModelCatalog,
  layers : ArrayView[LevelPolicy],
  level~ : PolicyLevel = Run,
  prior_steps~ : ArrayView[PriorStepSelection] = [],
  context~ : ResolutionContext = ResolutionContext(),
  step_budget~ : @rego_vm.StepBudget = @rego_vm.StepBudget::default(),
) -> EffectiveCeiling raise WideningError {
  let mut ceiling = EffectiveCeiling::from_catalog(catalog, step_budget~)
  for layer in layers {
    ceiling = ceiling.apply_layer(layer, level~, prior_steps~, context~)
  }
  ceiling
}

///|
/// Computes the `EffectiveCeiling` produced by applying all five levels of a
/// `PolicyStack` (`workspace -> workflow_chain -> stage -> step -> run_chain`)
/// over a trusted `ModelCatalog` with each layer's exact `PolicyLevel`.
pub fn EffectiveCeiling::from_stack(
  catalog : ModelCatalog,
  stack : PolicyStack,
  prior_steps~ : ArrayView[PriorStepSelection] = [],
  context~ : ResolutionContext = ResolutionContext(),
  step_budget~ : @rego_vm.StepBudget = @rego_vm.StepBudget::default(),
) -> EffectiveCeiling raise WideningError {
  let mut ceiling = EffectiveCeiling::from_catalog(catalog, step_budget~)
  for level in PolicyLevel::all() {
    for layer in layers_for_level(stack, level) {
      ceiling = ceiling.apply_layer(
        layer.policy(),
        level~,
        prior_steps~,
        context~,
      )
    }
  }
  ceiling
}

///|
/// Pure update-time narrowing compatibility check aligned with resolution-time
/// intersection across YAML allow/exclude, cross-step relations, and strict
/// aggregate-budgeted Rego rules.
///
/// Rejects `candidate_layer` with `WideningError` if it attempts to:
/// 1. Re-allow or select a model excluded/denied by `effective_ceiling`
///    (`ExcludedModelReallowed`),
/// 2. Target a catalog model outside an active higher allowlist
///    (`OutsideHigherAllowlist`),
/// 3. Fail closed during cross-step or Rego narrowing (`EvaluationBlocked`), or
/// 4. Declare a `default` absent from the catalog or eliminated by the
///    narrowed ceiling (`InvalidDefault`).
///
/// Otherwise returns the narrowed `EffectiveCeiling` sharing the decremented
/// aggregate step budget.
pub fn check_narrowing_compatible(
  effective_ceiling : EffectiveCeiling,
  candidate_layer : LevelPolicy,
  level~ : PolicyLevel = Run,
  prior_steps~ : ArrayView[PriorStepSelection] = [],
  context~ : ResolutionContext = ResolutionContext(),
) -> EffectiveCeiling raise WideningError {
  // 1. Reject any allow matcher or default targeting an already-excluded/denied model.
  for matcher in candidate_layer.allow() {
    for excl in effective_ceiling.excluded() {
      if matcher.matches_allow(excl) {
        raise ExcludedModelReallowed(descriptor=excl)
      }
    }
  }
  if candidate_layer.default_model() is Some(sel) {
    for excl in effective_ceiling.excluded() {
      if sel.matches(excl) {
        raise ExcludedModelReallowed(descriptor=excl)
      }
    }
  }
  // 2. Reject any allow matcher or default targeting a catalog model outside an active allowlist.
  if effective_ceiling.has_active_allowlist() {
    for matcher in candidate_layer.allow() {
      for desc in effective_ceiling.catalog().entries() {
        if matcher.matches_allow(desc) &&
          !descriptor_in_list(effective_ceiling.surviving(), desc) {
          raise OutsideHigherAllowlist(descriptor=desc)
        }
      }
    }
    if candidate_layer.default_model() is Some(sel) {
      match effective_ceiling.catalog().find(sel) {
        Some(desc) =>
          if !descriptor_in_list(effective_ceiling.surviving(), desc) {
            raise OutsideHigherAllowlist(descriptor=desc)
          }
        None => ()
      }
    }
  }
  // 3. Reject default absent from catalog before evaluating layer narrowing.
  if candidate_layer.default_model() is Some(sel) {
    if effective_ceiling.catalog().find(sel) is None {
      raise InvalidDefault(
        selector=sel,
        reason="default model is absent from trusted catalog",
      )
    }
  }
  // 4. Apply full layer narrowing (YAML + cross-step + strict Rego with shared budget).
  let narrowed = effective_ceiling.apply_layer(
    candidate_layer,
    level~,
    prior_steps~,
    context~,
  )
  // 5. Verify candidate_layer's default survived the narrowed ceiling.
  if candidate_layer.default_model() is Some(sel) {
    match effective_ceiling.catalog().find(sel) {
      Some(desc) =>
        if !descriptor_in_list(narrowed.surviving(), desc) {
          raise InvalidDefault(
            selector=sel,
            reason="default model is excluded or denied by layer",
          )
        }
      None =>
        raise InvalidDefault(
          selector=sel,
          reason="default model is absent from trusted catalog",
        )
    }
  }
  narrowed
}

///|
/// Pure input request for five-level model policy resolution.
pub struct ResolutionRequest {
  priv catalog : ModelCatalog
  priv available : ReadOnlyArray[ExactModelSelector]
  priv stack : PolicyStack
  priv prior_steps : ReadOnlyArray[PriorStepSelection]
  priv context : ResolutionContext
  priv step_budget : @rego_vm.StepBudget
}

///|
/// Constructs a `ResolutionRequest`.
///
/// `available` identifies which `(provider, id)` models are currently available
/// at runtime. `step_budget` sets one shared aggregate VM step budget across
/// all Rego evaluations (default `100,000` steps).
pub fn ResolutionRequest::ResolutionRequest(
  catalog~ : ModelCatalog,
  available~ : ArrayView[ExactModelSelector],
  stack~ : PolicyStack,
  prior_steps~ : ArrayView[PriorStepSelection] = [],
  context~ : ResolutionContext = ResolutionContext(),
  step_budget~ : @rego_vm.StepBudget = @rego_vm.StepBudget::default(),
) -> ResolutionRequest {
  {
    catalog,
    available: ReadOnlyArray::from_array(available.to_owned()),
    stack,
    prior_steps: ReadOnlyArray::from_array(prior_steps.to_owned()),
    context,
    step_budget,
  }
}

///|
/// Convenience helper returning `ExactModelSelector` values for every model in
/// `catalog` (useful when all cataloged models are available at runtime).
pub fn all_catalog_available(
  catalog : ModelCatalog,
) -> ReadOnlyArray[ExactModelSelector] {
  let out : Array[ExactModelSelector] = []
  for desc in catalog.entries() {
    let sel : ExactModelSelector = { provider: desc.provider(), id: desc.id(), }
    out.push(sel)
  }
  ReadOnlyArray::from_array(out)
}

///|
fn find_effective_default(stack : PolicyStack) -> EffectiveDefaultRecord? {
  // Scan reverse order: innermost run_chain -> step -> stage -> innermost workflow_chain -> workspace.
  let runs = stack.run_chain()
  let mut i = runs.length() - 1
  while i >= 0 {
    let layer = runs[i]
    if layer.policy().default_model() is Some(selector) {
      return Some({ level: Run, layer_id: Some(layer.layer_id()), selector, })
    }
    i -= 1
  }
  if stack.step() is Some(layer) {
    if layer.policy().default_model() is Some(selector) {
      return Some({ level: Step, layer_id: Some(layer.layer_id()), selector, })
    }
  }
  if stack.stage() is Some(layer) {
    if layer.policy().default_model() is Some(selector) {
      return Some({ level: Stage, layer_id: Some(layer.layer_id()), selector, })
    }
  }
  let workflows = stack.workflow_chain()
  let mut j = workflows.length() - 1
  while j >= 0 {
    let layer = workflows[j]
    if layer.policy().default_model() is Some(selector) {
      return Some({
        level: Workflow,
        layer_id: Some(layer.layer_id()),
        selector,
      })
    }
    j -= 1
  }
  if stack.workspace() is Some(layer) {
    if layer.policy().default_model() is Some(selector) {
      return Some({
        level: Workspace,
        layer_id: Some(layer.layer_id()),
        selector,
      })
    }
  }
  None
}

///|
fn layers_for_level(
  stack : PolicyStack,
  level : PolicyLevel,
) -> Array[PolicyLayer] {
  match level {
    Workspace =>
      match stack.workspace() {
        Some(l) => [l]
        None => []
      }
    Workflow => stack.workflow_chain().iter().collect()
    Stage =>
      match stack.stage() {
        Some(l) => [l]
        None => []
      }
    Step =>
      match stack.step() {
        Some(l) => [l]
        None => []
      }
    Run => stack.run_chain().iter().collect()
  }
}

///|
fn record_eliminations(
  before : Array[@agents_core.ModelDescriptor],
  after : Array[@agents_core.ModelDescriptor],
  level : PolicyLevel,
  first_excluded_at : Map[(String, String), PolicyLevel],
) -> Unit {
  for desc in before {
    if !descriptor_in_array(after, desc) {
      let key = descriptor_key(desc)
      if !first_excluded_at.contains(key) {
        first_excluded_at[key] = level
      }
    }
  }
}

///|
fn is_available(
  available : ReadOnlyArray[ExactModelSelector],
  desc : @agents_core.ModelDescriptor,
) -> Bool {
  for sel in available {
    if sel.matches(desc) {
      return true
    }
  }
  false
}

///|
fn level_denial_hint(
  traces : Array[LevelEvaluationTrace],
  level : PolicyLevel,
) -> String {
  for entry in traces {
    if entry.level() == level {
      match entry.status() {
        Evaluated(summary) => {
          let hints : Array[String] = []
          for lt in summary.layer_traces() {
            for d in lt.cross_step_denials() {
              if !hints.contains(d) {
                hints.push(d)
              }
            }
            for e in lt.matched_excludes() {
              if !hints.contains(e) {
                hints.push(e)
              }
            }
            for r in lt.rego_denials() {
              if !hints.contains(r) {
                hints.push(r)
              }
            }
          }
          if !hints.is_empty() {
            return " (" + hints.join("; ") + ")"
          }
        }
        _ => ()
      }
    }
  }
  ""
}

///|
fn make_blocked_outcome(
  context : ResolutionContext,
  effective_default : EffectiveDefaultRecord?,
  trace : Array[LevelEvaluationTrace],
  blocking_source : BlockingSource,
  reason : BlockReason,
) -> ResolutionOutcome {
  let summary = match reason {
    DefaultUnknown(declared_at~, selector~) =>
      "DefaultUnknown: default model `\{selector}` declared at \{declared_at} is absent from the trusted model catalog"
    DefaultExcluded(blocking_level~, declared_at~, selector~) => {
      let hint = level_denial_hint(trace, blocking_level)
      "DefaultExcluded: default model `\{selector}` declared at \{declared_at} was excluded at \{blocking_level}\{hint}"
    }
    DefaultUnavailable(declared_at~, selector~) =>
      "DefaultUnavailable: default model `\{selector}` declared at \{declared_at} is allowed by policy but unavailable at RuntimeAvailability"
    NoAllowedModel(level~) =>
      match level {
        Some(lv) => {
          let hint = level_denial_hint(trace, lv)
          "NoAllowedModel: zero allowed models remain after \{lv} policy evaluation\{hint}"
        }
        None =>
          "NoAllowedModel: zero policy-allowed models are available at RuntimeAvailability"
      }
    NoDefaultConfigured(candidates~) =>
      "NoDefaultConfigured: \{candidates.length()} allowed available models remain with no exact default configured"
    PriorStepMissing(level~, reference~) =>
      "PriorStepMissing: \{level} policy references prior step `\{reference}` which is absent from prior_steps"
    RegoEvaluationError(level~, detail~) =>
      "RegoEvaluationError at \{level}: \{detail}"
    ResourceLimitExceeded(level~, detail~) =>
      match level {
        Some(lv) => "ResourceLimitExceeded at \{lv}: \{detail}"
        None => "ResourceLimitExceeded: \{detail}"
      }
  }
  let suggested_actions : ReadOnlyArray[String] = match reason {
    DefaultUnknown(declared_at~, selector~) =>
      [
        "Add `\{selector}` to the trusted ModelCatalog or update the `default` declared at `\{declared_at}`.",
      ]
    DefaultExcluded(blocking_level~, declared_at~, selector~) =>
      [
        "Choose a `default` at `\{declared_at}` permitted by `\{blocking_level}`, or ask the `\{blocking_level}` owner to review the exclusion of `\{selector}`.",
      ]
    DefaultUnavailable(selector~, ..) =>
      [
        "Restore runtime availability for `\{selector}` or configure an available exact `default`.",
      ]
    NoAllowedModel(level~) =>
      match level {
        Some(lv) =>
          [
            "Relax conflicting policy constraints at `\{lv}` or add a qualifying model to the trusted catalog.",
          ]
        None =>
          ["Enable runtime availability for at least one policy-allowed model."]
      }
    NoDefaultConfigured(..) =>
      [
        "Declare an exact `(provider, id)` `default` at the workspace, workflow, stage, step, or run level.",
      ]
    PriorStepMissing(level~, reference~) =>
      [
        "Ensure prior step `\{reference}` runs and records its selection before evaluating `\{level}`.",
      ]
    RegoEvaluationError(level~, detail~) =>
      match detail {
        BudgetExceeded(..) =>
          [
            "Simplify the Rego policy at `\{level}` or configure a larger positive aggregate StepBudget.",
          ]
        _ =>
          [
            "Fix the Rego policy at `\{level}` so it executes cleanly under strict built-in errors and returns a boolean `allow` or string-set `deny`.",
          ]
      }
    ResourceLimitExceeded(..) =>
      ["Reduce policy or catalog resource usage within configured hard limits."]
  }
  let audit : ModelAuditRecord = {
    context,
    outcome: Blocked(reason),
    effective_default,
    trace: ReadOnlyArray::from_array(trace),
  }
  Blocked({ blocking_source, reason, summary, suggested_actions, audit, })
}

///|
/// Evaluates the five-level monotonic model selection policy stack
/// (`workspace -> workflow_chain -> stage -> step -> run_chain`) against the
/// trusted `ModelCatalog`, runtime availability, and `prior_steps`.
///
/// Pure and deterministic across `wasm`, `wasm-gc`, `js`, and `native`. Never
/// performs I/O and never silently falls back when the effective exact default
/// is unknown, excluded, or unavailable.
pub fn resolve_model(request : ResolutionRequest) -> ResolutionOutcome {
  let effective_default = find_effective_default(request.stack)
  let initial_limit = request.step_budget.limit()
  let remaining_steps : Ref[Int32] = { val: initial_limit, }
  let total_consumed : Ref[Int32] = { val: 0, }

  let mut surviving : Array[@agents_core.ModelDescriptor] = request.catalog
    .entries()
    .iter()
    .collect()
  let first_excluded_at : Map[(String, String), PolicyLevel] = Map([])
  let mut last_blocking_level : PolicyLevel? = None

  let trace : Array[LevelEvaluationTrace] = []
  let levels = PolicyLevel::all()
  let mut halted_error : (PolicyLevel, BlockReason)? = None

  for level in levels {
    if halted_error is Some(_) {
      trace.push({ level, status: NotEvaluated, })
      continue
    }
    let level_before = surviving.length()
    let layers = layers_for_level(request.stack, level)
    let layer_traces : Array[LayerEvaluationTrace] = []
    let mut level_steps : Int32 = 0
    let mut level_block : BlockReason? = None

    for layer in layers {
      let layer_before = surviving.length()
      let res = narrow_one_layer(
        surviving,
        layer.policy(),
        level,
        request.context,
        request.prior_steps[:],
        initial_limit,
        remaining_steps,
        total_consumed,
      )
      level_steps += res.layer_steps
      if res.blocked is Some(reason) {
        layer_traces.push({
          layer_id: layer.layer_id(),
          candidates_before: layer_before,
          candidates_after: res.surviving.length(),
          matched_excludes: ReadOnlyArray::from_array(res.matched_excludes),
          cross_step_denials: ReadOnlyArray::from_array(res.cross_step_denials),
          rego_denials: ReadOnlyArray::from_array(res.rego_denials),
          rego_steps_consumed: res.layer_steps,
        })
        level_block = Some(reason)
        break
      }
      record_eliminations(surviving, res.surviving, level, first_excluded_at)
      surviving = res.surviving
      layer_traces.push({
        layer_id: layer.layer_id(),
        candidates_before: layer_before,
        candidates_after: surviving.length(),
        matched_excludes: ReadOnlyArray::from_array(res.matched_excludes),
        cross_step_denials: ReadOnlyArray::from_array(res.cross_step_denials),
        rego_denials: ReadOnlyArray::from_array(res.rego_denials),
        rego_steps_consumed: res.layer_steps,
      })
    }

    match level_block {
      Some(reason) => {
        trace.push({
          level,
          status: Blocked({
            layer_traces: ReadOnlyArray::from_array(layer_traces),
            candidates_before: level_before,
            rego_steps_consumed: level_steps,
            reason,
          }),
        })
        halted_error = Some((level, reason))
      }
      None => {
        if level_before > 0 &&
          surviving.is_empty() &&
          last_blocking_level is None {
          last_blocking_level = Some(level)
        }
        trace.push({
          level,
          status: Evaluated({
            layer_traces: ReadOnlyArray::from_array(layer_traces),
            candidates_before: level_before,
            candidates_after: surviving.length(),
            rego_steps_consumed: level_steps,
          }),
        })
      }
    }
  }

  if halted_error is Some((level, reason)) {
    return make_blocked_outcome(
      request.context,
      effective_default,
      trace,
      PolicyLevel(level),
      reason,
    )
  }

  // Intersect policy-allowed set A (`surviving`) with runtime availability -> V.
  let available_surviving : Array[@agents_core.ModelDescriptor] = []
  for desc in surviving {
    if is_available(request.available, desc) {
      available_surviving.push(desc)
    }
  }

  // Exact default selection without silent fallback.
  match effective_default {
    Some(def_rec) => {
      let selector = def_rec.selector()
      let declared_at = def_rec.level()
      match request.catalog.find(selector) {
        None =>
          make_blocked_outcome(
            request.context,
            effective_default,
            trace,
            PolicyLevel(declared_at),
            DefaultUnknown(declared_at~, selector~),
          )
        Some(desc) =>
          if !descriptor_in_array(surviving, desc) {
            let blocking_level = match
              first_excluded_at.get(descriptor_key(desc)) {
              Some(lv) => lv
              None => Workspace
            }
            make_blocked_outcome(
              request.context,
              effective_default,
              trace,
              PolicyLevel(blocking_level),
              DefaultExcluded(blocking_level~, declared_at~, selector~),
            )
          } else if !descriptor_in_array(available_surviving, desc) {
            make_blocked_outcome(
              request.context,
              effective_default,
              trace,
              RuntimeAvailability,
              DefaultUnavailable(declared_at~, selector~),
            )
          } else {
            let audit : ModelAuditRecord = {
              context: request.context,
              outcome: Selected(desc),
              effective_default,
              trace: ReadOnlyArray::from_array(trace),
            }
            Selected({ descriptor: desc, audit, })
          }
      }
    }
    None =>
      if surviving.is_empty() {
        let blocking_source = match last_blocking_level {
          Some(lv) => PolicyLevel(lv)
          None => RuntimeAvailability
        }
        make_blocked_outcome(
          request.context,
          None,
          trace,
          blocking_source,
          NoAllowedModel(level=last_blocking_level),
        )
      } else if available_surviving.is_empty() {
        make_blocked_outcome(
          request.context,
          None,
          trace,
          RuntimeAvailability,
          NoAllowedModel(level=None),
        )
      } else if available_surviving.length() == 1 {
        let desc = available_surviving[0]
        let audit : ModelAuditRecord = {
          context: request.context,
          outcome: Selected(desc),
          effective_default: None,
          trace: ReadOnlyArray::from_array(trace),
        }
        Selected({ descriptor: desc, audit, })
      } else {
        make_blocked_outcome(
          request.context,
          None,
          trace,
          PolicyLevel(Run),
          NoDefaultConfigured(
            candidates=ReadOnlyArray::from_array(available_surviving),
          ),
        )
      }
  }
}
