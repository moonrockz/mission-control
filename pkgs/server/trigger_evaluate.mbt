///|
/// Return a previously observed occurrence from the host. This port never
/// accepts an event, file contents or an occurrence ID from the client.
pub(open) trait TriggerCurrent {
  fn observer(Self) -> &TriggerObservationHost
  fn latest(Self, @app.TriggerSelection) -> @trigger_sources.Handoff?
}

///|
fn example_event(input : @app.TriggerExample) -> @trigger_sources.Event {
  fn folder(name : @app.TriggerKey) -> @trigger_sources.Root {
    if name.text == "worktree" {
      Worktree
    } else {
      External(name.text)
    }
  }
  match input {
    Started => Started
    Blocked => Blocked
    Completed => Completed
    Cancelled => Cancelled
    Stage(id) => StageEntered(id.to_string())
    Step(id) => StepRecorded(id.to_string())
    Health(before, after) => HealthChanged(before, after)
    CommitBudget => BudgetExceeded(Commits)
    LineBudget => BudgetExceeded(RequirementLines)
    Added(root, path) => FileChanged(folder(root), Created(path))
    Modified(root, path) => FileChanged(folder(root), Modified(path))
    Deleted(root, path) => FileChanged(folder(root), Deleted(path))
    Renamed(root, before, after) =>
      FileChanged(folder(root), Renamed(before, after))
  }
}

///|
priv struct EvaluationPlan {
  snapshot : @execution.Snapshot
  rule : @execution.Rule
  target : @trigger_plan.Target
  worker : @trigger_auth.Dispatch
  paused : Bool
}

///|
fn TriggerExecution::evaluation_plan(
  self : TriggerExecution,
  view : @execution.Ledger,
  selection : @app.TriggerSelection,
) -> EvaluationPlan raise {
  let project = selection.project
  let run = selection.run
  let now = (self.locks.now)()
  let id = @execution.Reference(selection.rule.text)
  guard self.access is Some(access) &&
    access.caller(project, now) is Some(caller) &&
    caller.project == project &&
    caller.now == now &&
    may_read_trigger(caller, run, id, Inspect) &&
    may_read_trigger(caller, run, id, Evaluate) &&
    view.current(run) is Some(snapshot) &&
    snapshot.rules
    .iter()
    .find_first(r => {
      r.id == id && r.revision.text == selection.revision.to_string()
    })
    is Some(rule) &&
    snapshot.baseline(id) is Some(first) &&
    access.for_grant(project, snapshot, rule, now) is Some(worker) &&
    worker.context.now == now &&
    worker.context.project == project else {
    raise ControlRefused
  }
  let target = @trigger_plan.Target(
    rule,
    first,
    snapshot.adopted_at(id).unwrap_or(@app.UnixMillis::zero()),
  )
  {
    snapshot,
    rule,
    target,
    worker,
    paused: view.paused({ workflow: snapshot.workflow, rule: id, }),
  }
}

///|
fn policy_name(value : @trigger_auth.PreviewDisposition) -> String {
  match value {
    ApprovalRequired => "approval_required"
    Preauthorized => "preauthorized"
    Automatic => "automatic"
    Notify => "notify"
    Prohibited => "prohibited"
    Denied => "denied"
    Unavailable => "unavailable"
  }
}

///|
fn EvaluationPlan::explain(
  self : EvaluationPlan,
  ledger : @execution.Ledger,
  event : @trigger_sources.Event,
  facts : @trigger_plan.Facts,
) -> @app.TriggerEvaluation raise {
  let check = @trigger_plan.preview(self.target.rule, event, facts)
  let access = self.worker.preview(ledger, self.snapshot, self.rule)
  {
    matches: check.source,
    conditions: match check.conditions {
      Match => "match"
      Cleared => "cleared"
      Unknown => "unknown"
    },
    operation: @app.TriggerKey(access.operation.name()),
    policy: policy_name(access.disposition),
    rights: access.required.map(right => @app.TriggerKey(right.name())),
    missing: access.missing.map(right => @app.TriggerKey(right.name())),
    paused: self.paused,
    request: None,
  }
}

///|
/// A supplied example cannot reach the live handoff path.
pub async fn TriggerExecution::simulate_sample(
  self : TriggerExecution,
  selection : @app.TriggerSelection,
  sample : @app.TriggerSample,
) -> @app.TriggerEvaluation {
  let tx = self.transact(selection.project, _ => None)
  let plan = self.evaluation_plan(tx.view, selection)
  let event = example_event(sample.event)
  let health = match event {
    HealthChanged(_, after) => Some(after)
    _ => sample.health
  }
  plan.explain(tx.view, event, {
    stage: sample.stage,
    step: sample.step,
    health,
    checks: None,
    artifacts: [],
  })
}

///|
fn TriggerExecution::current_handoff(
  self : TriggerExecution,
  plan : EvaluationPlan,
  selection : @app.TriggerSelection,
  source : &TriggerCurrent,
) -> @trigger_sources.Handoff raise {
  guard source.latest(selection) is Some(batch) &&
    batch.observation.run == selection.run &&
    batch.observation.project == selection.project &&
    batch.recipients.contains(plan.target.recipient) &&
    batch.observation.at_ms >= plan.target.since.to_int64() &&
    batch.observation.at_ms <= (self.locks.now)().to_int64() else {
    raise ControlRefused
  }
  let folder = match batch.observation.event {
    FileChanged(root, _) => Some(root)
    _ => None
  }
  guard self.may_observe(
    source.observer(),
    selection.project,
    selection.run,
    [plan.target.recipient],
    folder,
  ) else {
    raise ControlRefused
  }
  batch
}

///|
/// Only the real source supplies the occurrence. Recheck the caller and
/// observation under the project lock before appending a reservation.
pub async fn TriggerExecution::evaluate_current(
  self : TriggerExecution,
  selection : @app.TriggerSelection,
  source : &TriggerCurrent,
  dry_run~ : Bool,
) -> @app.TriggerEvaluation {
  let project = selection.project
  let run = selection.run
  let before = self.transact(project, _ => None)
  let plan = self.evaluation_plan(before.view, selection)
  let expected = self.current_handoff(plan, selection, source)
  let facts = source.observer().facts(project, run)
  guard self.live_runs is Some(runs) else { raise ControlRefused }
  if dry_run {
    let binding = runs.trigger_binding(project, run)
    let current = self.transact(project, _ => None)
    let check = self.evaluation_plan(current.view, selection)
    let latest = self.current_handoff(check, selection, source)
    guard latest.observation == expected.observation else {
      raise ControlRefused
    }
    return check.explain(current.view, latest.observation.event, {
      ..facts,
      stage: binding.summary.stage,
      step: binding.summary.step,
    })
  }
  let result : Ref[
    (@app.TriggerEvaluation, @execution.Recipient, @execution.Reference)?,
  ] = Ref(None)
  let tx = self.live_transaction(project, run, (view, pinned) => {
    guard pinned is Some(binding) else { raise ControlRefused }
    let check = self.evaluation_plan(view, selection)
    let batch = self.current_handoff(check, selection, source)
    guard batch.observation == expected.observation &&
      batch.observation.at_ms >= binding.summary.created_at.to_int64() &&
      binding.execution_rule(check.target.rule) == check.rule else {
      raise ControlRefused
    }
    let actual = {
      ..facts,
      stage: binding.summary.stage,
      step: binding.summary.step,
    }
    let report = check.explain(view, batch.observation.event, actual)
    guard report.matches else { raise ControlRefused }
    let current : TriggerRun = {
      summary: binding.summary,
      snapshot: check.snapshot,
      targets: [check.target],
    }
    let event = current.observation(batch.observation)
    let recipient : @execution.Recipient = {
      run,
      rule: check.rule.id,
      revision: check.rule.revision,
      source: check.rule.source,
      conditions: actual.conditions(check.target.rule),
    }
    result.val = Some((report, recipient, event.occurrence))
    view.handoff(event, [recipient])
  })
  guard result.val is Some((report, recipient, key)) &&
    tx.view.lookup(recipient, key) is Some(id) else {
    raise CorruptJournal
  }
  { ..report, request: Some(@app.ActionItemId(id.text)), }
}
