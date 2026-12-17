///|
fn feedback_dialog(model : Model, emit : @cmd.Emit[Msg]) -> @html.Html {
  @rui.dialog(
    id=DialogElement::FeedbackElement.id(),
    show_close=!(model.dialog is FeedbackDialog({ pending: Some(_), .. })),
    closedby=if model.dialog is FeedbackDialog({ pending: Some(_), .. }) {
      "none"
    } else {
      "closerequest"
    },
    on_close=@cmd.Emit(_ => emit(DialogClosed(FeedbackElement))),
    attrs=@html.Attrs::build().aria_labelledby("feedback-title"),
    style=["width:min(calc(100% - 2rem),32rem);max-height:90dvh;overflow:auto"],
    match model.dialog {
      FeedbackDialog(draft) => feedback_form(model, draft, emit)
      _ => @html.nothing
    },
  )
}

///|
fn feedback_form(
  model : Model,
  draft : @state.FeedbackDraft,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let busy = draft.pending is Some(_) || !(model.connection is Connected)
  let field = (name : String, label : String, hint : String) => {
    let id = "feedback-" + name
    @rui.field([
      @rui.field_label(for_=id, label),
      @rui.input(
        id~,
        value=draft.value(name),
        placeholder=hint,
        read_only=busy,
        auto_complete="off",
        on_input=@cmd.Emit(v => emit(Improvements(CaptureEdit(name, v)))),
      ),
    ])
  }
  let (kind, target) = match draft.value("target").split_once(":") {
    Some((k, v)) => (k.to_owned(), v.to_owned())
    None => ("general", "")
  }
  let projects = model.projects.unwrap_or([])
  @html.form(
    class="mc-feedback-form",
    on_submit=emit(Improvements(CaptureSend)),
    [
      @rui.dialog_header(@rui.dialog_title(id="feedback-title", "Add feedback")),
      @rui.field([
        @rui.field_label(for_="feedback-context", "Where you noticed it"),
        @rui.textarea(
          id="feedback-context",
          rows=3,
          style=["min-height:2.5rem;max-height:9rem"],
          value=draft.value("context"),
          read_only=busy,
          on_input=@cmd.Emit(v => emit(Improvements(CaptureEdit("context", v)))),
        ),
      ]),
      @rui.field([
        @rui.field_label(for_="feedback-text", "What did you notice?"),
        @html.textarea(
          id="feedback-text",
          class="mc-automation-input",
          rows=4,
          attrs=@html.Attrs::build().disabled(busy).autofocus(true),
          value=draft.value("text"),
          placeholder="What happened, and what did you expect?",
          on_input=v => emit(Improvements(CaptureEdit("text", v))),
          @html.nothing,
        ),
      ]),
      @rui.field([
        @rui.field_label(for_="feedback-project", "Save in"),
        @html.select(
          id="feedback-project",
          class="mc-automation-input",
          attrs=@html.Attrs::build().disabled(busy),
          on_change=v => {
            match projects.iter().find_first(p => p.id.to_string() == v) {
              Some(p) => emit(Improvements(CaptureProject(p.id)))
              None => @cmd.none
            }
          },
          [
            if draft.project is None {
              @html.option(value="", selected=true, "Select project")
            } else {
              @html.nothing
            },
            ..[
              for p in projects => {
                @html.option(
                  value=p.id.to_string(),
                  selected=draft.project == Some(p.id),
                  p.title.to_string(),
                )
              }
            ],
          ],
        ),
      ]),
      @rui.field([
        @rui.field_label(for_="feedback-about", "About"),
        @html.select(
          id="feedback-about",
          class="mc-automation-input",
          attrs=@html.Attrs::build().disabled(busy),
          on_change=v => {
            emit(
              Improvements(
                CaptureEdit("target", if v == "general" { v } else { v + ":" }),
              ),
            )
          },
          [
            for
              (k, label) in [
                ("general", "General feedback"),
                ("project", "Project"),
                ("product", "Product"),
                ("component", "Component"),
                ("capability", "Capability"),
                ("journey", "Journey"),
                ("workflow", "Workflow"),
                ("practice", "Factory practice"),
                ("intent", "Intent"),
                ("work", "Work item"),
                ("run", "Run"),
                ("step", "Step"),
              ] => @html.option(value=k, selected=k == kind, label)
          ],
        ),
        if kind != "general" {
          @rui.input(
            value=target,
            attrs=@html.Attrs::build().aria_label("Subject reference"),
            read_only=busy,
            placeholder=if kind == "step" {
              "Run:stage:step"
            } else {
              "Name or reference"
            },
            on_input=@cmd.Emit(v => {
              emit(Improvements(CaptureEdit("target", kind + ":" + v)))
            }),
          )
        } else {
          @html.nothing
        },
      ]),
      if projects.length() > 1 {
        @rui.field([
          @rui.field_label(for_="feedback-scope", "Affected project"),
          @html.select(
            id="feedback-scope",
            class="mc-automation-input",
            attrs=@html.Attrs::build().disabled(busy),
            on_change=v => emit(Improvements(CaptureEdit("scope", v))),
            [
              @html.option(
                value="",
                selected=draft.value("scope").is_empty(),
                "Same as Save in",
              ),
              ..[
                for p in projects.filter(p => Some(p.id) != draft.project) => {
                  @html.option(
                    value=p.id.to_string(),
                    selected=draft.value("scope") == p.id.to_string(),
                    p.title.to_string(),
                  )
                }
              ],
            ],
          ),
        ])
      } else {
        @html.nothing
      },
      @html.details([
        @html.summary("Build, environment and evidence"),
        field("build", "Build", "Revision or version"),
        field("environment", "Environment", "Device or browser"),
        field("links", "Evidence to include", "Comma-separated references"),
      ]),
      @html.p(
        class="mc-feedback-preview",
        "Include " +
        [
          draft.value("scope"),
          draft.value("build"),
          draft.value("environment"),
          if draft.value("links").is_empty() {
            "no attachments"
          } else {
            draft.value("links")
          },
        ]
        .filter(v => !v.is_empty())
        .join(" · "),
      ),
      if draft.error is Some(error) {
        @html.p(
          id="feedback-error",
          attrs=@html.Attrs::build().role("alert").tabindex(-1),
          error,
        )
      } else {
        @html.nothing
      },
      @rui.dialog_footer([
        @rui.button(
          variant=Outline,
          disabled=busy,
          on_click=emit(CloseDialog),
          "Cancel",
        ),
        @rui.button(
          type_="submit",
          disabled=busy ||
            (kind != "general" && target.trim().is_empty()) ||
            draft.project is None ||
            draft.value("text").trim().is_empty(),
          if busy {
            "Saving…"
          } else {
            "Save feedback"
          },
        ),
      ]),
    ],
  )
}
