///|
fn automation_workspace_view() -> TestView raise {
  let view = open_view()
  let workspace = sample_workspace(1, "main", "/code/research")
  view.reply("open_project", project(1, "/code/research"))
  view.reply(
    "list_workspaces",
    @app.ProjectWorkspaces::Populated(
      @app.WorkspaceSet([workspace], default_id=workspace.id),
    ),
  )
  view.send(ActionChosen(SelectStripItem(Process)))
  view.take_page() |> ignore
  view
}

///|
test "automation preserves the budget and file rules and rejects unknown fields" {
  let workspace : @app.WorkspaceRef = { project: id(1), workspace: ws_id(1), }
  let budget = RuleForm::new(workspace)
    .change(WorkflowNameField, "delivery")
    .change(File, "delivery.yaml")
    .change(Identifier, "budget-review")
  let files = budget
    .change(Event, "filesystem.changed")
    .change(Root, "reports")
    .change(Patterns, "**/*.json\n*.txt")
    .change(Exclusions, "tmp/**")
    .change(Changes, "added, modified, deleted, renamed")
    .change(Debounce, "1000ms")
    .change(Action, "run_check")
    .change(Check, "verify")
    .append_condition()
    .change(ConditionKind(0), "artifact")
    .change(ConditionValue(0), "design")
  let clock = budget
    .change(Event, "time.schedule")
    .change(Clock, "09:00")
    .change(Weekdays, "monday, friday")
  let elapsed = budget
    .change(Event, "time.elapsed")
    .change(Duration, "24h")
    .change(ConditionValue(-1), "review")
  for form in [budget, files, clock, elapsed] {
    guard form.draft() is Ok(draft) else { fail("missing draft") }
    guard RuleForm::edit(workspace, draft.workflow, draft.definition)
      is Some(edited) else {
      fail(draft.definition)
    }
    assert_false(edited.create)
    assert_eq(@json.parse(edited.definition()), @json.parse(draft.definition))
    let newer = "{\"future\":true," + draft.definition[1:].to_owned()
    assert_true(RuleForm::edit(workspace, draft.workflow, newer) is None)
  }
}

///|
test "automation ignores outdated replies and rows from another project" {
  let view = automation_workspace_view()
  let stale = view.take("read_triggers")
  view.send(Automation(Refresh))
  (stale.failure)("old project error")
  assert_true(view.model.automation.errors.is_empty())
  let row : @app.TriggerEntry = {
    project: id(2),
    run: @app.LiveRunId("budget"),
    rule: @app.TriggerKey("rule"),
    revision: @app.WorkflowDigest(
      "sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
    ),
    detail: Definition({
      overview: None,
      workflow: @app.WireWorkflowName("delivery"),
      paused: false,
      definition: None,
    }),
  }
  let report : @app.TriggerReport = { entries: [row], }
  guard view.model.automation.pending is [(seq, Inspect(req)), ..] else {
    fail("missing refresh")
  }
  assert_eq(req.project, id(1))
  view.send(Automation(Reply(seq, Entries(report))))
  assert_true(view.model.automation.rows.is_empty())
  view.send(Automation(Reply(seq, Failed("duplicate"))))
  assert_true(view.model.automation.errors.is_empty())
}

///|
test "automation keeps a dirty draft through invalid input, stale previews and conflicts" {
  let view = automation_workspace_view()
  view.send(Automation(New))
  view.take_page() |> ignore
  view.send(Automation(Change(WorkflowNameField, "delivery")))
  view.send(Automation(Change(File, "delivery.yaml")))
  view.send(Automation(Change(Identifier, "budget-review")))
  view.send(Automation(Change(Cooldown, "-2s")))
  view.send(Automation(Compare))
  assert_eq(view.take_page(), [FocusElementId("automation-cooldown")])
  view.send(Automation(Change(Cooldown, "2s")))
  view.send(Automation(Compare))
  let stale = view.take("preview_trigger_edit")
  view.send(Automation(Change(Cooldown, "3s")))
  (stale.failure)("stale preview")
  assert_true(view.model.automation.notice is None)
  view.send(Automation(Compare))
  view.refuse("preview_trigger_edit", "pack changed")
  assert_eq(view.model.automation.notice, Some("pack changed"))
  guard view.model.automation.draft is Some(form) else { fail("lost draft") }
  assert_eq(form.value(Cooldown), "3s")
  view.send(Automation(Save))
  assert_false(view.model.automation.writing())
  view.send(ActionChosen(SelectStripItem(Home)))
  assert_eq(view.model.automation.draft, Some(form))
  assert_true(view.model.automation.comparison is None)
}
