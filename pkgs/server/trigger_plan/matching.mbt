///|
/// Facts for the run at evaluation time. An unobserved value differs from a
/// known negative result, including a Missing artifact.
pub(all) struct Facts {
  stage : @app.WireStageId
  step : @app.WireStepId?
  health : @app.RunHealth?
  checks : @sources.Checks?
  artifacts : ReadOnlyArray[
    (@workflows.ArtifactKind, @workflows.ContractStatus),
  ]
}

///|
fn health(value : @app.RunHealth) -> @workflows.TriggerHealth {
  match value {
    OnPlan => OnPlan
    OffPlan => OffPlan
    Stuck => Stuck
    Drifting => Drifting
    Idle => Idle
  }
}

///|
fn checks(value : @sources.Checks) -> @workflows.TriggerCheckResult {
  match value {
    Pending => Pending
    Passed => Passed
    Failed => Failed
    Cancelled => Cancelled
    Skipped => Skipped
  }
}

///|
fn satisfied(value : Bool) -> @execution.Conditions {
  if value {
    Match
  } else {
    Cleared
  }
}

///|
/// The same predicate drives elapsed time and dispatch rechecks.
pub fn Facts::evaluate(
  self : Facts,
  test_ : @workflows.TriggerCondition,
) -> @execution.Conditions {
  match test_ {
    Stage(id) => satisfied(self.stage.to_string() == id.to_string())
    Step(id) =>
      satisfied(self.step is Some(step) && step.to_string() == id.to_string())
    Health(expected) =>
      match self.health {
        Some(actual) => satisfied(health(actual) == expected)
        None => Unknown
      }
    CheckResult(expected) =>
      match self.checks {
        Some(actual) => satisfied(checks(actual) == expected)
        None => Unknown
      }
    ArtifactStatus(kind, expected) => {
      let mut result = None
      for (observed, status) in self.artifacts {
        if observed == kind {
          if result is Some(previous) && previous != status {
            return Unknown
          }
          result = Some(status)
        }
      }
      match result {
        Some(actual) => satisfied(actual == expected)
        None => Unknown
      }
    }
  }
}

///|
/// A known false condition clears the conjunction even if another fact is
/// unavailable. Unknown facts alone never authorize an action.
pub fn Facts::conditions(
  self : Facts,
  rule : @workflows.Trigger,
) -> @execution.Conditions {
  let mut result = match rule.source {
    TimeElapsed(_, condition) => self.evaluate(condition)
    _ => @execution.Conditions::Match
  }
  for condition in rule.conditions {
    match self.evaluate(condition) {
      Cleared => return Cleared
      Unknown => if result != Cleared { result = Unknown }
      Match => ()
    }
  }
  result
}

///|
/// The source already scoped paths, schedule slots and elapsed intervals to
/// the subscription. Match the rule's event arguments within that group.
fn selects(source : @workflows.TriggerSource, event : @sources.Event) -> Bool {
  match (source, event) {
    (RunStarted, Started)
    | (RunBlocked, Blocked)
    | (RunCompleted, Completed)
    | (RunCancelled, Cancelled)
    | (TimeElapsed(_, _), Elapsed(_))
    | (TimeSchedule(_), Scheduled(_, _, _)) => true
    (RunStageEntered(id), StageEntered(actual)) =>
      id is None || (id is Some(stage) && stage.to_string() == actual)
    (RunStepRecorded(id), StepRecorded(actual)) =>
      id is None || (id is Some(step) && step.to_string() == actual)
    (RunHealthChanged(expected), HealthChanged(_, actual)) =>
      health(actual) == expected
    (RunBudgetExceeded(None), BudgetExceeded(_))
    | (RunBudgetExceeded(Some(Lines)), BudgetExceeded(RequirementLines))
    | (RunBudgetExceeded(Some(Commits)), BudgetExceeded(Commits)) => true
    (PrChecksChanged(expected), ChecksChanged(_, actual, _)) =>
      expected is None || expected == Some(checks(actual))
    (FilesystemChanged(files), FileChanged(root, change)) => {
      let kind : @workflows.TriggerFileChange = match change {
        Created(_) => Added
        Modified(_) => Modified
        Deleted(_) => Deleted
        Renamed(_, _) => Renamed
      }
      file_root(files) == root && files.changes.contains(kind)
    }
    _ => false
  }
}
