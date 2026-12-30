// Pure Rabbita UI for `Delivery > Campaigns` (Phase 1a + 1b MVP).
//
// Zero `extern "js"`, zero DOM mutations, zero YAML parsing in the browser:
// - 1-line Resume Header (`Waiting on you · N` | `Expiring soon · M` + `Start deciding · N`)
// - 2 Tabs First: Register (all items, default Needs decision, facets, group-by, Item Drawer)
//   and Commitments (chronological expiry list, Open PR / Copy text, <=2 extension cap).
// - True `<dialog>` Inbox Triage Modal (suppresses global 1-8 strip keys automatically,
//   scoped keyboard triage with `z` undo, live YAML diff preview, single Commit N Decisions CTA,
//   zero single-keystroke `f` paid fix launch).

///|
using @state {
  type CampaignsFilter,
  type CampaignsGroupBy,
  type CampaignsMsg,
  type CampaignsState,
  type CampaignsSubTab,
  type Model,
  type Msg,
}

///|
fn emit_camp(emit : @cmd.Emit[Msg], msg : CampaignsMsg) -> @cmd.Cmd {
  emit(Campaigns(msg))
}

///|
fn severity_chip_class(severity : String) -> String {
  match severity.trim().to_upper() {
    "CRITICAL" | "MAJOR" | "HIGH" => "mc-camp-chip mc-camp-chip-warn"
    _ => "mc-camp-chip"
  }
}

///|
fn stage_chip_class(stage : String) -> String {
  match stage {
    "needs_decision" => "mc-camp-chip mc-camp-chip-action"
    "accepted_risk" => "mc-camp-chip mc-camp-chip-warn"
    "closed" => "mc-camp-chip mc-camp-chip-muted"
    _ => "mc-camp-chip"
  }
}

///|
/// Top-level entry rendered inside `Delivery > Campaigns`.
pub fn view(model : Model, emit : @cmd.Emit[Msg]) -> @html.Html {
  let c = model.campaigns
  if !c.flag_enabled {
    return @html.div(class="mc-camp-empty", [
      @html.p("Campaigns is disabled by feature flag (`hunt_campaigns`)."),
    ])
  }
  @html.div(class="mc-camp-shell", [
    resume_header(c, emit),
    match c.detail {
      Some(detail) => context_strip(detail, emit)
      None => @html.nothing
    },
    if !c.error.is_empty() {
      @html.div(
        class="mc-camp-banner mc-camp-banner-error",
        attrs=@html.Attrs::build().role("alert"),
        [@html.text(c.error)],
      )
    } else {
      @html.nothing
    },
    match c.last_commit {
      Some(res) if res.ok =>
        @html.div(
          class="mc-camp-banner mc-camp-banner-ok",
          attrs=@html.Attrs::build().role("status"),
          [
            @html.strong("Committed "),
            @html.code(
              if res.commit_sha.length() > 8 {
                res.commit_sha[:8].to_owned()
              } else {
                res.commit_sha
              },
            ),
            @html.text(" — " + res.commit_subject),
            if !res.branch_name.is_empty() {
              @html.span(class="mc-camp-chip", "Branch: " + res.branch_name)
            } else {
              @html.nothing
            },
          ],
        )
      _ => @html.nothing
    },
    if !c.staged.is_empty() {
      pending_batch_bar(c, emit)
    } else {
      @html.nothing
    },
    sub_tabs(c, emit),
    match (c.loading, c.detail) {
      (true, None) =>
        @html.p(class="mc-camp-empty", "Loading hunt-bundle.v1 campaign…")
      (false, None) =>
        @html.div(class="mc-camp-empty", [
          @html.p("No hunt-bundle.v1 campaigns found in registered workspaces."),
          @html.p(
            class="mc-camp-muted",
            "Register a workspace containing campaign.yaml + items/*.md or set MC_CAMPAIGNS_DIR.",
          ),
          @html.button(
            type_="button",
            class="mc-camp-btn",
            on_click=emit_camp(emit, LoadList),
            "Refresh campaigns",
          ),
        ])
      (_, Some(detail)) =>
        match c.sub_tab {
          OverviewSubTab => overview_view(detail, emit)
          RegisterSubTab => register_view(c, detail, emit)
          CommitmentsSubTab => commitments_view(c, detail, emit)
          JournalSubTab => journal_view(c, detail, emit)
          HealthSubTab => health_view(detail, emit)
        }
    },
    inbox_triage_dialog(c, emit),
    explain_report_dialog(c, emit),
  ])
}

///|
/// Compact 1-line Resume Header: `Waiting on you · N` | `Expiring soon · M` + CTA.
fn resume_header(c : CampaignsState, emit : @cmd.Emit[Msg]) -> @html.Html {
  let (waiting, expiring, unmatched, title) = match c.detail {
    Some(d) =>
      (
        d.summary.needs_decision_count,
        d.summary.expiring_soon_count,
        d.summary.unmatched_support_reports,
        d.summary.title,
      )
    None => (0, 0, 0, "Campaigns")
  }
  @html.header(class="mc-camp-resume", [
    @html.div(class="mc-camp-resume-left", [
      if c.summaries.length() >= 2 {
        @html.select(
          class="mc-camp-select",
          attrs=@html.Attrs::build().aria_label("Select campaign"),
          on_change=@cmd.Emit(v => emit_camp(emit, SelectCampaign(v))),
          c.summaries
          .iter()
          .map(s => {
            @html.option(
              value=s.id,
              selected=s.id == c.selected_campaign_id,
              s.title,
            )
          })
          .collect(),
        )
      } else {
        @html.strong(class="mc-camp-title", title)
      },
      @html.span(class="mc-camp-metric", "Waiting on you · \{waiting}"),
      @html.span(class="mc-camp-sep", "|"),
      @html.span(class="mc-camp-metric", "Expiring soon · \{expiring}"),
      if unmatched > 0 {
        @html.fragment([
          @html.span(class="mc-camp-sep", "|"),
          @html.span(
            class="mc-camp-metric mc-camp-muted",
            "\{unmatched} unmatched support reports",
          ),
        ])
      } else {
        @html.nothing
      },
    ]),
    @html.div(class="mc-camp-resume-actions", [
      @html.button(
        type_="button",
        class="mc-camp-btn mc-camp-btn-primary",
        disabled=waiting == 0,
        on_click=emit_camp(emit, OpenInboxModal),
        "Start deciding · \{waiting}",
      ),
    ]),
    match c.detail {
      Some(d) => since_last_looked_bar(c, d.history.delta, emit)
      None => @html.nothing
    },
  ])
}

///|
/// Compact "Since you last looked" delta pills with cursor mark & mode toggle.
fn since_last_looked_bar(
  c : CampaignsState,
  delta : @camp.SinceLastLookedDelta,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  if delta.head_sha.is_empty() {
    return @html.nothing
  }
  let mode_lbl = if delta.compare_mode == "last_export" {
    "Since last export"
  } else {
    "Since you last looked"
  }
  let toggle_lbl = if delta.compare_mode == "last_export" {
    "Use cursor"
  } else {
    "Since last export"
  }
  @html.div(class="mc-camp-delta-bar", [
    @html.span(class="mc-camp-muted", mode_lbl + ":"),
    if delta.has_changes {
      @html.fragment([
        if delta.new_items > 0 {
          @html.span(class="mc-camp-chip", "+\{delta.new_items} new")
        } else {
          @html.nothing
        },
        if delta.stage_transitions > 0 {
          @html.span(
            class="mc-camp-chip",
            "\{delta.stage_transitions} transitions",
          )
        } else {
          @html.nothing
        },
        if delta.resurfaced_items > 0 {
          @html.button(
            type_="button",
            class="mc-camp-chip mc-camp-chip-warn mc-camp-chip-btn",
            on_click=emit_camp(emit, JumpToRegisterFilter(ResurfacedFilter)),
            "\{delta.resurfaced_items} resurfaced",
          )
        } else {
          @html.nothing
        },
      ])
    } else {
      @html.span(class="mc-camp-chip mc-camp-chip-ok", "Caught up")
    },
    @html.button(
      type_="button",
      class="mc-camp-btn",
      disabled=c.cursor_saving || !delta.has_changes,
      on_click=emit_camp(emit, MarkCursorCaughtUp),
      "Mark caught up",
    ),
    @html.button(
      type_="button",
      class="mc-camp-btn",
      disabled=c.cursor_saving,
      on_click=emit_camp(emit, ToggleCursorCompareMode),
      toggle_lbl,
    ),
  ])
}

///|
/// 5-tab ARIA tablist (Overview | Register | Commitments | Journal | Health) with arrow-key roving.
fn sub_tabs(c : CampaignsState, emit : @cmd.Emit[Msg]) -> @html.Html {
  let (active_count, commit_count, journal_count) = match c.detail {
    Some(d) =>
      (
        d.summary.active_items,
        d.commitments.length() + d.history.stalled_prs.length(),
        d.history.events.length(),
      )
    None => (0, 0, 0)
  }
  let tabs = CampaignsSubTab::all()
    .iter()
    .map(tab => {
      let active = c.sub_tab == tab
      let label = match tab {
        OverviewSubTab => tab.label()
        RegisterSubTab => "\{tab.label()} (\{active_count})"
        CommitmentsSubTab => "\{tab.label()} (\{commit_count})"
        JournalSubTab => "\{tab.label()} (\{journal_count})"
        HealthSubTab => tab.label()
      }
      @html.button(
        type_="button",
        id=tab.id(),
        class=if active { "mc-camp-subtab active" } else { "mc-camp-subtab" },
        attrs=@html.Attrs::build()
          .role("tab")
          .aria_selected(active.to_string())
          .tabindex(if active { 0 } else { -1 })
          .on_keydown(event => {
            guard !event.is_composing() &&
              !event.ctrl_key() &&
              !event.alt_key() &&
              !event.meta_key() &&
              !event.shift_key() &&
              tab.move_tab(event.key()) is Some(next) else {
              return @cmd.none
            }
            event.prevent_default()
            emit_camp(emit, SubTabChosen(next))
          }),
        on_click=emit_camp(emit, SubTabChosen(tab)),
        label,
      )
    })
    .collect()
  @html.div(
    class="mc-camp-subtabs",
    attrs=@html.Attrs::build().role("tablist").aria_label("Campaign views"),
    tabs,
  )
}

///|
/// Sticky session batch bar showing pending decisions, instant undo, and Commit CTA.
fn pending_batch_bar(c : CampaignsState, emit : @cmd.Emit[Msg]) -> @html.Html {
  let n = c.staged.length()
  let subject = match c.preview {
    Some(p) => p.proposed_commit_subject
    None =>
      @camp.format_id_only_commit_subject(
        c.staged.iter().map(s => s.item_id).collect(),
      )
  }
  @html.div(class="mc-camp-batch-bar", [
    @html.div(class="mc-camp-batch-info", [
      @html.strong("\{n} staged"),
      @html.code(class="mc-camp-subject", subject),
    ]),
    @html.div(class="mc-camp-batch-actions", [
      @html.button(
        type_="button",
        class="mc-camp-btn",
        disabled=c.undo_stack.is_empty(),
        on_click=emit_camp(emit, UndoLastDecision),
        "Undo (z)",
      ),
      @html.button(
        type_="button",
        class="mc-camp-btn",
        on_click=emit_camp(emit, ClearStaged),
        "Discard",
      ),
      @html.button(
        type_="button",
        class="mc-camp-btn mc-camp-btn-primary",
        disabled=c.committing,
        on_click=emit_camp(emit, CommitRequested),
        if c.committing {
          "Committing…"
        } else if n == 1 {
          "Commit 1 Decision"
        } else {
          "Commit \{n} Decisions"
        },
      ),
    ]),
  ])
}

///|
/// Register tab: saved views, search, real-field grouping, dense table of ALL items,
/// and clickable Item Drawer.
fn register_view(
  c : CampaignsState,
  detail : @camp.CampaignDetail,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let items = c.filtered_items()
  let filter_chips = CampaignsFilter::all()
    .iter()
    .map(f => {
      let active = c.filter == f
      let badge = match f {
        NeedsDecisionFilter => " (\{detail.summary.needs_decision_count})"
        ResurfacedFilter => " (\{detail.summary.resurfaced_count})"
        AllActiveFilter => " (\{detail.summary.active_items})"
        RedactedFilter => " (\{detail.summary.redacted_count})"
        SupersededFilter => " (\{detail.summary.superseded_items})"
        _ => ""
      }
      @html.button(
        type_="button",
        class=if active { "mc-camp-pill active" } else { "mc-camp-pill" },
        attrs=@html.Attrs::build().aria_pressed(active.to_string()),
        on_click=emit_camp(emit, FilterChosen(f)),
        f.label() + badge,
      )
    })
    .collect()
  let table_rows = render_register_rows(c, items, emit)
  let all_visible_selected = !items.is_empty() &&
    items.iter().all(it => c.selected_bulk_ids.contains(it.id))
  @html.div(class="mc-camp-register-layout", [
    @html.div(class="mc-camp-register-main", [
      @html.div(class="mc-camp-toolbar", [
        @html.div(
          class="mc-camp-pills",
          attrs=@html.Attrs::build().role("group").aria_label("Saved views"),
          filter_chips,
        ),
        @html.div(class="mc-camp-controls", [
          @html.input(
            input_type=Search,
            class="mc-camp-search",
            value=c.search_query,
            placeholder="Filter ID, title, repo, owner, Jira…",
            attrs=@html.Attrs::build().aria_label("Search campaign items"),
            on_input=@cmd.Emit(v => emit_camp(emit, SearchTyped(v))),
          ),
          @html.select(
            class="mc-camp-select",
            attrs=@html.Attrs::build().aria_label("Group items by"),
            on_change=@cmd.Emit(v => {
              let mode : CampaignsGroupBy = match v {
                "group" => GroupByGroup
                "repo" => GroupByRepo
                "root_cause" => GroupByRootCause
                _ => GroupNone
              }
              emit_camp(emit, GroupByChosen(mode))
            }),
            [
              @html.option(
                value="none",
                selected=c.group_by is GroupNone,
                "Group: None",
              ),
              @html.option(
                value="group",
                selected=c.group_by is GroupByGroup,
                "Group: Area",
              ),
              @html.option(
                value="repo",
                selected=c.group_by is GroupByRepo,
                "Group: Repo",
              ),
              @html.option(
                value="root_cause",
                selected=c.group_by is GroupByRootCause,
                "Group: Root Cause (D15)",
              ),
            ],
          ),
          @html.button(
            type_="button",
            class="mc-camp-btn",
            disabled=c.pr_refreshing,
            on_click=emit_camp(emit, RefreshPrStatusesRequested(true)),
            if c.pr_refreshing {
              "Refreshing PRs…"
            } else {
              "Refresh PRs"
            },
          ),
        ]),
      ]),
      if !c.pr_status_notice.is_empty() {
        @html.div(
          class="mc-camp-banner mc-camp-banner-ok",
          attrs=@html.Attrs::build().role("status"),
          [@html.text(c.pr_status_notice)],
        )
      } else {
        @html.nothing
      },
      if !c.selected_bulk_ids.is_empty() {
        bulk_triage_bar(c, detail.items, emit)
      } else {
        @html.nothing
      },
      @html.div(class="mc-camp-table-wrap", [
        @html.table(class="mc-camp-table", [
          @html.thead([
            @html.tr([
              @html.th(class="mc-camp-col-check", [
                @html.input(
                  input_type=Checkbox,
                  checked=all_visible_selected,
                  attrs=@html.Attrs::build().aria_label(
                    "Select all visible items",
                  ),
                  on_change=@cmd.Emit(_ => {
                    emit_camp(emit, ToggleBulkSelectAllVisible)
                  }),
                ),
              ]),
              @html.th("ID"),
              @html.th("Item"),
              @html.th("Severity / Tier"),
              @html.th("Stage"),
              @html.th("PR"),
              @html.th("Area / Repo"),
              @html.th("Owner"),
              @html.th("Age"),
              @html.th("Rules"),
            ]),
          ]),
          @html.tbody(
            if table_rows.is_empty() {
              [
                @html.tr([
                  @html.td(
                    colspan=10,
                    class="mc-camp-empty-row",
                    "No items match the current view and filter.",
                  ),
                ]),
              ]
            } else {
              table_rows
            },
          ),
        ]),
      ]),
    ]),
    match c.selected_item_id.bind(id => c.find_item(id)) {
      Some(item) => item_drawer(c, item, detail.items, emit)
      None => @html.nothing
    },
  ])
}

///|
fn render_register_rows(
  c : CampaignsState,
  items : Array[@camp.CampaignItem],
  emit : @cmd.Emit[Msg],
) -> Array[@html.Html] {
  let rows : Array[@html.Html] = []
  match c.group_by {
    GroupNone =>
      for item in items {
        rows.push(register_row(c, item, emit))
      }
    GroupByGroup | GroupByRepo | GroupByRootCause => {
      let buckets : Map[String, Array[@camp.CampaignItem]] = Map([])
      let keys : Array[String] = []
      for item in items {
        let key = match c.group_by {
          GroupByGroup =>
            if item.group.is_empty() {
              "(unassigned)"
            } else {
              item.group
            }
          GroupByRepo =>
            if item.repo.is_empty() {
              "(no repo)"
            } else {
              item.repo
            }
          GroupByRootCause =>
            if item.root_cause_id.is_empty() {
              "(no root_cause_id)"
            } else {
              item.root_cause_id
            }
          GroupNone => ""
        }
        match buckets.get(key) {
          Some(arr) => arr.push(item)
          None => {
            buckets[key] = [item]
            keys.push(key)
          }
        }
      }
      keys.sort()
      for key in keys {
        let group_items = buckets.get(key).unwrap_or([])
        let is_rc = c.group_by is GroupByRootCause &&
          key != "(no root_cause_id)"
        let any_inferred = is_rc &&
          group_items
          .iter()
          .any(it => it.root_cause_tier.trim().to_lower() == "inferred")
        let can_collapse = is_rc && !any_inferred && group_items.length() >= 2
        let collapsing = can_collapse && c.cluster_collapse_rc == key
        rows.push(
          @html.tr(class="mc-camp-group-row", [
            @html.td(colspan=10, [
              @html.div(class="mc-camp-group-head", [
                @html.span("\{key} · \{group_items.length()} items"),
                if any_inferred {
                  @html.span(
                    class="mc-camp-chip mc-camp-chip-stale",
                    "Inferred (collapse disabled)",
                  )
                } else if can_collapse && !collapsing {
                  @html.button(
                    type_="button",
                    class="mc-camp-btn",
                    on_click=emit_camp(
                      emit,
                      OpenClusterCollapse(key, group_items[0].id),
                    ),
                    "Collapse \{group_items.length() - 1} duplicates…",
                  )
                } else if collapsing {
                  @html.div(class="mc-camp-inline-row", [
                    @html.span("Keep canonical:"),
                    @html.select(
                      class="mc-camp-select",
                      attrs=@html.Attrs::build().aria_label(
                        "Canonical item for \{key}",
                      ),
                      on_change=@cmd.Emit(v => {
                        emit_camp(emit, ClusterCollapseTargetChosen(v))
                      }),
                      group_items
                      .iter()
                      .map(it => {
                        @html.option(
                          value=it.id,
                          selected=c.cluster_collapse_target == it.id,
                          it.id,
                        )
                      })
                      .collect(),
                    ),
                    @html.button(
                      type_="button",
                      class="mc-camp-btn mc-camp-btn-primary",
                      on_click=emit_camp(emit, ConfirmClusterCollapse(key)),
                      "Confirm Collapse",
                    ),
                    @html.button(
                      type_="button",
                      class="mc-camp-btn",
                      on_click=emit_camp(emit, CancelClusterCollapse),
                      "Cancel",
                    ),
                  ])
                } else {
                  @html.nothing
                },
              ]),
            ]),
          ]),
        )
        for item in group_items {
          rows.push(register_row(c, item, emit))
        }
      }
    }
  }
  rows
}

///|
fn register_row(
  c : CampaignsState,
  item : @camp.CampaignItem,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let eff = c.effective_triage(item)
  let staged = c.staged_for(item.id) is Some(_)
  let selected = c.selected_item_id == Some(item.id)
  let stage = if !eff.status.trim().is_empty() {
    @camp.stage_of(eff.status)
  } else {
    item.stage
  }
  let row_class = if selected {
    "mc-camp-row selected"
  } else if staged {
    "mc-camp-row staged"
  } else {
    "mc-camp-row"
  }
  let bulk_checked = c.selected_bulk_ids.contains(item.id)
  @html.tr(
    class=row_class,
    attrs=@html.Attrs::build().on_click(_ => {
      emit_camp(emit, SelectItem(Some(item.id)))
    }),
    [
      @html.td(
        class="mc-camp-col-check",
        attrs=@html.Attrs::build().on_click(ev => {
          ev.stop_propagation()
          @cmd.none
        }),
        [
          @html.input(
            input_type=Checkbox,
            checked=bulk_checked,
            attrs=@html.Attrs::build().aria_label("Select \{item.id}"),
            on_change=@cmd.Emit(_ => emit_camp(emit, ToggleBulkSelect(item.id))),
          ),
        ],
      ),
      @html.td(class="mc-camp-mono", [
        @html.text(item.id),
        if staged {
          @html.span(class="mc-camp-chip mc-camp-chip-staged", "staged")
        } else {
          @html.nothing
        },
      ]),
      @html.td([
        if item.redacted {
          @html.span(class="mc-camp-chip mc-camp-chip-redacted", "REDACTED")
        } else {
          @html.fragment([
            @html.text(item.title),
            if item.resurfaced {
              @html.span(
                class="mc-camp-chip mc-camp-chip-warn",
                attrs=@html.Attrs::build().title(item.resurfaced_reason),
                "Resurfaced",
              )
            } else {
              @html.nothing
            },
            if !item.live_runs.is_empty() {
              let first_run = item.live_runs[0]
              @html.span(
                class=if first_run.open_blocked_count > 0 ||
                  first_run.status == "Blocked" {
                  "mc-camp-chip mc-camp-chip-redacted"
                } else {
                  "mc-camp-chip mc-camp-chip-action"
                },
                "Run: \{first_run.status}",
              )
            } else {
              @html.nothing
            },
          ])
        },
      ]),
      @html.td([
        @html.span(class=severity_chip_class(item.severity), item.severity),
        @html.span(class="mc-camp-chip", item.tier),
      ]),
      @html.td([
        @html.span(class=stage_chip_class(stage), @camp.stage_label(stage)),
      ]),
      @html.td(
        attrs=@html.Attrs::build().on_click(ev => {
          ev.stop_propagation()
          @cmd.none
        }),
        [
          if item.redacted {
            @html.span(class="mc-camp-muted", "—")
          } else {
            pr_status_chip(item.fix_pr, item.pr_status, true)
          },
        ],
      ),
      @html.td(class="mc-camp-muted", "\{item.group} / \{item.repo}"),
      @html.td(if eff.owner.is_empty() { "—" } else { eff.owner }),
      @html.td(class="mc-camp-num", [
        match item.aging {
          Some(ag) =>
            @html.span(
              class="mc-camp-aging-cell",
              attrs=@html.Attrs::build().title(ag.reason),
              [
                @html.text("\{ag.days_in_state}d"),
                if ag.level == "red" {
                  @html.span(
                    class="mc-camp-chip mc-camp-chip-redacted",
                    "Overdue",
                  )
                } else if ag.level == "amber" {
                  @html.span(class="mc-camp-chip mc-camp-chip-warn", "Stale")
                } else {
                  @html.nothing
                },
              ],
            )
          None => @html.text("\{item.age_days}d")
        },
      ]),
      @html.td([
        if item.findings.is_empty() {
          @html.span(class="mc-camp-muted", "0")
        } else {
          @html.span(
            class="mc-camp-chip mc-camp-chip-warn",
            "\{item.findings.length()}",
          )
        },
      ]),
    ],
  )
}

///|
/// Formats an ISO-8601 `observed_at` timestamp into a compact readable clock
/// tag (`YYYY-MM-DD HH:MMZ`) without dropping date precision.
fn compact_observed_at(raw : String) -> String {
  let clean = raw.trim().to_owned()
  if clean.length() >= 16 && clean.contains("T") {
    let date_part = clean[:10].to_owned()
    let time_part = clean[11:16].to_owned()
    "\{date_part} \{time_part}Z"
  } else {
    clean
  }
}

///|
/// Renders live or cached GitHub PR status chips (`state`, `checks`, `review`,
/// and visible `observed_at` / dashed `Cached` indicator on GitHub outages).
fn pr_status_chip(
  pr_url : String,
  status : @camp.PrStatusSnapshot?,
  compact : Bool,
) -> @html.Html {
  let url = pr_url.trim().to_owned()
  if url.is_empty() {
    return if compact {
      @html.span(class="mc-camp-muted", "—")
    } else {
      @html.nothing
    }
  }
  let pr_num_lbl = match @camp.parse_github_pr_url(url) {
    Some((_, _, num)) => "PR #\{num}"
    None => "PR"
  }
  match status {
    None =>
      @html.a(
        href=url,
        target=Blank,
        class="mc-camp-link mc-camp-pr-link",
        if compact {
          "\{pr_num_lbl} ↗"
        } else {
          "Open \{pr_num_lbl} ↗"
        },
      )
    Some(ps) => {
      let state_cls = match ps.state.trim().to_upper() {
        "MERGED" => "mc-camp-chip mc-camp-chip-ok"
        "CLOSED" => "mc-camp-chip mc-camp-chip-muted"
        _ =>
          if ps.is_draft {
            "mc-camp-chip mc-camp-chip-muted"
          } else {
            "mc-camp-chip mc-camp-chip-action"
          }
      }
      let checks_lbl = ps.checks_label()
      let checks_cls = match ps.checks_state.trim().to_upper() {
        "PASSED" => "mc-camp-chip mc-camp-chip-ok"
        "FAILED" => "mc-camp-chip mc-camp-chip-redacted"
        "PENDING" => "mc-camp-chip mc-camp-chip-warn"
        _ => "mc-camp-chip"
      }
      let review_lbl = ps.review_label()
      let obs = compact_observed_at(ps.observed_at)
      @html.div(class="mc-camp-pr-group", [
        @html.a(
          href=url,
          target=Blank,
          class=state_cls + " mc-camp-pr-anchor",
          "\{pr_num_lbl} · \{ps.state_label()} ↗",
        ),
        if !checks_lbl.is_empty() {
          @html.span(class=checks_cls, checks_lbl)
        } else {
          @html.nothing
        },
        if !compact && !review_lbl.is_empty() {
          @html.span(class="mc-camp-chip", review_lbl)
        } else {
          @html.nothing
        },
        if ps.stale {
          @html.span(
            class="mc-camp-chip mc-camp-chip-stale",
            attrs=@html.Attrs::build().title(
              if ps.error.is_empty() {
                "Served from last-good cache"
              } else {
                ps.error
              },
            ),
            "Cached",
          )
        } else {
          @html.nothing
        },
        if !compact && !obs.is_empty() {
          @html.span(class="mc-camp-muted mc-camp-num", "obs \{obs}")
        } else {
          @html.nothing
        },
      ])
    }
  }
}

///|
/// Sticky manual multi-select Bulk Triage Action Bar (explicit user selection +
/// confirm guard above 3 items + single atomic undo step).
fn bulk_triage_bar(
  c : CampaignsState,
  all_items : Array[@camp.CampaignItem],
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let n = c.selected_bulk_ids.length()
  let dup_options : Array[@html.Html] = [
    @html.option(
      value="",
      selected=c.draft.duplicate_of.is_empty(),
      "Duplicate of…",
    ),
  ]
  for other in all_items {
    let label = if other.redacted {
      "\{other.id} — REDACTED"
    } else {
      "\{other.id} — \{other.title}"
    }
    dup_options.push(
      @html.option(
        value=other.id,
        selected=c.draft.duplicate_of == other.id,
        label,
      ),
    )
  }
  @html.div(
    class="mc-camp-bulk-bar",
    attrs=@html.Attrs::build().role("region").aria_label("Bulk triage actions"),
    [
      @html.div(class="mc-camp-bulk-head", [
        @html.strong("\{n} selected"),
        @html.button(
          type_="button",
          class="mc-camp-btn",
          on_click=emit_camp(emit, ClearBulkSelection),
          "Clear",
        ),
        @html.span(
          class="mc-camp-muted",
          "Manual bulk triage stages all \{n} items into one atomic undo & session commit.",
        ),
      ]),
      @html.div(class="mc-camp-bulk-inputs", [
        @html.input(
          class="mc-camp-input",
          value=c.draft.reason,
          placeholder="Reason (required for Accept Risk / Defer / Reject)…",
          attrs=@html.Attrs::build().aria_label("Bulk triage reason"),
          on_input=@cmd.Emit(v => emit_camp(emit, DraftReasonTyped(v))),
        ),
        @html.input(
          class="mc-camp-input",
          value=c.draft.expires_on,
          placeholder="Expires on (YYYY-MM-DD)",
          attrs=@html.Attrs::build().aria_label("Bulk accepted risk expiry"),
          on_input=@cmd.Emit(v => emit_camp(emit, DraftExpiresOnTyped(v))),
        ),
        @html.input(
          class="mc-camp-input",
          value=c.draft.owner,
          placeholder="Owner (optional)",
          attrs=@html.Attrs::build().aria_label("Bulk owner"),
          on_input=@cmd.Emit(v => emit_camp(emit, DraftOwnerTyped(v))),
        ),
        @html.select(
          class="mc-camp-select",
          attrs=@html.Attrs::build().aria_label("Bulk duplicate target"),
          on_change=@cmd.Emit(v => emit_camp(emit, DraftDuplicateOfTyped(v))),
          dup_options,
        ),
      ]),
      if !c.bulk_error.is_empty() {
        @html.p(
          class="mc-camp-error-text",
          attrs=@html.Attrs::build().role("alert"),
          c.bulk_error,
        )
      } else {
        @html.nothing
      },
      if !c.bulk_confirm_action.is_empty() {
        @html.div(
          class="mc-camp-bulk-confirm",
          attrs=@html.Attrs::build().role("alert"),
          [
            @html.strong(
              "Confirm bulk '\{c.bulk_confirm_action}' across \{n} selected items?",
            ),
            @html.button(
              type_="button",
              class="mc-camp-btn mc-camp-btn-primary",
              on_click=emit_camp(
                emit,
                BulkActionConfirmed(c.bulk_confirm_action),
              ),
              "Confirm (\{n})",
            ),
            @html.button(
              type_="button",
              class="mc-camp-btn",
              on_click=emit_camp(emit, BulkActionCancelled),
              "Cancel",
            ),
          ],
        )
      } else {
        @html.div(class="mc-camp-action-row", [
          @html.button(
            type_="button",
            class="mc-camp-btn mc-camp-btn-primary",
            on_click=emit_camp(emit, BulkActionRequested("approved")),
            "Approve (\{n})",
          ),
          @html.button(
            type_="button",
            class="mc-camp-btn",
            on_click=emit_camp(emit, BulkActionRequested("accepted_risk")),
            "Accept Risk",
          ),
          @html.button(
            type_="button",
            class="mc-camp-btn",
            on_click=emit_camp(emit, BulkActionRequested("deferred")),
            "Defer",
          ),
          @html.button(
            type_="button",
            class="mc-camp-btn",
            on_click=emit_camp(emit, BulkActionRequested("rejected")),
            "Reject",
          ),
          @html.button(
            type_="button",
            class="mc-camp-btn",
            on_click=emit_camp(emit, BulkActionRequested("duplicate")),
            "Duplicate of…",
          ),
          @html.button(
            type_="button",
            class="mc-camp-btn",
            on_click=emit_camp(emit, BulkActionRequested("assign_owner")),
            "Assign Owner",
          ),
        ])
      },
    ],
  )
}

///|
/// Item Drawer: full details, REDACTED hard-lock, Jira prefill + manual `triage.jira_key`,
/// owner, manual `triage.duplicate_of` picker, and direct triage staging.
fn item_drawer(
  c : CampaignsState,
  item : @camp.CampaignItem,
  all_items : Array[@camp.CampaignItem],
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let d = c.draft
  let jira_url = @camp.jira_prefill_url("", item)
  let dup_options : Array[@html.Html] = [
    @html.option(
      value="",
      selected=d.duplicate_of.is_empty(),
      "Select target item…",
    ),
  ]
  for other in all_items {
    if other.id != item.id {
      let label = if other.redacted {
        "\{other.id} — REDACTED"
      } else {
        "\{other.id} — \{other.title}"
      }
      dup_options.push(
        @html.option(value=other.id, selected=d.duplicate_of == other.id, label),
      )
    }
  }
  @html.aside(
    class="mc-camp-drawer",
    attrs=@html.Attrs::build().aria_label("Item details for \{item.id}"),
    [
      @html.header(class="mc-camp-drawer-head", [
        @html.div([
          @html.code(item.id),
          @html.h2(
            class="mc-camp-drawer-title",
            if item.redacted {
              "REDACTED"
            } else {
              item.title
            },
          ),
        ]),
        @html.button(
          type_="button",
          class="mc-camp-btn",
          attrs=@html.Attrs::build().aria_label("Close item drawer"),
          on_click=emit_camp(emit, SelectItem(None)),
          @assets.decorative_icon(Close),
        ),
      ]),
      explain_diff_bar(c, item, "drawer", emit),
      if item.resurfaced && !item.resurfaced_reason.is_empty() {
        @html.div(
          class="mc-camp-resurfaced-box",
          attrs=@html.Attrs::build().role("status"),
          [
            @html.strong("Resurfaced into Needs decision"),
            @html.p(item.resurfaced_reason),
          ],
        )
      } else {
        @html.nothing
      },
      if !item.redacted && !item.fix_pr.trim().is_empty() {
        @html.div(class="mc-camp-drawer-pr", [
          pr_status_chip(item.fix_pr, item.pr_status, false),
        ])
      } else {
        @html.nothing
      },
      drawer_live_runs_section(c, item, emit),
      drawer_locations_and_rubric(c, item),
      drawer_verification_section(c, item, emit),
      if item.redacted {
        @html.div(class="mc-camp-redacted-box", [
          @html.strong("Restricted item (REDACTED)"),
          @html.p(
            "Title and full evidence are withheld. Fix-agent launch is hard-blocked on redacted items, and git commit subjects include IDs only.",
          ),
          if !item.access_request_url.is_empty() {
            @html.a(
              href=item.access_request_url,
              target=Blank,
              class="mc-camp-link",
              "Request access ↗",
            )
          } else {
            @html.nothing
          },
        ])
      } else {
        @html.div(class="mc-camp-body-sections", [
          if !item.symptom.is_empty() {
            @html.div([@html.h3("Symptom"), @html.p(item.symptom)])
          } else {
            @html.nothing
          },
          if !item.impact.is_empty() {
            @html.div([@html.h3("Impact"), @html.p(item.impact)])
          } else {
            @html.nothing
          },
          if !item.proposed_fix.is_empty() {
            @html.div([@html.h3("Proposed Fix"), @html.p(item.proposed_fix)])
          } else if !item.raw_body.is_empty() {
            @html.pre(class="mc-camp-pre", item.raw_body)
          } else {
            @html.nothing
          },
        ])
      },
      if !item.findings.is_empty() {
        @html.div(class="mc-camp-findings", [
          @html.h3("Inline rule findings (\{item.findings.length()})"),
          @html.ul(
            item.findings
            .iter()
            .map(f => {
              @html.li([@html.code(f.rule_id), @html.text(": " + f.message)])
            })
            .collect(),
          ),
        ])
      } else {
        @html.nothing
      },
      @html.div(class="mc-camp-form", [
        @html.label([
          @html.span("Owner"),
          @html.input(
            class="mc-camp-input",
            value=d.owner,
            placeholder="e.g. alex",
            on_input=@cmd.Emit(v => emit_camp(emit, DraftOwnerTyped(v))),
          ),
        ]),
        @html.label([
          @html.span("Jira key (manual paste)"),
          @html.div(class="mc-camp-inline-row", [
            @html.input(
              class="mc-camp-input",
              value=d.jira_key,
              placeholder="e.g. BUG-1234",
              on_input=@cmd.Emit(v => emit_camp(emit, DraftJiraKeyTyped(v))),
            ),
            @html.a(
              href=jira_url,
              target=Blank,
              class="mc-camp-link",
              "Prefill Jira ↗",
            ),
          ]),
        ]),
        @html.label([
          @html.span("Duplicate of (writes human triage.duplicate_of)"),
          @html.select(
            class="mc-camp-select",
            on_change=@cmd.Emit(v => emit_camp(emit, DraftDuplicateOfTyped(v))),
            dup_options,
          ),
        ]),
        @html.label([
          @html.span("Reason (required for Accept Risk / Defer / Reject)"),
          @html.input(
            class="mc-camp-input",
            value=d.reason,
            placeholder="Short decision rationale…",
            on_input=@cmd.Emit(v => emit_camp(emit, DraftReasonTyped(v))),
          ),
        ]),
        @html.label([
          @html.span("Expires on (YYYY-MM-DD for Accepted Risk)"),
          @html.input(
            class="mc-camp-input",
            value=d.expires_on,
            placeholder="2027-02-01",
            on_input=@cmd.Emit(v => emit_camp(emit, DraftExpiresOnTyped(v))),
          ),
        ]),
        if !d.validation_error.is_empty() {
          @html.p(
            class="mc-camp-error-text",
            attrs=@html.Attrs::build().role("alert"),
            d.validation_error,
          )
        } else {
          @html.nothing
        },
        @html.div(class="mc-camp-action-row", [
          @html.button(
            type_="button",
            class="mc-camp-btn mc-camp-btn-primary",
            on_click=emit_camp(emit, StageDecision(item.id, "approved")),
            "Approve",
          ),
          @html.button(
            type_="button",
            class="mc-camp-btn",
            on_click=emit_camp(emit, StageDecision(item.id, "accepted_risk")),
            "Accept Risk",
          ),
          @html.button(
            type_="button",
            class="mc-camp-btn",
            on_click=emit_camp(emit, StageDecision(item.id, "deferred")),
            "Defer",
          ),
          @html.button(
            type_="button",
            class="mc-camp-btn",
            on_click=emit_camp(emit, StageDecision(item.id, "rejected")),
            "Reject",
          ),
          @html.button(
            type_="button",
            class="mc-camp-btn",
            on_click=emit_camp(emit, StageDecision(item.id, "duplicate")),
            "Mark Duplicate",
          ),
        ]),
      ]),
    ],
  )
}

///|
/// D18 LiveRunService links + explicitly confirmed Fix Run launch control
/// (hard-disabled on redacted items, never single-keystroke `f`).
fn drawer_live_runs_section(
  c : CampaignsState,
  item : @camp.CampaignItem,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  if item.redacted {
    return @html.div(class="mc-camp-drawer-runs", [
      @html.button(
        type_="button",
        class="mc-camp-btn",
        disabled=true,
        attrs=@html.Attrs::build().aria_describedby(
          "mc-camp-fixrun-lock-\{item.id}",
        ),
        "Launch Fix Run…",
      ),
      @html.span(
        id="mc-camp-fixrun-lock-\{item.id}",
        class="mc-camp-muted",
        "Disabled for redacted item",
      ),
    ])
  }
  let confirming = c.fix_run_confirm_item == item.id
  @html.div(class="mc-camp-drawer-runs", [
    if !item.live_runs.is_empty() {
      @html.div(class="mc-camp-run-list", [
        @html.h3("Linked live runs (\{item.live_runs.length()})"),
        @html.ul(
          item.live_runs
          .iter()
          .map(lr => {
            let blocked_txt = if lr.open_blocked_count > 0 {
              " · \{lr.open_blocked_count} blockers"
            } else {
              ""
            }
            @html.li([
              @html.code(lr.run_id),
              @html.text(" · \{lr.workflow} (\{lr.stage}) — "),
              @html.strong(lr.status + blocked_txt),
            ])
          })
          .collect(),
        ),
      ])
    } else {
      @html.nothing
    },
    if confirming {
      @html.div(
        class="mc-camp-bulk-confirm",
        attrs=@html.Attrs::build().role("alert"),
        [
          @html.strong("Start fix workflow run for \{item.id}?"),
          @html.button(
            type_="button",
            class="mc-camp-btn mc-camp-btn-primary",
            disabled=c.fix_run_launching,
            on_click=emit_camp(emit, ConfirmFixRunLaunch(item.id)),
            if c.fix_run_launching {
              "Starting…"
            } else {
              "Confirm Launch"
            },
          ),
          @html.button(
            type_="button",
            class="mc-camp-btn",
            on_click=emit_camp(emit, CancelFixRunConfirm),
            "Cancel",
          ),
        ],
      )
    } else {
      @html.button(
        type_="button",
        class="mc-camp-btn",
        disabled=c.fix_run_launching,
        on_click=emit_camp(emit, RequestFixRunConfirm(item.id)),
        "Launch Fix Run…",
      )
    },
    if !c.fix_run_notice.is_empty() {
      @html.p(
        class="mc-camp-muted",
        attrs=@html.Attrs::build().role("status"),
        c.fix_run_notice,
      )
    } else {
      @html.nothing
    },
  ])
}

///|
/// D9 commit-pinned code locations and D14 rank rubric provenance disclosure.
fn drawer_locations_and_rubric(
  c : CampaignsState,
  item : @camp.CampaignItem,
) -> @html.Html {
  let rubric = match c.detail {
    Some(d) => d.history.rank_rubric
    None => @camp.RankRubric::empty()
  }
  let has_locs = !item.redacted && !item.locations.is_empty()
  let has_rubric = !rubric.formula.is_empty() || !rubric.weights.is_empty()
  if !has_locs && !has_rubric {
    return @html.nothing
  }
  @html.div(class="mc-camp-provenance", [
    if has_locs {
      @html.div([
        @html.h3("Pinned code locations"),
        @html.ul(
          item.locations
          .iter()
          .map(loc => {
            let short_sha = if loc.commit.length() > 8 {
              loc.commit[:8].to_owned()
            } else {
              loc.commit
            }
            let loc_lbl = if loc.line > 0 {
              "\{loc.file}:\{loc.line}"
            } else {
              loc.file
            }
            let sha_suffix = if short_sha.is_empty() {
              ""
            } else {
              " @ \{short_sha}"
            }
            @html.li([
              if !loc.url.is_empty() {
                @html.a(
                  href=loc.url,
                  target=Blank,
                  class="mc-camp-link mc-camp-mono",
                  "\{loc_lbl}\{sha_suffix} ↗",
                )
              } else {
                @html.code("\{loc_lbl}\{sha_suffix}")
              },
            ])
          })
          .collect(),
        ),
      ])
    } else {
      @html.nothing
    },
    if has_rubric {
      @html.details(class="mc-camp-rubric", [
        @html.summary("Why rank #\{item.rank}?"),
        if !rubric.formula.is_empty() {
          @html.p([@html.code(rubric.formula)])
        } else {
          @html.nothing
        },
        if !rubric.weights.is_empty() {
          @html.ul(
            rubric.weights
            .iter()
            .map(pair => @html.li("\{pair.0}: \{pair.1}"))
            .collect(),
          )
        } else {
          @html.nothing
        },
      ])
    } else {
      @html.nothing
    },
  ])
}

///|
/// D17 Per-Kind Post-Deploy Verification panel inside Item Drawer.
fn drawer_verification_section(
  c : CampaignsState,
  item : @camp.CampaignItem,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let eff = c.effective_triage(item)
  let (req_method, policy_desc) = @camp.verification_policy_for_kind(item.kind)
  @html.div(class="mc-camp-verify-box", [
    @html.h3("Post-Deploy Verification (\{item.kind})"),
    @html.p(class="mc-camp-muted", policy_desc),
    match eff.verification {
      Some(ver) =>
        @html.div(class="mc-camp-banner mc-camp-banner-ok", [
          @html.strong("Verified (\{ver.method_}) "),
          if !ver.verified_at.is_empty() {
            @html.span("· \{ver.verified_at} ")
          } else {
            @html.nothing
          },
          if !ver.validation_evidence.is_empty() {
            @html.a(
              href=ver.validation_evidence,
              target=Blank,
              class="mc-camp-link",
              "Evidence ↗",
            )
          } else {
            @html.nothing
          },
        ])
      None => @html.nothing
    },
    @html.div(class="mc-camp-form", [
      @html.label([
        @html.span("Validation evidence URL (https:// required)"),
        @html.input(
          class="mc-camp-input",
          value=c.draft.verify_evidence,
          placeholder="https://observe.example.invalid/dashboards/...",
          on_input=@cmd.Emit(v => emit_camp(emit, DraftVerifyEvidenceTyped(v))),
        ),
      ]),
      @html.label([
        @html.span("Verified by"),
        @html.input(
          class="mc-camp-input",
          value=c.draft.verify_by,
          placeholder="e.g. alex",
          on_input=@cmd.Emit(v => emit_camp(emit, DraftVerifyByTyped(v))),
        ),
      ]),
      @html.label([
        @html.span("Deploy SHA (optional)"),
        @html.input(
          class="mc-camp-input",
          value=c.draft.verify_deploy_sha,
          placeholder="e.g. a1b2c3d",
          on_input=@cmd.Emit(v => emit_camp(emit, DraftVerifyDeployShaTyped(v))),
        ),
      ]),
      @html.label([
        @html.span("Verification note (\{req_method})"),
        @html.input(
          class="mc-camp-input",
          value=c.draft.verify_note,
          placeholder="Short verification outcome…",
          on_input=@cmd.Emit(v => emit_camp(emit, DraftVerifyNoteTyped(v))),
        ),
      ]),
      @html.button(
        type_="button",
        class="mc-camp-btn",
        on_click=emit_camp(emit, StageVerification(item.id)),
        "Stage Verification",
      ),
    ]),
  ])
}

///|
/// Commitments tab: chronological sorted expiry list, stalled open PRs (7d+)
/// with Open PR / Copy nudge text, and "Where work is stuck" clusters.
fn commitments_view(
  c : CampaignsState,
  detail : @camp.CampaignDetail,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let stalled_prs = detail.history.stalled_prs
  let stuck_clusters = detail.history.stuck_clusters
  if detail.commitments.is_empty() &&
    stalled_prs.is_empty() &&
    stuck_clusters.is_empty() {
    return @html.p(
      class="mc-camp-empty",
      "No active accepted-risk expiries, stalled PRs, or stuck clusters in this campaign.",
    )
  }
  let rows = detail.commitments
    .iter()
    .map(row => {
      let copy_id = "mc-camp-copy-" + row.item_id
      let copy_payload = "[\{row.item_id}] Accepted risk expires \{row.expires_on} (owner: \{row.owner}, extensions: \{row.extended_count}/\{@camp.max_risk_extensions})"
      @html.tr([
        @html.td(
          class="mc-camp-num",
          if row.expires_on.is_empty() {
            "No date"
          } else {
            row.expires_on
          },
        ),
        @html.td(class="mc-camp-mono", row.item_id),
        @html.td(if row.redacted { "REDACTED" } else { row.title }),
        @html.td(if row.owner.is_empty() { "—" } else { row.owner }),
        @html.td(row.reason),
        @html.td(
          class="mc-camp-num",
          "\{row.extended_count}/\{@camp.max_risk_extensions}",
        ),
        @html.td(class="mc-camp-action-cell", [
          if !row.redacted && !row.pr_url.is_empty() {
            pr_status_chip(row.pr_url, row.pr_status, false)
          } else {
            @html.nothing
          },
          @html.button(
            type_="button",
            id=copy_id,
            class="mc-camp-btn",
            on_click=emit_camp(emit, CopyCommitmentText(copy_payload, copy_id)),
            "Copy text",
          ),
          if row.must_decide_again {
            @html.button(
              type_="button",
              class="mc-camp-btn mc-camp-btn-primary",
              on_click=emit_camp(emit, SelectItem(Some(row.item_id))),
              "Decide again",
            )
          } else {
            @html.button(
              type_="button",
              class="mc-camp-btn",
              on_click=emit_camp(emit, ExtendCommitment(row.item_id)),
              "Extend (+1)",
            )
          },
        ]),
      ])
    })
    .collect()
  @html.div(class="mc-camp-commitments", [
    @html.div(class="mc-camp-ext-bar", [
      @html.span(
        class="mc-camp-muted",
        "Extension reason & new expiry (required before clicking Extend; capped at 2 extensions):",
      ),
      @html.input(
        class="mc-camp-input",
        value=c.draft.reason,
        placeholder="Reason for extension…",
        on_input=@cmd.Emit(v => emit_camp(emit, DraftReasonTyped(v))),
      ),
      @html.input(
        class="mc-camp-input",
        value=c.draft.expires_on,
        placeholder="New expires_on (YYYY-MM-DD)",
        on_input=@cmd.Emit(v => emit_camp(emit, DraftExpiresOnTyped(v))),
      ),
    ]),
    if !c.draft.validation_error.is_empty() {
      @html.p(
        class="mc-camp-error-text",
        attrs=@html.Attrs::build().role("alert"),
        c.draft.validation_error,
      )
    } else {
      @html.nothing
    },
    @html.div(class="mc-camp-table-wrap", [
      @html.table(class="mc-camp-table", [
        @html.thead([
          @html.tr([
            @html.th("Expires on"),
            @html.th("ID"),
            @html.th("Item"),
            @html.th("Owner"),
            @html.th("Reason"),
            @html.th("Extensions"),
            @html.th("Actions"),
          ]),
        ]),
        @html.tbody(rows),
      ]),
    ]),
    if !stalled_prs.is_empty() {
      @html.section(class="mc-camp-comm-section", [
        @html.h3(
          class="mc-camp-ov-title",
          "Stalled open PRs (7d+ idle · \{stalled_prs.length()})",
        ),
        @html.div(class="mc-camp-table-wrap", [
          @html.table(class="mc-camp-table", [
            @html.thead([
              @html.tr([
                @html.th("Idle"),
                @html.th("ID"),
                @html.th("Item"),
                @html.th("Owner"),
                @html.th("PR & Actions"),
              ]),
            ]),
            @html.tbody(
              stalled_prs
              .iter()
              .map(sp => {
                let copy_id = "mc-camp-nudge-" + sp.item_id
                let nudge_txt = "[\{sp.item_id}] Fix PR has been idle \{sp.days_idle}d: \{sp.pr_url}"
                @html.tr([
                  @html.td(class="mc-camp-num", "\{sp.days_idle}d"),
                  @html.td(class="mc-camp-mono", sp.item_id),
                  @html.td(sp.title),
                  @html.td(if sp.owner.is_empty() { "—" } else { sp.owner }),
                  @html.td(class="mc-camp-action-cell", [
                    pr_status_chip(sp.pr_url, sp.pr_status, false),
                    @html.button(
                      type_="button",
                      id=copy_id,
                      class="mc-camp-btn",
                      on_click=emit_camp(
                        emit,
                        CopyCommitmentText(nudge_txt, copy_id),
                      ),
                      "Copy nudge",
                    ),
                  ]),
                ])
              })
              .collect(),
            ),
          ]),
        ]),
      ])
    } else {
      @html.nothing
    },
    if !stuck_clusters.is_empty() {
      @html.section(class="mc-camp-comm-section", [
        @html.h3(
          class="mc-camp-ov-title",
          "Where work is stuck (\{stuck_clusters.length()} clusters)",
        ),
        @html.div(class="mc-camp-table-wrap", [
          @html.table(class="mc-camp-table", [
            @html.thead([
              @html.tr([
                @html.th("Cluster"),
                @html.th("Stale"),
                @html.th("Overdue / Stale breakdown"),
                @html.th("Action"),
              ]),
            ]),
            @html.tbody(
              stuck_clusters
              .iter()
              .map(cl => {
                let gmode : CampaignsGroupBy = if cl.bucket_kind == "repo" {
                  GroupByRepo
                } else {
                  GroupByGroup
                }
                @html.tr([
                  @html.td("\{cl.bucket_kind}: \{cl.bucket_name}"),
                  @html.td(class="mc-camp-num", "\{cl.stale_count}"),
                  @html.td([
                    if cl.red_count > 0 {
                      @html.span(
                        class="mc-camp-chip mc-camp-chip-redacted",
                        "\{cl.red_count} overdue",
                      )
                    } else {
                      @html.nothing
                    },
                    if cl.amber_count > 0 {
                      @html.span(
                        class="mc-camp-chip mc-camp-chip-warn",
                        "\{cl.amber_count} stale",
                      )
                    } else {
                      @html.nothing
                    },
                  ]),
                  @html.td([
                    @html.button(
                      type_="button",
                      class="mc-camp-btn",
                      on_click=emit_camp(
                        emit,
                        JumpToRegisterBucket(gmode, cl.bucket_name),
                      ),
                      "Inspect",
                    ),
                  ]),
                ])
              })
              .collect(),
            ),
          ]),
        ]),
      ])
    } else {
      @html.nothing
    },
  ])
}

///|
/// True HTML `<dialog>` Inbox Triage Modal:
/// - Automatically suppresses MC's global `1`-`8` strip shortcuts via `shortcuts.mbt`!
/// - Scoped single-key shortcuts: `a` Approve, `r` Accept Risk, `d` Defer, `x` Reject,
///   `u` Duplicate, `n`/`]` Next, `[` Prev, `z` Undo.
/// - ZERO single-keystroke `f` fix-agent launch!
/// - Live pending YAML diff preview + single "Commit N Decisions" button.
fn inbox_triage_dialog(c : CampaignsState, emit : @cmd.Emit[Msg]) -> @html.Html {
  let queue = c.inbox_queue()
  let current_item : @camp.CampaignItem? = if !queue.is_empty() {
    let idx = if c.inbox_index < queue.length() { c.inbox_index } else { 0 }
    Some(queue[idx])
  } else {
    None
  }
  @rui.dialog(
    id=@state.DialogElement::CampaignsModalElement.id(),
    closedby="any",
    show_close=false,
    on_close=@cmd.Emit(_ => emit(DialogClosed(CampaignsModalElement))),
    attrs=@html.Attrs::build()
      .aria_label("Campaign Inbox Triage")
      .on_keydown(event => {
        guard c.modal_open &&
          !c.explain.viewer_open &&
          !event.is_composing() &&
          !event.ctrl_key() &&
          !event.alt_key() &&
          !event.meta_key() else {
          return @cmd.none
        }
        // Only handle bare single-key shortcuts when not inside text fields.
        match (event.key(), current_item) {
          ("z" | "Z", _) => {
            event.prevent_default()
            emit_camp(emit, UndoLastDecision)
          }
          ("n" | "N" | "]", _) => {
            event.prevent_default()
            emit_camp(emit, InboxNext)
          }
          ("[", _) => {
            event.prevent_default()
            emit_camp(emit, InboxPrev)
          }
          ("a" | "A", Some(item)) => {
            event.prevent_default()
            emit_camp(emit, StageDecision(item.id, "approved"))
          }
          ("r" | "R", Some(_)) => {
            event.prevent_default()
            emit_camp(emit, InboxChooseAction("accepted_risk"))
          }
          ("d" | "D", Some(_)) => {
            event.prevent_default()
            emit_camp(emit, InboxChooseAction("deferred"))
          }
          ("x" | "X", Some(_)) => {
            event.prevent_default()
            emit_camp(emit, InboxChooseAction("rejected"))
          }
          ("u" | "U", Some(_)) => {
            event.prevent_default()
            emit_camp(emit, InboxChooseAction("duplicate"))
          }
          _ => @cmd.none
        }
      }),
    style=[
      "width:min(calc(100% - 2rem),52rem);max-width:none;max-height:calc(100dvh - 4rem);padding:0",
    ],
    if !c.modal_open {
      @html.nothing
    } else {
      @html.div(class="mc-camp-modal", [
        @html.header(class="mc-camp-modal-head", [
          @html.div([
            @html.h2(class="mc-camp-modal-title", "Inbox Triage"),
            @html.span(
              class="mc-camp-muted",
              "Keys: a Approve · r Accept Risk · d Defer · x Reject · u Duplicate · n/[/] Skip · z Undo",
            ),
          ]),
          @html.button(
            type_="button",
            class="mc-camp-btn",
            on_click=emit_camp(emit, CloseInboxModal),
            "Done",
          ),
        ]),
        @html.div(class="mc-camp-modal-body", [
          match current_item {
            None =>
              @html.p(
                class="mc-camp-empty",
                "Queue clear! All items needing decision have been triaged.",
              )
            Some(item) =>
              @html.div(class="mc-camp-modal-card", [
                @html.div(class="mc-camp-modal-meta", [
                  @html.strong(
                    "\{c.inbox_index + 1} / \{queue.length()} · \{item.id}",
                  ),
                  @html.span(
                    class=severity_chip_class(item.severity),
                    item.severity,
                  ),
                  @html.span(class="mc-camp-chip", item.tier),
                  if item.redacted {
                    @html.span(
                      class="mc-camp-chip mc-camp-chip-redacted",
                      "REDACTED (fix launch locked)",
                    )
                  } else {
                    @html.nothing
                  },
                ]),
                @html.h3(
                  class="mc-camp-modal-item-title",
                  if item.redacted {
                    "REDACTED"
                  } else {
                    item.title
                  },
                ),
                if !item.symptom.is_empty() {
                  @html.p(item.symptom)
                } else {
                  @html.nothing
                },
                if !item.redacted && !item.fix_pr.trim().is_empty() {
                  @html.div(class="mc-camp-drawer-pr", [
                    pr_status_chip(item.fix_pr, item.pr_status, false),
                  ])
                } else {
                  @html.nothing
                },
                explain_diff_bar(c, item, "inbox", emit),
                @html.div(class="mc-camp-form-compact", [
                  @html.input(
                    class="mc-camp-input",
                    value=c.draft.reason,
                    placeholder="Reason (required for Accept Risk / Defer / Reject)…",
                    attrs=@html.Attrs::build().on_keydown(ev => {
                      ev.stop_propagation()
                      @cmd.none
                    }),
                    on_input=@cmd.Emit(v => emit_camp(emit, DraftReasonTyped(v))),
                  ),
                  @html.input(
                    class="mc-camp-input",
                    value=c.draft.expires_on,
                    placeholder="Expires on (YYYY-MM-DD)",
                    attrs=@html.Attrs::build().on_keydown(ev => {
                      ev.stop_propagation()
                      @cmd.none
                    }),
                    on_input=@cmd.Emit(v => {
                      emit_camp(emit, DraftExpiresOnTyped(v))
                    }),
                  ),
                  @html.input(
                    class="mc-camp-input",
                    value=c.draft.duplicate_of,
                    placeholder="Duplicate of ID (e.g. HUNT-001)",
                    attrs=@html.Attrs::build().on_keydown(ev => {
                      ev.stop_propagation()
                      @cmd.none
                    }),
                    on_input=@cmd.Emit(v => {
                      emit_camp(emit, DraftDuplicateOfTyped(v))
                    }),
                  ),
                ]),
                if !c.draft.validation_error.is_empty() {
                  @html.p(
                    class="mc-camp-error-text",
                    attrs=@html.Attrs::build().role("alert"),
                    c.draft.validation_error,
                  )
                } else {
                  @html.nothing
                },
                @html.div(class="mc-camp-action-row", [
                  @html.button(
                    type_="button",
                    class="mc-camp-btn mc-camp-btn-primary",
                    on_click=emit_camp(emit, StageDecision(item.id, "approved")),
                    "Approve (a)",
                  ),
                  @html.button(
                    type_="button",
                    class="mc-camp-btn",
                    on_click=emit_camp(
                      emit,
                      StageDecision(item.id, "accepted_risk"),
                    ),
                    "Accept Risk (r)",
                  ),
                  @html.button(
                    type_="button",
                    class="mc-camp-btn",
                    on_click=emit_camp(emit, StageDecision(item.id, "deferred")),
                    "Defer (d)",
                  ),
                  @html.button(
                    type_="button",
                    class="mc-camp-btn",
                    on_click=emit_camp(emit, StageDecision(item.id, "rejected")),
                    "Reject (x)",
                  ),
                  @html.button(
                    type_="button",
                    class="mc-camp-btn",
                    on_click=emit_camp(
                      emit,
                      StageDecision(item.id, "duplicate"),
                    ),
                    "Duplicate (u)",
                  ),
                  @html.button(
                    type_="button",
                    class="mc-camp-btn",
                    on_click=emit_camp(emit, InboxNext),
                    "Skip (n)",
                  ),
                  @html.button(
                    type_="button",
                    class="mc-camp-btn",
                    disabled=c.undo_stack.is_empty(),
                    on_click=emit_camp(emit, UndoLastDecision),
                    "Undo (z)",
                  ),
                ]),
              ])
          },
          match c.preview {
            Some(prev) if !prev.previews.is_empty() =>
              @html.div(class="mc-camp-diff-panel", [
                @html.div(class="mc-camp-diff-head", [
                  @html.strong("Pending YAML diff preview"),
                  @html.code(prev.proposed_commit_subject),
                ]),
                @html.pre(
                  class="mc-camp-pre",
                  prev.previews.iter().map(p => p.diff).collect().join("\n\n"),
                ),
              ])
            _ => @html.nothing
          },
        ]),
        @html.footer(class="mc-camp-modal-foot", [
          @html.span(
            class="mc-camp-muted",
            if c.staged.length() == 1 {
              "1 staged decision in this session"
            } else {
              "\{c.staged.length()} staged decisions in this session"
            },
          ),
          @html.button(
            type_="button",
            class="mc-camp-btn mc-camp-btn-primary",
            disabled=c.staged.is_empty() || c.committing,
            on_click=emit_camp(emit, CommitRequested),
            if c.committing {
              "Committing…"
            } else if c.staged.length() == 1 {
              "Commit 1 Decision"
            } else {
              "Commit \{c.staged.length()} Decisions"
            },
          ),
        ]),
      ])
    },
  )
}

///|
/// Compact per-item `/explain-diff-html` action strip rendered in both the
/// Register Item Drawer and the `<dialog>` Inbox Triage Modal.
/// Hard-locks `redacted: true` items with a visible `aria-describedby` cue.
fn explain_diff_bar(
  c : CampaignsState,
  item : @camp.CampaignItem,
  scope : String,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  if item.redacted {
    let lock_id = "mc-camp-explain-lock-\{scope}-\{item.id}"
    return @html.div(class="mc-camp-explain-bar", [
      @html.button(
        type_="button",
        class="mc-camp-btn",
        disabled=true,
        attrs=@html.Attrs::build().aria_describedby(lock_id),
        "Explain Diff",
      ),
      @html.span(
        id=lock_id,
        class="mc-camp-muted",
        "Disabled for redacted item",
      ),
    ])
  }
  let is_this = c.explain.item_id == item.id
  let loading = is_this && c.explain.loading
  let ready_report : @camp.ExplainDiffReport? = if is_this {
    match c.explain.report {
      Some(rep) if rep.status == "ready" => Some(rep)
      _ => None
    }
  } else {
    None
  }
  let mode = if c.explain.mode.is_empty() {
    "deterministic"
  } else {
    c.explain.mode
  }
  let primary_btn = match (loading, ready_report) {
    (true, _) =>
      @html.button(
        type_="button",
        class="mc-camp-btn",
        disabled=true,
        attrs=@html.Attrs::build().aria_busy("true"),
        "Generating…",
      )
    (false, Some(_)) =>
      @html.button(
        type_="button",
        class="mc-camp-btn mc-camp-btn-primary",
        on_click=emit_camp(emit, OpenExplainViewer),
        "View Visual Diff",
      )
    (false, None) =>
      @html.button(
        type_="button",
        class="mc-camp-btn",
        on_click=emit_camp(emit, ExplainDiffRequested(item.id, mode, false)),
        "Explain Diff",
      )
  }
  let meta_chip : @html.Html = match ready_report {
    Some(rep) => {
      let short_sha = if rep.diff_sha.length() > 8 {
        rep.diff_sha[:8].to_owned()
      } else {
        rep.diff_sha
      }
      let cache_lbl = if rep.cache_hit { "cached" } else { "fresh" }
      let mode_lbl = if rep.mode == "agent" { "AI" } else { "det" }
      @html.span(
        class="mc-camp-chip mc-camp-mono",
        "\{mode_lbl} · \{cache_lbl} · \{short_sha}",
      )
    }
    None =>
      if is_this && c.explain.report is Some(lookup) {
        if !lookup.source_label.is_empty() {
          @html.span(
            class="mc-camp-chip mc-camp-mono",
            "\{lookup.source_kind} · \{lookup.source_label}",
          )
        } else {
          @html.nothing
        }
      } else {
        @html.nothing
      }
  }
  @html.div(class="mc-camp-explain-bar", [
    primary_btn,
    match (loading, ready_report) {
      (false, Some(_)) =>
        @html.button(
          type_="button",
          class="mc-camp-btn",
          on_click=emit_camp(emit, ExplainDiffRequested(item.id, mode, true)),
          "Regenerate",
        )
      _ => @html.nothing
    },
    meta_chip,
  ])
}

///|
/// Spacious sibling `<dialog>` viewer for `/explain-diff-html` reports.
/// Mounts strictly as a sibling of `inbox_triage_dialog` so `Esc` closes only
/// the viewer while preserving Inbox Triage queue position & drafts.
/// Renders HTML strictly inside an opaque-origin `<iframe sandbox=""
/// referrerpolicy="no-referrer" srcdoc="...">` (`sandbox` placed before `srcdoc`).
fn explain_report_dialog(
  c : CampaignsState,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let ex = c.explain
  let item = if ex.item_id.is_empty() { None } else { c.find_item(ex.item_id) }
  let item_title = match item {
    Some(it) if !it.redacted => it.title
    _ => ex.item_id
  }
  let agent_available = match ex.report {
    Some(rep) => rep.agent_available
    None => false
  }
  let current_mode = if ex.mode.is_empty() { "deterministic" } else { ex.mode }
  @rui.dialog(
    id=@state.DialogElement::CampaignsExplainModalElement.id(),
    closedby="any",
    show_close=false,
    on_close=@cmd.Emit(_ => emit(DialogClosed(CampaignsExplainModalElement))),
    attrs=@html.Attrs::build()
      .aria_label("Visual Diff Explainer for \{ex.item_id}")
      .on_keydown(ev => {
        ev.stop_propagation()
        @cmd.none
      }),
    style=[
      "width:min(calc(100% - 2rem),74rem);max-width:none;height:min(calc(100dvh - 3rem),56rem);max-height:none;padding:0",
    ],
    if !ex.viewer_open {
      @html.nothing
    } else {
      @html.div(class="mc-camp-explain-dialog", [
        @html.header(class="mc-camp-explain-head", [
          @html.div(class="mc-camp-explain-head-left", [
            @html.code(ex.item_id),
            @html.h2(class="mc-camp-explain-title", item_title),
            match ex.report {
              Some(rep) if rep.status == "ready" => {
                let short_sha = if rep.diff_sha.length() > 8 {
                  rep.diff_sha[:8].to_owned()
                } else {
                  rep.diff_sha
                }
                @html.div(class="mc-camp-explain-badges", [
                  @html.span(
                    class="mc-camp-chip",
                    if rep.mode == "agent" {
                      "AI Skill"
                    } else {
                      "Deterministic"
                    },
                  ),
                  @html.span(
                    class="mc-camp-chip mc-camp-mono",
                    if rep.source_label.is_empty() {
                      rep.source_kind
                    } else {
                      "\{rep.source_kind} · \{rep.source_label}"
                    },
                  ),
                  @html.span(class="mc-camp-chip mc-camp-mono", short_sha),
                  @html.span(
                    class="mc-camp-chip",
                    if rep.cache_hit {
                      "Cached"
                    } else {
                      "Fresh"
                    },
                  ),
                  if rep.stats.truncated {
                    @html.span(
                      class="mc-camp-chip mc-camp-chip-warn",
                      "Truncated 256 KiB",
                    )
                  } else {
                    @html.nothing
                  },
                ])
              }
              _ => @html.nothing
            },
          ]),
          @html.div(class="mc-camp-explain-head-actions", [
            if agent_available {
              @html.div(
                class="mc-camp-pills",
                attrs=@html.Attrs::build()
                  .role("group")
                  .aria_label("Explainer mode"),
                [
                  @html.button(
                    type_="button",
                    class=if current_mode != "agent" {
                      "mc-camp-pill active"
                    } else {
                      "mc-camp-pill"
                    },
                    disabled=ex.loading,
                    on_click=emit_camp(
                      emit,
                      ExplainDiffRequested(ex.item_id, "deterministic", false),
                    ),
                    "Built-in",
                  ),
                  @html.button(
                    type_="button",
                    class=if current_mode == "agent" {
                      "mc-camp-pill active"
                    } else {
                      "mc-camp-pill"
                    },
                    disabled=ex.loading,
                    on_click=emit_camp(
                      emit,
                      ExplainDiffRequested(ex.item_id, "agent", false),
                    ),
                    "AI Skill",
                  ),
                ],
              )
            } else {
              @html.nothing
            },
            @html.button(
              type_="button",
              class="mc-camp-btn",
              disabled=ex.loading || ex.item_id.is_empty(),
              on_click=emit_camp(
                emit,
                ExplainDiffRequested(ex.item_id, current_mode, true),
              ),
              "Regenerate",
            ),
            match ex.report {
              Some(rep) if rep.status == "ready" =>
                @html.fragment([
                  @html.button(
                    type_="button",
                    class="mc-camp-btn",
                    on_click=emit_camp(emit, ToggleExplainSource),
                    if ex.show_source {
                      "Rendered"
                    } else {
                      "Inspect HTML Source"
                    },
                  ),
                  if !rep.skill_prompt.is_empty() {
                    @html.button(
                      type_="button",
                      id="mc-camp-copy-skill-prompt",
                      class="mc-camp-btn",
                      on_click=emit_camp(
                        emit,
                        CopyExplainText(
                          rep.skill_prompt,
                          "mc-camp-copy-skill-prompt",
                        ),
                      ),
                      "Copy Skill Prompt",
                    )
                  } else {
                    @html.nothing
                  },
                ])
              _ => @html.nothing
            },
            @html.button(
              type_="button",
              class="mc-camp-btn",
              attrs=@html.Attrs::build().aria_label("Close visual diff viewer"),
              on_click=emit_camp(emit, CloseExplainViewer),
              "Close",
            ),
          ]),
        ]),
        match ex.report {
          Some(rep) if !rep.fallback_reason.is_empty() =>
            @html.div(
              class="mc-camp-banner mc-camp-banner-ok",
              attrs=@html.Attrs::build().role("status"),
              [
                @html.text(
                  "AI skill fallback (\{rep.fallback_reason}): rendered built-in deterministic visual diff.",
                ),
              ],
            )
          _ => @html.nothing
        },
        if !ex.error.is_empty() {
          @html.div(
            class="mc-camp-banner mc-camp-banner-error",
            attrs=@html.Attrs::build().role("alert"),
            [@html.text(ex.error)],
          )
        } else {
          @html.nothing
        },
        @html.div(class="mc-camp-explain-body", [
          if ex.loading {
            @html.div(
              class="mc-camp-empty",
              attrs=@html.Attrs::build().role("status"),
              [@html.p("Synthesizing visual HTML diff explainer…")],
            )
          } else {
            match ex.report {
              Some(rep) if rep.status == "ready" =>
                if ex.show_source {
                  @html.pre(class="mc-camp-explain-source", [
                    @html.code(rep.html),
                  ])
                } else {
                  let frame_key = if rep.cache_key.length() > 8 {
                    rep.cache_key[:8].to_owned()
                  } else {
                    rep.item_id
                  }
                  // CRITICAL: set `sandbox=""` strictly BEFORE `srcdoc` on Attrs::build()!
                  @html.iframe(
                    id="mc-camp-explain-frame-\{frame_key}",
                    class="mc-camp-explain-frame",
                    title="Visual diff explainer for \{rep.item_id}",
                    attrs=@html.Attrs::build()
                      .sandbox("")
                      .referrerpolicy("no-referrer")
                      .srcdoc(rep.html),
                  )
                }
              _ =>
                @html.p(
                  class="mc-camp-empty",
                  "Click Regenerate to build a visual HTML diff report for this item.",
                )
            }
          },
        ]),
        @html.footer(class="mc-camp-explain-foot", [
          match ex.report {
            Some(rep) if rep.status == "ready" =>
              @html.fragment([
                @html.span(
                  class="mc-camp-muted mc-camp-num",
                  "\{rep.stats.files_changed} files · +\{rep.stats.additions} / -\{rep.stats.deletions} · risk: \{rep.stats.risk_level} · sandboxed (no scripts)",
                ),
                @html.button(
                  type_="button",
                  id="mc-camp-copy-explain-html",
                  class="mc-camp-btn",
                  on_click=emit_camp(
                    emit,
                    CopyExplainText(rep.html, "mc-camp-copy-explain-html"),
                  ),
                  "Copy HTML",
                ),
              ])
            _ =>
              @html.span(
                class="mc-camp-muted",
                "Sandboxed HTML preview (opaque origin, scripts disabled)",
              )
          },
        ]),
      ])
    },
  )
}
