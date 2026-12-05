// Non-intrusive bottom Diagnostics Monitor drawer and status-bar trigger (DIAG-4).

///|
fn pad2(n : Int64) -> String {
  if n < 10L {
    "0\{n}"
  } else {
    "\{n}"
  }
}

///|
fn pad3(n : Int64) -> String {
  if n < 10L {
    "00\{n}"
  } else if n < 100L {
    "0\{n}"
  } else {
    "\{n}"
  }
}

///|
/// Formats a diagnostic entry timestamp as `HH:MM:SS.mmm` when backed by wall
/// clock milliseconds, or `#<id>` for synthetic pre-sync client events.
fn format_diag_time(entry : @app.DiagnosticEntry) -> String {
  let ms = entry.timestamp_ms.to_int64()
  if ms < 1_000_000L {
    "#\{entry.id.to_int64()}"
  } else {
    let day_ms = ms % 86_400_000L
    let hours = day_ms / 3_600_000L
    let mins = day_ms % 3_600_000L / 60_000L
    let secs = day_ms % 60_000L / 1000L
    let rem = day_ms % 1000L
    "\{pad2(hours)}:\{pad2(mins)}:\{pad2(secs)}.\{pad3(rem)}"
  }
}

///|
fn source_badge_class(source : @app.DiagnosticSource) -> String {
  match source {
    RpcCommand => "mc-diag-source mc-diag-source-rpc"
    ServerEvent => "mc-diag-source mc-diag-source-event"
    AuthSession => "mc-diag-source mc-diag-source-auth"
    ServerLifecycle => "mc-diag-source mc-diag-source-server"
    ClientAction => "mc-diag-source mc-diag-source-action"
    ClientConnection => "mc-diag-source mc-diag-source-conn"
  }
}

///|
fn severity_dot_class(severity : @app.DiagnosticSeverity, ok : Bool) -> String {
  if severity is Error || !ok {
    "mc-diag-sev mc-diag-sev-error"
  } else if severity is Warn {
    "mc-diag-sev mc-diag-sev-warn"
  } else {
    "mc-diag-sev mc-diag-sev-info"
  }
}

///|
/// Compact status-bar trigger for the Diagnostics Monitor. Always enabled, even
/// when disconnected, and surfaces a live error count badge when errors exist.
fn diagnostics_status_trigger(
  model : Model,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let diag = model.diagnostics
  let errors = diag.error_count()
  let action = Action::ToggleDiagnostics(!diag.open)
  let badge = if errors > 0 {
    @html.span(
      class="mc-diag-error-badge",
      attrs=@html.Attrs::build().aria_label("\{errors} diagnostic errors"),
      "\{errors}",
    )
  } else {
    @html.nothing
  }
  @html.button(
    type_="button",
    id="mc-diagnostics-trigger",
    class=if diag.open {
      "mc-status-trigger mc-diag-trigger active"
    } else {
      "mc-status-trigger mc-diag-trigger"
    },
    title=if diag.open {
      "Close Diagnostics Monitor"
    } else {
      "Open Diagnostics Monitor"
    },
    attrs=@html.Attrs::build()
      .aria_expanded(diag.open.to_string())
      .aria_controls("mc-diagnostics-drawer"),
    on_click=emit(ActionChosen(action)),
    [
      @assets.decorative_icon(Activity, size=Sm),
      @html.span("Diagnostics"),
      badge,
    ],
  )
}

///|
/// Renders the docked Diagnostics Monitor drawer above the status bar when open.
fn diagnostics_drawer(model : Model, emit : @cmd.Emit[Msg]) -> @html.Html {
  let diag = model.diagnostics
  guard diag.open else { return @html.nothing }
  let rows = diag.visible_rows()
  let total = diag.total_count()
  let errors = diag.error_count()
  let views_count = diag.active_views.to_int()
  let views_chip = if views_count > 0 {
    @html.span(class="mc-diag-meta", "\{views_count} views")
  } else {
    @html.nothing
  }
  let error_chip = if errors > 0 {
    @html.span(class="mc-diag-error-badge", "\{errors} errors")
  } else {
    @html.nothing
  }
  let paused = diag.is_paused()
  let paused_chip = if paused {
    @html.span(class="mc-diag-paused-pill", "Paused")
  } else {
    @html.nothing
  }
  let loading_chip = if diag.loading {
    @html.span(
      class="mc-diag-meta",
      style=["display:inline-flex;align-items:center;gap:0.35rem"],
      [
        @rui.spinner(label="Syncing diagnostics", style=[
          "width:0.75rem;height:0.75rem;flex-shrink:0",
        ]),
        @html.span("Syncing…"),
      ],
    )
  } else {
    @html.nothing
  }
  let filter_pills = DiagnosticFilter::all()
    .iter()
    .map(filter => {
      let active = diag.filter == filter
      @html.button(
        type_="button",
        class=if active {
          "mc-diag-filter-btn active"
        } else {
          "mc-diag-filter-btn"
        },
        attrs=@html.Attrs::build().aria_pressed(active.to_string()),
        on_click=emit(DiagnosticsFilterChosen(filter)),
        filter.label(),
      )
    })
    .to_array()
  let feed = if rows.is_empty() {
    @html.div(
      class="mc-diag-empty",
      if total == 0 {
        "No diagnostic entries captured yet. Interact with Mission Control or refresh to inspect activity."
      } else {
        "No diagnostic entries match the active filter."
      },
    )
  } else {
    @html.div(
      class="mc-diag-list",
      attrs=@html.Attrs::build().role("log").aria_live("off"),
      rows
      .iter()
      .map(row => {
        let entry = row.entry
        let duration_chip = match entry.duration_ms {
          Some(ms) => @html.span(class="mc-diag-dur", "\{ms.to_int()} ms")
          None => @html.nothing
        }
        @html.div(
          class=if entry.severity is Error || !entry.ok {
            "mc-diag-row mc-diag-row-error"
          } else {
            "mc-diag-row"
          },
          attrs=@html.Attrs::build()
            .data_set("diag-key", row.key)
            .data_set("diag-source", diagnostic_source_label(entry.source)),
          [
            @html.span(class="mc-diag-time", format_diag_time(entry)),
            @html.span(
              class=severity_dot_class(entry.severity, entry.ok),
              title=diagnostic_severity_label(entry.severity),
              attrs=@html.Attrs::build().aria_hidden("true"),
              @html.nothing,
            ),
            @html.span(
              class=source_badge_class(entry.source),
              diagnostic_source_label(entry.source),
            ),
            @html.span(class="mc-diag-name", entry.name.as_str()),
            duration_chip,
            @html.span(class="mc-diag-summary", entry.summary),
          ],
        )
      })
      .to_array(),
    )
  }
  @html.section(
    id="mc-diagnostics-drawer",
    class="mc-diag-drawer",
    attrs=@html.Attrs::build().aria_label("Diagnostics Monitor"),
    [
      @html.div(class="mc-diag-header", [
        @html.div(class="mc-diag-header-left", [
          @assets.decorative_icon(Activity, size=Md),
          @html.strong(class="mc-diag-title", "Diagnostics"),
          @html.span(class="mc-diag-meta", connection_text(model.connection)),
          views_chip,
          @html.span(class="mc-diag-meta", "\{rows.length()}/\{total} entries"),
          error_chip,
          paused_chip,
          loading_chip,
        ]),
        @html.div(class="mc-diag-header-right", [
          @rui.button(
            id="mc-diag-pause",
            variant=Ghost,
            size=Sm,
            title=if paused {
              "Resume live updates"
            } else {
              "Pause live updates"
            },
            on_click=emit(DiagnosticsPauseToggled),
            [
              @assets.decorative_icon(
                if paused {
                  Play
                } else {
                  Pause
                },
                size=Sm,
              ),
              @html.span(if paused { "Resume" } else { "Pause" }),
            ],
          ),
          @rui.button(
            id="mc-diag-refresh",
            variant=Ghost,
            size=Sm,
            title="Refresh server diagnostics snapshot",
            attrs=enabled_attrs(model.connection is Connected),
            on_click=emit(DiagnosticsRefreshRequested),
            [@assets.decorative_icon(Refresh, size=Sm), @html.span("Refresh")],
          ),
          @rui.button(
            id="mc-diag-clear",
            variant=Ghost,
            size=Sm,
            title="Clear local client entries",
            on_click=emit(DiagnosticsCleared),
            [@assets.decorative_icon(Trash, size=Sm), @html.span("Clear")],
          ),
          @rui.button(
            id="mc-diag-close",
            variant=Ghost,
            size=IconSm,
            title="Close Diagnostics (Esc)",
            attrs=@html.Attrs::build().aria_label("Close Diagnostics"),
            on_click=emit(DiagnosticsClosed),
            @assets.decorative_icon(Close, size=Sm),
          ),
        ]),
      ]),
      @html.div(class="mc-diag-toolbar", [
        @html.div(
          class="mc-diag-filters",
          attrs=@html.Attrs::build()
            .role("group")
            .aria_label("Diagnostic category filters"),
          filter_pills,
        ),
        @html.input(
          id="mc-diag-search",
          class="mc-diag-search",
          input_type=Search,
          value=diag.query,
          placeholder="Filter by command, event, or summary…",
          attrs=@html.Attrs::build()
            .aria_label("Filter diagnostics")
            .spellcheck(false),
          on_input=@cmd.Emit(text => emit(DiagnosticsQueryChanged(text))),
        ),
      ]),
      feed,
    ],
  )
}
