///|
/// Only the two server-owned plan transitions can follow an approved
/// version. A changed policy, recorded step or terminal run fences it.
async fn LiveRunService::plan_unchanged(
  self : LiveRunService,
  summary : @app.LiveRunSummary,
  version : Int64,
) -> Bool {
  if summary.status != Active ||
    version > summary.version ||
    summary.version - version > 2L {
    return false
  }
  if summary.version == version {
    return true
  }
  let events = self.store.val.read_stream_from(
    summary.project,
    summary.run_id,
    version + 1L,
  )
  events.length().to_int64() == summary.version - version &&
  events
  .iter()
  .all(stored => {
    match stored.event {
      StageAdvanced(from_stage~, to_stage~, ..) =>
        (
          from_stage.to_string() == "trial-decision" &&
          to_stage.to_string() == "trial-evaluation"
        ) ||
        (
          from_stage.to_string() == "trial-evaluation" &&
          to_stage.to_string() == "promotion-decision"
        )
      _ => false
    }
  })
}

///|
/// The execution journal commits first. Replay under the live project writer
/// can finish a missing projection without repeating the owner's decision.
async fn LiveRunService::record_plan_decision(
  self : LiveRunService,
  project : @app.ProjectId,
  plan : @app.LiveRunId,
  version : Int64,
  promotion~ : Bool,
) -> Unit {
  guard self.load_run_cached(project, plan) is Some(cached) &&
    cached.state.to_summary() is Some(s) &&
    s.workflow.to_string() == "improvement-v1" else {
    raise StaleSelection
  }
  let stage = s.stage.to_string()
  let target = if promotion { "promotion-decision" } else { "trial-evaluation" }
  if stage == target ||
    s.status != Active ||
    (!promotion && stage == "promotion-decision") {
    return
  }
  guard stage == (if promotion { "trial-evaluation" } else { "trial-decision" }) &&
    self.plan_unchanged(s, version) else {
    raise StaleSelection
  }
  let workflow = self.pinned(
    project,
    plan,
    cached.state,
    @core.WorkflowFiles::none(),
    s.workflow,
  )
  guard improvement_definition(workflow) &&
    @runs.live_run_decide(
      AdvanceStage(
        effective_workflow=workflow,
        stage=@app.WireStageId(target),
        step=None,
        gate_satisfied=if promotion {
          None
        } else {
          Some(@app.WireGateId("trial-approved"))
        },
        now=(self.now)(),
      ),
      cached.state,
    )
    is Ok(events) else {
    raise StaleSelection
  }
  let next = self.store.val.append(
    project,
    plan,
    Exact(@eventing.StreamVersion(cached.version)),
    events,
  )
  self.broadcast_changed(project, plan, next, Active)
}

///|
/// Avoid a second write or notification when a restarted server sees
/// decisions that the original writer already projected.
async fn WorkflowTrials::recover_plan(
  self : WorkflowTrials,
  project : @app.ProjectId,
  plan : @app.LiveRunId,
  version : Int64,
  promotion~ : Bool,
) -> Unit {
  // A historical plan may be unavailable or may have changed after the
  // approval. Its missing projection must not block other plans. Activation
  // independently verifies the exact selection and invalidates stale work.
  let (s, _) = self.runs.trigger_run(project, plan) catch {
    Refusal(_) => return
  }
  if s.status != Active ||
    s.stage.to_string() == "promotion-decision" ||
    (!promotion && s.stage.to_string() == "trial-evaluation") {
    return
  }
  let mut failure : Error? = None
  self.runs.store.val.with_project_lock(project, () => {
    self.runs.record_plan_decision(project, plan, version, promotion~) catch {
      TrialError::StaleSelection => ()
      err => failure = Some(err)
    }
  })
  if failure is Some(err) {
    raise err
  }
}
