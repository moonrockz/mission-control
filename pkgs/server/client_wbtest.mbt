// A small client for the tests: plain HTTP requests over a socket, so a test can
// give each header, and a view of the hub. The client of `moonrockz/signalr` does
// not build on wasm.

///|
/// A reply of the server.
priv struct Answer {
  status : Int32
  headers : Map[String, String]
  body : String
}

///|
/// A header of the reply. The name is in lower case.
fn Answer::header(self : Answer, name : String) -> String {
  self.headers.get_or_default(name, "")
}

///|
/// The body as JSON.
fn Answer::json(self : Answer) -> Json raise {
  @json.parse(self.body)
}

///|
/// The text of an error reply.
fn Answer::error(self : Answer) -> String raise {
  guard self.json() is { "error": String(text), .. } else {
    fail("no error: \{self.body}")
  }
  text
}

///|
async fn connect_to(port : @core.Port) -> @socket.Tcp {
  @socket.Tcp::connect(@socket.Addr::parse("127.0.0.1:\{port.to_int()}"))
}

///|
/// Reads the next reply of a connection.
async fn read_answer(tcp : @socket.Tcp) -> Answer {
  guard tcp.read_until("\r\n\r\n") is Some(head) else { fail("no reply") }
  let lines = head.split("\r\n").map(line => line.to_owned()).collect()
  let headers : Map[String, String] = Map([])
  for line in lines[1:] {
    if line.split_once(": ") is Some((name, value)) {
      headers[name.to_owned().to_lower()] = value.to_owned()
    }
  }
  let length = @string.parse_int(headers.get_or_default("content-length", "0"))
  let body = @utf8.decode(tcp.read_exactly(length))
  let status = @string.parse_int(lines[0][9:12])
  { status, headers, body, }
}

///|
/// The text of a request. It has the `Host` of the server, if `headers` has none.
fn request_text(
  port : @core.Port,
  line : String,
  headers : ArrayView[(String, String)],
) -> String {
  let text = StringBuilder()
  text.write_string("\{line} HTTP/1.1\r\n")
  if !headers.iter().any(header => header.0 == "Host") {
    text.write_string("Host: 127.0.0.1:\{port.to_int()}\r\n")
  }
  for header in headers {
    text.write_string("\{header.0}: \{header.1}\r\n")
  }
  text.write_string("\r\n")
  text.to_string()
}

///|
/// Sends a request, such as `GET /app.js`, and gives its reply.
async fn send(
  port : @core.Port,
  line : String,
  headers~ : ArrayView[(String, String)] = [],
) -> Answer {
  let tcp = connect_to(port)
  defer tcp.close()
  tcp.write(request_text(port, line, headers))
  read_answer(tcp)
}

///|
/// The header of a control request.
fn secret_of(running : RunningServer) -> (String, String) {
  ("X-Mission-Control-Secret", running.secret.to_text())
}

///|
/// Sends a control request with the secret of the server.
async fn control(running : RunningServer, line : String) -> Answer {
  send(running.port, line, headers=[secret_of(running)])
}

///|
/// Does a command with a control request, and gives its reply.
async fn control_call(
  running : RunningServer,
  command : String,
  request : Json,
) -> Answer {
  let request = @percent.encode(request.stringify())
  control(running, "POST /control/call?command=\{command}&request=\{request}")
}

///|
/// Asks for a link, and gives its address without the origin of the server.
async fn link_of(running : RunningServer, query : String) -> String {
  let answer = control(running, "POST /control/link?\{query}")
  guard answer.json() is { "url": String(url), .. } else {
    fail("no link: \{answer.status} \{answer.body}")
  }
  guard url.strip_prefix(running.address()) is Some(target) else {
    fail("another address: \{url}")
  }
  target.to_owned()
}

///|
/// The text between two texts.
fn between(text : String, before : String, after : String) -> String raise {
  guard text.split_once(before) is Some((_, rest)) &&
    rest.split_once(after) is Some((found, _)) else {
    fail("no \{before} in \{text}")
  }
  found.to_owned()
}

///|
/// What a view has after it opened a link.
priv struct Session {
  port : @core.Port
  /// `name=value`, as a browser sends it.
  cookie : String
  key : String
}

///|
/// The session that the page of a link gives.
fn session_of(port : @core.Port, answer : Answer) -> Session raise {
  assert_eq(answer.status, 200, msg=answer.body)
  guard answer.header("set-cookie").split_once(";") is Some((cookie, _)) else {
    fail("no cookie")
  }
  let key = between(
    answer.body,
    "setItem(\"mission-control-view-key\", \"",
    "\"",
  )
  { port, cookie: cookie.to_owned(), key, }
}

///|
/// Opens a link as a browser does.
async fn open_link(port : @core.Port, target : String) -> Session {
  session_of(port, send(port, "GET \{target}"))
}

///|
/// A new session of a browser or a window.
async fn open_session(
  running : RunningServer,
  query~ : String = "surface=browser",
) -> Session {
  open_link(running.port, link_of(running, query))
}

///|
fn Session::cookie_header(self : Session) -> (String, String) {
  ("Cookie", self.cookie)
}

///|
fn bearer(key : String) -> (String, String) {
  ("Authorization", "Bearer \{key}")
}

///|
/// Sends a request with the cookie only.
async fn Session::page(self : Session, line : String) -> Answer {
  send(self.port, line, headers=[self.cookie_header()])
}

///|
/// The end of each message of the hub.
let record_end : String = "\u{1E}"

///|
/// A view that is connected to the hub.
priv struct View {
  ws : @websocket.Conn
  /// The messages that came and that no test read.
  messages : @aqueue.Queue[Json]
  mut next_id : Int32
}

///|
/// Connects to the hub as the UI does in a browser, and runs a test with the view.
async fn Session::with_view(self : Session, run : async (View) -> Unit) -> Unit {
  let negotiated = send(self.port, "POST /hub/negotiate?negotiateVersion=1", headers=[
    self.cookie_header(),
    bearer(self.key),
  ])
  assert_eq(negotiated.status, 200)
  guard negotiated.json() is { "connectionToken": String(id), .. } else {
    fail("no token: \{negotiated.body}")
  }
  let ws = @websocket.Conn::connect(
    "ws://127.0.0.1:\{self.port.to_int()}/hub?id=\{id}&access_token=\{self.key}",
    headers={ "Cookie": self.cookie },
  )
  defer ws.close()
  let view = { ws, messages: @aqueue.Queue(kind=Unbounded), next_id: 1, }
  @async.with_task_group(group => {
    group.spawn_bg(no_wait=true, allow_failure=true, () => {
      defer view.messages.close()
      for ;; {
        for text in ws.recv().read_all().text().split(record_end) {
          if !text.is_empty() {
            ignore(view.messages.try_put(@json.parse(text)))
          }
        }
      }
    })
    ws.send_text("{\"protocol\":\"json\",\"version\":1}\{record_end}")
    assert_eq(view.next(), Json::empty_object())
    run(view)
    group.return_immediately(())
  })
}

///|
/// The next message that is not a ping. Raises at the end of the connection.
async fn View::next(self : View) -> Json {
  for ;; {
    let message = self.messages.get()
    guard message is { "type": Number(6, ..), .. } else { return message }
  }
}

///|
/// The next message that is not a ping and not a background `diagnostic_recorded`
/// telemetry push. Raises at the end of the connection.
async fn View::next_non_diagnostic(self : View) -> Json {
  let diag_target = @app.wire_name(@app.diagnostic_recorded.name())
  for ;; {
    let message = self.next()
    match message {
      { "type": Number(1, ..), "target": String(name), .. } if name ==
        diag_target => continue
      _ => return message
    }
  }
}

///|
/// Waits for the next live `app:diagnostic_recorded` push payload on this view.
async fn View::next_diagnostic(self : View) -> @app.DiagnosticEntry {
  let diag_target = @app.wire_name(@app.diagnostic_recorded.name())
  for ;; {
    match self.next() {
      {
        "type": Number(1, ..),
        "target": String(name),
        "arguments": [payload],
        ..
      } if name == diag_target => return @json.from_json(payload)
      _ => continue
    }
  }
}

///|
/// The next domain event: its name and its payload.
async fn View::event(self : View) -> (String, Json) {
  match self.next_non_diagnostic() {
    {
      "type": Number(1, ..),
      "target": String(name),
      "arguments": [payload],
      ..
    } => (name, payload)
    message => fail("not an event: \{message.stringify()}")
  }
}

///|
/// Sends a call, and does not wait for its reply. Gives the ID of the call.
async fn View::start(self : View, name : String, request : Json) -> String {
  let id = self.next_id.to_string()
  self.next_id += 1
  let message : Json = {
    "type": 1,
    "invocationId": id,
    "target": name,
    "arguments": [request],
  }
  self.ws.send_text(message.stringify() + record_end)
  id
}

///|
/// The reply to the only open call: its result or its error text.
async fn View::reply(self : View, id : String) -> Result[Json, String] {
  match self.next_non_diagnostic() {
    { "type": Number(3, ..), "invocationId": String(found), .. } as message if found ==
      id =>
      match message {
        { "error": String(text), .. } => Err(text)
        { "result": result, .. } => Ok(result)
        _ => fail("no result: \{message.stringify()}")
      }
    message => fail("not the reply: \{message.stringify()}")
  }
}

///|
/// Calls a command that sends no event.
async fn View::call(
  self : View,
  name : String,
  request : Json,
) -> Result[Json, String] {
  self.reply(self.start(name, request))
}
