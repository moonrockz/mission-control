// Pure event-sourced live workflow run domain model, decider, hierarchy checks,
// Change 1 `EffectiveWorkflow` binding/transition/gate enforcement, and
// projections (design LRUN-2, LRUN-3).
//
// Zero I/O; compiles and passes property laws on all four MoonBit targets.

///|
/// Immutable persisted domain event for one live workflow run stream.
#derive(Eq, Debug)
pub(all) enum LiveRunEvent {
  RunStarted(
    project~ : @app.ProjectId,
    run_id~ : @app.LiveRunId,
    binding~ : @app.LiveRunBinding,
    workflow~ : @app.WireWorkflowName,
    workflow_digest~ : @app.WorkflowDigest,
    initial_triggers~ : ReadOnlyArray[@workflows.Trigger],
    stage~ : @app.WireStageId,
    step~ : @app.WireStepId?,
    policy~ : @model_policy.LevelPolicy?,
    started_at~ : @app.UnixMillis,
  )
  StageAdvanced(
    from_stage~ : @app.WireStageId,
    to_stage~ : @app.WireStageId,
    step~ : @app.WireStepId?,
    gate_satisfied~ : @app.WireGateId?,
    advanced_at~ : @app.UnixMillis,
  )
  PolicyNarrowed(
    policy~ : @model_policy.LevelPolicy,
    narrowed_at~ : @app.UnixMillis,
  )
  StepExecutionRecorded(
    stage~ : @app.WireStageId,
    step~ : @app.WireStepId,
    actor~ : @app.ActorRef?,
    outcome~ : @app.StepExecutionOutcome,
    detail~ : String?,
    audit~ : @model_policy.ModelAuditRecord,
    recorded_at~ : @app.UnixMillis,
  )
  StepBlocked(
    action_item_id~ : @app.ActionItemId,
    stage~ : @app.WireStageId,
    step~ : @app.WireStepId,
    actor~ : @app.ActorRef?,
    blocked_item~ : @model_policy.BlockedActionItem,
    blocked_at~ : @app.UnixMillis,
  )
  BlockedActionResolved(
    action_item_id~ : @app.ActionItemId,
    resolution~ : String,
    resolved_at~ : @app.UnixMillis,
  )
  RunCompleted(completed_at~ : @app.UnixMillis)
  RunCancelled(reason~ : String?, cancelled_at~ : @app.UnixMillis)
}

///|
/// One committed live-run event paired with its 1-based stream sequence and
/// recording timestamp.
#derive(Eq, Debug)
pub(all) struct StoredLiveRunEvent {
  sequence : Int64
  recorded_at : @app.UnixMillis
  event : LiveRunEvent
}

///|
/// Typed rejection returned by `LiveRunDecider::decide` with zero events emitted.
#derive(Eq, Debug)
pub(all) enum LiveRunRejection {
  RunAlreadyStarted
  RunNotStarted
  RunTerminal(@app.LiveRunStatus)
  RunBlocked(open_count~ : Int32)
  UnknownWorkflow(expected~ : String, found~ : String)
  WorkflowDigestMismatch(
    workflow~ : String,
    pinned_digest~ : @app.WorkflowDigest,
    current_digest~ : @app.WorkflowDigest,
  )
  UnknownOrDisabledStage(workflow~ : String, stage~ : String)
  StageNotActive(
    workflow~ : String,
    active_stage~ : String,
    requested_stage~ : String,
  )
  UnknownOrDisabledStep(workflow~ : String, stage~ : String, step~ : String)
  InvalidStageTransition(
    workflow~ : String,
    from_stage~ : String,
    to_stage~ : String,
  )
  GateNotSatisfied(
    workflow~ : String,
    from_stage~ : String,
    to_stage~ : String,
    required_gate~ : String,
  )
  ParentNotFound(@app.LiveRunId)
  ParentProjectMismatch(
    parent_run_id~ : @app.LiveRunId,
    expected_project~ : @app.ProjectId,
    parent_project~ : @app.ProjectId,
  )
  ParentTerminal(parent_run_id~ : @app.LiveRunId, status~ : @app.LiveRunStatus)
  InvalidParentChildLevel(
    parent_level~ : @app.LiveRunLevel,
    child_level~ : @app.LiveRunLevel,
  )
  HierarchyCycle(run_id~ : @app.LiveRunId, parent_run_id~ : @app.LiveRunId)
  UndeclaredSubWorkflow(
    parent_workflow~ : String,
    parent_stage~ : String,
    child_workflow~ : String,
  )
  OpenChildrenRemain(open_child_count~ : Int32)
  ModelPolicyWidening(reason~ : String)
  InvalidPolicyLayer(reason~ : String)
  BlockedActionNotFound(@app.ActionItemId)
  BlankResolution
}

///|
/// Human-readable message for a `LiveRunRejection`.
pub fn LiveRunRejection::message(self : LiveRunRejection) -> String {
  match self {
    RunAlreadyStarted => "Live run has already been started."
    RunNotStarted => "Live run has not been started."
    RunTerminal(status) =>
      "Live run is already \{status.label()} and cannot be modified."
    RunBlocked(open_count~) =>
      "Live run is Blocked with \{open_count} open blocked action item(s); resolve them before completing."
    UnknownWorkflow(expected~, found~) =>
      "Workflow '\{found}' does not match resolved workflow '\{expected}'."
    WorkflowDigestMismatch(workflow~, pinned_digest~, current_digest~) =>
      "WorkflowDigestMismatch: workflow '\{workflow}' has drifted from pinned digest '\{pinned_digest.to_string()}' (current: '\{current_digest.to_string()}')."
    UnknownOrDisabledStage(workflow~, stage~) =>
      "Stage '\{stage}' does not exist or is disabled in workflow '\{workflow}'."
    StageNotActive(workflow~, active_stage~, requested_stage~) =>
      "StageNotActive: cannot record step in stage '\{requested_stage}' while active stage of workflow '\{workflow}' is '\{active_stage}'."
    UnknownOrDisabledStep(workflow~, stage~, step~) =>
      "Step '\{step}' does not exist or is disabled in stage '\{stage}' of workflow '\{workflow}'."
    InvalidStageTransition(workflow~, from_stage~, to_stage~) =>
      "InvalidStageTransition: workflow '\{workflow}' declares no transition from '\{from_stage}' to '\{to_stage}'."
    GateNotSatisfied(workflow~, from_stage~, to_stage~, required_gate~) =>
      "GateNotSatisfied: transition '\{from_stage} -> \{to_stage}' in workflow '\{workflow}' requires gate '\{required_gate}'."
    ParentNotFound(parent_id) =>
      "Parent live run '\{parent_id}' does not exist in this project."
    ParentProjectMismatch(parent_run_id~, expected_project~, parent_project~) =>
      "Parent live run '\{parent_run_id}' belongs to project '\{parent_project}', not '\{expected_project}'."
    ParentTerminal(parent_run_id~, status~) =>
      "Parent live run '\{parent_run_id}' is already \{status.label()} and cannot accept new children."
    InvalidParentChildLevel(parent_level~, child_level~) =>
      "Invalid hierarchy nesting: a '\{child_level.label()}' run cannot be a child of a '\{parent_level.label()}' run."
    HierarchyCycle(run_id~, parent_run_id~) =>
      "HierarchyCycle: run '\{run_id}' already appears in the ancestor chain of '\{parent_run_id}'."
    UndeclaredSubWorkflow(parent_workflow~, parent_stage~, child_workflow~) =>
      "UndeclaredSubWorkflow: workflow '\{child_workflow}' is not declared in nested_workflows of stage '\{parent_stage}' on parent workflow '\{parent_workflow}'."
    OpenChildrenRemain(open_child_count~) =>
      "OpenChildrenRemain: cannot complete or cancel parent run while \{open_child_count} child run(s) remain Active or Blocked."
    ModelPolicyWidening(reason~) => "ModelPolicyWidening: \{reason}"
    InvalidPolicyLayer(reason~) => "Invalid model policy layer: \{reason}"
    BlockedActionNotFound(id) =>
      "No open blocked action item has the ID '\{id}'."
    BlankResolution => "Resolution note must not be blank."
  }
}

///|
/// Pure snapshot of a parent run supplied inside `HierarchyContext`.
#derive(Eq, Debug)
pub(all) struct ParentRunSnapshot {
  project : @app.ProjectId
  run_id : @app.LiveRunId
  level : @app.LiveRunLevel
  status : @app.LiveRunStatus
  workflow : @workflows.EffectiveWorkflow
  ancestor_ids : ReadOnlyArray[@app.LiveRunId]
}

///|
/// Pure cross-stream hierarchy context built by the service under
/// `with_project_lock` before invoking `LiveRunDecider::decide`.
#derive(Eq, Debug)
pub(all) struct HierarchyContext {
  parent : ParentRunSnapshot?
  open_child_count : Int32
}

///|
/// Empty `HierarchyContext` for root runs with no open children.
pub fn HierarchyContext::empty() -> HierarchyContext {
  { parent: None, open_child_count: 0, }
}

///|
/// One blocked action item tracked in the projected live run state.
#derive(Eq, Debug)
pub(all) struct ProjectedBlockedAction {
  action_item_id : @app.ActionItemId
  stage : @app.WireStageId
  step : @app.WireStepId
  actor : @app.ActorRef?
  blocked_item : @model_policy.BlockedActionItem
  opened_at : @app.UnixMillis
  resolved_at : @app.UnixMillis?
  resolution : String?
}

///|
/// Converts a `ProjectedBlockedAction` to wire DTO form.
pub fn ProjectedBlockedAction::to_wire(
  self : ProjectedBlockedAction,
) -> @app.WireBlockedActionItem {
  {
    action_item_id: self.action_item_id,
    stage: self.stage,
    step: self.step,
    actor: self.actor,
    blocking_source: Show::to_string(self.blocked_item.blocking_source()),
    reason: block_reason_label(self.blocked_item.reason()),
    summary: self.blocked_item.summary(),
    suggested_actions: self.blocked_item.suggested_actions(),
    audit_json: @model_policy.encode_model_audit_record_json(
      self.blocked_item.audit(),
    ),
    opened_at: self.opened_at,
    resolved_at: self.resolved_at,
    resolution: self.resolution,
  }
}

///|
/// Pure projected state of one live workflow run obtained by folding
/// `LiveRunEvent`s from initial state.
#derive(Eq, Debug)
pub struct LiveRunState {
  priv started : Bool
  priv project : @app.ProjectId?
  priv run_id : @app.LiveRunId?
  priv binding : @app.LiveRunBinding?
  priv workflow : @app.WireWorkflowName?
  priv workflow_digest : @app.WorkflowDigest?
  priv initial_triggers : ReadOnlyArray[@workflows.Trigger]
  priv stage : @app.WireStageId?
  priv step : @app.WireStepId?
  priv status : @app.LiveRunStatus
  priv policy_layers : ReadOnlyArray[@model_policy.LevelPolicy]
  priv open_blocked : ReadOnlyArray[ProjectedBlockedAction]
  priv resolved_blocked : ReadOnlyArray[ProjectedBlockedAction]
  priv prior_steps : ReadOnlyArray[@model_policy.PriorStepSelection]
  priv audit_count : Int32
  priv last_model_audit : @app.WireModelAuditSummary?
  priv version : Int64
  priv created_at : @app.UnixMillis?
  priv updated_at : @app.UnixMillis?
}

///|
/// Unstarted initial state for a live workflow run stream.
pub fn LiveRunState::initial() -> LiveRunState {
  {
    started: false,
    project: None,
    run_id: None,
    binding: None,
    workflow: None,
    workflow_digest: None,
    initial_triggers: [],
    stage: None,
    step: None,
    status: Active,
    policy_layers: [],
    open_blocked: [],
    resolved_blocked: [],
    prior_steps: [],
    audit_count: 0,
    last_model_audit: None,
    version: 0L,
    created_at: None,
    updated_at: None,
  }
}

///|
pub fn LiveRunState::is_started(self : LiveRunState) -> Bool {
  self.started
}

///|
pub fn LiveRunState::project(self : LiveRunState) -> @app.ProjectId? {
  self.project
}

///|
pub fn LiveRunState::run_id(self : LiveRunState) -> @app.LiveRunId? {
  self.run_id
}

///|
pub fn LiveRunState::binding(self : LiveRunState) -> @app.LiveRunBinding? {
  self.binding
}

///|
pub fn LiveRunState::workflow(self : LiveRunState) -> @app.WireWorkflowName? {
  self.workflow
}

///|
pub fn LiveRunState::workflow_digest(
  self : LiveRunState,
) -> @app.WorkflowDigest? {
  self.workflow_digest
}

///|
/// Local rules selected when the run started. A child run has its own set.
/// A subsequent adoption changes the execution history, never this baseline.
pub fn LiveRunState::initial_triggers(
  self : LiveRunState,
) -> ReadOnlyArray[@workflows.Trigger] {
  self.initial_triggers
}

///|
pub fn LiveRunState::stage(self : LiveRunState) -> @app.WireStageId? {
  self.stage
}

///|
pub fn LiveRunState::step(self : LiveRunState) -> @app.WireStepId? {
  self.step
}

///|
pub fn LiveRunState::status(self : LiveRunState) -> @app.LiveRunStatus {
  self.status
}

///|
/// Returns all run-level `LevelPolicy` layers accumulated on this run in
/// chronological order (initial layer from `RunStarted` followed by every
/// `PolicyNarrowed` update).
pub fn LiveRunState::policy_layers(
  self : LiveRunState,
) -> ReadOnlyArray[@model_policy.LevelPolicy] {
  self.policy_layers
}

///|
/// Returns the most recent `LevelPolicy` attached to this run, if any.
pub fn LiveRunState::latest_policy(
  self : LiveRunState,
) -> @model_policy.LevelPolicy? {
  self.policy_layers.last()
}

///|
pub fn LiveRunState::open_blocked(
  self : LiveRunState,
) -> ReadOnlyArray[ProjectedBlockedAction] {
  self.open_blocked
}

///|
pub fn LiveRunState::resolved_blocked(
  self : LiveRunState,
) -> ReadOnlyArray[ProjectedBlockedAction] {
  self.resolved_blocked
}

///|
pub fn LiveRunState::prior_steps(
  self : LiveRunState,
) -> ReadOnlyArray[@model_policy.PriorStepSelection] {
  self.prior_steps
}

///|
pub fn LiveRunState::audit_count(self : LiveRunState) -> Int32 {
  self.audit_count
}

///|
pub fn LiveRunState::last_model_audit(
  self : LiveRunState,
) -> @app.WireModelAuditSummary? {
  self.last_model_audit
}

///|
pub fn LiveRunState::version(self : LiveRunState) -> Int64 {
  self.version
}

///|
pub fn LiveRunState::created_at(self : LiveRunState) -> @app.UnixMillis? {
  self.created_at
}

///|
pub fn LiveRunState::updated_at(self : LiveRunState) -> @app.UnixMillis? {
  self.updated_at
}

///|
/// True when `id` already appears among open or resolved blocked items on this
/// run.
pub fn LiveRunState::has_action_item_id(
  self : LiveRunState,
  id : @app.ActionItemId,
) -> Bool {
  self.open_blocked.iter().any(item => item.action_item_id == id) ||
  self.resolved_blocked.iter().any(item => item.action_item_id == id)
}

///|
/// Derives a durable, strictly unique `ActionItemId` from this run's persisted
/// stream version (`blk-<version+1>`), scanning past any previously recorded
/// blocked item IDs so restarts never repeat an identifier.
pub fn LiveRunState::next_action_item_id(
  self : LiveRunState,
) -> @app.ActionItemId {
  let mut seq = self.version + 1L
  while true {
    let candidate = @app.ActionItemId("blk-\{seq}") catch {
      _ => abort("generated ActionItemId must be valid")
    }
    if !self.has_action_item_id(candidate) {
      return candidate
    }
    seq += 1L
  }
  abort("unreachable")
}

///|
/// True when the run is `Completed` or `Cancelled`.
pub fn LiveRunState::is_terminal(self : LiveRunState) -> Bool {
  self.started && (self.status is Completed || self.status is Cancelled)
}

///|
/// Converts a started `LiveRunState` into a wire `LiveRunSummary`.
pub fn LiveRunState::to_summary(self : LiveRunState) -> @app.LiveRunSummary? {
  guard self.started else { return None }
  match
    (
      self.project,
      self.run_id,
      self.binding,
      self.workflow,
      self.workflow_digest,
      self.stage,
      self.created_at,
      self.updated_at,
    ) {
    (
      Some(project),
      Some(run_id),
      Some(binding),
      Some(workflow),
      Some(workflow_digest),
      Some(stage),
      Some(created_at),
      Some(updated_at),
    ) =>
      Some({
        project,
        run_id,
        binding,
        workflow,
        workflow_digest,
        stage,
        step: self.step,
        status: self.status,
        version: self.version,
        open_blocked_count: self.open_blocked.length(),
        audit_count: self.audit_count,
        last_model_audit: self.last_model_audit,
        created_at,
        updated_at,
      })
    _ => None
  }
}

///|
/// Converts a `StoredLiveRunEvent` to a wire `LiveRunAuditEntry`.
pub fn stored_event_to_wire_audit(
  stored : StoredLiveRunEvent,
) -> @app.LiveRunAuditEntry {
  let detail : @app.LiveRunAuditDetail = match stored.event {
    RunStarted(
      binding~,
      workflow~,
      workflow_digest~,
      stage~,
      step~,
      policy~,
      ..
    ) =>
      RunStarted(
        binding~,
        workflow~,
        workflow_digest~,
        stage~,
        step~,
        policy=policy.map(level_policy_to_wire),
      )
    StageAdvanced(from_stage~, to_stage~, step~, gate_satisfied~, ..) =>
      StageAdvanced(from_stage~, to_stage~, step~, gate_satisfied~)
    PolicyNarrowed(policy~, ..) =>
      PolicyNarrowed(policy=level_policy_to_wire(policy))
    StepExecutionRecorded(
      stage~,
      step~,
      actor~,
      outcome~,
      detail~,
      audit~,
      recorded_at~,
    ) =>
      StepExecutionRecorded(
        stage~,
        step~,
        actor~,
        outcome~,
        detail~,
        audit=audit_summary_of(audit, recorded_at),
        audit_json=@model_policy.encode_model_audit_record_json(audit),
      )
    StepBlocked(action_item_id~, stage~, step~, actor~, blocked_item~, ..) =>
      StepBlocked(
        action_item_id~,
        stage~,
        step~,
        actor~,
        blocking_source=Show::to_string(blocked_item.blocking_source()),
        reason=block_reason_label(blocked_item.reason()),
        summary=blocked_item.summary(),
        suggested_actions=blocked_item.suggested_actions(),
        audit_json=@model_policy.encode_model_audit_record_json(
          blocked_item.audit(),
        ),
      )
    BlockedActionResolved(action_item_id~, resolution~, ..) =>
      BlockedActionResolved(action_item_id~, resolution~)
    RunCompleted(..) => RunCompleted
    RunCancelled(reason~, ..) => RunCancelled(reason~)
  }
  { sequence: stored.sequence, recorded_at: stored.recorded_at, detail, }
}

///|
/// Commands accepted by the pure `LiveRunDecider`.
#derive(Eq, Debug)
pub(all) enum LiveRunCommand {
  StartRun(
    project~ : @app.ProjectId,
    run_id~ : @app.LiveRunId,
    binding~ : @app.LiveRunBinding,
    workflow_name~ : @app.WireWorkflowName,
    effective_workflow~ : @workflows.EffectiveWorkflow,
    stage~ : @app.WireStageId,
    step~ : @app.WireStepId?,
    policy~ : @model_policy.LevelPolicy?,
    catalog~ : @model_policy.ModelCatalog,
    upper_stack~ : @model_policy.PolicyStack,
    hierarchy~ : HierarchyContext,
    now~ : @app.UnixMillis,
  )
  AdvanceStage(
    effective_workflow~ : @workflows.EffectiveWorkflow,
    stage~ : @app.WireStageId,
    step~ : @app.WireStepId?,
    gate_satisfied~ : @app.WireGateId?,
    now~ : @app.UnixMillis,
  )
  NarrowPolicy(
    policy~ : @model_policy.LevelPolicy,
    catalog~ : @model_policy.ModelCatalog,
    upper_stack~ : @model_policy.PolicyStack,
    now~ : @app.UnixMillis,
  )
  RecordStep(
    effective_workflow~ : @workflows.EffectiveWorkflow,
    stage~ : @app.WireStageId,
    step~ : @app.WireStepId,
    actor~ : @app.ActorRef?,
    outcome~ : @app.StepExecutionOutcome,
    detail~ : String?,
    catalog~ : @model_policy.ModelCatalog,
    available~ : ReadOnlyArray[@model_policy.ExactModelSelector],
    full_stack~ : @model_policy.PolicyStack,
    next_action_item_id~ : @app.ActionItemId,
    now~ : @app.UnixMillis,
  )
  ResolveBlockedAction(
    action_item_id~ : @app.ActionItemId,
    resolution~ : String,
    now~ : @app.UnixMillis,
  )
  CompleteRun(hierarchy~ : HierarchyContext, now~ : @app.UnixMillis)
  CancelRun(
    reason~ : String?,
    hierarchy~ : HierarchyContext,
    now~ : @app.UnixMillis,
  )
}

///|
fn find_enabled_stage(
  wf : @workflows.EffectiveWorkflow,
  wire_stage : @app.WireStageId,
) -> @workflows.EffectiveStage? {
  let stage_id = @workflows.StageId(wire_stage.to_string()) catch {
    _ => return None
  }
  match wf.stage(stage_id) {
    Some(stage) if stage.enabled => Some(stage)
    _ => None
  }
}

///|
fn find_enabled_step(
  stage : @workflows.EffectiveStage,
  wire_step : @app.WireStepId,
) -> @workflows.EffectiveStageStep? {
  let step_id = @workflows.StepId(wire_step.to_string()) catch {
    _ => return None
  }
  for step in stage.stage_steps {
    if step.id == step_id && step.enabled {
      return Some(step)
    }
  }
  None
}

///|
fn is_valid_parent_child_pair(
  parent_level : @app.LiveRunLevel,
  child_level : @app.LiveRunLevel,
) -> Bool {
  match (parent_level, child_level) {
    (Campaign, Wave) | (Campaign, Change) | (Wave, Change) => true
    (_, SubWorkflow) => true
    _ => false
  }
}

///|
fn check_policy_narrowing(
  catalog : @model_policy.ModelCatalog,
  upper_stack : @model_policy.PolicyStack,
  existing_run_layers : ReadOnlyArray[@model_policy.LevelPolicy],
  candidate : @model_policy.LevelPolicy,
  prior_steps : ArrayView[@model_policy.PriorStepSelection],
  context : @model_policy.ResolutionContext,
) -> Result[Unit, LiveRunRejection] {
  let mut ceiling = @model_policy.EffectiveCeiling::from_stack(
    catalog,
    upper_stack,
    prior_steps~,
    context~,
  ) catch {
    err => return Err(ModelPolicyWidening(reason=Show::to_string(err)))
  }
  for layer in existing_run_layers {
    ceiling = ceiling.apply_layer(layer, level=Run, prior_steps~, context~) catch {
      err => return Err(ModelPolicyWidening(reason=Show::to_string(err)))
    }
  }
  ignore(
    @model_policy.check_narrowing_compatible(
      ceiling,
      candidate,
      level=Run,
      prior_steps~,
      context~,
    ) catch {
      err => return Err(ModelPolicyWidening(reason=Show::to_string(err)))
    },
  )
  Ok(())
}

///|
/// Pure total fold evolving `LiveRunState` by one `LiveRunEvent`.
pub fn live_run_evolve(
  state : LiveRunState,
  event : LiveRunEvent,
) -> LiveRunState {
  match event {
    RunStarted(
      project~,
      run_id~,
      binding~,
      workflow~,
      workflow_digest~,
      initial_triggers~,
      stage~,
      step~,
      policy~,
      started_at~,
    ) => {
      let layers : Array[@model_policy.LevelPolicy] = match policy {
        Some(p) => [p]
        None => []
      }
      {
        started: true,
        project: Some(project),
        run_id: Some(run_id),
        binding: Some(binding),
        workflow: Some(workflow),
        workflow_digest: Some(workflow_digest),
        initial_triggers,
        stage: Some(stage),
        step,
        status: Active,
        policy_layers: ReadOnlyArray::from_array(layers),
        open_blocked: [],
        resolved_blocked: [],
        prior_steps: [],
        audit_count: 1,
        last_model_audit: None,
        version: state.version + 1L,
        created_at: Some(started_at),
        updated_at: Some(started_at),
      }
    }
    StageAdvanced(to_stage~, step~, advanced_at~, ..) =>
      {
        ..state,
        stage: Some(to_stage),
        step,
        audit_count: state.audit_count + 1,
        version: state.version + 1L,
        updated_at: Some(advanced_at),
      }
    PolicyNarrowed(policy~, narrowed_at~) => {
      let next_layers = state.policy_layers.iter().collect()
      next_layers.push(policy)
      {
        ..state,
        policy_layers: ReadOnlyArray::from_array(next_layers),
        audit_count: state.audit_count + 1,
        version: state.version + 1L,
        updated_at: Some(narrowed_at),
      }
    }
    StepExecutionRecorded(stage~, step~, audit~, recorded_at~, ..) => {
      let next_priors = state.prior_steps.iter().collect()
      if audit.resolved() is Some(desc) {
        // Record both `step` and `stage.step` / `stage` references so
        // `different-family-from: implement` works whether the rule names
        // the stage or the step.
        let step_ref : @model_policy.StepReference? = Some(
          @model_policy.StepReference(step.to_string()),
        ) catch {
          _ => None
        }
        if step_ref is Some(sr) {
          next_priors.push(
            @model_policy.PriorStepSelection(reference=sr, descriptor=desc),
          )
        }
        let stage_ref : @model_policy.StepReference? = Some(
          @model_policy.StepReference(stage.to_string()),
        ) catch {
          _ => None
        }
        if stage_ref is Some(sr) {
          next_priors.push(
            @model_policy.PriorStepSelection(reference=sr, descriptor=desc),
          )
        }
        let qual_ref : @model_policy.StepReference? = Some(
          @model_policy.StepReference("\{stage}.\{step}"),
        ) catch {
          _ => None
        }
        if qual_ref is Some(qr) {
          next_priors.push(
            @model_policy.PriorStepSelection(reference=qr, descriptor=desc),
          )
        }
      }
      {
        ..state,
        stage: Some(stage),
        step: Some(step),
        prior_steps: ReadOnlyArray::from_array(next_priors),
        audit_count: state.audit_count + 1,
        last_model_audit: Some(audit_summary_of(audit, recorded_at)),
        version: state.version + 1L,
        updated_at: Some(recorded_at),
      }
    }
    StepBlocked(
      action_item_id~,
      stage~,
      step~,
      actor~,
      blocked_item~,
      blocked_at~,
    ) => {
      let next_open = state.open_blocked.iter().collect()
      next_open.push({
        action_item_id,
        stage,
        step,
        actor,
        blocked_item,
        opened_at: blocked_at,
        resolved_at: None,
        resolution: None,
      })
      {
        ..state,
        stage: Some(stage),
        step: Some(step),
        status: Blocked,
        open_blocked: ReadOnlyArray::from_array(next_open),
        audit_count: state.audit_count + 1,
        last_model_audit: Some(
          audit_summary_of(blocked_item.audit(), blocked_at),
        ),
        version: state.version + 1L,
        updated_at: Some(blocked_at),
      }
    }
    BlockedActionResolved(action_item_id~, resolution~, resolved_at~) => {
      let remaining_open : Array[ProjectedBlockedAction] = []
      let next_resolved = state.resolved_blocked.iter().collect()
      for item in state.open_blocked {
        if item.action_item_id == action_item_id {
          next_resolved.push({
            ..item,
            resolved_at: Some(resolved_at),
            resolution: Some(resolution),
          })
        } else {
          remaining_open.push(item)
        }
      }
      let next_status : @app.LiveRunStatus = if state.status is Blocked &&
        remaining_open.is_empty() {
        Active
      } else {
        state.status
      }
      {
        ..state,
        status: next_status,
        open_blocked: ReadOnlyArray::from_array(remaining_open),
        resolved_blocked: ReadOnlyArray::from_array(next_resolved),
        audit_count: state.audit_count + 1,
        version: state.version + 1L,
        updated_at: Some(resolved_at),
      }
    }
    RunCompleted(completed_at~) =>
      {
        ..state,
        status: Completed,
        audit_count: state.audit_count + 1,
        version: state.version + 1L,
        updated_at: Some(completed_at),
      }
    RunCancelled(cancelled_at~, ..) =>
      {
        ..state,
        status: Cancelled,
        audit_count: state.audit_count + 1,
        version: state.version + 1L,
        updated_at: Some(cancelled_at),
      }
  }
}

///|
/// Pure decision function for one `LiveRunCommand` against current
/// `LiveRunState`. Emits either `Ok(events)` or `Err(rejection)` with zero
/// side effects.
pub fn live_run_decide(
  command : LiveRunCommand,
  state : LiveRunState,
) -> Result[ReadOnlyArray[LiveRunEvent], LiveRunRejection] {
  match command {
    StartRun(
      project~,
      run_id~,
      binding~,
      workflow_name~,
      effective_workflow~,
      stage~,
      step~,
      policy~,
      catalog~,
      upper_stack~,
      hierarchy~,
      now~,
    ) => {
      if state.started {
        return Err(RunAlreadyStarted)
      }
      if effective_workflow.name.to_string() != workflow_name.to_string() {
        return Err(
          UnknownWorkflow(
            expected=effective_workflow.name.to_string(),
            found=workflow_name.to_string(),
          ),
        )
      }
      guard find_enabled_stage(effective_workflow, stage) is Some(eff_stage) else {
        return Err(
          UnknownOrDisabledStage(
            workflow=workflow_name.to_string(),
            stage=stage.to_string(),
          ),
        )
      }
      if step is Some(st) {
        if find_enabled_step(eff_stage, st) is None {
          return Err(
            UnknownOrDisabledStep(
              workflow=workflow_name.to_string(),
              stage=stage.to_string(),
              step=st.to_string(),
            ),
          )
        }
      }
      // Validate parent/child hierarchy when parent_run_id is present.
      if binding.parent_run_id() is Some(parent_id) {
        guard hierarchy.parent is Some(parent) else {
          return Err(ParentNotFound(parent_id))
        }
        if parent.project != project {
          return Err(
            ParentProjectMismatch(
              parent_run_id=parent_id,
              expected_project=project,
              parent_project=parent.project,
            ),
          )
        }
        if parent.status is Completed || parent.status is Cancelled {
          return Err(
            ParentTerminal(parent_run_id=parent_id, status=parent.status),
          )
        }
        if !is_valid_parent_child_pair(parent.level, binding.level()) {
          return Err(
            InvalidParentChildLevel(
              parent_level=parent.level,
              child_level=binding.level(),
            ),
          )
        }
        if parent.run_id == run_id || parent.ancestor_ids.contains(run_id) {
          return Err(HierarchyCycle(run_id~, parent_run_id=parent_id))
        }
        if binding.level() is SubWorkflow {
          guard binding.parent_stage_id() is Some(p_stage_wire) else {
            return Err(
              UndeclaredSubWorkflow(
                parent_workflow=parent.workflow.name.to_string(),
                parent_stage="",
                child_workflow=workflow_name.to_string(),
              ),
            )
          }
          guard find_enabled_stage(parent.workflow, p_stage_wire)
            is Some(p_stage) else {
            return Err(
              UndeclaredSubWorkflow(
                parent_workflow=parent.workflow.name.to_string(),
                parent_stage=p_stage_wire.to_string(),
                child_workflow=workflow_name.to_string(),
              ),
            )
          }
          let declared = p_stage.nested_workflows
            .iter()
            .any(nw => nw.to_string() == workflow_name.to_string())
          if !declared {
            return Err(
              UndeclaredSubWorkflow(
                parent_workflow=parent.workflow.name.to_string(),
                parent_stage=p_stage_wire.to_string(),
                child_workflow=workflow_name.to_string(),
              ),
            )
          }
        }
      }
      // Validate optional initial PolicyLayer with Change 2 check_narrowing_compatible.
      if policy is Some(candidate) {
        let context = build_resolution_context(
          workflow=workflow_name,
          stage~,
          step?,
          run_id~,
        )
        if check_policy_narrowing(
            catalog,
            upper_stack,
            [],
            candidate,
            [],
            context,
          )
          is Err(rej) {
          return Err(rej)
        }
      }
      let digest = workflow_digest(effective_workflow)
      Ok([
        RunStarted(
          project~,
          run_id~,
          binding~,
          workflow=workflow_name,
          workflow_digest=digest,
          initial_triggers=effective_workflow.triggers.map(entry => entry.rule),
          stage~,
          step~,
          policy~,
          started_at=now,
        ),
      ])
    }
    AdvanceStage(effective_workflow~, stage~, step~, gate_satisfied~, now~) => {
      guard state.started else { return Err(RunNotStarted) }
      if state.is_terminal() {
        return Err(RunTerminal(state.status))
      }
      guard state.stage is Some(current_stage) else {
        return Err(RunNotStarted)
      }
      let wf_name = effective_workflow.name.to_string()
      let current_digest = workflow_digest(effective_workflow)
      if state.workflow_digest is Some(pinned_digest) &&
        pinned_digest != current_digest {
        return Err(
          WorkflowDigestMismatch(
            workflow=wf_name,
            pinned_digest~,
            current_digest~,
          ),
        )
      }
      guard find_enabled_stage(effective_workflow, stage) is Some(target_stage) else {
        return Err(
          UnknownOrDisabledStage(workflow=wf_name, stage=stage.to_string()),
        )
      }
      if step is Some(st) {
        if find_enabled_step(target_stage, st) is None {
          return Err(
            UnknownOrDisabledStep(
              workflow=wf_name,
              stage=stage.to_string(),
              step=st.to_string(),
            ),
          )
        }
      }
      if stage != current_stage {
        let mut matched_tr : @workflows.StageTransition? = None
        for tr in effective_workflow.transitions {
          if tr.from.to_string() == current_stage.to_string() &&
            tr.to.to_string() == stage.to_string() {
            matched_tr = Some(tr)
            break
          }
        }
        guard matched_tr is Some(tr) else {
          return Err(
            InvalidStageTransition(
              workflow=wf_name,
              from_stage=current_stage.to_string(),
              to_stage=stage.to_string(),
            ),
          )
        }
        if tr.gate is Some(required_gate) {
          let satisfied = match gate_satisfied {
            Some(g) => g.to_string() == required_gate.to_string()
            None => false
          }
          if !satisfied {
            return Err(
              GateNotSatisfied(
                workflow=wf_name,
                from_stage=current_stage.to_string(),
                to_stage=stage.to_string(),
                required_gate=required_gate.to_string(),
              ),
            )
          }
        }
      }
      Ok([
        StageAdvanced(
          from_stage=current_stage,
          to_stage=stage,
          step~,
          gate_satisfied~,
          advanced_at=now,
        ),
      ])
    }
    NarrowPolicy(policy~, catalog~, upper_stack~, now~) => {
      guard state.started else { return Err(RunNotStarted) }
      if state.is_terminal() {
        return Err(RunTerminal(state.status))
      }
      guard state.workflow is Some(wf) &&
        state.stage is Some(st) &&
        state.run_id is Some(rid) else {
        return Err(RunNotStarted)
      }
      let context = build_resolution_context(
        workflow=wf,
        stage=st,
        step?=state.step,
        run_id=rid,
      )
      if check_policy_narrowing(
          catalog,
          upper_stack,
          state.policy_layers,
          policy,
          state.prior_steps[:],
          context,
        )
        is Err(rej) {
        return Err(rej)
      }
      Ok([PolicyNarrowed(policy~, narrowed_at=now)])
    }
    RecordStep(
      effective_workflow~,
      stage~,
      step~,
      actor~,
      outcome~,
      detail~,
      catalog~,
      available~,
      full_stack~,
      next_action_item_id~,
      now~,
    ) => {
      guard state.started else { return Err(RunNotStarted) }
      if state.is_terminal() {
        return Err(RunTerminal(state.status))
      }
      guard state.workflow is Some(wf_name) && state.run_id is Some(rid) else {
        return Err(RunNotStarted)
      }
      let current_digest = workflow_digest(effective_workflow)
      if state.workflow_digest is Some(pinned_digest) &&
        pinned_digest != current_digest {
        return Err(
          WorkflowDigestMismatch(
            workflow=effective_workflow.name.to_string(),
            pinned_digest~,
            current_digest~,
          ),
        )
      }
      guard state.stage is Some(active_stage) else { return Err(RunNotStarted) }
      if active_stage != stage {
        return Err(
          StageNotActive(
            workflow=effective_workflow.name.to_string(),
            active_stage=active_stage.to_string(),
            requested_stage=stage.to_string(),
          ),
        )
      }
      guard find_enabled_stage(effective_workflow, stage) is Some(eff_stage) else {
        return Err(
          UnknownOrDisabledStage(
            workflow=effective_workflow.name.to_string(),
            stage=stage.to_string(),
          ),
        )
      }
      guard find_enabled_step(eff_stage, step) is Some(_) else {
        return Err(
          UnknownOrDisabledStep(
            workflow=effective_workflow.name.to_string(),
            stage=stage.to_string(),
            step=step.to_string(),
          ),
        )
      }
      let effective_action_item_id = if state.has_action_item_id(
          next_action_item_id,
        ) {
        state.next_action_item_id()
      } else {
        next_action_item_id
      }
      let context = build_resolution_context(
        workflow=wf_name,
        stage~,
        step~,
        run_id=rid,
      )
      match
        evaluate_model_policy(
          catalog~,
          available=available[:],
          stack=full_stack,
          prior_steps=state.prior_steps[:],
          context~,
        ) {
        Selected(selection) =>
          Ok([
            StepExecutionRecorded(
              stage~,
              step~,
              actor~,
              outcome~,
              detail~,
              audit=selection.audit(),
              recorded_at=now,
            ),
          ])
        Blocked(blocked_item) =>
          Ok([
            StepBlocked(
              action_item_id=effective_action_item_id,
              stage~,
              step~,
              actor~,
              blocked_item~,
              blocked_at=now,
            ),
          ])
      }
    }
    ResolveBlockedAction(action_item_id~, resolution~, now~) => {
      guard state.started else { return Err(RunNotStarted) }
      if state.is_terminal() {
        return Err(RunTerminal(state.status))
      }
      if resolution.trim().is_empty() {
        return Err(BlankResolution)
      }
      let found = state.open_blocked
        .iter()
        .any(item => item.action_item_id == action_item_id)
      if !found {
        return Err(BlockedActionNotFound(action_item_id))
      }
      Ok([
        BlockedActionResolved(
          action_item_id~,
          resolution=resolution.trim().to_owned(),
          resolved_at=now,
        ),
      ])
    }
    CompleteRun(hierarchy~, now~) => {
      guard state.started else { return Err(RunNotStarted) }
      if state.is_terminal() {
        return Err(RunTerminal(state.status))
      }
      if state.status is Blocked || !state.open_blocked.is_empty() {
        return Err(RunBlocked(open_count=state.open_blocked.length()))
      }
      if hierarchy.open_child_count > 0 {
        return Err(
          OpenChildrenRemain(open_child_count=hierarchy.open_child_count),
        )
      }
      Ok([RunCompleted(completed_at=now)])
    }
    CancelRun(reason~, hierarchy~, now~) => {
      guard state.started else { return Err(RunNotStarted) }
      if state.is_terminal() {
        return Err(RunTerminal(state.status))
      }
      if hierarchy.open_child_count > 0 {
        return Err(
          OpenChildrenRemain(open_child_count=hierarchy.open_child_count),
        )
      }
      Ok([RunCancelled(reason~, cancelled_at=now)])
    }
  }
}

///|
/// Returns the `@eventing.Decider` for live workflow runs.
pub fn live_run_decider() -> @eventing.Decider[
  LiveRunCommand,
  LiveRunState,
  LiveRunEvent,
  LiveRunRejection,
] {
  @eventing.Decider(
    initial=LiveRunState::initial(),
    decide=live_run_decide,
    evolve=live_run_evolve,
    is_terminal=LiveRunState::is_terminal,
  )
}

///|
/// Folds a sequence of `LiveRunEvent`s from `LiveRunState::initial()`.
pub fn fold_live_run_events(events : ArrayView[LiveRunEvent]) -> LiveRunState {
  fold_live_run_events_from(LiveRunState::initial(), events)
}

///|
/// Incrementally folds newly appended `LiveRunEvent`s onto an existing
/// projected `LiveRunState`.
pub fn fold_live_run_events_from(
  state : LiveRunState,
  events : ArrayView[LiveRunEvent],
) -> LiveRunState {
  let mut acc = state
  for ev in events {
    acc = live_run_evolve(acc, ev)
  }
  acc
}

///|
pub extend LiveRunEvent with Eq::{not_equal, equal}

///|
pub extend LiveRunEvent with @debug.Debug::{to_repr}

///|
pub extend StoredLiveRunEvent with Eq::{not_equal, equal}

///|
pub extend StoredLiveRunEvent with @debug.Debug::{to_repr}

///|
pub extend LiveRunRejection with Eq::{not_equal, equal}

///|
pub extend LiveRunRejection with @debug.Debug::{to_repr}

///|
pub extend ParentRunSnapshot with Eq::{not_equal, equal}

///|
pub extend ParentRunSnapshot with @debug.Debug::{to_repr}

///|
pub extend HierarchyContext with Eq::{not_equal, equal}

///|
pub extend HierarchyContext with @debug.Debug::{to_repr}

///|
pub extend ProjectedBlockedAction with Eq::{not_equal, equal}

///|
pub extend ProjectedBlockedAction with @debug.Debug::{to_repr}

///|
pub extend LiveRunState with Eq::{not_equal, equal}

///|
pub extend LiveRunState with @debug.Debug::{to_repr}

///|
pub extend LiveRunCommand with Eq::{not_equal, equal}

///|
pub extend LiveRunCommand with @debug.Debug::{to_repr}
