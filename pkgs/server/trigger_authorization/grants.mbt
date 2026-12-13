///|
/// Build the grant from the current worker binding. Neither the destination
/// nor the effective parameters can be supplied by the client.
fn Dispatch::scope(
  self : Dispatch,
  request : @execution.Request,
) -> Scope raise Refusal {
  let ctx = self.context
  guard ctx.caller is Verified(worker) else { raise UnavailableAuthority }
  Scope(
    tenant=ctx.tenant,
    project=ctx.project,
    worker=worker.actor(),
    request~,
    limits=self.limits,
  )
}

///|
pub fn Dispatch::grant(
  self : Dispatch,
  actor : Context,
  snapshot : @execution.Snapshot,
  rule : @execution.Rule,
  id : @app.RevisionId,
  expires : @app.UnixMillis,
) -> @execution.Grant raise Refusal {
  guard actor.owner == self.context.owner && actor.now == self.context.now else {
    raise NotOwner
  }
  let ctx = self.context
  guard self.expires > ctx.now else { raise InvalidValidity }
  guard ctx.caller is Verified(worker) &&
    snapshot.life == Active &&
    snapshot.rules.contains(rule) else {
    raise InvalidScope
  }
  let scope : Scope = {
    tenant: ctx.tenant,
    project: ctx.project,
    worker: worker.actor(),
    run: snapshot.run,
    workflow: snapshot.workflow,
    rule,
    limits: self.limits,
  }
  let grant_id = @auth.GrantId::parse(id.to_string()) catch {
    _ => raise InvalidScope
  }
  let issued = actor.issue(grant_id, scope, expires)
  let key = scope.binding(issued.owner)
  {
    id: issued.id,
    run: scope.run,
    rule: scope.rule.id,
    revision: scope.rule.revision,
    actor: key.actor,
    owner: key.owner,
    resource: key.target,
    scope: key.digest,
    issued: issued.issued,
    expires,
  }
}

///|
pub fn Context::revoke(
  self : Context,
  grant : @execution.Grant,
) -> @execution.Event raise Refusal {
  guard self.is_owner() && principal_id(self.owner) == grant.owner else {
    raise NotOwner
  }
  self.require_direct(self.caller, Delegate, Trigger(grant.rule))
  GrantChanged(Revoked(grant.id, grant.owner, self.now))
}

///|
fn Dispatch::current_grant(
  self : Dispatch,
  request : @execution.Request,
  ledger : @execution.Ledger,
) -> Preauthorization? raise Refusal {
  let ctx = self.context
  guard ctx.caller is Verified(_) else { return None }
  let scope = self.scope(request)
  guard scope.policy() is Some(Approval) else { return None }
  let key = scope.binding(ctx.owner)
  guard ledger.active_grant(key.digest, ctx.now) is Some(grant) else {
    return None
  }
  guard grant.run == scope.run &&
    grant.rule == scope.rule.id &&
    grant.revision == scope.rule.revision &&
    grant.actor == key.actor &&
    grant.owner == key.owner &&
    grant.resource == key.target else {
    raise InvalidScope
  }
  Some({
    id: grant.id,
    owner: ctx.owner,
    scope,
    issued: grant.issued,
    expires: grant.expires,
  })
}
