///|
/// Property-based laws for the Rego classifier tier (Task 2.7 / TEST-1, TIER-2..5,
/// LIMIT-1, LAYER-1). Every law uses explicit seeds, case counts, size limits,
/// and domain-preserving shrinkers via `@quickcheck.Arbitrary` and `@shrink.Shrink`.

///|
fn rcl_origin(path : String) -> @packs.PackOrigin {
  @packs.PackOrigin(path) catch {
    _ => abort("valid pack origin")
  }
}

///|
fn rcl_rule(name : String) -> @knowledge.RuleName {
  @knowledge.RuleName(name) catch {
    _ => abort("valid rule name")
  }
}

///|
fn rcl_label(name : String) -> @okf.BundleLabel {
  @okf.BundleLabel(name) catch {
    _ => abort("valid bundle label")
  }
}

///|
fn rcl_budget(n : Int32) -> @vm.StepBudget {
  @vm.StepBudget(n) catch {
    _ => abort("valid positive step budget: \{n}")
  }
}

///|
fn rcl_fkey(name : String) -> @view.FactKey {
  @view.FactKey(name) catch {
    _ => abort("valid fact key")
  }
}

///|
#derive(Debug)
priv struct RegoDocCase {
  title_idx : UInt32
  sections : ReadOnlyArray[(UInt32, UInt32)]
}

///|
impl @quickcheck.Arbitrary for RegoDocCase with fn arbitrary(size, state) {
  let title_idx : UInt32 = @quickcheck.Arbitrary::arbitrary(size, state)
  let raw : ReadOnlyArray[(UInt32, UInt32)] = @quickcheck.Arbitrary::arbitrary(
    if size > 4 {
      4
    } else {
      size
    },
    state,
  )
  let sections = if raw.is_empty() {
    ReadOnlyArray::from_array([(0U, 1U)])
  } else {
    raw
  }
  { title_idx, sections, }
}

///|
impl @shrink.Shrink for RegoDocCase with fn shrink(self) {
  @shrink.Shrink::shrink((self.title_idx, self.sections)).filter_map(p => {
    if p.1.is_empty() {
      None
    } else {
      Some({ title_idx: p.0, sections: p.1, })
    }
  })
}

///|
let rcl_words : ReadOnlyArray[String] = [
  "Alpha", "Beta", "Gamma", "Delta", "Warning", "Note", "Step",
]

///|
fn RegoDocCase::render(
  self : RegoDocCase,
  doc_type~ : String = "Runbook",
) -> String {
  let wn = rcl_words.length().reinterpret_as_uint()
  let title = rcl_words[(self.title_idx % wn).reinterpret_as_int()]
  let buf = StringBuilder()
  buf.write_string("---\ntype: \{doc_type}\n---\n# \{title}\n")
  for i, pair in self.sections {
    let w1 = rcl_words[(pair.0 % wn).reinterpret_as_int()]
    let w2 = rcl_words[(pair.1 % wn).reinterpret_as_int()]
    buf.write_string("\n## \{w1} \{i}\n\nBody \{w2} line.\n")
  }
  buf.to_string()
}

///|
#derive(Debug)
priv struct BudgetPlanCase {
  total_raw : UInt32
  specs : ReadOnlyArray[(UInt32, Bool)]
}

///|
impl @quickcheck.Arbitrary for BudgetPlanCase with fn arbitrary(size, state) {
  let total_raw : UInt32 = @quickcheck.Arbitrary::arbitrary(size, state)
  let raw : ReadOnlyArray[(UInt32, Bool)] = @quickcheck.Arbitrary::arbitrary(
    if size > 6 {
      6
    } else {
      size
    },
    state,
  )
  let specs = if raw.is_empty() {
    ReadOnlyArray::from_array([(500U, false)])
  } else {
    raw
  }
  { total_raw, specs, }
}

///|
impl @shrink.Shrink for BudgetPlanCase with fn shrink(self) {
  @shrink.Shrink::shrink((self.total_raw, self.specs)).filter_map(p => {
    if p.1.is_empty() {
      None
    } else {
      Some({ total_raw: p.0, specs: p.1, })
    }
  })
}

///|
test "law: Rego classifier gives equal facts for equal input and is isolated from unrelated documents (with lexicon control)" {
  let pack = @packs.PackLoad::read(
    rcl_origin("rules/det.yaml"),
    (
      #|pack: det
      #|classify:
      #|  - name: mark-secs
      #|    rego: |
      #|      package det
      #|      facts := [
      #|        {"part": p.key, "key": "seen-sec", "value": sprintf("%s@%d", [p.title, time.now_ns()])}
      #|        | some p in input.parts; p.kind == "section"; p.level == 2
      #|      ]
      #|
    ),
  )
  let plan = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[PackSource(pack)]),
    [],
  )
  @expect.for_all(
    (d : RegoDocCase) => {
      let text = d.render()
      let kb1 = @okf.discover(
        @okf.DocumentSet::of_texts([
          ("ops/index.md", "---\nokf_version: \"0.3\"\n---\n"),
          ("ops/target.md", text),
          ("ops/other.md", "---\ntype: Runbook\n---\n# Other A\n\n## X\n"),
        ]),
      )
      let kb2 = @okf.discover(
        @okf.DocumentSet::of_texts([
          ("ops/index.md", "---\nokf_version: \"0.3\"\n---\n"),
          ("ops/target.md", text),
          (
            "ops/other.md", "---\ntype: Runbook\n---\n# Completely Changed Other\n\n## Y\n\n## Z\n\nExtra text.\n",
          ),
        ]),
      )
      let b1 = kb1.bundles()[0]
      let b2 = kb2.bundles()[0]
      let p = @okf.BundlePath("/target.md")
      let v1a = plan.view_of(b1, b1.document(p).unwrap()).view()
      let v1b = plan.view_of(b1, b1.document(p).unwrap()).view()
      let v2 = plan.view_of(b2, b2.document(p).unwrap()).view()
      @expect.expect_all(s => {
        s.expect(v1a).to_equal(v1b)
        s.expect(v1a).to_equal(v2)
      })
    },
    seed=2026120801UL,
    count=20U,
    max_size=4U,
  )

  // Control: changing the EARS lexicon changes the EARS facts in the input of a
  // Rego classifier after the EARS classifier and changes the view.
  let spec_text =
    #|# demo Specification
    #|
    #|## Purpose
    #|Demo.
    #|
    #|## Requirements
    #|
    #|### Requirement: Save
    #|Store SHALL save.
    #|
    #|#### Scenario: Works
    #|- **WHEN** a user saves
    #|- **THEN** it saves
    #|
  let read_ears_pack = @packs.PackLoad::read(
    rcl_origin("rules/read-ears.yaml"),
    (
      #|pack: read-ears
      #|classify:
      #|  - name: copy-ears-roles
      #|    rego: |
      #|      package rears
      #|      facts := [
      #|        {"part": r.part, "start": r.start, "end": r.end, "key": "saw-role", "value": role}
      #|        | some r in input.ranges; some role in r.facts["ears-role"]
      #|      ]
      #|
    ),
  )
  let lex = @ears.Lexicon(systems=[@ears.Phrase("Store")])
  let prof_plain = @openspec.OpenSpecProfile()
  let prof_lex = @openspec.OpenSpecProfile(lexicon=lex)
  let kb_plain = @knowledge.discover(
    @okf.DocumentSet::of_texts([
      ("openspec/index.md", "---\nokf_version: \"0.3\"\n---\n"),
      ("openspec/config.yaml", "schema: spec-driven\n"),
      ("openspec/specs/demo/spec.md", spec_text),
    ]),
    profiles=[prof_plain],
  )
  let kb_lex = @knowledge.discover(
    @okf.DocumentSet::of_texts([
      ("openspec/index.md", "---\nokf_version: \"0.3\"\n---\n"),
      ("openspec/config.yaml", "schema: spec-driven\n"),
      ("openspec/specs/demo/spec.md", spec_text),
    ]),
    profiles=[prof_lex],
  )
  let plan_plain = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[
      ProfileSource(prof_plain),
      PackSource(read_ears_pack),
    ]),
    [],
  )
  let plan_lex = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[
      ProfileSource(prof_lex),
      PackSource(read_ears_pack),
    ]),
    [],
  )
  let b_plain = kb_plain.bundles()[0]
  let b_lex = kb_lex.bundles()[0]
  let sp = @okf.BundlePath("/specs/demo/spec.md")
  let v_plain = plan_plain
    .view_of(b_plain, b_plain.document(sp).unwrap())
    .view()
  let v_lex = plan_lex.view_of(b_lex, b_lex.document(sp).unwrap()).view()
  @expect.expect(v_plain == v_lex).to_equal(false)
}

///|
test "law: failed Rego classifier equals no-op with same grant plus classifier-problem across every (Rego, Pattern, Code) order" {
  let perms : ReadOnlyArray[(Int32, Int32, Int32)] = [
    (0, 1, 2),
    (0, 2, 1),
    (1, 0, 2),
    (1, 2, 0),
    (2, 0, 1),
    (2, 1, 0),
  ]
  let pat_pack = @packs.RulePack(
    rcl_origin("rules/pat.yaml"),
    (
      #|pack: pat
      #|classify:
      #|  - name: sec-pat
      #|    match: { kind: section, level: 2 }
      #|    assert: { type: PatSec }
      #|
    ),
  )
  let code_cls = @view.FnClassifier(name="code-sec", run=inp => {
    let out : Array[@view.Fact] = []
    for p in inp.outline().all_parts() {
      if p.kind() is Section(level=2) {
        out.push(
          @view.Fact(target=Part(p.key()), key=rcl_fkey("code-saw"), value="ok"),
        )
      }
    }
    ReadOnlyArray::from_array(out[:])
  })
  let fail_compiled = @packs.CompiledRegoClassifier::compile(
    name=rcl_rule("bad-rego"),
    source=@packs.RegoClassifierSource::rule_file(rcl_origin("rules/bad.yaml")),
    module_source="package bad\nfacts := 123\n",
    own_budget=rcl_budget(250),
  )
  let noop_compiled = @packs.CompiledRegoClassifier::compile(
    name=rcl_rule("bad-rego"),
    source=@packs.RegoClassifierSource::rule_file(rcl_origin("rules/bad.yaml")),
    module_source="package noop\nfacts := []\n",
    own_budget=rcl_budget(250),
  )
  let tail_compiled = @packs.CompiledRegoClassifier::compile(
    name=rcl_rule("tail-rego"),
    source=@packs.RegoClassifierSource::rule_file(rcl_origin("rules/tail.yaml")),
    module_source="package tail\nfacts := [{\"part\": \"0\", \"key\": \"tail\", \"value\": \"ok\"}]\n",
    own_budget=rcl_budget(250),
  )
  let limits = @packs.RegoClassifierLimits(total_view_steps=500L)
  let text = @text.document_text("# Root\n\n## One\n\nBody.\n")
  let outline = @markdown.default_registry().outline_for_path("/doc.md", text)
  let subject = @view.Subject::Unbound(
    at=InWorkspace(@resource.WorkspacePath("doc.md")),
  )

  for perm in perms {
    let order = [perm.0, perm.1, perm.2]
    let vb_fail = @packs.ViewStepBudget(limits)
    let vb_noop = @packs.ViewStepBudget(limits)
    let list_fail : Array[(&@view.Classifier, @view.FactOrigin)] = []
    let list_noop : Array[(&@view.Classifier, @view.FactOrigin)] = []
    for kind in order {
      match kind {
        0 => {
          list_fail.push(
            (
              @packs.without_classifier_problems(
                fail_compiled.for_view(view_budget=vb_fail),
              ),
              PolicyRoot,
            ),
          )
          list_noop.push(
            (
              @packs.without_classifier_problems(
                noop_compiled.for_view(view_budget=vb_noop),
              ),
              PolicyRoot,
            ),
          )
        }
        1 => {
          let p1 = @packs.without_classifier_problems(
            pat_pack.classifiers()[0].to_classifier(),
          )
          let p2 = @packs.without_classifier_problems(
            pat_pack.classifiers()[0].to_classifier(),
          )
          list_fail.push((p1, PolicyRoot))
          list_noop.push((p2, PolicyRoot))
        }
        _ => {
          list_fail.push(
            (@packs.without_classifier_problems(code_cls), BuiltIn),
          )
          list_noop.push(
            (@packs.without_classifier_problems(code_cls), BuiltIn),
          )
        }
      }
    }
    list_fail.push(
      (
        @packs.without_classifier_problems(
          tail_compiled.for_view(view_budget=vb_fail),
        ),
        PolicyRoot,
      ),
    )
    list_noop.push(
      (
        @packs.without_classifier_problems(
          tail_compiled.for_view(view_budget=vb_noop),
        ),
        PolicyRoot,
      ),
    )
    let v_fail = @view.build_view(
      subject~,
      text~,
      outline~,
      classifiers=list_fail[:],
    )
    let v_noop = @view.build_view(
      subject~,
      text~,
      outline~,
      classifiers=list_noop[:],
    )
    let non_problem_facts = (v : @view.ResourceView) => {
      v
      .facts()
      .iter()
      .filter(f => f.key() != @packs.classifier_problem_key())
      .collect()
    }
    @expect.expect_all(s => {
      s.expect(vb_fail.remaining()).to_equal(vb_noop.remaining())
      s.expect(non_problem_facts(v_fail)).to_equal(non_problem_facts(v_noop))
      s
      .expect(v_fail.values_of(Whole, @packs.classifier_problem_key()).length())
      .to_equal(1)
      s
      .expect(v_noop.values_of(Whole, @packs.classifier_problem_key()).length())
      .to_equal(0)
    })
  }
}

///|
test "law: no output of a Rego classifier makes build_view return an error" {
  let outputs : ReadOnlyArray[String] = [
    "42", "\"string\"", "true", "{}", "[1, 2]", "[{\"part\": \"99\", \"key\": \"k\", \"value\": \"v\"}]",
    "[{\"part\": \"0\", \"key\": \"k\", \"value\": 1}]", "[{\"part\": \"0\", \"key\": \"k\", \"value\": \"\"}]",
    "[{\"part\": \"0\", \"key\": \"\", \"value\": \"v\"}]", "[{\"part\": \"0\", \"key\": \"k\", \"value\": \"v\", \"origin\": \"built-in\"}]",
    "[{\"part\": \"0\", \"start\": 0, \"key\": \"k\", \"value\": \"v\"}]", "[{\"part\": \"0\", \"start\": -1, \"end\": 2, \"key\": \"k\", \"value\": \"v\"}]",
    "[{\"part\": \"0\", \"start\": 0, \"end\": 9999, \"key\": \"k\", \"value\": \"v\"}]",
    "[{\"part\": \"0\", \"key\": \"k\", \"value\": \"ok\"}]", "[]",
  ]
  let text = @text.document_text("# Title\n\nBody.\n")
  let outline = @markdown.default_registry().outline_for_path("/a.md", text)
  let subject = @view.Subject::Unbound(
    at=InWorkspace(@resource.WorkspacePath("a.md")),
  )
  @expect.for_all(
    (seed : UInt32) => {
      let idx = (seed % outputs.length().reinterpret_as_uint()).reinterpret_as_int()
      let expr = outputs[idx]
      let cls = @packs.RegoClassifier::from_source(
        name=rcl_rule("fuzz-out"),
        source=@packs.RegoClassifierSource::rule_file(
          rcl_origin("rules/f.yaml"),
        ),
        module_source="package f\nfacts := \{expr}\n",
      )
      let res : Result[@view.ResourceView, @view.ViewError] = Ok(
        @view.build_view(subject~, text~, outline~, classifiers=[
          (@packs.without_classifier_problems(cls), PolicyRoot),
        ]),
      ) catch {
        e => Err(e)
      }
      @expect.expect(res is Ok(_)).to_equal(true)
    },
    seed=2026120802UL,
    count=30U,
    max_size=15U,
  )
}

///|
test "law: pass order, PolicyRoot trust isolation, and PolicyRoot rule stability without permit" {
  let root_pack = @packs.PackLoad::read(
    rcl_origin("rules/root.yaml"),
    (
      #|pack: root
      #|classify:
      #|  - name: root-before
      #|    rego: |
      #|      package rb
      #|      facts := [
      #|        {"part": p.key, "key": "saw-later", "value": "yes"}
      #|        | some p in input.parts; "Later" in p.facts.type
      #|      ]
      #|  - name: root-later
      #|    match: { kind: section, level: 2 }
      #|    assert: { type: Later }
      #|  - name: root-after
      #|    rego: |
      #|      package ra
      #|      facts := [
      #|        {"part": p.key, "key": "saw-after", "value": "yes"}
      #|        | some p in input.parts; "Later" in p.facts.type
      #|      ]
      #|rules:
      #|  - name: root-needs-warning
      #|    severity: error
      #|    weight: 10
      #|    select: { type: Runbook }
      #|    parts: { of: { type: Warning }, min: 1 }
      #|
    ),
  )
  let bundle_pack = @packs.PackLoad::read(
    rcl_origin("ops/bundle.yaml"),
    (
      #|pack: bundle-cls
      #|classify:
      #|  - name: bundle-warning
      #|    rego: |
      #|      package bw
      #|      facts := [
      #|        {"part": p.key, "key": "type", "value": "Warning"}
      #|        | some p in input.parts; p.kind == "section"; p.level == 2
      #|      ]
      #|
    ),
  )
  let cli_policy = @packs.RegoPolicyLoad::read(
    rcl_origin("rules/cli.rego"),
    (
      #|package cli
      #|# METADATA
      #|# custom:
      #|#   okf:
      #|#     classifier: cli-warning
      #|facts := [
      #|  {"part": p.key, "key": "type", "value": "Warning"}
      #|  | some p in input.parts; p.kind == "section"
      #|]
      #|
    ),
  )
  let clock = @okf.FixedClock(@okf.Instant::of_millis(0L))
  @expect.for_all(
    (d : RegoDocCase) => {
      let kb = @okf.discover(
        @okf.DocumentSet::of_texts([
          ("ops/index.md", "---\nokf_version: \"0.3\"\n---\n"),
          ("ops/run.md", d.render(doc_type="Runbook")),
        ]),
      )
      let plan_base = @packs.RulePlan::merge(
        [],
        @packs.PolicyLayer(sources=[PackSource(root_pack)]),
        [],
      )
      let plan_lower = @packs.RulePlan::merge(
        [],
        @packs.PolicyLayer(sources=[PackSource(root_pack)]),
        [
          @packs.Layer::bundle(rcl_label("ops"), sources=[
            PackSource(bundle_pack),
          ]),
          @packs.Layer::command_line(sources=[RegoSource(cli_policy)]),
        ],
      )
      let b = kb.bundles()[0]
      let doc = b.document(@okf.BundlePath("/run.md")).unwrap()
      let v_base = plan_base.view_of(b, doc).view()
      let v_lower = plan_lower.view_of(b, doc).view()

      let val_base = plan_base.validate_with_selections(kb, clock)
      let val_lower = plan_lower.validate_with_selections(kb, clock)
      let dk = @okf.DocKey::of(b, doc)
      let rname = rcl_rule("root-needs-warning")
      let f_base = val_base.report().of_rule(rname)
      let f_lower = val_lower.report().of_rule(rname)
      @expect.expect_all(s => {
        s
        .expect(
          v_base.parts_matching([(rcl_fkey("saw-later"), "yes")]).is_empty(),
        )
        .to_equal(true)
        s
        .expect(
          v_base.parts_matching([(rcl_fkey("saw-after"), "yes")]).length(),
        )
        .to_equal(d.sections.length())
        s
        .expect(v_base.trusted_by(PolicyRoot).facts())
        .to_equal(v_lower.trusted_by(PolicyRoot).facts())
        s
        .expect(val_base.selections_for(dk))
        .to_equal(val_lower.selections_for(dk))
        s.expect(f_base.length()).to_equal(f_lower.length())
        s
        .expect(f_base.map(f => f.severity))
        .to_equal(f_lower.map(f => f.severity))
      })
    },
    seed=2026120803UL,
    count=15U,
    max_size=4U,
  )
}

///|
test "law: Rego classifier input hides untrusted facts, origins, and classifier-problem; view step total never exceeded" {
  let text = @text.document_text("# Title\n\n## Sec\n\nBody.\n")
  let outline = @markdown.default_registry().outline_for_path("/a.md", text)
  let subject = @view.Subject::Unbound(
    at=InWorkspace(@resource.WorkspacePath("a.md")),
  )
  let captured_json : Ref[String] = { val: "", }
  let spy_root = @view.FnClassifier(name="spy-root", run=inp => {
    captured_json.val = @packs.build_rego_classifier_input(inp).to_json_string()
    []
  })
  let pk0 = @view.PartKey("0")
  let seed_bundle = @view.FnClassifier(name="seed-bundle", run=_ => {
    [
      @view.Fact(
        target=Part(pk0),
        key=rcl_fkey("bundle-secret"),
        value="hidden",
      ),
    ]
  })
  let seed_prob = @view.FnClassifier(name="seed-prob", run=_ => {
    [
      @view.Fact(
        target=Whole,
        key=@packs.classifier_problem_key(),
        value="some-failure",
      ),
    ]
  })
  let _ = @view.build_view(subject~, text~, outline~, classifiers=[
    (
      @packs.without_classifier_problems(seed_bundle),
      BundleLayer(@view.LayerLabel("ops")),
    ),
    (@packs.without_classifier_problems(seed_prob), PolicyRoot),
    (@packs.without_classifier_problems(spy_root), PolicyRoot),
  ])
  @expect.expect_all(s => {
    s.expect(captured_json.val.contains("bundle-secret")).to_equal(false)
    s.expect(captured_json.val.contains("classifier-problem")).to_equal(false)
    s.expect(captured_json.val.contains("\"origin\"")).to_equal(false)
  })

  @expect.for_all(
    (c : BudgetPlanCase) => {
      let total = 500L + (c.total_raw % 5000U).to_int64()
      let limits = @packs.RegoClassifierLimits(
        per_classifier_steps=1500,
        total_view_steps=total,
      )
      let vb_root_only = @packs.ViewStepBudget(limits)
      let vb_with_bundle = @packs.ViewStepBudget(limits)
      let root_clss : Array[(&@view.Classifier, @view.FactOrigin)] = []
      let full_clss : Array[(&@view.Classifier, @view.FactOrigin)] = []
      let root_seed = @packs.CompiledRegoClassifier::compile(
        name=rcl_rule("root-seed"),
        source=@packs.RegoClassifierSource::rule_file(
          rcl_origin("rules/root.yaml"),
        ),
        module_source="package rseed\nfacts := [{\"part\": \"0\", \"key\": \"root-ok\", \"value\": \"yes\"}]\n",
        own_budget=rcl_budget(200),
      )
      root_clss.push(
        (
          @packs.without_classifier_problems(
            root_seed.for_view(view_budget=vb_root_only),
          ),
          PolicyRoot,
        ),
      )
      full_clss.push(
        (
          @packs.without_classifier_problems(
            root_seed.for_view(view_budget=vb_with_bundle),
          ),
          PolicyRoot,
        ),
      )
      for i, sp in c.specs {
        let (b_raw, is_bi) = sp
        let b = 200 + (b_raw % 2000U).reinterpret_as_int()
        let src = if is_bi {
          @packs.RegoClassifierSource::built_in_profile("openspec") catch {
            _ => abort("valid profile")
          }
        } else {
          @packs.RegoClassifierSource::rule_file(rcl_origin("rules/f\{i}.yaml"))
        }
        let compiled = @packs.CompiledRegoClassifier::compile(
          name=rcl_rule("c-\{i}"),
          source=src,
          module_source="package p\{i}\nfacts := []\n",
          own_budget=rcl_budget(b),
        )
        let origin : @view.FactOrigin = if is_bi {
          BuiltIn
        } else if i % 2 == 0 {
          PolicyRoot
        } else {
          BundleLayer(@view.LayerLabel("ops"))
        }
        if !(origin is BundleLayer(_)) {
          root_clss.push(
            (
              @packs.without_classifier_problems(
                compiled.for_view(view_budget=vb_root_only),
              ),
              origin,
            ),
          )
        }
        full_clss.push(
          (
            @packs.without_classifier_problems(
              compiled.for_view(view_budget=vb_with_bundle),
            ),
            origin,
          ),
        )
      }
      // Also attach a heavy BundleLayer classifier that exhausts any remaining budget.
      let heavy_bundle = @packs.CompiledRegoClassifier::compile(
        name=rcl_rule("bundle-exhaust"),
        source=@packs.RegoClassifierSource::rule_file(
          rcl_origin("docs/heavy.yaml"),
        ),
        module_source="package bheavy\nfacts := [{\"part\": \"0\", \"key\": \"b\", \"value\": \"x\"} | some x in numbers.range(1, 500)]\n",
        own_budget=rcl_budget(1500),
      )
      full_clss.push(
        (
          @packs.without_classifier_problems(
            heavy_bundle.for_view(view_budget=vb_with_bundle),
          ),
          BundleLayer(@view.LayerLabel("ops")),
        ),
      )
      let v_root_only = @view.build_view(
        subject~,
        text~,
        outline~,
        classifiers=root_clss[:],
      )
      let v_with_bundle = @view.build_view(
        subject~,
        text~,
        outline~,
        classifiers=full_clss[:],
      )
      @expect.expect_all(s => {
        s.expect(vb_with_bundle.used() <= total).to_equal(true)
        s.expect(vb_with_bundle.remaining() >= 0L).to_equal(true)
        s
        .expect(vb_with_bundle.used() + vb_with_bundle.remaining())
        .to_equal(total)
        s
        .expect(
          v_with_bundle
          .trusted_by(PolicyRoot)
          .values_of(Part(pk0), rcl_fkey("root-ok")),
        )
        .to_equal(
          v_root_only
          .trusted_by(PolicyRoot)
          .values_of(Part(pk0), rcl_fkey("root-ok")),
        )
      })
    },
    seed=2026120804UL,
    count=20U,
    max_size=6U,
  )
}
