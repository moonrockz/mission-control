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
    Some("Requirements Specification"),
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

///|
/// A call port of a guest of `team-notes`. It gives the outline of the
/// example, with the number of its earlier calls after the title when
/// `counts` is true.
priv struct TeamNotesPort {
  counts : Bool
  calls : Ref[Int32]
}

///|
impl @extension.ExtensionPort for TeamNotesPort with fn call(self, _, _) {
  let title = if self.counts { "Fixes \{self.calls.val}" } else { "Fixes" }
  self.calls.val += 1
  @utf8.encode(
    "{\"parts\":[{\"kind\":{\"Section\":{\"level\":1}},\"title\":\"\{title}\",\"selector\":{\"TextSpan\":{\"start\":0,\"end\":24}},\"parts\":[{\"kind\":\"Paragraph\",\"selector\":{\"TextSpan\":{\"start\":6,\"end\":24}}}]}]}",
  )
}

///|
impl @extension.ExtensionPort for TeamNotesPort with fn stop_reason(_) {
  None
}

///|
/// The registry of a workspace that declares `team-notes` as the structure
/// provider for `tnote`, with a set that has `state` for that name.
fn team_notes_registry(
  state : @extension.ExtensionState,
) -> @view.ProviderRegistry raise {
  let declaration = @extension.StructureDeclaration(
    @extension.ExtensionName("team-notes"),
    @view.MediaType("text/x-team-notes"),
    [@extension.FileExtension("tnote")],
  )
  @extension.StructurePlan(@markdown.default_registry(), [declaration]).registry(
    @extension.ExtensionSet(name => {
      if name.as_str() == "team-notes" {
        Some(state)
      } else {
        None
      }
    }),
  )
}

///|
/// The key, the kind and the title of each part of a view.
fn part_lines(view : @view.ResourceView) -> ReadOnlyArray[String] {
  view
  .outline()
  .all_parts()
  .map(part => {
    let kind = match part.kind() {
      Section(level~) => "Section \{level}"
      Paragraph => "Paragraph"
      _ => "Other"
    }
    "\{part.key()} \{kind} \{part.title().unwrap_or("")}"
  })
}

///|
test "Pure view function of the server: context with the provider of an extension" {
  // No workspace folder exists: the function reads no file.
  let text = @text.document_text("Fixes\nNo crash on start.")
  let port = TeamNotesPort::{ counts: false, calls: Ref(0), }
  let ctx = @core.ViewContext(
    subject=test_subject("releases/1.4.tnote"),
    registry=team_notes_registry(Loaded(port)),
  )
  let outcome = @core.resource_view_of(text, ctx)
  assert_eq(outcome.problems, [])
  assert_eq(part_lines(outcome.view), ["0 Section 1 Fixes", "0.0 Paragraph "])
  assert_eq(port.calls.val, 1)
  // The view is the view of that text.
  assert_eq(outcome.view.fingerprint(), @text.fingerprint(text))
}

///|
test "Pure view function of the server: a context with the provider of an extension keeps the Markdown provider" {
  let port = TeamNotesPort::{ counts: false, calls: Ref(0), }
  let ctx = @core.ViewContext(
    subject=test_subject("docs/guide.md"),
    registry=team_notes_registry(Loaded(port)),
  )
  let outcome = @core.resource_view_of(
    @text.document_text("# Guide\n\n## Purpose\n\nGoals.\n"),
    ctx,
  )
  assert_eq(outcome.problems, [])
  assert_eq(outcome.view.parts_with(type_="Purpose").length(), 1)
  assert_eq(port.calls.val, 0)
}

///|
test "Pure view function of the server: an extension that gives no outline gives a view without parts and one problem" {
  let text = @text.document_text("Fixes\nNo crash on start.")
  let ctx = @core.ViewContext(
    subject=test_subject("releases/1.4.tnote"),
    registry=team_notes_registry(Unavailable(NoHost)),
  )
  let outcome = @core.resource_view_of(text, ctx)
  assert_eq(part_lines(outcome.view), [])
  assert_eq(outcome.problems, [
    NoOutline(
      reason="the extension `team-notes` is unavailable: the program has no extension host",
    ),
  ])
}

///|
/// A classifier that counts its runs and gives no fact.
priv struct CountedClassifier {
  runs : Ref[Int32]
}

///|
impl @view.Classifier for CountedClassifier with fn name(_) {
  "counted"
}

///|
impl @view.Classifier for CountedClassifier with fn classify(self, _) {
  self.runs.val += 1
  []
}

///|
test "Pure view function of the server: a refused structure declaration gives a view without an outline, as a provider that failed" {
  let text = @text.document_text("Fixes\nNo crash on start.")
  let path = @resource.WorkspacePath("releases/1.4.tnote")
  // The declaration also names `md`, so the plan refuses it as a whole.
  let plan = @extension.StructurePlan(@markdown.default_registry(), [
    @extension.StructureDeclaration(
      @extension.ExtensionName("team-notes"),
      @view.MediaType("text/x-team-notes"),
      [@extension.FileExtension("tnote"), @extension.FileExtension("md")],
    ),
  ])
  guard plan.refusal_for(path) is Some(refused) else {
    fail("the plan has no refusal for the path")
  }
  let with_refusal = CountedClassifier::{ runs: Ref(0), }
  let outcome = @core.resource_view_of(
    text,
    @core.ViewContext(
      subject=test_subject("releases/1.4.tnote"),
      refused_structure=refused,
      classifiers=[(with_refusal, PolicyRoot)],
    ),
  )
  assert_eq(part_lines(outcome.view), [])
  assert_eq(outcome.problems, [NoOutline(reason=refused.message())])
  // No classifier runs on a view without an outline.
  assert_eq(with_refusal.runs.val, 0)
  // A file of a format that no declaration names has no problem, and its classifiers run.
  let without = CountedClassifier::{ runs: Ref(0), }
  let plain = @core.resource_view_of(
    text,
    @core.ViewContext(subject=test_subject("data/table.csv"), classifiers=[
      (without, PolicyRoot),
    ]),
  )
  assert_eq(plain.problems, [])
  assert_eq(without.runs.val, 1)
}

///|
test "Pure view function of the server: one context for two requests gives the second request the state of the first" {
  // A context holds a set of extensions, and the set keeps its call port.
  // This is why the server makes a new context for each request (SRV-2): a
  // guest that counts its calls gives a different title to the second view.
  let text = @text.document_text("Fixes\nNo crash on start.")
  let kept = @core.ViewContext(
    subject=test_subject("releases/1.4.tnote"),
    registry=team_notes_registry(
      Loaded(TeamNotesPort::{ counts: true, calls: Ref(0), }),
    ),
  )
  assert_eq(
    part_lines(@core.resource_view_of(text, kept).view)[0],
    "0 Section 1 Fixes 0",
  )
  assert_eq(
    part_lines(@core.resource_view_of(text, kept).view)[0],
    "0 Section 1 Fixes 1",
  )
  // A new context for each request, each with a new call port.
  let fresh = () => {
    @core.ViewContext(
      subject=test_subject("releases/1.4.tnote"),
      registry=team_notes_registry(
        Loaded(TeamNotesPort::{ counts: true, calls: Ref(0), }),
      ),
    )
  }
  assert_eq(
    part_lines(@core.resource_view_of(text, fresh()).view),
    part_lines(@core.resource_view_of(text, fresh()).view),
  )
}
