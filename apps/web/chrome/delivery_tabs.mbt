///|
/// All four tabs share the keyboard order, including across the change from a
/// suite plan to a workspace view. A run link can still open Build directly.
fn delivery_tabs(model : Model, emit : @cmd.Emit[Msg]) -> @html.Html {
  let tabs = @state.DeliveryTab::all()
    .iter()
    .map(tab => {
      let active = model.delivery_tab() == tab
      let attrs = @html.Attrs::build()
        .role("tab")
        .aria_selected(active.to_string())
        .tabindex(if active { 0 } else { -1 })
        .on_keydown(event => {
          guard !event.is_composing() &&
            !event.ctrl_key() &&
            !event.alt_key() &&
            !event.meta_key() &&
            !event.shift_key() &&
            tab.move_tab(event.key()) is Some(next) else {
            return @cmd.none
          }
          event.prevent_default()
          emit(Roadmap(DeliveryTabChosen(next)))
        })
      if model.delivery_planning() || model.shows_perspective() {
        attrs.aria_controls(perspective_panel_id) |> ignore
      }
      if tab is (BuildTab | ReviewTab) {
        attrs.aria_label("Switch to \{tab.label()}") |> ignore
      }
      @html.button(
        type_="button",
        id=tab.id(),
        class=if active { "mc-delivery-tab active" } else { "mc-delivery-tab" },
        attrs~,
        on_click=emit(Roadmap(DeliveryTabChosen(tab))),
        tab.label(),
      )
    })
    .collect()
  @html.div(
    class="mc-delivery-tabs",
    attrs=@html.Attrs::build().role("tablist").aria_label("Delivery view"),
    tabs,
  )
}

///|
/// A person who arrives without an open project can pick a run directly.
fn delivery_run_picker(model : Model, emit : @cmd.Emit[Msg]) -> @html.Html {
  let groups : Array[@html.Html] = []
  for project in model.activity_projects() {
    guard model.roadmap.project is None ||
      model.roadmap.project == Some(project.id) else {
      continue
    }
    let content = match model.runs_load(project.id).bind(load => load.reply()) {
      None => @html.p("Reading runs…")
      Some({ runs: Unavailable(reason), .. }) => @html.p(reason)
      Some({ runs: Available(report), .. }) if !report.runs.is_empty() =>
        @rui.sidebar_menu(
          report.runs
          .iter()
          .map(run => {
            run_row(run, marked=None, leave=_ => {
              emit(RunShown(project.id, @state.RunKey::of_run(run)))
            })
          })
          .collect(),
        )
      _ => @html.p("No active runs.")
    }
    groups.push(@html.section([@html.h2(project.title.to_string()), content]))
  }
  @html.div(
    class="mc-delivery-planning",
    id=perspective_panel_id,
    attrs=@html.Attrs::build()
      .role("tabpanel")
      .aria_labelledby(model.delivery_tab().id()),
    [
      @html.header(class="mc-delivery-heading", [
        @html.h1(id=@state.main_title_id, "Tracked runs"),
        delivery_project_filter(model, emit),
      ]),
      ..groups,
    ],
  )
}

///|
fn delivery_project_filter(model : Model, emit : @cmd.Emit[Msg]) -> @html.Html {
  let projects = model.activity_projects()
  let filter = model.roadmap.project
  let options : Array[@html.Html] = [
    @html.option(value="", selected=filter is None, "Entire suite"),
  ]
  for project in projects {
    options.push(
      @html.option(
        value=project.id.to_string(),
        selected=filter == Some(project.id),
        project.title.to_string(),
      ),
    )
  }
  @html.label(class="mc-today-scope", [
    @assets.decorative_icon(Layers),
    @html.select(
      attrs=@html.Attrs::build().aria_label("Delivery scope"),
      on_change=@cmd.Emit(value => {
        if value.is_empty() {
          return emit(Roadmap(ProjectChosen(None)))
        }
        match projects.iter().find_first(p => p.id.to_string() == value) {
          Some(project) => emit(Roadmap(ProjectChosen(Some(project.id))))
          None => @cmd.none
        }
      }),
      options,
    ),
    @assets.decorative_icon(ChevronDown, size=Sm),
  ])
}

///|
fn delivery_planning_view(
  model : Model,
  emit : @cmd.Emit[Msg],
  content : @html.Html,
) -> @html.Html {
  @html.div(class="mc-delivery-planning", [
    @html.header(class="mc-delivery-heading", [
      @html.h1(
        id=@state.main_title_id,
        attrs=@html.Attrs::build().tabindex(-1),
        "Delivery",
      ),
      delivery_project_filter(model, emit),
    ]),
    delivery_tabs(model, emit),
    @html.div(
      id=perspective_panel_id,
      attrs=@html.Attrs::build()
        .role("tabpanel")
        .aria_labelledby(model.delivery_tab().id()),
      content,
    ),
  ])
}
