///|
fn make_id_gen() -> @eventing.IdGenerator {
  let counter = Ref(0)
  @eventing.IdGenerator(() => {
    counter.val += 1
    @eventing.EventId("evt-\{counter.val}") catch {
      _ => abort("invalid test event id")
    }
  })
}

///|
fn runtime_caps() -> @core.CapabilitySet {
  @core.CapabilitySet(
    stream_granularity=TokenDeltas,
    can_resume=true,
    structured_output=true,
    allowed_mutations=[ReadOnly, WorkspaceWrite],
    transport=LocalCli,
  )
}

///|
priv suberror BoomError {
  Boom
}

///|
priv struct FailOnceCheckpointStore {
  inner : @eventing_mem.InMemoryCheckpointStore
  fail_next : Ref[Bool]
}

///|
impl @eventing.CheckpointStore for FailOnceCheckpointStore with fn load(
  self,
  name,
) {
  self.inner.load_sync(name)
}

///|
impl @eventing.CheckpointStore for FailOnceCheckpointStore with fn save(
  self,
  name,
  pos,
) {
  if self.fail_next.val {
    self.fail_next.val = false
    raise @eventing.StorageError(reason="injected checkpoint save failure")
  }
  self.inner.save_sync(name, pos)
}

///|
async fn scenario_concurrent_turn_serialization() -> Unit {
  let store = @eventing_mem.InMemoryEventStore(
    clock=@eventing.Clock::fixed(@eventing.Timestamp::zero()),
  )
  let clock = @actors_rt.TestClock::new()
  @actors_rt.scope(clock~, async fn(scope) {
    let rt = SessionRuntime::start(scope, store~, id_generator=make_id_gen())
    let sid = @core.SessionId("sess-serial")
    let owner = @core.TurnOwner(instance_id="stable", run_nonce="r1")
    let ctx = CommandContext(
      correlation_id=Some(@eventing.CorrelationId("corr-1")),
    )
    // Concurrent initial StartSession dispatches to a brand-new SessionId must
    // serialize through the registry actor so only one DeciderActor spawns.
    let start_outcomes : Array[
      @eventing.CommandOutcome[
        @core.SessionState,
        @core.SessionEvent,
        @core.SessionRejection,
      ],
    ] = []
    @lander_rt.with_task_group(async fn(group) {
      let s1 = group.spawn(async fn() {
        rt.dispatch(
          sid,
          StartSession(
            session_id=sid,
            provider_id=@core.ProviderId::claude(),
            capabilities=runtime_caps(),
            policy_ceiling=ReadOnly,
            mutation_policy=ReadOnly,
            action_id=@core.ActionId::general(),
            target=Workspace(workspace_id="main"),
            target_label=None,
            client_request_id=None,
            start_request_digest=None,
          ),
          context=ctx,
        )
      })
      let s2 = group.spawn(async fn() {
        rt.dispatch(
          sid,
          StartSession(
            session_id=sid,
            provider_id=@core.ProviderId::claude(),
            capabilities=runtime_caps(),
            policy_ceiling=ReadOnly,
            mutation_policy=ReadOnly,
            action_id=@core.ActionId::general(),
            target=Workspace(workspace_id="main"),
            target_label=None,
            client_request_id=None,
            start_request_digest=None,
          ),
          context=ctx,
        )
      })
      start_outcomes.push(s1.wait())
      start_outcomes.push(s2.wait())
    })
    let start_accepted = start_outcomes
      .iter()
      .filter(o => o.is_accepted())
      .count()
    let start_rejected = start_outcomes
      .iter()
      .filter(o => o.rejection() is Some(SessionAlreadyStarted))
      .count()
    let outcomes : Array[
      @eventing.CommandOutcome[
        @core.SessionState,
        @core.SessionEvent,
        @core.SessionRejection,
      ],
    ] = []
    @lander_rt.with_task_group(async fn(group) {
      let t1 = group.spawn(async fn() {
        rt.dispatch(
          sid,
          SubmitTurn(
            turn_id=@core.TurnId("turn-a"),
            prompt=@core.PromptText("first"),
            owner~,
            client_request_id=None,
          ),
          context=ctx,
        )
      })
      let t2 = group.spawn(async fn() {
        rt.dispatch(
          sid,
          SubmitTurn(
            turn_id=@core.TurnId("turn-b"),
            prompt=@core.PromptText("second"),
            owner~,
            client_request_id=None,
          ),
          context=ctx,
        )
      })
      outcomes.push(t1.wait())
      outcomes.push(t2.wait())
    })
    let accepted = outcomes.iter().filter(o => o.is_accepted()).count()
    let rejected_active = outcomes
      .iter()
      .filter(o => o.rejection() is Some(TurnAlreadyActive(..)))
      .count()
    @expect.expect_all(s => {
      s.expect(start_accepted).to_equal(1)
      s.expect(start_rejected).to_equal(1)
      s.expect(accepted).to_equal(1)
      s.expect(rejected_active).to_equal(1)
    })
    rt.stop()
  })
}

///|
async fn scenario_mediator_fanout_and_failing_subscriber() -> Unit {
  let store = @eventing_mem.InMemoryEventStore(
    clock=@eventing.Clock::fixed(@eventing.Timestamp::zero()),
  )
  let clock = @actors_rt.TestClock::new()
  @actors_rt.scope(clock~, async fn(scope) {
    let rt = SessionRuntime::start(
      scope,
      store~,
      id_generator=make_id_gen(),
      failure_policy=RecordAndContinue,
    )
    let observed_versions : Array[Int64] = []
    let observed_corrs : Array[String] = []
    let middleware_hits = Ref(0)
    rt.use_sender_middleware(
      @med_async.before(async fn(_ctx, _env) {
        @lander_rt.pause()
        middleware_hits.val += 1
      }),
    )
    // First subscriber raises on every batch; second yields multiple times
    // (simulating a slow subscriber) and must still receive every committed
    // batch in strict commit order with correlation preserved.
    rt.subscribe(
      BatchSubscriber(async fn(_ctx, _batch) {
        @lander_rt.pause()
        raise Boom
      }),
    )
    rt.subscribe(
      BatchSubscriber(async fn(ctx, batch) {
        @lander_rt.pause()
        @lander_rt.pause()
        for ev in batch.events() {
          observed_versions.push(ev.stream_version().to_int64())
        }
        if ctx.correlation_id() is Some(c) {
          observed_corrs.push(c.as_string())
        }
      }),
    )
    let sid = @core.SessionId("sess-fanout")
    let owner = @core.TurnOwner(instance_id="stable", run_nonce="r1")
    let c1 = @eventing.CorrelationId("corr-start")
    let c2 = @eventing.CorrelationId("corr-turn")
    let c3 = @eventing.CorrelationId("corr-chunk")
    let t1 = @core.TurnId("turn-1")
    let _ = rt.dispatch(
      sid,
      StartSession(
        session_id=sid,
        provider_id=@core.ProviderId::codex(),
        capabilities=runtime_caps(),
        policy_ceiling=ReadOnly,
        mutation_policy=ReadOnly,
        action_id=@core.ActionId::general(),
        target=Workspace(workspace_id="main"),
        target_label=None,
        client_request_id=None,
        start_request_digest=None,
      ),
      context=CommandContext(correlation_id=Some(c1)),
    )
    let _ = rt.dispatch(
      sid,
      SubmitTurn(
        turn_id=t1,
        prompt=@core.PromptText("hello"),
        owner~,
        client_request_id=None,
      ),
      context=CommandContext(correlation_id=Some(c2)),
    )
    // Launch two concurrent chunk commits while the slow subscriber yields
    // across batches; strict version order [1, 2, 3, 4] must hold.
    @lander_rt.with_task_group(async fn(group) {
      let a = group.spawn(async fn() {
        rt.dispatch(
          sid,
          RecordStreamChunk(turn_id=t1, text="a"),
          context=CommandContext(correlation_id=Some(c3)),
        )
      })
      let b = group.spawn(async fn() {
        rt.dispatch(
          sid,
          RecordStreamChunk(turn_id=t1, text="b"),
          context=CommandContext(correlation_id=Some(c3)),
        )
      })
      let _ = a.wait()
      let _ = b.wait()
    })
    let failures = rt.publish_failures()
    @expect.expect_all(s => {
      s.expect(middleware_hits.val).to_equal(4)
      s.expect(observed_versions).to_equal([1L, 2L, 3L, 4L])
      s
      .expect(observed_corrs)
      .to_equal(["corr-start", "corr-turn", "corr-chunk", "corr-chunk"])
      s.expect(failures.length()).to_equal(4)
    })
    rt.stop()
  })
}

///|
async fn scenario_projection_restart_and_checkpoint_failure() -> Unit {
  let store = @eventing_mem.InMemoryEventStore(
    clock=@eventing.Clock::fixed(@eventing.Timestamp::zero()),
  )
  let sid = @core.SessionId("sess-proj")
  let owner = @core.TurnOwner(instance_id="stable", run_nonce="r1")
  let t1 = @core.TurnId("turn-1")
  let handle = @core.ExternalSessionHandle("thr-77")
  let usage = @core.Usage(
    input_tokens=150L,
    cached_input_tokens=30L,
    output_tokens=50L,
  )
  let fast_poll = @lander_core.TimeLimit::millis(10)
  // Run 1: commit a full turn and verify projection catches up even with an
  // injected checkpoint save failure after view application.
  let fail_cp : FailOnceCheckpointStore = {
    inner: @eventing_mem.InMemoryCheckpointStore(),
    fail_next: Ref(true),
  }
  let clock1 = @actors_rt.TestClock::new()
  @actors_rt.scope(clock=clock1, async fn(scope) {
    let rt1 = SessionRuntime::start_with_checkpoints(
      scope,
      store~,
      checkpoints=fail_cp,
      id_generator=make_id_gen(),
      poll_interval=fast_poll,
    )
    let _ = rt1.dispatch(
      sid,
      StartSession(
        session_id=sid,
        provider_id=@core.ProviderId::codex(),
        capabilities=runtime_caps(),
        policy_ceiling=ReadOnly,
        mutation_policy=ReadOnly,
        action_id=@core.ActionId::general(),
        target=Workspace(workspace_id="main"),
        target_label=None,
        client_request_id=None,
        start_request_digest=None,
      ),
    )
    let _ = rt1.dispatch(
      sid,
      SubmitTurn(
        turn_id=t1,
        prompt=@core.PromptText("check"),
        owner~,
        client_request_id=None,
      ),
    )
    let _ = rt1.dispatch(sid, CaptureExternalHandle(turn_id=t1, handle~))
    let _ = rt1.dispatch(sid, RecordStreamChunk(turn_id=t1, text="hello "))
    let _ = rt1.dispatch(sid, RecordStreamChunk(turn_id=t1, text="world"))
    let _ = rt1.dispatch(
      sid,
      CompleteTurn(
        turn_id=t1,
        answer="hello world",
        structured_output=None,
        usage=Some(usage),
      ),
    )
    rt1.wake_projections()
    clock1.advance(@lander_core.TimeLimit::millis(500))
    @lander_rt.pause()
    rt1.wake_projections()
    clock1.advance(@lander_core.TimeLimit::millis(500))
    @lander_rt.pause()
    guard rt1.transcript(sid) is Some(tview) else {
      fail("expected projected transcript in run 1")
    }
    guard tview.turns().length() == 1 else { fail("expected 1 projected turn") }
    @expect.expect_all(s => {
      s.expect(tview.last_committed_sequence()).to_equal(6L)
      s.expect(tview.turns()[0].streamed_text()).to_equal("hello world")
      s.expect(tview.total_usage().input_tokens()).to_equal(150L)
    })
    rt1.stop()
  })
  // Build an independent authoritative fold directly from the EventStore.
  let raw_events = store.read_stream_sync(
    session_stream_id(sid),
    options=@eventing.ReadStreamOptions::default(),
  )
  let codec = @core.session_event_codec()
  let s_view = @core.session_summary_view()
  let t_view = @core.session_transcript_view()
  let mut expected_summary = s_view.initial()
  let mut expected_transcript = t_view.initial()
  for raw in raw_events {
    let ev = codec.decode(raw.event_type(), raw.data())
    let seq = @core.SessionSequence(raw.stream_version().to_int64())
    let item = @core.SequencedSessionEvent(sequence=seq, event=ev)
    expected_summary = s_view.evolve(expected_summary, item)
    expected_transcript = t_view.evolve(expected_transcript, item)
  }
  // Run 2: restart a fresh runtime with empty in-memory views against the same
  // EventStore; fresh zero-position cursor replays the full authoritative log.
  let clock2 = @actors_rt.TestClock::new()
  @actors_rt.scope(clock=clock2, async fn(scope) {
    let rt2 = SessionRuntime::start(
      scope,
      store~,
      id_generator=make_id_gen(),
      poll_interval=fast_poll,
    )
    rt2.wake_projections()
    clock2.advance(@lander_core.TimeLimit::millis(50))
    @lander_rt.pause()
    guard rt2.summary(sid) is Some(summary) else {
      fail("expected projected summary after restart")
    }
    guard rt2.transcript(sid) is Some(transcript) else {
      fail("expected projected transcript after restart")
    }
    @expect.expect_all(s => {
      s.expect(summary).to_equal(expected_summary)
      s.expect(transcript).to_equal(expected_transcript)
    })
    rt2.stop()
  })
}
