///|
/// The phase of a run of the scenarios. The steps of Moonspec run synchronously, and the
/// commands of a tutorial are async. So the suite runs the scenarios two times: the first
/// pass records an async action for each step, the async test runs the actions, and the
/// second pass gives the result of each action to its step.
priv enum Phase {
  Record
  Report
}

///|
let phase : Ref[Phase] = Ref(Record)

///|
/// The actions of one scenario and their results. A scenario stops at its first failure,
/// so there can be fewer results than actions.
priv struct Plan {
  name : String
  actions : Array[async (Place) -> Unit]
  results : Array[Result[Unit, String]]
}

///|
/// The plans in the order of the scenarios.
let plans : Array[Plan] = []

///|
/// The number of plans that the second pass used.
let next_plan : Ref[Int32] = Ref(0)

///|
/// How many scenarios run at the same time.
let parallel_scenarios : Int32 = 4

///|
/// The scenario state. The state of the actions is in `Place`.
struct TutorialWorld {
  mut plan : Plan?
  mut next_step : Int32
}

///|
fn TutorialWorld::TutorialWorld() -> TutorialWorld {
  { plan: None, next_step: 0, }
}

///|
/// Takes the plan of the scenario: a new one in the first pass, and the next one in the
/// second pass.
fn TutorialWorld::begin(self : TutorialWorld, name : String) -> Unit raise {
  let plan = match phase.val {
    Record => {
      let plan = { name, actions: [], results: [], }
      plans.push(plan)
      plan
    }
    Report => {
      let plan = plans[next_plan.val]
      assert_eq(plan.name, name)
      next_plan.val += 1
      plan
    }
  }
  self.plan = Some(plan)
}

///|
/// Does a step: records its action, or gives the result of the action.
fn TutorialWorld::step(
  self : TutorialWorld,
  action : async (Place) -> Unit,
) -> Unit raise {
  guard self.plan is Some(plan) else { fail("the scenario did not begin") }
  match phase.val {
    Record => plan.actions.push(action)
    Report => {
      guard plan.results.get(self.next_step) is Some(result) else {
        fail("the step did not run")
      }
      self.next_step += 1
      if result is Err(text) {
        fail(text)
      }
    }
  }
}

///|
/// Runs the actions of a scenario in order. A scenario stops at its first failure.
async fn Plan::run(self : Plan, suite : Suite) -> Unit {
  let place = Place::Place(suite)
  for action in self.actions {
    let result : Result[Unit, String] = try action(place) catch {
      error => Err("\{error}")
    } noraise {
      _ => Ok(())
    }
    self.results.push(result)
    if result is Err(_) {
      break
    }
  }
}

///|
/// Runs each recorded scenario.
async fn run_plans(suite : Suite) -> Unit {
  let start = @async.now()
  let next = Ref(0)
  // Each worker takes the next plan until none is left.
  ignore(
    @async.all(
      Array::makei(parallel_scenarios, _ => {
        async fn() {
          while next.val < plans.length() {
            let plan = plans[next.val]
            next.val += 1
            plan.run(suite)
          }
        }
      }),
    ),
  )
  println("\{plans.length()} scenarios in \{@async.now() - start} ms")
}

///|
impl @moonspec.World for TutorialWorld with fn configure(self, setup) {
  setup.before_test_case(ctx => {
    let scenario = ctx.scenario()
    self.begin("\{scenario.feature_name}: \{scenario.scenario_name}")
  })
  configure_steps(self, setup)
}
