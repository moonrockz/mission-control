// The size of a run and the changes that its commits name (design RUN-1).

///|
/// The size of a branch run from its commits, the newest first. The commits
/// after the last delivery commit are the commits before the first commit
/// that `delivers`. `RunSizeError` comes only when a count is too large for
/// an `Int`.
pub fn size_of(
  commits : ArrayView[Commit],
) -> @app.RunSize raise @app.RunSizeError {
  let mut commits_after_delivery = 0
  let mut requirement_lines_after_delivery = 0
  for commit in commits {
    if commit.delivers() {
      break
    }
    commits_after_delivery += 1
    requirement_lines_after_delivery += commit.added(Requirement)
  }
  @app.RunSize::RunSize(
    commits=commits.length(),
    requirement_lines=commits.fold(init=0, (sum, commit) => {
      sum + commit.added(Requirement)
    }),
    delivery_lines=commits.fold(init=0, (sum, commit) => {
      sum + commit.added(Delivery)
    }),
    commits_after_delivery~,
    requirement_lines_after_delivery~,
  )
}

///|
/// The changes whose folders the commits change, each one time, in the order
/// of their names. A folder in `openspec/changes/archive/` is not a change.
pub fn changes_of(commits : ArrayView[Commit]) -> Array[@app.ChangeName] {
  let names : Array[@app.ChangeName] = []
  for commit in commits {
    for change in commit.changes {
      if change.change is Some(name) && !names.contains(name) {
        names.push(name)
      }
    }
  }
  names.sort()
  names
}
