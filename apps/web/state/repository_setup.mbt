///|
/// A review belongs to one exact draft. Only Reviewed can send a digest.
#derive(Eq, Debug)
pub(all) enum RepositoryPhase {
  Editing
  Inspecting
  Reviewing
  Reviewed(@app.RepositorySetupReport)
  Applying
  Failed(String)
}

///|
/// Input is raw until the server resolves a name, path or registration.
#derive(Eq, Debug)
pub struct RepositoryDraft {
  target : @app.RepositoryTarget
  options : @app.RepositoryOptions
  inspection : @app.RepositorySetupReport?
  phase : RepositoryPhase
  priv origin_view : HomeView
  priv origin : StripItem
  priv trigger : String
}

///|
/// A local change invalidates a review and any reply for an earlier draft.
#derive(Eq, Debug)
pub(all) enum RepositoryEvent {
  Begin(@app.RepositoryTarget, String)
  EditTarget(String)
  SelectProject(@app.RepositoryTarget)
  DemoMode(Bool)
  Product(Bool)
  Knowledge(Bool)
  Workflow(Bool)
  Inspect
  Preview
  Back
  Apply
  Cancel
  Reply(Int32, Result[@app.RepositorySetupReport, String])
}

///|
let repository_defaults : @app.RepositoryOptions = {
  product: true,
  knowledge: true,
  workflow: false,
}

///|
/// An existing checkout needs inspection before the user chooses additions.
pub fn RepositoryDraft::needs_inspection(self : RepositoryDraft) -> Bool {
  self.target is (Registered(_, _) | Existing(_)) && self.inspection is None
}

///|
/// The server checks all path and name rules.
pub fn RepositoryDraft::has_target(self : RepositoryDraft) -> Bool {
  match self.target {
    Existing(raw) | CopyPath(raw) | Starter(raw) | Demo(raw) =>
      !raw.trim().is_empty()
    _ => true
  }
}

///|
/// Only use the list Home has already read. Listing workspaces to inspect a
/// target could reconcile registrations before the user has confirmed them.
pub fn RepositoryDraft::needs_workspace(
  self : RepositoryDraft,
  model : Model,
) -> Bool {
  match self.target {
    Registered(id, None) | DemoCopy(id, None) =>
      match model.workspace_load(id) {
        Some(Ready(Populated(set))) => set.length() > 1
        _ =>
          model.find(id) is Some({ registration: Some({ count, .. }), .. }) &&
          count > 1
      }
    _ => false
  }
}

///|
/// A workspace switch would clear these buffers. Applying additions to the
/// current workspace leaves the editors and their unsaved text intact.
pub fn RepositoryDraft::switch_warning(
  self : RepositoryDraft,
  model : Model,
  report : @app.RepositorySetupReport,
) -> String? {
  let same = match self.target {
    Registered(project, Some(workspace)) =>
      model.open_id() == Some(project) &&
      model.active_workspace_id() == Some(workspace)
    Registered(_, None) | Existing(_) =>
      model.active_workspace_value() is Some(ws) && ws.path == report.path
    _ => false
  }
  if same {
    return None
  }
  if !model.improvements.fields.is_empty() ||
    model.improvements.pending.iter().any(r => r.operation.writes()) ||
    model.dialog is FeedbackDialog(_) {
    return Some(
      "Cancel setup and finish or discard your feedback in Processes before switching workspaces.",
    )
  }
  if model.products_authoring.draft is Some(_) {
    return Some(
      "Cancel setup and save or discard your Product Studio draft before switching workspaces.",
    )
  }
  if model.config_editor_is_dirty(Project) ||
    model.config_editor_is_dirty(LocalOverride) {
    return Some(
      "Cancel setup and save or revert your configuration edits before switching workspaces.",
    )
  }
  let composer = model.agents.composer
  if !composer.prompt.is_empty() &&
    (
      composer.workspace_id is Some(_) ||
      composer.target is Some(_) ||
      composer.action != General
    ) {
    return Some(
      "Cancel setup and finish or clear your agent prompt before switching workspaces.",
    )
  }
  None
}

///|
fn Model::repository_step(
  self : Model,
  event : RepositoryEvent,
) -> (Model, Array[Effect]) {
  if event is Begin(target, trigger) {
    guard self.connection is Connected &&
      !self.home_scope_locked() &&
      !self.setup.panel.visible() &&
      !self.setup.draft.github.active() &&
      self.repository is None else {
      return (self, [])
    }
    let draft : RepositoryDraft = {
      target,
      trigger,
      origin: self.strip,
      origin_view: self.home_view,
      options: repository_defaults,
      inspection: None,
      phase: Editing,
    }
    let opened = {
      ..self,
      strip: Home,
      home_view: Setup,
      repository: Some(draft),
      setup: { ..self.setup, paused_repository: None, },
      settings: Closed,
      sidebar_hover: None,
    }
    let (next, effects) = match target {
      Registered(_, _) => opened.repository_step(Inspect)
      ResetDemo(_) | ExitDemo(_) => opened.repository_step(Preview)
      _ => (opened, [])
    }
    return (next, [FocusElementId("mc-repository-heading"), ..effects])
  }
  guard self.repository is Some(d) else { return (self, []) }
  let edit = fn(next : RepositoryDraft) { { ..self, repository: Some(next), } }
  let send = fn(phase : RepositoryPhase, confirm : String?) {
    let epoch = self.repository_epoch + 1
    let request : @app.RepositorySetupRequest = {
      target: d.target,
      options: d.options,
      confirm,
    }
    let next = edit({ ..d, phase, })
    (
      { ..next, repository_epoch: epoch, },
      [Effect::Call(RepositorySetup(epoch, request))],
    )
  }
  let heading = Effect::FocusElementId("mc-repository-heading")
  guard !(d.phase is Applying) || event is Reply(_, _) else {
    return (self, [])
  }
  match event {
    Begin(_, _) => (self, [])
    Cancel =>
      (
        { ..self, repository: None, strip: d.origin, home_view: d.origin_view, },
        if d.origin is Home {
          // A narrow companion closes when setup opens. Prefer the trigger
          // when it is still present, then recover on the originating tab.
          [FocusElementId(d.trigger), KeepFocusOn(HomeSubTab(d.origin_view))]
        } else {
          [FocusElementId(d.trigger)]
        },
      )
    DemoMode(_) | SelectProject(_) | EditTarget(_) => {
      // A keypress and a choice may arrive before the next render. Use the
      // current text, not the value captured by the last rendered button.
      let (current, demo) = match event {
        SelectProject(project) =>
          (project, d.target is (CopyPath(_) | DemoCopy(_, _)))
        DemoMode(mode) => (d.target, mode)
        EditTarget(text) =>
          match d.target {
            Starter(_) => (@app.RepositoryTarget::Starter(text), false)
            Demo(_) => (Demo(text), true)
            Existing(_) => (Existing(text), false)
            CopyPath(_) => (CopyPath(text), true)
            _ => return (self, [])
          }
        _ => return (self, [])
      }
      let target : @app.RepositoryTarget = match current {
        Starter(name) | Demo(name) =>
          if demo {
            Demo(name)
          } else {
            Starter(name)
          }
        Existing(path) | CopyPath(path) =>
          if demo {
            CopyPath(path)
          } else {
            Existing(path)
          }
        Registered(id, ws) | DemoCopy(id, ws) =>
          if demo {
            DemoCopy(id, ws)
          } else {
            Registered(id, ws)
          }
        _ => return (self, [])
      }
      if target == d.target && d.phase is Editing {
        return (self, [])
      }
      let same_kind = match (d.target, target) {
        (Starter(_), Starter(_)) | (Demo(_), Demo(_)) => true
        _ => false
      }
      let next = edit({
        ..d,
        target,
        phase: Editing,
        inspection: None,
        options: if same_kind {
          d.options
        } else {
          repository_defaults
        },
      })
      if target is Registered(_, _) {
        next.repository_step(Inspect)
      } else {
        (next, [])
      }
    }
    Product(_) | Knowledge(_) | Workflow(_) => {
      let options = match event {
        Product(product) => { ..d.options, product, }
        Knowledge(knowledge) => { ..d.options, knowledge, }
        Workflow(workflow) => { ..d.options, workflow, }
        _ => d.options
      }
      (edit({ ..d, options, phase: Editing, }), [])
    }
    Back => (edit({ ..d, phase: Editing, }), [heading])
    Inspect if d.needs_inspection() &&
      d.has_target() &&
      !d.needs_workspace(self) => send(Inspecting, None)
    Preview if !d.needs_inspection() &&
      d.has_target() &&
      !d.needs_workspace(self) => send(Reviewing, None)
    Apply if d.phase is Reviewed(report) &&
      report.conflicts.is_empty() &&
      d.switch_warning(self, report) is None &&
      !report.digest.is_empty() => send(Applying, Some(report.digest))
    Reply(epoch, result) if epoch == self.repository_epoch &&
      d.phase is (Inspecting | Reviewing | Applying) =>
      match result {
        Err(text) =>
          (
            edit({ ..d, phase: Failed(text), }),
            [FocusElementId("mc-repository-error")],
          )
        Ok(report) if d.phase is Applying && report.applied =>
          self.open_repository(report)
        Ok(report) if d.phase is Inspecting => {
          let options = { ..d.options, workflow: report.detected.workflow, }
          (
            edit({ ..d, phase: Editing, inspection: Some(report), options, }),
            if d.target is Existing(_) {
              [heading]
            } else {
              []
            },
          )
        }
        Ok(report) => (edit({ ..d, phase: Reviewed(report), }), [heading])
      }
    _ => (self, [])
  }
}

///|
/// Stay on Today. Read the confirmed workspace, even if another one was
/// open before setup. Drop all reports that refer to the earlier directory.
fn Model::open_repository(
  self : Model,
  report : @app.RepositorySetupReport,
) -> (Model, Array[Effect]) {
  let place : Route = match report.open {
    Some(ws) => WorkspaceRoute(ws.project, ws.workspace)
    None => NoRoute
  }
  let base = if self.open_place == place {
    self
  } else {
    {
      ..self.reset_workspace_config_state(),
      products_authoring: self.products_authoring.reset_for_workspace_switch(),
      products_selection: LandscapeGraph,
    }
  }
  // Keep only checkout-bound inputs. Re-read reports and require a new
  // review before any further write, including on the same checkout.
  let bound = self.setup.change_place(place)
  let next = {
    ..base.clear_review_context(),
    repository: None,
    strip: Home,
    home_view: Today,
    open_place: place,
    today_project: place.project(),
    today_selection: None,
    discovery: None,
    history: self.history.replace_current({
      ..self.nav_target(),
      route: place,
      strip: Home,
    }),
    setup: {
      ..Setup::initial(),
      epoch: self.setup.epoch + 1,
      place,
      buffers: bound.buffers,
      edits: bound.edits,
      staged: bound.staged,
    },
  }
  let (next, effects) = match report.open {
    Some(ws) => next.ensure_workspaces(ws.project, force=true)
    None => (next, [])
  }
  let (next, effects) = if next.open_id() == self.open_id() &&
    next.active_workspace_id() == self.active_workspace_id() {
    let (next, more) = next.read_setup(place)
    (next, [..effects, ..more])
  } else {
    (next, effects)
  }
  (next, [Call(ReadProjects), ..effects, FocusElementId(main_title_id)])
}

///|
/// Server ownership, never a name or a marker in a checkout, enables demo UI.
pub fn Model::demo_project(self : Model) -> @app.Project? {
  self.open_project().filter(p => p.demo)
}

///|
/// A demo has its own readings. Do not mix sample work with real projects.
pub fn Model::activity_projects(self : Model) -> ReadOnlyArray[@app.Project] {
  if self.demo_project() is Some(project) {
    return [project]
  }
  let projects = self.projects.unwrap_or([])
  // A newly confirmed workspace can arrive before the project list. Wait
  // for the server's ownership flag before asking for project activity.
  if self.open_id() is Some(id) &&
    self.today_project == Some(id) &&
    self.find(id) is None {
    return []
  }
  if projects.iter().any(p => p.demo) &&
    self.open_id() is None &&
    self.setup.pending {
    return []
  }
  projects.filter(p => !p.demo)
}

///|
fn Model::reconcile_repository(self : Model, before : Model) -> Model {
  let next = if self.repository is Some(_) &&
    (
      !(self.strip is Home && self.home_view is Setup) ||
      !(self.connection is Connected)
    ) {
    { ..self, repository: None, }
  } else {
    self
  }
  let demo = next.demo_project()
  if demo is Some(project) && next.today_project != Some(project.id) {
    {
      ..next.clear_review_context(),
      today_project: Some(project.id),
      today_selection: None,
      discovery: None,
    }
  } else if demo is None &&
    before.demo_project() is Some(project) &&
    next.today_project == Some(project.id) {
    {
      ..next.clear_review_context(),
      today_project: None,
      today_selection: None,
    }
  } else {
    next
  }
}

///|
/// A tab change keeps repository inputs but retires the review. The next
/// preview must use the current filesystem and a new request epoch.
fn Model::repository_tab(self : Model, prior : HomeView) -> Model {
  if self.home_view == prior {
    return self
  }
  if prior is Setup &&
    self.repository is Some(draft) &&
    !(draft.phase is Applying) &&
    !(draft.target is (ResetDemo(_) | ExitDemo(_))) {
    return {
      ..self,
      repository: None,
      setup: {
        ..self.setup,
        paused_repository: Some({ ..draft, phase: Editing, }),
      },
    }
  }
  if self.home_view is Setup &&
    self.setup.paused_repository is Some(draft) &&
    !self.home_scope_locked() {
    return {
      ..self,
      repository: Some(draft),
      setup: { ..self.setup, paused_repository: None, },
    }
  }
  self
}
