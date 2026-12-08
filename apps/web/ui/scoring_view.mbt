// `Scoring` inspector dock panel, exact-decimal scorecard view, and
// truncated score formatter for non-tab badges (UI-1, UI-2, UI-3, SCORE-6).

///|
/// Panel id of the `Scoring` tab in the inspector dock.
pub let scoring_panel_id : String = "scoring"

///|
/// Formats an exact decimal score for badges and summaries outside the
/// `Scoring` tab by truncating to at most 1 decimal place (never rounding up)
/// and printing no trailing `.0` (UI-2).
pub fn format_shown_score(score : @numerics.Decimal) -> String {
  score.trunc(places=1).to_string()
}

///|
/// Formats a wire outcome for badges outside the `Scoring` tab: `"A · 97.1"`
/// (truncated, never rounded up) or `"No score"`.
pub fn format_outcome_badge(outcome : @app.WireScoreOutcome) -> String {
  match outcome {
    Scored(score~, grade~) => "\{grade} · \{format_shown_score(score)}"
    Unscored => "No score"
  }
}

///|
/// Formats a wire outcome with exact server decimal text for the `Scoring` tab:
/// `"A · 97.17"` or `"No score"`.
pub fn format_outcome_exact(outcome : @app.WireScoreOutcome) -> String {
  match outcome {
    Scored(score~, grade~) => "\{grade} · \{score.to_string()}"
    Unscored => "No score"
  }
}

///|
/// Formats the decode-failure notice for `evaluate_workspace_sdlc`,
/// `save_workspace_workflow`, or `read_scorecard`. Names the command, advises
/// reloading the page, and never claims that a save failed (WIRE-1).
pub fn sdlc_decode_notice(command : String) -> String {
  "Could not read the reply of \{command}. Load the page again."
}

///|
/// User actions emitted from the `Scoring` inspector tab.
#derive(Eq, Debug)
pub(all) enum ScoringAction {
  /// Activate a finding or scored part on 1-based file line `line` to jump to
  /// Source mode while keeping `Scoring` selected (UI-3).
  LineChosen(Int32)
  /// Open the enclosing live intent item scorecard from the container line.
  ContainerChosen(String)
  /// Return from the container scorecard to the open document scorecard.
  BackToDocumentChosen
}

///|
pub extend ScoringAction with Eq::{equal, not_equal}

///|
pub extend ScoringAction with @debug.Debug::{to_repr}

///|
/// Ready-state view data for the `Scoring` inspector panel.
#derive(Eq, Debug)
pub(all) struct ScoringPanelData {
  /// The currently displayed scorecard reply (document or container).
  reply : @app.ScorecardReply
  /// Grade of the open document (for the tab badge, even while inspecting its
  /// container). `None` when the open document is unscored.
  document_grade : String?
  /// Fingerprint of the reader's loaded text for the open document, if loaded.
  text_fingerprint : String?
  /// Total number of lines in the reader's loaded text, if loaded.
  text_line_count : Int32?
  /// True when the document text and scorecard fingerprints remained different
  /// after the single automatic reload (UI-3).
  fingerprint_stale : Bool
  /// True when currently inspecting the enclosing container's scorecard.
  viewing_container : Bool
}

///|
pub extend ScoringPanelData with Eq::{equal, not_equal}

///|
pub extend ScoringPanelData with @debug.Debug::{to_repr}

///|
/// States of the `Scoring` inspector tab, paralleling `CommentsSection`.
#derive(Eq, Debug)
pub(all) enum ScoringSection {
  /// Open document is from a mount outside the workspace tree.
  ScoringUnavailableMount
  /// Waiting for `read_scorecard`.
  ScoringLoading
  /// Server refused `read_scorecard`.
  ScoringRefused(String)
  /// UI could not decode the `read_scorecard` reply.
  ScoringDecodeFailed(String)
  /// Scorecard loaded and ready to display.
  ScoringReady(ScoringPanelData)
}

///|
pub extend ScoringSection with Eq::{equal, not_equal}

///|
pub extend ScoringSection with @debug.Debug::{to_repr}

///|
fn scoring_tab_badge(section : ScoringSection) -> String {
  match section {
    ScoringReady(panel) => panel.document_grade.unwrap_or("")
    ScoringUnavailableMount
    | ScoringLoading
    | ScoringRefused(_)
    | ScoringDecodeFailed(_) => ""
  }
}

///|
fn severity_label(sev : @app.WireFindingSeverity) -> String {
  match sev {
    Error => "error"
    Warning => "warning"
    Info => "info"
  }
}

///|
fn severity_pill_class(sev : @app.WireFindingSeverity) -> String {
  match sev {
    Error => "mc-pill-danger"
    Warning => "mc-pill-warn"
    Info => "mc-pill-muted"
  }
}

///|
/// True when a finding or scored part on 1-based `line_opt` may render as an
/// interactive Source-jump control (UI-3):
/// - Not viewing a container scorecard
/// - Not in fingerprint-stale state
/// - Scorecard has a document fingerprint equal to the reader text fingerprint
/// - `line` is within `1..=text_line_count`.
pub fn is_scoring_line_linkable(
  panel : ScoringPanelData,
  line_opt : Int32?,
) -> Bool {
  guard !panel.viewing_container && !panel.fingerprint_stale else {
    return false
  }
  guard line_opt is Some(line) && line >= 1 else { return false }
  guard panel.reply.fingerprint is Some(sc_fp) &&
    panel.text_fingerprint is Some(txt_fp) &&
    sc_fp == txt_fp else {
    return false
  }
  match panel.text_line_count {
    Some(total) => line <= total
    None => false
  }
}

///|
fn render_finding_row(
  panel : ScoringPanelData,
  finding : @app.WireScoreFinding,
  on : (ScoringAction) -> @cmd.Cmd,
) -> @html.Html {
  let pts_text = if finding.points.is_zero() {
    "0"
  } else {
    "-\{finding.points.to_string()}"
  }
  let line_badge : @html.Html = match finding.line {
    Some(l) =>
      @html.span(
        style=[
          "font-family:var(--mc-mono);font-size:0.75rem;color:var(--rui-muted-foreground)",
        ],
        "L\{l}",
      )
    None => @html.nothing
  }
  let body : Array[@html.Html] = [
    @html.span(
      style=[
        "font-family:var(--mc-mono);font-weight:600;min-width:3rem;display:inline-block",
      ],
      pts_text,
    ),
    @html.span(
      style=["font-family:var(--mc-mono);font-size:0.75rem;font-weight:500"],
      finding.rule,
    ),
    @html.span(
      class=severity_pill_class(finding.severity),
      severity_label(finding.severity),
    ),
    line_badge,
    @html.span(
      style=["color:var(--rui-muted-foreground);font-size:0.75rem"],
      finding.message,
    ),
  ]
  if is_scoring_line_linkable(panel, finding.line) {
    let target_line = finding.line.unwrap()
    @html.button(
      class="mc-scoring-link",
      style=[
        "display:flex;flex-wrap:wrap;align-items:baseline;gap:0.375rem;width:100%;text-align:left;background:transparent;border:none;padding:0.25rem 0.375rem;border-radius:0.375rem;cursor:pointer;color:inherit",
      ],
      attrs=@html.Attrs::build()
        .data_set("scoring-line", target_line.to_string())
        .title("Jump to line \{target_line} in Source"),
      on_click=on(LineChosen(target_line)),
      body,
    )
  } else {
    @html.div(
      class="mc-scoring-finding-text",
      style=[
        "display:flex;flex-wrap:wrap;align-items:baseline;gap:0.375rem;padding:0.25rem 0.375rem",
      ],
      body,
    )
  }
}

///|
fn render_entry_block(
  panel : ScoringPanelData,
  entry : @app.WireScorecardEntry,
  on : (ScoringAction) -> @cmd.Cmd,
) -> @html.Html {
  let score_text = match entry.outcome {
    Scored(score~, ..) => score.to_string()
    Unscored => "No score"
  }
  let header_children : Array[@html.Html] = [
    @html.span(
      style=[
        "font-family:var(--mc-mono);font-weight:600;min-width:3.25rem;display:inline-block",
      ],
      score_text,
    ),
    @html.span(style=["font-weight:500;flex:1"], entry.label),
  ]
  if entry.line is Some(l) {
    header_children.push(
      @html.span(
        style=[
          "font-family:var(--mc-mono);font-size:0.75rem;color:var(--rui-muted-foreground)",
        ],
        "L\{l}",
      ),
    )
  }
  let header_row : @html.Html = if is_scoring_line_linkable(panel, entry.line) {
    let target_line = entry.line.unwrap()
    @html.button(
      class="mc-scoring-link",
      style=[
        "display:flex;align-items:baseline;gap:0.5rem;width:100%;text-align:left;background:transparent;border:none;padding:0.25rem 0.375rem;border-radius:0.375rem;cursor:pointer;color:inherit;font-size:0.8125rem",
      ],
      attrs=@html.Attrs::build()
        .data_set("scoring-entry-line", target_line.to_string())
        .title("Jump to line \{target_line} in Source"),
      on_click=on(LineChosen(target_line)),
      header_children,
    )
  } else {
    @html.div(
      class="mc-scoring-entry-text",
      style=[
        "display:flex;align-items:baseline;gap:0.5rem;padding:0.25rem 0.375rem;font-size:0.8125rem",
      ],
      header_children,
    )
  }
  let children : Array[@html.Html] = [header_row]
  if !entry.findings.is_empty() {
    children.push(
      @html.div(
        style=[
          "margin-left:1rem;padding-left:0.5rem;border-left:2px solid var(--rui-border);display:flex;flex-direction:column;gap:0.25rem",
        ],
        entry.findings
        .iter()
        .map(f => render_finding_row(panel, f, on))
        .collect(),
      ),
    )
  }
  @html.div(
    style=[
      "padding:0.375rem 0;border-bottom:1px solid var(--rui-border);display:flex;flex-direction:column;gap:0.25rem",
    ],
    children,
  )
}

///|
fn render_rubric(rubric : @app.WireRubric) -> @html.Html {
  let formula_rows : Array[@html.Html] = rubric.formula
    .iter()
    .map(fl => {
      @html.div(
        style=["display:flex;gap:0.5rem;font-size:0.75rem;line-height:1.4"],
        [
          @html.span(
            style=["font-weight:600;min-width:4.5rem;flex:none"],
            fl.level,
          ),
          @html.span(style=["color:var(--rui-muted-foreground)"], fl.text),
        ],
      )
    })
    .collect()
  let band_pills : Array[@html.Html] = rubric.bands
    .iter()
    .map(b => {
      @html.span(
        class=grade_badge_class(b.grade.to_string()),
        style=["font-size:0.7rem"],
        "\{b.grade} ≥ \{b.min_score.to_string()}",
      )
    })
    .collect()
  let rule_rows : Array[@html.Html] = rubric.rules
    .iter()
    .map(r => {
      let layer_note = match r.weight_layer {
        Some(layer) if r.weight != r.default_weight =>
          " (\{layer} changed the weight from \{r.default_weight.to_string()})"
        Some(layer) => " (\{layer})"
        None => " (\{r.defined_in})"
      }
      @html.div(
        style=[
          "display:flex;flex-wrap:wrap;align-items:baseline;gap:0.375rem;font-size:0.75rem;padding:0.2rem 0",
        ],
        [
          @html.span(
            style=[
              "font-family:var(--mc-mono);font-weight:600;min-width:2.5rem",
            ],
            r.weight.to_string(),
          ),
          @html.span(style=["font-family:var(--mc-mono)"], r.rule),
          @html.span(
            style=["color:var(--rui-muted-foreground)"],
            "\{r.source}\{layer_note}",
          ),
        ],
      )
    })
    .collect()
  @html.section(
    class="mc-scoring-rubric",
    style=[
      "margin-top:0.75rem;padding-top:0.75rem;border-top:1px solid var(--rui-border);display:flex;flex-direction:column;gap:0.5rem",
    ],
    [
      @html.h4(
        style=[
          "margin:0;font-size:0.8125rem;font-weight:600;color:var(--rui-foreground)",
        ],
        "How this score is made",
      ),
      @html.div(
        style=["display:flex;flex-direction:column;gap:0.25rem"],
        formula_rows,
      ),
      @html.div(style=["display:flex;flex-wrap:wrap;gap:0.375rem"], band_pills),
      @html.div(
        style=["display:flex;flex-direction:column;gap:0.125rem"],
        rule_rows,
      ),
      @html.p(
        style=[
          "margin:0;font-size:0.75rem;color:var(--rui-muted-foreground);line-height:1.4",
        ],
        "This score uses only the committed project configuration files, and not the local override file or a personal setting.",
      ),
      @html.div(
        style=[
          "font-family:var(--mc-mono);font-size:0.7rem;color:var(--rui-muted-foreground)",
        ],
        "Rubric digest: \{rubric.digest}",
      ),
    ],
  )
}

///|
/// Renders the body of the `Scoring` inspector panel.
pub fn scoring_section(
  section : ScoringSection,
  on : (ScoringAction) -> @cmd.Cmd,
) -> @html.Html {
  let body : Array[@html.Html] = match section {
    ScoringUnavailableMount =>
      [
        @html.p(
          class="mc-comment-empty",
          "A score is not available for this document, because it is from a mount outside the workspace.",
        ),
      ]
    ScoringLoading =>
      [@html.p(class="mc-comment-empty", "Loading scorecard…")]
    ScoringRefused(message) =>
      [
        @html.p(
          class="mc-comment-error",
          attrs=@html.Attrs::build().role("alert"),
          message,
        ),
      ]
    ScoringDecodeFailed(message) =>
      [
        @html.p(
          class="mc-comment-error",
          attrs=@html.Attrs::build().role("alert"),
          message,
        ),
      ]
    ScoringReady(panel) => {
      let reply = panel.reply
      let nodes : Array[@html.Html] = []

      if panel.viewing_container {
        nodes.push(
          @html.button(
            class="mc-btn-ghost",
            style=[
              "align-self:flex-start;font-size:0.75rem;padding:0.25rem 0.5rem;margin-bottom:0.25rem",
            ],
            on_click=on(BackToDocumentChosen),
            "← Back to document",
          ),
        )
      }

      // Header: outcome badge (exact decimal text) or No score.
      let outcome_badge : @html.Html = match reply.outcome {
        Scored(score~, grade~) =>
          @html.span(
            class=grade_badge_class(grade.to_string()),
            "\{grade} · \{score.to_string()}",
          )
        Unscored => @html.span(class="mc-pill-muted", "No score")
      }
      nodes.push(
        @html.div(
          style=[
            "display:flex;align-items:center;justify-content:space-between;gap:0.5rem",
          ],
          [
            @html.span(
              style=["font-weight:600;font-size:0.875rem"],
              if panel.viewing_container {
                "Container score"
              } else {
                "Document score"
              },
            ),
            outcome_badge,
          ],
        ),
      )

      if reply.outcome is Unscored {
        nodes.push(
          @html.p(
            class="mc-comment-empty",
            style=["margin:0.25rem 0"],
            if panel.viewing_container {
              "No member of this item has a score."
            } else {
              "No scoring rule selects this document."
            },
          ),
        )
      }

      if panel.fingerprint_stale {
        nodes.push(
          @html.p(
            class="mc-comment-error",
            attrs=@html.Attrs::build().role("status"),
            "The document changed since this scorecard was read.",
          ),
        )
      }

      // Rule problems BEFORE scored parts (SCORE-6, UI-1).
      if !reply.rule_problems.is_empty() {
        let count = reply.rule_problems.length()
        let problem_rows : Array[@html.Html] = reply.rule_problems
          .iter()
          .map(rp => {
            let prefix = match rp.rule {
              Some(rule_name) => "\{rule_name} (\{rp.subject}): "
              None => "\{rp.subject}: "
            }
            @html.li(
              style=["font-size:0.75rem;line-height:1.4"],
              "\{prefix}\{rp.message}",
            )
          })
          .collect()
        nodes.push(
          @html.div(
            class="mc-scoring-rule-problems",
            attrs=@html.Attrs::build().role("alert"),
            style=[
              "padding:0.5rem 0.625rem;border:1px solid var(--mc-danger-border, var(--rui-destructive));border-radius:0.5rem;display:flex;flex-direction:column;gap:0.25rem",
            ],
            [
              @html.div(
                style=["font-weight:600;font-size:0.75rem"],
                "\{count} rule problem(s). The score is not complete.",
              ),
              @html.ul(
                style=[
                  "margin:0;padding-left:1.125rem;display:flex;flex-direction:column;gap:0.125rem",
                ],
                problem_rows,
              ),
            ],
          ),
        )
      }

      // Scored entries (parts for document, members for container).
      if !reply.entries.is_empty() {
        let kind_word = if panel.viewing_container {
          "members"
        } else {
          "parts"
        }
        let summary_text = match reply.lowest {
          Some(low) =>
            "\{reply.scored_count} scored \{kind_word}, lowest \{low.score.to_string()} (\{low.label})"
          None => "\{reply.scored_count} scored \{kind_word}"
        }
        nodes.push(
          @html.div(
            style=[
              "font-size:0.75rem;color:var(--rui-muted-foreground);margin-top:0.25rem",
            ],
            summary_text,
          ),
        )
        nodes.push(
          @html.div(
            style=["display:flex;flex-direction:column"],
            reply.entries
            .iter()
            .map(e => render_entry_block(panel, e, on))
            .collect(),
          ),
        )
      }

      // Findings on the document / target itself.
      if reply.findings.is_empty() {
        if !panel.viewing_container {
          nodes.push(
            @html.div(
              style=[
                "font-size:0.75rem;color:var(--rui-muted-foreground);padding:0.25rem 0",
              ],
              "Findings on the document: none",
            ),
          )
        }
      } else {
        nodes.push(
          @html.div(
            style=["display:flex;flex-direction:column;gap:0.25rem"],
            [
              @html.div(
                style=["font-size:0.75rem;font-weight:600"],
                "Findings on the document",
              ),
              ..reply.findings.iter().map(f => render_finding_row(panel, f, on)),
            ],
          ),
        )
      }

      // Container summary line (when document belongs to a live intent item).
      if !panel.viewing_container && reply.container is Some(c) {
        let low_part = match c.lowest_member_score {
          Some(l) => ", lowest \{l.to_string()}"
          None => ""
        }
        nodes.push(
          @html.button(
            class="mc-scoring-container-link",
            style=[
              "display:flex;align-items:center;justify-content:space-between;gap:0.5rem;width:100%;padding:0.5rem 0.625rem;border:1px solid var(--rui-border);border-radius:0.5rem;background:transparent;cursor:pointer;text-align:left;color:inherit;font-size:0.75rem",
            ],
            on_click=on(ContainerChosen(c.item_id)),
            [
              @html.span(style=["font-weight:600"], "In \{c.label}"),
              @html.span(
                style=["color:var(--rui-muted-foreground)"],
                "\{format_outcome_exact(c.outcome)} · \{c.member_count} members\{low_part}",
              ),
            ],
          ),
        )
      }

      // Merge problems.
      if !reply.problems.is_empty() {
        nodes.push(
          @html.div(
            style=[
              "font-size:0.75rem;color:var(--rui-muted-foreground);display:flex;flex-direction:column;gap:0.2rem",
            ],
            [
              @html.div(style=["font-weight:600"], "Plan notices"),
              ..reply.problems.iter().map(p => @html.div(p)),
            ],
          ),
        )
      }

      // Rubric at the end (always present, including for Unscored targets).
      nodes.push(render_rubric(reply.rubric))
      nodes
    }
  }
  @html.div(
    class="mc-scoring-panel",
    style=["display:flex;flex-direction:column;gap:0.5rem"],
    body,
  )
}

///|
/// The `Scoring` panel of the inspector dock, placed after `Comments` in
/// Review and the Knowledge Base reader (UI-1).
pub fn scoring_dock_panel(
  section : ScoringSection,
  on : (ScoringAction) -> @cmd.Cmd,
) -> DockPanel {
  {
    id: scoring_panel_id,
    icon: Gauge,
    label: "Scoring",
    title: "Scorecard of the document",
    count: scoring_tab_badge(section),
    content: [
      @html.div(class="mc-companion-body", [scoring_section(section, on)]),
    ],
  }
}
