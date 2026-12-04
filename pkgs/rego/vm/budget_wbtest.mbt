///|
fn largest_budget(steps : Int32) -> StepCounter {
  { steps, limit: 2147483647, }
}

///|
test "the largest step budget stops an evaluation" {
  let counter = largest_budget(2147483646)
  counter.tick()
  assert_eq(counter.remaining(), 0)
  for _ in 0..<2 {
    let stopped = try {
      counter.tick()
      false
    } catch {
      BudgetExceeded(limit=2147483647) => true
      _ => false
    }
    assert_true(stopped)
  }
}

///|
test "a charge above the largest step budget keeps the budget exhausted" {
  let counter = largest_budget(2147483640)
  let stopped = try {
    counter.charge(100)
    false
  } catch {
    BudgetExceeded(..) => true
    _ => false
  }
  assert_true(stopped)
  assert_eq(counter.remaining(), 0)
}
