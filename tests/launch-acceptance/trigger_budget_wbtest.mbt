///|
/// Only the launch harness supplies this verified local actor and bounded
/// delivery-manager response. The CLI talks to a real server over its normal port.
priv struct BudgetSession {
  mut store : &@server.LiveRunStore?
  mut execution : @server.TriggerExecution?
  mut batch : @sources.Handoff?
  mut viewer : @policy.Context?
  mut owner : @policy.Context?
  mut dispatch : @policy.Dispatch?
  mut calls : Int32
  mut saved_rule : (@workflows.Trigger, @app.RevisionId)?
}

///|
impl @server.TriggerSession for BudgetSession with fn current(self, live) {
  if self.store is Some(store) {
    live.set_store(store)
    self.store = None
  }
  self.execution
}

///|
impl @server.TriggerSession for BudgetSession with fn observations(self) {
  Some(self)
}

///|
impl @server.TriggerCurrent for BudgetSession with fn observer(self) {
  self
}

///|
impl @server.TriggerCurrent for BudgetSession with fn latest(self, _) {
  self.batch
}

///|
impl @server.TriggerAccess for BudgetSession with fn for_grant(
  self,
  project,
  snapshot,
  rule,
  _,
) {
  guard self.batch is Some(batch) &&
    batch.observation.project == project &&
    batch.observation.run == snapshot.run &&
    batch.recipients
    .iter()
    .any(r => {
      r.rule == rule.id.text &&
      (
        r.revision == rule.revision.text ||
        (
          self.saved_rule is Some((saved, _)) &&
          saved.revision().to_string() == rule.revision.text
        )
      )
    }) else {
    return None
  }
  self.dispatch
}

///|
impl @server.TriggerAccess for BudgetSession with fn worker(self, _, _, _) {
  self.dispatch
}

///|
impl @server.TriggerAccess for BudgetSession with fn caller(self, _, _) {
  self.owner
}

///|
impl @server.TriggerDecisionPort for BudgetSession with fn conditions(_, _, _) {
  Match
}

///|
impl @server.TriggerDecisionPort for BudgetSession with fn decide(_, _, _) {
  Unavailable
}

///|
impl @server.TriggerObservationHost for BudgetSession with fn watches(_) {
  []
}

///|
impl @server.TriggerObservationHost for BudgetSession with fn observer(
  self,
  _,
  _,
  _,
) {
  self.owner
}

///|
impl @server.TriggerObservationHost for BudgetSession with fn fresh(_, _) {
  false
}

///|
impl @server.TriggerObservationHost for BudgetSession with fn permit(_, _, _) {
  None
}

///|
impl @server.TriggerObservationHost for BudgetSession with fn facts(_, _, _) {
  @plan.Facts::{
    stage: try! @app.WireStageId("review"),
    step: None,
    checks: None,
    health: Some(OffPlan),
    artifacts: [],
  }
}

///|
impl @server.TriggerObservationHost for BudgetSession with fn continuity(
  _,
  _,
  _,
) {
  @sources.Evidence::Unknown
}

///|
impl @server.TriggerObservationHost for BudgetSession with fn report(_, _, _) {
  ()
}

///|
fn budget_branch(n : Int32) -> @sources.Branch raise {
  @sources.Branch(
    OffPlan,
    @app.RunSize(
      commits=n,
      requirement_lines=0,
      delivery_lines=1,
      commits_after_delivery=n,
      requirement_lines_after_delivery=0,
    ),
  )
}

///|
async fn Place::start_budget(self : Place) -> Unit {
  let session : BudgetSession = {
    store: None,
    execution: None,
    batch: None,
    owner: None,
    viewer: None,
    dispatch: None,
    calls: 0,
    saved_rule: None,
  }
  let options : @server.ServeOptions = {
    folder: self.instance(default_instance),
    port: Free,
    version: @contracts.version(),
  }
  let now = @app.UnixMillis(10000L)
  let store : &@server.LiveRunStore = @server.InMemoryLiveRunStore(now=() => now)
  session.store = Some(store)
  let live = @server.LiveRunService(store~, now=() => now, publish=(_, _) => ())
  let ready = Ref(false)
  self.group.spawn_bg(no_wait=true, () => {
    defer @async.protect_from_cancel(() => live.close())
    @server.serve(options, reads=self.group, trigger_session=session, _ => {
      ready.val = true
    })
  })
  wait_until("the review server starts", () => ready.val)
  self.make_folder("/code/budget")
  if budget_browser() is Some(browser) {
    self.browser_step(browser, "prepare")
  }
  let added = self.given(
    "mission-control project add /code/budget --format jsonl",
  )
  guard added.last_record() is Project(record) else {
    fail("project registration failed")
  }
  let project = record.id
  let run = @app.LiveRunId("budget")
  let text =
    #|id: review
    #|on: {event: run.budget_exceeded, budget: commits}
    #|action: {kind: enlist_agent, role: delivery-manager}
    #|policy: automatic
  let rule = @workflows.Trigger::parse(text)
  let start : @runs.LiveRunEvent = RunStarted(
    project~,
    run_id=run,
    binding=@app.LiveRunBinding(
      level=Change,
      branch=@app.LineName("feat/budget"),
    ),
    workflow=@app.WireWorkflowName("build"),
    workflow_digest=@app.WorkflowDigest("sha256:" + "a".repeat(64)),
    initial_triggers=[rule],
    stage=@app.WireStageId("review"),
    step=None,
    policy=None,
    started_at=@app.UnixMillis(1000L),
  )
  ignore(store.append(project, run, NoStream, [start]))
  if budget_browser() is Some(_) {
    let peer = @app.LiveRunId("other")
    let alternate = @workflows.Trigger::parse(text + "\ncooldown: 5m")
    let parallel : @runs.LiveRunEvent = RunStarted(
      project~,
      run_id=peer,
      binding=@app.LiveRunBinding(
        level=Change,
        branch=@app.LineName("feat/other"),
      ),
      workflow=@app.WireWorkflowName("build"),
      workflow_digest=@app.WorkflowDigest("sha256:" + "b".repeat(64)),
      initial_triggers=[alternate],
      stage=@app.WireStageId("review"),
      step=None,
      policy=None,
      started_at=@app.UnixMillis(1000L),
    )
    ignore(store.append(project, peer, NoStream, [parallel]))
  }
  let dir = @core.FolderPath(self.path("/journal"), platform())
  let service = @server.TriggerExecution(
    dir~,
    workspace_roots=() => [],
    now=() => now,
    live_runs=live,
    access=session,
    decision=session,
    providers=session,
    proposals=session,
  )
  let bound = service.sync_live_run(project, run)
  let sub = bound.plan().subscriptions[0]
  let base = @sources.Checkpoint(sub).advance(
    sub,
    Metrics(budget_branch(@app.off_plan_commits)),
    @app.UnixMillis(2000L),
  )
  let observed = base.advance(
    sub,
    Metrics(budget_branch(@app.off_plan_commits + 1)),
    @app.UnixMillis(4000L),
  )
  guard observed.pending() is Some(event) &&
    event.observation.event is BudgetExceeded(Commits) else {
    fail("missing crossing")
  }
  session.batch = Some(event)
  session.execution = Some(service)
  session.authorize(project, run, bound.snapshot.rules[0].id, now)
  self.budget = Some(session)
}

///|
fn trigger_budget_steps(world : LaunchWorld, setup : @moonspec.Setup) -> Unit {
  setup.given0("a running server with a verified budget review session", () => {
    world.step(place => place.start_budget())
  })
  setup.when0("the owner previews the budget crossing and evaluates it twice", () => {
    world.step(place => {
      guard place.budget is Some(session) && session.execution is Some(service) else {
        fail("no budget session")
      }
      let list = place.given(
        "mission-control trigger list --format jsonl",
        folder="/code/budget",
      )
      guard list.records() is [TriggerEntry(row)] else {
        fail("expected one visible rule")
      }
      let command = "mission-control trigger evaluate \{row.rule.text} --run budget --revision \{row.revision.to_string()} --format jsonl"
      let preview = place.given(command + " --dry-run", folder="/code/budget")
      guard preview.last_record()
        is TriggerEntry({ detail: Evaluation(result), .. }) else {
        fail("no simulation")
      }
      assert_true(
        result.matches && result.conditions == "match" && result.request is None,
      )
      assert_true(service.history(row.project).is_empty())
      let first = place.given(command, folder="/code/budget")
      guard first.last_record()
        is TriggerEntry({ detail: Evaluation({ request: Some(key), .. }), .. }) else {
        fail("no request")
      }
      let second = place.given(command, folder="/code/budget")
      guard second.last_record()
        is TriggerEntry(
          { detail: Evaluation({ request: Some(again), .. }), .. },
        ) else {
        fail("no retry")
      }
      assert_eq(key, again)
      guard service.reserve_next(row.project) is Some(attempt) else {
        fail("no reservation")
      }
      assert_eq(attempt.request.id.text, key.to_string())
      ignore(service.dispatch(row.project, attempt.request.id))
      assert_true(service.reserve_next(row.project) is None)
      assert_eq(service.history(row.project).length(), 1)
      assert_eq(session.calls, 1)
    })
  })
  setup.then0("the command reports one stored verdict and one question", () => {
    world.step(place => {
      let history = place.given(
        "mission-control trigger history --run budget --format jsonl",
        folder="/code/budget",
      )
      guard history.records()
        is [TriggerEntry({ detail: Activity(verdict), .. })] else {
        fail("expected one verdict")
      }
      assert_eq(verdict.status, "ask-owner")
      let inbox = place.given(
        "mission-control action list --format jsonl",
        folder="/code/budget",
      )
      guard inbox.records() is [TriggerEntry({ detail: Action(item), .. })] else {
        fail("expected one question")
      }
      assert_eq(item.request, verdict.request)
      assert_true(item.question)
      assert_eq(item.text, "Split the work?")
    })
  })
  setup.when0("the owner reviews and confirms the response in Automation", () => {
    world.step(place => {
      guard budget_browser() is Some(browser) else { fail("missing browser") }
      place.browser_step(browser, "respond")
    })
  })
  setup.when0("the owner retries the same response after losing the reply", () => {
    world.step(place => {
      let inbox = place.last().records()
      guard inbox is [TriggerEntry(row)] && row.detail is Action(item) else {
        fail("missing owner request")
      }
      if budget_browser() is Some(browser) {
        place.browser_step(browser, "question")
      }
      let mutation = "e".repeat(64)
      let command = "mission-control action respond \{row.rule.text} --run budget --revision \{row.revision.to_string()} --request \{item.request.to_string()} --answer \"Split the change\" --mutation \{mutation} --format jsonl"
      let first = place.given(command, folder="/code/budget")
      let retry = place.given(command, folder="/code/budget")
      guard first.last_record() is TriggerReceipt(receipt) &&
        retry.last_record() is TriggerReceipt(repeated) else {
        fail("missing receipt")
      }
      assert_eq(receipt, repeated)
    })
  })
  setup.then0(
    "the owner edits, adopts, pauses, resumes, grants and revokes the rule",
    () => {
      world.step(place => {
        guard budget_browser() is Some(browser) &&
          place.budget is Some(session) &&
          session.batch is Some(batch) &&
          session.execution is Some(service) else {
          fail("missing budget session")
        }
        let project = batch.observation.project
        let run = batch.observation.run
        place.browser_step(browser, "edit")
        let file = place.path(
          "/code/budget/.mission-control/workflows/build.yaml",
        )
        let text = @fs.read_file(file).text()
        guard @workflows.WorkflowPack::parse(text) is Defines(pack) &&
          pack.triggers is [declaration] &&
          declaration.rule.policy == Approval &&
          text.contains("# Keep this note") else {
          fail("missing reviewed rule")
        }
        let rule = declaration.rule
        guard service.current(project, run) is Some(before) &&
          before.rules[0].revision.text != rule.revision().to_string() else {
          fail("save changed the active run")
        }
        session.saved_rule = Some(
          (rule, @app.RevisionId(@runs.sha256_hex(@utf8.encode(text)))),
        )
        let other = service.sync_live_run(project, @app.LiveRunId("other"))
        place.browser_step(browser, "adopt")
        let unchanged = service.sync_live_run(project, @app.LiveRunId("other"))
        assert_eq(unchanged.snapshot.rules, other.snapshot.rules)
        session.owner = session.viewer
        place.browser_step(browser, "restricted")
        guard service.current(project, run) is Some(after) &&
          after.rules[0].revision.text == rule.revision().to_string() else {
          fail("missing adoption")
        }
        assert_eq(session.calls, 1)
        assert_eq(service.history(project).length(), 1)
      })
    },
  )
  setup.then0("the answer appears once in history and leaves the inbox", () => {
    world.step(place => {
      let inbox = place.given(
        "mission-control action list --format jsonl",
        folder="/code/budget",
      )
      assert_false(
        inbox.records().iter().any(record => record is TriggerEntry(_)),
      )
      let history = place.given(
        "mission-control trigger history --run budget --format jsonl",
        folder="/code/budget",
      )
      guard history.records() is [TriggerEntry({ detail: Activity(a), .. })] &&
        a.answer is Some(answer) else {
        fail("expected one answer")
      }
      assert_eq(answer.text, "Split the change")
      assert_eq(a.status, "answered")
      if budget_browser() is Some(browser) {
        place.browser_step(browser, "answered")
      }
      guard place.budget is Some(session) else { fail("missing session") }
      assert_eq(session.calls, 1)
    })
  })
}
