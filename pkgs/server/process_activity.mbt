///|
/// A handle identity and time only. Never retain launch data here.
priv struct ObservedChild {
  pid : UInt32
  started : @app.UnixMillis
}

///|
fn observed_child(pid : Int32, started : @app.UnixMillis) -> ObservedChild? {
  if pid <= 0 {
    None
  } else {
    Some({ pid: pid.reinterpret_as_uint(), started, })
  }
}

///|
fn ObservedChild::sample(
  self : ObservedChild,
  now : @app.UnixMillis,
) -> @app.ChildProcess {
  {
    pid: self.pid,
    uptime: @app.DiagnosticDuration::of_elapsed(
      now.to_int64() - self.started.to_int64(),
    ),
    rss_bytes: None,
    cpu_tenths: None,
  }
}

///|
/// The bundled launchers start the same build as the server.
#cfg(target="native")
fn analysis_target() -> @app.ProcessTarget {
  Native
}

///|
#cfg(target="wasm")
fn analysis_target() -> @app.ProcessTarget {
  Wasm
}

///|
/// A stable slot can see more than one process generation. Keep the owner
/// with the handle so delayed exits never unregister a replacement.
priv struct ActivitySlot {
  id : @workers.Slot
  now : () -> @app.UnixMillis
  mut is_member : Bool
  mut generation : Int64
  mut child : ObservedChild?
  mut superseded : UInt32
  mut phase : @core.SlotObservation
  mut changed : @app.UnixMillis?
  mut failures : @core.ObservedFailures
  mut restarts : UInt32
  mut answered : Bool
}

///|
fn ActivitySlot::mark(
  self : ActivitySlot,
  phase : @core.SlotObservation,
) -> Unit {
  self.phase = phase
  self.changed = Some((self.now)())
}

///|
fn ActivitySlot::begin(self : ActivitySlot) -> Int64 {
  if self.phase is Recovery {
    self.restarts += 1U
  }
  if self.child is Some(_) {
    self.superseded += 1U
    self.child = None
  }
  self.generation += 1L
  self.mark(Starting)
  self.generation
}

///|
/// Register once, even when the driver and adapter both observe the spawn.
/// A wait may complete twice (exit monitor and teardown). A superseded
/// handle counts toward live processes until its own first successful wait.
fn ActivitySlot::spawned(
  self : ActivitySlot,
  gen : Int64,
  pid : Int32,
) -> () -> Unit {
  guard self.generation == gen && self.child is None else { return () => () }
  let child = observed_child(pid, (self.now)())
  self.child = child
  let mut reaped = false
  () => {
    guard !reaped else { return }
    reaped = true
    if self.generation != gen {
      if child is Some(_) {
        self.superseded -= 1U
      }
      return
    }
    self.child = None
    match self.phase {
      Retiring => self.mark(Idle)
      ShuttingDown => self.mark(Stopped)
      // The managed pool may still deliver a buffered reply after exit.
      _ => ()
    }
  }
}

///|
fn ActivitySlot::failed(self : ActivitySlot, spec : @core.WorkerSpec) -> Unit {
  if self.phase is (Recovery | ShuttingDown | Stopped) {
    return
  }
  self.failures = self.failures.record(spec, (self.now)())
  self.mark(Recovery)
}

///|
/// One bounded set of observations per pool. No sampling task or event queue.
priv struct PoolTracker {
  slots : ReadOnlyArray[ActivitySlot]
  target : @app.ProcessTarget
  spec : @core.WorkerSpec
  now : () -> @app.UnixMillis
  mut refused : UInt64
  mut expired : UInt64
}

///|
fn PoolTracker::PoolTracker(
  policy : @core.AnalysisPoolPolicy,
  spec : @core.WorkerSpec,
  now : () -> @app.UnixMillis,
  target : @app.ProcessTarget,
) -> PoolTracker {
  let slots : Array[ActivitySlot] = Array::makei(
    policy.sizing.maximum().to_int(),
    i => {
      id: try! @workers.Slot::from_int(i),
      now,
      is_member: i < policy.sizing.minimum().to_int(),
      generation: 0L,
      child: None,
      superseded: 0U,
      phase: Idle,
      changed: None,
      failures: @core.ObservedFailures(),
      restarts: 0U,
      answered: false,
    },
  )
  {
    slots: ReadOnlyArray::from_array(slots),
    target,
    spec,
    now,
    refused: 0UL,
    expired: 0UL,
  }
}

///|
fn PoolTracker::observe(self : PoolTracker, event : @workers.PoolEvent) -> Unit {
  match event {
    Rejected => self.refused += 1UL
    DeadlineExpired(_) => self.expired += 1UL
    Grew(id) => self.slots[id.to_int()].is_member = true
    Removed(id) => {
      let slot = self.slots[id.to_int()]
      slot.is_member = false
      if slot.child is Some(_) {
        slot.mark(Retiring)
      }
    }
    StartupFailed(id) => self.slots[id.to_int()].failed(self.spec)
    Completed(id, _) => {
      let slot = self.slots[id.to_int()]
      if slot.phase is Busy(_, _, _) {
        if slot.answered {
          slot.mark(Ready)
        } else {
          slot.failed(self.spec)
        }
      }
    }
    Stop =>
      for slot in self.slots {
        slot.mark(if slot.child is Some(_) { ShuttingDown } else { Stopped })
      }
    Snapshot | Submitted | Dispatched(_) | Handoff => ()
  }
}

///|
/// Sample gauges synchronously. Admission can change without a pool event.
pub fn WorkerPool::activity(self : WorkerPool) -> @app.ProcessActivity {
  let tracker = self.tracker
  let now = (tracker.now)()
  let rows : Array[@app.ProcessRow] = []
  let mut superseded = 0U
  for slot in tracker.slots {
    superseded += slot.superseded
    guard slot.is_member || slot.child is Some(_) || slot.phase is Starting else {
      continue
    }
    rows.push(
      slot.phase.row(
        slot=slot.id,
        target=tracker.target,
        child=slot.child.map(child => child.sample(now)),
        restarts=slot.restarts,
        spec=tracker.spec,
        failures=slot.failures,
        now~,
        changed=slot.changed,
      ),
    )
  }
  let rows = ReadOnlyArray::from_array(rows)
  let summary = self.policy.activity(
    self.pool.metrics(),
    rows,
    superseded~,
    refused=tracker.refused,
    expired=tracker.expired,
  )
  { pool: Some(summary), rows, omitted: superseded, }
}

///|
/// Give each provider launch a unique registration even if the OS reuses a PID.
priv struct ProviderChildren {
  mut next : Int64
  mut omitted : UInt32
  active : Map[Int64, (@app.ProcessRole, ObservedChild)]
}

///|
fn ProviderChildren::ProviderChildren() -> ProviderChildren {
  { next: 0L, omitted: 0U, active: Map([]), }
}

///|
fn ProviderChildren::register(
  self : ProviderChildren,
  role : @app.ProcessRole,
  pid : Int32,
  now : @app.UnixMillis,
) -> () -> Unit {
  guard self.active.length() < 64 && observed_child(pid, now) is Some(child) else {
    self.omitted += 1U
    return () => self.omitted -= 1U
  }
  self.next += 1L
  let key = self.next
  self.active[key] = (role, child)
  () => self.active.remove(key)
}

///|
fn App::process_activity(self : App) -> @app.ProcessActivity {
  let now = (self.now)()
  let rows : Array[@app.ProcessRow] = []
  let mut omitted = self.agents.children.omitted
  let pool = match self.worker_pool.val {
    None => None
    Some(pool) => {
      let sample = pool.activity()
      omitted += sample.omitted
      for slot in sample.rows {
        rows.push(slot)
      }
      sample.pool
    }
  }
  let children = self.agents.children
  for _, registration in children.active {
    let (role, process) = registration
    rows.push({
      role,
      target: External,
      slot: None,
      state: Running,
      child: Some(process.sample(now)),
      restarts: 0U,
      work: None,
      since_activity: None,
      countdown: None,
    })
  }
  { pool, rows: ReadOnlyArray::from_array(rows), omitted, }
}
