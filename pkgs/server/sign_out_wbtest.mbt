///|
async fn Session::sign_out(self : Session) -> Answer {
  send(self.port, "POST /session/end", headers=[
    self.cookie_header(),
    bearer(self.key),
  ])
}

///|
async test "a browser signs out, and the other clients continue" {
  with_server(async fn(place, running) {
    let port = running.port
    let link = link_of(running, "surface=browser")
    let first = open_link(port, link)
    let second = open_link(port, link)
    let window = open_session(running, query="surface=desktop")
    second.with_view(other => {
      first.with_view(view => {
        let answer = first.sign_out()
        assert_eq(answer.status, 204)
        // The browser forgets the cookie of this server only.
        let name = first.cookie.split_once("=").unwrap().0
        assert_eq(
          answer.header("set-cookie"),
          "\{name}=; Path=/; Max-Age=0; HttpOnly; SameSite=Strict",
        )
        // The open connection ends, also for a client that does not leave.
        let ended = Some(view.next_non_diagnostic()) catch { _ => None }
        assert_true(ended is (None | Some({ "type": Number(7, ..), .. })))
      })
      let headers = [first.cookie_header(), bearer(first.key)]
      for
        line in [
          "GET /session", "POST /session/end", "POST /hub/negotiate?negotiateVersion=1",
          "GET /", "GET /app.js", "GET /review-frame",
        ] {
        assert_eq(send(port, line, headers~).status, 403, msg=line)
      }
      assert_eq(upgrade_status(port, "", headers), 403)
      // The link ended also, or a user of the same computer could open it again.
      assert_eq(send(port, "GET \{link}").status, 403)
      // The second browser, the window and the command line continue.
      assert_eq(running.views(), 1)
      let added = other.start("app:add_project", { "path": place.make("docs") })
      assert_eq(other.event().0, "app:projects_changed")
      assert_true(other.reply(added) is Ok(_))
    })
    for session in [second, window] {
      let headers = [session.cookie_header(), bearer(session.key)]
      assert_eq(send(port, "GET /session", headers~).status, 204)
      assert_eq(session.page("GET /").status, 200)
    }
    assert_eq(control_call(running, "list_projects", {}).status, 200)
    // A new link opens the same browser again.
    open_session(running).with_view(view => {
      assert_true(view.call("app:list_projects", {}) is Ok(_))
    })
  })
}

///|
async test "a sign-out ends each session that the browser opened" {
  with_server(async fn(place, running) {
    let port = running.port
    let tab = ("X-Mission-Control-Client", "a".repeat(64))
    let older = link_of(running, "surface=browser")
    let newer = link_of(running, "surface=browser")
    // The same browser opened this one before it closed, so the server cannot know
    // that the two belong together.
    let earlier = link_of(running, "surface=browser")
    ignore(open_link(port, earlier))
    let elsewhere = open_link(port, older)
    let first = open_link(port, older)
    first.with_view(view => {
      let login = [first.cookie_header(), bearer(first.key), tab]
      let started = github_http(running, login, "start")
      guard started.json() is { "handle": String(review), .. } else {
        fail("no review: \{started.status}")
      }
      let second = session_of(
        port,
        send(port, "GET \{newer}", headers=[first.cookie_header()]),
      )
      let code_answer = control(running, "POST /control/code?surface=browser")
      guard code_answer.json() is { "code": String(code), .. } else {
        fail("no code: \{code_answer.body}")
      }
      let third_answer = send(port, "POST /session/redeem", headers=[
        second.cookie_header(),
        ("X-Mission-Control-Token", code),
      ])
      guard third_answer.json() is { "key": String(key), .. } &&
        third_answer.header("set-cookie").split_once(";") is Some((cookie, _)) else {
        fail("no session: \{third_answer.status}")
      }
      let third = { port, cookie: cookie.to_owned(), key, }
      assert_eq(third.sign_out().status, 204)
      let ended = Some(view.next_non_diagnostic()) catch { _ => None }
      assert_true(ended is (None | Some({ "type": Number(7, ..), .. })))
      for session in [first, second, third] {
        let headers = [session.cookie_header(), bearer(session.key)]
        assert_eq(send(port, "GET /session", headers~).status, 403)
        assert_eq(session.page("GET /app.js").status, 403)
      }
      assert_eq(github_http(running, login, "status", review~).status, 403)
    })
    for link in [earlier, older, newer] {
      assert_eq(send(port, "GET \{link}").status, 403)
    }
    // Another browser that opened the same link continues.
    elsewhere.with_view(view => {
      let added = view.start("app:add_project", { "path": place.make("docs") })
      assert_eq(view.event().0, "app:projects_changed")
      assert_true(view.reply(added) is Ok(_))
      assert_eq(running.views(), 1)
    })
  })
}

///|
async test "a connection that starts during a sign-out gets nothing" {
  with_server(async fn(_, running) {
    let session = open_session(running)
    let headers = [session.cookie_header(), bearer(session.key)]
    let path = "POST /hub/negotiate?negotiateVersion=1"
    guard send(session.port, path, headers~).json()
      is { "connectionToken": String(id), .. } else {
      fail("no token")
    }
    let port = session.port.to_int()
    let ws = @websocket.Conn::connect(
      "ws://127.0.0.1:\{port}/hub?id=\{id}&access_token=\{session.key}",
      headers={ "Cookie": session.cookie },
    )
    defer ws.close()
    // The server accepted the socket. The handshake comes after the sign-out.
    assert_eq(session.sign_out().status, 204)
    let text = "{\"protocol\":\"json\",\"version\":1}\{record_end}"
    let ended = @async.with_timeout(10_000, () => {
      ws.send_text(text)
      for ;; {
        ignore(ws.recv().read_all())
      }
    }) catch {
      @async.TimeoutError => false
      _ => true
    }
    assert_true(ended)
    assert_eq(running.views(), 0)
  })
}

///|
async test "nobody can sign out another client" {
  with_server(async fn(_, running) {
    let port = running.port
    let first = open_session(running)
    let second = open_session(running)
    let cookie = first.cookie_header()
    let cases : Array[Array[(String, String)]] = [
      [],
      [cookie],
      [bearer(first.key)],
      [cookie, bearer(second.key)],
      [second.cookie_header(), bearer(first.key)],
      [secret_of(running)],
      [cookie, bearer(first.key), ("Origin", "https://example.com")],
    ]
    for i, headers in cases {
      let answer = send(port, "POST /session/end", headers~)
      assert_eq(answer.status, 403, msg="case \{i}")
      assert_eq(answer.header("set-cookie"), "", msg="case \{i}")
    }
    let line = "POST /session/end?access_token=\{first.key}"
    assert_eq(send(port, line, headers=[cookie]).status, 403)
    for session in [first, second] {
      let headers = [session.cookie_header(), bearer(session.key)]
      assert_eq(send(port, "GET /session", headers~).status, 204)
    }
  })
}

///|
async test "a sign-out ends the link reviews of each tab, and no other review" {
  with_server(async fn(_, running) {
    let tab = (digit : String) => ("X-Mission-Control-Client", digit.repeat(64))
    let first = open_session(running)
    let second = open_session(running)
    let login = [first.cookie_header(), bearer(first.key)]
    let start = async fn(headers : Array[(String, String)]) {
      let answer = github_http(running, headers, "start")
      guard answer.json() is { "handle": String(handle), .. } else {
        fail("no review: \{answer.status}")
      }
      (headers, handle)
    }
    let ended = [start([..login, tab("a")]), start([..login, tab("b")])]
    let kept = [
      start([second.cookie_header(), bearer(second.key), tab("a")]),
      start([secret_of(running), tab("a")]),
    ]
    assert_eq(first.sign_out().status, 204)
    for item in ended {
      let (headers, review) = item
      assert_eq(github_http(running, headers, "confirm", review~).status, 403)
    }
    for item in kept {
      let (headers, review) = item
      assert_eq(github_http(running, headers, "status", review~).status, 200)
    }
  })
}

///|
async test "a save that a sign-out overtakes completes, and its result stays private" {
  with_case(async fn(case) {
    let backend = TestGitHubStore()
    let during : Ref[async () -> Unit] = Ref(() => ())
    let site = case.store_site(backend, save=(key, token) => {
      (during.val)()
      (immediate_store(backend).save)(key, token) is Ok(_)
    })
    let entrance = site.login.open_session({ surface: Browser, project: None, })
    site.open_user(entrance)
    let login = [
      ("Cookie", entrance.cookie.split_once(";").unwrap().0.to_owned()),
      bearer(entrance.key.to_text()),
    ]
    let ask = async fn(
      line : String,
      extra : Array[(String, String)],
      body : Json,
    ) {
      let text = request_text(site.login.port, line, [..login, ..extra])
      let request = parse_raw_http_request(text).unwrap()
      if line.contains("/session/end") {
        site.answer(request)
      } else {
        site.github_request(request, () => Ok(@utf8.encode(body.stringify())))
      }
    }
    let tab = ("X-Mission-Control-Client", "a".repeat(64))
    let post = "POST /api/account/github"
    let started = ask(post, [tab], { "operation": "start" })
    guard @json.parse(@utf8.decode(started.body))
      is { "handle": String(handle), .. } else {
      fail("no review")
    }
    let review = [tab, ("X-Mission-Control-Review", handle)]
    assert_true(ask(post, review, verify_test_pat()).status is Success)
    let choice = test_storage_choice(true, false)
    assert_true(ask(post, review, choice).status is Success)
    let ended : Array[Status] = []
    during.val = () => {
      ended.push(ask("POST /session/end", [], Json::null()).status)
    }
    let confirm : Json = {
      "operation": "confirm",
      "this_is_me": true,
      "remember": true,
    }
    let reply = ask(post, review, confirm)
    assert_true(ended is [NoContent])
    assert_true(reply.status is Forbidden)
    assert_eq(reply.body.length(), 0)
    assert_eq(backend.writes, 1)
    let saved = read_stored_setup(site.app.folder.file("setup.json"))
    assert_true(saved.account_id is Some(_))
  })
}

///|
async test "a sign-out removes what the client left waiting" {
  with_case(async fn(case) {
    let (site, entrance, client) = case.viewed_site()
    let closed : Array[String] = []
    for item in [("one", client), ("two", client)] {
      let (id, client) = item
      site.views.connections[id] = {
        surface: Browser,
        client,
        post: (_, _) => (),
        close: () => closed.push(id),
      }
    }
    let other = @core.ClientId("7".repeat(64))
    site.views.connections["three"] = {
      surface: Browser,
      client: other,
      post: (_, _) => (),
      close: () => closed.push("three"),
    }
    ignore(site.github.start({ digest: "tab", view: Some(client), }))
    ignore(site.github.start({ digest: "peer", view: Some(other), }))
    ignore(site.github.start({ digest: "program", view: None, }))
    let request = parse_raw_http_request(
      request_text(site.login.port, "POST /session/end", [
        ("Cookie", entrance.cookie.split_once(";").unwrap().0.to_owned()),
        bearer(entrance.key.to_text()),
      ]),
    ).unwrap()
    assert_true(site.answer(request).status is NoContent)
    assert_eq(closed, ["one", "two"])
    assert_eq(site.views.connections.keys().collect(), ["three"])
    assert_eq(site.github.live.keys().map(client => client.digest).collect(), [
      "peer", "program",
    ])
    assert_false(site.app.has_session(client))
    assert_eq(
      refusal_text(() => {
        ignore(site.call(View(client), @app.list_projects.name(), {}))
      }),
      Some(SIGNED_OUT),
    )
    assert_true(site.answer(request).status is Forbidden)
  })
}

///|
async test "the page of a view that signed out says how to come back" {
  with_server(async fn(_, running) {
    let cases = [
      ("GET /?signed_out=browser", "mission-control web", true),
      ("GET /?signed_out=desktop", "close this window", true),
      ("GET /", "This browser has no session", false),
      ("GET /?signed_out=%3Cb%3E", "This browser has no session", false),
    ]
    for item in cases {
      let (line, text, signed_out) = item
      let answer = send(running.port, line)
      assert_eq(answer.status, 403, msg=line)
      assert_true(answer.body.contains(text), msg=line)
      assert_eq(
        answer.body.contains("<h1>You are signed out</h1>"),
        signed_out,
        msg=line,
      )
      assert_false(answer.body.contains("<b>"), msg=line)
    }
    // The address changes nothing for a view that has a session.
    let page = open_session(running).page("GET /?signed_out=browser")
    assert_eq(page.status, 200)
  })
}

///|
/// Runs a confirmation of a view that waits for `lock`. The view signs out, and
/// the lock gets free with no wait between the two, so the confirmation goes on
/// as early as it can.
async fn App::confirm_during_sign_out(
  self : App,
  lock : @async.Mutex,
  name : String,
  request : Json,
) -> Unit {
  let views = Views()
  let secret = new_secret()
  let made : Ref[Site?] = Ref(None)
  let hub = HubServer::bind(None, views~, commands=self.operation_names(), handlers=port => {
    let site = Site::{
      app: self,
      github: GitHubAttempts(),
      triggers: None,
      login: Login(self.folder.name(), port~, secret~, now=self.now),
      views,
      stop: StopRequest(),
      log: _ => (),
      calls: 0,
      idle: Cond(),
    }
    made.val = Some(site)
    site.handlers()
  })
  let site = made.val.unwrap()
  @async.with_task_group(group => {
    group.spawn_bg(no_wait=true, allow_failure=true, () => hub.run(_ => ()))
    let entrance = site.login.open_session({ surface: Browser, project: None, })
    site.open_user(entrance)
    let session : Session = {
      port: hub.port,
      cookie: entrance.cookie.split_once(";").unwrap().0.to_owned(),
      key: entrance.key.to_text(),
    }
    session.with_view(view => {
      lock.acquire()
      ignore(view.start("app:" + name, request))
      @async.with_timeout(10_000, () => {
        while site.calls == 0 {
          @async.sleep(5)
        }
        // The confirmation passes its checks and then waits for the lock.
        @async.sleep(200)
      })
      assert_eq(site.calls, 1)
      let end = parse_raw_http_request(
        request_text(hub.port, "POST /session/end", [
          session.cookie_header(),
          bearer(session.key),
        ]),
      ).unwrap()
      let reply = site.end_session(end)
      lock.release()
      assert_true(reply.status is NoContent)
      site.finish_calls(Duration(10_000))
      assert_eq(site.calls, 0)
    })
    hub.stop(Duration(0))
    group.return_immediately(())
  })
}

///|
async test "a confirmation that waits during a sign-out changes nothing" {
  with_workspace_app(
    "kept",
    async fn(root) {
      init_repository(root)
      write_workspace_file(root, "README.md", "base")
      run_git(root, ["add", "README.md"])
      run_git(root, ["commit", "-qm", "initial"])
    },
    async fn(app, ws, root) {
      let request = setup_review(Registered(ws.project, Some(ws.workspace)))
      let review = app.repository_setup(request)
      assert_true(review.add.contains("kb/product.md"))
      let before = app.projects.to_file_text()
      let confirm = { ..request, confirm: Some(review.digest), }
      app.confirm_during_sign_out(
        app.repository_setup_lock,
        @app.repository_setup.name(),
        ToJson::to_json(confirm),
      )
      assert_false(@fs.exists(below(root, "kb")))
      assert_eq(app.projects.to_file_text(), before)
      let persona : @app.SetupRequest = {
        project: None,
        workspace: None,
        action: Persona("architect"),
      }
      app.confirm_during_sign_out(
        app.config_write_lock,
        @app.guided_setup.name(),
        ToJson::to_json(persona),
      )
      assert_false(@fs.exists(app.folder.file("setup.json").to_string()))
      // The same confirmations work for a client that stays.
      assert_eq(app.repository_setup(confirm).open, Some(ws))
      assert_true(@fs.exists(below(root, "kb/product.md")))
      assert_eq(app.guided_setup(persona).data.persona, Some("architect"))
    },
    fixture_timeout_ms=60000,
  )
}
