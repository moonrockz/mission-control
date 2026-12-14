///|
fn decision_sample_input_json(
  approvals_complete~ : Bool = true,
  pending_count~ : Int32 = 0,
  required_count~ : Int32 = 0,
  actionable_dry~ : Int32 = 0,
) -> String {
  let obj : Json = {
    "scored": true,
    "score": 95,
    "lowest_member_score": 95,
    "member_count": 1,
    "error_findings": 0,
    "rule_problems": 0,
    "min_scorecard": 85,
    "stage": "implement",
    "artifact_count": 2,
    "tasks_completed": 2,
    "tasks_total": 2,
    "audit_findings": 0,
    "require_security_gate": false,
    "reviews": {
      "configured": required_count > 0,
      "problem_count": 0,
      "required_count": required_count,
      "satisfied_count": if approvals_complete {
        required_count
      } else {
        0
      },
      "pending_count": pending_count,
      "blocked_count": 0,
      "approvals_complete": approvals_complete,
      "effective_tier": if required_count > 0 {
        2
      } else {
        0
      },
      "missing_approvals": if approvals_complete {
        []
      } else {
        ["rev-1"]
      },
    },
    "dry": {
      "present": actionable_dry > 0,
      "change_score": if actionable_dry > 0 {
        90
      } else {
        100
      },
      "score_complete": true,
      "coverage": "partial",
      "finding_count": actionable_dry,
      "actionable_finding_count": actionable_dry,
      "max_match_confidence": if actionable_dry > 0 {
        80
      } else {
        0
      },
      "max_reuse_confidence": if actionable_dry > 0 {
        92
      } else {
        0
      },
      "missing_count": 0,
      "advisory_only": true,
    },
  }
  obj.stringify()
}

///|
async test "decision evaluate --workspace never reads stdin and matches CLI replay parity" {
  let proj = project("demo-12345678", "/code/demo")
  let ws_id = wid("demo-12345678")
  let input_val = try! @rego_value.Value::from_json_string(
    decision_sample_input_json(
      approvals_complete=false,
      pending_count=1,
      required_count=1,
    ),
  )
  let evidence = match @core.evaluate_decision_replay(input_val) {
    Ok(ev) => ev
    Err(err) => fail(err)
  }
  let report : @app.WorkspaceDecisionReport = {
    workspace: ws_id,
    configured_dry: true,
    configured_reviews: true,
    dry_report: None,
    items: [
      {
        item_id: "urn:mc:intent:item-1",
        slug: "billing-fee",
        title: "Billing fee",
        stage: "implement",
        replay: evidence,
      },
    ],
    workspace_replay: evidence,
    problems: [],
  }
  let fake = launcher(projects=[proj], decision_report=report)
  let stdin_called = Ref(false)
  let host : @command.Host = {
    ..fake.host(working_dir="/code/demo"),
    read_stdin: fn() {
      stdin_called.val = true
      abort("read_stdin must NEVER be called for --workspace")
    },
  }
  let eval_out = @command.execute(
    [
      "decision", "evaluate", "--workspace", "/code/demo", "--item", "billing-fee",
      "--format", "jsonl",
    ],
    host,
  )
  assert_false(stdin_called.val)
  assert_eq(eval_out.exit, @command.ExitCode::success())
  let lines = stdout_lines(eval_out)
  assert_eq(lines.length(), 1)
  let parsed = @output.Line::parse(lines[0])
  assert_eq(parsed.version().to_string(), "0.1.0")
  guard parsed.record() is DecisionReplay(rec) else {
    fail("expected decision.replay record")
  }
  assert_eq(rec.item_slug, Some("billing-fee"))
  assert_eq(rec.verification, Verified)
  assert_eq(rec.evidence.input_digest, evidence.input_digest)
  assert_eq(rec.evidence.policy_digest, evidence.policy_digest)
  assert_false(rec.evidence.allow)

  // Pipe the server's recorded JSONL line directly into `decision replay` -> Verified (exit 0).
  let replay_host = tool_test_host(fake, stdin_text=lines[0])
  let replay_out = @command.execute(
    ["decision", "replay", "--format", "jsonl"],
    replay_host,
  )
  assert_eq(replay_out.exit, @command.ExitCode::success())
  let rlines = stdout_lines(replay_out)
  assert_eq(rlines.length(), 1)
  guard @output.Line::parse(rlines[0]).record() is DecisionReplay(rrec) else {
    fail("expected decision.replay record from replay")
  }
  assert_eq(rrec.verification, Verified)
  assert_eq(rrec.evidence.input_digest, evidence.input_digest)
}

///|
async test "decision evaluate rejects --workspace with --stdin with usage exit code 2" {
  let fake = launcher()
  let host = tool_test_host(fake)
  let out = @command.execute(
    ["decision", "evaluate", "--workspace", "/code/demo", "--stdin"],
    host,
  )
  assert_eq(out.exit, @command.ExitCode::usage())
}

///|
async test "decision replay detects VerdictDrift, InputDigestMismatch, and PolicyVersionMismatch with exit code 1" {
  let fake = launcher()
  let eval_host = tool_test_host(
    fake,
    stdin_text=decision_sample_input_json(actionable_dry=1),
  )
  let eval_out = @command.execute(
    ["decision", "evaluate", "--stdin", "--format", "jsonl"],
    eval_host,
  )
  assert_eq(eval_out.exit, @command.ExitCode::success())
  let raw_line = stdout_lines(eval_out)[0]
  guard @output.Line::parse(raw_line).record() is DecisionReplay(orig) else {
    fail("expected decision.replay record")
  }
  assert_true(orig.evidence.allow)

  // 1. Edited verdict (`allow` flipped) -> VerdictDrift, exit 1.
  let tampered_verdict = @output.Line::Line(
    DecisionReplay({ ..orig, evidence: { ..orig.evidence, allow: false, }, }),
  ).to_text()
  let drift_out = @command.execute(
    ["decision", "replay", "--format", "jsonl"],
    tool_test_host(fake, stdin_text=tampered_verdict),
  )
  assert_eq(drift_out.exit, @command.ExitCode::failure())
  guard @output.Line::parse(stdout_lines(drift_out)[0]).record()
    is DecisionReplay(drec) else {
    fail("expected decision.replay")
  }
  assert_true(drec.verification is VerdictDrift(..))

  // 2. Altered canonical_input_json -> InputDigestMismatch, exit 1.
  let tampered_input = @output.Line::Line(
    DecisionReplay({
      ..orig,
      evidence: { ..orig.evidence, canonical_input_json: "{\"score\":1}", },
    }),
  ).to_text()
  let digest_out = @command.execute(
    ["decision", "replay", "--format", "jsonl"],
    tool_test_host(fake, stdin_text=tampered_input),
  )
  assert_eq(digest_out.exit, @command.ExitCode::failure())
  guard @output.Line::parse(stdout_lines(digest_out)[0]).record()
    is DecisionReplay(irec) else {
    fail("expected decision.replay")
  }
  assert_true(irec.verification is InputDigestMismatch(..))

  // 3. Replaying against a different --policy file -> PolicyVersionMismatch, exit 1.
  let alt_policy = @core.default_decision_policy_text() +
    "\n# custom revision\n"
  let store = @memory.MemoryStore()
  store.put(try! @okf.StorePath("code/demo/alt.rego"), alt_policy)
  let pol_host : @command.Host = {
    ..tool_test_host(fake, stdin_text=raw_line),
    store,
  }
  let pol_out = @command.execute(
    ["decision", "replay", "--policy", "alt.rego", "--format", "jsonl"],
    pol_host,
  )
  assert_eq(pol_out.exit, @command.ExitCode::failure())
  guard @output.Line::parse(stdout_lines(pol_out)[0]).record()
    is DecisionReplay(prec) else {
    fail("expected decision.replay")
  }
  assert_true(prec.verification is PolicyVersionMismatch(..))

  // 4. Multi-line JSONL replay: two valid records exit 0; one valid + one drifted check detail exits 1.
  let two_valid = raw_line + "\n" + raw_line + "\n"
  let multi_ok = @command.execute(
    ["decision", "replay", "--format", "jsonl"],
    tool_test_host(fake, stdin_text=two_valid),
  )
  assert_eq(multi_ok.exit, @command.ExitCode::success())
  assert_eq(stdout_lines(multi_ok).length(), 2)

  let orig_chk = orig.evidence.mandatory_checks[0]
  let altered_checks = orig.evidence.mandatory_checks.iter().collect()
  altered_checks[0] = { ..orig_chk, detail: "Altered detail text.", }
  let tampered_detail = @output.Line::Line(
    DecisionReplay({
      ..orig,
      evidence: {
        ..orig.evidence,
        mandatory_checks: ReadOnlyArray::from_array(altered_checks),
      },
    }),
  ).to_text()
  let mixed_stream = raw_line + "\n" + tampered_detail + "\n"
  let multi_drift = @command.execute(
    ["decision", "replay", "--format", "jsonl"],
    tool_test_host(fake, stdin_text=mixed_stream),
  )
  assert_eq(multi_drift.exit, @command.ExitCode::failure())
  assert_eq(stdout_lines(multi_drift).length(), 2)
  guard @output.Line::parse(stdout_lines(multi_drift)[0]).record()
    is DecisionReplay(r0) else {
    fail("expected record 0")
  }
  guard @output.Line::parse(stdout_lines(multi_drift)[1]).record()
    is DecisionReplay(r1) else {
    fail("expected record 1")
  }
  assert_eq(r0.verification, Verified)
  assert_true(r1.verification is VerdictDrift(..))
}
