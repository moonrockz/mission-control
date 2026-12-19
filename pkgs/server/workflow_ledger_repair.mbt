// Confirmed repair execution, immutable copies, exclusive locking, post-change
// verification + rollback, undo with interrupted-repair recovery, repair
// history scanning, and earlier-server version refusal
// (`repair-ledger-records` Tasks 3.3 & 3.4, SAFE-1, findings 2, 3, 4, 10).

///|
/// Request to execute a digest-bound ledger repair on `WorkflowLedgerStore`.
pub(all) struct LedgerRepairConfirmSpec {
  shared : @workflow_ledger.SharedRecordsStatus
  choices : ReadOnlyArray[@workflow_ledger.RepairSelection]
  expected_digest : @workflow_ledger.PreviewDigest
  repair_id : @workflow_ledger.RepairId
  producer : @workflow_ledger.ProducerRef
  recorded_at : @app.UnixMillis
  default_reason : @workflow_ledger.Rationale
  mode : @workflow_ledger.RepairPlanMode
}

///|
/// Outcome of executing a confirmed ledger repair (`SAFE-1`).
#derive(Eq, Debug)
pub(all) enum LedgerRepairConfirmOutcome {
  /// Files changed atomically, copies and plan saved, post-change check passed.
  Repaired(
    record~ : @workflow_ledger.RepairArchiveRecord,
    plan~ : @workflow_ledger.LedgerRepairPlan,
  )
  /// Files or shared records changed since preview; nothing was touched.
  DigestMismatch(fresh_plan~ : @workflow_ledger.LedgerRepairPlan)
  /// Plan had blockers (e.g. unchosen `TwoRecords`); nothing was touched.
  Blocked(
    reasons~ : ReadOnlyArray[String],
    fresh_plan~ : @workflow_ledger.LedgerRepairPlan,
  )
  /// No file changes were needed; nothing was touched.
  NothingToRepair(fresh_plan~ : @workflow_ledger.LedgerRepairPlan)
  /// Post-change verification failed and all modified files were rolled back.
  RolledBack(reason~ : String)
}

///|
/// Outcome of undoing a previous ledger repair (`SAFE-1`, finding 10).
#derive(Eq, Debug)
pub(all) enum LedgerRepairUndoOutcome {
  Undone(record~ : @workflow_ledger.RepairUndoRecord)
  Refused(reason~ : String)
}

///|
/// Optional whitebox fault-injection hooks for deterministic crash, full-disk,
/// and rollback verification (`SAFE-1`, finding 10).
priv struct RepairFaultHook {
  before_copy : ((String) -> Unit raise WorkflowLedgerStoreError)?
  before_plan : (() -> Unit raise WorkflowLedgerStoreError)?
  before_apply_file : ((Int32, @workflow_ledger.RepairFileSlot) -> Unit raise WorkflowLedgerStoreError)?
  after_apply_file : ((Int32, @workflow_ledger.RepairFileSlot) -> Unit raise WorkflowLedgerStoreError)?
  after_all_files : (async () -> Unit raise WorkflowLedgerStoreError)?
}

///|
fn RepairFaultHook::none() -> RepairFaultHook {
  {
    before_copy: None,
    before_plan: None,
    before_apply_file: None,
    after_apply_file: None,
    after_all_files: None,
  }
}

///|
/// Refuses running a repair while an earlier version of Mission Control runs
/// for the same instance (`SAFE-1`, finding 2).
pub fn verify_running_server_supports_repair(
  running_version : @contracts.Version,
  current_version~ : @contracts.Version = @contracts.version(),
  instance_option~ : String = "",
) -> Result[Unit, String] {
  if running_version < current_version {
    Err(
      "Mission Control \{running_version.to_string()} is running for this instance, which is an earlier version that cannot safely share a repaired ledger. Stop it first: mission-control stop\{instance_option}",
    )
  } else {
    Ok(())
  }
}

///|
/// Inspects `server.json` inside an instance folder and refuses if an earlier
/// version of Mission Control is currently recorded as running (`SAFE-1`,
/// finding 2). Returns `Ok(())` when no server is running or the running
/// server is at least `current_version`.
pub async fn check_instance_server_for_repair(
  instance_dir : @core.FolderPath,
  current_version~ : @contracts.Version = @contracts.version(),
  instance_option~ : String = "",
) -> Result[Unit, String] {
  let path = instance_dir.child("server.json").to_string()
  let text_opt : String? = Some(@fs.read_file(path).text()) catch { _ => None }
  guard text_opt is Some(text) else { return Ok(()) }
  let rec_opt : @core.ServerRecord? = Some(@core.ServerRecord::of_text(text)) catch {
    _ => None
  }
  match rec_opt {
    Some(Running(version~, ..)) =>
      verify_running_server_supports_repair(
        version,
        current_version~,
        instance_option~,
      )
    _ => Ok(())
  }
}

///|
/// Closes and drops any open `JsonlStore` handle cached by
/// `JsonlWorkflowLedgerStore` for `project_id` so the next read starts from
/// byte 0 (`SAFE-1`).
async fn JsonlWorkflowLedgerStore::close_project_store(
  self : JsonlWorkflowLedgerStore,
  project_id : @app.ProjectId,
) -> Unit noraise {
  self.stores_mutex.acquire()
  let existing = self.project_stores.get(project_id)
  if existing is Some(_) {
    ignore(self.project_stores.remove(project_id))
  }
  self.stores_mutex.release()
  if existing is Some(store) {
    store.close() catch {
      _ => ()
    }
  }
}

///|
/// Verifies that `path` resolves strictly inside `resolved_proj` and outside
/// every registered Git repository (`SAFE-1`, containment boundary).
async fn JsonlWorkflowLedgerStore::verify_contained_path(
  self : JsonlWorkflowLedgerStore,
  resolved_proj : @core.FolderPath,
  path : @core.FolderPath,
) -> @core.FolderPath raise WorkflowLedgerStoreError {
  let resolved = verify_folder_outside_git_with(
    path,
    (self.workspace_roots_fn)(),
    self.probe.val,
  ) catch {
    err => raise map_containment_err(err)
  }
  if !resolved_proj.contains(resolved) {
    raise LedgerStorePathEscapesRoot(
      store_path=resolved.to_string(),
      expected_root=resolved_proj.to_string(),
    )
  }
  resolved
}

///|
/// Resolves a `RepairFileSlot` to its path inside `resolved_proj` after
/// verifying safe single-segment filename rules (`SAFE-1`).
fn resolve_repair_slot_path(
  resolved_proj : @core.FolderPath,
  slot : @workflow_ledger.RepairFileSlot,
) -> @core.FolderPath raise WorkflowLedgerStoreError {
  match slot {
    DescriptionFile => resolved_proj.child(@workflow_ledger.description_file)
    ReceiptsFile => resolved_proj.child(@workflow_ledger.receipts_file)
    StreamFileSlot(name~) => {
      guard @workflow_ledger.is_safe_stream_filename(name) else {
        raise LedgerStorePathEscapesRoot(
          store_path=name,
          expected_root=resolved_proj.to_string(),
        )
      }
      resolved_proj.child("streams").child(name)
    }
  }
}

///|
/// Writes `bytes` atomically (temp file + fsync + atomic replace) via
/// `PrivateOsFileSystem`.
async fn write_repair_file_atomic(
  fs : PrivateOsFileSystem,
  path : @core.FolderPath,
  bytes : Bytes,
  operation : String,
) -> Unit raise WorkflowLedgerStoreError {
  let fs_path = @jsonl_core.FsPath(path.to_string()) catch {
    err => raise LedgerIoError(operation~, reason=@debug.to_string(err))
  }
  fs.write_atomic(fs_path, bytes, sync=Full) catch {
    err => raise LedgerIoError(operation~, reason=@debug.to_string(err))
  }
}

///|
/// Ensures `dir` exists with private permissions (`0o700`).
async fn ensure_private_dir(
  fs : PrivateOsFileSystem,
  dir : @core.FolderPath,
  operation : String,
) -> Unit raise WorkflowLedgerStoreError {
  let fs_path = @jsonl_core.FsPath(dir.to_string()) catch {
    err => raise LedgerIoError(operation~, reason=@debug.to_string(err))
  }
  fs.mkdir_all(fs_path) catch {
    err => raise LedgerIoError(operation~, reason=@debug.to_string(err))
  }
}

///|
/// Removes a file if present; ignores `ENOENT`.
async fn remove_file_if_exists(
  path : @core.FolderPath,
  operation : String,
) -> Unit raise WorkflowLedgerStoreError {
  @fs.remove(path.to_string()) catch {
    @os_error.OSError(_) as err if err.is_ENOENT() => ()
    err => raise LedgerIoError(operation~, reason=reason_of(err))
  }
}

///|
/// Acquires the exclusive cross-process `eventing-jsonl` `store.lock` for
/// `resolved_proj` and executes `body`.
async fn[T] with_exclusive_store_lock(
  fs : PrivateOsFileSystem,
  resolved_proj : @core.FolderPath,
  body : async () -> T raise WorkflowLedgerStoreError,
) -> T raise WorkflowLedgerStoreError {
  ensure_private_dir(fs, resolved_proj, "mkdir(project)")
  let lock_path = @jsonl_core.FsPath(
    resolved_proj.child("store.lock").to_string(),
  ) catch {
    err =>
      raise LedgerIoError(operation="store.lock", reason=@debug.to_string(err))
  }
  let mut result : Result[T, WorkflowLedgerStoreError]? = None
  fs.with_lock(
    lock_path,
    mode=Exclusive,
    timeout=@jsonl_core.LockTimeout::default(),
    stale_ttl=@jsonl_core.StaleLockTtl::default(),
    body=() => {
      let r : Result[T, WorkflowLedgerStoreError] = Ok(body()) catch {
        err => Err(err)
      }
      result = Some(r)
    },
  ) catch {
    err =>
      raise LedgerIoError(
        operation="lock(store.lock)",
        reason=@debug.to_string(err),
      )
  }
  match result {
    Some(Ok(v)) => v
    Some(Err(err)) => raise err
    None =>
      raise LedgerIoError(
        operation="lock(store.lock)",
        reason="lock body did not complete",
      )
  }
}

///|
/// Reads all recorded repair plans (`repairs/<id>/plan.json`) and optional undo
/// markers (`repairs/<id>/undone.json`) from `resolved_proj`, skipping
/// rolled-back plans (`rolled_back.json`), enforcing strict symlink/subtree
/// containment, and sorting by `(recorded_at, repair_id)`.
async fn JsonlWorkflowLedgerStore::read_repair_history_dir(
  self : JsonlWorkflowLedgerStore,
  project_id : @app.ProjectId,
  resolved_proj : @core.FolderPath,
) -> ReadOnlyArray[
  (@workflow_ledger.RepairArchiveRecord, @workflow_ledger.RepairUndoState),
] raise WorkflowLedgerStoreError {
  let repairs_dir = resolved_proj.child("repairs")
  ignore(self.verify_contained_path(resolved_proj, repairs_dir))
  let names = ledger_folder_names(repairs_dir)
  let out : Array[
    (@workflow_ledger.RepairArchiveRecord, @workflow_ledger.RepairUndoState),
  ] = []
  for name in names {
    guard @workflow_ledger.is_safe_single_segment_filename(name) else {
      raise LedgerStorePathEscapesRoot(
        store_path=name,
        expected_root=resolved_proj.to_string(),
      )
    }
    if name.has_prefix("unfinished-") {
      continue
    }
    let sub = repairs_dir.child(name)
    ignore(self.verify_contained_path(resolved_proj, sub))
    let rollback_path = sub.child("rolled_back.json")
    ignore(self.verify_contained_path(resolved_proj, rollback_path))
    if read_ledger_file(rollback_path) is Some(_) {
      continue
    }
    let plan_path = sub.child("plan.json")
    ignore(self.verify_contained_path(resolved_proj, plan_path))
    let plan_bytes_opt = read_ledger_file(plan_path)
    guard plan_bytes_opt is Some(plan_bytes) else { continue }
    let plan_text = @utf8.decode(plan_bytes) catch { _ => continue }
    let plan_json = @json.parse(plan_text) catch { _ => continue }
    let archive = @workflow_ledger.decode_repair_archive_json(plan_json) catch {
      _ => continue
    }
    guard archive.project == project_id && archive.repair_id.as_str() == name else {
      continue
    }
    let undo_path = sub.child("undone.json")
    ignore(self.verify_contained_path(resolved_proj, undo_path))
    let undo_state : @workflow_ledger.RepairUndoState = match
      read_ledger_file(undo_path) {
      Some(ub) => {
        let parsed : @workflow_ledger.RepairUndoRecord? = try {
          let ut = @utf8.decode(ub)
          let uj = @json.parse(ut)
          Some(@workflow_ledger.decode_repair_undo_json(uj))
        } catch {
          _ => None
        }
        match parsed {
          Some(rec) => Undone(rec)
          None => UndoneUnreadable
        }
      }
      None => NotUndone
    }
    out.push((archive, undo_state))
  }
  out.sort_by((a, b) => {
    let t = a.0.recorded_at.to_int64().compare(b.0.recorded_at.to_int64())
    if t != 0 {
      t
    } else {
      a.0.repair_id.as_str().compare(b.0.repair_id.as_str())
    }
  })
  ReadOnlyArray::from_array(out)
}

///|
/// Restores previously modified slots from `before_dir` during a post-check
/// rollback. Returns the list of slot paths that could NOT be restored so the
/// caller only writes `rolled_back.json` when every modified slot was cleanly
/// restored (`P2-1`).
async fn rollback_repair_changes(
  fs : PrivateOsFileSystem,
  resolved_proj : @core.FolderPath,
  before_dir : @core.FolderPath,
  changes : ArrayView[@workflow_ledger.PlannedFileAction],
) -> Array[String] noraise {
  let failed : Array[String] = []
  let mut i = changes.length() - 1
  while i >= 0 {
    let change = changes[i]
    let slot = change.slot()
    let target = resolve_repair_slot_path(resolved_proj, slot) catch {
      _ => {
        failed.push(slot.relative_path())
        i -= 1
        continue
      }
    }
    match change {
      WriteFile(before_bytes=None, ..) =>
        remove_file_if_exists(target, "rollback_remove") catch {
          _ => failed.push(slot.relative_path())
        }
      WriteFile(before_bytes=Some(_), ..) | RemoveFile(..) => {
        let copy_path = before_dir.child(
          @workflow_ledger.repair_before_copy_name(slot),
        )
        let bytes_opt = read_ledger_file(copy_path) catch { _ => None }
        match bytes_opt {
          Some(orig_bytes) => {
            let mut ok = true
            if slot is StreamFileSlot(_) {
              ensure_private_dir(
                fs,
                resolved_proj.child("streams"),
                "rollback_mkdir",
              ) catch {
                _ => ok = false
              }
            }
            if ok {
              write_repair_file_atomic(fs, target, orig_bytes, "rollback_write") catch {
                _ => ok = false
              }
            }
            if !ok {
              failed.push(slot.relative_path())
            }
          }
          None => failed.push(slot.relative_path())
        }
      }
    }
    i -= 1
  }
  failed
}

///|
/// Runs `LedgerCheckStepper` cooperatively in chunks so large ledgers yield to
/// concurrent server requests during check and post-repair verification.
async fn check_ledger_cooperative(
  folder : @workflow_ledger.LedgerFolder,
) -> @workflow_ledger.LedgerCheck noraise {
  let stepper = @workflow_ledger.LedgerCheckStepper(folder)
  while true {
    match stepper.step(auto_check_lines_per_chunk) {
      Some(res) => return res
      None => @async.pause()
    }
  }
  abort("unreachable")
}

///|
/// Internal confirmed repair execution with optional whitebox fault-injection
/// hook for deterministic crash and full-disk tests.
async fn JsonlWorkflowLedgerStore::confirm_repair_with_hook(
  self : JsonlWorkflowLedgerStore,
  project_id : @app.ProjectId,
  spec : LedgerRepairConfirmSpec,
  hook : RepairFaultHook,
) -> LedgerRepairConfirmOutcome raise WorkflowLedgerStoreError {
  if self.closed {
    raise LedgerIoError(operation="confirm_repair", reason="store is closed")
  }
  let mut outcome : LedgerRepairConfirmOutcome? = None
  WorkflowLedgerStore::with_project_lock(self, project_id, () => {
    let (_, resolved_proj) = self.verify_project_subtree(project_id)
    self.verify_streams_entries(project_id)
    // Close our open store handle BEFORE taking the exclusive store lock so we
    // never deadlock with ourselves and the next read starts from byte 0.
    self.close_project_store(project_id)
    let fs = PrivateOsFileSystem()
    let res : LedgerRepairConfirmOutcome = with_exclusive_store_lock(
      fs,
      resolved_proj,
      () => {
        let current = read_ledger_files(project_id, resolved_proj)
        let check_before = check_ledger_cooperative(current.folder)
        let raw_plan = @workflow_ledger.plan_ledger_repair(
          {
            folder: current.folder,
            shared: spec.shared,
            choices: spec.choices,
            repair_id: spec.repair_id,
            producer: spec.producer,
            recorded_at: spec.recorded_at,
            default_reason: spec.default_reason,
            mode: spec.mode,
          },
          precomputed_check=Some(check_before),
          include_preview=!(spec.mode is Automatic),
          compute_check_after=false,
        )
        let expected_check_after = if raw_plan.file_changes.is_empty() {
          check_before
        } else {
          let planned_folder = @workflow_ledger.apply_planned_file_changes(
            current.folder,
            raw_plan.file_changes[:],
          )
          check_ledger_cooperative(planned_folder)
        }
        let fresh_plan : @workflow_ledger.LedgerRepairPlan = {
          ..raw_plan,
          check_after: expected_check_after,
        }
        if fresh_plan.preview_digest != spec.expected_digest {
          return DigestMismatch(fresh_plan~)
        }
        if !fresh_plan.blockers.is_empty() {
          return Blocked(reasons=fresh_plan.blockers, fresh_plan~)
        }
        if fresh_plan.file_changes.is_empty() {
          return NothingToRepair(fresh_plan~)
        }

        // 1. Save immutable copies of every affected file BEFORE the first edit.
        let repair_dir = resolved_proj
          .child("repairs")
          .child(spec.repair_id.as_str())
        ignore(self.verify_contained_path(resolved_proj, repair_dir))
        let plan_path = repair_dir.child("plan.json")
        ignore(self.verify_contained_path(resolved_proj, plan_path))
        if read_ledger_file(plan_path) is Some(_) {
          raise LedgerIoError(
            operation="confirm_repair",
            reason="Repair identifier '\{spec.repair_id.as_str()}' already exists; immutable copies cannot be overwritten.",
          )
        }
        let before_dir = repair_dir.child("before")
        ignore(self.verify_contained_path(resolved_proj, before_dir))
        ensure_private_dir(fs, before_dir, "mkdir(repairs/before)")
        for change in fresh_plan.file_changes {
          let target_check = resolve_repair_slot_path(
            resolved_proj,
            change.slot(),
          )
          ignore(self.verify_contained_path(resolved_proj, target_check))
          let copy_bytes_opt : (String, Bytes)? = match change {
            WriteFile(slot~, before_bytes=Some(b), ..) =>
              Some((@workflow_ledger.repair_before_copy_name(slot), b))
            RemoveFile(slot~, before_bytes~, ..) =>
              Some(
                (@workflow_ledger.repair_before_copy_name(slot), before_bytes),
              )
            WriteFile(before_bytes=None, ..) => None
          }
          if copy_bytes_opt is Some((copy_name, orig_bytes)) {
            let copy_path = before_dir.child(copy_name)
            ignore(self.verify_contained_path(resolved_proj, copy_path))
            if hook.before_copy is Some(f) {
              f(copy_name)
            }
            write_repair_file_atomic(
              fs,
              copy_path,
              orig_bytes,
              "save_copy(\{copy_name})",
            )
          }
        }

        // 2. Write immutable `plan.json` (with old and new digests) before first edit.
        let record = @workflow_ledger.repair_archive_record_of_plan(fresh_plan)
        let plan_bytes = @utf8.encode(
          "\{@workflow_ledger.encode_repair_archive_json(record).stringify()}\n",
        )
        if hook.before_plan is Some(f) {
          f()
        }
        write_repair_file_atomic(fs, plan_path, plan_bytes, "save_repair_plan")

        // 3. Replace each file atomically in canonical order (receipts LAST).
        let applied : Array[@workflow_ledger.PlannedFileAction] = []
        for idx, change in fresh_plan.file_changes {
          let slot = change.slot()
          if hook.before_apply_file is Some(f) {
            f(idx, slot)
          }
          let target = resolve_repair_slot_path(resolved_proj, slot)
          ignore(self.verify_contained_path(resolved_proj, target))
          match change {
            WriteFile(after_bytes~, ..) => {
              if slot is StreamFileSlot(_) {
                ensure_private_dir(
                  fs,
                  resolved_proj.child("streams"),
                  "mkdir(streams)",
                )
              }
              write_repair_file_atomic(
                fs,
                target,
                after_bytes,
                "write(\{slot.relative_path()})",
              )
            }
            RemoveFile(..) =>
              remove_file_if_exists(target, "remove(\{slot.relative_path()})")
          }
          applied.push(change)
          if hook.after_apply_file is Some(f) {
            f(idx, slot)
          }
        }

        if hook.after_all_files is Some(f) {
          f()
        }

        // 4. Verify new bytes on disk with pure `check_ledger` while still locked
        //    (allowing unrelated `PossiblyNewer` or intentionally-skipped findings
        //    that were already present in `fresh_plan.check_after` — finding 3).
        let after_files = read_ledger_files(project_id, resolved_proj)
        let actual_check = check_ledger_cooperative(after_files.folder)
        if actual_check != fresh_plan.check_after {
          let failed_slots = rollback_repair_changes(
            fs,
            resolved_proj,
            before_dir,
            applied[:],
          )
          if failed_slots.is_empty() {
            let rb_bytes = @utf8.encode(
              Json::object({
                "schema_version": @json.to_json(
                  @workflow_ledger.workflow_ledger_repair_record_schema_version,
                ),
                "repair_id": Json::string(spec.repair_id.as_str()),
                "reason": Json::string("post_repair_check_mismatch"),
              }).stringify() +
              "\n",
            )
            write_repair_file_atomic(
              fs,
              repair_dir.child("rolled_back.json"),
              rb_bytes,
              "save_rollback_marker",
            ) catch {
              _ => ()
            }
            return RolledBack(
              reason="Post-repair verification found unexpected faults on disk; restored all files from saved copies.",
            )
          }
          return RolledBack(
            reason="Post-repair verification found unexpected faults on disk, and rollback could not restore \{failed_slots.iter().join(", ")}. Saved copies remain intact; run `mission-control ledger repair undo \{spec.repair_id.as_str()}` once disk space or permissions recover.",
          )
        }
        Repaired(record~, plan=fresh_plan)
      },
    )
    // Ensure store stays closed before releasing project lock so next read
    // reopens cleanly from byte 0 (`SAFE-1`).
    self.close_project_store(project_id)
    outcome = Some(res)
  })
  match outcome {
    Some(o) => o
    None =>
      raise LedgerIoError(
        operation="confirm_repair",
        reason="repair did not return an outcome",
      )
  }
}

///|
pub impl WorkflowLedgerStore for JsonlWorkflowLedgerStore with fn confirm_repair(
  self,
  project_id,
  spec,
) {
  self.confirm_repair_with_hook(project_id, spec, RepairFaultHook::none())
}

///|
pub impl WorkflowLedgerStore for JsonlWorkflowLedgerStore with fn undo_repair(
  self,
  project_id,
  repair_id,
  producer,
  undone_at,
) {
  if self.closed {
    raise LedgerIoError(operation="undo_repair", reason="store is closed")
  }
  let mut outcome : LedgerRepairUndoOutcome? = None
  WorkflowLedgerStore::with_project_lock(self, project_id, () => {
    let (_, resolved_proj) = self.verify_project_subtree(project_id)
    self.verify_streams_entries(project_id)
    self.close_project_store(project_id)
    let fs = PrivateOsFileSystem()
    let res : LedgerRepairUndoOutcome = with_exclusive_store_lock(
      fs,
      resolved_proj,
      () => {
        let repair_dir = resolved_proj
          .child("repairs")
          .child(repair_id.as_str())
        ignore(self.verify_contained_path(resolved_proj, repair_dir))
        let plan_path = repair_dir.child("plan.json")
        ignore(self.verify_contained_path(resolved_proj, plan_path))
        let plan_bytes = match read_ledger_file(plan_path) {
          Some(b) => b
          None =>
            return LedgerRepairUndoOutcome::Refused(
              reason="Repair '\{repair_id.as_str()}' was not found for this project.",
            )
        }
        let rb_path = repair_dir.child("rolled_back.json")
        ignore(self.verify_contained_path(resolved_proj, rb_path))
        if read_ledger_file(rb_path) is Some(_) {
          return LedgerRepairUndoOutcome::Refused(
            reason="Repair '\{repair_id.as_str()}' was already rolled back.",
          )
        }
        let undo_path = repair_dir.child("undone.json")
        ignore(self.verify_contained_path(resolved_proj, undo_path))
        if read_ledger_file(undo_path) is Some(_) {
          return LedgerRepairUndoOutcome::Refused(
            reason="Repair '\{repair_id.as_str()}' was already undone.",
          )
        }
        let plan_text = @utf8.decode(plan_bytes) catch {
          err =>
            return LedgerRepairUndoOutcome::Refused(
              reason="Saved repair plan '\{repair_id.as_str()}' is not valid UTF-8: \{@debug.to_string(err)}",
            )
        }
        let plan_json = @json.parse(plan_text) catch {
          err =>
            return LedgerRepairUndoOutcome::Refused(
              reason="Saved repair plan '\{repair_id.as_str()}' is not valid JSON: \{err}",
            )
        }
        let archive = @workflow_ledger.decode_repair_archive_json(plan_json) catch {
          err =>
            return LedgerRepairUndoOutcome::Refused(
              reason="Saved repair plan '\{repair_id.as_str()}' is damaged: \{err.message()}",
            )
        }
        guard archive.project == project_id && archive.repair_id == repair_id else {
          return LedgerRepairUndoOutcome::Refused(
            reason="Saved repair plan '\{repair_id.as_str()}' does not belong to this project or identifier.",
          )
        }

        // Read current bytes for every file listed in `plan.json` after verifying containment.
        let current_map : Map[@workflow_ledger.RepairFileSlot, Bytes?] = Map([])
        for f in archive.files {
          let target = resolve_repair_slot_path(resolved_proj, f.slot)
          ignore(self.verify_contained_path(resolved_proj, target))
          current_map[f.slot] = read_ledger_file(target)
        }

        let actions = match
          @workflow_ledger.check_undo_eligibility(archive, current_map) {
          Ok(a) => a
          Err(err) =>
            return LedgerRepairUndoOutcome::Refused(reason=err.message())
        }

        // Pre-load and digest-verify every copy from `before/` before writing anything.
        let before_dir = repair_dir.child("before")
        ignore(self.verify_contained_path(resolved_proj, before_dir))
        let copy_payloads : Map[String, Bytes] = Map([])
        for action in actions {
          if action is RestoreFromCopy(before_copy~, before_digest~, slot~) {
            let copy_path = before_dir.child(before_copy)
            ignore(self.verify_contained_path(resolved_proj, copy_path))
            let bytes = match read_ledger_file(copy_path) {
              Some(b) => b
              None =>
                return LedgerRepairUndoOutcome::Refused(
                  reason="Saved copy '\{before_copy}' for '\{slot.file_name()}' is missing.",
                )
            }
            if @workflow_ledger.bytes_sha256_digest(bytes) != before_digest {
              return LedgerRepairUndoOutcome::Refused(
                reason="Saved copy '\{before_copy}' for '\{slot.file_name()}' no longer matches its recorded digest.",
              )
            }
            copy_payloads[before_copy] = bytes
          }
        }

        // Restore files in reverse order (receipts first, streams, description).
        let mut i = actions.length() - 1
        while i >= 0 {
          match actions[i] {
            AlreadyAtBeforeState(..) => ()
            RemoveCreatedFile(slot~) => {
              let target = resolve_repair_slot_path(resolved_proj, slot)
              ignore(self.verify_contained_path(resolved_proj, target))
              remove_file_if_exists(
                target,
                "undo_remove(\{slot.relative_path()})",
              )
            }
            RestoreFromCopy(slot~, before_copy~, ..) =>
              if copy_payloads.get(before_copy) is Some(orig_bytes) {
                let target = resolve_repair_slot_path(resolved_proj, slot)
                ignore(self.verify_contained_path(resolved_proj, target))
                if slot is StreamFileSlot(_) {
                  ensure_private_dir(
                    fs,
                    resolved_proj.child("streams"),
                    "undo_mkdir(streams)",
                  )
                }
                write_repair_file_atomic(
                  fs,
                  target,
                  orig_bytes,
                  "undo_write(\{slot.relative_path()})",
                )
              }
          }
          i -= 1
        }

        let undo_record : @workflow_ledger.RepairUndoRecord = {
          schema_version: @workflow_ledger.workflow_ledger_repair_record_schema_version,
          repair_id,
          producer,
          undone_at,
        }
        let undo_bytes = @utf8.encode(
          "\{@workflow_ledger.encode_repair_undo_json(undo_record).stringify()}\n",
        )
        write_repair_file_atomic(fs, undo_path, undo_bytes, "save_undo_record")
        Undone(record=undo_record)
      },
    )
    self.close_project_store(project_id)
    outcome = Some(res)
  })
  match outcome {
    Some(o) => o
    None =>
      raise LedgerIoError(
        operation="undo_repair",
        reason="undo did not return an outcome",
      )
  }
}

///|
pub impl WorkflowLedgerStore for JsonlWorkflowLedgerStore with fn read_repair_history(
  self,
  project_id,
) {
  let (_, resolved_proj) = self.verify_project_subtree(project_id)
  self.read_repair_history_dir(project_id, resolved_proj)
}

///|
pub impl WorkflowLedgerStore for JsonlWorkflowLedgerStore with fn read_repair_before_copy(
  self,
  project_id,
  repair_id,
  copy_name,
) {
  if self.closed {
    return None
  }
  if copy_name.is_empty() ||
    copy_name.contains("/") ||
    copy_name.contains("\\") ||
    copy_name.contains("..") {
    return None
  }
  let (_, resolved_proj) = self.verify_project_subtree(project_id)
  let repairs_dir = self.verify_contained_path(
    resolved_proj,
    resolved_proj.child("repairs"),
  )
  let repair_dir = self.verify_contained_path(
    repairs_dir,
    repairs_dir.child(repair_id.as_str()),
  )
  let plan_path = self.verify_contained_path(
    repair_dir,
    repair_dir.child("plan.json"),
  )
  let expected_digest : String? = match read_ledger_file(plan_path) {
    Some(plan_bytes) => {
      let plan_text = @utf8.decode(plan_bytes) catch { _ => return None }
      let plan_json = @json.parse(plan_text) catch { _ => return None }
      let parsed = @workflow_ledger.decode_repair_archive_json(plan_json) catch {
        _ => return None
      }
      if parsed.project != project_id || parsed.repair_id != repair_id {
        return None
      }
      let mut found : String? = None
      for f in parsed.files {
        if f.before_copy == Some(copy_name) {
          found = f.before_digest
          break
        }
      }
      found
    }
    None => return None
  }
  guard expected_digest is Some(digest) else { return None }
  let before_dir = self.verify_contained_path(
    repair_dir,
    repair_dir.child("before"),
  )
  let resolved_copy = self.verify_contained_path(
    before_dir,
    before_dir.child(copy_name),
  )
  match read_ledger_file(resolved_copy) {
    Some(bytes) =>
      if @workflow_ledger.bytes_sha256_digest(bytes) == digest {
        Some(bytes)
      } else {
        None
      }
    None => None
  }
}

///|
let default_repair_rationale_text : String = "Damaged private ledger record"

///|
fn default_repair_rationale() -> @workflow_ledger.Rationale {
  @workflow_ledger.Rationale(default_repair_rationale_text) catch {
    _ => abort("default repair rationale is valid")
  }
}

///|
/// Reads the local shared Git journal snapshot for `project` without starting
/// any network request (`RPR-2`, `AUTO-1`).
async fn App::load_shared_records_status(
  self : App,
  project : @app.ProjectId,
  workspace : @app.WorkspaceRef?,
) -> @workflow_ledger.SharedRecordsStatus noraise {
  let pub_in = self.read_report_published_journal(project, workspace)
  if !pub_in.journal_configured {
    return match pub_in.missing_reason {
      Some(reason) => Unavailable(reason~)
      None => NotConfigured
    }
  }
  match (pub_in.branch, pub_in.published_history) {
    (Some(branch), Some(published_history)) =>
      Available({
        branch,
        published_commit_id: pub_in.published_commit_id,
        published_history,
        pending_batches: pub_in.pending_batches,
        conflicts: pub_in.pending_conflicts,
      })
    _ =>
      Unavailable(
        reason=pub_in.missing_reason.unwrap_or(
          "the local shared ledger branch could not be read",
        ),
      )
  }
}

///|
fn parse_wire_repair_choices(
  wire_choices : ReadOnlyArray[@app.WireRepairSelection],
) -> Result[ReadOnlyArray[@workflow_ledger.RepairSelection], String] {
  let out : Array[@workflow_ledger.RepairSelection] = []
  for sel in wire_choices {
    let parsed = @workflow_ledger.repair_selection_from_wire(sel) catch {
      err => return Err(err.message())
    }
    out.push(parsed)
  }
  Ok(ReadOnlyArray::from_array(out))
}

///|
/// Resolves the producer for an interactive repair or undo: uses the caller's
/// explicit `producer` when supplied, otherwise resolves the local person of
/// the project/workspace via `ledger_person`.
async fn App::resolve_repair_producer(
  self : App,
  project : @app.ProjectId,
  workspace : @app.WorkspaceRef?,
  requested : @app.WireProducerRef?,
) -> Result[(@app.WireProducerRef, @workflow_ledger.ProducerRef), String] noraise {
  let wire = match requested {
    Some(p) => p
    None => {
      let root_opt : @core.FolderPath? = match workspace {
        Some(ws) =>
          match self.resolve_sync_workspace(ws) {
            Ok(resolved) => Some(resolved.root)
            Err(_) => None
          }
        None => None
      }
      let root = match root_opt {
        Some(r) => Some(r)
        None => Some(self.entry_of(project).folder()) catch { _ => None }
      }
      match root {
        Some(r) => self.ledger_person(r)
        None =>
          @app.WireProducerRef("human:local") catch {
            _ => abort("human:local is a valid producer")
          }
      }
    }
  }
  let domain = @workflow_ledger.ProducerRef(wire.to_string()) catch {
    err => return Err(err.message())
  }
  Ok((wire, domain))
}

///|
/// Previews a private workflow ledger repair and returns its confirmation
/// digest without modifying any file (`CLI-1`, `SAFE-1`).
async fn App::preview_ledger_repair(
  self : App,
  request : @app.PreviewLedgerRepairRequest,
) -> @app.LedgerRepairPreviewReply noraise {
  match self.ensure_project_registered(request.project) {
    Err(reason) => return Refused(code=InvalidInput, reason~)
    Ok(_) => ()
  }
  let choices = match parse_wire_repair_choices(request.choices) {
    Ok(c) => c
    Err(reason) => return Refused(code=InvalidInput, reason~)
  }
  let (recorded_as, producer) = match
    self.resolve_repair_producer(
      request.project,
      request.workspace,
      request.producer,
    ) {
    Ok(pair) => pair
    Err(reason) => return Refused(code=InvalidInput, reason~)
  }
  let default_reason = match request.default_reason {
    None => default_repair_rationale()
    Some(r) =>
      @workflow_ledger.Rationale(r.to_string()) catch {
        err => return Refused(code=InvalidInput, reason=err.message())
      }
  }
  let files = self.workflow_ledger.store.val.read_files(request.project) catch {
    err => return Refused(code=StorageFailure, reason=err.message())
  }
  let repairs = self.workflow_ledger.store.val.read_repair_history(
    request.project,
  ) catch {
    _ => []
  }
  let shared = self.load_shared_records_status(
    request.project,
    request.workspace,
  )
  let preview_id = @workflow_ledger.RepairId("preview") catch {
    _ => abort("preview is a valid RepairId")
  }
  let plan = @workflow_ledger.plan_ledger_repair({
    folder: files.folder,
    shared,
    choices,
    repair_id: preview_id,
    producer,
    recorded_at: (self.now)(),
    default_reason,
    mode: Interactive,
  })
  let last_auto_repair = self.workflow_ledger.auto_check_states
    .get(request.project)
    .bind(st => st.last_auto_repair)
  let wire_preview = plan.to_wire(
    recorded_as~,
    copies=files.copies[:],
    repairs=repairs[:],
    last_auto_repair~,
  ) catch {
    err => return Refused(code=StorageFailure, reason=err.message())
  }
  Ready(preview=wire_preview)
}

///|
/// Executes a digest-bound private workflow ledger repair (`CLI-1`, `SAFE-1`).
async fn App::confirm_ledger_repair(
  self : App,
  request : @app.ConfirmLedgerRepairRequest,
) -> @app.LedgerRepairConfirmReply noraise {
  match self.ensure_project_registered(request.project) {
    Err(reason) => return Refused(code=InvalidInput, reason~)
    Ok(_) => ()
  }
  let choices = match parse_wire_repair_choices(request.choices) {
    Ok(c) => c
    Err(reason) => return Refused(code=InvalidInput, reason~)
  }
  let expected_digest = @workflow_ledger.PreviewDigest(
    request.expected_digest.to_string(),
  ) catch {
    err => return Refused(code=InvalidInput, reason=err.message())
  }
  let (recorded_as, producer) = match
    self.resolve_repair_producer(
      request.project,
      request.workspace,
      request.producer,
    ) {
    Ok(pair) => pair
    Err(reason) => return Refused(code=InvalidInput, reason~)
  }
  let default_reason = match request.default_reason {
    None => default_repair_rationale()
    Some(r) =>
      @workflow_ledger.Rationale(r.to_string()) catch {
        err => return Refused(code=InvalidInput, reason=err.message())
      }
  }
  let shared = self.load_shared_records_status(
    request.project,
    request.workspace,
  )
  let recorded_at = (self.now)()
  let repair_id = self.workflow_ledger.next_repair_id(
    recorded_at,
    entropy=(self.random)(4),
  )
  let outcome = self.workflow_ledger.store.val.confirm_repair(request.project, {
    shared,
    choices,
    expected_digest,
    repair_id,
    producer,
    recorded_at,
    default_reason,
    mode: Interactive,
  }) catch {
    err => return Refused(code=StorageFailure, reason=err.message())
  }
  let files_after = self.workflow_ledger.store.val.read_files(request.project) catch {
    err => return Refused(code=StorageFailure, reason=err.message())
  }
  let repairs_after = self.workflow_ledger.store.val.read_repair_history(
    request.project,
  ) catch {
    _ => []
  }
  let last_auto_repair = self.workflow_ledger.auto_check_states
    .get(request.project)
    .bind(st => st.last_auto_repair)
  match outcome {
    Repaired(record~, plan~) => {
      let check_after = @workflow_ledger.check_ledger(files_after.folder).to_wire(
        request.project,
        files_after.copies[:],
        repairs=repairs_after[:],
      )
      let preview_digest = @app.WirePreviewDigest(plan.preview_digest.as_str()) catch {
        _ => abort("PreviewDigest invariant matches WirePreviewDigest")
      }
      self.sync_auto_state_after_manual_repair(request.project, check_after)
      (self.publish)(@app.ledger_check_changed.name(), check_after.to_json())
      Repaired(confirmed={
        project: request.project,
        repair: @workflow_ledger.repair_archive_to_wire_summary(
          record,
          NotUndone,
        ),
        preview_digest,
        check_after,
      })
    }
    DigestMismatch(fresh_plan~) => {
      let fresh_preview = fresh_plan.to_wire(
        recorded_as~,
        copies=files_after.copies[:],
        repairs=repairs_after[:],
        last_auto_repair~,
      ) catch {
        err => return Refused(code=StorageFailure, reason=err.message())
      }
      DigestMismatch(fresh_preview~)
    }
    Blocked(reasons~, fresh_plan~) => {
      let fresh_preview = fresh_plan.to_wire(
        recorded_as~,
        copies=files_after.copies[:],
        repairs=repairs_after[:],
        last_auto_repair~,
      ) catch {
        err => return Refused(code=StorageFailure, reason=err.message())
      }
      Blocked(reasons~, fresh_preview~)
    }
    NothingToRepair(fresh_plan~) => {
      let fresh_preview = fresh_plan.to_wire(
        recorded_as~,
        copies=files_after.copies[:],
        repairs=repairs_after[:],
        last_auto_repair~,
      ) catch {
        err => return Refused(code=StorageFailure, reason=err.message())
      }
      NothingToRepair(fresh_preview~)
    }
    RolledBack(reason~) => Refused(code=StorageFailure, reason~)
  }
}

///|
/// Undoes a previously confirmed private workflow ledger repair (`CLI-1`,
/// `SAFE-1`).
async fn App::undo_ledger_repair(
  self : App,
  request : @app.UndoLedgerRepairRequest,
) -> @app.LedgerRepairUndoReply noraise {
  match self.ensure_project_registered(request.project) {
    Err(reason) => return Refused(code=InvalidInput, reason~)
    Ok(_) => ()
  }
  let repair_id = @workflow_ledger.RepairId(request.repair_id.to_string()) catch {
    err => return Refused(code=InvalidInput, reason=err.message())
  }
  let (wire_producer, producer) = match
    self.resolve_repair_producer(request.project, None, request.producer) {
    Ok(pair) => pair
    Err(reason) => return Refused(code=InvalidInput, reason~)
  }
  let undone_at = (self.now)()
  let outcome = self.workflow_ledger.store.val.undo_repair(
    request.project,
    repair_id,
    producer,
    undone_at,
  ) catch {
    err => return Refused(code=StorageFailure, reason=err.message())
  }
  match outcome {
    Undone(record~) => {
      let files_after = self.workflow_ledger.store.val.read_files(
        request.project,
      ) catch {
        err => return Refused(code=StorageFailure, reason=err.message())
      }
      let repairs_after = self.workflow_ledger.store.val.read_repair_history(
        request.project,
      ) catch {
        _ => []
      }
      let check_after = @workflow_ledger.check_ledger(files_after.folder).to_wire(
        request.project,
        files_after.copies[:],
        repairs=repairs_after[:],
      )
      self.sync_auto_state_after_undo(
        request.project,
        request.repair_id,
        check_after,
      )
      (self.publish)(@app.ledger_check_changed.name(), check_after.to_json())
      Undone(undone={
        project: request.project,
        repair_id: request.repair_id,
        producer: wire_producer,
        undone_at: record.undone_at,
        check_after,
      })
    }
    Refused(reason~) => Refused(code=InvalidInput, reason~)
  }
}
