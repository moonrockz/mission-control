// Native `WorkflowLedgerGitJournal` implementation backed by
// `moonrockz/eventing-git@0.6.0` (`add-workflow-ledger` Group 3, PUB-1).

///|
/// Native Git journal adapter wrapping `@eventing_git.Journal`.
pub struct NativeEventingGitJournal {
  priv non_governance_max_bytes : Int32
}

///|
/// Constructs a `NativeEventingGitJournal`. A test gives a smaller limit for the
/// bytes outside governance, so that it can go past the limit with little data.
pub fn NativeEventingGitJournal::NativeEventingGitJournal(
  non_governance_max_bytes~ : Int32 = @state_store.non_governance_max_bytes,
) -> NativeEventingGitJournal {
  { non_governance_max_bytes, }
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
fn parse_non_neg_int64_ascii(raw : String) -> Int64? {
  let trimmed = raw.trim().to_owned()
  if trimmed.is_empty() {
    return None
  }
  let mut acc = 0L
  let max_div_10 = 922337203685477580L
  for i in 0..<trimmed.length() {
    let cu = trimmed.code_unit_at(i).to_int()
    if cu < 48 || cu > 57 {
      return None
    }
    let digit = (cu - 48).to_int64()
    if acc > max_div_10 || (acc == max_div_10 && digit > 7L) {
      return None
    }
    acc = acc * 10L + digit
  }
  Some(acc)
}

///|
/// Reads remote archive count, total/largest byte sizes, and IDs from the
/// freshly fetched `origin` tip of `branch` (`git ls-remote` + `git ls-tree -l`),
/// falling back to `local_pub` when the remote branch does not exist yet.
async fn read_remote_archive_footprint(
  repo_dir : @core.FolderPath,
  branch : @workflow_ledger.JournalBranchName,
  local_pub : JournalRevisionSnapshot,
) -> (Int32, Int32, Int32, ReadOnlyArray[String]) noraise {
  let env : Map[String, String] = {
    "GIT_TERMINAL_PROMPT": "0",
    "GIT_NO_REPLACE_OBJECTS": "1",
  }
  let remote_ref = "refs/heads/" + branch.as_str()
  let ls_res : Result[(Int32, String), Error] = Ok(
    {
      let (code, out, _) = @process.collect_output(
        "git",
        [
          "-c", "core.hooksPath=/dev/null", "ls-remote", "--refs", "origin", remote_ref,
        ],
        cwd=repo_dir.to_string(),
        inherit_env=true,
        extra_env=env,
      )
      (code, out.text())
    },
  ) catch {
    err => Err(err)
  }
  let tip : String = match ls_res {
    Ok((0, text)) => {
      let line = text.trim().to_owned()
      if line.is_empty() {
        return (
          local_pub.archive_count,
          local_pub.archive_bytes,
          local_pub.largest_archive_bytes,
          local_pub.archive_ids,
        )
      }
      match line.split("\t").collect() {
        [oid, ..] => oid.trim().to_owned()
        _ => ""
      }
    }
    _ => ""
  }
  if tip.is_empty() {
    return (
      local_pub.archive_count,
      local_pub.archive_bytes,
      local_pub.largest_archive_bytes,
      local_pub.archive_ids,
    )
  }
  let tree_res : Result[(Int32, String), Error] = Ok(
    {
      let (code, out, _) = @process.collect_output(
        "git",
        ["-c", "core.hooksPath=/dev/null", "ls-tree", "-l", tip],
        cwd=repo_dir.to_string(),
        inherit_env=true,
        extra_env=env,
      )
      (code, out.text())
    },
  ) catch {
    err => Err(err)
  }
  guard tree_res is Ok((0, tree_text)) else {
    return (
      local_pub.archive_count,
      local_pub.archive_bytes,
      local_pub.largest_archive_bytes,
      local_pub.archive_ids,
    )
  }
  let mut count : Int32 = 0
  let mut total_i64 : Int64 = 0L
  let mut largest : Int32 = 0
  let ids : Array[String] = []
  for raw_line in tree_text.split("\n") {
    let line = raw_line.trim_end(chars="\r").to_owned()
    if line.is_empty() {
      continue
    }
    let parts = line.split("\t").collect()
    guard parts.length() == 2 else { continue }
    let meta = parts[0].to_owned()
    let path = parts[1].to_owned()
    if !path.has_prefix("a-") || !path.has_suffix(".json") || path.length() <= 7 {
      continue
    }
    let mut size_token = ""
    for tok in meta.split(" ") {
      let t = tok.trim().to_owned()
      if !t.is_empty() {
        size_token = t
      }
    }
    guard parse_non_neg_int64_ascii(size_token) is Some(sz64) else { continue }
    let sz : Int32 = if sz64 > 2147483647L { 2147483647 } else { sz64.to_int() }
    count += 1
    total_i64 += sz64
    if sz > largest {
      largest = sz
    }
    ids.push(path[2:path.length() - 5].to_owned())
  }
  let total_bytes : Int32 = if total_i64 > 2147483647L {
    2147483647
  } else {
    total_i64.to_int()
  }
  (count, total_bytes, largest, ReadOnlyArray::from_array(ids))
}

///|
pub impl WorkflowLedgerGitJournal for NativeEventingGitJournal with fn sync(
  self,
  repo_dir~,
  branch~,
  attempts~,
  replay~,
) {
  let j = open_eventing_git_journal(repo_dir, branch)
  ignore(
    @eventing_git.Attempts(attempts) catch {
      err => raise map_eventing_git_error(err)
    },
  )
  let one_attempt = @eventing_git.Attempts(1) catch {
    _ => @eventing_git.Attempts::default()
  }
  for attempt in 0..<attempts {
    let publication = j.prepare(replay~) catch {
      err => raise map_eventing_git_error(err)
    }
    if !publication.plan.additions.is_empty() {
      let local_pub = snapshot_from_eventing_revision(
        j.published() catch {
          err => raise map_eventing_git_error(err)
        },
      )
      let (archive_count, archive_bytes, largest_archive_bytes, archive_ids) = read_remote_archive_footprint(
        repo_dir, branch, local_pub,
      )
      match
        check_merged_sync_quota(
          history=publication.plan.history,
          additions=publication.plan.additions,
          branch=branch.as_str(),
          archive_count~,
          archive_bytes~,
          largest_archive_bytes~,
          archive_ids~,
          non_governance_max_bytes=self.non_governance_max_bytes,
        ) {
        Ok(_) => ()
        Err(detail) => raise JournalLimitExceeded(detail~)
      }
    }
    let sent = publication.push() catch {
      err => raise map_eventing_git_error(err)
    }
    match sent {
      Unconfirmed => {
        if attempt + 1 == attempts {
          let rev = j.published() catch {
            err => raise map_eventing_git_error(err)
          }
          let pend = j.pending() catch {
            err => raise map_eventing_git_error(err)
          }
          return {
            revision: snapshot_from_eventing_revision(rev),
            pending: pend,
            outcome: Deferred,
          }
        }
        continue
      }
      Sent | NoChange => {
        // Adopt the pushed/remote revision and acknowledge confirmed pending batches
        // without pushing any unvalidated batch (`RejectReplay` refuses replays).
        let res = j.sync(
          replay=(_, _) => @journal.Decision::RejectReplay,
          attempts=one_attempt,
        ) catch {
          err => raise map_eventing_git_error(err)
        }
        let outcome : JournalSyncOutcome = match res.outcome {
          Confirmed => Confirmed
          Deferred => Deferred
          Conflicted(conflicts) => Conflicted(conflicts)
        }
        return {
          revision: snapshot_from_eventing_revision(res.revision),
          pending: res.pending,
          outcome,
        }
      }
    }
  }
  raise JournalLocalContention
}
