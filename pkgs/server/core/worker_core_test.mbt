///|
fn ts(ms : Int64) -> @app.UnixMillis {
  @app.UnixMillis::UnixMillis(ms) catch {
    _ => panic()
  }
}

///|
fn cid(id : Int64) -> @core.CallId {
  @core.CallId(id) catch {
    _ => panic()
  }
}

///|
fn sample_call_request() -> @core.WorkerCallRequest {
  let root = try! @core.FolderPath("/workspaces/demo", Linux)
  {
    op: ListWorkspaceIntent,
    workspace_id: @core.workspace_id_of(root),
    real_root: root,
    host_env: @core.HostEnv::empty(Linux),
    project_extensions: Allow,
    classifier_limits: @packs.RegoClassifierLimits::default(),
    rule_plan_limits: @core.RulePlanLimits::default(),
    search_limits: @core.WorkerSearchLimits::default(),
    generation: @core.WorkerGeneration::zero().next(),
    force_rehash: true,
    payload: Json::object(Map([("workspace", Json::string("demo"))])),
  }
}

///|
test "smart constructors validate boundaries on each side" {
  // PoolSize: 1..=64
  assert_true(
    (Ok(@core.PoolSize(0)) catch { e => Err(e) }) is Err(InvalidPoolSize(0)),
  )
  assert_true(
    (Ok(@core.PoolSize(65)) catch { e => Err(e) }) is Err(InvalidPoolSize(65)),
  )
  assert_eq((try! @core.PoolSize(1)).to_int(), 1)
  assert_eq((try! @core.PoolSize(64)).to_int(), 64)
  // RestartCount: >= 1
  assert_true(
    (Ok(@core.RestartCount(0)) catch { e => Err(e) })
    is Err(InvalidRestartCount(0)),
  )
  assert_eq((try! @core.RestartCount(1)).to_int(), 1)
  // FrameByteLimit: 1024..=67_108_864
  assert_true(
    (Ok(@core.FrameByteLimit(1023)) catch { e => Err(e) })
    is Err(InvalidFrameByteLimit(1023)),
  )
  assert_true(
    (Ok(@core.FrameByteLimit(67_108_865)) catch { e => Err(e) })
    is Err(InvalidFrameByteLimit(67_108_865)),
  )
  assert_eq((try! @core.FrameByteLimit(1024)).to_int(), 1024)
  assert_eq((try! @core.FrameByteLimit(67_108_864)).to_int(), 67_108_864)
  assert_eq(@core.FrameByteLimit::default().to_int(), 16_777_216)
  // MaxBundleFiles: >= 1
  assert_true(
    (Ok(@core.MaxBundleFiles(0)) catch { e => Err(e) })
    is Err(InvalidMaxBundleFiles(0)),
  )
  assert_eq((try! @core.MaxBundleFiles(1)).to_int(), 1)
  // RestartBudget: non-empty backoff
  let win = try! @lander_core.TimeLimit::seconds(60)
  assert_true(
    (Ok(
      @core.RestartBudget(max_restarts=try! @core.RestartCount(3), window=win, backoff=[]),
    ) catch {
      e => Err(e)
    })
    is Err(EmptyBackoffSchedule),
  )
  // WorkerGeneration: >= 0
  assert_true(
    (Ok(@core.WorkerGeneration(-1L)) catch { e => Err(e) })
    is Err(InvalidWorkerGeneration(-1L)),
  )
  assert_eq(@core.WorkerGeneration::zero().next().to_int64(), 1L)
  // ProtocolVersion: >= 1
  assert_true(
    (Ok(@core.ProtocolVersion(0)) catch { e => Err(e) })
    is Err(InvalidProtocolVersion(0)),
  )
  assert_eq(@core.ProtocolVersion::current().to_int(), 2)
  // CallId: >= 1
  assert_true(
    (Ok(@core.CallId(0L)) catch { e => Err(e) }) is Err(InvalidCallId(0L)),
  )
  assert_eq(@core.CallId::first().next().to_int64(), 2L)
  // WorkerSearchLimits: >= 0
  assert_true(
    (Ok(@core.WorkerSearchLimits(levels=-1)) catch { e => Err(e) })
    is Err(InvalidSearchLimit(field=Levels, value=-1)),
  )
  assert_true(
    (Ok(@core.WorkerSearchLimits(folders=-1)) catch { e => Err(e) })
    is Err(InvalidSearchLimit(field=Folders, value=-1)),
  )
  assert_true(
    (Ok(@core.WorkerSearchLimits(files=-1)) catch { e => Err(e) })
    is Err(InvalidSearchLimit(field=Files, value=-1)),
  )
  let zero_limits = try! @core.WorkerSearchLimits(levels=0, folders=0, files=0)
  assert_eq(zero_limits.levels(), 0)
  assert_eq(zero_limits.folders(), 0)
  assert_eq(zero_limits.files(), 0)
  // FileStamp boundaries: size >= 0, nsec in 0..<1_000_000_000
  assert_true(
    (Ok(
      @core.FileStamp(
        size=-1L,
        mtime_sec=0L,
        mtime_nsec=0,
        ctime_sec=0L,
        ctime_nsec=0,
      ),
    ) catch {
      e => Err(e)
    })
    is Err(NegativeSize(-1L)),
  )
  assert_true(
    (Ok(
      @core.FileStamp(
        size=0L,
        mtime_sec=0L,
        mtime_nsec=-1,
        ctime_sec=0L,
        ctime_nsec=0,
      ),
    ) catch {
      e => Err(e)
    })
    is Err(InvalidNanoseconds(field=MtimeNsec, value=-1)),
  )
  assert_true(
    (Ok(
      @core.FileStamp(
        size=0L,
        mtime_sec=0L,
        mtime_nsec=1_000_000_000,
        ctime_sec=0L,
        ctime_nsec=0,
      ),
    ) catch {
      e => Err(e)
    })
    is Err(InvalidNanoseconds(field=MtimeNsec, value=1_000_000_000)),
  )
  assert_true(
    (Ok(
      @core.FileStamp(
        size=0L,
        mtime_sec=0L,
        mtime_nsec=0,
        ctime_sec=0L,
        ctime_nsec=-1,
      ),
    ) catch {
      e => Err(e)
    })
    is Err(InvalidNanoseconds(field=CtimeNsec, value=-1)),
  )
  assert_true(
    (Ok(
      @core.FileStamp(
        size=0L,
        mtime_sec=0L,
        mtime_nsec=0,
        ctime_sec=0L,
        ctime_nsec=1_000_000_000,
      ),
    ) catch {
      e => Err(e)
    })
    is Err(InvalidNanoseconds(field=CtimeNsec, value=1_000_000_000)),
  )
  let edge_stamp = try! @core.FileStamp(
    size=0L,
    mtime_sec=10L,
    mtime_nsec=999_999_999,
    ctime_sec=10L,
    ctime_nsec=0,
  )
  assert_eq(edge_stamp.size(), 0L)
  assert_eq(edge_stamp.mtime_nsec(), 999_999_999)
  assert_eq(edge_stamp.ctime_nsec(), 0)
}

///|
test "WorkerSupervisor handles full lifecycle, crash backoff, Escalated recovery, and stop" {
  let budget = try! @core.RestartBudget(
    max_restarts=try! @core.RestartCount(2),
    window=try! @lander_core.TimeLimit::seconds(10),
    backoff=[
      try! @lander_core.TimeLimit::millis(100),
      try! @lander_core.TimeLimit::millis(500),
    ],
  )
  let spec = @core.WorkerSpec(
    restart_policy=Transient,
    restart_budget=budget,
    idle_timeout=try! @lander_core.TimeLimit::seconds(5),
  )
  let s0 = @core.WorkerSupervisor(spec=spec.policy())
  assert_eq(s0.state(), Idle)

  // Lazy start on first call
  let (s1, a1) = s0.step(
    CallArrived(call_id=cid(1L), priority=Batch, now=@core.WorkerTime(1000L)),
  )
  assert_eq(s1.state(), Starting)
  assert_eq(a1, [SpawnWorker])

  // Queue interactive ahead of batch while Starting
  let (s2, a2) = s1.step(
    CallArrived(
      call_id=cid(2L),
      priority=Interactive,
      now=@core.WorkerTime(1010L),
    ),
  )
  assert_eq(s2.state(), Starting)
  assert_eq(a2, [])

  // HandshakeOk dispatches Interactive (2) ahead of Batch (1)
  let (s3, a3) = s2.step(HandshakeOk(now=@core.WorkerTime(1050L)))
  assert_eq(
    s3.state(),
    Busy(active_call=cid(2L), started_at=@core.WorkerTime(1050L)),
  )
  assert_eq(a3, [DispatchCall(call_id=cid(2L))])

  // Finish call 2 -> dispatches call 1
  let (s4, a4) = s3.step(
    CallFinished(call_id=cid(2L), now=@core.WorkerTime(1100L)),
  )
  assert_eq(
    s4.state(),
    Busy(active_call=cid(1L), started_at=@core.WorkerTime(1100L)),
  )
  assert_eq(a4, [DispatchCall(call_id=cid(1L))])

  // Crash #1 -> Backoff until 1200 + FailCall(1)
  let (s5, a5) = s4.step(
    WorkerCrashedOrTimedOut(
      reason="boom 1",
      timed_out=false,
      now=@core.WorkerTime(1200L),
    ),
  )
  assert_eq(s5.state(), Backoff(until=@core.WorkerTime(1300L)))
  assert_eq(a5, [FailCall(call_id=cid(1L), reason="boom 1")])

  // Call during backoff before 1300 schedules retry
  let (s6, a6) = s5.step(
    CallArrived(call_id=cid(3L), priority=Batch, now=@core.WorkerTime(1250L)),
  )
  assert_eq(s6.state(), Backoff(until=@core.WorkerTime(1300L)))
  assert_eq(a6, [ScheduleBackoffRetry(until=@core.WorkerTime(1300L))])

  // Early backoff wake before `until` with queued call re-arms backoff timer
  let (s6_early, a6_early) = s6.step(
    BackoffElapsed(now=@core.WorkerTime(1299L)),
  )
  assert_eq(s6_early.state(), Backoff(until=@core.WorkerTime(1300L)))
  assert_eq(a6_early, [ScheduleBackoffRetry(until=@core.WorkerTime(1300L))])

  // Backoff elapsed spawns replacement
  let (s7, a7) = s6.step(BackoffElapsed(now=@core.WorkerTime(1300L)))
  assert_eq(s7.state(), Starting)
  assert_eq(a7, [SpawnWorker])

  // Handshake fails (#2 within 10s window) -> Escalated
  let (s8, a8) = s7.step(
    SpawnOrHandshakeFailed(reason="bad handshake", now=@core.WorkerTime(1350L)),
  )
  assert_eq(s8.state(), Escalated)
  assert_eq(a8, [FailRestartBudgetExhausted(call_id=cid(3L))])

  // Backward wall-clock jump (t=900 < 1200) must NOT wipe recent crashes
  let (s8_back, a8_back) = s8.step(
    CallArrived(call_id=cid(40L), priority=Batch, now=@core.WorkerTime(900L)),
  )
  assert_eq(s8_back.state(), Escalated)
  assert_eq(a8_back, [FailRestartBudgetExhausted(call_id=cid(40L))])

  // While within window (t=5000 < 1200+10000), calls are refused with budget error
  let (s9, a9) = s8.step(
    CallArrived(call_id=cid(4L), priority=Batch, now=@core.WorkerTime(5000L)),
  )
  assert_eq(s9.state(), Escalated)
  assert_eq(a9, [FailRestartBudgetExhausted(call_id=cid(4L))])

  // Once sliding window elapses (t=12000 >= 1200+10000), first crash prunes and recovery starts!
  let (s10, a10) = s9.step(
    CallArrived(call_id=cid(5L), priority=Batch, now=@core.WorkerTime(12000L)),
  )
  assert_eq(s10.state(), Starting)
  assert_eq(a10, [SpawnWorker])

  // HandshakeOk -> Busy -> CallFinished -> Ready
  let (s11, _) = s10.step(HandshakeOk(now=@core.WorkerTime(12050L)))
  let (s12, _) = s11.step(
    CallFinished(call_id=cid(5L), now=@core.WorkerTime(12100L)),
  )
  assert_eq(s12.state(), Ready(idle_since=@core.WorkerTime(12100L)))

  // Early IdleExpired wake re-arms idle check at idle_since + idle_timeout
  let (s12_early, a12_early) = s12.step(
    IdleExpired(now=@core.WorkerTime(17099L)),
  )
  assert_eq(s12_early.state(), Ready(idle_since=@core.WorkerTime(12100L)))
  assert_eq(a12_early, [ScheduleIdleCheck(until=@core.WorkerTime(17100L))])

  // Ready unexpected exit applies backoff under the restart budget and records exit
  let (s13, a13) = s12.step(
    WorkerExitedUnexpectedly(reason="eof", now=@core.WorkerTime(12200L)),
  )
  assert_eq(s13.state(), Backoff(until=@core.WorkerTime(12300L)))
  assert_eq(a13, [RecordUnexpectedExit(reason="eof")])

  // Idle retirement -> IdleRetiring -> Idle on ChildExitedOrKilled
  let (r1, _) = s12.step(IdleExpired(now=@core.WorkerTime(17100L)))
  assert_eq(r1.state(), IdleRetiring)
  let (r2, _) = r1.step(ChildExitedOrKilled(now=@core.WorkerTime(17200L)))
  assert_eq(r2.state(), Idle)

  // Server stop while Busy closes input, fails queued calls, and finishes in Stopped
  let (b1, _) = s11.step(
    CallArrived(call_id=cid(6L), priority=Batch, now=@core.WorkerTime(12060L)),
  )
  let (b2, ba2) = b1.step(StopRequested(now=@core.WorkerTime(12070L)))
  assert_eq(b2.state(), ShuttingDown(active_call=Some(cid(5L))))
  assert_eq(ba2, [FailStopping(call_id=cid(6L)), CloseWorkerInput])
  let (b3, ba3) = b2.step(ChildExitedOrKilled(now=@core.WorkerTime(12090L)))
  assert_eq(b3.state(), Stopped)
  assert_eq(ba3, [
    FailCall(call_id=cid(5L), reason="Worker stopped before call completed"),
  ])
}

///|
test "JSON codec uses single-key constructor wrappers and round-trips frames" {
  let codec = @core.JsonWorkerCodec()
  let limit = @core.FrameByteLimit::default()
  let hello_env : @core.WorkerRequestEnvelope = Hello(
    protocol_version=@core.ProtocolVersion::current(),
    app_version="0.12.0",
  )
  let hello_json = @core.worker_request_to_json(hello_env).stringify()
  assert_true(hello_json.contains("\"Hello\":{"))
  assert_false(hello_json.contains("\"kind\""))
  let hello_bytes = try! codec.encode_request(hello_env)
  assert_eq(try! codec.decode_request(hello_bytes[:]), hello_env)

  let call_env : @core.WorkerRequestEnvelope = Call(
    id=cid(7L),
    request=sample_call_request(),
  )
  let call_bytes = try! codec.encode_request(call_env)
  assert_eq(try! codec.decode_request(call_bytes[:]), call_env)

  let ok_env : @core.WorkerReplyEnvelope = Reply(
    id=cid(7L),
    reply=Ok(Json::object(Map([("items", Json::array([]))]))),
  )
  let ok_bytes = try! codec.encode_reply(ok_env)
  assert_eq(try! codec.decode_reply(ok_bytes[:]), ok_env)

  // Partial chunked framing
  let framed1 = try! @core.encode_frame(hello_bytes, limit)
  let framed2 = try! @core.encode_frame(call_bytes, limit)
  let combined = Buffer()
  combined.write_bytesview(framed1[:])
  combined.write_bytesview(framed2[:])
  let all = combined.to_bytes()
  let split = framed1.length() + 5
  let (first_batch, rem1) = try! @core.extract_frames(
    all[:split].to_owned(),
    limit,
  )
  assert_eq(first_batch.length(), 1)
  assert_eq(first_batch[0], hello_bytes)
  let tail_buf = Buffer()
  tail_buf.write_bytesview(rem1[:])
  tail_buf.write_bytesview(all[split:])
  let (second_batch, rem2) = try! @core.extract_frames(
    tail_buf.to_bytes(),
    limit,
  )
  assert_eq(second_batch.length(), 1)
  assert_eq(second_batch[0], call_bytes)
  assert_eq(rem2.length(), 0)

  // Oversized frame rejected
  let tiny_limit = try! @core.FrameByteLimit(1024)
  let big = Bytes::make(1025, b'a')
  assert_true(
    (Ok(@core.encode_frame(big, tiny_limit)) catch { e => Err(e) })
    is Err(FrameTooLarge(byte_length=1025, ..)),
  )

  // A version 1 worker only sends the preview object, without the index.
  assert_true(
    (Ok(
      @core.verify_hello_ack(
        @core.ProtocolVersion::current(),
        "0.12.0",
        HelloAck(
          protocol_version=try! @core.ProtocolVersion(1),
          app_version="0.12.0",
        ),
      ),
    ) catch {
      e => Err(e)
    })
    is Err(ProtocolVersionMismatch(..)),
  )
  assert_true(
    (Ok(
      @core.verify_hello_ack(
        @core.ProtocolVersion::current(),
        "0.12.0",
        HelloAck(
          protocol_version=@core.ProtocolVersion::current(),
          app_version="0.11.0",
        ),
      ),
    ) catch {
      e => Err(e)
    })
    is Err(AppVersionMismatch(..)),
  )
}

///|
test "FileStamp and hashed_at racy-clean rule catches same-tick overwrite on later read" {
  let stamp = try! @core.FileStamp(
    size=100L,
    mtime_sec=10L,
    mtime_nsec=0,
    ctime_sec=10L,
    ctime_nsec=0,
  )
  let racy_entry : @core.CachedFileHash = {
    stamp,
    content_hash: "fnv1a64:0000000000000001:100",
    hashed_at: ts(10_060L),
  }
  assert_eq(
    @core.needs_rehash(Some(racy_entry), stamp, force_rehash=false),
    true,
  )

  let clean_entry : @core.CachedFileHash = {
    stamp,
    content_hash: "fnv1a64:0000000000000002:100",
    hashed_at: ts(12_600L),
  }
  assert_eq(
    @core.needs_rehash(Some(clean_entry), stamp, force_rehash=false),
    false,
  )
  assert_eq(
    @core.needs_rehash(Some(clean_entry), stamp, force_rehash=true),
    true,
  )
  let changed_stamp = try! @core.FileStamp(
    size=101L,
    mtime_sec=10L,
    mtime_nsec=0,
    ctime_sec=10L,
    ctime_nsec=0,
  )
  assert_eq(
    @core.needs_rehash(Some(clean_entry), changed_stamp, force_rehash=false),
    true,
  )
  let p1 = @core.PolicySignature::from_entries([
    ("a.toml", "h1"),
    ("b.yaml", "h2"),
  ])
  let p2 = @core.PolicySignature::from_entries([
    ("a.toml", "h1"),
    ("b.yaml", "h3"),
  ])
  assert_true(p1 != p2)
  // Length-prefixed framing prevents delimiter collisions (Finding #12)
  let col1 = @core.PolicySignature::from_entries([("a=b", "c")])
  let col2 = @core.PolicySignature::from_entries([("a", "b=c")])
  assert_true(col1 != col2)
}

///|
test "workspace-affinity routing and interactive priority queue" {
  let pool2 = try! @core.PoolSize(2)
  let ws_id = @core.workspace_id_of(
    try! @core.FolderPath("/workspaces/alpha", Linux),
  )
  let s1 = @core.slot_for_workspace(ws_id, pool2)
  let s2 = @core.slot_for_workspace(ws_id, pool2)
  assert_eq(s1, s2)
  assert_true(s1 >= 0 && s1 < 2)
  assert_eq(@core.priority_for_op(ReadResourceView), Interactive)
  assert_eq(@core.priority_for_op(ListProducts), Interactive)
  assert_eq(@core.priority_for_op(PreviewProductDraft), Interactive)
  assert_eq(
    @core.priority_for_op(ReadScorecard, is_document_scorecard=true),
    Interactive,
  )
  assert_eq(
    @core.priority_for_op(ReadScorecard, is_document_scorecard=false),
    Batch,
  )
  assert_eq(@core.priority_for_op(ListWorkspaceIntent), Batch)
}

///|
test "JSON codec round-trips the limit of the extension loads of a call" {
  let codec = @core.JsonWorkerCodec()
  let request = {
    ..sample_call_request(),
    rule_plan_limits: try! @core.RulePlanLimits(max_extension_loads=5),
  }
  let call_env : @core.WorkerRequestEnvelope = Call(id=cid(9L), request~)
  let json = @core.worker_request_to_json(call_env).stringify()
  assert_true(json.contains("\"max_extension_loads\":5"), msg=json)
  let decoded = try! codec.decode_request(
    (try! codec.encode_request(call_env))[:],
  )
  assert_eq(decoded, call_env)
}
