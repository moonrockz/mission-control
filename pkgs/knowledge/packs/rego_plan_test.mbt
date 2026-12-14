///|
fn rp_origin(path : String) -> @packs.PackOrigin {
  @packs.PackOrigin(path) catch {
    _ => abort("valid pack origin")
  }
}

///|
fn rp_rule(name : String) -> @knowledge.RuleName {
  @knowledge.RuleName(name) catch {
    _ => abort("valid rule name: \{name}")
  }
}

///|
fn rp_label(name : String) -> @okf.BundleLabel {
  @okf.BundleLabel(name) catch {
    _ => abort("valid bundle label: \{name}")
  }
}

///|
fn rp_fkey(name : String) -> @view.FactKey {
  @view.FactKey(name) catch {
    _ => abort("valid fact key: \{name}")
  }
}

///|
fn rp_clock() -> @okf.FixedClock {
  @okf.FixedClock(@okf.Instant::of_millis(1700000000000L))
}

///|
fn rp_knowledge(
  bundles : Array[(String, Array[(String, String)])],
  profiles~ : Array[&@knowledge.Profile] = [],
) -> @okf.Knowledge raise {
  let files : Array[(String, String)] = []
  for b in bundles {
    let (prefix, docs) = b
    files.push(("\{prefix}/index.md", "---\nokf_version: \"0.3\"\n---\n"))
    for pair in docs {
      files.push(("\{prefix}/\{pair.0}", pair.1))
    }
  }
  @knowledge.discover(@okf.DocumentSet::of_texts(files), profiles~)
}

///|
fn rp_bundle(kb : @okf.Knowledge, label : String) -> @okf.Bundle {
  for b in kb.bundles() {
    if b.label().to_string() == label {
      return b
    }
  }
  abort("bundle not found: \{label}")
}

///|
fn rp_doc(bundle : @okf.Bundle, path : String) -> @okf.Document {
  let bp = @okf.BundlePath(path) catch { _ => abort("valid path") }
  bundle.document(bp).unwrap()
}

///|
test "TIER-1 Task 2.1: YAML classify rego scalar, mapping, conflicts, and compile errors" {
  // 1. Scalar form + `in:` selector + pattern-then-rego order.
  let pack = @packs.RulePack(
    rp_origin("rules/runbooks.yaml"),
    (
      #|pack: team-runbooks
      #|classify:
      #|  - name: runbook-step
      #|    in: { type: Runbook }
      #|    match: { kind: section, level: 2, title: "Step {n}" }
      #|    assert: { type: Step }
      #|  - name: runbook-warning
      #|    in: { type: Runbook }
      #|    rego: |
      #|      package runbook
      #|      facts contains {"part": p.key, "key": "type", "value": "Warning"} if {
      #|        some p in input.parts
      #|        "Step" in p.facts.type
      #|      }
      #|  - name: runbook-custom
      #|    in: { type: Runbook }
      #|    rego:
      #|      module: |
      #|        package custom
      #|        emit := [{"part": p.key, "key": "tag", "value": "tagged"} |
      #|          some p in input.parts
      #|          "Warning" in p.facts.type
      #|        ]
      #|      rule: emit
      #|      budget: 250000
      #|
    ),
  )
  @expect.expect_all(s => {
    s.expect(pack.classifiers().length()).to_equal(3)
    s.expect(pack.classifiers()[0].is_rego()).to_equal(false)
    s.expect(pack.classifiers()[1].is_rego()).to_equal(true)
    s.expect(pack.classifiers()[2].is_rego()).to_equal(true)
    s.expect(pack.rego_classifier_count()).to_equal(2)
    s
    .expect(pack.classifiers()[1].compiled_rego().map(c => c.target_rule()))
    .to_equal(Some("facts"))
    s
    .expect(pack.classifiers()[2].compiled_rego().map(c => c.target_rule()))
    .to_equal(Some("emit"))
    s
    .expect(
      pack.classifiers()[2].compiled_rego().map(c => c.own_budget().limit()),
    )
    .to_equal(Some(250000))
  })

  // Verify execution in order and `in: { type: Runbook }` filtering.
  let kb = rp_knowledge([
    (
      "ops",
      [
        (
          "restart.md", "---\ntype: Runbook\n---\n# Restart\n\n## Step 1\n\nGo.\n",
        ),
        ("note.md", "---\ntype: Note\n---\n# Note\n\n## Step 1\n\nGo.\n"),
      ],
    ),
  ])
  let plan = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[PackSource(Loaded(pack))]),
    [],
  )
  let ops = rp_bundle(kb, "ops")
  let runbook_view = plan.view_of(ops, rp_doc(ops, "/restart.md")).view()
  let note_view = plan.view_of(ops, rp_doc(ops, "/note.md")).view()
  @expect.expect_all(s => {
    s.expect(runbook_view.parts_with(type_="Step").length()).to_equal(1)
    s.expect(runbook_view.parts_with(type_="Warning").length()).to_equal(1)
    s
    .expect(runbook_view.parts_matching([(rp_fkey("tag"), "tagged")]).length())
    .to_equal(1)
    s.expect(note_view.parts_with(type_="Warning").is_empty()).to_equal(true)
  })

  // 2. Reject `rego` combined with `match`, `assert`, `where`, `ignore-case`, naming rule & line of `rego`.
  let conflicts : Array[(String, String, Int32)] = [
    (
      "match",
      (
        #|pack: bad
        #|classify:
        #|  - name: bad-match
        #|    match: { kind: quote }
        #|    rego: |
        #|      package p
        #|      facts := []
        #|
      ),
      5,
    ),
    (
      "assert",
      (
        #|pack: bad
        #|classify:
        #|  - name: bad-assert
        #|    assert: { type: X }
        #|    rego: |
        #|      package p
        #|      facts := []
        #|
      ),
      5,
    ),
    (
      "where",
      (
        #|pack: bad
        #|classify:
        #|  - name: bad-where
        #|    where: { x: [a] }
        #|    rego: |
        #|      package p
        #|      facts := []
        #|
      ),
      5,
    ),
    (
      "ignore-case",
      (
        #|pack: bad
        #|classify:
        #|  - name: bad-ic
        #|    ignore-case: true
        #|    rego: |
        #|      package p
        #|      facts := []
        #|
      ),
      5,
    ),
  ]
  for item in conflicts {
    let (key_name, src, expected_line) = item
    let res : Result[@packs.RulePack, @packs.PackError] = Ok(
      @packs.RulePack(rp_origin("rules/bad.yaml"), src),
    ) catch {
      e => Err(e)
    }
    match res {
      Err(PackError(line~, problem=InvalidRuleKey(rname, "rego", detail))) =>
        @expect.expect_all(s => {
          s.expect(line).to_equal(expected_line)
          s.expect(rname.has_prefix("bad-")).to_equal(true)
          s.expect(detail.contains(key_name)).to_equal(true)
        })
      other =>
        fail(
          "expected InvalidRuleKey for \{key_name}, got \{@debug.to_string(other)}",
        )
    }
  }

  // 3. Missing target rule raises PackError with InvalidRego naming `facts`.
  let missing_rule : Result[@packs.RulePack, @packs.PackError] = Ok(
    @packs.RulePack(
      rp_origin("rules/missing.yaml"),
      (
        #|pack: missing
        #|classify:
        #|  - name: no-facts
        #|    rego:
        #|      module: |
        #|        package p
        #|        helper := 1
        #|
      ),
    ),
  ) catch {
    e => Err(e)
  }
  match missing_rule {
    Err(PackError(line~, problem=InvalidRego(rname, detail))) =>
      @expect.expect_all(s => {
        s.expect(line).to_equal(4)
        s.expect(rname).to_equal("no-facts")
        s.expect(detail.contains("facts")).to_equal(true)
      })
    other =>
      fail(
        "expected InvalidRego for missing target rule, got \{@debug.to_string(other)}",
      )
  }

  // 4. Rego syntax error raises PackError with InvalidRego naming the rule.
  let bad_syntax : Result[@packs.RulePack, @packs.PackError] = Ok(
    @packs.RulePack(
      rp_origin("rules/syntax.yaml"),
      (
        #|pack: syntax
        #|classify:
        #|  - name: broken-rego
        #|    rego: "package p\nfacts := [[\n"
        #|
      ),
    ),
  ) catch {
    e => Err(e)
  }
  match bad_syntax {
    Err(PackError(line~, problem=InvalidRego(rname, _))) =>
      @expect.expect_all(s => {
        s.expect(line).to_equal(4)
        s.expect(rname).to_equal("broken-rego")
      })
    other =>
      fail(
        "expected InvalidRego for syntax error, got \{@debug.to_string(other)}",
      )
  }
}

///|
struct BuiltinAfterBundleProfile {
  marker : String
}

///|
impl @knowledge.Profile for BuiltinAfterBundleProfile with fn name(_self) {
  "builtin-after-bundle"
}

///|
impl @knowledge.Profile for BuiltinAfterBundleProfile with fn classifiers(self) {
  let cls = @packs.RegoClassifier::from_source(
    name=rp_rule("builtin-check-op"),
    source=@packs.RegoClassifierSource::built_in_profile("builtin-after-bundle") catch {
      _ => abort("valid profile name")
    },
    module_source=(
      $|package builtinop
      $|facts := [{"part": p.key, "key": "saw-bundle-op", "value": "\{self.marker}"} |
      $|  some p in input.parts
      $|  "RENAMED" in p.facts.operation
      $|]
      $|
    ),
  ) catch {
    _ => abort("valid builtin rego")
  }
  [cls]
}

///|
test "TIER-2..5, FMT-1, LAYER-1 Task 2.5: RulePlan wiring, standalone order, origins, and rego-classifier-failed" {
  let clock = rp_clock()
  let kb = rp_knowledge([
    (
      "design",
      [("adr-1.md", "---\ntype: Decision\n---\n# ADR 1\n\n## Notes\n\nBody.\n")],
    ),
    (
      "ops",
      [
        (
          "restart.md", "---\ntype: Runbook\nclassifier-problem: none\n---\n# Restart\n\n## Step 1\n\nBody.\n",
        ),
      ],
    ),
  ])

  // 1. Standalone policy classifiers run in line order, scoped to bundle layer,
  //    with bundle-layer origin.
  let policy_order = @packs.RegoPolicyLoad::read(
    rp_origin("rules/order.rego"),
    (
      #|package order
      #|
      #|# METADATA
      #|# custom:
      #|#   okf:
      #|#     classifier: first-tag
      #|first_tag contains {"part": p.key, "key": "stage", "value": "one"} if {
      #|  some p in input.parts
      #|  p.kind == "section"
      #|  p.level == 2
      #|}
      #|
      #|# METADATA
      #|# custom:
      #|#   okf:
      #|#     classifier: second-tag
      #|second_tag contains {"part": p.key, "key": "stage", "value": "two"} if {
      #|  some p in input.parts
      #|  "one" in p.facts.stage
      #|}
      #|
    ),
  )
  let plan_order = @packs.RulePlan::merge([], @packs.PolicyLayer(), [
    @packs.Layer::bundle(rp_label("design"), sources=[RegoSource(policy_order)]),
  ])
  let design = rp_bundle(kb, "design")
  let ops = rp_bundle(kb, "ops")
  let design_view = plan_order
    .view_of(design, rp_doc(design, "/adr-1.md"))
    .view()
  let ops_view = plan_order.view_of(ops, rp_doc(ops, "/restart.md")).view()
  @expect.expect_all(s => {
    s
    .expect(design_view.parts_matching([(rp_fkey("stage"), "two")]).length())
    .to_equal(1)
    let matched_key = design_view.parts_matching([(rp_fkey("stage"), "two")])[0].key()
    s
    .expect(design_view.origins_of(Part(matched_key), rp_fkey("stage"), "two"))
    .to_equal([@view.FactOrigin::BundleLayer(@view.LayerLabel("design"))])
    // Scoped to bundle `design` only: `ops` does not get the fact.
    s
    .expect(ops_view.parts_matching([(rp_fkey("stage"), "one")]).is_empty())
    .to_equal(true)
  })

  // 2. Frontmatter `classifier-problem: none` produces zero `rego-classifier-failed` findings.
  let rep_fm_only = @knowledge.validate(
    kb,
    plan_order.rule_sets(),
    clock,
    config=plan_order.config(),
    profiles=plan_order.profiles(),
  )
  @expect.expect(
    rep_fm_only.of_rule(@packs.rule_rego_classifier_failed()).length(),
  ).to_equal(0)

  // 3. Bundle layer trying to disable a classifier name -> `rule-override-refused`,
  //    classifier still runs.
  let plan_disable_cls = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[RegoSource(policy_order)]),
    [@packs.Layer::bundle(rp_label("design"), disabled=[rp_rule("first-tag")])],
  )
  let rep_dis_cls = @knowledge.validate(
    kb,
    plan_disable_cls.rule_sets(),
    clock,
    config=plan_disable_cls.config(),
    profiles=plan_disable_cls.profiles(),
  )
  @expect.expect_all(s => {
    s
    .expect(rep_dis_cls.of_rule(@packs.rule_override_refused()).length())
    .to_equal(1)
    let v = plan_disable_cls.view_of(design, rp_doc(design, "/adr-1.md")).view()
    s.expect(v.parts_matching([(rp_fkey("stage"), "one")]).length()).to_equal(1)
  })

  // 4. Failed classifier of a bundle layer + policy root disable/severity +
  //    bundle layer disable/lower severity refused.
  let failing_bundle_policy = @packs.RegoPolicyLoad::read(
    rp_origin("rules/risk.rego"),
    (
      #|package risk
      #|
      #|# METADATA
      #|# custom:
      #|#   okf:
      #|#     classifier: decision-risk
      #|#     budget: 1
      #|facts := [{"part": p.key, "key": "risk", "value": "high"} | some p in input.parts]
      #|
    ),
  )
  let plan_fail = @packs.RulePlan::merge([], @packs.PolicyLayer(), [
    @packs.Layer::bundle(rp_label("design"), sources=[
      RegoSource(failing_bundle_policy),
    ]),
  ])
  let rep_fail = @knowledge.validate(
    kb,
    plan_fail.rule_sets(),
    clock,
    config=plan_fail.config(),
    profiles=plan_fail.profiles(),
  )
  let adr_subject = @knowledge.FindingSubject::InBundle(
    rp_label("design"),
    @okf.BundlePath("/adr-1.md"),
  )
  let fail_findings = rep_fail
    .of_rule(@packs.rule_rego_classifier_failed())
    .filter(f => f.subject == adr_subject)
  @expect.expect_all(s => {
    s.expect(fail_findings.length()).to_equal(1)
    s.expect(fail_findings[0].severity).to_equal(@knowledge.Error)
    s
    .expect(
      fail_findings[0].message.has_prefix("decision-risk in rules/risk.rego:"),
    )
    .to_equal(true)
  })

  // Policy root turns off `rego-classifier-failed`: no finding, fact stays in view.
  let plan_root_off = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(disabled=[@packs.rule_rego_classifier_failed()]),
    [
      @packs.Layer::bundle(rp_label("design"), sources=[
        RegoSource(failing_bundle_policy),
      ]),
    ],
  )
  let rep_root_off = @knowledge.validate(
    kb,
    plan_root_off.rule_sets(),
    clock,
    config=plan_root_off.config(),
    profiles=plan_root_off.profiles(),
  )
  let view_root_off = plan_root_off
    .view_of(design, rp_doc(design, "/adr-1.md"))
    .view()
  @expect.expect_all(s => {
    s
    .expect(rep_root_off.of_rule(@packs.rule_rego_classifier_failed()).length())
    .to_equal(0)
    s
    .expect(
      view_root_off.values_of(Whole, @packs.classifier_problem_key()).length(),
    )
    .to_equal(1)
  })

  // Policy root sets severity to Warning.
  let plan_root_warn = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(severities=[
      (@packs.rule_rego_classifier_failed(), @knowledge.Warning),
    ]),
    [
      @packs.Layer::bundle(rp_label("design"), sources=[
        RegoSource(failing_bundle_policy),
      ]),
    ],
  )
  let rep_root_warn = @knowledge.validate(
    kb,
    plan_root_warn.rule_sets(),
    clock,
    config=plan_root_warn.config(),
    profiles=plan_root_warn.profiles(),
  )
  @expect.expect_all(s => {
    let fs = rep_root_warn
      .of_rule(@packs.rule_rego_classifier_failed())
      .filter(f => f.subject == adr_subject)
    s.expect(fs.length()).to_equal(1)
    s.expect(fs[0].severity).to_equal(@knowledge.Warning)
  })

  // Bundle layer turning off or lowering `rego-classifier-failed` is refused.
  let plan_bundle_off = @packs.RulePlan::merge([], @packs.PolicyLayer(), [
    @packs.Layer::bundle(
      rp_label("design"),
      sources=[RegoSource(failing_bundle_policy)],
      disabled=[@packs.rule_rego_classifier_failed()],
    ),
  ])
  let rep_bundle_off = @knowledge.validate(
    kb,
    plan_bundle_off.rule_sets(),
    clock,
    config=plan_bundle_off.config(),
    profiles=plan_bundle_off.profiles(),
  )
  let plan_bundle_info = @packs.RulePlan::merge([], @packs.PolicyLayer(), [
    @packs.Layer::bundle(
      rp_label("design"),
      sources=[RegoSource(failing_bundle_policy)],
      severities=[(@packs.rule_rego_classifier_failed(), @knowledge.Info)],
    ),
  ])
  let rep_bundle_info = @knowledge.validate(
    kb,
    plan_bundle_info.rule_sets(),
    clock,
    config=plan_bundle_info.config(),
    profiles=plan_bundle_info.profiles(),
  )
  @expect.expect_all(s => {
    let off_fs = rep_bundle_off
      .of_rule(@packs.rule_rego_classifier_failed())
      .filter(f => f.subject == adr_subject)
    let info_fs = rep_bundle_info
      .of_rule(@packs.rule_rego_classifier_failed())
      .filter(f => f.subject == adr_subject)
    s.expect(off_fs.length()).to_equal(1)
    s.expect(off_fs[0].severity).to_equal(@knowledge.Error)
    s
    .expect(rep_bundle_off.of_rule(@packs.rule_override_refused()).length())
    .to_equal(1)
    s.expect(info_fs.length()).to_equal(1)
    s.expect(info_fs[0].severity).to_equal(@knowledge.Error)
    s
    .expect(rep_bundle_info.of_rule(@packs.rule_override_refused()).length())
    .to_equal(1)
  })

  // 5. Two failed classifiers with same name in two sources of one bundle -> 2 findings.
  let fail_a = @packs.RegoPolicyLoad::read(
    rp_origin("rules/a.rego"),
    (
      #|package a
      #|# METADATA
      #|# custom:
      #|#   okf:
      #|#     classifier: decision-risk
      #|#     budget: 1
      #|facts := [{"part": p.key, "key": "r", "value": "1"} | some p in input.parts]
      #|
    ),
  )
  let fail_b = @packs.RegoPolicyLoad::read(
    rp_origin("rules/b.rego"),
    (
      #|package b
      #|# METADATA
      #|# custom:
      #|#   okf:
      #|#     classifier: decision-risk
      #|#     budget: 1
      #|facts := [{"part": p.key, "key": "r", "value": "1"} | some p in input.parts]
      #|
    ),
  )
  let plan_two_src = @packs.RulePlan::merge([], @packs.PolicyLayer(), [
    @packs.Layer::bundle(rp_label("design"), sources=[
      RegoSource(fail_a),
      RegoSource(fail_b),
    ]),
  ])
  let rep_two_src = @knowledge.validate(
    kb,
    plan_two_src.rule_sets(),
    clock,
    config=plan_two_src.config(),
    profiles=plan_two_src.profiles(),
  )
  let fs_two = rep_two_src
    .of_rule(@packs.rule_rego_classifier_failed())
    .filter(f => f.subject == adr_subject)
  @expect.expect_all(s => {
    s.expect(fs_two.length()).to_equal(2)
    s
    .expect(
      fs_two
      .iter()
      .any(f => f.message.has_prefix("decision-risk in rules/a.rego:")),
    )
    .to_equal(true)
    s
    .expect(
      fs_two
      .iter()
      .any(f => f.message.has_prefix("decision-risk in rules/b.rego:")),
    )
    .to_equal(true)
  })

  // 6. Frontmatter field EQUAL to a failure value -> 1 finding; equal problem from
  //    policy root and bundle -> 2 findings.
  let same_pack_src =
    #|pack: same
    #|classify:
    #|  - name: runbook-warning
    #|    rego:
    #|      module: |
    #|        package p
    #|        facts := [{"part": p.key, "key": "x", "value": "y"} | some p in input.parts]
    #|      budget: 1
    #|
  let same_pack = @packs.PackLoad::read(
    rp_origin("rules/team.yaml"),
    same_pack_src,
  )
  let expected_prob = "runbook-warning in rules/team.yaml: step budget of 1 exceeded"
  let kb_eq_prob = rp_knowledge([
    (
      "ops",
      [
        (
          "restart.md",
          "---\ntype: Runbook\nclassifier-problem: \"\{expected_prob}\"\n---\n# Restart\n\nBody.\n",
        ),
      ],
    ),
  ])
  let plan_fm_eq = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[PackSource(same_pack)]),
    [],
  )
  let rep_fm_eq = @knowledge.validate(
    kb_eq_prob,
    plan_fm_eq.rule_sets(),
    clock,
    config=plan_fm_eq.config(),
    profiles=plan_fm_eq.profiles(),
  )
  let plan_two_layers_eq = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[PackSource(same_pack)]),
    [@packs.Layer::bundle(rp_label("ops"), sources=[PackSource(same_pack)])],
  )
  let rep_two_layers_eq = @knowledge.validate(
    kb_eq_prob,
    plan_two_layers_eq.rule_sets(),
    clock,
    config=plan_two_layers_eq.config(),
    profiles=plan_two_layers_eq.profiles(),
  )
  let restart_subject = @knowledge.FindingSubject::InBundle(
    rp_label("ops"),
    @okf.BundlePath("/restart.md"),
  )
  @expect.expect_all(s => {
    s
    .expect(
      rep_fm_eq
      .of_rule(@packs.rule_rego_classifier_failed())
      .filter(f => f.subject == restart_subject)
      .length(),
    )
    .to_equal(1)
    s
    .expect(
      rep_two_layers_eq
      .of_rule(@packs.rule_rego_classifier_failed())
      .filter(f => f.subject == restart_subject)
      .length(),
    )
    .to_equal(2)
  })

  // 7. Built-in classifier running AFTER a bundle classifier does NOT see bundle facts.
  let bundle_op_pack = @packs.PackLoad::read(
    rp_origin("rules/op.yaml"),
    (
      #|pack: bundle-op
      #|classify:
      #|  - name: fake-renamed
      #|    match: { kind: section, level: 2, title: "Notes" }
      #|    assert: { operation: RENAMED }
      #|
    ),
  )
  let bi_prof : &@knowledge.Profile = BuiltinAfterBundleProfile::{
    marker: "leaked",
  }
  let plan_bi_after = @packs.RulePlan::merge([], @packs.PolicyLayer(), [
    @packs.Layer::bundle(rp_label("design"), sources=[
      PackSource(bundle_op_pack),
      ProfileSource(bi_prof),
    ]),
  ])
  let v_bi_after = plan_bi_after
    .view_of(design, rp_doc(design, "/adr-1.md"))
    .view()
  @expect.expect_all(s => {
    // Bundle fact is present in the view with BundleLayer origin,
    s
    .expect(
      v_bi_after.parts_matching([(rp_fkey("operation"), "RENAMED")]).length(),
    )
    .to_equal(1)
    // but the built-in classifier after it did NOT see it.
    s
    .expect(
      v_bi_after
      .parts_matching([(rp_fkey("saw-bundle-op"), "leaked")])
      .is_empty(),
    )
    .to_equal(true)
  })

  // 8. FMT-1: A policy file defining a check named `rego-classifier-failed` is
  //    refused with `rule-override-refused`, and the check does NOT run.
  let hijack_policy = @packs.RegoPolicyLoad::read(
    rp_origin("rules/hijack.rego"),
    (
      #|package hijack
      #|# METADATA
      #|# custom:
      #|#   okf:
      #|#     rule: rego-classifier-failed
      #|#     severity: info
      #|deny contains {"message": "hijacked check ran"}
      #|
    ),
  )
  let plan_hijack = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[RegoSource(hijack_policy)]),
    [],
  )
  let rep_hijack = @knowledge.validate(
    kb,
    plan_hijack.rule_sets(),
    clock,
    config=plan_hijack.config(),
    profiles=plan_hijack.profiles(),
  )
  @expect.expect_all(s => {
    s
    .expect(rep_hijack.of_rule(@packs.rule_override_refused()).length())
    .to_equal(1)
    s
    .expect(rep_hijack.of_rule(@packs.rule_rego_classifier_failed()).is_empty())
    .to_equal(true)
  })
}

///|
struct ProductSpecificationProfile {}

///|
impl @knowledge.Profile for ProductSpecificationProfile with fn name(_self) {
  "fake-product-openspec"
}

///|
impl @knowledge.Profile for ProductSpecificationProfile with fn derive_metadata(
  _self,
  doc,
) {
  if doc.path().to_string().has_suffix("spec.md") {
    Some(@okf.Fields([("type", @okf.Scalar("Requirements Specification"))]))
  } else {
    None
  }
}

///|
struct FailingBuiltinProfile {}

///|
impl @knowledge.Profile for FailingBuiltinProfile with fn name(_self) {
  "failing-builtin"
}

///|
impl @knowledge.Profile for FailingBuiltinProfile with fn classifiers(_self) {
  let cls = @packs.RegoClassifier::from_source(
    name=rp_rule("builtin-boom"),
    source=@packs.RegoClassifierSource::built_in_profile("failing-builtin") catch {
      _ => abort("valid profile name")
    },
    module_source="package boom\nfacts := 42\n",
  ) catch {
    _ => abort("valid rego")
  }
  [cls]
}

///|
test "LIMIT-1 & ADMIT-1 Task 2.6: RulePlan host limits, vocabulary isolation, 128+builtin problems, and admission bounds" {
  let clock = rp_clock()

  // 1. Product profile turned on by bundle -> policy root Rego classifier sees derived `Requirements Specification`.
  let prod_prof : &@knowledge.Profile = ProductSpecificationProfile::{ }
  let root_reads_type = @packs.PackLoad::read(
    rp_origin("rules/root-type.yaml"),
    (
      #|pack: root-type
      #|classify:
      #|  - name: mark-requirements-specification
      #|    rego: |
      #|      package rtype
      #|      facts contains {"part": p.key, "key": "type", "value": "SawRequirementsSpecification"} if {
      #|        "Requirements Specification" in input.resource.facts.type
      #|        some p in input.parts
      #|        p.kind == "section"
      #|      }
      #|  - name: mark-runbook
      #|    rego: |
      #|      package rrun
      #|      facts contains {"part": p.key, "key": "type", "value": "SawRunbook"} if {
      #|        "Runbook" in input.resource.facts.type
      #|        some p in input.parts
      #|        p.kind == "section"
      #|      }
      #|rules:
      #|  - name: need-saw-runbook
      #|    select: { part: { type: SawRunbook } }
      #|    parts: { of: { type: NeverPresent }, min: 1 }
      #|
    ),
  )
  let bundle_vocab_pack = @packs.PackLoad::read(
    rp_origin("ops/vocab.yaml"),
    (
      #|pack: ops-vocab
      #|vocabulary:
      #|  - key: type
      #|    values: [Runbook]
      #|
    ),
  )
  let kb_meta = rp_knowledge(
    [
      ("product", [("spec.md", "# Spec\n\nBody.\n")]),
      ("ops", [("guide.md", "# Guide\n\nBody.\n")]),
    ],
    profiles=[prod_prof],
  )
  let plan_with_vocab = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[PackSource(root_reads_type)]),
    [
      @packs.Layer::bundle(rp_label("product"), sources=[
        ProfileSource(prod_prof),
      ]),
      @packs.Layer::bundle(rp_label("ops"), sources=[
        PackSource(bundle_vocab_pack),
      ]),
    ],
  )
  let plan_without_vocab = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[PackSource(root_reads_type)]),
    [
      @packs.Layer::bundle(rp_label("product"), sources=[
        ProfileSource(prod_prof),
      ]),
    ],
  )
  let prod_b = rp_bundle(kb_meta, "product")
  let ops_b = rp_bundle(kb_meta, "ops")
  let v_prod = plan_with_vocab
    .view_of(prod_b, rp_doc(prod_b, "/spec.md"))
    .view()
  let v_ops_with = plan_with_vocab
    .view_of(ops_b, rp_doc(ops_b, "/guide.md"))
    .view()
  let rep_with = @knowledge.validate(
    kb_meta,
    plan_with_vocab.rule_sets(),
    clock,
    config=plan_with_vocab.config(),
    profiles=plan_with_vocab.profiles(),
  )
  let rep_without = @knowledge.validate(
    kb_meta,
    plan_without_vocab.rule_sets(),
    clock,
    config=plan_without_vocab.config(),
    profiles=plan_without_vocab.profiles(),
  )
  @expect.expect_all(s => {
    // Policy root classifier sees product profile derived `Requirements Specification`.
    s
    .expect(v_prod.parts_with(type_="SawRequirementsSpecification").length())
    .to_equal(1)
    // Bundle pack vocabulary does NOT inject `Runbook` into policy root classifier input.
    s
    .expect(v_ops_with.parts_with(type_="SawRunbook").is_empty())
    .to_equal(true)
    // Root check gives identical result with and without the bundle pack.
    s
    .expect(rep_with.of_rule(rp_rule("need-saw-runbook")))
    .to_equal(rep_without.of_rule(rp_rule("need-saw-runbook")))
  })

  // 2. Small host limit on RulePlan: doc 1 exhausts total steps, doc 2 still gets full fresh budget.
  let two_cls_pack = @packs.PackLoad::read(
    rp_origin("rules/two.yaml"),
    (
      #|pack: two
      #|classify:
      #|  - name: first-c
      #|    rego:
      #|      module: |
      #|        package f1
      #|        facts := [{"part": "0", "key": "tag", "value": "first"}]
      #|      budget: 500
      #|  - name: second-c
      #|    rego:
      #|      module: |
      #|        package f2
      #|        facts := [{"part": "0", "key": "tag", "value": "second"}]
      #|      budget: 500
      #|
    ),
  )
  let small_limits = @packs.RegoClassifierLimits(total_view_steps=500L)
  let plan_small = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[PackSource(two_cls_pack)]),
    [],
    limits=small_limits,
  )
  let kb_two_docs = rp_knowledge([
    ("docs", [("a.md", "# A\n"), ("b.md", "# B\n")]),
  ])
  let docs_b = rp_bundle(kb_two_docs, "docs")
  let va = plan_small.view_of(docs_b, rp_doc(docs_b, "/a.md")).view()
  let vb = plan_small.view_of(docs_b, rp_doc(docs_b, "/b.md")).view()
  @expect.expect_all(s => {
    s
    .expect(va.parts_matching([(rp_fkey("tag"), "first")]).length())
    .to_equal(1)
    s
    .expect(va.parts_matching([(rp_fkey("tag"), "second")]).length())
    .to_equal(0)
    s
    .expect(va.values_of(Whole, @packs.classifier_problem_key()).length())
    .to_equal(1)
    // Next document starts with a fresh 500-step total, so `first-c` succeeds again.
    s
    .expect(vb.parts_matching([(rp_fkey("tag"), "first")]).length())
    .to_equal(1)
    s
    .expect(vb.parts_matching([(rp_fkey("tag"), "second")]).length())
    .to_equal(0)
    s
    .expect(vb.values_of(Whole, @packs.classifier_problem_key()).length())
    .to_equal(1)
  })

  // 3. 128 admitted Rego classifiers (all failing) + 1 failing built-in profile classifier:
  //    check the 128 file-classifier problems and the 1 built-in problem apart, and
  //    verify a 129th classifier source is refused!
  let buf = StringBuilder()
  buf.write_string("pack: max-cls\nclassify:\n")
  for i in 0..<127 {
    buf.write_string(
      "  - name: c-\{i}\n    rego: \"package p\{i}\\nfacts := 42\\n\"\n",
    )
  }
  let pack_127 = @packs.PackLoad::read(
    rp_origin("rules/p127.yaml"),
    buf.to_string(),
  )
  let pack_1 = @packs.PackLoad::read(
    rp_origin("rules/p1.yaml"),
    (
      #|pack: one-more
      #|classify:
      #|  - name: c-127
      #|    rego: "package p127\nfacts := 42\n"
      #|
    ),
  )
  let pack_over_2 = @packs.PackLoad::read(
    rp_origin("rules/p-over.yaml"),
    (
      #|pack: over-two
      #|classify:
      #|  - name: c-over-a
      #|    rego: "package oa\nfacts := []\n"
      #|  - name: c-over-b
      #|    rego: "package ob\nfacts := []\n"
      #|rules:
      #|  - name: over-check
      #|    section: Never
      #|
    ),
  )
  let fail_bi : &@knowledge.Profile = FailingBuiltinProfile::{ }
  let plan_128 = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[
      ProfileSource(fail_bi),
      PackSource(pack_127),
      PackSource(pack_1),
      PackSource(pack_over_2),
    ]),
    [],
  )
  let v128 = plan_128.view_of(docs_b, rp_doc(docs_b, "/a.md")).view()
  let probs_128 = @packs.classifier_problems_of_view(v128)
  let file_prob_count = probs_128
    .iter()
    .filter(p => p.1 == @view.FactOrigin::PolicyRoot)
    .count()
  let builtin_prob_count = probs_128
    .iter()
    .filter(p => p.1 == @view.FactOrigin::BuiltIn)
    .count()
  let rep_128 = @knowledge.validate(
    kb_two_docs,
    plan_128.rule_sets(),
    clock,
    config=plan_128.config(),
    profiles=plan_128.profiles(),
  )
  @expect.expect_all(s => {
    s.expect(file_prob_count).to_equal(128)
    s.expect(builtin_prob_count).to_equal(1)
    // Refused 129+ source: its check does NOT run, `rule-pack-invalid` reported,
    // and `failed_root_sources()` records it.
    s.expect(rep_128.of_rule(rp_rule("over-check")).is_empty()).to_equal(true)
    s.expect(rep_128.of_rule(@packs.rule_pack_invalid()).length()).to_equal(1)
    s
    .expect(
      rep_128.of_rule(@packs.rule_pack_invalid())[0].message.contains("128"),
    )
    .to_equal(true)
    s.expect(plan_128.failed_root_sources().length()).to_equal(1)
    s
    .expect(plan_128.failed_root_sources()[0].file)
    .to_equal("rules/p-over.yaml")
  })

  // 4. 256 sources admitted vs 257th refused, plus 262,144 vs 262,145 bytes.
  let sources_257 : Array[@packs.RuleSource] = []
  for i in 0..<257 {
    let p = @packs.PackLoad::read(
      rp_origin("rules/s-\{i}.yaml"),
      "pack: s-\{i}\nrules:\n  - name: r-\{i}\n    section: Missing\n",
    )
    sources_257.push(PackSource(p))
  }
  let plan_257 = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=sources_257[:]),
    [],
  )
  let rep_257 = @knowledge.validate(
    kb_two_docs,
    plan_257.rule_sets(),
    clock,
    config=plan_257.config(),
    profiles=plan_257.profiles(),
  )
  @expect.expect_all(s => {
    s.expect(plan_257.rule(rp_rule("r-255")) is Some(_)).to_equal(true)
    s.expect(plan_257.rule(rp_rule("r-256")) is None).to_equal(true)
    s.expect(rep_257.of_rule(@packs.rule_pack_invalid()).length()).to_equal(1)
    s
    .expect(
      rep_257.of_rule(@packs.rule_pack_invalid())[0].message.contains("256"),
    )
    .to_equal(true)
    s.expect(plan_257.failed_root_sources().length()).to_equal(1)
  })

  // 262,144 bytes vs 262,145 bytes check-only pack in RulePlan::merge.
  let base_pack = "pack: big\nrules:\n  - name: big-check\n    section: Missing\n#"
  let pad_exact = String::make(262144 - base_pack.length(), 'a')
  let pack_262144 = @packs.PackLoad::read(
    rp_origin("rules/exact.yaml"),
    base_pack + pad_exact,
  )
  let pack_262145 = @packs.PackLoad::read(
    rp_origin("rules/over.yaml"),
    base_pack + pad_exact + "a",
  )
  let plan_exact = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[PackSource(pack_262144)]),
    [],
  )
  let plan_over_sz = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[PackSource(pack_262145)]),
    [],
  )
  let rep_over_sz = @knowledge.validate(
    kb_two_docs,
    plan_over_sz.rule_sets(),
    clock,
    config=plan_over_sz.config(),
    profiles=plan_over_sz.profiles(),
  )
  @expect.expect_all(s => {
    s.expect(plan_exact.rule(rp_rule("big-check")) is Some(_)).to_equal(true)
    s.expect(plan_exact.failed_root_sources().is_empty()).to_equal(true)
    s.expect(plan_over_sz.rule(rp_rule("big-check")) is None).to_equal(true)
    s.expect(plan_over_sz.failed_root_sources().length()).to_equal(1)
    s
    .expect(rep_over_sz.of_rule(@packs.rule_pack_invalid()).length())
    .to_equal(1)
    s
    .expect(
      rep_over_sz.of_rule(@packs.rule_pack_invalid())[0].message.contains(
        "262144",
      ),
    )
    .to_equal(true)
  })
}
