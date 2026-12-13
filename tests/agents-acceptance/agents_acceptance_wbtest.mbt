///|
struct AgentsWorld {
  decider : @eventing.Decider[
    @agents_core.SessionCommand,
    @agents_core.SessionState,
    @agents_core.SessionEvent,
    @agents_core.SessionRejection,
  ]
  mut state : @agents_core.SessionState
  mut last_rejection : @agents_core.SessionRejection?
  mut last_event_count : Int32
  mut claude_args : ReadOnlyArray[String]
  mut dialect_error : String
  mut codex_outcome : @agents_core.TurnOutcome?
}

///|
fn AgentsWorld::AgentsWorld() -> AgentsWorld {
  let decider = @agents_core.agent_session_decider()
  {
    decider,
    state: decider.initial(),
    last_rejection: None,
    last_event_count: 0,
    claude_args: [],
    dialect_error: "",
    codex_outcome: None,
  }
}

///|
fn AgentsWorld::apply_cmd(
  self : AgentsWorld,
  cmd : @agents_core.SessionCommand,
) -> Unit {
  match self.decider.decide(cmd, self.state) {
    Ok(events) => {
      self.last_rejection = None
      self.last_event_count = events.length()
      for ev in events {
        self.state = self.decider.evolve(self.state, ev)
      }
    }
    Err(rej) => {
      self.last_rejection = Some(rej)
      self.last_event_count = 0
    }
  }
}

///|
fn parse_policy(name : String) -> @agents_core.MutationPolicy raise {
  match name {
    "ReadOnly" => ReadOnly
    "WorkspaceWrite" => WorkspaceWrite
    "IsolatedWorktree" => IsolatedWorktree
    _ => fail("unknown mutation policy: \{name}")
  }
}

///|
impl @moonspec.World for AgentsWorld with fn configure(self, setup) {
  setup.given2("an agent session {string} started with provider {string}", (
    sid_s : String,
    pid_s : String,
  ) => {
    let sid = @agents_core.SessionId(sid_s)
    let pid = @agents_core.ProviderId(pid_s)
    let caps = @agents_core.CapabilitySet(
      stream_granularity=TokenDeltas,
      can_resume=true,
      structured_output=true,
      allowed_mutations=[ReadOnly, WorkspaceWrite],
      transport=LocalCli,
    )
    self.apply_cmd(
      @agents_core.StartSession(
        session_id=sid,
        provider_id=pid,
        capabilities=caps,
        policy_ceiling=WorkspaceWrite,
        mutation_policy=ReadOnly,
        action_id=@agents_core.ActionId::general(),
        target=@agents_core.Workspace(workspace_id="ws-1"),
        target_label=None,
        client_request_id=None,
        start_request_digest=None,
      ),
    )
    @expect.expect(self.last_rejection is None).to_be_true()
  })
  setup.when2("turn {string} is submitted with prompt {string}", (
    tid_s : String,
    prompt : String,
  ) => {
    let tid = @agents_core.TurnId(tid_s)
    let owner = @agents_core.TurnOwner(instance_id="inst-1", run_nonce="r1")
    self.apply_cmd(
      @agents_core.SubmitTurn(
        turn_id=tid,
        prompt=@agents_core.PromptText(prompt),
        owner~,
        client_request_id=None,
      ),
    )
  })
  setup.when3(
    "turn {string} is submitted with client request {string} and prompt {string}",
    (tid_s : String, req_s : String, prompt : String) => {
      let tid = @agents_core.TurnId(tid_s)
      let req_id = @agents_core.ClientRequestId(req_s)
      let owner = @agents_core.TurnOwner(instance_id="inst-1", run_nonce="r1")
      self.apply_cmd(
        @agents_core.SubmitTurn(
          turn_id=tid,
          prompt=@agents_core.PromptText(prompt),
          owner~,
          client_request_id=Some(req_id),
        ),
      )
    },
  )
  setup.when1("cancellation is requested for turn {string}", (tid_s : String) => {
    self.apply_cmd(
      @agents_core.RequestCancel(turn_id=@agents_core.TurnId(tid_s)),
    )
  })
  setup.when1("orphaned turn {string} is recovered", (tid_s : String) => {
    let owner = @agents_core.TurnOwner(instance_id="inst-1", run_nonce="r1")
    self.apply_cmd(
      @agents_core.RecoverOrphanedTurn(
        turn_id=@agents_core.TurnId(tid_s),
        expected_owner=owner,
        reason="server restarted",
        usage=None,
      ),
    )
  })
  setup.when0("the session is closed", () => {
    self.apply_cmd(@agents_core.CloseSession)
  })
  setup.when3(
    "turn {string} completes with answer {string} and cumulative input {int}",
    (tid_s : String, answer : String, input : Int32) => {
      let usage = @agents_core.Usage(
        input_tokens=input.to_int64(),
        cached_input_tokens=0L,
        output_tokens=10L,
        scope=CumulativeSessionSnapshot,
      )
      self.apply_cmd(
        @agents_core.CompleteTurn(
          turn_id=@agents_core.TurnId(tid_s),
          answer~,
          structured_output=None,
          usage=Some(usage),
        ),
      )
    },
  )
  setup.when2("a proposal {string} is recorded for turn {string}", (
    pid_s : String,
    tid_s : String,
  ) => {
    let proposal = @agents_core.Proposal(
      proposal_id=@agents_core.ProposalId(pid_s),
      turn_id=@agents_core.TurnId(tid_s),
      target_path="docs/guide.md",
      base_fingerprint=Some("fp-0"),
      content_digest="sha256:123",
      summary="Fix requirement",
      proposed_content="WHEN X, the system SHALL Y.",
    )
    self.apply_cmd(
      @agents_core.RecordProposal(turn_id=@agents_core.TurnId(tid_s), proposal~),
    )
  })
  setup.when3(
    "verification with status {string} is attached to proposal {string} on turn {string}",
    (status_s : String, pid_s : String, tid_s : String) => {
      let (status, admission) : (
        @agents_core.VerificationStatus,
        @agents_core.ProposalAdmissionState,
      ) = match status_s {
        "Passed" => (Passed, Eligible)
        "PassedWithWarnings" => (PassedWithWarnings, Eligible)
        "Failed" => (Failed, BlockedByVerification("verification failed"))
        _ => fail("unknown verification status: \{status_s}")
      }
      let report = @agents_core.VerificationReport(status~, checks=[])
      self.apply_cmd(
        @agents_core.AttachVerification(
          turn_id=@agents_core.TurnId(tid_s),
          proposal_id=Some(@agents_core.ProposalId(pid_s)),
          report~,
          admission=Some(admission),
        ),
      )
    },
  )
  setup.when2("applying proposal {string} on turn {string} is requested", (
    pid_s : String,
    tid_s : String,
  ) => {
    self.apply_cmd(
      @agents_core.StartProposalApply(
        turn_id=@agents_core.TurnId(tid_s),
        proposal_id=@agents_core.ProposalId(pid_s),
        target_path="docs/guide.md",
        content_digest="sha256:123",
      ),
    )
  })
  setup.when2(
    "Claude arguments are built for policy {string} and prompt {string}",
    (policy_s : String, prompt : String) => {
      let policy = parse_policy(policy_s)
      let ctx = @agents_core.ContextPacket(
        action_id=@agents_core.ActionId::general(),
        target=@agents_core.Workspace(workspace_id="ws-1"),
        prompt=@agents_core.PromptText(prompt),
      )
      let req = @agents_core.TurnRequest(
        turn_id=@agents_core.TurnId("turn-1"),
        context=ctx,
        mutation_policy=policy,
        working_dir=@agents_core.WorkingDir("/repo"),
      )
      try {
        self.claude_args = @claude.build_args(req)
        self.dialect_error = ""
      } catch {
        @claude.UnsupportedMutationPolicy(_) =>
          self.dialect_error = "UnsupportedMutationPolicy"
      }
    },
  )
  setup.when3(
    "Codex resume arguments are built for policy {string}, handle {string}, and prompt {string}",
    (policy_s : String, handle_s : String, prompt : String) => {
      let policy = parse_policy(policy_s)
      let ctx = @agents_core.ContextPacket(
        action_id=@agents_core.ActionId::general(),
        target=@agents_core.Workspace(workspace_id="ws-1"),
        prompt=@agents_core.PromptText(prompt),
      )
      let req = @agents_core.TurnRequest(
        turn_id=@agents_core.TurnId("turn-1"),
        context=ctx,
        mutation_policy=policy,
        working_dir=@agents_core.WorkingDir("/repo"),
        external_handle=Some(@agents_core.ExternalSessionHandle(handle_s)),
      )
      try {
        let _ = @codex.build_args(req)
        self.dialect_error = ""
      } catch {
        @codex.WorktreeBindingUnavailable =>
          self.dialect_error = "WorktreeBindingUnavailable"
      }
    },
  )
  setup.when0("a Codex stream with a retryable error completes normally", () => {
    let clf = @codex.CodexStreamClassifier()
    let _ = clf.feed_line(
      "{\"type\":\"thread.started\",\"thread_id\":\"th-retry\"}",
    )
    let _ = clf.feed_line("{\"type\":\"error\",\"message\":\"reconnecting\"}")
    let _ = clf.feed_line(
      "{\"type\":\"item.completed\",\"item\":{\"id\":\"m1\",\"type\":\"agent_message\",\"text\":\"recovered\"}}",
    )
    let _ = clf.feed_line(
      "{\"type\":\"turn.completed\",\"usage\":{\"input_tokens\":100,\"cached_input_tokens\":50,\"output_tokens\":20}}",
    )
    self.codex_outcome = Some(clf.finish(exit_code=0))
  })
  setup.then1("the session status is {string}", (expected_s : String) => {
    let actual_s = match self.state.status() {
      Uninitialized => "Uninitialized"
      Ready => "Ready"
      Running => "Running"
      Cancelling => "Cancelling"
      Failed => "Failed"
      Closed => "Closed"
    }
    @expect.expect(actual_s).to_equal(expected_s)
  })
  setup.then1("the command emits {int} events", (count : Int32) => {
    @expect.expect(self.last_rejection is None).to_be_true()
    @expect.expect(self.last_event_count).to_equal(count)
  })
  setup.then0("the command is rejected", () => {
    @expect.expect(self.last_rejection is Some(_)).to_be_true()
  })
  setup.then1("the session total input tokens is {int}", (expected : Int32) => {
    @expect.expect(self.state.total_usage().input_tokens()).to_equal(
      expected.to_int64(),
    )
  })
  setup.then1("the dialect fails with {string}", (expected : String) => {
    @expect.expect(self.dialect_error).to_equal(expected)
  })
  setup.then1("the Claude arguments contain {string}", (flag : String) => {
    @expect.expect(self.claude_args.contains(flag)).to_be_true()
  })
  setup.then1("the Codex outcome answer is {string}", (answer : String) => {
    guard self.codex_outcome is Some(o) else { fail("expected Codex outcome") }
    @expect.expect(o.status()).to_equal(@agents_core.Completed)
    @expect.expect(o.answer()).to_equal(answer)
  })
}

///|
let agent_runtime_feature : String =
  #|Feature: AI Agent Runtime Core and CLI Dialects
  #|
  #|  Scenario: Crash recovery transitions orphaned turns from Running and Cancelling back to ready
  #|    Given an agent session "s-crash" started with provider "claude"
  #|    When turn "t-1" is submitted with prompt "check docs"
  #|    And orphaned turn "t-1" is recovered
  #|    Then the session status is "Ready"
  #|    When turn "t-2" is submitted with prompt "check again"
  #|    And cancellation is requested for turn "t-2"
  #|    And orphaned turn "t-2" is recovered
  #|    Then the session status is "Ready"
  #|
  #|  Scenario: Closed session rejects subsequent commands
  #|    Given an agent session "s-close" started with provider "claude"
  #|    When the session is closed
  #|    Then the session status is "Closed"
  #|    When turn "t-1" is submitted with prompt "after close"
  #|    Then the command is rejected
  #|
  #|  Scenario: Turn completion racing cancellation settles cleanly
  #|    Given an agent session "s-race" started with provider "claude"
  #|    When turn "t-1" is submitted with prompt "check docs"
  #|    And cancellation is requested for turn "t-1"
  #|    And turn "t-1" completes with answer "done" and cumulative input 100
  #|    Then the session status is "Ready"
  #|    And the session total input tokens is 100
  #|
  #|  Scenario: Duplicate ClientRequestId turn submission is an idempotent no-op
  #|    Given an agent session "s-idem" started with provider "codex"
  #|    When turn "t-1" is submitted with client request "req-1" and prompt "hello"
  #|    And turn "t-1" is submitted with client request "req-1" and prompt "hello"
  #|    Then the command emits 0 events
  #|
  #|  Scenario: Two-turn cumulative usage normalizes without double counting
  #|    Given an agent session "s-usage" started with provider "codex"
  #|    When turn "t-1" is submitted with prompt "turn one"
  #|    And turn "t-1" completes with answer "one" and cumulative input 100
  #|    And turn "t-2" is submitted with prompt "turn two"
  #|    And turn "t-2" completes with answer "two" and cumulative input 300
  #|    Then the session total input tokens is 300
  #|
  #|  Scenario: Proposal apply is blocked until verification passes
  #|    Given an agent session "s-prop" started with provider "claude"
  #|    When turn "t-1" is submitted with prompt "fix doc"
  #|    And a proposal "p-1" is recorded for turn "t-1"
  #|    And turn "t-1" completes with answer "proposed" and cumulative input 50
  #|    And verification with status "Failed" is attached to proposal "p-1" on turn "t-1"
  #|    And applying proposal "p-1" on turn "t-1" is requested
  #|    Then the command is rejected
  #|    When verification with status "Passed" is attached to proposal "p-1" on turn "t-1"
  #|    And applying proposal "p-1" on turn "t-1" is requested
  #|    Then the command emits 1 events
  #|
  #|  Scenario: Claude ReadOnly enforces restricted mode and rejects IsolatedWorktree
  #|    When Claude arguments are built for policy "ReadOnly" and prompt "-review docs"
  #|    Then the Claude arguments contain "--restricted"
  #|    And the Claude arguments contain "Read,Glob,Grep"
  #|    When Claude arguments are built for policy "IsolatedWorktree" and prompt "isolate"
  #|    Then the dialect fails with "UnsupportedMutationPolicy"
  #|
  #|  Scenario: Codex refuses IsolatedWorktree resume without a worktree binding
  #|    When Codex resume arguments are built for policy "IsolatedWorktree", handle "th-1", and prompt "continue"
  #|    Then the dialect fails with "WorktreeBindingUnavailable"
  #|
  #|  Scenario: Codex retryable error followed by turn completion succeeds
  #|    When a Codex stream with a retryable error completes normally
  #|    Then the Codex outcome answer is "recovered"
  #|

///|
test "acceptance: AI agent runtime core and CLI dialects" {
  let options = @moonspec.RunOptions([
    @moonspec.FeatureSource::Text(
      "features/agent-runtime-core.feature", agent_runtime_feature,
    ),
  ])
  @moonspec.run_or_fail_sync(() => AgentsWorld(), options)
}

///|
test "scenario explicit effort and model precede resume and leave prompt boundaries intact" {
  let ctx = @agents_core.ContextPacket(
    action_id=@agents_core.ActionId::general(),
    target=@agents_core.Workspace(workspace_id="ws"),
    prompt=@agents_core.PromptText("-prompt"),
  )
  let levels : Array[@agents_core.Effort?] = [
    None,
    Some(Low),
    Some(Medium),
    Some(High),
  ]
  for effort in levels {
    let request = @agents_core.TurnRequest(
      turn_id=@agents_core.TurnId("turn-2"),
      context=ctx,
      mutation_policy=ReadOnly,
      working_dir=@agents_core.WorkingDir("/repo"),
      external_handle=Some(@agents_core.ExternalSessionHandle("resume-id")),
      model=Some(@agents_core.ModelName("example")),
      effort~,
    )
    let claude = @claude.build_args(request).iter().join(" ")
    let codex = @codex.build_args(request).iter().join(" ")
    assert_true(claude.contains("--model example"))
    assert_true(claude.has_suffix("-- -prompt"))
    assert_true(codex.contains("-m example resume resume-id"))
    match effort {
      Some(level) => {
        assert_true(claude.contains("--effort \{level.as_string()} --model"))
        assert_true(
          codex.contains(
            "-c model_reasoning_effort=\"\{level.as_string()}\" -m",
          ),
        )
      }
      None => {
        assert_false(claude.contains("--effort"))
        assert_false(codex.contains("model_reasoning_effort"))
      }
    }
  }
}
