// Recorded view expectations for `SpecModel::of_view`, `task_groups_of_view`,
// native concepts, TRUST-1 isolation, and repository-wide budget checks across
// `openspec/` (OSP-2, PROJ-1, PROJ-2, TEST-1, LIMIT-1).

///|
fn make_spec_view(
  path : String,
  content : String,
  dialects : ArrayView[&@ears.Dialect],
  extra_classifiers? : Array[(&@view.Classifier, @view.FactOrigin)],
) -> (@text.DocumentText, @view.ResourceView) raise {
  let profile = @openspec.OpenSpecProfile()
  let rel = if path.has_prefix("openspec/") {
    path["openspec/".length():].to_owned()
  } else {
    path
  }
  let bp = @okf.BundlePath("/" + rel)
  let sp = @okf.StorePath(path)
  let raw_doc = @okf.Document(bp, sp, content)
  let doc = match profile.derive_metadata(raw_doc) {
    Some(fields) => raw_doc.with_derived(fields)
    None => raw_doc
  }
  let text = @text.document_text(doc.text())
  let outline = @markdown.MarkdownProvider().outline(text)
  let subject = @view.Subject::Unbound(
    at=@resource.Location::InWorkspace(@resource.WorkspacePath(path)),
  )
  let classifiers : Array[(&@view.Classifier, @view.FactOrigin)] = @openspec.openspec_classifiers(
    dialects~,
  ).map(c => (c, @view.FactOrigin::BuiltIn))
  if extra_classifiers is Some(more) {
    for pair in more {
      classifiers.push(pair)
    }
  }
  let view = @view.build_view(
    subject~,
    text~,
    outline~,
    metadata_facts=@knowledge.metadata_facts(doc)[:],
    classifiers=classifiers[:],
  )
  (text, view)
}

///|
fn project_fixture_spec(
  path : String,
  capability : @openspec.CapabilityPath,
  content : String,
  dialects : ArrayView[&@ears.Dialect],
) -> @openspec.SpecModel raise {
  let (text, view) = make_spec_view(path, content, dialects)
  @expect.expect(
    view.values_of(Whole, @packs.classifier_problem_key()).is_empty(),
  ).to_be_true()
  @openspec.SpecModel::of_view(view, text, capability~, dialects~)
}

///|
test "every spec, delta, and task list under openspec/ projects cleanly without classifier problems" {
  let tree = repository_tree()
  let profile = @openspec.OpenSpecProfile::of_tree(
    tree,
    @okf.StoreDir("openspec"),
  )
  let dialects = profile.dialects()
  let mut specs_checked = 0
  let mut tasks_checked = 0
  let mut longest_delta = ""
  let mut longest_tasks = ""
  for entry in tree.entries() {
    let sp = entry.path.to_string()
    guard sp.has_prefix("openspec/") else { continue }
    let rel = sp["openspec/".length():].to_owned()
    let bp = @okf.BundlePath("/" + rel) catch { _ => continue }
    let content = entry.content.text()
    match @openspec.classify(bp) {
      Some(SpecFile(capability~)) => {
        let _ = project_fixture_spec(sp, capability, content, dialects[:])
        specs_checked += 1
      }
      Some(DeltaFile(capability~, ..)) => {
        if content.length() > longest_delta.length() {
          longest_delta = content
        }
        let _ = project_fixture_spec(sp, capability, content, dialects[:])
        specs_checked += 1
      }
      Some(TasksFile(_)) => {
        if content.length() > longest_tasks.length() {
          longest_tasks = content
        }
        let (text, view) = make_spec_view(sp, content, dialects[:])
        @expect.expect(
          view.values_of(Whole, @packs.classifier_problem_key()).is_empty(),
        ).to_be_true()
        let _ = @openspec.task_groups_of_view(view, text)
        tasks_checked += 1
      }
      _ => ()
    }
  }
  // 10x longest delta and 10x longest task list pass within the default 1,000,000 budget.
  let ten_x_delta = StringBuilder()
  let ten_x_tasks = StringBuilder()
  for _ in 0..<10 {
    ten_x_delta.write_string(longest_delta)
    ten_x_delta.write_string("\n")
    ten_x_tasks.write_string(longest_tasks)
    ten_x_tasks.write_string("\n")
  }
  let (_, v_10x_delta) = make_spec_view(
    "openspec/changes/c/specs/app/demo/spec.md",
    ten_x_delta.to_string(),
    dialects[:],
  )
  let (_, v_10x_tasks) = make_spec_view(
    "openspec/changes/c/tasks.md",
    ten_x_tasks.to_string(),
    dialects[:],
  )
  @expect.expect_all(check => {
    check.expect(specs_checked > 0).to_be_true()
    check.expect(tasks_checked > 0).to_be_true()
    check
    .expect(
      v_10x_delta.values_of(Whole, @packs.classifier_problem_key()).is_empty(),
    )
    .to_be_true()
    check
    .expect(
      v_10x_tasks.values_of(Whole, @packs.classifier_problem_key()).is_empty(),
    )
    .to_be_true()
  })
}

///|
test "recorded view fixture: heading-in-code" {
  let content =
    #|# Spec
    #|
    #|## Purpose
    #|
    #|Goals.
    #|
    #|```rego
    #|# METADATA
    #|# title: Rule
    #|```
    #|
  let cap = @openspec.CapabilityPath("app/demo")
  let dialects : Array[&@ears.Dialect] = [@ears.openspec_dialect()]
  let view_model = project_fixture_spec(
    "openspec/specs/app/demo/spec.md",
    cap,
    content,
    dialects[:],
  )
  @expect.expect_all(check => {
    check
    .expect(view_model.purpose)
    .to_equal(Some("Goals.\n\n```rego\n# METADATA\n# title: Rule\n```"))
    check.expect(view_model.requirements.length()).to_equal(0)
  })
}

///|
test "recorded view fixture: clause-in-code" {
  let content =
    #|# Spec
    #|
    #|## Requirements
    #|
    #|### Requirement: Score floor
    #|WHEN a score is low, the gate SHALL fail.
    #|
    #|#### Scenario: Low score
    #|- **WHEN** score is 80
    #|- **THEN** gate fails
    #|
    #|```markdown
    #|- **THEN** this is example code
    #|```
    #|
  let cap = @openspec.CapabilityPath("app/demo")
  let dialects : Array[&@ears.Dialect] = [@ears.openspec_dialect()]
  let view_model = project_fixture_spec(
    "openspec/specs/app/demo/spec.md",
    cap,
    content,
    dialects[:],
  )
  @expect.expect_all(check => {
    check.expect(view_model.requirements.length()).to_equal(1)
    check
    .expect(view_model.requirements[0].scenarios[0].when_)
    .to_equal(["score is 80"])
    check
    .expect(view_model.requirements[0].scenarios[0].then_)
    .to_equal(["gate fails"])
  })
}

///|
test "recorded view fixture: heading-in-list-item" {
  let content =
    #|# Spec Delta
    #|
    #|## ADDED Requirements
    #|
    #|### Requirement: Score floor
    #|- item one
    #|
    #|  ## Notes
    #|
    #|### Requirement: Score log
    #|The gate SHALL write a log.
    #|
  let cap = @openspec.CapabilityPath("app/demo")
  let dialects : Array[&@ears.Dialect] = [@ears.openspec_dialect()]
  let view_model = project_fixture_spec(
    "openspec/changes/c/specs/app/demo/spec.md",
    cap,
    content,
    dialects[:],
  )
  @expect.expect_all(check => {
    check.expect(view_model.deltas.length()).to_equal(1)
    check
    .expect(view_model.deltas[0].requirements.map(r => r.name.to_string()))
    .to_equal(["Score floor", "Score log"])
    check.expect(view_model.requirements.length()).to_equal(0)
  })
}

///|
test "recorded view fixture: underlined-heading" {
  let content =
    #|# Spec
    #|
    #|Purpose
    #|-------
    #|
    #|Goals.
    #|
  let cap = @openspec.CapabilityPath("app/demo")
  let dialects : Array[&@ears.Dialect] = [@ears.openspec_dialect()]
  let view_model = project_fixture_spec(
    "openspec/specs/app/demo/spec.md",
    cap,
    content,
    dialects[:],
  )
  @expect.expect(view_model.purpose).to_equal(Some("Goals."))
}

///|
test "recorded view fixture: sibling-heading" {
  let content =
    #|# Spec
    #|
    #|## Requirements
    #|
    #|### Requirement: Save
    #|The store SHALL save.
    #|
    #|### Notes
    #|Keep this.
    #|
    #|#### Scenario: Example
    #|- **WHEN** saving
    #|- **THEN** saved
    #|
  let cap = @openspec.CapabilityPath("app/demo")
  let dialects : Array[&@ears.Dialect] = [@ears.openspec_dialect()]
  let view_model = project_fixture_spec(
    "openspec/specs/app/demo/spec.md",
    cap,
    content,
    dialects[:],
  )
  @expect.expect_all(check => {
    check
    .expect(view_model.requirements[0].text)
    .to_equal("The store SHALL save.")
    check.expect(view_model.requirements[0].scenarios.length()).to_equal(0)
  })
}

///|
test "recorded view fixture: level-one-heading in delta section and Purpose section" {
  let delta_content =
    #|# Spec Delta
    #|
    #|## ADDED Requirements
    #|
    #|# Appendix
    #|
    #|### Requirement: Save
    #|The store SHALL save.
    #|
  let purpose_content =
    #|# Spec
    #|
    #|## Purpose
    #|
    #|Goals.
    #|
    #|# Appendix
    #|
    #|Unrelated.
    #|
  let cap = @openspec.CapabilityPath("app/demo")
  let dialects : Array[&@ears.Dialect] = [@ears.openspec_dialect()]
  let d_view = project_fixture_spec(
    "openspec/changes/c/specs/app/demo/spec.md",
    cap,
    delta_content,
    dialects[:],
  )
  let p_view = project_fixture_spec(
    "openspec/specs/app/demo/spec.md",
    cap,
    purpose_content,
    dialects[:],
  )
  @expect.expect_all(check => {
    check.expect(d_view.deltas[0].requirements.length()).to_equal(0)
    check
    .expect(d_view.requirements.map(r => r.name.to_string()))
    .to_equal(["Save"])
    check.expect(p_view.purpose).to_equal(Some("Goals."))
  })
}

///|
test "recorded view fixture: heading-in-code alongside requirement and rename" {
  let req_content =
    #|# Spec
    #|
    #|## Purpose
    #|
    #|```sh
    #|# comment
    #|```
    #|
    #|## Requirements
    #|
    #|### Requirement: Keep me
    #|The store SHALL save.
    #|
  let rename_content =
    #|# Spec Delta
    #|
    #|## Purpose
    #|
    #|```sh
    #|# comment
    #|```
    #|
    #|## RENAMED Requirements
    #|- FROM: `### Requirement: Old name`
    #|- TO: `### Requirement: New name`
    #|
  let cap = @openspec.CapabilityPath("app/demo")
  let dialects : Array[&@ears.Dialect] = [@ears.openspec_dialect()]
  let r_view = project_fixture_spec(
    "openspec/specs/app/demo/spec.md",
    cap,
    req_content,
    dialects[:],
  )
  let rn_view = project_fixture_spec(
    "openspec/changes/c/specs/app/demo/spec.md",
    cap,
    rename_content,
    dialects[:],
  )
  @expect.expect_all(check => {
    check
    .expect(r_view.requirements.map(r => r.name.to_string()))
    .to_equal(["Keep me"])
    check.expect(rn_view.deltas[0].renames.length()).to_equal(1)
    check
    .expect(rn_view.deltas[0].renames[0].from.to_string())
    .to_equal("Old name")
    check
    .expect(rn_view.deltas[0].renames[0].to.to_string())
    .to_equal("New name")
  })
}

///|
test "recorded view fixture: The store SHALL save. parses differently with two lexicons" {
  let content =
    #|# Spec
    #|
    #|## Requirements
    #|
    #|### Requirement: Save
    #|The store SHALL save.
    #|
  let cap = @openspec.CapabilityPath("app/store")
  let d1 : Array[&@ears.Dialect] = [@ears.openspec_dialect()]
  let lex = @ears.Lexicon::from_yaml("systems:\n  - The store\n")
  let d2 : Array[&@ears.Dialect] = [@ears.openspec_dialect(), lex]
  let view1 = project_fixture_spec(
    "openspec/specs/app/store/spec.md",
    cap,
    content,
    d1[:],
  )
  let view2 = project_fixture_spec(
    "openspec/specs/app/store/spec.md",
    cap,
    content,
    d2[:],
  )
  let subj1_ok = match
    view1.requirements[0].sentences[0].requirement().subject() {
    Determined(opener~, system~) =>
      opener.to_string() == "The" && system == "store"
    _ => false
  }
  let subj2_ok = match
    view2.requirements[0].sentences[0].requirement().subject() {
    Noun(n) => n == "The store"
    _ => false
  }
  @expect.expect_all(check => {
    check.expect(subj1_ok).to_be_true()
    check.expect(subj2_ok).to_be_true()
  })
}

///|
test "TRUST-1: bundle-layer Requirement classifier adds no requirement to SpecModel::of_view" {
  let content =
    #|# Spec
    #|
    #|## Requirements
    #|
    #|### Notes
    #|Not a requirement.
    #|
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
  let dialects : Array[&@ears.Dialect] = [@ears.openspec_dialect()]
  let (text, view) = make_spec_view(
    "openspec/specs/app/notes/spec.md",
    content,
    dialects[:],
    extra_classifiers=extra,
  )
  let model = @openspec.SpecModel::of_view(view, text, dialects=dialects[:])
  @expect.expect_all(check => {
    check
    .expect(
      view.origins_of(
        @view.Target::Part(@view.PartKey("0.0.0")),
        @view.FactKey::type_key(),
        "Requirement",
      ),
    )
    .to_equal([@view.FactOrigin::BundleLayer(label)])
    check.expect(model.requirements.length()).to_equal(0)
  })
}

///|
test "recorded view fixtures: TEST-1 intended differences and hand-authored native bundle" {
  let profile = @openspec.OpenSpecProfile()
  let dialects = profile.dialects()
  let cap = @openspec.CapabilityPath("app/demo")

  let rf_proj = project_fixture_spec(
    "openspec/changes/c/specs/app/demo/spec.md",
    cap,
    "# Delta\n\n## RENAMED Requirements\n\n```markdown\n- FROM: Old\n- TO: New\n```\n",
    dialects[:],
  )
  let ri_proj = project_fixture_spec(
    "openspec/changes/c/specs/app/demo/spec.md",
    cap,
    "# Delta\n\n## RENAMED Requirements\n\n    - FROM: Old\n    - TO: New\n",
    dialects[:],
  )
  let (tf_t, tf_v) = make_spec_view(
    "openspec/changes/c/tasks.md",
    "# Tasks\n\n## 1. G\n\n```md\n- [ ] 1.1 Fenced\n```\n",
    dialects[:],
  )
  let tf_proj = @openspec.task_groups_of_view(tf_v, tf_t)
  let (ti_t, ti_v) = make_spec_view(
    "openspec/changes/c/tasks.md",
    "# Tasks\n\n## 1. G\n\n    - [ ] 1.1 Indented\n",
    dialects[:],
  )
  let ti_proj = @openspec.task_groups_of_view(ti_v, ti_t)
  let lr_proj = project_fixture_spec(
    "openspec/changes/c/specs/app/demo/spec.md",
    cap,
    "# Delta\n\n## renamed requirements\n\n- FROM: A\n- TO: B\n",
    dialects[:],
  )
  let l1_proj = project_fixture_spec(
    "openspec/changes/c/specs/app/demo/spec.md",
    cap,
    "# Delta\n\n## RENAMED Requirements\n\n- FROM: A\n\n# Appendix\n\n- TO: B\n",
    dialects[:],
  )
  let (et_t, et_v) = make_spec_view(
    "openspec/changes/c/tasks.md",
    "# Tasks\n\n## 1. G\n\n- [😀] ab\n- [ ]😀\n- [ ] 1.1\tTask\n",
    dialects[:],
  )
  let et_proj = @openspec.task_groups_of_view(et_v, et_t)

  @expect.expect_all(s => {
    s.expect(rf_proj.deltas[0].renames.length()).to_equal(0)
    s.expect(ri_proj.deltas[0].renames.length()).to_equal(0)
    s.expect(tf_proj[0].tasks.length()).to_equal(0)
    s.expect(ti_proj[0].tasks.length()).to_equal(0)
    s.expect(lr_proj.deltas[0].renames.length()).to_equal(1)
    s.expect(lr_proj.deltas[0].renames[0].from.to_string()).to_equal("A")
    s.expect(lr_proj.deltas[0].renames[0].to.to_string()).to_equal("B")
    s.expect(l1_proj.deltas[0].renames.length()).to_equal(0)
    s.expect(l1_proj.deltas[0].incomplete_renames.length()).to_equal(1)
    s.expect(et_proj[0].tasks.length()).to_equal(2)
    s.expect(et_proj[0].tasks[0].text).to_equal("ab")
    s.expect(et_proj[0].tasks[0].done).to_equal(false)
    s
    .expect(et_proj[0].tasks[1].number.map(n => n.to_string()))
    .to_equal(Some("1.1"))
    s.expect(et_proj[0].tasks[1].text).to_equal("Task")
  })

  // Hand-authored native bundle fixture (PROJ-2).
  let native_files : Array[(String, String)] = [
    ("index.md", "---\nokf_version: \"0.3\"\n---\n"),
    (
      "specs/demo.md", "---\ntype: Requirements Specification\nbaseline: current\ncapability: app/demo\n---\n# Demo\n\n## Purpose\nDemo purpose.\n",
    ),
    (
      "reqs/save.md", "---\ntype: Requirement\ncapability: app/demo\nrequirement: Save\n---\nThe store SHALL save.\n",
    ),
    (
      "reqs/named.md", "---\ntype: Scenario\ncapability: app/demo\nrequirement: Save\nscenario: Named case\n---\n- **WHEN** saving\n- **THEN** saved\n",
    ),
    (
      "reqs/fallback.md", "---\ntype: Scenario\ncapability: app/demo\nrequirement: Save\n---\n- **WHEN** fallback\n- **THEN** works\n",
    ),
  ]
  let native_bundle = @knowledge.load_bundle(
    @okf.DocumentSet::of_texts(native_files),
    profiles=[profile],
  )
  let native_view = @openspec.view(native_bundle, profile~)
  @expect.expect_all(s => {
    s.expect(native_view.specs.length()).to_equal(1)
    s.expect(native_view.specs[0].requirements.length()).to_equal(1)
    let r = native_view.specs[0].requirements[0]
    s.expect(r.name.to_string()).to_equal("Save")
    s.expect(r.scenarios.length()).to_equal(2)
    s
    .expect(
      r.scenarios.iter().any(sc => sc.name == "Named case" && sc.line == 5),
    )
    .to_be_true()
    s
    .expect(r.scenarios.iter().any(sc => sc.name == "fallback" && sc.line == 4))
    .to_be_true()
  })
}
