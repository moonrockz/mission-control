///|
/// Scope of one run's initial trigger set. Only a subworkflow parent
/// qualifies a rule. Campaign and wave parents link work items.
priv struct PinnedRun {
  project : @rdf.Iri
  summary : @app.LiveRunSummary
  workflow : @workflows.WorkflowName
  parents : ReadOnlyArray[(@workflows.WorkflowName, @workflows.StageId)]
  rules : ReadOnlyArray[@workflows.Trigger]
}

///|
fn PinnedRun::identity(
  self : PinnedRun,
  id : @workflows.TriggerId,
) -> @workflows.TriggerIdentity {
  @workflows.TriggerIdentity(
    self.project,
    self.workflow,
    id,
    parents=self.parents[:],
  )
}

///|
async fn LiveRunService::trigger_run(
  self : LiveRunService,
  project : @app.ProjectId,
  run : @app.LiveRunId,
) -> (@app.LiveRunSummary, ReadOnlyArray[@workflows.Trigger]) raise Refusal {
  let loaded = self.load_run_cached(project, run) catch {
    err => raise Refusal(err.message())
  }
  guard loaded is Some(cached) &&
    cached.state.to_summary() is Some(summary) &&
    summary.project == project &&
    summary.run_id == run else {
    raise Refusal("Missing or inconsistent trigger binding.")
  }
  (summary, cached.state.initial_triggers())
}

///|
/// Use committed starts for the lineage. Reloading packs after restart
/// would silently adopt workspace edits for existing runs.
async fn LiveRunService::trigger_binding(
  self : LiveRunService,
  project : @app.ProjectId,
  run : @app.LiveRunId,
) -> PinnedRun raise Refusal {
  let (summary, rules) = self.trigger_run(project, run)
  let parents : Array[(@workflows.WorkflowName, @workflows.StageId)] = []
  let seen = [run]
  let mut binding = summary.binding
  while binding.level() is SubWorkflow {
    guard binding.parent_run_id() is Some(parent) &&
      binding.parent_stage_id() is Some(stage) else {
      raise Refusal("Incomplete parent link in trigger binding.")
    }
    if seen.contains(parent) {
      raise Refusal("Cyclic trigger binding.")
    }
    seen.push(parent)
    let (ancestor, _) = self.trigger_run(project, parent)
    let pair = (
      @workflows.WorkflowName(ancestor.workflow.to_string()),
      @workflows.StageId(stage.to_string()),
    ) catch {
      _ => raise Refusal("Invalid parent in trigger binding.")
    }
    parents.push(pair)
    binding = ancestor.binding
  }
  let workflow = @workflows.WorkflowName(summary.workflow.to_string()) catch {
    _ => raise Refusal("Invalid workflow name in trigger binding.")
  }
  let iri = @rdf.Iri(project.to_string()) catch {
    _ => raise Refusal("Invalid project in trigger binding.")
  }
  {
    summary,
    project: iri,
    workflow,
    parents: ReadOnlyArray::from_array(parents.rev()),
    rules,
  }
}

///|
/// Keep the full definition for reconstructing the subscription after
/// adoption. Execution uses the qualified identity as its stable source key.
fn PinnedRun::execution_rule(
  self : PinnedRun,
  rule : @workflows.Trigger,
) -> @execution.Rule raise @execution.ExecutionError {
  project_trigger(self.identity(rule.id), rule)
}

///|
/// Translate one resolved workflow rule for both start and adoption previews.
pub fn project_trigger(
  identity : @workflows.TriggerIdentity,
  rule : @workflows.Trigger,
) -> @execution.Rule raise @execution.ExecutionError {
  let id = @execution.Reference(identity.to_string())
  let action : @execution.Action = match rule.action {
    RunCheck(check) => RunCheck(@execution.Reference(check.to_string()))
    EnlistAgent(role) => EnlistAgent(@execution.Reference(role.pack_text()))
    CreateActionItem(template) => CreateActionItem(template.to_string())
    DraftImprovement(_) =>
      DraftImprovement(@execution.Reference(rule.revision().to_string()))
    OpenIssue(repository, template) =>
      OpenIssue(
        @execution.Reference(repository.to_string()),
        template.to_string(),
      )
  }
  let policy : @execution.Policy = match rule.policy {
    Automatic => Automatic
    Notify => Notify
    Approval => Approval
    Prohibited => Prohibited
  }
  @execution.Rule(
    id~,
    revision=@execution.Reference(rule.revision().to_string()),
    source=id,
    action~,
    cooldown_ms=match rule.cooldown {
      Some(duration) => duration.millis()
      None => 0L
    },
    policy~,
    canonical=rule.canonical(),
  )
}

///|
/// The run retains disabled declarations for inspection. The execution
/// journal only binds rules that can receive observations.
fn PinnedRun::start_snapshot(
  self : PinnedRun,
) -> @execution.StartSnapshot raise @execution.ExecutionError {
  let active : Array[@execution.Rule] = []
  for rule in self.rules {
    if rule.enabled {
      active.push(self.execution_rule(rule))
    }
  }
  Live(ReadOnlyArray::from_array(active))
}

///|
/// A current execution snapshot paired with the committed run facts used to
/// build its subscriptions.
pub struct TriggerRun {
  summary : @app.LiveRunSummary
  snapshot : @execution.Snapshot
  targets : ReadOnlyArray[@trigger_plan.Target]
}

///|
/// Recover from a stop between the committed start and the first observation.
/// Replaying the start checks its immutable contents. Read the current set back
/// from the journal so that a subsequent adoption remains in force.
pub async fn TriggerExecution::sync_live_run(
  self : TriggerExecution,
  project : @app.ProjectId,
  run : @app.LiveRunId,
) -> TriggerRun {
  guard self.live_runs is Some(runs) else { raise ControlRefused }
  let pinned = runs.trigger_binding(project, run)
  let current = self.refresh_binding(pinned)
  let targets = []
  let seen : Set[Int64] = Set([])
  for i, stored in current.rules {
    let origin = current.origins[i]
    if seen.contains(origin.generation) {
      continue
    }
    seen.insert(origin.generation)
    guard current.baseline(stored.id) is Some(first) else {
      raise @execution.ExecutionError::MissingSnapshot(run)
    }
    let since = current
      .adopted_at(stored.id)
      .unwrap_or(pinned.summary.created_at)
    // A sibling that is no longer active still identifies the original
    // checkpoint. Never start a subscription for a wholly retired group.
    for prior in origin.rules {
      let active = current.origin(prior.id) is Some(latest) &&
        latest.generation == origin.generation
      let target = @trigger_plan.Target(
        prior,
        first,
        since,
        generation=origin.generation,
        active~,
      )
      guard pinned.execution_rule(target.rule) == prior else {
        raise @execution.ExecutionError::MalformedRecord
      }
      targets.push(target)
    }
  }
  {
    summary: pinned.summary,
    snapshot: current,
    targets: ReadOnlyArray::from_array(targets),
  }
}

///|
/// Schedule only the definitions in force for this run.
pub fn TriggerRun::plan(
  self : TriggerRun,
  zones~ : ReadOnlyArray[@trigger_sources.Zone] = [],
) -> @trigger_plan.Plan {
  let targets = match self.snapshot.life {
    Active => self.targets
    Completed | Cancelled =>
      ReadOnlyArray::from_iter(
        self.targets
        .iter()
        .filter(t => {
          match t.rule.source {
            RunStarted
            | RunStepRecorded(_)
            | RunStageEntered(_)
            | RunBlocked
            | RunCompleted
            | RunCancelled => true
            _ => false
          }
        }),
      )
  }
  @trigger_plan.Plan(
    self.summary.project,
    self.summary.run_id,
    self.summary.binding.branch(),
    targets,
    zones~,
  )
}

///|
async fn TriggerExecution::refresh_binding(
  self : TriggerExecution,
  pinned : PinnedRun,
) -> @execution.Snapshot {
  let project = pinned.summary.project
  let run = pinned.summary.run_id
  let workflow = @execution.Reference(pinned.workflow.to_string())
  self.bind(project, run, workflow, 1L, pinned.start_snapshot())
  let life : @execution.Life = match pinned.summary.status {
    Active | Blocked => Active
    Completed => Completed
    Cancelled => Cancelled
  }
  self.advance(
    project,
    run,
    pinned.summary.version,
    life,
    terminal_at=pinned.summary.updated_at,
  )
  guard self.current(project, run) is Some(current) else {
    raise @execution.ExecutionError::MissingSnapshot(run)
  }
  guard current.version == pinned.summary.version && current.life == life else {
    raise @execution.ExecutionError::InvalidVersion
  }
  current
}

///|
/// Reject missing definitions, mismatched identities and action substitutions
/// before writing an adoption to the journal.
fn PinnedRun::valid_candidate(
  self : PinnedRun,
  rules : ReadOnlyArray[@execution.Rule],
) -> Bool {
  for stored in rules {
    guard stored.canonical is Some(text) else { return false }
    let rule = @workflows.Trigger::parse(text) catch { _ => return false }
    let projection = self.execution_rule(rule) catch { _ => return false }
    if !rule.enabled || stored != projection {
      return false
    }
  }
  true
}

///|
/// Always acquire the live project lock before the journal lock. Refresh and
/// commit the decision in that order, releasing both before any provider I/O.
/// Detached stores support replay fixtures without a live workspace.
async fn TriggerExecution::live_transaction(
  self : TriggerExecution,
  project : @app.ProjectId,
  run : @app.LiveRunId,
  decide : (@execution.Ledger, PinnedRun?) -> @execution.Event? raise,
  entered? : async (Transaction) -> Unit,
  origin~ : @app.LiveRunId? = None,
) -> Transaction {
  guard self.live_runs is Some(runs) else {
    return self.transact(project, entered?, view => {
      if view.current(run) is Some(current) && current.live {
        raise ControlRefused
      }
      decide(view, None)
    })
  }
  let result : Ref[Result[Transaction, Error]?] = Ref(None)
  runs.store.val.with_project_lock(project, () => {
    result.val = try {
      if origin is Some(source) && source != run {
        ignore(self.refresh_binding(runs.trigger_binding(project, source)))
      }
      let pinned = runs.trigger_binding(project, run)
      ignore(self.refresh_binding(pinned))
      self.transact(project, entered?, view => decide(view, Some(pinned)))
    } catch {
      err => Some(Err(err))
    } noraise {
      tx => Some(Ok(tx))
    }
  })
  match result.val {
    Some(Ok(tx)) => tx
    Some(Err(err)) => raise err
    None => raise CorruptJournal
  }
}
