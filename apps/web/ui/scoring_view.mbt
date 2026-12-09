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
/// Closed set of SDLC and scorecard wire commands whose decode failures produce
/// a reload notice (WIRE-1).
#derive(Eq, Debug)
pub(all) enum SdlcWireCommand {
  EvaluateWorkspaceSdlc
  SaveWorkspaceWorkflow
  ReadScorecard
}

///|
pub extend SdlcWireCommand with Eq::{equal, not_equal}

///|
pub extend SdlcWireCommand with @debug.Debug::{to_repr}

///|
/// The RPC wire command name of `self`.
pub fn SdlcWireCommand::wire_name(self : SdlcWireCommand) -> String {
  match self {
    EvaluateWorkspaceSdlc => "evaluate_workspace_sdlc"
    SaveWorkspaceWorkflow => "save_workspace_workflow"
    ReadScorecard => "read_scorecard"
  }
}

///|
/// Formats the decode-failure notice for `evaluate_workspace_sdlc`,
/// `save_workspace_workflow`, or `read_scorecard`. Names the command, advises
/// reloading the page, and never claims that a save failed (WIRE-1).
pub fn sdlc_decode_notice(command : SdlcWireCommand) -> String {
  "Could not read the reply of \{command.wire_name()}. Load the page again."
}

///|
/// Failure raised when a raw line number is not a 1-based positive source line.
#derive(Eq, Debug)
pub suberror SourceLineError {
  NonPositiveLine(Int32)
}

///|
pub extend SourceLineError with Eq::{equal, not_equal}

///|
pub extend SourceLineError with @debug.Debug::{to_repr}

///|
/// A validated 1-based line number (`>= 1`) in a source document.
#derive(Eq, Debug)
pub struct SourceLine {
  priv one_based : Int32
}

///|
pub extend SourceLine with Eq::{equal, not_equal}

///|
pub extend SourceLine with @debug.Debug::{to_repr}

///|
/// Parses a 1-based source line number. Raises `NonPositiveLine` when `line < 1`.
pub fn SourceLine::SourceLine(line : Int32) -> SourceLine raise SourceLineError {
  guard line >= 1 else { raise NonPositiveLine(line) }
  { one_based: line, }
}

///|
/// The 1-based line number of `self`.
pub fn SourceLine::one_based(self : SourceLine) -> Int32 {
  self.one_based
}

///|
/// The 0-based line index of `self` for `source_view` (`one_based - 1`).
pub fn SourceLine::zero_based(self : SourceLine) -> Int32 {
  self.one_based - 1
}

///|
/// Formats the 1-based line number as decimal text.
pub fn SourceLine::to_string(self : SourceLine) -> String {
  self.one_based.to_string()
}

///|
/// User actions emitted from the `Scoring` inspector tab.
#derive(Eq, Debug)
pub(all) enum ScoringAction {
  /// Activate a finding or scored part on validated 1-based file line `line` to
  /// jump to Source mode while keeping `Scoring` selected (UI-3).
  LineChosen(SourceLine)
  /// Open the enclosing live intent item scorecard from the container line.
  ContainerChosen(String)
  /// Return from the container scorecard to the open document scorecard.
  BackToDocumentChosen
  /// Enlist an AI agent to resolve one exact server-resolvable `FindingRef`.
  FindingEnlistChosen(
    document_fingerprint~ : String,
    rule_id~ : String,
    part_id_or_ordinal~ : String,
    occurrence_index~ : Int32,
    label~ : String,
    trigger_id~ : String,
  )
}

///|
pub extend ScoringAction with Eq::{equal, not_equal}

///|
pub extend ScoringAction with @debug.Debug::{to_repr}

///|
/// Whether the ready `Scoring` panel displays the open document's own scorecard
/// or its enclosing container's scorecard. Separating the two targets makes
/// container-mode fingerprint staleness or line linking unrepresentable.
#derive(Eq, Debug)
pub(all) enum ScoringPanelTarget {
  /// Open document scorecard, carrying the reader's loaded text fingerprint,
  /// line count, and whether the scorecard stayed stale after one reload.
  DocumentTarget(
    text_fingerprint~ : String?,
    text_line_count~ : Int32?,
    fingerprint_stale~ : Bool,
  )
  /// Enclosing live intent item scorecard.
  ContainerTarget
}

///|
pub extend ScoringPanelTarget with Eq::{equal, not_equal}

///|
pub extend ScoringPanelTarget with @debug.Debug::{to_repr}

///|
/// Ready-state view data for the `Scoring` inspector panel.
#derive(Eq, Debug)
pub(all) struct ScoringPanelData {
  /// The currently displayed scorecard reply (document or container).
  reply : @app.ScorecardReply
  /// Grade of the open document (for the tab badge, even while inspecting its
  /// container). `None` when the open document is unscored.
  document_grade : String?
  /// Whether this panel shows the open document or its enclosing container.
  target : ScoringPanelTarget
}

///|
pub extend ScoringPanelData with Eq::{equal, not_equal}

///|
pub extend ScoringPanelData with @debug.Debug::{to_repr}

///|
/// Target context for non-ready `Scoring` states so container drill-down retains
/// the open document's tab badge and `← Back to document` control while loading,
/// refused, or failing decode.
#derive(Eq, Debug)
pub(all) enum ScoringSectionTarget {
  /// Loading or reporting an error for the open document's scorecard.
  ViewingDocument
  /// Loading or reporting an error for the enclosing container's scorecard,
  /// carrying the open document's grade for the tab badge.
  ViewingContainer(document_grade~ : String?)
}

///|
pub extend ScoringSectionTarget with Eq::{equal, not_equal}

///|
pub extend ScoringSectionTarget with @debug.Debug::{to_repr}

///|
/// States of the `Scoring` inspector tab, paralleling `CommentsSection`.
#derive(Eq, Debug)
pub(all) enum ScoringSection {
  /// Open document is from a mount outside the workspace tree.
  ScoringUnavailableMount
  /// Waiting for `read_scorecard`.
  ScoringLoading(target~ : ScoringSectionTarget)
  /// Server refused `read_scorecard`.
  ScoringRefused(String, target~ : ScoringSectionTarget)
  /// UI could not decode the `read_scorecard` reply.
  ScoringDecodeFailed(String, target~ : ScoringSectionTarget)
  /// Scorecard loaded and ready to display.
  ScoringReady(ScoringPanelData)
}

///|
pub extend ScoringSection with Eq::{equal, not_equal}

///|
pub extend ScoringSection with @debug.Debug::{to_repr}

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
/// Returns the validated 1-based `SourceLine` when a finding or scored part on
/// `line_opt` may render as an interactive Source-jump control (UI-3):
/// - Target is a document scorecard (not a container)
/// - Not in fingerprint-stale state
/// - Scorecard has a document fingerprint equal to the reader text fingerprint
/// - `line` is within `1..=text_line_count`.
pub fn linkable_scoring_line(
  panel : ScoringPanelData,
  line_opt : Int32?,
) -> SourceLine? {
  guard panel.target
    is DocumentTarget(
      text_fingerprint=Some(txt_fp),
      text_line_count=Some(total),
      fingerprint_stale=false,
    ) else {
    return None
  }
  guard panel.reply.fingerprint is Some(sc_fp) && sc_fp == txt_fp else {
    return None
  }
  guard line_opt is Some(raw) && raw <= total else { return None }
  Some(SourceLine(raw)) catch {
    _ => None
  }
}

///|
/// Returns the fresh matching document fingerprint when a finding on this
/// document scorecard can be bound to a server-resolvable `FindingRef`.
pub fn enlistable_finding_fingerprint(panel : ScoringPanelData) -> String? {
  guard panel.target
    is DocumentTarget(text_fingerprint~, fingerprint_stale=false, ..) else {
    return None
  }
  guard panel.reply.fingerprint is Some(sc_fp) && !sc_fp.trim().is_empty() else {
    return None
  }
  match text_fingerprint {
    Some(txt_fp) if txt_fp != sc_fp => None
    _ => Some(sc_fp)
  }
}

///|
fn render_finding_row(
  panel : ScoringPanelData,
  finding : @app.WireScoreFinding,
  part_id_or_ordinal : String,
  occurrence_index : Int32,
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
  let main_node = match linkable_scoring_line(panel, finding.line) {
    Some(target_line) =>
      @html.button(
        class="mc-scoring-link",
        style=[
          "display:flex;flex-wrap:wrap;align-items:baseline;gap:0.375rem;flex:1;text-align:left;background:transparent;border:none;padding:0.25rem 0.375rem;border-radius:0.375rem;cursor:pointer;color:inherit",
        ],
        attrs=@html.Attrs::build()
          .data_set("scoring-line", target_line.to_string())
          .title("Jump to line \{target_line.to_string()} in Source"),
        on_click=on(LineChosen(target_line)),
        body,
      )
    None =>
      @html.div(
        class="mc-scoring-finding-text",
        style=[
          "display:flex;flex-wrap:wrap;align-items:baseline;gap:0.375rem;flex:1;padding:0.25rem 0.375rem",
        ],
        body,
      )
  }
  let enlist_btn : @html.Html = match enlistable_finding_fingerprint(panel) {
    Some(fp) => {
      let trigger_id = "mc-enlist-finding-\{part_id_or_ordinal}-\{finding.rule}-\{occurrence_index}"
      @html.button(
        id=trigger_id,
        type_="button",
        class="mc-scoring-enlist-btn",
        title="Enlist agent to resolve \{finding.rule}",
        attrs=@html.Attrs::build()
          .data_set(
            "enlist-finding",
            "\{finding.rule}::\{part_id_or_ordinal}::\{occurrence_index}",
          )
          .data_set("finding-fingerprint", fp),
        on_click=on(
          FindingEnlistChosen(
            document_fingerprint=fp,
            rule_id=finding.rule,
            part_id_or_ordinal~,
            occurrence_index~,
            label="\{finding.rule}: \{finding.message}",
            trigger_id~,
          ),
        ),
        [@assets.decorative_icon(Terminal, size=Xs), @html.span("Enlist")],
      )
    }
    None => @html.nothing
  }
  @html.div(class="mc-scoring-finding-row", [main_node, enlist_btn])
}

///|
fn render_finding_rows(
  panel : ScoringPanelData,
  findings : ReadOnlyArray[@app.WireScoreFinding],
  part_id_or_ordinal : String,
  on : (ScoringAction) -> @cmd.Cmd,
) -> Array[@html.Html] {
  let counts : Map[String, Int32] = Map([])
  let out : Array[@html.Html] = []
  for f in findings {
    let occ = counts.get(f.rule).unwrap_or(0)
    counts[f.rule] = occ + 1
    out.push(render_finding_row(panel, f, part_id_or_ordinal, occ, on))
  }
  out
}

///|
fn render_entry_block(
  panel : ScoringPanelData,
  entry_index : Int32,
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
  let header_row : @html.Html = match linkable_scoring_line(panel, entry.line) {
    Some(target_line) =>
      @html.button(
        class="mc-scoring-link",
        style=[
          "display:flex;align-items:baseline;gap:0.5rem;width:100%;text-align:left;background:transparent;border:none;padding:0.25rem 0.375rem;border-radius:0.375rem;cursor:pointer;color:inherit;font-size:0.8125rem",
        ],
        attrs=@html.Attrs::build()
          .data_set("scoring-entry-line", target_line.to_string())
          .title("Jump to line \{target_line.to_string()} in Source"),
        on_click=on(LineChosen(target_line)),
        header_children,
      )
    None =>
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
    let part_key = "entry:\{entry_index}"
    children.push(
      @html.div(
        style=[
          "margin-left:1rem;padding-left:0.5rem;border-left:2px solid var(--rui-border);display:flex;flex-direction:column;gap:0.25rem",
        ],
        render_finding_rows(panel, entry.findings, part_key, on),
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
fn back_to_document_button(on : (ScoringAction) -> @cmd.Cmd) -> @html.Html {
  @html.button(
    class="mc-btn-ghost",
    style=[
      "align-self:flex-start;font-size:0.75rem;padding:0.25rem 0.5rem;margin-bottom:0.25rem",
    ],
    on_click=on(BackToDocumentChosen),
    "← Back to document",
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
    ScoringLoading(target~) => {
      let nodes : Array[@html.Html] = []
      if target is ViewingContainer(..) {
        nodes.push(back_to_document_button(on))
      }
      nodes.push(@html.p(class="mc-comment-empty", "Loading scorecard…"))
      nodes
    }
    ScoringRefused(message, target~) => {
      let nodes : Array[@html.Html] = []
      if target is ViewingContainer(..) {
        nodes.push(back_to_document_button(on))
      }
      nodes.push(
        @html.p(
          class="mc-comment-error",
          attrs=@html.Attrs::build().role("alert"),
          message,
        ),
      )
      nodes
    }
    ScoringDecodeFailed(message, target~) => {
      let nodes : Array[@html.Html] = []
      if target is ViewingContainer(..) {
        nodes.push(back_to_document_button(on))
      }
      nodes.push(
        @html.p(
          class="mc-comment-error",
          attrs=@html.Attrs::build().role("alert"),
          message,
        ),
      )
      nodes
    }
    ScoringReady(panel) => {
      let reply = panel.reply
      let is_container = panel.target is ContainerTarget
      let fingerprint_stale = match panel.target {
        DocumentTarget(fingerprint_stale~, ..) => fingerprint_stale
        ContainerTarget => false
      }
      let nodes : Array[@html.Html] = []

      if is_container {
        nodes.push(back_to_document_button(on))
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
              if is_container {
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
            if is_container {
              "No member of this item has a score."
            } else {
              "No scoring rule selects this document."
            },
          ),
        )
      }

      if fingerprint_stale {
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
        let problem_noun = if count == 1 {
          "rule problem"
        } else {
          "rule problems"
        }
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
                "\{count} \{problem_noun}. The score is not complete.",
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
        let kind_word = match (is_container, reply.scored_count == 1) {
          (true, true) => "member"
          (true, false) => "members"
          (false, true) => "part"
          (false, false) => "parts"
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
        let entry_nodes : Array[@html.Html] = []
        for idx = 0; idx < reply.entries.length(); idx = idx + 1 {
          entry_nodes.push(
            render_entry_block(panel, idx, reply.entries[idx], on),
          )
        }
        nodes.push(
          @html.div(style=["display:flex;flex-direction:column"], entry_nodes),
        )
      }

      // Findings on the document / target itself.
      if reply.findings.is_empty() {
        if !is_container {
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
                if is_container {
                  "Findings on the item"
                } else {
                  "Findings on the document"
                },
              ),
              ..render_finding_rows(panel, reply.findings, "document", on),
            ],
          ),
        )
      }

      // Container summary line (when document belongs to a live intent item).
      if !is_container && reply.container is Some(c) {
        let low_part = match c.lowest_member_score {
          Some(l) => ", lowest \{l.to_string()}"
          None => ""
        }
        let member_noun = if c.member_count == 1 { "member" } else { "members" }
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
                "\{format_outcome_exact(c.outcome)} · \{c.member_count} \{member_noun}\{low_part}",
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
    count: "",
    content: [
      @html.div(class="mc-companion-body", [scoring_section(section, on)]),
    ],
  }
}
