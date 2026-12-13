///|
fn repeat_char(ch : Char, count : Int32) -> String {
  let sb = StringBuilder()
  for _i = 0; _i < count; _i = _i + 1 {
    sb.write_char(ch)
  }
  sb.to_string()
}

///|
fn read_only_caps() -> @core.CapabilitySet {
  @core.CapabilitySet(
    stream_granularity=TokenDeltas,
    can_resume=true,
    structured_output=true,
    allowed_mutations=[ReadOnly],
    transport=LocalCli,
  )
}

///|
fn write_caps() -> @core.CapabilitySet {
  @core.CapabilitySet(
    stream_granularity=TokenDeltas,
    can_resume=true,
    structured_output=true,
    allowed_mutations=[ReadOnly, WorkspaceWrite],
    transport=LocalCli,
  )
}

///|
test "smart constructors enforce two-sided boundaries and reject invalid inputs" {
  let pid_64 = repeat_char('a', 64)
  let pid_65 = repeat_char('a', 65)
  let sid_128 = repeat_char('s', 128)
  let sid_129 = repeat_char('s', 129)
  let handle_256 = repeat_char('h', 256)
  let handle_257 = repeat_char('h', 257)
  let path_1024 = repeat_char('p', 1024)
  let path_1025 = repeat_char('p', 1025)
  let model_128 = repeat_char('m', 128)
  let model_129 = repeat_char('m', 129)
  let ctrl_1f = "ab" + (0x1F).unsafe_to_char().to_string()
  let ok_20 = "a b"
  let ok_7e = "a~"
  let ctrl_7f = "ab" + (0x7F).unsafe_to_char().to_string()

  let pid = @core.ProviderId("claude-code-2")
  let sid = @core.SessionId("sess_01-abc.9")
  let tid = @core.TurnId("turn-1")
  let aid = @core.ActionId("author-document")
  let cid = @core.ClientRequestId("req-1")
  let owner = @core.TurnOwner(instance_id="srv-1", run_nonce="run-42")
  let binding = @core.WorktreeBinding(
    checkout_root=path_1024,
    base_workspace="/repo",
  )
  let prompt = @core.PromptText("  -review docs  ")
  let budget = @core.ByteBudget(1)
  let count_zero = @core.NonNegCount(0)
  let seq_one = @core.SessionSequence(1L)
  let wd = @core.WorkingDir(path_1024)
  let model = @core.ModelName(model_128)
  let handle_ok_20 = @core.ExternalSessionHandle(ok_20)
  let handle_ok_7e = @core.ExternalSessionHandle(ok_7e)

  let ok_64 = try {
    let _ = @core.ProviderId(pid_64)
    true
  } catch {
    _ => false
  }
  let err_65 = try {
    let _ = @core.ProviderId(pid_65)
    false
  } catch {
    @core.TooLong(..) => true
    _ => false
  }
  let ok_128 = try {
    let _ = @core.SessionId(sid_128)
    true
  } catch {
    _ => false
  }
  let err_129 = try {
    let _ = @core.SessionId(sid_129)
    false
  } catch {
    @core.TooLong(..) => true
    _ => false
  }
  let ok_256 = try {
    let _ = @core.ExternalSessionHandle(handle_256)
    true
  } catch {
    _ => false
  }
  let err_257 = try {
    let _ = @core.ExternalSessionHandle(handle_257)
    false
  } catch {
    @core.TooLong(..) => true
    _ => false
  }
  let err_wt_1025 = try {
    let _ = @core.WorktreeBinding(checkout_root=path_1025, base_workspace="/r")
    false
  } catch {
    @core.TooLong(..) => true
    _ => false
  }
  let err_model_129 = try {
    let _ = @core.ModelName(model_129)
    false
  } catch {
    @core.TooLong(..) => true
    _ => false
  }
  let err_wd_1025 = try {
    let _ = @core.WorkingDir(path_1025)
    false
  } catch {
    @core.TooLong(..) => true
    _ => false
  }
  let err_ctrl_1f = try {
    let _ = @core.ExternalSessionHandle(ctrl_1f)
    false
  } catch {
    @core.ControlCharacter(..) => true
    _ => false
  }
  let err_ctrl_7f = try {
    let _ = @core.ExternalSessionHandle(ctrl_7f)
    false
  } catch {
    @core.ControlCharacter(..) => true
    _ => false
  }
  let err_blank_prompt = try {
    let _ = @core.PromptText("   \t\n ")
    false
  } catch {
    @core.Empty(..) => true
    _ => false
  }
  let err_budget_0 = try {
    let _ = @core.ByteBudget(0)
    false
  } catch {
    @core.ValueOutOfRange(..) => true
    _ => false
  }
  let err_count_neg = try {
    let _ = @core.NonNegCount(-1)
    false
  } catch {
    @core.ValueOutOfRange(..) => true
    _ => false
  }
  let err_seq_0 = try {
    let _ = @core.SessionSequence(0L)
    false
  } catch {
    @core.ValueOutOfRange(..) => true
    _ => false
  }
  let err_neg_tok = try {
    let _ = @core.Usage(input_tokens=-1L, output_tokens=0L)
    false
  } catch {
    @core.NegativeTokens(..) => true
    _ => false
  }
  let err_cached_gt = try {
    let _ = @core.Usage(
      input_tokens=10L,
      cached_input_tokens=11L,
      output_tokens=0L,
    )
    false
  } catch {
    @core.CachedExceedsInput(..) => true
    _ => false
  }
  let neg_cost = @numerics.Decimal("-0.01")
  let err_neg_cost = try {
    let _ = @core.Usage(
      input_tokens=10L,
      output_tokens=5L,
      cost_usd=Some(neg_cost),
    )
    false
  } catch {
    @core.NegativeCost(..) => true
    _ => false
  }

  @expect.expect_all(s => {
    s.expect(pid.as_string()).to_equal("claude-code-2")
    s.expect(sid.as_string()).to_equal("sess_01-abc.9")
    s.expect(tid.as_string()).to_equal("turn-1")
    s.expect(aid.as_string()).to_equal("author-document")
    s.expect(cid.as_string()).to_equal("req-1")
    s.expect(owner.instance_id()).to_equal("srv-1")
    s.expect(binding.checkout_root()).to_equal(path_1024)
    s.expect(prompt.as_string()).to_equal("  -review docs  ")
    s.expect(budget.to_int()).to_equal(1)
    s.expect(count_zero.to_int()).to_equal(0)
    s.expect(seq_one.to_int64()).to_equal(1L)
    s.expect(wd.as_string()).to_equal(path_1024)
    s.expect(model.as_string()).to_equal(model_128)
    s.expect(handle_ok_20.as_string()).to_equal(ok_20)
    s.expect(handle_ok_7e.as_string()).to_equal(ok_7e)
    s.expect(ok_64).to_be_true()
    s.expect(err_65).to_be_true()
    s.expect(ok_128).to_be_true()
    s.expect(err_129).to_be_true()
    s.expect(ok_256).to_be_true()
    s.expect(err_257).to_be_true()
    s.expect(err_wt_1025).to_be_true()
    s.expect(err_model_129).to_be_true()
    s.expect(err_wd_1025).to_be_true()
    s.expect(err_ctrl_1f).to_be_true()
    s.expect(err_ctrl_7f).to_be_true()
    s.expect(err_blank_prompt).to_be_true()
    s.expect(err_budget_0).to_be_true()
    s.expect(err_count_neg).to_be_true()
    s.expect(err_seq_0).to_be_true()
    s.expect(err_neg_tok).to_be_true()
    s.expect(err_cached_gt).to_be_true()
    s.expect(err_neg_cost).to_be_true()
  })
}

///|
test "GeneralAction packs context within budget and rejects oversized prompts" {
  let action = @core.GeneralAction()
  let target = @core.Workspace(workspace_id="ws-1")
  let ok_input = @core.ActionInput(
    target~,
    prompt=@core.PromptText("hello"),
    max_bytes=@core.ByteBudget(5),
  )
  let pkt = @core.AgentAction::build_context(action, ok_input)
  let over_input = @core.ActionInput(
    target~,
    prompt=@core.PromptText("hello!"),
    max_bytes=@core.ByteBudget(5),
  )
  let over_rejected = try {
    let _ = @core.AgentAction::build_context(action, over_input)
    false
  } catch {
    @core.ContextBudgetExceeded(required_bytes=6, budget_bytes=5) => true
    _ => false
  }
  @expect.expect_all(s => {
    s.expect(pkt.action_id()).to_equal(@core.ActionId::general())
    s.expect(pkt.serialized_bytes()).to_equal(5)
    s.expect(over_rejected).to_be_true()
  })
}

///|
test "decider rejects unsupported mutation policy and policy ceiling violations" {
  let decider = @core.agent_session_decider()
  let sid = @core.SessionId("sess-policy")
  let target = @core.Workspace(workspace_id="ws-1")
  let res_ceiling = decider.decide(
    @core.StartSession(
      session_id=sid,
      provider_id=@core.ProviderId::claude(),
      capabilities=write_caps(),
      policy_ceiling=ReadOnly,
      mutation_policy=WorkspaceWrite,
      action_id=@core.ActionId::general(),
      target~,
      target_label=None,
      client_request_id=None,
      start_request_digest=None,
    ),
    decider.initial(),
  )
  let res_cap = decider.decide(
    @core.StartSession(
      session_id=sid,
      provider_id=@core.ProviderId::claude(),
      capabilities=read_only_caps(),
      policy_ceiling=IsolatedWorktree,
      mutation_policy=WorkspaceWrite,
      action_id=@core.ActionId::general(),
      target~,
      target_label=None,
      client_request_id=None,
      start_request_digest=None,
    ),
    decider.initial(),
  )
  @expect.expect_all(s => {
    s
    .expect(res_ceiling)
    .to_equal(
      Err(
        @core.PolicyCeilingExceeded(requested=WorkspaceWrite, ceiling=ReadOnly),
      ),
    )
    s
    .expect(res_cap)
    .to_equal(
      Err(
        @core.UnsupportedMutationPolicy(
          provider=@core.ProviderId::claude(),
          policy=WorkspaceWrite,
        ),
      ),
    )
  })
}

///|
test "cumulative provider usage snapshots normalize into exact deltas and detect all counter regressions" {
  let decider = @core.agent_session_decider()
  let mut state = decider.initial()
  let committed : Array[@core.SequencedSessionEvent] = []
  let mut seq = 0L
  fn apply_cmd(cmd : @core.SessionCommand) -> Unit raise {
    match decider.decide(cmd, state) {
      Ok(events) =>
        for ev in events {
          seq += 1L
          committed.push(
            @core.SequencedSessionEvent(
              sequence=@core.SessionSequence(seq),
              event=ev,
            ),
          )
          state = decider.evolve(state, ev)
        }
      Err(r) => fail("unexpected rejection: \{@debug.to_string(r)}")
    }
  }

  let owner = @core.TurnOwner(instance_id="srv", run_nonce="r1")
  apply_cmd(
    @core.StartSession(
      session_id=@core.SessionId("sess-cum"),
      provider_id=@core.ProviderId::codex(),
      capabilities=read_only_caps(),
      policy_ceiling=ReadOnly,
      mutation_policy=ReadOnly,
      action_id=@core.ActionId::general(),
      target=@core.Workspace(workspace_id="ws"),
      target_label=None,
      client_request_id=None,
      start_request_digest=None,
    ),
  )
  apply_cmd(
    @core.SubmitTurn(
      turn_id=@core.TurnId("t1"),
      prompt=@core.PromptText("one"),
      owner~,
      client_request_id=None,
    ),
  )
  let c1 = @numerics.Decimal("0.10")
  apply_cmd(
    @core.CompleteTurn(
      turn_id=@core.TurnId("t1"),
      answer="a1",
      structured_output=None,
      usage=Some(
        @core.Usage(
          input_tokens=100L,
          cached_input_tokens=40L,
          output_tokens=20L,
          cost_usd=Some(c1),
          scope=CumulativeSessionSnapshot,
        ),
      ),
    ),
  )
  apply_cmd(
    @core.SubmitTurn(
      turn_id=@core.TurnId("t2"),
      prompt=@core.PromptText("two"),
      owner~,
      client_request_id=None,
    ),
  )
  let c2 = @numerics.Decimal("0.35")
  apply_cmd(
    @core.CompleteTurn(
      turn_id=@core.TurnId("t2"),
      answer="a2",
      structured_output=None,
      usage=Some(
        @core.Usage(
          input_tokens=300L,
          cached_input_tokens=90L,
          output_tokens=70L,
          cost_usd=Some(c2),
          scope=CumulativeSessionSnapshot,
        ),
      ),
    ),
  )
  let tr_view = @core.session_transcript_view()
  let mut transcript = tr_view.initial()
  for ev in committed {
    transcript = tr_view.evolve(transcript, ev)
  }
  guard transcript.turns().length() == 2 else { fail("expected 2 turns") }
  guard transcript.turns()[0].usage() is Some(u0) else {
    fail("expected turn 0 usage")
  }
  guard transcript.turns()[1].usage() is Some(u1) else {
    fail("expected turn 1 usage")
  }
  // Test cached_input_tokens and cost_usd regressions directly
  let base = @core.Usage(
    input_tokens=100L,
    cached_input_tokens=80L,
    output_tokens=20L,
    cost_usd=Some(@numerics.Decimal("0.10")),
    scope=CumulativeSessionSnapshot,
  )
  let cached_drop = @core.Usage(
    input_tokens=150L,
    cached_input_tokens=10L,
    output_tokens=30L,
    cost_usd=Some(@numerics.Decimal("0.12")),
    scope=CumulativeSessionSnapshot,
  )
  let cost_drop = @core.Usage(
    input_tokens=150L,
    cached_input_tokens=80L,
    output_tokens=30L,
    cost_usd=Some(@numerics.Decimal("0.04")),
    scope=CumulativeSessionSnapshot,
  )
  let (d_cached, _, r_cached) = cached_drop.normalize_against_baseline(
    Some(base),
  )
  let (d_cost, _, r_cost) = cost_drop.normalize_against_baseline(Some(base))

  @expect.expect_all(s => {
    s.expect(u0.input_tokens()).to_equal(100L)
    s.expect(u1.input_tokens()).to_equal(200L)
    s.expect(u1.cached_input_tokens()).to_equal(50L)
    s.expect(u1.output_tokens()).to_equal(50L)
    s.expect(u1.cost_usd()).to_equal(Some(@numerics.Decimal("0.25")))
    s.expect(state.total_usage().input_tokens()).to_equal(300L)
    s.expect(transcript.total_usage().input_tokens()).to_equal(300L)
    s.expect(r_cached).to_be_true()
    s.expect(d_cached.note()).to_equal(Some(@core.BaselineReset))
    s.expect(r_cost).to_be_true()
    s.expect(d_cost.note()).to_equal(Some(@core.BaselineReset))
  })
}

///|
test "decider enforces crash recovery from Running and Cancelling, cancel race, TurnId uniqueness, proposal guards, and SessionClosed" {
  let decider = @core.agent_session_decider()
  let mut state = decider.initial()
  fn step(
    cmd : @core.SessionCommand,
  ) -> Result[ReadOnlyArray[@core.SessionEvent], @core.SessionRejection] {
    let res = decider.decide(cmd, state)
    if res is Ok(events) {
      for ev in events {
        state = decider.evolve(state, ev)
      }
    }
    res
  }

  let sid = @core.SessionId("sess-guards")
  let start_req = @core.ClientRequestId("start-1")
  let owner = @core.TurnOwner(instance_id="srv-a", run_nonce="n1")
  let other_owner = @core.TurnOwner(instance_id="srv-b", run_nonce="n2")
  let t1 = @core.TurnId("turn-1")
  let t2 = @core.TurnId("turn-2")
  let t3 = @core.TurnId("turn-3")
  let p1 = @core.ProposalId("prop-1")

  let _ = step(
    @core.StartSession(
      session_id=sid,
      provider_id=@core.ProviderId::claude(),
      capabilities=read_only_caps(),
      policy_ceiling=ReadOnly,
      mutation_policy=ReadOnly,
      action_id=@core.ActionId::general(),
      target=@core.Workspace(workspace_id="ws"),
      target_label=None,
      client_request_id=Some(start_req),
      start_request_digest=None,
    ),
  )
  // Turn 1: submit -> RequestCancel -> RecoverOrphanedTurn from Cancelling
  let _ = step(
    @core.SubmitTurn(
      turn_id=t1,
      prompt=@core.PromptText("one"),
      owner~,
      client_request_id=None,
    ),
  )
  let _ = step(@core.RequestCancel(turn_id=t1))
  let bad_owner_rec = step(
    @core.RecoverOrphanedTurn(
      turn_id=t1,
      expected_owner=other_owner,
      reason="wrong",
      usage=None,
    ),
  )
  let ok_cancelling_rec = step(
    @core.RecoverOrphanedTurn(
      turn_id=t1,
      expected_owner=owner,
      reason="crashed while cancelling",
      usage=None,
    ),
  )
  // Reusing settled TurnId t1 MUST be rejected with StaleTurn
  let reuse_t1 = step(
    @core.SubmitTurn(
      turn_id=t1,
      prompt=@core.PromptText("reuse"),
      owner~,
      client_request_id=None,
    ),
  )
  // Turn 2: cancel race (CompleteTurn arrives during Cancelling)
  let _ = step(
    @core.SubmitTurn(
      turn_id=t2,
      prompt=@core.PromptText("two"),
      owner~,
      client_request_id=None,
    ),
  )
  // Proposal turn_id mismatch MUST be rejected
  let bad_prop = @core.Proposal(
    proposal_id=p1,
    turn_id=t1,
    target_path="docs/a.md",
    base_fingerprint=None,
    content_digest="sha256:aaa",
    summary="wrong turn",
    proposed_content="x",
  )
  let mismatch_prop = step(@core.RecordProposal(turn_id=t2, proposal=bad_prop))
  let good_prop = @core.Proposal(
    proposal_id=p1,
    turn_id=t2,
    target_path="docs/a.md",
    base_fingerprint=Some("fp0"),
    content_digest="sha256:aaa",
    summary="good",
    proposed_content="ok",
  )
  let ok_prop = step(@core.RecordProposal(turn_id=t2, proposal=good_prop))
  let dup_prop = step(@core.RecordProposal(turn_id=t2, proposal=good_prop))
  let _ = step(@core.RequestCancel(turn_id=t2))
  let race_complete = step(
    @core.CompleteTurn(
      turn_id=t2,
      answer="finished",
      structured_output=None,
      usage=None,
    ),
  )
  let stale_cancel = step(@core.CompleteCancel(turn_id=t2, usage=None))
  // Attach verification Eligible, then test StartProposalApply target_path mismatch
  let _ = step(
    @core.AttachVerification(
      turn_id=t2,
      proposal_id=Some(p1),
      report=@core.VerificationReport(status=Passed, checks=[]),
      admission=Some(Eligible),
    ),
  )
  let bad_path_apply = step(
    @core.StartProposalApply(
      turn_id=t2,
      proposal_id=p1,
      target_path="docs/other.md",
      content_digest="sha256:aaa",
    ),
  )
  // Turn 3: RecoverOrphanedTurn from Running, then CloseSession
  let _ = step(
    @core.SubmitTurn(
      turn_id=t3,
      prompt=@core.PromptText("three"),
      owner~,
      client_request_id=None,
    ),
  )
  let ok_running_rec = step(
    @core.RecoverOrphanedTurn(
      turn_id=t3,
      expected_owner=owner,
      reason="crashed while running",
      usage=None,
    ),
  )
  let closed = step(@core.CloseSession)
  let start_after_close = step(
    @core.StartSession(
      session_id=sid,
      provider_id=@core.ProviderId::claude(),
      capabilities=read_only_caps(),
      policy_ceiling=ReadOnly,
      mutation_policy=ReadOnly,
      action_id=@core.ActionId::general(),
      target=@core.Workspace(workspace_id="ws"),
      target_label=None,
      client_request_id=Some(start_req),
      start_request_digest=None,
    ),
  )
  let submit_after_close = step(
    @core.SubmitTurn(
      turn_id=@core.TurnId("turn-4"),
      prompt=@core.PromptText("four"),
      owner~,
      client_request_id=None,
    ),
  )

  @expect.expect_all(s => {
    s.expect(bad_owner_rec is Err(@core.OwnerMismatch(..))).to_be_true()
    s.expect(ok_cancelling_rec is Ok(_)).to_be_true()
    s.expect(reuse_t1).to_equal(Err(@core.StaleTurn(turn_id=t1)))
    s.expect(mismatch_prop is Err(@core.ProposalTurnMismatch(..))).to_be_true()
    s.expect(ok_prop is Ok(_)).to_be_true()
    s.expect(dup_prop is Err(@core.DuplicateProposal(..))).to_be_true()
    s.expect(race_complete is Ok(_)).to_be_true()
    s.expect(stale_cancel).to_equal(Err(@core.StaleTurn(turn_id=t2)))
    s
    .expect(bad_path_apply is Err(@core.ProposalTargetMismatch(..)))
    .to_be_true()
    s.expect(ok_running_rec is Ok(_)).to_be_true()
    s.expect(closed is Ok(_)).to_be_true()
    s.expect(start_after_close).to_equal(Err(@core.SessionAlreadyClosed))
    s.expect(submit_after_close).to_equal(Err(@core.SessionAlreadyClosed))
  })
}

///|
test "session_event_codec round-trips events and strictly rejects malformed payloads" {
  let codec = @core.session_event_codec()
  let sid = @core.SessionId("sess-codec")
  let t1 = @core.TurnId("turn-1")
  let p1 = @core.ProposalId("prop-1")
  let owner = @core.TurnOwner(instance_id="srv", run_nonce="n1")
  let usage = @core.Usage(
    input_tokens=120L,
    cached_input_tokens=20L,
    output_tokens=30L,
    cost_usd=Some(@numerics.Decimal("0.0045")),
    scope=TurnDelta,
    note=Some(BaselineReset),
  )
  let report = @core.VerificationReport(
    status=PassedWithWarnings,
    checks=[
      @core.VerificationCheck(
        id="okf-1",
        domain=Okf,
        status=Passed,
        message="ok",
        path=Some("docs/a.md"),
      ),
    ],
    score_delta=Some(
      @core.ScoreDelta(
        before=@numerics.Decimal("80.0"),
        after=@numerics.Decimal("92.5"),
        resolved_findings=@core.NonNegCount(2),
        new_findings=@core.NonNegCount(0),
      ),
    ),
  )
  let events : Array[@core.SessionEvent] = [
    @core.SessionStarted(
      session_id=sid,
      provider_id=@core.ProviderId::claude(),
      mutation_policy=ReadOnly,
      action_id=@core.ActionId::general(),
      target=@core.FindingRef(
        workspace_id="ws",
        document_path="docs/a.md",
        document_fingerprint="fp1",
        rule_id="ears-1",
        part_id_or_ordinal="p1",
        occurrence_index=@core.NonNegCount(0),
      ),
      target_label=Some(@core.SessionTargetLabel("Edit Product: alpha")),
      client_request_id=Some(@core.ClientRequestId("req-start")),
      start_request_digest=None,
    ),
    @core.TurnSubmitted(
      turn_id=t1,
      prompt=@core.PromptText("fix finding"),
      owner~,
      client_request_id=None,
    ),
    @core.ToolActivityRecorded(
      turn_id=t1,
      name="Read",
      status=Completed,
      detail="README.md",
    ),
    @core.TurnCompleted(
      turn_id=t1,
      answer="done",
      structured_output=Some({ "ok": true }),
      usage=Some(usage),
      cumulative_baseline=None,
    ),
    @core.VerificationAttached(
      turn_id=t1,
      proposal_id=Some(p1),
      report~,
      admission=Some(Eligible),
    ),
    @core.SessionClosed,
  ]
  for ev in events {
    let encoded = codec.encode(ev)
    let decoded = codec.decode_encoded(encoded)
    @expect.expect(decoded).to_equal(ev)
  }

  // Negative decoding cases MUST raise MalformedPayload
  let started_type = @eventing.EventType("agent.session.started")
  let completed_type = @eventing.EventType("agent.turn.completed")
  let missing_target = try {
    let _ = codec.decode(
      started_type,
      @eventing.Payload::Json({
        "session_id": "s1",
        "provider_id": "claude",
        "mutation_policy": "ReadOnly",
        "action_id": "general",
      }),
    )
    false
  } catch {
    @eventing.MalformedPayload(..) => true
    _ => false
  }
  let bad_action_id_type = try {
    let _ = codec.decode(
      started_type,
      @eventing.Payload::Json({
        "session_id": "s1",
        "provider_id": "claude",
        "mutation_policy": "ReadOnly",
        "action_id": 123,
        "target": { "Workspace": { "workspace_id": "ws" } },
      }),
    )
    false
  } catch {
    @eventing.MalformedPayload(..) => true
    _ => false
  }
  let multi_key_subject = try {
    let _ = codec.decode(
      started_type,
      @eventing.Payload::Json({
        "session_id": "s1",
        "provider_id": "claude",
        "mutation_policy": "ReadOnly",
        "action_id": "general",
        "target": {
          "Workspace": { "workspace_id": "a" },
          "DocumentPath": { "workspace_id": "b", "path": "x" },
        },
      }),
    )
    false
  } catch {
    @eventing.MalformedPayload(..) => true
    _ => false
  }
  let bad_cost_type = try {
    let _ = codec.decode(
      completed_type,
      @eventing.Payload::Json({
        "turn_id": "t1",
        "answer": "ok",
        "usage": {
          "input_tokens": "10",
          "cached_input_tokens": "0",
          "output_tokens": "5",
          "cost_usd": 0.05,
          "scope": "TurnDelta",
        },
      }),
    )
    false
  } catch {
    @eventing.MalformedPayload(..) => true
    _ => false
  }
  let fractional_tokens = try {
    let _ = codec.decode(
      completed_type,
      @eventing.Payload::Json({
        "turn_id": "t1",
        "answer": "ok",
        "usage": {
          "input_tokens": 1.5,
          "cached_input_tokens": 0,
          "output_tokens": 5,
          "scope": "TurnDelta",
        },
      }),
    )
    false
  } catch {
    @eventing.MalformedPayload(..) => true
    _ => false
  }
  @expect.expect_all(s => {
    s.expect(missing_target).to_be_true()
    s.expect(bad_action_id_type).to_be_true()
    s.expect(multi_key_subject).to_be_true()
    s.expect(bad_cost_type).to_be_true()
    s.expect(fractional_tokens).to_be_true()
  })
}

///|
test "SessionTargetLabel enforces Unicode scalar bounds and codec rejects ambiguous context_preparation" {
  // Unicode scalar boundaries (79 / 80 / 81) including non-BMP characters (🚀).
  let s79 = "🚀".repeat(79)
  let s80 = "🚀".repeat(80)
  let s81 = "🚀".repeat(81)
  let l79 = @core.SessionTargetLabel(s79)
  let l80 = @core.SessionTargetLabel(s80)
  let l81_err = try {
    ignore(@core.SessionTargetLabel(s81))
    false
  } catch {
    @core.TooLong(max_length=80, actual_length=81, ..) => true
    _ => false
  }
  let sanitized_81 = @core.SessionTargetLabel::from_sanitized(
    " \n\t" + s81 + "\r ",
  )
  let empty_sanitized = @core.SessionTargetLabel::from_sanitized("\n\t\r ")

  // Legacy SessionStarted JSON omitting `target_label` decodes cleanly with `None`.
  let codec = @core.session_event_codec()
  let started_type = @eventing.EventType("agent.session.started")
  let legacy_started = codec.decode(
    started_type,
    @eventing.Payload::Json({
      "session_id": "sess-old",
      "provider_id": "claude",
      "mutation_policy": "ReadOnly",
      "action_id": "assist-form",
      "target": { "Workspace": { "workspace_id": "ws-1" } },
      "client_request_id": @json.Json::null(),
    }),
  )
  let legacy_has_none_label = match legacy_started {
    @core.SessionStarted(target_label=None, ..) => true
    _ => false
  }
  // Encoding SessionStarted with target_label=None omits the key.
  let encoded_without_label = codec.encode(legacy_started)
  let omits_target_label_key = match encoded_without_label.payload() {
    Json(j) => !j.stringify().contains("target_label")
    _ => false
  }

  // F4: Disk codec MUST reject ambiguous multi-key context_preparation object.
  let prov_type = @eventing.EventType("agent.provenance.recorded")
  let multi_key_context_rejected = try {
    let _ = codec.decode(
      prov_type,
      @eventing.Payload::Json({
        "session_id": "sess-1",
        "provider_id": "claude",
        "context_preparation": {
          "FreshContext": { "proof_ref": "host:fresh:1" },
          "InheritedContext": { "parent_session": @json.Json::null() },
        },
      }),
    )
    false
  } catch {
    @eventing.MalformedPayload(..) => true
    _ => false
  }

  // SessionSummaryView folds target_label and latest ProvenanceRecorded (A -> B).
  let sid = @core.SessionId("sess-proj-prov")
  let pid = @core.ProviderId::claude()
  let prov_a = @core.SessionProvenance(
    session_id=sid,
    provider_id=pid,
    model=@core.ModelDescriptor(provider=pid, id=@core.ModelName("model-a")),
    context_preparation=FreshContext(
      proof_ref=@core.ContextProofRef("host:fresh:1"),
    ),
  )
  let prov_b = @core.SessionProvenance(
    session_id=sid,
    provider_id=pid,
    model=@core.ModelDescriptor(provider=pid, id=@core.ModelName("model-b")),
    context_preparation=InheritedContext(parent_session=Some(sid)),
  )
  let view = @core.session_summary_view()
  let mut summary = view.initial()
  let seq_events : Array[@core.SequencedSessionEvent] = [
    @core.SequencedSessionEvent(
      sequence=@core.SessionSequence(1L),
      event=@core.SessionStarted(
        session_id=sid,
        provider_id=pid,
        mutation_policy=ReadOnly,
        action_id=@core.ActionId::general(),
        target=@core.Workspace(workspace_id="ws-1"),
        target_label=Some(@core.SessionTargetLabel("New Product")),
        client_request_id=None,
        start_request_digest=None,
      ),
    ),
    @core.SequencedSessionEvent(
      sequence=@core.SessionSequence(2L),
      event=@core.ProvenanceRecorded(provenance=prov_a),
    ),
    @core.SequencedSessionEvent(
      sequence=@core.SessionSequence(3L),
      event=@core.ProvenanceRecorded(provenance=prov_b),
    ),
  ]
  for item in seq_events {
    summary = view.evolve(summary, item)
  }

  @expect.expect_all(s => {
    s.expect(l79.as_string()).to_equal(s79)
    s.expect(l80.as_string()).to_equal(s80)
    s.expect(l81_err).to_be_true()
    s.expect(sanitized_81).to_equal(Some(l80))
    s.expect(empty_sanitized).to_equal(None)
    s.expect(legacy_has_none_label).to_be_true()
    s.expect(omits_target_label_key).to_be_true()
    s.expect(multi_key_context_rejected).to_be_true()
    s
    .expect(summary.target_label().map(l => l.as_string()))
    .to_equal(Some("New Product"))
    s.expect(summary.provenance()).to_equal(Some(prov_b))
  })
}
