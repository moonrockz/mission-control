// `mission-control attest` CLI commands (`record`, `list`, `show`, `verify`,
// `revoke`, `publish preview|confirm|sync|status`) backed by the shared server
// RPC contract (Task 3.4, `ATT-1`, `UI-1`).

///|
fn attest_list_line(item : @app.WireAttestationListItem) -> String {
  let att = item.attestation
  "\{att.id.to_string()}  \{att.actor.to_string()}  \{@debug.to_string(att.authority_role)}  \{@debug.to_string(att.disposition)}  \{item.status.label()}  \{item.source.label()}"
}

///|
fn attest_status_text(status : @app.WireAttestationStatus) -> String {
  match status {
    Active => "Active"
    Expired(expired_at_ms~) => "Expired (\{expired_at_ms.to_int64()})"
    Revoked(revoked_by~) => "Revoked (by \{revoked_by.to_string()})"
    Rejected(code~, detail~) => "Rejected [\{code}]: \{detail}"
  }
}

///|
fn attest_detail_text(reply : @app.WireAttestShowReply) -> String {
  let att = reply.attestation
  let lines : Array[String] = []
  lines.push("Attestation: \{att.id.to_string()}")
  lines.push("Project: \{reply.project.to_string()}")
  lines.push(
    "Actor: \{att.actor.to_string()}  Role: \{@debug.to_string(att.authority_role)}",
  )
  lines.push(
    "Disposition: \{@debug.to_string(att.disposition)}  Policy: \{@debug.to_string(att.policy_context)}",
  )
  lines.push("Target: \{att.target.to_json().stringify()}")
  lines.push("Scope: \{att.scope.to_json().stringify()}")
  lines.push("Rationale: \{att.rationale.to_string()}")
  lines.push("Digest: \{att.canonical_digest.to_string()}")
  lines.push("Signing payload: \{reply.signing_payload}")
  lines.push(
    "Source: \{reply.source.label()}  Status: \{attest_status_text(reply.status)}",
  )
  lines.join("\n")
}

///|
fn attest_verify_text(reply : @app.WireAttestVerifyReply) -> String {
  let lines : Array[String] = []
  lines.push("Attestation: \{reply.id.to_string()}")
  lines.push("Digest: \{reply.canonical_digest.to_string()}")
  lines.push("Status: \{attest_status_text(reply.status)}")
  lines.push("Verified at: \{reply.verified_at_ms.to_int64()}")
  lines.join("\n")
}

///|
fn attest_publish_text(reply : @app.WireAttestPublishReply) -> String {
  let lines : Array[String] = []
  lines.push("Action: \{reply.action}  Outcome: \{reply.outcome}")
  lines.push("Branch: \{reply.branch}")
  if reply.selection_digest is Some(d) {
    lines.push("Selection digest: \{d.to_string()}")
  }
  if !reply.eligible_ids.is_empty() {
    let ids = reply.eligible_ids
      .iter()
      .map(i => i.to_string())
      .collect()
      .join(", ")
    lines.push("Eligible (\{reply.eligible_ids.length()}): \{ids}")
  }
  if !reply.target_streams.is_empty() {
    let streams = reply.target_streams.iter().collect().join(", ")
    lines.push("Target streams: \{streams}")
  }
  for ex in reply.excluded {
    lines.push("Excluded \{ex.id.to_string()}: [\{ex.code}] \{ex.detail}")
  }
  lines.push(
    "Published: \{reply.published_count}  Pending batches: \{reply.pending_batches}",
  )
  lines.join("\n")
}

///|
async fn attest_record(
  host : Host,
  request : @request.AttestRecordCliRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request.instance)
  let (server, _projects, project) = match
    connect_ledger_project(host, command, request.project) {
    Ok(triple) => triple
    Err(outcome) => return outcome
  }
  let reply = host.call(server, @app.attest_record, {
    project: project.id,
    id: request.id,
    actor: request.actor,
    authority_role: request.authority_role,
    target: request.target,
    scope: request.scope,
    disposition: request.disposition,
    policy_context: request.policy_context,
    rationale: request.rationale,
    evidence_refs: request.evidence_refs,
    expires_at_ms: request.expires_at_ms,
    sign_key_path: request.sign_key_path,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  let show_view : @app.WireAttestShowReply = {
    project: reply.project,
    attestation: reply.attestation,
    source: LocalOnly,
    status: match reply.attestation.signature {
      Unsigned =>
        Rejected(
          code="UnsignedAttestationRefused",
          detail="recorded unsigned local draft",
        )
      _ => Active
    },
    signing_payload: reply.signing_payload,
  }
  command.writer.record(
    AttestationRecord(show_view),
    attest_detail_text(show_view),
  )
  command.writer.done(ExitCode::success())
}

///|
async fn attest_list(
  host : Host,
  request : @request.AttestListCliRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request.instance)
  let (server, _projects, project) = match
    connect_ledger_project(host, command, request.project) {
    Ok(triple) => triple
    Err(outcome) => return outcome
  }
  let reply = host.call(server, @app.attest_list, {
    project: project.id,
    include_published: Some(request.include_published),
  }) catch {
    failure => return command.launch_failure(failure)
  }
  if reply.items.is_empty() {
    command.writer.message("No attestations recorded.")
  } else {
    for item in reply.items {
      let att = item.attestation
      let show_view : @app.WireAttestShowReply = {
        project: reply.project,
        attestation: att,
        source: item.source,
        status: item.status,
        signing_payload: "\{@app.attestation_canonical_domain}:\{att.canonical_digest.to_string()}",
      }
      command.writer.record(
        AttestationRecord(show_view),
        attest_list_line(item),
      )
    }
  }
  command.writer.done(ExitCode::success())
}

///|
async fn attest_show(
  host : Host,
  request : @request.AttestShowCliRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request.instance)
  let (server, _projects, project) = match
    connect_ledger_project(host, command, request.project) {
    Ok(triple) => triple
    Err(outcome) => return outcome
  }
  let reply = host.call(server, @app.attest_show, {
    project: project.id,
    id: request.id,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  command.writer.record(AttestationRecord(reply), attest_detail_text(reply))
  command.writer.done(ExitCode::success())
}

///|
async fn attest_verify(
  host : Host,
  request : @request.AttestVerifyCliRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request.instance)
  let (server, _projects, project) = match
    connect_ledger_project(host, command, request.project) {
    Ok(triple) => triple
    Err(outcome) => return outcome
  }
  let reply = host.call(server, @app.attest_verify, {
    project: project.id,
    id: request.id,
    now_ms: request.now_ms,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  command.writer.record(
    AttestationVerification(reply),
    attest_verify_text(reply),
  )
  let exit = match reply.status {
    Active => ExitCode::success()
    _ => ExitCode::failure()
  }
  command.writer.done(exit)
}

///|
async fn attest_revoke(
  host : Host,
  request : @request.AttestRevokeCliRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request.instance)
  let (server, _projects, project) = match
    connect_ledger_project(host, command, request.project) {
    Ok(triple) => triple
    Err(outcome) => return outcome
  }
  let reply = host.call(server, @app.attest_revoke, {
    project: project.id,
    id: request.id,
    replaces: request.replaces,
    actor: request.actor,
    authority_role: request.authority_role,
    rationale: request.rationale,
    sign_key_path: request.sign_key_path,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  let show_view : @app.WireAttestShowReply = {
    project: reply.project,
    attestation: reply.attestation,
    source: LocalOnly,
    status: match reply.attestation.signature {
      Unsigned =>
        Rejected(
          code="UnsignedAttestationRefused",
          detail="recorded unsigned local revocation draft",
        )
      _ => Active
    },
    signing_payload: reply.signing_payload,
  }
  command.writer.record(
    AttestationRecord(show_view),
    attest_detail_text(show_view),
  )
  command.writer.done(ExitCode::success())
}

///|
async fn attest_publish(
  host : Host,
  request : @request.AttestPublishCliRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request.instance)
  let (server, _projects, project) = match
    connect_ledger_project(host, command, request.project) {
    Ok(triple) => triple
    Err(outcome) => return outcome
  }
  let reply = host.call(server, @app.attest_publish, {
    project: project.id,
    action: request.action,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  command.writer.record(AttestationPublish(reply), attest_publish_text(reply))
  command.writer.done(ExitCode::success())
}
