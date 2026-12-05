// Tests for the unified code viewer tokenizer bridge (`moonbitlang/editor` +
// `bobzhang/codemirror-lang`) and Mermaid scanner.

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
test "line tokenizer bridge covers YAML, XML, Turtle, JSON-LD, Markdown, TOML, and Shell without gaps" {
  let samples : Array[(CodeLanguage, String)] = [
    (Yaml, "workflow:\n  preset: \"openspec\"\n  floor: 90"),
    (Xml, "<definitions id=\"wf\"><process id=\"p1\" /></definitions>"),
    (Turtle, "@prefix skos: <http://www.w3.org/2004/02/skos/core#> ."),
    (JsonLd, "{\n  \"@type\": \"skos:Concept\",\n  \"count\": 3\n}"),
    (Markdown, "# Heading\n\n- **WHEN** ready\n- **THEN** `ok`"),
    (Toml, "[workspace.mounts.shared]\nkind = \"folder\"\npath = \"docs\""),
    (Shell, "git worktree add ../payments-feature -b feature/my-work"),
    (Mermaid, "stateDiagram-v2\n  [*] --> Explore"),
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
test "code language labels and studio format mapping" {
  assert_eq(CodeLanguage::of_studio_format(Mermaid), Mermaid)
  assert_eq(CodeLanguage::of_studio_format(BpmnXml), BpmnXml)
  assert_eq(CodeLanguage::of_studio_format(ArtifactYaml), Yaml)
  assert_eq(CodeLanguage::BpmnXml.label(), "BPMN XML")
  assert_eq(CodeLanguage::Xml.label(), "XML")
  assert_eq(CodeLanguage::Turtle.label(), "Turtle")
  assert_eq(CodeLanguage::JsonLd.label(), "JSON-LD")
}

///|
test "WordWrap round-trips storage values and defaults safely" {
  assert_eq(WordWrap::default(), NoWrap)
  for state in [WordWrap::NoWrap, Wrap] {
    assert_eq(WordWrap::of_stored(state.stored()), state)
    assert_eq(state.other().other(), state)
  }
  assert_eq(WordWrap::of_stored("on"), Wrap)
  assert_eq(WordWrap::of_stored("off"), NoWrap)
  for invalid in ["", "true", "ON", "wrap", "garbage"] {
    assert_eq(WordWrap::of_stored(invalid), NoWrap)
  }
  assert_false(WordWrap::NoWrap.is_wrapped())
  assert_true(WordWrap::Wrap.is_wrapped())
  assert_eq(WordWrap::NoWrap.label(), "Off")
  assert_eq(WordWrap::Wrap.label(), "Wrap")
}

///|
test "WordWrapToggled and WordWrapChosen update model and persist changes" {
  let view = TestView()
  assert_eq(view.model.word_wrap, NoWrap)
  view.send(WordWrapToggled)
  assert_eq(view.model.word_wrap, Wrap)
  assert_eq(view.page, [StoreWordWrap(Wrap)])
  view.page.clear()
  // Choosing the already-active state is a no-op with no storage effect.
  view.send(WordWrapChosen(Wrap))
  assert_eq(view.model.word_wrap, Wrap)
  assert_eq(view.page, [])
  view.send(WordWrapChosen(NoWrap))
  assert_eq(view.model.word_wrap, NoWrap)
  assert_eq(view.page, [StoreWordWrap(NoWrap)])
}
