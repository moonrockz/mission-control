///|
async test "mission-control campaign briefing exports redaction-safe Slack JSON and Markdown" {
  let h = host(files=[
    (
      "w/campaign.yaml", "id: q4-hunt\ntitle: Q4 Hunt\nunmatched_support_reports: 75\n",
    ),
    (
      "w/items/HUNT-001.md", "---\nhunt:\n  id: HUNT-001\n  title: SECRET VULNERABILITY TITLE\n  redacted: true\n  kind: security\n  severity: CRITICAL\n  tier: CODE_VERIFIED\n  state: needs_decision\n  repo: api-core\n---\n\n## Symptom\nWithheld.\n",
    ),
    (
      "w/items/HUNT-002.md", "---\nhunt:\n  id: HUNT-002\n  title: Visible bug title\n  kind: bug\n  severity: MAJOR\n  tier: CONFIRMED\n  state: resolved\n  repo: api-core\ntriage:\n  status: verified\n  verification:\n    method: \"manual_attestation\"\n    validation_evidence: \"https://observe.example.invalid/dash/2\"\n    verified_by: \"alex\"\n    note: \"Confirmed fixed\"\n---\n\n## Symptom\nFixed.\n",
    ),
    (
      "w/items/HUNT-003.md", "---\nhunt:\n  id: HUNT-003\n  title: Superseded duplicate\n  kind: bug\n  state: superseded\n  merged_into: HUNT-002\n---\n",
    ),
  ])
  let slack_out = @command.execute(
    ["campaign", "briefing", "--format", "slack-json"],
    h,
  )
  assert_eq(slack_out.exit, @command.ExitCode::success())
  let slack_text = stdout(slack_out).join("\n")
  assert_true(slack_text.contains("Campaign Briefing · q4-hunt"))
  assert_true(slack_text.contains("HUNT-001"))
  assert_true(slack_text.contains("1 superseded excluded"))
  assert_false(slack_text.contains("SECRET VULNERABILITY TITLE"))
  assert_false(slack_text.contains("Visible bug title"))

  let md_out = @command.execute(
    ["campaign", "briefing", "--format", "markdown"],
    h,
  )
  assert_eq(md_out.exit, @command.ExitCode::success())
  let md_text = stdout(md_out).join("\n")
  assert_true(md_text.contains("# Campaign Briefing: q4-hunt"))
  assert_true(md_text.contains("**Real closures:** 1 (1 post-deploy verified)"))
  assert_false(md_text.contains("SECRET VULNERABILITY TITLE"))
}
