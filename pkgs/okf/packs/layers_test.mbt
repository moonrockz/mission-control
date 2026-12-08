///|
fn name(text : String) -> @okf.RuleName {
  @okf.RuleName(text) catch {
    _ => panic()
  }
}

///|
fn pack_source(path : String, text : String) -> @packs.RuleSource {
  PackSource(
    @packs.PackLoad::read(@packs.PackOrigin(path) catch { _ => panic() }, text),
  )
}

///|
let house : String =
  #|pack: house
  #|rules:
  #|  - name: decision-needs-owner
  #|    severity: error
  #|    select: { type: Decision }
  #|    require: { fields: [owner] }
  #|  - name: decision-needs-context
  #|    severity: warn
  #|    overridable: true
  #|    select: { type: Decision }
  #|    section: Context
  #|

///|
fn root(overridable~ : Array[@okf.RuleName] = []) -> @packs.PolicyLayer {
  @packs.PolicyLayer(
    sources=[pack_source("rules/house.yaml", house)],
    overridable~,
  )
}

///|
fn design() -> @okf.BundleLabel {
  @okf.BundleLabel("design") catch {
    _ => panic()
  }
}

///|
fn messages(plan : @packs.RulePlan, rule : @okf.RuleName) -> Array[String] {
  plan.issues().iter().filter(p => p.0 == rule).map(p => p.1.message).collect()
}

///|
fn severity_of(plan : @packs.RulePlan, rule : String) -> @okf.Severity? {
  plan.rule(name(rule)).map(r => r.severity)
}

///|
test "a layer can raise a severity" {
  let plan = @packs.RulePlan::merge([], root(), [
    @packs.Layer::bundle(design(), severities=[
      (name("decision-needs-context"), Error),
    ]),
  ])
  assert_eq(severity_of(plan, "decision-needs-context"), Some(Error))
  guard plan.rule(name("decision-needs-context")) is Some(rule) else {
    fail("rule")
  }
  assert_eq(rule.severity_layer, Some(BundleLayer(design())))
  assert_eq(messages(plan, @packs.rule_override_refused()), [])
}

///|
test "a layer cannot lower a rule that is not overridable" {
  let plan = @packs.RulePlan::merge([], root(), [
    @packs.Layer::bundle(design(), severities=[
      (name("decision-needs-owner"), Warning),
    ]),
  ])
  assert_eq(severity_of(plan, "decision-needs-owner"), Some(Error))
  assert_eq(messages(plan, @packs.rule_override_refused()), [
    "the bundle design cannot lower `decision-needs-owner` from error to warn: the configuration does not mark it as overridable",
  ])
}

///|
test "a layer can lower and turn off an overridable rule" {
  let plan = @packs.RulePlan::merge([], root(), [
    @packs.Layer::command_line(severities=[
      (name("decision-needs-context"), Info),
    ]),
  ])
  assert_eq(severity_of(plan, "decision-needs-context"), Some(Info))
  let off = @packs.RulePlan::merge([], root(), [
    @packs.Layer::bundle(design(), disabled=[name("decision-needs-context")]),
  ])
  guard off.rule(name("decision-needs-context")) is Some(rule) else {
    fail("rule")
  }
  assert_false(rule.active())
  assert_eq(rule.disabled_by, Some(BundleLayer(design())))
  assert_eq(messages(off, @packs.rule_disabled()), [
    "the bundle design turns off `decision-needs-context`",
  ])
}

///|
test "the configuration marks a rule as overridable" {
  let refused = @packs.RulePlan::merge([], root(), [
    @packs.Layer::bundle(design(), disabled=[name("decision-needs-owner")]),
  ])
  assert_true(
    refused.rule(name("decision-needs-owner")).map(r => r.active()) ==
    Some(true),
  )
  assert_eq(messages(refused, @packs.rule_override_refused()).length(), 1)
  let allowed = @packs.RulePlan::merge(
    [],
    root(overridable=[name("decision-needs-owner")]),
    [@packs.Layer::bundle(design(), disabled=[name("decision-needs-owner")])],
  )
  assert_true(
    allowed.rule(name("decision-needs-owner")).map(r => r.active()) ==
    Some(false),
  )
  assert_eq(messages(allowed, @packs.rule_override_refused()), [])
}

///|
test "built-in rule sets are overridable" {
  let plan = @packs.RulePlan::merge([@okf.advisory()], @packs.PolicyLayer(), [
    @packs.Layer::command_line(disabled=[name("link-broken")]),
  ])
  assert_true(
    plan.rule(name("link-broken")).map(r => r.active()) == Some(false),
  )
  guard plan.rule(name("concept-missing-title")) is Some(rule) else {
    fail("rule")
  }
  inspect(rule.source, content="okf-advisory")
  assert_true(rule.overridable)
}

///|
test "a rule can replace an inherited rule" {
  let bundle_pack = pack_source(
    ".rules/decisions.yaml", "pack: design\nrules:\n  - name: design-decision-needs-owner\n    replaces: decision-needs-owner\n    select: { type: Decision }\n    require: { fields: [owner, reviewer] }\n",
  )
  let plan = @packs.RulePlan::merge(
    [],
    root(overridable=[name("decision-needs-owner")]),
    [@packs.Layer::bundle(design(), sources=[bundle_pack])],
  )
  guard plan.rule(name("decision-needs-owner")) is Some(old) else {
    fail("old")
  }
  assert_false(old.active())
  assert_eq(old.replaced_by, Some(name("design-decision-needs-owner")))
  guard plan.rule(name("design-decision-needs-owner")) is Some(new) else {
    fail("new")
  }
  assert_true(new.active())
  assert_eq(new.replaces, Some(name("decision-needs-owner")))
  assert_eq(new.defined_in, BundleLayer(design()))
  inspect(new.source, content=".rules/decisions.yaml")
}

///|
test "replacing a rule that no layer below defines is a pack finding" {
  let bundle_pack = pack_source(
    ".rules/x.yaml", "pack: x\nrules:\n  - name: new-rule\n    replaces: no-such-rule\n    section: A\n",
  )
  let plan = @packs.RulePlan::merge([], root(), [
    @packs.Layer::bundle(design(), sources=[bundle_pack]),
  ])
  let issues = plan
    .issues()
    .iter()
    .filter(p => p.0 == @packs.rule_pack_invalid())
    .collect()
  assert_eq(issues.length(), 1)
  assert_eq(issues[0].1.subject, PackSubject(".rules/x.yaml"))
}

///|
test "a second definition of a rule name is refused" {
  let again = pack_source(
    ".rules/again.yaml", "pack: again\nrules:\n  - name: decision-needs-owner\n    section: A\n",
  )
  let plan = @packs.RulePlan::merge([], root(), [
    @packs.Layer::bundle(design(), sources=[again]),
  ])
  guard plan.rule(name("decision-needs-owner")) is Some(rule) else {
    fail("rule")
  }
  inspect(rule.source, content="rules/house.yaml")
  assert_eq(messages(plan, @packs.rule_override_refused()).length(), 1)
}

///|
test "only the configuration changes the policy rules" {
  let plan = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(severities=[(@packs.rule_override_refused(), Error)]),
    [
      @packs.Layer::bundle(design(), disabled=[@packs.rule_override_refused()]),
      @packs.Layer::command_line(severities=[(@packs.rule_disabled(), Error)]),
    ],
  )
  assert_eq(messages(plan, @packs.rule_override_refused()), [
    "the bundle design cannot turn off `rule-override-refused`; only the configuration can",
    "the command line cannot change `rule-disabled`; only the configuration can",
  ])
  // The configuration change reaches validation through the config.
  assert_eq(plan.config().overrides().iter().collect(), [
    (@packs.rule_override_refused(), Error),
  ])
}

///|
test "the configuration can turn off any rule without a finding" {
  let plan = @packs.RulePlan::merge(
    [@okf.advisory()],
    @packs.PolicyLayer(disabled=[
      name("link-broken"),
      name("validation-config-unknown-rule"),
    ]),
    [],
  )
  assert_true(
    plan.rule(name("link-broken")).map(r => r.active()) == Some(false),
  )
  assert_eq(plan.issues().length(), 0)
  // A name outside the plan goes to the validation config.
  assert_eq(plan.config().disabled().iter().collect(), [
    name("validation-config-unknown-rule"),
  ])
}

///|
test "validation runs the plan with its findings" {
  let plan = @packs.RulePlan::merge([@okf.advisory()], root(), [
    @packs.Layer::bundle(design(), disabled=[name("decision-needs-owner")]),
  ])
  let report = @okf.validate(
    knowledge([("decisions/0001.md", decision(""))]),
    plan.rule_sets(),
    @okf.FixedClock(@okf.Instant::of_millis(0L)),
    config=plan.config(),
    profiles=plan.profiles(),
  )
  let rows = report
    .findings()
    .iter()
    .filter(f => {
      f.rule.to_string().has_prefix("decision") ||
      f.rule.to_string().has_prefix("rule-")
    })
    .map(f => "\{f.severity.to_string()} \{f.rule}")
    .collect()
  // Findings about the config sort before findings about documents.
  assert_eq(rows, [
    "error decision-needs-owner", "warn rule-override-refused", "warn decision-needs-context",
  ])
  // A pack rule runs one time: the profile gives no rules of its own.
  assert_eq(report.of_rule(name("decision-needs-owner")).length(), 1)
}

///|
test "a pack below the policy root cannot mark its own rule overridable" {
  let own = pack_source(
    ".rules/own.yaml", "pack: own\nrules:\n  - name: bundle-rule\n    overridable: true\n    section: A\n",
  )
  let plan = @packs.RulePlan::merge([], @packs.PolicyLayer(), [
    @packs.Layer::bundle(design(), sources=[own]),
    @packs.Layer::command_line(disabled=[name("bundle-rule")]),
  ])
  guard plan.rule(name("bundle-rule")) is Some(rule) else { fail("rule") }
  assert_false(rule.overridable)
  assert_true(rule.active())
  assert_eq(messages(plan, @packs.rule_override_refused()).length(), 1)
}
