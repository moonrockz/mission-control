///|
/// Raised when a control request to a server has no success. The text is for people.
#derive(Eq, Debug)
pub(all) suberror ServerCallError {
  /// The server does not do the command, such as `/code/nope does not exist`.
  Refused(String)
  /// The server is an earlier version that does not know this command.
  UnsupportedCommand(String)
  /// The agent session is actively owned by another live server instance.
  OwnedByOtherInstance(instance_id~ : String, message~ : String)
  /// The server did not answer, it stops now, or only a newer version can use it. The
  /// server possibly did the command.
  NotReachable(String)
  /// The answer is not correct for this version of Mission Control.
  BadReply(String)
}

///|
/// A server that runs, as another program or the server itself knows it.
pub struct RunningServer {
  priv folder : @core.InstanceFolder
  priv version : @contracts.Version
  priv port : @core.Port
  /// Each control request needs it. Debug text never shows it.
  priv secret : @core.Secret
}

///|
/// The instance of the server.
pub fn RunningServer::instance(self : RunningServer) -> @app.InstanceName {
  self.folder.name()
}

///|
/// The version of the server. It can be another version than this program has.
pub fn RunningServer::version(self : RunningServer) -> @contracts.Version {
  self.version
}

///|
/// The port of `127.0.0.1` on which the server listens.
pub fn RunningServer::port(self : RunningServer) -> @core.Port {
  self.port
}

///|
/// The address of the server, such as `http://127.0.0.1:3090`.
pub fn RunningServer::address(self : RunningServer) -> String {
  self.port.address().to_string()
}

///|
/// How long a control request waits for the answer, when the server has no work to do
/// for it.
let answer_limit : Duration = Duration(10_000)

///|
/// How long a command waits for its answer. The system can need 40 seconds to search a
/// folder on a network share that is off.
let call_limit : Duration = Duration(60_000)

///|
/// How long `stop` waits for the end of the server. The open calls have 5 seconds.
let stop_limit : Duration = Duration(10_000)

///|
/// How long a program waits before it looks again at a server, a lock or a record.
let look_delay : Duration = Duration(50)

///|
/// The number of views that are connected to the server.
pub async fn RunningServer::views(
  self : RunningServer,
) -> Int32 raise ServerCallError {
  self.views_of(self.send(Get, "/control/status", answer_limit))
}

///|
/// Total, browser, and desktop view counts reported by `/control/status`.
/// Falls back to `(total, 0, 0)` when talking to a server that only reports `views`.
async fn RunningServer::view_counts(
  self : RunningServer,
) -> (Int32, Int32, Int32) raise ServerCallError {
  let answer = self.send(Get, "/control/status", answer_limit)
  let total = self.views_of(answer)
  let (browser, desktop) = match answer.success() {
    Object(map) => {
      let b : Int32 = match map.get("browser_views") {
        Some(v) => @json.from_json(v) catch { _ => 0 }
        None => 0
      }
      let d : Int32 = match map.get("desktop_views") {
        Some(v) => @json.from_json(v) catch { _ => 0 }
        None => 0
      }
      (b, d)
    }
    _ => (0, 0)
  }
  (total, browser, desktop)
}

///|
/// Asks for a link that opens the UI, with the project when there is one. The link
/// gives access to the server for 10 minutes, so show it only to the user.
pub async fn RunningServer::link(
  self : RunningServer,
  surface : @app.Surface,
  project : @app.ProjectId?,
) -> String raise ServerCallError {
  let kind = match surface {
    Browser => "browser"
    Desktop => "desktop"
  }
  let project = match project {
    Some(id) => "&project=\{@percent.encode(id.to_string())}"
    None => ""
  }
  let path = "/control/link?surface=\{kind}\{project}"
  let answer = self.send(Post, path, answer_limit)
  // The caller opens the link, so it must be an address of the server.
  guard answer.success() is { "url": String(link), .. } &&
    link.has_prefix("\{self.address()}/") else {
    raise BadReply("The server gave no link.")
  }
  link
}

///|
/// A short-lived 8-digit access code returned by `RunningServer::code`.
#derive(Eq, Debug)
pub(all) struct IssuedAccessCode {
  code : @core.AccessCode
  expires_in_seconds : Int32
}

///|
pub extend IssuedAccessCode with Eq::{not_equal, equal}

///|
pub extend IssuedAccessCode with @debug.Debug::{to_repr}

///|
/// Requests a short-lived single-use 8-digit access code from the running server.
pub async fn RunningServer::code(
  self : RunningServer,
  surface : @app.Surface,
) -> IssuedAccessCode raise ServerCallError {
  let kind = match surface {
    Browser => "browser"
    Desktop => "desktop"
  }
  let path = "/control/code?surface=\{kind}"
  let answer = self.send(Post, path, answer_limit)
  guard answer.success()
    is {
      "code": String(code_text),
      "expires_in_seconds": Number(seconds, ..),
      ..
    } else {
    raise BadReply("The server gave no access code.")
  }
  let code = @core.AccessCode(code_text) catch {
    _ => raise BadReply("The server gave an invalid access code.")
  }
  let expires = seconds.to_int()
  if seconds < 0.0 || expires < 0 || expires.to_double() != seconds {
    raise BadReply("The server gave an invalid access code lifetime.")
  }
  { code, expires_in_seconds: expires, }
}

///|
/// Does a command of the server and gives its reply. The name is the name in the
/// contract, such as `add_project`.
pub async fn RunningServer::call_json(
  self : RunningServer,
  name : String,
  request : Json,
) -> Json raise ServerCallError {
  if name == @app.create_github_milestone.name() {
    return self
      .send(
        Post,
        "/api/planning/create-github",
        call_limit,
        body=@utf8.encode(request.stringify()),
      )
      .command_result(name)
  }
  if name == @app.setup_assist.name() || name == @app.issue_plan.name() {
    // Keep work descriptions out of the URL. Allow time for bounded probes,
    // the 40 second turn and process cleanup.
    return self
      .send(
        Post,
        if name == @app.issue_plan.name() {
          "/api/issue/plan"
        } else {
          "/api/setup/assist"
        },
        call_limit,
        body=@utf8.encode(request.stringify()),
      )
      .command_result(name)
  }
  let name = @percent.encode(name)
  let request = @percent.encode(request.stringify())
  let path = "/control/call?command=\{name}&request=\{request}"
  self.send(Post, path, call_limit).command_result(name)
}

///|
/// Retain the status before the generic transport maps a 404 to BadReply.
fn ControlAnswer::command_result(
  self : ControlAnswer,
  name : String,
) -> Json raise ServerCallError {
  if self.status == 404 &&
    (
      name == @app.query_work.name() ||
      name == @app.change_work.name() ||
      name == @app.query_mixed_work.name() ||
      name == @app.change_mixed_work.name() ||
      name == @app.query_work_projects.name() ||
      name == @app.link_work_project.name()
    ) &&
    (Some(@json.parse(self.text)) catch { _ => None })
    is Some({ "error": String(reason), .. }) &&
    !reason.is_empty() {
    raise Refused(
      "This server does not support this work command. Upgrade and restart the Mission Control server.",
    )
  }
  if self.status == 404 &&
    (
      name == @app.refresh_counterparts.name() ||
      name == @app.list_counterpart_choices.name() ||
      name == @app.preview_milestone_mapping.name() ||
      name == @app.save_milestone_mapping.name()
    ) {
    raise UnsupportedCommand(
      "This server cannot read counterparts. Upgrade and restart the Mission Control server.",
    )
  }
  self.success()
}

///|
/// Reply from `RunningServer::post_tool_json` against `POST /api/tools/*`.
#derive(Eq, Debug)
pub(all) enum ToolHttpReply {
  /// Structured JSON response from `/api/tools/*` (HTTP 200 or structured
  /// `ToolError` envelope on 400/404/413/422/500).
  JsonReply(status~ : Int32, body~ : Json)
  /// Plain non-tool HTTP 404 returned by an older running server that does not
  /// implement `/api/tools/*`.
  OlderServerUnsupported
}

///|
pub extend ToolHttpReply with Eq::{equal, not_equal}

///|
pub extend ToolHttpReply with @debug.Debug::{to_repr}

///|
/// Sends an authenticated JSON POST request to a `/api/tools/*` endpoint on
/// the running server, distinguishing an older server's plain 404 from a
/// structured `ToolError` JSON 404 (`UnknownTool`).
pub async fn RunningServer::post_tool_json(
  self : RunningServer,
  path : String,
  body : Json,
) -> ToolHttpReply raise ServerCallError {
  let payload = @utf8.encode(body.stringify())
  let late = NotReachable(
    "The server did not answer in \{call_limit.to_text()}.",
  )
  let answer : ControlAnswer = @async.with_timeout(
    call_limit.millis(),
    error=late,
    () => {
      let client = @http.Client(self.address(), headers={
        "X-Mission-Control-Secret": self.secret.to_text(),
      })
      defer client.close()
      let response = client.post(path, payload, extra_headers={
        "Content-Type": "application/json",
        "Content-Length": payload.length().to_string(),
        "Connection": "close",
      })
      {
        status: response.code,
        text: @utf8.decode_lossy(client.read_all().binary()),
      }
    },
  ) catch {
    NotReachable(_) as error => raise error
    @os_error.OSError(_) as error => raise NotReachable(reason_of(error))
    @http.HttpProtocolError::BadRequest
    | @http.HttpProtocolError::HttpVersionNotSupported(_)
    | @http.HttpProtocolError::NotImplemented =>
      raise BadReply("The answer is not HTTP.")
    _ => raise NotReachable("The connection ended before the answer.")
  }
  if answer.status == 403 {
    raise NotReachable("Another server has the port now.")
  }
  if answer.status == 503 {
    raise NotReachable("The server stops now.")
  }
  let parsed = Some(@json.parse(answer.text)) catch { _ => None }
  if answer.status == 404 {
    match parsed {
      Some({ "ok": False, "error": { "code": String(_), .. }, .. } as json) =>
        return JsonReply(status=404, body=json)
      _ => return OlderServerUnsupported
    }
  }
  match parsed {
    Some(json) => JsonReply(status=answer.status, body=json)
    None =>
      raise BadReply(
        "The tool endpoint answered with non-JSON status \{answer.status}.",
      )
  }
}

///|
/// Sends a hosted-turn-token authenticated JSON POST request to a validated
/// loopback `/api/tools/*` endpoint using `X-Mission-Control-Tool-Token`
/// (SEC-1, MCP-1).
pub async fn post_hosted_tool_json(
  server_url : @app.LoopbackServerUrl,
  token : String,
  path : String,
  body : Json,
) -> ToolHttpReply raise ServerCallError {
  let base_url = server_url.to_string()
  let payload = @utf8.encode(body.stringify())
  let late = NotReachable(
    "The server did not answer in \{call_limit.to_text()}.",
  )
  let answer : ControlAnswer = @async.with_timeout(
    call_limit.millis(),
    error=late,
    () => {
      let client = @http.Client(base_url, headers={
        "X-Mission-Control-Tool-Token": token,
      })
      defer client.close()
      let response = client.post(path, payload, extra_headers={
        "Content-Type": "application/json",
        "Content-Length": payload.length().to_string(),
        "Connection": "close",
      })
      {
        status: response.code,
        text: @utf8.decode_lossy(client.read_all().binary()),
      }
    },
  ) catch {
    NotReachable(_) as error => raise error
    @os_error.OSError(_) as error => raise NotReachable(reason_of(error))
    @http.HttpProtocolError::BadRequest
    | @http.HttpProtocolError::HttpVersionNotSupported(_)
    | @http.HttpProtocolError::NotImplemented =>
      raise BadReply("The answer is not HTTP.")
    _ => raise NotReachable("The connection ended before the answer.")
  }
  if answer.status == 403 {
    raise Refused("Hosted turn tool token is invalid or expired.")
  }
  if answer.status == 503 {
    raise NotReachable("The server stops now.")
  }
  let parsed = Some(@json.parse(answer.text)) catch { _ => None }
  if answer.status == 404 {
    match parsed {
      Some({ "ok": False, "error": { "code": String(_), .. }, .. } as json) =>
        return JsonReply(status=404, body=json)
      _ => return OlderServerUnsupported
    }
  }
  match parsed {
    Some(json) => JsonReply(status=answer.status, body=json)
    None =>
      raise BadReply(
        "The tool endpoint answered with non-JSON status \{answer.status}.",
      )
  }
}

///|
/// Does a command of the contract, such as `@app.add_project`, and gives its reply.
pub async fn[Req : ToJson, Res : @json.FromJson] RunningServer::call(
  self : RunningServer,
  command : @proton_contract.Command[Req, Res],
  request : Req,
) -> Res raise ServerCallError {
  let name = command.name()
  let reply = self.call_json(name, request.to_json())
  @json.from_json(reply) catch {
    _ => raise BadReply("The reply to \{name} has another form.")
  }
}

///|
/// Streams cursor-ordered committed `AgentSessionEvent` records from the
/// server's authenticated local HTTP NDJSON endpoint
/// `GET /api/agents/sessions/<session_id>/stream?after=<after>`.
pub async fn RunningServer::stream_agent_session(
  self : RunningServer,
  session_id : String,
  after~ : Int64,
  turn_id~ : String? = None,
  on_event : async (@app.AgentSessionEvent) -> Unit noraise,
) -> Unit raise ServerCallError {
  let encoded_id = @percent.encode(session_id)
  let turn_query = match turn_id {
    Some(tid) => "&turn_id=\{@percent.encode(tid)}"
    None => ""
  }
  let path = "/api/agents/sessions/\{encoded_id}/stream?after=\{after}\{turn_query}"
  let client = @http.Client(self.address(), headers={
    "X-Mission-Control-Secret": self.secret.to_text(),
  }) catch {
    @os_error.OSError(_) as error => raise NotReachable(reason_of(error))
    _ => raise NotReachable("Could not connect to agent session stream.")
  }
  defer client.close()
  client.request(Get, path) catch {
    _ => raise NotReachable("Failed to send agent stream request.")
  }
  let response = client.end_request() catch {
    _ =>
      raise NotReachable("The connection ended before stream headers arrived.")
  }
  if response.code != 200 {
    let body = @utf8.decode_lossy(client.read_all().binary()) catch { _ => "" }
    let msg = match (@json.parse(body) catch { _ => Json::null() }) {
      { "error": String(text), .. } => text
      _ => "Agent stream returned HTTP \{response.code}."
    }
    if response.code == 404 || response.code == 422 || response.code == 400 {
      raise Refused(msg)
    }
    raise NotReachable(msg)
  }
  for ;; {
    let maybe_line = client.read_until("\n") catch {
      _ => raise NotReachable("The agent stream connection ended unexpectedly.")
    }
    match maybe_line {
      None => break
      Some(raw_line) => {
        let trimmed = raw_line.trim().to_owned()
        if trimmed.is_empty() {
          continue
        }
        let parsed = @json.parse(trimmed) catch {
          _ => raise BadReply("Invalid JSON line in agent session stream.")
        }
        let event : @app.AgentSessionEvent = @json.from_json(parsed) catch {
          _ => raise BadReply("Unexpected agent session event shape in stream.")
        }
        on_event(event)
      }
    }
  }
}

///|
/// Stops the server, and returns when it has ended. A new server of the instance can
/// then start on the same port, and this function does not wait for that one.
///
/// This needs 10 seconds at most, and raises `NotReachable` when the server did not end.
/// A server that ended before is no failure.
pub async fn RunningServer::stop(
  self : RunningServer,
) -> Unit raise ServerCallError {
  self.stop_in(stop_limit)
}

///|
/// Stops the server in a limited time.
async fn RunningServer::stop_in(
  self : RunningServer,
  limit : Duration,
) -> Unit raise ServerCallError {
  let end = limit.after(@async.now())
  // A server that ended gets no request. Another program can have its port.
  guard !self.has_ended() else { return }
  let failure = try self.send(Post, "/control/stop", limit).success() catch {
    // The server can end before the answer comes, and then another program can answer.
    // So no answer says that the server still runs.
    error => error
  } noraise {
    _ => NotReachable("The server did not end in \{limit.to_text()}.")
  }
  while !self.has_ended() {
    guard @async.now() < end else { raise failure }
    @async.sleep(look_delay.millis())
  }
}

///|
/// True when the server has ended: no process has the lock of the instance, or another
/// process wrote the record. Only the process with the lock writes it. The lock is not
/// sufficient, because another program can start a new server between two looks.
async fn RunningServer::has_ended(self : RunningServer) -> Bool noraise {
  let is_free = lock_is_free(self.folder) catch { _ => false }
  is_free ||
  (match read_record(self.folder) {
    Known(Running(secret~, ..)) => secret != self.secret
    Known(Failed(..)) | Newer(_) => true
    NoRecord => false
  })
}

///|
/// The number of views in an answer to `GET /control/status`. Raises when the program
/// that answered is not the server.
fn RunningServer::views_of(
  self : RunningServer,
  answer : ControlAnswer,
) -> Int32 raise ServerCallError {
  let other = BadReply("Another program has the port \{self.port.to_int()}.")
  guard answer.success()
    is {
      "app": String("mission-control"),
      "instance": String(instance),
      "views": views,
      ..
    } &&
    instance == self.instance().to_string() else {
    raise other
  }
  @json.from_json(views) catch {
    _ => raise other
  }
}

///|
/// The answer to a control request.
priv struct ControlAnswer {
  status : Int32
  text : String
}

///|
/// Sends a control request. The secret goes to the port of the server on this machine
/// only. Raises `NotReachable` when no complete answer comes in the limit.
async fn RunningServer::send(
  self : RunningServer,
  method_ : @http.RequestMethod,
  path : String,
  limit : Duration,
  body? : Bytes,
) -> ControlAnswer raise ServerCallError {
  let late = NotReachable("The server did not answer in \{limit.to_text()}.")
  @async.with_timeout(limit.millis(), error=late, () => {
    let client = @http.Client(self.address(), headers={
      "X-Mission-Control-Secret": self.secret.to_text(),
    })
    defer client.close()
    let status = match body {
      Some(payload) =>
        client.post(path, payload, extra_headers={
          "Content-Type": "application/json",
          "Content-Length": payload.length().to_string(),
          "Connection": "close",
        }).code
      None => {
        client.request(method_, path)
        client.end_request().code
      }
    }
    { status, text: @utf8.decode_lossy(client.read_all().binary()), }
  }) catch {
    NotReachable(_) as error => raise error
    @os_error.OSError(_) as error => raise NotReachable(reason_of(error))
    @http.HttpProtocolError::BadRequest
    | @http.HttpProtocolError::HttpVersionNotSupported(_)
    | @http.HttpProtocolError::NotImplemented =>
      raise BadReply("The answer is not HTTP.")
    _ => raise NotReachable("The connection ended before the answer.")
  }
}

///|
/// The JSON of an answer with success, or the error that the status and the text say.
fn ControlAnswer::success(self : ControlAnswer) -> Json raise ServerCallError {
  let json = Some(@json.parse(self.text)) catch { _ => None }
  let text = match json {
    Some({ "error": String(text), .. }) if !text.is_empty() => Some(text)
    _ => None
  }
  match (self.status, json) {
    (200 | 202, Some(json)) => json
    (200 | 202, None) => raise BadReply("The answer is not JSON.")
    (
      422,
      Some(
        {
          "code": String("owned_by_other_instance"),
          "owner": String(owner),
          ..
        },
      ),
    ) =>
      raise OwnedByOtherInstance(
        instance_id=owner,
        message=text.unwrap_or(
          "The session is owned by running instance '\{owner}'.",
        ),
      )
    (422, _) => raise Refused(text.unwrap_or("The server refused the command."))
    (503, _) => raise NotReachable(text.unwrap_or("The server stops now."))
    // A server of Mission Control that started later, or of another instance.
    (403, _) => raise NotReachable("Another server has the port now.")
    (status, _) => {
      let answer = "The server answered with the status \{status}."
      raise BadReply(
        match text {
          Some(text) => "\{answer} \{text}"
          None => answer
        },
      )
    }
  }
}

///|
pub extend ServerCallError with Eq::{not_equal, equal}

///|
pub extend ServerCallError with @debug.Debug::{to_repr}
