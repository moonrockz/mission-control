// Non-blocking automatic private workflow ledger checks and zero-loss AUTO-1
// repairs (`repair-ledger-records` Task 3.7, AUTO-1, SAFE-1).

///|
/// Number of stream lines scanned per cooperative chunk before yielding to the
/// event loop so even a 10,000-record check never stalls concurrent requests.
let auto_check_lines_per_chunk : Int32 = 200

///|
/// Per-project background check and automatic repair state held in
/// `WorkflowLedgerService` for the lifetime of the server process.
priv struct AutoLedgerCheckState {
  mut in_progress : Bool
  mut pending_rerun : Bool
  mut completed_runs : Int32
  mut last_check : @app.WireLedgerCheck?
  mut last_auto_repair : @app.WireLedgerRepairSummary?
  done : @cond_var.Cond
}

///|
fn AutoLedgerCheckState::AutoLedgerCheckState() -> AutoLedgerCheckState {
  {
    in_progress: false,
    pending_rerun: false,
    completed_runs: 0,
    last_check: None,
    last_auto_repair: None,
    done: @cond_var.Cond(),
  }
}

///|
fn WorkflowLedgerService::auto_state(
  self : WorkflowLedgerService,
  project : @app.ProjectId,
) -> AutoLedgerCheckState {
  match self.auto_check_states.get(project) {
    Some(st) => st
    None => {
      let st = AutoLedgerCheckState()
      self.auto_check_states[project] = st
      st
    }
  }
}

///|
/// Schedules a non-blocking background automatic check (and AUTO-1 zero-loss
/// repair if eligible) for `project`.
///
/// If a check is already running for `project`, marks `pending_rerun = true`
/// so one follow-up pass runs after the active check finishes without spawning
/// duplicate concurrent checks.
fn App::schedule_auto_ledger_check(
  self : App,
  project : @app.ProjectId,
) -> Unit {
  if self.stopping || self.is_demo(project) {
    return
  }
  let state = self.workflow_ledger.auto_state(project)
  if state.in_progress {
    state.pending_rerun = true
    return
  }
  state.in_progress = true
  (self.states.spawn)(() => {
    while true {
      state.pending_rerun = false
      self.execute_auto_ledger_check_once(project, state)
      state.completed_runs += 1
      if !state.pending_rerun || self.stopping {
        break
      }
    }
    state.in_progress = false
    state.done.broadcast()
  })
}

///|
/// Triggers the first-open automatic ledger check the first time `project` is
/// opened in this server run (`AUTO-1`).
fn App::maybe_schedule_first_open_ledger_check(
  self : App,
  project : @app.ProjectId,
) -> Unit {
  if self.workflow_ledger.opened_projects.contains(project) {
    return
  }
  self.workflow_ledger.opened_projects[project] = ()
  self.schedule_auto_ledger_check(project)
}

///|
/// Runs one cooperative, non-blocking check pass and applies any zero-loss,
/// zero-choice `AUTO-1` repair that has not previously been undone by a user.
async fn App::execute_auto_ledger_check_once(
  self : App,
  project : @app.ProjectId,
  state : AutoLedgerCheckState,
) -> Unit noraise {
  // Yield immediately so the triggering request (`open_project` or a failing
  // read) finishes replying before disk I/O begins.
  @async.pause()
  if self.stopping {
    return
  }
  match self.ensure_project_registered(project) {
    Err(_) => return
    Ok(_) => ()
  }
  let files = self.workflow_ledger.store.val.read_files(project) catch {
    _ => return
  }
  let history = self.workflow_ledger.store.val.read_repair_history(project) catch {
    _ => []
  }
  @async.pause()
  let stepper = @workflow_ledger.LedgerCheckStepper(files.folder)
  let mut check_opt : @workflow_ledger.LedgerCheck? = None
  while check_opt is None {
    if self.stopping {
      return
    }
    check_opt = stepper.step(auto_check_lines_per_chunk)
    @async.pause()
  }
  guard check_opt is Some(check) else { return }
  let prev_check = state.last_check
  let prev_auto = state.last_auto_repair
  let publish_if_notable = (wire : @app.WireLedgerCheck, repaired : Bool) => {
    let changed = match prev_check {
      None => wire.fault is Some(_) || wire.last_auto_repair is Some(_)
      Some(prev) => prev != wire
    }
    if repaired || changed || wire.last_auto_repair != prev_auto {
      (self.publish)(@app.ledger_check_changed.name(), wire.to_json())
    }
  }
  if check.findings().is_empty() {
    let wire = check.to_wire(
      project,
      files.copies[:],
      repairs=history[:],
      last_auto_repair=state.last_auto_repair,
    )
    state.last_check = Some(wire)
    publish_if_notable(wire, false)
    return
  }
  let shared = self.load_shared_records_status(project, None)
  @async.pause()
  let auto_producer = @workflow_ledger.ProducerRef("mission-control") catch {
    _ => abort("mission-control is a valid producer ref")
  }
  let preview_id = @workflow_ledger.RepairId("auto-preview") catch {
    _ => abort("auto-preview is a valid RepairId")
  }
  let recorded_at = (self.now)()
  let plan = @workflow_ledger.plan_ledger_repair(
    {
      folder: files.folder,
      shared,
      choices: [],
      repair_id: preview_id,
      producer: auto_producer,
      recorded_at,
      default_reason: default_repair_rationale(),
      mode: Automatic,
    },
    precomputed_check=Some(check),
    include_preview=false,
    compute_check_after=false,
  )
  if @workflow_ledger.was_automatic_repair_undone(
      history[:],
      plan.preview_digest,
      file_changes=plan.file_changes[:],
    ) {
    let wire = check.to_wire(
      project,
      files.copies[:],
      repairs=history[:],
      last_auto_repair=state.last_auto_repair,
    )
    state.last_check = Some(wire)
    publish_if_notable(wire, false)
    return
  }
  if !plan.can_confirm() {
    let wire = check.to_wire(
      project,
      files.copies[:],
      repairs=history[:],
      last_auto_repair=state.last_auto_repair,
    )
    state.last_check = Some(wire)
    publish_if_notable(wire, false)
    return
  }
  @async.pause()
  let repair_id = self.workflow_ledger.next_repair_id(
    recorded_at,
    entropy=(self.random)(4),
  )
  let refresh_current_check = async fn() -> @app.WireLedgerCheck noraise {
    let fresh_files = self.workflow_ledger.store.val.read_files(project) catch {
      _ => files
    }
    let fresh_history = self.workflow_ledger.store.val.read_repair_history(
      project,
    ) catch {
      _ => history
    }
    let fresh_check = @workflow_ledger.check_ledger(fresh_files.folder)
    fresh_check.to_wire(
      project,
      fresh_files.copies[:],
      repairs=fresh_history[:],
      last_auto_repair=state.last_auto_repair,
    )
  }
  let outcome = self.workflow_ledger.store.val.confirm_repair(project, {
    shared,
    choices: [],
    expected_digest: plan.preview_digest,
    repair_id,
    producer: auto_producer,
    recorded_at,
    default_reason: default_repair_rationale(),
    mode: Automatic,
  }) catch {
    _ => {
      let wire = refresh_current_check()
      state.last_check = Some(wire)
      publish_if_notable(wire, false)
      return
    }
  }
  match outcome {
    Repaired(record~, plan=confirmed_plan) => {
      let after_history = self.workflow_ledger.store.val.read_repair_history(
        project,
      ) catch {
        _ => history
      }
      let summary = @workflow_ledger.repair_archive_to_wire_summary(
        record,
        NotUndone,
      )
      let check_after = confirmed_plan.check_after.to_wire(
        project,
        files.copies[:],
        repairs=after_history[:],
        last_auto_repair=Some(summary),
      )
      state.last_check = Some(check_after)
      state.last_auto_repair = Some(summary)
      self.record_diagnostic(
        source=ServerLifecycle,
        severity=Info,
        name="workflow_ledger.auto_repair",
        summary="Automatically repaired private ledger for \{project.to_string()} (\{record.repair_id.as_str()}): restored \{record.records_restored}, remaining findings \{check_after.findings.length()}.",
      )
      publish_if_notable(check_after, true)
    }
    _ => {
      let wire = refresh_current_check()
      state.last_check = Some(wire)
      publish_if_notable(wire, false)
    }
  }
}

///|
/// Updates cached automatic-check status after a user-confirmed repair.
fn App::sync_auto_state_after_manual_repair(
  self : App,
  project : @app.ProjectId,
  check_after : @app.WireLedgerCheck,
) -> Unit {
  let state = self.workflow_ledger.auto_state(project)
  state.last_check = Some(check_after)
  state.last_auto_repair = None
}

///|
/// Updates cached automatic-check status after a user undoes a repair.
fn App::sync_auto_state_after_undo(
  self : App,
  project : @app.ProjectId,
  repair_id : @app.WireRepairId,
  check_after : @app.WireLedgerCheck,
) -> Unit {
  let state = self.workflow_ledger.auto_state(project)
  state.last_check = Some(check_after)
  if state.last_auto_repair is Some(rep) && rep.repair_id == repair_id {
    state.last_auto_repair = None
  }
}
