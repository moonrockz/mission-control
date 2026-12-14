///|
test "law: local activity preserves queue depth, child identity and typed state on the wire" {
  @expect.for_all(
    (input : (UInt32, UInt32)) => {
      let (n, age) = input
      let count = (n % 64U).reinterpret_as_int()
      let start = @app.UnixMillis::zero()
      let now = try! @app.UnixMillis(age.to_int64())
      let mut sup = @core.WorkerSupervisor()
      for i in 0..<(count + 1) {
        let (next, _) = sup.step(
          CallArrived(
            call_id=try! @core.CallId(i.to_int64() + 1L),
            priority=Interactive,
            now=start,
          ),
        )
        sup = next
      }
      let (busy, _) = sup.step(HandshakeOk(now=start))
      let row = busy.activity(
        slot=0U,
        target=Wasm,
        restarts=0U,
        now~,
        last_activity=Some(start),
        child=Some({
          pid: 201U,
          uptime: @app.DiagnosticDuration::of_elapsed(age.to_int64()),
          rss_bytes: None,
          cpu_tenths: None,
        }),
        lookup=_ => {
          Some(
            (
              ReadScorecard,
              try! @app.WorkspaceId("urn:mc:ws:private-name"),
              Interactive,
            ),
          )
        },
      )
      let pool = @core.PoolObservation::Local(@core.PoolSize::default()).summary([
          row,
        ],
      )
      let snap : @app.ProcessActivity = {
        pool: Some(pool),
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
        s.expect(pool.queued).to_equal(n % 64U)
        s.expect(pool.live).to_equal(1U)
        s.expect(pool.busy).to_equal(1U)
      })
    },
    count=100,
    max_size=30,
    max_shrinks=100,
    seed=12619,
  )
}

///|
test "managed gauges can change independently of the last admission event" {
  let sample = (blocked : UInt32) => {
    let observation = @core.PoolObservation::Managed(
      mode=Elastic,
      minimum=@core.PoolSize::default(),
      maximum=try! @core.PoolSize(2),
      members=1U,
      revision=18L,
      ready=0U,
      pending=64U,
      admission={ blocked, refused: 4UL, expired: 2UL, },
    )
    let snapshot : @app.ProcessActivity = {
      pool: Some(observation.summary([])),
      rows: [],
      omitted: 0U,
    }
    let result : @app.ProcessActivity = try! @json.from_json(
      ToJson::to_json(snapshot),
    )
    result
  }
  let before = sample(0U)
  let after = sample(1U)
  @expect.expect_all(s => {
    s
    .expect(before.pool is Some({ admission: Some({ blocked: 0U, .. }), .. }))
    .to_equal(true)
    s
    .expect(
      after.pool
      is Some(
        {
          mode: Elastic,
          revision: Some(18L),
          queued: 64U,
          admission: Some({ blocked: 1U, refused: 4UL, expired: 2UL, }),
          ..
        },
      ),
    )
    .to_equal(true)
  })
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
    queued: 0U,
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
