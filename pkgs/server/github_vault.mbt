///|
/// Storage is instance-local. A host without a store supports temporary use.
/// A generation being written must be excluded from concurrent cleanup.
priv struct GitHubVault {
  store : GitHubStore?
  writing : Map[@device.StoreKey, Bool]
}

///|
fn GitHubVault::GitHubVault(store? : GitHubStore) -> GitHubVault {
  { store, writing: Map([]), }
}

///|
/// A presence probe never creates a secret. A successful probe does not
/// guarantee a later write, so confirmation reports both outcomes.
async fn GitHubVault::available(self : GitHubVault) -> Bool noraise {
  guard self.store is Some(store) else { return false }
  let probe = @device.StoreKey::parse(
    application="mission-control",
    entry="probe",
  ) catch {
    _ => return false
  }
  (store.contains)(probe) is Ok(_)
}

///|
async fn App::read_github_credential(
  self : App,
  account : @app.AccountId,
  entry : GitHubEntry,
) -> @device.Credential {
  let setup = read_stored_setup(self.folder.file("setup.json"))
  guard entry.phase == Active &&
    setup.account_id() == Some(account) &&
    setup.entries.contains(entry) &&
    self.github_vault.store is Some(store) &&
    (store.read)(entry.key(self.folder, account)) is Ok(Some(token)) else {
    raise Refusal("Verify the GitHub user again.")
  }
  // A worker may have been waiting for the keyring while another client
  // disconnected the identity. Do not use a token returned after retirement.
  let latest = read_stored_setup(self.folder.file("setup.json"))
  guard latest.account_id() == Some(account) && latest.entries.contains(entry) else {
    raise Refusal("Verify the GitHub user again.")
  }
  token
}

///|
/// An interrupted save is never promoted at startup, even if its key exists.
/// Skip live writers: deleting a key before a late write can orphan a secret.
/// Deletion is idempotent, including after a failed metadata replacement.
async fn App::cleanup_github_store(self : App) -> Bool noraise {
  self.remove_github_entries() catch {
    _ => false
  }
}

///|
async fn App::github_cleanup_candidates(
  self : App,
) -> (@app.AccountId, Array[GitHubEntry], Bool)? {
  self.config_write_lock.acquire()
  defer self.config_write_lock.release()
  let snapshot = read_stored_setup(self.folder.file("setup.json"))
  guard snapshot.account_id() is Some(account) else { return None }
  let candidates : Array[GitHubEntry] = []
  let mut complete = true
  for entry in snapshot.entries {
    if entry.phase == Active {
      continue
    }
    let key = entry.key(self.folder, account)
    if self.github_vault.writing.contains(key) {
      if entry.phase == Retired {
        complete = false
      }
      continue
    }
    candidates.push(entry)
  }
  Some((account, candidates, complete))
}

///|
async fn App::remove_github_entries(self : App) -> Bool {
  guard self.github_cleanup_candidates() is Some((account, candidates, ready)) else {
    return true
  }
  let path = self.folder.file("setup.json")
  let removed : Array[GitHubEntry] = []
  let mut complete = ready
  for entry in candidates {
    if self.github_vault.store is Some(store) &&
      (store.remove)(entry.key(self.folder, account)) is Ok(_) {
      removed.push(entry)
    } else {
      complete = false
    }
  }
  if removed.is_empty() {
    return complete
  }
  self.config_write_lock.acquire()
  defer self.config_write_lock.release()
  let latest = read_stored_setup(path)
  guard latest.account_id() == Some(account) else { return false }
  let entries = latest.entries.filter(e => !removed.contains(e))
  if entries.length() != latest.entries.length() {
    self.write_stored_setup({ ..latest, entries, })
  }
  complete
}

///|
/// Verify the exact generation again under the lock. An intervening unlink
/// or replacement has already retired it. Its writer will retry deletion.
async fn App::activate_github_entry(
  self : App,
  account : @app.AccountId,
  entry : GitHubEntry,
) -> Bool {
  self.config_write_lock.acquire()
  defer self.config_write_lock.release()
  let current = read_stored_setup(self.folder.file("setup.json"))
  guard current.account_id() == Some(account) &&
    entry.phase == Pending &&
    current.entries.contains(entry) else {
    return false
  }
  let entries = current.entries.map(e => {
    if e == entry {
      { ..e, phase: Active, }
    } else {
      e
    }
  })
  self.write_stored_setup({ ..current, entries, })
  true
}

///|
/// Register under the setup lock, before the pending entry becomes visible.
/// Only the operation that created this generation may activate it.
async fn App::finish_github_save(
  self : App,
  account : @app.AccountId,
  entry : GitHubEntry,
  key : @device.StoreKey,
  credential : @device.Credential,
) -> Bool noraise {
  defer self.github_vault.writing.remove(key)
  guard self.github_vault.store is Some(store) &&
    (store.save)(key, credential) is Ok(_) else {
    return false
  }
  self.activate_github_entry(account, entry) catch {
    _ => false
  }
}

///|
/// An in-progress save is not a failed cleanup. A retired generation,
/// including one awaiting a late writer, still requires deletion.
fn App::github_cleanup_pending(self : App, setup : StoredSetup) -> Bool {
  guard setup.account_id() is Some(id) else { return false }
  for entry in setup.entries {
    match entry.phase {
      Active => continue
      Retired => return true
      Pending => {
        let key = entry.key(self.folder, id) catch { _ => return true }
        if !self.github_vault.writing.contains(key) {
          return true
        }
      }
    }
  }
  false
}

///|
/// Report only public subjects, never keys, nonces or credential values.
async fn App::github_storage_report(self : App) -> Reply {
  let stored = read_stored_setup(self.folder.file("setup.json"))
  let saved : Array[String] = []
  let missing : Array[String] = []
  let unavailable : Array[String] = []
  if stored.account_id() is Some(account) {
    for entry in stored.entries {
      if entry.phase != Active {
        continue
      }
      let id = entry.subject.to_string()
      guard self.github_vault.store is Some(store) else {
        unavailable.push(id)
        continue
      }
      match (store.contains)(entry.key(self.folder, account)) {
        Ok(true) => saved.push(id)
        Ok(false) => missing.push(id)
        Err(_) => unavailable.push(id)
      }
    }
  }
  let available = self.github_vault.available()
  let latest = read_stored_setup(self.folder.file("setup.json"))
  guard latest.account_id() == stored.account_id() &&
    latest.entries == stored.entries &&
    latest.history.length() == stored.history.length() else {
    return Reply(Unavailable)
  }
  Reply::json(Success, {
    "storage_available": ToJson::to_json(available),
    "saved_ids": ToJson::to_json(saved),
    "missing_ids": ToJson::to_json(missing),
    "unavailable_ids": ToJson::to_json(unavailable),
    "cleanup_pending": ToJson::to_json(self.github_cleanup_pending(stored)),
  })
}
