///|
#derive(Eq, Debug)
pub(all) enum WorkbenchMsg {
  Open(@app.ProjectId, String?)
  Leave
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
    selected: if input.operation == Overview {
      self.selected
    } else {
      None
    },
  }
  match answer {
    Ok(r) if r.request == input.request &&
      r.project == input.project &&
      r.operation == input.operation => {
      let notice = if r.preview is Some(_) {
        "Review the impact before confirming."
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
      }
    }
    _ => {
      let reason = match answer {
        Err(message) => message
        _ => "The reply did not match this request."
      }
      { ..base, notice: Some(reason + " · Request " + input.request), }
    }
  }
}

///|
fn Model::workbench_step(
  self : Model,
  action : WorkbenchMsg,
) -> (Model, Array[Effect]) {
  let state = self.improvements
  let effects : Array[Effect] = []
  guard self.connection is Connected else { return (self, []) }
  if action is Returned(input, answer) {
    if !state.pending.contains(input) {
      return (self, [])
    }
    let received = state.receive(input, answer)
    if state.project == Some(input.project) && input.operation != Overview {
      effects.push(FocusElementId("improvement-status"))
    }
    return ({ ..self, improvements: received, }, effects)
  }
  if action is Open(project, selected) &&
    self.find(project) is Some(_) &&
    !state.busy() {
    let model = self.show_process(Improvements)
    let fresh = {
      ..Workbench::initial(),
      serial: state.serial,
      recovery: state.recovery,
      project: Some(project),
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
    self.find(p) is Some(_) else {
    return (self, [])
  }
  let nonce = self.agents.client_nonce
  let next = match action {
    Leave => {
      effects.push(FocusElementId("improvement-open"))
      {
        ..Workbench::initial(),
        serial: state.serial,
        recovery: state.recovery,
      }
    }
    Reload if !state.busy() =>
      {
        ..state.issue(nonce, p, Overview, [], effects),
        verb: Overview,
        fields: [],
        selected: None,
      }
    Fill(verb, fields) if !state.busy() &&
      !(verb is (ApproveTrial | ApprovePromotion | Adopt)) => {
      effects.push(FocusElementId("improvement-operation"))
      { ..state.clear_impact(), verb, fields, notice: None, }
    }
    Choose(verb) if !state.busy() &&
      !(verb is (ApproveTrial | ApprovePromotion | Adopt)) => {
      effects.push(FocusElementId("improvement-operation"))
      { ..state.clear_impact(), verb, fields: [], notice: None, }
    }
    Edit(name, value) if !state.busy() => {
      let fields = state.fields.filter(f => f.name != name).iter().collect()
      if !value.trim().is_empty() {
        fields.push({ name, value, })
      }
      {
        ..state.clear_impact(),
        fields: ReadOnlyArray::from_array(fields),
        notice: None,
      }
    }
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
  if msg is Improvements(Open(_, _)) {
    return (self, [])
  }
  let mut state = self.improvements
  let effects = []
  let changed = self.client_nonce != before.client_nonce ||
    self.connection != before.connection ||
    self.projects != before.projects ||
    self.open_id() != before.open_id() ||
    self.active_workspace_ref() != before.active_workspace_ref()
  if changed || !(self.connection is Connected) {
    state = {
      ..Workbench::initial(),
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
    state = { ..state, reports: [], pending: [], notice: None, }
    if self.strip is Process &&
      state.project is Some(p) &&
      self.find(p) is Some(_) {
      state = state.issue(self.agents.client_nonce, p, Overview, [], effects)
    }
  }
  if self.connection is Connected && self.strip is (Home | Delivery) {
    for project in self.projects.unwrap_or([]) {
      if self.strip is Delivery && Some(project.id) != self.open_id() {
        continue
      }
      let refresh = match msg {
        TrackedListed(id, _) | RunsListed(id, _) | RunsFailed(id, _) =>
          id == project.id
        RunShown(id, _) => id == project.id
        _ => false
      }
      if refresh {
        state = state.issue(
          self.agents.client_nonce,
          project.id,
          Overview,
          [],
          effects,
        )
      }
    }
  }
  ({ ..self, improvements: state, }, effects)
}
