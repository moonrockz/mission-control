///|
fn issue_rule() -> String {
  "{id: notify, on: {event: run.stage_entered}, action: {kind: open_issue, repository: tools, template: Review}, policy: automatic, overridable: true, cooldown: 5m}"
}

///|
impl @server.TriggerDecisionPort for WorkbenchOwner with fn decide(_, _, _) {
  Allow(try! @execution.Reference("fixture"))
}

///|
impl @server.TriggerDecisionPort for WorkbenchOwner with fn conditions(_, _, _) {
  Match
}

///|
impl @server.TriggerProviders for WorkbenchOwner with fn prepare_trial(_, _, _) {
  true
}

///|
impl @server.TriggerIssues for WorkbenchOwner with fn open_issue(
  self,
  _,
  req,
  _,
) {
  self.opened += 1
  if self.opened == 2 {
    self.entered.put(())
    self.release.get()
  }
  (
    @execution.Reference("issue-" + req.id.text),
    @execution.Reference("receipt-" + req.id.text),
  )
}

///|
impl @server.TrialIssues for WorkbenchOwner with fn prepare_closure(_, _, _) {
  true
}

///|
impl @server.TrialIssues for WorkbenchOwner with fn close_issue(self, _, _) {
  self.closed += 1
  @execution.Reference("closed")
}

///|
impl @server.TrialIssues for WorkbenchOwner with fn lookup_closure(_, _, _) {
  None
}

///|
/// While the launch server is offline, the embedded host drives its existing
/// journals with a controlled clock. No trigger or provider can race the test.
async fn Place::offline_expiry(
  self : Place,
  owner : WorkbenchOwner,
  plan : String,
) -> Unit {
  ignore(self.given("mission-control stop"))
  let project = owner.policy.unwrap().project
  let instance = self.instance(default_instance)
  let root = @core.FolderPath(instance.path(), instance.platform())
  let start = @env.now().reinterpret_as_int64()
  let time = Ref(start)
  let now = () => try! @app.UnixMillis(time.val)
  let runs = @server.LiveRunService(
    store=@server.JsonlLiveRunStore(runs_dir=instance.runs_dir(), now~),
    publish=(_, _) => (),
    now~,
  )
  let service = () => {
    @server.TriggerExecution(
      dir=root.child("trigger-execution"),
      workspace_roots=() => [],
      now~,
      live_runs=runs,
      decision=owner,
      providers=owner,
    )
  }
  let evidence = @server.ImprovementService(
    dir=root.child("improvement-evidence"),
    workspace_roots=() => [],
    now~,
    authority=_ => owner.policy,
  )
  let trials = @server.WorkflowTrials(evidence, service())
  let request : @server.TrialRequest = {
    plan: @app.LiveRunId(plan),
    runs: [
      @app.LiveRunId("alpha"),
      @app.LiveRunId("beta"),
      @app.LiveRunId("gamma"),
    ],
    change: @workflows.Trigger::parse(issue_rule()),
    window: @execution.TrialWindow(
      start=now(),
      end=@app.UnixMillis(start + 2L),
      duration_ms=2L,
    ),
    replaces: None,
  }
  let trial = trials.preview(project, owner, request)
  trials.approve(project, owner, request, trial)
  let execution = service()
  let ids = []
  for i, pin in trial.selection.pins {
    let rule = pin.temporary
    let requests = execution.handoff(
      project,
      {
        occurrence: @execution.Reference("offline-" + i.to_string()),
        observed: now(),
        event: Active,
        inputs: [],
        cause: Independent,
      },
      [
        {
          run: pin.participant.run,
          rule: rule.id,
          revision: rule.revision,
          source: rule.source,
          conditions: Match,
        },
      ],
    )
    guard execution.reserve_next(project) is Some(a) &&
      a.status == Reserved &&
      a.request.id == requests[0] else {
      fail("expected a reservation")
    }
    ids.push(a.request.id)
  }
  ignore(execution.dispatch(project, ids[0]))
  assert_eq(owner.opened, 1)
  @async.with_timeout(10000, () => {
    @async.with_task_group(group => {
      let task = group.spawn(() => execution.dispatch(project, ids[1]))
      owner.entered.get()
      time.val = start + 2L
      let restarted = @server.WorkflowTrials(evidence, service())
      restarted.recover(project)
      let report = restarted.report(project, owner, trial.id)
      assert_true(report.trial.stopped is Some((Expired, _)))
      assert_true(
        report.results
        .iter()
        .any(r => r.attempt == ids[1] && r.status == Started),
      )
      assert_true(
        report.results
        .iter()
        .any(r => r.attempt == ids[2] && r.status == Closed(Obsolete)),
      )
      owner.release.put(())
      ignore(task.wait())
    })
  })
  let results = trials.report(project, owner, trial.id).results
  let effect = results.iter().find_first(r => r.attempt == ids[0]).unwrap().effect.unwrap()
  assert_true(results.iter().any(r => r.attempt == ids[1] && r.late))
  assert_eq(owner.opened, 2)
  runs.close()
  owner.grant(project, plan~, effect~)
  self.serve_improvements(owner)
  let view = self.improve("overview")
  assert_true(
    view.rows.iter().any(r => r.kind == Trial && r.state == Some("expired")),
  )
  let args = " --trial " + trial.id.to_string() + " --attempt " + ids[0].text
  let refused = self.run(
    "mission-control improve close-issue --request premature-close" + args,
    folder="/code/checks",
  )
  assert_true(refused.exit != 0)
  assert_eq(owner.closed, 0)
  let grant = self.improve("approve-closure --request authorize" + args)
  assert_true(
    grant.rows
    .iter()
    .any(r => r.id == ids[0].text && r.state == Some("approved")),
  )
  assert_eq(owner.closed, 0)
  let closed = self.improve("close-issue --request close" + args)
  assert_true(
    closed.rows
    .iter()
    .any(r => r.id == ids[0].text && r.state == Some("closed")),
  )
  assert_eq(owner.closed, 1)
}
