// The Today view of Home (spec `app/home`): the work that needs the person and
// the health of the runs in flight, over each project in the list. The facts
// come from `@state.Model::today`. This package only draws them.

///|
using @state {type Model, type Msg, type TodayFacts}

///|
/// The Today view of Home in the main area.
pub fn today_view(model : Model, emit : @cmd.Emit[Msg]) -> @html.Html {
  let facts = model.today()
  let body : Array[@html.Html] = [header(model, facts)]
  if model.discovery is Some(id) {
    if model.projects.unwrap_or([]).iter().find_first(p => p.id == id)
      is Some(project) {
      body.push(
        status_line("Repository activity · " + project.title.to_string()),
      )
    }
    body.push(
      @rui.button(
        variant=Outline,
        on_click=emit(ReturnToTracked),
        "Back to tracked activity",
      ),
    )
  } else {
    body.push(status_line("Tracked activity"))
    for project in model.projects.unwrap_or([]) {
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
    Some(_) if facts.replied_at is None =>
      body.push(status_line("Reading the runs…"))
    Some(_) => {
      body.push(notes(facts))
      if model.automation.notice is Some(note) {
        body.push(status_line(note))
      }
      for project in model.projects.unwrap_or([]) {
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
      body.push(counters(facts))
      body.push(
        @html.div(class="mc-today-grid", [
          work_in_flight(facts, model.parked_folder, emit),
          @html.div(class="mc-today-side", [
            action_items(facts, model.automation, emit),
            recent(facts, model.utc_offset),
          ]),
        ]),
      )
    }
  }
  @html.div(class="mc-today", body)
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
/// The title `Home / Today`, the time of the reply and the age of each base.
fn header(model : Model, facts : TodayFacts) -> @html.Html {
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
  @html.header(class="mc-today-head", [
    @html.h1(
      id=@state.main_title_id,
      class="mc-today-title",
      attrs=@html.Attrs::build().tabindex(-1),
      [
        @html.span(class="mc-today-crumb", "Home"),
        @html.span(class="mc-today-crumb-sep", " / "),
        @html.text("Today"),
      ],
    ),
    @html.p(class="mc-today-meta", meta),
  ])
}

///|
/// The notes of the projects whose runs are unavailable, and of the projects
/// whose pull requests are unknown.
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
  for pair in facts.unknown_pull_requests {
    items.push(
      @html.li(class="mc-today-note", [
        @html.strong(pair.0.title.to_string()),
        @html.text(
          ": the pull requests are unknown, because gh is not available. \{pair.1}",
        ),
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
/// One of the four numbers.
fn counter(
  label : String,
  value : String,
  alert~ : Bool = false,
  id~ : String,
) -> @html.Html {
  @html.div(
    class=if alert {
      "mc-today-counter mc-today-counter-alert"
    } else {
      "mc-today-counter"
    },
    attrs=@html.Attrs::build().role("group").aria_labelledby(id),
    [
      @html.span(class="mc-today-count", value),
      @html.span(id~, class="mc-today-count-label", label),
    ],
  )
}

///|
/// The four numbers of Today (spec "Four numbers").
fn counters(facts : TodayFacts) -> @html.Html {
  @html.div(class="mc-today-counters", [
    counter(
      "Action items",
      facts.action_items.length().to_string(),
      id="mc-today-count-actions",
    ),
    counter(
      "Runs in flight",
      facts.runs_in_flight.to_string(),
      id="mc-today-count-runs",
    ),
    counter(
      "Off plan",
      facts.off_plan.to_string(),
      alert=facts.off_plan > 0,
      id="mc-today-count-off-plan",
    ),
    counter(
      "Open pull requests",
      match facts.open_pull_requests {
        Some(count) => count.to_string()
        None => "—"
      },
      id="mc-today-count-pulls",
    ),
  ])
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
        @html.span(
          class="mc-today-branch",
          match run.branch {
            Some(branch) => branch.to_string()
            None => "\{@state.run_kind_label(run.kind)} on the base"
          },
        ),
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
    class="mc-today-panel mc-today-flight",
    attrs=@html.Attrs::build().aria_labelledby("mc-today-flight-title"),
    [
      @html.h2(
        id="mc-today-flight-title",
        class="mc-today-panel-title",
        "Work in flight",
      ),
      if rows.is_empty() && facts.parked.is_empty() {
        @html.p(class="mc-today-muted", "No runs are in flight.")
      } else {
        @html.div(class="mc-today-scroll", [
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
        ])
      },
    ],
  )
}

///|
/// The text of an action item and its one control.
fn action_item(
  item : @state.ActionItem,
  state : @state.AutomationState,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let show = (project : @app.Project, run : @app.Run) => {
    // Two runs of one change have the same name, so the label names the
    // branch when it is not the name.
    let label = match run.branch {
      Some(branch) if branch.to_string() != run.name.to_string() =>
        "Show \{run.name} on \{branch} in Delivery"
      _ => "Show \{run.name} in Delivery"
    }
    @rui.button(
      variant=Outline,
      size=Sm,
      attrs=@html.Attrs::build().aria_label(label),
      on_click=emit(RunShown(project.id, @state.RunKey::of_run(run))),
      "Show",
    )
  }
  let (text, control) = match item {
    ReviewPullRequest(_, pr) =>
      (
        [
          @html.span(class="mc-today-item-kind", "Review \{pr.number}"),
          @html.span(class="mc-today-item-text", pr.title),
        ],
        @html.a(
          href=pr.url,
          target=Blank,
          escape=true,
          rel="noopener noreferrer",
          class="mc-today-open",
          attrs=@html.Attrs::build().aria_label("Open \{pr.number} on its host"),
          "Open",
        ),
      )
    TriggerDecision(project, run, row) => {
      let controls = [
        show(project, run),
        @rui.button(
          variant=Outline,
          size=Sm,
          on_click=emit(Automation(ReviewRequest(row))),
          "Review",
        ),
      ]
      let description = match row.detail {
        Approval(a) => {
          if state.confirmation is Some((subject, choice)) && subject == row {
            let label = if choice is Approve(_, _) {
              "Confirm approval"
            } else {
              "Confirm rejection"
            }
            controls.push(
              @rui.button(size=Sm, on_click=emit(Automation(Confirm)), label),
            )
            controls.push(
              @rui.button(
                size=Sm,
                variant=Outline,
                on_click=emit(Automation(Cancel)),
                "Cancel",
              ),
            )
          } else if !state.writing() {
            controls.push(
              @rui.button(
                variant=Outline,
                size=Sm,
                on_click=emit(
                  Automation(Prepare(row, Approve(a.request, a.review))),
                ),
                "Approve",
              ),
            )
            controls.push(
              @rui.button(
                variant=Outline,
                size=Sm,
                on_click=emit(
                  Automation(Prepare(row, Reject(a.request, a.review))),
                ),
                "Reject",
              ),
            )
          }
          "Approval for " +
          a.operation.text +
          " · " +
          project.title.to_string() +
          " · " +
          project.id.to_string() +
          " · run " +
          row.run.to_string() +
          " · " +
          row.rule.text +
          " · " +
          row.revision.to_string() +
          " · request " +
          a.request.to_string() +
          " · worker " +
          a.worker.to_string() +
          " · destination " +
          a.destination.to_string() +
          " · expires " +
          a.expires.to_int64().to_string() +
          " Unix ms"
        }
        Action(a) => a.text
        Activity({ status: "uncertain", .. }) =>
          "Verify the provider receipt before retrying this action."
        _ => row.rule.text
      }
      (
        [
          @html.span(class="mc-today-item-kind", run.name.to_string()),
          @html.span(class="mc-today-item-text", description),
        ],
        @html.span(class="mc-automation-actions", controls),
      )
    }
    ArchiveRun(project, run) =>
      (
        [
          @html.span(class="mc-today-item-kind", run.name.to_string()),
          @html.span(
            class="mc-today-item-text",
            "Each task is done, and the change is not archived.",
          ),
        ],
        show(project, run),
      )
    ReplanRun(project, run) =>
      (
        [
          @html.span(class="mc-today-item-kind", run.name.to_string()),
          @html.span(
            class="mc-today-item-text",
            "Off plan: more requirements or commits after delivery than the budget.",
          ),
        ],
        show(project, run),
      )
  }
  @html.li(class="mc-today-item", [
    @html.span(class="mc-today-item-lines", text),
    control,
  ])
}

///|
/// The panel `Action items` (spec "Action items panel").
fn action_items(
  facts : TodayFacts,
  state : @state.AutomationState,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  @html.section(
    class="mc-today-panel",
    attrs=@html.Attrs::build().aria_labelledby("mc-today-actions-title"),
    [
      @html.h2(
        id="mc-today-actions-title",
        class="mc-today-panel-title",
        "Action items",
      ),
      if facts.action_items.is_empty() {
        @html.p(class="mc-today-muted", "Nothing needs you now.")
      } else {
        @html.ul(
          class="mc-today-list",
          facts.action_items
          .iter()
          .map(item => action_item(item, state, emit))
          .collect(),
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
