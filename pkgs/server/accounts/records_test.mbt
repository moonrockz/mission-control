///|
/// Sam, Lee (GitHub 7) and an open offer of GitHub 8 for one Individual.
fn stored() -> @accounts.InstanceRecords raise {
  let person : @accounts.IndividualVersion = {
    id: @accounts.IndividualId(digest('9')),
    revision: @accounts.IndividualRevision(3UL),
  }
  with_lee()
  .issue_invitation(
    account(sam),
    @accounts.InvitationId(digest('f')),
    offer(github("8"), individual=person, value='7'),
    now=at(1L),
  )
  .records()
}

///|
test "records that no change can give do not restore an instance" {
  let good = stored()
  let person = good.invitations[1].offer.individual
  let unknown = account("c")
  fn rule(records : @accounts.InstanceRecords) -> @accounts.RecordsRule? {
    try @accounts.Instance::restore(records) catch {
      InconsistentRecords(rule) => Some(rule)
    } noraise {
      _ => None
    }
  }
  fn change(
    i : Int32,
    edit : (@accounts.KeyRecord) -> @accounts.KeyRecord,
  ) -> @accounts.InstanceRecords {
    {
      ..good,
      methods: good.methods.mapi((j, m) => if i == j { edit(m) } else { m }),
    }
  }
  fn invite(
    i : Int32,
    edit : (@accounts.Invitation) -> @accounts.Invitation,
  ) -> @accounts.InstanceRecords {
    {
      ..good,
      invitations: good.invitations.mapi((j, v) => {
        if i == j {
          edit(v)
        } else {
          v
        }
      }),
    }
  }

  let sam_account = good.accounts[0]
  let lee_account = good.accounts[1]
  let seven = @app.GitHubUserId("7")
  @expect.expect_all(s => {
    s.expect(rule(good)).to_equal(None)
    for
      (records, broken) in (
        [
          ({ ..good, owner: unknown, }, MissingAccount),
          ({ ..good, policy: @accounts.PolicyRevision(0UL), }, WrongPosition),
          (
            { ..good, accounts: [sam_account, lee_account, lee_account], },
            RepeatedRecord,
          ),
          (
            {
              ..good,
              accounts: [
                { ..sam_account, individual: person, },
                { ..lee_account, individual: person, },
              ],
            },
            ClaimedTwice,
          ),
          (
            {
              ..good,
              methods: ReadOnlyArray::from_array(
                [..good.methods, good.methods[0]],
              ),
            },
            RepeatedRecord,
          ),
          (
            change(0, m => { ..m, generation: @accounts.MethodGeneration(0UL), }),
            WrongPosition,
          ),
          (change(0, m => { ..m, binding: SignIn(unknown), }), MissingAccount),
          (change(0, m => { ..m, binding: LinkOnly(unknown), }), MissingAccount),
          (change(0, m => { ..m, binding: LinkOnly(sam_account.id), }), NoWayIn),
          (change(1, m => { ..m, binding: Removed, }), NoWayIn),
          (
            {
              ..good,
              invitations: ReadOnlyArray::from_array(
                [..good.invitations, good.invitations[1]],
              ),
            },
            RepeatedRecord,
          ),
          (
            invite(1, v => { ..v, offer: good.invitations[0].offer, }),
            RepeatedRecord,
          ),
          (invite(1, v => { ..v, issuer: unknown, }), MissingAccount),
          (invite(0, v => { ..v, state: Accepted(unknown), }), MissingAccount),
          (
            invite(0, v => { ..v, state: Accepted(sam_account.id), }),
            RepeatedRecord,
          ),
          (
            invite(1, v => { ..v, state: Accepted(lee_account.id), }),
            RepeatedRecord,
          ),
          // The method of the first offer belongs to Lee now.
          (invite(0, v => { ..v, state: Offered, }), ClaimedTwice),
          (
            invite(1, v => { ..v, generation: @accounts.MethodGeneration(1UL), }),
            WrongPosition,
          ),
          (
            {
              ..good,
              accounts: [sam_account, { ..lee_account, individual: person, }],
            },
            ClaimedTwice,
          ),
          ({ ..good, access: PersonalLaunch, }, NotPersonal),
          (
            {
              ..good,
              access: PersonalLaunch,
              accounts: [sam_account],
              methods: [good.methods[0]],
              invitations: [],
              history: [],
            },
            NotPersonal,
          ),
          (
            {
              ..good,
              grants: [{ account: unknown, right: ManageInvitations, }],
            },
            MissingAccount,
          ),
          (
            { ..good, grants: [good.grants[0], good.grants[0]], },
            RepeatedRecord,
          ),
          (
            {
              ..good,
              registration_revision: @accounts.RegistrationRevision(0UL),
            },
            WrongPosition,
          ),
          (
            {
              ..good,
              registration: { password: false, github: [seven, seven], },
            },
            RepeatedRecord,
          ),
          // Lee has no origin, two origins, or the invitation of someone else.
          ({ ..good, history: [good.history[0]], }, WrongHistory),
          (
            { ..good, history: [{ ..good.history[0], action: Registered, }], },
            WrongHistory,
          ),
          (
            { ..good, history: [good.history[1], good.history[1]], },
            WrongHistory,
          ),
          (
            {
              ..good,
              history: [
                good.history[1],
                { ..good.history[1], action: Registered, },
              ],
            },
            WrongHistory,
          ),
          (
            {
              ..good,
              history: [
                {
                  ..good.history[1],
                  action: InvitationAccepted(good.invitations[1].id),
                },
              ],
            },
            WrongHistory,
          ),
          (
            {
              ..good,
              history: [
                good.history[1],
                { ..good.history[0], action: Registered, },
              ],
            },
            WrongHistory,
          ),
          (
            {
              ..good,
              history: [good.history[1], { ..good.history[0], actor: unknown, }],
            },
            WrongHistory,
          ),
          (
            {
              ..good,
              history: [
                good.history[1],
                {
                  ..good.history[0],
                  action: InvitationWithdrawn(good.invitations[0].id),
                },
              ],
            },
            WrongHistory,
          ),
          (
            {
              ..good,
              history: [
                good.history[1],
                {
                  ..good.history[0],
                  action: InvitationIssued(@accounts.InvitationId(digest('0'))),
                },
              ],
            },
            WrongHistory,
          ),
          (
            {
              ..good,
              access: PersonalLaunch,
              accounts: [sam_account],
              methods: [good.methods[0]],
              invitations: [],
              history: [],
              grants: [],
              registration: { password: true, github: [], },
            },
            NotPersonal,
          ),
        ] : Array[(@accounts.InstanceRecords, @accounts.RecordsRule)]) {
      s.expect(rule(records)).to_equal(Some(broken))
    }
  })
}

///|
test "two offers cannot hold one method in the store" {
  let good = stored()
  let open = good.invitations[1]
  let twin : @accounts.Invitation = {
    ..open,
    id: @accounts.InvitationId(digest('6')),
    offer: {
      ..open.offer,
      digest: @accounts.InvitationDigest(digest('6')),
      individual: None,
    },
  }
  let result = try
    @accounts.Instance::restore({
      ..good,
      invitations: ReadOnlyArray::from_array([..good.invitations, twin]),
    })
  catch {
    InconsistentRecords(rule) => Some(rule)
  } noraise {
    _ => None
  }
  @expect.expect(result).to_equal(Some(ClaimedTwice))
}

///|
test "only the owner of a personal instance confirms an Individual directly" {
  let person : @accounts.IndividualVersion = {
    id: @accounts.IndividualId(digest('9')),
    revision: @accounts.IndividualRevision(3UL),
  }
  let newer = { ..person, revision: @accounts.IndividualRevision(4UL), }
  let other = { ..person, id: @accounts.IndividualId(digest('8')), }
  let personal = @accounts.Instance::personal(
    @accounts.InstanceId(digest('1')),
    account(sam),
  )
  let confirmed = personal.confirm_individual(person)
  let many = shared()
  @expect.expect_all(s => {
    s
    .expect(confirmed.accounts().map(a => a.individual))
    .to_equal([Some(person)])
    s
    .expect(
      (try! confirmed.confirm_individual(newer))
      .accounts()
      .map(a => a.individual),
    )
    .to_equal([Some(newer)])
    s
    .expect(refusal(() => confirmed.confirm_individual(other)))
    .to_equal(Some(IndividualFixed))
    s
    .expect(refusal(() => many.confirm_individual(person)))
    .to_equal(Some(IndividualFixed))
  })
}

///|
test "only an administrator with the right can issue an invitation" {
  let instance = with_lee()
  fn issue(
    instance : @accounts.Instance,
    who : String,
  ) -> @accounts.ChangeError? {
    refusal(() => {
      instance.issue_invitation(
        try! account(who),
        try! @accounts.InvitationId(digest('f')),
        try! offer(try! github("8"), value='7'),
        now=try! at(1L),
      )
    })
  }

  let moved = @accounts.Instance::restore({
    ..instance.records(),
    grants: [
      { account: account(lee), right: ManageInvitations, },
      { account: account(sam), right: ManageRegistration, },
    ],
  })
  @expect.expect_all(s => {
    s.expect(issue(instance, sam)).to_equal(None)
    s.expect(issue(instance, lee)).to_equal(Some(RightMissing))
    s.expect(issue(moved, lee)).to_equal(None)
    s.expect(issue(moved, sam)).to_equal(Some(RightMissing))
  })
}

///|
test "the history cannot say that one user came with the invitation of another" {
  let good = stored()
  let person = good.invitations[1].offer.individual
  let three = @accounts.Instance::restore(good)
    .accept_invitation(
      @accounts.InvitationDigest(digest('7')),
      github("8"),
      account("c"),
      person,
      now=at(2L),
    )
    .records()
  let swapped = three.history.map(event => {
    match event.action {
      InvitationAccepted(id) => {
        let other = three.invitations.iter().find_first(i => i.id != id)
        { ..event, action: InvitationAccepted(other.unwrap().id), }
      }
      _ => event
    }
  })
  let rule = Some(@accounts.Instance::restore({ ..three, history: swapped, })) catch {
    InconsistentRecords(rule) => {
      assert_eq(rule, WrongHistory)
      None
    }
  }
  assert_true(rule is None)
  assert_eq(@accounts.Instance::restore(three).records(), three)
}
