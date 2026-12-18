// `mission-control ledger repair preview|confirm|undo`: digest-bound repair and
// undo of damaged private workflow ledger files (`repair-ledger-records` Task
// 3.6, CLI-1, SAFE-1).

///|
fn check_repair_server_version(
  running_version : @contracts.Version,
  expected : @contracts.Version,
  instance_option : String,
) -> String? {
  if running_version < expected {
    Some(
      "Mission Control \{running_version.to_string()} is running for this instance, which is an earlier version that cannot safely share a repaired ledger. Stop it first: mission-control stop\{instance_option}",
    )
  } else {
    None
  }
}

///|
/// Connects to the running server for a repair command, refusing earlier server
/// versions BEFORE sending `app_info` so an older server with a different wire
/// payload still produces the explicit `mission-control stop` refusal (`SAFE-1`,
/// finding 2).
async fn connect_ledger_repair_project(
  host : Host,
  command : ProjectCommand,
  project_arg : String?,
) -> Result[(ServerInfo, Array[@app.Project], @app.Project), Outcome] noraise {
  let expected = @contracts.version()
  let running_opt : Array[FoundInstance]? = Some(
    host.launcher.running(Some(command.selection.name)),
  ) catch {
    _ => None
  }
  if running_opt is Some(instances) {
    for inst in instances {
      if inst is Running(s, ..) &&
        check_repair_server_version(
          s.version,
          expected,
          command.selection.option,
        )
        is Some(msg) {
        return Err(command.writer.fail(msg))
      }
    }
  }
  let choice = port_choice(None, command.selection.name)
  let server = host.start(command.selection, choice) catch {
    failure => return Err(command.launch_failure(failure))
  }
  if check_repair_server_version(
      server.version,
      expected,
      command.selection.option,
    )
    is Some(msg) {
    return Err(command.writer.fail(msg))
  }
  let info = host.call(server, @app.app_info, @proton_contract.EmptyRequest::{ }) catch {
    failure => return Err(command.launch_failure(failure))
  }
  if check_repair_server_version(
      info.version,
      expected,
      command.selection.option,
    )
    is Some(msg) {
    return Err(command.writer.fail(msg))
  }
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
fn is_shell_safe_unquoted_char(c : Char) -> Bool {
  (c >= 'a' && c <= 'z') ||
  (c >= 'A' && c <= 'Z') ||
  (c >= '0' && c <= '9') ||
  c == '_' ||
  c == '.' ||
  c == '/' ||
  c == ':' ||
  c == '@' ||
  c == '=' ||
  c == '+' ||
  c == '-'
}

///|
fn shell_quote_if_needed(
  text : String,
  platform~ : @core.Platform = Linux,
) -> String {
  let needs_quote = text.is_empty() ||
    text.has_prefix("@") ||
    text.has_prefix("=") ||
    text.iter().any(c => !is_shell_safe_unquoted_char(c))
  if !needs_quote {
    return text
  }
  let buf = StringBuilder()
  buf.write_char('\'')
  match platform {
    Linux | MacOs =>
      for c in text {
        if c == '\'' {
          buf.write_string("'\\''")
        } else {
          buf.write_char(c)
        }
      }
    Windows =>
      for c in text {
        if c == '\'' {
          buf.write_string("''")
        } else {
          buf.write_char(c)
        }
      }
  }
  buf.write_char('\'')
  buf.to_string()
}

///|
fn wire_repair_target_spec(target : @app.WireRepairTarget) -> String {
  match target {
    StreamLine(file~, line~) => "\{file}:\{line}"
    MissingPosition(file~, position~) => "\{file}@\{position.to_int64()}"
    LedgerFile(file~) => file
  }
}

///|
fn wire_repair_decision_text(decision : @app.WireRepairDecision) -> String {
  match decision {
    Restore => "restore from shared records"
    SetAside(reason~) => "set aside (\{reason.to_string()})"
    SetDiscoveryAside(reason~) => "set discovery aside (\{reason.to_string()})"
    KeepLine(line~) => "keep line \{line}"
    RemoveLine => "remove repeated line"
    CorrectLine => "correct storage line"
    Rebuild => "rebuild file"
    LeaveUnchanged => "leave unchanged"
  }
}

///|
fn wire_repair_option_text(
  target : @app.WireRepairTarget,
  opt : @app.WireRepairOption,
) -> String {
  let t = wire_repair_target_spec(target)
  match opt {
    RestoreOption(fact_id~, missing_values~, lossless~) => {
      let caveat = if lossless {
        ""
      } else {
        let missing = missing_values.iter().collect().join(", ")
        " (omits \{missing})"
      }
      "\{t}=restore  [fact \{fact_id.to_string()}\{caveat}]"
    }
    SetAsideOption => "\{t}=set-aside"
    SetDiscoveryAsideOption(good_records_lost~) =>
      "\{t}=set-discovery-aside  [loses \{good_records_lost} good record(s)]"
    KeepLineOption(line~, summary~) => "\{t}=keep:\{line}  [\{summary}]"
    RemoveLineOption => "\{t}=remove-line"
    CorrectLineOption => "\{t}=correct-line"
    RebuildOption => "\{t}=rebuild"
    LeaveUnchangedOption => "\{t}=leave"
  }
}

///|
/// Builds the exact copy-pasteable `mission-control ledger repair confirm ...`
/// command for `preview` (`CLI-1`).
fn build_ledger_repair_confirm_command(
  project_arg : String?,
  workspace_arg : String?,
  choice_specs : ReadOnlyArray[String],
  producer : @app.WireProducerRef,
  default_reason : @app.WireRationale?,
  instance : @app.InstanceName?,
  digest : @app.WirePreviewDigest,
  platform~ : @core.Platform = Linux,
) -> String {
  let parts : Array[String] = ["mission-control", "ledger", "repair", "confirm"]
  if project_arg is Some(p) {
    parts.push("--project")
    parts.push(shell_quote_if_needed(p, platform~))
  }
  parts.push("--digest")
  parts.push(digest.to_string())
  for spec in choice_specs {
    parts.push("--choice")
    parts.push(shell_quote_if_needed(spec, platform~))
  }
  if producer.to_string() != "user" {
    parts.push("--producer")
    parts.push(shell_quote_if_needed(producer.to_string(), platform~))
  }
  if default_reason is Some(r) {
    parts.push("--reason")
    parts.push(shell_quote_if_needed(r.to_string(), platform~))
  }
  if workspace_arg is Some(ws) {
    parts.push("--workspace")
    parts.push(shell_quote_if_needed(ws, platform~))
  }
  if instance is Some(inst) {
    parts.push("--instance")
    parts.push(shell_quote_if_needed(inst.to_string(), platform~))
  }
  parts.join(" ")
}

///|
fn ledger_repair_preview_text(
  name : String,
  preview : @app.WireLedgerRepairPreview,
  confirm_command : String,
) -> String {
  let lines : Array[String] = []
  if preview.files_changed.is_empty() && preview.blockers.is_empty() {
    lines.push("No private ledger repair is needed for \{name}.")
    lines.push("Digest: \{preview.preview_digest.to_string()}")
    return lines.join("\n")
  }
  lines.push("Repair preview for \{name}")
  lines.push("Digest: \{preview.preview_digest.to_string()}")
  lines.push(
    "Summary: restored=\{preview.result.records_restored}  set-aside=\{preview.result.records_set_aside}  files=\{preview.files_changed.length()}",
  )
  if !preview.files_changed.is_empty() {
    lines.push(
      "Files changed: \{preview.files_changed.iter().collect().join(", ")}",
    )
  }
  if !preview.items.is_empty() {
    lines.push("")
    lines.push("Planned choices:")
    for item in preview.items {
      let place = ledger_finding_place(item.finding)
      let target_spec = wire_repair_target_spec(item.target)
      lines.push(
        "  \{place} (\{target_spec}): \{ledger_problem_text(item.finding.problem)}",
      )
      lines.push("    Selected: \{wire_repair_decision_text(item.selected)}")
      if item.finding.text is Some(t) {
        lines.push("    Text: \{damaged_text_line(t)}")
      }
      for idx, opt in item.available_options {
        let prefix = if idx == 0 { "    Options:" } else { "            " }
        lines.push("\{prefix} \{wire_repair_option_text(item.target, opt)}")
      }
      for note in item.notes {
        lines.push("    Note: \{note}")
      }
    }
  }
  lines.push("")
  lines.push("Result after repair:")
  lines.push(
    "  Active links: \{preview.result.active_links.length()}  Outcomes: \{preview.result.outcomes.length()}  Discoveries: \{preview.result.discoveries.length()}",
  )
  for link in preview.result.active_links {
    lines.push(
      "  Link \{link.link_id.to_string()}: \{link.from_ref.display()} --\{link.relation.label()}--> \{link.to_ref.display()}",
    )
  }
  for outcome in preview.result.outcomes {
    lines.push(
      "  Outcome \{outcome.subject.display()}: \{outcome.status.label()} (\{outcome.recorded_at.iso8601()})",
    )
  }
  for disc in preview.result.discoveries {
    let rev_text = match disc.latest_revision {
      Some(r) => "r\{r.to_int()}"
      None => "-"
    }
    lines.push(
      "  Discovery \{disc.discovery_id.to_string()} (\{disc.title.to_string()}): \{disc.lifecycle.label()}, rev=\{rev_text}, markers=\{disc.set_aside_marker_count}",
    )
  }
  for lost in preview.result.set_aside_discoveries {
    lines.push(
      "  Set aside discovery \{lost.discovery_id.to_string()} (\{lost.good_records_lost} good record(s) moved to copies)",
    )
  }
  if !preview.result.warnings.is_empty() {
    lines.push("")
    lines.push("Warnings:")
    for w in preview.result.warnings {
      lines.push("  - \{w}")
    }
  }
  if !preview.blockers.is_empty() {
    lines.push("")
    lines.push("Blockers (cannot confirm yet):")
    for b in preview.blockers {
      lines.push("  - \{b}")
    }
  } else if preview.can_confirm {
    lines.push("")
    lines.push("Confirm this repair:")
    lines.push("  \{confirm_command}")
  }
  lines.join("\n")
}

///|
fn ledger_repair_confirm_text(
  name : String,
  confirmed : @app.WireLedgerRepairConfirmed,
  project_arg : String?,
  instance : @app.InstanceName?,
  platform~ : @core.Platform = Linux,
) -> String {
  let rep = confirmed.repair
  let undo_parts : Array[String] = [
    "mission-control",
    "ledger",
    "repair",
    "undo",
    rep.repair_id.to_string(),
  ]
  if project_arg is Some(p) {
    undo_parts.push("--project")
    undo_parts.push(shell_quote_if_needed(p, platform~))
  }
  if instance is Some(inst) {
    undo_parts.push("--instance")
    undo_parts.push(shell_quote_if_needed(inst.to_string(), platform~))
  }
  let lines = [
    "Repaired private ledger of \{name}.",
    "Repair ID: \{rep.repair_id.to_string()}",
    "Producer: \{rep.producer.to_string()}  Recorded at: \{rep.recorded_at.iso8601()}",
    "Restored: \{rep.records_restored}  Set aside: \{rep.records_set_aside}  Set-aside discoveries: \{rep.set_aside_discoveries}",
    "Saved copies: \{rep.copy_folder}",
    "Undo this repair:",
    "  \{undo_parts.join(" ")}",
  ]
  lines.join("\n")
}

///|
fn ledger_repair_undo_text(
  name : String,
  undone : @app.WireLedgerRepairUndone,
) -> String {
  let lines = [
    "Undid repair \{undone.repair_id.to_string()} for \{name}.",
    "Producer: \{undone.producer.to_string()}  Undone at: \{undone.undone_at.iso8601()}",
    "Original bytes restored from saved copies.",
  ]
  lines.join("\n")
}

///|
async fn ledger_repair_preview(
  host : Host,
  request : @request.LedgerRepairPreviewRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request.instance)
  let (server, projects, project) = match
    connect_ledger_repair_project(host, command, request.project) {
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
  let reply = host.call(server, @app.preview_ledger_repair, {
    project: project.id,
    workspace,
    choices: request.choices,
    producer: Some(request.producer),
    default_reason: request.default_reason,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  match reply {
    Ready(preview~) => {
      let confirm_cmd = build_ledger_repair_confirm_command(
        request.project,
        request.workspace,
        request.choice_specs,
        request.producer,
        request.default_reason,
        request.instance.instance,
        preview.preview_digest,
        platform=host.path_platform(),
      )
      command.writer.record(
        WorkflowLedgerRepairPreview(preview),
        ledger_repair_preview_text(project.name, preview, confirm_cmd),
      )
      command.writer.done(ExitCode::success())
    }
    Refused(code~, reason~) =>
      command.writer.fail("[\{code.label()}] \{reason}")
  }
}

///|
async fn ledger_repair_confirm(
  host : Host,
  request : @request.LedgerRepairConfirmRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request.instance)
  let (server, projects, project) = match
    connect_ledger_repair_project(host, command, request.project) {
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
  let reply = host.call(server, @app.confirm_ledger_repair, {
    project: project.id,
    workspace,
    choices: request.choices,
    expected_digest: request.expected_digest,
    producer: Some(request.producer),
    default_reason: request.default_reason,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  match reply {
    Repaired(confirmed~) => {
      command.writer.record(
        WorkflowLedgerRepairConfirm(confirmed),
        ledger_repair_confirm_text(
          project.name,
          confirmed,
          request.project,
          request.instance.instance,
          platform=host.path_platform(),
        ),
      )
      command.writer.done(ExitCode::success())
    }
    NothingToRepair(fresh_preview~) => {
      command.writer.record(
        WorkflowLedgerRepairPreview(fresh_preview),
        "No private ledger repair is needed for \{project.name}.",
      )
      command.writer.done(ExitCode::success())
    }
    DigestMismatch(fresh_preview~) =>
      command.writer.fail(
        "The preview is old: the ledger files, shared records, or choices changed since the preview. Fresh digest: \{fresh_preview.preview_digest.to_string()}. Run `mission-control ledger repair preview` again.",
      )
    Blocked(reasons~, ..) =>
      command.writer.fail(
        "Repair cannot be confirmed yet: \{reasons.iter().collect().join("; ")}",
      )
    Refused(code~, reason~) =>
      command.writer.fail("[\{code.label()}] \{reason}")
  }
}

///|
async fn ledger_repair_undo(
  host : Host,
  request : @request.LedgerRepairUndoRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request.instance)
  let (server, _projects, project) = match
    connect_ledger_repair_project(host, command, request.project) {
    Ok(triple) => triple
    Err(outcome) => return outcome
  }
  let reply = host.call(server, @app.undo_ledger_repair, {
    project: project.id,
    repair_id: request.repair_id,
    producer: Some(request.producer),
  }) catch {
    failure => return command.launch_failure(failure)
  }
  match reply {
    Undone(undone~) => {
      command.writer.record(
        WorkflowLedgerRepairUndo(undone),
        ledger_repair_undo_text(project.name, undone),
      )
      command.writer.done(ExitCode::success())
    }
    Refused(code~, reason~) =>
      command.writer.fail("[\{code.label()}] \{reason}")
  }
}
