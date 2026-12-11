// Tests of the batched reads of the runs and of their fold, with a fake Git:
// one test for each scenario of "Base reference", "Branch runs", "Change runs",
// "Tasks of a run", "Parked by idle time", and "Unavailable repository" of the
// spec `app/runs`.

///|
/// A Git repository that the tests describe with the output of each command.
priv struct FakeGit {
  /// The target of `origin/HEAD`, such as `origin/trunk`.
  mut origin_head : String?
  /// The object ID of each reference (`origin/main`, `main`, `origin/trunk`).
  refs : Map[String, String]
  /// The output of `reflog` for each reference.
  reflogs : Map[String, String]
  /// The output of `for-each-ref --no-merged`.
  mut branches : String
  /// The output of `ls-tree -d`.
  mut base_changes : String
  /// The tips that have no merge base with the base.
  orphans : Array[String]
  /// Tips whose commits after base are merge-only.
  merge_only : Array[String]
  /// The output of `log` for each tip.
  logs : Map[String, String]
  /// The text of each file as `<commit>:<path>`.
  files : Map[String, String]
  /// The output of `log -1 --format=%ct` for each change folder of the base.
  folder_times : Map[String, String]
  /// False for a folder that is no repository.
  mut repository : Bool
  /// A command that fails, such as `rev-list` or `cat-file`.
  mut failing : String?
  /// The commands that ran, with no settings, paired with their stdin.
  calls : Array[(Array[String], String)]
}

///|
let base_sha : String = "a".repeat(40)

///|
let base_seconds : Int64 = 1796839000L

///|
/// The time of the request: one hour after the base.
let now_millis : Int64 = (base_seconds + 3600L) * 1000L

///|
fn sha(c : Char) -> String {
  c.to_string().repeat(40)
}

///|
fn FakeGit::FakeGit() -> FakeGit {
  {
    origin_head: Some("origin/main"),
    refs: { "origin/main": base_sha },
    reflogs: { "origin/main": "origin/main@{\{base_seconds}}" },
    branches: "",
    base_changes: "",
    orphans: [],
    merge_only: [],
    logs: {},
    files: {},
    folder_times: {},
    repository: true,
    failing: None,
    calls: [],
  }
}

///|
/// The arguments of a call with no leading settings.
fn command_of(args : ReadOnlyArray[String]) -> Array[String] {
  let rest = args.iter().collect()
  while rest.length() > 0 {
    match rest[0] {
      "--no-optional-locks" => rest.remove(0) |> ignore
      "-c" => {
        rest.remove(0) |> ignore
        rest.remove(0) |> ignore
      }
      _ => break
    }
  }
  rest
}

///|
fn ok(stdout : String) -> @core.ToolAnswer {
  Exited(code=0, stdout~, stderr="")
}

///|
fn concat_bytes(parts : Array[Bytes]) -> Bytes {
  let buf : Array[Byte] = []
  for part in parts {
    for b in part {
      buf.push(b)
    }
  }
  Bytes::from_array(buf)
}

///|
fn stdin_tips(stdin : String) -> Array[String] {
  stdin
  .split("\n")
  .map(line => line.trim().to_owned())
  .filter(line => !line.is_empty() && !line.has_prefix("^"))
  .collect()
}

///|
fn FakeGit::answer_base_refs(self : FakeGit) -> @core.ToolAnswer {
  let out = StringBuilder()
  let tip_time = base_seconds - 100L
  if self.origin_head is Some(target) && self.refs.get(target) is Some(id) {
    out.write_string(
      "refs/remotes/origin/HEAD\t\{target}\t\{id}\tcommit\t\{tip_time}\n",
    )
  }
  if self.refs.get("origin/main") is Some(id) {
    out.write_string("refs/remotes/origin/main\t\t\{id}\tcommit\t\{tip_time}\n")
  }
  if self.refs.get("main") is Some(id) {
    out.write_string("refs/heads/main\t\t\{id}\tcommit\t\{tip_time}\n")
  }
  ok(out.to_string())
}

///|
fn FakeGit::answer_cat_file_batch(
  self : FakeGit,
  stdin : String,
) -> @core.ToolAnswer {
  let chunks : Array[Bytes] = []
  let blob_oid = "f".repeat(40)
  for raw in stdin.split("\n") {
    let spec = raw.trim().to_owned()
    if spec.is_empty() {
      continue
    }
    match self.files.get(spec) {
      Some(text) => {
        let body = @utf8.encode(text)
        chunks.push(@utf8.encode("\{blob_oid} blob \{body.length()}\n"))
        chunks.push(body)
        chunks.push(b"\n")
      }
      None => chunks.push(@utf8.encode("\{spec} missing\n"))
    }
  }
  ExitedBytes(code=0, stdout=concat_bytes(chunks), stderr="")
}

///|
fn FakeGit::answer(self : FakeGit, call : @core.ToolCall) -> @core.ToolAnswer {
  let args = command_of(call.args)
  self.calls.push((args, call.stdin))
  guard self.repository else {
    return Exited(
      code=128,
      stdout="",
      stderr="fatal: not a git repository (or any of the parent directories): .git",
    )
  }
  if self.failing is Some(command) && args.get(0) == Some(command) {
    return Exited(code=128, stdout="", stderr="fatal: bad object")
  }
  match args {
    ["for-each-ref", _, "refs/remotes/origin/HEAD", ..] =>
      self.answer_base_refs()
    ["for-each-ref", ..] => ok(self.branches)
    ["reflog", _, _, _, name, "--"] => ok(self.reflogs.get(name).unwrap_or(""))
    ["log", "-1", "--format=%ct", _, "--", folder] =>
      ok(self.folder_times.get(folder).unwrap_or(""))
    ["ls-tree", ..] => ok(self.base_changes)
    ["rev-list", "--parents", "--timestamp", "--stdin"] => {
      let out = StringBuilder()
      for tip in stdin_tips(call.stdin) {
        if self.orphans.contains(tip) {
          out.write_string("\{base_seconds + 5L} \{tip}\n")
        } else if self.merge_only.contains(tip) {
          out.write_string(
            "\{base_seconds + 5L} \{tip} \{base_sha} \{base_sha}\n",
          )
        } else {
          out.write_string("\{base_seconds + 5L} \{tip} \{base_sha}\n")
        }
      }
      ok(out.to_string())
    }
    ["log", .. rest] if rest.contains("--stdin") => {
      let out = StringBuilder()
      for tip in stdin_tips(call.stdin) {
        if self.logs.get(tip) is Some(text) {
          out.write_string(text)
        }
      }
      ok(out.to_string())
    }
    ["cat-file", "--batch"] => self.answer_cat_file_batch(call.stdin)
    _ => Exited(code=129, stdout="", stderr="unknown call")
  }
}

///|
fn[T] FakeGit::run(self : FakeGit, inquiry : @core.Inquiry[T]) -> T {
  let mut step = inquiry
  while true {
    match step {
      Done(value) => return value
      Run(call, next_step) => step = next_step(self.answer(call))
      Look(_, next_step) => step = next_step(Missing)
      Names(_, next_step) => step = next_step(Missing)
      ReadFile(_, next_step) | ReadFileUpTo(_, _, next_step) =>
        step = next_step(Missing)
      RealPath(path, next_step) => step = next_step(Resolved(path))
    }
  } nobreak {
    abort("unreachable")
  }
}

///|
fn[T] FakeGit::all(
  self : FakeGit,
  plans : Array[@core.Inquiry[Result[T, @core.RunsUnavailable]]],
) -> Result[Array[T], @core.RunsUnavailable] {
  let values = []
  for plan in plans {
    match self.run(plan) {
      Ok(value) => values.push(value)
      Err(failure) => return Err(failure)
    }
  }
  Ok(values)
}

///|
/// The reply of `list_runs` as the server makes it, one inquiry after the
/// other.
fn FakeGit::reply(
  self : FakeGit,
  pull_requests~ : @core.GitHubReport = Unknown("gh is not installed"),
) -> @app.ProjectRuns raise {
  let folder = @core.FolderPath::FolderPath("/repo", Linux)
  let base_ref = match self.run(@core.base_ref_plan(folder)) {
    Ok(base_ref) => base_ref
    Err(failure) => return Unavailable(failure.reason())
  }
  let base = match self.run(@core.base_time_plan(folder, base_ref)) {
    Ok(base) => base
    Err(failure) => return Unavailable(failure.reason())
  }
  let now = @app.UnixMillis::UnixMillis(now_millis)
  let candidates = match self.all(@core.candidate_plan(folder, base.tip)) {
    Ok(facts) => @core.RunCandidates::of(facts[:]).park(pull_requests, now~)
    Err(failure) => return Unavailable(failure.reason())
  }
  let batch = match
    self.run(@core.branch_batch_plan(folder, base.tip, candidates)) {
    Ok(batch) => batch
    Err(failure) => return Unavailable(failure.reason())
  }
  match self.all(@core.final_facts_plan(folder, base.tip, batch)) {
    Ok(final_facts) => {
      let facts = @core.assemble_run_facts(base.tip, batch, final_facts[:])
      @core.fold_runs(base, candidates, facts[:], pull_requests, now~)
    }
    Err(failure) => Unavailable(failure.reason())
  }
}

///|
fn report_of(reply : @app.ProjectRuns) -> @app.RunsReport raise {
  guard reply is Available(report) else {
    fail("unavailable: \{reply.to_json().stringify()}")
  }
  report
}

///|
fn run_named(report : @app.RunsReport, name : String) -> @app.Run? {
  report.runs.iter().find_first(run => run.name.to_string() == name)
}

///|
/// A branch line of `for-each-ref`.
fn branch_line(refname : String, tip : String, seconds : Int64) -> String {
  "\{refname}\t\{tip}\t\{seconds}\n"
}

///|
/// The output of `git log` for one commit that adds `lines` lines to `path`.
fn commit_text(
  id : String,
  seconds : Int64,
  path : String,
  lines : Int32,
) -> String {
  "@@commit \{id} \{seconds}\n\n\{lines}\t0\t\{path}\n"
}

///|
test "Base reference: the remote default branch is the base" {
  let git = FakeGit()
  git.origin_head = Some("origin/trunk")
  git.refs["origin/trunk"] = base_sha
  git.reflogs["origin/trunk"] = "origin/trunk@{\{base_seconds}}"
  let report = report_of(git.reply())
  assert_eq(report.base.to_string(), "origin/trunk")
  assert_eq(report.base_updated_at.to_int64(), base_seconds * 1000L)
  assert_eq(report.base_time_source, Reflog)
}

///|
test "Base reference: with no remote, main is the base" {
  let git = FakeGit()
  git.origin_head = None
  git.refs.clear()
  git.refs["main"] = base_sha
  let report = report_of(git.reply())
  assert_eq(report.base.to_string(), "main")
  // `main` has no reflog: the time is the committer time of its tip from `for-each-ref`.
  assert_eq(report.base_time_source, TipCommit)
  assert_eq(report.base_updated_at.to_int64(), (base_seconds - 100L) * 1000L)
}

///|
test "Base reference: with no base the reply is unavailable" {
  let git = FakeGit()
  git.origin_head = None
  git.refs.clear()
  let reply = git.reply()
  assert_eq(reply, Unavailable(@core.RunsUnavailable::NoBase.reason()))
  guard reply is Unavailable(reason) else { fail("available") }
  assert_true(reason.contains("base reference is missing"))
}

///|
test "Base reference: a dangling origin/HEAD falls back to origin/main" {
  let git = FakeGit()
  git.origin_head = Some("origin/gone")
  assert_eq(report_of(git.reply()).base.to_string(), "origin/main")
}

///|
test "Branch runs: a local branch and its remote copy give one run with the later tip" {
  let git = FakeGit()
  let older = sha('b')
  let newer = sha('c')
  git.branches = branch_line("refs/heads/feat/a", older, base_seconds + 10L) +
    branch_line("refs/remotes/origin/HEAD", base_sha, base_seconds) +
    branch_line("refs/remotes/origin/feat/a", newer, base_seconds + 20L)
  git.logs[older] = commit_text(older, base_seconds + 10L, "src/a.mbt", 5)
  git.logs[newer] = commit_text(newer, base_seconds + 20L, "src/a.mbt", 9)
  let report = report_of(git.reply())
  assert_eq(report.runs.length(), 1)
  let run = run_named(report, "feat/a").unwrap()
  assert_eq(run.branch.map(b => b.to_string()), Some("feat/a"))
  assert_eq(run.last_commit_at.to_int64(), (base_seconds + 20L) * 1000L)
  assert_eq(run.size.map(size => size.delivery_lines), Some(9))
  // Batched phase names the commits by object ID, never by the branch name.
  assert_true(
    git.calls
    .iter()
    .any(call => call.0.get(0) == Some("rev-list") && call.1.contains(newer)),
  )
  assert_false(
    git.calls
    .iter()
    .any(call => call.0.contains("feat/a") || call.1.contains("feat/a")),
  )
}

///|
test "Branch runs: a branch without a merge base gives no run" {
  let git = FakeGit()
  let orphan = sha('d')
  git.branches = branch_line(
    "refs/heads/evidence/screens", orphan, base_seconds,
  )
  git.orphans.push(orphan)
  let report = report_of(git.reply())
  assert_eq(run_named(report, "evidence/screens"), None)
  assert_eq(report.runs.length(), 0)
  // An orphan branch never triggers `git log`.
  assert_false(git.calls.iter().any(call => call.0.get(0) == Some("log")))
}

///|
test "Branch runs: a branch with only merge commits after the base gives no run" {
  let git = FakeGit()
  let tip = sha('e')
  git.branches = branch_line("refs/heads/fix/old", tip, base_seconds)
  git.merge_only.push(tip)
  assert_eq(report_of(git.reply()).runs.length(), 0)
  // A merge-only branch is filtered in the graph phase and never triggers `git log`.
  assert_false(git.calls.iter().any(call => call.0.get(0) == Some("log")))
}

///|
test "Change runs: a change of the base with no branch is a Change run" {
  let git = FakeGit()
  git.base_changes = "openspec/changes/add-docx-format-adapter\nopenspec/changes/archive\n"
  git.folder_times["openspec/changes/add-docx-format-adapter/"] = "\{base_seconds - 50L}\n"
  git.files["\{base_sha}:openspec/changes/add-docx-format-adapter/tasks.md"] = "- [x] 1\n- [ ] 2\n"
  let report = report_of(git.reply())
  assert_eq(report.runs.length(), 1)
  let run = run_named(report, "add-docx-format-adapter").unwrap()
  assert_eq(run.kind, Change)
  assert_eq(run.branch, None)
  assert_eq(run.last_commit_at.to_int64(), (base_seconds - 50L) * 1000L)
  assert_eq(run.changes.iter().map(t => (t.ticked, t.total)).collect(), [(1, 2)])
}

///|
test "Change runs: a change that a branch run names is no run of its own" {
  let git = FakeGit()
  let tip = sha('f')
  git.base_changes = "openspec/changes/add-x\n"
  git.folder_times["openspec/changes/add-x/"] = "\{base_seconds}\n"
  git.branches = branch_line("refs/heads/feat/x", tip, base_seconds + 5L)
  git.logs[tip] = commit_text(
    tip,
    base_seconds + 5L,
    "openspec/changes/add-x/design.md",
    10,
  )
  let report = report_of(git.reply())
  assert_eq(report.runs.length(), 1)
  let run = run_named(report, "add-x").unwrap()
  assert_eq(run.branch.map(b => b.to_string()), Some("feat/x"))
  // Claimed base change does not trigger a base folder `git log -1` call.
  assert_false(
    git.calls
    .iter()
    .any(call => {
      call.0.get(0) == Some("log") && call.0.contains("openspec/changes/add-x/")
    }),
  )
}

///|
test "Tasks of a run: a change with no tasks.md at the tip has 0 of 0 tasks" {
  let git = FakeGit()
  let tip = sha('1')
  git.branches = branch_line("refs/heads/feat/y", tip, base_seconds + 5L)
  git.logs[tip] = commit_text(
    tip,
    base_seconds + 5L,
    "openspec/changes/add-y/proposal.md",
    10,
  )
  let report = report_of(git.reply())
  let run = run_named(report, "add-y").unwrap()
  assert_eq(run.changes.iter().map(t => (t.ticked, t.total)).collect(), [(0, 0)])
}

///|
test "Tasks of a run: the tasks at the tip of the branch" {
  let git = FakeGit()
  let tip = sha('2')
  git.branches = branch_line("refs/heads/feat/z", tip, base_seconds + 5L)
  git.logs[tip] = commit_text(
    tip,
    base_seconds + 5L,
    "openspec/changes/add-z/tasks.md",
    37,
  )
  let text = StringBuilder()
  for i in 0..<37 {
    text.write_string(if i < 2 { "- [x] done\n" } else { "- [ ] open\n" })
  }
  git.files["\{tip}:openspec/changes/add-z/tasks.md"] = text.to_string()
  let run = run_named(report_of(git.reply()), "add-z").unwrap()
  assert_eq(run.changes.iter().map(t => (t.ticked, t.total)).collect(), [
    (2, 37),
  ])
}

///|
test "Unavailable repository: a folder that is not a repository" {
  let git = FakeGit()
  git.repository = false
  guard git.reply() is Unavailable(reason) else { fail("available") }
  assert_true(reason.has_prefix("The folder is not a Git repository"))
}

///|
test "Unavailable repository: a failure of git gives no partial list" {
  let git = FakeGit()
  let tip = sha('3')
  git.branches = branch_line("refs/heads/feat/w", tip, base_seconds + 5L)
  git.base_changes = "openspec/changes/add-w\n"
  git.folder_times["openspec/changes/add-w/"] = "\{base_seconds}\n"
  git.failing = Some("rev-list")
  guard git.reply() is Unavailable(reason) else { fail("available") }
  assert_eq(reason, "git rev-list failed: fatal: bad object")
}

///|
test "Unavailable repository: a failure of cat-file fails without partial list" {
  let git = FakeGit()
  git.base_changes = "openspec/changes/add-v\n"
  git.folder_times["openspec/changes/add-v/"] = "\{base_seconds}\n"
  git.files["\{base_sha}:openspec/changes/add-v/tasks.md"] = "- [x] 1\n"
  git.failing = Some("cat-file")
  guard git.reply() is Unavailable(reason) else { fail("available") }
  assert_eq(reason, "git cat-file failed: fatal: bad object")
}

///|
test "Tasks of a run: a missing tasks.md is handled via cat-file --batch missing line" {
  let git = FakeGit()
  git.base_changes = "openspec/changes/add-u\n"
  git.folder_times["openspec/changes/add-u/"] = "\{base_seconds}\n"
  // With 0 of 0 tasks the change is idle, so it is parked (spec "Parked by
  // idle time").
  let report = report_of(git.reply())
  assert_eq(report.parked.map(run => run.name().to_string()), ["add-u"])
  assert_false(git.calls.iter().any(call => call.0.get(0) == Some("show")))
}

///|
test "each git call has the fixed settings and paths after --" {
  let git = FakeGit()
  let seen : Array[@core.ToolCall] = []
  let folder = @core.FolderPath::FolderPath("/repo", Linux)
  let base = git.run(@core.base_plan(folder).then(base => Done(base))).unwrap()
  let plans = @core.candidate_plan(folder, base.tip)
  for plan in plans {
    match plan {
      Run(call, _) => seen.push(call)
      _ => fail("not a call")
    }
  }
  for call in seen {
    assert_eq(call.args[0], "--no-optional-locks")
    assert_eq(call.args[1:7].iter().collect(), [
      "-c", "core.quotePath=true", "-c", "log.showSignature=false", "-c", "color.ui=false",
    ])
  }
  let ls_tree = seen[1].args.iter().collect()
  assert_eq(ls_tree[ls_tree.length() - 2:].iter().collect(), [
    "--", "openspec/changes/",
  ])
}

///|
test "Parked by idle time: an old branch gets only the rev-list check, never log or cat-file" {
  let git = FakeGit()
  let old_tip = sha('4')
  let new_tip = sha('5')
  // The old branch is 5 days older than the request; the new one is not.
  git.branches = branch_line(
      "refs/heads/feat/old",
      old_tip,
      base_seconds - 5L * 24L * 3600L,
    ) +
    branch_line("refs/heads/feat/new", new_tip, base_seconds + 5L)
  git.logs[old_tip] = commit_text(
    old_tip,
    base_seconds - 5L * 24L * 3600L,
    "openspec/changes/add-o/proposal.md",
    9000,
  )
  git.logs[new_tip] = commit_text(new_tip, base_seconds + 5L, "src/a.mbt", 3)
  let report = report_of(git.reply())
  assert_eq(report.runs.map(run => run.name.to_string()), ["feat/new"])
  assert_eq(report.parked.length(), 1)
  assert_eq(report.parked[0].reason, Idle)
  assert_eq(report.parked[0].branch().map(b => b.to_string()), Some("feat/old"))
  let reads_of_old = git.calls.filter(call => {
    call.0.contains(old_tip) || call.1.contains(old_tip)
  })
  assert_eq(reads_of_old.map(call => call.0[0]), ["rev-list"])
}

///|
test "Parked by idle time: an orphan parked branch is no parked run" {
  let git = FakeGit()
  let tip = sha('6')
  git.branches = branch_line(
    "refs/heads/evidence/screens",
    tip,
    base_seconds - 9L * 24L * 3600L,
  )
  git.orphans.push(tip)
  let report = report_of(git.reply())
  assert_eq(report.runs.length(), 0)
  assert_eq(report.parked.length(), 0)
}

///|
test "Parked by idle time: idle change on the base" {
  let git = FakeGit()
  git.base_changes = "openspec/changes/add-docx-format-adapter\n"
  git.folder_times["openspec/changes/add-docx-format-adapter/"] = "\{base_seconds}\n"
  let text = StringBuilder()
  for _ in 0..<15 {
    text.write_string("- [ ] open\n")
  }
  git.files["\{base_sha}:openspec/changes/add-docx-format-adapter/tasks.md"] = text.to_string()
  let report = report_of(git.reply())
  assert_eq(report.runs.length(), 0)
  assert_eq(report.parked.length(), 1)
  assert_eq(
    report.parked[0].subject,
    BaseChange(@app.ChangeName::ChangeName("add-docx-format-adapter")),
  )
  assert_eq(report.parked[0].reason, Idle)
}
