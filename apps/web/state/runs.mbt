// The runs of each project, for Home and for the list column of Delivery
// (design UI-2, UI-4). The page asks the server with `list_runs` and keeps the
// last reply of each project.

///|
/// The reply of `list_runs` for one project, and the time when it came.
#derive(Eq, Debug)
pub struct RunsReply {
  runs : @app.TrackedRuns
  /// The time of the page when the reply came. The age of a run and of the base
  /// is counted to this time, so a view needs no clock.
  at : @app.UnixMillis
}

///|
pub extend RunsReply with Eq::{equal, not_equal}

///|
pub extend RunsReply with @debug.Debug::{to_repr}

///|
/// The runs of one project, as the page knows them.
#derive(Eq, Debug)
pub(all) enum RunsLoad {
  /// A call waits. The last reply, if there is one, stays in view.
  Waiting(RunsReply?)
  /// No call waits.
  Received(RunsReply)
}

///|
pub extend RunsLoad with Eq::{equal, not_equal}

///|
pub extend RunsLoad with @debug.Debug::{to_repr}

///|
/// The last reply, or `None` before the first one.
pub fn RunsLoad::reply(self : RunsLoad) -> RunsReply? {
  match self {
    Waiting(last) => last
    Received(reply) => Some(reply)
  }
}

///|
/// The identity of a run in the runs of one project. Two runs of one change
/// have the same name, so the name does not identify a run. A branch has one
/// run, and a change on the base with no branch has one run.
#derive(Eq, Debug)
pub(all) enum RunKey {
  /// The run of a branch.
  BranchRun(@app.LineName)
  /// The run of a change on the base, with no branch.
  BaseRun(@app.ChangeName)
}

///|
pub extend RunKey with Eq::{equal, not_equal}

///|
pub extend RunKey with @debug.Debug::{to_repr}

///|
/// The identity of `run`: its branch, or its change when it has no branch.
pub fn RunKey::of_run(run : @app.Run) -> RunKey {
  match run.branch {
    Some(branch) => BranchRun(branch)
    // `@app.Run::Run` gives a run with no branch exactly one change.
    None => BaseRun(run.changes[0].change)
  }
}

///|
/// Whether `run` has this identity.
pub fn RunKey::is_of(self : RunKey, run : @app.Run) -> Bool {
  RunKey::of_run(run) == self
}

///|
/// Whether the page is in view, as the browser tells it.
#derive(Eq, Debug)
pub(all) enum PageVisibility {
  PageVisible
  PageHidden
}

///|
pub extend PageVisibility with Eq::{equal, not_equal}

///|
pub extend PageVisibility with @debug.Debug::{to_repr}

///|
/// The time between two refreshes of Home, in milliseconds (design UI-4).
pub let home_refresh_millis : Int32 = 30_000

///|
/// The runs of a project, or `None` when the page did not ask for them.
pub fn Model::runs_load(self : Model, id : @app.ProjectId) -> RunsLoad? {
  self.runs.iter().find_first(pair => pair.0 == id).map(pair => pair.1)
}

///|
/// The model with this state of the runs of a project.
fn Model::with_runs_load(
  self : Model,
  id : @app.ProjectId,
  load : RunsLoad,
) -> Model {
  let next = self.runs.iter().filter(pair => pair.0 != id).collect()
  next.push((id, load))
  { ..self, runs: ReadOnlyArray::from_array(next), }
}

///|
/// Home is in view: the strip item `Home` is selected, the page is not hidden,
/// and the server is connected. The refresh timer of Home exists only then
/// (design UI-4).
pub fn Model::home_visible(self : Model) -> Bool {
  self.discovery is None &&
  self.repository is None &&
  self.strip is Home &&
  self.page_visibility is PageVisible &&
  self.connection is Connected
}

///|
/// The model that asks for the runs of each project in `ids`. A project whose
/// call waits gets no second call (design UI-4).
fn Model::ask_runs(
  self : Model,
  ids : Array[@app.ProjectId],
) -> (Model, Array[Effect]) {
  guard self.connection is Connected else { (self, []) }
  let mut next = self
  let effects : Array[Effect] = []
  let mut free = 4 - self.runs.filter(pair => pair.1 is Waiting(_)).length()
  let mut pending = self.run_queue.iter().collect()
  for id in ids {
    if self.find(id) is Some({ registration: Some({ count: 0, .. }), .. }) {
      next = next.with_runs_load(
        id,
        Received({ runs: Empty, at: @app.UnixMillis::zero(), }),
      )
      pending = pending.filter(item => item != id)
      continue
    }
    if self.runs_load(id) is Some(Waiting(_)) {
      continue
    }
    if free <= 0 {
      if !pending.contains(id) {
        pending.push(id)
      }
      continue
    }
    free -= 1
    pending = pending.filter(item => item != id)
    match next.runs_load(id) {
      Some(Waiting(_)) => ()
      Some(Received(reply)) => {
        next = next.with_runs_load(id, Waiting(Some(reply)))
        effects.push(Call(ReadRuns(id)))
      }
      None => {
        next = next.with_runs_load(id, Waiting(None))
        effects.push(Call(ReadRuns(id)))
      }
    }
  }
  ({ ..next, run_queue: ReadOnlyArray::from_array(pending), }, effects)
}

///|
/// The model with the reply of `list_runs` for a project, which came at `at`.
fn Model::receive_runs(
  self : Model,
  id : @app.ProjectId,
  runs : @app.ProjectRuns,
  at~ : @app.UnixMillis,
) -> Model {
  let runs : @app.TrackedRuns = match runs {
    Available(report) => Available(report)
    Unavailable(text) => Unavailable(text)
  }
  self.with_runs_load(id, Received({ runs, at, }))
}

///|
/// The IDs of the projects in the list.
fn Model::project_ids(self : Model) -> Array[@app.ProjectId] {
  self.activity_projects().iter().map(project => project.id).collect()
}

///|
/// The calls of `list_runs` after a step (design UI-4). When Home comes into
/// view or its timer fires, the page asks for the runs of each project, and
/// when the list gets a project while Home is in view, it asks for that one.
/// When Delivery opens, or opens another project, the page asks for the runs of
/// the open project, with no timer.
fn Model::sync_runs(
  self : Model,
  before~ : Model,
  msg : Msg,
) -> (Model, Array[Effect]) {
  let leave = self.strip != before.strip ||
    (self.strip is Home && self.home_view != before.home_view) ||
    self.open_id() != before.open_id() ||
    self.connection != before.connection
  let changed = match msg {
    ProjectsListed(_) =>
      before.projects
      .unwrap_or([])
      .iter()
      .any(previous => {
        self.find(previous.id).map(p => p.registration == previous.registration) !=
        Some(true)
      })
    WorkspacesChanged({ project, .. }) | WorkspacesListed(project, _) =>
      match (before.workspace_load(project), self.workspace_load(project)) {
        (Some(Ready(Populated(old))), Some(Ready(Populated(now)))) =>
          old.registration() != now.registration() ||
          old.length() != now.length() ||
          old
          .workspaces()
          .iter()
          .any(ws => {
            now
            .get(ws.id)
            .map(w => w.folder == ws.folder && w.position == ws.position) !=
            Some(true)
          })
        (Some(Ready(old)), Some(Ready(now))) => old != now
        _ => false
      }
    _ => false
  }
  let scope = if changed ||
    (leave && self.discovery == before.discovery && !(msg is RunShown(_, _))) ||
    msg is ReturnToTracked {
    None
  } else {
    self.discovery
  }
  let reset = changed ||
    scope != before.discovery ||
    (leave && self.connection != before.connection)
  let model = if reset {
    {
      ..self,
      discovery: scope,
      runs: [],
      run_queue: [],
      run_epoch: self.run_epoch + 1,
    }
  } else {
    self
  }
  if scope is Some(id) {
    if model.find(id) is None {
      return ({ ..model, discovery: None, runs: [], }, [])
    }
    if reset {
      return (
        model.with_runs_load(id, Waiting(None)),
        [Call(ReadRepositoryRuns(id))],
      )
    }
    return (model, [])
  }
  let model = if msg is ProjectsListed(_) {
    let listed = self.project_ids()
    {
      ..model,
      runs: ReadOnlyArray::from_array(
        model.runs.iter().filter(pair => listed.contains(pair.0)).collect(),
      ),
      work_loads: ReadOnlyArray::from_array(
        model.work_loads
        .iter()
        .filter(pair => listed.contains(pair.0))
        .collect(),
      ),
      work_epochs: ReadOnlyArray::from_array(
        model.work_epochs
        .iter()
        .filter(pair => listed.contains(pair.0))
        .collect(),
      ),
    }
  } else {
    model
  }
  guard model.connection is Connected && model.page_visibility is PageVisible else {
    (model, [])
  }
  let (model, home_effects) = if model.home_visible() {
    let refresh_all = !before.home_visible() || msg is HomeRefreshDue
    let (m1, run_fx) = if refresh_all {
      model.ask_runs(model.project_ids())
    } else {
      model.ask_runs(
        model
        .project_ids()
        .filter(id => {
          model.runs_load(id) is None || model.run_queue.contains(id)
        }),
      )
    }
    let (m2, work_fx) = m1.ask_home_work(m1.project_ids(), force=refresh_all)
    let (m3, rev_fx) = m2.ask_home_reviews(m2.project_ids(), force=refresh_all)
    (m3, [..run_fx, ..work_fx, ..rev_fx])
  } else if model.strip is People && model.setup.people is Responsibilities {
    model.ask_home_reviews(
      model.project_ids(),
      force=!(before.strip is People && before.setup.people is Responsibilities),
    )
  } else {
    (model, [])
  }
  let (model, delivery_effects) = match (model.strip, model.open_id()) {
    (Delivery, None) if !model.delivery_planning() => {
      let all = reset ||
        before.delivery_planning() ||
        !(before.strip is Delivery) ||
        before.open_id() is Some(_) ||
        before.page_visibility is PageHidden ||
        before.roadmap.project != model.roadmap.project
      model.ask_runs(
        model
        .project_ids()
        .filter(id => {
          (model.roadmap.project is None || model.roadmap.project == Some(id)) &&
          (all || model.runs_load(id) is None || model.run_queue.contains(id))
        }),
      )
    }
    (Delivery, Some(id)) if !model.delivery_planning() &&
      (
        reset ||
        before.page_visibility is PageHidden ||
        model.run_queue.contains(id) ||
        !(before.strip is Delivery) ||
        before.delivery_planning() ||
        before.open_id() != Some(id) ||
        !(before.connection is Connected)
      ) => model.ask_runs([id])
    _ => (model, [])
  }
  (model, [..home_effects, ..delivery_effects])
}

///|
/// The runs of the open project, or `None` before the first reply.
pub fn Model::open_runs(self : Model) -> RunsLoad? {
  self.open_id().bind(id => self.runs_load(id))
}

///|
/// The line of a workspace, or `None` for a workspace on no line.
fn workspace_line(workspace : @app.Workspace) -> @app.LineName? {
  match workspace.position {
    OnLine(line~, ..) | Unborn(line~) => Some(line)
    Unversioned | Detached(_) => None
  }
}

///|
/// The peer workspace of the open project on `branch`, or `None` when no
/// loaded workspace has that branch.
pub fn Model::workspace_of_branch(
  self : Model,
  branch : @app.LineName,
) -> @app.Workspace? {
  match self.open_workspaces() {
    Some(Ready(Populated(set))) =>
      set
      .workspaces()
      .iter()
      .find_first(workspace => workspace_line(workspace) == Some(branch))
    _ => None
  }
}

///|
/// The run that the list column of Delivery marks: the run that the user
/// selected, or else the run of the branch of the open workspace.
pub fn Model::marked_run(self : Model) -> RunKey? {
  match self.selected_run {
    Some(key) => Some(key)
    None => {
      let line = self.active_workspace_value().bind(workspace_line)
      guard line is Some(_) else { None }
      self
      .open_report()
      .bind(report => report.runs.iter().find_first(run => run.branch == line))
      .map(RunKey::of_run)
    }
  }
}

///|
/// The runs of the open project from the last reply, or `None` when the page
/// has no reply or the runs are unavailable.
pub fn Model::open_report(self : Model) -> @app.RunsReport? {
  match self.open_runs().bind(RunsLoad::reply) {
    Some({ runs: Available(report), .. }) => Some(report)
    _ => None
  }
}

///|
/// The run that the user selected in the list column of Delivery, when no
/// workspace of the open project has its branch, with its reply.
pub fn Model::selected_run_facts(self : Model) -> (@app.Run, RunsReply)? {
  guard self.selected_run is Some(key) else { None }
  let reply = self.open_runs().bind(RunsLoad::reply)
  guard reply is Some({ runs: Available(report), .. } as reply) else { None }
  report.runs.iter().find_first(run => key.is_of(run)).map(run => (run, reply))
}

///|
/// The model after the user selected the run `key` of the open project. When a
/// peer workspace has the branch of the run, the workspace opens and Delivery
/// stays. Otherwise the list marks the run, the main area shows its numbers, and
/// the open workspace does not change (spec "Delivery lists the runs").
fn Model::select_run(self : Model, key : RunKey) -> (Model, Array[Effect]) {
  let run = self
    .open_report()
    .bind(report => report.runs.iter().find_first(run => key.is_of(run)))
  guard run is Some(run) else { (self, []) }
  let workspace = run.branch.bind(branch => self.workspace_of_branch(branch))
  match (workspace, self.open_project()) {
    (Some(workspace), Some(project)) => {
      let cleared = { ..self, selected_run: None, }
      if self.active_workspace_id() == Some(workspace.id) {
        (cleared, [])
      } else {
        cleared.do_action(OpenWorkspace(project, workspace))
      }
    }
    _ => ({ ..self, selected_run: Some(key), }, [])
  }
}

///|
/// The model after the user selected `Show` for the run `key` of a project on
/// Home: Delivery opens on that project and selects the run.
fn Model::show_run(
  self : Model,
  id : @app.ProjectId,
  key : RunKey,
) -> (Model, Array[Effect]) {
  let (opened, effects) = if self.open_id() == Some(id) {
    self.do_action(SetPerspective(self.delivery_view.perspective()))
  } else {
    guard self.find(id) is Some(project) else { (self, []) }
    // The strip goes to Delivery first, so the project opens in Delivery.
    self
    .with_perspective(self.delivery_view.perspective())
    .do_action(OpenProject(project))
  }
  // The runs of the project are on Home, so the page has them already.
  let opened = match (opened.runs_load(id), self.runs_load(id)) {
    (None, Some(load)) => opened.with_runs_load(id, load)
    _ => opened
  }
  let (selected, more) = opened.select_run(key)
  let selected = if selected.selected_run is None &&
    selected.marked_run() != Some(key) {
    // The workspaces of the project are not loaded yet: mark the run.
    { ..selected, selected_run: Some(key), }
  } else {
    selected
  }
  (selected, [..effects, ..more])
}
