// Tests of the tasks, the kind, the name and the health of a run: one test for
// each scenario of the spec `app/runs`, from "Tasks of a run" to "Idle
// health", and the boundaries of each threshold.

///|
fn change(name : String) -> @app.ChangeName raise {
  @app.ChangeName::ChangeName(name)
}

///|
fn branch(name : String) -> @app.LineName raise {
  @app.LineName::LineName(name)
}

///|
fn millis(value : Int64) -> @app.UnixMillis raise {
  @app.UnixMillis::UnixMillis(value)
}

///|
let day : Int64 = 24L * 60L * 60L * 1000L

///|
/// The time of the request in the tests.
let now_value : Int64 = 1796839893000L

///|
fn now() -> @app.UnixMillis raise {
  millis(now_value)
}

///|
/// A size with these counts after the last delivery commit, and one delivery
/// commit before them.
fn size_after(commits : Int32, lines : Int32) -> @app.RunSize raise {
  @app.RunSize::RunSize(
    commits=commits + 1,
    requirement_lines=lines,
    delivery_lines=10,
    commits_after_delivery=commits,
    requirement_lines_after_delivery=lines,
  )
}

///|
fn tasks(
  name : String,
  ticked : Int32,
  total : Int32,
) -> @app.ChangeTasks raise {
  @app.ChangeTasks::ChangeTasks(change(name), ticked~, total~)
}

///|
/// The facts of a branch run with a commit of today, the pull request state
/// `Known` and no open pull request.
fn branch_facts(size : @app.RunSize) -> @runs.RunFacts raise {
  {
    size: Some(size),
    tasks: [],
    base_changes: [],
    pull_requests: Known(GhCli),
    pull_request: None,
    last_commit_at: millis(now_value - 1000L),
  }
}

///|
/// The facts of a change with no branch, on the base, with a commit of today.
fn base_facts(
  name : String,
  ticked : Int32,
  total : Int32,
) -> @runs.RunFacts raise {
  {
    size: None,
    tasks: [tasks(name, ticked, total)],
    base_changes: [change(name)],
    pull_requests: Known(GhCli),
    pull_request: None,
    last_commit_at: millis(now_value - 1000L),
  }
}

///|
test "tasks: no tasks file" {
  let counted = @runs.count_tasks(change("add-x"), None)
  assert_eq((counted.ticked, counted.total), (0, 0))
  assert_eq(counted.change, change("add-x"))
}

///|
test "tasks: tasks at the tip" {
  let text = StringBuilder()
  text.write_string("# Tasks\n\n## 1. Group\n\n")
  for _ in 0..<2 {
    text.write_string("- [x] 1.1 Done\n")
  }
  for _ in 0..<35 {
    text.write_string("- [ ] 1.2 Open\n")
  }
  let counted = @runs.count_tasks(change("add-x"), Some(text.to_string()))
  assert_eq((counted.ticked, counted.total), (2, 37))
}

///|
test "tasks: convergence change with ticked tasks" {
  let text =
    #|# Tasks
    #|
    #|- [x] 1.1 One
    #|- [x] 1.2 Two
    #|- [X] 1.3 Three
    #|- [ ] 2.1 Four
    #|- [ ] 2.2 Five
    #|- [ ] 2.3 Six
    #|- [ ] 2.4 Seven
    #|- [ ] 2.5 Eight
    #|- [ ] 2.6 Nine
    #|  - [ ] 2.7 Ten
    #|- [ ] 2.8 Eleven
    #|- [ ] 2.9 Twelve
    #|- [y] not a task
    #|-[x] not a task
  let counted = @runs.count_tasks(change("add-widget"), Some(text))
  assert_eq((counted.ticked, counted.total), (3, 12))
  let crlf = @runs.count_tasks(change("a"), Some("- [x] a\r\n- [ ] b\r\n"))
  assert_eq((crlf.ticked, crlf.total), (1, 2))
  assert_eq(
    @runs.tasks_path(change("add-widget")),
    "openspec/changes/add-widget/tasks.md",
  )
}

///|
test "kind: campaign by its changes" {
  let subject = @runs.Subject::OnBranch(branch("feat/extensions"), [
    change("add-a"),
    change("add-b"),
    change("add-c"),
  ])
  assert_eq(subject.kind(), Campaign)
  assert_eq(subject.changes().map(c => c.to_string()), [
    "add-a", "add-b", "add-c",
  ])
  assert_eq(subject.name().to_string(), "feat/extensions")
}

///|
test "kind: spike before campaign" {
  let subject = @runs.Subject::OnBranch(branch("spike/shell"), [
    change("add-a"),
    change("add-b"),
  ])
  assert_eq(subject.kind(), Spike)
  assert_eq(subject.name().to_string(), "spike/shell")
}

///|
test "kind: branch in no flow" {
  let subject = @runs.Subject::OnBranch(branch("ci/windows-unzip"), [])
  assert_eq(subject.kind(), Branch)
  assert_eq(subject.name().to_string(), "ci/windows-unzip")
}

///|
test "kind and name: the first rule that applies" {
  let campaign = @runs.Subject::OnBranch(branch("campaign/wave-a"), [])
  assert_eq(campaign.kind(), Campaign)
  assert_eq(campaign.name().to_string(), "wave-a")
  let bare = @runs.Subject::OnBranch(branch("campaign/"), [change("add-a")])
  assert_eq(bare.kind(), Campaign)
  assert_eq(bare.name().to_string(), "campaign/")
  let one = @runs.Subject::OnBranch(branch("feat/structure"), [
    change("add-structure"),
  ])
  assert_eq(one.kind(), Change)
  assert_eq(one.name().to_string(), "add-structure")
  let base = @runs.Subject::OnBase(change("add-docx-format-adapter"))
  assert_eq(base.kind(), Change)
  assert_eq(base.name().to_string(), "add-docx-format-adapter")
  assert_eq(base.branch(), None)
  let spike = @runs.Subject::OnBranch(branch("spike/one"), [change("add-a")])
  assert_eq(spike.kind(), Spike)
  assert_eq(spike.name().to_string(), "spike/one")
}

///|
test "kind: a subject from commits names the changes of the commits" {
  let commits = @runs.parse_log(
    "\{@runs.commit_marker}\{rev(2)} 2\n\n1\t0\topenspec/changes/add-b/a.md\n1\t0\topenspec/changes/archive/2026-01-01-add-c/a.md\n\{@runs.commit_marker}\{rev(1)} 1\n\n1\t0\topenspec/changes/add-a/a.md\n",
  )
  let subject = @runs.Subject::of_branch(branch("feat/x"), commits[:])
  assert_eq(subject.kind(), Campaign)
  assert_eq(subject.changes().map(c => c.to_string()), ["add-a", "add-b"])
}

///|
test "idle time: the last commit of a branch" {
  // 2026-12-08 10:00 UTC.
  let commits = @runs.parse_log(
    "\{@runs.commit_marker}\{rev(2)} 1796724000\n\n1\t0\ta.mbt\n\{@runs.commit_marker}\{rev(1)} 1796700000\n\n1\t0\ta.mbt\n",
  )
  assert_eq(commits[0].committed_at, millis(1796724000000L))
}

///|
test "health: off plan before drifting" {
  let facts = branch_facts(size_after(7, 0))
  assert_true(facts.is_drifting())
  assert_eq(facts.health(now=now()), OffPlan)
}

///|
test "health: over the line budget" {
  assert_eq(branch_facts(size_after(1, 2400)).health(now=now()), OffPlan)
}

///|
test "health: the off plan thresholds" {
  assert_eq(@app.off_plan_commits, 5)
  assert_eq(@app.off_plan_requirement_lines, 2000)
  let with_pull_request = (facts : @runs.RunFacts) => {
    ..facts,
    pull_requests: Unknown("no gh"),
  }
  assert_eq(
    with_pull_request(branch_facts(size_after(5, 0))).health(now=now()),
    OnPlan,
  )
  assert_eq(
    with_pull_request(branch_facts(size_after(6, 0))).health(now=now()),
    OffPlan,
  )
  assert_eq(
    with_pull_request(branch_facts(size_after(1, 2000))).health(now=now()),
    OnPlan,
  )
  assert_eq(
    with_pull_request(branch_facts(size_after(1, 2001))).health(now=now()),
    OffPlan,
  )
}

///|
test "health: no tasks is not stuck" {
  let facts = base_facts("add-x", 0, 0)
  assert_false(facts.is_stuck())
  assert_true(facts.health(now=now()) != Stuck)
}

///|
test "health: done and not archived" {
  assert_eq(base_facts("add-x", 13, 13).health(now=now()), Stuck)
  let archived = { ..base_facts("add-x", 13, 13), base_changes: [], }
  assert_false(archived.is_stuck())
  assert_false(base_facts("add-x", 12, 13).is_stuck())
}

///|
test "health: requirements grow with no pull request" {
  assert_eq(branch_facts(size_after(4, 500)).health(now=now()), Drifting)
}

///|
test "health: unknown pull requests" {
  let facts = {
    ..branch_facts(size_after(4, 500)),
    pull_requests: Unknown("gh is missing"),
  }
  assert_false(facts.is_drifting())
  assert_eq(facts.health(now=now()), OnPlan)
}

///|
test "health: the drifting thresholds" {
  assert_eq(@app.drifting_commits, 3)
  assert_eq(@app.drifting_requirement_lines, 1000)
  assert_eq(branch_facts(size_after(2, 999)).health(now=now()), OnPlan)
  assert_eq(branch_facts(size_after(3, 0)).health(now=now()), Drifting)
  assert_eq(branch_facts(size_after(1, 1000)).health(now=now()), Drifting)
  let pull_request : @app.PullRequest = {
    number: @app.PullRequestNumber::PullRequestNumber(121),
    title: "Release",
    draft: false,
    url: "https://example.com/pull/121",
    head_branch: branch("release/v0.13.0"),
  }
  let open = {
    ..branch_facts(size_after(4, 500)),
    pull_request: Some(pull_request),
  }
  assert_eq(open.health(now=now()), OnPlan)
}

///|
test "health: not started" {
  assert_eq(base_facts("add-x", 0, 15).health(now=now()), Idle)
  // A change with a ticked task and a commit of today is on plan.
  assert_eq(base_facts("add-x", 1, 15).health(now=now()), OnPlan)
}

///|
test "health: old branch" {
  let facts = {
    ..branch_facts(size_after(1, 10)),
    last_commit_at: millis(now_value - 5L * day),
  }
  assert_eq(facts.health(now=now()), Idle)
}

///|
test "health: the idle threshold" {
  assert_eq(@app.idle_after_millis, 3L * day)
  let at = (age : Int64) => {
    ..branch_facts(size_after(1, 10)),
    last_commit_at: millis(now_value - age),
  }
  assert_eq(at(3L * day).health(now=now()), OnPlan)
  assert_eq(at(3L * day + 1L).health(now=now()), Idle)
}

///|
test "a run from its subject and its facts" {
  let subject = @runs.Subject::OnBase(change("add-x"))
  let run = subject.run(base_facts("add-x", 13, 13), now=now())
  assert_eq(run.name.to_string(), "add-x")
  assert_eq(run.kind, Change)
  assert_eq(run.branch, None)
  assert_eq(run.health, Stuck)
  // A branch run needs a size.
  let no_size = @runs.Subject::OnBranch(branch("feat/x"), [])
  let facts = base_facts("add-x", 0, 1)
  let at = now()
  let refused = try no_size.run(facts, now=at) catch {
    InvalidRun(rule~, ..) => Some(rule)
  } noraise {
    _ => None
  }
  assert_eq(refused, Some(BranchWithoutSize))
}

// Parked runs (spec "Parked by a merge" and "Parked by idle time").

///|
fn branch_prs(
  state : @app.PullRequestState,
  open : String?,
  merged : Int32?,
) -> @runs.BranchPullRequests raise {
  let open = match open {
    Some(head) =>
      Some(@app.PullRequest::{
        number: @app.PullRequestNumber::PullRequestNumber(130),
        title: "Again",
        draft: false,
        url: "u",
        head_branch: branch(head),
      })
    None => None
  }
  let merged = match merged {
    Some(n) => Some(@app.PullRequestNumber::PullRequestNumber(n))
    None => None
  }
  { state, open, merged, }
}

///|
fn parked_at_age(
  pull_requests : @runs.BranchPullRequests,
  age : Int64,
) -> @app.ParkedReason? raise {
  @runs.parked_reason_of_branch(
    pull_requests,
    last_commit_at=millis(now_value - age),
    now=now(),
  )
}

///|
test "Parked runs: squash-merged branch" {
  let reason = parked_at_age(branch_prs(Known(GhCli), None, Some(96)), day)
  assert_eq(reason, Some(Merged(@app.PullRequestNumber::PullRequestNumber(96))))
}

///|
test "Parked by a merge: branch with a new pull request" {
  let reason = parked_at_age(
    branch_prs(Known(GhCli), Some("feat/again"), Some(90)),
    day,
  )
  assert_eq(reason, None)
}

///|
test "Parked by a merge: merge from a fork" {
  // The server gives no merged number for a pull request from a fork.
  assert_eq(parked_at_age(branch_prs(Known(GhCli), None, None), day), None)
}

///|
test "Parked by a merge: merged before idle" {
  let reason = parked_at_age(
    branch_prs(Known(GhCli), None, Some(96)),
    10L * day,
  )
  assert_eq(reason, Some(Merged(@app.PullRequestNumber::PullRequestNumber(96))))
}

///|
test "Parked by idle time: old branch" {
  assert_eq(
    parked_at_age(branch_prs(Known(GhCli), None, None), 5L * day),
    Some(Idle),
  )
  // The limit is more than 3 days, not 3 days.
  assert_eq(parked_at_age(branch_prs(Known(GhCli), None, None), 3L * day), None)
  assert_eq(
    parked_at_age(branch_prs(Known(GhCli), Some("feat/a"), None), 5L * day),
    Some(Idle),
  )
}

///|
test "Parked by idle time: unknown pull requests and a new branch" {
  let unknown : @app.PullRequestState = Unknown("gh is missing")
  assert_eq(parked_at_age(branch_prs(unknown, None, None), day), None)
  // A merged number with the state Unknown does not park the branch.
  assert_eq(parked_at_age(branch_prs(unknown, None, Some(96)), day), None)
  assert_eq(
    parked_at_age(branch_prs(unknown, None, None), 5L * day),
    Some(Idle),
  )
}

///|
test "Parked by idle time: idle change on the base" {
  let c = change("add-docx-format-adapter")
  let idle = @app.Run::Run(
    name=@app.RunName::of_change(c),
    kind=Change,
    branch=None,
    changes=[@app.ChangeTasks::ChangeTasks(c, ticked=0, total=15)],
    size=None,
    last_commit_at=millis(now_value - day),
    pull_request=None,
    health=Idle,
  )
  let parked = @runs.parked_of_base_change(idle)
  assert_eq(
    parked,
    Some(
      @app.ParkedRun::ParkedRun(
        subject=BaseChange(c),
        last_commit_at=millis(now_value - day),
        reason=Idle,
      ),
    ),
  )
  let stuck = @app.Run::Run(
    name=@app.RunName::of_change(c),
    kind=Change,
    branch=None,
    changes=[@app.ChangeTasks::ChangeTasks(c, ticked=15, total=15)],
    size=None,
    last_commit_at=millis(now_value - day),
    pull_request=None,
    health=Stuck,
  )
  assert_eq(@runs.parked_of_base_change(stuck), None)
}
