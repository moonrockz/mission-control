// The list column of each strip item in the primary sidebar (design UI-2). The
// rules of the primary sidebar (Ctrl+B or Cmd+B, the width and the sheet of a
// small window) apply to each list column, because the sidebar shell is the
// same and only its content changes.

///|
/// The content of the list column of the primary sidebar.
priv enum ListColumn {
  /// The projects, with the control that adds a project.
  Projects
  /// The runs of the open project.
  Runs(@app.Project)
  /// The declared products, suites, and standalone components of the open project.
  ProductsList(@app.Project)
  Sessions
  PeopleList
}

///|
/// The list column of the selected strip item. Delivery with no open project
/// shows the projects, so the user can open one.
fn ListColumn::of_model(model : Model) -> ListColumn {
  match model.strip {
    // Only workspace views mount a list column. Home uses canvas tabs.
    Home | Intent | Knowledge => Projects
    Delivery =>
      match model.open_project() {
        Some(project) => Runs(project)
        None => Projects
      }
    Products =>
      match model.open_project() {
        Some(project) => ProductsList(project)
        None => Projects
      }
    Process => Projects
    People => PeopleList
    Agents =>
      if model.active_workspace_ref() is Some(_) {
        Sessions
      } else {
        Projects
      }
  }
}

///|
/// The accessible name of the sheet of a small window with the list column.
fn ListColumn::sheet_label(self : ListColumn) -> String {
  match self {
    Projects => "Projects"
    Runs(_) => "Runs"
    ProductsList(_) => "Product catalog"
    PeopleList => "People"
    Sessions => "Sessions"
  }
}

///|
/// The accessible name of the control that opens the sheet on a small window.
fn ListColumn::sheet_trigger_label(self : ListColumn) -> String {
  match self {
    Projects => "Show the project list"
    Runs(_) => "Show the run list"
    ProductsList(_) => "Show the products list"
    PeopleList => "Show People sections"
    Sessions => "Show sessions"
  }
}

///|
/// The accessible name of the control that closes the sheet on a small window.
fn ListColumn::sheet_close_label(self : ListColumn) -> String {
  match self {
    Projects => "Close the project list"
    Runs(_) => "Close the run list"
    ProductsList(_) => "Close the products list"
    PeopleList => "Close People sections"
    Sessions => "Close sessions"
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
  sessions~ : ((Msg) -> @cmd.Cmd) -> @html.Html = _ => @html.nothing,
) -> @html.Html {
  match ListColumn::of_model(model) {
    PeopleList =>
      @rui.sidebar_group([
        @rui.sidebar_group_label("People"),
        @rui.sidebar_group_content(
          @rui.sidebar_menu(
            @state.PeopleSection::all()
            .iter()
            .map(section => {
              let active = section == model.setup.people
              let attrs = @html.Attrs::build()
              if active {
                attrs.aria_current("page") |> ignore
              }
              @rui.sidebar_menu_item(
                @rui.sidebar_menu_button(
                  is_active=active,
                  attrs~,
                  on_click=leave(SetupChanged(Browse(section))),
                  [
                    @assets.decorative_icon(
                      match section {
                        Directory => Users
                        Teams => Layers
                        Organization => Branch
                        Roles => Target
                        Responsibilities => Check
                      },
                    ),
                    @html.span(section.label()),
                  ],
                ),
              )
            })
            .collect(),
          ),
        ),
      ])
    Sessions =>
      if sheet == (model.window is Small) {
        sessions(leave)
      } else {
        @html.nothing
      }
    Projects => projects_list_column(model, emit, act~, sheet~)
    Runs(project) => runs_list_column(model, project, emit, leave~)
    ProductsList(project) => products_list_column(model, project, emit, leave~)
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
        Some({ runs: Empty, .. }) =>
          @html.p(class="mc-list-note", "No tracked branches.")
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
          if marked is Some(key) &&
            report.runs.iter().find_first(run => key.is_of(run)) is Some(run) &&
            run.live is Some(live) {
            if model.improvements.report(project.id) is Some(history) {
              for item in history.rows {
                if (
                    item.run == Some(live.run_id) ||
                    item.parent == Some(live.run_id)
                  ) &&
                  item.kind is (Participant | Plan | Outcome | Trial) {
                  rows.push(
                    @html.li(class="mc-automation-event", [
                      @rui.button(
                        variant=Outline,
                        on_click=leave(
                          Improvements(Open(project.id, Some(item.id))),
                        ),
                        "Improvements · " + item.title,
                      ),
                      @html.span(class="mc-automation-revision", item.detail),
                    ]),
                  )
                }
              }
            }
            if model.automation.errors
              .iter()
              .any(error => error.0 == project.id) ||
              model.automation
              .for_run(project.id, run)
              .iter()
              .any(row => {
                row.detail
                is Definition(
                  {
                    overview: Some({ permissions: { history: false, .. }, .. }),
                    ..
                  },
                )
              }) {
              rows.push(
                @html.li(
                  class="mc-list-note",
                  "Some trigger history is restricted or unavailable.",
                ),
              )
            }
            for entry in model.automation.for_run(project.id, run) {
              guard entry.detail is Activity(activity) else { continue }
              rows.push(
                @html.li(class="mc-automation-event", [
                  @html.span(
                    class="mc-automation-name",
                    @state.clock_text(activity.at, model.utc_offset) +
                    " · " +
                    activity.status,
                  ),
                  @html.span(entry.rule.text),
                  @html.span(
                    class="mc-automation-revision",
                    entry.revision.to_string(),
                  ),
                  if activity.reason is Some(reason) {
                    @html.span(reason)
                  } else {
                    @html.nothing
                  },
                  automation_evidence(model, entry, activity, emit),
                  if activity.answer is Some(answer) {
                    @html.span(answer.text)
                  } else {
                    @html.nothing
                  },
                  @rui.button(
                    size=Sm,
                    variant=Outline,
                    on_click=leave(Automation(ReviewRequest(entry))),
                    "Inspect rule",
                  ),
                ]),
              )
            }
          }
          rows.append(
            parked_rows(
              model,
              project.id,
              report,
              model.parked_folder,
              at,
              emit,
            ),
          )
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
    if model.discovery == Some(project.id) &&
      model.selected_run is Some(BranchRun(_)) {
      @rui.button(
        variant=Outline,
        on_click=leave(ActionChosen(AddWorkspaceAction(project))),
        "Add workspace…",
      )
    } else {
      @html.nothing
    },
    if model.discovery is Some(_) {
      @rui.button(
        variant=Outline,
        on_click=emit(ReturnToTracked),
        "Back to tracked activity",
      )
    } else if project.backend == @app.BackendId::git() {
      @rui.button(
        variant=Outline,
        on_click=emit(DiscoverActivity(project.id)),
        "Discover repository activity",
      )
    } else {
      @html.nothing
    },
  ])
}

///|
/// True when the label of the declared type contains the search text `q`.
fn declared_type_matches(declared : @app.DeclaredType?, q : String) -> Bool {
  declared is Some({ label, .. }) && label.to_lower().contains(q)
}

///|
/// The type of a component in a list: the label of its declared type, and the
/// architectural kind, such as `service`. A component with neither shows
/// `Component`.
fn component_type_text(comp : @app.DeclaredComponent) -> String {
  match (comp.declared_type, comp.kind) {
    (Some({ label, .. }), Some(kind)) => "\{label} · \{kind}"
    (Some({ label, .. }), None) => label
    (None, kind) => kind.unwrap_or("Component")
  }
}

///|
fn product_matches_query(prod : @app.DeclaredProduct, q : String) -> Bool {
  if q.is_empty() {
    return true
  }
  prod.title.to_lower().contains(q) ||
  prod.description.to_lower().contains(q) ||
  prod.bundle_label.to_lower().contains(q) ||
  prod.document_path.to_lower().contains(q) ||
  declared_type_matches(prod.declared_type, q) ||
  prod.owner.map(o => o.to_lower().contains(q)).unwrap_or(false)
}

///|
fn component_matches_query(comp : @app.DeclaredComponent, q : String) -> Bool {
  if q.is_empty() {
    return true
  }
  comp.title.to_lower().contains(q) ||
  comp.description.to_lower().contains(q) ||
  comp.bundle_label.to_lower().contains(q) ||
  comp.document_path.to_lower().contains(q) ||
  comp.kind.map(k => k.to_lower().contains(q)).unwrap_or(false) ||
  declared_type_matches(comp.declared_type, q) ||
  comp.owner.map(o => o.to_lower().contains(q)).unwrap_or(false)
}

///|
/// The declared products, product suites (with member products indented), and
/// standalone components of the open project's active workspace, with catalog
/// search, kind filter chips, validation count badges, and always-reachable
/// `Archive` and `Recycle bin` utility navigation.
fn products_list_column(
  model : Model,
  project : @app.Project,
  emit : @cmd.Emit[Msg],
  leave~ : (Msg) -> @cmd.Cmd,
) -> @html.Html {
  let pa = model.products_authoring
  let body : @html.Html = match model.active_products_load() {
    Idle | Loading => @html.p(class="mc-list-note", "Reading the products…")
    Failed(reason) =>
      @html.p(class="mc-list-note", "The products are unavailable: \{reason}")
    Ready(Unavailable(reason)) =>
      @html.p(class="mc-list-note", "The products are unavailable: \{reason}")
    Ready(Available(report)) => {
      let query = pa.query.trim().to_owned().to_lower()
      let rows : Array[@html.Html] = []

      // Catalog search & kind filter chips.
      let filter_chips : Array[@html.Html] = [
          @state.ProductsKindFilter::All,
          Suites,
          Products,
          Components,
        ]
        .iter()
        .map(kind => {
          let active = pa.kind_filter == kind
          @html.button(
            type_="button",
            class=if active {
              "mc-prod-filter-chip mc-prod-filter-chip-active"
            } else {
              "mc-prod-filter-chip"
            },
            attrs=@html.Attrs::build().aria_pressed(
              if active {
                "true"
              } else {
                "false"
              },
            ),
            on_click=emit(ProductsAction(SetKindFilter(kind))),
            kind.label(),
          )
        })
        .collect()
      let mode_tabs = @state.ProductsMode::all()
        .iter()
        .map(mode => {
          let active = model.products_mode == mode
          @html.button(
            type_="button",
            class=if active {
              "mc-prod-mode-tab mc-prod-mode-tab-active"
            } else {
              "mc-prod-mode-tab"
            },
            attrs=@html.Attrs::build()
              .role("tab")
              .aria_selected(active.to_string()),
            on_click=emit(ActionChosen(SetProductsMode(mode))),
            mode.label(),
          )
        })
        .collect()
      let controls = @html.div(class="mc-prod-sidebar-controls", [
        @html.div(
          class="mc-prod-mode-tabs",
          attrs=@html.Attrs::build()
            .role("tablist")
            .aria_label("Products views"),
          mode_tabs,
        ),
        @html.div(class="mc-prod-search-wrap", [
          @html.span(
            class="mc-prod-search-icon",
            @assets.decorative_icon(Search, size=Sm),
          ),
          @html.input(
            id="mc-products-search",
            class="mc-prod-search-input",
            input_type=Search,
            value=pa.query,
            placeholder=if model.products_mode is Capabilities {
              "Filter capabilities…"
            } else {
              "Filter catalog…"
            },
            attrs=@html.Attrs::build().aria_label(
              if model.products_mode is Capabilities {
                "Filter capabilities"
              } else {
                "Filter products catalog"
              },
            ),
            on_input=v => emit(ProductsAction(SetQuery(v))),
          ),
        ]),
        if model.products_mode is Catalog {
          @html.div(
            class="mc-prod-filter-chips",
            attrs=@html.Attrs::build()
              .role("group")
              .aria_label("Filter by kind"),
            filter_chips,
          )
        } else {
          @html.nothing
        },
      ])

      if model.products_mode is Capabilities {
        let cap_rows : Array[@html.Html] = []
        let mut matched_caps = 0
        for cap in report.capabilities {
          let matches = query.is_empty() ||
            cap.title.to_lower().contains(query) ||
            cap.description.to_lower().contains(query) ||
            declared_type_matches(cap.declared_type, query) ||
            cap.document_path.to_lower().contains(query)
          if !matches {
            continue
          }
          matched_caps += 1
          let sel = @state.ProductsSelection::SelectedCapability(
            cap.bundle_label,
            cap.document_path,
          )
          let active = model.products_selection == sel
          let attrs = @html.Attrs::build()
          if active {
            attrs.aria_current("page") |> ignore
          }
          let avail_badge : @html.Html = match cap.availability {
            Some(Available) => @html.span(class="mc-pill-good", "available")
            Some(Proposed) => @html.span(class="mc-pill-brand", "proposed")
            Some(Custom(other)) => @html.span(class="mc-chip-tag", other)
            None => @html.nothing
          }
          cap_rows.push(
            @rui.sidebar_menu_item(
              @rui.sidebar_menu_button(
                is_active=active,
                class=if active {
                  "mc-row mc-tree-card mc-tree-active"
                } else {
                  "mc-row mc-tree-card"
                },
                title="\{cap.title} (\{cap.bundle_label})",
                attrs~,
                on_click=leave(ProductsSelectionChosen(sel)),
                style=[list_row_style],
                @html.span(class="mc-list-lines", [
                  @html.span(class="mc-cut mc-list-title", cap.title),
                  @html.span(class="mc-list-meta", [
                    match cap.declared_type {
                      Some(declared) => @html.span(declared.label)
                      None => @html.nothing
                    },
                    avail_badge,
                    @html.span(
                      @ui.count_text(
                        cap.components.length(),
                        "component",
                        "components",
                      ),
                    ),
                  ]),
                ]),
              ),
            ),
          )
        }
        if report.capabilities.is_empty() {
          cap_rows.push(
            @rui.sidebar_menu_item(
              @html.p(
                class="mc-list-note",
                "No capabilities declared in \{project.title}.",
              ),
            ),
          )
        } else if matched_caps == 0 {
          cap_rows.push(
            @rui.sidebar_menu_item(
              @html.p(
                class="mc-list-note",
                "No matching capabilities for the current filter.",
              ),
            ),
          )
        }
        return @rui.sidebar_group([
          @rui.sidebar_group_label(
            @html.span(class="mc-cut", "Capabilities · \{project.title}"),
          ),
          @rui.sidebar_group_content(
            @html.div(style=["display:flex;flex-direction:column;gap:0.5rem"], [
              controls,
              @rui.sidebar_menu(style=["gap:0.25rem"], cap_rows),
            ]),
          ),
        ])
      }

      let has_active = !report.products.is_empty() ||
        !report.standalone_components.is_empty()

      if has_active {
        let landscape_active = model.products_selection == LandscapeGraph
        let landscape_attrs = @html.Attrs::build()
        if landscape_active {
          landscape_attrs.aria_current("page") |> ignore
        }
        rows.push(
          @rui.sidebar_menu_item(
            @rui.sidebar_menu_button(
              is_active=landscape_active,
              class=if landscape_active {
                "mc-row mc-tree-card mc-tree-active"
              } else {
                "mc-row mc-tree-card"
              },
              attrs=landscape_attrs,
              on_click=leave(ProductsSelectionChosen(LandscapeGraph)),
              style=[list_row_style],
              @html.span(class="mc-list-lines", [
                @html.span(class="mc-cut mc-list-title", "Landscape Graph"),
                @html.span(
                  class="mc-list-note",
                  @ui.count_text(
                    report.products.length(),
                    "product",
                    "products",
                  ) +
                  " · \{report.standalone_components.length()} standalone",
                ),
              ]),
            ),
          ),
        )
      } else {
        rows.push(
          @rui.sidebar_menu_item(
            @html.p(
              class="mc-list-note",
              "No active products declared in \{project.title}.",
            ),
          ),
        )
      }

      // Active catalog rows filtered by kind_filter and query.
      let mut matched_any = false
      if has_active && !(pa.kind_filter is Components) {
        let by_key : Map[String, @app.DeclaredProduct] = Map([])
        let children_of : Map[String, Array[String]] = Map([])
        let has_parent : Map[String, Bool] = Map([])
        for prod in report.products {
          let pk = "\{prod.bundle_label}::\{prod.document_path}"
          by_key[pk] = prod
        }
        fn attach(parent_k : String, child_k : String) {
          guard parent_k != child_k else { return }
          guard by_key.contains(parent_k) && by_key.contains(child_k) else {
            return
          }
          let list = match children_of.get(parent_k) {
            Some(existing) => existing
            None => {
              let fresh : Array[String] = []
              children_of[parent_k] = fresh
              fresh
            }
          }
          if !list.contains(child_k) {
            list.push(child_k)
          }
          has_parent[child_k] = true
        }
        for prod in report.products {
          let pk = "\{prod.bundle_label}::\{prod.document_path}"
          for mref in prod.member_products {
            attach(pk, "\{mref.bundle_label}::\{mref.document_path}")
          }
          if prod.suite is Some(sref) {
            attach("\{sref.bundle_label}::\{sref.document_path}", pk)
          }
        }
        let emitted : Map[String, Bool] = Map([])
        fn kind_allows(prod : @app.DeclaredProduct) -> Bool {
          match pa.kind_filter {
            All => true
            Suites => prod.kind is Suite
            Products => prod.kind is Product
            Components => false
          }
        }
        fn push_product_tree(pk : String, depth : Int32) {
          guard !emitted.contains(pk) else { return }
          guard by_key.get(pk) is Some(prod) else { return }
          emitted[pk] = true
          let show_this = kind_allows(prod) &&
            product_matches_query(prod, query)
          if show_this {
            matched_any = true
            let sel = @state.ProductsSelection::SelectedProduct(
              prod.bundle_label,
              prod.document_path,
            )
            let active = model.products_selection == sel ||
              model.products_selection ==
              EditDraft(prod.bundle_label, prod.document_path)
            let attrs = @html.Attrs::build()
            if active {
              attrs.aria_current("page") |> ignore
            }
            let kind_badge = match prod.kind {
              Suite => "Suite"
              Product => "Product"
            }
            let effective_depth = if pa.kind_filter is All && query.is_empty() {
              depth
            } else {
              0
            }
            let indent_style = if effective_depth > 0 {
              "padding-left:\{0.55 + effective_depth.to_double() * 0.85}rem"
            } else {
              ""
            }
            let row_styles = if indent_style.is_empty() {
              [list_row_style]
            } else {
              [list_row_style, indent_style]
            }
            rows.push(
              @rui.sidebar_menu_item(
                @rui.sidebar_menu_button(
                  is_active=active,
                  class=if active {
                    "mc-row mc-tree-card mc-tree-active"
                  } else {
                    "mc-row mc-tree-card"
                  },
                  title="\{prod.title} (\{prod.bundle_label})",
                  attrs~,
                  on_click=leave(ProductsSelectionChosen(sel)),
                  style=row_styles,
                  @html.span(class="mc-list-lines", [
                    @html.span(class="mc-cut mc-list-title", prod.title),
                    @html.span(class="mc-list-meta", [
                      @html.span(
                        @app.type_label(prod.declared_type, kind_badge),
                      ),
                      match prod.version {
                        Some(v) => @html.span(v)
                        None => @html.nothing
                      },
                      if prod.problem_count > 0 {
                        @html.span(
                          class="mc-pill-warn",
                          "\{prod.problem_count}",
                        )
                      } else {
                        @html.nothing
                      },
                    ]),
                  ]),
                ),
              ),
            )
          }
          for child_k in children_of.get(pk).unwrap_or([]) {
            push_product_tree(child_k, depth + 1)
          }
        }
        for prod in report.products {
          let pk = "\{prod.bundle_label}::\{prod.document_path}"
          if !has_parent.contains(pk) {
            push_product_tree(pk, 0)
          }
        }
        for prod in report.products {
          let pk = "\{prod.bundle_label}::\{prod.document_path}"
          push_product_tree(pk, 0)
        }
      }

      if has_active && pa.kind_filter is Components {
        // Show all components across products and standalone matching query.
        for prod in report.products {
          for comp in prod.components {
            if !component_matches_query(comp, query) {
              continue
            }
            matched_any = true
            let sel = @state.ProductsSelection::SelectedProduct(
              prod.bundle_label,
              prod.document_path,
            )
            let active = model.products_selection == sel
            rows.push(
              @rui.sidebar_menu_item(
                @rui.sidebar_menu_button(
                  is_active=active,
                  class=if active {
                    "mc-row mc-tree-card mc-tree-active"
                  } else {
                    "mc-row mc-tree-card"
                  },
                  title="\{comp.title} (\{prod.title})",
                  on_click=leave(ProductsSelectionChosen(sel)),
                  style=[list_row_style],
                  @html.span(class="mc-list-lines", [
                    @html.span(class="mc-cut mc-list-title", comp.title),
                    @html.span(class="mc-list-meta", [
                      @html.span(component_type_text(comp)),
                      @html.span(prod.title),
                      if comp.problem_count > 0 {
                        @html.span(
                          class="mc-pill-warn",
                          "\{comp.problem_count}",
                        )
                      } else {
                        @html.nothing
                      },
                    ]),
                  ]),
                ),
              ),
            )
          }
        }
      }

      if has_active && (pa.kind_filter is All || pa.kind_filter is Components) {
        let matched_standalone = report.standalone_components
          .iter()
          .filter(c => component_matches_query(c, query))
          .collect()
        if !matched_standalone.is_empty() {
          matched_any = true
          rows.push(
            @rui.sidebar_menu_item(
              @html.span(
                class="mc-kicker",
                style=["display:block;padding:0.5rem 0.55rem 0.2rem"],
                "Standalone Components",
              ),
            ),
          )
          for comp in matched_standalone {
            let sel = @state.ProductsSelection::SelectedStandaloneComponent(
              comp.bundle_label,
              comp.document_path,
            )
            let active = model.products_selection == sel ||
              model.products_selection ==
              EditDraft(comp.bundle_label, comp.document_path)
            let attrs = @html.Attrs::build()
            if active {
              attrs.aria_current("page") |> ignore
            }
            rows.push(
              @rui.sidebar_menu_item(
                @rui.sidebar_menu_button(
                  is_active=active,
                  class=if active {
                    "mc-row mc-tree-card mc-tree-active"
                  } else {
                    "mc-row mc-tree-card"
                  },
                  title="\{comp.title} (\{comp.bundle_label})",
                  attrs~,
                  on_click=leave(ProductsSelectionChosen(sel)),
                  style=[list_row_style],
                  @html.span(class="mc-list-lines", [
                    @html.span(class="mc-cut mc-list-title", comp.title),
                    @html.span(class="mc-list-meta", [
                      @html.span(component_type_text(comp)),
                      @html.span(comp.bundle_label),
                      if comp.problem_count > 0 {
                        @html.span(
                          class="mc-pill-warn",
                          "\{comp.problem_count}",
                        )
                      } else {
                        @html.nothing
                      },
                    ]),
                  ]),
                ),
              ),
            )
          }
        }
      }

      if has_active &&
        !matched_any &&
        (!query.is_empty() || !(pa.kind_filter is All)) {
        rows.push(
          @rui.sidebar_menu_item(
            @html.p(
              class="mc-list-note",
              "No matching items for the current filter.",
            ),
          ),
        )
      }

      // Utility navigation: Archive and Recycle bin (always visible regardless of filter).
      let archived_count = report.archived_products.length() +
        report.archived_components.length()
      let trash_count = report.trashed_items.length()
      let archive_active = model.products_selection is ArchiveList ||
        model.products_selection is ArchivedDetail(_, _)
      let trash_active = model.products_selection is RecycleBin
      let archive_attrs = @html.Attrs::build()
      if archive_active {
        archive_attrs.aria_current("page") |> ignore
      }
      let trash_attrs = @html.Attrs::build()
      if trash_active {
        trash_attrs.aria_current("page") |> ignore
      }
      let utility_nav = @html.div(class="mc-prod-util-section", [
        @rui.sidebar_menu_button(
          id="mc-products-nav-archive",
          is_active=archive_active,
          class=if archive_active {
            "mc-row mc-tree-card mc-tree-active"
          } else {
            "mc-row mc-tree-card"
          },
          attrs=archive_attrs,
          on_click=leave(ProductsSelectionChosen(ArchiveList)),
          style=[list_row_style],
          @html.span(
            style=[
              "display:flex;align-items:center;justify-content:space-between;width:100%;gap:0.4rem",
            ],
            [
              @html.span(
                style=["display:inline-flex;align-items:center;gap:0.4rem"],
                [
                  @assets.decorative_icon(Archive, size=Sm),
                  @html.span(class="mc-list-title", "Archive"),
                ],
              ),
              @html.span(class="mc-list-meta", "\{archived_count}"),
            ],
          ),
        ),
        @rui.sidebar_menu_button(
          id="mc-products-nav-trash",
          is_active=trash_active,
          class=if trash_active {
            "mc-row mc-tree-card mc-tree-active"
          } else {
            "mc-row mc-tree-card"
          },
          attrs=trash_attrs,
          on_click=leave(ProductsSelectionChosen(RecycleBin)),
          style=[list_row_style],
          @html.span(
            style=[
              "display:flex;align-items:center;justify-content:space-between;width:100%;gap:0.4rem",
            ],
            [
              @html.span(
                style=["display:inline-flex;align-items:center;gap:0.4rem"],
                [
                  @assets.decorative_icon(Trash, size=Sm),
                  @html.span(class="mc-list-title", "Recycle bin"),
                ],
              ),
              @html.span(class="mc-list-meta", "\{trash_count}"),
            ],
          ),
        ),
      ])

      @html.div([
        controls,
        @rui.sidebar_menu(style=["gap:0.25rem"], rows),
        utility_nav,
      ])
    }
  }
  @rui.sidebar_group([
    @rui.sidebar_group_label(
      @html.span(class="mc-cut", "Products of \{project.title}"),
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
  model : Model,
  project : @app.ProjectId,
  report : @app.RunsReport,
  folder : @state.ParkedFolder,
  at : @app.UnixMillis,
  emit : @cmd.Emit[Msg],
) -> Array[@html.Html] {
  let parked = report.parked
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
      @html.li(
        class="mc-parked-item",
        [
          @html.span(class="mc-cut mc-list-title", item.name().to_string()),
          @html.span(class="mc-list-meta", [
            @html.span(@state.parked_reason_text(item.reason)),
            @html.span(@state.age_text(item.last_commit_at, at)),
          ]),
          ..[
            for entry in model.automation.parked_history(project, report, item) => {
              if entry.detail is Definition(_) {
                @html.span(
                  class="mc-list-note",
                  "Some trigger history is restricted.",
                )
              } else if entry.detail is Activity(a) {
                @html.div(class="mc-automation-event", [
                  @html.span(entry.run.to_string() + " · " + a.status),
                  @html.span(entry.rule.text),
                  automation_evidence(model, entry, a, emit),
                  if a.answer is Some(answer) {
                    @html.span(answer.text)
                  } else {
                    @html.nothing
                  },
                  @rui.button(
                    size=Sm,
                    variant=Outline,
                    on_click=emit(Automation(ReviewRequest(entry))),
                    "Inspect rule",
                  ),
                ])
              } else {
                @html.nothing
              }
            }
          ],
        ],
      )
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
