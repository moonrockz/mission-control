// Delivery -> Review `Decision & DRY` views (`Finding`, `Compare source`, and
// `Scoring rules`) plus its Review landing entry (Wave 7 Task 3.2, DEC-2..DEC-4).
// Pure Rabbita view — zero `extern "js"`, zero DOM side effects.

///|
/// Entry card for `Decision & DRY` shown on the Review landing page alongside
/// `Comments`, available even when a workspace has zero OpenSpec changes.
fn decision_landing_entry(model : Model, emit : @cmd.Emit[Msg]) -> @html.Html {
  let (detail, pills) : (String, Array[@html.Html]) = match
    model.active_decision_load() {
    Some(DecisionReady(_, report)) => {
      let verdict_pill = if report.workspace_replay.allow {
        @html.span(class="mc-pill-good", "Allow")
      } else {
        @html.span(class="mc-pill-warn", "Hold")
      }
      let dry_pill = match report.dry_report {
        Some(dry) =>
          match dry.change_score {
            Some(sc) =>
              @html.span(class="mc-pill-brand", "DRY \{sc}/100 · Advisory")
            None => @html.span(class="mc-pill-warn", "DRY incomplete")
          }
        None =>
          if report.configured_dry {
            @html.span(class="mc-pill-warn", "DRY unavailable")
          } else {
            @html.span(class="mc-chip-tag", "DRY not configured")
          }
      }
      let findings_pill = match report.dry_report {
        Some(dry) =>
          @html.span(
            class="mc-chip-tag",
            plural(dry.findings.length(), "finding", "findings"),
          )
        None => @html.nothing
      }
      (
        "Inspect live Rego decision replay digests, review approval gates, and DRY source reuse findings.",
        [verdict_pill, dry_pill, findings_pill],
      )
    }
    Some(DecisionFailed(_, msg, _)) =>
      ("Decision evaluation failed: \{msg}", [])
    Some(DecisionWaiting(_, _)) => ("Evaluating decision replay…", [])
    None =>
      (
        "Inspect live Rego decision replay digests, approval completeness, and DRY source comparison.",
        [
          @html.span(class="mc-pill-brand", "Finding"),
          @html.span(class="mc-chip-tag", "Compare source"),
          @html.span(class="mc-chip-tag", "Scoring rules"),
        ],
      )
  }
  @html.section(class="mc-comments-entry", [
    @html.button(
      type_="button",
      class="mc-kb-bundle-open mc-comments-entry-btn",
      attrs=@html.Attrs::build()
        .aria_label("Open Decision and DRY explanation")
        .data_set("review-entry", "decision-dry"),
      on_click=emit(ReviewSurfaceChosen(ReviewDecision)),
      [
        @html.span(class="mc-comments-entry-title", [
          @assets.decorative_icon(Shield, size=Sm),
          @html.span("Decision & DRY"),
        ]),
        @html.span(class="mc-comments-entry-detail", detail),
        if pills.is_empty() {
          @html.nothing
        } else {
          @html.span(class="mc-comments-entry-counts", pills)
        },
      ],
    ),
  ])
}

///|
fn decision_sub_tabs(
  active : @state.DecisionSubTab,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let tabs_all = @state.DecisionSubTab::all()
  let count = tabs_all.length()
  let buttons : Array[@html.Html] = []
  for idx, tab in tabs_all {
    let is_active = tab == active
    buttons.push(
      @html.button(
        id=tab.tab_id(),
        type_="button",
        class=if is_active {
          "mc-decision-tab mc-decision-tab-active"
        } else {
          "mc-decision-tab"
        },
        attrs=@html.Attrs::build()
          .role("tab")
          .aria_selected(is_active.to_string())
          .tabindex(if is_active { 0 } else { -1 })
          .data_set("decision-tab", tab.key())
          .on_keydown(event => {
            if event.is_composing() ||
              event.ctrl_key() ||
              event.alt_key() ||
              event.meta_key() {
              return @cmd.none
            }
            let target_opt : @state.DecisionSubTab? = match event.key() {
              "ArrowRight" => Some(tabs_all[(idx + 1) % count])
              "ArrowLeft" => Some(tabs_all[(idx + count - 1) % count])
              "Home" => Some(tabs_all[0])
              "End" => Some(tabs_all[count - 1])
              _ => None
            }
            match target_opt {
              Some(target) => {
                event.prevent_default()
                emit(DecisionSubTabMoved(target))
              }
              None => @cmd.none
            }
          }),
        on_click=emit(DecisionSubTabChosen(tab)),
        tab.label(),
      ),
    )
  }
  @html.div(
    class="mc-decision-tabs",
    attrs=@html.Attrs::build()
      .role("tablist")
      .aria_label("Decision and DRY explanation views"),
    buttons,
  )
}

///|
fn confidence_meter(label : String, value : Int32) -> @html.Html {
  let pct = if value < 0 { 0 } else if value > 100 { 100 } else { value }
  @html.div(class="mc-decision-meter", [
    @html.div(class="mc-decision-meter-head", [
      @html.span(label),
      @html.strong("\{pct}/100"),
    ]),
    @html.div(
      class="mc-decision-meter-track",
      attrs=@html.Attrs::build()
        .role("progressbar")
        .aria_label(label)
        .aria_valuemin("0")
        .aria_valuemax("100")
        .aria_valuenow(pct.to_string()),
      [
        @html.div(
          class="mc-decision-meter-fill",
          style=["width:\{pct}%"],
          @html.nothing,
        ),
      ],
    ),
  ])
}

///|
fn decision_summary_card(
  replay : @app.DecisionReplayEvidence,
  dry_opt : @app.DryDecisionSummary?,
  finding_opt : @app.DryFindingDetail?,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let status_badge = if replay.allow {
    @html.span(class="mc-pill-good", [
      @assets.decorative_icon(Check, size=Xs),
      @html.text("Allow · Mandatory gates passed"),
    ])
  } else {
    @html.span(class="mc-pill-warn", [
      @assets.decorative_icon(Shield, size=Xs),
      @html.text("Hold · Decision required"),
    ])
  }
  let (score_num, score_sub) : (String, String) = match dry_opt {
    Some(dry) =>
      match dry.change_score {
        Some(sc) =>
          ("\{sc}", "/ 100 · Advisory only (\{dry.coverage} coverage)")
        None => ("Incomplete", "Missing required checks · Advisory only")
      }
    None => ("—", "DRY snapshot not configured")
  }
  let hold_note = if !replay.allow && !replay.blocking_reasons.is_empty() {
    replay.blocking_reasons[0]
  } else if replay.allow && !replay.advisory_reasons.is_empty() {
    replay.advisory_reasons[0]
  } else if replay.allow {
    "All mandatory Rego gates and required approvals are satisfied."
  } else {
    "Mandatory gates require attention before this change can advance."
  }
  let meters : Array[@html.Html] = match finding_opt {
    Some(f) =>
      [
        confidence_meter("Match confidence", f.match_confidence),
        confidence_meter("Reuse confidence", f.reuse_confidence),
      ]
    None => []
  }
  @html.aside(
    class="mc-decision-summary-card",
    attrs=@html.Attrs::build().data_set("decision-summary", "true"),
    [
      @html.div(class="mc-decision-status-row", [status_badge]),
      @html.div(class="mc-decision-score-block", [
        @html.span(class="mc-kicker", "Change DRY score"),
        @html.div(class="mc-decision-score-value", score_num),
        @html.span(class="mc-decision-score-sub", score_sub),
      ]),
      @html.p(class="mc-decision-hold-note", hold_note),
      @html.fragment(meters),
      @html.button(
        type_="button",
        class="mc-decision-explain-btn",
        attrs=@html.Attrs::build().data_set("decision-action", "explain-score"),
        on_click=emit(DecisionSubTabChosen(ScoringRules)),
        [
          @html.span(class="mc-decision-explain-left", [
            @assets.decorative_icon(Gauge, size=Sm),
            @html.span("Explain the score"),
          ]),
          @assets.decorative_icon(ChevronRight, size=Sm),
        ],
      ),
      @html.p(
        class="mc-decision-advisory-foot",
        "DRY findings remain report-only and never override mandatory review approvals or error checks.",
      ),
    ],
  )
}

///|
fn finding_tab_view(
  model : Model,
  report : @app.WorkspaceDecisionReport,
  replay : @app.DecisionReplayEvidence,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let dry_opt = report.dry_report
  let finding_opt = dry_opt.bind(d => model.active_decision_finding(d))
  let left : @html.Html = match (dry_opt, finding_opt) {
    (Some(dry), Some(f)) => {
      let selector = if dry.findings.length() > 1 {
        @html.div(
          class="mc-decision-chip-row",
          attrs=@html.Attrs::build()
            .role("group")
            .aria_label("Select DRY finding"),
          dry.findings
          .iter()
          .map(item => {
            let active = item.id == f.id
            @html.button(
              type_="button",
              class=if active { "mc-chip-btn active" } else { "mc-chip-btn" },
              attrs=@html.Attrs::build().aria_pressed(active.to_string()),
              on_click=emit(DecisionFindingSelected(item.id)),
              "\{item.candidate_site.name} ↔ \{item.target_site.name}",
            )
          })
          .collect(),
        )
      } else {
        @html.nothing
      }
      let action_pill = if f.action == "preserve intentional parity" {
        @html.span(class="mc-pill-good", f.action)
      } else if f.debit > 0 {
        @html.span(class="mc-pill-warn", "\{f.action} · -\{f.debit} pts")
      } else {
        @html.span(class="mc-chip-tag", f.action)
      }
      @html.div(class="mc-decision-main-col", [
        selector,
        @html.div(class="mc-decision-finding-head", [
          @html.h3(class="mc-decision-finding-title", f.title),
          @html.div(class="mc-decision-chip-row", [
            @html.span(class="mc-pill-brand", f.status),
            action_pill,
          ]),
        ]),
        @html.p(class="mc-decision-finding-desc", f.explanation),
        @html.div(class="mc-decision-sites", [
          @html.div(class="mc-decision-site-row", [
            @html.span(class="mc-decision-site-label", "Candidate"),
            @html.code(
              class="mc-decision-site-path",
              "\{f.candidate_site.file} · line \{f.candidate_site.start_line}",
            ),
            @html.span(class="mc-chip-tag", f.candidate_site.name),
          ]),
          @html.div(class="mc-decision-site-row", [
            @html.span(class="mc-decision-site-label", "Existing target"),
            @html.code(
              class="mc-decision-site-path",
              "\{f.target_site.file} · line \{f.target_site.start_line}",
            ),
            @html.span(class="mc-chip-tag", f.target_site.name),
          ]),
        ]),
        if !f.evidence_bullets.is_empty() {
          @html.div(class="mc-decision-list-block", [
            @html.span(class="mc-kicker", "Supporting evidence"),
            @html.ul(
              class="mc-decision-bullets",
              f.evidence_bullets.iter().map(b => @html.li(b)).collect(),
            ),
          ])
        } else {
          @html.nothing
        },
        if !f.contrary_facts.is_empty() {
          @html.div(class="mc-decision-list-block", [
            @html.span(class="mc-kicker", "Contrary facts"),
            @html.ul(
              class="mc-decision-bullets",
              f.contrary_facts.iter().map(b => @html.li(b)).collect(),
            ),
          ])
        } else {
          @html.nothing
        },
        if !f.missing_checks.is_empty() {
          @html.div(class="mc-decision-list-block", [
            @html.span(class="mc-kicker", "Missing checks"),
            @html.ul(
              class="mc-decision-bullets",
              f.missing_checks.iter().map(b => @html.li(b)).collect(),
            ),
          ])
        } else {
          @html.nothing
        },
        @html.div(class="mc-decision-cta-row", [
          @rui.button(
            variant=Default,
            attrs=@html.Attrs::build().data_set(
              "decision-action", "compare-source",
            ),
            on_click=emit(DecisionSubTabChosen(CompareSource)),
            [
              @html.span("Compare source"),
              @assets.decorative_icon(Columns, size=Sm),
            ],
          ),
        ]),
      ])
    }
    (Some(dry), None) =>
      @html.div(class="mc-decision-main-col", [
        @html.div(class="mc-surface-card mc-decision-empty-card", [
          @html.h3(
            class="mc-decision-finding-title",
            "No DRY duplication findings",
          ),
          @html.p(
            class="mc-decision-finding-desc",
            "The configured DRY snapshot completed with \{dry.coverage} reference coverage and zero duplication findings.",
          ),
          if !dry.missing.is_empty() {
            @html.ul(
              class="mc-decision-bullets",
              dry.missing.iter().map(m => @html.li(m)).collect(),
            )
          } else {
            @html.nothing
          },
        ]),
      ])
    (None, _) =>
      @html.div(class="mc-decision-main-col", [
        @html.div(
          class="mc-surface-card mc-decision-empty-card",
          attrs=@html.Attrs::build().data_set("dry-unconfigured", "true"),
          [
            @html.h3(
              class="mc-decision-finding-title",
              if report.configured_dry {
                "DRY snapshot could not be loaded"
              } else {
                "DRY snapshot is not configured"
              },
            ),
            @html.p(
              class="mc-decision-finding-desc",
              if report.configured_dry {
                "Fix the snapshot path or format error listed below, then refresh. Mandatory Rego decision replay remains active."
              } else {
                "Add `[dry]` with `snapshot = \"fixtures/dry-snapshot.json\"` to `mission-control.toml` to inspect source reuse findings and side-by-side excerpts here. Mandatory Rego decision replay is still active on the right."
              },
            ),
          ],
        ),
      ])
  }
  @html.div(class="mc-decision-grid", [
    left,
    decision_summary_card(replay, dry_opt, finding_opt, emit),
  ])
}

///|
fn render_code_site_card(
  heading : String,
  site : @app.DryCodeSite,
  side_attr : String,
) -> @html.Html {
  let callers_badge = match site.caller_count {
    Some(n) =>
      @html.span(
        class="mc-chip-tag",
        "\{plural(n, "caller", "callers")} (\{site.reference_coverage})",
      )
    None =>
      @html.span(
        class="mc-chip-tag",
        "Reference coverage: \{site.reference_coverage}",
      )
  }
  let code_rows : Array[@html.Html] = site.snippet_lines
    .iter()
    .map(line => {
      @html.div(
        class=if line.highlighted {
          "mc-compare-code-line mc-compare-code-line-hl"
        } else {
          "mc-compare-code-line"
        },
        [
          @html.span(class="mc-compare-line-no", line.line_number.to_string()),
          @html.span(class="mc-compare-line-text", line.text),
        ],
      )
    })
    .collect()
  @html.section(
    class="mc-compare-card",
    attrs=@html.Attrs::build().data_set("compare-side", side_attr),
    [
      @html.div(class="mc-compare-card-head", [
        @html.h3(class="mc-compare-card-title", heading),
        @html.span(class="mc-pill-brand", site.revision),
      ]),
      @html.div(class="mc-compare-card-meta", [
        @html.code(
          class="mc-decision-site-path",
          "\{site.file} · lines \{site.start_line}–\{site.end_line}",
        ),
        @html.span(class="mc-chip-tag", site.name),
        callers_badge,
      ]),
      @html.div(class="mc-compare-code-box", code_rows),
      match site.snippet_note {
        Some(note) => @html.p(class="mc-decision-score-sub", note)
        None => @html.nothing
      },
    ],
  )
}

///|
fn compare_source_tab_view(
  model : Model,
  report : @app.WorkspaceDecisionReport,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  guard report.dry_report is Some(dry) &&
    model.active_decision_finding(dry) is Some(f) else {
    return @html.div(class="mc-surface-card mc-decision-empty-card", [
      @html.h3(
        class="mc-decision-finding-title",
        "No source comparison available",
      ),
      @html.p(
        class="mc-decision-finding-desc",
        "Configure a DRY snapshot with at least one finding to compare candidate and existing target source snippets side by side.",
      ),
    ])
  }
  @html.div(class="mc-decision-stack", [
    @html.div(class="mc-compare-grid", [
      render_code_site_card("Candidate copy", f.candidate_site, "candidate"),
      render_code_site_card("Existing target", f.target_site, "target"),
    ]),
    @html.div(class="mc-compare-banner", [
      @html.div(class="mc-compare-banner-copy", [
        @assets.decorative_icon(Check, size=Sm),
        @html.span(
          "\{f.explanation} Excerpts come directly from the assessed snapshot using Unicode code-point offsets.",
        ),
      ]),
      @rui.button(
        variant=Outline,
        size=Sm,
        on_click=emit(DecisionSubTabChosen(ScoringRules)),
        "Scoring rules",
      ),
    ]),
  ])
}

///|
fn scoring_rules_tab_view(
  model : Model,
  report : @app.WorkspaceDecisionReport,
  replay : @app.DecisionReplayEvidence,
) -> @html.Html {
  let dry_opt = report.dry_report
  let finding_opt = dry_opt.bind(d => model.active_decision_finding(d))

  let mandatory_rows : Array[@html.Html] = replay.mandatory_checks
    .iter()
    .map(chk => {
      @html.div(class="mc-decision-check-row", [
        @html.div(class="mc-decision-check-info", [
          @html.strong(chk.name),
          @html.span(class="mc-decision-check-detail", chk.detail),
        ]),
        @html.span(
          class=if chk.passed { "mc-pill-good" } else { "mc-pill-warn" },
          if chk.passed {
            "Pass"
          } else {
            "Hold"
          },
        ),
      ])
    })
    .collect()

  let advisory_rows : Array[@html.Html] = replay.advisory_checks
    .iter()
    .map(chk => {
      @html.div(class="mc-decision-check-row", [
        @html.div(class="mc-decision-check-info", [
          @html.strong(chk.name),
          @html.span(class="mc-decision-check-detail", chk.detail),
        ]),
        @html.span(
          class=if chk.passed { "mc-pill-brand" } else { "mc-chip-tag" },
          if chk.passed {
            "Advisory"
          } else {
            "Clear"
          },
        ),
      ])
    })
    .collect()

  let rego_card = @html.section(
    class="mc-surface-card mc-decision-card",
    attrs=@html.Attrs::build().data_set("rego-replay-card", "true"),
    [
      @html.div(class="mc-decision-finding-head", [
        @html.h3(class="mc-decision-finding-title", "Rego decision replay"),
        @html.span(
          class=if replay.allow { "mc-pill-good" } else { "mc-pill-warn" },
          if replay.allow {
            "Allow"
          } else {
            "Hold"
          },
        ),
      ]),
      @html.div(class="mc-decision-digests", [
        @html.div(class="mc-decision-digest-row", [
          @html.span(class="mc-decision-site-label", "Policy"),
          @html.code("\{replay.policy_id} · \{replay.policy_digest}"),
        ]),
        @html.div(class="mc-decision-digest-row", [
          @html.span(class="mc-decision-site-label", "Input digest"),
          @html.code(replay.input_digest),
        ]),
      ]),
      if !replay.blocking_reasons.is_empty() {
        @html.div(class="mc-decision-blocking-box", [
          @html.span(class="mc-kicker", "Why this decision is held"),
          @html.ul(
            class="mc-decision-bullets",
            replay.blocking_reasons.iter().map(r => @html.li(r)).collect(),
          ),
        ])
      } else {
        @html.nothing
      },
      @html.span(class="mc-kicker", "Mandatory checks"),
      @html.div(class="mc-decision-check-list", mandatory_rows),
      @html.span(class="mc-kicker", "Advisory DRY signals (non-blocking)"),
      @html.div(class="mc-decision-check-list", advisory_rows),
    ],
  )

  let contributions_card = match (dry_opt, finding_opt) {
    (Some(dry), Some(f)) =>
      @html.section(class="mc-surface-card mc-decision-card", [
        @html.h3(
          class="mc-decision-finding-title",
          "Analyzer rubric contributions (\{dry.rubric.version})",
        ),
        @html.p(
          class="mc-decision-finding-desc",
          "Each factor below comes directly from the assessed finding. Default weights cap match confidence at \{dry.rubric.body + dry.rubric.signature} and reuse confidence at \{dry.rubric.visibility + dry.rubric.dependency + dry.rubric.targets + dry.rubric.compatible}; each actionable finding debits \{dry.rubric.debit} points.",
        ),
        @html.div(
          class="mc-decision-check-list",
          f.contributions
          .iter()
          .map(c => {
            @html.div(class="mc-decision-check-row", [
              @html.div(class="mc-decision-check-info", [
                @html.strong(c.factor),
                @html.span(class="mc-decision-check-detail", c.detail),
              ]),
              @html.span(
                class=if c.points > 0 { "mc-pill-brand" } else { "mc-chip-tag" },
                "\{c.points} / \{c.max_points}",
              ),
            ])
          })
          .collect(),
        ),
      ])
    _ => @html.nothing
  }

  let scorecard_card : @html.Html = match dry_opt {
    Some(dry) => {
      let heading_score = match dry.change_score {
        Some(sc) => "\{sc} out of 100"
        None => "Incomplete (score withheld)"
      }
      let dim_rows : Array[@html.Html] = dry.dimensions
        .iter()
        .map(dim => {
          let (val_text, pill_class, detail_text) : (String, String, String?) = match
            dim.status {
            Assessed(points~, max_points~, detail~) =>
              ("\{points} / \{max_points}", "mc-pill-brand", Some(detail))
            Incomplete(reason~) => ("Incomplete", "mc-pill-warn", Some(reason))
            NotAssessed(reason~) =>
              ("Not assessed", "mc-chip-tag", Some(reason))
          }
          @html.div(class="mc-decision-dim-row", [
            @html.div(class="mc-decision-check-info", [
              @html.strong(dim.name),
              match detail_text {
                Some(d) => @html.span(class="mc-decision-check-detail", d)
                None => @html.nothing
              },
            ]),
            @html.span(class=pill_class, val_text),
          ])
        })
        .collect()
      @html.aside(
        class="mc-decision-summary-card",
        attrs=@html.Attrs::build().data_set("rubric-scorecard", "true"),
        [
          @html.span(class="mc-kicker", "Honest rubric breakdown"),
          @html.div(class="mc-decision-score-value", heading_score),
          @html.div(class="mc-decision-dim-list", dim_rows),
          @html.p(
            class="mc-decision-advisory-foot",
            "Only Implementation is scored in \{dry.rubric.version}; unassessed dimensions are shown explicitly without fabricated points.",
          ),
        ],
      )
    }
    None =>
      @html.aside(class="mc-decision-summary-card", [
        @html.span(class="mc-kicker", "DRY rubric"),
        @html.p(
          class="mc-decision-hold-note",
          "No DRY snapshot is configured for this workspace. Mandatory Rego decision checks still govern release readiness.",
        ),
      ])
  }

  @html.div(class="mc-decision-grid", [
    @html.div(class="mc-decision-stack", [rego_card, contributions_card]),
    scorecard_card,
  ])
}

///|
/// Live Delivery -> Review `Decision & DRY` surface (`Finding`, `Compare source`,
/// and `Scoring rules`). Works on workspaces with or without OpenSpec changes.
pub fn live_decision_surface(
  model : Model,
  emit : @cmd.Emit[Msg],
) -> @ui.PerspectiveView {
  let load = model.active_decision_load()
  let waiting = load.map(@state.DecisionLoad::is_waiting).unwrap_or(false)
  let top_bar = @html.div(class="mc-decision-topbar", [
    @html.div(class="mc-decision-crumbs", [
      @html.button(
        type_="button",
        class="mc-kb-crumb-btn",
        on_click=emit(ReviewSurfaceChosen(ReviewLanding)),
        "Review",
      ),
      @html.span(class="mc-decision-crumb-sep", "/"),
      @html.span(class="mc-pill-brand", "Decision & DRY"),
    ]),
    @rui.button(
      variant=Outline,
      size=Sm,
      attrs=@ui.enabled_attrs(!waiting),
      on_click=if waiting { @cmd.none } else { emit(DecisionRefreshRequested) },
      [
        @assets.decorative_icon(Refresh, size=Xs),
        @html.span(if waiting { "Refreshing…" } else { "Refresh" }),
      ],
    ),
  ])

  let body : Array[@html.Html] = [top_bar]
  match load {
    Some(DecisionFailed(_, msg, None)) =>
      body.push(
        @html.div(class="mc-surface-card mc-decision-empty-card", [
          @html.h3(
            class="mc-decision-finding-title",
            "Decision evaluation unavailable",
          ),
          @html.p(class="mc-decision-finding-desc", msg),
        ]),
      )
    None | Some(DecisionWaiting(_, None)) =>
      body.push(
        @html.div(class="mc-surface-card mc-decision-empty-card", [
          @html.p(
            class="mc-decision-finding-desc",
            attrs=@html.Attrs::build().role("status"),
            "Evaluating Rego decision policy and DRY snapshot…",
          ),
        ]),
      )
    Some(DecisionReady(_, report))
    | Some(DecisionWaiting(_, Some(report)))
    | Some(DecisionFailed(_, _, Some(report))) => {
      if load is Some(DecisionFailed(_, msg, Some(_))) {
        body.push(
          @html.div(
            class="mc-decision-problem-banner",
            "Refresh failed (showing previous replay): \{msg}",
          ),
        )
      }
      if !report.problems.is_empty() {
        body.push(
          @html.div(class="mc-decision-problem-banner", [
            @html.strong("Workspace configuration notices: "),
            @html.text(report.problems.iter().collect().join(" · ")),
          ]),
        )
      }
      let active_item = model.active_decision_item(report)
      let (subject_title, active_replay) : (String, @app.DecisionReplayEvidence) = match
        active_item {
        Some(it) => (it.title, it.replay)
        None => ("Workspace decision replay", report.workspace_replay)
      }
      let item_picker = if report.items.length() > 1 {
        @html.div(
          class="mc-decision-chip-row",
          attrs=@html.Attrs::build()
            .role("group")
            .aria_label("Select intent item decision"),
          report.items
          .iter()
          .map(it => {
            let sel = active_item.map(a => a.slug == it.slug).unwrap_or(false)
            @html.button(
              type_="button",
              class=if sel { "mc-chip-btn active" } else { "mc-chip-btn" },
              attrs=@html.Attrs::build().aria_pressed(sel.to_string()),
              on_click=emit(DecisionItemSelected(Some(it.slug))),
              "\{it.title} (\{if it.replay.allow { "Allow" } else { "Hold" }})",
            )
          })
          .collect(),
        )
      } else {
        @html.nothing
      }
      body.push(
        @html.div(class="mc-decision-header", [
          @html.h2(class="mc-decision-title", subject_title),
          item_picker,
          decision_sub_tabs(model.decision.sub_tab, emit),
        ]),
      )
      let panel = match model.decision.sub_tab {
        Finding => finding_tab_view(model, report, active_replay, emit)
        CompareSource => compare_source_tab_view(model, report, emit)
        ScoringRules => scoring_rules_tab_view(model, report, active_replay)
      }
      body.push(
        @html.div(
          class="mc-decision-panel",
          attrs=@html.Attrs::build()
            .role("tabpanel")
            .aria_labelledby(model.decision.sub_tab.tab_id()),
          panel,
        ),
      )
    }
  }
  @ui.PerspectiveView::of_canvas(@html.div(class="mc-decision-surface", body))
}
