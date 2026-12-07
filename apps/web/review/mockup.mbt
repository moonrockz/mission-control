///|
/// Segmented switch between Structured, Preview, and Source reading modes.
pub fn read_mode_switch(
  current : ReadMode,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let item = (mode : ReadMode, label : String) => {
    let active = current == mode
    @html.button(
      class=if active { "mc-seg-btn active" } else { "mc-seg-btn" },
      attrs=@html.Attrs::build().aria_pressed(active.to_string()),
      on_click=emit(ReadModeChosen(mode)),
      label,
    )
  }
  @html.div(
    class="mc-seg",
    attrs=@html.Attrs::build().role("group").aria_label("Reading mode"),
    [
      item(Structured, "Structured"),
      item(Preview, "Preview"),
      item(Source, "Source"),
    ],
  )
}

///|
/// Renders shared prose spans with inline clickable dictionary terms.
fn render_prose_spans_with(
  spans : ReadOnlyArray[ProseSpan],
  on_term : (ConceptId) -> @cmd.Cmd,
) -> Array[@html.Html] {
  spans
  .iter()
  .map(span => {
    match span {
      Plain(text) => @html.text(text)
      Keyword(kw) => @html.span(class="mc-ears-kw", kw)
      Term(concept, label, deprecated~) =>
        @html.button(
          class=if deprecated {
            "mc-dict-term deprecated"
          } else {
            "mc-dict-term"
          },
          on_click=on_term(concept),
          label,
        )
    }
  })
  .to_array()
}

///|
/// Renders shared prose spans in Review, selecting terms in Concept Peek.
fn render_prose_spans(
  spans : ReadOnlyArray[ProseSpan],
  emit : @cmd.Emit[Msg],
) -> Array[@html.Html] {
  render_prose_spans_with(spans, concept => emit(ConceptSelected(concept)))
}

///|
/// Review perspective: reading packet outline, 68ch document reader, and
/// Reading Companion.
pub fn mockup_view(
  model : Model,
  ws : MockupWorkspace,
  active_doc_id : ReviewDocId,
  read_mode : ReadMode,
  emit : @cmd.Emit[Msg],
) -> PerspectiveView {
  guard ws.selected() is Some(active_item) else {
    PerspectiveView::of_canvas(@html.nothing)
  }
  let docs = ws.docs()
  let doc = match ws.doc(active_doc_id) {
    Some(found) => found
    None =>
      match docs.get(0) {
        Some(first) => first
        None => return PerspectiveView::of_canvas(@html.nothing)
      }
  }
  let fixed = active_item.warnings.is_zero()
  let read_count = docs.iter().filter(d => d.read).count()
  let concept = ws
    .concept(ws.active_concept())
    .unwrap_or(default_concept_card())
  let content = doc_content(doc.id, active_item)
  let eval = ws.evaluate_gates(active_item)
  let can_approve = eval.target is Some(_) && eval.all_passed()
  let can_send_back = ws.stage_spec(active_item.stage).back is Some(_)
  let outline_rows = docs
    .iter()
    .map(d => {
      let sc = d.score
      let gr = sc.grade()
      let active = d.id == doc.id
      let (role_mod, role_chip) = match d.id {
        Proposal => ("role-proposal", "Intent")
        Design => ("role-design", "Arch")
        Spec => ("role-spec", "Spec")
        Tasks => ("role-tasks", "Checklist")
        Adr => ("role-design", "ADR")
        Kb => ("role-custom", "KB")
      }
      let item_cls = if active {
        "mc-out-item mc-packet-item active \{role_mod}"
      } else {
        "mc-out-item mc-packet-item \{role_mod}"
      }
      let num_cls = if d.read {
        "mc-out-num read"
      } else {
        "mc-out-num \{role_mod}"
      }
      @html.button(
        type_="button",
        class=item_cls,
        attrs=if active {
          @html.Attrs::build().aria_current("true")
        } else {
          @html.Attrs::build()
        },
        on_click=emit(ReviewDocChosen(d.id)),
        [
          @html.span(
            class=num_cls,
            if d.read {
              "✓"
            } else {
              "\{d.step.value()}"
            },
          ),
          @html.span(class="mc-out-body", [
            @html.span(class="mc-out-top", [
              @html.span(class="mc-cut mc-out-title", d.title),
              @html.span(class="mc-doc-role-chip \{role_mod}", role_chip),
            ]),
            @html.span(
              class="mc-cut mc-out-meta-mono",
              "\{d.kind.label()} · \{gr.label()} (\{sc.value()})",
            ),
          ]),
        ],
      )
    })
    .to_array()

  let doc_body = match read_mode {
    Source =>
      source_view(
        content.source_lines.iter().join("\n"),
        lang=Markdown,
        label="Line-numbered document source",
        copy_id="mc-copy-review-source",
        word_wrap=model.word_wrap,
        on_toggle_wrap=emit(WordWrapToggled),
        model,
        emit,
        fill=true,
      )
    Preview =>
      @html.div(style=["display:flex;flex-direction:column;gap:1rem"], [
        @html.p(
          style=[
            "margin:0;font-size:0.875rem;font-style:italic;color:var(--rui-muted-foreground)",
          ],
          content.summary,
        ),
        @html.fragment(
          content.preview_paragraphs
          .iter()
          .map(spans => {
            @html.p(
              style=[
                "margin:0;font-size:0.9375rem;line-height:1.8;color:var(--rui-foreground)",
              ],
              render_prose_spans(spans, emit),
            )
          })
          .to_array(),
        ),
      ])
    Structured =>
      match doc.id {
        Spec =>
          @html.div(style=["display:flex;flex-direction:column;gap:0.875rem"], [
            @html.p(
              style=[
                "margin:0;font-size:0.875rem;line-height:1.7;color:var(--rui-foreground)",
              ],
              "This document belongs to \{active_item.title} (\{active_item.intent}). Select any underlined Data Dictionary term to inspect its RDF definition in the Reading Companion.",
            ),
            @html.fragment(
              content.clauses
              .iter()
              .map(clause => {
                let block_class = match (clause.finding, clause.change) {
                  (DeprecatedTermOpen, _) => "mc-delta-block warn"
                  (_, Added) => "mc-delta-block added"
                  (_, Modified(..)) => "mc-delta-block"
                }
                let heading_color = match (clause.finding, clause.change) {
                  (DeprecatedTermOpen, _) => "var(--mc-wait-fg)"
                  (_, Added) => "var(--mc-good-fg)"
                  (_, Modified(..)) => "var(--mc-cobalt)"
                }
                let body_node = match clause.change {
                  Modified(previous~) =>
                    @html.fragment([
                      @html.div(class="mc-diff-old", previous),
                      @html.div(
                        class="mc-diff-new",
                        render_prose_spans(clause.spans, emit),
                      ),
                    ])
                  Added =>
                    @html.p(
                      style=["margin:0;font-size:0.875rem;line-height:1.65"],
                      render_prose_spans(clause.spans, emit),
                    )
                }
                @html.div(class=block_class, [
                  @html.div(
                    style=[
                      "display:flex;justify-content:space-between;font-family:var(--mc-mono);font-size:0.6875rem",
                    ],
                    [
                      @html.strong(
                        style=["color:\{heading_color}"],
                        "\{clause.change.label()} · \{clause.id}",
                      ),
                      @html.span(
                        style=["color:var(--rui-muted-foreground)"],
                        clause.ears_kind.label(),
                      ),
                    ],
                  ),
                  body_node,
                  match clause.finding {
                    DeprecatedTermResolved =>
                      @html.div(
                        style=[
                          "font-size:0.75rem;font-weight:600;color:var(--mc-good-fg)",
                        ],
                        "✓ Normalized & Rego passing — live state updated across Plan and Build.",
                      )
                    DeprecatedTermOpen =>
                      @html.div(
                        style=["font-size:0.75rem;color:var(--mc-wait-fg)"],
                        "! \{active_item.warnings.count()} findings blocking Verify Gate — normalize CC# in the Reading Companion.",
                      )
                    NoFinding => @html.nothing
                  },
                ])
              })
              .to_array(),
            ),
          ])
        Proposal | Design | Adr | Kb | Tasks =>
          @html.div(style=["display:flex;flex-direction:column;gap:0.875rem"], [
            @html.div(
              class="mc-surface-card",
              style=[
                "padding:0.75rem 1rem;display:flex;justify-content:space-between;align-items:center;gap:0.5rem;flex-wrap:wrap;font-size:0.75rem",
              ],
              [
                @html.strong("\{doc.kind.label()} · \{active_item.title}"),
                @html.span(
                  class=grade_class(doc.score.grade()),
                  "Grade \{doc.score.grade().label()} · \{doc.score.value()}",
                ),
              ],
            ),
            @html.p(
              style=[
                "margin:0;font-size:0.875rem;line-height:1.7;color:var(--rui-muted-foreground)",
              ],
              content.summary,
            ),
            @html.fragment(
              content.preview_paragraphs
              .iter()
              .mapi((idx, spans) => {
                @html.div(class="mc-delta-block added", [
                  @html.span(
                    style=[
                      "font-family:var(--mc-mono);font-size:0.6875rem;color:var(--mc-cobalt)",
                    ],
                    "SECTION \{idx + 1}",
                  ),
                  @html.p(
                    style=[
                      "margin:0;font-size:0.875rem;line-height:1.65;color:var(--rui-foreground)",
                    ],
                    render_prose_spans(spans, emit),
                  ),
                ])
              })
              .to_array(),
            ),
          ])
      }
  }

  let companion_body = match ws.review_tab() {
    ConceptPeek =>
      @html.div(style=["display:flex;flex-direction:column;gap:0.625rem"], [
        @html.span(class="mc-kicker", "RDF Data Dictionary Peek"),
        @html.div(
          class="mc-surface-card",
          style=[
            "padding:0.75rem;display:flex;flex-direction:column;gap:0.375rem",
          ],
          [
            @html.div(
              style=[
                "display:flex;justify-content:space-between;align-items:center;gap:0.5rem",
              ],
              [
                @html.strong(
                  style=["font-size:0.8125rem"],
                  concept.label.as_str(),
                ),
                @html.span(
                  class=if concept.is_deprecated() {
                    "mc-pill-warn"
                  } else {
                    "mc-pill-good"
                  },
                  if concept.is_deprecated() {
                    "Deprecated"
                  } else {
                    "Active"
                  },
                ),
              ],
            ),
            @html.span(
              style=[
                "font-family:var(--mc-mono);font-size:0.625rem;color:var(--mc-cobalt);overflow-wrap:anywhere",
              ],
              "<\{concept.iri.as_str()}>",
            ),
            @html.p(
              style=[
                "margin:0;font-size:0.75rem;line-height:1.5;color:var(--rui-foreground)",
              ],
              concept.definition.as_str(),
            ),
            @html.div(
              style=["font-size:0.6875rem;color:var(--rui-muted-foreground)"],
              "Graph: \{concept.graph_display()}",
            ),
            @html.div(
              style=["font-size:0.6875rem;color:var(--rui-muted-foreground)"],
              "SHACL: \{concept.shacl}",
            ),
            if concept.is_deprecated() && !fixed {
              @rui.button(
                size=Sm,
                on_click=emit(NormalizeDeprecatedTerm),
                "Normalize CC# -> Credit Card Number",
              )
            } else {
              @html.nothing
            },
            @rui.button(
              variant=Outline,
              size=Sm,
              on_click=emit(OpenConceptInDictionary(concept.id)),
              "Open in Dictionary",
            ),
          ],
        ),
      ])
    ScoreReview =>
      @html.div(style=["display:flex;flex-direction:column;gap:0.625rem"], [
        @html.span(class="mc-kicker", "Packet Scorecard & Gates"),
        @html.div(
          style=[
            "display:flex;justify-content:space-between;align-items:center",
          ],
          [
            @html.strong("Scorecard"),
            @html.span(
              class=grade_class(active_item.grade()),
              "Grade \{active_item.grade().label()} · \{active_item.score.value()}/100",
            ),
          ],
        ),
        @html.div(
          style=["display:flex;flex-direction:column;gap:0.375rem"],
          eval.checks
          .iter()
          .map(check => {
            @html.div(
              class=if check.passed {
                "mc-gate-row pass"
              } else {
                "mc-gate-row fail"
              },
              [
                @html.strong(
                  style=[
                    "color:\{if check.passed { "var(--mc-good-fg)" } else { "var(--mc-wait-fg)" }}",
                  ],
                  if check.passed {
                    "✓"
                  } else {
                    "!"
                  },
                ),
                @html.span(check.label),
              ],
            )
          })
          .to_array(),
        ),
      ])
  }

  let decision_text = match ws.review_decision().banner() {
    Some(text) => text
    None =>
      if can_approve {
        "Ready to Approve"
      } else if eval.target is None {
        "Terminal Stage"
      } else {
        "Blocked"
      }
  }

  // Navigation dock panel for the mockup reading packet.
  let navigation : DockPanel = {
    id: "packet",
    icon: FileText,
    label: "Packet",
    title: "Reading packet",
    count: "\{read_count}/\{docs.length()}",
    content: [
      side_panel_header(
        title="Reading packet",
        count="\{read_count}/\{docs.length()} read",
        extras=[@html.strong(style=["font-size:0.8125rem"], active_item.title)],
      ),
      @html.div(
        style=[
          "flex:1;overflow:auto;padding:0.5rem;display:flex;flex-direction:column;gap:0.25rem",
        ],
        outline_rows,
      ),
    ],
  }
  let canvas = @html.div(
    class=if read_mode is Source {
      "mc-review-canvas code-mode"
    } else {
      "mc-review-canvas"
    },
    @html.article(
      style=if read_mode is Source {
        [
          "width:100%;flex:1;min-height:100%;display:flex;flex-direction:column;gap:0.875rem",
        ]
      } else {
        [
          "max-width:42rem;margin:0 auto;display:flex;flex-direction:column;gap:1rem",
        ]
      },
      [
        @html.div(
          style=[
            "display:flex;justify-content:space-between;align-items:center;gap:0.5rem;flex-wrap:wrap;padding-bottom:0.75rem;border-bottom:1px solid var(--rui-border)",
          ],
          [
            @html.div(
              style=["display:flex;flex-direction:column;gap:0.25rem"],
              [
                @html.span(
                  style=[
                    "font-family:var(--mc-mono);font-size:0.6875rem;color:var(--rui-muted-foreground)",
                  ],
                  "Step \{doc.step.value()} of \{docs.length()} · \{doc.file}",
                ),
                @html.h2(
                  style=["margin:0;font-size:1.25rem;font-weight:700"],
                  doc.title,
                ),
              ],
            ),
            @rui.button(
              variant=Outline,
              size=Sm,
              attrs=@html.Attrs::build().aria_pressed(doc.read.to_string()),
              on_click=emit(ToggleDocRead(doc.id)),
              if doc.read {
                "✓ Marked as Read"
              } else {
                "Mark as Read"
              },
            ),
          ],
        ),
        if ws.review_tab() == ConceptPeek {
          @html.div(
            class="mc-surface-card mc-mobile-peek",
            style=["padding:0.75rem"],
            [
              @html.div(
                style=[
                  "display:flex;justify-content:space-between;align-items:center;gap:0.5rem",
                ],
                [
                  @html.span(
                    class="mc-kicker",
                    "Concept Peek · \{concept.label.as_str()}",
                  ),
                  @html.span(
                    class=if concept.is_deprecated() {
                      "mc-pill-warn"
                    } else {
                      "mc-pill-good"
                    },
                    if concept.is_deprecated() {
                      "Deprecated"
                    } else {
                      "Active"
                    },
                  ),
                ],
              ),
              @html.p(
                style=[
                  "margin:0;font-size:0.75rem;line-height:1.5;color:var(--rui-foreground)",
                ],
                concept.definition.as_str(),
              ),
              @html.span(
                style=[
                  "font-family:var(--mc-mono);font-size:0.6875rem;color:var(--rui-muted-foreground)",
                ],
                "\{concept.graph_display()} · \{concept.shacl}",
              ),
              @rui.button(
                variant=Outline,
                size=Sm,
                on_click=emit(OpenConceptInDictionary(concept.id)),
                "Open in Dictionary",
              ),
            ],
          )
        } else {
          @html.nothing
        },
        doc_body,
      ],
    ),
  )
  let inspector : DockPanel = {
    id: "review",
    icon: Shield,
    label: "Review",
    title: "Reading companion",
    count: "",
    content: [
      @html.div(
        style=[
          "display:flex;align-items:center;border-bottom:1px solid var(--rui-border);padding:0.375rem 0.5rem 0;gap:0.25rem",
        ],
        [
          @html.div(
            style=["display:flex;flex:1;gap:0.25rem;min-width:0"],
            attrs=@html.Attrs::build()
              .role("tablist")
              .aria_label("Reading companion"),
            [
              @html.button(
                class=if ws.review_tab() == ConceptPeek {
                  "mc-tab-btn active"
                } else {
                  "mc-tab-btn"
                },
                attrs=@html.Attrs::build()
                  .role("tab")
                  .aria_selected((ws.review_tab() == ConceptPeek).to_string()),
                on_click=emit(ReviewTabChosen(ConceptPeek)),
                "Concept Peek",
              ),
              @html.button(
                class=if ws.review_tab() == ScoreReview {
                  "mc-tab-btn active"
                } else {
                  "mc-tab-btn"
                },
                attrs=@html.Attrs::build()
                  .role("tab")
                  .aria_selected((ws.review_tab() == ScoreReview).to_string()),
                on_click=emit(ReviewTabChosen(ScoreReview)),
                "Score & Review",
              ),
            ],
          ),
        ],
      ),
      @html.div(style=["flex:1;overflow:auto;padding:0.75rem"], companion_body),
      @html.div(
        style=[
          "padding:0.75rem;border-top:1px solid var(--rui-border);display:flex;flex-direction:column;gap:0.5rem",
        ],
        [
          @html.div(
            style=[
              "display:flex;justify-content:space-between;font-size:0.6875rem",
            ],
            [
              @html.span(
                style=["color:var(--rui-muted-foreground)"],
                "Verify Gate (\{active_item.score.value()}/\{ws.min_scorecard().value()})",
              ),
              @html.strong(
                style=[
                  "color:\{if can_approve { "var(--mc-good-fg)" } else { "var(--mc-wait-fg)" }}",
                ],
                decision_text,
              ),
            ],
          ),
          @html.div(style=["display:flex;gap:0.375rem"], [
            @rui.button(
              size=Sm,
              attrs=enabled_attrs(can_approve),
              style=["flex:1"],
              on_click=emit(ReviewApproved),
              "Approve ->",
            ),
            @rui.button(
              variant=Outline,
              size=Sm,
              attrs=enabled_attrs(can_send_back),
              style=["flex:1"],
              on_click=emit(ReviewRequestedChanges),
              "Request Changes",
            ),
          ]),
        ],
      ),
    ],
  }
  { navigation: Some(navigation), canvas, inspector: Some(inspector), }
}
