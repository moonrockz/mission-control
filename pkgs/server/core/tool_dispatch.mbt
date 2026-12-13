// Pure policy gating, filtering, workspace injection, and validation for
// Mission Control Tool Registry dispatch (REG-1, SRV-1).

///|
/// Caller surface derived strictly from the authenticated server credential.
#derive(Eq, Debug)
pub(all) enum ToolCallerSurface {
  /// External CLI or loopback MCP caller authenticated with
  /// `X-Mission-Control-Secret`.
  ExternalCaller
  /// Hosted agent caller authenticated with a turn-scoped capability token or
  /// the in-process Hosted Non-MCP bridge.
  HostedCaller(
    bound_workspace~ : @app.WorkspaceRef,
    max_effect~ : @app.ToolEffect,
  )
}

///|
pub extend ToolCallerSurface with Eq::{equal, not_equal}

///|
pub extend ToolCallerSurface with @debug.Debug::{to_repr}

///|
/// Maximum JSON nesting depth permitted for `/api/tools/*` payloads.
pub let max_tool_json_depth : Int32 = 32

///|
/// Maximum HTTP request body byte size permitted for `/api/tools/*` (1 MiB).
pub let max_tool_body_bytes : Int32 = 1_048_576

///|
/// Prepared, policy-checked, schema-validated command invocation ready to be
/// handed to `App::call`.
#derive(Eq, Debug)
pub(all) struct PreparedToolCall {
  command_name : String
  wire_request : Json
}

///|
pub extend PreparedToolCall with Eq::{equal, not_equal}

///|
pub extend PreparedToolCall with @debug.Debug::{to_repr}

///|
/// True when `spec` is visible/exposed to `caller` (regardless of whether
/// writes are currently enabled for the call).
pub fn is_tool_exposed_to_caller(
  caller : ToolCallerSurface,
  spec : @app.ToolSpec,
) -> Bool {
  if spec.exposure == InternalRpcOnly ||
    spec.effect == DestructiveMutation ||
    spec.effect == AdminOrControl {
    return false
  }
  match caller {
    ExternalCaller => true
    HostedCaller(..) => spec.exposure == HostedAndExternal
  }
}

///|
/// True when `spec` is permitted to execute under `caller` and `allow_writes`.
pub fn is_tool_effect_permitted(
  caller : ToolCallerSurface,
  spec : @app.ToolSpec,
  allow_writes : Bool,
) -> Bool {
  if !is_tool_exposed_to_caller(caller, spec) {
    return false
  }
  match spec.effect {
    ReadOnly => true
    WorkspaceMutation =>
      match caller {
        ExternalCaller => allow_writes
        HostedCaller(max_effect~, ..) =>
          allow_writes && max_effect == WorkspaceMutation
      }
    DestructiveMutation | AdminOrControl => false
  }
}

///|
/// Filters the canonical `tool_registry` for `POST /api/tools/list`.
pub fn list_tools_for_caller(
  caller : ToolCallerSurface,
  request : @app.ToolListRequest,
) -> @app.ToolListReply {
  let out : Array[@app.ToolSummary] = []
  for spec in @app.tool_registry {
    if !is_tool_effect_permitted(caller, spec, request.allow_writes) {
      continue
    }
    if request.namespace_filter is Some(ns) &&
      !ns.trim().is_empty() &&
      spec.namespace_name != ns.trim().to_owned() {
      continue
    }
    if request.tag is Some(tag) &&
      !tag.trim().is_empty() &&
      !spec.tags.contains(tag.trim().to_owned()) {
      continue
    }
    out.push(spec.summary())
  }
  { tools: ReadOnlyArray::from_array(out), }
}

///|
/// Describes a single exposed tool for `POST /api/tools/describe` without
/// workspace dictionary enrichment (unbound describe; zero dictionary scan).
pub fn describe_tool_for_caller(
  caller : ToolCallerSurface,
  request : @app.ToolDescribeRequest,
) -> Result[@app.ToolDescription, @app.ToolError] {
  describe_tool_for_caller_with_dictionary(caller, request, dictionary=None)
}

///|
/// Describes a single exposed tool for `POST /api/tools/describe`, optionally
/// enriching a fresh copy of its parameter schema descriptions with `RDF-1`
/// from the bound workspace's `dictionary`. Leaves shared `tool_registry`,
/// validation rules, allowed values, effect, scope, and exposure unchanged.
pub fn describe_tool_for_caller_with_dictionary(
  caller : ToolCallerSurface,
  request : @app.ToolDescribeRequest,
  dictionary~ : @app.WorkspaceDictionary?,
) -> Result[@app.ToolDescription, @app.ToolError] {
  guard @app.find_tool_spec(request.tool) is Some(spec) else {
    return Err(
      @app.ToolError(
        UnknownTool,
        "Unknown tool '\{request.tool}'.",
        field=Some("tool"),
      ),
    )
  }
  if !is_tool_exposed_to_caller(caller, spec) {
    return Err(
      @app.ToolError(
        ToolNotExposed,
        "Tool '\{spec.id}' is not exposed to this caller surface.",
        field=Some("tool"),
      ),
    )
  }
  if caller is HostedCaller(bound_workspace=bound_ws, ..) {
    if request.workspace is Some(req_ws) && req_ws != bound_ws {
      return Err(
        @app.ToolError(
          WorkspaceMismatch,
          "Hosted tool describe cannot consult a different workspace.",
          field=Some("workspace"),
        ),
      )
    }
  }
  let effective_spec = enrich_tool_spec_with_rdf(spec, dictionary)
  let omit_bound_workspace = caller is HostedCaller(..)
  let (json_schema, typescript_decl) = match request.format {
    JsonSchema =>
      (Some(effective_spec.to_json_schema(omit_bound_workspace~)), None)
    TypeScript =>
      (None, Some(effective_spec.to_typescript_decl(omit_bound_workspace~)))
  }
  Ok({
    id: effective_spec.id,
    description: effective_spec.description,
    effect: effective_spec.effect,
    scope: effective_spec.scope,
    exposure: effective_spec.exposure,
    namespace_name: effective_spec.namespace_name,
    tags: effective_spec.tags,
    format: request.format,
    json_schema,
    typescript_decl,
  })
}

///|
fn find_workspace_context_field(schema : @app.ParamSchema) -> String? {
  match schema {
    Object(fields~, ..) => {
      for field in fields {
        if field.schema is WorkspaceContext(..) {
          return Some(field.name)
        }
      }
      None
    }
    _ => None
  }
}

///|
fn parse_workspace_ref_json(json : Json) -> @app.WorkspaceRef? {
  let decoded : @app.WorkspaceRef? = Some(@json.from_json(json)) catch {
    _ => None
  }
  decoded
}

///|
fn clone_json_object(obj : Map[String, Json]) -> Map[String, Json] {
  let copy : Map[String, Json] = Map([])
  for k, v in obj {
    copy[k] = v
  }
  copy
}

///|
/// Resolves workspace injection/mismatch checking for a `WorkspaceScoped` tool.
fn resolve_workspace_arguments(
  caller : ToolCallerSurface,
  spec : @app.ToolSpec,
  args_obj : Map[String, Json],
  envelope_workspace : @app.WorkspaceRef?,
) -> Result[Json, @app.ToolError] {
  if spec.scope != WorkspaceScoped {
    return Ok(Json::object(args_obj))
  }
  match spec.input_schema {
    WorkspaceContext(field_name=None, ..) => {
      // Root object IS the WorkspaceRef ({ project, workspace }).
      let has_inline_ws = args_obj.contains("project") ||
        args_obj.contains("workspace")
      let inline_ref = if has_inline_ws {
        parse_workspace_ref_json(Json::object(args_obj))
      } else {
        None
      }
      match caller {
        HostedCaller(bound_workspace~, ..) => {
          if envelope_workspace is Some(env_ws) && env_ws != bound_workspace {
            return Err(
              @app.ToolError(
                WorkspaceMismatch,
                "Requested workspace does not match the session-bound workspace.",
                field=Some("workspace"),
              ),
            )
          }
          if has_inline_ws {
            match inline_ref {
              Some(ws) if ws == bound_workspace => ()
              _ =>
                return Err(
                  @app.ToolError(
                    WorkspaceMismatch,
                    "Argument workspace does not match the session-bound workspace.",
                    field=Some("workspace"),
                  ),
                )
            }
          }
          let merged = clone_json_object(args_obj)
          merged["project"] = Json::string(bound_workspace.project.to_string())
          merged["workspace"] = Json::string(
            bound_workspace.workspace.to_string(),
          )
          Ok(Json::object(merged))
        }
        ExternalCaller =>
          if has_inline_ws {
            if inline_ref is Some(ws) &&
              envelope_workspace is Some(env_ws) &&
              ws != env_ws {
              return Err(
                @app.ToolError(
                  WorkspaceMismatch,
                  "Envelope workspace conflicts with workspace arguments.",
                  field=Some("workspace"),
                ),
              )
            }
            Ok(Json::object(args_obj))
          } else {
            match envelope_workspace {
              Some(env_ws) => {
                let merged = clone_json_object(args_obj)
                merged["project"] = Json::string(env_ws.project.to_string())
                merged["workspace"] = Json::string(env_ws.workspace.to_string())
                Ok(Json::object(merged))
              }
              None =>
                Err(
                  @app.ToolError(
                    WorkspaceRequired,
                    "Tool '\{spec.id}' requires a workspace reference.",
                    field=Some("workspace"),
                  ),
                )
            }
          }
      }
    }
    _ => {
      guard find_workspace_context_field(spec.input_schema) is Some(ws_key) else {
        return Ok(Json::object(args_obj))
      }
      let has_inline_ws = match args_obj.get(ws_key) {
        None | Some(Null) => false
        Some(_) => true
      }
      let inline_ref = match args_obj.get(ws_key) {
        Some(v) if !(v is Null) => parse_workspace_ref_json(v)
        _ => None
      }
      match caller {
        HostedCaller(bound_workspace~, ..) => {
          if envelope_workspace is Some(env_ws) && env_ws != bound_workspace {
            return Err(
              @app.ToolError(
                WorkspaceMismatch,
                "Requested workspace does not match the session-bound workspace.",
                field=Some("workspace"),
              ),
            )
          }
          if has_inline_ws {
            match inline_ref {
              Some(ws) if ws == bound_workspace => ()
              _ =>
                return Err(
                  @app.ToolError(
                    WorkspaceMismatch,
                    "Argument workspace does not match the session-bound workspace.",
                    field=Some(ws_key),
                  ),
                )
            }
          }
          let merged = clone_json_object(args_obj)
          merged[ws_key] = bound_workspace.to_json()
          Ok(Json::object(merged))
        }
        ExternalCaller =>
          if has_inline_ws {
            if inline_ref is Some(ws) &&
              envelope_workspace is Some(env_ws) &&
              ws != env_ws {
              return Err(
                @app.ToolError(
                  WorkspaceMismatch,
                  "Envelope workspace conflicts with argument '\{ws_key}'.",
                  field=Some(ws_key),
                ),
              )
            }
            Ok(Json::object(args_obj))
          } else {
            match envelope_workspace {
              Some(env_ws) => {
                let merged = clone_json_object(args_obj)
                merged[ws_key] = env_ws.to_json()
                Ok(Json::object(merged))
              }
              None =>
                Err(
                  @app.ToolError(
                    WorkspaceRequired,
                    "Tool '\{spec.id}' requires a workspace reference.",
                    field=Some(ws_key),
                  ),
                )
            }
          }
      }
    }
  }
}

///|
/// Enforces policy, workspace binding, schema validation, and request adapter
/// unwrapping for `POST /api/tools/call`, producing a `PreparedToolCall` for
/// `App::call`.
pub fn prepare_tool_call(
  caller : ToolCallerSurface,
  request : @app.ToolCallRequest,
) -> Result[PreparedToolCall, @app.ToolError] {
  guard @app.find_tool_spec(request.tool) is Some(spec) else {
    return Err(
      @app.ToolError(
        UnknownTool,
        "Unknown tool '\{request.tool}'.",
        field=Some("tool"),
      ),
    )
  }
  if !is_tool_exposed_to_caller(caller, spec) {
    return Err(
      @app.ToolError(
        ToolNotExposed,
        "Tool '\{spec.id}' is not exposed to this caller surface.",
        field=Some("tool"),
      ),
    )
  }
  if !is_tool_effect_permitted(caller, spec, request.allow_writes) {
    return Err(
      @app.ToolError(
        PolicyDenied,
        "Tool '\{spec.id}' requires write permission (allow_writes=true).",
        field=Some("allow_writes"),
      ),
    )
  }
  guard request.arguments is Object(args_obj) else {
    return Err(
      @app.ToolError(
        ValidationError,
        "Tool arguments must be a JSON object.",
        field=Some("arguments"),
      ),
    )
  }
  let resolved_args = match
    resolve_workspace_arguments(caller, spec, args_obj, request.workspace) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  match
    @app.validate_tool_input(
      spec.input_schema,
      resolved_args,
      max_depth=max_tool_json_depth,
      omit_bound_workspace=false,
    ) {
    Ok(_) => ()
    Err(ve) =>
      return Err(
        @app.ToolError(
          ValidationError,
          ve.message,
          field=if ve.path.is_empty() { None } else { Some(ve.path) },
        ),
      )
  }
  let wire_request = match spec.adapter.unwrap(resolved_args) {
    Ok(w) => w
    Err(ve) =>
      return Err(
        @app.ToolError(
          ValidationError,
          ve.message,
          field=if ve.path.is_empty() { None } else { Some(ve.path) },
        ),
      )
  }
  Ok({ command_name: spec.id, wire_request, })
}
