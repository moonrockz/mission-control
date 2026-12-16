// Native `WorkflowLedgerGitJournal` implementation backed by
// `moonrockz/eventing-git@0.6.0` (`add-workflow-ledger` Group 3, PUB-1).

///|
/// Native Git journal adapter wrapping `@eventing_git.Journal`.
pub struct NativeEventingGitJournal {}

///|
/// Constructs a `NativeEventingGitJournal`.
pub fn NativeEventingGitJournal::NativeEventingGitJournal() -> NativeEventingGitJournal {
  NativeEventingGitJournal::{ }
}

///|
/// Default workflow ledger Git journal on native hosts.
pub fn default_workflow_ledger_git_journal() -> &WorkflowLedgerGitJournal {
  NativeEventingGitJournal()
}

///|
fn map_eventing_git_error(err : Error) -> JournalAdapterError {
  match err {
    @eventing_git.GitError::InvalidBranch(b) => JournalInvalidBranch(branch=b)
    @eventing_git.GitError::InvalidAttempts(n) =>
      JournalInvalidAttempts(value=n)
    @eventing_git.GitError::CommandFailed(cmd, code) =>
      JournalCommandFailed(command=cmd, code~)
    @eventing_git.GitError::InvalidObject(detail) =>
      JournalInvalidObject(detail~)
    @eventing_git.GitError::LocalContention => JournalLocalContention
    @eventing_git.GitError::HistoryReplaced => JournalHistoryReplaced
    @journal.JournalError::EmptyBatch =>
      JournalInvalidRecord(detail="cannot append empty publication batch")
    @journal.JournalError::LimitExceeded(detail) =>
      JournalLimitExceeded(detail~)
    @journal.JournalError::InvalidRecord(detail) =>
      JournalInvalidRecord(detail~)
    @journal.JournalError::IdentityConflict(key) =>
      JournalIdentityConflict(key~)
    @journal.JournalError::ChangedPrefix(stream) =>
      JournalChangedPrefix(stream=stream.as_string())
    @journal.JournalError::Diverged => JournalDiverged
    other => JournalInvalidObject(detail=@debug.to_string(other))
  }
}

///|
fn open_eventing_git_journal(
  repo_dir : @core.FolderPath,
  branch : @workflow_ledger.JournalBranchName,
) -> @eventing_git.Journal raise JournalAdapterError {
  let git_branch = @eventing_git.Branch(branch.as_str()) catch {
    err => raise map_eventing_git_error(err)
  }
  @eventing_git.Journal(repo_dir.to_string(), git_branch)
}

///|
pub impl WorkflowLedgerGitJournal for NativeEventingGitJournal with fn adapter_available(
  _self,
) {
  Ok(())
}

///|
fn snapshot_from_eventing_revision(
  rev : @eventing_git.Revision,
) -> JournalRevisionSnapshot {
  let ids : Array[String] = []
  let mut total_i64 : Int64 = 0L
  let mut largest : Int32 = 0
  for arch in rev.archives {
    ids.push(arch.identity().hex())
    let sz = @utf8.encode(arch.encode()).length()
    total_i64 += sz.to_int64()
    if sz > largest {
      largest = sz
    }
  }
  let archive_bytes = if total_i64 > 2147483647L {
    2147483647
  } else {
    total_i64.to_int()
  }
  {
    commit_id: rev.commit_id(),
    history: rev.history,
    archive_count: rev.archives.length(),
    archive_bytes,
    largest_archive_bytes: largest,
    archive_ids: ReadOnlyArray::from_array(ids),
  }
}

///|
pub impl WorkflowLedgerGitJournal for NativeEventingGitJournal with fn published(
  _self,
  repo_dir~,
  branch~,
) {
  let j = open_eventing_git_journal(repo_dir, branch)
  let rev = j.published() catch { err => raise map_eventing_git_error(err) }
  snapshot_from_eventing_revision(rev)
}

///|
pub impl WorkflowLedgerGitJournal for NativeEventingGitJournal with fn pending(
  _self,
  repo_dir~,
  branch~,
) {
  let j = open_eventing_git_journal(repo_dir, branch)
  j.pending() catch {
    err => raise map_eventing_git_error(err)
  }
}

///|
pub impl WorkflowLedgerGitJournal for NativeEventingGitJournal with fn append(
  _self,
  repo_dir~,
  branch~,
  batch~,
) {
  let j = open_eventing_git_journal(repo_dir, branch)
  let receipt = j.append(batch) catch {
    err => raise map_eventing_git_error(err)
  }
  match receipt {
    Queued(b) => Queued(b)
    Published(e) => Published(e)
  }
}

///|
pub impl WorkflowLedgerGitJournal for NativeEventingGitJournal with fn sync(
  _self,
  repo_dir~,
  branch~,
  attempts~,
  replay~,
) {
  let j = open_eventing_git_journal(repo_dir, branch)
  let att = @eventing_git.Attempts(attempts) catch {
    err => raise map_eventing_git_error(err)
  }
  let res = j.sync(replay~, attempts=att) catch {
    err => raise map_eventing_git_error(err)
  }
  let outcome : JournalSyncOutcome = match res.outcome {
    Confirmed => Confirmed
    Deferred => Deferred
    Conflicted(conflicts) => Conflicted(conflicts)
  }
  {
    revision: snapshot_from_eventing_revision(res.revision),
    pending: res.pending,
    outcome,
  }
}
