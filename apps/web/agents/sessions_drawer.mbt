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
fn session_list_view(
  model : @state.Model,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let agents = model.agents
  let connected = model.connection is Connected
  let has_ws = model.active_workspace_ref() is Some(_)
  let body : @html.Html = if agents.sessions_loading &&
    agents.sessions.is_empty() {
    @html.div(class="mc-agent-empty", "Loading agent sessions…")
  } else if agents.sessions_error is Some(err) {
    @html.div(
      class="mc-agent-alert mc-agent-alert-bad",
      attrs=@html.Attrs::build().role("alert"),
      err,
    )
  } else if agents.sessions.is_empty() {
    @html.div(class="mc-agent-empty", [
      @html.p(
        class="mc-agent-empty-title",
        "No agent sessions in this workspace yet.",
      ),
      @html.p(
        class="mc-agent-empty-hint",
        "Enlist an installed CLI agent to draft specifications, resolve scoring findings, or author Rego rules with verification.",
      ),
      @rui.button(
        variant=Default,
        size=Sm,
        attrs=@ui.enabled_attrs(connected && has_ws),
        on_click=if connected && has_ws {
          emit(@state.ActionChosen(EnlistAgent))
        } else {
          @cmd.none
        },
        [@assets.decorative_icon(Plus), @html.span("Start new session")],
      ),
    ])
  } else {
    @html.ul(
      class="mc-agent-session-list",
      attrs=@html.Attrs::build().aria_label("Agent sessions"),
      agents.sessions
      .iter()
      .map(s => {
        let selected = agents.selected_session_id == Some(s.session_id)
        let card_cls = if selected {
          "mc-agent-session-card is-selected"
        } else {
          "mc-agent-session-card"
        }
        let base_attrs = @html.Attrs::build()
          .attribute("type", "button")
          .data_set("session-id", s.session_id)
        let card_attrs = if selected {
          base_attrs.aria_current("true")
        } else {
          base_attrs
        }
        @html.li(class="mc-agent-session-list-item", [
          @html.button(
            class=card_cls,
            attrs=card_attrs,
            on_click=emit(@state.AgentSessionSelected(s.session_id)),
            [
              @html.div(class="mc-agent-session-card-top", [
                @html.span(class="mc-agent-session-action", s.action_id),
                session_status_badge(s.status),
              ]),
              @html.div(class="mc-agent-session-card-meta", [
                @html.span(class="mc-agent-chip", s.provider_id),
                @html.span(
                  class="mc-agent-chip",
                  policy_label(s.mutation_policy),
                ),
                @html.span(
                  class="mc-agent-session-turns",
                  "\{s.turn_count} turn(s)",
                ),
                usage_pill(s.total_usage),
              ]),
            ],
          ),
        ])
      })
      .collect(),
    )
  }
  @html.div(class="mc-agent-body", [
    if agents.notice is Some(msg) {
      @html.div(class="mc-agent-alert mc-agent-alert-info", msg)
    } else {
      @html.nothing
    },
    body,
  ])
}

///|
/// Renders the Agent Sessions drawer (`Wide`) or full-height sheet (`Small`).
pub fn drawer(model : @state.Model, emit : @cmd.Emit[@state.Msg]) -> @html.Html {
  guard model.agents.open && !model.is_over() else { return @html.nothing }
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
        size=Sm,
        title="Back to session list",
        attrs=@html.Attrs::build().aria_label("Back to session list"),
        on_click=emit(@state.AgentViewChosen(SessionListView)),
        [@assets.decorative_icon(ChevronLeft), @html.span("Sessions")],
      )
  }
  let new_btn : @html.Html = match model.agents.view {
    ComposerView => @html.nothing
    SessionListView | SessionTranscriptView(_) =>
      @rui.button(
        variant=Ghost,
        size=Sm,
        title="Start new agent session",
        attrs=@ui.enabled_attrs(connected && has_ws).aria_label(
          "Start new agent session",
        ),
        on_click=if connected && has_ws {
          emit(@state.ActionChosen(EnlistAgent))
        } else {
          @cmd.none
        },
        [@assets.decorative_icon(Plus), @html.span("New")],
      )
  }
  let content : @html.Html = match model.agents.view {
    SessionListView => session_list_view(model, emit)
    ComposerView => composer_view(model, emit)
    SessionTranscriptView(sid) => transcript_view(sid, model, emit)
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
          title="Refresh sessions and providers",
          attrs=@ui.enabled_attrs(connected).aria_label(
            "Refresh agent sessions",
          ),
          on_click=if connected {
            emit(@state.AgentRefreshRequested)
          } else {
            @cmd.none
          },
          @assets.decorative_icon(Refresh),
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
