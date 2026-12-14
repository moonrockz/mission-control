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
    // Reject bare UNC / double-slash roots and drive-relative Windows paths.
    s.expect(@packs.policy_path_contained_in("/etc/passwd", "//")).to_be_false()
    s
    .expect(@packs.policy_path_contained_in("/etc/passwd", "\\\\"))
    .to_be_false()
    s
    .expect(@packs.policy_path_contained_in("//server", "//server"))
    .to_be_false()
    s.expect(@packs.policy_path_contained_in("C:a.yaml", "C:/")).to_be_false()
    // Windows drive and UNC paths are case-insensitive across all segments.
    s
    .expect(
      @packs.policy_path_contained_in(
        "C:\\Users\\Alice\\Repo\\rules\\a.yaml", "c:\\users\\alice\\repo",
      ),
    )
    .to_be_true()
    s
    .expect(
      @packs.policy_path_contained_in(
        "C:\\Users\\Alice\\Repo2\\a.yaml", "C:\\Users\\Alice\\Repo",
      ),
    )
    .to_be_false()
    s
    .expect(
      @packs.policy_path_contained_in(
        "\\\\SERVER\\Share\\Repo\\a.yaml", "\\\\server\\share\\repo",
      ),
    )
    .to_be_true()
    s
    .expect(
      @packs.policy_path_contained_in(
        "\\\\SERVER\\Other\\Repo\\a.yaml", "\\\\server\\share",
      ),
    )
    .to_be_false()
    // POSIX paths stay case-sensitive and treat backslashes as literal filename characters.
    s.expect(@packs.policy_path_contained_in("/WS/a.yaml", "/ws")).to_be_false()
    s
    .expect(
      @packs.policy_path_contained_in(
        "/tmp/a\\b/policy.yaml",
        "/tmp/a/b",
        style=Some(Posix),
      ),
    )
    .to_be_false()
    s
    .expect(
      @packs.policy_path_contained_in("/tmp/a\\b/policy.yaml", "/tmp/a/b"),
    )
    .to_be_false()
    s
    .expect(
      @packs.policy_path_contained_in(
        "/tmp/a/b/sub\\dir/policy.yaml",
        "/tmp/a/b",
        style=Some(Posix),
      ),
    )
    .to_be_true()
  })
}

///|
test "KbSettings::from_command_line uses uniform kb.* provenance keys" {
  let r = @knowledge.RuleName("decision-needs-owner")
  let w = @knowledge.Points("8")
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
impl @knowledge.Profile for WeightedTestProfile with fn name(_self) {
  "weighted-builtin"
}

///|
impl @knowledge.Profile for WeightedTestProfile with fn rule_sets(_self) {
  let name = @knowledge.RuleName("weighted-profile-rule") catch { _ => panic() }
  let w = @knowledge.Points("12") catch { _ => panic() }
  let rule = @knowledge.Rule::Rule(name, Warning, _ => []).with_weight(w)
  [@knowledge.RuleSet("weighted-builtin", [rule])]
}

///|
test "lower-layer ProfileSource with default weights emits no rule-override-refused and keeps weight zero" {
  let profile : &@knowledge.Profile = WeightedTestProfile::{ }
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
