// State and pure transitions for Roadmaps and Milestones in Delivery
// (`add-planning-concepts`, design UI-1 and UI-2): the planning data, the open
// roadmap and milestone, the links of a milestone, its result, and the
// suggestions of the agent.

///|
/// Element ID of the control that opens the links of the open milestone.
pub let roadmap_link_button_id : String = "mc-rm-link"

///|
/// Element ID of the control that opens the form for a result.
pub let roadmap_result_button_id : String = "mc-rm-result"

///|
/// Element ID of the control that starts an agent for the open milestone.
pub let roadmap_agent_button_id : String = "mc-rm-agent"

///|
/// Element ID of the control that undoes the latest change of links.
pub let roadmap_undo_id : String = "mc-rm-undo"

///|
/// Element ID of the title of the panel for links. It has the focus while the
/// list of work is not there.
pub let roadmap_links_title_id : String = "mc-rm-work-title"

///|
/// Element ID of the field that filters the work in the panel for links.
pub let roadmap_work_search_id : String = "mc-rm-work-search"

///|
/// Element ID of the field for the title of a new campaign.
pub let roadmap_campaign_id : String = "mc-rm-campaign"

///|
/// Element ID of the first choice in the form for a result.
pub let roadmap_result_first_id : String = "mc-rm-result-achieved"

///|
/// Element ID of the control that records the result of the form.
pub let roadmap_result_save_id : String = "mc-rm-result-save"

///|
/// Element ID of the control that saves the selection of links.
pub let roadmap_links_save_id : String = "mc-rm-links-save"

///|
/// Element ID of the control that opens a milestone, from the name of its
/// document.
pub fn roadmap_milestone_row_id(name : String) -> String {
  "mc-rm-open-\{name}"
}

///|
/// The planning data of one workspace and one scope.
#derive(Eq, Debug)
pub(all) enum PlanningLoad {
  Idle
  Loading
  Ready(@app.WorkspacePlanning)
  Failed(String)
}

///|
pub extend PlanningLoad with Eq::{equal, not_equal}

///|
pub extend PlanningLoad with @debug.Debug::{to_repr}

///|
/// One entry of the planning data. A reply counts only when it has the number
/// of the latest request, so an old reply never hides a new link.
#derive(Eq, Debug)
pub struct PlanningRead {
  refresh : @app.CounterpartRefresh?
  refreshing : Bool
  problem : String?
  workspace : @app.WorkspaceId
  scope : @app.WireReportScope
  request : Int32
  load : PlanningLoad
}

///|
pub extend PlanningRead with Eq::{equal, not_equal}

///|
pub extend PlanningRead with @debug.Debug::{to_repr}

///|
/// The list of work in the panel for links.
#derive(Eq, Debug)
pub(all) enum WorkLoadState {
  Loading
  Ready(@app.MilestoneWork)
  Unavailable(String)
}

///|
pub extend WorkLoadState with Eq::{equal, not_equal}

///|
pub extend WorkLoadState with @debug.Debug::{to_repr}

///|
/// The selection in the panel for links. `picked` and `cleared` hold only what
/// differs from the ledger.
#derive(Eq, Debug)
pub struct LinkDraft {
  /// The number of the request for the list of work.
  request : Int32
  work : WorkLoadState
  query : String
  picked : ReadOnlyArray[@app.WireLedgerEntityRef]
  cleared : ReadOnlyArray[@app.WireLedgerEntityRef]
  /// The title of a new campaign, or `None` when the person adds none.
  campaign : String?
  why : String
  problem : String?
}

///|
pub extend LinkDraft with Eq::{equal, not_equal}

///|
pub extend LinkDraft with @debug.Debug::{to_repr}

///|
/// Whether the item is selected, with the changes of the person.
pub fn LinkDraft::is_selected(
  self : LinkDraft,
  item : @app.LinkCandidate,
) -> Bool {
  if item.is_linked() {
    !self.cleared.contains(item.entity)
  } else {
    self.picked.contains(item.entity)
  }
}

///|
/// The title of the new campaign, when the person wrote one.
pub fn LinkDraft::campaign_title(self : LinkDraft) -> String? {
  self.campaign.bind(title => {
    let title = title.trim()
    if title.is_empty() {
      None
    } else {
      Some(title.to_owned())
    }
  })
}

///|
/// The number of items to link and the number of items to unlink.
pub fn LinkDraft::counts(self : LinkDraft) -> (Int32, Int32) {
  let campaign = if self.campaign_title() is Some(_) { 1 } else { 0 }
  (self.picked.length() + campaign, self.cleared.length())
}

///|
/// The form for the result of a milestone.
#derive(Eq, Debug)
pub struct ResultDraft {
  status : @app.WireGoalOutcomeStatus
  summary : String
  problem : String?
}

///|
pub extend ResultDraft with Eq::{equal, not_equal}

///|
pub extend ResultDraft with @debug.Debug::{to_repr}

///|
/// What the detail of a milestone shows in place of its facts.
#derive(Eq, Debug)
pub(all) enum MilestoneForm {
  Links(LinkDraft)
  Result(ResultDraft)
}

///|
pub extend MilestoneForm with Eq::{equal, not_equal}

///|
pub extend MilestoneForm with @debug.Debug::{to_repr}

///|
/// The milestone that a form or a notice belongs to.
#derive(Eq, Debug)
pub struct MilestoneRef {
  workspace : @app.WorkspaceRef
  /// The name of its document.
  document : String
  id : @app.WireMilestoneId
}

///|
pub extend MilestoneRef with Eq::{equal, not_equal}

///|
pub extend MilestoneRef with @debug.Debug::{to_repr}

///|
/// The latest saved change of links, until the person opens a different form.
#derive(Eq, Debug)
pub struct SavedLinks {
  target : MilestoneRef
  change : @app.MilestoneWorkChange
  /// `true` after `Undo`.
  undone : Bool
  problem : String?
}

///|
pub extend SavedLinks with Eq::{equal, not_equal}

///|
pub extend SavedLinks with @debug.Debug::{to_repr}

///|
/// Names one suggestion of an agent in one answer.
#derive(Eq, Debug)
pub(all) struct SuggestionKey {
  session_id : String
  turn_id : String
  entity : @app.WireLedgerEntityRef
}

///|
pub extend SuggestionKey with Eq::{equal, not_equal}

///|
/// Element ID of the first control of the suggestion. The control changes with
/// the state of the suggestion, and the ID does not, so the focus can stay there.
pub fn SuggestionKey::control_id(self : SuggestionKey) -> String {
  "mc-rm-suggestion-\{self.session_id}-\{self.turn_id}-\{self.entity.display()}"
}

///|
pub extend SuggestionKey with @debug.Debug::{to_repr}

///|
/// What the person did with a suggestion.
#derive(Eq, Debug)
pub(all) enum SuggestionState {
  Offered
  Saving
  /// The link is saved. The text is the problem of an `Undo` that failed.
  Linked(MilestoneRef, @app.MilestoneWorkChange, String?)
  Dismissed
  NotLinked(String)
}

///|
pub extend SuggestionState with Eq::{equal, not_equal}

///|
pub extend SuggestionState with @debug.Debug::{to_repr}

///|
/// Where a change of links came from, so that its reply goes there.
#derive(Eq, Debug)
pub enum LinkChangeOrigin {
  FromForm
  FromUndo
  FromSuggestion(SuggestionKey)
  FromSuggestionUndo(SuggestionKey)
}

///|
pub extend LinkChangeOrigin with Eq::{equal, not_equal}

///|
pub extend LinkChangeOrigin with @debug.Debug::{to_repr}

///|
/// The one write that waits for its reply.
#derive(Eq, Debug)
pub enum RoadmapWrite {
  ChangingLinks(Int32, MilestoneRef, LinkChangeOrigin)
  RecordingResult(Int32, MilestoneRef)
}

///|
pub extend RoadmapWrite with Eq::{equal, not_equal}

///|
pub extend RoadmapWrite with @debug.Debug::{to_repr}

///|
/// The state of the `Roadmap` view.
#derive(Eq, Debug)
pub struct RoadmapState {
  mapping : MappingDraft?
  github_receipts : ReadOnlyArray[
    (@app.WorkspaceRef, String, Result[String, String]),
  ]
  mapped : (@app.WorkspaceRef, String, String)?
  planning : Bool
  milestones_tab : Bool
  project : @app.ProjectId?
  selected_workspace : @app.WorkspaceRef?
  work_filter : AttachedFilter
  reads : ReadOnlyArray[PlanningRead]
  scope : @app.WireReportScope
  /// The name of the document of the open roadmap. The first one is open when no
  /// roadmap has this name.
  roadmap : String?
  /// The name of the document of the open milestone.
  milestone : String?
  query : String
  form : (MilestoneRef, MilestoneForm)?
  /// The results that a person started to write before another form opened.
  result_drafts : ReadOnlyArray[(MilestoneRef, ResultDraft)]
  saved : SavedLinks?
  write : RoadmapWrite?
  suggestions : ReadOnlyArray[(SuggestionKey, SuggestionState)]
  next_request : Int32
}

///|
pub extend RoadmapState with Eq::{equal, not_equal}

///|
pub extend RoadmapState with @debug.Debug::{to_repr}

///|
pub fn RoadmapState::initial() -> RoadmapState {
  {
    mapping: None,
    github_receipts: [],
    mapped: None,
    planning: false,
    milestones_tab: false,
    project: None,
    selected_workspace: None,
    work_filter: WorkItems,
    reads: [],
    scope: Private,
    roadmap: None,
    milestone: None,
    query: "",
    form: None,
    result_drafts: [],
    saved: None,
    write: None,
    suggestions: [],
    next_request: 1,
  }
}

///|
/// Whether a write waits for its reply. Every control that writes is off then.
pub fn RoadmapState::is_saving(self : RoadmapState) -> Bool {
  self.write is Some(_)
}

///|
/// What the person did with the suggestion.
pub fn RoadmapState::suggestion(
  self : RoadmapState,
  key : SuggestionKey,
) -> SuggestionState {
  match self.suggestions.iter().find_first(pair => pair.0 == key) {
    Some(pair) => pair.1
    None => Offered
  }
}

///|
fn RoadmapState::with_suggestion(
  self : RoadmapState,
  key : SuggestionKey,
  state : SuggestionState,
) -> RoadmapState {
  let next = self.suggestions.iter().filter(pair => pair.0 != key).collect()
  next.push((key, state))
  { ..self, suggestions: ReadOnlyArray::from_array(next), }
}

///|
fn RoadmapState::load_of(
  self : RoadmapState,
  workspace : @app.WorkspaceId,
  scope : @app.WireReportScope,
) -> PlanningLoad {
  match
    self.reads
    .iter()
    .find_first(read => read.workspace == workspace && read.scope == scope) {
    Some(read) => read.load
    None => Idle
  }
}

///|
fn RoadmapState::with_read(
  self : RoadmapState,
  read : PlanningRead,
) -> RoadmapState {
  let next = self.reads
    .iter()
    .filter(old => old.workspace != read.workspace || old.scope != read.scope)
    .collect()
  next.push(read)
  { ..self, reads: ReadOnlyArray::from_array(next), }
}

///|
/// The state after the connection ended. A read starts again, and the person
/// learns that the result of a write is not known.
fn RoadmapState::on_connection_lost(self : RoadmapState) -> RoadmapState {
  let reads = self.reads
    .iter()
    .filter(read => !(read.load is Loading))
    .collect()
  let state = {
    ..self,
    mapping: self.mapping.map(draft => draft.interrupted()),
    github_receipts: match self.mapping {
      Some({ phase: Creating(_, request, Some(_)), .. } as draft) =>
        self.record_creation(draft, Err(creation_uncertain(request)))
      _ => self.github_receipts
    },
    reads: ReadOnlyArray::from_array(reads),
  }
  match state.write {
    Some(_) => state.with_write_problem(lost_write_text)
    None => state
  }
}

///|
let lost_write_text : String = "The connection ended before the answer. Select Refresh to see if the change was saved, and then try again."

///|
/// Ends the write with a problem, at the place where the person started it.
fn RoadmapState::with_write_problem(
  self : RoadmapState,
  problem : String,
) -> RoadmapState {
  let done = { ..self, write: None, }
  match self.write {
    None => done
    Some(RecordingResult(_, target))
    | Some(ChangingLinks(_, target, FromForm)) =>
      match self.form {
        Some((owner, Links(draft))) if owner == target =>
          {
            ..done,
            form: Some((owner, Links({ ..draft, problem: Some(problem), }))),
          }
        Some((owner, Result(draft))) if owner == target =>
          {
            ..done,
            form: Some((owner, Result({ ..draft, problem: Some(problem), }))),
          }
        _ => done
      }
    Some(ChangingLinks(_, _, FromUndo)) =>
      {
        ..done,
        saved: self.saved.map(saved => { ..saved, problem: Some(problem), }),
      }
    Some(ChangingLinks(_, _, FromSuggestion(key))) =>
      done.with_suggestion(key, NotLinked(problem))
    Some(ChangingLinks(_, _, FromSuggestionUndo(key))) =>
      match self.suggestion(key) {
        Linked(target, change, _) =>
          done.with_suggestion(key, Linked(target, change, Some(problem)))
        _ => done
      }
  }
}

///|
/// Shows why a change was not saved. The control of the change was off during the
/// save, so it takes the focus again.
fn Model::write_failed(
  self : Model,
  problem : String,
) -> (Model, Array[Effect]) {
  let focus : Array[Effect] = match self.roadmap.write {
    None => []
    Some(RecordingResult(_, target)) =>
      if self.roadmap.form is Some((owner, Result(_))) && owner == target {
        [FocusElementId(roadmap_result_save_id)]
      } else {
        []
      }
    Some(ChangingLinks(_, target, FromForm)) =>
      if self.roadmap.form is Some((owner, Links(_))) && owner == target {
        [FocusElementId(roadmap_links_save_id)]
      } else {
        []
      }
    Some(ChangingLinks(_, _, FromUndo)) => [FocusElementId(roadmap_undo_id)]
    Some(ChangingLinks(_, _, FromSuggestion(key)))
    | Some(ChangingLinks(_, _, FromSuggestionUndo(key))) =>
      [FocusElementId(key.control_id())]
  }
  ({ ..self, roadmap: self.roadmap.with_write_problem(problem), }, focus)
}

///|
/// What the `Roadmap` view has to show.
pub(all) enum RoadmapContent {
  Waiting
  NoPlanningData(String)
  /// `is_reading` is `true` while the records of the selected scope are on their
  /// way and the report still has the other scope.
  PlanReady(@app.PlanningReport, is_reading~ : Bool)
}

///|
/// The planning data of the active workspace in the selected scope. The report
/// of the other scope stays until the reply, so that the page does not jump.
pub fn Model::roadmap_content(self : Model) -> RoadmapContent {
  guard self.active_workspace_id() is Some(workspace) else { return Waiting }
  let state = self.roadmap
  let other : @app.WireReportScope = match state.scope {
    Private => Published
    Published => Private
  }
  match state.load_of(workspace, state.scope) {
    Ready(Available(report)) => PlanReady(report, is_reading=false)
    Ready(Unavailable(reason)) | Failed(reason) => NoPlanningData(reason)
    Idle | Loading =>
      match state.load_of(workspace, other) {
        Ready(Available(report)) => PlanReady(report, is_reading=true)
        _ => Waiting
      }
  }
}

///|
/// The planning report that the view shows, if there is one.
pub fn Model::planning_report(self : Model) -> @app.PlanningReport? {
  match self.roadmap_content() {
    PlanReady(report, ..) => Some(report)
    _ => None
  }
}

///|
/// The open roadmap: the selected one, or else the first one.
pub fn Model::open_roadmap(
  self : Model,
  report : @app.PlanningReport,
) -> @app.PlanningRoadmap? {
  match
    report.roadmaps
    .iter()
    .find_first(roadmap => Some(roadmap.document.name) == self.roadmap.roadmap) {
    Some(roadmap) => Some(roadmap)
    None => report.roadmaps.get(0)
  }
}

///|
/// The open milestone, if the report still has its document.
pub fn Model::open_milestone(
  self : Model,
  report : @app.PlanningReport,
) -> @app.PlanningMilestone? {
  self.roadmap.milestone.bind(name => {
    report.milestones.iter().find_first(item => item.document.name == name)
  })
}

///|
/// The place of a milestone on a roadmap: its number, starting at 1, and its
/// entry.
pub fn milestone_place(
  roadmap : @app.PlanningRoadmap,
  milestone : @app.PlanningMilestone,
) -> (Int32, @app.PlanningEntry)? {
  for index, entry in roadmap.entries {
    if entry.milestone.target is Some(target) &&
      target.name == milestone.document.name {
      return Some((index + 1, entry))
    }
  }
  None
}

///|
/// The reference for a form or a change, when the milestone has a valid `id`.
pub fn Model::milestone_ref(
  self : Model,
  milestone : @app.PlanningMilestone,
) -> MilestoneRef? {
  guard self.active_workspace_ref() is Some(workspace) &&
    milestone.id is Some(id) else {
    return None
  }
  Some({
    workspace,
    document: milestone.document.name,
    id: @app.WireMilestoneId(id),
  }) catch {
    _ => None
  }
}

///|
/// The open form of this milestone, if there is one.
pub fn Model::milestone_form(
  self : Model,
  milestone : @app.PlanningMilestone,
) -> MilestoneForm? {
  match (self.roadmap.form, self.milestone_ref(milestone)) {
    (Some((owner, form)), Some(target)) if owner == target => Some(form)
    _ => None
  }
}

///|
/// The latest change of the links of this milestone, if there is one.
pub fn Model::saved_links(
  self : Model,
  milestone : @app.PlanningMilestone,
) -> SavedLinks? {
  match (self.roadmap.saved, self.milestone_ref(milestone)) {
    (Some(saved), Some(target)) if saved.target == target => Some(saved)
    _ => None
  }
}

///|
/// The milestone with this identifier in the report of the active workspace.
pub fn Model::milestone_with_id(
  self : Model,
  id : @app.WireMilestoneId,
) -> @app.PlanningMilestone? {
  self
  .planning_report()
  .bind(report => {
    report.milestones.iter().find_first(item => item.id == Some(id.to_string()))
  })
}

///|
/// A message of the `Roadmap` view.
#derive(Eq, Debug)
pub(all) enum RoadmapMsg {
  Mapping(MappingMsg)
  DeliveryTabChosen(DeliveryTab)
  ProjectChosen(@app.ProjectId?)
  ShowMilestone(@app.WorkspaceRef, String, roadmap~ : String?)
  ShowOnRoadmap(@app.WorkspaceRef, String, String)
  ShowDocument(@app.WorkspaceRef, @app.PlanningDocument)
  FilterWork(AttachedFilter)
  /// The person opens a roadmap, by the name of its document.
  RoadmapOpened(String)
  /// The person opens a milestone from a roadmap, or from no roadmap.
  MilestoneOpened(String, roadmap~ : String?)
  /// The person goes back from a milestone to its roadmap.
  RoadmapReturned
  ScopeChosen(@app.WireReportScope)
  FilterTyped(String)
  RefreshRequested
  /// The person opens the links of a milestone.
  LinksOpened(String)
  ResultOpened
  FormClosed
  WorkSearchTyped(String)
  WorkToggled(@app.LinkCandidate)
  CampaignOpened(Bool)
  CampaignTyped(String)
  WhyTyped(String)
  LinksSaved
  LinksUndone
  ResultStatusChosen(@app.WireGoalOutcomeStatus)
  ResultSummaryTyped(String)
  ResultSaved
  /// The person asks an agent to find the work of the open milestone.
  AgentAsked
  SuggestionAccepted(SuggestionKey, @app.WireMilestoneId, @app.LinkSuggestion)
  SuggestionDismissed(SuggestionKey)
  SuggestionReopened(SuggestionKey)
  SuggestionUndone(SuggestionKey)
  /// The reply to `list_planning`, with the number of the request.
  PlanningListed(
    @app.WorkspaceId,
    @app.WireReportScope,
    Int32,
    Result[@app.WorkspacePlanning, String],
  )
  WorkListed(Int32, Result[@app.MilestoneWorkReply, String])
  LinksChanged(Int32, Result[@app.ChangeMilestoneWorkReply, String])
  ResultRecorded(Int32, Result[@app.RecordMilestoneResultReply, String])
}

///|
pub extend RoadmapMsg with Eq::{equal, not_equal}

///|
pub extend RoadmapMsg with @debug.Debug::{to_repr}

///|
/// Asks for the planning data of the selected scope. With `force`, also when the
/// page has it.
fn Model::ensure_planning(
  self : Model,
  project : @app.ProjectId,
  workspace : @app.WorkspaceId,
  force~ : Bool = false,
  refresh~ : @app.CounterpartRefresh? = Some(Old),
) -> (Model, Array[Effect]) {
  guard self.connection is Connected && self.find(project) is Some(_) else {
    return (self, [])
  }
  let state = self.roadmap
  let scope = state.scope
  let load = state.load_of(workspace, scope)
  guard force || load is (Idle | Failed(_)) else { return (self, []) }
  let request = state.next_request
  let next = { ..state, next_request: request + 1, }.with_read({
    refresh,
    refreshing: false,
    problem: None,
    workspace,
    scope,
    request,
    load: match load {
      Ready(Available(_)) => load
      _ => Loading
    },
  })
  (
    { ..self, roadmap: next, },
    [
      Call(
        ReadPlanning(request, {
          workspace: { project, workspace, },
          scope,
          attached: true,
        }),
      ),
    ],
  )
}

///|
fn Model::refresh_planning(self : Model) -> (Model, Array[Effect]) {
  match self.active_workspace_ref() {
    Some({ project, workspace, }) =>
      self.ensure_planning(project, workspace, force=true)
    None => (self, [])
  }
}

///|
/// Sends a change of links, if no write waits for its reply.
fn Model::change_links(
  self : Model,
  target : MilestoneRef,
  origin : LinkChangeOrigin,
  request : @app.ChangeMilestoneWorkRequest,
) -> (Model, Array[Effect]) {
  guard self.connection is Connected && !self.roadmap.is_saving() else {
    return (self, [])
  }
  let call = self.roadmap.next_request
  (
    {
      ..self,
      roadmap: {
        ..self.roadmap,
        next_request: call + 1,
        write: Some(ChangingLinks(call, target, origin)),
      },
    },
    [Call(ChangeMilestoneWork(call, request))],
  )
}

///|
fn Model::with_roadmap_form(self : Model, form : MilestoneForm) -> Model {
  guard self.roadmap.form is Some((owner, _)) else { return self }
  { ..self, roadmap: { ..self.roadmap, form: Some((owner, form)), }, }
}

///|
fn Model::with_link_draft(
  self : Model,
  change : (LinkDraft) -> LinkDraft,
) -> (Model, Array[Effect]) {
  match self.roadmap.form {
    Some((_, Links(draft))) if !self.roadmap.is_saving() =>
      (self.with_roadmap_form(Links(change({ ..draft, problem: None, }))), [])
    _ => (self, [])
  }
}

///|
fn Model::with_result_draft(
  self : Model,
  change : (ResultDraft) -> ResultDraft,
) -> (Model, Array[Effect]) {
  match self.roadmap.form {
    Some((_, Result(draft))) if !self.roadmap.is_saving() =>
      (self.with_roadmap_form(Result(change({ ..draft, problem: None, }))), [])
    _ => (self, [])
  }
}

///|
fn toggled(
  refs : ReadOnlyArray[@app.WireLedgerEntityRef],
  entity : @app.WireLedgerEntityRef,
) -> ReadOnlyArray[@app.WireLedgerEntityRef] {
  let next = refs.iter().filter(item => item != entity).collect()
  if next.length() == refs.length() {
    next.push(entity)
  }
  ReadOnlyArray::from_array(next)
}

///|
/// Opens the links of a milestone and asks for the work of the project.
fn Model::open_links(self : Model, name : String) -> (Model, Array[Effect]) {
  guard self.connection is Connected &&
    !self.roadmap.is_saving() &&
    self.planning_report() is Some(report) &&
    report.milestones.iter().find_first(item => item.document.name == name)
    is Some(milestone) &&
    self.milestone_ref(milestone) is Some(target) else {
    return (self, [])
  }
  let call = self.roadmap.next_request
  let draft : LinkDraft = {
    request: call,
    work: Loading,
    query: "",
    picked: [],
    cleared: [],
    campaign: None,
    // Publication shares this text, so it does not have the title of the document.
    why: "This work is part of the milestone \{target.id.to_string()}.",
    problem: None,
  }
  (
    {
      ..self,
      roadmap: {
        ..self.roadmap,
        milestone: Some(name),
        milestones_tab: true,
        selected_workspace: Some(target.workspace),
        form: Some((target, Links(draft))),
        result_drafts: self.roadmap.kept_results(),
        saved: None,
        next_request: call + 1,
      },
    },
    [
      FocusElementId(roadmap_links_title_id),
      Call(
        ReadMilestoneWork(call, {
          workspace: target.workspace,
          milestone_id: target.id,
        }),
      ),
    ],
  )
}

///|
/// The unfinished results, with the one of the open form. A result with no text
/// has nothing to keep.
fn RoadmapState::kept_results(
  self : RoadmapState,
) -> ReadOnlyArray[(MilestoneRef, ResultDraft)] {
  guard self.form is Some((owner, Result(draft))) &&
    !draft.summary.trim().is_empty() else {
    return self.result_drafts
  }
  let kept = self.result_drafts.iter().filter(item => item.0 != owner).collect()
  kept.push((owner, draft))
  ReadOnlyArray::from_array(kept)
}

///|
/// The result that the person started to write for this milestone, or an empty
/// one.
fn RoadmapState::result_draft(
  self : RoadmapState,
  target : MilestoneRef,
) -> ResultDraft {
  match self.kept_results().iter().find_first(item => item.0 == target) {
    Some((_, draft)) => draft
    None => { status: Achieved, summary: "", problem: None, }
  }
}

///|
/// Saves the selection of the panel for links in one step.
fn Model::save_links(self : Model) -> (Model, Array[Effect]) {
  guard !self.roadmap.is_saving() &&
    self.roadmap.form is Some((target, Links(draft))) &&
    draft.work is Ready(work) else {
    return (self, [])
  }
  let (added, removed) = draft.counts()
  guard added + removed > 0 else { return (self, []) }
  let refuse = (problem : String) => {
    (self.with_roadmap_form(Links({ ..draft, problem: Some(problem), })), [])
  }
  let rationale = @app.WireRationale(draft.why) catch {
    _ =>
      return refuse(
        "Say in one sentence why this work is part of the milestone.",
      )
  }
  let new_campaign : @app.WireDiscoveryTitle? = match draft.campaign_title() {
    None => None
    Some(title) =>
      Some(@app.WireDiscoveryTitle(title)) catch {
        _ => return refuse("The title of a campaign can have 160 characters.")
      }
  }
  let remove : Array[@app.WireLinkId] = []
  for item in work.candidates {
    if draft.cleared.contains(item.entity) {
      for link in item.links {
        remove.push(link)
      }
    }
  }
  self.change_links(target, FromForm, {
    workspace: target.workspace,
    milestone_id: target.id,
    add: draft.picked,
    remove: ReadOnlyArray::from_array(remove),
    new_campaign,
    rationale,
  })
}

///|
/// The change that puts the links back as they were.
fn undo_request(
  target : MilestoneRef,
  change : @app.MilestoneWorkChange,
) -> @app.ChangeMilestoneWorkRequest? {
  Some({
    workspace: target.workspace,
    milestone_id: target.id,
    add: change.removed,
    remove: change.added,
    new_campaign: None,
    rationale: @app.WireRationale("Undo of the change before this one."),
  }) catch {
    _ => None
  }
}

///|
/// The rationale for a link that an agent suggested. A long reason is cut, so
/// that the text that says who suggested it always fits.
fn suggestion_rationale(reason : String) -> @app.WireRationale? {
  let words = "An agent suggested this link."
  let chars = reason.trim().to_owned().to_array()
  let reason = if chars.length() > 900 {
    String::from_array(chars[:900]) + "…"
  } else {
    String::from_array(chars)
  }
  Some(@app.WireRationale("\{reason} \{words}")) catch {
    _ => Some(@app.WireRationale(words)) catch { _ => None }
  }
}

///|
/// The text for a number of links, such as `2 links added, 1 link removed.`
pub fn SavedLinks::summary(self : SavedLinks) -> String {
  let parts : Array[String] = []
  let added = self.change.added.length()
  let removed = self.change.removed.length()
  if added > 0 {
    parts.push("\{@ui.count_text(added, "link", "links")} added")
  }
  if removed > 0 {
    parts.push("\{@ui.count_text(removed, "link", "links")} removed")
  }
  if self.undone {
    "The links are as they were before."
  } else if parts.is_empty() {
    "The links were like this already."
  } else {
    parts.join(", ") + "."
  }
}

///|
/// The focus after a saved change. The reply can come when the person is on a
/// different page, and then the focus stays where it is.
fn Model::focus_in_milestone(
  self : Model,
  target : MilestoneRef,
  id : String,
) -> Effect {
  if self.delivery_planning() &&
    self.roadmap.milestones_tab &&
    self.roadmap.milestone == Some(target.document) &&
    self.active_workspace_ref() == Some(target.workspace) {
    FocusElementId(id)
  } else {
    KeepFocus
  }
}

///|
/// The reply to a change of links.
fn Model::links_changed(
  self : Model,
  target : MilestoneRef,
  origin : LinkChangeOrigin,
  change : @app.MilestoneWorkChange,
) -> (Model, Array[Effect]) {
  let state = { ..self.roadmap, write: None, }
  let (state, focus) : (RoadmapState, Array[Effect]) = match origin {
    FromForm =>
      (
        {
          ..state,
          form: None,
          saved: Some({ target, change, undone: false, problem: None, }),
        },
        [self.focus_in_milestone(target, roadmap_undo_id)],
      )
    FromUndo =>
      (
        {
          ..state,
          saved: Some({ target, change, undone: true, problem: None, }),
        },
        [self.focus_in_milestone(target, roadmap_link_button_id)],
      )
    FromSuggestion(key) =>
      (
        state.with_suggestion(key, Linked(target, change, None)),
        [FocusElementId(key.control_id())],
      )
    FromSuggestionUndo(key) =>
      (state.with_suggestion(key, Offered), [FocusElementId(key.control_id())])
  }
  // A link goes to the private records, so the view shows these.
  let next = { ..self, roadmap: { ..state, scope: Private, }, }
  let (next, calls) = match next.active_workspace_ref() {
    Some(active) if active == target.workspace => next.refresh_planning()
    _ => (next, [])
  }
  (next, [..calls, ..focus])
}

///|
/// The text for a call that failed before the reply.
fn failed_write_text(reason : String) -> String {
  "The change got no answer: \{reason} Select Refresh to see if it was saved, and then try again."
}

///|
/// The transition for one message of the `Roadmap` view.
fn step_roadmap(model : Model, msg : RoadmapMsg) -> (Model, Array[Effect]) {
  let state = model.roadmap
  match msg {
    Mapping(event) => model.step_mapping(event)
    DeliveryTabChosen(tab) => model.select_delivery_tab(tab)
    ProjectChosen(project) => model.choose_delivery_project(project)
    ShowMilestone(workspace, name, roadmap~) =>
      model.show_delivery_milestone(workspace, name, roadmap~)
    ShowOnRoadmap(workspace, roadmap, name) =>
      step_roadmap(
        {
          ..model,
          roadmap: {
            ..state,
            selected_workspace: Some(workspace),
            roadmap: Some(roadmap),
            milestone: Some(name),
          },
        },
        RoadmapReturned,
      )
    ShowDocument(workspace, document) =>
      model.show_delivery_document(workspace, document)
    FilterWork(work_filter) =>
      ({ ..model, roadmap: { ..state, work_filter, }, }, [])
    RoadmapOpened(name) =>
      (
        {
          ..model,
          roadmap: { ..state, roadmap: Some(name), milestone: None, },
        },
        [FocusElementId(main_title_id)],
      )
    MilestoneOpened(name, roadmap~) =>
      (
        {
          ..model,
          roadmap: {
            ..state,
            milestones_tab: true,
            selected_workspace: model.active_workspace_ref(),
            roadmap: match roadmap {
              Some(_) => roadmap
              None => state.roadmap
            },
            milestone: Some(name),
          },
        },
        [FocusElementId(main_title_id)],
      )
    RoadmapReturned if state.selected_workspace is Some(workspace) &&
      state.roadmap is Some(roadmap) &&
      state.milestone is Some(name) => {
      let id = delivery_milestone_row_id(workspace, roadmap, name)
      let next = { ..model, roadmap: { ..state, milestones_tab: false, }, }
      (
        { ..next, history: next.history.push(next.nav_target()), },
        [FocusElementId(id), ShowElement(id)],
      )
    }
    RoadmapReturned =>
      match state.milestone {
        None => (model, [])
        Some(name) =>
          (
            { ..model, roadmap: { ..state, milestone: None, }, },
            [FocusElementId(roadmap_milestone_row_id(name))],
          )
      }
    ScopeChosen(scope) => {
      let next = { ..model, roadmap: { ..state, scope, }, }
      if scope == state.scope {
        (next, [])
      } else {
        next.refresh_delivery()
      }
    }
    FilterTyped(query) => ({ ..model, roadmap: { ..state, query, }, }, [])
    RefreshRequested => model.read_delivery(force=true, which=Every)
    LinksOpened(name) => model.open_links(name)
    ResultOpened =>
      match
        model
        .planning_report()
        .bind(report => model.open_milestone(report))
        .bind(milestone => model.milestone_ref(milestone)) {
        Some(target) if !state.is_saving() =>
          (
            {
              ..model,
              roadmap: {
                ..state,
                form: Some((target, Result(state.result_draft(target)))),
                result_drafts: state
                .kept_results()
                .filter(item => item.0 != target),
              },
            },
            [FocusElementId(roadmap_result_first_id)],
          )
        _ => (model, [])
      }
    FormClosed => {
      guard !state.is_saving() else { return (model, []) }
      let focus = match state.form {
        Some((_, Result(_))) => roadmap_result_button_id
        _ => roadmap_link_button_id
      }
      ({ ..model, roadmap: { ..state, form: None, }, }, [FocusElementId(focus)])
    }
    WorkSearchTyped(query) =>
      model.with_link_draft(draft => { ..draft, query, })
    WorkToggled(item) =>
      model.with_link_draft(draft => {
        if item.is_linked() {
          { ..draft, cleared: toggled(draft.cleared, item.entity), }
        } else {
          { ..draft, picked: toggled(draft.picked, item.entity), }
        }
      })
    CampaignOpened(open) => {
      let (next, _) = model.with_link_draft(draft => {
        ..draft,
        campaign: if open {
          Some("")
        } else {
          None
        },
      })
      (
        next,
        [
          FocusElementId(
            if open {
              roadmap_campaign_id
            } else {
              roadmap_work_search_id
            },
          ),
        ],
      )
    }
    CampaignTyped(title) =>
      model.with_link_draft(draft => { ..draft, campaign: Some(title), })
    WhyTyped(why) => model.with_link_draft(draft => { ..draft, why, })
    LinksSaved => model.save_links()
    LinksUndone =>
      match state.saved {
        Some(saved) if !saved.undone &&
          undo_request(saved.target, saved.change) is Some(request) =>
          model.change_links(saved.target, FromUndo, request)
        _ => (model, [])
      }
    ResultStatusChosen(status) =>
      model.with_result_draft(draft => { ..draft, status, })
    ResultSummaryTyped(summary) =>
      model.with_result_draft(draft => { ..draft, summary, })
    ResultSaved => model.save_result()
    AgentAsked => model.ask_agent_for_links()
    SuggestionAccepted(key, milestone_id, suggestion) => {
      guard !state.is_saving() &&
        model.connection is Connected &&
        model.active_workspace_ref() is Some(workspace) &&
        suggestion_rationale(suggestion.reason) is Some(rationale) else {
        return (model, [])
      }
      let target : MilestoneRef = {
        workspace,
        document: match model.milestone_with_id(milestone_id) {
          Some(milestone) => milestone.document.name
          None => ""
        },
        id: milestone_id,
      }
      let (next, effects) = model.change_links(target, FromSuggestion(key), {
        workspace,
        milestone_id,
        add: [suggestion.work.entity],
        remove: [],
        new_campaign: None,
        rationale,
      })
      ({ ..next, roadmap: next.roadmap.with_suggestion(key, Saving), }, effects)
    }
    SuggestionDismissed(key) =>
      ({ ..model, roadmap: state.with_suggestion(key, Dismissed), }, [])
    SuggestionReopened(key) =>
      ({ ..model, roadmap: state.with_suggestion(key, Offered), }, [])
    SuggestionUndone(key) =>
      match state.suggestion(key) {
        Linked(target, change, _) if undo_request(target, change)
          is Some(request) =>
          model.change_links(target, FromSuggestionUndo(key), request)
        _ => (model, [])
      }
    PlanningListed(workspace, scope, request, reply) => {
      let latest = state.reads
        .iter()
        .find_first(read => {
          read.workspace == workspace &&
          read.scope == scope &&
          read.request == request
        })
      guard latest is Some(previous) else { return (model, []) }
      let load : PlanningLoad = match reply {
        Ok(planning) => Ready(planning)
        Err(reason) => Failed(reason)
      }
      let next = { ..model, roadmap: state.with_read({ ..previous, load, }), }
      if load is Ready(Available(report)) &&
        report.scope is Private &&
        report.ledger is Unread(fault=Damaged, ..) &&
        next.ledger_repair.check_of(report.workspace.project) is Some(check) &&
        check.fault is None &&
        next.ledger_repair.discrepancy_retry_count(report.workspace.project) < 2 {
        let bumped = {
          ..next,
          ledger_repair: next.ledger_repair.bump_discrepancy_retry(
            report.workspace.project,
          ),
        }
        return bumped.ensure_planning(
          report.workspace.project,
          report.workspace.workspace,
          force=true,
        )
      }
      // New counts replace the control that had the focus after an undo or
      // after confirming a repair from a cold Today session.
      let multiple_reports = next.delivery_reports().length() > 1
      let focus : Effect = if state.saved is Some({ undone: true, .. }) {
        KeepFocusOn(MilestoneLinkButton)
      } else if load is Ready(Available(report)) &&
        report.scope is Private &&
        report.ledger is Read(..) &&
        (match next.ledger_repair.banner {
          Some(ManualRepaired(project~, undone=false, ..)) =>
            project == report.workspace.project
          _ => false
        }) {
        FocusElementId(ledger_repair_undo_btn_id)
      } else if load is Ready(Available(report)) &&
        report.scope is Private &&
        report.ledger is Unread(fault=Damaged, ..) &&
        (match next.ledger_repair.banner {
          Some(ManualRepaired(project~, undone=true, ..))
          | Some(AutoUndone(project~)) => project == report.workspace.project
          _ => false
        }) {
        FocusElementId(
          ledger_repair_open_btn_id_for(
            report.workspace.project,
            multiple=multiple_reports,
          ),
        )
      } else {
        KeepFocus
      }
      if load is Ready(Available(report)) &&
        previous.refresh is Some(which) &&
        next.delivery_planning() &&
        report.milestones.iter().any(m => !m.counterparts.is_empty()) &&
        next.delivery_reports().iter().any(r => r.workspace == report.workspace) {
        let read = { ..previous, load, refreshing: true, refresh: None, }
        return (
          { ..next, roadmap: state.with_read(read), },
          [
            focus,
            Call(
              RefreshMapped(request, { workspace: report.workspace, which, }),
            ),
          ],
        )
      }
      (next, [focus])
    }
    WorkListed(call, reply) =>
      match state.form {
        Some((_, Links(draft))) if draft.request == call => {
          let work : WorkLoadState = match reply {
            Ok(Ready(work)) => Ready(work)
            Ok(Unavailable(reason)) | Err(reason) => Unavailable(reason)
          }
          // The search field is on the page only now, so it takes the focus here.
          let focus : Array[Effect] = if work is Ready(_) {
            [FocusElementId(roadmap_work_search_id)]
          } else {
            []
          }
          (model.with_roadmap_form(Links({ ..draft, work, })), focus)
        }
        _ => (model, [])
      }
    LinksChanged(call, reply) =>
      match state.write {
        Some(ChangingLinks(expected, target, origin)) if expected == call =>
          match reply {
            Ok(Changed(change)) => model.links_changed(target, origin, change)
            Ok(Refused(reason)) => model.write_failed(reason)
            Err(reason) => model.write_failed(failed_write_text(reason))
          }
        _ => (model, [])
      }
    ResultRecorded(call, reply) =>
      match state.write {
        Some(RecordingResult(expected, target)) if expected == call =>
          match reply {
            Ok(Recorded(_)) => {
              let is_open = state.form is Some((owner, Result(_))) &&
                owner == target
              let next = {
                ..model,
                roadmap: {
                  ..state,
                  write: None,
                  form: if is_open {
                    None
                  } else {
                    state.form
                  },
                  scope: Private,
                },
              }
              let (next, calls) = if next.active_workspace_ref() ==
                Some(target.workspace) {
                next.refresh_planning()
              } else {
                (next, [])
              }
              // The person can be on a different page when the reply comes.
              (next, [..calls, model.focus_in_milestone(target, main_title_id)])
            }
            Ok(Refused(reason)) => model.write_failed(reason)
            Err(reason) => model.write_failed(failed_write_text(reason))
          }
        _ => (model, [])
      }
  }
}

///|
/// Records the result of the form.
fn Model::save_result(self : Model) -> (Model, Array[Effect]) {
  guard self.connection is Connected &&
    !self.roadmap.is_saving() &&
    self.roadmap.form is Some((target, Result(draft))) else {
    return (self, [])
  }
  let refuse = (problem : String) => {
    (self.with_roadmap_form(Result({ ..draft, problem: Some(problem), })), [])
  }
  guard !draft.summary.trim().is_empty() else {
    return refuse("Say how you checked the conditions.")
  }
  let summary = @app.WireRationale(draft.summary) catch {
    _ => return refuse("The text can have 1024 characters.")
  }
  let call = self.roadmap.next_request
  (
    {
      ..self,
      roadmap: {
        ..self.roadmap,
        next_request: call + 1,
        write: Some(RecordingResult(call, target)),
      },
    },
    [
      Call(
        RecordMilestoneResult(call, {
          workspace: target.workspace,
          milestone_id: target.id,
          status: draft.status,
          summary,
        }),
      ),
    ],
  )
}

///|
/// Opens the agent with the open milestone. The server gives it the milestone and
/// the list of work before each answer.
fn Model::ask_agent_for_links(self : Model) -> (Model, Array[Effect]) {
  guard self.planning_report() is Some(report) &&
    self.open_milestone(report) is Some(milestone) &&
    self.milestone_ref(milestone) is Some(target) else {
    return (self, [])
  }
  self.open_agent_composer(
    action=LinkWork,
    target=Some(
      ResourceTarget(
        workspace_id=target.workspace.workspace.to_string(),
        resource_id="milestone:\{target.id.to_string()}",
      ),
    ),
    target_label=Some(milestone.document.title),
    prompt="Find the work that moves this milestone and is not linked to it yet.",
    return_focus_id=Some(roadmap_agent_button_id),
  )
}

///|
let month_names : ReadOnlyArray[String] = [
  "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec",
]

///|
/// An ISO date or month for a person: `15 Feb 2027` or `Feb 2027`. A different
/// text stays as it is.
pub fn plan_date_text(iso : String) -> String {
  let parts = iso.trim().split("-").collect()
  fn month(text : StringView) -> String? {
    let number = @string.parse_int(text) catch { _ => return None }
    month_names.get(number - 1)
  }
  match parts {
    [year, at] => if month(at) is Some(name) { "\{name} \{year}" } else { iso }
    [year, at, day] =>
      if month(at) is Some(name) {
        let day = day.strip_prefix("0").unwrap_or(day)
        "\{day} \{name} \{year}"
      } else {
        iso
      }
    _ => iso
  }
}

///|
/// The day of a time in UTC, such as `16 Dec 2026`.
pub fn utc_day_text(at : @app.UnixMillis) -> String {
  // The civil calendar from the number of days, with the year starting in March.
  let days = at.to_int64() / 86_400_000L + 719_468L
  let era = days / 146_097L
  let of_era = days - era * 146_097L
  let year = (of_era - of_era / 1460L + of_era / 36_524L - of_era / 146_096L) /
    365L
  let of_year = of_era - (365L * year + year / 4L - year / 100L)
  let month = (5L * of_year + 2L) / 153L
  let day = of_year - (153L * month + 2L) / 5L + 1L
  let civil = if month < 10L { month + 3L } else { month - 9L }
  let year = year + era * 400L + (if civil <= 2L { 1L } else { 0L })
  "\{day} \{month_names[(civil - 1L).to_int()]} \{year}"
}

///|
/// The name of a person or a tool from the ledger, without the prefix that says
/// that it is a person.
pub fn producer_text(producer : String) -> String {
  match producer.strip_prefix("human:") {
    Some("local") => "you on this machine"
    Some(name) => name.to_owned()
    None => producer
  }
}

///|
/// The word for a status on the page. It starts with a capital letter, and the
/// label of the contract does not.
pub fn milestone_status_text(status : @app.MilestoneStatus) -> String {
  match status {
    Open => "Open"
    Overdue => "Overdue"
    Reached => "Reached"
    Unknown => "Unknown"
  }
}
