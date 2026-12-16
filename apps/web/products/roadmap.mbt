// The `Roadmap` view of Products (`add-planning-concepts`, design UI-1 and UI-2):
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
fn status_pill(status : @app.MilestoneStatus) -> @html.Html {
  let (icon, _, class) = status_parts(status)
  @html.span(class="mc-rm-status \{class}", [
    @assets.decorative_icon(icon, size=Xs),
    @html.span(@state.milestone_status_text(status)),
  ])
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
fn page_head(
  title : String,
  sub : Array[@html.Html],
  actions : Array[@html.Html],
) -> @html.Html {
  @html.div(class="mc-rm-head", [
    @html.div([
      @html.h1(id=@state.main_title_id, title),
      if sub.is_empty() {
        @html.nothing
      } else {
        @html.p(class="mc-rm-sub", sub)
      },
    ]),
    @html.div(class="mc-rm-actions", actions),
  ])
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
/// One milestone of the list. `place` is its number on the open roadmap.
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
  let can_link = model.connection is Connected &&
    !model.roadmap.is_saving() &&
    report.ledger is Read(..) &&
    model.milestone_ref(milestone) is Some(_)
  let node = match place {
    None => @html.nothing
    Some((number, _)) =>
      @html.span(
        class="mc-rm-dot",
        if milestone.status is Reached {
          @assets.decorative_icon(icon, size=Xs)
        } else {
          @html.text(number.to_string())
        },
      )
  }
  let confidence = match place {
    Some((_, { confidence: Some(text), .. })) => @html.span(text)
    _ => muted("–")
  }
  @html.li(
    class="mc-rm-row mc-rm-cols",
    attrs=@html.Attrs::build().data_set("status", key),
    [
      @html.span(
        class="mc-rm-node",
        attrs=@html.Attrs::build().aria_hidden("true"),
        node,
      ),
      @html.div([
        @html.button(
          type_="button",
          id=@state.roadmap_milestone_row_id(name),
          class="mc-rm-name",
          on_click=emit(
            Roadmap(
              MilestoneOpened(
                name,
                roadmap=roadmap.map(item => item.document.name),
              ),
            ),
          ),
          [
            match place {
              Some((number, _)) =>
                @html.span(
                  class="mc-sr-only",
                  "\{number} of \{roadmap.map(item => item.entries.length()).unwrap_or(0)}: ",
                )
              None => @html.nothing
            },
            @html.span(milestone.document.title),
          ],
        ),
        @html.div(class="mc-rm-line", [
          status_pill(milestone.status),
          match (milestone.status, milestone.outcome) {
            (Reached, Some(outcome)) =>
              @html.span(
                "\{@state.producer_text(outcome.producer)}, \{@state.utc_day_text(outcome.recorded_at)}",
              )
            _ => @html.nothing
          },
          declared_type_tag(milestone.document.declared_type),
          match milestone.document.owner {
            Some(owner) => @html.span(owner)
            None => @html.nothing
          },
        ]),
      ]),
      @html.div([
        @html.span(class="mc-rm-key", "Target: "),
        match milestone.target {
          Some(target) => @html.span(@state.plan_date_text(target))
          None => muted("No target")
        },
      ]),
      @html.div([@html.span(class="mc-rm-key", "Confidence: "), confidence]),
      @html.div(class="mc-rm-work", [
        @html.span(class="mc-rm-key", "Work: "),
        work_cell(
          milestone.work,
          if can_link {
            @html.span(class="mc-rm-row-action", [
              @rui.button(
                variant=Outline,
                size=Sm,
                attrs=@html.Attrs::build().aria_label(
                  "Link work to \{milestone.document.title}",
                ),
                on_click=emit(Roadmap(LinksOpened(name))),
                icon_text(Link, "Link work"),
              ),
            ])
          } else {
            @html.nothing
          },
        ),
      ]),
    ],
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
  report : @app.PlanningReport,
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
      } else {
        "as of \{@state.plan_date_text(report.today)} (UTC)"
      },
    ),
  ])
}

///|
/// What the person has to know about the records, above the plan.
fn ledger_notes(
  report : @app.PlanningReport,
  emit : @cmd.Emit[@state.Msg],
) -> Array[@html.Html] {
  let notes : Array[@html.Html] = []
  let scope = match report.scope {
    Private => "private"
    Published => "shared"
  }
  match report.ledger {
    Unread(fault~, reason~) => {
      let next = match fault {
        Damaged =>
          "Nobody can add links or results to them until they are repaired. The plan below comes from the documents and is complete."
        NewerVersion | NotAvailable =>
          "The plan below comes from the documents and is complete."
      }
      notes.push(
        note(
          Warning,
          Warn,
          [
            @html.p([
              @html.strong("The work and the results are unknown. "),
              with_code(reason),
            ]),
            @html.p(next),
          ],
          action=if report.scope is Published {
            @rui.button(
              variant=Outline,
              size=Sm,
              on_click=emit(Roadmap(ScopeChosen(Private))),
              "Show private records",
            )
          } else {
            @html.nothing
          },
          is_status=true,
        ),
      )
    }
    Read(missing~, shared_has_records~) => {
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
fn column_heads() -> @html.Html {
  @html.div(
    class="mc-rm-cols mc-rm-colhead",
    attrs=@html.Attrs::build().aria_hidden("true"),
    [
      @html.span(""),
      @html.span("Milestone"),
      @html.span("Target"),
      @html.span("Confidence"),
      @html.span("Work"),
    ],
  )
}

///|
fn workstream_row(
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
            on_click=emit(
              ProductsOpenLinkedDocument(
                Some(document.bundle_label),
                document.document_path,
              ),
            ),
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
/// The open roadmap with its milestones, the milestones on no roadmap, and the
/// workstreams.
fn roadmap_page(
  model : @state.Model,
  report : @app.PlanningReport,
  is_reading : Bool,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let roadmap = model.open_roadmap(report)
  let actions = [products_mode_bar(model, emit)]
  let sub : Array[@html.Html] = []
  if roadmap is Some(open) {
    if open.document.owner is Some(owner) {
      sub.push(@html.span(owner))
    }
    if open.document.declared_type is Some(declared) {
      sub.push(@html.span("\{declared.label}, a kind of roadmap"))
    }
    sub.push(@html.span(class="mc-rm-path", open.document.name))
    actions.push(document_button(open.document, emit))
  }
  actions.push(refresh_button(emit))
  let body : Array[@html.Html] = [
    focus_return_banner(model, emit),
    page_head(
      match roadmap {
        Some(open) => open.document.title
        None => "Roadmap"
      },
      sub,
      actions,
    ),
    scope_bar(model, report, is_reading, emit),
  ]
  body.append(ledger_notes(report, emit))
  if roadmap is Some(open) {
    let rows : Array[@html.Html] = []
    for index, entry in open.entries {
      rows.push(
        match report.milestone_of(entry.milestone) {
          Some(milestone) =>
            milestone_row(
              model,
              report,
              milestone,
              Some(open),
              Some((index + 1, entry)),
              emit,
            )
          None => missing_row(index + 1, entry.milestone)
        },
      )
    }
    body.push(
      @html.section(
        class="mc-surface-card",
        attrs=@html.Attrs::build().aria_label("Milestones in order"),
        if rows.is_empty() {
          @html.p(
            class="mc-rm-empty",
            "This roadmap has no milestones yet. Add them to the list of milestones in the document.",
          )
        } else {
          @html.fragment([
            column_heads(),
            @html.ol(class="mc-rm-list mc-rm-track", rows),
          ])
        },
      ),
    )
  }
  let others = report.milestones.filter(item => item.roadmaps.is_empty())
  if !others.is_empty() {
    body.push(@html.h2(class="mc-rm-h2", "On no roadmap"))
    body.push(
      @html.section(class="mc-surface-card", [
        if roadmap is None {
          column_heads()
        } else {
          @html.nothing
        },
        @html.ul(
          class="mc-rm-list",
          others
          .map(item => milestone_row(model, report, item, None, None, emit))
          .iter()
          .collect(),
        ),
      ]),
    )
  }
  if !report.workstreams.is_empty() {
    body.push(@html.h2(class="mc-rm-h2", "Workstreams"))
    body.push(
      @html.section(class="mc-surface-card", [
        @html.ul(
          class="mc-rm-list",
          report.workstreams
          .map(stream => workstream_row(stream, emit))
          .iter()
          .collect(),
        ),
      ]),
    )
  }
  @html.div(class="mc-rm-page", body)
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
              "No work is linked, so nobody can see who moves this milestone.",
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
            @html.p(line.join(" · ")),
            if counts.efforts.is_empty() {
              @html.p(class="mc-rm-muted", "Linked directly, through no effort")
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
  let roadmap = model.open_roadmap(report)
  let place = roadmap.bind(open => @state.milestone_place(open, milestone))
  let sub : Array[@html.Html] = [
    match milestone.document.declared_type {
      Some(declared) =>
        @html.span(title=declared.iri, "\{declared.label}, a kind of milestone")
      None => @html.span("Milestone")
    },
    match (roadmap, place) {
      (Some(open), Some((number, _))) =>
        @html.span("\{number} of \{open.entries.length()}")
      _ =>
        if milestone.roadmaps.is_empty() {
          @html.span("On no roadmap")
        } else {
          @html.nothing
        }
    },
    @html.span(class="mc-rm-path", milestone.document.name),
  ]
  let facts : Array[@html.Html] = [
    fact("Owner", @html.text(milestone.document.owner.unwrap_or("None"))),
    fact(
      "Target",
      @html.text(
        match milestone.target {
          Some(target) => @state.plan_date_text(target)
          None => "None"
        },
      ),
    ),
  ]
  if (roadmap, place) is (Some(open), Some((_, { confidence: Some(text), .. }))) {
    facts.push(fact("Confidence in \{open.document.title}", @html.text(text)))
  }
  facts.push(
    fact(
      "Workstream",
      match milestone.workstream {
        Some(link) => plan_link(link, emit)
        None => @html.text("None")
      },
    ),
  )
  for product in milestone.products {
    facts.push(fact("Product", plan_link(product, emit)))
  }
  @html.div(class="mc-rm-page", [
    focus_return_banner(model, emit),
    @html.div([
      @rui.button(
        id="mc-rm-back",
        variant=Outline,
        size=Sm,
        on_click=emit(Roadmap(RoadmapReturned)),
        icon_text(
          ChevronLeft,
          match roadmap {
            Some(open) => open.document.title
            None => "Roadmap"
          },
        ),
      ),
    ]),
    page_head(milestone.document.title, sub, [
      products_mode_bar(model, emit),
      document_button(milestone.document, emit),
      refresh_button(emit),
    ]),
    result_note(model, report, milestone, emit),
    @html.div(class="mc-rm-two", [
      @html.div(class="mc-rm-main", [
        @html.section(class="mc-surface-card mc-rm-card", [
          @html.h2("Conditions"),
          if milestone.conditions.is_empty() {
            @html.p(
              class="mc-rm-muted",
              "The document has no conditions, so nobody can check if the milestone is reached. Add them below the heading Conditions.",
            )
          } else {
            @html.ul(
              milestone.conditions.map(text => @html.li(text)).iter().collect(),
            )
          },
        ]),
        work_card(model, report, milestone, emit),
      ]),
      @html.aside(
        class="mc-surface-card mc-rm-card",
        attrs=@html.Attrs::build().aria_label("Facts"),
        [@html.dl(class="mc-rm-facts", facts)],
      ),
    ]),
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
fn no_plan_page(
  model : @state.Model,
  report : @app.PlanningReport,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let body : Array[@html.Html] = [
    focus_return_banner(model, emit),
    page_head("Roadmap", [], [
      products_mode_bar(model, emit),
      refresh_button(emit),
    ]),
  ]
  body.append(ledger_notes(report, emit))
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
/// The main area of the mode `Roadmap`.
fn roadmap_view(
  model : @state.Model,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  match model.roadmap_content() {
    Waiting =>
      @html.div(class="mc-rm-page", [
        page_head("Roadmap", [], [products_mode_bar(model, emit)]),
        @html.p(
          class="mc-rm-muted",
          attrs=@html.Attrs::build().role("status"),
          "Reading the plan…",
        ),
      ])
    NoPlanningData(reason) =>
      @html.div(class="mc-rm-page", [
        page_head("Roadmap", [], [
          products_mode_bar(model, emit),
          refresh_button(emit),
        ]),
        note(
          Warning,
          Warn,
          [
            @html.p([
              @html.strong("The plan cannot be read. "),
              with_code(reason),
            ]),
          ],
          is_status=true,
        ),
      ])
    PlanReady(report, is_reading~) =>
      if model.open_milestone(report) is Some(milestone) {
        milestone_page(model, report, milestone, emit)
      } else if report.roadmaps.is_empty() &&
        report.milestones.is_empty() &&
        report.workstreams.is_empty() {
        no_plan_page(model, report, emit)
      } else {
        roadmap_page(model, report, is_reading, emit)
      }
  }
}
