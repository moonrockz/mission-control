///|
impl @server.TriggerProviders for BudgetSession with fn check(_, _, _) {
  None
}

///|
impl @server.TriggerProviders for BudgetSession with fn sessions(self, _, _) {
  Some(self)
}

///|
impl @server.TriggerProviders for BudgetSession with fn repository(_, _, _) {
  None
}

///|
impl @server.TriggerProviders for BudgetSession with fn reconcile(_, _, _) {
  Unknown
}

///|
impl @server.TriggerSessions for BudgetSession with fn model(_, _, _) {
  let catalog = @runs.default_model_catalog()
  let available = @model_policy.all_catalog_available(catalog)
  let policy = @model_policy.ResolutionRequest(
    catalog~,
    available=available[:],
    stack=@model_policy.PolicyStack(
      workspace=try! @runs.make_policy_layer(
        "test",
        @model_policy.LevelPolicy(default_model=available[0]),
      ),
    ),
  )
  { policy, turn: New, remaining: 1, }
}

///|
impl @server.TriggerSessions for BudgetSession with fn enlist(
  self,
  _,
  request,
  _,
  _,
  _,
) {
  self.calls += 1
  {
    session: request.id,
    response: {
      "verdict": "ask_owner",
      "reason": "Budget exceeded",
      "question": "Split the work?",
    },
    writes: [],
  }
}

///|
fn BudgetSession::authorize(
  self : BudgetSession,
  project : @app.ProjectId,
  run : @app.LiveRunId,
  rule : @execution.Reference,
  now : @app.UnixMillis,
) -> Unit raise {
  let tenant = @auth.Tenant::parse("work")
  let issuer = @auth.Issuer::parse("host")
  let audience = @auth.Audience::parse("controls")
  let profile : @auth.Profile = { issuer, audience, }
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
  let root = @policy.resource(tenant, project, Project)
  let resources = [(root, None)]
  for
    target in [
      @policy.Target::Agent(@execution.Reference("delivery-manager")),
      Trigger(rule),
      Run(run),
      Run(@app.LiveRunId("other")),
    ] {
    resources.push((@policy.resource(tenant, project, target), Some(root)))
  }
  let actor = fn(
    who : @auth.Principal,
    rights : ArrayView[@policy.Operation],
  ) raise {
    let access = fn(person : @auth.Principal) raise {
      @auth.Verification::Verified(
        profile.from_verified(actor=person, audience~, start=1L, expiry=100L),
      )
    }
    let grants = []
    let keys = []
    for op in rights {
      let key = @auth.Entitlement::parse(op.name())
      keys.push(key)
      grants.push(
        @auth.Grant::new(
          @auth.GrantId::parse(op.name()),
          actor=owner,
          entitlement=key,
          resource=root,
          extent=Subtree,
        ),
      )
      if op is (RunCheck | EnlistAgent | CreateActionItem) {
        grants.push(
          @auth.Grant::new(
            @auth.GrantId::parse("worker-" + op.name()),
            actor=worker,
            entitlement=key,
            resource=root,
            extent=Subtree,
          ),
        )
      }
    }
    let policy = @auth.Policy::new(
      profile,
      @auth.Revision::parse("r-" + rights.length().to_string()),
      entitlements=keys,
      resources~,
      grants~,
    )
    @policy.Context(
      project~,
      tenant~,
      owner~,
      caller=access(who),
      owner_access=access(owner),
      now~,
      authority=Current(policy),
    )
  }
  let rights : Array[@policy.Operation] = [
    Delegate,
    Edit,
    Adopt,
    Pause,
    Resume,
    Inspect,
    ReadAudit,
    Respond,
    CreateActionItem,
    EnlistAgent,
    Evaluate,
    Observe,
  ]
  let digest = @app.RevisionId("1".repeat(64))
  self.owner = Some(actor(owner, rights))
  self.viewer = Some(actor(owner, [Inspect]))
  self.dispatch = Some({
    context: actor(worker, rights),
    expires: @app.UnixMillis(40000L),
    inputs: digest,
    limits: {
      capability: BudgetedVerdict,
      floor: Automatic,
      arguments: digest,
      disclosure: None,
    },
  })
}

///|
/// The fixture has one workflow file and no inherited layers. Only offer
/// the rule that the test reloaded from that file after a confirmed save.
impl @server.TriggerProposals for BudgetSession with fn saved(
  self,
  project,
  run,
  id,
) {
  guard self.batch is Some(batch) &&
    batch.observation.project == project &&
    batch.observation.run == run &&
    batch.recipients.iter().any(r => r.rule == id.text) else {
    return None
  }
  self.saved_rule
}
