///|
/// A single decision is tied to the complete request and its current
/// authority. The executor stores the decision and start together.
#derive(Eq)
pub struct Approval {
  scope : Scope
  request : @execution.Request
  revision : @auth.Revision
  inputs : @app.RevisionId
  requested : @app.UnixMillis
  expires : @app.UnixMillis
  state : State
}

///|
#derive(Eq)
pub enum State {
  Pending
  Approved(@auth.Principal)
  Rejected(@auth.Principal)
  Consumed
}

///|
#derive(Eq, Debug)
pub(all) enum Answer {
  Approve
  Reject
}

///|
/// Evidence comes from Moon-Lander and contains no token or provider claims.
pub struct Assessment {
  checks : ReadOnlyArray[@auth.Decision]
  result : Disposition
}

///|
pub enum Disposition {
  Automatic
  Notify
  Preauthorized(Preauthorization)
  Awaiting(Approval)
  Consume(Approval)
  Denied(Refusal)
  Indeterminate
}

///|
fn Context::approval_current(
  self : Context,
  approval : Approval,
  access : @auth.Verification[@auth.Access],
) -> Unit raise Refusal {
  guard self.project == approval.scope.project &&
    self.tenant == approval.scope.tenant &&
    self.now >= approval.requested &&
    self.now < approval.expires else {
    raise StaleApproval
  }
  self.require_direct(access, Approve, Trigger(approval.scope.rule.id))
  self.require_direct(access, Approve, Run(approval.request.run))
  let decision = self.check(access, Approve, approval.scope.effect().1) catch {
    _ => raise UnavailableAuthority
  }
  if decision.outcome() == Indeterminate {
    raise UnavailableAuthority
  }
  guard decision.allowed() &&
    decision.grantor is None &&
    decision.revision == Some(approval.revision) else {
    raise StaleApproval
  }
}

///|
/// Apply only to the latest journal entry inside the project lock.
pub fn Context::answer(
  self : Context,
  approval : Approval,
  answer : Answer,
) -> Approval raise Refusal {
  guard approval.state == Pending else { raise AlreadyDecided }
  guard self.is_owner() else { raise NotOwner }
  self.approval_current(approval, self.caller)
  self.approval_current(approval, self.owner_access)
  {
    ..approval,
    state: match answer {
      Approve => Approved(self.owner)
      Reject => Rejected(self.owner)
    },
  }
}

///|
/// A start needs every right on its own resource. Re-evaluate the actual
/// worker before considering a one-use decision or owner exception.
pub fn Context::assess(
  self : Context,
  request : @execution.Request,
  limits : Limits,
  inputs~ : @app.RevisionId,
  expires~ : @app.UnixMillis,
  exception? : Preauthorization,
  approval? : Approval,
) -> Assessment {
  let checks : Array[@auth.Decision] = []
  fn result(outcome : Disposition) -> Assessment {
    { checks: ReadOnlyArray::from_array(checks), result: outcome, }
  }
  guard self.caller is Verified(worker) else {
    return result(
      if self.caller is Unavailable {
        Indeterminate
      } else {
        Denied(InvalidScope)
      },
    )
  }
  // A prior approval cannot extend the current host binding.
  guard expires > self.now else { return result(Denied(InvalidValidity)) }
  let scope = Scope(
    tenant=self.tenant,
    project=self.project,
    worker=worker.actor(),
    request~,
    limits~,
  )
  guard scope.policy() is Some(policy) else { return result(Indeterminate) }
  if policy == Prohibited {
    return result(Denied(InvalidScope))
  }
  for (operation, target) in scope.rights() {
    let decision = self.decide(operation, target) catch {
      _ => return result(Indeterminate)
    }
    checks.push(decision)
    if decision.outcome() == Indeterminate {
      return result(Indeterminate)
    }
    if !decision.allowed() {
      return result(Denied(MissingRight(operation)))
    }
    if decision.grantor is Some(grantor) {
      guard grantor == self.owner && grantor != worker.actor() else {
        return result(Denied(NotOwner))
      }
      if self.owner_access is Unavailable {
        return result(Indeterminate)
      }
      guard self.owner_present() else { return result(Denied(NotOwner)) }
      self.require_direct(self.owner_access, Delegate, Trigger(scope.rule.id)) catch {
        UnavailableAuthority => return result(Indeterminate)
        reason => return result(Denied(reason))
      }
      self.require_direct(self.owner_access, operation, target) catch {
        UnavailableAuthority => return result(Indeterminate)
        reason => return result(Denied(reason))
      }
    }
  }
  guard checks[0].revision is Some(revision) else {
    return result(Indeterminate)
  }
  if approval is Some(prior) {
    guard prior.scope == scope &&
      prior.request == request &&
      prior.inputs == inputs &&
      prior.revision == revision &&
      self.now >= prior.requested &&
      self.now < prior.expires else {
      return result(Denied(StaleApproval))
    }
    match prior.state {
      Rejected(_) | Consumed => return result(Denied(AlreadyDecided))
      Pending => return result(Awaiting(prior))
      Approved(owner) => {
        if self.owner_access is Unavailable {
          return result(Indeterminate)
        }
        guard self.owner_present() && owner == self.owner else {
          return result(Denied(NotOwner))
        }
        self.approval_current(prior, self.owner_access) catch {
          UnavailableAuthority => return result(Indeterminate)
          reason => return result(Denied(reason))
        }
        return result(Consume({ ..prior, state: Consumed, }))
      }
    }
  }
  match policy {
    Prohibited => result(Denied(InvalidScope))
    Automatic => result(Automatic)
    Notify => result(Notify)
    Approval => {
      if exception is Some(grant) {
        let allowed = self.honors(grant, scope) catch {
          UnavailableAuthority => return result(Indeterminate)
          reason => return result(Denied(reason))
        }
        if allowed {
          return result(Preauthorized(grant))
        }
      }
      result(
        Awaiting({
          scope,
          request,
          revision,
          inputs,
          requested: self.now,
          expires,
          state: Pending,
        }),
      )
    }
  }
}
