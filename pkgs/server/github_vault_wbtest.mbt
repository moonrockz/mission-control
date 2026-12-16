///|
/// No host keyring is consulted by the normal test suite.
priv struct TestGitHubStore {
  values : Map[@device.StoreKey, @device.Credential]
  mut locked : Bool
  mut fail_save : Bool
  mut fail_remove : Bool
  mut reject : Bool
  mut wrong_user : Bool
  mut reads : Int32
  mut writes : Int32
}

///|
fn TestGitHubStore::TestGitHubStore() -> TestGitHubStore {
  {
    values: Map([]),
    locked: false,
    fail_save: false,
    fail_remove: false,
    reject: false,
    wrong_user: false,
    reads: 0,
    writes: 0,
  }
}

///|
impl @device.CredentialStore for TestGitHubStore with fn contains(self, key) {
  if self.locked {
    Err(Unavailable)
  } else {
    Ok(self.values.contains(key))
  }
}

///|
impl @device.CredentialStore for TestGitHubStore with fn read(self, key) {
  self.reads += 1
  if self.locked {
    Err(Unavailable)
  } else {
    Ok(self.values.get(key))
  }
}

///|
impl @device.CredentialStore for TestGitHubStore with fn save(self, key, token) {
  if self.locked {
    return Err(Unavailable)
  }
  self.writes += 1
  // A failure may be reported after the platform has already written.
  self.values[key] = token
  if self.fail_save {
    Err(Failed)
  } else {
    Ok(())
  }
}

///|
impl @device.CredentialStore for TestGitHubStore with fn remove(self, key) {
  if self.locked || self.fail_remove {
    return Err(Unavailable)
  }
  self.values.remove(key)
  Ok(())
}

///|
fn immediate_store(store : &@device.CredentialStore) -> GitHubStore {
  {
    contains: key => store.contains(key),
    read: key => store.read(key),
    save: (key, token) => store.save(key, token),
    remove: key => store.remove(key),
  }
}

///|
fn Case::store_site(
  self : Case,
  backend : TestGitHubStore,
  save? : async (@device.StoreKey, @device.Credential) -> Bool,
) -> Site raise {
  let store = immediate_store(backend)
  let vault = GitHubVault(
    store=match save {
      None => store
      Some(write) =>
        {
          ..store,
          save: (key, value) => {
            if (write(key, value) catch { _ => false }) {
              Ok(())
            } else {
              Err(Failed)
            }
          },
        }
    },
  )
  let site = self.github_site(
    GitHubAttempts(send=wire => {
      match wire {
        AuthenticatedUser(_) if backend.reject => (401, b"synthetic-error")
        AuthenticatedUser(token) if backend.wrong_user ||
          token == "synthetic-second" =>
          (200, b"{\"id\":22,\"login\":\"second\"}")
        AuthenticatedUser(_) => (200, b"{\"id\":11,\"login\":\"sam\"}")
        _ => fail("unexpected challenge")
      }
    }),
  )
  { ..site, app: { ..self.app, github_vault: vault, }, }
}

///|
fn verify_test_pat() -> Json {
  { "operation": "verify", "method": "pat", "token": "synthetic-first" }
}

///|
fn verify_saved() -> Json {
  { "operation": "verify", "method": "saved", "id": "11" }
}

///|
fn test_storage_choice(remember : Bool, existing : Bool) -> Json {
  let person : @app.Party = { kind: Individual, name: "Sam", identifier: None, }
  {
    "operation": "select",
    "person": ToJson::to_json(person),
    "existing": ToJson::to_json(existing),
    "remember": ToJson::to_json(remember),
  }
}

///|
async fn Site::store_review(
  self : Site,
  existing~ : Bool = false,
  verify~ : Json = verify_test_pat(),
) -> String {
  let handle = self.test_start()
  let ready = self.account_test_call(verify, handle~)
  assert_true(
    assert_private_github_reply(ready) is { "can_remember": true, .. },
  )
  let review = self.account_test_call(
    test_storage_choice(true, existing),
    handle~,
  )
  assert_true(
    assert_private_github_reply(review)
    is { "state": "review", "remember": true, .. },
  )
  handle
}

///|
async fn Site::store_confirm(self : Site, handle : String) -> Json {
  let reply = self.account_test_call(
    { "operation": "confirm", "this_is_me": true, "remember": true },
    handle~,
  )
  assert_true(reply.status is Success)
  assert_private_github_reply(reply)
}

///|
async fn Site::store_disconnect(self : Site) -> Json {
  let handle = self.test_start()
  let reply = self.account_test_call(
    { "operation": "disconnect", "id": "11" },
    handle~,
  )
  assert_true(reply.status is Success)
  assert_private_github_reply(
    self.account_test_call({ "operation": "confirm" }, handle~),
  )
}

///|
async test "A lost Back reply leaves only cancellation available to the retired handle" {
  with_case(async fn(case) {
    let site = case.store_site(TestGitHubStore())
    let handle = site.store_review()
    assert_true(
      site.account_test_call(@app.GitHubIntent::Reselect.body(), handle~).status
      is Success,
    )
    assert_true(
      site.account_test_call({ "operation": "status" }, handle~).status
      is Forbidden,
    )
    assert_true(
      site.account_test_call(test_storage_choice(true, false), handle~).status
      is Forbidden,
    )
    assert_true(
      site.account_test_call({ "operation": "confirm" }, handle~).status
      is Forbidden,
    )
    assert_true(
      site.account_test_call({ "operation": "cancel" }, handle~).status
      is NoContent,
    )
    assert_true(site.github.live.is_empty())
  })
}

///|
async test "Back invalidates an outstanding confirmation without renewing the proof" {
  with_case(async fn(case) {
    let backend = TestGitHubStore()
    let site = case.store_site(backend)
    let original = site.store_review()
    let first = site.github.live.values().to_array()[0]
    let back = @app.GitHubIntent::Reselect.body()
    let result = site.account_test_call(back, handle=original)
    let old = @app.GitHubReviewHandle::parse({
      "handle": Json::string(original),
    })
    let (next, selection) = old.reselect(assert_private_github_reply(result))
    let handle = next.header()
    assert_true(selection is Select({ identity: { id: "11", .. }, .. }))
    let second = site.github.live.values().to_array()[0]
    assert_eq(second.deadline, first.deadline)
    assert_true(site.account_test_call(back, handle~).status is BadInput)
    let confirm = @app.GitHubIntent::Confirm(existing=false, remember=false).body()
    assert_true(site.account_test_call(confirm, handle~).status is BadInput)
    let person : @app.Party = {
      kind: Individual,
      name: "Lee",
      identifier: None,
    }
    let change = @app.GitHubIntent::Select(
      person,
      existing=false,
      remember=false,
    ).body()
    assert_true(site.account_test_call(change, handle~).status is Success)
    assert_true(
      site.account_test_call(confirm, handle=original).status is Forbidden,
    )
    assert_true(site.account_test_call(confirm, handle~).status is Success)
    assert_true(site.account_test_call(confirm, handle~).status is Forbidden)
    let stored = read_stored_setup(case.app.folder.file("setup.json"))
    assert_eq(stored.data.account.unwrap().person, person)
    assert_true(stored.entries.is_empty())
    assert_eq(backend.writes, 0)
    let disconnect = site.test_start()
    assert_true(
      site.account_test_call(
        { "operation": "disconnect", "id": "11" },
        handle=disconnect,
      ).status
      is Success,
    )
    assert_true(
      site.account_test_call(back, handle=disconnect).status is BadInput,
    )
  })
}

///|
async test "Storage requires matching opt-in twice and never puts a token or key in setup or replies" {
  with_case(async fn(case) {
    let backend = TestGitHubStore()
    let site = case.store_site(backend)
    let handle = site.store_review()
    let missing = site.account_test_call({ "operation": "confirm" }, handle~)
    assert_true(missing.status is Refused)
    assert_eq(backend.writes, 0)
    let saved = site.store_confirm(handle)
    assert_true(
      saved
      is { "state": "saved", "storage": "saved", "cleanup_pending": false, .. },
    )
    let path = case.app.folder.file("setup.json")
    let text = @fs.read_file(path).text()
    let stored = decode_setup(text)
    assert_eq(stored.entries.length(), 1)
    let entry = stored.entries[0]
    let key = entry.key(case.app.folder, stored.account_id.unwrap())
    assert_true(entry.phase == Active)
    assert_true(backend.values.contains(key))
    assert_false(text.contains(key.name()))
    assert_false(text.contains("synthetic"))
    assert_false(saved.stringify().contains(entry.nonce))
    let again = case.store_site(backend)
    assert_true(again.app.cleanup_github_store())
    let review = again.store_review(existing=true, verify=verify_saved())
    assert_true(again.store_confirm(review) is { "storage": "saved", .. })
    assert_eq(backend.reads, 2)
    assert_eq(backend.values.length(), 1)
    assert_false(backend.values.contains(key))
    assert_eq(read_stored_setup(path).history.length(), 2)
    let other = again.store_review(existing=true, verify={
      "operation": "verify",
      "method": "pat",
      "token": "synthetic-second",
    })
    ignore(again.store_confirm(other))
    assert_eq(backend.values.length(), 2)
    assert_true(again.store_disconnect() is { "storage": "disconnected", .. })
    assert_eq(backend.values.length(), 1)
    let remaining = read_stored_setup(path)
    assert_eq(remaining.entries[0].subject.to_string(), "22")
    assert_eq(remaining.data.account.unwrap().identities[0].id, "22")
    let repeated = again.test_start()
    assert_true(
      again.account_test_call(
        { "operation": "disconnect", "id": "11" },
        handle=repeated,
      ).status
      is Refused,
    )
    assert_eq(backend.values.length(), 1)
  })
}

///|
async test "A locked store allows only temporary use and a changed choice cannot be confirmed" {
  with_case(async fn(case) {
    let backend = TestGitHubStore()
    backend.locked = true
    let site = case.store_site(backend)
    let handle = site.test_start()
    assert_true(
      assert_private_github_reply(
        site.account_test_call(verify_test_pat(), handle~),
      )
      is { "can_remember": false, .. },
    )
    assert_true(
      site.account_test_call(test_storage_choice(true, false), handle~).status
      is Unavailable,
    )
    assert_true(
      site.account_test_call(test_storage_choice(false, false), handle~).status
      is Success,
    )
    backend.locked = false
    assert_true(
      site.account_test_call(
        { "operation": "confirm", "remember": true },
        handle~,
      ).status
      is Refused,
    )
    let result = site.account_test_call({ "operation": "confirm" }, handle~)
    assert_true(
      assert_private_github_reply(result) is { "storage": "temporary", .. },
    )
    assert_eq(backend.writes, 0)
    let path = case.app.folder.file("setup.json")
    let linked = read_stored_setup(path)
    assert_true(linked.entries.is_empty())
    assert_false(@fs.read_file(path).text().contains("synthetic-first"))
    let account = linked.data.account.unwrap()
    assert_eq(account.identities[0].id, "11")
    // A new session must distinguish the durable link from a saved token.
    backend.reject = true
    let reopened = case.store_site(backend)
    let fresh = reopened.test_start()
    assert_true(
      reopened.account_test_call(verify_saved(), handle=fresh).status is Refused,
    )
    assert_eq(backend.reads, 0)
    assert_true(
      reopened.store_disconnect() is { "storage": "disconnected", .. },
    )
    let after = read_stored_setup(path)
    assert_eq(after.account_id, linked.account_id)
    assert_eq(after.data.account.unwrap().person, account.person)
    assert_true(after.data.account.unwrap().identities.is_empty())
    assert_eq(after.data.records, linked.data.records)
  })
}

///|
async test "Failed write stays unusable and cleanup remains retryable after restart" {
  with_case(async fn(case) {
    let backend = TestGitHubStore()
    backend.fail_save = true
    backend.fail_remove = true
    let site = case.store_site(backend)
    let result = site.store_confirm(site.store_review())
    assert_true(
      result
      is { "state": "saved", "storage": "failed", "cleanup_pending": true, .. },
    )
    let path = case.app.folder.file("setup.json")
    assert_true(read_stored_setup(path).entries[0].phase == Pending)
    assert_eq(backend.values.length(), 1)
    let restarted = case.store_site(backend)
    assert_false(restarted.app.cleanup_github_store())
    let handle = restarted.test_start()
    assert_true(
      restarted.account_test_call(verify_saved(), handle~).status is Refused,
    )
    assert_eq(backend.reads, 0)
    backend.fail_remove = false
    let retry = restarted.test_start()
    let report = restarted.account_test_call(
      { "operation": "retry_cleanup" },
      handle=retry,
    )
    assert_true(
      assert_private_github_reply(report)
      is { "saved_ids": [], "cleanup_pending": false, .. },
    )
    assert_eq(backend.values.length(), 0)
    assert_eq(read_stored_setup(path).history.length(), 1)
    assert_true(read_stored_setup(path).entries.is_empty())
    assert_eq(backend.writes, 1)
  })
}

///|
async test "Retired credentials survive failed removal only for deletion and never replace a relink" {
  with_case(async fn(case) {
    let backend = TestGitHubStore()
    let site = case.store_site(backend)
    ignore(site.store_confirm(site.store_review()))
    let old = backend.values.keys().to_array()[0]
    backend.fail_remove = true
    let result = site.store_disconnect()
    assert_true(
      result is { "storage": "disconnected", "cleanup_pending": true, .. },
    )
    let retry = site.test_start()
    assert_true(
      site.account_test_call(verify_saved(), handle=retry).status is Refused,
    )
    let next = site.store_confirm(site.store_review(existing=true))
    assert_true(next is { "storage": "saved", "cleanup_pending": true, .. })
    assert_eq(backend.values.length(), 2)
    backend.fail_remove = false
    let restarted = case.store_site(backend)
    assert_true(restarted.app.cleanup_github_store())
    assert_false(backend.values.contains(old))
    assert_eq(backend.values.length(), 1)
    let stored = read_stored_setup(case.app.folder.file("setup.json"))
    assert_eq(stored.entries.length(), 1)
    assert_eq(stored.entries[0].position, 3)
  })
}

///|
async test "Late save after disconnect and relink deletes its own generation only" {
  with_case(async fn(case) {
    let backend = TestGitHubStore()
    let entered : @aqueue.Queue[Unit] = @aqueue.Queue(kind=Unbounded)
    let release : @aqueue.Queue[Unit] = @aqueue.Queue(kind=Unbounded)
    let first = Ref(true)
    let site = case.store_site(backend, save=(key, token) => {
      if first.val {
        first.val = false
        entered.put(())
        release.get()
      }
      (backend as &@device.CredentialStore).save(key, token) is Ok(_)
    })
    let handle = site.store_review()
    let peer = {
      ..site,
      github: GitHubAttempts(send=site.github.transport.send),
    }
    @async.with_task_group(group => {
      let pending = group.spawn(() => site.store_confirm(handle))
      entered.get()
      let disconnect = peer.store_disconnect()
      assert_true(disconnect is { "cleanup_pending": true, .. })
      let relink = peer.store_confirm(peer.store_review(existing=true))
      assert_true(relink is { "storage": "saved", .. })
      let current = backend.values.keys().to_array()[0]
      release.put(())
      assert_true(pending.wait() is { "state": "superseded", .. })
      assert_true(backend.values.contains(current))
      assert_eq(backend.values.length(), 1)
    })
    let stored = read_stored_setup(case.app.folder.file("setup.json"))
    assert_eq(stored.entries.length(), 1)
    assert_true(stored.entries[0].phase == Active)
    assert_eq(stored.history.length(), 3)
  })
}

///|
async test "Saved verification checks the same subject again and refuses missing, revoked and changed users" {
  with_case(async fn(case) {
    let backend = TestGitHubStore()
    let site = case.store_site(backend)
    ignore(site.store_confirm(site.store_review()))
    let path = case.app.folder.file("setup.json")
    let before = @fs.read_file(path).text()
    let handle = site.store_review(existing=true, verify=verify_saved())
    backend.reject = true
    let refused = site.account_test_call(
      { "operation": "confirm", "remember": true, "this_is_me": true },
      handle~,
    )
    assert_true(refused.status is Refused)
    assert_false(@utf8.decode(refused.body).contains("synthetic"))
    backend.reject = false
    backend.wrong_user = true
    let wrong = site.test_start()
    assert_true(
      site.account_test_call(verify_saved(), handle=wrong).status is Refused,
    )
    backend.wrong_user = false
    backend.locked = true
    let locked = site.test_start()
    let report = site.account_test_call(
      { "operation": "storage" },
      handle=locked,
    )
    assert_true(
      assert_private_github_reply(report)
      is { "unavailable_ids": ["11"], "saved_ids": [], .. },
    )
    assert_true(
      site.account_test_call(verify_saved(), handle=locked).status is Refused,
    )
    backend.locked = false
    backend.values.clear()
    let gone = site.test_start()
    let report = site.account_test_call({ "operation": "storage" }, handle=gone)
    assert_true(
      assert_private_github_reply(report)
      is { "missing_ids": ["11"], "saved_ids": [], .. },
    )
    assert_true(
      site.account_test_call(verify_saved(), handle=gone).status is Refused,
    )
    assert_eq(@fs.read_file(path).text(), before)
    assert_eq(backend.writes, 1)
  })
}

///|
async test "Failure at each private file replacement preserves committed links and recovery work" {
  with_case(async fn(case) {
    let backend = TestGitHubStore()
    let normal = case.store_site(backend)
    let count = Ref(0)
    let reject_at = Ref(1)
    let app = {
      ..normal.app,
      replace_setup: async fn(path, text) nocancel {
        count.val += 1
        if count.val == reject_at.val {
          raise Refusal("synthetic-write-error")
        }
        write_private(path, text)
      },
    }
    let site = { ..normal, app, }
    let path = app.folder.file("setup.json")
    let failed = site.store_review()
    let reply = site.account_test_call(
      { "operation": "confirm", "remember": true },
      handle=failed,
    )
    assert_true(reply.status is Refused)
    assert_false(@fs.exists(path))
    assert_eq(backend.writes, 0)
    reject_at.val = count.val + 2
    let saved = site.store_confirm(site.store_review())
    assert_true(
      saved
      is { "state": "saved", "storage": "failed", "cleanup_pending": false, .. },
    )
    assert_true(read_stored_setup(path).entries.is_empty())
    assert_eq(backend.values.length(), 0)
    let second = site.store_confirm(site.store_review(existing=true))
    assert_true(second is { "storage": "saved", .. })
    let before = @fs.read_file(path).text()
    reject_at.val = count.val + 1
    let disconnect = site.test_start()
    ignore(
      site.account_test_call(
        { "operation": "disconnect", "id": "11" },
        handle=disconnect,
      ),
    )
    assert_true(
      site.account_test_call({ "operation": "confirm" }, handle=disconnect).status
      is Refused,
    )
    assert_eq(@fs.read_file(path).text(), before)
    assert_eq(backend.values.length(), 1)
    reject_at.val = count.val + 2
    let removed = site.store_disconnect()
    assert_true(
      removed is { "storage": "disconnected", "cleanup_pending": true, .. },
    )
    assert_eq(backend.values.length(), 0)
    assert_true(read_stored_setup(path).entries[0].phase == Retired)
    assert_true(normal.app.cleanup_github_store())
    assert_true(read_stored_setup(path).entries.is_empty())
    assert_eq(read_stored_setup(path).history.length(), 3)
  })
}

///|
async test "Private metadata rejects duplicate or stale generations and preserves prior v3 files" {
  with_case(async fn(case) {
    let backend = TestGitHubStore()
    let site = case.store_site(backend)
    ignore(site.store_confirm(site.store_review()))
    let path = case.app.folder.file("setup.json")
    let saved = read_stored_setup(path)
    let entry = saved.entries[0]
    let account = saved.account_id.unwrap()
    let key = entry.key(case.app.folder, account)
    let other = case.app.folder
      .base()
      .instance(@app.InstanceName("independent"))
    assert_true(key != entry.key(other, account))
    assert_true(key != entry.key(case.app.folder, case.app.new_account_id()))
    let file : SetupFile = @json.from_json(
      @json.parse(@fs.read_file(path).text()),
    )
    let current = entry.file()
    for
      entries in [
        [current, current],
        [{ ..current, subject: "12", }],
        [{ ..current, phase: "other", }],
        [{ ..current, position: 0, }],
        [{ ..current, nonce: "not-a-generation", }],
      ] {
      let text = ToJson::to_json({ ..file, github_store: Some(entries), }).stringify()
      assert_true((Some(decode_setup(text)) catch { _ => None }) is None)
    }
    guard ToJson::to_json(file) is Object(fields) else {
      fail("expected setup file")
    }
    fields.remove("github_store")
    assert_true(
      decode_setup(Json::object(fields).stringify()).entries.is_empty(),
    )
    let legacy = @app.SetupRequest::{
      action: Unlink(saved.data.account.unwrap().identities[0]),
      project: None,
      workspace: None,
    }
    assert_true(
      (Some(site.app.guided_setup(legacy)) catch { _ => None }) is None,
    )
    let report = site.app.guided_setup({
      ..legacy,
      action: Record({
        party: { kind: Individual, name: "Alex", identifier: None, },
        relation: None,
      }),
    })
    assert_false(ToJson::to_json(report).stringify().contains(entry.nonce))
    assert_true(read_stored_setup(path).entries.contains(entry))
    assert_true(backend.values.contains(key))
  })
}

///|
async test "Real startup discards unfinished writes on both sides of the keyring save" {
  with_case(async fn(case) {
    let backend = TestGitHubStore()
    let site = case.store_site(backend)
    ignore(site.store_confirm(site.store_review()))
    let saved = read_stored_setup(site.app.folder.file("setup.json"))
    let entry = { ..saved.entries[0], phase: GitHubStorePhase::Pending, }
    let account = saved.account_id.unwrap()
    with_place(async fn(place) {
      let entered : @aqueue.Queue[Unit] = @aqueue.Queue(kind=Unbounded)
      let release : @aqueue.Queue[Unit] = @aqueue.Queue(kind=Unbounded)
      let store = immediate_store(backend)
      let stalled = {
        ..store,
        remove: async fn(key) noraise {
          try {
            entered.put(())
            release.get()
            (store.remove)(key)
          } catch {
            _ => Err(Unavailable)
          }
        },
      }
      let host = {
        ..place,
        machine: { ..place.machine, github_store: Some(stalled), },
      }
      let options = host.options()
      let folder = options.folder
      host.serve(options, (_, _) => ())
      let path = folder.file("setup.json")
      let key = entry.key(folder, account)
      let app = { ..site.app, folder, }
      for written in [false, true] {
        app.write_stored_setup({ ..saved, entries: [entry], })
        if written {
          backend.values[key] = @device.Credential::parse("synthetic-pending")
        }
        host.serve(options, (running, _) => {
          entered.get()
          let offline = running.call(@app.guided_setup, {
            action: Status,
            project: None,
            workspace: None,
          })
          assert_eq(offline.data.account, saved.data.account)
          release.put(())
          @async.with_timeout(5000, () => {
            while !read_stored_setup(path).entries.is_empty() {
              @async.sleep(10)
            }
          })
          assert_false(backend.values.contains(key))
          let after = read_stored_setup(path)
          assert_true(after.entries.is_empty())
          assert_eq(after.data.account, saved.data.account)
        })
      }
      assert_eq(backend.values.length(), 1)
    })
  })
}

///|
#cfg(target="native")
async test "Opt-in platform check uses only a synthetic entry owned by this temporary instance" {
  guard @env.get_env_var("MISSION_CONTROL_TEST_GITHUB_STORE") == Some("1") else {
    return
  }
  with_case(async fn(case) {
    let provider = TestGitHubStore()
    let site = case.store_site(provider)
    let store = @credentials.PlatformStore::{ } as &@device.CredentialStore
    let real = {
      ..site,
      app: {
        ..site.app,
        github_vault: GitHubVault(
          store=match @env.get_env_var("MISSION_CONTROL_TEST_CLI") {
            Some(program) => GitHubStore::worker(program, site.app.folder)
            None => immediate_store(store)
          },
        ),
      },
    }
    let saved = real.store_confirm(real.store_review())
    let setup = read_stored_setup(real.app.folder.file("setup.json"))
    guard setup.entries.iter().find_first(_ => true) is Some(entry) else {
      fail("no platform entry")
    }
    let key = entry.key(real.app.folder, setup.account_id.unwrap())
    defer ignore(store.remove(key))
    assert_true(saved is { "storage": "saved", .. })
    assert_true(store.contains(key) is Ok(true))
    let review = real.store_review(existing=true, verify=verify_saved())
    assert_true(real.store_confirm(review) is { "storage": "saved", .. })
    let updated = read_stored_setup(real.app.folder.file("setup.json"))
    let next = updated.entries[0].key(
      real.app.folder,
      updated.account_id.unwrap(),
    )
    defer ignore(store.remove(next))
    assert_true(store.contains(key) is Ok(false))
    assert_true(store.contains(next) is Ok(true))
    assert_true(real.store_disconnect() is { "cleanup_pending": false, .. })
    assert_true(store.contains(next) is Ok(false))
  })
}

///|
test "GitHub store keys follow platform folder identity and keep instances separate" {
  let account = @app.AccountId("a".repeat(64))
  let entry : GitHubEntry = {
    subject: @app.GitHubUserId("11"),
    nonce: "b".repeat(64),
    position: 1,
    origin: Pat,
    phase: Active,
  }
  let key = fn(
    platform : @core.Platform,
    home : String,
    instance : String,
  ) -> @device.StoreKey raise {
    let base = @core.BaseFolder::of_env(platform, {
      "MISSION_CONTROL_HOME": home,
    })
    entry.key(base.instance(@app.InstanceName(instance)), account)
  }
  assert_true(
    key(Windows, "C:\\Data", "dev") == key(Windows, "c:\\data", "dev"),
  )
  assert_true(
    key(Windows, "C:\\Data", "dev") != key(Windows, "C:\\Data", "other"),
  )
  assert_true(key(Linux, "/Data", "dev") != key(Linux, "/data", "dev"))
  assert_true(key(MacOs, "/Data", "dev") != key(MacOs, "/data", "dev"))
}

///|
async test "Device approval saves only the access token and switching to temporary removes it" {
  with_case(async fn(case) {
    let backend = TestGitHubStore()
    let clock = Ref(0L)
    let original = case.store_site(backend)
    let attempts = GitHubAttempts(now=() => clock.val, send=wire => {
      match wire {
        Challenge => (200, example_challenge)
        Exchange(_) => (200, example_approval)
        ReadList(_, _, _) => fail("unexpected list request")
        AuthenticatedUser(token) => {
          assert_true(token == "synthetic-approved")
          (200, b"{\"id\":11,\"login\":\"sam\"}")
        }
      }
    })
    let site = { ..original, github: attempts, }
    let handle = site.test_start()
    let pending = site.account_test_call(
      { "operation": "verify", "method": "device" },
      handle~,
    )
    assert_true(
      assert_private_github_reply(pending) is { "state": "pending", .. },
    )
    clock.val = 5000L
    let verified = site.account_test_call({ "operation": "poll" }, handle~)
    assert_true(
      assert_private_github_reply(verified) is { "can_remember": true, .. },
    )
    assert_true(
      site.account_test_call(test_storage_choice(true, false), handle~).status
      is Success,
    )
    assert_true(site.store_confirm(handle) is { "storage": "saved", .. })
    assert_eq(backend.values.length(), 1)
    assert_true(
      backend.values.values().to_array()[0].expose() == "synthetic-approved",
    )
    let handle = site.test_start()
    assert_true(
      site.account_test_call(verify_saved(), handle~).status is Success,
    )
    assert_true(
      site.account_test_call(test_storage_choice(false, true), handle~).status
      is Success,
    )
    let reply = site.account_test_call(
      { "operation": "confirm", "this_is_me": true },
      handle~,
    )
    assert_true(
      assert_private_github_reply(reply) is { "storage": "temporary", .. },
    )
    assert_eq(backend.values.length(), 0)
    let stored = read_stored_setup(site.app.folder.file("setup.json"))
    assert_true(stored.entries.is_empty())
    assert_eq(stored.history.length(), 2)
  })
}

///|
async test "A delayed credential save returns the latest Account including a concurrent second link" {
  with_case(async fn(case) {
    let backend = TestGitHubStore()
    let entered : @aqueue.Queue[Unit] = @aqueue.Queue(kind=Unbounded)
    let release : @aqueue.Queue[Unit] = @aqueue.Queue(kind=Unbounded)
    let site = case.store_site(backend, save=(key, token) => {
      if token.expose() == "synthetic-first" {
        entered.put(())
        release.get()
      }
      (backend as &@device.CredentialStore).save(key, token) is Ok(_)
    })
    let handle = site.store_review()
    let peer = {
      ..site,
      github: GitHubAttempts(send=site.github.transport.send),
    }
    @async.with_task_group(group => {
      let pending = group.spawn(() => site.store_confirm(handle))
      entered.get()
      let second = peer.store_review(existing=true, verify={
        "operation": "verify",
        "method": "pat",
        "token": "synthetic-second",
      })
      ignore(peer.store_confirm(second))
      release.put(())
      let result = pending.wait()
      guard result is { "account": account, "storage": "saved", .. } else {
        fail("no committed Account")
      }
      let latest = read_stored_setup(site.app.folder.file("setup.json"))
      assert_eq(account, ToJson::to_json(latest.data.account))
      assert_eq(latest.entries.length(), 2)
      assert_eq(backend.values.length(), 2)
    })
  })
}

///|
test "The keyring worker admits only application generation keys and never mutates its availability probe" {
  let backend = TestGitHubStore()
  for
    frame in [
      "moon-lander.device.mission-control.probe save synthetic",
      "moon-lander.device.mission-control.probe read",
      "moon-lander.device.another." + "a".repeat(64) + " save synthetic",
      "moon-lander.device.mission-control." + "a".repeat(63) + " save synthetic",
      "moon-lander.device.mission-control." +
      "b".repeat(64) +
      " save " +
      "a".repeat(2561),
    ] {
    assert_eq(platform_store_reply(frame, backend), "failed")
  }
  assert_eq(backend.reads, 0)
  assert_eq(backend.writes, 0)
}

///|
async test "Disconnect while the keyring is reading prevents a late token reaching GitHub" {
  with_case(async fn(case) {
    let backend = TestGitHubStore()
    let peer = case.store_site(backend)
    ignore(peer.store_confirm(peer.store_review()))
    let entered : @aqueue.Queue[Unit] = @aqueue.Queue(kind=Unbounded)
    let release : @aqueue.Queue[Unit] = @aqueue.Queue(kind=Unbounded)
    let store = immediate_store(backend)
    let delayed = {
      ..store,
      read: async fn(key) noraise {
        let result = (store.read)(key)
        try {
          entered.put(())
          release.get()
          result
        } catch {
          _ => Err(Unavailable)
        }
      },
    }
    let calls = Ref(0)
    let client = {
      ..peer,
      app: { ..peer.app, github_vault: GitHubVault(store=delayed), },
      github: GitHubAttempts(send=_ => {
        calls.val += 1
        (401, b"")
      }),
    }
    let handle = client.test_start()
    @async.with_task_group(group => {
      let pending = group.spawn(() => {
        client.account_test_call(verify_saved(), handle~)
      })
      entered.get()
      ignore(peer.store_disconnect())
      release.put(())
      assert_true(pending.wait().status is Refused)
    })
    assert_eq(calls.val, 0)
    assert_eq(backend.values.length(), 0)
  })
}

///|
async test "A storage report cannot show an old generation after disconnect during the availability probe" {
  with_case(async fn(case) {
    let backend = TestGitHubStore()
    let peer = case.store_site(backend)
    ignore(peer.store_confirm(peer.store_review()))
    let entered : @aqueue.Queue[Unit] = @aqueue.Queue(kind=Unbounded)
    let release : @aqueue.Queue[Unit] = @aqueue.Queue(kind=Unbounded)
    let store = immediate_store(backend)
    let delayed = {
      ..store,
      contains: async fn(key) noraise {
        if key.name().has_suffix(".probe") {
          try {
            entered.put(())
            release.get()
          } catch {
            _ => return Err(Unavailable)
          }
        }
        (store.contains)(key)
      },
    }
    let app = { ..peer.app, github_vault: GitHubVault(store=delayed), }
    @async.with_task_group(group => {
      let pending = group.spawn(() => app.github_storage_report())
      entered.get()
      ignore(peer.store_disconnect())
      release.put(())
      assert_true(pending.wait().status is Unavailable)
    })
  })
}

///|
#cfg(target="native")
async test "A surviving worker holds the instance lock until restart cleanup can safely remove its write" {
  guard @env.get_env_var("MISSION_CONTROL_TEST_GITHUB_STORE") == Some("1") &&
    @env.get_env_var("MISSION_CONTROL_TEST_CLI") is Some(program) else {
    return
  }
  with_case(async fn(case) {
    let fixture = case.store_site(TestGitHubStore())
    ignore(fixture.store_confirm(fixture.store_review()))
    let folder = case.app.folder
    let path = folder.file("setup.json")
    let setup = read_stored_setup(path)
    let entry = { ..setup.entries[0], phase: GitHubStorePhase::Pending, }
    let key = entry.key(folder, setup.account_id.unwrap())
    case.app.write_stored_setup({ ..setup, entries: [entry], })
    let platform = @credentials.PlatformStore::{ } as &@device.CredentialStore
    defer ignore(platform.remove(key))
    let restarted = {
      ..case.app,
      github_vault: GitHubVault(store=GitHubStore::worker(program, folder)),
    }
    @async.with_timeout(12000, () => {
      @async.with_task_group(group => {
        let (input, writer) = @process.write_to_process()
        defer writer.close()
        let (reader, output) = @process.read_from_process()
        defer reader.close()
        let child = @process.spawn(
          group,
          program,
          ["__github-store"],
          stdin=input,
          stdout=output,
          extra_env={ "MISSION_CONTROL_PRIVATE_STORE_PIPE": folder.path() },
          no_console_window=true,
          cancel_handler=@process.hard_cancel(),
        )
        assert_true(reader.read_exactly(1) == b"+")
        writer.write(@utf8.encode(key.name() + " save synthetic-paused"))
        // Withhold EOF so the old worker has the request but cannot save yet.
        let lock = @fs.open(folder.file("github-store.lock"), mode=ReadWrite)
        defer lock.close()
        assert_false(lock.try_lock(Exclusive))
        assert_true(platform.contains(key) is Ok(false))
        let cleanup = group.spawn(() => restarted.cleanup_github_store())
        writer.close()
        assert_true(read_store_frame(reader) == "done")
        assert_eq(child.wait(), 0)
        assert_true(cleanup.wait())
      })
    })
    assert_true(platform.contains(key) is Ok(false))
    assert_true(read_stored_setup(path).entries.is_empty())
  })
}
