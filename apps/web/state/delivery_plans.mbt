///|
/// The filters on the attached work of a milestone.
#derive(Eq, Debug)
pub(all) enum AttachedFilter {
  WorkItems
  OpenItems
  Pulls
}

///|
pub extend AttachedFilter with Eq::{equal, not_equal}

///|
pub extend AttachedFilter with @debug.Debug::{to_repr}

///|
/// Delivery starts with plans. Build and Review open the execution perspectives.
#derive(Eq, Debug)
pub(all) enum DeliveryTab {
  RoadmapsTab
  MilestonesTab
  CampaignsTab
  BuildTab
  ReviewTab
}

///|
pub extend DeliveryTab with Eq::{equal, not_equal}

///|
pub extend DeliveryTab with @debug.Debug::{to_repr}

///|
/// The visible tabs in reading order (Campaigns gated by `hunt_campaigns`).
pub fn DeliveryTab::all() -> ReadOnlyArray[DeliveryTab] {
  [RoadmapsTab, MilestonesTab, BuildTab, ReviewTab, CampaignsTab]
}

///|
/// The label of a Delivery tab.
pub fn DeliveryTab::label(self : DeliveryTab) -> String {
  match self {
    RoadmapsTab => "Roadmaps"
    MilestonesTab => "Milestones"
    CampaignsTab => "Campaigns"
    BuildTab => "Build"
    ReviewTab => "Review"
  }
}

///|
/// Build and Review retain their existing focus targets.
pub fn DeliveryTab::id(self : DeliveryTab) -> String {
  match self {
    RoadmapsTab => "mc-delivery-roadmaps"
    MilestonesTab => "mc-delivery-milestones"
    CampaignsTab => "mc-delivery-campaigns"
    BuildTab => Perspective::Build.tab_id()
    ReviewTab => Perspective::Review.tab_id()
  }
}

///|
/// Keyboard movement stays in the four tabs and wraps at each end.
pub fn DeliveryTab::move_tab(self : DeliveryTab, key : String) -> DeliveryTab? {
  let tabs = DeliveryTab::all()
  guard tabs.search(self) is Some(index) else { return None }
  let n = tabs.length()
  match key {
    "ArrowRight" => Some(tabs[(index + 1) % n])
    "ArrowLeft" => Some(tabs[(index + n - 1) % n])
    "Home" => Some(tabs[0])
    "End" => Some(tabs[n - 1])
    _ => None
  }
}

///|
/// The selected milestone has its own focus target under the Delivery heading.
pub let delivery_milestone_title_id : String = "mc-delivery-milestone-title"

///|
/// One document can have the same path in two workspaces or appear on two roadmaps.
pub fn delivery_milestone_row_id(
  workspace : @app.WorkspaceRef,
  roadmap : String,
  document : String,
) -> String {
  "mc-rm-\{workspace.project}-\{workspace.workspace}-\{roadmap.length()}-\{roadmap}-\{document}"
}

///|
/// Location of a planning view in the navigation history.
#derive(Eq, Debug)
pub struct PlanningLocation {
  project : @app.ProjectId?
  workspace : @app.WorkspaceRef?
  roadmap : String?
  milestone : String?
  milestones_tab : Bool
}

///|
pub extend PlanningLocation with Eq::{equal, not_equal}

///|
pub extend PlanningLocation with @debug.Debug::{to_repr}

///|
/// Whether the main area shows planning across the selected projects.
pub fn Model::delivery_planning(self : Model) -> Bool {
  self.strip is Delivery && self.roadmap.planning
}

///|
/// The active tab of Delivery.
pub fn Model::delivery_tab(self : Model) -> DeliveryTab {
  if self.delivery_planning() {
    if self.campaigns.active_tab && self.campaigns.flag_enabled {
      CampaignsTab
    } else if self.roadmap.milestones_tab {
      MilestonesTab
    } else {
      RoadmapsTab
    }
  } else if self.delivery_view is DeliveryReview {
    ReviewTab
  } else {
    BuildTab
  }
}

///|
fn Model::planning_location(self : Model) -> PlanningLocation? {
  guard self.delivery_planning() else { return None }
  let state = self.roadmap
  Some({
    project: state.project,
    workspace: state.selected_workspace,
    roadmap: state.roadmap,
    milestone: state.milestone,
    milestones_tab: state.milestones_tab,
  })
}

///|
fn RoadmapState::restore_location(
  self : RoadmapState,
  location : PlanningLocation?,
) -> RoadmapState {
  match location {
    None => { ..self, planning: false, }
    Some(loc) =>
      {
        ..self,
        planning: true,
        milestones_tab: loc.milestones_tab,
        selected_workspace: loc.workspace,
        project: loc.project,
        roadmap: loc.roadmap,
        milestone: loc.milestone,
      }
  }
}

///|
fn Model::show_delivery_plans(
  self : Model,
  milestones_tab : Bool,
) -> (Model, Array[Effect]) {
  let next = {
    ..self,
    strip: Delivery,
    roadmap: {
      ..self.roadmap,
      planning: true,
      milestones_tab,
      project: if self.strip is Delivery {
        self.roadmap.project
      } else {
        None
      },
    },
    settings: Closed,
    main_surface: PerspectiveSurface,
    sidebar_hover: None,
    live_inspector: LiveInspectorClosed,
  }
  ({ ..next, history: self.history.push(next.nav_target()), }, [])
}

///|
fn Model::select_delivery_tab(
  self : Model,
  tab : DeliveryTab,
) -> (Model, Array[Effect]) {
  let (next, effects) = match tab {
    RoadmapsTab | MilestonesTab => {
      let (moved, fx) = self.show_delivery_plans(tab is MilestonesTab)
      ({ ..moved, campaigns: { ..moved.campaigns, active_tab: false, }, }, fx)
    }
    CampaignsTab => {
      let (moved, fx) = self.show_delivery_plans(false)
      let should_load = moved.campaigns.summaries.is_empty() &&
        !moved.campaigns.loading
      let load_fx : Array[Effect] = if should_load {
        [CampaignsCall(FetchCampaigns)]
      } else {
        []
      }
      (
        {
          ..moved,
          campaigns: {
            ..moved.campaigns,
            active_tab: true,
            loading: moved.campaigns.loading || should_load,
          },
        },
        [..fx, ..load_fx],
      )
    }
    BuildTab | ReviewTab => {
      let (moved, fx) = self.do_action(
        SetPerspective(if tab is BuildTab { Build } else { Review }),
      )
      let cleared = {
        ..moved,
        campaigns: { ..moved.campaigns, active_tab: false, },
      }
      if self.delivery_planning() &&
        self.roadmap.project is Some(project) &&
        self.open_id() != Some(project) &&
        self.find(project) is Some(p) {
        let (opened, calls) = cleared.do_action(OpenProject(p))
        (
          { ..opened, history: self.history.push(opened.nav_target()), },
          [..fx, ..calls],
        )
      } else {
        (cleared, fx)
      }
    }
  }
  (next, [..effects, FocusElementId(tab.id())])
}

///|
fn Model::choose_delivery_project(
  self : Model,
  project : @app.ProjectId?,
) -> (Model, Array[Effect]) {
  if project is Some(id) &&
    !self.activity_projects().iter().any(p => p.id == id) {
    return (self, [])
  }
  let state = self.roadmap
  let next = if project is Some(id) &&
    state.selected_workspace.map(w => w.project) != Some(id) {
    {
      ..state,
      project,
      selected_workspace: None,
      roadmap: None,
      milestone: None,
      work_filter: WorkItems,
    }
  } else {
    { ..state, project, }
  }
  let moved = { ..self, roadmap: next, }
  ({ ..moved, history: self.history.replace_current(moved.nav_target()), }, [])
}

///|
fn Model::delivery_projects(self : Model) -> ReadOnlyArray[@app.Project] {
  let projects = self.activity_projects()
  match self.roadmap.project {
    Some(id) => projects.filter(p => p.id == id)
    None => projects
  }
}

///|
/// Use the open checkout of the active project. Else use the project's default.
fn Model::delivery_workspace(
  self : Model,
  project : @app.ProjectId,
) -> @app.WorkspaceRef? {
  guard self.workspace_load(project) is Some(Ready(Populated(set))) else {
    return None
  }
  let ws = if self.open_id() == Some(project) {
    self.active_workspace_value().unwrap_or(set.default_workspace())
  } else {
    set.default_workspace()
  }
  guard ws.folder is Present else { return None }
  Some({ project, workspace: ws.id, })
}

///|
/// The reports of the selected scope, in project order. A missing project does
/// not block another one. A stale reply cannot introduce a different workspace.
pub fn Model::delivery_reports(
  self : Model,
) -> ReadOnlyArray[@app.PlanningReport] {
  let reports = []
  for p in self.delivery_projects() {
    if self.delivery_workspace(p.id) is Some(ws) &&
      self.roadmap.load_of(ws.workspace, self.roadmap.scope)
      is Ready(Available(report)) &&
      report.workspace == ws &&
      report.scope == self.roadmap.scope {
      reports.push(report)
    }
  }
  ReadOnlyArray::from_array(reports)
}

///|
/// Names each missing source, even when another project already has a report.
pub fn Model::delivery_problems(self : Model) -> ReadOnlyArray[String] {
  let problems = []
  for p in self.delivery_projects() {
    let issue : String? = match self.workspace_load(p.id) {
      None | Some(Loading) => None
      Some(Failed(_) | Ready(Unavailable(..))) =>
        Some("Cannot read the workspaces. Check the project and refresh.")
      Some(Ready(Empty)) => Some("No workspace is attached.")
      Some(Ready(Populated(_))) =>
        match self.delivery_workspace(p.id) {
          None => Some("The workspace folder is missing.")
          Some(ws) =>
            match self.roadmap.load_of(ws.workspace, self.roadmap.scope) {
              Failed(_) => Some("Cannot read the plan. Refresh to try again.")
              Ready(Unavailable(reason)) => Some(reason)
              Ready(Available(report)) if report.workspace != ws ||
                report.scope != self.roadmap.scope =>
                Some(
                  "The plan belongs to a different workspace or scope. Refresh to try again.",
                )
              _ => None
            }
        }
    }
    if issue is Some(reason) {
      problems.push("\{p.title}: \{reason}")
    }
  }
  ReadOnlyArray::from_array(problems)
}

///|
/// Whether any visible project still waits for its workspace or plan.
pub fn Model::delivery_loading(self : Model) -> Bool {
  self.projects is None ||
  self
  .delivery_projects()
  .iter()
  .any(p => {
    match self.delivery_workspace(p.id) {
      Some(ws) =>
        self.roadmap.load_of(ws.workspace, self.roadmap.scope)
        is (Idle | Loading)
      None => self.workspace_load(p.id) is (None | Some(Loading))
    }
  })
}

///|
fn Model::read_delivery(
  self : Model,
  force~ : Bool,
  which~ : @app.CounterpartRefresh = Old,
) -> (Model, Array[Effect]) {
  guard self.delivery_planning() &&
    self.connection is Connected &&
    self.page_visibility is PageVisible &&
    self.settings is Closed else {
    return (self, [])
  }
  let mut next = self
  let effects = []
  for p in self.delivery_projects() {
    let (loaded, calls) = match self.delivery_workspace(p.id) {
      Some(ws) =>
        if force ||
          self.roadmap.load_of(ws.workspace, self.roadmap.scope) is Idle {
          next.ensure_planning(p.id, ws.workspace, force~, refresh=Some(which))
        } else {
          (next, [])
        }
      None if force || self.workspace_load(p.id) is None =>
        next.ensure_workspaces(p.id, force~)
      None => (next, [])
    }
    next = loaded
    effects.append(calls)
  }
  (next, effects)
}

///|
fn Model::refresh_delivery(self : Model) -> (Model, Array[Effect]) {
  if self.delivery_planning() {
    self.read_delivery(force=true)
  } else {
    self.refresh_planning()
  }
}

///|
fn Model::sync_delivery_plans(
  self : Model,
  before : Model,
  msg : Msg,
) -> (Model, Array[Effect]) {
  let self = if self.roadmap.mapping is Some(draft) &&
    !(draft.phase is (Saving(_) | Creating(_, _, Some(_)))) &&
    (
      self.active_workspace_ref() != Some(draft.workspace) ||
      self.roadmap.selected_workspace != Some(draft.workspace) ||
      self.roadmap.milestone != Some(draft.document)
    ) {
    { ..self, roadmap: { ..self.roadmap, mapping: None, }, }
  } else {
    self
  }
  guard self.delivery_planning() else { return (self, []) }
  let next = if self.roadmap.project is Some(id) &&
    self.projects is Some(_) &&
    !self.activity_projects().iter().any(p => p.id == id) {
    self.choose_delivery_project(None).0
  } else {
    self
  }
  let revisit = !before.delivery_planning() ||
    msg is (PageVisibilityChanged(PageVisible) | ConnectionChanged(Connected)) ||
    next.roadmap.project != before.roadmap.project
  if revisit ||
    msg is (WorkspacesListed(_, _) | WorkspacesChanged(_) | ProjectsListed(_)) ||
    next.open_place != before.open_place ||
    next.settings != before.settings ||
    next.roadmap.scope != before.roadmap.scope {
    next.read_delivery(force=revisit)
  } else {
    (next, [])
  }
}

///|
fn Model::show_delivery_milestone(
  self : Model,
  workspace : @app.WorkspaceRef,
  document : String,
  roadmap~ : String?,
) -> (Model, Array[Effect]) {
  guard self
    .delivery_reports()
    .iter()
    .any(report => {
      report.workspace == workspace &&
      report.milestones.iter().any(m => m.document.name == document)
    }) else {
    return (self, [])
  }
  let (moved, effects) = self.show_workspace(
    workspace.project,
    workspace.workspace,
    record=true,
  )
  let next = {
    ..moved,
    roadmap: {
      ..moved.roadmap,
      milestones_tab: true,
      selected_workspace: Some(workspace),
      milestone: Some(document),
      roadmap,
      work_filter: WorkItems,
    },
  }
  let history = if moved.open_place != self.open_place {
    moved.history.replace_current(next.nav_target())
  } else {
    moved.history.push(next.nav_target())
  }
  (
    { ..next, history, },
    [..effects, FocusElementId(delivery_milestone_title_id)],
  )
}

///|
fn Model::show_delivery_document(
  self : Model,
  workspace : @app.WorkspaceRef,
  document : @app.PlanningDocument,
) -> (Model, Array[Effect]) {
  guard self
    .delivery_reports()
    .iter()
    .any(report => report.workspace == workspace) else {
    return (self, [])
  }
  let (moved, effects) = self.show_workspace(
    workspace.project,
    workspace.workspace,
    record=true,
  )
  let (next, calls) = step_alone(
    moved,
    ProductsOpenLinkedDocument(
      Some(document.bundle_label),
      document.document_path,
    ),
  )
  (next, [..effects, ..calls])
}
