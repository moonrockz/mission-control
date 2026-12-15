///|
fn feedback_project(
  model : Model,
  emit : @cmd.Emit[Msg],
  project : @app.ProjectId,
) -> @html.Html {
  let projects = model.projects.unwrap_or([])
  if projects.length() <= 1 {
    return @html.nothing
  }
  @html.select(
    class="mc-automation-input",
    attrs=@html.Attrs::build().aria_label("Feedback project"),
    on_change=v => {
      match projects.iter().find_first(p => p.id.to_string() == v) {
        Some(p) => emit(Improvements(Open(p.id, None)))
        None => @cmd.none
      }
    },
    [
      for p in projects => {
        @html.option(
          value=p.id.to_string(),
          selected=project == p.id,
          p.title.to_string(),
        )
      }
    ],
  )
}

///|
fn feedback_options(
  emit : @cmd.Emit[Msg],
  key : String,
  current : String,
  label : String,
  rows : ReadOnlyArray[@app.FeedbackRow],
) -> @html.Html {
  let choices = []
  let ids = current
    .split(",")
    .map(s => s.to_owned())
    .filter(s => !s.is_empty())
    .collect()
  for row in rows {
    guard (match key {
      "outcomes" => row.kind is IntentLink && row.state == "Linked"
      "learnings" | "peer" =>
        row.kind is Claim &&
        (
          key != "peer" ||
          (row.state == "Pending" && row.get("can_review") == Some("true"))
        )
      "evidence" => row.kind is Observation && row.state == "Recorded"
      _ => false
    }) else {
      continue
    }
    let selected = ids.contains(row.id)
    let next = if key == "peer" {
      row.id
    } else if selected {
      ids.filter(i => i != row.id).join(",")
    } else {
      [..ids, row.id].join(",")
    }
    choices.push(
      @html.button(
        type_="button",
        attrs=@html.Attrs::build().aria_pressed(selected.to_string()),
        on_click=emit(Improvements(Edit(key, next))),
        row.title + " · " + feedback_scope(row),
      ),
    )
  }
  @html.div(
    class="mc-feedback-choices",
    attrs=@html.Attrs::build().role("group").aria_label(label),
    choices,
  )
}

///|
fn feedback_editor(
  model : Model,
  emit : @cmd.Emit[Msg],
  rows : ReadOnlyArray[@app.FeedbackRow],
) -> @html.Html {
  let state = model.improvements
  let verb = state.verb
  let submit = match verb {
    Suggest => "Propose outcome"
    CheckOutcome =>
      if state.value("result") == "pass" {
        "Confirm verification"
      } else {
        "Reopen with evidence"
      }
    AssignFeedback =>
      if state.value("responsible") == "me" {
        "Confirm assignment"
      } else {
        "Release responsibility"
      }
    _ => verb.label()
  }
  let fields = []
  for raw in verb.fields() {
    let optional = raw.has_suffix("?")
    let key = if optional { raw[:raw.length() - 1].to_owned() } else { raw }
    let id = "improvement-" + key
    let value = state.value(key)
    let label = match key {
      "claim" => "Desired outcome"
      "wave" => "Wave name"
      "peer" => "Combine with"
      "evidence" if verb == CheckOutcome => "Result evidence"
      "evidence" => "Observations"
      "learnings" => "Learning revisions"
      "intent" => "Intent key or portable URI"
      "scope" => "Responsible project ID"
      "outcomes" => "Outcomes to include"
      "destination" => "Destination"
      "steps" => "How to verify each outcome"
      "attachments" => "Attachment references, separated by commas"
      "kind" => "Delivery evidence"
      "reference" => "Reference"
      "outcome" if verb == RecordDelivery && state.value("kind") == "build" =>
        "Build coverage"
      "revision" if state.value("kind") == "build" => "Delivered revision"
      "environment" => "Tested environment"
      _ => continue
    }
    let options : Array[(String, String)] = match key {
      "kind" =>
        [
          ("thread", "Thread"),
          ("pr", "Pull request"),
          ("merge", "Merge"),
          ("build", "Build"),
        ]
      "outcome" => {
        let choices = []
        if state.project is Some(p) && state.report(p) is Some(report) {
          for link in report.feedback {
            if link.kind == IntentLink &&
              link.get("handoff") == Some(state.value("handoff")) {
              choices.push(
                (
                  link.id,
                  link.title + " · " + link.get("intent").unwrap_or(link.id),
                ),
              )
            }
          }
        }
        choices
      }
      _ => []
    }
    let picks = key == "outcomes" ||
      key == "learnings" ||
      key == "peer" ||
      (key == "evidence" && verb != CheckOutcome)
    fields.push(
      @html.div(class="mc-automation-field", [
        if picks {
          @html.strong(label)
        } else {
          @rui.field_label(
            for_=id,
            label +
            (if optional && key != "revision" { " (optional)" } else { "" }),
          )
        },
        if picks {
          feedback_options(
            emit,
            key,
            value,
            label,
            if key == "peer" {
              rows.filter(row => Some(row.id) != state.selected)
            } else {
              rows
            },
          )
        } else if !options.is_empty() {
          @html.select(
            id~,
            class="mc-automation-input",
            on_change=v => emit(Improvements(Edit(key, v))),
            [
              @html.option(
                value="",
                selected=value.is_empty(),
                if key == "outcome" {
                  "Whole packet"
                } else {
                  "Choose evidence"
                },
              ),
              ..[
                for (v, name) in options => {
                  @html.option(value=v, selected=value == v, name)
                }
              ],
            ],
          )
        } else if key == "steps" {
          @html.textarea(
            id~,
            class="mc-automation-input",
            rows=3,
            value~,
            on_input=v => emit(Improvements(Edit(key, v))),
            @html.nothing,
          )
        } else {
          @rui.input(
            id~,
            value~,
            auto_complete="off",
            on_input=@cmd.Emit(v => emit(Improvements(Edit(key, v)))),
          )
        },
      ]),
    )
  }
  fields.push(
    @html.div(class="mc-automation-actions", [
      improvement_button(emit, "Cancel", Choose(Overview), false),
      improvement_button(emit, submit, Send, false, primary=true),
    ]),
  )
  @html.div(
    id="improvement-operation",
    class="mc-feedback-form",
    attrs=@html.Attrs::build().tabindex(-1),
    fields,
  )
}
