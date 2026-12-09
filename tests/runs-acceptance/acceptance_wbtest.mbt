// The steps of moonspec are synchronous, and the steps of these scenarios
// run Git. The first pass records the action of each step. The test runs the
// actions of each scenario on a new repository, and the second pass reports
// each result through the step that produced it.

///|
priv enum Pass {
  Record(Array[Scenario])
  Report(Iter[Scenario])
}

///|
priv struct Scenario {
  name : String
  actions : Array[async (Repository) -> Unit]
  results : Array[Result[Unit, Error]]
}

///|
priv struct RunsWorld {
  pass : Pass
  mut scenario : Scenario?
  mut next_step : Int32
}

///|
fn RunsWorld::step(
  self : RunsWorld,
  action : async (Repository) -> Unit,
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
impl @moonspec.World for RunsWorld with fn configure(self, setup) {
  setup.before_test_case(ctx => {
    let name = ctx.scenario().scenario_name
    self.next_step = 0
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
  configure_steps(self, setup)
}

///|
async fn run_feature(file : String) -> Unit {
  let options = @moonspec.RunOptions::RunOptions([
    @moonspec.FeatureSource::File("runs-acceptance/features/\{file}"),
  ])
  let scenarios = []
  @moonspec.run_or_fail(
    () => { pass: Record(scenarios), scenario: None, next_step: 0, },
    options,
  )
  @expect.expect(scenarios.is_empty()).to_equal(false)
  for scenario in scenarios {
    @async.with_timeout(60_000, () => {
      with_repository(repository => {
        for action in scenario.actions {
          try action(repository) catch {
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
async test "runs of a project from a real Git repository" {
  run_feature("runs.feature")
}
