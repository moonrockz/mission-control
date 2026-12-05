// Pure Plan perspective views: stage board, State Machine, and BPMN 2.0 previews
// for both mockup and live OpenSpec workspaces.

///|
/// Segmented view switcher for the Plan perspective (`Board`, `State Machine`, `BPMN 2.0`).
pub fn view_switch(
  current : @state.PlanView,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let item = (view : @state.PlanView, label : String) => {
    let active = current == view
    @html.button(
      class=if active { "mc-seg-btn active" } else { "mc-seg-btn" },
      attrs=@html.Attrs::build().aria_pressed(active.to_string()),
      on_click=emit(@state.PlanViewChosen(view)),
      label,
    )
  }
  @html.div(
    class="mc-seg",
    attrs=@html.Attrs::build().role("group").aria_label("Plan view"),
    [
      item(Board, "Board"),
      item(StateMachine, "State Machine"),
      item(Bpmn, "BPMN 2.0"),
    ],
  )
}

///|
/// Interactive pure SVG State Machine / BPMN workflow view for the Plan perspective.
fn plan_diagram_card(
  project_name : String,
  ws : @state.MockupWorkspace,
  is_bpmn~ : Bool,
  live_intent~ : @app.WorkspaceIntent? = None,
  live_sdlc~ : @app.WorkspaceSdlc? = None,
  selected_live_id~ : String? = None,
  live_inspector_open~ : Bool = false,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let stages = @state.workflow_stages_for_live(ws, live_sdlc)
  let preset_id = match live_sdlc {
    Some(sdlc) => sdlc.workflow.preset
    None => ws.preset().id()
  }
  let floor_val = match live_sdlc {
    Some(sdlc) => sdlc.workflow.min_scorecard
    None => ws.min_scorecard().value()
  }
  let live_active_item : @app.WireIntentItem? = match live_intent {
    Some(intent) =>
      match selected_live_id {
        Some(id) =>
          match intent.items.iter().find_first(i => i.id == id) {
            Some(found) => Some(found)
            None => intent.items.get(0)
          }
        None => intent.items.get(0)
      }
    None => None
  }
  let mock_active_item = ws.selected()
  let active_stage_id : @state.StageId? = match live_intent {
    Some(_) => live_active_item.map(item => @state.live_stage_of(item.stage))
    None =>
      match mock_active_item {
        Some(item) => Some(item.stage)
        None => Some(Explore)
      }
  }
  let count_for_stage = (stage_id : @state.StageId) => {
    match live_intent {
      Some(intent) =>
        intent.items
        .iter()
        .filter(i => @state.live_stage_of(i.stage) == stage_id)
        .count()
      None => ws.items().iter().filter(i => i.stage == stage_id).count()
    }
  }
  let nodes = ReadOnlyArray::from_iter(
    stages
    .iter()
    .map(stage => {
      let count_in = count_for_stage(stage.id)
      let node : @ui.WorkflowDiagramNode = {
        title: stage.id.label(),
        subtitle: "\{count_in} item(s) · \{stage.outputs.length()} out",
        count_in,
        is_gate: stage.id.is_gate(),
        active: active_stage_id == Some(stage.id),
        accent: @state.stage_accent(stage.id),
      }
      node
    }),
  )
  let stage_buttons = stages
    .iter()
    .map(stage => {
      let count_in = count_for_stage(stage.id)
      match live_intent {
        Some(intent) =>
          match
            intent.items
            .iter()
            .find_first(i => @state.live_stage_of(i.stage) == stage.id) {
            Some(item) => {
              let diagram_view : @state.PlanView = if is_bpmn {
                Bpmn
              } else {
                StateMachine
              }
              let trigger_id = @state.live_item_trigger_id(
                Plan,
                diagram_view,
                item.id,
              )
              let is_selected = active_stage_id == Some(stage.id)
              let is_expanded = is_selected && live_inspector_open
              @html.button(
                id=trigger_id,
                class=if is_selected {
                  "mc-chip-btn active"
                } else {
                  "mc-chip-btn"
                },
                attrs=@html.Attrs::build().aria_expanded(
                  is_expanded.to_string(),
                ),
                on_click=emit(@state.LiveIntentOpened(item.id, trigger_id)),
                "\{stage.id.label()} (\{count_in})",
              )
            }
            None =>
              @html.span(
                class="mc-chip-tag",
                style=["opacity:0.65"],
                "\{stage.id.label()} (0)",
              )
          }
        None =>
          match ws.items().iter().find_first(i => i.stage == stage.id) {
            Some(item) => {
              let diagram_view : @state.PlanView = if is_bpmn {
                Bpmn
              } else {
                StateMachine
              }
              let is_selected = item.id == ws.selected_item() &&
                ws.inspector_open()
              @html.button(
                id=@state.workflow_item_trigger_id(Plan, diagram_view, item.id),
                class="mc-chip-btn",
                attrs=@html.Attrs::build().aria_expanded(
                  is_selected.to_string(),
                ),
                on_click=emit(@state.ItemSelected(item.id)),
                "\{stage.id.label()} (\{count_in})",
              )
            }
            None =>
              @html.span(
                class="mc-chip-tag",
                style=["opacity:0.65"],
                "\{stage.id.label()} (0)",
              )
          }
      }
    })
    .to_array()
  let desired_stage_id = active_stage_id.unwrap_or(Explore)
  let active_stage = stages
    .iter()
    .find_first(s => s.id == desired_stage_id)
    .unwrap_or_else(() => ws.stage_spec(desired_stage_id))
  let active_label = match live_intent {
    Some(intent) =>
      match live_active_item {
        Some(item) =>
          "Active: \{item.title} (\{@state.live_stage_of(item.stage).label()})"
        None =>
          if !intent.specs.is_empty() {
            "Active: none (\{intent.specs.length()} main specs)"
          } else {
            "Active: none"
          }
      }
    None =>
      match mock_active_item {
        Some(item) => "Active: \{item.title} (\{item.stage.label()})"
        None => "Active: none"
      }
  }
  @ui.workflow_diagram_panel(
    project_name~,
    preset_id~,
    floor_val~,
    is_bpmn~,
    active_label~,
    nodes~,
    stage_buttons~,
    active_stage_title=active_stage.id.label(),
    active_inputs=active_stage.inputs,
    active_outputs=active_stage.outputs,
  )
}

///|
/// Mockup Plan perspective: workflow stage board and State Machine / BPMN preview.
pub fn mockup_view(
  project : @app.Project,
  ws : @state.MockupWorkspace,
  view : @state.PlanView,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let content = match view {
    Board => {
      let cols = ws
        .stages()
        .iter()
        .map(stage => {
          let cards = ws.items().filter(item => item.stage == stage.id)
          let out_hint = match stage.outputs.get(0) {
            Some(first) => "Out: \{first}"
            None => ""
          }
          @html.div(
            class="mc-zen-col",
            style=["--col-accent:\{@state.stage_accent(stage.id)}"],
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
                cards.iter().map(card => zen_card(card, ws, emit)).to_array(),
              ),
            ],
          )
        })
        .to_array()
      @html.div(class="mc-zen-board", cols)
    }
    StateMachine => plan_diagram_card(project.name, ws, is_bpmn=false, emit)
    Bpmn => plan_diagram_card(project.name, ws, is_bpmn=true, emit)
  }
  @html.div(
    style=[
      "flex:1;min-height:0;overflow:auto;padding:1rem 1.25rem 1.5rem;display:flex;flex-direction:column;gap:1rem",
    ],
    content,
  )
}

///|
fn zen_card(
  card : @state.WorkflowItem,
  ws : @state.MockupWorkspace,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let eval = ws.evaluate_gates(card)
  let ready = eval.target is Some(_) && eval.all_passed()
  let clean_count = card.artifacts.iter().filter(a => a.status == Clean).count()
  let selected = card.id == ws.selected_item() && ws.inspector_open()
  let status_text = match eval.target {
    None => "Synced & archived"
    Some(next) =>
      if ready {
        "Ready -> \{next.label()}"
      } else {
        "\{eval.open_count()} gates open"
      }
  }
  let status_color = if card.stage == Archived {
    "var(--rui-muted-foreground)"
  } else if ready {
    "var(--mc-good-fg)"
  } else {
    "var(--mc-wait-fg)"
  }
  let kind_label = match card.kind {
    Change => "CHANGE"
    Intent => "INTENT"
  }
  let kind_color = match card.kind {
    Change => "var(--mc-cobalt)"
    Intent => "var(--mc-brand-fg)"
  }
  let segments = card.artifacts
    .iter()
    .map(art => {
      let cls = match art.status {
        Clean => "mc-seg-ok"
        Warning => "mc-seg-warn"
        Missing => "mc-seg-miss"
      }
      @html.span(class=cls, title="\{art.kind.label()}", @html.nothing)
    })
    .to_array()
  @html.button(
    id=@state.workflow_item_trigger_id(Plan, Board, card.id),
    class=if selected { "mc-zen-card selected" } else { "mc-zen-card" },
    attrs=@html.Attrs::build().aria_expanded(selected.to_string()),
    on_click=emit(@state.ItemSelected(card.id)),
    [
      @html.div(
        style=[
          "display:flex;justify-content:space-between;align-items:center;gap:0.375rem;width:100%",
        ],
        [
          @html.span(
            style=[
              "font-size:0.625rem;font-weight:700;letter-spacing:0.05em;color:\{kind_color}",
            ],
            "• \{kind_label}",
          ),
          @html.span(
            class=@ui.grade_badge_class(card.grade().label()),
            "\{card.grade().label()} · \{card.score.value()}",
          ),
        ],
      ),
      @html.div(
        style=[
          "font-size:0.8125rem;font-weight:650;line-height:1.3;text-align:left",
        ],
        card.title,
      ),
      @html.div(
        style=[
          "font-size:0.6875rem;color:var(--rui-muted-foreground);text-align:left",
        ],
        card.intent,
      ),
      @html.div(class="mc-seg-bar", segments),
      @html.div(
        style=[
          "display:flex;justify-content:space-between;font-size:0.6875rem;color:var(--rui-muted-foreground);width:100%",
        ],
        [
          @html.span(
            "\{clean_count}/\{card.artifacts.length()} artifacts clean",
          ),
          if card.progress.total() > 0 {
            @html.span("\{card.progress.done()}/\{card.progress.total()} tasks")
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
            card.adapter.label(),
          ),
        ],
      ),
    ],
  )
}

///|
fn live_plan_card(
  item : @app.WireIntentItem,
  eval : @app.WireItemEvaluation?,
  selected : Bool,
  inspector_open : Bool,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let (status_text, status_color) = match eval {
    Some(ev) =>
      if ev.gates_passed {
        ("Rego Gates Passed", "var(--mc-good-fg)")
      } else {
        let open = ev.gates.iter().filter(g => !g.passed).count()
        ("\{open} Rego gate(s) open", "var(--mc-wait-fg)")
      }
    None => @state.live_status_label(item.status)
  }
  let score_badge = match eval {
    Some(ev) =>
      @html.span(
        class=@ui.grade_badge_class(ev.grade),
        "\{ev.grade} · \{ev.score}",
      )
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
  let trigger_id = @state.live_item_trigger_id(Plan, Board, item.id)
  let is_expanded = selected && inspector_open
  @html.button(
    id=trigger_id,
    class=if selected { "mc-zen-card selected" } else { "mc-zen-card" },
    attrs=@html.Attrs::build().aria_expanded(is_expanded.to_string()),
    on_click=emit(@state.LiveIntentOpened(item.id, trigger_id)),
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
fn live_main_specs_section(
  specs : ReadOnlyArray[@app.WirePacketDocument],
  emit : @cmd.Emit[@state.Msg],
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
        on_click=emit(@state.LiveSpecOpened(idx)),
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
pub fn live_view(
  project : @app.Project,
  ws : @state.MockupWorkspace,
  intent : @app.WorkspaceIntent,
  model : @state.Model,
  view : @state.PlanView,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let selected_item = model.selected_live_intent_item(intent)
  let selected_id = selected_item.map(i => i.id).unwrap_or("")
  let live_sdlc = model.active_live_sdlc()
  let content = match view {
    Board => {
      let cols = @state.workflow_stages_for_live(ws, live_sdlc)
        .iter()
        .map(stage => {
          let cards = intent.items
            .iter()
            .filter(item => @state.live_stage_of(item.stage) == stage.id)
            .collect()
          let out_hint = match stage.outputs.get(0) {
            Some(first) => "Out: \{first}"
            None => ""
          }
          @html.div(
            class="mc-zen-col",
            style=["--col-accent:\{@state.stage_accent(stage.id)}"],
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
                    @state.live_eval_for(live_sdlc, item.id),
                    item.id == selected_id,
                    model.is_live_inspector_open(),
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
              on_click=emit(@state.ActionChosen(SetPerspective(Review))),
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
      plan_diagram_card(
        project.name,
        ws,
        is_bpmn=false,
        live_intent=Some(intent),
        live_sdlc~,
        selected_live_id=selected_item.map(i => i.id),
        live_inspector_open=model.is_live_inspector_open(),
        emit,
      )
    Bpmn =>
      plan_diagram_card(
        project.name,
        ws,
        is_bpmn=true,
        live_intent=Some(intent),
        live_sdlc~,
        selected_live_id=selected_item.map(i => i.id),
        live_inspector_open=model.is_live_inspector_open(),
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
