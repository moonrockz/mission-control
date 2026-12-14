// Worked example verification (Task 6.4: STR-2, FACT-1, CLS-3, SRV-1).

///|
/// The worked example from `openspec/changes/add-resource-read-model/design.md`,
/// with LF line endings and a final line ending.
let worked_example_text : String = "# Spec Delta\n\n## ADDED Requirements\n\n### Requirement: Score floor\nWHEN a score is below the floor, the gate SHALL fail.\n\n#### Scenario: Low score\n- **WHEN** a score is 80 and the floor is 95\n- **THEN** the gate fails\n"

///|
test "worked example matches STR-2 outline, SRV-1 fingerprint, FACT-1 facts, and CLS-3 problems" {
  let path = "openspec/changes/add-thing/specs/app/gates/spec.md"
  let text = @text.document_text(worked_example_text)
  let fp = @text.fingerprint(text)
  let profile = @openspec.OpenSpecProfile()
  let doc_set = @okf.DocumentSet([
    @okf.FileEntry::{
      path: @okf.StorePath(path),
      content: Text(worked_example_text),
    },
  ])
  let bundle = @knowledge.load_bundle(doc_set, root=@okf.StoreDir("openspec"), profiles=[
    profile,
  ])
  let doc = bundle.documents()[0]
  let meta = @knowledge.metadata_facts(doc)
  let outline = @markdown.MarkdownProvider().outline(text)
  let subject = @view.Subject::Unbound(
    at=@resource.Location::InWorkspace(@resource.WorkspacePath(path)),
  )
  let classifiers : Array[(&@view.Classifier, @view.FactOrigin)] = @openspec.openspec_classifiers(
    dialects=profile.dialects()[:],
  ).map(c => (c, @view.FactOrigin::BuiltIn))
  let view = @view.build_view(
    subject~,
    text~,
    outline~,
    metadata_facts=meta[:],
    classifiers=classifiers[:],
  )
  // STR-2: outline keys, kinds, titles, ranges, and total length 217.
  let got_outline : Array[(String, @view.PartKind, String?, Int32, Int32)] = []
  for p in view.outline().all_parts() {
    match p.selector() {
      TextSpan(r) =>
        got_outline.push(
          (p.key().as_str(), p.kind(), p.title(), r.start(), r.end()),
        )
      Scheme(_, _) => fail("unexpected Scheme selector")
    }
  }
  let type_key = @view.FactKey::type_key()
  let op_key = @view.FactKey("operation")
  let baseline_key = @view.FactKey("baseline")
  let change_key = @view.FactKey(@openspec.requirement_change_key)
  let name_key = @view.FactKey("name")
  let kw_key = @view.FactKey("keyword")
  let clause_role_key = @view.FactKey("clause-role")
  let pattern_key = @view.FactKey("ears-pattern")
  let role_key = @view.FactKey("ears-role")
  let delta_key = @view.PartKey("0.0")
  let req_key = @view.PartKey("0.0.0")
  let para_key = @view.PartKey("0.0.0.0")
  let scen_key = @view.PartKey("0.0.0.1")
  let when_key = @view.PartKey("0.0.0.1.0.0")
  let then_key = @view.PartKey("0.0.0.1.0.1")
  // CLS-3: EARS problem names on the two example sentences.
  let dialects : Array[&@ears.Dialect] = [@ears.openspec_dialect()]
  let prob_part = @view.PartKey("0")
  let bad1_text = @text.document_text("Score floors are good.")
  let bad1_facts = @knowledge.classify_ears_range(
    bad1_text,
    prob_part,
    @text.TextRange(start=0, end=bad1_text.length()),
    dialects[:],
  )
  let bad1_problems = bad1_facts
    .iter()
    .filter(f => f.key().as_str() == "ears-problem")
    .map(f => f.value())
    .collect()
  let bad2_text = @text.document_text("The gate is ready.")
  let bad2_facts = @knowledge.classify_ears_range(
    bad2_text,
    prob_part,
    @text.TextRange(start=0, end=bad2_text.length()),
    dialects[:],
  )
  let bad2_problems = bad2_facts
    .iter()
    .filter(f => f.key().as_str() == "ears-problem")
    .map(f => f.value())
    .collect()
  @expect.expect_all(check => {
    // SRV-1: fingerprint and text length.
    check.expect(text.length()).to_equal(217)
    check.expect(fp.as_str()).to_equal("fnv1a64:4e1809f53124bf07")
    // STR-2: exact outline.
    check
    .expect(got_outline)
    .to_equal([
      ("0", Section(level=1), Some("Spec Delta"), 0, 217),
      ("0.0", Section(level=2), Some("ADDED Requirements"), 14, 217),
      ("0.0.0", Section(level=3), Some("Requirement: Score floor"), 37, 217),
      ("0.0.0.0", Paragraph, None, 66, 119),
      ("0.0.0.1", Section(level=4), Some("Scenario: Low score"), 121, 217),
      ("0.0.0.1.0", List, None, 146, 216),
      ("0.0.0.1.0.0", ListItem, None, 148, 190),
      ("0.0.0.1.0.0.0", Paragraph, None, 148, 190),
      ("0.0.0.1.0.1", ListItem, None, 193, 216),
      ("0.0.0.1.0.1.0", Paragraph, None, 193, 216),
    ])
    // FACT-1: facts, ranges, and BuiltIn origin.
    check
    .expect(view.value_of(Whole, type_key))
    .to_equal(Some("Requirements Specification"))
    check
    .expect(view.origins_of(Whole, type_key, "Requirements Specification"))
    .to_equal([@view.FactOrigin::BuiltIn])
    check.expect(view.value_of(Whole, baseline_key)).to_equal(Some("proposed"))
    check
    .expect(view.origins_of(Whole, baseline_key, "proposed"))
    .to_equal([@view.FactOrigin::BuiltIn])
    check
    .expect(view.value_of(@view.Target::Part(req_key), change_key))
    .to_equal(Some("added"))
    check
    .expect(view.origins_of(@view.Target::Part(req_key), change_key, "added"))
    .to_equal([@view.FactOrigin::BuiltIn])
    check
    .expect(view.value_of(@view.Target::Part(delta_key), type_key))
    .to_equal(Some("Delta Section"))
    check
    .expect(view.value_of(@view.Target::Part(delta_key), op_key))
    .to_equal(Some("ADDED"))
    check
    .expect(view.value_of(@view.Target::Part(req_key), type_key))
    .to_equal(Some("Requirement"))
    check
    .expect(view.value_of(@view.Target::Part(req_key), name_key))
    .to_equal(Some("Score floor"))
    check
    .expect(view.value_of(@view.Target::Part(req_key), pattern_key))
    .to_equal(Some("event-driven"))
    check
    .expect(view.ranges_in(para_key, pattern_key))
    .to_equal([(@text.TextRange(start=66, end=119), "event-driven")])
    check
    .expect(view.ranges_in(para_key, role_key))
    .to_equal([
      (@text.TextRange(start=66, end=97), "trigger"),
      (@text.TextRange(start=99, end=107), "system"),
      (@text.TextRange(start=108, end=113), "modal"),
      (@text.TextRange(start=114, end=119), "response"),
    ])
    check
    .expect(
      view.origins_of(
        Within(para_key, @text.TextRange(start=66, end=97)),
        role_key,
        "trigger",
      ),
    )
    .to_equal([@view.FactOrigin::BuiltIn])
    check
    .expect(view.value_of(@view.Target::Part(scen_key), type_key))
    .to_equal(Some("Scenario"))
    check
    .expect(view.value_of(@view.Target::Part(scen_key), name_key))
    .to_equal(Some("Low score"))
    check
    .expect(view.value_of(@view.Target::Part(when_key), type_key))
    .to_equal(Some("Clause"))
    check
    .expect(view.value_of(@view.Target::Part(when_key), kw_key))
    .to_equal(Some("WHEN"))
    check
    .expect(view.ranges_in(when_key, clause_role_key))
    .to_equal([(@text.TextRange(start=157, end=190), "text")])
    check
    .expect(view.value_of(@view.Target::Part(then_key), kw_key))
    .to_equal(Some("THEN"))
    check
    .expect(view.ranges_in(then_key, clause_role_key))
    .to_equal([(@text.TextRange(start=202, end=216), "text")])
    // CLS-3: EARS problems.
    check.expect(bad1_problems).to_equal(["expected-system"])
    check.expect(bad2_problems).to_equal(["missing-shall"])
  })
}
