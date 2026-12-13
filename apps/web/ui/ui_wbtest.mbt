///|
test "mermaid tokenizer classifies header keyword, arrow, state atom, and comment" {
  let header = tokenize_mermaid_line("stateDiagram-v2")
  assert_eq(header.length(), 1)
  assert_eq(header[0].style, Some("keyword"))

  let edge = tokenize_mermaid_line("  [*] --> Explore : \"start\"")
  assert_true(edge.iter().any(s => s.style == Some("atom")))
  assert_true(edge.iter().any(s => s.style == Some("operator")))
  assert_true(edge.iter().any(s => s.style == Some("string")))

  let comment = tokenize_mermaid_line("  %% gate guard")
  assert_true(comment.iter().any(s => s.style == Some("comment")))
}

///|
test "highlight_tag_of_cm_style maps compound CodeMirror styles" {
  assert_eq(highlight_tag_of_cm_style(Some("string property")), String)
  assert_eq(highlight_tag_of_cm_style(Some("header header-1")), Tag)
  assert_eq(highlight_tag_of_cm_style(Some("keyword")), Keyword)
  assert_eq(highlight_tag_of_cm_style(Some("comment")), Comment)
  assert_eq(highlight_tag_of_cm_style(None), Plain)
}

///|
test "line tokenizer bridge covers YAML, XML, Turtle, JSON-LD, Markdown, TOML, Shell, and Mermaid without gaps" {
  let samples : Array[(CodeLanguage, String)] = [
    (Yaml, "workflow:\n  preset: \"openspec\"\n  floor: 90"),
    (Xml, "<definitions id=\"wf\"><process id=\"p1\" /></definitions>"),
    (Turtle, "@prefix skos: <http://www.w3.org/2004/02/skos/core#> ."),
    (JsonLd, "{\n  \"@type\": \"skos:Concept\",\n  \"count\": 3\n}"),
    (Markdown, "# Heading\n\n- **WHEN** ready\n- **THEN** `ok`"),
    (Toml, "[workspace.mounts.shared]\nkind = \"folder\"\npath = \"docs\""),
    (Shell, "git worktree add ../payments-feature -b feature/my-work"),
    (Mermaid, "stateDiagram-v2\n  [*] --> Explore"),
    (
      Rego,
      "# METADATA\npackage mc.gates\ndefault score_floor_ok := false\nscore_floor_ok if { input.score >= 85 }",
    ),
  ]
  for sample in samples {
    let (lang, src) = sample
    let tok : &@ed_syntax.LineTokenizer = CmLineTokenizer::for_language(lang)
    let mut state = tok.initial_state()
    for line_view in src.split("\n") {
      let line = line_view.to_owned()
      let (tokens, next) = tok.tokenize_line(line, state)
      state = next
      if line.length() > 0 {
        assert_true(tokens.length() > 0)
        assert_eq(tokens[0].start, 0)
        assert_eq(tokens[tokens.length() - 1].end, line.length())
      }
    }
  }
}

///|
test "CodeLanguage labels, cm_mode, diagram fence mapping, and WordWrap round-trips" {
  assert_eq(CodeLanguage::of_diagram_fence(Mermaid), Mermaid)
  assert_eq(CodeLanguage::of_diagram_fence(PlantUml), Markdown)
  assert_eq(CodeLanguage::of_diagram_fence(Bpmn), BpmnXml)
  assert_eq(CodeLanguage::BpmnXml.label(), "BPMN XML")
  assert_eq(CodeLanguage::BpmnXml.cm_mode(), "xml")
  assert_eq(CodeLanguage::Rego.label(), "Rego")
  assert_eq(CodeLanguage::Rego.cm_mode(), "rego")
  assert_eq(WordWrap::default(), NoWrap)
  for state in [WordWrap::NoWrap, Wrap] {
    assert_eq(WordWrap::of_stored(state.stored()), state)
    assert_eq(state.other().other(), state)
  }
  assert_eq(WordWrap::of_stored("garbage"), NoWrap)
}

///|
test "Markdown parser parses safe links, sections, and spec narrative splits" {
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

  let lines : ReadOnlyArray[String] = [
    "# Payments Specification", "", "## Purpose", "", "Process payment intents safely.",
    "", "```mermaid", "flowchart LR", "  Client --> Gateway", "```", "", "## Requirements",
    "", "### Requirement: Validate amount", "The system SHALL reject negative amounts.",
    "", "## Architecture", "", "Layered verification boundary.",
  ]
  let sections = split_md_sections(lines)
  assert_eq(sections.length(), 3)
  assert_eq(sections[0].title(), "Purpose")
  assert_eq(sections[0].block_count(), 2)
  assert_eq(sections[1].title(), "Requirements")
  assert_eq(sections[2].title(), "Architecture")

  let _ = render_md_structured(lines, "test")
  let _ = render_md_preview(lines, "test")
}

///|
test "local images use the caller's snapshot in both Markdown modes" {
  let lines : ReadOnlyArray[String] = [
    "![Review queue](shots/review.png) and ![Missing image](absent.png)", "", "`![Inert](shots/review.png)` <img src='raw.png'>",
  ]
  let image = href => {
    if href == "shots/review.png" {
      Some("data:image/png;base64,AAAA")
    } else {
      None
    }
  }
  for
    html in [
      render_md_preview(lines, "preview", image_source=image),
      render_md_structured(lines, "structured", image_source=image),
    ] {
    let view = html.render_to_string()
    assert_true(view.contains("alt=\"Review queue\""))
    assert_true(view.contains("data:image/png;base64,AAAA"))
    assert_true(view.contains("Missing image"))
    assert_eq(view.split("<img").count(), 2)
  }
}

///|
test "Markdown preview renders internal relative links via on_link callback" {
  let tokens = parse_md_inlines(
    "Open [Revenue](metrics/revenue.md) or [`sql`](../computations/rev.md) not [x](javascript:alert(1)).",
  )
  assert_true(
    tokens
    .iter()
    .any(t => t is InternalLink(label="Revenue", href="metrics/revenue.md")),
  )
  assert_true(
    tokens
    .iter()
    .any(t => t is InternalLink(label="`sql`", href="../computations/rev.md")),
  )
  assert_false(tokens.iter().any(t => t is InternalLink(label="x", ..)))
  let html = render_md_preview(
    ["* [Revenue](metrics/revenue.md) - Headline number."],
    "kb-test",
    on_link=href => {
      if href == "metrics/revenue.md" {
        Some(@cmd.none)
      } else {
        None
      }
    },
  ).render_to_string()
  assert_true(html.contains("mc-md-link-btn"))
  assert_true(html.contains("Revenue"))
}

///|
test "shared UI primitives render cleanly including Moonrockz vector fallback" {
  assert_eq(grade_badge_class("A"), "mc-grade mc-grade-good")
  assert_eq(grade_badge_class("C"), "mc-grade mc-grade-warn")
  assert_eq(grade_badge_class("F"), "mc-grade mc-grade-bad")
  let _ = brand_emblem_view(DefaultMoonrockz(None))
  let _ = brand_emblem_view(
    DefaultMoonrockz(Some("data:image/png;base64,AA==")),
  )
  let _ = brand_header_button(
    title="Mission Control",
    emblem=DefaultMoonrockz(None),
    on_click=@cmd.none,
  )
  let _ = status_notice_card("Loading", "Please wait")
  let _ = shortcut_kbd("⌘K")
}
