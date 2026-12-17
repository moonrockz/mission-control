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
) -> (Site, Entrance, @core.ClientId) {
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
      assert_true(read_stored_setup(path).account_id is Some(_))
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
async test "each entry refuses a view that signed out, and the other callers continue" {
  with_case(async fn(case) {
    let (site, entrance, client) = case.viewed_site()
    let app = site.app
    let name = @app.list_projects.name()
    let hub = parse_raw_http_request(
      request_text(site.login.port, "GET /hub", [
        ("Cookie", entrance.cookie.split_once(";").unwrap().0.to_owned()),
        bearer(entrance.key.to_text()),
      ]),
    ).unwrap()
    let key = hub_key(hub)
    assert_true(site.has_user(hub, key))
    ignore(site.call(View(client), name, {}))
    app.sign_out(client)
    // The cookie and the key are still correct, and they are not a user.
    assert_true(site.login.is_view(hub, key))
    assert_false(site.has_user(hub, key))
    assert_eq(
      refusal_text(() => ignore(site.call(View(client), name, {}))),
      Some(SIGNED_OUT),
    )
    ignore(site.call(Program, name, {}))
    assert_true(
      site.account_test_call({ "operation": "start" }).status is Success,
    )
    // An agent keeps its own grant, and it does not become the owner.
    ignore(site.call(Agent, name, {}))
    assert_eq(refusal_text(() => ignore(app.actor(Agent))), Some(NOT_PERMITTED))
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
    let name = @app.list_profiles.name()
    ignore(site.call(View(client), name, {}))
    site.app.profiles_cache = None
    let ran = Ref(false)
    end.val = () => {
      ran.val = true
      site.app.sign_out(client)
    }
    assert_eq(
      refusal_text(() => ignore(site.call(View(client), name, {}))),
      Some(SIGNED_OUT),
    )
    assert_true(ran.val)
  })
}

///|
async test "a command without a class does not run for the owner" {
  with_case(async fn(case) {
    let app = case.app
    let owner = app.actor(Program)
    let permit = async fn(user : Actor, command : String) {
      refusal_text(() => app.permit(user, command, {}))
    }
    assert_eq(permit(owner, "list_projects"), None)
    assert_eq(permit(owner, "made_up"), Some(NOT_PERMITTED))
    // Nothing to decide is not a permission.
    assert_false(app.allows(owner, []))
    // Another Account gets nothing from this instance.
    let other : Actor = { account: app.new_account_id(), client: None, }
    assert_eq(permit(other, "list_projects"), Some(NOT_PERMITTED))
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
async test "the Account in memory follows each save, also one that failed late" {
  with_case(async fn(case) {
    let fail_late = Ref(false)
    let path = case.app.folder.file("setup.json")
    with_setup_app(
      case,
      async fn(app) {
        let save = async fn(persona : String) {
          app.guided_setup({
            project: None,
            workspace: None,
            action: Persona(persona),
          })
        }
        let on_disk = async fn() { read_stored_setup(path).account_id }
        // The owner of a new instance keeps the same Account at the first save.
        let first = app.current_owner()
        ignore(save("engineer"))
        assert_eq(on_disk(), Some(first))
        assert_eq(app.current_owner(), first)
        // This write completes, and the server cannot know that.
        fail_late.val = true
        let other = app.new_account_id()
        assert_eq(
          refusal_text(() => {
            app.write_stored_setup({
              ..read_stored_setup(path),
              account_id: Some(other),
            })
          }),
          Some("Cannot save setup.json. Check the instance folder."),
        )
        assert_eq(on_disk(), Some(other))
        assert_eq(app.current_owner(), other)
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
    let (site, _, client) = case.viewed_site(app={
      ..case.app,
      diagnostic_now: () => {
        (end.val)()
        clock()
      },
    })
    let add = async fn() {
      refusal_text(() => {
        ignore(
          site.call(View(client), @app.add_project.name(), {
            "path": below(case.app.folder.path(), "private"),
          }),
        )
      })
    }
    guard add() is Some(text) else { fail("the folder is there") }
    assert_true(text.contains("private"))
    end.val = () => site.app.sign_out(client)
    assert_eq(add(), Some(SIGNED_OUT))
  })
}

///|
async test "a failed save does not end the work that already runs" {
  with_case(async fn(case) {
    write_private(case.app.folder.file("setup.json"), version_three())
    let app = case.app
    let program = app.actor(Program)
    let client = @core.ClientId("1".repeat(64))
    app.open_launch(client)
    let window = app.actor(View(client))
    app.sessions.doubt()
    assert_true(app.is_current(program))
    assert_true(app.is_current(window))
    // The next request reads the file, and the same user continues.
    assert_eq(app.actor(Program).account, program.account)
    assert_false(app.sessions.in_doubt)
    assert_eq(app.actor(View(client)).account, window.account)
  })
}

///|
async test "a read that started before a save does not bring the old Account back" {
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
    let saved = app.new_account_id()
    @async.with_task_group(group => {
      let late = group.spawn(() => app.current_owner())
      reading.get()
      app.write_stored_setup({
        ..read_stored_setup(path),
        account_id: Some(saved),
        history: [],
        entries: [],
      })
      app.sessions.doubt()
      ignore(release.try_put(()) catch { _ => false })
      assert_eq(late.wait(), saved)
      assert_eq(app.current_owner(), saved)
    })
    assert_eq(reads.val, 2)
  })
}
