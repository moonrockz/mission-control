// Parked runs (design RUN-6, spec "Parked runs" to "No reads of a parked
// branch"). The server decides whether a branch is parked from cheap facts
// only, before it reads the commits of the branch.

///|
/// What the server knows of the pull requests of one branch before it reads
/// the commits of the branch.
#derive(Eq, Debug)
pub(all) struct BranchPullRequests {
  /// Whether the server knows the pull requests of the project.
  state : @app.PullRequestState
  /// The open pull request of the branch in the same repository.
  open : @app.PullRequest?
  /// The newest merged pull request of the same repository whose head is the
  /// branch.
  merged : @app.PullRequestNumber?
}

///|
/// Why the branch is parked at the time `now`, or `None` for an active branch.
/// `Merged` needs the state `Known`, no open pull request and a merged pull
/// request of the branch. Otherwise a branch whose last commit is older than
/// `@app.idle_after_millis` is `Idle`: a branch always has a commit after the
/// base, so the age is the only fact of the health `Idle` that it can have.
pub fn parked_reason_of_branch(
  pull_requests : BranchPullRequests,
  last_commit_at~ : @app.UnixMillis,
  now~ : @app.UnixMillis,
) -> @app.ParkedReason? {
  if pull_requests.state is Known(_) &&
    pull_requests.open is None &&
    pull_requests.merged is Some(number) {
    return Some(Merged(number))
  }
  let age = now.to_int64() - last_commit_at.to_int64()
  if age > @app.idle_after_millis {
    Some(Idle)
  } else {
    None
  }
}

///|
/// The parked run of a run with no branch whose health is `Idle`, or `None`.
/// The server reads a change on the base in full, because its reads are few,
/// and parks it after the reads.
pub fn parked_of_base_change(run : @app.Run) -> @app.ParkedRun? {
  guard run.branch is None &&
    run.health is Idle &&
    run.changes.get(0) is Some(tasks) else {
    return None
  }
  Some(
    @app.ParkedRun::ParkedRun(
      subject=BaseChange(tasks.change),
      last_commit_at=run.last_commit_at,
      reason=Idle,
    ),
  ) catch {
    _ => None
  }
}
