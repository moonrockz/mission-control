// The Today view of Home (spec `app/home`): the work that needs the person and
// the health of the runs in flight, over each project in the list. The facts
// come from `@state.Model::today`. This package only draws them.

///|
using @state {type Model, type Msg, type TodayFacts}

///|
/// The Today view of Home in the main area.
pub fn today_view(model : Model, emit : @cmd.Emit[Msg]) -> @html.Html {
  if model.repository is Some(draft) {
    return repository_setup(model, draft, emit)
  }
  if model.setup.screen is Some(step) {
    return setup_checklist(model, emit, step)
  }
  let facts = model.today()
  let body : Array[@html.Html] = [
    header(model, emit),
    repository_actions(model, emit),
    if model.demo_project() is None && setup_needs_space(model.setup) {
      config_records(model, emit)
    } else {
      @html.nothing
    },
  ]
  match model.projects {
    None => body.push(status_line("Reading the projects…"))
    Some(projects) if projects.is_empty() =>
      body.push(
        @html.div(class="mc-today-empty", [
          @html.p(
            class="mc-today-lead",
            "Add a project to start. A project is a folder on this computer.",
          ),
          @rui.button(
            attrs=@ui.enabled_attrs(@state.Action::AddProject.enabled(model)),
            on_click=emit(ActionChosen(AddProject)),
            [
              @assets.decorative_icon(Plus),
              @html.text(@state.Action::AddProject.title()),
            ],
          ),
        ]),
      )
    Some(_) => {
      if facts.waiting &&
        facts.replied_at is None &&
        !facts.work_configured &&
        facts.work_outages.is_empty() {
        body.push(status_line("Reading the runs…"))
      } else {
        if model.automation.notice is Some(note) {
          body.push(status_line(note))
        }
        for project in model.activity_projects() {
          let scope = match model.discovery {
            Some(id) => Some(id)
            None => model.today_project
          }
          if scope is Some(id) && id != project.id {
            continue
          }
          if model.automation.errors.iter().any(e => e.0 == project.id) {
            body.push(
              status_line(
                "Some automation details are unavailable for " +
                project.title.to_string() +
                ".",
              ),
            )
          }
        }
        body.push(counters(facts, emit))
        for waiting in [false, true] {
          let items : Array[@html.Html] = []
          for project in model.activity_projects() {
            let scope = match model.discovery {
              Some(id) => Some(id)
              None => model.today_project
            }
            if scope is Some(id) && id != project.id {
              continue
            }
            guard model.improvements.report(project.id) is Some(report) else {
              continue
            }
            if !waiting {
              for item in report.feedback {
                guard item.action is Some(action) else { continue }
                let next = match action {
                  Review => "Review outcome"
                  Check => "Verify build"
                  FollowUp => "Recheck issue"
                }
                items.push(
                  @html.li(class="mc-automation-event", [
                    @html.span(
                      class="mc-automation-name",
                      project.title.to_string() + " · " + item.title,
                    ),
                    @html.span(
                      class="mc-automation-revision",
                      item.get("build").unwrap_or(item.state),
                    ),
                    @rui.button(
                      variant=Outline,
                      disabled=model.home_scope_locked(),
                      on_click=emit(
                        Improvements(OpenFeedback(project.id, item.id)),
                      ),
                      next,
                    ),
                  ]),
                )
              }
            }
            let claims = Set([])
            for row in report.feedback {
              if row.kind is Claim {
                claims.insert(row.id)
              }
            }
            for item in report.rows {
              guard item.waiting == waiting && item.next is Some(next) else {
                continue
              }
              if item.kind is Learning && claims.contains(item.id) {
                continue
              }
              items.push(
                @html.li(class="mc-automation-event", [
                  @html.span(
                    class="mc-automation-name",
                    project.title.to_string() + " · " + item.title,
                  ),
                  @html.span(class="mc-automation-revision", item.detail),
                  @rui.button(
                    variant=Outline,
                    disabled=model.home_scope_locked(),
                    on_click=emit(Improvements(Open(project.id, Some(item.id)))),
                    next,
                  ),
                ]),
              )
            }
          }
          if !items.is_empty() {
            body.push(
              @html.div(class="mc-automation-group", [
                @html.h2(
                  if waiting {
                    "Waiting on others"
                  } else {
                    "Your improvement work"
                  },
                ),
                @html.ul(class="mc-automation-list", items),
              ]),
            )
          }
        }
        body.push(notes(facts))
        body.push(action_items(model, facts, emit))
        body.push(pull_request_notes(facts))
        body.push(
          @html.div(class="mc-today-activity", [
            work_in_flight(facts, model.parked_folder, emit),
            recent(facts, model.utc_offset),
          ]),
        )
      }
      body.push(activity_controls(model, facts, emit))
    }
  }
  @html.div(class="mc-today", body)
}

///|
fn activity_controls(
  model : Model,
  facts : TodayFacts,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let meta : Array[@html.Html] = []
  match facts.replied_at {
    Some(at) =>
      meta.push(
        @html.span(class="mc-today-meta-item", [
          @html.text("As of "),
          @html.time(
            datetime=at.to_int64().to_string(),
            @state.clock_text(at, model.utc_offset),
          ),
        ]),
      )
    None => ()
  }
  for base in facts.bases {
    let whose = if facts.names_projects {
      "\{base.project.title}: "
    } else {
      ""
    }
    let what = match base.source {
      Reflog => "updated"
      TipCommit => "last commit"
    }
    meta.push(
      @html.span(
        class="mc-today-meta-item",
        "\{whose}\{base.base} \{what} \{@state.age_text(base.updated_at, base.at)} ago",
      ),
    )
  }
  let body : Array[@html.Html] = [@html.p(class="mc-today-meta", meta)]
  if model.discovery is None && model.demo_project() is None {
    body.push(status_line("Tracked activity"))
    for project in model.activity_projects() {
      if model.today_project is Some(id) && project.id != id {
        continue
      }
      body.push(project_action(model, project, emit))
      if project.backend == @app.BackendId::git() {
        if project.registration is Some({ count: 0, .. }) {
          body.push(
            @rui.button(
              variant=Outline,
              on_click=emit(ActionChosen(AddWorkspaceAction(project))),
              "Add workspace · " + project.title.to_string(),
            ),
          )
        }
        body.push(
          @rui.button(
            variant=Outline,
            on_click=emit(DiscoverActivity(project.id)),
            "Discover repository activity · " + project.title.to_string(),
          ),
        )
      }
    }
  }
  @html.div(class="mc-today-controls", body)
}

///|
/// A line that says what the view waits for.
fn status_line(text : String) -> @html.Html {
  @html.p(
    class="mc-today-lead",
    attrs=@html.Attrs::build().role("status"),
    text,
  )
}

///|
/// Shared `Today | My reviews` sub-tab bar with roving arrow-key navigation
/// rendered in the Home header for both `Today` and `My reviews`.
fn home_sub_tabs(model : Model, emit : @cmd.Emit[Msg]) -> @html.Html {
  let views = @state.HomeView::all()
  let pending = model.pending_review_count()
  let tabs : Array[@html.Html] = []
  for idx, view in views {
    let active = model.home_view == view
    let count = views.length()
    let children : Array[@html.Html] = [
      @assets.decorative_icon(if view is Today { House } else { FileText }),
      @html.text(view.label()),
    ]
    if view is MyReviews && pending > 0 {
      children.push(@html.span(class="mc-home-tab-badge", pending.to_string()))
    }
    tabs.push(
      @html.button(
        id="mc-home-tab-\{view.key()}",
        type_="button",
        class=if active {
          "mc-home-tab mc-home-tab-active"
        } else {
          "mc-home-tab"
        },
        attrs=@html.Attrs::build()
          .role("tab")
          .aria_selected(active.to_string())
          .tabindex(if active { 0 } else { -1 })
          .data_set("home-tab", view.key())
          .on_keydown(event => {
            if event.is_composing() ||
              event.ctrl_key() ||
              event.alt_key() ||
              event.meta_key() {
              return @cmd.none
            }
            let target_opt : @state.HomeView? = match event.key() {
              "ArrowRight" => Some(views[(idx + 1) % count])
              "ArrowLeft" => Some(views[(idx + count - 1) % count])
              "Home" => Some(views[0])
              "End" => Some(views[count - 1])
              _ => None
            }
            match target_opt {
              Some(target) => {
                event.prevent_default()
                emit(HomeSubTabMoved(target))
              }
              None => @cmd.none
            }
          }),
        on_click=emit(ActionChosen(SetHomeView(view))),
        children,
      ),
    )
  }
  @html.div(
    class="mc-home-tabs",
    attrs=@html.Attrs::build().role("tablist").aria_label("Home views"),
    tabs,
  )
}

///|
fn scope_picker(model : Model, emit : @cmd.Emit[Msg]) -> @html.Html {
  if model.demo_project() is Some(project) {
    return @html.span(class="mc-today-scope", project.title.to_string())
  }
  let projects = model.activity_projects()
  if model.discovery is Some(id) {
    let title = projects
      .iter()
      .find_first(p => p.id == id)
      .map(p => p.title.to_string())
      .unwrap_or("")
    return @html.div(class="mc-today-discovery", [
      status_line("Repository activity · \{title}"),
      @rui.button(
        variant=Outline,
        size=Sm,
        on_click=emit(ReturnToTracked),
        "Back to tracked activity",
      ),
    ])
  }
  let options : Array[@html.Html] = [
    @html.option(value="", selected=model.today_project is None, "Entire suite"),
  ]
  for project in projects {
    options.push(
      @html.option(
        value=project.id.to_string(),
        selected=model.today_project == Some(project.id),
        project.title.to_string(),
      ),
    )
  }
  @html.label(class="mc-today-scope", [
    @assets.decorative_icon(Layers),
    @html.select(
      title=if model.home_scope_locked() {
        "Finish the review or clear its note and close the comparison to change scope"
      } else {
        "Filter Home by project"
      },
      attrs=@html.Attrs::build()
        .aria_label("Home scope")
        .disabled(model.home_scope_locked()),
      on_change=@cmd.Emit(value => {
        if value.is_empty() {
          return emit(TodayProjectChosen(None))
        }
        match projects.iter().find_first(p => p.id.to_string() == value) {
          Some(project) => emit(TodayProjectChosen(Some(project.id)))
          None => @cmd.none
        }
      }),
      options,
    ),
    @assets.decorative_icon(ChevronDown, size=Sm),
  ])
}

///|
fn home_navigation(model : Model, emit : @cmd.Emit[Msg]) -> @html.Html {
  @html.fragment([
    @html.div(class="mc-home-navigation", [
      home_sub_tabs(model, emit),
      scope_picker(model, emit),
    ]),
    if model.home_scope_locked() {
      status_line(
        "To change scope, finish the review or clear the note and close the comparison.",
      )
    } else {
      @html.nothing
    },
  ])
}

///|
fn header(model : Model, emit : @cmd.Emit[Msg]) -> @html.Html {
  @html.header(class="mc-today-head", [
    home_navigation(model, emit),
    @html.div(class="mc-today-trail", [
      @html.strong(model.home_persona.label()),
      track_issue(model, emit),
      if setup_needs_space(model.setup) {
        @html.nothing
      } else {
        config_records(model, emit)
      },
    ]),
    @html.h1(
      id=@state.main_title_id,
      class="mc-today-display",
      attrs=@html.Attrs::build().tabindex(-1),
      model.home_persona.question(),
    ),
  ])
}

///|
fn pull_request_notes(facts : TodayFacts) -> @html.Html {
  let items : Array[@html.Html] = []
  for pair in facts.unknown_pull_requests {
    items.push(
      @html.li(class="mc-today-note", [
        @html.strong(pair.0.title.to_string()),
        @html.text(" · Open pull requests unavailable. \{pair.1}"),
      ]),
    )
  }
  guard !items.is_empty() else { @html.nothing }
  @html.ul(
    class="mc-today-notes",
    attrs=@html.Attrs::build().aria_label("Pull request availability"),
    items,
  )
}

///|
/// The notes of unavailable runs, unavailable work
/// sources, and unverified read-only actor notices.
fn notes(facts : TodayFacts) -> @html.Html {
  let items : Array[@html.Html] = []
  for pair in facts.unavailable {
    items.push(
      @html.li(class="mc-today-note mc-today-note-bad", [
        @html.strong(pair.0.title.to_string()),
        @html.text(": the runs are unavailable. \{pair.1}"),
      ]),
    )
  }
  for outage in facts.work_outages {
    let (project, source_label, reason) = outage
    items.push(
      @html.li(class="mc-today-note mc-today-note-bad", [
        @html.strong("\{project.title} · \{source_label}"),
        @html.text(": unavailable — \{reason}"),
      ]),
    )
  }
  for notice in facts.work_read_only_notices {
    let (project, reason) = notice
    items.push(
      @html.li(class="mc-today-note", [
        @html.strong("\{project.title} · Read-only"),
        @html.text(": \{reason}"),
      ]),
    )
  }
  guard !items.is_empty() else { @html.nothing }
  @html.ul(
    class="mc-today-notes",
    attrs=@html.Attrs::build().aria_label("Notes"),
    items,
  )
}

///|
fn counter(
  label : String,
  value : String,
  singular? : String,
  alert~ : Bool = false,
) -> @html.Html {
  @html.div(
    class=if alert {
      "mc-today-counter mc-today-counter-alert"
    } else {
      "mc-today-counter"
    },
    attrs=@html.Attrs::build().role("group").aria_label(label),
    [
      @html.span(class="mc-today-dot", @html.nothing),
      @html.span(value),
      @html.span(
        if value == "1" {
          singular.unwrap_or(label.to_lower())
        } else {
          label.to_lower()
        },
      ),
    ],
  )
}

///|
fn counters(facts : TodayFacts, emit : @cmd.Emit[Msg]) -> @html.Html {
  let runs = facts.runs_in_flight
  let summary : Array[@html.Html] = [
    @html.button(
      type_="button",
      class="mc-today-counter mc-today-runs-link",
      attrs=@html.Attrs::build().aria_controls("mc-today-flight"),
      on_click=emit(TodayRunsRequested),
      [
        @assets.decorative_icon(Activity),
        @html.span(
          if runs == 1 {
            "1 run in flight"
          } else {
            "\{runs} runs in flight"
          },
        ),
      ],
    ),
  ]
  let mut blocked = 0
  let mut findings = 0
  for work in facts.work_items {
    match work.item.status.to_lower() {
      "blocked" => blocked += 1
      "open" if work.item.kind.label().to_lower() == "finding" => findings += 1
      _ => ()
    }
  }
  if blocked > 0 {
    summary.push(counter("Blocked", blocked.to_string(), alert=true))
  }
  if findings > 0 {
    summary.push(
      counter("Open findings", findings.to_string(), singular="open finding"),
    )
  }
  summary.push(
    counter("Off plan", facts.off_plan.to_string(), alert=facts.off_plan > 0),
  )
  summary.push(
    counter(
      "Open pull requests",
      facts.open_pull_requests.map(n => n.to_string()).unwrap_or("—"),
      singular="open pull request",
    ),
  )
  @html.div(class="mc-today-counters", summary)
}

///|
/// The size of a run against its budget: the numbers and a bar. The bar is full
/// at the limits of `Off plan` and has the alert color above them.
fn size_cell(run : @app.Run) -> @html.Html {
  guard run.size is Some(size) else {
    @html.span(class="mc-today-muted", "No branch")
  }
  let used = @state.run_budget_used(run)
  let percent = (used * 100.0).round().to_int()
  let over = @state.run_over_budget(run)
  @html.div(class="mc-budget", [
    @html.span(
      class="mc-budget-text",
      "\{@state.count_text(size.requirement_lines_after_delivery, "line")}, \{@state.count_text(size.commits_after_delivery, "commit")}",
    ),
    @html.span(
      class=if over { "mc-budget-bar mc-budget-over" } else { "mc-budget-bar" },
      attrs=@html.Attrs::build()
        .role("meter")
        .aria_label("Budget used")
        .aria_valuemin("0")
        .aria_valuemax("100")
        .aria_valuenow(percent.to_string())
        .aria_valuetext(
          if over {
            "Above the budget"
          } else {
            "\{percent}% of the budget"
          },
        ),
      @html.span(
        class="mc-budget-fill",
        style=["width:\{percent}%"],
        @html.nothing,
      ),
    ),
  ])
}

///|
/// The DOM ID of the rows of the parked runs on Home.
pub let parked_rows_id : String = "mc-today-parked-rows"

///|
/// The DOM ID of the folder button of the parked runs on Home.
pub let parked_folder_id : String = "mc-today-parked-folder"

///|
/// The folder of parked runs at the end of the table: one row with the
/// disclosure button, and the rows of the parked runs only while it is open
/// (spec "Folder of parked runs", "Rows of parked runs").
fn parked_body(
  facts : TodayFacts,
  folder : @state.ParkedFolder,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  guard !facts.parked.is_empty() else { @html.nothing }
  let attrs = @html.Attrs::build().aria_expanded(folder.expanded())
  if folder is FolderOpen {
    attrs.aria_controls(parked_rows_id) |> ignore
  }
  let rows : Array[@html.Html] = [
    @html.tr(class="mc-parked-folder-row", [
      @html.td(
        colspan=5,
        @html.button(
          id=parked_folder_id,
          class="mc-parked-toggle",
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
            @html.text(@state.parked_folder_label(facts.parked.length())),
          ],
        ),
      ),
    ]),
  ]
  if folder is FolderOpen {
    for item in facts.parked {
      let parked = item.parked
      rows.push(
        @html.tr(class="mc-parked-row", [
          @html.th(scope=Row, class="mc-today-run", [
            @html.span(class="mc-today-run-name", [
              if facts.names_projects {
                @html.span(
                  class="mc-today-project",
                  item.project.title.to_string(),
                )
              } else {
                @html.nothing
              },
              @html.text(parked.name().to_string()),
            ]),
            @html.span(
              class="mc-today-branch",
              @state.parked_place_text(parked),
            ),
          ]),
          @html.td(colspan=2, @state.parked_reason_text(parked.reason)),
          @html.td(
            class="mc-today-num",
            @state.age_text(parked.last_commit_at, item.at),
          ),
          @html.td(@html.nothing),
        ]),
      )
    }
  }
  @html.tbody(
    id=parked_rows_id,
    class="mc-parked-body",
    attrs=@html.Attrs::build().aria_label("Parked runs"),
    rows,
  )
}

///|
/// The table `Work in flight`, in the order of runs of the contracts, with the
/// folder of parked runs at its end.
fn work_in_flight(
  facts : TodayFacts,
  folder : @state.ParkedFolder,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let rows = facts.runs.map(item => {
    let run = item.run
    let tasks_text = match @state.run_tasks(run) {
      Some((ticked, total)) => "\{ticked} of \{total} tasks"
      None => "No change"
    }
    @html.tr([
      @html.th(scope=Row, class="mc-today-run", [
        @html.span(class="mc-today-run-name", [
          if facts.names_projects {
            @html.span(class="mc-today-project", item.project.title.to_string())
          } else {
            @html.nothing
          },
          @html.text(run.name.to_string()),
        ]),
        match run.branch {
          // A run often has the name of its branch.
          Some(branch) if branch.to_string() == run.name.to_string() =>
            @html.nothing
          Some(branch) =>
            @html.span(class="mc-today-branch", branch.to_string())
          None =>
            @html.span(
              class="mc-today-branch",
              "\{@state.run_kind_label(run.kind)} on the base",
            )
        },
      ]),
      @html.td(class="mc-today-num", tasks_text),
      @html.td(size_cell(run)),
      @html.td(
        class="mc-today-num",
        @state.age_text(run.last_commit_at, item.at),
      ),
      @html.td([
        @ui.run_health_badge(run.health),
        if item.verdict is Some(activity) {
          @html.span(class="mc-today-branch", activity.status)
        } else {
          @html.nothing
        },
      ]),
    ])
  })
  @html.section(
    id="mc-today-flight",
    class="mc-today-panel mc-today-flight",
    attrs=@html.Attrs::build()
      .tabindex(-1)
      .aria_labelledby("mc-today-flight-title"),
    [
      @html.h2(
        id="mc-today-flight-title",
        class="mc-today-panel-title",
        "Work in flight",
      ),
      if rows.is_empty() && facts.parked.is_empty() {
        @html.p(class="mc-today-muted", "No runs are in flight.")
      } else {
        @html.div(
          class="mc-today-scroll",
          attrs=@html.Attrs::build()
            .tabindex(0)
            .role("group")
            .aria_label("Run table"),
          [
            @html.table(class="mc-today-table", [
              @html.thead(
                @html.tr([
                  @html.th(scope=Col, "Run"),
                  @html.th(scope=Col, "Tasks"),
                  @html.th(scope=Col, "Size after delivery"),
                  @html.th(scope=Col, "Idle"),
                  @html.th(scope=Col, "Health"),
                ]),
              ),
              @html.tbody(rows.iter().collect()),
              parked_body(facts, folder, emit),
            ]),
          ],
        )
      },
    ],
  )
}

///|
/// The panel `Recent`: the newest merges and commits first, each with its time
/// (spec "Recent panel").
fn recent(facts : TodayFacts, offset : @state.UtcOffset) -> @html.Html {
  let items = facts.recent.map(event => {
    let at = event.at()
    let (project, text) = match event {
      Merged(project, merge) =>
        (project, "\{merge.number} merged: \{merge.title}")
      Committed(project, run) =>
        (
          project,
          match run.branch {
            Some(branch) => "Commit on \{branch}"
            None => "Commit to \{run.name}"
          },
        )
    }
    let whose = if facts.names_projects {
      @html.span(class="mc-today-project", project.title.to_string())
    } else {
      @html.nothing
    }
    @html.li(class="mc-today-event", [
      @html.time(
        class="mc-today-num",
        datetime=at.to_int64().to_string(),
        @state.clock_text(at, offset),
      ),
      @html.span(class="mc-today-item-text", [whose, @html.text(text)]),
    ])
  })
  @html.section(
    class="mc-today-panel",
    attrs=@html.Attrs::build().aria_labelledby("mc-today-recent-title"),
    [
      @html.h2(
        id="mc-today-recent-title",
        class="mc-today-panel-title",
        "Recent",
      ),
      if items.is_empty() {
        @html.p(
          class="mc-today-muted",
          "Nothing happened in the last 24 hours.",
        )
      } else {
        @html.ol(class="mc-today-list", items.iter().collect())
      },
    ],
  )
}
