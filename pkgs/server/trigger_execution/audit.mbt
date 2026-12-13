///|
/// An indeterminate check records the interruption and leaves work queued.
/// A refusal closes it. Only a durable permit can start an effect.
#derive(Eq, Debug)
pub(all) enum Authorization {
  Automatic
  Notify
  Preauthorized(@app.RevisionId)
  Denied
  Indeterminate
}

///|
#derive(Eq, Debug)
pub(all) struct Evidence {
  request : Reference
  run : @app.LiveRunId
  revision : Reference
  at : @app.UnixMillis
  actor : @app.RevisionId?
  grantor : @app.RevisionId?
  grant : @app.RevisionId?
  policy : @app.RevisionId?
  resource : @app.RevisionId?
  operation : Reference
  reason : Reference
  outcome : Authorization
}

///|
/// A single replay index preserves the journal's order even with a fixed clock.
pub(all) enum AuditStep {
  Consent(ConsentRecord)
  Assessment(Evidence)
}

///|
pub fn Ledger::audit_steps(self : Ledger) -> ReadOnlyArray[AuditStep] {
  ReadOnlyArray::from_array(self.audit_log.copy())
}

///|
pub fn Ledger::evidence(self : Ledger) -> ReadOnlyArray[Evidence] {
  ReadOnlyArray::from_array(
    self.audit_log
    .iter()
    .filter_map(step => {
      match step {
        Assessment(record) => Some(record)
        Consent(_) => None
      }
    })
    .collect(),
  )
}

///|
fn Ledger::apply_evidence(
  self : Ledger,
  record : Evidence,
  sequence : Int64,
) -> Unit raise ExecutionError {
  let id = record.request
  let a = self.require_attempt(id)
  guard a.status is (Reserved | Pending) &&
    record.run == a.request.run &&
    record.revision == a.request.rule.revision else {
    raise InvalidTransition
  }
  match record.outcome {
    Indeterminate => ()
    Denied => self.apply_decision(id, Deny(record.reason), sequence)
    Automatic | Notify | Preauthorized(_) => {
      guard !self.consents.contains(id) &&
        record.actor is Some(_) &&
        record.policy is Some(_) &&
        record.resource is Some(_) &&
        !self.awaiting_writer(a.request) else {
        raise InvalidTransition
      }
      if record.outcome is Preauthorized(key) {
        guard self.grant(key) is Some(g) &&
          record.at >= g.issued &&
          record.at < g.expires &&
          g.run == record.run &&
          g.rule == a.request.rule.id &&
          g.revision == record.revision &&
          Some(g.owner) == record.grantor &&
          Some(g.actor) == record.actor &&
          Some(g.id) == record.grant &&
          Some(g.resource) == record.resource else {
          raise InvalidTransition
        }
      }
      self.apply_decision(id, Allow(record.reason), sequence)
    }
  }
  self.audit_log.push(Assessment(record))
}

///|
fn encode_evidence(r : Evidence) -> Json {
  let outcome : Json = match r.outcome {
    Automatic => "Automatic"
    Notify => "Notify"
    Preauthorized(id) => { "Preauthorized": id.to_json() }
    Denied => "Denied"
    Indeterminate => "Indeterminate"
  }
  {
    "request": r.request.json(),
    "run": r.run.to_json(),
    "revision": r.revision.json(),
    "at": r.at.to_json(),
    "actor": ToJson::to_json(r.actor),
    "grantor": ToJson::to_json(r.grantor),
    "grant": ToJson::to_json(r.grant),
    "policy": ToJson::to_json(r.policy),
    "resource": ToJson::to_json(r.resource),
    "operation": r.operation.json(),
    "reason": r.reason.json(),
    "outcome": outcome,
  }
}

///|
fn decode_evidence(j : Json) -> Evidence raise ExecutionError {
  guard j
    is {
      "request": id,
      "run": run,
      "revision": revision,
      "at": at,
      "actor": actor,
      "grantor": grantor,
      "grant": grant,
      "policy": policy,
      "resource": resource,
      "operation": operation,
      "reason": reason,
      "outcome": outcome,
      ..
    } else {
    raise MalformedRecord
  }
  let outcome : Authorization = match outcome {
    "Automatic" => Automatic
    "Notify" => Notify
    { "Preauthorized": key, .. } => Preauthorized(read(key))
    "Denied" => Denied
    "Indeterminate" => Indeterminate
    _ => raise MalformedRecord
  }
  {
    request: reference(id),
    run: read(run),
    revision: reference(revision),
    at: read(at),
    actor: read(actor),
    grantor: read(grantor),
    grant: read(grant),
    policy: read(policy),
    resource: read(resource),
    operation: reference(operation),
    reason: reference(reason),
    outcome,
  }
}
