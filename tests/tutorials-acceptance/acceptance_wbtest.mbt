///|
let features : Array[String] = [
  "tutorials-acceptance/features/suite.feature", "tutorials-acceptance/features/tutorials.feature",
]

///|
fn options() -> @moonspec.RunOptions {
  @moonspec.RunOptions::RunOptions(
    features.map(f => @moonspec.FeatureSource::File(f)),
  )
}

///|
async test "tutorial scenarios" {
  let suite = Suite::of_env()
  // Pass 1 records the steps; the async test runs them; pass 2 reports the results.
  phase.val = Record
  @moonspec.run_or_fail(() => TutorialWorld::TutorialWorld(), options())
  assert_true(plans.length() > 0)
  run_plans(suite)
  phase.val = Report
  @moonspec.run_or_fail(() => TutorialWorld::TutorialWorld(), options())
  assert_eq(next_plan.val, plans.length())
}
