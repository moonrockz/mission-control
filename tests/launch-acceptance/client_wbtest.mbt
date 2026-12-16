// Requests as a browser, a view or another program sends them. The scenarios set the
// `Host`, the `Origin` and the cookie, so this is plain HTTP over a socket.

///|
/// A reply of the server.
priv struct Answer {
  status : Int32
  /// The value of `Set-Cookie`.
  cookie : String
  body : String
}

///|
/// Sends a request, such as `GET /app.js`, and gives its reply.
async fn send(
  port : Int32,
  line : String,
  headers : ArrayView[(String, String)],
) -> Answer {
  @async.with_timeout(wait_limit, () => {
    let tcp = @socket.Tcp::connect(@socket.Addr::parse("127.0.0.1:\{port}"))
    defer tcp.close()
    let text = StringBuilder()
    text.write_string("\{line} HTTP/1.1\r\n")
    if !headers.iter().any(header => header.0 == "Host") {
      text.write_string("Host: 127.0.0.1:\{port}\r\n")
    }
    for header in headers {
      text.write_string("\{header.0}: \{header.1}\r\n")
    }
    text.write_string("\r\n")
    tcp.write(text.to_string())
    guard tcp.read_until("\r\n\r\n") is Some(head) else { fail("no reply") }
    let lines = lines(head)
    let value = fn(name : String) {
      for line in lines[1:] {
        if line.split_once(": ") is Some((found, value)) &&
          found.to_owned().to_lower() == name {
          return value.to_owned()
        }
      }
      ""
    }
    let length = match value("content-length") {
      "" => 0
      text => @string.parse_int(text)
    }
    {
      status: @string.parse_int(lines[0][9:12]),
      cookie: value("set-cookie"),
      body: @utf8.decode(tcp.read_exactly(length)),
    }
  })
}

///|
/// What a browser has after it opened a link.
priv struct Session {
  port : Int32
  /// `name=value`, as a browser sends it.
  cookie : String
  /// The view key.
  key : String
  /// The address to which the page of the link goes, such as `/#/projects/1`.
  target : String
}

///|
/// The text between two texts.
fn between(text : String, before : String, after : String) -> String raise {
  guard text.split_once(before) is Some((_, rest)) &&
    rest.split_once(after) is Some((found, _)) else {
    fail("no \{before} in the page")
  }
  found.to_owned()
}

///|
/// Opens a link as a browser does.
async fn Link::open(self : Link) -> Session {
  let answer = send(self.port, "GET \{self.target}", [])
  guard answer.status == 200 else {
    fail("the link gives the status \{answer.status}")
  }
  guard answer.cookie.split_once(";") is Some((cookie, _)) else {
    fail("no cookie")
  }
  {
    port: self.port,
    cookie: cookie.to_owned(),
    key: between(answer.body, "setItem(\"mission-control-view-key\", \"", "\""),
    target: between(answer.body, "location.replace(\"", "\""),
  }
}

///|
fn cookie_header(cookie : String) -> (String, String) {
  ("Cookie", cookie)
}

///|
fn key_header(key : String) -> (String, String) {
  ("Authorization", "Bearer \{key}")
}

///|
/// The cookies of all sessions of a browser. A browser sends them to each port of the
/// machine.
fn cookies(browser : Map[String, Session]) -> String {
  browser.values().map(session => session.cookie).collect().join("; ")
}

///|
/// The end of each message of the hub.
let record_end : String = "\u{1E}"

///|
/// A view that is connected to the hub, and what it knows.
priv struct View {
  ws : @websocket.Conn
  send_lock : @async.Mutex
  mut closed : Bool
  /// The last list that the server gave.
  mut projects : Array[@app.Project]?
  /// The number of the events that tell a view to open a project.
  mut shown : Int32
  mut next_id : Int32
  /// The result or the error of each call that has a reply, by the identifier of the call.
  replies : Map[String, Result[Json, String]]
  /// The messages that the view got and did not parse yet, while it holds them. The tests
  /// share one event loop, so a parse of some megabytes delays what another view measures.
  mut held : Array[String]?
}

///|
/// Connects to the hub as the UI does, and asks for the projects. The view is connected
/// until the end of the scenario.
async fn Place::connect_view(self : Place, session : Session) -> View {
  let answer = send(session.port, "POST /hub/negotiate?negotiateVersion=1", [
    cookie_header(session.cookie),
    key_header(session.key),
  ])
  guard answer.status == 200 &&
    @json.parse(answer.body) is { "connectionToken": String(id), .. } else {
    fail("the hub gives the status \{answer.status}")
  }
  let ws = @websocket.Conn::connect(
    "ws://127.0.0.1:\{session.port}/hub?id=\{id}&access_token=\{session.key}",
    headers={ "Cookie": session.cookie },
  )
  let view = {
    ws,
    send_lock: @async.Mutex(),
    closed: false,
    projects: None,
    shown: 0,
    next_id: 1,
    replies: Map([]),
    held: None,
  }
  self.group.spawn_bg(no_wait=true, allow_failure=true, () => {
    defer {
      view.closed = true
      ws.close()
    }
    for ;; {
      for text in ws.recv().read_all().text().split(record_end) {
        if text.is_empty() {
          continue
        }
        match view.held {
          Some(held) => held.push(text.to_owned())
          None => view.read(@json.parse(text))
        }
      }
    }
  })
  ws.send_text("{\"protocol\":\"json\",\"version\":1}\{record_end}")
  view.call(@app.list_projects.name(), {})
  wait_until("the projects of the view", () => view.projects is Some(_))
  view
}

///|
/// Reads a message of the hub.
fn View::read(self : View, message : Json) -> Unit raise {
  match message {
    {
      "type": Number(1, ..),
      "target": String(name),
      "arguments": [payload],
      ..
    } =>
      if name == @app.wire_name(@app.projects_changed.name()) {
        self.projects = Some(@json.from_json(payload))
      } else if name == @app.wire_name(@app.project_shown.name()) {
        self.shown += 1
      }
    // The reply to `list_projects`, which is the first call.
    {
      "type": Number(3, ..),
      "invocationId": String("1"),
      "result": projects,
      ..
    } => self.projects = Some(@json.from_json(projects))
    {
      "type": Number(3, ..),
      "invocationId": String(id),
      "error": String(error),
      ..
    } => self.replies[id] = Err(error)
    { "type": Number(3, ..), "invocationId": String(id), "result": result, .. } =>
      self.replies[id] = Ok(result)
    _ => ()
  }
}

///|
/// Sends a call, returns its invocation identifier, and does not wait for its reply.
async fn View::send_call(self : View, name : String, request : Json) -> String {
  self.send_lock.acquire()
  defer self.send_lock.release()
  let id = self.next_id.to_string()
  self.next_id += 1
  let message : Json = {
    "type": 1,
    "invocationId": id,
    "target": @app.wire_name(name),
    "arguments": [request],
  }
  self.ws.send_text(message.stringify() + record_end)
  id
}

///|
/// Sends calls, waits up to `limit_ms` until each one has its reply, and then runs
/// `answered`. The view parses the replies after `answered` ends, and they must be results.
async fn View::load_within(
  self : View,
  names : ArrayView[String],
  request : Json,
  limit_ms : Int32,
  answered : async () -> Unit,
) -> Unit {
  let held = []
  self.held = Some(held)
  let ids = []
  for name in names {
    ids.push(self.send_call(name, request))
  }
  let end = @async.now() + limit_ms.to_int64()
  // Only a reply has an invocation identifier. An event has none.
  while held.iter().filter(text => text.contains("\"invocationId\"")).count() <
        ids.length() {
    guard !self.closed else { fail("the view disconnected before the replies") }
    guard @async.now() < end else {
      fail("the replies to \{names.join(", ")}: not in \{limit_ms} ms")
    }
    @async.sleep(20)
  }
  answered()
  self.held = None
  for text in held {
    self.read(@json.parse(text))
  }
  for i, id in ids {
    if self.replies.get(id) is Some(Err(error)) {
      fail("the server refused \{names[i]}: \{error}")
    }
    @expect.expect(self.replies.contains(id), label=names[i]).to_equal(true)
  }
}

///|
/// Sends a call, and does not wait for its reply.
async fn View::call(self : View, name : String, request : Json) -> Unit {
  ignore(self.send_call(name, request))
}

///|
/// Sends a call, waits up to `limit_ms` for its reply, and gives the result.
async fn View::ask_within(
  self : View,
  name : String,
  request : Json,
  limit_ms : Int32,
) -> Json {
  let id = self.send_call(name, request)
  let end = @async.now() + limit_ms.to_int64()
  while !self.replies.contains(id) {
    if self.closed {
      fail("the view disconnected before the reply to \{name}")
    }
    guard @async.now() < end else {
      fail("the reply to \{name}: not in \{limit_ms} ms")
    }
    @async.sleep(20)
  }
  match self.replies[id] {
    Ok(result) => result
    Err(error) => fail("the server refused \{name}: \{error}")
  }
}

///|
/// Sends a call, waits for its reply, and gives the result.
async fn View::ask(self : View, name : String, request : Json) -> Json {
  self.ask_within(name, request, wait_limit)
}

///|
/// Waits until the list of the view has a project.
async fn View::wait_for(
  self : View,
  path : String,
  state : @app.FolderState,
) -> Unit {
  wait_until("the view lists \{path}", () => {
    self.projects is Some(projects) &&
    projects.any(project => project.path == path && project.folder == state)
  })
}
