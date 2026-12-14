///|
fn TrialPin::json(self : TrialPin) -> Json {
  [
    ToJson::to_json(self.participant),
    encode_rule(self.original),
    encode_rule(self.temporary),
    ToJson::to_json(self.requests.map(r => r.json())),
    ToJson::to_json(self.completed.map(r => r.json())),
  ]
}

///|
fn decode_pin(value : Json) -> TrialPin raise ExecutionError {
  guard value is [participant_, original, temporary, requests, completed] else {
    raise MalformedRecord
  }
  {
    participant: read(participant_),
    original: decode_rule(original),
    temporary: decode_rule(temporary),
    requests: decode_list(requests, reference),
    completed: decode_list(completed, reference),
  }
}

///|
/// Canonical digest input, also used in the private approval record.
pub fn TrialSelection::json(self : TrialSelection) -> Json {
  [ToJson::to_json(self.terms), ToJson::to_json(self.pins.map(p => p.json()))]
}

///|
fn TrialEvent::json(self : TrialEvent) -> Json {
  match self {
    Approve(id, selection, at) =>
      {
        "Approve": [ToJson::to_json(id), selection.json(), ToJson::to_json(at)],
      }
    Activate(id, at) =>
      { "Activate": [ToJson::to_json(id), ToJson::to_json(at)] }
    Stop(id, reason, at) =>
      {
        "Stop": [
          ToJson::to_json(id),
          ToJson::to_json(reason),
          ToJson::to_json(at),
        ],
      }
    Promote(tag, rule, at) =>
      {
        "Promote": [
          ToJson::to_json(tag.trial),
          ToJson::to_json(tag.participant),
          encode_rule(rule),
          ToJson::to_json(at),
        ],
      }
    Decide(e, owner, allow) =>
      {
        "Decide": [
          e.attempt.json(),
          e.repository.json(),
          e.issue.json(),
          e.receipt.json(),
          ToJson::to_json(owner),
          ToJson::to_json(allow),
        ],
      }
    RemedyResult(id, status) =>
      { "RemedyResult": [id.json(), ToJson::to_json(status)] }
  }
}

///|
fn decode_trial(value : Json) -> TrialEvent raise ExecutionError {
  match value {
    { "Approve": [id, [terms, pins], at], .. } =>
      Approve(
        read(id),
        { terms: read(terms), pins: decode_list(pins, decode_pin), },
        read(at),
      )
    { "Activate": [id, at], .. } => Activate(read(id), read(at))
    { "Stop": [id, reason, at], .. } => Stop(read(id), read(reason), read(at))
    { "Promote": [id, run, rule, at], .. } =>
      Promote(
        { trial: read(id), participant: read(run), },
        decode_rule(rule),
        read(at),
      )
    { "Decide": [id, repo, issue, receipt, owner, allow], .. } =>
      Decide(
        {
          attempt: reference(id),
          repository: reference(repo),
          issue: reference(issue),
          receipt: reference(receipt),
        },
        read(owner),
        read(allow),
      )
    { "RemedyResult": [id, status], .. } =>
      RemedyResult(reference(id), read(status))
    _ => raise MalformedRecord
  }
}
