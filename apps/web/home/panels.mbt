///|
/// Keep all repository and setup journeys inside the same Home navigation.
fn setup_view(model : Model, emit : @cmd.Emit[Msg]) -> @html.Html {
  let s = model.setup
  let overview = model.repository is None &&
    s.screen is None &&
    !s.panel.visible()
  @html.div(class="mc-today mc-home-setup", [
    @html.header(class="mc-today-head", home_navigation(model, emit)),
    if model.repository is Some(draft) {
      repository_setup(model, draft, emit)
    } else {
      @html.fragment([
        @html.div(class="mc-home-setup-title", [
          if overview && (s.report is None || model.demo_project() is Some(_)) {
            @html.h1(
              id="mc-setup-heading",
              class="mc-today-display",
              attrs=@html.Attrs::build().tabindex(-1),
              "Setup",
            )
          } else {
            @html.nothing
          },
          if s.account_view || s.draft.source_read is Some(_) {
            @html.nothing
          } else {
            @rui.button(
              variant=Ghost,
              size=Sm,
              disabled=s.pending && s.screen is Some(Catalog),
              on_click=emit(SetupChanged(Close)),
              [
                @assets.decorative_icon(ChevronLeft, size=Sm),
                @html.text("Back to " + s.return_view.label()),
              ],
            )
          },
        ]),
        setup_checklist(model, emit, s.screen),
      ])
    },
  ])
}

///|
/// Show only saved answers for this checkout. The full report remains in
/// Linked Data and in the review step.
pub fn setup_panel(model : Model, emit : @cmd.Emit[Msg]) -> @ui.DockPanel {
  let s = model.setup
  let (saved, total) = setup_progress(s)
  let rows : Array[@html.Html] = [
    @html.div(class="mc-home-progress", [
      @html.span("Setup progress"),
      @html.strong("\{saved} of \{total} required"),
    ]),
    @html.div(
      class="mc-home-meter",
      attrs=@html.Attrs::build().aria_hidden("true"),
      [
        for i in 0..<total => {
          @html.span(class=if i < saved { "done" } else { "" }, @html.nothing)
        }
      ],
    ),
  ]
  if s.problem is Some(message) {
    rows.push(@html.p(attrs=@html.Attrs::build().role("alert"), message))
  }
  let facts : Array[(SetupStep, @assets.Icon)] = [
    (Profile, Target),
    (Repository, Folder),
    (Role, House),
    (Teams, Layers),
    (Catalog, Package),
  ]
  for pair in facts {
    let (step, icon) = pair
    let answer = if step is Role {
      Some(model.home_persona.label())
    } else {
      s.saved(step)
    }
    if answer is Some(value) {
      rows.push(
        @html.div(class="mc-home-fact", [
          @assets.decorative_icon(icon, size=Sm),
          @html.span(value),
        ]),
      )
    }
  }
  if s.report is Some(report) && report.project is Some(_) && saved < total {
    rows.push(@html.p("No product is linked yet."))
  }
  rows.push(
    @rui.button(
      id="mc-open-setup",
      size=Sm,
      variant=Outline,
      disabled=s.pending,
      on_click=if saved == total {
        emit(ActionChosen(SetHomeView(Setup)))
      } else {
        emit(SetupChanged(Resume))
      },
      [
        @html.text(if saved == total { "Manage setup" } else { "Resume setup" }),
        @assets.decorative_icon(ChevronRight, size=Sm),
      ],
    ),
  )
  {
    id: "home-setup",
    icon: Settings,
    label: "Your setup",
    title: "Your setup",
    count: "",
    content: [@html.div(class="mc-home-panel", rows)],
  }
}

///|
/// A project disclosure keeps each base age beside its own project.
fn activity_project(
  model : Model,
  project : @app.Project,
  base : @state.BaseAge?,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let name = project.title.to_string()
  let label = "mc-setup-label-" + project.id.to_string()
  let summary : Array[@html.Html] = [@html.strong(id=label, name)]
  if base is Some(base) {
    summary.push(@html.span(class="mc-today-meta-item", base_age_text(base)))
  }
  let actions = [
    repository_action(
      model,
      emit,
      "mc-setup-" + project.id.to_string(),
      "Set up project",
      Settings,
      current_target(model, project),
      description=Some(label),
    ),
  ]
  if project.backend == @app.BackendId::git() {
    if project.registration is Some({ count: 0, .. }) {
      actions.push(
        @rui.button(
          variant=Outline,
          size=Sm,
          on_click=emit(ActionChosen(AddWorkspaceAction(project))),
          "Add workspace · " + name,
        ),
      )
    }
    actions.push(
      @rui.button(
        variant=Outline,
        size=Sm,
        attrs=@html.Attrs::build().aria_label(
          "Discover repository activity · " + name,
        ),
        disabled=model.home_scope_locked() ||
          (model.home_view is Setup && model.setup_project_locked()),
        on_click=emit(DiscoverActivity(project.id)),
        "Discover",
      ),
    )
  }
  let attrs = @html.Attrs::build()
  let current = model.home_view is Setup &&
    model.setup_project_id() == Some(project.id)
  @html.details(class="mc-home-project", [
    @html.summary(
      attrs=if current { attrs.aria_current("true") } else { attrs },
      [
        @assets.decorative_icon(Branch, size=Sm),
        @html.span(summary),
        @assets.decorative_icon(ChevronRight, size=Sm),
      ],
    ),
    @html.div(class="mc-repository-actions", actions),
  ])
}

///|
/// Discovery is a separate reading. Never describe it as tracked work.
pub fn activity_panel(model : Model, emit : @cmd.Emit[Msg]) -> @ui.DockPanel {
  let projects = model.activity_projects()
  let rows : Array[@html.Html] = []
  let scope = if model.discovery is Some(_) {
    model.discovery
  } else {
    model.today_project
  }
  let mut latest = None
  if model.discovery is Some(id) {
    rows.push(
      status_line(
        "Repository activity · " +
        projects
        .iter()
        .find_first(p => p.id == id)
        .map(p => p.title.to_string())
        .unwrap_or(""),
      ),
    )
  } else if model.demo_project() is Some(p) {
    rows.push(status_line(p.title.to_string() + " · Local demo"))
  } else {
    if scope is None {
      rows.push(@html.strong("Entire suite"))
    }
    if projects.is_empty() {
      rows.push(
        status_line(
          if model.projects is None {
            "Reading the projects…"
          } else {
            "No tracked projects yet."
          },
        ),
      )
    }
  }
  for project in projects {
    if scope is Some(id) && project.id != id {
      continue
    }
    let reply = model.runs_load(project.id).bind(@state.RunsLoad::reply)
    if reply is Some(r) && r.observed() {
      latest = match latest {
        Some(at) if at >= r.at => latest
        _ => Some(r.at)
      }
    }
    let base = reply.bind(r => r.base_age(project))
    if model.discovery is None && !project.demo {
      rows.push(activity_project(model, project, base, emit))
    } else if base is Some(b) {
      rows.push(@html.span(class="mc-today-meta", base_age_text(b)))
    }
  }
  if latest is Some(at) {
    rows.push(
      @html.p(class="mc-today-meta", [
        @html.text("As of "),
        @html.time(
          datetime=at.to_int64().to_string(),
          @state.clock_text(at, model.utc_offset),
        ),
      ]),
    )
  }
  {
    id: "home-activity",
    icon: Activity,
    label: "Tracked activity",
    title: "Tracked activity",
    count: "",
    content: [@html.div(class="mc-home-panel", rows)],
  }
}

///|
fn base_age_text(base : @state.BaseAge) -> String {
  let what = match base.source {
    Reflog => "updated"
    TipCommit => "last commit"
  }
  "\{base.base} \{what} \{@state.age_text(base.updated_at, base.at)} ago"
}
