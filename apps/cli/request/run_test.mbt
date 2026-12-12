///|
test "parse run start with policy flags and parent binding" {
  let req = @request.Request::parse(Run(Start), [
    "--workflow", "standard-flow", "--stage", "propose", "--level", "change", "--branch",
    "feat/live-runs", "--parent", "lr-wave-a", "--exclude-model", "*-preview*", "--allow-model",
    "provider:claude", "--default-model", "claude/claude-sonnet-4.6", "--format",
    "jsonl",
  ])
  guard req is RunStart(r) else { fail("expected RunStart") }
  assert_eq(r.workflow.to_string(), "standard-flow")
  assert_eq(r.stage.to_string(), "propose")
  assert_eq(r.level, Change)
  assert_eq(r.branch.map(b => b.to_string()), Some("feat/live-runs"))
  assert_eq(r.parent.map(p => p.to_string()), Some("lr-wave-a"))
  assert_eq(r.instance.format, Jsonl)
  guard r.policy is Some(pol) else { fail("expected policy") }
  assert_eq(
    pol.default_model.map(m => m.to_string()),
    Some("claude/claude-sonnet-4.6"),
  )
  assert_eq(pol.allow.length(), 1)
  assert_eq(pol.allow[0].provider(), Some("claude"))
  assert_eq(pol.exclude.length(), 1)
  assert_eq(pol.exclude[0].id(), Some("*-preview*"))
}

///|
test "parse run start sub-workflow with parent-stage and YAML policy" {
  let req = @request.Request::parse(Run(Start), [
    "payments", "--workflow", "standard-flow", "--stage", "propose", "--level", "sub-workflow",
    "--parent", "lr-campaign-1", "--parent-stage", "deliver", "--policy-yaml", "exclude:\n  - id: \"*-preview*\"\n",
  ])
  guard req is RunStart(r) else { fail("expected RunStart") }
  assert_eq(r.project, Some("payments"))
  assert_eq(r.level, SubWorkflow)
  assert_eq(r.parent_stage.map(s => s.to_string()), Some("deliver"))
  guard r.policy is Some(pol) else { fail("expected policy") }
  assert_eq(pol.exclude.length(), 1)
}

///|
test "parse run advance stage with gate, resolve-block, complete, and conflict" {
  let r1 = @request.Request::parse(Run(Advance), [
    "lr-campaign-1", "--stage", "deliver", "--gate-satisfied", "ready", "--expected-version",
    "2",
  ])
  guard r1 is RunAdvance(a1) else { fail("expected RunAdvance") }
  assert_eq(a1.run_id.to_string(), "lr-campaign-1")
  assert_eq(a1.expected_version, Some(2L))
  guard a1.action is AdvanceStage(stage~, gate_satisfied=Some(g), ..) else {
    fail("expected AdvanceStage")
  }
  assert_eq(stage.to_string(), "deliver")
  assert_eq(g.to_string(), "ready")

  let r2 = @request.Request::parse(Run(Advance), [
    "lr-change-3", "--resolve-block", "blk-1", "--resolution", "Made codex/gpt-5.4 available",
  ])
  guard r2 is RunAdvance(a2) else { fail("expected RunAdvance") }
  guard a2.action is ResolveBlockedAction(action_item_id~, resolution~) else {
    fail("expected ResolveBlockedAction")
  }
  assert_eq(action_item_id.to_string(), "blk-1")
  assert_eq(resolution, "Made codex/gpt-5.4 available")

  let conflict_ok = try {
    ignore(
      @request.Request::parse(Run(Advance), [
        "lr-1", "--stage", "implement", "--complete",
      ]),
    )
    false
  } catch {
    Conflict(_, _) => true
    _ => false
  }
  assert_true(conflict_ok)
}

///|
test "parse run record-step accepts only step/candidate context and rejects client resolution flags" {
  let req = @request.Request::parse(Run(RecordStep), [
    "lr-change-3", "--stage", "propose", "--step", "design", "--actor", "role:architect",
    "--available-model", "claude/claude-sonnet-4.6", "--outcome", "succeeded",
  ])
  guard req is RunRecordStep(r) else { fail("expected RunRecordStep") }
  assert_eq(r.run_id.to_string(), "lr-change-3")
  assert_eq(r.stage.to_string(), "propose")
  assert_eq(r.step.to_string(), "design")
  assert_eq(r.actor.map(a => a.to_string()), Some("role:architect"))
  assert_eq(r.outcome, Succeeded)
  guard r.available_models is Some(avail) else { fail("expected available") }
  assert_eq(avail.length(), 1)
  assert_eq(avail[0].to_string(), "claude/claude-sonnet-4.6")

  let rejected_model = try {
    ignore(
      @request.Request::parse(Run(RecordStep), [
        "lr-change-3", "--stage", "propose", "--step", "design", "--resolved-model",
        "claude/claude-sonnet-4.6",
      ]),
    )
    false
  } catch {
    UnknownOption("--resolved-model") => true
    _ => false
  }
  assert_true(rejected_model)
}

///|
test "parse run show and run audit" {
  guard @request.Request::parse(Run(Show), ["lr-1", "payments"]) is RunShow(s) else {
    fail("expected RunShow")
  }
  assert_eq(s.run_id.to_string(), "lr-1")
  assert_eq(s.project, Some("payments"))

  guard @request.Request::parse(Run(Audit), ["lr-1", "--format", "jsonl"])
    is RunAudit(a) else {
    fail("expected RunAudit")
  }
  assert_eq(a.run_id.to_string(), "lr-1")
  assert_eq(a.instance.format, Jsonl)
}
