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
test "a failed replacement does not leave the old PID registered after reap" {
  let driver = FakeWorkerDriver::new(EchoOk)
  let slot = WorkerSlot(
    0,
    @core.WorkerSpec::default(),
    "test",
    driver,
    system_time,
    write_log,
  )
  slot.child = Some((1L, { pid: 1001U, started: @app.UnixMillis::zero(), }))
  slot.session_gen = 2L
  slot.reaped(1L)
  @expect.expect(slot.child is None).to_be_true()
}
