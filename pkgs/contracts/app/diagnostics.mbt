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
#derive(Eq, Debug)
pub(all) struct DiagnosticEntry {
  /// Monotonically increasing sequence ID within the producer's ring buffer.
  id : Int64
  /// Milliseconds since the Unix epoch when the event completed.
  timestamp_ms : UnixMillis
  source : DiagnosticSource
  severity : DiagnosticSeverity
  /// Short event or RPC command name (for example `list_projects` or `code_issued`).
  name : String
  /// Redacted human-readable summary of the outcome.
  summary : String
  /// Optional execution duration in milliseconds (for RPC commands).
  duration_ms : Int32?
  /// Whether the operation succeeded (`true`) or was refused/failed (`false`).
  ok : Bool
}

///|
pub impl ToJson for DiagnosticEntry with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("id", @json.to_json(self.id)),
    ("timestamp_ms", self.timestamp_ms.to_json()),
    ("source", self.source.to_json()),
    ("severity", self.severity.to_json()),
    ("name", Json::string(self.name)),
    ("summary", Json::string(self.summary)),
    ("ok", Json::boolean(self.ok)),
  ])
  if self.duration_ms is Some(ms) {
    obj["duration_ms"] = @json.to_json(ms)
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for DiagnosticEntry with fn from_json(json, path) {
  let id : Int64 = required_field(json, path, "id")
  guard id >= 1L else {
    raise path.error("diagnostic entry id must be positive")
  }
  let duration_ms : Int32? = optional_field(json, path, "duration_ms")
  if duration_ms is Some(ms) && ms < 0 {
    raise path.error("diagnostic duration_ms cannot be negative")
  }
  {
    id,
    timestamp_ms: required_field(json, path, "timestamp_ms"),
    source: required_field(json, path, "source"),
    severity: required_field(json, path, "severity"),
    name: required_field(json, path, "name"),
    summary: required_field(json, path, "summary"),
    duration_ms,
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
  active_views : Int32
  capacity : Int32
  entries : ReadOnlyArray[DiagnosticEntry]
}

///|
pub impl ToJson for DiagnosticsSnapshot with fn to_json(self) {
  Json::object({
    "instance": self.instance.to_json(),
    "version": self.version.to_json(),
    "active_views": @json.to_json(self.active_views),
    "capacity": @json.to_json(self.capacity),
    "entries": Json::array(
      self.entries.iter().map(entry => entry.to_json()).collect(),
    ),
  })
}

///|
pub impl @json.FromJson for DiagnosticsSnapshot with fn from_json(json, path) {
  let active_views : Int32 = required_field(json, path, "active_views")
  guard active_views >= 0 else {
    raise path.error("diagnostics active_views cannot be negative")
  }
  let capacity : Int32 = required_field(json, path, "capacity")
  guard capacity >= 1 else {
    raise path.error("diagnostics capacity must be at least 1")
  }
  let entries : Array[DiagnosticEntry] = required_field(json, path, "entries")
  {
    instance: required_field(json, path, "instance"),
    version: required_field(json, path, "version"),
    active_views,
    capacity,
    entries: ReadOnlyArray::from_array(entries),
  }
}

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
