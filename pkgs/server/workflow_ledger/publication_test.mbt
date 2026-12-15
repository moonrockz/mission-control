// Unit tests for pure four-target workflow ledger publication core
// (`pkgs/server/workflow_ledger/publication.mbt`).

///|
fn pub_test_project() -> @app.ProjectId {
  @app.ProjectId("urn:mc:proj:search-11223344") catch {
    _ => abort("valid project id")
  }
}

///|
fn pub_test_workspace() -> @app.WorkspaceId {
  @app.WorkspaceId("urn:mc:ws:main-11223344") catch {
    _ => abort("valid workspace id")
  }
}

///|
fn pub_test_ts(ms : Int64) -> @app.UnixMillis {
  @app.UnixMillis(ms) catch {
    _ => abort("valid ts")
  }
}

///|
test "allowlist projection excludes local drafts and private paths while preserving shareable facts" {
  let proj = pub_test_project()
  let disc_id = @workflow_ledger.DiscoveryId("offline-search")
  let disc_ev = @workflow_ledger.WorkflowLedgerEvent::DiscoveryRecorded(
    fact_id=@workflow_ledger.FactId("disc-1"),
    project=proj,
    discovery_id=disc_id,
    title=@workflow_ledger.DiscoveryTitle("Offline Search"),
    producer=@workflow_ledger.ProducerRef("researcher:maya"),
    source_ref=@workflow_ledger.SourceRef("notes/offline-search.md"),
    rationale=@workflow_ledger.Rationale("Field engineers lose signal"),
    recorded_at=pub_test_ts(1000L),
  )
  let draft_ev = @workflow_ledger.WorkflowLedgerEvent::RevisionRecorded(
    fact_id=@workflow_ledger.FactId("rev-draft-1"),
    revision=@workflow_ledger.RevisionNumber(1),
    supersedes=None,
    intent_uri=None,
    source_ref=@workflow_ledger.SourceRef("kb/search/offline-search.md"),
    source_digest=@workflow_ledger.SourceDigest("fnv1a64:0123456789abcdef:42"),
    status=Draft,
    producer=@workflow_ledger.ProducerRef("pm:alex"),
    rationale=@workflow_ledger.Rationale("CANARY_DRAFT_SECRET internal notes"),
    recorded_at=pub_test_ts(2000L),
  )
  let private_rev_ev = @workflow_ledger.WorkflowLedgerEvent::RevisionRecorded(
    fact_id=@workflow_ledger.FactId("rev-priv-2"),
    revision=@workflow_ledger.RevisionNumber(2),
    supersedes=Some(@workflow_ledger.RevisionNumber(1)),
    intent_uri=None,
    source_ref=@workflow_ledger.SourceRef("/Users/alice/private/secret.md"),
    source_digest=@workflow_ledger.SourceDigest("fnv1a64:0123456789abcdef:43"),
    status=Ready,
    producer=@workflow_ledger.ProducerRef("pm:alex"),
    rationale=@workflow_ledger.Rationale("CANARY_PRIVATE_PATH_SECRET"),
    recorded_at=pub_test_ts(3000L),
  )
  let ready_ev = @workflow_ledger.WorkflowLedgerEvent::RevisionRecorded(
    fact_id=@workflow_ledger.FactId("rev-ready-3"),
    revision=@workflow_ledger.RevisionNumber(3),
    supersedes=Some(@workflow_ledger.RevisionNumber(2)),
    intent_uri=None,
    source_ref=@workflow_ledger.SourceRef("kb/search/offline-search.md"),
    source_digest=@workflow_ledger.SourceDigest("fnv1a64:0123456789abcdef:44"),
    status=Ready,
    producer=@workflow_ledger.ProducerRef("pm:alex"),
    rationale=@workflow_ledger.Rationale("Ready for delivery"),
    recorded_at=pub_test_ts(4000L),
  )
  let stored : ReadOnlyArray[@workflow_ledger.StoredLedgerEvent] = [
    @workflow_ledger.StoredLedgerEvent(
      sequence=1L,
      recorded_at=pub_test_ts(1000L),
      event=disc_ev,
    ),
    @workflow_ledger.StoredLedgerEvent(
      sequence=2L,
      recorded_at=pub_test_ts(2000L),
      event=draft_ev,
    ),
    @workflow_ledger.StoredLedgerEvent(
      sequence=3L,
      recorded_at=pub_test_ts(3000L),
      event=private_rev_ev,
    ),
    @workflow_ledger.StoredLedgerEvent(
      sequence=4L,
      recorded_at=pub_test_ts(4000L),
      event=ready_ev,
    ),
  ]
  let empty_history = @journal.History::from_committed([])
  let plan = @workflow_ledger.plan_publication(
    project=proj,
    workspace=pub_test_workspace(),
    branch=@workflow_ledger.JournalBranchName::default_branch(),
    selection=AllEligible,
    discoveries=[(disc_id, stored)],
    links=[],
    published_history=empty_history,
    pending_batches=[],
  )
  assert_eq(plan.batches().length(), 1)
  let batch = plan.batches()[0]
  // Only DiscoveryRecorded and Ready revision r3 are exported (self-contained stream with no gaps).
  assert_eq(batch.facts().length(), 2)
  assert_eq(batch.batch().events.length(), 2)
  // Verify zero canary text leaks into any exported event payload bytes.
  for ev in batch.batch().events {
    let text = @utf8.decode(ev.payload)
    assert_false(text.contains("CANARY_DRAFT_SECRET"))
    assert_false(text.contains("CANARY_PRIVATE_PATH_SECRET"))
    assert_false(text.contains("/Users/alice/private"))
    // Round-trip decode each shareable payload cleanly.
    let decoded = @workflow_ledger.decode_shareable_fact_bytes(ev.payload)
    assert_eq(@workflow_ledger.encode_shareable_fact_bytes(decoded), ev.payload)
  }
  assert_eq(plan.excluded().length(), 2)
  assert_eq(plan.excluded()[0].reason(), LocalDraft)
  assert_eq(plan.excluded()[1].reason(), PrivatePath)

  // Verify self-contained published stream gets contiguous versions 1..2 with no gaps.
  let after_pub = empty_history.append(batch.batch())
  let tail = after_pub.tail(batch.stream_id())
  assert_eq(tail.version, Some(@eventing.StreamVersion(2L)))
}

///|
test "preview digest changes when local state or selection changes and is deterministic for identical inputs" {
  let proj = pub_test_project()
  let disc_id = @workflow_ledger.DiscoveryId("offline-search")
  let disc_ev = @workflow_ledger.WorkflowLedgerEvent::DiscoveryRecorded(
    fact_id=@workflow_ledger.FactId("disc-1"),
    project=proj,
    discovery_id=disc_id,
    title=@workflow_ledger.DiscoveryTitle("Offline Search"),
    producer=@workflow_ledger.ProducerRef("researcher:maya"),
    source_ref=@workflow_ledger.SourceRef("notes/offline-search.md"),
    rationale=@workflow_ledger.Rationale("Field engineers lose signal"),
    recorded_at=pub_test_ts(1000L),
  )
  let s1 : ReadOnlyArray[@workflow_ledger.StoredLedgerEvent] = [
    @workflow_ledger.StoredLedgerEvent(
      sequence=1L,
      recorded_at=pub_test_ts(1000L),
      event=disc_ev,
    ),
  ]
  let empty_history = @journal.History::from_committed([])
  let p1 = @workflow_ledger.plan_publication(
    project=proj,
    workspace=pub_test_workspace(),
    branch=@workflow_ledger.JournalBranchName::default_branch(),
    selection=AllEligible,
    discoveries=[(disc_id, s1)],
    links=[],
    published_history=empty_history,
    pending_batches=[],
  )
  let p2 = @workflow_ledger.plan_publication(
    project=proj,
    workspace=pub_test_workspace(),
    branch=@workflow_ledger.JournalBranchName::default_branch(),
    selection=AllEligible,
    discoveries=[(disc_id, s1)],
    links=[],
    published_history=empty_history,
    pending_batches=[],
  )
  assert_eq(p1.selection_digest(), p2.selection_digest())
  assert_eq(p1.batches()[0].export_id(), p2.batches()[0].export_id())

  // Adding a local fact changes the confirmation digest even if it is a draft.
  let s2 : ReadOnlyArray[@workflow_ledger.StoredLedgerEvent] = [
    s1[0],
    @workflow_ledger.StoredLedgerEvent(
      sequence=2L,
      recorded_at=pub_test_ts(2000L),
      event=RevisionRecorded(
        fact_id=@workflow_ledger.FactId("rev-1"),
        revision=@workflow_ledger.RevisionNumber(1),
        supersedes=None,
        intent_uri=None,
        source_ref=@workflow_ledger.SourceRef("kb/search/offline-search.md"),
        source_digest=@workflow_ledger.SourceDigest(
          "fnv1a64:0123456789abcdef:42",
        ),
        status=Draft,
        producer=@workflow_ledger.ProducerRef("pm:alex"),
        rationale=@workflow_ledger.Rationale("Draft edit"),
        recorded_at=pub_test_ts(2000L),
      ),
    ),
  ]
  let p_changed = @workflow_ledger.plan_publication(
    project=proj,
    workspace=pub_test_workspace(),
    branch=@workflow_ledger.JournalBranchName::default_branch(),
    selection=AllEligible,
    discoveries=[(disc_id, s2)],
    links=[],
    published_history=empty_history,
    pending_batches=[],
  )
  assert_not_eq(p1.selection_digest(), p_changed.selection_digest())
}

///|
test "evaluate_publication_replay rejects conflicting discovery decisions and accepts independent link observations" {
  let proj = pub_test_project()
  let disc_id = @workflow_ledger.DiscoveryId("offline-search")
  let disc_sid = @workflow_ledger.published_discovery_stream_id(disc_id)
  let links_sid = @workflow_ledger.published_links_stream_id()

  let deferred_bytes = @workflow_ledger.encode_shareable_fact_bytes(
    DiscoveryDeferredPublished(
      fact_id=@workflow_ledger.FactId("defer-a"),
      producer=@workflow_ledger.ProducerRef("pm:alice"),
      rationale=@workflow_ledger.Rationale("Deferred in clone A"),
      recorded_at=pub_test_ts(1000L),
    ),
  )
  let withdrawn_bytes = @workflow_ledger.encode_shareable_fact_bytes(
    DiscoveryWithdrawnPublished(
      fact_id=@workflow_ledger.FactId("withdraw-b"),
      producer=@workflow_ledger.ProducerRef("pm:bob"),
      rationale=@workflow_ledger.Rationale("Withdrawn in clone B"),
      recorded_at=pub_test_ts(1100L),
    ),
  )
  let batch_a = @journal.Batch(
    @journal.BatchId("exp-disc-a"),
    disc_sid,
    @journal.Prefix::empty(),
    [
      @journal.Event(
        @workflow_ledger.export_event_id_for_fact(
          @workflow_ledger.FactId("defer-a"),
        ),
        deferred_bytes,
      ),
    ],
  )
  let batch_b = @journal.Batch(
    @journal.BatchId("exp-disc-b"),
    disc_sid,
    @journal.Prefix::empty(),
    [
      @journal.Event(
        @workflow_ledger.export_event_id_for_fact(
          @workflow_ledger.FactId("withdraw-b"),
        ),
        withdrawn_bytes,
      ),
    ],
  )
  let hist_a = @journal.History::from_committed([]).append(batch_a)
  let disc_decision = @workflow_ledger.evaluate_publication_replay(
    batch_b,
    hist_a.read(disc_sid),
  )
  assert_true(disc_decision is RejectReplay)

  // On links stream: independent observation with satisfied effort reference replays cleanly.
  let prov = @workflow_ledger.ObservationProvenance(
    producer=@workflow_ledger.ProducerRef("ci:bot"),
    source=@workflow_ledger.SourceAuthorityId("github.com"),
    source_revision=@workflow_ledger.SourceRevision("sha-1"),
    observed_at=pub_test_ts(2000L),
    rationale=@workflow_ledger.Rationale("Observed outcome"),
  )
  let effort_id = @workflow_ledger.EffortId("camp-offline")
  let effort_bytes = @workflow_ledger.encode_shareable_fact_bytes(
    EffortPublished(
      fact_id=@workflow_ledger.FactId("eff-1"),
      project=proj,
      effort_id~,
      kind=Campaign,
      title=@workflow_ledger.DiscoveryTitle("Offline Campaign"),
      provenance=prov,
    ),
  )
  let obs_ok_bytes = @workflow_ledger.encode_shareable_fact_bytes(
    ObservationPublished(
      fact_id=@workflow_ledger.FactId("obs-1"),
      observation=OutcomeAssessed(
        subject=Effort(project=proj, effort_id~, kind=Campaign),
        status=Achieved,
        summary=@workflow_ledger.Rationale("Latency target achieved"),
      ),
      provenance=prov,
    ),
  )
  let obs_missing_effort_bytes = @workflow_ledger.encode_shareable_fact_bytes(
    ObservationPublished(
      fact_id=@workflow_ledger.FactId("obs-2"),
      observation=OutcomeAssessed(
        subject=Effort(
          project=proj,
          effort_id=@workflow_ledger.EffortId("missing-effort"),
          kind=Campaign,
        ),
        status=Achieved,
        summary=@workflow_ledger.Rationale("Missing target"),
      ),
      provenance=prov,
    ),
  )
  let eff_batch = @journal.Batch(
    @journal.BatchId("exp-eff-1"),
    links_sid,
    @journal.Prefix::empty(),
    [
      @journal.Event(
        @workflow_ledger.export_event_id_for_fact(
          @workflow_ledger.FactId("eff-1"),
        ),
        effort_bytes,
      ),
    ],
  )
  let obs_ok_batch = @journal.Batch(
    @journal.BatchId("exp-obs-1"),
    links_sid,
    @journal.Prefix::empty(),
    [
      @journal.Event(
        @workflow_ledger.export_event_id_for_fact(
          @workflow_ledger.FactId("obs-1"),
        ),
        obs_ok_bytes,
      ),
    ],
  )
  let obs_missing_batch = @journal.Batch(
    @journal.BatchId("exp-obs-2"),
    links_sid,
    @journal.Prefix::empty(),
    [
      @journal.Event(
        @workflow_ledger.export_event_id_for_fact(
          @workflow_ledger.FactId("obs-2"),
        ),
        obs_missing_effort_bytes,
      ),
    ],
  )
  let links_hist = @journal.History::from_committed([]).append(eff_batch)
  assert_true(
    @workflow_ledger.evaluate_publication_replay(
      obs_ok_batch,
      links_hist.read(links_sid),
    )
    is AcceptReplay,
  )
  assert_true(
    @workflow_ledger.evaluate_publication_replay(
      obs_missing_batch,
      links_hist.read(links_sid),
    )
    is RejectReplay,
  )
}

///|
test "domain publication smart constructors raise specific typed WorkflowLedgerError variants" {
  let bad_branch : Result[
    @workflow_ledger.JournalBranchName,
    @workflow_ledger.WorkflowLedgerError,
  ] = Ok(@workflow_ledger.JournalBranchName("Factory-Ledger")) catch {
    err => Err(err)
  }
  let bad_export : Result[
    @workflow_ledger.ExportId,
    @workflow_ledger.WorkflowLedgerError,
  ] = Ok(@workflow_ledger.ExportId("-bad-export")) catch { err => Err(err) }
  let bad_digest : Result[
    @workflow_ledger.PreviewDigest,
    @workflow_ledger.WorkflowLedgerError,
  ] = Ok(@workflow_ledger.PreviewDigest("sha256:short")) catch {
    err => Err(err)
  }
  assert_true(bad_branch is Err(InvalidJournalBranchName(..)))
  assert_true(bad_export is Err(InvalidExportId(..)))
  assert_true(bad_digest is Err(InvalidPreviewDigest(..)))
}

///|
test "hardened private-path filter blocks bypass patterns across all exported text and provenance fields" {
  let bypasses = [
    "~", "~/secrets.md", "~alice/secrets.md", "a/..\\secret.md", "a\\../secret.md",
    "C:secret.md", "ev:file:///etc/passwd", "ev:~/secrets.txt", "ev:C:/Users/alice/secret.md",
    "ev:D:\\private\\keys.pem", "ev:/etc/passwd", "ev:\\\\server\\share\\secret",
    "notes in /Users/bob/private.md here",
  ]
  for raw in bypasses {
    assert_true(@workflow_ledger.is_private_local_path(raw))
  }
  // Ensure legitimate portable identifiers do NOT false-positive.
  for
    ok in [
      "notes/offline-search.md", "kb/search/offline-search.md", "researcher:maya",
      "pm:alex", "ci:runner", "github.com", "mc-intent://acme/search/offline-search",
      "https://github.com/acme/search-lib/pull/12", "sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
    ] {
    assert_false(@workflow_ledger.is_private_local_path(ok))
  }
  // Check rationale, provenance, Artifact.source, DiscoveryDeferred, DiscoveryWithdrawn, LinkRemoved, FactCorrected.
  let proj = pub_test_project()
  let bad_rat = @workflow_ledger.Rationale("see ~alice/secrets.md for details")
  let ok_rat = @workflow_ledger.Rationale("Safe portable rationale")
  let ok_prod = @workflow_ledger.ProducerRef("pm:alex")
  let ts = pub_test_ts(5000L)
  let deferred_bad = @workflow_ledger.WorkflowLedgerEvent::DiscoveryDeferred(
    fact_id=@workflow_ledger.FactId("def-1"),
    producer=ok_prod,
    rationale=bad_rat,
    recorded_at=ts,
  )
  let withdrawn_bad = @workflow_ledger.WorkflowLedgerEvent::DiscoveryWithdrawn(
    fact_id=@workflow_ledger.FactId("wd-1"),
    producer=ok_prod,
    rationale=@workflow_ledger.Rationale("stored at C:secret.md"),
    recorded_at=ts,
  )
  assert_true(
    @workflow_ledger.project_discovery_event_for_export(deferred_bad)
    is Err((PrivatePath, _)),
  )
  assert_true(
    @workflow_ledger.project_discovery_event_for_export(withdrawn_bad)
    is Err((PrivatePath, _)),
  )
  let bad_prov = @workflow_ledger.ObservationProvenance(
    producer=ok_prod,
    source=@workflow_ledger.SourceAuthorityId("ev:/etc/passwd"),
    source_revision=@workflow_ledger.SourceRevision("rev-1"),
    observed_at=ts,
    rationale=ok_rat,
  )
  let ok_prov = @workflow_ledger.ObservationProvenance(
    producer=ok_prod,
    source=@workflow_ledger.SourceAuthorityId("github.com"),
    source_revision=@workflow_ledger.SourceRevision("sha-1"),
    observed_at=ts,
    rationale=ok_rat,
  )
  let link_removed_bad = @workflow_ledger.LedgerLinkEvent::LinkRemoved(
    fact_id=@workflow_ledger.FactId("lr-1"),
    link_id=@workflow_ledger.LinkId("l-1"),
    provenance=bad_prov,
  )
  let fact_corrected_bad = @workflow_ledger.LedgerLinkEvent::FactCorrected(
    fact_id=@workflow_ledger.FactId("fc-1"),
    corrects_fact=@workflow_ledger.FactId("f-0"),
    resolution=Retracted,
    provenance=bad_prov,
  )
  let art_source_bad = @workflow_ledger.LedgerLinkEvent::LinkAdded(
    fact_id=@workflow_ledger.FactId("la-1"),
    link_id=@workflow_ledger.LinkId("l-2"),
    from_ref=Effort(
      project=proj,
      effort_id=@workflow_ledger.EffortId("e-1"),
      kind=Campaign,
    ),
    to_ref=Artifact(
      project=proj,
      source=@workflow_ledger.SourceAuthorityId("ev:C:/Users/alice/secret.md"),
      source_ref=@workflow_ledger.SourceRef("docs/report.md"),
    ),
    relation=ProducesArtifact,
    provenance=ok_prov,
  )
  assert_true(
    @workflow_ledger.project_link_event_for_export(link_removed_bad)
    is Err((PrivatePath, _)),
  )
  assert_true(
    @workflow_ledger.project_link_event_for_export(fact_corrected_bad)
    is Err((PrivatePath, _)),
  )
  assert_true(
    @workflow_ledger.project_link_event_for_export(art_source_bad)
    is Err((PrivatePath, _)),
  )
}

///|
test "cross-clone links replay rejects conflicting observations across distinct ProjectIds and unsatisfied release references" {
  let proj_a = @app.ProjectId("urn:mc:proj:clone-a-11111111")
  let proj_b = @app.ProjectId("urn:mc:proj:clone-b-22222222")
  let links_sid = @workflow_ledger.published_links_stream_id()
  let prov = @workflow_ledger.ObservationProvenance(
    producer=@workflow_ledger.ProducerRef("forge:github"),
    source=@workflow_ledger.SourceAuthorityId("github.com"),
    source_revision=@workflow_ledger.SourceRevision("sha-1"),
    observed_at=pub_test_ts(2000L),
    rationale=@workflow_ledger.Rationale("Authoritative forge state"),
  )
  let pr_a = @workflow_ledger.PullRequestRef(
    project=proj_a,
    forge=@workflow_ledger.ForgeHost("github.com"),
    repository=@workflow_ledger.RepositorySlug("acme/search-lib"),
    number=@workflow_ledger.PullRequestNumber(12),
  )
  let pr_b = @workflow_ledger.PullRequestRef(
    project=proj_b,
    forge=@workflow_ledger.ForgeHost("github.com"),
    repository=@workflow_ledger.RepositorySlug("acme/search-lib"),
    number=@workflow_ledger.PullRequestNumber(12),
  )
  let rel_a = @workflow_ledger.ReleaseRef(
    project=proj_a,
    forge=@workflow_ledger.ForgeHost("github.com"),
    repository=@workflow_ledger.RepositorySlug("acme/search-cli"),
    tag=@workflow_ledger.ReleaseTag("v1.4.0"),
  )
  let rel_b = @workflow_ledger.ReleaseRef(
    project=proj_b,
    forge=@workflow_ledger.ForgeHost("github.com"),
    repository=@workflow_ledger.RepositorySlug("acme/search-cli"),
    tag=@workflow_ledger.ReleaseTag("v1.4.0"),
  )
  let rel_missing = @workflow_ledger.ReleaseRef(
    project=proj_b,
    forge=@workflow_ledger.ForgeHost("github.com"),
    repository=@workflow_ledger.RepositorySlug("acme/search-cli"),
    tag=@workflow_ledger.ReleaseTag("v9.9.9"),
  )
  let run_id = @app.LiveRunId("run-shared-1")
  let eff_id = @workflow_ledger.EffortId("camp-1")
  let b_obs_a = @journal.Batch(
    @journal.BatchId("exp-a-1"),
    links_sid,
    @journal.Prefix::empty(),
    [
      @journal.Event(
        @workflow_ledger.export_event_id_for_fact(
          @workflow_ledger.FactId("eff-a"),
        ),
        @workflow_ledger.encode_shareable_fact_bytes(
          EffortPublished(
            fact_id=@workflow_ledger.FactId("eff-a"),
            project=proj_a,
            effort_id=eff_id,
            kind=Campaign,
            title=@workflow_ledger.DiscoveryTitle("Campaign 1"),
            provenance=prov,
          ),
        ),
      ),
      @journal.Event(
        @workflow_ledger.export_event_id_for_fact(
          @workflow_ledger.FactId("pr-a"),
        ),
        @workflow_ledger.encode_shareable_fact_bytes(
          ObservationPublished(
            fact_id=@workflow_ledger.FactId("pr-a"),
            observation=PullRequestStateObserved(
              pr=pr_a,
              state=Merged,
              authoritative=true,
            ),
            provenance=prov,
          ),
        ),
      ),
      @journal.Event(
        @workflow_ledger.export_event_id_for_fact(
          @workflow_ledger.FactId("rel-a"),
        ),
        @workflow_ledger.encode_shareable_fact_bytes(
          ObservationPublished(
            fact_id=@workflow_ledger.FactId("rel-a"),
            observation=ReleasePublished(
              release=rel_a,
              delivered_revision=Some(
                @workflow_ledger.DiscoveryRevisionRef(
                  project=proj_a,
                  discovery_id=@workflow_ledger.DiscoveryId("offline-search"),
                  revision=@workflow_ledger.RevisionNumber(3),
                ),
              ),
            ),
            provenance=prov,
          ),
        ),
      ),
      @journal.Event(
        @workflow_ledger.export_event_id_for_fact(
          @workflow_ledger.FactId("run-a"),
        ),
        @workflow_ledger.encode_shareable_fact_bytes(
          ObservationPublished(
            fact_id=@workflow_ledger.FactId("run-a"),
            observation=RunOutcomeObserved(
              run=@workflow_ledger.LiveRunRef(project=proj_a, run_id~),
              outcome=Succeeded,
            ),
            provenance=prov,
          ),
        ),
      ),
      @journal.Event(
        @workflow_ledger.export_event_id_for_fact(
          @workflow_ledger.FactId("out-a"),
        ),
        @workflow_ledger.encode_shareable_fact_bytes(
          ObservationPublished(
            fact_id=@workflow_ledger.FactId("out-a"),
            observation=OutcomeAssessed(
              subject=Effort(project=proj_a, effort_id=eff_id, kind=Campaign),
              status=Achieved,
              summary=@workflow_ledger.Rationale("Goal met"),
            ),
            provenance=prov,
          ),
        ),
      ),
    ],
  )
  let hist = @journal.History::from_committed([]).append(b_obs_a)
  let observed = hist.read(links_sid)

  // 1. Cross-clone conflicting PR observation (proj_b != proj_a) -> RejectReplay!
  let pr_conflict = @journal.Batch(
    @journal.BatchId("exp-b-pr"),
    links_sid,
    @journal.Prefix::empty(),
    [
      @journal.Event(
        @workflow_ledger.export_event_id_for_fact(
          @workflow_ledger.FactId("pr-b"),
        ),
        @workflow_ledger.encode_shareable_fact_bytes(
          ObservationPublished(
            fact_id=@workflow_ledger.FactId("pr-b"),
            observation=PullRequestStateObserved(
              pr=pr_b,
              state=ClosedUnmerged,
              authoritative=false,
            ),
            provenance=prov,
          ),
        ),
      ),
    ],
  )
  assert_true(
    @workflow_ledger.evaluate_publication_replay(pr_conflict, observed)
    is RejectReplay,
  )

  // 2. Conflicting OutcomeAssessed on same effort (proj_b != proj_a) -> RejectReplay!
  let outcome_conflict = @journal.Batch(
    @journal.BatchId("exp-b-out"),
    links_sid,
    @journal.Prefix::empty(),
    [
      @journal.Event(
        @workflow_ledger.export_event_id_for_fact(
          @workflow_ledger.FactId("out-b"),
        ),
        @workflow_ledger.encode_shareable_fact_bytes(
          ObservationPublished(
            fact_id=@workflow_ledger.FactId("out-b"),
            observation=OutcomeAssessed(
              subject=Effort(project=proj_b, effort_id=eff_id, kind=Campaign),
              status=NotAchieved,
              summary=@workflow_ledger.Rationale("Goal missed"),
            ),
            provenance=prov,
          ),
        ),
      ),
    ],
  )
  assert_true(
    @workflow_ledger.evaluate_publication_replay(outcome_conflict, observed)
    is RejectReplay,
  )

  // 3. Conflicting ReleasePublished -> RejectReplay!
  let rel_conflict = @journal.Batch(
    @journal.BatchId("exp-b-rel"),
    links_sid,
    @journal.Prefix::empty(),
    [
      @journal.Event(
        @workflow_ledger.export_event_id_for_fact(
          @workflow_ledger.FactId("rel-b"),
        ),
        @workflow_ledger.encode_shareable_fact_bytes(
          ObservationPublished(
            fact_id=@workflow_ledger.FactId("rel-b"),
            observation=ReleasePublished(release=rel_b, delivered_revision=None),
            provenance=prov,
          ),
        ),
      ),
    ],
  )
  assert_true(
    @workflow_ledger.evaluate_publication_replay(rel_conflict, observed)
    is RejectReplay,
  )

  // 4. Conflicting RunOutcomeObserved -> RejectReplay!
  let run_conflict = @journal.Batch(
    @journal.BatchId("exp-b-run"),
    links_sid,
    @journal.Prefix::empty(),
    [
      @journal.Event(
        @workflow_ledger.export_event_id_for_fact(
          @workflow_ledger.FactId("run-b"),
        ),
        @workflow_ledger.encode_shareable_fact_bytes(
          ObservationPublished(
            fact_id=@workflow_ledger.FactId("run-b"),
            observation=RunOutcomeObserved(
              run=@workflow_ledger.LiveRunRef(project=proj_b, run_id~),
              outcome=Failed,
            ),
            provenance=prov,
          ),
        ),
      ),
    ],
  )
  assert_true(
    @workflow_ledger.evaluate_publication_replay(run_conflict, observed)
    is RejectReplay,
  )

  // 5. ReleaseFeedbackRecorded referencing missing release -> RejectReplay!
  let fb_missing = @journal.Batch(
    @journal.BatchId("exp-b-fb"),
    links_sid,
    @journal.Prefix::empty(),
    [
      @journal.Event(
        @workflow_ledger.export_event_id_for_fact(
          @workflow_ledger.FactId("fb-b"),
        ),
        @workflow_ledger.encode_shareable_fact_bytes(
          ObservationPublished(
            fact_id=@workflow_ledger.FactId("fb-b"),
            observation=ReleaseFeedbackRecorded(
              release=rel_missing,
              origin_discovery=@workflow_ledger.DiscoveryId("offline-search"),
              origin_revision=@workflow_ledger.RevisionNumber(3),
              followup_discovery=@workflow_ledger.DiscoveryId("battery-fix"),
              summary=@workflow_ledger.Rationale("Missing release"),
            ),
            provenance=prov,
          ),
        ),
      ),
    ],
  )
  assert_true(
    @workflow_ledger.evaluate_publication_replay(fb_missing, observed)
    is RejectReplay,
  )

  // 6. ReleaseFeedbackRecorded referencing observed release -> AcceptReplay!
  let fb_ok = @journal.Batch(
    @journal.BatchId("exp-b-fb-ok"),
    links_sid,
    @journal.Prefix::empty(),
    [
      @journal.Event(
        @workflow_ledger.export_event_id_for_fact(
          @workflow_ledger.FactId("fb-ok"),
        ),
        @workflow_ledger.encode_shareable_fact_bytes(
          ObservationPublished(
            fact_id=@workflow_ledger.FactId("fb-ok"),
            observation=ReleaseFeedbackRecorded(
              release=rel_b,
              origin_discovery=@workflow_ledger.DiscoveryId("offline-search"),
              origin_revision=@workflow_ledger.RevisionNumber(3),
              followup_discovery=@workflow_ledger.DiscoveryId("battery-fix"),
              summary=@workflow_ledger.Rationale("Observed release feedback"),
            ),
            provenance=prov,
          ),
        ),
      ),
    ],
  )
  assert_true(
    @workflow_ledger.evaluate_publication_replay(fb_ok, observed)
    is AcceptReplay,
  )
}

///|
test "decode_export_receipts_json fails closed on malformed commit_id or tail_version and reconciles per branch" {
  let bad_commit_json = Json::object({
    "schema_version": Json::number(1.0),
    "receipts": Json::array([
      Json::object({
        "export_id": Json::string("exp-1"),
        "stream_id": Json::string("wf/d/offline-search"),
        "branch": Json::string("workflow-ledger"),
        "selection_digest": Json::string("sha256:" + "a".repeat(64)),
        "entries": Json::array([]),
        "state": Json::object({
          "Published": Json::object({
            "commit_id": Json::string("not-a-sha"),
            "tail_version": Json::number(1.0),
            "tail_digest": Json::string("d".repeat(64)),
          }),
        }),
      }),
    ]),
  })
  let bad_ver_json = Json::object({
    "schema_version": Json::number(1.0),
    "receipts": Json::array([
      Json::object({
        "export_id": Json::string("exp-1"),
        "stream_id": Json::string("wf/d/offline-search"),
        "branch": Json::string("workflow-ledger"),
        "selection_digest": Json::string("sha256:" + "a".repeat(64)),
        "entries": Json::array([]),
        "state": Json::object({
          "Published": Json::object({
            "tail_version": Json::number(0.0),
            "tail_digest": Json::string("d".repeat(64)),
          }),
        }),
      }),
    ]),
  })
  let r_commit : Result[
    ReadOnlyArray[@workflow_ledger.ExportReceiptRecord],
    @workflow_ledger.LedgerCodecError,
  ] = Ok(@workflow_ledger.decode_export_receipts_json(bad_commit_json)) catch {
    err => Err(err)
  }
  let r_ver : Result[
    ReadOnlyArray[@workflow_ledger.ExportReceiptRecord],
    @workflow_ledger.LedgerCodecError,
  ] = Ok(@workflow_ledger.decode_export_receipts_json(bad_ver_json)) catch {
    err => Err(err)
  }
  assert_true(r_commit is Err(MalformedEnvelope(..)))
  assert_true(r_ver is Err(MalformedEnvelope(..)))
}

///|
test "compute_stream_publication_state scopes freshness per discovery and reconcile recovers lost receipts from local facts" {
  let proj_a = @app.ProjectId("urn:mc:proj:clone-a-11111111")
  let proj_b = @app.ProjectId("urn:mc:proj:clone-b-22222222")
  let disc_a = @workflow_ledger.DiscoveryId("idea-a")
  let disc_b = @workflow_ledger.DiscoveryId("idea-b")
  let disc_c = @workflow_ledger.DiscoveryId("idea-c")
  let ts = pub_test_ts(6000L)
  let ev_a = @workflow_ledger.StoredLedgerEvent(
    sequence=1L,
    recorded_at=ts,
    event=DiscoveryRecorded(
      fact_id=@workflow_ledger.FactId("fa-1"),
      project=proj_a,
      discovery_id=disc_a,
      title=@workflow_ledger.DiscoveryTitle("Idea A"),
      producer=@workflow_ledger.ProducerRef("pm:alex"),
      source_ref=@workflow_ledger.SourceRef("notes/a.md"),
      rationale=@workflow_ledger.Rationale("Published idea A"),
      recorded_at=ts,
    ),
  )
  let ev_b = @workflow_ledger.StoredLedgerEvent(
    sequence=1L,
    recorded_at=ts,
    event=DiscoveryRecorded(
      fact_id=@workflow_ledger.FactId("fb-1"),
      project=proj_a,
      discovery_id=disc_b,
      title=@workflow_ledger.DiscoveryTitle("Idea B"),
      producer=@workflow_ledger.ProducerRef("pm:alex"),
      source_ref=@workflow_ledger.SourceRef("notes/b.md"),
      rationale=@workflow_ledger.Rationale("Unpublished local idea B"),
      recorded_at=ts,
    ),
  )
  let ev_c = @workflow_ledger.StoredLedgerEvent(
    sequence=1L,
    recorded_at=ts,
    event=DiscoveryRecorded(
      fact_id=@workflow_ledger.FactId("fc-1"),
      project=proj_a,
      discovery_id=disc_c,
      title=@workflow_ledger.DiscoveryTitle("Idea C"),
      producer=@workflow_ledger.ProducerRef("pm:alex"),
      source_ref=@workflow_ledger.SourceRef("notes/c.md"),
      rationale=@workflow_ledger.Rationale("Queued idea C"),
      recorded_at=ts,
    ),
  )
  let empty_hist = @journal.History::from_committed([])
  let branch = @workflow_ledger.JournalBranchName::default_branch()
  let plan_a = @workflow_ledger.plan_publication(
    project=proj_a,
    workspace=pub_test_workspace(),
    branch~,
    selection=Discoveries([disc_a]),
    discoveries=[(disc_a, [ev_a]), (disc_b, [ev_b]), (disc_c, [ev_c])],
    links=[],
    published_history=empty_hist,
    pending_batches=[],
  )
  let pub_hist = empty_hist.append(plan_a.batches()[0].batch())
  let plan_c = @workflow_ledger.plan_publication(
    project=proj_a,
    workspace=pub_test_workspace(),
    branch~,
    selection=Discoveries([disc_c]),
    discoveries=[(disc_a, [ev_a]), (disc_b, [ev_b]), (disc_c, [ev_c])],
    links=[],
    published_history=pub_hist,
    pending_batches=[],
  )
  let pending_c = [plan_c.batches()[0].batch()]
  // Also append a foreign-clone batch to `pub_hist` and prove recovery ignores it!
  let foreign_disc = @workflow_ledger.DiscoveryId("foreign-idea")
  let foreign_ev = @workflow_ledger.StoredLedgerEvent(
    sequence=1L,
    recorded_at=ts,
    event=DiscoveryRecorded(
      fact_id=@workflow_ledger.FactId("ff-1"),
      project=proj_b,
      discovery_id=foreign_disc,
      title=@workflow_ledger.DiscoveryTitle("Foreign Idea"),
      producer=@workflow_ledger.ProducerRef("pm:bob"),
      source_ref=@workflow_ledger.SourceRef("notes/foreign.md"),
      rationale=@workflow_ledger.Rationale("Authored by Clone B"),
      recorded_at=ts,
    ),
  )
  let foreign_plan = @workflow_ledger.plan_publication(
    project=proj_b,
    workspace=pub_test_workspace(),
    branch~,
    selection=AllEligible,
    discoveries=[(foreign_disc, [foreign_ev])],
    links=[],
    published_history=pub_hist,
    pending_batches=[],
  )
  let pub_hist_with_foreign = pub_hist.append(foreign_plan.batches()[0].batch())

  // Per-stream freshness: A=Published, B=LocalOnly, C=Pending!
  let state_a = @workflow_ledger.compute_stream_publication_state(
    stream_id=@workflow_ledger.published_discovery_stream_id(disc_a),
    journal_configured=true,
    published_history=pub_hist_with_foreign,
    pending_batches=pending_c[:],
    conflicts=[],
    receipts=[],
  )
  let state_b = @workflow_ledger.compute_stream_publication_state(
    stream_id=@workflow_ledger.published_discovery_stream_id(disc_b),
    journal_configured=true,
    published_history=pub_hist_with_foreign,
    pending_batches=pending_c[:],
    conflicts=[],
    receipts=[],
  )
  let state_c = @workflow_ledger.compute_stream_publication_state(
    stream_id=@workflow_ledger.published_discovery_stream_id(disc_c),
    journal_configured=true,
    published_history=pub_hist_with_foreign,
    pending_batches=pending_c[:],
    conflicts=[],
    receipts=[],
  )
  assert_eq(state_a, Published)
  assert_eq(state_b, LocalOnly)
  assert_eq(state_c, Pending)

  // Reconcile with EMPTY existing receipts + local_fact_index -> recovers A (Published)
  // and C (Queued) while NOT synthesizing a receipt for foreign_disc!
  let local_index = @workflow_ledger.build_local_export_mapping_index(
    discoveries=[(disc_a, [ev_a]), (disc_b, [ev_b]), (disc_c, [ev_c])],
    links=[],
  )
  let cid = @app.WireGitCommitId("a".repeat(40))
  let recovered = @workflow_ledger.reconcile_export_receipts(
    [],
    branch~,
    published_commit_id=Some(cid),
    published_history=pub_hist_with_foreign,
    pending_batches=pending_c[:],
    conflicts=[],
    local_fact_index=local_index,
  )
  assert_eq(recovered.length(), 2)
  assert_eq(recovered[0].export_id(), plan_a.batches()[0].export_id())
  assert_true(recovered[0].state() is Published(commit_id=Some(_), ..))
  assert_eq(recovered[0].entries().length(), 1)
  assert_eq(recovered[0].entries()[0].local_fact_id().as_str(), "fa-1")
  assert_eq(recovered[1].export_id(), plan_c.batches()[0].export_id())
  assert_true(recovered[1].state() is Queued)
  assert_eq(recovered[1].entries().length(), 1)
  assert_eq(recovered[1].entries()[0].local_fact_id().as_str(), "fc-1")
}
