///|
test "a project waits for less than 1 minute" {
  let asked = 1_000_000L
  let waiting = @core.WaitingProject::WaitingProject(
    project_id(2),
    time_of(asked),
  )
  for
    row in [
      (asked, true),
      (asked + 59_999, true),
      (asked + 60_000, false),
      // The clock went back.
      (asked - 59_999, true),
      (asked - 60_000, false),
    ] {
    let (now, waits) = row
    assert_eq(
      waiting.take(time_of(now)).0,
      if waits {
        Some(project_id(2))
      } else {
        None
      },
      msg="\{now}",
    )
  }
}

///|
test "a project is taken one time" {
  let now = time_of(1_000)
  let waiting = @core.WaitingProject::WaitingProject(project_id(2), now)
  let (first, rest) = waiting.take(now)
  assert_eq(first, Some(project_id(2)))
  assert_eq(rest, @core.WaitingProject::none())
  assert_eq(rest.take(now), (None, @core.WaitingProject::none()))
}

///|
test "a project that waited too long does not come back with the clock" {
  let waiting = @core.WaitingProject::WaitingProject(
    project_id(2),
    time_of(1_000),
  )
  let (_, rest) = waiting.take(time_of(1_000_000))
  assert_eq(rest.take(time_of(1_000)).0, None)
}
