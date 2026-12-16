///|
/// A version 3 file of Sam with one current link, one removed link whose saved
/// credential still waits for cleanup, and one link from before the history.
fn version_three() -> String {
  let owner = "a".repeat(64)
  fn event(subject : String, action : String) -> String {
    "{\"actor\":\"local\",\"account_id\":\"\{owner}\",\"provider\":\"github.com\",\"subject\":\"\{subject}\",\"action\":\"\{action}\",\"at\":\"5\",\"outcome\":\"saved\"}"
  }

  let sam = "{\"kind\":\"Individual\",\"name\":\"Sam\"}"
  let research = "{\"kind\":\"Team\",\"name\":\"Research\"}"
  "{\"version\":3,\"account_id\":\"\{owner}\",\"setup\":{\"version\":2,\"persona\":\"architect\",\"products\":[],\"skipped\":[{\"step\":\"later\"}],\"account\":{\"person\":\{sam},\"identities\":[{\"id\":\"7\",\"login\":\"sam\"},{\"id\":\"9\",\"login\":\"sam-work\"}]},\"records\":[{\"party\":\{research}},{\"party\":\{sam},\"relation\":{\"MemberOf\":\{research}}}]}," +
  "\"github_history\":[" +
  [event("7", "link"), event("8", "link"), event("8", "disconnect")].join(",") +
  "],\"github_store\":[{\"subject\":\"7\",\"position\":1,\"nonce\":\"" +
  "b".repeat(64) +
  "\",\"origin\":\"device\",\"phase\":\"active\"},{\"subject\":\"8\",\"position\":2,\"nonce\":\"" +
  "c".repeat(64) +
  "\",\"origin\":\"pat\",\"phase\":\"retired\"}]}"
}

///|
/// An app over the same folder. `replace`, `random` and `hasher` can fail.
async fn with_setup_app(
  case : Case,
  run : async (App) -> Unit,
  random~ : (Int32) -> Bytes? = @env.rand,
  replace~ : async (String, String) -> Unit nocancel = write_private,
  hasher~ : &@passwords.PasswordHasher = @passwords.Argon2id::{ },
  now~ : () -> @app.UnixMillis = case.app.now,
) -> Unit {
  @async.with_task_group(group => {
    let app = App(
      case.app.folder,
      case.app.version,
      @core.ProjectList::empty(),
      states=FolderStates(group, check=folder_state),
      machine=FakeMachine::FakeMachine() as &Machine,
      now~,
      random~,
      replace_setup=replace,
      publish=(_, _) => (),
      has_view=_ => false,
      stop=() => (),
    )
    app.passwords.hasher = hasher
    run(app)
  })
}

///|
let setup_status : @app.SetupRequest = {
  project: None,
  workspace: None,
  action: Status,
}

///|
let setup_edit : @app.SetupRequest = {
  ..setup_status,
  action: Persona("engineer"),
}

///|
async fn App::refuses(self : App, request : @app.SetupRequest) -> String? {
  try self.guided_setup(request) catch {
    Refusal(text) => Some(text)
  } noraise {
    _ => None
  }
}

///|
async test "version 4 keeps the owner, the links, their history and their credentials" {
  with_case(async fn(case) {
    let path = case.app.folder.file("setup.json")
    let original = version_three()
    write_private(path, original)
    let before = read_stored_setup(path)
    let made = Ref(0)
    with_setup_app(
      case,
      async fn(app) {
        assert_eq(app.guided_setup(setup_status).data, before.data)
        assert_eq(@fs.read_file(path).text(), original)
        ignore(app.guided_setup(setup_edit))
      },
      random=n => {
        made.val += 1
        Some(Bytes::make(n, made.val.to_byte()))
      },
    )
    let after = read_stored_setup(path)
    assert_eq(after.account_id(), before.account_id())
    assert_eq(after.data, { ..before.data, persona: Some("engineer"), })
    assert_eq(
      after.history.map(e => e.action),
      before.history.map(e => e.action),
    )
    assert_true(after.entries == before.entries)
    let file = @json.parse(@fs.read_file(path).text())
    guard file
      is {
        "version": 4,
        "instance": {
          "access": access,
          "accounts": [{ "individual": person, .. }],
          "methods": methods,
          "history": history,
          ..
        },
        "directory": { "individuals": [individual], .. },
        "profiles": [{ "account": account, .. }],
        ..
      } else {
      fail("expected version 4")
    }
    assert_eq(account, Json::string("a".repeat(64)))
    assert_eq(access, Json::string("PersonalLaunch"))
    // The profile keeps the older changes with their true times.
    assert_eq(history, Json::array([]))
    guard individual is { "id": id, "revision": revision, .. } &&
      person is { "id": person_id, "revision": person_revision, .. } else {
      fail("expected an Individual")
    }
    assert_eq((person_id, person_revision), (id, revision))
    // No migrated link can sign in. A removed subject keeps its position.
    json_inspect(methods, content=[
      {
        "key": { "GitHub": "7" },
        "generation": "1",
        "binding": { "LinkOnly": "a".repeat(64) },
      },
      { "key": { "GitHub": "8" }, "generation": "2", "binding": "Removed" },
      {
        "key": { "GitHub": "9" },
        "generation": "1",
        "binding": { "LinkOnly": "a".repeat(64) },
      },
    ])
    let kept = case.app.folder.file("setup.before-version-4.json")
    assert_eq(@fs.read_file(kept).text(), original)
  })
}

///|
async test "a version 3 file from before saved credentials opens and upgrades" {
  with_case(async fn(case) {
    let path = case.app.folder.file("setup.json")
    guard @json.parse(version_three()) is Object(fields) else {
      fail("expected a setup file")
    }
    fields.remove("github_store")
    let original = Json::object(fields).stringify()
    write_private(path, original)
    let before = read_stored_setup(path)
    assert_true(before.entries.is_empty())
    assert_eq(before.history.length(), 3)
    with_setup_app(case, async fn(app) {
      assert_eq(app.refuses(setup_edit), None)
    })
    let after = read_stored_setup(path)
    assert_true(after.entries.is_empty())
    assert_eq(after.account_id(), before.account_id())
    assert_eq(
      after.history.map(e => (e.subject, e.action)),
      before.history.map(e => (e.subject, e.action)),
    )
    assert_eq(after.data, { ..before.data, persona: Some("engineer"), })
    let kept = case.app.folder.file("setup.before-version-4.json")
    assert_eq(@fs.read_file(kept).text(), original)
  })
}

///|
async test "each subject starts at the number of its earlier changes" {
  with_case(async fn(case) {
    let path = case.app.folder.file("setup.json")
    let owner = "a".repeat(64)
    let event = (subject : String, action : String) => {
      "{\"actor\":\"local\",\"account_id\":\"\{owner}\",\"provider\":\"github.com\",\"subject\":\"\{subject}\",\"action\":\"\{action}\",\"at\":\"5\",\"outcome\":\"saved\"}"
    }
    // The links 5 and 7 are older than the history.
    let history = [
      event("7", "update"),
      event("5", "disconnect"),
      event("8", "link"),
      event("8", "update"),
      event("7", "update"),
    ].join(",")
    write_private(
      path,
      "{\"version\":3,\"account_id\":\"\{owner}\",\"setup\":{\"version\":2,\"products\":[],\"skipped\":[],\"account\":{\"person\":{\"kind\":\"Individual\",\"name\":\"Sam\"},\"identities\":[{\"id\":\"7\",\"login\":\"sam\"},{\"id\":\"8\",\"login\":\"sam-work\"}]},\"records\":[{\"party\":{\"kind\":\"Individual\",\"name\":\"Sam\"}}]},\"github_history\":[\{history}]}",
    )
    with_setup_app(case, async fn(app) {
      assert_eq(app.refuses(setup_edit), None)
    })
    let file : SetupEnvelope = @json.from_json(
      @json.parse(@fs.read_file(path).text()),
    )
    let generations : Map[String, (UInt64, Bool)] = Map([])
    for m in file.instance.methods {
      guard m.key is GitHub(id) else { fail("expected a GitHub subject") }
      generations[id] = (m.generation, m.binding is LinkOnly(_))
    }
    assert_eq(generations.get("7"), Some((3UL, true)))
    assert_eq(generations.get("5"), Some((2UL, false)))
    assert_eq(generations.get("8"), Some((2UL, true)))
  })
}

///|
async test "an interrupted upgrade leaves the exact older file" {
  with_case(async fn(case) {
    let path = case.app.folder.file("setup.json")
    for
      original in [
        "{\"version\":1,\"products\":[],\"skipped\":[],\"records\":[]}",
        version_three(),
      ] {
      write_private(path, original)
      with_setup_app(
        case,
        async fn(app) { assert_true(app.refuses(setup_edit) is Some(_)) },
        random=_ => None,
      )
      assert_eq(@fs.read_file(path).text(), original)
      // The first replacement keeps the older file. The second one is the new file.
      for stop in [1, 2] {
        let calls = Ref(0)
        with_setup_app(
          case,
          async fn(app) {
            assert_eq(
              app.refuses(setup_edit),
              Some("Cannot save setup.json. Check the instance folder."),
            )
          },
          replace=async fn(path, text) nocancel {
            calls.val += 1
            guard calls.val < stop else { raise Failure("disk full") }
            write_private(path, text)
          },
        )
        assert_eq(calls.val, stop)
        assert_eq(@fs.read_file(path).text(), original)
      }
      // The next start finishes the same edit.
      with_setup_app(case, async fn(app) {
        assert_eq(app.refuses(setup_edit), None)
      })
      assert_eq(read_stored_setup(path).data.persona, Some("engineer"))
    }
  })
}

///|
async test "a damaged or unknown version 4 file is refused and stays as it is" {
  with_case(async fn(case) {
    let path = case.app.folder.file("setup.json")
    write_private(path, version_three())
    with_setup_app(case, async fn(app) { ignore(app.guided_setup(setup_edit)) })
    let good = @fs.read_file(path).text()
    let file : SetupEnvelope = @json.from_json(@json.parse(good))
    let profile = file.profiles[0]
    let person = file.directory.individuals[0]
    let lee : @app.Party = { kind: Individual, name: "Lee", identifier: None, }
    let damaged = [
      { ..file, version: 5, },
      { ..file, profiles: [], },
      { ..file, profiles: [profile, profile], },
      { ..file, profiles: [{ ..profile, account: "d".repeat(64), }], },
      { ..file, profiles: [{ ..profile, identities: [], }], },
      {
        ..file,
        profiles: [
          {
            ..profile,
            identities: [
              profile.identities[0],
              { ..profile.identities[1], id: "10", },
            ],
          },
        ],
      },
      { ..file, profiles: [{ ..profile, persona: Some("owner"), }], },
      { ..file, instance: { ..file.instance, owner: "d".repeat(64), }, },
      { ..file, instance: { ..file.instance, id: "short", }, },
      { ..file, instance: { ..file.instance, accounts: [], }, },
      { ..file, instance: { ..file.instance, methods: [], }, },
      { ..file, instance: { ..file.instance, policy: 0UL, }, },
      // A GitHub method without a link of the profile.
      {
        ..file,
        instance: {
          ..file.instance,
          methods: [
            ..file.instance.methods,
            { ..file.instance.methods[0], key: GitHub("11"), },
          ],
        },
      },
      { ..file, directory: { ..file.directory, individuals: [], }, },
      {
        ..file,
        directory: { ..file.directory, individuals: [person, person], },
      },
      {
        ..file,
        directory: {
          ..file.directory,
          individuals: [{ ..person, party: { ..person.party, name: "Lee", }, }],
        },
      },
      {
        ..file,
        directory: {
          ..file.directory,
          individuals: [{ ..person, revision: 0UL, }],
        },
      },
      // An Individual that no Account names.
      {
        ..file,
        directory: {
          ..file.directory,
          records: [..file.directory.records, { party: lee, relation: None, }],
          individuals: [
            person,
            { id: "e".repeat(64), revision: 0UL, party: lee, },
          ],
        },
      },
      // The owner confirmed a version that the directory does not have yet.
      {
        ..file,
        instance: {
          ..file.instance,
          accounts: [
            {
              ..file.instance.accounts[0],
              individual: Some({ id: person.id, revision: 2UL, }),
            },
          ],
        },
      },
      // A link of an owner who confirmed no Individual.
      {
        ..file,
        instance: {
          ..file.instance,
          accounts: [{ ..file.instance.accounts[0], individual: None, }],
          methods: file.instance.methods.filter(m => {
            m.key is GitHub(id) && id == "9"
          }),
        },
        profiles: [
          {
            ..profile,
            identities: [profile.identities[1]],
            github_history: [],
            github_store: [],
          },
        ],
      },
      // The history of a different Account, and an unknown change.
      {
        ..file,
        profiles: [
          {
            ..profile,
            github_history: profile.github_history.map(e => {
              ..e,
              account_id: "d".repeat(64),
            }),
          },
        ],
      },
      {
        ..file,
        profiles: [
          {
            ..profile,
            github_history: profile.github_history.mapi((i, e) => {
              if i == 1 {
                { ..e, action: "rename", }
              } else {
                e
              }
            }),
          },
        ],
      },
    ]
    let texts = damaged.map(f => ToJson::to_json(f).stringify())
    // The next save would lose a field that this reader does not know.
    for
      place in [
        "{\"version\":", "\"instance\":{", "\"methods\":[{", "\"directory\":{", "\"party\":{",
        "\"profiles\":[{", "\"github_history\":[{",
      ] {
      let start = place.find("{").unwrap() + 1
      let text = good.replace(
        old=place,
        new=place[:start].to_owned() +
          "\"later\":[1]," +
          place[start:].to_owned(),
      )
      assert_true(text != good)
      texts.push(text)
    }
    texts.push(
      good.replace(old="\"instance\":", new="\"instance\":{},\"instance\":"),
    )
    texts.push(good.replace(old="\"instance\":", new="\"other\":"))
    texts.push(good[:good.length() / 2].to_owned())
    texts.push("")
    with_setup_app(case, async fn(app) {
      for i, text in texts {
        write_private(path, text)
        if app.refuses(setup_edit) is None || app.refuses(setup_status) is None {
          fail("damaged file \{i} was accepted")
        }
        assert_eq(@fs.read_file(path).text(), text)
      }
      // A mode that needs sign-in must not open without it.
      for access in [AccessFile::PersonalSignIn(GitHubOnly), Shared(GitHubOnly)] {
        let methods = file.instance.methods.map(m => {
          match m.binding {
            LinkOnly(id) => { ..m, binding: SignIn(id), }
            _ => m
          }
        })
        let text = ToJson::to_json({
          ..file,
          instance: { ..file.instance, access, methods, },
        }).stringify()
        write_private(path, text)
        assert_eq(
          app.refuses(setup_edit),
          Some(
            "This instance requires sign-in. This version of Mission Control cannot open it.",
          ),
        )
        assert_eq(@fs.read_file(path).text(), text)
      }
    })
  })
}

///|
async test "a relationship change advances only the Individual that it touches" {
  with_case(async fn(case) {
    let path = case.app.folder.file("setup.json")
    write_private(path, version_three())
    fn revision(stored : StoredSetup) -> (UInt64, UInt64) {
      guard stored.owner is Recorded(state) &&
        state.instance.accounts()[0].individual is Some(confirmed) else {
        return (0UL, 0UL)
      }
      (
        state.individuals[0].version.revision.to_uint64(),
        confirmed.revision.to_uint64(),
      )
    }

    let sam : @app.Party = { kind: Individual, name: "Sam", identifier: None, }
    let design : @app.Party = { kind: Team, name: "Design", identifier: None, }
    with_setup_app(case, async fn(app) {
      ignore(app.guided_setup(setup_edit))
      let first = read_stored_setup(path)
      ignore(
        app.guided_setup({
          ..setup_status,
          action: Record({ party: design, relation: None, }),
        }),
      )
      let other = read_stored_setup(path)
      ignore(
        app.guided_setup({
          ..setup_status,
          action: Record({ party: sam, relation: Some(MemberOf(design)), }),
        }),
      )
      let joined = read_stored_setup(path)
      assert_eq(revision(first), (1UL, 1UL))
      assert_eq(revision(other), (1UL, 1UL))
      // Sam confirmed version 1. The directory record is now at version 2.
      assert_eq(revision(joined), (2UL, 1UL))
      assert_eq(joined.account_id(), first.account_id())
    })
  })
}

///|
test "the file keeps each fact of a shared instance" {
  let id = (c : String) => c.repeat(64)
  let sam = @app.AccountId(id("a"))
  let lee = @app.AccountId(id("b"))
  let now = @app.UnixMillis(1L)
  let shared = @accounts.Instance::shared(
    @accounts.InstanceId(id("1")),
    sam,
    Password(@accounts.LocalLogin("sam")),
    PasswordOrGitHub,
  )
  fn offer(
    digest : String,
    key : @accounts.MethodKey,
    individual : @accounts.IndividualVersion?,
    expires : Int64,
  ) -> @accounts.InvitationOffer raise {
    {
      digest: @accounts.InvitationDigest(id(digest)),
      key,
      individual,
      expires: @app.UnixMillis(expires),
    }
  }

  let person = Some(@accounts.IndividualVersion::{
    id: @accounts.IndividualId(id("9")),
    revision: @accounts.IndividualRevision(18446744073709551615UL),
  })
  let joined = shared
    .issue_invitation(
      sam,
      @accounts.InvitationId(id("2")),
      offer("3", GitHub(@app.GitHubUserId("7")), person, 100L),
      now~,
    )
    .accept_invitation(
      @accounts.InvitationDigest(id("3")),
      GitHub(@app.GitHubUserId("7")),
      lee,
      person,
      now~,
    )
    .issue_invitation(
      sam,
      @accounts.InvitationId(id("4")),
      offer("5", Password(@accounts.LocalLogin("ann")), None, 2L),
      now~,
    )
    .issue_invitation(
      sam,
      @accounts.InvitationId(id("6")),
      offer("7", Password(@accounts.LocalLogin("bob")), None, 900L),
      now=@app.UnixMillis(3L),
    )
    .withdraw_invitation(
      sam,
      @accounts.InvitationId(id("6")),
      now=@app.UnixMillis(3L),
    )
    .issue_invitation(
      sam,
      @accounts.InvitationId(id("8")),
      offer("e", Password(@accounts.LocalLogin("eve")), None, 900L),
      now=@app.UnixMillis(3L),
    )
  assert_eq(joined.invitations().map(i => i.state), [
    Accepted(lee),
    Expired,
    Withdrawn,
    Offered,
  ])
  let text = ToJson::to_json(InstanceFile::of(joined)).stringify()
  let file : InstanceFile = @json.from_json(@json.parse(text))
  assert_true(file.parse() == joined)
  // The file has one spelling of a login.
  let loud : InstanceFile = @json.from_json(
    @json.parse(text.replace_all(old="\"eve\"", new="\"Eve\"")),
  )
  assert_true((Some(loud.parse()) catch { _ => None }) is None)
}
