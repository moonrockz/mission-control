///|
/// A draft is private to the exact checkout that supplied its choices.
/// Never park an Account credential, an Assist session or a write approval.
#derive(Eq, Debug)
priv struct SetupBuffer {
  place : Route
  edits : ReadOnlyArray[(SetupStep, SetupDraft)]
  staged : ReadOnlyArray[@app.SetupAdvice]
}

///|
fn setup_report_place(report : @app.SetupReport) -> Route {
  match (report.project, report.workspace) {
    (Some(p), Some(ws)) => WorkspaceRoute(p.id, ws.id)
    (Some(p), None) => ProjectRoute(p.id)
    _ => NoRoute
  }
}

///|
fn Setup::change_place(self : Setup, place : Route) -> Setup {
  if self.place == place {
    return self
  }
  let saved = self.buffers.iter().find_first(row => row.place == place)
  let buffers = self.buffers.filter(row => row.place != place)
  let buffers = if self.edits.is_empty() && self.staged.is_empty() {
    buffers
  } else {
    ReadOnlyArray::from_array(
      [
        ..buffers,
        { place: self.place, edits: self.edits, staged: self.staged, },
      ],
    )
  }
  {
    ..self,
    buffers,
    place,
    edits: saved.map(row => row.edits).unwrap_or([]),
    staged: saved.map(row => row.staged).unwrap_or([]),
    panel: Closed,
    account_view: false,
    report: None,
    screen: None,
    draft: Setup::initial().draft,
  }
}

///|
/// The checklist can use a different project from the tracked activity filter.
pub fn Model::setup_project_id(self : Model) -> @app.ProjectId? {
  match self.repository {
    Some(draft) =>
      match draft.target {
        Registered(id, _) | DemoCopy(id, _) | ResetDemo(id) | ExitDemo(id) =>
          Some(id)
        Starter(_) | Demo(_) | Existing(_) | CopyPath(_) => None
      }
    None => self.setup.place.project()
  }
}

///|
/// Switching the checklist never changes a review decision or its scope.
pub fn Model::setup_project_locked(self : Model) -> Bool {
  self.repository is Some(_) ||
  self.setup.pending ||
  self.setup.panel.visible() ||
  self.setup.draft.github.active() ||
  self.demo_project() is Some(_) ||
  !(self.connection is Connected)
}

///|
fn Model::setup_place(self : Model, project : @app.ProjectId?) -> Route {
  match project {
    Some(id) if Some(id) != self.open_id() => ProjectRoute(id)
    _ if self.open_id() is Some(id) &&
      self.projects is Some(_) &&
      self.find(id) is None => NoRoute
    _ => self.open_place
  }
}

///|
/// Reads the setup of a place again. With `keep_report`, the last report of the same
/// place stays until the reply, so that the page keeps its layout: a button that moves
/// under the pointer gets no click.
fn Model::read_setup(
  self : Model,
  place : Route,
  page~ : SetupStep? = None,
  keep_report~ : Bool = false,
) -> (Model, Array[Effect]) {
  let setup = self.setup.change_place(place)
  let next = {
    ..self,
    setup: {
      ..setup,
      screen: None,
      report: if keep_report {
        setup.report
      } else {
        None
      },
      account_view: false,
      draft: Setup::initial().draft,
    },
  }
  next.request_setup(Status, page)
}

///|
/// Tab navigation keeps the last editor and its unsaved text. Explicit Back
/// closes the editor and restores a focus target that survives hidden panels.
fn Model::leave_setup(self : Model) -> (Model, Array[Effect]) {
  let s = self.setup
  let target : FocusTarget? = if s.draft.source_read is Some(_) {
    Some(TodayDetail)
  } else if s.account_view {
    Some(LiveItemTrigger(account_item_id))
  } else {
    None
  }
  let next = {
    ..self,
    setup: {
      ..s,
      panel: Closed,
      screen: None,
      account_view: false,
      draft: { ..Setup::initial().draft, path: s.draft.path, },
      destination: Overview,
    },
  }
  let (back, effects) = next.do_action(SetHomeView(s.return_view))
  if target is Some(focus) {
    effects.push(Focus(focus))
  }
  (back, effects)
}
