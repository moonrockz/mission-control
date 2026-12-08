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
      let compiled = policy.classifier_to_compiled(cls)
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
test "RegoPolicy rejects forbidden classifier keys, invalid/duplicate names, functions, and ignores non-rule scopes" {
  // Forbidden keys: severity, overridable, replaces.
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
    match @packs.RegoPolicyLoad::read(rpc_origin("rules/bad.rego"), src) {
      Invalid(_, PackError(problem=InvalidRego(name, msg), ..)) =>
        @expect.expect_all(s => {
          s.expect(name).to_equal("decision-risk")
          s.expect(msg).to_contain("custom.okf.\{key}")
        })
      _ => fail("expected classifier with `\{key}` to fail")
    }
  }

  // Classifier sharing name with a check rule in the same policy.
  let dup_name_src =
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
  let dup_res = @packs.RegoPolicyLoad::read(
    rpc_origin("rules/dup.rego"),
    dup_name_src,
  )

  // Non-kebab-case classifier name.
  let bad_name_src =
    #|package okf.badname
    #|# METADATA
    #|# custom:
    #|#   okf:
    #|#     classifier: Bad_Name
    #|facts := []
    #|
  let bad_name_res = @packs.RegoPolicyLoad::read(
    rpc_origin("rules/badname.rego"),
    bad_name_src,
  )

  // Parameterized function cannot be exported as a classifier.
  let fn_cls_src =
    #|package okf.fncls
    #|# METADATA
    #|# custom:
    #|#   okf:
    #|#     classifier: fn-classifier
    #|helper(x) := x
    #|
  let fn_cls_res = @packs.RegoPolicyLoad::read(
    rpc_origin("rules/fn.rego"),
    fn_cls_src,
  )

  // Non-rule scope METADATA (`scope: document` / `scope: package`) with
  // `custom.okf.classifier` is ignored by both count_rego_policy_classifiers
  // and RegoPolicy (so the policy exports no rule or classifier).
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

  // Policy with neither rules nor classifiers still fails.
  let none_exported_res = @packs.RegoPolicyLoad::read(
    rpc_origin("rules/empty.rego"),
    "package okf.empty\nhelper := 1\n",
  )

  @expect.expect_all(s => {
    s
    .expect(
      dup_res
      is Invalid(
        _,
        PackError(problem=DuplicateRule("decision-needs-owner"), ..),
      ),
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
      fn_cls_res
      is Invalid(_, PackError(problem=InvalidRego("fn-classifier", _), ..)),
    )
    .to_be_true()
    s
    .expect(@packs.count_rego_policy_classifiers(non_rule_scope_src))
    .to_equal(0)
    s.expect(non_rule_scope_res is Invalid(_, _)).to_be_true()
    s.expect(none_exported_res is Invalid(_, _)).to_be_true()
  })
}
