// Property-based laws of the rules of a run (`moonrockz/mission-control-server/runs`)
// and of the replies of `list_runs` and `list_profiles`
// (`moonrockz/mission-control-contracts/app`), on all four targets.

///|
/// The health from the spec, written again from the requirements and not from
/// the code: the first that applies of `OffPlan`, `Stuck`, `Drifting` and
/// `Idle`, or `OnPlan`.
fn expected_health(facts : @runs.RunFacts) -> @app.RunHealth {
  let (commits, after, lines) = match facts.size {
    Some(size) =>
      (
        size.commits,
        size.commits_after_delivery,
        size.requirement_lines_after_delivery,
      )
    None => (0, 0, 0)
  }
  let ticked = facts.tasks
    .iter()
    .map(t => t.ticked)
    .fold(init=0, (a, b) => a + b)
  let total = facts.tasks.iter().map(t => t.total).fold(init=0, (a, b) => a + b)
  let on_base = facts.tasks
    .iter()
    .any(t => facts.base_changes.contains(t.change))
  let age = now_value - facts.last_commit_at.to_int64()
  let applies : Array[@app.RunHealth] = []
  if after > 5 || lines > 2000 {
    applies.push(OffPlan)
  }
  if total >= 1 && ticked == total && on_base {
    applies.push(Stuck)
  }
  if facts.pull_requests is Known(_) &&
    facts.pull_request is None &&
    (after >= 3 || lines >= 1000) {
    applies.push(Drifting)
  }
  if (commits == 0 && ticked == 0) || age > 3L * day {
    applies.push(Idle)
  }
  applies.get(0).unwrap_or(OnPlan)
}

///|
/// The kind from the spec, written again from the requirements.
fn expected_kind(subject : @runs.Subject) -> @app.RunKind {
  match subject {
    OnBase(_) => Change
    OnBranch(branch, changes) => {
      let name = branch.to_string()
      let applies : Array[@app.RunKind] = []
      if name.has_prefix("spike/") {
        applies.push(Spike)
      }
      if name.has_prefix("campaign/") || changes.length() >= 2 {
        applies.push(Campaign)
      }
      if changes.length() == 1 {
        applies.push(Change)
      }
      applies.get(0).unwrap_or(Branch)
    }
  }
}

///|
test "law: each run has exactly one health and one kind, the first that applies" {
  @expect.for_all(
    (seeds : Seeds) => {
      let (subject, facts) = run_input_of(Dice(seeds.a ^ seeds.b ^ seeds.c))
      let run = subject.run(facts, now=millis(now_value))
      @expect.expect_all(s => {
        s.expect(run.health, label="health").to_equal(expected_health(facts))
        s
        .expect(
          @app.run_healths.iter().filter(h => h == run.health).count(),
          label="one health",
        )
        .to_equal(1)
        s.expect(run.kind, label="kind").to_equal(expected_kind(subject))
        s
        .expect(run.health, label="same health two times")
        .to_equal(facts.health(now=millis(now_value)))
      })
    },
    count=400U,
    max_size=20U,
    seed=0x52554E01UL,
  )
}

///|
test "law: the size after the last delivery commit is never more than the whole size" {
  @expect.for_all(
    (seeds : Seeds) => {
      let commits = @runs.parse_log(log_of(Dice(seeds.a ^ seeds.b)))
      let size = @runs.size_of(commits[:])
      @expect.expect_all(s => {
        s
        .expect(size.commits_after_delivery <= size.commits, label="commits")
        .to_equal(true)
        s
        .expect(
          size.requirement_lines_after_delivery <= size.requirement_lines,
          label="requirement lines",
        )
        .to_equal(true)
        s.expect(size.commits, label="each commit").to_equal(commits.length())
        // The commits after delivery are the newest commits that deliver nothing.
        let after = size.commits_after_delivery
        s
        .expect(
          commits[:after].iter().all(commit => !commit.delivers()),
          label="no delivery after",
        )
        .to_equal(true)
        s
        .expect(
          after == commits.length() || commits[after].delivers(),
          label="the last delivery commit",
        )
        .to_equal(true)
      })
    },
    count=400U,
    max_size=20U,
    seed=0x52554E02UL,
  )
}

///|
test "law: a move of a file of code counts as delivery" {
  @expect.for_all(
    (seeds : Seeds) => {
      let dice = Dice(seeds.a ^ seeds.c)
      let from = dice.pick(code_pool)
      let to = "moved/\{dice.pick(code_pool)}"
      let lines = dice.roll(5000) + 1
      let requirements = dice.roll(4)
      let text = StringBuilder()
      text.write_string("\{@runs.commit_marker}\{"0".repeat(39)}9 9\n\n")
      text.write_string("0\t\{lines}\t\{from}\n\{lines}\t0\t\{to}\n")
      for i in 0..<requirements {
        text.write_string(
          "\{@runs.commit_marker}\{"0".repeat(39)}\{i} \{i}\n\n",
        )
        text.write_string(
          "\{dice.roll(300) + 1}\t0\topenspec/changes/\{dice.pick(change_pool)}/design.md\n",
        )
      }
      let commits = @runs.parse_log(text.to_string())
      let size = @runs.size_of(commits[:])
      @expect.expect_all(s => {
        s
        .expect(commits[0].delivers(), label="the move delivers")
        .to_equal(true)
        s.expect(size.delivery_lines, label="delivery lines").to_equal(lines)
        s.expect(size.commits_after_delivery, label="after").to_equal(0)
        s.expect(size.commits, label="commits").to_equal(requirements + 1)
      })
    },
    count=300U,
    max_size=20U,
    seed=0x52554E03UL,
  )
}

///|
test "law: an archive folder is never a change folder" {
  @expect.for_all(
    (seeds : Seeds) => {
      let dice = Dice(seeds.b ^ seeds.c)
      let folder = dice.pick([
        "2026-12-09-\{dice.pick(change_pool)}",
        dice.pick(change_pool),
        "archive",
      ])
      let path = "openspec/changes/archive/\{folder}/\{dice.pick(change_files)}"
      let text = "\{@runs.commit_marker}\{"0".repeat(40)} 1\n\n\{dice.roll(3000)}\t0\t\{path}\n"
      let commits = @runs.parse_log(text)
      let archive_refused = try {
        ignore(@app.ChangeName::ChangeName("archive"))
        false
      } catch {
        InvalidChangeName(rule=Reserved, ..) => true
        _ => false
      }
      @expect.expect_all(s => {
        s.expect(@runs.FileKind::of(path), label="kind").to_equal(Delivery)
        s.expect(@runs.change_of(path), label="change").to_equal(None)
        s.expect(@runs.changes_of(commits[:]), label="changes").to_equal([])
        s
        .expect(@runs.size_of(commits[:]).requirement_lines, label="lines")
        .to_equal(0)
        s.expect(archive_refused, label="archive name").to_equal(true)
      })
    },
    count=300U,
    max_size=20U,
    seed=0x52554E04UL,
  )
}

///|
test "law: a list_runs reply survives a JSON round trip, available and unavailable" {
  @expect.for_all(
    (seeds : Seeds) => {
      let reply = project_runs_of(Dice(seeds.a ^ seeds.b ^ seeds.c))
      let text = @json.to_json(reply).stringify()
      let read : @app.ProjectRuns = @json.from_json(@json.parse(text))
      @expect.expect(read, label=text).to_equal(reply)
      let tracked : @app.TrackedRuns = match reply {
        Available(report) => Available(report)
        Unavailable(why) => Unavailable(why)
      }
      let round_trip : @app.TrackedRuns = @json.from_json(
        @json.parse(tracked.to_json().stringify()),
      )
      @expect.expect(round_trip).to_equal(tracked)
    },
    count=300U,
    max_size=20U,
    seed=0x52554E05UL,
  )
}

///|
test "law: a JSON round trip covers both kinds of reply" {
  let kinds = []
  for i in 0..<200 {
    match project_runs_of(Dice(i.reinterpret_as_uint())) {
      Available(_) =>
        if !kinds.contains("available") {
          kinds.push("available")
        }
      Unavailable(_) =>
        if !kinds.contains("unavailable") {
          kinds.push("unavailable")
        }
    }
  }
  kinds.sort()
  @expect.expect(kinds).to_equal(["available", "unavailable"])
}

///|
fn sign(n : Int32) -> Int32 {
  if n < 0 {
    -1
  } else if n > 0 {
    1
  } else {
    0
  }
}

///|
test "law: Run::compare is a total order" {
  @expect.for_all(
    (seeds : Seeds) => {
      let a = run_of(Dice(seeds.a))
      let b = run_of(Dice(seeds.b))
      let c = run_of(Dice(seeds.c))
      let ab = a.compare(b)
      let bc = b.compare(c)
      let ac = a.compare(c)
      @expect.expect_all(s => {
        s.expect(a.compare(a), label="reflexive").to_equal(0)
        s.expect(sign(ab), label="antisymmetric").to_equal(-sign(b.compare(a)))
        s.expect(ab <= 0 || b.compare(a) <= 0, label="total").to_equal(true)
        s
        .expect(!(ab <= 0 && bc <= 0) || ac <= 0, label="transitive")
        .to_equal(true)
        s
        .expect(!(ab == 0 && bc == 0) || ac == 0, label="transitive ties")
        .to_equal(true)
      })
    },
    count=500U,
    max_size=20U,
    seed=0x52554E06UL,
  )
}

///|
test "law: Run::compare puts Off plan first" {
  @expect.for_all(
    (seeds : Seeds) => {
      let dice = Dice(seeds.a ^ seeds.b)
      let runs = []
      for _ in 0..<(dice.roll(8) + 2) {
        runs.push(run_of(dice))
      }
      runs.sort_by(@app.Run::compare)
      let first_other = runs
        .iter()
        .take_while(run => run.health is OffPlan)
        .count()
      @expect.expect_all(s => {
        s
        .expect(
          runs[first_other:].iter().all(run => !(run.health is OffPlan)),
          label="no Off plan after another health",
        )
        .to_equal(true)
        let ranks = runs.map(run => {
          @app.run_healths.iter().take_while(h => h != run.health).count()
        })
        s
        .expect(
          ranks.iter().zip(ranks.iter().drop(1)).all(p => p.0 <= p.1),
          label="health order",
        )
        .to_equal(true)
      })
    },
    count=300U,
    max_size=20U,
    seed=0x52554E07UL,
  )
}

///|
test "law: ParkedRun::compare is a total order with the newest first" {
  @expect.for_all(
    (seeds : Seeds) => {
      let a = parked_of(Dice(seeds.a), known=true)
      let b = parked_of(Dice(seeds.b), known=true)
      let c = parked_of(Dice(seeds.c), known=true)
      let ab = a.compare(b)
      let bc = b.compare(c)
      let ac = a.compare(c)
      @expect.expect_all(s => {
        s.expect(a.compare(a), label="reflexive").to_equal(0)
        s.expect(sign(ab), label="antisymmetric").to_equal(-sign(b.compare(a)))
        s
        .expect(!(ab <= 0 && bc <= 0) || ac <= 0, label="transitive")
        .to_equal(true)
        s
        .expect(
          a.last_commit_at <= b.last_commit_at || ab < 0,
          label="newest first",
        )
        .to_equal(true)
      })
    },
    count=500U,
    max_size=20U,
    seed=0x52554E0AUL,
  )
}

///|
test "law: a JSON round trip covers both parked reasons and both subjects" {
  let seen = []
  for i in 0..<200 {
    let run = parked_of(Dice(i.reinterpret_as_uint()), known=true)
    let reason = if run.reason is Merged(_) { "merged" } else { "idle" }
    let subject = if run.subject is Branch(_) { "branch" } else { "change" }
    let key = "\{reason} \{subject}"
    if !seen.contains(key) {
      seen.push(key)
    }
    let read : @app.ParkedRun = @json.from_json(
      @json.parse(@json.to_json(run).stringify()),
    )
    @expect.expect(read).to_equal(run)
  }
  seen.sort()
  @expect.expect(seen).to_equal(["idle branch", "idle change", "merged branch"])
}

///|
test "law: a branch is parked by a merge exactly when its pull request merged and none is open" {
  @expect.for_all(
    (seeds : Seeds) => {
      let dice = Dice(seeds.a ^ seeds.b)
      let known = dice.roll(2) == 0
      let state : @app.PullRequestState = if known {
        Known(GhCli)
      } else {
        Unknown("gh is missing")
      }
      let open = if dice.roll(2) == 0 {
        Some(@app.PullRequest::{
          number: @app.PullRequestNumber::PullRequestNumber(130),
          title: "Open",
          draft: false,
          url: "u",
          head_branch: @app.LineName::LineName("feat/a"),
        })
      } else {
        None
      }
      let merged = if dice.roll(2) == 0 {
        Some(@app.PullRequestNumber::PullRequestNumber(dice.roll(900) + 1))
      } else {
        None
      }
      let age = dice.roll(7).to_int64() * day + dice.roll(2).to_int64()
      let reason = @runs.parked_reason_of_branch(
        { state, open, merged, },
        last_commit_at=millis(now_value - age),
        now=millis(now_value),
      )
      let by_merge = known && open is None && merged is Some(_)
      @expect.expect_all(s => {
        s.expect(reason is Some(Merged(_)), label="merged").to_equal(by_merge)
        s
        .expect(reason is Some(Idle), label="idle")
        .to_equal(!by_merge && age > @app.idle_after_millis)
        if reason is Some(Merged(number)) {
          s.expect(Some(number), label="number").to_equal(merged)
        }
      })
    },
    count=500U,
    max_size=20U,
    seed=0x52554E0BUL,
  )
}

///|
test "law: a branch is never both a run and a parked run" {
  @expect.for_all(
    (seeds : Seeds) => {
      let dice = Dice(seeds.a ^ seeds.c)
      let names = branch_pool.iter().filter(_ => dice.roll(2) == 0).collect()
      let branches = names.mapi((i, name) => {
        let tip = @app.RevisionId::RevisionId(
          "\{i}".repeat(40)[0:40].to_owned(),
        )
        let tip : @core.BranchTip = {
          name: @app.LineName::LineName(name),
          tip,
          committed_at: millis(now_value - dice.roll(6).to_int64() * day),
        }
        tip
      })
      let merges = names
        .filter(_ => dice.roll(2) == 0)
        .map(name => {
          let merge : @core.MergedPullRequest = {
            merge: {
              number: @app.PullRequestNumber::PullRequestNumber(
                dice.roll(900) + 1,
              ),
              title: "Merged",
              url: "u",
              merged_at: millis(now_value - day),
            },
            head_branch: @app.LineName::LineName(name),
            cross_repository: dice.roll(4) == 0,
          }
          merge
        })
      let report : @core.GitHubReport = if dice.roll(3) == 0 {
        Unknown("gh is missing")
      } else {
        Known(adapter=GhCli, open=[], merges=ReadOnlyArray::from_array(merges))
      }
      let candidates : @core.RunCandidates = {
        branches: ReadOnlyArray::from_array(branches),
        parked: [],
        base_changes: [],
      }
      let split = candidates.park(report, now=millis(now_value))
      let active = split.branches.iter().map(b => b.name.to_string()).collect()
      let parked = split.parked
        .iter()
        .map(p => p.branch.name.to_string())
        .collect()
      let all = [..active, ..parked]
      all.sort()
      let expected = names.copy()
      expected.sort()
      @expect.expect_all(s => {
        s
        .expect(active.iter().any(name => parked.contains(name)), label="both")
        .to_equal(false)
        s.expect(all, label="each branch once").to_equal(expected)
      })
    },
    count=300U,
    max_size=20U,
    seed=0x52554E0CUL,
  )
}

///|
test "law: a list_profiles reply survives a JSON round trip" {
  @expect.for_all(
    (seeds : Seeds) => {
      let reply = profiles_of(Dice(seeds.a ^ seeds.b ^ seeds.c))
      let text = @json.to_json(reply).stringify()
      let read : @app.Profiles = @json.from_json(@json.parse(text))
      @expect.expect(read, label=text).to_equal(reply)
    },
    count=300U,
    max_size=20U,
    seed=0x52554E10UL,
  )
}

///|
test "law: the profiles round trip covers no profile and each source" {
  let seen = []
  for i in 0..<200 {
    let profiles = profiles_of(Dice(i.reinterpret_as_uint()))
    if profiles.profiles.is_empty() && !seen.contains("none") {
      seen.push("none")
    }
    for profile in profiles.profiles {
      let name = profile.id.kind().id_prefix()
      if !seen.contains(name) {
        seen.push(name)
      }
    }
  }
  @expect.expect_all(s => {
    for name in ["git", "github", "local", "none"] {
      s.expect(seen.contains(name), label=name).to_equal(true)
    }
  })
}
