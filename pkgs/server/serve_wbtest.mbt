///|
async test "a server writes its record, and its files are private" {
  with_place(async fn(place) {
    let options = place.options()
    place.serve(options, (running, _) => {
      assert_eq(running.instance(), @app.InstanceName::dev())
      assert_eq(running.version().to_string(), "1.2.3")
      assert_eq(
        running.address(),
        "http://127.0.0.1:\{running.port().to_int()}",
      )
      assert_eq(
        record_of(options),
        Running(
          port=running.port,
          version=options.version,
          secret=running.secret,
        ),
      )
      let docs = place.make("docs")
      ignore(control_call(running, "add_project", { "path": docs }))
      // On Windows the rights of the parent folder apply.
      guard !(@async.platform is Windows) else { return }
      let folder = options.folder
      assert_eq(mode_of(folder.path()), "700")
      for path in [folder.record(), folder.lock(), folder.projects()] {
        assert_eq(mode_of(path), "600", msg=path)
      }
    })
  })
}

///|
async test "one server for each instance" {
  with_place(async fn(place) {
    let options = place.options()
    place.serve(options, (running, _) => {
      let record = @fs.read_file(options.folder.record()).text()
      // It does not wait for the lock of a server that answers. If it did, then it
      // would start a server after the stop of this one.
      let place = {
        ..place,
        machine: { ..place.machine, lock_limit: Duration(10_000), },
      }
      let start = @async.now()
      assert_eq(place.start_failure(options), AlreadyRunning)
      assert_true(@async.now() - start < 2000L)
      assert_eq(@fs.read_file(options.folder.record()).text(), record)
      assert_eq(control(running, "GET /control/status").status, 200)
    })
  })
}

///|
async test "the wait for the lock has a limit when the server is silent" {
  with_place(async fn(place) {
    let options = place.options()
    with_lock(options, () => {
      with_fake(None, fake => {
        ignore(write_record(options, fake.port))
        let start = @async.now()
        assert_eq(place.start_failure(options), AlreadyRunning)
        assert_true(@async.now() - start < 2000L)
      })
    })
  })
}

///|
async test "a start gets the lock of a server that ends during a look" {
  with_place(async fn(place) {
    let options = place.options()
    make_private_folder(options.folder.path())
    // The look needs more time than the limit of the start.
    with_fake(None, fake => {
      ignore(write_record(options, fake.port))
      let lock = take_lock(options.folder, Duration(0))
      @async.with_task_group(group => {
        let taking = group.spawn(() => take_lock(options.folder, Duration(500)))
        fake.wait_for_request()
        lock.close()
        taking.wait().close()
      })
    })
  })
}

///|
async test "a start waits for the server that ends" {
  with_place(async fn(place) {
    let options = place.options()
    make_private_folder(options.folder.path())
    let lock = take_lock(options.folder, Duration(0))
    @async.with_task_group(group => {
      group.spawn_bg(() => {
        @async.sleep(60)
        lock.close()
      })
      let place = {
        ..place,
        machine: { ..place.machine, lock_limit: Duration(10_000), },
      }
      place.serve(options, (running, _) => {
        assert_eq(control(running, "GET /control/status").status, 200)
      })
    })
  })
}

///|
async test "a port in use" {
  with_place(async fn(place) {
    let other = @socket.TcpServer(@socket.Addr::parse("127.0.0.1:0"))
    defer other.close()
    let port = @core.Port::Port(other.addr.port())
    let options = place.options(port=Fixed(port))
    assert_eq(place.start_failure(options), NotStarted(PortInUse(port)))
    assert_eq(
      record_of(options),
      Failed(at=(place.machine.now)(), failure=PortInUse(port)),
    )
    // The failed start keeps no lock, and the desktop app takes another port.
    place.serve(place.options(port=Preferred(port)), (running, _) => {
      assert_true(running.port != port)
      assert_eq(control(running, "GET /control/status").status, 200)
    })
  })
}

///|
async test "a port that another program has on all addresses" {
  with_place(async fn(place) {
    // `[::]` also gets the connections to 127.0.0.1, as in Node.js.
    for address in ["0.0.0.0:0", "[::]:0"] {
      let other = @socket.TcpServer(
        @socket.Addr::parse(address),
        dual_stack=true,
      )
      defer other.close()
      let port = @core.Port::Port(other.addr.port())
      assert_eq(
        place.start_failure(place.options(port=Fixed(port))),
        NotStarted(PortInUse(port)),
        msg=address,
      )
      place.serve(place.options(port=Preferred(port)), (running, _) => {
        assert_true(running.port != port, msg=address)
      })
    }
  })
}

///|
async test "a restart gets its port while old connections are open" {
  with_place(async fn(place) {
    let free = @socket.TcpServer(@socket.Addr::parse("127.0.0.1:0"))
    let port = @core.Port::Port(free.addr.port())
    free.close()
    let choices : Array[@core.PortChoice] = [Fixed(port), Preferred(port)]
    let old : Array[@socket.Tcp] = []
    defer (for tcp in old {
      tcp.close()
    })
    for choice in choices {
      for _ in 0..<2 {
        place.serve(place.options(port=choice), (running, serving) => {
          assert_eq(running.port, port)
          // The client does not close its side.
          for _ in 0..<3 {
            let tcp = connect_to(port)
            old.push(tcp)
            tcp.write(request_text(port, "GET /", []))
            assert_eq(read_answer(tcp).status, 403)
          }
          assert_eq(control(running, "POST /control/stop").status, 202)
          serving.wait()
        })
      }
    }
  })
}

///|
async test "a port that is free is the port of the server" {
  with_place(async fn(place) {
    let other = @socket.TcpServer(@socket.Addr::parse("127.0.0.1:0"))
    let port = @core.Port::Port(other.addr.port())
    other.close()
    let choices : Array[@core.PortChoice] = [Fixed(port), Preferred(port)]
    for choice in choices {
      place.serve(place.options(port=choice), (running, _) => {
        assert_eq(running.port, port)
      })
    }
  })
}

///|
async test "a project file that the server cannot read stays as it is" {
  with_place(async fn(place) {
    let options = place.options()
    let path = options.folder.projects()
    make_private_folder(options.folder.path())
    let refused = async fn() {
      guard place.start_failure(options)
        is NotStarted(BadProjectFile(path=named, message~) as failure) else {
        fail("another failure")
      }
      assert_eq(named, path)
      assert_true(message.length() > 0)
      assert_eq(record_of(options), Failed(at=(place.machine.now)(), failure~))
    }
    for
      text in [
        "{\"format\":99,\"next\":1,\"projects\":[]}", "{\"format\":1,\"nex", "",
      ] {
      @fs.write_file(path, text, create_mode=CreateOrTruncate)
      refused()
      assert_eq(@fs.read_file(path).text(), text)
    }
    let bytes = b"\xff\xfe"
    @fs.write_file(path, bytes, create_mode=CreateOrTruncate)
    refused()
    assert_eq(@fs.read_file(path).binary(), bytes)
    @fs.remove(path)
    @fs.mkdir(path)
    refused()
  })
}

///|
async test "a start after a crash replaces the record and removes left files" {
  with_place(async fn(place) {
    let options = place.options()
    make_private_folder(options.folder.path())
    @fs.write_file(options.folder.record(), "half of a re")
    let left = options.folder.projects() + ".new-1"
    @fs.write_file(left, "half of a li")
    // The server cannot remove this one, and it still starts.
    let stuck = options.folder.record() + ".new-1"
    make_private_folder(below(stuck, "in"))
    place.serve(options, (running, _) => {
      assert_true(record_of(options) is Running(..))
      assert_false(@fs.exists(left))
      assert_eq(control(running, "GET /control/status").status, 200)
      assert_true(
        place.logs.iter().any(text => text.contains("server.json.new-1")),
      )
    })
  })
}

///|
async test "an instance folder that cannot be made is a failure" {
  with_place(async fn(place) {
    @fs.write_file(below(place.folder, "home"), "")
    let failure = place.start_failure(place.options())
    assert_true(failure is NotStarted(Other(_)))
  })
}

///|
async test "the next server has the same projects and no old session" {
  with_place(async fn(place) {
    let options = place.options()
    let docs = place.make("docs")
    let old : Ref[(Session, @core.Port)?] = Ref(None)
    place.serve(options, (running, _) => {
      ignore(control_call(running, "add_project", { "path": docs }))
      old.val = Some((open_session(running), running.port))
    })
    guard old.val is Some((session, port)) else { fail("no session") }
    place.serve({ ..options, port: Fixed(port), }, (running, _) => {
      guard control_call(running, "list_projects", {}).json()
        is [{ "path": String(path), .. }] else {
        fail("no project")
      }
      assert_eq(path, docs)
      let headers = [session.cookie_header(), bearer(session.key)]
      assert_eq(send(port, "GET /session", headers~).status, 403)
    })
  })
}

///|
/// The server ended: no record, a free lock, and a port that binds again.
async fn assert_stopped(
  options : ServeOptions,
  running : RunningServer,
) -> Unit {
  assert_false(@fs.exists(options.folder.record()))
  take_lock(options.folder, Duration(0)).close()
  let address = "127.0.0.1:\{running.port.to_int()}"
  @socket.TcpServer(@socket.Addr::parse(address), reuse_addr=true).close()
}

///|
/// The close message of a stop. It permits the view to connect again.
let close_message : Json = { "type": 7, "allowReconnect": true }

///|
async test "a control request stops the server, and the views can come back" {
  with_place(async fn(place) {
    let options = place.options()
    place.serve(options, (running, serving) => {
      open_session(running).with_view(view => {
        assert_eq(control(running, "POST /control/stop").status, 202)
        // There is no event: only a stop from a view is one.
        assert_eq(view.next(), close_message)
        serving.wait()
      })
      assert_stopped(options, running)
    })
  })
}

///|
async test "a view stops the server, and each view gets the event" {
  with_place(async fn(place) {
    let options = place.options()
    place.serve(options, (running, serving) => {
      open_session(running).with_view(first => {
        open_session(running).with_view(second => {
          let id = first.start("app:stop_app", {})
          for view in [first, second] {
            assert_eq(view.event(), ("app:app_stopping", {}))
          }
          assert_eq(first.reply(id), Ok({}))
          for view in [first, second] {
            assert_eq(view.next_non_diagnostic(), close_message)
          }
          serving.wait()
        })
      })
      assert_stopped(options, running)
    })
  })
}

///|
async test "a second view that stops the server gets a reply and no event" {
  with_place(async fn(place) {
    let late = place.make("late")
    place.searches.held.insert(late)
    place.serve(place.options(), (running, serving) => {
      open_session(running).with_view(view => {
        // An open call, so that the server does not end at once.
        let open = view.start("app:add_project", { "path": late })
        while place.searches.running < 1 {
          @async.sleep(1)
        }
        let first = view.start("app:stop_app", {})
        assert_eq(view.event(), ("app:app_stopping", {}))
        assert_eq(view.reply(first), Ok({}))
        assert_eq(view.call("app:stop_app", {}), Ok({}))
        place.searches.held.clear()
        ignore(view.event())
        assert_true(view.reply(open) is Ok(_))
        serving.wait()
      })
    })
  })
}

///|
async test "a control call of stop_app gets its reply before the end" {
  with_place(async fn(place) {
    let options = place.options()
    place.serve(options, (running, serving) => {
      let answer = control_call(running, "stop_app", {})
      assert_eq((answer.status, answer.body), (200, "{}"))
      serving.wait()
      assert_stopped(options, running)
    })
  })
}

///|
async test "a cancelled server stops and returns" {
  with_place(async fn(place) {
    let options = place.options()
    let returned = Ref(false)
    let started : @aqueue.Queue[RunningServer] = @aqueue.Queue(kind=Unbounded)
    @async.with_task_group(group => {
      let serving = group.spawn(() => {
        serve_with(options, place.machine, running => {
          ignore(started.try_put(running) catch { _ => false })
          // `ready` can still run when the server stops.
          @async.sleep(60_000)
        })
        returned.val = true
      })
      let running = started.get()
      open_session(running).with_view(view => {
        serving.cancel()
        assert_eq(view.next(), close_message)
      })
      while !returned.val {
        @async.sleep(1)
      }
      assert_stopped(options, running)
    })
  })
}

///|
async test "a stop lets an open call finish and accepts no new call" {
  with_place(async fn(place) {
    let options = place.options()
    let late = place.make("late")
    let docs = place.make("docs")
    place.searches.held.insert(late)
    place.serve(options, (running, serving) => {
      open_session(running).with_view(view => {
        @async.with_task_group(group => {
          let open = group.spawn(() => {
            control_call(running, "add_project", { "path": late })
          })
          let id = view.start("app:add_project", { "path": late })
          while place.searches.running < 2 {
            @async.sleep(1)
          }
          // A second stop has the same reply.
          for _ in 0..<2 {
            assert_eq(control(running, "POST /control/stop").status, 202)
          }
          assert_eq(control(running, "GET /control/status").status, 503)
          assert_eq(send(running.port, "GET /").status, 503)
          // The end of the server waits for the calls, not only for the replies.
          @async.sleep(reply_limit.millis() * 3)
          let add : Json = { "path": docs }
          assert_eq(control_call(running, "add_project", add).status, 503)
          assert_eq(
            view.call("app:add_project", add),
            Err("Mission Control stops now."),
          )
          place.searches.held.clear()
          assert_eq(open.wait().status, 200)
          ignore(view.event())
          assert_true(view.reply(id) is Ok(_))
          serving.wait()
        })
      })
      assert_stopped(options, running)
      let saved = @core.ProjectList::of_file_text(
        @fs.read_file(options.folder.projects()).text(),
        test_platform(),
      )
      assert_eq(
        saved
        .entries()
        .iter()
        .map(entry => entry.folder().to_string())
        .collect(),
        [late],
      )
    })
  })
}

///|
async test "a stop does not wait for a folder that does not answer" {
  with_place(drain_limit=Duration(200), async fn(place) {
    let options = place.options()
    let docs = place.make("docs")
    let late = place.make("late")
    place.serve(options, (running, serving) => {
      ignore(control_call(running, "add_project", { "path": docs }))
      // A read of a listed folder, and the search of a new one, in both ways in.
      place.checks.held.insert(docs)
      place.searches.held.insert(late)
      ignore(control_call(running, "list_projects", {}))
      assert_eq(place.checks.running, 1)
      open_session(running).with_view(view => {
        @async.with_task_group(group => {
          group.spawn_bg(allow_failure=true, () => {
            ignore(control_call(running, "add_project", { "path": late }))
          })
          ignore(view.start("app:add_project", { "path": late }))
          while place.searches.running < 2 {
            @async.sleep(1)
          }
          let start = @async.now()
          assert_eq(control(running, "POST /control/stop").status, 202)
          serving.wait()
          let time = @async.now() - start
          // The limit, and the end of the connections.
          assert_true(time >= 150L && time < 3000L, msg="\{time} ms")
        })
      })
      assert_eq((place.checks.running, place.searches.running), (1, 2))
      assert_stopped(options, running)
    })
  })
}
