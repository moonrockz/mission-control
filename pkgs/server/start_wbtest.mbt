// These tests run `tests/launch-program` as real processes.

///|
/// The backend of the tests, which is also the backend of the program.
#cfg(target="native")
let backend : String = "native"

///|
#cfg(target="wasm")
let backend : String = "wasm"

///|
/// The command of the test program. The first test builds the program.
let launch_program : @async.Lazy[Array[String]] = Lazy(() => {
  build_launch_program(backend)
})

///|
async fn build_launch_program(backend : String) -> Array[String] {
  // The folder of the tests is the folder of the module.
  let root = @fs.realpath("../..")
  // Another folder, because `moon test` uses `_build`.
  let target_dir = "\{root}/_build/launch-program"
  let (code, output) = @process.collect_output_merged(
    "moon",
    [
      "build", "tests/launch-program", "--target", backend, "--target-dir", target_dir,
      "--debug", "--frozen",
    ],
    cwd=root,
    no_console_window=true,
  )
  guard code == 0 else { fail("no test program: \{output.text()}") }
  let path = "\{target_dir}/\{backend}/debug/build/moonrockz/mission-control-tests/launch-program/launch-program"
  if backend == "wasm" {
    [full_path("moonrun"), "\{path}.wasm"]
  } else {
    ["\{path}.exe"]
  }
}

///|
/// The full path of a program on the `PATH`.
async fn full_path(name : String) -> String {
  let search = if @async.platform is Windows { "where.exe" } else { "which" }
  let (code, output) = @process.collect_stdout(
    search,
    [name],
    no_console_window=true,
  )
  guard code == 0 && output.text().split("\n").next() is Some(line) else {
    fail("no \{name} on the PATH")
  }
  line.trim().to_owned()
}

///|
/// A starter for the test program.
async fn starter_of(args : Array[String]) -> Starter {
  match launch_program.wait() {
    [program, .. first] =>
      { program, args: ReadOnlyArray::from_array([..first, ..args]), }
    [] => fail("no program")
  }
}

///|
/// The starter for a server of the instance `dev` in a place.
async fn Place::starter(self : Place, port~ : Int32 = 0) -> Starter {
  starter_of(["serve", below(self.folder, "home"), "dev", "\{port}"])
}

///|
/// The processes that a test started.
priv struct Started {
  group : @async.TaskGroup[Unit]
  processes : Array[Process]
}

///|
/// A process, and on Windows the task that ends when it ends.
priv struct Process {
  pid : Int32
  end : @async.Task[Bool]?
}

///|
/// Waits for the process to exit.
async fn Process::wait_end(self : Process) -> Unit {
  match self.end {
    Some(end) => ignore(end.wait())
    None => ignore(wait_for_end(self.pid))
  }
}

///|
/// Ends the process as the system does for a program that does not answer.
async fn Process::kill(self : Process) -> Unit {
  (@process.hard_cancel().0)(self.pid)
  self.wait_end()
}

///|
/// Starts a process and keeps its ID.
async fn Started::spawn(
  self : Started,
  options : ServeOptions,
  starter : Starter,
) -> Int32 raise StartError {
  let pid = spawn_server(options.folder, starter)
  // On macOS, moonbitlang/async allows only one concurrent wait_pid per PID
  // (kqueue map guard), and `start` already calls wait_for_end(pid) while
  // waiting for readiness. On Linux (pidfd) and Windows (OpenProcess), keep
  // the eager watcher because opening a PID handle after exit traps on wasm.
  let end = if !(@async.platform is MacOS) {
    Some(self.group.spawn(no_wait=true, () => wait_for_end(pid)))
  } else {
    None
  }
  self.processes.push({ pid, end, })
  pid
}

///|
/// Finds or starts a server, with a process that the test ends.
async fn Started::server(
  self : Started,
  options : ServeOptions,
  starter : Starter,
  limit~ : Duration = Duration(15_000),
) -> RunningServer raise StartError {
  find_or_start_with(options.folder, () => self.spawn(options, starter), limit)
}

///|
/// Runs a test with processes. Each one ends after the test, also when the test fails.
async fn with_processes(run : async (Place, Started) -> Unit) -> Unit {
  // The build has no limit, and the test has one.
  ignore(launch_program.wait())
  with_place(async fn(place) {
    @async.with_task_group(async fn(group) {
      let started = { group, processes: [], }
      defer @async.protect_from_cancel(() => {
        for process in started.processes {
          process.kill()
        }
      })
      run(place, started)
    })
  })
}

///|
/// Starts a process and waits until its log has the text. The limit of the start begins
/// after this, so the time that a busy machine needs to start the program is not in the
/// limit. After 30 seconds the test continues, and its check shows the log.
async fn Started::spawn_until_log(
  self : Started,
  options : ServeOptions,
  starter : Starter,
  text : String,
) -> Int32 raise StartError {
  let pid = self.spawn(options, starter)
  let end = @async.now() + 30_000L
  while @async.now() < end && (log_of(options) catch { _ => "" }) != text {
    @async.sleep(look_delay.millis())
  }
  pid
}

///|
/// The log of the instance.
async fn log_of(options : ServeOptions) -> String {
  @fs.read_file(options.folder.log()).text().replace_all(old="\r\n", new="\n")
}

///|
async fn start_error(run : async () -> Unit raise StartError) -> StartError {
  try run() catch {
    error => error
  } noraise {
    _ => fail("the start had success")
  }
}

///|
/// The error of a start that waited 0.3 seconds for another server or start.
fn late_error(
  options : ServeOptions,
  log_tail : ReadOnlyArray[String],
) -> StartError {
  Failed(
    reason="A server of the instance dev runs or starts, but it did not answer in 0.3 seconds.",
    log_tail~,
    log=options.folder.log(),
  )
}

///|
async test "a command starts a server, and the next one finds it" {
  with_processes(async fn(place, started) {
    let options = place.options()
    let starter = place.starter()
    let running = started.server(options, starter)
    assert_eq(running.views(), 0)
    assert_eq(running.version(), @contracts.version())
    let again = started.server(options, starter)
    assert_eq(again.address(), running.address())
    assert_eq(started.processes.length(), 1)
    // The log has both outputs. The server runs in the folder of the instance.
    let log = log_of(options)
    assert_true(log.contains("background=1\n"), msg=log)
    assert_true(log.contains("folder=\{options.folder.path()}\n"), msg=log)
    if !(@async.platform is Windows) {
      assert_eq(mode_of(options.folder.path()), "700")
      assert_eq(mode_of(options.folder.log()), "600")
    }
    running.stop()
    assert_stopped(options, running)
    started.processes[0].wait_end()
    assert_true(find(options.folder) is None)
  })
}

///|
/// The system sends these signals to each process of a group: a terminal that closes,
/// Ctrl+C, `Ctrl+\` and Ctrl+Z. The server is in the group of the command that started
/// it, for example when a script runs the command.
async test "a server in the background continues after the signals of a terminal" {
  // On Windows the server has its own console.
  guard !(@async.platform is Windows) else { return }
  with_processes(async fn(place, started) {
    let options = place.options()
    let running = started.server(options, place.starter())
    let pid = started.processes[0].pid
    for signal in ["HUP", "INT", "QUIT", "TSTP"] {
      let code = @process.run("kill", ["-\{signal}", "\{pid}"])
      assert_eq(code, 0)
      @async.sleep(200)
      assert_eq(running.views(), 0)
    }
    running.stop()
    assert_stopped(options, running)
  })
}

///|
async test "starts at the same time give one server" {
  with_processes(async fn(place, started) {
    let options = place.options()
    let starter = place.starter()
    let servers = @async.all(
      Array::make(4, () => started.server(options, starter)),
    )
    for server in servers {
      assert_eq(server.address(), servers[0].address())
      assert_eq(server.views(), 0)
    }
    // The others waited, so no process is there that can start a server later.
    assert_eq(started.processes.length(), 1)
  })
}

///|
async test "each start at the same time gets the reason of a failure" {
  with_processes(async fn(place, started) {
    let options = place.options()
    with_fake(Some(""), fake => {
      let starter = place.starter(port=fake.port.to_int())
      let errors = @async.all(
        Array::make(3, () => {
          start_error(() => ignore(started.server(options, starter)))
        }),
      )
      assert_eq(errors, Array::make(3, PortInUse(fake.port)))
    })
  })
}

///|
async test "a start that waits for another start has a limit" {
  with_place(async fn(place) {
    let options = place.options()
    guard take_turn(options.folder) is Some(turn) else { fail("no turn") }
    let start = @async.now()
    let error = start_error(() => {
      ignore(
        find_or_start_with(
          options.folder,
          () => raise failed(options.folder, "a second start"),
          Duration(300),
        ),
      )
    })
    assert_eq(error, late_error(options, []))
    // Generous deadlock guard only; `late_error` deterministically verifies the timeout.
    assert_true(@async.now() - start < 30_000L)
    // Another test can start a process now, which refers to the open file.
    turn.unlock()
    turn.close()
    guard take_turn(options.folder) is Some(next) else { fail("no next turn") }
    next.close()
  })
}

///|
async test "commands that end leave one server, and their output ends" {
  with_processes(async fn(place, _) {
    let options = place.options()
    let server = place.starter()
    let command = starter_of(
      [
        "start",
        below(place.folder, "home"),
        "dev",
        server.program,
        ..server.args,
      ],
    )
    // The server is not a child of the test, so its PID is not known here. The test
    // stops it, and its own limit ends it when the stop fails.
    defer @async.protect_from_cancel(() => {
      if find(options.folder) is Some(Answers(running)) {
        running.stop()
      }
      // The process has its folder open until it ends.
      retry_in_use(() => {
        @fs.rmdir(options.folder.path(), recursive=true, allow_missing=true)
      })
    })
    // Each pipe is there before the first command starts. On the native backend,
    // `moonbitlang/async` (0.22.11) makes a pipe and then sets `FD_CLOEXEC` on it, in
    // two steps, and on Linux and macOS a new process gets each file that does not
    // have this flag. A command that starts between the two steps gets the pipe of
    // another command and gives it to the server that it starts. Then the output of
    // that other command does not end.
    let runs : Array[async () -> String] = []
    for _ in 0..<3 {
      let (read, write) = @process.read_from_process()
      runs.push(() => {
        defer read.close()
        @process.spawn_orphan(
          command.program,
          command.args[:],
          stdout=write,
          stderr=write,
          no_console_window=true,
        )
        |> ignore
        // This ends when no process has the pipe.
        read.read_all().text()
      })
    }
    let outputs = @async.all(runs)
    guard find(options.folder) is Some(Answers(running)) else {
      fail("no server: \{@debug.to_string(outputs)}")
    }
    assert_eq(outputs, Array::make(3, "\{running.address()}\n"))
    assert_eq(running.views(), 0)
  })
}

///|
async test "a server that ends during its start is a failure at once" {
  with_processes(async fn(place, started) {
    let options = place.options()
    let folder = options.folder
    // The reason of an older start is not the reason of this one.
    let old : @core.ServerRecord = Failed(
      at=@app.UnixMillis::UnixMillis(1000L),
      failure=PortInUse(@core.Port::Port(3090)),
    )
    make_private_folder(folder.path())
    write_private(folder.record(), old.to_text())
    let starter = starter_of(["crash"])
    let start = @async.now()
    let error = start_error(() => ignore(started.server(options, starter)))
    // Generous deadlock guard only; the crash reason below proves it did not wait for timeout.
    assert_true(@async.now() - start < 30_000L)
    let lines = ReadOnlyArray::from_array(
      Array::makei(20, i => "line \{i + 6}"),
    )
    assert_eq(
      error,
      Failed(
        reason="The server ended during its start.",
        log_tail=lines,
        log=folder.log(),
      ),
    )
  })
}

///|
/// A server writes its failure to the record first and prints the reason after it.
async test "a failure in the record waits for the reason in the log" {
  with_processes(async fn(place, started) {
    let options = place.options()
    // The program writes the record itself, so a slow start of it takes no time from the
    // wait.
    let starter = starter_of(["late-reason", below(place.folder, "home"), "dev"])
    let error = start_error(() => {
      ignore(started.server(options, starter, limit=Duration(15_000)))
    })
    assert_eq(
      error,
      Failed(reason="No.", log_tail=["the reason"], log=options.folder.log()),
    )
  })
}

///|
async test "a server that does not answer is a failure after the limit" {
  with_processes(async fn(place, started) {
    let options = place.options()
    let starter = starter_of(["silent"])
    // The log of an older server goes away, and so do its rights.
    make_private_folder(options.folder.path())
    @fs.write_file(options.folder.log(), "old\n", permission=0o644)
    let start = Ref(0L)
    let error = start_error(() => {
      ignore(
        find_or_start_with(
          options.folder,
          () => {
            let pid = started.spawn_until_log(options, starter, "out\nerr\n")
            start.val = @async.now()
            pid
          },
          Duration(3000),
        ),
      )
    })
    let time = @async.now() - start.val
    // Lower bound verifies the 3s limit elapsed; upper bound is a generous deadlock guard.
    assert_true(time >= 3000L && time < 30_000L, msg="\{time} ms")
    assert_eq(
      error,
      Failed(
        reason="The server did not answer in 3 seconds.",
        log_tail=["out", "err"],
        log=options.folder.log(),
      ),
    )
    if !(@async.platform is Windows) {
      assert_eq(mode_of(options.folder.log()), "600")
    }
  })
}

///|
async test "a program that does not exist" {
  with_place(async fn(place) {
    let options = place.options()
    let program = below(place.folder, "nope.exe")
    let starter = { program, args: [], }
    guard start_error(() => ignore(find_or_start(options.folder, starter)))
      is Failed(reason~, log_tail=[], log~) else {
      fail("another error")
    }
    assert_true(reason.has_prefix("\{program} does not start: "), msg=reason)
    assert_eq(log, options.folder.log())
  })
}

///|
/// Windows looks for a name in the working directory first, which can be a repository of
/// another person.
async test "a start needs the full path of the program" {
  with_place(async fn(place) {
    let options = place.options()
    for program in ["whoami", "./whoami", "bin/whoami", ""] {
      assert_eq(
        start_error(() => {
          ignore(find_or_start(options.folder, { program, args: [], }))
        }),
        Failed(
          reason="\{program} does not start: It is not a full path.",
          log_tail=[],
          log=options.folder.log(),
        ),
      )
    }
  })
}

///|
async test "a start that finds its port in use" {
  with_processes(async fn(place, started) {
    let options = place.options()
    with_fake(Some(""), fake => {
      let starter = place.starter(port=fake.port.to_int())
      assert_eq(
        start_error(() => ignore(started.server(options, starter))),
        PortInUse(fake.port),
      )
    })
  })
}

///|
async test "a start that cannot read the project file" {
  with_processes(async fn(place, started) {
    let options = place.options()
    make_private_folder(options.folder.path())
    @fs.write_file(options.folder.projects(), "half of a li")
    let starter = place.starter()
    guard start_error(() => ignore(started.server(options, starter)))
      is Failed(reason~, log_tail~, ..) else {
      fail("another error")
    }
    let path = options.folder.projects()
    assert_true(reason.has_prefix("\{path} cannot be used. "), msg=reason)
    assert_true(log_tail.length() > 0)
  })
}

///|
async test "a start after a killed server has the same projects" {
  with_processes(async fn(place, started) {
    let options = place.options()
    let starter = place.starter()
    let path = place.make("docs")
    let killed = started.server(options, starter)
    let added = killed.call(@app.add_project, {
      path,
      title: None,
      caption: None,
    })
    started.processes[0].kill()
    assert_true(@fs.exists(options.folder.record()))
    assert_true(find(options.folder) is None)
    let running = started.server(options, starter)
    assert_eq(started.processes.length(), 2)
    assert_eq(
      running.call(@app.list_projects, @proton_contract.EmptyRequest::{ }),
      [added.project],
    )
  })
}

///|
async test "a start waits for a server that stops, and then starts a new one" {
  with_processes(async fn(place, started) {
    let options = place.options()
    let starter = place.starter()
    let late = place.make("late")
    place.searches.held.insert(late)
    place.serve(options, (old, serving) => {
      @async.with_task_group(group => {
        group.spawn_bg(() => {
          ignore(
            old.call(@app.add_project, {
              path: late,
              title: None,
              caption: None,
            }),
          )
        })
        while place.searches.running < 1 {
          @async.sleep(1)
        }
        assert_eq(control(old, "POST /control/stop").status, 202)
        let starting = group.spawn(() => started.server(options, starter))
        @async.sleep(300)
        assert_eq(started.processes.length(), 0)
        place.searches.held.clear()
        let running = starting.wait()
        assert_true(running.secret != old.secret)
        assert_eq(started.processes.length(), 1)
        serving.wait()
      })
    })
  })
}

///|
async test "a server that has the lock and does not answer" {
  with_place(async fn(place) {
    let options = place.options()
    make_private_folder(options.folder.path())
    @fs.write_file(options.folder.log(), "one\ntwo\n")
    with_lock(options, () => {
      let error = start_error(() => {
        ignore(
          find_or_start_with(
            options.folder,
            () => raise failed(options.folder, "a second server"),
            Duration(300),
          ),
        )
      })
      assert_eq(error, late_error(options, ["one", "two"]))
    })
  })
}

///|
async test "wait_for gives the server that another program starts" {
  with_place(async fn(place) {
    let options = place.options()
    @async.with_task_group(group => {
      let waiting = group.spawn(() => {
        wait_for(options.folder, since=(place.machine.now)())
      })
      @async.sleep(100)
      place.serve(options, (running, _) => {
        assert_eq(waiting.wait().address(), running.address())
      })
    })
  })
}

///|
async test "wait_for gives the failure of this start only" {
  with_place(async fn(place) {
    let folder = place.options().folder
    let port = @core.Port::Port(3090)
    make_private_folder(folder.path())
    let record = async fn(at : Int64) {
      let at = @app.UnixMillis::UnixMillis(at)
      let record : @core.ServerRecord = Failed(at~, failure=PortInUse(port))
      write_private(folder.record(), record.to_text())
    }
    let since = @app.UnixMillis::UnixMillis(2000L)
    record(1999L)
    assert_eq(
      start_error(() => ignore(wait_for_in(folder, since~, Duration(300)))),
      Failed(
        reason="The server did not answer in 0.3 seconds.",
        log_tail=[],
        log=folder.log(),
      ),
    )
    for at in [2000L, 2001L] {
      record(at)
      let start = @async.now()
      assert_eq(
        start_error(() => ignore(wait_for(folder, since~))),
        PortInUse(port),
      )
      // Generous deadlock guard only; PortInUse proves the recorded failure returned.
      assert_true(@async.now() - start < 30_000L)
    }
  })
}

///|
async test "the last lines of a long log" {
  with_place(async fn(place) {
    let folder = place.options().folder
    make_private_folder(folder.path())
    assert_eq(last_log_lines(folder), [])
    for line_end in ["\n", "\r\n"] {
      let text = Array::makei(30_000, i => "é \{i}").join(line_end) + line_end
      @fs.write_file(folder.log(), text, create_mode=CreateOrTruncate)
      assert_eq(
        last_log_lines(folder),
        ReadOnlyArray::from_array(Array::makei(20, i => "é \{i + 29_980}")),
      )
    }
  })
}
