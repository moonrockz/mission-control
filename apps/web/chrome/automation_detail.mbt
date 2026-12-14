///|
fn automation_detail(
  model : Model,
  row : @app.TriggerEntry,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let state = model.automation
  guard row.detail is Definition(d) &&
    (d.overview is Some(_) || d.definition is Some(_)) else {
    return @html.div(class="mc-automation-detail", [
      @html.h2(
        id="automation-detail",
        attrs=@html.Attrs::build().tabindex(-1),
        row.rule.text,
      ),
      @html.p(
        attrs=@html.Attrs::build().role("status"),
        "Reading the current rule…",
      ),
    ])
  }
  let panels : Array[@html.Html] = [
    @html.h2(
      id="automation-detail",
      attrs=@html.Attrs::build().tabindex(-1),
      row.rule.text,
    ),
    @html.p("\{d.workflow.to_string()} · \{row.run.to_string()}"),
    @html.p(class="mc-automation-revision", row.revision.to_string()),
  ]
  let rights = d.overview.map(info => info.permissions)
  if d.overview is Some(info) {
    panels.push(
      @html.div(class="mc-automation-group", automation_summary(info)),
    )
  }
  if d.definition is Some(text) {
    panels.push(@html.pre(text))
    panels.push(
      @html.div(class="mc-automation-actions", [
        automation_button(
          emit,
          "Simulate current event",
          Simulate,
          disabled=!(rights is Some({ evaluate: true, .. })),
          primary=true,
        ),
        if !(rights is Some({ edit: true, .. })) {
          @html.p("Editing requires project and rule access.")
        } else if model.active_workspace_ref() is Some(ws) &&
          ws.project == row.project {
          automation_button(emit, "Edit rule", Edit)
        } else {
          @html.p("Open this project's workspace to edit the rule.")
        },
        if d.paused {
          automation_button(
            emit,
            "Resume all revisions",
            Prepare(row, Resume),
            disabled=!(rights is Some({ can_resume: true, .. })),
          )
        } else {
          automation_button(
            emit,
            "Pause all revisions",
            Prepare(row, Pause),
            disabled=!(rights is Some({ pause: true, .. })),
          )
        },
      ]),
    )
  }
  if d.definition is Some(_) && rights is Some({ evaluate: true, .. }) {
    panels.push(automation_sample(state.sample, emit))
  }
  if state.simulation is Some(result) {
    let missing = result.missing
      .iter()
      .map(key => key.text)
      .collect()
      .join(", ")
    panels.push(
      @html.div(class="mc-automation-group", [
        @html.h3("Simulation · no work dispatched"),
        @html.p(state.simulated_event.unwrap_or("Current observation")),
        @html.p(
          if result.matches {
            "Current event matches the source."
          } else {
            "Current event does not match the source."
          },
        ),
        @html.p("Conditions · \{result.conditions}"),
        @html.p("Proposed action · \{result.operation.text}"),
        @html.p("Policy · \{result.policy}"),
        @html.p(
          "Required permissions · " +
          result.rights.iter().map(r => r.text).collect().join(", "),
        ),
        if result.paused {
          @html.p("Paused")
        } else {
          @html.nothing
        },
        if !missing.is_empty() {
          @html.p("Missing permissions · \{missing}")
        } else {
          @html.nothing
        },
      ]),
    )
  }
  let history = []
  let decisions = []
  for item in state.rows {
    if item.project != row.project ||
      item.run != row.run ||
      item.rule != row.rule {
      continue
    }
    match item.detail {
      Activity(a) =>
        history.push(
          @html.div(class="mc-automation-event", [
            @html.span(class="mc-automation-name", a.status),
            @html.span(a.reason.unwrap_or("")),
            automation_evidence(model, item, a, emit),
            @html.span(class="mc-automation-revision", a.request.to_string()),
            if a.answer is Some(answer) {
              @html.p(answer.text)
            } else {
              @html.nothing
            },
          ]),
        )
      Approval(a) =>
        decisions.push(
          @html.div(class="mc-automation-group", [
            @html.h3("Approval requested · \{a.operation.text}"),
            @html.p(
              "Request \{a.request.to_string()} · expires \{a.expires.to_int64()} Unix ms",
            ),
            @html.p(
              "Worker \{a.worker.to_string()} · destination \{a.destination.to_string()}",
            ),
            @html.div(class="mc-automation-actions", [
              automation_button(
                emit,
                "Approve",
                Prepare(item, Approve(a.request, a.review)),
              ),
              automation_button(
                emit,
                "Reject",
                Prepare(item, Reject(a.request, a.review)),
              ),
            ]),
          ]),
        )
      Action(a) => {
        let value = if state.answering == Some(a.request) {
          state.answer
        } else {
          ""
        }
        decisions.push(
          @html.div(class="mc-automation-group", [
            @html.h3(if a.question { "Owner question" } else { "Action item" }),
            @html.p(a.text),
            automation_text(
              emit,
              "automation-response-\{decisions.length()}",
              "Your response",
              value,
              "",
              v => Answer(a.request, v),
            ),
            automation_button(
              emit,
              "Review response",
              Respond(item),
              disabled=value.trim().is_empty(),
            ),
          ]),
        )
      }
      _ => ()
    }
  }
  panels.push(
    @html.div(
      class="mc-automation-group",
      [
        @html.h3("History"),
        if !(rights is Some({ history: true, .. })) {
          @html.p("History restricted. Ask the project owner for audit access.")
        } else if history.is_empty() {
          @html.p("No visible outcomes yet.")
        } else {
          @html.div(history)
        },
        ..decisions,
      ],
    ),
  )
  if rights is Some({ adopt: true, .. }) {
    panels.push(
      @html.div(class="mc-automation-group", [
        @html.h3("Adopt a saved revision"),
        @html.p(
          "Only this run will change. Compare the active rule with the saved revision before confirming.",
        ),
        automation_text(
          emit,
          "automation-revision",
          "Saved revision",
          state.revision,
          "sha256:…",
          v => Revision(v),
        ),
        automation_button(
          emit,
          "Review impact",
          PreviewAdoption,
          disabled=state.revision.is_empty(),
        ),
      ]),
    )
    if state.impact is Some(impact) {
      panels.push(
        @html.div(
          class="mc-automation-group",
          [
            @html.h3("Active rule"),
            @html.pre(impact.previous),
            @html.h3("Saved rule"),
            @html.pre(impact.definition),
            @html.p(
              "Requests that will become obsolete · \{impact.obsolete.length()}",
            ),
            ..[
              for id in impact.obsolete => @html.p(id.to_string())
            ],
            @html.p("Already underway · \{impact.in_flight.length()}"),
            ..[
              for id in impact.in_flight => @html.p(id.to_string())
            ],
            if impact.permitted {
              automation_button(
                emit,
                "Adopt on this run",
                Prepare(row, Adopt(impact.review, impact.issued)),
              )
            } else {
              @html.p("You do not have permission to adopt this revision.")
            },
          ],
        ),
      )
    }
  } else {
    panels.push(
      @html.p(
        "Adoption requires audit and adoption access to this rule and run.",
      ),
    )
  }
  if rights is Some({ delegate: true, .. }) {
    let grants = []
    for grant in state.grants {
      let (key, reference) = grant
      if key.project == row.project &&
        key.run == row.run &&
        key.rule == row.rule &&
        key.revision == row.revision {
        grants.push(
          @html.div(class="mc-automation-field", [
            @html.span(class="mc-automation-revision", reference.to_string()),
            automation_button(
              emit,
              "Use grant",
              GrantId(reference.to_string()),
              disabled=state.writing(),
            ),
          ]),
        )
      }
    }
    panels.push(
      @html.div(
        class="mc-automation-group",
        [
          @html.h3("Pre-authorization"),
          @html.p(
            "The server checks current owner permissions again when work is dispatched.",
          ),
          automation_text(
            emit,
            "automation-expiration",
            "Expiry in Unix milliseconds",
            state.expiration,
            "",
            v => Expiration(v),
          ),
          automation_button(
            emit,
            "Review grant",
            Preauthorize,
            disabled=state.expiration.is_empty() ||
              !(d.overview is Some({ effective: Some("approval_required"), .. })),
          ),
          ..grants,
          automation_text(
            emit,
            "automation-grant",
            "Grant reference",
            state.grant_id,
            "",
            v => GrantId(v),
          ),
          automation_button(
            emit,
            "Review revocation",
            Revoke,
            disabled=state.grant_id.is_empty(),
          ),
        ],
      ),
    )
  } else {
    panels.push(
      @html.p(
        "Only the owner with delegation access can grant or revoke pre-authorization.",
      ),
    )
  }
  if state.confirmation is Some((subject, control)) {
    panels.push(automation_confirmation(subject, control, state.rows, emit))
  }
  @html.div(class="mc-automation-detail", panels)
}
