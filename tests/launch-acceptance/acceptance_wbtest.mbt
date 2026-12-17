///|
let features : Array[String] = [
  "launch-acceptance/features/instances.feature", "launch-acceptance/features/server.feature",
  "launch-acceptance/features/dry.feature", "launch-acceptance/features/access.feature",
  "launch-acceptance/features/projects.feature", "launch-acceptance/features/launch.feature",
  "launch-acceptance/features/project_commands.feature", "launch-acceptance/features/workspace_commands.feature",
  "launch-acceptance/features/logging.feature", "launch-acceptance/features/agents.feature",
  "launch-acceptance/features/extensions.feature", "launch-acceptance/features/analysis_workers.feature",
  "launch-acceptance/features/kb_paths.feature", "launch-acceptance/features/dictionary_commands.feature",
  "launch-acceptance/features/tool_commands.feature",
]

///|
fn options(inputs : Array[String]) -> @moonspec.RunOptions {
  let options = @moonspec.RunOptions::RunOptions(
    inputs.map(f => @moonspec.FeatureSource::File(f)),
  )
  // Windows has no file modes, no signals and no `script`. Only the native form of the
  // command has an extension host, so some scenarios are for one form. Moonspec reads a
  // tag as an identifier, so a tag has no hyphen.
  options.skip_tags([
    if @async.platform is Windows {
      "@unix"
    } else {
      "@windows"
    },
    if command_is_wasm() {
      "@native_form"
    } else {
      "@wasm_form"
    },
  ])
  options
}

///|
/// True when the command of this run is the wasm form, which `moonrun` runs.
fn command_is_wasm() -> Bool {
  @env.get_env_var("MISSION_CONTROL_TEST_CLI") is Some(path) &&
  path.has_suffix(".wasm")
}

///|
async test "launch acceptance scenarios" {
  run_launch_features(features)
}

///|
async test "repository setup launch scenarios" {
  run_launch_features(["launch-acceptance/features/repository_setup.feature"])
}

///|
async test "personal Account launch scenario" {
  run_launch_features(["launch-acceptance/features/account.feature"])
}

///|
async test "improvement workbench launch scenario" {
  run_launch_features(["launch-acceptance/features/improvements.feature"])
}

///|
async test "trigger budget launch scenario" {
  let inputs = ["launch-acceptance/features/trigger_budget.feature"]
  if budget_browser() is Some(_) {
    inputs.push("launch-acceptance/features/trigger_browser.feature")
  }
  run_launch_features(inputs)
}

///|
async fn run_launch_features(inputs : Array[String]) -> Unit {
  // Async tests can overlap. Each feature group owns both passes of its plans.
  let plans = []
  let next_plan = Ref(0)
  let programs = Programs::of_env()
  // Pass 1 records the steps; the async test runs them; pass 2 reports the results.
  @moonspec.run_or_fail(
    () => LaunchWorld::LaunchWorld(Record(plans)),
    options(inputs),
  )
  assert_true(plans.length() > 0)
  run_plans(programs, plans)
  @moonspec.run_or_fail(
    () => LaunchWorld::LaunchWorld(Report(plans, next_plan)),
    options(inputs),
  )
  assert_eq(next_plan.val, plans.length())
}

///|
async test "Project association launch scenarios" {
  run_launch_features([
    "launch-acceptance/features/project_associations.feature",
  ])
}
