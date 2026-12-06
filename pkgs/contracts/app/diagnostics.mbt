///|
/// Default number of recent diagnostic entries kept in a diagnostic ring buffer.
pub let default_diagnostic_capacity : Int32 = 200

///|
/// Maximum character length permitted for a `DiagnosticName`.
pub let max_diagnostic_name_chars : Int32 = 120

///|
/// Raised when constructing a `DiagnosticId` that is not positive (`>= 1`).
#derive(Eq, Debug)
pub(all) suberror DiagnosticIdError {
  NonPositiveId(Int64)
}

///|
/// Monotonically increasing positive sequence ID (`>= 1`) within a ring buffer.
#derive(Eq, Compare, Hash, Debug)
struct DiagnosticId {
  value : Int64
}

///|
/// Parses a positive diagnostic sequence ID (`>= 1`).
pub fn DiagnosticId::DiagnosticId(
  value : Int64,
) -> DiagnosticId raise DiagnosticIdError {
  guard value >= 1L else { raise NonPositiveId(value) }
  { value, }
}

///|
/// Returns the first sequence ID (`1L`).
pub fn DiagnosticId::first() -> DiagnosticId {
  { value: 1L, }
}

///|
/// Returns the next monotonic sequence ID (`self + 1`).
pub fn DiagnosticId::next(self : DiagnosticId) -> DiagnosticId {
  { value: self.value + 1L, }
}

///|
/// Returns the underlying positive `Int64` value.
pub fn DiagnosticId::to_int64(self : DiagnosticId) -> Int64 {
  self.value
}

///|
pub impl ToJson for DiagnosticId with fn to_json(self) {
  ToJson::to_json(self.value)
}

///|
pub impl @json.FromJson for DiagnosticId with fn from_json(json, path) {
  let value : Int64 = @json.from_json(json, path~)
  DiagnosticId::DiagnosticId(value) catch {
    NonPositiveId(v) =>
      raise path.error("diagnostic entry id \{v} must be positive")
  }
}

///|
/// Raised when constructing a negative `DiagnosticDuration`.
#derive(Eq, Debug)
pub(all) suberror DiagnosticDurationError {
  NegativeDuration(Int32)
}

///|
/// Non-negative RPC or operation execution duration in milliseconds (`>= 0`).
#derive(Eq, Compare, Hash, Debug)
struct DiagnosticDuration {
  value : Int32
}

///|
/// Parses a non-negative duration in milliseconds (`>= 0`).
pub fn DiagnosticDuration::DiagnosticDuration(
  value : Int32,
) -> DiagnosticDuration raise DiagnosticDurationError {
  guard value >= 0 else { raise NegativeDuration(value) }
  { value, }
}

///|
/// Converts an elapsed millisecond delta into a non-negative `DiagnosticDuration`,
/// clamping negative clock deltas to `0` and saturating huge deltas at `Int32::max_value`.
pub fn DiagnosticDuration::of_elapsed(elapsed_ms : Int64) -> DiagnosticDuration {
  if elapsed_ms <= 0L {
    { value: 0, }
  } else if elapsed_ms > 2_147_483_647L {
    { value: 2_147_483_647, }
  } else {
    { value: elapsed_ms.to_int(), }
  }
}

///|
/// Returns the underlying non-negative millisecond count.
pub fn DiagnosticDuration::to_int(self : DiagnosticDuration) -> Int32 {
  self.value
}

///|
pub impl ToJson for DiagnosticDuration with fn to_json(self) {
  ToJson::to_json(self.value)
}

///|
pub impl @json.FromJson for DiagnosticDuration with fn from_json(json, path) {
  let value : Int32 = @json.from_json(json, path~)
  DiagnosticDuration::DiagnosticDuration(value) catch {
    NegativeDuration(v) =>
      raise path.error("diagnostic duration_ms \{v} cannot be negative")
  }
}

///|
/// Raised when constructing a non-positive `DiagnosticCapacity`.
#derive(Eq, Debug)
pub(all) suberror DiagnosticCapacityError {
  NonPositiveCapacity(Int32)
}

///|
/// Positive maximum entry capacity (`>= 1`) for a bounded diagnostic ring buffer.
#derive(Eq, Compare, Hash, Debug)
struct DiagnosticCapacity {
  value : Int32
}

///|
/// Parses a positive ring-buffer capacity (`>= 1`).
pub fn DiagnosticCapacity::DiagnosticCapacity(
  value : Int32,
) -> DiagnosticCapacity raise DiagnosticCapacityError {
  guard value >= 1 else { raise NonPositiveCapacity(value) }
  { value, }
}

///|
/// Returns the default diagnostic ring-buffer capacity (`200`).
pub fn DiagnosticCapacity::default() -> DiagnosticCapacity {
  { value: default_diagnostic_capacity, }
}

///|
/// Returns the positive integer capacity.
pub fn DiagnosticCapacity::to_int(self : DiagnosticCapacity) -> Int32 {
  self.value
}

///|
pub impl ToJson for DiagnosticCapacity with fn to_json(self) {
  ToJson::to_json(self.value)
}

///|
pub impl @json.FromJson for DiagnosticCapacity with fn from_json(json, path) {
  let value : Int32 = @json.from_json(json, path~)
  DiagnosticCapacity::DiagnosticCapacity(value) catch {
    NonPositiveCapacity(v) =>
      raise path.error("diagnostics capacity \{v} must be at least 1")
  }
}

///|
/// Raised when constructing a negative `ViewCount`.
#derive(Eq, Debug)
pub(all) suberror ViewCountError {
  NegativeViewCount(Int32)
}

///|
/// Non-negative count of connected UI views (`>= 0`).
#derive(Eq, Compare, Hash, Debug)
struct ViewCount {
  value : Int32
}

///|
/// Parses a non-negative connected view count (`>= 0`).
pub fn ViewCount::ViewCount(value : Int32) -> ViewCount raise ViewCountError {
  guard value >= 0 else { raise NegativeViewCount(value) }
  { value, }
}

///|
/// Returns zero active views (`0`).
pub fn ViewCount::zero() -> ViewCount {
  { value: 0, }
}

///|
/// Returns the underlying non-negative integer count.
pub fn ViewCount::to_int(self : ViewCount) -> Int32 {
  self.value
}

///|
pub impl ToJson for ViewCount with fn to_json(self) {
  ToJson::to_json(self.value)
}

///|
pub impl @json.FromJson for ViewCount with fn from_json(json, path) {
  let value : Int32 = @json.from_json(json, path~)
  ViewCount::ViewCount(value) catch {
    NegativeViewCount(v) =>
      raise path.error("diagnostics active_views \{v} cannot be negative")
  }
}

///|
/// Raised when constructing a `DiagnosticName` that breaks its boundary rules.
#derive(Eq, Debug)
pub(all) suberror DiagnosticNameError {
  EmptyName
  NameTooLong(Int32)
  NameContainsControlChar(String)
}

///|
fn is_diag_control_char(ch : Char) -> Bool {
  ch < ' ' || ch == '\u{7f}'
}

///|
/// Bounded non-empty single-line printable event or command name (`1..=120` chars).
#derive(Eq, Compare, Hash, Debug)
struct DiagnosticName {
  text : String
}

///|
/// Parses a trimmed single-line printable diagnostic name (`1..=120` chars).
pub fn DiagnosticName::DiagnosticName(
  text : String,
) -> DiagnosticName raise DiagnosticNameError {
  let trimmed = text.trim().to_owned()
  guard !trimmed.is_empty() else { raise EmptyName }
  let len = trimmed.iter().count()
  guard len <= max_diagnostic_name_chars else { raise NameTooLong(len) }
  guard !trimmed.iter().any(is_diag_control_char) else {
    raise NameContainsControlChar(trimmed)
  }
  { text: trimmed, }
}

///|
/// Normalizes an untrusted event or command name at the boundary into a valid
/// single-line `DiagnosticName`, replacing control characters and truncating
/// to `max_diagnostic_name_chars` (falling back to `"unknown"` when empty).
pub fn DiagnosticName::sanitized(
  text : String,
  fallback~ : String = "unknown",
) -> DiagnosticName {
  let buf = StringBuilder()
  let mut count = 0
  for ch in text {
    if count >= max_diagnostic_name_chars {
      break
    }
    if is_diag_control_char(ch) {
      buf.write_char(' ')
    } else {
      buf.write_char(ch)
    }
    count = count + 1
  }
  let cleaned = buf.to_string().trim().to_owned()
  if cleaned.is_empty() {
    DiagnosticName::DiagnosticName(fallback) catch {
      _ => { text: "unknown", }
    }
  } else {
    { text: cleaned, }
  }
}

///|
/// Returns the validated single-line diagnostic name string.
pub fn DiagnosticName::as_str(self : DiagnosticName) -> String {
  self.text
}

///|
pub impl ToJson for DiagnosticName with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for DiagnosticName with fn from_json(json, path) {
  let raw : String = @json.from_json(json, path~)
  DiagnosticName::DiagnosticName(raw) catch {
    EmptyName => raise path.error("diagnostic name cannot be empty")
    NameTooLong(len) =>
      raise path.error(
        "diagnostic name length \{len} exceeds \{max_diagnostic_name_chars}",
      )
    NameContainsControlChar(_) =>
      raise path.error("diagnostic name cannot contain control characters")
  }
}

///|
/// Category of a diagnostic event recorded by the server or web client.
#derive(Eq, Debug)
pub(all) enum DiagnosticSource {
  /// Server startup, shutdown, or background runtime lifecycle event.
  ServerLifecycle
  /// Server RPC command invocation handled by `App::call`.
  RpcCommand
  /// Server broadcast event published to connected views.
  ServerEvent
  /// Authentication, access-code, or session redemption outcome.
  AuthSession
  /// User-initiated action or navigation transition in the UI.
  ClientAction
  /// Browser/desktop WebSocket connection state transition.
  ClientConnection
}

///|
fn DiagnosticSource::json_name(self : DiagnosticSource) -> String {
  match self {
    ServerLifecycle => "server_lifecycle"
    RpcCommand => "rpc_command"
    ServerEvent => "server_event"
    AuthSession => "auth_session"
    ClientAction => "client_action"
    ClientConnection => "client_connection"
  }
}

///|
pub impl ToJson for DiagnosticSource with fn to_json(self) {
  Json::string(self.json_name())
}

///|
pub impl @json.FromJson for DiagnosticSource with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [
      ServerLifecycle,
      RpcCommand,
      ServerEvent,
      AuthSession,
      ClientAction,
      ClientConnection,
    ],
    DiagnosticSource::json_name,
  )
}

///|
/// Severity level of one diagnostic entry.
#derive(Eq, Debug)
pub(all) enum DiagnosticSeverity {
  /// Routine operational event.
  Info
  /// Refusal, validation warning, or degraded state.
  Warn
  /// Failure or rejected security check.
  Error
}

///|
fn DiagnosticSeverity::json_name(self : DiagnosticSeverity) -> String {
  match self {
    Info => "info"
    Warn => "warn"
    Error => "error"
  }
}

///|
pub impl ToJson for DiagnosticSeverity with fn to_json(self) {
  Json::string(self.json_name())
}

///|
pub impl @json.FromJson for DiagnosticSeverity with fn from_json(json, path) {
  case_of_name(json, path, [Info, Warn, Error], DiagnosticSeverity::json_name)
}

///|
/// Wire DTO for one redacted diagnostic event emitted by the server or client.
/// Never carries secrets, access codes, link tokens, session cookies, or view keys.
/// Every constrained field uses a validated domain value type; `summary` is free
/// human-readable prose bounded by the recording ring buffer.
#derive(Eq, Debug)
pub(all) struct DiagnosticEntry {
  /// Monotonically increasing positive sequence ID within the producer's ring buffer.
  id : DiagnosticId
  /// Milliseconds since the Unix epoch when the event completed.
  timestamp_ms : UnixMillis
  source : DiagnosticSource
  severity : DiagnosticSeverity
  /// Short single-line event or RPC command name (for example `list_projects`).
  name : DiagnosticName
  /// Redacted human-readable summary of the outcome.
  summary : String
  /// Optional non-negative execution duration in milliseconds (for RPC commands).
  duration_ms : DiagnosticDuration?
  /// Whether the operation succeeded (`true`) or was refused/failed (`false`).
  ok : Bool
}

///|
pub impl ToJson for DiagnosticEntry with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("id", self.id.to_json()),
    ("timestamp_ms", self.timestamp_ms.to_json()),
    ("source", self.source.to_json()),
    ("severity", self.severity.to_json()),
    ("name", self.name.to_json()),
    ("summary", Json::string(self.summary)),
    ("ok", Json::boolean(self.ok)),
  ])
  if self.duration_ms is Some(ms) {
    obj["duration_ms"] = ms.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for DiagnosticEntry with fn from_json(json, path) {
  {
    id: required_field(json, path, "id"),
    timestamp_ms: required_field(json, path, "timestamp_ms"),
    source: required_field(json, path, "source"),
    severity: required_field(json, path, "severity"),
    name: required_field(json, path, "name"),
    summary: required_field(json, path, "summary"),
    duration_ms: optional_field(json, path, "duration_ms"),
    ok: required_field(json, path, "ok"),
  }
}

///|
/// Wire DTO returned by `list_diagnostics`, capturing the server's bounded
/// diagnostic ring buffer and runtime metadata.
#derive(Eq, Debug)
pub(all) struct DiagnosticsSnapshot {
  instance : InstanceName
  version : @contracts.Version
  active_views : ViewCount
  capacity : DiagnosticCapacity
  entries : ReadOnlyArray[DiagnosticEntry]
}

///|
pub impl ToJson for DiagnosticsSnapshot with fn to_json(self) {
  Json::object({
    "instance": self.instance.to_json(),
    "version": self.version.to_json(),
    "active_views": self.active_views.to_json(),
    "capacity": self.capacity.to_json(),
    "entries": Json::array(
      self.entries.iter().map(entry => entry.to_json()).collect(),
    ),
  })
}

///|
pub impl @json.FromJson for DiagnosticsSnapshot with fn from_json(json, path) {
  let entries : Array[DiagnosticEntry] = required_field(json, path, "entries")
  {
    instance: required_field(json, path, "instance"),
    version: required_field(json, path, "version"),
    active_views: required_field(json, path, "active_views"),
    capacity: required_field(json, path, "capacity"),
    entries: ReadOnlyArray::from_array(entries),
  }
}

///|
pub extend DiagnosticIdError with Eq::{not_equal, equal}

///|
pub extend DiagnosticIdError with @debug.Debug::{to_repr}

///|
pub extend DiagnosticId with Eq::{not_equal, equal}

///|
pub extend DiagnosticId with Compare::{compare, op_lt, op_le, op_gt, op_ge}

///|
pub extend DiagnosticId with Hash::{hash, hash_combine}

///|
pub extend DiagnosticId with @debug.Debug::{to_repr}

///|
pub extend DiagnosticId with ToJson::{to_json}

///|
pub extend DiagnosticId with @json.FromJson::{from_json}

///|
pub extend DiagnosticDurationError with Eq::{not_equal, equal}

///|
pub extend DiagnosticDurationError with @debug.Debug::{to_repr}

///|
pub extend DiagnosticDuration with Eq::{not_equal, equal}

///|
pub extend DiagnosticDuration with Compare::{
  compare,
  op_lt,
  op_le,
  op_gt,
  op_ge,
}

///|
pub extend DiagnosticDuration with Hash::{hash, hash_combine}

///|
pub extend DiagnosticDuration with @debug.Debug::{to_repr}

///|
pub extend DiagnosticDuration with ToJson::{to_json}

///|
pub extend DiagnosticDuration with @json.FromJson::{from_json}

///|
pub extend DiagnosticCapacityError with Eq::{not_equal, equal}

///|
pub extend DiagnosticCapacityError with @debug.Debug::{to_repr}

///|
pub extend DiagnosticCapacity with Eq::{not_equal, equal}

///|
pub extend DiagnosticCapacity with Compare::{
  compare,
  op_lt,
  op_le,
  op_gt,
  op_ge,
}

///|
pub extend DiagnosticCapacity with Hash::{hash, hash_combine}

///|
pub extend DiagnosticCapacity with @debug.Debug::{to_repr}

///|
pub extend DiagnosticCapacity with ToJson::{to_json}

///|
pub extend DiagnosticCapacity with @json.FromJson::{from_json}

///|
pub extend ViewCountError with Eq::{not_equal, equal}

///|
pub extend ViewCountError with @debug.Debug::{to_repr}

///|
pub extend ViewCount with Eq::{not_equal, equal}

///|
pub extend ViewCount with Compare::{compare, op_lt, op_le, op_gt, op_ge}

///|
pub extend ViewCount with Hash::{hash, hash_combine}

///|
pub extend ViewCount with @debug.Debug::{to_repr}

///|
pub extend ViewCount with ToJson::{to_json}

///|
pub extend ViewCount with @json.FromJson::{from_json}

///|
pub extend DiagnosticNameError with Eq::{not_equal, equal}

///|
pub extend DiagnosticNameError with @debug.Debug::{to_repr}

///|
pub extend DiagnosticName with Eq::{not_equal, equal}

///|
pub extend DiagnosticName with Compare::{compare, op_lt, op_le, op_gt, op_ge}

///|
pub extend DiagnosticName with Hash::{hash, hash_combine}

///|
pub extend DiagnosticName with @debug.Debug::{to_repr}

///|
pub extend DiagnosticName with ToJson::{to_json}

///|
pub extend DiagnosticName with @json.FromJson::{from_json}

///|
pub extend DiagnosticSource with Eq::{not_equal, equal}

///|
pub extend DiagnosticSource with @debug.Debug::{to_repr}

///|
pub extend DiagnosticSource with ToJson::{to_json}

///|
pub extend DiagnosticSource with @json.FromJson::{from_json}

///|
pub extend DiagnosticSeverity with Eq::{not_equal, equal}

///|
pub extend DiagnosticSeverity with @debug.Debug::{to_repr}

///|
pub extend DiagnosticSeverity with ToJson::{to_json}

///|
pub extend DiagnosticSeverity with @json.FromJson::{from_json}

///|
pub extend DiagnosticEntry with Eq::{not_equal, equal}

///|
pub extend DiagnosticEntry with @debug.Debug::{to_repr}

///|
pub extend DiagnosticEntry with ToJson::{to_json}

///|
pub extend DiagnosticEntry with @json.FromJson::{from_json}

///|
pub extend DiagnosticsSnapshot with Eq::{not_equal, equal}

///|
pub extend DiagnosticsSnapshot with @debug.Debug::{to_repr}

///|
pub extend DiagnosticsSnapshot with ToJson::{to_json}

///|
pub extend DiagnosticsSnapshot with @json.FromJson::{from_json}
