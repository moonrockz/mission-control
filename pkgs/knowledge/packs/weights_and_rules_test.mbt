///|
fn pts(text : String) -> @knowledge.Points {
  @knowledge.Points(text) catch {
    _ => panic()
  }
}

///|
fn rn(text : String) -> @knowledge.RuleName {
  @knowledge.RuleName(text) catch {
    _ => panic()
  }
}

///|
fn bl(text : String) -> @okf.BundleLabel {
  @okf.BundleLabel(text) catch {
    _ => panic()
  }
}

///|
fn po(text : String) -> @packs.PackOrigin {
  @packs.PackOrigin(text) catch {
    _ => panic()
  }
}

///|
test "pack parses exact decimal weights directly from YAML text" {
  let pack = @packs.RulePack(
    po("rules/weights.yaml"),
    (
      #|pack: weights
      #|rules:
      #|  - name: r-tenth
      #|    weight: 0.1
      #|    section: Summary
      #|  - name: r-eighth
      #|    weight: 0.125
      #|    section: Summary
      #|  - name: r-three-tenths
      #|    weight: 0.3
      #|    section: Summary
      #|  - name: r-default
      #|    section: Summary
      #|
    ),
  )
  @expect.expect_all(s => {
    s.expect(pack.rules()[0].weight().to_string()).to_equal("0.1")
    s.expect(pack.rules()[1].weight().to_string()).to_equal("0.125")
    s.expect(pack.rules()[2].weight().to_string()).to_equal("0.3")
    s.expect(pack.rules()[3].weight()).to_equal(@knowledge.Points::zero())
  })
}

///|
test "pack refuses negative, exponent, and >6 decimal weights with rule name and line" {
  let cases : Array[(String, String)] = [
    ("neg-weight", "-3"),
    ("exp-weight", "1e0"),
    ("too-precise-weight", "100.00000000000000001"),
  ]
  @expect.expect_all(s => {
    for c in cases {
      let (rule_id, raw_weight) = c
      let yaml = "pack: bad\nrules:\n  - name: \{rule_id}\n    weight: \{raw_weight}\n    section: A\n"
      let res : Result[@packs.RulePack, @packs.PackError] = Ok(
        @packs.RulePack(po("rules/bad.yaml"), yaml),
      ) catch {
        e => Err(e)
      }
      match res {
        Err(@packs.PackError(line~, problem~)) => {
          s.expect(line).to_equal(4)
          s.expect(problem.message().contains(rule_id)).to_equal(true)
        }
        Ok(_) => s.expect("expected parse error for \{raw_weight}").to_equal("")
      }
    }
  })
}

///|
test "pack rule with part selector and weight parses for parts check and fails for rego" {
  let ok_pack = @packs.RulePack(
    po("rules/team.yaml"),
    (
      #|pack: team-requirements
      #|rules:
      #|  - name: requirement-scenario-limit
      #|    severity: info
      #|    weight: 0.25
      #|    select: { type: Requirements Specification, part: { type: Requirement } }
      #|    parts: { of: { type: Scenario }, min: 0, max: 3 }
      #|
    ),
  )
  @expect.expect(ok_pack.rules()[0].weight().to_string()).to_equal("0.25")
  let bad_rego : Result[@packs.RulePack, @packs.PackError] = Ok(
    @packs.RulePack(
      po("rules/bad-rego.yaml"),
      (
        #|pack: bad-rego
        #|rules:
        #|  - name: bad-part-rego
        #|    weight: 2
        #|    select: { part: { type: Requirement } }
        #|    rego: |
        #|      package p
        #|      deny if { false }
        #|
      ),
    ),
  ) catch {
    e => Err(e)
  }
  @expect.expect(
    bad_rego
    is Err(
      @packs.PackError(
        problem=UnsupportedPartCheck("bad-part-rego", "rego"),
        ..
      ),
    ),
  ).to_equal(true)
}

///|
test "weight layers enforce policy root authority and stricter-only bundles" {
  let root_pack = @packs.PackSource(
    @packs.PackLoad::read(
      po("rules/root.yaml"),
      (
        #|pack: root
        #|rules:
        #|  - name: r-scored
        #|    weight: 8
        #|    section: A
        #|  - name: r-overridable
        #|    weight: 8
        #|    overridable: true
        #|    section: A
        #|  - name: r-unscored
        #|    section: A
        #|
      ),
    ),
  )
  let bundle_pack = @packs.PackSource(
    @packs.PackLoad::read(
      po("design/.rules/b.yaml"),
      (
        #|pack: b
        #|rules:
        #|  - name: step-needs-owner
        #|    weight: 5
        #|    section: A
        #|
      ),
    ),
  )
  // Bundle raises r-scored (ok), tries to lower r-scored? No, test each scenario:
  let raised = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[root_pack], weights=[(rn("r-scored"), pts("8"))]),
    [
      @packs.Layer::bundle(bl("design"), sources=[bundle_pack], weights=[
        (rn("r-scored"), pts("12")),
        (rn("r-overridable"), pts("0")),
        (rn("r-unscored"), pts("5")),
      ]),
    ],
  )
  @expect.expect_all(s => {
    let r_scored = raised.rule(rn("r-scored")).unwrap()
    s.expect(r_scored.default_weight).to_equal(pts("8"))
    s.expect(r_scored.weight).to_equal(pts("12"))
    s
    .expect(r_scored.weight_layer)
    .to_equal(Some(@packs.LayerOrigin::BundleLayer(bl("design"))))
    let r_over = raised.rule(rn("r-overridable")).unwrap()
    s.expect(r_over.weight).to_equal(@knowledge.Points::zero())
    let r_unscored = raised.rule(rn("r-unscored")).unwrap()
    s.expect(r_unscored.weight).to_equal(@knowledge.Points::zero())
    let r_bundle = raised.rule(rn("step-needs-owner")).unwrap()
    s.expect(r_bundle.default_weight).to_equal(pts("5"))
    s.expect(r_bundle.weight).to_equal(@knowledge.Points::zero())
    // Two refusals: bundle pack weight on step-needs-owner, and bundle setting weight on r-unscored.
    let refused = raised
      .issues()
      .iter()
      .filter(p => p.0 == @packs.rule_override_refused())
      .collect()
    s.expect(refused.length()).to_equal(2)
  })

  // Lowering non-overridable weight is refused and keeps root weight.
  let lowered = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[root_pack]),
    [@packs.Layer::bundle(bl("design"), weights=[(rn("r-scored"), pts("2"))])],
  )
  @expect.expect_all(s => {
    s.expect(lowered.rule(rn("r-scored")).unwrap().weight).to_equal(pts("8"))
    let refused = lowered
      .issues()
      .iter()
      .filter(p => p.0 == @packs.rule_override_refused())
      .map(p => p.1.message)
      .collect()
    s.expect(refused.length()).to_equal(1)
    s.expect(refused[0].contains("design")).to_equal(true)
    s.expect(refused[0].contains("r-scored")).to_equal(true)
  })
}

///|
test "replacement permit enforces merge order, same-layer permit, and policy rules" {
  let root_pack = @packs.PackSource(
    @packs.PackLoad::read(
      po("rules/root.yaml"),
      (
        #|pack: root
        #|rules:
        #|  - name: decision-needs-owner
        #|    severity: error
        #|    weight: 8
        #|    section: A
        #|
      ),
    ),
  )
  let b_refuse = @packs.PackSource(
    @packs.PackLoad::read(
      po("design/.rules/r.yaml"),
      (
        #|pack: r
        #|rules:
        #|  - name: design-decision-needs-owner
        #|    replaces: decision-needs-owner
        #|    section: A
        #|
      ),
    ),
  )
  // Refused replacement of non-overridable root rule by bundle.
  let plan_refused = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[root_pack]),
    [@packs.Layer::bundle(bl("design"), sources=[b_refuse])],
  )
  @expect.expect_all(s => {
    s
    .expect(plan_refused.rule(rn("decision-needs-owner")).unwrap().active())
    .to_equal(true)
    let new_rule = plan_refused.rule(rn("design-decision-needs-owner")).unwrap()
    s.expect(new_rule.active()).to_equal(true)
    s.expect(new_rule.replaces).to_equal(None)
    let msgs = plan_refused
      .issues()
      .iter()
      .filter(p => p.0 == @packs.rule_override_refused())
      .map(p => p.1.message)
      .collect()
    s.expect(msgs.length()).to_equal(1)
    s.expect(msgs[0].contains("decision-needs-owner")).to_equal(true)
    s.expect(msgs[0].contains("design-decision-needs-owner")).to_equal(true)
  })

  // Same-layer replacement across two bundle packs in order vs reversed order.
  let p_dates = @packs.PackSource(
    @packs.PackLoad::read(
      po("design/.rules/dates.yaml"),
      "pack: dates\nrules:\n  - name: decision-needs-date\n    section: A\n",
    ),
  )
  let p_iso = @packs.PackSource(
    @packs.PackLoad::read(
      po("design/.rules/iso-dates.yaml"),
      "pack: iso\nrules:\n  - name: decision-needs-iso-date\n    replaces: decision-needs-date\n    section: A\n",
    ),
  )
  let in_order = @packs.RulePlan::merge([], @packs.PolicyLayer(), [
    @packs.Layer::bundle(bl("design"), sources=[p_dates, p_iso]),
  ])
  @expect.expect_all(s => {
    s
    .expect(in_order.rule(rn("decision-needs-date")).unwrap().active())
    .to_equal(false)
    s
    .expect(in_order.rule(rn("decision-needs-iso-date")).unwrap().replaces)
    .to_equal(Some(rn("decision-needs-date")))
    s.expect(in_order.issues().length()).to_equal(0)
  })
  let reversed = @packs.RulePlan::merge([], @packs.PolicyLayer(), [
    @packs.Layer::bundle(bl("design"), sources=[p_iso, p_dates]),
  ])
  @expect.expect_all(s => {
    s
    .expect(reversed.rule(rn("decision-needs-date")).unwrap().active())
    .to_equal(true)
    s
    .expect(reversed.rule(rn("decision-needs-iso-date")).unwrap().active())
    .to_equal(true)
    s
    .expect(
      reversed.issues().iter().any(p => p.0 == @packs.rule_pack_invalid()),
    )
    .to_equal(true)
  })

  // Policy root replaces rule-disabled; bundle cannot replace rule-override-refused.
  let root_replaces_policy = @packs.PackSource(
    @packs.PackLoad::read(
      po("rules/pol.yaml"),
      "pack: pol\nrules:\n  - name: team-disabled-report\n    replaces: rule-disabled\n    section: A\n",
    ),
  )
  let bundle_replaces_policy = @packs.PackSource(
    @packs.PackLoad::read(
      po("design/.rules/pol.yaml"),
      "pack: bpol\nrules:\n  - name: team-refusals\n    replaces: rule-override-refused\n    section: A\n",
    ),
  )
  let plan_pol = @packs.RulePlan::merge(
    [@knowledge.advisory()],
    @packs.PolicyLayer(sources=[root_replaces_policy]),
    [
      @packs.Layer::bundle(bl("design"), sources=[bundle_replaces_policy], disabled=[
        rn("link-broken"),
      ]),
    ],
  )
  let kb = @okf.discover(
    @okf.DocumentSet::of_texts([
      ("design/index.md", "---\nokf_version: \"0.3\"\n---\n"),
    ]),
  )
  let report = @knowledge.validate(
    kb,
    plan_pol.rule_sets(),
    @okf.FixedClock(@okf.Instant::of_millis(0L)),
    config=plan_pol.config(),
    profiles=plan_pol.profiles(),
  )
  @expect.expect_all(s => {
    s
    .expect(plan_pol.rule(rn("team-disabled-report")).unwrap().replaces)
    .to_equal(Some(@packs.rule_disabled()))
    s.expect(report.of_rule(@packs.rule_disabled()).length()).to_equal(0)
    s
    .expect(plan_pol.rule(rn("team-refusals")).unwrap().replaces)
    .to_equal(None)
    let refusals = report.of_rule(@packs.rule_override_refused())
    s.expect(refusals.length()).to_equal(1)
    s.expect(refusals[0].message.contains("team-refusals")).to_equal(true)
    s
    .expect(refusals[0].message.contains("rule-override-refused"))
    .to_equal(true)
  })
}

///|
test "scoring_rules, failed_root_sources, and plan_problems" {
  let ok_pack = @packs.PackSource(
    @packs.PackLoad::read(
      po("rules/ok.yaml"),
      (
        #|pack: ok
        #|rules:
        #|  - name: r-active
        #|    weight: 5
        #|    section: A
        #|  - name: r-disabled
        #|    weight: 5
        #|    section: A
        #|  - name: r-replaced
        #|    weight: 5
        #|    overridable: true
        #|    section: A
        #|
      ),
    ),
  )
  let bad_root_rego = @packs.RegoSource(
    @packs.RegoPolicyLoad::read(po("rules/bad.rego"), "package p\ndeny if {\n"),
  )
  let bad_root_pack = @packs.PackSource(
    @packs.PackLoad::read(
      po("rules/bad.yaml"),
      "pack: bad\nrules:\n  - name: Bad_Name\n    section: A\n",
    ),
  )
  let bad_bundle_pack = @packs.PackSource(
    @packs.PackLoad::read(
      po("design/.rules/bad.yaml"),
      "pack: bad\nrules:\n  - name: Bad_Name\n    section: A\n",
    ),
  )
  let bundle_repl = @packs.PackSource(
    @packs.PackLoad::read(
      po("design/.rules/repl.yaml"),
      "pack: repl\nrules:\n  - name: r-new\n    replaces: r-replaced\n    weight: 2\n    section: A\n",
    ),
  )
  let plan = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(
      sources=[ok_pack, bad_root_rego, bad_root_pack],
      weights=[(@packs.rule_rego_classifier_failed(), pts("8"))],
      disabled=[rn("r-disabled")],
    ),
    [@packs.Layer::bundle(bl("design"), sources=[bad_bundle_pack, bundle_repl])],
  ).with_configuration_problem("mission-control.toml", "TOML syntax error")
  @expect.expect_all(s => {
    let scoring_names = plan.scoring_rules().iter().map(r => r.name).collect()
    s.expect(scoring_names).to_equal([rn("r-active")])
    s.expect(plan.failed_root_sources().length()).to_equal(2)
    s.expect(plan.failed_root_sources()[0].file).to_equal("rules/bad.rego")
    s.expect(plan.failed_root_sources()[1].file).to_equal("rules/bad.yaml")
    s.expect(plan.plan_problems().length()).to_equal(3)
    s.expect(plan.plan_problems()[2].file).to_equal("mission-control.toml")
  })
}

///|
test "validate_with_selections records bundle default status, code rule NotSelected, and part trust" {
  let status_pack = @packs.PackSource(
    @packs.PackLoad::read(
      po("rules/status.yaml"),
      (
        #|pack: status
        #|rules:
        #|  - name: stable-needs-summary
        #|    weight: 5
        #|    select: { status: stable }
        #|    section: Summary
        #|
      ),
    ),
  )
  let dict_rule = @knowledge.Rule(rn("dict-audit"), Warning, _ => [])
    .with_weight(pts("15"))
    .with_scored_parts((view, _) => {
      if "\{view.subject().workspace_path()}".contains("audited") {
        @knowledge.Selection::Resource
      } else {
        @knowledge.Selection::NotSelected
      }
    })
  let plan = @packs.RulePlan::merge(
    [@knowledge.RuleSet("dict", [dict_rule])],
    @packs.PolicyLayer(sources=[status_pack]),
    [],
  )
  let doc_text = "---\ntype: Concept\n---\n# Note\n\n## Summary\nHello.\n"
  let kb_with_default = @okf.discover(
    @okf.DocumentSet::of_texts([
      (
        "docs/index.md", "---\nokf_version: \"0.3\"\nstatus_default: stable\n---\n",
      ),
      ("docs/notes.md", doc_text),
      ("docs/audited.md", doc_text),
    ]),
  )
  let kb_without_default = @okf.discover(
    @okf.DocumentSet::of_texts([
      ("docs/index.md", "---\nokf_version: \"0.3\"\n---\n"),
      ("docs/notes.md", doc_text),
    ]),
    options=@okf.Options::default().update(status_default=None),
  )
  let clock = @okf.FixedClock(@okf.Instant::of_millis(0L))
  let val1 = plan.validate_with_selections(kb_with_default, clock)
  let val2 = plan.validate_with_selections(kb_without_default, clock)
  let notes_key : @okf.DocKey = {
    bundle: bl("docs"),
    path: @okf.BundlePath("/notes.md"),
  }
  let audited_key : @okf.DocKey = {
    bundle: bl("docs"),
    path: @okf.BundlePath("/audited.md"),
  }
  @expect.expect_all(s => {
    s
    .expect(val1.selections_for(notes_key))
    .to_equal(
      ReadOnlyArray::from_array([
        @knowledge.RuleSelection(rule=rn("dict-audit"), selection=NotSelected),
        @knowledge.RuleSelection(
          rule=rn("stable-needs-summary"),
          selection=Resource,
        ),
      ]),
    )
    s
    .expect(val1.selections_for(audited_key))
    .to_equal(
      ReadOnlyArray::from_array([
        @knowledge.RuleSelection(rule=rn("dict-audit"), selection=Resource),
        @knowledge.RuleSelection(
          rule=rn("stable-needs-summary"),
          selection=Resource,
        ),
      ]),
    )
    s
    .expect(val2.selections_for(notes_key))
    .to_equal(
      ReadOnlyArray::from_array([
        @knowledge.RuleSelection(rule=rn("dict-audit"), selection=NotSelected),
        @knowledge.RuleSelection(
          rule=rn("stable-needs-summary"),
          selection=NotSelected,
        ),
      ]),
    )
  })

  // Runbook whose only Step facts come from bundle: root rule without permit gets NotSelected, with permit gets Parts.
  let root_step = @packs.PackSource(
    @packs.PackLoad::read(
      po("rules/steps.yaml"),
      (
        #|pack: steps
        #|rules:
        #|  - name: step-check
        #|    weight: 4
        #|    select: { type: Runbook, part: { type: Step } }
        #|    parts: { of: { type: Note }, min: 0 }
        #|
      ),
    ),
  )
  let bundle_step = @packs.PackSource(
    @packs.PackLoad::read(
      po("ops/.rules/steps.yaml"),
      (
        #|pack: ops-steps
        #|classify:
        #|  - name: step-items
        #|    match: { kind: list-item }
        #|    assert: { type: Step }
        #|
      ),
    ),
  )
  let kb_runbook = @okf.discover(
    @okf.DocumentSet::of_texts([
      ("ops/index.md", "---\nokf_version: \"0.3\"\n---\n"),
      ("ops/runbook.md", "---\ntype: Runbook\n---\n# Run\n\n- step one\n"),
    ]),
  )
  let rb_key : @okf.DocKey = {
    bundle: bl("ops"),
    path: @okf.BundlePath("/runbook.md"),
  }
  let no_permit = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[root_step]),
    [@packs.Layer::bundle(bl("ops"), sources=[bundle_step])],
  )
  let with_permit = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[root_step], trust_lower_facts=[rn("step-check")]),
    [@packs.Layer::bundle(bl("ops"), sources=[bundle_step])],
  )
  let v_no = no_permit.validate_with_selections(kb_runbook, clock)
  let v_yes = with_permit.validate_with_selections(kb_runbook, clock)
  @expect.expect_all(s => {
    s
    .expect(v_no.selections_for(rb_key))
    .to_equal(
      ReadOnlyArray::from_array([
        @knowledge.RuleSelection(rule=rn("step-check"), selection=NotSelected),
      ]),
    )
    let yes_sels = v_yes.selections_for(rb_key)
    s.expect(yes_sels.length()).to_equal(1)
    s.expect(yes_sels[0].selection is Parts(_)).to_equal(true)
  })
}

///|
priv struct FakeProductProfile {}

///|
impl @knowledge.Profile for FakeProductProfile with fn name(_self) {
  "fake-openspec"
}

///|
impl @knowledge.Profile for FakeProductProfile with fn derive_metadata(
  _self,
  doc,
) {
  if doc.path().to_string().has_suffix("/proposal.md") {
    Some(@okf.Fields([("type", @okf.Value::Scalar("Change"))]))
  } else {
    None
  }
}

///|
test "pack vocabulary is filtered by trust while product profiles apply to every rule" {
  let bundle_vocab_only = @packs.PackSource(
    @packs.PackLoad::read(
      po("team-x/.rules/vocab.yaml"),
      (
        #|pack: team-x-vocab
        #|vocabulary:
        #|  - key: audience
        #|    description: Target readers
        #|rules:
        #|  - name: bundle-needs-audience
        #|    select: { type: Guide }
        #|    require: { fields: [audience] }
        #|
      ),
    ),
  )
  let kb = @okf.discover(
    @okf.DocumentSet::of_texts([
      ("team-x/index.md", "---\nokf_version: \"0.3\"\n---\n"),
      ("team-x/guide.md", "---\ntype: Guide\naudience: devs\n---\n# Guide\n"),
    ]),
  )
  let clock = @okf.FixedClock(@okf.Instant::of_millis(0L))
  // Without permit: frontmatter-unknown-key reports `audience`.
  let plan_no = @packs.RulePlan::merge(
    [@knowledge.okf_v03_conformance(), @knowledge.advisory()],
    @packs.PolicyLayer(),
    [@packs.Layer::bundle(bl("team-x"), sources=[bundle_vocab_only])],
  )
  let rep_no = @knowledge.validate(
    kb,
    plan_no.rule_sets(),
    clock,
    config=plan_no.config(),
    profiles=plan_no.profiles(),
  )
  // With permit: frontmatter-unknown-key trusts bundle vocabulary and reports nothing.
  let plan_yes = @packs.RulePlan::merge(
    [@knowledge.okf_v03_conformance(), @knowledge.advisory()],
    @packs.PolicyLayer(trust_lower_facts=[rn("frontmatter-unknown-key")]),
    [@packs.Layer::bundle(bl("team-x"), sources=[bundle_vocab_only])],
  )
  let rep_yes = @knowledge.validate(
    kb,
    plan_yes.rule_sets(),
    clock,
    config=plan_yes.config(),
    profiles=plan_yes.profiles(),
  )
  @expect.expect_all(s => {
    let unk_no = rep_no.of_rule(rn("frontmatter-unknown-key"))
    s.expect(unk_no.length()).to_equal(1)
    s.expect(unk_no[0].message.contains("audience")).to_equal(true)
    s.expect(rep_no.of_rule(rn("bundle-needs-audience")).length()).to_equal(0)
    s
    .expect(rep_yes.of_rule(rn("frontmatter-unknown-key")).length())
    .to_equal(0)
  })

  // Product profile named by a bundle layer applies to a policy-root pack rule.
  let root_owner = @packs.PackSource(
    @packs.PackLoad::read(
      po("rules/owner.yaml"),
      (
        #|pack: owner
        #|rules:
        #|  - name: change-needs-owner
        #|    weight: 8
        #|    select: { type: Change }
        #|    require: { fields: [owner] }
        #|
      ),
    ),
  )
  let prod : &@knowledge.Profile = FakeProductProfile::{ }
  let kb_prod = @knowledge.discover(
    @okf.DocumentSet::of_texts([
      ("team-x/index.md", "---\nokf_version: \"0.3\"\n---\n"),
      ("team-x/changes/add-status/proposal.md", "# Proposal\n"),
    ]),
    profiles=[prod],
  )
  let plan_prod = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[root_owner]),
    [@packs.Layer::bundle(bl("team-x"), sources=[ProfileSource(prod)])],
  )
  let rep_prod = plan_prod.validate_with_selections(kb_prod, clock)
  @expect.expect(rep_prod.report().of_rule(rn("change-needs-owner")).length()).to_equal(
    1,
  )
}
