// Defect fixture: tight @async.now() - start upper-bound assertions.
fn example_now_diff_defect(start : Int64) -> Unit {
  assert_true(@async.now() - start < 3000L)
  // Generous deadlock guard is allowed:
  assert_true(@async.now() - start < 30_000L)
  assert_true(@async.now() - start <= 5000L)
}
