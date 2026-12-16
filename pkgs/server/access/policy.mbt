// The Moon-Lander policy of one instance, made from its account records. Only
// an Allow of this policy admits work. The records are the facts: this file
// adds no name, role or default that the records do not give.

///|
/// The current authority of one instance. Make it again from the latest
/// records before each decision, because a method, a grant or an Account can
/// change between two decisions.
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
    ManageInvitations => "invitation.manage"
    ManageRegistration => "registration.manage"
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
    Visit | ManageInvitations | ManageRegistration | Operate =>
      resource(tenant, "instance", tenant.text())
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
/// The policy of an instance with these projects.
///
/// The owner of a personal instance can do all work of the instance. On a
/// shared instance each user can use only their own Account, and the stored
/// grants add the management of invitations and of registration. Nobody gets a
/// project, because no record can grant one yet.
pub fn InstancePolicy::InstancePolicy(
  instance : @accounts.Instance,
  projects : ArrayView[@app.ProjectId],
) -> InstancePolicy raise @auth.NameError {
  let id = instance.id().to_string()
  let tenant = @auth.Tenant::parse(id)
  let profile : @auth.Profile = {
    issuer: @auth.Issuer::parse("mission-control"),
    audience: @auth.Audience::parse(id),
  }
  let root = Need::Visit.resource(tenant)
  let resources : Array[(@auth.Resource, @auth.Resource?)] = [(root, None)]
  let grants : Array[@auth.Grant] = []
  fn permit(
    account : @app.AccountId,
    need : Need,
    extent : @auth.Extent,
  ) -> Unit raise @auth.NameError {
    grants.push(
      @auth.Grant::new(
        @auth.GrantId::parse("grant-\{grants.length()}"),
        actor=principal(profile, account),
        resource=need.resource(tenant),
        entitlement=@auth.Entitlement::parse(need.entitlement()),
        extent~,
      ),
    )
  }

  for account in instance.accounts() {
    resources.push((Need::UseAccount(account.id).resource(tenant), Some(root)))
    permit(account.id, Visit, Exact)
    permit(account.id, UseAccount(account.id), Exact)
  }
  for project in projects {
    resources.push(
      (Need::UseProject(project, ReadOnly).resource(tenant), Some(root)),
    )
  }
  if instance.access() is Shared(_) {
    for grant in instance.grants() {
      permit(
        grant.account,
        match grant.right {
          ManageInvitations => ManageInvitations
          ManageRegistration => ManageRegistration
        },
        Exact,
      )
    }
  } else {
    permit(instance.owner(), Operate, Exact)
    for project in projects {
      for effect in operations {
        permit(instance.owner(), UseProject(project, effect), Exact)
      }
    }
  }
  let entitlements = [
    Need::Visit.entitlement(),
    "account.use",
    Need::ManageInvitations.entitlement(),
    Need::ManageRegistration.entitlement(),
    Need::Operate.entitlement(),
    ..operations.map(project_entitlement),
  ].map(text => @auth.Entitlement::parse(text))
  let revision = @auth.Revision::parse(
    instance.policy().to_uint64().to_string(),
  )
  // A policy that Moon-Lander refuses decides nothing, so nobody gets access.
  let authority : @auth.Authority = Current(
    @auth.Policy::new(profile, revision, entitlements~, resources~, grants~),
  ) catch {
    _ => Unavailable
  }
  { authority, profile, tenant, }
}

///|
/// Decide for the Account of a live user session. The caller reads the session
/// and the records at `now`, and asks again before each delayed effect.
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
