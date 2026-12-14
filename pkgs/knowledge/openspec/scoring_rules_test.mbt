///|
fn outcome_score_text(o : @scoring.Outcome) -> String? {
  match o {
    Scored(score, _) => Some(score.to_string())
    Unscored => None
  }
}

///|
fn score_openspec_doc(
  files : Array[(String, String)],
  target_path : String,
  include_quality~ : Bool = false,
  extra_root_sources~ : Array[@packs.RuleSource] = [],
) -> (@scoring.Scorecard, @knowledge.Report, @packs.RulePlan) raise {
  let set = @okf.DocumentSet::of_texts(files[:])
  let profile = @openspec.OpenSpecProfile()
  let bundle = @knowledge.load_bundle(set, root=@okf.StoreDir("openspec"), profiles=[
    profile,
  ])
  let knowledge = @okf.Knowledge([bundle])
  let sources : Array[@packs.RuleSource] = [ProfileSource(profile)]
  if include_quality {
    sources.push(ProfileSource(@openspec.OpenSpecQualityProfile(profile~)))
  }
  for src in extra_root_sources {
    sources.push(src)
  }
  let plan = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=sources[:]),
    [],
  )
  let clock = @okf.FixedClock(
    @okf.Instant::parse("2026-04-01T00:00:00Z").unwrap(),
  )
  let validation = plan.validate_with_selections(knowledge, clock)
  let doc = bundle
    .documents()
    .iter()
    .find_first(d => d.path().to_string() == target_path)
    .unwrap()
  let view = plan.view_of(bundle, doc).view()
  let text = @text.document_text(doc.text())
  let key = @okf.DocKey::of(bundle, doc)
  let selections = validation.selections_for(key)
  let doc_findings = validation
    .report()
    .findings()
    .iter()
    .filter(f => {
      match f.subject {
        InBundle(bl, bp) => bl == bundle.label() && bp == doc.path()
        Stray(sp) => sp == doc.store_path()
        ProfileSubject(_) | ConfigSubject | PackSubject(_) => true
      }
    })
    .collect()
  let scorecard = @scoring.score_resource(
    plan,
    view,
    text,
    doc_findings[:],
    selections,
  )
  (scorecard, validation.report(), plan)
}

///|
test "openspec_checks default weights give 12 to no-shall, 8 to no-scenario, and 0 to all others" {
  let set = @openspec.openspec_checks()
  let weights : Map[String, String] = Map([])
  for r in set.rules() {
    weights[r.name().to_string()] = r.weight().to_string()
  }
  @expect.expect_all(check => {
    check
    .expect(weights.get("openspec-requirement-no-shall"))
    .to_equal(Some("12"))
    check
    .expect(weights.get("openspec-requirement-no-scenario"))
    .to_equal(Some("8"))
    check.expect(weights.get("openspec-scenario-heading")).to_equal(Some("0"))
    check.expect(weights.get("openspec-modified-unknown")).to_equal(Some("0"))
    check
    .expect(weights.get("openspec-delta-unknown-capability"))
    .to_equal(Some("0"))
    check.expect(weights.get("openspec-rename-incomplete")).to_equal(Some("0"))
    check.expect(weights.get("openspec-invalid-name")).to_equal(Some("0"))
    check
    .expect(weights.get("openspec-requirement-not-ears"))
    .to_equal(Some("0"))
    check.expect(weights.get("openspec-lexicon-invalid")).to_equal(Some("0"))
  })
}

///|
test "requirement without a scenario loses 8 points on its own part and clean requirement gets 100" {
  let spec =
    #|# Spec Delta
    #|
    #|## ADDED Requirements
    #|
    #|### Requirement: Show status
    #|The system SHALL show the status.
    #|
    #|#### Scenario: Visible status
    #|- **WHEN** a user opens the screen
    #|- **THEN** the status is shown
    #|
    #|### Requirement: Hide status
    #|The system SHALL hide the status when dismissed.
    #|
  let (card, report, _) = score_openspec_doc(
    [
      ("openspec/config.yaml", "schema: spec-driven\n"),
      ("openspec/changes/add-status/specs/app/status/spec.md", spec),
    ],
    "/changes/add-status/specs/app/status/spec.md",
  )
  let entries = card.entries
  let no_scen = report
    .findings()
    .iter()
    .find_first(f => f.rule.to_string() == "openspec-requirement-no-scenario")
  let second_pk = match entries[1].kind {
    PartEntry(pk) => Some(pk)
    _ => None
  }
  @expect.expect_all(check => {
    check.expect(entries.length()).to_equal(2)
    check.expect(outcome_score_text(entries[0].outcome)).to_equal(Some("100"))
    check.expect(outcome_score_text(entries[1].outcome)).to_equal(Some("92"))
    check.expect(entries[1].findings.length()).to_equal(1)
    check
    .expect(entries[1].findings[0].rule.to_string())
    .to_equal("openspec-requirement-no-scenario")
    check.expect(entries[1].findings[0].points.to_string()).to_equal("8")
    check.expect(outcome_score_text(card.outcome)).to_equal(Some("96"))
    check.expect(no_scen.bind(f => f.part)).to_equal(second_pk)
  })
}

///|
test "main specification requirement without faults is a scored part with 100 and not-ears takes 0 points" {
  let spec =
    #|# app/status Specification
    #|
    #|## Purpose
    #|Status display.
    #|
    #|## Requirements
    #|
    #|### Requirement: Show status
    #|The system SHALL show the status whenever needed, quickly and reliably.
    #|
    #|#### Scenario: Visible status
    #|- **WHEN** a user opens the screen
    #|- **THEN** the status is shown
    #|
  let (card, _, _) = score_openspec_doc(
    [
      ("openspec/config.yaml", "schema: spec-driven\n"),
      ("openspec/specs/app/status/spec.md", spec),
    ],
    "/specs/app/status/spec.md",
  )
  @expect.expect_all(check => {
    check.expect(card.entries.length()).to_equal(1)
    check
    .expect(outcome_score_text(card.entries[0].outcome))
    .to_equal(Some("100"))
    check.expect(outcome_score_text(card.outcome)).to_equal(Some("100"))
  })
}

///|
test "openspec-requirement-no-shall finding is on the heading line and part of its requirement" {
  let spec =
    #|# Spec Delta
    #|
    #|## ADDED Requirements
    #|
    #|### Requirement: Hide status
    #|The system hides the status when dismissed.
    #|
    #|#### Scenario: Dismissed
    #|- **WHEN** dismissed
    #|- **THEN** hidden
    #|
  let (card, report, _) = score_openspec_doc(
    [
      ("openspec/config.yaml", "schema: spec-driven\n"),
      ("openspec/changes/add-status/specs/app/status/spec.md", spec),
    ],
    "/changes/add-status/specs/app/status/spec.md",
  )
  let finding = report
    .findings()
    .iter()
    .find_first(f => f.rule.to_string() == "openspec-requirement-no-shall")
    .unwrap()
  let entry = card.entries[0]
  let entry_pk = match entry.kind {
    PartEntry(pk) => Some(pk)
    _ => None
  }
  @expect.expect_all(check => {
    check.expect(finding.line).to_equal(Some(5))
    check.expect(entry.line).to_equal(Some(5))
    check.expect(outcome_score_text(entry.outcome)).to_equal(Some("88"))
    check.expect(outcome_score_text(card.outcome)).to_equal(Some("88"))
    check.expect(finding.part).to_equal(entry_pk)
  })
}

///|
test "removed requirement is not a scored part" {
  let spec =
    #|# Spec Delta
    #|
    #|## ADDED Requirements
    #|
    #|### Requirement: Hide status
    #|The system SHALL hide the status.
    #|
    #|## REMOVED Requirements
    #|
    #|### Requirement: Old status
    #|Old status without modal or scenario.
    #|
  let (card, _, _) = score_openspec_doc(
    [
      ("openspec/config.yaml", "schema: spec-driven\n"),
      ("openspec/changes/add-status/specs/app/status/spec.md", spec),
    ],
    "/changes/add-status/specs/app/status/spec.md",
  )
  @expect.expect_all(check => {
    check.expect(card.entries.length()).to_equal(1)
    check
    .expect(outcome_score_text(card.entries[0].outcome))
    .to_equal(Some("92"))
    check.expect(outcome_score_text(card.outcome)).to_equal(Some("92"))
  })
}

///|
test "section that a pack names Requirement is not a scored part of the two OpenSpec rules" {
  let pack_yaml =
    #|pack: fake-req
    #|classify:
    #|  - name: notes-as-req
    #|    match:
    #|      kind: section
    #|      title: "Notes"
    #|    assert:
    #|      type: Requirement
    #|      name: "Notes"
    #|
  let pack = @packs.PackLoad::read(
    @packs.PackOrigin("fake-req.yaml"),
    pack_yaml,
  )
  let spec =
    #|# Spec Delta
    #|
    #|## Notes
    #|Informational note without modal or scenario.
    #|
    #|## ADDED Requirements
    #|
    #|### Requirement: Show status
    #|The system SHALL show the status.
    #|
    #|#### Scenario: Shown
    #|- **WHEN** opened
    #|- **THEN** shown
    #|
  let (card, _, _) = score_openspec_doc(
    [
      ("openspec/config.yaml", "schema: spec-driven\n"),
      ("openspec/changes/add-status/specs/app/status/spec.md", spec),
    ],
    "/changes/add-status/specs/app/status/spec.md",
    extra_root_sources=[PackSource(pack)],
  )
  @expect.expect_all(check => {
    check.expect(card.entries.length()).to_equal(1)
    check.expect(outcome_score_text(card.outcome)).to_equal(Some("100"))
  })
}

///|
test "requirement heading inside a list item gives no finding and no scored part" {
  let spec =
    #|# app/status Specification
    #|
    #|## Purpose
    #|Examples.
    #|
    #|## Requirements
    #|
    #|- ### Requirement: Example
    #|  Not a real requirement heading.
    #|
  let (card, report, _) = score_openspec_doc(
    [
      ("openspec/config.yaml", "schema: spec-driven\n"),
      ("openspec/specs/app/status/spec.md", spec),
    ],
    "/specs/app/status/spec.md",
  )
  let req_findings = report
    .findings()
    .iter()
    .filter(f => {
      f.rule.to_string() == "openspec-requirement-no-shall" ||
      f.rule.to_string() == "openspec-requirement-no-scenario"
    })
    .collect()
  @expect.expect_all(check => {
    check.expect(req_findings.length()).to_equal(0)
    check.expect(card.entries.length()).to_equal(0)
    check.expect(card.outcome).to_equal(@scoring.Outcome::Unscored)
  })
}

///|
test "every finding of the two requirement rules on openspec fixtures is in a declared scored part" {
  let set = @okf.DocumentSet::of_texts([
    ("openspec/config.yaml", "schema: spec-driven\n"),
    ("openspec/specs/okf/documents/spec.md", spec_text),
    ("openspec/changes/fix-ids/specs/okf/documents/spec.md", delta_text),
    (
      "openspec/changes/bad-reqs/specs/okf/documents/spec.md", "# Spec Delta\n\n## ADDED Requirements\n\n### Requirement: Bad one\nNo modal and no scenario.\n\n### Requirement: Bad two\nIt SHALL exist.\n",
    ),
  ])
  let profile = @openspec.OpenSpecProfile()
  let bundle = @knowledge.load_bundle(set, root=@okf.StoreDir("openspec"), profiles=[
    profile,
  ])
  let knowledge = @okf.Knowledge([bundle])
  let plan = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[ProfileSource(profile)]),
    [],
  )
  let clock = @okf.FixedClock(
    @okf.Instant::parse("2026-04-01T00:00:00Z").unwrap(),
  )
  let validation = plan.validate_with_selections(knowledge, clock)
  let checked_findings = validation
    .report()
    .findings()
    .iter()
    .filter(f => {
      f.rule.to_string() == "openspec-requirement-no-shall" ||
      f.rule.to_string() == "openspec-requirement-no-scenario"
    })
    .collect()
  assert_true(checked_findings.length() >= 3)
  for f in checked_findings {
    guard f.subject is InBundle(bl, bp) else { fail("expected InBundle") }
    let key = @okf.DocKey::{ bundle: bl, path: bp, }
    let sel = validation
      .selections_for(key)
      .iter()
      .find_first(s => s.rule == f.rule)
      .unwrap()
    guard f.part is Some(pk) else { fail("expected finding part key") }
    match sel.selection {
      Parts(pks) => assert_true(pks.to_array().contains(pk))
      _ => fail("expected Parts selection for requirement finding")
    }
  }
}

///|
test "openspec-quality weights, severities, and isolation from openspec_checks" {
  let quality = @openspec.openspec_quality()
  let checks = @openspec.openspec_checks()
  let check_names = checks.rules().map(r => r.name().to_string())
  let info : Map[String, (@knowledge.Severity, String)] = Map([])
  for r in quality.rules() {
    info[r.name().to_string()] = (r.severity(), r.weight().to_string())
    assert_false(check_names.contains(r.name().to_string()))
  }
  @expect.expect_all(check => {
    check
    .expect(info.get("openspec-document-too-short"))
    .to_equal(Some((@knowledge.Severity::Warning, "15")))
    check
    .expect(info.get("openspec-document-no-summary"))
    .to_equal(Some((@knowledge.Severity::Warning, "8")))
    check
    .expect(info.get("openspec-spec-no-requirements"))
    .to_equal(Some((@knowledge.Severity::Error, "25")))
    check
    .expect(info.get("openspec-tasks-no-items"))
    .to_equal(Some((@knowledge.Severity::Warning, "20")))
  })
}

///|
test "openspec-quality scenarios: short doc, missing summary, empty delta, renames, empty tasks, archived change" {
  let main_b = "# b Specification\n\n## Purpose\nB capability.\n\n## Requirements\n\n### Requirement: Old\nThe system SHALL do old.\n\n#### Scenario: Old\n- **WHEN** called\n- **THEN** old\n"
  let main_d = "# d Specification\n\n## Purpose\nD capability.\n\n## Requirements\n\n### Requirement: Orphan\nThe system SHALL do orphan.\n\n#### Scenario: Orphan\n- **WHEN** called\n- **THEN** orphan\n"
  let files = [
    ("openspec/config.yaml", "schema: spec-driven\n"),
    ("openspec/specs/b/spec.md", main_b),
    ("openspec/specs/d/spec.md", main_d),
    ("openspec/changes/c/proposal.md", "# Short\nOnly two lines.\n"),
    (
      "openspec/changes/c/design.md", "# Design\n\n## Decisions\n\n- Bullet one\n- Bullet two\n",
    ),
    (
      "openspec/changes/c/tasks.md", "# Tasks\n\nPlan description.\n\n## 1. Empty\n",
    ),
    (
      "openspec/changes/c/specs/a/spec.md", "# Spec Delta\n\nDelta prose.\n\n## ADDED Requirements\n",
    ),
    (
      "openspec/changes/c/specs/b/spec.md", "# Spec Delta\n\nDelta prose.\n\n## RENAMED Requirements\n\n- FROM: `### Requirement: Old`\n- TO: `### Requirement: New`\n",
    ),
    (
      "openspec/changes/c/specs/d/spec.md", "# Spec Delta\n\nDelta prose.\n\n## RENAMED Requirements\n\n- FROM: `### Requirement: Orphan`\n",
    ),
    ("openspec/changes/archive/2026-01-01-old/proposal.md", "# Old\n"),
    ("openspec/changes/archive/2026-01-01-old/tasks.md", "# Tasks\n"),
  ]
  // Without openspec-quality: zero findings from openspec-quality rules.
  let (_, report_no_quality, _) = score_openspec_doc(
    files,
    "/changes/c/proposal.md",
    include_quality=false,
  )
  let q_names = [
    "openspec-document-too-short", "openspec-document-no-summary", "openspec-spec-no-requirements",
    "openspec-tasks-no-items",
  ]
  assert_false(
    report_no_quality
    .findings()
    .iter()
    .any(f => q_names.contains(f.rule.to_string())),
  )

  // With openspec-quality:
  let (proposal_card, report, _) = score_openspec_doc(
    files,
    "/changes/c/proposal.md",
    include_quality=true,
  )
  let rules_for = (path : String) => {
    report
    .findings()
    .iter()
    .filter(f => f.subject.path_text() == Some(path))
    .map(f => f.rule.to_string())
    .collect()
  }
  let (archived_card, _, _) = score_openspec_doc(
    files,
    "/changes/archive/2026-01-01-old/proposal.md",
    include_quality=true,
  )
  let (empty_delta_card, _, _) = score_openspec_doc(
    files,
    "/changes/c/specs/a/spec.md",
    include_quality=true,
  )
  @expect.expect_all(check => {
    // Short proposal loses 15 -> 85.
    check
    .expect(rules_for("/changes/c/proposal.md"))
    .to_equal(["openspec-document-too-short"])
    check.expect(outcome_score_text(proposal_card.outcome)).to_equal(Some("85"))
    // Design with only headings and bullets -> missing summary.
    check
    .expect(rules_for("/changes/c/design.md"))
    .to_equal(["openspec-document-no-summary"])
    // Tasks without checklist items -> tasks-no-items.
    check
    .expect(rules_for("/changes/c/tasks.md"))
    .to_equal(["openspec-tasks-no-items"])
    // Empty spec delta -> spec-no-requirements (25, error -> score 75).
    check
    .expect(rules_for("/changes/c/specs/a/spec.md"))
    .to_equal(["openspec-spec-no-requirements"])
    check
    .expect(outcome_score_text(empty_delta_card.outcome))
    .to_equal(Some("75"))
    check.expect(empty_delta_card.error_findings).to_equal(1)
    // Complete rename -> no openspec-spec-no-requirements.
    check.expect(rules_for("/changes/c/specs/b/spec.md")).to_equal([])
    // Incomplete rename -> no openspec-spec-no-requirements; openspec-rename-incomplete fires.
    check
    .expect(rules_for("/changes/c/specs/d/spec.md"))
    .to_equal(["openspec-rename-incomplete"])
    // Archived change -> not selected by openspec-quality, zero quality findings.
    check
    .expect(rules_for("/changes/archive/2026-01-01-old/proposal.md"))
    .to_equal([])
    check
    .expect(rules_for("/changes/archive/2026-01-01-old/tasks.md"))
    .to_equal([])
    check.expect(archived_card.outcome).to_equal(@scoring.Outcome::Unscored)
  })
}
