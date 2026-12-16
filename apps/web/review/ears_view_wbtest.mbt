// Unit tests for fact-driven Review requirement cards, EARS highlights,
// scenarios, clauses, and OSP-2 / TRUST-1 rules (Task 8.3).

///|
fn review_test_subject(path : String) -> @view.Subject raise {
  @view.Subject::Unbound(
    at=@resource.Location::InWorkspace(@resource.WorkspacePath(path)),
  )
}

///|
/// The fact `requirement-change` about a part.
fn change_fact(part : String, value : String) -> @view.Fact raise {
  @view.Fact(
    target=@view.Target::Part(@view.PartKey(part)),
    key=@ui.RequirementChange::fact_key(),
    value~,
  )
}

///|
/// The text and the view of a requirements specification with the section
/// `MODIFIED Requirements` and the requirement `Score floor`, which has two
/// scenarios. The section has the facts `type: Delta Section` and
/// `operation: MODIFIED` with the built-in origin. `extra` gives more facts
/// with their origins. The part of the requirement has the key `0.0.0`.
fn score_floor_view(
  extra : Array[(@view.Fact, @view.FactOrigin)],
) -> (@text.DocumentText, @view.ResourceView) raise {
  let content = "# Gates\n\n## MODIFIED Requirements\n\n### Requirement: Score floor\nThe gate SHALL fail.\n\n#### Scenario: Low score\n- **WHEN** a score is 80\n- **THEN** the gate fails\n\n#### Scenario: High score\n- **WHEN** a score is 99\n- **THEN** the gate passes\n"
  let doc = @text.document_text(content)
  let len = doc.length()
  let sec = content.find("## MODIFIED").unwrap()
  let req = content.find("### Requirement").unwrap()
  let low = content.find("#### Scenario: Low").unwrap()
  let high = content.find("#### Scenario: High").unwrap()
  let subject = review_test_subject(
    "openspec/changes/add-status/specs/app/gates/spec.md",
  )
  let fp = @text.fingerprint(doc)
  let outline = @view.Outline::from_drafts(text_length=len, drafts=[
    @view.PartDraft(
      kind=Section(level=1),
      title="Gates",
      selector=TextSpan(@text.TextRange(start=0, end=len)),
      parts=[
        @view.PartDraft(
          kind=Section(level=2),
          title="MODIFIED Requirements",
          selector=TextSpan(@text.TextRange(start=sec, end=len)),
          parts=[
            @view.PartDraft(
              kind=Section(level=3),
              title="Requirement: Score floor",
              selector=TextSpan(@text.TextRange(start=req, end=len)),
              parts=[
                @view.PartDraft(
                  kind=Section(level=4),
                  title="Scenario: Low score",
                  selector=TextSpan(@text.TextRange(start=low, end=high)),
                ),
                @view.PartDraft(
                  kind=Section(level=4),
                  title="Scenario: High score",
                  selector=TextSpan(@text.TextRange(start=high, end=len)),
                ),
              ],
            ),
          ],
        ),
      ],
    ),
  ])
  let type_key = @view.FactKey::type_key()
  let name_key = @view.FactKey("name")
  let built_in : Array[(String, @view.FactKey, String)] = [
    ("0.0", type_key, "Delta Section"),
    ("0.0", @view.FactKey("operation"), "MODIFIED"),
    ("0.0.0", type_key, "Requirement"),
    ("0.0.0", name_key, "Score floor"),
    ("0.0.0.0", type_key, "Scenario"),
    ("0.0.0.0", name_key, "Low score"),
    ("0.0.0.1", type_key, "Scenario"),
    ("0.0.0.1", name_key, "High score"),
  ]
  let mut cls = @view.Classification::empty(
    subject~,
    fingerprint=fp,
    outline=outline.digest(),
  )
  for entry in built_in {
    let (part, key, value) = entry
    cls = cls.with_fact(
      @view.Fact(target=@view.Target::Part(@view.PartKey(part)), key~, value~),
      BuiltIn,
    )
  }
  for entry in extra {
    cls = cls.with_fact(entry.0, entry.1)
  }
  (
    doc,
    @view.ResourceView(subject~, fingerprint=fp, outline~, classification=cls),
  )
}

///|
/// The HTML of the requirement cards of a view. The card model gives the
/// change of each card, as it does for the Structured mode of Review.
fn requirement_cards_html(
  doc : @text.DocumentText,
  view : @view.ResourceView,
) -> String {
  let buf = StringBuilder()
  let mut idx = 0
  for card in @ui.build_structured_cards(doc, view, include_requirements=true) {
    if card is RequirementCard(part_key~, name~, change~) {
      buf.write_string(
        render_requirement_card_from_view(
          idx, part_key, name, change, doc, view,
        ).render_to_string(),
      )
      idx += 1
    }
  }
  buf.to_string()
}

///|
test "requirement card of a modified requirement has the badge Modified and two scenario cards" {
  let (doc, view) = score_floor_view([
    (change_fact("0.0.0", "modified"), BuiltIn),
  ])
  let reqs = extract_view_requirements(doc, view)
  assert_eq(reqs.map(r => (r.name, r.change, r.scenarios.length())), [
    ("Score floor", Some(@ui.RequirementChange::Modified), 2),
  ])
  let html = requirement_cards_html(doc, view)
  assert_true(html.contains("Score floor"))
  assert_true(html.contains("mc-spec-req change-modified"))
  assert_true(html.contains(">Modified<"))
  assert_true(html.contains("Verification scenarios (2)"))
  assert_true(html.contains("Low score"))
  assert_true(html.contains("High score"))
  // The badge has the neutral word, and not the heading word of the section.
  assert_false(html.contains("MODIFIED"))
}

///|
test "requirement card shows the badge of each requirement-change value" {
  let cases : Array[(String, @ui.RequirementChange, String, String)] = [
    ("added", Added, "change-added", ">Added<"),
    ("modified", Modified, "change-modified", ">Modified<"),
    ("removed", Removed, "change-removed", ">Removed<"),
  ]
  for entry in cases {
    let (value, change, css_class, badge) = entry
    let (doc, view) = score_floor_view([(change_fact("0.0.0", value), BuiltIn)])
    assert_eq(extract_view_requirements(doc, view)[0].change, Some(change))
    let html = requirement_cards_html(doc, view)
    assert_true(html.contains("mc-spec-req \{css_class}"))
    assert_true(html.contains(badge))
  }
  // A value that is not a change gives no badge.
  let (doc, view) = score_floor_view([
    (change_fact("0.0.0", "renamed"), BuiltIn),
  ])
  assert_eq(extract_view_requirements(doc, view)[0].change, None)
  assert_false(requirement_cards_html(doc, view).contains("change-"))
}

///|
test "requirement card without a requirement-change fact has no change badge" {
  // The section of the requirement has the facts of a delta section. The
  // card does not read the facts of the ancestors of its part.
  let (doc, view) = score_floor_view([])
  assert_eq(extract_view_requirements(doc, view).map(r => (r.name, r.change)), [
    ("Score floor", None),
  ])
  let cards = @ui.build_structured_cards(doc, view, include_requirements=true)
  assert_true(
    cards
    .iter()
    .any(c => c is RequirementCard(name="Score floor", change=None, ..)),
  )
  let html = requirement_cards_html(doc, view)
  assert_true(html.contains("Score floor"))
  assert_false(html.contains("change-"))
  assert_false(html.contains(">Modified<"))
  assert_false(html.contains("MODIFIED"))
}

///|
test "requirement-change fact from a pack of a bundle gives no change badge" {
  let team_x = @view.FactOrigin::BundleLayer(@view.LayerLabel("team-x"))
  let (doc, view) = score_floor_view([(change_fact("0.0.0", "removed"), team_x)])
  assert_eq(extract_view_requirements(doc, view).map(r => (r.name, r.change)), [
    ("Score floor", None),
  ])
  let html = requirement_cards_html(doc, view)
  assert_true(html.contains("Score floor"))
  assert_false(html.contains("change-"))
  assert_false(html.contains(">Removed<"))
}

///|
test "build_sentence_segments partitions sentence into plain and role spans" {
  let sent = @text.TextRange(start=66, end=119)
  let roles : Array[(@text.TextRange, String)] = [
    (@text.TextRange(start=66, end=97), "trigger"),
    (@text.TextRange(start=99, end=107), "system"),
    (@text.TextRange(start=108, end=113), "modal"),
    (@text.TextRange(start=114, end=119), "response"),
  ]
  let segs = build_sentence_segments(sent, roles[:])
  assert_eq(segs.length(), 7)
  assert_eq(segs[0], {
    range: @text.TextRange(start=66, end=97),
    role: Some("trigger"),
  })
  assert_eq(segs[1], { range: @text.TextRange(start=97, end=99), role: None, })
  assert_eq(segs[2], {
    range: @text.TextRange(start=99, end=107),
    role: Some("system"),
  })
  assert_eq(segs[3], { range: @text.TextRange(start=107, end=108), role: None, })
  assert_eq(segs[4], {
    range: @text.TextRange(start=108, end=113),
    role: Some("modal"),
  })
  assert_eq(segs[5], { range: @text.TextRange(start=113, end=114), role: None, })
  assert_eq(segs[6], {
    range: @text.TextRange(start=114, end=119),
    role: Some("response"),
  })
}

///|
test "requirement card renders Added badge, Event-driven badge, role highlights, scenarios, and problem marks from facts" {
  let content = "# Spec Delta\n\n## ADDED Requirements\n\n### Requirement: Score floor\nWHEN a score is below the floor, the gate SHALL fail. Score floors are good.\n\n#### Scenario: Low score\n- **WHEN** a score is 80 and the floor is 95\n- **THEN** the gate fails\n"
  let doc = @text.document_text(content)
  let subject = review_test_subject(
    "openspec/changes/add-thing/specs/app/gates/spec.md",
  )
  let fp = @text.fingerprint(doc)
  let len = doc.length()
  let outline = @view.Outline::from_drafts(text_length=len, drafts=[
    @view.PartDraft(
      kind=Section(level=1),
      title="Spec Delta",
      selector=TextSpan(@text.TextRange(start=0, end=len)),
      parts=[
        @view.PartDraft(
          kind=Section(level=2),
          title="ADDED Requirements",
          selector=TextSpan(@text.TextRange(start=14, end=len)),
          parts=[
            @view.PartDraft(
              kind=Section(level=3),
              title="Requirement: Score floor",
              selector=TextSpan(@text.TextRange(start=37, end=len)),
              parts=[
                @view.PartDraft(
                  kind=Paragraph,
                  selector=TextSpan(@text.TextRange(start=66, end=142)),
                ),
                @view.PartDraft(
                  kind=Section(level=4),
                  title="Scenario: Low score",
                  selector=TextSpan(@text.TextRange(start=144, end=len)),
                  parts=[
                    @view.PartDraft(
                      kind=List,
                      selector=TextSpan(@text.TextRange(start=169, end=len - 1)),
                      parts=[
                        @view.PartDraft(
                          kind=ListItem,
                          selector=TextSpan(@text.TextRange(start=171, end=213)),
                        ),
                        @view.PartDraft(
                          kind=ListItem,
                          selector=TextSpan(@text.TextRange(start=216, end=239)),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ],
    ),
  ])
  let type_key = @view.FactKey::type_key()
  let op_key = @view.FactKey("operation")
  let name_key = @view.FactKey("name")
  let pat_key = @view.FactKey("ears-pattern")
  let prob_key = @view.FactKey("ears-problem")
  let role_key = @view.FactKey("ears-role")
  let kw_key = @view.FactKey("keyword")
  let cr_key = @view.FactKey("clause-role")
  let delta_k = @view.PartKey("0.0")
  let req_k = @view.PartKey("0.0.0")
  let para_k = @view.PartKey("0.0.0.0")
  let scen_k = @view.PartKey("0.0.0.1")
  let when_k = @view.PartKey("0.0.0.1.0.0")
  let then_k = @view.PartKey("0.0.0.1.0.1")
  let cls = @view.Classification::empty(
      subject~,
      fingerprint=fp,
      outline=outline.digest(),
    )
    .with_fact(
      @view.Fact(
        target=@view.Target::Part(delta_k),
        key=type_key,
        value="Delta Section",
      ),
      BuiltIn,
    )
    .with_fact(
      @view.Fact(target=@view.Target::Part(delta_k), key=op_key, value="ADDED"),
      BuiltIn,
    )
    .with_fact(
      @view.Fact(
        target=@view.Target::Part(req_k),
        key=type_key,
        value="Requirement",
      ),
      BuiltIn,
    )
    .with_fact(
      @view.Fact(
        target=@view.Target::Part(req_k),
        key=name_key,
        value="Score floor",
      ),
      BuiltIn,
    )
    .with_fact(
      @view.Fact(
        target=@view.Target::Part(req_k),
        key=pat_key,
        value="event-driven",
      ),
      BuiltIn,
    )
    .with_fact(
      @view.Fact(
        target=Within(para_k, @text.TextRange(start=66, end=119)),
        key=pat_key,
        value="event-driven",
      ),
      BuiltIn,
    )
    .with_fact(
      @view.Fact(
        target=Within(para_k, @text.TextRange(start=66, end=97)),
        key=role_key,
        value="trigger",
      ),
      BuiltIn,
    )
    .with_fact(
      @view.Fact(
        target=Within(para_k, @text.TextRange(start=99, end=107)),
        key=role_key,
        value="system",
      ),
      BuiltIn,
    )
    .with_fact(
      @view.Fact(
        target=Within(para_k, @text.TextRange(start=108, end=113)),
        key=role_key,
        value="modal",
      ),
      BuiltIn,
    )
    .with_fact(
      @view.Fact(
        target=Within(para_k, @text.TextRange(start=114, end=119)),
        key=role_key,
        value="response",
      ),
      BuiltIn,
    )
    .with_fact(
      @view.Fact(
        target=Within(para_k, @text.TextRange(start=120, end=142)),
        key=prob_key,
        value="expected-system",
      ),
      BuiltIn,
    )
    .with_fact(
      @view.Fact(
        target=@view.Target::Part(scen_k),
        key=type_key,
        value="Scenario",
      ),
      BuiltIn,
    )
    .with_fact(
      @view.Fact(
        target=@view.Target::Part(scen_k),
        key=name_key,
        value="Low score",
      ),
      BuiltIn,
    )
    .with_fact(
      @view.Fact(
        target=@view.Target::Part(when_k),
        key=type_key,
        value="Clause",
      ),
      BuiltIn,
    )
    .with_fact(
      @view.Fact(target=@view.Target::Part(when_k), key=kw_key, value="WHEN"),
      BuiltIn,
    )
    .with_fact(
      @view.Fact(
        target=Within(when_k, @text.TextRange(start=180, end=213)),
        key=cr_key,
        value="text",
      ),
      BuiltIn,
    )
    .with_fact(
      @view.Fact(
        target=@view.Target::Part(then_k),
        key=type_key,
        value="Clause",
      ),
      BuiltIn,
    )
    .with_fact(
      @view.Fact(target=@view.Target::Part(then_k), key=kw_key, value="THEN"),
      BuiltIn,
    )
    .with_fact(
      @view.Fact(
        target=Within(then_k, @text.TextRange(start=225, end=239)),
        key=cr_key,
        value="text",
      ),
      BuiltIn,
    )
  let view = @view.ResourceView(
    subject~,
    fingerprint=fp,
    outline~,
    classification=cls,
  )
  let html = render_requirement_card_from_view(
    0,
    req_k,
    "Score floor",
    Some(Added),
    doc,
    view,
  ).render_to_string()
  assert_true(html.contains("data-card=\"part-0.0.0\""))
  assert_true(html.contains("mc-spec-req change-added"))
  assert_true(html.contains(">Added<"))
  assert_true(html.contains("Event-driven"))
  assert_true(html.contains("data-ears-role=\"trigger\""))
  assert_true(html.contains("WHEN a score is below the floor"))
  assert_true(html.contains("data-ears-problem=\"expected-system\""))
  assert_true(html.contains("Score floors are good."))
  assert_true(html.contains("Low score"))
  assert_true(html.contains("a score is 80 and the floor is 95"))
  assert_true(html.contains("the gate fails"))
  // The card of the one requirement has its pattern, so there is no count of it.
  let breakdown = render_ears_pattern_breakdown_from_view(view).render_to_string()
  assert_false(breakdown.contains("Event-driven"))
}

///|
test "bundle-layer Requirement fact produces a section card with tag Requirement and no requirement card" {
  let content = "# Doc\n\n## Notes\n\nSome notes.\n"
  let doc = @text.document_text(content)
  let subject = review_test_subject("docs/notes.md")
  let fp = @text.fingerprint(doc)
  let outline = @view.Outline::from_drafts(text_length=doc.length(), drafts=[
    @view.PartDraft(
      kind=Section(level=1),
      title="Doc",
      selector=TextSpan(@text.TextRange(start=0, end=doc.length())),
      parts=[
        @view.PartDraft(
          kind=Section(level=2),
          title="Notes",
          selector=TextSpan(@text.TextRange(start=7, end=doc.length())),
          parts=[
            @view.PartDraft(
              kind=Paragraph,
              selector=TextSpan(@text.TextRange(start=17, end=28)),
            ),
          ],
        ),
      ],
    ),
  ])
  let notes_k = @view.PartKey("0.0")
  let team_x = @view.FactOrigin::BundleLayer(@view.LayerLabel("team-x"))
  let cls = @view.Classification::empty(
      subject~,
      fingerprint=fp,
      outline=outline.digest(),
    )
    .with_fact(
      @view.Fact(
        target=@view.Target::Part(notes_k),
        key=@view.FactKey::type_key(),
        value="Requirement",
      ),
      team_x,
    )
    .with_fact(
      @view.Fact(
        target=@view.Target::Part(notes_k),
        key=@view.FactKey("name"),
        value="Notes",
      ),
      team_x,
    )
  let view = @view.ResourceView(
    subject~,
    fingerprint=fp,
    outline~,
    classification=cls,
  )
  assert_eq(extract_view_requirements(doc, view).length(), 0)
  let cards = @ui.build_structured_cards(doc, view, include_requirements=true)
  assert_eq(cards.length(), 1)
  match cards[0] {
    SectionCard(sec) => {
      assert_eq(sec.title(), "Notes")
      assert_eq(sec.tags(), ["Requirement"])
    }
    RequirementCard(..) =>
      fail("bundle-layer Requirement must not create a requirement card")
  }
}

///|
test "section with only requirements emits no section card; paragraph before first requirement emits section card before requirement card; unnamed requirement stays in section card" {
  // 1. Section with ONLY requirements -> no section card for ADDED Requirements.
  let only_reqs = "# Delta\n\n## ADDED Requirements\n\n### Requirement: Alpha\nThe gate SHALL pass.\n"
  let d1 = @text.document_text(only_reqs)
  let s1 = review_test_subject("openspec/changes/c/specs/a/spec.md")
  let fp1 = @text.fingerprint(d1)
  let o1 = @view.Outline::from_drafts(text_length=d1.length(), drafts=[
    @view.PartDraft(
      kind=Section(level=1),
      title="Delta",
      selector=TextSpan(@text.TextRange(start=0, end=d1.length())),
      parts=[
        @view.PartDraft(
          kind=Section(level=2),
          title="ADDED Requirements",
          selector=TextSpan(@text.TextRange(start=9, end=d1.length())),
          parts=[
            @view.PartDraft(
              kind=Section(level=3),
              title="Requirement: Alpha",
              selector=TextSpan(@text.TextRange(start=32, end=d1.length())),
            ),
          ],
        ),
      ],
    ),
  ])
  let type_key = @view.FactKey::type_key()
  let name_key = @view.FactKey("name")
  let op_key = @view.FactKey("operation")
  let c1 = @view.Classification::empty(
      subject=s1,
      fingerprint=fp1,
      outline=o1.digest(),
    )
    .with_fact(
      @view.Fact(
        target=@view.Target::Part(@view.PartKey("0.0")),
        key=type_key,
        value="Delta Section",
      ),
      BuiltIn,
    )
    .with_fact(
      @view.Fact(
        target=@view.Target::Part(@view.PartKey("0.0")),
        key=op_key,
        value="ADDED",
      ),
      BuiltIn,
    )
    .with_fact(
      @view.Fact(
        target=@view.Target::Part(@view.PartKey("0.0.0")),
        key=type_key,
        value="Requirement",
      ),
      BuiltIn,
    )
    .with_fact(
      @view.Fact(
        target=@view.Target::Part(@view.PartKey("0.0.0")),
        key=name_key,
        value="Alpha",
      ),
      BuiltIn,
    )
    .with_fact(change_fact("0.0.0", "added"), BuiltIn)
  let v1 = @view.ResourceView(
    subject=s1,
    fingerprint=fp1,
    outline=o1,
    classification=c1,
  )
  let cards1 = @ui.build_structured_cards(d1, v1, include_requirements=true)
  assert_eq(cards1.length(), 1)
  assert_true(
    cards1[0] is RequirementCard(name="Alpha", change=Some(Added), ..),
  )

  // 2. Paragraph before first requirement -> section card ADDED Requirements (with tag Delta Section) BEFORE requirement card.
  let with_intro = "# Delta\n\n## ADDED Requirements\n\nThese replace the old rules.\n\n### Requirement: Score floor\nThe gate SHALL fail.\n"
  let d2 = @text.document_text(with_intro)
  let s2 = review_test_subject("openspec/changes/c/specs/a/spec.md")
  let fp2 = @text.fingerprint(d2)
  let req_off = with_intro.find("### Requirement:").unwrap()
  let o2 = @view.Outline::from_drafts(text_length=d2.length(), drafts=[
    @view.PartDraft(
      kind=Section(level=1),
      title="Delta",
      selector=TextSpan(@text.TextRange(start=0, end=d2.length())),
      parts=[
        @view.PartDraft(
          kind=Section(level=2),
          title="ADDED Requirements",
          selector=TextSpan(@text.TextRange(start=9, end=d2.length())),
          parts=[
            @view.PartDraft(
              kind=Paragraph,
              selector=TextSpan(@text.TextRange(start=32, end=60)),
            ),
            @view.PartDraft(
              kind=Section(level=3),
              title="Requirement: Score floor",
              selector=TextSpan(@text.TextRange(start=req_off, end=d2.length())),
            ),
          ],
        ),
      ],
    ),
  ])
  let c2 = @view.Classification::empty(
      subject=s2,
      fingerprint=fp2,
      outline=o2.digest(),
    )
    .with_fact(
      @view.Fact(
        target=@view.Target::Part(@view.PartKey("0.0")),
        key=type_key,
        value="Delta Section",
      ),
      BuiltIn,
    )
    .with_fact(
      @view.Fact(
        target=@view.Target::Part(@view.PartKey("0.0")),
        key=op_key,
        value="ADDED",
      ),
      BuiltIn,
    )
    .with_fact(
      @view.Fact(
        target=@view.Target::Part(@view.PartKey("0.0.1")),
        key=type_key,
        value="Requirement",
      ),
      BuiltIn,
    )
    .with_fact(
      @view.Fact(
        target=@view.Target::Part(@view.PartKey("0.0.1")),
        key=name_key,
        value="Score floor",
      ),
      BuiltIn,
    )
  let v2 = @view.ResourceView(
    subject=s2,
    fingerprint=fp2,
    outline=o2,
    classification=c2,
  )
  let cards2 = @ui.build_structured_cards(d2, v2, include_requirements=true)
  assert_eq(cards2.length(), 2)
  match cards2[0] {
    SectionCard(sec) => {
      assert_eq(sec.title(), "ADDED Requirements")
      assert_eq(sec.tags(), ["Delta Section"])
    }
    RequirementCard(..) => fail("expected section card before requirement card")
  }
  assert_true(cards2[1] is RequirementCard(name="Score floor", ..))

  // 3. Unnamed `### Requirement:` + paragraph followed by named `Score floor` -> paragraph in section card, only Score floor gets requirement card.
  let with_unnamed = "# Delta\n\n## ADDED Requirements\n\n### Requirement:\nOrphan text.\n\n### Requirement: Score floor\nThe gate SHALL fail.\n"
  let d3 = @text.document_text(with_unnamed)
  let s3 = review_test_subject("openspec/changes/c/specs/a/spec.md")
  let fp3 = @text.fingerprint(d3)
  let u_off = with_unnamed.find("### Requirement:\n").unwrap()
  let n_off = with_unnamed.find("### Requirement: Score floor").unwrap()
  let o3 = @view.Outline::from_drafts(text_length=d3.length(), drafts=[
    @view.PartDraft(
      kind=Section(level=1),
      title="Delta",
      selector=TextSpan(@text.TextRange(start=0, end=d3.length())),
      parts=[
        @view.PartDraft(
          kind=Section(level=2),
          title="ADDED Requirements",
          selector=TextSpan(@text.TextRange(start=9, end=d3.length())),
          parts=[
            @view.PartDraft(
              kind=Section(level=3),
              title="Requirement:",
              selector=TextSpan(@text.TextRange(start=u_off, end=n_off)),
            ),
            @view.PartDraft(
              kind=Section(level=3),
              title="Requirement: Score floor",
              selector=TextSpan(@text.TextRange(start=n_off, end=d3.length())),
            ),
          ],
        ),
      ],
    ),
  ])
  let c3 = @view.Classification::empty(
      subject=s3,
      fingerprint=fp3,
      outline=o3.digest(),
    )
    .with_fact(
      @view.Fact(
        target=@view.Target::Part(@view.PartKey("0.0")),
        key=type_key,
        value="Delta Section",
      ),
      BuiltIn,
    )
    .with_fact(
      @view.Fact(
        target=@view.Target::Part(@view.PartKey("0.0.0")),
        key=type_key,
        value="Requirement",
      ),
      BuiltIn,
    )
    .with_fact(
      @view.Fact(
        target=@view.Target::Part(@view.PartKey("0.0.1")),
        key=type_key,
        value="Requirement",
      ),
      BuiltIn,
    )
    .with_fact(
      @view.Fact(
        target=@view.Target::Part(@view.PartKey("0.0.1")),
        key=name_key,
        value="Score floor",
      ),
      BuiltIn,
    )
  let v3 = @view.ResourceView(
    subject=s3,
    fingerprint=fp3,
    outline=o3,
    classification=c3,
  )
  let cards3 = @ui.build_structured_cards(d3, v3, include_requirements=true)
  assert_eq(cards3.length(), 2)
  assert_true(cards3[0] is SectionCard(_))
  assert_true(cards3[1] is RequirementCard(name="Score floor", ..))
}

///|
test "extract_view_requirements matches expected requirement and scenario names for OSP-2 fixtures" {
  let type_key = @view.FactKey::type_key()
  let name_key = @view.FactKey("name")
  // 1. sibling-heading (`### Notes` ends `Save`, so `Example` is NOT a scenario of `Save`).
  let content = "# Spec\n\n## Requirements\n\n### Requirement: Save\nThe store SHALL save.\n\n### Notes\nKeep this.\n\n#### Scenario: Example\n- **WHEN** saving\n- **THEN** saved\n"
  let doc = @text.document_text(content)
  let subject = review_test_subject("openspec/specs/app/demo/spec.md")
  let fp = @text.fingerprint(doc)
  let reqs_off = content.find("## Requirements").unwrap()
  let save_off = content.find("### Requirement: Save").unwrap()
  let notes_off = content.find("### Notes").unwrap()
  let scen_off = content.find("#### Scenario: Example").unwrap()
  let outline = @view.Outline::from_drafts(text_length=doc.length(), drafts=[
    @view.PartDraft(
      kind=Section(level=1),
      title="Spec",
      selector=TextSpan(@text.TextRange(start=0, end=doc.length())),
      parts=[
        @view.PartDraft(
          kind=Section(level=2),
          title="Requirements",
          selector=TextSpan(@text.TextRange(start=reqs_off, end=doc.length())),
          parts=[
            @view.PartDraft(
              kind=Section(level=3),
              title="Requirement: Save",
              selector=TextSpan(@text.TextRange(start=save_off, end=notes_off)),
            ),
            @view.PartDraft(
              kind=Section(level=3),
              title="Notes",
              selector=TextSpan(
                @text.TextRange(start=notes_off, end=doc.length()),
              ),
              parts=[
                @view.PartDraft(
                  kind=Section(level=4),
                  title="Scenario: Example",
                  selector=TextSpan(
                    @text.TextRange(start=scen_off, end=doc.length()),
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    ),
  ])
  let cls = @view.Classification::empty(
      subject~,
      fingerprint=fp,
      outline=outline.digest(),
    )
    .with_fact(
      @view.Fact(
        target=@view.Target::Part(@view.PartKey("0.0.0")),
        key=type_key,
        value="Requirement",
      ),
      BuiltIn,
    )
    .with_fact(
      @view.Fact(
        target=@view.Target::Part(@view.PartKey("0.0.0")),
        key=name_key,
        value="Save",
      ),
      BuiltIn,
    )
    .with_fact(
      @view.Fact(
        target=@view.Target::Part(@view.PartKey("0.0.1.0")),
        key=type_key,
        value="Scenario",
      ),
      BuiltIn,
    )
    .with_fact(
      @view.Fact(
        target=@view.Target::Part(@view.PartKey("0.0.1.0")),
        key=name_key,
        value="Example",
      ),
      BuiltIn,
    )
  let view = @view.ResourceView(
    subject~,
    fingerprint=fp,
    outline~,
    classification=cls,
  )
  let reqs = extract_view_requirements(doc, view)
  assert_eq(reqs.length(), 1)
  assert_eq(reqs[0].name, "Save")
  assert_eq(reqs[0].scenarios.length(), 0)

  // 2. heading-in-code + clause-in-code: fenced code blocks produce no requirement or clause parts.
  let c2 = "# Spec\n\n## Purpose\n\n```md\n### Requirement: Fake\n```\n\n## Requirements\n\n### Requirement: Real\nThe gate SHALL run.\n\n#### Scenario: Code\n- **WHEN** running\n```md\n- **THEN** fake\n```\n- **THEN** real\n"
  let d2 = @text.document_text(c2)
  let fp2 = @text.fingerprint(d2)
  let p2 = c2.find("## Purpose").unwrap()
  let r2 = c2.find("## Requirements").unwrap()
  let rq2 = c2.find("### Requirement: Real").unwrap()
  let sc2 = c2.find("#### Scenario: Code").unwrap()
  let w2 = c2.find("- **WHEN** running").unwrap()
  let t2 = c2.find("- **THEN** real").unwrap()
  let o2 = @view.Outline::from_drafts(text_length=d2.length(), drafts=[
    @view.PartDraft(
      kind=Section(level=1),
      title="Spec",
      selector=TextSpan(@text.TextRange(start=0, end=d2.length())),
      parts=[
        @view.PartDraft(
          kind=Section(level=2),
          title="Purpose",
          selector=TextSpan(@text.TextRange(start=p2, end=r2)),
        ),
        @view.PartDraft(
          kind=Section(level=2),
          title="Requirements",
          selector=TextSpan(@text.TextRange(start=r2, end=d2.length())),
          parts=[
            @view.PartDraft(
              kind=Section(level=3),
              title="Requirement: Real",
              selector=TextSpan(@text.TextRange(start=rq2, end=d2.length())),
              parts=[
                @view.PartDraft(
                  kind=Section(level=4),
                  title="Scenario: Code",
                  selector=TextSpan(@text.TextRange(start=sc2, end=d2.length())),
                  parts=[
                    @view.PartDraft(
                      kind=ListItem,
                      selector=TextSpan(@text.TextRange(start=w2, end=w2 + 18)),
                    ),
                    @view.PartDraft(
                      kind=ListItem,
                      selector=TextSpan(@text.TextRange(start=t2, end=t2 + 15)),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ],
    ),
  ])
  let kw_key = @view.FactKey("keyword")
  let cr_key = @view.FactKey("clause-role")
  let cls2 = @view.Classification::empty(
      subject~,
      fingerprint=fp2,
      outline=o2.digest(),
    )
    .with_fact(
      @view.Fact(
        target=@view.Target::Part(@view.PartKey("0.1.0")),
        key=type_key,
        value="Requirement",
      ),
      BuiltIn,
    )
    .with_fact(
      @view.Fact(
        target=@view.Target::Part(@view.PartKey("0.1.0")),
        key=name_key,
        value="Real",
      ),
      BuiltIn,
    )
    .with_fact(
      @view.Fact(
        target=@view.Target::Part(@view.PartKey("0.1.0.0")),
        key=type_key,
        value="Scenario",
      ),
      BuiltIn,
    )
    .with_fact(
      @view.Fact(
        target=@view.Target::Part(@view.PartKey("0.1.0.0")),
        key=name_key,
        value="Code",
      ),
      BuiltIn,
    )
    .with_fact(
      @view.Fact(
        target=@view.Target::Part(@view.PartKey("0.1.0.0.0")),
        key=type_key,
        value="Clause",
      ),
      BuiltIn,
    )
    .with_fact(
      @view.Fact(
        target=@view.Target::Part(@view.PartKey("0.1.0.0.0")),
        key=kw_key,
        value="WHEN",
      ),
      BuiltIn,
    )
    .with_fact(
      @view.Fact(
        target=Within(
          @view.PartKey("0.1.0.0.0"),
          @text.TextRange(start=w2 + 11, end=w2 + 18),
        ),
        key=cr_key,
        value="text",
      ),
      BuiltIn,
    )
    .with_fact(
      @view.Fact(
        target=@view.Target::Part(@view.PartKey("0.1.0.0.1")),
        key=type_key,
        value="Clause",
      ),
      BuiltIn,
    )
    .with_fact(
      @view.Fact(
        target=@view.Target::Part(@view.PartKey("0.1.0.0.1")),
        key=kw_key,
        value="THEN",
      ),
      BuiltIn,
    )
    .with_fact(
      @view.Fact(
        target=Within(
          @view.PartKey("0.1.0.0.1"),
          @text.TextRange(start=t2 + 11, end=t2 + 15),
        ),
        key=cr_key,
        value="text",
      ),
      BuiltIn,
    )
  let v2 = @view.ResourceView(
    subject~,
    fingerprint=fp2,
    outline=o2,
    classification=cls2,
  )
  let reqs2 = extract_view_requirements(d2, v2)
  assert_eq(reqs2.map(r => r.name), ["Real"])
  assert_eq(reqs2[0].scenarios.map(s => s.name), ["Code"])
  assert_eq(reqs2[0].scenarios[0].clauses.map(c => (c.0, c.1)), [
    ("WHEN", "running"),
    ("THEN", "real"),
  ])

  // 3. heading-in-list-item, underlined-heading, and level-one-heading:
  // only real Requirement / Scenario parts with BuiltIn facts appear.
  let c3 = "# Spec\n\n## ADDED Requirements\n\n### Requirement: Alpha\nThe gate SHALL run.\n\n# Next\n\n## Purpose\n\nNotes.\n"
  let d3 = @text.document_text(c3)
  let fp3 = @text.fingerprint(d3)
  let d3_add = c3.find("## ADDED").unwrap()
  let d3_alpha = c3.find("### Requirement: Alpha").unwrap()
  let d3_next = c3.find("# Next").unwrap()
  let d3_purp = c3.find("## Purpose").unwrap()
  let o3 = @view.Outline::from_drafts(text_length=d3.length(), drafts=[
    @view.PartDraft(
      kind=Section(level=1),
      title="Spec",
      selector=TextSpan(@text.TextRange(start=0, end=d3_next)),
      parts=[
        @view.PartDraft(
          kind=Section(level=2),
          title="ADDED Requirements",
          selector=TextSpan(@text.TextRange(start=d3_add, end=d3_next)),
          parts=[
            @view.PartDraft(
              kind=Section(level=3),
              title="Requirement: Alpha",
              selector=TextSpan(@text.TextRange(start=d3_alpha, end=d3_next)),
            ),
          ],
        ),
      ],
    ),
    @view.PartDraft(
      kind=Section(level=1),
      title="Next",
      selector=TextSpan(@text.TextRange(start=d3_next, end=d3.length())),
      parts=[
        @view.PartDraft(
          kind=Section(level=2),
          title="Purpose",
          selector=TextSpan(@text.TextRange(start=d3_purp, end=d3.length())),
        ),
      ],
    ),
  ])
  let op_key = @view.FactKey("operation")
  let cls3 = @view.Classification::empty(
      subject~,
      fingerprint=fp3,
      outline=o3.digest(),
    )
    .with_fact(
      @view.Fact(
        target=@view.Target::Part(@view.PartKey("0.0")),
        key=type_key,
        value="Delta Section",
      ),
      BuiltIn,
    )
    .with_fact(
      @view.Fact(
        target=@view.Target::Part(@view.PartKey("0.0")),
        key=op_key,
        value="ADDED",
      ),
      BuiltIn,
    )
    .with_fact(
      @view.Fact(
        target=@view.Target::Part(@view.PartKey("0.0.0")),
        key=type_key,
        value="Requirement",
      ),
      BuiltIn,
    )
    .with_fact(
      @view.Fact(
        target=@view.Target::Part(@view.PartKey("0.0.0")),
        key=name_key,
        value="Alpha",
      ),
      BuiltIn,
    )
    .with_fact(change_fact("0.0.0", "added"), BuiltIn)
    .with_fact(
      @view.Fact(
        target=@view.Target::Part(@view.PartKey("1.0")),
        key=type_key,
        value="Purpose",
      ),
      BuiltIn,
    )
  let v3 = @view.ResourceView(
    subject~,
    fingerprint=fp3,
    outline=o3,
    classification=cls3,
  )
  let reqs3 = extract_view_requirements(d3, v3)
  assert_eq(reqs3.map(r => (r.name, r.change)), [
    ("Alpha", Some(@ui.RequirementChange::Added)),
  ])

  // 4. level-one-heading ends an earlier ADDED Requirements delta section,
  // and heading-in-list-item / underlined-heading produce no false Requirement cards.
  let c4 = "# Spec\n\n## ADDED Requirements\n\n### Requirement: First\n- ### Requirement: InList\n\n# Appendix\n\n### Requirement: OutsideDelta\nThe system SHALL log.\n"
  let d4 = @text.document_text(c4)
  let fp4 = @text.fingerprint(d4)
  let d4_add = c4.find("## ADDED").unwrap()
  let d4_first = c4.find("### Requirement: First").unwrap()
  let d4_list = c4.find("- ### Requirement: InList").unwrap()
  let d4_app = c4.find("# Appendix").unwrap()
  let d4_out = c4.find("### Requirement: OutsideDelta").unwrap()
  let o4 = @view.Outline::from_drafts(text_length=d4.length(), drafts=[
    @view.PartDraft(
      kind=Section(level=1),
      title="Spec",
      selector=TextSpan(@text.TextRange(start=0, end=d4_app)),
      parts=[
        @view.PartDraft(
          kind=Section(level=2),
          title="ADDED Requirements",
          selector=TextSpan(@text.TextRange(start=d4_add, end=d4_app)),
          parts=[
            @view.PartDraft(
              kind=Section(level=3),
              title="Requirement: First",
              selector=TextSpan(@text.TextRange(start=d4_first, end=d4_app)),
              parts=[
                @view.PartDraft(
                  kind=List,
                  selector=TextSpan(@text.TextRange(start=d4_list, end=d4_app)),
                  parts=[
                    @view.PartDraft(
                      kind=ListItem,
                      selector=TextSpan(
                        @text.TextRange(start=d4_list + 2, end=d4_app),
                      ),
                      parts=[
                        @view.PartDraft(
                          kind=Heading(level=3),
                          selector=TextSpan(
                            @text.TextRange(start=d4_list + 2, end=d4_app),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ],
    ),
    @view.PartDraft(
      kind=Section(level=1),
      title="Appendix",
      selector=TextSpan(@text.TextRange(start=d4_app, end=d4.length())),
      parts=[
        @view.PartDraft(
          kind=Section(level=3),
          title="Requirement: OutsideDelta",
          selector=TextSpan(@text.TextRange(start=d4_out, end=d4.length())),
        ),
      ],
    ),
  ])
  let cls4 = @view.Classification::empty(
      subject~,
      fingerprint=fp4,
      outline=o4.digest(),
    )
    .with_fact(
      @view.Fact(
        target=@view.Target::Part(@view.PartKey("0.0")),
        key=type_key,
        value="Delta Section",
      ),
      BuiltIn,
    )
    .with_fact(
      @view.Fact(
        target=@view.Target::Part(@view.PartKey("0.0")),
        key=op_key,
        value="ADDED",
      ),
      BuiltIn,
    )
    .with_fact(
      @view.Fact(
        target=@view.Target::Part(@view.PartKey("0.0.0")),
        key=type_key,
        value="Requirement",
      ),
      BuiltIn,
    )
    .with_fact(
      @view.Fact(
        target=@view.Target::Part(@view.PartKey("0.0.0")),
        key=name_key,
        value="First",
      ),
      BuiltIn,
    )
    .with_fact(change_fact("0.0.0", "added"), BuiltIn)
    .with_fact(
      @view.Fact(
        target=@view.Target::Part(@view.PartKey("1.0")),
        key=type_key,
        value="Requirement",
      ),
      BuiltIn,
    )
    .with_fact(
      @view.Fact(
        target=@view.Target::Part(@view.PartKey("1.0")),
        key=name_key,
        value="OutsideDelta",
      ),
      BuiltIn,
    )
  let v4 = @view.ResourceView(
    subject~,
    fingerprint=fp4,
    outline=o4,
    classification=cls4,
  )
  let reqs4 = extract_view_requirements(d4, v4)
  assert_eq(reqs4.map(r => (r.name, r.change)), [
    ("First", Some(@ui.RequirementChange::Added)),
    ("OutsideDelta", None),
  ])
}

///|
test "UI-5 & UI-4: invalid openspec/ears.yaml renders requirement card Publish with not-EARS mark, notice naming openspec/ears.yaml, and NO prose comment mark on the requirement card" {
  let content = "# Release\n\n## Purpose\n\nRelease policy.\n\n## Requirements\n\n### Requirement: Publish\nMission Control SHALL publish one version.\n"
  let doc = @text.document_text(content)
  let fp = @text.fingerprint(doc).as_str()
  let purp_off = content.find("## Purpose").unwrap()
  let reqs_off = content.find("## Requirements").unwrap()
  let req_off = content.find("### Requirement: Publish").unwrap()
  let sent_off = content.find("Mission Control").unwrap()
  let sent_end = sent_off +
    "Mission Control SHALL publish one version.".length()
  let path = "openspec/specs/app/release/spec.md"
  let project_id = @app.ProjectId("urn:mc:proj:p-00000001")
  let ws_id = @app.WorkspaceId("urn:mc:ws:w-00000001")
  let ws : @app.Workspace = {
    id: ws_id,
    name: @app.WorkspaceName("main"),
    path: "/code/app",
    position: OnLine(
      line=@app.LineName("main"),
      revision=@app.RevisionId("0123456789abcdef0123456789abcdef01234567"),
    ),
    backend: @app.BackendId::git(),
    folder: Present,
    opened: None,
  }
  let intent : @app.WorkspaceIntent = {
    workspace: ws_id,
    items: [],
    specs: [
      {
        step: 1,
        role: RequirementsSpecification(Current),
        title: "Release",
        path,
        summary: "",
        review: None,
        source_lines: ReadOnlyArray::from_array(doc.lines()),
        requirements: [],
        tasks: [],
      },
    ],
    diagnostics: [],
  }
  // Attach a range thread targeting "publish" inside the requirement card -> MUST NOT mark requirement card!
  let pub_off = content.find("publish").unwrap()
  let comments_reply : @app.WorkspaceComments = {
    workspace: ws_id,
    documents: [
      {
        path,
        threads: [
          {
            state: Open,
            range: Some({
              exact: "publish",
              prefix: "SHALL ",
              suffix: " one",
              position: Some({ start: pub_off, end: pub_off + 7, }),
            }),
            root: {
              id: @app.CommentId("urn:mc:comment:00000000000000000000000009"),
              by: "human:ana",
              at: "2026-12-07T00:00:00Z",
              text: "Check publish verb",
            },
            preview: None,
            replies: [],
          },
        ],
      },
    ],
    detached: [],
    problems: [],
    notes_log: @app.NoNotesLog,
  }
  let view_reply : @app.ResourceViewReply = {
    subject: Unbound(at=InWorkspace(path~)),
    fingerprint: fp,
    parts: [
      {
        key: "0",
        kind: Section(level=1),
        title: Some("Release"),
        selector: TextSpan(start=0, end=doc.length()),
      },
      {
        key: "0.0",
        kind: Section(level=2),
        title: Some("Purpose"),
        selector: TextSpan(start=purp_off, end=reqs_off),
      },
      {
        key: "0.1",
        kind: Section(level=2),
        title: Some("Requirements"),
        selector: TextSpan(start=reqs_off, end=doc.length()),
      },
      {
        key: "0.1.0",
        kind: Section(level=3),
        title: Some("Requirement: Publish"),
        selector: TextSpan(start=req_off, end=doc.length()),
      },
      {
        key: "0.1.0.0",
        kind: Paragraph,
        title: None,
        selector: TextSpan(start=sent_off, end=sent_end),
      },
    ],
    facts: [
      {
        target: Part(key="0.0"),
        key: "type",
        value: "Purpose",
        origins: [BuiltIn],
        asserted: [],
      },
      {
        target: Part(key="0.1.0"),
        key: "type",
        value: "Requirement",
        origins: [BuiltIn],
        asserted: [],
      },
      {
        target: Part(key="0.1.0"),
        key: "name",
        value: "Publish",
        origins: [BuiltIn],
        asserted: [],
      },
      {
        target: Within(key="0.1.0.0", start=sent_off, end=sent_end),
        key: "ears-problem",
        value: "expected-system",
        origins: [BuiltIn],
        asserted: [],
      },
    ],
    problems: [InputNotUsed(path="openspec/ears.yaml", reason="invalid YAML")],
  }
  let key : @state.CommentDocKey = { workspace: ws_id, path, }
  let mut model = @state.Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    window=Wide,
  )
  for
    msg in [
      @state.Msg::ConnectionChanged(Connected),
      HashChanged(ProjectRoute(project_id)),
      WorkspacesListed(
        project_id,
        Populated(@app.WorkspaceSet([ws], default_id=ws.id)),
      ),
      IntentListed(ws_id, intent),
      ActionChosen(SetPerspective(Review)),
      LiveSpecOpened(0),
      CommentsListed(ws_id, comments_reply),
      DocumentTextRead(key, { text: content, fingerprint: fp, }),
      ResourceViewRead(key, view_reply),
    ] {
    model = @state.step(model, msg).0
  }
  guard model.structured_view_state() is Paired(pair) else {
    fail("expected Paired state for spec with InputNotUsed")
  }
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  let html = render_review_structured_from_pair(
    pair,
    "rev",
    model,
    emit,
    @diagrams.DiagramHost::noop(),
  ).render_to_string()
  assert_true(html.contains("openspec/ears.yaml"))
  assert_true(html.contains("Purpose"))
  assert_true(html.contains("Publish"))
  assert_true(html.contains("data-ears-problem=\"expected-system\""))
  assert_false(html.contains("mc-ears-pattern"))
  // UI-4: requirement card receives NO comment mark!
  assert_false(
    html.contains("data-mark-id=\"urn:mc:comment:00000000000000000000000009\""),
  )
}
