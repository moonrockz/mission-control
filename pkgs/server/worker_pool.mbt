// Async supervised worker pool built on the pure `@core.WorkerSupervisor`
// state machine (SUP-1, SUP-2, P2-3, P2-4, P3-7).

///|
/// Raised when a `WorkerPool::call` cannot be completed by any worker.
#derive(Eq, Debug)
pub(all) suberror WorkerPoolError {
  RestartBudgetExhausted
  Stopping
  TimedOut(String)
  WorkerFailed(String)
  Cancelled
}

///|
/// Human-readable message for a `WorkerPoolError`.
pub fn WorkerPoolError::message(self : WorkerPoolError) -> String {
  match self {
    RestartBudgetExhausted =>
      "Analysis worker restart budget exhausted; retrying automatically after the cooldown window."
    Stopping => "Server is stopping."
    TimedOut(msg) => "Analysis worker call timed out: \{msg}"
    WorkerFailed(msg) => "Analysis worker failed: \{msg}"
    Cancelled => "Analysis worker call was cancelled."
  }
}

///|
priv struct PendingWorkerCall {
  submitted : Int64
  call_id : @core.CallId
  priority : @core.CallPriority
  request : @core.WorkerCallRequest
  result : Ref[Result[@core.WorkerReply, WorkerPoolError]?]
  done : @cond_var.Cond
}

///|
fn PendingWorkerCall::resolve(
  self : PendingWorkerCall,
  outcome : Result[@core.WorkerReply, WorkerPoolError],
) -> Unit {
  if self.result.val is None {
    self.result.val = Some(outcome)
    self.done.broadcast()
  }
}

///|
priv enum SlotCommand {
  Submit(PendingWorkerCall)
  Cancel(@core.CallId)
  HandshakeOk(session_gen~ : Int64, session~ : &WorkerSession)
  HandshakeFailed(session_gen~ : Int64, reason~ : String)
  CallReply(
    session_gen~ : Int64,
    call_id~ : @core.CallId,
    reply~ : @core.WorkerReply,
  )
  CallFailed(
    session_gen~ : Int64,
    call_id~ : @core.CallId,
    reason~ : String,
    timed_out~ : Bool,
  )
  ProcessExited(session_gen~ : Int64, code~ : Int32)
  IdleTick(idle_gen~ : Int64)
  BackoffTick(backoff_gen~ : Int64)
  Shutdown
}

///|
/// One supervised worker slot running a single serialized event loop driven by
/// `@core.WorkerSupervisor::step`.
priv struct WorkerSlot {
  slot_index : Int32
  spec : @core.WorkerSpec
  app_version : String
  driver : &WorkerDriver
  now : () -> @app.UnixMillis
  log : async (String) -> Unit noraise
  events : @aqueue.Queue[SlotCommand]
  pending : Map[@core.CallId, PendingWorkerCall]
  mut supervisor : @core.WorkerSupervisor
  mut session : &WorkerSession?
  mut spawn_in_flight : Bool
  mut spawn_task : @async.Task[Unit]?
  mut session_gen : Int64
  mut child : (Int64, ObservedChild)?
  mut last_activity : @app.UnixMillis?
  mut recovering : Bool
  mut restarts : UInt32
  mut idle_gen : Int64
  mut backoff_gen : Int64
  mut next_call_id : @core.CallId
  stopped_flag : Ref[Bool]
  stopped_cond : @cond_var.Cond
}

///|
fn WorkerSlot::WorkerSlot(
  slot_index : Int32,
  spec : @core.WorkerSpec,
  app_version : String,
  driver : &WorkerDriver,
  now : () -> @app.UnixMillis,
  log : async (String) -> Unit noraise,
) -> WorkerSlot {
  {
    slot_index,
    spec,
    app_version,
    driver,
    now,
    log,
    events: @aqueue.Queue(kind=Unbounded),
    pending: Map([]),
    supervisor: @core.WorkerSupervisor(spec~),
    session: None,
    spawn_in_flight: false,
    spawn_task: None,
    session_gen: 0L,
    child: None,
    last_activity: None,
    recovering: false,
    restarts: 0U,
    idle_gen: 0L,
    backoff_gen: 0L,
    next_call_id: @core.CallId::first(),
    stopped_flag: Ref(false),
    stopped_cond: @cond_var.Cond(),
  }
}

///|
fn WorkerSlot::push(self : WorkerSlot, cmd : SlotCommand) -> Unit {
  ignore(self.events.try_put(cmd) catch { _ => false })
}

///|
fn WorkerSlot::fail_pending(
  self : WorkerSlot,
  call_id : @core.CallId,
  err : WorkerPoolError,
) -> Unit {
  if self.pending.get(call_id) is Some(call) {
    self.pending.remove(call_id)
    call.resolve(Err(err))
  }
}

///|
fn WorkerSlot::complete_pending(
  self : WorkerSlot,
  call_id : @core.CallId,
  reply : @core.WorkerReply,
) -> Unit {
  if self.pending.get(call_id) is Some(call) {
    self.pending.remove(call_id)
    call.resolve(Ok(reply))
  }
}

///|
/// Gracefully tears down a worker session: closes stdin, waits up to
/// `stop_grace` for normal exit, kills the process if still alive, and awaits
/// final exit so no zombie or orphan process survives.
async fn WorkerSlot::teardown_session(
  self : WorkerSlot,
  generation : Int64,
  session : &WorkerSession,
  stop_grace_ms : Int32,
) -> Int32 noraise {
  defer self.reaped(generation)
  session.close_input()
  let code = @async.with_timeout_opt(stop_grace_ms, () => session.wait_exit()) catch {
    _ => None
  }
  match code {
    Some(c) => c
    None => {
      session.kill()
      session.wait_exit()
    }
  }
}

///|
async fn WorkerSlot::apply_actions(
  self : WorkerSlot,
  group : @async.TaskGroup[Unit],
  actions : ReadOnlyArray[@core.SupervisorAction],
) -> Unit noraise {
  for action in actions {
    match action {
      SpawnWorker => {
        if self.recovering {
          self.restarts += 1U
          self.recovering = false
        }
        self.session_gen += 1L
        self.spawn_in_flight = true
        let gen = self.session_gen
        let slot_index = self.slot_index
        let driver = self.driver
        let app_version = self.app_version
        let call_timeout_ms = self.spec.call_timeout().to_millis()
        let stop_grace_ms = self.spec.stop_grace().to_millis()
        let task = group.spawn(no_wait=true, () => {
          let mut notified = false
          defer (if !notified {
            self.push(
              HandshakeFailed(
                session_gen=gen,
                reason="worker startup cancelled",
              ),
            )
          })
          let spawned : Result[&WorkerSession, String] = Ok(
            driver.spawn(slot=slot_index),
          ) catch {
            err => Err(reason_of(err))
          }
          match spawned {
            Err(reason) => {
              notified = true
              self.push(HandshakeFailed(session_gen=gen, reason~))
            }
            Ok(session) => {
              if gen == self.session_gen {
                self.child = observed_child(session.pid(), (self.now)()).map(child => {
                  (gen, child)
                })
              }
              let mut handed_off = false
              defer (if !handed_off {
                @async.protect_from_cancel(() => {
                  ignore(self.teardown_session(gen, session, stop_grace_ms))
                })
              })
              let hs : Result[Unit, String] = try {
                let ok = @async.with_timeout_opt(call_timeout_ms, () => {
                  try {
                    run_hello_handshake(session, app_version)
                    Ok(())
                  } catch {
                    err => Err(err.message())
                  }
                })
                match ok {
                  Some(res) => res
                  None => Err("worker Hello handshake timed out")
                }
              } catch {
                error => Err(reason_of(error))
              }
              match hs {
                Ok(_) => {
                  handed_off = true
                  notified = true
                  self.push(HandshakeOk(session_gen=gen, session~))
                }
                Err(reason) => {
                  handed_off = true
                  @async.protect_from_cancel(() => {
                    ignore(self.teardown_session(gen, session, stop_grace_ms))
                  })
                  notified = true
                  self.push(HandshakeFailed(session_gen=gen, reason~))
                }
              }
            }
          }
        })
        self.spawn_task = Some(task)
      }
      DispatchCall(call_id~) => {
        guard self.session is Some(session) else {
          self.push(
            CallFailed(
              session_gen=self.session_gen,
              call_id~,
              reason="worker session unavailable",
              timed_out=false,
            ),
          )
          continue
        }
        guard self.pending.get(call_id) is Some(call) else { continue }
        if measure_journeys {
          (self.log)("journey queue_ms=\{@async.now() - call.submitted}")
        }
        let gen = self.session_gen
        let timeout_ms = self.spec.call_timeout().to_millis()
        let envelope : @core.WorkerRequestEnvelope = Call(
          id=call_id,
          request=call.request,
        )
        group.spawn_bg(no_wait=true, () => {
          let outcome = @async.with_timeout_opt(timeout_ms, () => {
            try {
              session.send_request(envelope)
              match session.recv_reply() {
                Reply(id~, reply~) =>
                  if id != call_id {
                    Err(
                      "worker replied with mismatched call id \{id.to_int64()} (expected \{call_id.to_int64()})",
                    )
                  } else {
                    Ok(reply)
                  }
                HelloAck(..) =>
                  Err("worker replied with unexpected HelloAck for call")
              }
            } catch {
              err => Err(err.message())
            }
          }) catch {
            error => Some(Err(reason_of(error)))
          }
          match outcome {
            Some(Ok(reply)) =>
              self.push(CallReply(session_gen=gen, call_id~, reply~))
            Some(Err(reason)) =>
              self.push(
                CallFailed(session_gen=gen, call_id~, reason~, timed_out=false),
              )
            None =>
              self.push(
                CallFailed(
                  session_gen=gen,
                  call_id~,
                  reason="exceeded \{timeout_ms} ms call timeout",
                  timed_out=true,
                ),
              )
          }
        })
      }
      FailCall(call_id~, reason~) =>
        self.fail_pending(call_id, WorkerFailed(reason))
      FailRestartBudgetExhausted(call_id~) =>
        self.fail_pending(call_id, RestartBudgetExhausted)
      FailStopping(call_id~) => self.fail_pending(call_id, Stopping)
      CloseWorkerInput =>
        match self.session {
          Some(session) => {
            self.session = None
            let gen = self.session_gen
            let grace_ms = self.spec.stop_grace().to_millis()
            group.spawn_bg(no_wait=true, () => {
              let code = @async.protect_from_cancel(() => {
                self.teardown_session(gen, session, grace_ms)
              })
              self.push(ProcessExited(session_gen=gen, code~))
            })
          }
          None =>
            if self.spawn_in_flight {
              if self.spawn_task is Some(task) {
                self.spawn_task = None
                task.cancel()
              }
            } else {
              let gen = self.session_gen
              self.push(ProcessExited(session_gen=gen, code=0))
            }
        }
      KillWorker =>
        if self.session is Some(session) {
          self.session = None
          session.kill()
          let gen = self.session_gen
          group.spawn_bg(no_wait=true, () => {
            @async.protect_from_cancel(() => {
              ignore(self.wait_for_exit(gen, session))
            })
          })
        }
      RecordUnexpectedExit(reason~) =>
        (self.log)(
          "worker_unexpected_exit slot=\{self.slot_index} reason=\{reason}",
        )
      ScheduleBackoffRetry(until~) => {
        self.backoff_gen += 1L
        let bgen = self.backoff_gen
        let now_ms = (self.now)().to_int64()
        let wait_ms = until.to_int64() - now_ms
        let clamped_ms = if wait_ms <= 0L {
          1
        } else if wait_ms > 60_000L {
          60_000
        } else {
          wait_ms.to_int()
        }
        group.spawn_bg(no_wait=true, () => {
          @async.sleep(clamped_ms)
          self.push(BackoffTick(backoff_gen=bgen))
        })
      }
      ScheduleIdleCheck(until~) => {
        self.idle_gen += 1L
        let igen = self.idle_gen
        let now_ms = (self.now)().to_int64()
        let wait_ms = until.to_int64() - now_ms
        let clamped_ms = if wait_ms <= 0L {
          1
        } else if wait_ms > 60_000L {
          60_000
        } else {
          wait_ms.to_int()
        }
        group.spawn_bg(no_wait=true, () => {
          @async.sleep(clamped_ms)
          self.push(IdleTick(idle_gen=igen))
        })
      }
    }
  }
  // If we transitioned to Ready without an explicit ScheduleIdleCheck, schedule
  // an idle-retirement timer.
  let has_explicit_idle = actions.iter().any(a => a is ScheduleIdleCheck(..))
  if self.supervisor.state() is Ready(..) {
    if !has_explicit_idle {
      self.idle_gen += 1L
      let igen = self.idle_gen
      let idle_ms = self.spec.idle_timeout().to_millis()
      let clamped_ms = if idle_ms > 60_000 { 60_000 } else { idle_ms }
      group.spawn_bg(no_wait=true, () => {
        @async.sleep(clamped_ms)
        self.push(IdleTick(idle_gen=igen))
      })
    }
  } else {
    // Invalidate any pending idle timer when leaving Ready.
    self.idle_gen += 1L
  }
}

///|
async fn WorkerSlot::run(self : WorkerSlot) -> Unit noraise {
  let grace_ms = self.spec.stop_grace().to_millis()
  defer (@async.protect_from_cancel(() => {
    if self.spawn_task is Some(task) {
      self.spawn_task = None
      task.cancel()
    }
    if self.session is Some(session) {
      self.session = None
      ignore(self.teardown_session(self.session_gen, session, grace_ms))
    }
    for entry in self.pending {
      entry.1.resolve(Err(Stopping))
    }
    self.pending.clear()
    self.stopped_flag.val = true
    self.stopped_cond.broadcast()
  }) catch {
    _ => {
      self.stopped_flag.val = true
      self.stopped_cond.broadcast()
    }
  })
  @async.with_task_group(group => {
    for ;; {
      let cmd = self.events.get() catch { _ => break }
      let now = (self.now)()
      let previous = self.supervisor.state()
      match cmd {
        Submit(call) => {
          self.pending[call.call_id] = call
          let (next_sup, actions) = self.supervisor.step(
            CallArrived(call_id=call.call_id, priority=call.priority, now~),
          )
          self.supervisor = next_sup
          self.apply_actions(group, actions)
        }
        Cancel(call_id) => {
          let (next_sup, actions) = self.supervisor.step(CancelQueued(call_id~))
          self.supervisor = next_sup
          // Only resolve cancelled if it was still queued (not active).
          let is_active = match self.supervisor.state() {
            Busy(active_call~, ..) => active_call == call_id
            ShuttingDown(active_call=Some(id)) => id == call_id
            _ => false
          }
          if !is_active {
            self.fail_pending(call_id, Cancelled)
          }
          self.apply_actions(group, actions)
        }
        HandshakeOk(session_gen~, session~) => {
          if session_gen == self.session_gen {
            self.spawn_in_flight = false
            self.spawn_task = None
          }
          if session_gen != self.session_gen ||
            !(self.supervisor.state() is Starting) {
            let gen = self.session_gen
            let is_shutting_down = self.supervisor.state() is ShuttingDown(..)
            group.spawn_bg(no_wait=true, () => {
              let code = @async.protect_from_cancel(() => {
                self.teardown_session(session_gen, session, grace_ms)
              })
              if is_shutting_down && session_gen == gen {
                self.push(ProcessExited(session_gen=gen, code~))
              }
            })
          } else {
            self.session = Some(session)
            let gen = session_gen
            // Watch for unexpected exit while Ready.
            group.spawn_bg(no_wait=true, () => {
              let code = self.wait_for_exit(gen, session)
              self.push(ProcessExited(session_gen=gen, code~))
            })
            let (next_sup, actions) = self.supervisor.step(HandshakeOk(now~))
            self.supervisor = next_sup
            self.apply_actions(group, actions)
          }
        }
        HandshakeFailed(session_gen~, reason~) =>
          if session_gen == self.session_gen {
            self.spawn_in_flight = false
            self.spawn_task = None
            match self.supervisor.state() {
              ShuttingDown(..) => {
                let (next_sup, actions) = self.supervisor.step(
                  ChildExitedOrKilled(now~),
                )
                self.supervisor = next_sup
                self.apply_actions(group, actions)
              }
              _ => {
                let (next_sup, actions) = self.supervisor.step(
                  SpawnOrHandshakeFailed(reason~, now~),
                )
                self.supervisor = next_sup
                self.apply_actions(group, actions)
              }
            }
          }
        CallReply(session_gen~, call_id~, reply~) =>
          if session_gen == self.session_gen {
            self.complete_pending(call_id, reply)
            let (next_sup, actions) = self.supervisor.step(
              CallFinished(call_id~, now~),
            )
            self.supervisor = next_sup
            self.apply_actions(group, actions)
          }
        CallFailed(session_gen~, call_id~, reason~, timed_out~) =>
          if session_gen == self.session_gen {
            if !timed_out {
              if self.session is Some(session) {
                self.session = None
                session.kill()
                group.spawn_bg(no_wait=true, () => {
                  @async.protect_from_cancel(() => {
                    ignore(self.wait_for_exit(session_gen, session))
                  })
                })
              }
            }
            if timed_out {
              self.fail_pending(call_id, TimedOut(reason))
            } else {
              self.fail_pending(call_id, WorkerFailed(reason))
            }
            let (next_sup, actions) = self.supervisor.step(
              WorkerCrashedOrTimedOut(reason~, timed_out~, now~),
            )
            self.supervisor = next_sup
            self.apply_actions(group, actions)
          }
        ProcessExited(session_gen~, code~) =>
          if session_gen == self.session_gen {
            self.session = None
            match self.supervisor.state() {
              Ready(..) => {
                let (next_sup, actions) = self.supervisor.step(
                  WorkerExitedUnexpectedly(
                    reason="worker exited with status \{code}",
                    now~,
                  ),
                )
                self.supervisor = next_sup
                self.apply_actions(group, actions)
              }
              IdleRetiring | ShuttingDown(..) => {
                let (next_sup, actions) = self.supervisor.step(
                  ChildExitedOrKilled(now~),
                )
                self.supervisor = next_sup
                self.apply_actions(group, actions)
              }
              _ => ()
            }
          }
        IdleTick(idle_gen~) =>
          if idle_gen == self.idle_gen {
            let (next_sup, actions) = self.supervisor.step(IdleExpired(now~))
            self.supervisor = next_sup
            self.apply_actions(group, actions)
          }
        BackoffTick(backoff_gen~) =>
          if backoff_gen == self.backoff_gen {
            let (next_sup, actions) = self.supervisor.step(BackoffElapsed(now~))
            self.supervisor = next_sup
            self.apply_actions(group, actions)
          }
        Shutdown => {
          let (next_sup, actions) = self.supervisor.step(StopRequested(now~))
          self.supervisor = next_sup
          self.apply_actions(group, actions)
        }
      }
      if previous != self.supervisor.state() {
        self.last_activity = Some(now)
        match (previous, self.supervisor.state()) {
          (Starting | Busy(..), Backoff(..) | Escalated | Idle)
          | (Ready(..), Idle) => self.recovering = true
          _ => ()
        }
      }
      if self.supervisor.state() is Stopped {
        break
      }
    }
  }) catch {
    _ => ()
  }
}

///|
/// Supervised pool of child analysis workers with workspace-affinity routing
/// and two-tier `Interactive`/`Batch` priority queueing (SUP-1, SUP-2).
pub struct WorkerPool {
  priv pool_size : @core.PoolSize
  priv target : @app.ProcessTarget
  priv slots : ReadOnlyArray[WorkerSlot]
}

///|
/// Starts a `WorkerPool` attached to `group` using `driver` to spawn child
/// workers lazily on demand.
pub fn[X] WorkerPool::WorkerPool(
  group : @async.TaskGroup[X],
  driver : &WorkerDriver,
  app_version~ : String,
  pool_size~ : @core.PoolSize = @core.PoolSize::default(),
  spec~ : @core.WorkerSpec = @core.WorkerSpec::default(),
  now~ : () -> @app.UnixMillis = system_time,
  log~ : async (String) -> Unit noraise = write_log,
) -> WorkerPool {
  let slots : Array[WorkerSlot] = []
  for i in 0..<pool_size.to_int() {
    let slot = WorkerSlot(i, spec, app_version, driver, now, log)
    slots.push(slot)
    group.spawn_bg(no_wait=true, () => slot.run())
  }
  { pool_size, target: Unknown, slots: ReadOnlyArray::from_array(slots), }
}

///|
/// Creates a `WorkerPool` backed by real OS child processes spawned via
/// `starter`.
pub fn[X] WorkerPool::from_starter(
  group : @async.TaskGroup[X],
  starter : Starter,
  app_version~ : String,
  pool_size~ : @core.PoolSize = @core.PoolSize::default(),
  spec~ : @core.WorkerSpec = @core.WorkerSpec::default(),
  now~ : () -> @app.UnixMillis = system_time,
  log~ : async (String) -> Unit noraise = write_log,
) -> WorkerPool {
  let extra_env : Map[String, String] = Map([])
  if measure_journeys {
    extra_env["MISSION_CONTROL_BENCH_JOURNEYS"] = "1"
  }
  let driver = ProcessWorkerDriver(group, starter, spec~, log~, extra_env~)
    as &WorkerDriver
  let pool = WorkerPool(
    group,
    driver,
    app_version~,
    pool_size~,
    spec~,
    now~,
    log~,
  )
  { ..pool, target: analysis_target(), }
}

///|
/// Dispatches one analysis request to the worker slot mapped from
/// `request.workspace_id` at `priority`.
pub async fn WorkerPool::call(
  self : WorkerPool,
  priority : @core.CallPriority,
  request : @core.WorkerCallRequest,
) -> @core.WorkerReply raise WorkerPoolError {
  let idx = @core.slot_for_workspace(request.workspace_id, self.pool_size)
  let slot = self.slots[idx]
  let call_id = slot.next_call_id
  slot.next_call_id = call_id.next()
  let pending : PendingWorkerCall = {
    submitted: if measure_journeys {
      @async.now()
    } else {
      0L
    },
    call_id,
    priority,
    request,
    result: Ref(None),
    done: @cond_var.Cond(),
  }
  slot.push(Submit(pending))
  defer (if pending.result.val is None { slot.push(Cancel(call_id)) })
  while pending.result.val is None {
    pending.done.wait()
  }
  match pending.result.val {
    Some(Ok(reply)) => reply
    Some(Err(err)) => raise err
    None => raise Cancelled
  }
}

///|
/// Gracefully stops all worker slots and waits for every child process to exit
/// (within `stop_grace`, killing any hung child).
pub async fn WorkerPool::shutdown(self : WorkerPool) -> Unit noraise {
  for slot in self.slots {
    slot.push(Shutdown)
  }
  for slot in self.slots {
    while !slot.stopped_flag.val {
      slot.stopped_cond.wait()
    }
  }
}

///|
pub extend WorkerPoolError with Eq::{not_equal, equal}

///|
pub extend WorkerPoolError with @debug.Debug::{to_repr}
