// The steps of `features/runs.feature`.

///|
fn configure_steps(world : RunsWorld, setup : @moonspec.Setup) -> Unit {
  setup.given1("a repository with a commit on {string}", (branch : String) => {
    world.step(repository => repository.init(branch))
  })
  setup.given0("a folder that is not a Git repository", () => {
    // The background made a repository. Its folder stays, with no `.git`.
    world.step(repository => {
      @server.remove_tree(repository.root.join_tree(@app.TreePath(".git")))
    })
  })
  setup.given1("the remote default branch is {string}", (remote : String) => {
    world.step(repository => {
      guard remote.strip_prefix("origin/") is Some(name) else {
        fail("not a branch of origin: \{remote}")
      }
      ignore(
        repository.git([
          "update-ref",
          "refs/remotes/\{remote}",
          "refs/heads/\{name}",
        ]),
      )
      ignore(
        repository.git([
          "symbolic-ref",
          "refs/remotes/origin/HEAD",
          "refs/remotes/\{remote}",
        ]),
      )
    })
  })
  setup.given2("the repository setting {string} is {string}", (
    name : String,
    value : String,
  ) => world.step(repository => ignore(repository.git(["config", name, value]))))
  setup.given3("branch {string} adds {int} lines to {string}", (
    branch : String,
    count : Int32,
    path : String,
  ) => {
    world.step(repository => {
      repository.switch_to(branch)
      repository.commit_lines(path, count)
      ignore(repository.git(["switch", "--quiet", repository.base_branch]))
    })
  })
  setup.given2("the base adds {int} lines to {string}", (
    count : Int32,
    path : String,
  ) => world.step(repository => repository.commit_lines(path, count)))
  setup.given3("an orphan branch {string} adds {int} lines to {string}", (
    branch : String,
    count : Int32,
    path : String,
  ) => {
    world.step(repository => {
      ignore(repository.git(["switch", "--quiet", "--orphan", branch]))
      repository.commit_lines(path, count)
      ignore(repository.git(["switch", "--quiet", repository.base_branch]))
    })
  })
  setup.given2("the remote branch {string} has one more commit than {string}", (
    remote : String,
    branch : String,
  ) => {
    world.step(repository => {
      ignore(repository.git(["switch", "--quiet", "--create", "later", branch]))
      repository.commit_lines("src/later.mbt", 3)
      ignore(repository.git(["update-ref", "refs/remotes/\{remote}", "HEAD"]))
      ignore(repository.git(["switch", "--quiet", repository.base_branch]))
      ignore(repository.git(["branch", "--quiet", "-D", "later"]))
    })
  })
  setup.given3(
    "the base has the tasks of {string} with {int} ticked and {int} open tasks",
    (change : String, ticked : Int32, open : Int32) => {
      world.step(repository => {
        let path = "openspec/changes/\{change}/tasks.md"
        let file = repository.root.join_tree(@app.TreePath(path))
        guard file.parent() is Some(parent) else { fail("no folder") }
        @fs.mkdir(parent.to_string(), recursive=true, allow_exist=true)
        let text = StringBuilder()
        text.write_string("# Tasks\n\n")
        for i in 0..<ticked {
          text.write_string("- [x] \{i} done\n")
        }
        for i in 0..<open {
          text.write_string("- [ ] \{i} open\n")
        }
        @fs.write_file(
          file.to_string(),
          text.to_string(),
          create_mode=CreateOrTruncate,
        )
        ignore(repository.git(["add", "--", path]))
        ignore(repository.git(["commit", "--quiet", "--message", "Add tasks"]))
        repository.clock += 60L
      })
    },
  )
  setup.given3("branch {string} moves {string} to {string}", (
    branch : String,
    from : String,
    to : String,
  ) => {
    world.step(repository => {
      repository.switch_to(branch)
      let target = repository.root.join_tree(@app.TreePath(to))
      guard target.parent() is Some(parent) else { fail("no folder") }
      @fs.mkdir(parent.to_string(), recursive=true, allow_exist=true)
      ignore(repository.git(["mv", "--", from, to]))
      ignore(repository.git(["commit", "--quiet", "--message", "Archive"]))
      repository.clock += 60L
      ignore(repository.git(["switch", "--quiet", repository.base_branch]))
    })
  })
  setup.given3("{string} moves to the tip of {string} at the time {int}", (
    remote : String,
    branch : String,
    seconds : Int32,
  ) => {
    world.step(repository => {
      repository.clock = seconds.to_int64()
      ignore(
        repository.git([
          "update-ref",
          "refs/remotes/\{remote}",
          "refs/heads/\{branch}",
        ]),
      )
    })
  })
  setup.given1(
    "{int} branches each add a file, and each third branch adds a change",
    (count : Int32) => {
      world.step(repository => {
        for i in 0..<count {
          repository.switch_to("feat/branch-\{i}")
          let path = if i % 3 == 0 {
            "openspec/changes/add-change-\{i}/tasks.md"
          } else {
            "src/file-\{i}.mbt"
          }
          repository.commit_lines(path, 10)
        }
        ignore(repository.git(["switch", "--quiet", repository.base_branch]))
      })
    },
  )
  setup.when0("the server lists the runs", () => {
    world.step(repository => repository.list_runs())
  })
  setup.then1("the reply names {string} as the base", (base : String) => {
    world.step(repository => {
      @expect.expect(repository.report().base.to_string()).to_equal(base)
    })
  })
  setup.then1("the base time comes from the reflog at the time {int}", (
    seconds : Int32,
  ) => {
    world.step(repository => {
      let report = repository.report()
      @expect.expect_all(s => {
        s.expect(report.base_time_source).to_equal(Reflog)
        s
        .expect(report.base_updated_at.to_int64())
        .to_equal(seconds.to_int64() * 1000L)
      })
    })
  })
  setup.then2("the reply has a run {string} of the kind {string}", (
    name : String,
    kind : String,
  ) => {
    world.step(repository => {
      @expect.expect(repository.run_named(name).kind.to_json()).to_equal(
        Json::string(kind),
      )
    })
  })
  setup.then1("the reply has no run {string}", (name : String) => {
    world.step(repository => {
      let found = repository.report().runs
        .iter()
        .any(run => run.name.to_string() == name)
      @expect.expect(found).to_equal(false)
    })
  })
  setup.then1("the reply has {int} runs", (count : Int32) => {
    world.step(repository => {
      @expect.expect(repository.report().runs.length()).to_equal(count)
    })
  })
  setup.then1("the run {string} has no branch", (name : String) => {
    world.step(repository => {
      @expect.expect(repository.run_named(name).branch is None).to_equal(true)
    })
  })
  setup.then4(
    "the run {string} has {int} commits, {int} requirement lines and {int} delivery lines",
    (name : String, commits : Int32, requirement : Int32, delivery : Int32) => {
      world.step(repository => {
        guard repository.run_named(name).size is Some(size) else {
          fail("the run \"\{name}\" has no size")
        }
        @expect.expect_all(s => {
          s.expect(size.commits).to_equal(commits)
          s.expect(size.requirement_lines).to_equal(requirement)
          s.expect(size.delivery_lines).to_equal(delivery)
        })
      })
    },
  )
  setup.then3(
    "the run {string} has {int} commits and {int} requirement lines after its last delivery commit",
    (name : String, commits : Int32, requirement : Int32) => {
      world.step(repository => {
        guard repository.run_named(name).size is Some(size) else {
          fail("the run \"\{name}\" has no size")
        }
        @expect.expect_all(s => {
          s.expect(size.commits_after_delivery).to_equal(commits)
          s.expect(size.requirement_lines_after_delivery).to_equal(requirement)
        })
      })
    },
  )
  setup.then4("the run {string} has {int} of {int} tasks of {string}", (
    name : String,
    ticked : Int32,
    total : Int32,
    change : String,
  ) => {
    world.step(repository => {
      let tasks = repository.run_named(name).changes
        .iter()
        .find_first(tasks => tasks.change.to_string() == change)
      guard tasks is Some(tasks) else {
        fail("the run \"\{name}\" has no tasks of \"\{change}\"")
      }
      @expect.expect((tasks.ticked, tasks.total)).to_equal((ticked, total))
    })
  })
  setup.then2("the run {string} names the changes {string}", (
    name : String,
    changes : String,
  ) => {
    world.step(repository => {
      let names = repository.run_named(name).changes
        .iter()
        .map(tasks => tasks.change.to_string())
        .collect()
      @expect.expect(names.join(",")).to_equal(changes)
    })
  })
  setup.given2(
    "the pull request #{int} with the head {string} merged on GitHub",
    (number : Int32, head : String) => {
      world.step(repository => {
        repository.merged.push({
          merge: {
            number: @app.PullRequestNumber::PullRequestNumber(number),
            title: "Squash of \{head}",
            url: "https://github.com/o/r/pull/\{number}",
            merged_at: @app.UnixMillis::UnixMillis(repository.clock * 1000L),
          },
          head_branch: @app.LineName::LineName(head),
          cross_repository: false,
        })
      })
    },
  )
  setup.given1("{int} days pass", (days : Int32) => {
    world.step(repository => repository.clock += days.to_int64() * 24L * 3600L)
  })
  setup.then2("the reply has a parked run {string} with the reason {string}", (
    name : String,
    reason : String,
  ) => {
    world.step(repository => {
      let parked = repository.parked_named(name)
      let text = match parked.reason {
        Merged(number) => "merged #\{number.to_int()}"
        Idle => "idle"
      }
      @expect.expect(text).to_equal(reason)
    })
  })
  setup.then1("the reply has {int} parked runs", (count : Int32) => {
    world.step(repository => {
      @expect.expect(repository.report().parked.length()).to_equal(count)
    })
  })
  setup.then0("the pull request state is Unknown", () => {
    world.step(repository => {
      @expect.expect(repository.report().pull_requests is Unknown(_)).to_equal(
        true,
      )
    })
  })
  setup.then1("the reply is unavailable with a reason that has {string}", (
    text : String,
  ) => {
    world.step(repository => {
      guard repository.reply is Some(Unavailable(reason)) else {
        fail("the reply is not unavailable")
      }
      @expect.expect(reason.contains(text)).to_equal(true)
    })
  })
  setup.then0(
    "the references and the settings of the repository are the same as before the call",
    () => {
      world.step(repository => {
        @expect.expect(repository.state()).to_equal(repository.state_before)
      })
    },
  )
  setup.then1("the reply came in less than {int} milliseconds on Linux", (
    limit : Int32,
  ) => {
    world.step(repository => {
      let elapsed = repository.elapsed
      let system = match @server.machine_platform() {
        Linux => "Linux"
        MacOs => "macOS"
        Windows => "Windows"
      }
      println("list_runs with 60 branches: \{elapsed} ms on \{system}")
      // CI measures the limit on Linux. The time on another system is a
      // record, not a check (task 3.6).
      if @server.machine_platform() is Linux {
        @expect.expect(elapsed < limit.to_int64()).to_equal(true)
      }
    })
  })
}
