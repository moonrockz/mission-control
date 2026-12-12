// `mission-control workflow` CLI commands (design CLI-1):
// `workflow list`, `workflow show`, `workflow validate`, and `workflow effective`.

///|
let workflow_list_header : Array[String] = [
  "NAME", "TITLE", "KIND", "LAYER", "ACTIVE", "STAGES", "NESTED",
]

///|
fn workflow_count_of(n : Int32) -> @output.Count {
  @output.Count::Count(if n < 0 { 0 } else { n }) catch {
    _ => panic()
  }
}

///|
fn workflow_source_text(source : @app.WireWorkflowSource) -> String {
  match source {
    BuiltIn(name) => "built-in:\{name.to_string()}"
    PackFile(path) => path
    Setting(file~, key~) => "\{file} (\{key})"
  }
}

///|
fn workflow_role_names(roles : ReadOnlyArray[@app.WireWorkflowRole]) -> String {
  roles.iter().map(r => r.label).collect().join(", ")
}

///|
fn workflow_pack_row(pack : @app.WireWorkflowPackSummary) -> Array[String] {
  [
    pack.name.to_string(),
    pack.title,
    pack.kind.label(),
    pack.layer.label(),
    if pack.active {
      "yes"
    } else {
      "no"
    },
    pack.stage_count.to_string(),
    pack.nested_count.to_string(),
  ]
}

///|
fn workflow_pack_summary_record(
  workspace : @app.WorkspaceId,
  pack : @app.WireWorkflowPackSummary,
) -> @output.WorkflowPackRecord {
  {
    workspace,
    name: pack.name,
    title: pack.title,
    description: pack.description,
    kind: pack.kind,
    extends: pack.extends,
    layer: pack.layer,
    source: pack.source,
    active: pack.active,
    shape: Summary(
      stage_count=workflow_count_of(pack.stage_count),
      nested_count=workflow_count_of(pack.nested_count),
    ),
  }
}

///|
fn workflow_pack_detail_record(
  workspace : @app.WorkspaceId,
  pack : @app.WireWorkflowPackDetail,
) -> @output.WorkflowPackRecord {
  {
    workspace,
    name: pack.name,
    title: pack.title,
    description: pack.description,
    kind: pack.kind,
    extends: pack.extends,
    layer: pack.layer,
    source: pack.source,
    active: pack.active,
    shape: Detail(
      score_floor=pack.score_floor,
      initial=pack.initial,
      stages=pack.stages,
      transitions=pack.transitions,
    ),
  }
}

///|
fn workflow_pack_detail_text(pack : @app.WireWorkflowPackDetail) -> String {
  let lines : Array[String] = []
  lines.push("Workflow: \{pack.name.to_string()} (\{pack.title})")
  if pack.description is Some(desc) {
    lines.push("Description: \{desc}")
  }
  let kind_label = pack.kind.label()
  let layer_label = pack.layer.label()
  let source_label = workflow_source_text(pack.source)
  let active_label = if pack.active { "yes" } else { "no" }
  lines.push(
    "Kind: \{kind_label}  Layer: \{layer_label}  Active: \{active_label}  Source: \{source_label}",
  )
  if pack.extends is Some(base) {
    lines.push("Extends: \{base.to_string()}")
  }
  if pack.score_floor is Some(sf) {
    lines.push("Score floor: \{sf.to_int().to_string()}")
  }
  if pack.initial is Some(init) {
    lines.push("Initial stage: \{init.to_string()}")
  }
  if !pack.stages.is_empty() {
    lines.push("")
    lines.push("Stages:")
    for stage in pack.stages {
      let state_tag = match stage.enabled {
        Some(false) => " [disabled]"
        _ => ""
      }
      lines.push("  - \{stage.id.to_string()} (\{stage.label})\{state_tag}")
      if !stage.roles.is_empty() {
        let joined_roles = workflow_role_names(stage.roles)
        lines.push("      roles: \{joined_roles}")
      }
      if !stage.remove_roles.is_empty() {
        let joined_removed_roles = workflow_role_names(stage.remove_roles)
        lines.push("      remove-roles: \{joined_removed_roles}")
      }
      if !stage.nested_workflows.is_empty() {
        let joined_nested = stage.nested_workflows
          .iter()
          .map(w => w.to_string())
          .collect()
          .join(", ")
        lines.push("      workflows: \{joined_nested}")
      }
      if !stage.remove_workflows.is_empty() {
        let joined_removed_wfs = stage.remove_workflows
          .iter()
          .map(w => w.to_string())
          .collect()
          .join(", ")
        lines.push("      remove-workflows: \{joined_removed_wfs}")
      }
      if !stage.stage_steps.is_empty() {
        lines.push("      steps:")
        for step in stage.stage_steps {
          let label_part = match step.label {
            Some(lbl) => " (\{lbl})"
            None => ""
          }
          let step_state = match (pack.kind, step.enabled) {
            (_, Some(false)) => " [disabled]"
            (ChangePack, Some(true)) => " [enabled]"
            _ => ""
          }
          let overridable_tag = match (pack.kind, step.overridable) {
            (ChangePack, Some(true)) => " [overridable]"
            (ChangePack, Some(false)) => " [locked]"
            _ => ""
          }
          let step_roles = if step.roles.is_empty() {
            ""
          } else {
            let role_list = workflow_role_names(step.roles)
            " (roles: \{role_list})"
          }
          lines.push(
            "        - \{step.id.to_string()}\{label_part}\{step_state}\{overridable_tag}\{step_roles}",
          )
        }
      }
      if !stage.requires.is_empty() {
        let reqs = stage.requires
          .iter()
          .map(e => {
            let base = e.artifact_kind.label
            if e.waive {
              "\{base} (waived)"
            } else {
              base
            }
          })
          .collect()
          .join(", ")
        lines.push("      requires: \{reqs}")
      }
      if !stage.produces.is_empty() {
        let prods = stage.produces
          .iter()
          .map(e => {
            let base = e.artifact_kind.label
            if e.waive {
              "\{base} (waived)"
            } else {
              base
            }
          })
          .collect()
          .join(", ")
        lines.push("      produces: \{prods}")
      }
    }
  }
  if !pack.transitions.is_empty() {
    lines.push("")
    lines.push("Transitions:")
    for tr in pack.transitions {
      let gate_suffix = match tr.gate {
        Some(g) => " [gate: \{g.to_string()}]"
        None => ""
      }
      lines.push(
        "  \{tr.from.to_string()} -> \{tr.to.to_string()}\{gate_suffix}",
      )
    }
  }
  lines.join("\n")
}

///|
fn workflow_finding_text(finding : @app.WireWorkflowFinding) -> String {
  let loc = match (finding.pack, finding.stage) {
    (Some(pack), Some(stage)) => "\{pack}:\{stage}: "
    (Some(pack), None) => "\{pack}: "
    (None, Some(stage)) => "\{stage}: "
    (None, None) => ""
  }
  "[\{finding.code}] \{loc}\{finding.message}"
}

///|
fn workflow_effective_text(
  workflow : @app.WireEffectiveWorkflow,
  applied : ReadOnlyArray[@app.WireAppliedPack],
) -> String {
  let lines : Array[String] = []
  lines.push(
    "Effective workflow: \{workflow.name.to_string()} (\{workflow.title})",
  )
  lines.push("Score floor: \{workflow.score_floor.value.to_int().to_string()}")
  if !applied.is_empty() {
    lines.push("")
    lines.push("Applied packs:")
    for pack in applied {
      let layer_label = pack.layer.label()
      let source_label = workflow_source_text(pack.source)
      lines.push(
        "  - \{pack.name.to_string()} [\{layer_label}] (\{source_label})",
      )
    }
  }
  lines.push("")
  lines.push("Stages:")
  for stage in workflow.stages {
    let state_tag = if stage.enabled { "" } else { " [disabled]" }
    lines.push("  - \{stage.id.to_string()} (\{stage.label})\{state_tag}")
    if !stage.roles.is_empty() {
      let joined_roles = workflow_role_names(stage.roles)
      lines.push("      roles: \{joined_roles}")
    }
    if !stage.nested_workflows.is_empty() {
      let joined_nested = stage.nested_workflows
        .iter()
        .map(w => w.to_string())
        .collect()
        .join(", ")
      lines.push("      workflows: \{joined_nested}")
    }
    if !stage.stage_steps.is_empty() {
      lines.push("      steps:")
      for step in stage.stage_steps {
        let step_state = if step.enabled { "" } else { " [disabled]" }
        let step_roles = if step.roles.is_empty() {
          ""
        } else {
          let role_list = workflow_role_names(step.roles)
          " (roles: \{role_list})"
        }
        lines.push(
          "        - \{step.id.to_string()} (\{step.label})\{step_state}\{step_roles}",
        )
      }
    }
    if !stage.requires.is_empty() {
      let reqs = stage.requires
        .iter()
        .map(e => e.artifact_kind.label)
        .collect()
        .join(", ")
      lines.push("      requires: \{reqs}")
    }
    if !stage.produces.is_empty() {
      let prods = stage.produces
        .iter()
        .map(e => e.artifact_kind.label)
        .collect()
        .join(", ")
      lines.push("      produces: \{prods}")
    }
  }
  if !workflow.transitions.is_empty() {
    lines.push("")
    lines.push("Transitions:")
    for tr in workflow.transitions {
      let gate_suffix = match tr.gate {
        Some(g) => " [gate: \{g.to_string()}]"
        None => ""
      }
      lines.push(
        "  \{tr.from.to_string()} -> \{tr.to.to_string()}\{gate_suffix}",
      )
    }
  }
  if !workflow.children.is_empty() {
    lines.push("")
    lines.push("Nested workflows:")
    for child in workflow.children {
      let stage_names = child.workflow.stages
        .iter()
        .filter(s => s.enabled)
        .map(s => s.id.to_string())
        .collect()
        .join(" -> ")
      lines.push(
        "  - \{child.name.to_string()} (\{child.workflow.title}): \{stage_names}",
      )
    }
  }
  if !workflow.problems.is_empty() {
    lines.push("")
    lines.push("Problems:")
    for problem in workflow.problems {
      lines.push("  - [\{problem.code.to_string()}] \{problem.message}")
    }
  }
  lines.join("\n")
}

///|
/// Connects to the server, verifies the synchronized contract version via
/// `app_info`, resolves `[<project>]` (or the project containing the current
/// folder), and resolves the project's default workspace.
async fn resolve_workflow_workspace(
  host : Host,
  command : ProjectCommand,
  argument : String?,
) -> Result[(ServerInfo, @app.Project, @app.WorkspaceRef), Outcome] noraise {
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
  match info.workflow_contract_version {
    Some(actual) if actual == @app.workflow_contract_version => ()
    Some(actual) =>
      return Err(
        command.writer.fail(
          "server workflow contract version \{actual} does not match CLI workflow contract version \{@app.workflow_contract_version}",
        ),
      )
    None =>
      return Err(
        command.writer.fail(
          "server does not advertise workflow contract version \{@app.workflow_contract_version} (running an older \{info.version.to_string()} server)",
        ),
      )
  }
  let projects = host.call(server, @app.list_projects, @proton_contract.EmptyRequest::{
  }) catch {
    failure => return Err(command.launch_failure(failure))
  }
  let project = match argument {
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
  let ws_result = host.call(server, @app.list_workspaces, project.id) catch {
    failure => return Err(command.launch_failure(failure))
  }
  let default_ws_id = match ws_result {
    Populated(set) => set.default_id()
    Empty =>
      return Err(
        command.writer.fail(
          "the workflows of \{project.title} are unavailable: no workspace found",
        ),
      )
    Unavailable(reason~, remembered~) =>
      return Err(
        command.writer.fail(unavailable_message(project, reason, remembered)),
      )
  }
  Ok((server, project, { project: project.id, workspace: default_ws_id, }))
}

///|
/// `workflow list [<project>]`: lists all available workflow packs for a
/// project's default workspace.
async fn workflow_list(
  host : Host,
  argument : String?,
  request : @request.InstanceRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request)
  let (server, _project, ws_ref) = match
    resolve_workflow_workspace(host, command, argument) {
    Ok(resolved) => resolved
    Err(outcome) => return outcome
  }
  let reply = host.call(server, @app.list_workflows, ws_ref) catch {
    failure => return command.launch_failure(failure)
  }
  let (workspace, packs) = match reply {
    Ready(workspace~, packs~, ..) => (workspace, packs)
    Unavailable(reason~, ..) => return command.writer.fail(reason)
  }
  let rows = [workflow_list_header]
  for pack in packs {
    rows.push(workflow_pack_row(pack))
  }
  let lines = columns(rows)
  if packs.is_empty() {
    command.writer.message("No workflows found.")
  } else if request.format is Text {
    command.writer.lines.push(Stdout(lines[0]))
  }
  for i, pack in packs {
    command.writer.record(
      WorkflowPack(workflow_pack_summary_record(workspace, pack)),
      lines[i + 1],
    )
  }
  command.writer.done(ExitCode::success())
}

///|
/// `workflow show <name> [<project>]`: shows one workflow pack in detail.
async fn workflow_show(
  host : Host,
  request : @request.WorkflowShowRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request.instance)
  let (server, _project, ws_ref) = match
    resolve_workflow_workspace(host, command, request.project) {
    Ok(resolved) => resolved
    Err(outcome) => return outcome
  }
  let name = @app.WireWorkflowName::WireWorkflowName(request.name) catch {
    _ => return command.writer.fail("workflow '\{request.name}' was not found")
  }
  let reply = host.call(server, @app.show_workflow, { workspace: ws_ref, name, }) catch {
    failure => return command.launch_failure(failure)
  }
  match reply {
    Ready(workspace~, pack~) => {
      command.writer.record(
        WorkflowPack(workflow_pack_detail_record(workspace, pack)),
        workflow_pack_detail_text(pack),
      )
      command.writer.done(ExitCode::success())
    }
    NotFound(name~, ..) =>
      command.writer.fail("workflow '\{name.to_string()}' was not found")
    Unavailable(reason~, ..) => command.writer.fail(reason)
  }
}

///|
/// `workflow validate [<project>]`: validates all workflow packs, nested
/// references, cycles, caps, merge problems, and embedded pack tests.
async fn workflow_validate(
  host : Host,
  argument : String?,
  request : @request.InstanceRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request)
  let (server, _project, ws_ref) = match
    resolve_workflow_workspace(host, command, argument) {
    Ok(resolved) => resolved
    Err(outcome) => return outcome
  }
  let reply = host.call(server, @app.validate_workflows, ws_ref) catch {
    failure => return command.launch_failure(failure)
  }
  let (workspace, packs_checked, findings) = match reply {
    Ready(workspace~, packs_checked~, findings~) =>
      (workspace, packs_checked, findings)
    Unavailable(reason~, ..) => return command.writer.fail(reason)
  }
  for finding in findings {
    command.writer.record(
      WorkflowFinding({
        pack: finding.pack,
        stage: finding.stage,
        code: finding.code,
        message: finding.message,
        source: finding.source,
      }),
      workflow_finding_text(finding),
    )
  }
  let finding_count = findings.length()
  let summary_text = "\{counted(finding_count, "finding")} in \{counted(packs_checked, "pack")}"
  command.writer.record(
    WorkflowValidation({
      workspace,
      packs_checked: workflow_count_of(packs_checked),
      findings: workflow_count_of(finding_count),
      valid: finding_count == 0,
    }),
    summary_text,
  )
  let exit = if finding_count == 0 {
    ExitCode::success()
  } else {
    ExitCode::failure()
  }
  command.writer.done(exit)
}

///|
/// `workflow effective [<project>] [--preset <name>]`: inspects the effective
/// merged workflow including normalized nested sub-workflows.
async fn workflow_effective(
  host : Host,
  request : @request.WorkflowEffectiveRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request.instance)
  let preset : @app.WireWorkflowName? = match request.preset {
    Some(raw) =>
      Some(
        @app.WireWorkflowName::WireWorkflowName(raw) catch {
          err => raise @request.InvalidValue("--preset", raw, err.message())
        },
      )
    None => None
  }
  let (server, _project, ws_ref) = match
    resolve_workflow_workspace(host, command, request.project) {
    Ok(resolved) => resolved
    Err(outcome) => return outcome
  }
  let reply = host.call(server, @app.inspect_effective_workflow, {
    workspace: ws_ref,
    preset,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  match reply {
    Ready(workspace~, workflow~, applied~) => {
      command.writer.record(
        WorkflowEffective({ workspace, workflow, applied, }),
        workflow_effective_text(workflow, applied),
      )
      command.writer.done(ExitCode::success())
    }
    Unavailable(reason~, ..) => command.writer.fail(reason)
  }
}
