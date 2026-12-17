///|
/// An app with a GitHub link that can sign in, a password and a clock that the
/// test moves by minutes.
async fn with_session_app(
  run : async (App, FakeGitHub, (Int64) -> Unit) -> Unit,
) -> Unit {
  with_case(async fn(case) {
    write_private(case.app.folder.file("setup.json"), version_three())
    let clock = Ref(5_000_000L)
    let now = () => try! @app.UnixMillis(clock.val)
    with_setup_app(case, now~, async fn(app) {
      let github = FakeGitHub(app)
      app.enable_github(github, "7")
      assert_eq(app.password_refusal("sam", passphrase), None)
      run(app, github, minutes => clock.val += minutes * 60_000L)
    })
  })
}

///|
async test "a sign-in ends after 30 idle minutes or 12 hours, and a poll does not renew it" {
  with_session_app(async fn(app, _, wait) {
    let polled = app.sign_in_with_password(view("1"), "sam", passphrase)
    wait(29L)
    assert_eq(app.account_of(polled), Some(sam_account))
    wait(1L)
    assert_eq(app.account_of(polled, by=Person), None)
    let active = app.sign_in_with_password(view("1"), "sam", passphrase)
    for _ in 0..<35 {
      wait(20L)
      assert_eq(app.account_of(active, by=Person), Some(sam_account))
    }
    wait(20L)
    assert_eq(app.account_of(active, by=Person), None)
  })
}

///|
async test "sign-out ends one client and cancels what it waits for" {
  with_session_app(async fn(app, github, _) {
    let browser = app.sign_in_with_password(view("1"), "sam", passphrase)
    let cli = app.sign_in_with_password(view("2"), "sam", passphrase)
    let approval = app.approve_sign_in(github)
    let other = app.approve_sign_in(github, client="2")
    app.sign_out(view("1"))
    assert_eq(app.account_of(browser), None)
    assert_eq(app.account_of(cli), Some(sam_account))
    assert_eq(
      github_refusal(() => app.confirm_github_sign_in(view("1"), approval)),
      Some(GITHUB_ENDED),
    )
    // The other client can still finish, and its new session replaces the old.
    let next = app.confirm_github_sign_in(view("2"), other)
    assert_eq(app.account_of(cli), None)
    assert_eq(app.account_of(next), Some(sam_account))
  })
}

///|
async test "a new sign-in cancels the approval of the earlier user of the client" {
  with_session_app(async fn(app, github, _) {
    let approval = app.approve_sign_in(github)
    // A wrong password changes nothing.
    assert_eq(
      app.sign_in_refusal("sam", other_passphrase),
      Some(SIGN_IN_REFUSED),
    )
    assert_eq(app.github_sign_ins.live.length(), 1)
    ignore(app.sign_in_with_password(view("1"), "sam", passphrase))
    assert_eq(
      github_refusal(() => app.confirm_github_sign_in(view("1"), approval)),
      Some(GITHUB_ENDED),
    )
  })
}

///|
async test "a saved change of a method ends its sessions at once" {
  with_session_app(async fn(app, github, _) {
    let password = app.sign_in_with_password(view("1"), "sam", passphrase)
    let user = app.sign_in_with_github(github, client="2")
    ignore(app.approve_sign_in(github))
    let waits = client => app.github_sign_ins.live.contains(client)
    assert_true(waits(view("1")))
    app.remove_password(@accounts.LocalLogin("sam"))
    // No request came in between, so the save itself cancelled the approval.
    assert_false(waits(view("1")))
    assert_eq(app.account_of(password), None)
    assert_eq(app.account_of(user), Some(sam_account))
  })
}

///|
async test "a session that the clock ended cancels what its client waits for" {
  with_session_app(async fn(app, github, wait) {
    let old = app.sign_in_with_password(view("1"), "sam", passphrase)
    ignore(app.approve_sign_in(github))
    ignore(app.approve_sign_in(github, client="2"))
    wait(30L)
    assert_eq(app.account_of(old, by=Person), None)
    assert_false(app.github_sign_ins.live.contains(view("1")))
    assert_true(app.github_sign_ins.live.contains(view("2")))
  })
}

///|
async test "a restart ends each session" {
  with_case(async fn(case) {
    let old = Ref(None)
    with_setup_app(case, async fn(app) {
      assert_eq(app.password_refusal("sam", passphrase), None)
      old.val = Some(app.sign_in_with_password(view("1"), "sam", passphrase))
    })
    with_setup_app(case, async fn(app) {
      let old = old.val.unwrap()
      assert_eq(app.account_of(old), None)
      let next = app.sign_in_with_password(view("1"), "sam", passphrase)
      assert_true(app.account_of(next) is Some(_))
      assert_eq(app.account_of(old), None)
    })
  })
}

///|
async test "a sign-in on one client cancels what a timed-out client waits for" {
  with_session_app(async fn(app, github, wait) {
    let first = app.sign_in_with_password(view("1"), "sam", passphrase)
    wait(25L)
    ignore(app.approve_sign_in(github))
    assert_true(app.github_sign_ins.live.contains(view("1")))
    wait(5L)
    ignore(app.sign_in_with_password(view("2"), "sam", passphrase))
    assert_false(app.github_sign_ins.live.contains(view("1")))
    assert_eq(app.account_of(first), None)
  })
}
