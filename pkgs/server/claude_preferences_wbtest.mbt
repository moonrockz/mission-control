///|
/// These fixtures replace the entire environment. Give the independently
/// detected WSL kernel a synthetic distribution, never the user's name.
async fn claude_fixture_host(
  env : @core.HostEnv,
  root : String,
) -> @core.HostEnv {
  // Keep trusted discovery inside the disposable fixture even when the
  // platform supplies a default system folder for an empty environment.
  let dir = @core.FolderPath(root, env.platform)
  let env = {
    ..env,
    system_config_dir: Some(dir.child("fixture-system")),
    user_config_dir: Some(
      env.user_config_dir.unwrap_or(dir.child("fixture-user")),
    ),
  }
  guard assist_host(env) is Some(Wsl) else { return env }
  return {
    ..env,
    env_vars: ReadOnlyArray::from_array(
      [..env.env_vars, ("WSL_DISTRO_NAME", "fixture-provider")],
    ),
  }
}

///|
async fn App::with_claude_fixture_host(self : App) -> App {
  { ..self, host_env: claude_fixture_host(self.host_env, self.folder.path()), }
}

///|
async fn App::claude_preference_refusal(
  self : App,
  action : @app.ClaudePreferenceAction,
) -> String {
  ignore(self.claude_preferences(action)) catch {
    Refusal(message) => return message
  }
  fail("Expected a preference refusal")
}

///|
async test "Claude preferences stay unset during checks and never send or store credentials" {
  with_case(async fn(case) {
    let app = case.app.with_claude_fixture_host()
    let initial = app.claude_preferences(ReadPreferences)
    let missing = app.claude_preferences(CheckMethod(ApiKey))
    let other = {
      ..app,
      host_env: {
        ..app.host_env,
        env_vars: [
          ("ANTHROPIC_API_KEY", "synthetic-canary"),
          ("ANTHROPIC_BASE_URL", "blocked.example"),
        ],
      },
    }
    let other = other.with_claude_fixture_host()
    let conflict = other.claude_preferences(CheckMethod(Subscription))
    let blocked = other.claude_preferences(CheckMethod(ApiKey))
    let path = app.folder.file("setup.json")
    let exists = @fs.exists(path)
    @expect.expect_all(s => {
      s.expect(initial.usage).to_equal(None)
      s.expect(initial.available).to_be_false()
      s.expect(missing.available).to_be_false()
      s.expect(missing.notice.contains("ANTHROPIC_API_KEY")).to_be_true()
      s.expect(conflict.notice.contains("take precedence")).to_be_true()
      s
      .expect(conflict.notice.contains("claude auth status --text"))
      .to_be_true()
      s.expect(blocked.available).to_be_false()
      s.expect(blocked.notice.contains("endpoint")).to_be_true()
      s.expect(exists).to_be_false()
      for reply in [missing, conflict, blocked] {
        s.expect(reply.usage).to_equal(None)
        s.expect(reply.revision).to_equal(initial.revision)
        s.expect(reply.notice.contains("synthetic-canary")).to_be_false()
        s.expect(reply.notice.contains("blocked.example")).to_be_false()
      }
    })
    let saved = other.claude_preferences(SaveMethod(ApiKey, initial.revision))
    let account = read_stored_setup(path)
    guard account.account_id() is Some(id) else {
      fail("Missing instance account")
    }
    let scope = ClaudePreferenceScope(
      account,
      ClaudePreferenceHost(saved.host, other.host_env),
      app.folder,
    )
    let stored = @fs.read_file(app.folder.file(scope.filename())).text()
    // Windows applies the private instance folder ACL.
    if !(test_platform() is Windows) {
      @expect.expect(mode_of(app.folder.file(scope.filename()))).to_equal("600")
    }
    let read = app.claude_preferences(ReadPreferences)
    let check = app.claude_preferences(CheckMethod(ApiKey))
    @expect.expect_all(s => {
      s.expect(read).to_equal(saved)
      s.expect(read.usage).to_equal(Some(ApiKey))
      s.expect(read.available).to_be_true()
      s.expect(check.available).to_be_false()
      s.expect(check.usage).to_equal(saved.usage)
      s.expect(check.revision).to_equal(saved.revision)
      for
        hidden in [
          "synthetic-canary",
          "blocked.example",
          id.to_string(),
          saved.notice,
        ] {
        s.expect(stored.contains(hidden)).to_be_false()
        s
        .expect(ToJson::to_json(check).stringify().contains(hidden))
        .to_be_false()
      }
    })
  })
}

///|
async test "Claude preferences serialize first save and invalidate stale switches and clears" {
  with_case(async fn(case) {
    let app = case.app.with_claude_fixture_host()
    let initial = app.claude_preferences(ReadPreferences)
    let save = async fn() -> Bool {
      ignore(app.claude_preferences(SaveMethod(Subscription, initial.revision))) catch {
        Refusal(_) => return false
      }
      true
    }
    @async.with_task_group(group => {
      app.config_write_lock.acquire()
      let a = group.spawn(save)
      let b = group.spawn(save)
      app.config_write_lock.release()
      @expect.expect(a.wait() != b.wait()).to_be_true()
    })
    let first = app.claude_preferences(ReadPreferences)
    let second = app.claude_preferences(SaveMethod(ApiKey, first.revision))
    let back = app.claude_preferences(SaveMethod(Subscription, second.revision))
    ignore(app.claude_preference_refusal(ClearMethod(first.revision)))
    let cleared = app.claude_preferences(ClearMethod(back.revision))
    ignore(app.claude_preference_refusal(SaveMethod(ApiKey, back.revision)))
    let restored = app.claude_preferences(
      SaveMethod(Subscription, cleared.revision),
    )
    @expect.expect_all(s => {
      s.expect(first.usage).to_equal(Some(Subscription))
      s.expect(second.usage).to_equal(Some(ApiKey))
      s.expect(back.usage).to_equal(first.usage)
      s.expect(back.revision == first.revision).to_be_false()
      s.expect(cleared.usage).to_equal(None)
      s.expect(cleared.available).to_be_false()
      s.expect(cleared.revision == initial.revision).to_be_false()
      s.expect(restored.revision == back.revision).to_be_false()
    })
  })
}

///|
async test "Claude preferences follow immutable accounts across display edits and isolate native hosts and WSL distributions" {
  with_case(async fn(case) {
    let app = case.app.with_claude_fixture_host()
    let path = app.folder.file("setup.json")
    let stored = read_stored_setup(path)
    let person : @app.Party = {
      kind: Individual,
      name: "Example",
      identifier: Some("one"),
    }
    let data : @app.SetupData = {
      ..stored.data,
      account: Some({ person: Some(person), identities: [], }),
      records: [{ party: person, relation: None, }],
    }
    let setup = app.save_setup(stored, data, None)
    let initial = app.claude_preferences(ReadPreferences)
    let saved = app.claude_preferences(
      SaveMethod(Subscription, initial.revision),
    )
    let other = { ..person, identifier: Some("two"), }
    ignore(
      app.save_setup(
        setup,
        {
          ..data,
          account: Some({ person: Some(other), identities: [], }),
          records: [{ party: other, relation: None, }],
        },
        None,
      ),
    )
    let changed = app.claude_preferences(ReadPreferences)
    @expect.expect(changed).to_equal(saved)
    app.write_stored_setup({ ..setup, owner: Assigned(app.new_account_id()), })
    let different = app.claude_preferences(ReadPreferences)
    @expect.expect_all(s => {
      s.expect(changed.usage).to_equal(Some(Subscription))
      s.expect(different.usage).to_equal(None)
      s.expect(changed.revision == different.revision).to_be_false()
    })
    app.write_stored_setup(setup)
    let linux = @core.HostEnv::empty(Linux)
    let host = ClaudePreferenceHost("WSL", {
      ..linux,
      env_vars: [("WSL_DISTRO_NAME", "fixture-a")],
    })
    let (empty, _) = app.claude_preference_record(host, ReadPreferences)
    let (wsl, _) = app.claude_preference_record(
      host,
      SaveMethod(ApiKey, empty.file.revision(None)),
    )
    for
      other_host in [
        ClaudePreferenceHost("WSL", {
          ..linux,
          env_vars: [("WSL_DISTRO_NAME", "fixture-b")],
        }),
        ClaudePreferenceHost("Windows", @core.HostEnv::empty(Windows)),
        ClaudePreferenceHost("Linux", linux),
        ClaudePreferenceHost("macOS", @core.HostEnv::empty(MacOs)),
      ] {
      let (record, _) = app.claude_preference_record(
        other_host,
        ReadPreferences,
      )
      @expect.expect(record.override_method != wsl.override_method).to_be_true()
    }
    for label in ["Unknown", "WSL"] {
      let rejected = try {
        ignore(ClaudePreferenceHost(label, linux))
        false
      } catch {
        _ => true
      }
      @expect.expect(rejected).to_be_true()
    }
  })
}

///|
async test "Claude preferences reject workspace storage and unsafe or corrupt files without overwriting them" {
  with_case(async fn(case) {
    let app = case.app.with_claude_fixture_host()
    let before = app.claude_preferences(ReadPreferences)
    app.registered_roots.val = [@core.FolderPath(case.folder, test_platform())]
    ignore(app.claude_preference_refusal(SaveMethod(ApiKey, before.revision)))
    @expect.expect(@fs.exists(app.folder.file("setup.json"))).to_be_false()
    app.registered_roots.val = []
    let saved = app.claude_preferences(
      SaveMethod(Subscription, before.revision),
    )
    let setup = read_stored_setup(app.folder.file("setup.json"))
    let scope = ClaudePreferenceScope(
      setup,
      ClaudePreferenceHost(saved.host, app.host_env),
      app.folder,
    )
    let path = app.folder.file(scope.filename())
    let raw = @fs.read_file(path).text()
    for
      corrupt in [
        "secret-canary",
        "x".repeat(1025),
        raw.replace(old=scope.digest, new="other"),
      ] {
      write_private(path, corrupt)
      let refusal = app.claude_preference_refusal(ClearMethod(saved.revision))
      @expect.expect(refusal.contains("secret-canary")).to_be_false()
      @expect.expect(@fs.read_file(path).text()).to_equal(corrupt)
    }
    @fs.remove(path)
    @fs.mkdir(path)
    ignore(app.claude_preference_refusal(ReadPreferences))
    @fs.rmdir(path)
    // Creating symbolic links requires a privilege on Windows.
    if !(test_platform() is Windows) {
      let target = below(case.folder, "outside")
      write_private(target, raw)
      @fs.symlink(target~, path)
      ignore(app.claude_preference_refusal(ReadPreferences))
      ignore(app.claude_preference_refusal(ClearMethod(saved.revision)))
      @expect.expect(@fs.read_file(target).text()).to_equal(raw)
      @fs.remove(path)
    }
  })
}

///|
async test "Claude account defaults and Assist overrides share profile IDs and reset independently" {
  with_case(async fn(case) {
    let app = case.app.with_claude_fixture_host()
    let case = { ..case, app, }
    let initial = case.call(@app.claude_preferences, ReadPreferences)
    @expect.expect(app.claude_account_profile()).to_equal((None, None))
    let shared = case.call(
      @app.claude_preferences,
      SaveDefault(ApiKey, initial.revision),
    )
    let pinned = app.claude_preferences(
      SaveMethod(Subscription, shared.revision),
    )
    let ordinary = app.claude_account_profile()
    let other = app.claude_preferences(
      SaveDefault(Subscription, pinned.revision),
    )
    let reset = app.claude_preferences(ResetDefault(other.revision))
    let inherited = app.claude_account_default()
    let back = app.claude_preferences(SaveDefault(ApiKey, reset.revision))
    ignore(app.claude_preference_refusal(ResetDefault(reset.revision)))
    let cleared = app.claude_preferences(ClearMethod(back.revision))
    @expect.expect_all(s => {
      s.expect(shared.account_profile_id is Some(_)).to_be_true()
      s.expect(shared.account_profile_id).to_equal(shared.assist_profile_id)
      s.expect(ordinary).to_equal((Some(ApiKey), shared.account_profile_id))
      s.expect(pinned.account_default).to_equal(Some(ApiKey))
      s.expect(pinned.override_method).to_equal(Some(Subscription))
      s.expect(pinned.usage).to_equal(Some(Subscription))
      s.expect(pinned.guided).to_be_true()
      s
      .expect(pinned.assist_profile_id != shared.assist_profile_id)
      .to_be_true()
      s.expect(other.account_profile_id).to_equal(pinned.assist_profile_id)
      s.expect(inherited).to_equal(None)
      s.expect(reset.usage).to_equal(Some(Subscription))
      s.expect(back.assist_profile_id).to_equal(pinned.assist_profile_id)
      s.expect(back.account_profile_id).to_equal(shared.account_profile_id)
      s.expect(cleared.override_method).to_equal(None)
      s.expect(cleared.usage).to_equal(Some(ApiKey))
      s.expect(cleared.assist_profile_id).to_equal(shared.account_profile_id)
      s.expect(cleared.revision != shared.revision).to_be_true()
    })
    let setup = read_stored_setup(app.folder.file("setup.json"))
    let scope = ClaudePreferenceScope(
      setup,
      ClaudePreferenceHost(shared.host, app.host_env),
      app.folder,
    )
    let path = app.folder.file(scope.filename())
    let raw = @fs.read_file(path).text()
    write_private(
      path,
      raw.replace(old=shared.account_profile_id.unwrap(), new="missing"),
    )
    ignore(app.claude_preference_refusal(ReadPreferences))
    let missing = (Some(app.claude_account_profile()) catch { _ => None })
      is None
    @expect.expect(missing).to_be_true()
  })
}
