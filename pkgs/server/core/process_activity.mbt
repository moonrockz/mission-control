///|
/// The local scheduler owns its queue. A managed pool also has reservations
/// and handoffs, so take its current gauges separately from cumulative events.
pub(all) enum PoolObservation {
  Local(PoolSize)
  Managed(
    mode~ : @app.PoolMode,
    minimum~ : PoolSize,
    maximum~ : PoolSize,
    members~ : UInt32,
    revision~ : Int64,
    ready~ : UInt32,
    pending~ : UInt32,
    admission~ : @app.AdmissionActivity,
  )
}

///|
/// Count observed analysis processes separately from logical members and
/// published readiness credits. Hosted turns never count as pool capacity.
pub fn PoolObservation::summary(
  self : PoolObservation,
  rows : ReadOnlyArray[@app.ProcessRow],
) -> @app.PoolActivity {
  let mut live = 0U
  let mut ready = 0U
  let mut busy = 0U
  let mut retiring = 0U
  let mut queued = 0U
  for row in rows {
    guard row.role is AnalysisWorker else { continue }
    if row.child is Some(_) {
      live += 1U
    }
    queued += row.queued
    match row.state {
      Ready => ready += 1U
      Busy => busy += 1U
      IdleRetiring | ShuttingDown => retiring += 1U
      _ => ()
    }
  }
  match self {
    Local(size) => {
      let n = size.to_int().reinterpret_as_uint()
      {
        mode: Fixed,
        minimum: n,
        maximum: n,
        members: n,
        revision: None,
        live,
        ready,
        busy,
        retiring,
        queued,
        admission: None,
      }
    }
    Managed(
      mode~,
      minimum~,
      maximum~,
      members~,
      revision~,
      ready~,
      pending~,
      admission~,
    ) =>
      {
        mode,
        minimum: minimum.to_int().reinterpret_as_uint(),
        maximum: maximum.to_int().reinterpret_as_uint(),
        members,
        revision: Some(revision),
        live,
        ready,
        busy,
        retiring,
        queued: pending,
        admission: Some(admission),
      }
  }
}

///|
/// Only pass the typed identity of the call. Payloads and roots stay in the shell.
pub fn WorkerSupervisor::activity(
  self : WorkerSupervisor,
  slot~ : UInt32,
  target~ : @app.ProcessTarget,
  child~ : @app.ChildProcess?,
  restarts~ : UInt32,
  now~ : @app.UnixMillis,
  last_activity~ : @app.UnixMillis?,
  lookup~ : (CallId) -> (WorkerOp, @app.WorkspaceId, CallPriority)?,
) -> @app.ProcessRow {
  let elapsed = (then : @app.UnixMillis) => {
    @app.DiagnosticDuration::of_elapsed(now.to_int64() - then.to_int64())
  }
  let mut work : @app.ActiveWork? = None
  let mut countdown : @app.DiagnosticDuration? = None
  let state : @app.ProcessState = match self.state() {
    Idle => Idle
    Starting => Starting
    Ready(idle_since~) => {
      countdown = Some(
        @app.DiagnosticDuration::of_elapsed(
          self.spec().idle_timeout().to_millis().to_int64() -
          elapsed(idle_since).to_int().to_int64(),
        ),
      )
      Ready
    }
    Busy(active_call~, started_at~) => {
      if lookup(active_call) is Some((op, workspace, tier)) {
        work = Some({
          operation: @app.DiagnosticName::sanitized(op.wire_name()),
          workspace: workspace.activity_reference(),
          priority: match tier {
            Interactive => Interactive
            Batch => Batch
          },
          elapsed: elapsed(started_at),
        })
      }
      Busy
    }
    Backoff(until~) => {
      countdown = Some(
        @app.DiagnosticDuration::of_elapsed(until.to_int64() - now.to_int64()),
      )
      Backoff
    }
    Escalated => {
      // The next call can start once the oldest failure leaves the budget.
      // A backwards clock step can put timestamps out of order.
      let failures = self.restart_timestamps()
      if !failures.is_empty() {
        let mut first = failures[0].to_int64()
        for failure in failures {
          first = first.min(failure.to_int64())
        }
        let window = self
          .spec()
          .restart_budget()
          .window()
          .to_millis()
          .to_int64()
        let age = now.to_int64() - first
        countdown = Some(
          @app.DiagnosticDuration::of_elapsed(window - age.max(-2147483647L)),
        )
      }
      Escalated
    }
    IdleRetiring => IdleRetiring
    ShuttingDown(..) => ShuttingDown
    Stopped => Stopped
  }
  {
    role: AnalysisWorker,
    target,
    slot: Some(slot),
    state,
    child,
    restarts,
    queued: self.queue().length().reinterpret_as_uint(),
    work,
    since_activity: last_activity.map(elapsed),
    countdown,
  }
}
