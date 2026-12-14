///|
fn token(text : String) -> @execution.Reference {
  try! @execution.Reference(text)
}

///|
fn project() -> @app.ProjectId {
  try! @app.ProjectId("urn:mc:proj:budget-abcd1234")
}

///|
fn run_id(name~ : String = "first") -> @app.LiveRunId {
  try! @app.LiveRunId(name)
}

///|
fn rule(
  id : String,
  action : @execution.Action,
  rev~ : String = "A",
  policy~ : @execution.Policy = Automatic,
) -> @execution.Rule {
  try! @execution.Rule(
    id=token(id),
    revision=token(rev),
    source=token(id),
    action~,
    policy~,
    cooldown_ms=0L,
    canonical="pinned-\{id}-\{rev}",
  )
}

///|
fn recipient(
  rule : @execution.Rule,
  run~ : @app.LiveRunId = run_id(),
) -> @execution.Recipient {
  {
    run,
    rule: rule.id,
    revision: rule.revision,
    source: rule.source,
    conditions: Match,
  }
}

///|
fn crossing(index~ : Int32 = 1) -> @execution.Observation {
  {
    observed: @app.UnixMillis::zero(),
    occurrence: token("off-plan-\{index}"),
    inputs: [token("commits:6"), token("lines:2000")],
    event: Active,
    cause: Independent,
  }
}

///|
priv struct Fixture {
  folder : @core.FolderPath
  mut calls : Int32
  mut now : @app.UnixMillis
  mut decision : @execution.Decision
  mut condition : @execution.Conditions
  mut response : Json
  mut resuming : Bool
  mut available : Bool
  mut remaining : Int32
  mut evidence : @server.TriggerEvidence
  mut on_call : async () -> Unit
}

///|
fn Fixture::service(self : Fixture) -> @server.TriggerExecution {
  @server.TriggerExecution(
    dir=self.folder,
    workspace_roots=() => [],
    now=() => self.now,
    decision=self,
    providers=self,
  )
}

///|
async fn isolated(body : async (Fixture) -> Unit) -> Unit {
  let folder = @core.FolderPath(
    @fs.realpath(@fs.tmpdir(prefix="mc-execution-")),
    @server.machine_platform(),
  )
  defer @server.remove_tree(folder)
  body({
    folder,
    calls: 0,
    now: @app.UnixMillis::zero(),
    decision: Allow(token("approval")),
    condition: Match,
    response: Json::null(),
    resuming: false,
    available: true,
    remaining: 1,
    evidence: Unknown,
    on_call: () => (),
  })
}

///|
impl @server.TriggerDecisionPort for Fixture with fn conditions(self, _, _) {
  self.condition
}

///|
impl @server.TriggerDecisionPort for Fixture with fn decide(self, _, op) {
  match op {
    Start(_) => self.decision
    _ => Allow(token("owner"))
  }
}

///|
impl @server.TriggerProviders for Fixture with fn check(self, _, id) {
  if id.text == "lint" {
    Some(self)
  } else {
    None
  }
}

///|
impl @server.TriggerProviders for Fixture with fn repository(self, _, id) {
  if id.text == "project" {
    Some(self)
  } else {
    None
  }
}

///|
impl @server.TriggerProviders for Fixture with fn sessions(self, _, role) {
  if role.text == "delivery-manager" {
    Some(self)
  } else {
    None
  }
}

///|
impl @server.TriggerProviders for Fixture with fn reconcile(self, _, _) {
  self.evidence
}

///|
impl @server.TriggerCheck for Fixture with fn run(self, _, _) {
  self.calls += 1
  (self.on_call)()
  {
    passed: true,
    result: token("report"),
    writes: [{ artifact: token("file"), fingerprint: token("hash"), }],
  }
}

///|
impl @server.TriggerIssues for Fixture with fn open_issue(self, _, _, _) {
  self.calls += 1
  if self.calls == 1 {
    fail("lost reply")
  }
  (token("issue-2"), token("receipt"))
}

///|
impl @server.TriggerSessions for Fixture with fn model(self, _, _) {
  let catalog = @runs.default_model_catalog()
  let all = @model_policy.all_catalog_available(catalog)
  let policy = @model_policy.ResolutionRequest(
    catalog~,
    available=if self.available { all[:] } else { [] },
    stack=@model_policy.PolicyStack(
      workspace=try! @runs.make_policy_layer(
        "test",
        @model_policy.LevelPolicy(default_model=all[0]),
      ),
    ),
  )
  {
    policy,
    turn: if self.resuming {
      Resume(token("session"))
    } else {
      New
    },
    remaining: self.remaining,
  }
}

///|
impl @server.TriggerSessions for Fixture with fn enlist(
  self,
  _,
  _,
  turn,
  _,
  remaining,
) {
  @expect.expect(turn is Resume(_)).to_equal(self.resuming)
  @expect.expect(remaining).to_equal(self.remaining)
  self.calls += 1
  { session: token("session"), response: self.response, writes: [], }
}

///|
async fn Fixture::queue(
  self : Fixture,
  rules : ReadOnlyArray[@execution.Rule],
  index~ : Int32 = 1,
) -> ReadOnlyArray[@execution.Reference] {
  let service = self.service()
  service.bind(project(), run_id(), token("flow"), 1L, Confirmed(rules))
  let ids = service.handoff(
    project(),
    crossing(index~),
    rules.map(r => recipient(r)),
  )
  for id in ids {
    guard self.service().reserve_next(project()) is Some(a) else {
      fail("missing reservation")
    }
    @expect.expect(a.request.id).to_equal(id)
  }
  ids
}

///|
async fn Fixture::statuses(self : Fixture) -> ReadOnlyArray[@execution.Status] {
  self.service().history(project()).map(a => a.status)
}
