///|
test "a duration has 0 to 65535 milliseconds" {
  assert_eq(Duration(0).millis(), 0)
  assert_eq(Duration(65535).millis(), 65535)
  assert_eq(Duration(1500).after(1000L), 2500L)
}

///|
test "the time to an end is not negative and not too long" {
  let cases : Array[(Int64, Int64, Int32)] = [
    (1000L, 1000L, 0),
    (1001L, 1000L, 0),
    (1000L, 1001L, 1),
    (1000L, 66535L, 65535),
    (1000L, 66536L, 65535),
    (0L, 9223372036854775807L, 65535),
    (1000L, 0L, 0),
  ]
  for item in cases {
    let (now, end, millis) = item
    assert_eq(Duration::between(now, end).millis(), millis)
  }
}

///|
test "a duration as a text" {
  assert_eq(Duration(10_000).to_text(), "10 seconds")
  assert_eq(Duration(300).to_text(), "0.3 seconds")
}
