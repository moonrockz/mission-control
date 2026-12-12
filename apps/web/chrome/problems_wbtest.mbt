// The view of the `Problems` tab of the bottom drawer and of its control in
// the status bar: the scenarios of `app/problems` of `add-problems-panel` that
// are about what the page shows.

///|
/// The configuration file of the running example of the spec.
let example_config : String = "mission-control.toml"

///|
/// The proposal of the live change of the running example.
let example_proposal : String = "openspec/changes/add-status/proposal.md"

///|
/// The specification of the live change of the running example.
let example_spec : String = "openspec/changes/add-status/specs/status/spec.md"

///|
/// A problem for a test.
fn make_problem(
  severity : @app.WireFindingSeverity,
  source : @app.WireProblemSource,
  subject : @app.WireFindingSubject,
  message : String,
  line? : Int32,
) -> @app.WireProblem raise {
  @app.WireProblem(
    severity~,
    source~,
    subject~,
    line?,
    message=@app.ProblemMessage(message),
  )
}

///|
/// The three problems of the running example: an error of the rule plan, a
/// warning of the Prose Term Audit, and a warning of a rule on line 14.
fn running_example() -> @app.WorkspaceProblems raise {
  @app.WorkspaceProblems::of_all(workspace=make_ws_id(1), problems=[
    make_problem(
      Error,
      RulePlan,
      Configuration(path=example_config),
      "The setting `validation.rules.no-such-rule` names no rule.",
    ),
    make_problem(
      Warning,
      TermAudit,
      Document(path=example_proposal),
      "Use `Requirements specification` in place of `Spec Delta`.",
    ),
    make_problem(
      Warning,
      Rule(rule="openspec-requirement-not-ears"),
      Document(path=example_spec),
      "The requirement is not in EARS form.",
      line=14,
    ),
  ])
}

///|
/// The running example with one more problem.
fn example_with(extra : @app.WireProblem) -> @app.WorkspaceProblems raise {
  let problems = running_example().problems.iter().collect()
  problems.push(extra)
  @app.WorkspaceProblems::of_all(
    workspace=make_ws_id(1),
    problems=ReadOnlyArray::from_array(problems),
  )
}

///|
/// The intent of the running example: the live change `add-status` with its
/// proposal and its specification.
fn example_intent() -> @app.WorkspaceIntent raise {
  let document = (step : Int32, role : @app.WireArtifactRole, path : String) => {
    let doc : @app.WirePacketDocument = {
      step,
      role,
      title: path,
      path,
      summary: "",
      review: None,
      source_lines: ["# Title"],
      requirements: [],
      tasks: [],
    }
    doc
  }
  {
    workspace: make_ws_id(1),
    items: [
      {
        id: "urn:mc:intent:add-status-11111111",
        slug: "add-status",
        title: "Add status",
        adapter: @app.AdapterId::openspec(),
        stage: "implement",
        status: Active,
        origin_path: "openspec/changes/add-status",
        task_progress: { completed: 0, total: 0, },
        packet: {
          documents: [
            document(1, Proposal, example_proposal),
            document(
              2,
              RequirementsSpecification(
                @app.WireSpecificationBaseline::Proposed,
              ),
              example_spec,
            ),
          ],
        },
      },
    ],
    specs: [],
    diagnostics: [],
  }
}

///|
/// A view of the project `research` with its workspace `main` open and the
/// drawer closed. With `list`, the server answered `list_workspace_problems`
/// with it.
fn problems_model(list? : @app.WorkspaceProblems) -> Model raise {
  let p1 = make_project(1, "/code/research")
  let w1 = make_workspace(1, "main", "/code/research")
  let open = apply_msgs(connected_model(), [
    HashChanged(ProjectRoute(p1.id)),
    WorkspacesListed(
      p1.id,
      Populated(@app.WorkspaceSet([w1], default_id=w1.id)),
    ),
    IntentListed(w1.id, example_intent()),
  ])
  match list {
    Some(list) =>
      apply_msgs(open, [
        ProblemsLoaded(w1.id, open.problems.generation_of(w1.id), list),
      ])
    None => open
  }
}

///|
/// The model with the drawer open on the `Problems` tab.
fn with_problems_tab(model : Model) -> Model {
  apply_msgs(model, [ActionChosen(ToggleProblems(true))])
}

///|
/// The text of the drawer of a model.
fn drawer_html(model : Model) -> String {
  diagnostics_drawer(model, @cmd.Emit(_ => @cmd.none)).render_to_string()
}

///|
/// The text of the status bar of a model.
fn status_html(model : Model) -> String {
  status_bar(model, @cmd.Emit(_ => @cmd.none)).render_to_string()
}

///|
/// The part of `html` from the first `start` to the next `end`, or "" when
/// `start` is not in `html`.
fn html_part(html : String, start : String, end : String) -> String {
  guard html.find(start) is Some(from) else { return "" }
  let rest = html[from:].to_owned()
  match rest.find(end) {
    Some(to) => rest[:to].to_owned()
    None => rest
  }
}

///|
/// The opening tags of `html` that have `marker`, each from its name to its
/// last attribute.
fn tags_with(html : String, marker : String) -> Array[String] {
  let tags : Array[String] = []
  for part in html.split("<") {
    let text = part.to_owned()
    let tag = match text.find(">") {
      Some(end) => text[:end].to_owned()
      None => text
    }
    if tag.contains(marker) {
      tags.push(tag)
    }
  }
  tags
}

///|
/// The actions that the controls of the drawer dispatch.
fn drawer_actions(model : Model) -> Array[Action] {
  sent_actions(emit => diagnostics_drawer(model, emit) |> ignore).filter_map(action =>
    action)
}

///|
test "Groups of the running example: three groups, and the row of line 14" {
  let model = with_problems_tab(problems_model(list=running_example()))
  assert_true(model.active_workspace_value() is Some(_))
  let html = drawer_html(model)
  // The headers, in the order of the list, each with its number of problems.
  let headers = [example_config, example_proposal, example_spec]
  let mut last = 0
  for index, header in headers {
    let label = "aria-label=\"\{header}, 1 problem\""
    guard html.find(label) is Some(at) else {
      fail("The drawer has no header for \{header}.")
    }
    assert_true(at > last)
    last = at
    assert_true(html.contains("id=\"mc-problems-group-\{index}\""))
  }
  assert_eq(count_of(html, "class=\"mc-problems-group\""), 3)
  assert_eq(count_of(html, "class=\"mc-problems-subject\""), 3)
  // The third group has one row: the warning mark, the message, the rule and
  // the line.
  let row = html_part(html, "id=\"mc-problems-row-2-0\"", "</div>")
  assert_true(row.contains("mc-problems-sev-warning"))
  assert_true(row.contains("role=\"img\" aria-label=\"Warning\""))
  assert_true(row.contains("The requirement is not in EARS form."))
  assert_true(row.contains("openspec-requirement-not-ears"))
  assert_true(row.contains("mc-problems-source-btn"))
  assert_true(
    row.contains(
      "aria-label=\"Open rule openspec-requirement-not-ears in Rules\"",
    ),
  )
  assert_true(row.contains("<span class=\"mc-problems-line\">Ln 14</span>"))
  assert_false(html.contains("id=\"mc-problems-row-2-1\""))
  // A row with no line shows no line.
  assert_eq(count_of(html, "class=\"mc-problems-line\""), 1)
}

///|
test "Diagnostics tabs stay: Problems is the first tab, and Events keeps its filters" {
  let on_problems = with_problems_tab(problems_model(list=running_example()))
  let html = drawer_html(on_problems)
  // The tab order is `Problems`, `Events`, `Activity`, with one tab stop.
  let tabs = html_part(html, "role=\"tablist\"", "</div>")
  let places = [
    "mc-diag-tab-problems", "mc-diag-tab-events", "mc-diag-tab-activity",
  ].map(id => tabs.find("id=\"\{id}\""))
  assert_true(places[0] is Some(a) && places[1] is Some(b) && a < b)
  assert_true(places[1] is Some(b) && places[2] is Some(c) && b < c)
  assert_eq(count_of(tabs, "role=\"tab\""), 3)
  assert_eq(count_of(tabs, "tabindex=\"0\""), 1)
  assert_eq(count_of(tabs, "aria-selected=\"true\""), 1)
  assert_true(
    html_part(tabs, "aria-selected=\"true\"", "</button>").contains(
      "id=\"mc-diag-tab-problems\"",
    ),
  )
  assert_true(html.contains("id=\"mc-diag-panel-problems\""))
  assert_true(html.contains("aria-labelledby=\"mc-diag-tab-problems\""))
  // The header has the title of the tab, and not the title of the
  // diagnostics. The controls and the chips of the event stream are not there.
  assert_true(
    html.contains("<strong class=\"mc-diag-title\">Problems</strong>"),
  )
  assert_false(html.contains("id=\"mc-diag-pause\""))
  assert_false(html.contains("id=\"mc-diag-clear\""))
  assert_false(html.contains("mc-diag-live-pill"))
  assert_false(html.contains("class=\"mc-diag-meta\""))
  assert_false(html.contains("id=\"mc-diag-search\""))
  assert_true(html.contains("id=\"mc-diag-refresh\""))
  // `Events` after `Problems`: the event stream with its filters, and the tab
  // `Problems` stays in the tab list.
  let on_events = apply_msgs(on_problems, [DiagnosticsTabChosen(EventStream)])
  let html = drawer_html(on_events)
  assert_true(html.contains("id=\"mc-diag-tab-problems\""))
  assert_true(html.contains("id=\"mc-diag-panel-events\""))
  assert_true(html.contains("aria-label=\"Diagnostic category filters\""))
  assert_true(html.contains("id=\"mc-diag-search\""))
  assert_true(html.contains("id=\"mc-diag-pause\""))
  assert_true(html.contains("id=\"mc-diag-clear\""))
  assert_true(html.contains("<span class=\"mc-diag-meta\">Connected</span>"))
  assert_true(
    html.contains("<strong class=\"mc-diag-title\">Diagnostics</strong>"),
  )
  assert_false(html.contains("id=\"mc-problems-tree\""))
  // `Activity` has the title of the diagnostics too.
  let on_activity = apply_msgs(on_problems, [
    DiagnosticsTabChosen(ActivityMonitor),
  ])
  let html = drawer_html(on_activity)
  assert_true(html.contains("id=\"mc-diag-panel-activity\""))
  assert_true(
    html.contains("<strong class=\"mc-diag-title\">Diagnostics</strong>"),
  )
  assert_false(html.contains("id=\"mc-diag-pause\""))
}

///|
test "Name of the drawer for assistive technology" {
  let model = with_problems_tab(problems_model(list=running_example()))
  for
    tab in (
      [Problems, EventStream, ActivityMonitor] : Array[@state.DiagnosticsTab]) {
    let html = drawer_html(apply_msgs(model, [DiagnosticsTabChosen(tab)]))
    assert_true(
      html.has_prefix("<section aria-label=\"Bottom panel\"") ||
      html_part(html, "<section", ">").contains("aria-label=\"Bottom panel\""),
    )
    assert_false(html.contains("Diagnostics Monitor"))
    assert_true(html.contains("aria-label=\"Resize bottom panel\""))
  }
  // A closed drawer is not in the page.
  assert_false(drawer_html(problems_model()).contains("<section"))
}

///|
test "Row for a screen reader: the severity has a word, and not only a color" {
  let list = example_with(
    make_problem(
      Info,
      Rule(rule="frontmatter-optional"),
      Document(path="docs/notes.md"),
      "The document has no summary.",
    ),
  )
  let html = drawer_html(with_problems_tab(problems_model(list~)))
  // The row of the warning on line 14: the word, the message, the source and
  // the line.
  assert_true(
    html.contains(
      "aria-label=\"Warning: The requirement is not in EARS form. (openspec-requirement-not-ears, line 14)\"",
    ),
  )
  // Each severity has an icon with a label for assistive technology, and its
  // own class.
  for
    severity in (
      [("Error", "error"), ("Warning", "warning"), ("Info", "info")] :
      Array[(String, String)]) {
    let (word, name) = severity
    assert_true(html.contains("role=\"img\" aria-label=\"\{word}\""))
    assert_true(html.contains("mc-problems-sev mc-problems-sev-\{name}"))
  }
  // Each severity has a different shape: the three icons are different.
  let shape = (severity : @app.WireFindingSeverity) => {
    @assets.decorative_icon(problem_severity_icon(severity), size=Sm).render_to_string()
  }
  assert_true(shape(Error) != shape(Warning))
  assert_true(shape(Warning) != shape(Info))
  assert_true(shape(Error) != shape(Info))
  // Each count of the toggles has the word of its severity next to its icon.
  let toggles = html_part(html, "aria-label=\"Problem severities\"", "</div>")
  for
    toggle in (
      [("Errors", "error", 1), ("Warnings", "warning", 2), ("Infos", "info", 1)] :
      Array[(String, String, Int32)]) {
    let (word, name, count) = toggle
    let part = html_part(toggles, "mc-problems-sev-\{name}", "</button>")
    assert_true(part.contains("<span>\{word}</span>"))
    assert_true(
      part.contains("<span class=\"mc-problems-count\">\{count}</span>"),
    )
  }
  assert_eq(count_of(toggles, "aria-pressed=\"true\""), 3)
}

///|
test "the toggles and the header counts follow the filters only for the rows" {
  let model = with_problems_tab(problems_model(list=running_example()))
  let filtered = apply_msgs(model, [
    ProblemsSeverityToggled(Warning),
    ProblemsQueryChanged("no-such-rule"),
  ])
  let html = drawer_html(filtered)
  // One group stays, and the toggles keep the numbers of the workspace.
  assert_eq(count_of(html, "class=\"mc-problems-group\""), 1)
  let toggles = html_part(html, "aria-label=\"Problem severities\"", "</div>")
  assert_eq(count_of(toggles, "aria-pressed=\"true\""), 2)
  assert_eq(count_of(toggles, "aria-pressed=\"false\""), 1)
  assert_true(
    html_part(toggles, "mc-problems-sev-warning", "</button>").contains(
      "<span class=\"mc-problems-count\">2</span>",
    ),
  )
  assert_true(html.contains("value=\"no-such-rule\""))
}

///|
test "Collapse one group: its rows are not in the page, and its header shows the number" {
  let model = with_problems_tab(problems_model(list=running_example()))
  let collapsed = apply_msgs(model, [
    ProblemsGroupCollapseSet(Configuration(path=example_config), true),
  ])
  let html = drawer_html(collapsed)
  let header = tags_with(html, "id=\"mc-problems-group-0\"")
  assert_eq(header.length(), 1)
  assert_true(header[0].contains("aria-expanded=\"false\""))
  assert_true(
    html_part(html, "id=\"mc-problems-group-0\"", "</div>").contains(
      "<span class=\"mc-problems-group-count\">1</span>",
    ),
  )
  assert_false(html.contains("id=\"mc-problems-row-0-0\""))
  // The other groups stay expanded.
  assert_true(html.contains("id=\"mc-problems-row-1-0\""))
  assert_true(html.contains("id=\"mc-problems-row-2-0\""))
  assert_eq(count_of(html, "aria-expanded=\"true\""), 2)
}

///|
test "the problem list is a tree with one tab stop, and a selected row says so" {
  let model = with_problems_tab(problems_model(list=running_example()))
  let html = drawer_html(model)
  let having = (tags : Array[String], marker : String) => {
    tags.filter(tag => tag.contains(marker)).length()
  }
  assert_eq(tags_with(html, "role=\"tree\"").length(), 1)
  assert_eq(tags_with(html, "class=\"mc-problems-rows\"").length(), 3)
  assert_eq(
    having(tags_with(html, "class=\"mc-problems-rows\""), "role=\"group\""),
    3,
  )
  let items = tags_with(html, "role=\"treeitem\"")
  assert_eq(items.length(), 6)
  assert_eq(having(items, "aria-level=\"1\""), 3)
  assert_eq(having(items, "aria-level=\"2\""), 3)
  // One tab stop: the first header. Each other item gets the focus only from
  // a key of the list.
  assert_eq(having(items, "tabindex=\"0\""), 1)
  assert_eq(having(items, "tabindex=\"-1\""), 5)
  assert_true(items[0].contains("tabindex=\"0\""))
  assert_true(items[0].contains("id=\"mc-problems-group-0\""))
  assert_eq(having(items, "aria-selected=\"true\""), 0)
  // The next problem is selected, and its row has the tab stop.
  let selected = apply_msgs(model, [ActionChosen(GoToNextProblem)])
  let items = tags_with(drawer_html(selected), "role=\"treeitem\"")
  let chosen = items.filter(tag => tag.contains("aria-selected=\"true\""))
  assert_eq(chosen.length(), 1)
  assert_true(chosen[0].contains("tabindex=\"0\""))
  assert_true(chosen[0].contains("class=\"mc-problems-row selected"))
  assert_true(chosen[0].contains("id=\"mc-problems-row-0-0\""))
  assert_eq(having(items, "tabindex=\"0\""), 1)
}

///|
test "Configuration problem: the row is text, and a row with a destination says where it opens" {
  let list = example_with(
    make_problem(
      Error,
      Configuration,
      Configuration(path="settings.toml"),
      "The file is not valid TOML.",
    ),
  )
  let html = drawer_html(with_problems_tab(problems_model(list~)))
  let row = (message : String) => {
    let tags = tags_with(html, "aria-label=\"Error: \{message}")
    tags.get(0).unwrap_or("")
  }
  let config = row("The file is not valid TOML.")
  assert_true(config.contains("role=\"treeitem\""))
  assert_true(config.contains("class=\"mc-problems-row\""))
  assert_false(config.contains("mc-problems-row-link"))
  assert_false(config.contains("title="))
  // The problem of the rule plan opens the `Rules` view, and a document of
  // the live change opens in Review.
  let plan = row("The setting `validation.rules.no-such-rule` names no rule.")
  assert_true(plan.contains("mc-problems-row-link"))
  assert_true(plan.contains("title=\"Open the Rules view\""))
  assert_true(
    html_part(html, "aria-label=\"Warning: The requirement", ">").contains(
      "title=\"Open in Review\"",
    ),
  )
  // A workflow problem renders as a link with its workflow source label and
  // the workflow view title.
  let wf_list = example_with(
    make_problem(
      Error,
      Workflow(code=NotUsable),
      PolicyFile(path=".mission-control/workflows/cycle.yaml"),
      "The workflow chain has a cycle.",
    ),
  )
  let wf_html = drawer_html(with_problems_tab(problems_model(list=wf_list)))
  let wf_tags = tags_with(
    wf_html, "aria-label=\"Error: The workflow chain has a cycle. (workflow-not-usable)\"",
  )
  let wf_row = wf_tags.get(0).unwrap_or("")
  assert_true(wf_row.contains("mc-problems-row-link"))
  assert_true(wf_row.contains("title=\"Open the workflow view\""))
  assert_true(wf_html.contains("workflow-not-usable"))
}

///|
test "Clean workspace: one line, and the status bar shows 0 errors and 0 warnings" {
  let list = @app.WorkspaceProblems::of_all(workspace=make_ws_id(1), problems=[])
  let model = with_problems_tab(problems_model(list~))
  let html = drawer_html(model)
  assert_true(html.contains("No problems in this workspace."))
  assert_true(html.contains("data-problems-state=\"clean\""))
  assert_false(html.contains("id=\"mc-problems-tree\""))
  assert_false(html.contains("id=\"mc-problems-retry\""))
  let status = status_html(model)
  assert_true(status.contains("aria-label=\"Problems: 0 errors, 0 warnings\""))
  assert_eq(count_of(status, "<span class=\"mc-problems-count\">0</span>"), 2)
}

///|
test "Filters hide each problem: the tab names the filters and has Clear filters" {
  let model = with_problems_tab(problems_model(list=running_example()))
  let filtered = apply_msgs(model, [ProblemsQueryChanged("zzz")])
  let html = drawer_html(filtered)
  assert_true(html.contains("No problems match the filters."))
  assert_true(html.contains("id=\"mc-problems-clear-filters\""))
  assert_true(html.contains(">Clear filters</button>"))
  assert_false(html.contains("No problems in this workspace."))
  assert_false(html.contains("id=\"mc-problems-tree\""))
  // `Clear filters` shows the three problems again.
  let cleared = apply_msgs(filtered, [ProblemsFiltersCleared])
  assert_eq(count_of(drawer_html(cleared), "class=\"mc-problems-group\""), 3)
}

///|
test "No open workspace: the tab asks for a workspace, and the control shows no number" {
  let model = with_problems_tab(connected_model())
  let html = drawer_html(model)
  assert_true(html.contains("Open a workspace to see its problems."))
  assert_false(html.contains("No problems in this workspace."))
  let status = status_html(model)
  let control = html_part(status, "id=\"mc-problems-trigger\"", "</button>")
  assert_true(
    tags_with(status, "id=\"mc-problems-trigger\"")[0].contains(
      "aria-label=\"Problems\"",
    ),
  )
  assert_true(control.contains("<span>Problems</span>"))
  assert_false(control.contains("mc-problems-count"))
  assert_false(control.contains("mc-problems-sev"))
}

///|
test "Omitted problems: the tab shows how many problems the reply has" {
  let problems : Array[@app.WireProblem] = []
  for index in 0..<1240 {
    problems.push(
      make_problem(
        Warning,
        Rule(rule="link-broken"),
        Document(path="docs/n\{index}.md"),
        "A broken link.",
      ),
    )
  }
  let list = @app.WorkspaceProblems::of_all(
    workspace=make_ws_id(1),
    problems=ReadOnlyArray::from_array(problems),
  )
  let model = apply_msgs(with_problems_tab(problems_model(list~)), [
    ProblemsSeverityToggled(Warning),
  ])
  let html = drawer_html(model)
  assert_true(
    html.contains("Showing 1,000 of 1,240 problems. Errors show first."),
  )
  // The running example has each problem of the workspace: no such text.
  assert_false(
    drawer_html(with_problems_tab(problems_model(list=running_example()))).contains(
      "Showing",
    ),
  )
}

///|
test "First call fails: the reason and Retry, and no text of a clean workspace" {
  let loading = with_problems_tab(problems_model())
  let html = drawer_html(loading)
  assert_true(html.contains("data-problems-state=\"loading\""))
  assert_false(html.contains("No problems in this workspace."))
  let workspace = make_ws_id(1)
  let failed = apply_msgs(loading, [
    ProblemsFailed(
      workspace,
      loading.problems.generation_of(workspace),
      "The rule plan does not load.",
    ),
  ])
  let html = drawer_html(failed)
  assert_true(html.contains("The rule plan does not load."))
  assert_true(html.contains("id=\"mc-problems-retry\""))
  assert_true(html.contains(">Retry</button>"))
  assert_false(html.contains("No problems in this workspace."))
  assert_false(html.contains("id=\"mc-problems-tree\""))
  // `Retry` and `Refresh` are the action of the palette.
  assert_eq(
    drawer_actions(failed).filter(action => action is RefreshProblems).length(),
    2,
  )
  // The status bar control shows no number.
  let control = html_part(
    status_html(failed),
    "id=\"mc-problems-trigger\"",
    "</button>",
  )
  assert_false(control.contains("mc-problems-count"))
}

///|
test "Connection lost: the groups stay in view with the note Not current" {
  let model = with_problems_tab(problems_model(list=running_example()))
  assert_false(drawer_html(model).contains("Not current"))
  let lost = apply_msgs(model, [ConnectionChanged(Reconnecting)])
  let html = drawer_html(lost)
  assert_eq(count_of(html, "class=\"mc-problems-group\""), 3)
  assert_true(html.contains("<strong>Not current</strong>"))
  assert_true(html.contains(@state.problems_not_connected))
  // `Refresh` needs the connection.
  let refresh = tags_with(html, "id=\"mc-diag-refresh\"")
  assert_eq(refresh.length(), 1)
  assert_true(refresh[0].contains("aria-disabled=\"true\""))
  assert_false(
    tags_with(drawer_html(model), "id=\"mc-diag-refresh\"")[0].contains(
      "aria-disabled",
    ),
  )
  // The numbers of the status bar stay.
  assert_true(
    status_html(lost).contains("aria-label=\"Problems: 1 error, 2 warnings\""),
  )
}

///|
test "Counts of the running example: the control of the status bar ignores the filters" {
  let model = apply_msgs(problems_model(list=running_example()), [
    ProblemsSeverityToggled(Error),
  ])
  let status = status_html(model)
  let control = html_part(status, "id=\"mc-problems-trigger\"", "</button>")
  assert_true(status.contains("aria-label=\"Problems: 1 error, 2 warnings\""))
  // An error icon with the number of errors, then a warning icon with the
  // number of warnings. The control shows no number of infos.
  let errors = control.find("mc-problems-sev-error")
  let warnings = control.find("mc-problems-sev-warning")
  assert_true(errors is Some(a) && warnings is Some(b) && a < b)
  assert_eq(count_of(control, "class=\"mc-problems-count\""), 2)
  assert_true(control.contains("<span class=\"mc-problems-count\">1</span>"))
  assert_true(control.contains("<span class=\"mc-problems-count\">2</span>"))
  assert_false(control.contains("mc-problems-sev-info"))
  // The control is before the control of the diagnostics.
  let problems_at = status.find("id=\"mc-problems-trigger\"")
  let diagnostics_at = status.find("id=\"mc-diagnostics-trigger\"")
  assert_true(problems_at is Some(a) && diagnostics_at is Some(b) && a < b)
}

///|
test "the two controls of the status bar say which tab is in view, and dispatch their action" {
  let closed = problems_model(list=running_example())
  let control = (model : Model, id : String) => {
    tags_with(status_html(model), "id=\"\{id}\"").get(0).unwrap_or("")
  }
  let actions = (model : Model) => {
    sent_actions(emit => status_bar(model, emit) |> ignore).filter_map(action =>
      action)
  }
  // Closed drawer: each control shows its tab.
  assert_true(
    control(closed, "mc-problems-trigger").contains("aria-expanded=\"false\""),
  )
  assert_true(actions(closed).contains(ToggleProblems(true)))
  assert_true(actions(closed).contains(ToggleDiagnostics(true)))
  // Drawer on `Problems`: the control of the problems closes it, and the
  // control of the diagnostics shows a diagnostics tab.
  let on_problems = with_problems_tab(closed)
  assert_true(
    control(on_problems, "mc-problems-trigger").contains(
      "aria-expanded=\"true\"",
    ),
  )
  assert_true(
    control(on_problems, "mc-diagnostics-trigger").contains(
      "aria-expanded=\"false\"",
    ),
  )
  assert_true(actions(on_problems).contains(ToggleProblems(false)))
  assert_true(actions(on_problems).contains(ToggleDiagnostics(true)))
  // Drawer on `Events`: the reverse.
  let on_events = apply_msgs(closed, [ActionChosen(ToggleDiagnostics(true))])
  assert_true(
    control(on_events, "mc-problems-trigger").contains(
      "aria-expanded=\"false\"",
    ),
  )
  assert_true(
    control(on_events, "mc-diagnostics-trigger").contains(
      "aria-expanded=\"true\"",
    ),
  )
  assert_true(actions(on_events).contains(ToggleProblems(true)))
  assert_true(actions(on_events).contains(ToggleDiagnostics(false)))
}

///|
test "the palette shows F8 and Shift+F8 next to the problem entries" {
  let model = apply_msgs(problems_model(list=running_example()), [
    PaletteOpened,
    PaletteTyped("problem"),
  ])
  let html = palette(model, @cmd.Emit(_ => @cmd.none), mac=false).render_to_string()
  assert_true(html.contains("Show Problems"))
  assert_true(html.contains("Go to Next Problem"))
  assert_true(html.contains("Go to Previous Problem"))
  assert_true(html.contains("Refresh Problems"))
  assert_true(html.contains("aria-keyshortcuts=\"F8\""))
  assert_true(html.contains("aria-keyshortcuts=\"Shift+F8\""))
}
