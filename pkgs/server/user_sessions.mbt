// The signed-in users of this run of the server (design SES-1). The package
// `accounts` owns the rules. This file adds the clock, the run of the server
// and the latest account records.
//
// No client can call these operations yet. The verified launch of task 2.1
// gives each client its identifier, and then a request can name its session.

///|
/// The one text for each session that does not give access.
const SIGNED_OUT : String = "You are signed out. Sign in again."

///|
priv struct SessionGate {
  /// This run of the server. The first sign-in makes it.
  mut run : @accounts.ServerRunId?
  mut live : @accounts.UserSessions
}

///|
fn SessionGate::SessionGate() -> SessionGate {
  { run: None, live: @accounts.UserSessions(), }
}

///|
fn App::server_run(self : App) -> @accounts.ServerRunId raise Refusal {
  if self.sessions.run is Some(run) {
    return run
  }
  let id = self.new_private_id()
  let run = @accounts.ServerRunId(id) catch {
    InvalidIdentifier(_) => raise Refusal("Cannot start a session.")
  }
  self.sessions.run = Some(run)
  run
}

///|
/// Keep the session of a client that just proved its user. What the earlier
/// user of the client left waiting ends.
fn App::admit(self : App, session : @accounts.UserSession) -> Unit {
  self.github_sign_ins.forget(session.client())
  let (live, ended) = self.sessions.live.open(session, now=(self.now)())
  self.sessions.live = live
  for client in ended {
    self.github_sign_ins.forget(client)
  }
}

///|
/// End each session that the latest records or the clock ended, together with
/// the approvals that its client waits for.
fn App::settle_sessions(self : App, instance : @accounts.Instance) -> Unit {
  let (live, ended) = self.sessions.live.settle(instance, now=(self.now)())
  self.sessions.live = live
  for client in ended {
    self.github_sign_ins.forget(client)
  }
}

///|
/// The Account that a request acts for. Ask again before each operation and
/// before each delayed effect. `by` says if a person caused it.
#warnings("-unused_value")
async fn App::session_account(
  self : App,
  client : @accounts.ClientId,
  session : @accounts.UserSessionId,
  by~ : @accounts.SessionUse,
) -> @app.AccountId {
  let stored = read_stored_setup(self.folder.file("setup.json"))
  guard stored.owner is Recorded({ instance, .. }) &&
    self.sessions.run is Some(server) else {
    raise Refusal(SIGNED_OUT)
  }
  self.settle_sessions(instance)
  let (live, account) = self.sessions.live.caller(
    instance,
    session,
    client~,
    server~,
    by~,
    now=(self.now)(),
  ) catch {
    SessionEnded => raise Refusal(SIGNED_OUT)
  }
  self.sessions.live = live
  account
}

///|
/// Sign out one client. The other clients of the same user stay signed in.
#warnings("-unused_value")
fn App::sign_out(self : App, client : @accounts.ClientId) -> Unit {
  self.sessions.live = self.sessions.live.sign_out(client)
  self.github_sign_ins.forget(client)
}
