// Opt-in stdio-to-loopback MCP adapter command (`mission-control mcp`, MCP-1).

///|
/// Transport backend used by one `mission-control mcp` session to forward
/// tool operations to `POST /api/tools/*`.
priv enum McpBackend {
  /// Connects via the running server's secret (`RunningServer::post_tool_json`).
  InstanceServer(ServerInfo, String)
  /// Connects directly to a validated loopback server URL using a hosted
  /// turn-scoped `X-Mission-Control-Tool-Token`.
  HostedLoopback(server_url~ : @app.LoopbackServerUrl, token~ : String)
}

///|
fn mcp_launch_failure_text(err : LaunchFailure) -> String {
  match err {
    Refused(text)
    | UnsupportedCommand(text)
    | NotReachable(text)
    | Ended(text)
    | NoRuntime(text) => text
    OwnedByOtherInstance(message~, ..) => message
    NotStarted(reason~, ..) => reason
    PortInUse(port) => "Port \{port.to_int()} is already in use."
    AlreadyRunning(_) => "Server is already running."
    NoBaseFolder(_) => "No base folder is configured."
    NotReadable(path~, reason~) => "Cannot read \{path}: \{reason}"
    DesktopMissing(..) => "Desktop app is not installed."
    DesktopNotStarted(reason~, ..) => reason
  }
}

///|
async fn mcp_post_json(
  host : Host,
  backend : McpBackend,
  path : String,
  body : Json,
) -> ToolPostReply raise LaunchFailure {
  match backend {
    InstanceServer(server, _) =>
      host.launcher.post_tool_json(server, path, body)
    HostedLoopback(server_url~, token~) =>
      host.launcher.post_hosted_tool_json(server_url~, token~, path~, body~)
  }
}

///|
fn mcp_decode_error(
  id : Json,
  tool~ : String = "",
  status : Int32,
  body : Json,
) -> Json {
  let parsed : @app.ToolCallReply? = Some(@json.from_json(body)) catch {
    _ => None
  }
  match parsed {
    Some(Err(tool=t, error~)) => mcp_tool_error_result(id, tool=t, error)
    _ =>
      mcp_tool_error_result(
        id,
        tool~,
        @app.ToolError(
          InternalError,
          "Tool endpoint returned unexpected HTTP \{status}: \{body.stringify()}",
        ),
      )
  }
}

///|
fn mcp_older_server_error(id : Json, backend : McpBackend) -> Json {
  let msg = match backend {
    InstanceServer(server, instance_opt) =>
      older_server_tool_guidance(server, instance_opt)
    HostedLoopback(..) =>
      "The running server does not support /api/tools/* required by mission-control mcp."
  }
  mcp_tool_error_result(id, @app.ToolError(InternalError, msg))
}

///|
async fn mcp_dispatch_action(
  host : Host,
  backend : McpBackend,
  opts : McpServerOptions,
  action : McpAction,
) -> Json? noraise {
  match action {
    NoReply => None
    Reply(frame) => Some(frame)
    NeedToolList(id~, allow_writes~) => {
      let wire_req : @app.ToolListRequest = {
        allow_writes,
        namespace_filter: None,
        tag: None,
      }
      let reply = mcp_post_json(
        host,
        backend,
        "/api/tools/list",
        wire_req.to_json(),
      ) catch {
        err =>
          return Some(
            mcp_jsonrpc_error(
              id,
              -32603,
              "Tool list failed: \{mcp_launch_failure_text(err)}",
            ),
          )
      }
      match reply {
        OlderServerUnsupported =>
          Some(
            mcp_jsonrpc_error(
              id, -32603, "Running server does not support /api/tools/*.",
            ),
          )
        JsonReply(status=200, body~) => {
          let decoded : @app.ToolListReply = @json.from_json(body) catch {
            err =>
              return Some(
                mcp_jsonrpc_error(
                  id,
                  -32603,
                  "Could not decode tool list reply: \{err}",
                ),
              )
          }
          Some(mcp_format_tool_list_reply(id, decoded, hosted=opts.hosted_mode))
        }
        JsonReply(status~, body~) =>
          Some(
            mcp_jsonrpc_error(
              id,
              -32603,
              "Tool list failed with HTTP \{status}: \{body.stringify()}",
            ),
          )
      }
    }
    NeedToolSearch(id~, query~, namespace_filter~, tag~, allow_writes~) => {
      let wire_req : @app.ToolListRequest = {
        allow_writes,
        namespace_filter,
        tag,
      }
      let reply = mcp_post_json(
        host,
        backend,
        "/api/tools/list",
        wire_req.to_json(),
      ) catch {
        err =>
          return Some(
            mcp_tool_error_result(
              id,
              tool="mc_tool_search",
              @app.ToolError(InternalError, mcp_launch_failure_text(err)),
            ),
          )
      }
      match reply {
        OlderServerUnsupported => Some(mcp_older_server_error(id, backend))
        JsonReply(status=200, body~) => {
          let decoded : @app.ToolListReply = @json.from_json(body) catch {
            err =>
              return Some(
                mcp_tool_error_result(
                  id,
                  tool="mc_tool_search",
                  @app.ToolError(
                    InternalError,
                    "Could not decode tool list reply: \{err}",
                  ),
                ),
              )
          }
          Some(mcp_format_tool_search_reply(id, decoded, query))
        }
        JsonReply(status~, body~) =>
          Some(mcp_decode_error(id, tool="mc_tool_search", status, body))
      }
    }
    NeedToolDescribe(id~, tool~, schema~) => {
      let wire_req : @app.ToolDescribeRequest = {
        tool,
        format: schema,
        workspace: None,
      }
      let reply = mcp_post_json(
        host,
        backend,
        "/api/tools/describe",
        wire_req.to_json(),
      ) catch {
        err =>
          return Some(
            mcp_tool_error_result(
              id,
              tool~,
              @app.ToolError(InternalError, mcp_launch_failure_text(err)),
            ),
          )
      }
      match reply {
        OlderServerUnsupported => Some(mcp_older_server_error(id, backend))
        JsonReply(status=200, body~) => {
          let decoded : @app.ToolDescription = @json.from_json(body) catch {
            err =>
              return Some(
                mcp_tool_error_result(
                  id,
                  tool~,
                  @app.ToolError(
                    InternalError,
                    "Could not decode tool describe reply: \{err}",
                  ),
                ),
              )
          }
          Some(mcp_format_tool_describe_reply(id, decoded))
        }
        JsonReply(status~, body~) =>
          Some(mcp_decode_error(id, tool~, status, body))
      }
    }
    NeedToolCall(id~, tool~, arguments~, allow_writes~, workspace~) => {
      let wire_req : @app.ToolCallRequest = {
        tool,
        arguments,
        allow_writes,
        workspace,
      }
      let reply = mcp_post_json(
        host,
        backend,
        "/api/tools/call",
        wire_req.to_json(),
      ) catch {
        err =>
          return Some(
            mcp_tool_error_result(
              id,
              tool~,
              @app.ToolError(InternalError, mcp_launch_failure_text(err)),
            ),
          )
      }
      match reply {
        OlderServerUnsupported => Some(mcp_older_server_error(id, backend))
        JsonReply(status=200, body~) => {
          let decoded : @app.ToolCallReply = @json.from_json(body) catch {
            err =>
              return Some(
                mcp_tool_error_result(
                  id,
                  tool~,
                  @app.ToolError(
                    InternalError,
                    "Could not decode tool call reply: \{err}",
                  ),
                ),
              )
          }
          Some(mcp_format_tool_call_reply(id, decoded))
        }
        JsonReply(status~, body~) =>
          Some(mcp_decode_error(id, tool~, status, body))
      }
    }
  }
}

///|
/// Runs `mission-control mcp`, serving newline-delimited JSON-RPC 2.0 MCP
/// frames strictly on stdout and writing diagnostics strictly to stderr.
async fn mcp_serve(
  host : Host,
  req : @request.McpRequest,
) -> Outcome raise @request.UsageError {
  let (backend, workspace, hosted_mode, server_version) : (
    McpBackend,
    @app.WorkspaceRef?,
    Bool,
    String,
  ) = match (req.hosted_token_env, req.server_url) {
    (Some(env_name), Some(raw_url)) => {
      let parsed_url = @app.LoopbackServerUrl(raw_url) catch {
        _ =>
          return {
            lines: [
              Stderr(
                "mission-control: --server-url '\{raw_url}' must be a loopback address (http://127.0.0.1:<port> or http://[::1]:<port>).",
              ),
            ],
            exit: ExitCode::failure(),
          }
      }
      guard host.env_vars.get(env_name) is Some(tok) && !tok.trim().is_empty() else {
        return {
          lines: [
            Stderr(
              "mission-control: hosted MCP token environment variable '\{env_name}' is not set or empty.",
            ),
          ],
          exit: ExitCode::failure(),
        }
      }
      (
        HostedLoopback(server_url=parsed_url, token=tok.trim().to_owned()),
        None,
        true,
        @contracts.version().to_string(),
      )
    }
    _ => {
      let command = ProjectCommand::of(host, {
        instance: req.instance,
        format: Text,
      })
      let server = command.server() catch {
        failure => return command.launch_failure(failure)
      }
      let ws_res = resolve_tool_workspace_ref(host, server, req.workspace) catch {
        failure => return command.launch_failure(failure)
      }
      let ws = match ws_res {
        Ok(found) => found
        Err(msg) =>
          return {
            lines: [Stderr("mission-control: \{msg}")],
            exit: ExitCode::failure(),
          }
      }
      (
        InstanceServer(server, command.selection.option),
        ws,
        false,
        server.version.to_string(),
      )
    }
  }
  let opts : McpServerOptions = {
    allow_writes: req.allow_writes,
    progressive: req.progressive,
    hosted_mode,
    workspace,
    server_version,
  }
  match host.read_stdin_line {
    Some(read_line) => {
      for ;; {
        let next = read_line() catch { _ => None }
        match next {
          None => break
          Some(Oversized) =>
            (host.write)(
              Stdout(
                mcp_jsonrpc_error(
                  Json::null(),
                  -32700,
                  "JSON-RPC frame exceeds 1 MiB limit.",
                ).stringify(),
              ),
            )
          Some(Line(line)) => {
            let action = mcp_parse_and_route_line(line, opts)
            match mcp_dispatch_action(host, backend, opts, action) {
              Some(frame) => (host.write)(Stdout(frame.stringify()))
              None => ()
            }
          }
        }
      }
      { lines: [], exit: ExitCode::success(), }
    }
    None => {
      let all = (host.read_stdin)() catch { _ => "" }
      let out_lines : Array[Out] = []
      for raw_part in all.split("\n") {
        let mut line = raw_part.to_owned()
        if line.has_suffix("\r") {
          line = line[:line.length() - 1].to_owned()
        }
        let action = mcp_parse_and_route_line(line, opts)
        match mcp_dispatch_action(host, backend, opts, action) {
          Some(frame) => out_lines.push(Stdout(frame.stringify()))
          None => ()
        }
      }
      { lines: out_lines, exit: ExitCode::success(), }
    }
  }
}
