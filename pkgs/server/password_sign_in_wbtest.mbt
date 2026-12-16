///|
let passphrase : String = "correct horse battery staple"

///|
let other_passphrase : String = "a quiet river in winter"

///|
fn view(letter : String) -> @accounts.ClientId raise {
  @accounts.ClientId(letter.repeat(64))
}

///|
fn this_run() -> @accounts.ServerRunId raise {
  @accounts.ServerRunId("f".repeat(64))
}

///|
/// Argon2id that counts its work and can stop to work.
priv struct CountingHasher {
  calls : Ref[Int32]
  works : Ref[Bool]
}

///|
fn CountingHasher::CountingHasher(works : Bool) -> CountingHasher {
  { calls: Ref(0), works: Ref(works), }
}

///|
impl @passwords.PasswordHasher for CountingHasher with fn hash_password(
  self,
  password,
  salt~,
  cost~,
) {
  guard self.works.val else { return None }
  self.calls.val += 1
  @passwords.PasswordHasher::hash_password(
    @passwords.Argon2id::{ },
    password,
    salt~,
    cost~,
  )
}

///|
/// The reason of a refused sign-in, or `None` after a sign-in.
async fn App::sign_in_refusal(
  self : App,
  login : String,
  password : String,
  client~ : String = "1",
) -> String? {
  try
    self.sign_in_with_password(view(client), login, password, server=this_run())
  catch {
    Refusal(text) => Some(text)
    err => raise err
  } noraise {
    _ => None
  }
}

///|
async fn App::password_refusal(
  self : App,
  login : String,
  password : String,
) -> String? {
  try self.set_password(view("1"), login, password) catch {
    Refusal(text) => Some(text)
    err => raise err
  } noraise {
    _ => None
  }
}

///|
async fn App::recorded(self : App) -> @accounts.Instance {
  guard read_stored_setup(self.folder.file("setup.json")).owner
    is Recorded(state) else {
    fail("expected account records")
  }
  state.instance
}

///|
async test "the owner signs in offline with a password after a restart" {
  with_case(async fn(case) {
    let path = case.app.folder.file("setup.json")
    write_private(path, version_three())
    let before = read_stored_setup(path)
    with_setup_app(case, async fn(app) {
      assert_eq(app.password_refusal("Sam", passphrase), None)
      // A different change keeps the password.
      ignore(app.guided_setup(setup_edit))
      let report = ToJson::to_json(app.guided_setup(setup_status)).stringify()
      assert_false(report.contains("argon2id"))
    })
    let text = @fs.read_file(path).text()
    assert_false(text.contains(passphrase))
    assert_true(text.contains("$argon2id$v=19$m=19456,t=2,p=1$"))
    let after = read_stored_setup(path)
    assert_eq(after.data, { ..before.data, persona: Some("engineer"), })
    assert_true(after.entries == before.entries)
    with_setup_app(case, async fn(app) {
      let session = app.sign_in_with_password(
        view("1"),
        "SAM",
        passphrase,
        server=this_run(),
      )
      let instance = app.recorded()
      assert_eq(
        Some(instance.caller(session, client=view("1"), server=this_run())),
        before.account_id(),
      )
      // A password does not change what the trusted launch can do.
      assert_true(instance.access() is PersonalLaunch)
    })
  })
}

///|
async test "each wrong sign-in has the same reply after the same work" {
  with_case(async fn(case) {
    let hasher = CountingHasher(true)
    with_setup_app(case, hasher~, async fn(app) {
      // No setup file is there yet.
      assert_eq(
        app.sign_in_refusal("sam", passphrase, client="2"),
        Some(SIGN_IN_REFUSED),
      )
      assert_eq(app.password_refusal("sam", passphrase), None)
      for
        wrong in [
          ("sam", other_passphrase),
          ("lee", passphrase),
          ("sam", "short"),
        ] {
        let before = hasher.calls.val
        assert_eq(
          app.sign_in_refusal(wrong.0, wrong.1, client="3"),
          Some(SIGN_IN_REFUSED),
        )
        assert_eq(hasher.calls.val, before + 1)
      }
      for
        wrong in [
          ("", passphrase),
          ("sam@example.com", passphrase),
          ("sam", ""),
          ("sam", "x".repeat(1025)),
        ] {
        assert_eq(
          app.sign_in_refusal(wrong.0, wrong.1, client="4"),
          Some(SIGN_IN_REFUSED),
        )
      }
      // The correct password of a disabled method.
      let path = app.folder.file("setup.json")
      let stored = read_stored_setup(path)
      guard stored.owner is Recorded(state) else { fail("expected records") }
      let instance = change_method(
        state.instance,
        Password(@accounts.LocalLogin("sam")),
        DisableSignIn,
        (app.now)(),
      )
      app.write_stored_setup({
        ..stored,
        owner: Recorded({ ..state, instance, }),
      })
      assert_eq(
        app.sign_in_refusal("sam", passphrase, client="5"),
        Some(SIGN_IN_REFUSED),
      )
      // The owner can permit it again with a new password.
      assert_eq(app.password_refusal("sam", other_passphrase), None)
      assert_eq(app.sign_in_refusal("sam", other_passphrase, client="5"), None)
    })
  })
}

///|
async test "a new or removed password ends the sessions of the earlier one" {
  with_case(async fn(case) {
    with_setup_app(case, async fn(app) {
      fn lives(
        instance : @accounts.Instance,
        session : @accounts.UserSession,
      ) -> Bool {
        (Some(instance.caller(session, client=view("1"), server=this_run())) catch {
          _ => None
        })
        is Some(_)
      }

      let sam = @accounts.LocalLogin("sam")
      assert_eq(app.password_refusal("sam", passphrase), None)
      assert_eq(app.password_refusal("sam-work", passphrase), None)
      let first = app.sign_in_with_password(
        view("1"),
        "sam",
        passphrase,
        server=this_run(),
      )
      let work = app.sign_in_with_password(
        view("1"),
        "sam-work",
        passphrase,
        server=this_run(),
      )
      assert_eq(app.password_refusal("sam", other_passphrase), None)
      assert_false(lives(app.recorded(), first))
      assert_true(lives(app.recorded(), work))
      assert_eq(app.sign_in_refusal("sam", passphrase), Some(SIGN_IN_REFUSED))
      let second = app.sign_in_with_password(
        view("1"),
        "sam",
        other_passphrase,
        server=this_run(),
      )
      app.remove_password(sam)
      assert_false(lives(app.recorded(), second))
      assert_true(lives(app.recorded(), work))
      assert_eq(
        app.sign_in_refusal("sam", other_passphrase),
        Some(SIGN_IN_REFUSED),
      )
      let again = try app.remove_password(sam) catch {
        Refusal(text) => Some(text)
      } noraise {
        _ => None
      }
      assert_eq(again, Some("Your Account does not have this login."))
      let stored = read_stored_setup(app.folder.file("setup.json"))
      assert_eq(stored.passwords.keys().map(k => k.to_string()).to_array(), [
        "sam-work",
      ])
    })
  })
}

///|
async test "attempts wait without work, also when they come together" {
  with_case(async fn(case) {
    let time = Ref(1_000_000L)
    let hasher = CountingHasher(true)
    with_setup_app(
      case,
      hasher~,
      now=() => @app.UnixMillis(time.val) catch { _ => abort("not a time") },
      async fn(app) {
        assert_eq(app.password_refusal("sam", passphrase), None)
        assert_eq(app.password_refusal("lee", passphrase), None)
        let before = hasher.calls.val
        let replies : Array[String?] = []
        @async.with_task_group(fn(group) {
          for _ in 0..<8 {
            group.spawn_bg(async fn() {
              replies.push(
                app.sign_in_refusal("sam", other_passphrase, client="2"),
              )
            })
          }
        })
        let wait = Some("Too many attempts. Seconds to wait: 1.")
        assert_eq(hasher.calls.val, before + 5)
        assert_eq(
          replies.iter().filter(r => r == Some(SIGN_IN_REFUSED)).count(),
          5,
        )
        assert_eq(replies.iter().filter(r => r == wait).count(), 3)
        // The correct password waits too, from each client.
        assert_eq(app.sign_in_refusal("sam", passphrase, client="3"), wait)
        // A different person on a different client does not wait.
        assert_eq(app.sign_in_refusal("lee", passphrase, client="4"), None)
        time.val += 1000L
        assert_eq(app.sign_in_refusal("sam", passphrase, client="3"), None)
        // A sign-in clears the attempts, so five more are free.
        for _ in 0..<5 {
          assert_eq(
            app.sign_in_refusal("sam", other_passphrase, client="3"),
            Some(SIGN_IN_REFUSED),
          )
        }
        assert_eq(app.sign_in_refusal("sam", passphrase, client="3"), wait)
        // The client that set the password does not wait for the others.
        for _ in 0..<5 {
          assert_eq(
            app.sign_in_refusal("sam", other_passphrase),
            Some(SIGN_IN_REFUSED),
          )
        }
        // A new password is the same work as a check, so it waits too.
        assert_eq(app.password_refusal("sam", other_passphrase), wait)
      },
    )
  })
}

///|
async test "no password is set or checked without its hash function" {
  with_case(async fn(case) {
    let path = case.app.folder.file("setup.json")
    with_setup_app(case, hasher=CountingHasher(false), async fn(app) {
      assert_eq(app.password_refusal("sam", passphrase), Some(NO_PASSWORDS))
      assert_eq(app.sign_in_refusal("sam", passphrase), Some(NO_PASSWORDS))
      assert_false(@fs.exists(path))
    })
    let hasher = CountingHasher(true)
    with_setup_app(case, hasher~, async fn(app) {
      assert_eq(app.password_refusal("sam", passphrase), None)
      let saved = @fs.read_file(path).text()
      hasher.works.val = false
      for login in ["sam", "lee"] {
        assert_eq(app.sign_in_refusal(login, passphrase), Some(NO_PASSWORDS))
        assert_eq(
          app.password_refusal(login, other_passphrase),
          Some(NO_PASSWORDS),
        )
      }
      assert_eq(@fs.read_file(path).text(), saved)
    })
  })
}

///|
async test "a refused or interrupted password changes nothing" {
  with_case(async fn(case) {
    let path = case.app.folder.file("setup.json")
    with_setup_app(case, async fn(app) {
      for
        bad in [
          ("sam", "too short"),
          ("sam", "passwordpassword"),
          ("sam", "1234567890123456"),
          ("sam", "x\tcorrect horse battery"),
          ("sam", "long words ".repeat(100)),
          ("correct-horse-battery", "correct-horse-battery"),
          ("sam@example.com", passphrase),
          ("-sam", passphrase),
          ("", passphrase),
        ] {
        guard app.password_refusal(bad.0, bad.1) is Some(text) else {
          fail("a bad password was accepted")
        }
        // The help never repeats what the person typed.
        assert_false(text.contains(bad.1))
      }
      assert_false(@fs.exists(path))
      assert_eq(app.password_refusal("sam", passphrase), None)
    })
    let saved = @fs.read_file(path).text()
    with_setup_app(case, random=_ => None, async fn(app) {
      assert_eq(
        app.password_refusal("sam", other_passphrase),
        Some("Cannot protect the password. No setup changes were saved."),
      )
    })
    with_setup_app(case, replace=(_, _) => raise Failure("disk full"), async fn(
      app,
    ) {
      assert_eq(
        app.password_refusal("sam", other_passphrase),
        Some("Cannot save setup.json. Check the instance folder."),
      )
    })
    assert_eq(@fs.read_file(path).text(), saved)
    with_setup_app(case, async fn(app) {
      assert_eq(app.sign_in_refusal("sam", passphrase), None)
    })
  })
}

///|
async test "a file whose passwords and methods disagree is refused" {
  with_case(async fn(case) {
    let path = case.app.folder.file("setup.json")
    with_setup_app(case, async fn(app) {
      assert_eq(app.password_refusal("sam", passphrase), None)
      let file : SetupEnvelope = @json.from_json(
        @json.parse(@fs.read_file(path).text()),
      )
      let profile = file.profiles[0]
      let password = profile.passwords[0]
      let methods = file.instance.methods
      let damaged = [
        { ..file, profiles: [{ ..profile, passwords: [], }], },
        { ..file, profiles: [{ ..profile, passwords: [password, password], }], },
        { ..file, instance: { ..file.instance, methods: [], }, },
        {
          ..file,
          instance: {
            ..file.instance,
            methods: methods.map(m => { ..m, binding: Removed, }),
          },
        },
        ..["lee", "Sam", "sam "].map(login => {
          ..file,
          profiles: [{ ..profile, passwords: [{ ..password, login, }], }],
        }),
        ..["", passphrase, password.verifier.replace(old="t=2", new="t=1")].map(verifier => {
            ..file,
            profiles: [{ ..profile, passwords: [{ ..password, verifier, }], }],
          },
        ),
      ]
      for i, file in damaged {
        let text = ToJson::to_json(file).stringify()
        write_private(path, text)
        if app.sign_in_refusal("sam", passphrase, client=i.to_string())
          is (None | Some(SIGN_IN_REFUSED)) ||
          app.refuses(setup_edit) is None {
          fail("damaged file \{i} was accepted")
        }
        assert_eq(@fs.read_file(path).text(), text)
      }
    })
  })
}
