///|
/// The stop of a server. The first one who asks starts it.
priv struct StopRequest {
  mut requested : Bool
  change : @cond_var.Cond
}

///|
/// A stop that nobody asked for.
fn StopRequest::StopRequest() -> StopRequest {
  { requested: false, change: Cond(), }
}

///|
/// Asks for the stop, and returns at once.
fn StopRequest::request(self : StopRequest) -> Unit {
  self.requested = true
  self.change.broadcast()
}

///|
/// Waits until somebody asks for the stop.
async fn StopRequest::wait(self : StopRequest) -> Unit {
  while !self.requested {
    self.change.wait()
  }
}

///|
/// The requests of one server: who can send one, and what the server does with it.
priv struct Site {
  app : App
  github : GitHubAttempts
  triggers : TriggerRuntime?
  login : Login
  views : Views
  stop : StopRequest
  log : async (String) -> Unit noraise
  /// The number of calls that run.
  mut calls : Int32
  /// Wakes the stop when no call runs.
  idle : @cond_var.Cond
}

///|
/// Does a command, for the hub and for a control request. After the stop, only a
/// second `stop_app` gets its reply.
///
/// The server first decides if the user of `caller` can do it. `view` is the
/// connection of a view.
async fn Site::call(
  self : Site,
  caller : Caller,
  name : String,
  request : Json,
  view? : String,
  prepared? : @core.PreparedToolCall,
) -> Json {
  guard !self.stop.requested || name == @app.stop_app.name() else {
    raise stops_now()
  }
  self.calls += 1
  defer {
    self.calls -= 1
    if self.calls == 0 {
      self.idle.broadcast()
    }
  }
  if caller is Agent && name == @app.create_github_milestone.name() {
    raise Refusal(NOT_PERMITTED)
  }
  // An unknown name does nothing, and the app says so.
  guard !(caller is Agent) && has_operation(name) else {
    return self.run(name, request, view?, prepared?)
  }
  let actor = self.app.actor(caller)
  self.app.permit(actor, name, request)
  guard self.app.is_current(actor) else { raise Refusal(SIGNED_OUT) }
  // The access can end while the command runs. Then a result and the text of an
  // error are both private.
  let outcome : Result[Json, Error] = Ok(
    if name == @app.create_github_milestone.name() {
      let scoped = {
        ..self.app,
        milestone_active: (project, revision) => {
          // The scoped app retains its original project list across awaits.
          // Removal and workspace changes replace the list on the live app.
          let current = self.app.entry_of(project) catch { _ => return false }
          !self.stop.requested &&
          self.app.is_current(actor) &&
          current.membership_revision() == revision
        },
        milestone_client: actor.client,
      }
      scoped.call(name, request)
    } else {
      self.run(name, request, view?, prepared?)
    },
  ) catch {
    error => Err(error)
  }
  guard self.app.is_current(actor) || @async.is_being_cancelled() else {
    raise Refusal(SIGNED_OUT)
  }
  outcome.unwrap_or_error()
}

///|
/// Does a command that the server already permitted.
async fn Site::run(
  self : Site,
  name : String,
  request : Json,
  view? : String,
  prepared? : @core.PreparedToolCall,
) -> Json {
  if self.triggers is Some(runtime) && is_trigger_operation(name) {
    let peer : TriggerPeer = match view {
      Some(id) => View(id)
      None => {
        guard (self.app.random)(32) is Some(nonce) else { raise ControlRefused }
        Control(@app.RevisionId(@runs.sha256_hex(nonce)))
      }
    }
    let session = runtime.session(peer, active=() => {
      match view {
        None => !self.stop.requested
        Some(id) => !self.stop.requested && self.views.connections.contains(id)
      }
    })
    let scoped = { ..self.app, trigger_session: Some(session), }
    return scoped.call(name, request)
  }
  if prepared is Some(tool) &&
    tool.command_name == @app.contribute_feedback.name() {
    return self.app.invoke_operation(tool.command_name, tool.wire_request)
  }
  self.app.call(name, request)
}

///|
/// Waits until no call runs, for a limited time.
async fn Site::finish_calls(self : Site, limit : Duration) -> Unit {
  @async.with_timeout_opt(limit.millis(), () => {
    while self.calls > 0 {
      self.idle.wait()
    }
  })
  |> ignore
}

///|
/// What the HTTP server does with the requests and the calls.
fn Site::handlers(self : Site) -> Handlers {
  {
    is_same_site: request => self.login.is_same_site(request),
    is_view: request => self.has_user(request, hub_key(request)),
    view_of: key => {
      guard self.login.surface_of(key) is Some(surface) &&
        client_of_key(key) is Some(client) else {
        return None
      }
      Some({ surface, client, })
    },
    greeting: view => {
      self.app
      .greeting(view.surface)
      .map(shown => (@app.project_shown.name(), shown.to_json()))
    },
    has_session: client => self.app.has_session(client),
    answer: request => self.answer(request),
    stream: (request, start_stream, send_chunk) => {
      self.stream_agent_session(request, start_stream, send_chunk)
    },
    authenticate_tool: request => self.authenticate_tool(request),
    tool: (request, caller, body) => {
      self.handle_tool_request(request, caller, body)
    },
    private_request: (request, read) => {
      match request.path {
        "/api/setup/assist" => self.setup_assist_post(request, read)
        "/api/issue/plan" =>
          self.setup_assist_post(request, read, command=@app.issue_plan.name())
        "/api/planning/create-github" =>
          self.setup_assist_post(
            request,
            read,
            command=@app.create_github_milestone.name(),
          )
        "/api/account/github" => self.github_request(request, read)
        path if path.has_prefix("/api/campaigns/") =>
          self.campaigns_post(request, read)
        _ => Reply(NotFound)
      }
    },
    call: (id, client, name, request) => {
      self.call(View(client), name, request, view=id)
    },
  }
}

///|
/// True when a request has the login of a view, and the view has a user.
fn Site::has_user(self : Site, request : Request, key : String?) -> Bool {
  self.login.is_view(request, key) &&
  key is Some(key) &&
  client_of_key(key) is Some(client) &&
  self.app.has_session(client)
}

///|
/// Answers a request for a path that is not of the hub. The HTTP server already
/// refused the requests of other sites.
async fn Site::answer(self : Site, request : Request) -> Reply {
  self.route(request) catch {
    error => {
      // The log does not get the request, because an address can have a secret.
      (self.log)("A request failed: \{reason_of(error)}")
      Reply(InternalError)
    }
  }
}

///|
/// Each path of the server has one method and one login. No path gives a file, so
/// the content of a project never comes from this origin.
async fn Site::route(self : Site, request : Request) -> Reply {
  match (request.path, request.method_) {
    ("/", Get) => self.page(request)
    ("/review-frame", Get) =>
      self.after_login(self.login.page_view(request) is Some(Browser), () => {
        review_frame()
      })
    ("/app.js", Get) =>
      self.after_login(self.login.page_view(request) is Some(_), () => {
        Reply(
          Success,
          kind="text/javascript; charset=utf-8",
          body=@utf8.encode(@ui.app_js),
        )
      })
    ("/session", Get) =>
      self.after_login(self.has_user(request, header_key(request)), () => {
        Reply(NoContent)
      })
    (path, Get) if path == "/api/campaigns" ||
      path.has_prefix("/api/campaigns/") => self.campaigns_get(request)
    ("/session/redeem", Post) => self.redeem_session(request)
    ("/session/end", Post) => self.end_session(request)
    ("/control/status", Get) => self.control(request, () => self.status())
    ("/control/link", Post) => self.control(request, () => self.link(request))
    ("/control/code", Post) => self.control(request, () => self.code(request))
    ("/control/call", Post) =>
      self.control(request, () => self.control_call(request))
    ("/control/stop", Post) =>
      self.control(request, stopping=true, () => {
        self.stop.request()
        Reply::json(Accepted, {})
      })
    (
      "/"
      | "/app.js"
      | "/review-frame"
      | "/session"
      | "/session/redeem"
      | "/session/end"
      | "/control/status"
      | "/control/link"
      | "/control/code"
      | "/control/call"
      | "/control/stop",
      _,
    ) => Reply(MethodNotAllowed)
    _ => Reply(NotFound)
  }
}

///|
/// The page that a link opens, the page of the UI, or the page that says how to get
/// a link.
async fn Site::page(self : Site, request : Request) -> Reply {
  guard !self.stop.requested else { return stops_now_reply() }
  let instance = self.app.folder.name()
  match (request.query)("access_token") {
    Some(token) =>
      match self.login.redeem(token, cookies=(request.header)("Cookie")) {
        Some(entrance) => {
          self.open_user(entrance) catch {
            Refusal(text) => return refused_page(instance, text)
            error => raise error
          }
          self.app.record_auth_diagnostic(SessionRedeemed)
          entrance_page(instance, entrance)
        }
        // A session of this browser does not count: the user must know that the
        // link does not work.
        None => {
          self.app.record_auth_diagnostic(InvalidToken)
          no_session_page(instance, NoSession)
        }
      }
    None =>
      match self.login.page_view(request) {
        Some(surface) => ui_page(instance, self.login.port, surface)
        None => no_session_page(instance, Entry::of_request(request))
      }
  }
}

///|
/// Exchanges an 8-digit access code or link `access_token` sent in
/// `X-Mission-Control-Token` for a fresh session cookie and view key.
async fn Site::redeem_session(self : Site, request : Request) -> Reply {
  guard !self.stop.requested else { return stops_now_reply() }
  if request.has_body() {
    return Reply::error(TooLarge, "The request must have no body.")
  }
  guard (request.header)("X-Mission-Control-Token") is Some(token) &&
    !token.trim().is_empty() else {
    return Reply::error(BadInput, "Provide an access code or token.")
  }
  match self.login.redeem_any(token, cookies=(request.header)("Cookie")) {
    SessionReady(entrance) => {
      self.open_user(entrance) catch {
        Refusal(text) => return Reply::error(Refused, text)
        error => raise error
      }
      self.app.record_auth_diagnostic(SessionRedeemed)
      Reply::json(
        Success,
        { "key": Json::string(entrance.key.to_text()) },
        cookie=entrance.cookie,
      )
    }
    InvalidToken => {
      self.app.record_auth_diagnostic(InvalidToken)
      Reply::error(Forbidden, "The access code or token is invalid or expired.")
    }
    LockedOut => {
      self.app.record_auth_diagnostic(LockedOut)
      Reply::error(
        Forbidden,
        "Too many failed attempts. Run mission-control token to generate a new code.",
      )
    }
  }
}

///|
/// Signs out the browser or the window that asks, and no other client. The
/// cookie alone is not enough, because another local server can read it.
fn Site::end_session(self : Site, request : Request) -> Reply {
  if request.has_body() {
    return Reply::error(TooLarge, "The request must have no body.")
  }
  let clients = self.login.end_session(request)
  guard !clients.is_empty() else { return Reply::error(Forbidden, SIGNED_OUT) }
  // No wait between these steps, so no request sees a half of them.
  for client in clients {
    self.app.sign_out(client)
    self.github.forget(client)
    self.views.leave(client)
  }
  Reply(NoContent, cookie=@core.clear_cookie(self.login.cookie))
}

///|
/// Gives a view its user. A trusted link is enough for the owner of the instance.
/// Without a readable setup file the view gets no login.
async fn Site::open_user(self : Site, entrance : Entrance) -> Unit {
  guard client_of_key(entrance.key.to_text()) is Some(client) else {
    raise Refusal(SIGNED_OUT)
  }
  self.app.open_launch(client)
}

///|
/// The reply to a request that needs a login. After the stop, the server does no new
/// work, if `stopping` is not true.
async fn Site::after_login(
  self : Site,
  has_login : Bool,
  reply : async () -> Reply,
  stopping~ : Bool = false,
) -> Reply {
  guard has_login else {
    self.app.record_auth_diagnostic(SessionRejected)
    return Reply::error(Forbidden, "The request has no valid login.")
  }
  guard !self.stop.requested || stopping else { return stops_now_reply() }
  reply()
}

///|
/// The reply to a control request. It needs the secret and has no body.
async fn Site::control(
  self : Site,
  request : Request,
  reply : async () -> Reply,
  stopping~ : Bool = false,
) -> Reply {
  self.after_login(self.login.is_program(request), stopping~, () => {
    if request.has_body() {
      Reply::error(TooLarge, "The request must have no body.")
    } else {
      reply()
    }
  })
}

///|
/// Extracts `<session_id>` from `/api/agents/sessions/<session_id>/stream`.
fn parse_agent_stream_session_id(path : String) -> String? {
  let prefix = "/api/agents/sessions/"
  let suffix = "/stream"
  guard path.has_prefix(prefix) && path.has_suffix(suffix) else { return None }
  let start = prefix.length()
  let end = path.length() - suffix.length()
  if end <= start {
    return None
  }
  let encoded = path[start:end].to_owned()
  let decoded = @percent.decode(encoded) catch { _ => return None }
  if decoded.is_empty() || decoded.contains("/") {
    return None
  }
  Some(decoded)
}

///|
/// Serves the authenticated local HTTP NDJSON stream endpoint
/// `GET /api/agents/sessions/<session_id>/stream?after=<sequence>`.
async fn Site::stream_agent_session(
  self : Site,
  request : Request,
  start_stream : async () -> Unit,
  send_chunk : async (Bytes) -> Unit,
) -> Reply? {
  if !(request.method_ is Get) {
    return Some(Reply(MethodNotAllowed))
  }
  if !self.login.is_program(request) {
    self.app.record_auth_diagnostic(SessionRejected)
    return Some(Reply::error(Forbidden, "The request has no valid login."))
  }
  if self.stop.requested {
    return Some(stops_now_reply())
  }
  if request.has_body() {
    return Some(Reply::error(TooLarge, "The request must have no body."))
  }
  guard parse_agent_stream_session_id(request.path) is Some(session_id) else {
    return Some(Reply::error(NotFound, "Agent session stream path is invalid."))
  }
  let after : Int64 = match (request.query)("after") {
    None | Some("") => 0L
    Some(raw) => {
      let parsed = @string.parse_int64(raw) catch {
        _ =>
          return Some(
            Reply::error(
              BadInput,
              "Query parameter 'after' must be a non-negative integer.",
            ),
          )
      }
      if parsed < 0L {
        return Some(
          Reply::error(
            BadInput,
            "Query parameter 'after' must be a non-negative integer.",
          ),
        )
      }
      parsed
    }
  }
  let turn_id = match (request.query)("turn_id") {
    Some(raw) if !raw.is_empty() => Some(raw)
    _ => None
  }
  // The sessions of the agents belong to the operator, as `read_agent_session`.
  let actor = self.app.actor(Program) catch {
    Refusal(msg) => return Some(Reply::error(Refused, msg))
  }
  self.app.permit(actor, @app.read_agent_session.name(), null) catch {
    Refusal(msg) => return Some(Reply::error(Refused, msg))
  }
  // Verify session exists before writing HTTP 200 streaming headers.
  let store = self.app.agents.ensure_store() catch {
    Refusal(msg) => return Some(Reply::error(Refused, msg))
  }
  let existing = self.app.agents.load_session(store, session_id) catch {
    Refusal(msg) => return Some(Reply::error(Refused, msg))
  }
  if existing.version is None {
    return Some(
      Reply::error(NotFound, "Agent session '\{session_id}' was not found."),
    )
  }
  start_stream()
  self.app.agents.stream_session_events(session_id, after~, turn_id~, ev => {
    guard self.app.is_current(actor) else { raise Refusal(SIGNED_OUT) }
    let line = ev.to_json().stringify() + "\n"
    send_chunk(@utf8.encode(line))
  }) catch {
    _ => ()
  }
  None
}

///|
/// The reply to a new request after the stop.
fn stops_now_reply() -> Reply {
  let Refusal(text) = stops_now()
  Reply::error(Unavailable, text)
}
