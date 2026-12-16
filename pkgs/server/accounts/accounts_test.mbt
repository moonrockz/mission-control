///|
fn digest(c : Char) -> String {
  c.to_string().repeat(64)
}

///|
fn at(ms : Int64) -> @app.UnixMillis raise {
  @app.UnixMillis(ms)
}

///|
fn github(id : String) -> @accounts.MethodKey raise {
  GitHub(@app.GitHubUserId(id))
}

///|
fn password(login : String) -> @accounts.MethodKey raise {
  Password(@accounts.LocalLogin(login))
}

///|
let sam : String = "a"

///|
let lee : String = "b"

///|
fn account(c : String) -> @app.AccountId raise {
  @app.AccountId(c.repeat(64))
}

///|
fn shared() -> @accounts.Instance raise {
  @accounts.Instance::shared(
    @accounts.InstanceId(digest('1')),
    account(sam),
    password("sam"),
    PasswordOrGitHub,
  )
}

///|
fn offer(
  key : @accounts.MethodKey,
  individual? : @accounts.IndividualVersion,
  value~ : Char = 'd',
) -> @accounts.InvitationOffer raise {
  {
    digest: @accounts.InvitationDigest(digest(value)),
    key,
    individual,
    expires: at(100L),
  }
}

///|
/// Run one reviewed change with no change between the review and the commit.
fn changed(
  instance : @accounts.Instance,
  who : @app.AccountId,
  key : @accounts.MethodKey,
  steps : ArrayView[@accounts.MethodChange],
) -> @accounts.Instance raise {
  let mut next = instance
  for step in steps {
    next = next.commit_method(
      next.review_method(who, key, step, now=at(0L)),
      now=at(0L),
    )
  }
  next
}

///|
fn refusal(
  run : () -> @accounts.Instance raise @accounts.ChangeError,
) -> @accounts.ChangeError? {
  try run() catch {
    err => Some(err)
  } noraise {
    _ => None
  }
}

///|
/// The shared instance with Lee, who joined with GitHub subject 7.
fn with_lee() -> @accounts.Instance raise {
  shared()
  .issue_invitation(
    account(sam),
    @accounts.InvitationId(digest('e')),
    offer(github("7")),
    now=at(0L),
  )
  .accept_invitation(
    @accounts.InvitationDigest(digest('d')),
    github("7"),
    account(lee),
    None,
    now=at(1L),
  )
}

///|
test "each identifier accepts only 64 lower-case hexadecimal digits" {
  let bad = ["", "a".repeat(63), "a".repeat(65), "A".repeat(64), "g".repeat(64)]
  @expect.expect_all(s => {
    for text in bad {
      let error = try @accounts.InstanceId(text) catch {
        err => Some(err)
      } noraise {
        _ => None
      }
      s.expect(error).to_equal(Some(InvalidIdentifier(Instance)))
    }
    s
    .expect(try! @accounts.InvitationId("0f".repeat(32)).to_string())
    .to_equal("0f".repeat(32))
  })
}

///|
test "a local login has one canonical form and names the broken rule" {
  fn rule(text : String) -> @accounts.LocalLoginRule? {
    try @accounts.LocalLogin(text) catch {
      InvalidLocalLogin(rule) => Some(rule)
    } noraise {
      _ => None
    }
  }

  @expect.expect_all(s => {
    s.expect(rule("")).to_equal(Some(Length))
    s.expect(rule("l".repeat(64))).to_equal(None)
    s.expect(rule("l".repeat(65))).to_equal(Some(Length))
    s.expect(rule("-lee")).to_equal(Some(Start))
    s.expect(rule(".lee")).to_equal(Some(Start))
    s.expect(rule("7lee.o_k-")).to_equal(None)
    s.expect(rule("lee smith")).to_equal(Some(Character))
    s.expect(rule("lee@example.com")).to_equal(Some(Character))
    // A Cyrillic letter that looks like the ASCII letter e.
    s.expect(rule("l\u{0435}e")).to_equal(Some(Character))
    s
    .expect(try! @accounts.LocalLogin("LEE"))
    .to_equal(try! @accounts.LocalLogin("lee"))
  })
}

///|
test "diagnostics do not show an invitation digest or a session reference" {
  let session = try! @accounts.Instance::personal(
    @accounts.InstanceId(digest('1')),
    account(sam),
  ).open_launch(
    @accounts.ClientId(digest('2')),
    @accounts.UserSessionId(digest('c')),
    server=@accounts.ServerRunId(digest('3')),
  )
  let text = @debug.to_string(session) +
    @debug.to_string(try! offer(password("lee")))
  @expect.expect_all(s => {
    s.expect(text.contains(digest('c'))).to_equal(false)
    s.expect(text.contains(digest('d'))).to_equal(false)
  })
}

///|
test "a personal instance works without a method and can require sign-in later" {
  let start = @accounts.Instance::personal(
    @accounts.InstanceId(digest('1')),
    account(sam),
  )
  let client = @accounts.ClientId(digest('2'))
  let server = @accounts.ServerRunId(digest('3'))
  let launch = start.open_launch(
    client,
    @accounts.UserSessionId(digest('c')),
    server~,
  )
  let linked = changed(start, account(sam), github("7"), [Link])
  let ready = changed(linked, account(sam), github("7"), [EnableSignIn])
  let explicit = ready.commit_access(
    ready.review_access(PersonalSignIn(GitHubOnly)),
  )
  fn ends(instance : @accounts.Instance) -> Bool {
    try instance.caller(launch, client~, server~) catch {
      SessionEnded => true
    } noraise {
      _ => false
    }
  }

  @expect.expect_all(s => {
    s.expect(ends(ready)).to_equal(false)
    s.expect(ends(explicit)).to_equal(true)
    // A link alone does not permit sign-in, so it cannot be the only way in.
    s
    .expect(
      refusal(() => {
        linked.commit_access(linked.review_access(PersonalSignIn(GitHubOnly)))
      }),
    )
    .to_equal(Some(LastMethod))
    s
    .expect(
      refusal(() => {
        ready.commit_access(ready.review_access(PersonalSignIn(PasswordOnly)))
      }),
    )
    .to_equal(Some(LastMethod))
    s
    .expect(
      refusal(() => ready.commit_access(ready.review_access(Shared(GitHubOnly)))),
    )
    .to_equal(Some(ModeFixed))
    s
    .expect(
      refusal(() => {
        explicit.commit_method(
          explicit.review_method(
            try! account(sam),
            try! github("7"),
            DisableSignIn,
            now=try! at(0L),
          ),
          now=try! at(0L),
        )
      }),
    )
    .to_equal(Some(LastMethod))
    s
    .expect(
      try
        explicit.open_launch(
          client,
          try! @accounts.UserSessionId(digest('c')),
          server~,
        )
      catch {
        SignInRefused => true
      } noraise {
        _ => false
      },
    )
    .to_equal(true)
  })
}

///|
test "two clients cannot remove the last two methods" {
  let both = changed(with_lee(), account(lee), password("lee"), [
    Link,
    EnableSignIn,
  ])
  let first = both.review_method(
    account(lee),
    password("lee"),
    Remove,
    now=at(0L),
  )
  let second = both.review_method(account(lee), github("7"), Remove, now=at(0L))
  let after = both.commit_method(first, now=at(0L))
  @expect.expect_all(s => {
    s
    .expect(refusal(() => after.commit_method(second, now=try! at(0L))))
    .to_equal(Some(LastMethod))
    s
    .expect(after.account(try! account(lee)).unwrap().methods.map(m => m.key))
    .to_equal([try! github("7")])
  })
}

///|
test "a method of one Account is closed to every other Account" {
  let instance = with_lee()
  fn by_sam(change : @accounts.MethodChange) -> @accounts.ChangeError? {
    refusal(() => {
      ignore(
        instance.review_method(
          try! account(sam),
          try! github("7"),
          change,
          now=try! at(0L),
        ),
      )
      instance
    })
  }

  @expect.expect_all(s => {
    s.expect(by_sam(Link)).to_equal(Some(MethodTaken))
    s.expect(by_sam(EnableSignIn)).to_equal(Some(MethodMissing))
    s.expect(by_sam(DisableSignIn)).to_equal(Some(MethodMissing))
    s.expect(by_sam(Replace)).to_equal(Some(MethodMissing))
    s.expect(by_sam(Remove)).to_equal(Some(MethodMissing))
  })
}

///|
test "an approval cannot outlive a disabled method" {
  let start = changed(with_lee(), account(lee), password("lee"), [
    Link,
    EnableSignIn,
  ])
  let client = @accounts.ClientId(digest('2'))
  let server = @accounts.ServerRunId(digest('3'))
  let id = @accounts.UserSessionId(digest('c'))
  let attempt = start.begin_sign_in(client)
  let session = start.sign_in(attempt, github("7"), id, server~)
  let again = changed(start, account(lee), github("7"), [
    DisableSignIn,
    EnableSignIn,
  ])
  fn signs_in(
    instance : @accounts.Instance,
    attempt : @accounts.SignInAttempt,
    key : @accounts.MethodKey,
  ) -> Bool {
    try instance.sign_in(attempt, key, id, server~) catch {
      SignInRefused => false
    } noraise {
      _ => true
    }
  }
  fn ended(
    instance : @accounts.Instance,
    client : @accounts.ClientId,
    server : @accounts.ServerRunId,
  ) -> Bool {
    try instance.caller(session, client~, server~) catch {
      SessionEnded => true
    } noraise {
      _ => false
    }
  }

  let other = @accounts.ClientId(digest('4'))
  let restarted = @accounts.ServerRunId(digest('5'))
  @expect.expect_all(s => {
    s.expect(start.caller(session, client~, server~)).to_equal(account(lee))
    s.expect(ended(start, other, server)).to_equal(true)
    s.expect(ended(start, client, restarted)).to_equal(true)
    s.expect(ended(again, client, server)).to_equal(true)
    s.expect(signs_in(again, attempt, try! github("7"))).to_equal(false)
    s
    .expect(signs_in(again, again.begin_sign_in(client), try! github("7")))
    .to_equal(true)
    s.expect(signs_in(start, attempt, try! github("8"))).to_equal(false)
  })
}

///|
test "an invitation needs its exact terms and gives one Account" {
  let person : @accounts.IndividualVersion = {
    id: @accounts.IndividualId(digest('9')),
    revision: @accounts.IndividualRevision(3UL),
  }
  let newer = { ..person, revision: @accounts.IndividualRevision(4UL), }
  let value = @accounts.InvitationDigest(digest('d'))
  let id = @accounts.InvitationId(digest('e'))
  let open = shared().issue_invitation(
    account(sam),
    id,
    offer(password("lee"), individual=person),
    now=at(0L),
  )
  fn accept(
    instance : @accounts.Instance,
    value : @accounts.InvitationDigest,
    key : @accounts.MethodKey,
    who : @app.AccountId,
    individual : @accounts.IndividualVersion?,
    ms : Int64,
  ) -> @accounts.ChangeError? {
    refusal(() => {
      instance.accept_invitation(value, key, who, individual, now=try! at(ms))
    })
  }

  let lee_key = password("lee")
  let lee_id = account(lee)
  let joined = open.accept_invitation(
    value,
    lee_key,
    lee_id,
    Some(person),
    now=at(99L),
  )
  let closed = Some(@accounts.InvitationClosed)
  let unknown = @accounts.InvitationDigest(digest('f'))
  let withdrawn = open.withdraw_invitation(id, now=at(1L))
  @expect.expect_all(s => {
    s
    .expect(accept(open, unknown, lee_key, lee_id, Some(person), 1L))
    .to_equal(closed)
    s
    .expect(accept(open, value, try! password("eve"), lee_id, Some(person), 1L))
    .to_equal(closed)
    s
    .expect(accept(open, value, lee_key, lee_id, Some(newer), 1L))
    .to_equal(closed)
    s.expect(accept(open, value, lee_key, lee_id, None, 1L)).to_equal(closed)
    s
    .expect(accept(open, value, lee_key, lee_id, Some(person), 100L))
    .to_equal(closed)
    s
    .expect(accept(open, value, lee_key, try! account(sam), Some(person), 1L))
    .to_equal(closed)
    s
    .expect(accept(withdrawn, value, lee_key, lee_id, Some(person), 1L))
    .to_equal(closed)
    s
    .expect(accept(joined, value, lee_key, try! account("c"), Some(person), 1L))
    .to_equal(closed)
    s.expect(joined.accounts().length()).to_equal(2)
    s
    .expect(joined.account(lee_id).unwrap().individual)
    .to_equal(Some(person.id))
    s.expect(joined.invitations()[0].state).to_equal(Accepted(lee_id))
    s
    .expect(refusal(() => joined.withdraw_invitation(id, now=try! at(1L))))
    .to_equal(closed)
  })
}

///|
test "an open offer holds its method and its Individual" {
  let person : @accounts.IndividualVersion = {
    id: @accounts.IndividualId(digest('9')),
    revision: @accounts.IndividualRevision(3UL),
  }
  let open = shared().issue_invitation(
    account(sam),
    @accounts.InvitationId(digest('e')),
    offer(github("7"), individual=person),
    now=at(0L),
  )
  fn link(ms : Int64) -> @accounts.ChangeError? {
    refusal(() => {
      let now = try! at(ms)
      open.commit_method(
        open.review_method(try! account(sam), try! github("7"), Link, now~),
        now~,
      )
    })
  }
  fn issue(
    id : Char,
    terms : @accounts.InvitationOffer,
  ) -> @accounts.ChangeError? {
    refusal(() => {
      open.issue_invitation(
        try! account(sam),
        try! @accounts.InvitationId(digest(id)),
        terms,
        now=try! at(1L),
      )
    })
  }

  @expect.expect_all(s => {
    s.expect(link(99L)).to_equal(Some(MethodTaken))
    s.expect(link(100L)).to_equal(None)
    s
    .expect(issue('f', try! offer(github("7"), value='7')))
    .to_equal(Some(MethodTaken))
    s
    .expect(issue('f', try! offer(password("sam"), value='7')))
    .to_equal(Some(MethodTaken))
    s
    .expect(issue('f', try! offer(github("8"), individual=person, value='7')))
    .to_equal(Some(OfferNotPermitted))
    s
    .expect(issue('f', try! offer(github("8"))))
    .to_equal(Some(OfferNotPermitted))
    s
    .expect(issue('e', try! offer(github("8"), value='7')))
    .to_equal(Some(OfferNotPermitted))
    s.expect(issue('f', try! offer(github("8"), value='7'))).to_equal(None)
  })
}

///|
test "a personal instance issues no invitation" {
  let personal = @accounts.Instance::personal(
    @accounts.InstanceId(digest('1')),
    account(sam),
  )
  @expect.expect(
    refusal(() => {
      personal.issue_invitation(
        try! account(sam),
        try! @accounts.InvitationId(digest('e')),
        try! offer(github("7")),
        now=try! at(0L),
      )
    }),
  ).to_equal(Some(OfferNotPermitted))
}

///|
test "an expired offer stays harmless when the clock moves back" {
  let person : @accounts.IndividualVersion = {
    id: @accounts.IndividualId(digest('9')),
    revision: @accounts.IndividualRevision(3UL),
  }
  let open = shared().issue_invitation(
    account(sam),
    @accounts.InvitationId(digest('e')),
    offer(github("7"), individual=person),
    now=at(0L),
  )
  // The offer expires at 100. Sam then links the subject.
  let linked = open.commit_method(
    open.review_method(account(sam), github("7"), Link, now=at(100L)),
    now=at(100L),
  )
  // In the other history, a second person joins as the same Individual.
  let claimed = open
    .issue_invitation(
      account(sam),
      @accounts.InvitationId(digest('f')),
      {
        ..offer(password("lee"), individual=person, value='7'),
        expires: at(200L),
      },
      now=at(100L),
    )
    .accept_invitation(
      @accounts.InvitationDigest(digest('7')),
      password("lee"),
      account(lee),
      Some(person),
      now=at(101L),
    )
  fn late(instance : @accounts.Instance) -> @accounts.ChangeError? {
    refusal(() => {
      instance.accept_invitation(
        try! @accounts.InvitationDigest(digest('d')),
        try! github("7"),
        try! account("c"),
        Some(person),
        now=try! at(99L),
      )
    })
  }

  @expect.expect_all(s => {
    s.expect(late(open)).to_equal(None)
    s.expect(late(linked)).to_equal(Some(InvitationClosed))
    s.expect(late(claimed)).to_equal(Some(InvitationClosed))
  })
}
