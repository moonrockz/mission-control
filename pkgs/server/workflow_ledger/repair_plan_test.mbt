// Pure four-target tests for `plan_ledger_repair` (`repair-ledger-records`
// Task 3.2: all scenarios of `app/ledger-repair` and all four limits of RPR-2,
// finding 7).

///|
fn rp_project() -> @app.ProjectId {
  try! @app.ProjectId("urn:mc:proj:repair-11223344")
}

///|
fn rp_ts(offset_ms : Int64) -> @app.UnixMillis {
  try! @app.UnixMillis(1_765_800_000_000L + offset_ms)
}

///|
fn rp_prov(
  producer : String,
  offset_ms : Int64,
  rationale : String,
) -> @workflow_ledger.ObservationProvenance {
  try! @workflow_ledger.ObservationProvenance(
    producer=@workflow_ledger.ProducerRef(producer),
    source=@workflow_ledger.SourceAuthorityId("mission-control"),
    source_revision=@workflow_ledger.SourceRevision("local"),
    observed_at=rp_ts(offset_ms),
    rationale=@workflow_ledger.Rationale(rationale),
  )
}

///|
fn rp_link_event(
  fact_id : String,
  link_id : String,
  work_item : String,
  milestone : String,
  offset_ms : Int64,
) -> @workflow_ledger.LedgerLinkEvent {
  LinkAdded(
    fact_id=try! @workflow_ledger.FactId(fact_id),
    link_id=try! @workflow_ledger.LinkId(link_id),
    from_ref=WorkItem(
      project=rp_project(),
      work_item_id=try! @workflow_ledger.WorkItemKey(work_item),
    ),
    to_ref=Milestone(
      project=rp_project(),
      milestone_id=try! @workflow_ledger.MilestoneId(milestone),
    ),
    relation=ContributesTo,
    provenance=rp_prov("pm:alex", offset_ms, "Work for \{milestone}"),
  )
}

///|
fn rp_effort_event(
  fact_id : String,
  effort_id : String,
  title : String,
  offset_ms : Int64,
) -> @workflow_ledger.LedgerLinkEvent {
  EffortRegistered(
    fact_id=try! @workflow_ledger.FactId(fact_id),
    project=rp_project(),
    effort_id=try! @workflow_ledger.EffortId(effort_id),
    kind=Campaign,
    title=try! @workflow_ledger.DiscoveryTitle(title),
    provenance=rp_prov("pm:alex", offset_ms, "Campaign \{title}"),
  )
}

///|
fn rp_link_line(
  pos : Int64,
  ev : @workflow_ledger.LedgerLinkEvent,
  global~ : Int64 = pos,
  batch? : (Int32, Int32),
) -> String {
  let stored = try! @eventing.StoredEvent(
    event_id=@eventing.EventId("ev-links-\{pos}"),
    stream_id=@eventing.StreamId("g_links"),
    stream_version=@eventing.StreamVersion(pos),
    global_position=@eventing.GlobalPosition(global),
    event_type=@eventing.EventType(@workflow_ledger.link_event_type_name(ev)),
    schema_version=@eventing.SchemaVersion(
      @workflow_ledger.link_event_schema_version(ev),
    ),
    data=@eventing.Payload::Json(@workflow_ledger.encode_link_event_json(ev)),
    metadata=@eventing.EventMetadata::empty(),
    recorded_at=@eventing.Timestamp(rp_ts(pos * 1000L).to_int64()),
  )
  match batch {
    Some((index, size)) =>
      @jsonl.encode_event_line(
        stored,
        batch=try! @jsonl.BatchPosition(index~, size~),
      )
    None => @jsonl.encode_event_line(stored)
  }
}

///|
fn rp_disc_line(
  disc_id : String,
  pos : Int64,
  ev : @workflow_ledger.WorkflowLedgerEvent,
  global~ : Int64 = pos,
) -> String {
  let did = try! @workflow_ledger.DiscoveryId(disc_id)
  let sname = @workflow_ledger.discovery_stream_name(did)
  let stored = try! @eventing.StoredEvent(
    event_id=@eventing.EventId("ev-\{sname}-\{pos}"),
    stream_id=@eventing.StreamId(sname),
    stream_version=@eventing.StreamVersion(pos),
    global_position=@eventing.GlobalPosition(global),
    event_type=@eventing.EventType(@workflow_ledger.event_type_name(ev)),
    schema_version=@eventing.SchemaVersion(
      @workflow_ledger.event_schema_version(ev),
    ),
    data=@eventing.Payload::Json(@workflow_ledger.encode_event_json(ev)),
    metadata=@eventing.EventMetadata::empty(),
    recorded_at=@eventing.Timestamp(rp_ts(pos * 1000L).to_int64()),
  )
  @jsonl.encode_event_line(stored)
}

///|
fn rp_publish_snapshot(
  discoveries : ReadOnlyArray[
    (
      @workflow_ledger.DiscoveryId,
      ReadOnlyArray[@workflow_ledger.StoredLedgerEvent],
    ),
  ],
  links : ReadOnlyArray[@workflow_ledger.StoredLinkEvent],
) -> (@workflow_ledger.SharedRecordsSnapshot, Bytes) raise {
  let branch = @workflow_ledger.JournalBranchName::default_branch()
  let empty_hist = @journal.History::from_committed([])
  let plan = @workflow_ledger.plan_publication(
    project=rp_project(),
    workspace=@app.WorkspaceId("urn:mc:ws:repair-11223344"),
    branch~,
    selection=AllEligible,
    discoveries~,
    links~,
    published_history=empty_hist,
    pending_batches=[],
  )
  let committed : Array[@journal.Batch] = []
  for b in plan.batches() {
    committed.push(b.batch())
  }
  let hist = @journal.History::from_committed(committed[:])
  let local_fact_index = @workflow_ledger.build_local_export_mapping_index(
    discoveries=discoveries[:],
    links=links[:],
  )
  let receipts = @workflow_ledger.reconcile_export_receipts(
    [],
    branch~,
    published_commit_id=None,
    published_history=hist,
    pending_batches=[],
    conflicts=[],
    local_fact_index~,
  )
  let receipts_bytes = @utf8.encode(
    "\{@workflow_ledger.encode_export_receipts_json(receipts[:]).stringify()}\n",
  )
  (
    {
      branch,
      published_commit_id: None,
      published_history: hist,
      pending_batches: [],
      conflicts: [],
    },
    receipts_bytes,
  )
}

///|
fn rp_input(
  folder : @workflow_ledger.LedgerFolder,
  shared~ : @workflow_ledger.SharedRecordsStatus = NotConfigured,
  choices~ : ReadOnlyArray[@workflow_ledger.RepairSelection] = [],
  mode~ : @workflow_ledger.RepairPlanMode = Interactive,
  repair_id~ : String = "rep-001",
  recorded_at~ : @app.UnixMillis = rp_ts(90_000L),
) -> @workflow_ledger.RepairPlanInput {
  {
    folder,
    shared,
    choices,
    repair_id: try! @workflow_ledger.RepairId(repair_id),
    producer: try! @workflow_ledger.ProducerRef("user:alex"),
    recorded_at,
    default_reason: try! @workflow_ledger.Rationale("Damaged record on disk"),
    mode,
  }
}

///|
test "restore published link restores exact producer and date without marker and preserves sibling bytes" {
  let e1 = rp_link_event("f-l1", "lnk-1", "WI-1", "beta", 1000L)
  let e2 = rp_link_event("f-l2", "lnk-2", "WI-2", "beta", 2000L)
  let e3 = rp_link_event("f-l3", "lnk-3", "WI-3", "beta", 3000L)
  let stored_links : ReadOnlyArray[@workflow_ledger.StoredLinkEvent] = [
    @workflow_ledger.StoredLinkEvent(
      sequence=1L,
      recorded_at=rp_ts(1000L),
      event=e1,
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=2L,
      recorded_at=rp_ts(2000L),
      event=e2,
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=3L,
      recorded_at=rp_ts(3000L),
      event=e3,
    ),
  ]
  let (snap, receipts_bytes) = rp_publish_snapshot([], stored_links)
  let l1 = rp_link_line(1L, e1)
  let l3 = rp_link_line(3L, e3)
  let damaged_l2 = "{\"v\":1,\"broken"
  let folder : @workflow_ledger.LedgerFolder = {
    project: rp_project(),
    description: Some(@utf8.encode(good_description)),
    receipts: Some(receipts_bytes),
    streams: [stream_file("g_links", "\{l1}\n\{damaged_l2}\n\{l3}\n")],
  }

  // Interactive selects Restore first; Automatic also restores because lossless.
  for
    mode in [
      @workflow_ledger.RepairPlanMode::Interactive,
      @workflow_ledger.RepairPlanMode::Automatic,
    ] {
    let plan = @workflow_ledger.plan_ledger_repair(
      rp_input(folder, shared=Available(snap), mode~),
    )
    assert_true(plan.can_confirm())
    assert_eq(plan.check_after.findings(), [])
    assert_eq(plan.result.records_restored, 1)
    assert_eq(plan.result.records_set_aside, 0)
    assert_false(plan.result.writes_markers)
    assert_eq(plan.result.active_links.length(), 3)
    assert_eq(plan.items.length(), 1)
    assert_eq(plan.items[0].selected, Restore)
    guard plan.file_changes is [WriteFile(after_bytes~, ..)] else {
      fail("expected one stream WriteFile")
    }
    let out_lines = @utf8.decode(after_bytes)
      .split("\n")
      .map(s => s.to_owned())
      .filter(s => !s.is_empty())
      .collect()
    assert_eq(out_lines.length(), 3)
    assert_eq(out_lines[0], l1)
    assert_eq(out_lines[2], l3)
    assert_false(out_lines[1].contains("RecordSetAside"))
    assert_true(out_lines[1].contains("\"f-l2\""))
    assert_true(out_lines[1].contains("\"pm:alex\""))
  }
}

///|
test "RPR-2 four limits (finding 7): two records for one position, fact elsewhere, readable part disagrees, handoff workspace" {
  let e1 = rp_link_event("f-l1", "lnk-1", "WI-1", "beta", 1000L)
  let e2 = rp_link_event("f-l2", "lnk-2", "WI-2", "beta", 2000L)
  let e3 = rp_link_event("f-l3", "lnk-3", "WI-3", "beta", 3000L)
  let stored_links : ReadOnlyArray[@workflow_ledger.StoredLinkEvent] = [
    @workflow_ledger.StoredLinkEvent(
      sequence=1L,
      recorded_at=rp_ts(1000L),
      event=e1,
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=2L,
      recorded_at=rp_ts(2000L),
      event=e2,
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=3L,
      recorded_at=rp_ts(3000L),
      event=e3,
    ),
  ]
  let (snap, receipts_bytes) = rp_publish_snapshot([], stored_links)
  let l1 = rp_link_line(1L, e1)
  let l2 = rp_link_line(2L, e2)
  let l3 = rp_link_line(3L, e3)

  // Limit 1: Receipts connect TWO shared records to position 2 -> no Restore offered.
  let decoded_recs = @workflow_ledger.decode_export_receipts_json(
    @json.parse(@utf8.decode(receipts_bytes)),
  )
  let mutated_recs : Array[@workflow_ledger.ExportReceiptRecord] = []
  for r in decoded_recs {
    let entries : Array[@workflow_ledger.ExportMappingEntry] = []
    for ent in r.entries() {
      let seq = if ent.local_sequence() == 3L {
        2L
      } else {
        ent.local_sequence()
      }
      entries.push(
        @workflow_ledger.ExportMappingEntry(
          export_event_id=ent.export_event_id(),
          local_stream=ent.local_stream(),
          local_sequence=seq,
          local_fact_id=ent.local_fact_id(),
        ),
      )
    }
    mutated_recs.push(
      @workflow_ledger.ExportReceiptRecord(
        export_id=r.export_id(),
        stream_id=r.stream_id(),
        branch=r.branch(),
        selection_digest=r.selection_digest(),
        entries=ReadOnlyArray::from_array(entries),
        state=r.state(),
      ),
    )
  }
  let two_pos_receipts = @utf8.encode(
    "\{@workflow_ledger.encode_export_receipts_json(mutated_recs[:]).stringify()}\n",
  )
  assert_not_eq(two_pos_receipts, receipts_bytes)
  let folder_lim1 : @workflow_ledger.LedgerFolder = {
    project: rp_project(),
    description: Some(@utf8.encode(good_description)),
    receipts: Some(two_pos_receipts),
    streams: [stream_file("g_links", "\{l1}\n{\"v\":1,\"cut\n\{l3}\n")],
  }
  let plan_lim1 = @workflow_ledger.plan_ledger_repair(
    rp_input(folder_lim1, shared=Available(snap)),
  )
  assert_eq(plan_lim1.result.records_restored, 0)
  assert_true(plan_lim1.items[0].selected is SetAside(..))
  assert_false(
    plan_lim1.items[0].available_options.iter().any(o => o is RestoreOption(..)),
  )

  // Limit 2: Shared fact `f-l2` is already readable at position 3 -> no Restore at position 2.
  let e2_at_3 = rp_link_line(3L, e2, global=3L)
  let folder_lim2 : @workflow_ledger.LedgerFolder = {
    project: rp_project(),
    description: Some(@utf8.encode(good_description)),
    receipts: Some(receipts_bytes),
    streams: [stream_file("g_links", "\{l1}\n{\"v\":1,\"cut\n\{e2_at_3}\n")],
  }
  let plan_lim2 = @workflow_ledger.plan_ledger_repair(
    rp_input(folder_lim2, shared=Available(snap)),
  )
  assert_eq(plan_lim2.result.records_restored, 0)
  assert_true(plan_lim2.items[0].selected is SetAside(..))
  assert_false(
    plan_lim2.items[0].available_options.iter().any(o => o is RestoreOption(..)),
  )

  // Limit 3: Damaged line has a readable `fact_id` that disagrees with receipt's `f-l2` -> no Restore.
  let disagreeing_l2 = "{\"v\":1,\"payload\":{\"json\":{\"event\":{\"LinkAdded\":{\"fact_id\":\"f-other-999\",\"broken"
  let folder_lim3 : @workflow_ledger.LedgerFolder = {
    project: rp_project(),
    description: Some(@utf8.encode(good_description)),
    receipts: Some(receipts_bytes),
    streams: [stream_file("g_links", "\{l1}\n\{disagreeing_l2}\n\{l3}\n")],
  }
  let plan_lim3 = @workflow_ledger.plan_ledger_repair(
    rp_input(folder_lim3, shared=Available(snap)),
  )
  assert_eq(plan_lim3.result.records_restored, 0)
  assert_true(plan_lim3.items[0].selected is SetAside(..))

  // Conversely, when receipts are absent, a truncated line with matching readable `fact_id` DOES restore!
  let matching_truncated_l2 = "{\"v\":1,\"payload\":{\"json\":{\"event\":{\"LinkAdded\":{\"fact_id\":\"f-l2\",\"broken"
  let folder_id_match : @workflow_ledger.LedgerFolder = {
    project: rp_project(),
    description: Some(@utf8.encode(good_description)),
    receipts: None,
    streams: [
      stream_file("g_links", "\{l1}\n\{matching_truncated_l2}\n\{l3}\n"),
    ],
  }
  let plan_id_match = @workflow_ledger.plan_ledger_repair(
    rp_input(folder_id_match, shared=Available(snap)),
  )
  assert_eq(plan_id_match.result.records_restored, 1)
  assert_eq(plan_id_match.items[0].selected, Restore)

  // Limit 4: Published handoff lacks workspace -> Interactive offers Restore with warning; Automatic refuses.
  let did = @workflow_ledger.DiscoveryId("offline-search")
  let d1_ev = @workflow_ledger.WorkflowLedgerEvent::DiscoveryRecorded(
    fact_id=@workflow_ledger.FactId("fd-1"),
    project=rp_project(),
    discovery_id=did,
    title=@workflow_ledger.DiscoveryTitle("Offline Search"),
    producer=@workflow_ledger.ProducerRef("pm:alex"),
    source_ref=@workflow_ledger.SourceRef("kb/search.md"),
    rationale=@workflow_ledger.Rationale("Initial"),
    recorded_at=rp_ts(1000L),
  )
  let d2_ev = @workflow_ledger.WorkflowLedgerEvent::RevisionRecorded(
    fact_id=@workflow_ledger.FactId("fd-2"),
    revision=@workflow_ledger.RevisionNumber(1),
    supersedes=None,
    intent_uri=Some(
      @intent.PortableIntentUri(
        "mc-intent:urn:mc:product:search/offline-search?path=kb%2Fsearch%2Foffline-search.md",
      ),
    ),
    source_ref=@workflow_ledger.SourceRef("kb/search.md"),
    source_digest=@workflow_ledger.SourceDigest("fnv1a64:0123456789abcdef:20"),
    status=Ready,
    producer=@workflow_ledger.ProducerRef("pm:alex"),
    rationale=@workflow_ledger.Rationale("Ready"),
    recorded_at=rp_ts(2000L),
  )
  let d3_ev = @workflow_ledger.WorkflowLedgerEvent::IntentHandoffRecorded(
    workspace=Some({
      project: rp_project(),
      workspace: @app.WorkspaceId("urn:mc:ws:repair-11223344"),
    }),
    fact_id=@workflow_ledger.FactId("fd-3"),
    revision=@workflow_ledger.RevisionNumber(1),
    intent_uri=@intent.PortableIntentUri(
      "mc-intent:urn:mc:product:search/offline-search?path=kb%2Fsearch%2Foffline-search.md",
    ),
    source_digest=@workflow_ledger.SourceDigest("fnv1a64:0123456789abcdef:20"),
    workflow=@app.WireWorkflowName("standard"),
    workflow_digest=@app.WorkflowDigest(
      "sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
    ),
    gate=@workflow_ledger.GateName::ready(),
    evidence_refs=[@workflow_ledger.EvidenceRef("gate:ready")],
    producer=@workflow_ledger.ProducerRef("pm:alex"),
    rationale=@workflow_ledger.Rationale("Handoff"),
    recorded_at=rp_ts(3000L),
  )
  let disc_stored : ReadOnlyArray[@workflow_ledger.StoredLedgerEvent] = [
    @workflow_ledger.StoredLedgerEvent(
      sequence=1L,
      recorded_at=rp_ts(1000L),
      event=d1_ev,
    ),
    @workflow_ledger.StoredLedgerEvent(
      sequence=2L,
      recorded_at=rp_ts(2000L),
      event=d2_ev,
    ),
    @workflow_ledger.StoredLedgerEvent(
      sequence=3L,
      recorded_at=rp_ts(3000L),
      event=d3_ev,
    ),
  ]
  let (disc_snap, disc_receipts) = rp_publish_snapshot([(did, disc_stored)], [])
  let dl1 = rp_disc_line("offline-search", 1L, d1_ev)
  let dl2 = rp_disc_line("offline-search", 2L, d2_ev)
  let folder_handoff : @workflow_ledger.LedgerFolder = {
    project: rp_project(),
    description: Some(@utf8.encode(good_description)),
    receipts: Some(disc_receipts),
    streams: [
      stream_file(
        @workflow_ledger.discovery_stream_name(did),
        "\{dl1}\n\{dl2}\n{\"v\":1,\"cut\n",
      ),
    ],
  }
  let plan_ho_interactive = @workflow_ledger.plan_ledger_repair(
    rp_input(folder_handoff, shared=Available(disc_snap), mode=Interactive),
  )
  assert_eq(plan_ho_interactive.result.records_restored, 1)
  assert_true(
    plan_ho_interactive.items[0].available_options
    .iter()
    .any(o => {
      o is RestoreOption(missing_values~, lossless=false, ..) &&
      missing_values.contains("workspace")
    }),
  )
  assert_true(
    plan_ho_interactive.result.warnings.iter().any(w => w.contains("workspace")),
  )
  assert_eq(plan_ho_interactive.result.discoveries.length(), 1)
  assert_eq(plan_ho_interactive.result.discoveries[0].handoff_count, 1)

  let plan_ho_auto = @workflow_ledger.plan_ledger_repair(
    rp_input(folder_handoff, shared=Available(disc_snap), mode=Automatic),
  )
  assert_eq(plan_ho_auto.result.records_restored, 0)
  assert_eq(plan_ho_auto.file_changes, [])
  ignore(l2)
}

///|
test "similar title gives no restore and unavailable shared records warns and offers set aside" {
  let e1 = rp_effort_event("f-e1", "camp-1", "Shared Title", 1000L)
  let e2 = rp_effort_event("f-e2", "camp-2", "Same Title", 2000L)
  let (snap, _) = rp_publish_snapshot([], [
    @workflow_ledger.StoredLinkEvent(
      sequence=1L,
      recorded_at=rp_ts(1000L),
      event=e1,
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=2L,
      recorded_at=rp_ts(2000L),
      event=e2,
    ),
  ])
  let l1 = rp_link_line(1L, e1)
  // Damaged line contains matching title `"Same Title"` but NO receipt and NO `fact_id`.
  let l2_similar = "{\"v\":1,\"broken\":\"Same Title\""
  let folder : @workflow_ledger.LedgerFolder = {
    project: rp_project(),
    description: Some(@utf8.encode(good_description)),
    receipts: None,
    streams: [stream_file("g_links", "\{l1}\n\{l2_similar}\n")],
  }
  let plan_similar = @workflow_ledger.plan_ledger_repair(
    rp_input(folder, shared=Available(snap)),
  )
  assert_eq(plan_similar.result.records_restored, 0)
  assert_eq(plan_similar.result.records_set_aside, 1)
  assert_false(
    plan_similar.items[0].available_options
    .iter()
    .any(o => o is RestoreOption(..)),
  )

  let plan_unavail = @workflow_ledger.plan_ledger_repair(
    rp_input(folder, shared=Unavailable(reason="offline host")),
  )
  assert_eq(plan_unavail.result.records_restored, 0)
  assert_eq(plan_unavail.result.records_set_aside, 1)
  assert_true(
    plan_unavail.result.warnings
    .iter()
    .any(w => w.contains("Shared records are not available")),
  )
}

///|
test "set aside in group keeps group framing and sibling bytes, warns about links counting again" {
  let e1 = rp_link_event("f-g1", "lnk-g1", "WI-1", "beta", 1000L)
  let e2 = rp_link_event("f-g2", "lnk-g2", "WI-2", "beta", 2000L)
  let e3 = rp_link_event("f-g3", "lnk-g3", "WI-3", "beta", 3000L)
  let e4 = rp_link_event("f-g4", "lnk-g4", "WI-4", "beta", 4000L)
  let l1 = rp_link_line(1L, e1, batch=(0, 4))
  let l3 = rp_link_line(3L, e3, batch=(2, 4))
  let l4 = rp_link_line(4L, e4, batch=(3, 4))
  let folder : @workflow_ledger.LedgerFolder = {
    project: rp_project(),
    description: Some(@utf8.encode(good_description)),
    receipts: None,
    streams: [stream_file("g_links", "\{l1}\n{\"v\":1,\"cut\n\{l3}\n\{l4}\n")],
  }
  let plan = @workflow_ledger.plan_ledger_repair(rp_input(folder))
  assert_true(plan.can_confirm())
  assert_eq(plan.check_after.findings(), [])
  assert_eq(plan.result.records_set_aside, 1)
  assert_true(plan.result.writes_markers)
  assert_true(plan.result.links_may_count_again)
  assert_eq(plan.result.active_links.length(), 3)
  assert_true(plan.result.warnings.iter().any(w => w.contains("group of 4")))
  guard plan.file_changes is [WriteFile(after_bytes~, ..)] else {
    fail("expected one stream WriteFile")
  }
  let lines = @utf8.decode(after_bytes)
    .split("\n")
    .map(s => s.to_owned())
    .filter(s => !s.is_empty())
    .collect()
  assert_eq(lines.length(), 4)
  assert_eq(lines[0], l1)
  assert_eq(lines[2], l3)
  assert_eq(lines[3], l4)
  assert_true(lines[1].contains("\"RecordSetAside\""))
  assert_true(lines[1].contains("\"batch\":{\"index\":1,\"size\":4}"))
  ignore(e2)
}

///|
test "repeated line removed without marker, two records requires explicit KeepLine, first record of discovery sets discovery aside as one unit" {
  let e1 = rp_link_event("f-r1", "lnk-r1", "WI-1", "beta", 1000L)
  let e2a = rp_link_event("f-r2a", "lnk-r2a", "WI-2", "beta", 2000L)
  let e2b = rp_link_event("f-r2b", "lnk-r2b", "WI-9", "beta", 2500L)
  let l1 = rp_link_line(1L, e1)
  let l2a = rp_link_line(2L, e2a, global=2L)
  let l2b = rp_link_line(2L, e2b, global=3L)

  // 1. Repeated equal line removed automatically with no marker.
  let folder_rep : @workflow_ledger.LedgerFolder = {
    project: rp_project(),
    description: Some(@utf8.encode(good_description)),
    receipts: None,
    streams: [stream_file("g_links", "\{l1}\n\{l2a}\n\{l2a}\n")],
  }
  let plan_rep = @workflow_ledger.plan_ledger_repair(
    rp_input(folder_rep, mode=Automatic),
  )
  assert_true(plan_rep.can_confirm())
  assert_eq(plan_rep.check_after.findings(), [])
  assert_eq(plan_rep.result.records_set_aside, 0)
  assert_eq(plan_rep.result.active_links.length(), 2)

  // 2. Two different records at position 2: Automatic skips, Interactive requires KeepLine.
  let fname = stream_file_name("g_links")
  let folder_two : @workflow_ledger.LedgerFolder = {
    project: rp_project(),
    description: Some(@utf8.encode(good_description)),
    receipts: None,
    streams: [stream_file("g_links", "\{l1}\n\{l2a}\n\{l2b}\n")],
  }
  let plan_two_auto = @workflow_ledger.plan_ledger_repair(
    rp_input(folder_two, mode=Automatic),
  )
  assert_eq(plan_two_auto.file_changes, [])

  let plan_two_unchosen = @workflow_ledger.plan_ledger_repair(
    rp_input(folder_two, mode=Interactive),
  )
  assert_false(plan_two_unchosen.can_confirm())
  assert_true(plan_two_unchosen.items[0].needs_explicit_choice)
  assert_eq(plan_two_unchosen.items[0].available_options.length(), 2)

  let plan_two_chosen = @workflow_ledger.plan_ledger_repair(
    rp_input(folder_two, mode=Interactive, choices=[
      {
        target: StreamLine(file=fname, line=3),
        decision: KeepLine(line=3),
        treat_newer_as_damaged: false,
      },
    ]),
  )
  assert_true(plan_two_chosen.can_confirm())
  assert_eq(plan_two_chosen.check_after.findings(), [])
  assert_eq(plan_two_chosen.result.active_links.length(), 2)
  assert_eq(
    plan_two_chosen.result.active_links[1].link_id().as_str(),
    "lnk-r2b",
  )

  // 3. First record of discovery damaged and unrestorable -> SetDiscoveryAside removes whole file.
  let did = @workflow_ledger.DiscoveryId("broken-idea")
  let rev1 = @workflow_ledger.WorkflowLedgerEvent::RevisionRecorded(
    fact_id=@workflow_ledger.FactId("fd-r2"),
    revision=@workflow_ledger.RevisionNumber(1),
    supersedes=None,
    intent_uri=None,
    source_ref=@workflow_ledger.SourceRef("kb/broken.md"),
    source_digest=@workflow_ledger.SourceDigest("fnv1a64:0123456789abcdef:10"),
    status=Draft,
    producer=@workflow_ledger.ProducerRef("pm:alex"),
    rationale=@workflow_ledger.Rationale("Draft"),
    recorded_at=rp_ts(2000L),
  )
  let def3 = @workflow_ledger.WorkflowLedgerEvent::DiscoveryDeferred(
    fact_id=@workflow_ledger.FactId("fd-r3"),
    producer=@workflow_ledger.ProducerRef("pm:alex"),
    rationale=@workflow_ledger.Rationale("Later"),
    recorded_at=rp_ts(3000L),
  )
  let dl2 = rp_disc_line("broken-idea", 2L, rev1)
  let dl3 = rp_disc_line("broken-idea", 3L, def3)
  let folder_disc : @workflow_ledger.LedgerFolder = {
    project: rp_project(),
    description: Some(@utf8.encode(good_description)),
    receipts: None,
    streams: [
      stream_file(
        @workflow_ledger.discovery_stream_name(did),
        "{\"v\":1,\"cut\n\{dl2}\n\{dl3}\n",
      ),
    ],
  }
  let plan_disc = @workflow_ledger.plan_ledger_repair(rp_input(folder_disc))
  assert_true(plan_disc.can_confirm())
  assert_eq(plan_disc.check_after.findings(), [])
  assert_eq(plan_disc.result.set_aside_discoveries, [(did, 2)])
  assert_true(
    plan_disc.items[0].available_options ==
    [SetDiscoveryAsideOption(good_records_lost=2)],
  )
  assert_true(
    plan_disc.file_changes is [RemoveFile(set_aside_discovery=Some(d), ..)] &&
    d == did,
  )
}

///|
test "possibly newer stays untouched beside damaged record unless explicitly overridden, and blocks manifest rebuild" {
  let e1 = rp_link_event("f-n1", "lnk-n1", "WI-1", "beta", 1000L)
  let e2 = rp_link_event("f-n2", "lnk-n2", "WI-2", "beta", 2000L)
  let e3 = rp_link_event("f-n3", "lnk-n3", "WI-3", "beta", 3000L)
  let l1 = rp_link_line(1L, e1)
  let l2_newer = rp_link_line(2L, e2).replace(old="\"v\":1", new="\"v\":2")
  let l3_damaged = "{\"v\":1,\"cut"
  let fname = stream_file_name("g_links")

  // 1. Newer line + damaged manifest -> refuses to rebuild manifest, still repairs damaged line 3.
  let folder_newer : @workflow_ledger.LedgerFolder = {
    project: rp_project(),
    description: Some(@utf8.encode("{broken")),
    receipts: None,
    streams: [stream_file("g_links", "\{l1}\n\{l2_newer}\n\{l3_damaged}\n")],
  }
  let plan_mixed = @workflow_ledger.plan_ledger_repair(rp_input(folder_newer))
  // Manifest is NOT in file_changes (refused because line 2 has newer format number).
  assert_false(
    plan_mixed.file_changes.iter().any(c => c.slot() is DescriptionFile),
  )
  // Line 3 is repaired while line 2 stays PossiblyNewer in check_after!
  assert_eq(plan_mixed.result.records_set_aside, 1)
  assert_true(
    plan_mixed.check_after.findings().iter().any(f => f is PossiblyNewer(..)),
  )
  assert_false(
    plan_mixed.check_after.findings().iter().any(f => f is DamagedRecord(..)),
  )

  // 2. Explicit `treat_newer_as_damaged: true` warns and sets line 2 aside too.
  let plan_override = @workflow_ledger.plan_ledger_repair(
    rp_input(folder_newer, choices=[
      {
        target: StreamLine(file=fname, line=2),
        decision: SetAside(reason=@workflow_ledger.Rationale("Corrupted byte")),
        treat_newer_as_damaged: true,
      },
    ]),
  )
  assert_true(plan_override.can_confirm())
  assert_eq(plan_override.check_after.findings(), [])
  assert_true(
    plan_override.result.warnings
    .iter()
    .any(w => w.contains("updating Mission Control could read it")),
  )
  // Now that no newer line remains, manifest.json CAN be rebuilt too!
  assert_true(
    plan_override.file_changes.iter().any(c => c.slot() is DescriptionFile),
  )
  ignore(e3)
}

///|
test "rebuilds damaged receipts last, handles mixed AUTO-1 faults, and produces stable preview_digest" {
  let e1 = rp_link_event("f-m1", "lnk-m1", "WI-1", "beta", 1000L)
  let e2 = rp_link_event("f-m2", "lnk-m2", "WI-2", "beta", 2000L)
  let e3 = rp_link_event("f-m3", "lnk-m3", "WI-3", "beta", 3000L)
  // Publish only e1 and e3 (e2 was never published).
  let (snap, _) = rp_publish_snapshot([], [
    @workflow_ledger.StoredLinkEvent(
      sequence=1L,
      recorded_at=rp_ts(1000L),
      event=e1,
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=3L,
      recorded_at=rp_ts(3000L),
      event=e3,
    ),
  ])
  let l1_trunc = "{\"v\":1,\"payload\":{\"json\":{\"event\":{\"LinkAdded\":{\"fact_id\":\"f-m1\",\"cut"
  let l2_unpub = "{\"v\":1,\"unpub-cut"
  let l3 = rp_link_line(3L, e3)
  let folder : @workflow_ledger.LedgerFolder = {
    project: rp_project(),
    description: None,
    receipts: Some(@utf8.encode("{broken-receipts")),
    // Missing line ending on l3 too!
    streams: [stream_file("g_links", "\{l1_trunc}\n\{l2_unpub}\n\{l3}")],
  }

  // AUTO-1 mixed faults: restores published e1, rebuilds missing manifest & damaged receipts (last!),
  // fixes missing line ending, and leaves unpublished e2 waiting for the user!
  let plan_auto = @workflow_ledger.plan_ledger_repair(
    rp_input(folder, shared=Available(snap), mode=Automatic),
  )
  assert_true(plan_auto.can_confirm())
  assert_eq(plan_auto.result.records_restored, 1)
  assert_eq(plan_auto.result.records_set_aside, 0)
  // Receipts change MUST be last in file_changes (`SAFE-1`).
  assert_eq(
    plan_auto.file_changes[plan_auto.file_changes.length() - 1].slot(),
    ReceiptsFile,
  )
  // Rebuilt receipts reconnect both published records (f-m1 at seq 1 and f-m3 at seq 3)!
  guard plan_auto.file_changes[plan_auto.file_changes.length() - 1]
    is WriteFile(after_bytes=rec_bytes, ..) else {
    fail("expected receipts WriteFile")
  }
  let rebuilt_recs = @workflow_ledger.decode_export_receipts_json(
    @json.parse(@utf8.decode(rec_bytes)),
  )
  let mapped_fids : Array[String] = []
  for r in rebuilt_recs {
    for ent in r.entries() {
      mapped_fids.push(
        "\{ent.local_fact_id().as_str()}@\{ent.local_sequence()}",
      )
    }
  }
  assert_eq(mapped_fids, ["f-m1@1", "f-m3@3"])
  // Line 2 still waits as DamagedRecord for the user.
  assert_eq(plan_auto.check_after.findings().length(), 1)
  assert_true(plan_auto.check_after.findings()[0] is DamagedRecord(..))

  // Preview digest stability: same folder & choices at different time/repair_id -> SAME digest.
  let p1 = @workflow_ledger.plan_ledger_repair(
    rp_input(
      folder,
      shared=Available(snap),
      repair_id="rep-a",
      recorded_at=rp_ts(1000L),
    ),
  )
  let p2 = @workflow_ledger.plan_ledger_repair(
    rp_input(
      folder,
      shared=Available(snap),
      repair_id="rep-b",
      recorded_at=rp_ts(99999L),
    ),
  )
  assert_eq(p1.preview_digest, p2.preview_digest)

  // Changing any file byte changes preview_digest!
  let changed_folder : @workflow_ledger.LedgerFolder = {
    ..folder,
    streams: [stream_file("g_links", "\{l1_trunc}\n\{l2_unpub}x\n\{l3}")],
  }
  let p3 = @workflow_ledger.plan_ledger_repair(
    rp_input(
      changed_folder,
      shared=Available(snap),
      repair_id="rep-a",
      recorded_at=rp_ts(1000L),
    ),
  )
  assert_not_eq(p1.preview_digest, p3.preview_digest)
  ignore(e2)
}

///|
test "corrects misplaced record, incomplete group, repeated identifier, missing gap, and restores published discovery start" {
  let e1 = rp_link_event("f-c1", "lnk-c1", "WI-1", "beta", 1000L)
  let e2 = rp_link_event("f-c2", "lnk-c2", "WI-2", "beta", 2000L)
  let e3 = rp_link_event("f-c3", "lnk-c3", "WI-3", "beta", 3000L)
  let l1 = rp_link_line(1L, e1, global=1L)
  let l2 = rp_link_line(2L, e2, global=2L)
  let l3 = rp_link_line(3L, e3, global=3L)

  // 1. Misplaced record (order 1, 3, 2): relocated into sorted order keeping exact bytes.
  let folder_misplaced : @workflow_ledger.LedgerFolder = {
    project: rp_project(),
    description: Some(@utf8.encode(good_description)),
    receipts: None,
    streams: [stream_file("g_links", "\{l1}\n\{l3}\n\{l2}\n")],
  }
  let plan_misplaced = @workflow_ledger.plan_ledger_repair(
    rp_input(folder_misplaced),
  )
  assert_true(plan_misplaced.can_confirm())
  assert_eq(plan_misplaced.check_after.findings(), [])
  assert_eq(plan_misplaced.result.active_links.length(), 3)

  // 2. MissingRecords gap (positions 1 and 3, missing 2): inserts marker at position 2.
  let folder_gap : @workflow_ledger.LedgerFolder = {
    project: rp_project(),
    description: Some(@utf8.encode(good_description)),
    receipts: None,
    streams: [stream_file("g_links", "\{l1}\n\{l3}\n")],
  }
  let plan_gap = @workflow_ledger.plan_ledger_repair(rp_input(folder_gap))
  assert_true(plan_gap.can_confirm())
  assert_eq(plan_gap.check_after.findings(), [])
  assert_eq(plan_gap.result.records_set_aside, 1)
  assert_eq(plan_gap.result.active_links.length(), 2)

  // 3. Repeated technical identifier (line 2 shares event_id with line 1): re-encoded uniquely.
  let l2_dup_id = l2.replace(old="ev-links-2", new="ev-links-1")
  let folder_reid : @workflow_ledger.LedgerFolder = {
    project: rp_project(),
    description: Some(@utf8.encode(good_description)),
    receipts: None,
    streams: [stream_file("g_links", "\{l1}\n\{l2_dup_id}\n\{l3}\n")],
  }
  let plan_reid = @workflow_ledger.plan_ledger_repair(rp_input(folder_reid))
  assert_true(plan_reid.can_confirm())
  assert_eq(plan_reid.check_after.findings(), [])
  assert_eq(plan_reid.result.active_links.length(), 3)

  // 4. Published first record of discovery damaged -> restores position 1 and keeps all revisions!
  let did = @workflow_ledger.DiscoveryId("restorable-idea")
  let d1_ev = @workflow_ledger.WorkflowLedgerEvent::DiscoveryRecorded(
    fact_id=@workflow_ledger.FactId("fd-start-1"),
    project=rp_project(),
    discovery_id=did,
    title=@workflow_ledger.DiscoveryTitle("Restorable Idea"),
    producer=@workflow_ledger.ProducerRef("pm:alex"),
    source_ref=@workflow_ledger.SourceRef("kb/restorable.md"),
    rationale=@workflow_ledger.Rationale("Start"),
    recorded_at=rp_ts(1000L),
  )
  let d2_ev = @workflow_ledger.WorkflowLedgerEvent::RevisionRecorded(
    fact_id=@workflow_ledger.FactId("fd-start-2"),
    revision=@workflow_ledger.RevisionNumber(1),
    supersedes=None,
    intent_uri=None,
    source_ref=@workflow_ledger.SourceRef("kb/restorable.md"),
    source_digest=@workflow_ledger.SourceDigest("fnv1a64:0123456789abcdef:10"),
    status=Draft,
    producer=@workflow_ledger.ProducerRef("pm:alex"),
    rationale=@workflow_ledger.Rationale("Draft"),
    recorded_at=rp_ts(2000L),
  )
  let (disc_snap, disc_receipts) = rp_publish_snapshot(
    [
      (
        did,
        [
          @workflow_ledger.StoredLedgerEvent(
            sequence=1L,
            recorded_at=rp_ts(1000L),
            event=d1_ev,
          ),
        ],
      ),
    ],
    [],
  )
  let dl2 = rp_disc_line("restorable-idea", 2L, d2_ev)
  let folder_disc_restore : @workflow_ledger.LedgerFolder = {
    project: rp_project(),
    description: Some(@utf8.encode(good_description)),
    receipts: Some(disc_receipts),
    streams: [
      stream_file(
        @workflow_ledger.discovery_stream_name(did),
        "{\"v\":1,\"cut\n\{dl2}\n",
      ),
    ],
  }
  let plan_disc_restore = @workflow_ledger.plan_ledger_repair(
    rp_input(folder_disc_restore, shared=Available(disc_snap)),
  )
  assert_true(plan_disc_restore.can_confirm())
  assert_eq(plan_disc_restore.check_after.findings(), [])
  assert_eq(plan_disc_restore.result.records_restored, 1)
  assert_eq(plan_disc_restore.result.set_aside_discoveries, [])
  assert_eq(plan_disc_restore.result.discoveries.length(), 1)
  assert_eq(plan_disc_restore.result.discoveries[0].revision_count, 1)
}

///|
test "P1-2 & M2: removing an unended trailing duplicate preserves newline on preceding line and keeps unfinished tail bytes verbatim" {
  let e1 = rp_link_event("f-e1", "l-e1", "w-1", "ms-1", 1000L)
  let e2 = rp_link_event("f-e2", "l-e2", "w-2", "ms-1", 2000L)
  let l1 = rp_link_line(1L, e1, global=1L)
  let l2 = rp_link_line(2L, e2, global=2L)

  // Case 1 (P1-2): line 3 is a RepeatedLine duplicate of line 2 WITHOUT trailing '\n'.
  // Removing line 3 leaves line 2 as the final line; line 2 MUST keep its trailing '\n'!
  let folder_unended_dup : @workflow_ledger.LedgerFolder = {
    project: rp_project(),
    description: Some(@utf8.encode(good_description)),
    receipts: None,
    streams: [stream_file("g_links", "\{l1}\n\{l2}\n\{l2}")],
  }
  let plan_dup = @workflow_ledger.plan_ledger_repair(
    rp_input(folder_unended_dup, mode=Interactive),
  )
  assert_true(plan_dup.can_confirm())
  assert_eq(plan_dup.check_after.findings(), [])
  guard plan_dup.file_changes is [WriteFile(after_bytes~, ..)] else {
    fail("expected single stream WriteFile")
  }
  assert_eq(@utf8.decode(after_bytes), "\{l1}\n\{l2}\n")

  // Case 2 (M2): RepeatedLine at line 2 PLUS a trailing UnfinishedWrite fragment at EOF.
  // Repair removes the repeated line and preserves the raw unfinished tail bytes verbatim!
  let tail = "{\"v\":1,\"cut_tail"
  let folder_tail : @workflow_ledger.LedgerFolder = {
    project: rp_project(),
    description: Some(@utf8.encode(good_description)),
    receipts: None,
    streams: [stream_file("g_links", "\{l1}\n\{l1}\n\{l2}\n\{tail}")],
  }
  let plan_tail = @workflow_ledger.plan_ledger_repair(
    rp_input(folder_tail, mode=Interactive),
  )
  assert_true(plan_tail.can_confirm())
  guard plan_tail.file_changes is [WriteFile(after_bytes=tail_bytes, ..)] else {
    fail("expected single stream WriteFile")
  }
  assert_eq(@utf8.decode(tail_bytes), "\{l1}\n\{l2}\n\{tail}")
}

///|
test "P1-3: IncompleteGroup combined with MissingRecords produces a clean post-repair check" {
  let e1 = rp_link_event("f-ig1", "l-ig1", "w-1", "ms-1", 1000L)
  let e3 = rp_link_event("f-ig3", "l-ig3", "w-3", "ms-1", 3000L)
  let e4 = rp_link_event("f-ig4", "l-ig4", "w-4", "ms-1", 4000L)
  // Positions 1 (part 1/3) and 3 (part 3/3) present, position 2 (part 2/3) missing,
  // followed by position 4 (so the group is IncompleteGroup, not UnfinishedWrite).
  let l1 = rp_link_line(1L, e1, global=1L, batch=(0, 3))
  let l3 = rp_link_line(3L, e3, global=3L, batch=(2, 3))
  let l4 = rp_link_line(4L, e4, global=4L)
  let folder : @workflow_ledger.LedgerFolder = {
    project: rp_project(),
    description: Some(@utf8.encode(good_description)),
    receipts: None,
    streams: [stream_file("g_links", "\{l1}\n\{l3}\n\{l4}\n")],
  }
  let plan = @workflow_ledger.plan_ledger_repair(rp_input(folder))
  assert_true(plan.can_confirm())
  assert_eq(plan.check_after.findings(), [])
  assert_eq(plan.result.records_set_aside, 1)
}

///|
test "P1-6 & M2: preview digest binds interactive producer, and unmatched or invalid choices block confirmation" {
  let e1 = rp_link_event("f-d1", "l-d1", "w-1", "ms-1", 1000L)
  let l1 = rp_link_line(1L, e1, global=1L)
  let fname = stream_file_name("g_links")
  let folder : @workflow_ledger.LedgerFolder = {
    project: rp_project(),
    description: Some(@utf8.encode(good_description)),
    receipts: None,
    streams: [stream_file("g_links", "\{l1}\n\{l1}\n")],
  }
  let p_a = @workflow_ledger.plan_ledger_repair({
    ..rp_input(folder, mode=Interactive),
    producer: @workflow_ledger.ProducerRef("user:alice"),
  })
  let p_b = @workflow_ledger.plan_ledger_repair({
    ..rp_input(folder, mode=Interactive),
    producer: @workflow_ledger.ProducerRef("user:bob"),
  })
  assert_not_eq(p_a.preview_digest, p_b.preview_digest)

  // Unmatched choice target blocks confirmation.
  let p_unmatched = @workflow_ledger.plan_ledger_repair(
    rp_input(folder, choices=[
      {
        target: StreamLine(file=fname, line=99),
        decision: RemoveLine,
        treat_newer_as_damaged: false,
      },
    ]),
  )
  assert_false(p_unmatched.can_confirm())
  assert_true(
    p_unmatched.blockers.iter().any(b => b.contains("does not match")),
  )

  // Invalid decision on RepeatedLine (Rebuild instead of RemoveLine/LeaveUnchanged) blocks confirmation.
  let p_bad_dec = @workflow_ledger.plan_ledger_repair(
    rp_input(folder, choices=[
      {
        target: StreamLine(file=fname, line=2),
        decision: Rebuild,
        treat_newer_as_damaged: false,
      },
    ]),
  )
  assert_false(p_bad_dec.can_confirm())
  assert_true(p_bad_dec.blockers.iter().any(b => b.contains("Only RemoveLine")))
}

///|
test "P2-1: Limit 1 rejects ambiguous receipts before history filter, duplicate restore in one stream is refused, and cross-clone LinkAdded normalizes project" {
  let other_proj = @app.ProjectId("urn:mc:proj:other-clone-9988")
  let from_other = @workflow_ledger.LedgerEntityRef::Effort(
    project=other_proj,
    effort_id=@workflow_ledger.EffortId("ep-x"),
    kind=Epic,
  )
  let to_other = @workflow_ledger.LedgerEntityRef::WorkItem(
    project=other_proj,
    work_item_id=@workflow_ledger.WorkItemKey("w-x"),
  )
  let e1 = @workflow_ledger.LedgerLinkEvent::LinkAdded(
    fact_id=@workflow_ledger.FactId("f-cross-1"),
    link_id=@workflow_ledger.LinkId("lnk-cross-1"),
    from_ref=from_other,
    to_ref=to_other,
    relation=ContributesTo,
    provenance=rp_prov("pm:alex", 1000L, "Cross-clone link"),
  )
  let e2 = rp_link_event("f-cross-2", "lnk-cross-2", "w-2", "ms-1", 2000L)
  let (snap, receipts_bytes) = rp_publish_snapshot([], [
    @workflow_ledger.StoredLinkEvent(
      sequence=1L,
      recorded_at=rp_ts(1000L),
      event=e1,
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=2L,
      recorded_at=rp_ts(2000L),
      event=e2,
    ),
  ])

  // 1. Cross-clone LinkAdded restored into rp_project() normalizes from_ref/to_ref project!
  let l2 = rp_link_line(2L, e2, global=2L)
  let folder_cross : @workflow_ledger.LedgerFolder = {
    project: rp_project(),
    description: Some(@utf8.encode(good_description)),
    receipts: Some(receipts_bytes),
    streams: [
      stream_file(
        "g_links",
        "{\"v\":1,\"stream_version\":1,\"fact_id\":\"f-cross-1\",\"cut\n\{l2}\n",
      ),
    ],
  }
  let plan_cross = @workflow_ledger.plan_ledger_repair(
    rp_input(folder_cross, shared=Available(snap)),
  )
  assert_true(plan_cross.can_confirm())
  assert_eq(plan_cross.check_after.findings(), [])
  assert_eq(plan_cross.result.records_restored, 1)
  assert_eq(plan_cross.result.active_links.length(), 2)
  assert_eq(
    plan_cross.result.active_links[0].from_ref().project(),
    rp_project(),
  )
  assert_eq(plan_cross.result.active_links[0].to_ref().project(), rp_project())

  // 2. Two damaged lines in the same stream referencing the same shared fact_id:
  // only the first restores; the second refuses duplicate restore and falls back to SetAside!
  let folder_dup_restore : @workflow_ledger.LedgerFolder = {
    project: rp_project(),
    description: Some(@utf8.encode(good_description)),
    receipts: None,
    streams: [
      stream_file(
        "g_links", "{\"v\":1,\"stream_version\":1,\"fact_id\":\"f-cross-2\",\"cut\n{\"v\":1,\"stream_version\":2,\"fact_id\":\"f-cross-2\",\"cut\n",
      ),
    ],
  }
  let plan_dup_restore = @workflow_ledger.plan_ledger_repair(
    rp_input(folder_dup_restore, shared=Available(snap)),
  )
  assert_true(plan_dup_restore.can_confirm())
  assert_eq(plan_dup_restore.check_after.findings(), [])
  assert_eq(plan_dup_restore.result.records_restored, 1)
  assert_eq(plan_dup_restore.result.records_set_aside, 1)

  // 3. Limit 1: two distinct receipts claim (g_links, 1), even though the second
  // export_event_id is NOT in published_history -> restore MUST be refused!
  let orig_recs = @workflow_ledger.decode_export_receipts_json(
    @json.parse(@utf8.decode(receipts_bytes)),
  )
  let r0 = orig_recs[0]
  let extra_entry = @workflow_ledger.ExportMappingEntry(
    export_event_id="ghost-export-id-99",
    local_stream="g_links",
    local_sequence=1L,
    local_fact_id=@workflow_ledger.FactId("f-ghost-99"),
  )
  let entries_with_ghost = r0.entries().iter().collect()
  entries_with_ghost.push(extra_entry)
  let ambig_rec = @workflow_ledger.ExportReceiptRecord(
    export_id=r0.export_id(),
    stream_id=r0.stream_id(),
    branch=r0.branch(),
    selection_digest=r0.selection_digest(),
    entries=ReadOnlyArray::from_array(entries_with_ghost),
    state=r0.state(),
  )
  let ambig_receipts = @utf8.encode(
    "\{@workflow_ledger.encode_export_receipts_json([ambig_rec]).stringify()}\n",
  )
  let folder_ambig : @workflow_ledger.LedgerFolder = {
    project: rp_project(),
    description: Some(@utf8.encode(good_description)),
    receipts: Some(ambig_receipts),
    streams: [
      stream_file("g_links", "{\"v\":1,\"stream_version\":1,\"cut\n\{l2}\n"),
    ],
  }
  let plan_ambig = @workflow_ledger.plan_ledger_repair(
    rp_input(folder_ambig, shared=Available(snap)),
  )
  assert_eq(plan_ambig.result.records_restored, 0)
  assert_eq(plan_ambig.result.records_set_aside, 1)
  assert_true(
    plan_ambig.items[0].notes
    .iter()
    .any(n => n.contains("different shared records")),
  )
}

///|
test "P1-5: unmatched receipt does not fall through to hints.fact_id and disagreeing relation refuses restore" {
  let e1 = rp_link_event("f-u1", "l-u1", "w-1", "ms-1", 1000L)
  let e2 = rp_link_event("f-u2", "l-u2", "w-2", "ms-1", 2000L)
  let (snap, receipts_bytes) = rp_publish_snapshot([], [
    @workflow_ledger.StoredLinkEvent(
      sequence=1L,
      recorded_at=rp_ts(1000L),
      event=e1,
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=2L,
      recorded_at=rp_ts(2000L),
      event=e2,
    ),
  ])
  let l2 = rp_link_line(2L, e2, global=2L)
  // 1. Receipt claims (g_links, 1) -> ghost-export-id not in history; damaged
  //    line contains readable fact_id `f-u1` (which IS in history). Must refuse!
  let orig_recs = @workflow_ledger.decode_export_receipts_json(
    @json.parse(@utf8.decode(receipts_bytes)),
  )
  let r0 = orig_recs[0]
  let ghost_rec = @workflow_ledger.ExportReceiptRecord(
    export_id=r0.export_id(),
    stream_id=r0.stream_id(),
    branch=r0.branch(),
    selection_digest=r0.selection_digest(),
    entries=[
      @workflow_ledger.ExportMappingEntry(
        export_event_id="ghost-only-1",
        local_stream="g_links",
        local_sequence=1L,
        local_fact_id=@workflow_ledger.FactId("f-absent-1"),
      ),
    ],
    state=r0.state(),
  )
  let ghost_receipts = @utf8.encode(
    "\{@workflow_ledger.encode_export_receipts_json([ghost_rec]).stringify()}\n",
  )
  let folder_ghost : @workflow_ledger.LedgerFolder = {
    project: rp_project(),
    description: Some(@utf8.encode(good_description)),
    receipts: Some(ghost_receipts),
    streams: [
      stream_file(
        "g_links",
        "{\"v\":1,\"stream_version\":1,\"fact_id\":\"f-u1\",\"cut\n\{l2}\n",
      ),
    ],
  }
  let plan_ghost = @workflow_ledger.plan_ledger_repair(
    rp_input(folder_ghost, shared=Available(snap)),
  )
  assert_eq(plan_ghost.result.records_restored, 0)
  assert_eq(plan_ghost.result.records_set_aside, 1)

  // 2. Disagreeing readable `relation` ("ExecutesFor" vs shared "ContributesTo") refuses restore!
  let folder_rel : @workflow_ledger.LedgerFolder = {
    project: rp_project(),
    description: Some(@utf8.encode(good_description)),
    receipts: Some(receipts_bytes),
    streams: [
      stream_file(
        "g_links",
        "{\"v\":1,\"stream_version\":1,\"fact_id\":\"f-u1\",\"relation\":\"ExecutesFor\",\"cut\n\{l2}\n",
      ),
    ],
  }
  let plan_rel = @workflow_ledger.plan_ledger_repair(
    rp_input(folder_rel, shared=Available(snap)),
  )
  assert_eq(plan_rel.result.records_restored, 0)
  assert_eq(plan_rel.result.records_set_aside, 1)
  assert_true(plan_rel.items[0].notes.iter().any(n => n.contains("relation")))
}

///|
test "P2-2 & P2-4: dual EventIdentifier+GlobalPosition collision repairs cleanly in one pass and CRLF untouched lines keep exact bytes" {
  let e1 = rp_link_event("f-c1", "l-c1", "w-1", "ms-1", 1000L)
  let e2 = rp_link_event("f-c2", "l-c2", "w-2", "ms-1", 2000L)
  let e3 = rp_link_event("f-c3", "l-c3", "w-3", "ms-1", 3000L)
  let l1 = rp_link_line(1L, e1, global=1L)
  // Line 2 collides with line 1 on BOTH event_id AND global_position!
  let l2_both = rp_link_line(2L, e2, global=1L).replace(
    old="ev-links-2",
    new="ev-links-1",
  )
  let l3 = rp_link_line(3L, e3, global=3L)
  let folder_both : @workflow_ledger.LedgerFolder = {
    project: rp_project(),
    description: Some(@utf8.encode(good_description)),
    receipts: None,
    streams: [stream_file("g_links", "\{l1}\n\{l2_both}\n\{l3}\n")],
  }
  let plan_both = @workflow_ledger.plan_ledger_repair(rp_input(folder_both))
  assert_true(plan_both.can_confirm())
  assert_eq(plan_both.check_after.findings(), [])
  assert_eq(plan_both.result.active_links.length(), 3)

  // P2-4: CRLF stream file where line 2 is damaged -> untouched lines 1 and 3
  // retain exact `\r\n` bytes after repair!
  let folder_crlf : @workflow_ledger.LedgerFolder = {
    project: rp_project(),
    description: Some(@utf8.encode(good_description)),
    receipts: None,
    streams: [stream_file("g_links", "\{l1}\r\n{\"v\":1,\"cut\r\n\{l3}\r\n")],
  }
  let plan_crlf = @workflow_ledger.plan_ledger_repair(rp_input(folder_crlf))
  assert_true(plan_crlf.can_confirm())
  assert_eq(plan_crlf.check_after.findings(), [])
  guard plan_crlf.file_changes is [WriteFile(after_bytes~, ..)] else {
    fail("expected single stream WriteFile")
  }
  let out_text = @utf8.decode(after_bytes)
  assert_true(out_text.has_prefix("\{l1}\r\n"))
  assert_true(out_text.has_suffix("\{l3}\r\n"))
}

///|
test "P1-3, P1-4 & P2-1: IncompleteGroup+RepeatedIdentifier composes cleanly, RepeatedIdentifier never overwrites DamagedRecord, and earlier PossiblyNewer blocks SetDiscoveryAside" {
  let e1 = rp_link_event("f-cg1", "l-cg1", "w-1", "ms-1", 1000L)
  let e2 = rp_link_event("f-cg2", "l-cg2", "w-2", "ms-1", 2000L)
  let e3 = rp_link_event("f-cg3", "l-cg3", "w-3", "ms-1", 3000L)
  let e4 = rp_link_event("f-cg4", "l-cg4", "w-4", "ms-1", 4000L)

  // 1. P1-3: Line 2 is the FIRST line of an IncompleteGroup (batch 0/3, 1/3, missing 2/3)
  //    AND shares event_id with line 1 -> single pass fixes BOTH without clobbering!
  let l1 = rp_link_line(1L, e1, global=1L)
  let l2 = rp_link_line(2L, e2, global=2L, batch=(0, 3)).replace(
    old="ev-links-2",
    new="ev-links-1",
  )
  let l3 = rp_link_line(3L, e3, global=3L, batch=(1, 3))
  let l4 = rp_link_line(5L, e4, global=5L)
  let folder_ig_reid : @workflow_ledger.LedgerFolder = {
    project: rp_project(),
    description: Some(@utf8.encode(good_description)),
    receipts: None,
    streams: [stream_file("g_links", "\{l1}\n\{l2}\n\{l3}\n\{l4}\n")],
  }
  let plan_ig_reid = @workflow_ledger.plan_ledger_repair(
    rp_input(folder_ig_reid),
  )
  assert_true(plan_ig_reid.can_confirm())
  assert_eq(plan_ig_reid.check_after.findings(), [])
  assert_eq(plan_ig_reid.result.records_set_aside, 1)

  // 2. P1-4: Line 2 has a corrupt inner payload (`to_ref` broken) AND shares
  //    event_id with line 1 -> DamagedRecord replaces line 2 with a marker and
  //    RepeatedIdentifier MUST NOT overwrite the marker with the corrupt payload!
  let l2_corrupt = rp_link_line(2L, e2, global=2L)
    .replace(old="ev-links-2", new="ev-links-1")
    .replace(old="\"to_ref\":", new="\"bad_to_ref\":")
  let folder_dmg_reid : @workflow_ledger.LedgerFolder = {
    project: rp_project(),
    description: Some(@utf8.encode(good_description)),
    receipts: None,
    streams: [stream_file("g_links", "\{l1}\n\{l2_corrupt}\n")],
  }
  let plan_dmg_reid = @workflow_ledger.plan_ledger_repair(
    rp_input(folder_dmg_reid),
  )
  assert_true(plan_dmg_reid.can_confirm())
  assert_eq(plan_dmg_reid.check_after.findings(), [])
  assert_eq(plan_dmg_reid.result.records_set_aside, 1)

  // 3. P2-1: Discovery where line 1 is an unoverridden PossiblyNewer (v99) and
  //    line 2 is a DamagedRecord at position 1 -> SetDiscoveryAside MUST be blocked!
  let did = @workflow_ledger.DiscoveryId("newer-before-dmg")
  let d1_ev = @workflow_ledger.WorkflowLedgerEvent::DiscoveryRecorded(
    fact_id=@workflow_ledger.FactId("fd-newer-1"),
    project=rp_project(),
    discovery_id=did,
    title=@workflow_ledger.DiscoveryTitle("Newer Before Damaged"),
    producer=@workflow_ledger.ProducerRef("pm:alex"),
    source_ref=@workflow_ledger.SourceRef("kb/newer.md"),
    rationale=@workflow_ledger.Rationale("Start"),
    recorded_at=rp_ts(1000L),
  )
  let d2_ev = @workflow_ledger.WorkflowLedgerEvent::RevisionRecorded(
    fact_id=@workflow_ledger.FactId("fd-newer-2"),
    revision=@workflow_ledger.RevisionNumber(1),
    supersedes=None,
    intent_uri=None,
    source_ref=@workflow_ledger.SourceRef("kb/newer.md"),
    source_digest=@workflow_ledger.SourceDigest("fnv1a64:0123456789abcdef:10"),
    status=Draft,
    producer=@workflow_ledger.ProducerRef("pm:alex"),
    rationale=@workflow_ledger.Rationale("Draft"),
    recorded_at=rp_ts(2000L),
  )
  let d3_ev = @workflow_ledger.WorkflowLedgerEvent::RevisionRecorded(
    fact_id=@workflow_ledger.FactId("fd-newer-3"),
    revision=@workflow_ledger.RevisionNumber(2),
    supersedes=None,
    intent_uri=None,
    source_ref=@workflow_ledger.SourceRef("kb/newer.md"),
    source_digest=@workflow_ledger.SourceDigest("fnv1a64:0123456789abcdef:20"),
    status=Draft,
    producer=@workflow_ledger.ProducerRef("pm:alex"),
    rationale=@workflow_ledger.Rationale("Draft 2"),
    recorded_at=rp_ts(3000L),
  )
  let newer_line = rp_disc_line("newer-before-dmg", 2L, d2_ev).replace(
    old="\"v\":1",
    new="\"v\":99",
  )
  let d1_damaged = rp_disc_line("newer-before-dmg", 1L, d1_ev).replace(
    old="\"title\":",
    new="\"bad_title\":",
  )
  let d3_line = rp_disc_line("newer-before-dmg", 3L, d3_ev)
  let folder_newer : @workflow_ledger.LedgerFolder = {
    project: rp_project(),
    description: Some(@utf8.encode(good_description)),
    receipts: None,
    streams: [
      stream_file(
        @workflow_ledger.discovery_stream_name(did),
        "\{newer_line}\n\{d1_damaged}\n\{d3_line}\n",
      ),
    ],
  }
  let plan_newer = @workflow_ledger.plan_ledger_repair(rp_input(folder_newer))
  assert_false(plan_newer.can_confirm())
  assert_true(plan_newer.blockers.iter().any(b => b.contains("newer version")))
}

///|
test "RPR-2 Limit 3: readable semantic disagreements refuse automatic and interactive restore" {
  let e1 = rp_link_event("f-s1", "lnk-s1", "WI-1", "beta", 1000L)
  let e2 = rp_link_event("f-s2", "lnk-s2", "WI-2", "beta", 2000L)
  let e3 = rp_effort_event("f-s3", "camp-1", "Q1 Campaign", 3000L)
  let e4 : @workflow_ledger.LedgerLinkEvent = ObservationRecorded(
    fact_id=try! @workflow_ledger.FactId("f-s4"),
    observation=OutcomeAssessed(
      subject=Milestone(
        project=rp_project(),
        milestone_id=try! @workflow_ledger.MilestoneId("beta"),
      ),
      status=Achieved,
      summary=try! @workflow_ledger.Rationale("Shipped"),
    ),
    provenance=rp_prov("pm:alex", 4000L, "Milestone assessed"),
  )
  let e5 : @workflow_ledger.LedgerLinkEvent = FactCorrected(
    fact_id=try! @workflow_ledger.FactId("f-s5"),
    corrects_fact=try! @workflow_ledger.FactId("f-s1"),
    resolution=Superseded,
    provenance=rp_prov("pm:alex", 5000L, "Superseded"),
  )
  let did = try! @workflow_ledger.DiscoveryId("sem-check")
  let d1 = @workflow_ledger.WorkflowLedgerEvent::DiscoveryRecorded(
    fact_id=try! @workflow_ledger.FactId("fd-s1"),
    project=rp_project(),
    discovery_id=did,
    title=try! @workflow_ledger.DiscoveryTitle("Semantic Check"),
    producer=try! @workflow_ledger.ProducerRef("pm:alex"),
    source_ref=try! @workflow_ledger.SourceRef("kb/sem.md"),
    rationale=try! @workflow_ledger.Rationale("Initial"),
    recorded_at=rp_ts(1000L),
  )
  let stored_links : ReadOnlyArray[@workflow_ledger.StoredLinkEvent] = [
    @workflow_ledger.StoredLinkEvent(
      sequence=1L,
      recorded_at=rp_ts(1000L),
      event=e1,
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=2L,
      recorded_at=rp_ts(2000L),
      event=e2,
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=3L,
      recorded_at=rp_ts(3000L),
      event=e3,
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=4L,
      recorded_at=rp_ts(4000L),
      event=e4,
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=5L,
      recorded_at=rp_ts(5000L),
      event=e5,
    ),
  ]
  let stored_disc : ReadOnlyArray[@workflow_ledger.StoredLedgerEvent] = [
    @workflow_ledger.StoredLedgerEvent(
      sequence=1L,
      recorded_at=rp_ts(1000L),
      event=d1,
    ),
  ]
  let (snap, receipts_bytes) = rp_publish_snapshot(
    [(did, stored_disc)],
    stored_links,
  )
  let l1 = rp_link_line(1L, e1)
  let l2 = rp_link_line(2L, e2)
  let l3 = rp_link_line(3L, e3)
  let l4 = rp_link_line(4L, e4)
  let l5 = rp_link_line(5L, e5)
  let dl1 = rp_disc_line("sem-check", 1L, d1)

  let corrupt_observed_at = (line : String, offset_ms : Int64) => {
    line.replace(
      old="\"observed_at\":\"\{rp_ts(offset_ms).to_int64()}\"",
      new="\"observed_at\":\"not-a-timestamp\"",
    )
  }

  let check_refused_auto = (
    streams : ReadOnlyArray[@workflow_ledger.StreamFile],
    label : String,
  ) => {
    let folder : @workflow_ledger.LedgerFolder = {
      project: rp_project(),
      description: Some(@utf8.encode(good_description)),
      receipts: Some(receipts_bytes),
      streams,
    }
    let auto_plan = @workflow_ledger.plan_ledger_repair(
      rp_input(folder, shared=Available(snap), mode=Automatic),
    )
    assert_eq((label, auto_plan.result.records_restored), (label, 0))
    assert_eq(auto_plan.items.length(), 1)
    assert_eq(auto_plan.items[0].selected, LeaveUnchanged)
    assert_true(auto_plan.file_changes.is_empty())
    assert_false(auto_plan.can_confirm())
    assert_false(
      auto_plan.items[0].available_options
      .iter()
      .any(o => o is RestoreOption(..)),
    )
    let inter_plan = @workflow_ledger.plan_ledger_repair(
      rp_input(folder, shared=Available(snap), mode=Interactive),
    )
    assert_eq(inter_plan.result.records_restored, 0)
    assert_false(
      inter_plan.items[0].available_options
      .iter()
      .any(o => o is RestoreOption(..)),
    )
    assert_true(
      inter_plan.items[0].notes.iter().any(n => n.contains("disagrees")),
    )
    ignore(label)
  }

  // Positive control: matching fields + malformed observed_at DOES auto-restore.
  let l2_only_bad_ts = corrupt_observed_at(l2, 2000L)
  assert_not_eq(l2_only_bad_ts, l2)
  let folder_ok : @workflow_ledger.LedgerFolder = {
    project: rp_project(),
    description: Some(@utf8.encode(good_description)),
    receipts: Some(receipts_bytes),
    streams: [
      stream_file("g_links", "\{l1}\n\{l2_only_bad_ts}\n\{l3}\n\{l4}\n\{l5}\n"),
    ],
  }
  let auto_ok = @workflow_ledger.plan_ledger_repair(
    rp_input(folder_ok, shared=Available(snap), mode=Automatic),
  )
  assert_eq(auto_ok.result.records_restored, 1)
  assert_eq(auto_ok.items[0].selected, Restore)

  // 1. LinkAdded with intact different `to_ref` and malformed provenance timestamp.
  let l2_diff_to = corrupt_observed_at(l2, 2000L).replace(
    old="\"milestone_id\":\"beta\"",
    new="\"milestone_id\":\"gamma\"",
  )
  assert_not_eq(l2_diff_to, l2_only_bad_ts)
  check_refused_auto(
    [stream_file("g_links", "\{l1}\n\{l2_diff_to}\n\{l3}\n\{l4}\n\{l5}\n")],
    "LinkAdded to_ref",
  )

  // 2. LinkAdded with intact different `from_ref` and malformed provenance timestamp.
  let l2_diff_from = corrupt_observed_at(l2, 2000L).replace(
    old="\"work_item_id\":\"WI-2\"",
    new="\"work_item_id\":\"WI-99\"",
  )
  check_refused_auto(
    [stream_file("g_links", "\{l1}\n\{l2_diff_from}\n\{l3}\n\{l4}\n\{l5}\n")],
    "LinkAdded from_ref",
  )

  // 3. Truncated LinkAdded line with intact different `to_ref` before the cut.
  let l2_diff_trunc_base = l2.replace(
    old="\"milestone_id\":\"beta\"",
    new="\"milestone_id\":\"gamma\"",
  )
  let cut_at = l2_diff_trunc_base.find("\"observed_at\"").unwrap()
  let l2_diff_trunc = l2_diff_trunc_base[:cut_at + 18].to_owned()
  check_refused_auto(
    [stream_file("g_links", "\{l1}\n\{l2_diff_trunc}\n\{l3}\n\{l4}\n\{l5}\n")],
    "LinkAdded truncated to_ref",
  )

  // 4. LinkAdded with intact different `observed_at` timestamp and empty rationale.
  let l2_diff_ts = l2
    .replace(
      old="\"observed_at\":\"\{rp_ts(2000L).to_int64()}\"",
      new="\"observed_at\":\"\{rp_ts(9999L).to_int64()}\"",
    )
    .replace(old="\"rationale\":\"Work for beta\"", new="\"rationale\":\"\"")
  assert_not_eq(l2_diff_ts, l2)
  check_refused_auto(
    [stream_file("g_links", "\{l1}\n\{l2_diff_ts}\n\{l3}\n\{l4}\n\{l5}\n")],
    "LinkAdded observed_at",
  )

  // 5. EffortRegistered with intact different `effort_kind` and malformed timestamp.
  let l3_diff_kind = corrupt_observed_at(l3, 3000L).replace(
    old="\"effort_kind\":\"Campaign\"",
    new="\"effort_kind\":\"Epic\"",
  )
  assert_not_eq(l3_diff_kind, corrupt_observed_at(l3, 3000L))
  check_refused_auto(
    [stream_file("g_links", "\{l1}\n\{l2}\n\{l3_diff_kind}\n\{l4}\n\{l5}\n")],
    "EffortRegistered effort_kind",
  )

  // 6. ObservationRecorded with intact different observation and malformed timestamp.
  let l4_diff_obs = corrupt_observed_at(l4, 4000L).replace(
    old="\"status\":\"Achieved\"",
    new="\"status\":\"NotAchieved\"",
  )
  assert_not_eq(l4_diff_obs, corrupt_observed_at(l4, 4000L))
  check_refused_auto(
    [stream_file("g_links", "\{l1}\n\{l2}\n\{l3}\n\{l4_diff_obs}\n\{l5}\n")],
    "ObservationRecorded status",
  )

  // 7. FactCorrected with intact different resolution and malformed timestamp.
  let l5_diff_res = corrupt_observed_at(l5, 5000L).replace(
    old="\"resolution\":\"Superseded\"",
    new="\"resolution\":\"Retracted\"",
  )
  assert_not_eq(l5_diff_res, corrupt_observed_at(l5, 5000L))
  check_refused_auto(
    [stream_file("g_links", "\{l1}\n\{l2}\n\{l3}\n\{l4}\n\{l5_diff_res}\n")],
    "FactCorrected resolution",
  )

  // 8. DiscoveryRecorded with intact different `recorded_at` and empty title.
  let dl1_diff_ts = dl1
    .replace(
      old="\"recorded_at\":\"\{rp_ts(1000L).to_int64()}\"",
      new="\"recorded_at\":\"\{rp_ts(8888L).to_int64()}\"",
    )
    .replace(old="\"title\":\"Semantic Check\"", new="\"title\":\"\"")
  assert_not_eq(dl1_diff_ts, dl1)
  check_refused_auto(
    [
      stream_file(
        @workflow_ledger.discovery_stream_name(did),
        "\{dl1_diff_ts}\n",
      ),
    ],
    "DiscoveryRecorded recorded_at",
  )
}
