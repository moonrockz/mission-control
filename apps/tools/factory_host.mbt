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
  store_root : String
  worktree : LedgerWorktree?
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
      { store_root: wt.worktree_dir(), worktree: Some(wt), exclude_rel: None, }
    }
    Local(path~) | InTree(path~) => {
      let resolved = resolve_store_path(repo_root, path.text(), host)
      let exclude_rel = relative_path_within_repo(repo_root, resolved, host)
      if exclude_rel is Some(rel) {
        verify_no_symlink_components(repo_root, rel)
      }
      { store_root: resolved, worktree: None, exclude_rel, }
    }
  }
}

///|
/// Execute `body` inside ONE lock acquisition (for `branch` mode), ensuring
/// worktree initialization, identity verification, and pending-checkout
/// recovery happen inside that SAME lock acquisition as the read or write (HAR-2).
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
    None => body()
  }
}

///|
/// Load and policy-validate a change stream + manifest from disk (AR-5, S2CR-7,
/// HAR-5). Must be called inside `with_storage_locked`.
async fn load_validated_change(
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
/// recovery, pre-load admission, containment check, and atomic `DeciderRunner`
/// persistence, HAR-2).
async fn execute_write_locked(
  store_root : String,
  change_id : @factory.ChangeId,
  cmd : @factory.FactoryCommand,
  owner_policy : @factory.OwnerPolicy,
  seed : String,
) -> Outcome {
  ignore(load_validated_change(store_root, change_id, owner_policy))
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

///|
/// Execute any parsed `FactoryCommand` and return its CLI `Outcome`.
pub async fn execute_factory(command : FactoryCommand) -> Outcome {
  let ctx = command.context()
  let repo_root = @async_fs.realpath(ctx.repository().text())
  let clean_env = clean_git_environment()
  let owner_policy = load_owner_policy(repo_root)
  let seed = @extension.digest(repo_root).text()[:8].to_owned()

  match command.action() {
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
        Local(_) | InTree(_) =>
          factory_failure_outcome([
            "factory sync is only valid with --storage branch",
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
          resolved.store_root,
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
          resolved.store_root,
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
          resolved.store_root,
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
          resolved.store_root,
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
          resolved.store_root,
          change_id,
          owner_policy,
        )
        let current_inputs = resolve_current_inputs(
          state,
          @factory.RequiredCheckSet::empty(),
          repo_digest,
          input_overrides,
        )
        execute_write_locked(
          resolved.store_root,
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
          resolved.store_root,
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
          resolved.store_root,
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
          resolved.store_root,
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
          resolved.store_root,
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
          resolved.store_root,
          change_id,
          owner_policy,
        )
        let current_inputs = resolve_current_inputs(
          state,
          @factory.RequiredCheckSet::empty(),
          repo_digest,
          input_overrides,
        )
        execute_write_locked(
          resolved.store_root,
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
          resolved.store_root,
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
          resolved.store_root,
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
        () => {
          load_validated_change(resolved.store_root, change_id, owner_policy)
        },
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
        () => {
          load_validated_change(resolved.store_root, change_id, owner_policy)
        },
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
        () => {
          load_validated_change(resolved.store_root, change_id, owner_policy)
        },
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
      let streams : Array[ReadOnlyArray[@factory.FactoryEvent]] = with_storage_locked(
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
                  resolved.store_root,
                  change_id,
                  owner_policy,
                )
                out.push(identified.map(item => item.event()))
              }
              None => ()
            }
          }
          out
        },
      )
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
