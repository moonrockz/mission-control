// Valid fixture: informational telemetry, lower bounds, polling deadlines, and generous deadlock guards.
fn example_valid(elapsed : Int64, start : Int64, end : Int64) -> Unit {
  println("elapsed=\{elapsed} ms")
  // assert_true(elapsed < 500L) in a comment is ignored.
  assert_true(elapsed >= 0L)
  assert_true(elapsed < 30_000L)
  assert_true(@async.now() - start >= 300L)
  assert_true(@async.now() - start < 30_000L)
  guard @async.now() < end else { fail("deadline") }
}
