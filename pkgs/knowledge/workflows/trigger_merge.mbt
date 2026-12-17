///|
/// Why a requested change could not replace the previous rule.
#derive(Eq, Debug)
pub(all) enum TriggerRefusal {
  Protected
  ChangesTarget
  ExpandsPolicy
  ShortensCooldown
  RemovesCondition
  ChangesPermit
  EnablesRule
}

///|
/// A decision in the order in which the resolver examined the packs.
#derive(Eq, Debug)
pub struct TriggerStep {
  layer : Layer
  source : StepSource
  line : Int32
  result : Result[TriggerRevision, TriggerRefusal]
}

///|
/// A local rule with its last accepted location and all merge decisions.
#derive(Eq, Debug)
pub struct EffectiveTrigger {
  rule : Trigger
  revision : TriggerRevision
  layer : Layer
  source : StepSource
  line : Int32
  steps : ReadOnlyArray[TriggerStep]
}

///|
fn effective_trigger(
  rule : Trigger,
  layer : Layer,
  source : StepSource,
  line : Int32,
  steps : ReadOnlyArray[TriggerStep],
) -> EffectiveTrigger {
  let revision = rule.revision()
  let step : TriggerStep = { layer, source, line, result: Ok(revision), }
  {
    rule,
    revision,
    layer,
    source,
    line,
    steps: ReadOnlyArray::from_array([..steps, step]),
  }
}

///|
fn TriggerRefusal::reason(self : TriggerRefusal) -> String {
  match self {
    Protected => "the trigger is protected"
    ChangesTarget => "the source or action would change"
    ExpandsPolicy => "the requested policy is less strict"
    ShortensCooldown => "the cooldown would decrease"
    RemovesCondition => "an inherited condition would be lost"
    ChangesPermit => "only the policy root can change the permit"
    EnablesRule => "the workspace cannot enable a disabled trigger"
  }
}

///|
fn Trigger::restrict(self : Trigger, change : TriggerRestriction) -> Trigger {
  {
    ..self,
    enabled: self.enabled && !change.disable,
    conditions: normalized_conditions([..self.conditions, ..change.conditions]),
    policy: change.policy.unwrap_or(self.policy),
    cooldown: match change.cooldown {
      Some(_) => change.cooldown
      None => self.cooldown
    },
  }
}

///|
/// Check the whole candidate before applying any part of it. A permit can
/// allow disabling an inherited rule, but never a different effect.
fn Trigger::refusal(self : Trigger, next : Trigger) -> TriggerRefusal? {
  if next.overridable != self.overridable {
    return Some(ChangesPermit)
  }
  if !self.overridable &&
    (
      next.enabled != self.enabled ||
      next.action != self.action ||
      next.source != self.source
    ) {
    return Some(Protected)
  }
  if next.enabled && !self.enabled {
    return Some(EnablesRule)
  }
  if next.action != self.action || next.source != self.source {
    return Some(ChangesTarget)
  }
  if next.policy < self.policy {
    return Some(ExpandsPolicy)
  }
  if self.cooldown is Some(before) {
    guard next.cooldown is Some(after) && after >= before else {
      return Some(ShortensCooldown)
    }
  }
  if self.conditions.iter().any(c => !next.conditions.contains(c)) {
    return Some(RemovesCondition)
  }
  None
}

///|
/// A temporary override must preserve the target and all inherited restrictions.
pub fn Trigger::allows_trial(self : Trigger, next : Trigger) -> Bool {
  self.overridable &&
  self.enabled &&
  next.enabled &&
  next.id == self.id &&
  next != self &&
  self.refusal(next) is None
}

///|
fn Draft::apply_trigger(
  self : Draft,
  change : TriggerChange,
  layer : Layer,
  source : StepSource,
) -> Unit {
  let id = change.id()
  let old = self.triggers.get(id)
  let (next, line) = match change {
    Declare(d) => (d.rule, d.line)
    Restrict(r) => {
      guard old is Some(current) else {
        self.not_applied(
          source,
          "line \{r.line} has no inherited trigger \{id.text}",
        )
        return
      }
      (current.rule.restrict(r), r.line)
    }
  }
  let steps : ReadOnlyArray[TriggerStep] = match old {
    None => []
    Some(current) => current.steps
  }
  if layer is Workspace &&
    old is Some(current) &&
    current.rule.refusal(next) is Some(reason) {
    let step : TriggerStep = { layer, source, line, result: Err(reason), }
    self.triggers[id] = {
      ..current,
      steps: ReadOnlyArray::from_array([..steps, step]),
    }
    self.problems.push({
      code: OverrideRefused,
      message: "\{source.describe()} line \{line} cannot change trigger \{id.text}: \{reason.reason()}",
      sources: [source, current.source],
    })
    return
  }
  self.triggers[id] = effective_trigger(next, layer, source, line, steps)
}

///|
/// Qualifies a rule in the context of one run. Each parent gives the workflow
/// and the stage that declared its child, outermost first. The host supplies
/// the project identifier. Only that component can contain a slash.
pub fn TriggerIdentity::TriggerIdentity(
  project : @rdf.Iri,
  workflow : WorkflowName,
  id : TriggerId,
  parents~ : ArrayView[(WorkflowName, StageId)] = [],
) -> TriggerIdentity {
  let text = project.as_str()
  let parts = ["\{text.length()}:\{text}"]
  for parent in parents {
    parts.push(parent.0.to_string())
    parts.push(parent.1.to_string())
  }
  parts.push(workflow.to_string())
  parts.push(id.text)
  { text: parts.join("/"), }
}

///|
/// A rule at one specific place in a project.
#derive(Eq, Debug)
pub struct QualifiedTrigger {
  identity : TriggerIdentity
  effective : EffectiveTrigger
}

///|
/// Qualifies the local rules of this workflow for a run. Pass its lineage
/// when the same child workflow is reused under different parent stages.
pub fn EffectiveWorkflow::qualified_triggers(
  self : EffectiveWorkflow,
  project : @rdf.Iri,
  parents~ : ArrayView[(WorkflowName, StageId)] = [],
) -> ReadOnlyArray[QualifiedTrigger] {
  ReadOnlyArray::from_array(
    [
      for effective in self.triggers => {
        QualifiedTrigger::{
          identity: TriggerIdentity(
            project,
            self.name,
            effective.rule.id,
            parents~,
          ),
          effective,
        }
      }
    ],
  )
}
