///|
priv struct Credentials {
  access : @auth.Access
}

///|
impl @auth.AccessProvider for Credentials with fn verify(self, _, _) {
  Verified(self.access)
}

///|
priv struct Fixture {
  folder : @core.FolderPath
  project : @app.ProjectId
  run : @app.LiveRunId
  mut now : @app.UnixMillis
  mut offline : Bool
  policy : @server.TriggerAuthority
  mut current : @server.TriggerAuthority?
}

///|
fn ref_(s : String) -> @evidence.Reference {
  try! @evidence.Reference(s)
}

///|
fn author() -> @evidence.Author {
  { issuer: ref_("local"), subject: ref_("reviewer"), }
}

///|
fn step(run : @app.LiveRunId) -> @evidence.Subject raise {
  Step({
    run,
    stage: @app.WireStageId("deliver"),
    step: @app.WireStepId("verify"),
  })
}

///|
/// Only the listed source subjects are in the grant subtree.
fn policy(
  project : @app.ProjectId,
  run : @app.LiveRunId,
  hide_ci~ : Bool = false,
  extra~ : ReadOnlyArray[@server.ImprovementTarget] = [],
  delegated~ : Bool = false,
  second? : @auth.Principal,
) -> @server.TriggerAuthority raise {
  let issuer = @auth.Issuer::parse("local")
  let audience = @auth.Audience::parse("host")
  let profile : @auth.Profile = { issuer, audience, }
  let tenant = @auth.Tenant::parse("engineering")
  let owner : @auth.Principal = {
    issuer,
    kind: Person,
    subject: @auth.Subject::parse("reviewer"),
  }
  let worker : @auth.Principal = {
    issuer,
    kind: Service,
    subject: @auth.Subject::parse("worker"),
  }
  let credential = fn(actor : @auth.Principal) raise {
    Credentials::{
      access: profile.from_verified(actor~, audience~, start=0L, expiry=999999L),
    }
  }
  let root = @server.improvement_resource(tenant, project, Project)
  let resources = [(root, None)]
  let targets : Array[@server.ImprovementTarget] = [
    ..extra,
    Plan(Run(run)),
    Plan(Product(@app.RunProductRef("editor"))),
    Plan(Work(@app.WorkItemRef("task-1"))),
    Source(RunLog, Run(run)),
    Source(RunLog, Run(@app.LiveRunId("second"))),
    Source(RunLog, step(run)),
    Source(Delivery(ref_("manager")), Run(run)),
    Source(Delivery(ref_("health")), Run(run)),
    Source(Delivery(ref_("budget")), Run(run)),
    Source(Automation(ref_("retry")), Run(run)),
    Source(Person(author()), Product(@app.RunProductRef("editor"))),
    Source(Person(author()), Work(@app.WorkItemRef("task-1"))),
    Source(Person(author()), step(run)),
    Supporting(ref_("review-7")),
  ]
  if !hide_ci {
    targets.push(Source(Ci(ref_("build")), Run(run)))
  }
  for t in targets {
    resources.push(
      (@server.improvement_resource(tenant, project, t), Some(root)),
    )
  }
  let keys = []
  let grants = []
  for
    op in [
      @server.ImprovementOperation::Collect,
      Dispatch,
      Contribute,
      Read,
      Propose,
      Review,
      Assist,
      Draft,
      Trial,
      Compensate,
      Promote,
      Adopt,
    ] {
    let entitlement = @auth.Entitlement::parse(op.name())
    keys.push(entitlement)
    if delegated && op == Adopt {
      for index, target in [@server.ImprovementTarget::Project, ..targets] {
        let grantor = if target is Source(Automation(_), _) {
          Some(worker)
        } else {
          None
        }
        grants.push(
          @auth.Grant::new(
            @auth.GrantId::parse("adopt-" + index.to_string()),
            actor=owner,
            entitlement~,
            resource=@server.improvement_resource(tenant, project, target),
            grantor?,
          ),
        )
      }
      continue
    }
    if second is Some(reader) && op is (Read | Review | Dispatch) {
      grants.push(
        @auth.Grant::new(
          @auth.GrantId::parse("reader-" + op.name()),
          actor=reader,
          entitlement~,
          resource=root,
          extent=Subtree,
        ),
      )
    }
    if op is (Read | Propose | Review) {
      grants.push(
        @auth.Grant::new(
          @auth.GrantId::parse("worker-" + op.name()),
          actor=worker,
          entitlement~,
          resource=root,
          extent=Subtree,
        ),
      )
    }
    grants.push(
      @auth.Grant::new(
        @auth.GrantId::parse(op.name()),
        actor=if op is Collect { worker } else { owner },
        entitlement~,
        resource=root,
        extent=Subtree,
      ),
    )
  }
  let policy = @auth.Policy::new(
    profile,
    @auth.Revision::parse(if hide_ci { "restricted" } else { "full" }),
    entitlements=keys,
    resources~,
    grants~,
  )
  {
    project,
    profile,
    tenant,
    owner,
    owner_access: credential(owner),
    worker: credential(worker),
    authority: Current(policy),
  }
}

///|
fn Fixture::service(self : Fixture) -> @server.ImprovementService {
  @server.ImprovementService(
    dir=self.folder,
    workspace_roots=() => [],
    authority=_ => self.current,
    now=() => self.now,
    available=(_, link) => !self.offline && link.text != "missing",
  )
}

///|
async fn Fixture::review(self : Fixture) -> @server.ImprovementView {
  self.service().review(self.project, self.policy.owner_access)
}

///|
async fn isolated(body : async (Fixture) -> Unit) -> Unit {
  let folder = @core.FolderPath(
    @fs.realpath(@fs.tmpdir(prefix="mc-evidence-")),
    @server.machine_platform(),
  )
  defer @server.remove_tree(folder)
  let project = @app.ProjectId("urn:mc:proj:editor-test")
  let run = @app.LiveRunId("first")
  let authority = policy(project, run)
  body({
    folder,
    project,
    run,
    now: @app.UnixMillis(1000L),
    offline: false,
    policy: authority,
    current: Some(authority),
  })
}

///|
fn Fixture::check(
  self : Fixture,
  attempt : String,
  source~ : @evidence.Source = Ci(ref_("build")),
) -> @evidence.Record {
  let id = ref_(attempt)
  let external : @evidence.Attempt = {
    provider: ref_("provider"),
    repository: ref_("repo"),
    check: ref_("compile"),
    attempt: id,
  }
  {
    key: {
      project: self.project,
      source,
      subject: Run(self.run),
      occurrence: id,
    },
    at: self.now,
    evidence: id,
    fact: Check({ passed: false, attempt: Some(external), }),
    trial: None,
  }
}

///|
async fn Fixture::completed(self : Fixture) -> @server.InMemoryLiveRunStore {
  let store = @server.InMemoryLiveRunStore(now=() => self.now)
  let start = @runs.LiveRunEvent::RunStarted(
    project=self.project,
    run_id=self.run,
    binding=@app.LiveRunBinding(
      level=Change,
      product=@app.RunProductRef("editor"),
    ),
    workflow=@app.WireWorkflowName("delivery"),
    workflow_digest=@app.WorkflowDigest("sha256:" + "1".repeat(64)),
    initial_triggers=[],
    stage=@app.WireStageId("deliver"),
    step=None,
    policy=None,
    started_at=self.now,
  )
  @expect.expect(
    @server.LiveRunStore::append(store, self.project, self.run, NoStream, [
      start,
      RunCompleted(completed_at=self.now),
    ]),
  ).to_equal(2L)
  store
}
