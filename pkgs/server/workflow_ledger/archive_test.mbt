// Four-target unit tests for pure workflow ledger retention previews,
// verified archive summaries, late-correction overlays, and trial rebuild
// verification (`pkgs/server/workflow_ledger/archive.mbt`).

///|
fn arc_test_policy(
  allow_archive~ : Bool = true,
  allow_local_compaction~ : Bool = true,
  allow_withdrawn_without_delivery~ : Bool = true,
  min_completed_age_ms~ : Int64 = 0L,
  allowed_scopes~ : ReadOnlyArray[@app.WireReportScope] = [Private, Published],
  allowed_detail_classes~ : ReadOnlyArray[@app.WireRetentionDetailClass] = [
    SummaryOnly,
    LocalAttemptDetail,
    LocalDetailMirror,
  ],
) -> @workflow_ledger.RetentionPolicyInput {
  {
    configured: true,
    allow_archive,
    allow_local_compaction,
    allow_withdrawn_without_delivery,
    min_completed_age_ms,
    allowed_scopes,
    allowed_detail_classes,
  }
}

///|
fn arc_test_prov(
  ts_ms : Int64,
  rationale~ : String = "Recorded fact",
) -> @workflow_ledger.ObservationProvenance raise {
  @workflow_ledger.ObservationProvenance(
    producer=@workflow_ledger.ProducerRef("pm:alex"),
    source=@workflow_ledger.SourceAuthorityId("github.com"),
    source_revision=@workflow_ledger.SourceRevision("sha-\{ts_ms}"),
    observed_at=pub_test_ts(ts_ms),
    rationale=@workflow_ledger.Rationale(rationale),
  )
}

///|
fn arc_priv_bundle(
  project~ : @app.ProjectId,
  discoveries~ : ReadOnlyArray[
    (
      @workflow_ledger.DiscoveryId,
      ReadOnlyArray[@workflow_ledger.StoredLedgerEvent],
    ),
  ],
  links~ : ReadOnlyArray[@workflow_ledger.StoredLinkEvent],
  pending_conflicts~ : ReadOnlyArray[@journal.Conflict] = [],
) -> @workflow_ledger.ReportSourceBundle {
  PrivateSources(
    project~,
    discoveries~,
    links~,
    published_commit_id=None,
    published_history=None,
    pending_conflicts~,
    repair_state=@workflow_ledger.PrivateRepairState::none(),
  )
}

///|
test "archive 5.1: withdrawn idea without delivery is archive-eligible and preserves rationale and source refs" {
  let proj = @app.ProjectId("urn:mc:proj:search-11223344")
  let disc_id = @workflow_ledger.DiscoveryId("abandoned-voice")
  let disc_events : ReadOnlyArray[@workflow_ledger.StoredLedgerEvent] = [
    @workflow_ledger.StoredLedgerEvent(
      sequence=1L,
      recorded_at=pub_test_ts(1000L),
      event=DiscoveryRecorded(
        fact_id=@workflow_ledger.FactId("d-voice-1"),
        project=proj,
        discovery_id=disc_id,
        title=@workflow_ledger.DiscoveryTitle("Voice Search Experiment"),
        producer=@workflow_ledger.ProducerRef("researcher:maya"),
        source_ref=@workflow_ledger.SourceRef("notes/voice-search.md"),
        rationale=@workflow_ledger.Rationale("Explore offline voice dictation"),
        recorded_at=pub_test_ts(1000L),
      ),
    ),
    @workflow_ledger.StoredLedgerEvent(
      sequence=2L,
      recorded_at=pub_test_ts(2000L),
      event=DiscoveryWithdrawn(
        fact_id=@workflow_ledger.FactId("d-voice-2"),
        producer=@workflow_ledger.ProducerRef("pm:alex"),
        rationale=@workflow_ledger.Rationale(
          "Battery cost exceeds field budget",
        ),
        recorded_at=pub_test_ts(2000L),
      ),
    ),
  ]
  let bundle = arc_priv_bundle(
    project=proj,
    discoveries=[(disc_id, disc_events)],
    links=[],
  )
  let ret_state = @workflow_ledger.LedgerRetentionState::initial(proj)
  let preview = @workflow_ledger.evaluate_retention_preview(
    bundle,
    retention_state=ret_state,
    policy=arc_test_policy(),
    scope=Private,
    detail_class=SummaryOnly,
    evaluated_at=pub_test_ts(5000L),
  )
  guard preview.candidates.length() == 1 else { fail("expected 1 candidate") }
  let cand = preview.candidates[0]
  guard cand.eligibility is Eligible(proposed_summary=summary) else {
    fail("expected Eligible with proposed summary for withdrawn idea")
  }
  let blocked_preview = @workflow_ledger.evaluate_retention_preview(
    bundle,
    retention_state=ret_state,
    policy=arc_test_policy(allow_withdrawn_without_delivery=false),
    scope=Private,
    detail_class=SummaryOnly,
    evaluated_at=pub_test_ts(5000L),
  )
  @expect.expect_all(s => {
    s.expect(cand.current_stage).to_equal(@app.WireRetentionStage::Completed)
    s.expect(cand.disposition).to_equal(Some(@app.WireDisposition::Withdrawn))
    s.expect(cand.compaction.is_eligible()).to_be_false()
    s.expect(summary.disposition).to_equal(@app.WireDisposition::Withdrawn)
    s
    .expect(summary.rationale.to_string())
    .to_equal("Battery cost exceeds field budget")
    s
    .expect(
      summary.source_refs
      .iter()
      .any(r => r.to_string() == "notes/voice-search.md"),
    )
    .to_be_true()
    s.expect(summary.distinct_pull_requests.length()).to_equal(0)
    s.expect(summary.distinct_releases.length()).to_equal(0)
    s.expect(summary.distinct_runs.length()).to_equal(0)
    s
    .expect(@workflow_ledger.verify_archive_summary_digest(summary) is Ok(_))
    .to_be_true()
    s
    .expect(blocked_preview.candidates[0].eligibility is Blocked(..))
    .to_be_true()
  })
}

///|
test "archive 5.1: policy absence blocks archiving and keeps all detail available" {
  let (proj, discs, links) = rep_test_fixture()
  let bundle = arc_priv_bundle(project=proj, discoveries=discs, links~)
  let ret_state = @workflow_ledger.LedgerRetentionState::fold(proj, [
    @workflow_ledger.StoredRetentionEvent(
      sequence=1L,
      recorded_at=pub_test_ts(10000L),
      event=CompletionRecorded(
        fact_id=@workflow_ledger.FactId("ret-c-1"),
        subject=Effort(effort_id=@app.WireEffortId("camp-lib")),
        disposition=Delivered,
        producer=@workflow_ledger.ProducerRef("pm:alex"),
        rationale=@workflow_ledger.Rationale("Campaign lib delivered"),
        recorded_at=pub_test_ts(10000L),
      ),
    ),
  ])
  let preview = @workflow_ledger.evaluate_retention_preview(
    bundle,
    retention_state=ret_state,
    policy=@workflow_ledger.RetentionPolicyInput::none(),
    scope=Private,
    detail_class=SummaryOnly,
    filter_subject=Some(Effort(effort_id=@app.WireEffortId("camp-lib"))),
    evaluated_at=pub_test_ts(20000L),
  )
  guard preview.candidates.length() == 1 else { fail("expected 1 candidate") }
  let cand = preview.candidates[0]
  guard cand.eligibility is Blocked(blockers~) else {
    fail("expected Blocked when policy is absent")
  }
  @expect.expect_all(s => {
    s.expect(preview.policy_configured).to_be_false()
    s.expect(cand.current_stage).to_equal(@app.WireRetentionStage::Completed)
    s.expect(blockers.iter().any(b => b is NoPolicy(..))).to_be_true()
    s.expect(cand.compaction.is_eligible()).to_be_false()
  })
}

///|
test "archive 5.1: open child, Draft revision, Unknown/Running run, holds, pending exports, conflicts, and min age block preview; ARC-1 allows Ready r3 effort while Draft r4 discovery stays blocked" {
  let proj = @app.ProjectId("urn:mc:proj:search-11223344")
  let disc_id = @workflow_ledger.DiscoveryId("offline-search")
  let uri = @intent.PortableIntentUri(
    "mc-intent:urn:mc:product:search/offline-search?path=kb%2Fsearch%2Foffline-search.md",
  )
  let wf = @app.WireWorkflowName("product-lifecycle-v1")
  let wf_dig = @app.WorkflowDigest("sha256:" + "a".repeat(64))
  let disc_events : ReadOnlyArray[@workflow_ledger.StoredLedgerEvent] = [
    @workflow_ledger.StoredLedgerEvent(
      sequence=1L,
      recorded_at=pub_test_ts(1000L),
      event=DiscoveryRecorded(
        fact_id=@workflow_ledger.FactId("d-1"),
        project=proj,
        discovery_id=disc_id,
        title=@workflow_ledger.DiscoveryTitle("Offline Search"),
        producer=@workflow_ledger.ProducerRef("researcher:maya"),
        source_ref=@workflow_ledger.SourceRef("notes/offline-search.md"),
        rationale=@workflow_ledger.Rationale("Field engineers need search"),
        recorded_at=pub_test_ts(1000L),
      ),
    ),
    @workflow_ledger.StoredLedgerEvent(
      sequence=2L,
      recorded_at=pub_test_ts(2000L),
      event=RevisionRecorded(
        fact_id=@workflow_ledger.FactId("r-2"),
        revision=@workflow_ledger.RevisionNumber(2),
        supersedes=None,
        intent_uri=Some(uri),
        source_ref=@workflow_ledger.SourceRef("kb/search/offline-search.md"),
        source_digest=@workflow_ledger.SourceDigest(
          "fnv1a64:0123456789abcdef:20",
        ),
        status=Draft,
        producer=@workflow_ledger.ProducerRef("pm:alex"),
        rationale=@workflow_ledger.Rationale("Draft r2"),
        recorded_at=pub_test_ts(2000L),
      ),
    ),
    @workflow_ledger.StoredLedgerEvent(
      sequence=3L,
      recorded_at=pub_test_ts(3000L),
      event=RevisionRecorded(
        fact_id=@workflow_ledger.FactId("r-3"),
        revision=@workflow_ledger.RevisionNumber(3),
        supersedes=Some(@workflow_ledger.RevisionNumber(2)),
        intent_uri=Some(uri),
        source_ref=@workflow_ledger.SourceRef("kb/search/offline-search.md"),
        source_digest=@workflow_ledger.SourceDigest(
          "fnv1a64:0123456789abcdef:30",
        ),
        status=Ready,
        producer=@workflow_ledger.ProducerRef("pm:alex"),
        rationale=@workflow_ledger.Rationale("Revision 3 ready"),
        recorded_at=pub_test_ts(3000L),
      ),
    ),
    @workflow_ledger.StoredLedgerEvent(
      sequence=4L,
      recorded_at=pub_test_ts(3500L),
      event=IntentHandoffRecorded(
        workspace=None,
        fact_id=@workflow_ledger.FactId("h-3"),
        revision=@workflow_ledger.RevisionNumber(3),
        intent_uri=uri,
        source_digest=@workflow_ledger.SourceDigest(
          "fnv1a64:0123456789abcdef:30",
        ),
        workflow=wf,
        workflow_digest=wf_dig,
        gate=@workflow_ledger.GateName::ready(),
        evidence_refs=[@workflow_ledger.EvidenceRef("gate:ready")],
        producer=@workflow_ledger.ProducerRef("pm:alex"),
        rationale=@workflow_ledger.Rationale("Handed off r3"),
        recorded_at=pub_test_ts(3500L),
      ),
    ),
    @workflow_ledger.StoredLedgerEvent(
      sequence=5L,
      recorded_at=pub_test_ts(4000L),
      event=RevisionRecorded(
        fact_id=@workflow_ledger.FactId("r-4"),
        revision=@workflow_ledger.RevisionNumber(4),
        supersedes=Some(@workflow_ledger.RevisionNumber(3)),
        intent_uri=Some(uri),
        source_ref=@workflow_ledger.SourceRef("kb/search/offline-search.md"),
        source_digest=@workflow_ledger.SourceDigest(
          "fnv1a64:0123456789abcdef:40",
        ),
        status=Draft,
        producer=@workflow_ledger.ProducerRef("pm:alex"),
        rationale=@workflow_ledger.Rationale("Follow-up ranking in Draft r4"),
        recorded_at=pub_test_ts(4000L),
      ),
    ),
  ]
  let parent_id = @workflow_ledger.EffortId("camp-parent")
  let child_id = @workflow_ledger.EffortId("camp-child")
  let r3_eff_id = @workflow_ledger.EffortId("camp-r3-closed")
  let pr1 = @workflow_ledger.PullRequestRef(
    project=proj,
    forge=@workflow_ledger.ForgeHost("github.com"),
    repository=@workflow_ledger.RepositorySlug("acme/search"),
    number=@workflow_ledger.PullRequestNumber(12),
  )
  let run_unknown = @workflow_ledger.LiveRunRef(
    project=proj,
    run_id=@app.LiveRunId("run-unknown-1"),
  )
  let rev2_draft_ref = @workflow_ledger.DiscoveryRevisionRef(
    project=proj,
    discovery_id=disc_id,
    revision=@workflow_ledger.RevisionNumber(2),
  )
  let rev3_ready_ref = @workflow_ledger.DiscoveryRevisionRef(
    project=proj,
    discovery_id=disc_id,
    revision=@workflow_ledger.RevisionNumber(3),
  )
  let links : ReadOnlyArray[@workflow_ledger.StoredLinkEvent] = [
    @workflow_ledger.StoredLinkEvent(
      sequence=1L,
      recorded_at=pub_test_ts(5000L),
      event=EffortRegistered(
        fact_id=@workflow_ledger.FactId("e-parent"),
        project=proj,
        effort_id=parent_id,
        kind=Campaign,
        title=@workflow_ledger.DiscoveryTitle("Parent Campaign"),
        provenance=arc_test_prov(5000L),
      ),
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=2L,
      recorded_at=pub_test_ts(5100L),
      event=EffortRegistered(
        fact_id=@workflow_ledger.FactId("e-child"),
        project=proj,
        effort_id=child_id,
        kind=Campaign,
        title=@workflow_ledger.DiscoveryTitle("Open Child Campaign"),
        provenance=arc_test_prov(5100L),
      ),
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=3L,
      recorded_at=pub_test_ts(5150L),
      event=EffortRegistered(
        fact_id=@workflow_ledger.FactId("e-r3"),
        project=proj,
        effort_id=r3_eff_id,
        kind=Campaign,
        title=@workflow_ledger.DiscoveryTitle("Ready r3 Campaign"),
        provenance=arc_test_prov(5150L),
      ),
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=4L,
      recorded_at=pub_test_ts(5200L),
      event=LinkAdded(
        fact_id=@workflow_ledger.FactId("l-child"),
        link_id=@workflow_ledger.LinkId("link-parent-child"),
        from_ref=Effort(project=proj, effort_id=child_id, kind=Campaign),
        to_ref=Effort(project=proj, effort_id=parent_id, kind=Campaign),
        relation=ContributesTo,
        provenance=arc_test_prov(5200L),
      ),
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=5L,
      recorded_at=pub_test_ts(5300L),
      event=LinkAdded(
        fact_id=@workflow_ledger.FactId("l-intent-draft"),
        link_id=@workflow_ledger.LinkId("link-parent-draft"),
        from_ref=Effort(project=proj, effort_id=parent_id, kind=Campaign),
        to_ref=rev2_draft_ref.to_entity_ref(),
        relation=DeliversRevision,
        provenance=arc_test_prov(5300L),
      ),
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=6L,
      recorded_at=pub_test_ts(5350L),
      event=LinkAdded(
        fact_id=@workflow_ledger.FactId("l-r3-ready"),
        link_id=@workflow_ledger.LinkId("link-r3-ready"),
        from_ref=Effort(project=proj, effort_id=r3_eff_id, kind=Campaign),
        to_ref=rev3_ready_ref.to_entity_ref(),
        relation=DeliversRevision,
        provenance=arc_test_prov(5350L),
      ),
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=7L,
      recorded_at=pub_test_ts(5400L),
      event=LinkAdded(
        fact_id=@workflow_ledger.FactId("l-pr"),
        link_id=@workflow_ledger.LinkId("link-parent-pr"),
        from_ref=Effort(project=proj, effort_id=parent_id, kind=Campaign),
        to_ref=pr1.to_entity_ref(),
        relation=ProducesArtifact,
        provenance=arc_test_prov(5400L),
      ),
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=8L,
      recorded_at=pub_test_ts(5500L),
      event=LinkAdded(
        fact_id=@workflow_ledger.FactId("l-run"),
        link_id=@workflow_ledger.LinkId("link-parent-run"),
        from_ref=run_unknown.to_entity_ref(),
        to_ref=Effort(project=proj, effort_id=parent_id, kind=Campaign),
        relation=ExecutesFor,
        provenance=arc_test_prov(5500L),
      ),
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=9L,
      recorded_at=pub_test_ts(5600L),
      event=ObservationRecorded(
        fact_id=@workflow_ledger.FactId("obs-run-unknown"),
        observation=RunOutcomeObserved(run=run_unknown, outcome=Unknown),
        provenance=arc_test_prov(5600L),
      ),
    ),
  ]
  let links_sid = @workflow_ledger.published_links_stream_id()
  let remote_batch = @journal.Batch(
    @journal.BatchId("b-remote-1"),
    links_sid,
    @journal.Prefix::empty(),
    [
      @journal.Event(
        @workflow_ledger.export_event_id_for_fact(
          @workflow_ledger.FactId("e-remote"),
        ),
        @utf8.encode("{}"),
      ),
    ],
  )
  let pending_batch = @journal.Batch(
    @journal.BatchId("b-pending-1"),
    links_sid,
    @journal.Prefix::empty(),
    [
      @journal.Event(
        @workflow_ledger.export_event_id_for_fact(
          @workflow_ledger.FactId("e-parent"),
        ),
        @utf8.encode("{}"),
      ),
    ],
  )
  let conflict_plan = @journal.History::from_committed([])
    .append(remote_batch)
    .plan([pending_batch], replay=(_, _) => @journal.Decision::RejectReplay)
  let bundle = arc_priv_bundle(
    project=proj,
    discoveries=[(disc_id, disc_events)],
    links~,
    pending_conflicts=conflict_plan.conflicts,
  )
  let ret_state = @workflow_ledger.LedgerRetentionState::fold(proj, [
    @workflow_ledger.StoredRetentionEvent(
      sequence=1L,
      recorded_at=pub_test_ts(10000L),
      event=CompletionRecorded(
        fact_id=@workflow_ledger.FactId("ret-c-parent"),
        subject=Effort(effort_id=@app.WireEffortId("camp-parent")),
        disposition=Delivered,
        producer=@workflow_ledger.ProducerRef("pm:alex"),
        rationale=@workflow_ledger.Rationale("Merged PR #12"),
        recorded_at=pub_test_ts(10000L),
      ),
    ),
    @workflow_ledger.StoredRetentionEvent(
      sequence=2L,
      recorded_at=pub_test_ts(10050L),
      event=CompletionRecorded(
        fact_id=@workflow_ledger.FactId("ret-c-disc"),
        subject=Discovery(discovery_id=@app.WireDiscoveryId("offline-search")),
        disposition=Delivered,
        producer=@workflow_ledger.ProducerRef("pm:alex"),
        rationale=@workflow_ledger.Rationale(
          "Attempted completion while Draft r4 is open",
        ),
        recorded_at=pub_test_ts(10050L),
      ),
    ),
    @workflow_ledger.StoredRetentionEvent(
      sequence=3L,
      recorded_at=pub_test_ts(10060L),
      event=CompletionRecorded(
        fact_id=@workflow_ledger.FactId("ret-c-r3"),
        subject=Effort(effort_id=@app.WireEffortId("camp-r3-closed")),
        disposition=Delivered,
        producer=@workflow_ledger.ProducerRef("pm:alex"),
        rationale=@workflow_ledger.Rationale("Delivered Ready r3"),
        recorded_at=pub_test_ts(10060L),
      ),
    ),
    @workflow_ledger.StoredRetentionEvent(
      sequence=4L,
      recorded_at=pub_test_ts(10100L),
      event=RetentionHoldPlaced(
        fact_id=@workflow_ledger.FactId("ret-h-1"),
        hold_id=@app.WireRetentionHoldId("hold-audit-1"),
        subject=Effort(effort_id=@app.WireEffortId("camp-parent")),
        producer=@workflow_ledger.ProducerRef("legal:pat"),
        rationale=@workflow_ledger.Rationale("Audit lock"),
        recorded_at=pub_test_ts(10100L),
      ),
    ),
  ])

  let parent_prev = @workflow_ledger.evaluate_retention_preview(
    bundle,
    retention_state=ret_state,
    policy=arc_test_policy(min_completed_age_ms=60_000L),
    scope=Private,
    detail_class=LocalAttemptDetail,
    filter_subject=Some(Effort(effort_id=@app.WireEffortId("camp-parent"))),
    pending_batches=[pending_batch],
    published_branch=Some(@app.WireJournalBranchName("workflow-ledger")),
    evaluated_at=pub_test_ts(15000L),
  )
  guard parent_prev.candidates[0].eligibility is Blocked(blockers~) else {
    fail("expected Blocked parent candidate")
  }
  // Completed Discovery with open Draft r4 MUST still be blocked by LinkedIntentInRefinement!
  let disc_prev = @workflow_ledger.evaluate_retention_preview(
    bundle,
    retention_state=ret_state,
    policy=arc_test_policy(),
    scope=Private,
    detail_class=SummaryOnly,
    filter_subject=Some(
      Discovery(discovery_id=@app.WireDiscoveryId("offline-search")),
    ),
    evaluated_at=pub_test_ts(15000L),
  )
  guard disc_prev.candidates[0].eligibility is Blocked(blockers=disc_blockers) else {
    fail("expected completed Draft discovery to be blocked")
  }
  // ARC-1: closed campaign delivering Ready r3 is eligible even while Draft r4 is open!
  let clean_bundle_no_conflicts = arc_priv_bundle(
    project=proj,
    discoveries=[(disc_id, disc_events)],
    links~,
  )
  let r3_prev = @workflow_ledger.evaluate_retention_preview(
    clean_bundle_no_conflicts,
    retention_state=ret_state,
    policy=arc_test_policy(),
    scope=Private,
    detail_class=SummaryOnly,
    filter_subject=Some(Effort(effort_id=@app.WireEffortId("camp-r3-closed"))),
    evaluated_at=pub_test_ts(15000L),
  )
  @expect.expect_all(s => {
    s.expect(blockers.iter().any(b => b is OpenChildEffort(..))).to_be_true()
    s
    .expect(blockers.iter().any(b => b is LinkedIntentInRefinement(..)))
    .to_be_true()
    s.expect(blockers.iter().any(b => b is UnresolvedEvidence(..))).to_be_true()
    s.expect(blockers.iter().any(b => b is ActiveHold(..))).to_be_true()
    s.expect(blockers.iter().any(b => b is PendingExport(..))).to_be_true()
    s.expect(blockers.iter().any(b => b is UnresolvedConflict(..))).to_be_true()
    s.expect(blockers.iter().any(b => b is MinimumAgeNotMet(..))).to_be_true()
    s
    .expect(disc_blockers.iter().any(b => b is LinkedIntentInRefinement(..)))
    .to_be_true()
    s.expect(r3_prev.candidates[0].eligibility is Eligible(..)).to_be_true()
  })
}

///|
test "archive 5.1 & 5.2: scoped effort late corrections isolate unrelated efforts, catch link & chained corrections, respect local clock, and verify trial rebuild & filename safety" {
  let proj = @app.ProjectId("urn:mc:proj:search-11223344")
  let eff_a = @workflow_ledger.EffortId("camp-a")
  let eff_b = @workflow_ledger.EffortId("camp-b")
  let pr_a = @workflow_ledger.PullRequestRef(
    project=proj,
    forge=@workflow_ledger.ForgeHost("github.com"),
    repository=@workflow_ledger.RepositorySlug("acme/search"),
    number=@workflow_ledger.PullRequestNumber(44),
  )
  let pr_b = @workflow_ledger.PullRequestRef(
    project=proj,
    forge=@workflow_ledger.ForgeHost("github.com"),
    repository=@workflow_ledger.RepositorySlug("acme/other"),
    number=@workflow_ledger.PullRequestNumber(99),
  )
  let clean_links : ReadOnlyArray[@workflow_ledger.StoredLinkEvent] = [
    @workflow_ledger.StoredLinkEvent(
      sequence=1L,
      recorded_at=pub_test_ts(1000L),
      event=EffortRegistered(
        fact_id=@workflow_ledger.FactId("e-a"),
        project=proj,
        effort_id=eff_a,
        kind=Campaign,
        title=@workflow_ledger.DiscoveryTitle("Campaign A"),
        provenance=arc_test_prov(1000L),
      ),
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=2L,
      recorded_at=pub_test_ts(1050L),
      event=EffortRegistered(
        fact_id=@workflow_ledger.FactId("e-b"),
        project=proj,
        effort_id=eff_b,
        kind=Campaign,
        title=@workflow_ledger.DiscoveryTitle("Campaign B"),
        provenance=arc_test_prov(1050L),
      ),
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=3L,
      recorded_at=pub_test_ts(1100L),
      event=LinkAdded(
        fact_id=@workflow_ledger.FactId("l-a-pr"),
        link_id=@workflow_ledger.LinkId("link-a-pr"),
        from_ref=Effort(project=proj, effort_id=eff_a, kind=Campaign),
        to_ref=pr_a.to_entity_ref(),
        relation=ProducesArtifact,
        provenance=arc_test_prov(1100L),
      ),
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=4L,
      recorded_at=pub_test_ts(1150L),
      event=LinkAdded(
        fact_id=@workflow_ledger.FactId("l-b-pr"),
        link_id=@workflow_ledger.LinkId("link-b-pr"),
        from_ref=Effort(project=proj, effort_id=eff_b, kind=Campaign),
        to_ref=pr_b.to_entity_ref(),
        relation=ProducesArtifact,
        provenance=arc_test_prov(1150L),
      ),
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=5L,
      recorded_at=pub_test_ts(1200L),
      event=ObservationRecorded(
        fact_id=@workflow_ledger.FactId("obs-a-pr"),
        observation=PullRequestStateObserved(
          pr=pr_a,
          state=Merged,
          authoritative=true,
        ),
        provenance=arc_test_prov(1200L),
      ),
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=6L,
      recorded_at=pub_test_ts(1250L),
      event=ObservationRecorded(
        fact_id=@workflow_ledger.FactId("obs-b-pr"),
        observation=PullRequestStateObserved(
          pr=pr_b,
          state=Merged,
          authoritative=true,
        ),
        provenance=arc_test_prov(1250L),
      ),
    ),
    // Pre-archive correction on Effort A so we can test post-archive chaining onto it!
    @workflow_ledger.StoredLinkEvent(
      sequence=7L,
      recorded_at=pub_test_ts(1300L),
      event=FactCorrected(
        fact_id=@workflow_ledger.FactId("corr-pre-a"),
        corrects_fact=@workflow_ledger.FactId("obs-a-pr"),
        resolution=Superseded,
        provenance=arc_test_prov(1300L, rationale="Pre-archive update"),
      ),
    ),
  ]
  let clean_bundle = arc_priv_bundle(
    project=proj,
    discoveries=[],
    links=clean_links,
  )
  let clean_ret = @workflow_ledger.LedgerRetentionState::fold(proj, [
    @workflow_ledger.StoredRetentionEvent(
      sequence=1L,
      recorded_at=pub_test_ts(2000L),
      event=CompletionRecorded(
        fact_id=@workflow_ledger.FactId("ret-a-c"),
        subject=Effort(effort_id=@app.WireEffortId("camp-a")),
        disposition=Delivered,
        producer=@workflow_ledger.ProducerRef("pm:alex"),
        rationale=@workflow_ledger.Rationale("Campaign A delivered"),
        recorded_at=pub_test_ts(2000L),
      ),
    ),
  ])
  let prev = @workflow_ledger.evaluate_retention_preview(
    clean_bundle,
    retention_state=clean_ret,
    policy=arc_test_policy(),
    scope=Private,
    detail_class=LocalAttemptDetail,
    filter_subject=Some(Effort(effort_id=@app.WireEffortId("camp-a"))),
    evaluated_at=pub_test_ts(5000L),
  )
  guard prev.candidates[0].eligibility is Eligible(proposed_summary=summary_a) else {
    fail("expected Eligible for camp-a")
  }
  // Simulate a higher PublishedStream version (99) in covered_prefixes:
  // Private clock MUST NOT compare against PublishedStream version 99!
  let summary_with_higher_pub : @app.WireArchiveSummaryRecord = {
    ..summary_a,
    covered_prefixes: ReadOnlyArray::from_array(
      [
        ..summary_a.covered_prefixes.iter().collect(),
        PublishedStream(
          stream_id=@app.WireStreamKey("wf/links"),
          version=@app.WireStreamPosition(99L),
          digest=@app.WireStreamDigest("sha256:" + "d".repeat(64)),
        ),
      ],
    ),
  }

  let extended_links : Array[@workflow_ledger.StoredLinkEvent] = clean_links
    .iter()
    .collect()
  // Late correction on UNRELATED Effort B -> MUST NOT appear on Effort A!
  extended_links.push(
    @workflow_ledger.StoredLinkEvent(
      sequence=8L,
      recorded_at=pub_test_ts(9000L),
      event=FactCorrected(
        fact_id=@workflow_ledger.FactId("corr-late-b"),
        corrects_fact=@workflow_ledger.FactId("obs-b-pr"),
        resolution=Superseded,
        provenance=arc_test_prov(9000L, rationale="Unrelated Effort B update"),
      ),
    ),
  )
  // Late correction targeting LinkAdded fact `l-a-pr` -> MUST appear!
  extended_links.push(
    @workflow_ledger.StoredLinkEvent(
      sequence=9L,
      recorded_at=pub_test_ts(9100L),
      event=FactCorrected(
        fact_id=@workflow_ledger.FactId("corr-late-link-a"),
        corrects_fact=@workflow_ledger.FactId("l-a-pr"),
        resolution=Superseded,
        provenance=arc_test_prov(9100L, rationale="Link correction on A"),
      ),
    ),
  )
  // Late correction chained onto pre-archive `corr-pre-a` -> MUST appear!
  extended_links.push(
    @workflow_ledger.StoredLinkEvent(
      sequence=10L,
      recorded_at=pub_test_ts(9200L),
      event=FactCorrected(
        fact_id=@workflow_ledger.FactId("corr-late-chain-a"),
        corrects_fact=@workflow_ledger.FactId("corr-pre-a"),
        resolution=Superseded,
        provenance=arc_test_prov(9200L, rationale="Chained correction on A"),
      ),
    ),
  )
  let overlays = @workflow_ledger.collect_late_corrections_for_summary(
    summary_with_higher_pub,
    extended_links[:],
  )

  // Negative restored_attempts_count in decode_retention_event MUST fail.
  let neg_rest_json = Json::object({
    "schema_version": @json.to_json(1),
    "event": Json::object({
      "LocalDetailRestored": Json::object({
        "fact_id": Json::string("f-neg"),
        "archive_id": Json::string("arc-1"),
        "subject": Json::object({
          "Effort": Json::object({ "effort_id": Json::string("camp-a") }),
        }),
        "restored_attempts_count": @json.to_json(-1),
        "verified_source": Json::object({
          "RetainedArchiveCopy": Json::object({
            "location": Json::string("retained_archives/arc_1.json"),
            "digest": Json::string("sha256:" + "a".repeat(64)),
            "verified_at": pub_test_ts(1000L).to_json(),
          }),
        }),
        "restored_at": pub_test_ts(1000L).to_json(),
      }),
    }),
  })
  let neg_rest_res : Result[
    @workflow_ledger.LedgerRetentionEvent,
    @workflow_ledger.LedgerCodecError,
  ] = Ok(@workflow_ledger.decode_retention_event(neg_rest_json)) catch {
    e => Err(e)
  }

  // Collision-free, cross-platform archive filenames.
  let f_colon = @workflow_ledger.archive_storage_file_name(
    @app.WireArchiveId("a:b"),
  )
  let f_under = @workflow_ledger.archive_storage_file_name(
    @app.WireArchiveId("a_b"),
  )
  let f_upper = @workflow_ledger.archive_storage_file_name(
    @app.WireArchiveId("Arc-1"),
  )
  let f_lower = @workflow_ledger.archive_storage_file_name(
    @app.WireArchiveId("arc-1"),
  )
  let f_win = @workflow_ledger.archive_storage_file_name(
    @app.WireArchiveId("CON"),
  )

  let pre_rep = @workflow_ledger.materialize_report_index_bundle(
    clean_bundle,
    index_backend=PortableFold,
    verified_at=pub_test_ts(6000L),
  )
  let trial_ok = @workflow_ledger.verify_compaction_trial_rebuild(
    pre=pre_rep,
    trial=pre_rep,
    summary=summary_a,
  )
  let empty_bundle = arc_priv_bundle(project=proj, discoveries=[], links=[])
  let bad_trial_rep = @workflow_ledger.materialize_report_index_bundle(
    empty_bundle,
    index_backend=PortableFold,
    verified_at=pub_test_ts(6000L),
  )
  let trial_fail = @workflow_ledger.verify_compaction_trial_rebuild(
    pre=pre_rep,
    trial=bad_trial_rep,
    summary=summary_a,
  )

  @expect.expect_all(s => {
    s
    .expect(
      summary_a.decision_fact_ids.iter().any(f => f.to_string() == "obs-b-pr"),
    )
    .to_be_false()
    s.expect(overlays.length()).to_equal(2)
    s.expect(overlays[0].fact_id.to_string()).to_equal("corr-late-link-a")
    s.expect(overlays[1].fact_id.to_string()).to_equal("corr-late-chain-a")
    s
    .expect(@workflow_ledger.verify_archive_summary_digest(summary_a) is Ok(_))
    .to_be_true()
    s.expect(neg_rest_res is Err(MalformedEnvelope(..))).to_be_true()
    s.expect(f_colon != f_under).to_be_true()
    s.expect(f_upper != f_lower).to_be_true()
    s.expect(f_win.has_prefix("arc_")).to_be_true()
    s.expect(trial_ok is Ok(_)).to_be_true()
    s.expect(trial_fail is Err(_)).to_be_true()
    s
    .expect(summary_a.distinct_work_count)
    .to_equal(summary_a.distinct_work_items.length())
  })
}
