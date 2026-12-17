///|
/// The records after the owner asked for an explicit sign-in, or of a shared
/// instance. No client can make such a change yet.
fn App::needs_sign_in(self : App, owner : @app.AccountId) -> Unit raise {
  let instance = @accounts.Instance::shared(
    @accounts.InstanceId("1".repeat(64)),
    owner,
    Password(@accounts.LocalLogin("sam")),
    PasswordOrGitHub,
  )
  self.sessions.saved(instance)
  self.settle_sessions(instance)
}

///|
async fn refusal_text(run : async () -> Unit) -> String? {
  try run() catch {
    Refusal(text) => Some(text)
    error => raise error
  } noraise {
    _ => None
  }
}

///|
/// A site with one view that opened a link.
async fn Case::viewed_site(
  self : Case,
  app~ : App = self.app,
) -> (Site, Entrance, @accounts.ClientId) {
  let site = { ..self, app, }.github_site(GitHubAttempts())
  let entrance = site.login.open_session({ surface: Browser, project: None, })
  site.open_user(entrance)
  (site, entrance, client_of_key(entrance.key.to_text()).unwrap())
}

///|
async test "the owner keeps access from the first use through the first save" {
  with_server(async fn(place, running) {
    let path = place.options().folder.file("setup.json")
    let setup = (action : @app.SetupAction) => {
      let request : @app.SetupRequest = {
        project: None,
        workspace: None,
        action,
      }
      ToJson::to_json(request)
    }
    open_session(running).with_view(view => {
      assert_true(view.call("app:list_projects", {}) is Ok(_))
      assert_true(view.call("app:guided_setup", setup(Status)) is Ok(_))
      assert_eq(control_call(running, "list_projects", {}).status, 200)
      // A read keeps the folder as it is.
      assert_false(@fs.exists(path))
      assert_true(
        view.call("app:guided_setup", setup(Persona("architect"))) is Ok(_),
      )
      assert_true(read_stored_setup(path).owner is Recorded(_))
      // The same view continues, and it still gets events.
      assert_true(view.call("app:list_projects", {}) is Ok(_))
      let added = view.start("app:add_project", { "path": place.make("docs") })
      assert_eq(view.event().0, "app:projects_changed")
      assert_true(view.reply(added) is Ok(_))
    })
  })
}

///|
async test "an older setup file gives its owner access without a change of the file" {
  with_place(async fn(place) {
    let options = place.options()
    let path = options.folder.file("setup.json")
    make_private_folder(options.folder.path())
    write_private(path, version_three())
    place.serve(options, (running, _) => {
      open_session(running).with_view(view => {
        assert_true(view.call("app:list_projects", {}) is Ok(_))
      })
      assert_eq(control_call(running, "list_projects", {}).status, 200)
      assert_eq(@fs.read_file(path).text(), version_three())
    })
  })
}

///|
async test "a setup file that nobody can read stops the work, and a repair starts it again" {
  with_place(async fn(place) {
    let options = place.options()
    let path = options.folder.file("setup.json")
    make_private_folder(options.folder.path())
    write_private(path, "{\"version\":4,<b>")
    place.serve(options, (running, _) => {
      let secret = [secret_of(running)]
      let answer = send(
        running.port,
        "GET \{link_of(running, "surface=browser")}",
      )
      assert_eq(answer.status, 422)
      assert_eq(answer.header("set-cookie"), "")
      assert_true(answer.body.contains("Restore the instance file"))
      let call = control_call(running, "list_projects", {})
      assert_eq(call.status, 422)
      assert_true(call.error().contains("setup.json"))
      for
        line in ["POST /api/tools/list", "GET /api/agents/sessions/one/stream"] {
        let refused = send(running.port, line, headers=secret)
        assert_eq(refused.status, 422, msg=line)
        assert_false(refused.body.contains("tools"))
      }
      // The operator can still see and stop the server.
      assert_eq(control(running, "GET /control/status").status, 200)
      write_private(path, version_three())
      open_session(running).with_view(view => {
        assert_true(view.call("app:list_projects", {}) is Ok(_))
      })
    })
  })
}

///|
async test "each entry refuses the owner of a launch when the instance needs a sign-in" {
  with_case(async fn(case) {
    let (site, entrance, client) = case.viewed_site()
    let owner = site.app.actor(View(client)).account
    let name = @app.list_projects.name()
    let hub = parse_raw_http_request(
      request_text(site.login.port, "GET /hub", [
        ("Cookie", entrance.cookie.split_once(";").unwrap().0.to_owned()),
        bearer(entrance.key.to_text()),
      ]),
    ).unwrap()
    let key = hub_key(hub)
    assert_true(site.has_user(hub, key))
    assert_true(site.app.sees_events(client))
    ignore(site.call(View(client), name, {}))
    ignore(site.call(Program, name, {}))
    assert_true(
      site.account_test_call({ "operation": "start" }).status is Success,
    )
    site.app.needs_sign_in(owner)
    // The cookie and the key are still correct, and they are not a user.
    assert_true(site.login.is_view(hub, key))
    assert_false(site.has_user(hub, key))
    assert_false(site.app.sees_events(client))
    for caller in [Caller::View(client), Program] {
      assert_eq(
        refusal_text(() => ignore(site.call(caller, name, {}))),
        Some(SIGNED_OUT),
      )
    }
    assert_true(
      site.account_test_call({ "operation": "start" }).status is Forbidden,
    )
    assert_eq(
      refusal_text(() => site.app.open_launch(client)),
      Some(SIGNED_OUT),
    )
    // An agent keeps its own grant, and it does not become the owner.
    ignore(site.call(Agent, name, {}))
    assert_eq(
      refusal_text(() => ignore(site.app.actor(Agent))),
      Some(NOT_PERMITTED),
    )
  })
}

///|
async test "a reply stays private when the access ends while the command runs" {
  with_case(async fn(case) {
    let end : Ref[() -> Unit] = Ref(() => ())
    let machine = FakeMachine::FakeMachine(on_run=_ => {
      (end.val)()
      NotInstalled
    })
    let (site, _, client) = case.viewed_site(app={
      ..case.app,
      machine: machine as &Machine,
    })
    let owner = site.app.actor(View(client)).account
    let name = @app.list_profiles.name()
    ignore(site.call(View(client), name, {}))
    for caller in [Caller::View(client), Program] {
      site.app.profiles_cache = None
      site.app.sessions.doubt()
      site.app.open_launch(client)
      let ran = Ref(false)
      end.val = () => {
        ran.val = true
        site.app.needs_sign_in(owner) catch {
          _ => ()
        }
      }
      assert_eq(
        refusal_text(() => ignore(site.call(caller, name, {}))),
        Some(SIGNED_OUT),
      )
      assert_true(ran.val)
    }
  })
}

///|
async test "a user of a shared instance gets one refusal, and the command does not run" {
  with_case(async fn(case) {
    let app = case.app
    let owner = app.new_account_id()
    app.needs_sign_in(owner)
    let user : Actor = { account: owner, session: None, }
    let permit = async fn(command : String, request : Json) {
      refusal_text(() => app.permit(user, command, request))
    }
    let project : Json = "urn:mc:proj:search-11223344"
    let status : @app.SetupRequest = {
      project: None,
      workspace: None,
      action: Status,
    }
    assert_eq(permit("app_info", {}), None)
    assert_eq(permit("list_profiles", {}), None)
    assert_eq(permit("guided_setup", ToJson::to_json(status)), None)
    for
      (command, request) in (
        [
          ("list_projects", {}),
          ("stop_app", {}),
          ("list_diagnostics", {}),
          ("list_workspaces", project),
          ("list_workspaces", {}),
          ("guided_setup", { "action": "unknown" }),
          (
            "guided_setup",
            ToJson::to_json({
              ..status,
              project: Some(@json.from_json(project)),
            }),
          ),
          ("made_up", {}),
        ] : Array[(String, Json)]) {
      assert_eq(permit(command, request), Some(NOT_PERMITTED), msg=command)
    }
  })
}

///|
async test "two opened links are two clients, and neither text gives the view key" {
  with_case(async fn(case) {
    let (site, first, client) = case.viewed_site()
    let second = site.login.open_session({ surface: Desktop, project: None, })
    let other = client_of_key(second.key.to_text()).unwrap()
    assert_true(client != other)
    assert_false(client.to_string().contains(first.key.to_text()))
    // A login without a user is not enough.
    assert_false(site.app.has_session(other))
    assert_eq(
      refusal_text(() => {
        ignore(site.call(View(other), @app.list_projects.name(), {}))
      }),
      Some(SIGNED_OUT),
    )
    site.app.sign_out(client)
    assert_false(site.app.has_session(client))
  })
}

///|
/// Replace the trusted launch of a client with a signed-in user of a shared
/// instance. No client can do this yet.
fn App::share_with(
  self : App,
  client : @accounts.ClientId,
  owner : @app.AccountId,
) -> Unit raise {
  self.needs_sign_in(owner)
  let instance = self.sessions.records.unwrap()
  self.admit(
    instance.sign_in(
      instance.begin_sign_in(client),
      Password(@accounts.LocalLogin("sam")),
      @accounts.UserSessionId("5".repeat(64)),
      server=self.server_run(),
    ),
  )
}

///|
async test "a signed-in user of a shared instance gets their own commands, and no event of the owner" {
  with_case(async fn(case) {
    let (site, entrance, client) = case.viewed_site()
    let app = site.app
    let owner = app.actor(View(client)).account
    let handlers = site.handlers()
    let events : Array[String] = []
    let view = (handlers.view_of)(entrance.key.to_text()).unwrap()
    assert_true(view.client == client)
    site.views.connections["one"] = {
      surface: Desktop,
      client,
      post: (name, _) => events.push(name.to_string()),
      close: () => (),
    }
    site.views.sees_events = client => app.sees_events(client)
    let shown = @app.ProjectId("urn:mc:proj:search-11223344")
    let wait = () => app.waiting = @core.WaitingProject(shown, (app.now)())
    let window : ViewLogin = { surface: Desktop, client, }
    let call = async fn(command : String) {
      refusal_text(() => ignore((handlers.call)("one", client, command, {})))
    }
    wait()
    assert_true((handlers.greeting)(window) is Some(_))
    site.views.publish("projects_changed", [])
    assert_eq(events.length(), 1)
    assert_eq(call("list_projects"), None)
    app.share_with(client, owner)
    wait()
    assert_true((handlers.greeting)(window) is None)
    site.views.publish("projects_changed", [])
    assert_eq(events.length(), 1)
    assert_eq(call("app_info"), None)
    assert_eq(call("list_projects"), Some(NOT_PERMITTED))
    app.sign_out(client)
    assert_eq(call("app_info"), Some(SIGNED_OUT))
    // Nothing to decide is not a permission.
    assert_false(app.allows({ account: owner, session: None, }, []))
  })
}

///|
async test "a GitHub link stops when the access ends during the verification" {
  with_case(async fn(case) {
    let end : Ref[() -> Unit] = Ref(() => ())
    let identity : @app.GitHubIdentity = { id: "123", login: "sam", }
    let machine = FakeMachine::FakeMachine(on_run=_ => {
      (end.val)()
      Exited(code=0, stdout=ToJson::to_json(identity).stringify(), stderr="")
    })
    let app = { ..case.app, machine: machine as &Machine, }
    let site = { ..case, app, }.github_site(GitHubAttempts())
    let owner = app.actor(Program).account
    let verify = async fn() {
      site.account_test_call(
        { "operation": "verify", "method": "gh" },
        handle=site.test_start(),
      )
    }
    assert_true(verify().status is Success)
    end.val = () => app.needs_sign_in(owner) catch { _ => () }
    let late = verify()
    assert_false(late.status is Success)
    assert_false(@utf8.decode(late.body).contains("sam"))
  })
}

///|
async test "the records in memory follow each save, also one that failed late" {
  with_case(async fn(case) {
    let fail_late = Ref(false)
    let path = case.app.folder.file("setup.json")
    write_private(path, version_three())
    with_setup_app(
      case,
      async fn(app) {
        let sam : @app.SetupAction = Record({
          party: { kind: Individual, name: "Sam", identifier: None, },
          relation: None,
        })
        let save = async fn(action : @app.SetupAction) {
          app.guided_setup({ project: None, workspace: None, action, })
        }
        let on_disk = async fn() {
          guard read_stored_setup(path).owner is Recorded(state) else {
            fail("no records")
          }
          state.instance
        }
        assert_true(app.current_instance().accounts()[0].methods.is_empty())
        ignore(save(sam))
        ignore(save(Persona("engineer")))
        assert_false(app.current_instance().accounts()[0].methods.is_empty())
        assert_true(app.current_instance() == on_disk())
        app.needs_sign_in(app.new_account_id())
        fail_late.val = true
        assert_eq(
          refusal_text(() => ignore(save(Persona("architect")))),
          Some("Cannot save setup.json. Check the instance folder."),
        )
        assert_true(app.current_instance() == on_disk())
      },
      replace=async fn(path, text) nocancel {
        write_private(path, text)
        guard !fail_late.val else { fail("the disk is full") }
      },
    )
  })
}

///|
async test "the text of an error stays private when the access ended" {
  with_case(async fn(case) {
    let end : Ref[() -> Unit] = Ref(() => ())
    let clock = case.app.diagnostic_now
    let (site, _, _) = case.viewed_site(app={
      ..case.app,
      diagnostic_now: () => {
        (end.val)()
        clock()
      },
    })
    let owner = site.app.actor(Program).account
    let add = async fn() {
      refusal_text(() => {
        ignore(
          site.call(Program, @app.add_project.name(), {
            "path": below(case.app.folder.path(), "private"),
          }),
        )
      })
    }
    guard add() is Some(text) else { fail("the folder is there") }
    assert_true(text.contains("private"))
    end.val = () => site.app.needs_sign_in(owner) catch { _ => () }
    assert_eq(add(), Some(SIGNED_OUT))
  })
}

///|
async test "a failed save does not end the work that already runs" {
  with_case(async fn(case) {
    write_private(case.app.folder.file("setup.json"), version_three())
    let app = case.app
    let program = app.actor(Program)
    app.open_launch(view("1"))
    let window = app.actor(View(view("1")))
    app.sessions.doubt()
    assert_true(app.is_current(program))
    assert_true(app.is_current(window))
    assert_true(app.sees_events(view("1")))
    // The next request reads the file, and the same user continues.
    assert_eq(app.actor(Program).account, program.account)
    assert_false(app.sessions.in_doubt)
    assert_eq(app.actor(View(view("1"))).account, window.account)
  })
}

///|
async test "a read that started before a save does not bring the old records back" {
  with_case(async fn(case) {
    let app = case.app
    let path = app.folder.file("setup.json")
    write_private(path, version_three())
    let reading : @aqueue.Queue[Unit] = @aqueue.Queue(kind=Unbounded)
    let release : @aqueue.Queue[Unit] = @aqueue.Queue(kind=Unbounded)
    let reads = Ref(0)
    app.sessions.read = async fn(path) raise Refusal {
      reads.val += 1
      let old = read_stored_setup(path)
      if reads.val == 1 {
        ignore(reading.try_put(()) catch { _ => false })
        release.get() catch {
          _ => ()
        }
      }
      old
    }
    @async.with_task_group(group => {
      let late = group.spawn(() => app.current_instance())
      reading.get()
      ignore(
        app.guided_setup({
          project: None,
          workspace: None,
          action: Persona("engineer"),
        }),
      )
      let saved = app.current_instance()
      app.sessions.doubt()
      ignore(release.try_put(()) catch { _ => false })
      assert_true(late.wait() == saved)
      assert_true(app.current_instance() == saved)
    })
    assert_eq(reads.val, 2)
  })
}
