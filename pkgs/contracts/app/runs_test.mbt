// Tests of the reply types of `list_runs`: the rules of each smart
// constructor, the JSON form, and the order of runs.

///|
fn change_rule(text : String) -> @app.ChangeNameRule? {
  try @app.ChangeName::ChangeName(text) catch {
    InvalidChangeName(rule~, ..) => Some(rule)
  } noraise {
    _ => None
  }
}

///|
test "change names: each rule with its boundaries" {
  assert_eq(change_rule("add-x"), None)
  assert_eq(change_rule("a"), None)
  assert_eq(change_rule("a".repeat(255)), None)
  assert_eq(change_rule("café"), None)
  assert_eq(change_rule("archived"), None)
  assert_eq(change_rule(""), Some(Empty))
  assert_eq(change_rule("a".repeat(256)), Some(TooLong))
  for text in ["a b", "a/b", "a\\b", "a\tb", "a\u{7f}"] {
    assert_eq(change_rule(text), Some(Character), msg=text)
  }
  for text in [".", "..", "archive"] {
    assert_eq(change_rule(text), Some(Reserved), msg=text)
  }
}

///|
test "names are in code-point order" {
  let names = ["b", "ab", "a", "\u{1F600}", "\u{FFFF}"].map(text => {
    @app.ChangeName::ChangeName(text)
  })
  names.sort()
  assert_eq(names.map(name => name.to_string()), [
    "a", "ab", "b", "\u{FFFF}", "\u{1F600}",
  ])
  assert_true(@app.RunName::RunName("ab") < @app.RunName::RunName("b"))
}

///|
test "run names have the rules of a line name" {
  assert_eq(@app.RunName::RunName("feat/a").to_string(), "feat/a")
  for text in ["", "a b", "a".repeat(256)] {
    let refused = try @app.RunName::RunName(text) catch {
      InvalidRunName(..) => true
    } noraise {
      _ => false
    }
    assert_true(refused, msg=text)
  }
  assert_eq(
    @app.RunName::of_change(@app.ChangeName::ChangeName("add-x")).to_string(),
    "add-x",
  )
}

///|
test "pull request numbers start at 1" {
  assert_eq(@app.PullRequestNumber::PullRequestNumber(1).to_int(), 1)
  let refused = try @app.PullRequestNumber::PullRequestNumber(0) catch {
    BelowOne(value) => Some(value)
  } noraise {
    _ => None
  }
  assert_eq(refused, Some(0))
}

///|
test "change tasks: 0 <= ticked <= total" {
  let name = @app.ChangeName::ChangeName("add-x")
  let ok = @app.ChangeTasks::ChangeTasks(name, ticked=2, total=2)
  assert_eq((ok.ticked, ok.total), (2, 2))
  let none = @app.ChangeTasks::no_file(name)
  assert_eq((none.ticked, none.total), (0, 0))
  for counts in [(-1, 0), (3, 2), (0, -1)] {
    let refused = try
      @app.ChangeTasks::ChangeTasks(name, ticked=counts.0, total=counts.1)
    catch {
      InvalidChangeTasks(..) => true
    } noraise {
      _ => false
    }
    assert_true(refused, msg="\{counts.0} of \{counts.1}")
  }
}

///|
fn size_error(
  commits : Int32,
  requirement_lines : Int32,
  delivery_lines : Int32,
  commits_after_delivery : Int32,
  requirement_lines_after_delivery : Int32,
) -> @app.RunSizeError? {
  try
    @app.RunSize::RunSize(
      commits~,
      requirement_lines~,
      delivery_lines~,
      commits_after_delivery~,
      requirement_lines_after_delivery~,
    )
  catch {
    error => Some(error)
  } noraise {
    _ => None
  }
}

///|
test "run sizes: each rule with its boundaries" {
  assert_eq(size_error(0, 0, 0, 0, 0), None)
  assert_eq(size_error(3, 300, 40, 2, 300), None)
  assert_eq(size_error(3, 300, 40, 3, 300), None)
  assert_eq(
    size_error(-1, 0, 0, 0, 0),
    Some(BelowZero(field=Commits, value=-1)),
  )
  assert_eq(
    size_error(1, 0, -1, 0, 0),
    Some(BelowZero(field=DeliveryLines, value=-1)),
  )
  assert_eq(
    size_error(3, 300, 40, 4, 300),
    Some(AfterDeliveryAboveWhole(field=CommitsAfterDelivery, after=4, whole=3)),
  )
  assert_eq(
    size_error(3, 300, 40, 2, 301),
    Some(
      AfterDeliveryAboveWhole(
        field=RequirementLinesAfterDelivery,
        after=301,
        whole=300,
      ),
    ),
  )
  assert_eq(size_error(0, 0, 1, 0, 0), Some(LinesWithoutCommits(field=Commits)))
  assert_eq(
    size_error(2, 10, 0, 0, 10),
    Some(LinesWithoutCommits(field=CommitsAfterDelivery)),
  )
}

///|
fn sample_size() -> @app.RunSize raise {
  @app.RunSize::RunSize(
    commits=3,
    requirement_lines=300,
    delivery_lines=40,
    commits_after_delivery=2,
    requirement_lines_after_delivery=300,
  )
}

///|
fn sample_pull_request(head : String) -> @app.PullRequest raise {
  {
    number: @app.PullRequestNumber::PullRequestNumber(121),
    title: "Release v0.13.0",
    draft: false,
    url: "https://github.com/o/r/pull/121",
    head_branch: @app.LineName::LineName(head),
  }
}

///|
fn sample_run(
  name : String,
  health : @app.RunHealth,
  last_commit_at : Int64,
) -> @app.Run raise {
  @app.Run::Run(
    name=@app.RunName::RunName(name),
    kind=Branch,
    branch=Some(@app.LineName::LineName(name)),
    changes=[],
    size=Some(sample_size()),
    last_commit_at=@app.UnixMillis::UnixMillis(last_commit_at),
    pull_request=None,
    health~,
  )
}

///|
fn run_rule(
  branch : String?,
  kind : @app.RunKind,
  changes : Int32,
  size : Bool,
  pull_request : String?,
) -> @app.RunRule? raise {
  let name = @app.ChangeName::ChangeName("add-x")
  let tasks = Array::makei(changes, _ => @app.ChangeTasks::no_file(name))
  let branch = branch.map(text => @app.LineName::LineName(text))
  let size = if size { Some(sample_size()) } else { None }
  let pull_request = match pull_request {
    Some(head) => Some(sample_pull_request(head))
    None => None
  }
  let run_name = @app.RunName::RunName("add-x")
  try
    @app.Run::Run(
      name=run_name,
      kind~,
      branch~,
      changes=ReadOnlyArray::from_array(tasks),
      size~,
      last_commit_at=@app.UnixMillis::zero(),
      pull_request~,
      health=OnPlan,
    )
  catch {
    InvalidRun(rule~, ..) => Some(rule)
  } noraise {
    _ => None
  }
}

///|
test "runs: each rule of a run" {
  assert_eq(run_rule(None, Change, 1, false, None), None)
  assert_eq(run_rule(None, Branch, 1, false, None), Some(NoBranchNotChange))
  assert_eq(run_rule(None, Change, 0, false, None), Some(NoBranchChanges))
  assert_eq(run_rule(None, Change, 2, false, None), Some(NoBranchChanges))
  assert_eq(
    run_rule(None, Change, 1, true, None),
    Some(NoBranchWithBranchFacts),
  )
  assert_eq(
    run_rule(None, Change, 1, false, Some("feat/a")),
    Some(NoBranchWithBranchFacts),
  )
  assert_eq(run_rule(Some("feat/a"), Branch, 0, true, Some("feat/a")), None)
  assert_eq(
    run_rule(Some("feat/a"), Branch, 0, false, None),
    Some(BranchWithoutSize),
  )
  assert_eq(
    run_rule(Some("feat/a"), Branch, 0, true, Some("feat/b")),
    Some(PullRequestOfOtherBranch),
  )
}

///|
test "order of runs: health first" {
  let today = sample_run("feat/b", OnPlan, 1796839893000L)
  let last_week = sample_run("feat/a", OffPlan, 1796839893000L - 604800000L)
  assert_true(today.compare(last_week) > 0)
  assert_true(last_week.compare(today) < 0)
  let order = @app.run_healths.iter().collect()
  assert_eq(order, [OffPlan, Stuck, Drifting, OnPlan, Idle])
}

///|
test "order of runs: same health and time" {
  let a = sample_run("feat/a", OnPlan, 1000L)
  let b = sample_run("feat/b", OnPlan, 1000L)
  let newer = sample_run("feat/c", OnPlan, 2000L)
  assert_true(a.compare(b) < 0)
  assert_true(b.compare(a) > 0)
  assert_eq(a.compare(a), 0)
  assert_true(newer.compare(a) < 0)
}

///|
test "a report keeps its runs in order and refuses pull requests when unknown" {
  let base = @app.LineName::LineName("origin/main")
  let on_plan = sample_run("feat/a", OnPlan, 1000L)
  let off_plan = sample_run("feat/b", OffPlan, 1000L)
  let report = @app.RunsReport::RunsReport(
    base~,
    base_updated_at=@app.UnixMillis::zero(),
    base_time_source=Reflog,
    pull_requests=Unknown("gh is missing"),
    open_pull_requests=[],
    runs=[on_plan, off_plan],
    parked=[],
    recent_merges=[],
  )
  assert_eq(report.runs.iter().collect(), [off_plan, on_plan])
  let open = sample_pull_request("feat/z")
  let refused = try
    @app.RunsReport::RunsReport(
      base~,
      base_updated_at=@app.UnixMillis::zero(),
      base_time_source=Reflog,
      pull_requests=Unknown("gh is missing"),
      open_pull_requests=[open],
      runs=[],
      parked=[],
      recent_merges=[],
    )
  catch {
    PullRequestsWhileUnknown => true
  } noraise {
    _ => false
  }
  assert_true(refused)
}

///|
test "the JSON form of a runs reply" {
  let change = @app.ChangeName::ChangeName("add-x")
  let run = @app.Run::Run(
    name=@app.RunName::of_change(change),
    kind=Change,
    branch=None,
    changes=[@app.ChangeTasks::ChangeTasks(change, ticked=1, total=2)],
    size=None,
    last_commit_at=@app.UnixMillis::UnixMillis(5L),
    pull_request=None,
    health=Idle,
  )
  let reply = @app.ProjectRuns::Available(
    @app.RunsReport::RunsReport(
      base=@app.LineName::LineName("main"),
      base_updated_at=@app.UnixMillis::UnixMillis(7L),
      base_time_source=TipCommit,
      pull_requests=Known(GhCli),
      open_pull_requests=[],
      runs=[run],
      parked=[
        @app.ParkedRun::ParkedRun(
          subject=Branch(@app.LineName::LineName("feat/old")),
          last_commit_at=@app.UnixMillis::UnixMillis(3L),
          reason=Merged(@app.PullRequestNumber::PullRequestNumber(96)),
        ),
        @app.ParkedRun::ParkedRun(
          subject=BaseChange(@app.ChangeName::ChangeName("add-y")),
          last_commit_at=@app.UnixMillis::UnixMillis(4L),
          reason=Idle,
        ),
      ],
      recent_merges=[
        {
          number: @app.PullRequestNumber::PullRequestNumber(112),
          title: "Fix",
          url: "u",
          merged_at: @app.UnixMillis::UnixMillis(9L),
        },
      ],
    ),
  )
  let text = @json.to_json(reply).stringify()
  let read : @app.ProjectRuns = @json.from_json(@json.parse(text))
  assert_eq(read, reply)
  assert_true(text.contains("\"Available\":{"))
  assert_true(text.contains("\"pull_requests\":{\"Known\":\"GhCli\"}"))
  assert_true(text.contains("\"base_time_source\":\"TipCommit\""))
  assert_true(text.contains("\"health\":\"Idle\""))
  assert_true(text.contains("\"kind\":\"Change\""))
  assert_false(run.to_json().stringify().contains("\"branch\""))
  assert_true(text.contains("\"merged_at\":\"9\""))
  assert_true(
    text.contains(
      "\"parked\":[{\"last_commit_at\":\"4\",\"reason\":\"Idle\",\"change\":\"add-y\"}",
    ),
  )
  assert_true(
    text.contains("\"reason\":{\"Merged\":96},\"branch\":\"feat/old\""),
  )
  let unavailable = @app.ProjectRuns::Unavailable("not a Git repository")
  assert_eq(
    @json.to_json(unavailable).stringify(),
    "{\"Unavailable\":\"not a Git repository\"}",
  )
}

///|
test "the JSON decode refuses values that break a rule" {
  for
    text in [
      "{\"Unavailable\":1}", "{\"Gone\":\"x\"}", "{\"Available\":{},\"Unavailable\":\"x\"}",
      "\"Available\"",
    ] {
    assert_true(refuses(text, (_ : @app.ProjectRuns) => ()), msg=text)
  }
  for
    text in [
      "{\"change\":\"archive\",\"ticked\":0,\"total\":0}", "{\"change\":\"a\",\"ticked\":2,\"total\":1}",
    ] {
    assert_true(refuses(text, (_ : @app.ChangeTasks) => ()), msg=text)
  }
  assert_true(refuses("\"Healthy\"", (_ : @app.RunHealth) => ()))
  assert_true(refuses("\"Feature\"", (_ : @app.RunKind) => ()))
  assert_true(refuses("0", (_ : @app.PullRequestNumber) => ()))
  assert_true(
    refuses(
      "{\"commits\":1,\"requirement_lines\":0,\"delivery_lines\":0,\"commits_after_delivery\":2,\"requirement_lines_after_delivery\":0}",
      (_ : @app.RunSize) => (),
    ),
  )
}

///|
fn sample_parked(name : String, last_commit_at : Int64) -> @app.ParkedRun raise {
  @app.ParkedRun::ParkedRun(
    subject=Branch(@app.LineName::LineName(name)),
    last_commit_at=@app.UnixMillis::UnixMillis(last_commit_at),
    reason=Idle,
  )
}

///|
test "order of parked runs: newest first, then by name" {
  let last_month = sample_parked("feat/a", 1000L)
  let last_week = sample_parked("feat/z", 2000L)
  let same_time = sample_parked("feat/b", 1000L)
  assert_true(last_week.compare(last_month) < 0)
  assert_true(last_month.compare(same_time) < 0)
  assert_eq(last_month.compare(last_month), 0)
  let report = @app.RunsReport::RunsReport(
    base=@app.LineName::LineName("main"),
    base_updated_at=@app.UnixMillis::zero(),
    base_time_source=Reflog,
    pull_requests=Known(GhCli),
    open_pull_requests=[],
    runs=[],
    parked=[same_time, last_month, last_week],
    recent_merges=[],
  )
  assert_eq(report.parked.iter().collect(), [last_week, last_month, same_time])
}

///|
test "a parked change on the base cannot have the reason Merged" {
  let change = @app.ChangeName::ChangeName("add-x")
  let number = @app.PullRequestNumber::PullRequestNumber(5)
  let refused = try
    @app.ParkedRun::ParkedRun(
      subject=BaseChange(change),
      last_commit_at=@app.UnixMillis::zero(),
      reason=Merged(number),
    )
  catch {
    MergedWithoutBranch(_) => true
  } noraise {
    _ => false
  }
  assert_true(refused)
  let text = "{\"change\":\"add-x\",\"last_commit_at\":\"1\",\"reason\":{\"Merged\":5}}"
  let json = @json.parse(text)
  let decoded : @app.ParkedRun? = Some(@json.from_json(json)) catch {
    _ => None
  }
  assert_true(decoded is None)
}

///|
test "a report with unknown pull requests refuses a run parked by a merge" {
  let merged = @app.ParkedRun::ParkedRun(
    subject=Branch(@app.LineName::LineName("feat/old")),
    last_commit_at=@app.UnixMillis::zero(),
    reason=Merged(@app.PullRequestNumber::PullRequestNumber(96)),
  )
  let base = @app.LineName::LineName("main")
  let refused = try
    @app.RunsReport::RunsReport(
      base~,
      base_updated_at=@app.UnixMillis::zero(),
      base_time_source=Reflog,
      pull_requests=Unknown("gh is missing"),
      open_pull_requests=[],
      runs=[],
      parked=[merged],
      recent_merges=[],
    )
  catch {
    PullRequestsWhileUnknown => true
  } noraise {
    _ => false
  }
  assert_true(refused)
}
