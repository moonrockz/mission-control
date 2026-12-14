///|
async test "Provider registrations are bounded and exits cannot clear another turn" {
  with_case(c => {
    let children = c.app.agents.children
    let start = @app.UnixMillis::zero()
    let first = children.register(ClaudeCode, 900, start)
    let second = children.register(Codex, 901, start)
    let before = c.app.process_activity()
    first()
    let after = c.app.process_activity()
    second()
    @expect.expect_all(s => {
      s.expect(before.rows.length()).to_equal(2)
      s
      .expect(
        after.rows is [{ role: Codex, child: Some({ pid: 901U, .. }), .. }],
      )
      .to_equal(true)
      s.expect(c.app.process_activity().rows.is_empty()).to_equal(true)
    })
    let exits = Array::makei(65, i => {
      children.register(ClaudeCode, 900 + i, start)
    })
    let full = c.app.process_activity()
    for finish in exits {
      finish()
    }
    @expect.expect_all(s => {
      s.expect(full.rows.length()).to_equal(64)
      s.expect(full.omitted).to_equal(1U)
      s.expect(c.app.process_activity().omitted).to_equal(0U)
      s.expect(c.app.process_activity().rows.is_empty()).to_equal(true)
    })
  })
}

///|
async test "a replacement counts both processes until the old generation exits" {
  @async.with_task_group(group => {
    let pool = WorkerPool(
      group,
      FakeWorkerDriver::new(EchoOk) as &WorkerDriver,
      app_version="0.12.0",
    )
    let slot = pool.tracker.slots[0]
    let first = slot.spawned(slot.begin(), 1001)
    let second = slot.begin()
    assert_true(pool.activity().rows is [{ state: Starting, child: None, .. }])
    let finish = slot.spawned(second, 1002)
    let duplicate = slot.spawned(second, 1002)
    duplicate()
    let overlap = pool.activity()
    assert_eq(overlap.omitted, 1U)
    assert_true(overlap.pool is Some({ live: 2U, retiring: 1U, .. }))
    first()
    first()
    let after = pool.activity()
    assert_eq(after.omitted, 0U)
    assert_true(after.pool is Some({ live: 1U, retiring: 0U, .. }))
    assert_true(after.rows is [{ child: Some({ pid: 1002U, .. }), .. }])
    finish()
    assert_true(pool.activity().rows is [{ child: None, .. }])
    pool.shutdown()
  })
}

///|
test "a session without a PID still completes retirement" {
  let slot = PoolTracker(
      @core.AnalysisPoolPolicy::default(),
      @core.WorkerSpec::default(),
      system_time,
      Unknown,
    ).slots[0]
  let finish = slot.spawned(slot.begin(), 0)
  slot.mark(Ready)
  slot.mark(Retiring)
  finish()
  assert_true(slot.phase is Idle)
  assert_true(slot.child is None)
}
