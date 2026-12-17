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
/// An app over the same folder. `replace` and `random` can fail.
async fn with_setup_app(
  case : Case,
  run : async (App) -> Unit,
  random~ : (Int32) -> Bytes? = @env.rand,
  replace~ : async (String, String) -> Unit nocancel = write_private,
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
    with_setup_app(case, async fn(app) {
      assert_eq(app.guided_setup(setup_status).data, before.data)
      assert_eq(@fs.read_file(path).text(), original)
      ignore(app.guided_setup(setup_edit))
    })
    let after = read_stored_setup(path)
    assert_eq(after.account_id, before.account_id)
    assert_eq(after.data, { ..before.data, persona: Some("engineer"), })
    assert_eq(
      after.history.map(e => e.action),
      before.history.map(e => e.action),
    )
    assert_true(after.entries == before.entries)
    // The file has the same parts as before.
    guard @json.parse(original)
      is {
        "github_history": history,
        "github_store": entries,
        "setup": { "account": account, "records": records, .. },
        ..
      } &&
      @json.parse(@fs.read_file(path).text())
      is {
        "version": 4,
        "account_id": owner,
        "github_history": new_history,
        "github_store": new_entries,
        "setup": { "account": new_account, "records": new_records, .. },
        ..
      } else {
      fail("expected version 4")
    }
    assert_eq(owner, Json::string("a".repeat(64)))
    assert_eq(new_history, history)
    assert_eq(new_entries, entries)
    assert_eq(new_account, account)
    assert_eq(new_records, records)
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
    assert_eq(after.account_id, before.account_id)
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
async test "a link without an Individual stays after a restart, and only in version 4" {
  with_case(async fn(case) {
    let path = case.app.folder.file("setup.json")
    let identity : @app.GitHubIdentity = { id: "7", login: "sam", }
    let data : @app.SetupData = {
      ..@app.SetupData::empty(),
      version: 2,
      account: Some({ person: None, identities: [identity], }),
    }
    with_setup_app(case, async fn(app) {
      ignore(app.save_setup(read_stored_setup(path), data, None))
    })
    assert_eq(read_stored_setup(path).data, data)
    with_setup_app(case, async fn(app) {
      assert_eq(app.refuses(setup_edit), None)
    })
    let saved = read_stored_setup(path)
    assert_eq(saved.data.account, data.account)
    assert_eq(saved.data.persona, Some("engineer"))
    // An earlier release could not write such a file.
    let text = @fs.read_file(path).text()
    let older = text.replace(old="\"version\":4", new="\"version\":3")
    assert_true(older != text)
    let inner = ToJson::to_json(data).stringify()
    for text in [older, inner] {
      assert_true((Some(decode_setup(text)) catch { _ => None }) is None)
    }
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
      // Only a file without an Account ID needs a new one.
      if read_stored_setup(path).account_id is None {
        with_setup_app(
          case,
          async fn(app) { assert_true(app.refuses(setup_edit) is Some(_)) },
          random=_ => None,
        )
        assert_eq(@fs.read_file(path).text(), original)
      }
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
    let file : SetupFile = @json.from_json(@json.parse(good))
    guard file.setup.account is Some(account) &&
      file.github_store is Some([entry, ..]) else {
      fail("expected an Account")
    }
    let with_account = (account : @app.PersonalAccount) => {
      ..file,
      setup: { ..file.setup, account: Some(account), },
    }
    let damaged = [
      { ..file, version: 5, },
      { ..file, account_id: "short", },
      // The history of a different Account.
      { ..file, account_id: "d".repeat(64), },
      { ..file, setup: { ..file.setup, version: 1, }, },
      { ..file, setup: { ..file.setup, persona: Some("owner"), }, },
      { ..file, setup: { ..file.setup, records: [], }, },
      // Nobody has this Account.
      with_account({ person: None, identities: [], }),
      with_account({
        ..account,
        identities: [account.identities[0], account.identities[0]],
      }),
      with_account({ ..account, identities: [], }),
      {
        ..file,
        github_history: file.github_history.mapi((i, e) => {
          if i == 1 {
            { ..e, action: "rename", }
          } else {
            e
          }
        }),
      },
      { ..file, github_store: Some([entry, entry]), },
      { ..file, github_store: Some([{ ..entry, subject: "11", }]), },
    ]
    let texts = damaged.map(f => ToJson::to_json(f).stringify())
    // The next save would lose a field that this reader does not know.
    for
      place in [
        "{\"version\":4", "\"setup\":{", "\"account\":{", "\"party\":{", "\"github_history\":[{",
        "\"github_store\":[{",
      ] {
      let start = place.find("{").unwrap() + 1
      let text = good.replace(
        old=place,
        new=place[:start].to_owned() +
          "\"later\":[1]," +
          place[start:].to_owned(),
      )
      assert_true(text != good, msg=place)
      texts.push(text)
    }
    // The next save would write this time in another way.
    let signed = good.replace(old="\"at\":\"", new="\"at\":\"+")
    assert_true(signed != good)
    texts.push(signed)
    texts.push(good.replace(old="\"setup\":", new="\"setup\":{},\"setup\":"))
    texts.push(good.replace(old="\"setup\":", new="\"other\":"))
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
    })
  })
}
