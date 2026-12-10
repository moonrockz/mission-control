// The reads of the runs of a project and the fold of their answers into the
// reply of `list_runs` (design RUN-2, RUN-4). The plans are pure `Inquiry`
// values. The shell runs the inquiries of one phase at the same time, and
// then folds the answers.
//
// The order of the reads:
//
// 1. `base_plan`: the base and the time of its last update, one call after
//    the other, because each later read needs the object ID of the base.
// 2. `candidate_plan`: the branches with commits after the base, and the
//    change folders of the base.
// 3. `RunCandidates::park`: the branches that are parked, from the pull
//    requests and the time of the tip only (design RUN-6).
// 4. `run_fact_plan`: one inquiry for each branch and for each change of the
//    base. A parked branch gets only `git merge-base`.
// 5. `fold_runs`: the reply.

///|
/// The settings of each `git` call. A setting of the user cannot change the
/// output that the rules parse, and no call takes an optional lock of the
/// repository.
let git_settings : ReadOnlyArray[String] = [
  "--no-optional-locks", "-c", "core.quotePath=true", "-c", "log.showSignature=false",
  "-c", "color.ui=false",
]

///|
/// The folder of the OpenSpec changes, with `/` at its end: without it,
/// `git ls-tree` lists only the folder and no change in it.
let changes_folder : String = "openspec/changes/"

///|
/// Why the runs of a project are not available.
#derive(Eq, Debug)
pub(all) enum RunsUnavailable {
  /// The folder is not a Git repository. The text is the message of Git.
  NotRepository(String)
  /// The repository has no `origin/HEAD`, no `origin/main` and no `main`.
  NoBase
  /// A call of Git failed. `command` is the Git command, such as `log`.
  GitFailed(command~ : String, detail~ : String)
  /// Git gave output that the rules cannot read.
  BadOutput(command~ : String, detail~ : String)
}

///|
/// The reason, for people.
pub fn RunsUnavailable::reason(self : RunsUnavailable) -> String {
  match self {
    NotRepository(detail) => "The folder is not a Git repository: \{detail}"
    NoBase =>
      "The base reference is missing: the repository has no origin/HEAD, no origin/main and no main."
    GitFailed(command~, detail~) => "git \{command} failed: \{detail}"
    BadOutput(command~, detail~) =>
      "git \{command} gave output that is not correct: \{detail}"
  }
}

///|
/// The base of the runs of a project: its name, the object ID of its tip, and
/// the time of its last update.
#derive(Eq, Debug)
pub(all) struct RunsBase {
  /// The name of the reference, such as `origin/main`.
  name : @app.LineName
  tip : @app.RevisionId
  updated_at : @app.UnixMillis
  /// Where `updated_at` comes from: the reflog of the reference, or the
  /// committer time of its tip when the reference has no reflog.
  time_source : @app.BaseTimeSource
}

///|
/// A branch that can be a run: a local branch or a branch of `origin` with
/// commits that are not in the base.
#derive(Eq, Debug)
pub(all) struct BranchTip {
  /// The name with no `origin/`, such as `feat/a` for `origin/feat/a`.
  name : @app.LineName
  tip : @app.RevisionId
  /// The committer time of the tip.
  committed_at : @app.UnixMillis
}

///|
/// A call of `git` in `folder` with the fixed settings and `args`.
fn git_call(folder : FolderPath, args : ArrayView[String]) -> ToolCall {
  {
    program: ToolName::git(),
    args: ReadOnlyArray::from_array([..git_settings, ..args]),
    cwd: folder,
  }
}

///|
/// Runs `git` and gives its answer.
fn git_answer(
  folder : FolderPath,
  args : ArrayView[String],
) -> Inquiry[ToolAnswer] {
  Run(git_call(folder, args), answer => Done(answer))
}

///|
/// The failure of a call of the Git `command` with an answer that is not
/// expected.
fn git_failure(command : String, answer : ToolAnswer) -> RunsUnavailable {
  let detail = match answer {
    NotInstalled => "git is not installed"
    TimedOut => "git timed out"
    Failed(reason) => reason
    Exited(code~, stderr~, ..) => {
      let text = stderr.trim().to_owned()
      if text.is_empty() {
        "git exited with code \{code}"
      } else {
        text
      }
    }
  }
  GitFailed(command~, detail~)
}

///|
/// A count of seconds: 1 to 12 digits, in milliseconds.
fn millis_of_seconds(text : StringView) -> @app.UnixMillis? {
  guard !text.is_empty() &&
    text.length() <= 12 &&
    text.iter().all(c => c is ('0'..<='9')) else {
    return None
  }
  let seconds = text
    .iter()
    .fold(init=0L, (sum, c) => sum * 10L + (c.to_int() - '0').to_int64())
  Some(@app.UnixMillis::UnixMillis(seconds * 1000L)) catch {
    _ => None
  }
}

///|
/// The base of the runs in `folder`: the reference that `origin/HEAD` points
/// to, or `origin/main`, or `main`, with the time of its last update (spec
/// "Base reference", design RUN-4).
pub fn base_plan(
  folder : FolderPath,
) -> Inquiry[Result[RunsBase, RunsUnavailable]] {
  git_answer(folder, ["rev-parse", "--git-dir"]).then(answer => {
    match answer {
      Exited(code=0, ..) =>
        git_answer(folder, [
          "symbolic-ref", "--quiet", "--short", "refs/remotes/origin/HEAD",
        ]).then(answer => {
          match answer {
            Exited(code=0, stdout~, ..) => {
              let names = [stdout.trim().to_owned(), "origin/main", "main"]
              verify_base(folder, names.filter(name => !name.is_empty()), 0)
            }
            Exited(code=1, ..) =>
              verify_base(folder, ["origin/main", "main"], 0)
            other => Done(Err(git_failure("symbolic-ref", other)))
          }
        })
      Exited(stderr~, ..) => Done(Err(NotRepository(stderr.trim().to_owned())))
      other => Done(Err(git_failure("rev-parse", other)))
    }
  })
}

///|
/// The first name of `names` from `index` that names a commit, with the time
/// of its last update.
fn verify_base(
  folder : FolderPath,
  names : Array[String],
  index : Int32,
) -> Inquiry[Result[RunsBase, RunsUnavailable]] {
  guard names.get(index) is Some(name) else { return Done(Err(NoBase)) }
  git_answer(folder, ["rev-parse", "--verify", "--quiet", "\{name}^{commit}"]).then(answer => {
      match answer {
        Exited(code=0, stdout~, ..) => {
          let tip = @app.RevisionId::RevisionId(stdout.trim().to_owned()) catch {
            _ => return Done(Err(BadOutput(command="rev-parse", detail=stdout)))
          }
          let line = @app.LineName::LineName(name) catch {
            _ =>
              return Done(
                Err(
                  BadOutput(command="symbolic-ref", detail="the name \{name}"),
                ),
              )
          }
          base_time(folder, line, tip)
        }
        Exited(code=1, ..) => verify_base(folder, names, index + 1)
        other => Done(Err(git_failure("rev-parse", other)))
      }
    },
  )
}

///|
/// The time of the last update of the base from its reflog, such as
/// `origin/main@{1796839893}`, or the committer time of its tip when it has
/// no reflog.
fn base_time(
  folder : FolderPath,
  name : @app.LineName,
  tip : @app.RevisionId,
) -> Inquiry[Result[RunsBase, RunsUnavailable]] {
  git_answer(folder, [
    "reflog",
    "-1",
    "--date=unix",
    "--format=%gd",
    name.to_string(),
    "--",
  ]).then(answer => {
    match answer {
      Exited(code=0, stdout~, ..) => {
        let text = stdout.trim().to_owned()
        if text.is_empty() {
          git_answer(folder, [
            "log",
            "-1",
            "--format=%ct",
            tip.to_string(),
            "--",
          ]).map(answer => {
            match answer {
              Exited(code=0, stdout~, ..) =>
                match millis_of_seconds(stdout.trim()) {
                  Some(updated_at) =>
                    Ok({ name, tip, updated_at, time_source: TipCommit, })
                  None => Err(BadOutput(command="log", detail=stdout))
                }
              other => Err(git_failure("log", other))
            }
          })
        } else {
          match reflog_seconds(text) {
            Some(updated_at) =>
              Done(Ok({ name, tip, updated_at, time_source: Reflog, }))
            None => Done(Err(BadOutput(command="reflog", detail=text)))
          }
        }
      }
      other => Done(Err(git_failure("reflog", other)))
    }
  })
}

///|
/// The time inside the last `@{...}` of a reflog selector.
fn reflog_seconds(text : String) -> @app.UnixMillis? {
  guard text.rev_find("@{") is Some(start) && text.has_suffix("}") else {
    return None
  }
  millis_of_seconds(text[start + 2:text.length() - 1])
}

///|
/// What one inquiry of `candidate_plan` gives.
#derive(Eq, Debug)
pub(all) enum CandidateFact {
  /// The branches with commits that are not in the base.
  Branches(ReadOnlyArray[BranchTip])
  /// The change folders in `openspec/changes/` of the base.
  BaseChanges(ReadOnlyArray[@app.ChangeName])
}

///|
/// The independent reads after the base: the branches with commits after the
/// base, and the change folders of the base.
pub fn candidate_plan(
  folder : FolderPath,
  base : RunsBase,
) -> Array[Inquiry[Result[CandidateFact, RunsUnavailable]]] {
  [
    git_answer(folder, [
      "for-each-ref",
      "--no-merged=\{base.tip}",
      "--format=%(refname)%09%(objectname)%09%(committerdate:unix)",
      "refs/heads",
      "refs/remotes/origin",
    ]).map(answer => {
      match answer {
        Exited(code=0, stdout~, ..) =>
          Ok(Branches(parse_branches(stdout))) catch {
            BadLine(line) => Err(BadOutput(command="for-each-ref", detail=line))
          }
        other => Err(git_failure("for-each-ref", other))
      }
    }),
    git_answer(folder, [
      "ls-tree",
      "-d",
      "--name-only",
      base.tip.to_string(),
      "--",
      changes_folder,
    ]).map(answer => {
      match answer {
        Exited(code=0, stdout~, ..) =>
          Ok(BaseChanges(parse_change_folders(stdout)))
        other => Err(git_failure("ls-tree", other))
      }
    }),
  ]
}

///|
/// Raised for a line of output that the rules cannot read.
priv suberror BadLine {
  BadLine(String)
}

///|
/// The lines of `text` with no end of line, and with no empty line.
fn lines_of(text : String) -> Array[String] {
  text
  .split("\n")
  .map(line => {
    if line.has_suffix("\r") {
      line[:line.length() - 1].to_owned()
    } else {
      line.to_owned()
    }
  })
  .filter(line => !line.is_empty())
  .collect()
}

///|
/// Parses the output of `git for-each-ref` with the format of
/// `candidate_plan`. A local branch and the branch of `origin` with the same
/// name give one branch, with the tip of the later commit. `origin/HEAD` is no
/// branch. The branches are in the order of their names.
fn parse_branches(text : String) -> ReadOnlyArray[BranchTip] raise BadLine {
  let by_name : Map[String, BranchTip] = Map([])
  for line in lines_of(text) {
    guard line.split("\t").collect() is [refname, objectname, date] else {
      raise BadLine(line)
    }
    let name = if refname.strip_prefix("refs/heads/") is Some(name) {
      name.to_owned()
    } else if refname.strip_prefix("refs/remotes/origin/") is Some(name) {
      if name == "HEAD" {
        continue
      }
      name.to_owned()
    } else {
      raise BadLine(line)
    }
    guard millis_of_seconds(date) is Some(committed_at) else {
      raise BadLine(line)
    }
    let tip = @app.RevisionId::RevisionId(objectname.to_owned()) catch {
      _ => raise BadLine(line)
    }
    let line_name = @app.LineName::LineName(name) catch {
      _ => raise BadLine(line)
    }
    let branch = { name: line_name, tip, committed_at, }
    match by_name.get(name) {
      Some(other) if other.committed_at >= committed_at => ()
      _ => by_name[name] = branch
    }
  }
  let branches = by_name.values().collect()
  branches.sort_by((a, b) => Compare::compare(a.name, b.name))
  ReadOnlyArray::from_array(branches)
}

///|
/// Parses the output of `git ls-tree -d --name-only <base> -- openspec/changes/`.
/// The folder `archive` and a folder whose name is not a change name are no
/// change.
fn parse_change_folders(text : String) -> ReadOnlyArray[@app.ChangeName] {
  let changes : Array[@app.ChangeName] = []
  for line in lines_of(text) {
    guard @runs.unquote_path(line) is Some(path) &&
      path.strip_prefix(changes_folder) is Some(name) else {
      continue
    }
    let change = @app.ChangeName::ChangeName(name.to_owned()) catch {
      _ => continue
    }
    changes.push(change)
  }
  changes.sort()
  ReadOnlyArray::from_array(changes)
}

///|
/// A branch that the server parked before it read its commits.
#derive(Eq, Debug)
pub(all) struct ParkedBranch {
  branch : BranchTip
  reason : @app.ParkedReason
}

///|
/// The candidates of the runs after the reads of `candidate_plan`.
#derive(Eq, Debug)
pub(all) struct RunCandidates {
  /// The active branches. The server reads their commits.
  branches : ReadOnlyArray[BranchTip]
  /// The parked branches. The server reads only their merge base.
  parked : ReadOnlyArray[ParkedBranch]
  base_changes : ReadOnlyArray[@app.ChangeName]
}

///|
/// The candidates from the facts of `candidate_plan`, in any order.
pub fn RunCandidates::of(facts : ArrayView[CandidateFact]) -> RunCandidates {
  let branches : Array[BranchTip] = []
  let base_changes : Array[@app.ChangeName] = []
  for fact in facts {
    match fact {
      Branches(found) => branches.append(found.iter().collect())
      BaseChanges(found) => base_changes.append(found.iter().collect())
    }
  }
  {
    branches: ReadOnlyArray::from_array(branches),
    parked: [],
    base_changes: ReadOnlyArray::from_array(base_changes),
  }
}

///|
/// The candidates with each branch that is parked at the time `now` moved to
/// `parked`. The rule reads only the pull requests and the committer time of
/// the tip, so the server decides it before it reads the commits.
pub fn RunCandidates::park(
  self : RunCandidates,
  pull_requests : GitHubReport,
  now~ : @app.UnixMillis,
) -> RunCandidates {
  let active : Array[BranchTip] = []
  let parked : Array[ParkedBranch] = self.parked.iter().collect()
  for branch in self.branches {
    match
      @runs.parked_reason_of_branch(
        pull_requests.branch_pull_requests(branch.name),
        last_commit_at=branch.committed_at,
        now~,
      ) {
      Some(reason) => parked.push({ branch, reason, })
      None => active.push(branch)
    }
  }
  {
    branches: ReadOnlyArray::from_array(active),
    parked: ReadOnlyArray::from_array(parked),
    base_changes: self.base_changes,
  }
}

///|
/// What one inquiry of `run_fact_plan` gives.
#derive(Eq, Debug)
pub(all) enum RunFact {
  /// A branch with commits after the base that are not merge commits, and
  /// the tasks at its tip of each change that its commits name.
  BranchRead(
    branch~ : BranchTip,
    commits~ : ReadOnlyArray[@runs.Commit],
    tasks~ : ReadOnlyArray[@app.ChangeTasks],
  )
  /// A parked branch that has a merge base with the base.
  ParkedBranchRead(ParkedBranch)
  /// A branch that is no run: it has no merge base with the base, or only
  /// merge commits after the base.
  NoRun(@app.LineName)
  /// A change of the base, with its tasks at the base and the committer time
  /// of the last commit of the base that changed its folder.
  BaseChangeRead(tasks~ : @app.ChangeTasks, last_commit_at~ : @app.UnixMillis)
}

///|
/// The independent reads of each candidate: one inquiry for each branch and
/// one for each change of the base. A parked branch gets only `git
/// merge-base`. Each call names a commit by its object ID, so the name of a
/// branch never becomes an option.
pub fn run_fact_plan(
  folder : FolderPath,
  base : RunsBase,
  candidates : RunCandidates,
) -> Array[Inquiry[Result[RunFact, RunsUnavailable]]] {
  let plans = candidates.branches
    .iter()
    .map(branch => branch_plan(folder, base, branch))
    .collect()
  for parked in candidates.parked {
    plans.push(parked_plan(folder, base, parked))
  }
  for change in candidates.base_changes {
    plans.push(base_change_plan(folder, base, change))
  }
  plans
}

///|
/// The reads of one branch: its merge base, its commits after the base, and
/// the `tasks.md` at its tip of each change that its commits name.
fn branch_plan(
  folder : FolderPath,
  base : RunsBase,
  branch : BranchTip,
) -> Inquiry[Result[RunFact, RunsUnavailable]] {
  git_answer(folder, [
    "merge-base",
    base.tip.to_string(),
    branch.tip.to_string(),
  ]).then(answer => {
    match answer {
      Exited(code=0, ..) =>
        Run(
          {
            program: ToolName::git(),
            args: ReadOnlyArray::from_array(
              [
                "--no-optional-locks",
                ..@runs.log_arguments(base.tip, branch.tip),
              ],
            ),
            cwd: folder,
          },
          answer => {
            match answer {
              Exited(code=0, stdout~, ..) => {
                let commits = @runs.parse_log(stdout) catch {
                  error =>
                    return Done(
                      Err(
                        BadOutput(command="log", detail=log_error_text(error)),
                      ),
                    )
                }
                guard !commits.is_empty() else {
                  return Done(Ok(NoRun(branch.name)))
                }
                let changes = @runs.changes_of(commits[:])
                tasks_at(folder, branch.tip, changes).map(tasks => {
                  tasks.map(tasks => {
                    BranchRead(
                      branch~,
                      commits=ReadOnlyArray::from_array(commits),
                      tasks=ReadOnlyArray::from_array(tasks),
                    )
                  })
                })
              }
              other => Done(Err(git_failure("log", other)))
            }
          },
        )
      // Git gives exit code 1 when the commits have no common ancestor.
      Exited(code=1, ..) => Done(Ok(NoRun(branch.name)))
      other => Done(Err(git_failure("merge-base", other)))
    }
  })
}

///|
/// The read of one parked branch: only its merge base, so that a branch with
/// no common commit with the base stays out of the reply (spec "No reads of a
/// parked branch").
fn parked_plan(
  folder : FolderPath,
  base : RunsBase,
  parked : ParkedBranch,
) -> Inquiry[Result[RunFact, RunsUnavailable]] {
  git_answer(folder, [
    "merge-base",
    base.tip.to_string(),
    parked.branch.tip.to_string(),
  ]).map(answer => {
    match answer {
      Exited(code=0, ..) => Ok(ParkedBranchRead(parked))
      // Git gives exit code 1 when the commits have no common ancestor.
      Exited(code=1, ..) => Ok(NoRun(parked.branch.name))
      other => Err(git_failure("merge-base", other))
    }
  })
}

///|
/// The line of the output of `git log` that the parse could not read.
fn log_error_text(error : @runs.LogError) -> String {
  match error {
    FileBeforeCommit(line) => "a file before the first commit: \{line}"
    NotCommitLine(line) => "not a commit line: \{line}"
    NotNumstat(line) => "not a line of --numstat: \{line}"
  }
}

///|
/// The tasks of each change at `commit`. One call of `git ls-tree` lists the
/// `tasks.md` files that the commit has, and `git show` reads only those
/// files, so the rules read no error text of Git: a change with no `tasks.md`
/// has 0 of 0 tasks, and each failure of `git show` is a failure.
fn tasks_at(
  folder : FolderPath,
  commit : @app.RevisionId,
  changes : Array[@app.ChangeName],
) -> Inquiry[Result[Array[@app.ChangeTasks], RunsUnavailable]] {
  guard !changes.is_empty() else { return Done(Ok([])) }
  let paths = changes.map(change => @runs.tasks_path(change))
  git_answer(
    folder,
    ["ls-tree", "--name-only", commit.to_string(), "--", ..paths],
  ).then(answer => {
    match answer {
      Exited(code=0, stdout~, ..) => {
        let listed = lines_of(stdout).filter_map(line => {
          @runs.unquote_path(line)
        })
        read_tasks(folder, commit, changes, listed, 0, [])
      }
      other => Done(Err(git_failure("ls-tree", other)))
    }
  })
}

///|
/// The tasks of each change from `index`, one read after the other. `listed`
/// has the paths of the `tasks.md` files that the commit has.
fn read_tasks(
  folder : FolderPath,
  commit : @app.RevisionId,
  changes : Array[@app.ChangeName],
  listed : Array[String],
  index : Int32,
  done : Array[@app.ChangeTasks],
) -> Inquiry[Result[Array[@app.ChangeTasks], RunsUnavailable]] {
  guard changes.get(index) is Some(change) else { return Done(Ok(done)) }
  let path = @runs.tasks_path(change)
  guard listed.contains(path) else {
    return read_tasks(
      folder,
      commit,
      changes,
      listed,
      index + 1,
      [..done, @runs.count_tasks(change, None)],
    )
  }
  git_answer(folder, ["show", "--no-textconv", "\{commit}:\{path}"]).then(answer => {
    match answer {
      Exited(code=0, stdout~, ..) =>
        read_tasks(
          folder,
          commit,
          changes,
          listed,
          index + 1,
          [..done, @runs.count_tasks(change, Some(stdout))],
        )
      other => Done(Err(git_failure("show", other)))
    }
  })
}

///|
/// The reads of one change of the base: its `tasks.md` at the base, and the
/// committer time of the last commit of the base that changed its folder.
fn base_change_plan(
  folder : FolderPath,
  base : RunsBase,
  change : @app.ChangeName,
) -> Inquiry[Result[RunFact, RunsUnavailable]] {
  tasks_at(folder, base.tip, [change]).then(tasks => {
    match tasks {
      Err(failure) => Done(Err(failure))
      Ok(tasks) => {
        // `tasks_at` gives one count for each change that it gets.
        let tasks = tasks.get(0).unwrap_or(@app.ChangeTasks::no_file(change))
        git_answer(folder, [
          "log",
          "-1",
          "--format=%ct",
          base.tip.to_string(),
          "--",
          "\{changes_folder}\{change}/",
        ]).map(answer => {
          match answer {
            Exited(code=0, stdout~, ..) =>
              match millis_of_seconds(stdout.trim()) {
                Some(last_commit_at) =>
                  Ok(BaseChangeRead(tasks~, last_commit_at~))
                None => Err(BadOutput(command="log", detail=stdout))
              }
            other => Err(git_failure("log", other))
          }
        })
      }
    }
  })
}

///|
/// The reply of `list_runs` from the base, the facts of each candidate and the
/// pull requests, at the time `now`. A change of the base that a branch run
/// names is no run of its own. A parked branch, and a change of the base with
/// the health `Idle`, are parked runs. The runs are in the order of
/// `Run::compare`, and the parked runs in the order of `ParkedRun::compare`.
pub fn fold_runs(
  base : RunsBase,
  candidates : RunCandidates,
  facts : ArrayView[RunFact],
  pull_requests : GitHubReport,
  now~ : @app.UnixMillis,
) -> @app.ProjectRuns {
  let state = pull_requests.state()
  let runs : Array[@app.Run] = []
  let parked : Array[@app.ParkedRun] = []
  let named : Array[@app.ChangeName] = []
  try {
    for fact in facts {
      guard fact is ParkedBranchRead(branch) else { continue }
      parked.push(
        @app.ParkedRun::ParkedRun(
          subject=Branch(branch.branch.name),
          last_commit_at=branch.branch.committed_at,
          reason=branch.reason,
        ),
      )
    }
    for fact in facts {
      guard fact is BranchRead(branch~, commits~, tasks~) else { continue }
      let subject = @runs.Subject::of_branch(branch.name, commits[:])
      for change in subject.changes() {
        named.push(change)
      }
      let run_facts : @runs.RunFacts = {
        size: Some(@runs.size_of(commits[:])),
        tasks,
        base_changes: candidates.base_changes,
        pull_requests: state,
        pull_request: pull_requests.pull_request_of(branch.name),
        last_commit_at: branch.committed_at,
      }
      runs.push(subject.run(run_facts, now~))
    }
    for fact in facts {
      guard fact is BaseChangeRead(tasks~, last_commit_at~) &&
        !named.contains(tasks.change) else {
        continue
      }
      let run_facts : @runs.RunFacts = {
        size: None,
        tasks: [tasks],
        base_changes: candidates.base_changes,
        pull_requests: state,
        pull_request: None,
        last_commit_at,
      }
      let run = @runs.Subject::OnBase(tasks.change).run(run_facts, now~)
      match @runs.parked_of_base_change(run) {
        Some(idle) => parked.push(idle)
        None => runs.push(run)
      }
    }
    let report = @app.RunsReport::RunsReport(
      base=base.name,
      base_updated_at=base.updated_at,
      base_time_source=base.time_source,
      pull_requests=state,
      open_pull_requests=pull_requests.open_pull_requests(),
      runs=ReadOnlyArray::from_array(runs),
      parked=ReadOnlyArray::from_array(parked),
      recent_merges=pull_requests.recent_merges(now~),
    )
    Available(report)
  } catch {
    error => Unavailable("The runs do not fit their rules: \{error}")
  }
}

///|
pub extend RunsUnavailable with Eq::{not_equal, equal}

///|
pub extend RunsUnavailable with @debug.Debug::{to_repr}

///|
pub extend RunsBase with Eq::{not_equal, equal}

///|
pub extend RunsBase with @debug.Debug::{to_repr}

///|
pub extend BranchTip with Eq::{not_equal, equal}

///|
pub extend BranchTip with @debug.Debug::{to_repr}

///|
pub extend CandidateFact with Eq::{not_equal, equal}

///|
pub extend CandidateFact with @debug.Debug::{to_repr}

///|
pub extend ParkedBranch with Eq::{not_equal, equal}

///|
pub extend ParkedBranch with @debug.Debug::{to_repr}

///|
pub extend RunCandidates with Eq::{not_equal, equal}

///|
pub extend RunCandidates with @debug.Debug::{to_repr}

///|
pub extend RunFact with Eq::{not_equal, equal}

///|
pub extend RunFact with @debug.Debug::{to_repr}
