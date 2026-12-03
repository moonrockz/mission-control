///|
/// A port on which nothing listens.
async fn free_port() -> @core.Port {
  let server = @socket.TcpServer(@socket.Addr::parse("127.0.0.1:0"))
  defer server.close()
  @core.Port::Port(server.addr.port())
}

///|
async test "find gives the server that runs" {
  with_server(async fn(place, running) {
    guard find(place.options().folder) is Some(found) else { fail("not found") }
    assert_eq(found.instance(), running.instance())
    assert_eq(found.version(), running.version())
    assert_eq(found.address(), running.address())
    assert_eq(found.secret, running.secret)
    assert_true(find(place.options(instance="nightly").folder) is None)
  })
}

///|
async test "a record that is not of a server that runs" {
  with_place(async fn(place) {
    let options = place.options()
    let folder = options.folder
    assert_true(find(folder) is None)
    // Looking for a server makes no folder.
    assert_false(@fs.exists(folder.path()))
    let port = free_port()
    let secret = new_secret()
    let running : @core.ServerRecord = Running(
      port~,
      version=options.version,
      secret~,
    )
    let failed : @core.ServerRecord = Failed(
      at=(place.machine.now)(),
      failure=PortInUse(port),
    )
    with_lock(options, () => {
      assert_true(find(folder) is None)
      for
        text in [
          "",
          "half of a re",
          "{\"format\":99,\"state\":\"running\"}",
          failed.to_text(),
          // Nothing listens on the port.
          running.to_text(),
        ] {
        write_private(folder.record(), text)
        assert_true(find(folder) is None, msg=text)
      }
    })
  })
}

///|
async test "a record of a server that died gets no request" {
  with_place(async fn(place) {
    let options = place.options()
    let status = "{\"app\":\"mission-control\",\"instance\":\"dev\",\"version\":\"1.2.3\",\"views\":0}"
    with_fake(Some(reply_text(200, status)), fake => {
      ignore(write_record(options, fake.port))
      assert_true(find(options.folder) is None)
      assert_eq(fake.requests, [])
      // The same record is correct while a process has the lock.
      with_lock(options, () => assert_true(find(options.folder) is Some(_)))
    })
  })
}

///|
async test "another program on the port is not the server" {
  with_place(async fn(place) {
    let options = place.options()
    with_lock(options, () => {
      for
        reply in [
          Some(reply_text(200, "{}")),
          Some(reply_text(200, "")),
          Some(reply_text(200, "<html>")),
          Some(
            reply_text(
              200, "{\"app\":\"mission-control\",\"instance\":\"nightly\",\"version\":\"1.2.3\",\"views\":0}",
            ),
          ),
          Some(
            reply_text(
              200, "{\"app\":\"other\",\"instance\":\"dev\",\"version\":\"1.2.3\",\"views\":0}",
            ),
          ),
          // Another instance of Mission Control can give 403 without a body.
          Some(reply_text(403, "")),
          Some(reply_text(404, "{}")),
          Some("SSH-2.0-OpenSSH\r\n"),
          Some(""),
          None,
        ] {
        with_fake(reply, fake => {
          let server = write_record(options, fake.port)
          let start = @async.now()
          assert_true(
            find(options.folder) is None,
            msg="\{@debug.to_string(reply)}",
          )
          assert_true(@async.now() - start < 3000L)
          guard fake.requests is [request] else {
            fail("\{fake.requests.length()} requests")
          }
          assert_true(request.has_prefix("GET /control/status HTTP/1.1\r\n"))
          assert_true(
            request.contains(
              "X-Mission-Control-Secret: \{server.secret.to_text()}\r\n",
            ),
          )
          assert_true(
            request.contains("Host: 127.0.0.1:\{fake.port.to_int()}\r\n"),
          )
        })
      }
    })
  })
}

///|
async test "find waits for a server that stops" {
  with_place(async fn(place) {
    let options = place.options()
    let late = place.make("late")
    place.searches.held.insert(late)
    place.serve(options, (running, serving) => {
      @async.with_task_group(group => {
        group.spawn_bg(() => {
          ignore(control_call(running, "add_project", { "path": late }))
        })
        while place.searches.running < 1 {
          @async.sleep(1)
        }
        assert_eq(control(running, "POST /control/stop").status, 202)
        let finding = group.spawn(() => find(options.folder))
        @async.sleep(200)
        assert_true(finding.try_wait() is None)
        place.searches.held.clear()
        assert_true(finding.wait() is None)
        take_lock(options.folder, Duration(0)).close()
        serving.wait()
      })
    })
  })
}

///|
async test "find has a limit for a server that does not end" {
  with_place(async fn(place) {
    let options = place.options()
    with_lock(options, () => {
      with_fake(Some(reply_text(503, "{\"error\":\"stops\"}")), fake => {
        ignore(write_record(options, fake.port))
        let start = @async.now()
        assert_true(find_in(options.folder, Duration(200)) is None)
        let time = @async.now() - start
        assert_true(time >= 200L && time < 3000L, msg="\{time} ms")
      })
    })
  })
}

///|
async test "find_all gives each server that runs, in the order of the names" {
  with_place(async fn(place) {
    let home = { "MISSION_CONTROL_HOME": below(place.folder, "home") }
    let base = @core.BaseFolder::of_env(test_platform(), home)
    let names = async fn() {
      find_all(base).map(server => server.instance().to_string())
    }
    assert_eq(names(), [])
    place.serve(place.options(instance="stable"), (_, _) => {
      place.serve(place.options(instance="nightly"), (_, _) => {
        place.serve(place.options(instance="b-2"), (_, _) => {
          // A server that died, a name that is not valid, and a file.
          ignore(write_record(place.options(instance="dead"), free_port()))
          @fs.mkdir(below(base.instances(), "Not a name"))
          @fs.write_file(below(base.instances(), "file"), "")
          assert_eq(names(), ["b-2", "nightly", "stable"])
        })
      })
      assert_eq(names(), ["stable"])
    })
    assert_eq(names(), [])
  })
}

///|
async test "find gives the server that starts when another one ends" {
  with_place(async fn(place) {
    let options = place.options()
    let status = "{\"app\":\"mission-control\",\"instance\":\"dev\",\"version\":\"1.2.3\",\"views\":0}"
    with_next_server(options, start_next => {
      with_fake(Some(reply_text(503, "{\"error\":\"stops\"}")), old => {
        with_fake(Some(reply_text(200, status)), next => {
          ignore(write_record(options, old.port))
          @async.with_task_group(group => {
            let finding = group.spawn(() => {
              find_in(options.folder, Duration(3000))
            })
            old.wait_for_request()
            start_next()
            let server = write_record(options, next.port)
            let start = @async.now()
            guard finding.wait() is Some(found) else { fail("not found") }
            assert_eq(found.secret, server.secret)
            assert_true(@async.now() - start < 2000L)
          })
        })
      })
    })
  })
}
