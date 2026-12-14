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

///|
test "late WorkspacesListed and ProjectsListed metadata updates preserve Automation selection and typed revision" {
  let view = open_view()
  let proj = project(1, "/code/budget")
  view.send(ActionChosen(SelectStripItem(Process)))
  let row = review_run()
  guard row.detail is Definition(d) else { fail("missing definition") }
  let loaded = {
    ..row,
    detail: Definition({ ..d, definition: Some("rule: budget"), }),
  }
  view.reply("read_triggers", ({ entries: [row], } : @app.TriggerReport))
  view.send(Automation(Select(row)))
  // Deliver the Show reply so the detail panel is fully loaded.
  guard view.model.automation.pending
    .iter()
    .find_first(p => p.1 is Inspect({ query: Show(_), .. }))
    is Some((show_seq, _)) else {
    fail("missing Show request")
  }
  view.send(
    Automation(
      Reply(show_seq, Entries(({ entries: [loaded], } : @app.TriggerReport))),
    ),
  )
  let saved = "sha256:" + "b".repeat(64)
  view.send(Automation(Revision(saved)))
  assert_eq(view.model.automation.revision, saved)
  assert_true(view.model.active_workspace_ref() is None)
  // Late WorkspacesListed from opening the project changes active_workspace_ref().
  let ws = sample_workspace(1, "main", "/code/budget")
  view.reply(
    "list_workspaces",
    @app.ProjectWorkspaces::Populated(@app.WorkspaceSet([ws], default_id=ws.id)),
  )
  assert_true(view.model.active_workspace_ref() is Some(_))
  assert_eq(view.model.automation.selected, Some(loaded))
  assert_eq(view.model.automation.revision, saved)
  // Late ProjectsListed from open_project updating `opened` keeps selection and revision.
  view.send(
    ProjectsListed(
      ReadOnlyArray::from_array([{ ..proj, opened: Some(minute(5L)), }]),
    ),
  )
  assert_eq(view.model.automation.selected, Some(loaded))
  assert_eq(view.model.automation.revision, saved)
}

///|
test "switching workspace in Process invalidates file-edit previews while keeping the draft" {
  let view = automation_workspace_view()
  view.send(Automation(New))
  view.send(Automation(Change(WorkflowNameField, "delivery")))
  view.send(Automation(Change(File, "delivery.yaml")))
  view.send(Automation(Change(Identifier, "budget-review")))
  view.send(Automation(Compare))
  assert_true(
    view.model.automation.pending.iter().any(p => p.1 is ReviewFile(_)),
  )
  let ws1 = sample_workspace(1, "main", "/code/research")
  let ws2 = sample_workspace(2, "feature", "/code/research-feature")
  view.send(
    WorkspacesListed(
      id(1),
      @app.ProjectWorkspaces::Populated(
        @app.WorkspaceSet([ws1, ws2], default_id=ws2.id),
      ),
    ),
  )
  view.send(HashChanged(WorkspaceRoute(id(1), ws2.id)))
  assert_false(
    view.model.automation.pending.iter().any(p => p.1 is ReviewFile(_)),
  )
  assert_true(view.model.automation.comparison is None)
  assert_true(view.model.automation.draft is Some(_))
}

///|
test "removing the selected project in Process clears its selection and review inputs" {
  let view = automation_workspace_view()
  let row = review_run()
  view.reply("read_triggers", ({ entries: [row], } : @app.TriggerReport))
  view.send(Automation(Select(row)))
  view.send(Automation(Revision("sha256:" + "c".repeat(64))))
  view.send(ProjectsListed(ReadOnlyArray::from_array([])))
  assert_true(view.model.automation.selected is None)
  assert_eq(view.model.automation.revision, "")
  assert_true(view.model.automation.rows.is_empty())
}
