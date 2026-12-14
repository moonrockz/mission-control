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
/// Both the exit watcher and teardown can observe the same exit.
fn WorkerSlot::reaped(self : WorkerSlot, generation : Int64) -> Unit {
  if self.child is Some((owner, _)) && owner == generation {
    self.child = None
  }
}

///|
async fn WorkerSlot::wait_for_exit(
  self : WorkerSlot,
  generation : Int64,
  session : &WorkerSession,
) -> Int32 noraise {
  let code = session.wait_exit()
  self.reaped(generation)
  code
}

///|
/// The slot loop is serialized. Sample in one turn without waiting on its queue.
fn WorkerPool::activity_rows(
  self : WorkerPool,
  now : @app.UnixMillis,
) -> ReadOnlyArray[@app.ProcessRow] {
  self.slots.map(slot => {
    slot.supervisor.activity(
      slot=slot.slot_index.reinterpret_as_uint(),
      target=self.target,
      child=slot.child.map(pair => pair.1.sample(now)),
      restarts=slot.restarts,
      last_activity=slot.last_activity,
      now~,
      lookup=id => {
        slot.pending
        .get(id)
        .map(call => (call.request.op, call.request.workspace_id, call.priority))
      },
    )
  })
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
  let pool = match self.worker_pool.val {
    None => None
    Some(pool) => {
      let slots = pool.activity_rows(now)
      for slot in slots {
        rows.push(slot)
      }
      Some(@core.PoolObservation::Local(pool.pool_size).summary(slots))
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
      queued: 0U,
      work: None,
      since_activity: None,
      countdown: None,
    })
  }
  { pool, rows: ReadOnlyArray::from_array(rows), omitted: children.omitted, }
}
