// The `Problems` tab of the bottom drawer, and its control in the status bar
// (design UI-1, UI-3, UI-5 and UI-7 of `add-problems-panel`). The state and
// the order of the list are in `@state`; this file only shows them.

///|
/// The DOM id of the `Problems` control of the status bar.
let problems_trigger_id : String = "mc-problems-trigger"

///|
/// The DOM id of the text filter of the `Problems` tab.
let problems_filter_id : String = "mc-problems-filter"

///|
/// The icon of a severity. Each severity has a different shape, so the
/// severity does not depend on a color (requirement `Severity that does not
/// use color only`).
fn problem_severity_icon(severity : @app.WireFindingSeverity) -> @assets.Icon {
  match severity {
    Error => OctagonX
    Warning => Warning
    Info => Info
  }
}

///|
/// The class of the mark of a severity. The colors are the pairs of the pills
/// of the drawer, which the theme law tests.
fn problem_severity_class(severity : @app.WireFindingSeverity) -> String {
  match severity {
    Error => "mc-problems-sev mc-problems-sev-error"
    Warning => "mc-problems-sev mc-problems-sev-warning"
    Info => "mc-problems-sev mc-problems-sev-info"
  }
}

///|
/// The mark of a severity: its icon in the color of the severity. With
/// `labeled`, the icon has the word of the severity for assistive technology.
/// Without it, a text next to the mark gives the word.
fn problem_severity_mark(
  severity : @app.WireFindingSeverity,
  labeled~ : Bool,
) -> @html.Html {
  let icon = problem_severity_icon(severity)
  let glyph = if labeled {
    @assets.labeled_icon(
      icon,
      @assets.AccessibleLabel(problem_severity_label(severity)),
      size=Sm,
    ) catch {
      // The three words of the severities are valid labels.
      _ => @assets.decorative_icon(icon, size=Sm)
    }
  } else {
    @assets.decorative_icon(icon, size=Sm)
  }
  @html.span(class=problem_severity_class(severity), glyph)
}

///|
/// The `Problems` control of the status bar: the word, and the numbers of
/// errors and of warnings of the open workspace when the UI has its list. It
/// shows the `Problems` tab, or closes the drawer when that tab is in view.
fn problems_status_trigger(model : Model, emit : @cmd.Emit[Msg]) -> @html.Html {
  let shown = model.diagnostics.shows_problems()
  let counts = model.active_problems().map(list => list.counts)
  let action = Action::ToggleProblems(!shown)
  let numbers : Array[@html.Html] = match counts {
    Some(counts) =>
      [
        problem_severity_mark(Error, labeled=false),
        @html.span(class="mc-problems-count", "\{counts.errors}"),
        problem_severity_mark(Warning, labeled=false),
        @html.span(class="mc-problems-count", "\{counts.warnings}"),
      ]
    None => []
  }
  @html.button(
    type_="button",
    id=problems_trigger_id,
    class=if shown {
      "mc-status-trigger mc-diag-trigger active"
    } else {
      "mc-status-trigger mc-diag-trigger"
    },
    title=action.title(),
    attrs=@html.Attrs::build()
      .aria_label(problems_control_label(counts))
      .aria_expanded(shown.to_string())
      .aria_controls("mc-diagnostics-drawer"),
    on_click=emit(ActionChosen(action)),
    [@html.span("Problems"), ..numbers],
  )
}

///|
/// What the row of a problem says about its destination, or `None` for a row
/// that opens nothing.
fn problem_destination_title(destination : ProblemDestination) -> String? {
  match destination {
    ChangeDocument(..) | SpecDocument(..) => Some("Open in Review")
    KnowledgeDocument(..) => Some("Open in the Knowledge Base")
    ProductItem(..) => Some("Open in Products")
    ConfigEditorTarget(..) => Some("Open in the configuration editor")
    RulesView(..) => Some("Open the Rules view")
    WorkspaceFile(_) => Some("Open read-only source")
    WorkflowView => Some("Open the workflow view")
    NoDestination => None
  }
}

///|
/// The keys of an item of the list. A key with `Ctrl`, `Alt` or the command
/// key is not a key of the list, so `Alt+ArrowLeft` stays the shortcut that
/// goes back.
fn problems_item_keys(
  groups : ReadOnlyArray[ProblemGroup],
  item : ProblemsTreeItem,
  emit : @cmd.Emit[Msg],
) -> @html.Attrs {
  @html.Attrs::build().on_keydown(ev => {
    guard !ev.ctrl_key() && !ev.alt_key() && !ev.meta_key() else { @cmd.none }
    match problems_tree_key(groups, item, key=ev.key()) {
      Some(step) => {
        ev.prevent_default()
        emit(step.msg())
      }
      None => @cmd.none
    }
  })
}

///|
/// The header of a group: the subject, and the number of its matching
/// problems.
fn problems_group_header(
  groups : ReadOnlyArray[ProblemGroup],
  index : Int32,
  group : ProblemGroup,
  tab_stop : ProblemsTreeItem?,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let item = ProblemsTreeItem::GroupHeader(group.subject)
  let header_id = ProblemsTreePlace::header_at(index)
    .map(ProblemsTreePlace::id)
    .unwrap_or("mc-problems-group-\{index}")
  @html.div(
    id=header_id,
    class="mc-problems-group",
    attrs=problems_item_keys(groups, item, emit)
      .role("treeitem")
      .aria_level("1")
      .aria_posinset("\{index + 1}")
      .aria_setsize("\{groups.length()}")
      .aria_expanded((!group.collapsed).to_string())
      .aria_label(group.header_label())
      .tabindex(if tab_stop == Some(item) { 0 } else { -1 }),
    on_click=emit(ProblemsGroupCollapseSet(group.subject, !group.collapsed)),
    [
      @assets.decorative_icon(
        if group.collapsed {
          ChevronRight
        } else {
          ChevronDown
        },
        size=Sm,
      ),
      problem_severity_mark(group.severity(), labeled=false),
      @html.span(class="mc-problems-subject", group.label()),
      @html.span(class="mc-problems-group-count", "\{group.rows.length()}"),
    ],
  )
}

///|
/// The row of a problem: the mark of its severity, its message, its source,
/// and its line when it has one. A row with a destination opens it. A row
/// with no destination is text: it is selected, and opens nothing.
fn problems_row(
  model : Model,
  groups : ReadOnlyArray[ProblemGroup],
  documents : DocumentDestinations,
  place : ProblemsTreePlace,
  set_size : Int32,
  position : Int32,
  key : ProblemKey,
  tab_stop : ProblemsTreeItem?,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let item = ProblemsTreeItem::ProblemRow(key)
  let problem = key.problem
  let selected = model.problems.selected == Some(key)
  let destination = problem_destination_title(
    model.problem_destination_among(documents, problem),
  )
  let classes = [
    "mc-problems-row",
    if selected {
      "selected"
    } else {
      ""
    },
    if destination is Some(_) {
      "mc-problems-row-link"
    } else {
      ""
    },
  ]
  let attrs = problems_item_keys(groups, item, emit)
    .role("treeitem")
    .aria_level("2")
    .aria_posinset("\{position + 1}")
    .aria_setsize("\{set_size}")
    .aria_selected(selected.to_string())
    .aria_label(problem_row_label(problem))
    .tabindex(if tab_stop == Some(item) { 0 } else { -1 })
  @html.div(
    id=place.id(),
    class=classes.filter(name => !name.is_empty()).join(" "),
    title?=destination,
    attrs~,
    on_click=emit(ProblemActivated(key)),
    [
      problem_severity_mark(problem.severity, labeled=true),
      @html.span(class="mc-problems-message", problem.message.as_str()),
      match problem.source {
        Rule(rule~) if model.has_perspectives() =>
          match @state.RuleName::of_wire(rule) {
            Some(parsed_rule) => {
              let label = parsed_rule.as_str()
              let tip = "Open rule \{label} in Rules"
              @html.button(
                type_="button",
                class="mc-problems-source mc-problems-source-btn",
                attrs=@html.Attrs::build()
                  .tabindex(-1)
                  .aria_label(tip)
                  .title(tip)
                  .on_click(event => {
                    event.stop_propagation()
                    emit(ProblemRuleOpened(parsed_rule, problem.subject))
                  }),
                label,
              )
            }
            None =>
              @html.span(
                class="mc-problems-source",
                problem_source_label(problem.source),
              )
          }
        _ =>
          @html.span(
            class="mc-problems-source",
            problem_source_label(problem.source),
          )
      },
      match problem.line {
        Some(line) =>
          @html.span(class="mc-problems-line", problem_line_label(line))
        None => @html.nothing
      },
    ],
  )
}

///|
/// The list of the `Problems` tab: an ARIA tree with one tab stop. The items
/// are siblings, and each has its level, so a key of one item does not reach
/// a different item.
fn problems_tree(
  model : Model,
  groups : ReadOnlyArray[ProblemGroup],
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let tab_stop = tree_tab_stop(groups, model.problems.focus)
  let documents = model.document_destinations()
  let items : Array[@html.Html] = []
  for index, group in groups {
    items.push(problems_group_header(groups, index, group, tab_stop, emit))
    if !group.collapsed {
      let rows : Array[@html.Html] = []
      for position, key in group.rows {
        if ProblemsTreePlace::row_at(index, position) is Some(place) {
          rows.push(
            problems_row(
              model,
              groups,
              documents,
              place,
              group.rows.length(),
              position,
              key,
              tab_stop,
              emit,
            ),
          )
        }
      }
      items.push(
        @html.div(
          class="mc-problems-rows",
          attrs=@html.Attrs::build().role("group"),
          rows,
        ),
      )
    }
  }
  @html.div(
    id=problems_tree_id,
    class="mc-problems-tree",
    attrs=@html.Attrs::build()
      .role("tree")
      .aria_label("Problems of the workspace"),
    items,
  )
}

///|
/// A line of text in the place of the list, with a control when the user can
/// do something about it.
fn problems_notice(kind : String, children : Array[@html.Html]) -> @html.Html {
  @html.div(
    class="mc-diag-empty mc-problems-notice",
    attrs=@html.Attrs::build().data_set("problems-state", kind),
    children,
  )
}

///|
/// The toggles of the severities, each with the number of problems of its
/// severity in the workspace. The numbers do not follow the filters.
fn problems_severity_toggles(
  model : Model,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let counts = model.active_problems().map(list => list.counts)
  let toggles = problem_severities()
    .iter()
    .map(severity => {
      let on = model.problems.severities.shows(severity)
      @html.button(
        type_="button",
        class=if on {
          "mc-diag-filter-btn mc-problems-toggle active"
        } else {
          "mc-diag-filter-btn mc-problems-toggle"
        },
        attrs=@html.Attrs::build().aria_pressed(on.to_string()),
        on_click=emit(ProblemsSeverityToggled(severity)),
        [
          problem_severity_mark(severity, labeled=false),
          @html.span(problem_severity_plural(severity)),
          match counts {
            Some(counts) =>
              @html.span(
                class="mc-problems-count",
                "\{counts.of_severity(severity)}",
              )
            None => @html.nothing
          },
        ],
      )
    })
    .to_array()
  @html.div(
    class="mc-diag-filters",
    attrs=@html.Attrs::build().role("group").aria_label("Problem severities"),
    toggles,
  )
}

///|
/// The body of the `Problems` tab: the filters, the notes about the list, and
/// the list or the text for a tab with no row (design UI-7).
fn problems_panel(model : Model, emit : @cmd.Emit[Msg]) -> @html.Html {
  let body = model.problems_tab_body()
  let has_groups = body is Groups(_)
  let content : @html.Html = match body {
    NoWorkspace =>
      problems_notice("no-workspace", [
        @html.span("Open a workspace to see its problems."),
      ])
    FirstLoad =>
      problems_notice("loading", [
        @rui.spinner(label="Checking the workspace", style=[
          "width:0.85rem;height:0.85rem;flex-shrink:0",
        ]),
        @html.span("Checking the workspace…"),
      ])
    NoList(reason) =>
      problems_notice("failed", [
        problem_severity_mark(Error, labeled=false),
        @html.span(class="mc-problems-reason", reason),
        @rui.button(
          id="mc-problems-retry",
          variant=Outline,
          size=Sm,
          attrs=enabled_attrs(Action::RefreshProblems.enabled(model)),
          on_click=emit(ActionChosen(RefreshProblems)),
          "Retry",
        ),
      ])
    Clean =>
      problems_notice("clean", [
        @assets.decorative_icon(Check, size=Md),
        @html.span("No problems in this workspace."),
      ])
    AllFiltered =>
      problems_notice("filtered", [
        @html.span("No problems match the filters."),
        @rui.button(
          id="mc-problems-clear-filters",
          variant=Outline,
          size=Sm,
          on_click=emit(ProblemsFiltersCleared),
          "Clear filters",
        ),
      ])
    Groups(groups) => problems_tree(model, groups, emit)
  }
  // The notes are about the list in view: it is not current, or the reply
  // does not have each problem of the workspace.
  let not_current = model.problems_not_current()
  let omitted = model.active_problems().bind(problems_omitted_text)
  let notes = if not_current is None && omitted is None {
    @html.nothing
  } else {
    @html.div(
      class="mc-problems-notes",
      attrs=@html.Attrs::build().role("status"),
      [
        match not_current {
          Some(reason) =>
            @html.span(class="mc-problems-note mc-problems-not-current", [
              @html.strong("Not current"),
              @html.span(reason),
            ])
          None => @html.nothing
        },
        match omitted {
          Some(text) => @html.span(class="mc-problems-note", text)
          None => @html.nothing
        },
      ],
    )
  }
  @html.div(
    id=@state.DiagnosticsTab::Problems.panel_id(),
    style=["display:flex;flex-direction:column;flex:1;min-height:0"],
    attrs=@html.Attrs::build()
      .role("tabpanel")
      .aria_labelledby(@state.DiagnosticsTab::Problems.tab_id()),
    [
      @html.div(class="mc-diag-toolbar", [
        problems_severity_toggles(model, emit),
        @html.input(
          id=problems_filter_id,
          class="mc-diag-search",
          input_type=Search,
          value=model.problems.query,
          placeholder="Filter by message, source, or path…",
          attrs=@html.Attrs::build()
            .aria_label("Filter problems")
            .spellcheck(false),
          on_input=@cmd.Emit(text => emit(ProblemsQueryChanged(text))),
        ),
        @rui.button(
          id="mc-problems-collapse-all",
          variant=Ghost,
          size=Sm,
          title="Collapse each group",
          attrs=enabled_attrs(has_groups),
          on_click=if has_groups {
            emit(ProblemsAllCollapsed)
          } else {
            @cmd.none
          },
          "Collapse all",
        ),
      ]),
      notes,
      content,
    ],
  )
}
