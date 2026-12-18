// Four-target (`wasm`, `wasm-gc`, `js`, `native`) property-based and fixture
// laws for Group 4 portable workflow ledger reports (`add-workflow-ledger` 4.1).

///|
fn rep_law_ts(ms : Int64) -> @app.UnixMillis {
  @app.UnixMillis(1_765_700_000_000L + ms) catch {
    _ => abort("valid report law timestamp")
  }
}

///|
fn rep_law_prov(
  ts_ms : Int64,
  rationale~ : String = "Recorded fact",
) -> @workflow_ledger.ObservationProvenance raise {
  @workflow_ledger.ObservationProvenance(
    producer=@workflow_ledger.ProducerRef("pm:alex"),
    source=@workflow_ledger.SourceAuthorityId("github.com"),
    source_revision=@workflow_ledger.SourceRevision("sha-1"),
    observed_at=rep_law_ts(ts_ms),
    rationale=@workflow_ledger.Rationale(rationale),
  )
}

///|
test "law 4.1: portable handoff, progress, outcome, and history views verify cross-group deduplication, unknown outcomes, missing coverage, and published isolation across all four targets" {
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
      recorded_at=rep_law_ts(1000L),
      event=DiscoveryRecorded(
        fact_id=@workflow_ledger.FactId("d-1"),
        project=proj,
        discovery_id=disc_id,
        title=@workflow_ledger.DiscoveryTitle("Offline Search"),
        producer=@workflow_ledger.ProducerRef("researcher:maya"),
        source_ref=@workflow_ledger.SourceRef("notes/offline-search.md"),
        rationale=@workflow_ledger.Rationale("Field engineers lose signal"),
        recorded_at=rep_law_ts(1000L),
      ),
    ),
    @workflow_ledger.StoredLedgerEvent(
      sequence=2L,
      recorded_at=rep_law_ts(2000L),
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
        rationale=@workflow_ledger.Rationale("PRIVATE_DRAFT_SECRET_CANARY"),
        recorded_at=rep_law_ts(2000L),
      ),
    ),
    @workflow_ledger.StoredLedgerEvent(
      sequence=3L,
      recorded_at=rep_law_ts(3000L),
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
        recorded_at=rep_law_ts(3000L),
      ),
    ),
    @workflow_ledger.StoredLedgerEvent(
      sequence=4L,
      recorded_at=rep_law_ts(4000L),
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
        recorded_at=rep_law_ts(4000L),
      ),
    ),
    @workflow_ledger.StoredLedgerEvent(
      sequence=5L,
      recorded_at=rep_law_ts(5000L),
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
        rationale=@workflow_ledger.Rationale("Revision 4 ranking follow-up"),
        recorded_at=rep_law_ts(5000L),
      ),
    ),
  ]

  let push_id = @workflow_ledger.EffortId("push-q3")
  let camp_lib = @workflow_ledger.EffortId("camp-lib")
  let camp_cli = @workflow_ledger.EffortId("camp-cli")
  let pr_shared = @workflow_ledger.PullRequestRef(
    project=proj,
    forge=@workflow_ledger.ForgeHost("github.com"),
    repository=@workflow_ledger.RepositorySlug("acme/search-lib"),
    number=@workflow_ledger.PullRequestNumber(12),
  )
  let pr_cli = @workflow_ledger.PullRequestRef(
    project=proj,
    forge=@workflow_ledger.ForgeHost("github.com"),
    repository=@workflow_ledger.RepositorySlug("acme/search-cli"),
    number=@workflow_ledger.PullRequestNumber(44),
  )
  let rel_v1 = @workflow_ledger.ReleaseRef(
    project=proj,
    forge=@workflow_ledger.ForgeHost("github.com"),
    repository=@workflow_ledger.RepositorySlug("acme/search-cli"),
    tag=@workflow_ledger.ReleaseTag("v1.0.0"),
  )
  let r3_ref = @workflow_ledger.DiscoveryRevisionRef(
    project=proj,
    discovery_id=disc_id,
    revision=@workflow_ledger.RevisionNumber(3),
  )
  let link_events : ReadOnlyArray[@workflow_ledger.StoredLinkEvent] = [
    @workflow_ledger.StoredLinkEvent(
      sequence=1L,
      recorded_at=rep_law_ts(6000L),
      event=EffortRegistered(
        fact_id=@workflow_ledger.FactId("ef-push"),
        project=proj,
        effort_id=push_id,
        kind=Workstream,
        title=@workflow_ledger.DiscoveryTitle("Q3 Offline Search Push"),
        provenance=rep_law_prov(6000L),
      ),
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=2L,
      recorded_at=rep_law_ts(6100L),
      event=EffortRegistered(
        fact_id=@workflow_ledger.FactId("ef-lib"),
        project=proj,
        effort_id=camp_lib,
        kind=Campaign,
        title=@workflow_ledger.DiscoveryTitle("Library Campaign"),
        provenance=rep_law_prov(6100L),
      ),
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=3L,
      recorded_at=rep_law_ts(6200L),
      event=EffortRegistered(
        fact_id=@workflow_ledger.FactId("ef-cli"),
        project=proj,
        effort_id=camp_cli,
        kind=Campaign,
        title=@workflow_ledger.DiscoveryTitle("CLI Campaign"),
        provenance=rep_law_prov(6200L),
      ),
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=4L,
      recorded_at=rep_law_ts(6300L),
      event=LinkAdded(
        fact_id=@workflow_ledger.FactId("l-lib-push"),
        link_id=@workflow_ledger.LinkId("l-lib-push"),
        from_ref=Effort(project=proj, effort_id=camp_lib, kind=Campaign),
        to_ref=Effort(project=proj, effort_id=push_id, kind=Workstream),
        relation=ContributesTo,
        provenance=rep_law_prov(6300L),
      ),
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=5L,
      recorded_at=rep_law_ts(6400L),
      event=LinkAdded(
        fact_id=@workflow_ledger.FactId("l-cli-push"),
        link_id=@workflow_ledger.LinkId("l-cli-push"),
        from_ref=Effort(project=proj, effort_id=camp_cli, kind=Campaign),
        to_ref=Effort(project=proj, effort_id=push_id, kind=Workstream),
        relation=ContributesTo,
        provenance=rep_law_prov(6400L),
      ),
    ),
    // Same shared PR contributes through BOTH camp-lib and camp-cli.
    @workflow_ledger.StoredLinkEvent(
      sequence=6L,
      recorded_at=rep_law_ts(6500L),
      event=LinkAdded(
        fact_id=@workflow_ledger.FactId("l-pr-lib"),
        link_id=@workflow_ledger.LinkId("l-pr-lib"),
        from_ref=pr_shared.to_entity_ref(),
        to_ref=Effort(project=proj, effort_id=camp_lib, kind=Campaign),
        relation=ContributesTo,
        provenance=rep_law_prov(6500L),
      ),
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=7L,
      recorded_at=rep_law_ts(6600L),
      event=LinkAdded(
        fact_id=@workflow_ledger.FactId("l-pr-cli"),
        link_id=@workflow_ledger.LinkId("l-pr-cli"),
        from_ref=pr_shared.to_entity_ref(),
        to_ref=Effort(project=proj, effort_id=camp_cli, kind=Campaign),
        relation=ContributesTo,
        provenance=rep_law_prov(6600L),
      ),
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=8L,
      recorded_at=rep_law_ts(6700L),
      event=LinkAdded(
        fact_id=@workflow_ledger.FactId("l-pr2-cli"),
        link_id=@workflow_ledger.LinkId("l-pr2-cli"),
        from_ref=pr_cli.to_entity_ref(),
        to_ref=Effort(project=proj, effort_id=camp_cli, kind=Campaign),
        relation=ContributesTo,
        provenance=rep_law_prov(6700L),
      ),
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=9L,
      recorded_at=rep_law_ts(6800L),
      event=LinkAdded(
        fact_id=@workflow_ledger.FactId("l-push-r3"),
        link_id=@workflow_ledger.LinkId("l-push-r3"),
        from_ref=Effort(project=proj, effort_id=push_id, kind=Workstream),
        to_ref=r3_ref.to_entity_ref(),
        relation=DeliversRevision,
        provenance=rep_law_prov(6800L),
      ),
    ),
    @workflow_ledger.StoredLinkEvent(
      sequence=10L,
      recorded_at=rep_law_ts(6900L),
      event=ObservationRecorded(
        fact_id=@workflow_ledger.FactId("obs-rel-v1"),
        observation=ReleasePublished(
          release=rel_v1,
          delivered_revision=Some(r3_ref),
        ),
        provenance=rep_law_prov(6900L),
      ),
    ),
  ]

  let private_bundle = @workflow_ledger.ReportSourceBundle::PrivateSources(
    project=proj,
    discoveries=[(disc_id, disc_events)],
    links=link_events,
    published_commit_id=None,
    published_history=None,
    pending_conflicts=[],
    repair_state=@workflow_ledger.PrivateRepairState::none(),
  )
  let mat = @workflow_ledger.materialize_report_index_bundle(
    private_bundle,
    index_backend=PortableFold,
    verified_at=rep_law_ts(9000L),
  )

  // Missing coverage on unconfigured PublishedSources.
  let unconfigured_pub = @workflow_ledger.ReportSourceBundle::PublishedSources(
    project=proj,
    journal_configured=false,
    published_commit_id=None,
    published_history=None,
    pending_conflicts=[],
    missing_reason=None,
  )
  let pub_mat = @workflow_ledger.materialize_report_index_bundle(
    unconfigured_pub,
    index_backend=PortableFold,
    verified_at=rep_law_ts(9000L),
  )

  let push_prog = mat.progress.efforts
    .iter()
    .find_first(e => e.effort_id.to_string() == "push-q3")
  let shared_pr_paths = match push_prog {
    Some(ep) =>
      match
        ep.distinct_prs
        .iter()
        .find_first(p => p.pr.repository.to_string() == "acme/search-lib") {
        Some(p) => p.paths.length()
        None => 0
      }
    None => 0
  }
  let push_pr_count = match push_prog {
    Some(ep) => ep.distinct_pr_count
    None => -1
  }
  let pub_json = pub_mat.history.to_json().stringify()

  @expect.expect_all(s => {
    // Ready backlog shows r4 while r3 remains handed off and superseded by r4.
    s.expect(mat.handoffs.ready_backlog.length()).to_equal(1)
    s.expect(mat.handoffs.ready_backlog[0].revision.to_int()).to_equal(4)
    s.expect(mat.handoffs.handed_off.length()).to_equal(1)
    s.expect(mat.handoffs.handed_off[0].revision.to_int()).to_equal(3)
    s
    .expect(
      mat.handoffs.handed_off[0].superseded_by_revision.map(r => r.to_int()),
    )
    .to_equal(Some(4))
    // Cross-group PR deduplication: 2 distinct PRs (not 3), shared PR has 2 paths!
    s.expect(push_pr_count).to_equal(2)
    s.expect(shared_pr_paths).to_equal(2)
    // Unassessed release and effort outcomes stay Unknown with explicit missing_evidence.
    s.expect(mat.outcomes.releases.length()).to_equal(1)
    s
    .expect(mat.outcomes.releases[0].goal_status)
    .to_equal(@app.WireGoalOutcomeStatus::Unknown)
    s
    .expect(mat.outcomes.releases[0].missing_evidence.length() > 0)
    .to_be_true()
    // Unconfigured Published scope reports explicit Incomplete coverage and leaks zero private drafts.
    s.expect(pub_mat.handoffs.freshness.coverage is Incomplete(..)).to_be_true()
    s.expect(pub_json.contains("PRIVATE_DRAFT_SECRET_CANARY")).to_be_false()
  })
}

///|
test "law 4.1 property: N overlapping campaigns sharing one PR never inflate parent distinct PR count and preserve all N attribution paths" {
  @expect.for_all(
    (n_raw : Int32) => {
      let n = (if n_raw < 0 { -n_raw } else { n_raw }) % 5 + 2
      let proj = @app.ProjectId("urn:mc:proj:search-11223344") catch {
        _ => abort("valid project")
      }
      let parent_id = @workflow_ledger.EffortId("parent-push") catch {
        _ => abort("valid effort")
      }
      let shared_pr = @workflow_ledger.PullRequestRef(
        project=proj,
        forge=@workflow_ledger.ForgeHost("github.com") catch {
          _ => abort("valid forge")
        },
        repository=@workflow_ledger.RepositorySlug("acme/shared") catch {
          _ => abort("valid repo")
        },
        number=@workflow_ledger.PullRequestNumber(1) catch {
          _ => abort("valid pr")
        },
      )
      let events : Array[@workflow_ledger.StoredLinkEvent] = []
      let mut seq = 1L
      let p0 = rep_law_prov(1000L) catch { _ => abort("valid prov") }
      events.push(
        @workflow_ledger.StoredLinkEvent(
          sequence=seq,
          recorded_at=rep_law_ts(1000L),
          event=EffortRegistered(
            fact_id=@workflow_ledger.FactId("ef-parent") catch {
              _ => abort("valid fid")
            },
            project=proj,
            effort_id=parent_id,
            kind=Workstream,
            title=@workflow_ledger.DiscoveryTitle("Parent Push") catch {
              _ => abort("valid title")
            },
            provenance=p0,
          ),
        ) catch {
          _ => abort("valid stored")
        },
      )
      for i = 0; i < n; i = i + 1 {
        let child_id = @workflow_ledger.EffortId("camp-\{i}") catch {
          _ => abort("valid child")
        }
        let own_pr = @workflow_ledger.PullRequestRef(
          project=proj,
          forge=@workflow_ledger.ForgeHost("github.com") catch {
            _ => abort("valid forge")
          },
          repository=@workflow_ledger.RepositorySlug("acme/mod-\{i}") catch {
            _ => abort("valid repo")
          },
          number=@workflow_ledger.PullRequestNumber(100 + i) catch {
            _ => abort("valid pr")
          },
        )
        seq += 1L
        events.push(
          @workflow_ledger.StoredLinkEvent(
            sequence=seq,
            recorded_at=rep_law_ts(1000L + seq),
            event=EffortRegistered(
              fact_id=@workflow_ledger.FactId("ef-c-\{i}") catch {
                _ => abort("valid fid")
              },
              project=proj,
              effort_id=child_id,
              kind=Campaign,
              title=@workflow_ledger.DiscoveryTitle("Campaign \{i}") catch {
                _ => abort("valid title")
              },
              provenance=p0,
            ),
          ) catch {
            _ => abort("valid stored")
          },
        )
        seq += 1L
        events.push(
          @workflow_ledger.StoredLinkEvent(
            sequence=seq,
            recorded_at=rep_law_ts(1000L + seq),
            event=LinkAdded(
              fact_id=@workflow_ledger.FactId("l-c-p-\{i}") catch {
                _ => abort("valid fid")
              },
              link_id=@workflow_ledger.LinkId("l-c-p-\{i}") catch {
                _ => abort("valid lid")
              },
              from_ref=Effort(project=proj, effort_id=child_id, kind=Campaign),
              to_ref=Effort(project=proj, effort_id=parent_id, kind=Workstream),
              relation=ContributesTo,
              provenance=p0,
            ),
          ) catch {
            _ => abort("valid stored")
          },
        )
        seq += 1L
        events.push(
          @workflow_ledger.StoredLinkEvent(
            sequence=seq,
            recorded_at=rep_law_ts(1000L + seq),
            event=LinkAdded(
              fact_id=@workflow_ledger.FactId("l-sh-\{i}") catch {
                _ => abort("valid fid")
              },
              link_id=@workflow_ledger.LinkId("l-sh-\{i}") catch {
                _ => abort("valid lid")
              },
              from_ref=shared_pr.to_entity_ref(),
              to_ref=Effort(project=proj, effort_id=child_id, kind=Campaign),
              relation=ContributesTo,
              provenance=p0,
            ),
          ) catch {
            _ => abort("valid stored")
          },
        )
        seq += 1L
        events.push(
          @workflow_ledger.StoredLinkEvent(
            sequence=seq,
            recorded_at=rep_law_ts(1000L + seq),
            event=LinkAdded(
              fact_id=@workflow_ledger.FactId("l-own-\{i}") catch {
                _ => abort("valid fid")
              },
              link_id=@workflow_ledger.LinkId("l-own-\{i}") catch {
                _ => abort("valid lid")
              },
              from_ref=own_pr.to_entity_ref(),
              to_ref=Effort(project=proj, effort_id=child_id, kind=Campaign),
              relation=ContributesTo,
              provenance=p0,
            ),
          ) catch {
            _ => abort("valid stored")
          },
        )
      }
      let bundle = @workflow_ledger.ReportSourceBundle::PrivateSources(
        project=proj,
        discoveries=[],
        links=ReadOnlyArray::from_array(events),
        published_commit_id=None,
        published_history=None,
        pending_conflicts=[],
        repair_state=@workflow_ledger.PrivateRepairState::none(),
      )
      let mat = @workflow_ledger.materialize_report_index_bundle(
        bundle,
        index_backend=PortableFold,
        verified_at=rep_law_ts(9999L),
      ) catch {
        _ => abort("valid materialize")
      }
      let parent = mat.progress.efforts
        .iter()
        .find_first(e => e.effort_id.to_string() == "parent-push")
      let (pr_count, shared_paths) = match parent {
        Some(ep) => {
          let sp = match
            ep.distinct_prs
            .iter()
            .find_first(p => p.pr.repository.to_string() == "acme/shared") {
            Some(p) => p.paths.length()
            None => 0
          }
          (ep.distinct_pr_count, sp)
        }
        None => (-1, -1)
      }
      // Verify JSON round-trip of progress report.
      let rt : @app.WireProgressReportView = @json.from_json(
        mat.progress.to_json(),
      ) catch {
        _ => abort("progress report round-trip failed")
      }
      @expect.expect_all(s => {
        s.expect(pr_count).to_equal(1 + n)
        s.expect(shared_paths).to_equal(n)
        s.expect(rt).to_equal(mat.progress)
      })
    },
    count=25,
    seed=4101,
  )
}

///|
test "law 4.1: prefix lineage replacement at same version is detected deterministically on all four targets" {
  let prev : ReadOnlyArray[@app.WireStreamSourceProgress] = [
    PublishedStream(
      stream_id=@app.WireStreamKey("wf/d/offline-search"),
      version=@app.WireStreamPosition(1L),
      digest=@app.WireStreamDigest("a".repeat(64)),
    ),
    LocalStream(
      stream=@app.WireStreamKey("d/offline-search"),
      sequence=@app.WireStreamPosition(4L),
    ),
  ]
  let replaced_pub : ReadOnlyArray[@app.WireStreamSourceProgress] = [
    PublishedStream(
      stream_id=@app.WireStreamKey("wf/d/offline-search"),
      version=@app.WireStreamPosition(1L),
      digest=@app.WireStreamDigest("b".repeat(64)),
    ),
    LocalStream(
      stream=@app.WireStreamKey("d/offline-search"),
      sequence=@app.WireStreamPosition(4L),
    ),
  ]
  let rewound_local : ReadOnlyArray[@app.WireStreamSourceProgress] = [
    PublishedStream(
      stream_id=@app.WireStreamKey("wf/d/offline-search"),
      version=@app.WireStreamPosition(1L),
      digest=@app.WireStreamDigest("a".repeat(64)),
    ),
    LocalStream(
      stream=@app.WireStreamKey("d/offline-search"),
      sequence=@app.WireStreamPosition(2L),
    ),
  ]
  let m1 = @workflow_ledger.detect_prefix_lineage_mismatch(
    indexed_progress=prev[:],
    current_progress=replaced_pub[:],
    current_published_history=None,
  )
  let m2 = @workflow_ledger.detect_prefix_lineage_mismatch(
    indexed_progress=prev[:],
    current_progress=rewound_local[:],
    current_published_history=None,
  )
  let m0 = @workflow_ledger.detect_prefix_lineage_mismatch(
    indexed_progress=prev[:],
    current_progress=prev[:],
    current_published_history=None,
  )
  @expect.expect_all(s => {
    s.expect(m1.length()).to_equal(1)
    s.expect(m1[0].contains("changed lineage")).to_be_true()
    s.expect(m2.length()).to_equal(1)
    s.expect(m2[0].contains("rewound")).to_be_true()
    s.expect(m0.length()).to_equal(0)
  })
}

///|
test "law 4.1 property: every constructible WireStreamSourceProgress round-trips through JSON on all four targets" {
  @expect.for_all(
    (raw_seq : Int64) => {
      let pos_val = if raw_seq == -9223372036854775808L {
        0L
      } else if raw_seq < 0L {
        -raw_seq
      } else {
        raw_seq
      }
      let pos = @app.WireStreamPosition(pos_val) catch { _ => abort("pos") }
      let local_p : @app.WireStreamSourceProgress = LocalStream(
        stream=@app.WireStreamKey("d_idea-\{pos_val % 97L}") catch {
          _ => abort("key")
        },
        sequence=pos,
      )
      let pub_p : @app.WireStreamSourceProgress = PublishedStream(
        stream_id=@app.WireStreamKey("wf/d/idea-\{pos_val % 97L}") catch {
          _ => abort("sid")
        },
        version=pos,
        digest=@app.WireStreamDigest("sha256:dig-\{pos_val % 997L}") catch {
          _ => abort("dig")
        },
      )
      let dec_local : @app.WireStreamSourceProgress = @json.from_json(
        local_p.to_json(),
      ) catch {
        _ => abort("local round-trip")
      }
      let dec_pub : @app.WireStreamSourceProgress = @json.from_json(
        pub_p.to_json(),
      ) catch {
        _ => abort("pub round-trip")
      }
      @expect.expect_all(s => {
        s.expect(dec_local).to_equal(local_p)
        s.expect(dec_pub).to_equal(pub_p)
      })
    },
    count=32,
    seed=4109,
  )
}

///|
test "law 4.1 property: filter_*_report equals direct filtered build_*_report and all four reports round-trip through JSON on all four targets" {
  @expect.for_all(
    (seed_i : Int32) => {
      let idx = (if seed_i < 0 { -seed_i } else { seed_i }) % 3
      let proj = @app.ProjectId("urn:mc:proj:law-11223344") catch {
        _ => abort("valid proj")
      }
      let d0 = @workflow_ledger.DiscoveryId("idea-a") catch { _ => abort("d0") }
      let d1 = @workflow_ledger.DiscoveryId("idea-b") catch { _ => abort("d1") }
      let ef0 = @workflow_ledger.EffortId("eff-a") catch { _ => abort("ef0") }
      let ef1 = @workflow_ledger.EffortId("eff-b") catch { _ => abort("ef1") }
      let p0 = rep_law_prov(1000L) catch { _ => abort("p0") }
      let rel = @workflow_ledger.ReleaseRef(
        project=proj,
        forge=@workflow_ledger.ForgeHost("github.com") catch { _ => abort("f") },
        repository=@workflow_ledger.RepositorySlug("acme/app") catch {
          _ => abort("r")
        },
        tag=@workflow_ledger.ReleaseTag("v1.\{idx}.0") catch { _ => abort("t") },
      )
      let discs : ReadOnlyArray[
        (
          @workflow_ledger.DiscoveryId,
          ReadOnlyArray[@workflow_ledger.StoredLedgerEvent],
        ),
      ] = [
        (
          d0,
          [
            @workflow_ledger.StoredLedgerEvent(
              sequence=1L,
              recorded_at=rep_law_ts(1000L),
              event=DiscoveryRecorded(
                fact_id=@workflow_ledger.FactId("da-1") catch {
                  _ => abort("f")
                },
                project=proj,
                discovery_id=d0,
                title=@workflow_ledger.DiscoveryTitle("Idea A") catch {
                  _ => abort("t")
                },
                producer=@workflow_ledger.ProducerRef("pm:alex") catch {
                  _ => abort("p")
                },
                source_ref=@workflow_ledger.SourceRef("notes/a.md") catch {
                  _ => abort("s")
                },
                rationale=@workflow_ledger.Rationale("Reason A") catch {
                  _ => abort("r")
                },
                recorded_at=rep_law_ts(1000L),
              ),
            ) catch {
              _ => abort("s")
            },
          ],
        ),
        (
          d1,
          [
            @workflow_ledger.StoredLedgerEvent(
              sequence=1L,
              recorded_at=rep_law_ts(1100L),
              event=DiscoveryRecorded(
                fact_id=@workflow_ledger.FactId("db-1") catch {
                  _ => abort("f")
                },
                project=proj,
                discovery_id=d1,
                title=@workflow_ledger.DiscoveryTitle("Idea B") catch {
                  _ => abort("t")
                },
                producer=@workflow_ledger.ProducerRef("pm:alex") catch {
                  _ => abort("p")
                },
                source_ref=@workflow_ledger.SourceRef("notes/b.md") catch {
                  _ => abort("s")
                },
                rationale=@workflow_ledger.Rationale("Reason B") catch {
                  _ => abort("r")
                },
                recorded_at=rep_law_ts(1100L),
              ),
            ) catch {
              _ => abort("s")
            },
          ],
        ),
      ]
      let links : ReadOnlyArray[@workflow_ledger.StoredLinkEvent] = [
        @workflow_ledger.StoredLinkEvent(
          sequence=1L,
          recorded_at=rep_law_ts(2000L),
          event=EffortRegistered(
            fact_id=@workflow_ledger.FactId("ef-0") catch { _ => abort("f") },
            project=proj,
            effort_id=ef0,
            kind=Campaign,
            title=@workflow_ledger.DiscoveryTitle("Effort A") catch {
              _ => abort("t")
            },
            provenance=p0,
          ),
        ) catch {
          _ => abort("s")
        },
        @workflow_ledger.StoredLinkEvent(
          sequence=2L,
          recorded_at=rep_law_ts(2100L),
          event=EffortRegistered(
            fact_id=@workflow_ledger.FactId("ef-1") catch { _ => abort("f") },
            project=proj,
            effort_id=ef1,
            kind=Sprint,
            title=@workflow_ledger.DiscoveryTitle("Effort B") catch {
              _ => abort("t")
            },
            provenance=p0,
          ),
        ) catch {
          _ => abort("s")
        },
        @workflow_ledger.StoredLinkEvent(
          sequence=3L,
          recorded_at=rep_law_ts(2200L),
          event=ObservationRecorded(
            fact_id=@workflow_ledger.FactId("rel-0") catch { _ => abort("f") },
            observation=ReleasePublished(release=rel, delivered_revision=None),
            provenance=p0,
          ),
        ) catch {
          _ => abort("s")
        },
      ]
      let bundle = @workflow_ledger.ReportSourceBundle::PrivateSources(
        project=proj,
        discoveries=discs,
        links~,
        published_commit_id=None,
        published_history=None,
        pending_conflicts=[],
        repair_state=@workflow_ledger.PrivateRepairState::none(),
      )
      let now = rep_law_ts(9000L)
      let mat = @workflow_ledger.materialize_report_index_bundle(
        bundle,
        index_backend=PortableFold,
        verified_at=now,
      ) catch {
        _ => abort("mat")
      }
      let fd_dom = if idx == 0 {
        Some(d0)
      } else if idx == 1 {
        Some(d1)
      } else {
        None
      }
      let fd_wire = fd_dom.map(d => {
        @app.WireDiscoveryId(d.as_str()) catch {
          _ => abort("wd")
        }
      })
      let fe_dom = if idx == 1 { Some(ef1) } else { Some(ef0) }
      let fe_wire = fe_dom.map(e => {
        @app.WireEffortId(e.as_str()) catch {
          _ => abort("we")
        }
      })
      let fr = Some(
        @app.WireReleaseFilter("v1.\{idx}.0") catch {
          _ => abort("wr")
        },
      )
      let ho_direct = @workflow_ledger.build_handoffs_report(
        bundle,
        filter_discovery=fd_dom,
        verified_at=now,
      ) catch {
        _ => abort("ho")
      }
      let pr_direct = @workflow_ledger.build_progress_report(
        bundle,
        filter_effort=fe_dom,
        verified_at=now,
      ) catch {
        _ => abort("pr")
      }
      let out_direct = @workflow_ledger.build_outcomes_report(
        bundle,
        filter_release=fr,
        filter_effort=fe_dom,
        verified_at=now,
      ) catch {
        _ => abort("out")
      }
      let hi_direct = @workflow_ledger.build_history_report(
        bundle,
        filter_discovery=fd_dom,
        filter_effort=fe_dom,
        verified_at=now,
      ) catch {
        _ => abort("hi")
      }
      let ho_rt : @app.WireHandoffReportView = @json.from_json(
        mat.handoffs.to_json(),
      ) catch {
        _ => abort("ho rt")
      }
      let out_rt : @app.WireOutcomeReportView = @json.from_json(
        mat.outcomes.to_json(),
      ) catch {
        _ => abort("out rt")
      }
      let hi_rt : @app.WireHistoryReportView = @json.from_json(
        mat.history.to_json(),
      ) catch {
        _ => abort("hi rt")
      }
      @expect.expect_all(s => {
        s
        .expect(@workflow_ledger.filter_handoffs_report(mat.handoffs, fd_wire))
        .to_equal(ho_direct)
        s
        .expect(@workflow_ledger.filter_progress_report(mat.progress, fe_wire))
        .to_equal(pr_direct)
        s
        .expect(
          @workflow_ledger.filter_outcomes_report(mat.outcomes, fr, fe_wire),
        )
        .to_equal(out_direct)
        s
        .expect(
          @workflow_ledger.filter_history_report(mat.history, fd_wire, fe_wire),
        )
        .to_equal(hi_direct)
        s.expect(ho_rt).to_equal(mat.handoffs)
        s.expect(out_rt).to_equal(mat.outcomes)
        s.expect(hi_rt).to_equal(mat.history)
      })
    },
    count=24,
    seed=4102,
  )
}
