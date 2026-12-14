// `mission-control ledger` CLI commands (`discover`, `revise`, `defer`,
// `withdraw`, `handoff`, `show`, `list`) calling the shared server workflow
// ledger RPC contract.

///|
let ledger_list_header : Array[String] = [
  "DISCOVERY", "TITLE", "LIFECYCLE", "CURRENT REV", "HANDOFF REV", "REVISIONS", "PUBLICATION",
]

///|
fn ledger_lifecycle_text(lifecycle : @app.WireDiscoveryLifecycle) -> String {
  match lifecycle {
    Active => "Active"
    Deferred(rationale~, producer~, ..) =>
      "Deferred by \{producer.to_string()} (\{rationale.to_string()})"
    Withdrawn(rationale~, producer~, ..) =>
      "Withdrawn by \{producer.to_string()} (\{rationale.to_string()})"
  }
}

///|
fn ledger_summary_row(s : @app.WireLedgerDiscoverySummary) -> Array[String] {
  [
    s.discovery_id.to_string(),
    s.title.to_string(),
    s.lifecycle.label(),
    match s.current_revision {
      Some(r) => "r\{r.to_int()}"
      None => "-"
    },
    match s.latest_handoff_revision {
      Some(r) => "r\{r.to_int()}"
      None => "-"
    },
    s.revision_count.to_string(),
    s.freshness.publication_state.label(),
  ]
}

///|
fn ledger_detail_text(d : @app.WireLedgerDiscoveryDetail) -> String {
  let lines : Array[String] = []
  lines.push(
    "Discovery: \{d.discovery_id.to_string()} (\{d.title.to_string()})",
  )
  lines.push("Project: \{d.project.to_string()}")
  lines.push("Lifecycle: \{ledger_lifecycle_text(d.lifecycle)}")
  lines.push(
    "Producer: \{d.producer.to_string()}  Source: \{d.source_ref.to_string()}",
  )
  lines.push("Rationale: \{d.rationale.to_string()}")
  let journal_label = if d.freshness.journal_configured {
    "configured"
  } else {
    "disabled"
  }
  lines.push(
    "Freshness: seq=\{d.freshness.local_sequence}  publication=\{d.freshness.publication_state.label()}  journal=\{journal_label}  verified_at=\{d.freshness.verified_at.iso8601()}",
  )
  if !d.revisions.is_empty() {
    lines.push("")
    lines.push("Revisions:")
    for rev in d.revisions {
      let sup = match rev.supersedes {
        Some(prev) => " (supersedes r\{prev.to_int()})"
        None => ""
      }
      let ho = match rev.handoff {
        Some(h) =>
          " [handed off: \{h.workflow.to_string()} @ \{h.workflow_digest.to_string()}]"
        None => ""
      }
      lines.push(
        "  - r\{rev.revision.to_int()} [\{rev.status.label()}]\{sup}\{ho}",
      )
      lines.push(
        "      source: \{rev.source_ref.to_string()}  digest: \{rev.source_digest.to_string()}",
      )
      if rev.intent_uri is Some(uri) {
        lines.push("      intent_uri: \{uri.to_string()}")
      }
      lines.push(
        "      producer: \{rev.producer.to_string()}  rationale: \{rev.rationale.to_string()}",
      )
    }
  }
  if !d.handoffs.is_empty() {
    lines.push("")
    lines.push("Handoffs:")
    for h in d.handoffs {
      let evs = h.evidence_refs
        .iter()
        .map(e => e.to_string())
        .collect()
        .join(", ")
      lines.push(
        "  - r\{h.revision.to_int()} gate=\{h.gate.to_string()} workflow=\{h.workflow.to_string()} (\{h.workflow_digest.to_string()})",
      )
      lines.push("      intent_uri: \{h.intent_uri.to_string()}")
      lines.push("      source_digest: \{h.source_digest.to_string()}")
      lines.push("      evidence: \{evs}")
      lines.push(
        "      producer: \{h.producer.to_string()}  rationale: \{h.rationale.to_string()}",
      )
    }
  }
  if !d.decisions.is_empty() {
    lines.push("")
    lines.push("History:")
    for dec in d.decisions {
      let rev_tag = match dec.revision {
        Some(r) => " r\{r.to_int()}"
        None => ""
      }
      lines.push(
        "  #\{dec.sequence} \{dec.decision.label()}\{rev_tag} by \{dec.producer.to_string()}: \{dec.rationale.to_string()}",
      )
    }
  }
  lines.join("\n")
}

///|
async fn connect_ledger_project(
  host : Host,
  command : ProjectCommand,
  project_arg : String?,
) -> Result[(ServerInfo, Array[@app.Project], @app.Project), Outcome] noraise {
  let (server, projects) = match connect_intent_server(host, command) {
    Ok(pair) => pair
    Err(outcome) => return Err(outcome)
  }
  let project = match project_arg {
    Some(argument) =>
      host.find_project(projects, argument) catch {
        error => return Err(command.no_project(argument, error))
      }
    None => {
      let current = host.current_project_target(server, projects) catch {
        failure => return Err(command.launch_failure(failure))
      }
      guard current is Some((project, _)) else {
        return Err(
          command.writer.fail(
            "no project contains \{host.working_dir}. To add a project: mission-control project add\{command.selection.option} <folder>",
          ),
        )
      }
      project
    }
  }
  Ok((server, projects, project))
}

///|
fn finish_ledger_reply(
  command : ProjectCommand,
  reply : @app.LedgerDiscoveryReply,
) -> Outcome {
  match reply {
    Ready(detail~) => {
      command.writer.record(
        WorkflowLedgerDiscovery(
          @output.WorkflowLedgerDiscoveryRecord::from_detail(detail),
        ),
        ledger_detail_text(detail),
      )
      command.writer.done(ExitCode::success())
    }
    NotFound(discovery_id~) =>
      command.writer.fail(
        "workflow ledger discovery '\{discovery_id.to_string()}' was not found",
      )
    Refused(code~, reason~) =>
      command.writer.fail("[\{code.label()}] \{reason}")
  }
}

///|
async fn ledger_discover(
  host : Host,
  request : @request.LedgerDiscoverRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request.instance)
  let (server, _projects, project) = match
    connect_ledger_project(host, command, request.project) {
    Ok(triple) => triple
    Err(outcome) => return outcome
  }
  let reply = host.call(server, @app.record_ledger_discovery, {
    project: project.id,
    discovery_id: request.discovery_id,
    title: request.title,
    producer: request.producer,
    source_ref: request.source_ref,
    rationale: request.rationale,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  finish_ledger_reply(command, reply)
}

///|
async fn ledger_revise(
  host : Host,
  request : @request.LedgerReviseRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request.instance)
  let (server, projects, project) = match
    connect_ledger_project(host, command, request.project) {
    Ok(triple) => triple
    Err(outcome) => return outcome
  }
  let workspace : @app.WorkspaceRef? = match request.workspace {
    None => None
    Some(ws_arg) =>
      match
        resolve_intent_workspace_ref(
          host,
          command,
          server,
          projects[:],
          Some(ws_arg),
        ) {
        Ok(ws_ref) => Some(ws_ref)
        Err(outcome) => return outcome
      }
  }
  let reply = host.call(server, @app.record_ledger_revision, {
    project: project.id,
    workspace,
    discovery_id: request.discovery_id,
    source_ref: request.source_ref,
    source_digest: request.source_digest,
    intent_uri: request.intent_uri,
    status: request.status,
    producer: request.producer,
    rationale: request.rationale,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  finish_ledger_reply(command, reply)
}

///|
async fn ledger_disposition(
  host : Host,
  request : @request.LedgerDispositionRequest,
  withdraw~ : Bool,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request.instance)
  let (server, _projects, project) = match
    connect_ledger_project(host, command, request.project) {
    Ok(triple) => triple
    Err(outcome) => return outcome
  }
  let payload : @app.DispositionLedgerDiscoveryRequest = {
    project: project.id,
    discovery_id: request.discovery_id,
    producer: request.producer,
    rationale: request.rationale,
  }
  let reply = if withdraw {
    host.call(server, @app.withdraw_ledger_discovery, payload) catch {
      failure => return command.launch_failure(failure)
    }
  } else {
    host.call(server, @app.defer_ledger_discovery, payload) catch {
      failure => return command.launch_failure(failure)
    }
  }
  finish_ledger_reply(command, reply)
}

///|
async fn ledger_handoff(
  host : Host,
  request : @request.LedgerHandoffRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request.instance)
  let (server, projects, project) = match
    connect_ledger_project(host, command, request.project) {
    Ok(triple) => triple
    Err(outcome) => return outcome
  }
  let workspace : @app.WorkspaceRef? = match request.workspace {
    None => None
    Some(ws_arg) =>
      match
        resolve_intent_workspace_ref(
          host,
          command,
          server,
          projects[:],
          Some(ws_arg),
        ) {
        Ok(ws_ref) => Some(ws_ref)
        Err(outcome) => return outcome
      }
  }
  let reply = host.call(server, @app.record_ledger_handoff, {
    project: project.id,
    workspace,
    discovery_id: request.discovery_id,
    revision: request.revision,
    expected_source_digest: request.expected_source_digest,
    evidence_refs: request.evidence_refs,
    producer: request.producer,
    rationale: request.rationale,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  finish_ledger_reply(command, reply)
}

///|
async fn ledger_show(
  host : Host,
  request : @request.LedgerShowRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request.instance)
  let (server, _projects, project) = match
    connect_ledger_project(host, command, request.project) {
    Ok(triple) => triple
    Err(outcome) => return outcome
  }
  let reply = host.call(server, @app.show_ledger_discovery, {
    project: project.id,
    discovery_id: request.discovery_id,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  finish_ledger_reply(command, reply)
}

///|
async fn ledger_list(
  host : Host,
  project_arg : String?,
  request : @request.InstanceRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request)
  let (server, _projects, project) = match
    connect_ledger_project(host, command, project_arg) {
    Ok(triple) => triple
    Err(outcome) => return outcome
  }
  let reply = host.call(server, @app.list_ledger_discoveries, project.id) catch {
    failure => return command.launch_failure(failure)
  }
  match reply {
    Refused(code~, reason~) =>
      command.writer.fail("[\{code.label()}] \{reason}")
    Ready(discoveries~, freshness~, ..) => {
      if discoveries.is_empty() {
        let journal_label = if freshness.journal_configured {
          "configured"
        } else {
          "disabled"
        }
        command.writer.message(
          "No workflow ledger discoveries found (publication=\{freshness.publication_state.label()}, journal=\{journal_label}).",
        )
        return command.writer.done(ExitCode::success())
      }
      let rows = [ledger_list_header]
      for d in discoveries {
        rows.push(ledger_summary_row(d))
      }
      let lines = columns(rows)
      if request.format is Text {
        command.writer.lines.push(Stdout(lines[0]))
      }
      for i, d in discoveries {
        command.writer.record(
          WorkflowLedgerDiscovery(
            @output.WorkflowLedgerDiscoveryRecord::from_summary(d),
          ),
          lines[i + 1],
        )
      }
      command.writer.done(ExitCode::success())
    }
  }
}
