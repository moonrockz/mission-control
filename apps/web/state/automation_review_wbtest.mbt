///|
fn review_run() -> @app.TriggerEntry raise {
  {
    project: id(1),
    run: @app.LiveRunId("budget"),
    rule: @app.TriggerKey("review"),
    revision: @app.WorkflowDigest("sha256:" + "a".repeat(64)),
    detail: Definition({
      overview: None,
      workflow: @app.WireWorkflowName("delivery"),
      paused: false,
      definition: None,
    }),
  }
}

///|
test "selecting a list row waits for the current detail before enabling edits" {
  let view = automation_workspace_view()
  let row = review_run()
  guard row.detail is Definition(d) else { fail("missing definition") }
  let prior = {
    ..row,
    detail: Definition({ ..d, definition: Some("previous"), }),
  }
  let report : @app.TriggerReport = { entries: [prior], }
  view.reply("read_triggers", report)
  view.send(Automation(Select(prior)))
  assert_eq(view.model.automation.selected, Some(row))
}

///|
test "a grant receipt arriving on Home belongs to the original project" {
  let view = automation_workspace_view()
  let row = review_run()
  let report : @app.TriggerReport = { entries: [row], }
  view.reply("read_triggers", report)
  view.send(Automation(Select(row)))
  view.send(Automation(Expiration("10000")))
  view.send(Automation(Preauthorize))
  view.send(Automation(Confirm))
  let call = view.take("control_trigger")
  assert_true(view.model.automation.writing())
  view.send(ActionChosen(SelectStripItem(Home)))
  assert_true(view.model.automation.writing())
  let receipt : @app.TriggerReceipt = {
    reference: @app.RevisionId("b".repeat(64)),
    at: minute(1L),
  }
  (call.success)(ToJson::to_json(receipt).stringify())
  assert_false(view.model.automation.writing())
  view.send(ActionChosen(SelectStripItem(Process)))
  assert_eq(view.model.automation.receipt, Some((row.project, receipt)))
  assert_true(view.model.automation.selected is None)
}

///|
test "editing a failed grant invalidates retry and stale replies cannot confirm it" {
  let view = automation_workspace_view()
  let row = review_run()
  let report : @app.TriggerReport = { entries: [row], }
  view.reply("read_triggers", report)
  view.send(Automation(Select(row)))
  view.send(Automation(Expiration("10000")))
  view.send(Automation(Preauthorize))
  view.send(Automation(Confirm))
  view.refuse("control_trigger", "unavailable")
  assert_true(
    view.model.automation.retry is Some(Control({ control: Grant(_), .. })),
  )
  view.send(Automation(Expiration("20000")))
  assert_true(view.model.automation.retry is None)
  view.send(Automation(Retry))
  assert_false(view.model.automation.writing())
}

///|
test "a report example and an elapsed artifact condition retain their displayed values" {
  let form = RuleForm::new({ project: id(1), workspace: ws_id(1), })
    .change(Event, "time.elapsed")
    .change(Duration, "2h")
    .change(ConditionKind(-1), "artifact")
    .change(ConditionValue(-1), "design")
  assert_true(form.definition().contains("\"status\":\"present\""))
  let sample = SimulationInput::initial()
    .change(EventKind, "Renamed")
    .change(PreviousPath, "report.old")
    .change(RelativePath, "report.json")
  guard sample.sample() is Ok(example) else { fail("missing example") }
  assert_true(
    example.event is Renamed(root, "report.old", "report.json") &&
    root.text == "worktree",
  )
  assert_true(sample.change(PreviousPath, "").sample() is Err(_))
}

///|
test "Review suspends an unsaved draft and returns to it without copying the other project" {
  let view = automation_workspace_view()
  view.send(Automation(New))
  view.send(Automation(Change(Identifier, "unsaved")))
  let draft = view.model.automation.draft
  view.send(ActionChosen(SelectStripItem(Home)))
  let row = review_run()
  let item = {
    ..row,
    project: id(2),
    detail: Action({
      request: @app.ActionItemId("ask"),
      question: true,
      text: "Continue?",
    }),
  }
  view.model = {
    ..view.model,
    automation: { ..view.model.automation, rows: [item], },
  }
  view.send(Automation(ReviewRequest(item)))
  assert_eq(view.model.strip, Process)
  assert_true(view.model.automation.suspended)
  assert_eq(view.model.automation.selected, Some(item))
  view.send(Automation(ResumeDraft))
  assert_eq(view.model.automation.draft, draft)
  assert_false(view.model.automation.suspended)
  assert_true(view.model.automation.selected is None)
}

///|
test "grant references survive other projects' receipts until the matching revocation" {
  let view = automation_workspace_view()
  let first = review_run()
  let second = { ..first, project: id(2), }
  let a = @app.RevisionId("a".repeat(64))
  let b = @app.RevisionId("b".repeat(64))
  let mut model = view.model
  for
    (row, control, reference) in [
      (second, @app.TriggerControl::Grant(minute(5L)), b),
      (first, Grant(minute(5L)), a),
      (second, Revoke(b), b),
    ] {
    let input : @app.TriggerMutation = {
      project: row.project,
      run: row.run,
      rule: row.rule,
      revision: row.revision,
      mutation: reference,
      control,
    }
    let state = model.automation.issue(Control(input), [])
    model = { ..model, automation: state, }
    let next = model.automation_reply(
      state.serial,
      Receipt({ reference, at: minute(1L), }),
      [],
    )
    if control is Grant(_) {
      assert_true(next.grants.contains((automation_selection(second), b)))
    }
    model = { ..model, automation: next, }
  }
  assert_eq(model.automation.grants, [(automation_selection(first), a)])
}
