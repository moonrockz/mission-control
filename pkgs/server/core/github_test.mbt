// Tests of the port `GitHubSource` and its adapter `GhCliSource`: the rules
// of "Pull requests of a run", "Open pull requests of a project" and "Recent
// merges" on a fake source, and the parse of the JSON of `gh` with a fake
// machine.

///|
/// A GitHub source with fixed answers.
priv struct FakeGitHub {
  open : Result[ReadOnlyArray[@core.OpenPullRequest], @core.GitHubFailure]
  merges : Result[ReadOnlyArray[@core.MergedPullRequest], @core.GitHubFailure]
  login : Result[@core.GitHubLogin, @core.GitHubFailure]
}

///|
impl @core.GitHubSource for FakeGitHub with fn adapter(_) {
  GhCli
}

///|
impl @core.GitHubSource for FakeGitHub with fn open_pull_requests(self, _) {
  Done(self.open)
}

///|
impl @core.GitHubSource for FakeGitHub with fn merged_pull_requests(self, _) {
  Done(self.merges)
}

///|
impl @core.GitHubSource for FakeGitHub with fn active_login(self, _) {
  Done(self.login)
}

///|
let hour : Int64 = 60L * 60L * 1000L

///|
fn open_pr(
  number : Int32,
  head : String,
  cross_repository~ : Bool = false,
) -> @core.OpenPullRequest raise {
  {
    pull_request: {
      number: @app.PullRequestNumber::PullRequestNumber(number),
      title: "Pull request \{number}",
      draft: false,
      url: "https://github.com/o/r/pull/\{number}",
      head_branch: @app.LineName::LineName(head),
    },
    cross_repository,
  }
}

///|
fn merge(
  number : Int32,
  merged_at : Int64,
  head~ : String = "feat/merged-\{number}",
  cross_repository~ : Bool = false,
) -> @core.MergedPullRequest raise {
  {
    merge: {
      number: @app.PullRequestNumber::PullRequestNumber(number),
      title: "Merge \{number}",
      url: "https://github.com/o/r/pull/\{number}",
      merged_at: @app.UnixMillis::UnixMillis(merged_at),
    },
    head_branch: @app.LineName::LineName(head),
    cross_repository,
  }
}

///|
fn fake_source(
  open : Array[@core.OpenPullRequest],
  merges~ : Array[@core.MergedPullRequest] = [],
) -> FakeGitHub {
  {
    open: Ok(ReadOnlyArray::from_array(open)),
    merges: Ok(ReadOnlyArray::from_array(merges)),
    login: Err(NoLogin),
  }
}

///|
fn report_from(source : &@core.GitHubSource) -> @core.GitHubReport raise {
  FakeGit::FakeGit().run(
    @core.pull_request_report(
      source,
      @core.FolderPath::FolderPath("/repo", Linux),
    ),
  )
}

///|
/// A fake Git with one branch run for each name.
fn git_with_branches(names : Array[String]) -> FakeGit {
  let git = FakeGit()
  let lines = StringBuilder()
  for i, name in names {
    let tip = sha(('1'.to_int() + i).unsafe_to_char())
    lines.write_string(
      branch_line("refs/heads/\{name}", tip, base_seconds + 5L),
    )
    git.logs[tip] = commit_text(tip, base_seconds + 5L, "src/\{i}.mbt", 3)
  }
  git.branches = lines.to_string()
  git
}

///|
test "Pull requests of a run: an open pull request attaches to the run of its head branch" {
  let report = report_from(fake_source([open_pr(121, "release/v0.13.0")]))
  let runs = report_of(
    git_with_branches(["release/v0.13.0"]).reply(pull_requests=report),
  )
  let run = run_named(runs, "release/v0.13.0").unwrap()
  assert_eq(run.pull_request.map(pr => pr.number.to_int()), Some(121))
  assert_eq(run.pull_request.map(pr => pr.title), Some("Pull request 121"))
  assert_eq(runs.pull_requests, Known(GhCli))
}

///|
test "Pull requests of a run: a pull request from a fork does not attach" {
  let report = report_from(
    fake_source([open_pr(7, "fix/typo", cross_repository=true)]),
  )
  let runs = report_of(
    git_with_branches(["fix/typo"]).reply(pull_requests=report),
  )
  assert_eq(run_named(runs, "fix/typo").unwrap().pull_request, None)
  // The project still lists the pull request.
  assert_eq(runs.open_pull_requests.length(), 1)
}

///|
test "Pull requests of a run: with no gh the runs come from Git with the state Unknown" {
  let source : FakeGitHub = {
    open: Err(NotInstalled),
    merges: Ok([]),
    login: Err(NotInstalled),
  }
  let report = report_from(source)
  assert_eq(report, Unknown("gh is not installed"))
  let runs = report_of(
    git_with_branches(["feat/a"]).reply(pull_requests=report),
  )
  assert_eq(runs.runs.length(), 1)
  assert_eq(runs.pull_requests, Unknown("gh is not installed"))
  assert_eq(runs.open_pull_requests.length(), 0)
}

///|
test "Pull requests of a run: a failure of the merged read makes the state Unknown" {
  let source : FakeGitHub = {
    open: Ok([]),
    merges: Err(Failed("HTTP 502")),
    login: Err(NoLogin),
  }
  assert_eq(report_from(source), Unknown("gh failed: HTTP 502"))
}

///|
test "Open pull requests of a project: a pull request of a branch that is not fetched" {
  let report = report_from(
    fake_source([open_pr(130, "feat/remote-only"), open_pr(131, "feat/a")]),
  )
  let runs = report_of(
    git_with_branches(["feat/a"]).reply(pull_requests=report),
  )
  assert_eq(
    runs.open_pull_requests.iter().map(pr => pr.number.to_int()).collect(),
    [130, 131],
  )
  assert_false(
    runs.runs
    .iter()
    .any(run => run.pull_request.map(pr => pr.number.to_int()) == Some(130)),
  )
}

///|
test "Recent merges: a merge of 30 hours ago is not listed, a merge of 3 hours ago is" {
  let report = report_from(
    fake_source([], merges=[
      merge(105, now_millis - 30L * hour),
      merge(112, now_millis - 3L * hour),
    ]),
  )
  let runs = report_of(git_with_branches([]).reply(pull_requests=report))
  assert_eq(runs.recent_merges.iter().map(m => m.number.to_int()).collect(), [
    112,
  ])
  assert_eq(runs.recent_merges[0].title, "Merge 112")
  assert_eq(runs.recent_merges[0].merged_at.to_int64(), now_millis - 3L * hour)
}

///|
/// Answers the inquiry of `GhCliSource` with one `gh` answer, and records the
/// arguments of the call.
fn[T] gh_answer(
  inquiry : @core.Inquiry[T],
  answer : @core.ToolAnswer,
  calls~ : Array[Array[String]] = [],
) -> T {
  let mut step = inquiry
  while true {
    match step {
      Done(value) => return value
      Run(call, next_step) => {
        assert_eq(call.program, @core.ToolName::gh()) catch {
          _ => abort("not gh")
        }
        calls.push(call.args.iter().collect())
        step = next_step(answer)
      }
      _ => abort("not a tool call")
    }
  } nobreak {
    abort("unreachable")
  }
}

///|
let folder : @core.FolderPath = @core.FolderPath::FolderPath("/repo", Linux) catch {
  _ => abort("not a folder")
}

///|
test "GhCliSource parses the open pull requests of gh pr list" {
  let json =
    #|[{"headRefName":"release/v0.13.0","isCrossRepository":false,"isDraft":true,
    #|  "number":121,"title":"Release","url":"https://github.com/o/r/pull/121"},
    #| {"headRefName":"fix/typo","isCrossRepository":true,"isDraft":false,
    #|  "number":7,"title":"Typo","url":"https://github.com/o/r/pull/7"}]
  let calls = []
  let open = gh_answer(
    @core.GhCliSource::{ }.open_pull_requests(folder),
    Exited(code=0, stdout=json, stderr=""),
    calls~,
  ).unwrap()
  assert_eq(calls, [
    [
      "pr", "list", "--state", "open", "--limit", "100", "--json", "number,title,headRefName,isDraft,isCrossRepository,url",
    ],
  ])
  assert_eq(open.length(), 2)
  assert_eq(open[0].pull_request.number.to_int(), 121)
  assert_eq(open[0].pull_request.draft, true)
  assert_eq(open[0].pull_request.head_branch.to_string(), "release/v0.13.0")
  assert_eq(open[0].cross_repository, false)
  assert_eq(open[1].cross_repository, true)
}

///|
test "GhCliSource reads the 100 newest merged pull requests with their head branch" {
  let json =
    #|[{"headRefName":"fix/flake","isCrossRepository":false,"mergedAt":"2026-12-09T07:00:00Z",
    #|  "number":112,"title":"Fix","url":"https://github.com/o/r/pull/112"},
    #| {"headRefName":"fix/typo","isCrossRepository":true,"mergedAt":"2026-11-01T07:00:00Z",
    #|  "number":88,"title":"Typo","url":"https://github.com/o/r/pull/88"}]
  let calls = []
  let merges = gh_answer(
    @core.GhCliSource::{ }.merged_pull_requests(folder),
    Exited(code=0, stdout=json, stderr=""),
    calls~,
  ).unwrap()
  assert_eq(calls, [
    [
      "pr", "list", "--state", "merged", "--search", "sort:updated-desc", "--limit",
      "100", "--json", "number,title,headRefName,isCrossRepository,mergedAt,url",
    ],
  ])
  assert_eq(merges.length(), 2)
  assert_eq(
    merges[0].merge.merged_at,
    @core.parse_offset_datetime("2026-12-09T07:00:00Z"),
  )
  assert_eq(merges[0].head_branch.to_string(), "fix/flake")
  assert_eq(merges[0].cross_repository, false)
  assert_eq(merges[1].cross_repository, true)
}

///|
test "GhCliSource refuses a merged pull request with no head branch" {
  let json =
    #|[{"isCrossRepository":false,"mergedAt":"2026-12-09T07:00:00Z",
    #|  "number":112,"title":"Fix","url":"https://github.com/o/r/pull/112"}]
  let merges = gh_answer(
    @core.GhCliSource::{ }.merged_pull_requests(folder),
    Exited(code=0, stdout=json, stderr=""),
  )
  assert_true(merges is Err(Failed(_)))
}

///|
test "Merged pull requests of a project: one read for two uses" {
  // A branch whose pull request merged 3 hours ago: the same read parks the
  // branch and gives the recent merge.
  let report = report_from(
    fake_source([], merges=[merge(112, now_millis - 3L * hour, head="feat/a")]),
  )
  let git = git_with_branches(["feat/a"])
  let runs = report_of(git.reply(pull_requests=report))
  assert_eq(runs.runs.length(), 0)
  assert_eq(runs.parked.length(), 1)
  assert_eq(
    runs.parked[0].reason,
    Merged(@app.PullRequestNumber::PullRequestNumber(112)),
  )
  assert_eq(runs.recent_merges.iter().map(m => m.number.to_int()).collect(), [
    112,
  ])
}

///|
test "Parked by a merge: the newest merged pull request of the branch, not of a fork" {
  let report = report_from(
    fake_source([], merges=[
      merge(90, now_millis - 50L * hour, head="feat/a"),
      merge(96, now_millis - 40L * hour, head="feat/a"),
      merge(99, now_millis - 1L * hour, head="feat/a", cross_repository=true),
      merge(88, now_millis - 2L * hour, head="fix/typo", cross_repository=true),
    ]),
  )
  assert_eq(
    report.merged_pull_request_of(@app.LineName::LineName("feat/a")),
    Some(@app.PullRequestNumber::PullRequestNumber(96)),
  )
  let runs = report_of(
    git_with_branches(["feat/a", "fix/typo"]).reply(pull_requests=report),
  )
  assert_eq(runs.runs.map(run => run.name.to_string()), ["fix/typo"])
  assert_eq(runs.parked.map(run => run.name().to_string()), ["feat/a"])
}

///|
test "Parked by a merge: a branch with a new open pull request stays a run" {
  let report = report_from(
    fake_source([open_pr(130, "feat/again")], merges=[
      merge(90, now_millis - 50L * hour, head="feat/again"),
    ]),
  )
  let runs = report_of(
    git_with_branches(["feat/again"]).reply(pull_requests=report),
  )
  assert_eq(runs.runs.length(), 1)
  assert_eq(runs.parked.length(), 0)
}

///|
test "GhCliSource gives NotInstalled, NoLogin and Failed" {
  let source = @core.GhCliSource::{ }
  assert_eq(
    gh_answer(source.open_pull_requests(folder), NotInstalled),
    Err(NotInstalled),
  )
  assert_eq(
    gh_answer(
      source.open_pull_requests(folder),
      Exited(code=4, stdout="", stderr="To get started with GitHub CLI"),
    ),
    Err(NoLogin),
  )
  assert_eq(
    gh_answer(
      source.open_pull_requests(folder),
      Exited(code=1, stdout="", stderr="no git remotes found\n"),
    ),
    Err(Failed("no git remotes found")),
  )
  assert_eq(
    gh_answer(
      source.open_pull_requests(folder),
      Exited(code=0, stdout="{\"not\":\"a list\"}", stderr=""),
    ),
    Err(Failed("the output is not correct: the value is not a list")),
  )
  assert_eq(@core.GitHubFailure::NotInstalled.reason(), "gh is not installed")
}

///|
test "GhCliSource reads only the login of the active account of gh auth status" {
  let json =
    #|{"hosts":{"github.com":[
    #|  {"active":false,"host":"github.com","login":"other","state":"success"},
    #|  {"active":true,"gitProtocol":"https","host":"github.com","login":"octocat",
    #|   "scopes":"repo","state":"success","tokenSource":"keyring",
    #|   "token":"gho_secret_value"}]}}
  let calls = []
  let login = gh_answer(
    @core.GhCliSource::{ }.active_login(folder),
    Exited(code=0, stdout=json, stderr=""),
    calls~,
  )
  assert_eq(calls, [
    [
      "auth", "status", "--active", "--hostname", "github.com", "--json", "hosts",
    ],
  ])
  guard login is Ok(login) else { fail("no login") }
  assert_eq(login.to_string(), "octocat")
  // The parse gives the login only: the token cannot leave it.
  assert_false(@debug.to_string(login).contains("gho_secret_value"))
}

///|
test "GhCliSource gives NoLogin for an account that is not active or not logged in" {
  let source = @core.GhCliSource::{ }
  let failed =
    #|{"hosts":{"github.com":[{"active":true,"login":"octocat","state":"error"}]}}
  assert_eq(
    gh_answer(
      source.active_login(folder),
      Exited(code=0, stdout=failed, stderr=""),
    ),
    Err(NoLogin),
  )
  assert_eq(
    gh_answer(
      source.active_login(folder),
      Exited(code=0, stdout="{\"hosts\":{}}", stderr=""),
    ),
    Err(NoLogin),
  )
  assert_eq(
    gh_answer(source.active_login(folder), Exited(code=4, stdout="", stderr="")),
    Err(NoLogin),
  )
}

///|
test "GitHubLogin accepts 1 to 39 letters, digits and hyphens" {
  assert_eq(@core.GitHubLogin::GitHubLogin("a").to_string(), "a")
  assert_eq(
    @core.GitHubLogin::GitHubLogin("a".repeat(39)).to_string().length(),
    39,
  )
  let refused = ["", "a".repeat(40), "octo cat", "octo_cat"]
  for text in refused {
    let result : Result[@core.GitHubLogin, @core.GitHubLoginError] = Ok(
      @core.GitHubLogin::GitHubLogin(text),
    ) catch {
      error => Err(error)
    }
    assert_true(result is Err(_), msg=text)
  }
}
