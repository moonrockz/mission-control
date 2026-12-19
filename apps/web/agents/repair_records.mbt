// Layer-4 UI for the read-only `repair-records` agent action
// (`repair-ledger-records`, design AGT-1, Tasks 5.1 & 5.2).
//
// Damaged text is shown in the editable composer BEFORE `Send`, so the person
// can remove any local path or private detail before an agent receives it.
// Suggestions are visible even before a repair, with a clear notice that the
// person must first confirm the repair before adding any suggested record.

///|
let repair_records_action : String = "repair-records"

///|
/// Disclosure shown in the pre-send composer explaining what the agent receives
/// and that the person can edit or redact the damaged text before starting the
/// session.
fn repair_records_context() -> @html.Html {
  @html.details(class="mc-rm-more", [
    @html.summary(
      "Review and edit the damaged text below before starting the session",
    ),
    @html.ul([
      @html.li(
        "The readable text of damaged or set-aside records and their neighbouring records are in the prompt box below. Remove any machine path or private text before you press Enter or select the send arrow.",
      ),
      @html.li(
        "No agent receives this text until you start the session. The action is read-only.",
      ),
      @html.li(
        "The agent can suggest a new effort, link, or withdrawal. Record any milestone result in the milestone form.",
      ),
    ]),
  ])
}

///|
/// Disclosure shown inside a started `repair-records` session transcript.
fn repair_records_session_context() -> @html.Html {
  @html.details(class="mc-rm-more", [
    @html.summary("How repair suggestions work"),
    @html.ul([
      @html.li(
        "This session is read-only and received only the prompt text you chose to send.",
      ),
      @html.li(
        "Accepted suggestions are added as new records at the end of the private ledger under your name once the ledger is repaired.",
      ),
      @html.li("Record any milestone result directly in the milestone form."),
    ]),
  ])
}

///|
fn repair_suggestion_card(
  model : @state.Model,
  key : @state.RepairSuggestionKey,
  project : @app.ProjectId,
  suggestion : @app.RepairLedgerSuggestion,
  still_damaged : Bool,
  can_write : Bool,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let title = suggestion.title_text()
  let damaged_record = suggestion.damaged_record_text()
  let reason = suggestion.reason_text()
  let enabled = can_write &&
    !still_damaged &&
    !model.ledger_repair.is_applying_suggestion()
  let add_button = () => {
    @rui.button(
      id=key.control_id(),
      variant=Default,
      size=Sm,
      attrs=@ui.enabled_attrs(enabled).aria_label("Add: \{title}"),
      on_click=if enabled {
        emit(LedgerRepair(SuggestionApplyRequested(key, project)))
      } else {
        @cmd.none
      },
      "Add",
    )
  }
  let footer : @html.Html = match model.ledger_repair.suggestion_status(key) {
    Offered => @html.div(class="mc-rm-buttons", [add_button()])
    Saving =>
      @html.p(
        class="mc-rm-muted",
        attrs=@html.Attrs::build().role("status"),
        "Adding record…",
      )
    Added(summary) =>
      @html.div(
        class="mc-rm-buttons",
        attrs=@html.Attrs::build().role("status"),
        [
          @html.span(
            id=key.control_id(),
            class="mc-rm-status mc-pill-good",
            attrs=@html.Attrs::build().tabindex(-1),
            [@assets.decorative_icon(Check, size=Xs), @html.span("Added")],
          ),
          @html.span(class="mc-rm-muted", summary),
        ],
      )
    Failed(problem) =>
      @html.fragment([
        @html.p(
          class="mc-rm-problem",
          attrs=@html.Attrs::build().role("alert"),
          problem,
        ),
        @html.div(class="mc-rm-buttons", [add_button()]),
      ])
  }
  @html.li(class="mc-rm-suggestion", [
    @html.div(class="mc-rm-suggestion-head", [
      @html.strong(title),
      @html.span(class="mc-rm-muted", damaged_record),
    ]),
    @html.p(reason),
    footer,
  ])
}

///|
/// Validated suggestions rendered below a completed `repair-records` turn.
fn repair_suggestions_view(
  model : @state.Model,
  session_id : String,
  turn : @app.AgentTurnViewDto,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  guard turn.structured_output is Some(json) else { return @html.nothing }
  let found : @app.RepairRecordsSuggestions = @json.from_json(json) catch {
    _ => return @html.nothing
  }
  let still_damaged = match model.ledger_repair.check_of(found.project) {
    Some(check) => check.fault is Some(Damaged)
    None => found.ledger_damaged
  }
  let can_write = match model.agents.record_of(session_id) {
    Some(record) =>
      model.connection is Connected && !model.agents.archived(record.summary)
    None => false
  }
  let note = (text : String) => @html.p(class="mc-agent-muted", text)
  @html.fragment([
    if still_damaged && !found.suggestions.is_empty() {
      let notice_text = if found.suggestions.length() == 1 {
        "Confirm the repair first before adding this record."
      } else {
        "Confirm the repair first before adding a suggested record."
      }
      @html.div(
        class="mc-agent-alert mc-agent-alert-warn",
        attrs=@html.Attrs::build().role("status"),
        notice_text,
      )
    } else {
      @html.nothing
    },
    if found.suggestions.is_empty() {
      @html.nothing
    } else {
      @html.ul(
        class="mc-rm-suggestions",
        attrs=@html.Attrs::build().aria_label("Suggested records"),
        found.suggestions
        .iter()
        .mapi((index, suggestion) => {
          repair_suggestion_card(
            model,
            { session_id, turn_id: turn.turn_id, index, },
            found.project,
            suggestion,
            still_damaged,
            can_write,
            emit,
          )
        })
        .collect(),
      )
    },
    if found.removed > 0 {
      note(
        "\{@ui.count_text(found.removed, "suggestion was", "suggestions were")} removed: not in the project's known work, already active, or not allowed by the ledger rules (such as a milestone result).",
      )
    } else {
      @html.nothing
    },
    if found.unreadable {
      note(
        "Mission Control could not read the suggestions of this answer. Ask the agent to give them again.",
      )
    } else {
      @html.nothing
    },
  ])
}
