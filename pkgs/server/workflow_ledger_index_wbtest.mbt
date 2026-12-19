// Native SQLite workflow ledger report index whitebox tests
// (`add-workflow-ledger` Task 4.2 & local measurement for Task 4.3).
//
// Verifies:
// 1. Cold build, cached hit, incremental refresh, and clean rebuild after
//    deleting `reports_index.sqlite` produce bit-for-bit identical handoffs,
//    progress, outcomes, and history reports matching the pure portable fold.
// 2. Interrupted mid-refresh (via `before_commit_hook`) rolls back completely
//    so readers still see the exact previous complete snapshot and progress.
// 3. Same-version published prefix replacement marks reports `Stale`, failed
//    staged verification preserves the prior index untouched, and explicit
//    `rebuild` verifies equivalence and swaps cleanly.
// 4. Private (`scope = 'private'`) and published (`scope = 'published'`) rows
//    are strictly partitioned inside the same SQLite database with zero draft
//    canary leakage into published tables or snapshots.
// 5. Containment refuses SQLite index paths inside a Git repository.
// 6. Portable fallback refuses `rebuild` with `ReportIndexAdapterUnavailable`.

///|
fn SqliteWorkflowLedgerReportIndex::set_before_commit_hook(
  self : SqliteWorkflowLedgerReportIndex,
  hook : (() -> Unit raise WorkflowLedgerReportIndexError)?,
) -> Unit {
  self.before_commit_hook.val = hook
}

///|
fn SqliteWorkflowLedgerReportIndex::set_tamper_staged_bundle_hook(
  self : SqliteWorkflowLedgerReportIndex,
  hook : ((@workflow_ledger.MaterializedReportBundle) -> @workflow_ledger.MaterializedReportBundle)?,
) -> Unit {
  self.tamper_staged_bundle_hook.val = hook
}

///|
fn SqliteWorkflowLedgerReportIndex::db_path(
  self : SqliteWorkflowLedgerReportIndex,
  project_id : @app.ProjectId,
) -> String {
  self.project_dir(project_id).child(sqlite_report_index_file_name).to_string()
}

///|
fn idx_test_ts(ms : Int64) -> @app.UnixMillis {
  @app.UnixMillis(1_765_700_000_000L + ms) catch {
    _ => abort("valid index test timestamp")
  }
}

///|
fn idx_test_prov(ts_ms : Int64) -> @workflow_ledger.ObservationProvenance raise {
  @workflow_ledger.ObservationProvenance(
    producer=@workflow_ledger.ProducerRef("pm:alex"),
    source=@workflow_ledger.SourceAuthorityId("github.com"),
    source_revision=@workflow_ledger.SourceRevision("sha-1"),
    observed_at=idx_test_ts(ts_ms),
    rationale=@workflow_ledger.Rationale("SQLite index test fact"),
  )
}

///|
fn idx_test_fixture_events(
  proj : @app.ProjectId,
  include_rev4~ : Bool,
) -> (
  ReadOnlyArray[
    (
      @workflow_ledger.DiscoveryId,
      ReadOnlyArray[@workflow_ledger.StoredLedgerEvent],
    ),
  ],
  ReadOnlyArray[@workflow_ledger.StoredLinkEvent],
) raise {
  let disc_id = @workflow_ledger.DiscoveryId("offline-search")
  let uri = @intent.PortableIntentUri(
    "mc-intent:urn:mc:product:search/offline-search?path=kb%2Fsearch%2Foffline-search.md",
  )
  let wf = @app.WireWorkflowName("product-lifecycle-v1")
  let wf_dig = @app.WorkflowDigest("sha256:" + "a".repeat(64))
  let disc_arr : Array[@workflow_ledger.StoredLedgerEvent] = [
    @workflow_ledger.StoredLedgerEvent(
      sequence=1L,
      recorded_at=idx_test_ts(1000L),
      event=DiscoveryRecorded(
        fact_id=@workflow_ledger.FactId("d-1"),
        project=proj,
        discovery_id=disc_id,
        title=@workflow_ledger.DiscoveryTitle("Offline Search"),
        producer=@workflow_ledger.ProducerRef("researcher:maya"),
        source_ref=@workflow_ledger.SourceRef("notes/offline-search.md"),
        rationale=@workflow_ledger.Rationale("Field engineers lose signal"),
        recorded_at=idx_test_ts(1000L),
      ),
    ),
    @workflow_ledger.StoredLedgerEvent(
      sequence=2L,
      recorded_at=idx_test_ts(2000L),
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
        rationale=@workflow_ledger.Rationale("PRIVATE_DRAFT_SQLITE_CANARY"),
        recorded_at=idx_test_ts(2000L),
      ),
    ),
    @workflow_ledger.StoredLedgerEvent(
      sequence=3L,
      recorded_at=idx_test_ts(3000L),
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
        rationale=@workflow_ledger.Rationale("Ready for delivery"),
        recorded_at=idx_test_ts(3000L),
      ),
    ),
    @workflow_ledger.StoredLedgerEvent(
      sequence=4L,
      recorded_at=idx_test_ts(4000L),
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
        evidence_refs=[@workflow_ledger.EvidenceRef("kb/search/review.md")],
        producer=@workflow_ledger.ProducerRef("pm:alex"),
        rationale=@workflow_ledger.Rationale("Offer revision 3"),
        recorded_at=idx_test_ts(4000L),
      ),
    ),
  ]
  if include_rev4 {
    disc_arr.push(
      @workflow_ledger.StoredLedgerEvent(
        sequence=5L,
        recorded_at=idx_test_ts(5000L),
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
          rationale=@workflow_ledger.Rationale("Revision 4 ranking"),
          recorded_at=idx_test_ts(5000L),
        ),
      ),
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
  let r3_ref = @workflow_ledger.DiscoveryRevisionRef(
    project=proj,
    discovery_id=disc_id,
    revision=@workflow_ledger.RevisionNumber(3),
  )
  let links : Array[@workflow_ledger.StoredLinkEvent] = [
    @workflow_ledger.StoredLinkEvent(
      sequence=1L,
      recorded_at=idx_test_ts(6000L),
      event=EffortRegistered(
        fact_id=@workflow_ledger.FactId("ef-push"),
        project=proj,
        effort_id=push_id,
        kind=Workstream,
        title=@workflow_ledger.DiscoveryTitle("Q3 Push"),
        provenance=idx_test_prov(6000L),
      ),
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=2L,
      recorded_at=idx_test_ts(6100L),
      event=EffortRegistered(
        fact_id=@workflow_ledger.FactId("ef-lib"),
        project=proj,
        effort_id=camp_a,
        kind=Campaign,
        title=@workflow_ledger.DiscoveryTitle("Library Campaign"),
        provenance=idx_test_prov(6100L),
      ),
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=3L,
      recorded_at=idx_test_ts(6200L),
      event=EffortRegistered(
        fact_id=@workflow_ledger.FactId("ef-cli"),
        project=proj,
        effort_id=camp_b,
        kind=Campaign,
        title=@workflow_ledger.DiscoveryTitle("CLI Campaign"),
        provenance=idx_test_prov(6200L),
      ),
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=4L,
      recorded_at=idx_test_ts(6300L),
      event=LinkAdded(
        fact_id=@workflow_ledger.FactId("l-a"),
        link_id=@workflow_ledger.LinkId("l-a"),
        from_ref=Effort(project=proj, effort_id=camp_a, kind=Campaign),
        to_ref=Effort(project=proj, effort_id=push_id, kind=Workstream),
        relation=ContributesTo,
        provenance=idx_test_prov(6300L),
      ),
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=5L,
      recorded_at=idx_test_ts(6400L),
      event=LinkAdded(
        fact_id=@workflow_ledger.FactId("l-b"),
        link_id=@workflow_ledger.LinkId("l-b"),
        from_ref=Effort(project=proj, effort_id=camp_b, kind=Campaign),
        to_ref=Effort(project=proj, effort_id=push_id, kind=Workstream),
        relation=ContributesTo,
        provenance=idx_test_prov(6400L),
      ),
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=6L,
      recorded_at=idx_test_ts(6500L),
      event=LinkAdded(
        fact_id=@workflow_ledger.FactId("l-pr-a"),
        link_id=@workflow_ledger.LinkId("l-pr-a"),
        from_ref=pr_shared.to_entity_ref(),
        to_ref=Effort(project=proj, effort_id=camp_a, kind=Campaign),
        relation=ContributesTo,
        provenance=idx_test_prov(6500L),
      ),
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=7L,
      recorded_at=idx_test_ts(6600L),
      event=LinkAdded(
        fact_id=@workflow_ledger.FactId("l-pr-b"),
        link_id=@workflow_ledger.LinkId("l-pr-b"),
        from_ref=pr_shared.to_entity_ref(),
        to_ref=Effort(project=proj, effort_id=camp_b, kind=Campaign),
        relation=ContributesTo,
        provenance=idx_test_prov(6600L),
      ),
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=8L,
      recorded_at=idx_test_ts(6700L),
      event=LinkAdded(
        fact_id=@workflow_ledger.FactId("l-deliv-r3"),
        link_id=@workflow_ledger.LinkId("l-deliv-r3"),
        from_ref=Effort(project=proj, effort_id=push_id, kind=Workstream),
        to_ref=r3_ref.to_entity_ref(),
        relation=DeliversRevision,
        provenance=idx_test_prov(6700L),
      ),
    ),
  ]
  (
    [(disc_id, ReadOnlyArray::from_array(disc_arr))],
    ReadOnlyArray::from_array(links),
  )
}

///|
fn make_published_history(
  proj : @app.ProjectId,
  disc_id : @workflow_ledger.DiscoveryId,
  title_text : String,
  fact_id_text : String,
) -> @journal.History raise {
  let ev = @workflow_ledger.StoredLedgerEvent(
    sequence=1L,
    recorded_at=idx_test_ts(1000L),
    event=DiscoveryRecorded(
      fact_id=@workflow_ledger.FactId(fact_id_text),
      project=proj,
      discovery_id=disc_id,
      title=@workflow_ledger.DiscoveryTitle(title_text),
      producer=@workflow_ledger.ProducerRef("researcher:maya"),
      source_ref=@workflow_ledger.SourceRef("notes/offline-search.md"),
      rationale=@workflow_ledger.Rationale("Published fact"),
      recorded_at=idx_test_ts(1000L),
    ),
  )
  let ws_id = @app.WorkspaceId("urn:mc:ws:test-11223344")
  let empty_hist = @journal.History::from_committed([])
  let plan = @workflow_ledger.plan_publication(
    project=proj,
    workspace=ws_id,
    branch=@workflow_ledger.JournalBranchName::default_branch(),
    selection=AllEligible,
    discoveries=[(disc_id, [ev])],
    links=[],
    published_history=empty_hist,
    pending_batches=[],
  )
  let mut pub_hist = empty_hist
  for b in plan.batches() {
    pub_hist = pub_hist.append(b.batch())
  }
  pub_hist
}

///|
async test "sqlite report index: incremental refresh, interrupted rollback, clean rebuild equivalence, prefix replacement staleness, and private/published isolation" {
  let platform = machine_platform()
  let root = @core.FolderPath(
    @fs.realpath(@fs.tmpdir(prefix="mc-wl-index-wbtest-")),
    platform,
  )
  defer @async.protect_from_cancel(() => remove_tree(root))
  let ledger_dir = root.child("outside-ledger")
  let proj = @app.ProjectId("urn:mc:proj:search-11223344")
  let disc_id = @workflow_ledger.DiscoveryId("offline-search")
  let idx_impl = SqliteWorkflowLedgerReportIndex(ledger_dir~)
  let idx : &WorkflowLedgerReportIndex = idx_impl as &WorkflowLedgerReportIndex

  // 1. Cold build (v1: revisions 1..3, no rev 4 yet).
  let (discs_v1, links_v1) = idx_test_fixture_events(proj, include_rev4=false)
  let bundle_v1 = @workflow_ledger.ReportSourceBundle::PrivateSources(
    project=proj,
    discoveries=discs_v1,
    links=links_v1,
    published_commit_id=None,
    published_history=None,
    pending_conflicts=[],
    repair_state=@workflow_ledger.PrivateRepairState::none(),
  )
  let t1 = idx_test_ts(10_000L)
  let snap_cold = idx.load_or_refresh(bundle_v1, verified_at=t1)
  // Second identical read hits fast-path SQLite cache.
  let snap_cached = idx.load_or_refresh(bundle_v1, verified_at=t1)

  // 2. Interrupted mid-refresh when adding rev 4 -> MUST roll back cleanly!
  let (discs_v2, links_v2) = idx_test_fixture_events(proj, include_rev4=true)
  let bundle_v2 = @workflow_ledger.ReportSourceBundle::PrivateSources(
    project=proj,
    discoveries=discs_v2,
    links=links_v2,
    published_commit_id=None,
    published_history=None,
    pending_conflicts=[],
    repair_state=@workflow_ledger.PrivateRepairState::none(),
  )
  idx_impl.set_before_commit_hook(
    Some(() => {
      raise ReportIndexInterrupted(reason="simulated mid-refresh crash")
    }),
  )
  let interrupted : Result[
    IndexedReportsSnapshot,
    WorkflowLedgerReportIndexError,
  ] = Ok(idx.load_or_refresh(bundle_v2, verified_at=idx_test_ts(11_000L))) catch {
    err => Err(err)
  }
  idx_impl.set_before_commit_hook(None)
  // After interruption, reading v1 still hits the intact v1 SQLite snapshot!
  let snap_after_abort = idx.load_or_refresh(bundle_v1, verified_at=t1)

  // 3. Incremental forward refresh to v2 succeeds and matches portable fold.
  let t2 = idx_test_ts(12_000L)
  let snap_inc = idx.load_or_refresh(bundle_v2, verified_at=t2)
  let oracle_v2 = @workflow_ledger.materialize_report_index_bundle(
    bundle_v2,
    index_backend=Sqlite,
    verified_at=t2,
  )

  // 4. Delete SQLite index file completely and rebuild cleanly -> identical!
  remove_sqlite_file_and_sidecars(idx_impl.db_path(proj))
  let rebuilt_status = idx.rebuild(bundle_v2, verified_at=t2)
  let snap_clean = idx.load_or_refresh(bundle_v2, verified_at=t2)

  // 5. Private vs Published row isolation inside the SAME SQLite file.
  let hist_a = make_published_history(
    proj, disc_id, "Offline Search Shared A", "pub-d-1",
  )
  let pub_bundle_a = @workflow_ledger.ReportSourceBundle::PublishedSources(
    project=proj,
    journal_configured=true,
    published_commit_id=Some(@app.WireGitCommitId("1".repeat(40))),
    published_history=Some(hist_a),
    pending_conflicts=[],
    missing_reason=None,
  )
  let snap_pub_a = idx.load_or_refresh(pub_bundle_a, verified_at=t2)

  // Inspect SQLite directly to verify dual-end indexes and zero private canary in `published` partition.
  let (pub_canary_cnt, pub_ent_canary_cnt, priv_ent_cnt, pub_snap_cnt) = {
    let db_check = open_sqlite_report_db(idx_impl.db_path(proj))
    defer close_sqlite_cleanly(db_check)
    let pub_canary_rows = db_check.query(
      "SELECT COUNT(*) FROM wl_report_snapshots WHERE project_id = ? AND scope = 'published' AND payload_json LIKE '%PRIVATE_DRAFT_SQLITE_CANARY%'",
      [Text(Show::to_string(proj))],
    )
    let pub_ent_canary = db_check.query(
      "SELECT COUNT(*) FROM wl_entities WHERE project_id = ? AND scope = 'published' AND payload_json LIKE '%PRIVATE_DRAFT_SQLITE_CANARY%'",
      [Text(Show::to_string(proj))],
    )
    let priv_ent_count = db_check.query(
      "SELECT COUNT(*) FROM wl_entities WHERE project_id = ? AND scope = 'private'",
      [Text(Show::to_string(proj))],
    )
    let pub_snap_count = db_check.query(
      "SELECT COUNT(*) FROM wl_report_snapshots WHERE project_id = ? AND scope = 'published'",
      [Text(Show::to_string(proj))],
    )
    (
      pub_canary_rows[0].int64(0),
      pub_ent_canary[0].int64(0),
      priv_ent_count[0].int64(0),
      pub_snap_count[0].int64(0),
    )
  }

  // 6. Same-version prefix replacement (`v=1, digest=D1` -> `v=1, digest=D2`):
  //    query marks affected published reports `Stale`.
  let hist_b = make_published_history(
    proj, disc_id, "Offline Search Replaced Lineage B", "pub-d-1-alt",
  )
  let pub_bundle_b = @workflow_ledger.ReportSourceBundle::PublishedSources(
    project=proj,
    journal_configured=true,
    published_commit_id=Some(@app.WireGitCommitId("2".repeat(40))),
    published_history=Some(hist_b),
    pending_conflicts=[],
    missing_reason=None,
  )
  let snap_stale = idx.load_or_refresh(
    pub_bundle_b,
    verified_at=idx_test_ts(13_000L),
  )

  // 7. Tampered staged rebuild fails verification and leaves prior SQLite index intact!
  idx_impl.set_tamper_staged_bundle_hook(
    Some(mat => {
      ..mat,
      handoffs: {
        ..mat.handoffs,
        unresolved_decisions: [
          {
            subject: "tampered",
            kind: PublicationConflict,
            reason: "injected mismatch",
          },
        ],
      },
    }),
  )
  let failed_rebuild : Result[
    @app.WireReportIndexStatusView,
    WorkflowLedgerReportIndexError,
  ] = Ok(idx.rebuild(pub_bundle_b, verified_at=idx_test_ts(14_000L))) catch {
    err => Err(err)
  }
  idx_impl.set_tamper_staged_bundle_hook(None)
  // After failed rebuild, previous index still has `hist_a` (and `private` partition intact!).
  let snap_still_stale = idx.load_or_refresh(
    pub_bundle_b,
    verified_at=idx_test_ts(14_500L),
  )

  // 8. Clean verified rebuild succeeds, swaps atomically, preserves `private` partition,
  //    and subsequent read of `pub_bundle_b` is fresh Complete & cached!
  let pub_rebuilt = idx.rebuild(pub_bundle_b, verified_at=idx_test_ts(15_000L))
  let snap_pub_b = idx.load_or_refresh(
    pub_bundle_b,
    verified_at=idx_test_ts(15_000L),
  )
  let snap_priv_preserved = idx.load_or_refresh(bundle_v2, verified_at=t2)

  @expect.expect_all(s => {
    s.expect(snap_cold.reused_cache).to_be_false()
    s.expect(snap_cached.reused_cache).to_be_true()
    s.expect(snap_cached.handoffs).to_equal(snap_cold.handoffs)
    s.expect(interrupted is Err(ReportIndexInterrupted(..))).to_be_true()
    // Rollback preserved v1 intact (0 ready backlog items, cache reused on v1).
    s.expect(snap_after_abort.reused_cache).to_be_true()
    s.expect(snap_after_abort.handoffs).to_equal(snap_cold.handoffs)
    // Incremental v2 == portable oracle == clean rebuild after index deletion!
    s.expect(snap_inc.reused_cache).to_be_false()
    s.expect(snap_inc.handoffs).to_equal(oracle_v2.handoffs)
    s.expect(snap_inc.progress).to_equal(oracle_v2.progress)
    s.expect(snap_inc.outcomes).to_equal(oracle_v2.outcomes)
    s.expect(snap_inc.history).to_equal(oracle_v2.history)
    s.expect(rebuilt_status.rebuilt).to_be_true()
    s.expect(snap_clean.reused_cache).to_be_true()
    s.expect(snap_clean.handoffs).to_equal(snap_inc.handoffs)
    s.expect(snap_clean.progress).to_equal(snap_inc.progress)
    s.expect(snap_clean.outcomes).to_equal(snap_inc.outcomes)
    s.expect(snap_clean.history).to_equal(snap_inc.history)
    // Isolation between private and published rows in SQLite.
    s.expect(snap_pub_a.reused_cache).to_be_false()
    s.expect(pub_canary_cnt).to_equal(0L)
    s.expect(pub_ent_canary_cnt).to_equal(0L)
    s.expect(priv_ent_cnt > 0L).to_be_true()
    s.expect(pub_snap_cnt).to_equal(4L)
    // Prefix replacement staleness & verification guard.
    s.expect(snap_stale.handoffs.freshness.coverage is Stale(..)).to_be_true()
    s
    .expect(failed_rebuild is Err(ReportIndexVerificationFailed(..)))
    .to_be_true()
    s
    .expect(snap_still_stale.handoffs.freshness.coverage is Stale(..))
    .to_be_true()
    // Verified rebuild swaps cleanly and preserves sibling private partition.
    s.expect(pub_rebuilt.rebuilt).to_be_true()
    s.expect(snap_pub_b.reused_cache).to_be_true()
    s.expect(snap_pub_b.handoffs.freshness.coverage).to_equal(Complete)
    s
    .expect(snap_pub_b.history.discoveries[0].title.to_string())
    .to_equal("Offline Search Replaced Lineage B")
    s.expect(snap_priv_preserved.reused_cache).to_be_true()
    s.expect(snap_priv_preserved.handoffs).to_equal(snap_inc.handoffs)
  })
}

///|
async test "sqlite report index refuses paths inside a Git repository and portable index refuses rebuild" {
  let platform = machine_platform()
  let root = @core.FolderPath(
    @fs.realpath(@fs.tmpdir(prefix="mc-wl-index-contain-")),
    platform,
  )
  defer @async.protect_from_cancel(() => remove_tree(root))
  let empty_cfg = root.child("empty-gitconfig")
  @fs.write_file(empty_cfg.to_string(), "", create_mode=CreateOrTruncate)
  let repo = root.child("repo")
  @fs.mkdir(repo.to_string(), recursive=true, allow_exist=true)
  ignore(pub_git(repo, empty_cfg, ["init", "--initial-branch=main"]))

  let proj = @app.ProjectId("urn:mc:proj:search-11223344")
  let bundle = @workflow_ledger.ReportSourceBundle::PrivateSources(
    project=proj,
    discoveries=[],
    links=[],
    published_commit_id=None,
    published_history=None,
    pending_conflicts=[],
    repair_state=@workflow_ledger.PrivateRepairState::none(),
  )
  let bad_idx : &WorkflowLedgerReportIndex = SqliteWorkflowLedgerReportIndex(
      ledger_dir=repo.child(".ledger-inside-git"),
      workspace_roots=() => [repo],
    )
    as &WorkflowLedgerReportIndex
  let res : Result[IndexedReportsSnapshot, WorkflowLedgerReportIndexError] = Ok(
    bad_idx.load_or_refresh(bundle, verified_at=idx_test_ts(1000L)),
  ) catch {
    err => Err(err)
  }
  let portable : &WorkflowLedgerReportIndex = PortableWorkflowLedgerReportIndex()
    as &WorkflowLedgerReportIndex
  let port_rebuild : Result[
    @app.WireReportIndexStatusView,
    WorkflowLedgerReportIndexError,
  ] = Ok(portable.rebuild(bundle, verified_at=idx_test_ts(1000L))) catch {
    err => Err(err)
  }
  let created = @fs.exists(repo.child(".ledger-inside-git").to_string()) catch {
    _ => false
  }
  @expect.expect_all(s => {
    s.expect(res is Err(ReportIndexInsideGitRepository(..))).to_be_true()
    s.expect(created).to_be_false()
    s
    .expect(port_rebuild is Err(ReportIndexAdapterUnavailable(..)))
    .to_be_true()
  })
}

///|
async test "sqlite report index local cold, cached, incremental, and rebuild equivalence on 50 discoveries" {
  let platform = machine_platform()
  let root = @core.FolderPath(
    @fs.realpath(@fs.tmpdir(prefix="mc-wl-index-scale-")),
    platform,
  )
  defer @async.protect_from_cancel(() => remove_tree(root))
  let ledger_dir = root.child("outside-ledger")
  let proj = @app.ProjectId("urn:mc:proj:scale-11223344")
  let idx : &WorkflowLedgerReportIndex = SqliteWorkflowLedgerReportIndex(
      ledger_dir~,
    )
    as &WorkflowLedgerReportIndex

  let discs : Array[
    (
      @workflow_ledger.DiscoveryId,
      ReadOnlyArray[@workflow_ledger.StoredLedgerEvent],
    ),
  ] = []
  for i = 0; i < 50; i = i + 1 {
    let did = @workflow_ledger.DiscoveryId("idea-\{i}")
    let evs : ReadOnlyArray[@workflow_ledger.StoredLedgerEvent] = [
      @workflow_ledger.StoredLedgerEvent(
        sequence=1L,
        recorded_at=idx_test_ts(1000L + i.to_int64()),
        event=DiscoveryRecorded(
          fact_id=@workflow_ledger.FactId("d-\{i}"),
          project=proj,
          discovery_id=did,
          title=@workflow_ledger.DiscoveryTitle("Idea \{i}"),
          producer=@workflow_ledger.ProducerRef("pm:alex"),
          source_ref=@workflow_ledger.SourceRef("notes/idea-\{i}.md"),
          rationale=@workflow_ledger.Rationale("Scale test discovery \{i}"),
          recorded_at=idx_test_ts(1000L + i.to_int64()),
        ),
      ),
      @workflow_ledger.StoredLedgerEvent(
        sequence=2L,
        recorded_at=idx_test_ts(2000L + i.to_int64()),
        event=RevisionRecorded(
          fact_id=@workflow_ledger.FactId("r-\{i}"),
          revision=@workflow_ledger.RevisionNumber(1),
          supersedes=None,
          intent_uri=None,
          source_ref=@workflow_ledger.SourceRef("kb/idea-\{i}.md"),
          source_digest=@workflow_ledger.SourceDigest(
            "fnv1a64:0123456789abcdef:20",
          ),
          status=Ready,
          producer=@workflow_ledger.ProducerRef("pm:alex"),
          rationale=@workflow_ledger.Rationale("Ready revision \{i}"),
          recorded_at=idx_test_ts(2000L + i.to_int64()),
        ),
      ),
    ]
    discs.push((did, evs))
  }
  let bundle_50 = @workflow_ledger.ReportSourceBundle::PrivateSources(
    project=proj,
    discoveries=ReadOnlyArray::from_array(discs),
    links=[],
    published_commit_id=None,
    published_history=None,
    pending_conflicts=[],
    repair_state=@workflow_ledger.PrivateRepairState::none(),
  )
  let t0 = @async.now()
  let cold = idx.load_or_refresh(bundle_50, verified_at=idx_test_ts(50_000L))
  let t1 = @async.now()
  let cached = idx.load_or_refresh(bundle_50, verified_at=idx_test_ts(50_000L))
  let t2 = @async.now()

  // Append 1 more discovery for incremental refresh.
  let did50 = @workflow_ledger.DiscoveryId("idea-50")
  discs.push(
    (
      did50,
      [
        @workflow_ledger.StoredLedgerEvent(
          sequence=1L,
          recorded_at=idx_test_ts(3000L),
          event=DiscoveryRecorded(
            fact_id=@workflow_ledger.FactId("d-50"),
            project=proj,
            discovery_id=did50,
            title=@workflow_ledger.DiscoveryTitle("Idea 50"),
            producer=@workflow_ledger.ProducerRef("pm:alex"),
            source_ref=@workflow_ledger.SourceRef("notes/idea-50.md"),
            rationale=@workflow_ledger.Rationale("Incremental discovery"),
            recorded_at=idx_test_ts(3000L),
          ),
        ),
      ],
    ),
  )
  let bundle_51 = @workflow_ledger.ReportSourceBundle::PrivateSources(
    project=proj,
    discoveries=ReadOnlyArray::from_array(discs),
    links=[],
    published_commit_id=None,
    published_history=None,
    pending_conflicts=[],
    repair_state=@workflow_ledger.PrivateRepairState::none(),
  )
  let t3 = @async.now()
  let inc = idx.load_or_refresh(bundle_51, verified_at=idx_test_ts(51_000L))
  let t4 = @async.now()
  let clean = idx.rebuild(bundle_51, verified_at=idx_test_ts(51_000L))
  let t5 = @async.now()
  let cold_ms = t1 - t0
  let cached_ms = t2 - t1
  let inc_ms = t4 - t3
  let rebuild_ms = t5 - t4
  @expect.expect_all(s => {
    s.expect(cold.reused_cache).to_be_false()
    s.expect(cached.reused_cache).to_be_true()
    s.expect(cached.handoffs).to_equal(cold.handoffs)
    s.expect(inc.reused_cache).to_be_false()
    s.expect(inc.history.discoveries.length()).to_equal(51)
    s.expect(clean.rebuilt).to_be_true()
    s.expect(clean.processed_fact_count).to_equal(101)
    s.expect(cold_ms >= 0L).to_be_true()
    s.expect(cached_ms >= 0L).to_be_true()
    s.expect(inc_ms >= 0L).to_be_true()
    s.expect(rebuild_ms >= 0L).to_be_true()
  })
}

///|
async test "sqlite report index: schema auto-rebuild, None-to-Some(empty) invalidation, colliding fact_ids across clones, and stale -journal cleanup" {
  let platform = machine_platform()
  let root = @core.FolderPath(
    @fs.realpath(@fs.tmpdir(prefix="mc-wl-index-hardening-")),
    platform,
  )
  defer @async.protect_from_cancel(() => remove_tree(root))
  let ledger_dir = root.child("outside-ledger")
  let proj = @app.ProjectId("urn:mc:proj:hardening-11223344")
  let idx_impl = SqliteWorkflowLedgerReportIndex(ledger_dir~)
  let idx : &WorkflowLedgerReportIndex = idx_impl as &WorkflowLedgerReportIndex
  let t1 = idx_test_ts(1000L)

  // 1. Published None -> Published Some(empty) must invalidate cache cleanly.
  let pub_none = @workflow_ledger.ReportSourceBundle::PublishedSources(
    project=proj,
    journal_configured=true,
    published_commit_id=None,
    published_history=None,
    pending_conflicts=[],
    missing_reason=Some("journal branch missing"),
  )
  let snap_none = idx.load_or_refresh(pub_none, verified_at=t1)
  let pub_empty = @workflow_ledger.ReportSourceBundle::PublishedSources(
    project=proj,
    journal_configured=true,
    published_commit_id=None,
    published_history=Some(@journal.History::from_committed([])),
    pending_conflicts=[],
    missing_reason=None,
  )
  let snap_empty = idx.load_or_refresh(
    pub_empty,
    verified_at=idx_test_ts(2000L),
  )

  // 2. Two independent discoveries reusing the exact same fact_id across streams must not hit SQLite PK collision.
  let d1 = @workflow_ledger.DiscoveryId("idea-a")
  let d2 = @workflow_ledger.DiscoveryId("idea-b")
  let shared_fid = @workflow_ledger.FactId("shared-fact-1")
  let ev1 = @workflow_ledger.StoredLedgerEvent(
    sequence=1L,
    recorded_at=t1,
    event=DiscoveryRecorded(
      fact_id=shared_fid,
      project=proj,
      discovery_id=d1,
      title=@workflow_ledger.DiscoveryTitle("Idea A"),
      producer=@workflow_ledger.ProducerRef("pm:a"),
      source_ref=@workflow_ledger.SourceRef("notes/a.md"),
      rationale=@workflow_ledger.Rationale("Clone A"),
      recorded_at=t1,
    ),
  )
  let ev2 = @workflow_ledger.StoredLedgerEvent(
    sequence=1L,
    recorded_at=t1,
    event=DiscoveryRecorded(
      fact_id=shared_fid,
      project=proj,
      discovery_id=d2,
      title=@workflow_ledger.DiscoveryTitle("Idea B"),
      producer=@workflow_ledger.ProducerRef("pm:b"),
      source_ref=@workflow_ledger.SourceRef("notes/b.md"),
      rationale=@workflow_ledger.Rationale("Clone B"),
      recorded_at=t1,
    ),
  )
  let colliding_bundle = @workflow_ledger.ReportSourceBundle::PrivateSources(
    project=proj,
    discoveries=[(d1, [ev1]), (d2, [ev2])],
    links=[],
    published_commit_id=None,
    published_history=None,
    pending_conflicts=[],
    repair_state=@workflow_ledger.PrivateRepairState::none(),
  )
  let snap_colliding = idx.load_or_refresh(colliding_bundle, verified_at=t1)

  // 3. Projection schema version mismatch triggers automatic verified rebuild.
  {
    let db = open_sqlite_report_db(idx_impl.db_path(proj))
    defer close_sqlite_cleanly(db)
    ignore(
      db.execute(
        "UPDATE wl_index_meta SET projection_schema_version = 999 WHERE project_id = ? AND scope = 'private'",
        [Text(Show::to_string(proj))],
      ),
    )
  }
  let snap_upgraded = idx.load_or_refresh(
    colliding_bundle,
    verified_at=idx_test_ts(3000L),
  )
  let upgraded_schema : Int64 = {
    let db = open_sqlite_report_db(idx_impl.db_path(proj))
    defer close_sqlite_cleanly(db)
    let rows = db.query(
      "SELECT projection_schema_version FROM wl_index_meta WHERE project_id = ? AND scope = 'private'",
      [Text(Show::to_string(proj))],
    )
    rows[0].int64(0)
  }

  // 4. Stale -journal sidecar is cleaned up by rebuild.
  let journal_sidecar = idx_impl.db_path(proj).to_string() + "-journal"
  @fs.write_file(journal_sidecar, "stale-journal", create_mode=CreateOrTruncate)
  let _ = idx.rebuild(colliding_bundle, verified_at=idx_test_ts(4000L))
  let journal_still_exists = @fs.exists(journal_sidecar) catch { _ => true }

  @expect.expect_all(s => {
    s
    .expect(snap_none.handoffs.freshness.coverage is Incomplete(..))
    .to_be_true()
    s.expect(snap_empty.reused_cache).to_be_false()
    s.expect(snap_empty.handoffs.freshness.coverage).to_equal(Complete)
    s.expect(snap_colliding.history.discoveries.length()).to_equal(2)
    s.expect(snap_upgraded.reused_cache).to_be_false()
    s.expect(snap_upgraded.history.discoveries.length()).to_equal(2)
    s
    .expect(upgraded_schema)
    .to_equal(@workflow_ledger.workflow_ledger_report_schema_version.to_int64())
    s.expect(journal_still_exists).to_be_false()
  })
}

///|
async test "report RPCs refuse unregistered project without creating SQLite index files" {
  with_server(async fn(place, running) {
    let unknown_proj = @app.ProjectId("urn:mc:proj:unregistered-deadbeef")
    let handoffs_res = running.call(@app.query_ledger_handoffs_report, {
      project: unknown_proj,
      workspace: None,
      scope: Private,
      discovery_id: None,
    })
    let progress_res = running.call(@app.query_ledger_progress_report, {
      project: unknown_proj,
      workspace: None,
      scope: Private,
      effort_id: None,
    })
    let outcomes_res = running.call(@app.query_ledger_outcomes_report, {
      project: unknown_proj,
      workspace: None,
      scope: Private,
      release: None,
      effort_id: None,
    })
    let history_res = running.call(@app.query_ledger_history_report, {
      project: unknown_proj,
      workspace: None,
      scope: Private,
      discovery_id: None,
      effort_id: None,
    })
    let rebuild_res = running.call(@app.rebuild_ledger_report_index, {
      project: unknown_proj,
      workspace: None,
      scope: Private,
    })
    let ledger_root = place.folder + "/workflow-ledger"
    let ledger_exists = @fs.exists(ledger_root) catch { _ => false }
    @expect.expect_all(s => {
      s.expect(handoffs_res is Refused(code=InvalidInput, ..)).to_be_true()
      s.expect(progress_res is Refused(code=InvalidInput, ..)).to_be_true()
      s.expect(outcomes_res is Refused(code=InvalidInput, ..)).to_be_true()
      s.expect(history_res is Refused(code=InvalidInput, ..)).to_be_true()
      s.expect(rebuild_res is Refused(code=InvalidInput, ..)).to_be_true()
      s.expect(ledger_exists).to_be_false()
    })
  })
}

///|
async test "report read before a repair refreshes cleanly after in-place marker, set-aside discovery, and restore (finding 4)" {
  let platform = machine_platform()
  let root = @core.FolderPath(
    @fs.realpath(@fs.tmpdir(prefix="mc-wl-index-repair-")),
    platform,
  )
  defer @async.protect_from_cancel(() => remove_tree(root))
  let ledger_dir = root.child("outside-ledger")
  let proj = @app.ProjectId("urn:mc:proj:repair-11223344")
  let d1 = @workflow_ledger.DiscoveryId("search")
  let d2 = @workflow_ledger.DiscoveryId("billing")
  let t1 = idx_test_ts(1000L)
  let t2 = idx_test_ts(2000L)
  let t3 = idx_test_ts(3000L)
  let t4 = idx_test_ts(4000L)
  let t5 = idx_test_ts(5000L)

  let idx_impl = SqliteWorkflowLedgerReportIndex(ledger_dir~)
  let idx : &WorkflowLedgerReportIndex = idx_impl as &WorkflowLedgerReportIndex

  let d1_e1 = @workflow_ledger.StoredLedgerEvent(
    sequence=1L,
    recorded_at=t1,
    event=DiscoveryRecorded(
      fact_id=@workflow_ledger.FactId("f-d1-1"),
      project=proj,
      discovery_id=d1,
      title=@workflow_ledger.DiscoveryTitle("Search"),
      producer=@workflow_ledger.ProducerRef("pm:alex"),
      source_ref=@workflow_ledger.SourceRef("kb/search.md"),
      rationale=@workflow_ledger.Rationale("Initial"),
      recorded_at=t1,
    ),
  )
  let d1_e2_rev = @workflow_ledger.StoredLedgerEvent(
    sequence=2L,
    recorded_at=t1,
    event=RevisionRecorded(
      fact_id=@workflow_ledger.FactId("f-d1-2"),
      revision=@workflow_ledger.RevisionNumber(1),
      supersedes=None,
      intent_uri=None,
      source_ref=@workflow_ledger.SourceRef("kb/search.md"),
      source_digest=@workflow_ledger.SourceDigest("fnv1a64:0123456789abcdef:10"),
      status=Ready,
      producer=@workflow_ledger.ProducerRef("pm:alex"),
      rationale=@workflow_ledger.Rationale("Ready before repair"),
      recorded_at=t1,
    ),
  )
  let d2_e1 = @workflow_ledger.StoredLedgerEvent(
    sequence=1L,
    recorded_at=t1,
    event=DiscoveryRecorded(
      fact_id=@workflow_ledger.FactId("f-d2-1"),
      project=proj,
      discovery_id=d2,
      title=@workflow_ledger.DiscoveryTitle("Billing"),
      producer=@workflow_ledger.ProducerRef("pm:alex"),
      source_ref=@workflow_ledger.SourceRef("kb/billing.md"),
      rationale=@workflow_ledger.Rationale("Initial"),
      recorded_at=t1,
    ),
  )

  // 1. Read before any repair: caches d1 (with ready backlog item) and d2.
  let before_bundle = @workflow_ledger.ReportSourceBundle::PrivateSources(
    project=proj,
    discoveries=[(d1, [d1_e1, d1_e2_rev]), (d2, [d2_e1])],
    links=[],
    published_commit_id=None,
    published_history=None,
    pending_conflicts=[],
    repair_state=@workflow_ledger.PrivateRepairState::none(),
  )
  let snap_before = idx.load_or_refresh(before_bundle, verified_at=t1)
  assert_eq(snap_before.handoffs.ready_backlog.length(), 1)
  assert_eq(snap_before.handoffs.freshness.set_aside_records, 0)
  assert_eq(snap_before.handoffs.freshness.set_aside_discoveries, 0)

  // 2. In-place set-aside marker at sequence 2 (same last_sequence = 2L): must refresh, not return cached backlog!
  let marker = @workflow_ledger.SetAsideMarker(
    repair_id=@workflow_ledger.RepairId("rep-1"),
    producer=@workflow_ledger.ProducerRef("user:alex"),
    reason=@workflow_ledger.Rationale("Damaged revision record"),
    recorded_at=t2,
  )
  let d1_e2_marker = @workflow_ledger.StoredLedgerEvent(
    sequence=2L,
    recorded_at=t2,
    event=RecordSetAside(marker~),
  )
  let after_marker = @workflow_ledger.ReportSourceBundle::PrivateSources(
    project=proj,
    discoveries=[(d1, [d1_e1, d1_e2_marker]), (d2, [d2_e1])],
    links=[],
    published_commit_id=None,
    published_history=None,
    pending_conflicts=[],
    repair_state=@workflow_ledger.PrivateRepairState(
      last_revision=Some(Repaired(@workflow_ledger.RepairId("rep-1"))),
    ),
  )
  let snap_marker = idx.load_or_refresh(after_marker, verified_at=t2)
  assert_false(snap_marker.reused_cache)
  assert_eq(snap_marker.handoffs.freshness.coverage, Complete)
  assert_eq(snap_marker.handoffs.ready_backlog.length(), 0)
  assert_eq(snap_marker.handoffs.freshness.set_aside_records, 1)
  assert_eq(snap_marker.history.freshness.set_aside_records, 1)

  // 3. In-place restore at sequence 2 (same last_sequence = 2L, zero markers): must refresh to restored revision!
  let d1_e2_restored = @workflow_ledger.StoredLedgerEvent(
    sequence=2L,
    recorded_at=t3,
    event=RevisionRecorded(
      fact_id=@workflow_ledger.FactId("f-d1-2-restored"),
      revision=@workflow_ledger.RevisionNumber(1),
      supersedes=None,
      intent_uri=None,
      source_ref=@workflow_ledger.SourceRef("kb/search-restored.md"),
      source_digest=@workflow_ledger.SourceDigest("fnv1a64:fedcba9876543210:12"),
      status=Ready,
      producer=@workflow_ledger.ProducerRef("pm:alex"),
      rationale=@workflow_ledger.Rationale("Restored from shared journal"),
      recorded_at=t3,
    ),
  )
  let after_restore = @workflow_ledger.ReportSourceBundle::PrivateSources(
    project=proj,
    discoveries=[(d1, [d1_e1, d1_e2_restored]), (d2, [d2_e1])],
    links=[],
    published_commit_id=None,
    published_history=None,
    pending_conflicts=[],
    repair_state=@workflow_ledger.PrivateRepairState(
      last_revision=Some(Repaired(@workflow_ledger.RepairId("rep-2"))),
    ),
  )
  let snap_restore = idx.load_or_refresh(after_restore, verified_at=t3)
  assert_false(snap_restore.reused_cache)
  assert_eq(snap_restore.handoffs.freshness.coverage, Complete)
  assert_eq(snap_restore.handoffs.ready_backlog.length(), 1)
  assert_eq(
    snap_restore.handoffs.ready_backlog[0].source_ref.to_string(),
    "kb/search-restored.md",
  )
  assert_eq(snap_restore.handoffs.freshness.set_aside_records, 0)

  // 4. Discovery d1 set aside as one unit (stream disappears): refreshes cleanly, NOT Stale!
  let after_disc_aside = @workflow_ledger.ReportSourceBundle::PrivateSources(
    project=proj,
    discoveries=[(d2, [d2_e1])],
    links=[],
    published_commit_id=None,
    published_history=None,
    pending_conflicts=[],
    repair_state=@workflow_ledger.PrivateRepairState(
      set_aside_discoveries=1,
      last_revision=Some(Repaired(@workflow_ledger.RepairId("rep-3"))),
    ),
  )
  let snap_disc_aside = idx.load_or_refresh(after_disc_aside, verified_at=t4)
  assert_false(snap_disc_aside.reused_cache)
  assert_eq(snap_disc_aside.handoffs.freshness.coverage, Complete)
  assert_eq(snap_disc_aside.handoffs.freshness.set_aside_discoveries, 1)
  assert_eq(snap_disc_aside.history.discoveries.length(), 1)

  // 5. Unexpected local disappearance WITHOUT a repair revision still marks Stale.
  let unexpected_drop = @workflow_ledger.ReportSourceBundle::PrivateSources(
    project=proj,
    discoveries=[],
    links=[],
    published_commit_id=None,
    published_history=None,
    pending_conflicts=[],
    repair_state=@workflow_ledger.PrivateRepairState(
      set_aside_discoveries=1,
      last_revision=Some(Repaired(@workflow_ledger.RepairId("rep-3"))),
    ),
  )
  let snap_stale = idx.load_or_refresh(unexpected_drop, verified_at=t5)
  assert_true(snap_stale.handoffs.freshness.coverage is Stale(..))
}
