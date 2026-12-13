///|
/// Refresh just the project that answered the runs query. Delayed replies
/// from the previous refresh cannot re-open an answered owner question.
fn Model::refresh_run_automation(
  self : Model,
  state : AutomationState,
  project : @app.ProjectId,
  effects : Array[Effect],
) -> AutomationState {
  let mut next = {
    ..state,
    pending: ReadOnlyArray::from_array(
      state.pending
      .iter()
      .filter(p => !(p.1 is Inspect(req) && req.project == project))
      .collect(),
    ),
    rows: ReadOnlyArray::from_array(
      state.rows.iter().filter(row => row.project != project).collect(),
    ),
    errors: ReadOnlyArray::from_array(
      state.errors.iter().filter(pair => pair.0 != project).collect(),
    ),
    confirmation: match state.confirmation {
      Some((row, _)) if row.project == project => None
      other => other
    },
  }
  guard self.runs_load(project).bind(RunsLoad::reply)
    is Some({ runs: Available(report), .. }) else {
    return next
  }
  if !report.runs.iter().any(run => run.live is Some(_)) {
    if self.strip is Delivery &&
      !report.parked.is_empty() &&
      report.live_runs is Known(items) &&
      !items.is_empty() {
      next = next.issue(Inspect({ project, run: None, query: List, }), effects)
      return next.issue(
        Inspect({ project, run: None, query: History(None), }),
        effects,
      )
    }
    return next
  }
  if self.strip is Delivery {
    next = next.issue(Inspect({ project, run: None, query: List, }), effects)
  }
  for query in [@app.TriggerQuery::History(None), Approvals, Actions] {
    next = next.issue(Inspect({ project, run: None, query, }), effects)
  }
  next
}

///|
pub fn AutomationState::for_run(
  self : AutomationState,
  project : @app.ProjectId,
  run : @app.Run,
) -> ReadOnlyArray[@app.TriggerEntry] {
  guard run.live is Some(live) else { return [] }
  self.rows.filter(row => row.project == project && row.run == live.run_id)
}

///|
/// A parked row has no live overlay. Use the server's bindings from the
/// same report, then match authorized history by full project and run ID.
pub fn AutomationState::parked_history(
  self : AutomationState,
  project : @app.ProjectId,
  report : @app.RunsReport,
  item : @app.ParkedRun,
) -> ReadOnlyArray[@app.TriggerEntry] {
  guard report.live_runs is Known(items) else { return [] }
  let ids = items
    .iter()
    .filter(summary => {
      if summary.project != project {
        return false
      }
      match item.subject {
        Branch(line) => summary.binding.branch() == Some(line)
        BaseChange(change) =>
          summary.binding.branch() is None &&
          summary.binding.change() == Some(change)
      }
    })
    .map(summary => summary.run_id)
    .collect()
  self.rows.filter(row => {
    row.project == project &&
    ids.contains(row.run) &&
    row.detail
    is (Activity(_)
    | Definition(
      { overview: Some({ permissions: { history: false, .. }, .. }), .. },
    ))
  })
}

///|
fn AutomationState::latest(
  self : AutomationState,
  project : @app.ProjectId,
  run : @app.Run,
) -> @app.TriggerActivity? {
  let mut newest : @app.TriggerActivity? = None
  for row in self.for_run(project, run) {
    if row.detail is Activity(activity) {
      if newest is Some(prev) && prev.at > activity.at {
        continue
      }
      newest = Some(activity)
    }
  }
  newest
}

///|
fn pending_request(row : @app.TriggerEntry) -> @app.ActionItemId? {
  match row.detail {
    Approval(a) => Some(a.request)
    Action(a) => Some(a.request)
    Activity({ status: "uncertain", request, .. }) => Some(request)
    _ => None
  }
}

///|
fn AutomationState::append_inbox(
  self : AutomationState,
  runs : Array[HomeRun],
  output : Array[ActionItem],
) -> Unit {
  let seen = []
  for item in runs {
    guard item.run.live is Some({ status: Active | Blocked, .. }) else {
      continue
    }
    for row in self.for_run(item.project.id, item.run) {
      guard pending_request(row) is Some(request) else { continue }
      let key = (row.project, row.run, request)
      if !seen.contains(key) {
        seen.push(key)
        output.push(TriggerDecision(item.project, item.run, row))
      }
    }
  }
}
