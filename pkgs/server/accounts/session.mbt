// The binding of a signed-in user to one instance, Account and client (design
// SES-1). The session that admits a browser to the server is a different thing:
// it identifies a view, and it does not identify a user.
//
// The records here say whether a session still agrees with the instance. They
// have no clock. `user_sessions.mbt` adds the idle and absolute limits.

///|
/// Raised when a verified method cannot sign in. All causes are equal, so that
/// a reply does not show which logins or subjects exist.
#derive(Eq, Debug)
pub(all) suberror SignInError {
  SignInRefused
}

///|
/// Raised when a session no longer gives access. The user must sign in again.
#derive(Eq, Debug)
pub(all) suberror SessionError {
  SessionEnded
}

///|
/// A sign-in that waits for its proof. It keeps the records from its start,
/// because the server does not know the GitHub subject before the approval.
struct SignInAttempt {
  client : ClientId
  started : Instance
}

///|
pub impl @debug.Debug for SignInAttempt with fn to_repr(_) {
  @debug.Repr::literal("<sign-in attempt>")
}

///|
#derive(Eq, Debug)
priv enum SessionMethod {
  Launch
  Proven(MethodKey, MethodGeneration)
}

///|
/// One signed-in user on one client. The server keeps it in memory only.
#derive(Eq, Debug)
struct UserSession {
  id : UserSessionId
  instance : InstanceId
  account : @app.AccountId
  client : ClientId
  server : ServerRunId
  policy : PolicyRevision
  how : SessionMethod
}

///|
/// The reference that the server uses to find and end the session.
pub fn UserSession::id(self : UserSession) -> UserSessionId {
  self.id
}

///|
/// The client that the user signed in on.
pub fn UserSession::client(self : UserSession) -> ClientId {
  self.client
}

///|
/// Start an explicit sign-in. The reply to the client is the same for each
/// login, because this step reads no Account.
pub fn Instance::begin_sign_in(
  self : Instance,
  client : ClientId,
) -> SignInAttempt {
  { client, started: self, }
}

///|
/// Give a session to the Account of a method that the server just verified.
///
/// The method must have been enabled without a change since the attempt
/// started. A method that was disabled and enabled again needs a new attempt.
pub fn Instance::sign_in(
  self : Instance,
  attempt : SignInAttempt,
  proven : MethodKey,
  id : UserSessionId,
  server~ : ServerRunId,
) -> UserSession raise SignInError {
  let record = self.method_record(proven)
  guard attempt.started.id == self.id &&
    attempt.started.policy == self.policy &&
    attempt.started.method_record(proven).generation == record.generation &&
    record.binding is SignIn(account) &&
    self.access.permits(proven) else {
    raise SignInRefused
  }
  {
    id,
    instance: self.id,
    account,
    client: attempt.client,
    server,
    policy: self.policy,
    how: Proven(proven, record.generation),
  }
}

///|
/// Give the owner a session after a trusted local launch. Only a personal
/// instance that does not require sign-in has this way in.
pub fn Instance::open_launch(
  self : Instance,
  client : ClientId,
  id : UserSessionId,
  server~ : ServerRunId,
) -> UserSession raise SignInError {
  guard self.access is PersonalLaunch else { raise SignInRefused }
  {
    id,
    instance: self.id,
    account: self.owner,
    client,
    server,
    policy: self.policy,
    how: Launch,
  }
}

///|
/// The Account of a program that has the secret of the server. The secret
/// shows that the operator started the program, and it names no user. So it
/// counts only where a trusted local launch is enough.
pub fn Instance::launch_account(
  self : Instance,
) -> @app.AccountId raise SessionError {
  guard self.access is PersonalLaunch else { raise SessionEnded }
  self.owner
}

///|
/// The Account that a request acts for. Read it again from the latest records
/// before each operation and before each delayed effect.
pub fn Instance::caller(
  self : Instance,
  session : UserSession,
  client~ : ClientId,
  server~ : ServerRunId,
) -> @app.AccountId raise SessionError {
  guard session.instance == self.id &&
    session.policy == self.policy &&
    session.client == client &&
    session.server == server &&
    self.accounts.contains(session.account) else {
    raise SessionEnded
  }
  let current = match session.how {
    Launch => self.access is PersonalLaunch && session.account == self.owner
    Proven(key, generation) => {
      let record = self.method_record(key)
      record.generation == generation &&
      record.binding is SignIn(account) &&
      account == session.account
    }
  }
  guard current else { raise SessionEnded }
  session.account
}
