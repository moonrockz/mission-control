///|
/// The gate reports current demand and credits. Count actual children separately
/// because a joining or retiring process need not belong to the membership.
pub fn AnalysisPoolPolicy::activity(
  self : AnalysisPoolPolicy,
  metrics : @workers.PoolMetrics,
  rows : ReadOnlyArray[@app.ProcessRow],
  superseded~ : UInt32,
  refused~ : UInt64,
  expired~ : UInt64,
) -> @app.PoolActivity {
  let mut live = superseded
  let mut busy = 0U
  let mut retiring = superseded
  for row in rows {
    guard row.role is AnalysisWorker else { continue }
    if row.child is Some(_) {
      live += 1U
    }
    match row.state {
      Busy => busy += 1U
      IdleRetiring | ShuttingDown => retiring += 1U
      _ => ()
    }
  }
  {
    mode: match self.sizing {
      Fixed(_) => Fixed
      Elastic(_) => Elastic
    },
    minimum: self.sizing.minimum().to_int().reinterpret_as_uint(),
    maximum: self.sizing.maximum().to_int().reinterpret_as_uint(),
    members: metrics.slots.reinterpret_as_uint(),
    revision: Some(metrics.revision),
    live,
    ready: metrics.ready.reinterpret_as_uint(),
    busy,
    retiring,
    queued: metrics.pending.reinterpret_as_uint(),
    admission: Some({
      blocked: metrics.waiting.reinterpret_as_uint(),
      refused,
      expired,
    }),
  }
}

///|
/// Observations at the driver boundary. Only active work retains a typed
/// workspace identity. No request, launch arguments or failure text is kept.
pub(all) enum SlotObservation {
  Idle
  Starting
  Ready
  Busy(WorkerOp, @app.WorkspaceId, CallPriority)
  Recovery
  Retiring
  ShuttingDown
  Stopped
}

///|
/// Moon-Lander 0.22 exposes failures and the configured policy, but keeps
/// supervisor state private. This bounded estimate never drives scheduling.
pub struct ObservedFailures {
  priv times : ReadOnlyArray[@app.UnixMillis]
}

///|
pub fn ObservedFailures::ObservedFailures() -> ObservedFailures {
  { times: [], }
}

///|
pub fn ObservedFailures::record(
  self : ObservedFailures,
  spec : WorkerSpec,
  now : @app.UnixMillis,
) -> ObservedFailures {
  if spec.restart_policy() is Temporary {
    return ObservedFailures()
  }
  let budget = spec.restart_budget()
  let window = budget.window().to_millis().to_int64()
  let times = [now]
  for time in self.times {
    if times.length() >= budget.max_restarts().to_int() {
      break
    }
    if now.to_int64() - time.to_int64() < window {
      times.push(time)
    }
  }
  { times: ReadOnlyArray::from_array(times), }
}

///|
fn ObservedFailures::estimate(
  self : ObservedFailures,
  spec : WorkerSpec,
  now : @app.UnixMillis,
) -> (@app.ProcessState, @app.DiagnosticDuration?) {
  guard !self.times.is_empty() else { return (Idle, None) }
  let budget = spec.restart_budget()
  let (state, base, delay) : (@app.ProcessState, @app.UnixMillis, Int32) = if self.times.length() >=
    budget.max_restarts().to_int() {
    let mut oldest = self.times[0]
    for time in self.times {
      if time.to_int64() < oldest.to_int64() {
        oldest = time
      }
    }
    (Escalated, oldest, budget.window().to_millis())
  } else {
    let count = RestartCount(self.times.length()) catch {
      _ => return (Unknown, None)
    }
    (Backoff, self.times[0], budget.backoff_for(count).to_millis())
  }
  let age = now.to_int64() - base.to_int64()
  (
    state,
    Some(
      @app.DiagnosticDuration::of_elapsed(
        delay.to_int64() - age.max(-2147483647L),
      ),
    ),
  )
}

///|
pub fn SlotObservation::row(
  self : SlotObservation,
  slot~ : Slot,
  target~ : @app.ProcessTarget,
  child~ : @app.ChildProcess?,
  restarts~ : UInt32,
  spec~ : WorkerSpec,
  failures~ : ObservedFailures,
  now~ : @app.UnixMillis,
  changed~ : @app.UnixMillis?,
) -> @app.ProcessRow {
  let since = changed.map(time => {
    @app.DiagnosticDuration::of_elapsed(now.to_int64() - time.to_int64())
  })
  let mut work : @app.ActiveWork? = None
  let mut countdown : @app.DiagnosticDuration? = None
  let state : @app.ProcessState = match self {
    Idle => Idle
    Starting => Starting
    Ready => {
      countdown = since.map(age => {
        @app.DiagnosticDuration::of_elapsed(
          spec.idle_timeout().to_millis().to_int64() - age.to_int().to_int64(),
        )
      })
      Ready
    }
    Busy(op, workspace, tier) => {
      if since is Some(elapsed) {
        work = Some({
          operation: @app.DiagnosticName::sanitized(op.wire_name()),
          workspace: workspace.activity_reference(),
          priority: match tier {
            Interactive => Interactive
            Batch => Batch
          },
          elapsed,
        })
      }
      Busy
    }
    Recovery => {
      let (state, left) = failures.estimate(spec, now)
      countdown = left
      state
    }
    Retiring => IdleRetiring
    ShuttingDown => ShuttingDown
    Stopped => Stopped
  }
  {
    role: AnalysisWorker,
    target,
    slot: Some(slot.to_int().reinterpret_as_uint()),
    state,
    child,
    restarts,
    work,
    since_activity: since,
    countdown,
  }
}
