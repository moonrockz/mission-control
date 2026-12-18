// Four-target unit tests for pure portable workflow ledger reports
// (`pkgs/server/workflow_ledger/reports.mbt`).

///|
fn rep_test_fixture() -> (
  @app.ProjectId,
  ReadOnlyArray[
    (
      @workflow_ledger.DiscoveryId,
      ReadOnlyArray[@workflow_ledger.StoredLedgerEvent],
    ),
  ],
  ReadOnlyArray[@workflow_ledger.StoredLinkEvent],
) raise {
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
        rationale=@workflow_ledger.Rationale("Field engineers lose signal"),
        recorded_at=pub_test_ts(1000L),
      ),
    ),
    @workflow_ledger.StoredLedgerEvent(
      sequence=2L,
      recorded_at=pub_test_ts(2000L),
      event=RevisionRecorded(
        fact_id=@workflow_ledger.FactId("r-1"),
        revision=@workflow_ledger.RevisionNumber(1),
        supersedes=None,
        intent_uri=Some(uri),
        source_ref=@workflow_ledger.SourceRef("kb/search/offline-search.md"),
        source_digest=@workflow_ledger.SourceDigest(
          "fnv1a64:0123456789abcdef:10",
        ),
        status=Draft,
        producer=@workflow_ledger.ProducerRef("pm:alex"),
        rationale=@workflow_ledger.Rationale("PRIVATE_DRAFT_CANARY"),
        recorded_at=pub_test_ts(2000L),
      ),
    ),
    @workflow_ledger.StoredLedgerEvent(
      sequence=3L,
      recorded_at=pub_test_ts(3000L),
      event=RevisionRecorded(
        fact_id=@workflow_ledger.FactId("r-3"),
        revision=@workflow_ledger.RevisionNumber(3),
        supersedes=Some(@workflow_ledger.RevisionNumber(1)),
        intent_uri=Some(uri),
        source_ref=@workflow_ledger.SourceRef("kb/search/offline-search.md"),
        source_digest=@workflow_ledger.SourceDigest(
          "fnv1a64:0123456789abcdef:30",
        ),
        status=Ready,
        producer=@workflow_ledger.ProducerRef("pm:alex"),
        rationale=@workflow_ledger.Rationale("Revision 3 ready for delivery"),
        recorded_at=pub_test_ts(3000L),
      ),
    ),
    @workflow_ledger.StoredLedgerEvent(
      sequence=4L,
      recorded_at=pub_test_ts(4000L),
      event=IntentHandoffRecorded(
        workspace=Some({ project: proj, workspace: pub_test_workspace(), }),
        fact_id=@workflow_ledger.FactId("h-3"),
        revision=@workflow_ledger.RevisionNumber(3),
        intent_uri=uri,
        source_digest=@workflow_ledger.SourceDigest(
          "fnv1a64:0123456789abcdef:30",
        ),
        workflow=wf,
        workflow_digest=wf_dig,
        gate=@workflow_ledger.GateName::ready(),
        evidence_refs=[@workflow_ledger.EvidenceRef("okf:design")],
        producer=@workflow_ledger.ProducerRef("pm:alex"),
        rationale=@workflow_ledger.Rationale("Handed off revision 3"),
        recorded_at=pub_test_ts(4000L),
      ),
    ),
    @workflow_ledger.StoredLedgerEvent(
      sequence=5L,
      recorded_at=pub_test_ts(5000L),
      event=RevisionRecorded(
        fact_id=@workflow_ledger.FactId("r-4"),
        revision=@workflow_ledger.RevisionNumber(4),
        supersedes=Some(@workflow_ledger.RevisionNumber(3)),
        intent_uri=Some(uri),
        source_ref=@workflow_ledger.SourceRef("kb/search/offline-search.md"),
        source_digest=@workflow_ledger.SourceDigest(
          "fnv1a64:0123456789abcdef:40",
        ),
        status=Ready,
        producer=@workflow_ledger.ProducerRef("pm:alex"),
        rationale=@workflow_ledger.Rationale("Revision 4 adds ranking"),
        recorded_at=pub_test_ts(5000L),
      ),
    ),
  ]

  fn prov(ts_ms : Int64) -> @workflow_ledger.ObservationProvenance raise {
    @workflow_ledger.ObservationProvenance(
      producer=@workflow_ledger.ProducerRef("pm:alex"),
      source=@workflow_ledger.SourceAuthorityId("github.com"),
      source_revision=@workflow_ledger.SourceRevision("sha-1"),
      observed_at=pub_test_ts(ts_ms),
      rationale=@workflow_ledger.Rationale("Linked delivery"),
    )
  }
  let push_id = @workflow_ledger.EffortId("push-q3")
  let camp_a = @workflow_ledger.EffortId("camp-lib")
  let camp_b = @workflow_ledger.EffortId("camp-cli")
  let pr_shared = @workflow_ledger.PullRequestRef(
    project=proj,
    forge=@workflow_ledger.ForgeHost("github.com"),
    repository=@workflow_ledger.RepositorySlug("acme/search-lib"),
    number=@workflow_ledger.PullRequestNumber(12),
  )
  let rel_v1 = @workflow_ledger.ReleaseRef(
    project=proj,
    forge=@workflow_ledger.ForgeHost("github.com"),
    repository=@workflow_ledger.RepositorySlug("acme/search-cli"),
    tag=@workflow_ledger.ReleaseTag("v1.4.0"),
  )
  let rev3_ref = @workflow_ledger.DiscoveryRevisionRef(
    project=proj,
    discovery_id=disc_id,
    revision=@workflow_ledger.RevisionNumber(3),
  )
  let link_events : ReadOnlyArray[@workflow_ledger.StoredLinkEvent] = [
    @workflow_ledger.StoredLinkEvent(
      sequence=1L,
      recorded_at=pub_test_ts(6000L),
      event=EffortRegistered(
        fact_id=@workflow_ledger.FactId("ef-push"),
        project=proj,
        effort_id=push_id,
        kind=Workstream,
        title=@workflow_ledger.DiscoveryTitle("Q3 Push"),
        provenance=prov(6000L),
      ),
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=2L,
      recorded_at=pub_test_ts(6100L),
      event=EffortRegistered(
        fact_id=@workflow_ledger.FactId("ef-ca"),
        project=proj,
        effort_id=camp_a,
        kind=Campaign,
        title=@workflow_ledger.DiscoveryTitle("Library Campaign"),
        provenance=prov(6100L),
      ),
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=3L,
      recorded_at=pub_test_ts(6200L),
      event=EffortRegistered(
        fact_id=@workflow_ledger.FactId("ef-cb"),
        project=proj,
        effort_id=camp_b,
        kind=Campaign,
        title=@workflow_ledger.DiscoveryTitle("CLI Campaign"),
        provenance=prov(6200L),
      ),
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=4L,
      recorded_at=pub_test_ts(6300L),
      event=LinkAdded(
        fact_id=@workflow_ledger.FactId("l-ca-push"),
        link_id=@workflow_ledger.LinkId("l-ca-push"),
        from_ref=Effort(project=proj, effort_id=camp_a, kind=Campaign),
        to_ref=Effort(project=proj, effort_id=push_id, kind=Workstream),
        relation=ContributesTo,
        provenance=prov(6300L),
      ),
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=5L,
      recorded_at=pub_test_ts(6400L),
      event=LinkAdded(
        fact_id=@workflow_ledger.FactId("l-cb-push"),
        link_id=@workflow_ledger.LinkId("l-cb-push"),
        from_ref=Effort(project=proj, effort_id=camp_b, kind=Campaign),
        to_ref=Effort(project=proj, effort_id=push_id, kind=Workstream),
        relation=ContributesTo,
        provenance=prov(6400L),
      ),
    ),
    // Both campaigns link to the SAME shared PR #12 -> Workstream must count 1 distinct PR with 2 paths!
    @workflow_ledger.StoredLinkEvent(
      sequence=6L,
      recorded_at=pub_test_ts(6500L),
      event=LinkAdded(
        fact_id=@workflow_ledger.FactId("l-ca-pr"),
        link_id=@workflow_ledger.LinkId("l-ca-pr"),
        from_ref=Effort(project=proj, effort_id=camp_a, kind=Campaign),
        to_ref=pr_shared.to_entity_ref(),
        relation=ProducesArtifact,
        provenance=prov(6500L),
      ),
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=7L,
      recorded_at=pub_test_ts(6600L),
      event=LinkAdded(
        fact_id=@workflow_ledger.FactId("l-cb-pr"),
        link_id=@workflow_ledger.LinkId("l-cb-pr"),
        from_ref=Effort(project=proj, effort_id=camp_b, kind=Campaign),
        to_ref=pr_shared.to_entity_ref(),
        relation=ProducesArtifact,
        provenance=prov(6600L),
      ),
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=8L,
      recorded_at=pub_test_ts(6700L),
      event=LinkAdded(
        fact_id=@workflow_ledger.FactId("l-ca-rev3"),
        link_id=@workflow_ledger.LinkId("l-ca-rev3"),
        from_ref=Effort(project=proj, effort_id=camp_a, kind=Campaign),
        to_ref=rev3_ref.to_entity_ref(),
        relation=DeliversRevision,
        provenance=prov(6700L),
      ),
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=9L,
      recorded_at=pub_test_ts(6800L),
      event=ObservationRecorded(
        fact_id=@workflow_ledger.FactId("obs-pr-merged"),
        observation=PullRequestStateObserved(
          pr=pr_shared,
          state=Merged,
          authoritative=true,
        ),
        provenance=prov(6800L),
      ),
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=10L,
      recorded_at=pub_test_ts(6900L),
      event=ObservationRecorded(
        fact_id=@workflow_ledger.FactId("obs-rel"),
        observation=ReleasePublished(
          release=rel_v1,
          delivered_revision=Some(rev3_ref),
        ),
        provenance=prov(6900L),
      ),
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=11L,
      recorded_at=pub_test_ts(7000L),
      event=ObservationRecorded(
        fact_id=@workflow_ledger.FactId("obs-fb"),
        observation=ReleaseFeedbackRecorded(
          release=rel_v1,
          origin_discovery=disc_id,
          origin_revision=@workflow_ledger.RevisionNumber(3),
          followup_discovery=@workflow_ledger.DiscoveryId("battery-indexing"),
          summary=@workflow_ledger.Rationale("Battery drain during indexing"),
        ),
        provenance=prov(7000L),
      ),
    ),
  ]
  (proj, [(disc_id, disc_events)], link_events)
}

///|
test "portable reports verify ready backlog vs delivered r3, overlapping effort PR deduplication with two paths, unknown outcomes, and published scope isolation" {
  let (proj, discoveries, links) = rep_test_fixture()
  let now = pub_test_ts(9000L)
  let priv_sources : @workflow_ledger.ReportSourceBundle = PrivateSources(
    project=proj,
    discoveries~,
    links~,
    published_commit_id=None,
    published_history=None,
    pending_conflicts=[],
    repair_state=@workflow_ledger.PrivateRepairState::none(),
  )

  let handoffs = @workflow_ledger.build_handoffs_report(
    priv_sources,
    verified_at=now,
  )
  let private_history = @workflow_ledger.build_history_report(
    priv_sources,
    verified_at=now,
  )
  assert_eq(
    private_history.discoveries[0].handoffs[0].workspace,
    Some({ project: proj, workspace: pub_test_workspace(), }),
  )
  let progress = @workflow_ledger.build_progress_report(
    priv_sources,
    filter_effort=Some(@workflow_ledger.EffortId("push-q3")),
    verified_at=now,
  )
  let outcomes = @workflow_ledger.build_outcomes_report(
    priv_sources,
    verified_at=now,
  )
  let pub_unconfigured : @workflow_ledger.ReportSourceBundle = PublishedSources(
    project=proj,
    journal_configured=false,
    published_commit_id=None,
    published_history=None,
    pending_conflicts=[],
    missing_reason=None,
  )
  let unconf_hist = @workflow_ledger.build_history_report(
    pub_unconfigured,
    verified_at=now,
  )
  let empty_hist = @journal.History::from_committed([])
  let plan = @workflow_ledger.plan_publication(
    project=proj,
    workspace=pub_test_workspace(),
    branch=@workflow_ledger.JournalBranchName::default_branch(),
    selection=AllEligible,
    discoveries=discoveries[:],
    links=links[:],
    published_history=empty_hist,
    pending_batches=[],
  )
  let mut pub_hist = empty_hist
  for b in plan.batches() {
    for event in b.batch().events {
      assert_false(
        @utf8.decode(event.payload).contains(pub_test_workspace().to_string()),
      )
    }
    pub_hist = pub_hist.append(b.batch())
  }
  let pub_sources : @workflow_ledger.ReportSourceBundle = PublishedSources(
    project=proj,
    journal_configured=true,
    published_commit_id=Some(@app.WireGitCommitId("c".repeat(40))),
    published_history=Some(pub_hist),
    pending_conflicts=[],
    missing_reason=None,
  )
  let pub_history_rep = @workflow_ledger.build_history_report(
    pub_sources,
    verified_at=now,
  )
  let pub_history_filtered = @workflow_ledger.filter_history_report(
    pub_history_rep,
    Some(@app.WireDiscoveryId("offline-search")),
    None,
  )
  let pub_history_direct = @workflow_ledger.build_history_report(
    pub_sources,
    filter_discovery=Some(@workflow_ledger.DiscoveryId("offline-search")),
    verified_at=now,
  )
  let pub_json = pub_history_rep.to_json().stringify()
  @expect.expect_all(s => {
    // Ready backlog has revision 4 (unlinked); handed_off has revision 3 with its delivery links and superseded_by=4.
    s.expect(handoffs.ready_backlog.length()).to_equal(1)
    s.expect(handoffs.ready_backlog[0].revision.to_int()).to_equal(4)
    s.expect(handoffs.handed_off.length()).to_equal(1)
    s.expect(handoffs.handed_off[0].revision.to_int()).to_equal(3)
    s
    .expect(handoffs.handed_off[0].superseded_by_revision.map(r => r.to_int()))
    .to_equal(Some(4))
    s.expect(handoffs.handed_off[0].delivered_in_releases.length()).to_equal(1)
    s.expect(handoffs.freshness.coverage).to_equal(Complete)
    // Overlapping effort: push-q3 counts 1 distinct PR and preserves BOTH campaign paths!
    s.expect(progress.efforts.length()).to_equal(1)
    s.expect(progress.efforts[0].distinct_pr_count).to_equal(1)
    s.expect(progress.efforts[0].distinct_prs.length()).to_equal(1)
    s.expect(progress.efforts[0].distinct_prs[0].paths.length()).to_equal(2)
    s.expect(progress.efforts[0].delivered_revisions.length()).to_equal(1)
    s
    .expect(progress.efforts[0].delivered_revisions[0].revision.to_int())
    .to_equal(3)
    // Outcomes: release v1.4.0 has NO outcome assessment -> Unknown with explicit missing_evidence + feedback link.
    s.expect(outcomes.releases.length()).to_equal(1)
    s.expect(outcomes.releases[0].goal_status).to_equal(Unknown)
    s.expect(outcomes.releases[0].missing_evidence.is_empty()).to_be_false()
    s.expect(outcomes.releases[0].feedback.length()).to_equal(1)
    s
    .expect(outcomes.releases[0].feedback[0].followup_discovery.to_string())
    .to_equal("battery-indexing")
    // Published scope without configured journal reports explicit Incomplete and leaks ZERO private drafts!
    s.expect(unconf_hist.freshness.coverage is Incomplete(..)).to_be_true()
    s.expect(unconf_hist.discoveries.is_empty()).to_be_true()
    // Published scope excludes PRIVATE_DRAFT_CANARY, uses wf/d/... stream keys, and filters identically!
    s.expect(pub_json.contains("PRIVATE_DRAFT_CANARY")).to_be_false()
    s.expect(pub_history_rep.freshness.scope).to_equal(Published)
    s.expect(pub_history_rep.freshness.coverage).to_equal(Complete)
    s.expect(pub_history_rep.discoveries.length()).to_equal(1)
    s.expect(pub_history_rep.discoveries[0].revisions.length()).to_equal(2)
    s.expect(pub_history_rep.discoveries[0].handoffs.length()).to_equal(1)
    s
    .expect(pub_history_rep.discoveries[0].handoffs[0].workspace)
    .to_equal(None)
    s
    .expect(
      pub_history_rep.timeline
      .iter()
      .any(t => t.source_stream == "wf/d/offline-search"),
    )
    .to_be_true()
    s.expect(pub_history_filtered).to_equal(pub_history_direct)
  })
}

///|
test "detect_prefix_lineage_mismatch flags same-version and skipped-boundary forward replacement" {
  let proj = @app.ProjectId("urn:mc:proj:search-11223344")
  let disc_id = @workflow_ledger.DiscoveryId("offline-search")
  let sid = @workflow_ledger.published_discovery_stream_id(disc_id)
  let ev1 = @workflow_ledger.StoredLedgerEvent(
    sequence=1L,
    recorded_at=pub_test_ts(1000L),
    event=DiscoveryRecorded(
      fact_id=@workflow_ledger.FactId("d-1"),
      project=proj,
      discovery_id=disc_id,
      title=@workflow_ledger.DiscoveryTitle("Offline Search"),
      producer=@workflow_ledger.ProducerRef("researcher:maya"),
      source_ref=@workflow_ledger.SourceRef("notes/offline-search.md"),
      rationale=@workflow_ledger.Rationale("Initial"),
      recorded_at=pub_test_ts(1000L),
    ),
  )
  let ev2 = @workflow_ledger.StoredLedgerEvent(
    sequence=2L,
    recorded_at=pub_test_ts(2000L),
    event=RevisionRecorded(
      fact_id=@workflow_ledger.FactId("r-1"),
      revision=@workflow_ledger.RevisionNumber(1),
      supersedes=None,
      intent_uri=None,
      source_ref=@workflow_ledger.SourceRef("kb/offline-search.md"),
      source_digest=@workflow_ledger.SourceDigest("fnv1a64:0123456789abcdef:10"),
      status=Ready,
      producer=@workflow_ledger.ProducerRef("pm:alex"),
      rationale=@workflow_ledger.Rationale("Ready"),
      recorded_at=pub_test_ts(2000L),
    ),
  )
  // History 1: 1-event batch at v=1.
  let empty = @journal.History::from_committed([])
  let plan1 = @workflow_ledger.plan_publication(
    project=proj,
    workspace=pub_test_workspace(),
    branch=@workflow_ledger.JournalBranchName::default_branch(),
    selection=AllEligible,
    discoveries=[(disc_id, [ev1])],
    links=[],
    published_history=empty,
    pending_batches=[],
  )
  let mut h1 = empty
  for b in plan1.batches() {
    h1 = h1.append(b.batch())
  }
  let tail1 = h1.tail(sid)
  // Genuine forward extension from h1 -> h2 (v=1 boundary preserved!).
  let plan2 = @workflow_ledger.plan_publication(
    project=proj,
    workspace=pub_test_workspace(),
    branch=@workflow_ledger.JournalBranchName::default_branch(),
    selection=AllEligible,
    discoveries=[(disc_id, [ev1, ev2])],
    links=[],
    published_history=h1,
    pending_batches=[],
  )
  let mut h2_valid = h1
  for b in plan2.batches() {
    h2_valid = h2_valid.append(b.batch())
  }
  let tail2_valid = h2_valid.tail(sid)
  // Replaced history: single 2-event batch starting from empty -> v=2 with NO v=1 boundary!
  let plan_rewritten = @workflow_ledger.plan_publication(
    project=proj,
    workspace=pub_test_workspace(),
    branch=@workflow_ledger.JournalBranchName::default_branch(),
    selection=AllEligible,
    discoveries=[(disc_id, [ev1, ev2])],
    links=[],
    published_history=empty,
    pending_batches=[],
  )
  let mut h2_rewritten = empty
  for b in plan_rewritten.batches() {
    h2_rewritten = h2_rewritten.append(b.batch())
  }
  let tail2_rewritten = h2_rewritten.tail(sid)

  let indexed : Array[@app.WireStreamSourceProgress] = [
    PublishedStream(
      stream_id=@app.WireStreamKey(sid.as_string()),
      version=@app.WireStreamPosition(1L),
      digest=@app.WireStreamDigest(tail1.digest),
    ),
  ]
  let m_same_ver = @workflow_ledger.detect_prefix_lineage_mismatch(
    indexed_progress=indexed[:],
    current_progress=[
      PublishedStream(
        stream_id=@app.WireStreamKey(sid.as_string()),
        version=@app.WireStreamPosition(1L),
        digest=@app.WireStreamDigest("b".repeat(64)),
      ),
    ],
    current_published_history=None,
  )
  let m_valid_ext = @workflow_ledger.detect_prefix_lineage_mismatch(
    indexed_progress=indexed[:],
    current_progress=[
      PublishedStream(
        stream_id=@app.WireStreamKey(sid.as_string()),
        version=@app.WireStreamPosition(2L),
        digest=@app.WireStreamDigest(tail2_valid.digest),
      ),
    ],
    current_published_history=Some(h2_valid),
  )
  let m_skipped_boundary = @workflow_ledger.detect_prefix_lineage_mismatch(
    indexed_progress=indexed[:],
    current_progress=[
      PublishedStream(
        stream_id=@app.WireStreamKey(sid.as_string()),
        version=@app.WireStreamPosition(2L),
        digest=@app.WireStreamDigest(tail2_rewritten.digest),
      ),
    ],
    current_published_history=Some(h2_rewritten),
  )
  let m_missing_hist = @workflow_ledger.detect_prefix_lineage_mismatch(
    indexed_progress=indexed[:],
    current_progress=[
      PublishedStream(
        stream_id=@app.WireStreamKey(sid.as_string()),
        version=@app.WireStreamPosition(2L),
        digest=@app.WireStreamDigest(tail2_valid.digest),
      ),
    ],
    current_published_history=None,
  )
  @expect.expect_all(s => {
    s.expect(m_same_ver.length()).to_equal(1)
    s
    .expect(m_same_ver[0].contains("changed lineage at version 1"))
    .to_be_true()
    s.expect(m_valid_ext.length()).to_equal(0)
    s.expect(m_skipped_boundary.length()).to_equal(1)
    s
    .expect(m_skipped_boundary[0].contains("replaced prefix lineage"))
    .to_be_true()
    s.expect(m_missing_hist.length()).to_equal(1)
  })
}

///|
test "traverse_effort_paths enforces link relations, traverses WorkItem chains, surfaces run discrepancies, marks retracted links inactive, and handles cycles" {
  let proj = @app.ProjectId("urn:mc:proj:search-11223344")
  let disc_id = @workflow_ledger.DiscoveryId("offline-search")
  let prov = @workflow_ledger.ObservationProvenance(
    producer=@workflow_ledger.ProducerRef("pm:alex"),
    source=@workflow_ledger.SourceAuthorityId("github.com"),
    source_revision=@workflow_ledger.SourceRevision("sha-1"),
    observed_at=pub_test_ts(1000L),
    rationale=@workflow_ledger.Rationale("Graph test"),
  )
  let eff_a = @workflow_ledger.EffortId("eff-a")
  let eff_b = @workflow_ledger.EffortId("eff-b")
  let wi = @workflow_ledger.WorkItemKey("WI-101")
  let run_id = @app.LiveRunId("run-101")
  let pr = @workflow_ledger.PullRequestRef(
    project=proj,
    forge=@workflow_ledger.ForgeHost("github.com"),
    repository=@workflow_ledger.RepositorySlug("acme/repo"),
    number=@workflow_ledger.PullRequestNumber(7),
  )
  let disc_events : ReadOnlyArray[@workflow_ledger.StoredLedgerEvent] = [
    @workflow_ledger.StoredLedgerEvent(
      sequence=1L,
      recorded_at=pub_test_ts(1000L),
      event=DiscoveryRecorded(
        fact_id=@workflow_ledger.FactId("d-1"),
        project=proj,
        discovery_id=disc_id,
        title=@workflow_ledger.DiscoveryTitle("Offline Search"),
        producer=@workflow_ledger.ProducerRef("pm:alex"),
        source_ref=@workflow_ledger.SourceRef("notes/a.md"),
        rationale=@workflow_ledger.Rationale("Idea"),
        recorded_at=pub_test_ts(1000L),
      ),
    ),
    @workflow_ledger.StoredLedgerEvent(
      sequence=2L,
      recorded_at=pub_test_ts(2000L),
      event=RevisionRecorded(
        fact_id=@workflow_ledger.FactId("r-1"),
        revision=@workflow_ledger.RevisionNumber(1),
        supersedes=None,
        intent_uri=None,
        source_ref=@workflow_ledger.SourceRef("kb/a.md"),
        source_digest=@workflow_ledger.SourceDigest(
          "fnv1a64:0123456789abcdef:10",
        ),
        status=Ready,
        producer=@workflow_ledger.ProducerRef("pm:alex"),
        rationale=@workflow_ledger.Rationale("Ready r1"),
        recorded_at=pub_test_ts(2000L),
      ),
    ),
  ]
  let link_events : ReadOnlyArray[@workflow_ledger.StoredLinkEvent] = [
    @workflow_ledger.StoredLinkEvent(
      sequence=1L,
      recorded_at=pub_test_ts(3000L),
      event=EffortRegistered(
        fact_id=@workflow_ledger.FactId("ef-a"),
        project=proj,
        effort_id=eff_a,
        kind=Campaign,
        title=@workflow_ledger.DiscoveryTitle("Effort A"),
        provenance=prov,
      ),
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=2L,
      recorded_at=pub_test_ts(3100L),
      event=EffortRegistered(
        fact_id=@workflow_ledger.FactId("ef-b"),
        project=proj,
        effort_id=eff_b,
        kind=Campaign,
        title=@workflow_ledger.DiscoveryTitle("Effort B"),
        provenance=prov,
      ),
    ),
    // Mutual cycle A <-> B must terminate cleanly!
    @workflow_ledger.StoredLinkEvent(
      sequence=3L,
      recorded_at=pub_test_ts(3200L),
      event=LinkAdded(
        fact_id=@workflow_ledger.FactId("l-ab"),
        link_id=@workflow_ledger.LinkId("l-ab"),
        from_ref=Effort(project=proj, effort_id=eff_a, kind=Campaign),
        to_ref=Effort(project=proj, effort_id=eff_b, kind=Campaign),
        relation=ContributesTo,
        provenance=prov,
      ),
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=4L,
      recorded_at=pub_test_ts(3300L),
      event=LinkAdded(
        fact_id=@workflow_ledger.FactId("l-ba"),
        link_id=@workflow_ledger.LinkId("l-ba"),
        from_ref=Effort(project=proj, effort_id=eff_b, kind=Campaign),
        to_ref=Effort(project=proj, effort_id=eff_a, kind=Campaign),
        relation=ContributesTo,
        provenance=prov,
      ),
    ),
    // WorkItem-mediated chain: run -> WorkItem -> eff_a, WorkItem --ProducesArtifact--> PR.
    @workflow_ledger.StoredLinkEvent(
      sequence=5L,
      recorded_at=pub_test_ts(3400L),
      event=LinkAdded(
        fact_id=@workflow_ledger.FactId("l-wi-a"),
        link_id=@workflow_ledger.LinkId("l-wi-a"),
        from_ref=WorkItem(project=proj, work_item_id=wi),
        to_ref=Effort(project=proj, effort_id=eff_a, kind=Campaign),
        relation=ContributesTo,
        provenance=prov,
      ),
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=6L,
      recorded_at=pub_test_ts(3500L),
      event=LinkAdded(
        fact_id=@workflow_ledger.FactId("l-run-wi"),
        link_id=@workflow_ledger.LinkId("l-run-wi"),
        from_ref=LiveRun(project=proj, run_id~),
        to_ref=WorkItem(project=proj, work_item_id=wi),
        relation=ExecutesFor,
        provenance=prov,
      ),
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=7L,
      recorded_at=pub_test_ts(3600L),
      event=LinkAdded(
        fact_id=@workflow_ledger.FactId("l-wi-pr"),
        link_id=@workflow_ledger.LinkId("l-wi-pr"),
        from_ref=WorkItem(project=proj, work_item_id=wi),
        to_ref=pr.to_entity_ref(),
        relation=ProducesArtifact,
        provenance=prov,
      ),
    ),
    // FeedbackFrom link to discovery@r1 MUST NOT mark r1 delivered or drop it from ready_backlog!
    @workflow_ledger.StoredLinkEvent(
      sequence=8L,
      recorded_at=pub_test_ts(3700L),
      event=LinkAdded(
        fact_id=@workflow_ledger.FactId("l-fb"),
        link_id=@workflow_ledger.LinkId("l-fb"),
        from_ref=Effort(project=proj, effort_id=eff_a, kind=Campaign),
        to_ref=DiscoveryRevision(
          project=proj,
          discovery_id=disc_id,
          revision=@workflow_ledger.RevisionNumber(1),
        ),
        relation=FeedbackFrom,
        provenance=prov,
      ),
    ),
    // Retracted LinkAdded must have active == false in MaterializedReportBundle.links!
    @workflow_ledger.StoredLinkEvent(
      sequence=9L,
      recorded_at=pub_test_ts(3800L),
      event=LinkAdded(
        fact_id=@workflow_ledger.FactId("l-retract-src"),
        link_id=@workflow_ledger.LinkId("l-retract"),
        from_ref=WorkItem(
          project=proj,
          work_item_id=@workflow_ledger.WorkItemKey("WI-RETRACT"),
        ),
        to_ref=Effort(project=proj, effort_id=eff_a, kind=Campaign),
        relation=ContributesTo,
        provenance=prov,
      ),
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=10L,
      recorded_at=pub_test_ts(3900L),
      event=FactCorrected(
        fact_id=@workflow_ledger.FactId("corr-retract"),
        corrects_fact=@workflow_ledger.FactId("l-retract-src"),
        resolution=Retracted,
        provenance=prov,
      ),
    ),
    // Disputed run outcome must surface in both eff-a and eff-b discrepancies/blockers!
    @workflow_ledger.StoredLinkEvent(
      sequence=11L,
      recorded_at=pub_test_ts(4000L),
      event=ObservationRecorded(
        fact_id=@workflow_ledger.FactId("obs-run-101"),
        observation=RunOutcomeObserved(
          run=@workflow_ledger.LiveRunRef(project=proj, run_id~),
          outcome=Succeeded,
        ),
        provenance=prov,
      ),
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=12L,
      recorded_at=pub_test_ts(4100L),
      event=FactCorrected(
        fact_id=@workflow_ledger.FactId("corr-dispute-run"),
        corrects_fact=@workflow_ledger.FactId("obs-run-101"),
        resolution=Disputed(authoritative_fact=None),
        provenance=prov,
      ),
    ),
  ]
  let bundle = @workflow_ledger.ReportSourceBundle::PrivateSources(
    project=proj,
    discoveries=[(disc_id, disc_events)],
    links=link_events,
    published_commit_id=None,
    published_history=None,
    pending_conflicts=[],
    repair_state=@workflow_ledger.PrivateRepairState::none(),
  )
  let mat = @workflow_ledger.materialize_report_index_bundle(
    bundle,
    index_backend=PortableFold,
    verified_at=pub_test_ts(5000L),
  )
  let eff_b_prog = mat.progress.efforts
    .iter()
    .find_first(e => e.effort_id.to_string() == "eff-b")
  let retracted_link_row = mat.links
    .iter()
    .find_first(l => l.link_id.as_str() == "l-retract")
  @expect.expect_all(s => {
    // FeedbackFrom did NOT suppress r1 from ready_backlog!
    s.expect(mat.handoffs.ready_backlog.length()).to_equal(1)
    s.expect(mat.handoffs.ready_backlog[0].revision.to_int()).to_equal(1)
    // WorkItem-mediated run + PR + work item reached on eff-b through cycle-safe traversal!
    s.expect(eff_b_prog.map(e => e.distinct_work_count)).to_equal(Some(1))
    s.expect(eff_b_prog.map(e => e.distinct_run_count)).to_equal(Some(1))
    s.expect(eff_b_prog.map(e => e.distinct_pr_count)).to_equal(Some(1))
    // Disputed run outcome surfaces on eff-b!
    s.expect(eff_b_prog.map(e => e.discrepancies.length())).to_equal(Some(1))
    s.expect(eff_b_prog.map(e => e.blockers.length() >= 1)).to_equal(Some(true))
    // Retracted LinkAdded row has active == false!
    s.expect(retracted_link_row.map(l => l.active)).to_equal(Some(false))
  })
}

///|
test "build_outcomes_report preserves delivered_revision when a later sparse ReleasePublished omits it" {
  let proj = @app.ProjectId("urn:mc:proj:search-11223344")
  let disc_id = @workflow_ledger.DiscoveryId("offline-search")
  let rel = @workflow_ledger.ReleaseRef(
    project=proj,
    forge=@workflow_ledger.ForgeHost("github.com"),
    repository=@workflow_ledger.RepositorySlug("acme/search-cli"),
    tag=@workflow_ledger.ReleaseTag("v1.0.0"),
  )
  let rev3 = @workflow_ledger.DiscoveryRevisionRef(
    project=proj,
    discovery_id=disc_id,
    revision=@workflow_ledger.RevisionNumber(3),
  )
  let prov1 = @workflow_ledger.ObservationProvenance(
    producer=@workflow_ledger.ProducerRef("ci:release"),
    source=@workflow_ledger.SourceAuthorityId("github.com"),
    source_revision=@workflow_ledger.SourceRevision("sha-1"),
    observed_at=pub_test_ts(1000L),
    rationale=@workflow_ledger.Rationale(
      "Initial release observation with revision",
    ),
  )
  let prov2 = @workflow_ledger.ObservationProvenance(
    producer=@workflow_ledger.ProducerRef("ci:release"),
    source=@workflow_ledger.SourceAuthorityId("github.com"),
    source_revision=@workflow_ledger.SourceRevision("sha-2"),
    observed_at=pub_test_ts(2000L),
    rationale=@workflow_ledger.Rationale("Follow-up sparse release observation"),
  )
  let link_events : ReadOnlyArray[@workflow_ledger.StoredLinkEvent] = [
    @workflow_ledger.StoredLinkEvent(
      sequence=1L,
      recorded_at=pub_test_ts(1000L),
      event=ObservationRecorded(
        fact_id=@workflow_ledger.FactId("obs-rel-1"),
        observation=ReleasePublished(release=rel, delivered_revision=Some(rev3)),
        provenance=prov1,
      ),
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=2L,
      recorded_at=pub_test_ts(2000L),
      event=ObservationRecorded(
        fact_id=@workflow_ledger.FactId("obs-rel-2"),
        observation=ReleasePublished(release=rel, delivered_revision=None),
        provenance=prov2,
      ),
    ),
  ]
  let bundle = @workflow_ledger.ReportSourceBundle::PrivateSources(
    project=proj,
    discoveries=[],
    links=link_events,
    published_commit_id=None,
    published_history=None,
    pending_conflicts=[],
    repair_state=@workflow_ledger.PrivateRepairState::none(),
  )
  let report = @workflow_ledger.build_outcomes_report(
    bundle,
    verified_at=pub_test_ts(3000L),
  )
  @expect.expect_all(s => {
    s.expect(report.releases.length()).to_equal(1)
    s
    .expect(
      report.releases[0].delivered_revision.map(r => {
        (r.discovery_id.to_string(), r.revision.to_int())
      }),
    )
    .to_equal(Some(("offline-search", 3)))
  })
}

///|
test "progress and history reports mark coverage Incomplete when attribution paths exceed depth or path-count bounds" {
  let proj = @app.ProjectId("urn:mc:proj:trunc-11223344")
  let prov = @workflow_ledger.ObservationProvenance(
    producer=@workflow_ledger.ProducerRef("pm:alex"),
    source=@workflow_ledger.SourceAuthorityId("github.com"),
    source_revision=@workflow_ledger.SourceRevision("sha-1"),
    observed_at=pub_test_ts(1000L),
    rationale=@workflow_ledger.Rationale("Truncation test"),
  )
  let pr_deep = @workflow_ledger.PullRequestRef(
    project=proj,
    forge=@workflow_ledger.ForgeHost("github.com"),
    repository=@workflow_ledger.RepositorySlug("acme/deep"),
    number=@workflow_ledger.PullRequestNumber(1),
  )
  let pr_wide = @workflow_ledger.PullRequestRef(
    project=proj,
    forge=@workflow_ledger.ForgeHost("github.com"),
    repository=@workflow_ledger.RepositorySlug("acme/wide"),
    number=@workflow_ledger.PullRequestNumber(2),
  )
  let links : Array[@workflow_ledger.StoredLinkEvent] = []
  let mut seq = 0L
  let push_link = fn(ev : @workflow_ledger.LedgerLinkEvent) raise {
    seq += 1L
    links.push(
      @workflow_ledger.StoredLinkEvent(
        sequence=seq,
        recorded_at=pub_test_ts(1000L + seq),
        event=ev,
      ),
    )
  }

  // Case A: Chain of 18 efforts (exceeds max_depth = 16) reaching pr_deep.
  let root_deep = @workflow_ledger.EffortId("deep-0")
  for i = 0; i < 18; i = i + 1 {
    let eid = @workflow_ledger.EffortId("deep-\{i}")
    push_link(
      EffortRegistered(
        fact_id=@workflow_ledger.FactId("ef-deep-\{i}"),
        project=proj,
        effort_id=eid,
        kind=Campaign,
        title=@workflow_ledger.DiscoveryTitle("Deep \{i}"),
        provenance=prov,
      ),
    )
  }
  for i = 1; i < 18; i = i + 1 {
    push_link(
      LinkAdded(
        fact_id=@workflow_ledger.FactId("l-deep-\{i}"),
        link_id=@workflow_ledger.LinkId("l-deep-\{i}"),
        from_ref=Effort(
          project=proj,
          effort_id=@workflow_ledger.EffortId("deep-\{i}"),
          kind=Campaign,
        ),
        to_ref=Effort(
          project=proj,
          effort_id=@workflow_ledger.EffortId("deep-\{i - 1}"),
          kind=Campaign,
        ),
        relation=ContributesTo,
        provenance=prov,
      ),
    )
  }
  push_link(
    LinkAdded(
      fact_id=@workflow_ledger.FactId("l-deep-pr"),
      link_id=@workflow_ledger.LinkId("l-deep-pr"),
      from_ref=pr_deep.to_entity_ref(),
      to_ref=Effort(
        project=proj,
        effort_id=@workflow_ledger.EffortId("deep-17"),
        kind=Campaign,
      ),
      relation=ContributesTo,
      provenance=prov,
    ),
  )

  // Case B: Wide graph with 65 parallel intermediate efforts (exceeds max_paths_per_node = 64) to pr_wide.
  let root_wide = @workflow_ledger.EffortId("wide-root")
  push_link(
    EffortRegistered(
      fact_id=@workflow_ledger.FactId("ef-wide-root"),
      project=proj,
      effort_id=root_wide,
      kind=Workstream,
      title=@workflow_ledger.DiscoveryTitle("Wide Root"),
      provenance=prov,
    ),
  )
  for i = 0; i < 65; i = i + 1 {
    let mid = @workflow_ledger.EffortId("wide-mid-\{i}")
    push_link(
      EffortRegistered(
        fact_id=@workflow_ledger.FactId("ef-wide-mid-\{i}"),
        project=proj,
        effort_id=mid,
        kind=Campaign,
        title=@workflow_ledger.DiscoveryTitle("Wide Mid \{i}"),
        provenance=prov,
      ),
    )
    push_link(
      LinkAdded(
        fact_id=@workflow_ledger.FactId("l-wide-up-\{i}"),
        link_id=@workflow_ledger.LinkId("l-wide-up-\{i}"),
        from_ref=Effort(project=proj, effort_id=mid, kind=Campaign),
        to_ref=Effort(project=proj, effort_id=root_wide, kind=Workstream),
        relation=ContributesTo,
        provenance=prov,
      ),
    )
    push_link(
      LinkAdded(
        fact_id=@workflow_ledger.FactId("l-wide-pr-\{i}"),
        link_id=@workflow_ledger.LinkId("l-wide-pr-\{i}"),
        from_ref=pr_wide.to_entity_ref(),
        to_ref=Effort(project=proj, effort_id=mid, kind=Campaign),
        relation=ContributesTo,
        provenance=prov,
      ),
    )
  }

  // Case C: Simple non-truncated effort to verify filter_progress_report stays Complete for it.
  let simple_eff = @workflow_ledger.EffortId("simple-ok")
  push_link(
    EffortRegistered(
      fact_id=@workflow_ledger.FactId("ef-simple"),
      project=proj,
      effort_id=simple_eff,
      kind=Campaign,
      title=@workflow_ledger.DiscoveryTitle("Simple"),
      provenance=prov,
    ),
  )

  let bundle = @workflow_ledger.ReportSourceBundle::PrivateSources(
    project=proj,
    discoveries=[],
    links=ReadOnlyArray::from_array(links),
    published_commit_id=None,
    published_history=None,
    pending_conflicts=[],
    repair_state=@workflow_ledger.PrivateRepairState::none(),
  )
  let t = pub_test_ts(9000L)
  let unfiltered = @workflow_ledger.build_progress_report(bundle, verified_at=t)
  let deep_direct = @workflow_ledger.build_progress_report(
    bundle,
    filter_effort=Some(root_deep),
    verified_at=t,
  )
  let wide_direct = @workflow_ledger.build_progress_report(
    bundle,
    filter_effort=Some(root_wide),
    verified_at=t,
  )
  let simple_direct = @workflow_ledger.build_progress_report(
    bundle,
    filter_effort=Some(simple_eff),
    verified_at=t,
  )
  let simple_filtered = @workflow_ledger.filter_progress_report(
    unfiltered,
    Some(@app.WireEffortId("simple-ok")),
  )
  let hist_wide = @workflow_ledger.build_history_report(
    bundle,
    filter_effort=Some(root_wide),
    verified_at=t,
  )
  @expect.expect_all(s => {
    s.expect(deep_direct.efforts[0].distinct_pr_count).to_equal(1)
    s
    .expect(
      match deep_direct.freshness.coverage {
        Incomplete(missing~) =>
          missing.iter().any(m => m.contains("exceeded max depth"))
        _ => false
      },
    )
    .to_be_true()
    s.expect(wide_direct.efforts[0].distinct_pr_count).to_equal(1)
    s.expect(wide_direct.efforts[0].distinct_prs[0].paths.length()).to_equal(64)
    s
    .expect(
      match wide_direct.freshness.coverage {
        Incomplete(missing~) =>
          missing.iter().any(m => m.contains("exceeded max paths per node"))
        _ => false
      },
    )
    .to_be_true()
    s
    .expect(
      match hist_wide.freshness.coverage {
        Incomplete(missing~) =>
          missing.iter().any(m => m.contains("exceeded max paths per node"))
        _ => false
      },
    )
    .to_be_true()
    s.expect(simple_direct.freshness.coverage).to_equal(Complete)
    s.expect(simple_filtered).to_equal(simple_direct)
  })
}
