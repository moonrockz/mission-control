// Pure four-target tests for RPR-3 (finding 5): every row of the missing-record
// permission table — refusal, message naming the necessary record, and success
// after recording that record (`repair-ledger-records` Task 3.5).

///|
fn rpr3_ts(offset_ms : Int64) -> @app.UnixMillis {
  try! @app.UnixMillis(1_766_000_000_000L + offset_ms)
}

///|
fn rpr3_marker(
  id : String,
  offset_ms : Int64,
) -> @workflow_ledger.SetAsideMarker {
  @workflow_ledger.SetAsideMarker(
    repair_id=try! @workflow_ledger.RepairId(id),
    producer=try! @workflow_ledger.ProducerRef("user:alex"),
    reason=try! @workflow_ledger.Rationale("Damaged record"),
    recorded_at=rpr3_ts(offset_ms),
  )
}

///|
test "RPR-3 rows 1 and 2: discovery marker refuses handoff until new revision and skips lost revision numbers" {
  let proj = @app.ProjectId("urn:mc:proj:rpr3-11223344")
  let did = @workflow_ledger.DiscoveryId("search-rpr3")
  let uri = @intent.PortableIntentUri(
    "mc-intent:urn:mc:product:search/search-rpr3?path=kb%2Fsearch.md",
  )
  let digest = @workflow_ledger.SourceDigest("fnv1a64:0123456789abcdef:20")
  let live = @workflow_ledger.LiveSourceDigests(
    fnv1a64=digest,
    sha256=@workflow_ledger.SourceDigest("sha256:" + "a".repeat(64)),
  )

  // Seq 1: DiscoveryRecorded, Seq 2: Revision 1 (Ready), Seq 3 & 4: two set-aside markers.
  let events : ReadOnlyArray[@workflow_ledger.StoredLedgerEvent] = [
    @workflow_ledger.StoredLedgerEvent(
      sequence=1L,
      recorded_at=rpr3_ts(1000L),
      event=DiscoveryRecorded(
        fact_id=@workflow_ledger.FactId("f-d1"),
        project=proj,
        discovery_id=did,
        title=@workflow_ledger.DiscoveryTitle("Search"),
        producer=@workflow_ledger.ProducerRef("pm:alex"),
        source_ref=@workflow_ledger.SourceRef("kb/search.md"),
        rationale=@workflow_ledger.Rationale("Initial"),
        recorded_at=rpr3_ts(1000L),
      ),
    ),
    @workflow_ledger.StoredLedgerEvent(
      sequence=2L,
      recorded_at=rpr3_ts(2000L),
      event=RevisionRecorded(
        fact_id=@workflow_ledger.FactId("f-d2"),
        revision=@workflow_ledger.RevisionNumber(1),
        supersedes=None,
        intent_uri=Some(uri),
        source_ref=@workflow_ledger.SourceRef("kb/search.md"),
        source_digest=digest,
        status=Ready,
        producer=@workflow_ledger.ProducerRef("pm:alex"),
        rationale=@workflow_ledger.Rationale("Ready r1"),
        recorded_at=rpr3_ts(2000L),
      ),
    ),
    @workflow_ledger.StoredLedgerEvent(
      sequence=3L,
      recorded_at=rpr3_ts(3000L),
      event=RecordSetAside(marker=rpr3_marker("rep-d3", 3000L)),
    ),
    @workflow_ledger.StoredLedgerEvent(
      sequence=4L,
      recorded_at=rpr3_ts(4000L),
      event=RecordSetAside(marker=rpr3_marker("rep-d4", 4000L)),
    ),
  ]
  let state = @workflow_ledger.WorkflowLedgerState::fold_checked(events[:])

  // Row 1: Handoff on r1 is refused while markers stand after r1.
  let handoff_cmd = (rev : @workflow_ledger.RevisionNumber) => {
    @workflow_ledger.WorkflowLedgerCommand::RecordIntentHandoff(
      workspace=None,
      fact_id=@workflow_ledger.FactId("f-ho-1"),
      revision=rev,
      intent_uri=uri,
      expected_source_digest=Some(digest),
      live_digests=live,
      current_status=Ready,
      workflow=@app.WireWorkflowName("standard"),
      workflow_digest=@app.WorkflowDigest("sha256:" + "b".repeat(64)),
      gate_check=Satisfied(gate=@workflow_ledger.GateName::ready(), evidence_refs=[
        @workflow_ledger.EvidenceRef("gate:ready"),
      ]),
      producer=@workflow_ledger.ProducerRef("pm:alex"),
      rationale=@workflow_ledger.Rationale("Hand off"),
      recorded_at=rpr3_ts(5000L),
    )
  }
  guard @workflow_ledger.decide(
      state,
      handoff_cmd(@workflow_ledger.RevisionNumber(1)),
    )
    is Err(MissingRecordAfterRepair(marker_position=4L, ..) as rej) else {
    fail("expected MissingRecordAfterRepair refusal")
  }
  assert_true(rej.message().contains("rep-d4"))
  assert_true(rej.message().contains("new revision"))

  // Row 2: Recording a new revision skips 1 + 2 markers = revision 4 (never collides with lost r2/r3).
  guard @workflow_ledger.decide(
      state,
      RecordRevision(
        fact_id=@workflow_ledger.FactId("f-d5"),
        intent_uri=Some(uri),
        source_ref=@workflow_ledger.SourceRef("kb/search.md"),
        source_digest=digest,
        status=Ready,
        producer=@workflow_ledger.ProducerRef("pm:alex"),
        rationale=@workflow_ledger.Rationale("Confirmed after repair"),
        recorded_at=rpr3_ts(6000L),
      ),
    )
    is Ok([RevisionRecorded(revision=new_rev, ..) as rev_ev]) else {
    fail("expected RevisionRecorded")
  }
  assert_eq(new_rev.to_int(), 4)

  // After applying the new revision (seq 5 > marker seq 4), handoff on revision 4 SUCCEEDS!
  let after_rev = state.apply_checked(
    @workflow_ledger.StoredLedgerEvent(
      sequence=5L,
      recorded_at=rpr3_ts(6000L),
      event=rev_ev,
    ),
  )
  assert_true(@workflow_ledger.decide(after_rev, handoff_cmd(new_rev)) is Ok(_))
}

///|
test "RPR-3 row 3: links marker refuses gate evidence recorded before marker until recorded again" {
  let proj = @app.ProjectId("urn:mc:proj:rpr3-11223344")
  let prov = (offset : Int64) => {
    try! @workflow_ledger.ObservationProvenance(
      producer=@workflow_ledger.ProducerRef("pm:alex"),
      source=@workflow_ledger.SourceAuthorityId("mission-control"),
      source_revision=@workflow_ledger.SourceRevision("local"),
      observed_at=rpr3_ts(offset),
      rationale=@workflow_ledger.Rationale("Observed"),
    )
  }
  let ev1 = @workflow_ledger.LedgerLinkEvent::EffortRegistered(
    fact_id=@workflow_ledger.FactId("f-old-ev"),
    project=proj,
    effort_id=@workflow_ledger.EffortId("camp-1"),
    kind=Campaign,
    title=@workflow_ledger.DiscoveryTitle("Camp 1"),
    provenance=prov(1000L),
  )
  let ev2 = @workflow_ledger.LedgerLinkEvent::RecordSetAside(
    marker=rpr3_marker("rep-links-2", 2000L),
  )
  let state = @workflow_ledger.LedgerLinkState::fold_checked(proj, [
    @workflow_ledger.StoredLinkEvent(
      sequence=1L,
      recorded_at=rpr3_ts(1000L),
      event=ev1,
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=2L,
      recorded_at=rpr3_ts(2000L),
      event=ev2,
    ),
  ])

  // Citing fact recorded before marker (seq 1 < marker seq 2) is refused — both
  // plain `fact:` and URI-embedded evidence strings (`P1-7`).
  guard state.check_evidence_against_markers([
      @workflow_ledger.EvidenceRef("fact:f-old-ev"),
    ])
    is Err(msg) else {
    fail("expected refusal for pre-marker evidence")
  }
  assert_true(msg.contains("rep-links-2"))
  assert_true(msg.contains("new fact"))
  assert_true(
    state.check_evidence_against_markers([
      @workflow_ledger.EvidenceRef("https://example.invalid/evidence/f-old-ev"),
    ])
    is Err(_),
  )

  // Recording a PR observation before a marker refuses entity-subject evidence
  // (`pr:github.com/org/repo#42`), until a new observation for that PR is
  // recorded after the marker (`P1-7`).
  let pr = @workflow_ledger.PullRequestRef(
    project=proj,
    forge=@workflow_ledger.ForgeHost("github.com"),
    repository=@workflow_ledger.RepositorySlug("org/repo"),
    number=@workflow_ledger.PullRequestNumber(42),
  )
  let pr_state = @workflow_ledger.LedgerLinkState::fold_checked(proj, [
    @workflow_ledger.StoredLinkEvent(
      sequence=1L,
      recorded_at=rpr3_ts(1000L),
      event=ObservationRecorded(
        fact_id=@workflow_ledger.FactId("f-pr-old"),
        observation=PullRequestStateObserved(
          pr~,
          state=Merged,
          authoritative=true,
        ),
        provenance=prov(1000L),
      ),
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=2L,
      recorded_at=rpr3_ts(2000L),
      event=RecordSetAside(marker=rpr3_marker("rep-pr-2", 2000L)),
    ),
  ])
  assert_true(
    pr_state.check_evidence_against_markers([
      @workflow_ledger.EvidenceRef("pr:github.com/org/repo#42"),
    ])
    is Err(_),
  )
  let pr_after = pr_state.apply_checked(
    @workflow_ledger.StoredLinkEvent(
      sequence=3L,
      recorded_at=rpr3_ts(3000L),
      event=ObservationRecorded(
        fact_id=@workflow_ledger.FactId("f-pr-new"),
        observation=PullRequestStateObserved(
          pr~,
          state=Merged,
          authoritative=true,
        ),
        provenance=prov(3000L),
      ),
    ),
  )
  // P1-3: Re-recording the exact same PR observation with identical source +
  // source_revision via `decide_links` after the marker MUST emit a new event
  // (NOT idempotent `Ok([])`) so users can unblock handoff cleanly!
  let re_record_cmd = @workflow_ledger.LedgerLinkCommand::RecordObservation(
    fact_id=@workflow_ledger.FactId("f-pr-re-rec"),
    observation=PullRequestStateObserved(pr~, state=Merged, authoritative=true),
    provenance=prov(3000L),
  )
  guard @workflow_ledger.decide_links(pr_state, re_record_cmd)
    is Ok([ObservationRecorded(fact_id=emitted_fid, ..)]) else {
    fail(
      "expected decide_links to emit a fresh ObservationRecorded after set-aside marker",
    )
  }
  assert_eq(emitted_fid.as_str(), "f-pr-re-rec")
  // P1-3 & P1-1: Pre-marker `effort:<id>` and `link:<id>` entity refs are
  // refused, and re-confirming via `RegisterEffort` / `AddLink` after the
  // marker emits a fresh post-marker event and unblocks them!
  assert_true(
    state.check_evidence_against_markers([
      @workflow_ledger.EvidenceRef("effort:camp-1"),
    ])
    is Err(_),
  )
  let re_effort_cmd = @workflow_ledger.LedgerLinkCommand::RegisterEffort(
    fact_id=@workflow_ledger.FactId("f-eff-reconfirm"),
    project=proj,
    effort_id=@workflow_ledger.EffortId("camp-1"),
    kind=Campaign,
    title=@workflow_ledger.DiscoveryTitle("Camp 1"),
    provenance=prov(3500L),
  )
  guard @workflow_ledger.decide_links(state, re_effort_cmd)
    is Ok([EffortRegistered(fact_id=eff_fid, ..) as re_eff_ev]) else {
    fail("expected RegisterEffort re-confirmation after set-aside marker")
  }
  assert_eq(eff_fid.as_str(), "f-eff-reconfirm")
  let state_after_eff = state.apply_checked(
    @workflow_ledger.StoredLinkEvent(
      sequence=3L,
      recorded_at=rpr3_ts(3500L),
      event=re_eff_ev,
    ),
  )
  assert_eq(state_after_eff.efforts().length(), 1)
  assert_true(
    state_after_eff.check_evidence_against_markers([
      @workflow_ledger.EvidenceRef("effort:camp-1"),
    ])
    is Ok(_),
  )

  let link_from = @workflow_ledger.LedgerEntityRef::WorkItem(
    project=proj,
    work_item_id=@workflow_ledger.WorkItemKey("wi-1"),
  )
  let link_to = @workflow_ledger.LedgerEntityRef::LiveRun(
    project=proj,
    run_id=@app.LiveRunId("run-1"),
  )
  let link_state = @workflow_ledger.LedgerLinkState::fold_checked(proj, [
    @workflow_ledger.StoredLinkEvent(
      sequence=1L,
      recorded_at=rpr3_ts(1000L),
      event=LinkAdded(
        fact_id=@workflow_ledger.FactId("f-lnk-1"),
        link_id=@workflow_ledger.LinkId("lnk-1"),
        from_ref=link_from,
        to_ref=link_to,
        relation=ExecutesFor,
        provenance=prov(1000L),
      ),
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=2L,
      recorded_at=rpr3_ts(2000L),
      event=RecordSetAside(marker=rpr3_marker("rep-lnk-2", 2000L)),
    ),
  ])
  assert_true(
    link_state.check_evidence_against_markers([
      @workflow_ledger.EvidenceRef("link:lnk-1"),
    ])
    is Err(_),
  )
  guard @workflow_ledger.decide_links(
      link_state,
      AddLink(
        fact_id=@workflow_ledger.FactId("f-lnk-reconfirm"),
        link_id=@workflow_ledger.LinkId("lnk-1"),
        from_ref=link_from,
        to_ref=link_to,
        relation=ExecutesFor,
        provenance=prov(3600L),
      ),
    )
    is Ok([LinkAdded(fact_id=lnk_fid, ..) as re_lnk_ev]) else {
    fail("expected AddLink re-confirmation after set-aside marker")
  }
  assert_eq(lnk_fid.as_str(), "f-lnk-reconfirm")
  let link_after = link_state.apply_checked(
    @workflow_ledger.StoredLinkEvent(
      sequence=3L,
      recorded_at=rpr3_ts(3600L),
      event=re_lnk_ev,
    ),
  )
  assert_eq(link_after.active_links().length(), 1)
  assert_true(
    link_after.check_evidence_against_markers([
      @workflow_ledger.EvidenceRef("link:lnk-1"),
    ])
    is Ok(_),
  )
  assert_true(
    pr_after.check_evidence_against_markers([
      @workflow_ledger.EvidenceRef("pr:github.com/org/repo#42"),
    ])
    is Ok(_),
  )
  // Citing the old pre-marker fact_id itself is STILL refused!
  assert_true(
    pr_after.check_evidence_against_markers([
      @workflow_ledger.EvidenceRef("fact:f-pr-old"),
    ])
    is Err(_),
  )

  // Recording a new fact at seq 3 (> marker seq 2) and citing it SUCCEEDS!
  let ev3 = @workflow_ledger.LedgerLinkEvent::EffortRegistered(
    fact_id=@workflow_ledger.FactId("f-new-ev"),
    project=proj,
    effort_id=@workflow_ledger.EffortId("camp-2"),
    kind=Campaign,
    title=@workflow_ledger.DiscoveryTitle("Camp 2"),
    provenance=prov(3000L),
  )
  let after_new = state.apply_checked(
    @workflow_ledger.StoredLinkEvent(
      sequence=3L,
      recorded_at=rpr3_ts(3000L),
      event=ev3,
    ),
  )
  assert_true(
    after_new.check_evidence_against_markers([
      @workflow_ledger.EvidenceRef("fact:f-new-ev"),
    ])
    is Ok(_),
  )
}

///|
test "RPR-3 row 4: retention marker refuses local compaction until new disposition or hold is recorded" {
  let proj = @app.ProjectId("urn:mc:proj:rpr3-11223344")
  let did = @workflow_ledger.DiscoveryId("arch-rpr3")
  let subject : @app.WireRetentionSubject = Discovery(
    discovery_id=@app.WireDiscoveryId("arch-rpr3"),
  )
  let ev1 = @workflow_ledger.LedgerRetentionEvent::CompletionRecorded(
    fact_id=@workflow_ledger.FactId("fr-1"),
    subject~,
    disposition=Withdrawn,
    producer=@workflow_ledger.ProducerRef("pm:alex"),
    rationale=@workflow_ledger.Rationale("Done"),
    recorded_at=rpr3_ts(1000L),
  )
  let ev2 = @workflow_ledger.LedgerRetentionEvent::RecordSetAside(
    marker=rpr3_marker("rep-ret-2", 2000L),
  )
  let ret_before = @workflow_ledger.LedgerRetentionState::fold(proj, [
    @workflow_ledger.StoredRetentionEvent(
      sequence=1L,
      recorded_at=rpr3_ts(1000L),
      event=ev1,
    ),
    @workflow_ledger.StoredRetentionEvent(
      sequence=2L,
      recorded_at=rpr3_ts(2000L),
      event=ev2,
    ),
  ])

  // Marker at seq 2 blocks compaction because last disposition for subject was at seq 1.
  guard ret_before.marker_blocking_compaction(subject) is Some(m) else {
    fail("expected blocking marker")
  }
  assert_eq(m.sequence(), 2L)
  assert_eq(m.marker().repair_id().as_str(), "rep-ret-2")

  // Evaluate full retention preview and verify compaction is Blocked with message naming the needed record.
  let disc_evs : ReadOnlyArray[@workflow_ledger.StoredLedgerEvent] = [
    @workflow_ledger.StoredLedgerEvent(
      sequence=1L,
      recorded_at=rpr3_ts(500L),
      event=DiscoveryRecorded(
        fact_id=@workflow_ledger.FactId("fd-1"),
        project=proj,
        discovery_id=did,
        title=@workflow_ledger.DiscoveryTitle("Archived Idea"),
        producer=@workflow_ledger.ProducerRef("pm:alex"),
        source_ref=@workflow_ledger.SourceRef("kb/arch.md"),
        rationale=@workflow_ledger.Rationale("Start"),
        recorded_at=rpr3_ts(500L),
      ),
    ),
    @workflow_ledger.StoredLedgerEvent(
      sequence=2L,
      recorded_at=rpr3_ts(800L),
      event=DiscoveryWithdrawn(
        fact_id=@workflow_ledger.FactId("fd-2"),
        producer=@workflow_ledger.ProducerRef("pm:alex"),
        rationale=@workflow_ledger.Rationale("Withdrawn"),
        recorded_at=rpr3_ts(800L),
      ),
    ),
  ]
  let sources = @workflow_ledger.ReportSourceBundle::PrivateSources(
    project=proj,
    discoveries=[(did, disc_evs)],
    links=[],
    published_commit_id=None,
    published_history=None,
    pending_conflicts=[],
    repair_state=@workflow_ledger.PrivateRepairState::none(),
  )
  let policy : @workflow_ledger.RetentionPolicyInput = {
    configured: true,
    allow_archive: true,
    allow_local_compaction: true,
    allow_withdrawn_without_delivery: true,
    min_completed_age_ms: 0L,
    allowed_scopes: [Private],
    allowed_detail_classes: [LocalAttemptDetail],
  }
  let preview_blocked = @workflow_ledger.evaluate_retention_preview(
    sources,
    retention_state=ret_before,
    policy~,
    scope=Private,
    detail_class=LocalAttemptDetail,
    evaluated_at=rpr3_ts(10_000L),
  )
  assert_eq(preview_blocked.candidates.length(), 1)
  guard preview_blocked.candidates[0].compaction is Blocked(blockers~) else {
    fail("expected compaction to be Blocked by set-aside marker")
  }
  assert_true(
    blockers
    .iter()
    .any(b => {
      b is UnresolvedEvidence(reason~, ..) &&
      reason.contains("rep-ret-2") &&
      reason.contains("completion disposition or retention hold")
    }),
  )

  // Releasing a hold after the marker must NOT clear the marker blocker (`P1-7`),
  // because the lost record could have been a different active hold.
  let ev_rel = @workflow_ledger.LedgerRetentionEvent::RetentionHoldReleased(
    fact_id=@workflow_ledger.FactId("fr-rel-3"),
    hold_id=@app.WireRetentionHoldId("hold-old-1"),
    subject~,
    producer=@workflow_ledger.ProducerRef("pm:alex"),
    rationale=@workflow_ledger.Rationale("Release old hold"),
    recorded_at=rpr3_ts(2500L),
  )
  let ret_after_release = ret_before.apply_event(3L, ev_rel)
  assert_true(ret_after_release.marker_blocking_compaction(subject) is Some(_))

  // Recording a new completion disposition at seq 4 (> marker seq 2) clears the marker blocker!
  let ev3 = @workflow_ledger.LedgerRetentionEvent::CompletionRecorded(
    fact_id=@workflow_ledger.FactId("fr-3"),
    subject~,
    disposition=Withdrawn,
    producer=@workflow_ledger.ProducerRef("pm:alex"),
    rationale=@workflow_ledger.Rationale("Re-confirmed after repair"),
    recorded_at=rpr3_ts(3000L),
  )
  let ret_after = ret_after_release.apply_event(4L, ev3)
  assert_eq(ret_after.marker_blocking_compaction(subject), None)
}
