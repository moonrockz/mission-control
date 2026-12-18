///|
fn mapping_time(at : @app.UnixMillis) -> String {
  fn pad(n : Int64) {
    if n < 10L {
      "0\{n}"
    } else {
      n.to_string()
    }
  }
  let minutes = at.to_int64() / 60000L
  "\{@state.utc_day_text(at)} \{pad(minutes / 60L % 24L)}:\{pad(minutes % 60L)} UTC"
}

///|
fn mapped_row(item : @app.PlanningCounterpart) -> @html.Html {
  let content = []
  let url = match item.reading {
    Read(facts) => facts.address
    _ => item.address
  }
  let link = if url.has_prefix("https://") {
    @html.a(
      class="mc-rm-link",
      href=url,
      target=Blank,
      escape=true,
      rel="noopener noreferrer",
      [@html.text(item.label()), @assets.decorative_icon(ExternalLink, size=Xs)],
    )
  } else {
    @html.span(item.label())
  }
  content.push(@html.p([muted(item.platform.unwrap_or("Mapping") + " "), link]))
  match item.reading {
    Read(facts) => {
      let totals = facts.totals
      content.push(
        muted(
          "\{facts.state.label()} · \{mapping_time(facts.read_at)} · \{totals.closed_work_items} of \{totals.work_items} items closed · \{totals.merged_pull_requests} of \{totals.pull_requests} pull requests merged",
        ),
      )
      for reason in [facts.problem, facts.uncounted] {
        if reason is Some(text) {
          content.push(@html.p(class="mc-rm-incomplete", text))
        }
      }
    }
    NotRead(reason) => content.push(@html.p(class="mc-rm-incomplete", reason))
    NoReader =>
      content.push(
        @html.p("Mission Control cannot count work from this platform."),
      )
    NotReadYet => content.push(muted("No counts yet."))
  }
  @html.div(class="mc-rm-space", content)
}

///|
fn mapping_choice(
  draft : @state.MappingDraft,
  title : String,
  address : String,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  @html.label(class="mc-rm-choice", [
    @html.input(
      input_type=Checkbox,
      checked=draft.selected.contains(address),
      attrs=if draft.phase is Saving(_) {
        @html.Attrs::build().attribute("disabled", "")
      } else {
        @html.Attrs::build()
      },
      on_change=@cmd.Emit(_ => emit(Roadmap(Mapping(Toggle(address))))),
    ),
    @html.span([@html.text(title + " "), muted(address)]),
  ])
}

///|
fn mapping_panel(
  draft : @state.MappingDraft,
  milestone : @app.PlanningMilestone,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let enabled = !(draft.phase is Saving(_))
  if draft.phase
    is (LoadingFields(_)
    | NewMilestone(_, _, _)
    | Creating(_, _, _)
    | Reviewed(_)
    | CreationFailed(_)) {
    return github_creation_panel(draft.phase, emit)
  }
  let rows = [@html.h2("Map this milestone")]
  if !draft.current.is_empty() {
    rows.push(@html.p("Clear a selection to remove its mapping."))
    for address in draft.current {
      let title = match
        milestone.counterparts.iter().find_first(c => c.address == address) {
        Some({ reading: Read(facts), .. }) =>
          "\{facts.title} (\{facts.state.label()})"
        _ => "Current mapping"
      }
      rows.push(mapping_choice(draft, title, address, emit))
    }
  }
  match draft.choices {
    None => rows.push(muted("Reading available milestones…"))
    Some(Unavailable(why)) => rows.push(@html.p(why))
    Some(Platforms(platforms)) =>
      for platform in platforms {
        match platform.offer {
          NotOffered(why) =>
            rows.push(@html.p("\{platform.platform} — \{why}"))
          Offered(place~, choices~, more~) => {
            rows.push(
              @html.h3(class="mc-rm-group", "\{platform.platform} in \{place}"),
            )
            for choice in choices {
              if !draft.current.contains(choice.address) {
                let due = choice.due
                  .map(d => " · due \{@state.plan_date_text(d)}")
                  .unwrap_or("")
                rows.push(
                  mapping_choice(
                    draft,
                    choice.title + due,
                    choice.address,
                    emit,
                  ),
                )
              }
            }
            if more {
              rows.push(
                muted("For another milestone, paste its address below."),
              )
            }
          }
        }
      }
  }
  rows.push(
    @html.label(class="mc-rm-field", for_="mc-map-address", [
      @html.span("Add by address"),
      @html.input(
        id="mc-map-address",
        class="mc-rm-input",
        value=draft.address,
        attrs=if enabled {
          @html.Attrs::build()
        } else {
          @html.Attrs::build().attribute("readonly", "")
        },
        on_input=text => emit(Roadmap(Mapping(Address(text)))),
      ),
    ]),
  )
  let notice : Array[@html.Html] = []
  match draft.phase {
    LoadingFields(_)
    | NewMilestone(_, _, _)
    | Creating(_, _, _)
    | Reviewed(_)
    | CreationFailed(_)
    | Editing => ()
    Checking(_, _) => notice.push(muted("Checking the change…"))
    Saving(_) => notice.push(muted("Saving the mapping…"))
    Checked(_, reply, changed~) =>
      match reply {
        Ready(preview) => {
          if changed {
            notice.push(
              @html.p(
                "The file changed. Nothing was saved. Review the new preview.",
              ),
            )
          }
          notice.push(@html.p(preview.file))
          let diff = []
          for line in preview.before {
            diff.push("- " + line)
          }
          for line in preview.after {
            diff.push("+ " + line)
          }
          notice.push(
            @html.div(class="mc-rm-code", [@html.pre(diff.join("\n"))]),
          )
          for item in preview.added {
            match item.check {
              Found(title~, state~) =>
                notice.push(@html.p("\{title} (\{state.label()})"))
              NotChecked(reason) =>
                notice.push(@html.p("Address not checked. \{reason}"))
            }
          }
          notice.push(
            muted(
              "Only the local document changes. Commit it to share with your team.",
            ),
          )
        }
        ReadOnly(reason~, lines~) => {
          notice.push(@html.p(reason))
          if !lines.is_empty() {
            notice.push(copyable(lines.iter().join("\n"), "mc-map-copy", emit))
          }
        }
        Unchanged => notice.push(muted("No changes to save."))
        Refused(reason) => notice.push(@html.p(reason))
      }
  }
  if draft.phase is Editing && draft.address.trim().is_empty() {
    rows.push(
      button_when(
        true,
        emit(Roadmap(Mapping(StartCreation))),
        @html.text("Create a GitHub milestone"),
        variant=Ghost,
      ),
    )
  }
  rows.push(@html.div(attrs=@html.Attrs::build().role("status"), notice))
  rows.push(
    @html.div(class="mc-rm-buttons", [
      if draft.phase is Checked(_, Ready(_), ..) {
        button_when(
          true,
          emit(Roadmap(Mapping(Save))),
          @html.text("Save mapping"),
          variant=Default,
        )
      } else {
        button_when(
          enabled && !(draft.phase is Checking(_, _)),
          emit(Roadmap(Mapping(Preview))),
          @html.text("Preview changes"),
        )
      },
      button_when(enabled, emit(Roadmap(Mapping(Cancel))), @html.text("Cancel")),
    ]),
  )
  @html.section(class="mc-rm-card", rows)
}

///|
fn mapping_view(
  model : @state.Model,
  report : @app.PlanningReport,
  milestone : @app.PlanningMilestone,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let state = model.roadmap
  let name = milestone.document.name
  let receipt : Array[@html.Html] = []
  for i, entry in state.github_receipts {
    let (ws, doc, result) = entry
    if ws != report.workspace || doc != name {
      continue
    }
    match result {
      Ok(address) if !milestone.counterparts
        .iter()
        .any(c => c.address == address) => {
        receipt.push(
          @html.p(
            attrs=@html.Attrs::build().role("status"),
            "Created on GitHub. Save the mapping separately.",
          ),
        )
        receipt.push(copyable(address, "mc-created-address-\{i}", emit))
      }
      Err(why) if !(state.mapping is Some({ phase: CreationFailed(_), .. })) =>
        receipt.push(@html.p(attrs=@html.Attrs::build().role("status"), why))
      _ => ()
    }
  }
  if state.mapping is Some(draft) &&
    draft.workspace == report.workspace &&
    draft.document == name {
    let panel = mapping_panel(draft, milestone, emit)
    if receipt.is_empty() {
      return panel
    }
    return @html.div([..receipt, panel])
  }
  let rows = receipt
  if !milestone.counterparts.is_empty() {
    let read = state.reads
      .iter()
      .find_first(r => {
        r.workspace == report.workspace.workspace && r.scope == report.scope
      })
    let status = match read {
      Some({ refreshing: true, .. }) => "Refreshing mapped work…"
      Some({ problem: Some(reason), .. }) => reason
      _ if incomplete_work(milestone) => "Work counts are incomplete."
      _ => "Work visible to your account"
    }
    rows.push(@html.p(attrs=@html.Attrs::build().role("status"), status))
    for item in milestone.counterparts {
      rows.push(mapped_row(item))
    }
  }
  if state.mapped is Some((ws, doc, file)) &&
    ws == report.workspace &&
    doc == name {
    rows.push(
      @html.p(
        attrs=@html.Attrs::build().role("status"),
        "Saved \{file}. Commit the document to share it.",
      ),
    )
  }
  rows.push(
    button_when(
      model.connection is Connected &&
      !(state.mapping
      is Some({ phase: Saving(_) | Creating(_, _, Some(_)), .. })),
      emit(Roadmap(Mapping(Edit(report.workspace, name)))),
      @html.text(
        if milestone.counterparts.is_empty() {
          "Map this milestone"
        } else {
          "Edit mapping"
        },
      ),
      id="mc-map-edit",
      variant=Ghost,
    ),
  )
  @html.div(class="mc-rm-card", rows)
}
