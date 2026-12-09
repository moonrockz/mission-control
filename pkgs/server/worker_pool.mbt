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
  mut session_gen : Int64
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
    session_gen: 0L,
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
async fn teardown_session(
  session : &WorkerSession,
  stop_grace_ms : Int32,
) -> Int32 noraise {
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
        self.session_gen += 1L
        let gen = self.session_gen
        let slot_index = self.slot_index
        let driver = self.driver
        let app_version = self.app_version
        let call_timeout_ms = self.spec.call_timeout().to_millis()
        let stop_grace_ms = self.spec.stop_grace().to_millis()
        group.spawn_bg(no_wait=true, () => {
          let spawned : Result[&WorkerSession, WorkerTransportError] = Ok(
            driver.spawn(slot=slot_index),
          ) catch {
            err => Err(err)
          }
          match spawned {
            Err(err) =>
              self.push(HandshakeFailed(session_gen=gen, reason=err.message()))
            Ok(session) => {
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
                Ok(_) => self.push(HandshakeOk(session_gen=gen, session~))
                Err(reason) => {
                  ignore(teardown_session(session, stop_grace_ms))
                  self.push(HandshakeFailed(session_gen=gen, reason~))
                }
              }
            }
          }
        })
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
        let gen = self.session_gen
        let timeout_ms = self.spec.call_timeout().to_millis()
        let envelope : @core.WorkerRequestEnvelope = {
          id: call_id.to_int64(),
          message: Call(call.request),
        }
        group.spawn_bg(no_wait=true, () => {
          let outcome = @async.with_timeout_opt(timeout_ms, () => {
            try {
              session.send_request(envelope)
              let reply_env = session.recv_reply()
              if reply_env.id != call_id.to_int64() {
                Err(
                  "worker replied with mismatched call id \{reply_env.id} (expected \{call_id.to_int64()})",
                )
              } else {
                Ok(reply_env.reply)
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
              let code = teardown_session(session, grace_ms)
              self.push(ProcessExited(session_gen=gen, code~))
            })
          }
          None => {
            // Spawning child not yet attached; signal exit so Stopping finishes.
            let gen = self.session_gen
            self.push(ProcessExited(session_gen=gen, code=0))
          }
        }
      KillWorker =>
        if self.session is Some(session) {
          self.session = None
          session.kill()
          group.spawn_bg(no_wait=true, () => ignore(session.wait_exit()))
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
    }
  }
  // If we transitioned to Ready, schedule an idle-retirement timer.
  if self.supervisor.state() is Ready(..) {
    self.idle_gen += 1L
    let igen = self.idle_gen
    let idle_ms = self.spec.idle_timeout().to_millis()
    group.spawn_bg(no_wait=true, () => {
      @async.sleep(idle_ms)
      self.push(IdleTick(idle_gen=igen))
    })
  } else {
    // Invalidate any pending idle timer when leaving Ready.
    self.idle_gen += 1L
  }
}

///|
async fn WorkerSlot::run(self : WorkerSlot) -> Unit noraise {
  @async.with_task_group(group => {
    for ;; {
      let cmd = self.events.get() catch { _ => break }
      let now = (self.now)()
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
            Stopping(active_call=Some(id), ..) => id == call_id
            _ => false
          }
          if !is_active {
            self.fail_pending(call_id, Cancelled)
          }
          self.apply_actions(group, actions)
        }
        HandshakeOk(session_gen~, session~) =>
          if session_gen != self.session_gen ||
            !(self.supervisor.state() is Starting) {
            let grace = self.spec.stop_grace().to_millis()
            group.spawn_bg(no_wait=true, () => {
              ignore(teardown_session(session, grace))
            })
          } else {
            self.session = Some(session)
            let gen = session_gen
            // Watch for unexpected exit while Ready.
            group.spawn_bg(no_wait=true, () => {
              let code = session.wait_exit()
              self.push(ProcessExited(session_gen=gen, code~))
            })
            let (next_sup, actions) = self.supervisor.step(HandshakeOk(now~))
            self.supervisor = next_sup
            self.apply_actions(group, actions)
          }
        HandshakeFailed(session_gen~, reason~) =>
          if session_gen == self.session_gen {
            let (next_sup, actions) = self.supervisor.step(
              SpawnOrHandshakeFailed(reason~, now~),
            )
            self.supervisor = next_sup
            self.apply_actions(group, actions)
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
                group.spawn_bg(no_wait=true, () => ignore(session.wait_exit()))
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
              Stopping(..) => {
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
      if self.supervisor.state() is Stopped {
        break
      }
    }
    // Fail any lingering callers cleanly before exiting the slot loop.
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
  }
}

///|
/// Supervised pool of child analysis workers with workspace-affinity routing
/// and two-tier `Interactive`/`Batch` priority queueing (SUP-1, SUP-2).
pub struct WorkerPool {
  priv pool_size : @core.PoolSize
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
  { pool_size, slots: ReadOnlyArray::from_array(slots), }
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
  let driver = ProcessWorkerDriver(group, starter, spec~, log~) as &WorkerDriver
  WorkerPool(group, driver, app_version~, pool_size~, spec~, now~, log~)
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
