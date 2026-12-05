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
/// Complete pure state for the in-app Diagnostics Monitor drawer.
#derive(Eq, Debug)
pub struct DiagnosticsState {
  open : Bool
  loading : Bool
  stream : DiagnosticsStream
  filter : DiagnosticFilter
  query : String
  active_views : @app.ViewCount
  server_capacity : @app.DiagnosticCapacity
  last_timestamp : @app.UnixMillis
  server_entries : ReadOnlyArray[@app.DiagnosticEntry]
  client_log : ClientDiagnosticLog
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
    loading: false,
    stream: Live,
    filter: All,
    query: "",
    active_views: @app.ViewCount::zero(),
    server_capacity: @app.DiagnosticCapacity::default(),
    last_timestamp: @app.UnixMillis::zero(),
    server_entries: [],
    client_log: ClientDiagnosticLog(),
  }
}

///|
/// Reports whether the Diagnostics Monitor view is currently paused on a frozen snapshot.
pub fn DiagnosticsState::is_paused(self : DiagnosticsState) -> Bool {
  self.stream is Paused(_)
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
/// Replaces the cached server entries from a `list_diagnostics` snapshot.
pub fn DiagnosticsState::apply_snapshot(
  self : DiagnosticsState,
  snapshot : @app.DiagnosticsSnapshot,
) -> DiagnosticsState {
  let cap = snapshot.capacity.to_int()
  let start = if snapshot.entries.length() > cap {
    snapshot.entries.length() - cap
  } else {
    0
  }
  let bounded : Array[@app.DiagnosticEntry] = []
  let mut max_ts = self.last_timestamp
  for i in start..<snapshot.entries.length() {
    let entry = snapshot.entries[i]
    if entry.timestamp_ms > max_ts {
      max_ts = entry.timestamp_ms
    }
    bounded.push(entry)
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
pub fn DiagnosticsState::record_client(
  self : DiagnosticsState,
  source~ : @app.DiagnosticSource,
  severity~ : @app.DiagnosticSeverity,
  name~ : String,
  summary~ : String,
  ok~ : Bool = true,
) -> DiagnosticsState {
  let next_ts = self.last_timestamp.next()
  let client_log = self.client_log.record(
    at=next_ts,
    source~,
    severity~,
    name=@app.DiagnosticName::sanitized(name),
    summary~,
    ok~,
  )
  { ..self, last_timestamp: next_ts, client_log, }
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
