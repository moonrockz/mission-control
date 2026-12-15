///|
fn feedback_filters(
  model : Model,
  emit : @cmd.Emit[Msg],
  project : @app.ProjectId,
) -> @html.Html {
  let state = model.improvements
  guard state.report(project) is Some(report) else { return @html.nothing }
  let rows = report.feedback
  let waves = []
  for r in rows {
    if r.kind is Wave && r.get("wave") is Some(w) && !waves.contains(w) {
      waves.push(w)
    }
  }
  @html.div(class="mc-feedback-bar", [
    feedback_project(model, emit, project),
    if !waves.is_empty() {
      @html.select(
        class="mc-automation-input",
        attrs=@html.Attrs::build().aria_label("Feedback wave"),
        on_change=v => emit(Improvements(FilterWave(v))),
        [
          @html.option(value="", selected=state.wave.is_empty(), "All waves"),
          ..[
            for w in waves => @html.option(value=w, selected=state.wave == w, w)
          ],
        ],
      )
    } else {
      @html.nothing
    },
  ])
}

///|
fn feedback_queue(
  model : Model,
  emit : @cmd.Emit[Msg],
  project : @app.ProjectId,
) -> @html.Html {
  let state = model.improvements
  guard state.report(project) is Some(report) else { return @html.nothing }
  let rows = report.feedback
  let filtered = @state.feedback_in_wave(rows, state.wave)
  let phases = []
  for
    phase in [
      @state.FeedbackStage::Collect,
      ReviewOutcomes,
      Dispatch,
      Verify,
      History,
    ] {
    let count = filtered
      .iter()
      .filter(r => @state.feedback_stage(r) == phase)
      .count()
    phases.push(
      @html.button(
        type_="button",
        attrs=@html.Attrs::build().aria_pressed(
          (phase == state.stage).to_string(),
        ),
        on_click=emit(Improvements(Browse(phase, None))),
        [
          @assets.decorative_icon(
            match phase {
              Collect => MessageSquare
              ReviewOutcomes => BookOpen
              Dispatch => ArrowUp
              Verify => Activity
              _ => Clock
            },
            size=Sm,
          ),
          @html.text(phase.label()),
          if count > 0 {
            @html.span(count.to_string())
          } else {
            @html.nothing
          },
        ],
      ),
    )
  }
  let items = filtered.filter(r => @state.feedback_stage(r) == state.stage)
  let current = match state.selected {
    Some(id) => items.iter().find_first(r => r.id == id)
    None => items.get(0)
  }
  @html.div(class="mc-feedback-loop", [
    @html.nav(
      class="mc-feedback-stages",
      attrs=@html.Attrs::build().aria_label("Feedback by next action"),
      phases,
    ),
    if items.is_empty() && state.stage == Collect {
      @html.div(class="mc-feedback-empty", [
        @rui.button(
          variant=Outline,
          on_click=emit(ActionChosen(CaptureFeedback)),
          "Add feedback",
        ),
      ])
    } else if items.is_empty() {
      @html.p(
        class="mc-feedback-empty",
        match state.stage {
          Collect => "No observations yet."
          ReviewOutcomes => "No outcomes to review."
          Dispatch => "No handoffs to prepare or track."
          Verify => "No delivered builds to check."
          _ => "No history here yet."
        },
      )
    } else {
      @html.div(class="mc-feedback-split", [
        @html.div(
          class="mc-feedback-inbox",
          attrs=@html.Attrs::build().role("group").aria_label("Feedback items"),
          [
            for r in items => {
              @html.button(
                type_="button",
                attrs=@html.Attrs::build().aria_pressed(
                  (current.map(i => i.id) == Some(r.id)).to_string(),
                ),
                on_click=emit(Improvements(Browse(state.stage, Some(r.id)))),
                [@html.span(r.title), @html.small(feedback_scope(r))],
              )
            }
          ],
        ),
        if current is Some(row) {
          feedback_detail(model, emit, row, rows)
        } else {
          @html.p("Select an available item.")
        },
      ])
    },
  ])
}

///|
fn feedback_scope(row : @app.FeedbackRow) -> String {
  match row.kind {
    Observation => row.get("target").unwrap_or(row.state)
    IntentLink => row.get("intent").unwrap_or("") + " · " + row.state
    Handoff if row.state == "Prepared" => "Prepared · manual handoff"
    Preview if row.state == "Manual" => "Manual handoff · nothing will be sent"
    _ => row.state
  }
}

///|
fn feedback_detail(
  model : Model,
  emit : @cmd.Emit[Msg],
  row : @app.FeedbackRow,
  rows : ReadOnlyArray[@app.FeedbackRow],
) -> @html.Html {
  let state = model.improvements
  let body = [@html.h3(row.title)]
  if row.kind is (Preview | Handoff | IntentLink) {
    body.push(@html.small(feedback_scope(row)))
  }
  let links = @state.feedback_links(row)
  let claims = rows.filter(r => r.kind is Claim && links.contains(r.id))
  let observations = rows.filter(r => {
    r.kind is Observation &&
    (
      links.contains(r.id) ||
      claims.iter().any(c => @state.feedback_links(c).contains(r.id))
    )
  })
  for o in observations {
    body.push(
      @html.div(class="mc-feedback-note", [
        @html.p(o.title),
        @html.small(o.get("context").unwrap_or(feedback_scope(o))),
      ]),
    )
  }
  if row.kind is (Preview | Handoff) {
    body.push(@html.p(class="mc-feedback-note", row.detail))
    if row.state == "Unconfirmed" {
      body.push(
        @html.p(
          "Confirm receipt at the destination before taking further action.",
        ),
      )
    }
    if row.state == "Prepared" {
      body.push(
        @html.p("Send this packet manually, then record the receipt here."),
      )
    }
  } else {
    for
      (key, label) in [
        ("context", "Noticed in"),
        ("links", "Evidence"),
        ("responsible", "Responsible"),
        ("build", "Build"),
        ("revision", "Revision"),
        ("steps", "How to check"),
        ("environment", "Environment"),
      ] {
      if key == "context" && !observations.is_empty() {
        continue
      }
      if row.get(key) is Some(value) && !value.is_empty() {
        body.push(@html.div([@html.small(label), @html.p(value)]))
      }
    }
    if row.kind is (IntentLink | Attempt) && row.get("evidence") is Some(proof) {
      body.push(@html.p("Last result · " + proof))
    }
    body.push(
      @html.details([
        @html.summary("Source and references"),
        @html.p(row.detail),
        @html.code(row.id),
      ]),
    )
  }
  if row.kind is IntentLink &&
    model.projects
    .unwrap_or([])
    .iter()
    .any(p => Some(p.id.to_string()) == row.get("scope")) {
    body.push(
      improvement_button(emit, "Open intent in Plan", Revisit(row.id), false),
    )
  }
  let related = []
  for other in rows {
    if other.kind != Preview &&
      (
        links.contains(other.id) ||
        @state.feedback_links(other).contains(row.id)
      ) {
      related.push(
        improvement_button(
          emit,
          feedback_scope(other) + " · " + other.title,
          Browse(@state.feedback_stage(other), Some(other.id)),
          false,
        ),
      )
    }
  }
  if !related.is_empty() {
    body.push(
      @html.details([
        @html.summary("Related records · " + related.length().to_string()),
        @html.div(class="mc-automation-actions", related),
      ]),
    )
  }
  if state.verb != Overview {
    body.push(
      feedback_editor(model, emit, @state.feedback_in_wave(rows, state.wave)),
    )
  } else {
    body.push(feedback_actions(emit, state, row))
  }
  @html.div(
    id="feedback-detail",
    class="mc-feedback-detail",
    attrs=@html.Attrs::build().tabindex(-1).aria_live("polite"),
    body,
  )
}

///|
fn feedback_actions(
  emit : @cmd.Emit[Msg],
  state : @state.Workbench,
  row : @app.FeedbackRow,
) -> @html.Html {
  let actions = []
  let secondary = []
  fn offer(
    label : String,
    verb : @app.ImprovementVerb,
    fields : Array[(String, String)],
    primary : Bool,
  ) -> Unit {
    let data : Array[@app.ImprovementField] = [
      for (name, value) in fields => { name, value, }
    ]
    let group = if row.kind is Claim &&
      verb is (Refine | Combine | Dismiss | GroupFeedback | AssignFeedback) {
      secondary
    } else {
      actions
    }
    group.push(
      improvement_button(
        emit,
        label,
        Start(row.id, verb, ReadOnlyArray::from_array(data)),
        false,
        primary~,
      ),
    )
  }
  let id = row.id
  match (row.kind, row.state) {
    (Observation, "Recorded") => {
      offer("Review feedback", Suggest, [("evidence", id)], true)
      offer("Add to wave", GroupFeedback, [("evidence", id)], false)
    }
    (Claim, "Pending" | "Deferred") if row.state == "Deferred" ||
      row.get("responsible") is None ||
      row.action == Some(Review) => {
      offer("Accept", Accept, [("learning", id)], true)
      offer("Refine", Refine, [("learning", id), ("claim", row.title)], false)
      offer("Combine", Combine, [("learning", id)], false)
      if row.state == "Pending" {
        offer("Defer", Defer, [("learning", id)], false)
      }
      offer("Dismiss", Dismiss, [("learning", id)], false)
      offer("Add to wave", GroupFeedback, [("learnings", id)], false)
    }
    (Claim, "Accepted") => {
      offer("Link intent", LinkIntent, [("learning", id)], true)
      offer("Add to wave", GroupFeedback, [("learnings", id)], false)
    }
    (IntentLink, "Linked") =>
      offer("Preview dispatch", PreviewHandoff, [("outcomes", id)], true)
    (Preview, _) if state.approval() == Some(AuthorizeHandoff) => {
      actions.push(
        improvement_button(
          emit,
          if row.state == "Manual" {
            "Authorize manual handoff"
          } else {
            "Authorize dispatch"
          },
          Confirm,
          false,
          primary=true,
        ),
      )
      actions.push(
        improvement_button(emit, "Cancel", Browse(Dispatch, None), false),
      )
    }
    (Handoff, _) =>
      offer("Record delivery", RecordDelivery, [("handoff", id)], true)
    (IntentLink, "Waiting") =>
      if row.get("handoff") is Some(key) {
        actions.push(
          improvement_button(
            emit,
            "View delivery",
            Browse(Dispatch, Some(key)),
            false,
            primary=true,
          ),
        )
      }
    (IntentLink, "Ready" | "Reopened") if row.action is Some(Check | FollowUp) =>
      for
        (result, label) in [
          ("fail", "Still an issue"),
          ("pass", "Mark verified"),
        ] {
        let fields = [("outcome", id), ("result", result)]
        for key in ["build", "revision", "previous"] {
          if row.get(key) is Some(v) {
            fields.push((key, v))
          }
        }
        offer(label, CheckOutcome, fields, result == "pass")
      }
    _ => ()
  }
  if (row.kind is Claim && row.state == "Pending") ||
    (
      row.kind is IntentLink &&
      row.state != "Verified" &&
      row.state != "Replaced"
    ) {
    if row.get("responsible") is Some(_) {
      offer(
        "Release",
        AssignFeedback,
        [("item", id), ("responsible", "none")],
        false,
      )
    } else {
      offer(
        "Assign to me",
        AssignFeedback,
        [("item", id), ("responsible", "me")],
        false,
      )
    }
  }
  if !secondary.is_empty() {
    actions.push(
      @html.details(class="mc-feedback-more", [
        @html.summary("More actions"),
        @html.div(class="mc-automation-actions", secondary),
      ]),
    )
  }
  @html.div(class="mc-automation-actions", actions)
}
