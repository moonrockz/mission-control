///|
/// Runtime of the supervised child. A custom driver may not report it.
#derive(Eq, Debug)
pub(all) enum ProcessTarget {
  Native
  Wasm
  External
  Unknown
}

///|
fn ProcessTarget::wire_name(self : ProcessTarget) -> String {
  match self {
    Native => "Native"
    Wasm => "Wasm"
    External => "External"
    Unknown => "Unknown"
  }
}

///|
pub impl ToJson for ProcessTarget with fn to_json(self) {
  Json::string(self.wire_name())
}

///|
pub impl @json.FromJson for ProcessTarget with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [Native, Wasm, External, Unknown],
    ProcessTarget::wire_name,
  )
}

///|
/// Supervisor state at sampling time. Running is a hosted CLI turn.
#derive(Eq, Debug)
pub(all) enum ProcessState {
  Idle
  Starting
  Ready
  Busy
  Backoff
  Escalated
  IdleRetiring
  ShuttingDown
  Stopped
  Running
  Unknown
}

///|
fn ProcessState::wire_name(self : ProcessState) -> String {
  match self {
    Idle => "Idle"
    Starting => "Starting"
    Ready => "Ready"
    Busy => "Busy"
    Backoff => "Backoff"
    Escalated => "Escalated"
    IdleRetiring => "IdleRetiring"
    ShuttingDown => "ShuttingDown"
    Stopped => "Stopped"
    Running => "Running"
    Unknown => "Unknown"
  }
}

///|
pub impl ToJson for ProcessState with fn to_json(self) {
  Json::string(self.wire_name())
}

///|
pub impl @json.FromJson for ProcessState with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [
      Idle,
      Starting,
      Ready,
      Busy,
      Backoff,
      Escalated,
      IdleRetiring,
      ShuttingDown,
      Stopped,
      Running,
      Unknown,
    ],
    ProcessState::wire_name,
  )
}

///|
/// Children owned by the current server.
#derive(Eq, Debug)
pub(all) enum ProcessRole {
  AnalysisWorker
  ClaudeCode
  Codex
}

///|
fn ProcessRole::wire_name(self : ProcessRole) -> String {
  match self {
    AnalysisWorker => "AnalysisWorker"
    ClaudeCode => "ClaudeCode"
    Codex => "Codex"
  }
}

///|
pub impl ToJson for ProcessRole with fn to_json(self) {
  Json::string(self.wire_name())
}

///|
pub impl @json.FromJson for ProcessRole with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [AnalysisWorker, ClaudeCode, Codex],
    ProcessRole::wire_name,
  )
}

///|
/// Priority supplied to the pool at submission.
#derive(Eq, Debug)
pub(all) enum WorkPriority {
  Interactive
  Batch
}

///|
fn WorkPriority::wire_name(self : WorkPriority) -> String {
  match self {
    Interactive => "Interactive"
    Batch => "Batch"
  }
}

///|
pub impl ToJson for WorkPriority with fn to_json(self) {
  Json::string(self.wire_name())
}

///|
pub impl @json.FromJson for WorkPriority with fn from_json(json, path) {
  case_of_name(json, path, [Interactive, Batch], WorkPriority::wire_name)
}

///|
/// Sizing policy, independent of the current membership.
#derive(Eq, Debug)
pub(all) enum PoolMode {
  Fixed
  Elastic
}

///|
fn PoolMode::wire_name(self : PoolMode) -> String {
  match self {
    Fixed => "Fixed"
    Elastic => "Elastic"
  }
}

///|
pub impl ToJson for PoolMode with fn to_json(self) {
  Json::string(self.wire_name())
}

///|
pub impl @json.FromJson for PoolMode with fn from_json(json, path) {
  case_of_name(json, path, [Fixed, Elastic], PoolMode::wire_name)
}

///|
/// A short display reference for a workspace. Never transmit its URN or path.
pub fn WorkspaceId::activity_reference(self : WorkspaceId) -> DiagnosticName {
  let digest = @crypto.bytes_to_hex_string(
    @crypto.sha256(@utf8.encode(self.to_string())),
  )
  DiagnosticName::sanitized(digest[:10].to_owned())
}

///|
/// Work selected for execution, without arguments or request contents.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct ActiveWork {
  operation : DiagnosticName
  workspace : DiagnosticName
  priority : WorkPriority
  elapsed : DiagnosticDuration
}

///|
/// A process handle observed from spawn until exit. CPU is in tenths of a percent.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct ChildProcess {
  pid : UInt32
  uptime : DiagnosticDuration
  rss_bytes : UInt64?
  cpu_tenths : UInt32?
}

///|
/// One logical analysis slot or hosted child. A slot can have no child.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct ProcessRow {
  role : ProcessRole
  target : ProcessTarget
  slot : UInt32?
  state : ProcessState
  child : ChildProcess?
  restarts : UInt32
  queued : UInt32
  work : ActiveWork?
  since_activity : DiagnosticDuration?
  countdown : DiagnosticDuration?
}

///|
/// Admission gauges and cumulative totals supplied by a bounded pool.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct AdmissionActivity {
  blocked : UInt32
  refused : UInt64
  expired : UInt64
}

///|
/// Current membership and pressure. Joining or retiring processes can outlive membership.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct PoolActivity {
  mode : PoolMode
  minimum : UInt32
  maximum : UInt32
  members : UInt32
  revision : Int64?
  live : UInt32
  ready : UInt32
  busy : UInt32
  retiring : UInt32
  queued : UInt32
  admission : AdmissionActivity?
}

///|
/// Local inspection only. No pool means the server runs analysis in process.
#derive(Eq, Debug, ToJson)
pub(all) struct ProcessActivity {
  pool : PoolActivity?
  rows : ReadOnlyArray[ProcessRow]
  omitted : UInt32
}

///|
pub impl @json.FromJson for ProcessActivity with fn from_json(json, path) {
  let rows : Array[ProcessRow] = required_field(json, path, "rows")
  guard rows.length() <= 128 else { raise path.error("too many process rows") }
  {
    pool: optional_field(json, path, "pool"),
    rows: ReadOnlyArray::from_array(rows),
    omitted: required_field(json, path, "omitted"),
  }
}
