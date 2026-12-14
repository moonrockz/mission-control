///|
priv struct Fixture {
  profile : @auth.Profile
  owner : @auth.Principal
  worker : @auth.Principal
  project : @app.ProjectId
  tenant : @auth.Tenant
  request : @execution.Request
  limits : Limits
  inputs : @app.RevisionId
}

///|
fn fixture() -> Fixture raise {
  let issuer = @auth.Issuer::parse("mission")
  let profile : @auth.Profile = {
    issuer,
    audience: @auth.Audience::parse("triggers"),
  }
  let owner : @auth.Principal = {
    issuer,
    kind: Person,
    subject: @auth.Subject::parse("owner"),
  }
  let worker = {
    ..owner,
    kind: Service,
    subject: @auth.Subject::parse("worker"),
  }
  let repo = @execution.Reference("reports")
  let rule = @execution.Rule(
    id=@execution.Reference("report"),
    revision=@execution.Reference("A"),
    source=@execution.Reference("files"),
    policy=Automatic,
    cooldown_ms=0L,
    action=OpenIssue(repo, "Notify the owner"),
  )
  let inputs = @app.RevisionId("1".repeat(64))
  let request : @execution.Request = {
    id: @execution.Reference("one"),
    run: @app.LiveRunId("current"),
    workflow: @execution.Reference("build"),
    binding_generation: 1L,
    rule,
    conditions: Match,
    observation: {
      observed: @app.UnixMillis(1000L),
      occurrence: @execution.Reference("crossing"),
      inputs: [repo],
      event: Active,
      cause: Independent,
    },
  }
  {
    profile,
    owner,
    worker,
    project: @app.ProjectId("urn:mc:proj:build"),
    tenant: @auth.Tenant::parse("team"),
    request,
    inputs,
    limits: {
      capability: ReadOnly,
      floor: Automatic,
      arguments: @app.RevisionId("2".repeat(64)),
      disclosure: None,
    },
  }
}

///|
fn Fixture::context(
  self : Fixture,
  actor : @auth.Principal,
  now~ : Int64 = 10000L,
  owner_rights~ : Bool = true,
  worker_rights~ : Bool = true,
  delegated~ : Bool = false,
  unavailable~ : Bool = false,
  revision~ : String = "one",
  subtree~ : Bool = true,
) -> Context raise {
  let profile = self.profile
  let access = fn(person : @auth.Principal) raise {
    @auth.Verification::Verified(
      profile.from_verified(
        actor=person,
        audience=profile.audience,
        start=1L,
        expiry=100L,
      ),
    )
  }
  let project = resource(self.tenant, self.project, Project)
  let operations : Array[Operation] = [
    OpenIssue,
    Approve,
    Delegate,
    Observe,
    Disclose,
    Inspect,
    Adopt,
  ]
  let rights = []
  let grants = []
  for op in operations {
    let entitlement = @auth.Entitlement::parse(op.name())
    rights.push(entitlement)
    if owner_rights && op is (OpenIssue | Approve | Delegate) {
      grants.push(
        @auth.Grant::new(
          @auth.GrantId::parse("owner-" + op.name()),
          actor=self.owner,
          entitlement~,
          resource=project,
          extent=Subtree,
        ),
      )
    }
    if worker_rights && op is (OpenIssue | Observe) {
      grants.push(
        @auth.Grant::new(
          @auth.GrantId::parse("worker-" + op.name()),
          actor=self.worker,
          entitlement~,
          resource=project,
          extent=if subtree { Subtree } else { Exact },
          grantor?=if delegated { Some(self.owner) } else { None },
        ),
      )
    }
  }
  let resources = [(project, None)]
  let targets : Array[Target] = [
    Trigger(self.request.rule.id),
    Run(self.request.run),
    Repository(@execution.Reference("reports")),
    Folder(@execution.Reference("worktree")),
  ]
  for target in targets {
    resources.push((resource(self.tenant, self.project, target), Some(project)))
  }
  let policy = @auth.Policy::new(
    profile,
    @auth.Revision::parse(revision),
    entitlements=rights,
    resources~,
    grants~,
  )
  Context(
    authority=if unavailable { Unavailable } else { Current(policy) },
    owner=self.owner,
    owner_access=access(self.owner),
    caller=access(actor),
    tenant=self.tenant,
    project=self.project,
    now=@app.UnixMillis(now),
  )
}

///|
test "only the owner can issue an exact grant within current rights and time" {
  let f = fixture()
  let owner = f.context(f.owner)
  let worker = f.context(f.worker)
  let scope = Scope(
    tenant=f.tenant,
    project=f.project,
    worker=f.worker,
    request=f.request,
    limits=f.limits,
  )
  let id = @auth.GrantId::parse("grant")
  let expires = @app.UnixMillis(100000L)
  let grant = owner.issue(id, scope, expires)
  let inputs = f.inputs
  @expect.expect(
    worker.assess(f.request, f.limits, inputs~, expires~, exception=grant).result
    is Preauthorized(_),
  ).to_equal(true)
  for
    (ctx, end) in [
      (worker, expires),
      (f.context(f.owner, owner_rights=false), expires),
      (owner, @app.UnixMillis(100001L)),
      (owner, owner.now),
    ] {
    try ctx.issue(id, scope, end) catch {
      NotOwner | InvalidValidity | MissingRight(_) => ()
      err => raise err
    } noraise {
      _ => fail("issuance exceeded authority")
    }
  }
  let changed = { ..f.limits, arguments: inputs, }
  @expect.expect(
    worker.assess(f.request, changed, inputs~, expires~, exception=grant).result
    is Awaiting(_),
  ).to_equal(true)
  let revoked = f.context(f.worker, owner_rights=false)
  @expect.expect(
    revoked.assess(f.request, f.limits, inputs~, expires~, exception=grant).result
    is Denied(_),
  ).to_equal(true)
  let forbidden = { ..f.limits, capability: Forbidden, }
  @expect.expect(
    worker.assess(f.request, forbidden, inputs~, expires~, exception=grant).result
    is Denied(_),
  ).to_equal(true)
}

///|
test "a one-use approval binds worker, inputs, complete request, time and policy" {
  let f = fixture()
  let owner = f.context(f.owner)
  let worker = f.context(f.worker)
  let inputs = f.inputs
  let expires = @app.UnixMillis(20000L)
  guard worker.assess(f.request, f.limits, inputs~, expires~).result
    is Awaiting(pending) else {
    fail("missing approval")
  }
  let approved = owner.answer(pending, Approve)
  let rejected = owner.answer(pending, Reject)
  try owner.answer(approved, Reject) catch {
    AlreadyDecided => ()
    err => raise err
  } noraise {
    _ => fail("second decision accepted")
  }
  guard worker.assess(f.request, f.limits, inputs~, expires~, approval=approved).result
    is Consume(consumed) else {
    fail("missing consumption")
  }
  for
    (ctx, request, digest, approval) in [
      (worker, f.request, inputs, consumed),
      (worker, f.request, inputs, rejected),
      (worker, f.request, f.limits.arguments, approved),
      (worker, { ..f.request, binding_generation: 2L, }, inputs, approved),
      (
        worker,
        { ..f.request, id: @execution.Reference("two"), },
        inputs,
        approved,
      ),
      (f.context(f.worker, now=20000L), f.request, inputs, approved),
      (f.context(f.worker, revision="next"), f.request, inputs, approved),
      (f.context(f.worker, worker_rights=false), f.request, inputs, approved),
      (owner, f.request, inputs, approved),
    ] {
    @expect.expect(
      ctx.assess(request, f.limits, inputs=digest, expires~, approval~).result
      is Denied(_),
    ).to_equal(true)
  }
}

///|
test "observe never implies disclose, explicit inheritance and current owner rights are required" {
  let f = fixture()
  let worker = f.context(f.worker)
  let folder = @execution.Reference("worktree")
  @expect.expect(worker.decide(Observe, Folder(folder)).allowed()).to_equal(
    true,
  )
  @expect.expect(worker.decide(Disclose, Folder(folder)).allowed()).to_equal(
    false,
  )
  @expect.expect(worker.decide(Adopt, Run(f.request.run)).allowed()).to_equal(
    false,
  )
  let expires = @app.UnixMillis(15000L)
  let inputs = f.inputs
  let disclosure = { ..f.limits, disclosure: Some(folder), }
  @expect.expect(
    worker.assess(f.request, disclosure, inputs~, expires~).result
    is Denied(MissingRight(Disclose)),
  ).to_equal(true)
  for
    ctx in [
      f.context(f.worker, subtree=false),
      f.context(f.worker, delegated=true, owner_rights=false),
    ] {
    @expect.expect(
      ctx.assess(f.request, f.limits, inputs~, expires~).result is Denied(_),
    ).to_equal(true)
  }
  let missing = f.context(f.worker, unavailable=true)
  @expect.expect(
    missing.assess(f.request, f.limits, inputs~, expires~).result
    is Indeterminate,
  ).to_equal(true)
  let other = @app.ProjectId("urn:mc:proj:another")
  let tenant = @auth.Tenant::parse("other")
  @expect.expect(
    resource(f.tenant, f.project, Folder(folder)) ==
    resource(f.tenant, other, Folder(folder)),
  ).to_equal(false)
  @expect.expect(
    resource(f.tenant, f.project, Folder(folder)) ==
    resource(tenant, f.project, Folder(folder)),
  ).to_equal(false)
}
