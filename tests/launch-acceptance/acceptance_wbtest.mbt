///|
let features : Array[String] = [
  "launch-acceptance/features/instances.feature", "launch-acceptance/features/server.feature",
  "launch-acceptance/features/access.feature", "launch-acceptance/features/projects.feature",
  "launch-acceptance/features/launch.feature", "launch-acceptance/features/project_commands.feature",
  "launch-acceptance/features/workspace_commands.feature", "launch-acceptance/features/logging.feature",
  "launch-acceptance/features/agents.feature", "launch-acceptance/features/extensions.feature",
]

///|
fn options() -> @moonspec.RunOptions {
  let options = @moonspec.RunOptions::RunOptions(
    features.map(f => @moonspec.FeatureSource::File(f)),
  )
  // Windows has no file modes, no signals and no `script`.
  options.skip_tags([
    if @async.platform is Windows {
      "@unix"
    } else {
      "@windows"
    },
  ])
  options
}

///|
async test "launch acceptance scenarios" {
  let programs = Programs::of_env()
  // Pass 1 records the steps; the async test runs them; pass 2 reports the results.
  phase.val = Record
  @moonspec.run_or_fail(() => LaunchWorld::LaunchWorld(), options())
  assert_true(plans.length() > 0)
  run_plans(programs)
  phase.val = Report
  @moonspec.run_or_fail(() => LaunchWorld::LaunchWorld(), options())
  assert_eq(next_plan.val, plans.length())
}
