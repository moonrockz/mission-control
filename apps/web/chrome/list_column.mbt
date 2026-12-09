// The list column of each strip item in the primary sidebar (design UI-2). The
// rules of the primary sidebar (Ctrl+B or Cmd+B, the width and the sheet of a
// small window) apply to each list column, because the sidebar shell is the
// same and only its content changes.

///|
/// The content of the list column of the primary sidebar.
priv enum ListColumn {
  /// The views of Home.
  HomeViews
  /// The projects, with the control that adds a project.
  Projects
  /// The runs of the open project.
  Runs(@app.Project)
  /// The name of a strip item whose view is not ready.
  NotReady(StripItem)
}

///|
/// The list column of the selected strip item. Delivery with no open project
/// shows the projects, so the user can open one.
fn ListColumn::of_model(model : Model) -> ListColumn {
  match model.strip {
    Home => HomeViews
    Intent | Knowledge => Projects
    Delivery =>
      match model.open_project() {
        Some(project) => Runs(project)
        None => Projects
      }
    Products | Agents | Process => NotReady(model.strip)
  }
}

///|
/// The accessible name of the sheet of a small window with the list column.
fn ListColumn::sheet_label(self : ListColumn) -> String {
  match self {
    HomeViews => "Home"
    Projects => "Projects"
    Runs(_) => "Runs"
    NotReady(item) => item.label()
  }
}

///|
/// The accessible name of the control that opens the sheet on a small window.
fn ListColumn::sheet_trigger_label(self : ListColumn) -> String {
  match self {
    HomeViews => "Show the views of Home"
    Projects => "Show the project list"
    Runs(_) => "Show the run list"
    NotReady(item) => "Show the list of \{item.label()}"
  }
}

///|
/// The accessible name of the control that closes the sheet on a small window.
fn ListColumn::sheet_close_label(self : ListColumn) -> String {
  match self {
    HomeViews => "Close the views of Home"
    Projects => "Close the project list"
    Runs(_) => "Close the run list"
    NotReady(item) => "Close the list of \{item.label()}"
  }
}

///|
/// The content of the list column. `leave` sends a message and closes the sheet
/// of a small window first, and `act` does the same for an action.
fn list_column_content(
  model : Model,
  emit : @cmd.Emit[Msg],
  leave~ : (Msg) -> @cmd.Cmd,
  act~ : (Action) -> @cmd.Cmd,
  sheet~ : Bool,
) -> @html.Html {
  match ListColumn::of_model(model) {
    HomeViews => home_list_column()
    Projects => projects_list_column(model, emit, act~, sheet~)
    Runs(project) => runs_list_column(model, project, emit, leave~)
    NotReady(item) =>
      @rui.sidebar_group([
        @rui.sidebar_group_label(item.label()),
        @html.p(class="mc-list-note", "This view is not ready."),
      ])
  }
}

///|
/// The projects, with the control that adds a project.
fn projects_list_column(
  model : Model,
  emit : @cmd.Emit[Msg],
  act~ : (Action) -> @cmd.Cmd,
  sheet~ : Bool,
) -> @html.Html {
  @rui.sidebar_group([
    @rui.sidebar_group_label("Projects"),
    @rui.sidebar_group_action(
      title=Action::AddProject.title(),
      aria_label=Action::AddProject.title(),
      attrs=action_attrs(AddProject, model),
      style=["width:1.5rem;height:1.5rem;top:0.75rem"],
      on_click=act(AddProject),
      @assets.decorative_icon(Plus),
    ),
    @rui.sidebar_group_content(
      @rui.sidebar_menu(
        attrs=if sheet {
          @html.Attrs::build()
        } else {
          @html.Attrs::build().data_set("mc-sidebar-hover", "true")
        },
        style=["gap:0.25rem"],
        project_rows(model, act, toggle=id => emit(ProjectTreeToggled(id))),
      ),
    ),
  ])
}

///|
/// The layout of a row of a list column: one or two lines of text.
let list_row_style : String = "flex-direction:column;align-items:stretch;justify-content:center;gap:0.15rem;height:auto;min-height:2rem;padding:0.45rem 0.55rem"

///|
/// The views of Home: `Today`, which is selected, and the persona views, which
/// have no view yet and cannot be selected (spec "Home list column").
fn home_list_column() -> @html.Html {
  let items = @state.HomeView::all().map(view => {
    let label = view.label()
    if view.is_ready() {
      @rui.sidebar_menu_item(
        @rui.sidebar_menu_button(
          is_active=true,
          class="mc-row mc-tree-card mc-tree-active",
          attrs=@html.Attrs::build().aria_current("page"),
          style=[list_row_style],
          @html.span(class="mc-cut mc-list-title", label),
        ),
      )
    } else {
      @rui.sidebar_menu_item(
        @rui.sidebar_menu_button(
          class="mc-row mc-tree-card mc-list-unready",
          style=[list_row_style],
          attrs=@html.Attrs::build().aria_disabled("true"),
          @html.span(class="mc-list-lines", [
            @html.span(class="mc-cut mc-list-title", label),
            @html.span(class="mc-list-note", "No view yet"),
          ]),
        ),
      )
    }
  })
  @rui.sidebar_group([
    @rui.sidebar_group_label("Home"),
    @rui.sidebar_group_content(
      @rui.sidebar_menu(style=["gap:0.25rem"], items.iter().collect()),
    ),
  ])
}

///|
/// The runs of the open project in the order of Home, each with its name, kind
/// and health (spec "Delivery lists the runs").
fn runs_list_column(
  model : Model,
  project : @app.Project,
  emit : @cmd.Emit[Msg],
  leave~ : (Msg) -> @cmd.Cmd,
) -> @html.Html {
  let body : @html.Html = match model.runs_load(project.id) {
    None | Some(Waiting(None)) =>
      @html.p(class="mc-list-note", "Reading the runs…")
    Some(load) =>
      match load.reply() {
        Some({ runs: Unavailable(reason), .. }) =>
          @html.p(class="mc-list-note", "The runs are unavailable: \{reason}")
        Some({ runs: Available(report), .. }) if report.runs.is_empty() &&
          report.parked.is_empty() =>
          @html.p(class="mc-list-note", "No runs in \{project.title}.")
        Some({ runs: Available(report), at, }) => {
          let marked = model.marked_run()
          let rows = report.runs
            .iter()
            .map(run => run_row(run, marked~, leave~))
            .collect()
          rows.append(parked_rows(report.parked, model.parked_folder, at, emit))
          @rui.sidebar_menu(style=["gap:0.25rem"], rows)
        }
        None => @html.nothing
      }
  }
  @rui.sidebar_group([
    @rui.sidebar_group_label(
      @html.span(class="mc-cut", "Runs of \{project.title}"),
    ),
    @rui.sidebar_group_content(body),
  ])
}

///|
/// The DOM ID of the folder button of the parked runs in Delivery.
pub let delivery_parked_folder_id : String = "mc-delivery-parked-folder"

///|
/// The DOM ID of the list of the parked runs in Delivery.
pub let delivery_parked_rows_id : String = "mc-delivery-parked-rows"

///|
/// The folder of parked runs after the runs in the list column of Delivery,
/// and its rows only while it is open (spec "Parked runs in Delivery").
fn parked_rows(
  parked : ReadOnlyArray[@app.ParkedRun],
  folder : @state.ParkedFolder,
  at : @app.UnixMillis,
  emit : @cmd.Emit[Msg],
) -> Array[@html.Html] {
  guard !parked.is_empty() else { [] }
  let attrs = @html.Attrs::build().aria_expanded(folder.expanded())
  if folder is FolderOpen {
    attrs.aria_controls(delivery_parked_rows_id) |> ignore
  }
  let toggle = @rui.sidebar_menu_item(
    @html.button(
      id=delivery_parked_folder_id,
      class="mc-parked-toggle mc-parked-toggle-list",
      type_="button",
      attrs~,
      on_click=emit(SetParkedFolder(folder.other())),
      [
        @assets.decorative_icon(
          match folder {
            FolderOpen => ChevronDown
            FolderClosed => ChevronRight
          },
        ),
        @html.text(@state.parked_folder_label(parked.length())),
      ],
    ),
  )
  guard folder is FolderOpen else { [toggle] }
  let items = parked
    .iter()
    .map(item => {
      @html.li(class="mc-parked-item", [
        @html.span(class="mc-cut mc-list-title", item.name().to_string()),
        @html.span(class="mc-list-meta", [
          @html.span(@state.parked_reason_text(item.reason)),
          @html.span(@state.age_text(item.last_commit_at, at)),
        ]),
      ])
    })
    .collect()
  [
    toggle,
    @rui.sidebar_menu_item(
      @html.ul(
        id=delivery_parked_rows_id,
        class="mc-parked-list",
        attrs=@html.Attrs::build().aria_label("Parked runs"),
        items,
      ),
    ),
  ]
}

///|
/// The row of one run in the list column of Delivery: its name, its branch or
/// `On the base`, its kind and its health. The branch tells apart two runs of
/// one change.
fn run_row(
  run : @app.Run,
  marked~ : @state.RunKey?,
  leave~ : (Msg) -> @cmd.Cmd,
) -> @html.Html {
  let key = @state.RunKey::of_run(run)
  let is_marked = marked == Some(key)
  let attrs = @html.Attrs::build()
  if is_marked {
    attrs.aria_current("true") |> ignore
  }
  @rui.sidebar_menu_item(
    @rui.sidebar_menu_button(
      is_active=is_marked,
      class=if is_marked {
        "mc-row mc-tree-card mc-tree-active"
      } else {
        "mc-row mc-tree-card"
      },
      title=match run.branch {
        Some(branch) => branch.to_string()
        None => "\{run.name} (no branch)"
      },
      attrs~,
      on_click=leave(RunSelected(key)),
      style=[list_row_style],
      @html.span(class="mc-list-lines", [
        @html.span(class="mc-cut mc-list-title", run.name.to_string()),
        @html.span(
          class="mc-cut mc-list-branch",
          match run.branch {
            Some(branch) => branch.to_string()
            None => "On the base"
          },
        ),
        @html.span(class="mc-list-meta", [
          @html.span(@state.run_kind_label(run.kind)),
          @ui.run_health_badge(run.health),
        ]),
      ]),
    ),
  )
}

///|
/// The numbers of the run that the user selected in Delivery, when no workspace
/// has its branch. They show above the view of Delivery.
fn run_numbers(model : Model) -> @html.Html? {
  guard model.strip is Delivery else { None }
  guard model.selected_run_facts() is Some((run, reply)) else { None }
  let fact = (label : String, value : String) => {
    @html.div(class="mc-run-fact", [@html.dt(label), @html.dd(value)])
  }
  let facts : Array[@html.Html] = [
    fact("Kind", @state.run_kind_label(run.kind)),
    fact(
      "Branch",
      match run.branch {
        Some(branch) => branch.to_string()
        None => "No branch"
      },
    ),
    fact(
      "Tasks",
      match @state.run_tasks(run) {
        Some((ticked, total)) => "\{ticked} of \{total}"
        None => "No change"
      },
    ),
  ]
  match run.size {
    Some(size) => {
      facts.push(
        fact(
          "After delivery",
          "\{@state.count_text(size.requirement_lines_after_delivery, "requirement line")}, \{@state.count_text(size.commits_after_delivery, "commit")}",
        ),
      )
      facts.push(
        fact(
          "Whole run",
          "\{@state.count_text(size.commits, "commit")}, \{@state.grouped(size.requirement_lines)} requirement and \{@state.grouped(size.delivery_lines)} delivery lines",
        ),
      )
    }
    None => ()
  }
  facts.push(fact("Idle", @state.age_text(run.last_commit_at, reply.at)))
  facts.push(
    fact(
      "Pull request",
      match run.pull_request {
        Some(pr) =>
          if pr.draft {
            "\{pr.number} (draft)"
          } else {
            "\{pr.number}"
          }
        None => "None"
      },
    ),
  )
  Some(
    @html.section(
      class="mc-run-numbers",
      attrs=@html.Attrs::build().aria_label("Run \{run.name}"),
      [
        @html.div(class="mc-run-numbers-head", [
          @html.h2(class="mc-run-numbers-title", run.name.to_string()),
          @ui.run_health_badge(run.health),
          @html.span(class="mc-list-note", "No workspace has this branch."),
        ]),
        @html.dl(class="mc-run-facts", facts),
      ],
    ),
  )
}
