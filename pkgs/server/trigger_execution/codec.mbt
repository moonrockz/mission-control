// Version 1 persistence boundary. The journal uses constructor wrappers.
// Decode through smart constructors. No mutable JSON reaches the ledger.

///|
fn[T : @json.FromJson] read(value : Json) -> T raise ExecutionError {
  @json.from_json(value) catch {
    _ => raise MalformedRecord
  }
}

///|
fn Reference::json(self : Reference) -> Json {
  ToJson::to_json(self.text)
}

///|
fn reference(j : Json) -> Reference raise ExecutionError {
  Reference(read(j))
}

///|
fn encode_rule(rule : Rule) -> Json {
  let action : Json = match rule.action {
    RunCheck(check) => { "RunCheck": check.json() }
    EnlistAgent(role) => { "EnlistAgent": role.json() }
    DraftImprovement(rev) => { "DraftImprovement": rev.json() }
    OpenIssue(repo, template) =>
      { "OpenIssue": [repo.json(), ToJson::to_json(template)] }
    CreateActionItem(template) =>
      { "CreateActionItem": ToJson::to_json(template) }
  }
  let policy : Json = match rule.policy {
    Automatic => "Automatic"
    Approval => "Approval"
    Notify => "Notify"
    Prohibited => "Prohibited"
  }
  {
    "id": rule.id.json(),
    "source": rule.source.json(),
    "revision": rule.revision.json(),
    "policy": policy,
    "action": action,
    "cooldown_ms": ToJson::to_json(rule.cooldown_ms),
    "canonical": ToJson::to_json(rule.canonical),
  }
}

///|
fn decode_rule(j : Json) -> Rule raise ExecutionError {
  guard j
    is {
      "id": id,
      "source": source,
      "revision": revision,
      "policy": policy,
      "action": action,
      "cooldown_ms": cooldown,
      "canonical": canonical,
      ..
    } else {
    raise MalformedRecord
  }
  let kind : Action = match action {
    { "RunCheck": check, .. } => RunCheck(reference(check))
    { "EnlistAgent": role, .. } => EnlistAgent(reference(role))
    { "DraftImprovement": rev, .. } => DraftImprovement(reference(rev))
    { "OpenIssue": [repo, template], .. } =>
      OpenIssue(reference(repo), read(template))
    { "CreateActionItem": template, .. } => CreateActionItem(read(template))
    _ => raise MalformedRecord
  }
  let mode : Policy = match policy {
    "Automatic" => Automatic
    "Approval" => Approval
    "Notify" => Notify
    "Prohibited" => Prohibited
    _ => raise MalformedRecord
  }
  let text : String? = read(canonical)
  Rule(
    id=reference(id),
    source=reference(source),
    revision=reference(revision),
    policy=mode,
    action=kind,
    cooldown_ms=read(cooldown),
    canonical?=text,
  )
}

///|
fn[T] decode_list(
  j : Json,
  parse : (Json) -> T raise ExecutionError,
) -> ReadOnlyArray[T] raise ExecutionError {
  guard j is Array(values) else { raise MalformedRecord }
  ReadOnlyArray::from_array(values.map(parse))
}

///|
fn encode_life(life : Life) -> Json {
  match life {
    Active => "Active"
    Completed => "Completed"
    Cancelled => "Cancelled"
  }
}

///|
fn decode_life(j : Json) -> Life raise ExecutionError {
  match j {
    "Active" => Active
    "Completed" => Completed
    "Cancelled" => Cancelled
    _ => raise MalformedRecord
  }
}

///|
fn encode_recipient(r : Recipient) -> Json {
  let c : Json = match r.conditions {
    Match => "Match"
    Cleared => "Cleared"
    Unknown => "Unknown"
  }
  [ToJson::to_json(r.run), r.rule.json(), r.revision.json(), r.source.json(), c]
}

///|
fn decode_recipient(j : Json) -> Recipient raise ExecutionError {
  guard j is [run, rule, rev, src, c] else { raise MalformedRecord }
  let conditions : Conditions = match c {
    "Match" => Match
    "Cleared" => Cleared
    "Unknown" => Unknown
    _ => raise MalformedRecord
  }
  {
    run: read(run),
    rule: reference(rule),
    revision: reference(rev),
    source: reference(src),
    conditions,
  }
}

///|
fn encode_observation(obs : Observation) -> Json {
  let cause : Json = match obs.cause {
    Independent => "Independent"
    FromAttempt(id) => { "FromAttempt": id.json() }
    Write(a, b) => { "Write": [a.json(), b.json()] }
  }
  [
    ToJson::to_json(obs.observed),
    obs.occurrence.json(),
    ToJson::to_json(obs.inputs.map(r => r.json())),
    encode_life(obs.event),
    cause,
  ]
}

///|
fn decode_observation(j : Json) -> Observation raise ExecutionError {
  guard j is [observed, id, inputs, event, c] else { raise MalformedRecord }
  let cause : Cause = match c {
    "Independent" => Independent
    { "FromAttempt": parent, .. } => FromAttempt(reference(parent))
    { "Write": [a, b], .. } => Write(reference(a), reference(b))
    _ => raise MalformedRecord
  }
  {
    observed: read(observed),
    occurrence: reference(id),
    inputs: decode_list(inputs, reference),
    event: decode_life(event),
    cause,
  }
}

///|
fn encode_decision(d : Decision) -> Json {
  match d {
    Allow(e) => { "Allow": e.json() }
    Wait(e) => { "Wait": e.json() }
    Deny(e) => { "Deny": e.json() }
    Unavailable => "Unavailable"
    Obsolete => "Obsolete"
  }
}

///|
fn decode_decision(j : Json) -> Decision raise ExecutionError {
  match j {
    { "Allow": e, .. } => Allow(reference(e))
    { "Wait": e, .. } => Wait(reference(e))
    { "Deny": e, .. } => Deny(reference(e))
    "Unavailable" => Unavailable
    "Obsolete" => Obsolete
    _ => raise MalformedRecord
  }
}

///|
fn encode_outcome(outcome : Outcome) -> Json {
  match outcome {
    Check(ok, result) => { "Check": [ToJson::to_json(ok), result.json()] }
    Role(session, v) => {
      let value : Json = match v {
        Continue(reason) => { "Continue": ToJson::to_json(reason) }
        CutScope(reason) => { "CutScope": ToJson::to_json(reason) }
        AskOwner(reason, q) =>
          { "AskOwner": [ToJson::to_json(reason), ToJson::to_json(q)] }
      }
      { "Role": [session.json(), value] }
    }
    Agent(session) => { "Agent": session.json() }
    Item(id) => { "Item": id.json() }
    Draft(run) => { "Draft": ToJson::to_json(run) }
    Issue(ticket, receipt) => { "Issue": [ticket.json(), receipt.json()] }
    Failed(reason) => { "Failed": reason.json() }
    Unavailable => "Unavailable"
    Obsolete => "Obsolete"
    Forbidden => "Forbidden"
    InvalidResponse => "InvalidResponse"
  }
}

///|
fn decode_outcome(j : Json) -> Outcome raise ExecutionError {
  match j {
    { "Check": [ok, result], .. } => Check(read(ok), reference(result))
    { "Role": [session, v], .. } => {
      let reply : Json = match v {
        { "Continue": reason, .. } =>
          { "verdict": "continue", "reason": reason }
        { "CutScope": reason, .. } =>
          { "verdict": "cut_scope", "reason": reason }
        { "AskOwner": [reason, q], .. } =>
          { "verdict": "ask_owner", "reason": reason, "question": q }
        _ => raise MalformedRecord
      }
      Role(reference(session), verdict(reply))
    }
    { "Agent": session, .. } => Agent(reference(session))
    { "Item": id, .. } => Item(reference(id))
    { "Draft": run, .. } => Draft(read(run))
    { "Issue": [ticket, receipt], .. } =>
      Issue(reference(ticket), reference(receipt))
    { "Failed": reason, .. } => Failed(reference(reason))
    "Unavailable" => Unavailable
    "Obsolete" => Obsolete
    "Forbidden" => Forbidden
    "InvalidResponse" => InvalidResponse
    _ => raise MalformedRecord
  }
}

///|
fn encode_write(w : Write) -> Json {
  [w.artifact.json(), w.fingerprint.json()]
}

///|
fn decode_write(j : Json) -> Write raise ExecutionError {
  guard j is [a, b] else { raise MalformedRecord }
  { artifact: reference(a), fingerprint: reference(b), }
}

///|
/// Encode a private execution event for the versioned store.
pub fn encode(event : Event) -> Json {
  match event {
    Trial(change) => { "Trial": change.json() }
    Promotion(change) => { "Promotion": change.json() }
    Recorded(at, change) => { "Recorded": [at.to_json(), encode(change)] }
    Assessed(record) => { "Assessed": encode_evidence(record) }
    Saving(intent) => { "Saving": ToJson::to_json(intent) }
    Saved(key) => { "Saved": key.to_json() }
    Commanded(receipt, effect) =>
      { "Commanded": [ToJson::to_json(receipt), encode(effect.event())] }
    GrantChanged(change) => { "GrantChanged": encode_grant(change) }
    ConsentChanged(record) => { "ConsentChanged": encode_consent(record) }
    Bound(run, w, v, rules) =>
      {
        "Bound": [
          ToJson::to_json(run),
          w.json(),
          ToJson::to_json(v),
          ToJson::to_json(rules.map(encode_rule)),
        ],
      }
    BoundLive(run, w, v, rules) =>
      {
        "BoundLive": [
          ToJson::to_json(run),
          w.json(),
          ToJson::to_json(v),
          ToJson::to_json(rules.map(encode_rule)),
        ],
      }
    Advanced(run, v, life) =>
      {
        "Advanced": [
          ToJson::to_json(run),
          ToJson::to_json(v),
          encode_life(life),
        ],
      }
    Changed(run, result, rules, authority, at) => {
      let value : Json = match result {
        Adopted => "Adopted"
        Stale => "Stale"
        Refused => "Refused"
      }
      {
        "Changed": [
          ToJson::to_json(run),
          value,
          ToJson::to_json(rules.map(encode_rule)),
          authority.json(),
          ToJson::to_json(at),
        ],
      }
    }
    Controlled(scope, stop, authority) =>
      {
        "Controlled": [
          scope.workflow.json(),
          scope.rule.json(),
          ToJson::to_json(stop),
          authority.json(),
        ],
      }
    Received(obs, recipients) =>
      {
        "Received": [
          encode_observation(obs),
          ToJson::to_json(recipients.map(encode_recipient)),
        ],
      }
    Evaluated(id, at) => { "Evaluated": [id.json(), ToJson::to_json(at)] }
    Decided(id, d) => { "Decided": [id.json(), encode_decision(d)] }
    Lost(id) => { "Lost": id.json() }
    Finished(id, result, writes) =>
      {
        "Finished": [
          id.json(),
          encode_outcome(result),
          ToJson::to_json(writes.map(encode_write)),
        ],
      }
    RetrySafe(id, e) => { "RetrySafe": [id.json(), e.json()] }
    Responded(id, e, answer) =>
      { "Responded": [id.json(), e.json(), ToJson::to_json(answer)] }
    Resolved(id, e) => { "Resolved": [id.json(), e.json()] }
  }
}

///|
/// Refuse ambiguous or noncanonical records, including extra constructor tags.
pub fn decode(j : Json) -> Event raise ExecutionError {
  guard j is Object(fields) &&
    fields.length() == 1 &&
    fields.iter().next() is Some(tag) else {
    raise MalformedRecord
  }
  let event : Event = match tag {
    ("Trial", value) => Trial(decode_trial(value))
    ("Promotion", value) => Promotion(decode_promotion(value))
    ("Recorded", [at, change]) => Recorded(read(at), decode(change))
    ("Bound", [run, w, v, rules]) =>
      Bound(read(run), reference(w), read(v), decode_list(rules, decode_rule))
    ("BoundLive", [run, w, v, rules]) =>
      BoundLive(
        read(run),
        reference(w),
        read(v),
        decode_list(rules, decode_rule),
      )
    ("Advanced", [run, v, life]) =>
      Advanced(read(run), read(v), decode_life(life))
    ("Changed", [run, value, rules, e, at]) => {
      let result : Adoption = match value {
        "Adopted" => Adopted
        "Stale" => Stale
        "Refused" => Refused
        _ => raise MalformedRecord
      }
      Changed(
        read(run),
        result,
        decode_list(rules, decode_rule),
        reference(e),
        read(at),
      )
    }
    ("Controlled", [w, r, stop, e]) =>
      Controlled(
        { workflow: reference(w), rule: reference(r), },
        read(stop),
        reference(e),
      )
    ("Received", [obs, recipients]) =>
      Received(
        decode_observation(obs),
        decode_list(recipients, decode_recipient),
      )
    ("Evaluated", [id, at]) => Evaluated(reference(id), read(at))
    ("Assessed", record) => Assessed(decode_evidence(record))
    ("Saving", intent) => Saving(read(intent))
    ("Saved", key) => Saved(read(key))
    ("Commanded", [receipt, value]) => {
      guard value is Object(fields) && !fields.contains("Commanded") else {
        raise MalformedRecord
      }
      Commanded(read(receipt), ControlEffect::from_event(decode(value)))
    }
    ("GrantChanged", change) => GrantChanged(decode_grant(change))
    ("ConsentChanged", record) => ConsentChanged(decode_consent(record))
    ("Decided", [id, d]) => Decided(reference(id), decode_decision(d))
    ("Lost", id) => Lost(reference(id))
    ("Finished", [id, result, writes]) =>
      Finished(
        reference(id),
        decode_outcome(result),
        decode_list(writes, decode_write),
      )
    ("RetrySafe", [id, e]) => RetrySafe(reference(id), reference(e))
    ("Responded", [id, e, answer]) =>
      Responded(reference(id), reference(e), read(answer))
    ("Resolved", [id, e]) => Resolved(reference(id), reference(e))
    _ => raise MalformedRecord
  }
  guard encode(event) == j else { raise MalformedRecord }
  event
}
