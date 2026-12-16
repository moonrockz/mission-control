///|
fn workbench_open(model : Model, emit : @cmd.Emit[Msg]) -> @html.Html {
  if model.demo_project() is Some(_) {
    return @html.nothing
  }
  let project = match model.open_id() {
    Some(p) => Some(p)
    None => model.feedback_projects().iter().next().map(p => p.id)
  }
  let disabled = project is None ||
    !(model.connection is Connected) ||
    model.automation.writing()
  @html.button(
    type_="button",
    attrs=@ui.enabled_attrs(!disabled)
      .id("improvement-open")
      .aria_pressed((model.process_view is Improvements).to_string()),
    on_click=match project {
      _ if disabled => @cmd.none
      _ if model.improvements.project is Some(_) =>
        emit(ProcessViewChosen(Improvements))
      Some(p) => emit(Improvements(Open(p, None)))
      None => @cmd.none
    },
    "Improvements",
  )
}

///|
fn improvement_button(
  emit : @cmd.Emit[Msg],
  label : String,
  msg : @state.WorkbenchMsg,
  busy : Bool,
  primary~ : Bool = false,
) -> @html.Html {
  @rui.button(
    variant=if primary { Default } else { Outline },
    disabled=busy,
    attrs=@ui.enabled_attrs(!busy),
    on_click=if busy { @cmd.none } else { emit(Improvements(msg)) },
    label,
  )
}

///|
fn improvement_prompt(key : String) -> (String, String) {
  match key {
    "target" =>
      (
        "Start from a run, product or work item", "run:parent, product:editor or work:task-1",
      )
    "text" => ("What happened?", "Checks kept running after each edit.")
    "links" => ("Supporting references", "Separate references with commas")
    "start" => ("Start · UTC in Unix milliseconds", "1798808400000")
    "end" => ("End · UTC in Unix milliseconds", "1798812000000")
    "claim" => ("Proposed learning", "Explain what the evidence suggests")
    "minimum" => ("Minimum failed attempts", "3")
    "evidence" =>
      ("Evidence IDs", "Select observations or enter comma-separated IDs")
    "learning" => ("Learning revision", "Select a proposal or enter its ID")
    "learnings" =>
      (
        "Accepted learning revisions", "Select learnings or enter comma-separated IDs",
      )
    "peer" => ("Second learning revision", "Revision to merge")
    "change" =>
      ("Proposed change", "Increase the cooldown from one minute to five")
    "measure" => ("How to compare results", "Check requests per active hour")
    "plan" => ("Plan run", "Plan ID")
    "version" => ("Current plan version", "Version shown in the draft")
    "runs" => ("Selected runs", "Choose runs or enter comma-separated IDs")
    "rule" =>
      ("Complete replacement rule", "Paste the workflow trigger in flow format")
    "replaces" => ("Trial to replace", "Previous trial ID")
    "trial" => ("Trial ID", "Choose a trial or paste its ID")
    "attempt" => ("Issue creation attempt", "Choose the effect to resolve")
    "promotion" => ("Promotion ID", "Choose a promotion or paste its ID")
    "decision" => ("Promotion or adoption ID", "Decision to check")
    _ => ("Request ID", "Request shown on submission")
  }
}

///|
fn workbench_form(
  model : Model,
  emit : @cmd.Emit[Msg],
  project : @app.ProjectId,
) -> @html.Html {
  let state = model.improvements
  let busy = state.busy()
  let operations = @app.improvement_verbs().filter(v => {
    !(v
    is (ApproveTrial
    | ApprovePromotion
    | Adopt
    | AuthorizeHandoff
    | PreviewHandoff
    | GroupFeedback
    | AssignFeedback
    | CheckOutcome
    | RecordDelivery
    | LinkIntent
    | Defer))
  })
  let content = [
    @html.div(class="mc-automation-field", [
      @rui.field_label(for_="improvement-project", "Project"),
      @html.select(
        id="improvement-project",
        class="mc-automation-input",
        attrs=@html.Attrs::build().disabled(busy),
        on_change=v => {
          match
            model
            .feedback_projects()
            .iter()
            .find_first(p => p.id.to_string() == v) {
            Some(p) => emit(Improvements(Open(p.id, None)))
            None => @cmd.none
          }
        },
        [
          for p in model.feedback_projects() => {
            @html.option(
              value=p.id.to_string(),
              selected=p.id == project,
              p.title.to_string(),
            )
          }
        ],
      ),
    ]),
    @html.div(class="mc-automation-field", [
      @rui.field_label(for_="improvement-operation", "Action"),
      @html.select(
        id="improvement-operation",
        class="mc-automation-input",
        attrs=@html.Attrs::build().disabled(busy),
        on_change=v => {
          match operations.iter().find_first(op => op.name() == v) {
            Some(op) => emit(Improvements(Choose(op)))
            None => @cmd.none
          }
        },
        [
          for op in operations => {
            @html.option(value=op.name(), selected=state.verb == op, op.label())
          }
        ],
      ),
    ]),
  ]
  if !busy {
    for raw in state.verb.fields() {
      let optional = raw.has_suffix("?")
      let key = if optional { raw[:raw.length() - 1].to_owned() } else { raw }
      let (title, hint) = improvement_prompt(key)
      let id = "improvement-" + key
      let value = state.value(key)
      content.push(
        @html.div(class="mc-automation-field", [
          @rui.field_label(
            for_=id,
            title + (if optional { " (optional)" } else { "" }),
          ),
          if key == "text" || key == "rule" || key == "claim" {
            @html.textarea(
              id~,
              class="mc-automation-input",
              rows=4,
              value~,
              placeholder=hint,
              on_input=v => emit(Improvements(Edit(key, v))),
              @html.nothing,
            )
          } else {
            @rui.input(
              id~,
              value~,
              placeholder=hint,
              auto_complete="off",
              on_input=@cmd.Emit(v => emit(Improvements(Edit(key, v)))),
            )
          },
        ]),
      )
      if key == "runs" &&
        model.runs_load(project) is Some(load) &&
        load.reply() is Some({ runs: Available(report), .. }) {
        let choices = []
        for run in report.runs {
          guard run.live is Some(live) else { continue }
          let name = live.run_id.to_string()
          let current = value
            .split(",")
            .map(s => s.trim().to_owned())
            .filter(s => !s.is_empty())
            .collect()
          let picked = current.contains(name)
          let next = if picked {
            current.filter(s => s != name)
          } else {
            [..current, name]
          }
          choices.push(
            improvement_button(
              emit,
              (if picked { "Remove " } else { "Select " }) + name,
              Edit(key, next.join(",")),
              busy,
            ),
          )
        }
        content.push(@html.div(class="mc-improvement-runs", choices))
      }
    }
    if state.verb != Overview {
      content.push(
        improvement_button(emit, state.verb.label(), Send, busy, primary=true),
      )
    }
  }
  @html.div(class="mc-automation-editor", content)
}

///|
fn workbench_row(
  model : Model,
  emit : @cmd.Emit[Msg],
  project : @app.ProjectId,
  row : @app.ImprovementItem,
) -> @html.Html {
  let state = model.improvements
  let actions = []
  fn offer(
    verb : @app.ImprovementVerb,
    inputs : ReadOnlyArray[@app.ImprovementField],
  ) -> Unit {
    actions.push(
      improvement_button(
        emit,
        verb.label() + "…",
        Fill(verb, inputs),
        state.busy(),
      ),
    )
  }
  fn append(key : String) -> Unit {
    let ids = state
      .value(key)
      .split(",")
      .map(x => x.trim().to_owned())
      .filter(x => !x.is_empty())
      .collect()
    if !ids.contains(row.id) {
      actions.push(
        improvement_button(
          emit,
          "Include in selection",
          Edit(key, [..ids, row.id].join(",")),
          state.busy(),
        ),
      )
    }
  }
  match row.kind {
    Evidence =>
      if state.verb is (Suggest | Assist) {
        append("evidence")
      } else {
        offer(Suggest, [{ name: "evidence", value: row.id, }])
        offer(Assist, [{ name: "evidence", value: row.id, }])
      }
    Learning if row.state == Some("Pending") && !row.waiting => {
      if state.verb == Combine && state.value("learning") != row.id {
        actions.push(
          improvement_button(
            emit,
            "Use as second revision",
            Edit("peer", row.id),
            state.busy(),
          ),
        )
      }
      for verb in [@app.ImprovementVerb::Refine, Combine, Dismiss, Accept] {
        offer(verb, [{ name: "learning", value: row.id, }])
      }
    }
    Learning if row.state == Some("Accepted") =>
      if state.verb is (Draft | AssistDraft) {
        append("learnings")
      } else {
        offer(Draft, [{ name: "learnings", value: row.id, }])
        offer(AssistDraft, [{ name: "learnings", value: row.id, }])
      }
    Plan if row.next is Some(_) && !row.waiting =>
      if row.state == Some("draft") && row.version is Some(value) {
        offer(Submit, [
          { name: "plan", value: row.id, },
          { name: "version", value, },
        ])
      } else {
        offer(PreviewTrial, [{ name: "plan", value: row.id, }])
      }
    Trial => {
      if !row.waiting &&
        (row.state == Some("active") || row.state == Some("scheduled")) {
        offer(CancelTrial, [{ name: "trial", value: row.id, }])
      }
      if !row.waiting && row.run is Some(_) {
        offer(PreviewPromotion, [{ name: "trial", value: row.id, }])
      }
    }
    Effect if row.trial is Some(id) && row.state is Some(phase) => {
      let args : ReadOnlyArray[@app.ImprovementField] = [
        { name: "trial", value: id.to_string(), },
        { name: "attempt", value: row.id, },
      ]
      if row.waiting {
        ()
      } else if phase == "pending" {
        offer(ApproveClosure, args)
        offer(DeclineClosure, args)
      } else if phase == "approved" || phase == "unknown" || phase == "sending" {
        offer(CloseIssue, args)
      }
    }
    Promotion => {
      if row.state == Some("merged") {
        offer(PreviewAdoption, [{ name: "promotion", value: row.id, }])
      } else if row.state == Some("pending") {
        offer(Prepare, [{ name: "promotion", value: row.id, }])
      }
      offer(Reconcile, [{ name: "decision", value: row.id, }])
    }
    _ => ()
  }
  if model.runs_load(project) is Some(load) &&
    load.reply() is Some({ runs: Available(report), .. }) {
    for run in report.runs {
      if run.live is Some(live) &&
        (row.run == Some(live.run_id) || row.parent == Some(live.run_id)) {
        actions.push(
          @rui.button(
            variant=Outline,
            on_click=emit(RunShown(project, @state.RunKey::of_run(run))),
            "Timeline · " + live.run_id.to_string(),
          ),
        )
      }
    }
  }
  @html.div(
    class=if state.selected == Some(row.id) {
      "mc-improvement-row is-selected"
    } else {
      "mc-improvement-row"
    },
    [
      @html.h3(row.title),
      @html.p(row.detail),
      @html.code(row.id),
      if row.next is Some(next) {
        @html.span(
          (if row.waiting { "Waiting · " } else { "Next · " }) + next,
        )
      } else {
        @html.nothing
      },
      @html.div(class="mc-automation-actions", actions),
    ],
  )
}

///|
fn workbench_view(
  model : Model,
  emit : @cmd.Emit[Msg],
  project : @app.ProjectId,
) -> @html.Html {
  let state = model.improvements
  let busy = state.busy()
  let history = []
  if state.stage == Trials && state.report(project) is Some(report) {
    let groups : Array[(@app.ImprovementKind, String)] = [
      (Impact, "Review impact"),
      (Receipt, "Requests and detection"),
      (Plan, "Plans"),
      (Trial, "Trials"),
      (Participant, "Participants"),
      (Effect, "Actions and effects"),
      (Promotion, "Promotions"),
      (Outcome, "Run outcomes"),
      (Learning, "Learnings"),
      (Evidence, "Evidence"),
    ]
    for selected in [true, false] {
      for (kind, label) in groups {
        let rows = report.rows.filter(r => {
          r.kind == kind && (state.selected == Some(r.id)) == selected
        })
        if rows.is_empty() {
          continue
        }
        history.push(@html.h2(label))
        for row in rows {
          history.push(workbench_row(model, emit, project, row))
        }
        if kind == Impact && state.approval() is Some(verb) {
          history.push(
            improvement_button(emit, verb.label(), Confirm, busy, primary=true),
          )
        }
      }
    }
    if report.rows.is_empty() {
      history.push(
        @html.p(
          "No improvement work yet. Choose Add feedback to record an observation.",
        ),
      )
    }
  }
  @html.div(class="mc-automation", [
    @html.div(class="mc-automation-header", [
      @html.div([
        @html.h2(
          id="improvement-heading",
          attrs=@html.Attrs::build().tabindex(-1),
          if state.stage == Trials {
            "Evidence and trials"
          } else {
            "Feedback"
          },
        ),
      ]),
      if state.stage != Trials {
        feedback_filters(model, emit, project)
      } else {
        @html.nothing
      },
      @html.div(class="mc-automation-actions", [
        if state.stage == Trials {
          improvement_button(emit, "Feedback", Browse(Collect, None), busy)
        } else {
          improvement_button(
            emit,
            "Evidence and trials",
            Browse(Trials, None),
            busy,
          )
        },
        if state.stage == Trials {
          improvement_button(emit, "Back to rules", Leave, busy)
        } else {
          @html.nothing
        },
        improvement_button(emit, "Refresh", Reload, busy),
      ]),
    ]),
    @html.div(
      id="improvement-status",
      class=if state.stage != Trials &&
        !busy &&
        (state.notice is None || state.notice == Some("Up to date")) {
        "mc-feedback-quiet"
      } else {
        "mc-improvement-status"
      },
      attrs=@html.Attrs::build().role("status").tabindex(-1),
      [
        @html.text(
          if busy {
            match
              state.pending
              .iter()
              .find_first(i => i.project == project && i.operation.writes()) {
              Some(i) => "Submitting request " + i.request + "…"
              None => "Checking with the server…"
            }
          } else {
            state.notice.unwrap_or("")
          },
        ),
      ],
    ),
    if !busy && state.recovery.iter().any(pair => pair.0 == project) {
      @html.div(class="mc-automation-group", [
        @html.h2("Check earlier submissions"),
        @html.p(
          "These requests have no confirmed reply. Look up a request before retrying.",
        ),
        @html.div(
          class="mc-automation-actions",
          [
            for (_, id) in state.recovery.filter(pair => pair.0 == project) => {
              improvement_button(
                emit,
                id,
                Fill(History, [{ name: "lookup", value: id, }]),
                false,
              )
            }
          ],
        ),
      ])
    } else {
      @html.nothing
    },
    if state.stage != Trials {
      feedback_queue(model, emit, project)
    } else {
      @html.div(class="mc-automation-columns", [
        workbench_form(model, emit, project),
        @html.div(class="mc-automation-detail", history),
      ])
    },
  ])
}
