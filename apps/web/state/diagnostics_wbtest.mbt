// Whitebox tests for the pure bounded Diagnostics Monitor state and TEA transitions.

///|
fn diag_entry(
  id : Int64,
  ts : Int64,
  source~ : @app.DiagnosticSource = RpcCommand,
  severity~ : @app.DiagnosticSeverity = Info,
  name~ : String = "list_projects",
  summary~ : String = "Completed list_projects",
  duration_ms~ : Int32? = Some(5),
  ok~ : Bool = true,
) -> @app.DiagnosticEntry {
  let timestamp_ms = @app.UnixMillis(ts) catch { _ => abort("bad ts") }
  { id, timestamp_ms, source, severity, name, summary, duration_ms, ok, }
}

///|
test "ClientDiagnosticLog enforces bounded capacity and monotonic sequence IDs" {
  let mut log = ClientDiagnosticLog::empty(capacity=3)
  assert_eq(log.capacity(), 3)
  assert_eq(log.entries().length(), 0)
  for i in 1..<=5 {
    log = log.record(
      timestamp_ms=i.to_int64() * 10L,
      source=ClientAction,
      severity=Info,
      name="action.\{i}",
      summary="Entry \{i}",
    )
  }
  assert_eq(log.entries().length(), 3)
  assert_eq(log.entries()[0].id, 3L)
  assert_eq(log.entries()[1].id, 4L)
  assert_eq(log.entries()[2].id, 5L)
  // Clearing keeps sequence monotonicity.
  let cleared = log.clear()
  assert_eq(cleared.entries().length(), 0)
  let next = cleared.record(
    timestamp_ms=60L,
    source=ClientAction,
    severity=Info,
    name="action.6",
    summary="After clear",
  )
  assert_eq(next.entries()[0].id, 6L)
}

///|
test "opening Diagnostics fetches server snapshot, merges live push, deduplicates, and supports pause/filter/search" {
  let view = connected_view()
  // Open via unified ActionChosen (works from status bar and command palette).
  view.send(ActionChosen(ToggleDiagnostics(true)))
  assert_true(view.model.diagnostics.open)
  assert_true(view.model.diagnostics.loading)
  assert_eq(view.waiting(), ["app:list_diagnostics"])
  let inst = @app.InstanceName("default") catch { _ => abort("bad inst") }
  let ver = @contracts.Version::Version("0.7.0") catch { _ => abort("bad ver") }
  let snap : @app.DiagnosticsSnapshot = {
    instance: inst,
    version: ver,
    active_views: 2,
    capacity: 200,
    entries: [
      diag_entry(
        1L,
        1000L,
        source=ServerLifecycle,
        name="server.started",
        summary="Mission Control started",
      ),
      diag_entry(
        2L,
        1010L,
        source=RpcCommand,
        name="list_projects",
        duration_ms=Some(4),
      ),
    ],
  }
  view.reply("list_diagnostics", snap)
  assert_false(view.model.diagnostics.loading)
  assert_eq(view.model.diagnostics.active_views, 2)
  assert_eq(view.model.diagnostics.server_entries.length(), 2)

  // Live push appends new entry and deduplicates repeated IDs.
  let live_err = diag_entry(
    3L,
    1020L,
    source=RpcCommand,
    severity=Error,
    name="add_project",
    summary="Folder does not exist",
    duration_ms=Some(2),
    ok=false,
  )
  view.send(DiagnosticRecorded(live_err))
  view.send(DiagnosticRecorded(live_err))
  assert_eq(view.model.diagnostics.server_entries.length(), 3)
  assert_eq(view.model.diagnostics.error_count(), 1)

  // Errors filter shows only errors.
  view.send(DiagnosticsFilterChosen(Errors))
  let err_rows = view.model.diagnostics.visible_rows()
  assert_eq(err_rows.length(), 1)
  assert_eq(err_rows[0].entry.name, "add_project")

  // Search narrows rows case-insensitively.
  view.send(DiagnosticsFilterChosen(All))
  view.send(DiagnosticsQueryChanged("LIST_PROJECTS"))
  assert_eq(view.model.diagnostics.visible_rows().length(), 1)
  view.send(DiagnosticsQueryChanged(""))

  // Pausing freezes visible rows while live events keep accumulating underneath.
  let count_before_pause = view.model.diagnostics.visible_rows().length()
  view.send(DiagnosticsPauseToggled)
  assert_true(view.model.diagnostics.paused)
  view.send(
    DiagnosticRecorded(
      diag_entry(4L, 1030L, source=ServerEvent, name="projects_changed"),
    ),
  )
  assert_eq(view.model.diagnostics.server_entries.length(), 4)
  assert_eq(view.model.diagnostics.visible_rows().length(), count_before_pause)
  view.send(DiagnosticsPauseToggled)
  assert_false(view.model.diagnostics.paused)
  assert_eq(
    view.model.diagnostics.visible_rows().length(),
    count_before_pause + 1,
  )

  // Clear clears client entries while preserving server entries.
  assert_true(view.model.diagnostics.client_log.entries().length() > 0)
  view.send(DiagnosticsCleared)
  assert_eq(view.model.diagnostics.client_log.entries().length(), 0)
  assert_eq(view.model.diagnostics.server_entries.length(), 4)

  // Escape closes Diagnostics when no modal dialog or overlay is open.
  assert_true(
    view.model.shortcut_msg(DismissOverlay) is Some(DiagnosticsClosed),
  )
  view.send(DiagnosticsClosed)
  assert_false(view.model.diagnostics.open)
}

///|
test "Diagnostics toggle stays enabled when disconnected or stopped and never leaks reconnect credentials" {
  let view = TestView()
  view.send(ConnectionChanged(Restarted))
  assert_true(ToggleDiagnostics(true).enabled(view.model))
  view.send(ActionChosen(ToggleDiagnostics(true)))
  assert_true(view.model.diagnostics.open)
  // No RPC sent while disconnected.
  assert_eq(view.waiting(), [])

  // Submit a reconnect access code and confirm the raw secret never appears in diagnostics.
  let secret_code = "91827364"
  view.send(ReconnectOpened)
  view.send(ReconnectDigitTyped(0, secret_code))
  view.send(ReconnectSubmitted)
  view.send(ReconnectFailed("That access code is not valid."))
  for row in view.model.diagnostics.visible_rows() {
    assert_false(row.entry.name.contains(secret_code))
    assert_false(row.entry.summary.contains(secret_code))
  }
}
