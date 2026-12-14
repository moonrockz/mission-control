///|
/// A server in memory, and the time and the log of its page. It can start and stop,
/// as the real one does.
priv struct TestServer {
  mut runs : Bool
  mut line : TestLine?
  /// The number of connections that opened.
  mut opened : Int32
  /// The time in milliseconds. It moves only when a connection ends.
  mut now : Int64
  /// The time before each try.
  delays : Array[Int32]
  log : Array[String]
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
/// Ends the connection. The server continues. The connection was open for `after`
/// milliseconds, and without a value it was a long one.
fn TestServer::drop_line(self : TestServer, after~ : Int64 = 5000) -> Unit {
  if self.line is Some(line) {
    self.now += after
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
  { runs, line: None, opened: 0, now: 0, delays: [], log: [], }
}

///|
/// Waits longer than each test.
async fn never() -> Unit {
  @async.sleep(3600000)
}

///|
/// Writes down the time before a try, and does not wait for it. The limit of a try
/// does not come.
async fn TestServer::sleep(self : TestServer, delay : Int32) -> Unit {
  if delay == open_limit {
    never()
  }
  self.delays.push(delay)
  @async.pause()
}

///|
/// A connection to this server, with the time of the test.
fn TestServer::connection(
  self : TestServer,
  session~ : async () -> SessionCheck = () => Valid,
  sleep~ : async (Int32) -> Unit = delay => self.sleep(delay),
  open~ : async (async (Line) -> Unit) -> Unit = body => self.open(body),
) -> Connection {
  Connection::over(open, session, sleep~, now=() => self.now, log=text => {
    self.log.push(text)
  })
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
/// Gives other tasks time to run. No test waits for a delay of the connection.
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
test "a connection is long when it was open for 5 seconds" {
  let is_long = (time : Int64) => OpenTime::of_milliseconds(time) is Long
  // A clock that the user sets back gives a time below 0.
  assert_eq([-1L, 0, 4999, 5000, 3600000].map(is_long), [
    false, false, false, true, true,
  ])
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
    (Opened, [Connected, Connected, Connected, Restarted, Stopped], 3),
    (
      Lost(Short),
      [Reconnecting, Reconnecting, Reconnecting, Restarted, Stopped],
      3,
    ),
    (
      Lost(Long),
      [Reconnecting, Reconnecting, Reconnecting, Restarted, Stopped],
      0,
    ),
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
  let connection = server.connection()
  let failure = failure_now(connection, echo)
  assert_true(failure.val is Some(TransportFailure(_)))
}

///|
async test "a call gets the reply of the server" {
  let server = test_server(runs=true)
  let connection = server.connection()
  let states = states_of(connection, () => {
    assert_eq(connection.client.invoke(echo, "hello"), "hello")
  })
  assert_eq(states, [Connecting, Connected])
}

///|
async test "a call works when the UI learns that it is connected" {
  let server = test_server(runs=true)
  let connection = server.connection()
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
  let connection = server.connection()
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
  let connection = server.connection()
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
  let connection = server.connection()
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
  let connection = server.connection()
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
async test "the loop waits longer after each failed try, and starts again at 0 after a long connection" {
  let server = test_server(runs=false)
  let connection = server.connection(session=() => NoAnswer, sleep=delay => {
    server.sleep(delay)
    // The server starts before the sixth try, and again before the ninth.
    if server.delays.length() is (6 | 9) {
      server.start()
    }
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
  assert_eq(server.delays, [0, 1000, 2000, 5000, 5000, 5000, 0, 1000, 2000])
}

///|
async test "a server that drops each connection gets a try after 1, 2 and 5 seconds, and then each 5 seconds" {
  let server = test_server(runs=true)
  let checks = Ref(0)
  let connection = server.connection(
    session=() => {
      checks.val += 1
      Valid
    },
    open=body => {
      server.open(line => {
        server.drop_line(after=0)
        body(line)
      })
    },
    sleep=delay => {
      if server.opened == 5 && delay != open_limit {
        never()
      }
      server.sleep(delay)
    },
  )
  let states = states_of(connection, () => settle())
  assert_eq(server.delays, [0, 1000, 2000, 5000, 5000])
  // As after a failed try, the UI asks for the session.
  assert_eq(checks.val, 5)
  assert_eq(states.length(), 11)
}

///|
async test "a connection of 5 seconds gives a try at once, and a shorter one does not" {
  for row in [(4999L, 1000, 1), (5000L, 0, 0)] {
    let (after, delay, checks_after) = row
    let server = test_server(runs=true)
    let checks = Ref(0)
    let connection = server.connection(session=() => {
      checks.val += 1
      Valid
    })
    let states = states_of(connection, () => server.drop_line(after~))
    assert_eq(states, [Connecting, Connected, Reconnecting, Connected])
    assert_eq(server.delays, [0, delay])
    assert_eq(checks.val, checks_after)
  }
}

///|
async test "the delays continue after a short connection, and not after a long one" {
  let server = test_server(runs=false)
  let connection = server.connection(sleep=delay => {
    server.sleep(delay)
    if server.delays.length() == 3 {
      server.start()
    }
  })
  ignore(
    states_of(connection, () => {
      server.drop_line(after=4999)
      settle()
      server.drop_line()
      settle()
      server.drop_line(after=0)
    }),
  )
  assert_eq(server.delays, [0, 1000, 2000, 5000, 0, 1000])
}

///|
async test "a server that started again ends the loop also after a short connection" {
  let server = test_server(runs=true)
  let connection = server.connection(session=() => Invalid)
  let states = states_of(connection, () => server.drop_line(after=4999))
  assert_eq(states, [Connecting, Connected, Reconnecting, Restarted])
  assert_eq(server.opened, 1)
}

///|
async test "a try that gets no answer ends after 10 seconds" {
  let server = test_server(runs=true)
  let limits = []
  let connection = server.connection(
    open=body => {
      if limits.length() < 2 {
        never()
      }
      server.open(body)
    },
    sleep=delay => {
      // The third try opens a connection, and its limit does not come.
      if delay == 10000 && limits.length() < 2 {
        limits.push(delay)
      } else {
        server.sleep(delay)
      }
    },
  )
  let states = states_of(connection, () => ())
  assert_eq(limits, [10000, 10000])
  assert_eq(server.delays, [0, 1000, 2000])
  assert_eq(states, [Connecting, Reconnecting, Connected])
  assert_eq(server.log, [
    "No connection to Mission Control: the server did not answer in 10 seconds",
    "No connection to Mission Control: the server did not answer in 10 seconds",
  ])
}

///|
async test "the limit of a try does not end an open connection" {
  let server = test_server(runs=true)
  let limit = @async.Cond()
  let connection = server.connection(sleep=delay => {
    if delay == open_limit {
      limit.wait()
    } else {
      server.sleep(delay)
    }
  })
  let states = states_of(connection, () => {
    limit.broadcast()
    settle()
    assert_eq(connection.client.invoke(echo, "hello"), "hello")
  })
  assert_eq(states, [Connecting, Connected])
}

///|
async test "a connection that opens after the limit of its try is not used" {
  let limit = @async.Cond()
  let server = test_server(runs=true)
  let connection = server.connection(
    session=() => Invalid,
    open=body => {
      // The hub client can open in the same turn in which the limit comes. Then
      // nothing stops the function before it gives the connection.
      @async.protect_from_cancel(() => {
        settle()
        limit.broadcast()
        settle()
        server.open(line => {
          server.drop_line()
          body(line)
        })
      })
    },
    sleep=delay => if delay == open_limit { limit.wait() },
  )
  let states = []
  (connection.run)(state => states.push(state))
  assert_eq(states, [Connecting, Restarted])
  assert_eq(server.log, [
    "No connection to Mission Control: the server did not answer in 10 seconds",
  ])
}

///|
/// Runs `f` with the clock of the machine one hour ahead. `f` does not wait.
extern "js" fn with_clock_ahead(f : () -> Int64) -> Int64 =
  #| (f) => {
  #|   const now = Date.now;
  #|   Date.now = () => now() + 3600000;
  #|   try { return f(); } finally { Date.now = now; }
  #| }

///|
test "the time of a connection does not come from the clock of the machine" {
  let before = page_time()
  let after = with_clock_ahead(page_time)
  assert_true(after >= before)
  assert_true(after - before < 60000)
}

///|
async test "the cause of a failed try goes to the log" {
  let server = test_server(runs=false)
  let connection = server.connection(session=() => Invalid)
  ignore(states_of(connection, () => ()))
  assert_eq(server.log.length(), 1)
  assert_true(server.log[0].contains("ServerDown"))
}

///|
async test "the UI learns of a loss before the old connection is closed" {
  let server = test_server(runs=true)
  let connection = server.connection(open=body => {
    server.open(body)
    // The hub client can need a second to close its WebSocket.
    never()
  })
  let states = states_of(connection, () => server.drop_line())
  assert_eq(states, [Connecting, Connected, Reconnecting])
}

///|
async test "a refused session ends the loop" {
  let server = test_server(runs=true)
  let checks = Ref(0)
  let connection = server.connection(session=() => {
    checks.val += 1
    if checks.val == 2 {
      Invalid
    } else {
      NoAnswer
    }
  })
  let states = []
  @async.with_task_group(group => {
    let run = group.spawn(() => (connection.run)(state => states.push(state)))
    settle()
    // A loss of a long connection with a good next try asks nothing.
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
  let connection = server.connection(session=() => {
    server.start()
    raise ServerDown
  })
  let states = states_of(connection, () => ())
  assert_eq(states, [Connecting, Reconnecting, Connected])
}

///|
async test "a stop ends the loop in each step" {
  // The step is a connection, a wait for a try, or a session check.

  let steps : Array[
    (TestServer, async () -> SessionCheck, async (Int32) -> Unit),
  ] = [
    (test_server(runs=true), () => Valid, delay => if delay > 0 { never() }),
    (test_server(runs=false), () => Valid, delay => if delay > 0 { never() }),
    (
      test_server(runs=false),
      () => {
        never()
        Valid
      },
      delay => if delay > 0 { never() },
    ),
  ]
  for step in steps {
    let (server, session, sleep) = step
    let connection = server.connection(session~, sleep~)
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
async test "discarding a page as its hub closes starts no session check and reports no server stop" {
  let server = test_server(runs=true)
  let checks = Ref(0)
  let connection = server.connection(session=() => {
    checks.val += 1
    Invalid
  })
  let states = states_of(connection, () => {
    server.drop_line(after=0)
    (connection.dispose)()
  })
  assert_eq(
    (states, checks.val, server.opened),
    ([Connecting, Connected], 0, 1),
  )
}

///|
async test "a stop before the loop starts gives no try" {
  let server = test_server(runs=true)
  let connection = server.connection()
  (connection.stopped)()
  let states = []
  (connection.run)(state => states.push(state))
  assert_eq(states, [Stopped])
  assert_eq(server.opened, 0)
}

///|
/// Runs `f` as an event of the page does: with no task of the async runtime. The
/// promise ends after the event.
extern "js" fn page_event(f : () -> Unit) -> @js_async.Promise[Unit] =
  #| (f) => new Promise((done) => setTimeout(() => { f(); done(); }, 0))

///|
async test "a call from an event of the page starts in that event" {
  let server = test_server(runs=true)
  let connection = server.connection()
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
    }).wait()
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
  let connection = Connection::to_hub("/hub", ViewKey("a"), () => Valid)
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

///|
async test "a listener that comes while a connection opens gets the events of that connection" {
  let server = test_server(runs=true)
  let got = []
  let connected = @async.Cond()
  @async.with_task_group(group => {
    let connection : Ref[Connection?] = Ref(None)
    let opened = server.connection(open=body => {
      // This task runs at the first wait after the line is given.
      group.spawn_bg(() => {
        ignore(
          connection.val.unwrap().client.subscribe(
            changed,
            text => got.push(text),
            error => got.push(error.message()),
          ),
        )
      })
      server.open(body)
    })
    connection.val = Some(opened)
    group.spawn_bg(no_wait=true, () => {
      (opened.run)(state => if state is Connected { connected.broadcast() })
    })
    // Not `settle`: its timers hide the time between the line and `Connected`.
    connected.wait()
    server.send("app:changed", "\"early\"")
  })
  assert_eq(got, ["early"])
}

///|
test "the rules of a view key" {
  let rule = (text : String) => {
    try {
      ignore(ViewKey(text))
      None
    } catch {
      error => Some(error)
    }
  }
  // The server makes a key from 32 bytes or more, as URL-safe base64.
  assert_eq(rule("Vq3_-AZaz09Vq3_-AZaz09Vq3_-AZaz09Vq3_-AZaz0"), None)
  assert_eq(rule("a"), None)
  assert_eq(rule("a".repeat(16384)), None)
  assert_eq(rule("a".repeat(16385)), Some(TooLong))
  assert_eq(rule(""), Some(Empty))
  for text in ["a b", "a=", "a+b", "a/b", "a\n", "\u{e9}"] {
    assert_eq(rule(text), Some(NotUrlSafe))
  }
  assert_false(@debug.to_string(ViewKey("topsecret")).contains("topsecret"))
}

///|
async test "a page with no key is refused from the start" {
  let connection = Connection::without_key()
  let states = []
  (connection.run)(state => states.push(state))
  assert_eq(states, [Restarted])
  assert_true(failure_now(connection, echo).val is Some(TransportFailure(_)))
}

///|
/// A hub of Node.js at a free port of `127.0.0.1`. Each request adds its method, its
/// path and its `Authorization` header to `seen`.
///
/// `/session` gives 204, `/refused` gives 403, and `/silent` gets no answer. A connection to `/hub` gets one
/// event with two values, one good event, and then a Close message whose error text
/// has the key of the request.
#external
priv type NodeHub

///|
extern "js" fn start_node_hub() -> @js_async.Promise[NodeHub] =
  #| () => {
  #|   const http = process.getBuiltinModule("node:http");
  #|   const crypto = process.getBuiltinModule("node:crypto");
  #|   const seen = [];
  #|   const sockets = new Set();
  #|   const see = (request) => {
  #|     const path = request.url.split("?")[0];
  #|     seen.push(`${request.method} ${path} ${request.headers.authorization}`);
  #|     return path;
  #|   };
  #|   const server = http.createServer((request, response) => {
  #|     const path = see(request);
  #|     if (path.startsWith("/silent")) return;
  #|     if (path === "/session") return response.writeHead(204).end();
  #|     if (path.startsWith("/refused")) return response.writeHead(403).end();
  #|     response.end(JSON.stringify({
  #|       negotiateVersion: 1,
  #|       connectionId: "c",
  #|       connectionToken: "t",
  #|       availableTransports: [
  #|         { transport: "WebSockets", transferFormats: ["Text"] },
  #|       ],
  #|     }));
  #|   });
  #|   server.on("connection", (socket) => sockets.add(socket));
  #|   server.on("upgrade", (request, socket) => {
  #|     see(request);
  #|     socket.on("error", () => {});
  #|     const accept = crypto.createHash("sha1")
  #|       .update(request.headers["sec-websocket-key"])
  #|       .update("258EAFA5-E914-47DA-95CA-C5AB0DC85B11")
  #|       .digest("base64");
  #|     socket.write("HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\n"
  #|       + `Connection: Upgrade\r\nSec-WebSocket-Accept: ${accept}\r\n\r\n`);
  #|     // One text frame of less than 126 bytes.
  #|     const send = (message) => {
  #|       const text = Buffer.from(JSON.stringify(message) + "\x1e");
  #|       socket.write(Buffer.concat([Buffer.from([0x81, text.length]), text]));
  #|     };
  #|     // The first message of the client is the handshake.
  #|     socket.once("data", () => {
  #|       send({});
  #|       send({ type: 1, target: "app:changed", arguments: ["a", "b"] });
  #|       send({ type: 1, target: "app:changed", arguments: ["good"] });
  #|       send({ type: 7, error: `Bye, ${request.headers.authorization}` });
  #|     });
  #|   });
  #|   const stop = () => {
  #|     server.close();
  #|     for (const socket of sockets) socket.destroy();
  #|   };
  #|   return new Promise((done) => server.listen(0, "127.0.0.1", () => {
  #|     done({ seen, stop, url: `http://127.0.0.1:${server.address().port}` });
  #|   }));
  #| }

///|
extern "js" fn NodeHub::url(self : NodeHub) -> String =
  #| (hub) => hub.url

///|
extern "js" fn NodeHub::seen(self : NodeHub) -> FixedArray[String] =
  #| (hub) => [...hub.seen]

///|
extern "js" fn NodeHub::stop(self : NodeHub) -> Unit =
  #| (hub) => hub.stop()

///|
/// Gives each warning of the console to `log`, until the function that it gives runs.
extern "js" fn read_console(log : (String) -> Unit) -> () -> Unit =
  #| (log) => {
  #|   const warn = console.warn;
  #|   console.warn = log;
  #|   return () => { console.warn = warn; };
  #| }

///|
async test "each request has the key, and the console gets each cause without it" {
  let hub = start_node_hub().wait()
  defer hub.stop()
  let key = ViewKey("topsecret")
  let console = []
  let stop_console = read_console(text => console.push(text))
  defer stop_console()
  let checks = []
  // The session of this connection is refused, so that the loop ends.
  let connection = Connection::to_hub("\{hub.url()}/hub", key, () => {
    checks.push(check_session("\{hub.url()}/session", key))
    Invalid
  })
  let got = []
  ignore(
    connection.client.subscribe(changed, text => got.push(text), error => {
      got.push(error.message())
    }),
  )
  let states = []
  (connection.run)(state => states.push(state))
  assert_eq(states, [Connecting, Connected, Reconnecting, Restarted])
  assert_eq(got, ["good"])
  assert_eq(checks, [Valid])
  assert_eq(Array::from_fixed_array(hub.seen()), [
    "POST /hub/negotiate Bearer topsecret", "GET /hub Bearer topsecret", "GET /session Bearer topsecret",
  ])
  assert_eq(console, [
    "Mission Control sent a wrong event app:changed: arguments: expected 1 items, found 2",
    "The connection to Mission Control ended: Bye, Bearer [REDACTED]",
  ])
}

///|
async test "a hub that refuses or does not answer gives the cause and does not hold the try" {
  let hub = start_node_hub().wait()
  defer hub.stop()
  let causes = [
    ("refused", "Negotiate failed: HTTP 403 Forbidden"),
    ("silent", "the server did not answer in 10 seconds"),
  ]
  for row in causes {
    let (path, cause) = row
    let server = test_server(runs=true)
    let requests = hub.seen().length()
    let connection = server.connection(
      session=() => Invalid,
      open=hub_at("\{hub.url()}/\{path}", ViewKey("a"), text => {
        server.log.push(text)
      }),
      sleep=delay => {
        if delay == open_limit {
          while path == "refused" || hub.seen().length() == requests {
            @async.pause()
          }
        }
      },
    )
    let states = []
    (connection.run)(state => states.push(state))
    assert_eq(states, [Connecting, Restarted])
    assert_eq(server.log, ["No connection to Mission Control: \{cause}"])
  }
}

///|
async test "diagnostic_recorded subscription decodes live SignalR HubValue payloads" {
  let server = test_server(runs=true)
  let connection = server.connection()
  let received : Array[@app.DiagnosticEntry] = []
  let failures : Array[String] = []
  ignore(
    connection.client.subscribe(
      @app.diagnostic_recorded,
      entry => received.push(entry),
      error => failures.push(failure_text(error)),
    ),
  )
  let expected : @app.DiagnosticEntry = {
    id: @app.DiagnosticId(7L),
    timestamp_ms: @app.UnixMillis(1_796_508_123_456L),
    source: RpcCommand,
    severity: Info,
    name: @app.DiagnosticName("list_workspace_intent"),
    summary: "ok",
    duration_ms: Some(@app.DiagnosticDuration(12)),
    ok: true,
  }
  // Round-trip through SignalR's HubValue JSON codec just like ConnectedView::send
  // and open_hub's connection.on handler do over the real WebSocket.
  let wire_payload = @signalr.HubValue::from_json(expected.to_json()).to_json_text()
  ignore(
    states_of(connection, () => {
      server.send(@app.wire_name(@app.diagnostic_recorded.name()), wire_payload)
    }),
  )
  assert_eq(failures, [])
  assert_eq(received, [expected])
}

///|
async test "start_server_call dispatches read_rule_plan replies, decode failures, and refusals" {
  let ws_ref : @app.WorkspaceRef = {
    project: @app.ProjectId("urn:mc:proj:p-00000001"),
    workspace: @app.WorkspaceId("urn:mc:ws:w-00000001"),
  }
  let reply_payload = @app.WireRulePlanReply::TooLarge(
      limit_bytes=8388608L,
      size_bytes=9300000L,
      policies=40,
      rules=40,
    )
    .to_json()
    .stringify()
  let mode = Ref(0)
  let server = test_server(runs=true)
  let connection = server.connection(open=body => {
    body({
      call: (name, _request) => {
        if name.to_string() != "app:read_rule_plan" {
          raise NoSuchMethod(name.to_string())
        }
        match mode.val {
          0 => reply_payload
          1 => "{\"Plan\":{\"broken\":true}}"
          _ => raise ServerDown
        }
      },
      listen: (_, _) => (),
      lost: () => never(),
    })
  })
  let got : Array[@state.Msg] = []
  ignore(
    states_of(connection, () => {
      mode.val = 0
      start_server_call(ReadRulePlan(ws_ref, PolicyRoot, 3), connection, msg => {
        got.push(msg)
      })
      settle()
      mode.val = 1
      start_server_call(ReadRulePlan(ws_ref, PolicyRoot, 4), connection, msg => {
        got.push(msg)
      })
      settle()
      mode.val = 2
      start_server_call(ReadRulePlan(ws_ref, PolicyRoot, 5), connection, msg => {
        got.push(msg)
      })
      settle()
    }),
  )
  assert_eq(got.length(), 3)
  assert_true(
    got[0]
    is RulePlanRead(ws, PolicyRoot, 3, TooLarge(policies=40, rules=40, ..)) &&
    ws == ws_ref.workspace,
  )
  assert_true(
    got[1] is RulePlanDecodeFailed(ws, PolicyRoot, 4, _) &&
    ws == ws_ref.workspace,
  )
  assert_true(
    got[2] is RulePlanFailed(ws, PolicyRoot, 5, _) && ws == ws_ref.workspace,
  )
}

///|
async test "start_server_call delivers agent_session_event and reconciles dropped start_agent_session via client_request_id" {
  let seen_req_ids : Array[String] = []
  let drop_first = Ref(true)
  let server = test_server(runs=true)
  let connection = server.connection(open=body => {
    body({
      call: (name, request) => {
        if name.to_string() == "app:start_agent_session" {
          if request.contains("\"client_request_id\":\"mc-web-req-1\"") {
            seen_req_ids.push("mc-web-req-1")
          }
          if drop_first.val {
            drop_first.val = false
            // Simulate transport drop after server accepted request!
            raise ServerDown
          }
          @app.StartAgentSessionReply::{
            session_id: "sess-idempotent-1",
            turn_id: "turn-1",
            start_sequence: 1L,
          }
          .to_json()
          .stringify()
        } else {
          raise NoSuchMethod(name.to_string())
        }
      },
      listen: (_, _) => (),
      lost: () => never(),
    })
  })
  let got : Array[@state.Msg] = []
  let req : @app.StartAgentSessionRequest = {
    view_context: None,
    provider_id: Some("claude"),
    workspace_id: "urn:mc:ws:w-00000001",
    prompt: "Check EARS",
    mutation_policy: Some(ReadOnly),
    model: None,
    effort: None,
    client_request_id: Some("mc-web-req-1"),
    action: Some("general"),
    target: None,
  }
  ignore(
    states_of(connection, () => {
      start_server_call(StartAgentSession("mc-web-req-1", req), connection, msg => {
        got.push(msg)
      })
      settle()
      start_server_call(StartAgentSession("mc-web-req-1", req), connection, msg => {
        got.push(msg)
      })
      settle()
    }),
  )
  assert_eq(seen_req_ids, ["mc-web-req-1", "mc-web-req-1"])
  assert_eq(got.length(), 2)
  assert_true(got[0] is AgentStartFailed("mc-web-req-1", Transport(_)))
  assert_true(
    got[1] is AgentStartSucceeded("mc-web-req-1", reply) &&
    reply.session_id == "sess-idempotent-1",
  )
}

///|
#external
priv type FetchTrap

///|
/// Intercepts `globalThis.fetch` only for the exact `target_url`, holding the
/// pending promise open until its `AbortSignal` aborts, and recording each
/// matching request's `AbortSignal`.
extern "js" fn install_session_fetch_trap(target_url : String) -> FetchTrap =
  #| (targetUrl) => {
  #|   const original = globalThis.fetch;
  #|   const signals = [];
  #|   let count = 0;
  #|   let waitResolve = null;
  #|   const waitForFetch = new Promise((r) => { waitResolve = r; });
  #|   globalThis.fetch = (url, init) => {
  #|     if (String(url) === targetUrl) {
  #|       count += 1;
  #|       const signal = init?.signal ?? null;
  #|       signals.push(signal);
  #|       if (waitResolve) { waitResolve(); waitResolve = null; }
  #|       return new Promise((_resolve, reject) => {
  #|         if (signal?.aborted) {
  #|           reject(new DOMException("Aborted", "AbortError"));
  #|           return;
  #|         }
  #|         signal?.addEventListener("abort", () => {
  #|           reject(new DOMException("Aborted", "AbortError"));
  #|         }, { once: true });
  #|       });
  #|     }
  #|     return original(url, init);
  #|   };
  #|   return {
  #|     waitForFetch,
  #|     count: () => count,
  #|     firstAborted: () => Boolean(signals[0]?.aborted),
  #|     restore: () => { globalThis.fetch = original; },
  #|   };
  #| }

///|
extern "js" fn FetchTrap::wait_for_fetch(
  self : FetchTrap,
) -> @js_async.Promise[Unit] =
  #| (t) => t.waitForFetch

///|
extern "js" fn FetchTrap::count(self : FetchTrap) -> Int32 =
  #| (t) => t.count()

///|
extern "js" fn FetchTrap::first_aborted(self : FetchTrap) -> Bool =
  #| (t) => t.firstAborted()

///|
extern "js" fn FetchTrap::restore(self : FetchTrap) -> Unit =
  #| (t) => t.restore()

///|
async test "dispose synchronously aborts an in-flight session fetch before returning" {
  let hub = start_node_hub().wait()
  let closed_origin = hub.url()
  // Stop the test server immediately so Connection::to_origin fails /hub/negotiate
  // and immediately invokes its production check_session_with_signal("/session").
  hub.stop()
  let session_url = "\{closed_origin}/session"
  let trap = install_session_fetch_trap(session_url)
  defer trap.restore()
  let key = ViewKey("topsecret")
  let states : Array[ConnectionState] = []
  let aborted_at_reload_boundary = Ref(false)
  let connection = Connection::to_origin(closed_origin, key, log=_ => ())
  @async.with_task_group(group => {
    let run_task = group.spawn(no_wait=true, () => {
      (connection.run)(state => states.push(state))
    })
    @async.with_timeout(2_000, () => trap.wait_for_fetch().wait())
    // Simulate successful token redemption calling dispose() right before location.reload().
    (connection.dispose)()
    // Must be aborted SYNCHRONOUSLY before dispose() returns (before any microtask/reload).
    aborted_at_reload_boundary.val = trap.first_aborted()
    @async.with_timeout(2_000, () => run_task.wait())
  })
  @expect.expect_all(s => {
    s.expect(aborted_at_reload_boundary.val).to_equal(true)
    s.expect(trap.count()).to_equal(1)
    s.expect(states.contains(Stopped)).to_equal(false)
  })
}

///|
async test "check_session_with_signal classifies 204, 403, unreachable, and pre-aborted" {
  let hub = start_node_hub().wait()
  let key = ViewKey("checkkey")
  let live = @js_async.AbortController()
  let valid = check_session_with_signal(
    "\{hub.url()}/session",
    key,
    live.signal(),
  )
  let invalid = check_session_with_signal(
    "\{hub.url()}/refused",
    key,
    live.signal(),
  )
  let requests_before_aborted = hub.seen().length()
  let pre_aborted = @js_async.AbortController()
  pre_aborted.abort()
  let skipped = check_session_with_signal(
    "\{hub.url()}/session",
    key,
    pre_aborted.signal(),
  )
  let requests_after_aborted = hub.seen().length()
  let closed_url = "\{hub.url()}/session"
  hub.stop()
  let offline = check_session_with_signal(closed_url, key, live.signal())
  @expect.expect_all(s => {
    s.expect(valid).to_equal(Valid)
    s.expect(invalid).to_equal(Invalid)
    s.expect(skipped).to_equal(NoAnswer)
    s.expect(offline).to_equal(NoAnswer)
    s.expect(requests_after_aborted).to_equal(requests_before_aborted)
    s
    .expect(Array::from_fixed_array(hub.seen()))
    .to_equal(["GET /session Bearer checkkey", "GET /refused Bearer checkkey"])
  })
}
