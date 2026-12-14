///|
test "Today associates a question with one live run and drops it when parked" {
  let view = home_view()
  let project = id(1)
  let run_id = @app.LiveRunId("review")
  let overlay : @app.LiveRunOverlay = {
    run_id,
    parent_run_id: None,
    level: Change,
    workflow: @app.WireWorkflowName("build"),
    stage: @app.WireStageId("review"),
    step: None,
    status: Active,
    open_blocked_count: 0,
    audit_count: 0,
    last_model_audit: None,
  }
  let run = branch_run("feat/budget", OffPlan).with_live(Some(overlay))
  view.answer_runs(project, report([run]), at=minute(1L))
  let request = @app.ActionItemId("review-request")
  let question : @app.TriggerEntry = {
    project,
    run: run_id,
    rule: @app.TriggerKey("budget"),
    revision: @app.WorkflowDigest("sha256:" + "a".repeat(64)),
    detail: Action({ request, question: true, text: "Split the work?", }),
  }
  let outcome = {
    ..question,
    detail: Activity({
      audit: None,
      request,
      at: minute(1L),
      status: "ask-owner",
      reason: None,
      answer: None,
    }),
  }
  // Journal order breaks a tie when the host clock does not advance.
  guard outcome.detail is Activity(current) else { fail("expected activity") }
  let prior = {
    ..outcome,
    detail: Activity({
      ..current,
      request: @app.ActionItemId("first"),
      status: "passed",
    }),
  }
  let history : @app.TriggerReport = { entries: [prior, outcome], }
  let empty : @app.TriggerReport = { entries: [], }
  let items : @app.TriggerReport = {
    entries: [question, question, { ..question, run: @app.LiveRunId("other"), }],
  }
  view.reply("read_triggers", history)
  view.reply("read_triggers", empty)
  view.reply("read_triggers", items)
  let today = view.model.today()
  assert_eq(today.action_items.length(), 2)
  assert_true(
    today.action_items[1] is TriggerDecision(_, _, q) && q == question,
  )
  assert_true(today.runs[0].verdict is Some({ status: "ask-owner", .. }))
  // Connected work replaces the pull request fallback, never a run decision.
  let work = sample_work_item(id="DEMO-42", title="Budget review")
  let connected : @app.WorkspaceWorkReport = {
    workspace: sample_workspace(1, "main", "/code/research", branch="main").id,
    configured: true,
    actor: ReadOnly(reason="fixture"),
    sources: [
      { kind: JiraFixture, label: "Jira", status: Available(item_count=1), },
    ],
    items: [work],
    problems: [],
  }
  for persona in HomePersona::all() {
    let model : Model = {
      ..view.model,
      home_persona: persona,
      today_selection: Some(Work(JiraFixture, work.id)),
      work_loads: [(project, WorkReady(1, connected))],
    }
    let facts = model.today()
    assert_true(
      facts.selected_action is Some(ConnectedWork(focus)) && focus.item == work,
    )
    assert_eq(facts.action_items.length(), 3)
    assert_true(facts.action_items.iter().any(a => a is ConnectedWork(_)))
    assert_true(facts.action_items.iter().any(a => a is ReplanRun(_, _)))
    assert_true(
      facts.action_items
      .iter()
      .any(a => a is TriggerDecision(_, _, q) && q == question),
    )
  }
  let key = today.action_items[1].key()
  assert_eq(key, Decision(project, run_id, request))
  assert_not_eq(key, today.action_items[0].key())
  view.send(TodayActionChosen(key))
  view.send(HomeRefreshDue)
  view.answer_runs(project, report([run]), at=minute(2L))
  view.reply("read_triggers", history)
  view.reply("read_triggers", empty)
  view.reply("read_triggers", items)
  assert_eq(view.model.today().selected_action, Some(today.action_items[1]))
  view.send(HomeRefreshDue)
  view.answer_runs(project, report([run]), at=minute(3L))
  let old = view.take("read_triggers")
  view.send(HomeRefreshDue)
  view.answer_runs(
    project,
    report([], parked=[parked_branch("feat/budget", Idle)]),
    at=minute(4L),
  )
  (old.success)(ToJson::to_json(history).stringify())
  assert_eq(view.model.today().parked.length(), 1)
  assert_true(view.model.today().action_items.is_empty())
  assert_true(view.model.automation.rows.is_empty())
}

///|
test "Delivery reads parked-only history using the live binding and project ID" {
  let view = open_view()
  let row = review_run()
  let parked = parked_branch("feat/budget", Idle)
  let summary : @app.LiveRunSummary = {
    project: row.project,
    run_id: row.run,
    workflow: @app.WireWorkflowName("delivery"),
    workflow_digest: row.revision,
    stage: @app.WireStageId("review"),
    step: None,
    binding: @app.LiveRunBinding(level=Change, branch=line("feat/budget")),
    status: Completed,
    version: 2L,
    open_blocked_count: 0,
    audit_count: 1,
    last_model_audit: None,
    created_at: minute(1L),
    updated_at: minute(2L),
  }
  let reply = report([], parked=[parked], live_runs=Known([summary]))
  view.send(ActionChosen(SelectStripItem(Delivery)))
  view.answer_runs(row.project, reply, at=minute(3L))
  let entry = {
    ..row,
    detail: Activity({
      audit: None,
      request: @app.ActionItemId("review-request"),
      at: minute(2L),
      status: "continue",
      reason: None,
      answer: None,
    }),
  }
  let result : @app.TriggerReport = {
    entries: [
      entry,
      { ..entry, project: id(2), },
      { ..entry, run: @app.LiveRunId("other"), },
    ],
  }
  let definitions : @app.TriggerReport = { entries: [], }
  view.reply("read_triggers", definitions)
  view.reply("read_triggers", result)
  guard reply is Available(report) else { fail("missing report") }
  assert_eq(view.model.automation.parked_history(row.project, report, parked), [
    entry,
  ])
  assert_true(view.model.today().action_items.is_empty())
}

///|
fn intervention_run() -> @app.Run raise {
  let row = review_run()
  branch_run("feat/budget", OnPlan).with_live(
    Some({
      run_id: row.run,
      parent_run_id: None,
      level: Change,
      workflow: @app.WireWorkflowName("build"),
      stage: @app.WireStageId("review"),
      step: None,
      status: Active,
      open_blocked_count: 0,
      audit_count: 0,
      last_model_audit: None,
    }),
  )
}

///|
test "Delivery receives history while another project writes and keeps it after either reply" {
  for success in [false, true] {
    let view = automation_workspace_view()
    let row = review_run()
    let rows : @app.TriggerReport = { entries: [row], }
    view.reply("read_triggers", rows)
    view.send(Automation(Select(row)))
    view.send(Automation(Expiration("10000")))
    view.send(Automation(Preauthorize))
    view.send(Automation(Confirm))
    let call = view.take("control_trigger")
    view.send(ActionChosen(SelectStripItem(Delivery)))
    view.send(HashChanged(ProjectRoute(id(2))))
    view.send(ActionChosen(SelectStripItem(Delivery)))
    let run = intervention_run()
    view.answer_runs(id(2), report([run]), at=minute(2L))
    let other = {
      ..row,
      project: id(2),
      detail: Activity({
        request: @app.ActionItemId("second"),
        at: minute(1L),
        status: "continue",
        reason: None,
        answer: None,
        audit: None,
      }),
    }
    let pending = view.model.automation.pending
    guard pending
      .iter()
      .find_first(p => {
        p.1 is Inspect({ project, query: History(_), .. }) && project == id(2)
      })
      is Some((seq, _)) else {
      fail("missing history for second project")
    }
    view.send(Automation(Reply(seq, Entries({ entries: [other], }))))
    if success {
      let receipt : @app.TriggerReceipt = {
        reference: @app.RevisionId("b".repeat(64)),
        at: minute(1L),
      }
      (call.success)(ToJson::to_json(receipt).stringify())
    } else {
      (call.failure)("unavailable")
    }
    assert_false(view.model.automation.writing())
    assert_eq(view.model.automation.for_run(id(2), run), [other])
  }
}

///|
test "Home keeps a single uncertain receipt after adding a project and clears it on reconciliation" {
  let view = home_view()
  let row = review_run()
  let run = intervention_run()
  let entry = {
    ..row,
    detail: Activity({
      request: @app.ActionItemId("receipt"),
      at: minute(1L),
      status: "uncertain",
      reason: None,
      answer: None,
      audit: None,
    }),
  }
  view.answer_runs(row.project, report([run]), at=minute(1L))
  let history : @app.TriggerReport = { entries: [entry, entry], }
  let empty : @app.TriggerReport = { entries: [], }
  view.reply("read_triggers", history)
  view.reply("read_triggers", empty)
  view.reply("read_triggers", empty)
  assert_eq(view.model.today().action_items.length(), 1)
  view.send(
    ProjectsListed([
      project(1, "/code/research"),
      project(2, "/work/docs"),
      project(3, "/new"),
    ]),
  )
  assert_eq(view.model.today().action_items.length(), 1)
  view.send(HomeRefreshDue)
  view.answer_runs(row.project, report([run]), at=minute(2L))
  guard entry.detail is Activity(activity) else { fail("missing activity") }
  let closed : @app.TriggerReport = {
    entries: [{ ..row, detail: Activity({ ..activity, status: "passed", }), }],
  }
  view.reply("read_triggers", closed)
  assert_true(view.model.today().action_items.is_empty())
}

///|
test "Delivery reloads trigger details for a discovered run and ignores the old scope" {
  let view = home_view()
  let project = id(1)
  let previous = view.model.run_epoch
  let run = intervention_run()
  guard report([run]) is Available(snapshot) else { fail("missing report") }
  view.send(DiscoverActivity(project))
  view.send(
    ActivityReply(previous, TrackedListed(project, Available(snapshot))),
  )
  assert_true(view.model.automation.pending.is_empty())
  view.send(
    ActivityReply(view.model.run_epoch, RunsListed(project, report([run]))),
  )
  view.app.calls.clear()
  view.send(RunShown(project, BranchRun(line("feat/budget"))))
  assert_eq(view.model.strip, Delivery)
  assert_eq(view.model.discovery, Some(project))
  let pending = view.model.automation.pending
  assert_true(pending.iter().any(p => p.1 is Inspect({ query: List, .. })))
  assert_true(
    pending.iter().any(p => p.1 is Inspect({ query: History(None), .. })),
  )
  assert_false(view.waiting().contains("app:list_runs"))
  let old = view.take("read_triggers")
  assert_true(pending[0].1 is Inspect({ query: List, .. }))
  view.send(ReturnToTracked)
  assert_true(view.model.automation.pending.is_empty())
  let stale : @app.TriggerReport = { entries: [review_run()], }
  (old.success)(ToJson::to_json(stale).stringify())
  assert_true(view.model.automation.rows.is_empty())
}
