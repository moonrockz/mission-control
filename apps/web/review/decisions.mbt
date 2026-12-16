// Delivery -> Review `Delivery checks` (`Results`, `Repeated code`, and
// `Compare source`) plus its Review landing entry (Wave 7 Task 3.2, DEC-2..DEC-4).
// Pure Rabbita view — zero `extern "js"`, zero DOM side effects.

///|
/// The question that `Delivery checks` answers. It is the first text below the
/// name in the landing entry and on the screen.
let delivery_question = "Can this change be delivered, and does it repeat existing code?"

///|
/// Entry card for `Delivery checks` shown on the Review landing page alongside
/// `Comments`, available even when a workspace has zero OpenSpec changes.
fn decision_landing_entry(model : Model, emit : @cmd.Emit[Msg]) -> @html.Html {
  let (detail, pills) : (String, Array[@html.Html]) = match
    model.active_decision_load() {
    Some(DecisionReady(_, report)) => {
      let verdict_pill = match report.items.length() {
        0 => verdict_badge(report.workspace_replay.allow)
        1 => verdict_badge(report.items[0].replay.allow)
        all => {
          // Several changes have several results, so the entry counts them.
          let held = report.items.iter().filter(i => !i.replay.allow).count()
          if held == 0 {
            verdict_badge(true)
          } else {
            @html.span(
              class="mc-pill-warn",
              "\{held} of \{all} changes on hold",
            )
          }
        }
      }
      let repeated_code = match report.dry_report {
        Some(dry) if dry.change_score is None =>
          "Repeated code: check incomplete"
        Some(dry) if dry.findings.is_empty() => "No repeated code found"
        Some(dry) =>
          "Repeated code: \{plural(dry.findings.length(), "finding", "findings")}"
        None if report.configured_dry => "Repeated code: check unavailable"
        None => "Repeated code: not checked"
      }
      (
        delivery_question,
        [verdict_pill, @html.span(class="mc-chip-tag", repeated_code)],
      )
    }
    Some(DecisionFailed(_, msg, _)) => ("The checks did not run: \{msg}", [])
    Some(DecisionWaiting(_, _)) => ("The checks are running…", [])
    None => (delivery_question, [])
  }
  @html.section(class="mc-comments-entry", [
    @html.button(
      type_="button",
      class="mc-kb-bundle-open mc-comments-entry-btn",
      attrs=@html.Attrs::build()
        .aria_label("Open Delivery checks")
        .data_set("review-entry", "delivery-checks"),
      on_click=emit(ReviewSurfaceChosen(ReviewDecision)),
      [
        @html.span(class="mc-comments-entry-title", [
          @assets.decorative_icon(Shield, size=Sm),
          @html.span("Delivery checks"),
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
    attrs=@html.Attrs::build().role("tablist").aria_label("Delivery checks"),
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
/// The result of the required checks: the only words for it are `Allow` and `Hold`.
fn verdict_badge(allow : Bool) -> @html.Html {
  if allow {
    @html.span(class="mc-pill-good", "Allow")
  } else {
    @html.span(class="mc-pill-warn", "Hold")
  }
}

///|
/// The words of `DRY`. Each tab has them at its first use.
let dry_words = "DRY, do not repeat yourself"

///|
fn dry_score_block(title : String, dry : @app.DryDecisionSummary) -> @html.Html {
  let (value, note) : (String, String) = match dry.change_score {
    Some(score) =>
      (
        "\{score} out of 100",
        "Advice only. Reference coverage: \{dry.coverage}.",
      )
    None =>
      ("Incomplete", "Advice only. A check that the score needs is missing.")
  }
  @html.div(class="mc-decision-score-block", [
    @html.span(class="mc-kicker", title),
    @html.div(class="mc-decision-score-value", value),
    @html.span(class="mc-decision-score-sub", note),
  ])
}

///|
/// The score and the confidence of the selected finding, beside the finding.
fn repeated_code_summary(
  replay : @app.DecisionReplayEvidence,
  dry_opt : @app.DryDecisionSummary?,
  finding_opt : @app.DryFindingDetail?,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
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
      match dry_opt {
        Some(dry) => dry_score_block("Score (\{dry_words})", dry)
        None => @html.nothing
      },
      @html.fragment(meters),
      @html.div(class="mc-decision-verdict-row", [
        @html.span("Result of the required checks"),
        verdict_badge(replay.allow),
      ]),
      @html.button(
        type_="button",
        class="mc-decision-explain-btn",
        attrs=@html.Attrs::build().data_set("decision-action", "explain-score"),
        on_click=emit(DecisionSubTabChosen(Results)),
        [
          @html.span(class="mc-decision-explain-left", [
            @assets.decorative_icon(Gauge, size=Sm),
            @html.span("Explain the score"),
          ]),
          @assets.decorative_icon(ChevronRight, size=Sm),
        ],
      ),
    ],
  )
}

///|
/// How the analyzer counted the confidence of one finding.
fn factors_block(
  dry : @app.DryDecisionSummary,
  finding : @app.DryFindingDetail,
) -> @html.Html {
  guard !finding.contributions.is_empty() else { return @html.nothing }
  @html.div(
    class="mc-decision-list-block",
    attrs=@html.Attrs::build().data_set("analyzer-factors", "true"),
    [
      @html.span(class="mc-kicker", "How the confidence was counted"),
      @html.p(
        class="mc-decision-score-sub",
        "In \{dry.rubric.version}, the match is at most \{dry.rubric.body + dry.rubric.signature} points and the reuse at most \{dry.rubric.visibility + dry.rubric.dependency + dry.rubric.targets + dry.rubric.compatible}. A finding that asks for action takes \{dry.rubric.debit} points from the score.",
      ),
      @html.div(
        class="mc-decision-check-list",
        finding.contributions
        .iter()
        .map(c => {
          check_row(
            c.factor,
            Some(c.detail),
            @html.span(
              class="mc-decision-points",
              "\{c.points} / \{c.max_points}",
            ),
          )
        })
        .collect(),
      ),
    ],
  )
}

///|
fn check_row(
  name : String,
  detail : String?,
  state : @html.Html,
  held~ : Bool = false,
) -> @html.Html {
  @html.div(
    class=if held {
      "mc-decision-check-row mc-decision-check-held"
    } else {
      "mc-decision-check-row"
    },
    [
      @html.div(class="mc-decision-check-info", [
        @html.strong(name),
        match detail {
          Some(text) => @html.span(class="mc-decision-check-detail", text)
          None => @html.nothing
        },
      ]),
      state,
    ],
  )
}

///|
fn repeated_code_tab_view(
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
            .aria_label("Select a finding"),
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
        factors_block(dry, f),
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
          @html.h3(class="mc-decision-finding-title", "No repeated code found"),
          @html.p(
            class="mc-decision-finding-desc",
            "The check of the snapshot found no code that repeats other code. Reference coverage: \{dry.coverage}.",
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
                "The snapshot could not be loaded"
              } else {
                "Repeated code is not checked in this workspace"
              },
            ),
            @html.p(
              class="mc-decision-finding-desc",
              if report.configured_dry {
                "Correct the path or the format of the snapshot, as the notice above says, and then select Refresh. The required checks in Results do not need it."
              } else {
                "Add `[dry]` with `snapshot = \"fixtures/dry-snapshot.json\"` to `mission-control.toml` to see code that repeats other code, with the two sources side by side. The required checks in Results do not need it."
              },
            ),
          ],
        ),
      ])
  }
  @html.div(class="mc-decision-grid", [
    left,
    repeated_code_summary(replay, dry_opt, finding_opt, emit),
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
        "This tab shows the two sources of a finding, and this workspace has no finding. The tab Repeated code says why.",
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
          "The excerpts come from the snapshot that was checked, not from the files on disk now.",
        ),
      ]),
      @rui.button(
        variant=Outline,
        size=Sm,
        on_click=emit(DecisionSubTabChosen(Results)),
        "Results",
      ),
    ]),
  ])
}

///|
/// The results in the order of the question: the required checks with the ones
/// that did not pass first, the advice, and the digests for a replay.
fn results_tab_view(
  report : @app.WorkspaceDecisionReport,
  replay : @app.DecisionReplayEvidence,
) -> @html.Html {
  let checks = replay.mandatory_checks
  let failed = checks.filter(c => !c.passed)
  let required_rows : Array[@html.Html] = []
  for check in failed {
    required_rows.push(
      check_row(
        check.name,
        Some(check.detail),
        @html.span(class="mc-pill-warn", "Hold"),
        held=true,
      ),
    )
  }
  for check in checks {
    if check.passed {
      required_rows.push(
        check_row(
          check.name,
          Some(check.detail),
          @html.span(class="mc-gate-passed", "Pass"),
        ),
      )
    }
  }
  // The row of a check has its own reason. Only a reason without a row shows here.
  let other_reasons = replay.blocking_reasons.filter(reason => {
    !failed.iter().any(c => reason == "\{c.name}: \{c.detail}")
  })
  let required_card = @html.section(
    class="mc-surface-card mc-decision-card",
    attrs=@html.Attrs::build().data_set("required-checks", "true"),
    [
      @html.div(class="mc-decision-finding-head", [
        @html.h3(class="mc-decision-finding-title", "Required checks"),
        verdict_badge(replay.allow),
        @html.span(
          class="mc-decision-score-sub",
          if failed.is_empty() {
            "\{checks.length()} of \{checks.length()} passed"
          } else {
            "\{failed.length()} of \{checks.length()} did not pass"
          },
        ),
      ]),
      if other_reasons.is_empty() {
        @html.nothing
      } else {
        @html.ul(
          class="mc-decision-bullets",
          other_reasons.iter().map(r => @html.li(r)).collect(),
        )
      },
      @html.div(class="mc-decision-check-list", required_rows),
    ],
  )
  let advice_card = @html.section(
    class="mc-surface-card mc-decision-card",
    attrs=@html.Attrs::build().data_set("advice", "true"),
    [
      @html.div(class="mc-decision-finding-head", [
        @html.h3(class="mc-decision-finding-title", "Advice"),
        @html.span(
          class="mc-decision-score-sub",
          if report.dry_report is None {
            "It never changes Allow or Hold."
          } else {
            "About repeated code (\{dry_words}). It never changes Allow or Hold."
          },
        ),
      ]),
      if report.dry_report is None {
        @html.p(
          class="mc-decision-finding-desc",
          if report.configured_dry {
            "The snapshot could not be loaded, so repeated code was not checked."
          } else {
            "Repeated code is not checked in this workspace."
          },
        )
      } else {
        @html.div(
          class="mc-decision-check-list",
          replay.advisory_checks
          .iter()
          .map(check => {
            check_row(
              check.name,
              Some(check.detail),
              if check.passed {
                @html.span(class="mc-pill-brand", "Advice")
              } else {
                @html.span(class="mc-decision-points", "Clear")
              },
            )
          })
          .collect(),
        )
      },
    ],
  )
  let replay_block = @html.section(
    class="mc-decision-digests",
    attrs=@html.Attrs::build().data_set("rego-replay-card", "true"),
    [
      @html.h3(class="mc-kicker", "Decision replay"),
      @html.div(class="mc-decision-digest-row", [
        @html.span("Policy"),
        @html.code("\{replay.policy_id} · \{replay.policy_digest}"),
      ]),
      @html.div(class="mc-decision-digest-row", [
        @html.span("Input digest"),
        @html.code(replay.input_digest),
      ]),
    ],
  )
  let results = @html.div(class="mc-decision-stack", [
    required_card, advice_card, replay_block,
  ])
  match report.dry_report {
    Some(dry) =>
      @html.div(class="mc-decision-grid", [results, dry_scorecard(dry)])
    None => results
  }
}

///|
/// The DRY score by dimension. A dimension without an assessment says so.
fn dry_scorecard(dry : @app.DryDecisionSummary) -> @html.Html {
  let rows : Array[@html.Html] = dry.dimensions
    .iter()
    .map(dim => {
      match dim.status {
        Assessed(points~, max_points~, detail~) =>
          check_row(
            dim.name,
            Some(detail),
            @html.span(class="mc-decision-points", "\{points} / \{max_points}"),
          )
        Incomplete(reason~) =>
          check_row(
            dim.name,
            Some(reason),
            @html.span(class="mc-pill-warn", "Incomplete"),
          )
        NotAssessed(reason~) =>
          check_row(
            dim.name,
            // The state already says this. A different reason stays.
            if reason == "Not assessed in \{dry.rubric.version}" {
              None
            } else {
              Some(reason)
            },
            @html.span(class="mc-decision-points", "Not assessed"),
          )
      }
    })
    .collect()
  @html.aside(
    class="mc-decision-summary-card",
    attrs=@html.Attrs::build().data_set("rubric-scorecard", "true"),
    [
      dry_score_block("DRY score", dry),
      @html.div(class="mc-decision-check-list", rows),
      @html.p(
        class="mc-decision-advisory-foot",
        "Rules of the score: \{dry.rubric.version}.",
      ),
    ],
  )
}

///|
fn crumb_separator() -> @html.Html {
  @html.span(
    class="mc-decision-crumb-sep",
    attrs=@html.Attrs::build().aria_hidden("true"),
    "/",
  )
}

///|
fn notice_card(text : String) -> @html.Html {
  @html.div(class="mc-surface-card mc-decision-empty-card", [
    @html.p(
      class="mc-decision-finding-desc",
      attrs=@html.Attrs::build().role("status"),
      text,
    ),
  ])
}

///|
/// The other changes of the workspace, each with its result.
fn change_picker(
  report : @app.WorkspaceDecisionReport,
  shown : @state.DecisionSubject,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let only_this = report.items.length() == 1 && shown is ChangeResult(_)
  if report.items.is_empty() || only_this {
    return @html.nothing
  }
  @html.div(
    class="mc-decision-chip-row",
    attrs=@html.Attrs::build().role("group").aria_label("Select a change"),
    report.items
    .iter()
    .map(item => {
      let selected = shown == ChangeResult(item)
      @html.button(
        type_="button",
        class=if selected { "mc-chip-btn active" } else { "mc-chip-btn" },
        attrs=@html.Attrs::build().aria_pressed(selected.to_string()),
        on_click=emit(DecisionItemSelected(Some(item.slug))),
        "\{item.title} (\{if item.replay.allow { "Allow" } else { "Hold" }})",
      )
    })
    .collect(),
  )
}

///|
/// Live Delivery -> Review `Delivery checks` surface (`Results`, `Repeated code`,
/// and `Compare source`). Works on workspaces with or without OpenSpec changes.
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
      crumb_separator(),
      match model.decision_document() {
        Some(doc) =>
          @html.fragment([
            @html.button(
              type_="button",
              class="mc-kb-crumb-btn mc-decision-back",
              on_click=emit(ReviewSurfaceChosen(ReviewReader)),
              doc.title,
            ),
            crumb_separator(),
          ])
        None => @html.nothing
      },
      @html.span("Delivery checks"),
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

  let subject = load
    .bind(@state.DecisionLoad::report)
    .map(report => (report, model.decision_subject(report)))
  let title = match subject {
    Some((_, ChangeResult(item))) => item.title
    Some((_, NoResult(title~))) => title
    Some((_, WholeWorkspace)) => "The whole workspace"
    None => "Delivery checks"
  }
  let body : Array[@html.Html] = [
    top_bar,
    @html.div(class="mc-decision-header", [
      @html.h2(
        id=@state.decision_title_id,
        class="mc-decision-title",
        attrs=@html.Attrs::build().tabindex(-1),
        title,
      ),
      @html.p(class="mc-decision-question", delivery_question),
      match subject {
        Some((report, shown)) => change_picker(report, shown, emit)
        None => @html.nothing
      },
    ]),
  ]
  if load is Some(DecisionFailed(_, msg, last)) {
    body.push(
      @html.div(
        class="mc-decision-problem-banner",
        attrs=@html.Attrs::build().role("alert"),
        if last is None {
          "The checks did not run: \{msg}"
        } else {
          "The refresh failed, so these are the earlier results: \{msg}"
        },
      ),
    )
  }
  match subject {
    None =>
      if !(load is Some(DecisionFailed(_, _, _))) {
        body.push(notice_card("The checks are running…"))
      }
    Some((report, shown)) => {
      if !report.problems.is_empty() {
        body.push(
          @html.div(class="mc-decision-problem-banner", [
            @html.strong("Notices about the configuration: "),
            @html.text(report.problems.iter().collect().join(" · ")),
          ]),
        )
      }
      let replay = match shown {
        ChangeResult(item) => Some(item.replay)
        WholeWorkspace => Some(report.workspace_replay)
        NoResult(..) => None
      }
      match replay {
        Some(replay) => {
          body.push(decision_sub_tabs(model.decision.sub_tab, emit))
          body.push(
            @html.div(
              class="mc-decision-panel",
              attrs=@html.Attrs::build()
                .role("tabpanel")
                .aria_labelledby(model.decision.sub_tab.tab_id()),
              match model.decision.sub_tab {
                Results => results_tab_view(report, replay)
                RepeatedCode =>
                  repeated_code_tab_view(model, report, replay, emit)
                CompareSource => compare_source_tab_view(model, report, emit)
              },
            ),
          )
        }
        None =>
          body.push(
            notice_card(
              if waiting {
                "The checks are running…"
              } else {
                "The checks have no result for this change."
              },
            ),
          )
      }
    }
  }
  @ui.PerspectiveView::of_canvas(
    @html.div(class="mc-kb-landing", [
      @html.div(class="mc-decision-surface", body),
    ]),
  )
}
