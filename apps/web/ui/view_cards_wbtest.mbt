// Unit tests for section cards from parts, tags, Overview runs, underlined
// headings, empty ranges, Scheme selectors, and marks/pins (Tasks 8.2, 8.4).

///|
fn ui_test_subject(path : String) -> @view.Subject raise {
  @view.Subject::Unbound(
    at=@resource.Location::InWorkspace(@resource.WorkspacePath(path)),
  )
}

///|
fn make_ui_view(
  path : String,
  content : String,
  drafts : Array[@view.PartDraft],
  facts~ : Array[(@view.Fact, @view.FactOrigin)] = [],
) -> (@text.DocumentText, @view.ResourceView) raise {
  let doc = @text.document_text(content)
  let subject = ui_test_subject(path)
  let fp = @text.fingerprint(doc)
  let outline = @view.Outline::from_drafts(
    text_length=doc.length(),
    drafts=drafts[:],
  )
  let mut cls = @view.Classification::empty(
    subject~,
    fingerprint=fp,
    outline=outline.digest(),
  )
  for pair in facts {
    cls = cls.with_fact(pair.0, pair.1)
  }
  let view = @view.ResourceView(
    subject~,
    fingerprint=fp,
    outline~,
    classification=cls,
  )
  (doc, view)
}

///|
test "section_cards_from_view matches split_md_sections on title+sections, no title, frontmatter, empty section, thematic break, and two paragraphs" {
  // 1. Title + two sections
  let t1 = "# Guide\n\n## Alpha\n\nFirst body.\n\n## Beta\n\nSecond body.\n"
  let (d1, v1) = make_ui_view("docs/g.md", t1, [
    @view.PartDraft(
      kind=Section(level=1),
      title="Guide",
      selector=TextSpan(@text.TextRange(start=0, end=t1.length())),
      parts=[
        @view.PartDraft(
          kind=Section(level=2),
          title="Alpha",
          selector=TextSpan(@text.TextRange(start=9, end=32)),
        ),
        @view.PartDraft(
          kind=Section(level=2),
          title="Beta",
          selector=TextSpan(@text.TextRange(start=32, end=t1.length())),
        ),
      ],
    ),
  ])
  let c1 = section_cards_from_view(d1, v1)
  let s1 = split_md_sections(ReadOnlyArray::from_array(d1.lines()))
  assert_eq(
    c1.map(c => (c.title(), c.block_spans())),
    s1.map(s => (s.title(), s.block_spans())),
  )
  assert_eq(c1.map(c => c.card_id()), [Some("part-0.0"), Some("part-0.1")])

  // 2. No title
  let t2 = "## Alpha\n\nBody A.\n\n## Beta\n\nBody B.\n"
  let (d2, v2) = make_ui_view("docs/notitle.md", t2, [
    @view.PartDraft(
      kind=Section(level=2),
      title="Alpha",
      selector=TextSpan(@text.TextRange(start=0, end=19)),
    ),
    @view.PartDraft(
      kind=Section(level=2),
      title="Beta",
      selector=TextSpan(@text.TextRange(start=19, end=t2.length())),
    ),
  ])
  let c2 = section_cards_from_view(d2, v2)
  let s2 = split_md_sections(ReadOnlyArray::from_array(d2.lines()))
  assert_eq(c2.map(c => c.title()), s2.map(s => s.title()))

  // 3. Frontmatter + intro paragraph + two sections
  let t3 = "---\ntype: Guide\ntitle: G\n---\nIntro.\n\n## Alpha\n\nBody A.\n\n## Beta\n\nBody B.\n"
  let fm_body = "Intro.\n\n## Alpha\n\nBody A.\n\n## Beta\n\nBody B.\n"
  let alpha_off = t3.find("## Alpha").unwrap()
  let beta_off = t3.find("## Beta").unwrap()
  let (d3, v3) = make_ui_view("docs/fm.md", t3, [
    @view.PartDraft(
      kind=Paragraph,
      selector=TextSpan(@text.TextRange(start=27, end=33)),
    ),
    @view.PartDraft(
      kind=Section(level=2),
      title="Alpha",
      selector=TextSpan(@text.TextRange(start=alpha_off, end=beta_off)),
    ),
    @view.PartDraft(
      kind=Section(level=2),
      title="Beta",
      selector=TextSpan(@text.TextRange(start=beta_off, end=t3.length())),
    ),
  ])
  let c3 = section_cards_from_view(d3, v3)
  let s3 = split_md_sections(
    ReadOnlyArray::from_array(@text.document_text(fm_body).lines()),
  )
  assert_eq(c3.map(c => c.title()), s3.map(s => s.title()))
  assert_eq(c3[0].card_id(), Some("overview-0"))
  assert_eq(c3[0].block_spans(), [{ first: 4, last: 4, }])

  // 4. Empty level-2 section at end -> omitted
  let t4 = "## Filled\n\nText.\n\n## Open items\n"
  let open_off = t4.find("## Open items").unwrap()
  let (d4, v4) = make_ui_view("docs/empty.md", t4, [
    @view.PartDraft(
      kind=Section(level=2),
      title="Filled",
      selector=TextSpan(@text.TextRange(start=0, end=open_off)),
    ),
    @view.PartDraft(
      kind=Section(level=2),
      title="Open items",
      selector=TextSpan(@text.TextRange(start=open_off, end=t4.length())),
    ),
  ])
  let c4 = section_cards_from_view(d4, v4)
  assert_eq(c4.map(c => c.title()), ["Filled"])
  assert_eq(c4.length(), 1)

  // 5. Single line `***` -> one Overview card with add-comment control
  let t5 = "***\n"
  let (d5, v5) = make_ui_view("docs/hr.md", t5, [])
  let c5 = section_cards_from_view(d5, v5)
  assert_eq(c5.length(), 1)
  assert_eq(c5[0].title(), "Overview")
  assert_eq(c5[0].card_id(), Some("overview-0"))

  // 6. Two paragraphs with no heading -> one Overview card (one composer)
  let t6 = "First.\n\nSecond.\n"
  let (d6, v6) = make_ui_view("docs/paras.md", t6, [
    @view.PartDraft(
      kind=Paragraph,
      selector=TextSpan(@text.TextRange(start=0, end=6)),
    ),
    @view.PartDraft(
      kind=Paragraph,
      selector=TextSpan(@text.TextRange(start=8, end=15)),
    ),
  ])
  let c6 = section_cards_from_view(d6, v6)
  assert_eq(c6.length(), 1)
  assert_eq(c6[0].title(), "Overview")
  assert_eq(c6[0].card_id(), Some("overview-0"))
  assert_eq(c6[0].block_spans().length(), 2)
}

///|
test "underlined Purpose heading yields Purpose card with tag; tags support unknown types, bundle origins, and deduplicate multi-origin types" {
  let content = "Purpose\n-------\n\nGoals.\n\n## Step 1\n\nDo it.\n\n## ADDED Requirements\n\nBody.\n"
  let step_off = content.find("## Step 1").unwrap()
  let delta_off = content.find("## ADDED").unwrap()
  let type_key = @view.FactKey::type_key()
  let team_x = @view.FactOrigin::BundleLayer(@view.LayerLabel("team-x"))
  let (doc, view) = make_ui_view(
    "docs/guide.md",
    content,
    [
      @view.PartDraft(
        kind=Section(level=2),
        title="Purpose",
        selector=TextSpan(@text.TextRange(start=0, end=step_off)),
      ),
      @view.PartDraft(
        kind=Section(level=2),
        title="Step 1",
        selector=TextSpan(@text.TextRange(start=step_off, end=delta_off)),
      ),
      @view.PartDraft(
        kind=Section(level=2),
        title="ADDED Requirements",
        selector=TextSpan(
          @text.TextRange(start=delta_off, end=content.length()),
        ),
      ),
    ],
    facts=[
      (
        @view.Fact(
          target=@view.Target::Part(@view.PartKey("0")),
          key=type_key,
          value="Purpose",
        ),
        BuiltIn,
      ),
      // Bundle-only unknown type AND two origins for Step -> deduplicated into one tag!
      (
        @view.Fact(
          target=@view.Target::Part(@view.PartKey("1")),
          key=type_key,
          value="Step",
        ),
        team_x,
      ),
      (
        @view.Fact(
          target=@view.Target::Part(@view.PartKey("1")),
          key=type_key,
          value="Step",
        ),
        PolicyRoot,
      ),
      (
        @view.Fact(
          target=@view.Target::Part(@view.PartKey("1")),
          key=type_key,
          value="BundleOnly",
        ),
        team_x,
      ),
      (
        @view.Fact(
          target=@view.Target::Part(@view.PartKey("2")),
          key=type_key,
          value="Delta Section",
        ),
        BuiltIn,
      ),
    ],
  )
  let cards = section_cards_from_view(doc, view)
  assert_eq(cards.length(), 3)
  assert_eq(cards[0].title(), "Purpose")
  assert_eq(cards[0].tags(), ["Purpose"])
  assert_eq(cards[0].block_spans(), [{ first: 3, last: 3, }])
  assert_eq(cards[1].title(), "Step 1")
  assert_eq(cards[1].tags(), ["Step", "BundleOnly"])
  assert_eq(cards[2].title(), "ADDED Requirements")
  assert_eq(cards[2].tags(), ["Delta Section"])
  let html = render_md_section_cards(cards, "kb")
    .map(h => h.render_to_string())
    .join("")
  assert_true(html.contains("Purpose"))
  assert_false(html.contains("PURPOSE"))
  assert_false(html.contains("mc-struct-section purpose"))
  assert_true(html.contains("Delta Section"))
}

///|
test "part_line_span handles empty text span and returns None for Scheme selector" {
  let doc = @text.document_text("abc\ndef\n")
  let outline = @view.Outline::from_drafts(text_length=doc.length(), drafts=[
    @view.PartDraft(
      kind=Paragraph,
      selector=TextSpan(@text.TextRange(start=5, end=5)),
    ),
    @view.PartDraft(
      kind=Custom("cell"),
      selector=Scheme(@view.SelectorScheme("x-cell"), "A1"),
    ),
  ])
  let parts = outline.all_parts()
  assert_eq(part_line_span(doc, parts[0]), Some({ first: 1, last: 1, }))
  assert_eq(part_line_span(doc, parts[1]), None)
}

///|
test "RequirementChange reads the three values of the requirement-change fact" {
  assert_eq(RequirementChange::fact_key().as_str(), "requirement-change")
  assert_eq(RequirementChange::of_fact_value("added"), Some(Added))
  assert_eq(RequirementChange::of_fact_value("modified"), Some(Modified))
  assert_eq(RequirementChange::of_fact_value("removed"), Some(Removed))
  // The fact has no value for a rename, and the values are in lower case.
  assert_eq(RequirementChange::of_fact_value("renamed"), None)
  assert_eq(RequirementChange::of_fact_value("ADDED"), None)
  assert_eq(
    [Added, Modified, Removed].map((c : RequirementChange) => {
      (c.label(), c.css_class())
    }),
    [
      ("Added", "change-added"),
      ("Modified", "change-modified"),
      ("Removed", "change-removed"),
    ],
  )
}

///|
test "requirement card gets its change from the fact about its part, and not from its section" {
  let content = "# Gates\n\n## REMOVED Requirements\n\n### Requirement: Score floor\nThe gate SHALL fail.\n\n### Requirement: Grade bands\nThe gate SHALL grade.\n"
  let sec = content.find("## REMOVED").unwrap()
  let first = content.find("### Requirement: Score").unwrap()
  let second = content.find("### Requirement: Grade").unwrap()
  let len = content.length()
  let type_key = @view.FactKey::type_key()
  let name_key = @view.FactKey("name")
  let part = (key : String) => @view.Target::Part(@view.PartKey(key))
  let team_x = @view.FactOrigin::BundleLayer(@view.LayerLabel("team-x"))
  let (doc, view) = make_ui_view(
    "openspec/changes/c/specs/app/gates/spec.md",
    content,
    [
      @view.PartDraft(
        kind=Section(level=1),
        title="Gates",
        selector=TextSpan(@text.TextRange(start=0, end=len)),
        parts=[
          @view.PartDraft(
            kind=Section(level=2),
            title="REMOVED Requirements",
            selector=TextSpan(@text.TextRange(start=sec, end=len)),
            parts=[
              @view.PartDraft(
                kind=Section(level=3),
                title="Requirement: Score floor",
                selector=TextSpan(@text.TextRange(start=first, end=second)),
              ),
              @view.PartDraft(
                kind=Section(level=3),
                title="Requirement: Grade bands",
                selector=TextSpan(@text.TextRange(start=second, end=len)),
              ),
            ],
          ),
        ],
      ),
    ],
    facts=[
      (
        @view.Fact(target=part("0.0"), key=type_key, value="Delta Section"),
        BuiltIn,
      ),
      (
        @view.Fact(
          target=part("0.0"),
          key=@view.FactKey("operation"),
          value="REMOVED",
        ),
        BuiltIn,
      ),
      (
        @view.Fact(target=part("0.0.0"), key=type_key, value="Requirement"),
        BuiltIn,
      ),
      (
        @view.Fact(target=part("0.0.0"), key=name_key, value="Score floor"),
        BuiltIn,
      ),
      (
        @view.Fact(
          target=part("0.0.0"),
          key=RequirementChange::fact_key(),
          value="removed",
        ),
        BuiltIn,
      ),
      (
        @view.Fact(target=part("0.0.1"), key=type_key, value="Requirement"),
        BuiltIn,
      ),
      (
        @view.Fact(target=part("0.0.1"), key=name_key, value="Grade bands"),
        BuiltIn,
      ),
      // The built-in origin does not trust the layer of a bundle.
      (
        @view.Fact(
          target=part("0.0.1"),
          key=RequirementChange::fact_key(),
          value="removed",
        ),
        team_x,
      ),
    ],
  )
  let changes : Array[(String, RequirementChange?)] = []
  for card in build_structured_cards(doc, view, include_requirements=true) {
    if card is RequirementCard(name~, change~, ..) {
      changes.push((name, change))
    }
  }
  assert_eq(changes, [("Score floor", Some(Removed)), ("Grade bands", None)])
}

///|
test "a diagram keeps its zoom when the view of its document comes" {
  let diagram = "```mermaid\nflowchart LR\n  A --> B\n```\n"
  let text = "---\ntype: Guide\n---\nIntro.\n\n## Alpha\n\nBody.\n\n\{diagram}\n## Beta\n\n\{diagram}\nBody.\n\n\{diagram}"
  let alpha = text.find("## Alpha").unwrap()
  let beta = text.find("## Beta").unwrap()
  let intro = text.find("Intro.").unwrap()
  let (doc, view) = make_ui_view("docs/diagrams.md", text, [
    @view.PartDraft(
      kind=Paragraph,
      selector=TextSpan(@text.TextRange(start=intro, end=intro + 6)),
    ),
    @view.PartDraft(
      kind=Section(level=2),
      title="Alpha",
      selector=TextSpan(@text.TextRange(start=alpha, end=beta)),
    ),
    @view.PartDraft(
      kind=Section(level=2),
      title="Beta",
      selector=TextSpan(@text.TextRange(start=beta, end=text.length())),
    ),
  ])
  let asked : Ref[Array[String]] = Ref([])
  let zoom = (id : String) => {
    asked.val.push(id)
    @diagrams.DiagramZoom::Fit
  }
  // Before the view comes, one call renders all sections of the document.
  let reading = analyze_markdown(
    doc_key="docs/diagrams.md",
    lines=ReadOnlyArray::from_array(doc.lines()),
    doc_title="Diagrams",
    has_frontmatter=true,
  )
  ignore(render_md_section_cards(reading.sections(), "doc", diagram_zoom=zoom))
  let before = asked.val
  asked.val = []
  // With the view, each section has a call of its own.
  for index, card in section_cards_from_view(doc, view) {
    ignore(
      render_md_section_cards(
        [card],
        "doc-sec-\{index}",
        diagram_prefix="doc",
        diagram_zoom=zoom,
      ),
    )
  }
  assert_eq(asked.val, before)
  assert_eq(before, ["doc-diag-line-9", "doc-diag-line-16", "doc-diag-line-23"])
}
