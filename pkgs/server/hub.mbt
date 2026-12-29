// The HTTP server and the hub for the views. No other file of the server names
// SignalR (design CON-1): this file has the start and the stop of the HTTP server,
// and gives each request and each call to `Handlers`.

///|
/// The path of the hub.
let hub_path : String = "/hub"

///|
/// The number of calls of one view that run at the same time. With one, a folder
/// that does not answer stops the other calls of the view, and its stop too.
let calls_of_a_view : Int32 = 8

///|
/// What the rest of the server does with requests and calls.
priv struct Handlers {
  /// Whether a request comes to the address of the server, and not from another
  /// site. This is the first question for each request.
  is_same_site : (Request) -> Bool
  /// Whether a request for the hub has the login of a view.
  is_view : (Request) -> Bool
  /// The view with a view key, after `is_view` accepted the request.
  view_of : (String) -> ViewLogin?
  /// The event that only this new view gets: its name in the contract and its payload.
  greeting : (ViewLogin) -> (String, Json)?
  /// Whether a client still has a user.
  has_session : (@core.ClientId) -> Bool
  /// Answers a request for a path that is not of the hub.
  answer : async (Request) -> Reply
  /// Streams an authenticated agent session NDJSON response. Returns `Some(reply)`
  /// for immediate non-streaming error replies, or `None` after streaming.
  stream : async (Request, async () -> Unit, async (Bytes) -> Unit) -> Reply?
  /// Authenticates a `/api/tools/*` request before any request body bytes are read.
  authenticate_tool : (Request) -> @core.ToolCallerSurface?
  /// Handles an authenticated `/api/tools/*` JSON request with its bounded body.
  tool : async (Request, @core.ToolCallerSurface, Bytes) -> Reply
  /// Private requests authenticate before invoking the body reader.
  private_request : async (Request, async () -> Result[Bytes, Reply]) -> Reply
  /// Does a command of the client of a connection. The name is the name in the
  /// contract.
  call : async (String, @core.ClientId, String, Json) -> Json
}

///|
/// What the login of a view says about it.
priv struct ViewLogin {
  surface : @app.Surface
  client : @core.ClientId
}

///|
/// A view that is connected to the hub.
priv struct ConnectedView {
  surface : @app.Surface
  client : @core.ClientId
  /// Puts a message in the queue of the connection.
  post : (@signalr.MethodName, Array[@signalr.HubValue]) -> Unit
  close : () -> Unit
}

///|
/// The views that are connected to the hub.
priv struct Views {
  /// The keys are the connection IDs.
  connections : Map[String, ConnectedView]
}

///|
/// No views.
fn Views::Views() -> Views {
  { connections: Map([]), }
}

///|
/// The number of views.
fn Views::count(self : Views) -> Int32 {
  self.connections.length()
}

///|
/// Whether a view of this kind is connected.
fn Views::has(self : Views, surface : @app.Surface) -> Bool {
  self.connections.values().any(view => view.surface == surface)
}

///|
/// The number of connected views of this surface kind.
fn Views::count_of(self : Views, surface : @app.Surface) -> Int32 {
  let mut count = 0
  for view in self.connections.values() {
    if view.surface == surface {
      count += 1
    }
  }
  count
}

///|
/// Non-secret summary of all views currently connected to this server hub.
fn Views::clients(self : Views) -> ReadOnlyArray[@app.ConnectedClientEntry] {
  let out : Array[@app.ConnectedClientEntry] = []
  let entries = self.connections.iter().to_array()
  entries.sort_by((a, b) => a.0.lexical_compare(b.0))
  for idx = 0; idx < entries.length(); idx = idx + 1 {
    let (_, view) = entries[idx]
    let prefix = match view.surface {
      Desktop => "desktop"
      Browser => "browser"
    }
    out.push({ id: "\{prefix}-\{idx + 1}", surface: view.surface, })
  }
  ReadOnlyArray::from_array(out)
}

///|
/// Ends each connection of a client. A call that runs now gets no reply, and no
/// event reaches the client after this.
fn Views::leave(self : Views, client : @core.ClientId) -> Unit {
  // A copy, because the map loses entries here.
  for entry in self.connections.iter().to_array() {
    let (id, view) = entry
    if view.client == client {
      self.connections.remove(id)
      (view.close)()
    }
  }
}

///|
/// Sends an event of the contract to each view. `connected` refuses a view
/// without a session, and `leave` removes a view that signs out.
fn Views::publish(self : Views, name : String, payload : Json) -> Unit {
  // A copy, because a connection that ends leaves the map.
  for view in self.connections.values().collect() {
    view.send(name, payload)
  }
}

///|
/// Sends an event of the contract. It does not wait: a view that does not read its
/// events loses its connection, and the other views do not.
fn ConnectedView::send(
  self : ConnectedView,
  name : String,
  payload : Json,
) -> Unit {
  let (name, payload) = (
    @signalr.MethodName::parse(@app.wire_name(name)),
    @signalr.HubValue::from_json(payload),
  ) catch {
    // The names and the types of the contract are always correct.
    error => abort("the event \{name} is not correct: \{error}")
  }
  (self.post)(name, [payload])
}

///|
/// The claim of an identity that names the kind of the view.
let surface_claim : String = "surface"

///|
/// The identity that SignalR keeps with the connection of a view. It is the only
/// way to bring the client and the kind from the request to the connection.
fn ViewLogin::identity(self : ViewLogin) -> @signalr.Identity raise {
  @signalr.Identity::user(@signalr.UserId::parse(self.client.to_string()), claims=[
    (surface_claim, surface_name(self.surface)),
  ])
}

///|
/// The view of a new connection.
fn ConnectedView::ConnectedView(
  connection : @signalr_server.Connection,
) -> ConnectedView raise {
  let identity = connection.identity()
  guard identity.user_id() is Some(user) else {
    raise @signalr.AuthRejected("no client")
  }
  let is_window = identity.has_claim(surface_claim, surface_name(Desktop))
  {
    surface: if is_window {
      Desktop
    } else {
      Browser
    },
    client: @core.ClientId(user.to_string()),
    post: (name, values) => connection.send(name, values),
    close: () => connection.close(),
  }
}

///|
/// The reason why the server does not listen.
priv suberror BindFailure {
  /// Another program uses the port.
  InUse(@core.Port)
  /// A reason of the system, as text to show.
  NoBind(String)
}

///|
/// How long a view can be silent before the server ends its connection, in seconds. A
/// view sends a ping each 15 seconds, but a browser runs the timers of a hidden page
/// only about one time each minute. The time is more than 2 such minutes. The end of a
/// view closes its socket, so the server does not wait for this limit then.
let silent_view_seconds : Int32 = 150

///|
/// An HTTP server with a hub that listens on `127.0.0.1`.
///
/// A front-door loopback TCP listener handles chunked NDJSON streaming on
/// `/api/agents/sessions/<id>/stream` directly while transparently splicing all
/// other HTTP and SignalR WebSocket traffic to the internal SignalR server.
priv struct HubServer {
  frontend : @socket.TcpServer
  internal_addr : @socket.Addr
  server : @signalr_server.Server
  handlers : Ref[Handlers?]
  port : @core.Port
  frontend_stopping : Ref[Bool]
  frontend_running : Ref[Bool]
  frontend_closed : Ref[Bool]
  /// The reasons why the system gave no new connection.
  problems : @aqueue.Queue[String]
}

///|
/// Listens on a port, or on a free port. `handlers` gets the port. The server
/// handles requests when `run` runs.
///
/// A port with a program that accepts connections is in use, also when the system
/// permits the bind. Windows lets a program listen on `127.0.0.1:3090` while another
/// one listens on `0.0.0.0:3090` or `[::]:3090`. The server would then take the local
/// connections of the other program.
async fn HubServer::bind(
  port : @core.Port?,
  views~ : Views,
  commands~ : Array[String],
  handlers~ : (@core.Port) -> Handlers,
) -> HubServer {
  if port is Some(port) && accepts_connections(port) {
    raise InUse(port)
  }
  let problems = @aqueue.Queue(kind=DiscardOldest(8))
  let bound : Ref[Handlers?] = Ref(None)
  // No request comes before `run`, and then the handlers are there.
  let get_handlers = () => bound.val.unwrap()
  let endpoint = @signalr.EndpointPath::parse(hub_path)
  let paths = [hub_path, endpoint.negotiate()]
  let options = @signalr_server.ServerOptions::new(
    endpoint,
    parallel_calls=@signalr.CountLimit::of(calls_of_a_view),
    client_timeout=@signalr.TimeLimit::seconds(silent_view_seconds),
    admit=seen => {
      let handlers = get_handlers()
      let request = request_of(seen)
      if !(handlers.is_same_site)(request) {
        Deny("another site")
      } else if paths.contains(request.path) && !(handlers.is_view)(request) {
        Deny("no session")
      } else {
        Admit
      }
    },
    authenticate=credentials => {
      // `admit` accepted the same key before.
      guard credentials.token is Some(key) &&
        (get_handlers().view_of)(key.expose()) is Some(view) else {
        raise @signalr.AuthRejected("no session")
      }
      view.identity()
    },
    fallback=seen => {
      let reply = (get_handlers().answer)(request_of(seen))
      @signalr_server.HttpReply::new(
        reply.status.to_int(),
        headers=reply.headers,
        body=reply.body,
      )
    },
    on_event=event => {
      if event is AcceptFailed(reason) {
        ignore(problems.try_put(reason)) catch {
          // Nothing closes the queue.
          _ => ()
        }
      }
    },
  )
  let service = hub_service(
    views,
    commands,
    has_session=client => (get_handlers().has_session)(client),
    greeting=view => (get_handlers().greeting)(view),
    call=(id, client, name, request) => {
      (get_handlers().call)(id, client, name, request)
    },
  )
  let number = match port {
    Some(port) => port.to_int()
    None => 0
  }
  let public_addr = @socket.Addr::parse("127.0.0.1:\{number}")
  let frontend = @socket.TcpServer(public_addr, reuse_addr=true) catch {
    error =>
      match port {
        Some(port) if is_port_in_use(port) => raise InUse(port)
        _ => raise NoBind(reason_of(error))
      }
  }
  errdefer frontend.close()
  let internal_bind = @signalr_server.BindAddress::parse("127.0.0.1:0")
  let server = @signalr_server.Server::bind(internal_bind, options, service) catch {
    error => raise NoBind(error.message())
  }
  let internal_addr = @socket.Addr::parse(server.address())
  let public_port = @core.Port::Port(frontend.addr.port())
  bound.val = Some(handlers(public_port))
  {
    frontend,
    internal_addr,
    server,
    handlers: bound,
    port: public_port,
    frontend_stopping: Ref(false),
    frontend_running: Ref(false),
    frontend_closed: Ref(false),
    problems,
  }
}

///|
/// How long a start waits for a program that can have the port. Windows needs 2
/// seconds to refuse a local connection, and a program that listens accepts at once.
let connect_limit : Duration = Duration(300)

///|
/// True when a program accepts a connection to the port of `127.0.0.1`. The old
/// connections of a server that ended accept nothing.
async fn accepts_connections(port : @core.Port) -> Bool {
  let address = @core_socket.Addr::parse("127.0.0.1:\{port.to_int()}")
  let found = @async.with_timeout_opt(connect_limit.millis(), () => {
    let tcp = @core_socket.Tcp::connect(address)
    defer tcp.close()
    // Linux can connect a socket to itself when it gives it the same port.
    tcp.local_addr() != address
  }) catch {
    _ => None
  }
  found is Some(true)
}

///|
/// True when a program has the port, or when Windows does not give the port
/// to programs. The failure of `Server::bind` has only a text, so this function
/// tries the port again.
async fn is_port_in_use(port : @core.Port) -> Bool {
  let address = @socket.Addr::parse("127.0.0.1:\{port.to_int()}")
  try @socket.TcpServer(address, reuse_addr=true) catch {
    @os_error.OSError(code, ..) =>
      match @async.platform {
        Linux => code == 98
        MacOS => code == 48
        // WSAEADDRINUSE and WSAEACCES.
        Windows => code is (10048 | 10013)
      }
    _ => false
  } noraise {
    probe => {
      probe.close()
      false
    }
  }
}

///|
/// A request as the rest of the server sees it.
fn request_of(request : @signalr_server.HttpRequest) -> Request {
  {
    method_: match request.method_() {
      Get => Get
      Post => Post
      _ => Other
    },
    path: request.path(),
    query: name => request.query(name),
    header: name => request.header(name),
  }
}

///|
/// The hub: one method for each command of the contract, with one JSON value in
/// and one out.
fn hub_service(
  views : Views,
  commands : Array[String],
  has_session~ : (@core.ClientId) -> Bool,
  greeting~ : (ViewLogin) -> (String, Json)?,
  call~ : async (String, @core.ClientId, String, Json) -> Json,
) -> @signalr_server.HubService raise {
  let names : Map[@signalr.MethodName, String] = Map([])
  let mut contract = @signalr.HubContract::new(
    @signalr.HubName::parse("mission-control"),
  )
  for command in commands {
    let name = @signalr.MethodName::parse(@app.wire_name(command))
    names[name] = command
    contract = contract.server(
      @signalr.HubMethod::call(
        name,
        @signalr.args1(@signalr.hub_value()),
        @signalr.hub_value(),
      ),
    )
  }
  @signalr_server.HubService::new(
    contract,
    connected=connection => {
      let view = ConnectedView(connection)
      // The client can sign out after the request and before the handshake.
      guard has_session(view.client) else {
        raise @signalr.AuthRejected("no session")
      }
      views.connections[connection.connection_id().to_string()] = view
      let login = { surface: view.surface, client: view.client, }
      if greeting(login) is Some((name, payload)) {
        view.send(name, payload)
      }
    },
    disconnected=(connection, _) => {
      views.connections.remove(connection.connection_id().to_string())
    },
    invoke=(connection, invocation) => {
      // The contract checked the name and the number of arguments.
      let command = names.get(invocation.target).unwrap()
      let id = connection.connection_id().to_string()
      guard views.connections.get(id) is Some(view) else {
        raise @signalr.HubError(SIGNED_OUT)
      }
      let request = invocation.arguments[0]
      if is_deeper(request, levels_of_a_request) {
        raise @signalr.HubError(
          "The request of \{command} is wrong: it has too many levels.",
        )
      }
      // There is no wait between the call and the end of this function, so a reply
      // is not older than an event that a view got before it.
      let reply = call(id, view.client, command, request.to_json()) catch {
        Refusal(text) | AgentOwnedByOtherInstance(message=text, ..) =>
          raise @signalr.HubError(text)
        BadRequest(text) =>
          raise @signalr.HubError("The request of \{command} is wrong: \{text}")
        error => raise error
      }
      Some(@signalr.HubValue::from_json(reply))
    },
  )
}

///|
/// The levels of arrays and objects that the request of a view can have. The
/// contract needs two. SignalR permits 64 levels in a message, and closes the
/// connection of a view that sends more. This limit gives the view a reply.
let levels_of_a_request : Int32 = 16

///|
/// True when a value has more levels of arrays and objects than `levels`.
fn is_deeper(value : @signalr.HubValue, levels : Int32) -> Bool {
  match value {
    Array(items) =>
      levels == 0 || items.iter().any(item => is_deeper(item, levels - 1))
    Map(map) =>
      levels == 0 || map.iter().any(entry => is_deeper(entry.1, levels - 1))
    _ => false
  }
}

///|
/// Handles requests until `stop`. Raises when the system gives no new connection
/// for a minute. Then the server is closed, and `stop` must not run.
///
/// `log` gets a text each time when the system gives no new connection. It never
/// gets a request, because an address can have a secret.

///|
fn int_to_hex(n : Int32) -> String {
  if n == 0 {
    return "0"
  }
  let digits = "0123456789abcdef"
  let rev : Array[Char] = []
  let mut v = n
  while v > 0 {
    rev.push(digits[v & 0x0f].to_int().unsafe_to_char())
    v = v >> 4
  }
  let sb = StringBuilder()
  for i = rev.length() - 1; i >= 0; i = i - 1 {
    sb.write_char(rev[i])
  }
  sb.to_string()
}

///|
fn find_subbytes(haystack : Array[Byte], needle : Bytes) -> Int32? {
  let hlen = haystack.length()
  let nlen = needle.length()
  if nlen == 0 || nlen > hlen {
    return None
  }
  for i = 0; i <= hlen - nlen; i = i + 1 {
    let mut matched = true
    for j = 0; j < nlen; j = j + 1 {
      if haystack[i + j] != needle[j] {
        matched = false
        break
      }
    }
    if matched {
      return Some(i)
    }
  }
  None
}

///|
fn is_agent_stream_request_line(line : String) -> Bool {
  let parts : Array[String] = []
  for part in line.split(" ") {
    parts.push(part.to_owned())
  }
  guard parts.length() >= 2 else { return false }
  let target = parts[1]
  let path = match target.find("?") {
    Some(q) => target[:q].to_owned()
    None => target
  }
  path.has_prefix("/api/agents/sessions/") && path.has_suffix("/stream")
}

///|
fn is_local_api_request_line(line : String) -> Bool {
  let parts : Array[String] = []
  for part in line.split(" ") {
    parts.push(part.to_owned())
  }
  guard parts.length() >= 2 else { return false }
  let target = parts[1]
  let path = match target.find("?") {
    Some(q) => target[:q].to_owned()
    None => target
  }
  path == "/api/account/github" ||
  path == "/api/setup/assist" ||
  path == "/api/issue/plan" ||
  path == "/api/planning/create-github" ||
  (
    path.has_prefix("/api/campaigns/") &&
    (
      path.has_suffix("/stage-preview") ||
      path.has_suffix("/commit") ||
      (parts[0] == "POST" && path.has_suffix("/explain-diff"))
    )
  ) ||
  path == "/api/tools/list" ||
  path == "/api/tools/describe" ||
  path == "/api/tools/call"
}

///|
priv enum BodyLengthParse {
  Valid(Int32)
  TooLarge
  Invalid
}

///|
fn parse_decimal_body_len(raw : String, max_bytes : Int32) -> BodyLengthParse {
  let s = raw.trim().to_owned()
  if s.is_empty() {
    return Invalid
  }
  let mut acc : Int64 = 0L
  let limit = max_bytes.to_int64()
  for ch in s {
    if ch < '0' || ch > '9' {
      return Invalid
    }
    let digit = (ch.to_int() - '0'.to_int()).to_int64()
    if acc <= limit {
      acc = acc * 10L + digit
    }
  }
  if acc > limit {
    TooLarge
  } else {
    Valid(acc.to_int())
  }
}

///|
fn parse_hex_chunk_len(raw : String, max_bytes : Int32) -> BodyLengthParse {
  let before_ext = match raw.find(";") {
    Some(semi) => raw[:semi].to_owned()
    None => raw
  }
  let s = before_ext.trim().to_owned()
  if s.is_empty() {
    return Invalid
  }
  let mut acc : Int64 = 0L
  let limit = max_bytes.to_int64()
  for ch in s {
    let digit : Int64 = if ch >= '0' && ch <= '9' {
      (ch.to_int() - '0'.to_int()).to_int64()
    } else if ch >= 'a' && ch <= 'f' {
      (10 + ch.to_int() - 'a'.to_int()).to_int64()
    } else if ch >= 'A' && ch <= 'F' {
      (10 + ch.to_int() - 'A'.to_int()).to_int64()
    } else {
      return Invalid
    }
    if acc <= limit {
      acc = acc * 16L + digit
    }
  }
  if acc > limit {
    TooLarge
  } else {
    Valid(acc.to_int())
  }
}

///|
fn pop_front_bytes(buf : Array[Byte], count : Int32) -> Unit {
  if count <= 0 {
    return
  }
  let total = buf.length()
  if count >= total {
    buf.clear()
    return
  }
  let remaining : Array[Byte] = []
  for i = count; i < total; i = i + 1 {
    remaining.push(buf[i])
  }
  buf.clear()
  for b in remaining {
    buf.push(b)
  }
}

///|
async fn read_into_buf_until_deadline(
  client : @socket.Tcp,
  buf : Array[Byte],
  deadline : Int64,
) -> Bool {
  let rem = (deadline - @async.now()).to_int()
  if rem <= 0 {
    return false
  }
  let chunk = @async.with_timeout_opt(rem, () => {
    client.read_some(max_len=16_384)
  }) catch {
    _ => None
  }
  match chunk {
    Some(Some(bytes)) => {
      for b in bytes {
        buf.push(b)
      }
      true
    }
    _ => false
  }
}

///|
/// Reads a bounded HTTP request body (`Content-Length` or `Transfer-Encoding:
/// chunked`) up to `max_bytes` within a 10-second deadline.
async fn read_bounded_tool_body(
  client : @socket.Tcp,
  request : Request,
  buf : Array[Byte],
  max_bytes : Int32,
) -> Result[Bytes, Reply] {
  let deadline = @async.now() + 10_000L
  if (request.header)("Transfer-Encoding") is Some(te) {
    if !te.to_lower().contains("chunked") {
      return Err(
        tool_error_reply(
          @app.ToolError(
            ValidationError,
            "Unsupported Transfer-Encoding header.",
          ),
        ),
      )
    }
    let out : Array[Byte] = []
    for ;; {
      let mut line_end = find_subbytes(buf, b"\r\n")
      while line_end is None {
        if buf.length() > 256 {
          return Err(
            tool_error_reply(
              @app.ToolError(
                ValidationError,
                "Malformed chunked request body: chunk header too long.",
              ),
            ),
          )
        }
        if !read_into_buf_until_deadline(client, buf, deadline) {
          return Err(
            tool_error_reply(
              @app.ToolError(
                ValidationError,
                "Timed out or disconnected while reading chunked body.",
              ),
            ),
          )
        }
        line_end = find_subbytes(buf, b"\r\n")
      }
      let end_idx = line_end.unwrap()
      let size_line = @utf8.decode_lossy(
        Bytes::from_array(buf[:end_idx].iter().collect()),
      )
      pop_front_bytes(buf, end_idx + 2)
      match parse_hex_chunk_len(size_line, max_bytes) {
        Invalid =>
          return Err(
            tool_error_reply(
              @app.ToolError(
                ValidationError,
                "Invalid chunk size in chunked request body.",
              ),
            ),
          )
        TooLarge =>
          return Err(
            tool_error_reply(
              @app.ToolError(
                PayloadTooLarge,
                "Request body exceeded the \{max_bytes} byte limit.",
              ),
            ),
          )
        Valid(0) => {
          // Consume trailing CRLF (or optional trailers ending with CRLFCRLF).
          while buf.length() < 2 {
            if !read_into_buf_until_deadline(client, buf, deadline) {
              break
            }
          }
          if buf.length() >= 2 && buf[0] == b'\r' && buf[1] == b'\n' {
            pop_front_bytes(buf, 2)
          }
          return Ok(Bytes::from_array(out))
        }
        Valid(chunk_len) => {
          if out.length() + chunk_len > max_bytes {
            return Err(
              tool_error_reply(
                @app.ToolError(
                  PayloadTooLarge,
                  "Request body exceeded the \{max_bytes} byte limit.",
                ),
              ),
            )
          }
          let needed = chunk_len + 2
          while buf.length() < needed {
            if !read_into_buf_until_deadline(client, buf, deadline) {
              return Err(
                tool_error_reply(
                  @app.ToolError(
                    ValidationError,
                    "Unexpected end of chunked request body.",
                  ),
                ),
              )
            }
          }
          if buf[chunk_len] != b'\r' || buf[chunk_len + 1] != b'\n' {
            return Err(
              tool_error_reply(
                @app.ToolError(
                  ValidationError,
                  "Malformed chunk terminator in request body.",
                ),
              ),
            )
          }
          for i = 0; i < chunk_len; i = i + 1 {
            out.push(buf[i])
          }
          pop_front_bytes(buf, needed)
        }
      }
    }
  }
  match (request.header)("Content-Length") {
    None => Ok(b"")
    Some(raw_cl) =>
      match parse_decimal_body_len(raw_cl, max_bytes) {
        Invalid =>
          Err(
            tool_error_reply(
              @app.ToolError(ValidationError, "Invalid Content-Length header."),
            ),
          )
        TooLarge =>
          Err(
            tool_error_reply(
              @app.ToolError(
                PayloadTooLarge,
                "Request body exceeded the \{max_bytes} byte limit.",
              ),
            ),
          )
        Valid(cl) => {
          while buf.length() < cl {
            if !read_into_buf_until_deadline(client, buf, deadline) {
              return Err(
                tool_error_reply(
                  @app.ToolError(
                    ValidationError,
                    "Timed out or disconnected while reading request body.",
                  ),
                ),
              )
            }
          }
          let out : Array[Byte] = []
          for i = 0; i < cl; i = i + 1 {
            out.push(buf[i])
          }
          pop_front_bytes(buf, cl)
          Ok(Bytes::from_array(out))
        }
      }
  }
}

///|
/// Rewrites an HTTP header block to set `Connection: close` for forwarding one
/// non-WebSocket request to the internal SignalR server.
fn rewrite_request_headers_for_backend(header_text : String) -> Bytes {
  let sb = StringBuilder()
  let mut first = true
  for raw_line in header_text.split("\r\n") {
    let line = raw_line.to_owned()
    if first {
      sb.write_string(line)
      sb.write_string("\r\n")
      first = false
    } else if !line.is_empty() {
      let lower = line.to_lower()
      if lower.has_prefix("connection:") {
        continue
      }
      sb.write_string(line)
      sb.write_string("\r\n")
    }
  }
  sb.write_string("Connection: close\r\n\r\n")
  @utf8.encode(sb.to_string())
}

///|
/// Reads one complete HTTP/1.1 response from the internal SignalR backend
/// (framed by status 204/304, `Content-Length`, `Transfer-Encoding: chunked`,
/// or EOF) without waiting for the backend to close a kept-alive socket.
async fn read_one_backend_http_response(backend : @socket.Tcp) -> Array[Byte]? {
  let buf : Array[Byte] = []
  let mut header_end = find_subbytes(buf, b"\r\n\r\n")
  while header_end is None {
    match backend.read_some(max_len=16_384) {
      Some(bytes) => {
        for b in bytes {
          buf.push(b)
        }
        header_end = find_subbytes(buf, b"\r\n\r\n")
      }
      None => return if buf.is_empty() { None } else { Some(buf) }
    }
  }
  let end_idx = header_end.unwrap()
  let header_text = @utf8.decode_lossy(
    Bytes::from_array(buf[:end_idx].iter().collect()),
  )
  let lines : Array[String] = []
  for l in header_text.split("\r\n") {
    lines.push(l.to_owned())
  }
  let status_code : Int32 = if !lines.is_empty() {
    let parts : Array[String] = []
    for p in lines[0].split(" ") {
      parts.push(p.to_owned())
    }
    if parts.length() >= 2 {
      @string.parse_int(parts[1]) catch {
        _ => 200
      }
    } else {
      200
    }
  } else {
    200
  }
  let mut content_length : Int32? = None
  let mut is_chunked = false
  for i = 1; i < lines.length(); i = i + 1 {
    let lower = lines[i].to_lower()
    if lower.has_prefix("content-length:") {
      let raw = lines[i][15:].trim().to_owned()
      match (@string.parse_int(raw) catch { _ => -1 }) {
        n if n >= 0 => content_length = Some(n)
        _ => ()
      }
    } else if lower.has_prefix("transfer-encoding:") &&
      lower.contains("chunked") {
      is_chunked = true
    }
  }
  let body_start = end_idx + 4
  if status_code == 204 ||
    status_code == 304 ||
    (status_code >= 100 && status_code < 200) {
    return Some(buf[:body_start].iter().collect())
  }
  if content_length is Some(cl) {
    let total_needed = body_start + cl
    while buf.length() < total_needed {
      match backend.read_some(max_len=16_384) {
        Some(bytes) =>
          for b in bytes {
            buf.push(b)
          }
        None => break
      }
    }
    let final_len = if buf.length() > total_needed {
      total_needed
    } else {
      buf.length()
    }
    return Some(buf[:final_len].iter().collect())
  }
  if is_chunked {
    while find_subbytes(buf, b"\r\n0\r\n\r\n") is None {
      match backend.read_some(max_len=16_384) {
        Some(bytes) =>
          for b in bytes {
            buf.push(b)
          }
        None => break
      }
    }
    return Some(buf)
  }
  for ;; {
    match backend.read_some(max_len=16_384) {
      Some(bytes) =>
        for b in bytes {
          buf.push(b)
        }
      None => break
    }
  }
  Some(buf)
}

///|
/// Strips `Connection: close` from a backend HTTP/1.1 response header when the
/// response is framed by `Content-Length` and the client wants keep-alive.
fn maybe_strip_response_connection_close(
  resp_bytes : Array[Byte],
  keep_client_open : Bool,
) -> (Bytes, Bool) {
  if !keep_client_open {
    return (Bytes::from_array(resp_bytes), false)
  }
  guard find_subbytes(resp_bytes, b"\r\n\r\n") is Some(header_end) else {
    return (Bytes::from_array(resp_bytes), false)
  }
  let header_text = @utf8.decode_lossy(
    Bytes::from_array(resp_bytes[:header_end].iter().collect()),
  )
  let mut has_content_length = false
  let sb = StringBuilder()
  let mut first = true
  for raw_line in header_text.split("\r\n") {
    let line = raw_line.to_owned()
    if first {
      sb.write_string(line)
      sb.write_string("\r\n")
      first = false
    } else if !line.is_empty() {
      let lower = line.to_lower()
      if lower.has_prefix("content-length:") {
        has_content_length = true
      }
      if lower.has_prefix("connection:") {
        continue
      }
      sb.write_string(line)
      sb.write_string("\r\n")
    }
  }
  if !has_content_length {
    return (Bytes::from_array(resp_bytes), false)
  }
  sb.write_string("\r\n")
  let out : Array[Byte] = []
  for b in @utf8.encode(sb.to_string()) {
    out.push(b)
  }
  for i = header_end + 4; i < resp_bytes.length(); i = i + 1 {
    out.push(resp_bytes[i])
  }
  (Bytes::from_array(out), true)
}

///|
fn parse_raw_http_request(header_text : String) -> Request? {
  let lines : Array[String] = []
  for line in header_text.split("\r\n") {
    lines.push(line.to_owned())
  }
  guard !lines.is_empty() else { return None }
  let parts : Array[String] = []
  for part in lines[0].split(" ") {
    parts.push(part.to_owned())
  }
  guard parts.length() >= 2 else { return None }
  let method_ : Method = match parts[0] {
    "GET" => Get
    "POST" => Post
    _ => Other
  }
  let target = parts[1]
  let (path, raw_query) = match target.find("?") {
    Some(q) => (target[:q].to_owned(), target[q + 1:].to_owned())
    None => (target, "")
  }
  let query_map : Map[String, String] = Map([])
  if !raw_query.is_empty() {
    for pair in raw_query.split("&") {
      let pair_str = pair.to_owned()
      if pair_str.is_empty() {
        continue
      }
      let (raw_k, raw_v) = match pair_str.find("=") {
        Some(eq) => (pair_str[:eq].to_owned(), pair_str[eq + 1:].to_owned())
        None => (pair_str, "")
      }
      let k = @percent.decode(raw_k) catch { _ => raw_k }
      let v = @percent.decode(raw_v) catch { _ => raw_v }
      if !query_map.contains(k) {
        query_map[k] = v
      }
    }
  }
  let header_map : Map[String, String] = Map([])
  for i = 1; i < lines.length(); i = i + 1 {
    let line = lines[i]
    if line.is_empty() {
      break
    }
    match line.find(":") {
      Some(colon) => {
        let name = line[:colon].trim().to_owned().to_lower()
        let value = line[colon + 1:].trim().to_owned()
        match header_map.get(name) {
          Some(existing) => header_map[name] = "\{existing}, \{value}"
          None => header_map[name] = value
        }
      }
      None => ()
    }
  }
  Some({
    method_,
    path,
    query: name => query_map.get(name),
    header: name => header_map.get(name.to_lower()),
  })
}

///|
fn http_status_reason(status : Status) -> String {
  match status {
    Success => "OK"
    Accepted => "Accepted"
    NoContent => "No Content"
    BadInput => "Bad Request"
    Forbidden => "Forbidden"
    NotFound => "Not Found"
    MethodNotAllowed => "Method Not Allowed"
    TooLarge => "Payload Too Large"
    Refused => "Unprocessable Entity"
    InternalError => "Internal Server Error"
    Unavailable => "Service Unavailable"
  }
}

///|
async fn write_http_reply(client : @socket.Tcp, reply : Reply) -> Unit {
  let sb = StringBuilder()
  sb.write_string(
    "HTTP/1.1 \{reply.status.to_int()} \{http_status_reason(reply.status)}\r\n",
  )
  for pair in reply.headers {
    sb.write_string("\{pair.0}: \{pair.1}\r\n")
  }
  sb.write_string("Content-Length: \{reply.body.length()}\r\n")
  sb.write_string("Connection: close\r\n\r\n")
  client.write(@utf8.encode(sb.to_string()))
  if reply.body.length() > 0 {
    client.write(reply.body)
  }
}

///|
fn HubServer::close_frontend_once(self : HubServer) -> Unit {
  if !self.frontend_closed.val {
    self.frontend_closed.val = true
    self.frontend.close()
  }
}

///|
async fn HubServer::splice_to_backend(
  self : HubServer,
  client : @socket.Tcp,
  buf : Array[Byte],
  is_hub_ws : Bool,
) -> Unit {
  // Never close a socket while another coroutine is blocked in `read_some()` on
  // it (Windows IOCP requires cancelling and joining I/O coroutines first via
  // `sg.return_immediately()` before `defer` closes the sockets).
  let backend = @socket.Tcp::connect(self.internal_addr) catch { _ => return }
  defer backend.close()
  if !buf.is_empty() {
    backend.write(Bytes::from_array(buf)) catch {
      _ => return
    }
  }
  let backend_sent : Ref[Bool] = Ref(false)
  let last_backend_at : Ref[Int64] = Ref(0L)
  let backend_done : Ref[Bool] = Ref(false)
  @async.with_task_group(sg => {
    sg.spawn_bg(no_wait=true, allow_failure=true, () => {
      for ;; {
        match client.read_some() {
          Some(bytes) => backend.write(bytes)
          None => {
            if is_hub_ws {
              // WebSocket hub connection closed by client: cancel backend reader
              // immediately so SignalR drops the connected view promptly.
              sg.return_immediately(())
            } else {
              // HTTP/1.1 client may half-close (SHUT_WR) after writing the request
              // while still reading the response. Wait for backend response bytes
              // to arrive and settle before tearing down the splice.
              while !backend_done.val {
                if backend_sent.val && @async.now() - last_backend_at.val >= 50L {
                  sg.return_immediately(())
                }
                @async.sleep(10)
              }
            }
            break
          }
        }
      }
    })
    for ;; {
      match backend.read_some() {
        Some(bytes) => {
          backend_sent.val = true
          last_backend_at.val = @async.now()
          client.write(bytes)
        }
        None => {
          backend_done.val = true
          sg.return_immediately(())
        }
      }
    }
  }) catch {
    _ => ()
  }
}

///|
async fn HubServer::serve_frontend_client(
  self : HubServer,
  client : @socket.Tcp,
) -> Unit {
  let buf : Array[Byte] = []
  for ;; {
    // Peek up to the request line (bounded to 4 KiB line, 5s idle timeout).
    // Requests with huge request lines (such as `/control/call?request=...`)
    // are spliced directly to SignalR unless their prefix is `/api/tools/` or
    // `/api/agents/sessions/`.
    let mut line_end = find_subbytes(buf, b"\r\n")
    while line_end is None && buf.length() < 4096 {
      let chunk = @async.with_timeout_opt(5_000, () => {
        client.read_some(max_len=4096)
      }) catch {
        _ => None
      }
      match chunk {
        Some(Some(bytes)) => {
          for b in bytes {
            buf.push(b)
          }
          line_end = find_subbytes(buf, b"\r\n")
        }
        _ => return
      }
    }
    let first_line = match line_end {
      Some(first_line_end) =>
        @utf8.decode_lossy(
          Bytes::from_array(buf[:first_line_end].iter().collect()),
        )
      None => {
        self.splice_to_backend(client, buf, false)
        return
      }
    }
    let first_parts = first_line.split(" ").collect()
    let is_hub_ws = first_parts.length() >= 2 &&
      first_parts[0] == "GET" &&
      (first_parts[1] == hub_path || first_parts[1].has_prefix("\{hub_path}?"))
    if is_hub_ws {
      self.splice_to_backend(client, buf, true)
      return
    }
    let is_stream = is_agent_stream_request_line(first_line)
    let is_local_api = is_local_api_request_line(first_line)
    // Finish reading HTTP request headers up to `\r\n\r\n` (capped at 16 KiB).
    let mut header_end = find_subbytes(buf, b"\r\n\r\n")
    while header_end is None && buf.length() < 16_384 {
      let chunk = @async.with_timeout_opt(5_000, () => {
        client.read_some(max_len=4096)
      }) catch {
        _ => None
      }
      match chunk {
        Some(Some(bytes)) => {
          for b in bytes {
            buf.push(b)
          }
          header_end = find_subbytes(buf, b"\r\n\r\n")
        }
        _ => return
      }
    }
    guard header_end is Some(end_idx) else {
      if is_stream || is_local_api {
        write_http_reply(
          client,
          Reply::error(BadInput, "Request headers exceeded limit."),
        ) catch {
          _ => ()
        }
      } else {
        self.splice_to_backend(client, buf, false)
      }
      return
    }
    let header_text = @utf8.decode_lossy(
      Bytes::from_array(buf[:end_idx].iter().collect()),
    )
    if is_stream {
      guard parse_raw_http_request(header_text) is Some(req) else {
        write_http_reply(
          client,
          Reply::error(BadInput, "Malformed HTTP request."),
        ) catch {
          _ => ()
        }
        return
      }
      let handlers = self.handlers.val.unwrap()
      if !(handlers.is_same_site)(req) {
        write_http_reply(client, Reply::error(Forbidden, "another site")) catch {
          _ => ()
        }
        return
      }
      let started : Ref[Bool] = Ref(false)
      let start_stream : async () -> Unit = async fn() {
        if !started.val {
          started.val = true
          let head = "HTTP/1.1 200 OK\r\nContent-Type: application/x-ndjson; charset=utf-8\r\nTransfer-Encoding: chunked\r\nCache-Control: no-store\r\nX-Content-Type-Options: nosniff\r\nReferrer-Policy: no-referrer\r\nContent-Security-Policy: default-src 'none'; \{closed_rules}\r\nConnection: close\r\n\r\n"
          client.write(@utf8.encode(head))
        }
      }
      let send_chunk : async (Bytes) -> Unit = async fn(payload) {
        if payload.length() == 0 {
          return
        }
        let frame_head = "\{int_to_hex(payload.length())}\r\n"
        client.write(@utf8.encode(frame_head))
        client.write(payload)
        client.write(b"\r\n")
      }
      let result = (handlers.stream)(req, start_stream, send_chunk) catch {
        _ => if !started.val { Some(Reply(InternalError)) } else { None }
      }
      match result {
        Some(err_reply) if !started.val =>
          write_http_reply(client, err_reply) catch {
            _ => ()
          }
        _ => if started.val { client.write(b"0\r\n\r\n") catch { _ => () } }
      }
      return
    }
    if is_local_api {
      pop_front_bytes(buf, end_idx + 4)
      guard parse_raw_http_request(header_text) is Some(req) else {
        write_http_reply(
          client,
          Reply::error(BadInput, "Malformed HTTP request."),
        ) catch {
          _ => ()
        }
        return
      }
      if !(req.method_ is Post) {
        write_http_reply(client, Reply(MethodNotAllowed)) catch {
          _ => ()
        }
        return
      }
      let handlers = self.handlers.val.unwrap()
      // Enforce same-site and authentication BEFORE reading any body bytes.
      if !(handlers.is_same_site)(req) {
        write_http_reply(client, Reply::error(Forbidden, "another site")) catch {
          _ => ()
        }
        return
      }
      if req.path == "/api/account/github" ||
        req.path == "/api/setup/assist" ||
        req.path == "/api/issue/plan" ||
        req.path == "/api/planning/create-github" ||
        req.path.has_prefix("/api/campaigns/") {
        if first_line.contains("?") ||
          (req.header)("Transfer-Encoding") is Some(_) ||
          (req.header)("Content-Type") != Some("application/json") {
          write_http_reply(client, Reply(BadInput)) catch {
            _ => ()
          }
          return
        }
        let reply = (handlers.private_request)(req, () => {
          // A proposal can include four multiline fields, each up to 16 KiB,
          // with additional JSON escaping and multibyte text.
          let limit = if req.path == "/api/issue/plan" ||
            req.path == "/api/planning/create-github" ||
            req.path.has_prefix("/api/campaigns/") {
            262_144
          } else {
            16_384
          }
          read_bounded_tool_body(client, req, buf, limit)
        }) catch {
          _ => Reply(InternalError)
        }
        write_http_reply(client, reply) catch {
          _ => ()
        }
        return
      }
      guard (handlers.authenticate_tool)(req) is Some(caller) else {
        write_http_reply(
          client,
          Reply::error(Forbidden, "The request has no valid login."),
        ) catch {
          _ => ()
        }
        return
      }
      let body_res = read_bounded_tool_body(
        client, req, buf, @core.max_tool_body_bytes,
      )
      let reply = match body_res {
        Err(err_reply) => err_reply
        Ok(body_bytes) =>
          (handlers.tool)(req, caller, body_bytes) catch {
            _ =>
              tool_error_reply(
                @app.ToolError(
                  InternalError,
                  "Tool endpoint failed unexpectedly.",
                ),
              )
          }
      }
      write_http_reply(client, reply) catch {
        _ => ()
      }
      return
    }
    // Non-WebSocket, non-stream, non-tool HTTP request: check for Upgrade header
    // or non-trivial body; otherwise proxy one request cleanly to SignalR so a
    // subsequent request on the same keep-alive connection can still be intercepted.
    let parsed_opt = parse_raw_http_request(header_text)
    let is_upgrade = match parsed_opt {
      Some(req) =>
        match (req.header)("Upgrade") {
          Some(u) => u.to_lower().contains("websocket")
          None => false
        }
      None => false
    }
    if is_upgrade {
      self.splice_to_backend(client, buf, true)
      return
    }
    let has_te = match parsed_opt {
      Some(req) => (req.header)("Transfer-Encoding") is Some(_)
      None => true
    }
    let cl_res = match parsed_opt {
      Some(req) =>
        match (req.header)("Content-Length") {
          None => Valid(0)
          Some(raw) => parse_decimal_body_len(raw, 65_536)
        }
      None => Invalid
    }
    guard !has_te && cl_res is Valid(cl) else {
      self.splice_to_backend(client, buf, false)
      return
    }
    let client_wants_close = first_line.contains("HTTP/1.0") ||
      (match parsed_opt {
        Some(req) =>
          match (req.header)("Connection") {
            Some(c) => c.to_lower().contains("close")
            None => false
          }
        None => true
      })
    pop_front_bytes(buf, end_idx + 4)
    let deadline = @async.now() + 5_000L
    while buf.length() < cl {
      if !read_into_buf_until_deadline(client, buf, deadline) {
        return
      }
    }
    let req_body : Array[Byte] = []
    for i = 0; i < cl; i = i + 1 {
      req_body.push(buf[i])
    }
    pop_front_bytes(buf, cl)
    let backend = @socket.Tcp::connect(self.internal_addr) catch { _ => return }
    let resp_opt : Array[Byte]? = try {
      backend.write(rewrite_request_headers_for_backend(header_text))
      if !req_body.is_empty() {
        backend.write(Bytes::from_array(req_body))
      }
      read_one_backend_http_response(backend)
    } catch {
      _ => None
    }
    backend.close()
    guard resp_opt is Some(resp_bytes) && !resp_bytes.is_empty() else { return }
    let (to_send, kept_open) = maybe_strip_response_connection_close(
      resp_bytes,
      !client_wants_close,
    )
    client.write(to_send) catch {
      _ => return
    }
    if !kept_open {
      return
    }
  }
}

///|
async fn HubServer::run(
  self : HubServer,
  log : async (String) -> Unit noraise,
) -> Unit {
  self.frontend_running.val = true
  defer {
    self.frontend_stopping.val = true
    self.frontend_running.val = false
    self.close_frontend_once()
  }
  @async.with_task_group(group => {
    group.spawn_bg(no_wait=true, () => {
      for ;; {
        log("The server cannot accept a connection: \{self.problems.get()}")
      }
    })
    let accept_task = group.spawn(no_wait=true, () => {
      for ;; {
        let (client, _) = self.frontend.accept() catch {
          error => {
            if @async.is_being_cancelled() || self.frontend_stopping.val {
              raise error
            }
            ignore(self.problems.try_put(reason_of(error))) catch {
              _ => ()
            }
            @async.sleep(10)
            continue
          }
        }
        group.spawn_bg(no_wait=true, allow_failure=true, () => {
          defer client.close()
          self.serve_frontend_client(client)
        })
      }
    })
    self.server.run()
    // Cancel accept and wait for it to end BEFORE `defer` closes `self.frontend`
    // (on Windows IOCP, closing a listening socket during an active accept hangs).
    self.frontend_stopping.val = true
    accept_task.cancel()
    accept_task.wait() catch {
      _ => ()
    }
    group.return_immediately(())
  })
}

///|
/// Ends the connection of each view and closes the port. A call of a view that runs
/// has the limit to finish.
async fn HubServer::stop(self : HubServer, limit : Duration) -> Unit {
  self.frontend_stopping.val = true
  // SignalR has no limit of 0.
  let drain_limit = @signalr.TimeLimit::milliseconds(
    limit.millis().max(1).to_int64(),
  )
  self.server.stop(drain_limit~) |> ignore
  if !self.frontend_running.val {
    self.close_frontend_once()
  }
}
