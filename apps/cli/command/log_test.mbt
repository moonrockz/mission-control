///|
/// The log of a test.
priv struct FakeLog {
  memory : @logging.MemoryLogger
  plans : Array[@command.LogPlan]
}

///|
/// Runs a command of the desktop app with a log that ends like this.
async fn FakeProvider::run_with_log(
  self : FakeProvider,
  args : Array[String],
  end : @command.LogEnd,
  settings~ : String = "",
) -> (FakeLog, @command.Outcome) {
  let fake : FakeLog = { memory: @logging.MemoryLogger::new(), plans: [], }
  let outcome = @command.execute(["desktop", ..args], {
    ..ana_host(settings),
    desktop_app: (_, _) => self,
    log: (plan, work) => {
      fake.plans.push(plan)
      (work(fake.memory), end)
    },
  })
  (fake, outcome)
}

///|
fn FakeLog::lines(self : FakeLog) -> Array[String] {
  self.memory.events().map(event => event.to_line())
}

///|
let logs : @core.FolderPath = @core.FolderPath("/data/logs", Linux) catch {
  _ => panic()
}

///|
async test "the log has the steps of an installation" {
  let (log, outcome) = provider(apps=Map([(name, Some("0.6.0"))])).run_with_log(
    ["update"],
    InLogFolder(logs),
  )
  assert_eq(log.plans, [{ file: Information, terminal: None, }])
  assert_eq(log.lines(), [
    "[INF] mission-control \{own} runs 'desktop update' for the instance \{name}",
    "[INF] The source of the app is \{@desktop.ReleaseSite::GitHub.to_string()}",
    "[INF] Mission Control 0.6.0 is there, with the program /apps/\{name}",
    "[INF] Updated Mission Control from 0.6.0 to 0.7.0 for the instance \{name}.",
  ])
  assert_eq(outcome.exit.to_int(), 0)
  // A person needs the log only after a failure.
  assert_false(stderr(outcome).any(line => line.contains("/data/logs")))
}

///|
async test "a failure is in the log, and the command gives the folder of the log" {
  let failing = provider(refusal=FromSource(NotReceived("no network")))
  let (log, outcome) = failing.run_with_log(
    ["install", "--format", "jsonl"],
    InLogFolder(logs),
  )
  assert_eq(log.lines().last(), Some("[ERR] no network"))
  assert_eq(stderr(outcome), [
    "mission-control: no network", "The log is in /data/logs",
  ])
  assert_eq(stdout(outcome).length(), 1)
  assert_eq(outcome.exit.to_int(), 1)
  // A folder without a step is no help.
  let (_, outcome) = failing.run_with_log(["install"], NoSteps)
  assert_eq(stderr(outcome), ["mission-control: no network"])
}

///|
async test "a log that cannot be written is a warning" {
  let (_, outcome) = provider().run_with_log(
    ["install"],
    NotComplete(
      "The log in /data/logs does not have all steps. The disk is full.",
    ),
  )
  assert_eq(
    stderr(outcome).last(),
    Some(
      "Warning: The log in /data/logs does not have all steps. The disk is full.",
    ),
  )
  assert_eq(outcome.exit.to_int(), 0)
}

///|
async test "the setting and --verbose give the levels of the log" {
  let settings = "logging: { level: error }\n"
  for
    args in [
      ["install", "--verbose"],
      ["update", "--verbose"],
      ["install", "--from", "/release", "--verbose"],
    ] {
    let (log, _) = provider().run_with_log(args, NoSteps, settings~)
    assert_eq(log.plans, [{ file: Error, terminal: Some(Debug), }])
  }
}

///|
async test "a wrong level stops each installation before its first step" {
  for args in [["install"], ["update"], ["install", "--from", "/release"]] {
    let fake = provider()
    let (log, outcome) = fake.run_with_log(
      args,
      NoSteps,
      settings="logging: { level: loud }\n",
    )
    assert_eq(stderr(outcome), [
      "mission-control: `logging.level` has a wrong value. It must be trace, debug, information, warning, error or critical. (\{user_file})",
    ])
    assert_eq(outcome.exit.to_int(), 1)
    assert_eq((log.plans, fake.calls), ([], []))
  }
}
