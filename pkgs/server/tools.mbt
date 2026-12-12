// Front-door HTTP handlers for `POST /api/tools/list`, `POST /api/tools/describe`,
// and `POST /api/tools/call` dispatching through `Site::call` / `App::call` (SRV-1).

///|
/// Maps a `ToolErrorCode` to its canonical server `Status`.
fn tool_status_of(code : @app.ToolErrorCode) -> Status {
  match code {
    UnknownTool => NotFound
    ValidationError | WorkspaceRequired => BadInput
    PayloadTooLarge => TooLarge
    ToolNotExposed | PolicyDenied | WorkspaceMismatch | Refusal => Refused
    InternalError => InternalError
  }
}

///|
/// Builds a structured `ToolCallReply::Err` HTTP reply with canonical status.
fn tool_error_reply(tool~ : String = "", error : @app.ToolError) -> Reply {
  Reply::json(
    tool_status_of(error.code),
    @app.ToolCallReply::Err(tool~, error~).to_json(),
  )
}

///|
/// Authenticates a `/api/tools/*` request BEFORE any request body bytes are read,
/// deriving the caller surface solely from the authenticated credential.
/// Accepts either `X-Mission-Control-Secret` (`ExternalCaller`) or a live
/// turn-scoped `X-Mission-Control-Tool-Token` (`HostedCaller`, accepted only
/// on `/api/tools/*`).
fn Site::authenticate_tool(
  self : Site,
  request : Request,
) -> @core.ToolCallerSurface? {
  if self.login.is_program(request) {
    return Some(ExternalCaller)
  }
  if (request.header)("X-Mission-Control-Tool-Token") is Some(raw) {
    match self.login.tool_tokens.authenticate(raw, consume_call=false) {
      Authenticated(surface) => return Some(surface)
      CallLimitExceeded(..) | InvalidToken => ()
    }
  }
  self.app.record_auth_diagnostic(SessionRejected)
  None
}

///|
/// Handles an already same-site-checked and authenticated `POST /api/tools/*`
/// request with its bounded JSON request body.
async fn Site::handle_tool_request(
  self : Site,
  request : Request,
  caller : @core.ToolCallerSurface,
  body : Bytes,
) -> Reply {
  guard !self.stop.requested else { return stops_now_reply() }
  let raw_text = @utf8.decode(body) catch {
    _ =>
      return tool_error_reply(
        @app.ToolError(ValidationError, "Request body must be valid UTF-8."),
      )
  }
  let trimmed = raw_text.trim().to_owned()
  let parsed_json : Json = if trimmed.is_empty() {
    Json::object({})
  } else {
    if @app.json_text_exceeds_depth(trimmed, @core.max_tool_json_depth) {
      return tool_error_reply(
        @app.ToolError(
          PayloadTooLarge,
          "JSON nesting depth exceeded the limit of \{@core.max_tool_json_depth}.",
        ),
      )
    }
    @json.parse(trimmed) catch {
      err =>
        return tool_error_reply(
          @app.ToolError(ValidationError, "Invalid JSON request body: \{err}"),
        )
    }
  }
  match request.path {
    "/api/tools/list" => {
      let req : @app.ToolListRequest = @json.from_json(parsed_json) catch {
        err =>
          return tool_error_reply(
            @app.ToolError(ValidationError, "Invalid tool list request: \{err}"),
          )
      }
      let reply = @core.list_tools_for_caller(caller, req)
      Reply::json(Success, reply.to_json())
    }
    "/api/tools/describe" => {
      let req : @app.ToolDescribeRequest = @json.from_json(parsed_json) catch {
        err =>
          return tool_error_reply(
            @app.ToolError(
              ValidationError,
              "Invalid tool describe request: \{err}",
            ),
          )
      }
      match @core.describe_tool_for_caller(caller, req) {
        Ok(desc) => Reply::json(Success, desc.to_json())
        Err(err) => tool_error_reply(tool=req.tool, err)
      }
    }
    "/api/tools/call" => {
      let req : @app.ToolCallRequest = @json.from_json(parsed_json) catch {
        err =>
          return tool_error_reply(
            @app.ToolError(ValidationError, "Invalid tool call request: \{err}"),
          )
      }
      if caller is HostedCaller(..) {
        match (request.header)("X-Mission-Control-Tool-Token") {
          Some(raw) =>
            match self.login.tool_tokens.authenticate(raw, consume_call=true) {
              Authenticated(_) => ()
              CallLimitExceeded(session_id~, turn_id~) => {
                (self.log)(
                  "Hosted turn \{session_id.as_string()}/\{turn_id.as_string()} exceeded tool call limit (\{max_hosted_tool_calls_per_turn}).",
                )
                return tool_error_reply(
                  tool=req.tool,
                  @app.ToolError(
                    PolicyDenied,
                    "Hosted turn tool call limit (\{max_hosted_tool_calls_per_turn}) exceeded.",
                  ),
                )
              }
              InvalidToken =>
                return Reply::error(
                  Forbidden,
                  "The request has no valid login.",
                )
            }
          None =>
            return Reply::error(Forbidden, "The request has no valid login.")
        }
      }
      match @core.prepare_tool_call(caller, req) {
        Err(err) => tool_error_reply(tool=req.tool, err)
        Ok(prepared) =>
          try self.call(prepared.command_name, prepared.wire_request) catch {
            Refusal(text) | AgentOwnedByOtherInstance(message=text, ..) =>
              tool_error_reply(
                tool=prepared.command_name,
                @app.ToolError(Refusal, text),
              )
            BadRequest(text) =>
              tool_error_reply(
                tool=prepared.command_name,
                @app.ToolError(ValidationError, text),
              )
            UnknownCommand(_) =>
              tool_error_reply(
                tool=prepared.command_name,
                @app.ToolError(
                  UnknownTool,
                  "Unknown tool '\{prepared.command_name}'.",
                ),
              )
            error => {
              (self.log)(
                "Tool call '\{prepared.command_name}' failed: \{reason_of(error)}",
              )
              tool_error_reply(
                tool=prepared.command_name,
                @app.ToolError(
                  InternalError,
                  "The tool invocation failed unexpectedly.",
                ),
              )
            }
          } noraise {
            result =>
              Reply::json(
                Success,
                @app.ToolCallReply::Ok(tool=prepared.command_name, result~).to_json(),
              )
          }
      }
    }
    _ => Reply(NotFound)
  }
}
