// A short preview on the roadmap and one complete, filtered list in Milestones.
// All rows come from the same walk as the counts, including indirect links.

///|
fn incomplete_work(milestone : @app.PlanningMilestone) -> Bool {
  milestone.counterparts
  .iter()
  .any(item => {
    match item.reading {
      Read(facts) => facts.problem is Some(_) || facts.uncounted is Some(_)
      _ => true
    }
  })
}

///|
fn work_summary(milestone : @app.PlanningMilestone) -> @html.Html {
  guard milestone.work is Counted(counts) else { return muted("Work unknown") }
  let parts : Array[@html.Html] = []
  let incomplete = incomplete_work(milestone)
  if counts.work_items > 0 {
    let mut closed = 0
    let mut known = 0
    for item in milestone.attached {
      if !item.pull_request {
        match item.status {
          Closed => {
            closed += 1
            known += 1
          }
          Open => known += 1
          _ => ()
        }
      }
    }
    let total = @ui.count_text(counts.work_items, "item", "items")
    parts.push(
      @html.span(
        if known != counts.work_items {
          total
        } else if known == 1 {
          total + (if closed == 1 { " closed" } else { " open" })
        } else {
          "\{closed} of \{total} closed"
        },
      ),
    )
  }
  if counts.pull_requests > 0 {
    parts.push(@html.span(pull_request_text(counts)))
  }
  if parts.is_empty() && !counts.efforts.is_empty() {
    parts.push(
      @html.span(@ui.count_text(counts.efforts.length(), "effort", "efforts")),
    )
  }
  if incomplete {
    parts.push(@html.span(class="mc-rm-incomplete", "Incomplete work counts"))
  } else if counts.is_empty() {
    parts.push(muted("No work linked"))
  }
  @html.fragment(parts)
}

///|
fn attached_row(item : @app.AttachedWork, preview~ : Bool) -> @html.Html {
  let (icon, status) : (@assets.Icon, String) = match item.status {
    Open => (Circle, "Open")
    Closed => (Check, "Closed")
    Merged => (Check, "Merged")
    Unknown => (CircleHelp, "Status unknown")
  }
  let title = match item.url {
    Some(url) if !preview && url.has_prefix("https://") =>
      @html.a(
        class="mc-rm-link",
        href=url,
        target=Blank,
        escape=true,
        rel="noopener noreferrer",
        [@html.text(item.title), @assets.decorative_icon(ExternalLink, size=Xs)],
      )
    _ => @html.span(item.title)
  }
  @html.li(class="mc-attached-row", [
    @assets.decorative_icon(icon, size=Md),
    @html.span([
      title,
      if preview {
        @html.nothing
      } else {
        @html.small([
          if item.reference != item.title {
            @html.span(item.reference)
          } else {
            @html.nothing
          },
          @html.span(item.source),
        ])
      },
    ]),
    muted(status),
  ])
}

///|
fn work_preview(milestone : @app.PlanningMilestone) -> @html.Html {
  let rows : Array[@html.Html] = []
  // Prefer open items. Fall back to the others without counting unknown as open.
  for open in [true, false] {
    for item in milestone.attached {
      if rows.length() == 2 {
        break
      }
      if !item.pull_request && (item.status is Open) == open {
        rows.push(attached_row(item, preview=true))
      }
    }
  }
  if rows.is_empty() {
    @html.nothing
  } else {
    @html.ul(class="mc-attached", rows)
  }
}

///|
fn attached_list(
  model : @state.Model,
  milestone : @app.PlanningMilestone,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  guard !milestone.attached.is_empty() else { return @html.nothing }
  let filter = model.roadmap.work_filter
  let mut items = 0
  let mut opened = 0
  let mut unknown = 0
  let rows : Array[@html.Html] = []
  for item in milestone.attached {
    if !item.pull_request {
      items += 1
      if item.status is Open {
        opened += 1
      }
      if item.status is Unknown {
        unknown += 1
      }
    }
    let show = match filter {
      WorkItems => !item.pull_request
      OpenItems => !item.pull_request && item.status is Open
      Pulls => item.pull_request
    }
    if show {
      rows.push(attached_row(item, preview=false))
    }
  }
  let options : Array[(@state.AttachedFilter, String)] = [
    (WorkItems, "Work items \{items}"),
    (OpenItems, "Open \{opened}"),
    (Pulls, "Pull requests \{milestone.attached.length() - items}"),
  ]
  @html.fragment([
    @html.div(
      class="mc-attached-filters",
      attrs=@html.Attrs::build().role("group").aria_label("Show attached work"),
      options.map(option => {
        let (choice, label) = option
        @html.button(
          type_="button",
          attrs=@html.Attrs::build().aria_pressed(
            (choice == filter).to_string(),
          ),
          on_click=emit(Roadmap(FilterWork(choice))),
          label,
        )
      }),
    ),
    if rows.is_empty() {
      @html.p(
        class="mc-rm-muted mc-rm-space",
        match filter {
          OpenItems => "No items are known to be open."
          WorkItems => "No work items to show."
          Pulls => "No pull requests to show."
        },
      )
    } else {
      @html.ul(class="mc-attached", rows)
    },
    if filter is OpenItems && unknown > 0 {
      @html.p(
        class="mc-rm-muted",
        "Status unknown for \{@ui.count_text(unknown, "item", "items")}. See Work items.",
      )
    } else {
      @html.nothing
    },
  ])
}
