///|
/// Host execution shell for `mission-control-tools factory`:
/// - Platform-aware storage root resolution (`branch`, `local`, `in-tree`)
/// - Canonical symlink-safe path containment inside `<store-root>/changes/`
///   covering ancestor segments, `events.jsonl`, `manifest.json`, `store.lock`,
///   and `.lock` (S2CR-5 & HAR-7)
/// - Single-lock recovery + read/write boundary in `branch` mode (HAR-2)
/// - Mandatory stream-identity, contiguous-version, manifest, and
///   `validate_change_stream` admission on load (AR-5, S2CR-7, HAR-5)
/// - Independent repository input-digest resolution consistently excluding the
///   canonical ledger store path across tree, diff, and untracked files (HAR-8)

///|
fn system_clock() -> @eventing.Clock {
  @eventing.Clock(() => {
    let raw = @async.now()
    let non_neg = if raw < 0L { 0L } else { raw }
    @eventing.Timestamp(non_neg) catch {
      _ => abort("non-negative timestamp must be valid")
    }
  })
}

///|
let event_id_counter : Ref[Int32] = { val: 0, }

///|
fn next_event_id(seed_prefix : String) -> @eventing.EventId {
  event_id_counter.val = event_id_counter.val + 1
  let now = @async.now()
  let raw = "ev-\{seed_prefix}-\{now}-\{event_id_counter.val}"
  @eventing.EventId(raw) catch {
    _ => abort("generated EventId must always be valid")
  }
}

///|
/// Walk every relative segment of `rel_path` beneath `anchor_dir`, rejecting
/// any symlink component (HAR-7).
async fn verify_no_symlink_components(
  anchor_dir : String,
  rel_path : String,
) -> Unit {
  let mut cur = anchor_dir
  for part in rel_path.split("/") {
    let seg = part.to_owned()
    if seg.is_empty() || seg == "." {
      continue
    }
    cur = "\{cur}/\{seg}"
    let kind : @async_fs.FileKind? = Some(
      @async_fs.kind(cur, follow_symlink=false),
    ) catch {
      @os_error.OSError(_) as os_err if os_err.is_ENOENT() => None
      err => fail("containment error: cannot inspect '\{cur}': \{err}")
    }
    if kind is Some(SymLink) {
      fail("containment error: refusing symlink path component: \{cur}")
    }
  }
}

///|
/// Check that no component under `store_root` along `changes/<change-id>` or
/// any adapter file (`events.jsonl`, `manifest.json`, `store.lock`, `.lock`)
/// is a symbolic link or escapes canonical containment. Rejects escapes BEFORE
/// reading or writing.
pub async fn verify_contained_change_dir(
  store_root : String,
  change_id : @factory.ChangeId,
  create_if_missing : Bool,
) -> String {
  let host = current_env_host()
  let root_kind : @async_fs.FileKind? = Some(
    @async_fs.kind(store_root, follow_symlink=false),
  ) catch {
    @os_error.OSError(_) as os_err if os_err.is_ENOENT() => None
    err =>
      fail(
        "containment error: cannot inspect store root '\{store_root}': \{err}",
      )
  }
  if root_kind is Some(SymLink) {
    fail("containment error: store root is a symbolic link: \{store_root}")
  }
  if create_if_missing {
    @async_fs.mkdir(store_root, recursive=true, allow_exist=true)
  } else if root_kind is None {
    return "\{store_root}/\{change_dir_relative_path(change_id)}"
  }
  let canonical_root = @async_fs.realpath(store_root)
  let changes_dir = "\{canonical_root}/changes"
  let changes_kind : @async_fs.FileKind? = Some(
    @async_fs.kind(changes_dir, follow_symlink=false),
  ) catch {
    @os_error.OSError(_) as os_err if os_err.is_ENOENT() => None
    err =>
      fail(
        "containment error: cannot inspect 'changes' dir '\{changes_dir}': \{err}",
      )
  }
  if changes_kind is Some(SymLink) {
    fail(
      "containment error: 'changes' directory is a symbolic link: \{changes_dir}",
    )
  }
  if create_if_missing {
    @async_fs.mkdir(changes_dir, recursive=true, allow_exist=true)
  } else if changes_kind is None {
    return "\{changes_dir}/\{change_id.as_string()}"
  }
  let canonical_changes = @async_fs.realpath(changes_dir)
  if !is_path_contained_in(canonical_root, canonical_changes, host) {
    fail(
      "containment error: changes directory escapes store root: \{canonical_changes}",
    )
  }
  let change_dir = "\{canonical_changes}/\{change_id.as_string()}"
  let change_kind : @async_fs.FileKind? = Some(
    @async_fs.kind(change_dir, follow_symlink=false),
  ) catch {
    @os_error.OSError(_) as os_err if os_err.is_ENOENT() => None
    err =>
      fail(
        "containment error: cannot inspect change dir '\{change_dir}': \{err}",
      )
  }
  if change_kind is Some(SymLink) {
    fail(
      "containment error: change directory is a symbolic link: \{change_dir}",
    )
  }
  if create_if_missing {
    @async_fs.mkdir(change_dir, recursive=true, allow_exist=true)
  } else if change_kind is None {
    return change_dir
  }
  let canonical_change = @async_fs.realpath(change_dir)
  if !is_path_contained_in(canonical_changes, canonical_change, host) {
    fail(
      "containment error: change directory escapes store root: \{canonical_change}",
    )
  }
  for child in ["events.jsonl", "manifest.json", "store.lock", ".lock"] {
    let child_path = "\{canonical_change}/\{child}"
    let child_kind : @async_fs.FileKind? = Some(
      @async_fs.kind(child_path, follow_symlink=false),
    ) catch {
      @os_error.OSError(_) as os_err if os_err.is_ENOENT() => None
      err => fail("containment error: cannot inspect '\{child_path}': \{err}")
    }
    if child_kind is Some(SymLink) {
      fail(
        "containment error: refusing symbolic link inside change store: \{child_path}",
      )
    }
    if child_kind is Some(_) {
      let canonical_child = @async_fs.realpath(child_path)
      if !is_path_contained_in(canonical_change, canonical_child, host) {
        fail(
          "containment error: file escapes change directory: \{canonical_child}",
        )
      }
    }
  }
  canonical_change
}

///|
/// Resolved storage descriptor without acquiring the worktree lock yet; every
/// read or write acquires the lock ONCE and runs `ensure_ledger_worktree_locked`
/// + `recover_pending_checkout_locked` inside that same lock acquisition (HAR-2).
priv struct ResolvedStorage {
  repo_root : String
  store_root : String
  worktree : LedgerWorktree?
  journal_branch : JournalBranchName?
  journal_lock_file : String?
  exclude_rel : String?
}

///|
async fn prepare_storage(
  repo_root : String,
  storage : FactoryStorageOption,
  clean_env : Map[String, String],
) -> ResolvedStorage {
  let host = current_env_host()
  match storage {
    Branch(branch_name~) => {
      let wt = resolve_ledger_worktree_paths(repo_root, branch_name, clean_env)
      {
        repo_root,
        store_root: wt.worktree_dir(),
        worktree: Some(wt),
        journal_branch: None,
        journal_lock_file: None,
        exclude_rel: None,
      }
    }
    Journal(branch_name~) => {
      let journal_lock_file = if factory_journal_adapter_available() {
        Some(resolve_journal_lock_path(repo_root, branch_name, clean_env))
      } else {
        None
      }
      {
        repo_root,
        store_root: repo_root,
        worktree: None,
        journal_branch: Some(branch_name),
        journal_lock_file,
        exclude_rel: None,
      }
    }
    Local(path~) | InTree(path~) => {
      let resolved = resolve_store_path(repo_root, path.text(), host)
      let exclude_rel = relative_path_within_repo(repo_root, resolved, host)
      if exclude_rel is Some(rel) {
        verify_no_symlink_components(repo_root, rel)
      }
      {
        repo_root,
        store_root: resolved,
        worktree: None,
        journal_branch: None,
        journal_lock_file: None,
        exclude_rel,
      }
    }
  }
}

///|
/// Execute `body` inside ONE lock acquisition (for both `branch` and `journal`
/// modes), ensuring worktree initialization / recovery (`branch`) and complete
/// load/decide/append transactions (`journal`) serialize cleanly.
async fn[T] with_storage_locked(
  repo_root : String,
  resolved : ResolvedStorage,
  owner_policy : @factory.OwnerPolicy,
  clean_env : Map[String, String],
  create_if_absent : Bool,
  body : async () -> T,
) -> T {
  match resolved.worktree {
    Some(wt) =>
      with_ledger_lock(wt.lock_file(), () => {
        ensure_ledger_worktree_locked(
          repo_root,
          wt,
          owner_policy,
          clean_env,
          create_if_absent~,
        )
        body()
      })
    None =>
      match resolved.journal_lock_file {
        Some(lock_file) => with_ledger_lock(lock_file, body)
        None => body()
      }
  }
}

///|
/// Load and policy-validate a change stream + manifest from either the
/// consolidated `eventing-git` journal (`--storage journal`) or disk
/// (`branch`, `local`, `in-tree`). Must be called inside `with_storage_locked`.
async fn load_validated_change(
  resolved : ResolvedStorage,
  change_id : @factory.ChangeId,
  owner_policy : @factory.OwnerPolicy,
) -> (@factory.ChangeState, ReadOnlyArray[@factory.IdentifiedEvent]) {
  match resolved.journal_branch {
    Some(journal_branch) => {
      let history = factory_journal_effective_history(
        resolved.repo_root,
        journal_branch,
      )
      let by_change = decode_factory_journal_history(history)
      let identified = by_change.get(change_id.as_string()).unwrap_or([])
      if identified.is_empty() {
        return (Unopened, [])
      }
      match @factory.validate_change_stream(identified, owner_policy~) {
        Ok(state) => (state, identified)
        Err(conflict) =>
          fail(
            "ledger stream '\{change_id}' failed admission check: \{format_merge_conflict(conflict)}",
          )
      }
    }
    None =>
      load_validated_change_from_dir(
        resolved.store_root,
        change_id,
        owner_policy,
      )
  }
}

///|
async fn load_validated_change_from_dir(
  store_root : String,
  change_id : @factory.ChangeId,
  owner_policy : @factory.OwnerPolicy,
) -> (@factory.ChangeState, ReadOnlyArray[@factory.IdentifiedEvent]) {
  let change_dir = verify_contained_change_dir(store_root, change_id, false)
  let man_path = "\{change_dir}/manifest.json"
  if @async_fs.exists(man_path) {
    let man_bytes = @async_fs.read_file(man_path).binary()
    match validate_manifest_bytes(man_bytes) {
      Err(msg) => fail("invalid manifest for '\{change_id}': \{msg}")
      Ok(_) => ()
    }
  }
  let log_path = "\{change_dir}/events.jsonl"
  if !@async_fs.exists(log_path) {
    return (Unopened, [])
  }
  let raw_bytes = @async_fs.read_file(log_path).binary()
  let identified = match
    decode_jsonl_bytes_to_identified(change_id, raw_bytes) {
    Ok(items) => items
    Err(msg) => fail("invalid ledger log for '\{change_id}': \{msg}")
  }
  match @factory.validate_change_stream(identified, owner_policy~) {
    Ok(state) => (state, identified)
    Err(conflict) =>
      fail(
        "ledger stream '\{change_id}' failed admission check: \{format_merge_conflict(conflict)}",
      )
  }
}

///|
/// Execute a write `FactoryCommand` inside a SINGLE lock acquisition (including
/// recovery, pre-load admission, containment check, and atomic persistence).
async fn execute_write_locked(
  resolved : ResolvedStorage,
  change_id : @factory.ChangeId,
  cmd : @factory.FactoryCommand,
  owner_policy : @factory.OwnerPolicy,
  seed : String,
) -> Outcome {
  match resolved.journal_branch {
    Some(journal_branch) => {
      let (state, existing) = load_validated_change(
        resolved, change_id, owner_policy,
      )
      let decider = @factory.factory_decider(owner_policy~)
      match decider.decide(cmd, state) {
        Err(rejection) =>
          factory_failure_outcome([format_factory_rejection(rejection)])
        Ok(events) => {
          if events.is_empty() {
            return {
              stdout: ["factory: no-op (\{change_id})"],
              stderr: [],
              exit_code: Success,
            }
          }
          let now_raw = @async.now()
          let now_ms = if now_raw < 0L { 0L } else { now_raw }
          let stream_name = factory_quarter_stream_name(now_ms)
          let base_ver : Int64 = existing.length().to_int64()
          let batch_items : Array[(@eventing.EventId, Bytes)] = []
          for i, ev in events {
            let ver = base_ver + i.to_int64() + 1L
            let ev_id = next_event_id(seed)
            let payload = encode_factory_journal_envelope(
              change_id~,
              version=ver,
              timestamp_ms=now_ms,
              event=ev,
            )
            batch_items.push((ev_id, payload))
          }
          let stream_map : Map[String, Array[(@eventing.EventId, Bytes)]] = Map([
              (stream_name, batch_items),
            ],
          )
          let _ = factory_journal_append_stream_events(
            resolved.repo_root,
            journal_branch,
            stream_map,
            "fac-\{seed}",
            expected_change_versions=Map([(change_id.as_string(), base_ver)]),
          )
          let reactor = @factory.escalation_reactor()
          let lines : Array[String] = [
            "factory: recorded \{events.length()} event(s) for \{change_id}",
          ]
          for ev in events {
            let reactions = reactor.react(ev)
            for reaction in reactions {
              match reaction {
                PauseAndNotifyOwner(situation_id~, ..) =>
                  lines.push(
                    "factory: escalation notice — pause and notify owner for situation '\{situation_id}'",
                  )
              }
            }
          }
          { stdout: lines, stderr: [], exit_code: Success, }
        }
      }
    }
    None => {
      let store_root = resolved.store_root
      ignore(
        load_validated_change_from_dir(store_root, change_id, owner_policy),
      )
      let change_dir = verify_contained_change_dir(store_root, change_id, true)
      let clock = system_clock()
      let config = @jsonl.JsonlConfig::directory(
        @jsonl.JsonlRootDir(change_dir),
        clock~,
        layout=@jsonl.JsonlLayout::SingleLog,
      )
      let store = @jsonl.JsonlStore::open(config)
      defer store.close()
      let id_gen = @eventing.IdGenerator(() => next_event_id(seed))
      let runner = @eventing.DeciderRunner(
        store=store.event_store(),
        decider=@factory.factory_decider(owner_policy~),
        codec=@factory.factory_event_codec(),
        id_generator=id_gen,
        stream_type=@eventing.StreamType("factory-change"),
      )
      let outcome = runner.execute(change_id.to_stream_id(), cmd)
      match outcome {
        Rejected(rejection~) =>
          factory_failure_outcome([format_factory_rejection(rejection)])
        NoOp(..) =>
          {
            stdout: ["factory: no-op (\{change_id})"],
            stderr: [],
            exit_code: Success,
          }
        Accepted(events~, ..) => {
          let reactor = @factory.escalation_reactor()
          let lines : Array[String] = [
            "factory: recorded \{events.length()} event(s) for \{change_id}",
          ]
          for stored in events {
            let reactions = reactor.react(stored.data())
            for reaction in reactions {
              match reaction {
                PauseAndNotifyOwner(situation_id~, ..) =>
                  lines.push(
                    "factory: escalation notice — pause and notify owner for situation '\{situation_id}'",
                  )
              }
            }
          }
          { stdout: lines, stderr: [], exit_code: Success, }
        }
      }
    }
  }
}

///|
async fn git_rev_parse_optional(
  repo_root : String,
  ref_name : String,
  clean_env : Map[String, String],
) -> String? noraise {
  let (code, stdout, _) = @process.collect_output(
    "git",
    ["-C", repo_root, "rev-parse", "--verify", "--quiet", ref_name],
    inherit_env=false,
    extra_env=clean_env,
  ) catch {
    _ => return None
  }
  if code == 0 {
    let trimmed = (stdout.text() catch { _ => "" }).trim().to_owned()
    if trimmed != "" {
      Some(trimmed)
    } else {
      None
    }
  } else {
    None
  }
}

///|
/// Verified idempotent migration from legacy `factory-ledger` (`SingleLog` JSONL
/// per change) to quarterly `factory/<YYYY>-q<1..4>` streams on
/// `__mission-control__` (`eventing-git@0.6.1`). Leaves `from_branch` untouched
/// and verifies exact `ResumeBrief`, `PrSummary`, and `FactoryHealth` equality.
async fn execute_factory_migrate(
  repo_root : String,
  from_branch : @factory.BranchName,
  to_branch : JournalBranchName,
  owner_policy : @factory.OwnerPolicy,
  clean_env : Map[String, String],
  format : Format,
) -> Outcome raise FactoryJournalError {
  // Probe journal availability first so `wasm` builds fail closed with
  // `AdapterUnavailable` BEFORE touching any legacy worktree or branch.
  let _ = factory_journal_effective_history(repo_root, to_branch)
  let from_local_ref = "refs/heads/\{from_branch.as_string()}"
  let from_remote_ref = "refs/remotes/origin/\{from_branch.as_string()}"
  let from_local_before = git_rev_parse_optional(
    repo_root, from_local_ref, clean_env,
  )
  let from_remote_before = git_rev_parse_optional(
    repo_root, from_remote_ref, clean_env,
  )
  let source_resolved = prepare_storage(
    repo_root,
    Branch(branch_name=from_branch),
    clean_env,
  ) catch {
    err => raise JournalFailure(detail="failed preparing source branch: \{err}")
  }
  let legacy_changes : Array[
    (
      @factory.ChangeId,
      @factory.ChangeState,
      ReadOnlyArray[(@factory.IdentifiedEvent, Int64)],
    ),
  ] = with_storage_locked(
    repo_root,
    source_resolved,
    owner_policy,
    clean_env,
    false,
    () => {
      let out : Array[
        (
          @factory.ChangeId,
          @factory.ChangeState,
          ReadOnlyArray[(@factory.IdentifiedEvent, Int64)],
        ),
      ] = []
      let changes_root = "\{source_resolved.store_root}/changes"
      let ch_kind : @async_fs.FileKind? = Some(
        @async_fs.kind(changes_root, follow_symlink=false),
      ) catch {
        @os_error.OSError(_) as os_err if os_err.is_ENOENT() => None
        err =>
          fail(
            "containment error: cannot inspect 'changes' dir '\{changes_root}': \{err}",
          )
      }
      if ch_kind is Some(SymLink) {
        fail(
          "containment error: 'changes' directory is a symbolic link: \{changes_root}",
        )
      }
      if ch_kind is None {
        return out
      }
      let entries = @async_fs.readdir(
        changes_root,
        include_hidden=false,
        include_special=false,
        sort=true,
      )
      for entry in entries {
        let cid = Some(@factory.ChangeId(entry)) catch { _ => None }
        guard cid is Some(change_id) else { continue }
        let change_dir = verify_contained_change_dir(
          source_resolved.store_root,
          change_id,
          false,
        )
        let log_path = "\{change_dir}/events.jsonl"
        if !@async_fs.exists(log_path) {
          continue
        }
        let raw_bytes = @async_fs.read_file(log_path).binary()
        let with_ts = match
          decode_jsonl_bytes_with_timestamps(change_id, raw_bytes) {
          Ok(items) => items
          Err(msg) => fail("invalid ledger log for '\{change_id}': \{msg}")
        }
        let identified = with_ts.map(pair => pair.0)
        let state = match
          @factory.validate_change_stream(identified, owner_policy~) {
          Ok(s) => s
          Err(conflict) =>
            fail(
              "ledger stream '\{change_id}' failed admission check: \{format_merge_conflict(conflict)}",
            )
        }
        out.push((change_id, state, with_ts))
      }
      out
    },
  ) catch {
    err => raise JournalFailure(detail="failed reading legacy branch: \{err}")
  }
  let verify_now_ms : Int64 = 1767225600000L
  let zero_digest = @factory.InputDigest("0".repeat(64)) catch {
    _ => abort("zero digest must be valid")
  }
  let empty_overrides = @factory.CurrentInputs::empty()
  let src_health_streams : Array[ReadOnlyArray[@factory.FactoryEvent]] = []
  let src_briefs : Map[String, @factory.ResumeBrief] = Map([])
  let src_summaries : Map[String, @factory.PrSummary] = Map([])
  let stream_events : Map[String, Array[(@eventing.EventId, Bytes)]] = Map([])
  for item in legacy_changes {
    let (change_id, state, with_ts) = item
    let cid_str = change_id.as_string()
    let inputs = resolve_current_inputs(
      state,
      @factory.RequiredCheckSet::empty(),
      zero_digest,
      empty_overrides,
    )
    src_briefs[cid_str] = @factory.project_resume_brief(
      state,
      inputs,
      now_ms=verify_now_ms,
    )
    src_summaries[cid_str] = @factory.project_pr_summary(
      state,
      inputs,
      now_ms=verify_now_ms,
    )
    src_health_streams.push(with_ts.map(pair => pair.0.event()))
    for idx, pair in with_ts {
      let (ident, ts_ms) = pair
      let ver = idx.to_int64() + 1L
      let payload = encode_factory_journal_envelope(
        change_id~,
        version=ver,
        timestamp_ms=ts_ms,
        event=ident.event(),
      )
      let mig_id = deterministic_migration_event_id(
        change_id~,
        source_event_id=ident.event_id(),
        version=ver,
        payload_bytes=payload,
      )
      let q_stream = factory_quarter_stream_name(ts_ms)
      match stream_events.get(q_stream) {
        Some(list) => list.push((mig_id, payload))
        None => stream_events[q_stream] = [(mig_id, payload)]
      }
    }
  }
  let src_health = @factory.fold_factory_health(
    ReadOnlyArray::from_array(src_health_streams),
  )
  fn verify_target_projections(
    target_history : @journal.History,
  ) -> Unit raise FactoryJournalError {
    let target_by_change = decode_factory_journal_history(target_history)
    let dst_health_streams : Array[ReadOnlyArray[@factory.FactoryEvent]] = []
    for item in legacy_changes {
      let (change_id, _, _) = item
      let cid_str = change_id.as_string()
      let dst_identified = match target_by_change.get(cid_str) {
        Some(list) => list
        None =>
          raise MigrationMismatch(
            detail="migrated target journal missing change '\{cid_str}'",
          )
      }
      let dst_state = match
        @factory.validate_change_stream(dst_identified, owner_policy~) {
        Ok(s) => s
        Err(conflict) =>
          raise MigrationMismatch(
            detail="migrated change '\{cid_str}' failed validation: \{format_merge_conflict(conflict)}",
          )
      }
      let inputs = resolve_current_inputs(
        dst_state,
        @factory.RequiredCheckSet::empty(),
        zero_digest,
        empty_overrides,
      )
      let dst_brief = @factory.project_resume_brief(
        dst_state,
        inputs,
        now_ms=verify_now_ms,
      )
      let dst_summary = @factory.project_pr_summary(
        dst_state,
        inputs,
        now_ms=verify_now_ms,
      )
      if src_briefs.get(cid_str) != Some(dst_brief) {
        raise MigrationMismatch(
          detail="ResumeBrief projection mismatch after migrating '\{cid_str}'",
        )
      }
      if src_summaries.get(cid_str) != Some(dst_summary) {
        raise MigrationMismatch(
          detail="PrSummary projection mismatch after migrating '\{cid_str}'",
        )
      }
      dst_health_streams.push(dst_identified.map(e => e.event()))
    }
    let dst_health = @factory.fold_factory_health(
      ReadOnlyArray::from_array(dst_health_streams),
    )
    if src_health != dst_health {
      raise MigrationMismatch(
        detail="FactoryHealth projection mismatch after migration",
      )
    }
  }

  let journal_lock = resolve_journal_lock_path(repo_root, to_branch, clean_env) catch {
    err => raise JournalFailure(detail="failed resolving journal lock: \{err}")
  }
  let (events_migrated, events_skipped, synced_to_origin) = with_ledger_lock(
    journal_lock,
    () => {
      let (ev_mig, ev_skip) = factory_journal_append_stream_events(
        repo_root, to_branch, stream_events, "mig",
      )
      // Verify exact projection equivalence (`ResumeBrief`, `PrSummary`, `FactoryHealth`)
      // locally BEFORE pushing to `origin` so remote state is never mutated on mismatch (P2-3).
      verify_target_projections(
        factory_journal_effective_history(repo_root, to_branch),
      )
      let mut did_sync = false
      if factory_journal_has_origin_remote(repo_root, clean_env) {
        let origin = @factory.BranchName("origin") catch {
          _ => abort("origin branch name must be valid")
        }
        let sync_res = factory_journal_sync(repo_root, to_branch, origin)
        match sync_res.outcome() {
          Confirmed => did_sync = true
          Deferred =>
            raise MigrationMismatch(
              detail="journal sync to origin was deferred while migrating to '\{to_branch}'; retry migration once remote contention clears",
            )
          Conflicted =>
            raise MigrationMismatch(
              detail="journal sync reported conflicts while migrating to '\{to_branch}'",
            )
        }
        // Re-verify projections against the synced journal history.
        verify_target_projections(
          factory_journal_effective_history(repo_root, to_branch),
        )
      }
      (ev_mig, ev_skip, did_sync)
    },
  ) catch {
    FactoryJournalError::AdapterUnavailable(detail~) =>
      raise AdapterUnavailable(detail~)
    FactoryJournalError::InvalidBranch(detail~) => raise InvalidBranch(detail~)
    FactoryJournalError::QuotaExceeded(detail~) => raise QuotaExceeded(detail~)
    FactoryJournalError::JournalFailure(detail~) =>
      raise JournalFailure(detail~)
    FactoryJournalError::MigrationMismatch(detail~) =>
      raise MigrationMismatch(detail~)
    err => raise JournalFailure(detail="migration lock error: \{err}")
  }
  let from_local_after = git_rev_parse_optional(
    repo_root, from_local_ref, clean_env,
  )
  let from_remote_after = git_rev_parse_optional(
    repo_root, from_remote_ref, clean_env,
  )
  let legacy_unchanged = (
      from_local_before is None || from_local_before == from_local_after
    ) &&
    (from_remote_before is None || from_remote_before == from_remote_after)
  if !legacy_unchanged {
    raise MigrationMismatch(
      detail="legacy branch '\{from_branch}' changed during migration",
    )
  }
  let target_streams = stream_events.keys().collect()
  target_streams.sort()
  let summary : MigrationSummary = {
    from_branch: from_branch.as_string(),
    to_branch: to_branch.as_string(),
    changes_verified: legacy_changes.length(),
    events_migrated,
    events_skipped,
    target_streams: ReadOnlyArray::from_array(target_streams),
    synced_to_origin,
    legacy_branch_unchanged: legacy_unchanged,
  }
  summary.to_outcome(format)
}

///|
/// Execute any parsed `FactoryCommand` and return its CLI `Outcome`.
pub async fn execute_factory(command : FactoryCommand) -> Outcome {
  execute_factory_inner(command) catch {
    FactoryJournalError::AdapterUnavailable(detail~) =>
      factory_failure_outcome([
        FactoryJournalError::AdapterUnavailable(detail~).message(),
      ])
    FactoryJournalError::InvalidBranch(detail~) =>
      factory_failure_outcome([
        FactoryJournalError::InvalidBranch(detail~).message(),
      ])
    FactoryJournalError::QuotaExceeded(detail~) =>
      factory_failure_outcome([
        FactoryJournalError::QuotaExceeded(detail~).message(),
      ])
    FactoryJournalError::JournalFailure(detail~) =>
      factory_failure_outcome([
        FactoryJournalError::JournalFailure(detail~).message(),
      ])
    FactoryJournalError::MigrationMismatch(detail~) =>
      factory_failure_outcome([
        FactoryJournalError::MigrationMismatch(detail~).message(),
      ])
    other => raise other
  }
}

///|
async fn execute_factory_inner(command : FactoryCommand) -> Outcome {
  let ctx = command.context()
  let repo_root = @async_fs.realpath(ctx.repository().text())
  let clean_env = clean_git_environment()
  let owner_policy = load_owner_policy(repo_root)
  let seed = @extension.digest(repo_root).text()[:8].to_owned()

  match command.action() {
    Migrate(from_branch~, to_branch~, format~) =>
      execute_factory_migrate(
        repo_root, from_branch, to_branch, owner_policy, clean_env, format,
      )
    Sync(remote~, format~) =>
      match ctx.storage() {
        Branch(branch_name~) =>
          match
            sync_factory_ledger(
              repo_root, branch_name, remote, owner_policy, clean_env,
            ) {
            Ok(summary) => summary.to_outcome(format)
            Err(msg) => factory_failure_outcome([msg])
          }
        Journal(branch_name~) => {
          let summary = if factory_journal_adapter_available() {
            let lock_file = resolve_journal_lock_path(
              repo_root, branch_name, clean_env,
            )
            with_ledger_lock(lock_file, () => {
              factory_journal_sync(repo_root, branch_name, remote)
            })
          } else {
            factory_journal_sync(repo_root, branch_name, remote)
          }
          summary.to_outcome(format)
        }
        Local(_) | InTree(_) =>
          factory_failure_outcome([
            "factory sync is only valid with --storage branch or --storage journal",
          ])
      }
    Open(
      change_id~,
      base_branch~,
      openspec_change~,
      required_checks~,
      loop_threshold~,
    ) => {
      let resolved = prepare_storage(repo_root, ctx.storage(), clean_env)
      with_storage_locked(repo_root, resolved, owner_policy, clean_env, true, () => {
        execute_write_locked(
          resolved,
          change_id,
          OpenChange(
            change_id~,
            base_branch~,
            openspec_change~,
            required_checks~,
            loop_threshold~,
          ),
          owner_policy,
          seed,
        )
      })
    }
    Close(change_id~, outcome~) => {
      let resolved = prepare_storage(repo_root, ctx.storage(), clean_env)
      with_storage_locked(repo_root, resolved, owner_policy, clean_env, true, () => {
        execute_write_locked(
          resolved,
          change_id,
          CloseChange(outcome~),
          owner_policy,
          seed,
        )
      })
    }
    RecordReview(
      change_id~,
      review_id~,
      kind~,
      scope_id~,
      revision~,
      reviewer~,
      findings~,
    ) => {
      let resolved = prepare_storage(repo_root, ctx.storage(), clean_env)
      with_storage_locked(repo_root, resolved, owner_policy, clean_env, true, () => {
        execute_write_locked(
          resolved,
          change_id,
          RecordReview(
            review_id~,
            kind~,
            scope_id~,
            revision~,
            reviewer~,
            findings~,
          ),
          owner_policy,
          seed,
        )
      })
    }
    AuthorizeReview(change_id~, kind~, scope_id~, authorized_by~, reason~) => {
      let resolved = prepare_storage(repo_root, ctx.storage(), clean_env)
      with_storage_locked(repo_root, resolved, owner_policy, clean_env, true, () => {
        execute_write_locked(
          resolved,
          change_id,
          AuthorizeAdditionalReview(kind~, scope_id~, authorized_by~, reason~),
          owner_policy,
          seed,
        )
      })
    }
    CloseFinding(change_id~, finding_id~, evidence_id~, note~, input_overrides~) => {
      let resolved = prepare_storage(repo_root, ctx.storage(), clean_env)
      let repo_digest = compute_repo_input_digest(
        repo_root,
        clean_env,
        exclude_rel_path=resolved.exclude_rel,
      )
      with_storage_locked(repo_root, resolved, owner_policy, clean_env, true, () => {
        let (state, _) = load_validated_change(
          resolved, change_id, owner_policy,
        )
        let current_inputs = resolve_current_inputs(
          state,
          @factory.RequiredCheckSet::empty(),
          repo_digest,
          input_overrides,
        )
        execute_write_locked(
          resolved,
          change_id,
          CloseFinding(finding_id~, evidence_id~, current_inputs~, note~),
          owner_policy,
          seed,
        )
      })
    }
    RecordEvidence(
      change_id~,
      evidence_id~,
      check_name~,
      kind~,
      revision~,
      input_digest~,
      target_env~,
      command_or_location~,
      addresses_findings~,
      addresses_situations~,
      outcome~,
    ) => {
      let resolved = prepare_storage(repo_root, ctx.storage(), clean_env)
      let digest = match input_digest {
        Some(d) => d
        None =>
          compute_repo_input_digest(
            repo_root,
            clean_env,
            exclude_rel_path=resolved.exclude_rel,
          )
      }
      with_storage_locked(repo_root, resolved, owner_policy, clean_env, true, () => {
        execute_write_locked(
          resolved,
          change_id,
          RecordEvidence(
            evidence_id~,
            check_name~,
            kind~,
            revision~,
            input_digest=digest,
            target_env~,
            command_or_location~,
            addresses_findings~,
            addresses_situations~,
            outcome~,
          ),
          owner_policy,
          seed,
        )
      })
    }
    OpenSituation(
      change_id~,
      situation_id~,
      kind~,
      summary~,
      input_digest~,
      check_name~,
    ) => {
      let resolved = prepare_storage(repo_root, ctx.storage(), clean_env)
      let digest = match input_digest {
        Some(d) => d
        None =>
          compute_repo_input_digest(
            repo_root,
            clean_env,
            exclude_rel_path=resolved.exclude_rel,
          )
      }
      with_storage_locked(repo_root, resolved, owner_policy, clean_env, true, () => {
        execute_write_locked(
          resolved,
          change_id,
          OpenSituation(
            situation_id~,
            kind~,
            summary~,
            input_digest=digest,
            check_name~,
          ),
          owner_policy,
          seed,
        )
      })
    }
    RecordAttempt(change_id~, situation_id~, input_digest~, outcome~) => {
      let resolved = prepare_storage(repo_root, ctx.storage(), clean_env)
      let digest = match input_digest {
        Some(d) => d
        None =>
          compute_repo_input_digest(
            repo_root,
            clean_env,
            exclude_rel_path=resolved.exclude_rel,
          )
      }
      with_storage_locked(repo_root, resolved, owner_policy, clean_env, true, () => {
        execute_write_locked(
          resolved,
          change_id,
          RecordAttempt(situation_id~, input_digest=digest, outcome~),
          owner_policy,
          seed,
        )
      })
    }
    EscalateSituation(change_id~, situation_id~, reason~) => {
      let resolved = prepare_storage(repo_root, ctx.storage(), clean_env)
      with_storage_locked(repo_root, resolved, owner_policy, clean_env, true, () => {
        execute_write_locked(
          resolved,
          change_id,
          EscalateSituation(situation_id~, reason~),
          owner_policy,
          seed,
        )
      })
    }
    ResolveSituation(change_id~, situation_id~, resolution~, input_overrides~) => {
      let resolved = prepare_storage(repo_root, ctx.storage(), clean_env)
      let repo_digest = compute_repo_input_digest(
        repo_root,
        clean_env,
        exclude_rel_path=resolved.exclude_rel,
      )
      with_storage_locked(repo_root, resolved, owner_policy, clean_env, true, () => {
        let (state, _) = load_validated_change(
          resolved, change_id, owner_policy,
        )
        let current_inputs = resolve_current_inputs(
          state,
          @factory.RequiredCheckSet::empty(),
          repo_digest,
          input_overrides,
        )
        execute_write_locked(
          resolved,
          change_id,
          ResolveSituation(situation_id~, resolution~, current_inputs~),
          owner_policy,
          seed,
        )
      })
    }
    RecordException(
      change_id~,
      exception_id~,
      finding_id~,
      scope~,
      rationale~,
      evidence_ref~,
      authorized_by~,
      author_actor~,
      check_name~,
      input_digest~,
      recorded_at_ms~,
      expires_at_ms~,
    ) => {
      let resolved = prepare_storage(repo_root, ctx.storage(), clean_env)
      let digest = match input_digest {
        Some(d) => d
        None =>
          compute_repo_input_digest(
            repo_root,
            clean_env,
            exclude_rel_path=resolved.exclude_rel,
          )
      }
      let recorded_at = match recorded_at_ms {
        Some(ts) => ts
        None => {
          let raw = @async.now()
          if raw < 0L {
            0L
          } else {
            raw
          }
        }
      }
      with_storage_locked(repo_root, resolved, owner_policy, clean_env, true, () => {
        execute_write_locked(
          resolved,
          change_id,
          RecordException(
            exception_id~,
            finding_id~,
            scope~,
            rationale~,
            evidence_ref~,
            authorized_by~,
            author_actor~,
            check_name~,
            input_digest=digest,
            recorded_at_ms=recorded_at,
            expires_at_ms~,
          ),
          owner_policy,
          seed,
        )
      })
    }
    InvalidateException(change_id~, exception_id~, reason~, invalidated_at_ms~) => {
      let resolved = prepare_storage(repo_root, ctx.storage(), clean_env)
      let invalidated_at = match invalidated_at_ms {
        Some(ts) => ts
        None => {
          let raw = @async.now()
          if raw < 0L {
            0L
          } else {
            raw
          }
        }
      }
      with_storage_locked(repo_root, resolved, owner_policy, clean_env, true, () => {
        execute_write_locked(
          resolved,
          change_id,
          InvalidateException(
            exception_id~,
            reason~,
            invalidated_at_ms=invalidated_at,
          ),
          owner_policy,
          seed,
        )
      })
    }
    CanAttempt(change_id~, situation_id~, input_digest~, format~) => {
      let resolved = prepare_storage(repo_root, ctx.storage(), clean_env)
      let digest = match input_digest {
        Some(d) => d
        None =>
          compute_repo_input_digest(
            repo_root,
            clean_env,
            exclude_rel_path=resolved.exclude_rel,
          )
      }
      let (state, _) = with_storage_locked(
        repo_root,
        resolved,
        owner_policy,
        clean_env,
        false,
        () => load_validated_change(resolved, change_id, owner_policy),
      )
      match @factory.can_attempt(state, situation_id, digest) {
        Allowed =>
          match format {
            Text =>
              {
                stdout: [
                  "allowed: situation '\{situation_id}' may be attempted on '\{digest}'",
                ],
                stderr: [],
                exit_code: Success,
              }
            JsonReport => {
              let json : Json = {
                "allowed": true,
                "situation_id": situation_id.as_string(),
                "input_digest": digest.as_string(),
              }
              { stdout: [json.stringify()], stderr: [], exit_code: Success, }
            }
          }
        Blocked(reason~) =>
          match format {
            Text => factory_failure_outcome([format_factory_rejection(reason)])
            JsonReport => {
              let json : Json = {
                "allowed": false,
                "situation_id": situation_id.as_string(),
                "input_digest": digest.as_string(),
                "reason": format_factory_rejection(reason),
              }
              { stdout: [json.stringify()], stderr: [], exit_code: Failure, }
            }
          }
      }
    }
    Brief(
      change_id~,
      extra_required_checks~,
      input_overrides~,
      now_ms~,
      format~,
    ) => {
      let resolved = prepare_storage(repo_root, ctx.storage(), clean_env)
      let repo_digest = compute_repo_input_digest(
        repo_root,
        clean_env,
        exclude_rel_path=resolved.exclude_rel,
      )
      let (state, _) = with_storage_locked(
        repo_root,
        resolved,
        owner_policy,
        clean_env,
        false,
        () => load_validated_change(resolved, change_id, owner_policy),
      )
      let current_inputs = resolve_current_inputs(
        state, extra_required_checks, repo_digest, input_overrides,
      )
      let eval_now = match now_ms {
        Some(ts) => ts
        None => {
          let raw = @async.now()
          if raw < 0L {
            0L
          } else {
            raw
          }
        }
      }
      let brief = @factory.project_resume_brief(
        state,
        current_inputs,
        extra_required_checks~,
        now_ms=eval_now,
      )
      let line = match format {
        Text => brief.to_text()
        JsonReport => brief.to_json().stringify()
      }
      { stdout: [line], stderr: [], exit_code: Success, }
    }
    Summary(
      change_id~,
      extra_required_checks~,
      input_overrides~,
      now_ms~,
      format~,
    ) => {
      let resolved = prepare_storage(repo_root, ctx.storage(), clean_env)
      let repo_digest = compute_repo_input_digest(
        repo_root,
        clean_env,
        exclude_rel_path=resolved.exclude_rel,
      )
      let (state, _) = with_storage_locked(
        repo_root,
        resolved,
        owner_policy,
        clean_env,
        false,
        () => load_validated_change(resolved, change_id, owner_policy),
      )
      let current_inputs = resolve_current_inputs(
        state, extra_required_checks, repo_digest, input_overrides,
      )
      let eval_now = match now_ms {
        Some(ts) => ts
        None => {
          let raw = @async.now()
          if raw < 0L {
            0L
          } else {
            raw
          }
        }
      }
      let summary = @factory.project_pr_summary(
        state,
        current_inputs,
        extra_required_checks~,
        now_ms=eval_now,
      )
      let line = match format {
        Text => summary.to_markdown()
        JsonReport => {
          let json : Json = {
            "change_id": change_id.as_string(),
            "evaluated_at_ms": eval_now.to_double(),
            "markdown": summary.to_markdown(),
          }
          json.stringify()
        }
      }
      { stdout: [line], stderr: [], exit_code: Success, }
    }
    Health(format~) => {
      let resolved = prepare_storage(repo_root, ctx.storage(), clean_env)
      let streams : Array[ReadOnlyArray[@factory.FactoryEvent]] = match
        resolved.journal_branch {
        Some(journal_branch) => {
          let history = factory_journal_effective_history(
            resolved.repo_root,
            journal_branch,
          )
          let by_change = decode_factory_journal_history(history)
          let keys = by_change.keys().collect()
          keys.sort()
          let out : Array[ReadOnlyArray[@factory.FactoryEvent]] = []
          for cid_str in keys {
            guard by_change.get(cid_str) is Some(identified) else { continue }
            match @factory.validate_change_stream(identified, owner_policy~) {
              Ok(_) => out.push(identified.map(item => item.event()))
              Err(conflict) =>
                fail(
                  "ledger stream '\{cid_str}' failed admission check: \{format_merge_conflict(conflict)}",
                )
            }
          }
          out
        }
        None =>
          with_storage_locked(
            repo_root,
            resolved,
            owner_policy,
            clean_env,
            false,
            () => {
              let out : Array[ReadOnlyArray[@factory.FactoryEvent]] = []
              let changes_root = "\{resolved.store_root}/changes"
              let root_kind : @async_fs.FileKind? = Some(
                @async_fs.kind(resolved.store_root, follow_symlink=false),
              ) catch {
                @os_error.OSError(_) as os_err if os_err.is_ENOENT() => None
                err =>
                  fail(
                    "containment error: cannot inspect store root '\{resolved.store_root}': \{err}",
                  )
              }
              if root_kind is Some(SymLink) {
                fail(
                  "containment error: store root is a symbolic link: \{resolved.store_root}",
                )
              }
              let ch_kind : @async_fs.FileKind? = Some(
                @async_fs.kind(changes_root, follow_symlink=false),
              ) catch {
                @os_error.OSError(_) as os_err if os_err.is_ENOENT() => None
                err =>
                  fail(
                    "containment error: cannot inspect 'changes' dir '\{changes_root}': \{err}",
                  )
              }
              if ch_kind is Some(SymLink) {
                fail(
                  "containment error: 'changes' directory is a symbolic link: \{changes_root}",
                )
              }
              if ch_kind is None {
                return out
              }
              let entries = @async_fs.readdir(
                changes_root,
                include_hidden=false,
                include_special=false,
                sort=true,
              )
              for entry in entries {
                let cid = Some(@factory.ChangeId(entry)) catch { _ => None }
                match cid {
                  Some(change_id) => {
                    let (_, identified) = load_validated_change(
                      resolved, change_id, owner_policy,
                    )
                    out.push(identified.map(item => item.event()))
                  }
                  None => ()
                }
              }
              out
            },
          )
      }
      let health = @factory.fold_factory_health(
        ReadOnlyArray::from_array(streams),
      )
      let line = match format {
        Text =>
          "factory health: changes=\{health.total_changes()} (open=\{health.open_changes()}, merged=\{health.merged_changes()}, abandoned=\{health.abandoned_changes()}), findings=\{health.open_findings()} open / \{health.closed_findings()} closed, loop_escalations=\{health.non_converging_loop_escalations()}, waivers=\{health.owner_waivers()}, events=\{health.recorded_events()}"
        JsonReport => health.to_json().stringify()
      }
      { stdout: [line], stderr: [], exit_code: Success, }
    }
  }
}
