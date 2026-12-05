///|
test "DiagramFenceKind classifies supported diagram fences and rejects others" {
  assert_eq(@diagrams.DiagramFenceKind::of_fence("mermaid"), Some(Mermaid))
  assert_eq(
    @diagrams.DiagramFenceKind::of_fence("mermaid title=Flow"),
    Some(Mermaid),
  )
  assert_eq(@diagrams.DiagramFenceKind::of_fence("plantuml"), Some(PlantUml))
  assert_eq(@diagrams.DiagramFenceKind::of_fence("bpmn"), Some(Bpmn))
  assert_eq(@diagrams.DiagramFenceKind::of_fence("json"), None)
  assert_eq(@diagrams.DiagramFenceKind::of_fence(""), None)
}

///|
test "render_fenced_diagram renders Mermaid and PlantUML and reports failures" {
  match
    @diagrams.render_fenced_diagram(
      Mermaid,
      "flowchart LR\n  A[Start] --> B[Done]",
      appearance=@theme.Light,
      id_prefix="test-flow",
    ) {
    RenderedSvg(svg) => {
      assert_true(svg.has_prefix("<svg "))
      assert_true(svg.contains("Start"))
      assert_true(svg.contains("Done"))
    }
    RenderFailed(errs) =>
      fail("expected Mermaid flowchart SVG, got " + errs.join("; "))
  }

  match
    @diagrams.render_fenced_diagram(
      PlantUml,
      "[*] --> Ready\nReady --> [*]",
      appearance=@theme.System,
      id_prefix="test-puml-bare",
    ) {
    RenderedSvg(svg) => assert_true(svg.contains("Ready"))
    RenderFailed(errs) =>
      fail("expected bare PlantUML SVG, got " + errs.join("; "))
  }

  assert_true(
    @diagrams.render_fenced_diagram(Mermaid, "not a valid diagram")
    is RenderFailed(_),
  )
}

///|
test "svg_data_uri percent-encodes reserved characters and UTF-8 bytes" {
  let uri = @diagrams.svg_data_uri("<svg fill=\"#fff\">A → B</svg>")
  assert_true(uri.has_prefix("data:image/svg+xml;charset=utf-8,"))
  assert_false(uri.contains("#"))
  assert_false(uri.contains("<"))
  assert_true(uri.contains("%23fff"))
  assert_true(uri.contains("%E2%86%92"))
}

///|
test "DiagramZoom clamps bounds and steps cleanly from fit scale" {
  assert_eq(@diagrams.DiagramZoom::default(), Fit)
  assert_eq(
    @diagrams.DiagramZoom::Fit.zoom_out(),
    @diagrams.DiagramZoom::percent(75),
  )
  assert_eq(
    @diagrams.DiagramZoom::Fit.zoom_in(),
    @diagrams.DiagramZoom::percent(125),
  )
  assert_eq(
    @diagrams.DiagramZoom::step_in_from(47),
    @diagrams.DiagramZoom::percent(70),
  )
  assert_eq(
    @diagrams.DiagramZoom::step_out_from(47),
    @diagrams.DiagramZoom::percent(20),
  )
  assert_eq(
    @diagrams.DiagramZoom::percent(5),
    @diagrams.DiagramZoom::percent(10),
  )
  assert_eq(
    @diagrams.DiagramZoom::percent(500),
    @diagrams.DiagramZoom::percent(300),
  )
  assert_eq(
    @diagrams.DiagramZoom::of_slider("150"),
    @diagrams.DiagramZoom::percent(150),
  )
  assert_eq(@diagrams.DiagramZoom::of_slider("invalid"), Fit)
  assert_false(@diagrams.DiagramZoom::percent(10).can_zoom_out())
  assert_false(@diagrams.DiagramZoom::percent(300).can_zoom_in())
}

///|
test "parse_svg_dimensions, standalone CSP HTML, and node diversification work cleanly" {
  assert_eq(
    @diagrams.parse_svg_dimensions(
      "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 800 400\" width=\"304\" height=\"192\"></svg>",
    ),
    (304.0, 192.0),
  )
  assert_eq(
    @diagrams.parse_svg_dimensions(
      "<?xml version=\"1.0\" encoding=\"UTF-8\"?><svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"-20, 0.0, 720, 480\"></svg>",
    ),
    (720.0, 480.0),
  )
  let data_uri = @diagrams.svg_data_uri(
    "<svg xmlns=\"http://www.w3.org/2000/svg\"><text>A</text></svg>",
  )
  let html = @diagrams.standalone_diagram_tab_html(
    data_uri, "Mermaid <script> \"x\"",
  )
  assert_true(
    html.contains(
      "content=\"default-src 'none'; img-src data:; style-src 'unsafe-inline'\"",
    ),
  )
  assert_false(html.contains("<script>"))

  let sample = "<svg><g class=\"flowchart-node\" data-id=\"A\"><g class=\"inner\"><rect fill=\"var(--backend-fill)\" stroke=\"var(--backend-stroke)\"/></g><text>var(--backend-fill)</text></g><g class=\"flowchart-node\" data-id=\"B\"><rect fill=\"var(--backend-fill)\" stroke=\"var(--backend-stroke)\"/></g></svg>"
  let out = @diagrams.diversify_diagram_node_colors(sample, @theme.System)
  assert_true(out.contains("fill=\"var(--frontend-fill)\""))
  assert_true(out.contains("<text>var(--backend-fill)</text>"))
}

///|
test "DiagramPanAction maps spatial and zoom keys and pure views render" {
  assert_eq(
    @diagrams.DiagramPanAction::of_key(
      key="ArrowRight",
      shift=false,
      ctrl=false,
      meta=false,
      alt=false,
    ),
    Some(PanBy(64, 0)),
  )
  assert_eq(
    @diagrams.DiagramPanAction::of_key(
      key="ArrowDown",
      shift=true,
      ctrl=false,
      meta=false,
      alt=false,
    ),
    Some(PanBy(0, 192)),
  )
  assert_eq(
    @diagrams.DiagramPanAction::of_key(
      key="ArrowLeft",
      shift=false,
      ctrl=true,
      meta=false,
      alt=false,
    ),
    None,
  )
  let _ = @diagrams.diagram_block_view(
    Mermaid,
    "flowchart LR\nA-->B",
    copy_id="d1",
    appearance=@theme.System,
    zoom=Fit,
    on_zoom=_ => @cmd.none,
    on_open_overlay=_ => @cmd.none,
    render_source=_ => @html.nothing,
  )
  let _ = @diagrams.diagram_overlay_view(
    Some({ id: "d1", kind: Mermaid, source: "flowchart LR\nA-->B", zoom: Fit, }),
    appearance=@theme.System,
    on_zoom=_ => @cmd.none,
    on_close=@cmd.none,
  )
}
