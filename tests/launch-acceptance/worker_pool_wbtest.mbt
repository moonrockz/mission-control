///|
/// Pause startup after the process exists and before the first Hello. Only
/// the pool can cancel a blocked start. No timer is used to order the calls.
priv enum StartupGate {
  HoldFirst
  HoldAll
  WrongVersion
}

///|
priv struct WorkerTrial {
  pool : @server.WorkerPool
  changed : @cond_var.Cond
  pids : Array[Int32]
  submitted : Ref[Int32]
  retired : Ref[Bool]
  dispatched : Ref[Int32]
}

///|
async fn WorkerTrial::until(self : WorkerTrial, ready : () -> Bool) -> Unit {
  while !ready() {
    self.changed.wait()
  }
}

///|
/// Use the same command for the native executable and for moonrun.
async fn with_worker_trial(
  gate : StartupGate,
  run : async (Place, WorkerTrial) -> Unit,
  policy~ : @core.AnalysisPoolPolicy = @core.AnalysisPoolPolicy(
    threshold=try! @lander_core.TimeLimit::millis(10),
    cooldown=try! @lander_core.TimeLimit::millis(10),
    idle=try! @lander_core.TimeLimit::millis(50),
  ),
  spec~ : @core.WorkerSpec = @core.WorkerSpec::default(),
) -> Unit {
  let programs = Programs::of_env()
  let starter : @server.Starter = {
    program: programs.command[0],
    args: ReadOnlyArray::from_array(
      [..programs.command[1:], "__analysis-worker"],
    ),
  }
  with_place(programs, [], place => {
    let changed = @cond_var.Cond()
    let submitted = Ref(0)
    let dispatched = Ref(0)
    let retired = Ref(false)
    let pids : Array[Int32] = []
    let pool = @server.WorkerPool::from_starter(
      place.group,
      starter,
      app_version=if gate is WrongVersion {
        "0.0.0-incompatible"
      } else {
        @contracts.version().to_string()
      },
      policy~,
      spec~,
      measure=m => {
        match m.reason {
          Submitted => submitted.val += 1
          Removed(_) => retired.val = true
          Dispatched(_) => dispatched.val += 1
          _ => ()
        }
        changed.broadcast()
      },
      log=line => {
        for pid in parse_started_worker_pids(line) {
          pids.push(pid)
          changed.broadcast()
          if gate is HoldAll || (gate is HoldFirst && pids.length() == 1) {
            let blocked = @cond_var.Cond()
            blocked.wait()
          }
        }
      },
    )
    let trial = { pool, changed, pids, submitted, retired, dispatched, }
    @async.with_timeout(command_limit, () => {
      defer @async.protect_from_cancel(() => pool.shutdown())
      run(place, trial)
    })
    @expect.expect(pids.is_empty()).to_equal(false)
    for pid in pids {
      @expect.expect(is_pid_alive(pid)).to_equal(false)
    }
  })
}

///|
/// Select real directories on opposite sides of the two-slot placement.
async fn Place::analysis_request(
  self : Place,
  owner : @core.Slot,
) -> @core.WorkerCallRequest {
  let pair = @core.Membership([@core.Slot::from_int(0), @core.Slot::from_int(1)])
  for i in 0..<256 {
    let path = self.root + separator + "workspace-\{i}"
    let root = @core.FolderPath(path, platform())
    let workspace = @core.workspace_id_of(root)
    if pair.select(@core.workspace_hash(workspace)) != owner {
      continue
    }
    @fs.mkdir(path)
    let target : @app.WorkspaceRef = {
      project: @app.ProjectId("urn:mc:proj:sample-00000003"),
      workspace,
    }
    return {
      op: ListWorkspaceDictionary,
      workspace_id: workspace,
      real_root: root,
      host_env: @core.HostEnv::empty(platform()),
      project_extensions: Allow,
      classifier_limits: @packs.RegoClassifierLimits::default(),
      rule_plan_limits: @core.RulePlanLimits::default(),
      search_limits: @core.WorkerSearchLimits::default(),
      generation: @core.WorkerGeneration::zero(),
      force_rehash: true,
      payload: target.to_json(),
    }
  }
  fail("No workspace for the requested slot")
}

///|
/// A transport failure stays separate from an application refusal.
priv enum TrialReply {
  Replied(@core.WorkerReply)
  Failed(@server.WorkerPoolError)
}

///|
async fn WorkerTrial::submit(
  self : WorkerTrial,
  request : @core.WorkerCallRequest,
  priority~ : @core.CallPriority = Batch,
) -> TrialReply noraise {
  Replied(self.pool.call(priority, request)) catch {
    error => Failed(error)
  }
}

///|
async test "analysis launch rejects saturation, bounds interactive waiting and stops pending callers" {
  let policy = @core.AnalysisPoolPolicy(
    host_budget=@core.PoolSize(1),
    threshold=@lander_core.TimeLimit::millis(1),
    interactive_wait=@lander_core.TimeLimit::millis(30),
  )
  with_worker_trial(HoldAll, policy~, (place, trial) => {
    let hot = place.analysis_request(@core.Slot::from_int(0))
    let other = place.analysis_request(@core.Slot::from_int(1))
    let capacity = policy.limits.pending()
    let pending = Array::makei(capacity, i => {
      place.group.spawn(() => trial.submit(if i == 1 { other } else { hot }))
    })
    trial.until(() => trial.submitted.val == capacity && !trial.pids.is_empty())
    let starting = trial.pool.activity()
    @expect.expect(
      starting.rows is [{ state: Starting, child: Some(child), .. }] &&
      child.pid == trial.pids[0].reinterpret_as_uint(),
    ).to_equal(true)
    let batch = trial.submit(hot)
    let interactive = trial.submit(hot, priority=Interactive)
    let saturated = trial.pool.activity()
    @expect.expect(
      saturated.pool
      is Some(
        {
          mode: Elastic,
          maximum: 1U,
          queued: 64U,
          admission: Some({ refused: 1UL, expired: 1UL, .. }),
          ..
        },
      ),
    ).to_equal(true)
    trial.pool.shutdown()
    @expect.expect(
      trial.pool.activity().rows is [{ child: None, state: Stopped, .. }],
    ).to_equal(true)
    for call in pending {
      @expect.expect(call.wait() is Failed(Stopping)).to_equal(true)
    }
    @expect.expect_all(s => {
      s.expect(batch is Failed(Overloaded)).to_equal(true)
      s.expect(interactive is Failed(AdmissionTimedOut)).to_equal(true)
      s.expect(trial.pids.length()).to_equal(1)
      s.expect(trial.dispatched.val).to_equal(0)
    })
  })
}

///|
async test "analysis launch expires queued hot workspace calls without growing" {
  let spec = @core.WorkerSpec(call_timeout=@lander_core.TimeLimit::millis(500))
  with_worker_trial(HoldFirst, spec~, (place, trial) => {
    let req = place.analysis_request(@core.Slot::from_int(0))
    let first = place.group.spawn(() => trial.submit(req))
    trial.until(() => !trial.pids.is_empty())
    let second = trial.submit(req)
    let result = first.wait()
    @expect.expect_all(s => {
      s.expect(result is Failed(QueuedTimedOut)).to_equal(true)
      s.expect(second is Failed(QueuedTimedOut)).to_equal(true)
      s.expect(trial.pids.length()).to_equal(1)
      s.expect(trial.dispatched.val).to_equal(0)
    })
  })
}

///|
async test "analysis launch grows for independent demand and retires the spare" {
  with_worker_trial(HoldFirst, (place, trial) => {
    let hot = place.analysis_request(@core.Slot::from_int(0))
    let other = place.analysis_request(@core.Slot::from_int(1))
    let held = place.group.spawn(() => trial.submit(hot))
    trial.until(() => !trial.pids.is_empty())
    let reply = trial.submit(other)
    @expect.expect(reply is Replied(Ok(_))).to_equal(true)
    trial.until(() => trial.retired.val)
    trial.pool.shutdown()
    let first = held.wait()
    @expect.expect_all(s => {
      s.expect(first is Failed(Stopping)).to_equal(true)
      s.expect(trial.pids.length()).to_equal(2)
      s.expect(trial.dispatched.val).to_equal(1)
    })
  })
}

///|
async test "analysis launch reaps both children when shutdown interrupts growth" {
  with_worker_trial(HoldAll, (place, trial) => {
    let hot = place.analysis_request(@core.Slot::from_int(0))
    let other = place.analysis_request(@core.Slot::from_int(1))
    let first = place.group.spawn(() => trial.submit(hot))
    trial.until(() => !trial.pids.is_empty())
    let second = place.group.spawn(() => trial.submit(other))
    trial.until(() => trial.pids.length() == 2)
    let joining = trial.pool.activity()
    @expect.expect(joining.pool is Some({ members: 1U, live: 2U, .. })).to_equal(
      true,
    )
    @expect.expect(
      joining.rows is [{ state: Starting, .. }, { state: Starting, .. }],
    ).to_equal(true)
    trial.pool.shutdown()
    let a = first.wait()
    let b = second.wait()
    @expect.expect_all(s => {
      s.expect(a is Failed(Stopping)).to_equal(true)
      s.expect(b is Failed(Stopping)).to_equal(true)
      s.expect(trial.dispatched.val).to_equal(0)
    })
  })
}

///|
async test "analysis launch rejects incompatible Hello without dispatch" {
  with_worker_trial(WrongVersion, (place, trial) => {
    let req = place.analysis_request(@core.Slot::from_int(0))
    let result = trial.submit(req)
    @expect.expect_all(s => {
      s.expect(result is Failed(WorkerFailed(_))).to_equal(true)
      s.expect(trial.pids.length()).to_equal(1)
      s.expect(trial.dispatched.val).to_equal(0)
    })
  })
}
