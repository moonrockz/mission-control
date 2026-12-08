///|
fn span_of(part : @view.Part) -> (Int32, Int32) {
  match part.selector() {
    TextSpan(r) => (r.start(), r.end())
    Scheme(_, _) => abort("expected TextSpan")
  }
}

///|
test "worked example from design.md STR-2 matches exact keys, kinds, titles, and ranges" {
  let source =
    #|# Spec Delta
    #|
    #|## ADDED Requirements
    #|
    #|### Requirement: Score floor
    #|WHEN a score is below the floor, the gate SHALL fail.
    #|
    #|#### Scenario: Low score
    #|- **WHEN** a score is 80 and the floor is 95
    #|- **THEN** the gate fails
    #|
  let text = @text.document_text(source)
  let provider = @markdown.MarkdownProvider()
  let outline = provider.outline(text)
  let summary = outline
    .all_parts()
    .map(p => (p.key().as_str(), p.kind(), p.title(), span_of(p)))
  @expect.expect_all(s => {
    s.expect(text.length()).to_equal(217)
    s
    .expect(summary)
    .to_equal([
      ("0", Section(level=1), Some("Spec Delta"), (0, 217)),
      ("0.0", Section(level=2), Some("ADDED Requirements"), (14, 217)),
      ("0.0.0", Section(level=3), Some("Requirement: Score floor"), (37, 217)),
      ("0.0.0.0", Paragraph, None, (66, 119)),
      ("0.0.0.1", Section(level=4), Some("Scenario: Low score"), (121, 217)),
      ("0.0.0.1.0", List, None, (146, 216)),
      ("0.0.0.1.0.0", ListItem, None, (148, 190)),
      ("0.0.0.1.0.0.0", Paragraph, None, (148, 190)),
      ("0.0.0.1.0.1", ListItem, None, (193, 216)),
      ("0.0.0.1.0.1.0", Paragraph, None, (193, 216)),
    ])
  })
}

///|
test "headings inside block quotes and list items are Heading parts, not sections" {
  let quote_text = @text.document_text(
    "> preface\n>\n> ## Quoted\n> body\n\noutside",
  )
  let provider = @markdown.MarkdownProvider()
  let q_outline = provider.outline(quote_text)
  let q_summary = q_outline
    .all_parts()
    .map(p => (p.key().as_str(), p.kind(), p.title()))
  @expect.expect(q_summary).to_equal([
    ("0", Quote, None),
    ("0.0", Paragraph, None),
    ("0.1", Heading(level=2), None),
    ("0.2", Paragraph, None),
    ("1", Paragraph, None),
  ])

  let list_text = @text.document_text("- item\n\n  ## In item\n\n  text")
  let l_outline = provider.outline(list_text)
  let l_summary = l_outline
    .all_parts()
    .map(p => (p.key().as_str(), p.kind(), p.title()))
  @expect.expect_all(s => {
    s
    .expect(l_summary)
    .to_equal([
      ("0", List, None),
      ("0.0", ListItem, None),
      ("0.0.0", Paragraph, None),
      ("0.0.1", Heading(level=2), None),
      ("0.0.2", Paragraph, None),
    ])
    // List and list item ranges both extend through the end of "text".
    let list_end = span_of(l_outline.all_parts()[0]).1
    let item_end = span_of(l_outline.all_parts()[1]).1
    s.expect(list_end).to_equal(list_text.length())
    s.expect(item_end).to_equal(list_text.length())
  })
}

///|
test "tables, backticks in titles, thematic breaks, code block hashes, frontmatter, empty text, and CRLF" {
  let provider = @markdown.MarkdownProvider()

  // Table with strict=false becomes Table and not Paragraph.
  let table_doc = @text.document_text(
    "## Data\n\n| A | B |\n| --- | --- |\n| 1 | 2 |\n",
  )
  let t_parts = provider.outline(table_doc).all_parts().map(p => p.kind())
  @expect.expect(t_parts).to_equal([Section(level=2), Table])

  // Backticks preserved in heading title; setext heading title extracted.
  let heading_doc = @text.document_text(
    "### Requirement: `Score` floor\n\nPurpose\n-------\n\nBody.\n",
  )
  let h_outline = provider.outline(heading_doc)
  @expect.expect(h_outline.all_parts().map(p => (p.kind(), p.title()))).to_equal([
      (Section(level=3), Some("Requirement: `Score` floor")),
      (Section(level=2), Some("Purpose")),
      (Paragraph, None),
    ],
  )

  // Thematic break between two paragraphs has no part; section range holds it.
  let tb_doc = @text.document_text("## Sec\n\nFirst.\n\n***\n\nSecond.\n")
  let tb_outline = provider.outline(tb_doc)
  @expect.expect_all(s => {
    s
    .expect(tb_outline.all_parts().map(p => p.kind()))
    .to_equal([Section(level=2), Paragraph, Paragraph])
    s.expect(span_of(tb_outline.all_parts()[0])).to_equal((0, tb_doc.length()))
  })

  // Heading mark in fenced code block produces no section.
  let code_doc = @text.document_text(
    "## Purpose\n\n```rego\n# METADATA\npackage a\n```\n",
  )
  let c_outline = provider.outline(code_doc)
  @expect.expect(c_outline.all_parts().map(p => (p.kind(), p.title()))).to_equal([
      (Section(level=2), Some("Purpose")),
      (CodeBlock, None),
    ],
  )

  // Frontmatter only -> empty outline, no error; frontmatter + heading -> range counts frontmatter.
  let fm_only = @text.document_text("---\ntype: Guide\n---\n")
  let fm_doc = @text.document_text("---\ntype: Guide\n---\n# Title\n")
  let empty = @text.document_text("")
  @expect.expect_all(s => {
    s.expect(provider.outline(fm_only).is_empty()).to_equal(true)
    s.expect(provider.outline(empty).is_empty()).to_equal(true)
    let fm_parts = provider.outline(fm_doc).all_parts()
    s.expect(fm_parts.length()).to_equal(1)
    s.expect(span_of(fm_parts[0]).0).to_equal(20)
  })

  // CRLF normalization gives identical outline to LF.
  let lf = @text.document_text("## A\n\nHello world.\n")
  let crlf = @text.document_text("\u{FEFF}## A\r\n\r\nHello world.\r\n")
  @expect.expect(provider.outline(crlf)).to_equal(provider.outline(lf))

  // Broken frontmatter raises typed StructureError naming frontmatter and position.
  let broken = @text.document_text("---\ntitle: [unterminated\n---\n# Hi\n")
  let res : Result[@view.Outline, @view.StructureError] = Ok(
    provider.outline(broken),
  ) catch {
    e => Err(e)
  }
  match res {
    Err(ParseFailed(media_type~, message~)) =>
      @expect.expect_all(s => {
        s.expect(media_type).to_equal(@view.MediaType::markdown())
        s.expect(message.contains("frontmatter")).to_equal(true)
      })
    _ => fail("expected ParseFailed for invalid frontmatter")
  }
}
