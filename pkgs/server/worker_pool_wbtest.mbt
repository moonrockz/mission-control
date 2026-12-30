///|
priv enum FakeBehavior {
  EchoOk
  ApplicationRefusal
  CrashOnceThenOk
  AlwaysCrash
  WrongHandshakeVersion
  OversizedReplyError
  SlowEcho(Int32)
  SlowHandshake(Int32)
  GateFirst(Ref[Bool], @cond_var.Cond, Ref[Bool], @cond_var.Cond)
}

///|
priv struct FakeWorkerSession {
  pid_val : Int32
  behavior : Ref[FakeBehavior]
  slot_index : Int32
  dispatch_log : Array[(Int32, @core.WorkerOp)]
  requests : Array[@core.WorkerCallRequest]
  crashed_once : Ref[Bool]
  pending_replies : @aqueue.Queue[
    Result[@core.WorkerReplyEnvelope, WorkerTransportError],
  ]
  exit_cond : @cond_var.Cond
  exited : Ref[Bool]
  killed : Ref[Bool]
}

///|
impl WorkerSession for FakeWorkerSession with fn pid(self) {
  self.pid_val
}

///|
impl WorkerSession for FakeWorkerSession with fn send_request(self, envelope) {
  match envelope {
    Hello(protocol_version~, app_version~) =>
      match self.behavior.val {
        WrongHandshakeVersion =>
          ignore(
            self.pending_replies.try_put(
              Ok(
                HelloAck(
                  protocol_version=try! @core.ProtocolVersion(99),
                  app_version~,
                ),
              ),
            ) catch {
              _ => false
            },
          )
        SlowHandshake(delay_ms) => {
          @async.sleep(delay_ms)
          ignore(
            self.pending_replies.try_put(
              Ok(HelloAck(protocol_version~, app_version~)),
            ) catch {
              _ => false
            },
          )
        }
        _ =>
          ignore(
            self.pending_replies.try_put(
              Ok(HelloAck(protocol_version~, app_version~)),
            ) catch {
              _ => false
            },
          )
      }
    Call(id~, request=req) => {
      self.dispatch_log.push((self.slot_index, req.op))
      self.requests.push(req)
      match self.behavior.val {
        AlwaysCrash => {
          self.exited.val = true
          self.exit_cond.broadcast()
          ignore(self.pending_replies.try_put(Err(Closed)) catch { _ => false })
        }
        CrashOnceThenOk =>
          if !self.crashed_once.val {
            self.crashed_once.val = true
            self.exited.val = true
            self.exit_cond.broadcast()
            ignore(
              self.pending_replies.try_put(Err(Closed)) catch {
                _ => false
              },
            )
          } else {
            ignore(
              self.pending_replies.try_put(
                Ok(
                  Reply(
                    id~,
                    reply=Ok(
                      Json::object(
                        Map([
                          ("op", Json::string(req.op.wire_name())),
                          ("pid", Json::number(self.pid_val.to_double())),
                        ]),
                      ),
                    ),
                  ),
                ),
              ) catch {
                _ => false
              },
            )
          }
        ApplicationRefusal =>
          ignore(
            self.pending_replies.try_put(
              Ok(Reply(id~, reply=Refusal("denied"))),
            ) catch {
              _ => false
            },
          )
        OversizedReplyError =>
          ignore(
            self.pending_replies.try_put(
              Ok(
                Reply(
                  id~,
                  reply=Error(
                    "Analysis reply exceeded frame limit of 16777216 bytes",
                  ),
                ),
              ),
            ) catch {
              _ => false
            },
          )
        SlowEcho(delay_ms) => {
          @async.sleep(delay_ms)
          ignore(
            self.pending_replies.try_put(
              Ok(
                Reply(
                  id~,
                  reply=Ok(
                    Json::object(
                      Map([
                        ("op", Json::string(req.op.wire_name())),
                        ("pid", Json::number(self.pid_val.to_double())),
                      ]),
                    ),
                  ),
                ),
              ),
            ) catch {
              _ => false
            },
          )
        }
        GateFirst(started, started_cond, released, release_cond) => {
          if !started.val {
            started.val = true
            started_cond.broadcast()
            while !released.val {
              release_cond.wait()
            }
          }
          ignore(
            self.pending_replies.try_put(
              Ok(
                Reply(
                  id~,
                  reply=Ok(
                    Json::object(
                      Map([
                        ("op", Json::string(req.op.wire_name())),
                        ("pid", Json::number(self.pid_val.to_double())),
                      ]),
                    ),
                  ),
                ),
              ),
            ) catch {
              _ => false
            },
          )
        }
        EchoOk | WrongHandshakeVersion | SlowHandshake(_) =>
          ignore(
            self.pending_replies.try_put(
              Ok(
                Reply(
                  id~,
                  reply=Ok(
                    Json::object(
                      Map([
                        ("op", Json::string(req.op.wire_name())),
                        ("pid", Json::number(self.pid_val.to_double())),
                      ]),
                    ),
                  ),
                ),
              ),
            ) catch {
              _ => false
            },
          )
      }
    }
  }
}

///|
impl WorkerSession for FakeWorkerSession with fn recv_reply(self) {
  let item = self.pending_replies.get() catch { _ => raise Closed }
  match item {
    Ok(env) => env
    Err(err) => raise err
  }
}

///|
impl WorkerSession for FakeWorkerSession with fn close_input(self) {
  self.exited.val = true
  self.exit_cond.broadcast()
  self.pending_replies.close()
}

///|
impl WorkerSession for FakeWorkerSession with fn kill(self) {
  self.killed.val = true
  self.exited.val = true
  self.exit_cond.broadcast()
  self.pending_replies.close()
}

///|
impl WorkerSession for FakeWorkerSession with fn wait_exit(self) {
  while !self.exited.val {
    self.exit_cond.wait()
  }
  0
}

///|
priv struct FakeWorkerDriver {
  behavior : Ref[FakeBehavior]
  spawn_count : Ref[Int32]
  dispatch_log : Array[(Int32, @core.WorkerOp)]
  requests : Array[@core.WorkerCallRequest]
  crashed_once : Ref[Bool]
  sessions : Array[FakeWorkerSession]
  spawned : @cond_var.Cond
}

///|
fn FakeWorkerDriver::new(behavior : FakeBehavior) -> FakeWorkerDriver {
  {
    behavior: Ref(behavior),
    spawn_count: Ref(0),
    dispatch_log: [],
    requests: [],
    crashed_once: Ref(false),
    sessions: [],
    spawned: @cond_var.Cond(),
  }
}

///|
impl WorkerDriver for FakeWorkerDriver with fn spawn(self, slot~) {
  self.spawn_count.val += 1
  let pid_val = 1000 + self.spawn_count.val
  let session : FakeWorkerSession = {
    pid_val,
    behavior: self.behavior,
    slot_index: slot,
    dispatch_log: self.dispatch_log,
    requests: self.requests,
    crashed_once: self.crashed_once,
    pending_replies: @aqueue.Queue(kind=Unbounded),
    exit_cond: @cond_var.Cond(),
    exited: Ref(false),
    killed: Ref(false),
  }
  self.sessions.push(session)
  self.spawned.broadcast()
  session as &WorkerSession
}

///|
fn pool_test_workspace(name : String) -> (@app.WorkspaceId, @core.FolderPath) {
  let root = try! @core.FolderPath("/tmp/\{name}", Linux)
  (@core.workspace_id_of(root), root)
}

///|
fn pool_test_request(
  name : String,
  op : @core.WorkerOp,
) -> @core.WorkerCallRequest {
  let (workspace_id, real_root) = pool_test_workspace(name)
  {
    op,
    workspace_id,
    real_root,
    host_env: @core.HostEnv::empty(Linux),
    project_extensions: Deny,
    classifier_limits: @packs.RegoClassifierLimits::default(),
    rule_plan_limits: @core.RulePlanLimits::default(),
    search_limits: @core.WorkerSearchLimits::default(),
    generation: @core.WorkerGeneration::zero(),
    force_rehash: false,
    payload: Json::object(Map([])),
  }
}

///|
async test "WorkerPool lazy start, crash recovery, and oversized reply without recycling" {
  let driver = FakeWorkerDriver::new(CrashOnceThenOk)
  let budget = try! @core.RestartBudget(
    max_restarts=try! @core.RestartCount(3),
    window=try! @lander_core.TimeLimit::seconds(10),
    backoff=[try! @lander_core.TimeLimit::millis(10)],
  )
  let spec = @core.WorkerSpec(restart_policy=Transient, restart_budget=budget)
  @async.with_task_group(group => {
    let pool = WorkerPool(
      group,
      driver as &WorkerDriver,
      app_version="0.12.0",
      spec~,
    )
    // Lazy start: zero workers before first call
    assert_eq(driver.spawn_count.val, 0)
    assert_true(pool.activity().rows is [{ state: Idle, child: None, .. }])
    // First call crashes worker #1
    let r1 = Ok(
      pool.call(Batch, pool_test_request("ws-1", ListWorkspaceIntent)),
    ) catch {
      e => Err(e)
    }
    assert_true(r1 is Err(WorkerFailed(_)))
    assert_eq(driver.spawn_count.val, 1)

    // Second call spawns replacement worker #2 and succeeds
    let r2 = pool.call(Batch, pool_test_request("ws-1", ListWorkspaceIntent))
    assert_true(r2 is Ok(_))
    assert_eq(driver.spawn_count.val, 2)

    assert_true(
      pool.activity().rows
      is [{ state: Ready, restarts: 1U, child: Some({ pid: 1002U, .. }), .. }],
    )
    // Oversized reply returns Error envelope WITHOUT recycling the worker
    driver.behavior.val = OversizedReplyError
    let r3 = pool.call(Batch, pool_test_request("ws-1", EvaluateWorkspaceSdlc))
    assert_true(r3 is Error(_))
    // Still worker #2 — zero extra spawns!
    assert_eq(driver.spawn_count.val, 2)
    pool.shutdown()
  })
}

///|
async test "WorkerPool Interactive priority preempts queued Batch board calls" {
  let started = Ref(false)
  let started_cond = @cond_var.Cond()
  let released = Ref(false)
  let release_cond = @cond_var.Cond()
  let driver = FakeWorkerDriver::new(
    GateFirst(started, started_cond, released, release_cond),
  )
  @async.with_task_group(group => {
    let pool = WorkerPool(group, driver as &WorkerDriver, app_version="0.12.0")
    @async.with_task_group(calls => {
      // Call 1 (Batch intent) occupies the single worker and blocks on the gate
      calls.spawn_bg(() => {
        ignore(pool.call(Batch, pool_test_request("ws-1", ListWorkspaceIntent)))
      })
      while !started.val {
        started_cond.wait()
      }
      // The worker is ready. Submission does not suspend before it sends
      // to the slot. Signal before each call so the next producer starts
      // only after this one has yielded to wait for its reply.
      let submitted : @aqueue.Queue[Unit] = @aqueue.Queue(kind=Unbounded)
      // Calls 2 & 3 (Batch dictionary & sdlc) queue behind intent in FIFO order
      calls.spawn_bg(() => {
        submitted.put(())
        ignore(
          pool.call(Batch, pool_test_request("ws-1", ListWorkspaceDictionary)),
        )
      })
      submitted.get()
      calls.spawn_bg(() => {
        submitted.put(())
        ignore(
          pool.call(Batch, pool_test_request("ws-1", EvaluateWorkspaceSdlc)),
        )
      })
      submitted.get()
      // Call 4 (Interactive read_resource_view) queues last, then jumps ahead
      calls.spawn_bg(() => {
        submitted.put(())
        ignore(
          pool.call(Interactive, pool_test_request("ws-1", ReadResourceView)),
        )
      })
      submitted.get()
      with_case(c => {
        c.app.worker_pool.val = Some(pool)
        let before = c.app.diagnostics.next_id()
        let result = @async.with_timeout(2000, () => {
          c.app.call(@app.list_process_activity.name(), {})
        })
        let snapshot : @app.ProcessActivity = @json.from_json(result)
        guard snapshot.rows is [row] else { fail("expected one analysis slot") }
        @expect.expect_all(s => {
          s.expect(c.app.diagnostics.next_id() == before).to_equal(true)
          s
          .expect(snapshot.pool is Some({ busy: 1U, queued: 3U, .. }))
          .to_equal(true)
          s.expect(row.state is Busy).to_equal(true)
          s.expect(row.work is Some({ priority: Batch, .. })).to_equal(true)
          s
          .expect(row.work.map(w => w.operation.as_str()))
          .to_equal(Some("list_workspace_intent"))
          s
          .expect(ToJson::to_json(row).stringify().contains("ws-1"))
          .to_equal(false)
        })
      })
      // Release Call 1 so the supervisor drains Interactive before Batch FIFO
      released.val = true
      release_cond.broadcast()
    })
    assert_eq(driver.dispatch_log.map(p => p.1), [
      ListWorkspaceIntent,
      ReadResourceView,
      ListWorkspaceDictionary,
      EvaluateWorkspaceSdlc,
    ])
    pool.shutdown()
  })
}

///|
async test "WorkerPool routes two workspaces with different slots to two separate workers concurrently" {
  let pool2 = try! @core.PoolSize(2)
  // Find two deterministic workspace names that map to slot 0 and slot 1.
  let mut ws_a = "ws-a"
  let mut ws_b = "ws-b"
  for i in 0..<64 {
    let candidate = "slot-\{i}"
    let (id, _) = pool_test_workspace(candidate)
    if @core.slot_for_workspace(id, pool2) == 0 {
      ws_a = candidate
    } else {
      ws_b = candidate
    }
  }
  let (id_a, _) = pool_test_workspace(ws_a)
  let (id_b, _) = pool_test_workspace(ws_b)
  assert_true(
    @core.slot_for_workspace(id_a, pool2) !=
    @core.slot_for_workspace(id_b, pool2),
  )
  let driver = FakeWorkerDriver::new(SlowEcho(50))
  @async.with_task_group(group => {
    let pool = WorkerPool(
      group,
      driver as &WorkerDriver,
      app_version="0.12.0",
      pool_size=pool2,
    )
    @async.with_task_group(calls => {
      calls.spawn_bg(() => {
        ignore(pool.call(Batch, pool_test_request(ws_a, ListWorkspaceIntent)))
      })
      calls.spawn_bg(() => {
        ignore(pool.call(Batch, pool_test_request(ws_b, ListWorkspaceIntent)))
      })
    })
    assert_eq(driver.spawn_count.val, 2)
    pool.shutdown()
  })
}

///|
async test "WorkerPool Escalated recovers automatically once sliding window elapses" {
  let clock = Ref(10_000L)
  let now = () => @app.UnixMillis::UnixMillis(clock.val) catch { _ => panic() }
  let driver = FakeWorkerDriver::new(AlwaysCrash)
  let budget = try! @core.RestartBudget(
    max_restarts=try! @core.RestartCount(2),
    window=try! @lander_core.TimeLimit::millis(500),
    backoff=[try! @lander_core.TimeLimit::millis(5)],
  )
  let spec = @core.WorkerSpec(restart_policy=Transient, restart_budget=budget)
  @async.with_task_group(group => {
    let pool = WorkerPool(
      group,
      driver as &WorkerDriver,
      app_version="0.12.0",
      spec~,
      now~,
    )
    // Crash 1
    let r1 = Ok(
      pool.call(Batch, pool_test_request("ws-poison", ListWorkspaceIntent)),
    ) catch {
      e => Err(e)
    }
    assert_true(r1 is Err(WorkerFailed(_)))
    clock.val += 20L
    // Crash 2 -> Escalated
    let r2 = Ok(
      pool.call(Batch, pool_test_request("ws-poison", ListWorkspaceIntent)),
    ) catch {
      e => Err(e)
    }
    assert_true(r2 is Err(WorkerFailed(_)))
    assert_true(pool.activity().rows is [{ state: Escalated, .. }])
    assert_eq(pool.activity().rows[0].countdown.map(d => d.to_int()), Some(480))
    // Within 500ms window -> RestartBudgetExhausted
    clock.val += 100L
    let r3 = Ok(
      pool.call(Batch, pool_test_request("ws-poison", ListWorkspaceIntent)),
    ) catch {
      e => Err(e)
    }
    assert_true(r3 is Err(RestartBudgetExhausted))
    // Advance past 500ms sliding window and fix worker -> automatic recovery!
    clock.val += 600L
    driver.behavior.val = EchoOk
    let r4 = pool.call(
      Batch,
      pool_test_request("ws-healthy", ListWorkspaceIntent),
    )
    assert_true(r4 is Ok(_))
    pool.shutdown()
  })
}

///|
async test "WorkerPool rejects version mismatch during Hello handshake" {
  let driver = FakeWorkerDriver::new(WrongHandshakeVersion)
  let budget = try! @core.RestartBudget(
    max_restarts=try! @core.RestartCount(2),
    window=try! @lander_core.TimeLimit::seconds(10),
    backoff=[try! @lander_core.TimeLimit::millis(10)],
  )
  let spec = @core.WorkerSpec(restart_policy=Transient, restart_budget=budget)
  @async.with_task_group(group => {
    let pool = WorkerPool(
      group,
      driver as &WorkerDriver,
      app_version="0.12.0",
      spec~,
    )
    let res = Ok(
      pool.call(Batch, pool_test_request("ws-1", ListWorkspaceIntent)),
    ) catch {
      e => Err(e)
    }
    match res {
      Err(WorkerFailed(msg)) =>
        assert_true(msg.contains("ProtocolVersionMismatch"))
      other =>
        fail("expected version mismatch error, got \{@debug.to_string(other)}")
    }
    pool.shutdown()
  })
}

///|
/// Waits until the pool ends this worker. The limit is only a guard against a worker that
/// never ends.
async fn FakeWorkerSession::wait_retired(self : FakeWorkerSession) -> Unit {
  @async.with_timeout(30_000, () => ignore((self as &WorkerSession).wait_exit()))
}

///|
async test "WorkerPool retires idle workers and starts a new one for the next call" {
  let driver = FakeWorkerDriver::new(EchoOk)
  // The calls keep the usual limit, because both of them must have success also on a
  // busy machine.
  let spec = @core.WorkerSpec(
    restart_policy=Transient,
    idle_timeout=try! @lander_core.TimeLimit::millis(60),
    stop_grace=try! @lander_core.TimeLimit::millis(50),
  )
  @async.with_task_group(group => {
    let pool = WorkerPool(
      group,
      driver as &WorkerDriver,
      app_version="0.12.0",
      spec~,
    )
    let r1 = pool.call(Batch, pool_test_request("ws-1", ListWorkspaceIntent))
    assert_true(r1 is Ok(_))
    assert_eq(driver.spawn_count.val, 1)
    driver.sessions[0].wait_retired()
    let r2 = pool.call(Batch, pool_test_request("ws-1", ListWorkspaceIntent))
    assert_true(r2 is Ok(_))
    assert_eq(driver.spawn_count.val, 2)
    pool.shutdown()
  })
}

///|
async test "WorkerPool ends a hung worker after the call timeout" {
  // The worker answers the handshake and then hangs for longer than each limit here.
  let driver = FakeWorkerDriver::new(SlowEcho(120_000))
  let spec = @core.WorkerSpec(
    restart_policy=Transient,
    // Time for a busy machine to start the worker and to give it the call.
    call_timeout=try! @lander_core.TimeLimit::millis(2000),
    stop_grace=try! @lander_core.TimeLimit::millis(50),
  )
  @async.with_task_group(group => {
    let pool = WorkerPool(
      group,
      driver as &WorkerDriver,
      app_version="0.12.0",
      spec~,
    )
    let result = Ok(
      pool.call(Batch, pool_test_request("ws-1", EvaluateWorkspaceSdlc)),
    ) catch {
      e => Err(e)
    }
    assert_true(result is Err(TimedOut(_)))
    assert_eq(driver.requests.length(), 1)
    // The pool still runs, so the timeout ends the worker and not the shutdown.
    driver.sessions[0].wait_retired()
    // A hung process does not have to react to a closed input.
    assert_true(driver.sessions[0].killed.val)
    pool.shutdown()
  })
}

///|
async test "WorkerPool tears down child cleanly on shutdown during Starting and outer TaskGroup cancel" {
  // (a) Shutdown while Hello handshake is still in-flight must cancel startup
  // immediately and tear down the spawned session within stop_grace (well below
  // a multi-second handshake or the 60s default call timeout).
  let driver1 = FakeWorkerDriver::new(SlowHandshake(3000))
  @async.with_task_group(group => {
    let pool = WorkerPool(
      group,
      driver1 as &WorkerDriver,
      app_version="0.12.0",
      spec=@core.WorkerSpec(stop_grace=try! @lander_core.TimeLimit::millis(50)),
    )
    let call_res : Ref[Result[@core.WorkerReply, WorkerPoolError]?] = Ref(None)
    group.spawn_bg(() => {
      call_res.val = Some(
        Ok(pool.call(Batch, pool_test_request("ws-start", ListWorkspaceIntent))) catch {
          err => Err(err)
        },
      )
    })
    while driver1.sessions.is_empty() {
      driver1.spawned.wait()
    }
    let t0 = system_time().to_int64()
    pool.shutdown()
    let elapsed_ms = system_time().to_int64() - t0
    // Generous deadlock guard only; exited + Stopping below prove deterministic teardown.
    assert_true(elapsed_ms < 30_000L)
    assert_eq(driver1.sessions.length(), 1)
    assert_eq(driver1.sessions[0].exited.val, true)
    assert_true(call_res.val is Some(Err(Stopping)))
  })

  // (b) Cancelling the outer TaskGroup while a worker is Ready must tear down the session cleanly.
  let driver2 = FakeWorkerDriver::new(EchoOk)
  @async.with_task_group(outer => {
    let pool = WorkerPool(
      outer,
      driver2 as &WorkerDriver,
      app_version="0.12.0",
      spec=@core.WorkerSpec(stop_grace=try! @lander_core.TimeLimit::millis(50)),
    )
    let r = pool.call(
      Batch,
      pool_test_request("ws-cancel", ListWorkspaceIntent),
    )
    assert_true(r is Ok(_))
    assert_eq(driver2.sessions.length(), 1)
    assert_eq(driver2.sessions[0].exited.val, false)
    outer.return_immediately(())
  })
  assert_eq(driver2.sessions[0].exited.val, true)
}

///|
async test "WorkerPool rejects calls after shutdown without starting a process" {
  let driver = FakeWorkerDriver::new(EchoOk)
  @async.with_task_group(group => {
    let pool = WorkerPool(group, driver as &WorkerDriver, app_version="0.12.0")
    pool.shutdown()
    pool.shutdown()
    let result = Ok(
      pool.call(Batch, pool_test_request("late", ListWorkspaceIntent)),
    ) catch {
      error => Err(error)
    }
    assert_true(result is Err(Stopping))
    assert_eq(driver.spawn_count.val, 0)
  })
}

///|
/// Choose a pair separated by the live rendezvous membership, independently
/// of fixed-size modulo placement.
fn separated_workspace(slot : @workers.Slot) -> String {
  let pair = try! @workers.Membership([
    try! @workers.Slot::from_int(0),
    try! @workers.Slot::from_int(1),
  ])
  for i in 0..<256 {
    let name = "elastic-\{i}"
    let (workspace, _) = pool_test_workspace(name)
    if pair.select(@core.workspace_hash(workspace)) == slot {
      return name
    }
  }
  abort("no workspace routed to candidate")
}

///|
priv struct BlockedAnalysis {
  pool : WorkerPool
  driver : FakeWorkerDriver
  events : @aqueue.Queue[@workers.PoolMetrics]
  held : String
  other : String
  release : () -> Unit
}

///|
async fn BlockedAnalysis::until(
  self : BlockedAnalysis,
  matches : (@workers.PoolMetrics) -> Bool,
) -> @workers.PoolMetrics {
  let mut snapshot = self.events.get()
  while !matches(snapshot) {
    snapshot = self.events.get()
  }
  snapshot
}

///|
/// Start one call on slot zero. The test controls when it can finish and can
/// await membership or permit transitions without relying on scheduler order.
async fn with_blocked_analysis(
  run : async (BlockedAnalysis) -> Unit,
  policy~ : @core.AnalysisPoolPolicy = @core.AnalysisPoolPolicy(
    threshold=try! @lander_core.TimeLimit::millis(5),
    cooldown=try! @lander_core.TimeLimit::millis(10),
    idle=try! @lander_core.TimeLimit::millis(80),
  ),
  fixed? : @core.PoolSize,
  move_active~ : Bool = false,
  stop_active~ : Bool = false,
) -> Unit {
  let started = Ref(false)
  let started_cond = @cond_var.Cond()
  let released = Ref(false)
  let release_cond = @cond_var.Cond()
  let driver = FakeWorkerDriver::new(
    GateFirst(started, started_cond, released, release_cond),
  )
  let zero = separated_workspace(try! @workers.Slot::from_int(0))
  let one = separated_workspace(try! @workers.Slot::from_int(1))
  let (held, other) = if move_active { (one, zero) } else { (zero, one) }
  let events : @aqueue.Queue[@workers.PoolMetrics] = @aqueue.Queue(
    kind=Unbounded,
  )
  @async.with_timeout(5000, () => {
    @async.with_task_group(group => {
      let pool = WorkerPool(
        group,
        driver as &WorkerDriver,
        app_version="0.12.0",
        spec=@core.WorkerSpec(
          stop_grace=try! @lander_core.TimeLimit::millis(50),
        ),
        policy~,
        pool_size?=fixed,
        measure=snapshot => ignore(try! events.try_put(snapshot)),
      )
      let first = group.spawn(() => {
        Ok(pool.call(Batch, pool_test_request(held, ListWorkspaceIntent))) catch {
          err => Err(err)
        }
      })
      while !started.val {
        started_cond.wait()
      }
      let release = () => {
        released.val = true
        release_cond.broadcast()
      }
      defer release()
      let blocked : BlockedAnalysis = {
        pool,
        driver,
        events,
        held,
        other,
        release,
      }
      ignore(blocked.until(m => m.reason is Dispatched(_)))
      run(blocked)
      release()
      let result = first.wait()
      if stop_active {
        assert_true(
          result is Err(WorkerFailed("Worker stopped before call completed")),
        )
      } else {
        assert_true(result is Ok(Ok(_)))
      }
      pool.shutdown()
    })
  })
}

///|
async test "elastic growth runs an independent workspace, isolates the owner, and retires the spare" {
  with_blocked_analysis(async fn(blocked) {
    let pool = blocked.pool
    let reply = pool.call(
      Interactive,
      pool_test_request(blocked.other, ReadResourceView),
    )
    assert_true(reply is Ok(_))
    let growth = blocked.until(m => m.reason is Grew(_))
    assert_eq(growth.slots, 2)
    let active = pool.activity()
    assert_true(
      active.pool
      is Some({ mode: Elastic, members: 2U, live: 2U, busy: 1U, ready: 1U, .. }),
    )
    assert_true(
      active.rows
      is [
        { slot: Some(0U), state: Busy, .. },
        { slot: Some(1U), state: Ready, .. },
      ],
    )
    assert_eq(
      active.rows[0].work.map(w => w.workspace),
      Some(
        pool_test_request(blocked.held, ListWorkspaceIntent).workspace_id.activity_reference(),
      ),
    )
    let queued = Ok(
      pool.call(
        Interactive,
        pool_test_request(blocked.held, ReadResourceView),
        deadline=@workers.Deadline::after(
          try! @lander_core.TimeLimit::millis(20),
        ),
      ),
    ) catch {
      err => Err(err)
    }
    assert_true(queued is Err(QueuedTimedOut))
    assert_eq(blocked.driver.dispatch_log, [
      (0, ListWorkspaceIntent),
      (1, ReadResourceView),
    ])
    (blocked.release)()
    let retired = blocked.until(m => m.reason is Removed(_))
    assert_eq(retired.slots, 1)
    assert_true(
      pool.activity().pool is Some({ members: 1U, revision: Some(rev), .. }) &&
      rev == retired.revision,
    )
    assert_true(retired.revision > growth.revision)
    assert_eq(blocked.driver.spawn_count.val, 2)
  })
}

///|
async test "a single hot workspace, host cap and explicit fixed rollback each prevent growth" {
  let one = try! @core.PoolSize(1)
  for scenario in 0..<3 {
    let policy = @core.AnalysisPoolPolicy(
      host_budget?=if scenario == 1 { Some(one) } else { None },
      threshold=try! @lander_core.TimeLimit::millis(5),
    )
    with_blocked_analysis(
      policy~,
      fixed?=if scenario == 2 { Some(one) } else { None },
      async fn(blocked) {
        let name = if scenario == 0 { blocked.held } else { blocked.other }
        let result = Ok(
          blocked.pool.call(
            Batch,
            pool_test_request(name, ListWorkspaceDictionary),
            deadline=@workers.Deadline::after(
              try! @lander_core.TimeLimit::millis(40),
            ),
          ),
        ) catch {
          err => Err(err)
        }
        assert_true(result is Err(QueuedTimedOut))
        assert_eq(blocked.driver.spawn_count.val, 1)
        (blocked.release)()
        ignore(
          blocked.pool.call(
            Batch,
            pool_test_request(name, ListWorkspaceProblems),
          ),
        )
        assert_eq(blocked.driver.dispatch_log.map(p => p.1), [
          ListWorkspaceIntent,
          ListWorkspaceProblems,
        ])
      },
    )
  }
}

///|
async test "failed candidate Hello keeps the existing owner and never dispatches to the candidate" {
  with_blocked_analysis(async fn(blocked) {
    blocked.driver.behavior.val = WrongHandshakeVersion
    @async.with_task_group(group => {
      let pending = group.spawn(() => {
        blocked.pool.call(
          Batch,
          pool_test_request(blocked.other, ListWorkspaceDictionary),
        )
      })
      let failure = blocked.until(m => m.reason is StartupFailed(_))
      assert_eq(failure.slots, 1)
      (blocked.release)()
      assert_true(pending.wait() is Ok(_))
      assert_eq(blocked.driver.dispatch_log, [
        (0, ListWorkspaceIntent),
        (0, ListWorkspaceDictionary),
      ])
    })
  })
}

///|
async test "shutdown cancels growth during Hello and drains all children" {
  with_blocked_analysis(stop_active=true, async fn(blocked) {
    blocked.driver.behavior.val = SlowHandshake(3000)
    @async.with_task_group(group => {
      let pending = group.spawn(() => {
        Ok(
          blocked.pool.call(
            Batch,
            pool_test_request(blocked.other, ListWorkspaceDictionary),
          ),
        ) catch {
          e => Err(e)
        }
      })
      while blocked.driver.sessions.length() < 2 {
        blocked.driver.spawned.wait()
      }
      blocked.pool.shutdown()
      assert_true(pending.wait() is Err(Stopping))
      assert_eq(blocked.driver.sessions.length(), 2)
      for session in blocked.driver.sessions {
        assert_true(session.exited.val)
      }
      assert_eq(blocked.driver.dispatch_log.length(), 1)
    })
  })
}

///|
async test "bounded admission protects refresh through refusal, cancellation and expiry" {
  with_workspace_app("pending-refresh", _ => (), async fn(app, target, _) {
    let policy = @core.AnalysisPoolPolicy(
      limits=try! @workers.QueueLimits(pending=1, waiters=1),
      interactive_wait=try! @lander_core.TimeLimit::millis(25),
    )
    with_blocked_analysis(policy~, fixed=try! @core.PoolSize(1), async fn(
      blocked,
    ) {
      let pool = blocked.pool
      let executor : PooledWorkerExecutor = { app, pool, }
      let submit = async fn(
        priority : @core.CallPriority,
      ) -> Result[Json, Refusal] {
        Ok(
          executor.dispatch_raw(
            target,
            ListWorkspaceIntent,
            priority,
            target.to_json(),
          ),
        ) catch {
          err => Err(err)
        }
      }
      app.bump_workspace_generation(target.workspace)
      @async.with_task_group(group => {
        let pending = group.spawn(() => submit(Batch), allow_failure=true)
        ignore(blocked.until(m => m.pending == 1))
        let rejected = submit(Batch)
        assert_eq(rejected, Err(Refusal(WorkerPoolError::Overloaded.message())))
        let waiting = submit(Interactive)
        assert_eq(
          waiting,
          Err(Refusal(WorkerPoolError::AdmissionTimedOut.message())),
        )
        assert_true(
          pool.activity().pool
          is Some(
            {
              mode: Fixed,
              queued: 1U,
              admission: Some({ refused: 1UL, expired: 1UL, blocked: 0U, }),
              ..
            },
          ),
        )
        // Submit directly so workspace preparation cannot yield before
        // admission. Waiting producers change without a measurement event.
        let submitted : @aqueue.Queue[Unit] = @aqueue.Queue(kind=Unbounded)
        let probe = group.spawn(() => {
          submitted.put(())
          Ok(
            pool.call(
              Interactive,
              pool_test_request(blocked.held, ReadScorecard),
            ),
          ) catch {
            err => Err(err)
          }
        })
        submitted.get()
        let pressure = pool.activity().pool
        assert_eq(probe.wait(), Err(WorkerPoolError::AdmissionTimedOut))
        assert_true(
          pressure is Some({ admission: Some({ blocked: 1U, .. }), .. }),
        )
        assert_true(app.workspace_refresh(target.workspace).pending)
        pending.cancel()
        ignore(pending.wait() catch { _ => Err(Refusal("cancelled")) })
      })
      let request = {
        ..pool_test_request("pending-refresh", ListWorkspaceIntent),
        workspace_id: target.workspace,
      }
      let expiry = Ok(
        pool.submit(
          Batch,
          request,
          @workers.Deadline::after(try! @lander_core.TimeLimit::millis(25)),
          Some(app),
        ),
      ) catch {
        e => Err(e)
      }
      assert_true(expiry is Err(QueuedTimedOut))
      ignore(blocked.until(m => m.reason is DeadlineExpired(Queued)))
      assert_true(app.workspace_refresh(target.workspace).pending)
      assert_eq(blocked.driver.requests.length(), 1)
      @async.with_task_group(group => {
        let next = group.spawn(() => submit(Batch))
        ignore(blocked.until(m => m.reason is Submitted && m.pending == 1))
        app.bump_workspace_generation(target.workspace)
        blocked.driver.behavior.val = ApplicationRefusal
        (blocked.release)()
        assert_eq(next.wait(), Err(Refusal("denied")))
      })
      assert_eq(blocked.driver.requests.length(), 2)
      let refused = blocked.driver.requests[1]
      assert_eq(refused.generation.to_int64(), 2L)
      assert_true(refused.force_rehash)
      assert_true(app.workspace_refresh(target.workspace).pending)
      blocked.driver.behavior.val = EchoOk
      assert_true(submit(Batch) is Ok(_))
      assert_true(blocked.driver.requests[2].force_rehash)
      assert_false(app.workspace_refresh(target.workspace).pending)
      assert_true(submit(Batch) is Ok(_))
      assert_false(blocked.driver.requests[3].force_rehash)
      assert_eq(blocked.driver.spawn_count.val, 1)
    })
  })
}

///|
async test "an edit during execution survives the older successful result" {
  with_workspace_app("inflight-edit", _ => (), async fn(app, target, _) {
    let started = Ref(false)
    let started_cond = @cond_var.Cond()
    let released = Ref(false)
    let release_cond = @cond_var.Cond()
    let driver = FakeWorkerDriver::new(
      GateFirst(started, started_cond, released, release_cond),
    )
    @async.with_task_group(group => {
      let pool = WorkerPool(
        group,
        driver as &WorkerDriver,
        app_version="0.12.0",
      )
      let executor : PooledWorkerExecutor = { app, pool, }
      let submit = async fn() {
        ignore(
          executor.dispatch_raw(
            target,
            ListWorkspaceIntent,
            Batch,
            target.to_json(),
          ),
        )
      }
      app.bump_workspace_generation(target.workspace)
      let first = group.spawn(submit)
      while !started.val {
        started_cond.wait()
      }
      app.bump_workspace_generation(target.workspace)
      released.val = true
      release_cond.broadcast()
      first.wait()
      assert_true(app.workspace_refresh(target.workspace).pending)
      submit()
      assert_eq(driver.requests.map(req => req.generation.to_int64()), [1L, 2L])
      assert_eq(driver.requests.map(req => req.force_rehash), [true, true])
      assert_false(app.workspace_refresh(target.workspace).pending)
      pool.shutdown()
    })
  })
}

///|
async test "a newly placed workspace cannot overlap its still-active original owner" {
  with_blocked_analysis(move_active=true, async fn(blocked) {
    @async.with_task_group(group => {
      let independent = group.spawn(() => {
        blocked.pool.call(
          Batch,
          pool_test_request(blocked.other, ListWorkspaceDictionary),
        )
      })
      ignore(blocked.until(m => m.reason is Grew(_)))
      let early = Ok(
        blocked.pool.call(
          Interactive,
          pool_test_request(blocked.held, ReadResourceView),
          deadline=@workers.Deadline::after(
            try! @lander_core.TimeLimit::millis(20),
          ),
        ),
      ) catch {
        e => Err(e)
      }
      assert_true(early is Err(QueuedTimedOut))
      ignore(blocked.until(m => m.reason is DeadlineExpired(Queued)))
      assert_eq(blocked.driver.dispatch_log, [(0, ListWorkspaceIntent)])
      let transfer = group.spawn(() => {
        blocked.pool.call(
          Interactive,
          pool_test_request(blocked.held, ReadScorecard),
        )
      })
      ignore(blocked.until(m => m.reason is Submitted && m.pending == 2))
      (blocked.release)()
      assert_true(transfer.wait() is Ok(_))
      assert_true(independent.wait() is Ok(_))
      assert_eq(blocked.driver.dispatch_log.length(), 3)
      assert_true(blocked.driver.dispatch_log.contains((1, ReadScorecard)))
      assert_true(
        blocked.driver.dispatch_log.contains((0, ListWorkspaceDictionary)),
      )
    })
  })
}

///|
test "omitting worker_pool_size enables elastic analysis and explicit one preserves fixed rollback" {
  let policy = @core.AnalysisPoolPolicy::default()
  let omitted = analysis_pool_policy(policy, None)
  assert_true(omitted.sizing is Elastic(_))
  assert_eq(omitted.sizing.minimum().to_int(), 1)
  assert_eq(omitted.sizing.maximum().to_int(), 2)
  let one = @core.PoolSize::default()
  let fixed = analysis_pool_policy(policy, Some(one))
  assert_true(fixed.sizing is Fixed(size) && size == one)
  assert_eq(fixed.limits, omitted.limits)
  assert_eq(fixed.interactive_wait, omitted.interactive_wait)
}

///|
async test "WorkerPool opt-in idempotent_analysis_retry recovers transparently from a mid-call worker crash" {
  let driver = FakeWorkerDriver::new(CrashOnceThenOk)
  let budget = try! @core.RestartBudget(
    max_restarts=try! @core.RestartCount(3),
    window=try! @lander_core.TimeLimit::seconds(10),
    backoff=[try! @lander_core.TimeLimit::millis(10)],
  )
  let spec = @core.WorkerSpec(restart_policy=Transient, restart_budget=budget)
  @async.with_task_group(group => {
    let pool = WorkerPool(
      group,
      driver as &WorkerDriver,
      app_version="0.12.0",
      spec~,
    )
    let reply = pool.call(
      Batch,
      pool_test_request("ws-1", ListWorkspaceIntent),
      retry=idempotent_analysis_retry(),
    )
    assert_true(reply is Ok(_))
    assert_eq(driver.spawn_count.val, 2)
    pool.shutdown()
  })
}

///|
async test "WorkerPool idempotent_analysis_retry fails fast when restart budget is exhausted" {
  let driver = FakeWorkerDriver::new(AlwaysCrash)
  let budget = try! @core.RestartBudget(
    max_restarts=try! @core.RestartCount(1),
    window=try! @lander_core.TimeLimit::seconds(10),
    backoff=[try! @lander_core.TimeLimit::millis(10)],
  )
  let spec = @core.WorkerSpec(restart_policy=Transient, restart_budget=budget)
  @async.with_task_group(group => {
    let pool = WorkerPool(
      group,
      driver as &WorkerDriver,
      app_version="0.12.0",
      spec~,
    )
    // First call crashes worker #1 and retries once, hitting worker #2 crash -> WorkerFailed
    let r1 = Ok(
      pool.call(
        Batch,
        pool_test_request("ws-1", ListWorkspaceIntent),
        retry=idempotent_analysis_retry(),
      ),
    ) catch {
      e => Err(e)
    }
    assert_true(r1 is Err(WorkerFailed(_)) || r1 is Err(RestartBudgetExhausted))
    assert_true(driver.spawn_count.val <= 2)
    pool.shutdown()
  })
}
