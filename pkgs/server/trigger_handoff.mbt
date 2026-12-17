///|
/// Use the same opaque path reference for observations and provider writes.
/// The execution journal never needs a workstation path or file contents.
pub fn trigger_file_write(
  summary : @app.LiveRunSummary,
  root : @trigger_sources.Root,
  relative : String,
  fingerprint : String,
) -> @execution.Write raise @execution.ExecutionError {
  let scope = match root {
    External(_) => None
    Worktree =>
      Some(
        summary.binding
        .branch()
        .map(b => b.to_string())
        .unwrap_or(summary.run_id.to_string()),
      )
  }
  let root_name = match root {
    Worktree => "worktree"
    External(name) => "external/" + name
  }
  let key = @json.ToJson::to_json((summary.project, root_name, scope, relative)).stringify()
  let digest = @runs.sha256_hex(@utf8.encode(key))
  {
    artifact: @execution.Reference("file/" + digest),
    fingerprint: @execution.Reference(fingerprint),
  }
}

///|
fn TriggerRun::observation(
  self : TriggerRun,
  observation : @trigger_sources.Observation,
) -> @execution.Observation raise @execution.ExecutionError {
  let observed = @app.UnixMillis(observation.at_ms) catch {
    _ => raise InvalidRecipient
  }
  let occurrence = @execution.Reference(observation.occurrence)
  let event : @execution.Life = match observation.event {
    Completed => Completed
    Cancelled => Cancelled
    _ => Active
  }
  if observation.event is FileChanged(root, change) {
    guard observation.fingerprint is Some(fingerprint) else {
      raise InvalidRecipient
    }
    let path = match change {
      Created(path) | Modified(path) | Deleted(path) | Renamed(_, path) => path
    }
    let write = trigger_file_write(self.summary, root, path, fingerprint)
    return {
      occurrence,
      observed,
      inputs: [occurrence, write.artifact],
      event,
      cause: Write(write.artifact, write.fingerprint),
    }
  }
  let evidence = match observation.event {
    Started => "run/started"
    StageEntered(stage) => "stage/" + stage
    StepRecorded(step) => "step/" + step
    Completed => "run/completed"
    Cancelled => "run/cancelled"
    Blocked => "run/blocked"
    HealthChanged(before, after) =>
      "health/" +
      before.to_json().stringify() +
      "/" +
      after.to_json().stringify()
    BudgetExceeded(Commits) => "budget/commits"
    BudgetExceeded(RequirementLines) => "budget/lines"
    ChecksChanged(before, after, head) =>
      "checks/" +
      head.to_string() +
      "/" +
      check_key(before) +
      "/" +
      check_key(after)
    Scheduled(zone, slot, skipped) =>
      "schedule/\{zone}/\{slot}/skipped/\{skipped}"
    Elapsed(since) => "elapsed/\{since}"
    FileChanged(_, _) => raise InvalidRecipient
  }
  {
    occurrence,
    observed,
    inputs: [occurrence, @execution.Reference(evidence)],
    event,
    cause: Independent,
  }
}

///|
/// Return only after every recipient is durable. Replaying a lost reply
/// returns the original IDs. A missing or stale recipient fails the batch.
pub async fn TriggerExecution::accept_trigger(
  self : TriggerExecution,
  handoff : @trigger_sources.Handoff,
  health? : @app.RunHealth,
  checks? : @trigger_sources.Checks,
  artifacts~ : ReadOnlyArray[
    (@workflows.ArtifactKind, @workflows.ContractStatus),
  ] = [],
) -> ReadOnlyArray[@execution.Reference] {
  let observation = handoff.observation
  let current = self.sync_live_run(observation.project, observation.run)
  let facts : @trigger_plan.Facts = {
    stage: current.summary.stage,
    step: current.summary.step,
    health,
    checks,
    artifacts,
  }
  let recipients : Array[@execution.Recipient] = []
  guard !handoff.recipients.is_empty() else {
    raise @execution.ExecutionError::InvalidRecipient
  }
  for recipient in handoff.recipients {
    let matched = current.targets
      .iter()
      .filter(t => t.active && t.matches(recipient, observation.event))
      .next()
    if matched is None &&
      current.targets
      .iter()
      .any(t => !t.active && t.matches(recipient, observation.event)) {
      // The journal already contains the superseding adoption. Preserve
      // delivery to every still-current sibling of the previous group.
      continue
    }
    guard matched is Some(target) &&
      observation.at_ms >= target.since.to_int64() else {
      raise @execution.ExecutionError::InvalidRecipient
    }
    let rule = @execution.Reference(recipient.rule)
    recipients.push({
      run: observation.run,
      rule,
      source: rule,
      revision: @execution.Reference(recipient.revision),
      conditions: facts.conditions(target.rule),
    })
  }
  if recipients.is_empty() {
    return []
  }
  let projected = current.observation(observation)
  let cause = if observation.event is Started &&
    current.summary.workflow.to_string() == "improvement-v1" &&
    self.drafts is Some(host) {
    host.cause(observation.project, observation.run)
  } else {
    projected.cause
  }
  self.handoff(
    observation.project,
    { ..projected, cause, },
    ReadOnlyArray::from_array(recipients),
  )
}

///|
fn check_key(value : @trigger_sources.Checks) -> String {
  match value {
    Passed => "passed"
    Failed => "failed"
    Cancelled => "cancelled"
    Skipped => "skipped"
    Pending => "pending"
  }
}
