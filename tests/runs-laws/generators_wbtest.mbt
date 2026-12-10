// Generators of the laws of runs. Each generated value comes from seeds of
// `UInt32`, so each value is correct by construction, and a shrink of the
// seeds keeps it correct.

///|
/// Seeds for one generated value.
#derive(@debug.Debug)
priv struct Seeds {
  a : UInt32
  b : UInt32
  c : UInt32
}

///|
impl @quickcheck.Arbitrary for Seeds with fn arbitrary(size, state) {
  {
    a: @quickcheck.Arbitrary::arbitrary(size, state),
    b: @quickcheck.Arbitrary::arbitrary(size, state),
    c: @quickcheck.Arbitrary::arbitrary(size, state),
  }
}

///|
impl @shrink.Shrink for Seeds with fn shrink(self) {
  @shrink.Shrink::shrink((self.a, self.b, self.c)).map(t => {
    a: t.0,
    b: t.1,
    c: t.2,
  })
}

///|
/// A sequence of choices from one seed (a linear congruential generator).
priv struct Dice {
  mut state : UInt32
}

///|
fn Dice::Dice(seed : UInt32) -> Dice {
  { state: seed, }
}

///|
/// A number from 0 to `n - 1`.
fn Dice::roll(self : Dice, n : Int32) -> Int32 {
  self.state = self.state * 1664525U + 1013904223U
  ((self.state >> 8) % n.reinterpret_as_uint()).reinterpret_as_int()
}

///|
fn[T] Dice::pick(self : Dice, items : ReadOnlyArray[T]) -> T {
  items[self.roll(items.length())]
}

///|
let change_pool : ReadOnlyArray[String] = [
  "add-widget", "add-gadget", "fix-parser", "add-shell-strip-and-home",
]

///|
let code_pool : ReadOnlyArray[String] = [
  "pkgs/widget/widget.mbt", "apps/cli/main.mbt", "SOFTWARE_FACTORY.md", "openspec/specs/widget/spec.md",
  "docs/guides/web-ui.md", "openspec/changesets.md",
]

///|
let change_files : ReadOnlyArray[String] = [
  "proposal.md", "design.md", "tasks.md", "specs/widget/spec.md",
]

///|
/// A path of a file: a requirement file, a delivery file or a file of a
/// change in the archive.
fn path_of(dice : Dice) -> String {
  match dice.roll(3) {
    0 => "openspec/changes/\{dice.pick(change_pool)}/\{dice.pick(change_files)}"
    1 => dice.pick(code_pool)
    _ =>
      "openspec/changes/archive/2026-12-0\{dice.roll(9) + 1}-\{dice.pick(change_pool)}/\{dice.pick(change_files)}"
  }
}

///|
/// A line of `--numstat`: added, removed and the path, or `-` for a binary
/// file.
fn numstat_of(dice : Dice) -> String {
  let path = path_of(dice)
  match dice.roll(6) {
    0 => "-\t-\t\{path}"
    1 => "0\t\{dice.roll(500)}\t\{path}"
    _ => "\{dice.roll(3000)}\t\{dice.roll(100)}\t\{path}"
  }
}

///|
/// The output of `git log` with `log_arguments` for 0 to 9 commits, the
/// newest first, each with 0 to 4 files.
fn log_of(dice : Dice) -> String {
  let text = StringBuilder()
  let count = dice.roll(10)
  for i = count; i >= 1; i = i - 1 {
    text.write_string("\{@runs.commit_marker}")
    text.write_string("\{"0".repeat(39)}\{i % 10} \{1796839893 + i}\n\n")
    for _ in 0..<dice.roll(5) {
      text.write_string(numstat_of(dice) + "\n")
    }
  }
  text.to_string()
}

///|
fn millis(value : Int64) -> @app.UnixMillis raise {
  @app.UnixMillis::UnixMillis(value)
}

///|
let now_value : Int64 = 1796839893000L

///|
let day : Int64 = 24L * 60L * 60L * 1000L

///|
let branch_pool : ReadOnlyArray[String] = [
  "feat/a", "feat/b", "spike/shell", "campaign/wave-a", "campaign/", "ci/windows-unzip",
  "release/v0.13.0",
]

///|
/// Counts after the last delivery commit near each threshold.
let commit_counts : ReadOnlyArray[Int32] = [0, 1, 2, 3, 4, 5, 6, 7]

///|
let line_counts : ReadOnlyArray[Int32] = [0, 500, 999, 1000, 2000, 2001, 2400]

///|
let ages : ReadOnlyArray[Int64] = [
  0L,
  1000L,
  3L * 24L * 60L * 60L * 1000L,
  3L * 24L * 60L * 60L * 1000L + 1L,
  5L * 24L * 60L * 60L * 1000L,
]

///|
/// A subject and the facts of a run.
fn run_input_of(dice : Dice) -> (@runs.Subject, @runs.RunFacts) raise {
  let names = []
  for _ in 0..<dice.roll(4) {
    let name = @app.ChangeName::ChangeName(dice.pick(change_pool))
    if !names.contains(name) {
      names.push(name)
    }
  }
  names.sort()
  let on_branch = dice.roll(3) != 0
  let (subject, changes) = if on_branch {
    let branch = @app.LineName::LineName(dice.pick(branch_pool))
    (@runs.Subject::OnBranch(branch, ReadOnlyArray::from_array(names)), names)
  } else {
    let change = @app.ChangeName::ChangeName(dice.pick(change_pool))
    (@runs.Subject::OnBase(change), [change])
  }
  let tasks = changes.map(change => {
    let total = dice.roll(4)
    let ticked = if dice.roll(2) == 0 { total } else { dice.roll(total + 1) }
    @app.ChangeTasks::ChangeTasks(change, ticked~, total~)
  })
  let base_changes = []
  for name in change_pool {
    if dice.roll(2) == 0 {
      base_changes.push(@app.ChangeName::ChangeName(name))
    }
  }
  let size = if on_branch {
    let after = dice.pick(commit_counts)
    let commits = after + dice.roll(3)
    let lines = if after == 0 { 0 } else { dice.pick(line_counts) }
    let (requirement_lines, delivery_lines) = if commits == 0 {
      (0, 0)
    } else {
      (lines + dice.roll(100), dice.roll(100))
    }
    Some(
      @app.RunSize::RunSize(
        commits~,
        requirement_lines~,
        delivery_lines~,
        commits_after_delivery=after,
        requirement_lines_after_delivery=lines,
      ),
    )
  } else {
    None
  }
  let known = dice.roll(2) == 0
  let pull_requests : @app.PullRequestState = if known {
    Known(GhCli)
  } else {
    Unknown("gh is missing")
  }
  let pull_request = match subject {
    OnBranch(branch, _) if known && dice.roll(2) == 0 =>
      Some(@app.PullRequest::{
        number: @app.PullRequestNumber::PullRequestNumber(dice.roll(500) + 1),
        title: "Title \{dice.roll(10)}",
        draft: dice.roll(2) == 0,
        url: "https://github.com/o/r/pull/\{dice.roll(500) + 1}",
        head_branch: branch,
      })
    _ => None
  }
  let facts : @runs.RunFacts = {
    size,
    tasks: ReadOnlyArray::from_array(tasks),
    base_changes: ReadOnlyArray::from_array(base_changes),
    pull_requests,
    pull_request,
    last_commit_at: millis(now_value - dice.pick(ages)),
  }
  (subject, facts)
}

///|
/// A run with a name, a health and a time from small pools, so that runs
/// often share a health, a time or a name.
fn run_of(dice : Dice) -> @app.Run raise {
  let (subject, facts) = run_input_of(dice)
  let run = subject.run(facts, now=millis(now_value))
  let name = @app.RunName::RunName(dice.pick(["a", "b", "ab", "\u{1F600}"]))
  @app.Run::Run(
    name~,
    kind=run.kind,
    branch=run.branch,
    changes=run.changes,
    size=run.size,
    last_commit_at=millis(now_value - dice.roll(3).to_int64() * day),
    pull_request=run.pull_request,
    health=dice.pick(@app.run_healths),
  )
}

///|
/// A parked run: a branch or a change on the base, with a time and a name from
/// small pools. Only a branch with `known` pull requests can have the reason
/// `Merged`.
fn parked_of(dice : Dice, known~ : Bool) -> @app.ParkedRun raise {
  let subject : @app.ParkedSubject = if dice.roll(3) == 0 {
    BaseChange(@app.ChangeName::ChangeName(dice.pick(change_pool)))
  } else {
    Branch(@app.LineName::LineName(dice.pick(branch_pool)))
  }
  let reason : @app.ParkedReason = if known &&
    subject is Branch(_) &&
    dice.roll(2) == 0 {
    Merged(@app.PullRequestNumber::PullRequestNumber(dice.roll(900) + 1))
  } else {
    Idle
  }
  @app.ParkedRun::ParkedRun(
    subject~,
    last_commit_at=millis(now_value - dice.roll(3).to_int64() * day),
    reason~,
  )
}

///|
/// A reply to `list_runs`: available or unavailable.
fn project_runs_of(dice : Dice) -> @app.ProjectRuns raise {
  if dice.roll(4) == 0 {
    return Unavailable(
      dice.pick([
        "the folder is not a Git repository", "the base reference is missing", "git: timed out \u{1F600}",
      ]),
    )
  }
  let runs = []
  for _ in 0..<dice.roll(6) {
    runs.push(run_of(dice))
  }
  let known = runs.iter().any(run => run.pull_request is Some(_)) ||
    dice.roll(2) == 0
  let open_pull_requests = []
  let recent_merges = []
  if known {
    for _ in 0..<dice.roll(3) {
      open_pull_requests.push(@app.PullRequest::{
        number: @app.PullRequestNumber::PullRequestNumber(dice.roll(900) + 1),
        title: "Open \"\{dice.roll(10)}\"",
        draft: dice.roll(2) == 0,
        url: "https://github.com/o/r/pull/\{dice.roll(900) + 1}",
        head_branch: @app.LineName::LineName(dice.pick(branch_pool)),
      })
    }
    for _ in 0..<dice.roll(3) {
      recent_merges.push(@app.Merge::{
        number: @app.PullRequestNumber::PullRequestNumber(dice.roll(900) + 1),
        title: "Merge \{dice.roll(10)}",
        url: "https://github.com/o/r/pull/\{dice.roll(900) + 1}",
        merged_at: millis(now_value - dice.roll(24).to_int64() * 3600000L),
      })
    }
  }
  let parked = []
  for _ in 0..<dice.roll(4) {
    parked.push(parked_of(dice, known~))
  }
  Available(
    @app.RunsReport::RunsReport(
      base=@app.LineName::LineName(
        dice.pick(["origin/main", "origin/trunk", "main"]),
      ),
      base_updated_at=millis(now_value - dice.roll(10).to_int64() * day),
      base_time_source=if dice.roll(2) == 0 { Reflog } else { TipCommit },
      pull_requests=if known { Known(GhCli) } else { Unknown("gh is missing") },
      open_pull_requests=ReadOnlyArray::from_array(open_pull_requests),
      runs=ReadOnlyArray::from_array(runs),
      parked=ReadOnlyArray::from_array(parked),
      recent_merges=ReadOnlyArray::from_array(recent_merges),
    ),
  )
}

///|
/// A reply to `list_profiles`: from no profile to one profile of each source,
/// with a default that is one of them.
fn profiles_of(dice : Dice) -> @app.Profiles raise {
  let profiles = []
  if dice.roll(2) == 0 {
    let login = dice.pick(["octocat", "mona-lisa", "a"])
    profiles.push(
      @app.Profile::Profile(
        id=@app.ProfileId::of(GitHub, login),
        display_name=login,
        detail=None,
        source=GitHub,
      ),
    )
  }
  if dice.roll(2) == 0 {
    let email = dice.pick(["mona@example.com", "m\u{e9}@example.org"])
    profiles.push(
      @app.Profile::Profile(
        id=@app.ProfileId::of(Git, email),
        display_name=dice.pick(["Mona Lisa", "Zo\u{eb} \"Z\"", "\u{1F600}"]),
        detail=if dice.roll(3) == 0 { None } else { Some(email) },
        source=Git,
      ),
    )
  }
  if dice.roll(4) != 0 {
    let user = dice.pick(["mona", "Administrator", "user name"])
    profiles.push(
      @app.Profile::Profile(
        id=@app.ProfileId::of(Local, user),
        display_name=user,
        detail=None,
        source=Local,
      ),
    )
  }
  let default = if profiles.is_empty() {
    None
  } else {
    Some(profiles[dice.roll(profiles.length())].id)
  }
  @app.Profiles::Profiles(ReadOnlyArray::from_array(profiles), default~)
}
