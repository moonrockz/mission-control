// The Moon-Lander policy of one personal instance. Only an Allow of this policy
// admits work.

///|
/// The current authority of one instance. Make it again before each decision.
pub struct InstancePolicy {
  priv authority : @auth.Authority
  priv profile : @auth.Profile
  priv tenant : @auth.Tenant
}

///|
let operations : ReadOnlyArray[@app.ToolEffect] = [
  ReadOnly,
  WorkspaceMutation,
  DestructiveMutation,
  AdminOrControl,
]

///|
fn project_entitlement(effect : @app.ToolEffect) -> String {
  match effect {
    ReadOnly => "project.read"
    WorkspaceMutation => "project.change"
    DestructiveMutation => "project.delete"
    AdminOrControl => "project.control"
  }
}

///|
fn Need::entitlement(self : Need) -> String {
  match self {
    Visit => "instance.visit"
    UseAccount(_) => "account.use"
    UseProject(_, effect) => project_entitlement(effect)
    Operate => "instance.operate"
  }
}

///|
fn resource(
  tenant : @auth.Tenant,
  kind : String,
  id : String,
) -> @auth.Resource raise @auth.NameError {
  {
    tenant,
    kind: @auth.ResourceKind::parse(kind),
    id: @auth.ResourceId::parse(id),
  }
}

///|
fn Need::resource(
  self : Need,
  tenant : @auth.Tenant,
) -> @auth.Resource raise @auth.NameError {
  match self {
    UseAccount(id) => resource(tenant, "account", id.to_string())
    UseProject(id, _) => resource(tenant, "project", id.to_string())
    Visit | Operate => resource(tenant, "instance", tenant.text())
  }
}

///|
fn principal(
  profile : @auth.Profile,
  account : @app.AccountId,
) -> @auth.Principal raise @auth.NameError {
  {
    issuer: profile.issuer,
    subject: @auth.Subject::parse(account.to_string()),
    kind: Person,
  }
}

///|
/// The policy of a personal instance with these projects. Its owner can do all
/// classified work of the instance, and no other Account can do anything.
pub fn InstancePolicy::InstancePolicy(
  owner : @app.AccountId,
  projects : ArrayView[@app.ProjectId],
) -> InstancePolicy raise @auth.NameError {
  // A server decides for one instance, so the Account ID of its owner names it.
  let id = owner.to_string()
  let tenant = @auth.Tenant::parse(id)
  let profile : @auth.Profile = {
    issuer: @auth.Issuer::parse("mission-control"),
    audience: @auth.Audience::parse(id),
  }
  let root = Need::Visit.resource(tenant)
  let resources : Array[(@auth.Resource, @auth.Resource?)] = [
    (root, None),
    (Need::UseAccount(owner).resource(tenant), Some(root)),
  ]
  let grants : Array[@auth.Grant] = []
  fn permit(need : Need) -> Unit raise @auth.NameError {
    grants.push(
      @auth.Grant::new(
        @auth.GrantId::parse("grant-\{grants.length()}"),
        actor=principal(profile, owner),
        resource=need.resource(tenant),
        entitlement=@auth.Entitlement::parse(need.entitlement()),
        extent=Exact,
      ),
    )
  }

  for need in [Need::Visit, UseAccount(owner), Operate] {
    permit(need)
  }
  for project in projects {
    resources.push(
      (Need::UseProject(project, ReadOnly).resource(tenant), Some(root)),
    )
    for effect in operations {
      permit(UseProject(project, effect))
    }
  }
  let entitlements = [
    Need::Visit.entitlement(),
    "account.use",
    Need::Operate.entitlement(),
    ..operations.map(project_entitlement),
  ].map(text => @auth.Entitlement::parse(text))
  // The rules never change while the server runs.
  let revision = @auth.Revision::parse("1")
  // A policy that Moon-Lander refuses decides nothing, so nobody gets access.
  let authority : @auth.Authority = Current(
    @auth.Policy::new(profile, revision, entitlements~, resources~, grants~),
  ) catch {
    _ => Unavailable
  }
  { authority, profile, tenant, }
}

///|
/// Decide for the Account of a caller with a session at `now`.
pub fn InstancePolicy::decide(
  self : InstancePolicy,
  account : @app.AccountId,
  need : Need,
  now~ : @app.UnixMillis,
) -> @auth.Decision raise @auth.NameError {
  let now = now.to_int64() / 1000L
  // The proof is the session, and it counts only for this one decision.
  let access : @auth.Verification[@auth.Access] = Verified(
    self.profile.from_verified(
      actor=principal(self.profile, account),
      audience=self.profile.audience,
      start=now,
      expiry=now + 1L,
    ),
  ) catch {
    _ => Rejected
  }
  self.authority.decide(
    access,
    @auth.Request::new(
      @auth.Entitlement::parse(need.entitlement()),
      need.resource(self.tenant),
    ),
    now~,
  )
}
