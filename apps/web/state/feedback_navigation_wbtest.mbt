///|
test "feedback follows the visible Process view and the inspected stage" {
  let (view, ws) = comments_view()
  view.send(WorkflowOpened(None))
  let context = () => view.model.feedback_draft().value("context")
  let workflow = "research · main · Processes · Workflow"
  assert_eq(context(), workflow)
  let reply : @app.WorkspaceSdlc = {
    workspace: ws,
    rollup_outcome: Unscored,
    workflow: {
      preset: "custom-file",
      min_scorecard: 85,
      require_security_gate: false,
      source_origin: ".mission-control/workflow.toml",
    },
    effective_workflow: test_workflow("share", "Share a resource", [
      ("implement", "Write the guide", true),
      ("review", "Check the examples and links", true),
      ("skip", "Disabled", false),
    ]),
    evaluations: [],
    policy_notes: [],
  }
  view.reply("evaluate_workspace_sdlc", reply)
  let loaded = workflow + " · Share a resource"
  assert_eq(context(), loaded + " · Write the guide")
  view.send(PlanStageChosen(@app.WireStageId("review")))
  view.send(WorkflowDiagramChosen(Bpmn))
  assert_eq(context(), loaded + " · Check the examples and links")
  view.send(ProcessViewChosen(Automation))
  assert_eq(context(), "research · main · Processes · Automation")
  view.send(ProcessViewChosen(Workflow))
  view.send(StageDismissed)
  assert_eq(context(), loaded)
  view.send(PlanStageChosen(@app.WireStageId("skip")))
  assert_eq(context(), loaded)
  view.send(PlanStageChosen(@app.WireStageId("gone")))
  assert_eq(context(), loaded)
}

///|
fn feedback_link_row(
  project : @app.ProjectId,
  key : String,
) -> @app.FeedbackRow {
  {
    kind: IntentLink,
    id: "outcome",
    title: "Return to the stage",
    detail: "",
    state: "Ready",
    action: Some(Check),
    fields: [
      { name: "scope", value: project.to_string(), },
      { name: "intent", value: key, },
    ],
  }
}

///|
fn feedback_read(model : Model, row : @app.FeedbackRow) -> Model {
  let read = model.improvements.pending[0]
  step(
    model,
    Improvements(
      Returned(
        read,
        Ok({
          project: read.project,
          request: read.request,
          operation: Overview,
          rows: [],
          feedback: [row],
          preview: None,
        }),
      ),
    ),
  ).0
}

///|
test "a related subject has the same affected project even in another journal" {
  let model = connected_view().model
  let (opened, _) = step(
    model,
    Improvements(Related(id(1), "product:editor.md")),
  )
  let observation = (scope : @app.ProjectId) => {
    ..feedback_link_row(scope, "unused"),
    kind: Observation,
    fields: [
      { name: "scope", value: scope.to_string(), },
      { name: "target", value: "product:editor.md", },
    ],
  }
  let searching = feedback_read(opened, observation(id(2)))
  assert_true(searching.improvements.busy())
  assert_true(searching.improvements.selected is None)
  let found = feedback_read(searching, observation(id(1)))
  assert_eq(found.improvements.project, Some(id(2)))
  assert_eq(found.improvements.selected, Some("outcome"))
  assert_false(found.improvements.busy())
}

///|
test "a cold return resolves only its linked item and supersedes an overview" {
  let intent = comments_intent(ws_id(1))
  let item = intent.items[0]
  let model = connected_view().model
  for key in [item.id, item.slug, "missing"] {
    let (opened, _) = step(model, Improvements(OpenFeedback(id(1), "outcome")))
    let ready = feedback_read(opened, feedback_link_row(id(1), key))
    let (plan, _) = step(ready, Improvements(Revisit("outcome")))
    assert_eq(plan.strip, Intent)
    assert_eq(plan.open_id(), Some(id(1)))
    if key == "missing" {
      assert_true(plan.selected_live_intent_item(intent) is None)
    } else {
      assert_eq(plan.selected_live_intent_item(intent), Some(item))
    }
    let (workflow, _) = step(plan, PlanViewChosen(StateMachine))
    let pending = { ..workflow, improvements: opened.improvements, }
    let (back, _) = step(pending, Improvements(OpenFeedback(id(1), "outcome")))
    assert_eq(back.strip, Process)
    assert_eq(back.process_view, Improvements)
    assert_eq(back.improvements.selected, Some("outcome"))
    assert_true(back.feedback_return is None)
  }
  let uri = "mc-intent:urn:mc:product:billing/billing-alerts?path=kb%2Fbilling%2Falerts.md"
  let document = {
    ..item.packet.documents[0],
    source_lines: ["- Product intent: [Alerts](" + uri + ")"],
  }
  let synced = { ..item, packet: { documents: [document], }, }
  let portable : FeedbackReturn = {
    source: id(1),
    target: id(2),
    outcome: "check",
    key: uri,
  }
  let target = { ..intent, items: [item, synced], }
  assert_eq(portable.resolve(target), Some(synced))
  assert_true(portable.resolve(intent) is None)
  assert_true(portable.resolve({ ..target, items: [synced, synced], }) is None)
  let lookup : FeedbackLookup = {
    scope: id(2),
    target: "intent:" + synced.slug,
    item: Some(synced),
    remaining: [],
  }
  assert_true(lookup.matches(feedback_link_row(id(2), uri)))
  assert_false(lookup.matches(feedback_link_row(id(2), uri + "x")))
}

///|
test "an unsent capture survives a transient disconnect in the same session" {
  let (open, _) = step(connected_view().model, ActionChosen(CaptureFeedback))
  let (edited, _) = step(
    open,
    Improvements(CaptureEdit("text", "Read this stage")),
  )
  let (offline, _) = step(edited, ConnectionChanged(Reconnecting))
  let (again, _) = step(offline, ConnectionChanged(Connected))
  guard again.dialog is FeedbackDialog(draft) else { fail("lost the draft") }
  assert_eq(draft.value("text"), "Read this stage")
}

///|
test "a late related response cannot take over the next request" {
  let (opened, _) = step(
    connected_view().model,
    Improvements(Related(id(1), "product:editor.md")),
  )
  let read = opened.improvements.pending[0]
  let (left, _) = step(opened, ActionChosen(SelectStripItem(Intent)))
  let (late, _) = step(left, Improvements(Returned(read, Err("late"))))
  assert_false(late.improvements.busy())
  let (capture, _) = step(late, ActionChosen(CaptureFeedback))
  assert_true(capture.dialog is FeedbackDialog(_))
  let (again, _) = step(late, Improvements(Related(id(1), "product:editor.md")))
  assert_true(again.improvements.related is Some(_))
  assert_true(again.improvements.pending[0] != read)
}

///|
test "Today keeps one feedback read when setup restores the workspace" {
  let registered = project(1, "/code/research")
  let empty = {
    ..registered,
    registration: Some({ count: 0, pending: false, revision: "first", }),
  }
  let row = feedback_link_row(registered.id, "review")
  let calls = (effects : ReadOnlyArray[Effect]) => {
    effects.iter().filter(e => e is Call(ImprovementCall(_))).count()
  }
  for p in [registered, empty] {
    let ws = sample_workspace(1, "main", p.path)
    let initial = TestView(strip=Home).model
    let (connected, _) = step(initial, ConnectionChanged(Connected))
    let (listed, _) = step(connected, ProjectsListed([p]))
    let (requested, _) = step(listed, TrackedListed(p.id, Empty))
    assert_eq(requested.improvements.pending.length(), 1)
    let read = requested.improvements.pending[0]
    let (refused, _) = step(
      requested,
      Improvements(Returned(read, Err("Access unavailable"))),
    )
    let setup = { ..home_view().model.setup.report.unwrap(), project: Some(p), }
    for current in [requested, feedback_read(requested, row), refused] {
      let (opened, setup_effects) = step(
        current,
        SetupChanged(Loaded(current.setup.epoch, Status, Ok(setup))),
      )
      assert_eq(opened.open_id(), Some(p.id))
      let (restored, effects) = step(
        opened,
        WorkspacesListed(
          p.id,
          Populated(@app.WorkspaceSet([ws], default_id=ws.id)),
        ),
      )
      assert_true(restored.active_workspace_ref() is Some(_))
      assert_eq(calls(setup_effects) + calls(effects), 0)
      assert_eq(restored.improvements.pending, current.improvements.pending)
      assert_eq(restored.improvements.reports, current.improvements.reports)
    }
  }
}

///|
test "a check opened from Today survives the rest of startup" {
  let p = project(1, "/code/research")
  let ws = sample_workspace(1, "main", p.path)
  let row = feedback_link_row(p.id, "review")
  let initial = TestView(strip=Home).model
  let (connected, _) = step(initial, ConnectionChanged(Connected))
  let (listed, _) = step(connected, ProjectsListed([p]))
  let (requested, _) = step(listed, TrackedListed(p.id, Empty))
  let setup = { ..home_view().model.setup.report.unwrap(), project: Some(p), }
  let (selected, _) = step(
    feedback_read(requested, row),
    SetupChanged(Loaded(requested.setup.epoch, Status, Ok(setup))),
  )
  let (opened, _) = step(selected, Improvements(OpenFeedback(p.id, row.id)))
  assert_eq(opened.strip, Process)
  assert_eq(opened.open_id(), Some(p.id))
  assert_true(opened.active_workspace_ref() is None)
  let registered = {
    ..p,
    registration: Some({ count: 1, pending: false, revision: "second", }),
  }
  for current in [opened, feedback_read(opened, row)] {
    let mut model = current
    for
      msg in [
        Msg::WorkspacesListed(
          p.id,
          Populated(@app.WorkspaceSet([ws], default_id=ws.id)),
        ),
        ProjectsListed([registered]),
      ] {
      model = step(model, msg).0
      assert_eq(model.improvements.project, Some(p.id))
      assert_eq(model.improvements.selected, Some(row.id))
      assert_eq(model.improvements.pending, current.improvements.pending)
      assert_eq(model.improvements.reports, current.improvements.reports)
    }
    assert_true(model.active_workspace_ref() is Some(_))
    let (removed, _) = step(model, ProjectsListed([]))
    assert_eq(removed.improvements.project, None)
    assert_true(removed.improvements.reports.is_empty())
  }
}

///|
test "another project or workspace clears the feedback open in Process" {
  let first = project(1, "/code/research")
  let second = project(2, "/work/docs")
  let place = (value : Int32) => {
    let ws = sample_workspace(value, "w\{value}", first.path)
    Msg::WorkspacesListed(
      first.id,
      Populated(@app.WorkspaceSet([ws], default_id=ws.id)),
    )
  }
  let view = connected_view()
  view.send(HashChanged(ProjectRoute(first.id)))
  view.reply("open_project", first)
  view.send(place(1))
  view.send(Improvements(Open(first.id, None)))
  let opened = view.model
  assert_eq(opened.open_id(), Some(first.id))
  assert_true(opened.active_workspace_ref() is Some(_))
  for msg in [place(2), HashChanged(ProjectRoute(second.id))] {
    assert_eq(opened.improvements.project, Some(first.id))
    let (moved, _) = step(opened, msg)
    assert_true(moved.active_workspace_ref() != opened.active_workspace_ref())
    assert_eq(moved.improvements.project, None)
    assert_true(moved.improvements.pending.is_empty())
  }
}

///|
test "Today drops feedback of a removed project or an earlier connection" {
  let p = project(1, "/code/research")
  let row = feedback_link_row(p.id, "review")
  let initial = TestView(strip=Home).model
  let (connected, _) = step(initial, ConnectionChanged(Connected))
  let (listed, _) = step(connected, ProjectsListed([p]))
  let (requested, _) = step(listed, TrackedListed(p.id, Empty))
  let shown = feedback_read(requested, row)
  for current in [requested, shown] {
    let (removed, _) = step(current, ProjectsListed([]))
    assert_true(removed.improvements.pending.is_empty())
    assert_true(removed.improvements.reports.is_empty())
    let (lost, _) = step(current, ConnectionChanged(Reconnecting))
    assert_true(lost.improvements.pending.is_empty())
    assert_true(lost.improvements.reports.is_empty())
  }
}

///|
test "Today checks feedback without registered runs and waits for the next refresh after denial" {
  let p = {
    ..git_project(1, "/code/research"),
    registration: Some({ count: 0, pending: false, revision: "first", }),
  }
  let view = TestView(strip=Home)
  view.send(ConnectionChanged(Connected))
  view.send(ProjectsListed([p]))
  assert_false(view.waiting().contains("app:list_tracked_runs"))
  assert_eq(view.model.improvements.pending.length(), 1)
  let read = view.model.improvements.pending[0]
  view.send(HomeRefreshDue)
  assert_eq(view.model.improvements.pending, [read])
  view.refuse("improvements", "Access unavailable")
  assert_true(view.model.improvements.pending.is_empty())
  assert_true(view.model.improvements.reports.is_empty())
  view.send(HomeRefreshDue)
  assert_eq(view.model.improvements.pending.length(), 1)
  assert_true(view.model.improvements.pending[0] != read)
}

///|
test "Today keeps a pending check during its refresh and drops it after denial" {
  let p = {
    ..git_project(1, "/code/research"),
    registration: Some({ count: 0, pending: false, revision: "first", }),
  }
  let row = feedback_link_row(p.id, "review")
  let initial = TestView(strip=Home).model
  let (connected, _) = step(initial, ConnectionChanged(Connected))
  let (listed, _) = step(connected, ProjectsListed([p]))
  let shown = feedback_read(listed, row)
  let (refreshing, _) = step(shown, HomeRefreshDue)
  let read = refreshing.improvements.pending[0]
  assert_eq(refreshing.improvements.report(p.id).unwrap().feedback, [row])
  let updated = feedback_read(refreshing, { ..row, title: "Updated", })
  assert_eq(updated.improvements.reports.length(), 1)
  assert_eq(
    updated.improvements.report(p.id).unwrap().feedback[0].title,
    "Updated",
  )
  let (denied, _) = step(
    refreshing,
    Improvements(Returned(read, Err("Access unavailable"))),
  )
  assert_true(denied.improvements.reports.is_empty())
}

///|
test "an improvement opens from Today while its project refreshes" {
  let p = {
    ..git_project(1, "/code/research"),
    registration: Some({ count: 0, pending: false, revision: "first", }),
  }
  let initial = TestView(strip=Home).model
  let (connected, _) = step(initial, ConnectionChanged(Connected))
  let (listed, _) = step(connected, ProjectsListed([p]))
  let current = {
    ..listed,
    improvements: { ..listed.improvements, project: Some(p.id), },
  }
  let shown = feedback_read(current, feedback_link_row(p.id, "review"))
  let (refreshing, _) = step(shown, HomeRefreshDue)
  assert_true(refreshing.improvements.busy())
  let (opened, effects) = step(refreshing, Improvements(Open(p.id, None)))
  assert_eq(opened.strip, Process)
  assert_eq(opened.process_view, Improvements)
  assert_eq(
    effects.iter().filter(e => e is Call(ImprovementCall(_))).count(),
    1,
  )
}

///|
test "each Home refresh reads feedback once for every project" {
  let projects = Array::makei(6, i => project(i + 1, "/code/p\{i + 1}"))
  let view = TestView(strip=Home)
  view.send(ConnectionChanged(Connected))
  view.send(ProjectsListed(ReadOnlyArray::from_array(projects)))
  for p in projects {
    view.send(TrackedListed(p.id, Empty))
  }
  let answer = () => {
    while view.model.improvements.pending.length() > 0 {
      view.model = feedback_read(
        view.model,
        feedback_link_row(projects[0].id, "review"),
      )
    }
  }
  answer()
  let before = view.model.improvements.serial
  view.send(HomeRefreshDue)
  answer()
  assert_eq(view.model.improvements.serial, before)
  for p in projects {
    view.send(TrackedListed(p.id, Empty))
    answer()
  }
  assert_eq(view.model.improvements.serial, before + 6)
}

///|
test "only the selected project and current attempt may restore a check draft" {
  let draft = {
    ..Workbench::initial(),
    project: Some(id(1)),
    stage: Verify,
    selected: Some("outcome"),
    verb: CheckOutcome,
    fields: [
      { name: "build", value: "build-1", },
      { name: "revision", value: "revision-1", },
      { name: "evidence", value: "result-1", },
    ],
  }
  let report : @app.ImprovementReport = {
    project: id(2),
    request: "refresh",
    operation: Overview,
    rows: [],
    preview: None,
    feedback: [
      {
        ..feedback_link_row(id(1), "review"),
        state: "Reopened",
        action: Some(FollowUp),
        fields: [
          { name: "build", value: "build-1", },
          { name: "revision", value: "revision-1", },
          { name: "previous", value: "attempt-2", },
        ],
      },
    ],
  }
  assert_eq(draft.after_report(report), draft)
  let reset = draft.after_report({ ..report, project: id(1), })
  assert_eq(reset.verb, Overview)
  assert_true(reset.fields.is_empty())
  assert_eq(reset.selected, draft.selected)
}

///|
test "refresh drops a decision, release or combination that lost eligibility" {
  let claim = {
    ..feedback_link_row(id(1), "review"),
    kind: Claim,
    state: "Deferred",
    action: None,
    fields: [],
  }
  let report : @app.ImprovementReport = {
    project: id(1),
    request: "refresh",
    operation: Overview,
    rows: [],
    preview: None,
    feedback: [claim],
  }
  let draft = {
    ..Workbench::initial(),
    project: Some(id(1)),
    stage: ReviewOutcomes,
    selected: Some(claim.id),
    verb: Accept,
    fields: [{ name: "learning", value: claim.id, }],
  }
  let release = {
    ..draft,
    verb: AssignFeedback,
    fields: [{ name: "responsible", value: "none", }],
  }
  let merge = {
    ..draft,
    verb: Combine,
    fields: [{ name: "peer", value: "peer", }],
  }
  let allowed = { ..claim, fields: [{ name: "can_review", value: "true", }], }
  let peer = { ..claim, id: "peer", state: "Pending", }
  let moved = { ..report, feedback: [allowed, peer], }
  @expect.expect_all(s => {
    s.expect(draft.after_report(report).verb).to_equal(Overview)
    s.expect(release.after_report(report).verb).to_equal(Overview)
    s.expect(merge.after_report(moved).verb).to_equal(Overview)
    s.expect(draft.after_report(moved).verb).to_equal(Accept)
  })
}

///|
test "a demo never searches peer journals, including after a refused or late lookup" {
  let ordinary = registered_project(1, "/work/project")
  let peer = registered_project(2, "/work/peer")
  let demo = { ..registered_project(3, "/demos/calendar"), demo: true, }
  let active = {
    ..connected_view().model,
    projects: Some([ordinary, demo, peer]),
    open_place: ProjectRoute(ordinary.id),
    strip: Intent,
  }
  let subject = "intent:add-calendar-reminder"
  let calls = (effects : ReadOnlyArray[Effect]) => {
    effects.iter().filter(e => e is Call(ImprovementCall(_))).count()
  }
  let (_, ignored) = step(active, Improvements(Related(demo.id, subject)))
  let (lookup, _) = step(active, Improvements(Related(ordinary.id, subject)))
  let prior = lookup.improvements.pending[0]
  let (searched, _) = step(
    lookup,
    Improvements(Returned(prior, Err("Refused"))),
  )
  @expect.expect_all(s => {
    s.expect(calls(ignored)).to_equal(0)
    s
    .expect(lookup.improvements.related.map(r => r.remaining))
    .to_equal(Some([peer.id]))
    s
    .expect(searched.improvements.pending.map(r => r.project))
    .to_equal([peer.id])
  })
  // Simulate a pending request from an earlier client state. Even its
  // failure must not advance to the next private journal.
  guard @app.improvement_request(demo.id, "workbench/test/1", Overview, [])
    is Some(refused) else {
    fail("expected a valid overview")
  }
  let historical = {
    ..lookup.improvements,
    project: Some(demo.id),
    pending: [refused],
    related: Some({
      scope: demo.id,
      target: subject,
      item: None,
      remaining: [peer.id],
    }),
  }
  for (pending, reply) in [(historical, refused), (lookup.improvements, prior)] {
    let isolated = {
      ..lookup,
      open_place: ProjectRoute(demo.id),
      improvements: pending,
      feedback_return: Some({
        source: ordinary.id,
        target: demo.id,
        key: subject,
        outcome: "private",
      }),
    }
    for
      action in [
        WorkbenchMsg::Returned(reply, Err("Refused")),
        Related(demo.id, subject),
        Related(ordinary.id, subject),
        Open(peer.id, None),
        OpenFeedback(peer.id, "private"),
        Reload,
        Send,
      ] {
      let (next, effects) = step(isolated, Improvements(action))
      @expect.expect_all(s => {
        s.expect(calls(effects)).to_equal(0)
        s.expect(next.feedback_projects().is_empty()).to_equal(true)
        s.expect(Action::CaptureFeedback.enabled(next)).to_equal(false)
        s
        .expect(next.improvements)
        .to_equal({ ..Workbench::initial(), serial: pending.serial, })
        s.expect(next.feedback_return).to_equal(None)
        s.expect(next.process_view).to_equal(Workflow)
      })
    }
  }
  let (switched, effects) = step(lookup, HashChanged(ProjectRoute(demo.id)))
  let (late, more) = step(switched, Improvements(Returned(prior, Err("late"))))
  @expect.expect_all(s => {
    s.expect(switched.open_id()).to_equal(Some(demo.id))
    s.expect(calls(effects) + calls(more)).to_equal(0)
    s.expect(late.improvements.project).to_equal(None)
    s.expect(late.improvements.pending.is_empty()).to_equal(true)
  })
}

///|
test "demo setup refuses to discard unsent feedback" {
  let initial = connected_view().model
  let edited = {
    ..initial,
    open_place: ProjectRoute(id(1)),
    strip: Home,
    improvements: {
      ..Workbench::initial(),
      project: Some(id(1)),
      verb: Feedback,
      fields: [{ name: "text", value: "private draft", }],
    },
  }
  let (start, _) = step(
    edited,
    RepositoryChanged(Begin(Demo("example"), "source")),
  )
  let (pending, _) = step(start, RepositoryChanged(Preview))
  let report = sample_repository_report()
  let (ready, _) = step(
    pending,
    RepositoryChanged(Reply(pending.repository_epoch, Ok(report))),
  )
  let (retained, effects) = step(ready, RepositoryChanged(Apply))
  let (cancelled, _) = step(retained, RepositoryChanged(Cancel))
  @expect.expect_all(s => {
    s
    .expect(
      retained.repository.bind(d => d.switch_warning(retained, report))
      is Some(_),
    )
    .to_equal(true)
    s
    .expect(effects.iter().any(e => e is Call(RepositorySetup(_, _))))
    .to_equal(false)
    s.expect(cancelled.improvements.fields).to_equal(edited.improvements.fields)
    s.expect(cancelled.open_id()).to_equal(Some(id(1)))
  })
}
