// Round-trip and bounds tests for workflow ledger repair wire contracts
// (`repair-ledger-records` Task 3.6).

///|
test "ledger repair preview, confirm, and undo requests and replies round-trip JSON" {
  let project = @app.ProjectId("urn:mc:proj:search-11223344")
  let producer = @app.WireProducerRef("pm:alex")
  let reason = @app.WireRationale("Damaged line 12")
  let digest = @app.WirePreviewDigest(
    "sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
  )
  let pos12 = @app.WireStreamPosition(12L)
  let sel : @app.WireRepairSelection = {
    target: StreamLine(file="g_links.jsonl", line=12),
    decision: SetAside(reason~),
    treat_newer_as_damaged: true,
  }
  let prev_req : @app.PreviewLedgerRepairRequest = {
    project,
    workspace: None,
    choices: [
      sel,
      {
        target: MissingPosition(file="g_links.jsonl", position=pos12),
        decision: Restore,
        treat_newer_as_damaged: false,
      },
      {
        target: LedgerFile(file="manifest.json"),
        decision: Rebuild,
        treat_newer_as_damaged: false,
      },
    ],
    producer: Some(producer),
    default_reason: Some(reason),
  }
  let prev_req_again : @app.PreviewLedgerRepairRequest = @json.from_json(
    prev_req.to_json(),
  )
  assert_eq(prev_req_again, prev_req)

  let check : @app.WireLedgerCheck = {
    project,
    records: 10,
    fault: None,
    findings: [],
    copies: [],
    repairs: [],
    last_auto_repair: None,
  }
  let preview : @app.WireLedgerRepairPreview = {
    project,
    recorded_as: producer,
    preview_digest: digest,
    can_confirm: true,
    check_before: check,
    check_after: check,
    items: [
      {
        target: StreamLine(file="g_links.jsonl", line=12),
        finding: {
          problem: DamagedRecord,
          fault: Some(Damaged),
          file: "g_links.jsonl",
          stream: Some(Links),
          line: Some(12),
          positions: Some({ first: pos12, last: pos12, }),
          reason: "truncated",
          text: Some("{\"v\":1"),
          choices: [Restore, SetAside],
        },
        available_options: [
          RestoreOption(
            fact_id=@app.WireFactId("f-12"),
            missing_values=["workspace"],
            lossless=false,
          ),
          SetAsideOption,
          SetDiscoveryAsideOption(good_records_lost=2),
          KeepLineOption(line=12, summary="Link l-1"),
          RemoveLineOption,
          CorrectLineOption,
          RebuildOption,
          LeaveUnchangedOption,
        ],
        selected: SetAside(reason~),
        needs_explicit_choice: false,
        notes: ["Workspace will be omitted."],
      },
    ],
    files_changed: ["streams/g_links.jsonl"],
    result: {
      active_links: [],
      links_may_count_again: true,
      outcomes: [],
      discoveries: [
        {
          discovery_id: @app.WireDiscoveryId("offline-search"),
          title: @app.WireDiscoveryTitle("Offline search"),
          lifecycle: Active,
          revision_count: 1,
          latest_revision: Some(@app.WireRevisionNumber(1)),
          handoff_count: 0,
          set_aside_marker_count: 1,
        },
      ],
      set_aside_discoveries: [
        {
          discovery_id: @app.WireDiscoveryId("lost-idea"),
          good_records_lost: 3,
        },
      ],
      records_restored: 0,
      records_set_aside: 1,
      writes_markers: true,
      warnings: ["Earlier versions cannot read a marker."],
    },
    blockers: [],
  }
  let prev_reply : @app.LedgerRepairPreviewReply = Ready(preview~)
  let prev_reply_again : @app.LedgerRepairPreviewReply = @json.from_json(
    prev_reply.to_json(),
  )
  assert_eq(prev_reply_again, prev_reply)

  let conf_req : @app.ConfirmLedgerRepairRequest = {
    project,
    workspace: None,
    choices: [sel],
    expected_digest: digest,
    producer: Some(producer),
    default_reason: Some(reason),
  }
  let conf_req_again : @app.ConfirmLedgerRepairRequest = @json.from_json(
    conf_req.to_json(),
  )
  assert_eq(conf_req_again, conf_req)

  let summary : @app.WireLedgerRepairSummary = {
    repair_id: @app.WireRepairId("rep-1"),
    producer,
    recorded_at: @app.UnixMillis(1_700_000_001_000L),
    automatic: false,
    records_restored: 0,
    records_set_aside: 1,
    set_aside_discoveries: 0,
    copy_folder: "repairs/rep-1",
    undone_at: None,
    undone_by: None,
  }
  let replies : Array[@app.LedgerRepairConfirmReply] = [
    Repaired(confirmed={
      project,
      repair: summary,
      preview_digest: digest,
      check_after: check,
    }),
    DigestMismatch(fresh_preview=preview),
    Blocked(
      reasons=["Select one record for position 12."],
      fresh_preview=preview,
    ),
    NothingToRepair(fresh_preview=preview),
    Refused(code=StorageFailure, reason="disk full"),
  ]
  for r in replies {
    let again : @app.LedgerRepairConfirmReply = @json.from_json(r.to_json())
    assert_eq(again, r)
  }

  let undo_req : @app.UndoLedgerRepairRequest = {
    project,
    repair_id: @app.WireRepairId("rep-1"),
    producer: Some(producer),
  }
  let undo_req_again : @app.UndoLedgerRepairRequest = @json.from_json(
    undo_req.to_json(),
  )
  assert_eq(undo_req_again, undo_req)

  let undo_reply : @app.LedgerRepairUndoReply = Undone(undone={
    project,
    repair_id: @app.WireRepairId("rep-1"),
    producer,
    undone_at: @app.UnixMillis(1_700_000_009_000L),
    check_after: check,
  })
  let undo_reply_again : @app.LedgerRepairUndoReply = @json.from_json(
    undo_reply.to_json(),
  )
  assert_eq(undo_reply_again, undo_reply)
}

///|
test "wire repair decoders reject invalid target lines and negative counts" {
  let bad_target : Result[@app.WireRepairTarget, Error] = Ok(
    @json.from_json(
      @json.parse("{\"StreamLine\":{\"file\":\"g_links.jsonl\",\"line\":0}}"),
    ),
  ) catch {
    err => Err(err)
  }
  assert_true(bad_target is Err(_))

  let bad_keep : Result[@app.WireRepairDecision, Error] = Ok(
    @json.from_json(@json.parse("{\"KeepLine\":{\"line\":0}}")),
  ) catch {
    err => Err(err)
  }
  assert_true(bad_keep is Err(_))
}
