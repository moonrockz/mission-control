// The `Problems` tab of the bottom drawer: the scenarios of `app/problems`,
// `app/diagnostics` and `app/command-palette` of `add-problems-panel` that are
// about the state of the UI.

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
/// The id of the live change of the running example.
let example_change : String = "urn:mc:intent:add-status-11111111"

///|
/// A problem for a test.
fn problem(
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
/// The rule plan problem of the running example.
fn plan_problem() -> @app.WireProblem raise {
  problem(
    Error,
    RulePlan,
    Configuration(path=example_config),
    "The setting `validation.rules.no-such-rule` names no rule.",
  )
}

///|
/// The Prose Term Audit problem of the running example.
fn audit_problem() -> @app.WireProblem raise {
  problem(
    Warning,
    TermAudit,
    Document(path=example_proposal),
    "Use `Requirements specification` in place of `Spec Delta`.",
  )
}

///|
/// The rule finding of the running example, on line 14.
fn ears_problem() -> @app.WireProblem raise {
  problem(
    Warning,
    Rule(rule="openspec-requirement-not-ears"),
    Document(path=example_spec),
    "The requirement is not in EARS form.",
    line=14,
  )
}

///|
/// The three problems of the running example.
fn running_example(
  workspace : @app.WorkspaceId,
) -> @app.WorkspaceProblems raise {
  @app.WorkspaceProblems::of_all(workspace~, problems=[
    plan_problem(),
    audit_problem(),
    ears_problem(),
  ])
}

///|
/// A warning of a rule for a document, with no line.
fn doc_warning(path : String, rule : String) -> @app.WireProblem raise {
  problem(Warning, Rule(rule~), Document(path~), "A finding of \{rule}.")
}

///|
/// A problem and its number among the equal problems of a list.
fn key_of(problem : @app.WireProblem, occurrence~ : Int32 = 0) -> ProblemKey {
  { problem, occurrence, }
}

///|
/// The groups of a list with each toggle on, no text filter and no collapsed
/// group.
fn all_groups(
  problems : ReadOnlyArray[@app.WireProblem],
) -> ReadOnlyArray[ProblemGroup] {
  problem_groups(problems, SeverityFilter(), "", [])
}

///|
/// The headers of the groups, in the order of the list.
fn group_labels(groups : ReadOnlyArray[ProblemGroup]) -> Array[String] {
  groups.iter().map(group => group.label()).collect()
}

///|
/// The problems of the rows of a group, in the order of the group.
fn row_problems(group : ProblemGroup) -> Array[@app.WireProblem] {
  group.rows.iter().map(row => row.problem).collect()
}

///|
/// A document of a reading packet or of the current specifications.
fn packet_document(
  step : Int32,
  role : @app.WireArtifactRole,
  path : String,
) -> @app.WirePacketDocument {
  {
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
}

///|
/// The intent of the running example: the live change `add-status` with its
/// proposal and its specification, and one current specification.
fn problems_intent(workspace : @app.WorkspaceId) -> @app.WorkspaceIntent {
  {
    workspace,
    items: [
      {
        id: example_change,
        slug: "add-status",
        title: "Add status",
        adapter: @app.AdapterId::openspec(),
        stage: "implement",
        status: Active,
        origin_path: "openspec/changes/add-status",
        task_progress: { completed: 0, total: 0, },
        packet: {
          documents: [
            packet_document(1, Proposal, example_proposal),
            packet_document(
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
    specs: [
      packet_document(
        1,
        RequirementsSpecification(@app.WireSpecificationBaseline::Current),
        "openspec/specs/app/status/spec.md",
      ),
    ],
    diagnostics: [],
  }
}

///|
/// A Knowledge Base with the document `docs/guides/flow.md`.
fn problems_kb(workspace : @app.WorkspaceId) -> @app.WorkspaceKnowledge raise {
  let guides : @app.BundleSource = {
    id: @app.SourceId("urn:mc:src:guides-11111111"),
    name: @app.SourceName("guides"),
    kind: Folder,
    container: Workspace,
    location: Subpath(@app.TreePath("docs/guides")),
    path: "/code/research/docs/guides",
    access: ReadWrite,
    status: Available,
    found_by: [@app.StrategyId::declared()],
  }
  let flow : @app.WireKnowledgeDocument = {
    id: "flow",
    bundle_id: guides.id,
    bundle_name: guides.name,
    bundle_path: "/flow.md",
    title: "Flow",
    summary: "",
    kind: Document,
    concept_type: None,
    declared_type: None,
    builtin_type: None,
    status: None,
    trust_tier: Unverified,
    tags: [],
    stale_after: None,
    body_lines: ["Text"],
    source_lines: ["Text"],
    headings: [],
    outgoing_links: [],
    incoming_links: [],
  }
  {
    workspace,
    bundles: [
      { source: guides, title: "Guides", description: "", document_count: 1, },
    ],
    documents: [flow],
    problems: [],
  }
}

///|
/// A view of the project `research` with its workspace `main` open, the
/// drawer closed, and the intent and the Knowledge Base of the running example.
/// With `list`, the server answered `list_workspace_problems` with it.
fn problems_view(
  list? : @app.WorkspaceProblems,
) -> (TestView, @app.WorkspaceId) raise {
  let view = connected_view()
  let p1 = project(1, "/code/research")
  let w1 = sample_workspace(1, "main", "/code/research", branch="main")
  view.send(HashChanged(ProjectRoute(p1.id)))
  view.reply("open_project", p1)
  view.reply(
    "list_workspaces",
    @app.ProjectWorkspaces::Populated(@app.WorkspaceSet([w1], default_id=w1.id)),
  )
  view.reply("list_workspace_intent", problems_intent(w1.id))
  view.send(ActionChosen(SetPerspective(Knowledge)))
  view.send(ActionChosen(SetKnowledgeView(KnowledgeBase)))
  view.reply("list_workspace_knowledge", problems_kb(w1.id))
  view.send(ActionChosen(SetPerspective(Plan)))
  view.send(ActionChosen(ToggleProblems(true)))
  view.send(ActionChosen(ToggleProblems(false)))
  if list is Some(list) {
    view.reply("list_workspace_problems", list)
  }
  view.take_page() |> ignore
  (view, w1.id)
}

///|
/// The view of the running example, with the three problems loaded.
fn example_view() -> (TestView, @app.WorkspaceId) raise {
  problems_view(list=running_example(ws_id(1)))
}

///|
/// The number of calls of `list_workspace_problems` that have no answer.
fn TestView::problem_calls(self : TestView) -> Int32 {
  self
  .waiting()
  .iter()
  .filter(route => route == "app:list_workspace_problems")
  .count()
}

///|
/// The groups of the tab of the view.
fn TestView::groups(self : TestView) -> ReadOnlyArray[ProblemGroup] {
  self.model.active_problem_groups()
}

///|
test "Groups of the running example: one group for each subject, with the row of line 14" {
  let groups = all_groups(running_example(ws_id(1)).problems)
  assert_eq(group_labels(groups), [
    example_config, example_proposal, example_spec,
  ])
  assert_eq(row_problems(groups[2]), [ears_problem()])
  let row = groups[2].rows[0].problem
  assert_eq(problem_severity_label(row.severity), "Warning")
  assert_eq(problem_source_label(row.source), "openspec-requirement-not-ears")
  assert_eq(row.line.map(problem_line_label), Some("Ln 14"))
  assert_eq(problem_source_label(RulePlan), "Rule plan")
  assert_eq(problem_source_label(Configuration), "Configuration")
  assert_eq(problem_source_label(TermAudit), "Prose Term Audit")
}

///|
test "Group with an error comes first" {
  let groups = all_groups([
    doc_warning("docs/a.md", "link-broken"),
    problem(
      Error,
      Rule(rule="link-broken"),
      Document(path="docs/z.md"),
      "Broken.",
    ),
  ])
  assert_eq(group_labels(groups), ["docs/z.md", "docs/a.md"])
  assert_eq(groups[0].severity(), Error)
  assert_eq(groups[1].severity(), Warning)
}

///|
test "Filter changes the class of a group" {
  let problems : ReadOnlyArray[@app.WireProblem] = [
    doc_warning("docs/a.md", "link-broken"),
    problem(
      Error,
      Rule(rule="link-broken"),
      Document(path="docs/z.md"),
      "Broken.",
    ),
    doc_warning("docs/z.md", "frontmatter-missing"),
  ]
  assert_eq(group_labels(all_groups(problems)), ["docs/z.md", "docs/a.md"])
  let without_errors = problem_groups(
    problems,
    SeverityFilter(errors=false),
    "",
    [],
  )
  assert_eq(group_labels(without_errors), ["docs/a.md", "docs/z.md"])
}

///|
test "groups of one class are in the order of the text without case, then with case, then of the kind" {
  let groups = all_groups([
    doc_warning("docs/b.md", "link-broken"),
    doc_warning("Docs/c.md", "link-broken"),
    doc_warning("docs/a.md", "link-broken"),
    doc_warning("Docs/a.md", "link-broken"),
    problem(Warning, RulePlan, PolicyFile(path="docs/a.md"), "A policy."),
    problem(Info, RulePlan, Configuration(path="a.toml"), "A note."),
  ])
  assert_eq(groups.iter().map(group => group.subject).collect(), [
    Document(path="Docs/a.md"),
    PolicyFile(path="docs/a.md"),
    Document(path="docs/a.md"),
    Document(path="docs/b.md"),
    Document(path="Docs/c.md"),
    Configuration(path="a.toml"),
  ])
}

///|
test "Two rows with the same line and severity" {
  let broken = doc_warning("docs/a.md", "link-broken")
  let missing = doc_warning("docs/a.md", "frontmatter-missing")
  let on_line = problem(
    Error,
    Rule(rule="link-broken"),
    Document(path="docs/a.md"),
    "Broken on a line.",
    line=3,
  )
  let groups = all_groups([on_line, broken, missing])
  assert_eq(groups.length(), 1)
  // A row without a line is first, then the rows by line.
  assert_eq(row_problems(groups[0]), [missing, broken, on_line])
}

///|
test "two equal findings of one document are two rows with different keys" {
  let twice = doc_warning("docs/a.md", "link-broken")
  let groups = all_groups([twice, twice])
  assert_eq(groups[0].rows.iter().collect(), [
    key_of(twice),
    key_of(twice, occurrence=1),
  ])
  assert_eq(problem_keys([twice, twice]).iter().collect(), [
    key_of(twice),
    key_of(twice, occurrence=1),
  ])
  assert_eq(
    tree_place_of(groups, ProblemRow(key_of(twice, occurrence=1))),
    Some(RowAt(0, 1)),
  )
}

///|
test "Only errors" {
  let (view, _) = example_view()
  view.send(ProblemsSeverityToggled(Warning))
  view.send(ProblemsSeverityToggled(Info))
  assert_eq(
    view.model.problems.severities,
    SeverityFilter(warnings=false, infos=false),
  )
  assert_eq(group_labels(view.groups()), [example_config])
  // The toggle comes back on.
  view.send(ProblemsSeverityToggled(Warning))
  assert_eq(group_labels(view.groups()), [
    example_config, example_proposal, example_spec,
  ])
}

///|
test "Text of a rule" {
  let (view, _) = example_view()
  view.send(ProblemsQueryChanged("EARS"))
  assert_eq(matching_problems(view.groups()), [key_of(ears_problem())])
  // The text is in the source, the message or the subject, without case.
  view.send(ProblemsQueryChanged("  prose term  "))
  assert_eq(matching_problems(view.groups()), [key_of(audit_problem())])
  view.send(ProblemsQueryChanged("MISSION-control"))
  assert_eq(matching_problems(view.groups()), [key_of(plan_problem())])
  view.send(ProblemsQueryChanged("in ears"))
  assert_eq(matching_problems(view.groups()), [key_of(ears_problem())])
  // The text is one text, not a list of words.
  view.send(ProblemsQueryChanged("ears requirement"))
  assert_eq(matching_problems(view.groups()), [])
  // A text of spaces is no filter.
  view.send(ProblemsQueryChanged("   "))
  assert_eq(view.groups().length(), 3)
  assert_false(view.model.problems.has_filter())
}

///|
test "Counts do not follow the text filter" {
  let (view, _) = example_view()
  let counts = () => view.model.active_problems().map(list => list.counts)
  let before = counts()
  assert_eq(before.map(c => (c.errors, c.warnings, c.infos)), Some((1, 2, 0)))
  view.send(ProblemsQueryChanged("EARS"))
  view.send(ProblemsSeverityToggled(Error))
  assert_eq(counts(), before)
}

///|
test "Collapse one group" {
  let (view, _) = example_view()
  let config : @app.WireFindingSubject = Configuration(path=example_config)
  view.send(ProblemsGroupCollapseSet(config, true))
  let groups = view.groups()
  assert_eq(groups.iter().map(group => group.collapsed).collect(), [
    true, false, false,
  ])
  // The header keeps the number of the matching problems of the group.
  assert_eq(groups[0].rows.length(), 1)
  assert_eq(visible_tree_items(groups), [
    GroupHeader(config),
    GroupHeader(Document(path=example_proposal)),
    ProblemRow(key_of(audit_problem())),
    GroupHeader(Document(path=example_spec)),
    ProblemRow(key_of(ears_problem())),
  ])
  // The header keeps the focus.
  assert_eq(view.take_page(), [Focus(ProblemsTreeItemAt(HeaderAt(0)))])
  view.send(ProblemsGroupCollapseSet(config, false))
  assert_false(view.groups()[0].collapsed)
}

///|
test "Collapse all collapses each group, and the tab stop goes to the header" {
  let (view, _) = example_view()
  view.send(ProblemsFocusMoved(ProblemRow(key_of(ears_problem()))))
  view.send(ProblemsAllCollapsed)
  assert_eq(view.groups().iter().map(group => group.collapsed).collect(), [
    true, true, true,
  ])
  assert_eq(
    tree_tab_stop(view.groups(), view.model.problems.focus),
    Some(GroupHeader(Document(path=example_spec))),
  )
  // A collapsed group has the same rows.
  assert_eq(matching_problems(view.groups()).length(), 3)
}

///|
test "Next from the last problem" {
  let groups = all_groups(running_example(ws_id(1)).problems)
  let first = key_of(plan_problem())
  let second = key_of(audit_problem())
  let last = key_of(ears_problem())
  assert_eq(next_problem(groups, Some(first)), Some(second))
  assert_eq(next_problem(groups, Some(last)), Some(first))
  assert_eq(previous_problem(groups, Some(first)), Some(last))
  assert_eq(previous_problem(groups, Some(last)), Some(second))
}

///|
test "No selection" {
  let groups = all_groups(running_example(ws_id(1)).problems)
  assert_eq(next_problem(groups, None), Some(key_of(plan_problem())))
  assert_eq(previous_problem(groups, None), Some(key_of(ears_problem())))
  // A selection that the filters hide is no selection.
  let hidden = key_of(doc_warning("docs/gone.md", "link-broken"))
  assert_eq(next_problem(groups, Some(hidden)), Some(key_of(plan_problem())))
  assert_eq(
    previous_problem(groups, Some(hidden)),
    Some(key_of(ears_problem())),
  )
  assert_eq(next_problem([], None), None)
  assert_eq(previous_problem([], None), None)
}

///|
test "Move and collapse with the keyboard" {
  let (view, _) = example_view()
  let config : @app.WireFindingSubject = Configuration(path=example_config)
  let row = ProblemsTreeItem::ProblemRow(key_of(plan_problem()))
  // The first header has the tab stop of a list that the user did not use.
  assert_eq(
    tree_tab_stop(view.groups(), view.model.problems.focus),
    Some(GroupHeader(config)),
  )
  guard problems_tree_key(view.groups(), GroupHeader(config), key="ArrowDown")
    is Some(down) else {
    fail("ArrowDown does nothing on the first header")
  }
  view.send(down.msg())
  assert_eq(view.model.problems.focus, Some(row))
  assert_eq(view.take_page(), [Focus(ProblemsTreeItemAt(RowAt(0, 0)))])
  guard problems_tree_key(view.groups(), row, key="ArrowLeft") is Some(left) else {
    fail("ArrowLeft does nothing on a row")
  }
  view.send(left.msg())
  assert_true(view.groups()[0].collapsed)
  assert_eq(view.model.problems.focus, Some(GroupHeader(config)))
  assert_eq(view.take_page(), [Focus(ProblemsTreeItemAt(HeaderAt(0)))])
  // `ArrowRight` expands the group, and then goes to its first row.
  assert_eq(
    problems_tree_key(view.groups(), GroupHeader(config), key="ArrowRight"),
    Some(SetCollapsed(config, false)),
  )
  view.send(ProblemsGroupCollapseSet(config, false))
  assert_eq(
    problems_tree_key(view.groups(), GroupHeader(config), key="ArrowRight"),
    Some(MoveFocus(row)),
  )
}

///|
test "Collapsed group in the middle" {
  let proposal : @app.WireFindingSubject = Document(path=example_proposal)
  let spec : @app.WireFindingSubject = Document(path=example_spec)
  let groups = problem_groups(
    running_example(ws_id(1)).problems,
    SeverityFilter(),
    "",
    [proposal],
  )
  assert_eq(
    problems_tree_key(groups, GroupHeader(proposal), key="ArrowDown"),
    Some(MoveFocus(GroupHeader(spec))),
  )
  // `ArrowUp` goes to the row of the group before it.
  assert_eq(
    problems_tree_key(groups, GroupHeader(proposal), key="ArrowUp"),
    Some(MoveFocus(ProblemRow(key_of(plan_problem())))),
  )
}

///|
test "Home, End and Enter in the problem list, and a key at the end of the list" {
  let groups = all_groups(running_example(ws_id(1)).problems)
  let config : @app.WireFindingSubject = Configuration(path=example_config)
  let last = ProblemsTreeItem::ProblemRow(key_of(ears_problem()))
  assert_eq(
    problems_tree_key(groups, GroupHeader(config), key="End"),
    Some(MoveFocus(last)),
  )
  assert_eq(
    problems_tree_key(groups, last, key="Home"),
    Some(MoveFocus(GroupHeader(config))),
  )
  assert_eq(
    problems_tree_key(groups, GroupHeader(config), key="Enter"),
    Some(SetCollapsed(config, true)),
  )
  assert_eq(
    problems_tree_key(groups, last, key="Enter"),
    Some(Activate(key_of(ears_problem()))),
  )
  // No item is after the last one, and no item is before the first one.
  assert_eq(problems_tree_key(groups, last, key="ArrowDown"), None)
  assert_eq(problems_tree_key(groups, GroupHeader(config), key="ArrowUp"), None)
  assert_eq(problems_tree_key(groups, GroupHeader(config), key="Home"), None)
  assert_eq(problems_tree_key(groups, last, key="ArrowRight"), None)
  assert_eq(problems_tree_key(groups, last, key="a"), None)
  // An item that is not in the list has no key.
  assert_eq(
    problems_tree_key(
      groups,
      GroupHeader(Document(path="docs/gone.md")),
      key="ArrowDown",
    ),
    None,
  )
}

///|
test "Workspace opens" {
  let (view, workspace) = problems_view()
  // The drawer is closed, and the UI asked for the list with the analysis.
  assert_false(view.model.diagnostics.open)
  assert_eq(view.problem_calls(), 1)
  assert_eq(view.model.active_problems_load(), Some(Loading))
  assert_eq(view.model.active_problems(), None)
  let list = running_example(workspace)
  view.reply("list_workspace_problems", list)
  assert_eq(view.model.active_problems_load(), Some(Ready(list)))
  assert_eq(
    view.model.active_problems().map(list => list.counts.errors),
    Some(1),
  )
  assert_eq(
    view.model.active_problems().map(list => list.counts.warnings),
    Some(2),
  )
  assert_eq(view.problem_calls(), 0)
}

///|
test "Timer only with the tab in view" {
  let (view, _) = example_view()
  view.send(ActionChosen(ToggleDiagnostics(true)))
  assert_eq(view.model.diagnostics.tab, EventStream)
  assert_false(view.model.problems_timer_on())
  // A timer message that is late does nothing.
  view.send(ProblemsRefreshDue)
  assert_eq(view.problem_calls(), 0)
  view.send(DiagnosticsTabChosen(Problems))
  assert_true(view.model.problems_timer_on())
  // The list is current, so the tab starts no call when it comes into view.
  assert_eq(view.problem_calls(), 0)
  view.send(ProblemsRefreshDue)
  assert_eq(view.problem_calls(), 1)
}

///|
test "Closed drawer" {
  let (view, _) = example_view()
  let before = view.model.active_problems_load()
  assert_false(view.model.diagnostics.open)
  assert_false(view.model.problems_timer_on())
  view.send(ProblemsRefreshDue)
  assert_eq(view.problem_calls(), 0)
  assert_eq(view.model.active_problems_load(), before)
}

///|
test "the timer is off for a hidden page, with no connection and with no workspace" {
  let (view, _) = example_view()
  view.send(ActionChosen(ToggleProblems(true)))
  assert_true(view.model.problems_timer_on())
  view.send(PageVisibilityChanged(PageHidden))
  assert_false(view.model.problems_timer_on())
  view.send(ProblemsRefreshDue)
  assert_eq(view.problem_calls(), 0)
  view.send(PageVisibilityChanged(PageVisible))
  assert_true(view.model.problems_timer_on())
  view.send(ConnectionChanged(Reconnecting))
  assert_false(view.model.problems_timer_on())
  // No project is open: the tab has no workspace.
  let home = connected_view()
  home.send(ActionChosen(ToggleProblems(true)))
  assert_true(home.model.diagnostics.shows_problems())
  assert_false(home.model.problems_timer_on())
  assert_eq(home.model.active_problems_load(), None)
  assert_eq(home.problem_calls(), 0)
}

///|
test "List stays during a refresh" {
  let (view, workspace) = example_view()
  let list = running_example(workspace)
  let config : @app.WireFindingSubject = Configuration(path=example_config)
  view.send(ActionChosen(ToggleProblems(true)))
  view.send(ProblemActivated(key_of(audit_problem())))
  view.send(ProblemsGroupCollapseSet(config, true))
  let groups = view.groups()
  let state = view.model.problems
  view.send(ProblemsRefreshDue)
  assert_eq(view.problem_calls(), 1)
  assert_eq(view.model.active_problems_load(), Some(Refreshing(list)))
  assert_eq(view.groups(), groups)
  assert_eq(view.model.problems.selected, state.selected)
  assert_eq(view.model.problems.collapsed, state.collapsed)
  // The reply has the same problems, and the user loses nothing.
  view.reply("list_workspace_problems", list)
  assert_eq(view.model.active_problems_load(), Some(Ready(list)))
  assert_eq(view.groups(), groups)
  assert_eq(view.model.problems.selected, Some(key_of(audit_problem())))
  assert_eq(view.model.problems.collapsed, [config])
}

///|
test "Timer during a call" {
  let (view, _) = example_view()
  view.send(ActionChosen(ToggleProblems(true)))
  view.send(ProblemsRefreshDue)
  assert_eq(view.problem_calls(), 1)
  // 30 seconds later the call has no answer yet.
  view.send(ProblemsRefreshDue)
  assert_eq(view.problem_calls(), 1)
  // The first call of a workspace also stops the timer.
  let (loading, _) = problems_view()
  loading.send(ActionChosen(ToggleProblems(true)))
  loading.send(ProblemsRefreshDue)
  assert_eq(loading.problem_calls(), 1)
}

///|
test "Old reply after a new reply" {
  let (view, workspace) = example_view()
  view.send(ActionChosen(ToggleProblems(true)))
  view.send(ProblemsRefreshDue)
  // The UI reloads the analysis of the workspace, and starts a second call.
  view.send(OpenSettingsTab(Mounts))
  assert_eq(view.problem_calls(), 2)
  let first = view.take("list_workspace_problems")
  let second = view.take("list_workspace_problems")
  let two = @app.WorkspaceProblems::of_all(workspace~, problems=[
    plan_problem(),
    audit_problem(),
  ])
  (second.success)(two.to_json().stringify())
  assert_eq(view.model.active_problems_load(), Some(Ready(two)))
  (first.success)(running_example(workspace).to_json().stringify())
  assert_eq(view.model.active_problems_load(), Some(Ready(two)))
  assert_eq(matching_problems(view.groups()).length(), 2)
}

///|
test "a failure of an older call does not replace the list of a newer call" {
  let (view, workspace) = example_view()
  view.send(ActionChosen(RefreshProblems))
  view.send(ActionChosen(RefreshProblems))
  let first = view.take("list_workspace_problems")
  let second = view.take("list_workspace_problems")
  (second.success)(running_example(workspace).to_json().stringify())
  (first.failure)("scoring error")
  assert_eq(
    view.model.active_problems_load(),
    Some(Ready(running_example(workspace))),
  )
}

///|
test "a reply removes the selection and the collapsed group that the new list does not have" {
  let (view, workspace) = example_view()
  let spec : @app.WireFindingSubject = Document(path=example_spec)
  view.send(ActionChosen(ToggleProblems(true)))
  view.send(ProblemActivated(key_of(ears_problem())))
  view.send(ProblemsGroupCollapseSet(spec, true))
  view.send(ProblemsGroupCollapseSet(Configuration(path=example_config), true))
  view.send(ActionChosen(RefreshProblems))
  // The user corrected the requirement.
  view.reply(
    "list_workspace_problems",
    @app.WorkspaceProblems::of_all(workspace~, problems=[
      plan_problem(),
      audit_problem(),
    ]),
  )
  assert_eq(view.model.problems.selected, None)
  assert_eq(view.model.problems.collapsed, [Configuration(path=example_config)])
  assert_eq(
    view.model.problems.focus,
    Some(GroupHeader(Configuration(path=example_config))),
  )
}

///|
test "First call fails" {
  let (view, workspace) = problems_view()
  view.send(ActionChosen(ToggleProblems(true)))
  view.refuse("list_workspace_problems", "The rule plan does not load.")
  assert_eq(
    view.model.active_problems_load(),
    Some(Failed("The rule plan does not load.")),
  )
  // The UI has no list: the tab shows no text of a clean workspace, and the
  // status bar shows no number.
  assert_eq(view.model.active_problems(), None)
  assert_eq(view.groups().length(), 0)
  // The timer tries again, and so does `Retry`.
  view.send(ActionChosen(RefreshProblems))
  assert_eq(view.model.active_problems_load(), Some(Loading))
  view.reply("list_workspace_problems", running_example(workspace))
  assert_eq(view.groups().length(), 3)
}

///|
test "a call that fails with a list in view keeps the list, and it is not current" {
  let (view, workspace) = example_view()
  let list = running_example(workspace)
  view.send(ActionChosen(ToggleProblems(true)))
  view.send(DiagnosticsRefreshRequested)
  assert_eq(view.model.active_problems_load(), Some(Refreshing(list)))
  view.refuse("list_workspace_problems", "The rule plan does not load.")
  assert_eq(
    view.model.active_problems_load(),
    Some(NotCurrent(list, reason="The rule plan does not load.")),
  )
  assert_eq(view.groups().length(), 3)
  // The next timed call tries again.
  view.send(ProblemsRefreshDue)
  assert_eq(view.model.active_problems_load(), Some(Refreshing(list)))
}

///|
test "Connection lost" {
  let (view, workspace) = example_view()
  let list = running_example(workspace)
  view.send(ActionChosen(ToggleProblems(true)))
  view.send(ConnectionChanged(Reconnecting))
  assert_eq(
    view.model.active_problems_load(),
    Some(NotCurrent(list, reason=problems_not_connected)),
  )
  assert_eq(view.groups().length(), 3)
  assert_false(view.model.problems_timer_on())
  view.send(ProblemsRefreshDue)
  assert_eq(view.problem_calls(), 0)
  // `Refresh` needs the connection.
  assert_false(RefreshProblems.enabled(view.model))
  view.send(ActionChosen(RefreshProblems))
  assert_eq(view.problem_calls(), 0)
}

///|
test "a first call that the connection loses leaves no list and no state" {
  let (view, _) = problems_view()
  assert_eq(view.model.active_problems_load(), Some(Loading))
  view.send(ConnectionChanged(Reconnecting))
  assert_eq(view.model.active_problems_load(), None)
}

///|
test "Reconnect with the drawer on Problems" {
  let (view, workspace) = example_view()
  view.send(ActionChosen(ToggleProblems(true)))
  view.send(ConnectionChanged(Reconnecting))
  view.app.calls.clear()
  view.send(ConnectionChanged(Connected))
  assert_eq(view.problem_calls(), 1)
  assert_false(view.waiting().contains("app:list_diagnostics"))
  assert_false(view.waiting().contains("app:list_activity"))
  assert_false(view.model.diagnostics.loading)
  assert_eq(
    view.model.active_problems_load(),
    Some(Refreshing(running_example(workspace))),
  )
  // The user then selects a diagnostics tab, and the tab asks for its content.
  view.send(DiagnosticsTabChosen(EventStream))
  assert_true(view.waiting().contains("app:list_diagnostics"))
  assert_true(view.model.diagnostics.loading)
  view.send(DiagnosticsTabChosen(ActivityMonitor))
  assert_true(view.waiting().contains("app:list_activity"))
}

///|
test "Reconnect with the drawer on Events" {
  let (view, _) = example_view()
  view.send(ActionChosen(ToggleDiagnostics(true)))
  view.send(ConnectionChanged(Reconnecting))
  view.app.calls.clear()
  view.send(ConnectionChanged(Connected))
  assert_true(view.waiting().contains("app:list_diagnostics"))
}

///|
test "Finding of a live change" {
  let (view, workspace) = example_view()
  view.send(ActionChosen(ToggleProblems(true)))
  view.take_page() |> ignore
  assert_eq(view.model.perspective, Plan)
  assert_eq(
    view.model.problem_destination(ears_problem()),
    ChangeDocument(item_id=example_change, doc_index=1),
  )
  view.send(ProblemActivated(key_of(ears_problem())))
  assert_eq(view.model.perspective, Review)
  assert_eq(view.model.selected_live_intent, Some(example_change))
  assert_eq(view.model.selected_live_doc, 1)
  assert_eq(view.model.read_mode, Source)
  assert_eq(
    view.model.scorecards.focused_source_line,
    Some(({ workspace, path: example_spec, }, 13)),
  )
  // The drawer stays open, and the row keeps the focus.
  assert_true(view.model.diagnostics.shows_problems())
  assert_eq(view.model.problems.selected, Some(key_of(ears_problem())))
  let page = view.take_page()
  assert_true(page.contains(ScrollToSourceLine(13)))
  assert_true(page.contains(KeepFocusOn(ProblemsTreeItemAt(RowAt(2, 0)))))
  // `Alt+Left` goes back to the perspective before.
  view.press(GoBack)
  assert_eq(view.model.perspective, Plan)
  assert_true(view.model.diagnostics.shows_problems())
}

///|
test "Prose Term Audit finding of a live change" {
  let (view, _) = example_view()
  let read_mode = view.model.read_mode
  view.send(ActionChosen(ToggleProblems(true)))
  view.send(ProblemActivated(key_of(audit_problem())))
  assert_eq(view.model.perspective, Review)
  assert_eq(view.model.selected_live_intent, Some(example_change))
  assert_eq(view.model.selected_live_doc, 0)
  assert_eq(view.model.read_mode, read_mode)
  assert_eq(view.model.scorecards.focused_source_line, None)
  assert_false(
    view.take_page().iter().any(effect => effect is ScrollToSourceLine(_)),
  )
}

///|
test "a problem of a current specification opens that specification in Review" {
  let (view, _) = example_view()
  let finding = problem(
    Warning,
    Rule(rule="openspec-requirement-not-ears"),
    Document(path="openspec/specs/app/status/spec.md"),
    "The requirement is not in EARS form.",
    line=3,
  )
  assert_eq(view.model.problem_destination(finding), SpecDocument(index=0))
  view.send(ProblemActivated(key_of(finding)))
  assert_eq(view.model.perspective, Review)
  assert_eq(view.model.live_review_target, CurrentSpecifications)
  assert_eq(view.model.selected_live_doc, 0)
  assert_eq(view.model.read_mode, Source)
}

///|
test "Knowledge Base document without a line" {
  let (view, _) = example_view()
  let finding = doc_warning("docs/guides/flow.md", "frontmatter-missing")
  let kb_read_mode = view.model.kb_read_mode
  assert_eq(
    view.model.problem_destination(finding),
    KnowledgeDocument(doc_id="flow"),
  )
  view.send(ProblemActivated(key_of(finding)))
  assert_eq(view.model.perspective, Knowledge)
  assert_eq(view.model.knowledge_view, KnowledgeBase)
  assert_eq(view.model.kb_surface, KbReader)
  assert_eq(view.model.selected_live_kb_doc, Some("flow"))
  assert_eq(view.model.kb_read_mode, kb_read_mode)
  // With a line, the reader of the Knowledge Base shows the source at it.
  let on_line = problem(
    Warning,
    Rule(rule="link-broken"),
    Document(path="docs/guides/flow.md"),
    "The link is broken.",
    line=1,
  )
  view.take_page() |> ignore
  view.send(ProblemActivated(key_of(on_line)))
  assert_eq(view.model.kb_read_mode, KbSource)
  assert_true(view.take_page().contains(ScrollToSourceLine(0)))
}

///|
test "Rule plan problem" {
  let (view, _) = example_view()
  assert_eq(
    view.model.problem_destination(plan_problem()),
    RulesView(target=Some(PolicyOnly(path="mission-control.toml"))),
  )
  view.send(ActionChosen(ToggleProblems(true)))
  view.send(ProblemActivated(key_of(plan_problem())))
  assert_eq(view.model.perspective, Knowledge)
  assert_eq(view.model.knowledge_view, Rules)
  assert_true(view.model.diagnostics.shows_problems())
  // A problem of a policy file opens the same view.
  let policy = problem(
    Error,
    Rule(rule="policy-parse"),
    PolicyFile(path="rules/decisions.rego"),
    "The policy does not parse.",
  )
  assert_eq(
    view.model.problem_destination(policy),
    RulesView(
      target=Some(
        PolicyAndRule(path="rules/decisions.rego", name="policy-parse"),
      ),
    ),
  )
}

///|
test "Workflow problem: labels, WorkflowView destination, Process State Machine navigation, and Alt+Left back" {
  // All 7 workflow codes have canonical kebab-case source labels.
  assert_eq(
    problem_source_label(Workflow(code=OverrideRefused)),
    "workflow-override-refused",
  )
  assert_eq(
    problem_source_label(Workflow(code=ChangeRefused)),
    "workflow-change-refused",
  )
  assert_eq(
    problem_source_label(Workflow(code=ChangeNotApplied)),
    "workflow-change-not-applied",
  )
  assert_eq(
    problem_source_label(Workflow(code=NameConflict)),
    "workflow-name-conflict",
  )
  assert_eq(
    problem_source_label(Workflow(code=NotUsable)),
    "workflow-not-usable",
  )
  assert_eq(
    problem_source_label(Workflow(code=PolicyNotApplied)),
    "workflow-policy-not-applied",
  )
  assert_eq(
    problem_source_label(Workflow(code=PackInvalid)),
    "workflow-pack-invalid",
  )
  assert_eq(
    problem_source_label(Workflow(code=NestedWorkflowUnknown)),
    "workflow-nested-unknown",
  )
  assert_eq(
    problem_source_label(Workflow(code=NestedWorkflowCycle)),
    "workflow-nested-cycle",
  )
  assert_eq(
    problem_source_label(Workflow(code=NestedWorkflowLimitExceeded)),
    "workflow-nested-limit-exceeded",
  )
  assert_eq(
    problem_source_label(Workflow(code=Unknown("FutureCode"))),
    "workflow-problem-unknown",
  )

  let wf_pack = problem(
    Error,
    Workflow(code=PackInvalid),
    PolicyFile(path=".mission-control/workflows/broken.yaml"),
    "The server cannot parse the workflow pack.",
  )
  let wf_setting = problem(
    Warning,
    Workflow(code=OverrideRefused),
    Configuration(path=".mission-control/workflow.toml"),
    "The workspace cannot lower the score floor.",
  )
  let wf_other = problem(
    Error,
    Workflow(code=NotUsable),
    Other(label="openspec-sdlc-v1"),
    "The workflow chain has a cycle.",
  )
  let list = @app.WorkspaceProblems::of_all(workspace=ws_id(1), problems=[
    wf_pack, wf_setting, wf_other,
  ])
  let (view, _) = problems_view(list~)

  // Every workflow problem opens WorkflowView — including a PolicyFile subject
  // (which must not be hijacked by RulesView).
  assert_eq(view.model.problem_destination(wf_pack), WorkflowView)
  assert_eq(view.model.problem_destination(wf_setting), WorkflowView)
  assert_eq(view.model.problem_destination(wf_other), WorkflowView)

  // Start in Knowledge → Rules so perspective and plan_view both change.
  view.send(ActionChosen(SetKnowledgeView(Rules)))
  assert_eq(view.model.perspective, Knowledge)
  assert_eq(view.model.knowledge_view, Rules)

  // Activate the workflow problem: Process opens State Machine, drawer
  // stays open on Problems, and focus stays on the row.
  view.send(ActionChosen(ToggleProblems(true)))
  view.send(ProblemActivated(key_of(wf_pack)))
  assert_eq(view.model.strip, Process)
  assert_eq(view.model.process_view, Workflow)
  assert_eq(view.model.workflow_diagram, StateMachine)
  assert_true(view.model.diagnostics.shows_problems())
  assert_eq(view.model.problems.selected, Some(key_of(wf_pack)))
  assert_true(
    view
    .take_page()
    .iter()
    .any(effect => effect is KeepFocusOn(ProblemsTreeItemAt(_))),
  )

  // Alt+Left goes back to Knowledge → Rules.
  view.send(ActionChosen(NavigateBack))
  assert_eq(view.model.perspective, Knowledge)
  assert_eq(view.model.knowledge_view, Rules)
}

///|
test "Configuration problem" {
  let (view, _) = example_view()
  let broken = problem(
    Error,
    Configuration,
    Configuration(path=example_config),
    "The file is not valid TOML.",
  )
  assert_eq(
    view.model.problem_destination(broken),
    ConfigEditorTarget(scope=Project),
  )
  let user_cfg = problem(
    Error,
    Configuration,
    Other(label="User configuration"),
    "The user configuration file is not valid TOML.",
  )
  assert_eq(
    view.model.problem_destination(user_cfg),
    ConfigEditorTarget(scope=User),
  )
  // An unmatched file opens source. A scan limit is only a label.
  let stray = doc_warning("notes/todo.md", "stray-markdown")
  assert_eq(
    view.model.problem_destination(stray),
    WorkspaceFile("notes/todo.md"),
  )
  let scan = problem(
    Warning,
    Configuration,
    Other(label="docs"),
    "The scan stopped at its file limit.",
  )
  assert_eq(view.model.problem_destination(scan), NoDestination)
  // Activating an unmapped scan-limit row selects it without changing the view.
  let before = view.model
  view.send(ProblemActivated(key_of(scan)))
  assert_eq(view.model.perspective, before.perspective)
  assert_eq(view.model.main_surface, before.main_surface)
  assert_eq(view.model.history, before.history)
  assert_eq(view.model.problems.selected, Some(key_of(scan)))
  // Activating a resolved configuration problem opens its editor scope.
  view.send(ProblemActivated(key_of(broken)))
  assert_eq(view.model.main_surface, ConfigEditorSurface(Project))
  assert_eq(view.model.config_editor_scope, Project)
  assert_eq(view.model.problems.selected, Some(key_of(broken)))
}

///|
test "a finding waits for a cold document list before falling back to source" {
  let view = connected_view()
  let p1 = project(1, "/code/research")
  let w1 = sample_workspace(1, "main", "/code/research", branch="main")
  view.send(HashChanged(ProjectRoute(p1.id)))
  view.reply("open_project", p1)
  view.reply(
    "list_workspaces",
    @app.ProjectWorkspaces::Populated(@app.WorkspaceSet([w1], default_id=w1.id)),
  )
  view.send(FindingActivated(ears_problem()))
  assert_true(view.model.main_surface is ResolvingDocument(_, _))
  assert_false(view.waiting().contains("app:read_workspace_source"))
  view.reply("list_workspace_knowledge", problems_kb(w1.id))
  view.refuse("list_products", "Products unavailable")
  view.reply("list_workspace_intent", problems_intent(w1.id))
  assert_eq(view.model.perspective, Review)
  assert_eq(view.model.read_mode, Source)
  assert_false(view.waiting().contains("app:read_workspace_source"))
  assert_eq(
    view.model.problem_destination(ears_problem()),
    ChangeDocument(item_id=example_change, doc_index=1),
  )
}

///|
test "F8 with the closed drawer opens it on Problems, selects the first problem and opens its view" {
  let (view, _) = example_view()
  assert_false(view.model.diagnostics.open)
  view.press(NextProblem)
  assert_true(view.model.diagnostics.shows_problems())
  assert_eq(view.model.problems.selected, Some(key_of(plan_problem())))
  assert_eq(view.model.knowledge_view, Rules)
  let page = view.take_page()
  assert_true(page.contains(ShowElement("mc-problems-row-0-0")))
  assert_true(
    page.contains(
      StoreBottomPanel(
        BottomPanelPrefs(
          open=true,
          tab=Problems,
          height=DiagnosticsHeight::default(),
        ),
      ),
    ),
  )
  // The second problem is a document of the live change.
  view.press(NextProblem)
  assert_eq(view.model.problems.selected, Some(key_of(audit_problem())))
  assert_eq(view.model.perspective, Review)
  assert_eq(view.model.selected_live_doc, 0)
  view.press(NextProblem)
  assert_eq(view.model.problems.selected, Some(key_of(ears_problem())))
  assert_eq(view.model.selected_live_doc, 1)
  assert_eq(view.model.read_mode, Source)
  // From the last problem to the first.
  view.press(NextProblem)
  assert_eq(view.model.problems.selected, Some(key_of(plan_problem())))
  view.press(PreviousProblem)
  assert_eq(view.model.problems.selected, Some(key_of(ears_problem())))
}

///|
test "Shift+F8 with no selection selects the last matching problem" {
  let (view, _) = example_view()
  view.press(PreviousProblem)
  assert_eq(view.model.problems.selected, Some(key_of(ears_problem())))
  assert_true(view.take_page().contains(ShowElement("mc-problems-row-2-0")))
}

///|
test "Problem in a collapsed group" {
  let (view, _) = example_view()
  let proposal : @app.WireFindingSubject = Document(path=example_proposal)
  view.send(ActionChosen(ToggleProblems(true)))
  view.send(ProblemActivated(key_of(plan_problem())))
  view.send(ProblemsGroupCollapseSet(proposal, true))
  view.send(ProblemsGroupCollapseSet(Document(path=example_spec), true))
  view.press(NextProblem)
  assert_eq(view.model.problems.selected, Some(key_of(audit_problem())))
  // Only the group of the problem is expanded.
  assert_eq(view.model.problems.collapsed, [Document(path=example_spec)])
  assert_false(view.groups()[1].collapsed)
}

///|
test "Problem with no document and no view" {
  let broken = problem(
    Error,
    Configuration,
    Configuration(path=example_config),
    "The file is not valid TOML.",
  )
  let (view, _) = problems_view(
    list=@app.WorkspaceProblems::of_all(workspace=ws_id(1), problems=[
      broken,
      ears_problem(),
    ]),
  )
  let before = view.model
  view.press(NextProblem)
  assert_eq(view.model.problems.selected, Some(key_of(broken)))
  assert_true(view.take_page().contains(ShowElement("mc-problems-row-0-0")))
  assert_eq(view.model.perspective, before.perspective)
  assert_eq(view.model.selected_live_intent, before.selected_live_intent)
  assert_eq(view.model.history, before.history)
}

///|
test "Settings page is open" {
  let (view, _) = example_view()
  view.send(ActionChosen(ToggleProblems(true)))
  view.send(ProblemActivated(key_of(plan_problem())))
  view.send(OpenSettingsTab(Mounts))
  assert_false(view.model.settings is Closed)
  assert_true(view.model.shortcut_msg(NextProblem) is None)
  assert_true(view.model.shortcut_msg(PreviousProblem) is None)
  view.press(NextProblem)
  assert_false(view.model.settings is Closed)
  assert_eq(view.model.problems.selected, Some(key_of(plan_problem())))
}

///|
test "the problem keys do nothing behind a dialog, a diagram overlay and the maximized drawer" {
  let (view, _) = example_view()
  assert_true(
    view.model.shortcut_msg(NextProblem) is Some(ActionChosen(GoToNextProblem)),
  )
  assert_true(
    view.model.shortcut_msg(PreviousProblem)
    is Some(ActionChosen(GoToPreviousProblem)),
  )
  // The maximized drawer.
  view.send(ActionChosen(ToggleProblems(true)))
  view.send(DiagnosticsMaximizeToggled)
  assert_true(view.model.shortcut_msg(NextProblem) is None)
  view.send(DiagnosticsMaximizeToggled)
  assert_true(view.model.shortcut_msg(NextProblem) is Some(_))
  // A diagram overlay.
  view.send(
    DiagramOverlayOpened({
      id: "diagram-1",
      kind: @diagrams.Mermaid,
      source: "graph TD\n  A --> B",
      zoom: Fit,
    }),
  )
  assert_true(view.model.shortcut_msg(NextProblem) is None)
  view.send(DiagramOverlayClosed)
  assert_true(view.model.shortcut_msg(NextProblem) is Some(_))
  // A dialog.
  view.send(ActionChosen(AddProject))
  assert_false(view.model.dialog is NoDialog)
  assert_true(view.model.shortcut_msg(NextProblem) is None)
}

///|
test "Filters hide each problem" {
  let (view, _) = example_view()
  view.send(ActionChosen(ToggleProblems(true)))
  view.send(ProblemsQueryChanged("zzz"))
  assert_eq(view.groups().length(), 0)
  assert_true(view.model.problems.has_filter())
  assert_false(view.model.has_matching_problem())
  assert_true(view.model.shortcut_msg(NextProblem) is None)
  view.press(NextProblem)
  assert_eq(view.model.problems.selected, None)
  assert_eq(view.model.perspective, Plan)
  // A palette entry that is late does nothing.
  view.send(ActionChosen(GoToNextProblem))
  assert_eq(view.model.problems.selected, None)
  // `Clear filters` shows the three problems again with each toggle on.
  view.send(ProblemsSeverityToggled(Error))
  view.send(ProblemsFiltersCleared)
  assert_eq(view.model.problems.severities, SeverityFilter())
  assert_eq(view.model.problems.query, "")
  assert_eq(matching_problems(view.groups()).length(), 3)
}

///|
test "F8 is a shortcut also in a text field, and not with Ctrl, Alt or the command key" {
  let key = (shift : Bool, typing : Bool) => {
    Shortcut::of_key(
      key="F8",
      code="F8",
      ctrl=false,
      alt=false,
      meta=false,
      shift~,
      composing=false,
      mac=false,
      typing~,
    )
  }
  assert_eq(key(false, false), Some(NextProblem))
  assert_eq(key(true, false), Some(PreviousProblem))
  assert_eq(key(false, true), Some(NextProblem))
  assert_eq(key(true, true), Some(PreviousProblem))
  for mac in [false, true] {
    for
      held in [(true, false, false), (false, true, false), (false, false, true)] {
      assert_eq(
        Shortcut::of_key(
          key="F8",
          code="F8",
          ctrl=held.0,
          alt=held.1,
          meta=held.2,
          shift=false,
          composing=false,
          mac~,
        ),
        None,
      )
    }
  }
  assert_eq(NextProblem.text(mac=false), "F8")
  assert_eq(PreviousProblem.text(mac=false), "Shift+F8")
  assert_eq(PreviousProblem.text(mac=true), "⇧F8")
  assert_eq(NextProblem.aria(mac=false), "F8")
  assert_eq(PreviousProblem.aria(mac=true), "Shift+F8")
}

///|
test "Counts of the running example: the Problems control ignores the filters" {
  let (view, _) = example_view()
  view.send(ProblemsSeverityToggled(Error))
  let counts = view.model.active_problems().map(list => list.counts)
  assert_eq(counts.map(c => c.errors), Some(1))
  assert_eq(counts.map(c => c.warnings), Some(2))
}

///|
test "Control with the drawer on Events" {
  let (view, _) = example_view()
  view.send(ActionChosen(ToggleDiagnostics(true)))
  assert_eq(view.model.diagnostics.tab, EventStream)
  // The control shows `Problems`, and the drawer stays open.
  assert_false(view.model.diagnostics.shows_problems())
  view.send(ActionChosen(ToggleProblems(true)))
  assert_true(view.model.diagnostics.open)
  assert_eq(view.model.diagnostics.tab, Problems)
  // With its tab in view, the control closes the drawer.
  view.send(ActionChosen(ToggleProblems(false)))
  assert_false(view.model.diagnostics.open)
  assert_eq(view.model.diagnostics.tab, Problems)
}

///|
test "No open workspace: the Problems control has no list" {
  let view = connected_view()
  assert_eq(view.model.active_problems_load(), None)
  assert_eq(view.model.active_problems(), None)
  assert_true(ToggleProblems(true).enabled(view.model))
}

///|
test "the Problems control asks for a list that is not current" {
  let (view, workspace) = example_view()
  view.send(ActionChosen(RefreshProblems))
  view.refuse("list_workspace_problems", "The rule plan does not load.")
  assert_eq(view.problem_calls(), 0)
  view.send(ActionChosen(ToggleProblems(true)))
  assert_eq(view.problem_calls(), 1)
  assert_eq(
    view.model.active_problems_load(),
    Some(Refreshing(running_example(workspace))),
  )
}

///|
test "From Problems to Events" {
  let (view, _) = example_view()
  view.send(ActionChosen(ToggleProblems(true)))
  view.app.calls.clear()
  // The palette and the control show `Open Diagnostics`.
  assert_true(actions(view.model).contains(ToggleDiagnostics(true)))
  assert_false(actions(view.model).contains(ToggleDiagnostics(false)))
  view.send(ActionChosen(ToggleDiagnostics(true)))
  assert_true(view.model.diagnostics.open)
  assert_eq(view.model.diagnostics.tab, EventStream)
  assert_eq(view.waiting(), ["app:list_diagnostics"])
}

///|
test "From Problems to Activity" {
  let (view, _) = example_view()
  view.send(ActionChosen(ToggleDiagnostics(true)))
  view.send(DiagnosticsTabChosen(ActivityMonitor))
  view.send(DiagnosticsTabChosen(Problems))
  assert_eq(view.model.diagnostics.monitor_tab, Activity)
  view.app.calls.clear()
  view.send(ActionChosen(ToggleDiagnostics(true)))
  assert_eq(view.model.diagnostics.tab, ActivityMonitor)
  assert_eq(view.waiting(), ["app:list_diagnostics", "app:list_activity"])
}

///|
test "Close from a diagnostics tab" {
  let (view, _) = example_view()
  view.send(ActionChosen(ToggleDiagnostics(true)))
  assert_true(actions(view.model).contains(ToggleDiagnostics(false)))
  view.send(ActionChosen(ToggleDiagnostics(false)))
  assert_false(view.model.diagnostics.open)
  view.send(ActionChosen(ToggleDiagnostics(true)))
  view.send(DiagnosticsTabChosen(ActivityMonitor))
  assert_true(actions(view.model).contains(ToggleDiagnostics(false)))
  view.send(ActionChosen(ToggleDiagnostics(false)))
  assert_false(view.model.diagnostics.open)
}

///|
test "Diagnostics tabs stay: the user selects Events after Problems" {
  let (view, _) = example_view()
  view.send(ActionChosen(ToggleProblems(true)))
  view.app.calls.clear()
  view.send(DiagnosticsTabChosen(EventStream))
  assert_true(view.model.diagnostics.shows_monitor())
  assert_eq(view.model.diagnostics.tab, EventStream)
  assert_eq(view.waiting(), ["app:list_diagnostics"])
  assert_eq(DiagnosticsTab::all(), [Problems, EventStream, ActivityMonitor])
}

///|
test "the keys of the tab list go to the next and the previous tab, and around" {
  assert_eq(Problems.of_key(key="ArrowRight"), Some(EventStream))
  assert_eq(EventStream.of_key(key="ArrowRight"), Some(ActivityMonitor))
  assert_eq(ActivityMonitor.of_key(key="ArrowRight"), Some(Problems))
  assert_eq(Problems.of_key(key="ArrowLeft"), Some(ActivityMonitor))
  assert_eq(ActivityMonitor.of_key(key="ArrowLeft"), Some(EventStream))
  assert_eq(EventStream.of_key(key="Home"), Some(Problems))
  assert_eq(EventStream.of_key(key="End"), Some(ActivityMonitor))
  assert_eq(EventStream.of_key(key="ArrowDown"), None)
  assert_eq(EventStream.of_key(key="a"), None)
  assert_eq(DiagnosticsTab::all().map(tab => tab.label()), [
    "Problems", "Events", "Activity",
  ])
  assert_eq(DiagnosticsTab::all().map(tab => tab.tab_id()), [
    "mc-diag-tab-problems", "mc-diag-tab-events", "mc-diag-tab-activity",
  ])
  assert_eq(DiagnosticsTab::all().map(tab => tab.panel_id()), [
    "mc-diag-panel-problems", "mc-diag-panel-events", "mc-diag-panel-activity",
  ])
}

///|
test "Show Problems from the command palette" {
  let (view, _) = example_view()
  let found = query => view.model.results(query).map(Action::title)
  assert_eq(found("problems"), [
    "Show Problems", "Go to Next Problem", "Go to Previous Problem", "Refresh Problems",
  ])
  assert_eq(ToggleProblems(true).category(), Some(View))
  assert_eq(RefreshProblems.category(), Some(View))
  assert_eq(GoToNextProblem.category(), Some(Navigation))
  assert_eq(GoToPreviousProblem.category(), Some(Navigation))
  view.send(PaletteOpened)
  view.send(PaletteTyped("show problems"))
  view.enter()
  assert_true(view.model.dialog is NoDialog)
  assert_true(view.model.diagnostics.shows_problems())
  // The entry is then `Hide Problems`.
  assert_eq(found("hide problems"), ["Hide Problems"])
  view.send(ActionChosen(ToggleProblems(false)))
  assert_false(view.model.diagnostics.open)
}

///|
test "Next problem from the palette" {
  let (view, _) = example_view()
  view.send(ActionChosen(ToggleProblems(true)))
  view.send(ProblemActivated(key_of(plan_problem())))
  view.send(PaletteOpened)
  view.send(PaletteTyped("next problem"))
  view.enter()
  assert_eq(view.model.problems.selected, Some(key_of(audit_problem())))
  view.send(ActionChosen(GoToPreviousProblem))
  assert_eq(view.model.problems.selected, Some(key_of(plan_problem())))
}

///|
test "No matching problem" {
  let (view, _) = example_view()
  view.send(ProblemsQueryChanged("zzz"))
  let titles = actions(view.model).map(Action::title)
  assert_false(titles.contains("Go to Next Problem"))
  assert_false(titles.contains("Go to Previous Problem"))
  assert_false(GoToNextProblem.enabled(view.model))
  assert_false(GoToPreviousProblem.enabled(view.model))
  // A workspace with no list has no entry.
  let (loading, _) = problems_view()
  assert_false(actions(loading.model).contains(GoToNextProblem))
}

///|
test "Refresh needs a connection" {
  let (view, _) = example_view()
  assert_true(actions(view.model).contains(RefreshProblems))
  view.send(ConnectionChanged(Reconnecting))
  let titles = actions(view.model).map(Action::title)
  assert_false(titles.contains("Refresh Problems"))
  assert_true(titles.contains("Show Problems"))
  assert_true(ToggleProblems(true).enabled(view.model))
  // No workspace is open.
  assert_false(actions(connected_view().model).contains(RefreshProblems))
}

///|
test "Open Diagnostics from the Problems tab" {
  let (view, _) = example_view()
  view.send(ActionChosen(ToggleProblems(true)))
  let found = query => view.model.results(query).map(Action::title)
  assert_eq(found("diagnostics"), ["Open Diagnostics"])
  view.send(PaletteOpened)
  view.send(PaletteTyped("diagnostics"))
  view.enter()
  assert_true(view.model.diagnostics.open)
  assert_eq(view.model.diagnostics.tab, EventStream)
}

///|
test "Reload keeps the drawer" {
  let (view, _) = example_view()
  view.send(ActionChosen(ToggleProblems(true)))
  let opened = BottomPanelPrefs(
    open=true,
    tab=Problems,
    height=DiagnosticsHeight::default(),
  )
  assert_eq(view.take_page(), [StoreBottomPanel(opened)])
  view.send(DiagnosticsResized(DiagnosticsHeight::clamped(400)))
  let resized = BottomPanelPrefs(
    open=true,
    tab=Problems,
    height=DiagnosticsHeight::clamped(400),
  )
  assert_eq(view.take_page(), [StoreBottomPanel(resized)])
  assert_eq(resized.stored(), "open=true;tab=problems;height=400")
  // A message that changes none of the three fields writes nothing.
  view.send(ProblemsQueryChanged("ears"))
  assert_eq(view.take_page(), [])
  // The page after the reload.
  let restored = Model::Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    window=Wide,
    bottom_panel=BottomPanelPrefs::of_stored(resized.stored()),
  )
  assert_true(restored.diagnostics.shows_problems())
  assert_eq(
    restored.diagnostics.layout,
    Docked(DiagnosticsHeight::clamped(400)),
  )
  // A tab and a closed drawer are kept too.
  view.send(DiagnosticsTabChosen(ActivityMonitor))
  assert_eq(view.take_page(), [
    StoreBottomPanel(
      BottomPanelPrefs(
        open=true,
        tab=ActivityMonitor,
        height=DiagnosticsHeight::clamped(400),
      ),
    ),
  ])
  view.send(DiagnosticsClosed)
  assert_true(
    view
    .take_page()
    .contains(
      StoreBottomPanel(
        BottomPanelPrefs(
          open=false,
          tab=ActivityMonitor,
          height=DiagnosticsHeight::clamped(400),
        ),
      ),
    ),
  )
}

///|
test "Maximized drawer after a reload" {
  let (view, _) = example_view()
  view.send(ActionChosen(ToggleProblems(true)))
  view.send(DiagnosticsResized(DiagnosticsHeight::clamped(400)))
  view.take_page() |> ignore
  view.send(DiagnosticsMaximizeToggled)
  assert_true(view.model.diagnostics.is_maximized())
  // The browser keeps the docked height, and not the maximized layout.
  assert_false(
    view.take_page().iter().any(effect => effect is StoreBottomPanel(_)),
  )
  let prefs = view.model.diagnostics.prefs()
  assert_eq(prefs.stored(), "open=true;tab=problems;height=400")
  let restored = DiagnosticsState::restored(
    BottomPanelPrefs::of_stored(prefs.stored()),
  )
  assert_true(restored.open)
  assert_false(restored.is_maximized())
  assert_eq(restored.layout, Docked(DiagnosticsHeight::clamped(400)))
}

///|
test "Stored value that is not valid" {
  let prefs = BottomPanelPrefs::of_stored("height=tall")
  assert_eq(prefs, BottomPanelPrefs::default())
  assert_false(prefs.open)
  assert_eq(prefs.height.pixels(), 280)
  assert_eq(BottomPanelPrefs::of_stored(""), BottomPanelPrefs::default())
  for
    text in [
      "", ";", "=", "open", "open=", "open=yes;tab=logs;height=", "height=-1", "height=1234567",
      "tab=Problems", "nothing=true",
    ] {
    assert_eq(BottomPanelPrefs::of_stored(text), BottomPanelPrefs::default())
  }
  // A field that is not valid does not remove the fields that are valid.
  assert_eq(
    BottomPanelPrefs::of_stored("open=true;tab=logs;height=300"),
    BottomPanelPrefs(
      open=true,
      tab=EventStream,
      height=DiagnosticsHeight::clamped(300),
    ),
  )
}

///|
test "Stored height out of range" {
  assert_eq(BottomPanelPrefs::of_stored("height=5000").height.pixels(), 720)
  assert_eq(BottomPanelPrefs::of_stored("height=10").height.pixels(), 160)
  let restored = DiagnosticsState::restored(
    BottomPanelPrefs::of_stored("open=true;tab=activity;height=5000"),
  )
  assert_eq(restored.height().pixels(), 720)
  assert_eq(restored.tab, ActivityMonitor)
  assert_eq(restored.monitor_tab, Activity)
}

///|
test "each state of the drawer is the same after the browser keeps it" {
  for open in [false, true] {
    for tab in DiagnosticsTab::all() {
      for px in [0, 160, 280, 400, 720, 9000] {
        let prefs = BottomPanelPrefs(
          open~,
          tab~,
          height=DiagnosticsHeight::clamped(px),
        )
        assert_eq(BottomPanelPrefs::of_stored(prefs.stored()), prefs)
      }
    }
  }
}

///|
test "a restored drawer on Activity starts the diagnostics calls, and one on Problems starts none" {
  let restored = (tab : DiagnosticsTab) => {
    let model = Model::Model(
      surface=Browser,
      instance=@app.InstanceName::of_channel(Stable),
      primary_sidebar=Shown,
      window=Wide,
      bottom_panel=BottomPanelPrefs(
        open=true,
        tab~,
        height=DiagnosticsHeight::default(),
      ),
    )
    let view : TestView = { app: { calls: [], }, model, page: [], }
    view.send(ConnectionChanged(Connected))
    view
  }
  let activity = restored(ActivityMonitor)
  assert_true(activity.waiting().contains("app:list_diagnostics"))
  assert_true(activity.waiting().contains("app:list_activity"))
  let events = restored(EventStream)
  assert_true(events.waiting().contains("app:list_diagnostics"))
  assert_false(events.waiting().contains("app:list_activity"))
  let problems = restored(Problems)
  assert_false(problems.waiting().contains("app:list_diagnostics"))
  assert_false(problems.waiting().contains("app:list_activity"))
  assert_false(problems.model.diagnostics.loading)
}

///|
test "a different workspace in view has no selection and no collapsed group, and keeps the filters" {
  let view = connected_view()
  let p1 = project(1, "/code/research")
  let w1 = sample_workspace(1, "main", "/code/research", branch="main")
  let w2 = sample_workspace(2, "billing", "/worktrees/billing", branch="b")
  view.send(HashChanged(ProjectRoute(p1.id)))
  view.reply("open_project", p1)
  view.reply(
    "list_workspaces",
    @app.ProjectWorkspaces::Populated(
      @app.WorkspaceSet([w1, w2], default_id=w1.id),
    ),
  )
  view.send(ActionChosen(ToggleProblems(true)))
  view.reply("list_workspace_problems", running_example(w1.id))
  view.send(ProblemActivated(key_of(plan_problem())))
  view.send(ProblemsGroupCollapseSet(Document(path=example_spec), true))
  view.send(ProblemsSeverityToggled(Info))
  view.send(ActionChosen(OpenWorkspace(p1, w2)))
  assert_eq(view.model.problems.selected, None)
  assert_eq(view.model.problems.collapsed, [])
  assert_eq(view.model.problems.focus, None)
  assert_eq(view.model.problems.severities, SeverityFilter(infos=false))
  // Each workspace has its list, and the tab shows the one of the workspace
  // in view.
  assert_eq(view.model.active_problems_load(), Some(Loading))
  assert_eq(
    view.model.problems.load_of(w1.id),
    Some(Ready(running_example(w1.id))),
  )
  let other = @app.WorkspaceProblems::of_all(workspace=w2.id, problems=[
    audit_problem(),
  ])
  view.reply("list_workspace_problems", other)
  assert_eq(view.model.active_problems(), Some(other))
  // A reply for a workspace that is not in view does not remove a key of the
  // one in view.
  view.send(ProblemActivated(key_of(audit_problem())))
  view.send(
    ProblemsLoaded(
      w1.id,
      view.model.problems.generation_of(w1.id),
      @app.WorkspaceProblems::of_all(workspace=w1.id, problems=[]),
    ),
  )
  assert_eq(view.model.problems.selected, Some(key_of(audit_problem())))
}

///|
test "a failed call of the problems is in the diagnostics of the client" {
  let (view, _) = problems_view()
  view.refuse("list_workspace_problems", "The rule plan does not load.")
  assert_true(
    view.model.diagnostics.client_log
    .entries()
    .iter()
    .any(entry => entry.name.as_str() == "rpc.list_workspace_problems"),
  )
}

///|
test "the Problems control, a row and a header have a name for assistive technology" {
  let (view, workspace) = example_view()
  let counts = view.model.active_problems().map(list => list.counts)
  assert_eq(problems_control_label(counts), "Problems: 1 error, 2 warnings")
  assert_eq(problems_control_label(None), "Problems")
  let clean = @app.WorkspaceProblems::of_all(workspace~, problems=[])
  assert_eq(
    problems_control_label(Some(clean.counts)),
    "Problems: 0 errors, 0 warnings",
  )
  // Scenario `Row for a screen reader`: the word of the severity, the
  // message, the source and the line.
  assert_eq(
    problem_row_label(ears_problem()),
    "Warning: The requirement is not in EARS form. (openspec-requirement-not-ears, line 14)",
  )
  assert_eq(
    problem_row_label(plan_problem()),
    "Error: The setting `validation.rules.no-such-rule` names no rule. (Rule plan)",
  )
  assert_eq(view.groups()[0].header_label(), "mission-control.toml, 1 problem")
  let two = all_groups([
    doc_warning("docs/a.md", "link-broken"),
    doc_warning("docs/a.md", "frontmatter-missing"),
  ])
  assert_eq(two[0].header_label(), "docs/a.md, 2 problems")
}

///|
test "Omitted problems" {
  let workspace = ws_id(1)
  let problems : Array[@app.WireProblem] = [plan_problem()]
  for index in 1..<1240 {
    problems.push(doc_warning("docs/n\{index}.md", "link-broken"))
  }
  let list = @app.WorkspaceProblems::of_all(
    workspace~,
    problems=ReadOnlyArray::from_array(problems),
  )
  assert_eq(list.problems.length(), 1000)
  assert_eq(list.omitted, 240)
  let (view, _) = problems_view(list~)
  let text = "Showing 1,000 of 1,240 problems. Errors show first."
  assert_eq(
    view.model.active_problems().bind(problems_omitted_text),
    Some(text),
  )
  // The text is about the reply, and does not follow the filters.
  view.send(ProblemsSeverityToggled(Warning))
  assert_eq(view.groups().length(), 1)
  assert_eq(
    view.model.active_problems().bind(problems_omitted_text),
    Some(text),
  )
  // A reply with each problem of the workspace has no such text.
  assert_eq(problems_omitted_text(running_example(workspace)), None)
}

///|
test "Clean workspace" {
  let workspace = ws_id(1)
  let (view, _) = problems_view(
    list=@app.WorkspaceProblems::of_all(workspace~, problems=[]),
  )
  assert_eq(view.model.problems_tab_body(), Clean)
  let counts = view.model.active_problems().map(list => list.counts)
  assert_eq(problems_control_label(counts), "Problems: 0 errors, 0 warnings")
  // A filter does not make a clean workspace a filtered list.
  view.send(ProblemsQueryChanged("zzz"))
  assert_eq(view.model.problems_tab_body(), Clean)
}

///|
test "Filters hide each problem: the tab names the filters, and Clear filters shows each problem again" {
  let (view, _) = example_view()
  assert_true(
    view.model.problems_tab_body() is Groups(groups) && groups.length() == 3,
  )
  view.send(ProblemsQueryChanged("zzz"))
  view.send(ProblemsSeverityToggled(Info))
  assert_eq(view.model.problems_tab_body(), AllFiltered)
  view.send(ProblemsFiltersCleared)
  assert_true(
    view.model.problems_tab_body() is Groups(groups) && groups.length() == 3,
  )
  assert_eq(view.model.problems.severities, SeverityFilter())
  assert_eq(view.model.problems.query, "")
}

///|
test "the tab never shows a clean workspace for a list that the UI does not have" {
  // No workspace is open.
  assert_eq(connected_view().model.problems_tab_body(), NoWorkspace)
  // The first call is in progress.
  let (view, workspace) = problems_view()
  assert_eq(view.model.problems_tab_body(), FirstLoad)
  // Scenario `First call fails`: the reason, and not the text of a workspace
  // without problems.
  view.refuse("list_workspace_problems", "The rule plan does not load.")
  assert_eq(
    view.model.problems_tab_body(),
    NoList("The rule plan does not load."),
  )
  assert_eq(view.model.problems_not_current(), None)
  // The reason stays when the connection is lost after it.
  view.send(ConnectionChanged(Reconnecting))
  assert_eq(
    view.model.problems_tab_body(),
    NoList("The rule plan does not load."),
  )
  // A first call that the connection loses leaves no list: the tab says that
  // the UI is not connected.
  let (view, _) = problems_view()
  view.send(ConnectionChanged(Reconnecting))
  assert_eq(view.model.problems_tab_body(), NoList(problems_not_connected))
  // A list that is not current stays in view, with the reason.
  let (view, _) = problems_view(list=running_example(workspace))
  assert_eq(view.model.problems_not_current(), None)
  view.send(ConnectionChanged(Reconnecting))
  assert_true(
    view.model.problems_tab_body() is Groups(groups) && groups.length() == 3,
  )
  assert_eq(view.model.problems_not_current(), Some(problems_not_connected))
}

///|
test "the destination of a document is the link of the Comments surface" {
  let (view, _) = example_view()
  let documents = view.model.document_destinations()
  let paths = [
    example_proposal, example_spec, "openspec/specs/app/status/spec.md", "docs/guides/flow.md",
    "docs/none.md",
  ]
  for path in paths {
    let expected : ProblemDestination? = match
      view.model.comment_document_link(path) {
      Some(ReviewChangeDocument(item_id, doc_index)) =>
        Some(ChangeDocument(item_id~, doc_index~))
      Some(ReviewSpecification(index)) => Some(SpecDocument(index~))
      Some(CommentDocumentLink::KnowledgeDocument(doc_id)) =>
        Some(ProblemDestination::KnowledgeDocument(doc_id~))
      None => None
    }
    assert_eq(documents.get(path), expected)
  }
  assert_eq(documents.length(), 4)
  // The tab makes the documents one time for its rows, and each row gets the
  // destination that an activation opens.
  for problem in [plan_problem(), audit_problem(), ears_problem()] {
    assert_eq(
      view.model.problem_destination_among(documents, problem),
      view.model.problem_destination(problem),
    )
  }
}

///|
test "a key of the tab list selects the tab and moves the focus to it" {
  let (view, _) = example_view()
  view.send(ActionChosen(ToggleProblems(true)))
  view.take_page() |> ignore
  view.send(DiagnosticsTabKeyMoved(EventStream))
  assert_eq(view.model.diagnostics.tab, EventStream)
  assert_true(view.take_page().contains(Focus(BottomPanelTab(EventStream))))
  assert_eq(FocusTarget::BottomPanelTab(EventStream).id(), "mc-diag-tab-events")
  // The tab of the key starts the call of its content, as a click does.
  assert_true(view.waiting().contains("app:list_diagnostics"))
  view.send(DiagnosticsTabKeyMoved(Problems))
  assert_eq(view.model.diagnostics.tab, Problems)
  assert_true(view.take_page().contains(Focus(BottomPanelTab(Problems))))
}

///|
test "ADV-4: stale ProblemsLoaded arriving after ConnectionLost is ignored for both Loading and Refreshing" {
  // 1. In-flight initial load (`Loading`) -> disconnect -> late reply stays None.
  let (loading_view, ws) = problems_view()
  assert_eq(loading_view.model.active_problems_load(), Some(Loading))
  let stale_load = loading_view.take("list_workspace_problems")
  loading_view.send(ConnectionChanged(Reconnecting))
  assert_eq(loading_view.model.active_problems_load(), None)
  (stale_load.success)(running_example(ws).to_json().stringify())
  assert_eq(loading_view.model.active_problems_load(), None)
  // After reconnecting, a fresh load starts (`Some(Loading)`) and the bumped
  // generation still rejects the old reply instead of flipping to `Ready`.
  loading_view.send(ConnectionChanged(Connected))
  assert_eq(loading_view.model.active_problems_load(), None)
  loading_view.send(ActionChosen(ToggleProblems(true)))
  assert_eq(loading_view.model.active_problems_load(), Some(Loading))
  (stale_load.success)(running_example(ws).to_json().stringify())
  assert_eq(loading_view.model.active_problems_load(), Some(Loading))

  // 2. In-flight refresh (`Refreshing`) -> disconnect -> late reply keeps NotCurrent.
  let initial = running_example(ws)
  let (refresh_view, _) = problems_view(list=initial)
  refresh_view.send(ActionChosen(RefreshProblems))
  assert_eq(
    refresh_view.model.active_problems_load(),
    Some(Refreshing(initial)),
  )
  let stale_refresh = refresh_view.take("list_workspace_problems")
  refresh_view.send(ConnectionChanged(Reconnecting))
  assert_eq(
    refresh_view.model.active_problems_load(),
    Some(NotCurrent(initial, reason=problems_not_connected)),
  )
  let fresher = @app.WorkspaceProblems::of_all(workspace=ws, problems=[])
  (stale_refresh.success)(fresher.to_json().stringify())
  assert_eq(
    refresh_view.model.active_problems_load(),
    Some(NotCurrent(initial, reason=problems_not_connected)),
  )
}

///|
test "ADV-5: F8 and Shift+F8 do nothing while a configuration editor is open" {
  let (view, _) = example_view()
  view.send(ActionChosen(OpenConfigEditor(Project)))
  assert_true(view.model.main_surface is ConfigEditorSurface(_))
  assert_true(view.model.shortcut_msg(NextProblem) is None)
  assert_true(view.model.shortcut_msg(PreviousProblem) is None)
  assert_eq(view.model.problems.selected, None)
}

///|
test "CR-8: ProblemsTreePlace rejects negative indices" {
  assert_eq(ProblemsTreePlace::header_at(-1), None)
  assert_eq(ProblemsTreePlace::row_at(-1, 0), None)
  assert_eq(ProblemsTreePlace::row_at(0, -1), None)
  assert_eq(ProblemsTreePlace::header_at(0), Some(HeaderAt(0)))
  assert_eq(ProblemsTreePlace::row_at(1, 2), Some(RowAt(1, 2)))
}

///|
test "NAV-2: config_scope_for_subject maps committed, local, user, and system subjects" {
  for
    path in [
      "mission-control.toml", "mission-control.yaml", "mission-control.yml", ".mission-control/mission-control.toml",
      ".mission-control/mission-control.yaml", ".mission-control/mission-control.yml",
      ".mission-control/config.toml", ".mission-control/config.yaml", ".mission-control/config.yml",
      ".config/mission-control/config.toml", ".config/mission-control/config.yaml",
      ".config/mission-control/config.yml",
    ] {
    assert_eq(
      config_scope_for_subject(Configuration(path~)),
      Some(Project),
      msg=path,
    )
  }
  for
    path in [
      "mission-control.local.toml", "mission-control.local.yaml", "mission-control.local.yml",
      "mission-control.user.toml", ".mission-control/mission-control.local.toml",
      ".mission-control/config.user.yaml", ".config/mission-control/config.local.toml",
    ] {
    assert_eq(
      config_scope_for_subject(Configuration(path~)),
      Some(LocalOverride),
      msg=path,
    )
  }
  assert_eq(
    config_scope_for_subject(Other(label="User configuration")),
    Some(User),
  )
  assert_eq(
    config_scope_for_subject(Other(label="System configuration")),
    Some(Global),
  )
  assert_eq(
    config_scope_for_subject(Other(label="Workspace configuration")),
    Some(Project),
  )
  assert_eq(config_scope_for_subject(Other(label="docs")), None)
  assert_eq(config_scope_for_subject(Configuration(path="other.toml")), None)
}

///|
test "NAV-2: F8 advances past a configuration problem while Problems tab is visible" {
  let (view, ws) = example_view()
  let broken_cfg = problem(
    Error,
    Configuration,
    Configuration(path=example_config),
    "Invalid TOML.",
  )
  let spec_warn = ears_problem()
  let reply = @app.WorkspaceProblems::of_all(workspace=ws, problems=[
    broken_cfg, spec_warn,
  ])
  view.send(ProblemsLoaded(ws, view.model.problems.generation_of(ws), reply))
  // First F8 opens Problems drawer and lands on the configuration problem in ConfigEditorSurface.
  guard view.model.shortcut_msg(NextProblem) is Some(msg1) else {
    fail("expected F8 to work before opening config editor")
  }
  view.send(msg1)
  assert_eq(view.model.main_surface, ConfigEditorSurface(Project))
  assert_true(view.model.diagnostics.shows_problems())
  assert_eq(view.model.problems.selected, Some(key_of(broken_cfg)))
  // Second F8 still works while Problems tab is visible and advances to the spec problem.
  guard view.model.shortcut_msg(NextProblem) is Some(msg2) else {
    fail(
      "expected F8 to advance past a configuration problem while Problems tab is open",
    )
  }
  view.send(msg2)
  assert_eq(view.model.main_surface, PerspectiveSurface)
  assert_eq(view.model.perspective, Review)
  assert_eq(view.model.problems.selected, Some(key_of(spec_warn)))
}

///|
test "NAV-2: configuration problem with line sets focused_config_line and clears on edit" {
  let (view, _) = example_view()
  let on_line = problem(
    Error,
    Configuration,
    Configuration(path=example_config),
    "Bad key.",
    line=7,
  )
  view.send(ProblemActivated(key_of(on_line)))
  assert_eq(view.model.main_surface, ConfigEditorSurface(Project))
  match view.model.focused_config_line() {
    Some(target) => {
      assert_eq(target.scope, Project)
      assert_eq(target.line, 6)
      assert_true(target.request_id >= 1)
    }
    other =>
      fail(
        "expected focused_config_line on line 6, got \{@debug.to_string(other)}",
      )
  }
  view.send(ConfigEditorEdited("# edited\n"))
  assert_eq(view.model.focused_config_line(), None)
}

///|
test "NAV-1: DocumentTextRead replays ScrollToSourceLine when source text arrives after activation" {
  let (view, ws) = example_view()
  let ears = ears_problem()
  view.send(ActionChosen(ToggleProblems(true)))
  view.take_page() |> ignore
  view.send(ProblemActivated(key_of(ears)))
  assert_eq(view.model.perspective, Review)
  assert_eq(view.model.read_mode, Source)
  assert_true(view.take_page().contains(ScrollToSourceLine(13)))
  let key : CommentDocKey = { workspace: ws, path: example_spec, }
  let doc_text : @app.DocumentText = {
    text: "line1\nline2\n",
    fingerprint: "fp-spec",
  }
  // Text arriving for a different document must not trigger a scroll replay.
  let other_key : CommentDocKey = {
    workspace: ws,
    path: "openspec/changes/add-status/proposal.md",
  }
  view.send(DocumentTextRead(other_key, doc_text))
  assert_false(view.take_page().contains(ScrollToSourceLine(13)))
  // Text arriving for the open document in Source mode replays the scroll.
  view.send(DocumentTextRead(key, doc_text))
  assert_true(view.take_page().contains(ScrollToSourceLine(13)))
  // Switching out of Source mode suppresses replay on subsequent text loads.
  view.send(ReadModeChosen(Structured))
  view.take_page() |> ignore
  view.send(DocumentTextRead(key, doc_text))
  assert_false(view.take_page().contains(ScrollToSourceLine(13)))
}

///|
test "NAV-1: opening Problems loads unloaded destination lists while closed ProblemsLoaded does not" {
  let view = connected_view()
  let p1 = project(1, "/code/research")
  let w1 = sample_workspace(1, "main", "/code/research", branch="main")
  view.send(HashChanged(ProjectRoute(p1.id)))
  view.reply("open_project", p1)
  view.reply(
    "list_workspaces",
    @app.ProjectWorkspaces::Populated(@app.WorkspaceSet([w1], default_id=w1.id)),
  )
  // On the default strip, products is not loaded yet.
  assert_eq(view.model.products_load(w1.id), Idle)
  // Clear pending calls and verify ProblemsLoaded while closed does not preload.
  view.app.calls.clear()
  let reply = @app.WorkspaceProblems::of_all(workspace=w1.id, problems=[
    ears_problem(),
  ])
  view.send(
    ProblemsLoaded(w1.id, view.model.problems.generation_of(w1.id), reply),
  )
  assert_eq(view.model.products_load(w1.id), Idle)
  assert_false(view.waiting().contains("app:list_products"))
  // Opening the Problems tab triggers destination preload for unloaded lists.
  view.send(ActionChosen(ToggleProblems(true)))
  assert_eq(view.model.products_load(w1.id), Loading)
  assert_true(view.waiting().contains("app:list_products"))
}

///|
test "NAV-2: Configuration problem returns NoDestination when loaded ConfigFileEntry targets a different file" {
  let (view, _) = example_view()
  let default_ui : @app.WorkspaceUiConfig = {
    nav_panel: LeftNav,
    panels: @app.PanelDockConfig::default(),
    dictionary: @app.DictionaryDisplayConfig::default(),
    source_kind: Default,
    source_origin: None,
    dictionary_source_kind: Default,
    dictionary_source_origin: None,
    scopes: [],
    problems: [],
  }
  let project_entry : @app.ConfigFileEntry = {
    scope: Project,
    path: Some("/code/research/mission-control.toml"),
    format: Toml,
    exists: true,
    content: "",
    writable: true,
    active_in_loader: true,
    parse_error: None,
  }
  view.send(
    ConfigFilesLoaded(view.model.active_workspace_ref(), {
      entries: [project_entry],
      effective_ui: default_ui,
    }),
  )
  // Matching filename resolves to ConfigEditorTarget(Project).
  let matching = problem(
    Error,
    Configuration,
    Configuration(path="mission-control.toml"),
    "Invalid TOML.",
  )
  assert_eq(
    view.model.problem_destination(matching),
    ConfigEditorTarget(scope=Project),
  )
  // Different committed filename disagrees with the resolved editor target.
  let mismatched = problem(
    Error,
    Configuration,
    Configuration(path=".mission-control/config.yaml"),
    "Invalid YAML.",
  )
  assert_eq(view.model.problem_destination(mismatched), NoDestination)
}

///|
test "NAV-3: declared product document without line opens Products view while with line opens Source" {
  let (view, ws) = example_view()
  let prod_path = "/guides/flow.md"
  let full_path = "docs/guides/flow.md"
  let report = empty_report(ws, products=[
    test_product("Flow", "docs", prod_path),
  ])
  view.send(ProductsListed(ws, Available(report)))
  let no_line = doc_warning(full_path, "product-charter")
  assert_eq(
    view.model.problem_destination(no_line),
    ProductItem(selection=SelectedProduct("docs", prod_path)),
  )
  view.send(ProblemActivated(key_of(no_line)))
  assert_eq(view.model.strip, Products)
  assert_eq(view.model.products_selection, SelectedProduct("docs", prod_path))
  // With a line, the same document routes to the KB reader in Source mode.
  let with_line = problem(
    Warning,
    Rule(rule="product-charter"),
    Document(path=full_path),
    "Missing section.",
    line=1,
  )
  assert_true(
    view.model.problem_destination(with_line) is KnowledgeDocument(..),
  )
  view.send(ProblemActivated(key_of(with_line)))
  assert_eq(view.model.perspective, Knowledge)
  assert_eq(view.model.knowledge_view, KnowledgeBase)
  assert_eq(view.model.kb_read_mode, KbSource)
}

///|
test "NAV-3: activating a RulePlan or PolicyFile problem selects matching policy and rule on RulePlanRead" {
  let (view, ws) = example_view()
  let policy_path = "rules/decisions.yaml"
  let rule_prob = problem(
    Error,
    Rule(rule="decision-needs-owner"),
    PolicyFile(path=policy_path),
    "Bad rule definition.",
  )
  let reply = @app.WorkspaceProblems::of_all(workspace=ws, problems=[
    rule_prob,
    plan_problem(),
  ])
  view.send(ProblemsLoaded(ws, view.model.problems.generation_of(ws), reply))
  view.send(ActionChosen(ToggleProblems(true)))
  // Set a restrictive rule filter before activating to ensure target selection widens it.
  view.send(RulesFilterChosen(InactiveRules))
  view.send(ProblemActivated(key_of(rule_prob)))
  assert_eq(view.model.perspective, Knowledge)
  assert_eq(view.model.knowledge_view, Rules)
  assert_eq(
    view.model.rule_plans.pending_target,
    Some({
      key: { workspace: ws, scope: PolicyRoot, },
      target: PolicyAndRule(path=policy_path, name="decision-needs-owner"),
    }),
  )
  let p_dec : @app.WirePolicy = {
    key: "root:rules/decisions.yaml",
    name: "./rules/decisions.yaml",
    kind: RulePack,
    layer: PolicyRoot,
    declared_rule_count: 1,
    change_count: None,
    files: None,
    rules_can_have_weight: true,
    replaces_scoring: [],
    in_root_plan: true,
    in_bundle_plans: [],
    file: None,
  }
  let r_owner = sample_rule(
    name="decision-needs-owner",
    policy="root:rules/decisions.yaml",
  )
  let r_pack_invalid = sample_rule(
    name="rule-pack-invalid",
    policy="root:conformance",
  )
  let plan = sample_plan(scope=PolicyRoot, policies=[p_dec], rules=[
    r_owner, r_pack_invalid,
  ])
  let gen = view.model.rule_plans.generation_of({
    workspace: ws,
    scope: PolicyRoot,
  })
  view.send(RulePlanRead(ws, PolicyRoot, gen, Plan(plan)))
  assert_eq(view.model.rule_plans.pending_target, None)
  assert_eq(
    view.model.rule_plans.policy,
    Policy(try! PolicyKey("root:rules/decisions.yaml")),
  )
  assert_eq(view.model.rule_plans.selected_rule, Some(sel_of_rule(r_owner)))
  assert_eq(view.model.rule_plans.filter, AnyRule)

  // A parse diagnostic (`rule-pack-invalid`) is not a planned rule, so it must
  // preserve the matched policy selection rather than resetting to AllRules.
  let broken_prob = problem(
    Error,
    Rule(rule="rule-pack-invalid"),
    PolicyFile(path=policy_path),
    "Invalid YAML.",
  )
  view.send(ProblemActivated(key_of(broken_prob)))
  assert_eq(
    view.model.rule_plans.policy,
    Policy(try! PolicyKey("root:rules/decisions.yaml")),
  )
}

///|
test "NAV-3: pending Rules target clears on refused reply, manual policy choice, non-Rules activation, and workspace change" {
  // 1. Refused reply clears pending_target so a later load does not hijack selection.
  let (v1, ws1) = example_view()
  v1.send(ActionChosen(ToggleProblems(true)))
  v1.send(ProblemActivated(key_of(plan_problem())))
  assert_true(v1.model.rule_plans.pending_target is Some(_))
  let gen1 = v1.model.rule_plans.generation_of({
    workspace: ws1,
    scope: PolicyRoot,
  })
  v1.send(RulePlanFailed(ws1, PolicyRoot, gen1, "denied"))
  assert_eq(v1.model.rule_plans.pending_target, None)

  // 2. Manual policy choice clears pending_target before reply arrives.
  let (v2, _) = example_view()
  v2.send(ActionChosen(ToggleProblems(true)))
  v2.send(ProblemActivated(key_of(plan_problem())))
  assert_true(v2.model.rule_plans.pending_target is Some(_))
  v2.send(RulesPolicyChosen(AllRules))
  assert_eq(v2.model.rule_plans.pending_target, None)

  // 3. Activating a non-Rules problem clears pending_target.
  let (v3, _) = example_view()
  v3.send(ActionChosen(ToggleProblems(true)))
  v3.send(ProblemActivated(key_of(plan_problem())))
  assert_true(v3.model.rule_plans.pending_target is Some(_))
  v3.send(ProblemActivated(key_of(ears_problem())))
  assert_eq(v3.model.rule_plans.pending_target, None)

  // 4. Switching project/workspace clears pending_target from the previous workspace.
  let (v4, _) = example_view()
  v4.send(ActionChosen(ToggleProblems(true)))
  v4.send(ProblemActivated(key_of(plan_problem())))
  assert_true(v4.model.rule_plans.pending_target is Some(_))
  v4.send(HashChanged(ProjectRoute(id(2))))
  assert_eq(v4.model.rule_plans.pending_target, None)
}

///|
test "NAV-1: persisted open Problems drawer loads products on workspace load" {
  let model = Model::Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    window=Wide,
    bottom_panel=BottomPanelPrefs(
      open=true,
      tab=Problems,
      height=DiagnosticsHeight::default(),
    ),
  )
  let view : TestView = { app: { calls: [], }, model, page: [], }
  let p1 = project(1, "/code/research")
  let w1 = sample_workspace(1, "main", "/code/research", branch="main")
  view.send(ConnectionChanged(Connected))
  view.reply("app_info", info())
  view.reply("list_projects", [p1])
  view.reply("get_ui_config", default_ui_config())
  view.reply("list_profiles", profiles())
  assert_true(view.model.diagnostics.shows_problems())
  view.send(HashChanged(ProjectRoute(p1.id)))
  view.reply("open_project", p1)
  view.reply(
    "list_workspaces",
    @app.ProjectWorkspaces::Populated(@app.WorkspaceSet([w1], default_id=w1.id)),
  )
  assert_eq(view.model.products_load(w1.id), Loading)
  assert_true(view.waiting().contains("app:list_products"))
}

///|
test "NAV-3: activating a bundle-layer PolicyFile problem switches scope to Bundle and selects its rule on scoped RulePlanRead" {
  let (view, ws) = example_view()
  let design_src = src("urn:mc:src:design")
  let bundle_scope : @app.WireRuleScope = Bundle(source=design_src)
  let bundle_policy_path = "rules/team-design.yaml"
  let bundle_prob = problem(
    Error,
    Rule(rule="team-design-check"),
    PolicyFile(path=bundle_policy_path),
    "Bad bundle rule.",
  )
  let reply = @app.WorkspaceProblems::of_all(workspace=ws, problems=[
    bundle_prob,
  ])
  view.send(ProblemsLoaded(ws, view.model.problems.generation_of(ws), reply))
  view.send(ActionChosen(ToggleProblems(true)))
  view.send(ProblemActivated(key_of(bundle_prob)))
  assert_eq(view.model.rule_plans.scope, PolicyRoot)

  // Root plan lists the bundle-layer policy in `policies`, but does not contain its rules.
  let bundle_policy : @app.WirePolicy = {
    key: "bundle:design:rules/team-design.yaml",
    name: "rules/team-design.yaml",
    kind: RulePack,
    layer: BundleLayer(label="design"),
    declared_rule_count: 1,
    change_count: None,
    files: None,
    rules_can_have_weight: false,
    replaces_scoring: [],
    in_root_plan: false,
    in_bundle_plans: [design_src],
    file: None,
  }
  let root_plan = sample_plan(scope=PolicyRoot, policies=[bundle_policy], rules=[])
  let root_gen = view.model.rule_plans.generation_of({
    workspace: ws,
    scope: PolicyRoot,
  })
  view.app.calls.clear()
  view.send(RulePlanRead(ws, PolicyRoot, root_gen, Plan(root_plan)))

  // Scope switches to the bundle scope, retains pending_target on that scope, and requests its plan.
  assert_eq(view.model.rule_plans.scope, bundle_scope)
  assert_eq(
    view.model.rule_plans.policy,
    Policy(try! PolicyKey("bundle:design:rules/team-design.yaml")),
  )
  assert_eq(
    view.model.rule_plans.pending_target,
    Some({
      key: { workspace: ws, scope: bundle_scope, },
      target: PolicyAndRule(path=bundle_policy_path, name="team-design-check"),
    }),
  )
  assert_true(view.waiting().contains("app:read_rule_plan"))

  // Bundle-scoped reply selects the bundle policy and rule, clearing pending_target.
  let bundle_rule = sample_rule(
    name="team-design-check",
    policy="bundle:design:rules/team-design.yaml",
    defined_in=BundleLayer(label="design"),
  )
  let scoped_plan = sample_plan(scope=bundle_scope, policies=[bundle_policy], rules=[
    bundle_rule,
  ])
  let bundle_gen = view.model.rule_plans.generation_of({
    workspace: ws,
    scope: bundle_scope,
  })
  view.send(RulePlanRead(ws, bundle_scope, bundle_gen, Plan(scoped_plan)))
  assert_eq(view.model.rule_plans.pending_target, None)
  assert_eq(
    view.model.rule_plans.policy,
    Policy(try! PolicyKey("bundle:design:rules/team-design.yaml")),
  )
  assert_eq(view.model.rule_plans.selected_rule, Some(sel_of_rule(bundle_rule)))
}

///|
test "NAV-2: cold-load ConfigFilesLoaded rechecks configuration subject agreement and reverts mismatched editor" {
  let default_ui : @app.WorkspaceUiConfig = {
    nav_panel: LeftNav,
    panels: @app.PanelDockConfig::default(),
    dictionary: @app.DictionaryDisplayConfig::default(),
    source_kind: Default,
    source_origin: None,
    dictionary_source_kind: Default,
    dictionary_source_origin: None,
    scopes: [],
    problems: [],
  }
  let toml_entry : @app.ConfigFileEntry = {
    scope: Project,
    path: Some("/code/research/mission-control.toml"),
    format: Toml,
    exists: true,
    content: "[kb]\n",
    writable: true,
    active_in_loader: true,
    parse_error: None,
  }
  // 1. Mismatch on cold load reverts ConfigEditorSurface and clears focused_config_line.
  let (v1, _) = example_view()
  assert_false(v1.model.config_files is Ready(_))
  let mismatched = problem(
    Error,
    Configuration,
    Configuration(path=".mission-control/config.yaml"),
    "Invalid YAML.",
    line=4,
  )
  v1.send(ProblemActivated(key_of(mismatched)))
  assert_eq(v1.model.main_surface, ConfigEditorSurface(Project))
  assert_true(v1.model.focused_config_line() is Some(_))
  v1.send(
    ConfigFilesLoaded(v1.model.active_workspace_ref(), {
      entries: [toml_entry],
      effective_ui: default_ui,
    }),
  )
  assert_eq(v1.model.main_surface, PerspectiveSurface)
  assert_eq(v1.model.focused_config_line(), None)
  assert_eq(v1.model.pending_config_problem, None)

  // 2. Match on cold load keeps ConfigEditorSurface open and preserves focused_config_line.
  let (v2, _) = example_view()
  let matching = problem(
    Error,
    Configuration,
    Configuration(path="mission-control.toml"),
    "Invalid TOML.",
    line=4,
  )
  v2.send(ProblemActivated(key_of(matching)))
  v2.send(
    ConfigFilesLoaded(v2.model.active_workspace_ref(), {
      entries: [toml_entry],
      effective_ui: default_ui,
    }),
  )
  assert_eq(v2.model.main_surface, ConfigEditorSurface(Project))
  assert_true(v2.model.focused_config_line() is Some(_))
  assert_eq(v2.model.pending_config_problem, None)
}

///|
test "F8 on a cold board requests the problems once and follows the first result" {
  let view = delivery_view()
  view.press(NextProblem)
  assert_true(view.model.diagnostics.shows_problems())
  assert_eq(view.problem_calls(), 1)
  view.reply("list_workspace_problems", running_example(ws_id(1)))
  assert_eq(view.model.problems.selected, Some(key_of(plan_problem())))
}

///|
test "unmatched findings open read-only source once and ignore late replies" {
  let (view, _) = example_view()
  let first = doc_warning("AGENTS.md", "stray-markdown")
  let second = problem(
    Warning,
    Rule(rule="example"),
    Document(path="apps/cli/README.md"),
    "check this",
    line=2,
  )
  view.send(FindingActivated(first))
  view.refuse("list_products", "Products unavailable")
  let stale = view.take("read_workspace_source")
  view.send(FindingActivated(second))
  if view.waiting().contains("app:list_products") {
    view.refuse("list_products", "Products unavailable")
  }
  let reply : @app.DocumentText = { text: "one\ntwo", fingerprint: "fp", }
  view.reply("read_workspace_source", reply)
  assert_true(view.take_page().contains(ScrollToSourceLine(1)))
  let shown = view.model.main_surface
  guard shown is WorkspaceSource(req, Some(Ok("one\ntwo"))) else {
    fail("expected source")
  }
  assert_eq(req.path, "apps/cli/README.md")
  (stale.failure)("file removed")
  assert_eq(view.model.main_surface, shown)
  view.send(CloseWorkspaceSource)
  assert_eq(view.model.main_surface, PerspectiveSurface)
}
