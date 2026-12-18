// Pure four-target tests for set-aside markers (`repair-ledger-records` Task 3.1,
// RPR-1, finding 1, finding 6).

///|
fn marker_test_ts(offset_ms : Int64) -> @app.UnixMillis {
  try! @app.UnixMillis(1_765_700_000_000L + offset_ms)
}

///|
fn marker_test_marker(
  id : String,
  offset_ms : Int64,
) -> @workflow_ledger.SetAsideMarker {
  @workflow_ledger.SetAsideMarker(
    repair_id=try! @workflow_ledger.RepairId(id),
    producer=try! @workflow_ledger.ProducerRef("user:alex"),
    reason=try! @workflow_ledger.Rationale("Record was damaged on disk"),
    recorded_at=marker_test_ts(offset_ms),
  )
}

///|
test "set-aside marker uses schema_version 2 across all three streams and refuses v1 or v3" {
  let marker = marker_test_marker("rep-001", 1000L)
  let disc_ev = @workflow_ledger.WorkflowLedgerEvent::RecordSetAside(marker~)
  let link_ev = @workflow_ledger.LedgerLinkEvent::RecordSetAside(marker~)
  let ret_ev = @workflow_ledger.LedgerRetentionEvent::RecordSetAside(marker~)

  assert_eq(@workflow_ledger.event_schema_version(disc_ev), 2)
  assert_eq(@workflow_ledger.link_event_schema_version(link_ev), 2)
  assert_eq(@workflow_ledger.retention_event_schema_version(ret_ev), 2)
  assert_eq(
    @workflow_ledger.event_type_name(disc_ev),
    @workflow_ledger.record_set_aside_event_type_name,
  )
  assert_eq(
    @workflow_ledger.link_event_type_name(link_ev),
    @workflow_ledger.record_set_aside_event_type_name,
  )

  let dj = @workflow_ledger.encode_event_json(disc_ev)
  let lj = @workflow_ledger.encode_link_event_json(link_ev)
  let rj = @workflow_ledger.encode_retention_event(ret_ev)
  assert_eq(dj, lj)
  assert_eq(lj, rj)
  assert_eq(@workflow_ledger.decode_event_json(dj), disc_ev)
  assert_eq(@workflow_ledger.decode_link_event_json(lj), link_ev)
  assert_eq(@workflow_ledger.decode_retention_event(rj), ret_ev)

  // Version 1 RecordSetAside is malformed; version 3 is a newer schema version.
  let raw = dj.stringify()
  let v1 = @json.parse(
    raw.replace(old="\"schema_version\":2", new="\"schema_version\":1"),
  )
  let v3 = @json.parse(
    raw.replace(old="\"schema_version\":2", new="\"schema_version\":3"),
  )
  let mut got_v1_malformed = false
  try ignore(@workflow_ledger.decode_event_json(v1)) catch {
    MalformedEnvelope(..) => got_v1_malformed = true
    _ => ()
  } noraise {
    _ => ()
  }
  assert_true(got_v1_malformed)

  let mut got_v3_unsupported = false
  try ignore(@workflow_ledger.decode_link_event_json(v3)) catch {
    UnsupportedSchemaVersion(found=3, supported=2) => got_v3_unsupported = true
    _ => ()
  } noraise {
    _ => ()
  }
  assert_true(got_v3_unsupported)

  let mut got_ret_v3 = false
  try ignore(@workflow_ledger.decode_retention_event(v3)) catch {
    UnsupportedSchemaVersion(found=3, supported=2) => got_ret_v3 = true
    _ => ()
  } noraise {
    _ => ()
  }
  assert_true(got_ret_v3)

  // Marker line carries JSONL framing v=1 and outer event schema_version=2 so
  // v0.18.0 parses the line and reports a newer schema version instead of damage.
  let sid = @eventing.StreamId("g_links")
  let eid = @eventing.EventId("rep-001-pos-2")
  let line = @workflow_ledger.encode_set_aside_line(
    stream_id=sid,
    sequence=2L,
    global_position=2L,
    event_id=eid,
    marker~,
  )
  assert_true(line.contains("\"v\":1"))
  assert_true(line.contains("\"schema_version\":2"))
  assert_true(line.contains("\"RecordSetAside\""))
}

///|
test "marker at each index of a four-record group keeps all sibling bytes and passes check_ledger" {
  let proj = @app.ProjectId("urn:mc:proj:search-11223344")
  let sid = @eventing.StreamId("g_links")
  let make_link_line = (pos : Int32, batch_idx : Int32) => {
    let prov = @workflow_ledger.ObservationProvenance(
      producer=@workflow_ledger.ProducerRef("user:alex"),
      source=@workflow_ledger.SourceAuthorityId("mission-control"),
      source_revision=@workflow_ledger.SourceRevision("local"),
      observed_at=marker_test_ts(pos.to_int64() * 100L),
      rationale=@workflow_ledger.Rationale("Batch effort \{pos}"),
    )
    let ev = @workflow_ledger.LedgerLinkEvent::EffortRegistered(
      fact_id=@workflow_ledger.FactId("f-grp-\{pos}"),
      project=proj,
      effort_id=@workflow_ledger.EffortId("eff-\{pos}"),
      kind=Campaign,
      title=@workflow_ledger.DiscoveryTitle("Campaign \{pos}"),
      provenance=prov,
    )
    let stored = @eventing.StoredEvent(
      event_id=@eventing.EventId("ev-grp-\{pos}"),
      stream_id=sid,
      stream_version=@eventing.StreamVersion(pos.to_int64()),
      global_position=@eventing.GlobalPosition(pos.to_int64()),
      event_type=@eventing.EventType(@workflow_ledger.link_event_type_name(ev)),
      schema_version=@eventing.SchemaVersion(1),
      data=@eventing.Payload::Json(@workflow_ledger.encode_link_event_json(ev)),
      metadata=@eventing.EventMetadata::empty(),
      recorded_at=@eventing.Timestamp(
        marker_test_ts(pos.to_int64() * 100L).to_int64(),
      ),
    )
    @jsonl.encode_event_line(
      stored,
      batch=@jsonl.BatchPosition(index=batch_idx, size=4),
    )
  }
  let base_lines : ReadOnlyArray[String] = [
    make_link_line(1, 0),
    make_link_line(2, 1),
    make_link_line(3, 2),
    make_link_line(4, 3),
  ]
  let manifest_bytes = @utf8.encode(good_description)
  for idx in [0, 1, 2, 3] {
    let pos = (idx + 1).to_int64()
    let lines = base_lines.iter().collect()
    let marker_line = @workflow_ledger.encode_set_aside_line(
      stream_id=sid,
      sequence=pos,
      global_position=pos,
      event_id=@eventing.EventId("ev-marker-\{pos}"),
      marker=marker_test_marker("rep-grp-\{idx}", 5000L),
      batch=@jsonl.BatchPosition(index=idx, size=4),
    )
    lines[idx] = marker_line
    // All other lines retain their exact byte text.
    for other in [0, 1, 2, 3] {
      if other != idx {
        assert_eq(lines[other], base_lines[other])
      }
    }
    let content = lines.join("\n") + "\n"
    let folder : @workflow_ledger.LedgerFolder = {
      project: proj,
      description: Some(manifest_bytes),
      streams: [stream_file("g_links", content)],
      receipts: None,
    }
    let check = @workflow_ledger.check_ledger(folder)
    assert_eq(check.findings(), [])
    assert_eq(check.records(), 4)
  }
}

///|
test "marker between records keeps positions, excludes itself from publication, and counts in reports and planning" {
  let proj = @app.ProjectId("urn:mc:proj:search-11223344")
  let disc_id = @workflow_ledger.DiscoveryId("offline-search")
  let marker_disc = marker_test_marker("rep-disc-2", 2000L)
  let marker_link = marker_test_marker("rep-link-12", 2500L)

  // Discovery stream: seq 1 DiscoveryRecorded, seq 2 RecordSetAside, seq 3 RevisionRecorded (Ready)
  let disc_events : ReadOnlyArray[@workflow_ledger.StoredLedgerEvent] = [
    @workflow_ledger.StoredLedgerEvent(
      sequence=1L,
      recorded_at=marker_test_ts(1000L),
      event=DiscoveryRecorded(
        fact_id=@workflow_ledger.FactId("f-d1"),
        project=proj,
        discovery_id=disc_id,
        title=@workflow_ledger.DiscoveryTitle("Offline Search"),
        producer=@workflow_ledger.ProducerRef("pm:alex"),
        source_ref=@workflow_ledger.SourceRef("kb/offline-search.md"),
        rationale=@workflow_ledger.Rationale("Initial discovery"),
        recorded_at=marker_test_ts(1000L),
      ),
    ),
    @workflow_ledger.StoredLedgerEvent(
      sequence=2L,
      recorded_at=marker_disc.recorded_at(),
      event=RecordSetAside(marker=marker_disc),
    ),
    @workflow_ledger.StoredLedgerEvent(
      sequence=3L,
      recorded_at=marker_test_ts(3000L),
      event=RevisionRecorded(
        fact_id=@workflow_ledger.FactId("f-d3"),
        revision=@workflow_ledger.RevisionNumber(2),
        supersedes=None,
        intent_uri=None,
        source_ref=@workflow_ledger.SourceRef("kb/offline-search.md"),
        source_digest=@workflow_ledger.SourceDigest(
          "fnv1a64:0123456789abcdef:42",
        ),
        status=Ready,
        producer=@workflow_ledger.ProducerRef("pm:alex"),
        rationale=@workflow_ledger.Rationale("Ready after set-aside"),
        recorded_at=marker_test_ts(3000L),
      ),
    ),
  ]
  let disc_state = @workflow_ledger.WorkflowLedgerState::fold_checked(
    disc_events[:],
  )
  assert_eq(disc_state.last_sequence(), 3L)
  assert_eq(disc_state.set_aside_markers().length(), 1)
  assert_eq(disc_state.set_aside_markers()[0].sequence(), 2L)
  assert_eq(disc_state.revisions().length(), 1)

  // Links stream: seq 11 LinkAdded, seq 12 RecordSetAside, seq 13 LinkAdded
  let prov11 = @workflow_ledger.ObservationProvenance(
    producer=@workflow_ledger.ProducerRef("pm:alex"),
    source=@workflow_ledger.SourceAuthorityId("mission-control"),
    source_revision=@workflow_ledger.SourceRevision("local"),
    observed_at=marker_test_ts(1100L),
    rationale=@workflow_ledger.Rationale("Link 11"),
  )
  let prov13 = @workflow_ledger.ObservationProvenance(
    producer=@workflow_ledger.ProducerRef("pm:alex"),
    source=@workflow_ledger.SourceAuthorityId("mission-control"),
    source_revision=@workflow_ledger.SourceRevision("local"),
    observed_at=marker_test_ts(1300L),
    rationale=@workflow_ledger.Rationale("Link 13"),
  )
  let link_events : ReadOnlyArray[@workflow_ledger.StoredLinkEvent] = [
    @workflow_ledger.StoredLinkEvent(
      sequence=11L,
      recorded_at=marker_test_ts(1100L),
      event=LinkAdded(
        fact_id=@workflow_ledger.FactId("f-l11"),
        link_id=@workflow_ledger.LinkId("lnk-11"),
        from_ref=Effort(
          project=proj,
          effort_id=@workflow_ledger.EffortId("camp-a"),
          kind=Campaign,
        ),
        to_ref=Milestone(
          project=proj,
          milestone_id=@workflow_ledger.MilestoneId("m1"),
        ),
        relation=ContributesTo,
        provenance=prov11,
      ),
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=12L,
      recorded_at=marker_link.recorded_at(),
      event=RecordSetAside(marker=marker_link),
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=13L,
      recorded_at=marker_test_ts(1300L),
      event=LinkAdded(
        fact_id=@workflow_ledger.FactId("f-l13"),
        link_id=@workflow_ledger.LinkId("lnk-13"),
        from_ref=Effort(
          project=proj,
          effort_id=@workflow_ledger.EffortId("camp-b"),
          kind=Campaign,
        ),
        to_ref=Milestone(
          project=proj,
          milestone_id=@workflow_ledger.MilestoneId("m1"),
        ),
        relation=ContributesTo,
        provenance=prov13,
      ),
    ),
  ]
  let link_state = @workflow_ledger.LedgerLinkState::fold_checked(
    proj,
    link_events[:],
  )
  assert_eq(link_state.last_sequence(), 13L)
  assert_eq(link_state.active_links().length(), 2)
  assert_eq(link_state.set_aside_markers().length(), 1)
  assert_eq(link_state.set_aside_markers()[0].sequence(), 12L)
  assert_eq(
    link_state.fact_sequence(@workflow_ledger.FactId("f-l11")),
    Some(11L),
  )
  assert_eq(
    link_state.fact_sequence(@workflow_ledger.FactId("f-l13")),
    Some(13L),
  )

  // Publication never exports markers and never lists them in excluded.
  assert_true(
    @workflow_ledger.project_discovery_event_for_export(
      RecordSetAside(marker=marker_disc),
    )
    is Err((PrivatePath, _)),
  )
  assert_true(
    @workflow_ledger.project_link_event_for_export(
      RecordSetAside(marker=marker_link),
    )
    is Err((PrivatePath, _)),
  )
  let plan = @workflow_ledger.plan_publication(
    project=proj,
    workspace=@app.WorkspaceId("urn:mc:ws:search-11223344"),
    branch=@workflow_ledger.JournalBranchName::default_branch(),
    selection=AllEligible,
    discoveries=[(disc_id, disc_events)],
    links=link_events,
    published_history=@journal.History::from_committed([]),
    pending_batches=[],
  )
  assert_eq(plan.excluded(), [])
  let exported_fact_ids : Array[String] = []
  for batch in plan.batches() {
    for fact in batch.facts() {
      exported_fact_ids.push(fact.local_fact_id().as_str())
      let raw = @utf8.decode(fact.payload_bytes())
      assert_false(raw.contains("RecordSetAside"))
      assert_false(raw.contains("rep-disc-2"))
      assert_false(raw.contains("rep-link-12"))
    }
  }
  assert_eq(exported_fact_ids, ["f-d1", "f-d3", "f-l11", "f-l13"])

  // Reports and planning data report total set-aside records (1 discovery + 1 link + 1 retention = 3)
  // and set-aside discoveries (2).
  let repair_state = @workflow_ledger.PrivateRepairState(
    set_aside_discoveries=2,
    retention_set_aside_records=1,
    last_revision=Some(Repaired(@workflow_ledger.RepairId("rep-link-12"))),
  )
  let bundle = @workflow_ledger.ReportSourceBundle::PrivateSources(
    project=proj,
    discoveries=[(disc_id, disc_events)],
    links=link_events,
    published_commit_id=None,
    published_history=None,
    pending_conflicts=[],
    repair_state~,
  )
  let verified_at = marker_test_ts(9000L)
  let handoffs = @workflow_ledger.build_handoffs_report(bundle, verified_at~)
  let progress = @workflow_ledger.build_progress_report(bundle, verified_at~)
  let outcomes = @workflow_ledger.build_outcomes_report(bundle, verified_at~)
  let history = @workflow_ledger.build_history_report(bundle, verified_at~)
  for
    f in [
      handoffs.freshness,
      progress.freshness,
      outcomes.freshness,
      history.freshness,
    ] {
    assert_eq(f.set_aside_records, 3)
    assert_eq(f.set_aside_discoveries, 2)
  }
  let marker_entries = history.timeline
    .iter()
    .filter(e => e.fact_kind is RecordSetAside)
    .collect()
  assert_eq(marker_entries.length(), 2)
  assert_true(marker_entries[0].summary.contains("rep-disc-2"))
  assert_true(marker_entries[1].summary.contains("rep-link-12"))

  guard bundle.planning_facts() is Ok(pf) else {
    fail("expected planning facts")
  }
  assert_eq(pf.state.active_links().length(), 2)
  assert_eq(pf.set_aside_records, 3)
  assert_eq(pf.set_aside_discoveries, 2)
}
