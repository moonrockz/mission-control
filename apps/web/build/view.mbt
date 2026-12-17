// Pure Build perspective views: grouped delivery pipeline lists for mockup and
// live OpenSpec workspaces.

///|
/// Mockup Build perspective: grouped delivery pipeline list.
pub fn mockup_view(
  ws : @state.MockupWorkspace,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let in_flight = ws.items().iter().filter(i => i.stage != Archived).count()
  let groups = ws
    .stages()
    .iter()
    .map(stage => {
      let stage_items = ws.items().filter(i => i.stage == stage.id)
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
                  "width:0.5rem;height:0.5rem;border-radius:50%;background:\{@state.stage_accent(stage.id)};display:inline-block",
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
            let eval = ws.evaluate_gates(item)
            let ready = eval.target is Some(_) && eval.all_passed()
            let clean = item.artifacts
              .iter()
              .filter(a => a.status == Clean)
              .count()
            let selected = item.id == ws.selected_item() && ws.inspector_open()
            let kind = match item.kind {
              Change => "CHG"
              Intent => "INT"
            }
            let status_text = match eval.target {
              None => "Archived"
              Some(next) =>
                if ready {
                  "Ready -> \{next.label()}"
                } else {
                  "\{eval.open_count()} gates open"
                }
            }
            let status_color = if item.stage == Archived {
              "var(--rui-muted-foreground)"
            } else if ready {
              "var(--mc-good-fg)"
            } else {
              "var(--mc-wait-fg)"
            }
            @html.button(
              id=@state.workflow_item_trigger_id(Build, Board, item.id),
              class=if selected {
                "mc-pipe-row selected"
              } else {
                "mc-pipe-row"
              },
              attrs=@html.Attrs::build().aria_expanded(selected.to_string()),
              on_click=emit(@state.ItemSelected(item.id)),
              [
                @html.span(
                  style=[
                    "width:0.45rem;height:0.45rem;border-radius:50%;background:\{if ready || item.stage == Archived { "var(--mc-good)" } else { "var(--mc-wait)" }}",
                  ],
                  @html.nothing,
                ),
                @html.span(
                  style=[
                    "font-family:var(--mc-mono);font-size:0.625rem;color:var(--rui-muted-foreground)",
                  ],
                  kind,
                ),
                @html.span(
                  class="mc-cut mc-pipe-title",
                  style=["font-weight:600;font-size:0.8125rem;text-align:left"],
                  item.title,
                ),
                @html.span(
                  class="mc-cut mc-pipe-intent",
                  style=[
                    "font-size:0.75rem;color:var(--rui-muted-foreground);text-align:left",
                  ],
                  item.intent,
                ),
                @html.span(
                  class="mc-pipe-meta",
                  style=[
                    "font-family:var(--mc-mono);font-size:0.6875rem;color:var(--rui-muted-foreground)",
                  ],
                  "\{clean}/\{item.artifacts.length()} art",
                ),
                @html.span(
                  class=@ui.grade_badge_class(item.grade().label()),
                  item.grade().label(),
                ),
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
            "\{in_flight} in flight · \{ws.items().length() - in_flight} archived · Verify floor: Score >= \{ws.min_scorecard().value()}",
          ),
          @rui.button(
            variant=Outline,
            size=Sm,
            on_click=emit(@state.ActionChosen(SetPerspective(Review))),
            "Open Reading Packet ->",
          ),
        ],
      ),
      @html.fragment(groups),
    ],
  )
}

///|
/// Live Build perspective pipeline displaying real OpenSpec changes from the server.
pub fn live_view(
  ws : @state.MockupWorkspace,
  intent : @app.WorkspaceIntent,
  model : @state.Model,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let source = if model.demo_project() is Some(_) { "Sample" } else { "Live" }
  let selected_id = model
    .selected_live_intent_item(intent)
    .map(i => i.id)
    .unwrap_or("")
  let live_sdlc = model.active_live_sdlc()
  let groups = @state.workflow_stages_for_live(ws, live_sdlc)
    .iter()
    .map(stage => {
      let stage_items = intent.items
        .iter()
        .filter(i => @state.live_stage_of(i.stage) == stage.id)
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
                  "width:0.5rem;height:0.5rem;border-radius:50%;background:\{@state.stage_accent(stage.id)};display:inline-block",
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
            let (status_text, status_color) = @state.live_status_label(
              item.status,
            )
            let selected = item.id == selected_id
            let trigger_id = @state.live_item_trigger_id(Build, Board, item.id)
            let is_expanded = selected && model.is_live_inspector_open()
            @html.button(
              id=trigger_id,
              class=if selected {
                "mc-pipe-row selected"
              } else {
                "mc-pipe-row"
              },
              attrs=@html.Attrs::build().aria_expanded(is_expanded.to_string()),
              on_click=emit(@state.LiveIntentOpened(item.id, trigger_id)),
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
                @html.span(class="mc-pill-good", source),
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
            "\{source} OpenSpec delivery pipeline · \{intent.items.length()} active change(s) · \{intent.specs.length()} current specification(s)",
          ),
          if !intent.items.is_empty() || !intent.specs.is_empty() {
            @rui.button(
              variant=Outline,
              size=Sm,
              on_click=emit(@state.ActionChosen(SetPerspective(Review))),
              if intent.items.is_empty() {
                "Browse current specifications in Review ->"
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
