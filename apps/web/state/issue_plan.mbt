///|
/// A private link is scoped to the workspace and verified issue node.
#derive(Eq, Debug)
pub struct SavedIssue {
  target : @app.WorkspaceRef
  issue : @app.IssueSnapshot
  row : @app.IssuePlanRow
}

///|
/// Preserve the same selection through assignment, follow and repository rename.
pub fn SavedIssue::key(self : SavedIssue) -> TodayKey {
  Issue(self.target, self.issue.node_id)
}

///|
fn SavedIssue::assigned_by(
  self : SavedIssue,
  ws : @app.WorkspaceId,
  item : @app.WorkItem,
) -> Bool {
  self.target.workspace == ws &&
  item.source_kind is GitHub &&
  item.kind is Issue &&
  item.github_node == Some(self.issue.node_id)
}

///|
/// Selection includes Following but action counts exclude it.
pub fn TodayFacts::selection(self : TodayFacts) -> TodayKey? {
  match self.selected_follow {
    Some(issue) => Some(issue.key())
    None => self.selected_action.map(a => a.key())
  }
}

///|
/// Return the workspace choices visible in the current scope.
pub fn Model::issue_workspaces(
  self : Model,
) -> Array[(@app.WorkspaceRef, String)] {
  let out = []
  for project in self.activity_projects() {
    if self.strip is Home &&
      (
        (self.today_project is Some(id) && id != project.id) ||
        (self.discovery is Some(id) && id != project.id)
      ) {
      continue
    }
    if self.workspace_load(project.id) is Some(Ready(Populated(set))) {
      for ws in set.workspaces() {
        let target : @app.WorkspaceRef = {
          project: project.id,
          workspace: ws.id,
        }
        out.push((target, "\{project.title} / \{ws.name}"))
      }
    }
  }
  out
}

///|
/// The current issue page occupies an existing perspective.
#derive(Eq, Debug)
pub(all) enum IssuePage {
  Intake
  Proposal
  IntentDraft
  Compare
  Evidence
}

///|
fn IssuePage::perspective(self : IssuePage) -> Perspective {
  match self {
    Intake | Proposal => Plan
    IntentDraft | Compare => Knowledge
    Evidence => Build
  }
}

///|
/// Each field contains unparsed text until the user previews a change.
#derive(Eq, Debug)
pub(all) enum IssueField {
  Url
  Slug
  Why
  Changes
  Examples
  Questions
  Purpose
  Scope
  Bundle
  Producer
  Evidence
  Checks
  Candidate
  Excerpt
  Answer
}

///|
/// User decisions. Only Confirm can commit a preview.
#derive(Eq, Debug)
pub(all) enum IssueEvent {
  Start(@app.WorkspaceRef)
  InspectWork(@app.WorkspaceRef, String, String)
  Visit(SavedIssue, IssuePage)
  VisitAssist(SavedIssue)
  Page(IssuePage)
  Today
  Leave
  Edit(IssueField, String)
  Existing(Bool)
  Inspect
  Refresh
  Track(IssuePage)
  Follow(Bool)
  Preview
  RecordReview
  Handoff
  Confirm
  Back
  Assist(@app.IssueDecision)
  ChooseExcerpt
  ShowSources
  Preferences
  Returned(String)
  ReadReturn
  Ask
  Select(Int32)
  Revise(Int32, String)
  AnswerScope
  Apply
  EndAssist
  Reply(Int32, @app.WorkspaceRef, Result[@app.IssuePlanReply, String])
  MarkReady
}

///|
/// A preview freezes the exact edit and the stamp of the selection.
#derive(Eq, Debug)
pub struct IssuePreview {
  edit : @app.IssueEdit
  text : String
  stamp : String
}

///|
/// An unsaved local draft. It never goes into history or browser storage.
#derive(Eq, Debug)
pub struct IssuePlan {
  target : @app.WorkspaceRef
  page : IssuePage
  url : String
  expected_node : String?
  row : @app.IssuePlanRow?
  retry : @app.WorkItemRef?
  candidates : ReadOnlyArray[String]
  bundles : ReadOnlyArray[String]
  existing : Bool
  candidate : String
  proposal : @app.IssueProposal
  intent : @app.IssueImport
  evidence : String
  checks : String
  preview : IssuePreview?
  assist : IssueAssist
  pending : (Int32, @app.IssuePlanAction)?
  notice : String?
  problem : String?
}

///|
fn IssuePlan::initial(target : @app.WorkspaceRef) -> IssuePlan {
  {
    target,
    page: Intake,
    row: None,
    retry: None,
    candidates: [],
    bundles: [],
    url: "",
    expected_node: None,
    existing: false,
    candidate: "",
    proposal: { slug: "", why: "", changes: "", examples: "", questions: "", },
    intent: {
      bundle: "",
      purpose: "",
      scope: "",
      producer: "",
      comparison: "",
    },
    evidence: "",
    checks: "",
    preview: None,
    assist: Closed,
    pending: None,
    notice: None,
    problem: None,
  }
}

///|
#derive(Eq, Debug)
priv struct IssueList {
  target : @app.WorkspaceRef
  epoch : Int32
  saved : ReadOnlyArray[SavedIssue]
  problem : String?
}

///|
/// Keep list requests independent from the editor and from each other.
#derive(Eq, Debug)
pub struct IssueDesk {
  plan : IssuePlan?
  priv lists : ReadOnlyArray[IssueList]
  priv drafts : ReadOnlyArray[IssueDraft]
  priv epoch : Int32
}

///|
fn IssueDesk::initial() -> IssueDesk {
  { plan: None, lists: [], drafts: [], epoch: 0, }
}

///|
fn IssueDesk::with_list(self : IssueDesk, list : IssueList) -> IssueDesk {
  let other = self.lists.filter(l => l.target != list.target)
  { ..self, lists: ReadOnlyArray::from_array([..other, list]), }
}

///|
/// Publish a confirmed follow immediately, before the background refresh.
fn IssueDesk::remember(self : IssueDesk, issue : SavedIssue) -> IssueDesk {
  if issue.row.work.id is None {
    return self
  }
  let target = issue.target
  let others = self.lists
    .iter()
    .find_first(list => list.target == target)
    .map(list => {
      list.saved.filter(other => other.issue.node_id != issue.issue.node_id)
    })
    .unwrap_or([])
  self.with_list({
    target,
    epoch: 0,
    saved: ReadOnlyArray::from_array([..others, issue]),
    problem: None,
  })
}

///|
/// The saved issues that still belong to a visible project.
pub fn IssueDesk::saved_for(
  self : IssueDesk,
  id : @app.ProjectId,
) -> Array[SavedIssue] {
  let out = []
  for list in self.lists {
    if list.target.project == id {
      for issue in list.saved {
        out.push(issue)
      }
    }
  }
  out
}

///|
/// Explain when the server cannot confirm access to local links.
pub fn IssueDesk::problem(
  self : IssueDesk,
  target : @app.WorkspaceRef,
) -> String? {
  self.lists.iter().find_first(l => l.target == target).bind(l => l.problem)
}

///|
fn Model::list_issues(
  self : Model,
  target : @app.WorkspaceRef,
) -> (Model, Effect) {
  let epoch = self.issues.epoch + 1
  let previous = self.issues.lists.iter().find_first(l => l.target == target)
  let issues = self.issues.with_list({
    target,
    epoch,
    saved: previous.map(l => l.saved).unwrap_or([]),
    problem: None,
  })
  (
    { ..self, issues: { ..issues, epoch, }, },
    Call(PlanIssue(epoch, { target, action: List, })),
  )
}

///|
fn Model::receive_issues(
  self : Model,
  target : @app.WorkspaceRef,
  epoch : Int32,
  result : Result[@app.IssuePlanReply, String],
) -> Model {
  guard self.issues.lists
    .iter()
    .any(l => l.target == target && l.epoch == epoch) else {
    self
  }
  let saved : Array[SavedIssue] = []
  let problem = match result {
    Err(reason) => Some(reason)
    Ok(reply) => {
      for row in reply.rows {
        if row.work.source is Issue(issue) && row.work.id is Some(_) {
          saved.push({ target, issue, row, })
        }
      }
      reply.notice
    }
  }
  let issues = self.issues.with_list({
    target,
    epoch: 0,
    saved: ReadOnlyArray::from_array(saved),
    problem,
  })
  if issues.plan is Some(plan) &&
    plan.target == target &&
    plan.row is Some(_) &&
    (
      result is Err(_) ||
      (
        plan.row is Some({ work: { id: Some(id), .. }, .. }) &&
        !saved.iter().any(s => s.row.work.id == Some(id))
      )
    ) {
    let blocked = plan.restricted(
      "Access could not be confirmed. Check the workspace and retry.",
    )
    return { ..self, issues: { ..issues, plan: Some(blocked), }, }
  }
  let next = { ..self, issues, }
  if self.today_selection is Some(Work(GitHub, id)) {
    for item in next.today().work_items {
      if item.item.external_id == id && item.issue is Some(issue) {
        return { ..next, today_selection: Some(issue.key()), }
      }
    }
  }
  next
}

///|
fn Model::show_issue(
  self : Model,
  plan : IssuePlan,
  focus~ : Bool = true,
) -> (Model, Array[Effect]) {
  let perspective = plan.page.perspective()
  let next = {
    ..self,
    issues: { ..self.issues.retain_edits(plan), plan: Some(plan), },
    strip: StripItem::of_perspective(perspective),
    roadmap: { ..self.roadmap, planning: false, },
    perspective,
    open_place: WorkspaceRoute(plan.target.project, plan.target.workspace),
    main_surface: PerspectiveSurface,
    live_inspector: LiveInspectorClosed,
    sidebar_hover: None,
    delivery_view: if perspective is Build {
      DeliveryBuild
    } else {
      self.delivery_view
    },
  }
  let history = if self.nav_target() == next.nav_target() {
    self.history
  } else {
    self.history.push(next.nav_target())
  }
  (
    { ..next, history, },
    if focus {
      [FocusElementId("mc-issue-title"), ShowElement("mc-issue-title")]
    } else {
      []
    },
  )
}

///|
fn Model::ask_issue(
  self : Model,
  plan : IssuePlan,
  action : @app.IssuePlanAction,
) -> (Model, Array[Effect]) {
  guard self.connection is Connected else {
    return self.show_issue({
      ..plan,
      problem: Some("Reconnect and inspect the issue again."),
    })
  }
  let epoch = self.issues.epoch + 1
  let (next, fx) = self.show_issue({
    ..plan,
    pending: Some((epoch, action)),
    problem: None,
    notice: None,
  })
  (
    { ..next, issues: { ..next.issues, epoch, }, },
    [..fx, Call(PlanIssue(epoch, { target: plan.target, action, }))],
  )
}

///|
fn Model::sync_issue_plan(
  self : Model,
  before : Model,
  msg : Msg,
  effects : Array[Effect],
) -> (Model, Array[Effect]) {
  let mut issues = self.issues
  if self.settings is Open(_) &&
    before.settings is Closed &&
    issues.plan is Some(plan) &&
    !(plan.assist is Closed) {
    issues = {
      ..issues,
      plan: Some({ ..plan, assist: plan.assist.restart(), pending: None, }),
    }
  }
  if self.chosen_profile != before.chosen_profile || self.is_over() {
    issues = { ..IssueDesk::initial(), epoch: issues.epoch, }
  } else if !(self.connection is Connected) {
    issues = {
      ..issues,
      lists: [],
      plan: issues.plan.map(p => {
        p.restricted(
          "Disconnected. Check the last saved version after reconnecting.",
        )
      }),
    }
  } else if msg
    is (ProjectsListed(_) | WorkspacesListed(_, _) | WorkspacesChanged(_)) {
    issues = {
      ..issues,
      lists: issues.lists.filter(l => {
        self.find(l.target.project) is Some(_) &&
        self.workspace_load(l.target.project) is Some(Ready(Populated(set))) &&
        set.get(l.target.workspace) is Some(_)
      }),
    }
  }
  if issues.plan is Some(plan) &&
    (
      self.active_workspace_ref() != Some(plan.target) ||
      self.strip != StripItem::of_perspective(plan.page.perspective()) ||
      self.perspective != plan.page.perspective() ||
      !(self.main_surface is PerspectiveSurface) ||
      msg
      is (PlanViewChosen(_)
      | ActionChosen(
        SetKnowledgeView(_)
        | SelectStripItem(_)
        | SetPerspective(_)
        | NavigateBack
        | NavigateForward,
      ))
    ) {
    issues = { ..issues, plan: None, }
  }
  let next = { ..self, issues, }
  if before.issues.plan
    is Some({ pending: Some((epoch, Suggest(_, _, stamp))), target, .. }) &&
    !(issues.plan is Some({ pending: Some((current, _)), .. }) &&
    current == epoch) &&
    !(msg is IssuePlan(Reply(seq, _, _)) && seq == epoch) &&
    self.connection is Connected {
    return (
      next,
      [..effects, Call(PlanIssue(epoch, { target, action: Cancel(stamp), }))],
    )
  }
  (next, effects)
}
