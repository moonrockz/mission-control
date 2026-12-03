///|
async test "a view calls the commands, and each view gets the events" {
  with_server(async fn(place, running) {
    let docs = place.make("docs")
    open_session(running).with_view(first => {
      open_session(running).with_view(second => {
        assert_eq(
          first.call("app:app_info", {}),
          Ok({ "instance": "dev", "version": "1.2.3" }),
        )
        assert_eq(first.call("app:list_projects", {}), Ok([]))
        let id = first.start("app:add_project", { "path": docs })
        // The event comes before the reply.
        let (name, projects) = first.event()
        assert_eq(name, "app:projects_changed")
        guard first.reply(id) is Ok(added) else { fail("refused") }
        let added : @app.AddedProject = @json.from_json(added)
        assert_eq(added.project.path, docs)
        assert_eq(projects, ToJson::to_json([added.project]))
        assert_eq(second.event(), (name, projects))
        // An event of a control call also comes to the views.
        let shown : Json = { "project": 1, "surface": "desktop" }
        ignore(control_call(running, "show_project", shown))
        for view in [first, second] {
          assert_eq(view.event(), ("app:project_shown", shown))
        }
      })
    })
  })
}

///|
async test "the hub gives the text of a refusal and of a wrong request" {
  with_server(async fn(place, running) {
    open_session(running).with_view(view => {
      let nope = below(place.folder, "nope")
      assert_eq(
        view.call("app:add_project", { "path": nope }),
        Err("\{nope} does not exist"),
      )
      assert_eq(
        view.call("app:open_project", 0),
        Err(
          "The request of open_project is wrong: the project ID 0 is less than 1",
        ),
      )
      assert_true(view.call("app:add_project", {}) is Err(_))
      assert_true(view.call("app:nope", {}) is Err(_))
      assert_true(view.call("app_info", {}) is Err(_))
      // The view continues.
      assert_true(view.call("app:app_info", {}) is Ok(_))
    })
  })
}

///|
async test "a slow call of a view does not stop its other calls" {
  with_server(async fn(place, running) {
    let late = place.make("late")
    let docs = place.make("docs")
    place.searches.held.insert(late)
    open_session(running).with_view(view => {
      let slow = view.start("app:add_project", { "path": late })
      let id = view.start("app:add_project", { "path": docs })
      ignore(view.event())
      assert_true(view.reply(id) is Ok(_))
      place.searches.held.clear()
      ignore(view.event())
      assert_true(view.reply(slow) is Ok(_))
    })
  })
}

///|
async test "a broken or very long request does not stop the server" {
  with_server(async fn(_, running) {
    let port = running.port
    open_session(running).with_view(view => {
      for
        text in [
          "nonsense\r\n\r\n",
          "\u{0}\u{1}\u{2}\r\n\r\n",
          "GET / HTTP/9.9\r\n\r\n",
          "GET /%zz%?access_token=%zz HTTP/1.1\r\nno colon\r\n\r\n",
          request_text(port, "POST /control/stop", [("Content-Length", "x")]),
          request_text(port, "POST /control/stop", [("Content-Length", "-1")]),
          request_text(port, "CONNECT other:443", []),
          request_text(port, "GET /" + "a".repeat(1_000_000), []),
          request_text(port, "GET /", [("Cookie", "a=b;".repeat(250_000))]),
          request_text(port, "GET /?" + "a=b&".repeat(100_000), []),
          "GET / HTTP/1.1\r\nHost: 127.0.0.1",
        ] {
        let tcp = connect_to(port)
        defer tcp.close()
        // The server can close the connection first.
        tcp.write(text) catch {
          _ => ()
        }
      }
      // A view that sends a wrong message loses its own connection only.
      let levels = "[".repeat(16_000) + "]".repeat(16_000)
      for
        text in [
          "nonsense\{record_end}",
          "[".repeat(30_000) + record_end,
          "{\"type\":1,\"invocationId\":\"1\",\"target\":\"app:app_info\",\"arguments\":\{levels}}\{record_end}",
          "x".repeat(200_000),
        ] {
        open_session(running).with_view(broken => {
          broken.ws.send_text(text) catch {
            _ => ()
          }
          // The connection ends.
          ignore(
            try {
              for ;; {
                ignore(broken.next())
              }
            } catch {
              _ => ()
            },
          )
        })
      }
      assert_true(view.call("app:app_info", {}) is Ok(_))
      assert_eq(control(running, "GET /control/status").status, 200)
    })
  })
}

///|
async test "a message with many levels does not stop the server" {
  with_server(async fn(_, running) {
    open_session(running).with_view(view => {
      // The most levels in the largest message.
      for item in [("[", "[]", "]"), ("{\"\":", "{}", "}")] {
        let (start, middle, end) = item
        let room = largest_message - 100
        let levels = room / (start.length() + end.length())
        let text = start.repeat(levels) + middle + end.repeat(levels)
        assert_true(text.length() > room - 10)
        assert_eq(
          view.call("app:app_info", @json.parse(text)),
          Err("The request of app_info is wrong: it has too many levels."),
        )
      }
      assert_true(view.call("app:app_info", {}) is Ok(_))
      let text = "[".repeat(2000) + "]".repeat(2000)
      assert_eq(
        control_call(running, "app_info", @json.parse(text)).status,
        400,
      )
    })
  })
}

///|
async test "a log has no secret" {
  with_server(async fn(place, running) {
    let session = open_session(running)
    ignore(send(running.port, "GET /?access_token=nope"))
    ignore(send(running.port, "GET /hub?access_token=\{session.key}"))
    ignore(control(running, "POST /control/link?surface=browser"))
    ignore(control_call(running, "add_project", { "path": "x" }))
    assert_eq(place.logs, [])
  })
}
