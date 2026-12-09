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
  /// The kind of the view with a view key, after `is_view` accepted the request.
  surface_of : (String) -> @app.Surface?
  /// The event that only this new view gets: its name in the contract and its payload.
  greeting : (@app.Surface) -> (String, Json)?
  /// Answers a request for a path that is not of the hub.
  answer : async (Request) -> Reply
  /// Streams an authenticated agent session NDJSON response. Returns `Some(reply)`
  /// for immediate non-streaming error replies, or `None` after streaming.
  stream : async (Request, async () -> Unit, async (Bytes) -> Unit) -> Reply?
  /// Does a command. The name is the name in the contract.
  call : async (String, Json) -> Json
}

///|
/// A view that is connected to the hub.
priv struct ConnectedView {
  surface : @app.Surface
  connection : @signalr_server.Connection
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
/// Sends an event of the contract to each view.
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
  self.connection.send(name, [payload])
}

///|
/// The identity that SignalR keeps with the connection of a view of this kind. It is
/// the only way to bring the kind from the request to the connection.
fn identity_of(surface : @app.Surface) -> @signalr.Identity raise {
  @signalr.Identity::user(
    @signalr.UserId::parse(
      match surface {
        Browser => "browser"
        Desktop => "desktop"
      },
    ),
  )
}

///|
/// The view of a new connection.
fn ConnectedView::ConnectedView(
  connection : @signalr_server.Connection,
) -> ConnectedView raise {
  let is_window = connection.identity() == identity_of(Desktop)
  { surface: if is_window { Desktop } else { Browser }, connection, }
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
  frontend_closed : Ref[Bool]
  accept_task : Ref[@async.Task[Unit]?]
  next_conn_id : Ref[Int64]
  active_conns : Map[Int64, (Bool, () -> Unit)]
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
        (get_handlers().surface_of)(key.expose()) is Some(surface) else {
        raise @signalr.AuthRejected("no session")
      }
      identity_of(surface)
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
    greeting=surface => (get_handlers().greeting)(surface),
    call=(name, request) => (get_handlers().call)(name, request),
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
    frontend_closed: Ref(false),
    accept_task: Ref(None),
    next_conn_id: Ref(1L),
    active_conns: Map([]),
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
  greeting~ : (@app.Surface) -> (String, Json)?,
  call~ : async (String, Json) -> Json,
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
      views.connections[connection.connection_id().to_string()] = view
      if greeting(view.surface) is Some((name, payload)) {
        view.send(name, payload)
      }
    },
    disconnected=(connection, _) => {
      views.connections.remove(connection.connection_id().to_string())
    },
    invoke=(_, invocation) => {
      // The contract checked the name and the number of arguments.
      let command = names.get(invocation.target).unwrap()
      let request = invocation.arguments[0]
      if is_deeper(request, levels_of_a_request) {
        raise @signalr.HubError(
          "The request of \{command} is wrong: it has too many levels.",
        )
      }
      // There is no wait between the call and the end of this function, so a reply
      // is not older than an event that a view got before it.
      let reply = call(command, request.to_json()) catch {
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
fn HubServer::register_closer(
  self : HubServer,
  is_ws~ : Bool,
  close_fn : () -> Unit,
) -> Int64 {
  let id = self.next_conn_id.val
  self.next_conn_id.val = id + 1L
  self.active_conns[id] = (is_ws, close_fn)
  id
}

///|
fn HubServer::unregister_closer(self : HubServer, id : Int64) -> Unit {
  self.active_conns.remove(id)
}

///|
fn HubServer::mark_closer_ws(self : HubServer, id : Int64) -> Unit {
  if self.active_conns.get(id) is Some((_, close_fn)) {
    self.active_conns[id] = (true, close_fn)
  }
}

///|
fn HubServer::close_frontend_listener(self : HubServer) -> Unit {
  if self.accept_task.val is Some(task) {
    self.accept_task.val = None
    task.cancel()
  }
  if !self.frontend_closed.val {
    self.frontend_closed.val = true
    self.frontend.close()
  }
}

///|
fn HubServer::close_active_connections(
  self : HubServer,
  include_ws~ : Bool,
) -> Unit {
  let to_close : Array[(Int64, () -> Unit)] = []
  for id, entry in self.active_conns {
    let (is_ws, close_fn) = entry
    if include_ws || !is_ws {
      to_close.push((id, close_fn))
    }
  }
  for pair in to_close {
    self.active_conns.remove(pair.0)
    (pair.1)()
  }
}

///|
async fn HubServer::serve_frontend_client(
  self : HubServer,
  client : @socket.Tcp,
) -> Unit {
  let client_closed = Ref(false)
  let close_client = () => {
    if !client_closed.val {
      client_closed.val = true
      client.close()
    }
  }
  let client_reg = self.register_closer(is_ws=false, close_client)
  defer {
    self.unregister_closer(client_reg)
    close_client()
  }
  // Peek up to the first request line (bounded to 16 KiB total headers).
  let buf : Array[Byte] = []
  let mut line_end : Int32? = None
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
  let (is_stream, is_hub_ws) = match line_end {
    Some(end_idx) => {
      let first_line = @utf8.decode_lossy(
        Bytes::from_array(buf[:end_idx].iter().collect()),
      )
      let parts = first_line.split(" ").collect()
      let is_hub = parts.length() >= 2 &&
        parts[0] == "GET" &&
        (parts[1] == hub_path || parts[1].has_prefix("\{hub_path}?"))
      (is_agent_stream_request_line(first_line), is_hub)
    }
    None => (false, false)
  }
  if is_stream {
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
      write_http_reply(
        client,
        Reply::error(BadInput, "Request headers exceeded limit."),
      ) catch {
        _ => ()
      }
      return
    }
    let header_text = @utf8.decode_lossy(
      Bytes::from_array(buf[:end_idx].iter().collect()),
    )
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
  // Splice all non-stream traffic transparently to the internal SignalR server.
  if is_hub_ws {
    self.mark_closer_ws(client_reg)
  }
  let backend = @socket.Tcp::connect(self.internal_addr) catch { _ => return }
  let backend_closed = Ref(false)
  let close_backend = () => {
    if !backend_closed.val {
      backend_closed.val = true
      backend.close()
    }
  }
  let backend_reg = self.register_closer(is_ws=is_hub_ws, close_backend)
  defer {
    self.unregister_closer(backend_reg)
    close_backend()
  }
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
              // WebSocket hub connection closed by client: close backend immediately
              // so SignalR drops the connected view without waiting for keep-alive timeout.
              close_backend()
            } else {
              // HTTP/1.1 client may half-close (SHUT_WR) after writing the request
              // while still reading the response. Wait for backend response bytes
              // to arrive and settle before closing an idle keep-alive backend.
              while !backend_done.val {
                if backend_sent.val && @async.now() - last_backend_at.val >= 50L {
                  close_backend()
                  break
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
          break
        }
      }
    }
  }) catch {
    _ => ()
  }
}

///|
async fn HubServer::run(
  self : HubServer,
  log : async (String) -> Unit noraise,
) -> Unit {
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
            if self.frontend_stopping.val || @async.is_being_cancelled() {
              break
            }
            ignore(self.problems.try_put(reason_of(error))) catch {
              _ => ()
            }
            @async.sleep(10)
            continue
          }
        }
        group.spawn_bg(no_wait=true, allow_failure=true, () => {
          self.serve_frontend_client(client)
        })
      }
    })
    self.accept_task.val = Some(accept_task)
    defer {
      self.frontend_stopping.val = true
      self.close_frontend_listener()
      self.close_active_connections(include_ws=true)
    }
    self.server.run()
  })
}

///|
/// Ends the connection of each view and closes the port. A call of a view that runs
/// has the limit to finish.
async fn HubServer::stop(self : HubServer, limit : Duration) -> Unit {
  self.frontend_stopping.val = true
  self.close_frontend_listener()
  self.close_active_connections(include_ws=false)
  // SignalR has no limit of 0.
  let drain_limit = @signalr.TimeLimit::milliseconds(
    limit.millis().max(1).to_int64(),
  )
  self.server.stop(drain_limit~) |> ignore
  self.close_active_connections(include_ws=true)
}
