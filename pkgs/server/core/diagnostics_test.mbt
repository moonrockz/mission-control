///|
test "DiagnosticCapacity rejects non-positive values and accepts positive bounds" {
  for bad in [0, -1, -100] {
    let parsed : @core.DiagnosticCapacity? = Some(@core.DiagnosticCapacity(bad)) catch {
      NonPositiveCapacity(got) => {
        assert_eq(got, bad)
        None
      }
    }
    assert_true(parsed is None)
  }
  assert_eq(@core.DiagnosticCapacity(1).value(), 1)
  assert_eq(@core.DiagnosticCapacity::default().value(), 200)
}

///|
test "DiagnosticLog evicts oldest entries, truncates summaries, and keeps snapshots immutable" {
  let cap = @core.DiagnosticCapacity(2)
  let log0 = @core.DiagnosticLog(capacity=cap)
  let t0 = @app.UnixMillis(1_000L)
  let (log1, e1) = log0.record(
    source=RpcCommand,
    severity=Info,
    name="list_projects",
    summary="first\nline",
    duration_ms=Some(-3),
    at=t0,
  )
  let (log2, e2) = log1.record(
    source=ServerEvent,
    severity=Info,
    name="workspaces_changed",
    summary="x".repeat(400),
    at=@app.UnixMillis(2_000L),
  )
  let (log3, e3) = log2.record_auth(LockedOut, @app.UnixMillis(3_000L))
  assert_eq(log0.length(), 0)
  assert_eq(log1.length(), 1)
  assert_eq(log2.length(), 2)
  assert_eq(log3.length(), 2)
  assert_eq(e1.id, 1L)
  assert_eq(e1.duration_ms, Some(0))
  assert_eq(e1.summary, "first line")
  assert_eq(e2.id, 2L)
  assert_eq(e2.summary.length(), @core.max_diagnostic_summary_chars)
  assert_eq(e3.id, 3L)
  assert_eq(e3.name, "code_locked_out")
  assert_eq(e3.severity, Error)
  assert_eq(e3.ok, false)
  // Oldest entry (id=1) was evicted; ids 2 and 3 remain in chronological order.
  assert_eq(log3.entries().map(e => e.id), [2L, 3L])
  // Earlier log1 snapshot is completely unchanged.
  assert_eq(log1.entries().map(e => e.id), [1L])
  assert_true(@core.is_diagnostic_self_traffic("list_diagnostics"))
  assert_true(@core.is_diagnostic_self_traffic("diagnostic_recorded"))
  assert_false(@core.is_diagnostic_self_traffic("list_projects"))
}
