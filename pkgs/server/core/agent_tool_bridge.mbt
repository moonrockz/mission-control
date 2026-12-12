// Pure four-target Hosted Non-MCP batched JSON tool-call bridge helpers,
// permitted-tool parity matrix, ephemeral MCP config generator, and
// connected-only attachment classifier (SEC-1, CFG-1, BRG-1).

///|
/// Maximum rounds in one Hosted Non-MCP bridge turn (round 4 is Final-only).
pub let hosted_bridge_max_rounds : Int32 = 4

///|
/// Maximum tool calls allowed in a single Hosted Non-MCP bridge round.
pub let hosted_bridge_max_calls_per_round : Int32 = 8

///|
/// Maximum total UTF-8 byte budget for serialized tool results fed back into
/// the next Hosted Non-MCP bridge round over stdin (32 KiB, closes P1-5).
pub let hosted_bridge_max_round_result_bytes : Int32 = 32_768

///|
/// Canonical MCP server name registered in ephemeral `--mcp-config` files.
pub let hosted_mcp_server_name : String = "mission-control"

///|
/// Environment variable name carrying the per-turn hosted capability token.
pub let hosted_mcp_token_env_var : String = "MISSION_CONTROL_HOSTED_TOOL_TOKEN"

///|
/// Maps a session `AgentMutationPolicyDto` to its effective hosted `ToolEffect`
/// ceiling. `IsolatedWorktree` is strictly capped at `ReadOnly` so tools never
/// mutate the base workspace outside the isolated checkout (SEC-1, closes P1-6).
pub fn hosted_max_effect_for_policy(
  policy : @app.AgentMutationPolicyDto,
) -> @app.ToolEffect {
  match policy {
    ReadOnly | IsolatedWorktree => ReadOnly
    WorkspaceWrite => WorkspaceMutation
  }
}

///|
/// Computes the exact ordered list of permitted `HostedAndExternal` tools for a
/// hosted agent turn under `policy`. Used identically by both MCP Mode and
/// Hosted Non-MCP Mode so both modes expose the exact same tool set (closes P1-7).
pub fn hosted_permitted_tools(
  policy : @app.AgentMutationPolicyDto,
) -> ReadOnlyArray[@app.ToolSpec] {
  let max_effect = hosted_max_effect_for_policy(policy)
  let out : Array[@app.ToolSpec] = []
  for spec in @app.tool_registry {
    let allowed = match (max_effect, spec.effect) {
      (_, ReadOnly) => true
      (WorkspaceMutation, WorkspaceMutation) => true
      _ => false
    }
    if spec.exposure == HostedAndExternal && allowed {
      out.push(spec)
    }
  }
  ReadOnlyArray::from_array(out)
}

///|
/// Returns the exact Claude `--allowedTools` MCP tool names
/// (`mcp__mission-control__<tool_id>`) matching `hosted_permitted_tools(policy)`.
pub fn hosted_allowed_mcp_tool_names(
  policy : @app.AgentMutationPolicyDto,
) -> ReadOnlyArray[String] {
  let out : Array[String] = []
  for spec in hosted_permitted_tools(policy) {
    out.push("mcp__\{hosted_mcp_server_name}__\{spec.id}")
  }
  ReadOnlyArray::from_array(out)
}

///|
/// Builds the ephemeral `--mcp-config` JSON pointing strictly at the running
/// native executable with `--hosted-token-env`, `--server-url`, and
/// `--allow-writes` iff `policy == WorkspaceWrite`. Never writes the token
/// value into the file (SEC-1, CFG-1, closes P1-7, P2-10).
pub fn hosted_mcp_config_json(
  program~ : String,
  base_args~ : ReadOnlyArray[String],
  server_url~ : String,
  policy~ : @app.AgentMutationPolicyDto,
) -> Json {
  let args : Array[Json] = []
  for a in base_args {
    args.push(Json::string(a))
  }
  args.push(Json::string("--hosted-token-env"))
  args.push(Json::string(hosted_mcp_token_env_var))
  args.push(Json::string("--server-url"))
  args.push(Json::string(server_url))
  if policy == WorkspaceWrite {
    args.push(Json::string("--allow-writes"))
  } else {
    args.push(Json::string("--read-only"))
  }
  {
    "mcpServers": {
      "mission-control": {
        "command": Json::string(program),
        "args": Json::array(args),
      },
    },
  }
}

///|
/// Connected-only attachment predicate for Claude `system` init `mcp_servers`.
/// Returns `true` if and only if `"mission-control"` is explicitly listed with
/// `"connected"`; empty `[]`, absent entries, `"failed"`, or `"blocked"` all
/// return `false` (CFG-1, closes P1-3).
pub fn is_mission_control_mcp_connected(
  servers : ReadOnlyArray[(String, String)],
) -> Bool {
  for entry in servers {
    if entry.0 == hosted_mcp_server_name && entry.1 == "connected" {
      return true
    }
  }
  false
}

///|
/// Emits the provider-compatible root-object strict JSON Schema for one Hosted
/// Non-MCP bridge round (BRG-1, closes P0-2).
///
/// - Always has `"type": "object"` at the root and `"additionalProperties": false`
///   with explicit `"properties"` on every object node (zero open objects).
/// - Rounds 1..3 allow `kind` in `["tool_calls", "final"]` and `calls` `maxItems: 8`.
/// - Round 4 (`round >= hosted_bridge_max_rounds`) enforces `Final`-only
///   (`kind` enum `["final"]`, `calls` `maxItems: 0`).
pub fn build_hosted_bridge_schema(
  permitted_tools : ReadOnlyArray[@app.ToolSpec],
  round~ : Int32,
) -> Json {
  let is_final_round = round >= hosted_bridge_max_rounds ||
    permitted_tools.is_empty()
  let kind_enum : Array[Json] = if is_final_round {
    [Json::string("final")]
  } else {
    [Json::string("tool_calls"), Json::string("final")]
  }
  let max_items = if is_final_round {
    0
  } else {
    hosted_bridge_max_calls_per_round
  }
  let tool_enum : Array[Json] = []
  for spec in permitted_tools {
    tool_enum.push(Json::string(spec.id))
  }
  let tool_prop : Json = if tool_enum.is_empty() {
    { "type": Json::string("string") }
  } else {
    { "type": Json::string("string"), "enum": Json::array(tool_enum) }
  }
  {
    "type": Json::string("object"),
    "additionalProperties": Json::boolean(false),
    "required": Json::array([
      Json::string("kind"),
      Json::string("calls"),
      Json::string("final_answer"),
      Json::string("final_structured_json"),
    ]),
    "properties": {
      "kind": { "type": Json::string("string"), "enum": Json::array(kind_enum) },
      "calls": {
        "type": Json::string("array"),
        "maxItems": Json::number(max_items.to_double()),
        "items": {
          "type": Json::string("object"),
          "additionalProperties": Json::boolean(false),
          "required": Json::array([
            Json::string("tool"),
            Json::string("arguments_json"),
          ]),
          "properties": {
            "tool": tool_prop,
            "arguments_json": { "type": Json::string("string") },
          },
        },
      },
      "final_answer": {
        "type": Json::array([Json::string("string"), Json::string("null")]),
      },
      "final_structured_json": {
        "type": Json::array([Json::string("string"), Json::string("null")]),
      },
    },
  }
}

///|
/// Verifies recursively that a JSON Schema has `"type": "object"` at the root
/// and contains zero open object nodes (every `"type": "object"` schema defines
/// explicit `"properties"` and `"additionalProperties": false`).
pub fn schema_is_provider_strict_object(schema : Json) -> Bool {
  fn check_node(node : Json) -> Bool {
    match node {
      Object(obj) => {
        if obj.get("type") == Some(Json::string("object")) {
          guard obj.get("additionalProperties") == Some(Json::boolean(false)) else {
            return false
          }
          guard obj.get("properties") is Some(Object(props)) else {
            return false
          }
          for prop_val in props.values() {
            if !check_node(prop_val) {
              return false
            }
          }
        }
        if obj.get("items") is Some(items) {
          if !check_node(items) {
            return false
          }
        }
        for key in ["anyOf", "oneOf", "allOf"] {
          if obj.get(key) is Some(Array(variants)) {
            for v in variants {
              if !check_node(v) {
                return false
              }
            }
          }
        }
        true
      }
      _ => false
    }
  }
  match schema {
    Object(root) =>
      root.get("type") == Some(Json::string("object")) && check_node(schema)
    _ => false
  }
}

///|
/// Formats the compact user-prompt tool catalog prepended on round 1 of Hosted
/// Non-MCP Mode so it survives Claude's `--resume` `--system-prompt-snapshot`
/// (BRG-1, closes P1-4). Omits bound `workspace` parameters.
pub fn format_hosted_tool_catalog_prompt(
  user_prompt : String,
  permitted_tools : ReadOnlyArray[@app.ToolSpec],
  action_output_schema~ : Json? = None,
) -> String {
  let sb = StringBuilder()
  sb.write_string("Mission Control Hosted Tools (JSON Bridge Mode):\n")
  sb.write_string(
    "You have access to the following workspace-pinned Mission Control tools. Do not supply `workspace`; the server binds it automatically.\n",
  )
  for spec in permitted_tools {
    let ts_sig = @app.emit_tool_typescript_decl(
      tool_id=spec.id,
      description=spec.description,
      input_schema=spec.input_schema,
      omit_bound_workspace=true,
    )
    // Extract concise single-line `export function ...` signature.
    let mut sig_line = spec.id
    for part in ts_sig.split("\n") {
      let trimmed = part.trim().to_owned()
      if trimmed.has_prefix("export function ") {
        sig_line = trimmed
        break
      }
    }
    sb.write_string(
      "- `\{spec.id}` (\{spec.effect.wire_name()}): \{spec.description} | \{sig_line}\n",
    )
  }
  sb.write_string("\nResponse format:\n")
  sb.write_string(
    "- To call up to \{hosted_bridge_max_calls_per_round} tools in parallel, respond with `kind: \"tool_calls\"`, `calls: [{ tool, arguments_json }]` (where `arguments_json` is a JSON object string), `final_answer: null`, `final_structured_json: null`.\n",
  )
  sb.write_string(
    "- When ready to answer, respond with `kind: \"final\"`, `calls: []`, `final_answer: \"...\"`, and `final_structured_json: null` (or a JSON string matching the required action output schema if requested below).\n",
  )
  match action_output_schema {
    Some(schema) => {
      sb.write_string("\nRequired JSON schema for `final_structured_json`:\n")
      sb.write_string(schema.stringify())
      sb.write_string("\n")
    }
    None => ()
  }
  sb.write_string("\nUser request:\n")
  sb.write_string(user_prompt)
  sb.to_string()
}

///|
/// Truncates `text` to at most `max_bytes` UTF-8 bytes without splitting a
/// multi-byte character, appending `suffix` when truncated.
fn truncate_utf8_bytes(
  text : String,
  max_bytes : Int32,
  suffix : String,
) -> String {
  if @utf8.encode(text).length() <= max_bytes {
    return text
  }
  let suffix_len = @utf8.encode(suffix).length()
  let target = if max_bytes > suffix_len { max_bytes - suffix_len } else { 0 }
  let sb = StringBuilder()
  let mut used = 0
  for ch in text {
    let ch_len = @utf8.encode(ch.to_string()).length()
    if used + ch_len > target {
      break
    }
    sb.write_char(ch)
    used += ch_len
  }
  sb.write_string(suffix)
  sb.to_string()
}

///|
/// Formats one Hosted Non-MCP bridge round's tool call outcomes into a bounded
/// follow-up prompt strictly capped at `<= max_total_bytes` (default 32 KiB)
/// with fair per-call budget sharing and explicit truncation markers (BRG-1,
/// closes P1-5).
pub fn format_hosted_bridge_round_results(
  round : Int32,
  results : ReadOnlyArray[(String, Result[Json, @app.ToolError])],
  max_total_bytes~ : Int32 = hosted_bridge_max_round_result_bytes,
) -> String {
  let header = if round + 1 >= hosted_bridge_max_rounds {
    "Tool call results from round \{round} (NEXT ROUND IS FINAL — you MUST respond with kind: \"final\" and calls: []):\n"
  } else {
    "Tool call results from round \{round} (respond with kind: \"tool_calls\" or kind: \"final\"):\n"
  }
  let count = if results.is_empty() { 1 } else { results.length() }
  let header_bytes = @utf8.encode(header).length()
  let avail = if max_total_bytes > header_bytes {
    max_total_bytes - header_bytes
  } else {
    0
  }
  let per_item = avail / count
  let sb = StringBuilder()
  sb.write_string(header)
  for i = 0; i < results.length(); i = i + 1 {
    let (tool, outcome) = results[i]
    let raw_item = match outcome {
      Ok(payload) => "[\{i + 1}] \{tool} -> OK: \{payload.stringify()}\n"
      Err(err) =>
        "[\{i + 1}] \{tool} -> ERROR [\{err.code.wire_name()}]: \{err.message}\n"
    }
    let clipped = truncate_utf8_bytes(raw_item, per_item, "... [truncated]\n")
    sb.write_string(clipped)
  }
  let out = sb.to_string()
  if @utf8.encode(out).length() <= max_total_bytes {
    out
  } else {
    truncate_utf8_bytes(out, max_total_bytes, "... [truncated]\n")
  }
}

///|
/// Parses a `HostedBridgeCall.arguments_json` string with a 32-level nesting
/// depth cap checked before parsing, requiring a JSON object root (BRG-1).
pub fn parse_hosted_bridge_call_args(
  arguments_json : String,
) -> Result[Json, @app.ToolError] {
  let trimmed = arguments_json.trim().to_owned()
  if trimmed.is_empty() {
    return Ok(Json::object({}))
  }
  if @app.json_text_exceeds_depth(trimmed, max_tool_json_depth) {
    return Err(
      @app.ToolError(
        PayloadTooLarge,
        "Tool arguments exceeded nesting depth limit (\{max_tool_json_depth}).",
      ),
    )
  }
  let parsed = @json.parse(trimmed) catch {
    err =>
      return Err(
        @app.ToolError(
          ValidationError,
          "Invalid arguments_json: \{err}",
          field=Some("arguments_json"),
        ),
      )
  }
  guard parsed is Object(_) else {
    return Err(
      @app.ToolError(
        ValidationError,
        "arguments_json must decode to a JSON object.",
        field=Some("arguments_json"),
      ),
    )
  }
  Ok(parsed)
}
