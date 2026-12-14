///|
fn automation_view(model : Model, emit : @cmd.Emit[Msg]) -> @html.Html {
  if model.improvements.project is Some(project) {
    return workbench_view(model, emit, project)
  }
  let state = model.automation
  let content : Array[@html.Html] = []
  let workspace = model.active_workspace_ref()
  let busy = state.writing()
  content.push(
    @html.div(class="mc-automation-header", [
      @html.div([
        @html.h1(
          id=main_title_id,
          attrs=@html.Attrs::build().tabindex(-1),
          "Automation",
        ),
        @html.p(
          "Inspect active rules across projects. Edit a workflow in the open workspace.",
        ),
      ]),
      @html.div(class="mc-automation-actions", [
        automation_button(emit, "Refresh", Refresh, disabled=busy),
        workbench_open(model, emit, busy || state.draft is Some(_)),
        automation_button(
          emit,
          "New rule",
          New,
          primary=true,
          id="automation-new",
          disabled=busy || workspace is None || state.draft is Some(_),
        ),
      ]),
    ]),
  )
  let receipt_project = match state.selected {
    Some(row) => Some(row.project)
    None => model.open_id()
  }
  if state.receipt is Some((project, receipt)) &&
    receipt_project == Some(project) {
    content.push(
      @html.p(
        class="mc-automation-revision",
        "Last receipt for this project · " + receipt.reference.to_string(),
      ),
    )
  }
  if state.suspended && state.draft is Some(_) {
    content.push(
      automation_button(
        emit,
        "Return to unsaved draft",
        ResumeDraft,
        disabled=busy,
      ),
    )
  }
  if state.notice is Some(message) {
    content.push(
      @html.div(
        id="automation-notice",
        class="mc-automation-notice",
        attrs=@html.Attrs::build().role("status").tabindex(-1),
        [
          @html.p(message),
          if state.retry is Some(op) && model.can_retry_automation(op) {
            @html.div([
              @html.p(
                match op {
                  SaveFile(save) =>
                    save.draft.workflow.to_string() + " · " + save.draft.file
                  Control(input) =>
                    input.project.to_string() +
                    " · " +
                    input.run.to_string() +
                    " · " +
                    input.rule.text +
                    " · " +
                    input.revision.to_string()
                  _ => ""
                },
              ),
              automation_button(
                emit,
                "Retry same request",
                Retry,
                disabled=busy || !(model.connection is Connected),
              ),
            ])
          } else {
            @html.nothing
          },
        ],
      ),
    )
  }
  if !(model.connection is Connected) {
    content.push(@html.p("Reconnect to refresh rules and check permissions."))
  } else if busy {
    content.push(
      @html.p(
        attrs=@html.Attrs::build().role("status"),
        "Waiting for confirmation from the server…",
      ),
    )
  } else if !state.suspended && state.draft is Some(form) {
    if workspace == Some(form.workspace) {
      content.push(automation_form(form, emit))
      if state.comparison is Some(diff) {
        content.push(automation_comparison(diff, emit))
      }
    } else {
      content.push(
        @html.div(class="mc-automation-notice", [
          @html.p(
            "An unsaved draft belongs to another workspace. Return there to continue editing.",
          ),
          automation_button(emit, "Discard draft", Discard),
        ]),
      )
    }
  } else {
    if workspace is None {
      content.push(@html.p("Select a workspace to create or edit rules."))
    }
    let groups = []
    for project in model.projects.unwrap_or([]) {
      let rows = state.rows
        .iter()
        .filter(e => e.project == project.id && e.detail is Definition(_))
        .collect()
      let loading = state.pending
        .iter()
        .any(p => p.1 is Inspect(req) && req.project == project.id)
      let error = state.errors.iter().find_first(err => err.0 == project.id)
      let rules = []
      for entry in rows {
        guard entry.detail is Definition(d) else { continue }
        let selected = state.selected is Some(other) &&
          other.project == entry.project &&
          other.run == entry.run &&
          other.rule == entry.rule
        let status = if d.paused { "Paused" } else { "Pinned" }
        rules.push(
          @html.button(
            type_="button",
            class=if selected {
              "mc-automation-rule is-selected"
            } else {
              "mc-automation-rule"
            },
            on_click=emit(Automation(Select(entry))),
            [
              @html.span(class="mc-automation-name", entry.rule.text),
              ..match d.overview {
                Some(info) => automation_summary(info)
                None => []
              },
              @html.span(
                "\{d.workflow.to_string()} · \{entry.run.to_string()} · \{status}",
              ),
              @html.span(
                class="mc-automation-revision",
                entry.revision.to_string(),
              ),
            ],
          ),
        )
      }
      if error is Some((_, reason)) {
        rules.push(
          @html.p(
            class="mc-automation-notice",
            "Some automation information is unavailable. \{reason}",
          ),
        )
      } else if loading {
        rules.push(@html.p("Loading rules…"))
      } else if rows.is_empty() {
        rules.push(
          @html.p(
            "No active rules. Open a workspace and choose New rule to propose one.",
          ),
        )
      }
      groups.push(
        @html.div(
          class="mc-automation-group",
          [@html.h3(project.title.to_string()), ..rules],
        ),
      )
    }
    content.push(
      @html.div(class="mc-automation-columns", [
        @html.div(
          class="mc-automation-list",
          [@html.h2("Active runs"), ..groups],
        ),
        if state.selected is Some(row) {
          automation_detail(model, row, emit)
        } else {
          @html.div(class="mc-automation-detail", [
            @html.h2("Rule details"),
            @html.p(
              "Choose a rule to inspect its revision, simulate the current event or review a decision.",
            ),
          ])
        },
      ]),
    )
  }
  @html.div(class="mc-automation", content)
}

///|
fn automation_comparison(
  diff : @app.TriggerDiff,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  @html.div(class="mc-automation-detail", [
    @html.h2(
      id="automation-comparison",
      attrs=@html.Attrs::build().tabindex(-1),
      "Review changes for future runs",
    ),
    @html.p("\{diff.draft.file} · line \{diff.line} · \{diff.rule.text}"),
    @html.div(class="mc-automation-grid", [
      @html.div([
        @html.h3("Current text"),
        @html.pre(
          if diff.removed.is_empty() {
            "New rule"
          } else {
            diff.removed
          },
        ),
      ]),
      @html.div([@html.h3("Proposed text"), @html.pre(diff.inserted)]),
    ]),
    @html.h3("Effective rule after inheritance"),
    @html.pre(diff.effective),
    @html.p(class="mc-automation-revision", diff.revision.to_string()),
    if diff.permitted {
      automation_button(emit, "Save for future runs", Save, primary=true)
    } else {
      @html.p(
        "You can preview this rule. Saving requires permission to edit this layer.",
      )
    },
  ])
}

///|
fn automation_confirmation(
  row : @app.TriggerEntry,
  control : @app.TriggerControl,
  rows : ReadOnlyArray[@app.TriggerEntry],
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let affected = []
  if control is (Pause | Resume) {
    for item in rows {
      if item.project == row.project && item.rule == row.rule {
        match item.detail {
          Definition(d) if !(d.overview is Some({ observation: Inactive, .. })) =>
            affected.push(
              @html.p(
                class="mc-automation-revision",
                item.run.to_string() + " · " + item.revision.to_string(),
              ),
            )
          Activity(a) if a.status == "started" || a.status == "uncertain" =>
            affected.push(
              @html.p(
                class="mc-automation-revision",
                "Already dispatched · " +
                item.run.to_string() +
                " · " +
                a.request.to_string(),
              ),
            )
          _ => ()
        }
      }
    }
  }
  let action = match control {
    Adopt(_, _) => "Adopt the reviewed revision on this run"
    Pause =>
      "Pause all revisions of this rule. Work already dispatched can finish"
    Resume => "Resume all revisions of this rule"
    Grant(expires) =>
      "Pre-authorize this revision until \{expires.to_int64()} Unix ms"
    Revoke(id) => "Revoke grant \{id.to_string()}"
    Approve(id, _) => "Approve request \{id.to_string()}"
    Reject(id, _) => "Reject request \{id.to_string()}"
    Respond(id, answer) =>
      "Respond to \{id.to_string()} with “\{answer.text}”"
  }
  @html.div(class="mc-automation-notice", [
    @html.h3(
      id="automation-confirm",
      attrs=@html.Attrs::build().tabindex(-1),
      "Confirm change",
    ),
    @html.p(action),
    if control is (Pause | Resume) {
      @html.div(
        class="mc-automation-group",
        [
          @html.h3("Affected runs you can inspect"),
          ..affected,
          @html.p(
            "This affects all revisions, including runs you cannot inspect.",
          ),
        ],
      )
    } else {
      @html.nothing
    },
    @html.p("\{row.rule.text} · \{row.run.to_string()}"),
    @html.p(class="mc-automation-revision", row.revision.to_string()),
    @html.div(class="mc-automation-actions", [
      automation_button(emit, "Confirm", Confirm, primary=true),
      automation_button(emit, "Cancel", Cancel),
    ]),
  ])
}
