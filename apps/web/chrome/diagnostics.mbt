// The bottom drawer with its tabs `Problems`, `Events` and `Activity`, and the
// status-bar trigger of the Diagnostics Monitor (DIAG-4). The view of the
// `Problems` tab is in `problems.mbt`.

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
/// It shows the diagnostics tab that the user selected last, and closes the
/// drawer when a diagnostics tab is in view (design UI-3 of
/// `add-problems-panel`).
fn diagnostics_status_trigger(
  model : Model,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let diag = model.diagnostics
  let errors = diag.error_count()
  let shown = diag.shows_monitor()
  let action = Action::ToggleDiagnostics(!shown)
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
    class=if shown {
      "mc-status-trigger mc-diag-trigger active"
    } else {
      "mc-status-trigger mc-diag-trigger"
    },
    title=if shown {
      "Close Diagnostics Monitor"
    } else {
      "Open Diagnostics Monitor"
    },
    attrs=@html.Attrs::build()
      .aria_expanded(shown.to_string())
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
fn activity_monitor_panel(model : Model, emit : @cmd.Emit[Msg]) -> @html.Html {
  let diag = model.diagnostics
  let connected = model.connection is Connected
  let blocked_link : (@app.InstanceName, @state.LocalLaunchUrl)? = match
    diag.instance_action {
    LaunchBlocked(inst, url) => Some((inst, url))
    _ => None
  }
  let status_banner : @html.Html = match
    (diag.activity_error, diag.activity_notice, blocked_link) {
    (Some(err), _, _) => @html.div(class="mc-activity-notice error", err)
    (None, Some(notice), Some((inst, url))) =>
      @html.div(class="mc-activity-notice ok", [
        @html.span(notice),
        @html.a(
          class="mc-activity-fallback-link",
          href=url.as_str(),
          target=Blank,
          escape=true,
          attrs=@html.Attrs::build()
            .rel("noopener noreferrer")
            .on_click(_ => emit(InstanceLaunchLinkDismissed)),
          [
            @html.span("Open \{inst.to_string()} in new tab"),
            @assets.decorative_icon(ExternalLink, size=Xs),
          ],
        ),
      ])
    (None, Some(notice), None) =>
      @html.div(class="mc-activity-notice ok", notice)
    (None, None, _) => @html.nothing
  }
  let instances = match diag.activity {
    None =>
      @html.div(class="mc-activity-servers", [
        status_banner,
        @html.div(
          class="mc-diag-empty",
          if diag.activity_loading {
            @ui.loading_inline(
              "Discovering running Mission Control instances…",
            )
          } else if !connected {
            @html.span(
              "Connect to Mission Control to inspect running server instances and connected views.",
            )
          } else {
            @html.span(
              "Click Refresh to discover running Mission Control instances.",
            )
          },
        ),
      ])
    Some(snap) => {
      let mut running_servers = 0
      let mut total_desktop = 0
      let mut total_browser = 0
      for srv in snap.servers {
        match srv.state {
          Running(browser_views~, desktop_views~, ..) => {
            running_servers += 1
            total_desktop += desktop_views.to_int()
            total_browser += browser_views.to_int()
          }
          Silent | NewerFormat(_) => ()
        }
      }
      let server_rows = snap.servers
        .iter()
        .map(entry => {
          let name_str = entry.instance.to_string()
          let is_stopping = diag.instance_action == Stopping(entry.instance)
          let is_confirming = diag.instance_action ==
            ConfirmStop(entry.instance)
          let is_launching = diag.instance_action == Launching(entry.instance)
          let any_stopping = diag.instance_action is Stopping(_)
          let (dot_cls, state_label, meta_nodes, can_stop) : (
            String,
            String,
            Array[@html.Html],
            Bool,
          ) = match entry.state {
            Running(
              version~,
              address~,
              total_views~,
              browser_views~,
              desktop_views~,
            ) => {
              let addr_node : @html.Html = if connected && !address.is_empty() {
                @html.button(
                  type_="button",
                  class="mc-activity-addr-link",
                  title="Launch a connected web client for \{name_str} (\{address})",
                  attrs=enabled_attrs(!is_stopping && !is_launching),
                  on_click=emit(InstanceLaunchRequested(entry.instance)),
                  [
                    @html.span(
                      if is_launching {
                        "Opening \{address}…"
                      } else {
                        address
                      },
                    ),
                    @assets.decorative_icon(ExternalLink, size=Xs),
                  ],
                )
              } else {
                @html.span(class="mc-activity-addr", address)
              }
              let nodes : Array[@html.Html] = [
                addr_node,
                @html.span(class="mc-activity-chip", "v\{version.to_string()}"),
              ]
              let d_count = desktop_views.to_int()
              let b_count = browser_views.to_int()
              let t_count = total_views.to_int()
              if d_count > 0 {
                nodes.push(
                  @html.span(class="mc-activity-chip good", [
                    @assets.decorative_icon(Monitor, size=Xs),
                    @html.span("\{d_count} desktop"),
                  ]),
                )
              }
              if b_count > 0 {
                nodes.push(
                  @html.span(
                    class="mc-activity-chip",
                    if b_count == 1 {
                      "1 browser"
                    } else {
                      "\{b_count} browsers"
                    },
                  ),
                )
              }
              if d_count == 0 && b_count == 0 {
                nodes.push(
                  @html.span(
                    class="mc-activity-chip",
                    if t_count == 0 {
                      "0 views"
                    } else if t_count == 1 {
                      "1 view"
                    } else {
                      "\{t_count} views"
                    },
                  ),
                )
              }
              ("mc-diag-sev mc-diag-sev-info", "Running", nodes, true)
            }
            Silent =>
              (
                "mc-diag-sev mc-diag-sev-warn",
                "Unresponsive",
                [
                  @html.span(
                    class="mc-activity-chip warn",
                    "Holds lock · not answering",
                  ),
                ],
                false,
              )
            NewerFormat(fmt) =>
              (
                "mc-diag-sev mc-diag-sev-warn",
                "Newer format",
                [
                  @html.span(
                    class="mc-activity-chip warn",
                    "server.json v\{fmt}",
                  ),
                ],
                false,
              )
          }
          let actions_node : @html.Html = if !can_stop {
            @html.nothing
          } else if is_stopping {
            @html.span(
              class="mc-activity-stopping",
              @ui.loading_inline("Stopping…"),
            )
          } else if is_confirming {
            @html.div(class="mc-activity-actions", [
              @rui.button(
                variant=Destructive,
                size=Sm,
                attrs=enabled_attrs(connected),
                on_click=emit(StopInstanceConfirmed(entry.instance)),
                "Confirm stop",
              ),
              @rui.button(
                variant=Ghost,
                size=Sm,
                on_click=emit(StopInstanceCancelled),
                "Cancel",
              ),
            ])
          } else if entry.is_current {
            @rui.button(
              variant=Outline,
              size=Sm,
              title="Stop the current server instance (\{name_str})",
              attrs=enabled_attrs(connected && !any_stopping),
              on_click=emit(StopInstancePrompted(entry.instance)),
              [@assets.decorative_icon(Power, size=Sm), @html.span("Stop")],
            )
          } else {
            @rui.button(
              variant=Outline,
              size=Sm,
              class="mc-activity-stop-btn",
              title="Stop server instance \{name_str}",
              attrs=enabled_attrs(connected && !any_stopping),
              on_click=emit(StopInstanceConfirmed(entry.instance)),
              [@assets.decorative_icon(Power, size=Sm), @html.span("Stop")],
            )
          }
          @html.div(
            class=if entry.is_current {
              "mc-activity-row current"
            } else {
              "mc-activity-row"
            },
            [
              @html.div(class="mc-activity-row-main", [
                @html.div(class="mc-activity-row-title", [
                  @html.span(
                    class=dot_cls,
                    title=state_label,
                    attrs=@html.Attrs::build().aria_hidden("true"),
                    @html.nothing,
                  ),
                  @html.strong(class="mc-activity-name", name_str),
                  if entry.is_current {
                    @html.span(class="mc-pill-brand", "Current")
                  } else {
                    @html.nothing
                  },
                ]),
                @html.div(class="mc-activity-row-meta", meta_nodes),
              ]),
              @html.div(class="mc-activity-row-right", [actions_node]),
            ],
          )
        })
        .to_array()
      let desktop_clients = snap.clients.filter(c => c.surface is Desktop)
      let browser_clients = snap.clients.filter(c => c.surface is Browser)
      let client_chips = snap.clients
        .iter()
        .map(c => {
          let (kind_cls, label, icon_node) : (String, String, @html.Html) = match
            c.surface {
            Desktop =>
              (
                "mc-activity-client desktop",
                "Desktop",
                @assets.decorative_icon(Monitor, size=Xs),
              )
            Browser =>
              (
                "mc-activity-client browser",
                "Browser",
                @assets.decorative_icon(Activity, size=Xs),
              )
          }
          @html.div(class=kind_cls, [
            icon_node,
            @html.span(class="mc-activity-client-kind", label),
            @html.span(class="mc-activity-client-id", c.id),
          ])
        })
        .to_array()
      @html.div(class="mc-activity-servers", [
        status_banner,
        @html.div(class="mc-activity-summary", [
          @html.span(
            class="mc-activity-stat",
            if running_servers == 1 {
              "1 running server"
            } else {
              "\{running_servers} running servers"
            },
          ),
          @html.span(
            class="mc-activity-stat",
            if total_desktop == 1 {
              "1 desktop window"
            } else {
              "\{total_desktop} desktop windows"
            },
          ),
          @html.span(
            class="mc-activity-stat",
            if total_browser == 1 {
              "1 browser client"
            } else {
              "\{total_browser} browser clients"
            },
          ),
        ]),
        @html.div(class="mc-activity-section", [
          @html.div(class="mc-activity-section-head", [
            @html.span(
              class="mc-kicker",
              "Server Instances (\{snap.servers.length()})",
            ),
            @html.span(
              class="mc-diag-meta",
              "Discovered across local Mission Control instances",
            ),
          ]),
          if server_rows.is_empty() {
            @html.div(
              class="mc-diag-empty",
              "No running Mission Control servers detected.",
            )
          } else {
            @html.div(class="mc-activity-list", server_rows)
          },
        ]),
        @html.div(class="mc-activity-section", [
          @html.div(class="mc-activity-section-head", [
            @html.span(
              class="mc-kicker",
              "Connected Clients on \{snap.current_instance.to_string()} (\{snap.clients.length()})",
            ),
            @html.span(
              class="mc-diag-meta",
              "\{desktop_clients.length()} desktop · \{browser_clients.length()} browser",
            ),
          ]),
          if client_chips.is_empty() {
            @html.div(
              class="mc-diag-empty",
              "No active client views reported on this server.",
            )
          } else {
            @html.div(class="mc-activity-clients", client_chips)
          },
        ]),
      ])
    }
  }
  let choice = (pane : @state.ActivityPane, id : String, label : String) => {
    @html.button(
      type_="button",
      class="mc-diag-tab-btn",
      attrs=@html.Attrs::build()
        .aria_pressed((diag.activity_pane == pane).to_string())
        .aria_controls(id),
      on_click=emit(ActivityPaneChosen(pane)),
      label,
    )
  }
  @html.div(class="mc-activity-body", [
    @html.div(
      class="mc-activity-switch",
      attrs=@html.Attrs::build().role("group").aria_label("Activity view"),
      [
        choice(Servers, "mc-activity-servers", "Servers & clients"),
        choice(Processes, "mc-activity-processes", "Processes"),
      ],
    ),
    @html.div(
      class="mc-activity-panes",
      attrs=@html.Attrs::build().data_set(
        "pane",
        match diag.activity_pane {
          Servers => "servers"
          Processes => "processes"
        },
      ),
      [
        @html.section(
          id="mc-activity-servers",
          attrs=@html.Attrs::build().aria_label("Servers & clients").tabindex(0),
          [instances],
        ),
        process_panel(diag.processes),
      ],
    ),
  ])
}

///|
/// The title of the header of the drawer for a tab. The problems are about the
/// open workspace, and the diagnostics are about Mission Control, so the
/// `Problems` tab does not have the title `Diagnostics` (design UI-1 of
/// `add-problems-panel`).
fn drawer_title(tab : @state.DiagnosticsTab) -> String {
  match tab {
    Problems => "Problems"
    EventStream | ActivityMonitor => "Diagnostics"
  }
}

///|
/// Renders the bottom drawer above the status bar when it is open, with the
/// tabs `Problems`, `Events` and `Activity`.
fn diagnostics_drawer(model : Model, emit : @cmd.Emit[Msg]) -> @html.Html {
  let diag = model.diagnostics
  guard diag.open else { return @html.nothing }
  let rows = diag.visible_rows()
  let total = diag.total_count()
  let errors = diag.error_count()
  let is_events = diag.tab is EventStream
  let is_problems = diag.tab is Problems
  let title = drawer_title(diag.tab)
  let connected = model.connection is Connected
  let views_count = diag.active_views.to_int()
  // The chips of the header are about Mission Control, so the `Problems` tab
  // does not show them.
  let connection_chip = if is_problems {
    @html.nothing
  } else {
    @html.span(class="mc-diag-meta", connection_text(model.connection))
  }
  let views_chip = if !is_problems && views_count > 0 {
    @html.span(class="mc-diag-meta", "\{views_count} views")
  } else {
    @html.nothing
  }
  let error_chip = if !is_problems && errors > 0 {
    @html.span(class="mc-diag-error-badge", "\{errors} errors")
  } else {
    @html.nothing
  }
  let paused = diag.is_paused()
  let paused_queued = diag.paused_queued_count()
  let stream_chip = if !is_events {
    @html.nothing
  } else if paused {
    @html.span(class="mc-diag-paused-pill", "Paused")
  } else if connected {
    @html.span(class="mc-diag-live-pill", "Live")
  } else {
    @html.nothing
  }
  let queued_chip = if is_events && paused && paused_queued > 0 {
    @html.span(class="mc-diag-meta", "+\{paused_queued} new")
  } else {
    @html.nothing
  }
  // The first call of the `Problems` tab has its text in the body of the tab.
  // The chip is for a call that keeps the last list in view.
  let (is_syncing, syncing_label, syncing_text) = match diag.tab {
    Problems =>
      (
        model.active_problems_load() is Some(Refreshing(_)),
        "Checking the workspace",
        "Checking…",
      )
    EventStream => (diag.loading, "Syncing diagnostics", "Syncing…")
    ActivityMonitor =>
      (diag.activity_loading, "Syncing diagnostics", "Syncing…")
  }
  let loading_chip = if is_syncing {
    @html.span(
      class="mc-diag-meta",
      style=["display:inline-flex;align-items:center;gap:0.35rem"],
      [
        @rui.spinner(label=syncing_label, style=[
          "width:0.75rem;height:0.75rem;flex-shrink:0",
        ]),
        @html.span(syncing_text),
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
  let maximized = diag.is_maximized()
  let height = diag.height()
  let maximize_label = if maximized {
    "Restore \{title} size"
  } else {
    "Maximize \{title}"
  }
  let header_hint = if maximized {
    "Double-click to restore \{title} size"
  } else {
    "Double-click to maximize \{title}"
  }
  let tab_text = (tab : @state.DiagnosticsTab) => {
    match tab {
      Problems => tab.label()
      EventStream => "\{tab.label()} (\{total})"
      ActivityMonitor =>
        match diag.activity {
          Some(snap) => "\{tab.label()} (\{snap.servers.length()})"
          None => tab.label()
        }
    }
  }
  // The tab list has one tab stop. An arrow key, `Home` or `End` selects a tab
  // and moves the focus to it. A key with `Ctrl`, `Alt` or the command key is
  // not a key of the tab list, so `Alt+ArrowLeft` stays the shortcut that goes
  // back.
  let tab_buttons = @state.DiagnosticsTab::all()
    .iter()
    .map(tab => {
      let selected = diag.tab == tab
      @html.button(
        id=tab.tab_id(),
        type_="button",
        class=if selected {
          "mc-diag-tab-btn active"
        } else {
          "mc-diag-tab-btn"
        },
        attrs=@html.Attrs::build()
          .on_keydown(ev => {
            guard !ev.ctrl_key() && !ev.alt_key() && !ev.meta_key() else {
              @cmd.none
            }
            match tab.of_key(key=ev.key()) {
              Some(next) => {
                ev.prevent_default()
                emit(DiagnosticsTabKeyMoved(next))
              }
              None => @cmd.none
            }
          })
          .role("tab")
          .aria_selected(selected.to_string())
          .aria_controls(tab.panel_id())
          .tabindex(if selected { 0 } else { -1 }),
        on_click=emit(DiagnosticsTabChosen(tab)),
        tab_text(tab),
      )
    })
    .to_array()
  let tabs = @html.div(
    class="mc-diag-tabs",
    attrs=@html.Attrs::build()
      .role("tablist")
      .aria_label("Bottom panel sections"),
    tab_buttons,
  )
  let body_panel : @html.Html = match diag.tab {
    Problems => problems_panel(model, emit)
    ActivityMonitor =>
      @html.div(
        id=diag.tab.panel_id(),
        style=["display:flex;flex-direction:column;flex:1;min-height:0"],
        attrs=@html.Attrs::build()
          .role("tabpanel")
          .aria_labelledby(diag.tab.tab_id()),
        [activity_monitor_panel(model, emit)],
      )
    EventStream =>
      @html.div(
        id=diag.tab.panel_id(),
        style=["display:flex;flex-direction:column;flex:1;min-height:0"],
        attrs=@html.Attrs::build()
          .role("tabpanel")
          .aria_labelledby(diag.tab.tab_id()),
        [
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
  // `Refresh` works for each tab. The `Problems` tab has the action that the
  // palette also has.
  let refresh_title = match diag.tab {
    Problems => "Check the workspace again"
    EventStream => "Refresh server diagnostics snapshot"
    ActivityMonitor => "Refresh processes, servers and clients"
  }
  let refresh_enabled = if is_problems {
    Action::RefreshProblems.enabled(model)
  } else {
    connected
  }
  let refresh_click = if is_problems {
    emit(ActionChosen(RefreshProblems))
  } else {
    emit(DiagnosticsRefreshRequested)
  }
  @html.section(
    id="mc-diagnostics-drawer",
    class=if maximized {
      "mc-diag-drawer mc-diag-maximized"
    } else {
      "mc-diag-drawer"
    },
    attrs=@html.Attrs::build()
      .aria_label("Bottom panel")
      .data_set("maximized", maximized.to_string()),
    [
      diagnostics_splitter_view(height, maximized~, emit),
      @html.div(class="mc-diag-header", [
        @html.div(class="mc-diag-header-left", [
          @html.span(
            style=["display:inline-flex;align-items:center;gap:0.45rem"],
            title=header_hint,
            attrs=@html.Attrs::build().on_dblclick(_ => {
              emit(DiagnosticsMaximizeToggled)
            }),
            [
              @assets.decorative_icon(
                if is_problems {
                  Warning
                } else {
                  Activity
                },
                size=Md,
              ),
              @html.strong(class="mc-diag-title", title),
            ],
          ),
          tabs,
          @html.span(
            style=[
              "display:inline-flex;align-items:center;gap:0.45rem;flex:1;min-width:0;flex-wrap:wrap",
            ],
            title=header_hint,
            attrs=@html.Attrs::build().on_dblclick(_ => {
              emit(DiagnosticsMaximizeToggled)
            }),
            [
              connection_chip, views_chip, error_chip, stream_chip, queued_chip,
              loading_chip,
            ],
          ),
        ]),
        @html.div(class="mc-diag-header-right", [
          if is_events {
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
            )
          } else {
            @html.nothing
          },
          @rui.button(
            id="mc-diag-refresh",
            variant=Ghost,
            size=Sm,
            title=refresh_title,
            attrs=enabled_attrs(refresh_enabled),
            on_click=refresh_click,
            [@assets.decorative_icon(Refresh, size=Sm), @html.span("Refresh")],
          ),
          if is_events {
            @rui.button(
              id="mc-diag-clear",
              variant=Ghost,
              size=Sm,
              title="Clear local client entries",
              on_click=emit(DiagnosticsCleared),
              [@assets.decorative_icon(Trash, size=Sm), @html.span("Clear")],
            )
          } else {
            @html.nothing
          },
          @rui.button(
            id="mc-diag-maximize",
            variant=Ghost,
            size=IconSm,
            title=maximize_label,
            attrs=@html.Attrs::build()
              .aria_label(maximize_label)
              .aria_pressed(maximized.to_string()),
            on_click=emit(DiagnosticsMaximizeToggled),
            @assets.decorative_icon(
              if maximized {
                Minimize
              } else {
                Maximize
              },
              size=Sm,
            ),
          ),
          @rui.button(
            id="mc-diag-close",
            variant=Ghost,
            size=IconSm,
            title="Close \{title} (Esc)",
            attrs=@html.Attrs::build().aria_label("Close \{title}"),
            on_click=emit(DiagnosticsClosed),
            @assets.decorative_icon(Close, size=Sm),
          ),
        ]),
      ]),
      body_panel,
    ],
  )
}
