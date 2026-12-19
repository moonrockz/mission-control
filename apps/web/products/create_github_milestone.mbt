///|
fn github_creation_panel(
  phase : @state.MappingPhase,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let rows = [@html.h2("New GitHub milestone")]
  let actions : Array[@html.Html] = []
  let notice : Array[@html.Html] = []
  match phase {
    LoadingFields(_) => notice.push(muted("Reading the milestone…"))
    NewMilestone(repository, fields, problem) => {
      rows.push(
        @html.label(class="mc-rm-field", for_="mc-create-repo", [
          @html.span("Repository"),
          @html.input(
            id="mc-create-repo",
            class="mc-rm-input",
            placeholder="owner/name",
            value=repository,
            on_input=v => emit(Roadmap(Mapping(EditCreation(v, fields)))),
          ),
        ]),
      )
      rows.push(
        @html.label(class="mc-rm-field", for_="mc-create-title", [
          @html.span("Title"),
          @html.input(
            id="mc-create-title",
            class="mc-rm-input",
            value=fields.title,
            on_input=v => {
              emit(
                Roadmap(
                  Mapping(EditCreation(repository, { ..fields, title: v, })),
                ),
              )
            },
          ),
        ]),
      )
      rows.push(
        @html.label(class="mc-rm-field", [
          @html.span("Description (optional)"),
          @html.textarea(
            class="mc-rm-input",
            value=fields.description,
            attrs=@html.Attrs::build().attribute("rows", "4"),
            on_input=v => {
              emit(
                Roadmap(
                  Mapping(
                    EditCreation(repository, { ..fields, description: v, }),
                  ),
                ),
              )
            },
            fields.description,
          ),
        ]),
      )
      rows.push(
        @html.label(class="mc-rm-field", for_="mc-create-due", [
          @html.span("Due date (optional)"),
          @html.input(
            id="mc-create-due",
            class="mc-rm-input",
            value=fields.due,
            placeholder="YYYY-MM-DD",
            on_input=v => {
              emit(
                Roadmap(
                  Mapping(EditCreation(repository, { ..fields, due: v, })),
                ),
              )
            },
          ),
        ]),
      )
      if fields.due.length() == 7 {
        notice.push(muted("Choose a day in this month or clear the date."))
      }
      if problem is Some(why) {
        notice.push(@html.p(why))
      }
      actions.push(
        button_when(
          !repository.trim().is_empty() && !fields.title.trim().is_empty(),
          emit(Roadmap(Mapping(ReviewCreation))),
          @html.text("Review"),
          variant=Default,
        ),
      )
    }
    Creating(_, _, confirmation) =>
      notice.push(
        muted(
          if confirmation is Some(_) {
            "Creating on GitHub…"
          } else {
            "Checking repository and account…"
          },
        ),
      )
    Reviewed(review) => {
      let fields = review.fields
      rows.push(
        @html.p(
          "Create an open milestone in \{review.repository} as \{review.login}.",
        ),
      )
      rows.push(@html.h3(class="mc-rm-group", fields.title))
      if fields.description != "" {
        rows.push(
          @html.div(class="mc-rm-code", [
            @html.pre(
              attrs=@html.Attrs::build().tabindex(0),
              fields.description,
            ),
          ]),
        )
      } else {
        rows.push(muted("No description"))
      }
      rows.push(
        muted(
          if fields.due == "" {
            "No due date"
          } else {
            "Due \{fields.due} (UTC)"
          },
        ),
      )
      notice.push(
        @html.p(
          "People who can see this repository will see these details. You can review the local mapping next.",
        ),
      )
      actions.push(
        button_when(
          true,
          emit(Roadmap(Mapping(ConfirmCreation))),
          @html.text("Create on GitHub"),
          variant=Default,
        ),
      )
      actions.push(
        button_when(
          true,
          emit(Roadmap(Mapping(EditCreation(review.repository, fields)))),
          @html.text("Edit"),
        ),
      )
    }
    CreationFailed(reason) => notice.push(@html.p(reason))
    _ => ()
  }
  if !(phase is Creating(_, _, Some(_))) {
    actions.push(
      button_when(
        true,
        emit(Roadmap(Mapping(BackToMapping))),
        @html.text("Back to mapping"),
        variant=Ghost,
      ),
    )
  }
  rows.push(@html.div(attrs=@html.Attrs::build().role("status"), notice))
  rows.push(@html.div(class="mc-rm-buttons", actions))
  @html.section(class="mc-rm-card", rows)
}
