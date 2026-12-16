///|
test "feedback follows the visible Process view and the inspected stage" {
  let (view, ws) = comments_view()
  view.send(WorkflowOpened(None))
  let context = () => view.model.feedback_draft().value("context")
  let workflow = "research · main · Process · Workflow"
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
  assert_eq(context(), "research · main · Process · Automation")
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
