///|
#derive(Eq, Debug)
pub(all) enum WorkbenchMsg {
  Open(@app.ProjectId, String?)
  Related(@app.ProjectId, String)
  Revisit(String)
  OpenFeedback(@app.ProjectId, String)
  Browse(FeedbackStage, String?)
  FilterWave(String)
  CaptureEdit(String, String)
  CaptureProject(@app.ProjectId)
  DismissSaved
  CaptureSend
  Leave
  Start(String, @app.ImprovementVerb, ReadOnlyArray[@app.ImprovementField])
  Fill(@app.ImprovementVerb, ReadOnlyArray[@app.ImprovementField])
  Choose(@app.ImprovementVerb)
  Edit(String, String)
  Send
  Confirm
  Reload
  Returned(@app.ImprovementRequest, Result[@app.ImprovementReport, String])
}

///|
#derive(Eq, Debug)
pub struct Workbench {
  saved : Bool
  stage : FeedbackStage
  related : FeedbackLookup?
  wave : String
  prior : ReadOnlyArray[String]
  serial : Int32
  project : @app.ProjectId?
  selected : String?
  reports : ReadOnlyArray[@app.ImprovementReport]
  pending : ReadOnlyArray[@app.ImprovementRequest]
  recovery : ReadOnlyArray[(@app.ProjectId, String)]
  verb : @app.ImprovementVerb
  fields : ReadOnlyArray[@app.ImprovementField]
  notice : String?
}

///|
pub fn Workbench::initial() -> Workbench {
  {
    saved: false,
    stage: Collect,
    related: None,
    wave: "",
    prior: [],
    serial: 0,
    project: None,
    selected: None,
    reports: [],
    pending: [],
    recovery: [],
    verb: Overview,
    fields: [],
    notice: None,
  }
}

///|
pub fn Workbench::value(self : Workbench, name : String) -> String {
  self.fields
  .iter()
  .find_first(f => f.name == name)
  .map(f => f.value)
  .unwrap_or("")
}

///|
pub fn Workbench::report(
  self : Workbench,
  p : @app.ProjectId,
) -> @app.ImprovementReport? {
  self.reports.iter().find_first(r => r.project == p)
}

///|
pub fn Workbench::busy(self : Workbench) -> Bool {
  self.related is Some(_) ||
  self.pending.iter().any(i => Some(i.project) == self.project)
}

///|
pub fn Workbench::approval(self : Workbench) -> @app.ImprovementVerb? {
  guard self.project is Some(p) &&
    self.report(p) is Some(r) &&
    r.preview is Some(_) else {
    return None
  }
  match r.operation {
    PreviewHandoff if r.feedback
      .iter()
      .any(row => {
        row.kind is Preview &&
        Some(row.id) == r.preview.map(id => id.to_string())
      }) => Some(AuthorizeHandoff)
    PreviewTrial => Some(ApproveTrial)
    PreviewPromotion => Some(ApprovePromotion)
    PreviewAdoption => Some(Adopt)
    _ => None
  }
}

///|
fn Workbench::issue(
  self : Workbench,
  nonce : String,
  p : @app.ProjectId,
  verb : @app.ImprovementVerb,
  fields : ReadOnlyArray[@app.ImprovementField],
  effects : Array[Effect],
) -> Workbench {
  let serial = self.serial + 1
  let key = "workbench/\{nonce}/\{serial}"
  guard @app.improvement_request(p, key, verb, fields) is Some(input) else {
    return {
      ..self,
      notice: Some("Complete the required fields before continuing."),
    }
  }
  effects.push(Call(ImprovementCall(input)))
  let recovery = if verb.writes() {
    let recent = self.recovery.iter().take(15).collect()
    ReadOnlyArray::from_array([(p, key), ..recent])
  } else {
    self.recovery
  }
  {
    ..self,
    serial,
    recovery,
    notice: None,
    prior: if self.stage != Trials && verb != Overview {
      self.report(p).map(report => report.feedback.map(r => r.id)).unwrap_or([])
    } else {
      []
    },
    reports: self.reports.filter(r => r.project != p),
    pending: ReadOnlyArray::from_array(
      [..self.pending.filter(i => i.project != p), input],
    ),
  }
}

///|
fn Workbench::clear_impact(self : Workbench) -> Workbench {
  {
    ..self,
    reports: self.reports.map(r => {
      ..r,
      preview: None,
      feedback: r.feedback.filter(row => row.kind != Preview),
      rows: r.rows.filter(row => row.kind != Impact),
    }),
  }
}

///|
fn Workbench::receive(
  self : Workbench,
  input : @app.ImprovementRequest,
  answer : Result[@app.ImprovementReport, String],
) -> Workbench {
  guard self.pending.contains(input) else { return self }
  let base = {
    ..self,
    pending: self.pending.filter(i => i != input),
    reports: self.reports.filter(r => r.project != input.project),
    fields: if input.operation == Overview {
      self.fields
    } else {
      []
    },
    verb: if input.operation == Overview {
      self.verb
    } else {
      Overview
    },
    selected: if input.operation == Overview || self.stage != Trials {
      self.selected
    } else {
      None
    },
  }
  match answer {
    Ok(r) if r.request == input.request &&
      r.project == input.project &&
      r.operation == input.operation => {
      let notice = if r.operation == AuthorizeHandoff {
        match
          r.feedback
          .iter()
          .find_first(row => {
            row.kind == Handoff && Some(row.id) == input.get("preview")
          })
          .map(row => row.state) {
          Some("Prepared") => "Manual handoff ready. Nothing was sent."
          Some("Confirmed" | "Delivered") => "Delivery evidence received."
          _ => "Receipt unconfirmed. Check the destination before retrying."
        }
      } else if r.preview is Some(_) {
        "Review the impact before confirming."
      } else if self.stage != Trials && r.operation.writes() {
        match r.operation {
          Suggest => "Outcome ready for review."
          Accept => "Outcome accepted."
          CheckOutcome => "Return check recorded."
          RecordDelivery => "Delivery evidence recorded."
          _ => "Saved."
        }
      } else if r.operation.writes() {
        r.operation.label() +
        " · request " +
        r.request +
        " recorded. Check individual results."
      } else {
        "Up to date"
      }
      {
        ..base,
        reports: ReadOnlyArray::from_array([..base.reports, r]),
        recovery: base.recovery.filter(pair => {
          pair != (input.project, input.request)
        }),
        notice: Some(notice),
      }.after_report(r)
    }
    _ => {
      let reason = match answer {
        Err(message) => message
        _ => "The reply did not match this request."
      }
      // Drop stale replies and approval tokens. An editor can resume only
      // after a new Overview shows its original row under current grants.
      let retry = self.stage != Trials &&
        self.selected is Some(_) &&
        self.verb != Overview &&
        input.operation != AuthorizeHandoff
      {
        ..base,
        verb: if retry {
          self.verb
        } else {
          Overview
        },
        fields: if retry {
          self.fields
        } else {
          []
        },
        notice: Some(
          reason +
          " · Request " +
          input.request +
          (if retry {
            " · Refresh to check access and recover your draft."
          } else {
            ""
          }),
        ),
      }
    }
  }
}

///|
fn Model::workbench_step(
  self : Model,
  action : WorkbenchMsg,
) -> (Model, Array[Effect]) {
  guard !self.feedback_isolated() else { return (self, []) }
  if action is DismissSaved {
    return (
      { ..self, improvements: { ..self.improvements, saved: false, }, },
      [],
    )
  }
  if self.dialog is FeedbackDialog(draft) {
    match action {
      CaptureEdit(_, _) | CaptureProject(_) | CaptureSend =>
        return self.capture_step(draft, action)
      Returned(input, answer) if draft.pending == Some(input) &&
        self.connection is Connected =>
        return self.capture_reply(draft, input, answer)
      _ => ()
    }
  }
  let state = self.improvements
  let effects : Array[Effect] = []
  guard self.connection is Connected else { return (self, []) }
  if action is Returned(input, answer) {
    if !state.pending.contains(input) || !self.feedback_target(input.project) {
      return (self, [])
    }
    let received = state.receive(input, answer)
    if state.related is Some(lookup) && input.operation == Overview {
      return (
        {
          ..self,
          improvements: received.lookup_next(
            {
              ..lookup,
              remaining: lookup.remaining.filter(id => self.feedback_target(id)),
            },
            input.project,
            self.agents.client_nonce,
            effects,
          ),
        },
        effects,
      )
    }
    if state.project == Some(input.project) && input.operation != Overview {
      effects.push(FocusElementId("improvement-status"))
    }
    return ({ ..self, improvements: received, }, effects)
  }
  if action is Revisit(id) &&
    self.strip == Process &&
    state.project is Some(project) &&
    state.report(project) is Some(report) &&
    report.feedback.iter().find_first(r => r.kind == IntentLink && r.id == id)
    is Some(row) &&
    self
    .feedback_projects()
    .iter()
    .find_first(p => Some(p.id.to_string()) == row.get("scope"))
    is Some(target) &&
    row.get("intent") is Some(key) {
    let (place, open) = if self.open_id() == Some(target.id) {
      (self, [])
    } else {
      self.show(target.id, record=true)
    }
    let (plan, fx) = place.do_action(SetPerspective(Plan))
    let link : FeedbackReturn = {
      source: project,
      target: target.id,
      outcome: id,
      key,
    }
    let next = {
      ..plan,
      selected_live_intent: None,
      plan_view: Board,
      feedback_return: Some(link),
    }
    return (
      { ..next, history: self.history.push(next.nav_target()), },
      [..open, ..fx, FocusElementId(main_title_id)],
    )
  }
  if action is Related(project, subject) &&
    self.feedback_target(project) &&
    !state.busy() {
    let lookup = self.feedback_lookup(project, subject)
    let (next, fx) = self.workbench_step(Open(project, None))
    return (
      { ..next, improvements: { ..next.improvements, related: Some(lookup), }, },
      fx,
    )
  }
  if action is OpenFeedback(project, id) &&
    self.feedback_target(project) &&
    !state.pending.iter().any(r => r.operation.writes()) {
    let idle = { ..self, improvements: { ..state, pending: [], }, }
    let (next, fx) = idle.workbench_step(Open(project, Some(id)))
    return (
      { ..next, improvements: { ..next.improvements, stage: Collect, }, },
      fx,
    )
  }
  // Home shows a project while it refreshes. Opening replaces that read.
  if action is Open(project, selected) &&
    self.feedback_target(project) &&
    state.related is None &&
    !state.pending.iter().any(r => r.operation.writes()) {
    let model = self.show_process(Improvements)
    let fresh = {
      ..Workbench::initial(),
      serial: state.serial,
      recovery: state.recovery,
      project: Some(project),
      stage: if selected is Some(_) {
        Trials
      } else {
        Collect
      },
      selected,
    }
    let started = fresh.issue(
      self.agents.client_nonce,
      project,
      Overview,
      [],
      effects,
    )
    return (
      { ..model, improvements: started, },
      [..effects, FocusElementId("improvement-heading")],
    )
  }
  guard self.strip is Process &&
    state.project is Some(p) &&
    self.feedback_target(p) else {
    return (self, [])
  }
  if action is Start(id, op, inputs) &&
    !state.busy() &&
    state.report(p) is Some(report) &&
    report.feedback
    .iter()
    .any(r => r.id == id && feedback_stage(r) == state.stage) {
    let marked = { ..self, improvements: { ..state, selected: Some(id), }, }
    return marked.workbench_step(Fill(op, inputs))
  }
  let nonce = self.agents.client_nonce
  let next = match action {
    Browse(stage, selected) if !state.busy() => {
      if selected is Some(_) {
        effects.push(FocusElementId("feedback-detail"))
      }
      let wave = if selected is Some(id) &&
        state.report(p) is Some(report) &&
        !feedback_in_wave(report.feedback, state.wave)
        .iter()
        .any(row => row.id == id) {
        ""
      } else {
        state.wave
      }
      state.browse(stage, selected, wave)
    }
    FilterWave(wave) if !state.busy() => state.browse(state.stage, None, wave)
    Leave => {
      effects.push(FocusElementId("improvement-open"))
      {
        ..Workbench::initial(),
        serial: state.serial,
        recovery: state.recovery,
      }
    }
    Reload if !state.busy() &&
      state.stage != Trials &&
      state.verb != Overview &&
      state.selected is Some(_) => state.issue(nonce, p, Overview, [], effects)
    Reload if !state.busy() =>
      {
        ..state.issue(nonce, p, Overview, [], effects),
        verb: Overview,
        fields: [],
        selected: None,
      }
    Fill(verb, fields) if !state.busy() &&
      !(verb is (ApproveTrial | ApprovePromotion | Adopt | AuthorizeHandoff)) => {
      effects.push(FocusElementId("improvement-operation"))
      {
        ..state.clear_impact(),
        stage: if verb is History {
          Trials
        } else {
          state.stage
        },
        verb,
        fields,
        notice: None,
      }
    }
    Choose(verb) if !state.busy() &&
      !(verb is (ApproveTrial | ApprovePromotion | Adopt | AuthorizeHandoff)) => {
      effects.push(
        FocusElementId(
          if state.stage != Trials && verb == Overview {
            "feedback-detail"
          } else {
            "improvement-operation"
          },
        ),
      )
      { ..state.clear_impact(), verb, fields: [], notice: None, }
    }
    Edit(name, value) if !state.busy() => {
      let fields = state.fields
        .filter(f => {
          f.name != name &&
          !(name == "kind" && (f.name == "revision" || f.name == "outcome"))
        })
        .iter()
        .collect()
      if !value.trim().is_empty() {
        fields.push({ name, value, })
      }
      {
        ..state.clear_impact(),
        fields: ReadOnlyArray::from_array(fields),
        notice: None,
      }
    }
    Send if !state.busy() && state.stage != Trials && state.report(p) is None =>
      state
    Send if !state.busy() =>
      state.issue(nonce, p, state.verb, state.fields, effects)
    Confirm if !state.busy() => {
      guard state.approval() is Some(verb) &&
        state.report(p) is Some({ preview: Some(id), .. }) else {
        return (self, [])
      }
      state.issue(
        nonce,
        p,
        verb,
        [{ name: "preview", value: id.to_string(), }],
        effects,
      )
    }
    _ => state
  }
  let model = if action is Leave { self.show_process(Automation) } else { self }
  ({ ..model, improvements: next, }, effects)
}

///|
fn Model::sync_workbench(
  self : Model,
  before : Model,
  msg : Msg,
) -> (Model, Array[Effect]) {
  if self.feedback_isolated() {
    // Drop all private reports and pending correlations before a late reply
    // can advance a lookup. Keep serials monotonic across demo entry and exit.
    let isolated = {
      ..self,
      feedback_return: None,
      improvements: {
        ..Workbench::initial(),
        serial: self.improvements.serial,
      },
      process_view: if self.process_view is Improvements {
        Workflow
      } else {
        self.process_view
      },
    }
    if isolated.dialog is FeedbackDialog(_) {
      return isolated.close_dialog()
    }
    return (isolated, [])
  }
  if msg is Improvements(Open(_, _) | OpenFeedback(_, _) | Related(_, _)) {
    if self.strip is Process &&
      self.process_view is Improvements &&
      self.improvements.serial != before.improvements.serial {
      return ({ ..self, feedback_return: None, }, [])
    }
    return (self, [])
  }
  let mut state = self.improvements
  let effects = []
  // Startup fills in the project, its workspace and its registration one after
  // another. Only a switch or a removal makes the current feedback old.
  let changed = self.client_nonce != before.client_nonce ||
    self.connection != before.connection ||
    before.project_ids().iter().any(id => self.find(id) is None) ||
    (before.open_id() is Some(_) && self.open_id() != before.open_id()) ||
    (
      before.active_workspace_ref() is Some(_) &&
      self.active_workspace_ref() != before.active_workspace_ref()
    )
  let model = if self.dialog is FeedbackDialog(draft) &&
    (
      self.client_nonce != before.client_nonce ||
      (
        !(self.connection is Connected) &&
        (draft.pending is Some(_) || !(self.connection is Reconnecting))
      )
    ) {
    let (closed, fx) = self.close_dialog()
    for e in fx {
      effects.push(e)
    }
    closed
  } else {
    self
  }
  // Home shows every project. A switch or a removal leaves the reads and reports
  // of the other projects valid.
  let same_home = self.home_visible() &&
    before.home_visible() &&
    self.client_nonce == before.client_nonce
  if changed || !(self.connection is Connected) {
    let (reports, pending) = if same_home {
      (
        state.reports.filter(r => self.feedback_target(r.project)),
        state.pending.filter(r => {
          r.operation == Overview && self.feedback_target(r.project)
        }),
      )
    } else {
      ([], [])
    }
    state = {
      ..Workbench::initial(),
      reports,
      pending,
      serial: state.serial,
      recovery: if self.client_nonce == before.client_nonce {
        state.recovery
      } else {
        []
      },
    }
  }
  if self.strip != before.strip {
    // Keep unsent fields inside this session and workspace. Never restore
    // an approval, an outstanding request or a stale permission projection.
    state = { ..state, reports: [], pending: [], related: None, notice: None, }
    if self.strip is Process &&
      state.project is Some(p) &&
      self.feedback_target(p) {
      state = state.issue(self.agents.client_nonce, p, Overview, [], effects)
    }
  }
  if self.connection is Connected && self.strip is (Home | Delivery) {
    let refresh_home = !same_home || msg is HomeRefreshDue
    for project in self.feedback_projects() {
      if self.strip is Delivery && Some(project.id) != self.open_id() {
        continue
      }
      let refresh = match msg {
        TrackedListed(id, _) | RunsListed(id, _) | RunsFailed(id, _) =>
          id == project.id
        RunShown(id, _) => id == project.id
        // A project without registered workspaces completes its activity read
        // at once and never sends a tracked reply.
        _ =>
          self.home_visible() &&
          !self.run_queue.contains(project.id) &&
          self.runs_load(project.id) is Some(Received(_)) &&
          (refresh_home || !(before.runs_load(project.id) is Some(Received(_))))
      }
      if refresh && !state.pending.iter().any(i => i.project == project.id) {
        // Show the current checks until the reply replaces or refuses them.
        let reports = state.reports
        state = {
          ..state.issue(
            self.agents.client_nonce,
            project.id,
            Overview,
            [],
            effects,
          ),
          reports,
        }
      }
    }
  }
  (
    {
      ..model,
      improvements: state,
      feedback_return: if self.connection is Connected &&
        self.client_nonce == before.client_nonce &&
        self.feedback_return is Some(link) &&
        self.open_id() == Some(link.target) &&
        self.feedback_target(link.source) &&
        self.feedback_target(link.target) {
        self.feedback_return
      } else {
        None
      },
    },
    effects,
  )
}
