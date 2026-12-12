///|
/// The pinned rule to which execution must give a durable disposition.
#derive(Eq, Debug)
pub struct Recipient {
  rule : String
  revision : String
}

///|
/// An invalid source declaration or a discontinuity in committed data.
#derive(Eq, Debug)
pub(all) suberror SourceError {
  MissingIdentity
  InvalidPattern(String)
  InvalidDuration(Int64)
  InvalidSchedule
  UnsupportedZone(String)
  BrokenStream(Int64)
  InvalidCheckpoint
}

///|
/// Keep the fully qualified rule ID and revision from the pinned snapshot.
pub fn Recipient::Recipient(
  rule : String,
  revision : String,
) -> Recipient raise SourceError {
  guard !rule.trim().is_empty() && !revision.trim().is_empty() else {
    raise MissingIdentity
  }
  { rule, revision, }
}

///|
/// A crossing is independent of the resulting health.
#derive(Eq, Debug)
pub(all) enum Budget {
  Commits
  RequirementLines
}

///|
/// The aggregate result of checks for one pull request head.
#derive(Eq, Debug)
pub(all) enum Checks {
  Pending
  Passed
  Failed
  Cancelled
  Skipped
}

///|
/// Payload of a committed or sampled occurrence. File paths are relative.
#derive(Eq, Debug)
pub(all) enum Event {
  Started
  StageEntered(String)
  StepRecorded(String)
  Blocked
  Completed
  Cancelled
  HealthChanged(@app.RunHealth, @app.RunHealth)
  BudgetExceeded(Budget)
  ChecksChanged(Checks, Checks, @app.RevisionId)
  FileChanged(Root, Change)
  Elapsed(Int64)
  Scheduled(String, String, Int32)
}

///|
/// An occurrence ID is stable in its project and run across retries.
#derive(Eq, Debug)
pub struct Observation {
  project : @app.ProjectId
  run : @app.LiveRunId
  occurrence : String
  at_ms : Int64
  event : Event
  /// File SHA-256 hex at observation time, "deleted" for a removal.
  fingerprint : String?
}

///|
/// Execution acknowledges this entire set after it records all recipients.
#derive(Eq, Debug)
pub struct Handoff {
  observation : Observation
  recipients : ReadOnlyArray[Recipient]
}

///|
/// A committed sequence can advance without a trigger event.
pub fn committed(record : @runs.StoredLiveRunEvent) -> Event? {
  match record.event {
    RunStarted(..) => Some(Started)
    StageAdvanced(to_stage~, ..) => Some(StageEntered(to_stage.to_string()))
    StepExecutionRecorded(step~, ..) => Some(StepRecorded(step.to_string()))
    StepBlocked(..) => Some(Blocked)
    RunCompleted(..) => Some(Completed)
    RunCancelled(..) => Some(Cancelled)
    PolicyNarrowed(..) | BlockedActionResolved(..) => None
  }
}

///|
/// Compare only known samples. The caller retains the last good one on failure.
#derive(Eq, Debug)
pub struct Branch {
  health : @app.RunHealth?
  commits : Bool
  lines : Bool
}

///|
/// Use the health that Delivery derived and the same budget limits.
pub fn Branch::Branch(
  health : @app.RunHealth,
  size : @app.RunSize,
  pull_requests_known~ : Bool = true,
) -> Branch {
  {
    health: if !pull_requests_known && (health is OnPlan || health is Drifting) {
      None
    } else {
      Some(health)
    },
    commits: size.commits_after_delivery > @app.off_plan_commits,
    lines: size.requirement_lines_after_delivery >
    @app.off_plan_requirement_lines,
  }
}

///|
/// One poll can produce more than one independent crossing.
pub fn Branch::changes(
  self : Branch,
  previous : Branch?,
) -> ReadOnlyArray[Event] {
  guard previous is Some(old) else { return [] }
  let events = []
  if self.health is Some(next) &&
    old.health is Some(previous) &&
    previous != next {
    events.push(HealthChanged(previous, next))
  }
  if self.commits && !old.commits {
    events.push(BudgetExceeded(Commits))
  }
  if self.lines && !old.lines {
    events.push(BudgetExceeded(RequirementLines))
  }
  ReadOnlyArray::from_array(events)
}
