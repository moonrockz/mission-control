///|
let worked_example_delta : String = "# Spec Delta\n\n## ADDED Requirements\n\n### Requirement: Score floor\nWHEN a score is below the floor, the gate SHALL fail.\n\n#### Scenario: Low score\n- **WHEN** a score is 80 and the floor is 95\n- **THEN** the gate fails\n"

///|
fn build_openspec_view(
  path : String,
  content : String,
  lexicon? : @ears.Lexicon,
  extra_classifiers? : Array[(&@view.Classifier, @view.FactOrigin)],
  leading_classifiers? : Array[(&@view.Classifier, @view.FactOrigin)],
) -> (@text.DocumentText, @view.ResourceView) raise {
  let text = @text.document_text(content)
  let subject = @view.Subject::Unbound(
    at=@resource.Location::InWorkspace(@resource.WorkspacePath(path)),
  )
  let profile = @openspec.OpenSpecProfile(lexicon?)
  let classifiers : Array[(&@view.Classifier, @view.FactOrigin)] = []
  // Classifiers that run before the classifiers of the profile.
  if leading_classifiers is Some(first) {
    for pair in first {
      classifiers.push(pair)
    }
  }
  for c in @openspec.openspec_classifiers(dialects=profile.dialects()[:]) {
    classifiers.push((c, @view.FactOrigin::BuiltIn))
  }
  if extra_classifiers is Some(more) {
    for pair in more {
      classifiers.push(pair)
    }
  }
  let doc_set = @okf.DocumentSet([
    @okf.FileEntry::{
      path: @okf.StorePath("openspec/" + path),
      content: Text(content),
    },
  ])
  let bundle = @knowledge.load_bundle(doc_set, root=@okf.StoreDir("openspec"), profiles=[
    profile,
  ])
  let doc = bundle.documents()[0]
  let meta = @knowledge.metadata_facts(doc)
  let outline = @markdown.MarkdownProvider().outline(text)
  let view = @view.build_view(
    subject~,
    text~,
    outline~,
    metadata_facts=meta[:],
    classifiers=classifiers[:],
  )
  (text, view)
}

///|
test "openspec classifier pack parses cleanly with six rules" {
  let pack = @openspec.openspec_classifier_pack()
  let names = pack.classifiers().map(r => r.name().to_string())
  @expect.expect(names).to_equal([
    "openspec-purpose", "openspec-delta-section", "openspec-renames", "openspec-tasks",
    "openspec-requirement", "openspec-scenario",
  ])
}

///|
test "openspec profile classifiers classify the worked example" {
  let (text, view) = build_openspec_view(
    "changes/add-thing/specs/app/gates/spec.md", worked_example_delta,
  )
  let type_key = @view.FactKey::type_key()
  let op_key = @view.FactKey("operation")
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
  let roles = view
    .ranges_in(para_key, role_key)
    .map(p => (p.0.start(), p.0.end(), text.slice(p.0), p.1))
  let when_text = view
    .ranges_in(when_key, clause_role_key)
    .map(p => (p.0.start(), p.0.end(), text.slice(p.0), p.1))
  let then_text = view
    .ranges_in(then_key, clause_role_key)
    .map(p => (p.0.start(), p.0.end(), text.slice(p.0), p.1))
  @expect.expect_all(check => {
    check
    .expect(view.value_of(Whole, type_key))
    .to_equal(Some("Requirements Specification"))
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
    .expect(roles)
    .to_equal([
      (66, 97, "WHEN a score is below the floor", "trigger"),
      (99, 107, "the gate", "system"),
      (108, 113, "SHALL", "modal"),
      (114, 119, "fail.", "response"),
    ])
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
    .expect(when_text)
    .to_equal([(157, 190, "a score is 80 and the floor is 95", "text")])
    check
    .expect(view.value_of(@view.Target::Part(then_key), kw_key))
    .to_equal(Some("THEN"))
    check.expect(then_text).to_equal([(202, 216, "the gate fails", "text")])
  })
}

///|
test "unnamed requirement heading gets type Requirement and no name fact" {
  let content = "# Spec\n\n## Requirements\n\n### Requirement:\nThe gate SHALL fail.\n"
  let (_, view) = build_openspec_view("specs/app/gates/spec.md", content)
  let req_key = @view.PartKey("0.0.0")
  let type_key = @view.FactKey::type_key()
  let name_key = @view.FactKey("name")
  let pattern_key = @view.FactKey("ears-pattern")
  @expect.expect_all(check => {
    check
    .expect(view.value_of(@view.Target::Part(req_key), type_key))
    .to_equal(Some("Requirement"))
    check
    .expect(view.value_of(@view.Target::Part(req_key), name_key))
    .to_equal(None)
    check
    .expect(view.value_of(@view.Target::Part(req_key), pattern_key))
    .to_equal(None)
  })
}

///|
test "openspec profile EARS classifier handles emphasis marks and lexicon nouns" {
  let content =
    #|# Spec
    #|
    #|## Requirements
    #|
    #|### Requirement: Publish
    #|**WHEN** a release starts, Mission Control SHALL publish one version.
    #|
    #|#### Scenario: Release
    #|- **WHEN** tagged
    #|- **THEN** published
    #|
  let lexicon = @ears.Lexicon::from_yaml("systems:\n  - Mission Control\n")
  let (text, view) = build_openspec_view(
    "specs/app/release/spec.md",
    content,
    lexicon~,
  )
  let req_key = @view.PartKey("0.0.0")
  let para_key = @view.PartKey("0.0.0.0")
  let scen_key = @view.PartKey("0.0.0.1")
  let pattern_key = @view.FactKey("ears-pattern")
  let role_key = @view.FactKey("ears-role")
  let roles = view
    .ranges_in(para_key, role_key)
    .map(p => (text.slice(p.0), p.1))
  let scen_ears = view.ranges_in(scen_key, pattern_key)
  @expect.expect_all(check => {
    check
    .expect(view.value_of(@view.Target::Part(req_key), pattern_key))
    .to_equal(Some("event-driven"))
    check
    .expect(roles)
    .to_equal([
      ("**WHEN** a release starts", "trigger"),
      ("Mission Control", "system"),
      ("SHALL", "modal"),
      ("publish one version.", "response"),
    ])
    check.expect(scen_ears.length()).to_equal(0)
  })
}

///|
test "SpecModel::of_view ignores Requirement facts asserted by a bundle layer" {
  let content = "# Spec\n\n## Requirements\n\n### Notes\nJust a note.\n"
  let pack_yaml =
    #|pack: team-x
    #|classify:
    #|  - name: notes-is-req
    #|    match: { kind: section, level: 3, title: "Notes" }
    #|    assert: { type: Requirement, name: "Notes" }
    #|
  let pack = @packs.RulePack(@packs.PackOrigin("team-x.yaml"), pack_yaml)
  let label = @view.LayerLabel("team-x")
  let extra : Array[(&@view.Classifier, @view.FactOrigin)] = pack
    .classifiers()
    .map(r => (r.to_classifier(), @view.FactOrigin::BundleLayer(label)))
    .iter()
    .collect()
  let (text, view) = build_openspec_view(
    "specs/app/notes/spec.md",
    content,
    extra_classifiers=extra,
  )
  let notes_key = @view.PartKey("0.0.0")
  let model = @openspec.SpecModel::of_view(view, text)
  @expect.expect_all(check => {
    check
    .expect(
      view.origins_of(
        @view.Target::Part(notes_key),
        @view.FactKey::type_key(),
        "Requirement",
      ),
    )
    .to_equal([@view.FactOrigin::BundleLayer(label)])
    check.expect(model.requirements.length()).to_equal(0)
  })
}
