// The kind and the name of a run (spec "Kind of a run", design RUN-5).

///|
/// What a run is about.
#derive(Eq, Debug)
pub(all) enum Subject {
  /// A branch with commits after the base, and the changes whose folders its
  /// commits change, in the order of their names.
  OnBranch(@app.LineName, ReadOnlyArray[@app.ChangeName])
  /// A change in `openspec/changes/` of the base that no branch run changes.
  OnBase(@app.ChangeName)
}

///|
/// The branch of a spike starts with this text.
let spike_prefix : String = "spike/"

///|
/// The branch of a campaign starts with this text.
let campaign_prefix : String = "campaign/"

///|
/// The kind of the run: the first that applies of `Spike`, `Campaign`,
/// `Change` and `Branch`.
pub fn Subject::kind(self : Subject) -> @app.RunKind {
  match self {
    OnBase(_) => Change
    OnBranch(branch, changes) => {
      let name = branch.to_string()
      if name.has_prefix(spike_prefix) {
        Spike
      } else if name.has_prefix(campaign_prefix) || changes.length() >= 2 {
        Campaign
      } else if changes.length() == 1 {
        Change
      } else {
        Branch
      }
    }
  }
}

///|
/// The name of the run: the change name for a `Change` run, the part after
/// `campaign/` for a campaign branch, and the branch name otherwise.
pub fn Subject::name(self : Subject) -> @app.RunName {
  match (self, self.kind()) {
    (OnBase(change), _) => @app.RunName::of_change(change)
    (OnBranch(_, [change]), Change) => @app.RunName::of_change(change)
    (OnBranch(branch, _), Campaign) => {
      let name = branch.to_string()
      guard name.strip_prefix(campaign_prefix) is Some(rest) else {
        return @app.RunName::of_branch(branch)
      }
      // `campaign/` alone has no part after it: the name is the branch name.
      @app.RunName::RunName(rest.to_owned()) catch {
        _ => @app.RunName::of_branch(branch)
      }
    }
    (OnBranch(branch, _), _) => @app.RunName::of_branch(branch)
  }
}

///|
/// The branch of the run, or `None` for a change with no branch.
pub fn Subject::branch(self : Subject) -> @app.LineName? {
  match self {
    OnBranch(branch, _) => Some(branch)
    OnBase(_) => None
  }
}

///|
/// The changes that the run names, in the order of their names.
pub fn Subject::changes(self : Subject) -> Array[@app.ChangeName] {
  match self {
    OnBranch(_, changes) => changes.iter().collect()
    OnBase(change) => [change]
  }
}

///|
/// The subject of a branch with its commits: the changes are the changes
/// whose folders the commits change.
pub fn Subject::of_branch(
  branch : @app.LineName,
  commits : ArrayView[Commit],
) -> Subject {
  OnBranch(branch, ReadOnlyArray::from_array(changes_of(commits)))
}
