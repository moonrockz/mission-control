// `mission-control agent` CLI subcommands (`providers`, `start`, `send`,
// `sessions`, `show`, `cancel`) streaming from the server's authenticated
// local HTTP NDJSON endpoint with text and `v: "0.1.0"` JSONL output.

///|
fn agent_mutation_label(policy : @app.AgentMutationPolicyDto) -> String {
  match policy {
    ReadOnly => "read-only"
    WorkspaceWrite => "workspace-write"
    IsolatedWorktree => "isolated-worktree"
  }
}

///|
fn agent_availability_label(
  avail : @app.AgentProviderAvailabilityDto,
) -> String {
  match avail {
    Available(version~) => "available (\{version})"
    NotFound => "not found"
    Disabled => "disabled"
    Unusable(reason~) => "unusable (\{reason})"
  }
}

///|
fn agent_status_label(status : @app.AgentSessionStatusDto) -> String {
  match status {
    Uninitialized => "uninitialized"
    Ready => "ready"
    Running => "running"
    Cancelling => "cancelling"
    Failed => "failed"
    Closed => "closed"
  }
}

///|
fn agent_failure_code(failure : LaunchFailure) -> String {
  match failure {
    OwnedByOtherInstance(..) => "owned_by_other_instance"
    Refused(_) => "refused"
    UnsupportedCommand(_) => "unsupported_command"
    NotReachable(_) => "not_reachable"
    PortInUse(_) => "port_in_use"
    NotStarted(..) => "not_started"
    AlreadyRunning(_) => "already_running"
    Ended(_) => "server_ended"
    NoRuntime(_) => "no_runtime"
    NoBaseFolder(_) => "no_base_folder"
    NotReadable(..) => "not_readable"
    DesktopMissing(..) => "desktop_missing"
    DesktopNotStarted(..) => "desktop_not_started"
  }
}

///|
fn agent_failure_message(failure : LaunchFailure) -> String {
  match failure {
    OwnedByOtherInstance(message~, ..) => message
    Refused(msg) | UnsupportedCommand(msg) => msg
    NotReachable(msg) => msg
    PortInUse(port) => "Port \{port.to_int()} is already in use."
    NotStarted(reason~, ..) => reason
    AlreadyRunning(info) =>
      "Instance \{info.instance.to_string()} is already running."
    Ended(msg) => msg
    NoRuntime(msg) => msg
    NoBaseFolder(err) => err.message()
    NotReadable(path~, reason~) => "\{path}: \{reason}"
    DesktopMissing(..) => "Desktop app is not installed."
    DesktopNotStarted(reason~, ..) => reason
  }
}

///|
async fn emit_agent_failure(
  host : Host,
  format : @request.OutputFormat,
  code : String,
  message : String,
) -> Outcome noraise {
  match format {
    Jsonl => {
      let line = @app.encode_agent_cli_record(AgentErrorRecord(code~, message~))
      (host.write)(Stdout(line))
      (host.write)(Stderr("mission-control: \{message}"))
    }
    Text => (host.write)(Stderr("mission-control: \{message}"))
  }
  { lines: [], exit: ExitCode::failure(), }
}

///|
fn resolve_agent_workspace_arg(
  host : Host,
  raw_workspace : String?,
) -> String raise @request.UsageError {
  match raw_workspace {
    Some(raw) => {
      if raw.has_prefix("urn:mc:ws:") {
        return raw
      }
      if host.working_folder() is Some(current) {
        let resolved = @core.FolderPath::resolve(raw, current) catch {
          _ =>
            raise @request.UsageError::InvalidValue(
              "--workspace", raw, "must be a valid folder path or workspace ID",
            )
        }
        resolved.to_string()
      } else {
        raw
      }
    }
    None =>
      match host.working_folder() {
        Some(current) => current.to_string()
        None => host.working_dir
      }
  }
}

///|
fn agent_target_kind_label(kind : @app.AgentActionTargetKindDto) -> String {
  match kind {
    WorkspaceKind => "workspace"
    DocumentPathKind => "document"
    ResourceIdKind => "resource"
    PartRangeKind => "part"
    FindingRefKind => "finding"
    DictionaryTargetKind => "dictionary"
    RulePackTargetKind => "rule-pack"
    ProductFormKind => "product-form"
  }
}

///|
fn resolve_agent_target_dto(
  workspace_id : String,
  action : String?,
  spec : @request.AgentTargetSpec?,
) -> @app.AgentActionTargetDto? {
  match spec {
    None => None
    Some(WorkspaceSpec) => Some(WorkspaceTarget(workspace_id~))
    Some(DocumentPathSpec(path)) => Some(DocumentPath(workspace_id~, path~))
    Some(ResourceIdSpec(resource_id)) =>
      Some(ResourceTarget(workspace_id~, resource_id~))
    Some(PartRangeSpec(path~, part_id~)) =>
      Some(PartRange(workspace_id~, path~, part_id~))
    Some(DictionarySpec(graph_id~)) =>
      Some(DictionaryTarget(workspace_id~, graph_id~))
    Some(RulePackSpec(pack_path)) =>
      Some(RulePackTarget(workspace_id~, pack_path~))
    Some(ExplicitDto(dto)) => Some(dto)
    Some(BarePathSpec(raw)) =>
      match action.bind(@core.AuthoringAction::parse) {
        Some(AuthorRegoRule) =>
          Some(RulePackTarget(workspace_id~, pack_path=raw))
        Some(AuthorDataDictionary) =>
          Some(DictionaryTarget(workspace_id~, graph_id=Some(raw)))
        _ => Some(DocumentPath(workspace_id~, path=raw))
      }
  }
}

///|
async fn agent_actions(
  host : Host,
  request : @request.AgentActionsRequest,
) -> Outcome raise @request.UsageError {
  let cmd = ProjectCommand::of(host, request.instance)
  let ws_id : String? = match request.workspace {
    Some(_) => Some(resolve_agent_workspace_arg(host, request.workspace))
    None => None
  }
  let server = cmd.server() catch {
    failure =>
      return emit_agent_failure(
        host,
        request.instance.format,
        agent_failure_code(failure),
        agent_failure_message(failure),
      )
  }
  let actions = host.call(server, @app.list_agent_actions, {
    workspace_id: ws_id,
  }) catch {
    failure =>
      return emit_agent_failure(
        host,
        request.instance.format,
        agent_failure_code(failure),
        agent_failure_message(failure),
      )
  }
  match request.instance.format {
    Jsonl =>
      for action in actions {
        (host.write)(
          Stdout(@app.encode_agent_cli_record(AgentActionRecord(action))),
        )
      }
    Text => {
      let rows : Array[Array[String]] = []
      for a in actions {
        let targets = a.supported_targets
          .map(agent_target_kind_label)
          .join(", ")
        rows.push([
          a.id,
          a.display_name,
          agent_mutation_label(a.default_mutation_policy),
          targets,
        ])
      }
      for line in columns(rows) {
        (host.write)(Stdout(line))
      }
    }
  }
  { lines: [], exit: ExitCode::success(), }
}

///|
async fn agent_providers(
  host : Host,
  request : @request.AgentProvidersRequest,
) -> Outcome raise @request.UsageError {
  let cmd = ProjectCommand::of(host, request.instance)
  let ws_id : String? = match request.workspace {
    Some(_) => Some(resolve_agent_workspace_arg(host, request.workspace))
    None => None
  }
  let server = cmd.server() catch {
    failure =>
      return emit_agent_failure(
        host,
        request.instance.format,
        agent_failure_code(failure),
        agent_failure_message(failure),
      )
  }
  let providers = host.call(server, @app.list_agent_providers, {
    workspace_id: ws_id,
  }) catch {
    failure =>
      return emit_agent_failure(
        host,
        request.instance.format,
        agent_failure_code(failure),
        agent_failure_message(failure),
      )
  }
  match request.instance.format {
    Jsonl =>
      for provider in providers {
        (host.write)(
          Stdout(@app.encode_agent_cli_record(AgentProviderRecord(provider))),
        )
      }
    Text => {
      let rows : Array[Array[String]] = []
      for p in providers {
        let modes = if p.effective_allowed_mutations.is_empty() {
          "-"
        } else {
          p.effective_allowed_mutations.map(agent_mutation_label).join(", ")
        }
        let tags : Array[String] = []
        if p.is_default {
          tags.push("default")
        }
        if p.is_preferred {
          tags.push("preferred")
        }
        let suffix = if tags.is_empty() {
          ""
        } else {
          " [" + tags.join(", ") + "]"
        }
        rows.push([
          p.id + suffix,
          agent_availability_label(p.availability),
          modes,
        ])
      }
      for line in columns(rows) {
        (host.write)(Stdout(line))
      }
    }
  }
  { lines: [], exit: ExitCode::success(), }
}

///|
async fn agent_sessions(
  host : Host,
  request : @request.AgentSessionsRequest,
) -> Outcome raise @request.UsageError {
  let cmd = ProjectCommand::of(host, request.instance)
  let ws_id : String? = match request.workspace {
    Some(_) => Some(resolve_agent_workspace_arg(host, request.workspace))
    None => None
  }
  let server = cmd.server() catch {
    failure =>
      return emit_agent_failure(
        host,
        request.instance.format,
        agent_failure_code(failure),
        agent_failure_message(failure),
      )
  }
  let sessions = host.call(server, @app.list_agent_sessions, {
    workspace_id: ws_id,
  }) catch {
    failure =>
      return emit_agent_failure(
        host,
        request.instance.format,
        agent_failure_code(failure),
        agent_failure_message(failure),
      )
  }
  match request.instance.format {
    Jsonl =>
      for session in sessions {
        (host.write)(
          Stdout(@app.encode_agent_cli_record(AgentSessionRecord(session))),
        )
      }
    Text =>
      if sessions.is_empty() {
        (host.write)(Stdout("No agent sessions."))
      } else {
        let rows : Array[Array[String]] = []
        for s in sessions {
          rows.push([
            s.session_id,
            s.provider_id,
            agent_status_label(s.status),
            "\{s.turn_count} turn(s)",
            s.workspace_id,
          ])
        }
        for line in columns(rows) {
          (host.write)(Stdout(line))
        }
      }
  }
  { lines: [], exit: ExitCode::success(), }
}

///|
/// Returns `true` for session events included in the stable `v: "0.1.0"` CLI
/// JSONL event stream. Newer additive server events such as
/// `ProvenanceRecorded` are withheld from CLI `v: "0.1.0"` JSONL so existing
/// `0.1.0` decoders never fail with `MalformedRecord`.
fn is_cli_v010_event(ev : @app.AgentSessionEvent) -> Bool {
  !(ev.payload is ProvenanceRecorded(..))
}

///|
async fn agent_show(
  host : Host,
  request : @request.AgentShowRequest,
) -> Outcome raise @request.UsageError {
  let cmd = ProjectCommand::of(host, request.instance)
  let server = cmd.server() catch {
    failure =>
      return emit_agent_failure(
        host,
        request.instance.format,
        agent_failure_code(failure),
        agent_failure_message(failure),
      )
  }
  let detail = host.call(server, @app.read_agent_session, {
    session_id: request.session_id,
    after_sequence: Some(0L),
  }) catch {
    failure =>
      return emit_agent_failure(
        host,
        request.instance.format,
        agent_failure_code(failure),
        agent_failure_message(failure),
      )
  }
  match request.instance.format {
    Jsonl => {
      (host.write)(
        Stdout(@app.encode_agent_cli_record(AgentSessionRecord(detail.summary))),
      )
      for ev in detail.events {
        if is_cli_v010_event(ev) {
          (host.write)(
            Stdout(@app.encode_agent_cli_record(AgentEventRecord(ev))),
          )
        }
      }
    }
    Text => {
      let s = detail.summary
      (host.write)(
        Stdout(
          "Session \{s.session_id} (\{s.provider_id}, \{agent_status_label(s.status)}, \{agent_mutation_label(s.mutation_policy)})",
        ),
      )
      (host.write)(Stdout("Workspace: \{s.workspace_id}"))
      for turn in detail.turns {
        (host.write)(Stdout(""))
        (host.write)(Stdout("[\{turn.turn_id}] > \{turn.prompt}"))
        let body = if !turn.answer.is_empty() {
          turn.answer
        } else {
          turn.streamed_text
        }
        if !body.is_empty() {
          (host.write)(Stdout(body))
        }
      }
    }
  }
  { lines: [], exit: ExitCode::success(), }
}

///|
async fn stream_turn_and_finish(
  host : Host,
  server : ServerInfo,
  format : @request.OutputFormat,
  session_id : String,
  turn_id : String,
  start_sequence : Int64,
) -> Outcome noraise {
  let terminal_status : Ref[@app.AgentTurnTerminalStatusDto?] = Ref(None)
  let terminal_usage : Ref[@app.AgentUsageDto?] = Ref(None)
  let streamed_any_text : Ref[Bool] = Ref(false)
  let final_answer : Ref[String] = Ref("")
  let after = if start_sequence > 0L { start_sequence - 1L } else { 0L }
  let stream_err : LaunchFailure? = try {
    host.launcher.stream_agent_session(
      server,
      session_id~,
      after~,
      turn_id=Some(turn_id),
      on_event=async fn(ev) noraise {
        match format {
          Jsonl =>
            if is_cli_v010_event(ev) {
              (host.write)(
                Stdout(@app.encode_agent_cli_record(AgentEventRecord(ev))),
              )
            }
          Text =>
            match ev.payload {
              TextDelta(text~, ..) =>
                if !text.is_empty() {
                  streamed_any_text.val = true
                  (host.write)(StdoutText(text))
                }
              TurnCompleted(answer~, ..) => final_answer.val = answer
              ProposalRecorded(proposal~, ..) =>
                (host.write)(
                  Stderr(
                    "Proposal \{proposal.proposal_id}: \{proposal.target_path} (\{proposal.summary})",
                  ),
                )
              VerificationAttached(report~, ..) => {
                let status_label = match report.status {
                  Passed => "passed"
                  PassedWithWarnings => "passed with warnings"
                  Failed => "failed"
                }
                let delta_suffix = match report.score_delta {
                  Some(sd) =>
                    " [score \{sd.before} -> \{sd.after}, delta \{sd.delta}]"
                  None => ""
                }
                (host.write)(
                  Stderr("Verification: \{status_label}\{delta_suffix}"),
                )
              }
              _ => ()
            }
        }
        match ev.payload {
          TurnCompleted(turn_id=tid, usage~, ..) if tid == turn_id => {
            terminal_status.val = Some(Completed)
            terminal_usage.val = usage
          }
          TurnFailed(turn_id=tid, reason~, usage~) if tid == turn_id => {
            terminal_status.val = Some(Failed(reason~))
            terminal_usage.val = usage
          }
          TurnCancelled(turn_id=tid, usage~) if tid == turn_id => {
            terminal_status.val = Some(Cancelled)
            terminal_usage.val = usage
          }
          TurnInterrupted(turn_id=tid, reason~, usage~) if tid == turn_id => {
            terminal_status.val = Some(Interrupted(reason~))
            terminal_usage.val = usage
          }
          _ => ()
        }
      },
    )
    None
  } catch {
    failure => Some(failure)
  }
  if stream_err is Some(failure) {
    return emit_agent_failure(
      host,
      format,
      agent_failure_code(failure),
      agent_failure_message(failure),
    )
  }
  let status : @app.AgentTurnTerminalStatusDto = match terminal_status.val {
    Some(s) => s
    None =>
      Interrupted(reason="Agent event stream ended without a terminal record.")
  }
  match format {
    Jsonl =>
      (host.write)(
        Stdout(
          @app.encode_agent_cli_record(
            AgentTurnResultRecord(
              session_id~,
              turn_id~,
              status~,
              usage=terminal_usage.val,
            ),
          ),
        ),
      )
    Text => {
      if streamed_any_text.val {
        (host.write)(Stdout(""))
      } else if !final_answer.val.is_empty() {
        (host.write)(Stdout(final_answer.val))
      }
      match status {
        Completed => ()
        Cancelled => (host.write)(Stderr("Turn \{turn_id} cancelled."))
        Failed(reason~) =>
          (host.write)(Stderr("mission-control: turn failed: \{reason}"))
        Interrupted(reason~) =>
          (host.write)(Stderr("mission-control: turn interrupted: \{reason}"))
      }
    }
  }
  let exit_code = ExitCode::ExitCode(status.exit_code()) catch {
    _ => ExitCode::failure()
  }
  { lines: [], exit: exit_code, }
}

///|
async fn agent_start(
  host : Host,
  request : @request.AgentStartRequest,
) -> Outcome raise @request.UsageError {
  let cmd = ProjectCommand::of(host, request.instance)
  let workspace_id = resolve_agent_workspace_arg(host, request.workspace)
  let server = cmd.server() catch {
    failure =>
      return emit_agent_failure(
        host,
        request.instance.format,
        agent_failure_code(failure),
        agent_failure_message(failure),
      )
  }
  let target = resolve_agent_target_dto(
    workspace_id,
    request.action,
    request.target,
  )
  let reply = host.call(server, @app.start_agent_session, {
    view_context: None,
    provider_id: request.provider,
    workspace_id,
    prompt: request.prompt,
    mutation_policy: request.mutation_policy,
    model: request.model,
    action: request.action,
    target,
    effort: None,
    client_request_id: None,
  }) catch {
    failure =>
      return emit_agent_failure(
        host,
        request.instance.format,
        agent_failure_code(failure),
        agent_failure_message(failure),
      )
  }
  if request.instance.format is Text {
    (host.write)(Stderr("Session: \{reply.session_id}"))
  }
  stream_turn_and_finish(
    host,
    server,
    request.instance.format,
    reply.session_id,
    reply.turn_id,
    reply.start_sequence,
  )
}

///|
async fn agent_send(
  host : Host,
  request : @request.AgentSendRequest,
) -> Outcome raise @request.UsageError {
  let cmd = ProjectCommand::of(host, request.instance)
  let server = cmd.server() catch {
    failure =>
      return emit_agent_failure(
        host,
        request.instance.format,
        agent_failure_code(failure),
        agent_failure_message(failure),
      )
  }
  let reply = host.call(server, @app.send_agent_turn, {
    session_id: request.session_id,
    prompt: request.prompt,
    model: None,
    effort: None,
    client_request_id: None,
  }) catch {
    failure =>
      return emit_agent_failure(
        host,
        request.instance.format,
        agent_failure_code(failure),
        agent_failure_message(failure),
      )
  }
  stream_turn_and_finish(
    host,
    server,
    request.instance.format,
    reply.session_id,
    reply.turn_id,
    reply.start_sequence,
  )
}

///|
async fn agent_cancel(
  host : Host,
  request : @request.AgentCancelRequest,
) -> Outcome raise @request.UsageError {
  let cmd = ProjectCommand::of(host, request.instance)
  let server = cmd.server() catch {
    failure =>
      return emit_agent_failure(
        host,
        request.instance.format,
        agent_failure_code(failure),
        agent_failure_message(failure),
      )
  }
  let reply = host.call(server, @app.cancel_agent_session, {
    session_id: request.session_id,
  }) catch {
    failure =>
      return emit_agent_failure(
        host,
        request.instance.format,
        agent_failure_code(failure),
        agent_failure_message(failure),
      )
  }
  match request.instance.format {
    Jsonl => {
      let detail = host.call(server, @app.read_agent_session, {
        session_id: request.session_id,
        after_sequence: None,
      }) catch {
        failure =>
          return emit_agent_failure(
            host,
            request.instance.format,
            agent_failure_code(failure),
            agent_failure_message(failure),
          )
      }
      (host.write)(
        Stdout(@app.encode_agent_cli_record(AgentSessionRecord(detail.summary))),
      )
    }
    Text =>
      match reply.turn_id {
        Some(tid) =>
          (host.write)(
            Stdout(
              "Cancellation requested for session \{reply.session_id} turn \{tid} (\{agent_status_label(reply.status)}).",
            ),
          )
        None =>
          (host.write)(
            Stdout(
              "Session \{reply.session_id} has no active turn (\{agent_status_label(reply.status)}).",
            ),
          )
      }
  }
  { lines: [], exit: ExitCode::success(), }
}

///|
async fn agent_apply(
  host : Host,
  request : @request.AgentApplyRequest,
) -> Outcome raise @request.UsageError {
  let cmd = ProjectCommand::of(host, request.instance)
  let server = cmd.server() catch {
    failure =>
      return emit_agent_failure(
        host,
        request.instance.format,
        agent_failure_code(failure),
        agent_failure_message(failure),
      )
  }
  let reply = host.call(server, @app.apply_agent_proposal, {
    session_id: request.session_id,
    turn_id: request.turn_id,
    proposal_id: request.proposal_id,
    expected_fingerprint: request.expected_fingerprint,
  }) catch {
    failure =>
      return emit_agent_failure(
        host,
        request.instance.format,
        agent_failure_code(failure),
        agent_failure_message(failure),
      )
  }
  let ok = match reply {
    Applied(..) | AlreadyApplied(..) => true
    StaleConflict(..)
    | BlockedByVerification(..)
    | NotFound(..)
    | OutOfScope(..)
    | ApplyFailed(..) => false
  }
  match request.instance.format {
    Jsonl =>
      (host.write)(
        Stdout(@app.encode_agent_cli_record(AgentProposalApplyRecord(reply))),
      )
    Text =>
      match reply {
        Applied(proposal_id~, target_path~, applied_fingerprint~, ..) =>
          (host.write)(
            Stdout(
              "Applied proposal \{proposal_id} to \{target_path} (\{applied_fingerprint}).",
            ),
          )
        AlreadyApplied(proposal_id~, target_path~) =>
          (host.write)(
            Stdout(
              "Proposal \{proposal_id} was already applied to \{target_path}.",
            ),
          )
        StaleConflict(target_path~, reason~, ..) =>
          (host.write)(
            Stderr(
              "mission-control: stale conflict on \{target_path}: \{reason}",
            ),
          )
        BlockedByVerification(reason~, ..) =>
          (host.write)(
            Stderr(
              "mission-control: proposal blocked by verification: \{reason}",
            ),
          )
        OutOfScope(target_path~, reason~) =>
          (host.write)(
            Stderr(
              "mission-control: target '\{target_path}' out of scope: \{reason}",
            ),
          )
        NotFound(reason~) =>
          (host.write)(Stderr("mission-control: proposal not found: \{reason}"))
        ApplyFailed(reason~) =>
          (host.write)(
            Stderr("mission-control: proposal apply failed: \{reason}"),
          )
      }
  }
  {
    lines: [],
    exit: if ok {
      ExitCode::success()
    } else {
      ExitCode::failure()
    },
  }
}
