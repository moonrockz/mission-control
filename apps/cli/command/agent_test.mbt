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
