// Pure four-target OTP-inspired child worker supervision core (SUP-1, P2-3).
// Designed for later promotion to `moon-lander`. Performs no I/O.

///|
/// Minimum allowed frame byte limit (1 KiB).
pub let min_frame_byte_limit : Int32 = 1_024

///|
/// Default maximum frame byte limit (16 MiB, P3-5).
pub let default_frame_byte_limit : Int32 = 16_777_216

///|
/// Maximum allowed frame byte limit (64 MiB).
pub let max_frame_byte_limit : Int32 = 67_108_864

///|
/// Positive restart count bound for a sliding restart window.
#derive(Eq, Hash, Compare, Debug)
pub struct RestartCount {
  priv value : Int32
}

///|
/// Constructs a validated `RestartCount` (`>= 1`).
pub fn RestartCount::RestartCount(
  value : Int32,
) -> RestartCount raise WorkerConfigError {
  if value < 1 {
    raise InvalidRestartCount(value)
  }
  { value, }
}

///|
/// Returns the numeric restart count.
pub fn RestartCount::to_int(self : RestartCount) -> Int32 {
  self.value
}

///|
/// Validated frame byte size limit for worker pipe IPC (`1 KiB..=64 MiB`,
/// default `16 MiB`).
#derive(Eq, Hash, Compare, Debug)
pub struct FrameByteLimit {
  priv value : Int32
}

///|
/// Constructs a validated `FrameByteLimit` in `1_024..=67_108_864`.
pub fn FrameByteLimit::FrameByteLimit(
  value : Int32,
) -> FrameByteLimit raise WorkerConfigError {
  if value < min_frame_byte_limit || value > max_frame_byte_limit {
    raise InvalidFrameByteLimit(value)
  }
  { value, }
}

///|
/// Default frame byte limit (16 MiB).
pub fn FrameByteLimit::default() -> FrameByteLimit {
  { value: default_frame_byte_limit, }
}

///|
/// Returns the byte limit as an integer.
pub fn FrameByteLimit::to_int(self : FrameByteLimit) -> Int32 {
  self.value
}

///|
/// Non-negative per-workspace mutation generation counter incremented by hub
/// workspace mutations (CACHE-2, P3-2).
#derive(Eq, Hash, Compare, Debug)
pub struct WorkerGeneration {
  priv value : Int64
}

///|
/// Constructs a validated `WorkerGeneration` (`>= 0`).
pub fn WorkerGeneration::WorkerGeneration(
  value : Int64,
) -> WorkerGeneration raise WorkerConfigError {
  if value < 0L {
    raise InvalidWorkerGeneration(value)
  }
  { value, }
}

///|
/// Initial generation (`0`).
pub fn WorkerGeneration::zero() -> WorkerGeneration {
  { value: 0L, }
}

///|
/// Returns the next generation in sequence.
pub fn WorkerGeneration::next(self : WorkerGeneration) -> WorkerGeneration {
  { value: self.value + 1L, }
}

///|
/// Returns the numeric generation.
pub fn WorkerGeneration::to_int64(self : WorkerGeneration) -> Int64 {
  self.value
}

///|
/// Positive worker pipe protocol version (`>= 1`).
#derive(Eq, Hash, Compare, Debug)
pub struct ProtocolVersion {
  priv value : Int32
}

///|
/// Constructs a validated `ProtocolVersion` (`>= 1`).
pub fn ProtocolVersion::ProtocolVersion(
  value : Int32,
) -> ProtocolVersion raise WorkerConfigError {
  if value < 1 {
    raise InvalidProtocolVersion(value)
  }
  { value, }
}

///|
/// Current worker pipe protocol version (`1`).
pub fn ProtocolVersion::current() -> ProtocolVersion {
  { value: 1, }
}

///|
/// Returns the numeric protocol version.
pub fn ProtocolVersion::to_int(self : ProtocolVersion) -> Int32 {
  self.value
}

///|
/// OTP-style restart policy for a supervised child worker (SUP-1).
#derive(Eq, Debug)
pub(all) enum RestartPolicy {
  /// Always restart on failure within the restart budget.
  Permanent
  /// Restart on abnormal exit or timeout within the restart budget; do not
  /// restart after clean idle retirement.
  Transient
  /// Never restart after failure; fail waiting calls immediately.
  Temporary
}

///|
/// Sliding-window restart budget with typed domain values and immutable
/// backoff schedule (SUP-1).
#derive(Eq, Debug)
pub struct RestartBudget {
  priv max_restarts : RestartCount
  priv window : @lander_core.TimeLimit
  priv backoff : ReadOnlyArray[@lander_core.TimeLimit]
}

///|
/// Constructs a validated `RestartBudget`. Rejects an empty backoff schedule.
pub fn RestartBudget::RestartBudget(
  max_restarts~ : RestartCount,
  window~ : @lander_core.TimeLimit,
  backoff~ : ReadOnlyArray[@lander_core.TimeLimit],
) -> RestartBudget raise WorkerConfigError {
  if backoff.is_empty() {
    raise EmptyBackoffSchedule
  }
  { max_restarts, window, backoff, }
}

///|
/// Default restart budget: 5 restarts in 60 seconds with 100 ms, 500 ms, and
/// 2000 ms backoff steps.
pub fn RestartBudget::default() -> RestartBudget {
  let window = @lander_core.TimeLimit::seconds(60) catch { _ => panic() }
  let b1 = @lander_core.TimeLimit::millis(100) catch { _ => panic() }
  let b2 = @lander_core.TimeLimit::millis(500) catch { _ => panic() }
  let b3 = @lander_core.TimeLimit::millis(2000) catch { _ => panic() }
  {
    max_restarts: { value: 5, },
    window,
    backoff: ReadOnlyArray::from_array([b1, b2, b3]),
  }
}

///|
/// Maximum restarts permitted inside one sliding window.
pub fn RestartBudget::max_restarts(self : RestartBudget) -> RestartCount {
  self.max_restarts
}

///|
/// Length of the sliding restart window.
pub fn RestartBudget::window(self : RestartBudget) -> @lander_core.TimeLimit {
  self.window
}

///|
/// Immutable backoff steps applied after consecutive failures.
pub fn RestartBudget::backoff(
  self : RestartBudget,
) -> ReadOnlyArray[@lander_core.TimeLimit] {
  self.backoff
}

///|
/// Backoff duration for failure number `failure_count` (1-indexed, clamped to
/// the last configured backoff step).
pub fn RestartBudget::backoff_for(
  self : RestartBudget,
  failure_count : Int32,
) -> @lander_core.TimeLimit {
  let idx = if failure_count <= 1 {
    0
  } else if failure_count - 1 >= self.backoff.length() {
    self.backoff.length() - 1
  } else {
    failure_count - 1
  }
  self.backoff[idx]
}

///|
/// Pure specification for one supervised child analysis worker slot (SUP-1).
#derive(Eq, Debug)
pub struct WorkerSpec {
  priv restart_policy : RestartPolicy
  priv restart_budget : RestartBudget
  priv call_timeout : @lander_core.TimeLimit
  priv idle_timeout : @lander_core.TimeLimit
  priv stop_grace : @lander_core.TimeLimit
  priv frame_byte_limit : FrameByteLimit
  priv env_allowlist : ReadOnlyArray[String]
}

///|
/// Constructs a `WorkerSpec` with explicit typed limits and policies.
pub fn WorkerSpec::WorkerSpec(
  restart_policy~ : RestartPolicy = Transient,
  restart_budget~ : RestartBudget = RestartBudget::default(),
  call_timeout? : @lander_core.TimeLimit,
  idle_timeout? : @lander_core.TimeLimit,
  stop_grace? : @lander_core.TimeLimit,
  frame_byte_limit~ : FrameByteLimit = FrameByteLimit::default(),
  env_allowlist~ : ReadOnlyArray[String] = [],
) -> WorkerSpec {
  let default_call = @lander_core.TimeLimit::seconds(60) catch { _ => panic() }
  let default_idle = @lander_core.TimeLimit::seconds(300) catch { _ => panic() }
  let default_stop = @lander_core.TimeLimit::seconds(2) catch { _ => panic() }
  {
    restart_policy,
    restart_budget,
    call_timeout: call_timeout.unwrap_or(default_call),
    idle_timeout: idle_timeout.unwrap_or(default_idle),
    stop_grace: stop_grace.unwrap_or(default_stop),
    frame_byte_limit,
    env_allowlist,
  }
}

///|
/// Default worker specification (Transient, 60 s call timeout, 300 s idle
/// timeout, 2 s stop grace, 16 MiB frame limit).
pub fn WorkerSpec::default() -> WorkerSpec {
  WorkerSpec()
}

///|
pub fn WorkerSpec::restart_policy(self : WorkerSpec) -> RestartPolicy {
  self.restart_policy
}

///|
pub fn WorkerSpec::restart_budget(self : WorkerSpec) -> RestartBudget {
  self.restart_budget
}

///|
pub fn WorkerSpec::call_timeout(self : WorkerSpec) -> @lander_core.TimeLimit {
  self.call_timeout
}

///|
pub fn WorkerSpec::idle_timeout(self : WorkerSpec) -> @lander_core.TimeLimit {
  self.idle_timeout
}

///|
pub fn WorkerSpec::stop_grace(self : WorkerSpec) -> @lander_core.TimeLimit {
  self.stop_grace
}

///|
pub fn WorkerSpec::frame_byte_limit(self : WorkerSpec) -> FrameByteLimit {
  self.frame_byte_limit
}

///|
pub fn WorkerSpec::env_allowlist(self : WorkerSpec) -> ReadOnlyArray[String] {
  self.env_allowlist
}

///|
/// State of one supervised child worker slot (SUP-1, P2-3).
#derive(Eq, Debug)
pub(all) enum SupervisorState {
  /// No child process is running.
  Idle
  /// A child process is spawning and completing its `Hello` handshake.
  Starting
  /// A child process is ready for work and has been idle since `idle_since`.
  Ready(idle_since~ : @app.UnixMillis)
  /// A child process is executing `active_call`.
  Busy(active_call~ : CallId, started_at~ : @app.UnixMillis)
  /// Waiting until `until` before spawning a replacement child process.
  Backoff(until~ : @app.UnixMillis)
  /// Restart budget is exhausted inside the current sliding window.
  Escalated
  /// Closing or killing the child process (either for server stop or idle
  /// retirement).
  Stopping(server_stop~ : Bool, active_call~ : CallId?)
  /// Terminal state after server stop completes.
  Stopped
}

///|
/// Input event delivered to `WorkerSupervisor::step`.
#derive(Eq, Debug)
pub(all) enum SupervisorEvent {
  /// A new analysis call arrived for this worker slot.
  CallArrived(
    call_id~ : CallId,
    priority~ : CallPriority,
    now~ : @app.UnixMillis,
  )
  /// Caller cancelled a queued call before dispatch.
  CancelQueued(call_id~ : CallId)
  /// The newly spawned child completed its versioned `Hello` handshake.
  HandshakeOk(now~ : @app.UnixMillis)
  /// Spawning the child or running its `Hello` handshake failed.
  SpawnOrHandshakeFailed(reason~ : String, now~ : @app.UnixMillis)
  /// The active call returned a reply (`Ok`, `Refusal`, or `Error`).
  CallFinished(call_id~ : CallId, now~ : @app.UnixMillis)
  /// An idle `Ready` worker exited unexpectedly before any call was sent.
  WorkerExitedUnexpectedly(reason~ : String, now~ : @app.UnixMillis)
  /// A `Busy` worker crashed or exceeded its per-call timeout.
  WorkerCrashedOrTimedOut(
    reason~ : String,
    timed_out~ : Bool,
    now~ : @app.UnixMillis,
  )
  /// The backoff timer elapsed and the slot may retry spawning.
  BackoffElapsed(now~ : @app.UnixMillis)
  /// The idle timer fired while waiting for work.
  IdleExpired(now~ : @app.UnixMillis)
  /// The server requested graceful shutdown of this worker slot.
  StopRequested(now~ : @app.UnixMillis)
  /// The child process exited or was killed during `Stopping`.
  ChildExitedOrKilled(now~ : @app.UnixMillis)
}

///|
/// Effect returned by `WorkerSupervisor::step` for the async shell to execute.
#derive(Eq, Debug)
pub(all) enum SupervisorAction {
  /// Spawn a child worker process and perform the `Hello` handshake.
  SpawnWorker
  /// Dispatch the named call to the running worker.
  DispatchCall(call_id~ : CallId)
  /// Fail the named call with a human-readable reason.
  FailCall(call_id~ : CallId, reason~ : String)
  /// Fail the named call because the restart budget is exhausted.
  FailRestartBudgetExhausted(call_id~ : CallId)
  /// Fail the named call because the server is stopping or stopped.
  FailStopping(call_id~ : CallId)
  /// Close the worker's stdin pipe to trigger clean EOF exit.
  CloseWorkerInput
  /// Terminate the worker process immediately (after timeout or grace expiry).
  KillWorker
  /// Record an unexpected idle worker exit in server logs.
  RecordUnexpectedExit(reason~ : String)
  /// Schedule a wakeup at `until` to emit `BackoffElapsed`.
  ScheduleBackoffRetry(until~ : @app.UnixMillis)
}

///|
/// Pure deterministic state machine for one supervised child worker slot.
#derive(Eq, Debug)
pub struct WorkerSupervisor {
  priv spec : WorkerSpec
  priv state : SupervisorState
  priv queue : PriorityCallQueue
  priv restart_timestamps : ReadOnlyArray[@app.UnixMillis]
}

///|
/// Creates a new `WorkerSupervisor` in the `Idle` state with an empty queue.
pub fn WorkerSupervisor::WorkerSupervisor(
  spec~ : WorkerSpec = WorkerSpec::default(),
) -> WorkerSupervisor {
  {
    spec,
    state: Idle,
    queue: PriorityCallQueue::empty(),
    restart_timestamps: [],
  }
}

///|
pub fn WorkerSupervisor::spec(self : WorkerSupervisor) -> WorkerSpec {
  self.spec
}

///|
pub fn WorkerSupervisor::state(self : WorkerSupervisor) -> SupervisorState {
  self.state
}

///|
pub fn WorkerSupervisor::queue(self : WorkerSupervisor) -> PriorityCallQueue {
  self.queue
}

///|
pub fn WorkerSupervisor::restart_timestamps(
  self : WorkerSupervisor,
) -> ReadOnlyArray[@app.UnixMillis] {
  self.restart_timestamps
}

///|
/// Prunes restart timestamps strictly outside the sliding window ending at `now`.
fn prune_restarts(
  timestamps : ReadOnlyArray[@app.UnixMillis],
  window : @lander_core.TimeLimit,
  now : @app.UnixMillis,
) -> Array[@app.UnixMillis] {
  let window_ms = window.to_millis().to_int64()
  let now_ms = now.to_int64()
  let kept : Array[@app.UnixMillis] = []
  for ts in timestamps {
    let age = now_ms - ts.to_int64()
    if age >= 0L && age < window_ms {
      kept.push(ts)
    }
  }
  kept
}

///|
/// Adds milliseconds to a `UnixMillis` timestamp, saturating at zero if
/// negative.
fn add_millis(ts : @app.UnixMillis, delta_ms : Int64) -> @app.UnixMillis {
  let next = ts.to_int64() + delta_ms
  let clamped = if next < 0L { 0L } else { next }
  @app.UnixMillis::UnixMillis(clamped) catch {
    _ => ts
  }
}

///|
/// Transitions after a worker failure (`SpawnOrHandshakeFailed` or
/// `WorkerCrashedOrTimedOut`) according to `RestartPolicy` and `RestartBudget`.
fn WorkerSupervisor::record_failure(
  self : WorkerSupervisor,
  reason : String,
  now : @app.UnixMillis,
  actions : Array[SupervisorAction],
  fail_queued_on_backoff~ : Bool,
) -> (WorkerSupervisor, ReadOnlyArray[SupervisorAction]) {
  let budget = self.spec.restart_budget
  let pruned = prune_restarts(self.restart_timestamps, budget.window, now)
  pruned.push(now)
  let next_restarts = ReadOnlyArray::from_array(pruned)
  match self.spec.restart_policy {
    Temporary => {
      let (drained, empty_q) = self.queue.drain_all()
      for item in drained {
        actions.push(FailCall(call_id=item.call_id, reason~))
      }
      (
        {
          ..self,
          state: Idle,
          queue: empty_q,
          restart_timestamps: next_restarts,
        },
        ReadOnlyArray::from_array(actions),
      )
    }
    Permanent | Transient =>
      if next_restarts.length() >= budget.max_restarts.to_int() {
        let (drained, empty_q) = self.queue.drain_all()
        for item in drained {
          actions.push(FailRestartBudgetExhausted(call_id=item.call_id))
        }
        (
          {
            ..self,
            state: Escalated,
            queue: empty_q,
            restart_timestamps: next_restarts,
          },
          ReadOnlyArray::from_array(actions),
        )
      } else {
        let delay = budget.backoff_for(next_restarts.length())
        let until = add_millis(now, delay.to_millis().to_int64())
        let next_queue = if fail_queued_on_backoff {
          let (drained, empty_q) = self.queue.drain_all()
          for item in drained {
            actions.push(FailCall(call_id=item.call_id, reason~))
          }
          empty_q
        } else {
          if !self.queue.is_empty() {
            actions.push(ScheduleBackoffRetry(until~))
          }
          self.queue
        }
        (
          {
            ..self,
            state: Backoff(until~),
            queue: next_queue,
            restart_timestamps: next_restarts,
          },
          ReadOnlyArray::from_array(actions),
        )
      }
  }
}

///|
/// Total transition function over every `(SupervisorState, SupervisorEvent)`
/// pair (SUP-1, P2-3). Never panics and always returns a valid next supervisor
/// plus the ordered list of actions for the async shell to execute.
pub fn WorkerSupervisor::step(
  self : WorkerSupervisor,
  event : SupervisorEvent,
) -> (WorkerSupervisor, ReadOnlyArray[SupervisorAction]) {
  // Queue-only cancellation applies uniformly across every state.
  if event is CancelQueued(call_id~) {
    let (_, next_queue) = self.queue.remove(call_id)
    return ({ ..self, queue: next_queue, }, [])
  }
  match (self.state, event) {
    // --- Idle ---
    (Idle, CallArrived(call_id~, priority~, ..)) => {
      let next_queue = self.queue.enqueue(call_id, priority)
      ({ ..self, state: Starting, queue: next_queue, }, [SpawnWorker])
    }
    (Idle, StopRequested(..)) => ({ ..self, state: Stopped, }, [])
    // --- Starting ---
    (Starting, CallArrived(call_id~, priority~, ..)) =>
      ({ ..self, queue: self.queue.enqueue(call_id, priority), }, [])
    (Starting, HandshakeOk(now~)) =>
      match self.queue.dequeue() {
        (Some(next), rest) =>
          (
            {
              ..self,
              state: Busy(active_call=next.call_id, started_at=now),
              queue: rest,
            },
            [DispatchCall(call_id=next.call_id)],
          )
        (None, rest) =>
          ({ ..self, state: Ready(idle_since=now), queue: rest, }, [])
      }
    (Starting, SpawnOrHandshakeFailed(reason~, now~)) =>
      self.record_failure(reason, now, [], fail_queued_on_backoff=true)
    (Starting, StopRequested(..)) => {
      let actions : Array[SupervisorAction] = [CloseWorkerInput]
      let (drained, empty_q) = self.queue.drain_all()
      for item in drained {
        actions.push(FailStopping(call_id=item.call_id))
      }
      (
        {
          ..self,
          state: Stopping(server_stop=true, active_call=None),
          queue: empty_q,
        },
        ReadOnlyArray::from_array(actions),
      )
    }
    // --- Ready ---
    (Ready(..), CallArrived(call_id~, now~, ..)) =>
      (
        { ..self, state: Busy(active_call=call_id, started_at=now), },
        [DispatchCall(call_id~)],
      )
    (Ready(..), WorkerExitedUnexpectedly(reason~, ..)) =>
      ({ ..self, state: Idle, }, [RecordUnexpectedExit(reason~)])
    (Ready(idle_since~), IdleExpired(now~)) => {
      let idle_ms = now.to_int64() - idle_since.to_int64()
      if idle_ms >= self.spec.idle_timeout.to_millis().to_int64() {
        (
          { ..self, state: Stopping(server_stop=false, active_call=None), },
          [CloseWorkerInput],
        )
      } else {
        (self, [])
      }
    }
    (Ready(..), StopRequested(..)) =>
      (
        { ..self, state: Stopping(server_stop=true, active_call=None), },
        [CloseWorkerInput],
      )
    // --- Busy ---
    (Busy(..), CallArrived(call_id~, priority~, ..)) =>
      ({ ..self, queue: self.queue.enqueue(call_id, priority), }, [])
    (Busy(active_call~, ..), CallFinished(call_id~, now~)) =>
      if call_id != active_call {
        (self, [])
      } else {
        match self.queue.dequeue() {
          (Some(next), rest) =>
            (
              {
                ..self,
                state: Busy(active_call=next.call_id, started_at=now),
                queue: rest,
              },
              [DispatchCall(call_id=next.call_id)],
            )
          (None, rest) =>
            ({ ..self, state: Ready(idle_since=now), queue: rest, }, [])
        }
      }
    (Busy(active_call~, ..), WorkerCrashedOrTimedOut(reason~, timed_out~, now~)) => {
      let actions : Array[SupervisorAction] = []
      if timed_out {
        actions.push(KillWorker)
      }
      actions.push(FailCall(call_id=active_call, reason~))
      self.record_failure(reason, now, actions, fail_queued_on_backoff=false)
    }
    (Busy(active_call~, ..), StopRequested(..)) => {
      let actions : Array[SupervisorAction] = []
      let (drained, empty_q) = self.queue.drain_all()
      for item in drained {
        actions.push(FailStopping(call_id=item.call_id))
      }
      actions.push(CloseWorkerInput)
      (
        {
          ..self,
          state: Stopping(server_stop=true, active_call=Some(active_call)),
          queue: empty_q,
        },
        ReadOnlyArray::from_array(actions),
      )
    }
    // --- Backoff ---
    (Backoff(until~), CallArrived(call_id~, priority~, now~)) => {
      let next_queue = self.queue.enqueue(call_id, priority)
      if now.to_int64() >= until.to_int64() {
        ({ ..self, state: Starting, queue: next_queue, }, [SpawnWorker])
      } else {
        (
          { ..self, state: Backoff(until~), queue: next_queue, },
          [ScheduleBackoffRetry(until~)],
        )
      }
    }
    (Backoff(until~), BackoffElapsed(now~)) =>
      if now.to_int64() < until.to_int64() {
        (self, [])
      } else if self.queue.is_empty() {
        ({ ..self, state: Idle, }, [])
      } else {
        ({ ..self, state: Starting, }, [SpawnWorker])
      }
    (Backoff(..), StopRequested(..)) => {
      let actions : Array[SupervisorAction] = []
      let (drained, empty_q) = self.queue.drain_all()
      for item in drained {
        actions.push(FailStopping(call_id=item.call_id))
      }
      (
        { ..self, state: Stopped, queue: empty_q, },
        ReadOnlyArray::from_array(actions),
      )
    }
    // --- Escalated ---
    (Escalated, CallArrived(call_id~, priority~, now~)) => {
      let budget = self.spec.restart_budget
      let pruned = prune_restarts(self.restart_timestamps, budget.window, now)
      let next_restarts = ReadOnlyArray::from_array(pruned)
      if next_restarts.length() < budget.max_restarts.to_int() {
        let next_queue = self.queue.enqueue(call_id, priority)
        (
          {
            ..self,
            state: Starting,
            queue: next_queue,
            restart_timestamps: next_restarts,
          },
          [SpawnWorker],
        )
      } else {
        (
          { ..self, restart_timestamps: next_restarts, },
          [FailRestartBudgetExhausted(call_id~)],
        )
      }
    }
    (Escalated, StopRequested(..)) => {
      let actions : Array[SupervisorAction] = []
      let (drained, empty_q) = self.queue.drain_all()
      for item in drained {
        actions.push(FailStopping(call_id=item.call_id))
      }
      (
        { ..self, state: Stopped, queue: empty_q, },
        ReadOnlyArray::from_array(actions),
      )
    }
    // --- Stopping ---
    (Stopping(server_stop~, active_call~), CallArrived(call_id~, priority~, ..)) =>
      if server_stop {
        (self, [FailStopping(call_id~)])
      } else {
        (
          {
            ..self,
            state: Stopping(server_stop=false, active_call~),
            queue: self.queue.enqueue(call_id, priority),
          },
          [],
        )
      }
    (Stopping(server_stop=false, active_call~), StopRequested(..)) => {
      let actions : Array[SupervisorAction] = []
      let (drained, empty_q) = self.queue.drain_all()
      for item in drained {
        actions.push(FailStopping(call_id=item.call_id))
      }
      (
        {
          ..self,
          state: Stopping(server_stop=true, active_call~),
          queue: empty_q,
        },
        ReadOnlyArray::from_array(actions),
      )
    }
    (Stopping(server_stop~, active_call~), ChildExitedOrKilled(..)) => {
      let actions : Array[SupervisorAction] = []
      if active_call is Some(id) {
        actions.push(
          FailCall(call_id=id, reason="Worker stopped before call completed"),
        )
      }
      if server_stop {
        let (drained, empty_q) = self.queue.drain_all()
        for item in drained {
          actions.push(FailStopping(call_id=item.call_id))
        }
        (
          { ..self, state: Stopped, queue: empty_q, },
          ReadOnlyArray::from_array(actions),
        )
      } else if !self.queue.is_empty() {
        actions.push(SpawnWorker)
        ({ ..self, state: Starting, }, ReadOnlyArray::from_array(actions))
      } else {
        ({ ..self, state: Idle, }, ReadOnlyArray::from_array(actions))
      }
    }
    // --- Stopped ---
    (Stopped, CallArrived(call_id~, ..)) => (self, [FailStopping(call_id~)])
    // All remaining (state, event) combinations are total no-ops.
    _ => (self, [])
  }
}

///|
pub extend RestartCount with Eq::{not_equal, equal}

///|
pub extend RestartCount with Compare::{compare}

///|
pub extend RestartCount with Hash::{hash, hash_combine}

///|
pub extend RestartCount with @debug.Debug::{to_repr}

///|
pub extend FrameByteLimit with Eq::{not_equal, equal}

///|
pub extend FrameByteLimit with Compare::{compare}

///|
pub extend FrameByteLimit with Hash::{hash, hash_combine}

///|
pub extend FrameByteLimit with @debug.Debug::{to_repr}

///|
pub extend WorkerGeneration with Eq::{not_equal, equal}

///|
pub extend WorkerGeneration with Compare::{compare}

///|
pub extend WorkerGeneration with Hash::{hash, hash_combine}

///|
pub extend WorkerGeneration with @debug.Debug::{to_repr}

///|
pub extend ProtocolVersion with Eq::{not_equal, equal}

///|
pub extend ProtocolVersion with Compare::{compare}

///|
pub extend ProtocolVersion with Hash::{hash, hash_combine}

///|
pub extend ProtocolVersion with @debug.Debug::{to_repr}

///|
pub extend RestartPolicy with Eq::{not_equal, equal}

///|
pub extend RestartPolicy with @debug.Debug::{to_repr}

///|
pub extend RestartBudget with Eq::{not_equal, equal}

///|
pub extend RestartBudget with @debug.Debug::{to_repr}

///|
pub extend WorkerSpec with Eq::{not_equal, equal}

///|
pub extend WorkerSpec with @debug.Debug::{to_repr}

///|
pub extend SupervisorState with Eq::{not_equal, equal}

///|
pub extend SupervisorState with @debug.Debug::{to_repr}

///|
pub extend SupervisorEvent with Eq::{not_equal, equal}

///|
pub extend SupervisorEvent with @debug.Debug::{to_repr}

///|
pub extend SupervisorAction with Eq::{not_equal, equal}

///|
pub extend SupervisorAction with @debug.Debug::{to_repr}

///|
pub extend WorkerSupervisor with Eq::{not_equal, equal}

///|
pub extend WorkerSupervisor with @debug.Debug::{to_repr}
