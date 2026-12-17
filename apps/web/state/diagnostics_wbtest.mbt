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

///|
test "wall-clock timestamps align client and server diagnostics newest-first and survive snapshot merge" {
  let base_ts = 1_796_508_000_000L
  let wall = (offset : Int64) => {
    @app.UnixMillis(base_ts + offset) catch {
      _ => abort("bad wall ts")
    }
  }
  let mut model = Model(
    surface=Browser,
    instance=@app.InstanceName("dev") catch { _ => abort("bad inst") },
    primary_sidebar=Shown,
    window=Wide,
  )
  // Early client connection event gets a real wall-clock timestamp (not #1).
  model = step(model, ConnectionChanged(Connected), now=Some(wall(100L))).0
  let conn_rows = model.diagnostics.visible_rows()
  assert_eq(conn_rows.length(), 1)
  assert_eq(conn_rows[0].entry.timestamp_ms.to_int64(), base_ts + 100L)

  // Live server diagnostic arrives while list_diagnostics is in flight.
  model = step(
      model,
      DiagnosticRecorded(
        diag_entry(5L, base_ts + 500L, source=RpcCommand, name="open_project"),
      ),
      now=Some(wall(501L)),
    ).0
  assert_eq(
    model.diagnostics.visible_rows()[0].entry.name.as_str(),
    "open_project",
  )

  // Older server snapshot [1..4] arrives later: apply_snapshot merges without
  // dropping the newer live entry (id 5) or duplicating entries.
  let snap : @app.DiagnosticsSnapshot = {
    instance: @app.InstanceName("dev") catch {
      _ => abort("bad inst")
    },
    version: @contracts.Version::Version("0.7.0") catch {
      _ => abort("bad ver")
    },
    active_views: @app.ViewCount(1) catch {
      _ => abort("bad views")
    },
    capacity: @app.DiagnosticCapacity(200) catch {
      _ => abort("bad cap")
    },
    entries: [
      diag_entry(
        1L,
        base_ts + 50L,
        source=ServerLifecycle,
        name="server_started",
      ),
      diag_entry(2L, base_ts + 150L, source=RpcCommand, name="list_projects"),
    ],
  }
  model = step(model, DiagnosticsLoaded(snap), now=Some(wall(510L))).0
  assert_eq(model.diagnostics.server_entries.length(), 3)
  assert_true(
    model.diagnostics.server_entries.iter().any(e => e.id.to_int64() == 5L),
  )

  // Later client click gets real wall-clock timestamp (base + 1200) and appears
  // immediately at index 0 above earlier server entries.
  model = step(model, PlanViewChosen(Bpmn), now=Some(wall(1200L))).0
  let rows = model.diagnostics.visible_rows()
  assert_eq(rows[0].origin, Client)
  assert_eq(rows[0].entry.name.as_str(), "ui.plan_view")
  assert_eq(rows[0].entry.timestamp_ms.to_int64(), base_ts + 1200L)
  assert_eq(rows[1].origin, Server)
  assert_eq(rows[1].entry.name.as_str(), "open_project")
  // Early client connection (base + 100) is chronologically between list_projects
  // (base + 150) and server_started (base + 50), not buried at #1.
  assert_eq(rows[2].entry.name.as_str(), "list_projects")
  assert_eq(rows[3].entry.name.as_str(), "connection.connected")
  assert_eq(rows[4].entry.name.as_str(), "server_started")
}

///|
test "interactive UI controls, palette execution, settings, dialogs, and pause queue count update live" {
  let view = connected_view()
  view.send(ActionChosen(ToggleDiagnostics(true)))
  let before_top = view.model.diagnostics.visible_rows()[0].entry.name.as_str()
  assert_eq(before_top, "action.diagnostics")

  // Plan view, Review mode, Live inspector close, Settings, Appearance, Palette.
  view.send(PlanViewChosen(StateMachine))
  assert_eq(
    view.model.diagnostics.visible_rows()[0].entry.name.as_str(),
    "ui.plan_view",
  )

  view.send(ReadModeChosen(Source))
  assert_eq(
    view.model.diagnostics.visible_rows()[0].entry.name.as_str(),
    "ui.review_mode",
  )

  view.send(LiveIntentOpened("change-42", "trigger-42"))
  assert_eq(
    view.model.diagnostics.visible_rows()[0].entry.name.as_str(),
    "ui.open_live_inspector",
  )
  view.send(CloseLiveInspector)
  assert_eq(
    view.model.diagnostics.visible_rows()[0].entry.name.as_str(),
    "ui.close_live_inspector",
  )

  view.send(LiveDocSelected(2))
  assert_eq(
    view.model.diagnostics.visible_rows()[0].entry.name.as_str(),
    "ui.select_live_doc",
  )

  view.send(OpenSettingsTab(Appearance))
  assert_eq(
    view.model.diagnostics.visible_rows()[0].entry.name.as_str(),
    "ui.open_settings",
  )
  view.send(SettingsTabChosen(Mounts))
  assert_eq(
    view.model.diagnostics.visible_rows()[0].entry.name.as_str(),
    "ui.settings_tab",
  )
  view.send(AppearanceCycled)
  assert_eq(
    view.model.diagnostics.visible_rows()[0].entry.name.as_str(),
    "ui.appearance",
  )
  view.send(CloseSettings)
  assert_eq(
    view.model.diagnostics.visible_rows()[0].entry.name.as_str(),
    "ui.close_settings",
  )

  // Command palette open + Enter records the executed action.
  view.send(PaletteOpened)
  assert_eq(
    view.model.diagnostics.visible_rows()[0].entry.name.as_str(),
    "ui.palette_opened",
  )
  view.send(PaletteTyped("settings"))
  // Per-keystroke PaletteTyped must NOT emit a diagnostic row.
  assert_eq(
    view.model.diagnostics.visible_rows()[0].entry.name.as_str(),
    "ui.palette_opened",
  )
  let seen = actions(view.model)
  view.send(PaletteEntered(seen~))
  assert_eq(
    view.model.diagnostics.visible_rows()[0].entry.name.as_str(),
    "action.settings",
  )
  view.send(CloseSettings)

  // Dialog open + close records dialog dismissal without noise.
  view.send(ActionChosen(AddProject))
  view.send(PathTyped("/tmp/demo"))
  assert_eq(
    view.model.diagnostics.visible_rows()[0].entry.name.as_str(),
    "action.add",
  )
  view.send(CloseDialog)
  assert_eq(
    view.model.diagnostics.visible_rows()[0].entry.name.as_str(),
    "ui.dialog_closed",
  )

  // Pausing freezes visible rows and tracks exact queued count until resumed.
  view.send(DiagnosticsPauseToggled)
  assert_eq(view.model.diagnostics.paused_queued_count(), 0)
  let frozen_len = view.model.diagnostics.visible_rows().length()
  view.send(PlanViewChosen(Intents))
  view.send(
    DiagnosticRecorded(
      diag_entry(99L, 9_999_999_999L, source=RpcCommand, name="open_workspace"),
    ),
  )
  assert_eq(view.model.diagnostics.visible_rows().length(), frozen_len)
  assert_eq(view.model.diagnostics.paused_queued_count(), 2)
  view.send(DiagnosticsPauseToggled)
  assert_eq(view.model.diagnostics.paused_queued_count(), 0)
  assert_eq(view.model.diagnostics.visible_rows().length(), frozen_len + 2)
}

///|
test "DiagnosticsHeight clamps raw values and steps within bounds" {
  assert_eq(DiagnosticsHeight::default().pixels(), default_diagnostics_height)
  assert_eq(DiagnosticsHeight::clamped(50).pixels(), min_diagnostics_height)
  assert_eq(
    DiagnosticsHeight::clamped(min_diagnostics_height - 1).pixels(),
    min_diagnostics_height,
  )
  assert_eq(
    DiagnosticsHeight::clamped(min_diagnostics_height).pixels(),
    min_diagnostics_height,
  )
  assert_eq(DiagnosticsHeight::clamped(420).pixels(), 420)
  assert_eq(
    DiagnosticsHeight::clamped(max_diagnostics_height).pixels(),
    max_diagnostics_height,
  )
  assert_eq(
    DiagnosticsHeight::clamped(max_diagnostics_height + 1).pixels(),
    max_diagnostics_height,
  )
  assert_eq(DiagnosticsHeight::clamped(2000).pixels(), max_diagnostics_height)

  let near_min = DiagnosticsHeight::clamped(min_diagnostics_height + 8)
  assert_eq(near_min.step_by(-16).pixels(), min_diagnostics_height)
  assert_eq(near_min.step_by(16).pixels(), min_diagnostics_height + 24)
  let near_max = DiagnosticsHeight::clamped(max_diagnostics_height - 10)
  assert_eq(near_max.step_by(48).pixels(), max_diagnostics_height)
}

///|
test "diagnostics_splitter_key maps arrow, shift, home, end, and reset keys" {
  let h = DiagnosticsHeight::clamped(300)
  assert_true(
    diagnostics_splitter_key(key="ArrowUp", shift=false, h)
    is Some(DiagnosticsResized(next)) &&
    next.pixels() == 316,
  )
  assert_true(
    diagnostics_splitter_key(key="ArrowDown", shift=false, h)
    is Some(DiagnosticsResized(next)) &&
    next.pixels() == 284,
  )
  assert_true(
    diagnostics_splitter_key(key="ArrowUp", shift=true, h)
    is Some(DiagnosticsResized(next)) &&
    next.pixels() == 348,
  )
  assert_true(
    diagnostics_splitter_key(key="ArrowDown", shift=true, h)
    is Some(DiagnosticsResized(next)) &&
    next.pixels() == 252,
  )
  assert_true(
    diagnostics_splitter_key(key="Home", shift=false, h)
    is Some(DiagnosticsResized(next)) &&
    next.pixels() == min_diagnostics_height,
  )
  assert_true(
    diagnostics_splitter_key(key="End", shift=false, h)
    is Some(DiagnosticsResized(next)) &&
    next.pixels() == max_diagnostics_height,
  )
  assert_true(
    diagnostics_splitter_key(key="Enter", shift=false, h)
    is Some(DiagnosticsHeightReset),
  )
  assert_true(
    diagnostics_splitter_key(key="0", shift=false, h)
    is Some(DiagnosticsHeightReset),
  )
  assert_true(diagnostics_splitter_key(key="Tab", shift=false, h) is None)
}

///|
test "Diagnostics maximize preserves restore height and resize or reset exits maximized" {
  let view = connected_view()
  view.send(ActionChosen(ToggleDiagnostics(true)))
  assert_false(view.model.diagnostics.is_maximized())
  assert_eq(
    view.model.diagnostics.height().pixels(),
    default_diagnostics_height,
  )

  // Resize while docked (with clamping).
  view.send(DiagnosticsResized(DiagnosticsHeight::clamped(460)))
  assert_eq(
    view.model.diagnostics.layout,
    Docked(DiagnosticsHeight::clamped(460)),
  )
  assert_eq(view.model.diagnostics.height().pixels(), 460)

  // Maximize preserves 460 as restore height and blocks background shortcuts.
  view.send(DiagnosticsMaximizeToggled)
  assert_true(view.model.diagnostics.is_maximized())
  assert_eq(
    view.model.diagnostics.layout,
    Maximized(restore=DiagnosticsHeight::clamped(460)),
  )
  assert_eq(view.model.diagnostics.height().pixels(), 460)
  assert_true(view.model.shortcut_msg(SelectStrip(Delivery)) is None)
  assert_true(
    view.model.shortcut_msg(DismissOverlay) is Some(DiagnosticsClosed),
  )

  // Restore returns cleanly to Docked(460).
  view.send(DiagnosticsMaximizeToggled)
  assert_false(view.model.diagnostics.is_maximized())
  assert_eq(
    view.model.diagnostics.layout,
    Docked(DiagnosticsHeight::clamped(460)),
  )

  // Dragging / resizing while maximized exits maximized into clamped Docked height.
  view.send(DiagnosticsMaximizeToggled)
  assert_true(view.model.diagnostics.is_maximized())
  view.send(DiagnosticsResized(DiagnosticsHeight::clamped(9999)))
  assert_false(view.model.diagnostics.is_maximized())
  assert_eq(
    view.model.diagnostics.layout,
    Docked(DiagnosticsHeight::clamped(max_diagnostics_height)),
  )

  // Reset while maximized returns to Docked(default).
  view.send(DiagnosticsMaximizeToggled)
  assert_true(view.model.diagnostics.is_maximized())
  view.send(DiagnosticsHeightReset)
  assert_false(view.model.diagnostics.is_maximized())
  assert_eq(view.model.diagnostics.layout, Docked(DiagnosticsHeight::default()))

  // Layout controls continue working even after the server stops.
  view.send(ConnectionChanged(Stopped))
  view.send(DiagnosticsResized(DiagnosticsHeight::clamped(360)))
  assert_eq(view.model.diagnostics.height().pixels(), 360)
  view.send(DiagnosticsMaximizeToggled)
  assert_true(view.model.diagnostics.is_maximized())
  assert_eq(view.model.diagnostics.height().pixels(), 360)
}

///|
test "Diagnostics Activity Monitor tab fetches running instances and supports stopping peer servers" {
  let view = connected_view()
  view.send(ActionChosen(ToggleDiagnostics(true)))
  ignore(view.take("list_diagnostics"))
  view.send(DiagnosticsTabChosen(ActivityMonitor))
  assert_eq(view.model.diagnostics.tab, ActivityMonitor)
  assert_true(view.model.diagnostics.activity_loading)
  assert_eq(view.waiting(), ["app:list_activity", "app:list_process_activity"])
  ignore(view.take("list_process_activity"))

  let cur = @app.InstanceName("default") catch { _ => abort("bad inst") }
  let peer = @app.InstanceName("preview-old") catch { _ => abort("bad inst") }
  let ver = @contracts.Version::Version("0.7.0") catch { _ => abort("bad ver") }
  let v1 = @app.ViewCount(1) catch { _ => abort("bad count") }
  let v0 = @app.ViewCount::zero()
  let snap : @app.ActivityMonitorSnapshot = {
    current_instance: cur,
    servers: [
      {
        instance: cur,
        is_current: true,
        state: Running(
          version=ver,
          address="http://127.0.0.1:3090",
          total_views=v1,
          browser_views=v1,
          desktop_views=v0,
        ),
      },
      {
        instance: peer,
        is_current: false,
        state: Running(
          version=ver,
          address="http://127.0.0.1:59999",
          total_views=v0,
          browser_views=v0,
          desktop_views=v0,
        ),
      },
    ],
    clients: [{ id: "browser-1", surface: Browser, }],
  }
  view.reply("list_activity", snap)
  assert_false(view.model.diagnostics.activity_loading)
  assert_eq(view.model.diagnostics.activity, Some(snap))

  // Prompting stop on current server requires confirmation; cancel clears it.
  view.send(StopInstancePrompted(cur))
  assert_eq(view.model.diagnostics.instance_action, ConfirmStop(cur))
  view.send(StopInstanceCancelled)
  assert_eq(view.model.diagnostics.instance_action, NoInstanceAction)

  // Confirming stop on peer instance invokes stop_instance and refreshes activity.
  view.send(StopInstanceConfirmed(peer))
  assert_eq(view.model.diagnostics.instance_action, Stopping(peer))
  assert_eq(view.waiting(), ["app:stop_instance"])
  let res : @app.StopInstanceResult = {
    instance: peer,
    stopped: true,
    message: "Stopped server instance preview-old.",
  }
  view.reply("stop_instance", res)
  assert_eq(view.model.diagnostics.instance_action, NoInstanceAction)
  assert_eq(
    view.model.diagnostics.activity_notice,
    Some("Stopped server instance preview-old."),
  )
  assert_eq(view.waiting(), ["app:list_activity"])
}

///|
test "Diagnostics Activity Monitor launches authenticated browser client links and rejects non-local URLs" {
  let view = connected_view()
  let peer = @app.InstanceName("preview-peer") catch { _ => abort("bad inst") }

  // Valid loopback URL emits OpenLocalTab and keeps token out of notice text.
  view.send(InstanceLaunchRequested(peer))
  assert_eq(view.model.diagnostics.instance_action, Launching(peer))
  assert_eq(view.waiting(), ["app:instance_launch_link"])
  let valid_url = "http://127.0.0.1:64321/?access_token=secret-token-value"
  let ok_res : @app.LaunchInstanceLinkResult = {
    instance: peer,
    url: valid_url,
  }
  view.reply("instance_launch_link", ok_res)
  assert_eq(view.model.diagnostics.instance_action, NoInstanceAction)
  let notice = view.model.diagnostics.activity_notice.unwrap_or("")
  assert_true(notice.contains("preview-peer"))
  assert_false(notice.contains("secret-token-value"))
  let parsed = LocalLaunchUrl::parse(valid_url).unwrap()
  assert_true(view.take_page().contains(OpenLocalTab(peer, parsed)))

  // Popup-blocked notification surfaces clickable fallback link and clears on dismiss/close.
  view.send(InstanceTabBlocked(peer, parsed))
  assert_eq(view.model.diagnostics.instance_action, LaunchBlocked(peer, parsed))
  view.send(InstanceLaunchLinkDismissed)
  assert_eq(view.model.diagnostics.instance_action, NoInstanceAction)

  // Non-loopback URL is rejected without emitting OpenLocalTab.
  view.send(InstanceLaunchRequested(peer))
  let bad_res : @app.LaunchInstanceLinkResult = {
    instance: peer,
    url: "https://example.com/?access_token=bad",
  }
  view.reply("instance_launch_link", bad_res)
  assert_true(view.model.diagnostics.activity_error is Some(_))
  assert_eq(view.take_page(), [])
}
