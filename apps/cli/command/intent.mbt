// `mission-control intent` CLI commands (`status`, `adopt`, `materialize`,
// `reconcile`) calling the shared server contract commands.

///|
let intent_status_header : Array[String] = [
  "ITEM", "FRAMEWORK", "DRIFT", "FRAMEWORK PATH",
]

///|
fn intent_conflict_section_label(kind : @app.WireSyncConflictKind) -> String {
  match kind {
    Purpose => "purpose"
    Scope => "scope"
    Requirements => "requirements"
  }
}

///|
fn intent_write_kind_label(kind : @app.WirePlannedWriteKind) -> String {
  match kind {
    CreateFile => "create"
    UpdateFile => "update"
  }
}

///|
fn intent_workspace_role_label(role : @app.WireSyncWorkspaceRole) -> String {
  match role {
    ProductWorkspace => "product"
    FrameworkWorkspace => "framework"
  }
}

///|
fn intent_resolutions_for_flag(
  resolve : @app.WireConflictResolution?,
) -> ReadOnlyArray[@app.WireConflictDecision] {
  match resolve {
    None => []
    Some(resolution) =>
      [
        { section: Purpose, resolution, },
        { section: Scope, resolution, },
        { section: Requirements, resolution, },
      ]
  }
}

///|
fn intent_fail_partial(
  writer : Writer,
  report : @app.WirePartialSyncFailure,
) -> Outcome {
  let lines : Array[String] = ["partial sync failure: \{report.reason}"]
  if !report.succeeded_files.is_empty() {
    let joined = report.succeeded_files.iter().collect().join(", ")
    lines.push("  succeeded: \{joined}")
  }
  if !report.rolled_back_files.is_empty() {
    let joined = report.rolled_back_files.iter().collect().join(", ")
    lines.push("  rolled back: \{joined}")
  }
  if !report.remaining_files.is_empty() {
    let joined = report.remaining_files.iter().collect().join(", ")
    lines.push("  remaining: \{joined}")
  }
  lines.push("  recovery: \{report.recovery_action}")
  let message = lines.join("\n")
  writer.logger.error("{Failure}", [message])
  if writer.format is Jsonl {
    writer.lines.push(
      Stdout(
        @output.Line::Line(
          Error({
            message: report.reason,
            path: None,
            partial_sync_failure: Some(report),
          }),
        ).to_text(),
      ),
    )
  }
  writer.message("mission-control: \{message}")
  { lines: writer.lines, exit: ExitCode::failure(), }
}

///|
/// Connects to the server, checks the synchronized contract version, and lists
/// registered projects.
async fn connect_intent_server(
  host : Host,
  command : ProjectCommand,
) -> Result[(ServerInfo, Array[@app.Project]), Outcome] noraise {
  let choice = port_choice(None, command.selection.name)
  let server = host.start(command.selection, choice) catch {
    failure => return Err(command.launch_failure(failure))
  }
  let info = host.call(server, @app.app_info, @proton_contract.EmptyRequest::{ }) catch {
    failure => return Err(command.launch_failure(failure))
  }
  let expected = @contracts.version()
  if info.version != expected {
    return Err(
      command.writer.fail(
        "server contract version \{info.version.to_string()} does not match CLI contract version \{expected.to_string()}",
      ),
    )
  }
  let projects = host.call(server, @app.list_projects, @proton_contract.EmptyRequest::{
  }) catch {
    failure => return Err(command.launch_failure(failure))
  }
  Ok((server, projects))
}

///|
/// Resolves a workspace selector (`None` = current folder, workspace URN,
/// `<project>/<workspace>`, project title/ID/path, or workspace name in the
/// current project) to a typed `WorkspaceRef`.
async fn resolve_intent_workspace_ref(
  host : Host,
  command : ProjectCommand,
  server : ServerInfo,
  projects : ArrayView[@app.Project],
  argument : String?,
) -> Result[@app.WorkspaceRef, Outcome] noraise {
  match argument {
    None =>
      match command.resolve_workspace(host, server, projects, None) {
        Target(project, _, ws) => Ok({ project: project.id, workspace: ws.id, })
        Failed(outcome) => Err(outcome)
      }
    Some(arg) => {
      if arg.has_prefix("urn:mc:ws:") || split_project_workspace(arg) is Some(_) {
        return match
          command.resolve_workspace(host, server, projects, Some(arg)) {
          Target(project, _, ws) =>
            Ok({ project: project.id, workspace: ws.id, })
          Failed(outcome) => Err(outcome)
        }
      }
      let project_match : @app.Project? = Some(host.find_project(projects, arg)) catch {
        _ => None
      }
      if project_match is Some(project) {
        let ws_result = host.call(server, @app.list_workspaces, project.id) catch {
          failure => return Err(command.launch_failure(failure))
        }
        return match ws_result {
          Populated(set) =>
            Ok({ project: project.id, workspace: set.default_id(), })
          Empty =>
            Err(
              command.writer.fail(
                "no workspaces in \{project.title}. \{empty_workspace_hint(project)}",
              ),
            )
          Unavailable(reason~, remembered~) =>
            Err(
              command.writer.fail(
                unavailable_message(project, reason, remembered),
              ),
            )
        }
      }
      match command.resolve_workspace(host, server, projects, Some(arg)) {
        Target(project, _, ws) => Ok({ project: project.id, workspace: ws.id, })
        Failed(outcome) => Err(outcome)
      }
    }
  }
}

///|
fn intent_status_row(item : @app.WireSyncStatusItem) -> Array[String] {
  let framework_col = match item.drift {
    PeerWorkspaceUnavailable(uri~, ..) => uri
    _ => item.link.origin_path
  }
  [
    item.link.product_path,
    item.link.framework.to_string(),
    item.drift.label(),
    framework_col,
  ]
}

///|
fn intent_plan_text(
  operation : String,
  link : @app.WireSyncLink,
  writes : ReadOnlyArray[@app.WirePlannedFileWrite],
) -> String {
  let lines : Array[String] = [
    "dry-run  \{operation}  \{link.framework.to_string()}  \{counted(writes.length(), "file")} planned  (no files written)",
    "  product: \{link.product_path} (\{link.product_fingerprint})",
    "  framework: \{link.origin_path} (\{link.framework_fingerprint})",
  ]
  for w in writes {
    let kind = intent_write_kind_label(w.write_kind)
    let role = intent_workspace_role_label(w.workspace_role)
    lines.push("  [\{kind}] \{role}:\{w.path}")
  }
  lines.join("\n")
}

///|
fn intent_result_text(
  operation : String,
  link : @app.WireSyncLink,
  written_files : ReadOnlyArray[String],
  draft_digest : String?,
) -> String {
  let digest_part = match draft_digest {
    Some(d) => "  draft-digest=\{d}"
    None => ""
  }
  let lines : Array[String] = [
    "\{operation}  \{link.framework.to_string()}  \{link.product_path}  (\{counted(written_files.length(), "file")} written)\{digest_part}",
    "  product fingerprint: \{link.product_fingerprint}",
    "  framework fingerprint: \{link.framework_fingerprint}",
  ]
  for path in written_files {
    lines.push("  wrote: \{path}")
  }
  lines.join("\n")
}

///|
fn intent_conflict_text(
  product_path : String,
  conflict : @app.WireSyncConflict,
) -> String {
  let section = intent_conflict_section_label(conflict.section)
  "conflict [\{section}] \{product_path}: \{conflict.summary}"
}

///|
fn intent_reconcile_draft_text(
  link : @app.WireSyncLink,
  drift : @app.WireDriftState,
  draft_digest : String,
  product_exact_digest : String?,
  framework_exact_digest : String?,
  conflicts : ReadOnlyArray[@app.WireSyncConflict],
  writes : ReadOnlyArray[@app.WirePlannedFileWrite],
  resolve : @app.WireConflictResolution?,
) -> String {
  let lines : Array[String] = [
    "draft    reconcile    \{link.framework.to_string()}  \{drift.label()}  \{counted(conflicts.length(), "conflict")}  draft-digest=\{draft_digest}",
  ]
  if product_exact_digest is Some(d) {
    lines.push("  expected-product-digest: \{d}")
  }
  if framework_exact_digest is Some(d) {
    lines.push("  expected-framework-digest: \{d}")
  }
  for w in writes {
    let kind = intent_write_kind_label(w.write_kind)
    let role = intent_workspace_role_label(w.workspace_role)
    lines.push("  [\{kind}] \{role}:\{w.path}")
  }
  let resolve_flag = match resolve {
    Some(KeepProductScope) => " --resolve keep-product"
    Some(KeepFramework) => " --resolve keep-framework"
    _ => ""
  }
  let prod_arg = product_exact_digest.unwrap_or("<product-digest>")
  let fw_arg = framework_exact_digest.unwrap_or("<framework-digest>")
  lines.push(
    "(run again with --approve --draft-digest \{draft_digest} --expected-product-digest \{prod_arg} --expected-framework-digest \{fw_arg}\{resolve_flag} to apply)",
  )
  lines.join("\n")
}

///|
/// `intent status [ITEM] [--workspace WS] [--check]`
async fn intent_status(
  host : Host,
  request : @request.IntentStatusRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request.instance)
  let (server, projects) = match connect_intent_server(host, command) {
    Ok(pair) => pair
    Err(outcome) => return outcome
  }
  let ws_ref = match
    resolve_intent_workspace_ref(
      host,
      command,
      server,
      projects,
      request.workspace,
    ) {
    Ok(ws) => ws
    Err(outcome) => return outcome
  }
  let reply = host.call(server, @app.intent_sync_status, {
    workspace: ws_ref,
    item: request.item,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  match reply {
    Status(workspace~, items~) => {
      let rows = [intent_status_header]
      let mut any_problem = false
      for item in items {
        rows.push(intent_status_row(item))
        if item.drift.is_drifted_or_degraded() {
          any_problem = true
        }
      }
      let lines = columns(rows)
      if items.is_empty() {
        command.writer.message("No linked intent items found.")
      } else if request.instance.format is Text {
        command.writer.lines.push(Stdout(lines[0]))
      }
      for i, item in items {
        command.writer.record(
          IntentSyncStatus({ workspace, item, }),
          lines[i + 1],
        )
      }
      let exit = if request.check && any_problem {
        ExitCode::failure()
      } else {
        ExitCode::success()
      }
      command.writer.done(exit)
    }
    UnauthorizedWorkspace(workspace~, permission~, reason~) =>
      command.writer.fail(
        "unauthorized \{permission} access to workspace '\{workspace}': \{reason}",
      )
    Unavailable(reason~) => command.writer.fail(reason)
  }
}

///|
/// `intent adopt FRAMEWORK_PATH --bundle BUNDLE ...`
async fn intent_adopt(
  host : Host,
  request : @request.IntentAdoptRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request.instance)
  let (server, projects) = match connect_intent_server(host, command) {
    Ok(pair) => pair
    Err(outcome) => return outcome
  }
  let ws_ref = match
    resolve_intent_workspace_ref(
      host,
      command,
      server,
      projects,
      request.workspace,
    ) {
    Ok(ws) => ws
    Err(outcome) => return outcome
  }
  let source_workspace : @app.WorkspaceRef? = match request.source_workspace {
    Some(src) =>
      match
        resolve_intent_workspace_ref(host, command, server, projects, Some(src)) {
        Ok(sw) => Some(sw)
        Err(outcome) => return outcome
      }
    None => None
  }
  let reply = host.call(server, @app.adopt_intent, {
    workspace: ws_ref,
    framework_path: request.framework_path,
    bundle: request.bundle,
    framework: request.framework,
    source_workspace,
    intent_id: request.intent_id,
    dry_run: request.dry_run,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  match reply {
    Planned(link~, writes~, expected_tokens~) => {
      command.writer.record(
        IntentSyncPlan({
          workspace: ws_ref.workspace,
          operation: "adopt",
          link,
          drift: None,
          draft_digest: None,
          product_exact_digest: None,
          framework_exact_digest: None,
          writes,
          expected_tokens,
          approval_required: false,
          dry_run: true,
        }),
        intent_plan_text("adopt", link, writes),
      )
      command.writer.done(ExitCode::success())
    }
    Adopted(link~, written_files~) => {
      command.writer.record(
        IntentSyncResult({
          workspace: ws_ref.workspace,
          operation: "adopt",
          link,
          written_files,
          draft_digest: None,
        }),
        intent_result_text("adopt", link, written_files, None),
      )
      command.writer.done(ExitCode::success())
    }
    UnauthorizedWorkspace(workspace~, permission~, reason~) =>
      command.writer.fail(
        "unauthorized \{permission} access to workspace '\{workspace}': \{reason}",
      )
    PeerWorkspaceUnavailable(uri~, reason~) =>
      command.writer.fail("peer workspace unavailable (\{uri}): \{reason}")
    AlreadyLinked(existing~, reason~) =>
      command.writer.fail("\{reason} (existing link: \{existing})")
    TargetAlreadyExists(path~, reason~) => command.writer.fail(reason, path~)
    PathEscapesWorkspace(path~, reason~) => command.writer.fail(reason, path~)
    StaleInput(path~, reason~) => command.writer.fail(reason, path~)
    PartialSyncFailure(report) => intent_fail_partial(command.writer, report)
    Failed(reason~) => command.writer.fail(reason)
  }
}

///|
/// `intent materialize PRODUCT_INTENT --framework FW --slug SLUG ...`
async fn intent_materialize(
  host : Host,
  request : @request.IntentMaterializeRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request.instance)
  let (server, projects) = match connect_intent_server(host, command) {
    Ok(pair) => pair
    Err(outcome) => return outcome
  }
  let ws_ref = match
    resolve_intent_workspace_ref(
      host,
      command,
      server,
      projects,
      request.workspace,
    ) {
    Ok(ws) => ws
    Err(outcome) => return outcome
  }
  let target_workspace : @app.WorkspaceRef? = match request.target_workspace {
    Some(target) =>
      match
        resolve_intent_workspace_ref(
          host,
          command,
          server,
          projects,
          Some(target),
        ) {
        Ok(tw) => Some(tw)
        Err(outcome) => return outcome
      }
    None => None
  }
  let reply = host.call(server, @app.materialize_intent, {
    workspace: ws_ref,
    product_intent: request.product_intent,
    framework: request.framework,
    slug: request.slug,
    target_workspace,
    capability: request.capability,
    date: request.date,
    dry_run: request.dry_run,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  match reply {
    Planned(link~, writes~, expected_tokens~) => {
      command.writer.record(
        IntentSyncPlan({
          workspace: ws_ref.workspace,
          operation: "materialize",
          link,
          drift: None,
          draft_digest: None,
          product_exact_digest: None,
          framework_exact_digest: None,
          writes,
          expected_tokens,
          approval_required: false,
          dry_run: true,
        }),
        intent_plan_text("materialize", link, writes),
      )
      command.writer.done(ExitCode::success())
    }
    Materialized(link~, written_files~) => {
      command.writer.record(
        IntentSyncResult({
          workspace: ws_ref.workspace,
          operation: "materialize",
          link,
          written_files,
          draft_digest: None,
        }),
        intent_result_text("materialize", link, written_files, None),
      )
      command.writer.done(ExitCode::success())
    }
    UnauthorizedWorkspace(workspace~, permission~, reason~) =>
      command.writer.fail(
        "unauthorized \{permission} access to workspace '\{workspace}': \{reason}",
      )
    PeerWorkspaceUnavailable(uri~, reason~) =>
      command.writer.fail("peer workspace unavailable (\{uri}): \{reason}")
    NotReady(reason~) => command.writer.fail(reason)
    AlreadyLinked(existing~, reason~) =>
      command.writer.fail("\{reason} (existing link: \{existing})")
    TargetAlreadyExists(path~, reason~) => command.writer.fail(reason, path~)
    PathEscapesWorkspace(path~, reason~) => command.writer.fail(reason, path~)
    StaleInput(path~, reason~) => command.writer.fail(reason, path~)
    PartialSyncFailure(report) => intent_fail_partial(command.writer, report)
    Failed(reason~) => command.writer.fail(reason)
  }
}

///|
/// `intent reconcile PRODUCT_INTENT [--resolve ...] [--approve --draft-digest ...]`
async fn intent_reconcile(
  host : Host,
  request : @request.IntentReconcileRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request.instance)
  let (server, projects) = match connect_intent_server(host, command) {
    Ok(pair) => pair
    Err(outcome) => return outcome
  }
  let ws_ref = match
    resolve_intent_workspace_ref(
      host,
      command,
      server,
      projects,
      request.workspace,
    ) {
    Ok(ws) => ws
    Err(outcome) => return outcome
  }
  let resolutions = intent_resolutions_for_flag(request.resolve)
  if !request.approve {
    let reply = host.call(server, @app.plan_intent_reconcile, {
      workspace: ws_ref,
      product_intent: request.product_intent,
      resolutions,
    }) catch {
      failure => return command.launch_failure(failure)
    }
    return match reply {
      Draft(
        link~,
        drift~,
        draft_digest~,
        product_exact_digest~,
        framework_exact_digest~,
        conflicts~,
        writes~,
        expected_tokens~,
        approval_required~,
        ..
      ) => {
        for conflict in conflicts {
          command.writer.record(
            IntentSyncConflict({
              workspace: ws_ref.workspace,
              product_path: link.product_path,
              conflict,
            }),
            intent_conflict_text(link.product_path, conflict),
          )
        }
        command.writer.record(
          IntentSyncPlan({
            workspace: ws_ref.workspace,
            operation: "reconcile",
            link,
            drift: Some(drift),
            draft_digest: Some(draft_digest),
            product_exact_digest,
            framework_exact_digest,
            writes,
            expected_tokens,
            approval_required,
            dry_run: true,
          }),
          intent_reconcile_draft_text(
            link,
            drift,
            draft_digest,
            product_exact_digest,
            framework_exact_digest,
            conflicts,
            writes,
            request.resolve,
          ),
        )
        let exit = if request.check && !conflicts.is_empty() {
          ExitCode::failure()
        } else {
          ExitCode::success()
        }
        command.writer.done(exit)
      }
      UnauthorizedWorkspace(workspace~, permission~, reason~) =>
        command.writer.fail(
          "unauthorized \{permission} access to workspace '\{workspace}': \{reason}",
        )
      PeerWorkspaceUnavailable(uri~, reason~) =>
        command.writer.fail("peer workspace unavailable (\{uri}): \{reason}")
      PathEscapesWorkspace(path~, reason~) => command.writer.fail(reason, path~)
      Failed(reason~) => command.writer.fail(reason)
    }
  }
  let draft_digest = match request.draft_digest {
    Some(d) => d
    None => raise @request.Needs("--approve", "--draft-digest")
  }
  let reply = host.call(server, @app.apply_intent_reconcile, {
    workspace: ws_ref,
    product_intent: request.product_intent,
    approved: true,
    draft_digest,
    expected_product_digest: request.expected_product_digest,
    expected_framework_digest: request.expected_framework_digest,
    expected_tokens: [],
    resolutions,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  match reply {
    Applied(link~, written_files~, draft_digest~) => {
      command.writer.record(
        IntentSyncResult({
          workspace: ws_ref.workspace,
          operation: "reconcile",
          link,
          written_files,
          draft_digest: Some(draft_digest),
        }),
        intent_result_text("reconcile", link, written_files, Some(draft_digest)),
      )
      command.writer.done(ExitCode::success())
    }
    UnauthorizedWorkspace(workspace~, permission~, reason~) =>
      command.writer.fail(
        "unauthorized \{permission} access to workspace '\{workspace}': \{reason}",
      )
    PeerWorkspaceUnavailable(uri~, reason~) =>
      command.writer.fail("peer workspace unavailable (\{uri}): \{reason}")
    ApprovalRequired(reason~) => command.writer.fail(reason)
    UnresolvedConflicts(conflicts~, reason~) => {
      for conflict in conflicts {
        command.writer.record(
          IntentSyncConflict({
            workspace: ws_ref.workspace,
            product_path: request.product_intent,
            conflict,
          }),
          intent_conflict_text(request.product_intent, conflict),
        )
      }
      command.writer.fail(reason)
    }
    StaleInput(path~, expected_digest~, current_digest~, reason~) => {
      let detail = match (expected_digest, current_digest) {
        (Some(exp), Some(cur)) => "\{reason} (expected \{exp}, found \{cur})"
        _ => reason
      }
      command.writer.fail(detail, path~)
    }
    DraftDigestMismatch(expected_digest~, actual_digest~, reason~) =>
      command.writer.fail(
        "\{reason} (expected draft-digest \{expected_digest}, recomputed \{actual_digest})",
      )
    PathEscapesWorkspace(path~, reason~) => command.writer.fail(reason, path~)
    PartialSyncFailure(report) => intent_fail_partial(command.writer, report)
    Failed(reason~) => command.writer.fail(reason)
  }
}
