///|
test "law: managed activity preserves the selected slot, child identity and typed state on the wire" {
  @expect.for_all(
    (input : (UInt32, UInt32)) => {
      let (n, age) = input
      let count = (n % 64U).reinterpret_as_int()
      let start = @app.UnixMillis::zero()
      let now = try! @app.UnixMillis(age.to_int64())
      let busy = @core.SlotObservation::Busy(
        ReadScorecard,
        try! @app.WorkspaceId("urn:mc:ws:private-name"),
        Interactive,
      )
      let row = busy.row(
        slot=try! @core.Slot::from_int(count),
        spec=@core.WorkerSpec::default(),
        failures=@core.ObservedFailures(),
        target=Wasm,
        restarts=0U,
        now~,
        changed=Some(start),
        child=Some({
          pid: 201U,
          uptime: @app.DiagnosticDuration::of_elapsed(age.to_int64()),
          rss_bytes: None,
          cpu_tenths: None,
        }),
      )
      let snap : @app.ProcessActivity = {
        pool: Some({
          mode: Elastic,
          minimum: 1U,
          maximum: 64U,
          members: 1U,
          revision: Some(3L),
          live: 1U,
          ready: 0U,
          busy: 1U,
          retiring: 0U,
          queued: n % 65U,
          admission: Some({ blocked: 0U, refused: 0UL, expired: 0UL, }),
        }),
        rows: [row],
        omitted: 0U,
      }
      let wire = ToJson::to_json(snap).stringify()
      let decoded : @app.ProcessActivity = try! @json.from_json(
        try! @json.parse(wire),
      )
      @expect.expect_all(s => {
        s.expect(decoded == snap).to_equal(true)
        s.expect(wire.contains("private-name")).to_equal(false)
        s.expect(ToJson::to_json(row.state)).to_equal(Json::string("Busy"))
        s.expect(row.slot).to_equal(Some(n % 64U))
        s
        .expect(row.work.map(w => w.elapsed.to_int()))
        .to_equal(Some(age.min(2147483647U).reinterpret_as_int()))
      })
    },
    count=100,
    max_size=30,
    max_shrinks=100,
    seed=12619,
  )
}

///|
test "recovery countdown follows the oldest observed failure when the clock moves back" {
  let now = @app.UnixMillis(2000L)
  let before = @app.UnixMillis(1000L)
  let spec = @core.WorkerSpec::default()
  let mut failures = @core.ObservedFailures().record(spec, now)
  for i in 1..<spec.restart_budget().max_restarts().to_int() {
    failures = failures.record(spec, if i == 1 { before } else { now })
  }
  let row = @core.SlotObservation::Recovery.row(
    slot=@core.Slot::from_int(0),
    spec~,
    failures~,
    now~,
    target=Native,
    restarts=4U,
    child=None,
    changed=Some(now),
  )
  @expect.expect(row.state is Escalated).to_equal(true)
  @expect.expect(row.countdown.map(d => d.to_int())).to_equal(
    Some(spec.restart_budget().window().to_millis() - 1000),
  )
}

///|
test "a snapshot fits 64 slots and 64 provider processes, but no more" {
  let row : @app.ProcessRow = {
    role: Codex,
    target: External,
    slot: None,
    state: Running,
    child: Some({
      pid: 17U,
      uptime: @app.DiagnosticDuration::of_elapsed(500L),
      rss_bytes: None,
      cpu_tenths: None,
    }),
    restarts: 0U,
    work: None,
    since_activity: None,
    countdown: None,
  }
  fn decode(count : Int32) -> @app.ProcessActivity? {
    let snapshot : @app.ProcessActivity = {
      pool: None,
      rows: ReadOnlyArray::from_array(Array::make(count, row)),
      omitted: 0U,
    }
    Some(@json.from_json(ToJson::to_json(snapshot))) catch {
      _ => None
    }
  }
  @expect.expect_all(s => {
    s.expect(decode(128) is Some(_)).to_equal(true)
    s.expect(decode(129) is None).to_equal(true)
  })
}
