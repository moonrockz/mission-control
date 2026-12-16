// The upgrade of the private setup file, through a real server and its
// restarts (task 1.2 of `add-account-sign-in`).

///|
let owner : String = "a".repeat(64)

///|
priv struct Upgrade {
  home : @core.BaseFolder
  mut original : String
  mut refused : Bool
  mut account : String
  /// The work of the steps. Moonspec steps are synchronous, so the test records
  /// the steps first and runs the work of each scenario after that.
  work : Array[async () -> Unit]
}

///|
fn Upgrade::file(
  self : Upgrade,
  name : String,
  instance~ : @app.InstanceName = @app.InstanceName::dev(),
) -> String {
  self.home.instance(instance).file(name)
}

///|
async fn Upgrade::text(self : Upgrade) -> String {
  @fs.read_file(self.file("setup.json")).text()
}

///|
async fn Upgrade::put(
  self : Upgrade,
  text : String,
  instance~ : @app.InstanceName = @app.InstanceName::dev(),
) -> Unit {
  let folder = self.home.instance(instance)
  if !@fs.exists(folder.path()) {
    @fs.mkdir(folder.path(), permission=0o700, recursive=true)
  }
  @fs.write_file(folder.file("setup.json"), text, permission=0o600)
}

///|
/// Each call starts the server and stops it again.
async fn Upgrade::serve(
  self : Upgrade,
  run : async (@server.RunningServer) -> Unit,
  instance~ : @app.InstanceName = @app.InstanceName::dev(),
) -> Unit {
  @fixture.serve_once(
    self.home.instance(instance),
    { online: false, node: "", },
    run,
  )
}

///|
fn request(action : @app.SetupAction) -> @app.SetupRequest {
  { project: None, workspace: None, action, }
}

///|
async fn Upgrade::data(
  self : Upgrade,
  instance~ : @app.InstanceName = @app.InstanceName::dev(),
) -> @app.SetupData {
  let found = Ref(@app.SetupData::empty())
  self.serve(
    server => found.val = server.call(@app.guided_setup, request(Status)).data,
    instance~,
  )
  found.val
}

///|
async fn Upgrade::choose(self : Upgrade, persona : String) -> Unit {
  self.serve(server => {
    self.refused = try
      server.call(@app.guided_setup, request(Persona(persona)))
    catch {
      _ => true
    } noraise {
      _ => false
    }
  })
}

///|
/// The stored form of each version holds the same choices of Sam.
fn stored(version : Int32) -> String {
  let sam = "{\"kind\":\"Individual\",\"name\":\"Sam\"}"
  let research = "{\"kind\":\"Team\",\"name\":\"Research\"}"
  let account = if version == 1 {
    ""
  } else {
    "\"account\":{\"person\":\{sam},\"identities\":[{\"id\":\"9007199254740993\",\"login\":\"sam\"}]},"
  }
  let inner = if version == 1 { 1 } else { 2 }
  let setup = "{\"version\":\{inner},\"persona\":\"architect\",\{account}\"products\":[{\"product\":{\"name\":\"Reader\"}}],\"skipped\":[{\"step\":\"later\"}],\"records\":[{\"party\":\{research}},{\"party\":\{sam},\"relation\":{\"MemberOf\":\{research}}}]}"
  if version < 3 {
    return setup
  }
  fn event(subject : String, action : String) -> String {
    "{\"actor\":\"local\",\"account_id\":\"\{owner}\",\"provider\":\"github.com\",\"subject\":\"\{subject}\",\"action\":\"\{action}\",\"at\":\"5\",\"outcome\":\"saved\"}"
  }

  let active = "{\"subject\":\"9007199254740993\",\"position\":1,\"nonce\":\"" +
    "b".repeat(64) +
    "\",\"origin\":\"device\",\"phase\":\"active\"}"
  let retired = "{\"subject\":\"8\",\"position\":2,\"nonce\":\"" +
    "c".repeat(64) +
    "\",\"origin\":\"pat\",\"phase\":\"retired\"}"
  "{\"version\":3,\"account_id\":\"\{owner}\",\"setup\":\{setup},\"github_history\":[" +
  [
    event("9007199254740993", "link"),
    event("8", "link"),
    event("8", "disconnect"),
  ].join(",") +
  "],\"github_store\":[\{active},\{retired}]}"
}

///|
fn same_choices(data : @app.SetupData, persona : String) -> Unit raise {
  assert_eq(data.persona, Some(persona))
  assert_eq(data.products.map(l => l.product.name), ["Reader"])
  assert_eq(data.skipped.map(s => s.step), ["later"])
  assert_eq(data.records.length(), 2)
  assert_eq(data.records[1].summary(), "Sam belongs to Research")
}

///|
async fn Upgrade::owner(self : Upgrade) -> String {
  guard @json.parse(self.text())
    is {
      "version": 4,
      "instance": {
        "owner": String(id),
        "access": "PersonalLaunch",
        "accounts": [_],
        ..
      },
      "profiles": [{ "account": String(profile), .. }],
      ..
    } else {
    fail("expected one Account in version 4")
  }
  assert_eq(profile, id)
  id
}

///|
impl @moonspec.World for Upgrade with fn configure(self, setup) {
  let copy = "setup.before-version-4.json"
  fn step(work : async () -> Unit) -> Unit {
    self.work.push(work)
  }

  setup.given1("Sam has a setup file of version {int}", (version : Int32) => {
    step(() => {
      self.original = stored(version)
      self.put(self.original)
    })
  })
  setup.given0("Sam has no setup file", () => ())
  setup.given0("the instance folder does not accept the earlier copy", () => {
    step(() => @fs.mkdir(self.file(copy)))
  })
  setup.given1("Sam has an upgraded setup file that is {string}", (
    damage : String,
  ) => {
    step(() => {
      self.put(stored(3))
      self.choose("engineer")
      let good = self.text()
      self.original = damaged(good, damage)
      assert_true(self.original != good)
      self.put(self.original)
    })
  })
  setup.when0("Sam opens setup", () => step(() => ignore(self.data())))
  setup.when1("Sam chooses the persona {string} and restarts the server", (
    persona : String,
  ) => step(() => self.choose(persona)))
  setup.when1("Sam tries to choose the persona {string}", (persona : String) => {
    step(() => self.choose(persona))
  })
  setup.when1(
    "the folder accepts it again and Sam chooses the persona {string}",
    (persona : String) => {
      step(() => {
        @fs.rmdir(self.file(copy))
        self.choose(persona)
      })
    },
  )
  setup.when0("the browser and the CLI each save a first choice", () => {
    step(() => {
      self.serve(server => {
        let actions : Array[@app.SetupAction] = [
          Persona("engineer"),
          Skip({ project: None, step: "teams", }),
        ]
        @async.with_task_group(group => {
          for action in actions {
            group.spawn_bg(() => {
              ignore(server.call(@app.guided_setup, request(action)))
            })
          }
        })
      })
    })
  })
  setup.when0("Sam puts the earlier file into a new instance", () => {
    step(() => {
      self.put(
        @fs.read_file(self.file(copy)).text(),
        instance=@app.InstanceName("earlier"),
      )
    })
  })
  setup.then0("the setup file is the same as before", () => {
    step(() => assert_eq(self.text(), self.original))
  })
  setup.then0("Sam sees every earlier choice", () => {
    step(() => same_choices(self.data(), "architect"))
  })
  setup.then1("Sam sees every earlier choice with the persona {string}", (
    persona : String,
  ) => step(() => same_choices(self.data(), persona)))
  setup.then0("the setup file has version 4 with Sam as its one Account", () => {
    step(() => {
      ignore(self.owner())
      assert_false(self.refused)
    })
  })
  setup.then0("the earlier setup file is still beside it", () => {
    step(() => assert_eq(@fs.read_file(self.file(copy)).text(), self.original))
  })
  setup.then0(
    "the Account keeps its ID, link history and saved credential references",
    () => {
      step(() => {
        assert_eq(self.owner(), owner)
        guard @json.parse(self.original)
          is { "github_history": events, "github_store": entries, .. } &&
          @json.parse(self.text())
          is {
            "profiles": [
              {
                "github_history": kept_events,
                "github_store": kept_entries,
                ..
              },
            ],
            ..
          } else {
          fail("expected the link history")
        }
        assert_eq(kept_events, events)
        assert_eq(kept_entries, entries)
      })
    },
  )
  setup.then0("no GitHub link can sign in", () => {
    step(() => {
      guard @json.parse(self.text())
        is { "instance": { "methods": methods, .. }, .. } else {
        fail("expected methods")
      }
      assert_eq(methods, [
        {
          "key": { "GitHub": "9007199254740993" },
          "generation": "1",
          "binding": { "LinkOnly": Json::string(owner) },
        },
        { "key": { "GitHub": "8" }, "generation": "2", "binding": "Removed" },
      ])
    })
  })
  setup.then0("both choices are in one Account", () => {
    step(() => {
      self.account = self.owner()
      let data = self.data()
      assert_eq(data.persona, Some("engineer"))
      assert_eq(data.skipped.map(s => s.step), ["teams"])
    })
  })
  setup.then0("a restart keeps that Account", () => {
    step(() => {
      self.choose("architect")
      assert_eq(self.owner(), self.account)
    })
  })
  setup.then0("the server refuses and the setup file is the same as before", () => {
    step(() => {
      assert_true(self.refused)
      assert_eq(self.text(), self.original)
    })
  })
  setup.then0("a restart does not create another owner", () => {
    step(() => {
      self.serve(_ => ())
      assert_eq(self.text(), self.original)
    })
  })
  setup.then0(
    "the new instance shows the earlier choices and the same Account ID",
    () => {
      step(() => {
        let earlier = @app.InstanceName("earlier")
        same_choices(self.data(instance=earlier), "architect")
        let text = @fs.read_file(self.file("setup.json", instance=earlier)).text()
        assert_true(text.contains("\"account_id\":\"\{owner}\""))
      })
    },
  )
  setup.then1("the first instance still has the persona {string}", (
    persona : String,
  ) => step(() => same_choices(self.data(), persona)))
}

///|
fn damaged(good : String, damage : String) -> String raise {
  match damage {
    "cut short" => good[:good.length() - 20].to_owned()
    "from the future" => good.replace(old="\"version\":4", new="\"version\":5")
    "without its owner" =>
      good.replace(
        old="\"owner\":\"\{owner}\"",
        new="\"owner\":\"" + "d".repeat(64) + "\"",
      )
    "set to sign-in" =>
      good
      .replace(
        old="\"PersonalLaunch\"",
        new="{\"PersonalSignIn\":\"GitHubOnly\"}",
      )
      .replace(old="\"LinkOnly\"", new="\"SignIn\"")
    other => fail("unknown damage: \{other}")
  }
}

///|
async test "a personal instance keeps its facts through the upgrade" {
  let platform = @server.machine_platform()
  let tmp = @core.FolderPath(
    @fs.realpath(@fs.tmpdir(prefix="mc-accounts-")),
    platform,
  )
  defer @server.remove_tree(tmp)
  let scenarios : Array[Upgrade] = []
  @moonspec.run_or_fail(
    () => {
      let scenario = Upgrade::{
        home: @core.BaseFolder::of_env(platform, {
          "MISSION_CONTROL_HOME": tmp
          .child("home-\{scenarios.length()}")
          .to_string(),
        }) catch {
          _ => abort("the test has a home folder")
        },
        original: "",
        refused: false,
        account: "",
        work: [],
      }
      scenarios.push(scenario)
      scenario
    },
    @moonspec.RunOptions::RunOptions([
      @moonspec.FeatureSource::File(
        "accounts-acceptance/features/upgrade.feature",
      ),
    ]),
  )
  assert_eq(scenarios.filter(s => !s.work.is_empty()).length(), 11)
  for i, scenario in scenarios {
    for j, work in scenario.work {
      work() catch {
        err => fail("scenario \{i + 1}, step \{j + 1}: \{err}")
      }
    }
  }
}
