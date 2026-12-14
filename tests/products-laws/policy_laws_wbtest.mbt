// Property-based QuickCheck laws for the pure policy inheritance and
// applicability engine in `moonrockz/mission-control-knowledge/product` (design POL-1).
//
// Proves:
// 1. Order invariance (commutativity & associativity of rule combination).
// 2. Idempotence (`rules + rules` == `rules`).
// 3. Monotonicity (adding matching active rules never lowers `effective_minimum`).
// 4. Obligation preservation (every active matching rule's obligations survive
//    even when a stronger assurance tier applies).
// 5. Non-weakening across overlapping scopes (a narrower component rule with a
//    lower minimum under a suite floor never weakens the floor and always emits
//    `WeakeningAttempted`).
// 6. Explicit contradictions (`Require(c)` vs `Prohibit(c)` and distinct active
//    categories under one scheme).
// 7. Missing required classification produces `MissingRequired` and
//    `unknown_classification == true` (never assumes low risk).

///|
fn policy_tier_of(dice : Dice) -> @product.AssuranceTier {
  match dice.roll(3) {
    0 => SeparateActors
    1 => IndependentReview
    _ => IndependentHumanApproval
  }
}

///|
fn policy_scheme_of(dice : Dice) -> @product.SchemeId {
  let raw = dice.pick(["impact-v1", "default", "security-v2"])
  @product.SchemeId(raw) catch {
    _ => @product.SchemeId::default_scheme()
  }
}

///|
fn policy_category_of(dice : Dice) -> @product.RiskCategory {
  let raw = dice.pick(["local", "shared", "critical"])
  @product.RiskCategory(raw) catch {
    _ => abort("valid risk category")
  }
}

///|
fn policy_condition_of(dice : Dice) -> @product.ConditionId {
  let raw = dice.pick(["quorum", "security-sign-off", "dry-check", "self-merge"])
  @product.ConditionId(raw) catch {
    _ => abort("valid condition id")
  }
}

///|
fn policy_obligation_of(dice : Dice) -> @product.PolicyObligation {
  let cond = policy_condition_of(dice)
  if dice.roll(3) == 0 {
    Prohibit(cond)
  } else {
    Require(cond)
  }
}

///|
fn policy_authority_of(dice : Dice) -> @product.AuthorityScope {
  match dice.roll(7) {
    0 => OrganizationBaseline
    1 => WorkflowAuthority(dice.pick(["release", "review"]))
    2 => SuiteAuthority(dice.pick(["/suite.md", "/other-suite.md"]))
    3 => ProductAuthority(dice.pick(["/p1.md", "/p2.md"]))
    4 => ComponentAuthority(dice.pick(["/c1.md", "/c2.md"]))
    5 => CapabilityAuthority(dice.pick(["/cap1.md", "/cap2.md"]))
    _ => InstalledBundle(dice.pick(["std-a", "std-b"]))
  }
}

///|
fn policy_rule_of(dice : Dice, idx : Int32) -> @product.PolicyRule {
  let scheme = policy_scheme_of(dice)
  let status : @product.PolicyStatus = if dice.roll(4) == 0 {
    Proposed
  } else {
    Active
  }
  let authority = policy_authority_of(dice)
  let categories : Array[@product.RiskCategory] = if dice.roll(2) == 0 {
    []
  } else {
    [policy_category_of(dice)]
  }
  let obs : Array[@product.PolicyObligation] = []
  let ob_count = dice.roll(3)
  for _ in 0..<ob_count {
    obs.push(policy_obligation_of(dice))
  }
  {
    id: "rule-\{idx}-\{dice.roll(5)}",
    scheme,
    status,
    authority,
    selector: {
      suite: dice.pick([None, Some("/suite.md")]),
      product: dice.pick([None, Some("/p1.md")]),
      component: dice.pick([None, Some("/c1.md")]),
      capability: dice.pick([None, Some("/cap1.md")]),
      source_prefix: dice.pick([None, Some("pkgs/rego")]),
      activity: dice.pick([None, Some("review")]),
      categories: ReadOnlyArray::from_array(categories),
    },
    minimum: policy_tier_of(dice),
    obligations: ReadOnlyArray::from_array(obs),
    requires_classification: dice.roll(4) == 0,
    rationale: dice.pick([None, Some("policy rationale")]),
  }
}

///|
fn policy_target_of(dice : Dice) -> @product.PolicyTarget {
  let cls_count = dice.roll(3)
  let classes : Array[@product.DeclaredRiskClassification] = []
  for _ in 0..<cls_count {
    classes.push({
      scheme: policy_scheme_of(dice),
      category: policy_category_of(dice),
      status: if dice.roll(4) == 0 {
        Proposed
      } else {
        Active
      },
      reason: dice.pick([None, Some("reason")]),
      authority: policy_authority_of(dice),
    })
  }
  {
    suite: dice.pick([None, Some("/suite.md")]),
    product: dice.pick([None, Some("/p1.md")]),
    component: dice.pick([None, Some("/c1.md")]),
    capability: dice.pick([None, Some("/cap1.md")]),
    source_paths: dice.pick([
      [],
      ["pkgs/rego"],
      ["pkgs/rego/eval.mbt", "apps/web"],
    ]),
    activity: dice.pick([None, Some("review"), Some("release")]),
    classifications: ReadOnlyArray::from_array(classes),
  }
}

///|
fn make_rules_from_seed(
  seed : UInt32,
  count : Int32,
) -> Array[@product.PolicyRule] {
  let dice = Dice(seed)
  let out : Array[@product.PolicyRule] = []
  for i in 0..<count {
    out.push(policy_rule_of(dice, i))
  }
  out
}

///|
test "Law: evaluate_policy is commutative, associative, and idempotent across rule ordering" {
  @expect.for_all(
    (seeds : Seeds) => {
      let a = make_rules_from_seed(seeds.a, 4)
      let b = make_rules_from_seed(seeds.b, 4)
      let c = make_rules_from_seed(seeds.c, 3)
      let target = policy_target_of(Dice(seeds.a ^ seeds.b ^ seeds.c))

      // Commutativity: (a ++ b) == (b ++ a)
      let ab = @product.evaluate_policy(
        ReadOnlyArray::from_array(a + b),
        target,
      )
      let ba = @product.evaluate_policy(
        ReadOnlyArray::from_array(b + a),
        target,
      )
      // Associativity: ((a ++ b) ++ c) == (c ++ b ++ a)
      let abc = @product.evaluate_policy(
        ReadOnlyArray::from_array(a + b + c),
        target,
      )
      let cba = @product.evaluate_policy(
        ReadOnlyArray::from_array(c + b + a),
        target,
      )
      // Idempotence: (a ++ a) == a
      let aa = @product.evaluate_policy(
        ReadOnlyArray::from_array(a + a),
        target,
      )
      let single = @product.evaluate_policy(
        ReadOnlyArray::from_array(a),
        target,
      )
      @expect.expect_all(s => {
        s.expect(ab, label="commutative").to_equal(ba)
        s.expect(abc, label="associative").to_equal(cba)
        s.expect(aa, label="idempotent").to_equal(single)
      })
    },
    count=200U,
    max_size=20U,
    seed=0x504F4C01UL,
  )
}

///|
test "Law: evaluate_policy_across_targets is permutation-invariant across multi-product capabilities and preserves every product tier and component obligation" {
  let scheme = @product.SchemeId::default_scheme()
  let sec_ob = @product.PolicyObligation::of_text("security-review")
  let quorum_ob = @product.PolicyObligation::of_text("quorum")
  let prod_a_rule : @product.PolicyRule = {
    id: "prod-a",
    scheme,
    status: Active,
    authority: ProductAuthority("kb:/prod-a/product.md"),
    selector: {
      ..@product.PolicySelector::any(),
      product: Some("kb:/prod-a/product.md"),
    },
    minimum: SeparateActors,
    obligations: [],
    requires_classification: false,
    rationale: None,
  }
  let prod_b_rule : @product.PolicyRule = {
    id: "prod-b",
    scheme,
    status: Active,
    authority: ProductAuthority("kb:/prod-b/product.md"),
    selector: {
      ..@product.PolicySelector::any(),
      product: Some("kb:/prod-b/product.md"),
    },
    minimum: IndependentHumanApproval,
    obligations: [quorum_ob],
    requires_classification: false,
    rationale: None,
  }
  let comp_b_rule : @product.PolicyRule = {
    id: "comp-b",
    scheme,
    status: Active,
    authority: ComponentAuthority("kb:/prod-b/api.md"),
    selector: {
      ..@product.PolicySelector::any(),
      component: Some("kb:/prod-b/api.md"),
    },
    minimum: IndependentReview,
    obligations: [sec_ob],
    requires_classification: false,
    rationale: None,
  }
  let target_a : @product.PolicyTarget = {
    suite: Some("kb:/suite.md"),
    product: Some("kb:/prod-a/product.md"),
    component: Some("kb:/prod-a/ui.md"),
    capability: Some("kb:/caps/checkout.md"),
    source_paths: ["apps/ui"],
    activity: None,
    classifications: [
      {
        scheme,
        category: @product.RiskCategory("local"),
        status: Active,
        reason: None,
        authority: ComponentAuthority("kb:/prod-a/ui.md"),
      },
    ],
  }
  let target_b : @product.PolicyTarget = {
    suite: Some("kb:/suite.md"),
    product: Some("kb:/prod-b/product.md"),
    component: Some("kb:/prod-b/api.md"),
    capability: Some("kb:/caps/checkout.md"),
    source_paths: ["pkgs/billing"],
    activity: None,
    classifications: [
      {
        scheme,
        category: @product.RiskCategory("shared"),
        status: Active,
        reason: None,
        authority: ComponentAuthority("kb:/prod-b/api.md"),
      },
    ],
  }
  let rules : ReadOnlyArray[@product.PolicyRule] = [
    prod_a_rule, prod_b_rule, comp_b_rule,
  ]
  let ab = @product.evaluate_policy_across_targets(rules, [target_a, target_b])
  let ba = @product.evaluate_policy_across_targets(rules, [target_b, target_a])
  assert_eq(ab, ba)
  assert_eq(ab.effective_minimum, IndependentHumanApproval)
  assert_true(ab.obligations.contains(quorum_ob))
  assert_true(ab.obligations.contains(sec_ob))
  // Distinct categories on two distinct components must NOT produce CategoryContradiction.
  assert_false(ab.conflicts.iter().any(c => c is CategoryContradiction(..)))
}

///|
test "Law: adding rules is monotone for effective_minimum and preserves all active obligations" {
  @expect.for_all(
    (seeds : Seeds) => {
      let base = make_rules_from_seed(seeds.a, 4)
      let extra = make_rules_from_seed(seeds.b, 3)
      let target = policy_target_of(Dice(seeds.c))
      let eval_base = @product.evaluate_policy(
        ReadOnlyArray::from_array(base),
        target,
      )
      let eval_more = @product.evaluate_policy(
        ReadOnlyArray::from_array(base + extra),
        target,
      )
      let all_preserved = eval_base.obligations
        .iter()
        .all(ob => eval_more.obligations.contains(ob))
      @expect.expect_all(s => {
        s
        .expect(
          eval_more.effective_minimum.rank() >=
          eval_base.effective_minimum.rank(),
          label="monotone minimum",
        )
        .to_equal(true)
        s
        .expect(all_preserved, label="active obligations preserved")
        .to_equal(true)
      })
    },
    count=200U,
    max_size=20U,
    seed=0x504F4C02UL,
  )
}

///|
test "Law: narrower component rule cannot weaken a matching suite floor" {
  @expect.for_all(
    (seeds : Seeds) => {
      let dice = Dice(seeds.a)
      let scheme = policy_scheme_of(dice)
      let suite_min : @product.AssuranceTier = if dice.roll(2) == 0 {
        IndependentReview
      } else {
        IndependentHumanApproval
      }
      let comp_min : @product.AssuranceTier = if suite_min == IndependentReview {
        SeparateActors
      } else if dice.roll(2) == 0 {
        SeparateActors
      } else {
        IndependentReview
      }
      let suite_rule : @product.PolicyRule = {
        id: "suite:floor",
        scheme,
        status: Active,
        authority: SuiteAuthority("/suite.md"),
        selector: {
          ..@product.PolicySelector::any(),
          suite: Some("/suite.md"),
        },
        minimum: suite_min,
        obligations: [],
        requires_classification: false,
        rationale: None,
      }
      let comp_rule : @product.PolicyRule = {
        id: "comp:weaker",
        scheme,
        status: Active,
        authority: ComponentAuthority("/shared/policy.md"),
        selector: {
          ..@product.PolicySelector::any(),
          component: Some("/shared/policy.md"),
        },
        minimum: comp_min,
        obligations: [],
        requires_classification: false,
        rationale: None,
      }
      let target : @product.PolicyTarget = {
        suite: Some("/suite.md"),
        product: Some("/mc/product.md"),
        component: Some("/shared/policy.md"),
        capability: None,
        source_paths: ["pkgs/rego"],
        activity: None,
        classifications: [],
      }
      let eval = @product.evaluate_policy([suite_rule, comp_rule], target)
      let flagged = eval.conflicts
        .iter()
        .any(c => {
          match c {
            WeakeningAttempted(
              higher_authority=SuiteAuthority("/suite.md"),
              lower_authority=ComponentAuthority("/shared/policy.md"),
              ..
            ) => true
            _ => false
          }
        })
      @expect.expect_all(s => {
        s.expect(eval.effective_minimum, label="floor kept").to_equal(suite_min)
        s.expect(flagged, label="weakening flagged").to_equal(true)
      })
    },
    count=120U,
    max_size=20U,
    seed=0x504F4C03UL,
  )
}

///|
test "Law: Require/Prohibit contradiction, category contradiction, and missing required classification" {
  @expect.for_all(
    (seeds : Seeds) => {
      let dice = Dice(seeds.a)
      let scheme = policy_scheme_of(dice)
      let cond = policy_condition_of(dice)
      let r1 : @product.PolicyRule = {
        id: "r-req",
        scheme,
        status: Active,
        authority: SuiteAuthority("/suite.md"),
        selector: @product.PolicySelector::any(),
        minimum: IndependentReview,
        obligations: [Require(cond)],
        requires_classification: true,
        rationale: None,
      }
      let r2 : @product.PolicyRule = {
        id: "r-proh",
        scheme,
        status: Active,
        authority: ProductAuthority("/p.md"),
        selector: @product.PolicySelector::any(),
        minimum: IndependentReview,
        obligations: [Prohibit(cond)],
        requires_classification: false,
        rationale: None,
      }
      let missing_target : @product.PolicyTarget = {
        suite: Some("/suite.md"),
        product: Some("/p.md"),
        component: None,
        capability: None,
        source_paths: [],
        activity: None,
        classifications: [],
      }
      let eval_missing = @product.evaluate_policy([r1, r2], missing_target)
      let has_ob_conflict = eval_missing.conflicts
        .iter()
        .any(c => {
          match c {
            ObligationContradiction(condition~, ..) => condition == cond
            _ => false
          }
        })
      let cat_a = @product.RiskCategory("local") catch {
        _ => abort("valid risk category")
      }
      let cat_b = @product.RiskCategory("critical") catch {
        _ => abort("valid risk category")
      }
      let conflict_target : @product.PolicyTarget = {
        ..missing_target,
        classifications: [
          {
            scheme,
            category: cat_a,
            status: Active,
            reason: None,
            authority: ProductAuthority("/p.md"),
          },
          {
            scheme,
            category: cat_b,
            status: Active,
            reason: None,
            authority: ComponentAuthority("/c.md"),
          },
        ],
      }
      let eval_cat = @product.evaluate_policy([r1], conflict_target)
      let has_cat_conflict = eval_cat.conflicts
        .iter()
        .any(c => {
          match c {
            CategoryContradiction(scheme=s, ..) => s == scheme
            _ => false
          }
        })
      @expect.expect_all(s => {
        s
        .expect(has_ob_conflict, label="obligation contradiction")
        .to_equal(true)
        s
        .expect(
          eval_missing.unknown_classification,
          label="unknown when missing",
        )
        .to_equal(true)
        s
        .expect(eval_cat.unknown_classification, label="known when classified")
        .to_equal(false)
        s
        .expect(has_cat_conflict, label="category contradiction")
        .to_equal(true)
      })
    },
    count=120U,
    max_size=20U,
    seed=0x504F4C04UL,
  )
}

///|
test "Law: resolve_component_product assigns at most one active owner per component even with cross-product capabilities" {
  @expect.for_all(
    (seeds : Seeds) => {
      let dice = Dice(seeds.a)
      let owner_ref = dice.pick([
        "/suite.md", "/alpha/product.md", "/beta/product.md",
      ])
      let files : Array[(String, String)] = [
        ("kb/demo/index.md", "---\nokf_version: \"0.3\"\ntitle: Demo\n---\n"),
        (
          "kb/demo/suite.md", "---\ntype: Product Suite\ntitle: Demo Suite\nproducts: [/alpha/product.md, /beta/product.md]\n---\n\n## Charter\n\nSuite.\n",
        ),
        (
          "kb/demo/alpha/product.md", "---\ntype: Product\ntitle: Alpha\nsuite: /suite.md\n---\n\n## Charter\n\nAlpha.\n",
        ),
        (
          "kb/demo/beta/product.md", "---\ntype: Product\ntitle: Beta\nsuite: /suite.md\n---\n\n## Charter\n\nBeta.\n",
        ),
        (
          "kb/demo/shared/comp.md",
          "---\ntype: Component\ntitle: Shared Comp\nproduct: \{owner_ref}\n---\n\n## Charter\n\nShared.\n",
        ),
        (
          "kb/demo/alpha/ui.md", "---\ntype: Component\ntitle: Alpha UI\nproduct: /alpha/product.md\nconnections:\n  - target: /shared/comp.md\n    relation: calls\n---\n\n## Charter\n\nAlpha UI.\n",
        ),
        (
          "kb/demo/capabilities/flow.md", "---\ntype: Capability\ntitle: Shared Flow\nx-components: [/alpha/ui.md, /shared/comp.md]\n---\n\n# Shared Flow\n",
        ),
      ]
      let set = @okf.DocumentSet::of_texts(files)
      let profile : &@knowledge.Profile = @product.ProductProfile()
      let knowledge = @knowledge.discover(set, profiles=[profile])
      let bundle = knowledge.bundles()[0]
      let shared_doc = bundle
        .document(@okf.BundlePath("/shared/comp.md"))
        .unwrap()
      let resolved = @product.resolve_component_product(
        knowledge, bundle, shared_doc,
      )
      match resolved {
        Ok(Some(owner_key)) =>
          @expect.expect(owner_key.path, label="single owner").to_equal(
            @okf.BundlePath(owner_ref),
          )
        _ =>
          @expect.expect(false, label="expected resolved owner").to_equal(true)
      }
    },
    count=60U,
    max_size=20U,
    seed=0x504F4C05UL,
  )
}
