// The Today view of Home (spec `app/home`): the facts that the view shows,
// derived from the last reply of `list_runs` for each project. The view only
// draws them.

///|
/// A tab in Home.
#derive(Eq, Debug)
pub(all) enum HomeView {
  /// The work that needs the person, and the health of the runs in flight.
  Today
  /// Routed review requests and `Informed` notices across workflows.
  MyReviews
  /// The checklist and its repository and account editors.
  Setup
}

///|
pub extend HomeView with Eq::{equal, not_equal}

///|
pub extend HomeView with @debug.Debug::{to_repr}

///|
/// The views of Home in tab order.
pub fn HomeView::all() -> ReadOnlyArray[HomeView] {
  [Today, MyReviews, Setup]
}

///|
/// The name of the view.
pub fn HomeView::label(self : HomeView) -> String {
  match self {
    Today => "Today"
    MyReviews => "My reviews"
    Setup => "Setup"
  }
}

///|
/// Stable DOM/URL key for a Home view.
pub fn HomeView::key(self : HomeView) -> String {
  match self {
    Today => "today"
    MyReviews => "my-reviews"
    Setup => "setup"
  }
}

///|
/// Whether the view is selectable.
pub fn HomeView::is_ready(self : HomeView) -> Bool {
  match self {
    Today | MyReviews | Setup => true
  }
}

///|
/// Selectable role perspectives on `Home / Today` (design UI-1).
/// Switching perspective changes the header question and emphasis order while
/// preserving selected work focus, linked resources, and actor permissions.
#derive(Eq, Debug)
pub(all) enum HomePersona {
  ProductOwner
  ProductDirector
  TeamLead
  EngineeringDirector
  Architect
  EngineeringLead
  Engineer
}

///|
pub extend HomePersona with Eq::{equal, not_equal}

///|
pub extend HomePersona with @debug.Debug::{to_repr}

///|
/// All selectable Today personas in display order.
pub fn HomePersona::all() -> ReadOnlyArray[HomePersona] {
  [
    ProductOwner,
    EngineeringDirector,
    ProductDirector,
    Architect,
    EngineeringLead,
    TeamLead,
    Engineer,
  ]
}

///|
/// Stable URL/DOM key for a Today perspective.
pub fn HomePersona::key(self : HomePersona) -> String {
  match self {
    ProductOwner => "product-owner"
    ProductDirector => "product-director"
    TeamLead => "team-lead"
    EngineeringDirector => "engineering-director"
    Architect => "architect"
    EngineeringLead => "engineering-lead"
    Engineer => "engineer"
  }
}

///|
/// Human-readable label for a Today perspective.
pub fn HomePersona::label(self : HomePersona) -> String {
  match self {
    ProductOwner => "Product owner"
    ProductDirector => @app.LeadershipRole::DirectorOfProduct.label()
    TeamLead => @app.LeadershipRole::TeamLead.label()
    EngineeringDirector => @app.LeadershipRole::DirectorOfEngineering.label()
    Architect => "Architect"
    EngineeringLead => @app.LeadershipRole::EngineeringLead.label()
    Engineer => "Engineer"
  }
}

///|
/// Starting question displayed in the Today header for each perspective.
pub fn HomePersona::question(self : HomePersona) -> String {
  match self {
    ProductOwner => "Are we building the right things?"
    ProductDirector => "Which product priorities are at risk?"
    TeamLead => "Where does the team need help or coordination?"
    EngineeringDirector => "Where are the delivery risks and policy gaps?"
    Architect => "Are our implementations consistent with our architecture?"
    EngineeringLead => "What is blocked or waiting on review right now?"
    Engineer => "What should I work on, and what can I reuse?"
  }
}

///|
/// Per-project loading state for `list_workspace_work` guarded by a per-project
/// sequence number (`Model.work_epochs`).
#derive(Eq, Debug)
pub(all) enum WorkLoad {
  WorkWaiting(Int32, @app.WorkspaceWorkReport?)
  WorkReady(Int32, @app.WorkspaceWorkReport)
  WorkFailed(Int32, String, @app.WorkspaceWorkReport?)
}

///|
pub extend WorkLoad with Eq::{equal, not_equal}

///|
pub extend WorkLoad with @debug.Debug::{to_repr}

///|
/// Last received work report, if any (stays visible during refreshes and
/// transport failures so configured-source mode is preserved).
pub fn WorkLoad::report(self : WorkLoad) -> @app.WorkspaceWorkReport? {
  match self {
    WorkWaiting(_, last) => last
    WorkReady(_, report) => Some(report)
    WorkFailed(_, _, last) => last
  }
}

///|
/// Whether a `list_workspace_work` request is currently in flight.
pub fn WorkLoad::is_waiting(self : WorkLoad) -> Bool {
  self is WorkWaiting(_, _)
}

///|
/// A resource retains its original workspace when reports are merged.
#derive(Eq, Debug)
pub struct WorkResource {
  origin : @app.WorkspaceRef
  kind : WorkResourceKind
  path : String
}

///|
pub extend WorkResource with Eq::{equal, not_equal}

///|
pub extend WorkResource with @debug.Debug::{to_repr}

///|
/// The order in which Today shows linked resources.
#derive(Eq, Debug)
pub(all) enum WorkResourceKind {
  Product
  Capability
  Component
  Document
}

///|
pub extend WorkResourceKind with Eq::{equal, not_equal}

///|
pub extend WorkResourceKind with @debug.Debug::{to_repr}

///|
fn work_resources(
  origin : @app.WorkspaceRef,
  item : @app.WorkItem,
) -> ReadOnlyArray[WorkResource] {
  let result : Array[WorkResource] = []
  if item.product_path is Some(path) {
    result.push({ origin, kind: Product, path, })
  }
  if item.capability_path is Some(path) {
    result.push({ origin, kind: Capability, path, })
  }
  if item.component_path is Some(path) {
    result.push({ origin, kind: Component, path, })
  }
  for path in item.linked_documents {
    result.push({ origin, kind: Document, path, })
  }
  ReadOnlyArray::from_array(result)
}

///|
/// Resolve the title only in the catalog that owns the link.
pub fn WorkResource::title(self : WorkResource, model : Model) -> String {
  if model.products_load(self.origin.workspace) is Ready(Available(report)) {
    match self.kind {
      Product =>
        for product in report.products {
          if matches_catalog_path(self.path, product.document_path) {
            return product.title
          }
        }
      Capability =>
        for cap in report.capabilities {
          if matches_catalog_path(self.path, cap.document_path) {
            return cap.title
          }
        }
      Component => {
        for comp in report.standalone_components {
          if matches_catalog_path(self.path, comp.document_path) {
            return comp.title
          }
        }
        for product in report.products {
          for comp in product.components {
            if matches_catalog_path(self.path, comp.document_path) {
              return comp.title
            }
          }
        }
      }
      Document => ()
    }
  }
  let parts = self.path.split("/").map(p => p.to_owned()).to_array()
  let file = parts.last().unwrap_or(self.path)
  let stem = file.strip_suffix(".md").map(s => s.to_owned()).unwrap_or(file)
  let label = if parts.length() > 1 &&
    ["index", "product", "component", "capability"].contains(stem) {
    parts[parts.length() - 2]
  } else {
    stem
  }
  if label.is_empty() {
    self.path
  } else {
    label
    .split("-")
    .map(word => {
      match word.to_owned() {
        "api" | "prd" | "adr" => word.to_owned().to_upper()
        name if !name.is_empty() && name[0] >= 'a' && name[0] <= 'z' =>
          name[0:1].to_owned().to_upper() + name[1:].to_owned()
        name => name
      }
    })
    .collect()
    .join(" ")
  }
}

///|
/// One connected personal work item projected onto Today with its originating
/// project and workspace.
#derive(Eq, Debug)
pub struct HomeWorkItem {
  project : @app.Project
  issue : SavedIssue?
  workspace : @app.WorkspaceId
  item : @app.WorkItem
  resources : ReadOnlyArray[WorkResource]
}

///|
pub extend HomeWorkItem with Eq::{equal, not_equal}

///|
pub extend HomeWorkItem with @debug.Debug::{to_repr}

///|
/// The DOM ID of the title of the Today view.
pub let today_title_id : String = "mc-today-title"

///|
/// The difference between the local time of the browser and UTC, in minutes,
/// such as `120` for UTC+2. The page reads it one time, when it starts.
#derive(Eq, Debug)
pub struct UtcOffset {
  minutes : Int32
}

///|
pub extend UtcOffset with Eq::{equal, not_equal}

///|
pub extend UtcOffset with @debug.Debug::{to_repr}

///|
/// Raised when a number of minutes is not the offset of a time zone.
#derive(Eq, Debug)
pub(all) suberror UtcOffsetError {
  /// The number is out of -14 h to +14 h.
  OffsetOutOfRange(Int32)
}

///|
/// Makes an offset of -840 to 840 minutes (-14 h to +14 h).
pub fn UtcOffset::UtcOffset(minutes : Int32) -> UtcOffset raise UtcOffsetError {
  guard minutes >= -840 && minutes <= 840 else {
    raise OffsetOutOfRange(minutes)
  }
  { minutes, }
}

///|
/// The offset of UTC itself.
pub fn UtcOffset::utc() -> UtcOffset {
  { minutes: 0, }
}

///|
/// The time of day of `at` in the local time, such as `09:05`.
pub fn clock_text(at : @app.UnixMillis, offset : UtcOffset) -> String {
  let day = 24L * 60L
  let minutes = at.to_int64() / 60_000L + offset.minutes.to_int64()
  let of_day = (minutes % day + day) % day
  let hours = (of_day / 60L).to_int()
  let mins = (of_day % 60L).to_int()
  "\{hours.to_string().pad_start(2, '0')}:\{mins.to_string().pad_start(2, '0')}"
}

///|
/// The time from `since` to `until` in whole minutes, hours or days, such as
/// `6m`, `3h` or `1d`. A time after `until` is `0m`. The CLI shows the same text
/// (`run list`).
pub fn age_text(since : @app.UnixMillis, until : @app.UnixMillis) -> String {
  let elapsed = until.to_int64() - since.to_int64()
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
/// The kind of a run as people read it, such as `Campaign`.
pub fn run_kind_label(kind : @app.RunKind) -> String {
  match kind {
    Spike => "Spike"
    Campaign => "Campaign"
    Change => "Change"
    Branch => "Branch"
  }
}

///|
/// The ticked tasks and all tasks of the changes of a run, or `None` for a run
/// that names no change.
pub fn run_tasks(run : @app.Run) -> (Int32, Int32)? {
  guard !run.changes.is_empty() else { None }
  let ticked = run.changes.iter().fold(init=0, (sum, t) => sum + t.ticked)
  let total = run.changes.iter().fold(init=0, (sum, t) => sum + t.total)
  Some((ticked, total))
}

///|
/// The part of the budget of a run that it used after its last delivery commit,
/// from 0 to 1: the larger of its requirement lines and its commits against the
/// limits of `Off plan`. A run with no branch uses none of it.
pub fn run_budget_used(run : @app.Run) -> Double {
  guard run.size is Some(size) else { 0.0 }
  let lines = size.requirement_lines_after_delivery.to_double() /
    @app.off_plan_requirement_lines.to_double()
  let commits = size.commits_after_delivery.to_double() /
    @app.off_plan_commits.to_double()
  let used = if lines > commits { lines } else { commits }
  if used > 1.0 {
    1.0
  } else {
    used
  }
}

///|
/// The run is above its budget: it has more requirement lines or commits after
/// its last delivery commit than the limits of `Off plan`.
pub fn run_over_budget(run : @app.Run) -> Bool {
  guard run.size is Some(size) else { false }
  size.requirement_lines_after_delivery > @app.off_plan_requirement_lines ||
  size.commits_after_delivery > @app.off_plan_commits
}

///|
/// A count and its noun, such as `1 line` or `2,400 lines`.
pub fn count_text(count : Int32, noun : String) -> String {
  if count == 1 {
    "1 \{noun}"
  } else {
    "\{grouped(count)} \{noun}s"
  }
}

///|
/// A number with a comma between each group of three digits, such as `2,400`.
pub fn grouped(count : Int32) -> String {
  let digits = count.abs().to_string()
  let out = StringBuilder()
  if count < 0 {
    out.write_char('-')
  }
  let n = digits.length()
  for i, ch in digits {
    if i > 0 && (n - i) % 3 == 0 {
      out.write_char(',')
    }
    out.write_char(ch)
  }
  out.to_string()
}

///|
/// A run of a project on Home, with the time of the reply that gave it.
#derive(Eq, Debug)
pub struct HomeRun {
  verdict : @app.TriggerActivity?
  project : @app.Project
  run : @app.Run
  /// The time of the reply. The idle time of the run is counted to it.
  at : @app.UnixMillis
}

///|
pub extend HomeRun with Eq::{equal, not_equal}

///|
pub extend HomeRun with @debug.Debug::{to_repr}

///|
/// An item of the panel `Action items`: a thing that needs the person.
#derive(Eq, Debug)
pub(all) enum ActionItem {
  /// A connected personal work item from `[work]` (GitHub assignments or Jira fixture).
  ConnectedWork(HomeWorkItem)
  /// An open pull request that is not a draft (retained only when zero personal
  /// work sources are configured). Its control opens it on its host.
  ReviewPullRequest(@app.Project, @app.PullRequest)
  /// A run whose tasks are all ticked, and whose change is not archived.
  ArchiveRun(@app.Project, @app.Run)
  /// A run with more requirements or commits after delivery than its budget.
  ReplanRun(@app.Project, @app.Run)
  TriggerDecision(@app.Project, @app.Run, @app.TriggerEntry)
  /// Private ledger records of a project are damaged and need a decision.
  RepairLedger(@app.Project, @app.WireLedgerCheck)
}

///|
pub extend ActionItem with Eq::{equal, not_equal}

///|
pub extend ActionItem with @debug.Debug::{to_repr}

///|
/// Identity follows the same rule as work deduplication. A fresher report
/// can change the workspace that supplies the title.
#derive(Eq, Debug)
pub(all) enum TodayKey {
  Issue(@app.WorkspaceRef, String)
  Work(@app.WorkSourceKind, String)
  Pull(@app.ProjectId, @app.PullRequestNumber)
  Run(@app.ProjectId, RunKey)
  Decision(@app.ProjectId, @app.LiveRunId, @app.ActionItemId)
  LedgerRepair(@app.ProjectId)
}

///|
pub extend TodayKey with Eq::{equal, not_equal}

///|
pub extend TodayKey with @debug.Debug::{to_repr}

///|
/// Identify the action across refreshes and changes of perspective.
pub fn ActionItem::key(self : ActionItem) -> TodayKey {
  match self {
    ConnectedWork({ issue: Some(issue), .. }) => issue.key()
    ConnectedWork(hw) if hw.item.kind is Issue &&
      hw.item.source_kind is GitHub &&
      hw.item.github_node is Some(node) =>
      Issue({ project: hw.project.id, workspace: hw.workspace, }, node)
    ConnectedWork(hw) => Work(hw.item.source_kind, hw.item.external_id)
    ReviewPullRequest(project, pr) => Pull(project.id, pr.number)
    TriggerDecision(project, run, row) =>
      match pending_request(row) {
        Some(request) => Decision(project.id, row.run, request)
        None => Run(project.id, RunKey::of_run(run))
      }
    ArchiveRun(project, run) | ReplanRun(project, run) =>
      Run(project.id, RunKey::of_run(run))
    RepairLedger(project, _) => LedgerRepair(project.id)
  }
}

///|
/// An event of the panel `Recent`.
#derive(Eq, Debug)
pub(all) enum RecentEvent {
  /// A pull request that merged in the 24 hours before the reply.
  Merged(@app.Project, @app.Merge)
  /// The last commit of a run.
  Committed(@app.Project, @app.Run)
}

///|
pub extend RecentEvent with Eq::{equal, not_equal}

///|
pub extend RecentEvent with @debug.Debug::{to_repr}

///|
/// The time of the event.
pub fn RecentEvent::at(self : RecentEvent) -> @app.UnixMillis {
  match self {
    Merged(_, merge) => merge.merged_at
    Committed(_, run) => run.last_commit_at
  }
}

///|
/// The number of events in the panel `Recent`.
pub let recent_limit : Int32 = 10

///|
/// The base of a project and the time of its last update, from one reply.
#derive(Eq, Debug)
pub struct BaseAge {
  project : @app.Project
  base : @app.LineName
  updated_at : @app.UnixMillis
  source : @app.BaseTimeSource
  /// The time of the reply. The age of the base is counted to it.
  at : @app.UnixMillis
}

///|
pub extend BaseAge with Eq::{equal, not_equal}

///|
pub extend BaseAge with @debug.Debug::{to_repr}

///|
/// The facts of the Today view (spec `app/home`).
#derive(Eq, Debug)
pub struct TodayFacts {
  /// Active Today role perspective.
  persona : HomePersona
  /// The active runs of each available project in the order of
  /// `Run::compare`.
  runs : ReadOnlyArray[HomeRun]
  /// The parked runs of each available project in the order of
  /// `ParkedRun::compare`. No number counts them (spec "Four numbers").
  parked : ReadOnlyArray[HomeParkedRun]
  action_items : ReadOnlyArray[ActionItem]
  following : ReadOnlyArray[SavedIssue]
  selected_follow : SavedIssue?
  /// Whether at least one project configures a personal work source in `[work]`.
  work_configured : Bool
  /// Deduplicated connected personal work items across loaded projects.
  work_items : ReadOnlyArray[HomeWorkItem]
  /// The selected action, or the first action when the selection is unavailable.
  selected_action : ActionItem?
  /// Unavailable configured work sources `(project, source_label, reason)`.
  work_outages : ReadOnlyArray[(@app.Project, String, String)]
  /// Read-only actor notices `(project, reason)` when no verified actor exists.
  work_read_only_notices : ReadOnlyArray[(@app.Project, String)]
  /// Resolved actor summaries per configured project (invariant across personas).
  work_actors : ReadOnlyArray[(@app.Project, @app.WorkActorSummary)]
  /// The newest events first, at most `recent_limit`.
  recent : ReadOnlyArray[RecentEvent]
  /// The active runs that have a branch.
  runs_in_flight : Int32
  /// The active runs with the health `Off plan`.
  off_plan : Int32
  /// The open pull requests of each project, or `None` when the state of the
  /// pull requests of a project is `Unknown`.
  open_pull_requests : Int32?
  /// Each project whose runs are unavailable, with the reason.
  unavailable : ReadOnlyArray[(@app.Project, String)]
  /// Each project whose pull requests are unknown, with the reason.
  unknown_pull_requests : ReadOnlyArray[(@app.Project, String)]
  /// The base of each available project.
  bases : ReadOnlyArray[BaseAge]
  /// The time of the newest reply, or `None` before the first reply.
  replied_at : @app.UnixMillis?
  /// A project of the list has no reply yet.
  waiting : Bool
  /// The list has more than one project, so each run names its project.
  names_projects : Bool
}

///|
pub extend TodayFacts with Eq::{equal, not_equal}

///|
pub extend TodayFacts with @debug.Debug::{to_repr}

///|
/// Per-project `list_workspace_work` sequence number (`0` before first request).
pub fn Model::work_epoch(self : Model, id : @app.ProjectId) -> Int32 {
  self.work_epochs
  .iter()
  .find_first(pair => pair.0 == id)
  .map(pair => pair.1)
  .unwrap_or(0)
}

///|
/// Current `list_workspace_work` loading state for one project.
pub fn Model::work_load(self : Model, id : @app.ProjectId) -> WorkLoad? {
  self.work_loads.iter().find_first(pair => pair.0 == id).map(pair => pair.1)
}

///|
fn Model::with_work_epoch(
  self : Model,
  id : @app.ProjectId,
  seq : Int32,
) -> Model {
  let next = self.work_epochs.iter().filter(pair => pair.0 != id).collect()
  next.push((id, seq))
  { ..self, work_epochs: ReadOnlyArray::from_array(next), }
}

///|
fn Model::with_work_load(
  self : Model,
  id : @app.ProjectId,
  load : WorkLoad,
) -> Model {
  let next = self.work_loads.iter().filter(pair => pair.0 != id).collect()
  next.push((id, load))
  { ..self, work_loads: ReadOnlyArray::from_array(next), }
}

///|
/// Picks the single workspace to query for `list_workspace_work` on `project_id`
/// (active workspace if open for that project, otherwise the project's default
/// workspace). Returns `None` if workspaces are not yet loaded or empty.
fn Model::home_work_workspace_ref(
  self : Model,
  project_id : @app.ProjectId,
) -> @app.WorkspaceRef? {
  guard self.workspace_load(project_id) is Some(Ready(Populated(set))) else {
    return None
  }
  let chosen = if self.open_id() == Some(project_id) {
    match self.active_workspace_id() {
      Some(ws_id) if set.get(ws_id) is Some(_) => ws_id
      _ => set.default_id()
    }
  } else {
    set.default_id()
  }
  Some({ project: project_id, workspace: chosen, })
}

///|
/// Issues per-project `list_workspace_work` calls (at most one per project with
/// a loaded workspace; never re-sending while `WorkWaiting`, and keeping
/// `WorkFailed` intact until an explicit or scheduled `force=true` refresh).
/// When a project has not yet loaded its workspace list on Home and is known
/// to have registered workspaces, requests `ReadWorkspaces` once so Home
/// discovers its default workspace automatically.
fn Model::ask_home_work(
  self : Model,
  ids : Array[@app.ProjectId],
  force~ : Bool = false,
) -> (Model, Array[Effect]) {
  guard self.connection is Connected && self.home_visible() else { (self, []) }
  let mut next = self
  let effects : Array[Effect] = []
  for pid in ids {
    if next.find(pid) is Some({ registration: Some({ count: 0, .. }), .. }) {
      continue
    }
    match next.home_work_workspace_ref(pid) {
      Some(ws_ref) => {
        let current = next.work_load(pid)
        if current is Some(WorkWaiting(_, _)) {
          continue
        }
        if !force &&
          (
            current is Some(WorkReady(_, _)) ||
            current is Some(WorkFailed(_, _, _))
          ) {
          continue
        }
        let seq = next.work_epoch(pid) + 1
        let prev_report = current.bind(WorkLoad::report)
        next = next
          .with_work_epoch(pid, seq)
          .with_work_load(pid, WorkWaiting(seq, prev_report))
        effects.push(Call(ReadWorkspaceWork(ws_ref, seq)))
        if next.workspace_load(pid) is Some(Ready(Populated(set))) {
          for workspace in set.workspaces() {
            let (asked, more) = next.list_issues({
              project: pid,
              workspace: workspace.id,
            })
            next = asked
            effects.push(more)
          }
        }
      }
      None =>
        if next.workspace_load(pid) is None &&
          next.find(pid) is Some({ registration: Some({ count, .. }), .. }) &&
          count > 0 {
          next = next.with_workspace_load(pid, Loading)
          effects.push(Call(ReadWorkspaces(pid)))
        }
    }
  }
  (next, effects)
}

///|
fn merge_home_work_item(
  existing : HomeWorkItem,
  incoming : HomeWorkItem,
) -> HomeWorkItem {
  let a = existing.item
  let b = incoming.item
  let b_fresher = match (a.updated_at, b.updated_at) {
    (Some(ts_a), Some(ts_b)) => ts_b.lexical_compare(ts_a) > 0
    (None, Some(_)) => true
    _ => false
  }
  let primary_entry = if b_fresher { incoming } else { existing }
  let primary = primary_entry.item
  let secondary = if b_fresher { a } else { b }
  let links : Array[@app.WorkItemSourceLink] = []
  for l in primary.linked_sources {
    if !links.contains(l) {
      links.push(l)
    }
  }
  for l in secondary.linked_sources {
    if !links.contains(l) {
      links.push(l)
    }
  }
  links.sort_by(@app.WorkItemSourceLink::compare)
  let docs : Array[String] = []
  for d in primary.linked_documents {
    if !docs.contains(d) {
      docs.push(d)
    }
  }
  for d in secondary.linked_documents {
    if !docs.contains(d) {
      docs.push(d)
    }
  }
  docs.sort_by((x, y) => x.lexical_compare(y))
  let merged_item : @app.WorkItem = {
    ..primary,
    github_node: if primary.github_node is None {
      secondary.github_node
    } else {
      primary.github_node
    },
    url: match primary.url {
      Some(_) => primary.url
      None => secondary.url
    },
    product_path: match primary.product_path {
      Some(_) => primary.product_path
      None => secondary.product_path
    },
    capability_path: match primary.capability_path {
      Some(_) => primary.capability_path
      None => secondary.capability_path
    },
    component_path: match primary.component_path {
      Some(_) => primary.component_path
      None => secondary.component_path
    },
    linked_sources: ReadOnlyArray::from_array(links),
    linked_documents: ReadOnlyArray::from_array(docs),
    read_only: primary.read_only && secondary.read_only,
    policy: match primary.policy {
      Some(_) => primary.policy
      None => secondary.policy
    },
  }
  let other = if b_fresher { existing } else { incoming }
  let resources : Array[WorkResource] = []
  for kind in [WorkResourceKind::Product, Capability, Component, Document] {
    for source in [primary_entry, other] {
      for link in source.resources {
        if link.kind == kind &&
          !resources
          .iter()
          .any(r => r.kind == kind && (kind != Document || r.path == link.path)) {
          resources.push(link)
        }
      }
    }
  }
  {
    ..primary_entry,
    item: merged_item,
    resources: ReadOnlyArray::from_array(resources),
  }
}

///|
fn action_item_persona_rank(persona : HomePersona, item : ActionItem) -> Int32 {
  match persona {
    ProductOwner =>
      match item {
        ConnectedWork(hw) if hw.item.capability_path is Some(_) ||
          hw.item.product_path is Some(_) => 0
        ConnectedWork(_) => 1
        ReviewPullRequest(_, _) => 2
        ReplanRun(_, _) => 3
        ArchiveRun(_, _) => 4
        TriggerDecision(_, _, _) => 5
        RepairLedger(_, _) => -1
      }
    ProductDirector =>
      match item {
        ConnectedWork(hw) if hw.item.product_path is Some(_) => 0
        ReplanRun(_, _) => 1
        ArchiveRun(_, _) => 2
        ConnectedWork(_) => 3
        ReviewPullRequest(_, _) => 4
        TriggerDecision(_, _, _) => 5
        RepairLedger(_, _) => -1
      }
    TeamLead =>
      match item {
        ArchiveRun(_, _) => 0
        ConnectedWork(_) => 1
        ReplanRun(_, _) => 2
        ReviewPullRequest(_, _) => 3
        TriggerDecision(_, _, _) => 4
        RepairLedger(_, _) => -1
      }
    EngineeringDirector =>
      match item {
        ReplanRun(_, _) => 0
        ArchiveRun(_, _) => 1
        ConnectedWork(hw) if hw.item.capability_path is Some(_) ||
          hw.item.product_path is Some(_) => 2
        ConnectedWork(_) => 3
        ReviewPullRequest(_, _) => 4
        TriggerDecision(_, _, _) => 5
        RepairLedger(_, _) => -1
      }
    Architect =>
      match item {
        ConnectedWork(hw) if hw.item.component_path is Some(_) ||
          !hw.item.linked_documents.is_empty() => 0
        ConnectedWork(_) => 1
        ReplanRun(_, _) => 2
        ReviewPullRequest(_, _) => 3
        ArchiveRun(_, _) => 4
        TriggerDecision(_, _, _) => 5
        RepairLedger(_, _) => -1
      }
    EngineeringLead =>
      match item {
        ArchiveRun(_, _) => 0
        ReplanRun(_, _) => 1
        ConnectedWork(_) => 2
        ReviewPullRequest(_, _) => 3
        TriggerDecision(_, _, _) => 4
        RepairLedger(_, _) => -1
      }
    Engineer =>
      match item {
        ConnectedWork(_) => 0
        ReviewPullRequest(_, _) => 0
        ArchiveRun(_, _) => 1
        ReplanRun(_, _) => 2
        TriggerDecision(_, _, _) => 3
        RepairLedger(_, _) => -1
      }
  }
}

///|
/// Commit the fallback when a successful refresh removes the selected item.
/// Loading and failed requests can still carry the previous report.
fn Model::reconcile_today_selection(self : Model, msg : Msg) -> Model {
  guard self.today_selection is Some(key) else { self }
  // A run refresh collects history, approvals and actions separately.
  // Keep the selected request until the last report for that project arrives.
  if key is Decision(project, _, _) &&
    self.automation.pending
    .iter()
    .any(p => p.1 is Inspect(req) && req.project == project) {
    return self
  }
  match (key, msg) {
    (Decision(_, _, _), Automation(Reply(_, Entries(_)))) => ()
    (LedgerRepair(project), LedgerRepair(CheckLoaded(_, id, _))) if id ==
      project => ()
    (LedgerRepair(project), LedgerCheckChanged(check)) if check.project ==
      project => ()
    (_, ProjectsListed(_)) => ()
    (_, WorkListed(id, seq, _)) if self.work_epoch(id) == seq => ()
    (
      Run(project, _)
      | Pull(project, _)
      | Decision(project, _, _),
      TrackedListed(id, Available(_) | Empty)
      | RunsListed(id, Available(_)),
    ) if id == project => ()
    _ => return self
  }
  { ..self, today_selection: self.today().selection(), }
}

///|
/// The facts of the Today view from the last reply of each project in the list.
pub fn Model::today(self : Model) -> TodayFacts {
  let projects = self
    .activity_projects()
    .filter(p => {
      match self.discovery {
        Some(id) => p.id == id
        None => self.today_project is None || self.today_project == Some(p.id)
      }
    })
  let runs : Array[HomeRun] = []
  let parked : Array[HomeParkedRun] = []
  let reviews : Array[ActionItem] = []
  let merges : Array[RecentEvent] = []
  let unavailable : Array[(@app.Project, String)] = []
  let unknown : Array[(@app.Project, String)] = []
  let bases : Array[BaseAge] = []
  let mut open_pull_requests : Int32? = Some(0)
  let mut replied_at : @app.UnixMillis? = None
  let mut waiting = false
  let mut work_configured = false
  let dedup_work : Array[HomeWorkItem] = []
  let following : Array[SavedIssue] = []
  let work_outages : Array[(@app.Project, String, String)] = []
  let work_read_only_notices : Array[(@app.Project, String)] = []
  let work_actors : Array[(@app.Project, @app.WorkActorSummary)] = []
  for project in projects {
    let saved = self.issues.saved_for(project.id)
    for issue in saved {
      if issue.row.followed {
        following.push(issue)
      }
    }
    match self.work_load(project.id) {
      Some(load) => {
        if load is WorkFailed(_, reason, _) {
          work_outages.push((project, "Work sources", reason))
        }
        if load.report() is Some(work_report) {
          if work_report.configured {
            work_configured = true
            work_actors.push((project, work_report.actor))
          }
          if work_report.actor is ReadOnly(reason~) {
            work_read_only_notices.push((project, reason))
          }
          for src in work_report.sources {
            if src.status is Unavailable(reason~) {
              work_outages.push((project, src.label, reason))
            }
          }
          for item in work_report.items {
            let issue = saved
              .iter()
              .find_first(i => i.assigned_by(work_report.workspace, item))
            if issue is Some(i) {
              following.retain(other => i.key() != other.key())
            }
            let incoming : HomeWorkItem = {
              project,
              issue,
              workspace: work_report.workspace,
              resources: work_resources(
                { project: project.id, workspace: work_report.workspace, },
                item,
              ),
              item,
            }
            let mut merged_into = false
            for i in 0..<dedup_work.length() {
              let existing = dedup_work[i]
              if ConnectedWork(existing).key() == ConnectedWork(incoming).key() {
                dedup_work[i] = merge_home_work_item(existing, incoming)
                merged_into = true
                break
              }
            }
            if !merged_into {
              dedup_work.push(incoming)
            }
          }
        }
      }
      None => ()
    }
    guard self.runs_load(project.id).bind(RunsLoad::reply) is Some(reply) else {
      waiting = true
      continue
    }
    if !reply.observed() {
      continue
    }
    replied_at = match replied_at {
      Some(time) if time >= reply.at => Some(time)
      _ => Some(reply.at)
    }
    match reply.runs {
      Empty => ()
      Unavailable(reason) => unavailable.push((project, reason))
      Available(report) => {
        for run in report.runs {
          runs.push({
            project,
            run,
            at: reply.at,
            verdict: self.automation.latest(project.id, run),
          })
        }
        for item in report.parked {
          parked.push({ project, parked: item, at: reply.at, })
        }
        if reply.base_age(project) is Some(base) {
          bases.push(base)
        }
        match report.pull_requests {
          Unknown(reason) => {
            unknown.push((project, reason))
            open_pull_requests = None
          }
          Known(_) =>
            open_pull_requests = open_pull_requests.map(count => {
              count + report.open_pull_requests.length()
            })
        }
        for pull_request in report.open_pull_requests {
          if !pull_request.draft {
            reviews.push(ReviewPullRequest(project, pull_request))
          }
        }
        for merge in report.recent_merges {
          merges.push(Merged(project, merge))
        }
      }
    }
  }
  runs.sort_by((a, b) => a.run.compare(b.run))
  parked.sort_by((a, b) => a.parked.compare(b.parked))
  dedup_work.sort_by((a, b) => a.item.compare(b.item))
  // Single unambiguous fallback rule: retain open PRs ONLY when zero personal
  // work sources are configured; when one or more sources are configured, show
  // connected work items + Stuck/Off plan runs (never falling back to all PRs).
  let action_items : Array[ActionItem] = []
  for project in projects {
    if !project.demo &&
      self.ledger_repair.check_of(project.id) is Some(check) &&
      check.fault is Some(Damaged) &&
      damaged_finding_count(check) > 0 {
      action_items.push(RepairLedger(project, check))
    }
  }
  if work_configured {
    for hw in dedup_work {
      action_items.push(ActionItem::ConnectedWork(hw))
    }
  } else {
    for rev in reviews {
      action_items.push(rev)
    }
  }
  for item in runs {
    if item.run.health is Stuck {
      action_items.push(ArchiveRun(item.project, item.run))
    }
  }
  for item in runs {
    if item.run.health is OffPlan {
      action_items.push(ReplanRun(item.project, item.run))
    }
  }
  self.automation.append_inbox(runs, action_items)
  let persona = self.home_persona
  if persona != Engineer {
    action_items.sort_by((a, b) => {
      action_item_persona_rank(persona, a).compare(
        action_item_persona_rank(persona, b),
      )
    })
  }
  let selected_follow = following
    .iter()
    .find_first(i => Some(i.key()) == self.today_selection)
  let selected_action = match
    action_items.iter().find_first(a => Some(a.key()) == self.today_selection) {
    Some(action) => Some(action)
    None if selected_follow is Some(_) => None
    None => action_items.get(0)
  }
  let recent : Array[RecentEvent] = [..merges]
  for item in runs {
    recent.push(Committed(item.project, item.run))
  }
  // Newest first. The sort is stable, so events of the same time keep the
  // order of the merges and then of the runs.
  recent.sort_by((a, b) => Compare::compare(b.at(), a.at()))
  let recent = if recent.length() > recent_limit {
    recent[:recent_limit].to_owned()
  } else {
    recent
  }
  {
    persona,
    runs: ReadOnlyArray::from_array(runs),
    parked: ReadOnlyArray::from_array(parked),
    action_items: ReadOnlyArray::from_array(action_items),
    work_configured,
    work_items: ReadOnlyArray::from_array(dedup_work),
    selected_action,
    selected_follow: if selected_action is None && selected_follow is None {
      following.get(0)
    } else {
      selected_follow
    },
    following: ReadOnlyArray::from_array(following),
    work_outages: ReadOnlyArray::from_array(work_outages),
    work_read_only_notices: ReadOnlyArray::from_array(work_read_only_notices),
    work_actors: ReadOnlyArray::from_array(work_actors),
    recent: ReadOnlyArray::from_array(recent),
    runs_in_flight: runs
    .iter()
    .filter(item => item.run.branch is Some(_))
    .count(),
    off_plan: runs.iter().filter(item => item.run.health is OffPlan).count(),
    open_pull_requests: if bases.is_empty() {
      None
    } else {
      open_pull_requests
    },
    unavailable: ReadOnlyArray::from_array(unavailable),
    unknown_pull_requests: ReadOnlyArray::from_array(unknown),
    bases: ReadOnlyArray::from_array(bases),
    replied_at,
    waiting,
    names_projects: projects.length() > 1,
  }
}

///|
/// Per-project loading state for `list_workspace_reviews` guarded by a
/// per-project sequence number (`Model.reviews_epochs`).
#derive(Eq, Debug)
pub(all) enum ReviewsLoad {
  ReviewsWaiting(Int32, @app.WorkspaceReviewsReport?)
  ReviewsReady(Int32, @app.WorkspaceReviewsReport)
  ReviewsFailed(Int32, String, @app.WorkspaceReviewsReport?)
}

///|
pub extend ReviewsLoad with Eq::{equal, not_equal}

///|
pub extend ReviewsLoad with @debug.Debug::{to_repr}

///|
/// Last received reviews report, if any (stays visible across refresh and
/// transport failures).
pub fn ReviewsLoad::report(self : ReviewsLoad) -> @app.WorkspaceReviewsReport? {
  match self {
    ReviewsWaiting(_, last) => last
    ReviewsReady(_, report) => Some(report)
    ReviewsFailed(_, _, last) => last
  }
}

///|
/// Whether a `list_workspace_reviews` call is currently in flight.
pub fn ReviewsLoad::is_waiting(self : ReviewsLoad) -> Bool {
  self is ReviewsWaiting(_, _)
}

///|
/// Submission feedback state for the Approval / decision form in `My reviews`.
#derive(Eq, Debug)
pub(all) enum ReviewSubmitState {
  SubmitIdle
  Submitting(String, @app.ReviewResponseKindDto)
  Submitted(String, String)
  StaleRevisionNotice(expected~ : String, received~ : String)
  SubmitError(String)
}

///|
pub extend ReviewSubmitState with Eq::{equal, not_equal}

///|
pub extend ReviewSubmitState with @debug.Debug::{to_repr}

///|
/// Composite identity uniquely identifying a review request across projects
/// and workspaces in `Home / My reviews`.
#derive(Eq, Debug)
pub(all) struct ReviewRef {
  project : @app.ProjectId
  workspace : @app.WorkspaceId
  request_id : String
}

///|
pub extend ReviewRef with Eq::{equal, not_equal}

///|
pub extend ReviewRef with @debug.Debug::{to_repr}

///|
/// Pending or retryable review response operation retaining its idempotency key
/// across lost-reply retries and correlating delayed server replies.
#derive(Eq, Debug)
pub(all) struct PendingReviewSubmit {
  op_id : Int32
  target : ReviewRef
  expected_revision : String
  kind : @app.ReviewResponseKindDto
  note : String
  idempotency_key : String
}

///|
pub extend PendingReviewSubmit with Eq::{equal, not_equal}

///|
pub extend PendingReviewSubmit with @debug.Debug::{to_repr}

///|
/// One routed review request paired with its owning project and workspace.
#derive(Eq, Debug)
pub(all) struct HomeReviewEntry {
  project : @app.Project
  workspace_id : @app.WorkspaceId
  request : @app.ReviewRequestSummary
}

///|
/// Composite reference uniquely identifying this review entry.
pub fn HomeReviewEntry::ref_key(self : HomeReviewEntry) -> ReviewRef {
  {
    project: self.project.id,
    workspace: self.workspace_id,
    request_id: self.request.id,
  }
}

///|
pub extend HomeReviewEntry with Eq::{equal, not_equal}

///|
pub extend HomeReviewEntry with @debug.Debug::{to_repr}

///|
/// One `Informed` review notice paired with its owning project and workspace.
#derive(Eq, Debug)
pub(all) struct HomeReviewNoticeEntry {
  project : @app.Project
  workspace_id : @app.WorkspaceId
  notice : @app.ReviewNotice
}

///|
pub extend HomeReviewNoticeEntry with Eq::{equal, not_equal}

///|
pub extend HomeReviewNoticeEntry with @debug.Debug::{to_repr}

///|
/// Pure projection of `Home / My reviews` and the Approval comparison view.
#derive(Eq, Debug)
pub(all) struct HomeReviewsFacts {
  persona : HomePersona
  configured : Bool
  waiting : Bool
  actor_summary : @app.WorkActorSummary?
  pending_count : Int32
  requests : ReadOnlyArray[HomeReviewEntry]
  recent_notices : ReadOnlyArray[HomeReviewNoticeEntry]
  problems : ReadOnlyArray[(String, String)]
  failures : ReadOnlyArray[(@app.Project, String)]
  selected_request : HomeReviewEntry?
  approval_view_open : Bool
  details_expanded : Bool
  draft_note : String
  submit_state : ReviewSubmitState
}

///|
pub extend HomeReviewsFacts with Eq::{equal, not_equal}

///|
pub extend HomeReviewsFacts with @debug.Debug::{to_repr}

///|
/// Stable DOM element id for a selectable review row in `Home / My reviews`,
/// scoped by project, workspace, and request id so duplicate request IDs across
/// projects never collide.
pub fn review_item_dom_id(target : ReviewRef) -> String {
  let key = target.project.to_string() +
    "|" +
    target.workspace.to_string() +
    "|" +
    target.request_id
  "mc-review-item-" + sanitize_action_key(key)
}

///|
/// Per-project `list_workspace_reviews` sequence number (`0` before first call).
pub fn Model::reviews_epoch(self : Model, id : @app.ProjectId) -> Int32 {
  self.reviews_epochs
  .iter()
  .find_first(pair => pair.0 == id)
  .map(pair => pair.1)
  .unwrap_or(0)
}

///|
/// Current `list_workspace_reviews` loading state for one project.
pub fn Model::reviews_load(self : Model, id : @app.ProjectId) -> ReviewsLoad? {
  self.reviews_loads.iter().find_first(pair => pair.0 == id).map(pair => pair.1)
}

///|
fn Model::with_reviews_epoch(
  self : Model,
  id : @app.ProjectId,
  seq : Int32,
) -> Model {
  let next = self.reviews_epochs.iter().filter(pair => pair.0 != id).collect()
  next.push((id, seq))
  { ..self, reviews_epochs: ReadOnlyArray::from_array(next), }
}

///|
fn Model::with_reviews_load(
  self : Model,
  id : @app.ProjectId,
  load : ReviewsLoad,
) -> Model {
  let next = self.reviews_loads.iter().filter(pair => pair.0 != id).collect()
  next.push((id, load))
  { ..self, reviews_loads: ReadOnlyArray::from_array(next), }
}

///|
/// Issues per-project `list_workspace_reviews` calls without retry loops on
/// `ReviewsFailed` (re-fetching only when `force=true`, e.g. on Home entry or
/// scheduled refresh).
fn Model::ask_home_reviews(
  self : Model,
  ids : Array[@app.ProjectId],
  force~ : Bool = false,
  supersede~ : Bool = false,
) -> (Model, Array[Effect]) {
  guard self.connection is Connected &&
    (
      self.home_visible() ||
      (self.strip is People && self.setup.people is Responsibilities)
    ) else {
    (self, [])
  }
  let mut next = self
  let effects : Array[Effect] = []
  for pid in ids {
    if next.find(pid) is Some({ registration: Some({ count: 0, .. }), .. }) {
      continue
    }
    if next.home_work_workspace_ref(pid) is Some(ws_ref) {
      let current = next.reviews_load(pid)
      if !supersede && current is Some(ReviewsWaiting(_, _)) {
        continue
      }
      if !force &&
        (
          current is Some(ReviewsReady(_, _)) ||
          current is Some(ReviewsFailed(_, _, _))
        ) {
        continue
      }
      let seq = next.reviews_epoch(pid) + 1
      let prev_report = current.bind(ReviewsLoad::report)
      next = next
        .with_reviews_epoch(pid, seq)
        .with_reviews_load(pid, ReviewsWaiting(seq, prev_report))
      effects.push(Call(ReadWorkspaceReviews(ws_ref, seq)))
    }
  }
  (next, effects)
}

///|
/// Scope belongs to both tabs. Repository discovery only overrides Today.
fn Model::home_projects(self : Model) -> ReadOnlyArray[@app.Project] {
  self
  .activity_projects()
  .filter(p => self.today_project is None || self.today_project == Some(p.id))
}

///|
/// Keep a decision attached to the same request until it is safe to change scope.
pub fn Model::home_scope_locked(self : Model) -> Bool {
  self.approval_view_open ||
  !self.review_draft_note.is_empty() ||
  self.review_submit_state is Submitting(_, _)
}

///|
fn Model::clear_review_context(self : Model) -> Model {
  {
    ..self,
    selected_review: None,
    selected_review_revision: None,
    approval_view_open: false,
    review_details_expanded: false,
    review_draft_note: "",
    pending_review_submit: None,
    review_submit_state: SubmitIdle,
  }
}

///|
/// Only authoritative replacements can invalidate a review. Failed reads
/// retain their last report and must not discard a draft.
fn Model::reconcile_home_review(
  self : Model,
  msg : Msg,
) -> (Model, Array[Effect]) {
  guard self.selected_review is Some(target) else { (self, []) }
  let removed = match msg {
    ProjectsListed(_) => self.find(target.project) is None
    ReviewsListed(id, epoch, _) if id == target.project &&
      epoch == self.reviews_epoch(id) =>
      !self.home_reviews().requests
      .iter()
      .any(entry => entry.ref_key() == target)
    ReviewResponseReplied(
      _,
      ref_,
      Accepted(..)
      | Duplicate(..)
      | StaleRevision(..),
    ) if ref_ == target && self.find(target.project) is Some(_) =>
      !self.home_reviews().requests
      .iter()
      .any(entry => entry.ref_key() == target)
    _ => false
  }
  guard removed else { (self, []) }
  let fx : Array[Effect] = if self.strip is Home &&
    self.home_view is MyReviews &&
    self.dialog is NoDialog &&
    self.settings is Closed {
    [KeepFocusOn(HomeSubTab(MyReviews))]
  } else {
    []
  }
  (self.clear_review_context(), fx)
}

///|
/// Unsatisfied review requests in the shared scope.
pub fn Model::pending_review_count(self : Model) -> Int32 {
  let mut count : Int32 = 0
  for project in self.home_projects() {
    if self.reviews_load(project.id).bind(ReviewsLoad::report) is Some(report) {
      for req in report.requests {
        if !req.participation.satisfied {
          count += 1
        }
      }
    }
  }
  count
}

///|
/// Pure projection of all facts rendered in `Home / My reviews` and Approval.
pub fn Model::home_reviews(self : Model) -> HomeReviewsFacts {
  let projects = self.home_projects()
  let mut configured = false
  let mut waiting = false
  let mut actor_summary : @app.WorkActorSummary? = None
  let requests : Array[HomeReviewEntry] = []
  let recent_notices : Array[HomeReviewNoticeEntry] = []
  let problems : Array[(String, String)] = []
  let failures : Array[(@app.Project, String)] = []

  for project in projects {
    match self.reviews_load(project.id) {
      None => ()
      Some(load) => {
        if load.is_waiting() {
          waiting = true
        }
        if load is ReviewsFailed(_, reason, _) {
          failures.push((project, reason))
        }
        if load.report() is Some(report) {
          if report.configured {
            configured = true
          }
          if actor_summary is None && !(report.actor is NotRequired) {
            actor_summary = Some(report.actor)
          }
          for req in report.requests {
            requests.push({
              project,
              workspace_id: report.workspace,
              request: req,
            })
          }
          for notice in report.recent_notices {
            recent_notices.push({
              project,
              workspace_id: report.workspace,
              notice,
            })
          }
          for p in report.problems {
            problems.push((project.title.to_string(), p))
          }
        }
      }
    }
  }

  let pending_count = requests
    .iter()
    .filter(e => !e.request.participation.satisfied)
    .count()
  let selected_request : HomeReviewEntry? = match self.selected_review {
    Some(target) =>
      match requests.iter().find_first(e => e.ref_key() == target) {
        Some(found) => Some(found)
        None => if requests.is_empty() { None } else { Some(requests[0]) }
      }
    None => if requests.is_empty() { None } else { Some(requests[0]) }
  }
  {
    persona: self.home_persona,
    configured,
    waiting,
    actor_summary,
    pending_count,
    requests: ReadOnlyArray::from_array(requests),
    recent_notices: ReadOnlyArray::from_array(recent_notices),
    problems: ReadOnlyArray::from_array(problems),
    failures: ReadOnlyArray::from_array(failures),
    selected_request,
    approval_view_open: self.approval_view_open && selected_request is Some(_),
    details_expanded: self.review_details_expanded,
    draft_note: self.review_draft_note,
    submit_state: self.review_submit_state,
  }
}

///|
/// Navigate in the workspace that supplied the path, even for a merged row.
pub fn WorkResource::open(self : WorkResource, work_id : String) -> Msg {
  let { project, workspace, } = self.origin
  match self.kind {
    Product | Component =>
      TodayOpenWorkProduct(project, workspace, work_id, self.path)
    Capability =>
      TodayOpenWorkCapability(project, workspace, work_id, self.path)
    Document => TodayOpenWorkDocument(project, workspace, work_id, self.path)
  }
}

///|
/// An empty placeholder has no reply time to show.
pub fn RunsReply::observed(self : RunsReply) -> Bool {
  !(self.runs is Empty && self.at == @app.UnixMillis::zero())
}

///|
/// Home panels can read freshness without building the Today work lists.
pub fn RunsReply::base_age(
  self : RunsReply,
  project : @app.Project,
) -> BaseAge? {
  guard self.runs is Available(report) else { return None }
  Some({
    project,
    base: report.base,
    updated_at: report.base_updated_at,
    source: report.base_time_source,
    at: self.at,
  })
}
