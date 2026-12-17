///|
let lee_account : @app.AccountId = @app.AccountId("b".repeat(64)) catch {
  _ => abort("not an Account ID")
}

///|
fn person(name : String) -> @app.Party {
  { kind: Individual, name, identifier: None, }
}

///|
/// The shared instance of Sam and Lee. Sam is the administrator, with the links
/// 7 and 9. Lee signs in with the GitHub user 20 or with the login `lee`.
async fn shared_by_two(case : Case) -> SetupEnvelope {
  let path = case.app.folder.file("setup.json")
  write_private(path, version_three())
  with_setup_app(case, async fn(app) {
    assert_eq(app.password_refusal("sam", passphrase), None)
  })
  let file : SetupEnvelope = @json.from_json(
    @json.parse(@fs.read_file(path).text()),
  )
  let sam = file.profiles[0]
  let lee = VersionFile::{ id: "1e".repeat(32), revision: 1UL, }
  let key = key => MethodFile::{
    key,
    generation: 2UL,
    binding: SignIn(lee_account.to_string()),
  }
  {
    ..file,
    instance: {
      ..file.instance,
      access: Shared(PasswordOrGitHub),
      grants: [
        { account: file.instance.owner, right: ManageInvitations, },
        { account: lee_account.to_string(), right: ManageRegistration, },
      ],
      registration: { revision: 3UL, password: true, github: ["30"], },
      invitations: [
        {
          id: "2e".repeat(32),
          issuer: file.instance.owner,
          digest: "3e".repeat(32),
          key: GitHub("20"),
          individual: Some(lee),
          expires: @app.UnixMillis(9L),
          generation: 0UL,
          state: Accepted(lee_account.to_string()),
        },
      ],
      history: [
        {
          at: @app.UnixMillis(1L),
          actor: file.instance.owner,
          action: InvitationIssued("2e".repeat(32)),
          result: Saved,
        },
        {
          at: @app.UnixMillis(2L),
          actor: lee_account.to_string(),
          action: InvitationAccepted("2e".repeat(32)),
          result: Saved,
        },
      ],
      accounts: [
        ..file.instance.accounts,
        { id: lee_account.to_string(), individual: Some(lee), },
      ],
      methods: [
        ..file.instance.methods,
        key(GitHub("20")),
        key(Password("lee")),
      ],
    },
    directory: {
      ..file.directory,
      records: [
        ..file.directory.records,
        { party: person("Lee"), relation: None, },
        { party: person("Kim"), relation: None, },
      ],
      individuals: [
        ..file.directory.individuals,
        { id: lee.id, revision: 1UL, party: person("Lee"), },
      ],
    },
    profiles: [
      sam,
      {
        account: lee_account.to_string(),
        passwords: [{ ..sam.passwords[0], login: "lee", }],
        identities: [{ id: "20", login: "lee-hub", }],
        persona: Some("engineer"),
        current: None,
        skipped: [],
        github_history: [],
        github_store: [],
      },
    ],
  }
}

///|
fn StoredSetup::state(self : StoredSetup) -> InstanceState raise {
  guard self.owner is Recorded(state) else { fail("expected account records") }
  state
}

///|
fn profile_text(file : SetupEnvelope, account : @app.AccountId) -> String {
  let found = file.profiles
    .iter()
    .find_first(p => p.account == account.to_string())
  ToJson::to_json(found).stringify()
}

///|
async test "each Account sees only its own facts and a save keeps the others" {
  with_case(async fn(case) {
    let file = shared_by_two(case)
    let sam = file.parse()
    let lee = file.parse(viewer=lee_account)
    assert_eq(sam.account_id(), Some(sam_account))
    assert_eq(lee.account_id(), Some(lee_account))
    // The directory is the same for both. Nothing else is.
    assert_eq(lee.data.records, sam.data.records)
    assert_eq(
      lee.data.account,
      Some({
        person: Some(person("Lee")),
        identities: [{ id: "20", login: "lee-hub", }],
      }),
    )
    assert_eq(
      (sam.data.persona, lee.data.persona),
      (Some("architect"), Some("engineer")),
    )
    assert_true(lee.entries.is_empty() && lee.history.is_empty())
    assert_false(sam.entries.is_empty() || sam.history.is_empty())
    assert_eq(lee.passwords.keys().map(k => k.to_string()).to_array(), ["lee"])
    let shown = ToJson::to_json(lee.data).stringify()
    assert_false(shown.contains("sam-work") || shown.contains("architect"))
    // The server saves the view of Lee. The facts of Sam stay the same text.
    let saved = SetupEnvelope::of(lee.state(), {
      ..lee,
      data: { ..lee.data, persona: None, },
    })
    assert_eq(profile_text(saved, sam_account), profile_text(file, sam_account))
    assert_eq(saved.parse(viewer=lee_account).data.persona, None)
    assert_eq(saved.parse().data, sam.data)
    // A sign-in finds the password of each Account, and no other login.
    for view in [sam, lee] {
      for login in ["sam", "lee"] {
        assert_true(view.verifier(@accounts.LocalLogin(login)) is Some(_))
      }
      assert_true(view.verifier(@accounts.LocalLogin("kim")) is None)
    }
    // This version cannot open the instance yet.
    let opened = try file.open() catch {
      Refusal(text) => text
      err => raise err
    } noraise {
      _ => "opened"
    }
    assert_eq(
      opened, "This instance requires sign-in. This version of Mission Control cannot open it.",
    )
  })
}

///|
async test "damaged facts of one Account refuse the file for each Account" {
  with_case(async fn(case) {
    let file = shared_by_two(case)
    let sam = file.profiles[0]
    let lee = file.profiles[1]
    let unknown = "c".repeat(64)
    // The order of the profiles has no meaning, and the whole file is correct.
    ignore({ ..file, profiles: [lee, sam], }.parse())
    for
      i, profiles in [
        [sam],
        [lee],
        [sam, sam],
        [sam, lee, lee],
        [sam, { ..lee, account: unknown, }],
        [sam, lee, { ..lee, account: unknown, }],
        [sam, { ..lee, identities: [], }],
        [sam, { ..lee, identities: sam.identities, }],
        [sam, { ..lee, passwords: sam.passwords, }],
        [sam, { ..lee, github_history: sam.github_history, }],
        [sam, { ..lee, github_store: sam.github_store, }],
        [{ ..sam, passwords: [..sam.passwords, ..lee.passwords], }, lee],
      ] {
      for viewer in [sam_account, lee_account] {
        let refused = try { ..file, profiles, }.parse(viewer~) catch {
          _ => true
        } noraise {
          _ => false
        }
        if !refused {
          fail("damaged profiles \{i} were accepted")
        }
      }
    }
    let unknown = @app.AccountId(unknown)
    assert_true(
      try file.parse(viewer=unknown) catch {
        _ => true
      } noraise {
        _ => false
      },
    )
  })
}

///|
async test "a link on a shared instance names only the own Individual" {
  with_case(async fn(case) {
    let file = shared_by_two(case)
    let lee = file.parse(viewer=lee_account)
    let identity : @app.GitHubIdentity = { id: "21", login: "lee-two", }
    let people = lee.offered_people().map(r => r.party.name)
    assert_eq(people, ["Lee"])
    let state = lee.state()
    // A record of Sam, a record that nobody claimed, and a new record.
    for name in ["Sam", "Kim", "Pat"] {
      let link : @app.IdentityLink = { person: person(name), identity, }
      for action in [@app.SetupAction::LinkNew(link), ConfirmExisting(link)] {
        let text = try lee.github_review(action, Some(identity)) catch {
          Refusal(text) => text
        } noraise {
          _ => "accepted"
        }
        assert_eq(text, "Link only to your own Individual.")
      }
      // A caller that skips the review gets the same answer at the save.
      let text = try case.app.confirm_person(state, person(name)) catch {
        Refusal(text) => text
      } noraise {
        _ => "accepted"
      }
      assert_eq(text, "Link only to your own Individual.")
    }
    // Lee links a second user, and it belongs to the Account of Lee.
    let link : @app.IdentityLink = { person: person("Lee"), identity, }
    guard lee.github_review(ConfirmExisting(link), Some(identity))
      is Some(review) else {
      fail("expected a review")
    }
    let linked = review.confirm(
      lee.data,
      lee.account_id(),
      lee.revision(review.subject()),
      Verified(GitHubCli, identity),
    )
    let after = case.app.record_change(state, lee.data, linked, Some(review))
    let methods = account => {
      after.instance
      .account(account)
      .map(a => a.methods.filter(m => m.key is GitHub(_)).map(m => m.sign_in))
    }
    assert_eq(methods(lee_account), Some([true, false]))
    assert_eq(
      after.instance.account(sam_account),
      state.instance.account(sam_account),
    )
    // The Account of Sam cannot use the review of Lee.
    let sam = file.parse()
    let used = try
      review.confirm(
        sam.data,
        sam.account_id(),
        sam.revision(review.subject()),
        Verified(GitHubCli, identity),
      )
    catch {
      _ => false
    } noraise {
      _ => true
    }
    assert_false(used)
  })
}

///|
async test "a user of a shared instance sees no profile of the host" {
  with_case(async fn(case) {
    let file = shared_by_two(case)
    let calls = Ref(0)
    let machine = FakeMachine::FakeMachine(on_run=_ => {
      calls.val += 1
      Exited(code=0, stdout="Sam Host\n", stderr="")
    })
    let app = { ..case.app, machine: machine as &Machine, }
    for
      seen in [
        (file.parse(viewer=lee_account), "Lee"),
        (file.parse(), "Sam"),
        ({ ..file.parse(viewer=lee_account), passwords: Map([]), }, "Lee"),
      ] {
      let profiles = app.profiles_for(seen.0)
      assert_eq(profiles.profiles.map(p => p.display_name), [seen.1])
      assert_eq(profiles.default, Some(@app.ProfileId("local:" + seen.1)))
    }
    assert_eq(calls.val, 0)
    // The owner of a personal instance still gets the sources of the host.
    ignore(app.profiles_for(StoredSetup::empty()))
    assert_true(calls.val > 0)
  })
}

///|
async test "the stored rights and the registration of an instance stay the same" {
  with_case(async fn(case) {
    let file = shared_by_two(case)
    let state = file.parse().state()
    assert_eq(state.instance.grants(), [
      { account: sam_account, right: ManageInvitations, },
      { account: lee_account, right: ManageRegistration, },
    ])
    assert_eq(state.instance.registration(), {
      password: true,
      github: [subject("30")],
    })
    assert_eq(
      ToJson::to_json(InstanceFile::of(state.instance)),
      ToJson::to_json(file.instance),
    )
  })
}

///|
/// The shared instance where Lee joined without a directory entry.
async fn shared_without_person(case : Case) -> SetupEnvelope {
  let file = shared_by_two(case)
  {
    ..file,
    instance: {
      ..file.instance,
      accounts: file.instance.accounts.map(a => {
        if a.id == lee_account.to_string() {
          { ..a, individual: None, }
        } else {
          a
        }
      }),
      invitations: file.instance.invitations.map(i => { ..i, individual: None, }),
    },
    directory: {
      ..file.directory,
      individuals: file.directory.individuals.filter(i => i.party.name != "Lee"),
    },
  }
}

///|
async test "an Account without an Individual links GitHub users and claims no record" {
  with_case(async fn(case) {
    let file = shared_without_person(case)
    let sam = file.parse()
    let lee = file.parse(viewer=lee_account)
    let state = lee.state()
    assert_eq(
      lee.data.account,
      Some({ person: None, identities: [{ id: "20", login: "lee-hub", }], }),
    )
    assert_eq((sam.needs_individual(), lee.needs_individual()), (true, false))
    assert_true(lee.offered_people().is_empty())
    let identity : @app.GitHubIdentity = { id: "21", login: "lee-two", }
    let answer = (view : StoredSetup, action) => {
      try view.github_review(action, Some(identity)) catch {
        Refusal(text) => text
      } noraise {
        _ => "accepted"
      }
    }
    // Lee cannot connect to a record, also not to one that nobody claimed.
    for name in ["Sam", "Lee", "Pat"] {
      let link : @app.IdentityLink = { person: person(name), identity, }
      for action in [@app.SetupAction::LinkNew(link), ConfirmExisting(link)] {
        assert_eq(answer(lee, action), "Link only to your own Individual.")
      }
    }
    assert_eq(
      answer(sam, LinkAccount(identity)),
      "Choose your own Individual for this link.",
    )
    guard lee.github_review(LinkAccount(identity), Some(identity))
      is Some(review) else {
      fail("expected a review")
    }
    assert_true(review.relationships().is_empty())
    let linked = review.confirm(
      lee.data,
      lee.account_id(),
      lee.revision(review.subject()),
      Verified(GitHubCli, identity),
    )
    assert_eq(linked.records, lee.data.records)
    let after = case.app.record_change(state, lee.data, linked, Some(review))
    let account = after.instance.account(lee_account).unwrap()
    assert_true(account.individual is None)
    assert_eq(
      account.methods.filter(m => m.key is GitHub(_)).map(m => m.sign_in),
      [true, false],
    )
    // The saved file gives the same view again.
    let saved = SetupEnvelope::of(after, { ..lee, data: linked, })
    assert_eq(saved.parse(viewer=lee_account).data, linked)
    assert_eq(saved.parse().data, sam.data)
  })
}

///|
async test "the last way in of an Account without an Individual stays" {
  with_case(async fn(case) {
    let file = shared_without_person(case)
    // Lee has only the GitHub user.
    let lee = {
      ..file,
      instance: {
        ..file.instance,
        methods: file.instance.methods.filter(m => !(m.key is Password("lee"))),
      },
      profiles: [file.profiles[0], { ..file.profiles[1], passwords: [], }],
    }.parse(viewer=lee_account)
    let identity : @app.GitHubIdentity = { id: "20", login: "lee-hub", }
    guard lee.github_review(Unlink(identity), None) is Some(review) else {
      fail("expected a review")
    }
    let gone = review.confirm(
      lee.data,
      lee.account_id(),
      lee.revision(review.subject()),
      Disconnect,
    )
    assert_eq(gone.account, None)
    let text = try
      case.app.record_change(lee.state(), lee.data, gone, Some(review))
    catch {
      Refusal(text) => text
      _ => "damaged"
    } noraise {
      _ => "removed"
    }
    assert_eq(
      text, "Add a different way to sign in before you remove this one.",
    )
  })
}

///|
async test "only a shared instance holds a link without an Individual" {
  with_case(async fn(case) {
    let path = case.app.folder.file("setup.json")
    write_private(path, version_three())
    let older = read_stored_setup(path)
    // A new owner has account records and no Individual yet.
    let fresh = case.app.upgrade_setup(StoredSetup::empty())
    assert_true(fresh.state().person() is None && fresh.needs_individual())
    let identity : @app.GitHubIdentity = { id: "21", login: "two", }
    let refused = try
      older.github_review(LinkAccount(identity), Some(identity))
    catch {
      Refusal(text) => text
    } noraise {
      _ => "accepted"
    }
    assert_eq(refused, "Choose your own Individual for this link.")
    guard @json.parse(version_three()) is Object(file) &&
      file["setup"] is Object(setup) &&
      setup["account"] is Object(account) else {
      fail("expected a setup of version 3")
    }
    account.remove("person")
    let reads = text => {
      try decode_setup(text) catch {
        _ => false
      } noraise {
        _ => true
      }
    }
    assert_true(reads(version_three()))
    assert_false(reads(Json::object(file).stringify()))
    assert_false(reads(Json::object(setup).stringify()))
    // The personal file of this version also needs the Individual.
    with_setup_app(case, async fn(app) {
      assert_eq(app.password_refusal("sam", passphrase), None)
    })
    let personal : SetupEnvelope = @json.from_json(
      @json.parse(@fs.read_file(path).text()),
    )
    ignore(personal.parse())
    let without = {
      ..personal,
      instance: {
        ..personal.instance,
        accounts: personal.instance.accounts.map(a => { ..a, individual: None, }),
      },
    }
    let refused = try without.parse() catch {
      _ => true
    } noraise {
      _ => false
    }
    assert_true(refused)
  })
}
