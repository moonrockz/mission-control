// Pure Rabbita UI for Campaign Context Strip and `Overview` sub-tab inside
// `Delivery > Campaigns`.
//
// Zero `extern "js"`, zero `innerHTML`, zero CSP edits:
// - Compact 1-row Context Strip beneath Resume Header (status, phase, owners,
//   cadence/write-mode, and up to 4 priority-ordered Mission Control link chips).
// - Dedicated `Overview` sub-tab (Orient -> Act -> Track) with asymmetric
//   2-column `@container` layout:
//     * Primary (1.55fr): Brief & Charter (`@ui.render_md_preview`), Scope
//       (Included/Excluded, Repos/Surfaces/Sources, Tufte SLA Policy Table),
//       Linked Mission Control Context (grouped with missing-target fallback).
//     * Rail (1fr): Live Snapshot KPIs (clickable drilldowns into Register /
//       Commitments) + accessible Stage & Severity bars (with explicit
//       redacted exclusion notice), Operations `<dl>`, Latest Triage Commit &
//       Live Matches, and clickable Area/Repo Hotspots.

///|
fn status_badge_class(status : String) -> String {
  match status {
    "active" => "mc-camp-ctx-status mc-camp-ctx-status-active"
    "paused" => "mc-camp-ctx-status mc-camp-ctx-status-warn"
    "completed" | "archived" => "mc-camp-ctx-status mc-camp-ctx-status-muted"
    _ => "mc-camp-ctx-status"
  }
}

///|
fn link_chip_view(
  link : @camp.ResolvedCampaignLink,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let prefix = @camp.link_kind_label(link.kind)
  let label = link.display_label()
  let ledger_tag = if link.source == "ledger" { " · counted by" } else { "" }
  let ws_tag = if link.status == "cross_workspace" &&
    !link.workspace_name.is_empty() {
    " (\{link.workspace_name})"
  } else {
    ""
  }
  match link.status {
    "external" =>
      @html.a(
        href=link.target_ref,
        target=Blank,
        class="mc-camp-ctx-chip mc-camp-ctx-chip-link",
        attrs=@html.Attrs::build().rel("noopener noreferrer"),
        [
          @html.span(class="mc-camp-ctx-chip-kind", prefix),
          @html.span(label + " ↗"),
        ],
      )
    "resolved" | "cross_workspace" =>
      @html.button(
        type_="button",
        class="mc-camp-ctx-chip mc-camp-ctx-chip-link",
        title="Open \{prefix}: \{label}",
        on_click=emit_camp(emit, OpenContextLink(link)),
        [
          @html.span(class="mc-camp-ctx-chip-kind", prefix),
          @html.span(label + ws_tag + ledger_tag),
        ],
      )
    "blocked" =>
      @html.span(
        class="mc-camp-ctx-chip mc-camp-ctx-chip-blocked",
        title=link.reason,
        attrs=@html.Attrs::build().aria_disabled("true"),
        [
          @html.span(class="mc-camp-ctx-chip-kind", prefix),
          @html.span("\{label} · Blocked URL"),
        ],
      )
    "unavailable" =>
      @html.span(
        class="mc-camp-ctx-chip mc-camp-ctx-chip-muted",
        title=if link.reason.is_empty() {
          "Subsystem unavailable"
        } else {
          link.reason
        },
        attrs=@html.Attrs::build().aria_disabled("true"),
        [
          @html.span(class="mc-camp-ctx-chip-kind", prefix),
          @html.span("\{label} · Unavailable"),
        ],
      )
    _ =>
      @html.span(
        class="mc-camp-ctx-chip mc-camp-ctx-chip-muted",
        title="Unresolved target: \{link.target_ref}",
        attrs=@html.Attrs::build().aria_disabled("true"),
        [
          @html.span(class="mc-camp-ctx-chip-kind", prefix),
          @html.span("\{label} · Unresolved"),
        ],
      )
  }
}

///|
fn sorted_priority_links(
  links : Array[@camp.ResolvedCampaignLink],
) -> Array[@camp.ResolvedCampaignLink] {
  let copy = links.copy()
  copy.sort_by(fn(a, b) {
    let pa = @camp.link_kind_priority(a.kind)
    let pb = @camp.link_kind_priority(b.kind)
    if pa != pb {
      pa.compare(pb)
    } else {
      a.display_label().compare(b.display_label())
    }
  })
  copy
}

///|
/// Compact 1-line Campaign Context Strip rendered beneath `resume_header`
/// across all sub-tabs. Collapses cleanly for legacy bundles without metadata.
fn context_strip(
  detail : @camp.CampaignDetail,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let ov = detail.overview
  let has_any_meta = ov.declared || !ov.links.is_empty()
  if !has_any_meta {
    return @html.div(class="mc-camp-ctx-strip mc-camp-ctx-strip-minimal", [
      @html.span(class="mc-camp-chip mc-camp-mono", detail.summary.write_mode),
      @html.span(class="mc-camp-muted", "No campaign charter configured yet."),
      @html.button(
        type_="button",
        class="mc-camp-ctx-more",
        on_click=emit_camp(emit, SubTabChosen(OverviewSubTab)),
        "Open Overview",
      ),
    ])
  }
  let meta_parts : Array[@html.Html] = []
  let status_lbl = @camp.campaign_status_label(ov.status)
  if !status_lbl.is_empty() {
    meta_parts.push(
      @html.span(class=status_badge_class(ov.status), [
        @html.span(
          class="mc-camp-ctx-dot",
          attrs=@html.Attrs::build().aria_hidden("true"),
          @html.nothing,
        ),
        @html.text(status_lbl),
      ]),
    )
  }
  if !ov.phase.is_empty() {
    meta_parts.push(@html.span(class="mc-camp-ctx-item", ov.phase))
  }
  if !ov.owners.is_empty() {
    let shown = if ov.owners.length() > 2 {
      let extra = ov.owners.length() - 2
      "\{ov.owners[0]}, \{ov.owners[1]} +\{extra}"
    } else {
      ov.owners.join(", ")
    }
    meta_parts.push(@html.span(class="mc-camp-ctx-item", "Owners: \{shown}"))
  }
  if !ov.operations.cadence.is_empty() {
    meta_parts.push(@html.span(class="mc-camp-ctx-item", ov.operations.cadence))
  }
  meta_parts.push(
    @html.span(class="mc-camp-chip mc-camp-mono", detail.summary.write_mode),
  )
  let ordered_links = sorted_priority_links(ov.links)
  let chip_nodes : Array[@html.Html] = []
  let max_chips = 4
  let limit = if ordered_links.length() > max_chips {
    max_chips
  } else {
    ordered_links.length()
  }
  for i = 0; i < limit; i = i + 1 {
    chip_nodes.push(link_chip_view(ordered_links[i], emit))
  }
  if ordered_links.length() > max_chips {
    let extra = ordered_links.length() - max_chips
    chip_nodes.push(
      @html.button(
        type_="button",
        class="mc-camp-ctx-more",
        on_click=emit_camp(emit, JumpToOverviewSection("mc-camp-ov-links")),
        "+\{extra} more",
      ),
    )
  }
  @html.section(
    class="mc-camp-ctx-strip",
    attrs=@html.Attrs::build().aria_label("Campaign context"),
    [
      @html.div(class="mc-camp-ctx-meta", meta_parts),
      if !chip_nodes.is_empty() {
        @html.nav(
          class="mc-camp-ctx-links",
          attrs=@html.Attrs::build().aria_label("Campaign context links"),
          chip_nodes,
        )
      } else {
        @html.nothing
      },
    ],
  )
}

///|
fn render_charter_section(detail : @camp.CampaignDetail) -> @html.Html {
  let ov = detail.overview
  let has_summary = !ov.summary.is_empty()
  let has_md = !ov.charter_markdown.trim().is_empty()
  @html.section(class="mc-camp-ov-section", [
    @html.div(class="mc-camp-ov-head", [
      @html.h2(class="mc-camp-ov-title", "Brief & Charter"),
      if !ov.charter_source_path.is_empty() {
        @html.span(class="mc-camp-chip mc-camp-mono", ov.charter_source_path)
      } else {
        @html.nothing
      },
    ]),
    if has_summary {
      @html.p(class="mc-camp-ov-lead", ov.summary)
    } else {
      @html.nothing
    },
    if ov.charter_truncated {
      @html.p(
        class="mc-camp-muted",
        "Charter truncated at 64 KiB for browser performance. Open \{ov.charter_source_path} in your repository for the full document.",
      )
    } else {
      @html.nothing
    },
    if has_md {
      let md_lines = ReadOnlyArray::from_array(
        ov.charter_markdown
        .split("\n")
        .map(s => s.trim_end(chars="\r").to_owned())
        .to_array(),
      )
      @html.div(class="mc-camp-ov-prose", [
        @ui.render_md_preview(
          md_lines,
          "camp-charter-\{detail.summary.id}",
          has_frontmatter=ov.charter_has_frontmatter,
        ),
      ])
    } else if !has_summary {
      @html.div(class="mc-camp-ov-empty-guide", [
        @html.p(
          "No campaign brief or CHARTER.md has been added yet. Add optional charter, scope, operations, and native Mission Control links to campaign.yaml or drop a CHARTER.md next to it:",
        ),
        @html.pre(
          class="mc-camp-pre",
          "summary: \"One-line purpose of this campaign.\"\nstatus: active\nowners: [\"@owner\"]\nscope:\n  repos: [\"org/service\"]\n  include: [\"src/auth/**\"]\noperations:\n  cadence: \"Weekly triage\"\nlinks:\n  - { kind: roadmap, ref: \"kb/plans:/roadmap.md\" }",
        ),
      ])
    } else {
      @html.nothing
    },
  ])
}

///|
fn chip_list_row(label : String, values : Array[String]) -> @html.Html {
  if values.is_empty() {
    return @html.nothing
  }
  @html.div(class="mc-camp-ov-chipline", [
    @html.span(class="mc-camp-ov-label", label),
    @html.div(
      class="mc-camp-ov-chips",
      values.iter().map(v => @html.span(class="mc-camp-chip", v)).collect(),
    ),
  ])
}

///|
fn render_scope_section(detail : @camp.CampaignDetail) -> @html.Html {
  let scope = detail.overview.scope
  if scope.is_empty() {
    return @html.nothing
  }
  @html.section(class="mc-camp-ov-section", [
    @html.h2(class="mc-camp-ov-title", "Scope — What's Included"),
    if !scope.include_rules.is_empty() || !scope.exclude_rules.is_empty() {
      @html.div(class="mc-camp-ov-inout", [
        if !scope.include_rules.is_empty() {
          @html.div(class="mc-camp-ov-inout-col", [
            @html.h3(class="mc-camp-ov-subhead", "Included"),
            @html.ul(
              class="mc-camp-ov-list",
              scope.include_rules.iter().map(s => @html.li(s)).collect(),
            ),
          ])
        } else {
          @html.nothing
        },
        if !scope.exclude_rules.is_empty() {
          @html.div(class="mc-camp-ov-inout-col", [
            @html.h3(class="mc-camp-ov-subhead", "Excluded"),
            @html.ul(
              class="mc-camp-ov-list mc-camp-muted",
              scope.exclude_rules.iter().map(s => @html.li(s)).collect(),
            ),
          ])
        } else {
          @html.nothing
        },
      ])
    } else {
      @html.nothing
    },
    chip_list_row("Target repos", scope.repos),
    chip_list_row("Surfaces", scope.surfaces),
    chip_list_row("Sources & scanners", scope.sources),
    if !scope.severity_policy.is_empty() {
      @html.div(class="mc-camp-ov-policy", [
        @html.h3(class="mc-camp-ov-subhead", "Severity & SLA Policy"),
        @html.div(class="mc-camp-table-wrap mc-camp-ov-tufte-wrap", [
          @html.table(class="mc-camp-table mc-camp-ov-tufte", [
            @html.thead([
              @html.tr([
                @html.th("Severity"),
                @html.th("Target SLA"),
                @html.th("Expected Action"),
              ]),
            ]),
            @html.tbody(
              scope.severity_policy
              .iter()
              .map(pol => {
                @html.tr([
                  @html.td([
                    @html.span(
                      class=severity_chip_class(pol.severity),
                      pol.severity,
                    ),
                  ]),
                  @html.td(
                    class="mc-camp-num",
                    if pol.sla_days > 0 {
                      "\{pol.sla_days}d"
                    } else {
                      "—"
                    },
                  ),
                  @html.td(
                    if pol.action.is_empty() {
                      "—"
                    } else {
                      pol.action
                    },
                  ),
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
fn link_group_name(kind : String) -> String {
  match kind {
    "roadmap" | "milestone" | "workstream" => "Planning (Roadmaps & Milestones)"
    "intent" | "spec" => "Intent & OpenSpec"
    "knowledge" | "runbook" => "Knowledge & Runbooks"
    "product" => "Products"
    "automation" => "Process & Automations"
    _ => "External References"
  }
}

///|
fn render_links_section(
  detail : @camp.CampaignDetail,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let links = detail.overview.links
  if links.is_empty() {
    return @html.nothing
  }
  let group_order : Array[String] = [
    "Planning (Roadmaps & Milestones)", "Intent & OpenSpec", "Knowledge & Runbooks",
    "Products", "Process & Automations", "External References",
  ]
  let grouped : Map[String, Array[@camp.ResolvedCampaignLink]] = Map([])
  for link in links {
    let g = link_group_name(link.kind)
    match grouped.get(g) {
      Some(arr) => arr.push(link)
      None => grouped[g] = [link]
    }
  }
  let group_nodes : Array[@html.Html] = []
  for g in group_order {
    if grouped.get(g) is Some(items) && !items.is_empty() {
      group_nodes.push(
        @html.div(class="mc-camp-ov-link-group", [
          @html.h3(class="mc-camp-ov-subhead", g),
          @html.div(
            class="mc-camp-ov-chips",
            items.iter().map(l => link_chip_view(l, emit)).collect(),
          ),
        ]),
      )
    }
  }
  @html.section(class="mc-camp-ov-section", [
    @html.h2(
      id="mc-camp-ov-links",
      class="mc-camp-ov-title",
      attrs=@html.Attrs::build().tabindex(-1),
      "Connected in Mission Control",
    ),
    @html.div(class="mc-camp-ov-link-groups", group_nodes),
  ])
}

///|
fn bar_pct(count : Int32, total : Int32) -> Int32 {
  if total <= 0 || count <= 0 {
    0
  } else {
    let p = count * 100 / total
    if p < 4 {
      4
    } else if p > 100 {
      100
    } else {
      p
    }
  }
}

///|
fn render_snapshot_rail(
  detail : @camp.CampaignDetail,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let sum = detail.summary
  let roll = detail.overview.rollups
  let sla = roll.sla
  let stage_total = if sum.active_items > 0 {
    sum.active_items
  } else {
    sum.total_items
  }
  let mut sev_total : Int32 = 0
  for s in roll.by_severity {
    sev_total = sev_total + s.count
  }
  @html.section(class="mc-camp-ov-section", [
    @html.h2(class="mc-camp-ov-title", "Live Snapshot"),
    @html.div(class="mc-camp-ov-kpi-grid", [
      @html.button(
        type_="button",
        class="mc-camp-ov-kpi",
        on_click=emit_camp(emit, JumpToRegisterFilter(NeedsDecisionFilter)),
        [
          @html.span(
            class="mc-camp-ov-kpi-num",
            sum.needs_decision_count.to_string(),
          ),
          @html.span(class="mc-camp-ov-kpi-lbl", "Waiting on you"),
        ],
      ),
      @html.button(
        type_="button",
        class="mc-camp-ov-kpi",
        on_click=emit_camp(emit, JumpToRegisterFilter(AllActiveFilter)),
        [
          @html.span(class="mc-camp-ov-kpi-num", sum.active_items.to_string()),
          @html.span(class="mc-camp-ov-kpi-lbl", "Active items"),
        ],
      ),
      @html.button(
        type_="button",
        class="mc-camp-ov-kpi",
        on_click=emit_camp(emit, JumpToCommitments),
        [
          @html.span(
            class="mc-camp-ov-kpi-num",
            (sla.overdue_count + sla.due_soon_count).to_string(),
          ),
          @html.span(
            class="mc-camp-ov-kpi-lbl",
            if sla.overdue_count > 0 {
              "Expiries (\{sla.overdue_count} overdue)"
            } else {
              "Expiring <=14d"
            },
          ),
        ],
      ),
      @html.button(
        type_="button",
        class="mc-camp-ov-kpi",
        on_click=emit_camp(emit, JumpToRegisterFilter(RedactedFilter)),
        [
          @html.span(class="mc-camp-ov-kpi-num", sum.redacted_count.to_string()),
          @html.span(class="mc-camp-ov-kpi-lbl", "Restricted"),
        ],
      ),
    ]),
    if sla.policy_overdue_count > 0 ||
      sla.extensions_at_cap_count > 0 ||
      sla.blocking_findings_count > 0 {
      @html.div(class="mc-camp-ov-alerts", [
        if sla.policy_overdue_count > 0 {
          @html.span(
            class="mc-camp-chip mc-camp-chip-warn mc-camp-num",
            "\{sla.policy_overdue_count} past SLA",
          )
        } else {
          @html.nothing
        },
        if sla.extensions_at_cap_count > 0 {
          @html.span(
            class="mc-camp-chip mc-camp-chip-warn mc-camp-num",
            "\{sla.extensions_at_cap_count} at 2/2 extension cap",
          )
        } else {
          @html.nothing
        },
        if sla.blocking_findings_count > 0 {
          @html.span(
            class="mc-camp-chip mc-camp-chip-warn mc-camp-num",
            "\{sla.blocking_findings_count} blocking rule findings",
          )
        } else {
          @html.nothing
        },
      ])
    } else {
      @html.nothing
    },
    if !roll.by_stage.is_empty() {
      @html.div(class="mc-camp-ov-bars", [
        @html.h3(class="mc-camp-ov-subhead", "By Triage Stage"),
        @html.dl(
          class="mc-camp-ov-bar-list",
          roll.by_stage
          .iter()
          .map(st => {
            let pct = bar_pct(st.count, stage_total)
            @html.div(class="mc-camp-ov-bar-row", [
              @html.dt(class="mc-camp-ov-bar-lbl", st.label),
              @html.dd(class="mc-camp-ov-bar-val", [
                @html.span(
                  class="mc-camp-ov-bar-track",
                  attrs=@html.Attrs::build().aria_hidden("true"),
                  [
                    @html.span(
                      class="mc-camp-ov-bar-fill",
                      style=["width:\{pct}%"],
                      @html.nothing,
                    ),
                  ],
                ),
                @html.span(class="mc-camp-num", st.count.to_string()),
              ]),
            ])
          })
          .collect(),
        ),
      ])
    } else {
      @html.nothing
    },
    if !roll.by_severity.is_empty() {
      @html.div(class="mc-camp-ov-bars", [
        @html.h3(class="mc-camp-ov-subhead", "By Severity"),
        @html.dl(
          class="mc-camp-ov-bar-list",
          roll.by_severity
          .iter()
          .map(sv => {
            let pct = bar_pct(sv.count, sev_total)
            @html.div(class="mc-camp-ov-bar-row", [
              @html.dt(class="mc-camp-ov-bar-lbl", sv.severity),
              @html.dd(class="mc-camp-ov-bar-val", [
                @html.span(
                  class="mc-camp-ov-bar-track",
                  attrs=@html.Attrs::build().aria_hidden("true"),
                  [
                    @html.span(
                      class="mc-camp-ov-bar-fill",
                      style=["width:\{pct}%"],
                      @html.nothing,
                    ),
                  ],
                ),
                @html.span(class="mc-camp-num", sv.count.to_string()),
              ]),
            ])
          })
          .collect(),
        ),
        if sla.redacted_excluded_count > 0 {
          @html.p(
            class="mc-camp-muted",
            "+\{sla.redacted_excluded_count} restricted item(s) excluded from severity and hotspot breakdowns.",
          )
        } else {
          @html.nothing
        },
      ])
    } else if sla.redacted_excluded_count > 0 {
      @html.p(
        class="mc-camp-muted",
        "All \{sla.redacted_excluded_count} active item(s) are restricted; breakdowns withheld.",
      )
    } else {
      @html.nothing
    },
  ])
}

///|
fn dl_row(label : String, value : String) -> @html.Html {
  if value.trim().is_empty() {
    return @html.nothing
  }
  @html.div(class="mc-camp-ov-dl-row", [@html.dt(label), @html.dd(value)])
}

///|
fn render_operations_rail(detail : @camp.CampaignDetail) -> @html.Html {
  let ov = detail.overview
  let ops = ov.operations
  let win = ov.window
  let window_text = match (!win.start.is_empty(), !win.end.is_empty()) {
    (true, true) => "\{win.start} → \{win.end}"
    (true, false) => "Starts \{win.start}"
    (false, true) => "Target \{win.end}"
    (false, false) => ""
  }
  let write_desc = if detail.summary.write_mode == "branch-and-pr" {
    "branch-and-pr (triage branch per session)"
  } else {
    "local-commit (isolated index, ID-only subjects)"
  }
  let explain_desc = if ov.rollups.explain_diff_agent_configured {
    "Built-in deterministic + AI skill configured"
  } else {
    "Built-in deterministic (/explain-diff-html)"
  }
  @html.section(class="mc-camp-ov-section", [
    @html.h2(class="mc-camp-ov-title", "How It's Run"),
    @html.dl(class="mc-camp-ov-dl", [
      dl_row("Cadence", ops.cadence),
      dl_row("Triage policy", ops.triage_policy),
      dl_row("Write mode", write_desc),
      dl_row(
        "Risk extension cap",
        "Max \{@camp.max_risk_extensions} extensions (enforced)",
      ),
      dl_row("Window", window_text),
      dl_row("Next review", win.review_date),
      dl_row("Diff explainer", explain_desc),
      dl_row(
        "Ledger effort ID",
        if ov.effort_id.is_empty() {
          detail.summary.id
        } else {
          ov.effort_id
        },
      ),
    ]),
    chip_list_row("Skills", ops.skills),
  ])
}

///|
fn render_activity_rail(detail : @camp.CampaignDetail) -> @html.Html {
  let ov = detail.overview
  let roll = ov.rollups
  let has_commit = roll.latest_commit is Some(_)
  let has_live = !ov.live_matches.is_empty()
  @html.section(class="mc-camp-ov-section", [
    @html.h2(class="mc-camp-ov-title", "Activity & Provenance"),
    match roll.latest_commit {
      Some(c) =>
        @html.div(class="mc-camp-ov-commit", [
          @html.div(class="mc-camp-ov-commit-head", [
            @html.code(c.sha_short),
            @html.span(class="mc-camp-muted", c.author_name),
            @html.span(class="mc-camp-muted mc-camp-num", c.committed_at),
          ]),
          @html.p(
            class=if c.subject_redacted {
              "mc-camp-muted"
            } else {
              "mc-camp-ov-commit-subj"
            },
            c.subject,
          ),
        ])
      None =>
        @html.p(
          class="mc-camp-muted",
          "No triage git commits recorded in this campaign root yet.",
        )
    },
    if has_live {
      @html.div(class="mc-camp-ov-live", [
        @html.h3(class="mc-camp-ov-subhead", "Matched Runs & Automations"),
        @html.ul(
          class="mc-camp-ov-list",
          ov.live_matches
          .iter()
          .map(m => {
            @html.li([
              @html.span(class="mc-camp-chip", m.kind),
              @html.text(" " + m.title + " "),
              @html.span(class="mc-camp-muted", "(\{m.status})"),
            ])
          })
          .collect(),
        ),
      ])
    } else if !has_commit {
      @html.nothing
    } else {
      @html.nothing
    },
  ])
}

///|
fn render_hotspots_rail(
  detail : @camp.CampaignDetail,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let roll = detail.overview.rollups
  if roll.by_group.is_empty() && roll.by_repo.is_empty() {
    return @html.nothing
  }
  @html.section(class="mc-camp-ov-section", [
    @html.h2(class="mc-camp-ov-title", "Hotspots (Non-Redacted)"),
    if !roll.by_group.is_empty() {
      @html.div(class="mc-camp-ov-hotgroup", [
        @html.h3(class="mc-camp-ov-subhead", "Top Areas"),
        @html.div(
          class="mc-camp-ov-chips",
          roll.by_group
          .iter()
          .map(b => {
            @html.button(
              type_="button",
              class="mc-camp-ctx-chip mc-camp-ctx-chip-link mc-camp-num",
              on_click=emit_camp(
                emit,
                JumpToRegisterBucket(GroupByGroup, b.name),
              ),
              "\{b.name} · \{b.count}",
            )
          })
          .collect(),
        ),
      ])
    } else {
      @html.nothing
    },
    if !roll.by_repo.is_empty() {
      @html.div(class="mc-camp-ov-hotgroup", [
        @html.h3(class="mc-camp-ov-subhead", "Top Repositories"),
        @html.div(
          class="mc-camp-ov-chips",
          roll.by_repo
          .iter()
          .map(b => {
            @html.button(
              type_="button",
              class="mc-camp-ctx-chip mc-camp-ctx-chip-link mc-camp-num",
              on_click=emit_camp(
                emit,
                JumpToRegisterBucket(GroupByRepo, b.name),
              ),
              "\{b.name} · \{b.count}",
            )
          })
          .collect(),
        ),
      ])
    } else {
      @html.nothing
    },
  ])
}

///|
fn render_problems_footer(problems : Array[String]) -> @html.Html {
  if problems.is_empty() {
    return @html.nothing
  }
  @html.details(class="mc-camp-ov-problems", [
    @html.summary("Configuration notes (\{problems.length()})"),
    @html.ul(
      class="mc-camp-ov-list",
      problems.iter().map(p => @html.li(p)).collect(),
    ),
  ])
}

///|
/// Full `Overview` sub-tab view rendered inside `Delivery > Campaigns`.
fn overview_view(
  detail : @camp.CampaignDetail,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  @html.div(
    class="mc-camp-ov-root",
    attrs=@html.Attrs::build()
      .role("tabpanel")
      .aria_labelledby(CampaignsSubTab::OverviewSubTab.id()),
    [
      @html.div(class="mc-camp-ov-grid", [
        @html.div(class="mc-camp-ov-main", [
          render_charter_section(detail),
          render_scope_section(detail),
          render_links_section(detail, emit),
        ]),
        @html.aside(
          class="mc-camp-ov-rail",
          attrs=@html.Attrs::build().aria_label("Campaign operational summary"),
          [
            render_snapshot_rail(detail, emit),
            render_operations_rail(detail),
            render_activity_rail(detail),
            render_hotspots_rail(detail, emit),
          ],
        ),
      ]),
      render_problems_footer(detail.overview.problems),
    ],
  )
}
