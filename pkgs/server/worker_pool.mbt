///|
/// Raised when a `WorkerPool::call` cannot be completed by any worker.
#derive(Eq, Debug)
pub(all) suberror WorkerPoolError {
  RestartBudgetExhausted
  Stopping
  TimedOut(String)
  WorkerFailed(String)
  Cancelled
  Overloaded
  AdmissionTimedOut
  QueuedTimedOut
  PreparationTimedOut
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
    Overloaded => "Analysis worker queue is full."
    AdmissionTimedOut =>
      "Timed out waiting for admission to the analysis worker queue."
    QueuedTimedOut => "Analysis request expired before dispatch."
    PreparationTimedOut =>
      "Analysis request expired during workspace resolution."
  }
}

///|
/// The process request is a snapshot. Re-read mutation state only when the
/// supervisor has a healthy, exclusive owner ready to write to the pipe.
priv struct AnalysisSubmission {
  request : @core.WorkerCallRequest
  read : AnalysisRead
  app : App?
  priority : @core.CallPriority
  submitted_at : Int64
}

///|
priv struct AnalysisCompletion {
  reply : @core.WorkerReply
  refresh : @core.WorkspaceRefresh?
}

///|
fn AnalysisSubmission::prepare(
  self : AnalysisSubmission,
  slot : @workers.Slot,
) -> (@core.WorkerCallRequest, @core.WorkspaceRefresh?) {
  guard self.app is Some(app) else { return (self.request, None) }
  let workspace = self.request.workspace_id
  let current = app.workspace_refresh(workspace).dispatch(slot)
  app.workspace_generations[workspace] = current
  let request = {
    ..self.request,
    generation: current.generation,
    force_rehash: current.pending || self.read is FreshSnapshot,
  }
  let acknowledge = match self.read {
    Normal => Some(current)
    FreshSnapshot => None
  }
  (request, acknowledge)
}

///|
/// Protocol adapter for one analysis process. A well-formed error reply
/// belongs to the caller and leaves the process available for the next RPC.
fn analysis_session(
  session : &WorkerSession,
  app_version : String,
  activity : ActivitySlot,
  reaped : () -> Unit,
  queue_wait : (@core.CallPriority, Int64) -> Unit,
) -> @workers.Session[AnalysisSubmission, AnalysisCompletion] {
  @workers.Session(
    initialize=() => {
      run_hello_handshake(session, app_version) catch {
        err => return Err(err.message())
      }
      if activity.phase is Starting {
        activity.mark(Ready)
      }
      Ok(())
    },
    invoke=(call_id, submission) => {
      activity.answered = false
      activity.mark(
        Busy(
          submission.request.op,
          submission.request.workspace_id,
          submission.priority,
        ),
      )
      queue_wait(submission.priority, @async.now() - submission.submitted_at)
      let (request, refresh) = submission.prepare(activity.id)
      session.send_request(Call(id=call_id, request~)) catch {
        err => return Err(err.message())
      }
      let response = session.recv_reply() catch {
        err => return Err(err.message())
      }
      match response {
        Reply(id~, reply~) if id == call_id => {
          activity.answered = true
          Ok({ reply, refresh, })
        }
        Reply(id~, ..) =>
          Err(
            "worker replied with mismatched call id \{id.to_int64()} (expected \{call_id.to_int64()})",
          )
        HelloAck(..) => Err("worker replied with unexpected HelloAck for call")
      }
    },
    close=() => {
      if activity.phase is Ready {
        activity.mark(Retiring)
      }
      session.close_input()
    },
    kill=() => session.kill(),
    wait_exit=() => {
      let code = session.wait_exit()
      reaped()
      code
    },
  )
}

///|
/// The workspace-affine pool of analysis processes.
pub struct WorkerPool {
  priv tracker : PoolTracker
  priv pool : @workers.ManagedPool[AnalysisSubmission, AnalysisCompletion]
  priv spec : @core.WorkerSpec
  priv policy : @core.AnalysisPoolPolicy
}

///|
/// Resolve the compatibility override once at each public entry point.
fn analysis_pool_policy(
  policy : @core.AnalysisPoolPolicy,
  fixed : @core.PoolSize?,
) -> @core.AnalysisPoolPolicy {
  match fixed {
    Some(size) => policy.with_fixed_size(size)
    None => policy
  }
}

///|
/// Starts a `WorkerPool` attached to `group` using `driver` to spawn child
/// workers lazily on demand.
pub fn[X] WorkerPool::WorkerPool(
  group : @async.TaskGroup[X],
  driver : &WorkerDriver,
  app_version~ : String,
  pool_size? : @core.PoolSize,
  policy~ : @core.AnalysisPoolPolicy = @core.AnalysisPoolPolicy::default(),
  measure? : (@workers.PoolMetrics) -> Unit,
  queue_wait? : (@core.CallPriority, Int64) -> Unit,
  spec~ : @core.WorkerSpec = @core.WorkerSpec::default(),
  now~ : () -> @app.UnixMillis = system_time,
  log~ : async (String) -> Unit noraise = write_log,
) -> WorkerPool {
  let policy = analysis_pool_policy(policy, pool_size)
  let tracker = PoolTracker(policy, spec, now, Unknown)
  start_analysis_pool(
    group, driver, policy, tracker, app_version, measure, queue_wait, log,
  )
}

///|
fn[X] start_analysis_pool(
  group : @async.TaskGroup[X],
  driver : &WorkerDriver,
  policy : @core.AnalysisPoolPolicy,
  tracker : PoolTracker,
  app_version : String,
  measure : ((@workers.PoolMetrics) -> Unit)?,
  queue_wait : ((@core.CallPriority, Int64) -> Unit)?,
  log : async (String) -> Unit noraise,
) -> WorkerPool {
  let spec = tracker.spec
  let now = tracker.now
  let record_wait = (priority : @core.CallPriority, elapsed : Int64) => {
    if queue_wait is Some(record) {
      record(priority, elapsed)
    }
    if measure_journeys {
      group.spawn_bg(no_wait=true, () => {
        log(
          "journey queue_ms=\{elapsed} priority=\{@debug.to_string(priority)}",
        )
      })
    }
  }
  let pool : @workers.ManagedPool[AnalysisSubmission, AnalysisCompletion] = @workers.ManagedPool::start(
    launch=task => group.spawn_bg(no_wait=true, task),
    sizing=policy.sizing,
    limits=policy.limits,
    dispatch=Keyed(
      submission => @core.workspace_hash(submission.request.workspace_id),
      (left, right) => left.request.workspace_id == right.request.workspace_id,
    ),
    measure=metrics => {
      tracker.observe(metrics.reason)
      if measure is Some(record) {
        record(metrics)
      }
      if measure_journeys {
        group.spawn_bg(no_wait=true, () => {
          log(
            "journey pool=\{@debug.to_string(metrics.reason)} slots=\{metrics.slots} live=\{metrics.live} ready=\{metrics.ready} pending=\{metrics.pending} waiting=\{metrics.waiting} revision=\{metrics.revision}",
          )
        })
      }
    },
    spec=spec.policy(),
    now=() => @workers.WorkerTime(now().to_int64()),
    observe=event => {
      match event {
        Dispatched(_, _) => ()
        UnexpectedExit(slot, reason) => {
          tracker.slots[slot.to_int()].failed(spec)
          log("worker_unexpected_exit slot=\{slot.to_int()} reason=\{reason}")
        }
      }
    },
    driver=slot => {
      let activity = tracker.slots[slot.to_int()]
      let generation = activity.begin()
      let session = driver.spawn(slot=slot.to_int()) catch {
        err => return Err(reason_of(err))
      }
      // ProcessWorkerDriver registers before its first suspending log.
      let reaped = activity.spawned(generation, session.pid())
      Ok(analysis_session(session, app_version, activity, reaped, record_wait))
    },
  )
  { pool, policy, spec, tracker, }
}

///|
/// Creates a `WorkerPool` backed by real OS child processes spawned via
/// `starter`.
pub fn[X] WorkerPool::from_starter(
  group : @async.TaskGroup[X],
  starter : Starter,
  app_version~ : String,
  pool_size? : @core.PoolSize,
  policy~ : @core.AnalysisPoolPolicy = @core.AnalysisPoolPolicy::default(),
  measure? : (@workers.PoolMetrics) -> Unit,
  queue_wait? : (@core.CallPriority, Int64) -> Unit,
  spec~ : @core.WorkerSpec = @core.WorkerSpec::default(),
  now~ : () -> @app.UnixMillis = system_time,
  log~ : async (String) -> Unit noraise = write_log,
) -> WorkerPool {
  let extra_env : Map[String, String] = Map([])
  if measure_journeys {
    extra_env["MISSION_CONTROL_BENCH_JOURNEYS"] = "1"
  }
  let policy = analysis_pool_policy(policy, pool_size)
  let tracker = PoolTracker(policy, spec, now, analysis_target())
  let driver = ProcessWorkerDriver(
      group,
      starter,
      tracker,
      spec~,
      log~,
      extra_env~,
    )
    as &WorkerDriver
  start_analysis_pool(
    group, driver, policy, tracker, app_version, measure, queue_wait, log,
  )
}

///|
/// Opt-in retry policy for idempotent read-only analysis RPCs: retries at most
/// once after a short backoff when a child worker crashes mid-call, while
/// failing fast on overload, deadline expiry, cancellation, or restart-budget
/// exhaustion.
pub fn idempotent_analysis_retry() -> @workers.RetryPolicy {
  let budget = try! @workers.RetryBudget(max_retries=1, backoff=[
    try! @lander_core.TimeLimit::millis(25),
  ])
  Idempotent(budget, err => err is WorkerFailed(_))
}

///|
/// Dispatches one analysis request to the worker slot mapped from
/// `request.workspace_id` at `priority`. Defaults to `NoRetry`; callers of
/// idempotent read-only operations may opt into `RetryPolicy::Idempotent`.
pub async fn WorkerPool::call(
  self : WorkerPool,
  priority : @core.CallPriority,
  request : @core.WorkerCallRequest,
  deadline? : @workers.Deadline,
  retry~ : @workers.RetryPolicy = NoRetry,
) -> @core.WorkerReply raise WorkerPoolError {
  let budget = @workers.Deadline::after(self.spec.call_timeout())
  let end = match deadline {
    Some(caller) if caller < budget => caller
    _ => budget
  }
  self.submit(priority, request, end, None, retry~)
}

///|
async fn WorkerPool::submit(
  self : WorkerPool,
  priority : @core.CallPriority,
  request : @core.WorkerCallRequest,
  deadline : @workers.Deadline,
  app : App?,
  read~ : AnalysisRead = Normal,
  retry~ : @workers.RetryPolicy = NoRetry,
) -> @core.WorkerReply raise WorkerPoolError {
  let admission : @workers.AdmissionPolicy = match priority {
    Interactive =>
      WaitUntil(@workers.Deadline::after(self.policy.interactive_wait))
    Batch => Reject
  }
  let submission : AnalysisSubmission = {
    request,
    read,
    app,
    priority,
    submitted_at: @async.now(),
  }
  let result = self.pool.call(
    priority,
    submission,
    admission~,
    deadline~,
    retry~,
  ) catch {
    RestartBudgetExhausted => raise RestartBudgetExhausted
    Stopping => raise Stopping
    TimedOut(reason) => raise TimedOut(reason)
    WorkerFailed(reason) => raise WorkerFailed(reason)
    Cancelled => raise Cancelled
    Overloaded => raise Overloaded
    Expired(Admission) => raise AdmissionTimedOut
    Expired(Queued) => raise QueuedTimedOut
    Expired(Execution) =>
      raise TimedOut("request deadline expired during execution")
  }
  if result.reply is Ok(_) && app is Some(app) && result.refresh is Some(sent) {
    let workspace = request.workspace_id
    app.workspace_generations[workspace] = app
      .workspace_refresh(workspace)
      .acknowledge(sent)
  }
  result.reply
}

///|
/// Seal admission and wait for all workers to exit.
pub async fn WorkerPool::shutdown(self : WorkerPool) -> Unit noraise {
  self.pool.shutdown()
}

///|
pub extend WorkerPoolError with Eq::{not_equal, equal}

///|
pub extend WorkerPoolError with @debug.Debug::{to_repr}
