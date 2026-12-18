// Pure state and transitions for checking, previewing, confirming, and undoing
// private workflow ledger repairs (`repair-ledger-records` Task 4.2, UI-1,
// SAFE-1, AUTO-1). Zero `extern "js"`, zero DOM, zero transport.

///|
/// Element ID of the main heading of the repair screen.
pub let ledger_repair_title_id : String = "mc-rl-title"

///|
/// Element ID of the back link that returns from the repair screen.
pub let ledger_repair_back_id : String = "mc-rl-back"

///|
/// Element ID of the reason input on the repair screen.
pub let ledger_repair_why_id : String = "mc-rl-why"

///|
/// Element ID of the primary confirmation button on the repair screen.
pub let ledger_repair_confirm_id : String = "mc-rl-confirm"

///|
/// Element ID of the cancel button on the repair screen.
pub let ledger_repair_cancel_id : String = "mc-rl-cancel"

///|
/// Element ID of the agent button on the repair screen.
pub let ledger_repair_agent_id : String = "mc-rl-agent"

///|
/// Element ID of the `Repair records` button in the `Roadmap` damage note.
pub let ledger_repair_open_btn_id : String = "mc-rm-repair-open"

///|
/// Project-scoped element ID for the `Repair records` button in `Roadmap`.
/// Keeps `"mc-rm-repair-open"` when only one project report is visible, and
/// scopes by project ID when multiple reports render together so focus
/// restoration always lands on the exact project's button.
pub fn ledger_repair_open_btn_id_for(
  project : @app.ProjectId,
  multiple~ : Bool,
) -> String {
  if multiple {
    "\{ledger_repair_open_btn_id}-\{project.to_string()}"
  } else {
    ledger_repair_open_btn_id
  }
}

///|
/// Element ID of the `Undo` button in the `Roadmap` repaired note.
pub let ledger_repair_undo_btn_id : String = "mc-rm-repair-undo"

///|
/// Element ID of the `Undo` button in the `Roadmap` automatic-repair note.
pub let ledger_repair_auto_undo_btn_id : String = "mc-rm-auto-undo"

///|
/// Element ID of the agent button in the `Roadmap` repaired note.
pub let ledger_repair_roadmap_agent_id : String = "mc-rm-repair-agent"

///|
/// Element ID of the `Repair records` button in `Today`.
pub let today_repair_btn_id : String = "mc-today-repair-ledger"

///|
/// Default marker rationale prefilled in the repair screen.
pub let default_ui_repair_reason : String = "Damaged record"

///|
/// Per-project loading state for `check_ledger_records`.
#derive(Eq, Debug)
pub(all) enum LedgerCheckLoad {
  Loading
  Ready(@app.WireLedgerCheck)
  Failed(String)
}

///|
pub extend LedgerCheckLoad with Eq::{equal, not_equal}

///|
pub extend LedgerCheckLoad with @debug.Debug::{to_repr}

///|
/// Where the user opened the repair screen from, so Cancel and Back return
/// there and restore focus.
#derive(Eq, Debug)
pub(all) enum RepairOrigin {
  FromRoadmap
  FromToday
}

///|
pub extend RepairOrigin with Eq::{equal, not_equal}

///|
pub extend RepairOrigin with @debug.Debug::{to_repr}

///|
/// Loading state for `preview_ledger_repair` on the open repair screen.
#derive(Eq, Debug)
pub(all) enum RepairPreviewLoad {
  PreviewLoading
  PreviewReady(@app.WireLedgerRepairPreview)
  PreviewFailed(String)
}

///|
pub extend RepairPreviewLoad with Eq::{equal, not_equal}

///|
pub extend RepairPreviewLoad with @debug.Debug::{to_repr}

///|
/// Post-repair or post-undo status note shown above the Roadmap plan.
#derive(Eq, Debug)
pub(all) enum RepairBanner {
  ManualRepaired(
    project~ : @app.ProjectId,
    confirmed~ : @app.WireLedgerRepairConfirmed,
    undone~ : Bool,
    problem~ : String?,
  )
  AutoUndone(project~ : @app.ProjectId)
}

///|
pub extend RepairBanner with Eq::{equal, not_equal}

///|
pub extend RepairBanner with @debug.Debug::{to_repr}

///|
/// Confirmation phase of the open `Repair records` screen.
#derive(Eq, Debug)
pub(all) enum RepairConfirmPhase {
  Idle
  Confirming(Int32)
}

///|
pub extend RepairConfirmPhase with Eq::{equal, not_equal}

///|
pub extend RepairConfirmPhase with @debug.Debug::{to_repr}

///|
/// Typed validation error for the repair reason input.
#derive(Eq, Debug)
pub(all) enum RepairReasonError {
  TooLong
}

///|
pub fn RepairReasonError::message(self : RepairReasonError) -> String {
  match self {
    TooLong => "The reason can have at most 1024 characters."
  }
}

///|
/// State of the open `Repair records` screen.
#derive(Eq, Debug)
pub struct RepairScreenState {
  project : @app.ProjectId
  origin : RepairOrigin
  preview : RepairPreviewLoad
  preview_request : Int32
  /// True while a new preview (from changing a choice or the reason) is in
  /// flight; keeps the previous preview painted while disabling confirmation.
  preview_refreshing : Bool
  /// True after a choice or reason edit until a fresh preview succeeds, so a
  /// failed preview refresh never re-enables confirmation of an obsolete digest.
  preview_stale : Bool
  choices : ReadOnlyArray[@app.WireRepairSelection]
  reason : String
  show_links : Bool
  refused_notice : String?
  confirm_phase : RepairConfirmPhase
}

///|
/// Whether a repair confirmation RPC is currently in flight.
pub fn RepairScreenState::is_confirming(self : RepairScreenState) -> Bool {
  self.confirm_phase is Confirming(_)
}

///|
pub extend RepairScreenState with Eq::{equal, not_equal}

///|
pub extend RepairScreenState with @debug.Debug::{to_repr}

///|
/// One in-flight undo request.
#derive(Eq, Debug)
pub struct PendingLedgerUndo {
  call : Int32
  project : @app.ProjectId
  repair_id : @app.WireRepairId
  is_auto : Bool
}

///|
pub extend PendingLedgerUndo with Eq::{equal, not_equal}

///|
pub extend PendingLedgerUndo with @debug.Debug::{to_repr}

///|
/// Identifies one suggestion card rendered inside a `repair-records` turn.
#derive(Eq, Debug)
pub(all) struct RepairSuggestionKey {
  session_id : String
  turn_id : String
  index : Int32
}

///|
pub extend RepairSuggestionKey with Eq::{equal, not_equal}

///|
pub extend RepairSuggestionKey with @debug.Debug::{to_repr}

///|
/// Control DOM ID for a `repair-records` suggestion action button.
pub fn RepairSuggestionKey::control_id(self : RepairSuggestionKey) -> String {
  "mc-rl-sug-\{self.session_id}-\{self.turn_id}-\{self.index}"
}

///|
/// Lifecycle state of one `repair-records` suggestion card.
#derive(Eq, Debug)
pub(all) enum RepairSuggestionStatus {
  Offered
  Saving
  Added(String)
  Failed(String)
}

///|
pub extend RepairSuggestionStatus with Eq::{equal, not_equal}

///|
pub extend RepairSuggestionStatus with @debug.Debug::{to_repr}

///|
/// Pure UI state for private workflow ledger health checks and repairs.
#derive(Eq, Debug)
pub struct LedgerRepairState {
  checks : ReadOnlyArray[(@app.ProjectId, LedgerCheckLoad)]
  /// Latest issued check or push generation per project so older in-flight
  /// `CheckLoaded` responses never overwrite newer `ledger_check_changed` pushes.
  check_generations : ReadOnlyArray[(@app.ProjectId, Int32)]
  /// Bounded retry count for planning-vs-check discrepancy reloads per project.
  discrepancy_retries : ReadOnlyArray[(@app.ProjectId, Int32)]
  screen : RepairScreenState?
  banner : RepairBanner?
  undoing : PendingLedgerUndo?
  auto_undo_problem : (@app.ProjectId, String)?
  /// In-flight `prepare_repair_records_prompt` request ID and project.
  prompt_request : (Int32, @app.ProjectId)?
  prompt_problem : String?
  /// Per-card apply states for `repair-records` agent suggestions.
  suggestions : ReadOnlyArray[(RepairSuggestionKey, RepairSuggestionStatus)]
  applying_suggestion : (Int32, RepairSuggestionKey, @app.ProjectId)?
  next_request : Int32
}

///|
pub extend LedgerRepairState with Eq::{equal, not_equal}

///|
pub extend LedgerRepairState with @debug.Debug::{to_repr}

///|
pub fn LedgerRepairState::initial() -> LedgerRepairState {
  {
    checks: [],
    check_generations: [],
    discrepancy_retries: [],
    screen: None,
    banner: None,
    undoing: None,
    auto_undo_problem: None,
    prompt_request: None,
    prompt_problem: None,
    suggestions: [],
    applying_suggestion: None,
    next_request: 1,
  }
}

///|
/// Messages for private ledger checks, the repair screen, and undo controls.
#derive(Eq, Debug)
pub(all) enum LedgerRepairMsg {
  OpenFromRoadmap(@app.ProjectId)
  OpenFromToday(@app.ProjectId)
  CloseScreen
  OptionChosen(@app.WireRepairTarget, @app.WireRepairDecision)
  ReasonTyped(String)
  ReasonCommitted(String)
  ToggleActiveLinks
  ConfirmRequested
  UndoManualRequested
  UndoAutoRequested(@app.ProjectId, @app.WireRepairId)
  AskAgentRequested(@app.ProjectId)
  AgentPromptLoaded(
    Int32,
    @app.ProjectId,
    @app.WorkspaceRef?,
    Result[@app.PrepareRepairRecordsPromptReply, String],
  )
  SuggestionApplyRequested(RepairSuggestionKey, @app.ProjectId)
  SuggestionApplied(Int32, Result[@app.ApplyRepairSuggestionReply, String])
  CheckLoaded(Int32, @app.ProjectId, Result[@app.LedgerCheckReply, String])
  PreviewLoaded(Int32, Result[@app.LedgerRepairPreviewReply, String])
  ConfirmReplied(Int32, Result[@app.LedgerRepairConfirmReply, String])
  UndoReplied(Int32, Result[@app.LedgerRepairUndoReply, String])
}

///|
pub extend LedgerRepairMsg with Eq::{equal, not_equal}

///|
pub extend LedgerRepairMsg with @debug.Debug::{to_repr}

///|
/// Last loaded check for `project`, if ready.
pub fn LedgerRepairState::check_of(
  self : LedgerRepairState,
  project : @app.ProjectId,
) -> @app.WireLedgerCheck? {
  match self.checks.iter().find_first(pair => pair.0 == project) {
    Some((_, Ready(check))) => Some(check)
    _ => None
  }
}

///|
/// Current apply state for a `repair-records` agent suggestion card.
pub fn LedgerRepairState::suggestion_status(
  self : LedgerRepairState,
  key : RepairSuggestionKey,
) -> RepairSuggestionStatus {
  match self.suggestions.iter().find_first(pair => pair.0 == key) {
    Some((_, status)) => status
    None => Offered
  }
}

///|
fn LedgerRepairState::with_suggestion_status(
  self : LedgerRepairState,
  key : RepairSuggestionKey,
  status : RepairSuggestionStatus,
) -> LedgerRepairState {
  let next = self.suggestions.iter().filter(pair => pair.0 != key).collect()
  next.push((key, status))
  { ..self, suggestions: ReadOnlyArray::from_array(next), }
}

///|
/// Whether a repair suggestion apply RPC is currently in flight.
pub fn LedgerRepairState::is_applying_suggestion(
  self : LedgerRepairState,
) -> Bool {
  self.applying_suggestion is Some(_)
}

///|
/// Loading state for `project`.
pub fn LedgerRepairState::load_of(
  self : LedgerRepairState,
  project : @app.ProjectId,
) -> LedgerCheckLoad? {
  self.checks.iter().find_first(pair => pair.0 == project).map(pair => pair.1)
}

///|
fn LedgerRepairState::with_check_load(
  self : LedgerRepairState,
  project : @app.ProjectId,
  load : LedgerCheckLoad,
) -> LedgerRepairState {
  let next = self.checks.iter().filter(pair => pair.0 != project).collect()
  next.push((project, load))
  { ..self, checks: ReadOnlyArray::from_array(next), }
}

///|
fn LedgerRepairState::check_generation(
  self : LedgerRepairState,
  project : @app.ProjectId,
) -> Int32 {
  self.check_generations
  .iter()
  .find_first(pair => pair.0 == project)
  .map(pair => pair.1)
  .unwrap_or(0)
}

///|
fn LedgerRepairState::with_check_generation(
  self : LedgerRepairState,
  project : @app.ProjectId,
  gen : Int32,
) -> LedgerRepairState {
  let next = self.check_generations
    .iter()
    .filter(pair => pair.0 != project)
    .collect()
  next.push((project, gen))
  { ..self, check_generations: ReadOnlyArray::from_array(next), }
}

///|
fn LedgerRepairState::discrepancy_retry_count(
  self : LedgerRepairState,
  project : @app.ProjectId,
) -> Int32 {
  self.discrepancy_retries
  .iter()
  .find_first(pair => pair.0 == project)
  .map(pair => pair.1)
  .unwrap_or(0)
}

///|
fn LedgerRepairState::bump_discrepancy_retry(
  self : LedgerRepairState,
  project : @app.ProjectId,
) -> LedgerRepairState {
  let count = self.discrepancy_retry_count(project) + 1
  let next = self.discrepancy_retries
    .iter()
    .filter(pair => pair.0 != project)
    .collect()
  next.push((project, count))
  { ..self, discrepancy_retries: ReadOnlyArray::from_array(next), }
}

///|
fn LedgerRepairState::reset_discrepancy_retry(
  self : LedgerRepairState,
  project : @app.ProjectId,
) -> LedgerRepairState {
  let next = self.discrepancy_retries
    .iter()
    .filter(pair => pair.0 != project)
    .collect()
  { ..self, discrepancy_retries: ReadOnlyArray::from_array(next), }
}

///|
/// Counts damaged findings that need a user's decision (excluding
/// `PossiblyNewer` and lossless auto-cleanable items with `fault == None`).
pub fn damaged_finding_count(check : @app.WireLedgerCheck) -> Int32 {
  let mut count : Int32 = 0
  for finding in check.findings {
    if finding.fault is Some(Damaged) {
      count += 1
    }
  }
  count
}

///|
/// Counts findings that are possibly written by a newer version.
pub fn newer_finding_count(check : @app.WireLedgerCheck) -> Int32 {
  let mut count : Int32 = 0
  for finding in check.findings {
    if finding.fault is Some(NewerVersion) {
      count += 1
    }
  }
  count
}

///|
/// Number of items in a preview that will actually change on confirmation
/// (i.e. not `LeaveUnchanged`).
pub fn preview_repaired_item_count(
  preview : @app.WireLedgerRepairPreview,
) -> Int32 {
  let mut count : Int32 = 0
  for item in preview.items {
    if !(item.selected is LeaveUnchanged) {
      count += 1
    }
  }
  count
}

///|
/// Whether the repair screen is currently open on Delivery.
pub fn Model::showing_repair_screen(self : Model) -> Bool {
  self.delivery_planning() && self.ledger_repair.screen is Some(_)
}

///|
/// Resets in-flight repair calls when the server connection drops.
fn LedgerRepairState::on_connection_lost(
  self : LedgerRepairState,
) -> LedgerRepairState {
  let checks = self.checks.iter().filter(pair => !(pair.1 is Loading)).collect()
  let screen = self.screen.map(s => {
    ..s,
    preview_refreshing: false,
    preview_stale: s.preview_stale || s.preview_refreshing,
    confirm_phase: Idle,
    refused_notice: if s.is_confirming() {
      Some(lost_write_text)
    } else {
      s.refused_notice
    },
  })
  let banner = match (self.banner, self.undoing) {
    (Some(ManualRepaired(project~, confirmed~, undone~, ..)), Some(u)) if !u.is_auto =>
      Some(
        ManualRepaired(
          project~,
          confirmed~,
          undone~,
          problem=Some(lost_write_text),
        ),
      )
    _ => self.banner
  }
  let auto_undo_problem = match self.undoing {
    Some(u) if u.is_auto => Some((u.project, lost_write_text))
    _ => self.auto_undo_problem
  }
  let next_suggestions = match self.applying_suggestion {
    Some((_, key, _)) =>
      self.with_suggestion_status(key, Failed(lost_write_text)).suggestions
    None => self.suggestions
  }
  {
    ..self,
    checks: ReadOnlyArray::from_array(checks),
    screen,
    banner,
    undoing: None,
    auto_undo_problem,
    prompt_request: None,
    suggestions: next_suggestions,
    applying_suggestion: None,
  }
}

///|
/// Parses the reason field into a valid `WireRationale`, defaulting empty input
/// to `"Damaged record"`. Returns `Err(TooLong)` only when the text exceeds
/// 1024 chars.
pub fn parse_repair_reason(
  raw : String,
) -> Result[@app.WireRationale, RepairReasonError] {
  let trimmed = raw.trim().to_owned()
  let text = if trimmed.is_empty() { default_ui_repair_reason } else { trimmed }
  Ok(@app.WireRationale(text)) catch {
    _ => Err(TooLong)
  }
}

///|
fn update_choices_reason(
  choices : ReadOnlyArray[@app.WireRepairSelection],
  reason : @app.WireRationale,
) -> ReadOnlyArray[@app.WireRepairSelection] {
  choices.map(sel => {
    match sel.decision {
      SetAside(_) => { ..sel, decision: SetAside(reason~), }
      SetDiscoveryAside(_) => { ..sel, decision: SetDiscoveryAside(reason~), }
      _ => sel
    }
  })
}

///|
fn upsert_repair_choice(
  choices : ReadOnlyArray[@app.WireRepairSelection],
  target : @app.WireRepairTarget,
  decision : @app.WireRepairDecision,
) -> ReadOnlyArray[@app.WireRepairSelection] {
  let mut treat_newer = false
  let next : Array[@app.WireRepairSelection] = []
  for sel in choices {
    if sel.target == target {
      treat_newer = sel.treat_newer_as_damaged
    } else {
      next.push(sel)
    }
  }
  next.push({ target, decision, treat_newer_as_damaged: treat_newer, })
  ReadOnlyArray::from_array(next)
}

///|
/// Ensures private ledger checks are loaded for non-demo projects visible on
/// `Home / Today`, `Delivery / Roadmaps`, or an active `repair-records` agent
/// session on the `Agents` strip/drawer.
fn Model::sync_ledger_checks(
  self : Model,
  before : Model,
  msg : Msg,
) -> (Model, Array[Effect]) {
  guard self.connection is Connected &&
    self.page_visibility is PageVisible &&
    self.settings is Closed else {
    return (self, [])
  }
  let agent_repair_project : @app.ProjectId? = if self.strip is Agents ||
    self.agents.open {
    match
      self.agents.selected_session_id.bind(id => self.agents.record_of(id)) {
      Some(rec) if rec.summary.action_id == "repair-records" => {
        let mut found_proj : @app.ProjectId? = None
        for turn in rec.turns {
          if turn.structured_output is Some(json) {
            let parsed : Result[@app.RepairRecordsSuggestions, Error] = Ok(
              @json.from_json(json),
            ) catch {
              err => Err(err)
            }
            if parsed is Ok(s) {
              found_proj = Some(s.project)
              break
            }
          }
        }
        found_proj
      }
      _ => None
    }
  } else {
    None
  }
  let visible = self.home_visible() ||
    self.delivery_planning() ||
    agent_repair_project is Some(_)
  guard visible else { return (self, []) }
  let revisit = msg is ConnectionChanged(Connected) ||
    (
      msg is PageVisibilityChanged(PageVisible) &&
      before.page_visibility is PageHidden
    ) ||
    msg is Roadmap(RefreshRequested)
  let mut state = self.ledger_repair
  let effects : Array[Effect] = []
  let projects = if self.delivery_planning() {
    self.delivery_projects().iter().collect()
  } else if self.home_visible() {
    self.activity_projects().iter().collect()
  } else {
    []
  }
  if agent_repair_project is Some(pid) && !projects.iter().any(p => p.id == pid) {
    if self.projects.unwrap_or([]).iter().find_first(p => p.id == pid)
      is Some(summary) {
      projects.push(summary)
    }
  }
  for project in projects {
    if project.demo {
      continue
    }
    let current = state.load_of(project.id)
    let should_read = match current {
      None => true
      Some(Loading) => false
      Some(Failed(_)) => revisit
      Some(Ready(_)) => revisit
    }
    if should_read {
      let gen = state.next_request
      state = {
        ..state
        .with_check_load(project.id, Loading)
        .with_check_generation(project.id, gen),
        next_request: gen + 1,
      }
      effects.push(Call(CheckLedgerRecords(gen, project.id)))
    }
  }
  ({ ..self, ledger_repair: state, }, effects)
}

///|
/// Handles live `ledger_check_changed` push events from the server.
fn Model::handle_ledger_check_changed(
  self : Model,
  check : @app.WireLedgerCheck,
) -> (Model, Array[Effect]) {
  let previous = self.ledger_repair.check_of(check.project)
  let gen = self.ledger_repair.next_request
  let state = {
    ..self.ledger_repair
    .with_check_load(check.project, Ready(check))
    .with_check_generation(check.project, gen)
    .reset_discrepancy_retry(check.project),
    next_request: gen + 1,
  }
  let next = { ..self, ledger_repair: state, }
  if previous == Some(check) {
    return (next, [])
  }
  // If Delivery/Roadmaps currently displays a PlanningReport for this project
  // whose ledger status disagrees with the fresh check (for example, AUTO-1
  // just restored a damaged published record), refresh Delivery so work and
  // results appear immediately.
  if next.delivery_planning() && next.roadmap.scope is Private {
    let needs_refresh = next.roadmap.reads
      .iter()
      .any(read => {
        match read.load {
          Ready(Available(report)) if report.workspace.project == check.project &&
            report.scope is Private =>
            match (report.ledger, check.fault) {
              (Unread(..), None) | (Read(..), Some(_)) => true
              (Unread(fault=a, ..), Some(b)) if a != b => true
              _ => false
            }
          _ => false
        }
      })
    if needs_refresh {
      return next.read_delivery(force=true)
    }
  }
  (next, [])
}

///|
fn Model::open_repair_screen(
  self : Model,
  project : @app.ProjectId,
  origin : RepairOrigin,
) -> (Model, Array[Effect]) {
  guard self.connection is Connected else { return (self, []) }
  let req = self.ledger_repair.next_request
  let reason = default_ui_repair_reason
  let default_reason = match parse_repair_reason(reason) {
    Ok(r) => Some(r)
    Err(_) => None
  }
  let screen : RepairScreenState = {
    project,
    origin,
    preview: PreviewLoading,
    preview_request: req,
    preview_refreshing: false,
    preview_stale: false,
    choices: [],
    reason,
    show_links: false,
    refused_notice: None,
    confirm_phase: Idle,
  }
  let workspace = self.delivery_workspace(project)
  let next_model : Model = {
    ..self,
    strip: Delivery,
    settings: Closed,
    main_surface: PerspectiveSurface,
    sidebar_hover: None,
    live_inspector: LiveInspectorClosed,
    roadmap: {
      ..self.roadmap,
      planning: true,
      milestones_tab: false,
      scope: Private,
      project: Some(project),
    },
    ledger_repair: {
      ..self.ledger_repair,
      screen: Some(screen),
      banner: None,
      auto_undo_problem: None,
      next_request: req + 1,
    },
  }
  (
    { ..next_model, history: self.history.push(next_model.nav_target()), },
    [
      FocusElementId(ledger_repair_title_id),
      Call(
        PreviewLedgerRepair(req, {
          project,
          workspace,
          choices: [],
          producer: None,
          default_reason,
        }),
      ),
    ],
  )
}

///|
fn Model::close_repair_screen(self : Model) -> (Model, Array[Effect]) {
  guard self.ledger_repair.screen is Some(screen) && !screen.is_confirming() else {
    return (self, [])
  }
  let cleared = { ..self.ledger_repair, screen: None, }
  match screen.origin {
    FromToday =>
      (
        {
          ..self,
          strip: Home,
          home_view: Today,
          today_selection: Some(LedgerRepair(screen.project)),
          ledger_repair: cleared,
        },
        [Focus(TodaySelection)],
      )
    FromRoadmap => {
      let next = { ..self, ledger_repair: cleared, }
      let focus_id = ledger_repair_open_btn_id_for(
        screen.project,
        multiple=next.delivery_reports().length() > 1,
      )
      (next, [FocusElementId(focus_id)])
    }
  }
}

///|
fn Model::request_repair_preview(
  self : Model,
  screen : RepairScreenState,
) -> (Model, Array[Effect]) {
  guard self.connection is Connected else { return (self, []) }
  let default_reason = match parse_repair_reason(screen.reason) {
    Ok(r) => Some(r)
    Err(_) =>
      return (
        {
          ..self,
          ledger_repair: { ..self.ledger_repair, screen: Some(screen), },
        },
        [],
      )
  }
  let req = self.ledger_repair.next_request
  let updated : RepairScreenState = {
    ..screen,
    preview_request: req,
    preview_refreshing: true,
    preview_stale: true,
    refused_notice: None,
  }
  let workspace = self.delivery_workspace(screen.project)
  (
    {
      ..self,
      ledger_repair: {
        ..self.ledger_repair,
        screen: Some(updated),
        next_request: req + 1,
      },
    },
    [
      Call(
        PreviewLedgerRepair(req, {
          project: screen.project,
          workspace,
          choices: screen.choices,
          producer: None,
          default_reason,
        }),
      ),
    ],
  )
}

///|
fn step_ledger_repair(
  model : Model,
  msg : LedgerRepairMsg,
) -> (Model, Array[Effect]) {
  let state = model.ledger_repair
  match msg {
    OpenFromRoadmap(project) => model.open_repair_screen(project, FromRoadmap)
    OpenFromToday(project) => model.open_repair_screen(project, FromToday)
    CloseScreen => model.close_repair_screen()
    OptionChosen(target, decision) => {
      guard state.screen is Some(screen) && !screen.is_confirming() else {
        return (model, [])
      }
      let resolved_decision : @app.WireRepairDecision = match decision {
        SetAside(_) =>
          match parse_repair_reason(screen.reason) {
            Ok(reason) => SetAside(reason~)
            Err(_) => decision
          }
        SetDiscoveryAside(_) =>
          match parse_repair_reason(screen.reason) {
            Ok(reason) => SetDiscoveryAside(reason~)
            Err(_) => decision
          }
        _ => decision
      }
      let choices = upsert_repair_choice(
        screen.choices,
        target,
        resolved_decision,
      )
      model.request_repair_preview({ ..screen, choices, preview_stale: true, })
    }
    ReasonTyped(reason) => {
      guard state.screen is Some(screen) && !screen.is_confirming() else {
        return (model, [])
      }
      let choices = match parse_repair_reason(reason) {
        Ok(valid) => update_choices_reason(screen.choices, valid)
        Err(_) => screen.choices
      }
      let effective_before = screen.reason.trim().to_owned()
      let effective_after = reason.trim().to_owned()
      let stale = screen.preview_stale || effective_before != effective_after
      (
        {
          ..model,
          ledger_repair: {
            ..state,
            screen: Some({ ..screen, reason, choices, preview_stale: stale, }),
          },
        },
        [],
      )
    }
    ReasonCommitted(reason) => {
      guard state.screen is Some(screen) && !screen.is_confirming() else {
        return (model, [])
      }
      let choices = match parse_repair_reason(reason) {
        Ok(valid) => update_choices_reason(screen.choices, valid)
        Err(_) => screen.choices
      }
      model.request_repair_preview({
        ..screen,
        reason,
        choices,
        preview_stale: true,
      })
    }
    ToggleActiveLinks => {
      guard state.screen is Some(screen) else { return (model, []) }
      (
        {
          ..model,
          ledger_repair: {
            ..state,
            screen: Some({ ..screen, show_links: !screen.show_links, }),
          },
        },
        [],
      )
    }
    ConfirmRequested => {
      guard model.connection is Connected &&
        state.screen is Some(screen) &&
        !screen.is_confirming() &&
        !screen.preview_refreshing &&
        !screen.preview_stale &&
        screen.preview is PreviewReady(preview) &&
        preview.can_confirm else {
        return (model, [])
      }
      let default_reason = match parse_repair_reason(screen.reason) {
        Ok(r) => r
        Err(reason_err) =>
          return (
            {
              ..model,
              ledger_repair: {
                ..state,
                screen: Some({
                  ..screen,
                  refused_notice: Some(reason_err.message()),
                }),
              },
            },
            [],
          )
      }
      let call = state.next_request
      let workspace = model.delivery_workspace(screen.project)
      let updated : RepairScreenState = {
        ..screen,
        confirm_phase: Confirming(call),
        refused_notice: None,
      }
      (
        {
          ..model,
          ledger_repair: {
            ..state,
            screen: Some(updated),
            next_request: call + 1,
          },
        },
        [
          Call(
            ConfirmLedgerRepair(call, {
              project: screen.project,
              workspace,
              choices: screen.choices,
              expected_digest: preview.preview_digest,
              producer: Some(preview.recorded_as),
              default_reason: Some(default_reason),
            }),
          ),
        ],
      )
    }
    UndoManualRequested => {
      guard model.connection is Connected &&
        state.undoing is None &&
        state.banner
        is Some(ManualRepaired(project~, confirmed~, undone=false, ..)) else {
        return (model, [])
      }
      let call = state.next_request
      let repair_id = confirmed.repair.repair_id
      (
        {
          ..model,
          ledger_repair: {
            ..state,
            undoing: Some({ call, project, repair_id, is_auto: false, }),
            banner: Some(
              ManualRepaired(project~, confirmed~, undone=false, problem=None),
            ),
            next_request: call + 1,
          },
        },
        [Call(UndoLedgerRepair(call, { project, repair_id, producer: None, }))],
      )
    }
    UndoAutoRequested(project, repair_id) => {
      guard model.connection is Connected && state.undoing is None else {
        return (model, [])
      }
      let call = state.next_request
      (
        {
          ..model,
          ledger_repair: {
            ..state,
            undoing: Some({ call, project, repair_id, is_auto: true, }),
            auto_undo_problem: None,
            next_request: call + 1,
          },
        },
        [Call(UndoLedgerRepair(call, { project, repair_id, producer: None, }))],
      )
    }
    AskAgentRequested(project) => {
      guard model.connection is Connected else { return (model, []) }
      let call = state.next_request
      let workspace = model.delivery_workspace(project)
      (
        {
          ..model,
          ledger_repair: {
            ..state,
            prompt_request: Some((call, project)),
            prompt_problem: None,
            next_request: call + 1,
          },
        },
        [
          Call(
            PrepareRepairRecordsPrompt(call, project, workspace, {
              project,
              workspace,
            }),
          ),
        ],
      )
    }
    AgentPromptLoaded(call, project, workspace, reply) => {
      guard state.prompt_request == Some((call, project)) else {
        return (model, [])
      }
      let cleared = {
        ..model,
        ledger_repair: { ..state, prompt_request: None, },
      }
      match reply {
        Ok(Ready(draft~)) => {
          let ws_id = match draft.workspace {
            Some(ws) => ws.workspace.to_string()
            None =>
              match workspace {
                Some(ws) => ws.workspace.to_string()
                None =>
                  match cleared.active_agent_workspace_id() {
                    Some(id) => id
                    None => ""
                  }
              }
          }
          let focus_back = if cleared.showing_repair_screen() {
            ledger_repair_agent_id
          } else {
            ledger_repair_roadmap_agent_id
          }
          cleared.open_agent_composer(
            action=RepairRecords,
            target=Some(
              ResourceTarget(
                workspace_id=ws_id,
                resource_id="ledger-repair:\{draft.project.to_string()}",
              ),
            ),
            target_label=Some(draft.target_label),
            prompt=draft.prompt,
            return_focus_id=Some(focus_back),
          )
        }
        Ok(Refused(reason~)) | Err(reason) =>
          (
            {
              ..cleared,
              ledger_repair: {
                ..cleared.ledger_repair,
                prompt_problem: Some(reason),
              },
              notice: Some(reason),
            },
            [],
          )
      }
    }
    SuggestionApplyRequested(key, project) => {
      guard model.connection is Connected && state.applying_suggestion is None else {
        return (model, [])
      }
      let call = state.next_request
      let workspace = model.delivery_workspace(project)
      let updated = state.with_suggestion_status(key, Saving)
      (
        {
          ..model,
          ledger_repair: {
            ..updated,
            applying_suggestion: Some((call, key, project)),
            next_request: call + 1,
          },
        },
        [
          Call(
            ApplyRepairSuggestion(call, {
              project,
              workspace,
              session_id: key.session_id,
              turn_id: key.turn_id,
              suggestion_index: key.index,
            }),
          ),
        ],
      )
    }
    SuggestionApplied(call, reply) => {
      guard state.applying_suggestion is Some((expected, key, _project)) &&
        expected == call else {
        return (model, [])
      }
      match reply {
        Ok(Applied(summary~)) => {
          let updated = {
            ..state.with_suggestion_status(key, Added(summary)),
            applying_suggestion: None,
          }
          let next = { ..model, ledger_repair: updated, }
          let (loaded, calls) = if next.delivery_planning() {
            next.read_delivery(force=true)
          } else {
            (next, [])
          }
          (loaded, [..calls, FocusElementId(key.control_id())])
        }
        Ok(Refused(reason~)) | Err(reason) => {
          let updated = {
            ..state.with_suggestion_status(key, Failed(reason)),
            applying_suggestion: None,
          }
          (
            { ..model, ledger_repair: updated, },
            [FocusElementId(key.control_id())],
          )
        }
      }
    }
    CheckLoaded(gen, project, reply) => {
      if gen < state.check_generation(project) {
        return (model, [])
      }
      let load : LedgerCheckLoad = match reply {
        Ok(Ready(check~)) => Ready(check)
        Ok(Refused(reason~, ..)) | Err(reason) => Failed(reason)
      }
      let next_state = state
        .with_check_load(project, load)
        .with_check_generation(project, gen)
        .reset_discrepancy_retry(project)
      ({ ..model, ledger_repair: next_state, }, [])
    }
    PreviewLoaded(req, reply) => {
      guard state.screen is Some(screen) && screen.preview_request == req else {
        return (model, [])
      }
      let updated : RepairScreenState = match reply {
        Ok(Ready(preview~)) =>
          {
            ..screen,
            preview: PreviewReady(preview),
            preview_refreshing: false,
            preview_stale: false,
          }
        Ok(Refused(reason~, ..)) | Err(reason) =>
          match screen.preview {
            PreviewReady(_) =>
              {
                ..screen,
                preview_refreshing: false,
                preview_stale: true,
                refused_notice: Some(reason),
              }
            _ =>
              {
                ..screen,
                preview: PreviewFailed(reason),
                preview_refreshing: false,
                preview_stale: true,
              }
          }
      }
      ({ ..model, ledger_repair: { ..state, screen: Some(updated), }, }, [])
    }
    ConfirmReplied(call, reply) => {
      guard state.screen is Some(screen) &&
        screen.confirm_phase == Confirming(call) else {
        return (model, [])
      }
      match reply {
        Ok(Repaired(confirmed~)) => {
          let gen = state.next_request
          let next_repair : LedgerRepairState = {
            ..state
            .with_check_load(confirmed.project, Ready(confirmed.check_after))
            .with_check_generation(confirmed.project, gen)
            .reset_discrepancy_retry(confirmed.project),
            screen: None,
            banner: Some(
              ManualRepaired(
                project=confirmed.project,
                confirmed~,
                undone=false,
                problem=None,
              ),
            ),
            auto_undo_problem: None,
            next_request: gen + 1,
          }
          let next = {
            ..model,
            strip: Delivery,
            roadmap: {
              ..model.roadmap,
              planning: true,
              milestones_tab: false,
              scope: Private,
            },
            ledger_repair: next_repair,
          }
          let (loaded, calls) = next.read_delivery(force=true)
          (loaded, [..calls, FocusElementId(ledger_repair_undo_btn_id)])
        }
        Ok(DigestMismatch(fresh_preview~)) => {
          let updated : RepairScreenState = {
            ..screen,
            preview: PreviewReady(fresh_preview),
            preview_refreshing: false,
            preview_stale: false,
            confirm_phase: Idle,
            refused_notice: Some(
              "Nothing was repaired. Somebody added a record or changed a file after this preview. The preview below is new, and your choices are kept.",
            ),
          }
          let focus = if fresh_preview.can_confirm {
            ledger_repair_confirm_id
          } else {
            ledger_repair_title_id
          }
          (
            { ..model, ledger_repair: { ..state, screen: Some(updated), }, },
            [FocusElementId(focus)],
          )
        }
        Ok(Blocked(reasons~, fresh_preview~)) => {
          let notice = if reasons.is_empty() {
            "Nothing was repaired. Select a choice for each damaged record before confirming."
          } else {
            "Nothing was repaired. " + reasons.iter().collect().join(" ")
          }
          let updated : RepairScreenState = {
            ..screen,
            preview: PreviewReady(fresh_preview),
            preview_refreshing: false,
            preview_stale: false,
            confirm_phase: Idle,
            refused_notice: Some(notice),
          }
          (
            { ..model, ledger_repair: { ..state, screen: Some(updated), }, },
            [FocusElementId(ledger_repair_title_id)],
          )
        }
        Ok(NothingToRepair(fresh_preview~)) => {
          let gen = state.next_request
          let next_repair : LedgerRepairState = {
            ..state
            .with_check_load(
              fresh_preview.project,
              Ready(fresh_preview.check_after),
            )
            .with_check_generation(fresh_preview.project, gen)
            .reset_discrepancy_retry(fresh_preview.project),
            screen: None,
            next_request: gen + 1,
          }
          let next = { ..model, ledger_repair: next_repair, }
          let (loaded, calls) = next.read_delivery(force=true)
          (loaded, [..calls, FocusElementId(main_title_id)])
        }
        Ok(Refused(reason~, ..)) | Err(reason) => {
          // A storage failure after writing one of several files leaves saved
          // copies on disk; refresh the ledger check so any partial repair and
          // its Undo control are surfaced instead of claiming nothing changed.
          let gen = state.next_request
          let updated : RepairScreenState = {
            ..screen,
            preview_stale: true,
            confirm_phase: Idle,
            refused_notice: Some(
              "The repair did not finish: \{reason} Check the ledger status and any saved copies before retrying.",
            ),
          }
          let next_state = {
            ..state.with_check_generation(screen.project, gen),
            screen: Some(updated),
            next_request: gen + 1,
          }
          (
            { ..model, ledger_repair: next_state, },
            [
              FocusElementId(ledger_repair_title_id),
              Call(CheckLedgerRecords(gen, screen.project)),
            ],
          )
        }
      }
    }
    UndoReplied(call, reply) => {
      guard state.undoing is Some(pending) && pending.call == call else {
        return (model, [])
      }
      match reply {
        Ok(Undone(undone~)) => {
          let next_banner : RepairBanner? = if pending.is_auto {
            Some(AutoUndone(project=undone.project))
          } else {
            match state.banner {
              Some(ManualRepaired(project~, confirmed~, ..)) if project ==
                undone.project =>
                Some(
                  ManualRepaired(
                    project~,
                    confirmed~,
                    undone=true,
                    problem=None,
                  ),
                )
              other => other
            }
          }
          let gen = state.next_request
          let next_repair : LedgerRepairState = {
            ..state
            .with_check_load(undone.project, Ready(undone.check_after))
            .with_check_generation(undone.project, gen)
            .reset_discrepancy_retry(undone.project),
            undoing: None,
            banner: next_banner,
            auto_undo_problem: None,
            next_request: gen + 1,
          }
          let next = { ..model, ledger_repair: next_repair, }
          let (loaded, calls) = next.read_delivery(force=true)
          let focus = if undone.check_after.fault is Some(Damaged) {
            ledger_repair_open_btn_id_for(
              undone.project,
              multiple=loaded.delivery_reports().length() > 1,
            )
          } else {
            main_title_id
          }
          (loaded, [..calls, FocusElementId(focus)])
        }
        Ok(Refused(reason~, ..)) | Err(reason) => {
          let next_repair : LedgerRepairState = if pending.is_auto {
            {
              ..state,
              undoing: None,
              auto_undo_problem: Some((pending.project, reason)),
            }
          } else {
            let next_banner = match state.banner {
              Some(ManualRepaired(project~, confirmed~, undone~, ..)) =>
                Some(
                  ManualRepaired(
                    project~,
                    confirmed~,
                    undone~,
                    problem=Some(reason),
                  ),
                )
              other => other
            }
            { ..state, undoing: None, banner: next_banner, }
          }
          let focus = if pending.is_auto {
            ledger_repair_auto_undo_btn_id
          } else {
            ledger_repair_undo_btn_id
          }
          ({ ..model, ledger_repair: next_repair, }, [FocusElementId(focus)])
        }
      }
    }
  }
}

///|
fn cli_quote(text : String) -> String {
  let safe = !text.is_empty() &&
    !text.has_prefix("@") &&
    !text.has_prefix("=") &&
    text
    .iter()
    .all(c => {
      (c >= 'a' && c <= 'z') ||
      (c >= 'A' && c <= 'Z') ||
      (c >= '0' && c <= '9') ||
      c == '_' ||
      c == '.' ||
      c == '/' ||
      c == ':' ||
      c == '@' ||
      c == '=' ||
      c == '+' ||
      c == '-'
    })
  if safe {
    text
  } else {
    let escaped = text.replace_all(old="'", new="'\\''")
    "'\{escaped}'"
  }
}

///|
fn repair_target_cli_spec(target : @app.WireRepairTarget) -> String {
  match target {
    StreamLine(file~, line~) => "\{file}:\{line}"
    MissingPosition(file~, position~) => "\{file}@\{position.to_int64()}"
    LedgerFile(file~) => file
  }
}

///|
fn repair_decision_cli_spec(
  decision : @app.WireRepairDecision,
  treat_newer_as_damaged~ : Bool = false,
) -> String {
  match decision {
    Restore => if treat_newer_as_damaged { "force-restore" } else { "restore" }
    SetAside(..) =>
      if treat_newer_as_damaged {
        "force-set-aside"
      } else {
        "set-aside"
      }
    SetDiscoveryAside(..) =>
      if treat_newer_as_damaged {
        "force-set-discovery-aside"
      } else {
        "set-discovery-aside"
      }
    KeepLine(line~) => "keep:\{line}"
    RemoveLine => "remove-line"
    CorrectLine => "correct-line"
    Rebuild => "rebuild"
    LeaveUnchanged => "leave"
  }
}

///|
/// Builds the equivalent `mission-control ledger repair confirm` command shown
/// in the `Use the terminal` disclosure of the repair screen.
pub fn repair_confirm_cli_command(
  project_name : String,
  preview : @app.WireLedgerRepairPreview,
  reason : String,
  choices~ : ReadOnlyArray[@app.WireRepairSelection] = [],
) -> String {
  let parts : Array[String] = [
    "mission-control ledger repair confirm",
    "--project \{cli_quote(project_name)}",
    "--digest \{preview.preview_digest.to_string()}",
  ]
  for item in preview.items {
    let explicit = choices.iter().find_first(c => c.target == item.target)
    if item.selected is LeaveUnchanged && explicit is None {
      continue
    }
    let treat_newer = explicit
      .map(c => c.treat_newer_as_damaged)
      .unwrap_or(false)
    let spec = "\{repair_target_cli_spec(item.target)}=\{repair_decision_cli_spec(item.selected, treat_newer_as_damaged=treat_newer)}"
    parts.push("--choice \{cli_quote(spec)}")
  }
  parts.push("--producer \{cli_quote(preview.recorded_as.to_string())}")
  let trimmed = reason.trim().to_owned()
  let why = if trimmed.is_empty() { default_ui_repair_reason } else { trimmed }
  parts.push("--reason \{cli_quote(why)}")
  parts.join(" \\\n  ")
}
