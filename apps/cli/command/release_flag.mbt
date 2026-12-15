// `mission-control release` and `mission-control flag` CLI command handlers
// backed by the shared server RPC contract (Wave 3 Task 4.2, Wave 4 Task 5.2).

///|
fn release_status_text(reply : @app.WireReleaseStatusReply) -> String {
  let lines : Array[String] = []
  lines.push("Project: \{reply.project.to_string()}")
  lines.push(
    "Version: \{reply.queried_version.to_string()}  Effective channel: \{reply.effective_channel.name()} (\{@debug.to_string(reply.effective_grade)})",
  )
  for rel in reply.releases {
    lines.push(
      "  - \{rel.version.to_string()}  \{rel.initial_channel.name()} -> \{rel.effective_channel.name()}  mooncakes=\{rel.mooncakes_published}  verifications=\{rel.verifications.length()}",
    )
  }
  for w in reply.warnings {
    lines.push("Warning: \{w}")
  }
  lines.join("\n")
}

///|
fn release_channels_text(reply : @app.WireReleaseChannelsReply) -> String {
  let lines : Array[String] = []
  for ch in reply.channels {
    lines.push(
      "\{ch.name}  grade=\{@debug.to_string(ch.grade)}  defer_mooncakes=\{ch.defers_mooncakes_by_default}",
    )
  }
  lines.join("\n")
}

///|
fn release_version_text(rel : @app.WireReleaseVersionStatus) -> String {
  "Release \{rel.version.to_string()}: \{rel.initial_channel.name()} -> \{rel.effective_channel.name()} (\{@debug.to_string(rel.effective_grade)}) mooncakes=\{rel.mooncakes_published}"
}

///|
fn flag_entry_text(entry : @app.WireFeatureFlagEntry) -> String {
  "\{entry.key.to_string()}  rule=\{entry.rule.to_json().stringify()}"
}

///|
fn flag_eval_text(reply : @app.WireFlagEvaluateReply) -> String {
  match reply.evaluation {
    Enabled(key~, effective_channel~, source~, ..) =>
      "\{key.to_string()}: Enabled (channel=\{effective_channel.name()}, source=\{source})"
    Disabled(key~, effective_channel~, reason~, source~, ..) =>
      "\{key.to_string()}: Disabled (channel=\{effective_channel.name()}, source=\{source}): \{reason}"
  }
}

///|
fn flag_publish_text(reply : @app.WireFlagPublishReply) -> String {
  let lines : Array[String] = []
  lines.push(
    "Action: \{reply.action}  Outcome: \{reply.outcome}  Branch: \{reply.branch}",
  )
  if reply.selection_digest is Some(d) {
    lines.push("Selection digest: \{d.to_string()}")
  }
  lines.push(
    "Published: \{reply.published_count}  Pending batches: \{reply.pending_batches}",
  )
  lines.join("\n")
}

///|
async fn release_status_cmd(
  host : Host,
  request : @request.ReleaseStatusCliRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request.instance)
  let (server, _projects, project) = match
    connect_ledger_project(host, command, request.project) {
    Ok(triple) => triple
    Err(outcome) => return outcome
  }
  let reply = host.call(server, @app.release_status, {
    project: project.id,
    version: request.version,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  command.writer.record(ReleaseStatus(reply), release_status_text(reply))
  command.writer.done(ExitCode::success())
}

///|
async fn release_channels_cmd(
  host : Host,
  request : @request.ReleaseChannelsCliRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request.instance)
  let (server, _projects, project) = match
    connect_ledger_project(host, command, request.project) {
    Ok(triple) => triple
    Err(outcome) => return outcome
  }
  let reply = host.call(server, @app.release_channels, { project: project.id, }) catch {
    failure => return command.launch_failure(failure)
  }
  command.writer.record(ReleaseChannels(reply), release_channels_text(reply))
  command.writer.done(ExitCode::success())
}

///|
async fn release_promote_cmd(
  host : Host,
  request : @request.ReleasePromoteCliRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request.instance)
  let (server, _projects, project) = match
    connect_ledger_project(host, command, request.project) {
    Ok(triple) => triple
    Err(outcome) => return outcome
  }
  let reply = host.call(server, @app.release_promote, {
    project: project.id,
    version: request.version,
    to_channel: request.to_channel,
    attestation_id: request.attestation_id,
    mooncakes_published: request.mooncakes_published,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  command.writer.record(ReleaseVersion(reply), release_version_text(reply))
  command.writer.done(ExitCode::success())
}

///|
async fn release_verify_post_release_cmd(
  host : Host,
  request : @request.ReleaseVerifyPostReleaseCliRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request.instance)
  let (server, _projects, project) = match
    connect_ledger_project(host, command, request.project) {
    Ok(triple) => triple
    Err(outcome) => return outcome
  }
  let reply = host.call(server, @app.release_verify_post_release, {
    project: project.id,
    event: request.event,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  command.writer.record(ReleaseVersion(reply), release_version_text(reply))
  command.writer.done(ExitCode::success())
}

///|
async fn flag_list_cmd(
  host : Host,
  request : @request.FlagListCliRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request.instance)
  let (server, _projects, project) = match
    connect_ledger_project(host, command, request.project) {
    Ok(triple) => triple
    Err(outcome) => return outcome
  }
  let reply = host.call(server, @app.flag_list, { project: project.id, }) catch {
    failure => return command.launch_failure(failure)
  }
  if reply.flags.is_empty() {
    command.writer.message("No feature flags recorded.")
  } else {
    for entry in reply.flags {
      command.writer.record(
        FlagRecord({ project: reply.project, entry, }),
        flag_entry_text(entry),
      )
    }
  }
  command.writer.done(ExitCode::success())
}

///|
async fn flag_show_cmd(
  host : Host,
  request : @request.FlagShowCliRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request.instance)
  let (server, _projects, project) = match
    connect_ledger_project(host, command, request.project) {
    Ok(triple) => triple
    Err(outcome) => return outcome
  }
  let reply = host.call(server, @app.flag_show, {
    project: project.id,
    key: request.key,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  command.writer.record(FlagRecord(reply), flag_entry_text(reply.entry))
  command.writer.done(ExitCode::success())
}

///|
async fn flag_set_cmd(
  host : Host,
  request : @request.FlagSetCliRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request.instance)
  let (server, _projects, project) = match
    connect_ledger_project(host, command, request.project) {
    Ok(triple) => triple
    Err(outcome) => return outcome
  }
  let reply = host.call(server, @app.flag_set, {
    project: project.id,
    key: request.key,
    rule: request.rule,
    attestation_id: request.attestation_id,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  command.writer.record(FlagRecord(reply), flag_entry_text(reply.entry))
  command.writer.done(ExitCode::success())
}

///|
async fn flag_enable_cmd(
  host : Host,
  request : @request.FlagEnableCliRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request.instance)
  let (server, _projects, project) = match
    connect_ledger_project(host, command, request.project) {
    Ok(triple) => triple
    Err(outcome) => return outcome
  }
  let reply = host.call(server, @app.flag_enable, {
    project: project.id,
    key: request.key,
    channels: request.channels,
    platforms: request.platforms,
    min_version: request.min_version,
    require_verified_release: request.require_verified_release,
    attestation_id: request.attestation_id,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  command.writer.record(FlagRecord(reply), flag_entry_text(reply.entry))
  command.writer.done(ExitCode::success())
}

///|
async fn flag_disable_cmd(
  host : Host,
  request : @request.FlagDisableCliRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request.instance)
  let (server, _projects, project) = match
    connect_ledger_project(host, command, request.project) {
    Ok(triple) => triple
    Err(outcome) => return outcome
  }
  let reply = host.call(server, @app.flag_disable, {
    project: project.id,
    key: request.key,
    reason: request.reason,
    attestation_id: request.attestation_id,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  command.writer.record(FlagRecord(reply), flag_entry_text(reply.entry))
  command.writer.done(ExitCode::success())
}

///|
async fn flag_evaluate_cmd(
  host : Host,
  request : @request.FlagEvaluateCliRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request.instance)
  let (server, _projects, project) = match
    connect_ledger_project(host, command, request.project) {
    Ok(triple) => triple
    Err(outcome) => return outcome
  }
  let reply = host.call(server, @app.flag_evaluate, {
    project: project.id,
    key: request.key,
    platform: request.platform,
    version: request.version,
    allow_local_overrides: Some(request.allow_local_overrides),
  }) catch {
    failure => return command.launch_failure(failure)
  }
  command.writer.record(FlagEvaluation(reply), flag_eval_text(reply))
  command.writer.done(ExitCode::success())
}

///|
async fn flag_publish_cmd(
  host : Host,
  request : @request.FlagPublishCliRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request.instance)
  let (server, _projects, project) = match
    connect_ledger_project(host, command, request.project) {
    Ok(triple) => triple
    Err(outcome) => return outcome
  }
  let reply = host.call(server, @app.flag_publish, {
    project: project.id,
    action: request.action,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  command.writer.record(FlagPublish(reply), flag_publish_text(reply))
  command.writer.done(ExitCode::success())
}
