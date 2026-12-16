///|
/// Native `moonrockz/eventing-git@0.6.1` host adapter for
/// `mission-control-tools factory --storage journal` and `factory migrate`
/// (Wave 5, Tasks `6.1` and `6.2`).

///|
fn factory_journal_adapter_available() -> Bool {
  true
}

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
  branch_name : JournalBranchName,
) -> @eventing_git.Journal raise FactoryJournalError {
  let raw = branch_name.as_string()
  let branch = @eventing_git.Branch(raw) catch {
    err =>
      raise InvalidBranch(
        detail="eventing-git rejected branch '\{raw}': " + format_git_error(err),
      )
  }
  @eventing_git.Journal(repo_root, branch)
}

///|
/// Reads the effective journal history (published revision + conflict-checked
/// locally pending batches) and archive footprint (`archive_count`, `archive_bytes`).
/// Fails closed if pending batches conflict with the published revision (`P1-4`).
async fn factory_journal_effective_state(
  repo_root : String,
  branch_name : JournalBranchName,
) -> (@journal.History, Int32, Int64, ReadOnlyArray[String]) raise FactoryJournalError {
  let journal = open_native_factory_journal(repo_root, branch_name)
  let rev = journal.published() catch {
    err =>
      raise JournalFailure(
        detail="failed reading published journal revision: " +
          @debug.to_string(err),
      )
  }
  let mut archive_bytes : Int64 = 0L
  let archive_ids : Array[String] = []
  for arch in rev.archives {
    archive_bytes += @utf8.encode(arch.encode()).length().to_int64()
    archive_ids.push(arch.identity().hex())
  }
  let archive_count = rev.archives.length()
  let archive_ids_ro = ReadOnlyArray::from_array(archive_ids)
  let pending = journal.pending() catch {
    err =>
      raise JournalFailure(
        detail="failed reading pending journal batches: " +
          @debug.to_string(err),
      )
  }
  if pending.is_empty() {
    return (rev.history, archive_count, archive_bytes, archive_ids_ro)
  }
  let planned = rev.history.plan(
    pending,
    replay=factory_journal_replay_decision,
  ) catch {
    err =>
      raise JournalFailure(
        detail="failed folding pending factory journal batches: " +
          format_journal_core_error(err),
      )
  }
  if !planned.conflicts.is_empty() {
    raise JournalFailure(
      detail="pending factory journal batches have \{planned.conflicts.length()} conflict(s) against published revision",
    )
  }
  (planned.history, archive_count, archive_bytes, archive_ids_ro)
}

///|
/// Combines published `eventing-git` history with locally queued pending batches
/// so offline/unpushed writes in `--storage journal` mode are immediately visible
/// to subsequent `brief`, `summary`, `health`, and `can-attempt` reads.
async fn factory_journal_effective_history(
  repo_root : String,
  branch_name : JournalBranchName,
) -> @journal.History raise FactoryJournalError {
  let (history, _, _, _) = factory_journal_effective_state(
    repo_root, branch_name,
  )
  history
}

///|
/// Appends quarterly `factory/<YYYY>-q<1..4>` event groups to the local
/// `eventing-git@0.6.1` journal after enforcing cumulative non-governance quotas
/// across ALL planned streams before mutating ANY local pending ref (`P2-2`),
/// chunking batches to `<= 4096` events / `<= 4 MiB`, and skipping already-present
/// `EventId`s idempotently. Returns `(appended_events, skipped_events)`.
async fn factory_journal_append_stream_events(
  repo_root : String,
  branch_name : JournalBranchName,
  stream_events : Map[String, Array[(@eventing.EventId, Bytes)]],
  batch_id_prefix : String,
  expected_change_versions~ : Map[String, Int64] = Map([]),
) -> (Int32, Int32) raise FactoryJournalError {
  let journal = open_native_factory_journal(repo_root, branch_name)
  let (initial_history, archive_count, archive_bytes, archive_ids) = factory_journal_effective_state(
    repo_root, branch_name,
  )
  let existing_by_change = decode_factory_journal_history(initial_history)
  let next_ver_by_change : Map[String, Int64] = Map([])
  for cid, evs in existing_by_change {
    next_ver_by_change[cid] = evs.length().to_int64()
  }
  for cid, expected_ver in expected_change_versions {
    let actual_ver = next_ver_by_change.get(cid).unwrap_or(0L)
    if actual_ver != expected_ver {
      raise JournalFailure(
        detail="concurrent modification on change '\{cid}': expected version \{expected_ver}, found \{actual_ver}",
      )
    }
  }
  let stream_names = stream_events.keys().collect()
  stream_names.sort()
  // Phase 1: Deduplicate, verify contiguous per-change versions, construct all
  // chunked `@journal.Batch` objects, and enforce complete `@journal.encode`
  // cumulative quota across ALL streams BEFORE calling `journal.append` on any batch.
  let planned_batches : Array[@journal.Batch] = []
  let mut plan_history = initial_history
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
    for entry in initial_history.read(sid) {
      for ev in entry.batch.events {
        existing_ids[ev.id.as_string()] = ev.payload
      }
    }
    let to_write : Array[@journal.Event] = []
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
      match extract_factory_envelope_change_version(payload) {
        Some((cid, ver)) => {
          let cur = next_ver_by_change.get(cid).unwrap_or(0L)
          if ver != cur + 1L {
            raise JournalFailure(
              detail="concurrent or non-contiguous version \{ver} for change '\{cid}': expected \{cur + 1L}",
            )
          }
          next_ver_by_change[cid] = ver
        }
        None =>
          raise JournalFailure(
            detail="malformed factory journal envelope payload for EventId '\{id_str}'",
          )
      }
      to_write.push(@journal.Event(ev_id, payload))
    }
    if to_write.is_empty() {
      continue
    }
    let chunks = chunk_journal_events(to_write)
    for chunk in chunks {
      let id_strs = chunk.map(ev => ev.id.as_string())
      let batch_id = deterministic_journal_batch_id(
        prefix=batch_id_prefix,
        stream_name=sname,
        event_ids=id_strs,
      )
      let base = plan_history.tail(sid)
      let batch = @journal.Batch(batch_id, sid, base, chunk) catch {
        err =>
          raise JournalFailure(
            detail="failed creating batch for '\{sname}': " +
              format_journal_core_error(err),
          )
      }
      plan_history = plan_history.append(batch) catch {
        err =>
          raise JournalFailure(
            detail="failed advancing planned history for '\{sname}': " +
              format_journal_core_error(err),
          )
      }
      planned_batches.push(batch)
    }
  }
  if planned_batches.is_empty() {
    return (0, skipped)
  }
  check_factory_journal_batches_quota(
    history=initial_history,
    planned_batches~,
    branch=branch_name.as_string(),
    archive_count~,
    archive_bytes~,
    archive_ids~,
  )
  // Phase 2: Append every pre-admitted batch only after complete encoded quota passed.
  let mut appended : Int32 = 0
  for batch in planned_batches {
    let _ = journal.append(batch) catch {
      err =>
        raise JournalFailure(
          detail="failed appending batch to '\{batch.stream.as_string()}': " +
            @debug.to_string(err),
        )
    }
    appended += batch.events.length()
  }
  (appended, skipped)
}

///|
/// Synchronizes pending `factory/` journal batches with `origin` via
/// `eventing-git@0.6.1`, refusing conflicting event ID or `(change_id, version)`
/// replays BOTH within a quarterly stream AND across quarterly streams
/// (`factory/<YYYY>-q<1..4>`) before pushing any commit to `origin`.
async fn factory_journal_sync(
  repo_root : String,
  branch_name : JournalBranchName,
  remote : @factory.BranchName,
) -> JournalSyncSummary raise FactoryJournalError {
  if remote.as_string() != "origin" {
    raise InvalidBranch(
      detail="factory --storage journal sync uses remote 'origin' (got '\{remote}')",
    )
  }
  let journal = open_native_factory_journal(repo_root, branch_name)
  let one_attempt = @eventing_git.Attempts(1) catch {
    _ => @eventing_git.Attempts::default()
  }
  for attempt in 0..<4 {
    let publication = journal.prepare(replay=factory_journal_replay_decision) catch {
      err =>
        raise JournalFailure(
          detail="journal prepare failed for '\{branch_name}': " +
            @debug.to_string(err),
        )
    }
    // Validate per-change contiguous versions across ALL merged quarterly
    // `factory/` streams BEFORE pushing to `origin`!
    let merged_valid : Result[Unit, FactoryJournalError] = Ok(
      ignore(decode_factory_journal_history(publication.plan.history)),
    ) catch {
      err => Err(err)
    }
    if merged_valid is Err(_) {
      let pending = journal.pending() catch { _ => [] }
      let published = journal.published() catch {
        err =>
          raise JournalFailure(
            detail="journal published read failed for '\{branch_name}': " +
              @debug.to_string(err),
          )
      }
      return JournalSyncSummary(
        branch=branch_name,
        remote~,
        outcome=Conflicted,
        pending_batches=pending.length(),
        commit_id=published.commit_id(),
      )
    }
    // Recheck the complete merged history (including remote archives and
    // manifest overhead) against the 28 MiB / 960-file non-governance cap and
    // 8 MiB per-stream blob limit BEFORE every push attempt so concurrent
    // clones cannot exhaust the reserved 4 MiB / 64-file governance quota!
    let pub_rev = journal.published() catch {
      err =>
        raise JournalFailure(
          detail="journal published read failed for '\{branch_name}': " +
            @debug.to_string(err),
        )
    }
    let mut pub_archive_bytes : Int64 = 0L
    let pub_archive_ids : Array[String] = []
    for arch in pub_rev.archives {
      pub_archive_bytes += @utf8.encode(arch.encode()).length().to_int64()
      pub_archive_ids.push(arch.identity().hex())
    }
    check_factory_journal_batches_quota(
      history=publication.plan.history,
      planned_batches=[],
      branch=branch_name.as_string(),
      archive_count=pub_rev.archives.length(),
      archive_bytes=pub_archive_bytes,
      archive_ids=ReadOnlyArray::from_array(pub_archive_ids),
      check_all_factory_blobs=true,
    )
    let sent = publication.push() catch {
      err =>
        raise JournalFailure(
          detail="journal push failed for '\{branch_name}': " +
            @debug.to_string(err),
        )
    }
    match sent {
      Unconfirmed => {
        if attempt + 1 == 4 {
          let pending = journal.pending() catch { _ => [] }
          let published = journal.published() catch {
            err =>
              raise JournalFailure(
                detail="journal published read failed for '\{branch_name}': " +
                  @debug.to_string(err),
              )
          }
          return JournalSyncSummary(
            branch=branch_name,
            remote~,
            outcome=Deferred,
            pending_batches=pending.length(),
            commit_id=published.commit_id(),
          )
        }
        continue
      }
      Sent | NoChange => {
        let res = journal.sync(attempts=one_attempt, replay=(_, _) => {
          @journal.Decision::RejectReplay
        }) catch {
          err =>
            raise JournalFailure(
              detail="journal sync adoption failed for '\{branch_name}': " +
                @debug.to_string(err),
            )
        }
        let outcome : JournalSyncOutcome = match res.outcome {
          Confirmed => Confirmed
          Deferred => Deferred
          Conflicted(_) => Conflicted
        }
        return JournalSyncSummary(
          branch=branch_name,
          remote~,
          outcome~,
          pending_batches=res.pending.length(),
          commit_id=res.revision.commit_id(),
        )
      }
    }
  }
  raise JournalFailure(
    detail="journal sync exhausted retry attempts for '\{branch_name}'",
  )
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
