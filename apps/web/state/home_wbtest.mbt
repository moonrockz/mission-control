// Whitebox tests for Home (spec `app/home`) and for the runs in the list column
// of Delivery (spec `app/workspace-shell`, "Delivery lists the runs").

///|
fn line(text : String) -> @app.LineName raise {
  @app.LineName(text)
}

///|
/// The time `minutes` after the Unix epoch.
fn minute(minutes : Int64) -> @app.UnixMillis raise {
  @app.UnixMillis(minutes * 60_000L)
}

///|
fn pull_request(
  number : Int32,
  branch : String,
  draft~ : Bool = false,
) -> @app.PullRequest raise {
  {
    number: @app.PullRequestNumber(number),
    title: "Pull request \{number}",
    draft,
    url: "https://github.com/moonrockz/mission-control/pull/\{number}",
    head_branch: line(branch),
  }
}

///|
/// A run on the branch `on`, or else on the branch `name`, with `lines`
/// requirement lines and `commits` commits after its last delivery commit.
fn branch_run(
  name : String,
  health : @app.RunHealth,
  lines~ : Int32 = 10,
  commits~ : Int32 = 1,
  last~ : Int64 = 0L,
  kind~ : @app.RunKind = Branch,
  pull_request~ : @app.PullRequest? = None,
  on~ : String? = None,
) -> @app.Run raise {
  @app.Run(
    name=@app.RunName(name),
    kind~,
    branch=Some(line(on.unwrap_or(name))),
    changes=[],
    size=Some(
      @app.RunSize(
        commits~,
        requirement_lines=lines,
        delivery_lines=0,
        commits_after_delivery=commits,
        requirement_lines_after_delivery=lines,
      ),
    ),
    last_commit_at=minute(last),
    pull_request~,
    health~,
  )
}

///|
/// A change on the base with no branch, with its tasks.
fn change_run(
  name : String,
  health : @app.RunHealth,
  ticked~ : Int32,
  total~ : Int32,
  last~ : Int64 = 0L,
) -> @app.Run raise {
  @app.Run(
    name=@app.RunName(name),
    kind=Change,
    branch=None,
    changes=[@app.ChangeTasks(@app.ChangeName(name), ticked~, total~)],
    size=None,
    last_commit_at=minute(last),
    pull_request=None,
    health~,
  )
}

///|
fn report(
  runs : Array[@app.Run],
  pull_requests~ : @app.PullRequestState = Known(GhCli),
  open~ : Array[@app.PullRequest] = [],
  merges~ : Array[@app.Merge] = [],
  parked~ : Array[@app.ParkedRun] = [],
  live_runs~ : @app.LiveRunsState = Known([]),
) -> @app.ProjectRuns raise {
  Available(
    @app.RunsReport(
      base=line("origin/main"),
      base_updated_at=minute(0L),
      base_time_source=Reflog,
      pull_requests~,
      open_pull_requests=ReadOnlyArray::from_array(open),
      runs=ReadOnlyArray::from_array(runs),
      parked=ReadOnlyArray::from_array(parked),
      live_runs~,
      recent_merges=ReadOnlyArray::from_array(merges),
    ),
  )
}

///|
/// Answers the waiting `list_tracked_runs` call of `project` with `runs`, at the time
/// `at` of the page.
fn TestView::answer_runs(
  self : TestView,
  project : @app.ProjectId,
  runs : @app.ProjectRuns,
  at~ : @app.UnixMillis,
) -> Unit raise {
  let request = project.to_json().stringify()
  let index = self.app.calls.search_by(call => {
    call.route == @app.wire_name("list_tracked_runs") && call.request == request
  })
  guard index is Some(index) else {
    fail("the view did not call list_tracked_runs for \{project}")
  }
  self.app.calls.remove(index) |> ignore
  let tracked : @app.TrackedRuns = match runs {
    Available(report) => Available(report)
    Unavailable(reason) => Unavailable(reason)
  }
  let (model, effects) = step(
    self.model,
    ActivityReply(self.model.run_epoch, TrackedListed(project, tracked)),
    now=Some(at),
  )
  self.model = model
  for effect in effects {
    match effect {
      Call(ImprovementCall(input)) => {
        assert_eq(input.project, project)
        assert_eq(input.operation, Overview)
        self.send(
          Improvements(
            Returned(
              input,
              Ok({
                project,
                request: input.request,
                operation: Overview,
                preview: None,
                feedback: [],
                rows: [],
              }),
            ),
          ),
        )
      }
      Call(call) => self.app.record_call(call, msg => self.send(msg))
      effect => self.page.push(effect)
    }
  }
}

///|
/// A connected view on its first page, Home, with the projects `research` and
/// `docs`.
fn home_view() -> TestView raise {
  let view = TestView(strip=Home)
  view.send(ConnectionChanged(Connected))
  view.reply("app_info", info())
  view.reply("list_projects", [
    project(1, "/code/research"),
    project(2, "/work/docs"),
  ])
  view.reply("get_ui_config", default_ui_config())
  view.reply("list_profiles", profiles())
  view.take_page() |> ignore
  view
}

///|
test "scenario First page: Home with no route" {
  let model = TestView(strip=Home).model
  assert_eq(model.strip, Home)
  assert_eq(model.route(), HomeRoute)
  // The browser gives the address with no route when the page starts.
  let (next, effects) = step(model, HashChanged(NoRoute))
  assert_eq(next.strip, Home)
  assert_eq(effects.length(), 0)
  let (next, _) = step(next, HashChanged(HomeRoute))
  assert_eq(next.strip, Home)
}

///|
test "scenario Open Home: one call for each project, and the time of the reply" {
  let view = home_view()
  assert_eq(view.waiting(), ["app:list_tracked_runs", "app:list_tracked_runs"])
  assert_eq(view.model.today().replied_at, None)
  assert_true(view.model.today().waiting)
  view.answer_runs(id(1), report([]), at=minute(600L))
  view.answer_runs(id(2), report([]), at=minute(601L))
  let today = view.model.today()
  assert_eq(today.replied_at, Some(minute(601L)))
  assert_false(today.waiting)
  assert_eq(clock_text(minute(601L), UtcOffset(120)), "12:01")
}

///|
test "scenario Open Home: a user selects Home in the strip" {
  let view = connected_view()
  assert_eq(view.waiting(), [])
  view.send(ActionChosen(SelectStripItem(Home)))
  assert_eq(view.waiting(), ["app:list_tracked_runs", "app:list_tracked_runs"])
}

///|
test "scenario Hidden Home: no call after Delivery is selected" {
  let view = home_view()
  view.answer_runs(id(1), report([]), at=minute(1L))
  view.answer_runs(id(2), report([]), at=minute(1L))
  view.send(ActionChosen(SelectStripItem(Delivery)))
  assert_false(view.model.home_visible())
  assert_eq(view.waiting(), ["app:list_workspaces", "app:list_workspaces"])
  view.app.calls.clear()
  // 60 seconds pass. The timer of Home does not exist, and a late tick asks
  // nothing.
  view.send(HomeRefreshDue)
  view.send(HomeRefreshDue)
  assert_eq(view.waiting(), [])
}

///|
test "a hidden page does not refresh Home, and the page in view again does" {
  let view = home_view()
  view.answer_runs(id(1), report([]), at=minute(1L))
  view.answer_runs(id(2), report([]), at=minute(1L))
  view.send(PageVisibilityChanged(PageHidden))
  assert_false(view.model.home_visible())
  view.send(HomeRefreshDue)
  assert_eq(view.waiting(), [])
  view.send(PageVisibilityChanged(PageVisible))
  assert_eq(view.waiting(), ["app:list_tracked_runs", "app:list_tracked_runs"])
}

///|
test "no second call while one waits, and the timer asks again after the reply" {
  let view = home_view()
  view.send(HomeRefreshDue)
  view.send(HomeRefreshDue)
  assert_eq(view.waiting(), ["app:list_tracked_runs", "app:list_tracked_runs"])
  view.answer_runs(id(1), report([]), at=minute(1L))
  view.send(HomeRefreshDue)
  // Only `research` has its reply, so only `research` gets a new call.
  assert_eq(view.waiting(), ["app:list_tracked_runs", "app:list_tracked_runs"])
  view.answer_runs(id(2), report([]), at=minute(1L))
  view.answer_runs(id(1), report([]), at=minute(2L))
  view.send(HomeRefreshDue)
  assert_eq(view.waiting(), ["app:list_tracked_runs", "app:list_tracked_runs"])
  // The last reply stays in view while a call waits.
  assert_eq(view.model.today().replied_at, Some(minute(2L)))
}

///|
test "a lost connection ends the wait, and the new connection asks again" {
  let view = home_view()
  view.send(ConnectionChanged(Reconnecting))
  view.app.calls.clear()
  assert_eq(view.model.runs_load(id(1)), None)
  view.send(ConnectionChanged(Connected))
  view.reply("app_info", info())
  view.reply("list_projects", [
    project(1, "/code/research"),
    project(2, "/work/docs"),
  ])
  let runs = view.waiting().filter(name => name == "app:list_tracked_runs")
  assert_eq(runs, ["app:list_tracked_runs", "app:list_tracked_runs"])
}

///|
test "a failed call shows the runs of the project as unavailable" {
  let view = home_view()
  view.refuse("list_tracked_runs", "unknown command list_tracked_runs")
  view.answer_runs(id(2), report([]), at=minute(1L))
  let today = view.model.today()
  assert_eq(today.unavailable.length(), 1)
  assert_eq(today.unavailable[0].1, "unknown command list_tracked_runs")
}

///|
test "scenario Two projects: the table has the runs of both, with project names" {
  let view = home_view()
  view.answer_runs(
    id(1),
    report([branch_run("feat/shell-home", OnPlan, last=5L)]),
    at=minute(10L),
  )
  view.answer_runs(
    id(2),
    report([branch_run("fix/ledger", OnPlan, last=7L)]),
    at=minute(10L),
  )
  let today = view.model.today()
  assert_true(today.names_projects)
  assert_eq(
    today.runs.map(item => (item.project.name, item.run.name.to_string())),
    [("docs", "fix/ledger"), ("research", "feat/shell-home")],
  )
}

///|
test "scenario Unavailable project: the other runs and a note" {
  let view = home_view()
  view.answer_runs(id(1), report([branch_run("a", OnPlan)]), at=minute(1L))
  view.answer_runs(id(2), Unavailable("not a Git repository"), at=minute(1L))
  let today = view.model.today()
  assert_eq(today.runs.length(), 1)
  assert_eq(today.unavailable.map(pair => (pair.0.name, pair.1)), [
    ("docs", "not a Git repository"),
  ])
}

///|
test "scenario Off plan count, and runs in flight count only branches" {
  let view = home_view()
  view.answer_runs(
    id(1),
    report([
      branch_run("a", OffPlan, lines=2400),
      branch_run("b", OffPlan, commits=7),
      branch_run("c", OnPlan),
      change_run("d", Idle, ticked=0, total=3),
    ]),
    at=minute(1L),
  )
  view.answer_runs(id(2), report([]), at=minute(1L))
  let today = view.model.today()
  assert_eq(today.off_plan, 2)
  assert_eq(today.runs_in_flight, 3)
}

///|
test "scenario No gh: open pull requests are unknown, with the reason" {
  let view = home_view()
  view.answer_runs(
    id(1),
    report([], open=[pull_request(121, "feat/a")]),
    at=minute(1L),
  )
  view.answer_runs(
    id(2),
    report([], pull_requests=Unknown("gh is not installed")),
    at=minute(1L),
  )
  let today = view.model.today()
  assert_eq(today.open_pull_requests, None)
  assert_eq(today.unknown_pull_requests.map(pair => (pair.0.name, pair.1)), [
    ("docs", "gh is not installed"),
  ])
}

///|
test "open pull requests count each project when the state is known" {
  let view = home_view()
  view.answer_runs(
    id(1),
    report([], open=[pull_request(121, "a"), pull_request(122, "b", draft=true)]),
    at=minute(1L),
  )
  view.answer_runs(
    id(2),
    report([], open=[pull_request(7, "c")]),
    at=minute(1L),
  )
  assert_eq(view.model.today().open_pull_requests, Some(3))
}

///|
test "scenario Order of rows: Off plan is first" {
  let view = home_view()
  view.answer_runs(
    id(1),
    report([branch_run("calm", OnPlan, last=50L)]),
    at=minute(60L),
  )
  view.answer_runs(
    id(2),
    report([branch_run("wild", OffPlan, lines=3000, last=1L)]),
    at=minute(60L),
  )
  let names = view.model.today().runs.map(item => item.run.name.to_string())
  assert_eq(names, ["wild", "calm"])
}

///|
test "scenario Size against the budget: 2,400 lines and 3 commits fill the bar" {
  let run = branch_run("big", OffPlan, lines=2400, commits=3)
  assert_eq(run_budget_used(run), 1.0)
  assert_true(run_over_budget(run))
  let half = branch_run("half", OnPlan, lines=1000, commits=1)
  assert_eq(run_budget_used(half), 0.5)
  assert_false(run_over_budget(half))
  // At the limit, the run is not above it: `Off plan` needs more.
  let edge = branch_run("edge", OnPlan, lines=2000, commits=5)
  assert_eq(run_budget_used(edge), 1.0)
  assert_false(run_over_budget(edge))
  assert_eq(count_text(2400, "line"), "2,400 lines")
  assert_eq(count_text(1, "commit"), "1 commit")
}

///|
test "scenario Pull request to review, of a branch that is not fetched, and Stuck change" {
  let view = home_view()
  view.answer_runs(
    id(1),
    report(
      [
        branch_run(
          "feat/a",
          OnPlan,
          pull_request=Some(pull_request(121, "feat/a")),
        ),
        change_run("add-factory-situation-ledger", Stuck, ticked=4, total=4),
        branch_run("wild", OffPlan, lines=3000),
      ],
      open=[
        pull_request(121, "feat/a"),
        pull_request(130, "not/fetched"),
        pull_request(131, "draft/work", draft=true),
      ],
    ),
    at=minute(1L),
  )
  view.answer_runs(id(2), report([]), at=minute(1L))
  let items = view.model.today().action_items.map(item => {
    match item {
      ConnectedWork(hw) => "work \{hw.item.id}"
      ReviewPullRequest(_, pr) => "review \{pr.number}"
      ArchiveRun(_, run) => "archive \{run.name}"
      TriggerDecision(_, _, row) => "decision " + row.rule.text
      ReplanRun(_, run) => "replan \{run.name}"
      RepairLedger(project, _) => "repair \{project.name}"
    }
  })
  assert_eq(items, [
    "review #121", "review #130", "archive add-factory-situation-ledger", "replan wild",
  ])
}

///|
test "scenario Merge and commit: the commit is above the merge" {
  let view = home_view()
  let merge : @app.Merge = {
    number: @app.PullRequestNumber(112),
    title: "Merged work",
    url: "https://github.com/moonrockz/mission-control/pull/112",
    merged_at: minute(10L * 60L + 16L),
  }
  view.answer_runs(
    id(1),
    report(
      [
        branch_run(
          "campaign/extensions-wave-a",
          OnPlan,
          kind=Campaign,
          last=11L * 60L + 58L,
        ),
      ],
      merges=[merge],
    ),
    at=minute(12L * 60L),
  )
  view.answer_runs(id(2), report([]), at=minute(12L * 60L))
  let recent = view.model.today().recent
  assert_eq(recent.length(), 2)
  assert_true(recent[0] is Committed(_, _))
  assert_true(recent[1] is Merged(_, _))
  assert_eq(clock_text(recent[0].at(), UtcOffset::utc()), "11:58")
  assert_eq(clock_text(recent[1].at(), UtcOffset::utc()), "10:16")
}

///|
test "Recent has the 10 newest events" {
  let view = home_view()
  let runs = Array::makei(12, i => {
    branch_run("run-\{i}", OnPlan, last=i.to_int64())
  })
  view.answer_runs(id(1), report(runs), at=minute(100L))
  view.answer_runs(id(2), report([]), at=minute(100L))
  let recent = view.model.today().recent
  assert_eq(recent.length(), recent_limit)
  assert_eq(recent[0].at(), minute(11L))
  assert_eq(recent[9].at(), minute(2L))
}

///|
test "times and ages in the text of Home" {
  assert_eq(age_text(minute(0L), minute(6L)), "6m")
  assert_eq(age_text(minute(0L), minute(180L)), "3h")
  assert_eq(age_text(minute(0L), minute(24L * 60L)), "1d")
  assert_eq(age_text(minute(10L), minute(5L)), "0m")
  assert_eq(clock_text(minute(30L), UtcOffset(-60)), "23:30")
  assert_eq(clock_text(minute(9L * 60L + 5L), UtcOffset::utc()), "09:05")
  assert_eq(UtcOffset(840).minutes, 840)
  assert_eq(UtcOffset(-840).minutes, -840)
  for minutes in [841, -841] {
    let parsed : Result[UtcOffset, UtcOffsetError] = Ok(UtcOffset(minutes)) catch {
      e => Err(e)
    }
    assert_eq(parsed, Err(OffsetOutOfRange(minutes)))
  }
  assert_eq(grouped(999), "999")
  assert_eq(grouped(1000), "1,000")
  assert_eq(grouped(1234567), "1,234,567")
}

///|
test "scenario Persona view: Today and My reviews are selectable, and Owner and Reviewer placeholders are absent" {
  assert_eq(HomeView::all().map(HomeView::label), [
    "Today", "My reviews", "Setup",
  ])
  assert_eq(HomeView::all().filter(HomeView::is_ready), [
    Today,
    MyReviews,
    Setup,
  ])
}

///|
/// A connected view with `research` open on two peer workspaces: `main` and
/// `feat/shell-home`.
fn delivery_view() -> TestView raise {
  let view = connected_view()
  let p1 = project(1, "/code/research")
  let w1 = sample_workspace(1, "research", "/code/research", branch="main")
  let w2 = sample_workspace(
    2,
    "shell-home",
    "/worktrees/shell-home",
    branch="feat/shell-home",
  )
  view.send(HashChanged(ProjectRoute(p1.id)))
  view.reply(
    "list_workspaces",
    @app.ProjectWorkspaces::Populated(
      @app.WorkspaceSet([w1, w2], default_id=w1.id),
    ),
  )
  view.app.calls.clear()
  view.take_page() |> ignore
  view
}

///|
test "Delivery asks for the runs of the open project when it opens, with no timer" {
  let view = delivery_view()
  view.send(ActionChosen(SetPerspective(Build)))
  assert_eq(view.waiting(), [
    "app:evaluate_workspace_sdlc", "app:list_tracked_runs",
  ])
  view.answer_runs(id(1), report([]), at=minute(1L))
  view.send(HomeRefreshDue)
  view.send(ActionChosen(SetPerspective(Review)))
  assert_eq(view.waiting(), [
    "app:evaluate_workspace_sdlc", "app:list_workspace_comments",
  ])
}

///|
test "scenario Run with a workspace: the workspace opens and Delivery stays" {
  let view = delivery_view()
  view.send(ActionChosen(SetPerspective(Build)))
  view.answer_runs(
    id(1),
    report([branch_run("feat/shell-home", OnPlan), branch_run("spike/x", Idle)]),
    at=minute(1L),
  )
  assert_eq(view.model.active_workspace_id(), Some(ws_id(1)))
  view.send(RunSelected(BranchRun(@app.LineName("feat/shell-home"))))
  assert_eq(view.model.active_workspace_id(), Some(ws_id(2)))
  assert_eq(view.model.strip, Delivery)
  assert_eq(view.model.perspective, Build)
  assert_eq(view.model.selected_run, None)
  assert_eq(
    view.model.marked_run(),
    Some(BranchRun(@app.LineName("feat/shell-home"))),
  )
}

///|
test "scenario Run without a workspace: the run is marked, and the workspace stays" {
  let view = delivery_view()
  view.send(ActionChosen(SetPerspective(Build)))
  view.answer_runs(
    id(1),
    report([branch_run("feat/shell-home", OnPlan), branch_run("spike/x", Idle)]),
    at=minute(1L),
  )
  view.take_page() |> ignore
  view.send(RunSelected(BranchRun(@app.LineName("spike/x"))))
  assert_eq(view.model.active_workspace_id(), Some(ws_id(1)))
  assert_eq(view.model.marked_run(), Some(BranchRun(@app.LineName("spike/x"))))
  guard view.model.selected_run_facts() is Some((run, _)) else {
    fail("no numbers of the selected run")
  }
  assert_eq(run.name.to_string(), "spike/x")
  assert_eq(view.take_page(), [])
  // A new open place clears the selection.
  view.send(
    ActionChosen(
      OpenWorkspace(
        project(1, "/code/research"),
        sample_workspace(
          2,
          "shell-home",
          "/worktrees/shell-home",
          branch="feat/shell-home",
        ),
      ),
    ),
  )
  assert_eq(view.model.selected_run, None)
}

///|
test "Show on Home opens Delivery on the run" {
  let view = delivery_view()
  view.send(ActionChosen(SelectStripItem(Home)))
  view.answer_runs(
    id(1),
    report([
      branch_run("feat/shell-home", OnPlan),
      branch_run("spike/x", OffPlan, lines=3000),
    ]),
    at=minute(1L),
  )
  view.answer_runs(id(2), report([]), at=minute(1L))
  view.send(RunShown(id(1), BranchRun(@app.LineName("spike/x"))))
  assert_eq(view.model.strip, Delivery)
  assert_eq(view.model.open_id(), Some(id(1)))
  assert_eq(view.model.marked_run(), Some(BranchRun(@app.LineName("spike/x"))))
  view.send(ActionChosen(SelectStripItem(Home)))
  view.send(RunShown(id(1), BranchRun(@app.LineName("feat/shell-home"))))
  assert_eq(view.model.strip, Delivery)
  assert_eq(view.model.active_workspace_id(), Some(ws_id(2)))
}

///|
test "Show on Home opens another project in Delivery" {
  let view = home_view()
  view.answer_runs(id(1), report([]), at=minute(1L))
  view.answer_runs(
    id(2),
    report([branch_run("fix/ledger", OffPlan, lines=3000)]),
    at=minute(1L),
  )
  view.send(RunShown(id(2), BranchRun(@app.LineName("fix/ledger"))))
  assert_eq(view.model.open_id(), Some(id(2)))
  assert_eq(view.model.strip, Delivery)
  assert_eq(
    view.model.marked_run(),
    Some(BranchRun(@app.LineName("fix/ledger"))),
  )
  assert_true(view.model.selected_run_facts() is Some(_))
}

///|
test "the selection of Show stays when the workspaces of the project load" {
  let view = home_view()
  view.answer_runs(id(1), report([]), at=minute(1L))
  view.answer_runs(
    id(2),
    report([branch_run("fix/ledger", OffPlan, lines=3000)]),
    at=minute(1L),
  )
  view.send(RunShown(id(2), BranchRun(@app.LineName("fix/ledger"))))
  let w1 = sample_workspace(1, "docs", "/work/docs", branch="main")
  view.reply(
    "list_workspaces",
    @app.ProjectWorkspaces::Populated(@app.WorkspaceSet([w1], default_id=w1.id)),
  )
  assert_eq(view.model.active_workspace_id(), Some(w1.id))
  assert_eq(
    view.model.marked_run(),
    Some(BranchRun(@app.LineName("fix/ledger"))),
  )
}

///|
/// The runs of the change `add-shell-strip-and-home` on two branches: the
/// branch `feat/shell-home` of a peer workspace, and `demo/shell-home`, which
/// has no workspace.
fn two_runs_of_one_change() -> @app.ProjectRuns raise {
  report([
    branch_run(
      "add-shell-strip-and-home",
      OnPlan,
      kind=Change,
      on=Some("feat/shell-home"),
    ),
    branch_run(
      "add-shell-strip-and-home",
      Idle,
      kind=Change,
      on=Some("demo/shell-home"),
    ),
  ])
}

///|
/// The runs of the open project that the list column of Delivery marks.
fn marked_branches(model : Model) -> Array[String] {
  guard model.open_report() is Some(report) else { [] }
  guard model.marked_run() is Some(key) else { [] }
  report.runs
  .iter()
  .filter(run => key.is_of(run))
  .map(run => run.branch.map(b => b.to_string()).unwrap_or("-"))
  .collect()
}

///|
test "two runs of one change: the selected run is the only marked run" {
  let view = delivery_view()
  view.send(ActionChosen(SetPerspective(Build)))
  view.answer_runs(id(1), two_runs_of_one_change(), at=minute(1L))
  view.send(RunSelected(BranchRun(line("demo/shell-home"))))
  assert_eq(view.model.active_workspace_id(), Some(ws_id(1)))
  assert_eq(marked_branches(view.model), ["demo/shell-home"])
  guard view.model.selected_run_facts() is Some((run, _)) else {
    fail("no numbers of the selected run")
  }
  assert_eq(run.branch, Some(line("demo/shell-home")))
  // The run of the open workspace is the only marked run.
  view.send(RunSelected(BranchRun(line("feat/shell-home"))))
  assert_eq(view.model.active_workspace_id(), Some(ws_id(2)))
  assert_eq(view.model.selected_run, None)
  assert_eq(marked_branches(view.model), ["feat/shell-home"])
}

///|
test "two runs of one change: Show on Home selects the run of its branch" {
  let view = delivery_view()
  view.send(ActionChosen(SelectStripItem(Home)))
  view.answer_runs(id(1), two_runs_of_one_change(), at=minute(1L))
  view.answer_runs(id(2), report([]), at=minute(1L))
  view.send(RunShown(id(1), BranchRun(line("demo/shell-home"))))
  assert_eq(view.model.strip, Delivery)
  assert_eq(marked_branches(view.model), ["demo/shell-home"])
}

///|
test "the identity of a run: its branch, or its change on the base" {
  let on_branch = branch_run("add-x", OnPlan, kind=Change, on=Some("feat/x"))
  let on_base = change_run("add-x", Stuck, ticked=1, total=1)
  assert_eq(RunKey::of_run(on_branch), BranchRun(line("feat/x")))
  assert_eq(RunKey::of_run(on_base), BaseRun(@app.ChangeName("add-x")))
  assert_true(RunKey::of_run(on_base).is_of(on_base))
  assert_false(RunKey::of_run(on_base).is_of(on_branch))
  assert_false(RunKey::of_run(on_branch).is_of(on_base))
}

///|
fn parked_branch(
  name : String,
  reason : @app.ParkedReason,
  last~ : Int64 = 0L,
) -> @app.ParkedRun raise {
  @app.ParkedRun(
    subject=Branch(line(name)),
    last_commit_at=minute(last),
    reason~,
  )
}

///|
test "scenario Parked runs do not count: runs in flight count only active runs" {
  let view = home_view()
  let parked = Array::makei(20, i => {
    parked_branch("old/\{i}", Merged(@app.PullRequestNumber(i + 1)))
  })
  view.answer_runs(
    id(1),
    report(
      [
        branch_run("a", OnPlan),
        branch_run("b", OffPlan, commits=7),
        branch_run("c", OnPlan),
      ],
      parked~,
    ),
    at=minute(1L),
  )
  view.answer_runs(id(2), report([]), at=minute(1L))
  let today = view.model.today()
  assert_eq(today.runs_in_flight, 3)
  assert_eq(today.off_plan, 1)
  assert_eq(today.parked.length(), 20)
  // `Action items` has the Off plan run and no parked run.
  assert_eq(today.action_items.length(), 1)
}

///|
test "the parked runs of two projects are in the order of ParkedRun::compare" {
  let view = home_view()
  view.answer_runs(
    id(1),
    report([], parked=[parked_branch("old/a", Idle, last=1L)]),
    at=minute(9L),
  )
  view.answer_runs(
    id(2),
    report([], parked=[parked_branch("old/b", Idle, last=5L)]),
    at=minute(9L),
  )
  let names = view.model.today().parked.map(item => {
    item.parked.name().to_string()
  })
  assert_eq(names.iter().collect(), ["old/b", "old/a"])
}

///|
test "scenario Closed by default and Kept choice: the folder state and its storage" {
  assert_eq(ParkedFolder::of_stored(""), FolderClosed)
  assert_eq(ParkedFolder::of_stored("closed"), FolderClosed)
  assert_eq(ParkedFolder::of_stored("open"), FolderOpen)
  assert_eq(ParkedFolder::of_stored(FolderOpen.stored()), FolderOpen)
  let view = home_view()
  assert_eq(view.model.parked_folder, FolderClosed)
  let (opened, effects) = step(view.model, SetParkedFolder(FolderOpen))
  assert_eq(opened.parked_folder, FolderOpen)
  assert_eq(effects.iter().collect(), [StoreParkedFolder(FolderOpen)])
  // The same state again changes nothing and keeps nothing.
  let (again, none) = step(opened, SetParkedFolder(FolderOpen))
  assert_eq(again.parked_folder, FolderOpen)
  assert_true(none.is_empty())
  let (closed, effects) = step(opened, SetParkedFolder(FolderOpen.other()))
  assert_eq(closed.parked_folder, FolderClosed)
  assert_eq(effects.iter().collect(), [StoreParkedFolder(FolderClosed)])
}

///|
test "a page that the browser kept open starts with the folder open" {
  let model = Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    window=Wide,
    parked_folder=ParkedFolder::of_stored("open"),
  )
  assert_eq(model.parked_folder, FolderOpen)
}

///|
test "the text of a parked run" {
  assert_eq(
    parked_reason_text(Merged(@app.PullRequestNumber(96))),
    "merged #96",
  )
  assert_eq(parked_reason_text(Idle), "idle")
  assert_eq(parked_folder_label(24), "Parked (24)")
  let change = @app.ParkedRun(
    subject=BaseChange(@app.ChangeName("add-x")),
    last_commit_at=minute(0L),
    reason=Idle,
  )
  assert_eq(parked_place_text(change), "Change on the base")
}

///|
test "no registrations skip activity, discovery is one-shot and a late reply is discarded" {
  let view = TestView(strip=Home)
  let project = {
    ..git_project(1, "/code/payments"),
    registration: Some({ count: 0, pending: false, revision: "first", }),
  }
  view.send(ConnectionChanged(Connected))
  view.send(ProjectsListed([project]))
  assert_false(view.waiting().contains("app:list_tracked_runs"))
  view.app.calls.clear()
  view.send(DiscoverActivity(project.id))
  let epoch = view.model.run_epoch
  view.send(HomeRefreshDue)
  assert_eq(view.waiting(), ["app:list_runs"])
  view.send(ReturnToTracked)
  view.send(ActivityReply(epoch, RunsListed(project.id, Unavailable("stale"))))
  assert_true(view.model.today().unavailable.is_empty())
  assert_eq(view.model.discovery, None)
}

///|
test "Delivery discards activity after a peer leaves the registration set" {
  let view = delivery_view()
  view.send(ActionChosen(SetPerspective(Build)))
  let epoch = view.model.run_epoch
  let main = sample_workspace(1, "research", "/code/research", branch="main")
  view.app.calls.clear()
  view.send(
    WorkspacesChanged({
      project: id(1),
      workspaces: Populated(@app.WorkspaceSet([main], default_id=main.id)),
    }),
  )
  assert_true(view.waiting().contains("app:list_tracked_runs"))
  view.send(ActivityReply(epoch, TrackedListed(id(1), Unavailable("obsolete"))))
  assert_true(view.model.open_runs() is Some(Waiting(None)))
}

///|
test "Today filters before counting, keeps the tracked scope through discovery and forgets a removed project" {
  let view = home_view()
  view.answer_runs(
    id(1),
    report([branch_run("first", OffPlan, lines=2400)]),
    at=minute(20L),
  )
  view.answer_runs(
    id(2),
    report([branch_run("second", OnPlan)]),
    at=minute(10L),
  )
  view.send(TodayProjectChosen(Some(id(2))))
  let scoped = view.model.today()
  assert_eq(scoped.runs_in_flight, 1)
  assert_eq(scoped.off_plan, 0)
  assert_eq(scoped.recent.length(), 1)
  assert_eq(scoped.replied_at, Some(minute(10L)))
  assert_eq(scoped.bases.length(), 1)
  assert_eq(scoped.selected_action, None)
  view.send(DiscoverActivity(id(2)))
  let epoch = view.model.run_epoch
  for tab in [HomeSubTabMoved(MyReviews), ActionChosen(SetHomeView(MyReviews))] {
    let (reviews, _) = step(view.model, tab)
    assert_true(reviews.discovery is None)
    assert_true(reviews.run_epoch > epoch)
    assert_eq(reviews.today_project, Some(id(2)))
    let (back, _) = step(reviews, HomeSubTabMoved(Today))
    let (late, _) = step(
      back,
      ActivityReply(epoch, RunsListed(id(2), Unavailable("stale"))),
    )
    assert_eq(late.today().unavailable.length(), 0)
  }
  view.send(ReturnToTracked)
  assert_eq(view.model.today_project, Some(id(2)))
  view.send(TodayProjectChosen(None))
  view.send(DiscoverActivity(id(2)))
  view.send(ReturnToTracked)
  assert_eq(view.model.today_project, None)
  view.send(TodayProjectChosen(Some(id(2))))
  view.send(DiscoverActivity(id(2)))
  view.send(ProjectsListed([project(1, "/code/research")]))
  assert_eq(view.model.discovery, None)
  assert_eq(view.model.today_project, None)
}
