// Defect fixture: tight elapsed / elapsed_ms upper-bound assertions.
fn example_elapsed_defect(elapsed : Int64, elapsed_ms : Int64, limit : Int32) -> Unit {
  @expect.expect(elapsed < limit.to_int64()).to_equal(true)
  // Informational logging stays allowed:
  println("elapsed=\{elapsed}")
  // Tight literal bound is also flagged:
  assert_true(elapsed_ms < 1000L)
}
