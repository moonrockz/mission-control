///|
/// Provider capabilities resolved by the host. A workspace declaration
/// cannot register a check, expand a model budget or permit a file root.
#derive(Eq, Debug)
pub(all) enum Capability {
  Unavailable
  Forbidden
  ReadOnly
  BudgetedVerdict
  WorkspaceWrite
}

///|
/// The host supplies the effective restrictions and a digest of the actual
/// arguments after expansion. Never include template values in evidence.
#derive(Eq, Debug)
pub(all) struct Limits {
  capability : Capability
  floor : @execution.Policy
  arguments : @app.RevisionId
  disclosure : @execution.Reference?
}

///|
/// A pre-authorization covers one worker, project, run, rule version,
/// operation, target and parameter set. It does not travel with a pack.
#derive(Eq)
pub struct Scope {
  tenant : @auth.Tenant
  project : @app.ProjectId
  worker : @auth.Principal
  run : @app.LiveRunId
  workflow : @execution.Reference
  rule : @execution.Rule
  limits : Limits
}

///|
pub fn Scope::Scope(
  tenant~ : @auth.Tenant,
  project~ : @app.ProjectId,
  worker~ : @auth.Principal,
  request~ : @execution.Request,
  limits~ : Limits,
) -> Scope {
  {
    tenant,
    project,
    worker,
    run: request.run,
    workflow: request.workflow,
    rule: request.rule,
    limits,
  }
}

///|
fn Scope::effect(self : Scope) -> (Operation, Target) {
  effect_of(self.rule.action, self.run)
}

///|
fn effect_of(
  action : @execution.Action,
  run : @app.LiveRunId,
) -> (Operation, Target) {
  match action {
    RunCheck(id) => (RunCheck, Check(id))
    EnlistAgent(id) => (EnlistAgent, Agent(id))
    DraftImprovement(_) => (DraftImprovement, Run(run))
    OpenIssue(id, _) => (OpenIssue, Repository(id))
    CreateActionItem(_) => (CreateActionItem, Run(run))
  }
}

///|
fn Scope::rights(self : Scope) -> ReadOnlyArray[(Operation, Target)] {
  let (action, destination) = self.effect()
  let rights : Array[(Operation, Target)] = [
    (action, Trigger(self.rule.id)),
    (action, Run(self.run)),
  ]
  if destination != Run(self.run) {
    rights.push((action, destination))
  }
  if self.limits.capability == WorkspaceWrite {
    rights.push((WriteWorkspace, Run(self.run)))
  }
  if self.limits.disclosure is Some(folder) {
    rights.push((Disclose, Folder(folder)))
  }
  ReadOnlyArray::from_array(rights)
}

///|
fn stricter(a : @execution.Policy, b : @execution.Policy) -> @execution.Policy {
  match (a, b) {
    (Prohibited, _) | (_, Prohibited) => Prohibited
    (Approval, _) | (_, Approval) => Approval
    (Notify, _) | (_, Notify) => Notify
    _ => Automatic
  }
}

///|
/// No exception overrides a prohibition. A missing provider remains
/// distinguishable from a policy refusal.
pub fn Scope::policy(self : Scope) -> @execution.Policy? {
  let limit = stricter(self.rule.policy, self.limits.floor)
  if limit == Prohibited {
    return Some(Prohibited)
  }
  let default_policy : @execution.Policy = match
    (self.rule.action, self.limits.capability) {
    (_, Forbidden) => Prohibited
    (_, Unavailable) => return None
    (EnlistAgent(role), BudgetedVerdict) if role.text == "delivery-manager" =>
      Automatic
    (_, BudgetedVerdict) => Prohibited
    (DraftImprovement(_), _) | (OpenIssue(_, _), _) | (_, WorkspaceWrite) =>
      Approval
    (EnlistAgent(_), ReadOnly) => Notify
    (RunCheck(_), ReadOnly) | (CreateActionItem(_), ReadOnly) => Automatic
  }
  Some(stricter(limit, default_policy))
}

///|
#derive(Eq)
pub struct Preauthorization {
  id : @app.RevisionId
  scope : Scope
  owner : @auth.Principal
  issued : @app.UnixMillis
  expires : @app.UnixMillis
}

///|
#derive(Eq, Debug)
pub(all) suberror Refusal {
  NotOwner
  InvalidScope
  InvalidValidity
  MissingRight(Operation)
  UnavailableAuthority
  AlreadyDecided
  StaleApproval
}

///|
fn Context::require_direct(
  self : Context,
  actor : @auth.Verification[@auth.Access],
  operation : Operation,
  target : Target,
) -> Unit raise Refusal {
  let decision = self.check(actor, operation, target) catch {
    _ => raise UnavailableAuthority
  }
  if decision.outcome() == Indeterminate {
    raise UnavailableAuthority
  }
  guard decision.allowed() && decision.grantor is None else {
    raise MissingRight(operation)
  }
}

///|
fn Context::can_delegate(
  self : Context,
  actor : @auth.Verification[@auth.Access],
  scope : Scope,
  expires : @app.UnixMillis,
) -> Unit raise Refusal {
  guard actor is Verified(access) &&
    access.actor() == self.owner &&
    self.owner.kind == Person else {
    raise NotOwner
  }
  guard self.project == scope.project &&
    self.tenant == scope.tenant &&
    self.owner != scope.worker &&
    scope.policy() is Some(Approval) else {
    raise InvalidScope
  }
  guard expires > self.now &&
    (expires.to_int64() - 1L) / 1000L < access.expiry() else {
    raise InvalidValidity
  }
  self.require_direct(actor, Delegate, Trigger(scope.rule.id))
  for (operation, resource) in scope.rights() {
    self.require_direct(actor, operation, resource)
  }
}

///|
/// Issuance checks the actual caller and the configured owner's current
/// authority. A delegated worker cannot issue a further exception.
pub fn Context::issue(
  self : Context,
  id : @auth.GrantId,
  scope : Scope,
  expires : @app.UnixMillis,
) -> Preauthorization raise Refusal {
  guard self.is_owner() else { raise NotOwner }
  self.can_delegate(self.caller, scope, expires)
  self.can_delegate(self.owner_access, scope, expires)
  {
    id: hash_fields([id.text()]),
    scope,
    owner: self.owner,
    issued: self.now,
    expires,
  }
}

///|
/// The caller supplies only a grant still present in the current journal.
/// An unavailable owner cannot extend an earlier decision across restart.
fn Context::honors(
  self : Context,
  grant : Preauthorization,
  scope : Scope,
) -> Bool raise Refusal {
  if self.owner_access is Unavailable {
    raise UnavailableAuthority
  }
  guard self.owner == grant.owner &&
    self.owner_present() &&
    grant.scope == scope &&
    self.now >= grant.issued &&
    self.now < grant.expires else {
    return false
  }
  self.can_delegate(self.owner_access, scope, grant.expires)
  true
}
