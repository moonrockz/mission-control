///|
fn non_neg_mod(x : Int32, m : Int32) -> Int32 {
  let r = x % m
  if r < 0 {
    r + m
  } else {
    r
  }
}

///|
#derive(Debug)
priv struct ValidSlug {
  value : String
}

///|
impl @quickcheck.Arbitrary for ValidSlug with fn arbitrary(size, state) {
  let n : Int32 = @quickcheck.Arbitrary::arbitrary(size, state)
  let suffix = non_neg_mod(n, 10000)
  let prefix = match suffix % 3 {
    0 => "claude"
    1 => "codex"
    _ => "prov"
  }
  { value: "\{prefix}-\{suffix}", }
}

///|
impl @shrink.Shrink for ValidSlug with fn shrink(self) {
  if self.value == "a" {
    Iter::empty()
  } else {
    Iter::singleton({ value: "a", })
  }
}

///|
#derive(Debug)
priv struct ArbitraryPrompt {
  value : String
}

///|
impl @quickcheck.Arbitrary for ArbitraryPrompt with fn arbitrary(size, state) {
  let n : Int32 = @quickcheck.Arbitrary::arbitrary(size, state)
  let mag = non_neg_mod(n, 1000)
  let value = match mag % 4 {
    0 => "-flag-like prompt \{mag} with spaces"
    1 => "--double-dash \{mag}"
    2 => "plain prompt \{mag}"
    _ => "  leading spaces -x \{mag}  "
  }
  { value, }
}

///|
impl @shrink.Shrink for ArbitraryPrompt with fn shrink(self) {
  if self.value == "-a" {
    Iter::empty()
  } else {
    Iter::singleton({ value: "-a", })
  }
}

///|
#derive(Debug)
priv struct NonNegTriple {
  a : Int64
  b : Int64
  c : Int64
}

///|
impl @quickcheck.Arbitrary for NonNegTriple with fn arbitrary(size, state) {
  let x : Int32 = @quickcheck.Arbitrary::arbitrary(size, state)
  let y : Int32 = @quickcheck.Arbitrary::arbitrary(size, state)
  let z : Int32 = @quickcheck.Arbitrary::arbitrary(size, state)
  let a = non_neg_mod(x, 10000).to_int64()
  let b = non_neg_mod(y, 10000).to_int64()
  let c = non_neg_mod(z, 10000).to_int64()
  { a, b, c, }
}

///|
impl @shrink.Shrink for NonNegTriple with fn shrink(self) {
  @shrink.Shrink::shrink((self.a, self.b, self.c))
  .filter(t => t.0 >= 0L && t.1 >= 0L && t.2 >= 0L)
  .map(t => { a: t.0, b: t.1, c: t.2, })
}

///|
test "law: validated identifiers round-trip losslessly" {
  @expect.for_all(count=60, max_size=20, seed=2026120810, (slug : ValidSlug) => {
    let pid = @agents_core.ProviderId(slug.value)
    let sid = @agents_core.SessionId("sess-\{slug.value}")
    let tid = @agents_core.TurnId("turn-\{slug.value}")
    let aid = @agents_core.ActionId("action-\{slug.value}")
    let cid = @agents_core.ClientRequestId("req-\{slug.value}")
    let handle = @agents_core.ExternalSessionHandle("ext-\{slug.value}")
    let model = @agents_core.ModelName("m-\{slug.value}")
    let wd = @agents_core.WorkingDir("/ws/\{slug.value}")
    @expect.expect_all(s => {
      s.expect(pid.as_string()).to_equal(slug.value)
      s.expect(@agents_core.ProviderId(pid.as_string())).to_equal(pid)
      s.expect(@agents_core.SessionId(sid.as_string())).to_equal(sid)
      s.expect(@agents_core.TurnId(tid.as_string())).to_equal(tid)
      s.expect(@agents_core.ActionId(aid.as_string())).to_equal(aid)
      s.expect(@agents_core.ClientRequestId(cid.as_string())).to_equal(cid)
      s
      .expect(@agents_core.ExternalSessionHandle(handle.as_string()))
      .to_equal(handle)
      s.expect(@agents_core.ModelName(model.as_string())).to_equal(model)
      s.expect(@agents_core.WorkingDir(wd.as_string())).to_equal(wd)
    })
  })
}

///|
test "law: model and effort survive both RPC turn codecs" {
  @expect.for_all(count=50, max_size=20, seed=2026121201, (slug : ValidSlug) => {
    let levels : Array[@app_contracts.AgentEffortDto?] = [
      None,
      Some(Low),
      Some(Medium),
      Some(High),
    ]
    for effort in levels {
      let model = Some(slug.value)
      let start : @app_contracts.StartAgentSessionRequest = {
        view_context: Some(slug.value),
        provider_id: None,
        workspace_id: "ws",
        action: None,
        target: None,
        mutation_policy: None,
        prompt: "Check",
        model,
        effort,
        client_request_id: None,
      }
      let follow : @app_contracts.SendAgentTurnRequest = {
        session_id: "sid",
        prompt: "Continue",
        model,
        effort,
        client_request_id: None,
      }
      let a : @app_contracts.StartAgentSessionRequest = @json.from_json(
        start.to_json(),
      )
      let b : @app_contracts.SendAgentTurnRequest = @json.from_json(
        follow.to_json(),
      )
      @expect.expect(a).to_equal(start)
      @expect.expect(b).to_equal(follow)
    }
  })
}

///|
test "law: CapabilitySet ceiling intersection never exceeds trusted ceiling" {
  let all_policies : Array[@agents_core.MutationPolicy] = [
    ReadOnly,
    WorkspaceWrite,
    IsolatedWorktree,
  ]
  @expect.for_all(count=60, max_size=20, seed=2026120811, (
    bits : (Bool, Bool, Bool, Int32),
  ) => {
    let allowed : Array[@agents_core.MutationPolicy] = []
    if bits.0 {
      allowed.push(ReadOnly)
    }
    if bits.1 {
      allowed.push(WorkspaceWrite)
    }
    if bits.2 {
      allowed.push(IsolatedWorktree)
    }
    let idx = non_neg_mod(bits.3, 3)
    let ceiling = all_policies[idx]
    let caps = @agents_core.CapabilitySet(
      stream_granularity=TokenDeltas,
      can_resume=true,
      structured_output=true,
      allowed_mutations=ReadOnlyArray::from_array(allowed),
      transport=LocalCli,
    )
    let effective = caps.effective_allowed_mutations(ceiling)
    for p in effective {
      @expect.expect(p.is_within_ceiling(ceiling)).to_be_true()
      @expect.expect(caps.supports_mutation(p)).to_be_true()
    }
    if ceiling == ReadOnly {
      @expect.expect(effective.contains(WorkspaceWrite)).to_be_false()
      @expect.expect(effective.contains(IsolatedWorktree)).to_be_false()
    }
  })
}

///|
test "law: monotonic cumulative Usage snapshots telescope and regressions emit BaselineReset" {
  @expect.for_all(count=60, max_size=20, seed=2026120812, (
    pair : (NonNegTriple, NonNegTriple),
  ) => {
    let (d1, d2) = pair
    let in1 = d1.a + d1.b + 1L
    let cache1 = d1.b + 1L
    let out1 = d1.c + 1L
    let in2 = in1 + d2.a + d2.b
    let cache2 = cache1 + d2.b
    let out2 = out1 + d2.c
    let snap1 = @agents_core.Usage(
      input_tokens=in1,
      cached_input_tokens=cache1,
      output_tokens=out1,
      scope=CumulativeSessionSnapshot,
    )
    let snap2 = @agents_core.Usage(
      input_tokens=in2,
      cached_input_tokens=cache2,
      output_tokens=out2,
      scope=CumulativeSessionSnapshot,
    )
    let (delta1, base1, reset1) = snap1.normalize_against_baseline(None)
    let (delta2, base2, reset2) = snap2.normalize_against_baseline(base1)
    let summed = delta1.add(delta2)
    // Regressing cached_input_tokens below snap1 must trigger BaselineReset
    let regressed = @agents_core.Usage(
      input_tokens=in2,
      cached_input_tokens=cache1 - 1L,
      output_tokens=out2,
      scope=CumulativeSessionSnapshot,
    )
    let (reg_delta, _, reg_flag) = regressed.normalize_against_baseline(base1)
    @expect.expect_all(s => {
      s.expect(reset1).to_be_false()
      s.expect(reset2).to_be_false()
      s
      .expect(delta1.cached_input_tokens() <= delta1.input_tokens())
      .to_be_true()
      s
      .expect(delta2.cached_input_tokens() <= delta2.input_tokens())
      .to_be_true()
      s.expect(summed.input_tokens()).to_equal(in2)
      s.expect(summed.cached_input_tokens()).to_equal(cache2)
      s.expect(summed.output_tokens()).to_equal(out2)
      s.expect(base2).to_equal(Some(snap2))
      s.expect(reg_flag).to_be_true()
      s.expect(reg_delta.note()).to_equal(Some(@agents_core.BaselineReset))
    })
  })
}

///|
test "law: watermarked session projections are idempotent under overlapping replays" {
  let sid = @agents_core.SessionId("sess-law")
  let pid = @agents_core.ProviderId::codex()
  let t1 = @agents_core.TurnId("turn-1")
  let owner = @agents_core.TurnOwner(instance_id="inst", run_nonce="n1")
  let handle = @agents_core.ExternalSessionHandle("ext-1")
  let usage = @agents_core.Usage(
    input_tokens=50L,
    cached_input_tokens=10L,
    output_tokens=20L,
  )
  let seq_events : Array[@agents_core.SequencedSessionEvent] = [
    @agents_core.SequencedSessionEvent(
      sequence=@agents_core.SessionSequence(1L),
      event=@agents_core.SessionStarted(
        session_id=sid,
        provider_id=pid,
        mutation_policy=ReadOnly,
        action_id=@agents_core.ActionId::general(),
        target=@agents_core.Workspace(workspace_id="ws"),
        target_label=None,
        client_request_id=None,
        start_request_digest=None,
      ),
    ),
    @agents_core.SequencedSessionEvent(
      sequence=@agents_core.SessionSequence(2L),
      event=@agents_core.TurnSubmitted(
        turn_id=t1,
        prompt=@agents_core.PromptText("hello"),
        owner~,
        client_request_id=None,
      ),
    ),
    @agents_core.SequencedSessionEvent(
      sequence=@agents_core.SessionSequence(3L),
      event=@agents_core.ExternalHandleCaptured(turn_id=t1, handle~),
    ),
    @agents_core.SequencedSessionEvent(
      sequence=@agents_core.SessionSequence(4L),
      event=@agents_core.TextChunkRecorded(turn_id=t1, text="abc"),
    ),
    @agents_core.SequencedSessionEvent(
      sequence=@agents_core.SessionSequence(5L),
      event=@agents_core.TextChunkRecorded(turn_id=t1, text="def"),
    ),
    @agents_core.SequencedSessionEvent(
      sequence=@agents_core.SessionSequence(6L),
      event=@agents_core.TurnCompleted(
        turn_id=t1,
        answer="abcdef",
        structured_output=None,
        usage=Some(usage),
        cumulative_baseline=None,
      ),
    ),
  ]
  let summary_proj = @agents_core.session_summary_view()
  let transcript_proj = @agents_core.session_transcript_view()
  let full_summary = seq_events.fold(init=summary_proj.initial(), (st, ev) => {
    summary_proj.evolve(st, ev)
  })
  let full_transcript = seq_events.fold(init=transcript_proj.initial(), (st, ev) => {
    transcript_proj.evolve(st, ev)
  })
  @expect.for_all(count=40, max_size=20, seed=2026120813, (split_raw : Int32) => {
    let split = non_neg_mod(split_raw, seq_events.length()) + 1
    let mut sum_st = summary_proj.initial()
    let mut tr_st = transcript_proj.initial()
    for i = 0; i < split; i = i + 1 {
      sum_st = summary_proj.evolve(sum_st, seq_events[i])
      tr_st = transcript_proj.evolve(tr_st, seq_events[i])
    }
    for ev in seq_events {
      sum_st = summary_proj.evolve(sum_st, ev)
      tr_st = transcript_proj.evolve(tr_st, ev)
    }
    @expect.expect_all(s => {
      s.expect(sum_st).to_equal(full_summary)
      s.expect(tr_st).to_equal(full_transcript)
    })
  })
}

///|
test "law: session_event_codec round-trips all 17 SessionEvent variants losslessly" {
  let codec = @agents_core.session_event_codec()
  @expect.for_all(count=30, max_size=20, seed=2026120814, (
    pair : (NonNegTriple, ValidSlug),
  ) => {
    let (t, slug) = pair
    let sid = @agents_core.SessionId("s-\{slug.value}")
    let pid = @agents_core.ProviderId(slug.value)
    let tid = @agents_core.TurnId("t-\{slug.value}")
    let prop_id = @agents_core.ProposalId("p-\{slug.value}")
    let owner = @agents_core.TurnOwner(instance_id="srv", run_nonce="r1")
    let handle = @agents_core.ExternalSessionHandle("h-\{slug.value}")
    let binding = @agents_core.WorktreeBinding(
      checkout_root="/wt/\{slug.value}",
      base_workspace="/repo",
    )
    let input = t.a + t.b
    let cost = @numerics.Decimal("\{t.c % 100}.0025")
    let usage = @agents_core.Usage(
      input_tokens=input,
      cached_input_tokens=t.b,
      output_tokens=t.c,
      cost_usd=Some(cost),
      scope=TurnDelta,
      note=Some(BaselineReset),
    )
    let proposal = @agents_core.Proposal(
      proposal_id=prop_id,
      turn_id=tid,
      target_path="docs/a.md",
      base_fingerprint=Some("fp0"),
      content_digest="sha256:abc",
      summary="fix",
      proposed_content="body",
    )
    let report = @agents_core.VerificationReport(
      status=Passed,
      checks=[
        @agents_core.VerificationCheck(
          id="c1",
          domain=Okf,
          status=Passed,
          message="ok",
        ),
      ],
      score_delta=Some(
        @agents_core.ScoreDelta(
          before=@numerics.Decimal("70.0"),
          after=@numerics.Decimal("90.5"),
          resolved_findings=@agents_core.NonNegCount(1),
          new_findings=@agents_core.NonNegCount(0),
        ),
      ),
    )
    let all_events : Array[@agents_core.SessionEvent] = [
      @agents_core.SessionStarted(
        session_id=sid,
        provider_id=pid,
        mutation_policy=ReadOnly,
        action_id=@agents_core.ActionId::general(),
        target=@agents_core.DocumentPath(workspace_id="ws", path="docs/a.md"),
        target_label=None,
        client_request_id=Some(@agents_core.ClientRequestId("req-1")),
        start_request_digest=None,
      ),
      @agents_core.TurnSubmitted(
        turn_id=tid,
        prompt=@agents_core.PromptText("prompt-\{slug.value}"),
        owner~,
        client_request_id=None,
      ),
      @agents_core.TextChunkRecorded(turn_id=tid, text="chunk"),
      @agents_core.ReasoningChunkRecorded(turn_id=tid, text="think"),
      @agents_core.ToolActivityRecorded(
        turn_id=tid,
        name="Read",
        status=Completed,
        detail="README.md",
      ),
      @agents_core.ExternalHandleCaptured(turn_id=tid, handle~),
      @agents_core.WorktreeBound(turn_id=tid, binding~),
      @agents_core.ProposalRecorded(turn_id=tid, proposal~),
      @agents_core.TurnCompleted(
        turn_id=tid,
        answer="ans-\{slug.value}",
        structured_output=Some({ "ok": true }),
        usage=Some(usage),
        cumulative_baseline=None,
      ),
      @agents_core.TurnFailed(
        turn_id=tid,
        reason="boom",
        usage=None,
        cumulative_baseline=None,
      ),
      @agents_core.CancelRequested(turn_id=tid),
      @agents_core.TurnCancelled(
        turn_id=tid,
        usage=None,
        cumulative_baseline=None,
      ),
      @agents_core.TurnInterrupted(
        turn_id=tid,
        reason="orphan",
        usage=None,
        cumulative_baseline=None,
      ),
      @agents_core.VerificationAttached(
        turn_id=tid,
        proposal_id=Some(prop_id),
        report~,
        admission=Some(Eligible),
      ),
      @agents_core.ProposalApplyStarted(
        turn_id=tid,
        proposal_id=prop_id,
        target_path="docs/a.md",
        content_digest="sha256:abc",
      ),
      @agents_core.ProposalApplied(
        turn_id=tid,
        proposal_id=prop_id,
        applied_fingerprint="fp1",
      ),
      @agents_core.SessionClosed,
    ]
    for ev in all_events {
      let encoded = codec.encode(ev)
      let decoded = codec.decode_encoded(encoded)
      @expect.expect(decoded).to_equal(ev)
    }
  })
}

///|
test "law: Claude and Codex argument builders preserve prompt separator, worktree rules, and fail-closed flags" {
  @expect.for_all(count=50, max_size=20, seed=2026120815, (
    tuple : (ArbitraryPrompt, ValidSlug, Int32, Bool),
  ) => {
    let (prompt, slug, policy_raw, with_resume) = tuple
    let policy : @agents_core.MutationPolicy = match
      non_neg_mod(policy_raw, 3) {
      0 => ReadOnly
      1 => WorkspaceWrite
      _ => IsolatedWorktree
    }
    let handle : @agents_core.ExternalSessionHandle? = if with_resume {
      Some(@agents_core.ExternalSessionHandle("h-\{slug.value}"))
    } else {
      None
    }
    let binding = @agents_core.WorktreeBinding(
      checkout_root="/tmp/wt-\{slug.value}",
      base_workspace="/repo",
    )
    let ctx = @agents_core.ContextPacket(
      action_id=@agents_core.ActionId::general(),
      target=@agents_core.Workspace(workspace_id="ws"),
      prompt=@agents_core.PromptText(prompt.value),
    )
    let req = @agents_core.TurnRequest(
      turn_id=@agents_core.TurnId("turn-1"),
      context=ctx,
      mutation_policy=policy,
      working_dir=@agents_core.WorkingDir("/repo"),
      external_handle=handle,
      worktree_binding=if policy == IsolatedWorktree && with_resume {
        Some(binding)
      } else {
        None
      },
    )
    match policy {
      IsolatedWorktree => {
        let claude_rejected = try {
          let _ = @claude.build_args(req)
          false
        } catch {
          @claude.UnsupportedMutationPolicy(IsolatedWorktree) => true
          @claude.UnsupportedMutationPolicy(_) => false
        }
        @expect.expect(claude_rejected).to_be_true()
      }
      ReadOnly | WorkspaceWrite => {
        let c_args = @claude.build_args(req).iter().collect()
        let c_len = c_args.length()
        guard c_len >= 2 else { fail("claude args too short") }
        @expect.expect_all(s => {
          s.expect(c_args.contains("--restricted")).to_be_true()
          s.expect(c_args.contains("--strict-mcp-config")).to_be_true()
          s.expect(c_args.contains("--disable-slash-commands")).to_be_true()
          s.expect(c_args.contains("--include-partial-messages")).to_be_true()
          s.expect(c_args[c_len - 2]).to_equal("--")
          s.expect(c_args[c_len - 1]).to_equal(prompt.value)
        })
      }
    }
    let x_args = @codex.build_args(req).iter().collect()
    let x_len = x_args.length()
    guard x_len >= 6 else { fail("codex args too short") }
    let mut json_idx = -1
    let mut resume_idx = -1
    for i = 0; i < x_len; i = i + 1 {
      if x_args[i] == "--json" {
        json_idx = i
      }
      if x_args[i] == "resume" {
        resume_idx = i
      }
    }
    @expect.expect_all(s => {
      s.expect(x_args[0]).to_equal("exec")
      s.expect(x_args[1]).to_equal("-s")
      s.expect(x_args[3]).to_equal("-C")
      s.expect(x_args.contains("--skip-git-repo-check")).to_be_true()
      s.expect(x_args.contains("--ignore-rules")).to_be_true()
      if policy == IsolatedWorktree && !with_resume {
        s.expect(x_args.contains("--worktree")).to_be_true()
      } else {
        s.expect(x_args.contains("--worktree")).to_be_false()
      }
      if policy == IsolatedWorktree && with_resume {
        s.expect(x_args[4]).to_equal(binding.checkout_root())
      }
      s.expect(x_args[x_len - 2]).to_equal("--")
      s.expect(x_args[x_len - 1]).to_equal(prompt.value)
      if with_resume {
        s.expect(json_idx >= 0 && resume_idx > json_idx).to_be_true()
      }
    })
  })
}

///|
test "law: Codex classifier always caps cached_input_tokens at input_tokens and tolerates unknown events" {
  @expect.for_all(count=50, max_size=20, seed=2026120816, (
    pair : (NonNegTriple, ValidSlug),
  ) => {
    let (t, slug) = pair
    let clf = @codex.CodexStreamClassifier()
    let unknown_line = "{\"type\":\"future.\{slug.value}\",\"v\":1}"
    let _ = clf.feed_line(unknown_line)
    let _ = clf.feed_line(
      "{\"type\":\"item.completed\",\"item\":{\"id\":\"m1\",\"type\":\"agent_message\",\"text\":\"ok\"}}",
    )
    let _ = clf.feed_line(
      "{\"type\":\"turn.completed\",\"usage\":{\"input_tokens\":\{t.a},\"cached_input_tokens\":\{t.b},\"output_tokens\":\{t.c}}}",
    )
    let outcome = clf.finish(exit_code=0)
    @expect.expect(outcome.status()).to_equal(@agents_core.Completed)
    guard outcome.usage() is Some(u) else { fail("expected usage") }
    @expect.expect_all(s => {
      s.expect(u.scope()).to_equal(@agents_core.CumulativeSessionSnapshot)
      s.expect(u.cached_input_tokens() <= u.input_tokens()).to_be_true()
      s.expect(u.input_tokens()).to_equal(t.a)
      s.expect(u.output_tokens()).to_equal(t.c)
    })
  })
}

///|
test "law: agent CLI JSONL v0.1.0 records round-trip as single lines with constructor-wrapper unions" {
  @expect.for_all(count=50, max_size=20, seed=2026120817, (
    pair : (NonNegTriple, ValidSlug),
  ) => {
    let (t, slug) = pair
    let text = "line1-\{slug.value}\n世界-\{t.a}"
    let ev_rec = @app_contracts.AgentEventRecord({
      session_id: "s-\{slug.value}",
      sequence: t.a + 1L,
      turn_id: Some("t-\{slug.value}"),
      payload: TextDelta(turn_id="t-\{slug.value}", text~),
    })
    let res_rec = @app_contracts.AgentTurnResultRecord(
      session_id="s-\{slug.value}",
      turn_id="t-\{slug.value}",
      status=match t.b % 4L {
        0L => Completed
        1L => Cancelled
        2L => Failed(reason="err-\{slug.value}")
        _ => Interrupted(reason="crash-\{slug.value}")
      },
      usage=Some({
        input_tokens: t.a + t.b,
        cached_input_tokens: t.b,
        output_tokens: t.c,
        cost_usd: None,
        note: Some(BaselineReset),
      }),
    )
    let line1 = @app_contracts.encode_agent_cli_record(ev_rec)
    let line2 = @app_contracts.encode_agent_cli_record(res_rec)
    let decoded_stream = @app_contracts.decode_agent_cli_turn_stream([
      line1, line2,
    ])
    guard decoded_stream.length() == 2 else { fail("expected 2 records") }
    @expect.expect_all(s => {
      s.expect(line1.contains("\n")).to_be_false()
      s.expect(line2.contains("\n")).to_be_false()
      s.expect(line1.contains("\"kind\"")).to_be_false()
      s.expect(line1.contains("\"type\"")).to_be_false()
      s.expect(line2.contains("\"kind\"")).to_be_false()
      s.expect(line2.contains("\"type\"")).to_be_false()
      s.expect(decoded_stream[0]).to_equal(ev_rec)
      s.expect(decoded_stream[1]).to_equal(res_rec)
    })
  })
}

///|
test "law: ApplyAgentProposalReply, AgentActionTargetDto, and decimal ScoreDelta round-trip losslessly" {
  @expect.for_all(count=50, max_size=20, seed=2026120818, (
    pair : (NonNegTriple, ValidSlug),
  ) => {
    let (t, slug) = pair
    let before_dec = @numerics.Decimal::from_int(t.a.to_int() % 100).add(
      @numerics.Decimal("0.25"),
    )
    let delta_dec = @numerics.Decimal("1.25")
    let after_dec = before_dec.add(delta_dec)
    let score_delta : @app_contracts.AgentScoreDeltaDto = {
      before: before_dec.to_string(),
      after: after_dec.to_string(),
      delta: delta_dec.to_string(),
      resolved_findings: (t.b % 10L).to_int(),
      new_findings: (t.c % 5L).to_int(),
    }
    let sd_round : @app_contracts.AgentScoreDeltaDto = @json.from_json(
      score_delta.to_json(),
    )
    let target : @app_contracts.AgentActionTargetDto = match t.a % 4L {
      0L =>
        DocumentPath(
          workspace_id="ws-\{slug.value}",
          path="docs/\{slug.value}.md",
        )
      1L =>
        FindingRef(
          workspace_id="ws-\{slug.value}",
          document_path="docs/\{slug.value}.md",
          document_fingerprint="fnv:\{t.a}:\{t.b}",
          rule_id="ears-\{slug.value}",
          part_id_or_ordinal="part-\{t.c % 8L}",
          occurrence_index=(t.b % 4L).to_int(),
        )
      2L =>
        DictionaryTarget(
          workspace_id="ws-\{slug.value}",
          graph_id=Some("urn:graph:\{slug.value}"),
        )
      _ =>
        RulePackTarget(
          workspace_id="ws-\{slug.value}",
          pack_path="rules/\{slug.value}.rego",
        )
    }
    let target_round : @app_contracts.AgentActionTargetDto = @json.from_json(
      target.to_json(),
    )
    let reply : @app_contracts.ApplyAgentProposalReply = match t.b % 7L {
      0L =>
        Applied(
          session_id="s-\{slug.value}",
          turn_id="turn-1",
          proposal_id="p-\{t.a}",
          target_path="docs/\{slug.value}.md",
          applied_fingerprint="fnv:\{t.c}",
        )
      1L =>
        StaleConflict(
          target_path="docs/\{slug.value}.md",
          expected_fingerprint=Some("fnv:\{t.a}"),
          current_fingerprint=Some("fnv:\{t.b}"),
          reason="changed",
        )
      2L => BlockedByVerification(proposal_id="p-\{t.a}", reason="failed")
      3L =>
        AlreadyApplied(
          proposal_id="p-\{t.a}",
          target_path="docs/\{slug.value}.md",
        )
      4L => NotFound(reason="missing-\{slug.value}")
      5L =>
        OutOfScope(
          target_path="outside/\{slug.value}.md",
          reason="out of scope",
        )
      _ => ApplyFailed(reason="io-\{slug.value}")
    }
    let reply_json = reply.to_json()
    let reply_round : @app_contracts.ApplyAgentProposalReply = @json.from_json(
      reply_json,
    )
    let cli_rec = @app_contracts.AgentProposalApplyRecord(reply)
    let cli_line = @app_contracts.encode_agent_cli_record(cli_rec)
    let cli_round = @app_contracts.decode_agent_cli_record(cli_line)
    @expect.expect_all(s => {
      s.expect(sd_round).to_equal(score_delta)
      s.expect(target_round).to_equal(target)
      s.expect(reply_round).to_equal(reply)
      s.expect(reply_json.stringify().contains("\"kind\"")).to_be_false()
      s.expect(reply_json.stringify().contains("\"type\"")).to_be_false()
      s.expect(cli_round).to_equal(cli_rec)
    })
  })
}

///|
test "law: AuthoringRelPath rejects traversal, .git, ADS colons, and Windows reserved segments across platforms" {
  @expect.for_all(count=50, max_size=20, seed=2026120821, (slug : ValidSlug) => {
    let bad_all = [
      "../\{slug.value}.md",
      "docs/../\{slug.value}.md",
      ".git/\{slug.value}",
      ".GIT/\{slug.value}",
      ".git./\{slug.value}",
      "GIT~1/\{slug.value}",
      "docs/\{slug.value}.md:stream",
      "/etc/\{slug.value}",
      "C:\\\{slug.value}.md",
    ]
    let bad_win = [
      "docs/\{slug.value}. ",
      "docs/\{slug.value}.",
      "docs/NUL",
      "docs/CON.md",
      "docs/COM1.txt",
    ]
    let mut all_rejected = true
    for p in bad_all {
      for plat in [@server_core.Linux, @server_core.MacOs, @server_core.Windows] {
        let ok = try {
          ignore(@server_core.AuthoringRelPath(p, plat))
          true
        } catch {
          _ => false
        }
        if ok {
          all_rejected = false
        }
      }
    }
    for p in bad_win {
      let ok = try {
        ignore(@server_core.AuthoringRelPath(p, @server_core.Windows))
        true
      } catch {
        _ => false
      }
      if ok {
        all_rejected = false
      }
    }
    // Case-folded alias of a valid path is rejected on MacOs and Windows.
    let lower_path = "docs/\{slug.value}.md"
    let upper_path = "DOCS/\{slug.value}.md"
    let auth = @server_core.AuthoringRelPath(lower_path, @server_core.Windows)
    let alias_refused_win = try {
      ignore(
        @server_core.check_proposal_in_action_scope(
          AuthorDocument,
          auth,
          upper_path,
          @server_core.Windows,
        ),
      )
      false
    } catch {
      CaseAliasConflict(..) => true
      _ => false
    }
    let alias_refused_mac = try {
      ignore(
        @server_core.check_proposal_in_action_scope(
          AuthorDocument,
          auth,
          upper_path,
          @server_core.MacOs,
        ),
      )
      false
    } catch {
      CaseAliasConflict(..) => true
      _ => false
    }
    @expect.expect_all(s => {
      s.expect(all_rejected).to_be_true()
      s.expect(alias_refused_win).to_be_true()
      s.expect(alias_refused_mac).to_be_true()
    })
  })
}

///|
test "law: pack_authoring_context exact UTF-8 byte budget boundary holds for Unicode payloads" {
  @expect.for_all(count=40, max_size=20, seed=2026120822, (slug : ValidSlug) => {
    let rel = @server_core.AuthoringRelPath(
      "docs/\{slug.value}.md",
      @server_core.Linux,
    )
    let target : @app_contracts.AgentActionTargetDto = DocumentPath(
      workspace_id="ws-law",
      path=rel.as_str(),
    )
    let content = "é".repeat(4 + slug.value.length())
    let baseline = @server_core.pack_authoring_context(
      @server_core.AuthoringContextInput(
        action=AuthorDocument,
        target~,
        target_rel_path=rel,
        prompt="revise",
        required_content=content,
        budget_bytes=65_536,
        include_proposal_schema=false,
      ),
    )
    let exact_bytes = baseline.used_bytes()
    // Exactly at budget succeeds.
    let at_budget = @server_core.pack_authoring_context(
      @server_core.AuthoringContextInput(
        action=AuthorDocument,
        target~,
        target_rel_path=rel,
        prompt="revise",
        required_content=content,
        budget_bytes=exact_bytes,
        include_proposal_schema=false,
      ),
    )
    // One byte under fails deterministically with ContextBudgetExceeded.
    let one_over_fails = try {
      ignore(
        @server_core.pack_authoring_context(
          @server_core.AuthoringContextInput(
            action=AuthorDocument,
            target~,
            target_rel_path=rel,
            prompt="revise",
            required_content=content,
            budget_bytes=exact_bytes - 1,
            include_proposal_schema=false,
          ),
        ),
      )
      false
    } catch {
      ContextBudgetExceeded(required_bytes~, budget_bytes~) =>
        required_bytes == exact_bytes && budget_bytes == exact_bytes - 1
      _ => false
    }
    @expect.expect_all(s => {
      s.expect(at_budget.used_bytes()).to_equal(exact_bytes)
      s.expect(one_over_fails).to_be_true()
    })
  })
}

///|
test "law: SessionTargetLabel::from_sanitized always yields bounded control-free labels" {
  @expect.for_all(count=40, max_size=40, seed=2026121301, (raw : String) => {
    match @agents_core.SessionTargetLabel::from_sanitized(raw) {
      None => ()
      Some(label) => {
        let s = label.as_string()
        let mut count = 0
        for ch in s {
          let code = ch.to_int()
          assert_true(code >= 0x20 && !(code >= 0x7F && code <= 0x9F))
          count += 1
        }
        assert_true(count >= 1 && count <= 80)
        assert_eq(@agents_core.SessionTargetLabel(s), label)
      }
    }
  })
}

///|
test "SessionTargetLabel rejects and strips C0, DEL, and C1 control boundaries" {
  let controls = [
    "\u{0000}", "\u{001F}", "\u{007F}", "\u{0080}", "\u{0085}", "\u{009F}",
  ]
  for ctrl in controls {
    let raw = "Edit" + ctrl + "Product"
    let rejected_as_control = try {
      ignore(@agents_core.SessionTargetLabel(raw))
      false
    } catch {
      @agents_core.ControlCharacter(..) => true
      _ => false
    }
    assert_true(rejected_as_control)
    assert_eq(
      @agents_core.SessionTargetLabel::from_sanitized(raw).map(l => {
        l.as_string()
      }),
      Some("EditProduct"),
    )
    assert_eq(@agents_core.SessionTargetLabel::from_sanitized(ctrl), None)
  }
  // Adjacent printable boundaries (`0x20`, `0x7E`, `0xA0`) remain valid.
  assert_eq(
    @agents_core.SessionTargetLabel("A ~ \u{00A0}Z").as_string(),
    "A ~ \u{00A0}Z",
  )
}
