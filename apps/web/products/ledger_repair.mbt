// Pure Rabbita view for the private workflow ledger repair screen and the
// Roadmap repair/automatic-repair notes (`repair-ledger-records` Task 4.2,
// UI-1, SAFE-1, AUTO-1). Zero `extern "js"`.

///|
fn repair_stream_label(
  stream : @app.WireLedgerStream?,
  problem : @app.LedgerProblem,
  file : String,
) -> String {
  match stream {
    Some(Links) => "Links"
    Some(ArchivedRuns) => "Archived runs"
    Some(Discovery(discovery_id~)) => "Discovery \{discovery_id.to_string()}"
    None =>
      match problem {
        DamagedReceipts | NewerReceipts => "Receipts of the publication"
        DamagedDescription | NewerDescription | MissingDescription =>
          "Description of the store"
        _ => file
      }
  }
}

///|
fn repair_finding_heading(finding : @app.WireLedgerFinding) -> String {
  let place = repair_stream_label(finding.stream, finding.problem, finding.file)
  match (finding.positions, finding.line) {
    (Some(pos), _) if pos.first == pos.last =>
      "\{place}, record \{pos.first.to_int64()}"
    (Some(pos), _) =>
      "\{place}, records \{pos.first.to_int64()} to \{pos.last.to_int64()}"
    (None, Some(line)) => "\{place}, line \{line}"
    (None, None) => place
  }
}

///|
fn repair_target_dom_key(target : @app.WireRepairTarget) -> String {
  match target {
    StreamLine(file~, line~) => "line-\{file}-\{line}"
    MissingPosition(file~, position~) => "pos-\{file}-\{position.to_int64()}"
    LedgerFile(file~) => "file-\{file}"
  }
}

///|
fn repair_option_matches(
  option : @app.WireRepairOption,
  selected : @app.WireRepairDecision,
) -> Bool {
  match (option, selected) {
    (RestoreOption(..), Restore) => true
    (SetAsideOption, SetAside(..)) => true
    (SetDiscoveryAsideOption(..), SetDiscoveryAside(..)) => true
    (KeepLineOption(line=a, ..), KeepLine(line=b)) => a == b
    (RemoveLineOption, RemoveLine) => true
    (CorrectLineOption, CorrectLine) => true
    (RebuildOption, Rebuild) => true
    (LeaveUnchangedOption, LeaveUnchanged) => true
    _ => false
  }
}

///|
fn repair_option_decision(
  option : @app.WireRepairOption,
  reason : String,
) -> @app.WireRepairDecision {
  let wire_reason = match @state.parse_repair_reason(reason) {
    Ok(r) => r
    Err(_) =>
      @app.WireRationale(@state.default_ui_repair_reason) catch {
        _ => abort("default UI repair reason is valid")
      }
  }
  match option {
    RestoreOption(..) => Restore
    SetAsideOption => SetAside(reason=wire_reason)
    SetDiscoveryAsideOption(..) => SetDiscoveryAside(reason=wire_reason)
    KeepLineOption(line~, ..) => KeepLine(line~)
    RemoveLineOption => RemoveLine
    CorrectLineOption => CorrectLine
    RebuildOption => Rebuild
    LeaveUnchangedOption => LeaveUnchanged
  }
}

///|
fn repair_option_copy(
  option : @app.WireRepairOption,
  total_readable : Int32,
) -> (String, String) {
  match option {
    RestoreOption(missing_values~, lossless~, ..) => {
      let hint = if lossless || missing_values.is_empty() {
        "Everything comes back from the shared records. No marker is written."
      } else {
        "Everything comes back except \{missing_values.iter().collect().join(", ")}, which is never shared."
      }
      ("Restore it from the shared records", hint)
    }
    SetAsideOption => {
      let hint = if total_readable > 0 {
        "A marker takes its place. The other \{@ui.count_text(total_readable, "record", "records")} stay as they are."
      } else {
        "A marker takes its place so the other records stay readable."
      }
      ("Set it aside", hint)
    }
    SetDiscoveryAsideOption(good_records_lost~) => {
      let hint = if good_records_lost > 0 {
        "Its first record has its title, so the other \{@ui.count_text(good_records_lost, "record", "records")} of this discovery are set aside with it."
      } else {
        "Its first record has its title, so the discovery is set aside as one unit."
      }
      ("Set the discovery aside", hint)
    }
    KeepLineOption(line~, summary~) => ("Keep line \{line}", summary)
    RemoveLineOption => ("Remove the repeated line", "Nothing is lost.")
    CorrectLineOption =>
      ("Correct the line", "The record stays and nothing is lost.")
    RebuildOption =>
      (
        "Build the file again", "Rebuilt from the readable records and the shared records. Nothing is lost.",
      )
    LeaveUnchangedOption =>
      (
        "Leave it unchanged", "Update Mission Control first to see if a newer version wrote it.",
      )
  }
}

///|
fn repair_outcome_status_label(status : @app.WireGoalOutcomeStatus) -> String {
  match status {
    Achieved => "Achieved"
    PartiallyAchieved => "Partially achieved"
    NotAchieved => "Not achieved"
    Unknown => "Unknown"
  }
}

///|
fn repair_discovery_lifecycle_label(
  lifecycle : @app.WireDiscoveryLifecycle,
) -> String {
  match lifecycle {
    Active => "Active"
    Deferred(..) => "Deferred"
    Withdrawn(..) => "Withdrawn"
  }
}

///|
fn repair_item_row(
  screen : @state.RepairScreenState,
  preview : @app.WireLedgerRepairPreview,
  item : @app.WirePlannedRepairItem,
  enabled : Bool,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let heading = repair_finding_heading(item.finding)
  let group_name = "mc-rl-choice-\{repair_target_dom_key(item.target)}"
  let radios = item.available_options
    .iter()
    .map(opt => {
      let (label, hint) = repair_option_copy(opt, preview.check_before.records)
      let decision = repair_option_decision(opt, screen.reason)
      let checked = repair_option_matches(opt, item.selected)
      @html.label(class="mc-rm-choice mc-rl-choice", [
        @html.input(
          input_type=Radio,
          name=group_name,
          checked~,
          attrs=@ui.enabled_attrs(enabled),
          on_change=@cmd.Emit(_ => {
            emit(LedgerRepair(OptionChosen(item.target, decision)))
          }),
        ),
        @html.span([
          @html.span(class="mc-rl-label", label),
          @html.span(class="mc-rl-hint", hint),
        ]),
      ])
    })
    .collect()
  @html.li(class="mc-rl-record", [
    @html.h3(heading),
    @html.p(class="mc-rl-why", item.finding.reason),
    match item.finding.text {
      Some(snippet) => @html.pre(class="mc-rl-text", snippet)
      None => @html.nothing
    },
    @html.div(
      class="mc-rm-choices",
      attrs=@html.Attrs::build().role("radiogroup").aria_label(heading),
      radios,
    ),
    if item.notes.is_empty() {
      @html.nothing
    } else {
      @html.fragment(
        item.notes
        .map(text => @html.p(class="mc-rm-muted mc-rm-space", text))
        .iter()
        .collect(),
      )
    },
  ])
}

///|
fn after_repair_card(
  model : @state.Model,
  screen : @state.RepairScreenState,
  preview : @app.WireLedgerRepairPreview,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let result = preview.result
  let rows : Array[@html.Html] = []
  let active_count = result.active_links.length()
  let link_summary_parts : Array[String] = []
  if result.records_restored > 0 {
    link_summary_parts.push(
      "\{@ui.count_text(result.records_restored, "record", "records")} restored",
    )
  }
  if result.records_set_aside > 0 {
    link_summary_parts.push(
      "\{@ui.count_text(result.records_set_aside, "record", "records")} set aside",
    )
  }
  link_summary_parts.push(
    if active_count == 1 {
      "1 link is active."
    } else {
      "\{active_count} links are active."
    },
  )
  let links_dd : Array[@html.Html] = [@html.text(link_summary_parts.join(". "))]
  if active_count > 0 {
    links_dd.push(@html.text(" "))
    links_dd.push(
      @html.button(
        type_="button",
        class="mc-rm-link",
        attrs=@html.Attrs::build().aria_expanded(screen.show_links.to_string()),
        on_click=emit(LedgerRepair(ToggleActiveLinks)),
        if screen.show_links {
          "Hide them"
        } else {
          "Show them"
        },
      ),
    )
    if screen.show_links {
      links_dd.push(
        @html.ul(
          class="mc-rl-links",
          result.active_links
          .map(link => {
            @html.li(
              "\{link.from_ref.display()} -> \{link.to_ref.display()} (\{link.relation.label()})",
            )
          })
          .iter()
          .collect(),
        ),
      )
    }
  }
  rows.push(@html.div([@html.dt("Links"), @html.dd(links_dd)]))
  if !result.outcomes.is_empty() {
    let items = result.outcomes
      .map(o => {
        "\{o.subject.display()}: \{repair_outcome_status_label(o.status)}, recorded on \{@state.utc_day_text(o.recorded_at)}"
      })
      .iter()
      .collect()
      .join(" · ")
    rows.push(@html.div([@html.dt("Results"), @html.dd(items)]))
  }
  for disc in result.discoveries {
    let rev_text = match disc.latest_revision {
      Some(r) => "revision \{r.to_int()}"
      None => "\{@ui.count_text(disc.revision_count, "revision", "revisions")}"
    }
    let summary = "\{repair_discovery_lifecycle_label(disc.lifecycle)}, \{rev_text}, \{@ui.count_text(disc.handoff_count, "handoff", "handoffs")}"
    rows.push(@html.div([@html.dt(disc.title.to_string()), @html.dd(summary)]))
  }
  for lost in result.set_aside_discoveries {
    rows.push(
      @html.div([
        @html.dt("Discovery \{lost.discovery_id.to_string()}"),
        @html.dd(
          "Set aside as one unit (\{@ui.count_text(lost.good_records_lost, "other record", "other records")} also set aside)",
        ),
      ]),
    )
  }
  let body : Array[@html.Html] = [
    @html.h2("After the repair"),
    @html.dl(class="mc-rl-result", rows),
  ]
  if result.links_may_count_again {
    body.push(
      @html.p(
        class="mc-rm-space",
        "A damaged record could have removed a link or corrected a result. Review the active links above and record any missing change again after the repair.",
      ),
    )
  }
  for warning in result.warnings {
    // Structured flags `links_may_count_again` and `writes_markers` already
    // render tailored UI copy so we do not stack duplicate paragraphs.
    if (
        result.links_may_count_again &&
        warning.contains("links stream was set aside")
      ) ||
      (result.writes_markers && warning.contains("version-2 set-aside marker")) {
      continue
    }
    body.push(@html.p(class="mc-rm-space", warning))
  }
  let preparing_agent = model.ledger_repair.prompt_request is Some(_)
  if result.records_set_aside > 0 || !result.set_aside_discoveries.is_empty() {
    body.push(
      @html.div(class="mc-rm-buttons", [
        button_when(
          model.connection is Connected &&
          !screen.is_confirming() &&
          !preparing_agent,
          emit(LedgerRepair(AskAgentRequested(screen.project))),
          icon_text(
            Bot,
            if preparing_agent {
              "Preparing…"
            } else {
              "Find what was lost with an agent"
            },
          ),
          id=@state.ledger_repair_agent_id,
        ),
      ]),
    )
  }
  if result.writes_markers {
    body.push(
      @html.p(
        class="mc-rm-space mc-rm-muted",
        "This repair writes a version-2 set-aside marker. Earlier versions of Mission Control cannot read these records while a marker is in them; Undo removes the marker.",
      ),
    )
  }
  @html.section(class="mc-surface-card mc-rm-card", body)
}

///|
/// Full-page `Repair records` screen opened from `Today` or `Roadmap`.
fn repair_screen_view(
  model : @state.Model,
  screen : @state.RepairScreenState,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let back_label = match screen.origin {
    FromToday => "Today"
    FromRoadmap => "Roadmap"
  }
  let project_name = model.projects
    .unwrap_or([])
    .iter()
    .find_first(p => p.id == screen.project)
    .map(p => p.name)
    .unwrap_or(screen.project.to_string())
  let confirming = screen.is_confirming()
  let enabled = model.connection is Connected && !confirming
  let body : Array[@html.Html] = [
    @html.div([
      @html.button(
        id=@state.ledger_repair_back_id,
        type_="button",
        class="mc-rm-link mc-rl-back",
        attrs=@ui.enabled_attrs(!confirming),
        on_click=if confirming {
          @cmd.none
        } else {
          emit(LedgerRepair(CloseScreen))
        },
        icon_text(ChevronLeft, back_label),
      ),
      @html.div(class="mc-rm-head", [
        @html.div([
          @html.h2(
            id=@state.ledger_repair_title_id,
            class="mc-rl-title",
            attrs=@html.Attrs::build().tabindex(-1),
            "Repair records",
          ),
          match screen.preview {
            PreviewReady(preview) => {
              let damaged = @state.damaged_finding_count(preview.check_before)
              let total = preview.check_before.records + damaged
              let verb = if damaged == 1 { "is" } else { "are" }
              let subs : Array[@html.Html] = [
                @html.span(
                  "\{damaged} of \{total} private records \{verb} damaged",
                ),
              ]
              if preview.check_before.last_auto_repair is Some(auto_rep) &&
                auto_rep.undone_at is None &&
                auto_rep.records_restored > 0 {
                let auto_verb = if auto_rep.records_restored == 1 {
                  "was"
                } else {
                  "were"
                }
                subs.push(
                  @html.span(
                    "\{auto_rep.records_restored} more \{auto_verb} restored automatically",
                  ),
                )
              }
              @html.p(
                class="mc-rm-sub",
                attrs=@html.Attrs::build().role("status"),
                subs,
              )
            }
            PreviewLoading =>
              @html.p(
                class="mc-rm-sub",
                attrs=@html.Attrs::build().role("status"),
                "Checking the private records…",
              )
            PreviewFailed(_) => @html.nothing
          },
        ]),
      ]),
    ]),
  ]
  if screen.refused_notice is Some(notice) {
    body.push(
      @html.div(
        class="mc-rm-note mc-rm-note-warn",
        attrs=@html.Attrs::build().role("alert"),
        [
          @assets.decorative_icon(Warning, size=Sm),
          @html.div(class="mc-rm-note-body", [@html.p(notice)]),
        ],
      ),
    )
  }
  match screen.preview {
    PreviewLoading =>
      body.push(
        @html.div(class="mc-rm-buttons", [
          button_when(
            true,
            emit(LedgerRepair(CloseScreen)),
            @html.text("Cancel"),
            id=@state.ledger_repair_cancel_id,
          ),
        ]),
      )
    PreviewFailed(reason) => {
      body.push(problem_note(Some(reason)))
      body.push(
        @html.div(class="mc-rm-buttons", [
          button_when(
            true,
            emit(LedgerRepair(CloseScreen)),
            @html.text("Cancel"),
            id=@state.ledger_repair_cancel_id,
          ),
        ]),
      )
    }
    PreviewReady(preview) => {
      let actionable = preview.items
        .iter()
        .filter(item => {
          item.finding.fault is Some(Damaged) ||
          !(item.selected is LeaveUnchanged)
        })
        .collect()
      let newer_only = preview.items
        .iter()
        .filter(item => {
          item.finding.fault is Some(NewerVersion) &&
          item.selected is LeaveUnchanged
        })
        .collect()
      if actionable.is_empty() {
        body.push(
          note(
            Check,
            Good,
            [@html.p("No damaged private records need repair right now.")],
            is_status=true,
          ),
        )
      } else {
        body.push(
          @html.section(class="mc-surface-card mc-rm-card", [
            @html.h2("Damaged records"),
            @html.ul(
              class="mc-rl-records",
              actionable.map(item => {
                repair_item_row(screen, preview, item, enabled, emit)
              }),
            ),
          ]),
        )
      }
      if !newer_only.is_empty() {
        body.push(
          note(Info, Plain, [
            @html.p(
              "\{@ui.count_text(newer_only.length(), "other record", "other records")} may have been written by a newer version of Mission Control and will be left unchanged.",
            ),
          ]),
        )
      }
      if !actionable.is_empty() {
        body.push(after_repair_card(model, screen, preview, emit))
        let reason_err : String? = match
          @state.parse_repair_reason(screen.reason) {
          Ok(_) => None
          Err(err) => Some(err.message())
        }
        let repaired_count = @state.preview_repaired_item_count(preview)
        let confirm_enabled = enabled &&
          !screen.preview_refreshing &&
          !screen.preview_stale &&
          preview.can_confirm &&
          reason_err is None
        let confirm_label = if confirming {
          "Repairing…"
        } else if screen.preview_refreshing {
          "Updating preview…"
        } else {
          "Repair \{@ui.count_text(repaired_count, "record", "records")}"
        }
        let cli_cmd = @state.repair_confirm_cli_command(
          project_name,
          preview,
          screen.reason,
          choices=screen.choices,
        )
        let confirm_card : Array[@html.Html] = [
          @html.label(
            class="mc-rm-field mc-rl-first",
            for_=@state.ledger_repair_why_id,
            [
              @html.span("Why"),
              @html.input(
                id=@state.ledger_repair_why_id,
                class="mc-rm-input",
                value=screen.reason,
                maxlength=1024,
                attrs=@ui.enabled_attrs(enabled),
                on_input=text => emit(LedgerRepair(ReasonTyped(text))),
                on_change=text => emit(LedgerRepair(ReasonCommitted(text))),
              ),
            ],
          ),
          problem_note(reason_err),
        ]
        if !preview.blockers.is_empty() {
          confirm_card.push(
            problem_note(Some(preview.blockers.iter().collect().join(" "))),
          )
        }
        confirm_card.push(
          @html.div(class="mc-rm-buttons", [
            button_when(
              confirm_enabled,
              emit(LedgerRepair(ConfirmRequested)),
              @html.text(confirm_label),
              id=@state.ledger_repair_confirm_id,
              variant=Default,
            ),
            button_when(
              !confirming,
              emit(LedgerRepair(CloseScreen)),
              @html.text("Cancel"),
              id=@state.ledger_repair_cancel_id,
            ),
          ]),
        )
        confirm_card.push(
          @html.p(
            class="mc-rm-muted mc-rm-space",
            "Recorded as \{@state.producer_text(preview.recorded_as.to_string())}. Mission Control keeps a copy of each file first.",
          ),
        )
        confirm_card.push(
          @html.details(class="mc-rm-more", [
            @html.summary("Use the terminal"),
            copyable(cli_cmd, "mc-rl-copy-cmd", emit),
          ]),
        )
        body.push(
          @html.section(class="mc-surface-card mc-rm-card", confirm_card),
        )
      } else {
        body.push(
          @html.div(class="mc-rm-buttons", [
            button_when(
              true,
              emit(LedgerRepair(CloseScreen)),
              @html.text("Back"),
              id=@state.ledger_repair_cancel_id,
            ),
          ]),
        )
      }
    }
  }
  @html.div(class="mc-rm-page", body)
}

///|
/// Formats a short human summary of what a completed manual repair did.
fn manual_repair_summary(rep : @app.WireLedgerRepairSummary) -> String {
  let parts : Array[String] = []
  if rep.records_restored > 0 {
    parts.push(
      "\{@ui.count_text(rep.records_restored, "record", "records")} restored from the shared records",
    )
  }
  if rep.records_set_aside > 0 {
    parts.push(
      "\{@ui.count_text(rep.records_set_aside, "record", "records")} set aside, and the original text is in the saved copy",
    )
  }
  if rep.set_aside_discoveries > 0 {
    parts.push(
      "\{@ui.count_text(rep.set_aside_discoveries, "discovery", "discoveries")} set aside as a unit",
    )
  }
  if parts.is_empty() {
    "The private ledger files were repaired."
  } else {
    parts.join(". ") + "."
  }
}

///|
/// Post-repair, automatic-repair, and undo notes shown above a Roadmap plan for
/// the private ledger scope.
fn ledger_repair_status_notes(
  model : @state.Model,
  report : @app.PlanningReport,
  emit : @cmd.Emit[@state.Msg],
) -> Array[@html.Html] {
  guard report.scope is Private else { return [] }
  let project = report.workspace.project
  let notes : Array[@html.Html] = []
  let undoing = model.ledger_repair.undoing is Some(_)
  let can_act = model.connection is Connected && !undoing
  match model.ledger_repair.banner {
    Some(ManualRepaired(project=owner, confirmed~, undone~, problem~)) if owner ==
      project => {
      let rep = confirmed.repair
      let total = rep.records_restored + rep.records_set_aside
      if undone {
        notes.push(
          note(
            Check,
            Good,
            [
              @html.p(
                "The repair was undone. Each file has the bytes from before.",
              ),
            ],
            is_status=true,
          ),
        )
      } else {
        let heading = if total > 0 {
          "\{@ui.count_text(total, "record", "records")} repaired. "
        } else {
          "Private ledger repaired. "
        }
        let body : Array[@html.Html] = [
          @html.p([
            @html.strong(heading),
            @html.text(manual_repair_summary(rep)),
          ]),
          @html.p("You can undo this until somebody adds a record."),
          problem_note(problem),
        ]
        if rep.records_set_aside > 0 || rep.set_aside_discoveries > 0 {
          let preparing_agent = model.ledger_repair.prompt_request is Some(_)
          body.push(
            @html.div(class="mc-rm-buttons", [
              button_when(
                can_act && !preparing_agent,
                emit(LedgerRepair(AskAgentRequested(project))),
                icon_text(
                  Bot,
                  if preparing_agent {
                    "Preparing…"
                  } else {
                    "Find what was lost with an agent"
                  },
                ),
                id=@state.ledger_repair_roadmap_agent_id,
              ),
            ]),
          )
        }
        notes.push(
          note(
            Check,
            Good,
            body,
            action=button_when(
              can_act,
              emit(LedgerRepair(UndoManualRequested)),
              @html.text(if undoing { "Undoing…" } else { "Undo" }),
              id=@state.ledger_repair_undo_btn_id,
            ),
            is_status=true,
          ),
        )
      }
      return notes
    }
    Some(AutoUndone(project=owner)) if owner == project => {
      notes.push(
        note(
          Check,
          Good,
          [
            @html.p(
              "The automatic repair was undone. Each file has the bytes from before.",
            ),
          ],
          is_status=true,
        ),
      )
      return notes
    }
    _ => ()
  }
  if model.ledger_repair.check_of(project) is Some(check) &&
    check.last_auto_repair is Some(auto_rep) &&
    auto_rep.undone_at is None {
    let text = if auto_rep.records_restored > 0 {
      "Mission Control restored \{@ui.count_text(auto_rep.records_restored, "damaged record", "damaged records")} from the shared records. Nothing was lost."
    } else {
      "Mission Control repaired the private ledger automatically. Nothing was lost."
    }
    let problem : String? = match model.ledger_repair.auto_undo_problem {
      Some((owner, msg)) if owner == project => Some(msg)
      _ => None
    }
    notes.push(
      note(
        Check,
        Good,
        [@html.p(text), problem_note(problem)],
        action=button_when(
          can_act,
          emit(LedgerRepair(UndoAutoRequested(project, auto_rep.repair_id))),
          @html.text(if undoing { "Undoing…" } else { "Undo" }),
          id=@state.ledger_repair_auto_undo_btn_id,
        ),
        is_status=true,
      ),
    )
  }
  notes
}
