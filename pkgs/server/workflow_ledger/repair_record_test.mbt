// Pure four-target tests for `RepairArchiveRecord`, `RepairUndoRecord`,
// `summarize_repair_history`, `was_automatic_repair_undone`, and
// `check_undo_eligibility` (`repair-ledger-records` Tasks 3.3 & 3.4, finding 10).

///|
test "repair archive and undo records round-trip cleanly and summarize repair history" {
  let proj = @app.ProjectId("urn:mc:proj:repair-11223344")
  let did = @workflow_ledger.DiscoveryId("lost-idea")
  let t1 = @app.UnixMillis(1_765_900_001_000L)
  let t2 = @app.UnixMillis(1_765_900_002_000L)
  let t3 = @app.UnixMillis(1_765_900_003_000L)
  let dig1 = @workflow_ledger.PreviewDigest("sha256:" + "1".repeat(64))
  let dig2 = @workflow_ledger.PreviewDigest("sha256:" + "2".repeat(64))
  let rec1 : @workflow_ledger.RepairArchiveRecord = {
    schema_version: @workflow_ledger.workflow_ledger_repair_record_schema_version,
    repair_id: @workflow_ledger.RepairId("rep-1"),
    project: proj,
    producer: @workflow_ledger.ProducerRef("user:alex"),
    recorded_at: t1,
    automatic: false,
    preview_digest: dig1,
    records_restored: 0,
    records_set_aside: 0,
    files: [
      {
        slot: StreamFileSlot(name="d_lost-idea.jsonl"),
        before_copy: Some("stream__d_lost-idea.jsonl"),
        before_digest: Some("sha256:" + "a".repeat(64)),
        after_digest: None,
        set_aside_discovery: Some(did),
      },
    ],
  }
  let rec2 : @workflow_ledger.RepairArchiveRecord = {
    schema_version: @workflow_ledger.workflow_ledger_repair_record_schema_version,
    repair_id: @workflow_ledger.RepairId("rep-auto-2"),
    project: proj,
    producer: @workflow_ledger.ProducerRef("mission-control"),
    recorded_at: t2,
    automatic: true,
    preview_digest: dig2,
    records_restored: 1,
    records_set_aside: 0,
    files: [
      {
        slot: StreamFileSlot(name="g_links.jsonl"),
        before_copy: Some("stream__g_links.jsonl"),
        before_digest: Some("sha256:" + "b".repeat(64)),
        after_digest: Some("sha256:" + "c".repeat(64)),
        set_aside_discovery: None,
      },
    ],
  }
  let undo2 : @workflow_ledger.RepairUndoRecord = {
    schema_version: @workflow_ledger.workflow_ledger_repair_record_schema_version,
    repair_id: @workflow_ledger.RepairId("rep-auto-2"),
    producer: @workflow_ledger.ProducerRef("user:alex"),
    undone_at: t3,
  }

  assert_eq(
    @workflow_ledger.decode_repair_archive_json(
      @workflow_ledger.encode_repair_archive_json(rec1),
    ),
    rec1,
  )
  assert_eq(
    @workflow_ledger.decode_repair_undo_json(
      @workflow_ledger.encode_repair_undo_json(undo2),
    ),
    undo2,
  )

  let history : ReadOnlyArray[
    (@workflow_ledger.RepairArchiveRecord, @workflow_ledger.RepairUndoState),
  ] = [(rec1, NotUndone), (rec2, Undone(undo2))]
  let state = @workflow_ledger.summarize_repair_history(
    history[:],
    retention_set_aside_records=2,
  )
  assert_eq(state.set_aside_discoveries(), 1)
  assert_eq(state.retention_set_aside_records(), 2)
  assert_eq(
    state.last_revision(),
    Some(Undone(@workflow_ledger.RepairId("rep-auto-2"))),
  )
  assert_true(@workflow_ledger.was_automatic_repair_undone(history[:], dig2))
  assert_false(@workflow_ledger.was_automatic_repair_undone(history[:], dig1))

  // Same-millisecond tie-break: rep-1000-1 undone at t1, then rep-1000-2 repaired at t1 -> Repaired(rep-1000-2) wins!
  let r_a = {
    ..rec1,
    repair_id: @workflow_ledger.RepairId("rep-1000-1"),
    recorded_at: t1,
  }
  let u_a : @workflow_ledger.RepairUndoRecord = {
    schema_version: @workflow_ledger.workflow_ledger_repair_record_schema_version,
    repair_id: @workflow_ledger.RepairId("rep-1000-1"),
    producer: @workflow_ledger.ProducerRef("user:alex"),
    undone_at: t1,
  }
  let r_b = {
    ..rec1,
    repair_id: @workflow_ledger.RepairId("rep-1000-2"),
    recorded_at: t1,
  }
  let same_ms = @workflow_ledger.summarize_repair_history([
    (r_a, Undone(u_a)),
    (r_b, NotUndone),
  ])
  assert_eq(
    same_ms.last_revision(),
    Some(Repaired(@workflow_ledger.RepairId("rep-1000-2"))),
  )

  // Corrupt/unreadable `undone.json` still blocks repeating automatic repairs and does not count set-aside discovery.
  let unreadable_history : ReadOnlyArray[
    (@workflow_ledger.RepairArchiveRecord, @workflow_ledger.RepairUndoState),
  ] = [(rec1, UndoneUnreadable), (rec2, UndoneUnreadable)]
  assert_true(
    @workflow_ledger.was_automatic_repair_undone(unreadable_history[:], dig2),
  )
  assert_eq(
    @workflow_ledger.summarize_repair_history(unreadable_history[:]).set_aside_discoveries(),
    0,
  )
}

///|
test "decode_repair_archive_json rejects path traversal, mismatched before_copy, and extra union keys" {
  let bad_payloads = [
    "{\"schema_version\":1,\"repair_id\":\"rep-1\",\"project\":\"urn:mc:proj:repair-11223344\",\"producer\":\"pm:alex\",\"recorded_at\":\"1765900001000\",\"automatic\":false,\"preview_digest\":\"sha256:" +
    "1".repeat(64) +
    "\",\"records_restored\":0,\"records_set_aside\":0,\"files\":[{\"slot\":{\"StreamFileSlot\":{\"name\":\"../../victim.jsonl\"}},\"before_copy\":\"stream__../../victim.jsonl\"}]}",
    "{\"schema_version\":1,\"repair_id\":\"rep-1\",\"project\":\"urn:mc:proj:repair-11223344\",\"producer\":\"pm:alex\",\"recorded_at\":\"1765900001000\",\"automatic\":false,\"preview_digest\":\"sha256:" +
    "1".repeat(64) +
    "\",\"records_restored\":0,\"records_set_aside\":0,\"files\":[{\"slot\":{\"StreamFileSlot\":{\"name\":\"g_links.jsonl\"}},\"before_copy\":\"../../secret.txt\"}]}",
    "{\"schema_version\":1,\"repair_id\":\"rep-1\",\"project\":\"urn:mc:proj:repair-11223344\",\"producer\":\"pm:alex\",\"recorded_at\":\"1765900001000\",\"automatic\":false,\"preview_digest\":\"sha256:" +
    "1".repeat(64) +
    "\",\"records_restored\":0,\"records_set_aside\":0,\"files\":[{\"slot\":{\"StreamFileSlot\":{\"name\":\"g_links.jsonl\"},\"extra\":1}}]}",
    "{\"schema_version\":1,\"repair_id\":\"rep-1\",\"project\":\"urn:mc:proj:repair-11223344\",\"producer\":\"pm:alex\",\"recorded_at\":\"1765900001000\",\"automatic\":false,\"preview_digest\":\"sha256:" +
    "1".repeat(64) +
    "\",\"records_restored\":0,\"records_set_aside\":0,\"files\":[{\"slot\":{\"StreamFileSlot\":{\"name\":\"a/b.jsonl\"}}}]}",
  ]
  for raw in bad_payloads {
    let res : Result[@workflow_ledger.RepairArchiveRecord, Error] = Ok(
      @workflow_ledger.decode_repair_archive_json(@json.parse(raw)),
    ) catch {
      err => Err(err)
    }
    assert_true(res is Err(_), msg=raw)
  }
}

///|
test "check_undo_eligibility accepts completed and interrupted repairs and refuses modified files (finding 10)" {
  let proj = @app.ProjectId("urn:mc:proj:repair-11223344")
  let slot_a = @workflow_ledger.RepairFileSlot::StreamFileSlot(name="a.jsonl")
  let slot_b = @workflow_ledger.RepairFileSlot::ReceiptsFile
  let a_before = @utf8.encode("before-a\n")
  let a_after = @utf8.encode("after-a\n")
  let b_before = @utf8.encode("before-b\n")
  let b_after = @utf8.encode("after-b\n")
  let record : @workflow_ledger.RepairArchiveRecord = {
    schema_version: @workflow_ledger.workflow_ledger_repair_record_schema_version,
    repair_id: @workflow_ledger.RepairId("rep-partial"),
    project: proj,
    producer: @workflow_ledger.ProducerRef("user:alex"),
    recorded_at: @app.UnixMillis(1_765_900_000_000L),
    automatic: false,
    preview_digest: @workflow_ledger.PreviewDigest("sha256:" + "d".repeat(64)),
    records_restored: 1,
    records_set_aside: 0,
    files: [
      {
        slot: slot_a,
        before_copy: Some("stream__a.jsonl"),
        before_digest: Some(@workflow_ledger.bytes_sha256_digest(a_before)),
        after_digest: Some(@workflow_ledger.bytes_sha256_digest(a_after)),
        set_aside_discovery: None,
      },
      {
        slot: slot_b,
        before_copy: Some("publication_receipts.json"),
        before_digest: Some(@workflow_ledger.bytes_sha256_digest(b_before)),
        after_digest: Some(@workflow_ledger.bytes_sha256_digest(b_after)),
        set_aside_discovery: None,
      },
    ],
  }

  // Interrupted after file A (A is after, B is still before): accepted!
  let partial : Map[@workflow_ledger.RepairFileSlot, Bytes?] = Map([
    (slot_a, Some(a_after)),
    (slot_b, Some(b_before)),
  ])
  guard @workflow_ledger.check_undo_eligibility(record, partial) is Ok(actions) else {
    fail("expected Ok for interrupted repair")
  }
  assert_eq(actions.length(), 2)
  assert_true(actions[0] is RestoreFromCopy(slot=s, ..) && s == slot_a)
  assert_true(actions[1] is AlreadyAtBeforeState(slot=s) && s == slot_b)

  // File A modified by a later record: refused!
  let modified : Map[@workflow_ledger.RepairFileSlot, Bytes?] = Map([
    (slot_a, Some(@utf8.encode("after-a\nnew-record\n"))),
    (slot_b, Some(b_after)),
  ])
  assert_true(
    @workflow_ledger.check_undo_eligibility(record, modified) is Err(_),
  )
}

///|
test "P1-2: was_automatic_repair_undone blocks repeating an undone file even when another file also has an AUTO-1 fault" {
  let proj = @app.ProjectId("urn:mc:proj:auto-undone-11")
  let slot_a = @workflow_ledger.RepairFileSlot::StreamFileSlot(
    name="g_links.jsonl",
  )
  let slot_b = @workflow_ledger.RepairFileSlot::StreamFileSlot(
    name="d_other.jsonl",
  )
  let a_before = @utf8.encode("before-a")
  let a_after = @utf8.encode("before-a\n")
  let b_before = @utf8.encode("before-b")
  let b_after = @utf8.encode("before-b\n")
  let archive_a : @workflow_ledger.RepairArchiveRecord = {
    schema_version: @workflow_ledger.workflow_ledger_repair_record_schema_version,
    repair_id: @workflow_ledger.RepairId("rep-auto-a"),
    project: proj,
    producer: @workflow_ledger.ProducerRef("mission-control"),
    recorded_at: @app.UnixMillis(1_765_800_001_000L),
    automatic: true,
    preview_digest: @workflow_ledger.PreviewDigest("sha256:" + "a".repeat(64)),
    records_restored: 0,
    records_set_aside: 0,
    files: [
      {
        slot: slot_a,
        before_copy: Some("stream__g_links.jsonl"),
        before_digest: Some(@workflow_ledger.bytes_sha256_digest(a_before)),
        after_digest: Some(@workflow_ledger.bytes_sha256_digest(a_after)),
        set_aside_discovery: None,
      },
    ],
  }
  let undo_a : @workflow_ledger.RepairUndoRecord = {
    schema_version: @workflow_ledger.workflow_ledger_repair_record_schema_version,
    repair_id: archive_a.repair_id,
    producer: @workflow_ledger.ProducerRef("user:alex"),
    undone_at: @app.UnixMillis(1_765_800_002_000L),
  }
  let combined_changes : ReadOnlyArray[@workflow_ledger.PlannedFileAction] = [
    WriteFile(
      slot=slot_a,
      before_bytes=Some(a_before),
      after_bytes=a_after,
      before_digest=Some(@workflow_ledger.bytes_sha256_digest(a_before)),
      after_digest=@workflow_ledger.bytes_sha256_digest(a_after),
    ),
    WriteFile(
      slot=slot_b,
      before_bytes=Some(b_before),
      after_bytes=b_after,
      before_digest=Some(@workflow_ledger.bytes_sha256_digest(b_before)),
      after_digest=@workflow_ledger.bytes_sha256_digest(b_after),
    ),
  ]
  let new_digest = @workflow_ledger.PreviewDigest("sha256:" + "b".repeat(64))
  assert_true(
    @workflow_ledger.was_automatic_repair_undone(
      [(archive_a, Undone(undo_a))],
      new_digest,
      file_changes=combined_changes[:],
    ),
  )
}
