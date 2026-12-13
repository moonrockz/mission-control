///|
/// Reconstruct the receipt key and recheck read access before consulting
/// stored replies. A mutation ID is meaningful only for one verified caller.
pub fn Context::control_receipt(
  self : Context,
  input : @app.TriggerMutation,
) -> @execution.Receipt raise Refusal {
  guard input.project == self.project && self.caller is Verified(access) else {
    raise InvalidScope
  }
  let rule = @execution.Reference(input.rule.text) catch {
    _ => raise InvalidScope
  }
  let read = self.decide(Inspect, Trigger(rule)) catch {
    _ => raise UnavailableAuthority
  }
  if read.outcome() == Indeterminate {
    raise UnavailableAuthority
  }
  guard read.allowed() && read.revision is Some(revision) else {
    raise MissingRight(Inspect)
  }
  self.require_direct(self.caller, Inspect, Run(input.run))
  let actor = principal_id(access.actor())
  let key = hash_fields([
    self.tenant.text(),
    self.project.to_string(),
    actor.to_string(),
    input.mutation.to_string(),
  ])
  let payload = hash_fields([
    input.run.to_string(),
    input.rule.text,
    input.revision.to_string(),
    ToJson::to_json(input.control).stringify(),
  ])
  {
    key,
    actor,
    payload,
    policy: hash_fields([revision.text()]),
    run: input.run,
    rule: input.rule,
    revision: input.revision,
    result: { reference: key, at: self.now, },
  }
}

///|
/// Pause applies to this qualified rule across the project's live runs.
/// A run-specific permission alone cannot pause a workflow for its peers.
pub fn Context::authorize_pause(
  self : Context,
  rule : @execution.Reference,
  pause : Bool,
) -> Unit raise Refusal {
  let op : Operation = if pause { Pause } else { Resume }
  self.require_direct(self.caller, op, Trigger(rule))
  self.require_direct(self.caller, op, Project)
}

///|
/// A delivery manager question is directed to the owner. A separate action
/// item can be handled by another caller with response rights.
pub fn Context::can_respond(
  self : Context,
  attempt : @execution.Attempt,
) -> Bool {
  if attempt.status is Closed(Role(_, AskOwner(_, _) | CutScope(_))) &&
    !self.is_owner() {
    return false
  }
  try {
    self.require_direct(self.caller, Respond, Run(attempt.request.run))
    self.require_direct(self.caller, Respond, Trigger(attempt.request.rule.id))
    true
  } catch {
    _ => false
  }
}
