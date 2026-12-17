// The clients that can act for the Account of this instance (design SES-1), and
// which Account that is. A restart forgets everything here. `authority.mbt` uses
// it for each request.

///|
/// The one text for each session that does not give access.
const SIGNED_OUT : String = "You are signed out. Open Mission Control again."

///|
priv struct SessionGate {
  /// The views that opened a trusted link and did not sign out.
  clients : Set[@core.ClientId]
  /// The Account of the last read or save. Only this server writes the file,
  /// because it holds the lock of the instance.
  mut owner : @app.AccountId?
  /// True after a failed save. The file can then be the old one or the new one,
  /// so the next request reads it. A request that already runs continues.
  mut in_doubt : Bool
  /// Counts the saves, so that a read that started before a save has no effect.
  mut saves : Int32
  /// Reads the file. A test can make it wait.
  mut read : async (String) -> StoredSetup raise Refusal
  /// The owner of an instance that has no Account ID in its file. The first save
  /// uses the same one.
  mut first_owner : @app.AccountId?
}

///|
fn SessionGate::SessionGate() -> SessionGate {
  {
    clients: Set([]),
    owner: None,
    in_doubt: false,
    saves: 0,
    read: read_stored_setup,
    first_owner: None,
  }
}

///|
/// Keep the Account that a save wrote.
fn SessionGate::saved(self : SessionGate, owner : @app.AccountId) -> Unit {
  self.owner = Some(owner)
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
/// The Account of this instance. Without a readable setup file there is none,
/// and then nobody can work. This function never changes a file.
async fn App::current_owner(self : App) -> @app.AccountId raise Refusal {
  let gate = self.sessions
  for ;; {
    if gate.owner is Some(owner) && !gate.in_doubt {
      return owner
    }
    let saves = gate.saves
    let stored = (gate.read)(self.folder.file("setup.json"))
    // After a save the text of this read can be too old.
    guard gate.saves == saves else { continue }
    let owner = match stored.account_id {
      Some(id) => id
      None => self.first_owner()
    }
    gate.owner = Some(owner)
    gate.in_doubt = false
    return owner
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
/// Sign out one client. The other clients of the same user continue.
fn App::sign_out(self : App, client : @core.ClientId) -> Unit {
  self.sessions.clients.remove(client)
}
