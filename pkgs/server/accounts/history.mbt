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
/// One saved change. A refused request changes nothing and has no event.
#derive(Eq, Debug)
pub(all) struct InstanceEvent {
  at : @app.UnixMillis
  actor : @app.AccountId
  action : InstanceAction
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
) -> Instance {
  {
    ..self,
    history: ReadOnlyArray::from_array([..self.history, { at, actor, action, }]),
  }
}

///|
/// True when the events name only what is there, and when each Account after
/// the one of the owner has exactly one origin.
fn history_agrees(
  owner : @app.AccountId,
  accounts : Map[@app.AccountId, IndividualVersion?],
  invitations : Map[InvitationId, Invitation],
  history : ReadOnlyArray[InstanceEvent],
) -> Bool {
  let origins : Map[@app.AccountId, InvitationId?] = Map([])
  for event in history {
    guard accounts.contains(event.actor) else { return false }
    match event.action {
      Registered => {
        guard !origins.contains(event.actor) else { return false }
        origins[event.actor] = None
      }
      InvitationAccepted(id) => {
        guard !origins.contains(event.actor) &&
          invitations.get(id) is Some({ state: Accepted(account), .. }) &&
          account == event.actor else {
          return false
        }
        origins[event.actor] = Some(id)
      }
      InvitationIssued(id) => {
        guard invitations.contains(id) else { return false }
      }
      InvitationWithdrawn(id) => {
        guard invitations.get(id) is Some({ state: Withdrawn, .. }) else {
          return false
        }
      }
      RegistrationChanged | AccessChanged | MethodChanged(_) => ()
    }
  }
  !origins.contains(owner) && origins.length() + 1 == accounts.length()
}
