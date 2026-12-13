///|
/// The key binds a client mutation to a verified principal and tenant.
/// The payload digest prevents changing any part of a retried command.
#derive(Debug, Eq, ToJson, FromJson)
pub(all) struct Receipt {
  key : @app.RevisionId
  payload : @app.RevisionId
  actor : @app.RevisionId
  policy : @app.RevisionId
  run : @app.LiveRunId
  rule : @app.TriggerKey
  revision : @app.WorkflowDigest
  result : @app.TriggerReceipt
}

///|
/// Only these effects can carry a client receipt. A dispatch or a second
/// transaction can never be nested inside a control command.
#derive(Debug, Eq)
pub(all) enum ControlEffect {
  Adopt(@app.LiveRunId, ReadOnlyArray[Rule], Reference, @app.UnixMillis)
  Grant(GrantChange)
  Answer(ConsentRecord)
  Reply(Reference, Reference, @app.TriggerAnswer)
  Control(Scope, Bool, Reference)
}

///|
pub fn ControlEffect::from_event(
  event : Event,
) -> ControlEffect raise ExecutionError {
  match event {
    Changed(run, Adopted, rules, evidence, at) =>
      Adopt(run, rules, evidence, at)
    GrantChanged(change) => Grant(change)
    ConsentChanged(record) if record.state is (Approved | Rejected) =>
      Answer(record)
    Responded(id, key, answer) => Reply(id, key, answer)
    Controlled(scope, paused, key) => Control(scope, paused, key)
    _ => raise InvalidTransition
  }
}

///|
fn ControlEffect::event(self : ControlEffect) -> Event {
  match self {
    Adopt(run, rules, evidence, at) =>
      Changed(run, Adopted, rules, evidence, at)
    Grant(change) => GrantChanged(change)
    Answer(record) => ConsentChanged(record)
    Reply(id, key, answer) => Responded(id, key, answer)
    Control(scope, paused, key) => Controlled(scope, paused, key)
  }
}

///|
pub fn Ledger::receipt(self : Ledger, key : @app.RevisionId) -> Receipt? {
  self.receipts.get(key)
}

///|
pub fn Ledger::answer(self : Ledger, id : Reference) -> @app.TriggerAnswer? {
  self.answers.get(id)
}
