///|
test "regional schedules skip missing slots and never repeat the second fold" {
  let spring = @sources.Schedule(2, 30, [7], "America/Chicago")
  let fall = @sources.Schedule(1, 30, [7], "America/Chicago")
  let gap = instant("2024-03-10T00:00:00.000Z")
  let start = instant("2024-11-03T00:00:00.000Z")
  let first = instant("2024-11-03T06:30:00.000Z")
  let second = instant("2024-11-03T07:30:00.000Z")
  @expect.expect(spring.latest(gap, instant("2024-03-11T00:00:00.000Z"))).to_equal(
    None,
  )
  @expect.expect(spring.next(gap)).to_equal(
    Some(instant("2024-03-17T07:30:00.000Z")),
  )
  @expect.expect(fall.next(start)).to_equal(Some(first))
  @expect.expect(fall.latest(start, second).map(d => d.at_ms)).to_equal(
    Some(first.to_int64()),
  )
  @expect.expect(fall.latest(first, second)).to_equal(None)
  @expect.expect(fall.next(first)).to_equal(
    Some(instant("2024-11-10T07:30:00.000Z")),
  )
}

///|
test "named schedules use seasonal offsets beyond the last stored transition" {
  let calendar = @sources.Schedule(9, 0, [7], "America/Chicago")
  for
    (date, expected) in [
      ("2200-01-05T00:00:00.000Z", "2200-01-05T15:00:00.000Z"),
      ("2200-07-06T00:00:00.000Z", "2200-07-06T14:00:00.000Z"),
    ] {
    let since = instant(date)
    let due = instant(expected)
    @expect.expect(calendar.next(since)).to_equal(Some(due))
    @expect.expect(calendar.latest(since, due).map(d => d.at_ms)).to_equal(
      Some(due.to_int64()),
    )
  }
  try @sources.Zone::named("america/chicago") catch {
    @sources.SourceError::UnsupportedZone(_) => ()
    err => raise err
  } noraise {
    _ => fail("expected exact zone name matching")
  }
}

///|
test "next and recovery agree across a half-hour change and a fractional zone" {
  for
    (name, hour, minute, date, expected) in [
      (
        "Australia/Lord_Howe", 1, 45, "2024-04-06T12:00:00.000Z", "2024-04-06T14:45:00.000Z",
      ),
      (
        "Asia/Kathmandu", 9, 0, "2024-04-07T00:00:00.000Z", "2024-04-07T03:15:00.000Z",
      ),
      (
        "Europe/London", 1, 30, "2024-03-31T00:00:00.000Z", "2024-04-07T00:30:00.000Z",
      ),
    ] {
    let calendar = @sources.Schedule(hour, minute, [7], name)
    let since = instant(date)
    let due = instant(expected)
    @expect.expect(calendar.next(since)).to_equal(Some(due))
    @expect.expect(calendar.latest(since, due).map(d => d.at_ms)).to_equal(
      Some(due.to_int64()),
    )
  }
}

///|
test "due time follows the durable checkpoint and clears on a gap or receipt" {
  let project = @app.ProjectId("urn:mc:proj:calendar")
  let run = @app.LiveRunId("regional")
  let recipient = @sources.Recipient("rule", "revision")
  let since = instant("2024-11-03T00:00:00.000Z")
  let schedule = @sources.Schedule(1, 30, [7], "America/Chicago")
  let sub = @sources.Subscription(
    project,
    run,
    Calendar(schedule),
    [recipient],
    since,
  )
  let initial = @sources.Checkpoint(sub).advance(sub, Tick, since)
  let restored = @sources.Checkpoint::restore(sub, initial.encode())
  let due = instant("2024-11-03T06:30:00.000Z")
  @expect.expect(restored.next_due(sub)).to_equal(Some(due))
  let crossing = restored.advance(sub, Tick, due)
  @expect.expect(crossing.next_due(sub)).to_equal(None)
  guard crossing.pending() is Some(batch) else {
    fail("missing calendar occurrence")
  }
  @expect.expect(crossing.ack(batch).next_due(sub)).to_equal(
    Some(instant("2024-11-10T07:30:00.000Z")),
  )
  let timer = @sources.Subscription(
    project,
    run,
    After(@sources.Delay(60000L)),
    [recipient],
    since,
  )
  let waiting = @sources.Checkpoint(timer).advance(
    timer,
    Condition(Holding),
    since,
  )
  @expect.expect(waiting.next_due(timer)).to_equal(
    Some(instant("2024-11-03T00:01:00.000Z")),
  )
  @expect.expect(waiting.next_due(sub)).to_equal(None)
  @expect.expect(
    waiting.advance(timer, Condition(Unknown), due).next_due(timer),
  ).to_equal(None)
}

///|
test "the first UTC day can recover the last Wednesday of 1969" {
  let schedule = @sources.Schedule(20, 0, [3], "America/Chicago")
  let start = @app.UnixMillis::zero()
  let due = @app.UnixMillis(7200000L)
  @expect.expect(schedule.next(start)).to_equal(Some(due))
  @expect.expect(schedule.latest(start, due).map(d => d.wall)).to_equal(
    Some("1969-12-31T20:00"),
  )
}
