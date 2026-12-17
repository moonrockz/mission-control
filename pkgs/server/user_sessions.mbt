// The signed-in users of this run of the server (design SES-1). The package
// `accounts` owns the rules. This file adds the clock, the run of the server
// and the latest account records. `authority.mbt` uses them for each request.

///|
/// The one text for each session that does not give access.
const SIGNED_OUT : String = "You are signed out. Sign in again."

///|
priv struct SessionGate {
  /// This run of the server. The first sign-in makes it.
  mut run : @accounts.ServerRunId?
  mut live : @accounts.UserSessions
  /// The account records of the last read or save. Only this server writes the
  /// file, because it holds the lock of the instance.
  mut records : @accounts.Instance?
  /// True after a failed save. The file can then be the old one or the new one,
  /// so the next request reads it. A request that already runs continues.
  mut in_doubt : Bool
  /// Counts the saves, so that a read that started before a save has no effect.
  mut saves : Int32
  /// Reads the file. A test can make it wait.
  mut read : async (String) -> StoredSetup raise Refusal
  /// The owner of an instance that has no saved setup. The first save uses the
  /// same Account ID, so the sessions of the owner stay.
  mut first_owner : @app.AccountId?
}

///|
fn SessionGate::SessionGate() -> SessionGate {
  {
    run: None,
    live: @accounts.UserSessions(),
    records: None,
    in_doubt: false,
    saves: 0,
    read: read_stored_setup,
    first_owner: None,
  }
}

///|
/// Keep the records that a save wrote.
fn SessionGate::saved(
  self : SessionGate,
  instance : @accounts.Instance,
) -> Unit {
  self.records = Some(instance)
  self.in_doubt = false
  self.saves += 1
}

///|
/// A save failed, and nobody knows which file is there.
fn SessionGate::doubt(self : SessionGate) -> Unit {
  self.in_doubt = true
  self.saves += 1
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
/// The current account records. An older file, or no file, has none, and then
/// the instance belongs to its one owner. This function never changes a file.
async fn App::current_instance(self : App) -> @accounts.Instance raise Refusal {
  let gate = self.sessions
  for ;; {
    if gate.records is Some(instance) && !gate.in_doubt {
      return instance
    }
    let saves = gate.saves
    let stored = (gate.read)(self.folder.file("setup.json"))
    // After a save the text of this read can be too old.
    guard gate.saves == saves else { continue }
    let instance = match stored.owner {
      Recorded(state) => state.instance
      Assigned(owner) => personal_instance(owner)
      Unassigned => personal_instance(self.first_owner())
    }
    gate.records = Some(instance)
    gate.in_doubt = false
    return instance
  }
}

///|
/// The Account ID that the owner of a new instance gets in this run.
fn App::first_owner(self : App) -> @app.AccountId raise Refusal {
  if self.sessions.first_owner is Some(owner) {
    return owner
  }
  let owner = self.new_account_id()
  self.sessions.first_owner = Some(owner)
  owner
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
async fn App::session_account(
  self : App,
  client : @accounts.ClientId,
  session : @accounts.UserSessionId,
  by~ : @accounts.SessionUse,
) -> @app.AccountId raise Refusal {
  let instance = self.current_instance()
  guard self.sessions.run is Some(server) else { raise Refusal(SIGNED_OUT) }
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
