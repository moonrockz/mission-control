///|
fn instant(text : String) -> @app.UnixMillis raise {
  guard @runs.iso8601_to_unix_millis(text) is Some(time) else {
    fail("bad test time")
  }
  time
}

///|
test "local gaps, overlaps, leap day and missed weekday slots" {
  let gap = instant("2024-03-10T02:30:00.000Z")
  let repeat = instant("2024-11-03T01:30:00.000Z")
  let zone = @sources.Zone("Test/Transitions", wall => {
    if wall == gap.to_int64() {
      []
    } else if wall == repeat.to_int64() {
      [wall + 21600000, wall + 18000000]
    } else {
      [wall + 18000000]
    }
  })
  let missing = @sources.Schedule(2, 30, [7], zone.name, zones=[zone])
  let overlap = @sources.Schedule(1, 30, [7], zone.name, zones=[zone])
  let weekday = @sources.Schedule(8, 45, [1, 2, 3, 4, 5], "UTC")
  let first = instant("2024-11-03T06:30:00.000Z")
  let last = instant("2024-11-03T08:00:00.000Z")
  let leap_day = instant("2024-02-29T08:45:00.000Z")
  guard weekday.latest(instant("2024-02-26T08:45:00.000Z"), leap_day)
    is Some(due) else {
    fail("missed leap day")
  }
  @expect.expect_all(s => {
    s
    .expect(missing.latest(gap, instant("2024-03-10T12:00:00.000Z")))
    .to_equal(None)
    s
    .expect(overlap.latest(repeat, last).map(d => d.at_ms))
    .to_equal(Some(first.to_int64()))
    s.expect(overlap.latest(first, last)).to_equal(None)
    s.expect(due.wall).to_equal("2024-02-29T08:45")
    s.expect(due.skipped).to_equal(2)
    s.expect(weekday.latest(leap_day, leap_day)).to_equal(None)
  })
}

///|
test "continuous evidence can bridge downtime, an ordinary sample cannot" {
  let delay = @sources.Delay(86400000L)
  let zero = @app.UnixMillis::zero()
  let at23 = @app.UnixMillis(82800000L)
  let at24 = @app.UnixMillis(86400000L)
  let at25 = @app.UnixMillis(90000000L)
  let (old, _) = delay.sample(None, Holding, zero, gap=false)
  let (cleared, _) = delay.sample(old, Clear, at23, gap=false)
  let (again, _) = delay.sample(cleared, Holding, at24, gap=false)
  let (done, due) = delay.sample(old, ContinuousSince(zero), at25, gap=true)
  @expect.expect_all(s => {
    s.expect(delay.sample(old, Holding, at23, gap=false).1).to_equal(false)
    s.expect(delay.sample(old, Holding, at24, gap=false).1).to_equal(true)
    s
    .expect(delay.sample(old, Holding, at25, gap=true).0.map(t => t.since))
    .to_equal(Some(at25))
    s.expect(delay.sample(old, Unknown, at25, gap=false).0).to_equal(None)
    s.expect(delay.sample(again, Holding, at25, gap=false).1).to_equal(false)
    s.expect(due).to_equal(true)
    s
    .expect(delay.sample(done, ContinuousSince(zero), at25, gap=true).1)
    .to_equal(false)
  })
}

///|
test "unsupported zones and unsafe source declarations fail during binding" {
  for
    path in [
      "", "..", "/etc", "x/../file", "C:/data", "foo\\bar", "a/**b", "x//y", "./a",
    ] {
    try @sources.Filter(Worktree, [path], [], 0) catch {
      InvalidPattern(_) => ()
      err => raise err
    } noraise {
      _ => fail(path)
    }
  }
  try @sources.Filter(Worktree, [], [], 0) catch {
    InvalidPattern(_) => ()
    err => raise err
  } noraise {
    _ => fail("empty patterns")
  }
  try @sources.Filter(Worktree, ["*"], [], -1) catch {
    InvalidDuration(_) => ()
    err => raise err
  } noraise {
    _ => fail("negative delay")
  }
  try @sources.Delay(0) catch {
    InvalidDuration(_) => ()
    err => raise err
  } noraise {
    _ => fail("zero delay")
  }
  try @sources.Schedule(12, 0, [1], "No/Such") catch {
    UnsupportedZone(_) => ()
    err => raise err
  } noraise {
    _ => fail("unsupported zone")
  }
  for
    (hour, minute, day) in [
      (24, 0, 1),
      (-1, 0, 1),
      (0, -1, 1),
      (0, 60, 1),
      (0, 0, 0),
      (0, 0, 8),
    ] {
    try @sources.Schedule(hour, minute, [day], "UTC") catch {
      InvalidSchedule => ()
      err => raise err
    } noraise {
      _ => fail("schedule range")
    }
  }
  let f = @sources.Filter(
    Worktree,
    ["a/*.txt", "logs/**/r*.csv"],
    ["**/raw/**"],
    0,
  )
  @expect.expect_all(s => {
    s.expect(f.includes("a/b/c.txt")).to_equal(false)
    s.expect(f.includes("a/b.txt")).to_equal(true)
    s.expect(f.includes("logs/report.csv")).to_equal(true)
    s.expect(f.includes("logs/other/raw/report.csv")).to_equal(false)
    s.expect(f.includes("logs/.git/report.csv")).to_equal(false)
    s.expect(f.includes("logs/.mission-control/report.csv")).to_equal(false)
  })
}
