///|
/// A server in memory. It can start and stop, as the real one does.
priv struct TestServer {
  mut runs : Bool
  mut line : TestLine?
  /// The number of connections that opened.
  mut opened : Int32
}

///|
/// One connection to the `TestServer`. Like a hub connection, it keeps one
/// handler for each name.
priv struct TestLine {
  handlers : Map[String, (String) -> Unit]
  mut ended : Bool
  end : @async.Cond
}

///|
suberror TestServerError {
  ServerDown
  NoSuchMethod(String)
}

///|
fn TestServer::start(self : TestServer) -> Unit {
  self.runs = true
}

///|
fn TestServer::stop(self : TestServer) -> Unit {
  self.runs = false
  self.drop_line()
}

///|
/// Ends the connection. The server continues.
fn TestServer::drop_line(self : TestServer) -> Unit {
  if self.line is Some(line) {
    line.ended = true
    line.end.broadcast()
  }
}

///|
fn TestServer::send(self : TestServer, route : String, json : String) -> Unit {
  if self.line is Some(line) && line.handlers.get(route) is Some(handler) {
    handler(json)
  }
}

///|
async fn TestServer::open(
  self : TestServer,
  body : async (Line) -> Unit,
) -> Unit {
  guard self.runs else { raise ServerDown }
  let line = { handlers: Map([]), ended: false, end: @async.Cond(), }
  self.line = Some(line)
  self.opened += 1
  defer {
    self.line = None
  }
  body({
    call: (name, request) => {
      match name.to_string() {
        "app:echo" => request
        "app:wait" => {
          while true {
            line.end.wait()
          }
          request
        }
        other => raise NoSuchMethod(other)
      }
    },
    listen: (name, handler) => line.handlers[name.to_string()] = handler,
    lost: () => {
      while !line.ended {
        line.end.wait()
      }
    },
  })
}

///|
fn test_server(runs~ : Bool) -> TestServer {
  { runs, line: None, opened: 0, }
}

///|
let echo : @proton_contract.Command[String, String] = @proton_contract.command(
  "echo",
)

///|
let wait : @proton_contract.Command[String, String] = @proton_contract.command(
  "wait",
)

///|
let changed : @proton_contract.Event[String] = @proton_contract.event("changed")

///|
/// Gives other tasks time to run. No test waits for a real delay.
async fn settle() -> Unit {
  for _ in 0..<20 {
    @async.pause()
  }
}

///|
/// Runs `body` while the connection runs, and gives each state in its order.
async fn states_of(
  connection : Connection,
  body : async () -> Unit,
) -> Array[ConnectionState] {
  let states = []
  @async.with_task_group(group => {
    group.spawn_bg(no_wait=true, () => {
      (connection.run)(state => states.push(state))
    })
    settle()
    body()
    settle()
  })
  states
}

///|
/// The failure of a call, or `None` when the call has a reply or no end.
fn failure_now(
  connection : Connection,
  command : @proton_contract.Command[String, String],
) -> Ref[@proton_client.ClientFailure?] {
  let failure = Ref(None)
  ignore(
    connection.client.invoke_with_callbacks(command, "hello", _ => (), error => {
      failure.val = Some(error)
    }),
  )
  failure
}

///|
test "the UI tries at once, after 1, 2 and 5 seconds, and then each 5 seconds" {
  assert_eq(Array::makei(6, retry_delay), [0, 1000, 2000, 5000, 5000, 5000])
}

///|
test "each event gives the next state and the number of failed tries" {
  let states : Array[ConnectionState] = [
    Connecting,
    Connected,
    Reconnecting,
    Restarted,
    Stopped,
  ]
  // Each row gives, for one event, the next state of each state above.
  let table : Array[(ConnectionEvent, Array[ConnectionState], Int32)] = [
    (Opened, [Connected, Connected, Connected, Restarted, Stopped], 0),
    (Lost, [Reconnecting, Reconnecting, Reconnecting, Restarted, Stopped], 3),
    (
      TryFailed(Valid),
      [Reconnecting, Reconnecting, Reconnecting, Restarted, Stopped],
      4,
    ),
    (
      TryFailed(NoAnswer),
      [Reconnecting, Reconnecting, Reconnecting, Restarted, Stopped],
      4,
    ),
    (
      TryFailed(Invalid),
      [Restarted, Restarted, Restarted, Restarted, Stopped],
      3,
    ),
    (Ended, [Stopped, Stopped, Stopped, Restarted, Stopped], 3),
  ]
  for row in table {
    let (event, expected, failed_tries) = row
    for i, state in states {
      let final_state = state is (Restarted | Stopped)
      let after = next({ state, failed_tries: 3, }, event)
      assert_eq(after.state, expected[i])
      assert_eq(after.failed_tries, if final_state { 3 } else { failed_tries })
    }
  }
}

///|
test "a call with no connection fails at once" {
  let server = test_server(runs=true)
  let connection = Connection::over(body => server.open(body), () => Valid)
  let failure = failure_now(connection, echo)
  assert_true(failure.val is Some(TransportFailure(_)))
}

///|
async test "a call gets the reply of the server" {
  let server = test_server(runs=true)
  let connection = Connection::over(body => server.open(body), () => Valid)
  let states = states_of(connection, () => {
    assert_eq(connection.client.invoke(echo, "hello"), "hello")
  })
  assert_eq(states, [Connecting, Connected])
}

///|
async test "a call works when the UI learns that it is connected" {
  let server = test_server(runs=true)
  let connection = Connection::over(body => server.open(body), () => Valid)
  let replies = []
  @async.with_task_group(group => {
    group.spawn_bg(no_wait=true, () => {
      (connection.run)(state => {
        if state is Connected {
          ignore(
            connection.client.invoke_with_callbacks(
              echo,
              "first",
              reply => replies.push(reply),
              error => replies.push(error.message()),
            ),
          )
        }
      })
    })
    settle()
  })
  assert_eq(replies, ["first"])
}

///|
async test "a call that waits fails when the connection ends" {
  let server = test_server(runs=true)
  let connection = Connection::over(body => server.open(body), () => Valid)
  let failures = []
  ignore(
    states_of(connection, () => {
      let lost = failure_now(connection, wait)
      settle()
      failures.push(lost.val is None)
      server.drop_line()
      settle()
      failures.push(lost.val is Some(TransportFailure(_)))
      let stopped = failure_now(connection, wait)
      settle()
      failures.push(stopped.val is None)
      (connection.stopped)()
      settle()
      failures.push(stopped.val is Some(TransportFailure(_)))
      failures.push(failure_now(connection, echo).val is Some(_))
    }),
  )
  assert_eq(failures, [true, true, true, true, true])
}

///|
async test "each listener gets each event one time, also after a second connection" {
  let server = test_server(runs=true)
  let connection = Connection::over(body => server.open(body), () => Valid)
  let got = []
  let listen = (name : String) => {
    connection.client.subscribe(changed, text => got.push("\{name} \{text}"), error => {
      got.push(error.message())
    })
  }
  let first = listen("first")
  ignore(listen("second"))
  let states = states_of(connection, () => {
    server.send("app:changed", "\"one\"")
    server.drop_line()
    settle()
    server.send("app:changed", "\"two\"")
    first.close()
    ignore(listen("third"))
    server.send("app:changed", "\"three\"")
  })
  assert_eq(states, [Connecting, Connected, Reconnecting, Connected])
  assert_eq(got, [
    "first one", "second one", "first two", "second two", "second three", "third three",
  ])
}

///|
async test "a listener of a new event gets it on the open connection" {
  let server = test_server(runs=true)
  let connection = Connection::over(body => server.open(body), () => Valid)
  let got = []
  ignore(
    states_of(connection, () => {
      ignore(
        connection.client.subscribe(changed, text => got.push(text), error => {
          got.push(error.message())
        }),
      )
      server.send("app:changed", "\"late\"")
    }),
  )
  assert_eq(got, ["late"])
}

///|
test "an event name that a hub cannot have fails when the UI subscribes" {
  let server = test_server(runs=true)
  let connection = Connection::over(body => server.open(body), () => Valid)
  let event : @proton_contract.Event[String] = @proton_contract.event(
    "two words",
  )
  let failure = try {
    ignore(connection.client.subscribe(event, _ => (), _ => ()))
    None
  } catch {
    error => Some(error)
  }
  assert_true(failure is Some(InvalidContract(_)))
}

///|
async test "the loop waits longer after each failed try, and starts again at 0 after a connection" {
  let server = test_server(runs=false)
  let delays = []
  let connection = Connection::over(body => server.open(body), () => NoAnswer, sleep=delay => {
    delays.push(delay)
    // The server starts before the sixth try, and again before the ninth.
    if delays.length() is (6 | 9) {
      server.start()
    }
    @async.pause()
  })
  let states = states_of(connection, () => {
    settle()
    server.stop()
    settle()
  })
  assert_eq(states, [
    Connecting,
    Reconnecting,
    Connected,
    Reconnecting,
    Connected,
  ])
  assert_eq(delays, [0, 1000, 2000, 5000, 5000, 5000, 0, 1000, 2000])
}

///|
async test "the UI learns of a loss before the old connection is closed" {
  let server = test_server(runs=true)
  let connection = Connection::over(
    body => {
      server.open(body)
      // The hub client can need a second to close its WebSocket.
      @async.sleep(3600000)
    },
    () => Valid,
  )
  let states = states_of(connection, () => server.drop_line())
  assert_eq(states, [Connecting, Connected, Reconnecting])
}

///|
async test "a refused session ends the loop" {
  let server = test_server(runs=true)
  let checks = Ref(0)
  let connection = Connection::over(
    body => server.open(body),
    () => {
      checks.val += 1
      if checks.val == 2 {
        Invalid
      } else {
        NoAnswer
      }
    },
    sleep=_ => @async.pause(),
  )
  let states = []
  @async.with_task_group(group => {
    let run = group.spawn(() => (connection.run)(state => states.push(state)))
    settle()
    // A loss with a good next try asks nothing.
    server.drop_line()
    settle()
    assert_eq(server.opened, 2)
    assert_eq(checks.val, 0)
    server.stop()
    run.wait()
  })
  (connection.stopped)()
  (connection.run)(state => states.push(state))
  assert_eq(checks.val, 2)
  assert_eq(states, [
    Connecting,
    Connected,
    Reconnecting,
    Connected,
    Reconnecting,
    Restarted,
    Restarted,
  ])
}

///|
async test "a session check that fails has no answer" {
  let server = test_server(runs=false)
  let connection = Connection::over(
    body => server.open(body),
    () => {
      server.start()
      raise ServerDown
    },
    sleep=_ => @async.pause(),
  )
  let states = states_of(connection, () => ())
  assert_eq(states, [Connecting, Reconnecting, Connected])
}

///|
async test "a stop ends the loop in each step" {
  // The step is a connection, a wait for a try, or a session check.
  let never : async () -> Unit = () => @async.sleep(3600000)
  let steps : Array[
    (TestServer, async () -> SessionCheck, async (Int32) -> Unit),
  ] = [
    (test_server(runs=true), () => Valid, _ => @async.pause()),
    (test_server(runs=false), () => Valid, delay => if delay > 0 { never() }),
    (
      test_server(runs=false),
      () => {
        never()
        Valid
      },
      _ => @async.pause(),
    ),
  ]
  for step in steps {
    let (server, session, sleep) = step
    let connection = Connection::over(
      body => server.open(body),
      session,
      sleep~,
    )
    let states = []
    @async.with_task_group(group => {
      let run = group.spawn(() => (connection.run)(state => states.push(state)))
      settle()
      (connection.stopped)()
      assert_eq(states.last(), Some(Stopped))
      run.wait()
    })
    let opened = server.opened
    settle()
    assert_eq(server.opened, opened)
    assert_eq(states.last(), Some(Stopped))
  }
}

///|
async test "a stop before the loop starts gives no try" {
  let server = test_server(runs=true)
  let connection = Connection::over(body => server.open(body), () => Valid)
  (connection.stopped)()
  let states = []
  (connection.run)(state => states.push(state))
  assert_eq(states, [Stopped])
  assert_eq(server.opened, 0)
}

///|
/// Runs `f` as an event of the page does: with no task of the async runtime.
extern "js" fn page_event(f : () -> Unit) -> Unit =
  #| (f) => { setTimeout(f, 0) }

///|
async test "a call from an event of the page starts in that event" {
  let server = test_server(runs=true)
  let connection = Connection::over(body => server.open(body), () => Valid)
  let replies_in_event = Ref(None)
  let states = states_of(connection, () => {
    page_event(() => {
      let replies = Ref(0)
      ignore(
        connection.client.invoke_with_callbacks(
          echo,
          "hello",
          _ => replies.val += 1,
          _ => (),
        ),
      )
      // Other tests also wake the runtime, so a later look proves nothing.
      replies_in_event.val = Some(replies.val)
    })
    @async.sleep(50)
  })
  assert_eq(states, [Connecting, Connected])
  assert_eq(replies_in_event.val, Some(1))
}

///|
test "the status of the session request" {
  assert_eq([204, 403, 200, 401, 404, 500].map(SessionCheck::of_status), [
    Valid,
    Invalid,
    NoAnswer,
    NoAnswer,
    NoAnswer,
    NoAnswer,
  ])
}

///|
async test "a text that is not the URL of a hub fails before the first try" {
  let connection = Connection::to_hub("/hub", () => Valid)
  let states = []
  let failed = try {
    (connection.run)(state => states.push(state))
    false
  } catch {
    _ => true
  }
  assert_true(failed)
  assert_eq(states, [])
}
