// Shared pure SVG State Machine / BPMN workflow diagram panel.

///|
/// Pure view-model descriptor for one workflow stage node in the SVG diagram.
pub(all) struct WorkflowDiagramNode {
  title : String
  subtitle : String
  count_in : Int32
  is_gate : Bool
  active : Bool
  accent : String
}

///|
/// Renders the interactive SVG State Machine / BPMN workflow preview card and
/// its active stage input/output contract panels.
pub fn workflow_diagram_panel(
  project_name~ : String,
  preset_id~ : String,
  floor_val~ : Int32,
  is_bpmn~ : Bool,
  active_label~ : String,
  nodes~ : ReadOnlyArray[WorkflowDiagramNode],
  stage_buttons~ : Array[@html.Html],
  active_stage_title~ : String,
  active_inputs~ : ReadOnlyArray[String],
  active_outputs~ : ReadOnlyArray[String],
) -> @html.Html {
  let count = nodes.length()
  let step_x = if count > 1 { 820 / count } else { 200 }
  let svg_children : Array[@svg.Svg] = []
  if is_bpmn {
    for
      node in @assets.workflow_svg_lane("LANE: \{project_name} · \{preset_id}") {
      svg_children.push(node)
    }
  }
  svg_children.push(@assets.workflow_svg_start(is_bpmn~))
  for idx = 0; idx < count; idx = idx + 1 {
    let stage = nodes[idx]
    let cx = 96 + idx * step_x
    let stroke = if stage.active { "var(--mc-brand)" } else { stage.accent }
    let fill = if stage.active {
      "var(--mc-brand-surface)"
    } else {
      "var(--rui-background)"
    }
    if idx == 0 {
      svg_children.push(@assets.workflow_svg_connector(x1=37, x2=cx - 56))
    }
    if idx < count - 1 {
      let next_cx = 96 + (idx + 1) * step_x
      let start_x = cx + (if is_bpmn && stage.is_gate { 40 } else { 54 })
      let end_x = next_cx -
        (if is_bpmn && nodes[idx + 1].is_gate { 42 } else { 56 })
      svg_children.push(@assets.workflow_svg_connector(x1=start_x, x2=end_x))
    }
    if stage.is_gate && idx > 0 {
      let prev_cx = 96 + (idx - 1) * step_x
      for
        node in @assets.workflow_svg_gate_loop(
          cx~,
          prev_cx~,
          label="gate_failed (Score < \{floor_val})",
        ) {
        svg_children.push(node)
      }
    }
    if is_bpmn && stage.is_gate {
      for
        node in @assets.workflow_svg_bpmn_gate(
          cx~,
          label="\{stage.title} (\{stage.count_in})",
          fill~,
          stroke~,
          active=stage.active,
        ) {
        svg_children.push(node)
      }
    } else {
      for
        node in @assets.workflow_svg_stage(
          cx~,
          title=stage.title,
          subtitle=stage.subtitle,
          is_bpmn~,
          fill~,
          stroke~,
          active=stage.active,
        ) {
        svg_children.push(node)
      }
    }
  }
  @html.div(style=["display:flex;flex-direction:column;gap:0.875rem"], [
    @html.div(class="mc-surface-card", [
      @html.div(
        style=[
          "display:flex;justify-content:space-between;align-items:center;padding:0.625rem 0.875rem;border-bottom:1px solid var(--rui-border);font-size:0.75rem;flex-wrap:wrap;gap:0.5rem",
        ],
        [
          @html.div(style=["display:flex;align-items:center;gap:0.5rem"], [
            @html.strong("moonrockz/diagrams.mbt preview"),
            @html.span(
              style=["color:var(--rui-muted-foreground)"],
              if is_bpmn {
                "moonrockz/bpmn + diagrams-svg"
              } else {
                "diagrams-mermaid + diagrams-svg"
              },
            ),
          ]),
          @html.span(
            style=["color:var(--mc-brand-fg);font-weight:600"],
            active_label,
          ),
        ],
      ),
      @svg.svg(
        view_box="0 0 960 236",
        style=["width:100%;height:15rem;display:block"],
        svg_children,
      ),
      @html.div(
        style=[
          "display:flex;flex-wrap:wrap;gap:0.375rem;padding:0.625rem 0.875rem;border-top:1px solid var(--rui-border)",
        ],
        stage_buttons,
      ),
    ]),
    @html.div(
      style=[
        "display:grid;grid-template-columns:repeat(auto-fit,minmax(16rem,1fr));gap:0.75rem",
      ],
      [
        @html.div(
          class="mc-surface-card",
          style=[
            "padding:0.875rem 1rem;display:flex;flex-direction:column;gap:0.375rem",
          ],
          [
            @html.span(
              class="mc-kicker",
              "State Contract: \{active_stage_title} — Required Inputs",
            ),
            @html.fragment(
              active_inputs
              .iter()
              .map(inp => @html.div(style=["font-size:0.8125rem"], "• \{inp}"))
              .to_array(),
            ),
          ],
        ),
        @html.div(
          class="mc-surface-card",
          style=[
            "padding:0.875rem 1rem;display:flex;flex-direction:column;gap:0.375rem",
          ],
          [
            @html.span(
              class="mc-kicker",
              "State Contract: \{active_stage_title} — Expected Outputs",
            ),
            @html.fragment(
              active_outputs
              .iter()
              .map(out => @html.div(style=["font-size:0.8125rem"], "• \{out}"))
              .to_array(),
            ),
          ],
        ),
      ],
    ),
  ])
}
