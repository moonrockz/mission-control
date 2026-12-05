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
  let diag_id = @app.DiagnosticId(id) catch { _ => abort("bad diag id") }
  let timestamp_ms = @app.UnixMillis(ts) catch { _ => abort("bad ts") }
  let diag_name = @app.DiagnosticName::sanitized(name)
  let duration = duration_ms.map(ms => {
    @app.DiagnosticDuration(ms) catch {
      _ => abort("bad duration")
    }
  })
  {
    id: diag_id,
    timestamp_ms,
    source,
    severity,
    name: diag_name,
    summary,
    duration_ms: duration,
    ok,
  }
}

///|
test "ClientDiagnosticLog enforces bounded capacity and monotonic sequence IDs" {
  let cap = @app.DiagnosticCapacity(3) catch { _ => abort("bad cap") }
  let mut log = ClientDiagnosticLog::ClientDiagnosticLog(capacity=cap)
  assert_eq(log.capacity().to_int(), 3)
  assert_eq(log.entries().length(), 0)
  for i in 1..<=5 {
    let ts = @app.UnixMillis(i.to_int64() * 10L) catch { _ => abort("bad ts") }
    log = log.record(
      at=ts,
      source=ClientAction,
      severity=Info,
      name=@app.DiagnosticName::sanitized("action.\{i}"),
      summary="Entry \{i}",
    )
  }
  assert_eq(log.entries().length(), 3)
  assert_eq(log.entries()[0].id.to_int64(), 3L)
  assert_eq(log.entries()[1].id.to_int64(), 4L)
  assert_eq(log.entries()[2].id.to_int64(), 5L)
  // Clearing keeps sequence monotonicity.
  let cleared = log.clear()
  assert_eq(cleared.entries().length(), 0)
  let ts6 = @app.UnixMillis(60L) catch { _ => abort("bad ts") }
  let next = cleared.record(
    at=ts6,
    source=ClientAction,
    severity=Info,
    name=@app.DiagnosticName::sanitized("action.6"),
    summary="After clear",
  )
  assert_eq(next.entries()[0].id.to_int64(), 6L)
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
    active_views: @app.ViewCount(2) catch {
      _ => abort("bad views")
    },
    capacity: @app.DiagnosticCapacity(200) catch {
      _ => abort("bad cap")
    },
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
  assert_eq(view.model.diagnostics.active_views.to_int(), 2)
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
  assert_eq(err_rows[0].entry.name.as_str(), "add_project")

  // Search narrows rows case-insensitively.
  view.send(DiagnosticsFilterChosen(All))
  view.send(DiagnosticsQueryChanged("LIST_PROJECTS"))
  assert_eq(view.model.diagnostics.visible_rows().length(), 1)
  view.send(DiagnosticsQueryChanged(""))

  // Pausing freezes visible rows while live events keep accumulating underneath.
  let count_before_pause = view.model.diagnostics.visible_rows().length()
  view.send(DiagnosticsPauseToggled)
  assert_true(view.model.diagnostics.is_paused())
  view.send(
    DiagnosticRecorded(
      diag_entry(4L, 1030L, source=ServerEvent, name="projects_changed"),
    ),
  )
  assert_eq(view.model.diagnostics.server_entries.length(), 4)
  assert_eq(view.model.diagnostics.visible_rows().length(), count_before_pause)
  view.send(DiagnosticsPauseToggled)
  assert_false(view.model.diagnostics.is_paused())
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
    assert_false(row.entry.name.as_str().contains(secret_code))
    assert_false(row.entry.summary.contains(secret_code))
  }
}
