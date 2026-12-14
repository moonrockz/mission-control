///|
struct ScoringState {
  mut doc_cards : Map[String, @scoring.Scorecard]
  mut container_card : @scoring.Scorecard?
  mut rubric : @scoring.Rubric?
  mut last_doc_card : @scoring.Scorecard?
  mut raised_weight : String
  mut default_weight : String
  mut vocab_weight : String
}

///|
fn ScoringState::empty() -> ScoringState {
  {
    doc_cards: Map([]),
    container_card: None,
    rubric: None,
    last_doc_card: None,
    raised_weight: "0.5",
    default_weight: "0.25",
    vocab_weight: "8",
  }
}

///|
fn configure_scoring(world : OkfWorld, setup : @moonspec.Setup) -> Unit {
  setup.given3(
    "the worked example change {string} with team weight {string} raised from {string}",
    (_slug : String, raised : String, def_w : String) => {
      world.scoring.raised_weight = raised
      world.scoring.default_weight = def_w
    },
  )
  setup.when1("the change {string} is scored", (slug : String) => {
    let team_pack = @packs.PackSource(
      @packs.PackLoad::read(
        @packs.PackOrigin(".rules/team-requirements.yaml"),
        "pack: team-requirements\nclassify:\n  - name: req-sec\n    match: { kind: section, level: 3, title: \"Requirement: {name}\" }\n    assert: { type: Requirement, name: \"{name}\" }\n  - name: scen-sec\n    match: { kind: section, level: 4, title: \"Scenario: {name}\" }\n    assert: { type: Scenario, name: \"{name}\" }\nrules:\n  - name: requirement-scenario-limit\n    severity: info\n    weight: \{world.scoring.default_weight}\n    select: { type: Requirements Specification, baseline: proposed, part: { type: Requirement } }\n    parts: { of: { type: Scenario }, min: 0, max: 3 }\n  - name: openspec-requirement-no-scenario\n    severity: error\n    weight: 8\n    select: { type: Requirements Specification, baseline: proposed, part: { type: Requirement } }\n    parts: { of: { type: Scenario }, min: 1 }\n  - name: openspec-document-too-short\n    severity: warn\n    weight: 15\n    select: { type: Doc }\n    section: Overview\n  - name: dictionary-deprecated-synonym\n    severity: warn\n    weight: 15\n    select: { type: Proposal }\n    require: { fields: [preferred_term] }\n",
      ),
    )
    let plan = @packs.RulePlan::merge(
      [],
      @packs.PolicyLayer(sources=[team_pack], weights=[
        (
          @knowledge.RuleName("requirement-scenario-limit"),
          @knowledge.Points(world.scoring.raised_weight),
        ),
      ]),
      [],
    )
    let rubric = @scoring.Rubric::of_plan(plan)
    world.scoring.rubric = Some(rubric)
    let change_id = "urn:mc:intent:\{slug}-5f0c9a1b"
    let spec_md =
      #|---
      #|type: Requirements Specification
      #|baseline: proposed
      #|---
      #|# Spec
      #|
      #|## ADDED Requirements
      #|
      #|### Requirement: Show status
      #|The system SHALL show status.
      #|
      #|#### Scenario: Visible
      #|- **WHEN** user opens view
      #|- **THEN** status is shown
      #|
      #|### Requirement: Hide status
      #|The system SHALL hide status.
      #|
      #|### Requirement: Refresh status
      #|The system SHALL refresh status.
      #|
      #|#### Scenario: S1
      #|- **WHEN** a
      #|- **THEN** b
      #|
      #|#### Scenario: S2
      #|- **WHEN** a
      #|- **THEN** b
      #|
      #|#### Scenario: S3
      #|- **WHEN** a
      #|- **THEN** b
      #|
      #|#### Scenario: S4
      #|- **WHEN** a
      #|- **THEN** b
      #|
    let kb = @okf.discover(
      @okf.DocumentSet::of_texts([
        ("openspec/index.md", "---\nokf_version: \"0.3\"\n---\n"),
        (
          "openspec/changes/\{slug}/proposal.md",
          "---\ntype: Proposal\n---\n# Proposal\n\n## Overview\nUses deprecated term.\n",
        ),
        (
          "openspec/changes/\{slug}/design.md",
          "---\ntype: Doc\n---\n# Design\n\n## Overview\nAll good.\n",
        ),
        ("openspec/changes/\{slug}/specs/app/status/spec.md", spec_md),
        (
          "openspec/changes/\{slug}/tasks.md",
          "---\ntype: Doc\n---\n# Tasks\n\n## Overview\n- [ ] Do work\n",
        ),
      ]),
    )
    let plan_with_facts = @packs.RulePlan::merge(
      [],
      @packs.PolicyLayer(sources=[team_pack], weights=[
        (
          @knowledge.RuleName("requirement-scenario-limit"),
          @knowledge.Points(world.scoring.raised_weight),
        ),
      ]),
      [],
      caller_facts=(_, _) => {
        let c = @scoring.ContainerRef(id=change_id) catch { _ => panic() }
        [@scoring.containment_fact(c)]
      },
    )
    let clock = @okf.FixedClock(@okf.Instant::of_millis(0L))
    let validated = plan_with_facts.validate_with_selections(kb, clock)
    let bundle = kb.bundles()[0]
    let cards : Map[String, @scoring.Scorecard] = Map([])
    let member_cards : Array[@scoring.Scorecard] = []
    let views : Array[@view.ResourceView] = []
    for
      item in [
        ("proposal.md", "/changes/\{slug}/proposal.md"),
        ("design.md", "/changes/\{slug}/design.md"),
        ("spec.md", "/changes/\{slug}/specs/app/status/spec.md"),
        ("tasks.md", "/changes/\{slug}/tasks.md"),
      ] {
      let (short_name, bpath) = item
      let doc = bundle.document(@okf.BundlePath(bpath)).unwrap()
      let view = plan_with_facts.view_of(bundle, doc).view()
      views.push(view)
      let text = @text.document_text(doc.text())
      let key = @okf.DocKey::of(bundle, doc)
      let doc_findings = validated
        .report()
        .findings()
        .iter()
        .filter(f => {
          match f.subject {
            InBundle(lbl, p) => lbl == key.bundle && p == key.path
            _ => true
          }
        })
        .collect()
      let card = @scoring.score_resource(
        plan_with_facts,
        view,
        text,
        doc_findings[:],
        validated.selections_for(key)[:],
      )
      cards[short_name] = card
      member_cards.push(card)
    }
    let container = @scoring.ContainerRef(id=change_id, label=slug)
    let found_members = @scoring.members_of(container, views[:])
    @expect.expect(found_members.length()).to_equal(4)
    let change_card = @scoring.score_container(
      rubric,
      container,
      member_cards[:],
      [],
      [],
    )
    world.scoring.doc_cards = cards
    world.scoring.container_card = Some(change_card)
  })
  setup.then2("the spec part {string} has score {string}", (
    label : String,
    expected : String,
  ) => {
    let spec = world.scoring.doc_cards.get("spec.md").unwrap()
    let entry = spec.entries.iter().find_first(e => e.label == label).unwrap()
    match entry.outcome {
      Scored(sc, _) => @expect.expect(sc.to_string()).to_equal(expected)
      Unscored => fail("expected scored part \{label}")
    }
  })
  setup.then3("the document {string} has score {string} and grade {string}", (
    name : String,
    expected_score : String,
    expected_grade : String,
  ) => {
    let card = world.scoring.doc_cards.get(name).unwrap()
    match card.outcome {
      Scored(sc, gr) =>
        @expect.expect_all(s => {
          s.expect(sc.to_string()).to_equal(expected_score)
          s.expect(gr.to_string()).to_equal(expected_grade)
        })
      Unscored => fail("expected scored document \{name}")
    }
  })
  setup.then3("the container {string} has score {string} and grade {string}", (
    _name : String,
    expected_score : String,
    expected_grade : String,
  ) => {
    let card = world.scoring.container_card.unwrap()
    match card.outcome {
      Scored(sc, gr) =>
        @expect.expect_all(s => {
          s.expect(sc.to_string()).to_equal(expected_score)
          s.expect(gr.to_string()).to_equal(expected_grade)
        })
      Unscored => fail("expected scored container")
    }
  })
  setup.then3(
    "the container {string} has lowest member {string} with score {string}",
    (_name : String, expected_label : String, expected_score : String) => {
      let card = world.scoring.container_card.unwrap()
      let lowest = card.lowest.unwrap()
      @expect.expect_all(s => {
        s.expect(lowest.label).to_equal(expected_label)
        s.expect(lowest.score.to_string()).to_equal(expected_score)
      })
    },
  )
  setup.then3(
    "the container {string} has {int} scored members and {int} error findings",
    (_name : String, expected_members : Int32, expected_errors : Int32) => {
      let card = world.scoring.container_card.unwrap()
      @expect.expect_all(s => {
        s.expect(card.scored_count).to_equal(expected_members)
        s.expect(card.error_findings).to_equal(expected_errors)
      })
    },
  )
  setup.then3(
    "the rubric lists {string} with weight {string} and default weight {string}",
    (rule_name : String, exp_w : String, exp_def : String) => {
      let rubric = world.scoring.rubric.unwrap()
      let wr = rubric
        .rules()
        .iter()
        .find_first(r => r.rule.to_string() == rule_name)
        .unwrap()
      @expect.expect_all(s => {
        s.expect(wr.weight.to_string()).to_equal(exp_w)
        s.expect(wr.default_weight.to_string()).to_equal(exp_def)
      })
    },
  )
  setup.given4(
    "a bundle {string} with a vocabulary-only pack defining {string} and root weight {string} on {string}",
    (_bundle : String, _field : String, weight : String, _rule : String) => {
      world.scoring.vocab_weight = weight
    },
  )
  setup.when2("the document {string} of bundle {string} is scored", (
    file : String,
    bundle_name : String,
  ) => {
    let vocab_pack = @packs.PackSource(
      @packs.PackLoad::read(
        @packs.PackOrigin("\{bundle_name}/.rules/vocab.yaml"),
        "pack: team-vocab\nvocabulary:\n  - key: audience\n    description: Target readers\n",
      ),
    )
    let kb = @okf.discover(
      @okf.DocumentSet::of_texts([
        ("\{bundle_name}/index.md", "---\nokf_version: \"0.3\"\n---\n"),
        (
          "\{bundle_name}/\{file}",
          "---\ntype: Guide\naudience: devs\n---\n# Guide\n",
        ),
      ]),
    )
    let plan = @packs.RulePlan::merge(
      [@knowledge.okf_v03_conformance(), @knowledge.advisory()],
      @packs.PolicyLayer(weights=[
        (
          @knowledge.RuleName("frontmatter-unknown-key"),
          @knowledge.Points(world.scoring.vocab_weight),
        ),
      ]),
      [
        @packs.Layer::bundle(@okf.BundleLabel(bundle_name), sources=[vocab_pack]),
      ],
    )
    let clock = @okf.FixedClock(@okf.Instant::of_millis(0L))
    let validated = plan.validate_with_selections(kb, clock)
    let bundle = kb.bundles()[0]
    let doc = bundle.document(@okf.BundlePath("/" + file)).unwrap()
    let key = @okf.DocKey::of(bundle, doc)
    let view = plan.view_of(bundle, doc).view()
    let text = @text.document_text(doc.text())
    let doc_findings = validated
      .report()
      .findings()
      .iter()
      .filter(f => {
        match f.subject {
          InBundle(lbl, p) => lbl == key.bundle && p == key.path
          _ => true
        }
      })
      .collect()
    let card = @scoring.score_resource(
      plan,
      view,
      text,
      doc_findings[:],
      validated.selections_for(key)[:],
    )
    world.scoring.last_doc_card = Some(card)
  })
  setup.then2("the scored document has score {string} and grade {string}", (
    expected_score : String,
    expected_grade : String,
  ) => {
    let card = world.scoring.last_doc_card.unwrap()
    match card.outcome {
      Scored(sc, gr) =>
        @expect.expect_all(s => {
          s.expect(sc.to_string()).to_equal(expected_score)
          s.expect(gr.to_string()).to_equal(expected_grade)
        })
      Unscored => fail("expected scored document")
    }
  })
}
