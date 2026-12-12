///|
async test "each control request needs the secret" {
  with_server(async fn(_, running) {
    let session = open_session(running)
    let wrong : Array[Array[(String, String)]] = [
      [],
      [("X-Mission-Control-Secret", "")],
      [("X-Mission-Control-Secret", "nope")],
      [secret_of(running), secret_of(running)],
      [session.cookie_header(), bearer(session.key)],
      [bearer(running.secret.to_text())],
    ]
    for i, headers in wrong {
      for
        line in [
          "GET /control/status", "POST /control/link?surface=browser", "POST /control/code?surface=browser",
          "POST /control/call?command=app_info&request=%7B%7D", "POST /control/stop",
        ] {
        let answer = send(running.port, line, headers~)
        assert_eq(answer.status, 403, msg="\{line}, case \{i}")
      }
    }
    // The server continues.
    assert_eq(control(running, "GET /control/status").status, 200)
  })
}

///|
/// Waits until the status has a number of views. A view that ends needs a moment.
async fn assert_views(
  running : RunningServer,
  views : Int32,
  browser_views~ : Int32? = None,
  desktop_views~ : Int32? = None,
) -> Unit {
  let b_views = browser_views.unwrap_or(views)
  let d_views = desktop_views.unwrap_or(0)
  let expected : Json = {
    "app": "mission-control",
    "instance": "dev",
    "version": "1.2.3",
    "views": ToJson::to_json(views),
    "browser_views": ToJson::to_json(b_views),
    "desktop_views": ToJson::to_json(d_views),
  }
  for tries = 0; ; tries = tries + 1 {
    let answer = control(running, "GET /control/status")
    assert_eq(answer.header("content-type"), "application/json")
    if answer.json() == expected {
      return
    }
    assert_true(tries < 200, msg=answer.body)
    @async.sleep(10)
  }
}

///|
async test "the status has the instance, the version and the number of views" {
  with_server(async fn(_, running) {
    assert_views(running, 0)
    open_session(running).with_view(_ => {
      assert_views(running, 1, browser_views=Some(1), desktop_views=Some(0))
      open_session(running, query="surface=desktop").with_view(_ => {
        assert_views(running, 2, browser_views=Some(1), desktop_views=Some(1))
      })
      assert_views(running, 1, browser_views=Some(1), desktop_views=Some(0))
    })
    assert_views(running, 0)
  })
}

///|
async test "a link needs a kind of view and a project ID" {
  with_server(async fn(_, running) {
    for
      query in [
        "", "surface=", "surface=tv", "project=1", "surface=browser&project=", "surface=browser&project=0",
        "surface=browser&project=-1", "surface=browser&project=x", "surface=browser&project=1%22",
        "surface=browser&project=0x1", "surface=browser&project=99999999999", "surface=browser&project=1_0",
      ] {
      let answer = control(running, "POST /control/link?\{query}")
      assert_eq(answer.status, 400, msg=query)
      assert_true(answer.error().length() > 0)
    }
    let sample = "urn:mc:proj:sample-a1b2c3d4"
    let target = link_of(
      running,
      "surface=desktop&project=\{@percent.encode(sample)}",
    )
    let largest = send(running.port, "GET \{target}").body
    assert_true(largest.contains("\"/#/projects/\{sample}\""))
  })
}

///|
async test "a control call does a command of the app" {
  with_server(async fn(place, running) {
    let path = place.make("a b&c#d%20+é=1")
    let added = control_call(running, "add_project", { "path": path })
    assert_eq(added.status, 200, msg=added.body)
    let added : @app.AddedProject = @json.from_json(added.json())
    assert_eq(added.project.path, path)
    assert_eq(
      control_call(running, "list_projects", {}).json(),
      ToJson::to_json([added.project]),
    )
    assert_eq(control_call(running, "app_info", {}).json(), {
      "instance": "dev",
      "version": "1.2.3",
      "workflow_contract_version": ToJson::to_json(
        @app.workflow_contract_version,
      ),
    })
  })
}

///|
async test "a control call that is not correct" {
  with_server(async fn(place, running) {
    let nope = below(place.folder, "nope")
    let refused = control_call(running, "add_project", { "path": nope })
    assert_eq(refused.status, 422)
    assert_eq(refused.error(), "\{nope} does not exist")
    let call = async fn(query) {
      control(running, "POST /control/call?\{query}")
    }
    for name in ["nope", "", "app:app_info", "choose_folder"] {
      let answer = call("command=\{name}&request=%7B%7D")
      assert_eq(answer.status, 404, msg=name)
      assert_true(answer.error().length() > 0)
    }
    for
      query in [
        "",
        "request=%7B%7D",
        "command=app_info",
        "command=app_info&request=",
        "command=app_info&request=%7B",
        "command=app_info&request=1",
        "command=add_project&request=%7B%7D",
        "command=open_project&request=0",
        "command=app_info&request=%FF%7B%7D",
        // Many levels.
        "command=app_info&request=" + "%5B".repeat(largest_request),
      ] {
      let answer = call(query)
      assert_eq(answer.status, 400, msg=query)
      assert_true(answer.error().length() > 0)
    }
    assert_eq(control(running, "GET /control/status").status, 200)
  })
}

///|
async test "a control request has a size limit and no body" {
  with_server(async fn(_, running) {
    let long = "a".repeat(40_000)
    assert_eq(
      control_call(running, "add_project", { "path": Json::string(long) }).status,
      413,
    )
    let chunks = "2\r\n{}\r\n0\r\n\r\n"
    for
      item in [
        ("Content-Length", "2", "{}"),
        ("Transfer-Encoding", "chunked", chunks),
      ] {
      for
        line in [
          "POST /control/stop", "POST /control/link?surface=browser", "POST /control/call?command=stop_app&request=%7B%7D",
        ] {
        let tcp = connect_to(running.port)
        defer tcp.close()
        let headers = [secret_of(running), (item.0, item.1)]
        tcp.write(request_text(running.port, line, headers) + item.2)
        assert_eq(read_answer(tcp).status, 413, msg=line)
      }
    }
    // An empty body is no body.
    let headers = [secret_of(running), ("Content-Length", "0")]
    let line = "POST /control/link?surface=browser"
    assert_eq(send(running.port, line, headers~).status, 200)
  })
}

///|
async test "access code and link token redeem a fresh session via POST /session/redeem" {
  with_server(async fn(_, running) {
    // Missing token header -> 400.
    let missing = send(running.port, "POST /session/redeem")
    assert_eq(missing.status, 400)

    // Issue an 8-digit code via RunningServer::code.
    let issued = running.code(Browser)
    assert_eq(issued.expires_in_seconds, 300)
    assert_eq(issued.code.to_text().length(), 9)

    // Redeem with the formatted code -> 200 with Set-Cookie and JSON key.
    let redeemed = send(running.port, "POST /session/redeem", headers=[
      ("X-Mission-Control-Token", issued.code.to_text()),
    ])
    assert_eq(redeemed.status, 200, msg=redeemed.body)
    let cookie = redeemed.header("set-cookie")
    assert_true(cookie.contains("; HttpOnly"))
    guard redeemed.json() is { "key": String(key), .. } else {
      fail("expected key in /session/redeem response")
    }
    let cookie_pair = match cookie.split_once(";") {
      Some((pair, _)) => pair.to_owned()
      None => cookie
    }
    // The new session validates against GET /session.
    let valid = send(running.port, "GET /session", headers=[
      ("Cookie", cookie_pair),
      bearer(key),
    ])
    assert_eq(valid.status, 204)

    // Reusing the same single-use access code fails with 403.
    let reused = send(running.port, "POST /session/redeem", headers=[
      ("X-Mission-Control-Token", issued.code.to_text()),
    ])
    assert_eq(reused.status, 403)

    // A full link access_token also redeems via POST /session/redeem.
    let link_url = running.link(Browser, None)
    let raw_token = match link_url.split_once("?access_token=") {
      Some((_, tok)) => tok.to_owned()
      None => fail("missing access_token in link")
    }
    let from_link = send(running.port, "POST /session/redeem", headers=[
      ("X-Mission-Control-Token", raw_token),
    ])
    assert_eq(from_link.status, 200, msg=from_link.body)

    // Unauthenticated list_diagnostics via control endpoint is refused with 403.
    let unauth = send(
      running.port,
      "POST /control/call?command=list_diagnostics&request=%7B%7D",
    )
    assert_eq(unauth.status, 403)

    // Authenticated list_diagnostics records auth/server events without leaking credentials.
    let snap = running.call(@app.list_diagnostics, @proton_contract.EmptyRequest::{
    })
    let snap_json = snap.to_json().stringify()
    assert_true(
      snap.entries.iter().any(e => e.name.as_str() == "server_started"),
    )
    assert_true(snap.entries.iter().any(e => e.name.as_str() == "code_issued"))
    assert_true(
      snap.entries.iter().any(e => e.name.as_str() == "session_redeemed"),
    )
    assert_true(
      snap.entries.iter().any(e => e.name.as_str() == "session_rejected"),
    )
    assert_false(snap_json.contains(issued.code.to_text()))
    assert_false(snap_json.contains(issued.code.compact()))
    assert_false(snap_json.contains(key))
    assert_false(snap_json.contains(raw_token))
  })
}
