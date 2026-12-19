// Layer-4 AI Agent Session transcript view: turn cards, streaming text,
// collapsed-by-default tool-activity & reasoning disclosures, cumulative usage
// pill, `Cancel turn` while `Running`, and follow-up composer while `Ready` or
// `Failed` (`UI-1`).

///|
fn turn_status_badge(status : @app.AgentProjectedTurnStatusDto) -> @html.Html {
  let (cls, text) = match status {
    Active => ("mc-agent-badge mc-agent-badge-running", "Streaming")
    Cancelling => ("mc-agent-badge mc-agent-badge-warn", "Cancelling")
    Completed => ("mc-agent-badge mc-agent-badge-good", "Completed")
    Failed(_) => ("mc-agent-badge mc-agent-badge-bad", "Failed")
    Cancelled => ("mc-agent-badge mc-agent-badge-muted", "Cancelled")
    Interrupted(_) => ("mc-agent-badge mc-agent-badge-warn", "Interrupted")
  }
  @html.span(class=cls, text)
}

///|
fn tool_status_text(status : @app.AgentToolActivityStatusDto) -> String {
  match status {
    Started => "started"
    Invoked => "invoked"
    InProgress => "in progress"
    Updated => "updated"
    Completed => "completed"
    Failed => "failed"
  }
}

///|
fn turn_card(
  diagram_host : @diagrams.DiagramHost,
  session_id : String,
  turn : @app.AgentTurnViewDto,
  tools_expanded : Bool,
  can_retry_turn : Bool,
  is_assist_form : Bool,
  model : @state.Model,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let is_link_work = model.agents.record_of(session_id) is Some(record) &&
    record.summary.action_id == link_work_action
  let is_repair_records = model.agents.record_of(session_id) is Some(record) &&
    record.summary.action_id == repair_records_action
  let assistant_text = if !turn.answer.is_empty() {
    turn.answer
  } else if is_link_work {
    // The block with the suggestions shows as cards when the answer is complete.
    @app.split_link_answer(turn.streamed_text).0
  } else if is_repair_records {
    @app.split_repair_answer(turn.streamed_text).0
  } else {
    turn.streamed_text
  }
  let duplicate_error_answer = match turn.status {
    Failed(reason~) | Interrupted(reason~) =>
      assistant_text.trim() == reason.trim()
    _ => false
  }
  let has_details = !turn.tool_activities.is_empty() ||
    !turn.reasoning_text.is_empty()
  let details_block : @html.Html = if !has_details {
    @html.nothing
  } else {
    let tool_count = turn.tool_activities.length()
    let summary_label = if tool_count > 0 && !turn.reasoning_text.is_empty() {
      "Tool activity (\{tool_count}) & reasoning"
    } else if tool_count > 0 {
      "Tool activity (\{tool_count})"
    } else {
      "Reasoning"
    }
    @html.div(class="mc-agent-turn-details", [
      @html.button(
        class="mc-agent-disclosure-btn",
        attrs=@html.Attrs::build()
          .attribute("type", "button")
          .aria_expanded(if tools_expanded { "true" } else { "false" }),
        on_click=emit(@state.AgentTurnToolsToggled(session_id, turn.turn_id)),
        [
          @assets.decorative_icon(
            if tools_expanded {
              ChevronDown
            } else {
              ChevronRight
            },
          ),
          @assets.decorative_icon(Wrench),
          @html.span(summary_label),
        ],
      ),
      if tools_expanded {
        @html.div(class="mc-agent-disclosure-body", [
          if !turn.reasoning_text.is_empty() {
            @html.pre(class="mc-agent-reasoning", turn.reasoning_text)
          } else {
            @html.nothing
          },
          if !turn.tool_activities.is_empty() {
            @html.ul(
              class="mc-agent-tool-list",
              turn.tool_activities
              .iter()
              .map(act => {
                @html.li(class="mc-agent-tool-item", [
                  @html.span(class="mc-agent-tool-name", act.name),
                  @html.span(
                    class="mc-agent-tool-status",
                    tool_status_text(act.status),
                  ),
                  if !act.detail.is_empty() {
                    @html.span(class="mc-agent-tool-detail", act.detail)
                  } else {
                    @html.nothing
                  },
                ])
              })
              .collect(),
            )
          } else {
            @html.nothing
          },
        ])
      } else {
        @html.nothing
      },
    ])
  }
  let can_retry = can_retry_turn && !turn.prompt.trim().is_empty()
  let error_block : @html.Html = match turn.status {
    Failed(reason~) | Interrupted(reason~) =>
      @html.div(
        class="mc-agent-alert mc-agent-alert-bad",
        attrs=@html.Attrs::build().role("alert"),
        [
          @html.span(reason),
          if model.agents.read_only_session(session_id) || is_assist_form {
            @html.nothing
          } else {
            @rui.button(
              variant=Outline,
              size=Sm,
              attrs=@ui.enabled_attrs(can_retry).data_set(
                "agent-retry-turn",
                turn.turn_id,
              ),
              on_click=if can_retry {
                emit(
                  @state.AgentTurnRetryRequested(
                    session_id~,
                    turn_id=turn.turn_id,
                  ),
                )
              } else {
                @cmd.none
              },
              [@assets.decorative_icon(Refresh), @html.span("Retry")],
            )
          },
        ],
      )
    _ => @html.nothing
  }
  @html.article(
    class="mc-agent-turn-card",
    attrs=@html.Attrs::build().data_set("turn-id", turn.turn_id),
    [
      @html.div(class="mc-agent-turn-head", [
        @html.span(class="mc-agent-turn-prompt", turn.prompt),
        turn_status_badge(turn.status),
      ]),
      if model.agents.record_of(session_id) is Some(rec) {
        provider_mark(rec.summary.provider_id)
      } else {
        @html.nothing
      },
      if !assistant_text.is_empty() && !duplicate_error_answer {
        let base_ans_attrs = @html.Attrs::build().data_set(
          "turn-answer",
          turn.turn_id,
        )
        // Active and Cancelling stay plain text so incomplete fences cannot
        // flicker broken diagram errors while chunks still arrive.
        let streaming = match turn.status {
          Active | Cancelling => true
          _ => false
        }
        let ans_attrs = if streaming {
          base_ans_attrs.aria_live("polite")
        } else {
          base_ans_attrs
        }
        if streaming {
          @html.div(
            class="mc-agent-turn-answer mc-agent-stream",
            attrs=ans_attrs,
            assistant_text,
          )
        } else {
          @html.div(
            class="mc-agent-turn-answer",
            attrs=ans_attrs,
            @ui.render_md_preview(
              ReadOnlyArray::from_iter(
                assistant_text.split("\n").map(line => line.to_owned()),
              ),
              "agent-\{session_id}-\{turn.turn_id}",
              has_frontmatter=false,
              word_wrap=model.word_wrap,
              on_toggle_wrap=emit(@state.WordWrapToggled),
              on_copy=(text, id) => emit(@state.CopyCodeRequested(text, id)),
              appearance=model.appearance,
              diagram_zoom=id => model.diagram_zoom(id),
              on_diagram_zoom=(id, zoom) => {
                emit(@state.DiagramZoomChanged(id, zoom))
              },
              on_diagram_overlay=overlay => {
                emit(@state.DiagramOverlayOpened(overlay))
              },
              diagram_host~,
              on_link=href => {
                guard model.active_live_knowledge() is Some(kb) else { None }
                let path = href
                  .strip_prefix("./")
                  .map(s => s.to_owned())
                  .unwrap_or(href)
                for doc in kb.documents {
                  if @state.kb_document_path(kb, doc)
                    is Some(WorkspaceDocument(document)) &&
                    document.path == path {
                    return Some(emit(@state.LiveKbDocOpened(doc.id)))
                  }
                }
                None
              },
            ),
          )
        }
      } else if turn.status is Active {
        @html.div(
          class="mc-agent-muted",
          attrs=@html.Attrs::build().aria_live("polite"),
          "Waiting for agent output…",
        )
      } else {
        @html.nothing
      },
      error_block,
      details_block,
      if is_assist_form {
        @html.div(
          class="mc-agent-muted",
          attrs=@html.Attrs::build().data_set("assist-history-only", "true"),
          "History-only form assist turn. Start a new Assist form request from Products Studio to review or apply suggestions.",
        )
      } else if is_link_work {
        link_suggestions_view(model, session_id, turn, emit)
      } else if is_repair_records {
        repair_suggestions_view(model, session_id, turn, emit)
      } else {
        verification_and_proposal_card(session_id, turn, model, emit)
      },
    ],
  )
}

///|
fn transcript_view(
  diagram_host : @diagrams.DiagramHost,
  session_id : String,
  model : @state.Model,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let agents = model.agents
  let connected = model.connection is Connected
  guard agents.record_of(session_id) is Some(rec) else {
    return @html.div(class="mc-agent-body", [
      @html.div(class="mc-agent-empty", "Loading session transcript…"),
    ])
  }
  let summary = rec.summary
  let is_assist_form = summary.action_id == "assist-form"
  let is_running = summary.status is (Running | Cancelling)
  let archived = agents.archived(summary)
  let can_follow_up = summary.status is (Ready | Failed) &&
    !archived &&
    !is_assist_form
  let submit_locked = agents.submit
    is (Submitting(..) | PendingReconciliation(..) | ReconciledMissing(..))
  let can_retry_turn = connected && can_follow_up && !submit_locked
  let can_send = can_retry_turn && !agents.follow_up_prompt.trim().is_empty()
  let sync_banner : @html.Html = match rec.sync {
    Syncing(..) =>
      @html.div(
        class="mc-agent-sync-note",
        attrs=@html.Attrs::build().role("status"),
        "Syncing latest transcript events…",
      )
    LoadFailed(reason~, ..) =>
      @html.div(
        class="mc-agent-alert mc-agent-alert-bad",
        attrs=@html.Attrs::build().role("alert"),
        [
          @html.span("Could not load session: \{reason}"),
          @rui.button(
            variant=Outline,
            size=Sm,
            on_click=emit(@state.AgentSessionSelected(session_id)),
            "Retry",
          ),
        ],
      )
    Synced(..) | NotLoaded => @html.nothing
  }
  let apply_banner : @html.Html = match agents.apply_status {
    ApplyNotice(reply~) if !archived => apply_reply_notice(reply, emit)
    ApplyInFlight(..) =>
      @html.div(
        class="mc-agent-alert mc-agent-alert-info",
        attrs=@html.Attrs::build().role("status"),
        "Applying verified proposal…",
      )
    ApplyIdle | ApplyNotice(..) => @html.nothing
  }
  let follow_up_retry_banner : @html.Html = match agents.submit {
    PendingReconciliation(op=TurnOp(session_id=sid, ..)) if sid == session_id =>
      @html.div(
        class="mc-agent-alert mc-agent-alert-warn",
        attrs=@html.Attrs::build().role("status"),
        "Connection dropped while sending follow-up turn. Replaying safely on reconnect…",
      )
    ReconciledMissing(op=TurnOp(session_id=sid, ..), notice~) if sid ==
      session_id =>
      @html.div(
        class="mc-agent-alert mc-agent-alert-warn",
        attrs=@html.Attrs::build().role("alert"),
        [
          @html.span(notice),
          @html.div(class="mc-agent-composer-footer", [
            @rui.button(
              variant=Outline,
              size=Sm,
              attrs=@ui.enabled_attrs(connected),
              on_click=if connected {
                emit(@state.AgentRetrySubmit)
              } else {
                @cmd.none
              },
              "Retry safely",
            ),
            @rui.button(
              variant=Ghost,
              size=Sm,
              on_click=emit(@state.AgentSubmitDiscardRequested),
              "Discard",
            ),
          ]),
        ],
      )
    _ => @html.nothing
  }
  @html.div(class="mc-agent-body mc-agent-transcript", [
    @html.div(
      id="agent-conversation",
      attrs=@html.Attrs::build().tabindex(-1),
      class="mc-agent-session-bar",
      [
        @html.div(
          class="mc-agent-session-bar-meta",
          [
            @html.strong(
              summary.target_label.unwrap_or(action_name(summary.action_id)),
            ),
            session_status_badge(summary.status),
            ..provenance_badges(summary.provenance),
            usage_pill(summary.total_usage),
          ],
        ),
        if is_running {
          let can_cancel = connected && !agents.cancel_in_flight
          @rui.button(
            variant=Destructive,
            size=Sm,
            attrs=@ui.enabled_attrs(can_cancel).data_set(
              "agent-cancel", session_id,
            ),
            on_click=if can_cancel {
              emit(@state.AgentCancelRequested(session_id))
            } else {
              @cmd.none
            },
            [
              @assets.decorative_icon(Square),
              @html.span(
                if agents.cancel_in_flight {
                  "Cancelling…"
                } else {
                  "Cancel turn"
                },
              ),
            ],
          )
        } else if summary.status is (Ready | Failed) {
          let label = if archived {
            "Restore session"
          } else {
            "Archive session"
          }
          @html.button(
            class="mc-agent-plain",
            attrs=@ui.enabled_attrs(
              !submit_locked && !(agents.apply_status is ApplyInFlight(..)),
            ).aria_label(label),
            title=label,
            on_click=emit(@state.AgentArchiveChanged(session_id, !archived)),
            [
              @assets.decorative_icon(
                if archived {
                  RotateCcw
                } else {
                  Archive
                },
                size=Lg,
              ),
              @html.span(if archived { "Restore" } else { "Archive" }),
            ],
          )
        } else {
          @html.nothing
        },
      ],
    ),
    if summary.action_id == link_work_action {
      link_work_context()
    } else if summary.action_id == repair_records_action {
      repair_records_session_context()
    } else {
      @html.nothing
    },
    sync_banner,
    apply_banner,
    match agents.notice {
      Some(msg) => @html.div(class="mc-agent-alert mc-agent-alert-info", msg)
      None => @html.nothing
    },
    @html.div(
      class="mc-agent-turns",
      rec.turns
      .iter()
      .map(turn => {
        turn_card(
          diagram_host,
          session_id,
          turn,
          rec.expanded_tools.contains(turn.turn_id),
          can_retry_turn,
          is_assist_form,
          model,
          emit,
        )
      })
      .collect(),
    ),
    @html.div(class="mc-agent-options", [
      @html.span(action_name(summary.action_id)),
      @html.span(class="mc-agent-plain", [
        @assets.decorative_icon(Shield, size=Md),
        @html.span(policy_label(summary.mutation_policy)),
      ]),
    ]),
    if can_follow_up {
      @html.div(class="mc-agent-followup", [
        follow_up_retry_banner,
        prompt_box(
          agents,
          agents.follow_up(session_id),
          emit,
          target=match summary.target_label {
            Some(label) =>
              @html.div(class="mc-agent-file", [
                @assets.decorative_icon(FileText, size=Md),
                @html.span(label),
              ])
            None => @html.nothing
          },
          session=Some(session_id),
          can_send~,
        ),
      ])
    } else {
      @html.nothing
    },
  ])
}
