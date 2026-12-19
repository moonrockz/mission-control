// Today keeps a single primary action in the detail panel.

///|
priv struct ActionText {
  icon : @assets.Icon
  source : String
  reference : String
  status : String
  title : String
  subtitle : String
  summary : String
}

///|
fn action_text(model : Model, action : @state.ActionItem) -> ActionText {
  match action {
    ConnectedWork(hw) => {
      let item = hw.item
      let subtitle = hw.resources
        .iter()
        .find_first(r => r.kind is Component)
        .map(r => r.title(model))
        .unwrap_or(hw.project.title.to_string())
      {
        icon: if item.source_kind is GitHub {
          Repo
        } else {
          Target
        },
        source: if hw.project.demo {
          "Sample issue"
        } else {
          item.source_kind.label()
        },
        reference: item.external_id,
        status: item.status.replace_all(old="_", new=" "),
        title: item.title,
        subtitle,
        summary: item.summary,
      }
    }
    TriggerDecision(project, run, row) => {
      let (status, title, summary) = match row.detail {
        Approval(a) =>
          (
            "Approval",
            "Approve " + a.operation.text + "?",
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
            " Unix ms",
          )
        Action(a) =>
          (
            if a.question {
              "Question"
            } else {
              "Action"
            },
            a.text,
            run.name.to_string(),
          )
        Activity({ status: "uncertain", .. }) =>
          (
            "Unconfirmed",
            "Verify the provider receipt before retrying this action.",
            run.name.to_string(),
          )
        _ => ("Review", row.rule.text, run.name.to_string())
      }
      {
        icon: Activity,
        source: "Automation",
        reference: row.rule.text,
        status,
        title,
        subtitle: project.title.to_string(),
        summary,
      }
    }
    ReviewPullRequest(project, pr) =>
      {
        icon: Repo,
        source: "GitHub",
        reference: "\{pr.number}",
        status: "Review",
        title: pr.title,
        subtitle: project.title.to_string(),
        summary: "Review the changes on \{pr.head_branch}.",
      }
    ArchiveRun(project, run) | ReplanRun(project, run) =>
      {
        icon: Branch,
        source: "Delivery",
        reference: run.branch.map(b => b.to_string()).unwrap_or("Base"),
        status: run.health.label(),
        title: run.name.to_string(),
        subtitle: project.title.to_string(),
        summary: if action is ArchiveRun(_, _) {
          "Each task is done, and the change is not archived."
        } else {
          "The requirements or commits after delivery exceed the budget."
        },
      }
    RepairLedger(project, check) => {
      let n = @state.damaged_finding_count(check)
      let title = if n == 1 {
        "1 damaged record needs your decision"
      } else {
        "\{n} damaged records need your decision"
      }
      {
        icon: Warning,
        source: "Private records",
        reference: project.name,
        status: "Damaged",
        title,
        subtitle: "\{project.title}, private records",
        summary: "The work and the results of \{project.title} are unknown until these damaged private records are repaired.",
      }
    }
  }
}

///|
fn status_class(status : String) -> String {
  match status.to_lower() {
    "ready" => "mc-today-status mc-today-ready"
    "blocked" => "mc-today-status mc-today-blocked"
    _ => "mc-today-status"
  }
}

///|
fn action_row(
  text : ActionText,
  key : @state.TodayKey,
  detail : @html.Html?,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let active = detail is Some(_)
  let attrs = @html.Attrs::build()
    .aria_pressed(active.to_string())
    .aria_controls(@state.FocusTarget::TodayDetail.id())
    .data_set("today-id", text.reference)
  if active {
    attrs.id(@state.FocusTarget::TodaySelection.id()) |> ignore
  }
  @html.li(
    class=if active {
      "mc-today-item mc-today-selected"
    } else {
      "mc-today-item"
    },
    [
      @html.button(
        type_="button",
        class="mc-today-item-select",
        attrs~,
        on_click=emit(TodayActionChosen(key)),
        [
          @html.span(class="mc-today-tile", @assets.decorative_icon(text.icon)),
          @html.span(class="mc-today-lines", [
            @html.span(class="mc-today-source", [
              @html.text("\{text.source} · \{text.reference}"),
              @html.span(class=status_class(text.status), [
                @html.span(class="mc-today-dot", @html.nothing),
                @html.text(text.status),
              ]),
            ]),
            @html.strong(text.title),
            @html.span(class="mc-today-subtitle", text.subtitle),
          ]),
          @assets.decorative_icon(
            if active {
              ChevronDown
            } else {
              ChevronRight
            },
            size=Sm,
          ),
        ],
      ),
      detail.unwrap_or(@html.nothing),
    ],
  )
}

///|
fn resource_kind(kind : @state.WorkResourceKind) -> (String, @assets.Icon) {
  match kind {
    Product => ("Product", Package)
    Capability => ("Capability", Target)
    Component => ("Component", Layers)
    Document => ("Document", BookOpen)
  }
}

///|
fn resource_row(
  model : Model,
  resource : @state.WorkResource,
  id : String,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let (kind, icon) = resource_kind(resource.kind)
  let title = resource.title(model)
  let name = if resource.kind is Document {
    "\{kind} · \{title} · \{resource.path}"
  } else {
    "\{kind} · \{title}"
  }
  @html.button(
    type_="button",
    class="mc-today-resource",
    title=resource.path,
    attrs=@html.Attrs::build().aria_label("Open \{name}"),
    on_click=emit(resource.open(id)),
    [
      @assets.decorative_icon(icon),
      @html.span(class="mc-today-lines", [
        @html.span(class="mc-today-subtitle", kind),
        @html.strong(title),
      ]),
      @assets.decorative_icon(ChevronRight, size=Sm),
    ],
  )
}

///|
fn host_action(url : String, id : String, label : String) -> @html.Html {
  @html.a(
    href=url,
    target=Blank,
    escape=true,
    rel="noopener noreferrer",
    class="mc-today-primary",
    attrs=@html.Attrs::build().aria_label("\{label} · \{id}"),
    [@html.text(label), @assets.decorative_icon(ExternalLink, size=Lg)],
  )
}

///|
fn preferred_resource(
  persona : @state.HomePersona,
  hw : @state.HomeWorkItem,
) -> @state.WorkResource? {
  let kind : @state.WorkResourceKind = match persona {
    Engineer => Capability
    ProductOwner | ProductDirector => Product
    Architect => Component
    EngineeringDirector if hw.item.policy is Some(_) => Capability
    EngineeringDirector | EngineeringLead | TeamLead => return None
  }
  hw.resources.iter().find_first(r => r.kind == kind)
}

///|
fn work_details(
  model : Model,
  hw : @state.HomeWorkItem,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let item = hw.item
  let meta : Array[@html.Html] = []
  let preferred = preferred_resource(model.home_persona, hw)
  if item.assignee is Some(name) {
    meta.push(@html.span("Assigned to \{name}"))
  }
  if item.kind.label().to_lower() == "finding" {
    meta.push(@html.span(class="mc-pill-warn", "Finding"))
  }
  if item.read_only {
    meta.push(@html.span(class="mc-pill-warn", "Read-only"))
  }
  if item.activity is Some(activity) {
    meta.push(@html.span(activity))
  }
  if item.revision is Some(revision) {
    meta.push(@html.span("Revision \{revision}"))
  }
  if item.policy is Some(policy) {
    meta.push(
      @html.span(
        class="mc-pill-brand",
        "Policy: \{policy.effective_minimum.title()}",
      ),
    )
    if policy.proposed_minimum is Some(proposed) {
      meta.push(
        @html.span(class="mc-pill-warn", "Proposed: \{proposed.title()}"),
      )
    }
  }
  let repositories = []
  let offer = fn(url : String) {
    if @app.github_work_repository(url) is Some((repo, list)) &&
      !repositories.contains(repo) {
      repositories.push(repo)
      meta.push(
        @rui.button(
          variant=Ghost,
          size=Sm,
          on_click=emit(SetupChanged(RepositoryRead(FromWork(repo, list)))),
          "Check repository access · " + repo.to_string(),
        ),
      )
    }
  }
  if item.url is Some(url) {
    offer(url)
  }
  for source in item.linked_sources {
    if source.url is Some(url) {
      offer(url)
    }
    if (source.url is Some(_) && source.url == item.url) ||
      (
        source.url is None &&
        source.source_kind == item.source_kind &&
        source.external_id == item.external_id
      ) {
      continue
    }
    let label = "\{source.source_kind.label()} · \{source.external_id}"
    meta.push(
      match source.url {
        Some(url) =>
          @html.a(
            href=url,
            target=Blank,
            escape=true,
            rel="noopener noreferrer",
            label,
          )
        None => @html.span(label)
      },
    )
  }
  let mut target = preferred
  let mut primary = @html.nothing
  if item.url is Some(url) {
    // A merged tracker entry can borrow its host URL from another source.
    let (provider, reference) = match
      item.linked_sources.iter().find_first(link => link.url == Some(url)) {
      Some(link) => (link.source_kind, link.external_id)
      None => (item.source_kind, item.external_id)
    }
    let label = "Open in \{provider.label()}"
    if preferred is Some(_) {
      meta.push(
        @html.a(
          href=url,
          target=Blank,
          escape=true,
          rel="noopener noreferrer",
          "\{label} · \{reference}",
        ),
      )
    } else {
      primary = host_action(url, reference, label)
    }
  } else if target is None {
    target = match hw.resources.iter().find_first(r => r.kind is Capability) {
      Some(cap) => Some(cap)
      None => hw.resources.get(0)
    }
  }
  let children : Array[@html.Html] = []
  if hw.issue is None &&
    item.source_kind is GitHub &&
    item.kind is Issue &&
    item.url is Some(url) &&
    item.github_node is Some(node) &&
    @app.github_work_repository(url) is Some((_, Issues)) {
    children.push(
      @html.button(
        type_="button",
        class="mc-today-primary",
        attrs=@ui.enabled_attrs(!model.home_scope_locked()),
        on_click=emit(
          IssuePlan(
            InspectWork(
              { project: hw.project.id, workspace: hw.workspace, },
              url,
              node,
            ),
          ),
        ),
        "Track issue in Plan",
      ),
    )
  }
  if !meta.is_empty() {
    children.push(@html.div(class="mc-today-badges", meta))
  }
  if !hw.resources.is_empty() {
    children.push(
      @html.div(
        class="mc-today-path",
        hw.resources
        .iter()
        .map(r => resource_row(model, r, item.id, emit))
        .collect(),
      ),
    )
  }
  if target is Some(link) {
    let (kind, _) = resource_kind(link.kind)
    primary = @html.button(
      type_="button",
      class="mc-today-primary",
      on_click=emit(link.open(item.id)),
      [
        @html.text("View \{kind.to_lower()}"),
        @assets.decorative_icon(ChevronRight, size=Lg),
      ],
    )
  }
  children.push(primary)
  if hw.project.demo {
    if hw.issue is None {
      children.push(
        @rui.button(
          variant=Outline,
          on_click=emit(ActionChosen(SetHomeView(MyReviews))),
          "Open sample review",
        ),
      )
    }
    return @html.fragment(children)
  }
  children.push(
    @html.div(class="mc-today-focus-actions", [
      @rui.button(
        variant=Outline,
        size=Sm,
        on_click=emit(
          TodayOpenWorkDecision(
            hw.project.id,
            hw.workspace,
            item.id,
            RepeatedCode,
          ),
        ),
        "Find reusable code",
      ),
      @rui.button(
        variant=Outline,
        size=Sm,
        on_click=emit(
          TodayOpenWorkDecision(
            hw.project.id,
            hw.workspace,
            item.id,
            CompareSource,
          ),
        ),
        "Compare source",
      ),
      @rui.button(
        variant=Outline,
        size=Sm,
        on_click=emit(
          TodayOpenWorkDecision(hw.project.id, hw.workspace, item.id, Results),
        ),
        "Explain the score",
      ),
    ]),
  )
  @html.fragment(children)
}

///|
fn focused_panel(
  model : Model,
  item : @state.ActionItem,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  if item is ConnectedWork(hw) && hw.issue is Some(issue) {
    return issue_panel(model, issue, Some(hw), emit)
  }
  let text = action_text(model, item)
  let controls = match item {
    ConnectedWork(hw) => work_details(model, hw, emit)
    TriggerDecision(project, run, row) => {
      let state = model.automation
      let controls = [
        @html.button(
          type_="button",
          class="mc-today-primary",
          on_click=emit(Automation(ReviewRequest(row))),
          [@html.text("Review"), @assets.decorative_icon(ChevronRight, size=Lg)],
        ),
        @rui.button(
          variant=Outline,
          size=Sm,
          attrs=@html.Attrs::build().aria_label(
            "Show in Delivery · \{run.name}",
          ),
          on_click=emit(RunShown(project.id, @state.RunKey::of_run(run))),
          "Show in Delivery",
        ),
      ]
      if row.detail is Approval(a) {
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
      }
      @html.div(class="mc-automation-actions", controls)
    }
    ReviewPullRequest(_, pr) =>
      @html.div(class="mc-automation-actions", [
        host_action(pr.url, text.reference, "Open pull request"),
        if @app.github_work_repository(pr.url) is Some((repo, list)) {
          @rui.button(
            variant=Ghost,
            size=Sm,
            on_click=emit(SetupChanged(RepositoryRead(FromWork(repo, list)))),
            "Check repository access",
          )
        } else {
          @html.nothing
        },
      ])
    ArchiveRun(project, run) | ReplanRun(project, run) => {
      let label = match run.branch {
        Some(branch) if branch.to_string() != run.name.to_string() =>
          "Show in Delivery · \{run.name} on \{branch}"
        _ => "Show in Delivery · \{run.name}"
      }
      @html.button(
        type_="button",
        class="mc-today-primary",
        attrs=@html.Attrs::build().aria_label(label),
        on_click=emit(RunShown(project.id, @state.RunKey::of_run(run))),
        [
          @html.text("Show in Delivery"),
          @assets.decorative_icon(ChevronRight, size=Lg),
        ],
      )
    }
    RepairLedger(project, _) =>
      @html.button(
        id=@state.today_repair_btn_id,
        type_="button",
        class="mc-today-primary",
        attrs=@ui.enabled_attrs(model.connection is Connected).aria_label(
          "Repair records · \{project.title}",
        ),
        on_click=emit(LedgerRepair(OpenFromToday(project.id))),
        [
          @html.text("Repair records"),
          @assets.decorative_icon(ChevronRight, size=Lg),
        ],
      )
  }
  @html.section(
    id=@state.FocusTarget::TodayDetail.id(),
    class="mc-today-focus-card",
    attrs=@html.Attrs::build().aria_label("Focused work").tabindex(-1),
    [
      @html.div(class="mc-today-focus-head", [
        @html.span(class=status_class(text.status), [
          @assets.decorative_icon(Activity, size=Lg),
          @html.text(text.status),
        ]),
        @html.span(class="mc-today-reference", text.reference),
      ]),
      @html.h2(attrs=@html.Attrs::build().aria_live("polite"), text.title),
      if text.summary.is_empty() {
        @html.nothing
      } else {
        @html.p(text.summary)
      },
      if item is ConnectedWork(_) {
        @html.p(
          class="mc-today-guidance",
          match model.home_persona {
            ProductOwner =>
              "Check how this work supports the product’s goals."
            Architect => "Check the component boundaries and related decisions."
            EngineeringDirector =>
              "Check the policy and delivery risks before proceeding."
            ProductDirector =>
              "Check which portfolio commitments depend on this work."
            TeamLead => "Check dependencies and agree who can help."
            EngineeringLead => "Check who can unblock the next step."
            Engineer => "Check for an existing implementation before building."
          },
        )
      } else {
        @html.nothing
      },
      controls,
    ],
  )
}

///|
fn assignment_sources(facts : TodayFacts) -> @html.Html {
  let labels : Array[String] = []
  let add = (source : @app.WorkSourceKind) => {
    let label = source.label()
    if !labels.contains(label) {
      labels.push(label)
    }
  }
  for work in facts.work_items {
    add(work.item.source_kind)
    for link in work.item.linked_sources {
      add(link.source_kind)
    }
  }
  guard !labels.is_empty() else { @html.nothing }
  @html.p(class="mc-today-origin", [
    @assets.decorative_icon(Clock, size=Sm),
    @html.text("Assignments from " + labels.join(" · ")),
  ])
}

///|
fn action_items(
  model : Model,
  facts : TodayFacts,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let selected = facts.selection()
  let workspaces = if facts.following.is_empty() {
    []
  } else {
    model.issue_workspaces()
  }
  @html.section(
    class="mc-today-actions",
    attrs=@html.Attrs::build().aria_label("Action items"),
    [
      @html.h2(class="mc-today-panel-title", [
        @html.text("Action items"),
        @html.span(
          class="mc-home-tab-badge",
          attrs=@html.Attrs::build().role("group").aria_label("Action items"),
          facts.action_items.length().to_string(),
        ),
      ]),
      if facts.action_items.is_empty() &&
        model.improvements.reports
        .iter()
        .any(report => {
          report.feedback.iter().any(row => row.action is Some(_)) ||
          report.rows
          .iter()
          .any(row => {
            row.next is Some(_) &&
            !row.waiting &&
            !(row.kind is Learning &&
            report.feedback.iter().any(r => r.kind is Claim && r.id == row.id))
          })
        }) {
        @html.p(class="mc-today-muted", "No other action items.")
      } else if facts.action_items.is_empty() {
        @html.p(class="mc-today-muted", "Nothing needs you now.")
      } else {
        @html.fragment([
          if facts.persona is Engineer && facts.work_configured {
            @html.p(class="mc-today-context", "Assigned to you")
          } else {
            @html.nothing
          },
          @html.ul(
            class="mc-today-list",
            facts.action_items
            .iter()
            .map(item => {
              let key = item.key()
              action_row(
                action_text(model, item),
                key,
                if selected == Some(key) {
                  Some(focused_panel(model, item, emit))
                } else {
                  None
                },
                emit,
              )
            })
            .collect(),
          ),
          if model.demo_project() is Some(_) {
            @html.nothing
          } else {
            assignment_sources(facts)
          },
        ])
      },
      if !facts.following.is_empty() {
        @html.fragment([
          @html.h3(class="mc-today-panel-title", "Following"),
          @html.ul(
            class="mc-today-list",
            facts.following
            .iter()
            .map(issue => {
              let workspace = workspaces
                .iter()
                .find_first(w => w.0 == issue.target)
                .map(w => w.1)
                .unwrap_or("")
              action_row(
                {
                  icon: Repo,
                  source: if model.demo_project() is Some(_) {
                    "Sample issue"
                  } else {
                    "GitHub"
                  },
                  reference: issue_label(issue.issue),
                  status: issue.issue.state,
                  title: issue.issue.title,
                  subtitle: "Following privately · " + workspace,
                  summary: "",
                },
                issue.key(),
                if selected == Some(issue.key()) {
                  Some(issue_panel(model, issue, None, emit))
                } else {
                  None
                },
                emit,
              )
            })
            .collect(),
          ),
        ])
      } else {
        @html.nothing
      },
    ],
  )
}
