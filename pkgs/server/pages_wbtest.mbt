///|
async test "a link gives a session, keeps the view key and leaves the address" {
  with_server(async fn(_, running) {
    let sample = "urn:mc:proj:sample-00000003"
    let target = link_of(
      running,
      "surface=browser&project=\{@percent.encode(sample)}",
    )
    let token = between(target + "\n", "/?access_token=", "\n")
    assert_true(token.length() >= 43)
    let answer = send(running.port, "GET \{target}")
    let session = session_of(running.port, answer)
    assert_true(
      answer.body.contains("location.replace(\"/#/projects/\{sample}\")"),
    )
    assert_true(answer.body.contains("<title>Mission Control (dev)</title>"))
    assert_true(answer.body.contains("<noscript>"))
    assert_false(answer.body.contains(token))
    // The cookie does not have the key, and no script can read the cookie.
    let cookie = answer.header("set-cookie")
    assert_true(cookie.has_prefix("mc_dev_\{running.port.to_int()}="))
    assert_true(cookie.has_suffix("; Path=/; HttpOnly; SameSite=Strict"))
    assert_false(cookie.contains(session.key))
    assert_false(
      answer.body.contains(between(session.cookie + "\n", "=", "\n")),
    )
    // Only the script of the page works.
    let nonce = between(answer.body, "<script nonce=\"", "\">")
    assert_true(nonce.length() >= 43)
    assert_eq(
      answer.header("content-security-policy"),
      "default-src 'none'; script-src 'nonce-\{nonce}'; img-src data:; base-uri 'none'; form-action 'none'; frame-ancestors 'none'",
    )
    assert_eq(answer.header("cache-control"), "no-store")
    assert_eq(answer.header("referrer-policy"), "no-referrer")
    assert_eq(answer.header("x-content-type-options"), "nosniff")
    assert_eq(answer.header("content-type"), "text/html; charset=utf-8")
    // The next page has another nonce.
    assert_false(send(running.port, "GET \{target}").body.contains(nonce))
  })
}

///|
async test "a link without a project opens the start of the UI" {
  with_server(async fn(_, running) {
    let target = link_of(running, "surface=desktop")
    let answer = send(running.port, "GET \{target}")
    assert_true(answer.body.contains("location.replace(\"/\")"))
  })
}

///|
async test "a second browser gets its own session from the same link" {
  with_server(async fn(_, running) {
    let target = link_of(running, "surface=browser")
    let first = open_link(running.port, target)
    let second = open_link(running.port, target)
    assert_true(first.cookie != second.cookie && first.key != second.key)
    for session in [first, second] {
      assert_eq(session.page("GET /").status, 200)
    }
  })
}

///|
async test "a link works for 10 minutes" {
  with_server(async fn(place, running) {
    let target = link_of(running, "surface=browser")
    let session = open_link(running.port, target)
    place.clock.val += 599_999L
    ignore(open_link(running.port, target))
    place.clock.val += 60_000L
    // The session of this browser does not help an old link.
    for headers in [[], [session.cookie_header()]] {
      let old = send(running.port, "GET \{target}", headers~)
      assert_eq(old.status, 403)
      assert_true(old.body.contains("mission-control web"))
      assert_eq(old.header("set-cookie"), "")
    }
    for target in ["/?access_token=", "/?access_token=nope"] {
      let wrong = send(running.port, "GET \{target}")
      assert_eq(wrong.status, 403)
      assert_eq(wrong.header("set-cookie"), "")
    }
    // The time does not end a session.
    assert_eq(session.page("GET /").status, 200)
  })
}

///|
async test "the page and its script" {
  with_server(async fn(_, running) {
    let browser = open_session(running)
    let page = browser.page("GET /")
    assert_eq(page.status, 200)
    assert_true(
      page.body.has_prefix(
        "<!doctype html>\n<html lang=\"en\" data-instance=\"dev\">\n",
      ),
    )
    assert_true(
      page.body.contains(
        "<meta name=\"mc-build\" content=\"\{@contracts.build_description()}\">",
      ),
    )
    assert_true(page.body.contains("<title>Mission Control (dev)</title>"))
    assert_true(page.body.contains("<div id=\"app\"></div>"))
    assert_true(page.body.contains("<script src=\"/app.js\"></script>"))
    assert_eq(page.header("cache-control"), "no-store")
    assert_eq(page.header("x-content-type-options"), "nosniff")
    assert_eq(page.header("referrer-policy"), "no-referrer")
    assert_eq(page.header("content-type"), "text/html; charset=utf-8")
    assert_eq(
      page.header("content-security-policy"),
      "default-src 'none'; script-src 'self'; frame-src http://127.0.0.1:\{running.port.to_int()}/review-frame; style-src 'self' 'unsafe-inline'; connect-src 'self' ws://127.0.0.1:\{running.port.to_int()}; img-src data:; base-uri 'none'; form-action 'none'; frame-ancestors 'none'",
    )
    let frame = browser.page("GET /review-frame")
    assert_eq(frame.status, 200)
    let policy = frame.header("content-security-policy")
    assert_true(
      policy.contains(
        "default-src 'none'; sandbox allow-scripts; frame-ancestors 'self'",
      ),
    )
    assert_false(policy.contains("allow-same-origin"))
    assert_false(policy.contains("unsafe-eval"))
    assert_eq(send(running.port, "GET /review-frame").status, 403)
    assert_eq(
      open_session(running, query="surface=desktop").page("GET /review-frame").status,
      403,
    )
    let window = open_session(running, query="surface=desktop").page("GET /")
    assert_true(
      window.body.contains(
        "<html lang=\"en\" data-instance=\"dev\" data-surface=\"desktop\">",
      ),
    )
    // A query that is not a link does not change the page.
    assert_eq(browser.page("GET /?x=1").body, page.body)
    let script = browser.page("GET /app.js")
    assert_eq(script.status, 200)
    assert_eq(script.body, @ui.app_js)
    assert_eq(script.header("content-type"), "text/javascript; charset=utf-8")
    assert_eq(script.header("cache-control"), "no-store")
    assert_eq(script.header("x-content-type-options"), "nosniff")
  })
}

///|
async test "each page has the icon of Mission Control, and its policy permits it" {
  with_server(async fn(_, running) {
    let browser = open_session(running)
    let entrance = send(
      running.port,
      "GET \{link_of(running, "surface=browser")}",
    )
    // Without an icon, a browser asks for `/favicon.ico`, and Firefox writes an error.
    for page in [browser.page("GET /"), entrance, send(running.port, "GET /")] {
      assert_true(
        page.body.contains(
          "<link rel=\"icon\" type=\"image/png\" href=\"data:image/png;base64,iVBOR",
        ),
        msg=page.body,
      )
      assert_true(
        page.header("content-security-policy").contains("; img-src data:; "),
      )
    }
  })
}

///|
async test "the pages name the instance" {
  with_place(async fn(place) {
    for
      item in [
        ("stable", "Mission Control", "mission-control web"),
        (
          "nightly", "Mission Control (nightly)", "mission-control web --instance nightly",
        ),
      ] {
      place.serve(place.options(instance=item.0), (running, _) => {
        let page = open_session(running).page("GET /")
        assert_eq(between(page.body, "<title>", "</title>"), item.1)
        assert_eq(between(page.body, "data-instance=\"", "\""), item.0)
        let refused = send(running.port, "GET /")
        assert_eq(between(refused.body, "<code>", "</code>"), item.2)
      })
    }
  })
}

///|
async test "a request without a session is refused" {
  with_server(async fn(_, running) {
    let page = send(running.port, "GET /")
    assert_eq(page.status, 403)
    assert_true(page.body.contains("mission-control web"))
    assert_eq(page.header("content-type"), "text/html; charset=utf-8")
    assert_eq(page.header("cache-control"), "no-store")
    assert_true(
      page.header("content-security-policy").contains("frame-ancestors 'none'"),
    )
    let script = send(running.port, "GET /app.js")
    assert_eq(script.status, 403)
    assert_false(script.body.contains("getElementById"))
    let name = "mc_dev_\{running.port.to_int()}"
    for cookie in [name, "\{name}=", "\{name}=nope", "mc_dev_1=nope"] {
      let headers = [("Cookie", cookie)]
      assert_eq(send(running.port, "GET /", headers~).status, 403)
    }
  })
}

///|
async test "the server has no other path" {
  with_server(async fn(place, running) {
    let docs = place.make("docs")
    let note = below(docs, "a.md")
    @fs.write_file(note, "# Secret")
    ignore(control_call(running, "add_project", { "path": docs }))
    let session = open_session(running)
    let headers = [
      session.cookie_header(),
      bearer(session.key),
      secret_of(running),
    ]
    for
      path in [
        "/code/docs/a.md",
        note.replace_all(old="\\", new="/"),
        "/" + note.replace_all(old="\\", new="/"),
        "/projects/1",
        "/projects/1/a.md",
        "/%2e%2e/a.md",
        "/../server.json",
        "/server.json",
        "//",
        "/app.js/",
        "/index.html",
        "/session/",
        "/hub/",
        "/hub/other",
        "/control",
        "/control/",
        "/control/nope",
        "/%63ontrol/status",
        "\{running.address()}/",
        "*",
      ] {
      let answer = send(running.port, "GET \{path}", headers~)
      assert_eq(answer.status, 404, msg=path)
      assert_false(answer.body.contains("Secret"))
    }
  })
}

///|
async test "each path has one method" {
  with_server(async fn(_, running) {
    let session = open_session(running)
    let headers = [
      session.cookie_header(),
      bearer(session.key),
      secret_of(running),
    ]
    for
      line in [
        "POST /", "HEAD /", "POST /app.js", "DELETE /app.js", "POST /session", "GET /session/end",
        "PUT /control/status", "POST /control/status", "GET /control/link?surface=browser",
        "GET /control/call?command=app_info&request=%7B%7D", "GET /control/stop",
        "HEAD /control/stop", "GET /hub/negotiate",
      ] {
      let tcp = connect_to(running.port)
      defer tcp.close()
      tcp.write(request_text(running.port, line, headers))
      guard tcp.read_until("\r\n") is Some(status) else { fail("no reply") }
      assert_true(status.has_prefix("HTTP/1.1 405"), msg="\{line}: \{status}")
    }
    assert_eq(control(running, "GET /control/status").status, 200)
  })
}

///|
/// The status of a request that opens the WebSocket of the hub, with no
/// connection ID.
async fn upgrade_status(
  port : @core.Port,
  query : String,
  headers : ArrayView[(String, String)],
) -> Int32 {
  let tcp = connect_to(port)
  defer tcp.close()
  tcp.write(
    request_text(
      port,
      "GET /hub\{query}",
      [
        ("Upgrade", "websocket"),
        ("Connection", "Upgrade"),
        ("Sec-WebSocket-Version", "13"),
        ("Sec-WebSocket-Key", "dGhlIHNhbXBsZSBub25jZQ=="),
        ..headers,
      ],
    ),
  )
  guard tcp.read_until("\r\n") is Some(line) else { fail("no reply") }
  @string.parse_int(line[9:12])
}

///|
async test "the hub and the session check need the cookie and the key of one session" {
  with_server(async fn(_, running) {
    let port = running.port
    let first = open_session(running)
    let second = open_session(running)
    let cookie = first.cookie_header()
    let key = first.key
    let cookie_value = between(first.cookie + "\n", "=", "\n")
    let cases : Array[(String, Array[(String, String)], Bool)] = [
      ("both", [cookie, bearer(key)], true),
      ("another case", [cookie, ("authorization", "bearer \{key}")], true),
      ("the cookie only", [cookie], false),
      ("the key only", [bearer(key)], false),
      ("nothing", [], false),
      ("the key of another session", [cookie, bearer(second.key)], false),
      (
        "the cookie of another session",
        [second.cookie_header(), bearer(key)],
        false,
      ),
      ("the cookie as the key", [cookie, bearer(cookie_value)], false),
      ("no scheme", [cookie, ("Authorization", key)], false),
      ("another scheme", [cookie, ("Authorization", "Basic \{key}")], false),
      ("two headers", [cookie, bearer(key), bearer(key)], false),
      ("an empty key", [cookie, bearer("")], false),
      (
        "the secret of the server",
        [cookie, bearer(running.secret.to_text()), secret_of(running)],
        false,
      ),
    ]
    for item in cases {
      let (name, headers, valid) = item
      assert_eq(
        send(port, "GET /session", headers~).status,
        if valid {
          204
        } else {
          403
        },
        msg="session, \{name}",
      )
      assert_eq(
        send(port, "POST /hub/negotiate?negotiateVersion=1", headers~).status,
        if valid {
          200
        } else {
          403
        },
        msg="negotiate, \{name}",
      )
      assert_eq(
        upgrade_status(port, "", headers),
        if valid {
          101
        } else {
          403
        },
        msg="WebSocket, \{name}",
      )
    }
  })
}

///|
async test "a WebSocket can have the key in its address" {
  with_server(async fn(_, running) {
    let port = running.port
    let first = open_session(running)
    let second = open_session(running)
    let cookie = first.cookie_header()
    let cases : Array[(String, Array[(String, String)], Int32)] = [
      (first.key, [cookie], 101),
      (first.key, [cookie, bearer(first.key)], 101),
      (first.key, [], 403),
      (second.key, [cookie], 403),
      ("", [cookie], 403),
      // Two keys that are different, also when one of them is right.
      (second.key, [cookie, bearer(first.key)], 403),
      (first.key, [cookie, bearer(second.key)], 403),
      ("", [cookie, bearer(first.key)], 403),
      (first.key, [cookie, ("Authorization", "Basic x")], 403),
    ]
    for i, item in cases {
      assert_eq(
        upgrade_status(port, "?access_token=\{item.0}", item.1),
        item.2,
        msg="case \{i}",
      )
      assert_eq(
        send(port, "POST /hub/negotiate?access_token=\{item.0}", headers=item.1).status,
        if item.2 == 101 {
          200
        } else {
          403
        },
        msg="negotiate, case \{i}",
      )
    }
    // The second value of the query does not count.
    assert_eq(
      upgrade_status(
        port,
        "?access_token=\{second.key}&access_token=\{first.key}",
        [cookie],
      ),
      403,
    )
    // The session check takes the key from the header only.
    let line = "GET /session?access_token=\{first.key}"
    assert_eq(send(port, line, headers=[cookie]).status, 403)
  })
}

///|
async test "a request from another site is refused on each path" {
  with_server(async fn(_, running) {
    let port = running.port
    let number = port.to_int()
    let session = open_session(running)
    let all = [session.cookie_header(), bearer(session.key), secret_of(running)]
    let link = link_of(running, "surface=browser")
    let host = "127.0.0.1:\{number}"
    let other : Array[Array[(String, String)]] = [
      [("Host", "attacker.example:\{number}")],
      [("Host", "localhost:\{number}")],
      [("Host", "127.0.0.1")],
      [("Host", host), ("Host", host)],
      [("Origin", "https://example.com")],
      [("Origin", "null")],
      [("Origin", "http://127.0.0.1:1")],
      [("Origin", "http://localhost:\{number}")],
      [("Origin", "http://\{host}"), ("Origin", "https://example.com")],
    ]
    for i, wrong in other {
      for
        line in [
          "GET /",
          "GET /app.js",
          "GET \{link}",
          "GET /session",
          "POST /session/end",
          "POST /hub/negotiate?negotiateVersion=1",
          "GET /control/status",
          "POST /control/link?surface=browser",
          "POST /control/call?command=app_info&request=%7B%7D",
          "POST /control/stop",
          "GET /nope",
        ] {
        let answer = send(port, line, headers=[..all, ..wrong])
        assert_eq(answer.status, 403, msg="\{line}, case \{i}")
        assert_eq(answer.header("set-cookie"), "")
      }
      assert_eq(upgrade_status(port, "", [..all, ..wrong]), 403)
    }
    // The origin of the server is correct.
    let own = [..all, ("Origin", running.address())]
    assert_eq(send(port, "GET /", headers=own).status, 200)
    assert_eq(upgrade_status(port, "", own), 101)
    assert_eq(send(port, "GET /control/status", headers=own).status, 200)
  })
}

///|
async test "two instances are separate" {
  with_place(async fn(place) {
    place.serve(place.options(instance="nightly"), (nightly, _) => {
      place.serve(place.options(instance="stable"), (stable, _) => {
        let night = open_session(nightly)
        let day = open_session(stable)
        // One browser sends the cookies of both to each port.
        let cookies = ("Cookie", "\{night.cookie}; \{day.cookie}")
        for item in [(nightly, night), (stable, day)] {
          let headers = [cookies, bearer(item.1.key)]
          assert_eq(send(item.0.port, "GET /session", headers~).status, 204)
        }
        let headers = [night.cookie_header(), secret_of(nightly)]
        assert_eq(send(stable.port, "GET /", headers~).status, 403)
        assert_eq(
          send(stable.port, "GET /control/status", headers~).status,
          403,
        )
        // A project and a stop of one do not change the other.
        let docs = place.make("docs")
        ignore(control_call(nightly, "add_project", { "path": docs }))
        assert_eq(control_call(stable, "list_projects", {}).body, "[]")
        assert_eq(control(nightly, "POST /control/stop").status, 202)
        assert_eq(control(stable, "GET /control/status").status, 200)
      })
    })
  })
}
