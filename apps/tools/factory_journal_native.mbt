///|
/// Native `moonrockz/eventing-git@0.6.1` host adapter for
/// `mission-control-tools factory --storage journal` and `factory migrate`
/// (Wave 5, Tasks `6.1` and `6.2`).

///|
fn format_git_error(err : @eventing_git.GitError) -> String {
  match err {
    InvalidBranch(b) => "invalid branch '\{b}'"
    InvalidAttempts(n) => "invalid attempts \{n}"
    CommandFailed(cmd, code) => "git '\{cmd}' failed with exit code \{code}"
    InvalidObject(kind) => "invalid git object (\{kind})"
    LocalContention => "local journal ref contention"
    HistoryReplaced => "journal branch history replaced non-fast-forward"
  }
}

///|
fn format_journal_core_error(err : @journal.JournalError) -> String {
  match err {
    EmptyBatch => "empty journal batch"
    LimitExceeded(kind) => "eventing-git limit exceeded (\{kind})"
    InvalidRecord(detail) => "invalid journal record: \{detail}"
    IdentityConflict(detail) => "journal identity conflict: \{detail}"
    ChangedPrefix(stream) => "changed prefix on stream '\{stream}'"
    Diverged => "journal history diverged"
  }
}

///|
fn open_native_factory_journal(
  repo_root : String,
  branch_name : @factory.BranchName,
) -> @eventing_git.Journal raise FactoryJournalError {
  let raw = branch_name.as_string()
  validate_factory_journal_branch(raw)
  let branch = @eventing_git.Branch(raw) catch {
    err =>
      raise InvalidBranch(
        detail="eventing-git rejected branch '\{raw}': " + format_git_error(err),
      )
  }
  @eventing_git.Journal(repo_root, branch)
}

///|
/// Combines published `eventing-git` history with locally queued pending batches
/// so offline/unpushed writes in `--storage journal` mode are immediately visible
/// to subsequent `brief`, `summary`, `health`, and `can-attempt` reads.
async fn factory_journal_effective_history(
  repo_root : String,
  branch_name : @factory.BranchName,
) -> @journal.History raise FactoryJournalError {
  let journal = open_native_factory_journal(repo_root, branch_name)
  let rev = journal.published() catch {
    err =>
      raise JournalFailure(
        detail="failed reading published journal revision: " +
          @debug.to_string(err),
      )
  }
  let pending = journal.pending() catch {
    err =>
      raise JournalFailure(
        detail="failed reading pending journal batches: " +
          @debug.to_string(err),
      )
  }
  if pending.is_empty() {
    return rev.history
  }
  let planned = rev.history.plan(pending, replay=(batch, remote) => {
    let existing : Map[String, Bytes] = Map([])
    for entry in remote {
      for ev in entry.batch.events {
        existing[ev.id.as_string()] = ev.payload
      }
    }
    for ev in batch.events {
      match existing.get(ev.id.as_string()) {
        Some(old_payload) if old_payload != ev.payload =>
          return @journal.Decision::RejectReplay
        _ => ()
      }
    }
    @journal.Decision::AcceptReplay
  }) catch {
    err =>
      raise JournalFailure(
        detail="failed folding pending factory journal batches: " +
          format_journal_core_error(err),
      )
  }
  planned.history
}

///|
/// Appends quarterly `factory/<YYYY>-q<1..4>` event groups to the local
/// `eventing-git@0.6.1` journal after enforcing non-governance quotas, skipping
/// already-present `EventId`s idempotently. Returns `(appended_events, skipped_events)`.
async fn factory_journal_append_stream_events(
  repo_root : String,
  branch_name : @factory.BranchName,
  stream_events : Map[String, Array[(@eventing.EventId, Bytes)]],
  batch_id_prefix : String,
) -> (Int32, Int32) raise FactoryJournalError {
  let journal = open_native_factory_journal(repo_root, branch_name)
  let mut history = factory_journal_effective_history(repo_root, branch_name)
  let stream_names = stream_events.keys().collect()
  stream_names.sort()
  let mut appended : Int32 = 0
  let mut skipped : Int32 = 0
  for sname in stream_names {
    guard stream_events.get(sname) is Some(items) else { continue }
    let sid = @eventing.StreamId(sname) catch {
      err =>
        raise JournalFailure(
          detail="invalid factory stream id '\{sname}': " +
            @debug.to_string(err),
        )
    }
    let existing_ids : Map[String, Bytes] = Map([])
    for entry in history.read(sid) {
      for ev in entry.batch.events {
        existing_ids[ev.id.as_string()] = ev.payload
      }
    }
    let to_write : Array[@journal.Event] = []
    let new_id_strs : Array[String] = []
    let mut delta_bytes_i64 : Int64 = 0L
    for pair in items {
      let (ev_id, payload) = pair
      let id_str = ev_id.as_string()
      match existing_ids.get(id_str) {
        Some(old_payload) =>
          if old_payload == payload {
            skipped += 1
            continue
          } else {
            raise JournalFailure(
              detail="conflicting payload for existing EventId '\{id_str}' in stream '\{sname}'",
            )
          }
        None => ()
      }
      to_write.push(@journal.Event(ev_id, payload))
      new_id_strs.push(id_str)
      delta_bytes_i64 += payload.length().to_int64()
    }
    if to_write.is_empty() {
      continue
    }
    let delta_bytes = if delta_bytes_i64 > 2147483647L {
      2147483647
    } else {
      delta_bytes_i64.to_int()
    }
    check_factory_journal_non_governance_quota(
      history~,
      target_stream=sid,
      delta_bytes~,
    )
    let batch_id = deterministic_journal_batch_id(
      prefix=batch_id_prefix,
      stream_name=sname,
      event_ids=new_id_strs,
    )
    let base = history.tail(sid)
    let batch = @journal.Batch(batch_id, sid, base, to_write) catch {
      err =>
        raise JournalFailure(
          detail="failed creating batch for '\{sname}': " +
            format_journal_core_error(err),
        )
    }
    let _ = journal.append(batch) catch {
      err =>
        raise JournalFailure(
          detail="failed appending batch to '\{sname}': " +
            @debug.to_string(err),
        )
    }
    history = history.append(batch) catch {
      err =>
        raise JournalFailure(
          detail="failed advancing in-memory history for '\{sname}': " +
            format_journal_core_error(err),
        )
    }
    appended += to_write.length()
  }
  (appended, skipped)
}

///|
/// Synchronizes pending `factory/` journal batches with `origin` via
/// `eventing-git@0.6.1`, refusing conflicting event ID replays.
async fn factory_journal_sync(
  repo_root : String,
  branch_name : @factory.BranchName,
  remote : @factory.BranchName,
) -> JournalSyncSummary raise FactoryJournalError {
  if remote.as_string() != "origin" {
    raise InvalidBranch(
      detail="factory --storage journal sync uses remote 'origin' (got '\{remote}')",
    )
  }
  let journal = open_native_factory_journal(repo_root, branch_name)
  let attempts = @eventing_git.Attempts(4) catch {
    _ => @eventing_git.Attempts::default()
  }
  let res = journal.sync(attempts~, replay=(batch, remote_entries) => {
    let existing : Map[String, Bytes] = Map([])
    for entry in remote_entries {
      for ev in entry.batch.events {
        existing[ev.id.as_string()] = ev.payload
      }
    }
    for ev in batch.events {
      match existing.get(ev.id.as_string()) {
        Some(old_payload) if old_payload != ev.payload =>
          return @journal.Decision::RejectReplay
        _ => ()
      }
    }
    @journal.Decision::AcceptReplay
  }) catch {
    err =>
      raise JournalFailure(
        detail="journal sync failed for '\{branch_name}': " +
          @debug.to_string(err),
      )
  }
  let outcome = match res.outcome {
    Confirmed => "Confirmed"
    Deferred => "Deferred"
    Conflicted(_) => "Conflicted"
  }
  {
    branch: branch_name.as_string(),
    remote: remote.as_string(),
    outcome,
    pending_batches: res.pending.length(),
    commit_id: res.revision.commit_id(),
  }
}

///|
/// Returns `true` iff `repo_root` has an `origin` remote configured.
async fn factory_journal_has_origin_remote(
  repo_root : String,
  clean_env : Map[String, String],
) -> Bool noraise {
  let (code, _, _) = @process.collect_output(
    "git",
    ["-C", repo_root, "remote", "get-url", "origin"],
    inherit_env=false,
    extra_env=clean_env,
  ) catch {
    _ => return false
  }
  code == 0
}
