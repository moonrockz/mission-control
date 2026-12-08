///|
test "policy_path_contained_in rejects empty paths and unresolved parent segments" {
  @expect.expect_all(s => {
    s.expect(@packs.policy_path_contained_in("/ws/a.yaml", "/ws")).to_be_true()
    s
    .expect(@packs.policy_path_contained_in("/ws/../etc/passwd", "/ws"))
    .to_be_false()
    s
    .expect(@packs.policy_path_contained_in("/ws/a.yaml", "/ws/.."))
    .to_be_false()
    s.expect(@packs.policy_path_contained_in("/etc/passwd", "")).to_be_false()
    s.expect(@packs.policy_path_contained_in("", "/ws")).to_be_false()
    s.expect(@packs.policy_path_contained_in("", "")).to_be_false()
  })
}

///|
test "KbSettings::from_command_line uses uniform kb.* provenance keys" {
  let r = @okf.RuleName("decision-needs-owner")
  let w = @okf.Points("8")
  let cli = @packs.KbSettings::from_command_line(
    uses=[Builtin(OpenSpec)],
    severities=[(r, Error)],
    weights=[(r, w)],
    disabled=[r],
  )
  @expect.expect_all(s => {
    s
    .expect(cli.origin_of("kb.use"))
    .to_equal(Some(CommandLineOption(option="--use")))
    s
    .expect(cli.origin_of("kb.severity.decision-needs-owner"))
    .to_equal(Some(CommandLineOption(option="--severity")))
    s
    .expect(cli.origin_of("kb.weight.decision-needs-owner"))
    .to_equal(Some(CommandLineOption(option="--weight")))
    s
    .expect(cli.origin_of("kb.disable.decision-needs-owner"))
    .to_equal(Some(CommandLineOption(option="--skip")))
  })
}

///|
priv struct WeightedTestProfile {}

///|
impl @okf.Profile for WeightedTestProfile with fn name(_self) {
  "weighted-builtin"
}

///|
impl @okf.Profile for WeightedTestProfile with fn rule_sets(_self) {
  let name = @okf.RuleName("weighted-profile-rule") catch { _ => panic() }
  let w = @okf.Points("12") catch { _ => panic() }
  let rule = @okf.Rule::Rule(name, Warning, _ => []).with_weight(w)
  [@okf.RuleSet("weighted-builtin", [rule])]
}

///|
test "lower-layer ProfileSource with default weights emits no rule-override-refused and keeps weight zero" {
  let profile : &@okf.Profile = WeightedTestProfile::{ }
  let label = @okf.BundleLabel("docs")
  let bundle_layer = @packs.Layer::bundle(label, sources=[
    ProfileSource(profile),
  ])
  let cli_layer = @packs.Layer::command_line(sources=[ProfileSource(profile)])
  let plan_bundle = @packs.RulePlan::merge([], @packs.PolicyLayer(), [
    bundle_layer,
  ])
  let plan_cli = @packs.RulePlan::merge([], @packs.PolicyLayer(), [cli_layer])
  @expect.expect_all(s => {
    s.expect(plan_bundle.issues().length()).to_equal(0)
    s.expect(plan_bundle.scoring_rules().length()).to_equal(0)
    s.expect(plan_cli.issues().length()).to_equal(0)
    s.expect(plan_cli.scoring_rules().length()).to_equal(0)
  })
}
