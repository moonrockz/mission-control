// View tests for the Today view, one or more for each scenario of the spec
// `app/home`.

///|
fn project_of(value : Int32, name : String) -> @app.Project raise {
  let suffix = value.to_string().pad_start(8, '0')
  {
    id: @app.ProjectId("urn:mc:proj:p-\{suffix}"),
    path: "/code/\{name}",
    name,
    demo: false,
    registration: None,
    parent: None,
    title: @app.ProjectTitle(name),
    caption: None,
    backend: @app.BackendId::git(),
    folder: Present,
    added: @app.UnixMillis(1L),
    opened: None,
  }
}

///|
/// The time `minutes` after the Unix epoch.
fn minute(minutes : Int64) -> @app.UnixMillis raise {
  @app.UnixMillis(minutes * 60_000L)
}

///|
fn pr(
  number : Int32,
  branch : String,
  draft~ : Bool = false,
) -> @app.PullRequest raise {
  {
    number: @app.PullRequestNumber(number),
    title: "Title of \{number}",
    draft,
    url: "https://github.com/moonrockz/mission-control/pull/\{number}",
    head_branch: @app.LineName(branch),
  }
}

///|
fn run_on(
  name : String,
  health : @app.RunHealth,
  lines~ : Int32 = 10,
  commits~ : Int32 = 1,
  last~ : Int64 = 0L,
) -> @app.Run raise {
  @app.Run(
    name=@app.RunName(name),
    kind=Branch,
    branch=Some(@app.LineName(name)),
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
    pull_request=None,
    health~,
  )
}

///|
fn available(
  runs : Array[@app.Run],
  pull_requests~ : @app.PullRequestState = Known(GhCli),
  open~ : Array[@app.PullRequest] = [],
  merges~ : Array[@app.Merge] = [],
  parked~ : Array[@app.ParkedRun] = [],
) -> @app.ProjectRuns raise {
  Available(
    @app.RunsReport(
      base=@app.LineName("origin/main"),
      base_updated_at=minute(0L),
      base_time_source=Reflog,
      pull_requests~,
      open_pull_requests=ReadOnlyArray::from_array(open),
      runs=ReadOnlyArray::from_array(runs),
      parked=ReadOnlyArray::from_array(parked),
      recent_merges=ReadOnlyArray::from_array(merges),
    ),
  )
}

///|
/// A connected model on Home with the projects and the replies of their runs,
/// which came at `at`.
fn home_with(
  replies : Array[(@app.Project, @app.ProjectRuns)],
  at~ : @app.UnixMillis,
) -> Model {
  let model = @state.Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    window=Wide,
  )
  let steps : Array[Msg] = [
    ConnectionChanged(Connected),
    ProjectsListed(ReadOnlyArray::from_array(replies.map(pair => pair.0))),
  ]
  for pair in replies {
    steps.push(RunsListed(pair.0.id, pair.1))
  }
  let mut cur = model
  for msg in steps {
    cur = @state.step(cur, msg, now=Some(at)).0
  }
  cur
}

///|
fn render(model : Model) -> String {
  today_view(model, @cmd.Emit(_ => @cmd.none)).render_to_string()
}

///|
/// The text of the page with no tags.
fn text_of(html : String) -> String {
  let out = StringBuilder()
  let mut in_tag = false
  for ch in html {
    match ch {
      '<' => in_tag = true
      '>' => in_tag = false
      _ => if !in_tag { out.write_char(ch) }
    }
  }
  out.to_string()
}

///|
fn mission_control() -> @app.Project raise {
  project_of(1, "mission-control")
}

///|
fn payments() -> @app.Project raise {
  project_of(2, "payments")
}

///|
test "scenario First page: Today displays the current perspective and question" {
  let html = render(
    home_with([(mission_control(), available([]))], at=minute(1L)),
  )
  assert_true(html.contains("Home scope"))
  assert_true(html.contains("Entire suite"))
  assert_true(
    text_of(html).contains(
      "EngineerWhat should I work on, and what can I reuse?",
    ),
  )
  // The tab has the name of the view, so nothing else repeats it.
  assert_eq(html.split(">Today<").count() - 1, 1)
  assert_true(html.contains("<h1"))
}

///|
test "scenario Two projects: the table names the project of each run" {
  let html = render(
    home_with(
      [
        (
          mission_control(),
          available([run_on("feat/shell-home", OnPlan, last=2L)]),
        ),
        (payments(), available([run_on("fix/refunds", OnPlan, last=1L)])),
      ],
      at=minute(10L),
    ),
  )
  let text = text_of(html)
  assert_true(text.contains("mission-controlfeat/shell-home"))
  assert_true(text.contains("paymentsfix/refunds"))
}

///|
test "one project: the table does not name the project" {
  let html = render(
    home_with(
      [(mission_control(), available([run_on("feat/shell-home", OnPlan)]))],
      at=minute(10L),
    ),
  )
  assert_false(html.contains("mc-today-project"))
}

///|
test "scenario Unavailable project: the other runs and a note with the reason" {
  let html = render(
    home_with(
      [
        (mission_control(), available([run_on("feat/shell-home", OnPlan)])),
        (payments(), Unavailable("the folder is not a Git repository")),
      ],
      at=minute(10L),
    ),
  )
  let text = text_of(html)
  assert_true(text.contains("feat/shell-home"))
  assert_true(
    text.contains(
      "payments: the runs are unavailable. the folder is not a Git repository",
    ),
  )
}

///|
test "scenario Open Home: the time of the reply and the age of the base" {
  let model = home_with(
    [(mission_control(), available([]))],
    at=minute(12L * 60L + 10L),
  )
  let panel = activity_panel(model, @cmd.Emit(_ => @cmd.none))
  let text = text_of(panel.content[0].render_to_string())
  assert_false(render(model).contains("As of 12:10"))
  assert_true(text.contains("As of 12:10"))
  assert_true(text.contains("origin/main updated 12h ago"))
}

///|
test "scenario Off plan count: 2 with the alert color" {
  let html = render(
    home_with(
      [
        (
          mission_control(),
          available([
            run_on("a", OffPlan, lines=2400),
            run_on("b", OffPlan, commits=7),
            run_on("c", OnPlan),
          ]),
        ),
      ],
      at=minute(10L),
    ),
  )
  let counters = html
    .split("<div class=\"mc-today-counter")
    .map(part => part.to_owned())
    .to_array()
  let off_plan = counters.filter(part => part.contains("off plan</span>"))
  assert_eq(off_plan.length(), 1)
  assert_true(off_plan[0].contains(">2<"))
  assert_true(html.contains("mc-today-counter mc-today-counter-alert"))
}

///|
test "no run off plan: the card has no alert color" {
  let html = render(
    home_with(
      [(mission_control(), available([run_on("c", OnPlan)]))],
      at=minute(1L),
    ),
  )
  assert_false(html.contains("mc-today-counter-alert"))
}

///|
test "scenario No gh: open pull requests show a dash and a note" {
  let html = render(
    home_with(
      [
        (
          mission_control(),
          available([], pull_requests=Unknown("gh: command not found")),
        ),
      ],
      at=minute(1L),
    ),
  )
  let text = text_of(html)
  assert_true(text.contains("—open pull requests"))
  assert_true(text.contains("Open pull requests unavailable."))
  assert_true(text.contains("gh: command not found"))
}

///|
test "scenario Order of rows: the Off plan row is first" {
  let html = render(
    home_with(
      [
        (
          mission_control(),
          available([
            run_on("calm", OnPlan, last=9L),
            run_on("wild", OffPlan, lines=3000),
          ]),
        ),
      ],
      at=minute(10L),
    ),
  )
  guard html.find(">wild") is Some(wild) else { fail("no row wild") }
  guard html.find(">calm") is Some(calm) else { fail("no row calm") }
  assert_true(wild < calm)
}

///|
test "scenario Size against the budget: both numbers and a full alert bar" {
  let html = render(
    home_with(
      [
        (
          mission_control(),
          available([run_on("big", OffPlan, lines=2400, commits=3)]),
        ),
      ],
      at=minute(10L),
    ),
  )
  assert_true(text_of(html).contains("2,400 lines, 3 commits"))
  assert_true(html.contains("mc-budget-bar mc-budget-over"))
  assert_true(html.contains("width:100%"))
  assert_true(html.contains("aria-valuenow=\"100\""))
}

///|
test "scenario Health has text: each row names its health next to its color" {
  let html = render(
    home_with(
      [
        (
          mission_control(),
          available([run_on("a", OffPlan, lines=3000), run_on("b", Idle)]),
        ),
      ],
      at=minute(10L),
    ),
  )
  for health in ["Off plan", "Idle"] {
    let badges = html
      .split("class=\"mc-health ")
      .map(part => part.to_owned())
      .to_array()
    let named = badges.filter(part => {
      part.contains("mc-health-dot") && text_of("<x " + part).has_prefix(health)
    })
    assert_true(named.length() >= 1)
  }
}

///|
test "scenario Pull request to review, and of a branch that is not fetched" {
  let html = render(
    home_with(
      [
        (
          mission_control(),
          available([], open=[
            pr(121, "feat/a"),
            pr(130, "not/fetched"),
            pr(131, "w", draft=true),
          ]),
        ),
      ],
      at=minute(10L),
    ),
  )
  let text = text_of(html)
  assert_true(text.contains("GitHub · #121"))
  assert_true(text.contains("GitHub · #130"))
  assert_false(text.contains("GitHub · #131"))
  assert_true(
    html.contains(
      "href=\"https://github.com/moonrockz/mission-control/pull/121\"",
    ),
  )
  assert_true(html.contains("Open pull request · #121"))
}

///|
test "scenario Stuck change: done and not archived, with Show" {
  let stuck = @app.Run(
    name=@app.RunName("add-factory-situation-ledger"),
    kind=Change,
    branch=None,
    changes=[
      @app.ChangeTasks(
        @app.ChangeName("add-factory-situation-ledger"),
        ticked=9,
        total=9,
      ),
    ],
    size=None,
    last_commit_at=minute(1L),
    pull_request=None,
    health=Stuck,
  )
  let html = render(
    home_with([(mission_control(), available([stuck]))], at=minute(10L)),
  )
  let text = text_of(html)
  assert_true(
    text.contains(
      "add-factory-situation-ledgerEach task is done, and the change is not archived.Show in Delivery",
    ),
  )
  assert_true(text.contains("9 of 9 tasks"))
}

///|
test "the column of the tasks has the header Tasks" {
  let html = render(
    home_with(
      [(mission_control(), available([run_on("feat/x", OnPlan)]))],
      at=minute(10L),
    ),
  )
  assert_true(html.contains("<th scope=\"col\">Tasks</th>"))
  assert_false(html.contains(">Where<"))
}

///|
test "two runs of one change: each Show names its branch and sends its run" {
  let on_branch = (branch : String) => {
    @app.Run(
      name=@app.RunName("add-shell-strip-and-home"),
      kind=Change,
      branch=Some(@app.LineName(branch)),
      changes=[],
      size=Some(
        @app.RunSize(
          commits=9,
          requirement_lines=3000,
          delivery_lines=0,
          commits_after_delivery=9,
          requirement_lines_after_delivery=3000,
        ),
      ),
      last_commit_at=minute(1L),
      pull_request=None,
      health=OffPlan,
    )
  }
  let model = home_with(
    [
      (
        mission_control(),
        available([on_branch("feat/shell-home"), on_branch("demo/shell-home")]),
      ),
    ],
    at=minute(10L),
  )
  for item in model.today().action_items {
    guard item is ReplanRun(_, run) else { fail("expected replan") }
    let branch = run.branch.unwrap()
    let html = render(@state.step(model, TodayActionChosen(item.key())).0)
    assert_true(
      html.contains(
        "aria-label=\"Show in Delivery · add-shell-strip-and-home on \{branch}\"",
      ),
    )
    assert_eq(html.split(">Show in Delivery").count(), 2)
  }
}

///|
test "scenario Merge and commit: the commit is above the merge" {
  let merge : @app.Merge = {
    number: @app.PullRequestNumber(112),
    title: "Add the runs",
    url: "https://github.com/moonrockz/mission-control/pull/112",
    merged_at: minute(10L * 60L + 16L),
  }
  let html = render(
    home_with(
      [
        (
          mission_control(),
          available(
            [run_on("campaign/extensions-wave-a", OnPlan, last=11L * 60L + 58L)],
            merges=[merge],
          ),
        ),
      ],
      at=minute(12L * 60L),
    ),
  )
  let text = text_of(html)
  guard text.find("11:58Commit on campaign/extensions-wave-a") is Some(commit) else {
    fail("no commit in Recent")
  }
  guard text.find("10:16#112 merged: Add the runs") is Some(merged) else {
    fail("no merge in Recent")
  }
  assert_true(commit < merged)
}

///|
test "an empty list asks for a project" {
  let html = render(home_with([], at=minute(1L)))
  assert_true(text_of(html).contains("Add a project to start"))
}

///|
/// Home with one active run and the parked runs `feat/old` (merged #96) and
/// the change `add-x` (idle), the folder in the state `folder`.
fn home_with_parked(folder : @state.ParkedFolder) -> Model raise {
  let parked = [
    @app.ParkedRun(
      subject=Branch(@app.LineName("feat/old")),
      last_commit_at=minute(0L),
      reason=Merged(@app.PullRequestNumber(96)),
    ),
    @app.ParkedRun(
      subject=BaseChange(@app.ChangeName("add-x")),
      last_commit_at=minute(0L),
      reason=Idle,
    ),
  ]
  let model = home_with(
    [
      (
        mission_control(),
        available([run_on("feat/shell-home", OnPlan, last=9L)], parked~),
      ),
    ],
    at=minute(2L * 24L * 60L),
  )
  @state.step(model, SetParkedFolder(folder)).0
}

///|
test "scenario Closed by default: the folder Parked (2) is closed and shows no row" {
  let html = render(home_with_parked(FolderClosed))
  assert_true(html.contains("Parked (2)"))
  let button = html
    .split("<button")
    .map(part => part.to_owned())
    .to_array()
    .filter(part => part.contains("Parked (2)"))
  assert_eq(button.length(), 1)
  assert_true(button[0].contains("type=\"button\""))
  assert_true(button[0].contains("aria-expanded=\"false\""))
  assert_false(button[0].contains("aria-controls"))
  assert_false(html.contains("feat/old"))
  assert_false(html.contains("mc-parked-row"))
  // The folder is the end of the table, after the active run.
  assert_true(
    html.find("Parked (2)").unwrap() > html.find("feat/shell-home").unwrap(),
  )
}

///|
test "scenario Open the folder: one row for each parked run, with its reason and age" {
  let html = render(home_with_parked(FolderOpen))
  assert_true(html.contains("aria-expanded=\"true\""))
  assert_true(html.contains("aria-controls=\"\{parked_rows_id}\""))
  let text = text_of(html)
  assert_true(text.contains("feat/oldfeat/old"))
  assert_true(text.contains("merged #96"))
  assert_true(text.contains("add-xChange on the base"))
  assert_true(text.contains("idle"))
  assert_true(text.contains("2d"))
  assert_eq(html.split("mc-parked-row").count() - 1, 2)
}

///|
test "scenario No parked runs: no folder" {
  let html = render(
    home_with(
      [(mission_control(), available([run_on("feat/shell-home", OnPlan)]))],
      at=minute(10L),
    ),
  )
  assert_false(html.contains("Parked ("))
  assert_false(html.contains("mc-parked-toggle"))
}

///|
test "scenario Parked runs do not count: the numbers count the active run only" {
  let html = render(home_with_parked(FolderOpen))
  assert_true(html.contains(">1 run in flight</span>"))
}

///|
test "Today shows the active perspective, connected work, focused card, outages, and read-only notice" {
  let base_proj = mission_control()
  let proj : @app.Project = {
    ..base_proj,
    backend: @app.BackendId::git(),
    registration: Some({ count: 1, pending: false, revision: "r1", }),
  }
  let wid = @app.WorkspaceId("urn:mc:ws:w-00000001")
  let ws : @app.Workspace = {
    id: wid,
    name: @app.WorkspaceName("main"),
    path: proj.path,
    backend: @app.BackendId::git(),
    folder: Present,
    position: Unversioned,
    opened: None,
  }
  let mut model = home_with([(proj, available([]))], at=minute(10L))
  model = @state.step(
      model,
      WorkspacesListed(
        proj.id,
        Populated(@app.WorkspaceSet([ws], default_id=wid)),
      ),
    ).0
  let seq = model.work_epoch(proj.id)
  let work_report : @app.WorkspaceWorkReport = {
    workspace: wid,
    configured: true,
    actor: ReadOnly(reason="gh unavailable"),
    sources: [
      {
        kind: GitHub,
        label: "GitHub",
        status: Unavailable(reason="gh offline"),
      },
      {
        kind: JiraFixture,
        label: "Jira fixture",
        status: Available(item_count=1),
      },
    ],
    items: [
      {
        id: "DEMO-42",
        title: "Connect policy card",
        summary: "Show inherited assurance tiers.",
        kind: Task,
        status: "in_progress",
        source_kind: JiraFixture,
        external_id: "DEMO-42",
        url: Some("https://jira.example.test/browse/DEMO-42"),
        assignee: Some("ada"),
        activity: Some("implement"),
        revision: Some("rev-42"),
        updated_at: Some("2026-12-12T10:00:00Z"),
        read_only: true,
        github_node: None,
        linked_sources: [
          {
            source_kind: JiraFixture,
            external_id: "DEMO-42",
            url: Some("https://jira.example.test/browse/DEMO-42"),
          },
        ],
        product_path: Some("/products/demo/product.md"),
        capability_path: Some("/capabilities/policy.md"),
        component_path: None,
        linked_documents: ["kb/docs/prd.md"],
        policy: None,
      },
    ],
    problems: [],
  }
  model = @state.step(model, WorkListed(proj.id, seq, work_report)).0
  model = @state.step(model, ActionChosen(SetHomePersona(Architect))).0
  let html = render(model)
  assert_true(html.contains("Architect"))
  assert_false(html.contains("Director of Engineering"))
  assert_true(html.contains("aria-pressed=\"true\""))
  assert_true(
    html.contains("Are our implementations consistent with our architecture?"),
  )
  assert_true(html.contains("Connect policy card"))
  assert_true(html.contains("Jira · DEMO-42"))
  assert_true(html.contains("Open Capability · Policy"))
  assert_true(html.contains("Open Document · PRD · kb/docs/prd.md"))
  assert_true(html.contains("Open in Jira · DEMO-42"))
  assert_true(html.contains("Assignments from Jira"))
  assert_false(html.contains("open finding"))
  assert_false(html.contains("mc-today-ready"))
  let evidence = (status : String, kind : @app.WorkItemKind) => {
    let item = { ..work_report.items[0], status, kind, }
    let (next, _) = @state.step(
      model,
      WorkListed(proj.id, seq, { ..work_report, items: [item], }),
    )
    render(next)
  }
  assert_true(evidence("Ready", Task).contains("mc-today-ready"))
  assert_true(evidence("Blocked", Task).contains("aria-label=\"Blocked\""))
  assert_false(evidence("not blocked", Task).contains("aria-label=\"Blocked\""))
  assert_true(evidence("Open", Custom("Finding")).contains("open finding"))
  assert_false(evidence("Closed", Custom("Finding")).contains("open finding"))
  for
    (persona, label) in [
      (@state.HomePersona::Engineer, "View capability"),
      (ProductOwner, "View product"),
    ] {
    let switched = render(
      @state.step(model, ActionChosen(SetHomePersona(persona))).0,
    )
    assert_true(switched.contains(label))
    assert_true(switched.contains("Open in Jira · DEMO-42"))
  }
  let url = "https://github.com/example/demo/pull/42"
  let merged : @app.WorkItem = {
    ..work_report.items[0],
    url: Some(url),
    github_node: None,
    linked_sources: [
      { source_kind: JiraFixture, external_id: "DEMO-42", url: None, },
      { source_kind: GitHub, external_id: "#42", url: Some(url), },
    ],
  }
  let next = @state.step(
      model,
      WorkListed(proj.id, seq, { ..work_report, items: [merged], }),
    ).0
  let detail = render(next)
  assert_true(detail.contains("Open in GitHub · #42"))
  assert_false(detail.contains("Open in Jira"))
  assert_eq(detail.split(url).count(), 2)
  assert_true(html.contains("gh offline"))
  assert_true(html.contains("Read-only"))
}
