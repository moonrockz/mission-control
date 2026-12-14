///|
fn en(text : String) -> @extension.ExtensionName {
  @extension.ExtensionName(text) catch {
    _ => abort("valid extension name: \{text}")
  }
}

///|
/// A source whose answer for each name is `state`.
fn source_of(state : @extension.ExtensionState?) -> @packs.ExtensionSource {
  @packs.ExtensionSource(() => @extension.ExtensionSet(_ => state))
}

///|
/// A call port that its host stops for the total time after `limit` calls.
priv struct TimedPort {
  limit : Int32
  mut calls : Int32
  mut stop : @extension.StopReason?
}

///|
impl @extension.ExtensionPort for TimedPort with fn call(
  self,
  _export_name,
  _request,
) {
  if self.stop is Some(reason) {
    raise Stopped(reason)
  }
  self.calls += 1
  if self.calls >= self.limit {
    self.stop = Some(TotalTime)
  }
  b"[]"
}

///|
impl @extension.ExtensionPort for TimedPort with fn stop_reason(self) {
  self.stop
}

///|
test "Extensions of a rule plan that did not load: extension without a permit" {
  let reason = "the user configuration does not have the permit `extensions.project`"
  let plan = @packs.RulePlan::merge(
    [
      @knowledge.RuleSet("r", [
        @knowledge.Rule(rn("runbook-has-owner"), Warning, _ => []).with_weight(
          pts("5"),
        ),
      ]),
    ],
    @packs.PolicyLayer(),
    [],
    extensions=source_of(Some(Unavailable(NoPermit(reason)))),
    extension_uses=[@packs.ExtensionUse(en("team-notes"), PolicyRoot)],
  )
  let text = @text.document_text("# Guide\n")
  let view = @view.build_view(
    subject=subj("team-x/guide.md"),
    text~,
    outline=@view.Outline::empty_for(text),
  )
  // No document has a finding of a scoring rule. The report has the finding of
  // the merge.
  let findings : Array[@knowledge.Finding] = [
    @knowledge.Finding(
      severity=Error,
      rule=@packs.rule_extension_unavailable(),
      subject=ConfigSubject,
      message="the extension `team-notes` is unavailable: \{reason}",
    ),
  ]
  let first = @scoring.score_resource(plan, view, text, findings[:], [
    @knowledge.RuleSelection(rule=rn("runbook-has-owner"), selection=Resource),
  ])
  let second = @scoring.score_resource(plan, view, text, findings[:], [])
  @expect.expect_all(s => {
    for card in [first, second] {
      s.expect(card.rule_problems.length()).to_equal(1)
      s.expect(card.rule_problems[0].rule).to_equal(None)
      s.expect(card.rule_problems[0].subject).to_equal("extension team-notes")
      s.expect(card.rule_problems[0].message).to_equal(reason)
      s.expect(card.error_findings).to_equal(1)
      s.expect(card.is_complete()).to_equal(false)
    }
    s
    .expect(first.outcome)
    .to_equal(@scoring.Outcome::Scored(score_of("100"), @scoring.A))
  })
}

///|
test "Extensions of a rule plan that did not load: weight on the finding of the merge" {
  let plan = @packs.RulePlan::merge(
    [
      @knowledge.RuleSet("r", [
        @knowledge.Rule(rn("runbook-has-owner"), Warning, _ => []).with_weight(
          pts("5"),
        ),
      ]),
    ],
    @packs.PolicyLayer(weights=[
      (@packs.rule_extension_unavailable(), pts("8")),
      (@packs.rule_extension_stopped(), pts("8")),
    ]),
    [],
    extensions=source_of(Some(Unavailable(NoHost))),
    extension_uses=[@packs.ExtensionUse(en("team-notes"), PolicyRoot)],
  )
  let rubric = @scoring.Rubric::of_plan(plan)
  let text = @text.document_text("# Guide\n")
  let view = @view.build_view(
    subject=subj("team-x/guide.md"),
    text~,
    outline=@view.Outline::empty_for(text),
  )
  // The finding of the merge, as a caller that gives each finding of a report
  // to each scorecard, and also on the document itself.
  let findings : Array[@knowledge.Finding] = [
    @knowledge.Finding(
      severity=Error,
      rule=@packs.rule_extension_unavailable(),
      subject=ConfigSubject,
      message="the extension `team-notes` is unavailable",
    ),
    @knowledge.Finding(
      severity=Error,
      rule=@packs.rule_extension_unavailable(),
      subject=InBundle(bl("team-x"), bp("/guide.md")),
      message="the extension `team-notes` is unavailable",
    ),
  ]
  let card = @scoring.score_resource(plan, view, text, findings[:], [
    @knowledge.RuleSelection(rule=rn("runbook-has-owner"), selection=Resource),
  ])
  let merge_rule = plan
    .merge_rules()
    .iter()
    .find_first(rule => rule.name == @packs.rule_extension_unavailable())
    .unwrap()
  @expect.expect_all(s => {
    // The finding has zero points, and no target loses points.
    s
    .expect(card.findings.map(finding => finding.points))
    .to_equal([@knowledge.Points::zero()])
    s
    .expect(card.outcome)
    .to_equal(@scoring.Outcome::Scored(score_of("100"), @scoring.A))
    // The rubric does not list the rules of the merge.
    s
    .expect(rubric.rules().map(rule => rule.rule))
    .to_equal([rn("runbook-has-owner")])
    s.expect(merge_rule.weight).to_equal(@knowledge.Points::zero())
    s
    .expect(plan.scoring_rules().map(rule => rule.name))
    .to_equal([rn("runbook-has-owner")])
  })
}

///|
test "Extensions of a rule plan that did not load: container with no member" {
  let plan = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(),
    [],
    extensions=source_of(None),
    extension_uses=[@packs.ExtensionUse(en("team-links"), PolicyRoot)],
  )
  let problems = plan
    .plan_problems()
    .iter()
    .map(@scoring.RuleProblem::of_plan_problem)
    .collect()
  let card = @scoring.score_container(
    @scoring.Rubric::of_plan(plan),
    @scoring.ContainerRef(id="workspace", label="Workspace"),
    [],
    [],
    problems[:],
  )
  @expect.expect_all(s => {
    s.expect(card.outcome).to_equal(@scoring.Outcome::Unscored)
    s.expect(card.rule_problems.length()).to_equal(1)
    s.expect(card.rule_problems[0].rule).to_equal(None)
    s.expect(card.rule_problems[0].subject).to_equal("extension team-links")
    s.expect(card.rule_problems[0].message).to_equal("no declaration names it")
    s.expect(card.error_findings).to_equal(1)
  })
}

///|
test "Extension that the host stopped in a scorecard: scoring rule that stopped after sixty documents" {
  let files : Array[(String, String)] = [
    ("notes/index.md", "---\nokf_version: \"0.3\"\n---\n"),
  ]
  for index in 1..<200 {
    files.push(
      (
        "notes/note-\{index}.md",
        "---\ntype: Note\ntitle: Note \{index}\n---\n# Note \{index}\n",
      ),
    )
  }
  let knowledge = @okf.discover(@okf.DocumentSet::of_texts(files))
  let port : TimedPort = { limit: 60, calls: 0, stop: None, }
  let plan_ref : Ref[@packs.RulePlan?] = Ref(None)
  let export_name = @extension.ExportName(function="check", version=1)
  // A test double of a scoring rule that names an extension: one finding for
  // each document that the extension answers for.
  let rule = @knowledge.Rule(rn("release-note-fix-has-ticket"), Warning, ctx => {
    guard plan_ref.val is Some(plan) else { return [] }
    let issues = []
    for pair in ctx.knowledge.documents() {
      let (bundle, doc) = pair
      if plan.call_extension(
          en("team-checks"),
          PolicyRoot,
          bundle.label(),
          export_name,
          b"{}",
        )
        is Replied(_) {
        issues.push(@knowledge.Issue::at(bundle, doc, "the fix has no ticket"))
      }
    }
    issues
  }).with_weight(pts("5"))
  let plan = @packs.RulePlan::merge(
    [@knowledge.RuleSet("release", [rule])],
    @packs.PolicyLayer(),
    [],
    extensions=source_of(Some(Loaded(port))),
    extension_uses=[@packs.ExtensionUse(en("team-checks"), PolicyRoot)],
  )
  plan_ref.val = Some(plan)
  let validation = plan.validate_with_selections(
    knowledge,
    @okf.FixedClock(@okf.Instant::of_millis(0L)),
  )
  let report = validation.report()
  let cards = []
  for pair in knowledge.documents() {
    let (bundle, doc) = pair
    let key = @okf.DocKey::of(bundle, doc)
    let findings = report
      .findings()
      .iter()
      .filter(finding => {
        finding.subject is InBundle(label, path) &&
        label == key.bundle &&
        path == key.path
      })
      .collect()
    cards.push(
      @scoring.score_resource(
        plan,
        plan.view_of(bundle, doc).view(),
        @text.document_text(doc.text()),
        findings[:],
        validation.selections_for(key)[:],
      ),
    )
  }
  let losing = cards.filter(card => {
    card.findings
    .iter()
    .any(finding => {
      finding.rule == rn("release-note-fix-has-ticket") &&
      finding.points.is_positive()
    })
  })
  let stopped = report
    .findings()
    .iter()
    .filter(finding => finding.rule == @packs.rule_extension_stopped())
    .collect()
  @expect.expect_all(s => {
    s.expect(port.calls).to_equal(60)
    s.expect(cards.length()).to_equal(200)
    // No target of the other 140 documents loses points for the rule.
    s.expect(losing.length()).to_equal(60)
    s.expect(stopped.length()).to_equal(1)
    for card in cards {
      s.expect(card.rule_problems.length()).to_equal(1)
      s.expect(card.rule_problems[0].rule).to_equal(None)
      s.expect(card.rule_problems[0].subject).to_equal("extension team-checks")
      s
      .expect(card.rule_problems[0].message)
      .to_equal(
        "the host stopped it in the configuration: its calls reached the limit for their total time",
      )
    }
  })
}
