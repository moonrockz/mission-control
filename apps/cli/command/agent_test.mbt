///|
fn written_stdout(written : Array[@command.Out]) -> Array[String] {
  written.filter_map(l => {
    match l {
      Stdout(s) => Some(s)
      _ => None
    }
  })
}

///|
async test "agent providers emits versioned v0.1.0 JSONL records with effective_allowed_mutations" {
  let fake = launcher()
  let outcome = @command.execute(
    ["agent", "providers", "--format", "jsonl"],
    fake.host(),
  )
  assert_eq(outcome.exit.to_int(), 0)
  let lines = written_stdout(fake.written)
  assert_eq(lines.length(), 1)
  let rec = @app.decode_agent_cli_record(lines[0])
  guard rec is AgentProviderRecord(status) else {
    fail("expected AgentProviderRecord")
  }
  assert_eq(status.id, "claude")
  assert_eq(status.effective_allowed_mutations, [ReadOnly, WorkspaceWrite])
}

///|
async test "agent start streams ordered v0.1.0 JSONL events ending with agent.turn.result and supports option-shaped prompts after --" {
  let events : Array[@app.AgentSessionEvent] = [
    {
      session_id: "as-fake-1",
      sequence: 2L,
      turn_id: Some("turn-1"),
      payload: TurnSubmitted(turn_id="turn-1", prompt="-review docs"),
    },
    {
      session_id: "as-fake-1",
      sequence: 3L,
      turn_id: Some("turn-1"),
      payload: TextDelta(turn_id="turn-1", text="Looks good"),
    },
    {
      session_id: "as-fake-1",
      sequence: 4L,
      turn_id: Some("turn-1"),
      payload: TurnCompleted(
        turn_id="turn-1",
        answer="Looks good",
        structured_output=None,
        usage=None,
      ),
    },
  ]
  let fake = launcher(agent_stream_events=events)
  let outcome = @command.execute(
    [
      "agent", "start", "--provider", "claude", "--workspace", ".", "--format", "jsonl",
      "--", "-review docs",
    ],
    fake.host(),
  )
  assert_eq(outcome.exit.to_int(), 0)
  let lines = written_stdout(fake.written)
  assert_eq(lines.length(), 4)
  let decoded = @app.decode_agent_cli_turn_stream(lines[:])
  assert_eq(decoded.length(), 4)
  assert_true(decoded[3] is AgentTurnResultRecord(status=Completed, ..))
}

///|
async test "agent send maps Cancelled terminal status to exit code 130 and Failed to exit code 1" {
  let cancel_events : Array[@app.AgentSessionEvent] = [
    {
      session_id: "as-fake-1",
      sequence: 5L,
      turn_id: Some("turn-2"),
      payload: TurnCancelled(turn_id="turn-2", usage=None),
    },
  ]
  let fake_cancel = launcher(agent_stream_events=cancel_events)
  let cancel_out = @command.execute(
    ["agent", "send", "as-fake-1", "--format", "jsonl", "Continue"],
    fake_cancel.host(),
  )
  assert_eq(cancel_out.exit.to_int(), 130)
  let cancel_lines = written_stdout(fake_cancel.written)
  let cancel_decoded = @app.decode_agent_cli_turn_stream(cancel_lines[:])
  assert_true(
    cancel_decoded[cancel_decoded.length() - 1]
    is AgentTurnResultRecord(status=Cancelled, ..),
  )

  let fail_events : Array[@app.AgentSessionEvent] = [
    {
      session_id: "as-fake-1",
      sequence: 5L,
      turn_id: Some("turn-2"),
      payload: TurnFailed(turn_id="turn-2", reason="boom", usage=None),
    },
  ]
  let fake_fail = launcher(agent_stream_events=fail_events)
  let fail_out = @command.execute(
    ["agent", "send", "as-fake-1", "--format", "jsonl", "Continue"],
    fake_fail.host(),
  )
  assert_eq(fail_out.exit.to_int(), 1)
}

///|
async test "agent sessions, show, cancel, and error JSONL records work cleanly" {
  let summary : @app.AgentSessionSummaryDto = {
    session_id: "as-1",
    provider_id: "codex",
    status: Ready,
    mutation_policy: ReadOnly,
    action_id: "general",
    workspace_id: "/w",
    turn_count: 1,
    target_label: None,
    provenance: None,
    active_turn_id: None,
    external_handle: Some("ext-codex"),
    total_usage: @app.AgentUsageDto::zero(),
    last_committed_sequence: 3L,
  }
  let fake = launcher(agent_sessions=[summary])
  let sess_out = @command.execute(
    ["agent", "sessions", "--format", "jsonl"],
    fake.host(),
  )
  assert_eq(sess_out.exit.to_int(), 0)
  assert_true(
    @app.decode_agent_cli_record(written_stdout(fake.written)[0])
    is AgentSessionRecord(_),
  )

  let fake_show = launcher(agent_sessions=[summary])
  let show_out = @command.execute(["agent", "show", "as-1"], fake_show.host())
  assert_eq(show_out.exit.to_int(), 0)
  assert_true(written_stdout(fake_show.written).join("\n").contains("as-1"))

  let fake_cancel = launcher(
    failure=@command.LaunchFailure::OwnedByOtherInstance(
      instance_id="stable",
      message="Session 'as-1' is owned by running instance 'stable'.",
    ),
  )
  let cancel_err = @command.execute(
    ["agent", "cancel", "as-1", "--format", "jsonl"],
    fake_cancel.host(),
  )
  assert_eq(cancel_err.exit.to_int(), 1)
  guard @app.decode_agent_cli_record(written_stdout(fake_cancel.written)[0])
    is AgentErrorRecord(code~, message~) else {
    fail("expected AgentErrorRecord")
  }
  assert_eq(code, "owned_by_other_instance")
  assert_true(message.contains("stable"))
}

///|
async test "agent actions, authoring start flags, and agent apply typed outcomes work in text and jsonl" {
  // 1. `agent actions --format jsonl` lists all 8 built-in authoring actions.
  let fake_actions = launcher()
  let act_out = @command.execute(
    ["agent", "actions", "--format", "jsonl"],
    fake_actions.host(),
  )
  assert_eq(act_out.exit.to_int(), 0)
  let action_lines = written_stdout(fake_actions.written)
  assert_eq(action_lines.length(), 8)
  guard @app.decode_agent_cli_record(action_lines[0])
    is AgentActionRecord(first_act) else {
    fail("expected AgentActionRecord")
  }
  assert_eq(first_act.id, "general")
  guard @app.decode_agent_cli_record(action_lines[5])
    is AgentActionRecord(assist_act) else {
    fail("expected AgentActionRecord for assist-form")
  }
  assert_eq(assist_act.id, "assist-form")
  assert_eq(assist_act.display_name, "Assist form")
  assert_eq(assist_act.default_mutation_policy, ReadOnly)
  guard @app.decode_agent_cli_record(action_lines[7])
    is AgentActionRecord(repair_act) else {
    fail("expected AgentActionRecord for repair-records")
  }
  assert_eq(repair_act.id, "repair-records")
  assert_eq(repair_act.default_mutation_policy, ReadOnly)

  // 2. `agent start --action author-document --target ...` sends action & target and streams verification.
  let auth_events : Array[@app.AgentSessionEvent] = [
    {
      session_id: "as-fake-1",
      sequence: 2L,
      turn_id: Some("turn-1"),
      payload: ProposalRecorded(turn_id="turn-1", proposal={
        proposal_id: "prop-turn-1",
        turn_id: "turn-1",
        target_path: "openspec/specs/auth/spec.md",
        base_fingerprint: Some("fnv1a:1:10"),
        content_digest: "fnv1a:2:20",
        summary: "Fix EARS requirement",
        proposed_content: "# Fixed\n",
        admission: PendingVerification,
      }),
    },
    {
      session_id: "as-fake-1",
      sequence: 3L,
      turn_id: Some("turn-1"),
      payload: VerificationAttached(
        turn_id="turn-1",
        proposal_id=Some("prop-turn-1"),
        report={
          status: Passed,
          checks: [],
          score_delta: Some({
            before: "92.5",
            after: "93.75",
            delta: "1.25",
            resolved_findings: 1,
            new_findings: 0,
          }),
        },
        admission=Some(Eligible),
      ),
    },
    {
      session_id: "as-fake-1",
      sequence: 4L,
      turn_id: Some("turn-1"),
      payload: TurnCompleted(
        turn_id="turn-1",
        answer="Proposal ready.",
        structured_output=None,
        usage=None,
      ),
    },
  ]
  let fake_start = launcher(agent_stream_events=auth_events)
  let start_out = @command.execute(
    [
      "agent", "start", "--action", "author-document", "--target", "openspec/specs/auth/spec.md",
      "Fix EARS",
    ],
    fake_start.host(),
  )
  assert_eq(start_out.exit.to_int(), 0)
  assert_true(
    fake_start.calls
    .iter()
    .any(c => {
      c.contains("start_agent_session") &&
      c.contains("\"author-document\"") &&
      c.contains("\"openspec/specs/auth/spec.md\"")
    }),
  )

  // 3. `agent apply` handles Applied (exit 0) and StaleConflict / BlockedByVerification (exit 1).
  let fake_apply_ok = launcher()
  let ok_out = @command.execute(
    [
      "agent", "apply", "as-fake-1", "turn-1", "prop-turn-1", "--expected-fingerprint",
      "fnv1a:1:10", "--format", "jsonl",
    ],
    fake_apply_ok.host(),
  )
  assert_eq(ok_out.exit.to_int(), 0)
  guard @app.decode_agent_cli_record(written_stdout(fake_apply_ok.written)[0])
    is AgentProposalApplyRecord(Applied(proposal_id="prop-turn-1", ..)) else {
    fail("expected AgentProposalApplyRecord(Applied)")
  }

  let fake_apply_stale = launcher(
    agent_apply_reply=StaleConflict(
      target_path="openspec/specs/auth/spec.md",
      expected_fingerprint=Some("fnv1a:1:10"),
      current_fingerprint=Some("fnv1a:9:12"),
      reason="Target file modified during turn.",
    ),
  )
  let stale_out = @command.execute(
    [
      "agent", "apply", "as-fake-1", "turn-1", "prop-turn-1", "--format", "jsonl",
    ],
    fake_apply_stale.host(),
  )
  assert_eq(stale_out.exit.to_int(), 1)
  guard @app.decode_agent_cli_record(
      written_stdout(fake_apply_stale.written)[0],
    )
    is AgentProposalApplyRecord(StaleConflict(..)) else {
    fail("expected AgentProposalApplyRecord(StaleConflict)")
  }
}

///|
async test "agent show and agent start omit ProvenanceRecorded from v0.1.0 JSONL output" {
  let prov : @app.AgentSessionProvenanceDto = {
    model_id: Some("claude-sonnet-4-6"),
    context_preparation: FreshContext(proof_ref="proof:fresh-1"),
    supervisor: None,
  }
  let summary : @app.AgentSessionSummaryDto = {
    session_id: "as-prov-1",
    provider_id: "claude",
    status: Ready,
    mutation_policy: ReadOnly,
    action_id: "assist-form",
    workspace_id: "/w",
    turn_count: 1,
    target_label: Some("New Product"),
    provenance: Some(prov),
    active_turn_id: None,
    external_handle: None,
    total_usage: @app.AgentUsageDto::zero(),
    last_committed_sequence: 4L,
  }
  let events : Array[@app.AgentSessionEvent] = [
    {
      session_id: "as-prov-1",
      sequence: 2L,
      turn_id: Some("turn-1"),
      payload: TurnSubmitted(turn_id="turn-1", prompt="Draft product"),
    },
    {
      session_id: "as-prov-1",
      sequence: 3L,
      turn_id: None,
      payload: ProvenanceRecorded(provenance=prov),
    },
    {
      session_id: "as-prov-1",
      sequence: 4L,
      turn_id: Some("turn-1"),
      payload: TurnCompleted(
        turn_id="turn-1",
        answer="Done",
        structured_output=None,
        usage=None,
      ),
    },
  ]
  let fake_show = launcher(agent_sessions=[summary], agent_stream_events=events)
  let show_out = @command.execute(
    ["agent", "show", "as-prov-1", "--format", "jsonl"],
    fake_show.host(),
  )
  assert_eq(show_out.exit.to_int(), 0)
  let show_lines = written_stdout(fake_show.written)
  // 1 session record + 2 v0.1.0 events (ProvenanceRecorded omitted).
  assert_eq(show_lines.length(), 3)
  for line in show_lines {
    assert_false(line.contains("ProvenanceRecorded"))
    assert_false(line.contains("\"provenance\""))
    assert_false(line.contains("\"target_label\""))
    ignore(@app.decode_agent_cli_record(line))
  }

  let fake_start = launcher(
    agent_sessions=[summary],
    agent_stream_events=events,
  )
  let start_out = @command.execute(
    [
      "agent", "start", "--provider", "claude", "--workspace", ".", "--format", "jsonl",
      "Draft product",
    ],
    fake_start.host(),
  )
  assert_eq(start_out.exit.to_int(), 0)
  let start_lines = written_stdout(fake_start.written)
  // 2 v0.1.0 events + 1 terminal result record (ProvenanceRecorded omitted).
  assert_eq(start_lines.length(), 3)
  for line in start_lines {
    assert_false(line.contains("ProvenanceRecorded"))
  }
  let decoded = @app.decode_agent_cli_turn_stream(start_lines[:])
  assert_eq(decoded.length(), 3)
  assert_true(decoded[2] is AgentTurnResultRecord(status=Completed, ..))
}
