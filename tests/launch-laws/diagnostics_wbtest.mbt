///|
/// Valid-by-construction workload for `DiagnosticLog` ring-buffer property laws.
#derive(Debug)
priv struct DiagnosticCase {
  capacity : Int32
  events : ReadOnlyArray[(UInt32, UInt32)]
}

///|
impl @quickcheck.Arbitrary for DiagnosticCase with fn arbitrary(size, state) {
  let raw_cap : UInt32 = @quickcheck.Arbitrary::arbitrary(size, state)
  let capacity = (raw_cap % 12U).reinterpret_as_int() + 1
  let raw_events : Array[(UInt32, UInt32)] = @quickcheck.Arbitrary::arbitrary(
    size, state,
  )
  { capacity, events: ReadOnlyArray::from_iter(raw_events.iter().take(40)), }
}

///|
impl @shrink.Shrink for DiagnosticCase with fn shrink(self) {
  @shrink.Shrink::shrink(self.events).map(events => {
    capacity: self.capacity,
    events,
  })
}

///|
fn auth_event_of(choice : UInt32) -> @core.AuthDiagnosticEvent {
  match choice % 6U {
    0U => CodeIssued(Browser)
    1U => LinkIssued(Desktop)
    2U => SessionRedeemed
    3U => InvalidToken
    4U => LockedOut
    _ => SessionRejected
  }
}

///|
test "law: DiagnosticLog enforces bounded capacity, monotonic IDs, immutability, and summary cap" {
  @expect.for_all(
    (input : DiagnosticCase) => {
      let cap = @app.DiagnosticCapacity(input.capacity)
      @expect.expect_all(s => {
        let mut log = @core.DiagnosticLog(capacity=cap)
        let mut count = 0
        for pair in input.events {
          let (kind, dur_raw) = pair
          let prev = log
          let prev_len = prev.length()
          let ts = @app.UnixMillis(1_000_000L + count.to_int64() * 10L)
          let (next, entry) = if kind % 3U == 0U {
            log.record_auth(auth_event_of(kind), ts)
          } else {
            let summary = if kind % 5U == 0U {
              "long-".repeat(80)
            } else {
              "rpc ok"
            }
            let elapsed = (dur_raw % 500U).reinterpret_as_int().to_int64() - 50L
            log.record(
              source=RpcCommand,
              severity=Info,
              name=@app.DiagnosticName::sanitized("cmd_\{kind % 7U}"),
              summary~,
              duration_ms=Some(@app.DiagnosticDuration::of_elapsed(elapsed)),
              ok=true,
              at=ts,
            )
          }
          count = count + 1
          log = next
          // Previous snapshot stays immutable.
          s
          .expect(prev.length(), label="previous snapshot length")
          .to_equal(prev_len)
          // Bounded size and summary length cap.
          let expected_len = if count < input.capacity {
            count
          } else {
            input.capacity
          }
          s
          .expect(log.length(), label="bounded capacity")
          .to_equal(expected_len)
          s
          .expect(
            entry.summary.length() <= @core.max_diagnostic_summary_chars,
            label="summary bounded",
          )
          .to_be_true()
          if entry.duration_ms is Some(ms) {
            s
            .expect(ms.to_int() >= 0, label="duration non-negative")
            .to_be_true()
          }
          // Strictly monotonic contiguous sequence IDs ending at `count`.
          let entries = log.entries()
          let first_expected = (count - expected_len + 1).to_int64()
          for idx in 0..<entries.length() {
            s
            .expect(entries[idx].id.to_int64(), label="contiguous monotonic id")
            .to_equal(first_expected + idx.to_int64())
          }
        }
      })
    },
    count=120,
    max_size=20,
    max_shrinks=100,
    seed=4020,
  )
}

///|
test "law: AuthDiagnosticEvent never leaks generated AccessCode values" {
  @expect.for_all(
    (pair : (CodeSeed, UInt32)) => {
      let (seed, choice) = pair
      let code = seed.to_code()
      let log = @core.DiagnosticLog()
      let (_, entry) = log.record_auth(
        auth_event_of(choice),
        @app.UnixMillis(5_000L),
      )
      @expect.expect_all(s => {
        s
        .expect(
          entry.summary.contains(code.compact()),
          label="summary must not contain compact code",
        )
        .to_be_false()
        s
        .expect(
          entry.summary.contains(code.to_text()),
          label="summary must not contain formatted code",
        )
        .to_be_false()
        s
        .expect(
          entry.name.as_str().contains(code.compact()),
          label="name must not contain compact code",
        )
        .to_be_false()
      })
    },
    count=100,
    max_size=10,
    max_shrinks=50,
    seed=4021,
  )
}
