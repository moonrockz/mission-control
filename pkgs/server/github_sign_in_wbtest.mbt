///|
/// GitHub for one app. Nothing here reaches the network.
priv struct FakeGitHub {
  clock : Ref[Int64]
  /// The user who approves and whom a token then names.
  user : Ref[String]
  approved : Ref[Bool]
  asked : Array[String]
  /// Runs before each reply, so a test can change the records meanwhile.
  before : Ref[async (GitHubWire) -> Unit]
}

///|
fn FakeGitHub::FakeGitHub(app : App) -> FakeGitHub {
  let fake = {
    clock: Ref(1_000_000L),
    user: Ref("7"),
    approved: Ref(true),
    asked: [],
    before: Ref(_ => ()),
  }
  app.github_sign_ins.transport = {
    now: () => fake.clock.val,
    send: wire => {
      fake.asked.push(wire.path())
      (fake.before.val)(wire)
      match wire {
        Challenge => (200, example_challenge)
        Exchange(_) if fake.approved.val => (200, example_approval)
        Exchange(_) => (200, b"{\"error\":\"authorization_pending\"}")
        AuthenticatedUser("synthetic-approved") =>
          (200, @utf8.encode("{\"id\":\{fake.user.val},\"login\":\"someone\"}"))
        _ => fail("unexpected request to GitHub")
      }
    },
  }
  fake
}

///|
/// The text of a refusal, or `None` after a success.
async fn[T] github_refusal(run : async () -> T) -> String? {
  try run() catch {
    Refusal(text) => Some(text)
    err => raise err
  } noraise {
    _ => None
  }
}

///|
let sam_account : @app.AccountId = @app.AccountId("a".repeat(64)) catch {
  _ => abort("not an Account ID")
}

///|
fn subject(id : String) -> @app.GitHubUserId raise {
  @app.GitHubUserId(id)
}

///|
/// An approved sign-in that waits for its confirmation.
async fn App::approve_sign_in(
  self : App,
  github : FakeGitHub,
  client~ : String = "1",
) -> String {
  let (handle, _) = self.start_github_sign_in(view(client))
  self.approve(github, handle.to_text(), client~)
}

///|
async fn App::approve(
  self : App,
  github : FakeGitHub,
  handle : String,
  client~ : String = "1",
) -> String {
  github.clock.val += 5_000L
  guard self.github_approval(view(client), handle) is Confirm(user) else {
    fail("expected a user to confirm")
  }
  assert_eq(user.id, github.user.val)
  handle
}

///|
async fn App::sign_in_with_github(
  self : App,
  github : FakeGitHub,
  client~ : String = "1",
) -> @accounts.UserSession {
  let handle = self.approve_sign_in(github, client~)
  self.confirm_github_sign_in(view(client), handle, server=this_run())
}

///|
async fn App::enable_github(
  self : App,
  github : FakeGitHub,
  id : String,
) -> Unit {
  let (handle, _) = self.start_github_enable(
    view("1"),
    sam_account,
    subject(id),
  )
  ignore(self.approve(github, handle.to_text()))
  self.confirm_github_enable(view("1"), handle.to_text(), sam_account)
}

///|
async fn App::session_lives(
  self : App,
  session : @accounts.UserSession,
) -> Bool {
  try
    self.recorded().caller(session, client=view("1"), server=this_run())
  catch {
    _ => false
  } noraise {
    _ => true
  }
}

///|
/// An app over the version 3 file of Sam with the links 7 and 9.
async fn with_github_app(run : async (App, FakeGitHub, String) -> Unit) -> Unit {
  with_case(async fn(case) {
    let path = case.app.folder.file("setup.json")
    write_private(path, version_three())
    with_setup_app(case, async fn(app) { run(app, FakeGitHub(app), path) })
  })
}

///|
async test "only the migrated link that the owner enabled can sign in" {
  with_github_app(async fn(app, github, path) {
    let not_available = Some(
      "GitHub sign-in is not available. Use a different method.",
    )
    assert_eq(
      github_refusal(() => app.start_github_sign_in(view("1"))),
      not_available,
    )
    assert_eq(github.asked, [])
    app.enable_github(github, "7")
    assert_false(@fs.read_file(path).text().contains("synthetic"))
    let session = app.sign_in_with_github(github)
    assert_eq(
      app.recorded().caller(session, client=view("1"), server=this_run()),
      sam_account,
    )
    // A linked user, an unlinked user and an unknown user get one reply.
    let saved = @fs.read_file(path).text()
    for id in ["9", "8", "10"] {
      github.user.val = id
      assert_eq(
        github_refusal(() => app.sign_in_with_github(github)),
        Some(GITHUB_REFUSED),
      )
    }
    assert_eq(@fs.read_file(path).text(), saved)
    assert_true(app.session_lives(session))
    assert_eq(app.github_sign_ins.live.length(), 0)
  })
}

///|
async test "a GitHub user who changes after the approval gets no session" {
  with_github_app(async fn(app, github, path) {
    let (handle, _) = app.start_github_enable(
      view("1"),
      sam_account,
      subject("7"),
    )
    // The owner chose a different link from the one that GitHub approved.
    github.user.val = "9"
    github.clock.val += 5_000L
    assert_eq(
      github_refusal(() => app.github_approval(view("1"), handle.to_text())),
      Some("A different GitHub user approved the request. Start again."),
    )
    github.user.val = "7"
    app.enable_github(github, "7")
    github.user.val = "9"
    app.enable_github(github, "9")
    // Both links can sign in, but the confirmed user must stay the same.
    let saved = @fs.read_file(path).text()
    github.user.val = "7"
    let handle = app.approve_sign_in(github)
    github.user.val = "9"
    let confirm = async fn() {
      app.confirm_github_sign_in(view("1"), handle, server=this_run())
    }
    assert_eq(
      github_refusal(confirm),
      Some("The GitHub user changed. Start again."),
    )
    github.user.val = "7"
    assert_eq(github_refusal(confirm), Some(GITHUB_ENDED))
    assert_eq(@fs.read_file(path).text(), saved)
  })
}

///|
async test "a late reply of GitHub cannot finish an approval that ended" {
  with_github_app(async fn(app, github, path) {
    app.enable_github(github, "7")
    let saved = @fs.read_file(path).text()
    // The person cancels, the client is gone, a new start replaces the
    // approval, or its time ends, while each of the two requests runs.
    let ends : Array[async (String) -> Unit] = [
      handle => app.cancel_github_approval(view("1"), handle),
      _ => app.github_sign_ins.forget(view("1")),
      _ => {
        github.before.val = _ => ()
        ignore(app.start_github_sign_in(view("1")))
      },
      _ => github.clock.val += 900_000L,
    ]
    for end in ends {
      for during_confirm in [false, true] {
        github.approved.val = true
        let handle = if during_confirm {
          app.approve_sign_in(github)
        } else {
          let (handle, _) = app.start_github_sign_in(view("1"))
          github.clock.val += 5_000L
          handle.to_text()
        }
        github.before.val = async fn(wire) {
          if wire is (Exchange(_) | AuthenticatedUser(_)) {
            end(handle)
          }
        }
        let reply = github_refusal(() => {
          if during_confirm {
            ignore(
              app.confirm_github_sign_in(view("1"), handle, server=this_run()),
            )
          } else {
            ignore(app.github_approval(view("1"), handle))
          }
        })
        assert_true(reply is Some(_))
        github.before.val = _ => ()
        assert_eq(
          github_refusal(() => app.github_approval(view("1"), handle)),
          Some(GITHUB_ENDED),
        )
        app.github_sign_ins.forget(view("1"))
      }
    }
    assert_eq(app.github_sign_ins.in_flight, 0)
    assert_eq(@fs.read_file(path).text(), saved)
    // An approval also ends without any request.
    for wait in [90_000L, 300_000L] {
      let handle = if wait == 90_000L {
        app.start_github_sign_in(view("1")).0.to_text()
      } else {
        app.approve_sign_in(github)
      }
      let asked = github.asked.length()
      github.clock.val += wait
      assert_eq(
        github_refusal(() => {
          app.confirm_github_sign_in(view("1"), handle, server=this_run())
        }),
        Some(GITHUB_ENDED),
      )
      assert_eq(github.asked.length(), asked)
    }
  })
}

///|
async test "an approval is for one client, one purpose and one use" {
  with_github_app(async fn(app, github, _) {
    app.enable_github(github, "7")
    let handle = app.approve_sign_in(github)
    let sign_in = async fn(client : String, handle : String) {
      github_refusal(() => {
        app.confirm_github_sign_in(view(client), handle, server=this_run())
      })
    }
    // A different client, also one with an approval of its own.
    assert_eq(sign_in("2", handle), Some(GITHUB_ENDED))
    let other = app.approve_sign_in(github, client="2")
    assert_eq(sign_in("2", handle), Some(GITHUB_ENDED))
    assert_eq(sign_in("1", other), Some(GITHUB_ENDED))
    // A sign-in cannot permit a method.
    assert_eq(
      github_refusal(() => {
        app.confirm_github_enable(view("1"), handle, sam_account)
      }),
      Some(GITHUB_ENDED),
    )
    assert_eq(sign_in("1", handle), None)
    assert_eq(sign_in("1", handle), Some(GITHUB_ENDED))
    // The approval of a method cannot sign in.
    github.user.val = "9"
    let (enable, _) = app.start_github_enable(
      view("1"),
      sam_account,
      subject("9"),
    )
    let enable = app.approve(github, enable.to_text())
    assert_eq(sign_in("1", enable), Some(GITHUB_ENDED))
    // A different Account cannot finish the review of this one.
    let lee = @app.AccountId("b".repeat(64))
    assert_eq(
      github_refusal(() => app.confirm_github_enable(view("1"), enable, lee)),
      Some("Your sign-in methods changed. Review them again."),
    )
    assert_eq(
      github_refusal(() => app.start_github_enable(view("1"), lee, subject("9"))),
      Some("Review the GitHub users of your Account again."),
    )
  })
}

///|
async test "a link review and a sign-in do not accept each other" {
  with_case(async fn(case) {
    let path = case.app.folder.file("setup.json")
    write_private(path, version_three())
    let site = case.store_site(TestGitHubStore())
    let app = site.app
    let github = FakeGitHub(app)
    app.enable_github(github, "7")
    // This review holds a verified personal access token.
    let link = site.store_review(existing=true)
    for client in app.github_sign_ins.live.keys().to_array() + [view("1")] {
      assert_eq(
        github_refusal(() => {
          app.confirm_github_sign_in(client, link, server=this_run())
        }),
        Some(GITHUB_ENDED),
      )
    }
    let handle = app.approve_sign_in(github)
    assert_true(
      site.account_test_call({ "operation": "confirm" }, handle~).status
      is Forbidden,
    )
    // The link of a new user does not permit sign-in with it.
    assert_true(site.store_confirm(link) is { "state": "saved", .. })
    github.user.val = "11"
    assert_eq(
      github_refusal(() => app.sign_in_with_github(github, client="2")),
      Some(GITHUB_REFUSED),
    )
  })
}

///|
async test "a method that changes during a sign-in refuses the late approval" {
  with_github_app(async fn(app, github, _) {
    app.enable_github(github, "7")
    let change = async fn(changes : Array[@accounts.MethodChange]) {
      app.change_instance(instance => {
        changes
        .iter()
        .fold(init=instance, (i, c) => {
          change_method(i, GitHub(subject("7")), c, (app.now)())
        })
      })
    }
    for
      changes in [
        [@accounts.MethodChange::Replace],
        [DisableSignIn, EnableSignIn],
        [Remove, Link, EnableSignIn],
      ] {
      let session = app.sign_in_with_github(github)
      let handle = app.approve_sign_in(github)
      // The changes come while GitHub answers the confirmation.
      github.before.val = _ => change(changes)
      assert_eq(
        github_refusal(() => {
          app.confirm_github_sign_in(view("1"), handle, server=this_run())
        }),
        Some(GITHUB_REFUSED),
      )
      github.before.val = _ => ()
      assert_false(app.session_lives(session))
      assert_true(app.session_lives(app.sign_in_with_github(github)))
    }
    let session = app.sign_in_with_github(github)
    app.disable_github_sign_in(sam_account, subject("7"))
    assert_false(app.session_lives(session))
    assert_eq(
      github_refusal(() => app.sign_in_with_github(github)),
      Some(GITHUB_REFUSED),
    )
    assert_eq(
      github_refusal(() => app.disable_github_sign_in(sam_account, subject("7"))),
      Some("Your sign-in methods changed. Review them again."),
    )
  })
}

///|
async test "a stale or interrupted review of a method changes nothing" {
  with_case(async fn(case) {
    let path = case.app.folder.file("setup.json")
    write_private(path, version_three())
    with_setup_app(case, async fn(app) {
      let github = FakeGitHub(app)
      let (handle, _) = app.start_github_enable(
        view("1"),
        sam_account,
        subject("7"),
      )
      let handle = app.approve(github, handle.to_text())
      app.change_instance(instance => {
        change_method(instance, GitHub(subject("7")), Replace, (app.now)())
      })
      let saved = @fs.read_file(path).text()
      assert_eq(
        github_refusal(() => {
          app.confirm_github_enable(view("1"), handle, sam_account)
        }),
        Some("Your sign-in methods changed. Review them again."),
      )
      assert_eq(@fs.read_file(path).text(), saved)
    })
    let saved = @fs.read_file(path).text()
    with_setup_app(case, replace=(_, _) => raise Failure("disk full"), async fn(
      app,
    ) {
      assert_eq(
        github_refusal(() => app.enable_github(FakeGitHub(app), "7")),
        Some("Cannot save setup.json. Check the instance folder."),
      )
    })
    assert_eq(@fs.read_file(path).text(), saved)
  })
}

///|
async test "approvals that wait do not start unbounded work" {
  with_github_app(async fn(app, github, _) {
    app.enable_github(github, "7")
    github.approved.val = false
    let (handle, _) = app.start_github_sign_in(view("1"))
    github.clock.val += 5_000L
    let asked = github.asked.length()
    for _ in 0..<5 {
      guard app.github_approval(view("1"), handle.to_text()) is Approve(prompt) else {
        fail("expected to wait")
      }
      assert_eq(prompt.user_code.display(), "SAM-1234")
    }
    assert_eq(github.asked.length(), asked + 1)
    // One client has one approval, and the total has a limit.
    for client in "23456789abcdef0" {
      ignore(app.start_github_sign_in(view(client.to_string())))
    }
    ignore(app.start_github_sign_in(view("1")))
    assert_eq(app.github_sign_ins.live.length(), github_attempt_limit)
    let late = @accounts.ClientId("12".repeat(32))
    assert_eq(
      github_refusal(() => app.start_github_sign_in(late)),
      Some("Too many GitHub approvals run now. Try again later."),
    )
    // The end of the earlier ones makes room.
    github.clock.val += 90_000L
    assert_eq(github_refusal(() => app.start_github_sign_in(late)), None)
    assert_eq(app.github_sign_ins.live.length(), 1)
  })
}

///|
async test "a start that does not finish leaves an older file as it is" {
  with_github_app(async fn(app, github, path) {
    let copy = app.folder.file("setup.before-version-4.json")
    let start = async fn(id : String) {
      app.start_github_enable(view("1"), sam_account, subject(id)).0.to_text()
    }
    // A user who is not linked, a GitHub that does not answer, and a cancel.
    assert_eq(
      github_refusal(() => start("8")),
      Some("Review the GitHub users of your Account again."),
    )
    assert_eq(github.asked, [])
    github.before.val = _ => fail("no network")
    assert_true(github_refusal(() => start("7")) is Some(_))
    assert_eq(app.github_sign_ins.live.length(), 0)
    github.before.val = _ => ()
    app.cancel_github_approval(view("1"), start("7"))
    let handle = app.approve(github, start("7"))
    assert_eq(@fs.read_file(path).text(), version_three())
    assert_false(@fs.exists(copy))
    app.confirm_github_enable(view("1"), handle, sam_account)
    ignore(app.sign_in_with_github(github))
    assert_eq(@fs.read_file(copy).text(), version_three())
    // A later change keeps the copy of the older file.
    app.disable_github_sign_in(sam_account, subject("7"))
    assert_eq(@fs.read_file(copy).text(), version_three())
  })
}
