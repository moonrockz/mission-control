// CLI request parsing for `mission-control tool list|describe|call` (CLI-1).

///|
/// Parsed request for `mission-control tool list`.
#derive(Eq, Debug)
pub(all) struct ToolListRequest {
  tag : String?
  namespace_filter : String?
  allow_writes : Bool
  instance : InstanceRequest
}

///|
pub extend ToolListRequest with Eq::{not_equal, equal}

///|
pub extend ToolListRequest with @debug.Debug::{to_repr}

///|
/// Parsed request for `mission-control tool describe <id>`.
#derive(Eq, Debug)
pub(all) struct ToolDescribeRequest {
  tool : String
  schema : @app.ToolSchemaFormat
  instance : InstanceRequest
}

///|
pub extend ToolDescribeRequest with Eq::{not_equal, equal}

///|
pub extend ToolDescribeRequest with @debug.Debug::{to_repr}

///|
/// Parsed request for `mission-control tool call <id>`.
#derive(Eq, Debug)
pub(all) struct ToolCallRequest {
  tool : String
  json_arg : String?
  stdin : Bool
  workspace : String?
  allow_writes : Bool
  instance : InstanceRequest
}

///|
pub extend ToolCallRequest with Eq::{not_equal, equal}

///|
pub extend ToolCallRequest with @debug.Debug::{to_repr}

///|
fn parse_tool_schema_format(
  value : String,
) -> @app.ToolSchemaFormat raise UsageError {
  match value {
    "json" => JsonSchema
    "ts" => TypeScript
    _ => raise InvalidValue("--schema", value, "use json or ts")
  }
}

///|
fn parse_non_blank_tool_id(
  option : String,
  text : String,
) -> String raise UsageError {
  let trimmed = text.trim().to_owned()
  guard !trimmed.is_empty() else {
    raise InvalidValue(option, text, "must not be empty")
  }
  trimmed
}

///|
fn parse_tool_list(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut tag : String? = None
  let mut namespace_filter : String? = None
  let mut allow_writes = false
  let mut instance : @app.InstanceName? = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--tag" => tag = Some(parse_non_blank_tool_id(arg, r.value(arg, inline)))
      "--namespace" =>
        namespace_filter = Some(
          parse_non_blank_tool_id(arg, r.value(arg, inline)),
        )
      "--allow-writes" => {
        if inline is Some(v) {
          raise UnexpectedArgument("\{arg}=\{v}")
        }
        allow_writes = true
      }
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      "--format" => format = parse_format(r.value(arg, inline))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  ToolList({
    tag,
    namespace_filter,
    allow_writes,
    instance: { instance, format, },
  })
}

///|
fn parse_tool_describe(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut tool : String? = None
  let mut schema : @app.ToolSchemaFormat = JsonSchema
  let mut instance : @app.InstanceName? = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--schema" => schema = parse_tool_schema_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      "--format" => format = parse_format(r.value(arg, inline))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ =>
        match tool {
          None => tool = Some(parse_non_blank_tool_id("TOOL_ID", arg))
          Some(_) => raise UnexpectedArgument(arg)
        }
    }
  }
  guard tool is Some(id) else { raise MissingArgument("TOOL_ID") }
  ToolDescribe({ tool: id, schema, instance: { instance, format, }, })
}

///|
fn parse_tool_call(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut tool : String? = None
  let mut json_arg : String? = None
  let mut stdin = false
  let mut workspace : String? = None
  let mut allow_writes = false
  let mut instance : @app.InstanceName? = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--json-arg" => json_arg = Some(r.value(arg, inline))
      "--stdin" => {
        if inline is Some(v) {
          raise UnexpectedArgument("\{arg}=\{v}")
        }
        stdin = true
      }
      "--workspace" =>
        workspace = Some(parse_non_blank_tool_id(arg, r.value(arg, inline)))
      "--allow-writes" => {
        if inline is Some(v) {
          raise UnexpectedArgument("\{arg}=\{v}")
        }
        allow_writes = true
      }
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      "--format" => format = parse_format(r.value(arg, inline))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ =>
        match tool {
          None => tool = Some(parse_non_blank_tool_id("TOOL_ID", arg))
          Some(_) => raise UnexpectedArgument(arg)
        }
    }
  }
  if json_arg is Some(_) && stdin {
    raise Conflict("--json-arg", "--stdin")
  }
  guard tool is Some(id) else { raise MissingArgument("TOOL_ID") }
  ToolCall({
    tool: id,
    json_arg,
    stdin,
    workspace,
    allow_writes,
    instance: { instance, format, },
  })
}
