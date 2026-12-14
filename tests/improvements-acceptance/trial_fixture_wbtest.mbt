///|
priv struct TrialCase {
  f : Fixture
  store : @server.InMemoryLiveRunStore
  runs : @server.LiveRunService
  request : @server.TrialRequest
  entered : @aqueue.Queue[Unit]
  release : @aqueue.Queue[Unit]
  mut pause : Bool
  mut deferred : Bool
  mut opens : Int32
  closed : Array[@execution.Reference]
  mut unsure : Bool
  mut proof : @execution.Reference?
}

///|
fn key(s : String) -> @execution.Reference {
  try! @execution.Reference(s)
}

///|
impl @server.TriggerDecisionPort for TrialCase with fn decide(_, _, _) {
  Allow(key("current"))
}

///|
impl @server.TriggerDecisionPort for TrialCase with fn conditions(_, _, _) {
  Match
}

///|
impl @server.TriggerProviders for TrialCase with fn check(self, _, _) {
  Some(self)
}

///|
impl @server.TriggerProviders for TrialCase with fn prepare_trial(self, _, _) {
  if self.deferred {
    self.entered.put(())
    self.release.get()
  }
  true
}

///|
impl @server.TriggerProviders for TrialCase with fn sessions(_, _, _) {
  None
}

///|
impl @server.TriggerProviders for TrialCase with fn repository(self, _, _) {
  Some(self)
}

///|
impl @server.TriggerProviders for TrialCase with fn reconcile(_, _, _) {
  Unknown
}

///|
impl @server.TriggerCheck for TrialCase with fn run(self, _, req) {
  if self.pause {
    self.entered.put(())
    self.release.get()
  }
  { passed: true, result: req.id, writes: [], }
}

///|
impl @server.TriggerIssues for TrialCase with fn open_issue(self, _, req, _) {
  self.opens += 1
  if self.pause {
    self.entered.put(())
    self.release.get()
  }
  (key("issue-" + req.id.text), key("receipt-" + req.id.text))
}

///|
impl @server.TrialIssues for TrialCase with fn prepare_closure(self, _, _) {
  if self.deferred {
    self.entered.put(())
    self.release.get()
  }
  true
}

///|
impl @server.TrialIssues for TrialCase with fn close_issue(self, _, effect) {
  self.closed.push(effect.issue)
  if self.unsure {
    fail("lost closure receipt")
  }
  key("closed")
}

///|
impl @server.TrialIssues for TrialCase with fn lookup_closure(self, _, _) {
  self.proof
}

///|
fn TrialCase::execution(self : TrialCase) -> @server.TriggerExecution {
  @server.TriggerExecution(
    dir=self.f.folder.child("journal"),
    workspace_roots=() => [],
    now=() => self.f.now,
    live_runs=self.runs,
    providers=self,
    decision=self,
  )
}

///|
fn TrialCase::trials(self : TrialCase) -> @server.WorkflowTrials raise {
  @server.WorkflowTrials(self.f.service(), self.execution())
}

///|
fn TrialCase::grant(
  self : TrialCase,
  effects~ : ReadOnlyArray[@execution.CloseIssue] = [],
  sources~ : Bool = true,
  location? : @execution.SourceLocation,
  others~ : ReadOnlyArray[@app.LiveRunId] = [],
  revoke? : @app.LiveRunId,
  delegated~ : Bool = false,
  hide_ci~ : Bool = false,
) -> Unit raise {
  let f = self.f
  let targets : Array[@server.ImprovementTarget] = [
    Plan(Run(self.request.plan)),
    Plan(Run(@app.LiveRunId("second"))),
    Plan(Run(@app.LiveRunId("third"))),
  ]
  for e in effects {
    targets.push(CloseIssue(e))
  }
  if location is Some(source) {
    targets.push(WorkflowSource(source))
  }
  for run in others {
    targets.push(Plan(Run(run)))
    targets.push(Source(RunLog, Run(run)))
  }
  let third = @app.LiveRunId("third")
  targets.push(Source(RunLog, Run(third)))
  if sources {
    for name in ["check", "issue", "protected"] {
      let identity = @workflows.TriggerIdentity(
        @rdf.Iri(f.project.to_string()),
        @workflows.WorkflowName("trial-flow"),
        change(name).id,
      )
      for run in [f.run, @app.LiveRunId("second"), third, ..others] {
        targets.push(Source(Automation(ref_(identity.to_string())), Run(run)))
      }
    }
  }
  f.current = Some(
    policy(
      f.project,
      f.run,
      delegated~,
      hide_ci~,
      extra=ReadOnlyArray::from_array(
        targets.filter(t => !(t is Plan(Run(run)) && Some(run) == revoke)),
      ),
    ),
  )
}

///|
fn pack() -> String {
  let yaml =
    #|workflow: trial-flow
    #|title: Delivery
    #|initial: propose
    #|stages:
    #|  - id: propose
    #|    label: Propose
    #|  - id: deliver
    #|    label: Deliver
    #|  - id: review
    #|    label: Review
    #|transitions:
    #|  - from: propose
    #|    to: deliver
    #|  - from: deliver
    #|    to: review
    #|triggers:
    #|  - id: check
    #|    on: {event: run.stage_entered}
    #|    action: {kind: run_check, check: lint}
    #|    policy: automatic
    #|    overridable: true
    #|    cooldown: 1s
    #|  - id: issue
    #|    on: {event: run.stage_entered}
    #|    action: {kind: open_issue, repository: tools, template: Hello}
    #|    policy: automatic
    #|    overridable: true
    #|    cooldown: 1s
    #|  - id: protected
    #|    on: {event: run.stage_entered}
    #|    action: {kind: run_check, check: lint}
    #|    policy: automatic
  yaml
}

///|
fn change(name : String, cooldown~ : String = "5s") -> @workflows.Trigger raise {
  let action = if name == "issue" {
    "kind: open_issue, repository: tools, template: Hello"
  } else {
    "kind: run_check, check: lint"
  }
  @workflows.Trigger::parse(
    "{id: \{name}, on: {event: run.stage_entered}, action: {\{action}}, policy: automatic, overridable: true, cooldown: \{cooldown}}",
  )
}

///|
async fn Fixture::trial_case(
  self : Fixture,
  name : String,
  mixed~ : Bool = false,
) -> TrialCase {
  let owner = self.policy.owner_access
  let store = @server.InMemoryLiveRunStore(now=() => self.now)
  let runs = @server.LiveRunService(store~, now=() => self.now, publish=(_, _) => {
    ()
  })
  let dir = self.folder.child(".mission-control").child("workflows")
  @fs.mkdir(dir.to_string(), recursive=true, allow_exist=true)
  @fs.write_file(
    dir.child("trial-flow.yaml").to_string(),
    pack(),
    create_mode=CreateOrTruncate,
  )
  let plan = self
    .service()
    .draft(
      runs,
      self.project,
      self.folder,
      owner,
      ref_("trial-plan"),
      Work(@app.WorkItemRef("task-1")),
      [self.accept()],
      content=content(),
    )
  let id = plan.summary.run_id
  ignore(
    runs.advance_live_run(
      {
        project: self.project,
        run_id: id,
        action: AdvanceStage(
          stage=@app.WireStageId("trial-decision"),
          step=None,
          gate_satisfied=None,
        ),
        expected_version: Some(plan.summary.version),
      },
      self.folder,
    ),
  )
  let second = @app.LiveRunId("second")
  for run in [self.run, second, @app.LiveRunId("third")] {
    if mixed {
      let text = if run == self.run {
        pack().replace(old="cooldown: 1s", new="cooldown: 2s")
      } else {
        pack()
      }
      @fs.write_file(
        dir.child("trial-flow.yaml").to_string(),
        text,
        create_mode=CreateOrTruncate,
      )
    }
    ignore(
      runs.start_live_run(
        {
          project: self.project,
          run_id: Some(run),
          binding: @app.LiveRunBinding(
            level=Change,
            branch=@app.LineName("feat/" + run.to_string()),
          ),
          workflow: @app.WireWorkflowName("trial-flow"),
          stage: @app.WireStageId("propose"),
          step: None,
          policy: None,
        },
        self.folder,
      ),
    )
  }
  let c : TrialCase = {
    f: self,
    store,
    runs,
    request: {
      plan: id,
      runs: [self.run, second],
      change: change(name),
      window: @execution.TrialWindow(
        start=@app.UnixMillis(3000L),
        end=@app.UnixMillis(23000L),
        duration_ms=20000L,
      ),
      replaces: None,
    },
    entered: @aqueue.Queue(kind=Unbounded),
    release: @aqueue.Queue(kind=Unbounded),
    opens: 0,
    pause: false,
    deferred: false,
    closed: [],
    unsure: false,
    proof: None,
  }
  c.grant()
  self.now = @app.UnixMillis(2000L)
  c
}

///|
async fn TrialCase::preview(self : TrialCase) -> @server.TrialPreview {
  self
  .trials()
  .preview(self.f.project, self.f.policy.owner_access, self.request)
}

///|
async fn TrialCase::approve(self : TrialCase, p : @server.TrialPreview) -> Unit {
  self
  .trials()
  .approve(self.f.project, self.f.policy.owner_access, self.request, p)
}

///|
async fn TrialCase::start(self : TrialCase) -> @server.TrialPreview {
  let p = self.preview()
  self.approve(p)
  self.f.now = self.request.window.start
  self.trials().recover(self.f.project)
  guard self.report(p).trial.activated == Some(self.f.now) else {
    fail("pending approval did not activate")
  }
  p
}

///|
async fn TrialCase::report(
  self : TrialCase,
  p : @server.TrialPreview,
) -> @server.TrialReport {
  self.trials().report(self.f.project, self.f.policy.owner_access, p.id)
}

///|
async fn TrialCase::queue(
  self : TrialCase,
  p : @server.TrialPreview,
  index : Int32,
  occurrence : String,
  original~ : Bool = false,
) -> @execution.Reference {
  let pin = p.selection.pins[index]
  let rule = if original { pin.original } else { pin.temporary }
  let svc = self.execution()
  let ids = svc.handoff(
    self.f.project,
    {
      occurrence: key(occurrence),
      observed: self.f.now,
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
  guard svc.reserve_next(self.f.project) is Some(a) &&
    a.status == Reserved &&
    a.request.id == ids[0] else {
    fail("no reservation")
  }
  ids[0]
}
