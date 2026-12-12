// CLI request parsing for `mission-control mcp` (MCP-1).

///|
/// Parsed request for `mission-control mcp`.
#derive(Eq, Debug)
pub(all) struct McpRequest {
  instance : @app.InstanceName?
  workspace : String?
  allow_writes : Bool
  progressive : Bool
  hosted_token_env : String?
  server_url : String?
}

///|
pub extend McpRequest with Eq::{not_equal, equal}

///|
pub extend McpRequest with @debug.Debug::{to_repr}

///|
fn parse_mcp(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut instance : @app.InstanceName? = None
  let mut workspace : String? = None
  let mut allow_writes : Bool? = None
  let mut progressive = false
  let mut hosted_token_env : String? = None
  let mut server_url : String? = None
  while r.next() is Some((arg, inline)) {
    match arg {
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      "--workspace" =>
        workspace = Some(parse_non_blank_tool_id(arg, r.value(arg, inline)))
      "--read-only" => {
        if inline is Some(v) {
          raise UnexpectedArgument("\{arg}=\{v}")
        }
        if allow_writes == Some(true) {
          raise Conflict("--read-only", "--allow-writes")
        }
        allow_writes = Some(false)
      }
      "--allow-writes" => {
        if inline is Some(v) {
          raise UnexpectedArgument("\{arg}=\{v}")
        }
        if allow_writes == Some(false) {
          raise Conflict("--read-only", "--allow-writes")
        }
        allow_writes = Some(true)
      }
      "--progressive" => {
        if inline is Some(v) {
          raise UnexpectedArgument("\{arg}=\{v}")
        }
        progressive = true
      }
      "--hosted-token-env" =>
        hosted_token_env = Some(
          parse_non_blank_tool_id(arg, r.value(arg, inline)),
        )
      "--server-url" =>
        server_url = Some(parse_non_blank_tool_id(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  match (hosted_token_env, server_url) {
    (Some(_), None) => raise Needs("--hosted-token-env", "--server-url")
    (None, Some(_)) => raise Needs("--server-url", "--hosted-token-env")
    (Some(_), Some(_)) => {
      if instance is Some(_) {
        raise Conflict("--hosted-token-env", "--instance")
      }
      if workspace is Some(_) {
        raise Conflict("--hosted-token-env", "--workspace")
      }
    }
    (None, None) => ()
  }
  Mcp({
    instance,
    workspace,
    allow_writes: allow_writes.unwrap_or(false),
    progressive,
    hosted_token_env,
    server_url,
  })
}
