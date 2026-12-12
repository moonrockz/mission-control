// The effective workflow: the result of the merge, with the steps that set
// each item and the problems of the merge (LAYER-3).

///|
/// A layer of the merge, in merge order.
#derive(Eq, Compare, Debug)
pub(all) enum Layer {
  /// The definition of the selected workflow.
  Preset
  /// The change packs of the policy root, which has the permit for each change.
  PolicyRoot
  /// The change packs and the settings of the workspace, which can only make
  /// a workflow stricter.
  Workspace
}

///|
/// Who asked for a change.
#derive(Eq, Debug)
pub(all) enum StepSource {
  /// A built-in pack, by its name.
  BuiltIn(WorkflowName)
  /// A pack file, by its path.
  PackFile(PackPath)
  /// A key of a settings file, such as `min_scorecard` of
  /// `.mission-control/workflow.toml`. The two texts are labels for reports.
  Setting(file~ : String, key~ : String)
}

///|
/// Words for the source in a message, such as ``the pack `team.yaml` ``.
pub fn StepSource::describe(self : StepSource) -> String {
  match self {
    BuiltIn(name) => "the built-in pack `\{name}`"
    PackFile(path) => "the pack `\{path}`"
    Setting(file~, key~) => "the setting `\{key}` of `\{file}`"
  }
}

///|
/// One change that a layer asked for one item.
#derive(Eq, Debug)
pub(all) enum StepChange {
  /// The definition has the item.
  Defined
  /// A change pack adds the entry to the contract.
  EntryAdded
  /// A change pack gives the entry this producer.
  ProducerSet(Producer)
  /// A change pack removes the entry from the contract.
  Waived
  /// A change pack or a setting gives this score floor.
  ScoreFloorSet(ScoreFloor)
  StageTurnedOn
  StageTurnedOff
  /// A change pack states the mark `overridable`.
  MarkSet(Bool)
  /// A change pack adds a step to a stage.
  StepAdded
  /// A change pack turns a stage step on.
  StepTurnedOn
  /// A change pack turns a stage step off.
  StepTurnedOff
  /// A change pack appends a role to a stage or step.
  RoleAdded(Role)
  /// A change pack removes a role from a stage or step.
  RoleRemoved(Role)
  /// A change pack appends a nested sub-workflow to a stage.
  NestedWorkflowAdded(WorkflowName)
  /// A change pack removes a nested sub-workflow from a stage.
  NestedWorkflowRemoved(WorkflowName)
}

///|
/// Why a layer was not permitted to make a change.
#derive(Eq, Debug)
pub(all) enum RefusalReason {
  /// The item does not have the mark `overridable`.
  NotOverridable
  /// Only a definition and the policy root set the mark `overridable`.
  MarkNotPermitted
  /// No layer turns off the initial stage.
  InitialStage
}

///|
/// Why a change made no difference.
#derive(Eq, Debug)
pub(all) enum NotAppliedReason {
  /// The item already has the value.
  SameValue
}

///|
/// The result of one change.
#derive(Eq, Debug)
pub(all) enum StepResult {
  Applied
  /// The layer does not have the permit.
  Refused(RefusalReason)
  NotApplied(NotAppliedReason)
}

///|
/// One step of the merge for one item: who asked for which change, and the
/// result.
#derive(Eq, Debug)
pub struct MergeStep {
  layer : Layer
  source : StepSource
  change : StepChange
  result : StepResult
}

///|
/// One entry of a contract of an effective workflow.
#derive(Eq, Debug)
pub struct EffectiveEntry {
  kind : ArtifactKind
  producer : Producer?
  /// True when the workspace layer can waive the entry or change its producer.
  overridable : Bool
  /// True when a layer with the permit removed the entry from the contract.
  waived : Bool
  /// The steps that changed the entry, in merge order.
  steps : ReadOnlyArray[MergeStep]
}

///|
/// One ordered execution step inside a stage of an effective workflow.
#derive(Eq, Debug)
pub struct EffectiveStageStep {
  id : StepId
  label : String
  description : String?
  /// False when the step is off.
  enabled : Bool
  /// True when the workspace layer can turn the step off or remove its roles.
  overridable : Bool
  roles : ReadOnlyArray[Role]
  /// Optional raw `model:` policy YAML mapping text for downstream evaluation.
  model_policy_yaml : String?
  /// The merge steps that changed this stage step, in merge order.
  steps : ReadOnlyArray[MergeStep]
}

///|
/// One stage of an effective workflow, with its contract, steps, roles, and
/// ordered nested sub-workflow references.
#derive(Eq, Debug)
pub struct EffectiveStage {
  id : StageId
  label : String
  /// False when the stage is off.
  enabled : Bool
  /// True when the workspace layer can turn the stage off or remove its roles
  /// or nested workflows.
  overridable : Bool
  /// The merge steps that changed the stage, in merge order.
  steps : ReadOnlyArray[MergeStep]
  requires : ReadOnlyArray[EffectiveEntry]
  produces : ReadOnlyArray[EffectiveEntry]
  /// Ordered execution steps inside this stage (`steps:` in YAML).
  stage_steps : ReadOnlyArray[EffectiveStageStep]
  /// Participant roles attached to this stage (`roles:` in YAML).
  roles : ReadOnlyArray[Role]
  /// Ordered references to child workflows nested inside this stage. Resolved
  /// child workflows live in the root `EffectiveWorkflow.children` table.
  nested_workflows : ReadOnlyArray[WorkflowName]
  /// Optional raw `model:` policy YAML mapping text for downstream evaluation.
  model_policy_yaml : String?
}

///|
/// The entries of one list of the contract of the stage.
pub fn EffectiveStage::entries(
  self : EffectiveStage,
  list : ContractList,
) -> ReadOnlyArray[EffectiveEntry] {
  match list {
    Requires => self.requires
    Produces => self.produces
  }
}

///|
/// The score floor of an effective workflow.
#derive(Eq, Debug)
pub struct EffectiveFloor {
  value : ScoreFloor
  /// True when the workspace layer can lower the score floor.
  overridable : Bool
  /// The steps that changed the score floor, in merge order.
  steps : ReadOnlyArray[MergeStep]
}

///|
/// The kind of a problem of a merge.
#derive(Eq, Debug)
pub(all) enum ProblemCode {
  /// The workspace layer asked for a change that needs the mark `overridable`.
  OverrideRefused
  /// A layer asked for a change that no layer can make.
  ChangeRefused
  /// A change names an item that the workflow does not have.
  ChangeNotApplied
  /// A pack has a name that a pack with a higher right has.
  NameConflict
  /// The selected workflow cannot be used.
  NotUsable
  /// A change pack of the policy root is not for the selected workflow.
  PolicyNotApplied
  /// A stage references a nested workflow that does not exist or cannot be used.
  NestedWorkflowUnknown
  /// Nested workflows form a cycle on the active ancestor stack.
  NestedWorkflowCycle
  /// Nested workflow resolution exceeded depth, workflow, stage, or step caps.
  NestedWorkflowLimitExceeded
}

///|
/// The text of the code, such as `workflow-override-refused`.
pub fn ProblemCode::key(self : ProblemCode) -> String {
  match self {
    OverrideRefused => "workflow-override-refused"
    ChangeRefused => "workflow-change-refused"
    ChangeNotApplied => "workflow-change-not-applied"
    NameConflict => "workflow-name-conflict"
    NotUsable => "workflow-not-usable"
    PolicyNotApplied => "workflow-policy-not-applied"
    NestedWorkflowUnknown => "workflow-nested-unknown"
    NestedWorkflowCycle => "workflow-nested-cycle"
    NestedWorkflowLimitExceeded => "workflow-nested-limit-exceeded"
  }
}

///|
/// A decision of the merge that a user must see: a refused change, a change
/// with no item, a pack that the merge does not use.
#derive(Eq, Debug)
pub struct WorkflowProblem {
  code : ProblemCode
  /// A sentence that names the items and the sources. It is free text.
  message : String
  /// The sources that the problem is about. The first one made the request.
  sources : ReadOnlyArray[StepSource]
}

///|
/// A pack that the merge applied.
#derive(Eq, Debug)
pub struct AppliedPack {
  layer : Layer
  source : StepSource
  name : WorkflowName
}

///|
/// The result of the merge of the layers for one selected workflow.
#derive(Eq, Debug)
pub struct EffectiveWorkflow {
  /// The local rules and their provenance. Nested rules stay with the child.
  triggers : ReadOnlyArray[EffectiveTrigger]
  /// The name of the selected workflow.
  name : WorkflowName
  title : String
  description : String?
  /// The name of the definition at the start of the chain.
  definition : WorkflowName
  initial : StageId
  score_floor : EffectiveFloor
  /// Each stage of the definition, in its order, also a stage that is off.
  stages : ReadOnlyArray[EffectiveStage]
  /// The transitions between the stages that are on, with a bypass for each
  /// stage that is off, in a fixed order.
  transitions : ReadOnlyArray[StageTransition]
  problems : ReadOnlyArray[WorkflowProblem]
  /// The packs that the merge applied, in merge order. The first one is the
  /// definition.
  applied : ReadOnlyArray[AppliedPack]
  /// Normalized reference table of resolved nested child workflows in
  /// deterministic pre-order. Each distinct child resolves once and carries
  /// empty `children`.
  children : ReadOnlyArray[(WorkflowName, EffectiveWorkflow)]
  /// Optional raw `model:` policy YAML mapping text for downstream evaluation.
  model_policy_yaml : String?
}

///|
/// The resolved child workflow with this name in `children`.
pub fn EffectiveWorkflow::child(
  self : EffectiveWorkflow,
  name : WorkflowName,
) -> EffectiveWorkflow? {
  self.children
  .iter()
  .find_first(entry => entry.0 == name)
  .map(entry => entry.1)
}

///|
/// The stage with this identifier, also when it is off.
pub fn EffectiveWorkflow::stage(
  self : EffectiveWorkflow,
  id : StageId,
) -> EffectiveStage? {
  self.stages.iter().find_first(s => s.id == id)
}

///|
/// The stages that are on, in the order of the definition.
pub fn EffectiveWorkflow::enabled_stages(
  self : EffectiveWorkflow,
) -> Array[EffectiveStage] {
  self.stages.iter().filter(s => s.enabled).collect()
}

///|
/// The next stage of a stage: the end of the first transition of the
/// effective workflow from it. `None` for a stage without a transition from
/// it, for a stage that is off, and for a stage that the workflow does not
/// have.
pub fn EffectiveWorkflow::next_stage(
  self : EffectiveWorkflow,
  id : StageId,
) -> StageId? {
  self.transitions.iter().find_first(t => t.from == id).map(t => t.to)
}

///|
/// The transitions of a workflow whose stages have these states. A stage that
/// is off is bypassed (PACK-3):
///
/// 1. The list has the transitions in the order of the stages of their
///    starts and, for one start, in the order of the definition.
/// 2. A transition into a stage that is off is replaced, at its place, by one
///    transition to each stage that is on and that the definition reaches
///    from that stage through stages that are off, in the order of the stages.
/// 3. The list has no transition with two equal ends.
/// 4. The list has each transition one time, at its first place.
fn effective_transitions(
  order : ArrayView[(StageId, Bool)],
  transitions : ArrayView[StageTransition],
) -> Array[StageTransition] {
  let is_on = (id : StageId) => order.iter().any(s => s.0 == id && s.1)
  // The stages that are on and that the definition reaches from `start`
  // through stages that are off. Each stage is visited one time, so a cycle
  // of stages that are off ends.
  let bypass_ends = (start : StageId) => {
    let visited : Array[StageId] = [start]
    let ends : Array[StageId] = []
    let mut next = 0
    while next < visited.length() {
      let at = visited[next]
      next += 1
      for t in transitions {
        if t.from != at {
          continue
        }
        if is_on(t.to) {
          if !ends.contains(t.to) {
            ends.push(t.to)
          }
        } else if !visited.contains(t.to) {
          visited.push(t.to)
        }
      }
    }
    order.iter().filter(s => ends.contains(s.0)).map(s => s.0).collect()
  }
  let out : Array[StageTransition] = []
  for stage in order {
    guard stage.1 else { continue }
    let from = stage.0
    for t in transitions {
      guard t.from == from else { continue }
      if is_on(t.to) {
        let candidate : StageTransition = { from, to: t.to, gate: t.gate, }
        if from != t.to &&
          !out
          .iter()
          .any(existing => existing.from == from && existing.to == t.to) {
          out.push(candidate)
        }
      } else {
        for to in bypass_ends(t.to) {
          let candidate : StageTransition = { from, to, gate: None, }
          if from != to &&
            !out
            .iter()
            .any(existing => existing.from == from && existing.to == to) {
            out.push(candidate)
          }
        }
      }
    }
  }
  out
}
