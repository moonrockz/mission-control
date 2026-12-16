// Layer-4 Agent Sessions drawer shell: collapsible right-side drawer on wide
// viewports and full-height sheet on narrow viewports with Escape close and
// focus restoration (`UI-1`). Pure — zero `extern "js"`, zero transport.

///|
fn session_status_badge(status : @app.AgentSessionStatusDto) -> @html.Html {
  let (cls, text) = match status {
    Running => ("mc-agent-badge mc-agent-badge-running", "Running")
    Cancelling => ("mc-agent-badge mc-agent-badge-warn", "Cancelling")
    Ready => ("mc-agent-badge mc-agent-badge-good", "Ready")
    Failed => ("mc-agent-badge mc-agent-badge-bad", "Failed")
    Closed => ("mc-agent-badge mc-agent-badge-muted", "Closed")
    Uninitialized => ("mc-agent-badge mc-agent-badge-muted", "Starting")
  }
  @html.span(class=cls, text)
}

///|
fn policy_label(policy : @app.AgentMutationPolicyDto) -> String {
  match policy {
    ReadOnly => "Read-only"
    WorkspaceWrite => "Workspace write"
    IsolatedWorktree => "Isolated worktree"
  }
}

///|
fn provenance_badges(
  prov : @app.AgentSessionProvenanceDto?,
) -> Array[@html.Html] {
  guard prov is Some(p) else { return [] }
  let out : Array[@html.Html] = []
  if p.model_id is Some(mid) && !mid.trim().is_empty() {
    out.push(
      @html.span(
        class="mc-agent-provenance-pill mc-agent-model-pill",
        attrs=@html.Attrs::build().data_set("provenance-model", mid),
        title="Latest committed model: \{mid}",
        agent_model_label(mid),
      ),
    )
  }
  let (cls, key, text, tip) = match p.context_preparation {
    FreshContext(..) =>
      (
        "mc-agent-provenance-pill mc-agent-context-fresh", "fresh", "Fresh context",
        "Latest committed turn started with verified fresh context.",
      )
    InheritedContext(..) =>
      (
        "mc-agent-provenance-pill mc-agent-context-inherited", "inherited", "Inherited context",
        "Latest committed turn continued from prior session context.",
      )
    UnknownContext =>
      (
        "mc-agent-provenance-pill mc-agent-context-unknown", "unknown", "Unknown context",
        "Latest committed turn has no verified context isolation proof.",
      )
  }
  out.push(
    @html.span(
      class=cls,
      attrs=@html.Attrs::build().data_set("provenance-context", key),
      title=tip,
      text,
    ),
  )
  out
}

///|
fn usage_pill(usage : @app.AgentUsageDto) -> @html.Html {
  let total = usage.input_tokens + usage.output_tokens
  if total <= 0L {
    return @html.nothing
  }
  @html.span(
    class="mc-agent-usage-pill",
    title="Input: \{usage.input_tokens}, Output: \{usage.output_tokens}",
    "\{usage.input_tokens} in / \{usage.output_tokens} out",
  )
}

///|
fn action_name(id : String) -> String {
  if id == "assist-form" {
    return "Assist form"
  }
  @state.AgentAuthoringAction::of_wire_id(id)
  .map(action => action.display_name())
  .unwrap_or(id)
}

///|
fn session_suffix(
  id : String,
  sessions : ReadOnlyArray[@app.AgentSessionSummaryDto],
) -> String {
  let mut start = if id.length() > 4 { id.length() - 4 } else { 0 }
  while start > 0 &&
        sessions
        .iter()
        .any(other => {
          other.session_id != id && other.session_id.has_suffix(id[start:])
        }) {
    start = start - 1
  }
  id[start:].to_owned()
}

///|
/// Shared workspace list. Selecting a session also dismisses the mobile sheet.
pub fn session_list_view(
  model : @state.Model,
  emit : @cmd.Emit[@state.Msg],
  leave~ : (@state.Msg) -> @cmd.Cmd,
) -> @html.Html {
  let agents = model.agents
  guard model.active_workspace_value() is Some(ws) else {
    return @html.div(
      class="mc-agent-empty",
      "Select a project and workspace to see sessions.",
    )
  }
  let query = agents.search.trim().to_owned().to_lower()
  let demo = model.demo_project() is Some(_)
  let archived = agents.sessions
    .iter()
    .filter(row => agents.archived(row))
    .count()
  let active = agents.sessions.length() - archived
  let rows = agents.sessions
    .iter()
    .filter(row => {
      (demo || agents.archived(row) == agents.archived_tab) &&
      (
        query.is_empty() ||
        [
          row.session_id,
          row.provider_id,
          provider_name(row.provider_id),
          row.action_id,
          action_name(row.action_id),
          row.target_label.unwrap_or(""),
          row.provenance.bind(p => p.model_id).unwrap_or(""),
          row.provenance
          .bind(p => p.model_id)
          .map(agent_model_label)
          .unwrap_or(""),
        ]
        .iter()
        .any(field => field.to_lower().contains(query))
      )
    })
    .collect()
  let tab = (label : String, value : Bool, count : Int32) => {
    @html.button(
      class="mc-agent-tab",
      attrs=@html.Attrs::build()
        .aria_pressed((agents.archived_tab == value).to_string())
        .aria_label(label),
      on_click=emit(@state.AgentArchivedTab(value)),
      [@html.span(label), @html.span("\{count}")],
    )
  }
  @html.div(class="mc-agent-body mc-agent-sessions", [
    @html.div(class="mc-agent-workspace", [
      @assets.position_icon(ws.position),
      @html.span(ws.name.to_string()),
    ]),
    @html.div(class="mc-agent-options", [
      @html.strong("Sessions"),
      if demo {
        @html.span(class="mc-agent-muted", "Sample activity")
      } else {
        @html.button(
          class="mc-agent-plain mc-agent-new",
          on_click=leave(@state.AgentViewChosen(ComposerView)),
          [@assets.decorative_icon(Plus, size=Md), @html.span("New session")],
        )
      },
    ]),
    @html.div(class="mc-agent-tabs", [
      if demo {
        @html.nothing
      } else {
        tab("Active", false, active)
      },
      if demo {
        @html.nothing
      } else {
        tab("Archived", true, archived)
      },
      @rui.button(
        variant=Ghost,
        size=IconSm,
        style=["margin-left:auto"],
        title="Refresh sessions",
        attrs=@ui.enabled_attrs(model.connection is Connected).aria_label(
          "Refresh sessions",
        ),
        on_click=emit(@state.AgentRefreshRequested),
        @assets.decorative_icon(Refresh, size=Md),
      ),
    ]),
    @html.input(
      id="agent-session-search",
      input_type=Search,
      class="mc-agent-input",
      value=agents.search,
      placeholder="Search sessions",
      attrs=@html.Attrs::build().aria_label("Search sessions"),
      on_input=v => emit(@state.AgentSearchTyped(v)),
    ),
    if agents.sessions_error is Some(err) {
      @html.div(
        class="mc-agent-alert mc-agent-alert-bad",
        attrs=@html.Attrs::build().role("alert"),
        [
          @html.span(err),
          @rui.button(
            variant=Ghost,
            size=Sm,
            on_click=emit(@state.AgentRefreshRequested),
            "Retry",
          ),
        ],
      )
    } else if agents.sessions_loading && agents.sessions.is_empty() {
      @html.div(class="mc-agent-muted", "Loading sessions…")
    } else if rows.is_empty() && !query.is_empty() {
      @html.div(class="mc-agent-empty", [
        @html.span("No matching sessions."),
        @rui.button(
          variant=Ghost,
          size=Sm,
          on_click=emit(@state.AgentSearchTyped("")),
          "Clear search",
        ),
      ])
    } else if rows.is_empty() {
      @html.div(
        class="mc-agent-muted",
        if agents.archived_tab {
          "No archived sessions."
        } else {
          "No active sessions in this workspace."
        },
      )
    } else {
      @html.nothing
    },
    @html.ul(
      class="mc-agent-session-list",
      attrs=@html.Attrs::build().aria_label("Agent sessions"),
      rows.map(s => {
        let selected = agents.view == SessionTranscriptView(s.session_id)
        let action = action_name(s.action_id)
        let count = if s.turn_count == 1 {
          "1 turn"
        } else {
          "\{s.turn_count} turns"
        }
        let suffix = session_suffix(s.session_id, agents.sessions)
        @html.li(class="mc-agent-session-list-item", [
          @html.button(
            class=if selected {
              "mc-agent-session-card is-selected"
            } else {
              "mc-agent-session-card"
            },
            attrs=@html.Attrs::build()
              .data_set("session-id", s.session_id)
              .aria_current(selected.to_string()),
            title=s.session_id,
            on_click=leave(@state.AgentSessionSelected(s.session_id)),
            [
              @html.strong(s.target_label.unwrap_or(action)),
              @html.span(class="mc-agent-session-card-meta", [
                provider_mark(s.provider_id),
                @html.span("· \{count} · \{suffix}"),
              ]),
              @html.span(
                class="mc-agent-session-card-meta",
                [
                  session_status_badge(s.status),
                  if s.target_label is Some(_) {
                    @html.span(action)
                  } else {
                    @html.nothing
                  },
                  ..provenance_badges(s.provenance),
                ],
              ),
            ],
          ),
        ])
      }),
    ),
  ])
}

///|
/// The Agents strip uses the same composer and transcript as the drawer.
pub fn workspace_view(
  diagram_host~ : @diagrams.DiagramHost = @diagrams.DiagramHost::noop(),
  model : @state.Model,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  @html.div(
    class="mc-agent-workspace-view",
    attrs=@html.Attrs::build().data_set("agent-workspace", "true"),
    [
      if (model.window is Small || model.primary_sidebar is Hidden) &&
        model.active_workspace_value() is Some(ws) {
        @html.div(class="mc-agent-workspace", [
          @assets.decorative_icon(Bot),
          @html.strong("Agents"),
          @html.span("/"),
          @assets.position_icon(ws.position),
          @html.span(ws.name.to_string()),
        ])
      } else {
        @html.nothing
      },
      if model.active_workspace_ref() is None {
        @html.div(
          class="mc-agent-empty",
          "Select a project and workspace to open Sessions.",
        )
      } else {
        match model.agents.view {
          SessionTranscriptView(sid) =>
            transcript_view(diagram_host, sid, model, emit)
          _ if model.demo_project() is Some(_) =>
            @html.div(
              class="mc-agent-empty",
              "Select a sample session. Live agent requests are unavailable in this local demo.",
            )
          _ => composer_view(model, emit)
        }
      },
    ],
  )
}

///|
/// Renders the Agent Sessions drawer (`Wide`) or full-height sheet (`Small`).
pub fn drawer(
  model : @state.Model,
  emit : @cmd.Emit[@state.Msg],
  diagram_host~ : @diagrams.DiagramHost = @diagrams.DiagramHost::noop(),
) -> @html.Html {
  guard model.agents.open && model.strip != Agents && !model.is_over() else {
    return @html.nothing
  }
  let is_sheet = model.window is Small
  let drawer_cls = if is_sheet {
    "mc-agent-drawer mc-agent-drawer-sheet"
  } else {
    "mc-agent-drawer"
  }
  let connected = model.connection is Connected
  let has_ws = model.active_workspace_ref() is Some(_)
  let back_btn : @html.Html = match model.agents.view {
    SessionListView => @html.nothing
    ComposerView | SessionTranscriptView(_) =>
      @rui.button(
        variant=Ghost,
        size=IconSm,
        title="Back to session list",
        attrs=@html.Attrs::build().aria_label("Back to session list"),
        on_click=emit(@state.AgentViewChosen(SessionListView)),
        @assets.decorative_icon(List),
      )
  }
  let new_btn : @html.Html = match model.agents.view {
    _ if model.demo_project() is Some(_) => @html.nothing
    ComposerView | SessionListView => @html.nothing
    SessionTranscriptView(_) =>
      @rui.button(
        variant=Ghost,
        size=Sm,
        title="Start new agent session",
        attrs=@ui.enabled_attrs(connected && has_ws).aria_label(
          "Start new agent session",
        ),
        on_click=if connected && has_ws {
          emit(@state.AgentViewChosen(ComposerView))
        } else {
          @cmd.none
        },
        @assets.decorative_icon(Plus),
      )
  }
  let content : @html.Html = match model.agents.view {
    ComposerView if model.demo_project() is Some(_) =>
      session_list_view(model, emit, leave=msg => emit(msg))
    SessionListView => session_list_view(model, emit, leave=msg => emit(msg))
    ComposerView => composer_view(model, emit)
    SessionTranscriptView(sid) =>
      transcript_view(diagram_host, sid, model, emit)
  }
  let panel_attrs = if is_sheet {
    @html.Attrs::build()
    .role("dialog")
    .aria_modal("true")
    .aria_labelledby(@state.agent_drawer_heading_id)
    .data_set("agent-drawer", "open")
  } else {
    @html.Attrs::build()
    .role("complementary")
    .aria_labelledby(@state.agent_drawer_heading_id)
    .data_set("agent-drawer", "open")
  }
  let panel = @html.aside(class=drawer_cls, attrs=panel_attrs, [
    @html.div(class="mc-agent-drawer-header", [
      @html.div(class="mc-agent-drawer-title-row", [
        @assets.decorative_icon(Terminal),
        @html.h2(
          id=@state.agent_drawer_heading_id,
          class="mc-agent-drawer-title",
          attrs=@html.Attrs::build().tabindex(-1),
          "Agent Sessions",
        ),
      ]),
      @html.div(class="mc-agent-drawer-actions", [
        back_btn,
        new_btn,
        @rui.button(
          variant=Ghost,
          size=IconSm,
          title="Open in Agents",
          attrs=@html.Attrs::build().aria_label("Open in Agents"),
          on_click=emit(@state.ActionChosen(SelectStripItem(Agents))),
          @assets.decorative_icon(Maximize),
        ),
        @rui.button(
          variant=Ghost,
          size=IconSm,
          title="Close Agent Sessions (Esc)",
          attrs=@html.Attrs::build().aria_label("Close Agent Sessions"),
          on_click=emit(@state.AgentDrawerClosed),
          @assets.decorative_icon(Close),
        ),
      ]),
    ]),
    content,
  ])
  if is_sheet {
    @html.div(class="mc-agent-sheet-backdrop", [
      @html.div(
        class="mc-agent-sheet-scrim",
        on_click=emit(@state.AgentDrawerClosed),
        @html.nothing,
      ),
      panel,
    ])
  } else {
    panel
  }
}
