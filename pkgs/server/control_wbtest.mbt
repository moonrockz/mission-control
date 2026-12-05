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
          "GET /control/status", "POST /control/link?surface=browser", "POST /control/call?command=app_info&request=%7B%7D",
          "POST /control/stop",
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
async fn assert_views(running : RunningServer, views : Int32) -> Unit {
  let expected : Json = {
    "app": "mission-control",
    "instance": "dev",
    "version": "1.2.3",
    "views": ToJson::to_json(views),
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
      assert_views(running, 1)
      open_session(running).with_view(_ => assert_views(running, 2))
      assert_views(running, 1)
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
