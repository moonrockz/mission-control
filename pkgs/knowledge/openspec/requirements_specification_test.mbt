// Tests of a requirements specification in the OpenSpec profile: the
// baseline, the kind from the type and the baseline, the `requirement-change`
// fact, and the native form.

///|
/// A classifier that gives one fact about the full resource.
priv struct WholeFact {
  key : @view.FactKey
  value : String
}

///|
impl @view.Classifier for WholeFact with fn name(_) {
  "whole-fact"
}

///|
impl @view.Classifier for WholeFact with fn classify(self, _) {
  [@view.Fact(target=Whole, key=self.key, value=self.value)]
}

///|
/// The key of the part that has the name fact `name`.
fn named_part(view : @view.ResourceView, name : String) -> @view.PartKey raise {
  let name_key = @view.FactKey("name")
  for part in view.outline().all_parts() {
    if view.value_of(Part(part.key()), name_key) == Some(name) {
      return part.key()
    }
  }
  fail("no part with the name \{name}")
}

///|
/// The `requirement-change` values of the requirement `name`, with their
/// origins.
fn change_facts(
  view : @view.ResourceView,
  name : String,
) -> Array[(String, Array[@view.FactOrigin])] raise {
  let key = @view.FactKey(@openspec.requirement_change_key)
  let target = @view.Target::Part(named_part(view, name))
  view
  .values_of(target, key)
  .iter()
  .map(value => (value, view.origins_of(target, key, value).iter().collect()))
  .collect()
}

///|
/// The findings of the OpenSpec profile for a native bundle below `kb/`.
fn native_findings(
  files : Array[(String, String)],
) -> Array[(String, String, String?)] raise {
  let entries = [("kb/index.md", "---\nokf_version: \"0.2\"\n---\n")]
  for file in files {
    entries.push(file)
  }
  let set = @okf.DocumentSet::of_texts(entries)
  let bundle = @knowledge.load_bundle(
    set,
    root=@okf.StoreDir("kb"),
    profiles=profiles(),
  )
  let report = @knowledge.validate(
    @okf.Knowledge([bundle]),
    [],
    @okf.FixedClock(@okf.Instant::of_millis(0L)),
    profiles=profiles(),
  )
  report
  .findings()
  .map(f => (f.rule.to_string(), f.message, f.hint))
  .iter()
  .collect()
}

///|
test "the profile derives the baseline of a requirements specification" {
  let baseline_key = @view.FactKey("baseline")
  let state_key = @view.FactKey("state")
  let (_, main) = build_openspec_view(
    "specs/okf/documents/spec.md", "# Documents\n\n## Requirements\n",
  )
  let (_, active) = build_openspec_view(
    "changes/add-thing/specs/app/gates/spec.md", worked_example_delta,
  )
  let (_, archived) = build_openspec_view(
    "changes/archive/2026-01-01-first/specs/okf/documents/spec.md", worked_example_delta,
  )
  @expect.expect_all(check => {
    check.expect(main.values_of(Whole, baseline_key)).to_equal(["current"])
    check
    .expect(main.origins_of(Whole, baseline_key, "current"))
    .to_equal([@view.FactOrigin::BuiltIn])
    check.expect(main.value_of(Whole, state_key)).to_equal(None)
    check.expect(active.values_of(Whole, baseline_key)).to_equal(["proposed"])
    check.expect(active.value_of(Whole, state_key)).to_equal(Some("active"))
    check.expect(archived.values_of(Whole, baseline_key)).to_equal(["proposed"])
    check.expect(archived.value_of(Whole, state_key)).to_equal(Some("archived"))
  })
}

///|
test "the vocabulary of the profile defines the baseline with its two values" {
  let profile : &@knowledge.Profile = @openspec.OpenSpecProfile()
  let baseline = profile
    .vocabulary()
    .iter()
    .find_first(definition => definition.key.to_string() == "baseline")
  let change = profile
    .vocabulary()
    .iter()
    .find_first(definition => definition.key.to_string() == "change")
  @expect.expect_all(check => {
    check
    .expect(baseline.map(definition => definition.values.iter().collect()))
    .to_equal(Some(["current", "proposed"]))
    // The key `change` stays the name of a change.
    check
    .expect(change.map(definition => definition.description))
    .to_equal(Some("The change name."))
    check.expect(@openspec.Baseline::parse("current")).to_equal(Some(Current))
    check.expect(@openspec.Baseline::parse("proposed")).to_equal(Some(Proposed))
    check.expect(@openspec.Baseline::parse("Current")).to_equal(None)
    check.expect(@openspec.Baseline::Current.to_string()).to_equal("current")
    check.expect(@openspec.Baseline::Proposed.to_string()).to_equal("proposed")
  })
}

///|
test "the kind of a requirements specification comes from the type and the baseline" {
  let kind = (type_text : String, baseline : String?) => {
    @openspec.OpenSpecType::of_type_and_baseline(type_text, baseline)
  }
  @expect.expect_all(check => {
    check
    .expect(kind("Requirements Specification", Some("current")))
    .to_equal(Some(Specification))
    check
    .expect(kind("Requirements Specification", Some("proposed")))
    .to_equal(Some(SpecDelta))
    // The type text compares as a concept type.
    check
    .expect(kind("requirements specification", Some("proposed")))
    .to_equal(Some(SpecDelta))
    check.expect(kind("Requirements Specification", None)).to_equal(None)
    check
    .expect(kind("Requirements Specification", Some("main")))
    .to_equal(None)
    // The type names of an earlier version give no kind.
    check.expect(kind("Specification", Some("current"))).to_equal(None)
    check.expect(kind("Spec Delta", Some("proposed"))).to_equal(None)
    // The baseline has no effect on each other type.
    check.expect(kind("Tasks", None)).to_equal(Some(TaskList))
    check.expect(kind("Design", Some("current"))).to_equal(Some(Design))
    check.expect(kind("Decision", None)).to_equal(None)
    check.expect(kind("", Some("current"))).to_equal(None)
    check
    .expect(@openspec.OpenSpecType::Specification.to_string())
    .to_equal("Requirements Specification")
    check
    .expect(@openspec.OpenSpecType::SpecDelta.to_string())
    .to_equal("Requirements Specification")
    check
    .expect(@openspec.OpenSpecType::Specification.baseline())
    .to_equal(Some(Current))
    check
    .expect(@openspec.OpenSpecType::SpecDelta.baseline())
    .to_equal(Some(Proposed))
    check.expect(@openspec.OpenSpecType::TaskList.baseline()).to_equal(None)
  })
}

///|
test "the kind of a view comes from the facts that the built-in origin trusts" {
  let (_, main) = build_openspec_view(
    "specs/okf/documents/spec.md", "# Documents\n\n## Requirements\n",
  )
  let (_, delta) = build_openspec_view(
    "changes/add-thing/specs/app/gates/spec.md", worked_example_delta,
  )
  // A classifier of the bundle `product` gives the spec delta the baseline
  // `current`. The built-in origin does not trust that fact.
  let product = @view.FactOrigin::BundleLayer(@view.LayerLabel("product"))
  let bundle_baseline : &@view.Classifier = WholeFact::{
    key: @view.FactKey("baseline"),
    value: "current",
  }
  let (_, with_bundle_fact) = build_openspec_view(
    "changes/add-thing/specs/app/gates/spec.md",
    worked_example_delta,
    leading_classifiers=[(bundle_baseline, product)],
  )
  @expect.expect_all(check => {
    check
    .expect(@openspec.OpenSpecType::of_view(main))
    .to_equal(Some(Specification))
    check
    .expect(@openspec.OpenSpecType::of_view(delta))
    .to_equal(Some(SpecDelta))
    check
    .expect(
      with_bundle_fact
      .values_of(Whole, @view.FactKey("baseline"))
      .iter()
      .collect(),
    )
    .to_equal(["current", "proposed"])
    check
    .expect(@openspec.OpenSpecType::of_view(with_bundle_fact))
    .to_equal(Some(SpecDelta))
  })
}

///|
test "a view with the type and no trusted baseline has no kind" {
  // Only a bundle layer gives the type and the baseline.
  let product = @view.FactOrigin::BundleLayer(@view.LayerLabel("product"))
  let bundle_type : &@view.Classifier = WholeFact::{
    key: @view.FactKey::type_key(),
    value: "Requirements Specification",
  }
  let bundle_baseline : &@view.Classifier = WholeFact::{
    key: @view.FactKey("baseline"),
    value: "proposed",
  }
  let content = "## ADDED Requirements\n\n### Requirement: Score floor\nThe gate SHALL fail.\n"
  let text = @text.document_text(content)
  let subject = @view.Subject::Unbound(
    at=@resource.Location::InWorkspace(
      @resource.WorkspacePath("notes/gates.md"),
    ),
  )
  let untrusted = @view.build_view(
    subject~,
    text~,
    outline=@markdown.MarkdownProvider().outline(text),
    classifiers=[(bundle_type, product), (bundle_baseline, product)],
  )
  // The built-in type without a baseline.
  let built_in_type = @view.build_view(
    subject~,
    text~,
    outline=@markdown.MarkdownProvider().outline(text),
    classifiers=[
      (bundle_type, @view.FactOrigin::BuiltIn),
      (bundle_baseline, product),
    ],
  )
  @expect.expect_all(check => {
    check.expect(@openspec.OpenSpecType::of_view(untrusted)).to_equal(None)
    check.expect(@openspec.OpenSpecType::of_view(built_in_type)).to_equal(None)
  })
}

///|
test "a requirement in a delta section has the requirement-change fact" {
  let content =
    #|# Spec Delta
    #|
    #|### Requirement: Before sections
    #|The gate SHALL have a name.
    #|
    #|## added requirements
    #|
    #|### Requirement: Hide status
    #|The gate SHALL hide its status.
    #|
    #|## MODIFIED Requirements
    #|
    #|### Requirement: Score floor
    #|The score SHALL be at least 80.
    #|
    #|#### Scenario: Low score
    #|- **WHEN** a score is 70
    #|- **THEN** the gate fails
    #|
    #|## REMOVED Requirements
    #|
    #|### Requirement: Old report
    #|**Reason**: The report has no reader.
    #|
    #|## RENAMED Requirements
    #|
    #|### Requirement: Heading in a rename section
    #|The gate SHALL keep this text.
    #|
  let (_, view) = build_openspec_view(
    "changes/add-status/specs/app/status/spec.md", content,
  )
  let built_in = [@view.FactOrigin::BuiltIn]
  let change_name_key = @view.FactKey("change")
  let score_floor = @view.Target::Part(named_part(view, "Score floor"))
  @expect.expect_all(check => {
    check.expect(change_facts(view, "Before sections")).to_equal([])
    check
    .expect(change_facts(view, "Hide status"))
    .to_equal([("added", built_in)])
    check
    .expect(change_facts(view, "Score floor"))
    .to_equal([("modified", built_in)])
    check
    .expect(change_facts(view, "Old report"))
    .to_equal([("removed", built_in)])
    check.expect(change_facts(view, "Heading in a rename section")).to_equal([])
    // A scenario is not a requirement.
    check.expect(change_facts(view, "Low score")).to_equal([])
    // The key `change` stays the name of the change, about the full resource.
    check
    .expect(view.values_of(Whole, change_name_key))
    .to_equal(["add-status"])
    check.expect(view.values_of(score_floor, change_name_key)).to_equal([])
  })
}

///|
test "a requirement of a main specification has no requirement-change fact" {
  let content = "# Gates\n\n## Requirements\n\n### Requirement: Score floor\nThe score SHALL be at least 80.\n"
  let (_, view) = build_openspec_view("specs/app/gates/spec.md", content)
  @expect.expect(change_facts(view, "Score floor")).to_equal([])
}

///|
test "a delta heading outside a proposed requirements specification gives no requirement-change fact" {
  let content =
    #|# Gates
    #|
    #|## MODIFIED Requirements
    #|
    #|### Requirement: Score floor
    #|The score SHALL be at least 80.
    #|
  let operation_key = @view.FactKey("operation")
  let has_delta_section = (view : @view.ResourceView) => {
    view
    .outline()
    .all_parts()
    .iter()
    .any(part => view.has_fact(Part(part.key()), operation_key, "MODIFIED"))
  }
  let (_, proposed) = build_openspec_view(
    "changes/add-status/specs/app/gates/spec.md", content,
  )
  let (main_text, main) = build_openspec_view(
    "specs/app/gates/spec.md", content,
  )
  // A classifier of the bundle `product` gives the main specification the
  // baseline `proposed`. The built-in origin does not trust that fact.
  let product = @view.FactOrigin::BundleLayer(@view.LayerLabel("product"))
  let bundle_baseline : &@view.Classifier = WholeFact::{
    key: @view.FactKey("baseline"),
    value: "proposed",
  }
  let (_, main_with_bundle_fact) = build_openspec_view(
    "specs/app/gates/spec.md",
    content,
    leading_classifiers=[(bundle_baseline, product)],
  )
  // A document of the tree that is not a requirements specification.
  let (_, design) = build_openspec_view("changes/add-status/design.md", content)
  @expect.expect_all(check => {
    check
    .expect(change_facts(proposed, "Score floor"))
    .to_equal([("modified", [@view.FactOrigin::BuiltIn])])
    // The profile reads the delta heading of the main specification, and
    // the structured content has the requirement in that section.
    check.expect(has_delta_section(main)).to_equal(true)
    check
    .expect(
      @openspec.SpecModel::of_view(main, main_text).deltas
      .iter()
      .map(section => section.requirements.length())
      .collect(),
    )
    .to_equal([1])
    check.expect(change_facts(main, "Score floor")).to_equal([])
    check
    .expect(
      main_with_bundle_fact
      .values_of(Whole, @view.FactKey("baseline"))
      .iter()
      .collect(),
    )
    .to_equal(["current", "proposed"])
    check
    .expect(change_facts(main_with_bundle_fact, "Score floor"))
    .to_equal([])
    check.expect(change_facts(design, "Score floor")).to_equal([])
  })
}

///|
test "an operation fact of a bundle gives no built-in requirement-change fact" {
  let content =
    #|# Spec Delta
    #|
    #|## Notes
    #|
    #|### Requirement: Old status
    #|The gate SHALL show the old status.
    #|
  let pack_yaml =
    #|pack: product
    #|classify:
    #|  - name: notes-are-removed
    #|    match: { kind: section, level: 2, title: "Notes" }
    #|    assert: { type: Delta Section, operation: REMOVED }
    #|
  let pack = @packs.RulePack(@packs.PackOrigin("product.yaml"), pack_yaml)
  let product = @view.FactOrigin::BundleLayer(@view.LayerLabel("product"))
  let leading : Array[(&@view.Classifier, @view.FactOrigin)] = pack
    .classifiers()
    .map(rule => (rule.to_classifier(), product))
    .iter()
    .collect()
  let (text, view) = build_openspec_view(
    "changes/add-status/specs/app/status/spec.md",
    content,
    leading_classifiers=leading,
  )
  let notes = view
    .outline()
    .all_parts()
    .iter()
    .find_first(part => {
      view.has_fact(Part(part.key()), @view.FactKey("operation"), "REMOVED")
    })
  @expect.expect_all(check => {
    // The bundle fact is in the view, before the classifier of the profile.
    check.expect(notes is Some(_)).to_equal(true)
    check.expect(change_facts(view, "Old status")).to_equal([])
    // The structured content agrees: the requirement is in no delta section.
    check
    .expect(
      @openspec.SpecModel::of_view(view, text).requirements
      .iter()
      .map(r => r.name.to_string())
      .collect(),
    )
    .to_equal(["Old status"])
  })
}

///|
test "the renames classifier reads only a proposed requirements specification" {
  let content =
    #|# Gates
    #|
    #|## RENAMED Requirements
    #|
    #|- FROM: `### Requirement: Minimum score`
    #|- TO: `### Requirement: Score floor`
    #|
  let rename_count = (view : @view.ResourceView) => {
    let mut count = 0
    for part in view.outline().all_parts() {
      count += view.ranges_in(part.key(), @view.FactKey("rename-from")).length()
      count += view.ranges_in(part.key(), @view.FactKey("rename-to")).length()
    }
    count
  }
  let (delta_text, delta) = build_openspec_view(
    "changes/add-status/specs/app/gates/spec.md", content,
  )
  let (main_text, main) = build_openspec_view(
    "specs/app/gates/spec.md", content,
  )
  let renames = (view : @view.ResourceView, text : @text.DocumentText) => {
    let out : Array[(String, String)] = []
    for section in @openspec.SpecModel::of_view(view, text).deltas {
      for rename in section.renames {
        out.push((rename.from.to_string(), rename.to.to_string()))
      }
    }
    out
  }
  @expect.expect_all(check => {
    check.expect(rename_count(delta)).to_equal(2)
    check
    .expect(renames(delta, delta_text))
    .to_equal([("Minimum score", "Score floor")])
    check.expect(rename_count(main)).to_equal(0)
    check.expect(renames(main, main_text)).to_equal([])
  })
}

///|
test "import writes the type and the baseline of each requirements specification" {
  let imported = @openspec.import_openspec(
    tree(),
    @okf.StoreDir("openspec"),
    @okf.StoreDir("kb"),
    @okf.LogDate("2026-10-23"),
  ).apply_to(@okf.DocumentSet([]))
  let frontmatter = (path : String) => {
    guard imported.get(@okf.StorePath(path)) is Some(entry) else {
      fail("no file \{path}")
    }
    entry.content
    .text()
    .split("\n")
    .map(line => line.to_owned())
    .take(3)
    .collect()
  }
  let native = @okf.load_bundle(imported, root=@okf.StoreDir("kb"))
  let kinds = native
    .concepts()
    .iter()
    .filter(doc => {
      doc.concept_type().map(t => t.to_string()) ==
      Some("Requirements Specification")
    })
    .map(doc => {
      (doc.path().to_string(), @openspec.OpenSpecType::of_document(doc))
    })
    .collect()
  @expect.expect_all(check => {
    check
    .expect(frontmatter("kb/specs/okf/documents/spec.md"))
    .to_equal(["---", "type: Requirements Specification", "baseline: current"])
    check
    .expect(frontmatter("kb/changes/fix-ids/specs/okf/documents/spec.md"))
    .to_equal(["---", "type: Requirements Specification", "baseline: proposed"])
    check
    .expect(kinds)
    .to_equal([
      (
        "/changes/archive/2026-01-01-first/specs/okf/documents/spec.md",
        Some(SpecDelta),
      ),
      ("/changes/fix-ids/specs/okf/documents/spec.md", Some(SpecDelta)),
      ("/specs/okf/documents/spec.md", Some(Specification)),
    ])
  })
}

///|
test "export writes a native specification by its baseline" {
  let set = @okf.DocumentSet::of_texts([
    ("kb/index.md", "---\nokf_version: \"0.2\"\n---\n"),
    (
      "kb/a.md", "---\ntype: Requirements Specification\nbaseline: current\ncapability: okf/documents\n---\n# Documents\n\n## Requirements\n\n### Requirement: Works\nIt SHALL work.\n",
    ),
    (
      "kb/b.md", "---\ntype: Requirements Specification\nbaseline: proposed\nchange: add-thing\ncapability: okf/documents\n---\n## ADDED Requirements\n\n### Requirement: More\nIt SHALL do more.\n",
    ),
  ])
  let exported = @openspec.export_openspec(
    set,
    @okf.StoreDir("kb"),
    @okf.StoreDir("openspec"),
  ).apply_to(@okf.DocumentSet([]))
  @expect.expect(exported.entries().map(e => e.path.to_string())).to_equal([
    "openspec/changes/add-thing/specs/okf/documents/spec.md", "openspec/specs/okf/documents/spec.md",
  ])
}

///|
/// The export of a native bundle below `kb/` that has one valid specification
/// and the concept `text` at `kb/s.md`: the paths of the plan, or the path and
/// the problem of the concept that the export refuses.
fn export_result(
  text : String,
) -> Result[Array[String], (String, @openspec.SpecificationKindProblem)] raise {
  let set = @okf.DocumentSet::of_texts([
    ("kb/index.md", "---\nokf_version: \"0.2\"\n---\n"),
    (
      "kb/a.md", "---\ntype: Requirements Specification\nbaseline: current\ncapability: okf/documents\n---\n# Documents\n",
    ),
    ("kb/s.md", text),
  ])
  let plan = @openspec.export_openspec(
    set,
    @okf.StoreDir("kb"),
    @okf.StoreDir("out"),
  ) catch {
    @openspec.NoSpecificationKind(path~, problem~) =>
      return Err((path.to_string(), problem))
    error => raise error
  }
  Ok(
    plan
    .apply_to(@okf.DocumentSet([]))
    .entries()
    .map(e => e.path.to_string())
    .iter()
    .collect(),
  )
}

///|
test "export refuses a native concept that states requirements and has no kind" {
  // The type names that the release 0.13.0 wrote.
  let specification = export_result(
    "---\ntype: Specification\ncapability: app/gates\n---\n# Gates\n\n## Requirements\n",
  )
  let spec_delta = export_result(
    "---\ntype: Spec Delta\nchange: add-thing\ncapability: app/gates\n---\n## ADDED Requirements\n",
  )
  // The new type with no baseline, and with a baseline that is not valid.
  let no_baseline = export_result(
    "---\ntype: Requirements Specification\ncapability: app/gates\n---\n# Gates\n",
  )
  let bad_baseline = export_result(
    "---\ntype: Requirements Specification\nbaseline: main\ncapability: app/gates\n---\n# Gates\n",
  )
  let valid = export_result(
    "---\ntype: Requirements Specification\nbaseline: proposed\nchange: add-thing\ncapability: app/gates\n---\n## ADDED Requirements\n",
  )
  @expect.expect_all(check => {
    check
    .expect(specification)
    .to_equal(Err(("/s.md", EarlierTypeName(Current))))
    check.expect(spec_delta).to_equal(Err(("/s.md", EarlierTypeName(Proposed))))
    check.expect(no_baseline).to_equal(Err(("/s.md", MissingBaseline)))
    check
    .expect(bad_baseline)
    .to_equal(Err(("/s.md", InvalidBaseline(value="main"))))
    check
    .expect(valid)
    .to_equal(
      Ok([
        "out/changes/add-thing/specs/app/gates/spec.md", "out/specs/okf/documents/spec.md",
      ]),
    )
  })
}

///|
test "the problem of a kind names the key, the value and the correction" {
  let earlier_current = @openspec.SpecificationKindProblem::EarlierTypeName(
    Current,
  )
  let earlier_proposed = @openspec.SpecificationKindProblem::EarlierTypeName(
    Proposed,
  )
  let invalid = @openspec.SpecificationKindProblem::InvalidBaseline(
    value="main",
  )
  let missing = @openspec.SpecificationKindProblem::MissingBaseline
  let hint = Some(
    "Write `baseline: current` for an accepted specification, or `baseline: proposed` for a specification that a change proposes.",
  )
  @expect.expect_all(check => {
    check
    .expect(
      (
        earlier_current.key(),
        earlier_current.value(),
        earlier_current.message(),
        earlier_current.hint(),
      ),
    )
    .to_equal(
      (
        "type",
        Some("Specification"),
        "the type `Specification` is a name of an earlier version: write `type: Requirements Specification` and `baseline: current`",
        None,
      ),
    )
    check
    .expect(
      (
        earlier_proposed.key(),
        earlier_proposed.value(),
        earlier_proposed.message(),
      ),
    )
    .to_equal(
      (
        "type",
        Some("Spec Delta"),
        "the type `Spec Delta` is a name of an earlier version: write `type: Requirements Specification` and `baseline: proposed`",
      ),
    )
    check
    .expect((invalid.key(), invalid.value(), invalid.message(), invalid.hint()))
    .to_equal(
      (
        "baseline",
        Some("main"),
        "the `baseline` value `main` is not `current` or `proposed`",
        hint,
      ),
    )
    check
    .expect((missing.key(), missing.value(), missing.message(), missing.hint()))
    .to_equal(
      (
        "baseline",
        None,
        "the Requirements Specification concept has no `baseline`",
        hint,
      ),
    )
  })
}

///|
test "a native specification without a valid baseline is left out and reported" {
  let files = (baseline_line : String) => {
    [
      (
        "kb/s.md",
        "---\ntype: Requirements Specification\n\{baseline_line}capability: app/gates\n---\n# Gates\n\n## Requirements\n\n### Requirement: Score floor\nThe score SHALL be at least 80.\n\n#### Scenario: Low\n- **WHEN** a\n- **THEN** b\n",
      ),
    ]
  }
  let set = @okf.DocumentSet::of_texts([
    ("kb/index.md", "---\nokf_version: \"0.2\"\n---\n"),
    files("")[0],
  ])
  let bundle = @knowledge.load_bundle(
    set,
    root=@okf.StoreDir("kb"),
    profiles=profiles(),
  )
  let hint = Some(
    "Write `baseline: current` for an accepted specification, or `baseline: proposed` for a specification that a change proposes.",
  )
  @expect.expect_all(check => {
    check.expect(@openspec.view(bundle).specs.length()).to_equal(0)
    check
    .expect(native_findings(files("")))
    .to_equal([
      (
        "openspec-invalid-name", "the Requirements Specification concept has no `baseline`",
        hint,
      ),
    ])
    check
    .expect(native_findings(files("baseline: main\n")))
    .to_equal([
      (
        "openspec-invalid-name", "the `baseline` value `main` is not `current` or `proposed`",
        hint,
      ),
    ])
    check.expect(native_findings(files("baseline: current\n"))).to_equal([])
  })
}

///|
test "the type names of an earlier version are reported with the new type and the baseline" {
  let spec_delta = native_findings([
    (
      "kb/d.md", "---\ntype: Spec Delta\nchange: add-thing\ncapability: app/gates\n---\n## ADDED Requirements\n",
    ),
  ])
  let specification = native_findings([
    (
      "kb/s.md", "---\ntype: Specification\ncapability: app/gates\n---\n# Gates\n",
    ),
  ])
  @expect.expect_all(check => {
    check
    .expect(spec_delta)
    .to_equal([
      (
        "openspec-invalid-name",
        "the type `Spec Delta` is a name of an earlier version: write `type: Requirements Specification` and `baseline: proposed`",
        None,
      ),
    ])
    check
    .expect(specification)
    .to_equal([
      (
        "openspec-invalid-name",
        "the type `Specification` is a name of an earlier version: write `type: Requirements Specification` and `baseline: current`",
        None,
      ),
    ])
  })
}
