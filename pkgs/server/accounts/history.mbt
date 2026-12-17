// The evidence of each saved change of an instance (design ACC-1). A
// transition writes its event in the same value as the change, so neither of
// them is there without the other. An event names no login, password,
// invitation value, session or reply of a provider.

///|
#derive(Eq, Debug)
pub(all) enum InstanceAction {
  /// The actor got this Account without an invitation.
  Registered
  InvitationIssued(InvitationId)
  InvitationWithdrawn(InvitationId)
  /// The actor got this Account with the invitation.
  InvitationAccepted(InvitationId)
  RegistrationChanged
  AccessChanged
  /// The actor changed a method of their own Account.
  MethodChanged(MethodChange)
}

///|
/// What became of the action.
#derive(Eq, Debug)
pub(all) enum ActionResult {
  Saved
  /// Nothing changed. Only a change of a method keeps its refusal, because the
  /// person must find out why an earlier way in is still there.
  Refused
}

///|
/// One action of a user on the records.
#derive(Eq, Debug)
pub(all) struct InstanceEvent {
  at : @app.UnixMillis
  actor : @app.AccountId
  action : InstanceAction
  result : ActionResult
}

///|
/// Each saved change in its order. Only an administrator and the Account of
/// the actor can read an event.
pub fn Instance::history(self : Instance) -> ReadOnlyArray[InstanceEvent] {
  self.history
}

///|
fn Instance::record(
  self : Instance,
  actor : @app.AccountId,
  action : InstanceAction,
  at : @app.UnixMillis,
  result~ : ActionResult = Saved,
) -> Instance {
  let event : InstanceEvent = { at, actor, action, result, }
  { ..self, history: ReadOnlyArray::from_array([..self.history, event]), }
}

///|
/// Keep the evidence that the latest records refused a reviewed change of a
/// method. A repeated refusal adds nothing, so a user cannot fill the file.
pub fn Instance::refuse_method(
  self : Instance,
  account : @app.AccountId,
  change : MethodChange,
  now~ : @app.UnixMillis,
) -> Instance raise ChangeError {
  guard self.accounts.contains(account) else { raise UnknownAccount }
  let action = MethodChanged(change)
  let last = self.history.rev_iter().find_first(e => e.actor == account)
  if last is Some({ action: done, result: Refused, .. }) && done == action {
    return self
  }
  self.record(account, action, now, result=Refused)
}

///|
/// True when the events and the records tell the same story. Each invitation
/// has the one event of its issue and the one event of its end. Each Account
/// after the one of the owner has exactly one origin, and it has the Individual
/// of that origin.
fn history_agrees(
  owner : @app.AccountId,
  accounts : Map[@app.AccountId, IndividualVersion?],
  invitations : Map[InvitationId, Invitation],
  history : ReadOnlyArray[InstanceEvent],
) -> Bool {
  let origins : Map[@app.AccountId, InvitationId?] = Map([])
  let issued : Set[InvitationId] = Set([])
  let ended : Set[InvitationId] = Set([])
  for event in history {
    guard accounts.contains(event.actor) &&
      (event.result is Saved || event.action is MethodChanged(_)) else {
      return false
    }
    match event.action {
      Registered => {
        guard !origins.contains(event.actor) else { return false }
        origins[event.actor] = None
      }
      InvitationAccepted(id) => {
        guard !origins.contains(event.actor) &&
          issued.contains(id) &&
          invitations.get(id) is Some({ state: Accepted(account), .. }) &&
          account == event.actor else {
          return false
        }
        origins[event.actor] = Some(id)
        ended.insert(id)
      }
      InvitationIssued(id) => {
        guard !issued.contains(id) &&
          invitations.get(id) is Some({ issuer, .. }) &&
          issuer == event.actor else {
          return false
        }
        issued.insert(id)
      }
      InvitationWithdrawn(id) => {
        guard issued.contains(id) &&
          !ended.contains(id) &&
          invitations.get(id) is Some({ state: Withdrawn, .. }) else {
          return false
        }
        ended.insert(id)
      }
      RegistrationChanged | AccessChanged | MethodChanged(_) => ()
    }
  }
  !origins.contains(owner) &&
  invitations
  .iter()
  .all(entry => {
    issued.contains(entry.0) &&
    ended.contains(entry.0) == (entry.1.state is (Accepted(_) | Withdrawn))
  }) &&
  accounts
  .iter()
  .all(entry => {
    match origins.get(entry.0) {
      None => entry.0 == owner
      Some(None) => entry.1 is None
      Some(Some(id)) =>
        invitations.get(id).map(i => i.offer.individual) == Some(entry.1)
    }
  })
}
