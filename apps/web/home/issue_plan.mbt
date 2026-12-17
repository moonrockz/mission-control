///|
using @state {type IssuePlan, type IssueEvent, type IssueField, type IssuePage}

///|
/// Both the Today header and Plan open the same workspace-scoped editor.
pub fn track_issue(model : Model, emit : @cmd.Emit[Msg]) -> @html.Html {
  if model.demo_project() is Some(_) {
    return @html.nothing
  }
  let choices = model.issue_workspaces()
  let target = match model.active_workspace_ref() {
    Some(ws) if choices.iter().any(w => w.0 == ws) => ws
    _ =>
      match choices.get(0) {
        Some((ws, _)) => ws
        None => return @html.nothing
      }
  }
  @rui.button(
    id="mc-track-issue",
    variant=Outline,
    size=Sm,
    disabled=model.home_scope_locked(),
    on_click=emit(IssuePlan(Start(target))),
    @html.fragment([
      @assets.decorative_icon(Plus, size=Sm),
      @html.text("Track issue"),
    ]),
  )
}

///|
fn issue_label(issue : @app.IssueSnapshot) -> String {
  match issue.url.split("/").map(s => s.to_owned()).to_array() {
    [_, _, _, owner, repo, "issues", number] => "\{owner}/\{repo} #\{number}"
    ["orbit:", "", owner, repo, "issues", number] =>
      "\{owner}/\{repo} #\{number}"
    _ => issue.url
  }
}

///|
fn observation(at : @app.UnixMillis) -> String {
  let date = @time.PlainDate::from_unix_day(at.to_int64() / 86400000L) catch {
    _ => return "Unknown observation time"
  }
  "Observed \{date.to_string()} · \{@state.clock_text(at, @state.UtcOffset::utc())} UTC"
}

///|
fn issue_button(
  label : String,
  click : @cmd.Cmd,
  primary~ : Bool = false,
) -> @html.Html {
  @html.button(
    type_="button",
    class=if primary {
      "mc-issue-button mc-issue-primary"
    } else {
      "mc-issue-button"
    },
    on_click=click,
    [
      @html.text(label),
      if primary {
        @assets.decorative_icon(ChevronRight, size=Sm)
      } else {
        @html.nothing
      },
    ],
  )
}

///|
fn issue_decision(d : @app.IssueDecision) -> String {
  match d {
    Related => "Find related work"
    Draft => "Draft with AI"
    Scope => "Check scope"
    ExplainChanges => "Explain changes"
    ExplainChecks => "Explain checks"
    NextAction => "What needs me?"
  }
}

///|
fn issue_ai(d : @app.IssueDecision, click : @cmd.Cmd) -> @html.Html {
  @html.button(
    type_="button",
    id="mc-issue-assist",
    class="mc-issue-button mc-issue-ai",
    on_click=click,
    [@assets.decorative_icon(Bot), @html.text(issue_decision(d))],
  )
}

///|
fn issue_field(
  label : String,
  field : IssueField,
  value : String,
  send : (IssueEvent) -> @cmd.Cmd,
  lines~ : Int32 = 1,
) -> @html.Html {
  @html.label(class="mc-issue-field", [
    @html.text(label),
    if lines > 1 {
      @html.textarea(
        value~,
        rows=lines,
        on_input=v => send(Edit(field, v)),
        @html.nothing,
      )
    } else {
      @html.input(
        value~,
        input_type=if field is Url { Url } else { Text },
        auto_complete="off",
        on_input=v => send(Edit(field, v)),
      )
    },
  ])
}

///|
fn issue_picker(
  label : String,
  field : IssueField,
  values : ReadOnlyArray[String],
  selected : String,
  send : (IssueEvent) -> @cmd.Cmd,
) -> @html.Html {
  @html.label(class="mc-issue-field", [
    @html.text(label),
    @html.select(
      on_change=v => send(Edit(field, v)),
      values
      .iter()
      .map(v => @html.option(value=v, selected=v == selected, v))
      .collect(),
    ),
  ])
}

///|
fn issue_group(
  choices : Array[(String, Bool, @cmd.Cmd)],
  label : String,
) -> @html.Html {
  @html.div(
    class="mc-issue-actions",
    attrs=@html.Attrs::build().role("group").aria_label(label),
    choices.map(c => {
      @html.button(
        type_="button",
        class="mc-issue-button",
        attrs=@html.Attrs::build().aria_pressed(c.1.to_string()),
        on_click=c.2,
        c.0,
      )
    }),
  )
}

///|
fn issue_panel(
  model : Model,
  saved : @state.SavedIssue,
  assignment : @state.HomeWorkItem?,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let assigned = assignment is Some(_)
  let row = saved.row
  let issue = saved.issue
  let (status, detail, action, page) : (String, String, String, IssuePage) = if row.pending {
    ("Interrupted", "Retry the reserved proposal.", "Retry proposal", Proposal)
  } else if row.drift {
    (
      "Out of sync",
      "The proposal changed after import.",
      "Compare versions",
      Compare,
    )
  } else if row.work.delivery is Some(delivery) {
    if model.demo_project() is Some(_) {
      (
        delivery.outcome,
        assignment.map(hw => hw.item.summary).unwrap_or(row.purpose),
        "View delivery",
        Evidence,
      )
    } else if delivery.verification == "verified" {
      (
        "Verified",
        "Required checks passed on the merged revision.",
        "View evidence",
        Evidence,
      )
    } else if delivery.merge is Some(_) {
      (
        "Evidence missing",
        "The merge still needs check results on its revision.",
        "Verify delivery",
        Evidence,
      )
    } else {
      ("Delivery", "No merge has been recorded.", "View delivery", Evidence)
    }
  } else if row.product is Some(_) {
    if row.handed_off {
      (
        "Handed off",
        "The reviewed revision has a handoff.",
        "View handoff",
        IntentDraft,
      )
    } else {
      (
        if row.ready {
          "Ready"
        } else {
          "Draft"
        },
        "Check purpose and scope before handoff.",
        "Review product intent",
        IntentDraft,
      )
    }
  } else if row.slug is Some(_) {
    (
      "Proposal",
      "The proposal has no linked Product Intent.",
      "Import to Knowledge",
      IntentDraft,
    )
  } else {
    (
      "Tracked",
      "Decide whether this issue needs an OpenSpec change.",
      "Choose a change",
      Proposal,
    )
  }
  let node = (
    icon : @assets.Icon,
    name : String,
    value : String,
    page : IssuePage,
  ) => {
    @html.button(
      type_="button",
      class="mc-today-resource",
      attrs=@ui.enabled_attrs(!model.home_scope_locked()),
      on_click=emit(IssuePlan(Visit(saved, page))),
      [
        @assets.decorative_icon(icon),
        @html.span(class="mc-today-lines", [
          @html.span(class="mc-today-subtitle", name),
          @html.strong(value),
        ]),
        @assets.decorative_icon(ChevronRight, size=Sm),
      ],
    )
  }
  let chain = [
    node(
      Repo,
      if model.demo_project() is Some(_) {
        "Sample issue"
      } else {
        "GitHub issue"
      },
      "\{issue_label(issue)} · \{issue.state}",
      Intake,
    ),
  ]
  if row.slug is Some(slug) {
    chain.push(
      node(
        Target,
        "OpenSpec · \{row.tasks_done}/\{row.tasks_total} tasks",
        slug,
        Proposal,
      ),
    )
  }
  if row.work.promotion is Some(promoted) {
    chain.push(
      node(
        BookOpen,
        "Knowledge · " + revision_label(row),
        promoted.path,
        IntentDraft,
      ),
    )
  }
  if row.work.delivery is Some(delivery) {
    chain.push(
      node(
        Branch,
        "Delivery · " + delivery.outcome,
        row.pull_request.unwrap_or("No pull request") +
        " · " +
        delivery.verification,
        Evidence,
      ),
    )
  }
  @html.section(
    id=@state.FocusTarget::TodayDetail.id(),
    class="mc-today-focus-card",
    attrs=@html.Attrs::build().aria_label("Focused work").tabindex(-1),
    [
      @html.div(class="mc-today-focus-head", [
        @html.span(class="mc-today-status", status),
        @html.small(
          if assigned {
            "Assigned to you"
          } else {
            "Following privately"
          },
        ),
      ]),
      @html.h2(attrs=@html.Attrs::build().aria_live("polite"), issue.title),
      @html.p(detail),
      if model.demo_project() is Some(_) {
        @html.button(
          type_="button",
          class="mc-today-primary",
          attrs=@ui.enabled_attrs(!model.home_scope_locked()),
          on_click=emit(ActionChosen(SetHomeView(MyReviews))),
          "Open sample review",
        )
      } else {
        @html.nothing
      },
      @html.div(class="mc-today-path", chain),
      @html.p(observation(row.work.observed_at)),
      if assignment is Some(hw) {
        @html.details([
          @html.summary("Assignment details"),
          work_details(model, hw, emit),
        ])
      } else {
        @html.nothing
      },
      if row.notice is Some(reason) {
        @html.p(class="mc-issue-warning", reason)
      } else {
        @html.nothing
      },
      if model.demo_project() is Some(_) {
        @html.nothing
      } else {
        @html.fragment([
          @html.button(
            type_="button",
            class="mc-today-primary",
            attrs=@ui.enabled_attrs(!model.home_scope_locked()),
            on_click=emit(IssuePlan(Visit(saved, page))),
            if assigned {
              action
            } else {
              "View linked work"
            },
          ),
          @html.div(class="mc-issue-actions", [
            issue_ai(NextAction, emit(IssuePlan(VisitAssist(saved)))),
            if row.followed {
              issue_button(
                "Manage following",
                emit(IssuePlan(Visit(saved, Intake))),
              )
            } else {
              @html.nothing
            },
          ]),
        ])
      },
    ],
  )
}

///|
fn revision_label(row : @app.IssuePlanRow) -> String {
  let status = if row.ready { "Ready" } else { "Draft" }
  if !row.reviewed {
    return status + " · awaiting review"
  }
  match row.work.promotion.bind(p => p.current_revision) {
    Some(n) => "\{status} · r\{n}"
    None => status
  }
}

///|
fn issue_intake(
  model : Model,
  p : IssuePlan,
  send : (IssueEvent) -> @cmd.Cmd,
) -> Array[@html.Html] {
  if model.demo_project() is Some(_) && p.row is Some(row) {
    return [
      @html.h2(row.work.source.title()),
      @html.p(row.purpose),
      @html.p("Local sample. GitHub actions are unavailable."),
      issue_button("Open linked change", send(Page(Proposal)), primary=true),
    ]
  }
  let choices = model.issue_workspaces()
  let fields = [
    @html.label(class="mc-issue-field", [
      @html.text("Workspace"),
      @html.select(
        on_change=value => {
          for idx, option in choices {
            if idx.to_string() == value {
              return send(Start(option.0))
            }
          }
          @cmd.none
        },
        choices.mapi((idx, w) => {
          @html.option(value=idx.to_string(), selected=w.0 == p.target, w.1)
        }),
      ),
    ]),
    @html.div(class="mc-issue-inline", [
      issue_field("Issue URL", Url, p.url, send),
      issue_button("Inspect issue", send(Inspect)),
    ]),
  ]
  if model.issues.problem(p.target) is Some(reason) {
    fields.push(@html.p(class="mc-issue-warning", reason))
  }
  guard p.row is Some(row) && row.work.source is Issue(issue) else {
    for saved in model.issues.saved_for(p.target.project) {
      if saved.target == p.target {
        fields.push(
          issue_button(
            issue_label(saved.issue) + " · " + saved.issue.title,
            send(Visit(saved, Intake)),
          ),
        )
      }
    }
    return fields
  }
  fields.push(
    @html.div(class="mc-issue-bar", [
      @html.a(
        href=issue.url,
        rel="noopener noreferrer",
        target=Blank,
        escape=true,
        issue_label(issue),
      ),
      @html.strong(issue.state),
    ]),
  )
  fields.push(@html.h2(issue.title))
  fields.push(@html.p(observation(row.work.observed_at)))
  if row.work.id is Some(_) {
    fields.push(
      @html.p(
        class="mc-issue-note",
        "Already tracked in this workspace. Following is private and creates no assignment.",
      ),
    )
    fields.push(
      @html.div(class="mc-issue-actions", [
        issue_button(
          if row.followed {
            "Stop following"
          } else {
            "Follow privately on Today"
          },
          send(Follow(!row.followed)),
        ),
        if row.slug is None {
          issue_ai(Related, send(Assist(Related)))
        } else {
          @html.nothing
        },
        issue_button(
          if row.pending {
            "Retry proposal"
          } else if row.slug is Some(_) {
            "Open linked change"
          } else {
            "Choose OpenSpec change"
          },
          send(Page(Proposal)),
          primary=true,
        ),
      ]),
    )
  } else {
    fields.push(
      @html.p(
        class="mc-issue-note",
        "Track the title, state and source privately. GitHub stays unchanged.",
      ),
    )
    fields.push(
      @html.div(class="mc-issue-bar", [
        issue_button("Track only", send(Track(Intake))),
        issue_button("Track & continue", send(Track(Proposal)), primary=true),
      ]),
    )
  }
  fields
}

///|
/// Render the selected issue in Plan, Knowledge or Delivery.
pub fn issue_view(
  model : Model,
  p : IssuePlan,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let send = (event : IssueEvent) => emit(IssuePlan(event))
  let title = if p.assist.decision() is Some(d) {
    issue_decision(d)
  } else if p.preview is Some(_) {
    "Review before saving"
  } else {
    match p.page {
      Intake =>
        if model.demo_project() is Some(_) {
          "Sample issue"
        } else {
          "Track a GitHub issue"
        }
      Proposal =>
        if p.row.bind(r => r.slug) is Some(_) {
          "OpenSpec change"
        } else {
          "Connect an OpenSpec change"
        }
      IntentDraft =>
        if p.row.bind(r => r.product) is Some(_) {
          "Product intent"
        } else {
          "Import into Knowledge"
        }
      Compare => "Review changes"
      Evidence => "Delivery evidence"
    }
  }
  let fields = if p.pending is Some(_) {
    [
      @html.p(
        attrs=@html.Attrs::build().role("status"),
        "Checking with Mission Control…",
      ),
      if !(p.assist is Closed) {
        issue_button("Cancel", send(EndAssist))
      } else {
        @html.nothing
      },
    ]
  } else if p.retry is Some(_) {
    [
      @html.p("Your edits stay in this tab. Check access to reopen this issue."),
      issue_button("Retry access", send(Refresh), primary=true),
    ]
  } else if !(p.assist is Closed) {
    issue_assist_fields(p, send)
  } else if p.preview is Some(preview) {
    let action = match preview.edit {
      CreateProposal(_) => "Create draft"
      Link(_) => "Link change"
      Import(_) => "Create KB draft & link"
      Reconcile(_) => "Update KB draft"
      Review(_) => "Request handoff review"
      MarkReady(_) => "Mark Ready"
      Handoff(_) => "Confirm handoff"
    }
    [
      @html.pre(preview.text),
      @html.div(class="mc-issue-bar", [
        issue_button("Back to edit", send(Back)),
        issue_button(action, send(Confirm), primary=true),
      ]),
    ]
  } else if p.page is Intake {
    issue_intake(model, p, send)
  } else if p.row is Some(row) {
    issue_record(p, row, send, demo=model.demo_project() is Some(_))
  } else {
    [issue_button("Inspect issue", send(Page(Intake)))]
  }
  @html.div(class="mc-issue-scroll", [
    @html.div(class="mc-issue", [
      @html.div(class="mc-issue-bar", [
        @html.span(class="mc-issue-trail", [
          @assets.decorative_icon(
            if p.page is Evidence {
              Branch
            } else if p.page is (IntentDraft | Compare) {
              BookOpen
            } else {
              Target
            },
          ),
          @html.text(
            match p.page {
              Intake | Proposal => "\{@state.StripItem::Intent.label()} · Plan"
              IntentDraft | Compare => "Knowledge"
              Evidence => "Delivery"
            },
          ),
          @assets.decorative_icon(ChevronRight, size=Sm),
          @html.b(
            model
            .active_workspace_value()
            .map(ws => ws.name.to_string())
            .unwrap_or(""),
          ),
        ]),
        if p.row is Some({ work: { source: Issue(issue), .. }, .. }) &&
          !(p.page is Intake) {
          @html.small(issue_label(issue))
        } else {
          @html.nothing
        },
      ]),
      @html.div(class="mc-issue-bar", [
        @html.h1(
          id="mc-issue-title",
          attrs=@html.Attrs::build().tabindex(-1),
          title,
        ),
        if p.assist is Closed {
          issue_button("Today", send(Today))
        } else {
          issue_button("Continue manually", send(EndAssist))
        },
      ]),
      if p.problem is Some(reason) {
        @html.div(class="mc-issue-warning", [
          @html.p(attrs=@html.Attrs::build().role("alert"), reason),
          if p.assist is Choosing(_) || p.retry is Some(_) {
            issue_button("Open Claude Code settings", send(Preferences))
          } else {
            @html.nothing
          },
        ])
      } else {
        @html.nothing
      },
      if p.notice is Some(note) {
        @html.p(
          class="mc-issue-note",
          attrs=@html.Attrs::build().role("status"),
          note,
        )
      } else {
        @html.nothing
      },
      @html.section(class="mc-issue-card", fields),
      if p.pending is None && p.assist is Closed && p.preview is None {
        @html.div(class="mc-issue-bar", [
          issue_button("Close", send(Leave)),
          if p.row.bind(r => r.work.id) is Some(_) {
            issue_button("Refresh saved version", send(Refresh))
          } else {
            @html.nothing
          },
        ])
      } else {
        @html.nothing
      },
    ]),
  ])
}
