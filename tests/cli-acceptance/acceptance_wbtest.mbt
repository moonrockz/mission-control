///|
let features : Array[String] = [
  "cli-acceptance/features/triggers.feature", "cli-acceptance/features/validate.feature",
  "cli-acceptance/features/configuration.feature", "cli-acceptance/features/jsonl-output.feature",
  "cli-acceptance/features/rules.feature", "cli-acceptance/features/workspace-sources.feature",
  "cli-acceptance/features/extension-classifiers.feature", "cli-acceptance/features/extension-checks.feature",
  "cli-acceptance/features/run-list.feature", "cli-acceptance/features/product-list.feature",
  "cli-acceptance/features/workflow.feature", "cli-acceptance/features/intent.feature",
  "cli-acceptance/features/windows.feature",
]

///|
fn options() -> @moonspec.RunOptions {
  @moonspec.RunOptions::RunOptions(
    features.map(f => @moonspec.FeatureSource::File(f)),
  )
}

///|
async test "CLI acceptance scenarios" {
  // Pass 1 records the commands; the async test runs them; pass 2 checks.
  phase.val = Record
  @moonspec.run_or_fail(() => CliWorld::CliWorld(), options())
  assert_true(recorded.length() > 0)
  run_recorded()
  phase.val = Check
  @moonspec.run_or_fail(() => CliWorld::CliWorld(), options())
}
