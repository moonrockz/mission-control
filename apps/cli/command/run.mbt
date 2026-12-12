// `run list`, `run start`, `run advance`, `run record-step`, `run show`,
// and `run audit` (design CLI-1, LRUN-4, LRUN-5).

///|
/// The kind of a run as people read it, such as `Campaign`.
fn run_kind_text(kind : @app.RunKind) -> String {
  match kind {
    Spike => "Spike"
    Campaign => "Campaign"
    Change => "Change"
    Branch => "Branch"
  }
}

///|
fn live_level_text(level : @app.LiveRunLevel) -> String {
  match level {
    Campaign => "Campaign"
    Wave => "Wave"
    Change => "Change"
    SubWorkflow => "Sub-workflow"
  }
}

///|
fn live_status_text(status : @app.LiveRunStatus) -> String {
  match status {
    Active => "Active"
    Blocked => "Blocked"
    Completed => "Completed"
    Cancelled => "Cancelled"
  }
}

///|
fn step_outcome_text(outcome : @app.StepExecutionOutcome) -> String {
  match outcome {
    Succeeded => "succeeded"
    Failed => "failed"
    Cancelled => "cancelled"
  }
}

///|
/// The ticked tasks and all tasks of the changes of a run, such as `7/128`, or
/// `-` for a run that names no change.
fn run_tasks_text(changes : ReadOnlyArray[@app.ChangeTasks]) -> String {
  guard !changes.is_empty() else { return "-" }
  let mut ticked = 0
  let mut total = 0
  for tasks in changes {
    ticked += tasks.ticked
    total += tasks.total
  }
  "\{ticked}/\{total}"
}

///|
/// A count and its noun, such as `1 commit` or `6 commits`.
fn count_text(count : Int32, noun : String) -> String {
  if count == 1 {
    "1 \{noun}"
  } else {
    "\{count} \{noun}s"
  }
}

///|
/// The requirement lines and the commits after the last delivery commit, such
/// as `237 lines, 6 commits`, or `-` for a run with no branch.
fn run_size_text(size : @app.RunSize?) -> String {
  match size {
    None => "-"
    Some(size) =>
      "\{count_text(size.requirement_lines_after_delivery, "line")}, \{count_text(size.commits_after_delivery, "commit")}"
  }
}

///|
/// The time since the last commit, in whole minutes, hours or days, such as
/// `6m`, `3h` or `1d`. A commit after `now` is `0m`.
fn idle_text(now : Int64, last_commit_at : @app.UnixMillis) -> String {
  let elapsed = now - last_commit_at.to_int64()
  let minutes = if elapsed > 0L { elapsed / 60_000L } else { 0L }
  if minutes < 60L {
    "\{minutes}m"
  } else if minutes < 24L * 60L {
    "\{minutes / 60L}h"
  } else {
    "\{minutes / (24L * 60L)}d"
  }
}

///|
/// The pull request of a run, such as `#121` or `#121 draft`, `-` for none,
/// or `unknown` when the server does not know the pull requests.
fn run_pull_request_text(
  pull_requests : @app.PullRequestState,
  pull_request : @app.PullRequest?,
) -> String {
  match (pull_requests, pull_request) {
    (Unknown(_), _) => "unknown"
    (Known(_), None) => "-"
    (Known(_), Some(pr)) =>
      if pr.draft {
        "\{pr.number} draft"
      } else {
        "\{pr.number}"
      }
  }
}

///|
/// The header of the table of runs without live overlays (exact 9 columns).
let run_table_header : Array[String] = [
  "HEALTH", "KIND", "RUN", "BRANCH", "TASKS", "SIZE AFTER DELIVERY", "IDLE", "PULL REQUEST",
  "PARKED",
]

///|
/// The header of the table of runs when live workflow runs are present.
let run_table_live_header : Array[String] = [
  "HEALTH", "KIND", "RUN", "BRANCH", "TASKS", "SIZE AFTER DELIVERY", "IDLE", "PULL REQUEST",
  "PARKED", "WORKFLOW", "STAGE", "LIVE",
]

///|
/// The cells of one run in the table of runs.
fn run_row(
  run : @app.Run,
  pull_requests : @app.PullRequestState,
  now : Int64,
  include_live : Bool,
) -> Array[String] {
  let row = [
    run.health.label(),
    run_kind_text(run.kind),
    run.name.to_string(),
    match run.branch {
      Some(branch) => branch.to_string()
      None => "-"
    },
    run_tasks_text(run.changes),
    run_size_text(run.size),
    idle_text(now, run.last_commit_at),
    run_pull_request_text(pull_requests, run.pull_request),
    "-",
  ]
  if include_live {
    match run.live {
      Some(live) => {
        row.push(live.workflow.to_string())
        row.push(live.stage.to_string())
        row.push(live_status_text(live.status))
      }
      None => {
        row.push("-")
        row.push("-")
        row.push("-")
      }
    }
  }
  row
}

///|
/// The reason of a parked run as people read it: `merged #96` or `idle`.
fn parked_reason_text(reason : @app.ParkedReason) -> String {
  match reason {
    Merged(number) => "merged \{number}"
    Idle => "idle"
  }
}

///|
/// The cells of one parked run in the table of runs: its name, branch, idle
/// time and reason, and `-` in each column that needs the reads of its
/// commits (design RUN-6).
fn parked_row(
  parked : @app.ParkedRun,
  now : Int64,
  include_live : Bool,
) -> Array[String] {
  let row = [
    "-",
    "-",
    parked.name().to_string(),
    match parked.branch() {
      Some(branch) => branch.to_string()
      None => "-"
    },
    "-",
    "-",
    idle_text(now, parked.last_commit_at),
    "-",
    parked_reason_text(parked.reason),
  ]
  if include_live {
    row.push("-")
    row.push("-")
    row.push("-")
  }
  row
}

///|
/// The cells of one live-only run in the table of runs.
fn live_only_row(summary : @app.LiveRunSummary, now : Int64) -> Array[String] {
  [
    "-",
    live_level_text(summary.binding.level()),
    summary.run_id.to_string(),
    match summary.binding.branch() {
      Some(branch) => branch.to_string()
      None => "-"
    },
    "-",
    "-",
    idle_text(now, summary.updated_at),
    "-",
    "-",
    summary.workflow.to_string(),
    summary.stage.to_string(),
    live_status_text(summary.status),
  ]
}

///|
fn matcher_summary_text(m : @app.WireModelMatcher) -> String {
  let parts : Array[String] = []
  if m.provider() is Some(p) {
    parts.push("provider:\{p}")
  }
  if m.family() is Some(f) {
    parts.push("family:\{f}")
  }
  if m.version() is Some(v) {
    parts.push("version:\{v}")
  }
  if m.id() is Some(i) {
    parts.push("id:\{i}")
  }
  parts.join(",")
}

///|
fn policy_summary_text(policy : @app.WirePolicyLayer) -> String {
  let parts : Array[String] = []
  if policy.default_model is Some(d) {
    parts.push("default=\{d.to_string()}")
  }
  if !policy.allow.is_empty() {
    let items = policy.allow
      .iter()
      .map(matcher_summary_text)
      .collect()
      .join(", ")
    parts.push("allow=[\{items}]")
  }
  if !policy.exclude.is_empty() {
    let items = policy.exclude
      .iter()
      .map(matcher_summary_text)
      .collect()
      .join(", ")
    parts.push("exclude=[\{items}]")
  }
  if parts.is_empty() {
    "(empty)"
  } else {
    parts.join("; ")
  }
}

///|
fn format_child_tree(
  nodes : ReadOnlyArray[@app.LiveRunChildNode],
  indent : String,
  lines : Array[String],
) -> Unit {
  for node in nodes {
    let s = node.summary
    let stage_step = match s.step {
      Some(st) => "\{s.stage.to_string()}/\{st.to_string()}"
      None => s.stage.to_string()
    }
    let parent_stage_tag = match s.binding.parent_stage_id() {
      Some(ps) => " [at \{ps.to_string()}]"
      None => ""
    }
    lines.push(
      "\{indent}- \{s.run_id.to_string()} (\{live_level_text(s.binding.level())}, \{s.workflow.to_string()}, stage=\{stage_step}, status=\{live_status_text(s.status)})\{parent_stage_tag}",
    )
    if !node.children.is_empty() {
      format_child_tree(node.children, indent + "  ", lines)
    }
  }
}

///|
fn live_run_detail_text(detail : @app.LiveRunDetail) -> String {
  let s = detail.summary
  let lines : Array[String] = []
  lines.push(
    "Run: \{s.run_id.to_string()} (\{live_level_text(s.binding.level())}, status=\{live_status_text(s.status)}, v\{s.version.to_string()})",
  )
  let drift = if detail.workflow_drifted { " [drifted]" } else { "" }
  lines.push(
    "Workflow: \{s.workflow.to_string()} (digest=\{s.workflow_digest.to_string()})\{drift}",
  )
  match s.step {
    Some(st) =>
      lines.push("Stage: \{s.stage.to_string()}  Step: \{st.to_string()}")
    None => lines.push("Stage: \{s.stage.to_string()}")
  }
  if s.binding.parent_run_id() is Some(parent) {
    match s.binding.parent_stage_id() {
      Some(ps) =>
        lines.push("Parent: \{parent.to_string()} (stage \{ps.to_string()})")
      None => lines.push("Parent: \{parent.to_string()}")
    }
  }
  let targets : Array[String] = []
  if s.binding.branch() is Some(b) {
    targets.push("branch=\{b.to_string()}")
  }
  if s.binding.change() is Some(c) {
    targets.push("change=\{c.to_string()}")
  }
  if s.binding.work_item() is Some(w) {
    targets.push("work_item=\{w.to_string()}")
  }
  if s.binding.product() is Some(p) {
    targets.push("product=\{p.to_string()}")
  }
  if !targets.is_empty() {
    lines.push("Targets: \{targets.join(", ")}")
  }
  if detail.policy is Some(pol) {
    lines.push("Policy: \{policy_summary_text(pol)}")
  }
  if s.last_model_audit is Some(audit) {
    let outcome_label = match audit.outcome {
      Selected => "selected"
      Blocked => "blocked"
    }
    match (audit.provider, audit.model) {
      (Some(prov), Some(model)) =>
        lines.push("Last model audit: \{prov}/\{model} (\{outcome_label})")
      _ =>
        match audit.blocked_reason {
          Some(reason) =>
            lines.push("Last model audit: \{outcome_label} (\{reason})")
          None => lines.push("Last model audit: \{outcome_label}")
        }
    }
  }
  if !detail.open_blocked_items.is_empty() {
    lines.push("Open blocked items (\{detail.open_blocked_items.length()}):")
    for item in detail.open_blocked_items {
      lines.push(
        "  - \{item.action_item_id.to_string()} [\{item.blocking_source}] \{item.reason}: \{item.summary}",
      )
      for action in item.suggested_actions {
        lines.push("      suggestion: \{action}")
      }
    }
  }
  if !detail.children.is_empty() {
    lines.push("Children:")
    format_child_tree(detail.children, "  ", lines)
  }
  lines.push("Audit events: \{s.audit_count.to_string()}")
  lines.join("\n")
}

///|
fn audit_entry_text(entry : @app.LiveRunAuditEntry) -> String {
  let ts = @output.time_text(entry.recorded_at)
  let desc = match entry.detail {
    RunStarted(workflow~, stage~, step~, ..) => {
      let step_part = match step {
        Some(st) => "/\{st.to_string()}"
        None => ""
      }
      "RunStarted workflow=\{workflow.to_string()} stage=\{stage.to_string()}\{step_part}"
    }
    StageAdvanced(from_stage~, to_stage~, step~, gate_satisfied~) => {
      let step_part = match step {
        Some(st) => " step=\{st.to_string()}"
        None => ""
      }
      let gate_part = match gate_satisfied {
        Some(g) => " gate=\{g.to_string()}"
        None => ""
      }
      "StageAdvanced \{from_stage.to_string()} -> \{to_stage.to_string()}\{step_part}\{gate_part}"
    }
    PolicyNarrowed(policy~) => "PolicyNarrowed \{policy_summary_text(policy)}"
    StepExecutionRecorded(stage~, step~, actor~, outcome~, audit~, ..) => {
      let actor_part = match actor {
        Some(a) => " actor=\{a.to_string()}"
        None => ""
      }
      let model_part = match (audit.provider, audit.model) {
        (Some(p), Some(m)) => " model=\{p}/\{m}"
        _ => ""
      }
      "StepExecutionRecorded \{stage.to_string()}/\{step.to_string()} outcome=\{step_outcome_text(outcome)}\{actor_part}\{model_part}"
    }
    StepBlocked(
      action_item_id~,
      stage~,
      step~,
      blocking_source~,
      reason~,
      summary~,
      ..
    ) =>
      "StepBlocked \{action_item_id.to_string()} \{stage.to_string()}/\{step.to_string()} [\{blocking_source}] \{reason}: \{summary}"
    BlockedActionResolved(action_item_id~, resolution~) =>
      "BlockedActionResolved \{action_item_id.to_string()}: \{resolution}"
    RunCompleted => "RunCompleted"
    RunCancelled(reason~) =>
      match reason {
        Some(r) => "RunCancelled: \{r}"
        None => "RunCancelled"
      }
  }
  "#\{entry.sequence.to_string()}  \{ts}  \{desc}"
}

///|
async fn resolve_run_project(
  host : Host,
  command : ProjectCommand,
  server : ServerInfo,
  projects : Array[@app.Project],
  argument : String?,
) -> Result[@app.Project, Outcome] noraise {
  match argument {
    Some(argument) =>
      Ok(
        host.find_project(projects, argument) catch {
          error => return Err(command.no_project(argument, error))
        },
      )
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
      Ok(project)
    }
  }
}

///|
/// `run list`: lists the runs of a project, or of the project that contains the
/// current folder, in the order of the reply, then its parked runs, and then
/// any live-only workflow runs not matched to a derived run.
async fn run_list(
  host : Host,
  argument : String?,
  request : @request.InstanceRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request)
  let (server, projects) = command.projects() catch {
    failure => return command.launch_failure(failure)
  }
  let project = match
    resolve_run_project(host, command, server, projects, argument) {
    Ok(p) => p
    Err(outcome) => return outcome
  }
  let reply = host.call(server, @app.list_runs, project.id) catch {
    failure => return command.launch_failure(failure)
  }
  let report = match reply {
    Available(report) => report
    Unavailable(reason) =>
      return command.writer.fail(
        "the runs of \{project.title} are unavailable: \{reason}",
      )
  }
  let now = host.clock.now().millis()
  let runs = report.runs
  let parked = report.parked
  let overlaid_ids : Map[@app.LiveRunId, Bool] = Map([])
  for run in runs {
    if run.live is Some(ov) {
      overlaid_ids[ov.run_id] = true
    }
  }
  let unmatched_live : Array[@app.LiveRunSummary] = []
  let mut live_unavailable : String? = None
  match report.live_runs {
    Known(items) =>
      for item in items {
        if !overlaid_ids.contains(item.run_id) {
          unmatched_live.push(item)
        }
      }
    Unavailable(reason) => live_unavailable = Some(reason)
  }
  let include_live = !overlaid_ids.is_empty() || !unmatched_live.is_empty()
  let rows = [
    if include_live {
      run_table_live_header
    } else {
      run_table_header
    },
  ]
  for run in runs {
    rows.push(run_row(run, report.pull_requests, now, include_live))
  }
  for item in parked {
    rows.push(parked_row(item, now, include_live))
  }
  for item in unmatched_live {
    rows.push(live_only_row(item, now))
  }
  let lines = columns(rows)
  if runs.is_empty() && parked.is_empty() && unmatched_live.is_empty() {
    command.writer.message("No runs in \{project.title}.")
  } else if request.format is Text {
    command.writer.lines.push(Stdout(lines[0]))
  }
  for i, run in runs {
    command.writer.record(
      DeliveryRun({
        project: project.id,
        run,
        pull_requests: report.pull_requests,
      }),
      lines[i + 1],
    )
  }
  for i, item in parked {
    command.writer.record(
      DeliveryParkedRun({ project: project.id, parked: item, }),
      lines[runs.length() + i + 1],
    )
  }
  for i, item in unmatched_live {
    command.writer.record(
      DeliveryLiveRun(@output.DeliveryLiveRunRecord::from_summary(item)),
      lines[runs.length() + parked.length() + i + 1],
    )
  }
  if report.pull_requests is Unknown(reason) {
    command.writer.message("The pull requests are unknown: \{reason}")
  }
  if live_unavailable is Some(reason) {
    command.writer.message("The live workflow runs are unavailable: \{reason}")
  }
  command.writer.done(ExitCode::success())
}

///|
/// `run start`: starts a new durable live workflow run.
async fn run_start(
  host : Host,
  req : @request.RunStartRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, req.instance)
  let binding = @app.LiveRunBinding(
    level=req.level,
    branch?=req.branch,
    change?=req.change,
    work_item?=req.work_item,
    product?=req.product,
    parent_run_id?=req.parent,
    parent_stage_id?=req.parent_stage,
  ) catch {
    err => return command.writer.fail(err.message())
  }
  let (server, projects) = command.projects() catch {
    failure => return command.launch_failure(failure)
  }
  let project = match
    resolve_run_project(host, command, server, projects, req.project) {
    Ok(p) => p
    Err(outcome) => return outcome
  }
  let payload : @app.StartLiveRunRequest = {
    project: project.id,
    run_id: req.run_id,
    binding,
    workflow: req.workflow,
    stage: req.stage,
    step: req.step,
    policy: req.policy,
  }
  let detail = host.call(server, @app.start_live_run, payload) catch {
    failure => return command.launch_failure(failure)
  }
  command.writer.record(
    DeliveryLiveRun(@output.DeliveryLiveRunRecord::from_detail(detail)),
    live_run_detail_text(detail),
  )
  command.writer.done(ExitCode::success())
}

///|
/// `run advance`: advances a live run's stage, narrows its policy, resolves a
/// blocked action item, completes, or cancels the run.
async fn run_advance(
  host : Host,
  req : @request.RunAdvanceRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, req.instance)
  let (server, projects) = command.projects() catch {
    failure => return command.launch_failure(failure)
  }
  let project = match
    resolve_run_project(host, command, server, projects, req.project) {
    Ok(p) => p
    Err(outcome) => return outcome
  }
  let payload : @app.AdvanceLiveRunRequest = {
    project: project.id,
    run_id: req.run_id,
    action: req.action,
    expected_version: req.expected_version,
  }
  let detail = host.call(server, @app.advance_live_run, payload) catch {
    failure => return command.launch_failure(failure)
  }
  command.writer.record(
    DeliveryLiveRun(@output.DeliveryLiveRunRecord::from_detail(detail)),
    live_run_detail_text(detail),
  )
  command.writer.done(ExitCode::success())
}

///|
/// `run record-step`: sends step and candidate context to the server so it
/// authoritatively runs `evaluate_model_policy` and persists the resulting
/// `ModelAuditRecord` or fail-closed `BlockedActionItem`.
async fn run_record_step(
  host : Host,
  req : @request.RunRecordStepRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, req.instance)
  let (server, projects) = command.projects() catch {
    failure => return command.launch_failure(failure)
  }
  let project = match
    resolve_run_project(host, command, server, projects, req.project) {
    Ok(p) => p
    Err(outcome) => return outcome
  }
  let payload : @app.RecordRunStepRequest = {
    project: project.id,
    run_id: req.run_id,
    stage: req.stage,
    step: req.step,
    actor: req.actor,
    available_models: req.available_models,
    outcome: req.outcome,
    detail: req.detail,
    expected_version: req.expected_version,
  }
  let detail = host.call(server, @app.record_run_step, payload) catch {
    failure => return command.launch_failure(failure)
  }
  command.writer.record(
    DeliveryLiveRun(@output.DeliveryLiveRunRecord::from_detail(detail)),
    live_run_detail_text(detail),
  )
  command.writer.done(ExitCode::success())
}

///|
/// `run show`: prints the full detail and child hierarchy of one live run.
async fn run_show(
  host : Host,
  req : @request.RunShowRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, req.instance)
  let (server, projects) = command.projects() catch {
    failure => return command.launch_failure(failure)
  }
  let project = match
    resolve_run_project(host, command, server, projects, req.project) {
    Ok(p) => p
    Err(outcome) => return outcome
  }
  let payload : @app.ShowLiveRunRequest = {
    project: project.id,
    run_id: req.run_id,
  }
  let detail = host.call(server, @app.show_live_run, payload) catch {
    failure => return command.launch_failure(failure)
  }
  command.writer.record(
    DeliveryLiveRun(@output.DeliveryLiveRunRecord::from_detail(detail)),
    live_run_detail_text(detail),
  )
  command.writer.done(ExitCode::success())
}

///|
/// `run audit`: prints every audit event of one live run in ascending sequence
/// order.
async fn run_audit(
  host : Host,
  req : @request.RunAuditRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, req.instance)
  let (server, projects) = command.projects() catch {
    failure => return command.launch_failure(failure)
  }
  let project = match
    resolve_run_project(host, command, server, projects, req.project) {
    Ok(p) => p
    Err(outcome) => return outcome
  }
  let payload : @app.ListRunAuditRequest = {
    project: project.id,
    run_id: req.run_id,
  }
  let report = host.call(server, @app.list_run_audit, payload) catch {
    failure => return command.launch_failure(failure)
  }
  if report.entries.is_empty() {
    command.writer.message("No audit events for \{report.run_id.to_string()}.")
  }
  for entry in report.entries {
    command.writer.record(
      DeliveryRunAudit({
        project: report.project,
        run_id: report.run_id,
        entry,
      }),
      audit_entry_text(entry),
    )
  }
  command.writer.done(ExitCode::success())
}
