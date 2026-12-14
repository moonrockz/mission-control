///|
fn make_sample_knowledge() -> @okf.Knowledge raise {
  @okf.discover(
    @okf.DocumentSet::of_texts([
      (
        "index.md", "---\nokf_version: \"0.3\"\ntitle: Sample KB\n---\n# Sample KB\n",
      ),
      (
        "decisions/0001.md", "---\ntype: Decision\nid: ADR-0001\ntitle: Use Rego\nstatus: accepted\npriority: 2\ntags: [policy, rego]\n---\n# Use Rego\n\n## Context\n\nSee [Index](/index.md).\n",
      ),
    ]),
  )
}

///|
test "project_knowledge projects metadata, headings, links and ctx.now deterministically" {
  let knowledge = make_sample_knowledge()
  let src =
    #|package test_proj
    #|
    #|deny contains finding if {
    #|  time.now_ns() == 1700000000000000000
    #|  some doc in input.documents
    #|  doc.type == "Decision"
    #|  doc.id == "decisions/0001"
    #|  doc.fields.id == "ADR-0001"
    #|  doc.fields.priority == 2
    #|  "Context" in doc.headings
    #|  count(doc.links) == 1
    #|  finding := {
    #|    "bundle": doc.bundle,
    #|    "path": doc.path,
    #|    "line": 3,
    #|    "message": $"checked {doc.fields.id}",
    #|    "hint": "All fields projected.",
    #|  }
    #|}
    #|
  let policy = @rego.compile_sources([src])
  let rule_name = @knowledge.RuleName("test-proj")
  let rule = @knowledge.Rule(rule_name, Error, ctx => {
    eval_rego_rule_issues(
      ctx,
      policy,
      ["test_proj", "deny"],
      rego_input_of_context(ctx),
      @vm.StepBudget::default(),
      "rules/test.rego",
      "test-proj",
      None,
      "default",
    )
  })
  let report = @knowledge.validate(
    knowledge,
    [@knowledge.RuleSet("test", [rule])],
    @okf.FixedClock(@okf.Instant::of_millis(1_700_000_000_000L)),
  )
  let found = report
    .findings()
    .iter()
    .filter(f => f.rule == rule_name)
    .collect()
  assert_eq(found.length(), 1)
  assert_eq(found[0].message, "checked ADR-0001")
  assert_eq(found[0].line, Some(3))
  assert_eq(found[0].hint, Some("All fields projected."))
  assert_true(found[0].subject is @knowledge.InBundle(_, _))
}

///|
test "eval_rego_rule_issues contains StepBudget exhaustion as pack issue" {
  let knowledge = make_sample_knowledge()
  let policy = @rego.compile_sources([
    "package runaway\ndeny contains msg if {\n  some x in numbers.range(1, 500)\n  msg := sprintf(\"%d\", [x])\n}\n",
  ])
  let rule_name = @knowledge.RuleName("runaway-rule")
  let budget = @vm.StepBudget(20)
  let rule = @knowledge.Rule(rule_name, Error, ctx => {
    eval_rego_rule_issues(
      ctx,
      policy,
      ["runaway", "deny"],
      rego_input_of_context(ctx),
      budget,
      "rules/runaway.rego",
      "runaway-rule",
      None,
      "default",
    )
  })
  let report = @knowledge.validate(
    knowledge,
    [@knowledge.RuleSet("test", [rule])],
    @okf.FixedClock(@okf.Instant::of_millis(0L)),
  )
  let found = report
    .findings()
    .iter()
    .filter(f => f.rule == rule_name)
    .collect()
  assert_eq(found.length(), 1)
  assert_true(found[0].subject is @knowledge.PackSubject("rules/runaway.rego"))
  assert_true(found[0].message.contains("budget"))
}
