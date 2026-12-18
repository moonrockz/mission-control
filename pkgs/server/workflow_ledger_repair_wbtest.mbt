// Native integration tests for confirmed repair execution and undo
// (`repair-ledger-records` Tasks 3.3 & 3.4, SAFE-1, findings 2, 3, 10).

///|
fn repair_ts(offset_ms : Int64) -> @app.UnixMillis {
  try! @app.UnixMillis(1_765_950_000_000L + offset_ms)
}

///|
fn repair_spec_from_plan(
  plan : @workflow_ledger.LedgerRepairPlan,
  shared~ : @workflow_ledger.SharedRecordsStatus = NotConfigured,
  choices~ : ReadOnlyArray[@workflow_ledger.RepairSelection] = [],
  default_reason~ : String = "Damaged record",
) -> LedgerRepairConfirmSpec {
  {
    shared,
    choices,
    expected_digest: plan.preview_digest,
    repair_id: plan.repair_id,
    producer: plan.producer,
    recorded_at: plan.recorded_at,
    default_reason: try! @workflow_ledger.Rationale(default_reason),
    mode: plan.mode,
  }
}

///|
async test "confirmed repair verifies digest against changed file and changed shared records, and open store reads repaired records" {
  with_kept_ledger([["E1"], ["E2"], ["E3"]], (ledger, store, good) => {
    let lines = good
      .split("\n")
      .map(s => s.to_owned())
      .filter(s => !s.is_empty())
      .collect()
    let damaged_text = "\{lines[0]}\n{\"v\":1,\"cut\n\{lines[2]}\n"
    @fs.write_file(ledger.file(), damaged_text, create_mode=CreateOrTruncate)

    let files1 = store.read_files(ledger.project)
    let plan1 = @workflow_ledger.plan_ledger_repair({
      folder: files1.folder,
      shared: NotConfigured,
      choices: [],
      repair_id: @workflow_ledger.RepairId("rep-confirm-1"),
      producer: @workflow_ledger.ProducerRef("user:alex"),
      recorded_at: repair_ts(1000L),
      default_reason: @workflow_ledger.Rationale("Damaged line 2"),
      mode: Interactive,
    })
    assert_true(plan1.can_confirm())

    // 1. Changed file between preview and confirm -> DigestMismatch, zero changes.
    let changed_text = "\{lines[0]}\n{\"v\":1,\"cut-more\n\{lines[2]}\n"
    @fs.write_file(ledger.file(), changed_text, create_mode=CreateOrTruncate)
    let mismatch = store.confirm_repair(
      ledger.project,
      repair_spec_from_plan(plan1),
    )
    assert_true(mismatch is DigestMismatch(..))
    assert_eq(@fs.read_file(ledger.file()).text(), changed_text)
    assert_eq(store.read_repair_history(ledger.project).length(), 0)

    // 2. Changed shared records between preview and confirm -> DigestMismatch!
    let evs_for_pub = [
      @workflow_ledger.StoredLinkEvent(
        sequence=2L,
        recorded_at=repair_ts(2000L),
        event=kept_event("E2"),
      ),
    ]
    let branch = @workflow_ledger.JournalBranchName::default_branch()
    let pub_plan = @workflow_ledger.plan_publication(
      project=ledger.project,
      workspace=@app.WorkspaceId("urn:mc:ws:kept-11223344"),
      branch~,
      selection=AllEligible,
      discoveries=[],
      links=evs_for_pub[:],
      published_history=@journal.History::from_committed([]),
      pending_batches=[],
    )
    let committed = pub_plan.batches().iter().map(b => b.batch()).collect()
    let snap_with_e2 : @workflow_ledger.SharedRecordsSnapshot = {
      branch,
      published_commit_id: None,
      published_history: @journal.History::from_committed(committed[:]),
      pending_batches: [],
      conflicts: [],
    }
    // Restore original damaged_text with readable fact_id `f-E2` so shared snapshot enables Restore.
    let damaged_with_fid = "\{lines[0]}\n{\"v\":1,\"payload\":{\"json\":{\"event\":{\"EffortRegistered\":{\"fact_id\":\"f-E2\",\"cut\n\{lines[2]}\n"
    @fs.write_file(
      ledger.file(),
      damaged_with_fid,
      create_mode=CreateOrTruncate,
    )
    let files2 = store.read_files(ledger.project)
    let plan_no_shared = @workflow_ledger.plan_ledger_repair({
      folder: files2.folder,
      shared: NotConfigured,
      choices: [],
      repair_id: @workflow_ledger.RepairId("rep-confirm-2"),
      producer: @workflow_ledger.ProducerRef("user:alex"),
      recorded_at: repair_ts(2000L),
      default_reason: @workflow_ledger.Rationale("Damaged line 2"),
      mode: Interactive,
    })
    // Confirming with newly arrived shared records gives a different repair -> DigestMismatch!
    let shared_mismatch = store.confirm_repair(
      ledger.project,
      repair_spec_from_plan(plan_no_shared, shared=Available(snap_with_e2)),
    )
    assert_true(shared_mismatch is DigestMismatch(..))

    // 3. Confirming with the fresh plan succeeds, saves copies, and the SAME open
    //    store instance reads the repaired records cleanly with no restart!
    guard shared_mismatch is DigestMismatch(fresh_plan~) else {
      fail("expected DigestMismatch")
    }
    assert_eq(fresh_plan.result.records_restored, 1)
    let ok_res = store.confirm_repair(
      ledger.project,
      repair_spec_from_plan(fresh_plan, shared=Available(snap_with_e2)),
    )
    assert_true(ok_res is Repaired(..))
    let read_after = store.read_links_stream(ledger.project)
    assert_eq(read_after.length(), 3)
    assert_eq(finding_texts(ledger.check(store)), [])
    assert_eq(store.read_repair_history(ledger.project).length(), 1)
  })
}

///|
async test "full disk during copy touches nothing, post-check failure rolls back, and PossiblyNewer stays unreadable (finding 3)" {
  let platform = machine_platform()
  let root = @core.FolderPath(
    @fs.realpath(@fs.tmpdir(prefix="mc-wl-repair-safe-")),
    platform,
  )
  defer @async.protect_from_cancel(() => remove_tree(root))
  let ledger_dir = root.child("ledger")
  let proj = @app.ProjectId(kept_project)
  let store_impl = JsonlWorkflowLedgerStore(
    ledger_dir~,
    workspace_roots=() => [],
    now=() => repair_ts(1000L),
  )
  let store : &WorkflowLedgerStore = store_impl as &WorkflowLedgerStore
  defer @async.protect_from_cancel(() => store.close())

  // Seed 3 records.
  ignore(store.append_links(proj, NoStream, [kept_event("E1")]))
  ignore(
    store.append_links(proj, Exact(@eventing.StreamVersion(1L)), [
      kept_event("E2"),
    ]),
  )
  ignore(
    store.append_links(proj, Exact(@eventing.StreamVersion(2L)), [
      kept_event("E3"),
    ]),
  )
  let proj_dir = ledger_dir
    .child("projects")
    .child(@workflow_ledger.project_store_dir_name(proj))
  let streams_dir = proj_dir.child("streams")
  guard @fs.readdir(streams_dir.to_string()) is [stream_name] else {
    fail("expected one stream file")
  }
  let stream_path = streams_dir.child(stream_name).to_string()
  let good = @fs.read_file(stream_path).text()
  let lines = good
    .split("\n")
    .map(s => s.to_owned())
    .filter(s => !s.is_empty())
    .collect()

  // Make line 2 PossiblyNewer (v=2) and line 3 damaged (`finding 3`).
  let line2_newer = lines[1].replace(old="\"v\":1", new="\"v\":2")
  let mixed = "\{lines[0]}\n\{line2_newer}\n{\"v\":1,\"broken\n"
  @fs.write_file(stream_path, mixed, create_mode=CreateOrTruncate)

  let files = store.read_files(proj)
  let plan = @workflow_ledger.plan_ledger_repair({
    folder: files.folder,
    shared: NotConfigured,
    choices: [],
    repair_id: @workflow_ledger.RepairId("rep-safe-1"),
    producer: @workflow_ledger.ProducerRef("user:alex"),
    recorded_at: repair_ts(5000L),
    default_reason: @workflow_ledger.Rationale("Damaged record"),
    mode: Interactive,
  })
  assert_true(plan.can_confirm())

  // 1. Full disk while saving copy -> error raised, original file byte-identical!
  let full_disk_hook : RepairFaultHook = {
    ..RepairFaultHook::none(),
    before_copy: Some(_ => {
      raise LedgerIoError(
        operation="write_copy",
        reason="No space left on device",
      )
    }),
  }
  let mut got_disk_err = false
  try
    ignore(
      store_impl.confirm_repair_with_hook(
        proj,
        repair_spec_from_plan(plan),
        full_disk_hook,
      ),
    )
  catch {
    LedgerIoError(reason~, ..) if reason.contains("No space left") =>
      got_disk_err = true
    err => fail("unexpected error: \{err.message()}")
  } noraise {
    _ => fail("expected full disk error")
  }
  assert_true(got_disk_err)
  assert_eq(@fs.read_file(stream_path).text(), mixed)

  // 2. Post-change verification mismatch -> automatic rollback restores exact bytes!
  let corrupt_after_hook : RepairFaultHook = {
    ..RepairFaultHook::none(),
    after_all_files: Some(() => {
      // Simulate unexpected corruption appearing before verification check.
      @fs.write_file(
        proj_dir.child("manifest.json").to_string(),
        "{corrupt-manifest",
        create_mode=CreateOrTruncate,
      ) catch {
        _ => ()
      }
    }),
  }
  let manifest_before = @fs.read_file(
    proj_dir.child("manifest.json").to_string(),
  ).text()
  let rollback_res = store_impl.confirm_repair_with_hook(
    proj,
    repair_spec_from_plan(plan),
    corrupt_after_hook,
  )
  assert_true(rollback_res is RolledBack(..))
  assert_eq(@fs.read_file(stream_path).text(), mixed)
  // Restore manifest for next step (manifest wasn't part of plan changes).
  @fs.write_file(
    proj_dir.child("manifest.json").to_string(),
    manifest_before,
    create_mode=CreateOrTruncate,
  )

  // 3. Normal confirm with unrelated PossiblyNewer line 2 (finding 3):
  //    line 3 is repaired while line 2 stays PossiblyNewer!
  let plan2 = @workflow_ledger.plan_ledger_repair({
    folder: store.read_files(proj).folder,
    shared: NotConfigured,
    choices: [],
    repair_id: @workflow_ledger.RepairId("rep-safe-2"),
    producer: @workflow_ledger.ProducerRef("user:alex"),
    recorded_at: repair_ts(6000L),
    default_reason: @workflow_ledger.Rationale("Damaged record"),
    mode: Interactive,
  })
  let ok_res = store.confirm_repair(proj, repair_spec_from_plan(plan2))
  assert_true(ok_res is Repaired(..))
  let post_check = @workflow_ledger.check_ledger(store.read_files(proj).folder)
  assert_eq(post_check.findings().length(), 1)
  assert_true(post_check.findings()[0] is PossiblyNewer(..))
}

///|
async test "undo restores exact bytes, refuses after new record, and recovers repair stopped after each file (finding 10)" {
  let platform = machine_platform()
  let root = @core.FolderPath(
    @fs.realpath(@fs.tmpdir(prefix="mc-wl-repair-undo-")),
    platform,
  )
  defer @async.protect_from_cancel(() => remove_tree(root))
  let ledger_dir = root.child("ledger")
  let proj = @app.ProjectId(kept_project)
  let store_impl = JsonlWorkflowLedgerStore(
    ledger_dir~,
    workspace_roots=() => [],
    now=() => repair_ts(1000L),
  )
  let store : &WorkflowLedgerStore = store_impl as &WorkflowLedgerStore
  defer @async.protect_from_cancel(() => store.close())

  ignore(store.append_links(proj, NoStream, [kept_event("E1")]))
  ignore(
    store.append_links(proj, Exact(@eventing.StreamVersion(1L)), [
      kept_event("E2"),
    ]),
  )
  let proj_dir = ledger_dir
    .child("projects")
    .child(@workflow_ledger.project_store_dir_name(proj))
  let streams_dir = proj_dir.child("streams")
  guard @fs.readdir(streams_dir.to_string()) is [stream_name] else {
    fail("expected one stream file")
  }
  let stream_path = streams_dir.child(stream_name).to_string()
  let manifest_path = proj_dir.child("manifest.json").to_string()
  let good = @fs.read_file(stream_path).text()
  let lines = good
    .split("\n")
    .map(s => s.to_owned())
    .filter(s => !s.is_empty())
    .collect()

  // Damage BOTH manifest.json AND line 2 of g_links.jsonl -> 2-file repair!
  let damaged_stream = "\{lines[0]}\n{\"v\":1,\"broken\n"
  let damaged_manifest = "{broken-manifest"
  @fs.write_file(stream_path, damaged_stream, create_mode=CreateOrTruncate)
  @fs.write_file(manifest_path, damaged_manifest, create_mode=CreateOrTruncate)

  // 1. Simulate crash right after file 0 (manifest.json written, stream NOT yet written) — Finding 10!
  let plan_stop = @workflow_ledger.plan_ledger_repair({
    folder: store.read_files(proj).folder,
    shared: NotConfigured,
    choices: [],
    repair_id: @workflow_ledger.RepairId("rep-stop-1"),
    producer: @workflow_ledger.ProducerRef("user:alex"),
    recorded_at: repair_ts(2000L),
    default_reason: @workflow_ledger.Rationale("Damaged record"),
    mode: Interactive,
  })
  assert_eq(plan_stop.file_changes.length(), 2)
  let crash_after_0 : RepairFaultHook = {
    ..RepairFaultHook::none(),
    after_apply_file: Some((idx, _) => {
      if idx == 0 {
        raise LedgerIoError(
          operation="crash",
          reason="simulated stop after file 0",
        )
      }
    }),
  }
  let mut crashed = false
  try
    ignore(
      store_impl.confirm_repair_with_hook(
        proj,
        repair_spec_from_plan(plan_stop),
        crash_after_0,
      ),
    )
  catch {
    LedgerIoError(operation="crash", ..) => crashed = true
    err => fail("unexpected error: \{err.message()}")
  } noraise {
    _ => fail("expected simulated crash")
  }
  assert_true(crashed)
  // File 0 (manifest) was updated, file 1 (stream) still has damaged_stream.
  assert_not_eq(@fs.read_file(manifest_path).text(), damaged_manifest)
  assert_eq(@fs.read_file(stream_path).text(), damaged_stream)
  // Undo recovers cleanly even after mid-repair stop!
  let undo_partial = store.undo_repair(
    proj,
    @workflow_ledger.RepairId("rep-stop-1"),
    @workflow_ledger.ProducerRef("user:alex"),
    repair_ts(3000L),
  )
  assert_true(undo_partial is Undone(..))
  assert_eq(@fs.read_file(manifest_path).text(), damaged_manifest)
  assert_eq(@fs.read_file(stream_path).text(), damaged_stream)

  // 2. Complete 2-file repair, then undo at once -> exact original bytes restored, copies preserved!
  let plan_full = @workflow_ledger.plan_ledger_repair({
    folder: store.read_files(proj).folder,
    shared: NotConfigured,
    choices: [],
    repair_id: @workflow_ledger.RepairId("rep-full-2"),
    producer: @workflow_ledger.ProducerRef("user:alex"),
    recorded_at: repair_ts(4000L),
    default_reason: @workflow_ledger.Rationale("Damaged record"),
    mode: Interactive,
  })
  assert_true(
    store.confirm_repair(proj, repair_spec_from_plan(plan_full)) is Repaired(..),
  )
  let undo_full = store.undo_repair(
    proj,
    @workflow_ledger.RepairId("rep-full-2"),
    @workflow_ledger.ProducerRef("user:alex"),
    repair_ts(5000L),
  )
  assert_true(undo_full is Undone(..))
  assert_eq(@fs.read_file(manifest_path).text(), damaged_manifest)
  assert_eq(@fs.read_file(stream_path).text(), damaged_stream)
  // Copies are never deleted!
  assert_true(
    @fs.exists(
      proj_dir.child("repairs").child("rep-full-2").child("before").to_string(),
    ),
  )
  // Second undo of same repair is refused.
  assert_true(
    store.undo_repair(
      proj,
      @workflow_ledger.RepairId("rep-full-2"),
      @workflow_ledger.ProducerRef("user:alex"),
      repair_ts(5500L),
    )
    is Refused(..),
  )

  // 3. Repair, append a new record, then try to undo -> Refused and new record stays!
  let plan_keep = @workflow_ledger.plan_ledger_repair({
    folder: store.read_files(proj).folder,
    shared: NotConfigured,
    choices: [],
    repair_id: @workflow_ledger.RepairId("rep-keep-3"),
    producer: @workflow_ledger.ProducerRef("user:alex"),
    recorded_at: repair_ts(6000L),
    default_reason: @workflow_ledger.Rationale("Damaged record"),
    mode: Interactive,
  })
  assert_true(
    store.confirm_repair(proj, repair_spec_from_plan(plan_keep)) is Repaired(..),
  )
  ignore(
    store.append_links(proj, Exact(@eventing.StreamVersion(2L)), [
      kept_event("E3"),
    ]),
  )
  let undo_refused = store.undo_repair(
    proj,
    @workflow_ledger.RepairId("rep-keep-3"),
    @workflow_ledger.ProducerRef("user:alex"),
    repair_ts(7000L),
  )
  assert_true(undo_refused is Refused(..))
  assert_eq(store.read_links_stream(proj).length(), 3)
}

///|
async test "earlier running server version refuses repair (finding 2) and concurrent processes serialize cleanly" {
  let platform = machine_platform()
  let root = @core.FolderPath(
    @fs.realpath(@fs.tmpdir(prefix="mc-wl-repair-ver-")),
    platform,
  )
  defer @async.protect_from_cancel(() => remove_tree(root))

  // Finding 2: server.json with earlier version 0.18.0 refuses; current version allows.
  let inst_dir = root.child("inst")
  @fs.mkdir(
    inst_dir.to_string(),
    permission=0o700,
    recursive=true,
    allow_exist=true,
  )
  let old_rec = @core.ServerRecord::Running(
    port=@core.Port(43210),
    version=@contracts.Version("0.18.0"),
    secret=@core.Secret::of_bytes(Bytes::make(32, b'a')),
  )
  @fs.write_file(
    inst_dir.child("server.json").to_string(),
    old_rec.to_text(),
    create_mode=CreateOrTruncate,
  )
  let old_check = check_instance_server_for_repair(inst_dir)
  guard old_check is Err(msg) else { fail("expected refusal for v0.18.0") }
  assert_true(msg.contains("mission-control stop"), msg~)

  let cur_rec = @core.ServerRecord::Running(
    port=@core.Port(43210),
    version=@contracts.version(),
    secret=@core.Secret::of_bytes(Bytes::make(32, b'a')),
  )
  @fs.write_file(
    inst_dir.child("server.json").to_string(),
    cur_rec.to_text(),
    create_mode=CreateOrTruncate,
  )
  assert_true(check_instance_server_for_repair(inst_dir) is Ok(_))

  // Concurrent store handles against the same project directory serialize cleanly.
  let ledger_dir = root.child("ledger")
  let proj = @app.ProjectId(kept_project)
  let s1 = JsonlWorkflowLedgerStore(ledger_dir~, workspace_roots=() => [], now=() => {
    repair_ts(1000L)
  })
  let s2 = JsonlWorkflowLedgerStore(ledger_dir~, workspace_roots=() => [], now=() => {
    repair_ts(2000L)
  })
  let st1 : &WorkflowLedgerStore = s1 as &WorkflowLedgerStore
  let st2 : &WorkflowLedgerStore = s2 as &WorkflowLedgerStore
  defer @async.protect_from_cancel(() => {
    st1.close()
    st2.close()
  })
  ignore(st1.append_links(proj, NoStream, [kept_event("E1")]))
  ignore(
    st1.append_links(proj, Exact(@eventing.StreamVersion(1L)), [
      kept_event("E2"),
    ]),
  )
  let proj_dir = ledger_dir
    .child("projects")
    .child(@workflow_ledger.project_store_dir_name(proj))
  guard @fs.readdir(proj_dir.child("streams").to_string()) is [sname] else {
    fail("expected one stream")
  }
  let spath = proj_dir.child("streams").child(sname).to_string()
  let ls = @fs.read_file(spath)
    .text()
    .split("\n")
    .map(s => s.to_owned())
    .filter(s => !s.is_empty())
    .collect()
  @fs.write_file(
    spath,
    "\{ls[0]}\n{\"v\":1,\"cut\n",
    create_mode=CreateOrTruncate,
  )
  let plan = @workflow_ledger.plan_ledger_repair({
    folder: st1.read_files(proj).folder,
    shared: NotConfigured,
    choices: [],
    repair_id: @workflow_ledger.RepairId("rep-conc-1"),
    producer: @workflow_ledger.ProducerRef("user:alex"),
    recorded_at: repair_ts(3000L),
    default_reason: @workflow_ledger.Rationale("Damaged record"),
    mode: Interactive,
  })
  // Run two confirm attempts concurrently from two separate store handles:
  // one succeeds (`Repaired`), the other sees `DigestMismatch` (never corrupts!).
  let outcomes : Array[LedgerRepairConfirmOutcome] = []
  @async.with_task_group(group => {
    group.spawn_bg(() => {
      outcomes.push(st1.confirm_repair(proj, repair_spec_from_plan(plan)))
    })
    group.spawn_bg(() => {
      outcomes.push(st2.confirm_repair(proj, repair_spec_from_plan(plan)))
    })
  })
  assert_eq(outcomes.length(), 2)
  let repaired_count = outcomes.iter().filter(o => o is Repaired(..)).count()
  let mismatch_count = outcomes
    .iter()
    .filter(o => o is DigestMismatch(..))
    .count()
  assert_eq(repaired_count, 1)
  assert_eq(mismatch_count, 1)
  assert_eq(st2.read_links_stream(proj).length(), 2)
}

///|
async test "P1-1, P1-4, P0-1 & P2-3: rolled-back repair is hidden from history and undo, duplicate repair_id is refused, mismatched plan.json is rejected, and corrupt undone.json blocks re-auto-repair" {
  let platform = machine_platform()
  let root = @core.FolderPath(
    @fs.realpath(@fs.tmpdir(prefix="mc-wl-repair-sec-")),
    platform,
  )
  defer @async.protect_from_cancel(() => remove_tree(root))
  let ledger_dir = root.child("ledger")
  let proj = @app.ProjectId(kept_project)
  let raw_store = JsonlWorkflowLedgerStore(
    ledger_dir~,
    workspace_roots=() => [],
    now=() => repair_ts(1000L),
  )
  let store : &WorkflowLedgerStore = raw_store as &WorkflowLedgerStore
  defer @async.protect_from_cancel(() => store.close())

  // Seed a 2-event link stream and damage line 2.
  ignore(store.append_links(proj, NoStream, [kept_event("E1")]))
  ignore(
    store.append_links(proj, Exact(@eventing.StreamVersion(1L)), [
      kept_event("E2"),
    ]),
  )
  let proj_dir = ledger_dir
    .child("projects")
    .child(@workflow_ledger.project_store_dir_name(proj))
  guard @fs.readdir(proj_dir.child("streams").to_string()) is [sname] else {
    fail("expected one stream")
  }
  let spath = proj_dir.child("streams").child(sname).to_string()
  let ls = @fs.read_file(spath)
    .text()
    .split("\n")
    .map(s => s.to_owned())
    .filter(s => !s.is_empty())
    .collect()
  let damaged_text = "\{ls[0]}\n{\"v\":1,\"cut\n"
  @fs.write_file(spath, damaged_text, create_mode=CreateOrTruncate)

  // 1. P1-1: Post-check rollback writes `rolled_back.json`, restores files,
  //    leaves `read_repair_history` empty, and refuses `undo_repair`.
  let plan_rb = @workflow_ledger.plan_ledger_repair({
    folder: store.read_files(proj).folder,
    shared: NotConfigured,
    choices: [],
    repair_id: @workflow_ledger.RepairId("rep-rb-1"),
    producer: @workflow_ledger.ProducerRef("user:alex"),
    recorded_at: repair_ts(2000L),
    default_reason: @workflow_ledger.Rationale("Damaged record"),
    mode: Interactive,
  })
  let rb_hook : RepairFaultHook = {
    ..RepairFaultHook::none(),
    after_all_files: Some(() => {
      // Corrupt the rewritten file right before post-check to force rollback!
      @fs.write_file(
        spath,
        "corrupted-after-write\n",
        create_mode=CreateOrTruncate,
      ) catch {
        err => raise LedgerIoError(operation="inject", reason=reason_of(err))
      }
    }),
  }
  let rb_out = raw_store.confirm_repair_with_hook(
    proj,
    repair_spec_from_plan(plan_rb),
    rb_hook,
  )
  assert_true(rb_out is RolledBack(..))
  assert_eq(@fs.read_file(spath).text(), damaged_text)
  assert_true(
    @fs.exists(
      proj_dir
      .child("repairs")
      .child("rep-rb-1")
      .child("rolled_back.json")
      .to_string(),
    ),
  )
  assert_eq(store.read_repair_history(proj).length(), 0)
  let undo_rb = store.undo_repair(
    proj,
    @workflow_ledger.RepairId("rep-rb-1"),
    @workflow_ledger.ProducerRef("user:alex"),
    repair_ts(2500L),
  )
  assert_true(undo_rb is Refused(..))

  // 2. P1-4: Reusing an existing `repair_id` (even one that rolled back and has
  //    `plan.json` on disk) MUST raise an error and NEVER overwrite `before/`.
  let dup_id_res : Result[LedgerRepairConfirmOutcome, WorkflowLedgerStoreError] = Ok(
    store.confirm_repair(proj, repair_spec_from_plan(plan_rb)),
  ) catch {
    err => Err(err)
  }
  assert_true(dup_id_res is Err(_))

  // 3. Real repair succeeds with a fresh repair_id.
  let plan_ok = @workflow_ledger.plan_ledger_repair({
    folder: store.read_files(proj).folder,
    shared: NotConfigured,
    choices: [],
    repair_id: @workflow_ledger.RepairId("rep-ok-2"),
    producer: @workflow_ledger.ProducerRef("user:alex"),
    recorded_at: repair_ts(3000L),
    default_reason: @workflow_ledger.Rationale("Damaged record"),
    mode: Interactive,
  })
  assert_true(
    store.confirm_repair(proj, repair_spec_from_plan(plan_ok)) is Repaired(..),
  )
  assert_eq(store.read_repair_history(proj).length(), 1)

  // 4. P0-1: A tampered `plan.json` with a mismatched `repair_id` in another
  //    folder is skipped by `read_repair_history` and refused by `undo_repair`.
  let bogus_dir = proj_dir.child("repairs").child("rep-spoofed")
  @fs.mkdir(
    bogus_dir.to_string(),
    permission=0o700,
    recursive=true,
    allow_exist=true,
  )
  let orig_plan_text = @fs.read_file(
    proj_dir.child("repairs").child("rep-ok-2").child("plan.json").to_string(),
  ).text()
  @fs.write_file(
    bogus_dir.child("plan.json").to_string(),
    orig_plan_text,
    create_mode=CreateOrTruncate,
  )
  // Still only 1 valid entry in history (`rep-spoofed` has repair_id `rep-ok-2` != `rep-spoofed`).
  assert_eq(store.read_repair_history(proj).length(), 1)
  let undo_spoof = store.undo_repair(
    proj,
    @workflow_ledger.RepairId("rep-spoofed"),
    @workflow_ledger.ProducerRef("user:alex"),
    repair_ts(3500L),
  )
  assert_true(undo_spoof is Refused(..))

  // 5. P1-1: Regular `unfinished-*` copy file inside `repairs/` alongside a
  //    recorded repair MUST NOT cause `ENOTDIR` or hide repair history on POSIX!
  @fs.write_file(
    proj_dir
    .child("repairs")
    .child("unfinished-1765800001000-1-g_links.jsonl")
    .to_string(),
    "{\"v\":1,\"cut",
    create_mode=CreateOrTruncate,
  )
  assert_eq(store.read_repair_history(proj).length(), 1)

  // 6. P2-3: Corrupt `undone.json` alongside a valid `plan.json` returns
  //    `UndoneUnreadable` so `was_automatic_repair_undone` stays conservative.
  @fs.write_file(
    proj_dir.child("repairs").child("rep-ok-2").child("undone.json").to_string(),
    "{not valid json",
    create_mode=CreateOrTruncate,
  )
  let hist = store.read_repair_history(proj)
  assert_eq(hist.length(), 1)
  assert_true(hist[0].1 is UndoneUnreadable)
}
