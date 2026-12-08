// Tests of the marks of Structured and Preview (UI-4 of the change
// `rename-notes-to-comments`): the block of a thread, its highlight or pin, and
// the HTML of both.

///|
fn prose_mark(
  id : String,
  line : Int32,
  quote : String,
  selected~ : Bool = false,
) -> ProseMark {
  { id: SourceMarkId(id), line, quote, selected, }
}

///|
fn prose_marks(marks : ReadOnlyArray[ProseMark]) -> ProseMarks {
  { marks, on_click: _ => @cmd.none, }
}

///|
/// The marks of the first block of `lines`.
fn first_block_marks(
  lines : ReadOnlyArray[String],
  marks : ReadOnlyArray[ProseMark],
) -> BlockMarks {
  let block = parse_md_blocks(lines)[0]
  place_block_marks(block.block, block.span, marks)
}

///|
fn preview_html(
  lines : ReadOnlyArray[String],
  marks : ReadOnlyArray[ProseMark],
) -> String {
  render_md_preview(lines, "doc", marks=prose_marks(marks)).render_to_string()
}

///|
test "each block has the lines that it was parsed from" {
  let lines : ReadOnlyArray[String] = [
    "# Doc", "", "Some text", "on two lines.", "", "- one", "  more", "- two", "",
    "```mermaid", "graph TD", "```", "| a | b |", "|---|---|", "| 1 | 2 |",
  ]
  assert_eq(md_block_spans(lines), [
    { first: 0, last: 0, },
    { first: 2, last: 3, },
    { first: 5, last: 7, },
    { first: 9, last: 11, },
    { first: 12, last: 14, },
  ])
  // A section has the line of its title, and the first section has none.
  let sections = split_md_sections(["Intro.", "", "## Goals", "Fast."])
  assert_eq(sections.iter().map(section => section.title_line).collect(), [
    None,
    Some(2),
  ])
}

///|
test "a quote with inline Markdown is highlighted by its plain text" {
  let lines : ReadOnlyArray[String] = ["Ana adds `commenting` to the plan."]
  let marks = first_block_marks(lines, [prose_mark("t1", 0, "`commenting`")])
  assert_eq(marks.pinned.length(), 0)
  guard marks.highlights is [h] else { fail("no highlight") }
  assert_eq((h.unit, h.start, h.end), (0, 9, 19))
  let html = preview_html(lines, [prose_mark("t1", 0, "`commenting`")])
  assert_true(
    html.contains("<code class=\"mc-md-code\"><mark data-mark-id=\"t1\""),
  )
  assert_true(html.contains("data-mark-id=\"t1\""))
  assert_true(html.contains("role=\"button\""))
  assert_false(html.contains("mc-prose-pin"))
}

///|
test "a match across inline elements has one mark for each text piece" {
  let lines : ReadOnlyArray[String] = [
    "Margins reach the **full COGS** target.",
  ]
  let quote = "reach the **full COGS**"
  let html = preview_html(lines, [prose_mark("t1", 0, quote)])
  assert_eq(count_of(html, "data-mark-id=\"t1\""), 2)
  // Only the first piece is a stop of the Tab key.
  assert_eq(count_of(html, "role=\"button\""), 1)
  assert_true(html.contains("<strong><mark"))
}

///|
test "a quote across two list items gets a pin" {
  let lines : ReadOnlyArray[String] = ["- alpha one", "- bravo two"]
  let mark = prose_mark("t1", 0, "one\n- bravo")
  let marks = first_block_marks(lines, [mark])
  assert_eq(marks.highlights.length(), 0)
  assert_eq(marks.pinned, [mark])
  let html = preview_html(lines, [mark])
  assert_true(html.contains("class=\"mc-prose-pinned\""))
  assert_true(html.contains("aria-label=\"Show the comment on this part\""))
  assert_false(html.contains("<mark"))
}

///|
test "two equal quotes in one block give a pin" {
  let lines : ReadOnlyArray[String] = ["Keep the plan and the plan only."]
  let marks = first_block_marks(lines, [prose_mark("t1", 0, "the plan")])
  assert_eq(marks.highlights.length(), 0)
  assert_eq(marks.pinned.length(), 1)
}

///|
test "a highlight that overlaps an earlier highlight becomes a pin" {
  let lines : ReadOnlyArray[String] = [
    "The floor SHALL be at least 80 percent.",
  ]
  let first = prose_mark("t1", 0, "SHALL be at least")
  let second = prose_mark("t2", 0, "at least 80")
  let marks = first_block_marks(lines, [first, second])
  assert_eq(marks.highlights.map(h => h.id.as_str()), ["t1"])
  assert_eq(marks.pinned, [second])
}

///|
test "a pin counts the threads of its block with no highlight and shows the first" {
  let lines : ReadOnlyArray[String] = [
    "- alpha one", "- bravo two", "- charlie",
  ]
  let html = preview_html(lines, [
    prose_mark("t1", 1, "one\n- bravo"),
    prose_mark("t2", 2, "charlie", selected=true),
    prose_mark("t3", 0, "two\n- charlie"),
  ])
  // `charlie` has a highlight. The two others share one pin.
  assert_true(html.contains("aria-label=\"Show the 2 comments on this part\""))
  assert_eq(count_of(html, "mc-prose-pin\""), 1)
  assert_true(html.contains("data-mark-id=\"t1\" data-selected=\"false\""))
  assert_true(html.contains("class=\"mc-source-mark\">charlie</mark>"))
  assert_true(html.contains("data-mark-id=\"t2\" data-selected=\"true\""))
}

///|
test "a quote in a section title gets a pin on the card title" {
  let lines : ReadOnlyArray[String] = ["# Doc", "", "## Purpose", "Calm shell."]
  let html = render_md_section_cards(
      split_md_sections(lines),
      "doc",
      marks=prose_marks([prose_mark("t1", 2, "Purpose")]),
    )
    .map(card => card.render_to_string())
    .join("")
  guard html.find("mc-struct-heading-tools") is Some(tools) else {
    fail("no tools of the title")
  }
  guard html.find("mc-prose-pin") is Some(pin) else { fail("no pin") }
  guard html.find("mc-struct-body") is Some(body) else { fail("no body") }
  assert_true(tools < pin && pin < body)
  assert_false(html.contains("<mark"))
}

///|
test "a thread on the title of the document or in an EARS requirement gets no mark" {
  let content = "# Shell\n\n## Purpose\nCalm.\n\n## Requirements\n\n### Requirement: Switch\nThe UI SHALL switch.\n"
  let doc = @text.document_text(content)
  let marks = prose_marks([
    prose_mark("t1", 0, "Shell"),
    prose_mark("t2", 8, "SHALL switch"),
  ])
  let subject = @view.Subject::Unbound(
    at=@resource.Location::InWorkspace(
      @resource.WorkspacePath("openspec/specs/app/shell/spec.md"),
    ),
  )
  let fp = @text.fingerprint(doc)
  let outline = @view.Outline::from_drafts(text_length=doc.length(), drafts=[
    @view.PartDraft(
      kind=Section(level=1),
      title="Shell",
      selector=TextSpan(@text.TextRange(start=0, end=doc.length())),
      parts=[
        @view.PartDraft(
          kind=Section(level=2),
          title="Purpose",
          selector=TextSpan(@text.TextRange(start=9, end=27)),
        ),
        @view.PartDraft(
          kind=Section(level=2),
          title="Requirements",
          selector=TextSpan(@text.TextRange(start=27, end=doc.length())),
          parts=[
            @view.PartDraft(
              kind=Section(level=3),
              title="Requirement: Switch",
              selector=TextSpan(@text.TextRange(start=44, end=doc.length())),
            ),
          ],
        ),
      ],
    ),
  ])
  let req_key = @view.PartKey("0.1.0")
  let cls = @view.Classification::empty(
      subject~,
      fingerprint=fp,
      outline=outline.digest(),
    )
    .with_fact(
      @view.Fact(
        target=@view.Target::Part(req_key),
        key=@view.FactKey::type_key(),
        value="Requirement",
      ),
      BuiltIn,
    )
    .with_fact(
      @view.Fact(
        target=@view.Target::Part(req_key),
        key=@view.FactKey("name"),
        value="Switch",
      ),
      BuiltIn,
    )
  let view = @view.ResourceView(
    subject~,
    fingerprint=fp,
    outline~,
    classification=cls,
  )
  let sections : Array[MdSection] = []
  for card in build_structured_cards(doc, view, include_requirements=true) {
    if card is SectionCard(s) {
      sections.push(s)
    }
  }
  let html = render_md_section_cards(
      ReadOnlyArray::from_array(sections[:]),
      "spec",
      marks~,
    )
    .map(card => card.render_to_string())
    .join("")
  assert_true(html.contains("Calm."))
  assert_false(html.contains("data-mark-id"))
  // Preview skips the title of the document too.
  assert_false(
    preview_html(["# Shell", "", "Calm."], [prose_mark("t1", 0, "Shell")]).contains(
      "data-mark-id",
    ),
  )
}

///|
test "a view with no marks renders as before" {
  let lines : ReadOnlyArray[String] = [
    "Ana adds `commenting` and [the `guide`](docs/guide.md).",
  ]
  assert_eq(
    render_md_preview(lines, "doc", marks=prose_marks([])).render_to_string(),
    render_md_preview(lines, "doc").render_to_string(),
  )
  assert_true(
    render_md_preview(lines, "doc")
    .render_to_string()
    .contains("<code class=\"mc-md-code\">commenting</code>"),
  )
}
