///|
test "Activity separates elastic capacity from live workers and renders observed work" {
  let sample : @app.ProcessActivity = {
    pool: Some({
      mode: Elastic,
      minimum: 1U,
      maximum: 2U,
      members: 1U,
      revision: Some(37L),
      live: 1U,
      ready: 0U,
      busy: 1U,
      retiring: 0U,
      queued: 64U,
      admission: Some({ blocked: 8U, refused: 3UL, expired: 1UL, }),
    }),
    rows: [
      {
        role: AnalysisWorker,
        slot: Some(0U),
        target: Wasm,
        state: Busy,
        child: Some({
          pid: 104U,
          uptime: @app.DiagnosticDuration::of_elapsed(69000L),
          rss_bytes: Some(10485760UL),
          cpu_tenths: Some(123U),
        }),
        queued: 0U,
        restarts: 1U,
        since_activity: None,
        countdown: None,
        work: Some({
          operation: @app.DiagnosticName::sanitized("read_scorecard"),
          priority: Batch,
          workspace: @app.DiagnosticName::sanitized("1e32ad4ba0"),
          elapsed: @app.DiagnosticDuration::of_elapsed(3200L),
        }),
      },
    ],
    omitted: 0U,
  }
  let html = process_panel(Sample(sample)).render_to_string()
  for
    label in [
      "Elastic (1–2)", "1 active", "1 live", "Revision 37", "64 queued", "8 blocked",
      "3 refused", "1 expired", "Slot 0 / Wasm", "Busy", "PID 104", "Up 1m 9s", "10 MiB RSS / 12.3% CPU",
      "read_scorecard", "Batch / Workspace 1e32ad4ba0 / 3s", "1 restart",
    ] {
    assert_true(html.contains(label), msg=label)
  }
}

///|
test "In-process analysis and unavailable snapshots stay distinct" {
  let cooperative = process_panel(
    Sample({ pool: None, rows: [], omitted: 0U, }),
  ).render_to_string()
  assert_true(cooperative.contains("Analysis runs in this server process."))
  assert_false(cooperative.contains("PID"))
  assert_false(cooperative.contains("queued"))
  let failed = process_panel(Unavailable).render_to_string()
  assert_true(failed.contains("Process data unavailable"))
  assert_false(failed.contains("Analysis runs in this server process."))
}
