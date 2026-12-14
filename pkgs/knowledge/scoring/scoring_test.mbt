///|
fn rn(s : String) -> @knowledge.RuleName {
  @knowledge.RuleName(s) catch {
    _ => panic()
  }
}

///|
fn pts(s : String) -> @knowledge.Points {
  @knowledge.Points(s) catch {
    _ => panic()
  }
}

///|
fn score_of(s : String) -> @scoring.Score {
  @scoring.Score::from_points(pts(s))
}

///|
fn wp(s : String) -> @resource.WorkspacePath {
  @resource.WorkspacePath(s) catch {
    _ => panic()
  }
}

///|
fn subj(path : String) -> @view.Subject {
  @view.Subject::Unbound(at=@resource.Location::InWorkspace(wp(path)))
}

///|
fn fk(s : String) -> @view.FactKey {
  @view.FactKey(s) catch {
    _ => panic()
  }
}

///|
fn pk(s : String) -> @view.PartKey {
  @view.PartKey(s) catch {
    _ => panic()
  }
}

///|
fn bl(s : String) -> @okf.BundleLabel {
  @okf.BundleLabel(s) catch {
    _ => panic()
  }
}

///|
fn bp(s : String) -> @okf.BundlePath {
  @okf.BundlePath(s) catch {
    _ => panic()
  }
}

///|
fn po(s : String) -> @packs.PackOrigin {
  @packs.PackOrigin(s) catch {
    _ => panic()
  }
}

///|
test "grade bands compare exact score" {
  @expect.expect_all(s => {
    s.expect(@scoring.Grade::of_score(score_of("100"))).to_equal(@scoring.A)
    s.expect(@scoring.Grade::of_score(score_of("90"))).to_equal(@scoring.A)
    s.expect(@scoring.Grade::of_score(score_of("89.99"))).to_equal(@scoring.B)
    s.expect(@scoring.Grade::of_score(score_of("80"))).to_equal(@scoring.B)
    s.expect(@scoring.Grade::of_score(score_of("79.99"))).to_equal(@scoring.C)
    s.expect(@scoring.Grade::of_score(score_of("70"))).to_equal(@scoring.C)
    s.expect(@scoring.Grade::of_score(score_of("69.99"))).to_equal(@scoring.D)
    s.expect(@scoring.Grade::of_score(score_of("60"))).to_equal(@scoring.D)
    s.expect(@scoring.Grade::of_score(score_of("59.99"))).to_equal(@scoring.F)
    s.expect(@scoring.Grade::of_score(score_of("0"))).to_equal(@scoring.F)
  })
}

///|
test "worked example scores parts, resource, container, tie rounding, and resource subtraction" {
  let r_no_scen = @knowledge.Rule(
    rn("openspec-requirement-no-scenario"),
    Error,
    _ => [],
  ).with_weight(pts("8"))
  let r_dict = @knowledge.Rule(rn("dictionary-deprecated-synonym"), Warning, _ => {
    []
  }).with_weight(pts("15"))
  let r_short = @knowledge.Rule(rn("openspec-document-too-short"), Warning, _ => {
    []
  }).with_weight(pts("15"))
  let team_pack = @packs.PackSource(
    @packs.PackLoad::read(
      po(".rules/team-requirements.yaml"),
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
    ),
  )
  let plan_with_code = @packs.RulePlan::merge(
    [@knowledge.RuleSet("code", [r_no_scen, r_dict, r_short])],
    @packs.PolicyLayer(
      sources=[
        @packs.PackSource(
          @packs.PackLoad::read(
            po("rules/dummy.yaml"),
            "pack: dummy\nrules:\n  - name: res-minor\n    severity: info\n    weight: 0.125\n    section: A\n",
          ),
        ),
        team_pack,
      ],
      weights=[(rn("requirement-scenario-limit"), pts("0.5"))],
    ),
    [],
  )
  let rubric = @scoring.Rubric::of_plan(plan_with_code)

  let spec_raw =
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
    #|
    #|
    #|### Requirement: Hide status
    #|The system SHALL hide status.
    #|
    #|### Requirement: Refresh status
    #|The system SHALL refresh status.
    #|
  let spec_text = @text.document_text(spec_raw)
  let reg = @markdown.default_registry()
  let spec_outline = reg.outline_for_path("spec.md", spec_text)
  let req_parts = spec_outline
    .all_parts()
    .iter()
    .filter(p => {
      match p.title() {
        Some(t) => t.has_prefix("Requirement: ")
        None => false
      }
    })
    .collect()
  @expect.expect(req_parts.length()).to_equal(3)
  let req_facts : Array[(@view.Fact, @view.FactOrigin)] = []
  for p in req_parts {
    let name_str = p.title().unwrap()["Requirement: ".length():].to_owned()
    req_facts.push(
      (
        @view.Fact(
          target=@view.Target::Part(p.key()),
          key=@view.FactKey::type_key(),
          value="Requirement",
        ),
        @view.FactOrigin::BuiltIn,
      ),
    )
    req_facts.push(
      (
        @view.Fact(
          target=@view.Target::Part(p.key()),
          key=fk("name"),
          value=name_str,
        ),
        @view.FactOrigin::BuiltIn,
      ),
    )
  }
  let change_id = "urn:mc:intent:add-status-5f0c9a1b"
  let change_container = @scoring.ContainerRef(id=change_id, label="add-status")
  req_facts.push(@scoring.containment_fact(change_container))
  let spec_view = @view.build_view(
    subject=subj("openspec/changes/add-status/specs/app/status/spec.md"),
    text=spec_text,
    outline=spec_outline,
    caller_facts=req_facts[:],
  )
  let p_show = req_parts[0].key()
  let p_hide = req_parts[1].key()
  let p_refresh = req_parts[2].key()
  let pks = @knowledge.PartKeys(p_show, rest=[p_hide, p_refresh])
  let spec_selections : Array[@knowledge.RuleSelection] = [
    @knowledge.RuleSelection(
      rule=rn("openspec-requirement-no-scenario"),
      selection=Parts(pks),
    ),
    @knowledge.RuleSelection(
      rule=rn("requirement-scenario-limit"),
      selection=Parts(pks),
    ),
  ]
  let spec_subj = @knowledge.FindingSubject::InBundle(
    bl("openspec"),
    bp("/changes/add-status/specs/app/status/spec.md"),
  )
  let spec_findings : Array[@knowledge.Finding] = [
    @knowledge.Finding(
      severity=Error,
      rule=rn("openspec-requirement-no-scenario"),
      subject=spec_subj,
      line=14,
      part=p_hide,
      message="the requirement `Hide status` has no scenario",
    ),
    @knowledge.Finding(
      severity=Info,
      rule=rn("requirement-scenario-limit"),
      subject=spec_subj,
      line=17,
      part=p_refresh,
      message="too many scenarios",
    ),
  ]
  let spec_card = @scoring.score_resource(
    plan_with_code,
    spec_view,
    spec_text,
    spec_findings[:],
    spec_selections[:],
  )
  @expect.expect_all(s => {
    s
    .expect(spec_card.outcome)
    .to_equal(@scoring.Outcome::Scored(score_of("97.17"), @scoring.A))
    s.expect(spec_card.scored_count).to_equal(3)
    s.expect(spec_card.error_findings).to_equal(1)
    s.expect(spec_card.fingerprint).to_equal(Some(spec_view.fingerprint()))
    s
    .expect(spec_card.entries[0].outcome)
    .to_equal(@scoring.Outcome::Scored(score_of("100"), @scoring.A))
    s
    .expect(spec_card.entries[1].outcome)
    .to_equal(@scoring.Outcome::Scored(score_of("92"), @scoring.A))
    s.expect(spec_card.entries[1].line).to_equal(Some(14))
    s.expect(spec_card.entries[1].label).to_equal("Requirement: Hide status")
    s
    .expect(spec_card.entries[2].outcome)
    .to_equal(@scoring.Outcome::Scored(score_of("99.5"), @scoring.A))
    s
    .expect(spec_card.lowest.map(l => (l.label, l.score)))
    .to_equal(Some(("Requirement: Hide status", score_of("92"))))
  })

  // Finding of 0.125 on resource itself subtracts exact from 97.17 -> 97.045.
  let spec_with_res_finding = @scoring.score_resource(
    plan_with_code,
    spec_view,
    spec_text,
    spec_findings +
    [
      @knowledge.Finding(
        severity=Info,
        rule=rn("res-minor"),
        subject=spec_subj,
        message="minor resource issue",
      ),
    ],
    spec_selections[:],
  )
  @expect.expect(spec_with_res_finding.outcome).to_equal(
    @scoring.Outcome::Scored(score_of("97.045"), @scoring.A),
  )

  // Build proposal.md (85), design.md (100), tasks.md (100) and score container add-status (95.54).
  let make_doc_view = (path : String) => {
    let t = @text.document_text("# Doc\n\nBody.\n")
    let o = reg.outline_for_path(path, t)
    (
      @view.build_view(subject=subj(path), text=t, outline=o, caller_facts=[
        @scoring.containment_fact(change_container),
      ]),
      t,
    )
  }
  let (prop_view, prop_text) = make_doc_view(
    "openspec/changes/add-status/proposal.md",
  )
  let (des_view, des_text) = make_doc_view(
    "openspec/changes/add-status/design.md",
  )
  let (tasks_view, tasks_text) = make_doc_view(
    "openspec/changes/add-status/tasks.md",
  )
  let prop_card = @scoring.score_resource(
    plan_with_code,
    prop_view,
    prop_text,
    [
      @knowledge.Finding(
        severity=Warning,
        rule=rn("dictionary-deprecated-synonym"),
        subject=InBundle(bl("openspec"), bp("/changes/add-status/proposal.md")),
        message="use status instead of state",
      ),
    ],
    [
      @knowledge.RuleSelection(
        rule=rn("dictionary-deprecated-synonym"),
        selection=Resource,
      ),
    ],
  )
  let des_card = @scoring.score_resource(
    plan_with_code,
    des_view,
    des_text,
    [],
    [
      @knowledge.RuleSelection(
        rule=rn("openspec-document-too-short"),
        selection=Resource,
      ),
    ],
  )
  let tasks_card = @scoring.score_resource(
    plan_with_code,
    tasks_view,
    tasks_text,
    [],
    [
      @knowledge.RuleSelection(
        rule=rn("openspec-document-too-short"),
        selection=Resource,
      ),
    ],
  )
  let container = @scoring.ContainerRef(id=change_id, label="add-status")
  let found_members = @scoring.members_of(container, [
    prop_view, des_view, spec_view, tasks_view,
  ])
  @expect.expect(found_members.length()).to_equal(4)
  let change_card = @scoring.score_container(
    rubric,
    container,
    [prop_card, des_card, spec_card, tasks_card],
    [],
    [],
  )
  @expect.expect_all(s => {
    s
    .expect(prop_card.outcome)
    .to_equal(@scoring.Outcome::Scored(score_of("85"), @scoring.B))
    s
    .expect(change_card.outcome)
    .to_equal(@scoring.Outcome::Scored(score_of("95.54"), @scoring.A))
    s.expect(change_card.scored_count).to_equal(4)
    s.expect(change_card.error_findings).to_equal(1)
    s.expect(change_card.fingerprint).to_equal(None)
    s
    .expect(change_card.lowest.map(l => (l.label, l.score)))
    .to_equal(Some(("openspec/changes/add-status/proposal.md", score_of("85"))))
  })

  // Mean of 100 and 94.25 rounds tie away from zero -> 97.13.
  let r_575 = @knowledge.Rule(rn("r-575"), Warning, _ => []).with_weight(
    pts("5.75"),
  )
  let tie_plan = @packs.RulePlan::merge(
    [@knowledge.RuleSet("t", [r_575])],
    @packs.PolicyLayer(),
    [],
  )
  let tie_card = @scoring.score_resource(
    tie_plan,
    spec_view,
    spec_text,
    [
      @knowledge.Finding(
        severity=Warning,
        rule=rn("r-575"),
        subject=InBundle(bl("openspec"), bp("/spec.md")),
        part=p_hide,
        message="m",
      ),
    ],
    [
      @knowledge.RuleSelection(
        rule=rn("r-575"),
        selection=Parts(@knowledge.PartKeys(p_show, rest=[p_hide])),
      ),
    ],
  )
  @expect.expect(tie_card.outcome).to_equal(
    @scoring.Outcome::Scored(score_of("97.13"), @scoring.A),
  )
}

///|
test "part key attribution for same-line list/list-item, named scheme parts, Rego unselected doc, line 99, and stale view" {
  let r80 = @knowledge.Rule(rn("r-80"), Warning, _ => []).with_weight(pts("80"))
  let r8 = @knowledge.Rule(rn("r-8"), Warning, _ => []).with_weight(pts("8"))
  let plan = @packs.RulePlan::merge(
    [@knowledge.RuleSet("p", [r80, r8])],
    @packs.PolicyLayer(),
    [],
  )
  let raw = "- first item\n- second item\n"
  let text = @text.document_text(raw)
  let reg = @markdown.default_registry()
  let outline = reg.outline_for_path("list.md", text)
  let list_part = outline
    .all_parts()
    .iter()
    .find_first(p => p.kind() is List)
    .unwrap()
  let item_part = outline
    .all_parts()
    .iter()
    .find_first(p => p.kind() is ListItem)
    .unwrap()
  let view = @view.build_view(subject=subj("list.md"), text~, outline~)
  let list_subj = @knowledge.FindingSubject::InBundle(
    bl("docs"),
    bp("/list.md"),
  )
  let card = @scoring.score_resource(
    plan,
    view,
    text,
    [
      @knowledge.Finding(
        severity=Warning,
        rule=rn("r-80"),
        subject=list_subj,
        line=1,
        part=list_part.key(),
        message="list issue",
      ),
      @knowledge.Finding(
        severity=Warning,
        rule=rn("r-80"),
        subject=list_subj,
        line=1,
        part=item_part.key(),
        message="item issue",
      ),
    ],
    [
      @knowledge.RuleSelection(
        rule=rn("r-80"),
        selection=Parts(
          @knowledge.PartKeys(list_part.key(), rest=[item_part.key()]),
        ),
      ),
    ],
  )
  @expect.expect_all(s => {
    s.expect(card.entries.length()).to_equal(2)
    s
    .expect(card.entries[0].outcome)
    .to_equal(@scoring.Outcome::Scored(score_of("20"), @scoring.F))
    s
    .expect(card.entries[1].outcome)
    .to_equal(@scoring.Outcome::Scored(score_of("20"), @scoring.F))
    s
    .expect(card.outcome)
    .to_equal(@scoring.Outcome::Scored(score_of("20"), @scoring.F))
  })

  // Named-scheme part has no line; finding with part key lands on it, finding with line does not.
  let scheme = @view.SelectorScheme("docx-para")
  let scheme_outline = @view.Outline(text_length=text.length(), parts=[
    @view.Part(
      key=pk("0"),
      kind=Paragraph,
      selector=@view.Selector::Scheme(scheme, "p1"),
    ),
  ])
  let scheme_view = @view.build_view(
    subject=subj("doc.docx"),
    text~,
    outline=scheme_outline,
  )
  let doc_subj = @knowledge.FindingSubject::InBundle(
    bl("docs"),
    bp("/doc.docx"),
  )
  let scheme_card = @scoring.score_resource(
    plan,
    scheme_view,
    text,
    [
      @knowledge.Finding(
        severity=Warning,
        rule=rn("r-8"),
        subject=doc_subj,
        part=pk("0"),
        message="scheme finding",
      ),
      @knowledge.Finding(
        severity=Warning,
        rule=rn("r-8"),
        subject=doc_subj,
        line=1,
        message="line finding goes to resource",
      ),
    ],
    [
      @knowledge.RuleSelection(
        rule=rn("r-8"),
        selection=Parts(@knowledge.PartKeys(pk("0"))),
      ),
    ],
  )
  @expect.expect_all(s => {
    s.expect(scheme_card.entries[0].line).to_equal(None)
    s
    .expect(scheme_card.entries[0].outcome)
    .to_equal(@scoring.Outcome::Scored(score_of("92"), @scoring.A))
    s.expect(scheme_card.findings.length()).to_equal(1)
    s
    .expect(scheme_card.outcome)
    .to_equal(@scoring.Outcome::Scored(score_of("84"), @scoring.B))
  })

  // Rego finding on unselected Guide (line 99 of 3-line text) -> 92 for Guide.
  let guide_text = @text.document_text("line1\nline2\nline3\n")
  let guide_outline = reg.outline_for_path("guide.md", guide_text)
  let guide_view = @view.build_view(
    subject=subj("guide.md"),
    text=guide_text,
    outline=guide_outline,
  )
  let guide_card = @scoring.score_resource(
    plan,
    guide_view,
    guide_text,
    [
      @knowledge.Finding(
        severity=Warning,
        rule=rn("r-8"),
        subject=InBundle(bl("docs"), bp("/guide.md")),
        line=99,
        message="past end of text",
      ),
    ],
    [@knowledge.RuleSelection(rule=rn("r-8"), selection=NotSelected)],
  )
  @expect.expect_all(s => {
    s
    .expect(guide_card.outcome)
    .to_equal(@scoring.Outcome::Scored(score_of("92"), @scoring.A))
    s.expect(guide_card.findings.length()).to_equal(1)
  })

  // Stale text raises ScoringError::StaleView.
  let stale : Result[@scoring.Scorecard, @scoring.ScoringError] = Ok(
    @scoring.score_resource(
      plan,
      guide_view,
      @text.document_text("different text\n"),
      [],
      [],
    ),
  ) catch {
    e => Err(e)
  }
  @expect.expect(stale is Err(@scoring.ScoringError::StaleView(..))).to_equal(
    true,
  )
}

///|
test "containment facts ignore frontmatter member-of and verify RDF predicate" {
  let change_id = "urn:mc:intent:add-status-5f0c9a1b"
  let change_container = @scoring.ContainerRef(id=change_id)
  let (fact, origin) = @scoring.containment_fact(change_container)
  @expect.expect_all(s => {
    s.expect(origin).to_equal(@view.FactOrigin::BuiltIn)
    s
    .expect(fact.key().predicate_iri().as_str())
    .to_equal("urn:mc:fact:member-of")
    s.expect(fact.value()).to_equal(change_id)
  })
  let text = @text.document_text("---\nmember-of: \{change_id}\n---\n# Hi\n")
  let outline = @view.Outline::empty_for(text)
  let forged_view = @view.build_view(
    subject=subj("docs/forged.md"),
    text~,
    outline~,
    metadata_facts=[(fact, @view.FactOrigin::OfResource)],
  )
  let empty_view = @view.build_view(
    subject=subj("docs/plain.md"),
    text~,
    outline~,
  )
  let real_view = @view.build_view(
    subject=subj("openspec/changes/add-status/proposal.md"),
    text~,
    outline~,
    caller_facts=[(fact, origin)],
  )
  let container = @scoring.ContainerRef(id=change_id)
  let members = @scoring.members_of(container, [
    forged_view, empty_view, real_view,
  ])
  @expect.expect(members.length()).to_equal(1)
  @expect.expect(members[0].subject()).to_equal(real_view.subject())
}

///|
test "part with 1000000 findings of 100 points scores 0 without arithmetic error" {
  let r100 = @knowledge.Rule(rn("r-100"), Warning, _ => []).with_weight(
    pts("100"),
  )
  let plan = @packs.RulePlan::merge(
    [@knowledge.RuleSet("p", [r100])],
    @packs.PolicyLayer(),
    [],
  )
  let text = @text.document_text("# Title\n")
  let outline = @markdown.default_registry().outline_for_path("a.md", text)
  let p0 = outline.all_parts()[0].key()
  let view = @view.build_view(subject=subj("a.md"), text~, outline~)
  let one = @knowledge.Finding(
    severity=Warning,
    rule=rn("r-100"),
    subject=InBundle(bl("docs"), bp("/a.md")),
    line=1,
    part=p0,
    message="f",
  )
  let many : Array[@knowledge.Finding] = Array::make(1000000, one)
  let card = @scoring.score_resource(plan, view, text, many[:], [
    @knowledge.RuleSelection(
      rule=rn("r-100"),
      selection=Parts(@knowledge.PartKeys(p0)),
    ),
  ])
  @expect.expect(card.outcome).to_equal(
    @scoring.Outcome::Scored(score_of("0"), @scoring.F),
  )
}

///|
test "rule problems, merge rules, failed root sources, empty containers, and rubric digest" {
  let r5 = @knowledge.Rule(rn("runbook-has-owner"), Warning, _ => []).with_weight(
    pts("5"),
  )
  let r0 = @knowledge.Rule(rn("zero-rule"), Error, _ => [])
  let bad_rego = @packs.RegoSource(
    @packs.RegoPolicyLoad::read(
      po("rules/runbooks.rego"),
      "package p\ndeny if {\n",
    ),
  )
  let bad_bundle = @packs.PackSource(
    @packs.PackLoad::read(
      po("team-x/.rules/bad.yaml"),
      "pack: b\nrules:\n  - name: Bad_Name\n    section: A\n",
    ),
  )
  let plan = @packs.RulePlan::merge(
    [@knowledge.RuleSet("r", [r5, r0])],
    @packs.PolicyLayer(sources=[bad_rego], weights=[
      (@packs.rule_override_refused(), pts("1")),
      (@packs.rule_rego_classifier_failed(), pts("8")),
    ]),
    [@packs.Layer::bundle(bl("team-x"), sources=[bad_bundle])],
  )
  let rubric = @scoring.Rubric::of_plan(plan)
  let text = @text.document_text("# Guide\n")
  let outline = @view.Outline::empty_for(text)
  let view = @view.build_view(subject=subj("team-x/guide.md"), text~, outline~)

  let findings : Array[@knowledge.Finding] = [
    @knowledge.Finding(
      severity=Error,
      rule=rn("runbook-has-owner"),
      subject=PackSubject("rules/owner.rego"),
      message="z-second",
    ),
    @knowledge.Finding(
      severity=Warning,
      rule=rn("runbook-has-owner"),
      subject=PackSubject("rules/owner.rego"),
      message="a-first",
    ),
    @knowledge.Finding(
      severity=Error,
      rule=rn("zero-rule"),
      subject=PackSubject("rules/zero.rego"),
      message="zero failed",
    ),
    @knowledge.Finding(
      severity=Warning,
      rule=@packs.rule_override_refused(),
      subject=ConfigSubject,
      message="refused",
    ),
    @knowledge.Finding(
      severity=Error,
      rule=@packs.rule_rego_classifier_failed(),
      subject=InBundle(bl("team-x"), bp("/guide.md")),
      message="classifier failed",
    ),
  ]
  let card = @scoring.score_resource(plan, view, text, findings[:], [
    @knowledge.RuleSelection(rule=rn("runbook-has-owner"), selection=Resource),
  ])
  @expect.expect_all(s => {
    s
    .expect(card.outcome)
    .to_equal(@scoring.Outcome::Scored(score_of("100"), @scoring.A))
    s.expect(card.is_complete()).to_equal(false)
    s.expect(card.rule_problems.length()).to_equal(2)
    s.expect(card.rule_problems[0].rule).to_equal(None)
    s.expect(card.rule_problems[0].subject).to_equal("rules/runbooks.rego")
    s.expect(card.rule_problems[1].rule).to_equal(Some(rn("runbook-has-owner")))
    s.expect(card.rule_problems[1].message).to_equal("a-first")
    s.expect(card.rule_problems[1].finding_count).to_equal(2)
    s.expect(card.error_findings).to_equal(3)
    s.expect(rubric.rules().length()).to_equal(1)
    s.expect(rubric.rules()[0].rule).to_equal(rn("runbook-has-owner"))
  })

  // Empty container with plan_problems stays Unscored, keeps 1 rule problem and 1 error finding.
  let cfg_plan = @packs.RulePlan::merge([], @packs.PolicyLayer(), []).with_configuration_problem(
    "mission-control.toml", "syntax error",
  )
  let cfg_problems = cfg_plan
    .plan_problems()
    .iter()
    .map(@scoring.RuleProblem::of_plan_problem)
    .collect()
  let empty_ws = @scoring.score_container(
    @scoring.Rubric::of_plan(cfg_plan),
    @scoring.ContainerRef(id="workspace", label="Workspace"),
    [],
    [],
    cfg_problems[:],
  )
  @expect.expect_all(s => {
    s.expect(empty_ws.outcome).to_equal(@scoring.Outcome::Unscored)
    s.expect(empty_ws.rule_problems.length()).to_equal(1)
    s.expect(empty_ws.error_findings).to_equal(1)
  })

  // Rubric digest: different selector keeps same digest; different weight changes digest.
  let p_sel1 = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[
      @packs.PackSource(
        @packs.PackLoad::read(
          po("a.yaml"),
          "pack: a\nrules:\n  - name: r-one\n    weight: 8\n    select: { type: Decision }\n    section: A\n",
        ),
      ),
    ]),
    [],
  )
  let p_sel2 = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[
      @packs.PackSource(
        @packs.PackLoad::read(
          po("b.yaml"),
          "pack: b\nrules:\n  - name: r-one\n    weight: 8\n    select: { type: Guide }\n    section: B\n",
        ),
      ),
    ]),
    [],
  )
  let p_diff_w = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[
      @packs.PackSource(
        @packs.PackLoad::read(
          po("a.yaml"),
          "pack: a\nrules:\n  - name: r-one\n    weight: 12\n    select: { type: Decision }\n    section: A\n",
        ),
      ),
    ]),
    [],
  )
  let d1 = @scoring.Rubric::of_plan(p_sel1).digest()
  let d2 = @scoring.Rubric::of_plan(p_sel2).digest()
  let d3 = @scoring.Rubric::of_plan(p_diff_w).digest()
  @expect.expect_all(s => {
    s.expect(d1.as_str().has_prefix("fnv1a64:")).to_equal(true)
    s.expect(d1.as_str().length()).to_equal(24)
    s.expect(d1).to_equal(d2)
    s.expect(d1 == d3).to_equal(false)
  })
}

///|
test "RuleProblem smart constructor rejects blank subject and non-positive finding_count" {
  let blank_subj : Result[@scoring.RuleProblem, @scoring.RuleProblemError] = Ok(
    @scoring.RuleProblem(subject="   ", message="err"),
  ) catch {
    e => Err(e)
  }
  let zero_cnt : Result[@scoring.RuleProblem, @scoring.RuleProblemError] = Ok(
    @scoring.RuleProblem(subject="pack.yaml", message="err", finding_count=0),
  ) catch {
    e => Err(e)
  }
  let neg_cnt : Result[@scoring.RuleProblem, @scoring.RuleProblemError] = Ok(
    @scoring.RuleProblem(subject="pack.yaml", message="err", finding_count=-1),
  ) catch {
    e => Err(e)
  }
  let valid = @scoring.RuleProblem(
    subject="pack.yaml",
    message="err",
    finding_count=1,
  )
  @expect.expect_all(s => {
    s.expect(blank_subj).to_equal(Err(BlankRuleProblemSubject("   ")))
    s.expect(zero_cnt).to_equal(Err(NonPositiveFindingCount(0)))
    s.expect(neg_cnt).to_equal(Err(NonPositiveFindingCount(-1)))
    s.expect(valid.finding_count).to_equal(1)
  })
}

///|
test "part_line_span converts code-point offsets to UTF-16 for non-BMP emoji documents" {
  // Line 1: "🚀\n" -> cp 0='🚀' (u16 0..1), cp 1='\n' (u16 2)
  // Line 2: "a\n"  -> cp 2='a' (u16 3), cp 3='\n' (u16 4)
  // Line 3: "b"    -> cp 4='b' (u16 5)
  // Part covers lines 2..3: code-point range [2, 5), last cp = 4 ('b' on line 3).
  // Without UTF-16 conversion, raw.code_unit_at(4) reads '\n' from line 2 and
  // wrongly shrinks the part span to end on line 2.
  let text = @text.document_text("🚀\na\nb")
  let outline = @view.Outline(text_length=text.length(), parts=[
    @view.Part(
      key=pk("0"),
      kind=Section(level=1),
      title="Emoji section",
      selector=@view.Selector::TextSpan(@text.TextRange(start=2, end=5)),
    ),
  ])
  let view = @view.build_view(subject=subj("emoji.md"), text~, outline~)
  let r_w = @knowledge.Rule(rn("r-emoji"), Warning, _ => []).with_weight(
    pts("10"),
  )
  let plan = @packs.RulePlan::merge(
    [@knowledge.RuleSet("emoji", [r_w])],
    @packs.PolicyLayer(),
    [],
  )
  let card = @scoring.score_resource(
    plan,
    view,
    text,
    [
      @knowledge.Finding(
        severity=Warning,
        rule=rn("r-emoji"),
        subject=InBundle(bl("docs"), bp("/emoji.md")),
        line=3,
        message="finding on line 3",
      ),
    ],
    [
      @knowledge.RuleSelection(
        rule=rn("r-emoji"),
        selection=Parts(@knowledge.PartKeys(pk("0"))),
      ),
    ],
  )
  @expect.expect_all(s => {
    s.expect(card.entries.length()).to_equal(1)
    s.expect(card.entries[0].line).to_equal(Some(2))
    s.expect(card.entries[0].findings.length()).to_equal(1)
    s
    .expect(card.entries[0].outcome)
    .to_equal(@scoring.Outcome::Scored(score_of("90"), @scoring.A))
    s.expect(card.findings.length()).to_equal(0)
  })
}

///|
test "score_container aggregates multiple direct non-document findings for the same rule and subject" {
  let r_w = @knowledge.Rule(rn("r-pack-check"), Error, _ => []).with_weight(
    pts("10"),
  )
  let plan = @packs.RulePlan::merge(
    [@knowledge.RuleSet("p", [r_w])],
    @packs.PolicyLayer(),
    [],
  )
  let rubric = @scoring.Rubric::of_plan(plan)
  let container = @scoring.ContainerRef(id="urn:mc:workspace:test")
  let card = @scoring.score_container(
    rubric,
    container,
    [],
    [
      @knowledge.Finding(
        severity=Error,
        rule=rn("r-pack-check"),
        subject=PackSubject("rules/custom.yaml"),
        message="z second problem",
      ),
      @knowledge.Finding(
        severity=Error,
        rule=rn("r-pack-check"),
        subject=PackSubject("rules/custom.yaml"),
        message="a first problem",
      ),
      @knowledge.Finding(
        severity=Error,
        rule=rn("r-pack-check"),
        subject=PackSubject("rules/custom.yaml"),
        message="m third problem",
      ),
    ],
    [],
  )
  @expect.expect_all(s => {
    s.expect(card.rule_problems.length()).to_equal(1)
    s.expect(card.rule_problems[0].finding_count).to_equal(3)
    s.expect(card.rule_problems[0].message).to_equal("a first problem")
  })
}
