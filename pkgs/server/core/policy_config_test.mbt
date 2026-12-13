// Unit tests for layered `[policy.baseline]`, `[[policy.activities]]`, and
// `[work]` decoding in `pkgs/server/core/policy_config.mbt`.

///|
test "parse_workspace_policy_config defaults and reads [policy.baseline] and [[policy.activities]] with local override" {
  let empty_cfg = @core.parse_workspace_policy_config([])
  assert_eq(empty_cfg.problems, [])
  assert_eq(empty_cfg.baseline.scheme.to_string(), "default")
  assert_eq(empty_cfg.baseline.minimum, SeparateActors)
  assert_eq(empty_cfg.baseline.requires_classification, false)
  assert_eq(empty_cfg.activities, [])

  let shared_toml =
    #|[policy.baseline]
    #|scheme = "org-impact-v1"
    #|minimum_assurance = "independent-review"
    #|requires_classification = true
    #|mandatory_conditions = ["quorum", "prohibit:self-merge"]
    #|
    #|[[policy.activities]]
    #|activity = "release-promotion"
    #|minimum_assurance = 3
    #|mandatory_conditions = ["require:security-sign-off"]
    #|
  let local_toml =
    #|[policy.baseline]
    #|minimum_assurance = "independent-human-approval"
    #|
  let loaded = @core.parse_workspace_policy_config([
    ("mission-control.toml", shared_toml),
    ("mission-control.local.toml", local_toml),
  ])
  assert_eq(loaded.problems, [])
  assert_eq(loaded.baseline.scheme.to_string(), "org-impact-v1")
  assert_eq(loaded.baseline.minimum, IndependentHumanApproval)
  assert_eq(loaded.baseline.requires_classification, true)
  assert_eq(loaded.baseline.obligations.length(), 2)
  assert_eq(loaded.activities.length(), 1)
  assert_eq(
    loaded.activities[0].authority,
    WorkflowAuthority("release-promotion"),
  )
  assert_eq(loaded.activities[0].minimum, IndependentHumanApproval)
  assert_eq(loaded.activities[0].selector.activity, Some("release-promotion"))
}

///|
test "parse_workspace_work_config defaults opt-in off and layers mission-control.local.toml" {
  let defaults = @core.parse_workspace_work_config([])
  assert_eq(defaults.problems, [])
  assert_false(defaults.github_assignments)
  assert_eq(defaults.jira_fixture, None)
  assert_eq(defaults.actor, None)
  assert_false(defaults.has_configured_sources())

  let layered = @core.parse_workspace_work_config([
    (
      "mission-control.toml", "[work]\ngithub_assignments = false\njira_fixture = \"fixtures/jira.json\"\n",
    ),
    (
      "mission-control.local.toml", "[work]\ngithub_assignments = true\nactor = \"ada\"\n",
    ),
  ])
  assert_eq(layered.problems, [])
  assert_true(layered.github_assignments)
  assert_eq(layered.jira_fixture, Some("fixtures/jira.json"))
  assert_eq(layered.actor, Some("ada"))
  assert_true(layered.has_configured_sources())
}
