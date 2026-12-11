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

///|
async test "batched list_runs handles merge commits, UTF-8/CRLF tasks, detached HEAD, and linked worktrees" {
  with_repository(repository => {
    repository.init("main")
    // Commit 1 on main (also point origin/main and origin/HEAD here later).
    repository.commit_lines("src/base.mbt", 2)
    // Create branch `feat/mixed` with a normal commit and a UTF-8 change with CRLF tasks.md.
    repository.switch_to("feat/mixed")
    let tasks_path = "openspec/changes/add-café/tasks.md"
    let tasks_file = repository.root.join_tree(@app.TreePath(tasks_path))
    guard tasks_file.parent() is Some(parent) else { fail("no parent") }
    @fs.mkdir(parent.to_string(), recursive=true, allow_exist=true)
    @fs.write_file(
      tasks_file.to_string(),
      "- [x] done café\r\n- [ ] open\r\n",
      create_mode=CreateOrTruncate,
    )
    ignore(repository.git(["add", "--", tasks_path]))
    ignore(repository.git(["commit", "--quiet", "--message", "Add utf8 tasks"]))
    repository.clock += 60L
    // Advance main, then merge main into `feat/mixed` (creating a merge commit on top).
    ignore(repository.git(["switch", "--quiet", "main"]))
    repository.commit_lines("src/main-next.mbt", 3)
    // Branch `sync/merge-only` has ONLY a merge commit after main.
    ignore(
      repository.git([
        "switch", "--quiet", "--create", "sync/merge-only", "main~1",
      ]),
    )
    ignore(
      repository.git([
        "merge", "--quiet", "--no-ff", "--no-edit", "main", "-m", "Merge main",
      ]),
    )
    repository.clock += 60L
    // Merge main into `feat/mixed` as well.
    ignore(repository.git(["switch", "--quiet", "feat/mixed"]))
    ignore(
      repository.git([
        "merge", "--quiet", "--no-ff", "--no-edit", "main", "-m", "Sync main",
      ]),
    )
    repository.clock += 60L
    // Set origin/main and origin/HEAD to main.
    ignore(
      repository.git([
        "update-ref", "refs/remotes/origin/main", "refs/heads/main",
      ]),
    )
    ignore(
      repository.git([
        "symbolic-ref", "refs/remotes/origin/HEAD", "refs/remotes/origin/main",
      ]),
    )
    // Detach HEAD on the main worktree.
    ignore(repository.git(["switch", "--quiet", "--detach", "main"]))
    // Add a linked worktree alongside `repo` inside the same temporary parent folder.
    guard repository.root.parent() is Some(parent_folder) else {
      fail("no parent folder")
    }
    let linked = parent_folder.join_tree(@app.TreePath("linked-wt"))
    ignore(
      repository.git([
        "worktree",
        "add",
        "--quiet",
        "--detach",
        linked.to_string(),
        "feat/mixed",
      ]),
    )
    // Derive runs from BOTH the detached main worktree and the linked worktree.
    repository.list_runs()
    let main_report = repository.report()
    let now = @app.UnixMillis::UnixMillis((repository.clock + 3600L) * 1000L)
    let linked_reply = @async.with_task_group(reads => {
      let machine = @server.RealMachine(reads, tool_env=repository.env)
      @server.derive_runs(
        machine,
        linked,
        pull_requests=() => Unknown("gh not used"),
        now~,
      )
    })
    guard linked_reply is Available(linked_report) else {
      fail("linked worktree reply unavailable")
    }
    @expect.expect_all(s => {
      // `sync/merge-only` is excluded; only `add-café` (`feat/mixed`) appears.
      s.expect(main_report.runs.length()).to_equal(1)
      s.expect(main_report.runs[0].name.to_string()).to_equal("add-café")
      s.expect(main_report.runs[0].changes.length()).to_equal(1)
      s.expect(main_report.runs[0].changes[0].ticked).to_equal(1)
      s.expect(main_report.runs[0].changes[0].total).to_equal(2)
      s.expect(main_report.runs[0].size.map(sz => sz.commits)).to_equal(Some(1))
      // Linked worktree produces the exact same runs report.
      s.expect(linked_report.runs).to_equal(main_report.runs)
      s.expect(linked_report.parked).to_equal(main_report.parked)
      s.expect(linked_report.base).to_equal(main_report.base)
    })
  })
}
