///|
/// Rights are independent unless the host supplies explicit implications
/// to Moon-Lander. Selecting a Mission Control profile proves none of them.
#derive(Eq, Debug)
pub(all) enum Operation {
  Inspect
  Edit
  Adopt
  Evaluate
  Delegate
  Approve
  Respond
  ReadAudit
  Pause
  Resume
  Observe
  Disclose
  RunCheck
  EnlistAgent
  CreateActionItem
  OpenIssue
  DraftImprovement
  WriteWorkspace
}

///|
pub fn Operation::name(self : Operation) -> String {
  match self {
    Inspect => "trigger.inspect"
    Edit => "trigger.edit"
    Adopt => "trigger.adopt"
    Evaluate => "trigger.evaluate"
    Delegate => "trigger.delegate"
    Approve => "trigger.approve"
    Respond => "trigger.respond"
    ReadAudit => "trigger.audit"
    Pause => "trigger.pause"
    Resume => "trigger.resume"
    Observe => "trigger.observe"
    Disclose => "trigger.disclose"
    RunCheck => "trigger.run-check"
    EnlistAgent => "trigger.enlist-agent"
    CreateActionItem => "trigger.create-action-item"
    DraftImprovement => "trigger.draft-improvement"
    OpenIssue => "trigger.open-issue"
    WriteWorkspace => "trigger.workspace-write"
  }
}

///|
/// A resource always includes the project. Inheritance is a separate,
/// explicit parent edge in the host's Moon-Lander policy.
#derive(Eq, Debug)
pub(all) enum Target {
  Project
  Run(@app.LiveRunId)
  Trigger(@execution.Reference)
  Folder(@execution.Reference)
  Repository(@execution.Reference)
  Check(@execution.Reference)
  Agent(@execution.Reference)
}

///|
/// Compute opaque identifiers from separate components, never raw paths.
pub fn resource(
  tenant : @auth.Tenant,
  project : @app.ProjectId,
  target : Target,
) -> @auth.Resource raise @auth.NameError {
  let (kind, id) = match target {
    Project => ("project", "")
    Run(run) => ("run", run.to_string())
    Trigger(id) => ("trigger", id.text)
    Folder(id) => ("folder", id.text)
    Repository(id) => ("repository", id.text)
    Check(id) => ("check", id.text)
    Agent(id) => ("agent", id.text)
  }
  let key = ToJson::to_json((project.to_string(), kind, id)).stringify()
  {
    tenant,
    kind: @auth.ResourceKind::parse(kind),
    id: @auth.ResourceId::parse(@runs.sha256_hex(@utf8.encode(key))),
  }
}

///|
/// One snapshot from the verified host. Obtain another snapshot at every
/// protected boundary, including a retry and a delayed start.
pub struct Context {
  priv authority : @auth.Authority
  priv owner : @auth.Principal
  priv owner_access : @auth.Verification[@auth.Access]
  priv caller : @auth.Verification[@auth.Access]
  tenant : @auth.Tenant
  project : @app.ProjectId
  now : @app.UnixMillis
}

///|
pub fn Context::Context(
  authority~ : @auth.Authority,
  owner~ : @auth.Principal,
  owner_access~ : @auth.Verification[@auth.Access],
  caller~ : @auth.Verification[@auth.Access],
  tenant~ : @auth.Tenant,
  project~ : @app.ProjectId,
  now~ : @app.UnixMillis,
) -> Context {
  { authority, owner, owner_access, caller, tenant, project, now, }
}

///|
fn Context::check(
  self : Context,
  actor : @auth.Verification[@auth.Access],
  operation : Operation,
  target : Target,
) -> @auth.Decision raise @auth.NameError {
  let request = @auth.Request::new(
    @auth.Entitlement::parse(operation.name()),
    resource(self.tenant, self.project, target),
  )
  self.authority.decide(actor, request, now=self.now.to_int64() / 1000L)
}

///|
/// Keep the outcome, reason, principals, grant and revision as evidence.
/// Only an explicit Allow permits access.
pub fn Context::decide(
  self : Context,
  operation : Operation,
  target : Target,
) -> @auth.Decision raise @auth.NameError {
  self.check(self.caller, operation, target)
}

///|
fn Context::owner_present(self : Context) -> Bool {
  self.owner.kind == Person &&
  self.owner_access is Verified(access) &&
  access.actor() == self.owner
}

///|
fn Context::is_owner(self : Context) -> Bool {
  self.owner_present() &&
  self.caller is Verified(caller) &&
  caller.actor() == self.owner
}

///|
/// A notice is visible only to the verified owner with current inspection
/// rights on both the rule and its run. It grants no access to the audit.
pub fn Context::can_read_notice(
  self : Context,
  request : @execution.Request,
) -> Bool {
  guard self.is_owner() else { return false }
  try {
    for target in [Target::Run(request.run), Trigger(request.rule.id)] {
      self.require_direct(self.caller, Inspect, target)
      self.require_direct(self.owner_access, Inspect, target)
    }
    true
  } catch {
    _ => false
  }
}
