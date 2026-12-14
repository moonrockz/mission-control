// Property-based law for the extensions of a rule plan (PLAN-1 of the change
// `add-extension-host`): a source of extensions that no rule layer uses
// changes nothing.

///|
/// A call port that counts its calls. No law may call it.
priv struct UnusedPort {
  calls : Ref[Int32]
}

///|
impl @extension.ExtensionPort for UnusedPort with fn call(
  self,
  _export_name,
  _request,
) {
  self.calls.val += 1
  b"[]"
}

///|
impl @extension.ExtensionPort for UnusedPort with fn stop_reason(_self) {
  None
}

///|
/// What a planned rule does, in a form that two plans can compare.
fn planned_rule_facts(
  rules : ReadOnlyArray[@packs.PlannedRule],
) -> Array[
  (
    @knowledge.RuleName,
    @knowledge.Severity,
    @knowledge.Points,
    Bool,
    ReadOnlyArray[@packs.LayerStep],
  ),
] {
  rules
  .iter()
  .map(rule => {
    (rule.name, rule.severity, rule.weight, rule.active(), rule.steps())
  })
  .collect()
}

///|
/// The knowledge that each case validates: two bundles, one with a document
/// that breaks an advisory rule.
fn extension_law_knowledge() -> @okf.Knowledge {
  @okf.discover(
    @okf.DocumentSet::of_texts([
      ("design/index.md", "---\nokf_version: \"0.3\"\n---\n"),
      (
        "design/decision.md", "---\ntype: Decision\n---\n# Decision\n\n## S0\n\nSee [the plan](missing.md).\n",
      ),
      ("ops/index.md", "---\nokf_version: \"0.3\"\n---\n"),
      ("ops/runbook.md", "---\ntype: Runbook\n---\n# Runbook\n\n## S1\n\nGo.\n"),
    ]),
  ) catch {
    _ => panic()
  }
}

///|
/// The report and the scorecard of each document for a plan.
fn extension_law_results(
  plan : @packs.RulePlan,
  knowledge : @okf.Knowledge,
) -> (ReadOnlyArray[@knowledge.Finding], Array[@scoring.Scorecard]) raise {
  let validation = plan.validate_with_selections(
    knowledge,
    @okf.FixedClock(@okf.Instant::of_millis(0L)),
  )
  let findings = validation.report().findings()
  let cards = []
  for pair in knowledge.documents() {
    let (bundle, doc) = pair
    let key = @okf.DocKey::of(bundle, doc)
    let own = findings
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
        own[:],
        validation.selections_for(key)[:],
      ),
    )
  }
  (findings, cards)
}

///|
test "law: a source of extensions that no rule layer uses changes no rule plan, finding or scorecard" {
  let knowledge = extension_law_knowledge()
  let team_notes = @extension.ExtensionName("team-notes")
  let team_score = @extension.ExtensionName("team-score")
  @expect.for_all(
    (input : StepMergeCase) => {
      let (builtin, root, layers) = input.build_inputs()
      let questions = Ref(0)
      let calls = Ref(0)
      // A source with one extension that is loaded and one that is not.
      let source = @packs.ExtensionSource(() => {
        @extension.ExtensionSet(name => {
          questions.val += 1
          if name == team_notes {
            Some(Loaded(({ calls, } : UnusedPort)))
          } else if name == team_score {
            Some(Unavailable(NoHost))
          } else {
            None
          }
        })
      })
      let plain = @packs.RulePlan::merge(builtin[:], root, layers[:])
      let with_source = @packs.RulePlan::merge(
        builtin[:],
        root,
        layers[:],
        extensions=source,
      )
      let (plain_findings, plain_cards) = extension_law_results(
        plain, knowledge,
      )
      let (source_findings, source_cards) = extension_law_results(
        with_source, knowledge,
      )
      @expect.expect_all(s => {
        s
        .expect(planned_rule_facts(with_source.rules()), label="rules")
        .to_equal(planned_rule_facts(plain.rules()))
        s
        .expect(
          planned_rule_facts(with_source.merge_rules()),
          label="rules of the merge",
        )
        .to_equal(planned_rule_facts(plain.merge_rules()))
        s
        .expect(with_source.problems(), label="merge problems")
        .to_equal(plain.problems())
        s.expect(with_source.issues(), label="issues").to_equal(plain.issues())
        s
        .expect(with_source.plan_problems(), label="plan problems")
        .to_equal(plain.plan_problems())
        s
        .expect(
          with_source.extensions().length(),
          label="no recorded extension",
        )
        .to_equal(0)
        s.expect(source_findings, label="findings").to_equal(plain_findings)
        s.expect(source_cards, label="scorecards").to_equal(plain_cards)
        s
        .expect(
          plain_findings
          .iter()
          .any(finding => {
            finding.rule == @packs.rule_extension_unavailable() ||
            finding.rule == @packs.rule_extension_stopped()
          }),
          label="no finding about an extension",
        )
        .to_equal(false)
        s.expect(questions.val, label="questions of the source").to_equal(0)
        s.expect(calls.val, label="calls of a port").to_equal(0)
      })
    },
    count=200,
    max_size=50,
    max_shrinks=200,
    seed=0xe106_0201UL,
  )
}
