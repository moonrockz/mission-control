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
        source: item.source_kind.label(),
        reference: item.external_id,
        status: item.status.replace_all(old="_", new=" "),
        title: item.title,
        subtitle,
        summary: item.summary,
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
  }
}

///|
fn action_row(
  text : ActionText,
  key : @state.TodayKey,
  active : Bool,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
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
              @html.span(class="mc-today-status", [
                @html.span(class="mc-today-dot", @html.nothing),
                @html.text(text.status),
              ]),
            ]),
            @html.strong(text.title),
            @html.span(class="mc-today-subtitle", text.subtitle),
          ]),
          @assets.decorative_icon(ChevronRight, size=Sm),
        ],
      ),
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
fn work_details(
  model : Model,
  hw : @state.HomeWorkItem,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let item = hw.item
  let meta : Array[@html.Html] = []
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
  for source in item.linked_sources {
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
  let children : Array[@html.Html] = []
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
  match item.url {
    Some(url) => {
      // A merged tracker entry can borrow its host URL from another source.
      let (provider, reference) = match
        item.linked_sources.iter().find_first(link => link.url == Some(url)) {
        Some(link) => (link.source_kind, link.external_id)
        None => (item.source_kind, item.external_id)
      }
      children.push(host_action(url, reference, "Open in \{provider.label()}"))
    }
    None => {
      let target = match
        hw.resources.iter().find_first(r => r.kind is Capability) {
        Some(cap) => Some(cap)
        None => hw.resources.get(0)
      }
      if target is Some(link) {
        let (kind, _) = resource_kind(link.kind)
        children.push(
          @html.button(
            type_="button",
            class="mc-today-primary",
            on_click=emit(link.open(item.id)),
            [
              @html.text("View \{kind.to_lower()}"),
              @assets.decorative_icon(ChevronRight, size=Lg),
            ],
          ),
        )
      }
    }
  }
  @html.fragment(children)
}

///|
fn focused_panel(
  model : Model,
  item : @state.ActionItem,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let text = action_text(model, item)
  let controls = match item {
    ConnectedWork(hw) => work_details(model, hw, emit)
    ReviewPullRequest(_, pr) =>
      host_action(pr.url, text.reference, "Open pull request")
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
  }
  @html.section(
    id=@state.FocusTarget::TodayDetail.id(),
    class="mc-today-focus-card",
    attrs=@html.Attrs::build().aria_label("Focused work").tabindex(-1),
    [
      @html.div(class="mc-today-focus-head", [
        @html.span(class="mc-today-status", [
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
      controls,
    ],
  )
}

///|
fn action_items(
  model : Model,
  facts : TodayFacts,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let selected = facts.selected_action.map(a => a.key())
  let list = @html.section(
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
      if facts.action_items.is_empty() {
        @html.p(class="mc-today-muted", "Nothing needs you now.")
      } else {
        @html.fragment([
          @html.p(
            class="mc-today-context",
            if facts.persona is Engineer && facts.work_configured {
              "Assigned to you"
            } else {
              facts.persona.emphasis()
            },
          ),
          @html.ul(
            class="mc-today-list",
            facts.action_items
            .iter()
            .map(item => {
              let key = item.key()
              action_row(
                action_text(model, item),
                key,
                selected == Some(key),
                emit,
              )
            })
            .collect(),
          ),
        ])
      },
    ],
  )
  match facts.selected_action {
    Some(item) =>
      @html.div(class="mc-today-grid", [list, focused_panel(model, item, emit)])
    None => list
  }
}
