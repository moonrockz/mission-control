// The table from the answer of a probe to the expectation of a check. The
// page uses this table in one browser on one system at a time, and these
// tests use each row on each machine.

///|
fn expectation_of(probe : MethodProbe) -> Expectation {
  probe.expectation(missing="skipped: missing", loses="skipped: loses")
}

///|
test "a method that works must pass its check" {
  assert_true(expectation_of(Works) is MustPass)
}

///|
test "a method that the browser cannot do must be a reported write, with the skip of its fault" {
  assert_true(expectation_of(Missing) is MustReport("skipped: missing"))
  assert_true(expectation_of(LosesContent) is MustReport("skipped: loses"))
}

///|
test "a probe with no answer is not a skip" {
  assert_true(
    expectation_of(Unknown("the probe worker did not start"))
    is NoAnswer("the probe worker did not start"),
  )
}

///|
test "automatic selection has the expectation of the worker only when createWritable() is missing" {
  let auto = (probe : MethodProbe) => {
    auto_expectation(
      probe,
      MustReport("skipped: writable"),
      MustReport("skipped: worker"),
    )
  }
  assert_true(auto(Missing) is MustReport("skipped: worker"))
  for probe in [MethodProbe::LosesContent, Works, Unknown("no answer")] {
    assert_true(auto(probe) is MustReport("skipped: writable"))
  }
}
