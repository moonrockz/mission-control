///|
async test "a view calls the commands, and each view gets the events" {
  with_server(async fn(place, running) {
    let docs = place.make("docs")
    open_session(running).with_view(first => {
      open_session(running).with_view(second => {
        assert_eq(
          first.call("app:app_info", {}),
          Ok({
            "instance": "dev",
            "version": "1.2.3",
            "workflow_contract_version": ToJson::to_json(
              @app.workflow_contract_version,
            ),
          }),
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
        let shown : Json = {
          "project": added.project.id.to_json(),
          "surface": "Desktop",
        }
        ignore(control_call(running, "show_project", shown))
        for view in [first, second] {
          assert_eq(view.event(), ("app:project_shown", shown))
        }
      })
    })
  })
}

///|
/// Checks that a view got no event: the next message is the reply to a call.
async fn assert_no_event(view : View) -> Unit {
  assert_true(view.call("app:app_info", {}) is Ok(_))
}

///|
async test "a window that connects later shows the project that a start asked for" {
  with_server(async fn(place, running) {
    let ids : Array[@app.ProjectId] = []
    for name in ["docs", "notes"] {
      let path = Json::string(place.make(name))
      let reply = control_call(running, "add_project", { "path": path })
      let added : @app.AddedProject = @json.from_json(reply.json())
      ids.push(added.project.id)
    }
    let show = async fn(project : @app.ProjectId) -> Json {
      let shown : Json = { "project": project.to_json(), "surface": "Desktop" }
      assert_eq(control_call(running, "show_project", shown).status, 200)
      shown
    }
    let window = open_session(
      running,
      query="surface=desktop&project=\{@percent.encode(ids[0].to_string())}",
    )
    let shown = show(ids[1])
    // A browser does not take the project.
    open_session(running).with_view(assert_no_event)
    window.with_view(view => {
      assert_eq(view.event(), ("app:project_shown", shown))
      // A later window does not get it again.
      open_session(running, query="surface=desktop").with_view(assert_no_event)
      // With a window, nothing waits.
      let shown = show(ids[0])
      assert_eq(view.event(), ("app:project_shown", shown))
      open_session(running, query="surface=desktop").with_view(assert_no_event)
    })
    // The connection of the window ended, and it comes back. The server can need a
    // moment to see the end.
    assert_views(running, 0)
    let shown = show(ids[1])
    window.with_view(view => {
      assert_eq(view.event(), ("app:project_shown", shown))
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
      guard view.call("app:open_project", "bad") is Err(bad_msg) else {
        fail("expected Err for invalid URN")
      }
      assert_true(bad_msg.contains("urn:mc:proj:"), msg=bad_msg)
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
/// A request with this number of levels of arrays.
fn arrays(levels : Int32) -> String {
  "[".repeat(levels) + "]".repeat(levels)
}

///|
async test "a message with many levels closes only its own connection" {
  with_server(async fn(_, running) {
    open_session(running).with_view(view => {
      // SignalR takes 64 levels, and the message has two of them around the request.
      for levels in [63, 16_000] {
        open_session(running).with_view(broken => {
          broken.ws.send_text(
            "{\"type\":1,\"invocationId\":\"1\",\"target\":\"app:app_info\",\"arguments\":[\{arrays(levels)}]}\{record_end}",
          )
          assert_eq(broken.next(), {
            "type": 7,
            "error": "The message has more than the maximum depth of 64 levels.",
          })
        })
        assert_true(view.call("app:app_info", {}) is Ok(_), msg="\{levels}")
      }
      let text = arrays(16_000)
      assert_eq(
        control_call(running, "app_info", @json.parse(text)).status,
        400,
      )
    })
  })
}

///|
async test "the request of a view has a limit of levels" {
  with_server(async fn(_, running) {
    open_session(running).with_view(view => {
      let wrong = "The request of app_info is wrong: "
      for item in [(16, false), (17, true), (62, true)] {
        let (levels, too_deep) = item
        guard view.call("app:app_info", @json.parse(arrays(levels)))
          is Err(text) else {
          fail("\{levels} levels are permitted")
        }
        assert_true(text.has_prefix(wrong), msg=text)
        assert_eq(
          text == wrong + "it has too many levels.",
          too_deep,
          msg="\{levels}",
        )
      }
      let objects = "{\"\":".repeat(16) + "{}" + "}".repeat(16)
      assert_eq(
        view.call("app:app_info", @json.parse(objects)),
        Err(wrong + "it has too many levels."),
      )
    })
  })
}

///|
async test "a view gets a refusal for a long path, and keeps its connection" {
  with_server(async fn(place, running) {
    open_session(running).with_view(view => {
      let mut path = below(place.folder, "nope")
      while path.length() < 3900 {
        path = below(path, "a".repeat(90))
      }
      path = below(path, "a".repeat(4000 - path.length() - 1))
      assert_eq(path.length(), 4000)
      guard view.call("app:add_project", { "path": path }) is Err(text) else {
        fail("the folder is in the list")
      }
      // Windows can say that the path is too long.
      assert_true(
        text == "\{path} does not exist" ||
        text.has_prefix("\{path} cannot be used: "),
        msg=text,
      )
      assert_true(view.call("app:app_info", {}) is Ok(_))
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

///|
async test "connected view receives live diagnostic_recorded push events on RPC calls" {
  with_server(async fn(_, running) {
    open_session(running).with_view(view => {
      let id = view.start("app:app_info", {})
      let diag = view.next_diagnostic()
      assert_eq(diag.source, RpcCommand)
      assert_eq(diag.name.as_str(), "app_info")
      assert_eq(diag.ok, true)
      assert_true(view.reply(id) is Ok(_))
      // Querying list_diagnostics works over the hub and reports active_views == 1,
      // plus records launch-link session redemption without exposing the token.
      guard view.call("app:list_diagnostics", {}) is Ok(raw) else {
        fail("expected list_diagnostics snapshot")
      }
      let snap : @app.DiagnosticsSnapshot = @json.from_json(raw)
      assert_eq(snap.active_views.to_int(), 1)
      assert_true(snap.entries.iter().any(e => e.name.as_str() == "app_info"))
      assert_true(
        snap.entries.iter().any(e => e.name.as_str() == "session_redeemed"),
      )
      assert_false(
        snap.entries
        .iter()
        .any(e => {
          e.name.as_str() == "list_diagnostics" ||
          e.name.as_str() == "diagnostic_recorded"
        }),
      )
    })
  })
}

///|
async test "live diagnostic_recorded events stream to connected views for RPCs, domain events, and refusals" {
  with_server(async fn(place, running) {
    let docs = place.make("diag-proj")
    open_session(running).with_view(view => {
      // Refused RPC pushes a live Warn diagnostic_recorded with ok=false.
      let missing = below(place.folder, "missing-diag")
      let bad_id = view.start("app:add_project", { "path": missing })
      let refused_diag = view.next_diagnostic()
      assert_eq(refused_diag.source, RpcCommand)
      assert_eq(refused_diag.severity, Warn)
      assert_eq(refused_diag.name.as_str(), "add_project")
      assert_eq(refused_diag.ok, false)
      assert_true(view.reply(bad_id) is Err(_))

      // Successful add_project pushes both ServerEvent (projects_changed) and
      // RpcCommand (add_project) diagnostics live to the connected view.
      let add_id = view.start("app:add_project", { "path": docs })
      let first_diag = view.next_diagnostic()
      let second_diag = view.next_diagnostic()
      let names = [first_diag.name.as_str(), second_diag.name.as_str()]
      assert_true(names.contains("projects_changed"))
      assert_true(names.contains("add_project"))
      guard view.reply(add_id) is Ok(raw) else {
        fail("expected added project")
      }
      let added : @app.AddedProject = @json.from_json(raw)

      // Opening the project pushes live diagnostics for both the updated
      // `projects_changed` ServerEvent and the `open_project` RpcCommand.
      let open_id = view.start("app:open_project", added.project.id.to_json())
      let open_event_diag = view.next_diagnostic()
      assert_eq(open_event_diag.source, ServerEvent)
      assert_eq(open_event_diag.name.as_str(), "projects_changed")
      let open_diag = view.next_diagnostic()
      assert_eq(open_diag.source, RpcCommand)
      assert_eq(open_diag.name.as_str(), "open_project")
      assert_eq(open_diag.ok, true)
      assert_true(view.reply(open_id) is Ok(_))
    })
  })
}

///|
async test "Activity Monitor RPCs list running servers/clients, mint redacted launch links, and handle stopped peer instances" {
  with_server(async fn(_, running) {
    open_session(running).with_view(view => {
      let request = view.start("app:list_process_activity", {})
      // A diagnostic push before the response must fail this check.
      guard view.next()
        is {
          "type": Number(3, ..),
          "invocationId": String(found),
          "result": result,
          ..
        } &&
        found == request else {
        fail("expected a silent process activity reply")
      }
      let activity : @app.ProcessActivity = @json.from_json(result)
      assert_true(activity.pool is None)
      assert_true(activity.rows.is_empty())
      // list_activity reports current server and connected browser client without self-recording.
      guard view.call("app:list_activity", {}) is Ok(raw_act) else {
        fail("expected list_activity reply")
      }
      let snap : @app.ActivityMonitorSnapshot = @json.from_json(raw_act)
      assert_eq(snap.current_instance, running.instance())
      let self_entries = snap.servers.filter(s => s.is_current)
      assert_eq(self_entries.length(), 1)
      assert_eq(snap.clients.length(), 1)
      assert_eq(snap.clients[0].surface, Browser)

      // instance_launch_link mints a valid loopback launch link without leaking the token into diagnostics.
      let launch_req : @app.LaunchInstanceLinkRequest = {
        instance: running.instance(),
      }
      guard view.call("app:instance_launch_link", launch_req.to_json())
        is Ok(raw_link) else {
        fail("expected instance_launch_link reply")
      }
      let link_res : @app.LaunchInstanceLinkResult = @json.from_json(raw_link)
      assert_eq(link_res.instance, running.instance())
      assert_true(
        link_res.url.has_prefix("\{running.address()}/?access_token="),
      )
      // Debug representation must redact the single-use access token URL.
      assert_false(@debug.to_string(link_res).contains("access_token="))

      // stop_instance on a non-running peer instance succeeds cleanly.
      let ghost = @app.InstanceName("ghost-peer")
      let stop_req : @app.StopInstanceRequest = { instance: ghost, }
      guard view.call("app:stop_instance", stop_req.to_json()) is Ok(raw_stop) else {
        fail("expected stop_instance reply")
      }
      let stop_res : @app.StopInstanceResult = @json.from_json(raw_stop)
      assert_eq(stop_res.instance, ghost)
      assert_true(stop_res.stopped)

      // Diagnostics never self-recorded list_activity and never leaked the issued token.
      guard view.call("app:list_diagnostics", {}) is Ok(raw_diag) else {
        fail("expected list_diagnostics reply")
      }
      let diag_snap : @app.DiagnosticsSnapshot = @json.from_json(raw_diag)
      assert_false(
        diag_snap.entries
        .iter()
        .any(e => {
          e.name.as_str() == "list_activity" ||
          e.name.as_str() == "list_process_activity"
        }),
      )
      assert_false(
        diag_snap.entries.iter().any(e => e.summary.contains("access_token=")),
      )
    })
  })
}
