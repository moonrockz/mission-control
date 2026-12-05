// Live OpenSpec canonical intent views for Plan, Build, and Review perspectives.

///|
fn live_stage_of(stage : String) -> StageId {
  match stage {
    "explore" => Explore
    "propose" => Propose
    "implement" => Implement
    "verify" => VerifyGate
    "release" | "archived" => Archived
    _ => Implement
  }
}

///|
fn live_status_label(status : @app.WireIntentStatus) -> (String, String) {
  match status {
    Active => ("Active", "var(--mc-cobalt)")
    ReadyToVerify => ("Ready to Verify", "var(--mc-good-fg)")
    Archived => ("Archived", "var(--rui-muted-foreground)")
    Blocked(reason) => ("Blocked: \{reason}", "var(--mc-wait-fg)")
  }
}

///|
fn live_grade_class(grade : String) -> String {
  match grade {
    "A" | "B" => "mc-grade mc-grade-good"
    "C" => "mc-grade mc-grade-warn"
    _ => "mc-grade mc-grade-bad"
  }
}

///|
fn live_eval_for(
  sdlc : @app.WorkspaceSdlc?,
  item_id : String,
) -> @app.WireItemEvaluation? {
  sdlc.bind(s => s.evaluations.iter().find_first(e => e.item_id == item_id))
}

///|
fn live_plan_card(
  item : @app.WireIntentItem,
  eval : @app.WireItemEvaluation?,
  selected : Bool,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let (status_text, status_color) = match eval {
    Some(ev) =>
      if ev.gates_passed {
        ("Rego Gates Passed", "var(--mc-good-fg)")
      } else {
        let open = ev.gates.iter().filter(g => !g.passed).count()
        ("\{open} Rego gate(s) open", "var(--mc-wait-fg)")
      }
    None => live_status_label(item.status)
  }
  let score_badge = match eval {
    Some(ev) =>
      @html.span(class=live_grade_class(ev.grade), "\{ev.grade} · \{ev.score}")
    None => @html.span(class="mc-pill-good", "Live")
  }
  let segments = item.packet.documents
    .iter()
    .map(doc => {
      @html.span(
        class="mc-seg-ok",
        title="\{doc.role.label()}: \{doc.path}",
        @html.nothing,
      )
    })
    .to_array()
  @html.button(
    class=if selected { "mc-zen-card selected" } else { "mc-zen-card" },
    attrs=@html.Attrs::build().aria_pressed(selected.to_string()),
    on_click=emit(LiveIntentSelected(item.id)),
    [
      @html.div(
        style=[
          "display:flex;justify-content:space-between;align-items:center;gap:0.375rem;width:100%",
        ],
        [
          @html.span(
            style=[
              "font-size:0.625rem;font-weight:700;letter-spacing:0.05em;color:var(--mc-cobalt)",
            ],
            "• CHANGE",
          ),
          score_badge,
        ],
      ),
      @html.div(
        style=[
          "font-size:0.8125rem;font-weight:650;line-height:1.3;text-align:left",
        ],
        item.title,
      ),
      @html.div(
        style=[
          "font-size:0.6875rem;font-family:var(--mc-mono);color:var(--rui-muted-foreground);text-align:left",
        ],
        item.slug,
      ),
      if !segments.is_empty() {
        @html.div(class="mc-seg-bar", segments)
      } else {
        @html.nothing
      },
      @html.div(
        style=[
          "display:flex;justify-content:space-between;font-size:0.6875rem;color:var(--rui-muted-foreground);width:100%",
        ],
        [
          @html.span("\{item.packet.documents.length()} artifacts"),
          if item.task_progress.total > 0 {
            @html.span(
              "\{item.task_progress.completed}/\{item.task_progress.total} tasks",
            )
          } else {
            @html.nothing
          },
        ],
      ),
      @html.div(
        style=[
          "display:flex;justify-content:space-between;align-items:center;padding-top:0.375rem;border-top:1px solid var(--rui-border);font-size:0.6875rem;width:100%",
        ],
        [
          @html.span(
            style=["font-weight:600;color:\{status_color}"],
            status_text,
          ),
          @html.span(
            style=["color:var(--rui-muted-foreground);font-size:0.625rem"],
            item.adapter.to_string(),
          ),
        ],
      ),
    ],
  )
}

///|
/// Clean status/empty panel for a live workspace while loading or reporting errors.
fn live_intent_status_view(title : String, detail : String) -> @html.Html {
  @html.div(
    style=[
      "flex:1;min-height:0;overflow:auto;padding:2rem 1.5rem;display:flex;align-items:flex-start;justify-content:center",
    ],
    [
      @html.div(
        class="mc-surface-card",
        style=[
          "max-width:34rem;width:100%;padding:1.25rem 1.5rem;display:flex;flex-direction:column;gap:0.5rem",
        ],
        [
          @html.span(class="mc-kicker", "Live Workspace"),
          @html.h2(style=["margin:0;font-size:1rem;font-weight:650"], title),
          @html.p(
            style=[
              "margin:0;font-size:0.8125rem;line-height:1.5;color:var(--rui-muted-foreground);overflow-wrap:anywhere",
            ],
            detail,
          ),
        ],
      ),
    ],
  )
}

///|
fn live_main_specs_section(
  specs : ReadOnlyArray[@app.WirePacketDocument],
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  if specs.is_empty() {
    return @html.nothing
  }
  let cards : Array[@html.Html] = []
  for idx = 0; idx < specs.length(); idx = idx + 1 {
    let spec = specs[idx]
    let req_count = spec.requirements.length()
    cards.push(
      @html.button(
        class="mc-surface-card",
        style=[
          "padding:0.75rem 0.875rem;display:flex;flex-direction:column;gap:0.35rem;text-align:left;cursor:pointer;border:1px solid var(--rui-border)",
        ],
        on_click=emit(LiveSpecOpened(idx)),
        [
          @html.div(
            style=[
              "display:flex;justify-content:space-between;align-items:center;gap:0.5rem;width:100%",
            ],
            [
              @html.span(
                class="mc-cut",
                style=["font-size:0.8125rem;font-weight:600"],
                spec.title,
              ),
              if req_count > 0 {
                @html.span(class="mc-pill-good", "\{req_count} req")
              } else {
                @html.span(class="mc-pill-brand", "Spec")
              },
            ],
          ),
          @html.span(
            class="mc-cut",
            style=[
              "font-size:0.6875rem;font-family:var(--mc-mono);color:var(--rui-muted-foreground);width:100%",
            ],
            spec.path,
          ),
          if !spec.summary.is_empty() {
            @html.span(
              class="mc-cut",
              style=[
                "font-size:0.75rem;color:var(--rui-muted-foreground);width:100%",
              ],
              spec.summary,
            )
          } else {
            @html.nothing
          },
        ],
      ),
    )
  }
  @html.div(style=["display:flex;flex-direction:column;gap:0.625rem"], [
    @html.div(
      style=[
        "display:flex;justify-content:space-between;align-items:center;gap:0.5rem",
      ],
      [
        @html.span(class="mc-kicker", "Main Specifications (\{specs.length()})"),
        @html.span(
          style=["font-size:0.75rem;color:var(--rui-muted-foreground)"],
          "Select any specification to open it in Review",
        ),
      ],
    ),
    @html.div(
      style=[
        "display:grid;grid-template-columns:repeat(auto-fill,minmax(16rem,1fr));gap:0.625rem",
      ],
      cards,
    ),
  ])
}

///|
/// Live Plan perspective board displaying real OpenSpec changes from the server.
fn live_plan_perspective(
  project : @app.Project,
  ws : MockupWorkspace,
  intent : @app.WorkspaceIntent,
  model : Model,
  view : PlanView,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let selected_item = model.selected_live_intent_item(intent)
  let selected_id = selected_item.map(i => i.id).unwrap_or("")
  let live_sdlc = model.active_live_sdlc()
  let content = match view {
    Board => {
      let cols = workflow_stages_for_live(ws, live_sdlc)
        .iter()
        .map(stage => {
          let cards = intent.items
            .iter()
            .filter(item => live_stage_of(item.stage) == stage.id)
            .collect()
          let out_hint = match stage.outputs.get(0) {
            Some(first) => "Out: \{first}"
            None => ""
          }
          @html.div(
            class="mc-zen-col",
            style=["--col-accent:\{stage_accent(stage.id)}"],
            [
              @html.div(
                style=[
                  "display:flex;justify-content:space-between;align-items:center;gap:0.375rem",
                ],
                [
                  @html.span(style=["font-size:0.8125rem;font-weight:650"], [
                    @html.text(stage.id.label()),
                    @html.span(
                      style=[
                        "margin-inline-start:0.375rem;color:var(--rui-muted-foreground);font-weight:500",
                      ],
                      "\{cards.length()}",
                    ),
                  ]),
                  if stage.id.is_gate() {
                    @html.span(class="mc-pill-warn", "Gate")
                  } else {
                    @html.nothing
                  },
                ],
              ),
              @html.div(
                style=["font-size:0.6875rem;color:var(--rui-muted-foreground)"],
                out_hint,
              ),
              @html.div(
                style=["display:flex;flex-direction:column;gap:0.5rem"],
                cards
                .iter()
                .map(item => {
                  live_plan_card(
                    item,
                    live_eval_for(live_sdlc, item.id),
                    item.id == selected_id,
                    emit,
                  )
                })
                .to_array(),
              ),
            ],
          )
        })
        .to_array()
      let summary_bar = @html.div(
        style=[
          "display:flex;justify-content:space-between;align-items:center;gap:0.5rem;flex-wrap:wrap;font-size:0.75rem;color:var(--rui-muted-foreground)",
        ],
        [
          @html.span(
            "Live OpenSpec adapter · \{intent.items.length()} active change(s) · \{intent.specs.length()} main spec(s)",
          ),
          if !intent.items.is_empty() || !intent.specs.is_empty() {
            @rui.button(
              variant=Outline,
              size=Sm,
              on_click=emit(ActionChosen(SetPerspective(Review))),
              if intent.items.is_empty() {
                "Browse Main Specs in Review ->"
              } else {
                "Open Reading Packet ->"
              },
            )
          } else {
            @html.nothing
          },
        ],
      )
      let empty_notice = if intent.items.is_empty() {
        @html.div(
          class="mc-surface-card",
          style=[
            "padding:1rem 1.25rem;display:flex;flex-direction:column;gap:0.35rem",
          ],
          [
            @html.span(class="mc-kicker", "No Active Changes"),
            @html.p(
              style=[
                "margin:0;font-size:0.8125rem;color:var(--rui-muted-foreground)",
              ],
              "This workspace currently has no unarchived changes under openspec/changes/. Propose a new change to track it on the SDLC board.",
            ),
          ],
        )
      } else {
        @html.nothing
      }
      @html.div(style=["display:flex;flex-direction:column;gap:0.875rem"], [
        summary_bar,
        empty_notice,
        @html.div(class="mc-zen-board", cols),
        live_main_specs_section(intent.specs, emit),
      ])
    }
    StateMachine =>
      workflow_diagram_card(
        project.name,
        ws,
        is_bpmn=false,
        mode=PlanMode,
        live_intent=Some(intent),
        live_sdlc~,
        selected_live_id=selected_item.map(i => i.id),
        emit,
      )
    Bpmn =>
      workflow_diagram_card(
        project.name,
        ws,
        is_bpmn=true,
        mode=PlanMode,
        live_intent=Some(intent),
        live_sdlc~,
        selected_live_id=selected_item.map(i => i.id),
        emit,
      )
  }
  @html.div(
    style=[
      "flex:1;min-height:0;overflow:auto;padding:1rem 1.25rem 1.5rem;display:flex;flex-direction:column;gap:1rem",
    ],
    content,
  )
}

///|
/// Live Build perspective pipeline displaying real OpenSpec changes from the server.
fn live_build_perspective(
  ws : MockupWorkspace,
  intent : @app.WorkspaceIntent,
  model : Model,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let selected_id = model
    .selected_live_intent_item(intent)
    .map(i => i.id)
    .unwrap_or("")
  let live_sdlc = model.active_live_sdlc()
  let groups = workflow_stages_for_live(ws, live_sdlc)
    .iter()
    .map(stage => {
      let stage_items = intent.items
        .iter()
        .filter(i => live_stage_of(i.stage) == stage.id)
        .collect()
      let outs = stage.outputs.iter().to_array().join(", ")
      @html.div(style=["display:flex;flex-direction:column;gap:0.375rem"], [
        @html.div(
          style=[
            "display:flex;justify-content:space-between;align-items:center;gap:0.5rem;padding:0.125rem 0.25rem;font-size:0.75rem",
          ],
          [
            @html.div(style=["display:flex;align-items:center;gap:0.5rem"], [
              @html.span(
                style=[
                  "width:0.5rem;height:0.5rem;border-radius:50%;background:\{stage_accent(stage.id)};display:inline-block",
                ],
                @html.nothing,
              ),
              @html.strong(stage.id.label()),
              @html.span(
                style=["color:var(--rui-muted-foreground)"],
                "\{stage_items.length()}",
              ),
            ]),
            @html.span(
              style=["font-size:0.6875rem;color:var(--rui-muted-foreground)"],
              "out: \{outs}",
            ),
          ],
        ),
        @html.div(
          style=["display:flex;flex-direction:column;gap:0.375rem"],
          stage_items
          .iter()
          .map(item => {
            let (status_text, status_color) = live_status_label(item.status)
            let selected = item.id == selected_id
            @html.button(
              class=if selected {
                "mc-pipe-row selected"
              } else {
                "mc-pipe-row"
              },
              on_click=emit(LiveIntentSelected(item.id)),
              [
                @html.span(
                  style=[
                    "width:0.45rem;height:0.45rem;border-radius:50%;background:\{status_color}",
                  ],
                  @html.nothing,
                ),
                @html.span(
                  style=[
                    "font-family:var(--mc-mono);font-size:0.625rem;color:var(--rui-muted-foreground)",
                  ],
                  "CHG",
                ),
                @html.span(
                  class="mc-cut mc-pipe-title",
                  style=["font-weight:600;font-size:0.8125rem;text-align:left"],
                  item.title,
                ),
                @html.span(
                  class="mc-cut mc-pipe-intent",
                  style=[
                    "font-size:0.75rem;font-family:var(--mc-mono);color:var(--rui-muted-foreground);text-align:left",
                  ],
                  item.origin_path,
                ),
                @html.span(
                  class="mc-pipe-meta",
                  style=[
                    "font-family:var(--mc-mono);font-size:0.6875rem;color:var(--rui-muted-foreground)",
                  ],
                  if item.task_progress.total > 0 {
                    "\{item.task_progress.completed}/\{item.task_progress.total} tasks"
                  } else {
                    "\{item.packet.documents.length()} docs"
                  },
                ),
                @html.span(class="mc-pill-good", "Live"),
                @html.span(
                  class="mc-pipe-status",
                  style=[
                    "font-size:0.75rem;font-weight:600;text-align:right;color:\{status_color}",
                  ],
                  status_text,
                ),
              ],
            )
          })
          .to_array(),
        ),
      ])
    })
    .to_array()
  @html.div(
    style=[
      "flex:1;min-height:0;overflow:auto;padding:1rem 1.5rem 2rem;display:flex;flex-direction:column;gap:1rem",
    ],
    [
      @html.div(
        style=[
          "display:flex;justify-content:space-between;align-items:center;font-size:0.75rem;color:var(--rui-muted-foreground);flex-wrap:wrap;gap:0.5rem",
        ],
        [
          @html.span(
            "Live OpenSpec delivery pipeline · \{intent.items.length()} active change(s) · \{intent.specs.length()} main spec(s)",
          ),
          if !intent.items.is_empty() || !intent.specs.is_empty() {
            @rui.button(
              variant=Outline,
              size=Sm,
              on_click=emit(ActionChosen(SetPerspective(Review))),
              if intent.items.is_empty() {
                "Browse Main Specs in Review ->"
              } else {
                "Open Reading Packet ->"
              },
            )
          } else {
            @html.nothing
          },
        ],
      ),
      if intent.items.is_empty() {
        @html.div(
          class="mc-surface-card",
          style=[
            "padding:1rem 1.25rem;display:flex;flex-direction:column;gap:0.35rem",
          ],
          [
            @html.span(class="mc-kicker", "Delivery Pipeline Idle"),
            @html.p(
              style=[
                "margin:0;font-size:0.8125rem;color:var(--rui-muted-foreground)",
              ],
              "No active OpenSpec changes are in flight for this workspace. Active changes under openspec/changes/<slug>/ appear in their delivery stage below.",
            ),
          ],
        )
      } else {
        @html.nothing
      },
      @html.fragment(groups),
    ],
  )
}

///|
/// Strips `openspec/changes/<slug>/specs/` or `openspec/specs/` and `/spec.md`
/// to show a concise specification domain label such as `cli/launch`.
fn short_spec_domain(path : String) -> String {
  let trimmed = match path.strip_prefix("openspec/specs/") {
    Some(rest) => rest.to_owned()
    None =>
      match path.split_once("/specs/") {
        Some((_, rest)) => rest.to_owned()
        None => path
      }
  }
  match trimmed.strip_suffix("/spec.md") {
    Some(rest) => rest.to_owned()
    None =>
      match trimmed.strip_suffix(".md") {
        Some(rest) => rest.to_owned()
        None => trimmed
      }
  }
}

///|
/// Computes a distinct primary label and non-redundant context subtitle for a
/// reading packet document row.
fn packet_doc_presentation(
  doc : @app.WirePacketDocument,
  item_title : String,
) -> (String, String) {
  let line_count = doc.source_lines.length()
  let trimmed_summary = doc.summary.trim().to_owned()
  match doc.role {
    Proposal => {
      let label = if doc.title == item_title ||
        doc.title.to_lower() == "proposal" {
        "Proposal"
      } else {
        doc.title
      }
      let meta = if !trimmed_summary.is_empty() {
        trimmed_summary
      } else {
        "proposal.md · \{line_count} lines"
      }
      (label, meta)
    }
    Design => {
      let default_design = "Design: \{item_title}"
      let label = if doc.title == default_design ||
        doc.title.to_lower() == "design" {
        "Design"
      } else {
        doc.title
      }
      let meta = if !trimmed_summary.is_empty() {
        trimmed_summary
      } else {
        "design.md · \{line_count} lines"
      }
      (label, meta)
    }
    SpecDelta => {
      let domain = short_spec_domain(doc.path)
      let req_count = doc.requirements.length()
      let meta = if req_count > 0 {
        "\{req_count} req · \{domain}"
      } else {
        "Spec delta · \{domain}"
      }
      (doc.title, meta)
    }
    Tasks => {
      let total = doc.tasks.length()
      let meta = if total > 0 {
        let done = doc.tasks.iter().filter(t => t.completed).count()
        "\{done}/\{total} tasks done"
      } else {
        "tasks.md · \{line_count} lines"
      }
      ("Tasks", meta)
    }
    MainSpec | Custom(_) => {
      let domain = short_spec_domain(doc.path)
      let req_count = doc.requirements.length()
      let meta = if req_count > 0 {
        "\{req_count} req · \{domain}"
      } else {
        domain
      }
      (doc.title, meta)
    }
  }
}

///|
/// Formats a compact stage + task/doc context string for a live intent item.
fn live_change_context_line(item : @app.WireIntentItem) -> String {
  let stage = live_stage_of(item.stage).label()
  let docs = item.packet.documents.length()
  let doc_word = if docs == 1 { "1 doc" } else { "\{docs} docs" }
  if item.task_progress.total > 0 {
    "\{stage} · \{item.task_progress.completed}/\{item.task_progress.total} tasks · \{doc_word}"
  } else {
    "\{stage} · \{doc_word}"
  }
}

///|
/// Renders the Review reader for main `openspec/specs/` documents when a live
/// workspace has no active changes.
fn live_main_specs_review(
  model : Model,
  intent : @app.WorkspaceIntent,
  read_mode : ReadMode,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let docs = intent.specs
  if docs.is_empty() {
    return live_intent_status_view(
      "No OpenSpec changes or specifications found", "Add an active change under openspec/changes/<slug>/ or a specification under openspec/specs/<domain>/spec.md to inspect it in Review.",
    )
  }
  let doc_idx = if model.selected_live_doc >= 0 &&
    model.selected_live_doc < docs.length() {
    model.selected_live_doc
  } else {
    0
  }
  guard docs.get(doc_idx) is Some(doc) else { return @html.nothing }
  let q = model.review_change_query.trim().to_owned().to_lower()
  let outline_rows : Array[@html.Html] = []
  for idx = 0; idx < docs.length(); idx = idx + 1 {
    let d = docs[idx]
    let domain = short_spec_domain(d.path)
    let matches_query = q.is_empty() ||
      d.title.to_lower().contains(q) ||
      domain.to_lower().contains(q)
    if !matches_query {
      continue
    }
    let active = idx == doc_idx
    let req_count = d.requirements.length()
    let meta = if req_count > 0 {
      "\{req_count} req · \{domain}"
    } else {
      domain
    }
    outline_rows.push(
      @html.button(
        class=if active { "mc-out-item active" } else { "mc-out-item" },
        title="\{d.path}",
        attrs=if active {
          @html.Attrs::build().aria_current("true")
        } else {
          @html.Attrs::build()
        },
        on_click=emit(LiveDocSelected(idx)),
        [
          @html.span(class="mc-out-num", "\{idx + 1}"),
          @html.span(
            style=[
              "display:flex;flex-direction:column;gap:0.125rem;min-width:0;flex:1;text-align:left",
            ],
            [
              @html.span(
                class="mc-cut",
                style=["font-size:0.75rem;font-weight:600"],
                d.title,
              ),
              @html.span(
                class="mc-cut",
                style=[
                  "font-size:0.625rem;font-family:var(--mc-mono);color:var(--rui-muted-foreground)",
                ],
                meta,
              ),
            ],
          ),
        ],
      ),
    )
  }
  let spec_doc_key = sanitize_svg_id_prefix(doc.path)
  let doc_body : @html.Html = match read_mode {
    Source =>
      code_viewer(
        doc.source_lines.iter().join("\n"),
        lang=Markdown,
        label="Line-numbered document source",
        copy_id="mc-copy-live-spec-source",
        word_wrap=model.word_wrap,
        on_toggle_wrap=emit(WordWrapToggled),
        fill=true,
      )
    Preview =>
      render_md_preview(
        doc.source_lines,
        "mc-live-spec-prev-\{spec_doc_key}",
        word_wrap=model.word_wrap,
        on_toggle_wrap=emit(WordWrapToggled),
        appearance=model.appearance,
        diagram_zoom=id => model.diagram_zoom(id),
        on_diagram_zoom=(id, z) => emit(DiagramZoomChanged(id, z)),
        on_diagram_overlay=ov => emit(DiagramOverlayOpened(ov)),
      )
    Structured =>
      if !doc.requirements.is_empty() {
        let (before_reqs, after_reqs) = split_spec_narrative_sections(
          doc.source_lines,
        )
        let before_cards = render_md_section_cards(
          before_reqs,
          "mc-live-spec-pre-\{spec_doc_key}",
          word_wrap=model.word_wrap,
          on_toggle_wrap=emit(WordWrapToggled),
          appearance=model.appearance,
          diagram_zoom=id => model.diagram_zoom(id),
          on_diagram_zoom=(id, z) => emit(DiagramZoomChanged(id, z)),
          on_diagram_overlay=ov => emit(DiagramOverlayOpened(ov)),
        )
        let after_cards = render_md_section_cards(
          after_reqs,
          "mc-live-spec-post-\{spec_doc_key}",
          word_wrap=model.word_wrap,
          on_toggle_wrap=emit(WordWrapToggled),
          appearance=model.appearance,
          diagram_zoom=id => model.diagram_zoom(id),
          on_diagram_zoom=(id, z) => emit(DiagramZoomChanged(id, z)),
          on_diagram_overlay=ov => emit(DiagramOverlayOpened(ov)),
        )
        @html.div(style=["display:flex;flex-direction:column;gap:0.875rem"], [
          @html.fragment(before_cards),
          @html.fragment(
            doc.requirements
            .iter()
            .map(req => {
              @html.div(class="mc-delta-block", [
                @html.div(
                  style=[
                    "display:flex;justify-content:space-between;align-items:center;gap:0.5rem;margin-bottom:0.375rem",
                  ],
                  [
                    @html.strong(style=["font-size:0.8125rem"], req.title),
                    @html.span(class="mc-pill-good", "SPEC"),
                  ],
                ),
                @html.p(
                  style=[
                    "margin:0;font-size:0.875rem;line-height:1.65;color:var(--rui-foreground)",
                  ],
                  render_md_inline_text(req.text),
                ),
                if !req.scenarios.is_empty() {
                  @html.div(
                    style=[
                      "margin-top:0.5rem;display:flex;flex-direction:column;gap:0.375rem",
                    ],
                    req.scenarios
                    .iter()
                    .map(sc => {
                      @html.div(
                        style=[
                          "padding:0.4rem 0.6rem;border-radius:0.375rem;background:var(--rui-muted);font-size:0.75rem",
                        ],
                        [
                          @html.strong(sc.title),
                          @html.div([
                            @html.text("WHEN "),
                            render_md_inline_text(sc.when_text),
                          ]),
                          @html.div([
                            @html.text("THEN "),
                            render_md_inline_text(sc.then_text),
                          ]),
                        ],
                      )
                    })
                    .to_array(),
                  )
                } else {
                  @html.nothing
                },
              ])
            })
            .to_array(),
          ),
          @html.fragment(after_cards),
        ])
      } else {
        render_md_structured(
          doc.source_lines,
          "mc-live-spec-struct-\{spec_doc_key}",
          word_wrap=model.word_wrap,
          on_toggle_wrap=emit(WordWrapToggled),
          appearance=model.appearance,
          diagram_zoom=id => model.diagram_zoom(id),
          on_diagram_zoom=(id, z) => emit(DiagramZoomChanged(id, z)),
          on_diagram_overlay=ov => emit(DiagramOverlayOpened(ov)),
        )
      }
  }
  let secondary_shown = model.secondary_sidebar is SecondaryShown
  let companion_shown = model.companion_panel is CompanionShown
  let grid_class = match (secondary_shown, companion_shown) {
    (true, true) => "mc-review-grid"
    (false, true) => "mc-review-grid secondary-collapsed"
    (true, false) => "mc-review-grid companion-collapsed"
    (false, false) => "mc-review-grid secondary-collapsed companion-collapsed"
  }
  let outline_panel = if secondary_shown {
    @html.aside(
      class="mc-review-outline",
      attrs=@html.Attrs::build().aria_label("Main Specifications"),
      [
        @html.div(class="mc-pane-header", [
          @html.div(class="mc-pane-head-row", [
            @html.span(class="mc-pane-title", "Main Specifications"),
            @html.div(style=["display:flex;align-items:center;gap:0.25rem"], [
              @html.span(class="mc-pane-count", "\{docs.length()}"),
              @html.button(
                type_="button",
                class="mc-pane-toggle-btn",
                title="Collapse Reading Packet sidebar",
                attrs=@html.Attrs::build().aria_label(
                  "Collapse Reading Packet sidebar",
                ),
                on_click=emit(SecondarySidebarToggled),
                icon("M15 18l-6-6 6-6"),
              ),
            ]),
          ]),
          if !intent.items.is_empty() {
            let return_id = model
              .selected_live_intent_item(intent)
              .map(i => i.id)
              .unwrap_or(intent.items[0].id)
            @html.button(
              type_="button",
              class="mc-change-opt",
              style=["margin-top:0.25rem"],
              on_click=emit(LiveIntentSelected(return_id)),
              "← Active Changes (\{intent.items.length()})",
            )
          } else {
            @html.nothing
          },
          if docs.length() >= 6 {
            @html.input(
              class="mc-review-filter",
              value=model.review_change_query,
              placeholder="Filter \{docs.length()} specs…",
              attrs=@html.Attrs::build()
                .aria_label("Filter main specifications")
                .spellcheck(false),
              on_input=@cmd.Emit(text => emit(ReviewChangeQueryTyped(text))),
            )
          } else {
            @html.nothing
          },
        ]),
        @html.div(
          class="mc-review-packet-body",
          if outline_rows.is_empty() {
            [
              @html.span(
                style=[
                  "font-size:0.75rem;color:var(--rui-muted-foreground);padding:0.5rem 0.25rem",
                ],
                "No specifications match \"\{model.review_change_query}\".",
              ),
            ]
          } else {
            outline_rows
          },
        ),
      ],
    )
  } else {
    @html.nothing
  }
  let splitter = if secondary_shown {
    secondary_splitter_view(model.secondary_sidebar_width, emit)
  } else {
    @html.nothing
  }
  let companion = if companion_shown {
    @html.aside(
      class="mc-companion",
      attrs=@html.Attrs::build().aria_label("Reading Companion"),
      [
        @html.div(
          style=[
            "display:flex;justify-content:space-between;align-items:center;gap:0.5rem",
          ],
          [
            @html.span(class="mc-kicker", "Specification Metadata"),
            @rui.button(
              variant=Ghost,
              size=IconSm,
              title="Collapse Reading Companion",
              attrs=@html.Attrs::build().aria_label(
                "Collapse Reading Companion",
              ),
              on_click=emit(CompanionPanelToggled),
              icon("M9 18l6-6-6-6"),
            ),
          ],
        ),
        @html.div(
          class="mc-surface-card",
          style=[
            "padding:0.75rem;display:flex;flex-direction:column;gap:0.45rem;font-size:0.75rem",
          ],
          [
            @html.div([@html.strong("Role: "), @html.span(doc.role.label())]),
            @html.div([
              @html.strong("Path: "),
              @html.span(style=["font-family:var(--mc-mono)"], doc.path),
            ]),
            @html.div([
              @html.strong("Requirements: "),
              @html.span("\{doc.requirements.length()}"),
            ]),
            @html.div([
              @html.strong("Lines: "),
              @html.span("\{doc.source_lines.length()}"),
            ]),
          ],
        ),
      ],
    )
  } else {
    @html.nothing
  }
  @html.div(
    class=grid_class,
    style=["--mc-secondary-w:\{model.secondary_sidebar_width.pixels()}px"],
    [
      outline_panel,
      splitter,
      @html.div(
        class=if read_mode is Source {
          "mc-review-canvas code-mode"
        } else {
          "mc-review-canvas"
        },
        [
          @html.div(
            style=[
              "display:flex;justify-content:space-between;align-items:center;gap:0.5rem;flex-wrap:wrap",
            ],
            [
              @html.div(
                style=["display:flex;align-items:center;gap:0.375rem"],
                [
                  if !secondary_shown {
                    @rui.button(
                      variant=Ghost,
                      size=Sm,
                      title="Expand Reading Packet sidebar",
                      attrs=@html.Attrs::build().aria_label(
                        "Expand Reading Packet sidebar",
                      ),
                      on_click=emit(SecondarySidebarToggled),
                      [icon("M9 18l6-6-6-6"), @html.span("Specs")],
                    )
                  } else {
                    @html.nothing
                  },
                  @html.span(class="mc-kicker", doc.role.label()),
                  @html.span(class="mc-pill-good", "Live OpenSpec"),
                ],
              ),
              @html.div(
                style=["display:flex;align-items:center;gap:0.375rem"],
                [
                  @html.span(
                    style=[
                      "font-family:var(--mc-mono);font-size:0.7rem;color:var(--rui-muted-foreground)",
                    ],
                    doc.path,
                  ),
                  if !companion_shown {
                    @rui.button(
                      variant=Ghost,
                      size=Sm,
                      title="Expand Reading Companion",
                      attrs=@html.Attrs::build().aria_label(
                        "Expand Reading Companion",
                      ),
                      on_click=emit(CompanionPanelToggled),
                      [icon("M15 18l-6-6 6-6"), @html.span("Companion")],
                    )
                  } else {
                    @html.nothing
                  },
                ],
              ),
            ],
          ),
          @html.h2(
            style=[
              "margin:0;font-size:1.35rem;font-weight:700;letter-spacing:-0.02em",
            ],
            doc.title,
          ),
          doc_body,
        ],
      ),
      companion,
    ],
  )
}

///|
/// Live Review perspective displaying the selected live OpenSpec reading packet,
/// or browsing live Main Specifications when there are no active changes.
fn live_review_perspective(
  model : Model,
  intent : @app.WorkspaceIntent,
  read_mode : ReadMode,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  if model.resolves_main_specs_review(intent) {
    return live_main_specs_review(model, intent, read_mode, emit)
  }
  guard model.selected_live_intent_item(intent) is Some(active_item) else {
    return live_main_specs_review(model, intent, read_mode, emit)
  }
  let docs = active_item.packet.documents
  let doc_idx = if model.selected_live_doc >= 0 &&
    model.selected_live_doc < docs.length() {
    model.selected_live_doc
  } else {
    0
  }
  guard docs.get(doc_idx) is Some(doc) else { return @html.nothing }

  let live_sdlc = model.active_live_sdlc()
  let item_eval = live_eval_for(live_sdlc, active_item.id)
  let total_changes = intent.items.length()
  let mut active_change_idx = 0
  for i = 0; i < total_changes; i = i + 1 {
    if intent.items[i].id == active_item.id {
      active_change_idx = i
      break
    }
  }
  let change_step_controls = if total_changes > 1 {
    let prev_idx = if active_change_idx == 0 {
      total_changes - 1
    } else {
      active_change_idx - 1
    }
    let next_idx = (active_change_idx + 1) % total_changes
    @html.fragment([
      @html.button(
        type_="button",
        class="mc-pane-toggle-btn",
        title="Previous active change",
        attrs=@html.Attrs::build().aria_label("Previous active change"),
        on_click=emit(LiveIntentSelected(intent.items[prev_idx].id)),
        icon("M15 18l-6-6 6-6"),
      ),
      @html.button(
        type_="button",
        class="mc-pane-toggle-btn",
        title="Next active change",
        attrs=@html.Attrs::build().aria_label("Next active change"),
        on_click=emit(LiveIntentSelected(intent.items[next_idx].id)),
        icon("M9 18l6-6-6-6"),
      ),
    ])
  } else {
    @html.nothing
  }
  let active_grade_badge = match item_eval {
    Some(ev) => @html.span(class=live_grade_class(ev.grade), "\{ev.grade}")
    None => @html.nothing
  }
  let trigger_content = [
    @html.div(
      style=[
        "display:flex;align-items:center;justify-content:space-between;gap:0.375rem;width:100%",
      ],
      [
        @html.span(
          class="mc-cut",
          style=["font-size:0.8125rem;font-weight:650"],
          active_item.title,
        ),
        @html.span(
          style=["display:inline-flex;align-items:center;gap:0.25rem;flex:none"],
          [
            active_grade_badge,
            if total_changes > 1 {
              icon(
                if model.review_change_picker_open {
                  "M18 15l-6-6-6 6"
                } else {
                  "M6 9l6 6 6-6"
                },
              )
            } else {
              @html.nothing
            },
          ],
        ),
      ],
    ),
    @html.span(
      class="mc-cut",
      style=[
        "font-family:var(--mc-mono);font-size:0.6875rem;color:var(--rui-muted-foreground);width:100%",
      ],
      active_item.slug,
    ),
    @html.span(
      class="mc-cut",
      style=["font-size:0.6875rem;color:var(--rui-muted-foreground);width:100%"],
      live_change_context_line(active_item),
    ),
  ]
  let change_selector = if total_changes > 1 {
    @html.button(
      type_="button",
      class="mc-change-trigger",
      title="Switch active change (\{active_item.slug})",
      attrs=@html.Attrs::build()
        .aria_expanded(model.review_change_picker_open.to_string())
        .aria_label(
          "Switch active change: \{active_item.title} (\{active_change_idx + 1} of \{total_changes})",
        ),
      on_click=emit(ReviewChangePickerToggled),
      trigger_content,
    )
  } else {
    @html.div(class="mc-change-trigger", trigger_content)
  }
  let change_picker_drawer = if total_changes > 1 &&
    model.review_change_picker_open {
    let q = model.review_change_query.trim().to_owned().to_lower()
    let options : Array[@html.Html] = []
    for item in intent.items {
      let stage_label = live_stage_of(item.stage).label()
      let matches_q = q.is_empty() ||
        item.title.to_lower().contains(q) ||
        item.slug.to_lower().contains(q) ||
        stage_label.to_lower().contains(q)
      if !matches_q {
        continue
      }
      let is_cur = item.id == active_item.id
      let opt_grade = match live_eval_for(live_sdlc, item.id) {
        Some(ev) => @html.span(class=live_grade_class(ev.grade), "\{ev.grade}")
        None => @html.nothing
      }
      options.push(
        @html.button(
          type_="button",
          class=if is_cur { "mc-change-opt active" } else { "mc-change-opt" },
          title="\{item.title} (\{item.slug})",
          attrs=if is_cur {
            @html.Attrs::build().aria_current("true")
          } else {
            @html.Attrs::build()
          },
          on_click=emit(LiveIntentSelected(item.id)),
          [
            @html.div(
              style=[
                "display:flex;align-items:center;justify-content:space-between;gap:0.375rem;width:100%",
              ],
              [
                @html.span(
                  class="mc-cut",
                  style=["font-size:0.75rem;font-weight:600"],
                  item.title,
                ),
                opt_grade,
              ],
            ),
            @html.span(
              class="mc-cut",
              style=[
                "font-family:var(--mc-mono);font-size:0.625rem;color:var(--rui-muted-foreground);width:100%",
              ],
              "\{item.slug} · \{live_change_context_line(item)}",
            ),
          ],
        ),
      )
    }
    @html.div(
      class="mc-change-picker",
      attrs=@html.Attrs::build()
        .role("region")
        .aria_label("Active changes list"),
      [
        if total_changes >= 4 {
          @html.input(
            class="mc-review-filter",
            value=model.review_change_query,
            placeholder="Filter \{total_changes} changes…",
            attrs=@html.Attrs::build()
              .aria_label("Filter active changes")
              .spellcheck(false),
            on_input=@cmd.Emit(text => emit(ReviewChangeQueryTyped(text))),
          )
        } else {
          @html.nothing
        },
        @html.div(
          class="mc-change-list",
          if options.is_empty() {
            [
              @html.span(
                style=[
                  "font-size:0.75rem;color:var(--rui-muted-foreground);padding:0.375rem",
                ],
                "No changes match \"\{model.review_change_query}\".",
              ),
            ]
          } else {
            options
          },
        ),
      ],
    )
  } else {
    @html.nothing
  }

  let outline_rows : Array[@html.Html] = []
  for idx = 0; idx < docs.length(); idx = idx + 1 {
    let d = docs[idx]
    let active = idx == doc_idx
    let (doc_label, doc_meta) = packet_doc_presentation(d, active_item.title)
    let tooltip = if !d.summary.is_empty() {
      "\{d.path} — \{d.summary}"
    } else {
      d.path
    }
    outline_rows.push(
      @html.button(
        type_="button",
        class=if active { "mc-out-item active" } else { "mc-out-item" },
        title=tooltip,
        attrs=if active {
          @html.Attrs::build().aria_current("true")
        } else {
          @html.Attrs::build()
        },
        on_click=emit(LiveDocSelected(idx)),
        [
          @html.span(class="mc-out-num", "\{d.step}"),
          @html.span(
            style=[
              "display:flex;flex-direction:column;gap:0.15rem;min-width:0;flex:1;text-align:left",
            ],
            [
              @html.span(
                class="mc-cut",
                style=["font-size:0.75rem;font-weight:600"],
                doc_label,
              ),
              @html.span(
                class="mc-cut",
                style=["font-size:0.6875rem;color:var(--rui-muted-foreground)"],
                doc_meta,
              ),
            ],
          ),
        ],
      ),
    )
  }

  let review_doc_key = sanitize_svg_id_prefix(doc.path)
  let doc_body : @html.Html = match read_mode {
    Source =>
      code_viewer(
        doc.source_lines.iter().join("\n"),
        lang=Markdown,
        label="Line-numbered document source",
        copy_id="mc-copy-live-review-source",
        word_wrap=model.word_wrap,
        on_toggle_wrap=emit(WordWrapToggled),
        fill=true,
      )
    Preview =>
      render_md_preview(
        doc.source_lines,
        "mc-live-review-prev-\{review_doc_key}",
        word_wrap=model.word_wrap,
        on_toggle_wrap=emit(WordWrapToggled),
        appearance=model.appearance,
        diagram_zoom=id => model.diagram_zoom(id),
        on_diagram_zoom=(id, z) => emit(DiagramZoomChanged(id, z)),
        on_diagram_overlay=ov => emit(DiagramOverlayOpened(ov)),
      )
    Structured =>
      if !doc.requirements.is_empty() {
        let (before_reqs, after_reqs) = split_spec_narrative_sections(
          doc.source_lines,
        )
        let before_cards = render_md_section_cards(
          before_reqs,
          "mc-live-review-pre-\{review_doc_key}",
          word_wrap=model.word_wrap,
          on_toggle_wrap=emit(WordWrapToggled),
          appearance=model.appearance,
          diagram_zoom=id => model.diagram_zoom(id),
          on_diagram_zoom=(id, z) => emit(DiagramZoomChanged(id, z)),
          on_diagram_overlay=ov => emit(DiagramOverlayOpened(ov)),
        )
        let after_cards = render_md_section_cards(
          after_reqs,
          "mc-live-review-post-\{review_doc_key}",
          word_wrap=model.word_wrap,
          on_toggle_wrap=emit(WordWrapToggled),
          appearance=model.appearance,
          diagram_zoom=id => model.diagram_zoom(id),
          on_diagram_zoom=(id, z) => emit(DiagramZoomChanged(id, z)),
          on_diagram_overlay=ov => emit(DiagramOverlayOpened(ov)),
        )
        @html.div(style=["display:flex;flex-direction:column;gap:0.875rem"], [
          @html.fragment(before_cards),
          @html.fragment(
            doc.requirements
            .iter()
            .map(req => {
              let (badge, cls) = match req.kind {
                Added => ("ADDED", "mc-delta-block added")
                Modified => ("MODIFIED", "mc-delta-block")
                Removed => ("REMOVED", "mc-delta-block warn")
                Renamed => ("RENAMED", "mc-delta-block")
              }
              @html.div(class=cls, [
                @html.div(
                  style=[
                    "display:flex;justify-content:space-between;align-items:center;gap:0.5rem;margin-bottom:0.375rem",
                  ],
                  [
                    @html.strong(style=["font-size:0.8125rem"], req.title),
                    @html.span(class="mc-pill-good", badge),
                  ],
                ),
                @html.p(
                  style=[
                    "margin:0;font-size:0.875rem;line-height:1.65;color:var(--rui-foreground)",
                  ],
                  render_md_inline_text(req.text),
                ),
                if !req.scenarios.is_empty() {
                  @html.div(
                    style=[
                      "margin-top:0.5rem;display:flex;flex-direction:column;gap:0.375rem",
                    ],
                    req.scenarios
                    .iter()
                    .map(sc => {
                      @html.div(
                        style=[
                          "padding:0.4rem 0.6rem;border-radius:0.375rem;background:var(--rui-muted);font-size:0.75rem",
                        ],
                        [
                          @html.strong(sc.title),
                          @html.div([
                            @html.text("WHEN "),
                            render_md_inline_text(sc.when_text),
                          ]),
                          @html.div([
                            @html.text("THEN "),
                            render_md_inline_text(sc.then_text),
                          ]),
                        ],
                      )
                    })
                    .to_array(),
                  )
                } else {
                  @html.nothing
                },
              ])
            })
            .to_array(),
          ),
          @html.fragment(after_cards),
        ])
      } else if !doc.tasks.is_empty() {
        @html.div(style=["display:flex;flex-direction:column;gap:0.5rem"], [
          @html.p(
            style=[
              "margin:0;font-size:0.8125rem;color:var(--rui-muted-foreground)",
            ],
            "\{active_item.task_progress.completed}/\{active_item.task_progress.total} tasks completed (\{active_item.task_progress.percent()}%)",
          ),
          @html.fragment(
            doc.tasks
            .iter()
            .map(task => {
              @html.div(
                style=[
                  "display:flex;align-items:center;gap:0.5rem;padding:0.5rem 0.75rem;border:1px solid var(--rui-border);border-radius:0.5rem;font-size:0.8125rem",
                ],
                [
                  @html.span(
                    class=if task.completed {
                      "mc-pill-good"
                    } else {
                      "mc-pill-warn"
                    },
                    if task.completed {
                      "Done"
                    } else {
                      "Open"
                    },
                  ),
                  if !task.code.is_empty() {
                    @html.span(
                      style=[
                        "font-family:var(--mc-mono);font-size:0.75rem;color:var(--rui-muted-foreground)",
                      ],
                      task.code,
                    )
                  } else {
                    @html.nothing
                  },
                  @html.span(render_md_inline_text(task.label)),
                ],
              )
            })
            .to_array(),
          ),
        ])
      } else {
        render_md_structured(
          doc.source_lines,
          "mc-live-review-struct-\{review_doc_key}",
          word_wrap=model.word_wrap,
          on_toggle_wrap=emit(WordWrapToggled),
          appearance=model.appearance,
          diagram_zoom=id => model.diagram_zoom(id),
          on_diagram_zoom=(id, z) => emit(DiagramZoomChanged(id, z)),
          on_diagram_overlay=ov => emit(DiagramOverlayOpened(ov)),
        )
      }
  }

  let secondary_shown = model.secondary_sidebar is SecondaryShown
  let companion_shown = model.companion_panel is CompanionShown
  let grid_class = match (secondary_shown, companion_shown) {
    (true, true) => "mc-review-grid"
    (false, true) => "mc-review-grid secondary-collapsed"
    (true, false) => "mc-review-grid companion-collapsed"
    (false, false) => "mc-review-grid secondary-collapsed companion-collapsed"
  }
  let (status_text, status_color) = live_status_label(active_item.status)
  let outline_panel = if secondary_shown {
    let header_title = if total_changes > 1 {
      "Change \{active_change_idx + 1} of \{total_changes}"
    } else {
      "Active Change"
    }
    let doc_count_label = if docs.length() == 1 {
      "1 doc"
    } else {
      "\{docs.length()} docs"
    }
    @html.aside(
      class="mc-review-outline",
      attrs=@html.Attrs::build().aria_label("Reading Packet"),
      [
        @html.div(class="mc-pane-header", [
          @html.div(class="mc-pane-head-row", [
            @html.span(class="mc-pane-title", header_title),
            @html.div(style=["display:flex;align-items:center;gap:0.125rem"], [
              change_step_controls,
              @html.button(
                type_="button",
                class="mc-pane-toggle-btn",
                title="Collapse Reading Packet sidebar",
                attrs=@html.Attrs::build().aria_label(
                  "Collapse Reading Packet sidebar",
                ),
                on_click=emit(SecondarySidebarToggled),
                icon("M15 18l-6-6 6-6"),
              ),
            ]),
          ]),
          change_selector,
          change_picker_drawer,
        ]),
        @html.div(class="mc-review-packet-body", [
          @html.div(
            style=[
              "display:flex;align-items:center;justify-content:space-between;padding-inline:0.25rem;margin-bottom:0.125rem",
            ],
            [
              @html.span(class="mc-kicker", "Reading Packet"),
              @html.span(class="mc-pane-count", doc_count_label),
            ],
          ),
          @html.div(
            style=["display:flex;flex-direction:column;gap:0.25rem"],
            outline_rows,
          ),
        ]),
      ],
    )
  } else {
    @html.nothing
  }
  let splitter = if secondary_shown {
    secondary_splitter_view(model.secondary_sidebar_width, emit)
  } else {
    @html.nothing
  }
  let rego_gate_card = match item_eval {
    Some(ev) =>
      @html.div(
        class="mc-surface-card",
        style=[
          "padding:0.75rem;display:flex;flex-direction:column;gap:0.4rem;font-size:0.75rem",
        ],
        [
          @html.div(
            style=[
              "display:flex;justify-content:space-between;align-items:center",
            ],
            [
              @html.span(class="mc-kicker", "Scorecard & Rego Gates"),
              @html.span(
                class=live_grade_class(ev.grade),
                "\{ev.grade} · \{ev.score}",
              ),
            ],
          ),
          @html.fragment(
            ev.gates
            .iter()
            .map(g => {
              @html.div(
                style=[
                  "display:flex;justify-content:space-between;align-items:center;gap:0.35rem",
                ],
                [
                  @html.span(g.name),
                  @html.span(
                    class=if g.passed { "mc-pill-good" } else { "mc-pill-warn" },
                    if g.passed {
                      "Pass"
                    } else {
                      "Open"
                    },
                  ),
                ],
              )
            })
            .to_array(),
          ),
        ],
      )
    None => @html.nothing
  }
  let companion = if companion_shown {
    @html.aside(
      class="mc-companion",
      attrs=@html.Attrs::build().aria_label("Reading Companion"),
      [
        @html.div(
          style=[
            "display:flex;justify-content:space-between;align-items:center;gap:0.5rem",
          ],
          [
            @html.span(class="mc-kicker", "Live OpenSpec Metadata"),
            @rui.button(
              variant=Ghost,
              size=IconSm,
              title="Collapse Reading Companion",
              attrs=@html.Attrs::build().aria_label(
                "Collapse Reading Companion",
              ),
              on_click=emit(CompanionPanelToggled),
              icon("M9 18l6-6-6-6"),
            ),
          ],
        ),
        @html.div(
          class="mc-surface-card",
          style=[
            "padding:0.75rem;display:flex;flex-direction:column;gap:0.45rem;font-size:0.75rem",
          ],
          [
            @html.div([
              @html.strong("Stage: "),
              @html.span(live_stage_of(active_item.stage).label()),
            ]),
            @html.div([
              @html.strong("Status: "),
              @html.span(style=["color:\{status_color}"], status_text),
            ]),
            @html.div([
              @html.strong("Origin: "),
              @html.span(
                style=["font-family:var(--mc-mono)"],
                active_item.origin_path,
              ),
            ]),
            @html.div([
              @html.strong("Tasks: "),
              @html.span(
                "\{active_item.task_progress.completed}/\{active_item.task_progress.total}",
              ),
            ]),
            @html.div([
              @html.strong("Main specs: "),
              @html.span("\{intent.specs.length()}"),
            ]),
          ],
        ),
        rego_gate_card,
        if !intent.diagnostics.is_empty() {
          @html.div(
            class="mc-surface-card",
            style=[
              "padding:0.75rem;display:flex;flex-direction:column;gap:0.35rem;font-size:0.75rem",
            ],
            [
              @html.span(class="mc-kicker", "Diagnostics"),
              @html.fragment(
                intent.diagnostics
                .iter()
                .map(diag => {
                  @html.div(
                    style=["color:var(--mc-wait-fg)"],
                    "• \{diag.message}",
                  )
                })
                .to_array(),
              ),
            ],
          )
        } else {
          @html.nothing
        },
      ],
    )
  } else {
    @html.nothing
  }
  @html.div(
    class=grid_class,
    style=["--mc-secondary-w:\{model.secondary_sidebar_width.pixels()}px"],
    [
      outline_panel,
      splitter,
      @html.div(
        class=if read_mode is Source {
          "mc-review-canvas code-mode"
        } else {
          "mc-review-canvas"
        },
        [
          @html.div(
            style=[
              "display:flex;justify-content:space-between;align-items:center;gap:0.5rem;flex-wrap:wrap",
            ],
            [
              @html.div(
                style=["display:flex;align-items:center;gap:0.375rem"],
                [
                  if !secondary_shown {
                    @rui.button(
                      variant=Ghost,
                      size=Sm,
                      title="Expand Reading Packet sidebar",
                      attrs=@html.Attrs::build().aria_label(
                        "Expand Reading Packet sidebar",
                      ),
                      on_click=emit(SecondarySidebarToggled),
                      [icon("M9 18l6-6-6-6"), @html.span("Packet")],
                    )
                  } else {
                    @html.nothing
                  },
                  @html.span(class="mc-kicker", doc.role.label()),
                  @html.span(class="mc-pill-good", "Live OpenSpec"),
                ],
              ),
              @html.div(
                style=["display:flex;align-items:center;gap:0.375rem"],
                [
                  @html.span(
                    style=[
                      "font-family:var(--mc-mono);font-size:0.7rem;color:var(--rui-muted-foreground)",
                    ],
                    doc.path,
                  ),
                  if !companion_shown {
                    @rui.button(
                      variant=Ghost,
                      size=Sm,
                      title="Expand Reading Companion",
                      attrs=@html.Attrs::build().aria_label(
                        "Expand Reading Companion",
                      ),
                      on_click=emit(CompanionPanelToggled),
                      [icon("M15 18l-6-6 6-6"), @html.span("Companion")],
                    )
                  } else {
                    @html.nothing
                  },
                ],
              ),
            ],
          ),
          @html.h2(
            style=[
              "margin:0;font-size:1.35rem;font-weight:700;letter-spacing:-0.02em",
            ],
            doc.title,
          ),
          doc_body,
        ],
      ),
      companion,
    ],
  )
}
