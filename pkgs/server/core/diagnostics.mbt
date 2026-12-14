///|
/// Maximum length of a diagnostic summary string after truncation.
pub let max_diagnostic_summary_chars : Int32 = 240

///|
/// Closed set of authentication and session diagnostic events.
/// Accepting only closed tags guarantees that raw secrets, 8-digit access codes,
/// link tokens, and session view keys can never enter diagnostic logs.
#derive(Eq, Debug)
pub(all) enum AuthDiagnosticEvent {
  /// Issued a single-use 8-digit access code via `POST /control/code`.
  CodeIssued(@app.Surface)
  /// Issued a 10-minute launch link via `POST /control/link`.
  LinkIssued(@app.Surface)
  /// Exchanged a valid code or link token for a new session via `POST /session/redeem`
  /// or `GET /?access_token=...`.
  SessionRedeemed
  /// Rejected an invalid or expired code/token during redemption.
  InvalidToken
  /// Locked out active access codes after five consecutive failed redemptions.
  LockedOut
  /// Refused a request that lacked a valid session or secret.
  SessionRejected
}

///|
/// Returns `true` when `name` is diagnostic self-traffic (`list_diagnostics`,
/// `list_activity`, `list_process_activity` or `diagnostic_recorded`) that must never be re-recorded
/// or re-broadcast.
pub fn is_diagnostic_self_traffic(name : String) -> Bool {
  name == @app.list_diagnostics.name() ||
  name == @app.list_activity.name() ||
  name == @app.list_process_activity.name() ||
  name == @app.diagnostic_recorded.name()
}

///|
fn truncate_diagnostic_summary(text : String) -> String {
  let buf = StringBuilder()
  let mut count = 0
  for ch in text {
    if count >= max_diagnostic_summary_chars {
      break
    }
    if ch == '\n' || ch == '\r' || ch == '\t' {
      buf.write_char(' ')
    } else {
      buf.write_char(ch)
    }
    count = count + 1
  }
  buf.to_string().trim().to_owned()
}

///|
/// Immutable bounded ring buffer of server diagnostic entries.
#derive(Eq, Debug)
struct DiagnosticLog {
  capacity : @app.DiagnosticCapacity
  next_id : @app.DiagnosticId
  entries : ReadOnlyArray[@app.DiagnosticEntry]
}

///|
/// Creates an empty `DiagnosticLog` with the given positive capacity (default `200`).
pub fn DiagnosticLog::DiagnosticLog(
  capacity~ : @app.DiagnosticCapacity = @app.DiagnosticCapacity::default(),
) -> DiagnosticLog {
  { capacity, next_id: @app.DiagnosticId::first(), entries: [], }
}

///|
/// Returns the maximum number of entries retained in this log.
pub fn DiagnosticLog::capacity(self : DiagnosticLog) -> @app.DiagnosticCapacity {
  self.capacity
}

///|
/// Returns the current retained entries in chronological order (oldest first).
pub fn DiagnosticLog::entries(
  self : DiagnosticLog,
) -> ReadOnlyArray[@app.DiagnosticEntry] {
  self.entries
}

///|
/// Returns the number of entries currently stored in the ring buffer.
pub fn DiagnosticLog::length(self : DiagnosticLog) -> Int32 {
  self.entries.length()
}

///|
/// Returns the next sequence ID that will be assigned.
pub fn DiagnosticLog::next_id(self : DiagnosticLog) -> @app.DiagnosticId {
  self.next_id
}

///|
/// Appends one diagnostic entry, evicting the oldest entries when capacity is
/// exceeded, and returns the updated immutable `DiagnosticLog` plus the entry.
pub fn DiagnosticLog::record(
  self : DiagnosticLog,
  source~ : @app.DiagnosticSource,
  severity~ : @app.DiagnosticSeverity,
  name~ : @app.DiagnosticName,
  summary~ : String,
  duration_ms~ : @app.DiagnosticDuration? = None,
  ok~ : Bool = true,
  at~ : @app.UnixMillis,
) -> (DiagnosticLog, @app.DiagnosticEntry) {
  let entry : @app.DiagnosticEntry = {
    id: self.next_id,
    timestamp_ms: at,
    source,
    severity,
    name,
    summary: truncate_diagnostic_summary(summary),
    duration_ms,
    ok,
  }
  let cap = self.capacity.to_int()
  let keep_from = if self.entries.length() + 1 > cap {
    self.entries.length() + 1 - cap
  } else {
    0
  }
  let next_entries : Array[@app.DiagnosticEntry] = Array(
    capacity=self.entries.length() - keep_from + 1,
  )
  for i in keep_from..<self.entries.length() {
    next_entries.push(self.entries[i])
  }
  next_entries.push(entry)
  (
    {
      capacity: self.capacity,
      next_id: self.next_id.next(),
      entries: ReadOnlyArray::from_array(next_entries),
    },
    entry,
  )
}

///|
fn surface_label(surface : @app.Surface) -> String {
  match surface {
    Browser => "browser"
    Desktop => "desktop"
  }
}

///|
fn auth_diag_name(raw : String) -> @app.DiagnosticName {
  @app.DiagnosticName::sanitized(raw)
}

///|
/// Records a redacted authentication or session lifecycle event.
pub fn DiagnosticLog::record_auth(
  self : DiagnosticLog,
  event : AuthDiagnosticEvent,
  at : @app.UnixMillis,
) -> (DiagnosticLog, @app.DiagnosticEntry) {
  match event {
    CodeIssued(surface) =>
      self.record(
        source=AuthSession,
        severity=Info,
        name=auth_diag_name("code_issued"),
        summary="Issued 8-digit access code for \{surface_label(surface)} view",
        ok=true,
        at~,
      )
    LinkIssued(surface) =>
      self.record(
        source=AuthSession,
        severity=Info,
        name=auth_diag_name("link_issued"),
        summary="Issued launch link for \{surface_label(surface)} view",
        ok=true,
        at~,
      )
    SessionRedeemed =>
      self.record(
        source=AuthSession,
        severity=Info,
        name=auth_diag_name("session_redeemed"),
        summary="Redeemed access credential for new session",
        ok=true,
        at~,
      )
    InvalidToken =>
      self.record(
        source=AuthSession,
        severity=Warn,
        name=auth_diag_name("session_rejected"),
        summary="Rejected invalid or expired access code or token",
        ok=false,
        at~,
      )
    LockedOut =>
      self.record(
        source=AuthSession,
        severity=Error,
        name=auth_diag_name("code_locked_out"),
        summary="Invalidated active access codes after five consecutive failed attempts",
        ok=false,
        at~,
      )
    SessionRejected =>
      self.record(
        source=AuthSession,
        severity=Warn,
        name=auth_diag_name("auth_refused"),
        summary="Refused request without a valid session or secret",
        ok=false,
        at~,
      )
  }
}

///|
/// Builds the wire `DiagnosticsSnapshot` for `list_diagnostics`.
pub fn DiagnosticLog::snapshot(
  self : DiagnosticLog,
  instance~ : @app.InstanceName,
  version~ : @contracts.Version,
  active_views~ : @app.ViewCount,
) -> @app.DiagnosticsSnapshot {
  {
    instance,
    version,
    active_views,
    capacity: self.capacity,
    entries: self.entries,
  }
}

///|
pub extend AuthDiagnosticEvent with Eq::{not_equal, equal}

///|
pub extend AuthDiagnosticEvent with @debug.Debug::{to_repr}

///|
pub extend DiagnosticLog with Eq::{not_equal, equal}

///|
pub extend DiagnosticLog with @debug.Debug::{to_repr}
