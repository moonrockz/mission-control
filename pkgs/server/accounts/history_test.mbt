///|
/// The events of an instance after the start of `shared`.
fn events(
  instance : @accounts.Instance,
) -> ReadOnlyArray[(Int64, @app.AccountId, @accounts.InstanceAction)] {
  instance.history().map(e => (e.at.to_int64(), e.actor, e.action))
}

///|
test "each saved change leaves one event with its actor and time" {
  let sam = account(sam)
  let kim = account("c")
  let gone = @accounts.InvitationId(digest('e'))
  let used = @accounts.InvitationId(digest('f'))
  let start = shared()
  assert_eq(start.history(), [])
  let invited = start
    .issue_invitation(sam, gone, offer(password("ann"), value='6'), now=at(1L))
    .withdraw_invitation(sam, gone, now=at(2L))
    .issue_invitation(sam, used, offer(github("7"), value='7'), now=at(3L))
    .accept_invitation(
      @accounts.InvitationDigest(digest('7')),
      github("7"),
      account(lee),
      None,
      now=at(4L),
    )
  let open = invited.commit_registration(
    invited.review_registration(
      sam,
      { password: true, github: [], },
      now=at(5L),
    ),
    caller=sam,
    now=at(5L),
  )
  let joined = open.register(
    open.begin_sign_in(@accounts.ClientId(digest('2'))),
    password("kim"),
    kim,
    now=at(6L),
  )
  let strict = joined.commit_access(
    joined.review_access(sam, Shared(PasswordOrGitHub), now=at(7L)),
    caller=sam,
    now=at(7L),
  )
  let end = strict.commit_method(
    strict.review_method(kim, github("9"), Link, now=at(8L)),
    caller=kim,
    now=at(8L),
  )
  assert_eq(events(end), [
    (1L, sam, InvitationIssued(gone)),
    (2L, sam, InvitationWithdrawn(gone)),
    (3L, sam, InvitationIssued(used)),
    (4L, account(lee), InvitationAccepted(used)),
    (5L, sam, RegistrationChanged),
    (6L, kim, Registered),
    (7L, sam, AccessChanged),
    (8L, kim, MethodChanged(Link)),
  ])
  // The history shows no private value and no login.
  let text = @debug.to_string(end.history())
  for secret in [digest('6'), digest('7'), "ann", "kim"] {
    assert_false(text.contains(secret))
  }
}

///|
test "only an administrator can withdraw an invitation or change the access policy" {
  let id = @accounts.InvitationId(digest('f'))
  let instance = with_lee().issue_invitation(
    account(sam),
    id,
    offer(github("8"), value='7'),
    now=at(0L),
  )
  let review = instance.review_access(
    account(sam),
    Shared(PasswordOrGitHub),
    now=at(0L),
  )
  let personal = @accounts.Instance::personal(
    @accounts.InstanceId(digest('1')),
    account(sam),
  )
  fn change(
    instance : @accounts.Instance,
    who : String,
    access : @accounts.InstanceAccess,
  ) -> @accounts.ChangeError? {
    refusal(() => {
      ignore(instance.review_access(try! account(who), access, now=try! at(0L)))
      instance
    })
  }

  @expect.expect_all(s => {
    s
    .expect(
      refusal(() => {
        instance.withdraw_invitation(try! account(lee), id, now=try! at(0L))
      }),
    )
    .to_equal(Some(RightMissing))
    s
    .expect(change(instance, lee, Shared(PasswordOrGitHub)))
    .to_equal(Some(RightMissing))
    s.expect(change(personal, sam, PersonalLaunch)).to_equal(None)
    s.expect(change(personal, lee, PersonalLaunch)).to_equal(Some(RightMissing))
    s
    .expect(
      refusal(() => {
        instance.commit_access(
          review,
          caller=try! account(lee),
          now=try! at(0L),
        )
      }),
    )
    .to_equal(Some(StaleReview))
  })
}

///|
test "a refused removal of a method leaves one event" {
  let start = with_lee()
  let before = start.history().length()
  let once = start.refuse_method(account(lee), Remove, now=at(5L))
  guard once.history().iter().drop(before).to_array() is [event] else {
    fail("expected one event")
  }
  assert_eq(event, {
    at: at(5L),
    actor: account(lee),
    action: MethodChanged(Remove),
    result: Refused,
  })
  // Nothing else changed, and the file can be read again.
  assert_eq({ ..once.records(), history: start.history(), }, start.records())
  assert_true(@accounts.Instance::restore(once.records()) == once)
  // A repeat adds nothing. Another change or another user does.
  let same = once.refuse_method(account(lee), Remove, now=at(6L))
  assert_true(same == once)
  let other = once.refuse_method(account(sam), Remove, now=at(6L))
  let same = other.refuse_method(account(lee), Remove, now=at(7L))
  assert_true(same == other)
  let more = other.refuse_method(account(lee), DisableSignIn, now=at(7L))
  assert_eq(more.history().length(), before + 3)
  assert_eq(
    refusal(() => {
      start.refuse_method(try! account("c"), Remove, now=try! at(5L))
    }),
    Some(UnknownAccount),
  )
}
