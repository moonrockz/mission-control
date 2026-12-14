///|
fn rpc_origin(path : String) -> @packs.PackOrigin {
  @packs.PackOrigin(path) catch {
    _ => abort("valid pack origin")
  }
}

///|
test "FMT-1 after change: custom.okf.classifier standalone policy behaviors" {
  // Row 1: One rule with both custom.okf.rule and custom.okf.classifier -> refused.
  let both_on_one =
    #|package okf.fmt1.both
    #|# METADATA
    #|# custom:
    #|#   okf:
    #|#     rule: decision-needs-owner
    #|#     classifier: decision-risk
    #|deny contains f if { false; f := {} }
    #|
  // Row 2: A check rule and a separate classifier rule -> loads both.
  let check_and_classifier =
    #|package okf.fmt1.mixed
    #|# METADATA
    #|# custom:
    #|#   okf:
    #|#     rule: decision-needs-owner
    #|deny contains f if { false; f := {} }
    #|
    #|# METADATA
    #|# title: Decision risk classifier
    #|# custom:
    #|#   okf:
    #|#     classifier: decision-risk
    #|#     budget: 200000
    #|facts contains {"part": p.key, "key": "type", "value": "Risk"} if {
    #|  some p in input.parts
    #|}
    #|
  // Row 3: Only classifier rules -> loads with no error and exports no rule.
  let only_classifiers =
    #|package okf.fmt1.only
    #|# METADATA
    #|# custom:
    #|#   okf:
    #|#     classifier: decision-risk
    #|facts contains {"part": p.key, "key": "type", "value": "Risk"} if {
    #|  some p in input.parts
    #|}
    #|
  let r1 = @packs.RegoPolicyLoad::read(
    rpc_origin("rules/both.rego"),
    both_on_one,
  )
  let r2 = @packs.RegoPolicyLoad::read(
    rpc_origin("rules/mixed.rego"),
    check_and_classifier,
  )
  let r3 = @packs.RegoPolicyLoad::read(
    rpc_origin("rules/only.rego"),
    only_classifiers,
  )

  // Right column of FMT-1:
  match r1 {
    Invalid(_, PackError(problem=InvalidRego(name, msg), ..)) =>
      @expect.expect_all(s => {
        s.expect(name).to_equal("decision-needs-owner")
        s.expect(msg).to_contain("custom.okf.classifier")
      })
    _ => fail("expected Row 1 to fail with InvalidRego naming rule and key")
  }

  match r2 {
    Loaded(policy) => {
      @expect.expect(policy.rules().length()).to_equal(1)
      @expect.expect(policy.classifiers().length()).to_equal(1)
      let cls = policy.classifiers()[0]
      let compiled = cls.compiled()
      let all_compiled = policy.compiled_classifiers()
      @expect.expect_all(s => {
        s
        .expect(policy.rules()[0].name().to_string())
        .to_equal("decision-needs-owner")
        s.expect(cls.name().to_string()).to_equal("decision-risk")
        s.expect(cls.budget().limit()).to_equal(200000)
        s.expect(cls.description()).to_equal(Some("Decision risk classifier"))
        s.expect(compiled.name().to_string()).to_equal("decision-risk")
        s.expect(compiled.own_budget().limit()).to_equal(200000)
        s.expect(compiled.source_label()).to_equal("rules/mixed.rego")
        s.expect(all_compiled.length()).to_equal(1)
        s.expect(all_compiled[0].name().to_string()).to_equal("decision-risk")
      })
    }
    Invalid(_, PackError(problem~, ..)) =>
      fail("expected Row 2 to load, got \{problem.message()}")
  }

  match r3 {
    Loaded(policy) =>
      @expect.expect_all(s => {
        s.expect(policy.rules().length()).to_equal(0)
        s.expect(policy.classifiers().length()).to_equal(1)
        s
        .expect(policy.classifiers()[0].name().to_string())
        .to_equal("decision-risk")
      })
    Invalid(_, PackError(problem~, ..)) =>
      fail("expected Row 3 to load, got \{problem.message()}")
  }
}

///|
test "RegoPolicy rejects forbidden keys, multi-block/multi-clause conflicts, blank head segments, and budget/name boundaries" {
  // Forbidden keys: severity, overridable, replaces (all checked inside one expect_all).
  let forbidden_results : Array[(String, @packs.RegoPolicyLoad)] = []
  for
    forbidden in [
      ("severity", "error"),
      ("overridable", "true"),
      ("replaces", "other-rule"),
    ] {
    let (key, val) = forbidden
    let src =
      $|package okf.bad
      $|# METADATA
      $|# custom:
      $|#   okf:
      $|#     classifier: decision-risk
      $|#     \{key}: \{val}
      $|facts := []
      $|
    forbidden_results.push(
      (key, @packs.RegoPolicyLoad::read(rpc_origin("rules/bad.rego"), src)),
    )
  }

  // Two # METADATA blocks on one rule: one declares rule, one declares classifier.
  let two_blocks_rule_and_cls =
    #|package okf.twoblocks
    #|# METADATA
    #|# custom:
    #|#   okf:
    #|#     rule: decision-needs-owner
    #|# METADATA
    #|# custom:
    #|#   okf:
    #|#     classifier: decision-risk
    #|facts contains f if { false; f := {} }
    #|
  let r_two_blocks = @packs.RegoPolicyLoad::read(
    rpc_origin("rules/two-blocks.rego"),
    two_blocks_rule_and_cls,
  )

  // Two # METADATA blocks on one rule: one declares classifier, one declares severity.
  let two_blocks_cls_and_sev =
    #|package okf.twoblocks2
    #|# METADATA
    #|# custom:
    #|#   okf:
    #|#     classifier: decision-risk
    #|# METADATA
    #|# custom:
    #|#   okf:
    #|#     severity: error
    #|facts contains f if { false; f := {} }
    #|
  let r_two_blocks_sev = @packs.RegoPolicyLoad::read(
    rpc_origin("rules/two-blocks-sev.rego"),
    two_blocks_cls_and_sev,
  )

  // Two clauses of the same Rego rule path declaring rule and classifier.
  let two_clauses_same_path =
    #|package okf.twoclauses
    #|# METADATA
    #|# custom:
    #|#   okf:
    #|#     rule: decision-needs-owner
    #|facts contains f if { false; f := {} }
    #|# METADATA
    #|# custom:
    #|#   okf:
    #|#     classifier: decision-risk
    #|facts contains f if { false; f := {} }
    #|
  let r_two_clauses = @packs.RegoPolicyLoad::read(
    rpc_origin("rules/two-clauses.rego"),
    two_clauses_same_path,
  )

  // Blank bracket head segment `p[""]` is rejected at RegoPolicy construction (no abort).
  let blank_head_seg =
    #|package okf.blankseg
    #|# METADATA
    #|# custom:
    #|#   okf:
    #|#     classifier: empty-seg
    #|p[""] contains f if { false; f := {} }
    #|
  let r_blank_seg = @packs.RegoPolicyLoad::read(
    rpc_origin("rules/blank-seg.rego"),
    blank_head_seg,
  )

  // Classifier sharing name with a check rule, or duplicate classifier-classifier name.
  let dup_rule_cls =
    #|package okf.dup
    #|# METADATA
    #|# custom:
    #|#   okf:
    #|#     rule: decision-needs-owner
    #|deny contains f if { false; f := {} }
    #|# METADATA
    #|# custom:
    #|#   okf:
    #|#     classifier: decision-needs-owner
    #|facts := []
    #|
  let dup_cls_cls =
    #|package okf.dup2
    #|# METADATA
    #|# custom:
    #|#   okf:
    #|#     classifier: decision-risk
    #|c1 := []
    #|# METADATA
    #|# custom:
    #|#   okf:
    #|#     classifier: decision-risk
    #|c2 := []
    #|
  let bad_name_res = @packs.RegoPolicyLoad::read(
    rpc_origin("rules/badname.rego"),
    "package okf.badname\n# METADATA\n# custom:\n#   okf:\n#     classifier: Bad_Name\nfacts := []\n",
  )
  let empty_name_res = @packs.RegoPolicyLoad::read(
    rpc_origin("rules/emptyname.rego"),
    "package okf.emptyname\n# METADATA\n# custom:\n#   okf:\n#     classifier: \"\"\nfacts := []\n",
  )
  let non_string_name_res = @packs.RegoPolicyLoad::read(
    rpc_origin("rules/nonstring.rego"),
    "package okf.nonstring\n# METADATA\n# custom:\n#   okf:\n#     classifier: 42\nfacts := []\n",
  )
  let fn_cls_res = @packs.RegoPolicyLoad::read(
    rpc_origin("rules/fn.rego"),
    "package okf.fncls\n# METADATA\n# custom:\n#   okf:\n#     classifier: fn-classifier\nhelper(x) := x\n",
  )

  // Budget exact boundaries: 0, -1, 1, 2147483647, 2147483648, non-integer.
  let make_budget_policy = (b : String) => {
    @packs.RegoPolicyLoad::read(
      rpc_origin("rules/budget.rego"),
      "package okf.b\n# METADATA\n# custom:\n#   okf:\n#     classifier: c\n#     budget: \{b}\nfacts := []\n",
    )
  }
  let b_zero = make_budget_policy("0")
  let b_neg = make_budget_policy("-1")
  let b_one = make_budget_policy("1")
  let b_max = make_budget_policy("2147483647")
  let b_over = make_budget_policy("2147483648")
  let b_str = make_budget_policy("\"fast\"")

  // Non-rule scope METADATA (`scope: document`) with `custom.okf.classifier`
  // is ignored identically by count_rego_policy_classifiers and RegoPolicy.
  let non_rule_scope_src =
    #|package okf.scopes
    #|import rego.v1
    #|# METADATA
    #|# scope: document
    #|# custom:
    #|#   okf:
    #|#     classifier: doc-scoped
    #|facts := []
    #|
  let non_rule_scope_res = @packs.RegoPolicyLoad::read(
    rpc_origin("rules/scopes.rego"),
    non_rule_scope_src,
  )
  let none_exported_res = @packs.RegoPolicyLoad::read(
    rpc_origin("rules/empty.rego"),
    "package okf.empty\nhelper := 1\n",
  )

  @expect.expect_all(s => {
    for pair in forbidden_results {
      let (key, res) = pair
      let ok = match res {
        Invalid(_, PackError(problem=InvalidRego(name, msg), ..)) =>
          name == "decision-risk" && msg.contains("custom.okf.\{key}")
        _ => false
      }
      s.expect(ok).to_be_true()
    }
    s
    .expect(
      match r_two_blocks {
        Invalid(_, PackError(problem=InvalidRego(name, msg), ..)) =>
          name == "decision-needs-owner" &&
          msg.contains("custom.okf.classifier")
        _ => false
      },
    )
    .to_be_true()
    s
    .expect(
      match r_two_blocks_sev {
        Invalid(_, PackError(problem=InvalidRego(name, msg), ..)) =>
          name == "decision-risk" && msg.contains("custom.okf.severity")
        _ => false
      },
    )
    .to_be_true()
    s
    .expect(
      match r_two_clauses {
        Invalid(_, PackError(problem=InvalidRego(name, msg), ..)) =>
          name == "decision-risk" && msg.contains("custom.okf.classifier")
        _ => false
      },
    )
    .to_be_true()
    s
    .expect(
      r_blank_seg
      is Invalid(_, PackError(problem=InvalidRego("empty-seg", _), ..)),
    )
    .to_be_true()
    s
    .expect(
      @packs.RegoPolicyLoad::read(rpc_origin("rules/dup.rego"), dup_rule_cls)
      is Invalid(
        _,
        PackError(problem=DuplicateRule("decision-needs-owner"), ..),
      ),
    )
    .to_be_true()
    s
    .expect(
      @packs.RegoPolicyLoad::read(rpc_origin("rules/dup2.rego"), dup_cls_cls)
      is Invalid(_, PackError(problem=DuplicateRule("decision-risk"), ..)),
    )
    .to_be_true()
    s
    .expect(
      bad_name_res
      is Invalid(_, PackError(problem=InvalidRuleName("Bad_Name"), ..)),
    )
    .to_be_true()
    s
    .expect(
      empty_name_res is Invalid(_, PackError(problem=InvalidRuleName(""), ..)),
    )
    .to_be_true()
    s
    .expect(
      non_string_name_res
      is Invalid(_, PackError(problem=InvalidRego(_, _), ..)),
    )
    .to_be_true()
    s
    .expect(
      fn_cls_res
      is Invalid(_, PackError(problem=InvalidRego("fn-classifier", _), ..)),
    )
    .to_be_true()
    s
    .expect(b_zero is Invalid(_, PackError(problem=InvalidRego("c", _), ..)))
    .to_be_true()
    s
    .expect(b_neg is Invalid(_, PackError(problem=InvalidRego("c", _), ..)))
    .to_be_true()
    s
    .expect(b_one is Loaded(p) && p.classifiers()[0].budget().limit() == 1)
    .to_be_true()
    s
    .expect(
      b_max is Loaded(p) && p.classifiers()[0].budget().limit() == 2147483647,
    )
    .to_be_true()
    s
    .expect(b_over is Invalid(_, PackError(problem=InvalidRego("c", _), ..)))
    .to_be_true()
    s
    .expect(b_str is Invalid(_, PackError(problem=InvalidRego("c", _), ..)))
    .to_be_true()
    s
    .expect(@packs.count_rego_policy_classifiers(non_rule_scope_src))
    .to_equal(0)
    s.expect(non_rule_scope_res is Invalid(_, _)).to_be_true()
    s.expect(none_exported_res is Invalid(_, _)).to_be_true()
  })
}
