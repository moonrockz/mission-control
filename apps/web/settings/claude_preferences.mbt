///|
/// The settings page uses typed choices. Labels and opaque profile IDs never
/// enter a client-generated request.
fn claude_settings_tab(
  s : @state.ClaudeSettings,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let send = (e : @state.ClaudeEvent) => emit(ClaudePreference(e))
  let button = (id : String, label : String, event : @state.ClaudeEvent) => {
    @html.button(
      type_="button",
      id~,
      class="mc-issue-button",
      attrs=enabled_attrs(s.pending is None),
      on_click=send(event),
      label,
    )
  }
  let fields = [
    @html.div(class="mc-issue-bar", [
      @html.div([@html.small("Settings / Application"), @html.h1("Claude Code")]),
      @html.small(
        "My account · " +
        s.report.map(r => r.host).unwrap_or("Checking host…"),
      ),
    ]),
  ]
  if s.report is Some(report) {
    let base = account_label(report)
    let custom = report.override_method is Some(_)
    let effective = report.override_method.map(claude_label).unwrap_or(base)
    let status = match report.usage {
      None => "Not configured"
      Some(_) if !report.available => "Unavailable"
      Some(_) if report.guided => "Guided handoff"
      Some(_) if !s.inspected => "Not checked"
      Some(ApiKey) => "Key detected"
      Some(_) => "Configured locally"
    }
    fields.push(
      @html.section(class="mc-issue-card", [
        @html.small("Account default"),
        @html.div(class="mc-issue-bar", [
          @html.div(class="mc-issue-actions", [
            @assets.decorative_icon(Terminal),
            @html.div([
              @html.h2(base),
              @html.p(
                if report.account_default is None {
                  "Inherited Claude Code configuration"
                } else {
                  "Claude Code"
                },
              ),
            ]),
          ]),
          if s.editor is None {
            button("mc-claude-default", "Change default", Edit(Account))
          } else {
            @html.nothing
          },
        ]),
        @html.div(class="mc-issue-bar mc-issue-source", [
          @html.small(connection_detail(report.account_default)),
          if custom {
            @html.strong(
              match s.account_check {
                None => "Not checked"
                Some({ available: false, .. }) => "Unavailable"
                Some({ guided: true, .. }) => "Guided handoff"
                Some(_) => "Configured locally"
              },
            )
          } else {
            @html.strong(
              class=if report.available {
                "mc-pill-good"
              } else {
                "mc-pill-warn"
              },
              status,
            )
          },
        ]),
        if s.editor is Some(Account) {
          connection_editor(s, report, true, send)
        } else {
          @html.nothing
        },
      ]),
    )
    fields.push(
      @html.section(class="mc-issue-card", [
        @html.h2("Used by"),
        @html.div(class="mc-issue-bar", [
          @html.b("Agents & Studio"),
          @html.span([@html.text(base), @html.small(" · Account default")]),
        ]),
        @html.div(class="mc-issue-source mc-issue-bar", [
          @html.div([
            @html.b("AI assistance"),
            @html.p("Setup and issue workflows"),
          ]),
          @html.span([
            @html.text(effective),
            @html.small(
              if custom {
                " · Override"
              } else {
                " · Account default"
              },
            ),
          ]),
        ]),
        if !report.available || custom {
          @html.div(
            class=if report.available {
              "mc-issue-note"
            } else {
              "mc-issue-warning"
            },
            [@html.b("Assistance · " + status), @html.p(report.notice)],
          )
        } else {
          @html.nothing
        },
        match s.editor {
          None =>
            @html.div(class="mc-issue-bar", [
              button(
                "mc-claude-override",
                if custom {
                  "Edit override"
                } else {
                  "Use a different connection for assistance"
                },
                Edit(Assistance),
              ),
              if custom {
                button("mc-claude-restore", "Use account default", Restore)
              } else {
                @html.nothing
              },
            ])
          Some(Assistance) => connection_editor(s, report, false, send)
          _ => @html.nothing
        },
      ]),
    )
    fields.push(
      @html.details(class="mc-claude-details", [
        @html.summary("Connection details"),
        @html.div(class="mc-issue-note", [
          @html.b("Account default · " + base),
          @html.p(connection_detail(report.account_default)),
          if s.account_check is Some(checked) {
            @html.p(checked.notice)
          } else {
            @html.nothing
          },
          if custom && report.account_default is Some(_) && s.editor is None {
            button(
              "mc-claude-default-check",
              "Check account default",
              CheckDefault,
            )
          } else {
            @html.nothing
          },
          @html.div(class="mc-issue-source", [
            @html.b("Assistance · " + effective),
            @html.p(report.notice),
            match report.usage {
              Some(Subscription) =>
                @html.p([
                  @html.text("Run "),
                  @html.code("claude auth status --text"),
                  @html.text(
                    " in the same terminal. Sign in there and resolve conflicting API keys before use. A key can take precedence.",
                  ),
                ])
              Some(ApiKey) =>
                @html.p(
                  "Check the server environment and Claude Console for credits and spend limits. A configured key does not prove validity, available credits or a charge.",
                )
              _ =>
                @html.p(
                  "Confirm the provider, region, model and access with your administrator in the same environment. External permissions and billing are unverified.",
                )
            },
            @html.p(
              "Windows and WSL use separate settings. Never paste credentials here.",
            ),
            @html.p(
              "Each feature keeps its own permissions. Existing sessions stay on their original connection.",
            ),
          ]),
          if report.usage is Some(_) && s.editor is None {
            @html.div(class="mc-issue-bar", [
              button("mc-claude-check", "Check configuration", Check),
              @html.small("Local check only"),
            ])
          } else {
            @html.nothing
          },
        ]),
      ]),
    )
  }
  if s.pending is Some(_) {
    fields.push(
      @html.p(
        attrs=@html.Attrs::build().role("status"),
        "Checking preferences…",
      ),
    )
  }
  if s.problem is Some(reason) {
    fields.push(@html.p(attrs=@html.Attrs::build().role("alert"), reason))
    fields.push(button("mc-claude-reload", "Reload preferences", Read))
  }
  fields.push(
    @html.p(attrs=@html.Attrs::build().role("status"), s.status.unwrap_or("")),
  )
  if s.editor is None {
    fields.push(claude_diagnostic(s.diagnostic, send))
  }
  @html.div(class="mc-issue mc-claude", fields)
}

///|
fn connection_editor(
  s : @state.ClaudeSettings,
  report : @app.ClaudePreferences,
  account : Bool,
  send : (@state.ClaudeEvent) -> @cmd.Cmd,
) -> @html.Html {
  let detail = if account || s.checked is Some(_) {
    s.checked
  } else {
    report.account_default
  }
  let impact = if !account {
    "Setup and issue assistance only"
  } else if report.override_method is None {
    "New Agents, Studio and assistance requests"
  } else {
    "New Agents and Studio requests"
  }
  let save = if account {
    "Save default"
  } else if s.checked is None {
    "Restore default"
  } else {
    "Save override"
  }
  @html.div(class="mc-issue-source", [
    @html.label(class="mc-issue-field", [
      @html.text(
        if account {
          "Default connection"
        } else {
          "Assistance connection"
        },
      ),
      @html.select(
        id="mc-claude-first",
        on_change=value => {
          match value {
            "existing" => send(Choose(Some(ExistingConnection)))
            "api-key" => send(Choose(Some(ApiKey)))
            "subscription" => send(Choose(Some(Subscription)))
            _ => send(Choose(None))
          }
        },
        [
          @html.option(
            value="inherit",
            selected=s.checked is None,
            if account {
              "Inherited Claude Code configuration"
            } else {
              "Account default · " + account_label(report)
            },
          ),
          @html.option(
            value="existing",
            selected=s.checked is Some(ExistingConnection),
            "Use existing Claude Code connection",
          ),
          @html.option(
            value="api-key",
            selected=s.checked is Some(ApiKey),
            claude_label(ApiKey),
          ),
          @html.option(
            value="subscription",
            selected=s.checked is Some(Subscription),
            claude_label(Subscription),
          ),
        ],
      ),
    ]),
    @html.div(class="mc-issue-note", [
      @html.b(impact),
      @html.p(connection_detail(detail)),
    ]),
    @html.div(class="mc-issue-bar", [
      @html.button(
        type_="button",
        class="mc-issue-button",
        disabled=s.pending is Some(_),
        on_click=send(Cancel),
        "Cancel",
      ),
      @html.button(
        type_="button",
        class="mc-issue-button mc-issue-primary",
        disabled=!s.can_save(),
        on_click=send(Save),
        save,
      ),
    ]),
  ])
}

///|
fn account_label(report : @app.ClaudePreferences) -> String {
  report.account_default.map(claude_label).unwrap_or("Trusted Claude Code")
}

///|
fn claude_label(value : @app.ClaudeMethod) -> String {
  match value {
    ApiKey => "Anthropic API key"
    Subscription => "Claude subscription"
    ExistingConnection => "Existing Claude Code connection"
  }
}

///|
fn connection_detail(value : @app.ClaudeMethod?) -> String {
  match value {
    Some(ApiKey) => "API billing · Credits or charges may apply."
    Some(Subscription) =>
      "External session · Assist uses a guided handoff. Permissions and billing are unverified."
    Some(ExistingConnection) =>
      "Confirm the provider, region and model with your administrator. Assist may require a guided handoff."
    None => "Use the original trusted configuration on this host."
  }
}

///|
fn claude_diagnostic(
  diagnostic : @state.ConnectionDiagnostic?,
  send : (@state.ClaudeEvent) -> @cmd.Cmd,
) -> @html.Html {
  guard diagnostic is Some(d) else {
    return @html.button(
      id="mc-review-diagnostics",
      type_="button",
      class="mc-issue-button",
      on_click=send(Diagnose(Configuration, Unavailable)),
      "Review diagnostics",
    )
  }
  let steps : Array[(@app.ClaudeStage, String)] = [
    (Configuration, "Configuration"),
    (AgentFirstTurn, "First agent request"),
    (AgentFollowup, "Agent follow-up"),
    (AssistSetup, "Assist setup"),
    (IssueAssistance, "Issue assistance"),
    (GuidedHandoff, "Guided handoff"),
  ]
  let reasons : Array[(@app.ClaudeReason, String)] = [
    (Unavailable, "Unavailable"),
    (Refused, "Refused"),
    (Cancelled, "Cancelled"),
    (TimedOut, "Timed out"),
    (InvalidResponse, "Invalid response"),
    (Other, "Other"),
  ]
  @html.div(class="mc-issue-source", [
    @html.h3("Review diagnostics"),
    @html.p(
      "Choose what happened to generate a new summary. Remove sensitive details before copying the text into Add feedback. Nothing is sent automatically.",
    ),
    @html.div(class="mc-issue-inline", [
      @html.label(class="mc-issue-field", [
        @html.text("Stage"),
        @html.select(
          id="mc-claude-stage",
          on_change=label => {
            send(
              Diagnose(
                steps
                .iter()
                .find_first(step => step.1 == label)
                .map(step => step.0)
                .unwrap_or(d.stage),
                d.reason,
              ),
            )
          },
          steps.map(step => {
            @html.option(value=step.1, selected=step.0 == d.stage, step.1)
          }),
        ),
      ]),
      @html.label(class="mc-issue-field", [
        @html.text("Observed"),
        @html.select(
          on_change=label => {
            send(
              Diagnose(
                d.stage,
                reasons
                .iter()
                .find_first(r => r.1 == label)
                .map(r => r.0)
                .unwrap_or(d.reason),
              ),
            )
          },
          reasons.map(r => {
            @html.option(value=r.1, selected=r.0 == d.reason, r.1)
          }),
        ),
      ]),
    ]),
    @html.label(class="mc-issue-field", [
      @html.text("Diagnostic summary"),
      @html.textarea(
        value=d.text,
        rows=7,
        on_input=text => send(EditSummary(text)),
        @html.nothing,
      ),
    ]),
    @html.button(
      type_="button",
      class="mc-issue-button",
      on_click=send(Discard),
      "Discard summary",
    ),
  ])
}
