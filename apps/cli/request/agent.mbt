// Argument types and parser helpers for `mission-control agent` subcommands.

///|
/// `agent providers`: optional workspace target and instance/format options.
#derive(Eq, Debug)
pub(all) struct AgentProvidersRequest {
  workspace : String?
  instance : InstanceRequest
}

///|
/// `agent actions`: lists available authoring actions and their target scopes.
#derive(Eq, Debug)
pub(all) struct AgentActionsRequest {
  workspace : String?
  instance : InstanceRequest
}

///|
/// Parsed `--target` flag value for `agent start` before binding a resolved
/// workspace ID.
#derive(Eq, Debug)
pub(all) enum AgentTargetSpec {
  WorkspaceSpec
  DocumentPathSpec(String)
  ResourceIdSpec(String)
  PartRangeSpec(path~ : String, part_id~ : String)
  DictionarySpec(graph_id~ : String?)
  RulePackSpec(String)
  ExplicitDto(@app.AgentActionTargetDto)
  /// Bare relative path inferred from the chosen `--action` at execution time.
  BarePathSpec(String)
}

///|
/// `agent start`: starts a new AI agent session and streams its first turn.
#derive(Eq, Debug)
pub(all) struct AgentStartRequest {
  provider : String?
  workspace : String?
  mutation_policy : @app.AgentMutationPolicyDto?
  model : String?
  action : String?
  target : AgentTargetSpec?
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
/// `agent apply`: atomically applies one verified single-file proposal.
#derive(Eq, Debug)
pub(all) struct AgentApplyRequest {
  session_id : String
  turn_id : String
  proposal_id : String
  expected_fingerprint : String?
  instance : InstanceRequest
}

///|
fn parse_agent_target(
  option : String,
  raw : String,
) -> AgentTargetSpec raise UsageError {
  let trimmed = raw.trim().to_owned()
  if trimmed.is_empty() {
    raise InvalidValue(option, raw, "target must not be empty")
  }
  if trimmed.has_prefix("{") {
    let parsed = @json.parse(trimmed) catch {
      _ =>
        raise InvalidValue(
          option, raw, "JSON target must be a valid AgentActionTarget JSON object",
        )
    }
    let dto : @app.AgentActionTargetDto = @json.from_json(parsed) catch {
      _ =>
        raise InvalidValue(
          option, raw, "JSON target must decode to an AgentActionTarget",
        )
    }
    return ExplicitDto(dto)
  }
  if trimmed == "workspace" {
    return WorkspaceSpec
  }
  if trimmed == "dict" || trimmed == "dictionary" {
    return DictionarySpec(graph_id=None)
  }
  if trimmed.has_prefix("doc:") {
    let p = trimmed[4:].to_owned()
    if p.is_empty() {
      raise InvalidValue(option, raw, "doc: target requires a path")
    }
    return DocumentPathSpec(p)
  }
  if trimmed.has_prefix("resource:") {
    let id = trimmed[9:].to_owned()
    if id.is_empty() {
      raise InvalidValue(option, raw, "resource: target requires a resource ID")
    }
    return ResourceIdSpec(id)
  }
  if trimmed.has_prefix("part:") {
    let body = trimmed[5:].to_owned()
    match body.find("#") {
      Some(idx) if idx > 0 && idx + 1 < body.length() =>
        return PartRangeSpec(
          path=body[:idx].to_owned(),
          part_id=body[idx + 1:].to_owned(),
        )
      _ =>
        raise InvalidValue(
          option, raw, "part: target must use format part:<path>#<part_id>",
        )
    }
  }
  if trimmed.has_prefix("dict:") {
    let g = trimmed[5:].to_owned()
    return DictionarySpec(graph_id=if g.is_empty() { None } else { Some(g) })
  }
  if trimmed.has_prefix("rule:") {
    let p = trimmed[5:].to_owned()
    if p.is_empty() {
      raise InvalidValue(option, raw, "rule: target requires a pack path")
    }
    return RulePackSpec(p)
  }
  if trimmed.has_prefix("pack:") {
    let p = trimmed[5:].to_owned()
    if p.is_empty() {
      raise InvalidValue(option, raw, "pack: target requires a pack path")
    }
    return RulePackSpec(p)
  }
  BarePathSpec(trimmed)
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
fn parse_agent_actions(args : ArrayView[String]) -> Request raise UsageError {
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
  AgentActions({ workspace, instance: { instance, format, }, })
}

///|
fn parse_agent_start(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut provider : String? = None
  let mut workspace : String? = None
  let mut mutation_policy : @app.AgentMutationPolicyDto? = None
  let mut model : String? = None
  let mut action : String? = None
  let mut target : AgentTargetSpec? = None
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
      "--action" | "-a" => action = Some(r.value(arg, inline))
      "--target" | "-t" =>
        target = Some(parse_agent_target(arg, r.value(arg, inline)))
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
        action,
        target,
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
fn parse_agent_apply(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut expected_fingerprint : String? = None
  let mut instance : @app.InstanceName? = None
  let mut format = Text
  let pos : Array[String] = []
  while r.next() is Some((arg, inline)) {
    match arg {
      "--expected-fingerprint" =>
        expected_fingerprint = Some(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      "--format" => format = parse_format(r.value(arg, inline))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ => pos.push(arg)
    }
  }
  match pos {
    [session_id, turn_id, proposal_id] =>
      AgentApply({
        session_id,
        turn_id,
        proposal_id,
        expected_fingerprint,
        instance: { instance, format, },
      })
    [] => raise MissingArgument("SESSION_ID")
    [_] => raise MissingArgument("TURN_ID")
    [_, _] => raise MissingArgument("PROPOSAL_ID")
    [_, _, _, extra, ..] => raise UnexpectedArgument(extra)
  }
}

///|
pub extend AgentActionsRequest with Eq::{not_equal, equal}

///|
pub extend AgentActionsRequest with @debug.Debug::{to_repr}

///|
pub extend AgentTargetSpec with Eq::{not_equal, equal}

///|
pub extend AgentTargetSpec with @debug.Debug::{to_repr}

///|
pub extend AgentApplyRequest with Eq::{not_equal, equal}

///|
pub extend AgentApplyRequest with @debug.Debug::{to_repr}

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
