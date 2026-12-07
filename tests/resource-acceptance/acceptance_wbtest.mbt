///|
/// Moonspec steps are synchronous. Record the steps, run them against the
/// server, and report each result through the step that produced it.
priv enum Pass {
  Record(Array[Scenario])
  Report(Iter[Scenario])
}

///|
priv struct Scenario {
  name : String
  actions : Array[async (Workspace) -> Unit]
  results : Array[Result[Unit, Error]]
}

///|
priv struct CommentsWorld {
  pass : Pass
  mut scenario : Scenario?
  mut next_step : Int32
}

///|
fn CommentsWorld::step(
  self : CommentsWorld,
  action : async (Workspace) -> Unit,
) -> Unit raise {
  guard self.scenario is Some(scenario) else { fail("No scenario began") }
  match self.pass {
    Record(_) => scenario.actions.push(action)
    Report(_) => {
      guard scenario.results.get(self.next_step) is Some(result) else {
        fail("The step did not run")
      }
      self.next_step += 1
      if result is Err(error) {
        raise error
      }
    }
  }
}

///|
impl @moonspec.World for CommentsWorld with fn configure(self, setup) {
  setup.before_test_case(ctx => {
    let name = ctx.scenario().scenario_name
    self.scenario = Some(
      match self.pass {
        Record(scenarios) => {
          let scenario = { name, actions: [], results: [], }
          scenarios.push(scenario)
          scenario
        }
        Report(scenarios) => {
          guard scenarios.next() is Some(scenario) else {
            fail("No result for \{name}")
          }
          @expect.expect(scenario.name).to_equal(name)
          scenario
        }
      },
    )
  })
  configure_comments_steps(self, setup)
  configure_git_steps(self, setup)
  configure_conversion_steps(self, setup)
}

///|
async fn run_feature(file : String) -> Unit {
  let options = @moonspec.RunOptions::RunOptions([
    @moonspec.FeatureSource::File("resource-acceptance/features/\{file}"),
  ])
  let scenarios = []
  @moonspec.run_or_fail(
    () => { pass: Record(scenarios), scenario: None, next_step: 0, },
    options,
  )
  @expect.expect(scenarios.is_empty()).to_equal(false)
  for scenario in scenarios {
    @async.with_timeout(30_000, () => {
      with_workspace(workspace => {
        for action in scenario.actions {
          try action(workspace) catch {
            error => {
              scenario.results.push(Err(error))
              break
            }
          } noraise {
            _ => scenario.results.push(Ok(()))
          }
        }
      })
    })
  }
  let results = scenarios.iter()
  @moonspec.run_or_fail(
    () => { pass: Report(results), scenario: None, next_step: 0, },
    options,
  )
  @expect.expect(results.next() is None).to_equal(true)
}

///|
async test "workspace comments acceptance scenarios" {
  run_feature("workspace_comments.feature")
}

///|
async test "workspace comments Git union merge" {
  run_feature("git_merge.feature")
}

///|
async test "conversion of a v0.9.0 notes log" {
  run_feature("notes_conversion.feature")
}
