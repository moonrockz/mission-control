///|
fn issue_test_case() -> (TestView, SavedIssue, @app.IssuePlanReply) raise {
  let view = TestView(strip=Home)
  view.send(ConnectionChanged(Connected))
  view.reply("app_info", info())
  let project = registered_project(1, "/code/calendar")
  let ws = test_ws(1, project.path, "main")
  let target : @app.WorkspaceRef = { project: project.id, workspace: ws.id, }
  view.send(ProjectsListed([project]))
  view.send(
    WorkspacesListed(
      project.id,
      Populated(@app.WorkspaceSet([ws], default_id=ws.id)),
    ),
  )
  let issue : @app.IssueSnapshot = {
    url: "https://github.com/example/calendar/issues/42",
    node_id: "I_example42",
    title: "Keep reminders",
    state: "open",
  }
  let row : @app.IssuePlanRow = {
    work: {
      id: Some(@app.WorkItemRef("work-42")),
      source: Issue(issue),
      observed_at: @app.UnixMillis::zero(),
      promotion: None,
      delivery: None,
    },
    pending: false,
    reviewed: false,
    comparison: "reviewed-pair",
    followed: true,
    slug: None,
    proposal: None,
    purpose: "",
    scope: "",
    product: None,
    drift: false,
    tasks_done: 0,
    tasks_total: 0,
    pull_request: None,
    ready: false,
    handed_off: false,
    notice: None,
  }
  let reply : @app.IssuePlanReply = {
    guided: false,
    usage: Some(ApiKey),
    host: "Linux",
    rows: [row],
    candidates: [],
    bundles: ["kb"],
    preview: None,
    stamp: "fresh",
    sources: [{ reference: "S1", text: issue.title, }],
    suggestions: [],
    notice: None,
  }
  let saved : SavedIssue = { target, issue, row, }
  view.send(IssuePlan(Reply(view.model.issues.epoch, target, Ok(reply))))
  (view, saved, reply)
}

///|
test "Following is private interest and assignment follows a verified node despite rename" {
  let (view, saved, reply) = issue_test_case()
  let key = saved.key()
  view.send(TodayActionChosen(key))
  @expect.expect_all(s => {
    s.expect(view.model.today().following.length()).to_equal(1)
    s.expect(view.model.today().action_items.length()).to_equal(0)
    s.expect(view.model.today().selection()).to_equal(Some(key))
  })
  let assigned = {
    ..sample_work_item(
      id="other",
      title=saved.issue.title,
      source_kind=GitHub,
      url=Some(saved.issue.url),
    ),
    kind: Issue,
    github_node: Some("different"),
  }
  let report : @app.WorkspaceWorkReport = {
    workspace: saved.target.workspace,
    configured: true,
    actor: Authenticated(login="user", sources=[GitHub]),
    sources: [
      { kind: GitHub, label: "GitHub", status: Available(item_count=1), },
    ],
    items: [assigned],
    problems: [],
  }
  view.send(WorkListed(saved.target.project, 1, report))
  assert_eq(view.model.today().following.length(), 1)
  let renamed = {
    ..assigned,
    id: "renamed",
    external_id: "renamed",
    github_node: Some(saved.issue.node_id),
    url: Some("https://github.com/example/beta/issues/42"),
  }
  view.send(
    WorkListed(saved.target.project, 1, {
      ..report,
      items: [assigned, renamed],
    }),
  )
  let facts = view.model.today()
  @expect.expect_all(s => {
    s.expect(facts.following.length()).to_equal(0)
    s.expect(facts.action_items.length()).to_equal(2)
    s.expect(facts.selection()).to_equal(Some(key))
  })
  view.send(IssuePlan(Visit(saved, Proposal)))
  view.reply("issue_plan", reply)
  view.send(IssuePlan(Page(IntentDraft)))
  assert_eq(view.model.strip, Knowledge)
  view.send(IssuePlan(Today))
  @expect.expect_all(s => {
    s.expect(view.model.strip).to_equal(Home)
    s.expect(view.model.today().selection()).to_equal(Some(key))
    s
    .expect(
      view
      .take_page()
      .contains(FocusElementId(FocusTarget::TodaySelection.id())),
    )
    .to_equal(true)
  })
}

///|
test "Issue suggestions require consent and a fresh recheck. Applying cannot save a file" {
  let (view, saved, reply) = issue_test_case()
  let send = (event : IssueEvent) => view.send(IssuePlan(event))
  send(Visit(saved, Proposal))
  view.reply("issue_plan", reply)
  send(Edit(Why, "Keep my edits"))
  send(Assist(Draft))
  send(Edit(Excerpt, "omitted"))
  send(ShowSources)
  let sources = view.take("issue_plan")
  assert_false(sources.request.contains("omitted"))
  (sources.success)(ToJson::to_json(reply).stringify())
  assert_false(view.waiting().contains(@app.wire_name("issue_plan")))
  send(Ask)
  let result = {
    ..reply,
    suggestions: [
      { field: "why", text: "Unselected", evidence: "S1", },
      { field: "changes", text: "Suggested", evidence: "S1", },
    ],
  }
  view.reply("issue_plan", result)
  send(Revise(1, "Edited"))
  send(Edit(Answer, "Single events only."))
  send(AnswerScope)
  send(Apply)
  let check = view.take("issue_plan")
  assert_true(check.request.contains("Recheck"))
  (check.success)(ToJson::to_json(reply).stringify())
  guard view.model.issues.plan is Some(p) else {
    fail("lost the unsaved draft")
  }
  @expect.expect_all(s => {
    s.expect(p.proposal.why).to_equal("Keep my edits")
    s.expect(p.proposal.changes).to_equal("Edited\nSingle events only.")
    s.expect(p.preview is None).to_equal(true)
    s
    .expect(view.waiting().contains(@app.wire_name("issue_plan")))
    .to_equal(false)
  })
  send(Preview)
  view.reply("issue_plan", { ..reply, preview: Some("reviewed"), })
  send(Back)
  send(Confirm)
  assert_false(view.waiting().contains(@app.wire_name("issue_plan")))
}

///|
test "Subscription refuses a changed source before export. Settings never submit a request" {
  let (view, saved, reply) = issue_test_case()
  let offer = { ..reply, guided: true, usage: Some(Subscription), }
  let send = (e : IssueEvent) => view.send(IssuePlan(e))
  send(Visit(saved, Proposal))
  view.reply("issue_plan", reply)
  send(Edit(Why, "Draft"))
  send(Assist(Draft))
  send(ShowSources)
  view.reply("issue_plan", offer)
  send(Ask)
  let check = view.take("issue_plan")
  assert_true(check.request.contains("Recheck"))
  (check.success)(ToJson::to_json({ ..offer, stamp: "changed", }).stringify())
  assert_false(
    view.model.issues.plan is Some({ assist: External(_, _, _), .. }),
  )
  send(Assist(Draft))
  send(Preferences)
  let prefs : @app.ClaudePreferences = {
    account_default: None,
    override_method: None,
    account_profile_id: None,
    assist_profile_id: None,
    guided: false,
    usage: Some(ExistingConnection),
    host: "Linux",
    revision: "v1",
    notice: "Choose a connection",
    available: false,
  }
  view.reply("claude_preferences", prefs)
  view.send(ClaudePreference(Edit(Account)))
  view.send(ClaudePreference(Choose(Some(ApiKey))))
  view.send(ClaudePreference(Cancel))
  assert_false(view.waiting().contains(@app.wire_name("claude_preferences")))
  view.send(ClaudePreference(Edit(Account)))
  view.send(ClaudePreference(Choose(Some(Subscription))))
  view.send(ClaudePreference(Save))
  let write = view.take("claude_preferences")
  assert_true(write.request.contains("v1"))
  (write.success)(
    ToJson::to_json({
      ..prefs,
      account_default: Some(Subscription),
      guided: true,
      usage: Some(Subscription),
    }).stringify(),
  )
  view.send(CloseSettings)
  assert_true(
    view.model.issues.plan
    is Some({ proposal: { why: "Draft", .. }, assist: Choosing(_), .. }),
  )
  assert_false(view.waiting().contains(@app.wire_name("issue_plan")))
}

///|
test "Setup subscription validates before export, keeps edits and rejects changed access" {
  let offer = {
    ..assist_fixture(),
    guided: true,
    usage: Some(Subscription),
    providers: [],
  }
  let view = assist_view(offer)
  view.assist(Open)
  view.reply("setup_assist", offer)
  view.assist(Ask)
  let check = view.take("setup_assist")
  assert_true(check.request.contains("Recheck"))
  (check.success)(ToJson::to_json({ ..offer, stamp: "revoked", }).stringify())
  assert_true(view.model.setup.panel is Unavailable(_))
  view.assist(Open)
  view.reply("setup_assist", offer)
  view.assist(Ask)
  view.reply("setup_assist", offer)
  guard view.model.setup.panel is External(_, packet, _) else {
    fail("no guided request")
  }
  assert_false(packet.contains("/code/moonbase"))
  view.assist(Response("{}"))
  view.assist(ReadReturn)
  view.reply("setup_assist", { ..offer, stamp: "changed", })
  assert_true(view.model.setup.panel is Unavailable(_))
}

///|
test "Existing connection chooses only its approved route, rejects changed settings and ignores a late reply" {
  let (view, saved, reply) = issue_test_case()
  let offer = { ..reply, usage: Some(ExistingConnection), }
  let send = (event : IssueEvent) => view.send(IssuePlan(event))
  send(Visit(saved, Proposal))
  view.reply("issue_plan", offer)
  send(Edit(Why, "Preserve manual text"))
  send(Assist(Draft))
  send(ShowSources)
  view.reply("issue_plan", offer)
  send(Ask)
  let pending = view.take("issue_plan")
  assert_true(pending.request.contains("Suggest"))
  view.send(OpenSettingsTab(ClaudeCode))
  let cancel = view.take("issue_plan")
  assert_true(cancel.request.contains("Cancel"))
  (pending.success)(
    ToJson::to_json({
      ..offer,
      suggestions: [{ field: "why", text: "late", evidence: "S1", }],
    }).stringify(),
  )
  assert_eq(view.model.settings, Open(ClaudeCode))
  view.send(CloseSettings)
  send(ShowSources)
  view.reply("issue_plan", { ..offer, guided: true, })
  send(Ask)
  let transfer = view.take("issue_plan")
  assert_true(transfer.request.contains("Recheck"))
  (transfer.success)(ToJson::to_json(offer).stringify())
  @expect.expect_all(s => {
    s
    .expect(view.model.issues.plan is Some({ assist: External(_, _, _), .. }))
    .to_equal(false)
    s
    .expect(
      view.model.issues.plan
      is Some({ proposal: { why: "Preserve manual text", .. }, .. }),
    )
    .to_equal(true)
    s
    .expect(view.waiting().contains(@app.wire_name("issue_plan")))
    .to_equal(false)
  })
}

///|
test "An invented issue reference or unknown provider failure never enters the user's draft" {
  let (view, saved, reply) = issue_test_case()
  let send = (event : IssueEvent) => view.send(IssuePlan(event))
  send(Visit(saved, Proposal))
  view.reply("issue_plan", reply)
  send(Edit(Why, "Keep"))
  send(Assist(Draft))
  send(ShowSources)
  view.reply("issue_plan", reply)
  send(Ask)
  view.reply("issue_plan", {
    ..reply,
    suggestions: [{ field: "why", text: "No proof", evidence: "unknown", }],
  })
  assert_false(
    view.model.issues.plan is Some({ assist: Suggestions(_, _, _), .. }),
  )
  send(Assist(Draft))
  send(ShowSources)
  view.reply("issue_plan", reply)
  send(Ask)
  let call = view.take("issue_plan")
  (call.failure)("raw provider output · /private/secret")
  guard view.model.issues.plan is Some(plan) else { fail("lost user edits") }
  @expect.expect_all(s => {
    s.expect(plan.problem.unwrap_or("").contains("/private")).to_equal(false)
    s.expect(plan.row is None).to_equal(true)
  })
  send(Refresh)
  view.reply("issue_plan", reply)
  assert_eq(view.model.issues.plan.map(p => p.proposal.why), Some("Keep"))
}

///|
test "Only approved diagnostics can seed a local feedback draft, and stale preferences are refused" {
  let (view, _, _) = issue_test_case()
  let prefs : @app.ClaudePreferences = {
    usage: Some(ApiKey),
    account_default: Some(ExistingConnection),
    override_method: Some(ApiKey),
    account_profile_id: Some("private-account"),
    assist_profile_id: Some("private-assistance"),
    host: "Linux",
    revision: "rev",
    notice: "private-error",
    available: true,
    guided: false,
  }
  view.send(OpenSettingsTab(ClaudeCode))
  view.reply("claude_preferences", prefs)
  let send = (event : ClaudeEvent) => view.send(ClaudePreference(event))
  send(Diagnose(AgentFollowup, TimedOut))
  guard view.model.claude.diagnostic is Some(draft) else {
    fail("summary unavailable")
  }
  assert_false(draft.text.contains("private-"))
  assert_true(draft.text.contains("agent_followup"))
  send(EditSummary("Edited locally"))
  assert_eq(
    view.model.claude.diagnostic.map(d => d.text),
    Some("Edited locally"),
  )
  send(Discard)
  assert_true(view.model.claude.diagnostic is None)
  assert_false(view.waiting().contains(@app.wire_name("claude_preferences")))
  send(CheckDefault)
  view.reply("claude_preferences", {
    ..prefs,
    account_profile_id: Some("other"),
  })
  assert_true(view.model.claude.problem is Some(_))
  assert_eq(view.model.claude.report, Some(prefs))
  send(Edit(Account))
  send(Choose(Some(Subscription)))
  send(Save)
  let save = view.take("claude_preferences")
  assert_true(save.request.contains("SaveDefault"))
  let updated = {
    ..prefs,
    account_default: Some(Subscription),
    revision: "new",
    account_profile_id: Some("subscription"),
  }
  (save.success)(ToJson::to_json(updated).stringify())
  assert_eq(view.model.claude.report, Some(updated))
  send(Restore)
  send(Save)
  let reset = view.take("claude_preferences")
  assert_true(
    reset.request.contains("ClearMethod") && reset.request.contains("new"),
  )
  (reset.success)(
    ToJson::to_json({
      ..updated,
      override_method: None,
      usage: Some(Subscription),
      guided: true,
      assist_profile_id: updated.account_profile_id,
    }).stringify(),
  )
  assert_eq(view.model.claude.report.bind(r => r.usage), Some(Subscription))
}

///|
test "Settings cancel a pending setup turn and return to edited sources for a fresh review" {
  let offer = assist_fixture()
  let view = assist_view(offer)
  view.assist(Open)
  view.reply("setup_assist", offer)
  view.assist(Source("readme"))
  view.assist(Work("I design systems"))
  view.assist(Ask)
  let old = view.take("setup_assist")
  view.send(OpenSettingsTab(ClaudeCode))
  let cancel = view.take("setup_assist")
  assert_true(cancel.request.contains("CancelSetupAssist"))
  view.send(CloseSettings)
  let inspect = view.take("setup_assist")
  assert_true(inspect.request.contains("Inspect"))
  (old.success)(ToJson::to_json(offer).stringify())
  (inspect.success)(
    ToJson::to_json({
      ..offer,
      stamp: "new",
      guided: true,
      usage: Some(ExistingConnection),
      providers: [],
    }).stringify(),
  )
  guard view.model.setup.panel is Sources(review) else {
    fail("missing local source selection")
  }
  @expect.expect_all(s => {
    s.expect(review.input.work).to_equal("I design systems")
    s.expect(review.input.sources).to_equal(["product-0"])
    s.expect(review.input.stamp).to_equal("new")
    s
    .expect(view.waiting().contains(@app.wire_name("setup_assist")))
    .to_equal(false)
  })
}

///|
test "Unsaved input survives closing the editor, a failed preview and loss of list access" {
  let (view, saved, reply) = issue_test_case()
  let send = (event : IssueEvent) => view.send(IssuePlan(event))
  send(Visit(saved, Proposal))
  view.reply("issue_plan", reply)
  send(Edit(Why, "Saved in this tab only"))
  send(Today)
  send(VisitAssist(saved))
  send(EndAssist)
  send(Visit(saved, Proposal))
  view.reply("issue_plan", reply)
  assert_eq(
    view.model.issues.plan.map(p => p.proposal.why),
    Some("Saved in this tab only"),
  )
  send(Leave)
  send(Visit(saved, Proposal))
  view.reply("issue_plan", reply)
  send(Preview)
  let preview = view.take("issue_plan")
  (preview.failure)("Access denied")
  assert_true(
    view.model.issues.plan
    is Some({ row: None, retry: Some(_), preview: None, .. }),
  )
  send(Refresh)
  let reservation = {
    ..reply,
    rows: [{ ..saved.row, pending: true, slug: Some("calendar-reminders"), }],
  }
  view.reply("issue_plan", reservation)
  send(Preview)
  let retry = view.take("issue_plan")
  @expect.expect_all(s => {
    s.expect(retry.request.contains("CreateProposal")).to_equal(true)
    s.expect(retry.request.contains("calendar-reminders")).to_equal(true)
    s.expect(retry.request.contains("Saved in this tab only")).to_equal(true)
  })
  (retry.success)(
    ToJson::to_json({ ..reservation, preview: Some("proposal preview"), }).stringify(),
  )
  send(Back)
  send(Assist(Draft))
  send(ShowSources)
  view.reply("issue_plan", reply)
  let list = view.model.issues.lists[0]
  send(Reply(list.epoch, saved.target, Err("Access revoked")))
  @expect.expect_all(s => {
    s
    .expect(
      view.model.issues.plan
      is Some({ row: None, retry: Some(_), assist: Closed, .. }),
    )
    .to_equal(true)
    s
    .expect(view.model.issues.saved_for(saved.target.project).is_empty())
    .to_equal(true)
  })
  send(Refresh)
  view.reply("issue_plan", reply)
  assert_eq(
    view.model.issues.plan.map(p => p.proposal.why),
    Some("Saved in this tab only"),
  )
}

///|
test "Scope sends only an opted-in Knowledge excerpt and a fresh comparison guards both import edits" {
  let (view, saved, reply) = issue_test_case()
  let send = (event : IssueEvent) => view.send(IssuePlan(event))
  send(Visit(saved, IntentDraft))
  view.reply("issue_plan", reply)
  send(Assist(Scope))
  send(Edit(Excerpt, "Selected policy"))
  send(ShowSources)
  let omitted = view.take("issue_plan")
  assert_false(omitted.request.contains("Selected policy"))
  (omitted.success)(ToJson::to_json(reply).stringify())
  send(Back)
  send(ChooseExcerpt)
  send(ShowSources)
  let included = view.take("issue_plan")
  assert_true(included.request.contains("Selected policy"))
  (included.success)(ToJson::to_json(reply).stringify())
  send(EndAssist)
  for page in [IssuePage::IntentDraft, Compare] {
    send(Page(page))
    send(Preview)
    let preview = view.take("issue_plan")
    assert_true(preview.request.contains("reviewed-pair"))
    assert_false(preview.request.contains("Selected policy"))
    (preview.success)(
      ToJson::to_json({ ..reply, preview: Some("compare"), }).stringify(),
    )
    send(Back)
  }
  send(MarkReady)
  send(Handoff)
  assert_false(view.waiting().contains(@app.wire_name("issue_plan")))
}

///|
test "Plan refuses a different GitHub node at the assigned URL" {
  let (view, saved, reply) = issue_test_case()
  view.send(IssuePlan(InspectWork(saved.target, saved.issue.url, "I_original")))
  view.reply("issue_plan", reply)
  guard view.model.issues.plan is Some(plan) else { fail("Missing Plan") }
  assert_true(plan.row is None && plan.problem is Some(_))
  view.send(IssuePlan(Track(Proposal)))
  assert_false(view.waiting().contains(@app.wire_name("issue_plan")))
  view.send(
    IssuePlan(InspectWork(saved.target, saved.issue.url, saved.issue.node_id)),
  )
  view.reply("issue_plan", reply)
  assert_true(view.model.issues.plan.bind(p => p.row) is Some(_))
}
