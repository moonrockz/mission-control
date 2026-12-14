///|
priv enum FakeBehavior {
  EchoOk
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
  crashed_once : Ref[Bool]
  sessions : Array[FakeWorkerSession]
}

///|
fn FakeWorkerDriver::new(behavior : FakeBehavior) -> FakeWorkerDriver {
  {
    behavior: Ref(behavior),
    spawn_count: Ref(0),
    dispatch_log: [],
    crashed_once: Ref(false),
    sessions: [],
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
    crashed_once: self.crashed_once,
    pending_replies: @aqueue.Queue(kind=Unbounded),
    exit_cond: @cond_var.Cond(),
    exited: Ref(false),
    killed: Ref(false),
  }
  self.sessions.push(session)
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
    assert_true(
      pool.activity_rows(system_time())[0] is { state: Idle, child: None, .. },
    )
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

    pool.slots[0].reaped(1L)
    let row = pool.activity_rows(system_time())[0]
    @expect.expect_all(s => {
      s.expect(row.child is Some({ pid: 1002U, .. })).to_equal(true)
      s.expect(row.restarts).to_equal(1U)
      s.expect(row.state is Ready).to_equal(true)
    })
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
      // Calls 2 & 3 (Batch dictionary & sdlc) queue behind intent in FIFO order
      calls.spawn_bg(() => {
        ignore(
          pool.call(Batch, pool_test_request("ws-1", ListWorkspaceDictionary)),
        )
      })
      while pool.slots[0].pending.length() < 2 {
        @async.sleep(1)
      }
      calls.spawn_bg(() => {
        ignore(
          pool.call(Batch, pool_test_request("ws-1", EvaluateWorkspaceSdlc)),
        )
      })
      while pool.slots[0].pending.length() < 3 {
        @async.sleep(1)
      }
      // Call 4 (Interactive read_resource_view) queues last, then jumps ahead
      calls.spawn_bg(() => {
        ignore(
          pool.call(Interactive, pool_test_request("ws-1", ReadResourceView)),
        )
      })
      while pool.slots[0].pending.length() < 4 {
        @async.sleep(1)
      }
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
          s.expect(row.queued).to_equal(3U)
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
    assert_true(pool.activity_rows(now())[0].state is Escalated)
    assert_eq(
      pool.activity_rows(now())[0].countdown.map(d => d.to_int()),
      Some(480),
    )
    // Within 500ms window -> RestartBudgetExhausted
    clock.val += 100L
    let r3 = Ok(
      pool.call(Batch, pool_test_request("ws-poison", ListWorkspaceIntent)),
    ) catch {
      e => Err(e)
    }
    assert_true(r3 is Err(RestartBudgetExhausted))
    assert_eq(
      pool.activity_rows(now())[0].countdown.map(d => d.to_int()),
      Some(380),
    )
    // Advance past 500ms sliding window and fix worker -> automatic recovery!
    clock.val += 600L
    assert_eq(
      pool.activity_rows(now())[0].countdown.map(d => d.to_int()),
      Some(0),
    )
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
async test "WorkerPool retires idle workers and kills hung workers after call timeout" {
  let driver = FakeWorkerDriver::new(EchoOk)
  let spec = @core.WorkerSpec(
    restart_policy=Transient,
    call_timeout=try! @lander_core.TimeLimit::millis(80),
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
    @async.sleep(120)
    assert_true(
      pool.activity_rows(system_time())[0] is { state: Idle, child: None, .. },
    )
    let r2 = pool.call(Batch, pool_test_request("ws-1", ListWorkspaceIntent))
    assert_eq(pool.activity_rows(system_time())[0].restarts, 0U)
    assert_true(r2 is Ok(_))
    assert_eq(driver.spawn_count.val, 2)
    driver.behavior.val = SlowEcho(500)
    let r3 = Ok(
      pool.call(Batch, pool_test_request("ws-1", EvaluateWorkspaceSdlc)),
    ) catch {
      e => Err(e)
    }
    assert_true(r3 is Err(TimedOut(_)))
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
      @async.sleep(1)
    }
    let t0 = system_time().to_int64()
    pool.shutdown()
    let elapsed_ms = system_time().to_int64() - t0
    assert_true(elapsed_ms < 1000L)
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
