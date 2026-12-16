// The suggestions of the action `link-work` (`add-planning-concepts`, design
// AGT-1). An agent only suggests: the person links each one, and the link has the
// name of the person.

///|
let link_work_action : String = "link-work"

///|
/// What the agent gets before each answer.
fn link_work_context() -> @html.Html {
  @html.details(class="mc-rm-more", [
    @html.summary("Starts with this milestone and the work of this project"),
    @html.ul([
      @html.li("The milestone, its conditions and its roadmaps"),
      @html.li("The efforts, with the milestones that they contribute to"),
      @html.li(
        "The work items and the pull requests that Mission Control knows",
      ),
    ]),
    @html.p("Mission Control reads the list again for each reply."),
  ])
}

///|
fn suggestion_card(
  model : @state.Model,
  key : @state.SuggestionKey,
  milestone_id : @app.WireMilestoneId,
  suggestion : @app.LinkSuggestion,
  can_write : Bool,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let enabled = can_write && !model.roadmap.is_saving()
  let button = (
    text : String,
    variant : @rui.ButtonVariant,
    msg : @state.RoadmapMsg,
    label : String,
    id : String,
  ) => {
    @rui.button(
      id~,
      variant~,
      size=Sm,
      attrs=@ui.enabled_attrs(enabled).aria_label(label),
      on_click=if enabled { emit(Roadmap(msg)) } else { @cmd.none },
      text,
    )
  }
  let title = suggestion.work.label()
  let offer = () => {
    @html.div(class="mc-rm-buttons", [
      button(
        "Link",
        Default,
        SuggestionAccepted(key, milestone_id, suggestion),
        "Link \{title}",
        key.control_id(),
      ),
      button("Not this", Outline, SuggestionDismissed(key), "Not \{title}", ""),
    ])
  }
  let problem = (text : String) => {
    @html.p(
      class="mc-rm-problem",
      attrs=@html.Attrs::build().role("alert"),
      text,
    )
  }
  let footer = match model.roadmap.suggestion(key) {
    Offered => offer()
    Saving =>
      @html.p(
        class="mc-rm-muted",
        attrs=@html.Attrs::build().role("status"),
        "Linking…",
      )
    NotLinked(text) => @html.fragment([problem(text), offer()])
    Dismissed =>
      @html.div(class="mc-rm-buttons", [
        @html.span(class="mc-rm-muted", "Not linked"),
        button(
          "Show again",
          Outline,
          SuggestionReopened(key),
          "Show \{title} again",
          key.control_id(),
        ),
      ])
    Linked(_, change, failed) =>
      @html.fragment([
        @html.div(class="mc-rm-buttons", [
          @html.span(
            class="mc-rm-status mc-pill-good",
            attrs=@html.Attrs::build().role("status"),
            [@assets.decorative_icon(Check, size=Xs), @html.span("Linked")],
          ),
          if change.added.is_empty() {
            @html.nothing
          } else {
            button(
              "Undo",
              Outline,
              SuggestionUndone(key),
              "Undo the link of \{title}",
              key.control_id(),
            )
          },
        ]),
        match failed {
          Some(text) => problem(text)
          None => @html.nothing
        },
      ])
  }
  let kind = match suggestion.work.source {
    Some(source) => source
    None =>
      match suggestion.work.entity {
        Effort(effort_kind~, ..) => effort_kind.label()
        PullRequest(..) => "Pull request"
        _ => "Work item"
      }
  }
  @html.li(class="mc-rm-suggestion", [
    @html.div(class="mc-rm-suggestion-head", [
      @html.strong(title),
      @html.span(class="mc-rm-muted", kind),
    ]),
    @html.p(suggestion.reason),
    if suggestion.sources.is_empty() {
      @html.nothing
    } else {
      @html.small(
        "\{if suggestion.sources.length() == 1 { "Source" } else { "Sources" }}: \{suggestion.sources.iter().collect().join(", ")}",
      )
    },
    footer,
  ])
}

///|
/// The suggestions of one finished answer.
fn link_suggestions_view(
  model : @state.Model,
  session_id : String,
  turn : @app.AgentTurnViewDto,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  guard turn.structured_output is Some(json) else { return @html.nothing }
  let found : @app.LinkSuggestions = @json.from_json(json) catch {
    _ => return @html.nothing
  }
  let can_write = match model.agents.record_of(session_id) {
    Some(record) =>
      model.connection is Connected &&
      !model.agents.archived(record.summary) &&
      model.active_agent_workspace_id() == Some(record.summary.workspace_id)
    None => false
  }
  let note = (text : String) => @html.p(class="mc-agent-muted", text)
  @html.fragment([
    if found.suggestions.is_empty() {
      @html.nothing
    } else {
      @html.ul(
        class="mc-rm-suggestions",
        attrs=@html.Attrs::build().aria_label("Suggested work"),
        found.suggestions
        .map(suggestion => {
          suggestion_card(
            model,
            {
              session_id,
              turn_id: turn.turn_id,
              entity: suggestion.work.entity,
            },
            found.milestone_id,
            suggestion,
            can_write,
            emit,
          )
        })
        .iter()
        .collect(),
      )
    },
    if found.removed > 0 {
      note(
        "\{@ui.count_text(found.removed, "suggestion was", "suggestions were")} removed: not in the list of work, linked already, or too many for one answer.",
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
