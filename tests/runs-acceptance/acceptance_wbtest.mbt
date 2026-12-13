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
    let selected = @app.LineName("feat/mixed")
    let revision = @app.RevisionId(
      repository.git(["rev-parse", "refs/heads/feat/mixed"]).trim().to_owned(),
    )
    let tracked = @async.with_task_group(reads => {
      let machine = @server.RealMachine(reads, tool_env=repository.env)
      @server.derive_runs(
        machine,
        linked,
        pull_requests=() => Unknown("gh not used"),
        now~,
        tips=[(selected, revision)],
      )
    })
    guard tracked is Available(scoped) else {
      fail("tracked worktree reply unavailable")
    }
    assert_eq(scoped.runs, main_report.runs)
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

///|
async test "equal-timestamp merge ties match per-branch git log regardless of other branches" {
  // Regression for Codex review finding on batched rev-list tie breaking:
  // A (requirements) and B (delivery code) share `main` and the exact same
  // committer timestamp. M merges A (first parent) then B (second parent).
  // Another branch Z descends from B with a later timestamp so the batched
  // rev-list visits B before A. `list_runs` for M must still match per-branch
  // `git log --date-order --no-merges main..M` (`commits_after_delivery == 1`).
  with_repository(repository => {
    repository.init("main")
    repository.commit_lines("README.md", 1)
    let shared_time = repository.clock + 60L
    // Branch M starts at A (requirement commit at shared_time).
    ignore(repository.git(["switch", "--quiet", "--create", "feat/merged"]))
    repository.clock = shared_time
    repository.commit_lines("openspec/changes/add-tie/proposal.md", 10)
    // Branch Z starts from main at B (delivery commit at the EXACT same shared_time).
    ignore(
      repository.git(["switch", "--quiet", "--create", "feat/other", "main"]),
    )
    repository.clock = shared_time
    repository.commit_lines("src/deliver.mbt", 5)
    let rev_b = repository.git(["rev-parse", "HEAD"]).trim().to_owned()
    // Advance Z on top of B with a later timestamp.
    repository.clock = shared_time + 120L
    repository.commit_lines("src/other-later.mbt", 2)
    // On M, merge B (second parent) into A (first parent) at shared_time + 60.
    ignore(repository.git(["switch", "--quiet", "feat/merged"]))
    repository.clock = shared_time + 60L
    let merge_env = repository.env.copy()
    let merge_date = "\{repository.clock} +0000"
    merge_env["GIT_AUTHOR_DATE"] = merge_date
    merge_env["GIT_COMMITTER_DATE"] = merge_date
    let (merge_code, _, merge_err) = @process.collect_output(
      "git",
      ["merge", "--quiet", "--no-ff", "--no-edit", rev_b, "-m", "Merge B"],
      cwd=repository.root.to_string(),
      extra_env=merge_env,
      inherit_env=false,
    )
    assert_eq(merge_code, 0, msg=merge_err.text())

    // Compute ground-truth size from per-branch `git log --date-order --no-merges`.
    let base_rev = @app.RevisionId::RevisionId(
      repository.git(["rev-parse", "main"]).trim().to_owned(),
    )
    let m_rev = @app.RevisionId::RevisionId(
      repository.git(["rev-parse", "feat/merged"]).trim().to_owned(),
    )
    let per_branch_log = repository.git(@runs.log_arguments(base_rev, m_rev))
    let expected_commits = @runs.parse_log(per_branch_log)
    let expected_size = @runs.size_of(expected_commits[:])

    // Derive runs via the batched pipeline with both M and Z present.
    repository.list_runs()
    let report = repository.report()
    let m_run = report.runs
      .iter()
      .find_first(r => r.branch.map(b => b.to_string()) == Some("feat/merged"))
    guard m_run is Some(run) else { fail("expected feat/merged run in report") }
    @expect.expect_all(s => {
      s.expect(expected_size.commits_after_delivery).to_equal(1)
      s.expect(run.size).to_equal(Some(expected_size))
    })
  })
}
