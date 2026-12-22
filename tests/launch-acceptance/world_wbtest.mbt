///|
/// The phase of a run of the scenarios. The steps of Moonspec run synchronously, and
/// processes and requests are async. So the suite runs the scenarios two times: the
/// first pass records an async action for each step, the async test runs the actions,
/// and the second pass gives the result of each action to its step.
priv enum Phase {
  Record(Array[Plan])
  Report(Array[Plan], Ref[Int32])
}

///|
/// The actions of one scenario and their results. A scenario stops at its first failure,
/// so there can be fewer results than actions.
priv struct Plan {
  name : String
  actions : Array[async (Place) -> Unit]
  results : Array[Result[Unit, String]]
}

///|
/// How many scenarios run at the same time.
let parallel_scenarios : Int32 = 4

///|
/// Async feature groups overlap in one test process. They share these slots.
/// Each group keeps its own plans, results and scenario folders.
let scenario_slots : @semaphore.Semaphore = @semaphore.Semaphore(
  parallel_scenarios,
)

///|
/// The limit of one scenario, in milliseconds. It ends a scenario that hangs, and it
/// measures no speed: each command and each wait has its own shorter limit. The longest
/// scenario runs about 35 commands, which took 85 seconds with the Wasm command on a
/// Windows runner.
let scenario_limit : Int32 = 180_000

///|
/// The scenario state. The state of the actions is in `Place`.
struct LaunchWorld {
  phase : Phase
  mut plan : Plan?
  mut next_step : Int32
}

///|
fn LaunchWorld::LaunchWorld(phase : Phase) -> LaunchWorld {
  { phase, plan: None, next_step: 0, }
}

///|
/// Takes the plan of the scenario: a new one in the first pass, and the next one in the
/// second pass.
fn LaunchWorld::begin(self : LaunchWorld, name : String) -> Unit raise {
  let plan = match self.phase {
    Record(plans) => {
      let plan = { name, actions: [], results: [], }
      plans.push(plan)
      plan
    }
    Report(plans, next_plan) => {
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
fn LaunchWorld::step(
  self : LaunchWorld,
  action : async (Place) -> Unit,
) -> Unit raise {
  guard self.plan is Some(plan) else { fail("the scenario did not begin") }
  match self.phase {
    Record(_) => plan.actions.push(action)
    Report(_, _) => {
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
/// Runs the actions of a scenario in an empty folder.
async fn Plan::run(self : Plan, programs : Programs) -> Unit {
  let transcript = []
  let failure : String? = try
    with_place(programs, transcript, async fn(place) {
      @async.with_timeout(scenario_limit, () => {
        for action in self.actions {
          action(place)
          self.results.push(Ok(()))
        }
      })
    })
  catch {
    error => Some("\{error}")
  } noraise {
    _ => None
  }
  if failure is Some(text) {
    // A server that did not stop is a failure of the last step.
    if self.results.length() == self.actions.length() {
      ignore(self.results.pop())
    }
    self.results.push(Err([text, ..transcript].join("\n")))
  }
}

///|
/// Run one group of launch scenarios. Each slot covers setup through cleanup.
async fn[T] run_scenario_group(
  scenarios : Array[T],
  run : async (T) -> Unit,
) -> Unit {
  ignore(
    @async.all(
      scenarios.map(scenario => {
        () => {
          scenario_slots.acquire()
          defer scenario_slots.release()
          run(scenario)
        }
      }),
    ),
  )
}

///|
async test "overlapping feature groups share the launch scenario limit" {
  let mut active = 0
  let mut peak = 0
  let mut finished = 0
  let scenario : async (Unit) -> Unit = _ => {
    active += 1
    peak = peak.max(active)
    @async.pause()
    active -= 1
    finished += 1
  }
  let group : async () -> Unit = () => {
    run_scenario_group(Array::make(parallel_scenarios, ()), scenario)
  }
  ignore(@async.all([group, group]))
  @expect.expect(peak <= parallel_scenarios).to_equal(true)
  @expect.expect(finished).to_equal(2 * parallel_scenarios)
}

///|
/// Runs each recorded scenario, and prints the complete time and the slowest ones.
async fn run_plans(programs : Programs, plans : Array[Plan]) -> Unit {
  let times = []
  let start = @async.now()
  run_scenario_group(plans, plan => {
    let start = @async.now()
    plan.run(programs)
    times.push((@async.now() - start, plan.name))
  })
  times.sort_by((a, b) => b.0.compare(a.0))
  println("\{plans.length()} scenarios in \{@async.now() - start} ms")
  for time in times[:times.length().min(5)] {
    println("  \{time.0} ms  \{time.1}")
  }
}

///|
impl @moonspec.World for LaunchWorld with fn configure(self, setup) {
  setup.before_test_case(ctx => {
    let scenario = ctx.scenario()
    self.begin("\{scenario.feature_name}: \{scenario.scenario_name}")
  })
  configure_steps(self, setup)
}
