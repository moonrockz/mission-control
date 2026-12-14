///|
fn rc_osp_view(
  rel_path : String,
  content : String,
  extra_classifiers~ : Array[(&@view.Classifier, @view.FactOrigin)] = [],
) -> (@text.DocumentText, @view.ResourceView) raise {
  let profile = @openspec.OpenSpecProfile()
  let set = @okf.DocumentSet::of_texts([(rel_path, content)])
  let bundle = @knowledge.load_bundle(set, profiles=[profile])
  let bp = @okf.BundlePath("/" + rel_path)
  let doc = bundle.document(bp).unwrap()
  let text = @text.document_text(doc.text())
  let registry = @markdown.default_registry()
  let subject = @view.Subject::Unbound(
    at=InWorkspace(@resource.WorkspacePath(rel_path)),
  )
  let clss : Array[(&@view.Classifier, @view.FactOrigin)] = []
  for pair in extra_classifiers {
    clss.push(pair)
  }
  for c in @openspec.openspec_classifiers() {
    clss.push((c, BuiltIn))
  }
  let outcome = @knowledge.document_view(
    doc,
    subject~,
    registry~,
    classifiers=clss[:],
  )
  (text, outcome.view())
}

///|
test "Task 3.1 REN-1: openspec-renames classifies worked example, lowercase heading, backticks, code blocks, L1 heading, and empty names" {
  let delta_md =
    #|# Spec Delta
    #|
    #|## ADDED Requirements
    #|
    #|- FROM: Outside Renamed
    #|- TO: Should Ignore
    #|
    #|## renamed requirements
    #|
    #|- FROM: Old name
    #|- FROM: `### Requirement: Legacy export`
    #|- FROM:
    #|- TO: `Requirement: New export`
    #|- TO: Orphan target
    #|
    #|FROM: Plain one
    #|TO: Plain two
    #|
    #|```markdown
    #|- FROM: Fenced A
    #|- TO: Fenced B
    #|```
    #|
    #|    - FROM: Indented A
    #|    - TO: Indented B
    #|
    #|- FROM: Split before L1
    #|
    #|# Appendix
    #|
    #|- TO: Split after L1
    #|
  let (text, view) = rc_osp_view(
    "changes/add-thing/specs/app/gates/spec.md", delta_md,
  )
  let model = @openspec.SpecModel::of_view(view, text)
  let from_key = @view.FactKey("rename-from")
  let to_key = @view.FactKey("rename-to")

  // Verify every emitted rename fact carries BuiltIn origin.
  let mut saw_from = 0
  let mut saw_to = 0
  for part in view.outline().all_parts() {
    for pair in view.ranges_in(part.key(), from_key) {
      saw_from += 1
      @expect.expect(
        view.origins_of(Within(part.key(), pair.0), from_key, pair.1),
      ).to_equal([@view.FactOrigin::BuiltIn])
    }
    for pair in view.ranges_in(part.key(), to_key) {
      saw_to += 1
      @expect.expect(
        view.origins_of(Within(part.key(), pair.0), to_key, pair.1),
      ).to_equal([@view.FactOrigin::BuiltIn])
    }
  }

  let renamed_deltas = model.deltas
    .iter()
    .filter(d => d.op is Renamed)
    .collect()
  @expect.expect(renamed_deltas.length()).to_equal(1)
  let rd = renamed_deltas[0]
  @expect.expect_all(s => {
    s.expect(saw_from).to_equal(4)
    s.expect(saw_to).to_equal(3)
    s.expect(rd.renames.length()).to_equal(2)
    s.expect(rd.renames[0].from.to_string()).to_equal("Legacy export")
    s.expect(rd.renames[0].to.to_string()).to_equal("New export")
    s.expect(rd.renames[0].line).to_equal(11)
    s.expect(rd.renames[1].from.to_string()).to_equal("Plain one")
    s.expect(rd.renames[1].to.to_string()).to_equal("Plain two")
    s.expect(rd.renames[1].line).to_equal(16)
    s.expect(rd.incomplete_renames.length()).to_equal(3)
    s
    .expect(rd.incomplete_renames[0])
    .to_equal(
      @openspec.IncompleteRename::MissingTo(
        from=@openspec.RequirementName("Old name"),
        line=10,
      ),
    )
    s
    .expect(rd.incomplete_renames[1])
    .to_equal(
      @openspec.IncompleteRename::MissingFrom(
        to=@openspec.RequirementName("Orphan target"),
        line=14,
      ),
    )
    s
    .expect(rd.incomplete_renames[2])
    .to_equal(
      @openspec.IncompleteRename::MissingTo(
        from=@openspec.RequirementName("Split before L1"),
        line=27,
      ),
    )
  })
}

///|
test "Task 3.1 TRUST-1 & LIMIT-1: pack-origin rename-from is ignored and bundle total exhaustion does not block openspec-renames" {
  let no_rename_delta =
    #|# Spec Delta
    #|
    #|## RENAMED Requirements
    #|
    #|Just prose here.
    #|
  let fake_rename_pack = @packs.RulePack(
    @packs.PackOrigin("rules/fake-rename.yaml"),
    (
      #|pack: fake-rename
      #|classify:
      #|  - name: inject-rename
      #|    rego: |
      #|      package fakeren
      #|      facts := [
      #|        {"part": l.part, "start": l.start, "end": l.end, "key": "rename-from", "value": "Spoofed"}
      #|        | some l in input.lines; l.text == "Just prose here."
      #|      ]
      #|
    ),
  )
  let (text1, view1) = rc_osp_view(
    "changes/c1/specs/cap/spec.md",
    no_rename_delta,
    extra_classifiers=[
      (
        fake_rename_pack.classifiers()[0].to_classifier(),
        @view.FactOrigin::BundleLayer(@view.LayerLabel("product")),
      ),
    ],
  )
  let model1 = @openspec.SpecModel::of_view(view1, text1)
  @expect.expect_all(s => {
    s.expect(model1.deltas.length()).to_equal(1)
    s.expect(model1.deltas[0].renames.is_empty()).to_equal(true)
    s.expect(model1.deltas[0].incomplete_renames.is_empty()).to_equal(true)
  })

  // Bundle Rego classifier uses the entire ViewStepBudget total before openspec-renames runs.
  let real_rename_delta =
    #|# Spec Delta
    #|
    #|## RENAMED Requirements
    #|
    #|- FROM: Alpha
    #|- TO: Beta
    #|
  let hog_pack = @packs.PackLoad::read(
    @packs.PackOrigin("product/.rules/hog.yaml"),
    (
      #|pack: hog
      #|classify:
      #|  - name: budget-hog
      #|    rego:
      #|      budget: 500
      #|      module: |
      #|        package hog
      #|        facts := []
      #|
    ),
  )
  let prof = @openspec.OpenSpecProfile()
  let kb = @knowledge.discover(
    @okf.DocumentSet::of_texts([
      ("product/index.md", "---\nokf_version: \"0.3\"\n---\n"),
      ("product/changes/c1/specs/cap/spec.md", real_rename_delta),
    ]),
    profiles=[prof],
  )
  let plan = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(),
    [
      @packs.Layer::bundle(@okf.BundleLabel("product"), sources=[
        PackSource(hog_pack),
        ProfileSource(prof),
      ]),
    ],
    limits=@packs.RegoClassifierLimits(total_view_steps=500L),
  )
  let b = kb.bundles()[0]
  let doc = b
    .document(@okf.BundlePath("/changes/c1/specs/cap/spec.md"))
    .unwrap()
  let v = plan.view_of(b, doc).view()
  let m = @openspec.SpecModel::of_view(v, @text.document_text(doc.text()))
  @expect.expect_all(s => {
    s.expect(m.deltas.length()).to_equal(1)
    s.expect(m.deltas[0].renames.length()).to_equal(1)
    s.expect(m.deltas[0].renames[0].from.to_string()).to_equal("Alpha")
    s.expect(m.deltas[0].renames[0].to.to_string()).to_equal("Beta")
    s
    .expect(v.values_of(Whole, @packs.classifier_problem_key()).is_empty())
    .to_equal(true)
  })
}

///|
test "Task 3.2 TASK-1: openspec-tasks classifies emojis, tabs, stars, spaces, code blocks, and ignores pack task-done" {
  let tasks_md =
    #|# Tasks
    #|
    #|- [ ] Write the docs
    #|
    #|## 1. Core
    #|
    #|- [😀] Emoji mark
    #|- [ ]😀
    #|* [X] 2.1 Add the module
    #|- [~] 2.2 Wait for the review
    #|- [ ] 1. Write the docs
    #|- [ ] 1.1	Tab after number
    #|- [ ] 1.2
    #|- [ ]   
    #|
    #|```markdown
    #|- [ ] 9.9 Fenced task
    #|```
    #|
    #|    - [ ] 9.8 Indented task
    #|
    #|## 2. Empty group
    #|
  let (text, view) = rc_osp_view("changes/add-thing/tasks.md", tasks_md)
  let groups = @openspec.task_groups_of_view(view, text)
  let done_key = @view.FactKey("task-done")
  let text_key = @view.FactKey("task-text")

  // Verify `- [ ]   ` (3 spaces after mark) has `task-done: false` and NO `task-text`.
  let mut blank_task_has_done = false
  let mut blank_task_has_text = false
  for part in view.outline().all_parts() {
    for pair in view.ranges_in(part.key(), done_key) {
      let line_1based = text.line_column_of(pair.0.start()).line + 1
      if line_1based == 14 {
        blank_task_has_done = pair.1 == "false"
        for tp in view.ranges_in(part.key(), text_key) {
          if tp.0 == pair.0 {
            blank_task_has_text = true
          }
        }
      }
    }
  }

  @expect.expect_all(s => {
    s.expect(blank_task_has_done).to_equal(true)
    s.expect(blank_task_has_text).to_equal(false)
    s.expect(groups.length()).to_equal(3)
    // Group 0: leading headingless group.
    s.expect(groups[0].heading).to_equal(None)
    s.expect(groups[0].tasks.length()).to_equal(1)
    s.expect(groups[0].tasks[0].text).to_equal("Write the docs")
    s.expect(groups[0].tasks[0].done).to_equal(false)
    // Group 1: `1. Core` with 7 tasks (`- [ ]😀` and code blocks excluded).
    s.expect(groups[1].heading).to_equal(Some("1. Core"))
    s.expect(groups[1].tasks.length()).to_equal(7)
    // Task 0: emoji in check box.
    s.expect(groups[1].tasks[0].done).to_equal(false)
    s.expect(groups[1].tasks[0].text).to_equal("Emoji mark")
    // Task 1: `* [X] 2.1 Add the module`.
    s.expect(groups[1].tasks[1].done).to_equal(true)
    s
    .expect(groups[1].tasks[1].number.map(n => n.to_string()))
    .to_equal(Some("2.1"))
    s.expect(groups[1].tasks[1].text).to_equal("Add the module")
    // Task 2: `- [~] 2.2 Wait for the review`.
    s.expect(groups[1].tasks[2].done).to_equal(false)
    s
    .expect(groups[1].tasks[2].number.map(n => n.to_string()))
    .to_equal(Some("2.2"))
    // Task 3: `- [ ] 1. Write the docs` -> invalid TaskNumber, stays in text.
    s.expect(groups[1].tasks[3].number).to_equal(None)
    s.expect(groups[1].tasks[3].text).to_equal("1. Write the docs")
    // Task 4: tab after number `1.1\tTab after number`.
    s
    .expect(groups[1].tasks[4].number.map(n => n.to_string()))
    .to_equal(Some("1.1"))
    s.expect(groups[1].tasks[4].text).to_equal("Tab after number")
    // Task 5: number without trailing text `- [ ] 1.2`.
    s.expect(groups[1].tasks[5].number).to_equal(None)
    s.expect(groups[1].tasks[5].text).to_equal("1.2")
    // Task 6: `- [ ]   ` -> empty text, not done.
    s.expect(groups[1].tasks[6].done).to_equal(false)
    s.expect(groups[1].tasks[6].text).to_equal("")
    // Group 2: empty section `2. Empty group`.
    s.expect(groups[2].heading).to_equal(Some("2. Empty group"))
    s.expect(groups[2].tasks.is_empty()).to_equal(true)
  })

  // Pack-origin `task-done: true` on an unchecked task is ignored by `task_groups_of_view`.
  let spoof_pack = @packs.RulePack(
    @packs.PackOrigin("rules/spoof-task.yaml"),
    (
      #|pack: spoof-task
      #|classify:
      #|  - name: spoof-done
      #|    rego: |
      #|      package spooftask
      #|      facts := [
      #|        {"part": l.part, "start": l.start, "end": l.end, "key": "task-done", "value": "true"}
      #|        | some l in input.lines; startswith(l.text, "- [ ]")
      #|      ]
      #|
    ),
  )
  let (t2, v2) = rc_osp_view(
    "changes/c1/tasks.md",
    "# Tasks\n\n## 1. Work\n\n- [ ] 1.1 Unfinished\n",
    extra_classifiers=[
      (
        spoof_pack.classifiers()[0].to_classifier(),
        @view.FactOrigin::BundleLayer(@view.LayerLabel("product")),
      ),
    ],
  )
  let g2 = @openspec.task_groups_of_view(v2, t2)
  @expect.expect_all(s => {
    s.expect(g2.length()).to_equal(1)
    s.expect(g2[0].tasks.length()).to_equal(1)
    s.expect(g2[0].tasks[0].done).to_equal(false)
  })
}

///|
test "review fixes: RulePlan limits govern openspec-renames/tasks, native_requirement_of_view preserves blank lines, and empty checkboxes fail openspec-tasks-no-items" {
  // 1. Caller host limits on RulePlan govern built-in OpenSpec Rego classifiers.
  let set = @okf.DocumentSet::of_texts([
    (
      "openspec/changes/c1/tasks.md", "# Tasks\n\n## 1. Work\n\n- [ ] 1.1 Item\n",
    ),
    ("openspec/config.yaml", "schema: spec-driven\n"),
  ])
  let profile = @openspec.OpenSpecProfile()
  let bundle = @knowledge.load_bundle(
    set,
    root=@okf.StoreDir("openspec"),
    label=@okf.BundleLabel("openspec"),
    profiles=[profile],
  )
  let tight = @packs.RegoClassifierLimits(per_classifier_steps=10)
  let plan = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[ProfileSource(profile)]),
    [],
    limits=tight,
  )
  let tasks_doc = bundle
    .documents()
    .iter()
    .find_first(d => d.path().to_string() == "/changes/c1/tasks.md")
    .unwrap()
  let view = plan.view_of(bundle, tasks_doc).view()
  let probs = view.values_of(Whole, @packs.classifier_problem_key())
  @expect.expect(
    probs
    .iter()
    .any(m => m.contains("host limit of 10 steps for one classifier")),
  ).to_equal(true)

  // 2. native_requirement_of_view preserves blank lines between paragraphs (matching SpecModel::of_view).
  let body = "The system SHALL save.\n\nThe system SHALL flush.\n\n#### Scenario: Saved\n\n- **WHEN** saved\n- **THEN** flushed\n"
  let spec_md = "## Requirements\n\n### Requirement: Save\n\n" + body
  let (st, sv) = rc_osp_view("specs/cap/spec.md", spec_md)
  let spec_req = @openspec.SpecModel::of_view(sv, st).requirements[0]
  let native_md = "---\ntype: Requirement\ntitle: Save\n---\n\n" + body
  let (nt, nv) = rc_osp_view("specs/cap/req.md", native_md)
  let native_req = @openspec.native_requirement_of_view(
    nv,
    nt,
    name=@openspec.RequirementName("Save"),
    line=1,
  )
  @expect.expect(native_req.text).to_equal(spec_req.text)

  // 3. Whitespace-only `- [ ]   ` fails openspec-tasks-no-items.
  let empty_set = @okf.DocumentSet::of_texts([
    ("openspec/changes/c2/tasks.md", "# Tasks\n\n## 1. Empty\n\n- [ ]   \n"),
    ("openspec/config.yaml", "schema: spec-driven\n"),
  ])
  let empty_bundle = @knowledge.load_bundle(
    empty_set,
    root=@okf.StoreDir("openspec"),
    label=@okf.BundleLabel("openspec"),
    profiles=[profile],
  )
  let q_plan = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[
      ProfileSource(profile),
      ProfileSource(@openspec.OpenSpecQualityProfile(profile~)),
    ]),
    [],
  )
  let rep = q_plan
    .validate_with_selections(
      @okf.Knowledge([empty_bundle]),
      @okf.FixedClock(@okf.Instant::of_millis(0L)),
    )
    .report()
  @expect.expect(
    rep
    .findings()
    .iter()
    .any(f => f.rule.to_string() == "openspec-tasks-no-items"),
  ).to_equal(true)
}
