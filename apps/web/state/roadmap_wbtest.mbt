// The transitions of the `Roadmap` view (`add-planning-concepts`, tasks 4.4 and
// 4.5).

///|
fn plan_document(title : String, path : String) -> @app.PlanningDocument {
  {
    title,
    name: "kb:\{path}",
    bundle_label: "kb",
    document_path: path,
    owner: Some("Billing team"),
    declared_type: None,
  }
}

///|
fn plan_milestone(
  title : String,
  id : String?,
  path : String,
  roadmaps~ : ReadOnlyArray[String] = ["kb:/2027.md"],
) -> @app.PlanningMilestone {
  {
    document: plan_document(title, path),
    id,
    target: Some("2027-02"),
    conditions: ["One customer pays."],
    workstream: None,
    products: [],
    roadmaps,
    status: Open,
    outcome: None,
    work: Counted({
      efforts: [],
      work_items: 0,
      pull_requests: 0,
      merged_pull_requests: 0,
    }),
    counterparts: [],
    attached: [],
  }
}

///|
fn plan_entry(title : String, path : String) -> @app.PlanningEntry {
  {
    milestone: {
      path,
      target: Some({
        title,
        name: "kb:\{path}",
        bundle_label: "kb",
        document_path: path,
        archived: false,
      }),
    },
    confidence: Some("medium"),
  }
}

///|
fn plan_report(
  workspace : @app.WorkspaceRef,
  scope : @app.WireReportScope,
) -> @app.PlanningReport {
  {
    workspace,
    scope,
    today: "2026-12-16",
    ledger: Read(
      missing=[],
      shared_has_records=false,
      set_aside_records=0,
      set_aside_discoveries=0,
    ),
    roadmaps: [
      {
        document: plan_document("Billing 2027", "/2027.md"),
        entries: [
          plan_entry("Beta", "/beta.md"),
          plan_entry("Launch", "/launch.md"),
        ],
      },
    ],
    milestones: [
      plan_milestone("Beta", Some("beta"), "/beta.md"),
      plan_milestone("Launch", Some("launch"), "/launch.md"),
      plan_milestone("Audit", None, "/audit.md", roadmaps=[]),
    ],
    workstreams: [],
    subtypes: [],
    problems: [],
  }
}

///|
fn campaign_candidate(
  project : @app.ProjectId,
  id : String,
  title : String,
  links~ : ReadOnlyArray[@app.WireLinkId] = [],
) -> @app.LinkCandidate raise {
  {
    entity: Effort(
      project~,
      effort_id=@app.WireEffortId(id),
      effort_kind=Campaign,
    ),
    title: Some(title),
    source: None,
    url: None,
    links,
    other_milestones: [],
  }
}

///|
/// The view with the plan of one project in the private scope.
fn roadmap_test_view() -> (TestView, @app.WorkspaceRef) raise {
  let view = TestView(strip=Home)
  view.send(ConnectionChanged(Connected))
  view.reply("app_info", info())
  let project = registered_project(1, "/code/p1")
  let workspace = sample_workspace(1, "ws-1", "/code/p1", branch="main")
  view.send(ProjectsListed([project]))
  view.send(
    WorkspacesListed(
      project.id,
      Populated(@app.WorkspaceSet([workspace], default_id=workspace.id)),
    ),
  )
  view.send(ActionChosen(OpenProject(project)))
  view.send(ActionChosen(SetProductsMode(Roadmap)))
  let target : @app.WorkspaceRef = {
    project: project.id,
    workspace: workspace.id,
  }
  view.reply(
    "list_planning",
    @app.WorkspacePlanning::Available(plan_report(target, Private)),
  )
  view.take_page() |> ignore
  (view, target)
}

///|
fn TestView::asked(self : TestView, command : String) -> Bool {
  self.waiting().contains(@app.wire_name(command))
}

///|
fn opened_milestone(view : TestView) -> String? {
  view.model
  .planning_report()
  .bind(report => view.model.open_milestone(report))
  .map(item => item.document.title)
}

///|
test "Delivery opens across projects and keeps equal document names apart" {
  let view = connected_view()
  let first = sample_workspace(1, "research", "/code/research", branch="main")
  let second = sample_workspace(2, "docs", "/work/docs", branch="main")
  let a : @app.WorkspaceRef = { project: id(1), workspace: first.id, }
  let b : @app.WorkspaceRef = { project: id(2), workspace: second.id, }
  view.send(ActionChosen(SelectStripItem(Delivery)))
  assert_eq(view.model.open_id(), None)
  assert_eq(view.model.delivery_tab(), RoadmapsTab)
  assert_true(view.model.delivery_loading())
  for (workspace_ref, ws) in [(a, first), (b, second)] {
    view.send(
      WorkspacesListed(
        workspace_ref.project,
        Populated(@app.WorkspaceSet([ws], default_id=ws.id)),
      ),
    )
    view.reply(
      "list_planning",
      @app.WorkspacePlanning::Available(plan_report(workspace_ref, Private)),
    )
  }
  assert_false(view.model.delivery_loading())
  assert_eq(view.model.delivery_reports().map(r => r.workspace), [a, b])
  view.send(
    Roadmap(ShowMilestone(b, "kb:/launch.md", roadmap=Some("kb:/2027.md"))),
  )
  assert_eq(view.model.active_workspace_ref(), Some(b))
  assert_eq(view.model.delivery_tab(), MilestonesTab)
  assert_eq(view.model.roadmap.selected_workspace, Some(b))
  view.send(Roadmap(FilterWork(OpenItems)))
  assert_eq(view.model.roadmap.work_filter, OpenItems)
  view.send(Roadmap(ProjectChosen(Some(a.project))))
  assert_eq(view.model.delivery_reports().map(r => r.workspace), [a])
  assert_eq(view.model.roadmap.selected_workspace, None)
  view.send(Roadmap(ShowMilestone(b, "kb:/launch.md", roadmap=None)))
  assert_eq(view.model.roadmap.selected_workspace, None)
  view.send(Roadmap(DeliveryTabChosen(ReviewTab)))
  assert_eq(view.model.open_id(), Some(a.project))
  view.send(ActionChosen(NavigateBack))
  assert_eq(view.model.delivery_tab(), MilestonesTab)
  assert_eq(view.model.roadmap.project, Some(a.project))
  view.send(ActionChosen(SetPerspective(Plan)))
  view.send(ActionChosen(SelectStripItem(Delivery)))
  assert_eq(view.model.roadmap.project, None)
  view.send(WorkspacesFailed(a.project, "unavailable"))
  assert_eq(view.model.delivery_reports().map(r => r.workspace), [b])
  assert_eq(view.model.delivery_problems().length(), 1)
}

///|
test "Delivery tabs wrap with no project, and Build lists tracked runs" {
  let view = connected_view()
  view.send(ActionChosen(SelectStripItem(Delivery)))
  assert_eq(view.model.delivery_tab().move_tab("ArrowLeft"), Some(CampaignsTab))
  view.send(Roadmap(DeliveryTabChosen(ReviewTab)))
  assert_eq(
    view.model.delivery_tab().move_tab("ArrowRight"),
    Some(CampaignsTab),
  )
  assert_true(view.asked("list_tracked_runs"))
  view.send(Roadmap(DeliveryTabChosen(BuildTab)))
  assert_eq(
    view.model.delivery_tab().move_tab("ArrowLeft"),
    Some(MilestonesTab),
  )
  view.send(Roadmap(DeliveryTabChosen(MilestonesTab)))
  assert_eq(view.model.delivery_tab().move_tab("Home"), Some(RoadmapsTab))
  assert_eq(view.model.delivery_tab().move_tab("End"), Some(CampaignsTab))
  assert_eq(view.model.open_id(), None)
}

///|
test "the roadmap opens a milestone, goes back to its row, and keeps it through a document" {
  let (view, workspace) = roadmap_test_view()
  guard view.model.planning_report() is Some(report) else { fail("no plan") }
  assert_eq(
    view.model.open_roadmap(report).map(item => item.document.title),
    Some("Billing 2027"),
  )
  assert_eq(opened_milestone(view), None)
  view.send(
    Roadmap(
      ShowMilestone(workspace, "kb:/launch.md", roadmap=Some("kb:/2027.md")),
    ),
  )
  assert_eq(opened_milestone(view), Some("Launch"))
  assert_true(
    view.take_page().contains(FocusElementId(delivery_milestone_title_id)),
  )

  // Back from the document shows the same milestone.
  view.send(ProductsOpenLinkedDocument(Some("kb"), "/launch.md"))
  assert_true(view.model.strip is Knowledge)
  view.send(ActionChosen(NavigateBack))
  assert_true(view.model.delivery_planning())
  assert_eq(view.model.delivery_tab(), MilestonesTab)
  assert_eq(opened_milestone(view), Some("Launch"))
  view.take_page() |> ignore
  view.send(Roadmap(RoadmapReturned))
  assert_eq(view.model.delivery_tab(), RoadmapsTab)
  assert_eq(opened_milestone(view), Some("Launch"))
  assert_true(
    view
    .take_page()
    .contains(
      FocusElementId(
        delivery_milestone_row_id(workspace, "kb:/2027.md", "kb:/launch.md"),
      ),
    ),
  )
}

///|
test "each scope has its own data, and the old one stays until the new one comes" {
  let (view, target) = roadmap_test_view()
  view.send(Roadmap(ScopeChosen(Published)))
  guard view.model.roadmap_content() is PlanReady(report, is_reading=true) else {
    fail("the page is empty")
  }
  assert_eq(report.scope, Private)
  view.reply(
    "list_planning",
    @app.WorkspacePlanning::Available(plan_report(target, Published)),
  )
  guard view.model.roadmap_content() is PlanReady(report, is_reading=false) else {
    fail("no shared plan")
  }
  assert_eq(report.scope, Published)

  // A reply to an older request does not replace a newer one.
  let older = view.model.roadmap.next_request
  view.send(Roadmap(RefreshRequested))
  view.send(Roadmap(RefreshRequested))
  view.send(
    Roadmap(
      PlanningListed(
        target.workspace,
        Published,
        older,
        Ok(Unavailable("old reply")),
      ),
    ),
  )
  assert_true(view.model.roadmap_content() is PlanReady(_, ..))
}

///|
test "a selection of work saves in one step, shows the private records and can be undone" {
  let (view, target) = roadmap_test_view()
  view.send(Roadmap(LinksOpened("kb:/beta.md")))
  let old_link = @app.WireLinkId("link-old")
  let sign_up = campaign_candidate(target.project, "sign-up", "Sign-up")
  let edits = campaign_candidate(target.project, "edits", "Invoice edits", links=[
    old_link,
  ])
  view.reply(
    "read_milestone_work",
    @app.MilestoneWorkReply::Ready({
      milestone_id: @app.WireMilestoneId("beta"),
      recorded_as: "human:alex",
      candidates: [sign_up, edits],
      missing: [],
    }),
  )
  // No change, no request.
  view.send(Roadmap(LinksSaved))
  assert_false(view.model.roadmap.is_saving())
  view.send(Roadmap(WorkToggled(sign_up)))
  view.send(Roadmap(WorkToggled(edits)))
  guard view.model.roadmap.form is Some((_, Links(draft))) else {
    fail("no panel")
  }
  assert_eq(draft.counts(), (1, 1))
  assert_true(draft.is_selected(sign_up))
  assert_false(draft.is_selected(edits))
  view.send(Roadmap(LinksSaved))
  assert_true(view.model.roadmap.is_saving())

  // A refusal keeps the selection and shows the reason.
  view.reply(
    "change_milestone_work",
    @app.ChangeMilestoneWorkReply::Refused("The effort is unknown."),
  )
  guard view.model.roadmap.form is Some((_, Links(draft))) else {
    fail("the panel closed")
  }
  assert_eq(draft.problem, Some("The effort is unknown."))
  assert_eq(draft.counts(), (1, 1))
  view.send(Roadmap(LinksSaved))
  let new_link = @app.WireLinkId("plan-1")
  view.reply(
    "change_milestone_work",
    @app.ChangeMilestoneWorkReply::Changed({
      added: [new_link],
      removed: [edits.entity],
    }),
  )
  assert_true(view.model.roadmap.form is None)
  guard view.model.roadmap.saved is Some(saved) else { fail("nothing saved") }
  assert_eq(saved.summary(), "1 link added, 1 link removed.")
  assert_true(view.take_page().contains(FocusElementId(roadmap_undo_id)))

  // `Undo` asks for the opposite change.
  view.send(Roadmap(LinksUndone))
  let request : @app.ChangeMilestoneWorkRequest = @json.from_json(
    view.request("change_milestone_work"),
  )
  assert_eq(request.add, [edits.entity])
  assert_eq(request.remove, [new_link])
  view.reply(
    "change_milestone_work",
    @app.ChangeMilestoneWorkReply::Changed({
      added: [old_link],
      removed: [sign_up.entity],
    }),
  )
  assert_eq(
    view.model.roadmap.saved.map(SavedLinks::summary),
    Some("The links are as they were before."),
  )
}

///|
test "a lost connection keeps the selection and says that the result is not known" {
  let (view, target) = roadmap_test_view()
  view.send(Roadmap(LinksOpened("kb:/beta.md")))
  let sign_up = campaign_candidate(target.project, "sign-up", "Sign-up")
  view.reply(
    "read_milestone_work",
    @app.MilestoneWorkReply::Ready({
      milestone_id: @app.WireMilestoneId("beta"),
      recorded_as: "human:alex",
      candidates: [sign_up],
      missing: [],
    }),
  )
  view.send(Roadmap(WorkToggled(sign_up)))
  view.send(Roadmap(LinksSaved))
  view.send(ConnectionChanged(Reconnecting))
  assert_false(view.model.roadmap.is_saving())
  guard view.model.roadmap.form is Some((_, Links(draft))) else {
    fail("the panel closed")
  }
  assert_eq(draft.problem, Some(lost_write_text))
  assert_eq(draft.counts(), (1, 0))
}

///|
test "a result needs a text, and then the view reads the plan again" {
  let (view, _) = roadmap_test_view()
  view.send(Roadmap(MilestoneOpened("kb:/beta.md", roadmap=None)))
  view.send(Roadmap(ResultOpened))
  view.send(Roadmap(ResultSummaryTyped("  ")))
  view.send(Roadmap(ResultSaved))
  guard view.model.roadmap.form is Some((_, Result(draft))) else {
    fail("no form")
  }
  assert_eq(draft.problem, Some("Say how you checked the conditions."))
  assert_false(view.model.roadmap.is_saving())
  view.send(Roadmap(ResultStatusChosen(PartiallyAchieved)))
  view.send(Roadmap(ResultSummaryTyped("One of two customers pays.")))
  view.send(Roadmap(ResultSaved))
  let request : @app.RecordMilestoneResultRequest = @json.from_json(
    view.request("record_milestone_result"),
  )
  assert_eq(request.status, PartiallyAchieved)
  view.reply(
    "record_milestone_result",
    @app.RecordMilestoneResultReply::Recorded({
      status: PartiallyAchieved,
      producer: "human:alex",
      recorded_at: @app.UnixMillis(1_797_379_200_000L),
      summary: "One of two customers pays.",
    }),
  )
  assert_true(view.model.roadmap.form is None)
  assert_true(view.asked("list_planning"))
}

///|
test "a milestone without an id has no panel and no form" {
  let (view, _) = roadmap_test_view()
  view.send(Roadmap(MilestoneOpened("kb:/audit.md", roadmap=None)))
  view.send(Roadmap(LinksOpened("kb:/audit.md")))
  view.send(Roadmap(ResultOpened))
  view.send(Roadmap(AgentAsked))
  assert_true(view.model.roadmap.form is None)
  assert_false(view.model.agents.open)
}

///|
test "the agent starts read-only with the milestone, and a suggestion links only when the person says so" {
  let (view, target) = roadmap_test_view()
  view.send(Roadmap(MilestoneOpened("kb:/beta.md", roadmap=None)))
  view.send(Roadmap(AgentAsked))
  let draft = view.model.agents.composer
  assert_true(view.model.agents.open)
  assert_true(draft.action is LinkWork)
  assert_true(draft.mutation_policy is ReadOnly)
  assert_eq(draft.target_label, Some("Beta"))
  guard draft.target is Some(ResourceTarget(resource_id~, ..)) else {
    fail("no target")
  }
  assert_eq(resource_id, "milestone:beta")
  assert_false(AgentAuthoringAction::all().contains(LinkWork))

  let suggestion : @app.LinkSuggestion = {
    work: campaign_candidate(target.project, "sign-up", "Sign-up"),
    reason: "It removes the call.",
    sources: [],
  }
  let key : SuggestionKey = {
    session_id: "s1",
    turn_id: "t1",
    entity: suggestion.work.entity,
  }
  view.send(Roadmap(SuggestionDismissed(key)))
  assert_false(view.asked("change_milestone_work"))
  view.send(Roadmap(SuggestionReopened(key)))
  view.send(
    Roadmap(SuggestionAccepted(key, @app.WireMilestoneId("beta"), suggestion)),
  )
  assert_true(view.model.roadmap.suggestion(key) is Saving)
  let request : @app.ChangeMilestoneWorkRequest = @json.from_json(
    view.request("change_milestone_work"),
  )
  assert_eq(
    request.rationale.to_string(),
    "It removes the call. An agent suggested this link.",
  )
  view.reply(
    "change_milestone_work",
    @app.ChangeMilestoneWorkReply::Changed({
      added: [@app.WireLinkId("plan-1")],
      removed: [],
    }),
  )
  assert_true(view.model.roadmap.suggestion(key) is Linked(_, _, None))
  view.send(Roadmap(SuggestionUndone(key)))
  view.refuse("change_milestone_work", "no answer")
  assert_true(view.model.roadmap.suggestion(key) is Linked(_, _, Some(_)))
  // The control was off during the save, so it takes the focus again.
  assert_eq(key.control_id(), "mc-rm-suggestion-s1-t1-effort:Campaign:sign-up")
}

///|
test "a long reason of an agent keeps the text that says who suggested the link" {
  guard suggestion_rationale("é".repeat(5000)) is Some(rationale) else {
    fail("no rationale")
  }
  assert_true(rationale.to_string().has_suffix("An agent suggested this link."))
}

///|
test "dates and names have the form for a person" {
  assert_eq(plan_date_text("2027-02-05"), "5 Feb 2027")
  assert_eq(plan_date_text("2027-11"), "Nov 2027")
  assert_eq(plan_date_text("soon"), "soon")
  assert_eq(plan_date_text("2027-13"), "2027-13")
  assert_eq(utc_day_text(@app.UnixMillis(0L)), "1 Jan 1970")
  assert_eq(utc_day_text(@app.UnixMillis(951_782_400_000L)), "29 Feb 2000")
  assert_eq(utc_day_text(@app.UnixMillis(1_798_761_599_999L)), "31 Dec 2026")
  assert_eq(producer_text("human:alex@example.com"), "alex@example.com")
  assert_eq(producer_text("pm:alex"), "pm:alex")
}

///|
test "a plan that loads when the page is hidden loads again after the return" {
  let (view, target) = roadmap_test_view()
  view.send(ActionChosen(SelectStripItem(Intent)))
  view.send(ActionChosen(SetProductsMode(Roadmap)))
  view.send(Roadmap(RefreshRequested))
  let load = () => {
    view.model.roadmap.load_of(target.workspace, view.model.roadmap.scope)
  }
  view.send(Roadmap(ScopeChosen(Published)))
  assert_true(load() is Loading)
  let epoch = view.model.read_epoch
  guard view.model.roadmap.reads
    .iter()
    .find_first(read => read.scope is Published)
    is Some(read) else {
    fail("no read")
  }
  view.send(PageVisibilityChanged(PageHidden))
  view.send(PageVisibilityChanged(PageVisible))
  // The reply of the old read comes too late, and a new read waits for its own.
  view.send(
    ScopedReply(
      epoch,
      Roadmap(
        PlanningListed(target.workspace, Published, read.request, Err("late")),
      ),
    ),
  )
  assert_true(load() is Loading)
  guard view.model.roadmap.reads
    .iter()
    .find_first(read => read.scope is Published)
    is Some(again) else {
    fail("no new read")
  }
  assert_true(again.request > read.request)
}

///|
test "the reason for a link does not have the title of the document" {
  let (view, _) = roadmap_test_view()
  view.take_page() |> ignore
  view.send(Roadmap(LinksOpened("kb:/beta.md")))
  guard view.model.roadmap.form is Some((_, Links(draft))) else {
    fail("no panel")
  }
  assert_eq(draft.why, "This work is part of the milestone beta.")
  // The control is not on the page now, so the title of the panel has the focus.
  assert_true(view.take_page().contains(FocusElementId(roadmap_links_title_id)))
}

///|
test "a result that a person started stays when another form opens" {
  let (view, _) = roadmap_test_view()
  view.send(Roadmap(MilestoneOpened("kb:/beta.md", roadmap=None)))
  view.send(Roadmap(ResultOpened))
  view.send(Roadmap(ResultStatusChosen(NotAchieved)))
  view.send(Roadmap(ResultSummaryTyped("Nobody pays yet.")))
  view.send(Roadmap(MilestoneOpened("kb:/launch.md", roadmap=None)))
  view.send(Roadmap(LinksOpened("kb:/launch.md")))
  view.send(Roadmap(ResultOpened))
  guard view.model.roadmap.form is Some((_, Result(draft))) else {
    fail("no form")
  }
  assert_eq(draft.summary, "")
  view.send(Roadmap(MilestoneOpened("kb:/beta.md", roadmap=None)))
  view.send(Roadmap(ResultOpened))
  guard view.model.roadmap.form is Some((_, Result(draft))) else {
    fail("no form")
  }
  assert_eq(draft.summary, "Nobody pays yet.")
  assert_true(draft.status is NotAchieved)
  // `Cancel` removes the text.
  view.send(Roadmap(FormClosed))
  view.send(Roadmap(ResultOpened))
  guard view.model.roadmap.form is Some((_, Result(draft))) else {
    fail("no form")
  }
  assert_eq(draft.summary, "")
}

///|
test "a saved result does not take the focus from a different page" {
  let (view, _) = roadmap_test_view()
  view.send(Roadmap(MilestoneOpened("kb:/beta.md", roadmap=None)))
  view.send(Roadmap(ResultOpened))
  view.send(Roadmap(ResultSummaryTyped("It works.")))
  view.send(Roadmap(ResultSaved))
  view.send(Roadmap(MilestoneOpened("kb:/launch.md", roadmap=None)))
  view.take_page() |> ignore
  view.reply(
    "record_milestone_result",
    @app.RecordMilestoneResultReply::Recorded({
      status: Achieved,
      producer: "human:alex",
      recorded_at: @app.UnixMillis(1_797_379_200_000L),
      summary: "It works.",
    }),
  )
  assert_false(view.take_page().contains(FocusElementId(main_title_id)))
  assert_eq(opened_milestone(view), Some("Launch"))
}
