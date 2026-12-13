///|
/// A scoped owner exception. The hash covers the exact rule, actor, grantor,
/// destination, parameters and owner limits. It cannot confer entitlement.
#derive(Eq, Debug)
pub(all) struct Grant {
  id : @app.RevisionId
  run : @app.LiveRunId
  rule : Reference
  revision : Reference
  actor : @app.RevisionId
  owner : @app.RevisionId
  resource : @app.RevisionId
  scope : @app.RevisionId
  issued : @app.UnixMillis
  expires : @app.UnixMillis
}

///|
#derive(Eq, Debug)
pub(all) enum GrantChange {
  Issued(Grant)
  Revoked(@app.RevisionId, @app.RevisionId, @app.UnixMillis)
}

///|
pub fn Ledger::grant(self : Ledger, id : @app.RevisionId) -> Grant? {
  self.grants.get(id).bind(item => item)
}

///|
/// Most recently issued matching exception. Revocation removes the grant
/// but reserves its identity forever, including after a lost acknowledgment.
pub fn Ledger::active_grant(
  self : Ledger,
  scope : @app.RevisionId,
  now : @app.UnixMillis,
) -> Grant? {
  let mut result = None
  for item in self.grants.values() {
    if item is Some(grant) &&
      grant.scope == scope &&
      grant.issued <= now &&
      now < grant.expires {
      result = Some(grant)
    }
  }
  result
}

///|
pub fn Ledger::grant_history(self : Ledger) -> ReadOnlyArray[GrantChange] {
  ReadOnlyArray::from_array(self.grant_log.copy())
}

///|
fn Ledger::change_grant(
  self : Ledger,
  change : GrantChange,
) -> Unit raise ExecutionError {
  match change {
    Issued(g) => {
      guard !self.grants.contains(g.id) &&
        g.actor != g.owner &&
        g.expires > g.issued &&
        self.current(g.run) is Some(snapshot) &&
        snapshot.life == Active &&
        snapshot.rules
        .iter()
        .any(r => r.id == g.rule && r.revision == g.revision) &&
        self.active_grant(g.scope, g.issued) is None else {
        raise InvalidTransition
      }
      self.grants[g.id] = Some(g)
    }
    Revoked(id, owner, at) => {
      guard self.grant(id) is Some(g) && g.owner == owner && at >= g.issued else {
        raise InvalidTransition
      }
      self.grants[id] = None
    }
  }
  self.grant_log.push(change)
}

///|
fn encode_grant(change : GrantChange) -> Json {
  match change {
    Issued(g) =>
      {
        "Issued": {
          "id": g.id.to_json(),
          "run": g.run.to_json(),
          "rule": g.rule.json(),
          "revision": g.revision.json(),
          "actor": g.actor.to_json(),
          "owner": g.owner.to_json(),
          "resource": g.resource.to_json(),
          "scope": g.scope.to_json(),
          "issued": g.issued.to_json(),
          "expires": g.expires.to_json(),
        },
      }
    Revoked(id, owner, at) =>
      { "Revoked": [id.to_json(), owner.to_json(), at.to_json()] }
  }
}

///|
fn decode_grant(value : Json) -> GrantChange raise ExecutionError {
  match value {
    {
      "Issued": {
        "id": id,
        "run": run,
        "rule": rule,
        "revision": revision,
        "actor": actor,
        "owner": owner,
        "resource": resource,
        "scope": scope,
        "issued": issued,
        "expires": expires,
        ..
      },
      ..
    } =>
      Issued({
        id: read(id),
        run: read(run),
        rule: reference(rule),
        revision: reference(revision),
        actor: read(actor),
        owner: read(owner),
        resource: read(resource),
        scope: read(scope),
        issued: read(issued),
        expires: read(expires),
      })
    { "Revoked": [id, owner, at], .. } =>
      Revoked(read(id), read(owner), read(at))
    _ => raise MalformedRecord
  }
}
