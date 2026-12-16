///|
fn law_ts(ms : Int64) -> @app.UnixMillis {
  let clamped = if ms < 0L { 0L } else { ms }
  @app.UnixMillis::UnixMillis(clamped) catch {
    _ => panic()
  }
}

///|
fn law_cid(id : Int64) -> @core.CallId {
  let clamped = if id < 1L { 1L } else { id }
  @core.CallId(clamped) catch {
    _ => panic()
  }
}

///|
/// Generated sequence of supervisor events for testing totality and sliding
/// restart budget invariants across every reachable state.
#derive(Debug)
priv struct EventTrace {
  policy_pick : UInt32
  event_kinds : ReadOnlyArray[UInt32]
  deltas_ms : ReadOnlyArray[UInt32]
}

///|
impl @quickcheck.Arbitrary for EventTrace with fn arbitrary(size, state) {
  let (policy_pick, event_kinds, deltas_ms) : (
    UInt32,
    ReadOnlyArray[UInt32],
    ReadOnlyArray[UInt32],
  ) = @quickcheck.Arbitrary::arbitrary(size, state)
  { policy_pick, event_kinds, deltas_ms, }
}

///|
impl @shrink.Shrink for EventTrace with fn shrink(self) {
  @shrink.Shrink::shrink((self.policy_pick, self.event_kinds, self.deltas_ms)).map(p => {
      policy_pick: p.0,
      event_kinds: p.1,
      deltas_ms: p.2,
    },
  )
}

///|
fn policy_from_code(code : UInt32) -> @core.RestartPolicy {
  match (code % 3U).reinterpret_as_int() {
    0 => Transient
    1 => Permanent
    _ => Temporary
  }
}

///|
fn event_from_code(
  code : UInt32,
  next_call_id : Int64,
  active_hint : Int64,
  now : @core.WorkerTime,
) -> @core.SupervisorEvent {
  match (code % 14U).reinterpret_as_int() {
    0 => CallArrived(call_id=law_cid(next_call_id), priority=Batch, now~)
    1 => CallArrived(call_id=law_cid(next_call_id), priority=Interactive, now~)
    2 => CancelQueued(call_id=law_cid(active_hint))
    3 => HandshakeOk(now~)
    4 => SpawnOrHandshakeFailed(reason="spawn failed", now~)
    5 => CallFinished(call_id=law_cid(active_hint), now~)
    6 => WorkerExitedUnexpectedly(reason="unexpected eof", now~)
    7 => WorkerCrashedOrTimedOut(reason="crash", timed_out=false, now~)
    8 => WorkerCrashedOrTimedOut(reason="timeout", timed_out=true, now~)
    9 => BackoffElapsed(now~)
    10 => IdleExpired(now~)
    11 => ChildExitedOrKilled(now~)
    12 => FinalReply(call_id=law_cid(active_hint), now~)
    _ => StopRequested(now~)
  }
}

///|
test "law: WorkerSupervisor::step is total across every (state, event) pair and preserves invariants" {
  let budget = try! @core.RestartBudget(
    max_restarts=try! @core.RestartCount(3),
    window=try! @lander_core.TimeLimit::seconds(5),
    backoff=[
      try! @lander_core.TimeLimit::millis(100),
      try! @lander_core.TimeLimit::millis(300),
    ],
  )
  @expect.for_all(
    (trace : EventTrace) => {
      let policy = policy_from_code(trace.policy_pick)
      let spec = @core.WorkerSpec(
        restart_policy=policy,
        restart_budget=budget,
        idle_timeout=try! @lander_core.TimeLimit::seconds(2),
      )
      let mut sup = @core.WorkerSupervisor(spec=spec.policy())
      let mut now_ms = 1_000L
      let mut next_id = 1L
      let mut saw_stopped_escape = false
      let mut max_restarts_exceeded = false
      let mut early_backoff_stalled = false
      for i, kind in trace.event_kinds {
        let delta = if i < trace.deltas_ms.length() {
          (trace.deltas_ms[i] % 3_000U).to_int64()
        } else {
          100L
        }
        now_ms += delta
        let active_hint = match sup.state() {
          Busy(active_call~, ..) => active_call.to_int64()
          _ => if next_id > 1L { next_id - 1L } else { 1L }
        }
        let ev = event_from_code(
          kind,
          next_id,
          active_hint,
          @core.WorkerTime(now_ms),
        )
        if ev is CallArrived(..) {
          next_id += 1L
        }
        let was_stopped = sup.state() is Stopped
        let prev_state = sup.state()
        let prev_has_queue = !sup.queue().is_empty()
        let (next_sup, actions) = sup.step(ev)
        if was_stopped && !(next_sup.state() is Stopped) {
          saw_stopped_escape = true
        }
        if prev_state is Backoff(until~) &&
          ev is BackoffElapsed(now~) &&
          now.to_int64() < until.to_int64() &&
          prev_has_queue &&
          actions != [ScheduleBackoffRetry(until~)] {
          early_backoff_stalled = true
        }
        if !(policy is Temporary) &&
          next_sup.restart_timestamps().length() >
          budget.max_restarts().to_int() {
          max_restarts_exceeded = true
        }
        sup = next_sup
      }
      // After StopRequested + ChildExitedOrKilled, supervisor must end in Stopped
      let (stopping, _) = sup.step(
        StopRequested(now=@core.WorkerTime(now_ms + 10L)),
      )
      let (stopped, _) = match stopping.state() {
        Stopped => (stopping, ([] : ReadOnlyArray[@core.SupervisorAction]))
        _ =>
          stopping.step(ChildExitedOrKilled(now=@core.WorkerTime(now_ms + 20L)))
      }
      @expect.expect_all(s => {
        s
        .expect(saw_stopped_escape, label="Stopped is terminal")
        .to_equal(false)
        s
        .expect(max_restarts_exceeded, label="restart window bounded")
        .to_equal(false)
        s
        .expect(early_backoff_stalled, label="early backoff re-arms retry")
        .to_equal(false)
        s
        .expect(stopped.state() is Stopped, label="reaches Stopped")
        .to_equal(true)
      })
    },
    count=300,
    max_size=24,
    max_shrinks=200,
    seed=3101,
  )
}

///|
test "law: Escalated always recovers once the sliding window elapses" {
  @expect.for_all(
    (raw : (UInt32, UInt32, UInt32)) => {
      let max_r = 1 + (raw.0 % 4U).reinterpret_as_int()
      let win_ms = 500 + (raw.1 % 5_000U).reinterpret_as_int()
      let start_ms = 10_000L + (raw.2 % 50_000U).to_int64()
      let budget = try! @core.RestartBudget(
        max_restarts=try! @core.RestartCount(max_r),
        window=try! @lander_core.TimeLimit::millis(win_ms),
        backoff=[try! @lander_core.TimeLimit::millis(50)],
      )
      let spec = @core.WorkerSpec(
        restart_policy=Transient,
        restart_budget=budget,
      )
      let mut sup = @core.WorkerSupervisor(spec=spec.policy())
      let mut t = start_ms
      // Drive exactly max_r failures within the window
      for i in 0..<max_r {
        let (s1, _) = sup.step(
          CallArrived(
            call_id=law_cid((i + 1).to_int64()),
            priority=Batch,
            now=@core.WorkerTime(t),
          ),
        )
        let (s2, _) = s1.step(
          SpawnOrHandshakeFailed(reason="fail", now=@core.WorkerTime(t + 1L)),
        )
        sup = s2
        t += 60L
      }
      let in_escalated = sup.state() is Escalated
      // Just after the window elapses past the first failure, next call must recover
      let recover_t = start_ms + 1L + win_ms.to_int64()
      let (recovered, actions) = sup.step(
        CallArrived(
          call_id=law_cid((max_r + 10).to_int64()),
          priority=Batch,
          now=@core.WorkerTime(recover_t),
        ),
      )
      @expect.expect_all(s => {
        s.expect(in_escalated, label="entered Escalated").to_equal(true)
        s
        .expect(recovered.state() is Starting, label="recovered to Starting")
        .to_equal(true)
        s.expect(actions, label="emits SpawnWorker").to_equal([SpawnWorker])
      })
    },
    count=200,
    max_size=12,
    max_shrinks=100,
    seed=3102,
  )
}

///|
/// Generated frame payload case for round-trip and chunk-splitting laws.
#derive(Debug)
priv struct FrameCase {
  op_idx : UInt32
  workspace_suffix : UInt32
  force_rehash : Bool
  allow_ext : Bool
  chunk_size : UInt32
}

///|
impl @quickcheck.Arbitrary for FrameCase with fn arbitrary(size, state) {
  let (op_idx, workspace_suffix, force_rehash, allow_ext, chunk_size) : (
    UInt32,
    UInt32,
    Bool,
    Bool,
    UInt32,
  ) = @quickcheck.Arbitrary::arbitrary(size, state)
  { op_idx, workspace_suffix, force_rehash, allow_ext, chunk_size, }
}

///|
impl @shrink.Shrink for FrameCase with fn shrink(self) {
  @shrink.Shrink::shrink(
    (
      self.op_idx,
      self.workspace_suffix,
      self.force_rehash,
      self.allow_ext,
      self.chunk_size,
    ),
  ).map(p => {
    op_idx: p.0,
    workspace_suffix: p.1,
    force_rehash: p.2,
    allow_ext: p.3,
    chunk_size: p.4,
  })
}

///|
fn op_of_index(idx : UInt32) -> @core.WorkerOp {
  match (idx % 12U).reinterpret_as_int() {
    0 => ListWorkspaceIntent
    1 => ListWorkspaceDictionary
    2 => EvaluateWorkspaceSdlc
    3 => ReadScorecard
    4 => ReadResourceView
    5 => ReadRulePlan
    6 => ListWorkspaceKnowledge
    7 => ListProducts
    8 => PreviewProductDraft
    9 => ListWorkspaceProblems
    10 => ResolveEffortKinds
    _ => ListMilestoneDocuments
  }
}

///|
test "law: single-key wrapper JSON codec and length-prefixed framing round-trip across arbitrary chunk splits" {
  let codec = @core.JsonWorkerCodec()
  let limit = @core.FrameByteLimit::default()
  @expect.for_all(
    (fc : FrameCase) => {
      let root = try! @core.FolderPath("/tmp/ws-\{fc.workspace_suffix}", Linux)
      let req : @core.WorkerRequestEnvelope = Call(
        id=law_cid(1L + fc.workspace_suffix.to_int64()),
        request={
          op: op_of_index(fc.op_idx),
          workspace_id: @core.workspace_id_of(root),
          real_root: root,
          host_env: @core.HostEnv::empty(Linux),
          project_extensions: if fc.allow_ext {
            Allow
          } else {
            Deny
          },
          classifier_limits: @packs.RegoClassifierLimits::default(),
          rule_plan_limits: @core.RulePlanLimits::default(),
          search_limits: @core.WorkerSearchLimits::default(),
          generation: @core.WorkerGeneration::zero(),
          force_rehash: fc.force_rehash,
          payload: Json::object(
            Map([("idx", Json::number(fc.op_idx.to_double()))]),
          ),
        },
      )
      let payload = try! codec.encode_request(req)
      let framed = try! @core.encode_frame(payload, limit)
      let step = 1 + (fc.chunk_size % 37U).reinterpret_as_int()
      let mut acc = b""
      let decoded_frames : Array[Bytes] = []
      let mut pos = 0
      while pos < framed.length() {
        let end = if pos + step > framed.length() {
          framed.length()
        } else {
          pos + step
        }
        let buf = Buffer()
        buf.write_bytesview(acc[:])
        buf.write_bytesview(framed[pos:end])
        let (ready, rest) = try! @core.extract_frames(buf.to_bytes(), limit)
        for f in ready {
          decoded_frames.push(f)
        }
        acc = rest
        pos = end
      }
      let decoded = if decoded_frames.length() == 1 {
        Some(try! codec.decode_request(decoded_frames[0][:]))
      } else {
        None
      }
      @expect.expect_all(s => {
        s.expect(acc.length(), label="no trailing bytes").to_equal(0)
        s.expect(decoded, label="round-tripped envelope").to_equal(Some(req))
      })
    },
    count=200,
    max_size=12,
    max_shrinks=100,
    seed=3103,
  )
}

///|
/// Simulated filesystem timeline for the racy-clean invalidation law (P1-2).
/// A file is written at `t0`, hashed at `t_hash >= t0`, optionally overwritten
/// with same-length content at `t_overwrite >= t_hash` (still inside the same
/// coarse `granularity_ms` tick!), and then read at `t_read >= t_overwrite`.
#derive(Debug)
priv struct RacyTimeline {
  granularity_ms : Int64
  t0_offset_ms : Int64
  hash_delay_ms : Int64
  overwrite_delay_ms : Int64
  read_delay_ms : Int64
}

///|
impl @quickcheck.Arbitrary for RacyTimeline with fn arbitrary(size, state) {
  let (g_pick, t0, hd, od, rd) : (UInt32, UInt32, UInt32, UInt32, UInt32) = @quickcheck.Arbitrary::arbitrary(
    size, state,
  )
  // Coarse ticks up to 2000ms (e.g., 1ms, 10ms, 100ms, 1000ms HFS+, 2000ms FAT)
  let granularity_ms = match (g_pick % 5U).reinterpret_as_int() {
    0 => 1L
    1 => 10L
    2 => 100L
    3 => 1_000L
    _ => 2_000L
  }
  {
    granularity_ms,
    t0_offset_ms: (t0 % 5_000U).to_int64(),
    hash_delay_ms: (hd % 2_500U).to_int64(),
    overwrite_delay_ms: (od % 2_500U).to_int64(),
    read_delay_ms: (rd % 10_000U).to_int64(),
  }
}

///|
impl @shrink.Shrink for RacyTimeline with fn shrink(self) {
  @shrink.Shrink::shrink(
    (
      self.t0_offset_ms,
      self.hash_delay_ms,
      self.overwrite_delay_ms,
      self.read_delay_ms,
    ),
  ).map(p => {
    granularity_ms: self.granularity_ms,
    t0_offset_ms: p.0,
    hash_delay_ms: p.1,
    overwrite_delay_ms: p.2,
    read_delay_ms: p.3,
  })
}

///|
fn quantized_stamp(time_ms : Int64, granularity_ms : Int64) -> @core.FileStamp {
  let q_ms = time_ms / granularity_ms * granularity_ms
  let sec = q_ms / 1_000L
  let nsec = (q_ms % 1_000L * 1_000_000L).to_int()
  try! @core.FileStamp(
    size=128L,
    mtime_sec=sec,
    mtime_nsec=nsec,
    ctime_sec=sec,
    ctime_nsec=nsec,
  )
}

///|
test "law: hashed_at racy-clean rule never trusts a stale same-tick overwrite for any granularity up to 2s" {
  @expect.for_all(
    (tl : RacyTimeline) => {
      let base = 100_000L + tl.t0_offset_ms
      let t_write1 = base
      let t_hash = t_write1 + tl.hash_delay_ms
      let t_write2 = t_hash + tl.overwrite_delay_ms
      let stamp1 = quantized_stamp(t_write1, tl.granularity_ms)
      let stamp2 = quantized_stamp(t_write2, tl.granularity_ms)
      let cached : @core.CachedFileHash = {
        stamp: stamp1,
        content_hash: "fnv1a64:1111111111111111:128",
        hashed_at: law_ts(t_hash),
      }
      // Because write2 happened after hash, content on disk is NEW;
      // needs_rehash MUST return true regardless of how late t_read is!
      let must_rehash = @core.needs_rehash(
        Some(cached),
        stamp2,
        force_rehash=false,
      )
      @expect.expect_all(s => {
        s
        .expect(must_rehash, label="stale overwrite must trigger rehash")
        .to_equal(true)
      })
    },
    count=500,
    max_size=16,
    max_shrinks=200,
    seed=3104,
  )
}

///|
test "counterexample check: naive now - mtime < 2s fails the P1-2 HFS+ scenario while hashed_at catches it" {
  // Exact counterexample from P1-2: 1s granularity, write1 at 10_060ms,
  // hash at 10_060ms, same-length overwrite at 10_370ms, next read at 12_600ms.
  let stamp1 = quantized_stamp(10_060L, 1_000L)
  let stamp2 = quantized_stamp(10_370L, 1_000L)
  let cached : @core.CachedFileHash = {
    stamp: stamp1,
    content_hash: "fnv1a64:aaaa:128",
    hashed_at: law_ts(10_060L),
  }
  let naive_now_rehash = stamp1 != stamp2 ||
    12_600L - stamp2.mtime_millis() < @core.racy_clean_window_ms
  let hashed_at_rehash = @core.needs_rehash(
    Some(cached),
    stamp2,
    force_rehash=false,
  )
  @expect.expect_all(s => {
    s
    .expect(
      naive_now_rehash,
      label="naive now-based predicate misses stale edit",
    )
    .to_equal(false)
    s
    .expect(hashed_at_rehash, label="hashed_at predicate catches stale edit")
    .to_equal(true)
  })
}

///|
test "list_products and preview_product_draft route at Interactive priority and round-trip wire names" {
  @expect.expect_all(s => {
    s
    .expect(
      @core.WorkerOp::parse(@core.WorkerOp::ListProducts.wire_name()),
      label="list_products wire name round-trip",
    )
    .to_equal(Some(@core.WorkerOp::ListProducts))
    s
    .expect(
      @core.priority_for_op(@core.WorkerOp::ListProducts),
      label="list_products interactive priority",
    )
    .to_equal(@core.CallPriority::Interactive)
    s
    .expect(
      @core.WorkerOp::parse(@core.WorkerOp::PreviewProductDraft.wire_name()),
      label="preview_product_draft wire name round-trip",
    )
    .to_equal(Some(@core.WorkerOp::PreviewProductDraft))
    s
    .expect(
      @core.priority_for_op(@core.WorkerOp::PreviewProductDraft),
      label="preview_product_draft interactive priority",
    )
    .to_equal(@core.CallPriority::Interactive)
  })
}

///|
test "law: workspace placement ignores member order and moves only to the joining owner" {
  let a = try! @core.Slot::from_int(0)
  let b = try! @core.Slot::from_int(1)
  let c = try! @core.Slot::from_int(2)
  let pair = try! @core.Membership([a, b])
  let grown = try! @core.Membership([a, b, c])
  let reordered = try! @core.Membership([c, b, a])
  @expect.for_all(
    (suffix : UInt32) => {
      let root = try! @core.FolderPath("/tmp/law-λ-\{suffix}", Linux)
      let key = @core.workspace_id_of(root)
      let hash = @core.workspace_hash(key)
      let before = pair.select(hash)
      let after = grown.select(hash)
      @expect.expect_all(s => {
        s
        .expect(after, label="same live membership")
        .to_equal(reordered.select(hash))
        s
        .expect(after == before || after == c, label="owner after growth")
        .to_equal(true)
        s
        .expect(hash, label="UTF-8 workspace key")
        .to_equal(@core.fnv1a_64_string(key.to_string()))
      })
    },
    count=300,
    seed=3140,
  )
}

///|
test "law: only the successful owner of the current generation clears a refresh" {
  let a = try! @core.Slot::from_int(0)
  let b = try! @core.Slot::from_int(1)
  @expect.for_all(
    (changes : UInt32) => {
      let mut current = @core.WorkspaceRefresh::initial().dispatch(a)
      for _ in 0..<(changes % 32U).reinterpret_as_int() {
        current = current.edited()
      }
      let edited = current.edited()
      let moved = edited.dispatch(b)
      let acknowledged = moved.acknowledge(moved)
      let returned = acknowledged.dispatch(a)
      @expect.expect_all(s => {
        s
        .expect(edited.acknowledge(current), label="old generation")
        .to_equal(edited)
        s
        .expect(edited.dispatch(a).pending, label="no successful reply")
        .to_equal(true)
        s.expect(moved.acknowledge(edited), label="old owner").to_equal(moved)
        s
        .expect(returned.acknowledge(edited), label="same slot before handoff")
        .to_equal(returned)
        s.expect(acknowledged.pending, label="successful owner").to_equal(false)
        s
        .expect(acknowledged.dispatch(b).pending, label="warm reuse")
        .to_equal(false)
        s
        .expect(returned.pending, label="handoff back to original cache")
        .to_equal(true)
        s
        .expect(returned.generation, label="same generation after handoff")
        .to_equal(edited.generation)
      })
    },
    count=100,
    seed=3141,
  )
}

///|
test "analysis pool policy caps the candidate at the host budget and preserves fixed routing" {
  let one = try! @core.PoolSize(1)
  let two = try! @core.PoolSize(2)
  let four = try! @core.PoolSize(4)
  let candidate = @core.AnalysisPoolPolicy()
  assert_eq(candidate.sizing.minimum(), one)
  assert_eq(candidate.sizing.maximum(), two)
  assert_eq(candidate.limits.pending(), 64)
  assert_eq(candidate.limits.waiters(), 8)
  assert_eq(candidate.interactive_wait.to_millis(), 250)
  assert_eq(@core.AnalysisPoolPolicy(host_budget=one).sizing.maximum(), one)
  assert_eq(@core.AnalysisPoolPolicy(host_budget=four).sizing.maximum(), two)
  assert_eq(@core.AnalysisPoolPolicy(maximum=four).sizing.maximum(), four)
  let fixed = candidate.with_fixed_size(two)
  assert_true(fixed.sizing is Fixed(_))
  assert_eq(fixed.sizing.minimum(), two)
  assert_eq(fixed.limits, candidate.limits)
}
