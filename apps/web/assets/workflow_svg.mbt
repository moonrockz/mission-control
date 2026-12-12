// Shared workflow diagram SVG primitives (swimlanes, start events, connectors,
// gate feedback arcs, BPMN diamond gateways, and stage boxes) styled with
// Mission Control theme CSS variables.

///|
/// Renders a BPMN swimlane border and header label.
pub fn workflow_svg_lane(
  label : String,
  width~ : Int32 = 936,
) -> ReadOnlyArray[@svg.Svg] {
  [
    @svg.rect(
      x=12,
      y=12,
      width~,
      height=216,
      rx=10,
      fill="none",
      stroke="var(--rui-border)",
      attrs=@svg.Attrs::build().stroke_dasharray("5 4"),
    ),
    @svg.svg_text(
      x=24,
      y=30,
      text=label,
      fill="var(--rui-muted-foreground)",
      attrs=@svg.Attrs::build().font_size("10"),
    ),
  ]
}

///|
/// Renders the workflow diagram start event node.
pub fn workflow_svg_start(is_bpmn~ : Bool) -> @svg.Svg {
  @svg.circle(
    cx=28,
    cy=120,
    r=if is_bpmn { 9 } else { 7 },
    fill=if is_bpmn { "var(--rui-card)" } else { "var(--mc-brand)" },
    stroke=if is_bpmn { "var(--mc-good)" } else { "none" },
    stroke_width=2,
  )
}

///|
/// Renders a horizontal transition connector between workflow nodes.
pub fn workflow_svg_connector(x1~ : Int32, x2~ : Int32) -> @svg.Svg {
  @svg.line(x1~, y1=120, x2~, y2=120, stroke="var(--mc-cobalt)", stroke_width=2)
}

///|
/// Renders a dashed rework loop arc and label from a gate back to the prior stage.
pub fn workflow_svg_gate_loop(
  cx~ : Int32,
  prev_cx~ : Int32,
  label~ : String,
) -> ReadOnlyArray[@svg.Svg] {
  [
    @svg.path(
      d="M \{cx} 156 C \{cx} 202, \{prev_cx} 202, \{prev_cx} 156",
      fill="none",
      stroke="var(--mc-wait)",
      stroke_width=2,
      attrs=@svg.Attrs::build().stroke_dasharray("4 3"),
    ),
    @svg.svg_text(
      x=(cx + prev_cx) / 2,
      y=204,
      text=label,
      fill="var(--mc-wait-fg)",
      attrs=@svg.Attrs::build().font_size("10").text_anchor("middle"),
    ),
  ]
}

///|
/// Renders a BPMN exclusive gateway diamond node.
pub fn workflow_svg_bpmn_gate(
  cx~ : Int32,
  label~ : String,
  fill~ : String,
  stroke~ : String,
  active~ : Bool,
) -> ReadOnlyArray[@svg.Svg] {
  [
    @svg.polygon(
      points=[(cx, 84), (cx + 42, 120), (cx, 156), (cx - 42, 120)],
      fill~,
      stroke~,
      stroke_width=if active { 3 } else { 2 },
    ),
    @svg.svg_text(
      x=cx,
      y=116,
      text="×",
      fill="var(--mc-wait-fg)",
      attrs=@svg.Attrs::build()
        .font_size("13")
        .font_weight("700")
        .text_anchor("middle"),
    ),
    @svg.svg_text(
      x=cx,
      y=132,
      text=label,
      fill="var(--rui-foreground)",
      attrs=@svg.Attrs::build().font_size("10").text_anchor("middle"),
    ),
  ]
}

///|
/// Renders a workflow stage box with title and subtitle.
pub fn workflow_svg_stage(
  cx~ : Int32,
  title~ : String,
  subtitle~ : String,
  is_bpmn~ : Bool,
  fill~ : String,
  stroke~ : String,
  active~ : Bool,
) -> ReadOnlyArray[@svg.Svg] {
  [
    @svg.rect(
      x=cx - 54,
      y=88,
      width=108,
      height=64,
      rx=if is_bpmn { 6 } else { 12 },
      fill~,
      stroke~,
      stroke_width=if active { 3 } else { 2 },
    ),
    @svg.svg_text(
      x=cx,
      y=114,
      text=title,
      fill="var(--rui-foreground)",
      attrs=@svg.Attrs::build()
        .font_size("11")
        .font_weight("700")
        .text_anchor("middle"),
    ),
    @svg.svg_text(
      x=cx,
      y=132,
      text=subtitle,
      fill="var(--rui-muted-foreground)",
      attrs=@svg.Attrs::build().font_size("10").text_anchor("middle"),
    ),
  ]
}
