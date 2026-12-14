///|
/// A policy explanation is never a start permit. The dispatch transaction
/// must recheck the current worker, authority and approval independently.
#derive(Debug, Eq)
pub struct PolicyPreview {
  operation : Operation
  required : ReadOnlyArray[Operation]
  disposition : PreviewDisposition
  missing : ReadOnlyArray[Operation]
}

///|
#derive(Debug, Eq)
pub(all) enum PreviewDisposition {
  Automatic
  Notify
  Preauthorized
  ApprovalRequired
  Prohibited
  Denied
  Unavailable
}

///|
pub fn Dispatch::preview(
  self : Dispatch,
  ledger : @execution.Ledger,
  snapshot : @execution.Snapshot,
  rule : @execution.Rule,
) -> PolicyPreview raise Refusal {
  let ctx = self.context
  guard ctx.caller is Verified(worker) else { raise UnavailableAuthority }
  let scope : Scope = {
    tenant: ctx.tenant,
    project: ctx.project,
    worker: worker.actor(),
    run: snapshot.run,
    workflow: snapshot.workflow,
    rule,
    limits: self.limits,
  }
  let required = []
  let missing = []
  let mut indeterminate = scope.policy() is None
  for (op, resource) in scope.rights() {
    if !required.contains(op) {
      required.push(op)
    }
    let decision = ctx.decide(op, resource) catch {
      _ => raise UnavailableAuthority
    }
    if decision.outcome() == Indeterminate {
      indeterminate = true
    } else if !decision.allowed() && !missing.contains(op) {
      missing.push(op)
    }
  }
  // Only the immutable request facts enter the pure policy assessment.
  // No occurrence or request is allocated in the execution journal.
  guard snapshot.origin(rule.id) is Some(origin) else { raise InvalidScope }
  let reference = evidence("preview")
  let request : @execution.Request = {
    binding_generation: origin.generation,
    id: reference,
    run: snapshot.run,
    workflow: snapshot.workflow,
    rule,
    conditions: Match,
    observation: {
      observed: ctx.now,
      occurrence: reference,
      inputs: [],
      event: snapshot.life,
      cause: Independent,
    },
  }
  let exception = self.current_grant(request, ledger)
  let assessment = ctx.assess(
    request,
    self.limits,
    inputs=self.inputs,
    expires=self.expires,
    exception?,
  )
  let disposition : PreviewDisposition = if scope.policy() == Some(Prohibited) {
    Prohibited
  } else if indeterminate {
    Unavailable
  } else {
    match assessment.result {
      Automatic => Automatic
      Notify => Notify
      Preauthorized(_) => Preauthorized
      Awaiting(_) => ApprovalRequired
      Denied(_) => Denied
      Indeterminate | Consume(_) => Unavailable
    }
  }
  {
    operation: scope.effect().0,
    required: ReadOnlyArray::from_array(required),
    disposition,
    missing: ReadOnlyArray::from_array(missing),
  }
}
