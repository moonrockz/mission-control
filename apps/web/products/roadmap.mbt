// The planning views of Delivery (`add-planning-concepts`, design UI-1 and UI-2):
// the milestones in order, the detail of one milestone, its links and its result.

///|
/// The icon, the word and the style of each status. The word and the icon say it
/// also without the color.
fn status_parts(
  status : @app.MilestoneStatus,
) -> (@assets.Icon, String, String) {
  match status {
    Reached => (Check, "reached", "mc-pill-good")
    Overdue => (Clock, "overdue", "mc-pill-warn")
    Open => (Circle, "open", "mc-pill-muted")
    Unknown => (CircleHelp, "unknown", "mc-pill-muted")
  }
}

///|
fn button_when(
  enabled : Bool,
  on_click : @cmd.Cmd,
  children : @html.Html,
  id? : String,
  variant~ : @rui.ButtonVariant = Outline,
) -> @html.Html {
  @rui.button(
    id?,
    variant~,
    size=Sm,
    attrs=@ui.enabled_attrs(enabled),
    on_click=if enabled { on_click } else { @cmd.none },
    children,
  )
}

///|
fn icon_text(icon : @assets.Icon, text : String) -> @html.Html {
  @html.fragment([@assets.decorative_icon(icon, size=Sm), @html.span(text)])
}

///|
fn muted(text : String) -> @html.Html {
  @html.span(class="mc-rm-muted", text)
}

///|
priv enum NoteTone {
  Plain
  Warn
  Good
}

///|
fn note(
  icon : @assets.Icon,
  tone : NoteTone,
  body : Array[@html.Html],
  action~ : @html.Html = @html.nothing,
  is_status~ : Bool = false,
) -> @html.Html {
  let class = match tone {
    Plain => "mc-rm-note"
    Warn => "mc-rm-note mc-rm-note-warn"
    Good => "mc-rm-note mc-rm-note-good"
  }
  let attrs = @html.Attrs::build()
  if is_status {
    attrs.role("status") |> ignore
  }
  @html.div(class~, attrs~, [
    @assets.decorative_icon(icon, size=Sm),
    @html.div(class="mc-rm-note-body", body),
    action,
  ])
}

///|
/// Shows a text that names a command or a setting between backticks.
fn with_code(text : String) -> @html.Html {
  let parts = text.split("`").map(part => part.to_owned()).collect()
  guard parts.length() % 2 == 1 else { return @html.text(text) }
  @html.fragment(
    parts.mapi((index, part) => {
      if index % 2 == 1 {
        @html.code(part)
      } else {
        @html.text(part)
      }
    }),
  )
}

///|
fn problem_note(problem : String?) -> @html.Html {
  match problem {
    Some(text) =>
      @html.p(
        class="mc-rm-problem",
        attrs=@html.Attrs::build().role("alert"),
        text,
      )
    None => @html.nothing
  }
}

///|
fn refresh_button(emit : @cmd.Emit[@state.Msg]) -> @html.Html {
  @rui.button(
    id="mc-roadmap-refresh",
    variant=Outline,
    size=Sm,
    on_click=emit(Roadmap(RefreshRequested)),
    "Refresh",
  )
}

///|
fn document_button(
  document : @app.PlanningDocument,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  @rui.button(
    id="mc-rm-document",
    variant=Outline,
    size=Sm,
    on_click=emit(
      ProductsOpenLinkedDocument(
        Some(document.bundle_label),
        document.document_path,
      ),
    ),
    icon_text(FileText, "Open document"),
  )
}

///|
/// A link to a document of the plan, or the path when there is no document.
fn plan_link(
  link : @app.PlanningLink,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  match link.target {
    Some(target) =>
      @html.fragment([
        @html.button(
          type_="button",
          class="mc-rm-link",
          on_click=emit(
            ProductsOpenLinkedDocument(
              Some(target.bundle_label),
              target.document_path,
            ),
          ),
          target.title,
        ),
        if target.archived {
          muted(" (archived)")
        } else {
          @html.nothing
        },
      ])
    None => muted("No document at \{link.path}")
  }
}

///|
/// The pull requests in words: `4 pull requests, all merged`.
fn pull_request_text(counts : @app.PlanningWorkCounts) -> String {
  let merged = if counts.merged_pull_requests == counts.pull_requests {
    "all"
  } else {
    counts.merged_pull_requests.to_string()
  }
  "\{@ui.count_text(counts.pull_requests, "pull request", "pull requests")}, \{merged} merged"
}

///|
fn work_cell(work : @app.PlanningWork, none : @html.Html) -> @html.Html {
  match work {
    Unknown(_) => muted("Unknown")
    Counted(counts) if counts.is_empty() =>
      @html.fragment([muted("No work linked"), none])
    Counted(counts) => {
      let first : Array[String] = []
      if !counts.efforts.is_empty() {
        first.push(@ui.count_text(counts.efforts.length(), "effort", "efforts"))
      }
      if counts.work_items > 0 {
        first.push(@ui.count_text(counts.work_items, "work item", "work items"))
      }
      @html.fragment([
        if first.is_empty() {
          @html.nothing
        } else {
          @html.span(first.join(" · "))
        },
        if counts.pull_requests > 0 {
          @html.span(pull_request_text(counts))
        } else {
          @html.nothing
        },
      ])
    }
  }
}

///|
/// Native disclosures keep the roadmap in place while the person checks work.
fn milestone_row(
  model : @state.Model,
  report : @app.PlanningReport,
  milestone : @app.PlanningMilestone,
  roadmap : @app.PlanningRoadmap?,
  place : (Int32, @app.PlanningEntry)?,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let (icon, key, _) = status_parts(milestone.status)
  let name = milestone.document.name
  let road = roadmap.map(item => item.document.name)
  let returning = model.roadmap.selected_workspace == Some(report.workspace) &&
    model.roadmap.roadmap == road &&
    model.roadmap.milestone == Some(name)
  let id = @state.delivery_milestone_row_id(
    report.workspace,
    road.unwrap_or(""),
    name,
  )
  let label = match milestone.work {
    Counted(counts) if counts.work_items > 0 =>
      "View " +
      (if counts.work_items > 2 { "all " } else { "" }) +
      @ui.count_text(counts.work_items, "work item", "work items")
    _ => "View milestone"
  }
  @html.li(
    class="mc-rm-row mc-plan-step",
    attrs=@html.Attrs::build().data_set("status", key),
    @html.details(open=returning, [
      @html.summary(id~, [
        match place {
          None => @html.nothing
          Some((number, _)) =>
            @html.span(
              class="mc-rm-dot",
              attrs=@html.Attrs::build()
                .aria_hidden("true")
                .data_set("status", key),
              if milestone.status is Reached {
                @assets.decorative_icon(icon, size=Sm)
              } else {
                @html.text(number.to_string())
              },
            )
        },
        @html.span([
          match (roadmap, place) {
            (Some(open), Some((number, _))) =>
              @html.span(
                class="mc-sr-only",
                "\{number} of \{open.entries.length()}: ",
              )
            _ => @html.nothing
          },
          @html.strong(milestone.document.title),
          if milestone.roadmaps.length() > 1 {
            @html.span(class="mc-plan-shared", [
              @assets.decorative_icon(Link, size=Sm),
              @html.span(class="mc-sr-only", "On multiple roadmaps"),
            ])
          } else {
            @html.nothing
          },
          @html.span(class="mc-plan-meta", [
            match place {
              Some((_, { confidence: Some(text), .. })) =>
                @html.span("\{text} confidence")
              _ => @html.nothing
            },
            work_summary(milestone),
            declared_type_tag(milestone.document.declared_type),
          ]),
        ]),
        @html.span(class="mc-plan-target", [
          @html.span(
            class=if milestone.status is Open {
              "mc-sr-only"
            } else {
              "mc-plan-status"
            },
            @state.milestone_status_text(milestone.status),
          ),
          match milestone.target {
            Some(target) => @html.span(@state.plan_date_text(target))
            None => @html.span("No target")
          },
        ]),
        @html.span(
          class="mc-plan-chevron",
          @assets.decorative_icon(ChevronRight, size=Sm),
        ),
      ]),
      @html.div(class="mc-plan-preview", [
        work_preview(milestone),
        @html.button(
          type_="button",
          class="mc-rm-link",
          on_click=emit(
            Roadmap(ShowMilestone(report.workspace, name, roadmap=road)),
          ),
          label,
        ),
      ]),
    ]),
  )
}

///|
/// An entry of a roadmap that names no active milestone.
fn missing_row(number : Int32, link : @app.PlanningLink) -> @html.Html {
  let text = match link.target {
    Some(target) if target.archived => "Archived"
    Some(_) => "Not a milestone"
    None => "No document at \{link.path}"
  }
  @html.li(class="mc-rm-row mc-rm-cols", [
    @html.span(
      class="mc-rm-node",
      attrs=@html.Attrs::build().aria_hidden("true"),
      @html.span(class="mc-rm-dot", number.to_string()),
    ),
    @html.div([
      @html.strong(link.label()),
      @html.div(class="mc-rm-line", [
        @assets.decorative_icon(Warning, size=Xs),
        @html.span(text),
      ]),
    ]),
  ])
}

///|
fn scope_text(scope : @app.WireReportScope) -> String {
  match scope {
    Private => "Private records"
    Published => "Shared records"
  }
}

///|
fn scope_bar(
  model : @state.Model,
  report : @app.PlanningReport?,
  is_reading : Bool,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let options = ([Private, Published] : ReadOnlyArray[@app.WireReportScope]).map(scope => {
      let active = model.roadmap.scope == scope
      @html.button(
        type_="button",
        id="mc-rm-scope-\{scope.label()}",
        class=if active {
          "mc-prod-mode-tab mc-prod-mode-tab-active"
        } else {
          "mc-prod-mode-tab"
        },
        attrs=@html.Attrs::build().aria_pressed(active.to_string()),
        on_click=emit(Roadmap(ScopeChosen(scope))),
        scope_text(scope),
      )
    },
  )
  @html.div(class="mc-rm-scope", [
    @html.span(id="mc-rm-scope-label", "Work and results from"),
    @html.div(
      class="mc-prod-mode-tabs",
      attrs=@html.Attrs::build()
        .role("group")
        .attribute("aria-labelledby", "mc-rm-scope-label"),
      options.iter().collect(),
    ),
    @html.span(
      attrs=@html.Attrs::build().role("status"),
      if is_reading {
        "Reading the records…"
      } else if report is Some(plan) {
        "as of \{@state.plan_date_text(plan.today)} (UTC)"
      } else {
        ""
      },
    ),
  ])
}

///|
/// What the person has to know about the records, above the plan.
fn ledger_notes(
  model : @state.Model,
  report : @app.PlanningReport,
  emit : @cmd.Emit[@state.Msg],
  multiple~ : Bool = false,
) -> Array[@html.Html] {
  let notes : Array[@html.Html] = ledger_repair_status_notes(
    model, report, emit,
  )
  let scope = match report.scope {
    Private => "private"
    Published => "shared"
  }
  match report.ledger {
    Unread(fault~, reason~) => {
      let body : Array[@html.Html] = match fault {
        NewerVersion if report.scope is Private =>
          [
            @html.p([
              @html.strong(
                "Update Mission Control to see the work and the results. ",
              ),
              with_code(reason),
              @html.text(" No record is damaged."),
            ]),
            @html.p("The plan below comes from the documents and is complete."),
            @html.details(class="mc-rm-more", [
              @html.summary("The update did not help"),
              @html.p([
                @html.text("If you know that a record is damaged, "),
                @html.code(
                  "mission-control ledger repair preview --choice <file:line>=force-set-aside",
                ),
                @html.text(
                  " (or force-restore when a shared copy exists) treats it like a damaged record.",
                ),
              ]),
            ]),
          ]
        Damaged =>
          [
            @html.p([
              @html.strong("The work and the results are unknown. "),
              with_code(reason),
            ]),
            @html.p(
              "Nobody can add links or results to them until they are repaired. The plan below comes from the documents and is complete.",
            ),
          ]
        NewerVersion | NotAvailable =>
          [
            @html.p([
              @html.strong("The work and the results are unknown. "),
              with_code(reason),
            ]),
            @html.p("The plan below comes from the documents and is complete."),
          ]
      }
      let action : @html.Html = if report.scope is Published {
        @rui.button(
          variant=Outline,
          size=Sm,
          on_click=emit(Roadmap(ScopeChosen(Private))),
          "Show private records",
        )
      } else if fault is Damaged {
        button_when(
          model.connection is Connected,
          emit(LedgerRepair(OpenFromRoadmap(report.workspace.project))),
          @html.text("Repair records"),
          id=@state.ledger_repair_open_btn_id_for(
            report.workspace.project,
            multiple~,
          ),
        )
      } else {
        @html.nothing
      }
      notes.push(
        note(
          if fault is NewerVersion && report.scope is Private {
            Info
          } else {
            Warning
          },
          Warn,
          body,
          action~,
          is_status=true,
        ),
      )
    }
    Read(
      missing~,
      shared_has_records~,
      set_aside_records~,
      set_aside_discoveries~,
    ) => {
      if report.scope is Private && shared_has_records {
        notes.push(
          note(
            Info,
            Plain,
            [
              @html.p(
                "This project has no private records on this machine. The shared records have some.",
              ),
            ],
            action=@rui.button(
              variant=Outline,
              size=Sm,
              on_click=emit(Roadmap(ScopeChosen(Published))),
              "Show shared records",
            ),
            is_status=true,
          ),
        )
      }
      if set_aside_records > 0 || set_aside_discoveries > 0 {
        let parts : Array[String] = []
        if set_aside_records > 0 {
          let word = if set_aside_records == 1 { "record" } else { "records" }
          parts.push("\{set_aside_records} \{word}")
        }
        if set_aside_discoveries > 0 {
          let word = if set_aside_discoveries == 1 {
            "discovery"
          } else {
            "discoveries"
          }
          parts.push("\{set_aside_discoveries} \{word}")
        }
        notes.push(
          note(
            Info,
            Plain,
            [
              @html.p(
                "Some damaged \{scope} items were set aside: \{parts.join(", ")}.",
              ),
            ],
            is_status=true,
          ),
        )
      }
      if !missing.is_empty() {
        notes.push(
          note(Info, Plain, [
            @html.p("Some of the \{scope} records are missing:"),
            @html.ul(missing.map(text => @html.li(text)).iter().collect()),
          ]),
        )
      }
    }
  }
  if !report.problems.is_empty() {
    notes.push(
      note(Warning, Warn, [
        @html.p("Some documents of the plan cannot be read:"),
        @html.ul(report.problems.map(text => @html.li(text)).iter().collect()),
      ]),
    )
  }
  notes
}

///|
fn workstream_row(
  workspace : @app.WorkspaceRef,
  stream : @app.PlanningWorkstream,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let declared = declared_type_tag(stream.declared_type())
  @html.li(class="mc-rm-row mc-rm-cols", [
    @html.span(""),
    match stream.document {
      Some(document) =>
        @html.div([
          @html.button(
            type_="button",
            class="mc-rm-name",
            attrs=@html.Attrs::build().aria_label(
              "\{stream.title}, open document",
            ),
            on_click=emit(Roadmap(ShowDocument(workspace, document))),
            stream.title,
          ),
          @html.div(class="mc-rm-line", [
            declared,
            match document.owner {
              Some(owner) => @html.span(owner)
              None => @html.nothing
            },
          ]),
        ])
      None =>
        @html.div([
          @html.strong(class="mc-rm-plain-name", stream.title),
          @html.div(class="mc-rm-line", [declared, @html.span("No document")]),
        ])
    },
    @html.span(""),
    @html.span(""),
    @html.div(class="mc-rm-work", [
      @html.span(class="mc-rm-key", "Work: "),
      work_cell(stream.work, @html.nothing),
    ]),
  ])
}

///|
fn project_title(model : @state.Model, report : @app.PlanningReport) -> String {
  model.projects
  .unwrap_or([])
  .iter()
  .find_first(p => p.id == report.workspace.project)
  .map(p => p.title.to_string())
  .unwrap_or(report.workspace.project.to_string())
}

///|
fn roadmap_group(
  model : @state.Model,
  report : @app.PlanningReport,
  road : @app.PlanningRoadmap,
  first : Bool,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let selected = model.roadmap.selected_workspace == Some(report.workspace) &&
    model.roadmap.roadmap == Some(road.document.name)
  let rows : Array[@html.Html] = []
  for index, entry in road.entries {
    rows.push(
      match report.milestone_of(entry.milestone) {
        Some(milestone) =>
          milestone_row(
            model,
            report,
            milestone,
            Some(road),
            Some((index + 1, entry)),
            emit,
          )
        None => missing_row(index + 1, entry.milestone)
      },
    )
  }
  @html.details(class="mc-plan-group", open=first || selected, [
    @html.summary([
      @html.span(
        class="mc-plan-chevron",
        @assets.decorative_icon(ChevronRight, size=Sm),
      ),
      @html.strong(road.document.title),
      muted(@ui.count_text(rows.length(), "milestone", "milestones")),
    ]),
    if rows.is_empty() {
      @html.p(
        class="mc-rm-empty",
        "Add milestones to the list in the roadmap document.",
      )
    } else {
      @html.ol(
        class="mc-rm-list mc-rm-track",
        attrs=@html.Attrs::build().aria_label("Milestones in order"),
        rows,
      )
    },
    @html.div(class="mc-plan-meta mc-plan-document", [
      match road.document.owner {
        Some(owner) => muted(owner)
        None => @html.nothing
      },
      declared_type_tag(road.document.declared_type),
      @html.button(
        type_="button",
        class="mc-rm-link",
        on_click=emit(Roadmap(ShowDocument(report.workspace, road.document))),
        "Open roadmap document",
      ),
    ]),
  ])
}

///|
fn roadmap_page(
  model : @state.Model,
  reports : ReadOnlyArray[@app.PlanningReport],
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let body : Array[@html.Html] = []
  let mut first = true
  for report in reports {
    let others = report.milestones.filter(item => item.roadmaps.is_empty())
    if reports.length() > 1 &&
      (
        !report.roadmaps.is_empty() ||
        !others.is_empty() ||
        !report.workstreams.is_empty() ||
        !report.problems.is_empty() ||
        report.ledger is Unread(..)
      ) {
      body.push(@html.h2(class="mc-rm-h2", project_title(model, report)))
    }
    body.append(
      ledger_notes(model, report, emit, multiple=reports.length() > 1),
    )
    let read = model.roadmap.reads
      .iter()
      .find_first(r => {
        r.workspace == report.workspace.workspace && r.scope == report.scope
      })
    match read {
      Some({ refreshing: true, .. }) =>
        body.push(
          @html.p(
            attrs=@html.Attrs::build().role("status"),
            project_title(model, report) + " — Refreshing mapped work…",
          ),
        )
      Some({ problem: Some(reason), .. }) =>
        body.push(
          @html.p(
            class="mc-rm-incomplete",
            attrs=@html.Attrs::build().role("status"),
            project_title(model, report) +
            " — " +
            reason +
            " Refresh to try again.",
          ),
        )
      _ => ()
    }
    for road in report.roadmaps {
      body.push(roadmap_group(model, report, road, first, emit))
      first = false
    }
    if !others.is_empty() {
      body.push(
        @html.details(
          class="mc-plan-group",
          open=report.roadmaps.is_empty() ||
            (
              model.roadmap.selected_workspace == Some(report.workspace) &&
              model.roadmap.roadmap is None &&
              model.roadmap.milestone is Some(_)
            ),
          [
            @html.summary([
              @html.span(
                class="mc-plan-chevron",
                @assets.decorative_icon(ChevronRight, size=Sm),
              ),
              @html.strong("On no roadmap"),
              muted(@ui.count_text(others.length(), "milestone", "milestones")),
            ]),
            @html.ul(
              class="mc-rm-list",
              others
              .map(item => milestone_row(model, report, item, None, None, emit))
              .iter()
              .collect(),
            ),
          ],
        ),
      )
    }
    if !report.workstreams.is_empty() {
      body.push(
        @html.details(class="mc-rm-more", [
          @html.summary("Workstreams"),
          @html.ul(
            class="mc-rm-list",
            report.workstreams
            .map(stream => workstream_row(report.workspace, stream, emit))
            .iter()
            .collect(),
          ),
        ]),
      )
    }
  }
  @html.fragment(body)
}

///|
/// Why nobody can link work to this milestone or record its result now, or
/// `None` when a person can.
fn write_block(
  model : @state.Model,
  report : @app.PlanningReport,
  milestone : @app.PlanningMilestone,
) -> String? {
  if report.ledger is Unread(reason~, ..) {
    Some(reason)
  } else if milestone.id is None {
    Some(
      "This milestone has no id. Add one to its document, so that work and a result can point to it.",
    )
  } else if model.milestone_ref(milestone) is None {
    Some(
      "The id of this milestone is not valid. Use lowercase letters, digits and hyphens.",
    )
  } else if milestone.work is Unknown(reason) {
    // Two documents have this id, so no record can say which one it means.
    Some(reason)
  } else {
    None
  }
}

///|
fn result_choice(
  draft : @state.ResultDraft,
  status : @app.WireGoalOutcomeStatus,
  label : String,
  hint : String,
  enabled : Bool,
  emit : @cmd.Emit[@state.Msg],
  id? : String,
) -> @html.Html {
  @html.label(class="mc-rm-choice", [
    @html.input(
      id?,
      input_type=Radio,
      name="mc-rm-result",
      value=status.label(),
      checked=draft.status == status,
      attrs=@ui.enabled_attrs(enabled),
      on_change=@cmd.Emit(_ => emit(Roadmap(ResultStatusChosen(status)))),
    ),
    @html.span(label),
    if hint.is_empty() {
      @html.nothing
    } else {
      muted(hint)
    },
  ])
}

///|
fn result_form(
  model : @state.Model,
  draft : @state.ResultDraft,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let enabled = model.connection is Connected && !model.roadmap.is_saving()
  @html.div(class="mc-rm-form", [
    @html.div(
      class="mc-rm-choices",
      attrs=@html.Attrs::build().role("radiogroup").aria_label("Result"),
      [
        result_choice(
          draft,
          Achieved,
          "Achieved",
          "marks the milestone as reached",
          enabled,
          emit,
          id=@state.roadmap_result_first_id,
        ),
        result_choice(
          draft,
          PartiallyAchieved,
          "Partially achieved",
          "",
          enabled,
          emit,
        ),
        result_choice(draft, NotAchieved, "Not achieved", "", enabled, emit),
      ],
    ),
    @html.label(class="mc-rm-field", for_="mc-rm-result-summary", [
      @html.span("How you checked the conditions"),
      @html.textarea(
        id="mc-rm-result-summary",
        class="mc-rm-input",
        rows=3,
        value=draft.summary,
        attrs=@ui.enabled_attrs(enabled).attribute("maxlength", "1024"),
        on_input=text => emit(Roadmap(ResultSummaryTyped(text))),
        @html.nothing,
      ),
    ]),
    problem_note(draft.problem),
    @html.div(class="mc-rm-buttons", [
      button_when(
        enabled,
        emit(Roadmap(ResultSaved)),
        @html.text(
          if model.roadmap.is_saving() {
            "Recording…"
          } else {
            "Record result"
          },
        ),
        id=@state.roadmap_result_save_id,
        variant=Default,
      ),
      button_when(
        !model.roadmap.is_saving(),
        emit(Roadmap(FormClosed)),
        @html.text("Cancel"),
      ),
    ]),
    @html.p(
      class="mc-rm-muted",
      "Recorded with your name in the private records. Your team sees the result after you publish it.",
    ),
  ])
}

///|
/// The result of the milestone, or the control to record one.
fn result_note(
  model : @state.Model,
  report : @app.PlanningReport,
  milestone : @app.PlanningMilestone,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let (icon, _, _) = status_parts(milestone.status)
  let form = match model.milestone_form(milestone) {
    Some(Result(draft)) => Some(draft)
    _ => None
  }
  let blocked = write_block(model, report, milestone) is Some(_)
  let action = if form is Some(_) || blocked {
    @html.nothing
  } else {
    button_when(
      model.connection is Connected && !model.roadmap.is_saving(),
      emit(Roadmap(ResultOpened)),
      @html.text(
        if milestone.outcome is Some(_) {
          "Record a new result"
        } else {
          "Record a result"
        },
      ),
      id=@state.roadmap_result_button_id,
    )
  }
  let recorded = match milestone.outcome {
    None => @html.nothing
    Some(outcome) => {
      let label = match outcome.status {
        Achieved => ""
        PartiallyAchieved => "Partially achieved. "
        NotAchieved => "Not achieved. "
        Unknown => "Unknown result. "
      }
      @html.fragment([
        if milestone.status is Reached {
          @html.nothing
        } else {
          @html.p([@html.strong(label), @html.text(outcome.summary)])
        },
        @html.p(
          class="mc-rm-muted",
          "Recorded by \{@state.producer_text(outcome.producer)} on \{@state.utc_day_text(outcome.recorded_at)}",
        ),
      ])
    }
  }
  let (tone, first) : (NoteTone, @html.Html) = match milestone.status {
    Reached =>
      (
        Good,
        @html.p([
          @html.strong("Reached. "),
          @html.text(
            milestone.outcome.map(outcome => outcome.summary).unwrap_or(""),
          ),
        ]),
      )
    Overdue =>
      (
        Warn,
        @html.p([
          @html.strong("Overdue. "),
          @html.text(
            "The target was \{@state.plan_date_text(milestone.target.unwrap_or(""))}" +
            (if milestone.outcome is None {
              ", and nobody has recorded a result."
            } else {
              "."
            }),
          ),
        ]),
      )
    Open =>
      (
        Plain,
        @html.p([
          @html.strong("Open. "),
          @html.text(
            if milestone.outcome is None {
              "Nobody has recorded a result."
            } else {
              ""
            },
          ),
        ]),
      )
    Unknown =>
      (
        Warn,
        @html.p([
          @html.strong("The result is unknown. "),
          with_code(
            match report.ledger {
              Unread(reason~, ..) => reason
              Read(..) =>
                if milestone.work is Unknown(reason) {
                  reason
                } else {
                  ""
                }
            },
          ),
        ]),
      )
  }
  note(
    icon,
    tone,
    [
      first,
      recorded,
      match form {
        Some(draft) => result_form(model, draft, emit)
        None => @html.nothing
      },
    ],
    action~,
  )
}

///|
/// The kind of a work item for a person.
fn candidate_kind(item : @app.LinkCandidate) -> String {
  match item.source {
    Some(source) => source
    None =>
      match item.entity {
        Effort(effort_kind~, ..) => effort_kind.label()
        PullRequest(..) => "Pull request"
        _ => "Work item"
      }
  }
}

///|
fn candidate_matches(item : @app.LinkCandidate, query : String) -> Bool {
  query.is_empty() ||
  item.label().to_lower().contains(query) ||
  item.entity.display().to_lower().contains(query) ||
  candidate_kind(item).to_lower().contains(query)
}

///|
fn candidate_row(
  model : @state.Model,
  draft : @state.LinkDraft,
  item : @app.LinkCandidate,
  enabled : Bool,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let notes : Array[String] = []
  if item.is_linked() {
    notes.push(
      if draft.is_selected(item) {
        "Linked now"
      } else {
        "Its link will be removed"
      },
    )
  }
  if !item.other_milestones.is_empty() {
    let names = item.other_milestones.map(id => {
      match model.milestone_with_id(id) {
        Some(milestone) => milestone.document.title
        None => id.to_string()
      }
    })
    notes.push("Contributes to \{names.iter().collect().join(", ")}")
  }
  @html.li([
    @html.label([
      @html.input(
        input_type=Checkbox,
        checked=draft.is_selected(item),
        attrs=@ui.enabled_attrs(enabled),
        on_change=@cmd.Emit(_ => emit(Roadmap(WorkToggled(item)))),
      ),
      @html.span(item.label()),
      muted(candidate_kind(item)),
      if notes.is_empty() {
        @html.nothing
      } else {
        @html.small(notes.join(" · "))
      },
    ]),
  ])
}

///|
/// The text of the control that saves: what it does and to how many items.
fn save_links_text(draft : @state.LinkDraft) -> String {
  match draft.counts() {
    (0, 0) => "Link work"
    (added, 0) => "Link \{@ui.count_text(added, "item", "items")}"
    (0, removed) => "Remove \{@ui.count_text(removed, "link", "links")}"
    (added, removed) =>
      "Link \{added} and remove \{@ui.count_text(removed, "link", "links")}"
  }
}

///|
/// The panel for links: select the work, say why, and save in one step.
fn links_form(
  model : @state.Model,
  draft : @state.LinkDraft,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let enabled = model.connection is Connected && !model.roadmap.is_saving()
  let cancel = button_when(
    !model.roadmap.is_saving(),
    emit(Roadmap(FormClosed)),
    @html.text("Cancel"),
  )
  let work = match draft.work {
    Loading =>
      return @html.fragment([
        @html.p(
          attrs=@html.Attrs::build().role("status"),
          "Reading the work of this project…",
        ),
        @html.div(class="mc-rm-buttons", [cancel]),
      ])
    Unavailable(reason) =>
      return @html.fragment([
        problem_note(Some(reason)),
        @html.div(class="mc-rm-buttons", [cancel]),
      ])
    Ready(work) => work
  }
  let query = draft.query.trim().to_owned().to_lower()
  let efforts : Array[@html.Html] = []
  let items : Array[@html.Html] = []
  for item in work.candidates {
    guard candidate_matches(item, query) else { continue }
    let row = candidate_row(model, draft, item, enabled, emit)
    if item.entity is Effort(..) {
      efforts.push(row)
    } else {
      items.push(row)
    }
  }
  let group = (title : String, rows : Array[@html.Html]) => {
    if rows.is_empty() {
      @html.nothing
    } else {
      @html.fragment([
        @html.p(class="mc-rm-group", title),
        @html.ul(
          class="mc-rm-pick",
          attrs=@html.Attrs::build().aria_label(title),
          rows,
        ),
      ])
    }
  }
  let (added, removed) = draft.counts()
  let can_save = enabled && added + removed > 0
  @html.fragment([
    @html.p(
      "Select each item that moves this milestone. Clear an item to remove its link.",
    ),
    @html.div(class="mc-prod-search-wrap mc-rm-search", [
      @html.span(
        class="mc-prod-search-icon",
        @assets.decorative_icon(Search, size=Sm),
      ),
      @html.input(
        id=@state.roadmap_work_search_id,
        class="mc-prod-search-input",
        input_type=Search,
        value=draft.query,
        placeholder="Search efforts, work items and pull requests…",
        attrs=@html.Attrs::build().aria_label("Search work"),
        on_input=text => emit(Roadmap(WorkSearchTyped(text))),
      ),
    ]),
    group("Efforts", efforts),
    group("Work items and pull requests", items),
    if efforts.is_empty() && items.is_empty() {
      @html.p(
        class="mc-rm-muted mc-rm-space",
        if work.candidates.is_empty() {
          "This project knows no work yet. Create a campaign, or track an issue."
        } else {
          "No work has this text."
        },
      )
    } else {
      @html.nothing
    },
    if work.missing.is_empty() {
      @html.nothing
    } else {
      @html.details(class="mc-rm-more", [
        @html.summary(
          "\{@ui.count_text(work.missing.length(), "source", "sources")} could not be read",
        ),
        @html.ul(work.missing.map(text => @html.li(text)).iter().collect()),
      ])
    },
    match draft.campaign {
      None =>
        @html.div(class="mc-rm-buttons", [
          button_when(
            enabled,
            emit(Roadmap(CampaignOpened(true))),
            @html.text("New campaign…"),
          ),
        ])
      Some(title) =>
        @html.label(class="mc-rm-field", for_=@state.roadmap_campaign_id, [
          @html.span("New campaign"),
          @html.span(class="mc-rm-inline", [
            @html.input(
              id=@state.roadmap_campaign_id,
              class="mc-rm-input",
              value=title,
              maxlength=160,
              attrs=@ui.enabled_attrs(enabled),
              on_input=text => emit(Roadmap(CampaignTyped(text))),
            ),
            button_when(
              enabled,
              emit(Roadmap(CampaignOpened(false))),
              @html.text("Remove"),
            ),
          ]),
        ])
    },
    @html.label(class="mc-rm-field", for_="mc-rm-why", [
      @html.span("Why"),
      @html.input(
        id="mc-rm-why",
        class="mc-rm-input",
        value=draft.why,
        maxlength=1024,
        attrs=@ui.enabled_attrs(enabled),
        on_input=text => emit(Roadmap(WhyTyped(text))),
      ),
    ]),
    problem_note(draft.problem),
    @html.div(class="mc-rm-buttons", [
      button_when(
        can_save,
        emit(Roadmap(LinksSaved)),
        @html.text(
          if model.roadmap.is_saving() {
            "Saving…"
          } else {
            save_links_text(draft)
          },
        ),
        id=@state.roadmap_links_save_id,
        variant=Default,
      ),
      cancel,
      agent_button(enabled, emit),
    ]),
    @html.p(
      class="mc-rm-muted mc-rm-space",
      "Recorded as \{@state.producer_text(work.recorded_as)} in the private records. Your team sees the links after you publish them.",
    ),
    @html.details(class="mc-rm-more", [
      @html.summary("An issue is not in the list"),
      @html.p([
        @html.text(
          "Track the issue first. This command shows it and gives the command that tracks it:",
        ),
      ]),
      @html.pre("mission-control work inspect <address of the issue>"),
    ]),
  ])
}

///|
fn agent_button(enabled : Bool, emit : @cmd.Emit[@state.Msg]) -> @html.Html {
  button_when(
    enabled,
    emit(Roadmap(AgentAsked)),
    icon_text(Bot, "Find work with an agent"),
    id=@state.roadmap_agent_button_id,
  )
}

///|
fn saved_note(
  model : @state.Model,
  saved : @state.SavedLinks,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let can_undo = !saved.undone &&
    saved.change.added.length() + saved.change.removed.length() > 0
  note(
    Check,
    Good,
    [@html.p(saved.summary()), problem_note(saved.problem)],
    action=if can_undo {
      button_when(
        model.connection is Connected && !model.roadmap.is_saving(),
        emit(Roadmap(LinksUndone)),
        @html.text("Undo"),
        id=@state.roadmap_undo_id,
      )
    } else {
      @html.nothing
    },
    is_status=true,
  )
}

///|
/// The command that does the same as the panel, for a script or a terminal.
fn link_command(id : String) -> String {
  "mission-control ledger link <link-id> \\\n  --from effort:campaign:<id> --to milestone:\{id} \\\n  --relation contributes-to --producer <you> --rationale \"<why>\""
}

///|
fn work_card(
  model : @state.Model,
  report : @app.PlanningReport,
  milestone : @app.PlanningMilestone,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let draft = match model.milestone_form(milestone) {
    Some(Links(draft)) => Some(draft)
    _ => None
  }
  let saved = match model.saved_links(milestone) {
    Some(saved) => saved_note(model, saved, emit)
    None => @html.nothing
  }
  let blocked = write_block(model, report, milestone)
  let enabled = model.connection is Connected && !model.roadmap.is_saving()
  let controls = (label : String, variant : @rui.ButtonVariant) => {
    match blocked {
      Some(reason) if milestone.work is Counted(_) =>
        @html.p(class="mc-rm-muted mc-rm-space", reason)
      Some(_) => @html.nothing
      None =>
        @html.div(class="mc-rm-buttons", [
          button_when(
            enabled,
            emit(Roadmap(LinksOpened(milestone.document.name))),
            icon_text(Link, label),
            id=@state.roadmap_link_button_id,
            variant~,
          ),
          agent_button(enabled, emit),
        ])
    }
  }
  let body : Array[@html.Html] = match draft {
    Some(draft) => [links_form(model, draft, emit)]
    None =>
      match milestone.work {
        Unknown(reason) =>
          [@html.p([@html.strong("Unknown. "), with_code(reason)])]
        Counted(counts) if counts.is_empty() =>
          [
            saved,
            @html.p(
              if incomplete_work(milestone) {
                "Work counts are incomplete."
              } else {
                "No work is linked."
              },
            ),
            controls("Link work", Default),
            match (blocked, milestone.id) {
              (None, Some(id)) =>
                @html.details(class="mc-rm-more", [
                  @html.summary("Use the command instead"),
                  copyable(link_command(id), "mc-rm-copy-command", emit),
                ])
              _ => @html.nothing
            },
          ]
        Counted(counts) => {
          let line : Array[String] = [
            @ui.count_text(counts.work_items, "work item", "work items"),
          ]
          line.push(
            if counts.pull_requests > 0 {
              pull_request_text(counts)
            } else {
              "0 pull requests"
            },
          )
          [
            saved,
            if milestone.attached.is_empty() {
              @html.p(line.join(" · "))
            } else {
              @html.fragment([
                if counts.pull_requests > 0 {
                  muted(pull_request_text(counts))
                } else {
                  @html.nothing
                },
                attached_list(model, milestone, emit),
              ])
            },
            if counts.efforts.is_empty() {
              @html.nothing
            } else {
              @html.ul(
                class="mc-rm-efforts",
                counts.efforts
                .map(effort => {
                  @html.li([
                    @html.span(effort.title.unwrap_or(effort.id.to_string())),
                    muted(effort.kind.label()),
                  ])
                })
                .iter()
                .collect(),
              )
            },
            controls("Change links", Outline),
          ]
        }
      }
  }
  let title = if draft is Some(_) {
    "Link work"
  } else {
    match report.scope {
      Private => "Work from private records"
      Published => "Work from shared records"
    }
  }
  @html.section(
    class="mc-surface-card mc-rm-card",
    [
      @html.h2(
        id=@state.roadmap_links_title_id,
        attrs=@html.Attrs::build().tabindex(-1),
        title,
      ),
      ..body,
    ],
  )
}

///|
fn fact(term : String, value : @html.Html) -> @html.Html {
  @html.div([@html.dt(term), @html.dd(value)])
}

///|
fn milestone_page(
  model : @state.Model,
  report : @app.PlanningReport,
  milestone : @app.PlanningMilestone,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let facts : Array[@html.Html] = [
    fact("Document", @html.span(class="mc-rm-path", milestone.document.name)),
    fact("Owner", @html.text(milestone.document.owner.unwrap_or("None"))),
  ]
  if milestone.workstream is Some(link) {
    facts.push(fact("Workstream", plan_link(link, emit)))
  }
  for product in milestone.products {
    facts.push(fact("Product", plan_link(product, emit)))
  }
  let roads : Array[@html.Html] = []
  for road in report.roadmaps {
    if @state.milestone_place(road, milestone) is Some((position, entry)) {
      let title = road.document.title
      roads.push(
        @html.button(
          type_="button",
          class="mc-rm-link",
          on_click=emit(
            Roadmap(
              ShowOnRoadmap(
                report.workspace,
                road.document.name,
                milestone.document.name,
              ),
            ),
          ),
          title,
        ),
      )
      if entry.confidence is Some(confidence) {
        facts.push(fact("Confidence in \{title}", @html.text(confidence)))
      }
      facts.push(
        fact(
          "Position in \{title}",
          @html.text("\{position} of \{road.entries.length()}"),
        ),
      )
    }
  }
  let roadmap = report.roadmaps
    .iter()
    .find_first(road => Some(road.document.name) == model.roadmap.roadmap)
  @html.article(class="mc-plan-detail", [
    match roadmap {
      Some(road) =>
        @html.button(
          type_="button",
          id="mc-rm-back",
          class="mc-rm-link",
          on_click=emit(Roadmap(RoadmapReturned)),
          icon_text(ChevronLeft, road.document.title),
        )
      None => @html.nothing
    },
    @html.div(class="mc-rm-head", [
      @html.h2(
        id=@state.delivery_milestone_title_id,
        attrs=@html.Attrs::build().tabindex(-1),
        milestone.document.title,
      ),
      declared_type_tag(milestone.document.declared_type),
      match milestone.target {
        Some(target) => muted(@state.plan_date_text(target))
        None => muted("No target")
      },
    ]),
    if milestone.conditions.is_empty() {
      @html.p(
        class="mc-rm-muted",
        "Add the conditions that show this milestone is reached under Conditions in its document.",
      )
    } else {
      @html.ul(
        class="mc-plan-conditions",
        attrs=@html.Attrs::build().aria_label("Conditions"),
        milestone.conditions.map(text => @html.li(text)).iter().collect(),
      )
    },
    result_note(model, report, milestone, emit),
    work_card(model, report, milestone, emit),
    mapping_view(model, report, milestone, emit),
    if roads.is_empty() {
      muted("On no roadmap")
    } else {
      @html.div(class="mc-plan-meta", [muted("On"), ..roads])
    },
    @html.details(class="mc-rm-more", [
      @html.summary("Milestone details"),
      @html.dl(class="mc-rm-facts", facts),
    ]),
    @html.div([document_button(milestone.document, emit)]),
  ])
}

///|
fn milestones_page(
  model : @state.Model,
  reports : ReadOnlyArray[@app.PlanningReport],
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let picks : Array[@html.Html] = []
  let options : Array[@html.Html] = [
    @html.option(value="", "Choose a milestone"),
  ]
  let choices : Map[String, @cmd.Cmd] = Map([])
  let mut detail = @html.p(
    class="mc-rm-muted",
    "Select a milestone to see its work.",
  )
  for report in reports {
    let project = project_title(model, report)
    for milestone in report.milestones {
      let name = milestone.document.name
      let selected = model.roadmap.selected_workspace == Some(report.workspace) &&
        model.roadmap.milestone == Some(name)
      let key = choices.length().to_string()
      let command = emit(
        Roadmap(ShowMilestone(report.workspace, name, roadmap=None)),
      )
      choices[key] = command
      let title = milestone.document.title
      options.push(
        @html.option(
          value=key,
          selected~,
          if reports.length() > 1 {
            "\{project} / \{title}"
          } else {
            title
          },
        ),
      )
      picks.push(
        @html.button(
          type_="button",
          attrs=@html.Attrs::build().aria_pressed(selected.to_string()),
          on_click=command,
          [
            @html.span(title),
            @html.span(class="mc-plan-meta", [
              if reports.length() > 1 {
                muted(project)
              } else {
                @html.nothing
              },
              work_summary(milestone),
            ]),
          ],
        ),
      )
      if selected {
        detail = if model.active_workspace_ref() == Some(report.workspace) {
          @html.fragment(
            [
              ..ledger_notes(model, report, emit),
              milestone_page(model, report, milestone, emit),
            ],
          )
        } else {
          @html.p(
            attrs=@html.Attrs::build().role("status"),
            "Opening the milestone workspace…",
          )
        }
      }
    }
  }
  if picks.is_empty() {
    return @html.p("No milestones in this selection.")
  }
  @html.div(class="mc-plan-split", [
    @html.aside(
      class="mc-plan-picks",
      attrs=@html.Attrs::build().aria_label("Milestones"),
      picks,
    ),
    @html.select(
      class="mc-plan-select",
      attrs=@html.Attrs::build().aria_label("Choose a milestone"),
      on_change=@cmd.Emit(value => choices.get(value).unwrap_or(@cmd.none)),
      options,
    ),
    @html.div(class="mc-plan-selection", detail),
  ])
}

///|
fn copyable(
  text : String,
  id : String,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  @html.div(class="mc-rm-code", [
    @html.pre(attrs=@html.Attrs::build().tabindex(0), text),
    @rui.button(
      id~,
      variant=Outline,
      size=Sm,
      on_click=emit(CopyCodeRequested(text, id)),
      icon_text(Copy, "Copy"),
    ),
  ])
}

///|
let first_milestone : String =
  #|---
  #|type: Milestone
  #|title: First customer on the new billing
  #|id: first-billing-customer
  #|owner: Billing team
  #|target: 2027-03
  #|description: One customer pays an invoice from the new system.
  #|---
  #|
  #|## Conditions
  #|
  #|- One customer pays an invoice from the new system.
  #|- Support needs no manual step.

///|
fn no_plan_page(emit : @cmd.Emit[@state.Msg]) -> @html.Html {
  let body : Array[@html.Html] = []
  body.push(
    @html.section(class="mc-surface-card mc-rm-card mc-rm-narrow", [
      @html.h2("This project has no plan yet"),
      @html.p(
        "A milestone is a result that you want, with an owner, a target date and the conditions that prove it. It is a document in a knowledge bundle, so your team reviews it like every other document.",
      ),
      @html.p(class="mc-rm-space", [
        @html.text("Save this as "),
        @html.span(class="mc-rm-path", "plans/first-billing-customer.md"),
        @html.text(
          " in a knowledge bundle of this project, then select Refresh:",
        ),
      ]),
      copyable(first_milestone, "mc-rm-copy-milestone", emit),
      @html.p(
        class="mc-rm-muted mc-rm-space",
        "A document with the type Roadmap puts more than one milestone in order.",
      ),
    ]),
  )
  @html.div(class="mc-rm-page", body)
}

///|
/// The Roadmaps and Milestones views in Delivery across the selected projects.
pub fn roadmap_view(
  model : @state.Model,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  if model.ledger_repair.screen is Some(screen) {
    return repair_screen_view(model, screen, emit)
  }
  let reports = model.delivery_reports()
  let loading = model.delivery_loading()
  let problems = model.delivery_problems()
  let body : Array[@html.Html] = [
    focus_return_banner(model, emit),
    @html.div(class="mc-rm-head", [
      scope_bar(model, reports.get(0), loading, emit),
      refresh_button(emit),
    ]),
  ]
  for reason in problems {
    body.push(note(Warning, Warn, [@html.p(with_code(reason))], is_status=true))
  }
  if reports.is_empty() {
    if loading {
      body.push(
        @html.p(
          attrs=@html.Attrs::build().role("status"),
          "Reading the plan…",
        ),
      )
    } else if problems.is_empty() {
      body.push(@html.p("Add a project to see its plan."))
    }
  } else if reports
    .iter()
    .all(report => {
      report.roadmaps.is_empty() &&
      report.milestones.is_empty() &&
      report.workstreams.is_empty()
    }) {
    for report in reports {
      body.append(
        ledger_notes(model, report, emit, multiple=reports.length() > 1),
      )
    }
    body.push(no_plan_page(emit))
  } else if model.roadmap.milestones_tab {
    body.push(milestones_page(model, reports, emit))
  } else {
    body.push(roadmap_page(model, reports, emit))
  }
  @html.div(class="mc-rm-page", body)
}
