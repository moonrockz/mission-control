///|
/// Request-bound approval metadata. Only hashes and opaque references enter
/// the audit trail. Never retain provider claims, arguments or file contents.
#derive(Eq, Debug)
pub(all) struct Review {
  generation : Int64
  operation : Reference
  grant : @app.RevisionId?
  request : Reference
  run : @app.LiveRunId
  revision : Reference
  actor : @app.RevisionId
  owner : @app.RevisionId
  resource : @app.RevisionId
  policy : @app.RevisionId
  payload : @app.RevisionId
  issued : @app.UnixMillis
  expires : @app.UnixMillis
}

///|
#derive(Eq, Debug)
pub(all) enum Consent {
  Requested
  Approved
  Rejected
  Consumed
}

///|
#derive(Eq, Debug)
pub(all) struct ConsentRecord {
  review : Review
  at : @app.UnixMillis
  state : Consent
}

///|
pub fn Ledger::consent(self : Ledger, id : Reference) -> ConsentRecord? {
  self.consents.get(id)
}

///|
/// Validate each transition on replay. The same event that consumes the
/// approval starts the attempt. There is no independently spendable token.
fn Ledger::record_consent(
  self : Ledger,
  entry : ConsentRecord,
  sequence : Int64,
) -> Unit raise ExecutionError {
  let review = entry.review
  let id = review.request
  let attempt = self.require_attempt(id)
  guard attempt.generation == review.generation &&
    attempt.request.run == review.run &&
    attempt.request.rule.revision == review.revision &&
    entry.at >= review.issued &&
    entry.at < review.expires &&
    attempt.status is (Pending | Reserved) &&
    self.relevant(attempt.request) else {
    raise InvalidTransition
  }
  let prior = self.consents.get(id)
  if prior is Some(previous) &&
    (previous.review != review || previous.at > entry.at) {
    raise InvalidTransition
  }
  let reference = Reference("approval/" + review.payload.to_string())
  match (prior.map(r => r.state), entry.state) {
    (None, Requested) if review.issued == entry.at =>
      self.apply_decision(id, Wait(reference), sequence)
    (Some(Requested), Approved) =>
      self.attempts[id] = { ..attempt, status: Reserved, }
    (Some(Requested), Rejected) =>
      self.apply_decision(id, Deny(reference), sequence)
    (Some(Approved), Consumed) if !self.paused(attempt.request.scope()) &&
      !self.awaiting_writer(attempt.request) =>
      self.apply_decision(id, Allow(reference), sequence)
    _ => raise InvalidTransition
  }
  self.consents[id] = entry
  self.audit_log.push(Consent(entry))
}

///|
/// Ordered, immutable review history for the authorized audit projection.
pub fn Ledger::consent_history(self : Ledger) -> ReadOnlyArray[ConsentRecord] {
  ReadOnlyArray::from_array(
    self.audit_log
    .iter()
    .filter_map(step => {
      match step {
        Consent(record) => Some(record)
        Assessment(_) => None
      }
    })
    .collect(),
  )
}

///|
fn encode_consent(entry : ConsentRecord) -> Json {
  let review = entry.review
  let state : Json = match entry.state {
    Requested => "Requested"
    Approved => "Approved"
    Rejected => "Rejected"
    Consumed => "Consumed"
  }
  {
    "request": review.request.json(),
    "run": review.run.to_json(),
    "revision": review.revision.json(),
    "actor": review.actor.to_json(),
    "owner": review.owner.to_json(),
    "resource": review.resource.to_json(),
    "policy": review.policy.to_json(),
    "payload": review.payload.to_json(),
    "generation": ToJson::to_json(review.generation),
    "operation": review.operation.json(),
    "grant": ToJson::to_json(review.grant),
    "issued": review.issued.to_json(),
    "expires": review.expires.to_json(),
    "at": entry.at.to_json(),
    "state": state,
  }
}

///|
fn decode_consent(value : Json) -> ConsentRecord raise ExecutionError {
  guard value
    is {
      "request": id,
      "run": run,
      "revision": revision,
      "actor": actor,
      "owner": owner,
      "resource": resource,
      "policy": policy,
      "payload": payload,
      "generation": generation,
      "operation": operation,
      "grant": grant,
      "issued": issued,
      "expires": expires,
      "at": at,
      "state": state,
      ..
    } else {
    raise MalformedRecord
  }
  let state : Consent = match state {
    "Requested" => Requested
    "Approved" => Approved
    "Rejected" => Rejected
    "Consumed" => Consumed
    _ => raise MalformedRecord
  }
  {
    state,
    at: read(at),
    review: {
      request: reference(id),
      run: read(run),
      revision: reference(revision),
      actor: read(actor),
      owner: read(owner),
      resource: read(resource),
      policy: read(policy),
      payload: read(payload),
      generation: read(generation),
      operation: reference(operation),
      grant: read(grant),
      issued: read(issued),
      expires: read(expires),
    },
  }
}
