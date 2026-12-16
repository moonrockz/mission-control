// Whitebox tests for the list column of each strip item (spec `app/ui`
// "Primary sidebar" and "Hide the primary sidebar", spec `app/home` "Home list
// column", spec `app/workspace-shell` "Delivery lists the runs").

///|
/// The HTML of the primary sidebar: wide, or the sheet of a small window.
fn sidebar_html(model : Model, sheet~ : Bool = false) -> String {
  let parts = sidebar_parts(
    model,
    @cmd.Emit(_ => @cmd.none),
    mac=false,
    close_sheet=if sheet { Some(@cmd.none) } else { None },
  )
  @html.div(parts).render_to_string()
}

///|
/// A connected model on its first page, Home.
fn home_model() -> Model raise {
  apply_msgs(
    Model::Model(
      surface=Browser,
      instance=@app.InstanceName::of_channel(Stable),
      primary_sidebar=Shown,
      window=Wide,
    ),
    [
      ConnectionChanged(Connected),
      ProjectsListed([
        make_project(1, "/code/research"),
        make_project(2, "/work/docs"),
      ]),
    ],
  )
}

///|
fn runs_report(
  runs : Array[@app.Run],
  parked~ : Array[@app.ParkedRun] = [],
) -> @app.ProjectRuns raise {
  Available(
    @app.RunsReport(
      base=@app.LineName("origin/main"),
      base_updated_at=@app.UnixMillis(0L),
      base_time_source=Reflog,
      pull_requests=Known(GhCli),
      open_pull_requests=[],
      runs=ReadOnlyArray::from_array(runs),
      parked=ReadOnlyArray::from_array(parked),
      recent_merges=[],
    ),
  )
}

///|
fn a_run(
  name : String,
  health : @app.RunHealth,
  kind~ : @app.RunKind = Branch,
) -> @app.Run raise {
  @app.Run(
    name=@app.RunName(name),
    kind~,
    branch=Some(@app.LineName(name)),
    changes=[],
    size=Some(
      @app.RunSize(
        commits=4,
        requirement_lines=120,
        delivery_lines=300,
        commits_after_delivery=2,
        requirement_lines_after_delivery=40,
      ),
    ),
    last_commit_at=@app.UnixMillis(0L),
    pull_request=None,
    health~,
  )
}

///|
/// `research` open on two workspaces, `main` and `feat/shell-home`, in Delivery,
/// with the runs `feat/shell-home` and `spike/x`.
fn delivery_model() -> Model raise {
  let p1 = make_project(1, "/code/research")
  let w1 = make_workspace(1, "main", "/code/research", branch="main")
  let w2 = make_workspace(
    2,
    "shell",
    "/worktrees/shell",
    branch="feat/shell-home",
  )
  let opened = apply_msgs(connected_model(), [
    HashChanged(ProjectRoute(p1.id)),
    WorkspacesListed(
      p1.id,
      Populated(@app.WorkspaceSet([w1, w2], default_id=w1.id)),
    ),
    ActionChosen(SelectStripItem(Delivery)),
  ])
  let (model, _) = @state.step(
    opened,
    RunsListed(
      p1.id,
      runs_report([
        a_run("spike/x", OffPlan, kind=Spike),
        a_run("feat/shell-home", OnPlan),
      ]),
    ),
    now=Some(@app.UnixMillis(3L * 60L * 60_000L)),
  )
  model
}

///|
test "Home toolbar provides branding, Find and navigation without a sidebar control" {
  let model = home_model()
  let html = shell_top_bar(model, @cmd.Emit(_ => @cmd.none), mac=false).render_to_string()
  assert_true(html.contains("Customize appearance and branding"))
  assert_true(html.contains("Find…"))
  assert_true(html.contains("Navigate Back"))
  assert_false(html.contains("primary sidebar"))
  let strip = strip_html(model)
  assert_true(strip.contains("Stop Mission Control"))
  assert_true(strip.contains("mc-account-item"))
  assert_false(strip.contains("My reviews"))
}

///|
test "scenario Open a project: Intent and Knowledge list the projects" {
  for item in [StripItem::Intent, StripItem::Knowledge] {
    let model = apply_msgs(connected_model(), [
      HashChanged(ProjectRoute(make_id(2))),
      ActionChosen(SelectStripItem(item)),
    ])
    let html = sidebar_html(model)
    assert_true(html.contains(">Projects<"))
    assert_true(html.contains(Action::AddProject.title()))
    assert_true(html.contains("/code/research"))
  }
}

///|
test "Automation and Agents offer projects without a workspace" {
  for item in [StripItem::Process, Agents] {
    let model = apply_msgs(connected_model(), [
      ActionChosen(SelectStripItem(item)),
    ])
    let html = sidebar_html(model)
    assert_true(html.contains(">Projects<"))
    assert_true(html.contains("/code/research"))
    assert_false(html.contains("This view is not ready."))
  }
}

///|
test "Products list column shows projects with no open project and Landscape Graph, suites, products, and standalone components when open" {
  let no_proj = apply_msgs(connected_model(), [
    ActionChosen(SelectStripItem(Products)),
  ])
  let no_proj_html = sidebar_html(no_proj)
  assert_true(no_proj_html.contains(">Projects<"))
  assert_true(no_proj_html.contains("/code/research"))

  let ws_id = try! @app.WorkspaceId("urn:mc:ws:w-00000001")
  let ws : @app.Workspace = {
    id: ws_id,
    name: try! @app.WorkspaceName("main"),
    path: "/code/research",
    backend: @app.BackendId::folder(),
    folder: Present,
    position: Unversioned,
    opened: None,
  }
  let report : @app.ProductsReport = {
    workspace: ws_id,
    products: [
      {
        kind: Suite,
        title: "Microsoft Office",
        description: "",
        bundle_label: "kb/office",
        document_path: "/suite.md",
        access: ReadWrite,
        document_fingerprint: Some("fp-office"),
        lifecycle: Some(Active),
        owner: None,
        version: Some("365"),
        versioning_strategy: None,
        suite: None,
        member_products: [
          {
            bundle_label: "kb/office",
            document_path: "/word/product.md",
            title: "Word",
          },
        ],
        tags: [],
        repositories: [],
        source_paths: [],
        attributes: [],
        charter: Missing,
        requirements: [],
        connections: [],
        components: [],
        shared_components: [],
        policy: None,
        problem_count: 0,
        declared_type: None,
      },
      {
        kind: Product,
        title: "Word",
        description: "",
        bundle_label: "kb/office",
        document_path: "/word/product.md",
        access: ReadWrite,
        document_fingerprint: Some("fp-word"),
        lifecycle: Some(Active),
        owner: None,
        version: Some("2024"),
        versioning_strategy: None,
        suite: Some({
          bundle_label: "kb/office",
          document_path: "/suite.md",
          title: "Microsoft Office",
        }),
        member_products: [],
        tags: [],
        repositories: [],
        source_paths: [],
        attributes: [],
        charter: Missing,
        requirements: [],
        connections: [],
        components: [],
        shared_components: [],
        policy: None,
        problem_count: 0,
        declared_type: None,
      },
    ],
    standalone_components: [
      {
        title: "Standalone CLI",
        description: "",
        bundle_label: "kb/cli",
        document_path: "/component.md",
        access: ReadWrite,
        document_fingerprint: Some("fp-cli"),
        kind: Some("cli"),
        lifecycle: Some(Active),
        owner: None,
        version: None,
        versioning_strategy: None,
        repositories: [],
        source_paths: [],
        attributes: [],
        charter: Missing,
        requirements: [],
        connections: [],
        policy: None,
        problem_count: 1,
        declared_type: None,
      },
    ],
    capabilities: [],
    archived_products: [],
    archived_components: [],
    archived_capabilities: [],
    baseline_policy: None,
    trashed_items: [],
    writable_bundles: ["kb/office", "kb/cli"],
    findings: [],
    problems: [],
  }
  let base_open = open_model()
  let open_pid = base_open.open_id().unwrap()
  let open_m = apply_msgs(base_open, [
    WorkspacesListed(
      open_pid,
      Populated(try! @app.WorkspaceSet([ws], default_id=ws.id)),
    ),
    ActionChosen(SelectStripItem(Products)),
    ProductsListed(ws.id, Available(report)),
  ])
  let open_html = sidebar_html(open_m)
  assert_true(open_html.contains("Landscape Graph"))
  assert_true(open_html.contains("Microsoft Office"))
  assert_true(open_html.contains("Word"))
  assert_true(open_html.contains("Standalone Components"))
  assert_true(open_html.contains("Standalone CLI"))
  assert_true(open_html.contains("Archive"))
  assert_true(open_html.contains("Recycle bin"))

  // Filtering by Components + "cli" hides suites/products while keeping Archive & Recycle bin.
  let filtered_m = apply_msgs(open_m, [
    ProductsAction(SetKindFilter(Components)),
    ProductsAction(SetQuery("cli")),
  ])
  let filtered_html = sidebar_html(filtered_m)
  assert_true(filtered_html.contains("Standalone CLI"))
  assert_false(filtered_html.contains("Microsoft Office"))
  assert_false(filtered_html.contains("Word"))
  assert_true(filtered_html.contains("Archive"))
  assert_true(filtered_html.contains("Recycle bin"))

  // A resource of a declared type shows the label of that type, and the filter
  // finds it by the label. The built-in kind still decides its group.
  let typed_report : @app.ProductsReport = {
    ..report,
    products: ReadOnlyArray::from_array([
      {
        ..report.products[0],
        declared_type: Some({
          iri: "https://acme.example/terms#EnterpriseSuite",
          label: "Enterprise Suite",
        }),
      },
      report.products[1],
    ]),
    standalone_components: [
      {
        ..report.standalone_components[0],
        kind: Some("tool"),
        declared_type: Some({
          iri: "https://acme.example/terms#Terminal",
          label: "Terminal App",
        }),
      },
    ],
  }
  let typed = apply_msgs(open_m, [
    ProductsListed(ws.id, Available(typed_report)),
  ])
  let typed_html = sidebar_html(typed)
  assert_true(typed_html.contains(">Enterprise Suite<"))
  assert_true(typed_html.contains(">Terminal App · tool<"))
  let found = sidebar_html(
    apply_msgs(typed, [ProductsAction(SetQuery("enterprise"))]),
  )
  assert_true(found.contains("Microsoft Office"))
  assert_false(found.contains("Standalone CLI"))
  let suites = sidebar_html(
    apply_msgs(typed, [ProductsAction(SetKindFilter(Suites))]),
  )
  assert_true(suites.contains("Microsoft Office"))
}

///|
test "scenario Hide the primary sidebar: each list column keeps the control and the sheet" {
  let models = [
    delivery_model(),
    apply_msgs(connected_model(), [ActionChosen(SelectStripItem(Process))]),
    connected_model(),
  ]
  for model in models {
    // Wide: the control that hides the sidebar, with Ctrl+B.
    let wide = sent_actions(emit => {
      sidebar_parts(model, emit, mac=false, close_sheet=None) |> ignore
    })
    assert_true(wide.contains(Some(SetPrimarySidebar(Hidden))))
    assert_true(
      model.shortcut_msg(ChangePrimarySidebar)
      is Some(ActionChosen(SetPrimarySidebar(Hidden))),
    )
    // Small: the same list column in the sheet, with a control that closes it.
    let sheet = sidebar_html(model, sheet=true)
    let column = ListColumn::of_model(model)
    assert_true(sheet.contains(column.sheet_close_label()))
    // The width of the sidebar is the same for each list column.
    let hidden = apply_msgs(model, [ActionChosen(SetPrimarySidebar(Hidden))])
    assert_eq(hidden.primary_sidebar, Hidden)
    assert_eq(hidden.strip, model.strip)
  }
  assert_eq(ListColumn::of_model(delivery_model()).sheet_label(), "Runs")
  assert_eq(ListColumn::of_model(connected_model()).sheet_label(), "Projects")
}

///|
test "Delivery lists the runs in the order of Home, with name, kind and health" {
  let html = sidebar_html(delivery_model())
  assert_true(html.contains("Runs of research"))
  guard html.find(">spike/x<") is Some(first) else { fail("no run spike/x") }
  guard html.find(">feat/shell-home<") is Some(second) else {
    fail("no run feat/shell-home")
  }
  assert_true(first < second)
  assert_true(html.contains(">Spike<"))
  assert_true(html.contains("Off plan"))
  assert_true(html.contains("On plan"))
  // The run of the open workspace is marked: `main` has no run, so none is.
  assert_false(html.contains("aria-current=\"true\""))
}

///|
test "scenario Run with a workspace: the run of the open workspace is marked" {
  let model = apply_msgs(delivery_model(), [
    RunSelected(BranchRun(@app.LineName("feat/shell-home"))),
  ])
  assert_eq(model.strip, Delivery)
  let html = sidebar_html(model)
  let buttons = html.split("<button").map(part => part.to_owned()).to_array()
  let marked = buttons.filter(part => part.contains("aria-current=\"true\""))
  assert_eq(marked.length(), 1)
  assert_true(marked[0].contains("feat/shell-home"))
  assert_true(run_numbers(model) is None)
}

///|
test "scenario Run without a workspace: the numbers show above the view" {
  let model = apply_msgs(delivery_model(), [
    RunSelected(BranchRun(@app.LineName("spike/x"))),
  ])
  guard run_numbers(model) is Some(numbers) else {
    fail("the numbers of the run must show")
  }
  let html = numbers.render_to_string()
  assert_true(html.contains("spike/x"))
  assert_true(html.contains("No workspace has this branch."))
  assert_true(html.contains("40 requirement lines, 2 commits"))
  assert_true(
    html.contains("4 commits, 120 requirement and 300 delivery lines"),
  )
  assert_true(html.contains(">3h<"))
  let main = main_content(model, @cmd.Emit(_ => @cmd.none)).render_to_string()
  assert_true(main.contains("mc-run-numbers"))
}

///|
test "two runs of one change: each row shows its branch, and one row is marked" {
  let p1 = make_project(1, "/code/research")
  let w1 = make_workspace(1, "main", "/code/research", branch="main")
  let w2 = make_workspace(
    2,
    "shell",
    "/worktrees/shell",
    branch="feat/shell-home",
  )
  let on_branch = (branch : String) => {
    @app.Run(
      name=@app.RunName("add-shell-strip-and-home"),
      kind=Change,
      branch=Some(@app.LineName(branch)),
      changes=[],
      size=Some(
        @app.RunSize(
          commits=1,
          requirement_lines=1,
          delivery_lines=1,
          commits_after_delivery=1,
          requirement_lines_after_delivery=1,
        ),
      ),
      last_commit_at=@app.UnixMillis(0L),
      pull_request=None,
      health=OnPlan,
    )
  }
  let model = apply_msgs(connected_model(), [
    HashChanged(ProjectRoute(p1.id)),
    WorkspacesListed(
      p1.id,
      Populated(@app.WorkspaceSet([w1, w2], default_id=w2.id)),
    ),
    ActionChosen(SelectStripItem(Delivery)),
    RunsListed(
      p1.id,
      runs_report([on_branch("feat/shell-home"), on_branch("demo/shell-home")]),
    ),
  ])
  let html = sidebar_html(model)
  let buttons = html
    .split("<button")
    .map(part => part.to_owned())
    .to_array()
    .filter(part => part.contains(">add-shell-strip-and-home<"))
  assert_eq(buttons.length(), 2)
  assert_true(buttons[0].contains("mc-list-branch\">feat/shell-home<"))
  assert_true(buttons[1].contains("mc-list-branch\">demo/shell-home<"))
  // The open workspace is on `feat/shell-home`, so only its run is marked.
  let marked = buttons.filter(part => part.contains("aria-current=\"true\""))
  assert_eq(marked.length(), 1)
  assert_true(marked[0].contains(">feat/shell-home<"))
  // The user selects the other run: only that run is marked.
  let selected = sidebar_html(
    apply_msgs(model, [RunSelected(BranchRun(@app.LineName("demo/shell-home")))]),
  )
  let marked = selected
    .split("<button")
    .map(part => part.to_owned())
    .to_array()
    .filter(part => part.contains("aria-current=\"true\""))
  assert_eq(marked.length(), 1)
  assert_true(marked[0].contains(">demo/shell-home<"))
}

///|
test "a run on the base shows On the base in its row" {
  let p1 = make_project(1, "/code/research")
  let on_base = @app.Run(
    name=@app.RunName("add-x"),
    kind=Change,
    branch=None,
    changes=[@app.ChangeTasks(@app.ChangeName("add-x"), ticked=1, total=2)],
    size=None,
    last_commit_at=@app.UnixMillis(0L),
    pull_request=None,
    health=OnPlan,
  )
  let model = apply_msgs(connected_model(), [
    HashChanged(ProjectRoute(p1.id)),
    ActionChosen(SelectStripItem(Delivery)),
    RunsListed(p1.id, runs_report([on_base])),
  ])
  assert_true(sidebar_html(model).contains("mc-list-branch\">On the base<"))
}

///|
test "Delivery with no open project lists the projects" {
  let model = apply_msgs(connected_model(), [
    ActionChosen(SelectStripItem(Delivery)),
  ])
  let html = sidebar_html(model)
  assert_true(html.contains(">Projects<"))
}

///|
test "scenario First page: the main area of Home is the Today view" {
  let html = main_content(
    home_model(),
    @cmd.Emit(_ => @cmd.none),
    home_view=@html.p("Today view"),
  ).render_to_string()
  assert_true(html.contains("Today view"))
}

///|
/// `research` open in Delivery with 4 runs and 24 parked runs, the folder in
/// the state `folder`.
fn delivery_with_parked(folder : @state.ParkedFolder) -> Model raise {
  let p1 = make_project(1, "/code/research")
  let opened = apply_msgs(connected_model(), [
    HashChanged(ProjectRoute(p1.id)),
    ActionChosen(SelectStripItem(Delivery)),
    SetParkedFolder(folder),
  ])
  let parked = Array::makei(24, i => {
    @app.ParkedRun(
      subject=Branch(@app.LineName("old/\{i}")),
      last_commit_at=@app.UnixMillis(0L),
      reason=Merged(@app.PullRequestNumber(i + 1)),
    )
  })
  let (model, _) = @state.step(
    opened,
    RunsListed(
      p1.id,
      runs_report(
        [
          a_run("feat/a", OnPlan),
          a_run("feat/b", OnPlan),
          a_run("feat/c", OnPlan),
          a_run("feat/d", OnPlan),
        ],
        parked~,
      ),
    ),
    now=Some(@app.UnixMillis(3L * 24L * 60L * 60_000L)),
  )
  model
}

///|
test "scenario Parked runs in Delivery: 4 runs and the closed folder Parked (24)" {
  let html = sidebar_html(delivery_with_parked(FolderClosed))
  for name in ["feat/a", "feat/b", "feat/c", "feat/d"] {
    assert_true(html.contains(">\{name}<"))
  }
  assert_true(html.contains("Parked (24)"))
  assert_true(html.contains("aria-expanded=\"false\""))
  assert_false(html.contains("old/0"))
  assert_false(html.contains(delivery_parked_rows_id))
  // The folder comes after the runs.
  assert_true(
    html.find("Parked (24)").unwrap() > html.find(">feat/d<").unwrap(),
  )
}

///|
test "the open folder in Delivery lists each parked run with its reason and age" {
  let html = sidebar_html(delivery_with_parked(FolderOpen))
  assert_true(html.contains("aria-expanded=\"true\""))
  assert_true(html.contains("aria-controls=\"\{delivery_parked_rows_id}\""))
  assert_true(html.contains(">old/0<"))
  assert_true(html.contains(">old/23<"))
  assert_true(html.contains("merged #1"))
  assert_true(html.contains(">3d<"))
}
