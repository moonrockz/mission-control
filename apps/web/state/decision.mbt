// Pure state management for Delivery -> Review `Delivery checks` (`Results`,
// `Repeated code`, and `Compare source`), guarded by per-workspace request
// epochs so stale `read_workspace_decision` replies are ignored (Wave 7 Task 3.1).

///|
/// Active sub-tab inside Delivery -> Review `Delivery checks`.
#derive(Eq, Debug)
pub(all) enum DecisionSubTab {
  Results
  RepeatedCode
  CompareSource
}

///|
pub fn DecisionSubTab::all() -> ReadOnlyArray[DecisionSubTab] {
  [Results, RepeatedCode, CompareSource]
}

///|
pub fn DecisionSubTab::key(self : DecisionSubTab) -> String {
  match self {
    Results => "results"
    RepeatedCode => "repeated"
    CompareSource => "compare"
  }
}

///|
pub fn DecisionSubTab::label(self : DecisionSubTab) -> String {
  match self {
    Results => "Results"
    RepeatedCode => "Repeated code"
    CompareSource => "Compare source"
  }
}

///|
pub fn DecisionSubTab::tab_id(self : DecisionSubTab) -> String {
  "mc-decision-tab-\{self.key()}"
}

///|
/// The title of `Delivery checks`. It takes the focus when the screen opens, so
/// that a screen reader says where the user is.
pub let decision_title_id = "mc-delivery-checks-title"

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
/// Consolidated state for Delivery -> Review `Delivery checks`.
/// Loads, request epochs, selected intent item, and selected DRY finding are
/// all keyed per workspace so late replies from another workspace never
/// overwrite the active workspace's selection.
#derive(Eq, Debug)
pub(all) struct DecisionState {
  loads : ReadOnlyArray[(@app.WorkspaceId, DecisionLoad)]
  epochs : ReadOnlyArray[(@app.WorkspaceId, Int32)]
  sub_tab : DecisionSubTab
  selected_items : ReadOnlyArray[(@app.WorkspaceId, String)]
  selected_findings : ReadOnlyArray[(@app.WorkspaceId, String)]
  /// The user opened the screen from a document of the Review reader, so the
  /// screen shows the change of that document and a way back to it.
  from_document : Bool
}

///|
pub fn DecisionState::initial() -> DecisionState {
  {
    loads: [],
    epochs: [],
    sub_tab: Results,
    selected_items: [],
    selected_findings: [],
    from_document: false,
  }
}

///|
fn lookup_ws_string(
  entries : ReadOnlyArray[(@app.WorkspaceId, String)],
  ws : @app.WorkspaceId,
) -> String? {
  for entry in entries {
    if entry.0 == ws {
      return Some(entry.1)
    }
  }
  None
}

///|
fn upsert_ws_string(
  entries : ReadOnlyArray[(@app.WorkspaceId, String)],
  ws : @app.WorkspaceId,
  value : String?,
) -> ReadOnlyArray[(@app.WorkspaceId, String)] {
  let out : Array[(@app.WorkspaceId, String)] = []
  let mut replaced = false
  for entry in entries {
    if entry.0 == ws {
      if value is Some(v) {
        out.push((ws, v))
      }
      replaced = true
    } else {
      out.push(entry)
    }
  }
  if !replaced {
    if value is Some(v) {
      out.push((ws, v))
    }
  }
  ReadOnlyArray::from_array(out)
}

///|
pub fn Model::selected_decision_item_slug(self : Model) -> String? {
  self
  .active_workspace_id()
  .bind(ws => lookup_ws_string(self.decision.selected_items, ws))
}

///|
pub fn Model::selected_decision_finding_id(self : Model) -> String? {
  self
  .active_workspace_id()
  .bind(ws => lookup_ws_string(self.decision.selected_findings, ws))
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
/// What `Delivery checks` shows the results of.
#derive(Eq, Debug)
pub(all) enum DecisionSubject {
  ChangeResult(@app.ItemDecisionReplay)
  /// The report has no result for the change of the open document.
  NoResult(title~ : String)
  WholeWorkspace
}

///|
pub extend DecisionSubject with Eq::{equal, not_equal}

///|
pub extend DecisionSubject with @debug.Debug::{to_repr}

///|
/// The change of the document from which the user opened `Delivery checks`.
/// A current specification belongs to no change.
fn Model::decision_document_change(self : Model) -> @app.WireIntentItem? {
  guard self.decision.from_document else { None }
  guard self.active_live_intent() is Some(intent) &&
    !self.resolves_current_specs_review(intent) else {
    None
  }
  self.selected_live_intent_item(intent)
}

///|
/// The document from which the user opened `Delivery checks`, for the way back.
pub fn Model::decision_document(self : Model) -> @app.WirePacketDocument? {
  guard self.decision.from_document else { None }
  self.active_live_intent().bind(intent => self.open_review_document(intent))
}

///|
/// The selected change, or the first change when the report does not have it.
/// The change of the open document never gets the result of a different change.
pub fn Model::decision_subject(
  self : Model,
  report : @app.WorkspaceDecisionReport,
) -> DecisionSubject {
  let selected = lookup_ws_string(
    self.decision.selected_items,
    report.workspace,
  )
  let found = selected.bind(target => {
    report.items.iter().find_first(i => i.slug == target || i.item_id == target)
  })
  match (found, self.decision_document_change()) {
    (Some(item), _) => ChangeResult(item)
    (None, Some(change)) if selected == Some(change.slug) =>
      NoResult(title=change.title)
    _ =>
      match report.items.get(0) {
        Some(first) => ChangeResult(first)
        None => WholeWorkspace
      }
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
  match self.selected_decision_finding_id() {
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
  let cur_item = lookup_ws_string(self.decision.selected_items, workspace)
  let next_item = match cur_item {
    Some(target) =>
      match
        report.items
        .iter()
        .find_first(i => i.slug == target || i.item_id == target) {
        Some(matched) => Some(matched.slug)
        None =>
          if self.decision_document_change().map(c => c.slug) == cur_item {
            cur_item
          } else {
            report.items.get(0).map(i => i.slug)
          }
      }
    None => report.items.get(0).map(i => i.slug)
  }
  let cur_finding = lookup_ws_string(self.decision.selected_findings, workspace)
  let next_finding = match report.dry_report {
    Some(dry) =>
      match cur_finding {
        Some(id) if dry.findings.iter().any(f => f.id == id) => Some(id)
        _ => dry.findings.get(0).map(f => f.id)
      }
    None => None
  }
  let loaded = self.decision.with_load(workspace, DecisionReady(seq, report))
  let next_decision = {
    ..loaded,
    selected_items: upsert_ws_string(
      loaded.selected_items,
      workspace,
      next_item,
    ),
    selected_findings: upsert_ws_string(
      loaded.selected_findings,
      workspace,
      next_finding,
    ),
  }
  { ..self, decision: next_decision, }
}

///|
/// Opens `Delivery checks` from Review at `Results`. From a document, it selects
/// the change of the document and reads the results again, because the document
/// can be newer than the last report.
fn Model::open_delivery_checks(
  self : Model,
  project : @app.ProjectId,
  workspace : @app.WorkspaceId,
) -> (Model, Array[Effect]) {
  let from_document = self.review_surface is ReviewReader
  let opened = {
    ..self,
    review_surface: ReviewDecision,
    sidebar_hover: None,
    decision: { ..self.decision, sub_tab: Results, from_document, },
  }
  let opened = match opened.decision_document_change() {
    Some(change) =>
      {
        ..opened,
        decision: opened.decision.with_selected_item(
          workspace,
          Some(change.slug),
        ),
      }
    None => opened
  }
  let (loaded, calls) = opened.ensure_workspace_decision(
    project,
    workspace,
    force=from_document,
  )
  (loaded, [..calls, FocusElementId(decision_title_id)])
}

///|
fn DecisionState::with_selected_item(
  self : DecisionState,
  ws : @app.WorkspaceId,
  slug : String?,
) -> DecisionState {
  { ..self, selected_items: upsert_ws_string(self.selected_items, ws, slug), }
}

///|
fn DecisionState::with_selected_finding(
  self : DecisionState,
  ws : @app.WorkspaceId,
  finding_id : String?,
) -> DecisionState {
  {
    ..self,
    selected_findings: upsert_ws_string(self.selected_findings, ws, finding_id),
  }
}

///|
fn DecisionState::epoch_of(
  self : DecisionState,
  ws : @app.WorkspaceId,
) -> Int32 {
  for entry in self.epochs {
    if entry.0 == ws {
      return entry.1
    }
  }
  0
}

///|
/// Clears any in-flight `DecisionWaiting` loads when the server connection is
/// lost or reset: cold waits are removed so returning to Delivery checks re-fetches,
/// refresh waits restore their last received report so Refresh stays enabled, and
/// each interrupted workspace bumps its epoch so late replies are ignored.
fn DecisionState::clear_in_flight(self : DecisionState) -> DecisionState {
  let next_loads : Array[(@app.WorkspaceId, DecisionLoad)] = []
  let mut next = self
  for pair in self.loads {
    match pair.1 {
      DecisionWaiting(seq, Some(last)) => {
        next_loads.push((pair.0, DecisionReady(seq, last)))
        next = next.with_epoch(pair.0, next.epoch_of(pair.0) + 1)
      }
      DecisionWaiting(_, None) =>
        next = next.with_epoch(pair.0, next.epoch_of(pair.0) + 1)
      DecisionReady(_, _) | DecisionFailed(_, _, _) => next_loads.push(pair)
    }
  }
  { ..next, loads: ReadOnlyArray::from_array(next_loads), }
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
