// Non-MCP CLI Tool Mode: `mission-control tool list|describe|call` (CLI-1).

///|
fn older_server_tool_guidance(
  server : ServerInfo,
  instance_opt : String,
) -> String {
  "the running server (version \{server.version.to_string()}) does not support /api/tools/* required by CLI version \{@contracts.version().to_string()}. Stop the older server with 'mission-control stop\{instance_opt}' and retry."
}

///|
fn fail_tool_with_exit(
  writer : Writer,
  message : String,
  exit : ExitCode,
) -> Outcome {
  writer.logger.error("{Failure}", [message])
  match writer.format {
    Jsonl =>
      writer.lines.push(
        Stdout(
          @output.Line::Line(
            Error({ message, path: None, partial_sync_failure: None, }),
          ).to_text(),
        ),
      )
    Text => writer.message("mission-control: \{message}")
  }
  { lines: writer.lines, exit, }
}

///|
fn fail_tool_error(writer : Writer, error : @app.ToolError) -> Outcome {
  let field_suffix = match error.field {
    Some(f) if !f.is_empty() => " (field: \{f})"
    _ => ""
  }
  let message = "[\{error.code.wire_name()}] \{error.message}\{field_suffix}"
  let exit = if error.code.cli_exit_code() == 2 {
    ExitCode::usage()
  } else {
    ExitCode::failure()
  }
  fail_tool_with_exit(writer, message, exit)
}

///|
fn decode_tool_error_or_fail(
  writer : Writer,
  status : Int32,
  body : Json,
) -> Outcome {
  let parsed : @app.ToolCallReply? = Some(@json.from_json(body)) catch {
    _ => None
  }
  match parsed {
    Some(Err(error~, ..)) => fail_tool_error(writer, error)
    _ =>
      fail_tool_with_exit(
        writer,
        "tool endpoint returned unexpected HTTP \{status}: \{body.stringify()}",
        ExitCode::failure(),
      )
  }
}

///|
async fn resolve_tool_workspace_ref(
  host : Host,
  server : ServerInfo,
  explicit_workspace : String?,
) -> Result[@app.WorkspaceRef?, String] raise LaunchFailure {
  let projects = host.call(server, @app.list_projects, @proton_contract.EmptyRequest::{
  })
  match explicit_workspace {
    Some(raw_target) => {
      let target = raw_target.trim().to_owned()
      let platform = host.path_platform()
      let target_folder = match workspace_folder(target, platform) {
        Some(f) => Some((host.real_folder)(f))
        None => None
      }
      let mut best_contained : (@app.WorkspaceRef, Int32)? = None
      for project in projects {
        let ws_state = host.call(server, @app.list_workspaces, project.id)
        guard ws_state is Populated(set) else { continue }
        for ws in set.workspaces() {
          let ws_ref : @app.WorkspaceRef = {
            project: project.id,
            workspace: ws.id,
          }
          if ws.id.to_string() == target ||
            ws.id.short_id() == target ||
            ws.name.to_string() == target ||
            ws.path == target {
            return Ok(Some(ws_ref))
          }
          if target_folder is Some(tf) &&
            workspace_folder(ws.path, platform) is Some(ws_f) {
            let real_ws = (host.real_folder)(ws_f)
            if real_ws == tf {
              return Ok(Some(ws_ref))
            }
            if real_ws.contains(tf) {
              let depth = real_ws.to_string().length()
              match best_contained {
                None => best_contained = Some((ws_ref, depth))
                Some((_, best_depth)) if depth > best_depth =>
                  best_contained = Some((ws_ref, depth))
                _ => ()
              }
            }
          }
        }
      }
      match best_contained {
        Some((ws_ref, _)) => Ok(Some(ws_ref))
        None => Err("no registered workspace matches '\{target}'")
      }
    }
    None =>
      match host.current_project_workspaces(server, projects) {
        Some((project, Populated(set))) => {
          let chosen = match host.working_folder() {
            Some(raw_cwd) => {
              let cwd = (host.real_folder)(raw_cwd)
              match nearest_workspace_in_set(set, cwd) {
                Some((ws, _)) => ws.id
                None => set.default_id()
              }
            }
            None => set.default_id()
          }
          Ok(Some({ project: project.id, workspace: chosen, }))
        }
        _ => Ok(None)
      }
  }
}

///|
/// `mission-control tool list [--tag TAG] [--namespace NS] [--allow-writes] [--format text|jsonl]`.
async fn tool_list(
  host : Host,
  req : @request.ToolListRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, req.instance)
  let server = command.server() catch {
    failure => return command.launch_failure(failure)
  }
  let wire_req : @app.ToolListRequest = {
    allow_writes: req.allow_writes,
    namespace_filter: req.namespace_filter,
    tag: req.tag,
  }
  let reply = host.launcher.post_tool_json(
    server,
    "/api/tools/list",
    wire_req.to_json(),
  ) catch {
    failure => return command.launch_failure(failure)
  }
  match reply {
    OlderServerUnsupported =>
      fail_tool_with_exit(
        command.writer,
        older_server_tool_guidance(server, command.selection.option),
        ExitCode::failure(),
      )
    JsonReply(status=200, body~) => {
      let decoded : @app.ToolListReply = @json.from_json(body) catch {
        err =>
          return fail_tool_with_exit(
            command.writer,
            "could not decode tool list reply: \{err}",
            ExitCode::failure(),
          )
      }
      match command.writer.format {
        Jsonl =>
          for summary in decoded.tools {
            command.writer.record(ToolSummary(summary), summary.id)
          }
        Text =>
          if decoded.tools.is_empty() {
            command.writer.lines.push(Stdout("No matching tools."))
          } else {
            let rows : Array[Array[String]] = [
              ["ID", "EFFECT", "SCOPE", "NAMESPACE", "DESCRIPTION"],
            ]
            for s in decoded.tools {
              rows.push([
                s.id,
                s.effect.wire_name(),
                s.scope.wire_name(),
                s.namespace_name,
                s.description,
              ])
            }
            for line in columns(rows) {
              command.writer.lines.push(Stdout(line))
            }
          }
      }
      { lines: command.writer.lines, exit: ExitCode::success(), }
    }
    JsonReply(status~, body~) =>
      decode_tool_error_or_fail(command.writer, status, body)
  }
}

///|
/// `mission-control tool describe <id> [--schema json|ts] [--format text|jsonl]`.
async fn tool_describe(
  host : Host,
  req : @request.ToolDescribeRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, req.instance)
  let server = command.server() catch {
    failure => return command.launch_failure(failure)
  }
  let wire_req : @app.ToolDescribeRequest = {
    tool: req.tool,
    format: req.schema,
    workspace: None,
  }
  let reply = host.launcher.post_tool_json(
    server,
    "/api/tools/describe",
    wire_req.to_json(),
  ) catch {
    failure => return command.launch_failure(failure)
  }
  match reply {
    OlderServerUnsupported =>
      fail_tool_with_exit(
        command.writer,
        older_server_tool_guidance(server, command.selection.option),
        ExitCode::failure(),
      )
    JsonReply(status=200, body~) => {
      let desc : @app.ToolDescription = @json.from_json(body) catch {
        err =>
          return fail_tool_with_exit(
            command.writer,
            "could not decode tool description reply: \{err}",
            ExitCode::failure(),
          )
      }
      match command.writer.format {
        Jsonl => command.writer.record(ToolDescription(desc), desc.id)
        Text =>
          match desc.format {
            JsonSchema =>
              match desc.json_schema {
                Some(schema) =>
                  command.writer.lines.push(Stdout(schema.stringify(indent=2)))
                None => command.writer.lines.push(Stdout("{}"))
              }
            TypeScript =>
              match desc.typescript_decl {
                Some(ts) => command.writer.lines.push(Stdout(ts))
                None => ()
              }
          }
      }
      { lines: command.writer.lines, exit: ExitCode::success(), }
    }
    JsonReply(status~, body~) =>
      decode_tool_error_or_fail(command.writer, status, body)
  }
}

///|
/// `mission-control tool call <id> [--json-arg JSON | --stdin] [--workspace WS] [--allow-writes] [--format text|jsonl]`.
async fn tool_call(
  host : Host,
  req : @request.ToolCallRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, req.instance)
  let raw_args = if req.stdin {
    (host.read_stdin)() catch {
      err =>
        return fail_tool_with_exit(
          command.writer,
          "failed to read arguments from standard input: \{err}",
          ExitCode::failure(),
        )
    }
  } else {
    match req.json_arg {
      Some(raw) => raw
      None => "{}"
    }
  }
  let trimmed = raw_args.trim().to_owned()
  let parsed_args : Json = if trimmed.is_empty() {
    Json::object({})
  } else {
    @json.parse(trimmed) catch {
      err =>
        return fail_tool_with_exit(
          command.writer,
          "[ValidationError] invalid JSON arguments: \{err}",
          ExitCode::usage(),
        )
    }
  }
  guard parsed_args is Object(arg_fields) else {
    return fail_tool_with_exit(
      command.writer,
      "[ValidationError] tool arguments must be a JSON object",
      ExitCode::usage(),
    )
  }
  let server = command.server() catch {
    failure => return command.launch_failure(failure)
  }
  let needs_workspace_resolution = match req.workspace {
    Some(_) => true
    None =>
      match @app.find_tool_spec(req.tool) {
        Some(spec) if spec.scope == WorkspaceScoped =>
          !arg_fields.contains("workspace") && !arg_fields.contains("project")
        _ => false
      }
  }
  let workspace : @app.WorkspaceRef? = if needs_workspace_resolution {
    let resolved = resolve_tool_workspace_ref(host, server, req.workspace) catch {
      failure => return command.launch_failure(failure)
    }
    match resolved {
      Ok(ws_opt) => ws_opt
      Err(msg) =>
        return fail_tool_with_exit(command.writer, msg, ExitCode::failure())
    }
  } else {
    None
  }
  let wire_req : @app.ToolCallRequest = {
    tool: req.tool,
    arguments: parsed_args,
    allow_writes: req.allow_writes,
    workspace,
  }
  let reply = host.launcher.post_tool_json(
    server,
    "/api/tools/call",
    wire_req.to_json(),
  ) catch {
    failure => return command.launch_failure(failure)
  }
  match reply {
    OlderServerUnsupported =>
      fail_tool_with_exit(
        command.writer,
        older_server_tool_guidance(server, command.selection.option),
        ExitCode::failure(),
      )
    JsonReply(status=200, body~) => {
      let decoded : @app.ToolCallReply = @json.from_json(body) catch {
        err =>
          return fail_tool_with_exit(
            command.writer,
            "could not decode tool call reply: \{err}",
            ExitCode::failure(),
          )
      }
      match decoded {
        Ok(tool~, result~) => {
          match command.writer.format {
            Jsonl => command.writer.record(ToolResult({ tool, result, }), tool)
            Text =>
              command.writer.lines.push(Stdout(result.stringify(indent=2)))
          }
          { lines: command.writer.lines, exit: ExitCode::success(), }
        }
        Err(error~, ..) => fail_tool_error(command.writer, error)
      }
    }
    JsonReply(status~, body~) =>
      decode_tool_error_or_fail(command.writer, status, body)
  }
}
