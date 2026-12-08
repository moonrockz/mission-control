///|
fn test_subject(path : String) -> @view.Subject raise {
  @view.Subject::Unbound(
    at=@resource.Location::InWorkspace(@resource.WorkspacePath(path)),
  )
}

///|
test "resource_view_of builds worked example with no workspace folder" {
  let content = "# Spec Delta\n\n## ADDED Requirements\n\n### Requirement: Score floor\nWHEN a score is below the floor, the gate SHALL fail.\n\n#### Scenario: Low score\n- **WHEN** a score is 80 and the floor is 95\n- **THEN** the gate fails\n"
  let text = @text.document_text(content)
  let ctx = @core.ViewContext(
    subject=test_subject("openspec/changes/add-thing/specs/app/gates/spec.md"),
  )
  let outcome1 = @core.resource_view_of(text, ctx)
  let outcome2 = @core.resource_view_of(text, ctx)
  assert_eq(outcome1, outcome2)
  assert_eq(outcome1.problems, [])
  assert_eq(outcome1.view.fingerprint().as_str(), "fnv1a64:4e1809f53124bf07")
  assert_eq(
    outcome1.view.value_of(Whole, @view.FactKey::type_key()),
    Some("Spec Delta"),
  )
  assert_eq(
    outcome1.view.value_of(
      @view.Target::Part(@view.PartKey("0.0.0")),
      @view.FactKey("name"),
    ),
    Some("Score floor"),
  )
  assert_eq(
    outcome1.view.value_of(
      @view.Target::Part(@view.PartKey("0.0.0")),
      @view.FactKey("ears-pattern"),
    ),
    Some("event-driven"),
  )
}

///|
test "resource_view_of classifies docs/guide.md with lowercase purpose heading and frontmatter origins" {
  let content = "---\ntype: Guide\n---\n# Guide\n\n## purpose\n\nGoals.\n\n### Requirement: Ignored\nNot openspec.\n"
  let text = @text.document_text(content)
  let ctx = @core.ViewContext(subject=test_subject("docs/guide.md"))
  let outcome = @core.resource_view_of(text, ctx)
  assert_eq(outcome.problems, [])
  let type_key = @view.FactKey::type_key()
  assert_eq(outcome.view.origins_of(Whole, type_key, "Guide"), [OfResource])
  let purpose_parts = outcome.view.parts_with(type_="Purpose")
  assert_eq(purpose_parts.length(), 1)
  assert_eq(
    outcome.view.origins_of(
      @view.Target::Part(purpose_parts[0].key()),
      type_key,
      "Purpose",
    ),
    [BuiltIn],
  )
  // Outside openspec/, OpenSpec classifiers must not run.
  assert_eq(outcome.view.parts_with(type_="Requirement").length(), 0)
}

///|
test "resource_view_of applies project lexicon when provided and reports expected-system without it" {
  let content = "# Spec\n\n## Requirements\n\n### Requirement: Release\nMission Control SHALL publish one version.\n"
  let text = @text.document_text(content)
  let subject = test_subject("openspec/specs/app/release/spec.md")
  let lexicon = @ears.Lexicon::from_yaml("systems:\n  - Mission Control\n")
  let with_lex = @core.resource_view_of(
    text,
    @core.ViewContext(subject~, lexicon~),
  )
  let without_lex = @core.resource_view_of(text, @core.ViewContext(subject~))
  let para = @view.PartKey("0.0.0.0")
  assert_eq(
    with_lex.view.ranges_in(para, @view.FactKey("ears-pattern")).map(p => p.1),
    ["ubiquitous"],
  )
  assert_eq(
    without_lex.view
    .ranges_in(para, @view.FactKey("ears-problem"))
    .map(p => p.1),
    ["expected-system"],
  )
}

///|
test "resource_view_of returns empty outline and NoOutline problem for invalid YAML frontmatter" {
  let content = "---\ntitle: [unterminated\n---\n# Guide\n"
  let text = @text.document_text(content)
  let ctx = @core.ViewContext(subject=test_subject("docs/broken.md"))
  let outcome = @core.resource_view_of(text, ctx)
  assert_eq(outcome.view.outline().all_parts().length(), 0)
  assert_eq(outcome.problems.length(), 1)
  match outcome.problems[0] {
    NoOutline(reason~) => assert_true(reason.contains("frontmatter"))
    InputNotUsed(..) => fail("expected NoOutline problem")
  }
}

///|
test "wire round-trip preserves metadata-only vs asserted full-resource facts under PolicyRoot trust" {
  let text = @text.document_text("# Spec\n\n## Purpose\n\nGoals.\n")
  let subject = test_subject("openspec/specs/app/gates/spec.md")
  let bundle_key = @view.FactKey("bundle")
  // Derived metadata `capability: app/gates` alone (not asserted) vs equal caller assertion.
  let cap_key = @view.FactKey("capability")
  let o1 = @core.resource_view_of(text, @core.ViewContext(subject~))
  let o2 = @core.resource_view_of(
    text,
    @core.ViewContext(subject~, caller_facts=[
      (
        @view.Fact(target=Whole, key=cap_key, value="app/gates"),
        @view.FactOrigin::BuiltIn,
      ),
      (
        @view.Fact(target=Whole, key=bundle_key, value="design"),
        @view.FactOrigin::BuiltIn,
      ),
    ]),
  )
  let wire1 = @core.resource_view_to_wire(o1)
  let wire2 = @core.resource_view_to_wire(o2)
  let json1 : @app.ResourceViewReply = @json.from_json(
    @json.parse(@json.to_json(wire1).stringify()),
  )
  let json2 : @app.ResourceViewReply = @json.from_json(
    @json.parse(@json.to_json(wire2).stringify()),
  )
  let dec1 = @core.resource_view_from_wire(json1, text.length())
  let dec2 = @core.resource_view_from_wire(json2, text.length())
  assert_eq(dec1, o1.view)
  assert_eq(dec2, o2.view)
  assert_eq(dec1.trusted_by(PolicyRoot).asserted_values(cap_key), [])
  assert_eq(dec2.trusted_by(PolicyRoot).asserted_values(cap_key), ["app/gates"])
  assert_eq(dec2.trusted_by(PolicyRoot).asserted_values(bundle_key), ["design"])
}
