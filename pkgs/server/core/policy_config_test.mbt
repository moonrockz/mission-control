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

///|
test "parse_workspace_workflow_ledger_config defaults off, accepts workflow-ledger, and blocks factory-ledger" {
  let defaults = @core.parse_workspace_workflow_ledger_config([])
  assert_eq(defaults.problems, [])
  assert_false(defaults.enabled)
  assert_eq(defaults.branch, None)
  assert_false(defaults.is_configured())

  let enabled_default_branch = @core.parse_workspace_workflow_ledger_config([
    ("mission-control.toml", "[workflow_ledger]\nenabled = true\n"),
  ])
  assert_eq(enabled_default_branch.problems, [])
  assert_true(enabled_default_branch.is_configured())
  assert_eq(
    enabled_default_branch.branch.map(b => b.to_string()),
    Some("workflow-ledger"),
  )

  for
    bad_branch in [
      "factory-ledger", "Factory-Ledger", "FACTORY-LEDGER", "main", "master", "HEAD",
      "", "   ", " workflow-ledger ",
    ] {
    let bad = @core.parse_workspace_workflow_ledger_config([
      (
        "mission-control.toml",
        "[workflow_ledger]\nenabled = true\nbranch = \"\{bad_branch}\"\n",
      ),
    ])
    assert_false(bad.is_configured())
    assert_eq(bad.branch, None)
    assert_true(!bad.problems.is_empty())
  }

  let local_override = @core.parse_workspace_workflow_ledger_config([
    (
      "mission-control.toml", "[workflow_ledger]\nenabled = true\nbranch = \"workflow-ledger\"\n",
    ),
    ("mission-control.local.toml", "[workflow_ledger]\nenabled = false\n"),
  ])
  assert_eq(local_override.problems, [])
  assert_false(local_override.is_configured())
}

///|
test "parse_workspace_state_store_config defaults to __mission-control__ and fails closed on branch conflict" {
  let defaults = @core.parse_workspace_state_store_config([])
  assert_eq(defaults.problems, [])
  assert_false(defaults.is_configured())
  assert_eq(defaults.branch, None)

  let enabled_default = @core.parse_workspace_state_store_config([
    ("mission-control.toml", "[state_store]\nenabled = true\n"),
  ])
  assert_eq(enabled_default.problems, [])
  assert_true(enabled_default.is_configured())
  assert_eq(
    enabled_default.branch.map(b => b.to_string()),
    Some("__mission-control__"),
  )
  // Workflow ledger adopts [state_store] default branch when not configured separately.
  let wl_from_ss = @core.parse_workspace_workflow_ledger_config([
    ("mission-control.toml", "[state_store]\nenabled = true\n"),
  ])
  assert_eq(wl_from_ss.problems, [])
  assert_true(wl_from_ss.is_configured())
  assert_eq(
    wl_from_ss.branch.map(b => b.to_string()),
    Some("__mission-control__"),
  )

  // P2-5: default [state_store] branch + explicit [workflow_ledger] branch fails closed.
  let conflict_default = @core.parse_workspace_state_store_config([
    (
      "mission-control.toml", "[state_store]\nenabled = true\n\n[workflow_ledger]\nenabled = true\nbranch = \"workflow-ledger\"\n",
    ),
  ])
  assert_false(conflict_default.is_configured())
  assert_eq(conflict_default.branch, None)
  assert_true(
    conflict_default.problems
    .iter()
    .any(p => p.contains("ConflictingJournalBranchConfig")),
  )
  let wl_conflict = @core.parse_workspace_workflow_ledger_config([
    (
      "mission-control.toml", "[state_store]\nenabled = true\n\n[workflow_ledger]\nenabled = true\nbranch = \"workflow-ledger\"\n",
    ),
  ])
  assert_false(wl_conflict.is_configured())
  assert_true(
    wl_conflict.problems
    .iter()
    .any(p => p.contains("ConflictingJournalBranchConfig")),
  )

  // Explicit matching branches succeed cleanly.
  let aligned = @core.parse_workspace_state_store_config([
    (
      "mission-control.toml", "[state_store]\nenabled = true\nbranch = \"__mission-control__\"\n\n[workflow_ledger]\nenabled = true\nbranch = \"__mission-control__\"\n",
    ),
  ])
  assert_eq(aligned.problems, [])
  assert_true(aligned.is_configured())
  assert_eq(aligned.branch.map(b => b.to_string()), Some("__mission-control__"))
}

///|
test "parse_workspace_workflow_ledger_retention_config defaults off and parses [workflow_ledger.retention]" {
  let defaults = @core.parse_workspace_workflow_ledger_retention_config([])
  assert_eq(defaults.problems, [])
  assert_false(defaults.is_configured())
  assert_false(defaults.allow_archive)
  assert_false(defaults.allow_local_compaction)
  assert_false(defaults.allow_withdrawn_without_delivery)
  assert_eq(defaults.min_completed_age_ms, 0L)

  let valid_toml =
    #|[workflow_ledger.retention]
    #|allow_archive = true
    #|allow_local_compaction = true
    #|allow_withdrawn_without_delivery = true
    #|min_completed_age_ms = 60000
    #|scopes = ["private", "published"]
    #|detail_classes = ["summary-only", "local-attempt-detail"]
    #|
  let valid = @core.parse_workspace_workflow_ledger_retention_config([
    ("mission-control.toml", valid_toml),
  ])
  assert_eq(valid.problems, [])
  assert_true(valid.is_configured())
  assert_true(valid.allow_archive)
  assert_true(valid.allow_local_compaction)
  assert_true(valid.allow_withdrawn_without_delivery)
  assert_eq(valid.min_completed_age_ms, 60_000L)
  assert_eq(valid.allowed_scopes.length(), 2)
  assert_eq(valid.allowed_detail_classes.length(), 2)

  let invalid_toml =
    #|[workflow_ledger.retention]
    #|allow_archive = true
    #|min_completed_age_ms = -5
    #|scopes = ["bogus"]
    #|detail_classes = ["unknown-class"]
    #|
  let invalid = @core.parse_workspace_workflow_ledger_retention_config([
    ("mission-control.toml", invalid_toml),
  ])
  assert_false(invalid.is_configured())
  assert_true(invalid.problems.length() >= 3)

  let fractional_toml =
    #|[workflow_ledger.retention]
    #|allow_archive = true
    #|min_completed_age_ms = 1.5
    #|
  let fractional = @core.parse_workspace_workflow_ledger_retention_config([
    ("mission-control.toml", fractional_toml),
  ])
  assert_false(fractional.is_configured())
  assert_true(!fractional.problems.is_empty())
}
