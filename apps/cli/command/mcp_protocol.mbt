// Pure JSON-RPC 2.0 Model Context Protocol (MCP) codec, frame guard, and
// progressive discovery projection for `mission-control mcp` (MCP-1). Targets
// all pure CLI targets (`wasm`, `js`, `native`).

///|
/// Maximum accepted stdin JSON-RPC line size in bytes (1 MiB, MCP-1).
pub let mcp_max_frame_bytes : Int32 = 1_048_576

///|
/// Default MCP protocol version advertised when negotiating with newer clients.
pub let mcp_default_protocol_version : String = "2025-03-26"

///|
/// Runtime configuration for one `mission-control mcp` stdio session.
#derive(Eq, Debug)
pub(all) struct McpServerOptions {
  allow_writes : Bool
  progressive : Bool
  hosted_mode : Bool
  workspace : @app.WorkspaceRef?
  server_version : String
}

///|
pub extend McpServerOptions with Eq::{not_equal, equal}

///|
pub extend McpServerOptions with @debug.Debug::{to_repr}

///|
/// Pure routing decision produced by `mcp_parse_and_route_line`.
#derive(Eq, Debug)
pub(all) enum McpAction {
  /// Write one JSON-RPC response frame directly to stdout.
  Reply(Json)
  /// Notification or blank line: write nothing.
  NoReply
  /// Query `POST /api/tools/list` to build the `tools/list` response.
  NeedToolList(id~ : Json, allow_writes~ : Bool)
  /// Query `POST /api/tools/list` and filter by optional search query (`--progressive`).
  NeedToolSearch(
    id~ : Json,
    query~ : String?,
    namespace_filter~ : String?,
    tag~ : String?,
    allow_writes~ : Bool,
  )
  /// Query `POST /api/tools/describe` (`--progressive`).
  NeedToolDescribe(id~ : Json, tool~ : String, schema~ : @app.ToolSchemaFormat)
  /// Invoke `POST /api/tools/call`.
  NeedToolCall(
    id~ : Json,
    tool~ : String,
    arguments~ : Json,
    allow_writes~ : Bool,
    workspace~ : @app.WorkspaceRef?,
  )
}

///|
pub extend McpAction with Eq::{not_equal, equal}

///|
pub extend McpAction with @debug.Debug::{to_repr}

///|
/// Builds a standard JSON-RPC 2.0 success response frame.
pub fn mcp_jsonrpc_ok(id : Json, result : Json) -> Json {
  { "jsonrpc": Json::string("2.0"), "id": id, "result": result }
}

///|
/// Builds a standard JSON-RPC 2.0 error response frame.
pub fn mcp_jsonrpc_error(id : Json, code : Int32, message : String) -> Json {
  {
    "jsonrpc": Json::string("2.0"),
    "id": id,
    "error": {
      "code": Json::number(code.to_double()),
      "message": Json::string(message),
    },
  }
}

///|
/// Builds an MCP `tools/call` text result payload with optional `isError` flag.
pub fn mcp_text_tool_result(id : Json, text : String, is_error~ : Bool) -> Json {
  let payload : Map[String, Json] = Map([
    (
      "content",
      Json::array([{ "type": Json::string("text"), "text": Json::string(text) }]),
    ),
  ])
  if is_error {
    payload["isError"] = Json::boolean(true)
  }
  mcp_jsonrpc_ok(id, Json::object(payload))
}

///|
/// Wraps a structured `ToolError` in an MCP `tools/call` response with `isError: true`.
pub fn mcp_tool_error_result(
  id : Json,
  tool~ : String = "",
  error : @app.ToolError,
) -> Json {
  let wire = @app.ToolCallReply::Err(tool~, error~).to_json().stringify()
  mcp_text_tool_result(id, wire, is_error=true)
}

///|
/// Negotiates the MCP protocol version from `initialize.params.protocolVersion`.
fn negotiate_protocol_version(params : Json?) -> String {
  match params {
    Some(Object(obj)) =>
      match obj.get("protocolVersion") {
        Some(String("2024-11-05")) => "2024-11-05"
        Some(String("2025-03-26")) => "2025-03-26"
        _ => mcp_default_protocol_version
      }
    _ => mcp_default_protocol_version
  }
}

///|
/// Returns the three compact Code-Mode discovery tools exposed under `--progressive`.
pub fn mcp_progressive_tools() -> ReadOnlyArray[Json] {
  [
    {
      "name": Json::string("mc_tool_search"),
      "description": Json::string(
        "Search exposed Mission Control tools by keyword, namespace, or tag.",
      ),
      "inputSchema": {
        "type": Json::string("object"),
        "additionalProperties": Json::boolean(false),
        "properties": {
          "query": {
            "type": Json::string("string"),
            "description": Json::string(
              "Optional case-insensitive substring matched against tool id, description, namespace, and tags.",
            ),
          },
          "namespace": {
            "type": Json::string("string"),
            "description": Json::string("Optional namespace filter."),
          },
          "tag": {
            "type": Json::string("string"),
            "description": Json::string("Optional tag filter."),
          },
        },
      },
    },
    {
      "name": Json::string("mc_tool_describe"),
      "description": Json::string(
        "Inspect the JSON Schema or TypeScript declaration for one Mission Control tool.",
      ),
      "inputSchema": {
        "type": Json::string("object"),
        "additionalProperties": Json::boolean(false),
        "required": Json::array([Json::string("tool")]),
        "properties": {
          "tool": {
            "type": Json::string("string"),
            "description": Json::string("Canonical Mission Control tool ID."),
          },
          "schema": {
            "type": Json::string("string"),
            "enum": Json::array([Json::string("json"), Json::string("ts")]),
            "description": Json::string(
              "Schema format: 'json' (default) or 'ts'.",
            ),
          },
        },
      },
    },
    {
      "name": Json::string("mc_tool_call"),
      "description": Json::string(
        "Invoke one exposed Mission Control tool by canonical ID with JSON object arguments.",
      ),
      "inputSchema": {
        "type": Json::string("object"),
        "additionalProperties": Json::boolean(false),
        "required": Json::array([Json::string("tool")]),
        "properties": {
          "tool": {
            "type": Json::string("string"),
            "description": Json::string("Canonical Mission Control tool ID."),
          },
          "arguments": {
            "type": Json::string("object"),
            "description": Json::string(
              "JSON object arguments matching the tool's input schema.",
            ),
          },
        },
      },
    },
  ]
}

///|
/// Formats the server's `ToolListReply` into an MCP `tools/list` JSON-RPC response,
/// projecting each tool's canonical `ParamSchema` as a `"type": "object"` `inputSchema`.
pub fn mcp_format_tool_list_reply(
  id : Json,
  list : @app.ToolListReply,
  hosted~ : Bool,
) -> Json {
  let tools : Array[Json] = []
  for summary in list.tools {
    let input_schema : Json = match @app.find_tool_spec(summary.id) {
      Some(spec) =>
        spec.input_schema.to_json_schema(
          dialect=StandardJsonSchema,
          omit_bound_workspace=hosted,
        )
      None =>
        {
          "type": Json::string("object"),
          "additionalProperties": Json::boolean(false),
          "properties": Json::object({}),
        }
    }
    tools.push({
      "name": Json::string(summary.id),
      "description": Json::string(summary.description),
      "inputSchema": input_schema,
    })
  }
  mcp_jsonrpc_ok(id, { "tools": Json::array(tools) })
}

///|
/// Formats a `ToolListReply` filtered by an optional case-insensitive search
/// query into an MCP `tools/call` response for `mc_tool_search`.
pub fn mcp_format_tool_search_reply(
  id : Json,
  list : @app.ToolListReply,
  query : String?,
) -> Json {
  let needle = match query {
    Some(q) => q.trim().to_owned().to_lower()
    None => ""
  }
  let matched : Array[Json] = []
  for s in list.tools {
    let ok = if needle.is_empty() {
      true
    } else {
      s.id.to_lower().contains(needle) ||
      s.description.to_lower().contains(needle) ||
      s.namespace_name.to_lower().contains(needle) ||
      s.tags.iter().any(t => t.to_lower().contains(needle))
    }
    if ok {
      matched.push(s.to_json())
    }
  }
  let payload : Json = { "tools": Json::array(matched) }
  mcp_text_tool_result(id, payload.stringify(), is_error=false)
}

///|
/// Formats a `ToolDescription` into an MCP `tools/call` response for `mc_tool_describe`.
pub fn mcp_format_tool_describe_reply(
  id : Json,
  desc : @app.ToolDescription,
) -> Json {
  mcp_text_tool_result(id, desc.to_json().stringify(), is_error=false)
}

///|
/// Formats a `ToolCallReply` into an MCP `tools/call` response (`isError: true`
/// for structured tool errors).
pub fn mcp_format_tool_call_reply(
  id : Json,
  reply : @app.ToolCallReply,
) -> Json {
  match reply {
    Ok(result~, ..) =>
      mcp_text_tool_result(id, result.stringify(), is_error=false)
    Err(tool~, error~) => mcp_tool_error_result(id, tool~, error)
  }
}

///|
fn opt_string_field(obj : Map[String, Json], key : String) -> String? {
  match obj.get(key) {
    Some(String(s)) => {
      let t = s.trim().to_owned()
      if t.is_empty() {
        None
      } else {
        Some(t)
      }
    }
    _ => None
  }
}

///|
/// Parses one newline-delimited JSON-RPC 2.0 line and routes it purely according
/// to MCP-1 rules without crashing on oversized, malformed, or unknown frames.
pub fn mcp_parse_and_route_line(
  line : String,
  opts : McpServerOptions,
) -> McpAction {
  if @utf8.encode(line).length() > mcp_max_frame_bytes {
    return Reply(
      mcp_jsonrpc_error(
        Json::null(),
        -32700,
        "JSON-RPC frame exceeds 1 MiB limit.",
      ),
    )
  }
  let trimmed = line.trim().to_owned()
  if trimmed.is_empty() {
    return NoReply
  }
  let parsed = @json.parse(trimmed) catch {
    err =>
      return Reply(
        mcp_jsonrpc_error(Json::null(), -32700, "Parse error: \{err}"),
      )
  }
  guard parsed is Object(obj) else {
    return Reply(
      mcp_jsonrpc_error(
        Json::null(),
        -32600,
        "Invalid Request: expected JSON object.",
      ),
    )
  }
  let id_opt = obj.get("id")
  let method_name = match obj.get("method") {
    Some(String(m)) => m
    _ =>
      match id_opt {
        Some(id) =>
          return Reply(
            mcp_jsonrpc_error(
              id, -32600, "Invalid Request: missing string 'method'.",
            ),
          )
        None => return NoReply
      }
  }
  // JSON-RPC notifications have no `id` and must never emit a response.
  if method_name.has_prefix("notifications/") || id_opt is None {
    return NoReply
  }
  let id = id_opt.unwrap()
  let params = obj.get("params")
  match method_name {
    "initialize" => {
      let version = negotiate_protocol_version(params)
      Reply(
        mcp_jsonrpc_ok(id, {
          "protocolVersion": Json::string(version),
          "capabilities": { "tools": Json::object({}) },
          "serverInfo": {
            "name": Json::string("mission-control"),
            "version": Json::string(opts.server_version),
          },
        }),
      )
    }
    "ping" => Reply(mcp_jsonrpc_ok(id, Json::object({})))
    "tools/list" =>
      if opts.progressive {
        Reply(
          mcp_jsonrpc_ok(id, {
            "tools": Json::array(mcp_progressive_tools().iter().collect()),
          }),
        )
      } else {
        NeedToolList(id~, allow_writes=opts.allow_writes)
      }
    "tools/call" => {
      guard params is Some(Object(pobj)) else {
        return Reply(
          mcp_jsonrpc_error(id, -32602, "Invalid params: expected JSON object."),
        )
      }
      guard pobj.get("name") is Some(String(name)) && !name.trim().is_empty() else {
        return Reply(
          mcp_jsonrpc_error(
            id, -32602, "Invalid params: missing non-empty tool 'name'.",
          ),
        )
      }
      let args : Json = match pobj.get("arguments") {
        None | Some(Null) => Json::object({})
        Some(Object(_) as a) => a
        Some(_) =>
          return Reply(
            mcp_jsonrpc_error(
              id, -32602, "Invalid params: 'arguments' must be a JSON object.",
            ),
          )
      }
      if opts.progressive {
        let aobj = match args {
          Object(m) => m
          _ => Map([])
        }
        match name {
          "mc_tool_search" =>
            NeedToolSearch(
              id~,
              query=opt_string_field(aobj, "query"),
              namespace_filter=opt_string_field(aobj, "namespace"),
              tag=opt_string_field(aobj, "tag"),
              allow_writes=opts.allow_writes,
            )
          "mc_tool_describe" =>
            match opt_string_field(aobj, "tool") {
              Some(target_tool) => {
                let schema : @app.ToolSchemaFormat = match
                  opt_string_field(aobj, "schema") {
                  Some("ts") => TypeScript
                  _ => JsonSchema
                }
                NeedToolDescribe(id~, tool=target_tool, schema~)
              }
              None =>
                Reply(
                  mcp_tool_error_result(
                    id,
                    tool="mc_tool_describe",
                    @app.ToolError(
                      ValidationError,
                      "Missing required string parameter 'tool'.",
                      field=Some("tool"),
                    ),
                  ),
                )
            }
          "mc_tool_call" =>
            match opt_string_field(aobj, "tool") {
              Some(target_tool) => {
                let inner_args : Json = match aobj.get("arguments") {
                  None | Some(Null) => Json::object({})
                  Some(Object(_) as inner) => inner
                  Some(_) =>
                    return Reply(
                      mcp_tool_error_result(
                        id,
                        tool=target_tool,
                        @app.ToolError(
                          ValidationError,
                          "Parameter 'arguments' must be a JSON object.",
                          field=Some("arguments"),
                        ),
                      ),
                    )
                }
                NeedToolCall(
                  id~,
                  tool=target_tool,
                  arguments=inner_args,
                  allow_writes=opts.allow_writes,
                  workspace=opts.workspace,
                )
              }
              None =>
                Reply(
                  mcp_tool_error_result(
                    id,
                    tool="mc_tool_call",
                    @app.ToolError(
                      ValidationError,
                      "Missing required string parameter 'tool'.",
                      field=Some("tool"),
                    ),
                  ),
                )
            }
          _ =>
            Reply(
              mcp_tool_error_result(
                id,
                tool=name,
                @app.ToolError(
                  UnknownTool,
                  "Unknown progressive tool '\{name}'. Use mc_tool_search, mc_tool_describe, or mc_tool_call.",
                ),
              ),
            )
        }
      } else {
        NeedToolCall(
          id~,
          tool=name,
          arguments=args,
          allow_writes=opts.allow_writes,
          workspace=opts.workspace,
        )
      }
    }
    _ =>
      Reply(mcp_jsonrpc_error(id, -32601, "Method not found: \{method_name}"))
  }
}
