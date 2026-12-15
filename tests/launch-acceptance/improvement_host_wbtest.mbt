///|
priv struct FeedbackWorker {
  access : @auth.Access
}

///|
impl @auth.AccessProvider for FeedbackWorker with fn verify(self, _, _) {
  Verified(self.access)
}

///|
priv struct WorkbenchOwner {
  entered : @aqueue.Queue[Unit]
  release : @aqueue.Queue[Unit]
  mut opened : Int32
  mut closed : Int32
  access : @auth.Access
  mut policy : @server.TriggerAuthority?
  mut head : @server.PromotionHead?
  mut patch : (@app.RevisionId, @server.PromotionPatch)?
}

///|
impl @auth.AccessProvider for WorkbenchOwner with fn verify(self, _, _) {
  Verified(self.access)
}

///|
impl @server.TriggerProviders for WorkbenchOwner with fn check(_, _, _) {
  None
}

///|
impl @server.TriggerProviders for WorkbenchOwner with fn sessions(_, _, _) {
  None
}

///|
impl @server.TriggerProviders for WorkbenchOwner with fn repository(self, _, _) {
  Some(self)
}

///|
impl @server.TriggerProviders for WorkbenchOwner with fn reconcile(_, _, _) {
  Unknown
}

///|
fn review_ref(text : String) -> @evidence.Reference {
  try! @evidence.Reference(text)
}

///|
fn owner_profile() -> @auth.Profile raise {
  {
    issuer: @auth.Issuer::parse("launch"),
    audience: @auth.Audience::parse("instance"),
  }
}

///|
fn owner_actor() -> @auth.Principal raise {
  {
    issuer: owner_profile().issuer,
    kind: Person,
    subject: @auth.Subject::parse("owner"),
  }
}

///|
fn WorkbenchOwner::WorkbenchOwner() -> WorkbenchOwner raise {
  let profile = owner_profile()
  {
    entered: @aqueue.Queue(kind=Unbounded),
    release: @aqueue.Queue(kind=Unbounded),
    opened: 0,
    closed: 0,
    access: profile.from_verified(
      actor=owner_actor(),
      audience=profile.audience,
      start=0L,
      expiry=3000000000L,
    ),
    policy: None,
    head: None,
    patch: None,
  }
}

///|
/// This server exists only in the private launch fixture. Each grant names a
/// resource used by the scenario, including the server-assigned plan ID.
fn WorkbenchOwner::grant(
  self : WorkbenchOwner,
  p : @app.ProjectId,
  plan? : String,
  effect? : @execution.CloseIssue,
) -> Unit raise {
  let actor = owner_actor()
  let profile = owner_profile()
  let tenant = @auth.Tenant::parse("launch")
  let root = @server.improvement_resource(tenant, p, Project)
  let worker = {
    ..actor,
    kind: Service,
    subject: @auth.Subject::parse("assistant"),
  }
  let resources = [(root, None)]
  let author : @evidence.Author = {
    issuer: review_ref("launch"),
    subject: review_ref("owner"),
  }
  let work = @app.WorkItemRef("task-1")
  let targets : Array[@server.ImprovementTarget] = [
    Source(
      Agent({ issuer: review_ref("launch"), subject: review_ref("assistant"), }),
      General,
    ),
    Intent(review_ref("improve-review")),
    Destination(review_ref("product-team")),
    Supporting(review_ref("build-1")),
    Supporting(review_ref("check-log")),
    WorkflowSource(self.location()),
    Plan(Work(work)),
    Source(Person(author), Work(work)),
    Plan(Run(@app.LiveRunId("parent"))),
  ]
  let identity = @workflows.TriggerIdentity(
    @rdf.Iri(p.to_string()),
    @workflows.WorkflowName("check-flow"),
    @workflows.Trigger::parse(replacement()).id,
  )
  let issue = @workflows.TriggerIdentity(
    @rdf.Iri(p.to_string()),
    @workflows.WorkflowName("check-flow"),
    @workflows.Trigger::parse(issue_rule()).id,
  )
  if effect is Some(e) {
    targets.push(CloseIssue(e))
  }
  for name in ["alpha", "beta", "gamma", "future"] {
    let run = @app.LiveRunId(name)
    targets.push(Plan(Run(run)))
    targets.push(Source(RunLog, Run(run)))
    targets.push(Source(Automation(review_ref(identity.to_string())), Run(run)))
    targets.push(Source(Automation(review_ref(issue.to_string())), Run(run)))
  }
  if plan is Some(id) {
    targets.push(Plan(Run(@app.LiveRunId(id))))
  }
  for target in targets {
    resources.push(
      (@server.improvement_resource(tenant, p, target), Some(root)),
    )
  }
  let keys = []
  let grants = []
  for
    op in [
      @server.ImprovementOperation::Read,
      Dispatch,
      Contribute,
      Propose,
      Review,
      Assist,
      Draft,
      Trial,
      Promote,
      Adopt,
      Compensate,
    ] {
    let entitlement = @auth.Entitlement::parse(op.name())
    keys.push(entitlement)
    if op == Contribute {
      grants.push(
        @auth.Grant::new(
          @auth.GrantId::parse("agent-contribute"),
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
        actor~,
        entitlement~,
        resource=root,
        extent=Subtree,
      ),
    )
  }
  let authority = @auth.Policy::new(
    profile,
    @auth.Revision::parse(if plan is None { "initial" } else { "trial" }),
    entitlements=keys,
    resources~,
    grants~,
  )
  self.policy = Some({
    project: p,
    profile,
    tenant,
    owner: actor,
    owner_access: self,
    worker: FeedbackWorker::{
      access: profile.from_verified(
        actor=worker,
        audience=profile.audience,
        start=0L,
        expiry=3000000000L,
      ),
    },
    authority: Current(authority),
  })
}

///|
fn WorkbenchOwner::host(self : WorkbenchOwner) -> @server.TriggerHost {
  @server.TriggerHost(
    authority=_ => self.policy,
    evidence_available=(_, r) => ["build-1", "check-log"].contains(r.text),
    caller=_ => Some(self as &@auth.AccessProvider),
    providers=self,
    binding=(_, _, _, _, _) => None,
    worktree=_ => None,
    first=_ => false,
    facts=(_, _) => None,
    workbench=@server.ImprovementPorts(
      delivery_proof=(_, _, fact) => {
        fact == Build(review_ref("build-1"), review_ref("rev-1"))
      },
      issues=self,
      repository=self,
      suggest=observations => {
        claim: review_ref("Group repeated checks"),
        citations: observations.map(o => o.record.key),
      },
      draft=learnings => {
        revisions: learnings.map(l => l.learning.id),
        content: {
          change: review_ref("Five minute cooldown"),
          measure: review_ref("Requests per hour"),
        },
      },
    ),
  )
}

///|
fn replacement() -> String {
  "{id: check, on: {event: run.stage_entered}, action: {kind: run_check, check: lint}, policy: automatic, overridable: true, cooldown: 5m}"
}

///|
async fn Place::serve_improvements(
  self : Place,
  owner : WorkbenchOwner,
) -> Unit {
  let options : @server.ServeOptions = {
    folder: self.instance(default_instance),
    port: Free,
    version: @contracts.version(),
  }
  let ready = Ref(false)
  self.group.spawn_bg(no_wait=true, () => {
    @server.serve(options, reads=self.group, trigger_host=owner.host(), _ => {
      ready.val = true
    })
  })
  wait_until("the improvement server starts", () => ready.val)
}

///|
async fn Place::start_improvements(
  self : Place,
  owner : WorkbenchOwner,
) -> @app.ProjectId {
  self.serve_improvements(owner)
  self.make_folder("/code/checks")
  for slug in ["another-change", "improve-review"] {
    let folder = self.path("/code/checks/openspec/changes/" + slug)
    @fs.mkdir(folder, recursive=true, allow_exist=true)
    @fs.write_file(
      self.path("/code/checks/openspec/changes/" + slug + "/proposal.md"),
      "# " +
      (if slug == "improve-review" {
        "Keep review context"
      } else {
        "Another change"
      }) +
      "\n\n## Why\nTest selection.\n",
      create_mode=CreateOrTruncate,
    )
  }
  let dir = self.path("/code/checks/.mission-control/workflows")
  @fs.mkdir(dir, recursive=true, allow_exist=true)
  let original = replacement().replace_all(old="5m", new="1m")
  let original_issue = issue_rule().replace_all(old="5m", new="1m")
  let source =
    $|workflow: check-flow
    $|title: Checks
    $|initial: propose
    $|stages:
    $|  - id: propose
    $|    label: Propose
    $|  - id: deliver
    $|    label: Deliver
    $|transitions:
    $|  - from: propose
    $|    to: deliver
    $|triggers:
    $|  - \{original}
    $|  - \{original_issue}
  @fs.write_file(
    self.path("/code/checks/.mission-control/workflows/check.yaml"),
    source,
    create_mode=CreateOrTruncate,
  )
  guard self
    .given("mission-control project add /code/checks --format jsonl")
    .last_record()
    is Project(record) else {
    fail("project registration")
  }
  let files = @server.promotion_files(
    @core.FolderPath(self.path("/code/checks"), @server.machine_platform()),
  )
  owner.head = Some({
    repository: review_ref("checks"),
    branch: @app.LineName("main"),
    commit: @app.RevisionId("a".repeat(40)),
    files,
    review: Open,
  })
  owner.grant(record.id)
  let server = self.server()
  ignore(
    server.call(@app.start_live_run, {
      project: record.id,
      run_id: Some(@app.LiveRunId("parent")),
      binding: @app.LiveRunBinding(
        level=Change,
        product=@app.RunProductRef("editor"),
      ),
      workflow: @app.WireWorkflowName("product-lifecycle-v1"),
      stage: @app.WireStageId("improve"),
      step: None,
      policy: None,
    }),
  )
  for name in ["alpha", "beta", "gamma"] {
    ignore(
      server.call(@app.start_live_run, {
        project: record.id,
        run_id: Some(@app.LiveRunId(name)),
        binding: @app.LiveRunBinding(
          level=Change,
          branch=@app.LineName("feat/" + name),
        ),
        workflow: @app.WireWorkflowName("check-flow"),
        stage: @app.WireStageId("propose"),
        step: None,
        policy: None,
      }),
    )
  }
  record.id
}
