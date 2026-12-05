///|
test "parse_md_inlines parses code, bold, italic, and safe HTTP links only" {
  let tokens = parse_md_inlines(
    "Use `validateModel` with **strict** *types* and [spec](https://example.com/spec) not [bad](javascript:alert(1)).",
  )
  assert_true(tokens.iter().any(t => t is InlineCode("validateModel")))
  assert_true(tokens.iter().any(t => t is Strong("strict")))
  assert_true(tokens.iter().any(t => t is Em("types")))
  assert_true(
    tokens
    .iter()
    .any(t => t is Link(label="spec", href="https://example.com/spec")),
  )
  assert_false(tokens.iter().any(t => t is Link(label="bad", ..)))
}

///|
test "split_md_sections omits generic leading H1 and groups H2 sections cleanly" {
  let lines : ReadOnlyArray[String] = [
    "# Proposal", "", "## Why", "", "MEP `0.2.0-draft.1` needs a typed validator payload.",
    "", "## What Changes", "", "- Add `morphir.validator.validate`", "- Add `ValidateModelRequest`",
    "", "```json", "{\"ok\": true}", "```",
  ]
  let sections = split_md_sections(lines)
  assert_eq(sections.length(), 2)
  assert_eq(sections[0].title, "Why")
  assert_eq(sections[0].blocks.length(), 1)
  assert_eq(sections[1].title, "What Changes")
  assert_eq(sections[1].blocks.length(), 2)
  assert_true(sections[1].blocks[0] is BulletList(_))
  assert_true(sections[1].blocks[1] is CodeBlock(lang="json", ..))
}

///|
test "split_spec_narrative_sections keeps Purpose before requirements and trailing sections after" {
  let lines : ReadOnlyArray[String] = [
    "# Payments Specification", "", "## Purpose", "", "Process payment intents safely.",
    "", "```mermaid", "flowchart LR", "  Client --> Gateway", "```", "", "## Requirements",
    "", "### Requirement: Validate amount", "The system SHALL reject negative amounts.",
    "", "## Architecture", "", "Layered verification boundary.",
  ]
  let (before, after) = split_spec_narrative_sections(lines)
  assert_eq(before.length(), 1)
  assert_eq(before[0].title, "Purpose")
  assert_eq(before[0].blocks.length(), 2)
  assert_true(before[0].blocks[0] is Paragraph(_))
  assert_true(before[0].blocks[1] is CodeBlock(lang="mermaid", ..))
  assert_eq(after.length(), 1)
  assert_eq(after[0].title, "Architecture")
}

///|
test "DiagramFenceKind classifies supported diagram languages and ignores code fences" {
  assert_eq(DiagramFenceKind::of_fence("mermaid"), Some(Mermaid))
  assert_eq(DiagramFenceKind::of_fence("MERMAID title=Flow"), Some(Mermaid))
  assert_eq(DiagramFenceKind::of_fence("mmd"), Some(Mermaid))
  assert_eq(DiagramFenceKind::of_fence("zenuml"), Some(Mermaid))
  assert_eq(DiagramFenceKind::of_fence("plantuml"), Some(PlantUml))
  assert_eq(DiagramFenceKind::of_fence("puml"), Some(PlantUml))
  assert_eq(DiagramFenceKind::of_fence("bpmn"), Some(Bpmn))
  assert_eq(DiagramFenceKind::of_fence("json"), None)
  assert_eq(DiagramFenceKind::of_fence("moonbit"), None)
  assert_eq(DiagramFenceKind::of_fence(""), None)
}

///|
test "render_fenced_diagram renders Mermaid, PlantUML, and BPMN to SVG via diagrams.mbt" {
  let mmd_flow = render_fenced_diagram(
    Mermaid,
    "flowchart LR\n  A[Start] --> B[Done]",
    appearance=Light,
    id_prefix="test-flow",
  )
  match mmd_flow {
    RenderedSvg(svg) => {
      assert_true(svg.has_prefix("<svg "))
      assert_true(svg.contains("http://www.w3.org/2000/svg"))
      assert_true(svg.contains("Start"))
      assert_true(svg.contains("Done"))
    }
    RenderFailed(errs) =>
      fail("expected Mermaid flowchart SVG, got " + errs.join("; "))
  }

  let mmd_seq = render_fenced_diagram(
    Mermaid,
    "sequenceDiagram\n  Client->>Server: Redeem\n  Server-->>Client: Session",
    appearance=Dark,
    id_prefix="test-seq",
  )
  match mmd_seq {
    RenderedSvg(svg) => assert_true(svg.contains("Redeem"))
    RenderFailed(errs) =>
      fail("expected Mermaid sequence SVG, got " + errs.join("; "))
  }

  let puml = render_fenced_diagram(
    PlantUml,
    "@startuml\n[*] --> Active\nActive --> [*]\n@enduml",
    appearance=System,
    id_prefix="test-puml",
  )
  match puml {
    RenderedSvg(svg) => assert_true(svg.contains("Active"))
    RenderFailed(errs) =>
      fail("expected PlantUML state SVG, got " + errs.join("; "))
  }

  // Bare PlantUML without @startuml envelope also renders cleanly.
  let puml_bare = render_fenced_diagram(
    PlantUml,
    "[*] --> Ready\nReady --> [*]",
    appearance=System,
    id_prefix="test-puml-bare",
  )
  match puml_bare {
    RenderedSvg(svg) => assert_true(svg.contains("Ready"))
    RenderFailed(errs) =>
      fail("expected bare PlantUML SVG, got " + errs.join("; "))
  }

  let invalid = render_fenced_diagram(Mermaid, "not a valid diagram")
  assert_true(invalid is RenderFailed(_))
}

///|
test "svg_data_uri percent-encodes reserved characters and UTF-8 bytes" {
  let uri = svg_data_uri("<svg fill=\"#fff\">A → B</svg>")
  assert_true(uri.has_prefix("data:image/svg+xml;charset=utf-8,"))
  assert_false(uri.contains("#"))
  assert_false(uri.contains("<"))
  assert_false(uri.contains("\""))
  assert_true(uri.contains("%23fff"))
  // U+2192 RIGHTWARDS ARROW in UTF-8 is E2 86 92.
  assert_true(uri.contains("%E2%86%92"))
}

///|
test "DiagramZoom clamps bounds, steps relative to actual fit size, and updates overlay state" {
  assert_eq(DiagramZoom::default(), Fit)
  assert_eq(DiagramZoom::Fit.zoom_out(), DiagramZoom::percent(75))
  assert_eq(DiagramZoom::Fit.zoom_in(), DiagramZoom::percent(125))
  assert_eq(DiagramZoom::step_in_from(47), DiagramZoom::percent(70))
  assert_eq(DiagramZoom::step_out_from(47), DiagramZoom::percent(20))
  assert_eq(DiagramZoom::step_in_from(17), DiagramZoom::percent(40))
  assert_eq(DiagramZoom::step_out_from(17), DiagramZoom::percent(10))
  assert_eq(DiagramZoom::percent(5), DiagramZoom::percent(10))
  assert_eq(DiagramZoom::percent(500), DiagramZoom::percent(300))
  assert_eq(DiagramZoom::of_slider("150"), DiagramZoom::percent(150))
  assert_eq(DiagramZoom::of_slider("5"), DiagramZoom::percent(10))
  assert_eq(DiagramZoom::of_slider("999"), DiagramZoom::percent(300))
  assert_eq(DiagramZoom::of_slider("invalid"), Fit)
  assert_false(DiagramZoom::percent(10).can_zoom_out())
  assert_false(DiagramZoom::percent(300).can_zoom_in())

  let view = TestView()
  assert_eq(view.model.diagram_zoom("d1"), Fit)
  view.send(DiagramZoomChanged("d1", DiagramZoom::percent(150)))
  assert_eq(view.model.diagram_zoom("d1"), DiagramZoom::percent(150))
  assert_eq(view.model.diagram_zoom("d2"), Fit)
  // Returning to Fit prunes the entry back to default.
  view.send(DiagramZoomChanged("d1", Fit))
  assert_eq(view.model.diagram_zoom("d1"), Fit)
  assert_eq(view.model.diagram_zooms.length(), 0)

  // Diagram lightbox overlay opens, zooms independently, and closes on Escape.
  let ov : DiagramOverlay = {
    id: "d1",
    kind: Mermaid,
    source: "flowchart LR\nA-->B",
    zoom: Fit,
  }
  view.send(DiagramOverlayOpened(ov))
  assert_eq(view.model.diagram_overlay, Some(ov))
  view.send(DiagramOverlayZoomChanged(DiagramZoom::percent(175)))
  assert_eq(
    view.model.diagram_overlay.map(x => x.zoom),
    Some(DiagramZoom::percent(175)),
  )
  assert_true(
    view.model.shortcut_msg(DismissOverlay) is Some(DiagramOverlayClosed),
  )
  view.send(DiagramOverlayClosed)
  assert_eq(view.model.diagram_overlay, None)

  // Terminal connection transitions clear any open diagram overlay so the reconnect UI is never blocked.
  view.send(DiagramOverlayOpened(ov))
  assert_eq(view.model.diagram_overlay, Some(ov))
  view.send(ConnectionChanged(Restarted))
  assert_eq(view.model.diagram_overlay, None)
}

///|
test "parse_svg_dimensions reads width/height attributes and falls back to viewBox" {
  assert_eq(
    parse_svg_dimensions(
      "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 800 400\" width=\"304\" height=\"192\"></svg>",
    ),
    (304.0, 192.0),
  )
  assert_eq(
    parse_svg_dimensions(
      "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 720 480\"></svg>",
    ),
    (720.0, 480.0),
  )
  assert_eq(
    parse_svg_dimensions(
      "<?xml version=\"1.0\" encoding=\"UTF-8\"?><svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"-20, 0.0, 720, 480\"></svg>",
    ),
    (720.0, 480.0),
  )
}

///|
test "standalone_diagram_tab_html isolates SVG in an image element under a strict CSP" {
  let data_uri = svg_data_uri(
    "<svg xmlns=\"http://www.w3.org/2000/svg\"><text>A &amp; B</text></svg>",
  )
  let html = standalone_diagram_tab_html(data_uri, "Mermaid <script> \"x\"")
  assert_true(
    html.contains(
      "content=\"default-src 'none'; img-src data:; style-src 'unsafe-inline'\"",
    ),
  )
  assert_true(html.contains("<img src=\"data:image/svg+xml;charset=utf-8,"))
  assert_true(html.contains("&quot;x&quot;"))
  assert_false(html.contains("<script>"))
}

///|
test "diversify_diagram_node_colors handles nested groups and preserves node label text" {
  let sample = "<svg><g class=\"flowchart-node\" data-id=\"A\"><g class=\"inner\"><rect fill=\"var(--backend-fill)\" stroke=\"var(--backend-stroke)\"/></g><text>var(--backend-fill)</text></g><g class=\"flowchart-node\" data-id=\"B\"><rect fill=\"var(--backend-fill)\" stroke=\"var(--backend-stroke)\"/><text>Second</text></g><g class=\"flowchart-node\" data-id=\"C\"><rect fill=\"var(--backend-fill)\" stroke=\"var(--backend-stroke)\"/><text>Third</text></g></svg>"
  let out = diversify_diagram_node_colors(sample, System)
  assert_true(out.contains("fill=\"var(--frontend-fill)\""))
  assert_true(out.contains("<text>var(--backend-fill)</text>"))
  assert_true(out.contains("fill=\"var(--backend-fill)\""))
  assert_true(out.contains("fill=\"var(--database-fill)\""))
}

///|
test "DiagramPanAction maps spatial arrow, Shift+arrow, Page, Home/End, and zoom keys cleanly" {
  assert_eq(
    DiagramPanAction::of_key(
      key="ArrowRight",
      shift=false,
      ctrl=false,
      meta=false,
      alt=false,
    ),
    Some(PanBy(64, 0)),
  )
  assert_eq(
    DiagramPanAction::of_key(
      key="ArrowDown",
      shift=true,
      ctrl=false,
      meta=false,
      alt=false,
    ),
    Some(PanBy(0, 192)),
  )
  assert_eq(
    DiagramPanAction::of_key(
      key="PageDown",
      shift=false,
      ctrl=false,
      meta=false,
      alt=false,
      view_w=500,
      view_h=400,
    ),
    Some(PanBy(0, 320)),
  )
  assert_eq(
    DiagramPanAction::of_key(
      key="PageUp",
      shift=true,
      ctrl=false,
      meta=false,
      alt=false,
      view_w=500,
      view_h=400,
    ),
    Some(PanBy(-400, 0)),
  )
  assert_eq(
    DiagramPanAction::of_key(
      key="Home",
      shift=false,
      ctrl=false,
      meta=false,
      alt=false,
    ),
    Some(PanToStart),
  )
  assert_eq(
    DiagramPanAction::of_key(
      key="End",
      shift=false,
      ctrl=false,
      meta=false,
      alt=false,
    ),
    Some(PanToEnd),
  )
  assert_eq(
    DiagramPanAction::of_key(
      key="+",
      shift=true,
      ctrl=false,
      meta=false,
      alt=false,
    ),
    Some(TriggerZoomIn),
  )
  assert_eq(
    DiagramPanAction::of_key(
      key="-",
      shift=false,
      ctrl=false,
      meta=false,
      alt=false,
    ),
    Some(TriggerZoomOut),
  )
  assert_eq(
    DiagramPanAction::of_key(
      key="0",
      shift=false,
      ctrl=false,
      meta=false,
      alt=false,
    ),
    Some(TriggerFit),
  )
  // Modified browser shortcuts (Ctrl/Meta/Alt) are never intercepted.
  assert_eq(
    DiagramPanAction::of_key(
      key="ArrowLeft",
      shift=false,
      ctrl=false,
      meta=false,
      alt=true,
    ),
    None,
  )
  assert_eq(
    DiagramPanAction::of_key(
      key="+",
      shift=false,
      ctrl=false,
      meta=true,
      alt=false,
    ),
    None,
  )
}

///|
test "render_fenced_diagram diversifies flowchart and state box colors in Adaptive and Fixed modes" {
  // Adaptive (System) mode uses CSS custom properties across archify families.
  let adaptive = render_fenced_diagram(
    Mermaid,
    "flowchart LR\n  A[One] --> B[Two]\n  B --> C[Three]\n  C --> D[Four]",
    appearance=System,
    id_prefix="color-adaptive",
  )
  match adaptive {
    RenderedSvg(svg) => {
      assert_true(svg.contains("var(--frontend-fill)"))
      assert_true(svg.contains("var(--backend-fill)"))
      assert_true(svg.contains("var(--database-fill)"))
      assert_true(svg.contains("var(--cloud-fill)"))
    }
    RenderFailed(errs) =>
      fail("expected adaptive flowchart SVG, got " + errs.join("; "))
  }

  // Fixed Light mode substitutes literal archify light palette colors per node.
  let light = render_fenced_diagram(
    Mermaid,
    "stateDiagram-v2\n  [*] --> Draft\n  Draft --> Review\n  Review --> Approved\n  Approved --> [*]",
    appearance=Light,
    id_prefix="color-light",
  )
  match light {
    RenderedSvg(svg) => {
      let p = @diagrams_theme.Theme::classic().light
      assert_true(svg.contains(p.frontend.stroke.to_css()))
      assert_true(svg.contains(p.backend.stroke.to_css()))
      assert_true(svg.contains(p.database.stroke.to_css()))
    }
    RenderFailed(errs) =>
      fail("expected light state SVG, got " + errs.join("; "))
  }

  // Fixed Dark mode substitutes literal archify dark palette colors per node.
  let dark = render_fenced_diagram(
    Mermaid,
    "flowchart LR\n  A[One] --> B[Two]\n  B --> C[Three]",
    appearance=Dark,
    id_prefix="color-dark",
  )
  match dark {
    RenderedSvg(svg) => {
      let p = @diagrams_theme.Theme::classic().dark
      assert_true(svg.contains(p.frontend.stroke.to_css()))
      assert_true(svg.contains(p.backend.stroke.to_css()))
      assert_true(svg.contains(p.database.stroke.to_css()))
    }
    RenderFailed(errs) =>
      fail("expected dark flowchart SVG, got " + errs.join("; "))
  }
}
