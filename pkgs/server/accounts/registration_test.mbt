///|
/// A shared instance that permits these registrations.
fn opened(
  registration : @accounts.Registration,
  from~ : @accounts.Instance,
) -> @accounts.Instance raise {
  from.commit_registration(
    from.review_registration(account(sam), registration, now=at(0L)),
    caller=account(sam),
    now=at(0L),
  )
}

///|
fn try_register(
  instance : @accounts.Instance,
  key : @accounts.MethodKey,
  started~ : @accounts.Instance = instance,
) -> @accounts.Instance? raise {
  let attempt = started.begin_sign_in(@accounts.ClientId(digest('2')))
  let can = instance.can_register(attempt, key, now=at(1L))
  let next = Some(instance.register(attempt, key, account("c"), now=at(1L))) catch {
    @accounts.RegistrationClosed => None
    err => raise err
  }
  // The offer of a new Account and its creation agree.
  assert_eq(can, next is Some(_))
  next
}

///|
test "registration starts closed, and each way opens on its own" {
  let closed = shared()
  let kim = password("kim")
  let local_only = opened({ password: true, github: [], }, from=closed)
  let seven = opened(
    { password: false, github: [@app.GitHubUserId("7")], },
    from=closed,
  )
  @expect.expect_all(s => {
    for
      (instance, by_password, by_seven, by_eight) in (
        [
          (closed, false, false, false),
          (local_only, true, false, false),
          (seven, false, true, false),
        ] : Array[(@accounts.Instance, Bool, Bool, Bool)]) {
      s
      .expect((try! try_register(instance, kim)) is Some(_))
      .to_equal(by_password)
      s
      .expect((try! try_register(instance, try! github("7"))) is Some(_))
      .to_equal(by_seven)
      s
      .expect((try! try_register(instance, try! github("8"))) is Some(_))
      .to_equal(by_eight)
    }
  })
  // The access policy also has to permit the method.
  let strict = local_only.commit_access(
    local_only.review_access(account(sam), Shared(PasswordOnly), now=at(0L)),
    caller=account(sam),
    now=at(0L),
  )
  let listed = opened(
    { password: true, github: [@app.GitHubUserId("7")], },
    from=strict,
  )
  assert_true(try_register(listed, kim) is Some(_))
  assert_true(try_register(listed, github("7")) is None)
}

///|
test "a new Account has one method, no Individual and no right" {
  let instance = opened({ password: true, github: [], }, from=shared())
  let next = try_register(instance, password("kim")).unwrap()
  let kim = next.account(account("c")).unwrap()
  @expect.expect_all(s => {
    s.expect(kim.individual).to_equal(None)
    s
    .expect(kim.methods.map(m => (m.key, m.sign_in)))
    .to_equal([(try! password("kim"), true)])
    s.expect(next.grants()).to_equal(instance.grants())
    s
    .expect(next.account(try! account(sam)))
    .to_equal(instance.account(try! account(sam)))
  })
}

///|
test "registration never takes a method that an Account or an invitation has" {
  let instance = opened(
    {
      password: true,
      github: [@app.GitHubUserId("7"), @app.GitHubUserId("8")],
    },
    from=with_lee(),
  )
  // Lee signs in with 7. Sam has 8 only as a link.
  let linked = changed(instance, account(sam), github("8"), [Link])
  let invited = instance.issue_invitation(
    account(sam),
    @accounts.InvitationId(digest('f')),
    offer(password("kim"), value='7'),
    now=at(0L),
  )
  @expect.expect_all(s => {
    s
    .expect((try! try_register(linked, try! github("7"))) is None)
    .to_equal(true)
    s
    .expect((try! try_register(linked, try! github("8"))) is None)
    .to_equal(true)
    s
    .expect((try! try_register(linked, try! password("SAM"))) is None)
    .to_equal(true)
    s
    .expect((try! try_register(invited, try! password("kim"))) is None)
    .to_equal(true)
    s
    .expect((try! try_register(instance, try! password("kim"))) is Some(_))
    .to_equal(true)
  })
}

///|
test "a change while a person registers needs a new start" {
  let start = opened({ password: true, github: [], }, from=shared())
  let key = password("kim")
  let same : @accounts.Registration = { password: true, github: [], }
  let policy = start.commit_access(
    start.review_access(account(sam), Shared(PasswordOrGitHub), now=at(0L)),
    caller=account(sam),
    now=at(0L),
  )
  let used = changed(start, account(sam), key, [Link, Remove])
  for next in [opened(same, from=start), policy, used] {
    assert_true(try_register(next, key, started=start) is None)
    assert_true(try_register(next, key) is Some(_))
  }
  // An attempt at a different instance proves nothing here.
  let other = @accounts.Instance::shared(
    @accounts.InstanceId(digest('6')),
    account(sam),
    password("sam"),
    PasswordOrGitHub,
  )
  assert_true(
    try_register(start, key, started=opened(same, from=other)) is None,
  )
}

///|
test "only the administrator who reviewed a change of the registration can finish it" {
  let instance = with_lee()
  let open : @accounts.Registration = { password: true, github: [], }
  let review = instance.review_registration(account(sam), open, now=at(0L))
  let next = instance.commit_registration(
    review,
    caller=account(sam),
    now=at(0L),
  )
  let session = instance.sign_in(
    instance.begin_sign_in(@accounts.ClientId(digest('2'))),
    github("7"),
    @accounts.UserSessionId(digest('c')),
    server=@accounts.ServerRunId(digest('3')),
  )
  let personal = @accounts.Instance::personal(
    @accounts.InstanceId(digest('1')),
    account(sam),
  )
  fn finish(
    instance : @accounts.Instance,
    who : String,
  ) -> @accounts.ChangeError? {
    refusal(() => {
      instance.commit_registration(
        review,
        caller=try! account(who),
        now=try! at(0L),
      )
    })
  }
  fn begin(
    instance : @accounts.Instance,
    who : String,
  ) -> @accounts.ChangeError? {
    refusal(() => {
      ignore(
        instance.review_registration(try! account(who), open, now=try! at(0L)),
      )
      instance
    })
  }

  @expect.expect_all(s => {
    s.expect(begin(instance, lee)).to_equal(Some(RightMissing))
    s.expect(begin(personal, sam)).to_equal(Some(RightMissing))
    s.expect(finish(instance, lee)).to_equal(Some(StaleReview))
    s.expect(finish(next, sam)).to_equal(Some(StaleReview))
    s.expect(next.registration()).to_equal(open)
  })
  // Nobody is signed out.
  assert_eq(
    next.caller(
      session,
      client=@accounts.ClientId(digest('2')),
      server=@accounts.ServerRunId(digest('3')),
    ),
    account(lee),
  )
}

///|
test "the list of GitHub users keeps each user once" {
  let seven = @app.GitHubUserId("7")
  let next = opened({ password: false, github: [seven, seven], }, from=shared())
  assert_eq(next.registration().github, [seven])
  assert_eq(@accounts.Instance::restore(next.records()), next)
}

///|
test "a registration never replaces an Account, and it can use the login of an expired invitation" {
  let instance = opened({ password: true, github: [], }, from=with_lee())
  let attempt = instance.begin_sign_in(@accounts.ClientId(digest('2')))
  assert_eq(
    refusal(() => {
      instance.register(
        attempt,
        try! password("kim"),
        try! account(lee),
        now=try! at(1L),
      )
    }),
    Some(RegistrationClosed),
  )
  let invited = instance.issue_invitation(
    account(sam),
    @accounts.InvitationId(digest('f')),
    offer(password("kim"), value='7'),
    now=at(0L),
  )
  let attempt = invited.begin_sign_in(@accounts.ClientId(digest('2')))
  let can = ms => {
    invited.can_register(attempt, try! password("kim"), now=try! at(ms))
  }
  assert_eq((can(99L), can(100L)), (false, true))
}
