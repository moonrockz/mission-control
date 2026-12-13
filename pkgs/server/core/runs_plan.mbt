// The reads of the runs of a project and the fold of their answers into the
// reply of `list_runs` (design RUN-2, RUN-4). The plans are pure `Inquiry`
// values. The shell runs the inquiries of one phase at the same time, and
// then folds the answers.
//
// The order of the reads:
//
// 1. `base_ref_plan`: resolves the base reference (`origin/HEAD`,
//    `origin/main`, or `main`), its tip object ID, and its tip committer time
//    in one `git for-each-ref` call.
// 2. In parallel:
//    - `base_time_plan`: reads the reflog update time of the base (falling
//      back to the tip committer time from step 1 with no extra call).
//    - `candidate_plan`: lists unmerged branches (`git for-each-ref`) and base
//      change folders (`git ls-tree`).
// 3. `RunCandidates::park`: partitions parked branches from pull requests and
//    tip committer time only (design RUN-6).
// 4. `branch_batch_plan`:
//    - one `git rev-list --parents --timestamp --stdin` call for all candidate
//      branch tips (active and parked) to check merge bases and build exact
//      per-branch `--date-order` non-merge commit lists;
//    - one `git log --no-merges --numstat --stdin --` call for live active
//      branches only (never parked, orphan, or merge-only branches).
// 5. `final_facts_plan`: in parallel, one `git cat-file --batch` call for all
//    needed `tasks.md` blobs (active branches and unclaimed base changes) and
//    one `git log -1` call per unclaimed base change folder.
// 6. `assemble_run_facts` and `fold_runs`: produce the `ProjectRuns` reply.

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
/// The resolved base reference before reading its reflog update time.
#derive(Eq, Debug)
pub(all) struct BaseRef {
  /// The name of the reference, such as `origin/main`.
  name : @app.LineName
  tip : @app.RevisionId
  /// The committer time of `tip`, used when the reference has no reflog.
  tip_committed_at : @app.UnixMillis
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
/// A call of `git` in `folder` with the fixed settings, `args`, optional
/// standard input, and expected output mode.
fn git_call(
  folder : FolderPath,
  args : ArrayView[String],
  stdin~ : String = "",
  output~ : ToolOutput = Text,
) -> ToolCall {
  ToolCall(
    program=ToolName::git(),
    args=ReadOnlyArray::from_array([..git_settings, ..args]),
    cwd=folder,
    stdin~,
    output~,
  )
}

///|
/// Runs `git` and gives its answer.
fn git_answer(
  folder : FolderPath,
  args : ArrayView[String],
  stdin~ : String = "",
  output~ : ToolOutput = Text,
) -> Inquiry[ToolAnswer] {
  Run(git_call(folder, args, stdin~, output~), answer => Done(answer))
}

///|
/// The failure of a call of the Git `command` with an answer that is not
/// expected.
fn git_failure(command : String, answer : ToolAnswer) -> RunsUnavailable {
  let detail = match answer {
    NotInstalled => "git is not installed"
    TimedOut => "git timed out"
    Failed(reason) => reason
    Exited(code~, stderr~, ..) | ExitedBytes(code~, stderr~, ..) => {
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
/// Resolves the base reference in `folder` (`refs/remotes/origin/HEAD`,
/// `origin/main`, or `main`), its tip commit, and the tip committer time in
/// one `git for-each-ref` call (spec "Base reference").
pub fn base_ref_plan(
  folder : FolderPath,
) -> Inquiry[Result[BaseRef, RunsUnavailable]] {
  git_answer(folder, [
    "for-each-ref", "--format=%(refname)%09%(symref:short)%09%(objectname)%09%(objecttype)%09%(committerdate:unix)",
    "refs/remotes/origin/HEAD", "refs/remotes/origin/main", "refs/heads/main",
  ]).map(answer => {
    match answer {
      Exited(code=0, stdout~, ..) => parse_base_ref(stdout)
      Exited(stderr~, ..) => {
        let trimmed = stderr.trim().to_owned()
        if trimmed.to_lower().contains("not a git repository") {
          Err(NotRepository(trimmed))
        } else {
          Err(git_failure("for-each-ref", answer))
        }
      }
      other => Err(git_failure("for-each-ref", other))
    }
  })
}

///|
/// Parses the output of `base_ref_plan`'s `git for-each-ref` call and picks
/// the highest-priority valid commit reference (`origin/HEAD` symref, then
/// `origin/main`, then `main`).
fn parse_base_ref(text : String) -> Result[BaseRef, RunsUnavailable] {
  let mut origin_head : BaseRef? = None
  let mut origin_main : BaseRef? = None
  let mut local_main : BaseRef? = None
  for line in lines_of(text) {
    guard line.split("\t").collect()
      is [refname, symref_short, objectname, objecttype, date] else {
      return Err(BadOutput(command="for-each-ref", detail=line))
    }
    if objecttype != "commit" {
      continue
    }
    let (slot, raw_name) = match refname {
      "refs/remotes/origin/HEAD" => {
        if symref_short.is_empty() {
          continue
        }
        (0, symref_short.to_owned())
      }
      "refs/remotes/origin/main" => (1, "origin/main")
      "refs/heads/main" => (2, "main")
      _ => continue
    }
    let tip = @app.RevisionId::RevisionId(objectname.to_owned()) catch {
      _ => return Err(BadOutput(command="for-each-ref", detail=line))
    }
    let name = @app.LineName::LineName(raw_name) catch {
      _ =>
        return Err(
          BadOutput(command="for-each-ref", detail="the name \{raw_name}"),
        )
    }
    guard millis_of_seconds(date) is Some(tip_committed_at) else {
      return Err(BadOutput(command="for-each-ref", detail=line))
    }
    let candidate : BaseRef = { name, tip, tip_committed_at, }
    match slot {
      0 => origin_head = Some(candidate)
      1 => origin_main = Some(candidate)
      _ => local_main = Some(candidate)
    }
  }
  match (origin_head, origin_main, local_main) {
    (Some(found), _, _) | (None, Some(found), _) | (None, None, Some(found)) =>
      Ok(found)
    (None, None, None) => Err(NoBase)
  }
}

///|
/// The time of the last update of `base_ref` from its reflog, such as
/// `origin/main@{1796839893}`, or the committer time of its tip from
/// `base_ref` when the reference has no reflog.
pub fn base_time_plan(
  folder : FolderPath,
  base_ref : BaseRef,
) -> Inquiry[Result[RunsBase, RunsUnavailable]] {
  git_answer(folder, [
    "reflog",
    "-1",
    "--date=unix",
    "--format=%gd",
    base_ref.name.to_string(),
    "--",
  ]).map(answer => {
    match answer {
      Exited(code=0, stdout~, ..) => {
        let text = stdout.trim().to_owned()
        if text.is_empty() {
          Ok({
            name: base_ref.name,
            tip: base_ref.tip,
            updated_at: base_ref.tip_committed_at,
            time_source: TipCommit,
          })
        } else {
          match reflog_seconds(text) {
            Some(updated_at) =>
              Ok({
                name: base_ref.name,
                tip: base_ref.tip,
                updated_at,
                time_source: Reflog,
              })
            None => Err(BadOutput(command="reflog", detail=text))
          }
        }
      }
      other => Err(git_failure("reflog", other))
    }
  })
}

///|
/// The base of the runs in `folder`: the reference that `origin/HEAD` points
/// to, or `origin/main`, or `main`, with the time of its last update (spec
/// "Base reference", design RUN-4).
pub fn base_plan(
  folder : FolderPath,
) -> Inquiry[Result[RunsBase, RunsUnavailable]] {
  base_ref_plan(folder).then(res => {
    match res {
      Ok(base_ref) => base_time_plan(folder, base_ref)
      Err(failure) => Done(Err(failure))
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
  base_tip : @app.RevisionId,
) -> Array[Inquiry[Result[CandidateFact, RunsUnavailable]]] {
  [
    git_answer(folder, [
      "for-each-ref",
      "--no-merged=\{base_tip}",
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
      base_tip.to_string(),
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
/// An active branch with its ordered non-merge commits after the base and the
/// changes named by those commits.
#derive(Eq, Debug)
pub(all) struct ActiveBranchCommits {
  branch : BranchTip
  commits : ReadOnlyArray[@runs.Commit]
  changes : ReadOnlyArray[@app.ChangeName]
}

///|
/// Result of the batched branch graph and commit-log phase.
#derive(Eq, Debug)
pub(all) struct BranchBatch {
  active : ReadOnlyArray[ActiveBranchCommits]
  parked : ReadOnlyArray[ParkedBranch]
  no_runs : ReadOnlyArray[@app.LineName]
  /// Base changes not named by any active branch run.
  unclaimed_base_changes : ReadOnlyArray[@app.ChangeName]
}

///|
/// What one inquiry of `final_facts_plan` gives.
#derive(Eq, Debug)
pub(all) enum FinalFact {
  /// Task counts for all requested `(commit, change)` `tasks.md` blobs read in
  /// one `git cat-file --batch` call.
  TasksBatch(ReadOnlyArray[(@runs.TasksFileKey, @app.ChangeTasks)])
  /// Committer time of the last commit on the base that changed an unclaimed
  /// base change folder.
  BaseChangeTime(change~ : @app.ChangeName, last_commit_at~ : @app.UnixMillis)
}

///|
/// What one run read produces for `fold_runs`.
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
/// Reads the commit graph for all candidate branches in one `git rev-list`
/// call (checking merge bases and excluding orphans and merge-only branches),
/// then reads commit diffs for live active branches only in one `git log`
/// call. Parked branches never reach `git log`.
pub fn branch_batch_plan(
  folder : FolderPath,
  base_tip : @app.RevisionId,
  candidates : RunCandidates,
) -> Inquiry[Result[BranchBatch, RunsUnavailable]] {
  if candidates.branches.is_empty() && candidates.parked.is_empty() {
    return Done(
      Ok({
        active: [],
        parked: [],
        no_runs: [],
        unclaimed_base_changes: candidates.base_changes,
      }),
    )
  }
  let all_tips : Array[@app.RevisionId] = []
  for branch in candidates.branches {
    all_tips.push(branch.tip)
  }
  for parked in candidates.parked {
    all_tips.push(parked.branch.tip)
  }
  git_answer(
    folder,
    @runs.rev_list_arguments()[:],
    stdin=@runs.rev_list_stdin(base_tip, all_tips[:]),
  ).then(answer => {
    match answer {
      Exited(code=0, stdout~, ..) => {
        let graph = @runs.parse_rev_list(stdout) catch {
          BadRevListLine(line) =>
            return Done(Err(BadOutput(command="rev-list", detail=line)))
        }
        let parked_ok : Array[ParkedBranch] = []
        let no_runs : Array[@app.LineName] = []
        for parked in candidates.parked {
          if graph.has_merge_base(parked.branch.tip) {
            parked_ok.push(parked)
          } else {
            no_runs.push(parked.branch.name)
          }
        }
        let live : Array[(BranchTip, Array[@app.RevisionId])] = []
        for branch in candidates.branches {
          if !graph.has_merge_base(branch.tip) {
            no_runs.push(branch.name)
            continue
          }
          let commit_ids = graph.non_merge_commits_in_date_order(branch.tip)
          if commit_ids.is_empty() {
            no_runs.push(branch.name)
          } else {
            live.push((branch, commit_ids))
          }
        }
        if live.is_empty() {
          return Done(
            Ok({
              active: [],
              parked: ReadOnlyArray::from_array(parked_ok),
              no_runs: ReadOnlyArray::from_array(no_runs),
              unclaimed_base_changes: candidates.base_changes,
            }),
          )
        }
        let live_tips = live.map(item => item.0.tip)
        Run(
          ToolCall(
            program=ToolName::git(),
            args=ReadOnlyArray::from_array(
              ["--no-optional-locks", ..@runs.log_batch_arguments()],
            ),
            cwd=folder,
            stdin=@runs.rev_list_stdin(base_tip, live_tips[:]),
          ),
          log_answer => {
            match log_answer {
              Exited(code=0, stdout=log_out, ..) => {
                let parsed = @runs.parse_log(log_out) catch {
                  error =>
                    return Done(
                      Err(
                        BadOutput(command="log", detail=log_error_text(error)),
                      ),
                    )
                }
                let by_id : Map[@app.RevisionId, @runs.Commit] = Map([])
                for commit in parsed {
                  by_id[commit.id] = commit
                }
                let active : Array[ActiveBranchCommits] = []
                let named : Map[@app.ChangeName, Unit] = Map([])
                for item in live {
                  let (branch, commit_ids) = item
                  let commits : Array[@runs.Commit] = []
                  for id in commit_ids {
                    match by_id.get(id) {
                      Some(commit) => commits.push(commit)
                      None =>
                        return Done(
                          Err(
                            BadOutput(
                              command="log",
                              detail="missing commit \{id}",
                            ),
                          ),
                        )
                    }
                  }
                  let changes = @runs.changes_of(commits[:])
                  for change in changes {
                    named[change] = ()
                  }
                  active.push({
                    branch,
                    commits: ReadOnlyArray::from_array(commits),
                    changes: ReadOnlyArray::from_array(changes),
                  })
                }
                let unclaimed : Array[@app.ChangeName] = []
                for change in candidates.base_changes {
                  if !named.contains(change) {
                    unclaimed.push(change)
                  }
                }
                Done(
                  Ok({
                    active: ReadOnlyArray::from_array(active),
                    parked: ReadOnlyArray::from_array(parked_ok),
                    no_runs: ReadOnlyArray::from_array(no_runs),
                    unclaimed_base_changes: ReadOnlyArray::from_array(unclaimed),
                  }),
                )
              }
              other => Done(Err(git_failure("log", other)))
            }
          },
        )
      }
      other => Done(Err(git_failure("rev-list", other)))
    }
  })
}

///|
/// The final parallel reads after `branch_batch_plan`: one `git cat-file
/// --batch` inquiry for all needed `tasks.md` blobs (active branches and
/// unclaimed base changes), plus one `git log -1` inquiry per unclaimed base
/// change folder.
pub fn final_facts_plan(
  folder : FolderPath,
  base_tip : @app.RevisionId,
  batch : BranchBatch,
) -> Array[Inquiry[Result[FinalFact, RunsUnavailable]]] {
  let requests : Array[@runs.TasksFileKey] = []
  let seen : Map[@runs.TasksFileKey, Unit] = Map([])
  for item in batch.active {
    for change in item.changes {
      let key : @runs.TasksFileKey = { commit: item.branch.tip, change, }
      if !seen.contains(key) {
        seen[key] = ()
        requests.push(key)
      }
    }
  }
  for change in batch.unclaimed_base_changes {
    let key : @runs.TasksFileKey = { commit: base_tip, change, }
    if !seen.contains(key) {
      seen[key] = ()
      requests.push(key)
    }
  }
  let plans : Array[Inquiry[Result[FinalFact, RunsUnavailable]]] = []
  if !requests.is_empty() {
    plans.push(
      git_answer(
        folder,
        @runs.cat_file_batch_arguments()[:],
        stdin=@runs.cat_file_batch_stdin(requests[:]),
        output=RawBytes,
      ).map(answer => {
        match answer {
          ExitedBytes(code=0, stdout~, ..) => {
            let texts = @runs.parse_cat_file_batch(
              stdout,
              expected_count=requests.length(),
            ) catch {
              error =>
                return Err(
                  BadOutput(
                    command="cat-file",
                    detail=cat_file_error_text(error),
                  ),
                )
            }
            let pairs : Array[(@runs.TasksFileKey, @app.ChangeTasks)] = []
            for i in 0..<requests.length() {
              let key = requests[i]
              pairs.push((key, @runs.count_tasks(key.change, texts[i])))
            }
            Ok(TasksBatch(ReadOnlyArray::from_array(pairs)))
          }
          other => Err(git_failure("cat-file", other))
        }
      }),
    )
  }
  for change in batch.unclaimed_base_changes {
    plans.push(
      git_answer(folder, [
        "log",
        "-1",
        "--format=%ct",
        base_tip.to_string(),
        "--",
        "\{changes_folder}\{change}/",
      ]).map(answer => {
        match answer {
          Exited(code=0, stdout~, ..) =>
            match millis_of_seconds(stdout.trim()) {
              Some(last_commit_at) =>
                Ok(BaseChangeTime(change~, last_commit_at~))
              None => Err(BadOutput(command="log", detail=stdout))
            }
          other => Err(git_failure("log", other))
        }
      }),
    )
  }
  plans
}

///|
/// Assembles `RunFact` values for `fold_runs` from the batched branch reads
/// and final `tasks.md` / base-change time facts.
pub fn assemble_run_facts(
  base_tip : @app.RevisionId,
  batch : BranchBatch,
  final_facts : ArrayView[FinalFact],
) -> Array[RunFact] {
  let tasks_by_key : Map[@runs.TasksFileKey, @app.ChangeTasks] = Map([])
  let base_times : Map[@app.ChangeName, @app.UnixMillis] = Map([])
  for fact in final_facts {
    match fact {
      TasksBatch(pairs) =>
        for pair in pairs {
          tasks_by_key[pair.0] = pair.1
        }
      BaseChangeTime(change~, last_commit_at~) =>
        base_times[change] = last_commit_at
    }
  }
  let facts : Array[RunFact] = []
  for item in batch.active {
    let tasks = item.changes
      .iter()
      .map(change => {
        tasks_by_key
        .get({ commit: item.branch.tip, change, })
        .unwrap_or(@app.ChangeTasks::no_file(change))
      })
      .collect()
    facts.push(
      BranchRead(
        branch=item.branch,
        commits=item.commits,
        tasks=ReadOnlyArray::from_array(tasks),
      ),
    )
  }
  for parked in batch.parked {
    facts.push(ParkedBranchRead(parked))
  }
  for name in batch.no_runs {
    facts.push(NoRun(name))
  }
  for change in batch.unclaimed_base_changes {
    if base_times.get(change) is Some(last_commit_at) {
      let tasks = tasks_by_key
        .get({ commit: base_tip, change, })
        .unwrap_or(@app.ChangeTasks::no_file(change))
      facts.push(BaseChangeRead(tasks~, last_commit_at~))
    }
  }
  facts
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
/// A human-readable description of a `git cat-file --batch` parse error.
fn cat_file_error_text(error : @runs.CatFileError) -> String {
  match error {
    BadHeader(line) => "bad batch header: \{line}"
    TruncatedBody(expected~, remaining~) =>
      "truncated object body: expected \{expected} bytes, got \{remaining}"
    MissingTrailingNewline => "missing newline after object body"
    CountMismatch(expected~, actual~) =>
      "expected \{expected} objects, got \{actual}"
  }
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
pub extend BaseRef with Eq::{not_equal, equal}

///|
pub extend BaseRef with @debug.Debug::{to_repr}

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
pub extend ActiveBranchCommits with Eq::{not_equal, equal}

///|
pub extend ActiveBranchCommits with @debug.Debug::{to_repr}

///|
pub extend BranchBatch with Eq::{not_equal, equal}

///|
pub extend BranchBatch with @debug.Debug::{to_repr}

///|
pub extend FinalFact with Eq::{not_equal, equal}

///|
pub extend FinalFact with @debug.Debug::{to_repr}

///|
pub extend RunFact with Eq::{not_equal, equal}

///|
pub extend RunFact with @debug.Debug::{to_repr}

///|
/// Restrict the ref walk itself. Never read unrelated tips or base change folders.
pub fn tracked_candidate_plan(
  folder : FolderPath,
  base : @app.RevisionId,
  tips : ReadOnlyArray[(@app.LineName, @app.RevisionId)],
) -> Array[Inquiry[Result[CandidateFact, RunsUnavailable]]] {
  if tips.is_empty() {
    return []
  }
  let names = tips.map(t => "refs/heads/" + t.0.to_string())
  return [
    git_answer(
      folder,
      [
        "for-each-ref",
        "--no-merged=\{base}",
        "--format=%(refname)%09%(objectname)%09%(committerdate:unix)",
        ..names,
      ],
    ).map(result => {
      guard result is Exited(code=0, stdout~, ..) else {
        return Err(git_failure("for-each-ref", result))
      }
      let branches = parse_branches(stdout) catch {
        BadLine(line) =>
          return Err(BadOutput(command="for-each-ref", detail=line))
      }
      Ok(
        Branches(
          branches.filter(b => {
            tips.iter().any(t => t.0 == b.name && t.1 == b.tip)
          }),
        ),
      )
    }),
  ]
}

///|
pub fn GitHubReport::tracked(
  self : GitHubReport,
  names : ReadOnlyArray[@app.LineName],
) -> GitHubReport {
  match self {
    Unknown(_) => self
    Known(adapter~, open~, merges~) =>
      Known(
        adapter~,
        open=open.filter(pr => {
          !pr.cross_repository && names.contains(pr.pull_request.head_branch)
        }),
        merges=merges.filter(pr => {
          !pr.cross_repository && names.contains(pr.head_branch)
        }),
      )
  }
}
