// Tests of the shell of `list_runs`: the limit of the tools that run at the
// same time, batched Git process count, the handler in the operations table,
// and the cache of the pull requests (spec "Cache of pull requests").

///|
let runs_base_sha : String = "a".repeat(40)

///|
/// A Git repository with `branches` branches (each with one commit after the
/// base) and `base_changes` unclaimed base changes, as an async machine. Each
/// call waits a short time, so the calls of one phase overlap. The machine
/// counts the calls that run at the same time.
priv struct SlowGit {
  branches : Int32
  base_changes : Int32
  mut running : Int32
  /// The largest number of calls that ran at the same time.
  mut most : Int32
  /// The number of calls of `git` and of `gh`.
  mut git_calls : Int32
  mut gh_calls : Int32
  /// The object IDs of the tips that `git rev-list` and `git log` read.
  rev_list_tips : Array[String]
  log_tips : Array[String]
}

///|
fn SlowGit::SlowGit(branches : Int32, base_changes~ : Int32 = 0) -> SlowGit {
  {
    branches,
    base_changes,
    running: 0,
    most: 0,
    git_calls: 0,
    gh_calls: 0,
    rev_list_tips: [],
    log_tips: [],
  }
}

///|
/// The object ID of the tip of branch `index`.
fn tip_sha(index : Int32) -> String {
  let digits = index.to_string()
  "b".repeat(40 - digits.length()) + digits
}

///|
fn parse_stdin_tips(stdin : String) -> Array[String] {
  stdin
  .split("\n")
  .map(line => line.trim().to_owned())
  .filter(line => !line.is_empty() && !line.has_prefix("^"))
  .collect()
}

///|
/// The answer of a call with no leading settings.
fn SlowGit::answer_of(
  self : SlowGit,
  args : Array[String],
  stdin : String,
) -> @core.ToolAnswer {
  let ok = (stdout : String) => {
    @core.ToolAnswer::Exited(code=0, stdout~, stderr="")
  }
  match args {
    ["for-each-ref", _, "refs/remotes/origin/HEAD", ..] =>
      ok(
        "refs/remotes/origin/HEAD\torigin/main\t\{runs_base_sha}\tcommit\t1796839000\n",
      )
    ["reflog", ..] => ok("origin/main@{1796839000}\n")
    ["for-each-ref", ..] => {
      let lines = StringBuilder()
      for i in 0..<self.branches {
        lines.write_string("refs/heads/feat/b\{i}\t\{tip_sha(i)}\t1796839100\n")
      }
      ok(lines.to_string())
    }
    ["ls-tree", ..] => {
      let lines = StringBuilder()
      for i in 0..<self.base_changes {
        lines.write_string("openspec/changes/add-base-\{i}\n")
      }
      ok(lines.to_string())
    }
    ["rev-list", "--parents", "--timestamp", "--stdin"] => {
      let lines = StringBuilder()
      for tip in parse_stdin_tips(stdin) {
        self.rev_list_tips.push(tip)
        lines.write_string("1796839100 \{tip} \{runs_base_sha}\n")
      }
      ok(lines.to_string())
    }
    ["log", "-1", "--format=%ct", ..] => ok("1796839050\n")
    ["log", .. rest] if rest.contains("--stdin") => {
      let out = StringBuilder()
      for tip in parse_stdin_tips(stdin) {
        self.log_tips.push(tip)
        out.write_string("@@commit \{tip} 1796839100\n\n3\t0\tsrc/a.mbt\n")
      }
      ok(out.to_string())
    }
    ["cat-file", "--batch"] => {
      let out = StringBuilder()
      for raw in stdin.split("\n") {
        let spec = raw.trim().to_owned()
        if !spec.is_empty() {
          out.write_string("\{spec} missing\n")
        }
      }
      ExitedBytes(code=0, stdout=@utf8.encode(out.to_string()), stderr="")
    }
    _ => Exited(code=128, stdout="", stderr="fatal: not a git repository")
  }
}

///|
impl Machine for SlowGit with fn run(self, call) {
  if call.program == @core.ToolName::gh() {
    self.gh_calls += 1
    return NotInstalled
  }
  self.git_calls += 1
  self.running += 1
  if self.running > self.most {
    self.most = self.running
  }
  @async.sleep(2)
  self.running -= 1
  let args = call.args.iter().collect()
  while args.length() > 0 {
    match args[0] {
      "--no-optional-locks" => ignore(args.remove(0))
      "-c" => {
        ignore(args.remove(0))
        ignore(args.remove(0))
      }
      _ => break
    }
  }
  self.answer_of(args, call.stdin)
}

///|
impl Machine for SlowGit with fn look(_, _) {
  Folder
}

///|
impl Machine for SlowGit with fn names(_, _) {
  Entries([])
}

///|
impl Machine for SlowGit with fn read_file(_, _, _) {
  Missing
}

///|
impl Machine for SlowGit with fn real_path(_, path) {
  Resolved(path)
}

///|
/// A GitHub source that counts its reads of the open and of the merged pull
/// requests, and gives the merged pull requests of `merged`.
priv struct CountingGitHub {
  mut reads : Int32
  mut merged_reads : Int32
  merged : Array[@core.MergedPullRequest]
}

///|
fn CountingGitHub::CountingGitHub(
  merged~ : Array[@core.MergedPullRequest] = [],
) -> CountingGitHub {
  { reads: 0, merged_reads: 0, merged, }
}

///|
impl @core.GitHubSource for CountingGitHub with fn adapter(_) {
  GhCli
}

///|
impl @core.GitHubSource for CountingGitHub with fn open_pull_requests(self, _) {
  self.reads += 1
  Done(Ok([]))
}

///|
impl @core.GitHubSource for CountingGitHub with fn merged_pull_requests(self, _) {
  self.merged_reads += 1
  Done(Ok(ReadOnlyArray::from_array(self.merged)))
}

///|
impl @core.GitHubSource for CountingGitHub with fn active_login(_, _) {
  Done(Err(NoLogin))
}

///|
async test "derive_runs batches 40 branches into a constant number of git processes" {
  let git = SlowGit(40)
  let folder = @core.FolderPath::FolderPath("/repo", Linux)
  let reply = derive_runs(
    git as &Machine,
    folder,
    pull_requests=() => Unknown("gh is not installed"),
    now=@app.UnixMillis::UnixMillis(1796840000000L),
  )
  guard reply is Available(report) else { fail("unavailable") }
  assert_eq(report.runs.length(), 40)
  // Base ref (1) + reflog/branches/ls-tree (3) + rev-list (1) + log (1) = 6 calls.
  assert_eq(git.git_calls, 6)
}

///|
async test "derive_runs runs at most 8 tools at the same time" {
  let git = SlowGit(2, base_changes=16)
  let folder = @core.FolderPath::FolderPath("/repo", Linux)
  let reply = derive_runs(
    git as &Machine,
    folder,
    pull_requests=() => Unknown("gh is not installed"),
    now=@app.UnixMillis::UnixMillis(1796840000000L),
  )
  guard reply is Available(report) else { fail("unavailable") }
  assert_eq(report.runs.length(), 2)
  assert_eq(report.parked.length(), 16)
  assert_eq(git.most, max_tools_at_a_time)
}

///|
async test "derive_runs keeps a smaller limit" {
  let git = SlowGit(2, base_changes=10)
  let reply = derive_runs(
    git as &Machine,
    @core.FolderPath::FolderPath("/repo", Linux),
    pull_requests=() => Unknown("gh is not installed"),
    now=@app.UnixMillis::UnixMillis(1796840000000L),
    limit=3,
  )
  assert_true(reply is Available(_))
  assert_eq(git.most, 3)
}

///|
async test "No reads of a parked branch: count of the reads" {
  let git = SlowGit(2)
  // `feat/b0` is the head of a merged pull request; `feat/b1` is not.
  let merged : @core.MergedPullRequest = {
    merge: {
      number: @app.PullRequestNumber::PullRequestNumber(96),
      title: "Old work",
      url: "https://github.com/o/r/pull/96",
      merged_at: @app.UnixMillis::UnixMillis(1796000000000L),
    },
    head_branch: @app.LineName::LineName("feat/b0"),
    cross_repository: false,
  }
  let reply = derive_runs(
    git as &Machine,
    @core.FolderPath::FolderPath("/repo", Linux),
    pull_requests=() => Known(adapter=GhCli, open=[], merges=[merged]),
    now=@app.UnixMillis::UnixMillis(1796840000000L),
  )
  guard reply is Available(report) else { fail("unavailable") }
  assert_eq(report.runs.map(run => run.name.to_string()), ["feat/b1"])
  assert_eq(report.parked.length(), 1)
  assert_eq(
    report.parked[0].reason,
    Merged(@app.PullRequestNumber::PullRequestNumber(96)),
  )
  // `git rev-list` checks merge-base for both branches, and `git log` reads only the active one.
  let rev_list_tips = git.rev_list_tips.copy()
  rev_list_tips.sort()
  assert_eq(rev_list_tips, [tip_sha(0), tip_sha(1)])
  assert_eq(git.log_tips, [tip_sha(1)])
}

///|
/// Runs a test with an app on `machine` and `github`, with one project in a
/// new folder. The clock of the app gives the times of `times`, one for each
/// call of the clock, and then the last time again.
async fn with_runs_app(
  machine : &Machine,
  github : &@core.GitHubSource,
  clock : Ref[Int64],
  run : async (App, @app.ProjectId) -> Unit,
) -> Unit {
  with_limited_folder("mc-runs-", async fn(folder) {
    let platform = test_platform()
    let home = { "MISSION_CONTROL_HOME": below(folder, "home") }
    let instance = @core.BaseFolder::of_env(platform, home).instance(
      @app.InstanceName::dev(),
    )
    make_private_folder(instance.path())
    let project = below(folder, "project")
    @fs.mkdir(project)
    @async.with_task_group(async fn(group) {
      let app = App(
        instance,
        @contracts.Version::Version("1.2.3"),
        @core.ProjectList::empty(),
        states=FolderStates(group, check=_ => Present, limit=Duration(60_000)),
        machine~,
        github~,
        publish=(_, _) => (),
        has_view=_ => false,
        stop=() => (),
        now=() => {
          @app.UnixMillis::UnixMillis(clock.val) catch {
            _ => abort("not a time")
          }
        },
      )
      let added : @app.AddedProject = @json.from_json(
        app.call(
          @app.add_project.name(),
          ({ path: project, title: None, caption: None, } : @app.AddProject).to_json(),
        ),
      )
      run(app, added.project.id)
    })
  })
}

///|
async test "list_runs reads the GitHub source one time and Git two times in 10 seconds" {
  let git = SlowGit(2)
  let github = CountingGitHub()
  let clock = Ref(1796840000000L)
  with_runs_app(git, github, clock, async fn(app, id) {
    let first : @app.ProjectRuns = @json.from_json(
      app.call(@app.list_runs.name(), id.to_json()),
    )
    let git_after_first = git.git_calls
    clock.val += 10_000L
    let second : @app.ProjectRuns = @json.from_json(
      app.call(@app.list_runs.name(), id.to_json()),
    )
    guard first is Available(first) && second is Available(second) else {
      fail("unavailable")
    }
    assert_eq(github.reads, 1)
    assert_eq(github.merged_reads, 1)
    assert_eq(first.pull_requests, Known(GhCli))
    assert_eq(second.runs.length(), 2)
    // The second request reads Git again.
    assert_true(git.git_calls >= 2 * git_after_first - 2)
    assert_true(git.git_calls > git_after_first)
    // After 60 seconds the server reads the source again.
    clock.val += 50_000L
    ignore(app.call(@app.list_runs.name(), id.to_json()))
    assert_eq(github.reads, 2)
  })
}

///|
async test "list_runs keeps a failure of gh for 60 seconds" {
  let git = SlowGit(1)
  let clock = Ref(1796840000000L)
  with_runs_app(git, @core.GhCliSource::{ }, clock, async fn(app, id) {
    let first : @app.ProjectRuns = @json.from_json(
      app.call(@app.list_runs.name(), id.to_json()),
    )
    guard first is Available(report) else { fail("unavailable") }
    assert_eq(report.pull_requests, Unknown("gh is not installed"))
    clock.val += 30_000L
    ignore(app.call(@app.list_runs.name(), id.to_json()))
    assert_eq(git.gh_calls, 1)
  })
}

///|
async test "list_runs refuses a project that is not in the list" {
  let git = SlowGit(1)
  let clock = Ref(1796840000000L)
  with_runs_app(git, CountingGitHub(), clock, async fn(app, _) {
    let other = @app.ProjectId::ProjectId("urn:mc:proj:missing-00000009")
    let before = git.git_calls
    let refused = try app.call(@app.list_runs.name(), other.to_json()) catch {
      Refusal(_) => true
      _ => false
    } noraise {
      _ => false
    }
    assert_true(refused)
    assert_eq(git.git_calls, before)
  })
}

///|
async test "tracked activity queries only the selected local tip and omits base changes" {
  let git = SlowGit(40, base_changes=6)
  let folder = @core.FolderPath("/repo", Linux)
  let line = @app.LineName("feat/b2")
  let tip = @app.RevisionId(tip_sha(2))
  let reply = derive_runs(
    git as &Machine,
    folder,
    tips=[(line, tip)],
    pull_requests=() => Unknown("no login"),
    now=@app.UnixMillis(1796840000000L),
  )
  guard reply is Available(report) else { fail("expected tracked report") }
  assert_eq(report.runs.length(), 1)
  assert_eq(report.runs[0].branch, Some(line))
  assert_eq(git.rev_list_tips, [tip_sha(2)])
  assert_eq(git.log_tips, [tip_sha(2)])
  assert_eq(git.git_calls, 5)
}
