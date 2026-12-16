///|
/// The error of a control request.
async fn call_error(
  run : async () -> Unit raise ServerCallError,
) -> ServerCallError {
  try run() catch {
    error => error
  } noraise {
    _ => fail("the request had success")
  }
}

///|
async test "a call keeps each character of a path" {
  with_server(async fn(place, running) {
    let path = place.make("a b&c#d%20+é=1")
    let added = running.call(@app.add_project, {
      path,
      title: None,
      caption: None,
    })
    assert_eq(added.project.path, path)
    assert_eq(
      running.call(@app.list_projects, @proton_contract.EmptyRequest::{ }),
      [added.project],
    )
    assert_eq(
      running.call_json("open_project", added.project.id.to_json()),
      running.call(@app.open_project, added.project.id).to_json(),
    )
  })
}

///|
async test "a refusal has the text of the server" {
  with_server(async fn(place, running) {
    let path = below(place.folder, "nope")
    assert_eq(
      call_error(() => {
        ignore(
          running.call(@app.add_project, { path, title: None, caption: None, }),
        )
      }),
      Refused("\{path} does not exist"),
    )
  })
}

///|
async test "a command that the server does not know" {
  with_server(async fn(_, running) {
    // As for a server of an older version.
    guard call_error(() => ignore(running.call_json("new&one", {})))
      is BadReply(text) else {
      fail("another error")
    }
    assert_true(text.contains("The server does not have this command."))
    let error = call_error(() => ignore(running.call_json("add_project", {})))
    assert_true(error is BadReply(_))
  })
}

///|
async test "the number of views" {
  with_server(async fn(_, running) {
    assert_eq(running.views(), 0)
    open_session(running).with_view(_ => assert_eq(running.views(), 1))
  })
}

///|
async test "a link opens the UI and can have a project" {
  with_server(async fn(place, running) {
    let page = async fn(surface, project) {
      let link = running.link(surface, project)
      guard link.strip_prefix(running.address()) is Some(target) else {
        fail("another address: \{link}")
      }
      let answer = send(running.port, "GET \{target}")
      assert_eq(answer.status, 200)
      answer.body
    }
    let path = place.make("docs")
    let id = running.call(@app.add_project, {
        path,
        title: None,
        caption: None,
      }).project.id
    assert_true(
      page(Browser, Some(id)).contains("\"/#/projects/\{id.to_string()}\""),
    )
    assert_false(page(Desktop, None).contains("/#/projects/"))
  })
}

///|
async test "an answer that is not correct" {
  with_place(async fn(place) {
    let options = place.options()
    for
      body in [
        "", "[]", "{}", "{\"url\":1}", "{\"url\":\"https://example.com/?access_token=a\"}",
        "{\"url\":\"http://127.0.0.1:30900/\"}",
      ] {
      with_fake(Some(reply_text(200, body)), fake => {
        let server = write_record(options, fake.port)
        let errors = [
          call_error(() => ignore(server.views())),
          call_error(() => ignore(server.link(Browser, None))),
          call_error(() => {
            ignore(
              server.call(@app.add_project, {
                path: "/a",
                title: None,
                caption: None,
              }),
            )
          }),
        ]
        for error in errors {
          assert_true(
            error is BadReply(_),
            msg="\{body}: \{@debug.to_string(error)}",
          )
        }
      })
    }
    with_fake(Some("SSH-2.0-OpenSSH\r\n\r\n"), fake => {
      let server = write_record(options, fake.port)
      assert_true(call_error(() => ignore(server.views())) is BadReply(_))
    })
  })
}

///|
async test "a server that is not there any more" {
  with_place(async fn(place) {
    let options = place.options()
    for
      reply in [
        "",
        "HTTP/1.1 200 X\r\nContent-Length: 9\r\n\r\n{",
        reply_text(403, ""),
        reply_text(503, "{\"error\":\"Mission Control stops now.\"}"),
      ] {
      with_fake(Some(reply), fake => {
        let server = write_record(options, fake.port)
        let error = call_error(() => ignore(server.call_json("app_info", {})))
        assert_true(
          error is NotReachable(_),
          msg="\{reply}: \{@debug.to_string(error)}",
        )
        guard error is NotReachable(text) else { return }
        assert_true(text.length() > 0)
      })
    }
    let server = write_record(options, free_port())
    assert_true(call_error(() => ignore(server.views())) is NotReachable(_))
  })
}

///|
async test "a request has a limit" {
  with_place(async fn(place) {
    with_fake(None, fake => {
      let server = write_record(place.options(), fake.port)
      let start = @async.now()
      let error = call_error(() => {
        ignore(server.send(Get, "/control/status", Duration(200)))
      })
      assert_eq(
        error,
        NotReachable("The server did not answer in 0.2 seconds."),
      )
      // Generous deadlock guard only; the NotReachable timeout message proves the limit fired.
      assert_true(@async.now() - start < 30_000L)
    })
  })
}

///|
async test "stop returns when the server has ended" {
  with_place(async fn(place) {
    let options = place.options()
    place.serve(options, (running, serving) => {
      running.stop()
      assert_stopped(options, running)
      serving.wait()
      // A second stop of the same server has nothing to do, and sends no request.
      with_fake(Some(reply_text(403, "")), fake => {
        { ..running, port: fake.port, }.stop()
        assert_eq(fake.requests, [])
      })
    })
  })
}

///|
async test "stop waits for an open call" {
  with_place(async fn(place) {
    let options = place.options()
    let late = place.make("late")
    place.searches.held.insert(late)
    place.serve(options, (running, _) => {
      @async.with_task_group(group => {
        let open = group.spawn(() => {
          running.call(@app.add_project, {
            path: late,
            title: None,
            caption: None,
          })
        })
        while place.searches.running < 1 {
          @async.sleep(1)
        }
        let stopping = group.spawn(() => running.stop())
        @async.sleep(200)
        assert_true(stopping.try_wait() is None)
        place.searches.held.clear()
        assert_eq(open.wait().project.path, late)
        stopping.wait()
        assert_stopped(options, running)
      })
    })
  })
}

///|
async test "a stop that ends the connection is accepted" {
  with_place(async fn(place) {
    let options = place.options()
    with_fake(Some(""), fake => {
      let server = write_record(options, fake.port)
      let lock = take_lock(options.folder, Duration(0))
      @async.with_task_group(group => {
        group.spawn_bg(() => {
          @async.sleep(150)
          lock.close()
        })
        server.stop()
        take_lock(options.folder, Duration(0)).close()
      })
      assert_eq(fake.requests.length(), 1)
      assert_true(
        fake.requests[0].has_prefix("POST /control/stop HTTP/1.1\r\n"),
      )
    })
  })
}

///|
async test "stop has a limit" {
  with_place(async fn(place) {
    let options = place.options()
    with_lock(options, () => {
      with_fake(Some(reply_text(202, "{}")), fake => {
        let server = write_record(options, fake.port)
        let start = @async.now()
        let error = call_error(() => server.stop_in(Duration(300)))
        assert_eq(error, NotReachable("The server did not end in 0.3 seconds."))
        // Generous deadlock guard only; the NotReachable timeout message proves the limit fired.
        assert_true(@async.now() - start < 30_000L)
      })
      // The answer does not say if the server ended. The error has its text.
      for
        (reply, text) in [
          (reply_text(403, ""), "Another server has the port now."),
          (reply_text(503, "{\"error\":\"It stops.\"}"), "It stops."),
        ] {
        with_fake(Some(reply), fake => {
          let server = write_record(options, fake.port)
          let start = @async.now()
          let error = call_error(() => server.stop_in(Duration(300)))
          assert_eq(error, NotReachable(text))
          assert_true(@async.now() - start >= 300L)
        })
      }
    })
  })
}

///|
async test "stop returns when another server started after the end" {
  for
    reply in [
      reply_text(202, "{}"),
      // The new server has the port of the old one, and does not know its secret.
      reply_text(403, ""),
      // The old server stops already.
      reply_text(503, "{\"error\":\"Mission Control stops now.\"}"),
      // Another program has the port of the old server.
      "SSH-2.0-OpenSSH\r\n\r\n",
      "",
    ] {
    with_place(async fn(place) {
      let options = place.options()
      // No look sees a free lock. The replacement record, including its new
      // secret, is the observable evidence that the old server has ended.
      with_lock(options, () => {
        with_fake(Some(reply), fake => {
          let server = write_record(options, fake.port)
          @async.with_task_group(group => {
            let stopping = group.spawn(() => server.stop_in(Duration(10000)))
            fake.wait_for_request()
            ignore(write_record(options, fake.port))
            let start = @async.now()
            stopping.wait()
            // Generous deadlock guard only; returning without error proves the replacement record was seen.
            assert_true(@async.now() - start < 30_000L, msg=reply)
          })
          assert_eq(fake.requests.length(), 1)
        })
      })
    })
  }
}

///|
async test "each failure has a complete text" {
  let error = (status, text) => {
    let answer = ControlAnswer::{ status, text, }
    call_error(() => ignore(answer.success()))
  }
  let unknown = "The server answered with the status 418."
  assert_eq(error(418, ""), BadReply(unknown))
  assert_eq(error(418, "{}"), BadReply(unknown))
  assert_eq(
    error(418, "{\"error\":\"A reason.\"}"),
    BadReply("\{unknown} A reason."),
  )
  assert_eq(error(422, ""), Refused("The server refused the command."))
  assert_eq(error(503, ""), NotReachable("The server stops now."))
}

///|
test "only an unknown work command asks for a server upgrade" {
  let old = ControlAnswer::{ status: 404, text: "{\"error\":\"unsupported\"}", }
  for
    name in [
      "query_work", "change_work", "query_mixed_work", "change_mixed_work", "query_work_projects",
      "link_work_project",
    ] {
    let upgrade = try {
      ignore(old.command_result(name))
      false
    } catch {
      Refused(reason) => reason.contains("Upgrade")
      _ => false
    }
    assert_true(upgrade)
    for
      bad in [
        { ..old, text: "no JSON", },
        { ..old, text: "{}", },
        { status: 200, text: "broken", },
      ] {
      let malformed = try {
        ignore(bad.command_result(name))
        false
      } catch {
        BadReply(_) => true
        _ => false
      }
      assert_true(malformed)
    }
  }
  let legacy = try {
    ignore(old.command_result("query_intake"))
    false
  } catch {
    BadReply(_) => true
    _ => false
  }
  assert_true(legacy)
}
