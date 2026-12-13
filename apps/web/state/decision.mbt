// Pure state management for Delivery -> Review `Decision & DRY` (`Finding`,
// `Compare source`, and `Scoring rules`), guarded by per-workspace request
// epochs so stale `read_workspace_decision` replies are ignored (Wave 7 Task 3.1).

///|
/// Active sub-tab inside Delivery -> Review `Decision & DRY`.
#derive(Eq, Debug)
pub(all) enum DecisionSubTab {
  Finding
  CompareSource
  ScoringRules
}

///|
pub fn DecisionSubTab::all() -> ReadOnlyArray[DecisionSubTab] {
  [Finding, CompareSource, ScoringRules]
}

///|
pub fn DecisionSubTab::key(self : DecisionSubTab) -> String {
  match self {
    Finding => "finding"
    CompareSource => "compare"
    ScoringRules => "rules"
  }
}

///|
pub fn DecisionSubTab::label(self : DecisionSubTab) -> String {
  match self {
    Finding => "Finding"
    CompareSource => "Compare source"
    ScoringRules => "Scoring rules"
  }
}

///|
pub fn DecisionSubTab::tab_id(self : DecisionSubTab) -> String {
  "mc-decision-tab-\{self.key()}"
}

///|
/// Per-workspace loading state for `read_workspace_decision`, guarded by a
/// monotonic per-workspace sequence number (`DecisionState.epochs`).
#derive(Eq, Debug)
pub(all) enum DecisionLoad {
  DecisionWaiting(Int32, @app.WorkspaceDecisionReport?)
  DecisionReady(Int32, @app.WorkspaceDecisionReport)
  DecisionFailed(Int32, String, @app.WorkspaceDecisionReport?)
}

///|
/// Last received workspace decision report, if any (stays visible across
/// refresh and transient transport failures).
pub fn DecisionLoad::report(
  self : DecisionLoad,
) -> @app.WorkspaceDecisionReport? {
  match self {
    DecisionWaiting(_, last) => last
    DecisionReady(_, report) => Some(report)
    DecisionFailed(_, _, last) => last
  }
}

///|
pub fn DecisionLoad::is_waiting(self : DecisionLoad) -> Bool {
  self is DecisionWaiting(_, _)
}

///|
/// Consolidated state for Delivery -> Review `Decision & DRY`.
#derive(Eq, Debug)
pub(all) struct DecisionState {
  loads : ReadOnlyArray[(@app.WorkspaceId, DecisionLoad)]
  epochs : ReadOnlyArray[(@app.WorkspaceId, Int32)]
  sub_tab : DecisionSubTab
  selected_item_slug : String?
  selected_finding_id : String?
}

///|
pub fn DecisionState::initial() -> DecisionState {
  {
    loads: [],
    epochs: [],
    sub_tab: Finding,
    selected_item_slug: None,
    selected_finding_id: None,
  }
}

///|
pub fn Model::decision_epoch(self : Model, ws : @app.WorkspaceId) -> Int32 {
  for entry in self.decision.epochs {
    if entry.0 == ws {
      return entry.1
    }
  }
  0
}

///|
pub fn Model::decision_load(
  self : Model,
  ws : @app.WorkspaceId,
) -> DecisionLoad? {
  for entry in self.decision.loads {
    if entry.0 == ws {
      return Some(entry.1)
    }
  }
  None
}

///|
pub fn Model::active_decision_load(self : Model) -> DecisionLoad? {
  match self.active_workspace_id() {
    Some(ws) => self.decision_load(ws)
    None => None
  }
}

///|
pub fn Model::active_decision_report(
  self : Model,
) -> @app.WorkspaceDecisionReport? {
  self.active_decision_load().bind(DecisionLoad::report)
}

///|
pub fn Model::active_decision_item(
  self : Model,
  report : @app.WorkspaceDecisionReport,
) -> @app.ItemDecisionReplay? {
  if report.items.is_empty() {
    return None
  }
  match self.decision.selected_item_slug {
    Some(slug) =>
      match report.items.iter().find_first(i => i.slug == slug) {
        Some(found) => Some(found)
        None => Some(report.items[0])
      }
    None => Some(report.items[0])
  }
}

///|
pub fn Model::active_decision_finding(
  self : Model,
  dry : @app.DryDecisionSummary,
) -> @app.DryFindingDetail? {
  if dry.findings.is_empty() {
    return None
  }
  match self.decision.selected_finding_id {
    Some(id) =>
      match dry.findings.iter().find_first(f => f.id == id) {
        Some(found) => Some(found)
        None => Some(dry.findings[0])
      }
    None => Some(dry.findings[0])
  }
}

///|
fn DecisionState::with_epoch(
  self : DecisionState,
  ws : @app.WorkspaceId,
  epoch : Int32,
) -> DecisionState {
  let out : Array[(@app.WorkspaceId, Int32)] = []
  let mut replaced = false
  for entry in self.epochs {
    if entry.0 == ws {
      out.push((ws, epoch))
      replaced = true
    } else {
      out.push(entry)
    }
  }
  if !replaced {
    out.push((ws, epoch))
  }
  { ..self, epochs: ReadOnlyArray::from_array(out), }
}

///|
fn DecisionState::with_load(
  self : DecisionState,
  ws : @app.WorkspaceId,
  load : DecisionLoad,
) -> DecisionState {
  let out : Array[(@app.WorkspaceId, DecisionLoad)] = []
  let mut replaced = false
  for entry in self.loads {
    if entry.0 == ws {
      out.push((ws, load))
      replaced = true
    } else {
      out.push(entry)
    }
  }
  if !replaced {
    out.push((ws, load))
  }
  { ..self, loads: ReadOnlyArray::from_array(out), }
}

///|
/// Ensures `read_workspace_decision` has been requested for `(project, workspace)`
/// without issuing duplicate in-flight calls or retry loops on failure unless
/// `force=true`.
fn Model::ensure_workspace_decision(
  self : Model,
  project : @app.ProjectId,
  workspace : @app.WorkspaceId,
  force~ : Bool = false,
) -> (Model, ReadOnlyArray[Effect]) {
  if !(self.connection is Connected) {
    return (self, [])
  }
  let existing = self.decision_load(workspace)
  if !force {
    match existing {
      Some(DecisionWaiting(_, _))
      | Some(DecisionReady(_, _))
      | Some(DecisionFailed(_, _, _)) => return (self, [])
      None => ()
    }
  }
  let next_seq = self.decision_epoch(workspace) + 1
  let last_report = existing.bind(DecisionLoad::report)
  let next_decision = self.decision
    .with_epoch(workspace, next_seq)
    .with_load(workspace, DecisionWaiting(next_seq, last_report))
  let ws_ref : @app.WorkspaceRef = { project, workspace, }
  (
    { ..self, decision: next_decision, },
    [Call(ReadWorkspaceDecision(ws_ref, next_seq))],
  )
}

///|
fn Model::step_decision_loaded(
  self : Model,
  workspace : @app.WorkspaceId,
  seq : Int32,
  report : @app.WorkspaceDecisionReport,
) -> Model {
  if seq != self.decision_epoch(workspace) {
    return self
  }
  let next_item = match self.decision.selected_item_slug {
    Some(slug) if report.items.iter().any(i => i.slug == slug) => Some(slug)
    _ => report.items.get(0).map(i => i.slug)
  }
  let next_finding = match report.dry_report {
    Some(dry) =>
      match self.decision.selected_finding_id {
        Some(id) if dry.findings.iter().any(f => f.id == id) => Some(id)
        _ => dry.findings.get(0).map(f => f.id)
      }
    None => None
  }
  let next_decision = {
    ..self.decision.with_load(workspace, DecisionReady(seq, report)),
    selected_item_slug: next_item,
    selected_finding_id: next_finding,
  }
  { ..self, decision: next_decision, }
}

///|
fn Model::step_decision_failed(
  self : Model,
  workspace : @app.WorkspaceId,
  seq : Int32,
  message : String,
) -> Model {
  if seq != self.decision_epoch(workspace) {
    return self
  }
  let last = self.decision_load(workspace).bind(DecisionLoad::report)
  let next_decision = self.decision.with_load(
    workspace,
    DecisionFailed(seq, message, last),
  )
  { ..self, decision: next_decision, }
}

///|
pub extend DecisionSubTab with Eq::{equal, not_equal}

///|
pub extend DecisionSubTab with @debug.Debug::{to_repr}

///|
pub extend DecisionLoad with Eq::{equal, not_equal}

///|
pub extend DecisionLoad with @debug.Debug::{to_repr}

///|
pub extend DecisionState with Eq::{equal, not_equal}

///|
pub extend DecisionState with @debug.Debug::{to_repr}
