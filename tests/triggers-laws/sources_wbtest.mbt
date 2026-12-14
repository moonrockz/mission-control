///|
test "law: settling changes are deterministic and an incomplete pass never commits them" {
  @expect.for_all(
    (seed : UInt32) => {
      let n = (seed % 8000U).reinterpret_as_int().to_int64() + 2
      let filter = @sources.Filter(Worktree, ["**/*.txt"], ["generated/**"], n)
      let initial = @sources.Snapshot(filter, {
        "a.txt": "one",
        "generated/old.txt": "x",
      })
      let state = @sources.FileState(initial)
      let burst = @sources.Snapshot(filter, {
        "a.txt": "two",
        "generated/new.txt": "y",
      })
      let final_scan = @sources.Snapshot(filter, {
        "a.txt": "three",
        "a.bin": "ignored",
      })
      let (first, changes) = state.observe(filter, burst, @app.UnixMillis(0))
      let (second, more) = first.observe(
        filter,
        final_scan,
        @app.UnixMillis(n - 1),
      )
      let (early, too_soon) = second.observe(
        filter,
        final_scan,
        @app.UnixMillis(n),
      )
      let (stable, due) = early.observe(
        filter,
        final_scan,
        @app.UnixMillis(n * 2 - 1),
      )
      @expect.expect_all(s => {
        s
        .expect(changes.length() + more.length() + too_soon.length())
        .to_equal(0)
        s.expect(due).to_equal([Modified("a.txt")])
        s
        .expect(
          stable.observe(filter, final_scan, @app.UnixMillis(n * 3)).1.length(),
        )
        .to_equal(0)
      })
    },
    count=150,
    max_size=30,
    max_shrinks=50,
    seed=11801,
  )
}

///|
test "law: a move needs one matching addition and removal, in any insertion order" {
  @expect.for_all(
    (seed : UInt32) => {
      let filter = @sources.Filter(
        External("reports"),
        ["**/*.txt"],
        ["tmp/**"],
        0,
      )
      let digest = seed.to_string()
      let before = @sources.FileState(
        @sources.Snapshot(filter, { "in/a.txt": digest }),
      )
      let after = @sources.Snapshot(filter, {
        "b.txt": digest,
        "tmp/a.txt": digest,
      })
      let copies : Map[String, String] = Map([])
      for
        path in (if seed % 2U == 0 {
          ["c.txt", "b.txt"]
        } else {
          ["b.txt", "c.txt"]
        }) {
        copies[path] = digest
      }
      let both = @sources.Snapshot(filter, copies)
      let time = @app.UnixMillis::zero()
      @expect.expect_all(s => {
        s
        .expect(before.observe(filter, after, time).1)
        .to_equal([Renamed("in/a.txt", "b.txt")])
        s
        .expect(before.observe(filter, both, time).1)
        .to_equal([Deleted("in/a.txt"), Created("b.txt"), Created("c.txt")])
        s
        .expect(
          @sources.FileState(both).observe(
            filter,
            @sources.Snapshot(filter, { "d.txt": digest }),
            time,
          ).1,
        )
        .to_equal([Deleted("b.txt"), Deleted("c.txt"), Created("d.txt")])
      })
    },
    count=120,
    max_size=25,
    max_shrinks=50,
    seed=11802,
  )
}

///|
test "law: a rejected poll retains both budget crossings" {
  @expect.for_all(
    (seed : UInt32) => {
      let line = @app.LineName("feat/x")
      let sub = @sources.Subscription(
        @app.ProjectId("urn:mc:proj:a-01234567"),
        @app.LiveRunId("run"),
        Delivery(line),
        [@sources.Recipient("review", "r1")],
        @app.UnixMillis::zero(),
      )
      let n = (seed % 50U).reinterpret_as_int() + 6
      let size = @app.RunSize(
        commits=n,
        requirement_lines=2001,
        delivery_lines=1,
        commits_after_delivery=n,
        requirement_lines_after_delivery=2001,
      )
      let before = @sources.Branch(
        OffPlan,
        @app.RunSize(
          commits=6,
          requirement_lines=2001,
          delivery_lines=1,
          commits_after_delivery=5,
          requirement_lines_after_delivery=2001,
        ),
      )
      let after = @sources.Branch(OffPlan, size)
      let start = @sources.Checkpoint(sub).advance(
        sub,
        Metrics(before),
        @app.UnixMillis(1),
      )
      let failure = start.advance(sub, Unavailable, @app.UnixMillis(2))
      let result = @sources.Checkpoint::restore(sub, failure.encode()).advance(
        sub,
        Metrics(after),
        @app.UnixMillis(10100),
      )
      guard result.pending() is Some(item) else { fail("missing crossing") }
      let restored = @sources.Checkpoint::restore(sub, result.encode())
      let repeated = restored
        .ack(item)
        .advance(sub, Metrics(after), @app.UnixMillis(20100))
      let reset = repeated.advance(sub, Metrics(before), @app.UnixMillis(30100))
      let reentry = reset.advance(sub, Metrics(after), @app.UnixMillis(40100))
      @expect.expect_all(s => {
        s.expect(item.observation.event).to_equal(BudgetExceeded(Commits))
        s.expect(restored.pending()).to_equal(Some(item))
        s.expect(repeated.pending()).to_equal(None)
        s.expect(reset.pending()).to_equal(None)
        s
        .expect(
          reentry.pending().map(h => h.observation.occurrence) ==
          Some(item.observation.occurrence),
        )
        .to_equal(false)
        s
        .expect(reentry.pending().map(h => h.observation.event))
        .to_equal(Some(BudgetExceeded(Commits)))
      })
    },
    count=100,
    max_size=30,
    max_shrinks=50,
    seed=11803,
  )
}
