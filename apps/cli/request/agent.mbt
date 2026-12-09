// Argument types and parser helpers for `mission-control agent` subcommands.

///|
/// `agent providers`: optional workspace target and instance/format options.
#derive(Eq, Debug)
pub(all) struct AgentProvidersRequest {
  workspace : String?
  instance : InstanceRequest
}

///|
/// `agent start`: starts a new AI agent session and streams its first turn.
#derive(Eq, Debug)
pub(all) struct AgentStartRequest {
  provider : String?
  workspace : String?
  mutation_policy : @app.AgentMutationPolicyDto?
  model : String?
  prompt : String
  instance : InstanceRequest
}

///|
/// `agent send`: submits a follow-up turn to an existing agent session and streams it.
#derive(Eq, Debug)
pub(all) struct AgentSendRequest {
  session_id : String
  prompt : String
  instance : InstanceRequest
}

///|
/// `agent sessions`: lists durable AI agent sessions.
#derive(Eq, Debug)
pub(all) struct AgentSessionsRequest {
  workspace : String?
  instance : InstanceRequest
}

///|
/// `agent show`: shows summary and transcript of one durable AI agent session.
#derive(Eq, Debug)
pub(all) struct AgentShowRequest {
  session_id : String
  instance : InstanceRequest
}

///|
/// `agent cancel`: cancels the active turn of an AI agent session.
#derive(Eq, Debug)
pub(all) struct AgentCancelRequest {
  session_id : String
  instance : InstanceRequest
}

///|
fn parse_agent_mutation_policy(
  option : String,
  value : String,
) -> @app.AgentMutationPolicyDto raise UsageError {
  match value {
    "read-only" | "ReadOnly" => ReadOnly
    "workspace-write" | "WorkspaceWrite" => WorkspaceWrite
    "isolated-worktree" | "IsolatedWorktree" => IsolatedWorktree
    _ =>
      raise InvalidValue(
        option, value, "use read-only, isolated-worktree, or workspace-write",
      )
  }
}

///|
fn parse_agent_providers(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut workspace : String? = None
  let mut instance : @app.InstanceName? = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--workspace" | "-w" => workspace = Some(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      "--format" => format = parse_format(r.value(arg, inline))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  AgentProviders({ workspace, instance: { instance, format, }, })
}

///|
fn parse_agent_start(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut provider : String? = None
  let mut workspace : String? = None
  let mut mutation_policy : @app.AgentMutationPolicyDto? = None
  let mut model : String? = None
  let mut instance : @app.InstanceName? = None
  let mut format = Text
  let mut after_sep = false
  let pos : Array[String] = []
  while r.next() is Some((arg, inline)) {
    if after_sep {
      let full = match inline {
        Some(v) => "\{arg}=\{v}"
        None => arg
      }
      pos.push(full)
      continue
    }
    match arg {
      "--" => after_sep = true
      "--provider" | "-p" => provider = Some(r.value(arg, inline))
      "--workspace" | "-w" => workspace = Some(r.value(arg, inline))
      "--mutation-policy" | "--policy" =>
        mutation_policy = Some(
          parse_agent_mutation_policy(arg, r.value(arg, inline)),
        )
      "--model" | "-m" => model = Some(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      "--format" => format = parse_format(r.value(arg, inline))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ => pos.push(arg)
    }
  }
  match pos {
    [prompt] =>
      AgentStart({
        provider,
        workspace,
        mutation_policy,
        model,
        prompt,
        instance: { instance, format, },
      })
    [] => raise MissingArgument("PROMPT")
    [_, extra, ..] => raise UnexpectedArgument(extra)
  }
}

///|
fn parse_agent_send(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut instance : @app.InstanceName? = None
  let mut format = Text
  let mut after_sep = false
  let pos : Array[String] = []
  while r.next() is Some((arg, inline)) {
    if after_sep {
      let full = match inline {
        Some(v) => "\{arg}=\{v}"
        None => arg
      }
      pos.push(full)
      continue
    }
    match arg {
      "--" => after_sep = true
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      "--format" => format = parse_format(r.value(arg, inline))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ => pos.push(arg)
    }
  }
  match pos {
    [session_id, prompt] =>
      AgentSend({ session_id, prompt, instance: { instance, format, }, })
    [] => raise MissingArgument("SESSION_ID")
    [_] => raise MissingArgument("PROMPT")
    [_, _, extra, ..] => raise UnexpectedArgument(extra)
  }
}

///|
fn parse_agent_sessions(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut workspace : String? = None
  let mut instance : @app.InstanceName? = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--workspace" | "-w" => workspace = Some(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      "--format" => format = parse_format(r.value(arg, inline))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  AgentSessions({ workspace, instance: { instance, format, }, })
}

///|
fn parse_agent_show(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut session_id : String? = None
  let mut instance : @app.InstanceName? = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      "--format" => format = parse_format(r.value(arg, inline))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ =>
        match session_id {
          None => session_id = Some(arg)
          Some(_) => raise UnexpectedArgument(arg)
        }
    }
  }
  guard session_id is Some(sid) else { raise MissingArgument("SESSION_ID") }
  AgentShow({ session_id: sid, instance: { instance, format, }, })
}

///|
fn parse_agent_cancel(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut session_id : String? = None
  let mut instance : @app.InstanceName? = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      "--format" => format = parse_format(r.value(arg, inline))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ =>
        match session_id {
          None => session_id = Some(arg)
          Some(_) => raise UnexpectedArgument(arg)
        }
    }
  }
  guard session_id is Some(sid) else { raise MissingArgument("SESSION_ID") }
  AgentCancel({ session_id: sid, instance: { instance, format, }, })
}

///|
pub extend AgentProvidersRequest with Eq::{not_equal, equal}

///|
pub extend AgentProvidersRequest with @debug.Debug::{to_repr}

///|
pub extend AgentStartRequest with Eq::{not_equal, equal}

///|
pub extend AgentStartRequest with @debug.Debug::{to_repr}

///|
pub extend AgentSendRequest with Eq::{not_equal, equal}

///|
pub extend AgentSendRequest with @debug.Debug::{to_repr}

///|
pub extend AgentSessionsRequest with Eq::{not_equal, equal}

///|
pub extend AgentSessionsRequest with @debug.Debug::{to_repr}

///|
pub extend AgentShowRequest with Eq::{not_equal, equal}

///|
pub extend AgentShowRequest with @debug.Debug::{to_repr}

///|
pub extend AgentCancelRequest with Eq::{not_equal, equal}

///|
pub extend AgentCancelRequest with @debug.Debug::{to_repr}
