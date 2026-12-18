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

///|
fn resolve_entity_spec(
  project : @app.ProjectId,
  spec : @request.LedgerEntitySpec,
) -> @app.WireLedgerEntityRef {
  match spec {
    Effort(effort_id~, effort_kind~) =>
      Effort(project~, effort_id~, effort_kind~)
    DiscoveryRevision(discovery_id~, revision~) =>
      DiscoveryRevision(project~, discovery_id~, revision~)
    WorkItem(work_item_id~) => WorkItem(project~, work_item_id~)
    LiveRun(run_id~) => LiveRun(project~, run_id~)
    PullRequest(forge~, repository~, number~) =>
      PullRequest(project~, forge~, repository~, number~)
    Release(forge~, repository~, tag~) =>
      Release(project~, forge~, repository~, tag~)
    Artifact(source~, source_ref~) => Artifact(project~, source~, source_ref~)
    Milestone(milestone_id~) => Milestone(project~, milestone_id~)
  }
}

///|
fn ledger_links_text(v : @app.WireLedgerLinksView) -> String {
  let lines : Array[String] = []
  lines.push("Project: \{v.project.to_string()}")
  let journal_label = if v.freshness.journal_configured {
    "configured"
  } else {
    "disabled"
  }
  lines.push(
    "Freshness: seq=\{v.freshness.local_sequence}  publication=\{v.freshness.publication_state.label()}  journal=\{journal_label}  verified_at=\{v.freshness.verified_at.iso8601()}",
  )
  if !v.efforts.is_empty() {
    lines.push("")
    lines.push("Efforts:")
    for e in v.efforts {
      lines.push(
        "  - [\{e.effort_kind.label()}] \{e.effort_id.to_string()} (\{e.title.to_string()})  work_items=\{e.distinct_work_item_count}  runs=\{e.distinct_run_count}  prs=\{e.distinct_pull_request_count}  merged_prs=\{e.distinct_merged_pr_count}",
      )
    }
  }
  if !v.links.is_empty() {
    lines.push("")
    lines.push("Links:")
    for l in v.links {
      let state_tag = match l.lifecycle {
        Active => "active"
        Removed(rationale~, ..) => "removed (\{rationale.to_string()})"
      }
      lines.push(
        "  - \{l.link_id.to_string()} [\{state_tag}] \{l.from_ref.display()} --\{l.relation.label()}--> \{l.to_ref.display()}",
      )
    }
  }
  if !v.release_outcomes.is_empty() {
    lines.push("")
    lines.push("Releases:")
    for rel in v.release_outcomes {
      let deliv = match rel.delivered_revision {
        Some(d) => " delivered=\{d.display()}"
        None => ""
      }
      let fb = if rel.feedback_discoveries.is_empty() {
        ""
      } else {
        let names = rel.feedback_discoveries
          .iter()
          .map(d => d.to_string())
          .collect()
          .join(", ")
        " feedback=[\{names}]"
      }
      lines.push(
        "  - \{rel.release.display()} outcome=\{rel.outcome.label()}\{deliv}\{fb}",
      )
    }
  }
  if !v.discrepancies.is_empty() {
    lines.push("")
    lines.push("Discrepancies:")
    for d in v.discrepancies {
      lines.push(
        "  - \{d.subject.display()} claim=\{d.claim_fact_id.to_string()} can_authorize_gate=\{d.can_authorize_gate}: \{d.reason}",
      )
    }
  }
  lines.join("\n")
}

///|
fn finish_ledger_links_reply(
  command : ProjectCommand,
  reply : @app.LedgerLinksReply,
) -> Outcome {
  match reply {
    Ready(view~) => {
      command.writer.record(
        WorkflowLedgerLinks(@output.WorkflowLedgerLinksRecord::from_view(view)),
        ledger_links_text(view),
      )
      command.writer.done(ExitCode::success())
    }
    Refused(code~, reason~) =>
      command.writer.fail("[\{code.label()}] \{reason}")
  }
}

///|
async fn ledger_effort(
  host : Host,
  request : @request.LedgerEffortRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request.instance)
  let (server, _projects, project) = match
    connect_ledger_project(host, command, request.project) {
    Ok(triple) => triple
    Err(outcome) => return outcome
  }
  let reply = host.call(server, @app.register_ledger_effort, {
    project: project.id,
    effort_id: request.effort_id,
    effort_kind: request.effort_kind,
    title: request.title,
    producer: request.producer,
    source: request.source,
    source_revision: request.source_revision,
    effective_at: None,
    rationale: request.rationale,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  finish_ledger_links_reply(command, reply)
}

///|
async fn ledger_link(
  host : Host,
  request : @request.LedgerLinkRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request.instance)
  let (server, _projects, project) = match
    connect_ledger_project(host, command, request.project) {
    Ok(triple) => triple
    Err(outcome) => return outcome
  }
  let from_proj = request.from_project.unwrap_or(project.id)
  let to_proj = request.to_project.unwrap_or(project.id)
  let reply = host.call(server, @app.add_ledger_link, {
    project: project.id,
    link_id: request.link_id,
    from_ref: resolve_entity_spec(from_proj, request.from_entity),
    to_ref: resolve_entity_spec(to_proj, request.to_entity),
    relation: request.relation,
    producer: request.producer,
    source: request.source,
    source_revision: request.source_revision,
    effective_at: None,
    rationale: request.rationale,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  finish_ledger_links_reply(command, reply)
}

///|
async fn ledger_unlink(
  host : Host,
  request : @request.LedgerUnlinkRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request.instance)
  let (server, _projects, project) = match
    connect_ledger_project(host, command, request.project) {
    Ok(triple) => triple
    Err(outcome) => return outcome
  }
  let reply = host.call(server, @app.remove_ledger_link, {
    project: project.id,
    link_id: request.link_id,
    producer: request.producer,
    source: request.source,
    source_revision: request.source_revision,
    effective_at: None,
    rationale: request.rationale,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  finish_ledger_links_reply(command, reply)
}

///|
async fn ledger_observe(
  host : Host,
  request : @request.LedgerObserveRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request.instance)
  let (server, _projects, project) = match
    connect_ledger_project(host, command, request.project) {
    Ok(triple) => triple
    Err(outcome) => return outcome
  }
  let subj_proj = request.subject_project.unwrap_or(project.id)
  let observation : @app.WireLedgerObservationPayload = match
    request.observation {
    PullRequestState(forge~, repository~, number~, state~, authoritative~) =>
      PullRequestStateObserved(
        pr={ project: subj_proj, forge, repository, number, },
        state~,
        authoritative~,
      )
    RunOutcome(run_id~, outcome~) =>
      RunOutcomeObserved(run={ project: subj_proj, run_id, }, outcome~)
    ReleasePublished(forge~, repository~, tag~, delivered_revision~) =>
      ReleasePublished(
        release={ project: subj_proj, forge, repository, tag, },
        delivered_revision=delivered_revision.map(pair => {
          project: subj_proj,
          discovery_id: pair.0,
          revision: pair.1,
        }),
      )
    OutcomeAssessed(subject~, status~, summary~) =>
      OutcomeAssessed(
        subject=resolve_entity_spec(subj_proj, subject),
        status~,
        summary~,
      )
    ReleaseFeedback(
      forge~,
      repository~,
      tag~,
      origin_discovery~,
      origin_revision~,
      followup_discovery~,
      summary~,
    ) =>
      ReleaseFeedbackRecorded(
        release={ project: subj_proj, forge, repository, tag, },
        origin_discovery~,
        origin_revision~,
        followup_discovery~,
        summary~,
      )
  }
  let reply = host.call(server, @app.record_ledger_observation, {
    project: project.id,
    observation,
    producer: request.producer,
    source: request.source,
    source_revision: request.source_revision,
    effective_at: None,
    rationale: request.rationale,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  finish_ledger_links_reply(command, reply)
}

///|
async fn ledger_correct(
  host : Host,
  request : @request.LedgerCorrectRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request.instance)
  let (server, _projects, project) = match
    connect_ledger_project(host, command, request.project) {
    Ok(triple) => triple
    Err(outcome) => return outcome
  }
  let reply = host.call(server, @app.correct_ledger_fact, {
    project: project.id,
    corrects_fact: request.corrects_fact,
    resolution: request.resolution,
    producer: request.producer,
    source: request.source,
    source_revision: request.source_revision,
    effective_at: None,
    rationale: request.rationale,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  finish_ledger_links_reply(command, reply)
}

///|
async fn ledger_links(
  host : Host,
  request : @request.LedgerLinksRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request.instance)
  let (server, _projects, project) = match
    connect_ledger_project(host, command, request.project) {
    Ok(triple) => triple
    Err(outcome) => return outcome
  }
  let reply = host.call(server, @app.show_ledger_links, {
    project: project.id,
    effort_id: request.effort_id,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  finish_ledger_links_reply(command, reply)
}

///|
fn ledger_publication_preview_text(p : @app.WirePublicationPreview) -> String {
  let lines : Array[String] = []
  lines.push("Project: \{p.project.to_string()}")
  lines.push("Branch: \{p.branch.to_string()}")
  lines.push("Workspace: \{p.workspace.to_string()}")
  lines.push("Selection: \{p.selection.label()}")
  lines.push("Confirmation Digest: \{p.selection_digest.to_string()}")
  lines.push(
    "Planned Batches: \{p.batches.length()}  Excluded: \{p.excluded.length()}  Already Published: \{p.already_published_count}  Already Pending: \{p.already_pending_count}",
  )
  if !p.batches.is_empty() {
    lines.push("")
    lines.push("Batches:")
    for b in p.batches {
      let base_ver = match b.base_version {
        Some(v) => "v\{v}"
        None => "empty"
      }
      lines.push(
        "  - \{b.export_id.to_string()} stream=\{b.stream_id} base=\{base_ver} facts=\{b.facts.length()} bytes=\{b.payload_bytes}",
      )
      for f in b.facts {
        lines.push(
          "      * \{f.local_fact_id.to_string()} [\{f.fact_kind}] \{f.summary}",
        )
      }
    }
  }
  if !p.excluded.is_empty() {
    lines.push("")
    lines.push("Excluded:")
    for ex in p.excluded {
      lines.push(
        "  - \{ex.fact_id.to_string()} [\{ex.reason.label()}] \{ex.detail}",
      )
    }
  }
  lines.join("\n")
}

///|
fn ledger_publication_status_text(s : @app.WirePublicationStatusView) -> String {
  let lines : Array[String] = []
  lines.push("Project: \{s.project.to_string()}")
  let branch_label = match s.branch() {
    Some(b) => b.to_string()
    None => "(disabled)"
  }
  let adapter_label = match s.adapter {
    Available => "available"
    Unavailable(reason~) => "unavailable (\{reason})"
  }
  lines.push(
    "Journal: configured=\{s.journal_configured()}  branch=\{branch_label}  adapter=\{adapter_label}",
  )
  let commit_label = match s.published_commit_id {
    Some(cid) => cid.to_string()
    None => "(none)"
  }
  lines.push(
    "Publication: state=\{s.publication_state.label()}  commit=\{commit_label}  streams=\{s.published_stream_count}  facts=\{s.published_fact_count}",
  )
  if !s.pending_export_ids.is_empty() {
    let ids = s.pending_export_ids
      .iter()
      .map(id => id.to_string())
      .collect()
      .join(", ")
    lines.push("Pending Exports: \{ids}")
  }
  if !s.conflicts.is_empty() {
    lines.push("")
    lines.push("Conflicts:")
    for c in s.conflicts {
      lines.push(
        "  - \{c.export_id.to_string()} stream=\{c.stream_id} reason=\{c.reason.label()}",
      )
    }
  }
  if !s.receipts.is_empty() {
    lines.push("")
    lines.push("Receipts:")
    for r in s.receipts {
      let state_text = match r.state {
        Queued => "Queued"
        Published(commit_id~, tail_version~, ..) => {
          let cid = match commit_id {
            Some(c) => " @ \{c.to_string()}"
            None => ""
          }
          "Published (v\{tail_version}\{cid})"
        }
        Conflicted(reason~) => "Conflicted (\{reason})"
      }
      lines.push(
        "  - \{r.export_id.to_string()} stream=\{r.stream_id} [\{state_text}] facts=\{r.local_fact_ids.length()}",
      )
    }
  }
  lines.join("\n")
}

///|
fn finish_ledger_publication_preview_reply(
  command : ProjectCommand,
  reply : @app.LedgerPublicationPreviewReply,
) -> Outcome {
  match reply {
    Ready(preview~) => {
      command.writer.record(
        WorkflowLedgerPublicationPreview(
          @output.WorkflowLedgerPublicationPreviewRecord::from_preview(preview),
        ),
        ledger_publication_preview_text(preview),
      )
      command.writer.done(ExitCode::success())
    }
    Refused(code~, reason~) =>
      command.writer.fail("[\{code.label()}] \{reason}")
  }
}

///|
fn finish_ledger_publication_status_reply(
  command : ProjectCommand,
  reply : @app.LedgerPublicationStatusReply,
) -> Outcome {
  match reply {
    Ready(status~) => {
      command.writer.record(
        WorkflowLedgerPublicationStatus(
          @output.WorkflowLedgerPublicationStatusRecord::from_status(status),
        ),
        ledger_publication_status_text(status),
      )
      command.writer.done(ExitCode::success())
    }
    Refused(code~, reason~) =>
      command.writer.fail("[\{code.label()}] \{reason}")
  }
}

///|
async fn ledger_publish_preview(
  host : Host,
  request : @request.LedgerPublishPreviewRequest,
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
  let reply = host.call(server, @app.preview_ledger_publication, {
    project: project.id,
    workspace,
    selection: request.selection,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  finish_ledger_publication_preview_reply(command, reply)
}

///|
async fn ledger_publish_confirm(
  host : Host,
  request : @request.LedgerPublishConfirmRequest,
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
  let reply = host.call(server, @app.confirm_ledger_publication, {
    project: project.id,
    workspace,
    branch: request.branch,
    selection: request.selection,
    expected_digest: request.expected_digest,
    queue_only: request.queue_only,
    attempts: request.attempts,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  finish_ledger_publication_status_reply(command, reply)
}

///|
async fn ledger_publish_sync(
  host : Host,
  request : @request.LedgerPublishSyncRequest,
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
  let reply = host.call(server, @app.sync_ledger_publication, {
    project: project.id,
    workspace,
    attempts: request.attempts,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  finish_ledger_publication_status_reply(command, reply)
}

///|
async fn ledger_publish_status(
  host : Host,
  request : @request.LedgerPublishStatusRequest,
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
  let reply = host.call(server, @app.show_ledger_publication_status, {
    project: project.id,
    workspace,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  finish_ledger_publication_status_reply(command, reply)
}

///|
fn ledger_report_coverage_text(cov : @app.WireCoverageStatus) -> String {
  match cov {
    Complete => "Complete"
    Incomplete(missing~) => {
      let detail = missing.iter().collect().join("; ")
      "Incomplete (\{detail})"
    }
    Stale(reason~) => "Stale (\{reason})"
  }
}

///|
fn ledger_report_freshness_lines(f : @app.WireReportFreshness) -> Array[String] {
  let lines : Array[String] = []
  let commit_part = match f.published_commit_id {
    Some(cid) => "  commit=\{cid.to_string()}"
    None => ""
  }
  lines.push(
    "Freshness: scope=\{f.scope.label()}  backend=\{f.index_backend.label()}  schema=v\{f.projection_schema_version}  coverage=\{ledger_report_coverage_text(f.coverage)}\{commit_part}  verified_at=\{f.verified_at.iso8601()}",
  )
  if f.set_aside_records > 0 || f.set_aside_discoveries > 0 {
    let parts : Array[String] = []
    if f.set_aside_records > 0 {
      let word = if f.set_aside_records == 1 { "record" } else { "records" }
      parts.push("\{f.set_aside_records} \{word}")
    }
    if f.set_aside_discoveries > 0 {
      let word = if f.set_aside_discoveries == 1 {
        "discovery"
      } else {
        "discoveries"
      }
      parts.push("\{f.set_aside_discoveries} \{word}")
    }
    lines.push("Set aside: \{parts.join(", ")}")
  }
  if !f.stream_progress.is_empty() {
    let parts : Array[String] = []
    for sp in f.stream_progress {
      match sp {
        LocalStream(stream~, sequence~) =>
          parts.push("\{stream.to_string()}@seq\{sequence.to_int64()}")
        PublishedStream(stream_id~, version~, digest~) => {
          let dig_str = digest.to_string()
          let short = if dig_str.length() > 14 {
            dig_str[:14].to_owned()
          } else {
            dig_str
          }
          parts.push(
            "\{stream_id.to_string()}@v\{version.to_int64()}(\{short})",
          )
        }
      }
    }
    let joined = parts.join(", ")
    lines.push("Streams: \{joined}")
  }
  lines
}

///|
fn ledger_report_handoffs_text(r : @app.WireHandoffReportView) -> String {
  let lines : Array[String] = []
  lines.push("Workflow Ledger Handoffs Report")
  lines.push("Project: \{r.project.to_string()}")
  if r.filter_discovery is Some(d) {
    lines.push("Filter discovery: \{d.to_string()}")
  }
  for l in ledger_report_freshness_lines(r.freshness) {
    lines.push(l)
  }
  lines.push("")
  lines.push("Ready backlog (\{r.ready_backlog.length()}):")
  if r.ready_backlog.is_empty() {
    lines.push("  (none)")
  } else {
    for item in r.ready_backlog {
      let sup = match item.supersedes {
        Some(prev) => " supersedes r\{prev.to_int()}"
        None => ""
      }
      let ho = if item.handed_off {
        " [handed_off]"
      } else {
        " [pending_handoff]"
      }
      lines.push(
        "  - \{item.discovery_id.to_string()}@r\{item.revision.to_int()} (\{item.title.to_string()})\{sup}\{ho}",
      )
      lines.push(
        "      source=\{item.source_ref.to_string()}  digest=\{item.source_digest.to_string()}  producer=\{item.producer.to_string()}",
      )
    }
  }
  lines.push("")
  lines.push("Handed off (\{r.handed_off.length()}):")
  if r.handed_off.is_empty() {
    lines.push("  (none)")
  } else {
    for item in r.handed_off {
      let effs = item.delivered_by_efforts
        .iter()
        .map(e => e.to_string())
        .collect()
        .join(", ")
      let rels = item.delivered_in_releases
        .iter()
        .map(rel => "\{rel.repository.to_string()}@\{rel.tag.to_string()}")
        .collect()
        .join(", ")
      let sup = match item.superseded_by_revision {
        Some(s) => "  superseded_by=r\{s.to_int()}"
        None => ""
      }
      lines.push(
        "  - \{item.discovery_id.to_string()}@r\{item.revision.to_int()} gate=\{item.gate.to_string()} workflow=\{item.workflow.to_string()}\{sup}",
      )
      if !effs.is_empty() || !rels.is_empty() {
        lines.push("      efforts=[\{effs}]  releases=[\{rels}]")
      }
      for b in item.blockers {
        lines.push("      blocker: \{b}")
      }
    }
  }
  if !r.unresolved_decisions.is_empty() {
    lines.push("")
    lines.push("Unresolved decisions (\{r.unresolved_decisions.length()}):")
    for u in r.unresolved_decisions {
      lines.push("  - [\{u.kind.label()}] \{u.subject}: \{u.reason}")
    }
  }
  lines.join("\n")
}

///|
fn ledger_report_progress_text(r : @app.WireProgressReportView) -> String {
  let lines : Array[String] = []
  lines.push("Workflow Ledger Progress Report")
  lines.push("Project: \{r.project.to_string()}")
  if r.filter_effort is Some(e) {
    lines.push("Filter effort: \{e.to_string()}")
  }
  for l in ledger_report_freshness_lines(r.freshness) {
    lines.push(l)
  }
  lines.push("")
  lines.push("Efforts (\{r.efforts.length()}):")
  if r.efforts.is_empty() {
    lines.push("  (none)")
  } else {
    for e in r.efforts {
      lines.push(
        "  - \{e.effort_id.to_string()} [\{e.kind.label()}] \{e.title.to_string()}",
      )
      lines.push(
        "      distinct: work=\{e.distinct_work_count}  runs=\{e.distinct_run_count}  prs=\{e.distinct_pr_count}  artifacts=\{e.distinct_artifact_count}",
      )
      if !e.contributing_efforts.is_empty() {
        let kids = e.contributing_efforts
          .iter()
          .map(k => k.to_string())
          .collect()
          .join(", ")
        lines.push("      contributing_efforts: \{kids}")
      }
      for pr in e.distinct_prs {
        let state = match pr.state {
          Some(st) => st.label()
          None => "Unknown"
        }
        let paths = pr.paths
          .iter()
          .map(p => p.iter().collect().join(" -> "))
          .collect()
          .join(" | ")
        lines.push(
          "      pr: \{pr.pr.forge.to_string()}/\{pr.pr.repository.to_string()}#\{pr.pr.number.to_int()} [\{state}] paths=[\{paths}]",
        )
      }
      for dr in e.delivered_revisions {
        let paths = dr.paths
          .iter()
          .map(p => p.iter().collect().join(" -> "))
          .collect()
          .join(" | ")
        lines.push(
          "      delivers: \{dr.discovery_id.to_string()}@r\{dr.revision.to_int()} paths=[\{paths}]",
        )
      }
      for b in e.blockers {
        lines.push("      blocker: \{b}")
      }
      for d in e.discrepancies {
        lines.push("      discrepancy: \{d.subject.display()} (\{d.reason})")
      }
    }
  }
  lines.join("\n")
}

///|
fn ledger_report_outcomes_text(r : @app.WireOutcomeReportView) -> String {
  let lines : Array[String] = []
  lines.push("Workflow Ledger Outcomes Report")
  lines.push("Project: \{r.project.to_string()}")
  if r.filter_release is Some(rel) {
    lines.push("Filter release: \{rel.to_string()}")
  }
  if r.filter_effort is Some(e) {
    lines.push("Filter effort: \{e.to_string()}")
  }
  for l in ledger_report_freshness_lines(r.freshness) {
    lines.push(l)
  }
  lines.push("")
  lines.push("Releases (\{r.releases.length()}):")
  if r.releases.is_empty() {
    lines.push("  (none)")
  } else {
    for rel in r.releases {
      lines.push(
        "  - \{rel.release.forge.to_string()}/\{rel.release.repository.to_string()}@\{rel.release.tag.to_string()}  status=\{rel.goal_status.label()}",
      )
      if rel.delivered_revision is Some(dr) {
        lines.push(
          "      delivered_revision: \{dr.discovery_id.to_string()}@r\{dr.revision.to_int()}",
        )
      }
      for m in rel.missing_evidence {
        lines.push("      missing_evidence: \{m}")
      }
      for fb in rel.feedback {
        lines.push(
          "      feedback -> \{fb.followup_discovery.to_string()}: \{fb.summary}",
        )
      }
    }
  }
  lines.push("")
  lines.push("Efforts (\{r.efforts.length()}):")
  if r.efforts.is_empty() {
    lines.push("  (none)")
  } else {
    for e in r.efforts {
      lines.push(
        "  - \{e.effort_id.to_string()} [\{e.kind.label()}] \{e.title.to_string()}  status=\{e.goal_status.label()}",
      )
      for m in e.missing_evidence {
        lines.push("      missing_evidence: \{m}")
      }
    }
  }
  lines.join("\n")
}

///|
fn ledger_report_history_text(r : @app.WireHistoryReportView) -> String {
  let lines : Array[String] = []
  lines.push("Workflow Ledger History Report")
  lines.push("Project: \{r.project.to_string()}")
  if r.filter_discovery is Some(d) {
    lines.push("Filter discovery: \{d.to_string()}")
  }
  if r.filter_effort is Some(e) {
    lines.push("Filter effort: \{e.to_string()}")
  }
  for l in ledger_report_freshness_lines(r.freshness) {
    lines.push(l)
  }
  lines.push("")
  lines.push("Discoveries (\{r.discoveries.length()}):")
  if r.discoveries.is_empty() {
    lines.push("  (none)")
  } else {
    for d in r.discoveries {
      let cur = if d.revisions.is_empty() {
        "-"
      } else {
        "r\{d.revisions[d.revisions.length() - 1].revision.to_int()}"
      }
      lines.push(
        "  - \{d.discovery_id.to_string()} (\{d.title.to_string()}) [\{d.lifecycle.label()}] current=\{cur} revisions=\{d.revisions.length()} handoffs=\{d.handoffs.length()}",
      )
    }
  }
  lines.push("")
  lines.push("Efforts (\{r.efforts.length()}):")
  if r.efforts.is_empty() {
    lines.push("  (none)")
  } else {
    for e in r.efforts {
      lines.push(
        "  - \{e.effort_id.to_string()} [\{e.kind.label()}] \{e.title.to_string()}  work=\{e.distinct_work_count} runs=\{e.distinct_run_count} prs=\{e.distinct_pr_count} artifacts=\{e.distinct_artifact_count}",
      )
      for pr in e.distinct_prs {
        let state = match pr.state {
          Some(st) => st.label()
          None => "Unknown"
        }
        let paths = pr.paths
          .iter()
          .map(p => p.iter().collect().join(" -> "))
          .collect()
          .join(" | ")
        lines.push(
          "      pr: \{pr.pr.forge.to_string()}/\{pr.pr.repository.to_string()}#\{pr.pr.number.to_int()} [\{state}] paths=[\{paths}]",
        )
      }
      for dr in e.delivered_revisions {
        let paths = dr.paths
          .iter()
          .map(p => p.iter().collect().join(" -> "))
          .collect()
          .join(" | ")
        lines.push(
          "      delivers: \{dr.discovery_id.to_string()}@r\{dr.revision.to_int()} paths=[\{paths}]",
        )
      }
      for b in e.blockers {
        lines.push("      blocker: \{b}")
      }
      for d in e.discrepancies {
        lines.push("      discrepancy: \{d.subject.display()} (\{d.reason})")
      }
    }
  }
  lines.push("")
  lines.push("Timeline (\{r.timeline.length()}):")
  if r.timeline.is_empty() {
    lines.push("  (none)")
  } else {
    for entry in r.timeline {
      lines.push(
        "  - \{entry.recorded_at.iso8601()} [\{entry.source_stream}#\{entry.sequence}] \{entry.fact_kind.label()} (\{entry.fact_id.to_string()}) by \{entry.producer.to_string()}: \{entry.summary}",
      )
    }
  }
  if !r.unresolved_decisions.is_empty() {
    lines.push("")
    lines.push("Unresolved decisions (\{r.unresolved_decisions.length()}):")
    for u in r.unresolved_decisions {
      lines.push("  - [\{u.kind.label()}] \{u.subject}: \{u.reason}")
    }
  }
  lines.join("\n")
}

///|
fn ledger_report_index_text(s : @app.WireReportIndexStatusView) -> String {
  let lines : Array[String] = []
  lines.push("Workflow Ledger Report Index")
  lines.push("Project: \{s.project.to_string()}")
  lines.push(
    "Index: scope=\{s.scope.label()}  backend=\{s.index_backend.label()}  schema=v\{s.projection_schema_version}  rebuilt=\{s.rebuilt}  elapsed_ms=\{s.elapsed_ms}",
  )
  lines.push(
    "Counts: facts=\{s.processed_fact_count}  entities=\{s.indexed_entity_count}  links=\{s.indexed_link_count}",
  )
  for l in ledger_report_freshness_lines(s.freshness) {
    lines.push(l)
  }
  lines.join("\n")
}

///|
async fn ledger_report_handoffs(
  host : Host,
  request : @request.LedgerReportHandoffsRequest,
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
  let reply = host.call(server, @app.query_ledger_handoffs_report, {
    project: project.id,
    workspace,
    scope: request.scope,
    discovery_id: request.discovery_id,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  match reply {
    Ready(report~) => {
      command.writer.record(
        WorkflowLedgerReportHandoffs(report),
        ledger_report_handoffs_text(report),
      )
      command.writer.done(ExitCode::success())
    }
    Refused(code~, reason~) =>
      command.writer.fail("[\{code.label()}] \{reason}")
  }
}

///|
async fn ledger_report_progress(
  host : Host,
  request : @request.LedgerReportProgressRequest,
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
  let reply = host.call(server, @app.query_ledger_progress_report, {
    project: project.id,
    workspace,
    scope: request.scope,
    effort_id: request.effort_id,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  match reply {
    Ready(report~) => {
      command.writer.record(
        WorkflowLedgerReportProgress(report),
        ledger_report_progress_text(report),
      )
      command.writer.done(ExitCode::success())
    }
    Refused(code~, reason~) =>
      command.writer.fail("[\{code.label()}] \{reason}")
  }
}

///|
async fn ledger_report_outcomes(
  host : Host,
  request : @request.LedgerReportOutcomesRequest,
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
  let reply = host.call(server, @app.query_ledger_outcomes_report, {
    project: project.id,
    workspace,
    scope: request.scope,
    release: request.release,
    effort_id: request.effort_id,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  match reply {
    Ready(report~) => {
      command.writer.record(
        WorkflowLedgerReportOutcomes(report),
        ledger_report_outcomes_text(report),
      )
      command.writer.done(ExitCode::success())
    }
    Refused(code~, reason~) =>
      command.writer.fail("[\{code.label()}] \{reason}")
  }
}

///|
async fn ledger_report_history(
  host : Host,
  request : @request.LedgerReportHistoryRequest,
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
  let reply = host.call(server, @app.query_ledger_history_report, {
    project: project.id,
    workspace,
    scope: request.scope,
    discovery_id: request.discovery_id,
    effort_id: request.effort_id,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  match reply {
    Ready(report~) => {
      command.writer.record(
        WorkflowLedgerReportHistory(report),
        ledger_report_history_text(report),
      )
      command.writer.done(ExitCode::success())
    }
    Refused(code~, reason~) =>
      command.writer.fail("[\{code.label()}] \{reason}")
  }
}

///|
async fn ledger_report_rebuild_index(
  host : Host,
  request : @request.LedgerReportRebuildIndexRequest,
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
  let reply = host.call(server, @app.rebuild_ledger_report_index, {
    project: project.id,
    workspace,
    scope: request.scope,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  match reply {
    Ready(status~) => {
      command.writer.record(
        WorkflowLedgerReportIndex(status),
        ledger_report_index_text(status),
      )
      command.writer.done(ExitCode::success())
    }
    Refused(code~, reason~) =>
      command.writer.fail("[\{code.label()}] \{reason}")
  }
}

///|
fn ledger_archive_blocker_text(b : @app.WireRetentionBlocker) -> String {
  match b {
    NoPolicy(reason~) => "NoPolicy: \{reason}"
    NotCompleted(reason~, ..) => "NotCompleted: \{reason}"
    OpenChildEffort(effort_id~, reason~) =>
      "OpenChildEffort(\{effort_id.to_string()}): \{reason}"
    LinkedIntentInRefinement(discovery_id~, revision~, reason~) =>
      "LinkedIntentInRefinement(\{discovery_id.to_string()}@r\{revision.to_int()}): \{reason}"
    UnresolvedEvidence(subject~, reason~) =>
      "UnresolvedEvidence(\{subject}): \{reason}"
    UnresolvedConflict(stream~, reason~) =>
      "UnresolvedConflict(\{stream}): \{reason}"
    PendingExport(stream~, reason~, ..) => "PendingExport(\{stream}): \{reason}"
    ActiveHold(hold_id~, reason~) =>
      "ActiveHold(\{hold_id.to_string()}): \{reason}"
    MinimumAgeNotMet(required_age_ms~, actual_age_ms~) =>
      "MinimumAgeNotMet: required \{required_age_ms}ms, actual \{actual_age_ms}ms"
    NoRetainedSource(reason~) => "NoRetainedSource: \{reason}"
    RetainedSourceMismatch(reason~) => "RetainedSourceMismatch: \{reason}"
    TrialRebuildDiverged(report_kind~, reason~) =>
      "TrialRebuildDiverged(\{report_kind}): \{reason}"
  }
}

///|
fn ledger_archive_completion_text(c : @app.WireCompletionRecordView) -> String {
  "Completed \{c.subject.key()} [\{c.disposition.label()}] stage=\{c.stage.label()} by \{c.producer.to_string()}: \{c.rationale.to_string()}"
}

///|
fn ledger_archive_hold_text(h : @app.WireRetentionHoldView) -> String {
  let state = if h.status.is_active() { "ACTIVE" } else { "RELEASED" }
  "Hold \{h.hold_id.to_string()} [\{state}] on \{h.subject.key()} by \{h.producer.to_string()}: \{h.rationale.to_string()}"
}

///|
fn ledger_archive_preview_text(p : @app.WireRetentionPreviewView) -> String {
  let lines : Array[String] = []
  lines.push("Workflow Ledger Retention Preview")
  lines.push("Project: \{p.project.to_string()}")
  lines.push(
    "Policy: configured=\{p.policy_configured}  scope=\{p.scope.label()}  detail_class=\{p.detail_class.label()}  evaluated_at=\{p.evaluated_at.iso8601()}",
  )
  lines.push("Candidates (\{p.candidates.length()}):")
  if p.candidates.is_empty() {
    lines.push("  (none)")
  } else {
    for c in p.candidates {
      let disp = match c.disposition {
        Some(d) => d.label()
        None => "-"
      }
      let status = match c.eligibility {
        Eligible(proposed_summary~) =>
          "ELIGIBLE (archive_id=\{proposed_summary.archive_id.to_string()})"
        Blocked(blockers~) => "BLOCKED (\{blockers.length()} reasons)"
      }
      lines.push(
        "  - \{c.subject.key()} (\{c.title.to_string()}) stage=\{c.current_stage.label()} disp=\{disp} -> \{status}",
      )
      lines.push("      digest: \{c.preview_digest.to_string()}")
      match c.compaction {
        Eligible => lines.push("      compaction: ELIGIBLE")
        Blocked(blockers~) =>
          lines.push(
            "      compaction: BLOCKED (blockers=\{blockers.length()})",
          )
      }
      match c.eligibility {
        Blocked(blockers~) =>
          for b in blockers {
            lines.push("      blocker: \{ledger_archive_blocker_text(b)}")
          }
        Eligible(_) => ()
      }
    }
  }
  lines.join("\n")
}

///|
fn ledger_archive_summary_text(s : @app.WireArchiveSummaryRecord) -> String {
  let lines : Array[String] = []
  lines.push("Workflow Ledger Verified Archive Summary")
  lines.push("Archive: \{s.archive_id.to_string()} [\{s.stage.label()}]")
  lines.push(
    "Subject: \{s.subject.key()} (\{s.title.to_string()})  disposition=\{s.disposition.label()}  scope=\{s.scope.label()}",
  )
  lines.push("Rationale: \{s.rationale.to_string()}")
  lines.push(
    "Counts: work=\{s.distinct_work_count} artifacts=\{s.distinct_artifact_count} prs=\{s.distinct_pull_requests.length()} runs=\{s.distinct_runs.length()} releases=\{s.distinct_releases.length()}",
  )
  lines.push(
    "Digest: \{s.summary_digest.to_string()}  retained_sources=\{s.retained_sources.length()}  sealed_at=\{s.sealed_at.iso8601()}",
  )
  if !s.missing_evidence.is_empty() {
    for m in s.missing_evidence {
      lines.push("  missing_evidence: \{m}")
    }
  }
  lines.join("\n")
}

///|
fn ledger_archive_compaction_text(r : @app.WireCompactionScopeReport) -> String {
  let lines : Array[String] = []
  lines.push("Workflow Ledger Local Compaction Complete")
  lines.push("Archive: \{r.archive_id.to_string()} (\{r.subject.key()})")
  lines.push(
    "Detail class: \{r.detail_class.label()}  trial_rebuild_verified=\{r.trial_rebuild_verified}  remote_storage_reclaimed=\{r.remote_storage_reclaimed}",
  )
  lines.push("Local detail removed (\{r.local_detail_removed.length()}):")
  for item in r.local_detail_removed {
    lines.push("  - \{item}")
  }
  lines.push("Scope note: \{r.scope_note}")
  lines.join("\n")
}

///|
fn ledger_archive_detail_text(d : @app.WireArchiveDetailView) -> String {
  let lines : Array[String] = []
  lines.push(ledger_archive_summary_text(d.summary))
  lines.push("Late corrections (\{d.late_corrections.length()}):")
  if d.late_corrections.is_empty() {
    lines.push("  (none)")
  } else {
    for lc in d.late_corrections {
      lines.push(
        "  - \{lc.fact_id.to_string()} corrects \{lc.corrects_fact.to_string()} [\{lc.stream_key.to_string()}#\{lc.sequence.to_int64()}]: \{lc.rationale.to_string()}",
      )
    }
  }
  match d.detail_availability {
    NotRequested =>
      lines.push(
        "Detail availability: NotRequested (pass --include-attempts to load local attempt detail)",
      )
    Available(attempts~) => {
      lines.push(
        "Detail availability: Available (\{attempts.length()} attempts)",
      )
      for a in attempts {
        lines.push(
          "  - run=\{a.run.run_id.to_string()} outcome=\{a.outcome.label()} at \{a.recorded_at.iso8601()}",
        )
      }
    }
    DetailUnavailable(reason~, retained_sources~, ..) => {
      lines.push(
        "Detail availability: DetailUnavailable (retained_sources=\{retained_sources.length()})",
      )
      lines.push("  reason: \{reason}")
    }
  }
  lines.join("\n")
}

///|
fn ledger_archive_restoration_text(
  r : @app.WireDetailRestorationView,
) -> String {
  "Restored local detail for archive \{r.archive_id.to_string()} (\{r.subject.key()}): \{r.restored_attempts_count} attempt(s) restored at \{r.restored_at.iso8601()}"
}

///|
async fn ledger_archive_complete(
  host : Host,
  request : @request.LedgerArchiveCompleteRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request.instance)
  let (server, _, project) = match
    connect_ledger_project(host, command, request.project) {
    Ok(triple) => triple
    Err(outcome) => return outcome
  }
  let reply = host.call(server, @app.record_ledger_completion, {
    project: project.id,
    subject: request.subject,
    disposition: request.disposition,
    producer: request.producer,
    rationale: request.rationale,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  match reply {
    Recorded(completion~) => {
      command.writer.record(
        WorkflowLedgerArchiveCompletion(completion),
        ledger_archive_completion_text(completion),
      )
      command.writer.done(ExitCode::success())
    }
    Refused(code~, reason~) =>
      command.writer.fail("[\{code.label()}] \{reason}")
  }
}

///|
async fn ledger_archive_hold(
  host : Host,
  request : @request.LedgerArchiveHoldRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request.instance)
  let (server, _, project) = match
    connect_ledger_project(host, command, request.project) {
    Ok(triple) => triple
    Err(outcome) => return outcome
  }
  let reply = host.call(server, @app.manage_ledger_retention_hold, {
    project: project.id,
    action: request.action,
    hold_id: request.hold_id,
    subject: request.subject,
    producer: request.producer,
    rationale: request.rationale,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  match reply {
    Recorded(hold~) => {
      command.writer.record(
        WorkflowLedgerArchiveHold(hold),
        ledger_archive_hold_text(hold),
      )
      command.writer.done(ExitCode::success())
    }
    Refused(code~, reason~) =>
      command.writer.fail("[\{code.label()}] \{reason}")
  }
}

///|
async fn ledger_archive_preview(
  host : Host,
  request : @request.LedgerArchivePreviewRequest,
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
  let reply = host.call(server, @app.preview_ledger_retention, {
    project: project.id,
    workspace,
    scope: request.scope,
    detail_class: request.detail_class,
    subject: request.subject,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  match reply {
    Ready(preview~) => {
      command.writer.record(
        WorkflowLedgerArchivePreview(preview),
        ledger_archive_preview_text(preview),
      )
      command.writer.done(ExitCode::success())
    }
    Refused(code~, reason~) =>
      command.writer.fail("[\{code.label()}] \{reason}")
  }
}

///|
async fn ledger_archive_confirm(
  host : Host,
  request : @request.LedgerArchiveConfirmRequest,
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
  let reply = host.call(server, @app.confirm_ledger_archive, {
    project: project.id,
    workspace,
    scope: request.scope,
    subject: request.subject,
    expected_digest: request.expected_digest,
    retain_snapshot: request.retain_snapshot,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  match reply {
    Archived(summary~) => {
      command.writer.record(
        WorkflowLedgerArchiveSummary(summary),
        ledger_archive_summary_text(summary),
      )
      command.writer.done(ExitCode::success())
    }
    Refused(code~, reason~) =>
      command.writer.fail("[\{code.label()}] \{reason}")
  }
}

///|
async fn ledger_archive_compact(
  host : Host,
  request : @request.LedgerArchiveCompactRequest,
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
  let reply = host.call(server, @app.compact_ledger_detail, {
    project: project.id,
    workspace,
    scope: request.scope,
    archive_id: request.archive_id,
    detail_class: request.detail_class,
    expected_digest: request.expected_digest,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  match reply {
    Compacted(report~) => {
      command.writer.record(
        WorkflowLedgerArchiveCompaction(report),
        ledger_archive_compaction_text(report),
      )
      command.writer.done(ExitCode::success())
    }
    Refused(code~, reason~) =>
      command.writer.fail("[\{code.label()}] \{reason}")
  }
}

///|
async fn ledger_archive_show(
  host : Host,
  request : @request.LedgerArchiveShowRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request.instance)
  let (server, _, project) = match
    connect_ledger_project(host, command, request.project) {
    Ok(triple) => triple
    Err(outcome) => return outcome
  }
  let reply = host.call(server, @app.show_ledger_archive_detail, {
    project: project.id,
    archive_id: request.archive_id,
    subject: request.subject,
    include_attempts: request.include_attempts,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  match reply {
    Ready(archives~) => {
      for item in archives {
        command.writer.record(
          WorkflowLedgerArchiveDetail(item),
          ledger_archive_detail_text(item),
        )
      }
      command.writer.done(ExitCode::success())
    }
    Refused(code~, reason~) =>
      command.writer.fail("[\{code.label()}] \{reason}")
  }
}

///|
async fn ledger_archive_restore(
  host : Host,
  request : @request.LedgerArchiveRestoreRequest,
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
  let reply = host.call(server, @app.restore_ledger_detail, {
    project: project.id,
    workspace,
    archive_id: request.archive_id,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  match reply {
    Restored(restoration~) => {
      command.writer.record(
        WorkflowLedgerArchiveRestoration(restoration),
        ledger_archive_restoration_text(restoration),
      )
      command.writer.done(ExitCode::success())
    }
    Refused(code~, reason~) =>
      command.writer.fail("[\{code.label()}] \{reason}")
  }
}
