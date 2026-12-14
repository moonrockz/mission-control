///|
fn name(text : String) -> @knowledge.RuleName {
  @knowledge.RuleName(text) catch {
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
fn root(overridable~ : Array[@knowledge.RuleName] = []) -> @packs.PolicyLayer {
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
fn messages(
  plan : @packs.RulePlan,
  rule : @knowledge.RuleName,
) -> Array[String] {
  plan.issues().iter().filter(p => p.0 == rule).map(p => p.1.message).collect()
}

///|
fn severity_of(plan : @packs.RulePlan, rule : String) -> @knowledge.Severity? {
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
  let plan = @packs.RulePlan::merge(
    [@knowledge.advisory()],
    @packs.PolicyLayer(),
    [@packs.Layer::command_line(disabled=[name("link-broken")])],
  )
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
    [@knowledge.advisory()],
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
  let plan = @packs.RulePlan::merge([@knowledge.advisory()], root(), [
    @packs.Layer::bundle(design(), disabled=[name("decision-needs-owner")]),
  ])
  let report = @knowledge.validate(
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

///|
fn points(text : String) -> @knowledge.Points {
  @knowledge.Points(text) catch {
    _ => panic()
  }
}

///|
fn rego_source(path : String, text : String) -> @packs.RuleSource {
  RegoSource(
    @packs.RegoPolicyLoad::read(
      @packs.PackOrigin(path) catch {
        _ => panic()
      },
      text,
    ),
  )
}

///|
priv struct SampleProfile {
  profile_name : String
  rule_names : Array[String]
}

///|
impl @knowledge.Profile for SampleProfile with fn name(self) {
  self.profile_name
}

///|
impl @knowledge.Profile for SampleProfile with fn rule_sets(self) {
  let rules = self.rule_names.map(r => {
    @knowledge.Rule::Rule(name(r), Warning, _ => [])
  })
  [@knowledge.RuleSet(self.profile_name, rules)]
}

///|
test "LIB-1: refused lower severity records PolicyRoot applied and BundleLayer refused steps" {
  let decisions = pack_source(
    "rules/decisions.yaml",
    (
      #|pack: decisions
      #|rules:
      #|  - name: decision-needs-owner
      #|    severity: warn
      #|    select: { type: Decision }
      #|    require: { fields: [owner] }
      #|
    ),
  )
  let plan = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(
      sources=[decisions],
      severities=[(name("decision-needs-owner"), Error)],
      provenance=[
        (
          "kb.severity.decision-needs-owner",
          Setting(file="mission-control.toml", key="kb.severity"),
        ),
      ],
    ),
    [
      @packs.Layer::bundle(
        design(),
        severities=[(name("decision-needs-owner"), Warning)],
        provenance=[
          (
            "x-mission-control.severity.decision-needs-owner",
            Setting(file="design:/index.md", key="x-mission-control.severity"),
          ),
        ],
      ),
    ],
  )
  let rule = plan.rule(name("decision-needs-owner")).unwrap()
  @expect.expect_all(s => {
    s.expect(rule.severity).to_equal(@knowledge.Severity::Error)
    s.expect(rule.steps().length()).to_equal(2)
    s
    .expect(rule.steps()[0])
    .to_equal(
      @packs.LayerStep(layer=PolicyRoot, changes=[
        @packs.StepChange(
          change=SetSeverity(Error),
          source=Setting(file="mission-control.toml", key="kb.severity"),
          result=Applied,
        ),
      ]),
    )
    s
    .expect(rule.steps()[1])
    .to_equal(
      @packs.LayerStep(layer=BundleLayer(design()), changes=[
        @packs.StepChange(
          change=SetSeverity(Warning),
          source=Setting(
            file="design:/index.md",
            key="x-mission-control.severity",
          ),
          result=Refused(NotOverridable),
        ),
      ]),
    )
    s.expect(plan.issue_file(0)).to_equal(Some("design:/index.md"))
  })
}

///|
test "LIB-1: policy-root weight records setting file and normalized section key" {
  let decisions = pack_source(
    "rules/decisions.yaml",
    (
      #|pack: decisions
      #|rules:
      #|  - name: requirement-scenario-limit
      #|    severity: info
      #|    weight: 0.25
      #|    select: { type: Requirements Specification, part: { type: Requirement } }
      #|    parts: { of: { type: Scenario }, min: 0, max: 3 }
      #|
    ),
  )
  let (settings, probs) = @packs.KbSettings::of_json(
    Json::object({
      "weight": Json::object({
        "requirement-scenario-limit": Json::string("0.5"),
      }),
    }),
    origin=key => {
      if key == "kb.weight.requirement-scenario-limit" {
        Some("mission-control.toml")
      } else {
        None
      }
    },
  )
  assert_eq(probs, [])
  let plan = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(
      sources=[decisions],
      weights=settings.weights[:],
      provenance=settings.origins[:],
    ),
    [],
  )
  let rule = plan.rule(name("requirement-scenario-limit")).unwrap()
  @expect.expect_all(s => {
    s.expect(rule.default_weight).to_equal(points("0.25"))
    s.expect(rule.weight).to_equal(points("0.5"))
    s.expect(rule.steps().length()).to_equal(1)
    s
    .expect(rule.steps()[0])
    .to_equal(
      @packs.LayerStep(layer=PolicyRoot, changes=[
        @packs.StepChange(
          change=SetWeight(points("0.5")),
          source=Setting(file="mission-control.toml", key="kb.weight"),
          result=Applied,
        ),
      ]),
    )
  })
}

///|
test "LIB-1: settings of two configuration files preserve exact file per rule" {
  let json = Json::object({
    "severity": Json::object({ "link-broken": Json::string("error") }),
    "disable": Json::array([Json::string("frontmatter-unknown-key")]),
    "overridable": Json::array([Json::string("link-broken")]),
    "trust_lower_facts": Json::array([Json::string("concept-missing-title")]),
  })
  let (settings, probs) = @packs.KbSettings::of_json(json, origin=key => {
    if key == "kb.severity.link-broken" || key == "kb.overridable" {
      Some("mission-control.toml")
    } else if key == "kb.disable" || key == "kb.trust_lower_facts" {
      Some("mission-control.yaml")
    } else {
      None
    }
  })
  assert_eq(probs, [])
  let plan = @packs.RulePlan::merge(
    [@knowledge.advisory()],
    @packs.PolicyLayer(
      severities=settings.severities[:],
      disabled=settings.disabled[:],
      overridable=settings.overridable[:],
      trust_lower_facts=settings.trust_lower_facts[:],
      provenance=settings.origins[:],
    ),
    [],
  )
  let link_broken = plan.rule(name("link-broken")).unwrap()
  let unknown_key = plan.rule(name("frontmatter-unknown-key")).unwrap()
  let missing_title = plan.rule(name("concept-missing-title")).unwrap()
  @expect.expect_all(s => {
    s
    .expect(settings.origin_of("kb.severity.link-broken"))
    .to_equal(Some(Setting(file="mission-control.toml", key="kb.severity")))
    s
    .expect(settings.origin_of("kb.disable.frontmatter-unknown-key"))
    .to_equal(Some(Setting(file="mission-control.yaml", key="kb.disable")))
    s
    .expect(settings.origin_of("kb.overridable.link-broken"))
    .to_equal(Some(Setting(file="mission-control.toml", key="kb.overridable")))
    s
    .expect(settings.origin_of("kb.trust_lower_facts.concept-missing-title"))
    .to_equal(
      Some(Setting(file="mission-control.yaml", key="kb.trust_lower_facts")),
    )
    s
    .expect(link_broken.steps()[0].changes)
    .to_equal(
      ReadOnlyArray::from_array([
        @packs.StepChange(
          change=MarkOverridable,
          source=Default(source="okf-advisory"),
          result=Applied,
        ),
        @packs.StepChange(
          change=MarkOverridable,
          source=Setting(file="mission-control.toml", key="kb.overridable"),
          result=Applied,
        ),
        @packs.StepChange(
          change=SetSeverity(Error),
          source=Setting(file="mission-control.toml", key="kb.severity"),
          result=Applied,
        ),
      ]),
    )
    s
    .expect(unknown_key.steps()[0].changes)
    .to_equal(
      ReadOnlyArray::from_array([
        @packs.StepChange(
          change=MarkOverridable,
          source=Default(source="okf-advisory"),
          result=Applied,
        ),
        @packs.StepChange(
          change=TurnOff,
          source=Setting(file="mission-control.yaml", key="kb.disable"),
          result=Applied,
        ),
      ]),
    )
    s
    .expect(missing_title.steps()[0].changes)
    .to_equal(
      ReadOnlyArray::from_array([
        @packs.StepChange(
          change=MarkOverridable,
          source=Default(source="okf-advisory"),
          result=Applied,
        ),
        @packs.StepChange(
          change=PermitLowerFacts,
          source=Setting(
            file="mission-control.yaml",
            key="kb.trust_lower_facts",
          ),
          result=Applied,
        ),
      ]),
    )
  })
}

///|
test "LIB-1: command-line --severity and --skip record CommandLineOption source" {
  let cli = @packs.KbSettings::from_command_line(
    severities=[(name("link-broken"), Error)],
    disabled=[name("concept-missing-title")],
  )
  let plan = @packs.RulePlan::merge(
    [@knowledge.advisory()],
    @packs.PolicyLayer(overridable=[name("link-broken")]),
    [
      @packs.Layer::command_line(
        severities=cli.severities[:],
        disabled=cli.disabled[:],
        provenance=cli.origins[:],
      ),
    ],
  )
  let lb = plan.rule(name("link-broken")).unwrap()
  let cmt = plan.rule(name("concept-missing-title")).unwrap()
  @expect.expect_all(s => {
    s.expect(lb.steps().length()).to_equal(2)
    s
    .expect(lb.steps()[1])
    .to_equal(
      @packs.LayerStep(layer=CommandLine, changes=[
        @packs.StepChange(
          change=SetSeverity(Error),
          source=CommandLineOption(option="--severity"),
          result=Applied,
        ),
      ]),
    )
    s
    .expect(cmt.steps()[1])
    .to_equal(
      @packs.LayerStep(layer=CommandLine, changes=[
        @packs.StepChange(
          change=TurnOff,
          source=CommandLineOption(option="--skip"),
          result=Applied,
        ),
      ]),
    )
  })
}

///|
test "LIB-1: rule with no layer changes has empty PolicyRoot step and no bundle step" {
  let openspec : &@knowledge.Profile = SampleProfile::{
    profile_name: "openspec",
    rule_names: ["openspec-requirement-no-scenario"],
  }
  let plan = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[ProfileSource(openspec)]),
    [],
  )
  let rule = plan.rule(name("openspec-requirement-no-scenario")).unwrap()
  @expect.expect_all(s => {
    s.expect(rule.steps().length()).to_equal(1)
    s
    .expect(rule.steps()[0])
    .to_equal(@packs.LayerStep(layer=PolicyRoot, changes=[]))
    s.expect(rule.counted()).to_equal(TrustedBy(PolicyRoot))
  })
}

///|
test "LIB-1: overridable mark of a pack and of a built-in rule set" {
  let decisions = pack_source(
    "rules/decisions.yaml",
    (
      #|pack: decisions
      #|rules:
      #|  - name: requirement-scenario-limit
      #|    overridable: true
      #|    section: Scenarios
      #|
    ),
  )
  let plan = @packs.RulePlan::merge(
    [@knowledge.advisory()],
    @packs.PolicyLayer(sources=[decisions]),
    [],
  )
  let pack_r = plan.rule(name("requirement-scenario-limit")).unwrap()
  let builtin_r = plan.rule(name("link-broken")).unwrap()
  @expect.expect_all(s => {
    s
    .expect(pack_r.steps()[0].changes)
    .to_equal(
      ReadOnlyArray::from_array([
        @packs.StepChange(
          change=MarkOverridable,
          source=RuleDefinition(source="rules/decisions.yaml"),
          result=Applied,
        ),
      ]),
    )
    s
    .expect(builtin_r.steps()[0].changes)
    .to_equal(
      ReadOnlyArray::from_array([
        @packs.StepChange(
          change=MarkOverridable,
          source=Default(source="okf-advisory"),
          result=Applied,
        ),
      ]),
    )
  })
}

///|
test "LIB-1: turn off, severity, and weight changes on an inactive rule record NotApplied(RuleNotActive)" {
  let plan = @packs.RulePlan::merge(
    [@knowledge.advisory()],
    @packs.PolicyLayer(
      weights=[(name("frontmatter-unknown-key"), points("5"))],
      disabled=[name("frontmatter-unknown-key")],
      overridable=[name("frontmatter-unknown-key")],
    ),
    [
      @packs.Layer::bundle(
        design(),
        severities=[(name("frontmatter-unknown-key"), Error)],
        weights=[(name("frontmatter-unknown-key"), points("8"))],
        disabled=[name("frontmatter-unknown-key")],
      ),
    ],
  )
  let rule = plan.rule(name("frontmatter-unknown-key")).unwrap()
  @expect.expect_all(s => {
    s.expect(rule.active()).to_equal(false)
    s.expect(rule.severity).to_equal(rule.default_severity)
    s.expect(rule.severity_layer).to_equal(None)
    s.expect(rule.weight).to_equal(points("5"))
    s.expect(rule.weight_layer).to_equal(Some(PolicyRoot))
    s
    .expect(rule.steps()[1].changes)
    .to_equal(
      ReadOnlyArray::from_array([
        @packs.StepChange(
          change=SetSeverity(Error),
          source=Setting(
            file="design:/index.md",
            key="x-mission-control.severity",
          ),
          result=NotApplied(RuleNotActive),
        ),
        @packs.StepChange(
          change=SetWeight(points("8")),
          source=Setting(
            file="design:/index.md",
            key="x-mission-control.weight",
          ),
          result=NotApplied(RuleNotActive),
        ),
        @packs.StepChange(
          change=TurnOff,
          source=Setting(
            file="design:/index.md",
            key="x-mission-control.disable",
          ),
          result=NotApplied(RuleNotActive),
        ),
      ]),
    )
  })
}

///|
test "LIB-1: refused and applied replacements record symmetric steps on both rules" {
  let openspec : &@knowledge.Profile = SampleProfile::{
    profile_name: "openspec",
    rule_names: ["openspec-requirement-no-shall"],
  }
  let decisions = pack_source(
    "rules/decisions.yaml",
    (
      #|pack: decisions
      #|rules:
      #|  - name: decision-needs-owner
      #|    weight: 5
      #|    select: { type: Decision }
      #|    require: { fields: [owner] }
      #|
    ),
  )
  let team_design = pack_source(
    "rules/team-design.yaml",
    (
      #|pack: team-design
      #|rules:
      #|  - name: design-decision-needs-owner
      #|    replaces: decision-needs-owner
      #|    select: { type: Decision }
      #|    require: { fields: [owner, reviewer] }
      #|  - name: design-requirement-wording
      #|    replaces: openspec-requirement-no-shall
      #|    section: Requirements
      #|
    ),
  )
  let plan = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(
      sources=[ProfileSource(openspec), decisions],
      overridable=[name("decision-needs-owner")],
      provenance=[
        (
          "kb.overridable.decision-needs-owner",
          Setting(file="mission-control.toml", key="kb.overridable"),
        ),
      ],
    ),
    [@packs.Layer::bundle(design(), sources=[team_design])],
  )
  let dno = plan.rule(name("decision-needs-owner")).unwrap()
  let ddno = plan.rule(name("design-decision-needs-owner")).unwrap()
  let no_shall = plan.rule(name("openspec-requirement-no-shall")).unwrap()
  let wording = plan.rule(name("design-requirement-wording")).unwrap()
  let def_src = @packs.ChangeSource::RuleDefinition(
    source="rules/team-design.yaml",
  )
  @expect.expect_all(s => {
    // Applied replacement: decision-needs-owner <-> design-decision-needs-owner
    s.expect(dno.active()).to_equal(false)
    s
    .expect(dno.steps()[0].changes)
    .to_equal(
      ReadOnlyArray::from_array([
        @packs.StepChange(
          change=MarkOverridable,
          source=Setting(file="mission-control.toml", key="kb.overridable"),
          result=Applied,
        ),
      ]),
    )
    s
    .expect(dno.steps()[1].changes)
    .to_equal(
      ReadOnlyArray::from_array([
        @packs.StepChange(
          change=ReplacedBy(name("design-decision-needs-owner")),
          source=def_src,
          result=Applied,
        ),
      ]),
    )
    s.expect(ddno.active()).to_equal(true)
    s.expect(ddno.steps()[0].changes).to_equal(ReadOnlyArray::from_array([]))
    s
    .expect(ddno.steps()[1].changes)
    .to_equal(
      ReadOnlyArray::from_array([
        @packs.StepChange(
          change=Replaces(name("decision-needs-owner")),
          source=def_src,
          result=Applied,
        ),
      ]),
    )
    // Refused replacement: openspec-requirement-no-shall <-> design-requirement-wording
    s.expect(no_shall.active()).to_equal(true)
    s
    .expect(no_shall.steps()[0].changes)
    .to_equal(ReadOnlyArray::from_array([]))
    s
    .expect(no_shall.steps()[1].changes)
    .to_equal(
      ReadOnlyArray::from_array([
        @packs.StepChange(
          change=ReplacedBy(name("design-requirement-wording")),
          source=def_src,
          result=Refused(NotOverridable),
        ),
      ]),
    )
    s.expect(wording.active()).to_equal(true)
    s.expect(wording.replaces).to_equal(None)
    s.expect(wording.steps()[0].changes).to_equal(ReadOnlyArray::from_array([]))
    s
    .expect(wording.steps()[1].changes)
    .to_equal(
      ReadOnlyArray::from_array([
        @packs.StepChange(
          change=Replaces(name("openspec-requirement-no-shall")),
          source=def_src,
          result=Refused(NotOverridable),
        ),
      ]),
    )
  })
}

///|
test "LIB-1: same-layer, absent, later, inactive, and self replacements record exact outcomes" {
  let p_dates = pack_source(
    "design/dates.yaml", "pack: dates\nrules:\n  - name: decision-needs-date\n    section: Date\n",
  )
  let p_iso = pack_source(
    "design/iso.yaml", "pack: iso\nrules:\n  - name: decision-needs-iso-date\n    replaces: decision-needs-date\n    section: Date\n",
  )
  // Same layer in order: applied on both rules.
  let same_layer = @packs.RulePlan::merge([], @packs.PolicyLayer(), [
    @packs.Layer::bundle(design(), sources=[p_dates, p_iso]),
  ])
  @expect.expect_all(s => {
    let date_r = same_layer.rule(name("decision-needs-date")).unwrap()
    let iso_r = same_layer.rule(name("decision-needs-iso-date")).unwrap()
    s
    .expect(date_r.steps()[1].changes)
    .to_equal(
      ReadOnlyArray::from_array([
        @packs.StepChange(
          change=ReplacedBy(name("decision-needs-iso-date")),
          source=RuleDefinition(source="design/iso.yaml"),
          result=Applied,
        ),
      ]),
    )
    s
    .expect(iso_r.steps()[1].changes)
    .to_equal(
      ReadOnlyArray::from_array([
        @packs.StepChange(
          change=Replaces(name("decision-needs-date")),
          source=RuleDefinition(source="design/iso.yaml"),
          result=Applied,
        ),
      ]),
    )
  })

  // Reversed order: target is later in merge order.
  let later = @packs.RulePlan::merge([], @packs.PolicyLayer(), [
    @packs.Layer::bundle(design(), sources=[p_iso, p_dates]),
  ])
  @expect.expect_all(s => {
    let date_r = later.rule(name("decision-needs-date")).unwrap()
    let iso_r = later.rule(name("decision-needs-iso-date")).unwrap()
    s.expect(date_r.active()).to_equal(true)
    s.expect(iso_r.active()).to_equal(true)
    s
    .expect(iso_r.steps()[1].changes)
    .to_equal(
      ReadOnlyArray::from_array([
        @packs.StepChange(
          change=Replaces(name("decision-needs-date")),
          source=RuleDefinition(source="design/iso.yaml"),
          result=NotApplied(TargetLater),
        ),
      ]),
    )
    s
    .expect(date_r.steps()[1].changes)
    .to_equal(
      ReadOnlyArray::from_array([
        @packs.StepChange(
          change=ReplacedBy(name("decision-needs-iso-date")),
          source=RuleDefinition(source="design/iso.yaml"),
          result=NotApplied(TargetLater),
        ),
      ]),
    )
  })

  // Absent, inactive, and self targets.
  let misc = pack_source(
    "design/misc.yaml",
    (
      #|pack: misc
      #|rules:
      #|  - name: design-check
      #|    replaces: no-such-rule
      #|    section: A
      #|  - name: design-keys
      #|    replaces: frontmatter-unknown-key
      #|    section: B
      #|  - name: self-check
      #|    replaces: self-check
      #|    section: C
      #|
    ),
  )
  let plan = @packs.RulePlan::merge(
    [@knowledge.advisory()],
    @packs.PolicyLayer(disabled=[name("frontmatter-unknown-key")]),
    [@packs.Layer::bundle(design(), sources=[misc])],
  )
  @expect.expect_all(s => {
    // Target absent
    let dc = plan.rule(name("design-check")).unwrap()
    s.expect(plan.rule(name("no-such-rule")) is None).to_equal(true)
    s
    .expect(dc.steps()[1].changes)
    .to_equal(
      ReadOnlyArray::from_array([
        @packs.StepChange(
          change=Replaces(name("no-such-rule")),
          source=RuleDefinition(source="design/misc.yaml"),
          result=NotApplied(TargetAbsent),
        ),
      ]),
    )
    // Target not active
    let dk = plan.rule(name("design-keys")).unwrap()
    let fuk = plan.rule(name("frontmatter-unknown-key")).unwrap()
    s
    .expect(dk.steps()[1].changes)
    .to_equal(
      ReadOnlyArray::from_array([
        @packs.StepChange(
          change=Replaces(name("frontmatter-unknown-key")),
          source=RuleDefinition(source="design/misc.yaml"),
          result=NotApplied(TargetNotActive),
        ),
      ]),
    )
    s
    .expect(fuk.steps()[1].changes)
    .to_equal(
      ReadOnlyArray::from_array([
        @packs.StepChange(
          change=ReplacedBy(name("design-keys")),
          source=RuleDefinition(source="design/misc.yaml"),
          result=NotApplied(TargetNotActive),
        ),
      ]),
    )
    // Self replacement: one Replaces step with TargetIsSelf and NO ReplacedBy step.
    let sc = plan.rule(name("self-check")).unwrap()
    s.expect(sc.active()).to_equal(true)
    s
    .expect(sc.steps()[1].changes)
    .to_equal(
      ReadOnlyArray::from_array([
        @packs.StepChange(
          change=Replaces(name("self-check")),
          source=RuleDefinition(source="design/misc.yaml"),
          result=NotApplied(TargetIsSelf),
        ),
      ]),
    )
  })
}

///|
test "LIB-1: refused weights at lower layer for zero-weight root rule and bundle pack rule" {
  let root_pack = pack_source(
    "rules/root.yaml", "pack: root\nrules:\n  - name: unscored-rule\n    section: A\n",
  )
  let bundle_pack = pack_source(
    "design/b.yaml", "pack: b\nrules:\n  - name: bundle-weighted\n    weight: 5\n    section: B\n",
  )
  let plan = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[root_pack]),
    [
      @packs.Layer::bundle(design(), sources=[bundle_pack], weights=[
        (name("unscored-rule"), points("4")),
      ]),
    ],
  )
  @expect.expect_all(s => {
    let unscored = plan.rule(name("unscored-rule")).unwrap()
    s.expect(unscored.weight).to_equal(@knowledge.Points::zero())
    s
    .expect(unscored.steps()[1].changes)
    .to_equal(
      ReadOnlyArray::from_array([
        @packs.StepChange(
          change=SetWeight(points("4")),
          source=Setting(
            file="design:/index.md",
            key="x-mission-control.weight",
          ),
          result=Refused(NoWeightAtRoot),
        ),
      ]),
    )
    let bw = plan.rule(name("bundle-weighted")).unwrap()
    s.expect(bw.default_weight).to_equal(points("5"))
    s.expect(bw.weight).to_equal(@knowledge.Points::zero())
    s
    .expect(bw.steps()[1].changes)
    .to_equal(
      ReadOnlyArray::from_array([
        @packs.StepChange(
          change=SetWeight(points("5")),
          source=RuleDefinition(source="design/b.yaml"),
          result=Refused(NoWeightAtRoot),
        ),
      ]),
    )
  })
}

///|
test "LIB-1: merge_rules exposes all six merge rules, refuses weights, and records counted facts" {
  let bundle_repl = pack_source(
    "design/r.yaml", "pack: r\nrules:\n  - name: custom-refused\n    replaces: rule-override-refused\n    section: A\n",
  )
  let plan = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(
      weights=[(@packs.rule_rego_classifier_failed(), points("5"))],
      severities=[(@packs.rule_override_refused(), Error)],
      provenance=[
        (
          "kb.weight.rego-classifier-failed",
          Setting(file="mission-control.toml", key="kb.weight"),
        ),
        (
          "kb.severity.rule-override-refused",
          Setting(file="mission-control.toml", key="kb.severity"),
        ),
      ],
    ),
    [
      @packs.Layer::bundle(
        design(),
        sources=[bundle_repl],
        severities=[(@packs.rule_disabled(), Error)],
        weights=[(@packs.rule_pack_invalid(), points("3"))],
        disabled=[@packs.rule_override_refused()],
      ),
    ],
  )
  let merge_rules = plan.merge_rules()
  @expect.expect_all(s => {
    // RulePlan::rules() does NOT contain the 6 merge rules.
    s
    .expect(plan.rules().iter().any(r => @packs.is_merge_rule(r.name)))
    .to_equal(false)
    // RulePlan::merge_rules() has the 6 merge rules in merge order.
    s
    .expect(merge_rules.iter().map(r => r.name).collect())
    .to_equal([
      @packs.rule_override_refused(),
      @packs.rule_disabled(),
      @packs.rule_pack_invalid(),
      @packs.rule_rego_classifier_failed(),
      @packs.rule_extension_unavailable(),
      @packs.rule_extension_stopped(),
    ])
    // CountedFacts of merge rules.
    s.expect(merge_rules[4].counted()).to_equal(MergeDecisions)
    s.expect(merge_rules[5].counted()).to_equal(MergeDecisions)
    s.expect(merge_rules[0].counted()).to_equal(MergeDecisions)
    s.expect(merge_rules[1].counted()).to_equal(MergeDecisions)
    s.expect(merge_rules[2].counted()).to_equal(MergeDecisions)
    s.expect(merge_rules[3].counted()).to_equal(ClassifierProblems)
    // rego-classifier-failed weight 5 at policy root refused with MergeRuleTakesNoPoints, weight stays 0.
    let rego_fail = merge_rules[3]
    s.expect(rego_fail.weight).to_equal(@knowledge.Points::zero())
    s.expect(rego_fail.weight_layer).to_equal(None)
    s
    .expect(rego_fail.steps()[0].changes)
    .to_equal(
      ReadOnlyArray::from_array([
        @packs.StepChange(
          change=SetWeight(points("5")),
          source=Setting(file="mission-control.toml", key="kb.weight"),
          result=Refused(MergeRuleTakesNoPoints),
        ),
      ]),
    )
    // Lower-layer changes on merge rules are refused.
    s.expect(merge_rules[0].severity).to_equal(@knowledge.Severity::Error)
    s
    .expect(merge_rules[0].steps()[1].changes)
    .to_equal(
      ReadOnlyArray::from_array([
        @packs.StepChange(
          change=ReplacedBy(name("custom-refused")),
          source=RuleDefinition(source="design/r.yaml"),
          result=Refused(RuleOfTheMerge),
        ),
        @packs.StepChange(
          change=TurnOff,
          source=Setting(
            file="design:/index.md",
            key="x-mission-control.disable",
          ),
          result=Refused(RuleOfTheMerge),
        ),
      ]),
    )
    s
    .expect(merge_rules[1].steps()[1].changes)
    .to_equal(
      ReadOnlyArray::from_array([
        @packs.StepChange(
          change=SetSeverity(Error),
          source=Setting(
            file="design:/index.md",
            key="x-mission-control.severity",
          ),
          result=Refused(RuleOfTheMerge),
        ),
      ]),
    )
    s.expect(merge_rules[2].weight).to_equal(@knowledge.Points::zero())
    s
    .expect(merge_rules[2].steps()[1].changes)
    .to_equal(
      ReadOnlyArray::from_array([
        @packs.StepChange(
          change=SetWeight(points("3")),
          source=Setting(
            file="design:/index.md",
            key="x-mission-control.weight",
          ),
          result=Refused(MergeRuleTakesNoPoints),
        ),
      ]),
    )
  })
}

///|
test "LIB-1: merge problems record duplicate definitions and unknown rule settings" {
  let decisions = pack_source(
    "rules/decisions.yaml", "pack: decisions\nrules:\n  - name: decision-needs-owner\n    section: Owner\n",
  )
  let team_design = pack_source(
    "rules/team-design.yaml", "pack: team-design\nrules:\n  - name: decision-needs-owner\n    section: Owner\n",
  )
  let plan = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[decisions]),
    [
      @packs.Layer::bundle(design(), sources=[team_design], severities=[
        (name("no-such-rule"), Error),
      ]),
    ],
  )
  @expect.expect_all(s => {
    s.expect(plan.rules().length()).to_equal(1)
    s
    .expect(plan.rule(name("decision-needs-owner")).unwrap().source)
    .to_equal("rules/decisions.yaml")
    s
    .expect(plan.problems())
    .to_equal(
      ReadOnlyArray::from_array([
        @packs.MergeProblem::DuplicateDefinition(
          rule=name("decision-needs-owner"),
          source="rules/team-design.yaml",
          layer=BundleLayer(design()),
        ),
        @packs.MergeProblem::UnknownRule(
          rule=name("no-such-rule"),
          source=Setting(
            file="design:/index.md",
            key="x-mission-control.severity",
          ),
          layer=BundleLayer(design()),
        ),
      ]),
    )
  })
}

///|
test "LIB-1: two sources of lower-facts permit record both changes and EachFact" {
  let pack = pack_source(
    "rules/specs.yaml",
    (
      #|pack: specs
      #|rules:
      #|  - name: requirement-needs-scenario
      #|    trust-lower-facts: true
      #|    section: Scenarios
      #|
    ),
  )
  let plan = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(
      sources=[pack],
      trust_lower_facts=[name("requirement-needs-scenario")],
      provenance=[
        (
          "kb.trust_lower_facts.requirement-needs-scenario",
          Setting(file="mission-control.toml", key="kb.trust_lower_facts"),
        ),
      ],
    ),
    [],
  )
  let rule = plan.rule(name("requirement-needs-scenario")).unwrap()
  @expect.expect_all(s => {
    s.expect(rule.counted()).to_equal(EachFact)
    s
    .expect(rule.steps()[0].changes)
    .to_equal(
      ReadOnlyArray::from_array([
        @packs.StepChange(
          change=PermitLowerFacts,
          source=RuleDefinition(source="rules/specs.yaml"),
          result=Applied,
        ),
        @packs.StepChange(
          change=PermitLowerFacts,
          source=Setting(
            file="mission-control.toml",
            key="kb.trust_lower_facts",
          ),
          result=Applied,
        ),
      ]),
    )
  })
}

///|
test "LIB-2: pack selector and check text use canonical YAML flow form and match across spellings" {
  let pack_a = pack_source(
    "rules/a.yaml",
    (
      #|pack: a
      #|rules:
      #|  - name: rule-a
      #|    select: { part: { name: Main, type: Requirement }, owner: platform, type: Requirements Specification }
      #|    parts: { max: 3, min: 0, of: { role: trigger, type: Scenario } }
      #|  - name: rule-spec-example
      #|    select: { part: { type: Requirement }, type: Requirements Specification }
      #|    parts: { of: { type: Scenario }, min: 0, max: 3 }
      #|
    ),
  )
  let pack_b = pack_source(
    "rules/b.yaml",
    (
      #|pack: b
      #|rules:
      #|  - name: rule-b
      #|    select:
      #|      type: Requirements Specification
      #|      owner: platform
      #|      part:
      #|        type: Requirement
      #|        name: Main
      #|    parts:
      #|      of:
      #|        type: Scenario
      #|        role: trigger
      #|      min: 0
      #|      max: 3
      #|
    ),
  )
  let plan = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[pack_a, pack_b]),
    [],
  )
  let ra = plan.rule(name("rule-a")).unwrap()
  let rb = plan.rule(name("rule-b")).unwrap()
  let ex = plan.rule(name("rule-spec-example")).unwrap()
  @expect.expect_all(s => {
    s
    .expect(ex.selector_text())
    .to_equal(
      Some("{ type: Requirements Specification, part: { type: Requirement } }"),
    )
    s
    .expect(ex.check_text())
    .to_equal("parts: { of: { type: Scenario }, min: 0, max: 3 }")
    s
    .expect(ra.selector_text())
    .to_equal(
      Some(
        "{ type: Requirements Specification, owner: platform, part: { type: Requirement, name: Main } }",
      ),
    )
    s.expect(ra.selector_text()).to_equal(rb.selector_text())
    s
    .expect(ra.check_text())
    .to_equal(
      "parts: { of: { type: Scenario, role: trigger }, min: 0, max: 3 }",
    )
    s.expect(ra.check_text()).to_equal(rb.check_text())
  })
}

///|
test "LIB-2: check text for all pack check kinds and non-pack rules (profile, builtin, rego, merge)" {
  let all_checks = pack_source(
    "rules/all.yaml",
    (
      #|pack: all
      #|rules:
      #|  - name: chk-require
      #|    require: { fields: [owner, reviewer] }
      #|  - name: chk-oneof
      #|    field: status
      #|    one-of: [draft, stable]
      #|  - name: chk-links
      #|    links: { to: { status: stable, type: Decision }, min: 1 }
      #|  - name: chk-links-max
      #|    links: { to: { type: Decision }, min: 1, max: 2 }
      #|  - name: chk-unique
      #|    unique: title
      #|  - name: chk-section
      #|    section: "Context: Overview"
      #|  - name: chk-rego
      #|    rego:
      #|      module: |
      #|        package p
      #|        deny contains "bad" if { false }
      #|      rule: deny
      #|      budget: 50000
      #|
    ),
  )
  let review_rego = rego_source(
    "policies/review.rego",
    (
      #|package review
      #|
      #|# METADATA
      #|# custom:
      #|#   okf:
      #|#     rule: review-open-question
      #|#     severity: warn
      #|open_question contains "open question" if { false }
      #|
    ),
  )
  let prof : &@knowledge.Profile = SampleProfile::{
    profile_name: "openspec",
    rule_names: ["openspec-requirement-no-shall"],
  }
  let plan = @packs.RulePlan::merge(
    [@knowledge.advisory()],
    @packs.PolicyLayer(sources=[ProfileSource(prof), all_checks, review_rego]),
    [],
  )
  @expect.expect_all(s => {
    s
    .expect(plan.rule(name("chk-require")).unwrap().selector_text())
    .to_equal(Some("{}"))
    s
    .expect(plan.rule(name("chk-require")).unwrap().check_text())
    .to_equal("require: { fields: [owner, reviewer] }")
    s
    .expect(plan.rule(name("chk-oneof")).unwrap().check_text())
    .to_equal("field: status, one-of: [draft, stable]")
    s
    .expect(plan.rule(name("chk-links")).unwrap().check_text())
    .to_equal("links: { to: { type: Decision, status: stable }, min: 1 }")
    s
    .expect(plan.rule(name("chk-links-max")).unwrap().check_text())
    .to_equal("links: { to: { type: Decision }, min: 1, max: 2 }")
    s
    .expect(plan.rule(name("chk-unique")).unwrap().check_text())
    .to_equal("unique: title")
    s
    .expect(plan.rule(name("chk-section")).unwrap().check_text())
    .to_equal("section: \"Context: Overview\"")
    s
    .expect(plan.rule(name("chk-rego")).unwrap().check_text())
    .to_equal("rego: { rule: deny, budget: 50000 }")
    // Standalone Rego policy
    let rego_r = plan.rule(name("review-open-question")).unwrap()
    s.expect(rego_r.selector_text()).to_equal(None)
    s
    .expect(rego_r.check_text())
    .to_equal("Rego rule open_question of policies/review.rego")
    // Profile rule
    let prof_r = plan.rule(name("openspec-requirement-no-shall")).unwrap()
    s.expect(prof_r.selector_text()).to_equal(None)
    s
    .expect(prof_r.check_text())
    .to_equal("Check in the code of the profile openspec")
    // Built-in rule set rule
    let builtin_r = plan.rule(name("link-broken")).unwrap()
    s.expect(builtin_r.selector_text()).to_equal(None)
    s
    .expect(builtin_r.check_text())
    .to_equal("Check in the code of okf-advisory")
    // Merge rule
    let merge_r = plan.merge_rules()[0]
    s.expect(merge_r.selector_text()).to_equal(None)
    s.expect(merge_r.check_text()).to_equal("Check in the code of merge")
  })
}

///|
test "LIB-2 yaml_flow_scalar escapes control characters and DEL" {
  let pack_yaml =
    #|pack: ctrl-escape
    #|rules:
    #|  - name: ctrl-heading
    #|    select: { type: Note }
    #|    section: "Title\x1bEnd\x7f"
  let pack = @packs.PackLoad::read(
    @packs.PackOrigin("rules/ctrl.yaml"),
    pack_yaml,
  )
  let plan = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[PackSource(pack)]),
    [],
  )
  let rule = plan.rule(name("ctrl-heading")).unwrap()
  assert_eq(rule.check_text(), "section: \"Title\\x1bEnd\\x7f\"")
}

///|
test "rule scope checks both sides of replacement and refuses inherited changes" {
  let (settings, problems) = @packs.KbSettings::of_json({
    "scope": {
      "decision-needs-owner": { "targets": ["tree:kb/design"] },
      "local-owner": { "targets": ["tree:kb/notes"] },
    },
    "exclude": ["path:**/generated/**"],
  })
  assert_eq(problems, [])
  let (own, _) = @packs.KbSettings::of_json(
    { "scope": { "decision-needs-owner": { "targets": [] } } },
    scope=BundleScope,
  )
  let policy = @packs.PolicyLayer(
    sources=[pack_source("house.yaml", house)],
    scopes=settings.scopes,
  )
  let plan = @packs.RulePlan::merge([], policy, [
    @packs.Layer::bundle(@okf.BundleLabel("kb"), scopes=own.scopes),
  ])
  let rule = plan.rule(name("decision-needs-owner")).unwrap()
  assert_true(rule.includes("kb/design/a.md", Some("kb"), Concept))
  assert_false(rule.includes("kb/design/generated/a.md", Some("kb"), Concept))
  assert_true(rule.scope_history.iter().any(d => d.outcome is Refused))
  let replacement =
    #|pack: local
    #|rules:
    #|  - name: local-owner
    #|    replaces: decision-needs-owner
    #|    severity: error
    #|    select: { type: Decision }
    #|    require: { fields: [owner] }
  let plan = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(
      sources=[pack_source("house.yaml", house)],
      scopes=settings.scopes,
      overridable=[name("decision-needs-owner")],
    ),
    [
      @packs.Layer::bundle(@okf.BundleLabel("kb"), sources=[
        pack_source("local.yaml", replacement),
      ]),
    ],
  )
  let successor = plan.rule(name("local-owner")).unwrap()
  assert_true(successor.active())
  for path in ["kb/design/a.md", "kb/notes/a.md"] {
    assert_false(successor.includes(path, Some("kb"), Concept))
  }
}

///|
test "invalid selectors cannot leave a partial rule scope" {
  let (settings, problems) = @packs.KbSettings::of_json({
    "scope": {
      "stray-markdown": { "targets": ["tree:../outside"], "exclude": [] },
    },
  })
  assert_eq(problems.length(), 1)
  assert_eq(settings.scopes.length(), 0)
}
