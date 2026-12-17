///|
/// The shared instance of Sam and Lee, and a clock that the test moves.
async fn with_invitations(
  run : (App, StoredSetup, Ref[Int64]) -> Unit raise,
) -> Unit {
  with_case(async fn(case) {
    let stored = shared_by_two(case).parse()
    let clock = Ref(5_000_000L)
    let app = {
      ..case.app,
      now: () => try! @app.UnixMillis(clock.val),
      random: @env.rand,
    }
    run(app, stored, clock)
  })
}

///|
fn login_key(login : String) -> @accounts.MethodKey raise {
  Password(@accounts.LocalLogin(login))
}

///|
fn App::invited(
  self : App,
  stored : StoredSetup,
  key : @accounts.MethodKey,
  person? : @app.Party,
) -> (StoredSetup, IssuedInvitation) raise {
  let review = stored.review_invitation(sam_account, key, person?)
  self.invite(stored, review, caller=sam_account)
}

///|
fn[T] invite_refusal(run : () -> T raise) -> String raise {
  try run() catch {
    Refusal(text) => text
    err => raise err
  } noraise {
    _ => "accepted"
  }
}

///|
fn StoredSetup::proof(self : StoredSetup, login : String) -> JoinProof raise {
  guard self.verifier(@accounts.LocalLogin("lee")) is Some(verifier) else {
    fail("expected a verifier")
  }
  Password(@accounts.LocalLogin(login), verifier)
}

///|
/// The state after a save and a restart.
fn StoredSetup::reopened(
  self : StoredSetup,
  viewer? : @app.AccountId,
) -> StoredSetup raise {
  let text = ToJson::to_json(SetupEnvelope::of(self.state(), self)).stringify()
  let file : SetupEnvelope = @json.from_json(@json.parse(text))
  file.parse(viewer?)
}

///|
async test "the private value of an invitation is nowhere in the saved instance" {
  with_invitations((app, stored, _) => {
    let (offered, issued) = app.invited(stored, login_key("kim"))
    let value = issued.value.to_text()
    assert_eq(value.length(), 43)
    let state = offered.state()
    let file = ToJson::to_json(SetupEnvelope::of(state, offered)).stringify()
    assert_false(file.contains(value))
    let log = @debug.to_string(state.instance.records())
    assert_false(log.contains(value))
    guard invitation_digest(state.instance.id(), value) is Some(digest) else {
      fail("expected a digest")
    }
    assert_true(file.contains(digest.to_string()))
    assert_false(log.contains(digest.to_string()))
    // The history tells an issue from a withdrawal, and gives only the ID.
    let after = state.instance.withdraw_invitation(
      sam_account,
      issued.id,
      now=(app.now)(),
    )
    let added = after
      .history()
      .iter()
      .drop(stored.state().instance.history().length())
      .map(e => (e.actor, e.action))
      .to_array()
    assert_eq(added, [
      (sam_account, InvitationIssued(issued.id)),
      (sam_account, InvitationWithdrawn(issued.id)),
    ])
    // Two invitations never have the same value.
    let (_, second) = app.invited(offered, login_key("pat"))
    assert_true(second.value != issued.value && second.id != issued.id)
  })
}

///|
async test "a value opens one instance and only as it was given" {
  with_invitations((app, stored, clock) => {
    let (offered, issued) = app.invited(stored, login_key("kim"))
    let offered = offered.reopened()
    let value = issued.value.to_text()
    let open = (view : StoredSetup, typed : String) => {
      invite_refusal(() => view.invitation(typed, now=(app.now)()))
    }
    for typed in [value, " \{value}\r\n"] {
      let (_, key) = offered.invitation(typed, now=(app.now)())
      assert_eq(key, login_key("kim"))
    }
    let changed = (if value.has_prefix("A") { "B" } else { "A" }) +
      value[1:].to_owned()
    for typed in ["", changed, value + "=", issued.id.to_string()] {
      assert_eq(open(offered, typed), INVITATION_REFUSED)
    }
    // The same records under the identity of another instance.
    let state = offered.state()
    let other = {
      ..offered,
      owner: Recorded({
        ..state,
        instance: @accounts.Instance::restore({
          ..state.instance.records(),
          id: @accounts.InstanceId("7".repeat(64)),
        }),
      }),
    }
    assert_eq(open(other, value), INVITATION_REFUSED)
    // The last moment of the 24 hours, and the first one after them.
    clock.val += INVITATION_LIFETIME - 1L
    assert_eq(open(offered, value), "accepted")
    clock.val += 1L
    assert_eq(open(offered, value), INVITATION_REFUSED)
    let (digest, _) = offered.invitation(value, now=issued_at())
    assert_eq(
      invite_refusal(() => {
        app.join(offered, Invited(digest), offered.proof("kim"))
      }),
      INVITATION_REFUSED,
    )
  })
}

///|
fn issued_at() -> @app.UnixMillis raise {
  @app.UnixMillis(5_000_000L)
}

///|
async test "Kim joins one time with a local invitation and their own Individual" {
  with_invitations((app, stored, _) => {
    let (offered, issued) = app.invited(
      stored,
      login_key("kim"),
      person=person("Kim"),
    )
    let offered = offered.reopened()
    let now = (app.now)()
    let (digest, key) = offered.invitation(issued.value.to_text(), now~)
    assert_eq(offered.invited_person(digest, key, now~), Some(person("Kim")))
    // Another login cannot use the value.
    for other in [login_key("lee"), login_key("pat"), GitHub(subject("20"))] {
      assert_eq(
        invite_refusal(() => offered.invited_person(digest, other, now~)),
        INVITATION_REFUSED,
      )
    }
    assert_eq(
      invite_refusal(() => {
        app.join(offered, Invited(digest), offered.proof("pat"))
      }),
      INVITATION_REFUSED,
    )
    let (joined, kim) = app.join(offered, Invited(digest), offered.proof("kim"))
    let view = joined.reopened(viewer=kim)
    assert_eq(view.state().person(), Some(person("Kim")))
    assert_eq(view.passwords.keys().map(l => l.to_string()).to_array(), ["kim"])
    assert_eq(view.data.records, stored.data.records)
    assert_eq(view.data.persona, None)
    assert_true(view.state().instance.grants().all(g => g.account != kim))
    // Sam and Lee keep their facts.
    assert_eq(joined.reopened().data, stored.data)
    assert_eq(
      joined.reopened(viewer=lee_account).data,
      stored.reopened(viewer=lee_account).data,
    )
    // A repeated request does not create a second Account.
    assert_eq(
      invite_refusal(() => {
        app.join(joined, Invited(digest), offered.proof("kim"))
      }),
      INVITATION_REFUSED,
    )
    assert_eq(
      invite_refusal(() => joined.invitation(issued.value.to_text(), now~)),
      INVITATION_REFUSED,
    )
  })
}

///|
async test "a changed or withdrawn invitation admits nobody" {
  with_invitations((app, stored, _) => {
    let (offered, issued) = app.invited(
      stored,
      login_key("kim"),
      person=person("Kim"),
    )
    let now = (app.now)()
    let (digest, key) = offered.invitation(issued.value.to_text(), now~)
    let refused = (latest : StoredSetup) => {
      assert_eq(
        invite_refusal(() => {
          app.join(latest, Invited(digest), stored.proof("kim"))
        }),
        INVITATION_REFUSED,
      )
      assert_eq(
        invite_refusal(() => latest.invited_person(digest, key, now~)),
        INVITATION_REFUSED,
      )
    }
    let state = offered.state()
    // Sam offered the earlier version of the Individual.
    let data = @core.apply_setup(
      offered.data,
      Record({
        party: person("Kim"),
        relation: Some(
          MemberOf({ kind: Team, name: "Rovers", identifier: None, }),
        ),
      }),
    )
    let state_after = app.record_change(state, offered.data, data, None)
    refused({ ..offered, data, owner: Recorded(state_after), }.reopened())
    let instance = state.instance.withdraw_invitation(
      sam_account,
      issued.id,
      now~,
    )
    refused({ ..offered, owner: Recorded({ ..state, instance, }), }.reopened())
  })
}

///|
async test "a GitHub invitation admits only its GitHub user" {
  with_invitations((app, stored, _) => {
    let (offered, issued) = app.invited(
      stored,
      GitHub(subject("40")),
      person=person("Kim"),
    )
    let now = (app.now)()
    let (digest, _) = offered.invitation(issued.value.to_text(), now~)
    let hub = id => JoinProof::GitHub({ id, login: "kim-hub", })
    for proof in [hub("41"), hub("20"), hub("7"), stored.proof("kim")] {
      assert_eq(
        invite_refusal(() => app.join(offered, Invited(digest), proof)),
        INVITATION_REFUSED,
      )
    }
    let (joined, kim) = app.join(offered, Invited(digest), hub("40"))
    assert_eq(
      joined.reopened(viewer=kim).data.account,
      Some({
        person: Some(person("Kim")),
        identities: [{ id: "40", login: "kim-hub", }],
      }),
    )
  })
}

///|
async test "a person registers without an invitation only while that is open" {
  with_invitations((app, stored, _) => {
    let instance = stored.state().instance
    let start = OpenRegistration(instance.begin_sign_in(view("1")))
    let (joined, kim) = app.join(stored, start, stored.proof("kim"))
    let seen = joined.reopened(viewer=kim)
    assert_true(seen.data.account is None && seen.state().person() is None)
    let hub = id => JoinProof::GitHub({ id, login: "kim-hub", })
    let (joined, kim) = app.join(stored, start, hub("30"))
    let seen = joined.reopened(viewer=kim)
    assert_eq(
      seen.data.account,
      Some({ person: None, identities: [{ id: "30", login: "kim-hub", }], }),
    )
    assert_false(seen.needs_individual())
    // An existing login, an existing link and a GitHub user who is not listed.
    for proof in [stored.proof("lee"), hub("7"), hub("20"), hub("31")] {
      assert_eq(
        invite_refusal(() => app.join(stored, start, proof)),
        REGISTRATION_REFUSED,
      )
    }
    // A login that an invitation holds.
    let (offered, _) = app.invited(stored, login_key("kim"))
    assert_eq(
      invite_refusal(() => app.join(offered, start, stored.proof("kim"))),
      REGISTRATION_REFUSED,
    )
    // Lee closes the registration while the person types.
    let now = (app.now)()
    let review = instance.review_registration(
      lee_account,
      @accounts.Registration::closed(),
      now~,
    )
    let closed = {
      ..stored,
      owner: Recorded({
        ..stored.state(),
        instance: instance.commit_registration(review, caller=lee_account, now~),
      }),
    }
    let again = OpenRegistration(
      closed.state().instance.begin_sign_in(view("1")),
    )
    for basis in [start, again] {
      assert_eq(
        invite_refusal(() => app.join(closed, basis, stored.proof("kim"))),
        REGISTRATION_REFUSED,
      )
    }
  })
}

///|
async test "an administrator invites only a free person and only as reviewed" {
  with_invitations((app, stored, _) => {
    // Lee manages the registration and not the invitations.
    let by_lee = stored.review_invitation(lee_account, login_key("kim"))
    assert_eq(
      invite_refusal(() => app.invite(stored, by_lee, caller=lee_account)),
      "Your Account cannot manage invitations.",
    )
    assert_eq(
      invite_refusal(() => app.invite(stored, by_lee, caller=sam_account)),
      "Review the invitation again.",
    )
    for key in [login_key("lee"), GitHub(subject("7"))] {
      assert_eq(
        invite_refusal(() => app.invited(stored, key)),
        "A user or a different invitation has this login or GitHub user.",
      )
    }
    for name in ["Sam", "Lee"] {
      assert_eq(
        invite_refusal(() => {
          app.invited(stored, login_key("pat"), person=person(name))
        }),
        "A user or a different invitation has this Individual.",
      )
    }
    let team : @app.Party = { kind: Team, name: "Rovers", identifier: None, }
    let data = @core.apply_setup(
      stored.data,
      Record({ party: person("Kim"), relation: Some(MemberOf(team)), }),
    )
    for party in [person("Pat"), team] {
      assert_eq(
        invite_refusal(() => {
          { ..stored, data, }.review_invitation(
            sam_account,
            login_key("kim"),
            person=party,
          )
        }),
        "Choose an Individual of the directory.",
      )
    }
    // Kim joined a team after Sam looked at the record.
    let review = stored.review_invitation(
      sam_account,
      login_key("kim"),
      person=person("Kim"),
    )
    assert_eq(
      invite_refusal(() => {
        app.invite({ ..stored, data, }, review, caller=sam_account)
      }),
      "The Individual changed. Review the invitation again.",
    )
    // A failed source of random bytes gives no invitation.
    let silent = { ..app, random: _ => None, }
    assert_true(
      invite_refusal(() => silent.invited(stored, login_key("kim"))) !=
      "accepted",
    )
  })
}

///|
async test "an offered Individual must be in the directory of the file" {
  with_invitations((app, stored, _) => {
    let (offered, _) = app.invited(
      stored,
      login_key("kim"),
      person=person("Kim"),
    )
    let file = SetupEnvelope::of(offered.state(), offered)
    ignore(file.parse())
    let refused = (individuals : Array[IndividualFile]) => {
      let changed = { ..file, directory: { ..file.directory, individuals, }, }
      try changed.parse() catch {
        _ => true
      } noraise {
        _ => false
      }
    }
    let known = file.directory.individuals
    assert_false(refused(known))
    assert_true(refused(known.filter(i => i.party != person("Kim"))))
    // A later version of the record is a usual state, and an earlier is not.
    let at_revision = (revision : UInt64) => {
      known.map(i => {
        if i.party == person("Kim") {
          { ..i, revision, }
        } else {
          i
        }
      })
    }
    assert_false(refused(at_revision(2UL)))
    assert_true(refused(at_revision(0UL)))
    // The offer itself names a version that never was.
    let offer_of = (revision : UInt64) => {
      let invitations = file.instance.invitations.map(i => {
        ..i,
        individual: match i.individual {
          Some(v) if i.state is Offered => Some({ ..v, revision, })
          other => other
        },
      })
      { ..file, instance: { ..file.instance, invitations, }, }
    }
    let damaged = try offer_of(0UL).parse() catch {
      _ => true
    } noraise {
      _ => false
    }
    ignore(offer_of(1UL).parse())
    assert_true(damaged)
    let kept = ToJson::to_json(file).stringify()
    assert_true(kept.contains("\"result\":\"Saved\""))
  })
}
