///|
/// A port on which nothing listens.
async fn free_port() -> @core.Port {
  let server = @socket.TcpServer(@socket.Addr::parse("127.0.0.1:0"))
  defer server.close()
  @core.Port::Port(server.addr.port())
}

///|
/// The status of a server of the instance `dev`.
let dev_status : String = "{\"app\":\"mission-control\",\"instance\":\"dev\",\"version\":\"1.2.3\",\"views\":0}"

///|
/// The record of a server of a newer version.
let newer_record : String = "{\"format\":99,\"state\":\"running\"}"

///|
/// Checks that a server of the instance `dev` runs and does not answer.
fn assert_silent(found : FoundServer?, what : String) -> Unit raise {
  guard found is Some(Silent(name)) && name.to_string() == "dev" else {
    fail("not silent: \{what}")
  }
}

///|
async test "find gives the server that runs" {
  with_server(async fn(place, running) {
    guard find(place.options().folder) is Some(Answers(found)) else {
      fail("not found")
    }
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
    let texts = [
      "",
      "half of a re",
      failed.to_text(),
      // Nothing listens on the port.
      running.to_text(),
    ]
    let short = Duration(200)
    with_lock(options, () => {
      assert_silent(find_in(folder, short), "no record")
      for text in texts {
        write_private(folder.record(), text)
        assert_silent(find_in(folder, short), text)
      }
    })
    // Without the lock there is no server.
    for text in [..texts, newer_record] {
      write_private(folder.record(), text)
      assert_true(find(folder) is None, msg=text)
    }
  })
}

///|
async test "a record of a server that died gets no request" {
  with_place(async fn(place) {
    let options = place.options()
    with_fake(Some(reply_text(200, dev_status)), fake => {
      ignore(write_record(options, fake.port))
      assert_true(find(options.folder) is None)
      assert_eq(fake.requests, [])
      // The same record is correct while a process has the lock.
      with_lock(options, () => {
        assert_true(find(options.folder) is Some(Answers(_)))
      })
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
          assert_silent(
            find_in(options.folder, Duration(200)),
            @debug.to_string(reply),
          )
          let time = @async.now() - start
          assert_true(time >= 200L && time < 3000L, msg="\{time} ms")
          guard fake.requests is [request, ..] else { fail("no request") }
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
        assert_silent(find_in(options.folder, Duration(200)), "stops")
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
      find_all(base).map(found => found.server().instance().to_string())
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
    // Model a replacement between looks: the instance lock stays held while
    // the old record disappears and the replacement gets a new secret and port.
    with_lock(options, () => {
      with_fake(Some(reply_text(503, "{\"error\":\"stops\"}")), old => {
        with_fake(Some(reply_text(200, dev_status)), next => {
          ignore(write_record(options, old.port))
          @async.with_task_group(group => {
            // The limits are longer than the test, so a busy machine changes nothing.
            // The test of the steps has the limits.
            let finding = group.spawn(() => {
              find_in(options.folder, Duration(60_000), silent=Duration(60_000))
            })
            old.wait_for_request()
            remove_made(options.folder.record())
            // The new server has the lock, and reads its files.
            @async.sleep(200)
            assert_true(finding.try_wait() is None)
            let server = write_record(options, next.port)
            guard finding.wait() is Some(Answers(found)) else {
              fail("not found")
            }
            assert_eq(found.secret, server.secret)
          })
        })
      })
    })
  })
}

///|
test "a stop does not use the time of a silent server" {
  let name = @app.InstanceName::InstanceName("dev")
  let silent = Look::Found(Silent(name))
  // The result of the looks at these times, or `None` when the search continues.
  let ends_after = (looks : Array[(Look, Int64)]) => {
    let mut search = Search(name, end=6000L, silent=Duration(1000))
    for entry in looks {
      match search.after(entry.0, entry.1) {
        Ends(found) => return Some((found is Some(_), entry.1))
        Continues(next) => search = next
      }
    }
    None
  }
  @expect.expect_all(s => {
    for
      row in [
        // The stop needs more time than a silent server gets, and the new server is
        // silent for a moment.
        (
          [(Look::Stops, 0L), (Stops, 1300L), (silent, 1400L), (silent, 2399L)],
          None,
        ),
        ([(silent, 0L), (silent, 999L)], None),
        ([(silent, 0L), (silent, 1000L)], Some((true, 1000L))),
        ([(silent, 0L), (Stops, 900L), (silent, 1100L), (silent, 2000L)], None),
        ([(Stops, 5999L)], None),
        ([(Stops, 6000L)], Some((true, 6000L))),
        ([(silent, 0L), (NoServer, 500L)], Some((false, 500L))),
      ] {
      s.expect(ends_after(row.0)).to_equal(row.1)
    }
  })
}

///|
async test "a server of a newer version has its own result" {
  with_place(async fn(place) {
    let options = place.options()
    let folder = options.folder
    let text = "The server of the instance dev is from a newer version of Mission Control. Its server.json has the format 99, which this version does not know."
    with_lock(options, () => {
      write_private(folder.record(), newer_record)
      guard find(folder) is Some(found) else { fail("not found") }
      assert_true(found is NewerFormat(_, 99))
      assert_eq(call_error(() => ignore(found.server())), NotReachable(text))
      // A start does not wait for its limit, and starts nothing.
      let start = @async.now()
      let error = start_error(() => {
        ignore(
          find_or_start_with(
            folder,
            () => raise failed(folder, "a second server"),
            Duration(10_000),
          ),
        )
      })
      let failure = StartError::Failed(
        reason=text,
        log_tail=[],
        log=folder.log(),
      )
      assert_eq(error, failure)
      assert_true(@async.now() - start < 5000L)
      let since = (place.machine.now)()
      assert_eq(
        start_error(() => ignore(wait_for_in(folder, since~, Duration(300)))),
        failure,
      )
    })
  })
}

///|
async test "a server that does not answer has a text" {
  let name = @app.InstanceName::InstanceName("dev")
  assert_eq(
    call_error(() => ignore(FoundServer::Silent(name).server())),
    NotReachable("A server of the instance dev runs, but it does not answer."),
  )
}

///|
async test "find has a limit for a server that does not answer" {
  with_place(async fn(place) {
    let options = place.options()
    with_lock(options, () => {
      let start = @async.now()
      assert_silent(find(options.folder), "no record")
      let time = @async.now() - start
      assert_true(time >= 1000L && time < 5000L, msg="\{time} ms")
    })
  })
}

///|
async test "find waits for a server that starts" {
  with_place(async fn(place) {
    let options = place.options()
    with_lock(options, () => {
      with_fake(Some(reply_text(200, dev_status)), fake => {
        // The process has the lock and the record of an older server.
        write_private(options.folder.record(), newer_record)
        @async.with_task_group(group => {
          let finding = group.spawn(() => find(options.folder))
          @async.sleep(200)
          let server = write_record(options, fake.port)
          guard finding.wait() is Some(Answers(found)) else {
            fail("not found")
          }
          assert_eq(found.secret, server.secret)
        })
      })
    })
  })
}

///|
async test "find_all says why it cannot read the folder" {
  with_place(async fn(place) {
    let home = { "MISSION_CONTROL_HOME": below(place.folder, "home") }
    let base = @core.BaseFolder::of_env(test_platform(), home)
    assert_true(find_all(base) is [])
    @fs.mkdir(below(place.folder, "home"))
    // A file in the place of the folder.
    @fs.write_file(base.instances(), "")
    try find_all(base) catch {
      NotReadable(path~, reason~) => {
        assert_eq(path, base.instances())
        assert_true(reason.length() > 0)
      }
    } noraise {
      _ => fail("no error")
    }
  })
}

///|
async test "find_all has the servers that do not answer" {
  with_place(async fn(place) {
    let home = { "MISSION_CONTROL_HOME": below(place.folder, "home") }
    let base = @core.BaseFolder::of_env(test_platform(), home)
    let silent = place.options(instance="a")
    let newer = place.options(instance="b")
    with_lock(silent, () => {
      with_lock(newer, () => {
        write_private(newer.folder.record(), newer_record)
        place.serve(place.options(instance="c"), (running, _) => {
          guard find_all(base)
            is [Silent(a), NewerFormat(b, 99), Answers(found)] else {
            fail("another result")
          }
          assert_eq([a.to_string(), b.to_string()], ["a", "b"])
          assert_eq(found.secret, running.secret)
        })
      })
    })
  })
}

///|
async test "a server that ends during a look is no server" {
  with_place(async fn(place) {
    let options = place.options()
    make_private_folder(options.folder.path())
    // The program does not answer, so the look needs its complete limit.
    with_fake(None, fake => {
      ignore(write_record(options, fake.port))
      let lock = take_lock(options.folder, Duration(0))
      @async.with_task_group(group => {
        let finding = group.spawn(() => find(options.folder))
        fake.wait_for_request()
        lock.close()
        assert_true(finding.wait() is None)
      })
    })
  })
}
