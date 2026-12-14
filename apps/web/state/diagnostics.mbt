// Pure bounded client diagnostics ring buffer and merged server/client timeline
// state for the in-app Diagnostics Monitor (DIAG-3).

///|
/// Maximum character length kept in a client diagnostic entry summary.
let max_client_summary_chars : Int32 = 240

///|
/// Closed filter categories for the Diagnostics Monitor feed.
#derive(Eq, Debug)
pub(all) enum DiagnosticFilter {
  All
  Rpc
  Events
  Actions
  Auth
  Errors
}

///|
pub extend DiagnosticFilter with Eq::{equal, not_equal}

///|
pub extend DiagnosticFilter with @debug.Debug::{to_repr}

///|
/// Returns every filter pill in display order.
pub fn DiagnosticFilter::all() -> ReadOnlyArray[DiagnosticFilter] {
  [All, Rpc, Events, Actions, Auth, Errors]
}

///|
/// Returns the short UI label for this filter pill.
pub fn DiagnosticFilter::label(self : DiagnosticFilter) -> String {
  match self {
    All => "All"
    Rpc => "RPC"
    Events => "Events"
    Actions => "Actions"
    Auth => "Auth"
    Errors => "Errors"
  }
}

///|
/// Reports whether `entry` passes this filter.
pub fn DiagnosticFilter::matches(
  self : DiagnosticFilter,
  entry : @app.DiagnosticEntry,
) -> Bool {
  match self {
    All => true
    Rpc => entry.source is RpcCommand
    Events => entry.source is ServerEvent
    Actions => entry.source is (ClientAction | ClientConnection)
    Auth => entry.source is AuthSession
    Errors => entry.severity is Error || !entry.ok
  }
}

///|
/// Whether a merged timeline row came from the server or the local web client.
#derive(Eq, Debug)
pub(all) enum DiagnosticOrigin {
  Server
  Client
}

///|
pub extend DiagnosticOrigin with Eq::{equal, not_equal}

///|
pub extend DiagnosticOrigin with @debug.Debug::{to_repr}

///|
/// One display row in the merged Diagnostics Monitor timeline.
#derive(Eq, Debug)
pub struct DiagnosticRow {
  key : String
  origin : DiagnosticOrigin
  entry : @app.DiagnosticEntry
}

///|
pub extend DiagnosticRow with Eq::{equal, not_equal}

///|
pub extend DiagnosticRow with @debug.Debug::{to_repr}

///|
/// Live vs paused stream display mode for the Diagnostics Monitor.
/// Using a discriminated union makes inconsistent `(paused, frozen_rows)` pairs
/// unrepresentable.
#derive(Eq, Debug)
pub(all) enum DiagnosticsStream {
  Live
  Paused(ReadOnlyArray[DiagnosticRow])
}

///|
pub extend DiagnosticsStream with Eq::{equal, not_equal}

///|
pub extend DiagnosticsStream with @debug.Debug::{to_repr}

///|
/// Truncates overly long summaries so single entries cannot bloat memory or layout.
fn truncate_client_summary(text : String) -> String {
  let buf = StringBuilder()
  let mut count : Int32 = 0
  for ch in text {
    if count >= max_client_summary_chars {
      buf.write_char('…')
      return buf.to_string()
    }
    buf.write_char(ch)
    count = count + 1
  }
  text
}

///|
/// Pure immutable bounded ring buffer for client-side UI diagnostic events.
#derive(Eq, Debug)
pub struct ClientDiagnosticLog {
  priv capacity : @app.DiagnosticCapacity
  priv next_id : @app.DiagnosticId
  priv entries : ReadOnlyArray[@app.DiagnosticEntry]
}

///|
pub extend ClientDiagnosticLog with Eq::{equal, not_equal}

///|
pub extend ClientDiagnosticLog with @debug.Debug::{to_repr}

///|
/// Creates an empty client diagnostic ring buffer with a validated positive capacity.
pub fn ClientDiagnosticLog::ClientDiagnosticLog(
  capacity~ : @app.DiagnosticCapacity = @app.DiagnosticCapacity::default(),
) -> ClientDiagnosticLog {
  { capacity, next_id: @app.DiagnosticId::first(), entries: [], }
}

///|
/// Returns the configured maximum number of retained client entries.
pub fn ClientDiagnosticLog::capacity(
  self : ClientDiagnosticLog,
) -> @app.DiagnosticCapacity {
  self.capacity
}

///|
/// Returns the retained client diagnostic entries in chronological order.
pub fn ClientDiagnosticLog::entries(
  self : ClientDiagnosticLog,
) -> ReadOnlyArray[@app.DiagnosticEntry] {
  self.entries
}

///|
/// Appends one client diagnostic entry and evicts the oldest entries beyond capacity.
pub fn ClientDiagnosticLog::record(
  self : ClientDiagnosticLog,
  at~ : @app.UnixMillis,
  source~ : @app.DiagnosticSource,
  severity~ : @app.DiagnosticSeverity,
  name~ : @app.DiagnosticName,
  summary~ : String,
  duration_ms~ : @app.DiagnosticDuration? = None,
  ok~ : Bool = true,
) -> ClientDiagnosticLog {
  let entry : @app.DiagnosticEntry = {
    id: self.next_id,
    timestamp_ms: at,
    source,
    severity,
    name,
    summary: truncate_client_summary(summary),
    duration_ms,
    ok,
  }
  let next_entries : Array[@app.DiagnosticEntry] = []
  let keep_existing = self.capacity.to_int() - 1
  let start = if self.entries.length() > keep_existing {
    self.entries.length() - keep_existing
  } else {
    0
  }
  for i in start..<self.entries.length() {
    next_entries.push(self.entries[i])
  }
  next_entries.push(entry)
  {
    capacity: self.capacity,
    next_id: self.next_id.next(),
    entries: ReadOnlyArray::from_array(next_entries),
  }
}

///|
/// Clears all client diagnostic entries while preserving capacity and sequence monotonicity.
pub fn ClientDiagnosticLog::clear(
  self : ClientDiagnosticLog,
) -> ClientDiagnosticLog {
  { ..self, entries: [], }
}

///|
/// Default Diagnostics Monitor drawer height in pixels when docked.
pub let default_diagnostics_height : Int32 = 280

///|
/// Minimum Diagnostics Monitor drawer height in pixels when docked.
pub let min_diagnostics_height : Int32 = 160

///|
/// Maximum Diagnostics Monitor drawer height in pixels when docked.
pub let max_diagnostics_height : Int32 = 720

///|
/// DOM ID of the Diagnostics Monitor horizontal resize splitter.
pub const DiagnosticsSplitterId : String = "mc-diagnostics-splitter"

///|
/// Clamped pixel height of the docked Diagnostics Monitor drawer.
#derive(Eq, Debug)
pub struct DiagnosticsHeight {
  priv px : Int32
}

///|
pub extend DiagnosticsHeight with Eq::{equal, not_equal}

///|
pub extend DiagnosticsHeight with @debug.Debug::{to_repr}

///|
/// Returns the default docked Diagnostics Monitor height.
pub fn DiagnosticsHeight::default() -> DiagnosticsHeight {
  { px: default_diagnostics_height, }
}

///|
/// Clamps a raw pixel height to the valid docked Diagnostics Monitor range.
pub fn DiagnosticsHeight::clamped(px : Int32) -> DiagnosticsHeight {
  { px: clamp_int(px, min_diagnostics_height, max_diagnostics_height), }
}

///|
/// Returns the clamped Diagnostics Monitor height in pixels.
pub fn DiagnosticsHeight::pixels(self : DiagnosticsHeight) -> Int32 {
  self.px
}

///|
/// Steps the Diagnostics Monitor height by `delta` pixels within bounds.
pub fn DiagnosticsHeight::step_by(
  self : DiagnosticsHeight,
  delta : Int32,
) -> DiagnosticsHeight {
  DiagnosticsHeight::clamped(self.px + delta)
}

///|
/// Docked vs maximized layout state for the Diagnostics Monitor drawer.
/// Using a discriminated union guarantees restoring from maximized always
/// returns to the user's prior resized height.
#derive(Eq, Debug)
pub(all) enum DiagnosticsLayout {
  Docked(DiagnosticsHeight)
  Maximized(restore~ : DiagnosticsHeight)
}

///|
pub extend DiagnosticsLayout with Eq::{equal, not_equal}

///|
pub extend DiagnosticsLayout with @debug.Debug::{to_repr}

///|
/// Returns the default docked Diagnostics Monitor layout.
pub fn DiagnosticsLayout::default() -> DiagnosticsLayout {
  Docked(DiagnosticsHeight::default())
}

///|
/// Reports whether the Diagnostics Monitor drawer is currently maximized.
pub fn DiagnosticsLayout::is_maximized(self : DiagnosticsLayout) -> Bool {
  self is Maximized(..)
}

///|
/// Returns the active docked height, or the saved restore height when maximized.
pub fn DiagnosticsLayout::height(self : DiagnosticsLayout) -> DiagnosticsHeight {
  match self {
    Docked(h) => h
    Maximized(restore=h) => h
  }
}

///|
/// Toggles between `Docked(h)` and `Maximized(restore=h)` while preserving `h`.
pub fn DiagnosticsLayout::toggle_maximize(
  self : DiagnosticsLayout,
) -> DiagnosticsLayout {
  match self {
    Docked(h) => Maximized(restore=h)
    Maximized(restore=h) => Docked(h)
  }
}

///|
/// Maps a keyboard key press on the Diagnostics horizontal splitter into a resize message.
pub fn diagnostics_splitter_key(
  key~ : String,
  shift~ : Bool,
  height : DiagnosticsHeight,
) -> Msg? {
  let step = if shift { 48 } else { 16 }
  match key {
    "ArrowUp" => Some(DiagnosticsResized(height.step_by(step)))
    "ArrowDown" => Some(DiagnosticsResized(height.step_by(-step)))
    "Home" =>
      Some(
        DiagnosticsResized(DiagnosticsHeight::clamped(min_diagnostics_height)),
      )
    "End" =>
      Some(
        DiagnosticsResized(DiagnosticsHeight::clamped(max_diagnostics_height)),
      )
    "Enter" | "0" => Some(DiagnosticsHeightReset)
    _ => None
  }
}

///|
/// The tab of the bottom drawer that is in view, in the order of the tab list.
/// The name is from the time when the drawer had only the diagnostics tabs
/// (design UI-1 of `add-problems-panel`).
#derive(Eq, Debug)
pub(all) enum DiagnosticsTab {
  /// The problems of the open workspace.
  Problems
  /// Realtime redacted server and client diagnostic event feed.
  EventStream
  /// Running Mission Control servers and connected local Desktop/Browser views.
  ActivityMonitor
}

///|
pub extend DiagnosticsTab with Eq::{equal, not_equal}

///|
pub extend DiagnosticsTab with @debug.Debug::{to_repr}

///|
/// Each tab of the bottom drawer, in the order of the tab list.
pub fn DiagnosticsTab::all() -> ReadOnlyArray[DiagnosticsTab] {
  [Problems, EventStream, ActivityMonitor]
}

///|
/// The text of the tab. The view adds a count to `Events` and to `Activity`.
pub fn DiagnosticsTab::label(self : DiagnosticsTab) -> String {
  match self {
    Problems => "Problems"
    EventStream => "Events"
    ActivityMonitor => "Activity"
  }
}

///|
/// The DOM id of the tab.
pub fn DiagnosticsTab::tab_id(self : DiagnosticsTab) -> String {
  match self {
    Problems => "mc-diag-tab-problems"
    EventStream => "mc-diag-tab-events"
    ActivityMonitor => "mc-diag-tab-activity"
  }
}

///|
/// The DOM id of the panel of the tab.
pub fn DiagnosticsTab::panel_id(self : DiagnosticsTab) -> String {
  match self {
    Problems => "mc-diag-panel-problems"
    EventStream => "mc-diag-panel-events"
    ActivityMonitor => "mc-diag-panel-activity"
  }
}

///|
/// The word of the tab in the storage of the browser.
fn DiagnosticsTab::stored(self : DiagnosticsTab) -> String {
  match self {
    Problems => "problems"
    EventStream => "events"
    ActivityMonitor => "activity"
  }
}

///|
/// The tab that a key on this tab selects, or `None` for a key that does
/// nothing in the tab list. The arrow keys go from the last tab to the first
/// and from the first to the last.
pub fn DiagnosticsTab::of_key(
  self : DiagnosticsTab,
  key~ : String,
) -> DiagnosticsTab? {
  let tabs = DiagnosticsTab::all()
  let count = tabs.length()
  guard tabs.search(self) is Some(index) else { return None }
  match key {
    "ArrowRight" => Some(tabs[(index + 1) % count])
    "ArrowLeft" => Some(tabs[(index + count - 1) % count])
    "Home" => Some(tabs[0])
    "End" => Some(tabs[count - 1])
    _ => None
  }
}

///|
/// A tab of the drawer that shows diagnostics. The status-bar control
/// `Diagnostics` shows the one that the user selected last.
#derive(Eq, Debug)
pub(all) enum MonitorTab {
  Events
  Activity
}

///|
pub extend MonitorTab with Eq::{equal, not_equal}

///|
pub extend MonitorTab with @debug.Debug::{to_repr}

///|
/// The tab of the drawer for this diagnostics tab.
pub fn MonitorTab::tab(self : MonitorTab) -> DiagnosticsTab {
  match self {
    Events => EventStream
    Activity => ActivityMonitor
  }
}

///|
/// The diagnostics tab of a tab of the drawer, or `None` for `Problems`.
pub fn DiagnosticsTab::monitor(self : DiagnosticsTab) -> MonitorTab? {
  match self {
    Problems => None
    EventStream => Some(Events)
    ActivityMonitor => Some(Activity)
  }
}

///|
/// The key in the storage of the browser for the state of the bottom drawer.
pub let bottom_panel_key : String = "mission-control-bottom-panel"

///|
/// What the browser keeps of the bottom drawer for the next page: if it is
/// open, its tab, and its docked height. The maximized layout is not kept
/// (design UI-6 of `add-problems-panel`).
#derive(Eq, Debug)
pub struct BottomPanelPrefs {
  open : Bool
  tab : DiagnosticsTab
  height : DiagnosticsHeight
}

///|
pub extend BottomPanelPrefs with Eq::{equal, not_equal}

///|
pub extend BottomPanelPrefs with @debug.Debug::{to_repr}

///|
/// Makes the state of the drawer that the browser keeps.
pub fn BottomPanelPrefs::BottomPanelPrefs(
  open~ : Bool,
  tab~ : DiagnosticsTab,
  height~ : DiagnosticsHeight,
) -> BottomPanelPrefs {
  { open, tab, height, }
}

///|
/// The state of a browser that kept none: the drawer is closed, and it opens
/// with the default height.
pub fn BottomPanelPrefs::default() -> BottomPanelPrefs {
  { open: false, tab: EventStream, height: DiagnosticsHeight::default(), }
}

///|
/// The text that the browser keeps: three fields with `;` between them, such
/// as `open=true;tab=problems;height=400`.
pub fn BottomPanelPrefs::stored(self : BottomPanelPrefs) -> String {
  "open=\{self.open};tab=\{self.tab.stored()};height=\{self.height.pixels()}"
}

///|
/// The digits of a text as a number, or `None` for a text that has a different
/// character, has no character, or has more than 6 digits.
fn stored_pixels(text : StringView) -> Int32? {
  guard text.length() > 0 && text.length() <= 6 else { return None }
  let mut value = 0
  for ch in text {
    guard ch >= '0' && ch <= '9' else { return None }
    value = value * 10 + (ch.to_int() - '0'.to_int())
  }
  Some(value)
}

///|
/// Reads the text that the browser kept, which is empty when the browser kept
/// none. Each field that is absent or not valid gets its default, and a height
/// out of range goes to the nearest limit. The function is total: each text
/// gives a state.
pub fn BottomPanelPrefs::of_stored(text : String) -> BottomPanelPrefs {
  let mut prefs = BottomPanelPrefs::default()
  for field in text.split(";") {
    guard field.find("=") is Some(at) else { continue }
    let name = field[:at]
    let value = field[at + 1:]
    match (name, value) {
      ("open", "true") => prefs = { ..prefs, open: true, }
      ("open", "false") => prefs = { ..prefs, open: false, }
      ("tab", word) =>
        match
          DiagnosticsTab::all()
          .iter()
          .find_first(tab => tab.stored() == word.to_owned()) {
          Some(tab) => prefs = { ..prefs, tab, }
          None => ()
        }
      ("height", digits) =>
        match stored_pixels(digits) {
          Some(px) =>
            prefs = { ..prefs, height: DiagnosticsHeight::clamped(px), }
          None => ()
        }
      _ => ()
    }
  }
  prefs
}

///|
/// Mutually exclusive per-instance action state inside the Activity Monitor tab.
/// Makes concurrent confirm/stopping/launching/popup-blocked states unrepresentable.
#derive(Eq, Debug)
pub(all) enum InstanceActionState {
  NoInstanceAction
  ConfirmStop(@app.InstanceName)
  Stopping(@app.InstanceName)
  Launching(@app.InstanceName)
  LaunchBlocked(@app.InstanceName, LocalLaunchUrl)
}

///|
pub extend InstanceActionState with Eq::{equal, not_equal}

///|
pub extend InstanceActionState with @debug.Debug::{to_repr}

///|
/// The pane to keep visible when Activity is too narrow for both lists.
#derive(Eq, Debug)
pub(all) enum ActivityPane {
  Servers
  Processes
}

///|
/// Complete pure state for the in-app Diagnostics Monitor drawer.
#derive(Eq, Debug)
pub struct DiagnosticsState {
  open : Bool
  tab : DiagnosticsTab
  /// The diagnostics tab that the user selected last, and `Events` when the
  /// user selected none (design UI-3 of `add-problems-panel`).
  monitor_tab : MonitorTab
  loading : Bool
  layout : DiagnosticsLayout
  stream : DiagnosticsStream
  filter : DiagnosticFilter
  query : String
  active_views : @app.ViewCount
  server_capacity : @app.DiagnosticCapacity
  last_timestamp : @app.UnixMillis
  server_entries : ReadOnlyArray[@app.DiagnosticEntry]
  client_log : ClientDiagnosticLog
  activity_pane : ActivityPane
  processes : ProcessWatch
  process_epoch : Int32
  activity : @app.ActivityMonitorSnapshot?
  activity_loading : Bool
  activity_error : String?
  instance_action : InstanceActionState
  activity_notice : String?
}

///|
pub extend DiagnosticsState with Eq::{equal, not_equal}

///|
pub extend DiagnosticsState with @debug.Debug::{to_repr}

///|
/// Creates the initial closed diagnostics state.
pub fn DiagnosticsState::initial() -> DiagnosticsState {
  {
    open: false,
    tab: EventStream,
    monitor_tab: Events,
    loading: false,
    layout: DiagnosticsLayout::default(),
    stream: Live,
    filter: All,
    query: "",
    active_views: @app.ViewCount::zero(),
    server_capacity: @app.DiagnosticCapacity::default(),
    last_timestamp: @app.UnixMillis::zero(),
    server_entries: [],
    client_log: ClientDiagnosticLog(),
    activity_pane: Servers,
    processes: Off,
    process_epoch: 0,
    activity: None,
    activity_loading: false,
    activity_error: None,
    instance_action: NoInstanceAction,
    activity_notice: None,
  }
}

///|
/// The state at the start of a page, with the drawer as the browser kept it.
/// The drawer is docked (design UI-6 of `add-problems-panel`).
pub fn DiagnosticsState::restored(prefs : BottomPanelPrefs) -> DiagnosticsState {
  {
    ..DiagnosticsState::initial(),
    open: prefs.open,
    tab: prefs.tab,
    monitor_tab: prefs.tab.monitor().unwrap_or(Events),
    layout: Docked(prefs.height),
  }
}

///|
/// What the browser keeps of the drawer.
pub fn DiagnosticsState::prefs(self : DiagnosticsState) -> BottomPanelPrefs {
  { open: self.open, tab: self.tab, height: self.height(), }
}

///|
/// A diagnostics tab is in view: the drawer is open and does not show
/// `Problems`.
pub fn DiagnosticsState::shows_monitor(self : DiagnosticsState) -> Bool {
  self.open && self.tab.monitor() is Some(_)
}

///|
/// The `Problems` tab is in view.
pub fn DiagnosticsState::shows_problems(self : DiagnosticsState) -> Bool {
  self.open && self.tab is Problems
}

///|
/// The state with this tab in view. A diagnostics tab is then the one that the
/// user selected last.
pub fn DiagnosticsState::with_tab(
  self : DiagnosticsState,
  tab : DiagnosticsTab,
) -> DiagnosticsState {
  { ..self, tab, monitor_tab: tab.monitor().unwrap_or(self.monitor_tab), }
}

///|
/// Stores a fresh Activity Monitor snapshot and clears transient error/loading flags.
pub fn DiagnosticsState::apply_activity(
  self : DiagnosticsState,
  snapshot : @app.ActivityMonitorSnapshot,
) -> DiagnosticsState {
  {
    ..self,
    activity: Some(snapshot),
    activity_loading: false,
    activity_error: None,
  }
}

///|
/// Clears in-flight loading and instance action indicators when the connection drops.
pub fn DiagnosticsState::clear_in_flight(
  self : DiagnosticsState,
) -> DiagnosticsState {
  {
    ..self,
    loading: false,
    activity_loading: false,
    instance_action: NoInstanceAction,
  }
}

///|
/// Reports whether the Diagnostics Monitor view is currently paused on a frozen snapshot.
pub fn DiagnosticsState::is_paused(self : DiagnosticsState) -> Bool {
  self.stream is Paused(_)
}

///|
/// Reports whether the Diagnostics Monitor drawer is currently maximized.
pub fn DiagnosticsState::is_maximized(self : DiagnosticsState) -> Bool {
  self.layout.is_maximized()
}

///|
/// Returns the docked height (or the saved restore height when maximized).
pub fn DiagnosticsState::height(self : DiagnosticsState) -> DiagnosticsHeight {
  self.layout.height()
}

///|
/// Updates the drawer height (clamped) and exits maximized mode into `Docked`.
pub fn DiagnosticsState::resize(
  self : DiagnosticsState,
  height : DiagnosticsHeight,
) -> DiagnosticsState {
  { ..self, layout: Docked(height), }
}

///|
/// Resets the drawer to the default docked height.
pub fn DiagnosticsState::reset_height(
  self : DiagnosticsState,
) -> DiagnosticsState {
  { ..self, layout: DiagnosticsLayout::default(), }
}

///|
/// Toggles between docked and maximized layout while preserving the prior height.
pub fn DiagnosticsState::toggle_maximize(
  self : DiagnosticsState,
) -> DiagnosticsState {
  { ..self, layout: self.layout.toggle_maximize(), }
}

///|
/// Returns the short display label for a diagnostic source category.
pub fn diagnostic_source_label(source : @app.DiagnosticSource) -> String {
  match source {
    ServerLifecycle => "Server"
    RpcCommand => "RPC"
    ServerEvent => "Event"
    AuthSession => "Auth"
    ClientAction => "Action"
    ClientConnection => "Conn"
  }
}

///|
/// Returns the short display label for a diagnostic severity level.
pub fn diagnostic_severity_label(severity : @app.DiagnosticSeverity) -> String {
  match severity {
    Info => "Info"
    Warn => "Warn"
    Error => "Error"
  }
}

///|
/// Merges a `list_diagnostics` snapshot into the cached server entries without
/// dropping live `diagnostic_recorded` pushes that arrived after the snapshot
/// was captured on the server.
pub fn DiagnosticsState::apply_snapshot(
  self : DiagnosticsState,
  snapshot : @app.DiagnosticsSnapshot,
) -> DiagnosticsState {
  let cap = snapshot.capacity.to_int()
  let merged : Array[@app.DiagnosticEntry] = []
  let seen : Map[@app.DiagnosticId, Unit] = Map([])
  let mut max_snap_id : @app.DiagnosticId? = None
  let mut max_ts = self.last_timestamp
  for entry in snapshot.entries {
    if !seen.contains(entry.id) {
      seen[entry.id] = ()
      merged.push(entry)
    }
    match max_snap_id {
      Some(prev) if entry.id <= prev => ()
      _ => max_snap_id = Some(entry.id)
    }
    if entry.timestamp_ms > max_ts {
      max_ts = entry.timestamp_ms
    }
  }
  // Preserve live pushes received while `list_diagnostics` was in flight.
  for existing in self.server_entries {
    let is_newer_push = match max_snap_id {
      Some(snap_id) => existing.id > snap_id
      None => false
    }
    if is_newer_push && !seen.contains(existing.id) {
      seen[existing.id] = ()
      merged.push(existing)
      if existing.timestamp_ms > max_ts {
        max_ts = existing.timestamp_ms
      }
    }
  }
  merged.sort_by((a, b) => {
    if a.id < b.id {
      -1
    } else if a.id > b.id {
      1
    } else {
      0
    }
  })
  let start = if merged.length() > cap { merged.length() - cap } else { 0 }
  let bounded : Array[@app.DiagnosticEntry] = []
  for i in start..<merged.length() {
    bounded.push(merged[i])
  }
  {
    ..self,
    loading: false,
    active_views: snapshot.active_views,
    server_capacity: snapshot.capacity,
    last_timestamp: max_ts,
    server_entries: ReadOnlyArray::from_array(bounded),
  }
}

///|
/// Appends one live `diagnostic_recorded` server entry, deduplicating by `entry.id`
/// and keeping the server cache bounded to `server_capacity`.
pub fn DiagnosticsState::record_server(
  self : DiagnosticsState,
  entry : @app.DiagnosticEntry,
) -> DiagnosticsState {
  if self.server_entries.iter().any(existing => existing.id == entry.id) {
    return self
  }
  let cap = self.server_capacity.to_int()
  let next_entries : Array[@app.DiagnosticEntry] = []
  let keep_existing = cap - 1
  let start = if self.server_entries.length() > keep_existing {
    self.server_entries.length() - keep_existing
  } else {
    0
  }
  for i in start..<self.server_entries.length() {
    next_entries.push(self.server_entries[i])
  }
  next_entries.push(entry)
  let max_ts = if entry.timestamp_ms > self.last_timestamp {
    entry.timestamp_ms
  } else {
    self.last_timestamp
  }
  {
    ..self,
    last_timestamp: max_ts,
    server_entries: ReadOnlyArray::from_array(next_entries),
  }
}

///|
/// Records one local client diagnostic event into the bounded client ring buffer.
/// When `at` is provided (from the imperative browser clock), the entry uses the
/// real wall-clock timestamp (monotonically clamped against prior client entries)
/// so client actions align accurately with server events. When `at` is `None`,
/// falls back to a deterministic monotonic tick for pure unit tests.
pub fn DiagnosticsState::record_client(
  self : DiagnosticsState,
  source~ : @app.DiagnosticSource,
  severity~ : @app.DiagnosticSeverity,
  name~ : String,
  summary~ : String,
  ok~ : Bool = true,
  at~ : @app.UnixMillis? = None,
) -> DiagnosticsState {
  let entry_ts = match at {
    Some(wall) =>
      match self.client_log.entries().last() {
        Some(prev) if prev.timestamp_ms > wall => prev.timestamp_ms
        _ => wall
      }
    None => self.last_timestamp.next()
  }
  let next_last = if entry_ts > self.last_timestamp {
    entry_ts
  } else {
    self.last_timestamp
  }
  let client_log = self.client_log.record(
    at=entry_ts,
    source~,
    severity~,
    name=@app.DiagnosticName::sanitized(name),
    summary~,
    ok~,
  )
  { ..self, last_timestamp: next_last, client_log, }
}

///|
/// Merges all live server and client entries ordered newest-first.
pub fn DiagnosticsState::merged_rows(
  self : DiagnosticsState,
) -> ReadOnlyArray[DiagnosticRow] {
  let rows : Array[DiagnosticRow] = []
  for entry in self.server_entries {
    rows.push({ key: "srv-\{entry.id.to_int64()}", origin: Server, entry, })
  }
  for entry in self.client_log.entries() {
    rows.push({ key: "cli-\{entry.id.to_int64()}", origin: Client, entry, })
  }
  rows.sort_by((a, b) => {
    let ta = a.entry.timestamp_ms.to_int64()
    let tb = b.entry.timestamp_ms.to_int64()
    if ta != tb {
      if tb > ta {
        1
      } else {
        -1
      }
    } else if a.origin != b.origin {
      match a.origin {
        Server => -1
        Client => 1
      }
    } else if b.entry.id > a.entry.id {
      1
    } else if b.entry.id < a.entry.id {
      -1
    } else {
      0
    }
  })
  ReadOnlyArray::from_array(rows)
}

///|
/// Total number of captured entries across server and client buffers.
pub fn DiagnosticsState::total_count(self : DiagnosticsState) -> Int32 {
  self.server_entries.length() + self.client_log.entries().length()
}

///|
/// Total number of live error-severity or failed entries across server and client buffers.
pub fn DiagnosticsState::error_count(self : DiagnosticsState) -> Int32 {
  let mut count = 0
  for entry in self.server_entries {
    if entry.severity is Error || !entry.ok {
      count = count + 1
    }
  }
  for entry in self.client_log.entries() {
    if entry.severity is Error || !entry.ok {
      count = count + 1
    }
  }
  count
}

///|
/// Reports how many live entries have arrived since the feed was paused.
/// Returns `0` while streaming live.
pub fn DiagnosticsState::paused_queued_count(self : DiagnosticsState) -> Int32 {
  match self.stream {
    Live => 0
    Paused(frozen) => {
      let frozen_keys : Map[String, Unit] = Map([])
      for row in frozen {
        frozen_keys[row.key] = ()
      }
      let mut queued = 0
      for row in self.merged_rows() {
        if !frozen_keys.contains(row.key) {
          queued = queued + 1
        }
      }
      queued
    }
  }
}

///|
/// Toggles pause/resume: pausing freezes the currently displayed merged rows while
/// live entries continue accumulating in the underlying ring buffers.
pub fn DiagnosticsState::toggle_pause(
  self : DiagnosticsState,
) -> DiagnosticsState {
  match self.stream {
    Live => { ..self, stream: Paused(self.merged_rows()), }
    Paused(_) => { ..self, stream: Live, }
  }
}

///|
/// Clears local client entries (and clears client entries from any frozen snapshot).
pub fn DiagnosticsState::clear_client(
  self : DiagnosticsState,
) -> DiagnosticsState {
  let stream : DiagnosticsStream = match self.stream {
    Live => Live
    Paused(rows) => Paused(rows.filter(row => row.origin is Server))
  }
  { ..self, client_log: self.client_log.clear(), stream, }
}

///|
/// Returns the visible timeline rows after applying pause snapshot, active category
/// filter, and case-insensitive text search.
pub fn DiagnosticsState::visible_rows(
  self : DiagnosticsState,
) -> ReadOnlyArray[DiagnosticRow] {
  let source_rows = match self.stream {
    Paused(frozen) => frozen
    Live => self.merged_rows()
  }
  let q = lower_case(self.query.trim().to_owned())
  source_rows.filter(row => {
    guard self.filter.matches(row.entry) else { return false }
    if q.is_empty() {
      return true
    }
    lower_case(row.entry.name.as_str()).contains(q) ||
    lower_case(row.entry.summary).contains(q) ||
    lower_case(diagnostic_source_label(row.entry.source)).contains(q)
  })
}
