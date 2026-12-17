///|
/// Home supplies the tab bar. The checklist and editor share its reading width.
fn project_setup(
  model : Model,
  report : @app.SetupReport,
  step : @state.SetupStep,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let s = model.setup
  let send = event => emit(SetupChanged(event))
  let page = s.draft.association.page
  let links = step is Catalog
  let (title, back) : (String, (String, @state.SetupEvent)?) = if !links {
    ("Setup", None)
  } else {
    match page {
      ReviewLinks(_) =>
        ("Review links", Some(("Product association", Association(EditLinks))))
      ReviewFiles(_) =>
        ("Review files", Some(("Edit document", Association(Revise))))
      CreateDocument =>
        (
          "Create " + s.draft.association.kind.label(),
          Some(("Product association", Association(EditLinks))),
        )
      ChooseLinks | SavedLinks =>
        ("Product association", Some(("Setup checklist", Go(ReviewSetup))))
    }
  }
  let body = [
    @html.div(class="mc-assoc-row", [
      if back is Some((label, event)) {
        @html.button(type_="button", disabled=s.pending, on_click=send(event), [
          @assets.decorative_icon(ChevronLeft, size=Sm),
          @html.text(label),
        ])
      } else {
        @html.nothing
      },
      if s.report is Some(_) &&
        (!links || page is (ChooseLinks | CreateDocument)) {
        @html.button(
          type_="button",
          class="plain push",
          disabled=s.pending,
          on_click=send(Assist(Open)),
          [@assets.decorative_icon(Bot), @html.text("Assist setup")],
        )
      } else {
        @html.nothing
      },
      if s.panel is Manual(_) {
        setup_button("Back to suggestions", send(Assist(Back)))
      } else {
        @html.nothing
      },
    ]),
    @html.div(class="mc-assoc-row", [
      @html.h1(
        id="mc-setup-heading",
        attrs=@html.Attrs::build().tabindex(-1),
        title,
      ),
      if links && page is ChooseLinks {
        @html.span(class="mc-assoc-tag", "Required")
      } else {
        @html.nothing
      },
    ]),
  ]
  if s.problem is Some(problem) {
    body.push(
      @html.div(
        class="mc-assoc-warning",
        attrs=@html.Attrs::build().role("alert"),
        [
          @html.p(problem),
          if links && s.report is Some(_) {
            setup_button("Refresh and review again", send(Association(Refresh)))
          } else {
            setup_button("Reload setup", send(Begin(step)))
          },
        ],
      ),
    )
  }
  if s.report is None {
    body.push(setup_button("Back to Home", send(Close)))
  } else if !links {
    body.append(project_checklist(model, report, emit))
  } else if report.project is Some(project) {
    if !s.draft.association.written.is_empty() {
      body.push(
        @html.div(
          class="mc-assoc-warning",
          attrs=@html.Attrs::build().role("status"),
          [
            @html.b("Saved in Studio"),
            @html.p(s.draft.association.written.iter().join(", ")),
            @html.p(
              "Review and save links separately. These files stay in the checkout if you cancel.",
            ),
          ],
        ),
      )
    }
    if report.notice is Some(note) {
      body.push(@html.p(note))
    }
    match page {
      ChooseLinks => body.append(association_picker(s, report, project, send))
      SavedLinks | ReviewLinks(_) =>
        body.append(association_summary(model, report, project, send))
      CreateDocument => body.push(association_form(s, report, send))
      ReviewFiles(review) => body.push(association_preview(s, review, send))
    }
  } else {
    body.push(@html.p("Register a repository before linking a Product."))
    body.push(setup_button("Choose a repository", send(Go(Repository))))
  }
  @html.div(class="mc-today mc-setup-scroll", [
    @html.div(
      class="mc-setup mc-project-setup",
      attrs=@html.Attrs::build().aria_busy(s.pending.to_string()),
      body,
    ),
  ])
}

///|
fn project_checklist(
  model : Model,
  r : @app.SetupReport,
  emit : @cmd.Emit[Msg],
) -> Array[@html.Html] {
  let s = model.setup
  let send = event => emit(SetupChanged(event))
  let complete = r.project_complete()
  let row = fn(step : @state.SetupStep) {
    let answer = s.saved(step)
    let required = step is (Catalog | Repository) && answer is None
    let drafted = s.edits.iter().any(e => e.0 == step) ||
      s.staged.iter().any(a => @state.advice_step(a) == step)
    let value = if drafted {
      "Draft · Review before saving"
    } else {
      answer.unwrap_or(
        match step {
          Catalog => if r.links().is_empty() { "Link" } else { "Check links" }
          Repository => "Register"
          _ => if s.skipped(step) { "Skipped for now" } else { "Optional" }
        },
      )
    }
    @html.button(
      type_="button",
      id="mc-setup-row-" + step.key(),
      class="mc-checklist-step",
      disabled=s.pending,
      on_click=send(Go(step)),
      [
        if answer is Some(_) {
          @html.span(class="mc-assoc-good", @assets.decorative_icon(Check))
        } else {
          @html.span(
            class=if required { "key" } else { "muted" },
            @assets.decorative_icon(Circle),
          )
        },
        @html.span(class=if required { "key" } else { "" }, step_info(step).0),
        if required {
          @html.span(class="mc-assoc-tag", "Required")
        } else {
          @html.nothing
        },
        @html.small(class="push", value),
        @assets.decorative_icon(ChevronRight, size=Sm),
      ],
    )
  }
  [
    @html.p(
      if complete {
        "All required steps are complete."
      } else if r.project is Some(project) {
        "Link at least one Product to finish setting up " + project.name + "."
      } else {
        "Register a repository and link at least one Product to complete Project setup."
      },
    ),
    @html.div(class="mc-checklist-block", [
      @html.h2("Personal"),
      row(Role),
      row(People),
      if s.staged.iter().any(a => @state.advice_step(a) is Profile) {
        row(Profile)
      } else {
        @html.nothing
      },
      if s.staged.iter().any(a => @state.advice_step(a) is Teams) ||
        s.edits.iter().any(e => e.0 is Teams) {
        row(Teams)
      } else {
        @html.nothing
      },
    ]),
    @html.div(class="mc-checklist-block", [
      @html.h2("Project"),
      row(Repository),
      row(Catalog),
      row(Factory),
    ]),
    repository_actions(model, emit),
    @html.div(class="mc-assoc-footer", [
      if !complete {
        setup_button("Back to Today", send(Close))
      } else {
        @html.nothing
      },
      @rui.button(
        type_="button",
        class="primary push",
        disabled=s.pending,
        on_click=send(
          if complete {
            Close
          } else if r.project is None {
            Go(Repository)
          } else {
            Go(Catalog)
          },
        ),
        [
          @html.text(
            if complete {
              "Finish setup"
            } else if r.project is None {
              "Register repository"
            } else {
              "Link a Product"
            },
          ),
          @assets.decorative_icon(
            if complete {
              Check
            } else {
              ChevronRight
            },
            size=Sm,
          ),
        ],
      ),
    ]),
  ]
}
