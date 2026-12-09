// The health of a run (spec "Health of a run" to "Idle health"). The
// thresholds are a first guess (decision 0021), so they are named here, in
// one place.

///|
/// A run with more commits than this after its last delivery commit is
/// `OffPlan`.
pub let off_plan_commits : Int32 = 5

///|
/// A run with more requirement lines than this after its last delivery commit
/// is `OffPlan`.
pub let off_plan_requirement_lines : Int32 = 2000

///|
/// A run with no open pull request and this many commits or more after its
/// last delivery commit is `Drifting`.
pub let drifting_commits : Int32 = 3

///|
/// A run with no open pull request and this many requirement lines or more
/// after its last delivery commit is `Drifting`.
pub let drifting_requirement_lines : Int32 = 1000

///|
/// A run whose last commit is older than this, in milliseconds (3 days), is
/// `Idle`.
pub let idle_after_millis : Int64 = 3L * 24L * 60L * 60L * 1000L

///|
/// The facts of a run that its health and its reply need.
#derive(Eq, Debug)
pub(all) struct RunFacts {
  /// The size of a branch run, or `None` for a change with no branch.
  size : @app.RunSize?
  /// The tasks of each change that the run names.
  tasks : ReadOnlyArray[@app.ChangeTasks]
  /// The changes in `openspec/changes/` of the base.
  base_changes : ReadOnlyArray[@app.ChangeName]
  /// Whether the server knows the pull requests of the project.
  pull_requests : @app.PullRequestState
  /// The open pull request of the branch in the same repository.
  pull_request : @app.PullRequest?
  /// The committer time of the tip of the branch, or of the last commit of
  /// the base that changed the change folder.
  last_commit_at : @app.UnixMillis
}

///|
/// The commits after the last delivery commit.
fn RunFacts::commits_after_delivery(self : RunFacts) -> Int32 {
  match self.size {
    Some(size) => size.commits_after_delivery
    None => 0
  }
}

///|
/// The requirement lines after the last delivery commit.
fn RunFacts::requirement_lines_after_delivery(self : RunFacts) -> Int32 {
  match self.size {
    Some(size) => size.requirement_lines_after_delivery
    None => 0
  }
}

///|
/// True when the run has more commits or requirement lines after its last
/// delivery commit than the budget.
pub fn RunFacts::is_off_plan(self : RunFacts) -> Bool {
  self.commits_after_delivery() > off_plan_commits ||
  self.requirement_lines_after_delivery() > off_plan_requirement_lines
}

///|
/// True when the changes have at least one task, each task is ticked, and the
/// folder of one of the changes is still in `openspec/changes/` of the base.
pub fn RunFacts::is_stuck(self : RunFacts) -> Bool {
  let total = self.tasks.iter().fold(init=0, (sum, t) => sum + t.total)
  let ticked = self.tasks.iter().fold(init=0, (sum, t) => sum + t.ticked)
  total >= 1 &&
  ticked == total &&
  self.tasks.iter().any(t => self.base_changes.contains(t.change))
}

///|
/// True when the pull request state is `Known`, the run has no open pull
/// request, and requirements grow after the last delivery commit.
pub fn RunFacts::is_drifting(self : RunFacts) -> Bool {
  self.pull_requests is Known(_) &&
  self.pull_request is None &&
  (
    self.commits_after_delivery() >= drifting_commits ||
    self.requirement_lines_after_delivery() >= drifting_requirement_lines
  )
}

///|
/// True when the run has no commit after the base and no ticked task, or its
/// last commit is older than `idle_after_millis` at the time `now`.
pub fn RunFacts::is_idle(self : RunFacts, now~ : @app.UnixMillis) -> Bool {
  let commits = match self.size {
    Some(size) => size.commits
    None => 0
  }
  let ticked = self.tasks.iter().fold(init=0, (sum, t) => sum + t.ticked)
  let age = now.to_int64() - self.last_commit_at.to_int64()
  (commits == 0 && ticked == 0) || age > idle_after_millis
}

///|
/// The health of the run at the time `now`: the first that applies of
/// `OffPlan`, `Stuck`, `Drifting` and `Idle`, or `OnPlan`.
pub fn RunFacts::health(
  self : RunFacts,
  now~ : @app.UnixMillis,
) -> @app.RunHealth {
  if self.is_off_plan() {
    OffPlan
  } else if self.is_stuck() {
    Stuck
  } else if self.is_drifting() {
    Drifting
  } else if self.is_idle(now~) {
    Idle
  } else {
    OnPlan
  }
}

///|
/// The run of the subject with its facts, at the time `now`. `RunError` comes
/// when the facts do not fit the subject: a branch run with no size, a change
/// with no branch that has a size or a pull request, or a pull request of a
/// different branch.
pub fn Subject::run(
  self : Subject,
  facts : RunFacts,
  now~ : @app.UnixMillis,
) -> @app.Run raise @app.RunError {
  @app.Run::Run(
    name=self.name(),
    kind=self.kind(),
    branch=self.branch(),
    changes=facts.tasks,
    size=facts.size,
    last_commit_at=facts.last_commit_at,
    pull_request=facts.pull_request,
    health=facts.health(now~),
  )
}
