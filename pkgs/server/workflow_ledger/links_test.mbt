///|
fn mk_prov(
  producer~ : String = "mission-control-test",
  source~ : String = "github.com",
  source_revision~ : String = "rev-1",
  observed_at~ : Int64 = 1_700_000_000_000L,
  rationale~ : String = "recorded in test",
) -> @workflow_ledger.ObservationProvenance raise {
  @workflow_ledger.ObservationProvenance(
    producer=@workflow_ledger.ProducerRef(producer),
    source=@workflow_ledger.SourceAuthorityId(source),
    source_revision=@workflow_ledger.SourceRevision(source_revision),
    observed_at=@app.UnixMillis(observed_at),
    effective_at=None,
    rationale=@workflow_ledger.Rationale(rationale),
  )
}

///|
fn apply_link_events(
  state : @workflow_ledger.LedgerLinkState,
  events : ReadOnlyArray[@workflow_ledger.LedgerLinkEvent],
) -> @workflow_ledger.LedgerLinkState raise {
  let mut cur = state
  let mut seq = state.last_sequence()
  for ev in events {
    seq += 1L
    cur = cur.apply_checked(
      @workflow_ledger.StoredLinkEvent(
        sequence=seq,
        recorded_at=@app.UnixMillis(1_700_000_000_000L),
        event=ev,
      ),
    )
  }
  cur
}

///|
fn must_decide_links(
  state : @workflow_ledger.LedgerLinkState,
  cmd : @workflow_ledger.LedgerLinkCommand,
) -> (
  @workflow_ledger.LedgerLinkState,
  ReadOnlyArray[@workflow_ledger.LedgerLinkEvent],
) raise {
  match @workflow_ledger.decide_links(state, cmd) {
    Ok(events) => (apply_link_events(state, events), events)
    Err(rej) => fail("unexpected link rejection: \{@debug.to_string(rej)}")
  }
}

///|
test "group 2 link smart constructors enforce domain boundaries and reject dot segments" {
  @expect.expect_all(s => {
    s
    .expect(@workflow_ledger.EffortId("e".repeat(64)).as_str())
    .to_equal("e".repeat(64))
    s
    .expect(@workflow_ledger.WorkItemKey("w".repeat(96)).as_str())
    .to_equal("w".repeat(96))
    s
    .expect(@workflow_ledger.ForgeHost("h".repeat(128)).as_str())
    .to_equal("h".repeat(128))
    s
    .expect(@workflow_ledger.RepositorySlug("acme/search-lib").as_str())
    .to_equal("acme/search-lib")
    s.expect(@workflow_ledger.PullRequestNumber(12).to_int()).to_equal(12)
    s
    .expect(@workflow_ledger.ReleaseTag("v".repeat(128)).as_str())
    .to_equal("v".repeat(128))
    s
    .expect(@workflow_ledger.SourceAuthorityId("s".repeat(128)).as_str())
    .to_equal("s".repeat(128))
    s
    .expect(@workflow_ledger.SourceRevision("r".repeat(128)).as_str())
    .to_equal("r".repeat(128))
    s
    .expect(@workflow_ledger.LinkId("l".repeat(96)).as_str())
    .to_equal("l".repeat(96))
  })
  let bad_cases : Array[Bool] = [
    (Some(@workflow_ledger.EffortId("")) catch { _ => None }) is None,
    (Some(@workflow_ledger.EffortId("e".repeat(65))) catch { _ => None })
    is None,
    (Some(@workflow_ledger.EffortId("epic 1")) catch { _ => None }) is None,
    (Some(@workflow_ledger.WorkItemKey("")) catch { _ => None }) is None,
    (Some(@workflow_ledger.WorkItemKey("w".repeat(97))) catch { _ => None })
    is None,
    (Some(@workflow_ledger.ForgeHost("")) catch { _ => None }) is None,
    (Some(@workflow_ledger.ForgeHost("h".repeat(129))) catch { _ => None })
    is None,
    (Some(@workflow_ledger.ForgeHost("github.com/extra")) catch { _ => None })
    is None,
    (Some(@workflow_ledger.RepositorySlug("search-lib")) catch { _ => None })
    is None,
    (Some(@workflow_ledger.RepositorySlug("../search")) catch { _ => None })
    is None,
    (Some(@workflow_ledger.RepositorySlug("acme/..")) catch { _ => None })
    is None,
    (Some(@workflow_ledger.RepositorySlug("./.")) catch { _ => None }) is None,
    (Some(@workflow_ledger.RepositorySlug("acme/../search")) catch {
      _ => None
    })
    is None,
    (Some(@workflow_ledger.PullRequestNumber(0)) catch { _ => None }) is None,
    (Some(@workflow_ledger.PullRequestNumber(-5)) catch { _ => None }) is None,
    (Some(@workflow_ledger.ReleaseTag("")) catch { _ => None }) is None,
    (Some(@workflow_ledger.ReleaseTag("v".repeat(129))) catch { _ => None })
    is None,
    (Some(@workflow_ledger.SourceAuthorityId("")) catch { _ => None }) is None,
    (Some(@workflow_ledger.SourceAuthorityId("s".repeat(129))) catch {
      _ => None
    })
    is None,
    (Some(@workflow_ledger.SourceRevision("")) catch { _ => None }) is None,
    (Some(@workflow_ledger.SourceRevision("r".repeat(129))) catch { _ => None })
    is None,
    (Some(@workflow_ledger.LinkId("")) catch { _ => None }) is None,
    (Some(@workflow_ledger.LinkId("l".repeat(97))) catch { _ => None }) is None,
  ]
  @expect.expect(bad_cases.iter().all(x => x)).to_be_true()
}

///|
test "shared campaign across overlapping groups counts distinct PRs across two repos and preserves history on removal" {
  let proj = @app.ProjectId("urn:mc:proj:search-11223344")
  let mut state = @workflow_ledger.LedgerLinkState::initial(proj)
  let prov = mk_prov()
  let push_id = @workflow_ledger.EffortId("push-q3")
  let spree_id = @workflow_ledger.EffortId("spree-mobile")
  let epic = @workflow_ledger.LedgerEntityRef::Effort(
    project=proj,
    effort_id=@workflow_ledger.EffortId("epic-search"),
    kind=@workflow_ledger.EffortKind::Epic,
  )
  let sprint = @workflow_ledger.LedgerEntityRef::Effort(
    project=proj,
    effort_id=@workflow_ledger.EffortId("sprint-14"),
    kind=@workflow_ledger.EffortKind::Sprint,
  )
  let spree = @workflow_ledger.LedgerEntityRef::Effort(
    project=proj,
    effort_id=spree_id,
    kind=@workflow_ledger.EffortKind::Spree,
  )
  let push = @workflow_ledger.LedgerEntityRef::Effort(
    project=proj,
    effort_id=push_id,
    kind=@workflow_ledger.EffortKind::FeaturePush,
  )
  let campaign = @workflow_ledger.LedgerEntityRef::Effort(
    project=proj,
    effort_id=@workflow_ledger.EffortId("camp-offline"),
    kind=@workflow_ledger.EffortKind::Campaign,
  )
  let run_a = @workflow_ledger.LedgerEntityRef::LiveRun(
    project=proj,
    run_id=@app.LiveRunId("run-1"),
  )
  let run_b = @workflow_ledger.LedgerEntityRef::LiveRun(
    project=proj,
    run_id=@app.LiveRunId("run-2"),
  )
  // Two PR #12s in two distinct repositories.
  let pr_lib_ref = @workflow_ledger.PullRequestRef(
    project=proj,
    forge=@workflow_ledger.ForgeHost("github.com"),
    repository=@workflow_ledger.RepositorySlug("acme/search-lib"),
    number=@workflow_ledger.PullRequestNumber(12),
  )
  let pr_cli_ref = @workflow_ledger.PullRequestRef(
    project=proj,
    forge=@workflow_ledger.ForgeHost("github.com"),
    repository=@workflow_ledger.RepositorySlug("acme/search-cli"),
    number=@workflow_ledger.PullRequestNumber(12),
  )

  let efforts = [
    ("f-e1", "epic-search", @workflow_ledger.EffortKind::Epic, "Search Epic"),
    ("f-e2", "sprint-14", @workflow_ledger.EffortKind::Sprint, "Sprint 14"),
    ("f-e3", "spree-mobile", @workflow_ledger.EffortKind::Spree, "Mobile Spree"),
    (
      "f-e4",
      "push-q3",
      @workflow_ledger.EffortKind::FeaturePush,
      "Q3 Feature Push",
    ),
    (
      "f-e5",
      "camp-offline",
      @workflow_ledger.EffortKind::Campaign,
      "Offline Search Campaign",
    ),
  ]
  for entry in efforts {
    let (fid, eid, kind, title) = entry
    let (next, _) = must_decide_links(
      state,
      RegisterEffort(
        fact_id=@workflow_ledger.FactId(fid),
        project=proj,
        effort_id=@workflow_ledger.EffortId(eid),
        kind~,
        title=@workflow_ledger.DiscoveryTitle(title),
        provenance=prov,
      ),
    )
    state = next
  }

  let link_cmds : Array[@workflow_ledger.LedgerLinkCommand] = [
    AddLink(
      fact_id=@workflow_ledger.FactId("f-l1"),
      link_id=@workflow_ledger.LinkId("l-camp-sprint"),
      from_ref=campaign,
      to_ref=sprint,
      relation=ContributesTo,
      provenance=prov,
    ),
    AddLink(
      fact_id=@workflow_ledger.FactId("f-l2"),
      link_id=@workflow_ledger.LinkId("l-camp-epic"),
      from_ref=campaign,
      to_ref=epic,
      relation=ContributesTo,
      provenance=prov,
    ),
    AddLink(
      fact_id=@workflow_ledger.FactId("f-l3"),
      link_id=@workflow_ledger.LinkId("l-camp-spree"),
      from_ref=campaign,
      to_ref=spree,
      relation=ContributesTo,
      provenance=prov,
    ),
    AddLink(
      fact_id=@workflow_ledger.FactId("f-l4"),
      link_id=@workflow_ledger.LinkId("l-sprint-push"),
      from_ref=sprint,
      to_ref=push,
      relation=ContributesTo,
      provenance=prov,
    ),
    AddLink(
      fact_id=@workflow_ledger.FactId("f-l5"),
      link_id=@workflow_ledger.LinkId("l-epic-push"),
      from_ref=epic,
      to_ref=push,
      relation=ContributesTo,
      provenance=prov,
    ),
    AddLink(
      fact_id=@workflow_ledger.FactId("f-l6"),
      link_id=@workflow_ledger.LinkId("l-run1-camp"),
      from_ref=run_a,
      to_ref=campaign,
      relation=ExecutesFor,
      provenance=prov,
    ),
    AddLink(
      fact_id=@workflow_ledger.FactId("f-l7"),
      link_id=@workflow_ledger.LinkId("l-run2-camp"),
      from_ref=run_b,
      to_ref=campaign,
      relation=ExecutesFor,
      provenance=prov,
    ),
    AddLink(
      fact_id=@workflow_ledger.FactId("f-l8"),
      link_id=@workflow_ledger.LinkId("l-pr-lib"),
      from_ref=run_a,
      to_ref=pr_lib_ref.to_entity_ref(),
      relation=ProducesArtifact,
      provenance=prov,
    ),
    AddLink(
      fact_id=@workflow_ledger.FactId("f-l9"),
      link_id=@workflow_ledger.LinkId("l-pr-cli"),
      from_ref=run_b,
      to_ref=pr_cli_ref.to_entity_ref(),
      relation=ProducesArtifact,
      provenance=prov,
    ),
  ]
  for cmd in link_cmds {
    let (next, _) = must_decide_links(state, cmd)
    state = next
  }

  // Duplicate link is a no-op emitting 0 events.
  let (state_dup, dup_events) = must_decide_links(
    state,
    AddLink(
      fact_id=@workflow_ledger.FactId("f-l9-dup"),
      link_id=@workflow_ledger.LinkId("l-pr-cli-dup"),
      from_ref=run_b,
      to_ref=pr_cli_ref.to_entity_ref(),
      relation=ProducesArtifact,
      provenance=prov,
    ),
  )
  state = state_dup

  // Duplicate merge observations count once.
  let (state_m1, m1_events) = must_decide_links(
    state,
    RecordObservation(
      fact_id=@workflow_ledger.FactId("f-m1"),
      observation=PullRequestStateObserved(
        pr=pr_lib_ref,
        state=Merged,
        authoritative=true,
      ),
      provenance=prov,
    ),
  )
  let (state_m1_dup, m1_dup_events) = must_decide_links(
    state_m1,
    RecordObservation(
      fact_id=@workflow_ledger.FactId("f-m1-dup"),
      observation=PullRequestStateObserved(
        pr=pr_lib_ref,
        state=Merged,
        authoritative=true,
      ),
      provenance=prov,
    ),
  )
  state = state_m1_dup

  // Duplicate fact_id for a new distinct fact is refused.
  let dup_fact_res = @workflow_ledger.decide_links(
    state,
    RecordObservation(
      fact_id=@workflow_ledger.FactId("f-m1"),
      observation=PullRequestStateObserved(
        pr=pr_cli_ref,
        state=Open,
        authoritative=true,
      ),
      provenance=prov,
    ),
  )

  @expect.expect_all(s => {
    s.expect(dup_events.length()).to_equal(0)
    s.expect(m1_events.length()).to_equal(1)
    s.expect(m1_dup_events.length()).to_equal(0)
    s.expect(dup_fact_res is Err(DuplicateFactId(..))).to_be_true()
    s.expect(state.distinct_runs_for_effort(push_id).length()).to_equal(2)
    s
    .expect(state.distinct_pull_requests_for_effort(push_id).length())
    .to_equal(2)
    s.expect(state.distinct_merged_prs_for_effort(push_id).length()).to_equal(1)
    s.expect(state.groups_for_entity(campaign).length()).to_equal(4)
  })

  // Remove the campaign -> spree link; history preserves both creation and removal.
  let (state_removed, _) = must_decide_links(
    state,
    RemoveLink(
      fact_id=@workflow_ledger.FactId("f-rm1"),
      link_id=@workflow_ledger.LinkId("l-camp-spree"),
      provenance=prov,
    ),
  )
  let removed_record = state_removed
    .links()
    .iter()
    .find_first(l => l.link_id().as_str() == "l-camp-spree")
  @expect.expect_all(s => {
    s
    .expect(state_removed.distinct_pull_requests_for_effort(spree_id).length())
    .to_equal(0)
    s.expect(state_removed.groups_for_entity(campaign).length()).to_equal(3)
    s.expect(removed_record is Some(_)).to_be_true()
    s
    .expect(
      match removed_record {
        Some(r) => r.lifecycle() is Removed(..)
        None => false
      },
    )
    .to_be_true()
  })
}

///|
test "cross-project boundaries are refused across links and RunOutcomeObserved" {
  let proj_a = @app.ProjectId("urn:mc:proj:alpha-11223344")
  let proj_b = @app.ProjectId("urn:mc:proj:beta-55667788")
  let state = @workflow_ledger.LedgerLinkState::initial(proj_a)
  let prov = mk_prov()
  let link_res = @workflow_ledger.decide_links(
    state,
    AddLink(
      fact_id=@workflow_ledger.FactId("f-x"),
      link_id=@workflow_ledger.LinkId("l-x"),
      from_ref=WorkItem(
        project=proj_a,
        work_item_id=@workflow_ledger.WorkItemKey("w-1"),
      ),
      to_ref=WorkItem(
        project=proj_b,
        work_item_id=@workflow_ledger.WorkItemKey("w-2"),
      ),
      relation=ContributesTo,
      provenance=prov,
    ),
  )
  let run_obs_res = @workflow_ledger.decide_links(
    state,
    RecordObservation(
      fact_id=@workflow_ledger.FactId("f-rx"),
      observation=RunOutcomeObserved(
        run=@workflow_ledger.LiveRunRef(
          project=proj_b,
          run_id=@app.LiveRunId("run-foreign"),
        ),
        outcome=Succeeded,
      ),
      provenance=prov,
    ),
  )
  @expect.expect_all(s => {
    s
    .expect(
      match link_res {
        Err(CrossProjectBoundary(expected_project~, actual_project~)) =>
          expected_project == proj_a && actual_project == proj_b
        _ => false
      },
    )
    .to_be_true()
    s
    .expect(
      match run_obs_res {
        Err(CrossProjectBoundary(expected_project~, actual_project~)) =>
          expected_project == proj_a && actual_project == proj_b
        _ => false
      },
    )
    .to_be_true()
  })
}

///|
test "retracted authoritative PR state, superseded facts, updated releases, and boundary-safe dispute gate checks" {
  let proj = @app.ProjectId("urn:mc:proj:search-11223344")
  let state0 = @workflow_ledger.LedgerLinkState::initial(proj)
  let prov_forge1 = mk_prov(
    source="github.com",
    source_revision="rev-1",
    producer="forge-sync",
  )
  let prov_forge2 = mk_prov(
    source="github.com",
    source_revision="rev-2",
    producer="forge-sync",
  )
  let prov_agent = mk_prov(
    source="agent-note",
    source_revision="rev-1",
    producer="agent-a",
  )
  let pr_lib = @workflow_ledger.PullRequestRef(
    project=proj,
    forge=@workflow_ledger.ForgeHost("github.com"),
    repository=@workflow_ledger.RepositorySlug("acme/search-lib"),
    number=@workflow_ledger.PullRequestNumber(12),
  )
  let release_v14 = @workflow_ledger.ReleaseRef(
    project=proj,
    forge=@workflow_ledger.ForgeHost("github.com"),
    repository=@workflow_ledger.RepositorySlug("acme/search-cli"),
    tag=@workflow_ledger.ReleaseTag("v1.4.0"),
  )
  let rev3 = @workflow_ledger.DiscoveryRevisionRef(
    project=proj,
    discovery_id=@workflow_ledger.DiscoveryId("offline-search"),
    revision=@workflow_ledger.RevisionNumber(3),
  )

  // Publish release first without delivered_revision, then enrich with Some(rev3).
  let (s1, _) = must_decide_links(
    state0,
    RecordObservation(
      fact_id=@workflow_ledger.FactId("f-rel-0"),
      observation=ReleasePublished(release=release_v14, delivered_revision=None),
      provenance=prov_forge1,
    ),
  )
  let (s1b, _) = must_decide_links(
    s1,
    RecordObservation(
      fact_id=@workflow_ledger.FactId("f-rel-1"),
      observation=ReleasePublished(
        release=release_v14,
        delivered_revision=Some(rev3),
      ),
      provenance=prov_forge2,
    ),
  )
  let (s2, _) = must_decide_links(
    s1b,
    RecordObservation(
      fact_id=@workflow_ledger.FactId("f-fb"),
      observation=ReleaseFeedbackRecorded(
        release=release_v14,
        origin_discovery=@workflow_ledger.DiscoveryId("offline-search"),
        origin_revision=@workflow_ledger.RevisionNumber(3),
        followup_discovery=@workflow_ledger.DiscoveryId("battery-indexing"),
        summary=@workflow_ledger.Rationale(
          "Users report battery drain after v1.4.0 rollout",
        ),
      ),
      provenance=prov_agent,
    ),
  )
  // Authoritative Open -> mistaken authoritative Merged -> Retract(mistaken Merged) -> non-authoritative claim Merged!
  let (s3, _) = must_decide_links(
    s2,
    RecordObservation(
      fact_id=@workflow_ledger.FactId("obs-1000-0"),
      observation=PullRequestStateObserved(
        pr=pr_lib,
        state=Open,
        authoritative=true,
      ),
      provenance=prov_forge1,
    ),
  )
  let (s4, _) = must_decide_links(
    s3,
    RecordObservation(
      fact_id=@workflow_ledger.FactId("obs-1000-bad"),
      observation=PullRequestStateObserved(
        pr=pr_lib,
        state=Merged,
        authoritative=true,
      ),
      provenance=prov_forge2,
    ),
  )
  let (s5, _) = must_decide_links(
    s4,
    CorrectFact(
      fact_id=@workflow_ledger.FactId("corr-retract-bad"),
      corrects_fact=@workflow_ledger.FactId("obs-1000-bad"),
      resolution=Retracted,
      provenance=prov_forge2,
    ),
  )
  let (s6, _) = must_decide_links(
    s5,
    RecordObservation(
      fact_id=@workflow_ledger.FactId("obs-1000-1"),
      observation=PullRequestStateObserved(
        pr=pr_lib,
        state=Merged,
        authoritative=false,
      ),
      provenance=prov_agent,
    ),
  )
  // Explicit Disputed correction against obs-1000-1 with its own correction fact_id.
  let (state, _) = must_decide_links(
    s6,
    CorrectFact(
      fact_id=@workflow_ledger.FactId("corr-dispute-1"),
      corrects_fact=@workflow_ledger.FactId("obs-1000-1"),
      resolution=Disputed(
        authoritative_fact=Some(@workflow_ledger.FactId("obs-1000-0")),
      ),
      provenance=prov_forge2,
    ),
  )

  let releases = state.release_outcomes()
  let discrepancies = state.discrepancies()
  @expect.expect_all(s => {
    // Release keeps Unknown outcome, updated delivered_revision=Some(rev3), and feedback.
    s.expect(releases.length()).to_equal(1)
    s.expect(releases[0].delivered_revision()).to_equal(Some(rev3))
    s
    .expect(releases[0].outcome())
    .to_equal(@workflow_ledger.GoalOutcomeStatus::Unknown)
    s.expect(releases[0].feedback_discoveries().length()).to_equal(1)
    // Retracted mistaken Merged did NOT mask the conflicting claim; PR stays NOT merged!
    s.expect(state.is_pull_request_merged_undisputed(pr_lib)).to_be_false()
    s.expect(discrepancies.length()).to_equal(1)
    s.expect(discrepancies[0].can_authorize_gate()).to_be_false()
    // Boundary-aware dispute matching:
    // - exact claim fact, fact:<id>, URI path, dispute correction fact_id, and disputed PR display ALL match!
    s
    .expect(
      state.references_disputed_fact(@workflow_ledger.EvidenceRef("obs-1000-1")),
    )
    .to_equal(Some(@workflow_ledger.FactId("obs-1000-1")))
    s
    .expect(
      state.references_disputed_fact(
        @workflow_ledger.EvidenceRef("fact:obs-1000-1"),
      ),
    )
    .to_equal(Some(@workflow_ledger.FactId("obs-1000-1")))
    s
    .expect(
      state.references_disputed_fact(
        @workflow_ledger.EvidenceRef("ledger://fact/obs-1000-1"),
      ),
    )
    .to_equal(Some(@workflow_ledger.FactId("obs-1000-1")))
    s
    .expect(
      state.references_disputed_fact(
        @workflow_ledger.EvidenceRef("corr-dispute-1"),
      ),
    )
    .to_equal(Some(@workflow_ledger.FactId("corr-dispute-1")))
    s
    .expect(
      state.references_disputed_fact(
        @workflow_ledger.EvidenceRef("pr:github.com/acme/search-lib#12"),
      ),
    )
    .to_equal(Some(@workflow_ledger.FactId("obs-1000-1")))
    // - unrelated obs-1000-10 and gate:ready:obs-1000-10 do NOT falsely match obs-1000-1!
    s
    .expect(
      state.references_disputed_fact(
        @workflow_ledger.EvidenceRef("obs-1000-10"),
      ),
    )
    .to_equal(None)
    s
    .expect(
      state.references_disputed_fact(
        @workflow_ledger.EvidenceRef("gate:ready:obs-1000-10"),
      ),
    )
    .to_equal(None)
    s
    .expect(
      state.references_disputed_fact(@workflow_ledger.EvidenceRef("obs-1000-0")),
    )
    .to_equal(None)
  })

  // Also verify authoritative Merged followed by newer authoritative Open => NOT merged!
  let (s_m, _) = must_decide_links(
    state0,
    RecordObservation(
      fact_id=@workflow_ledger.FactId("f-m"),
      observation=PullRequestStateObserved(
        pr=pr_lib,
        state=Merged,
        authoritative=true,
      ),
      provenance=prov_forge1,
    ),
  )
  let (s_reopen, _) = must_decide_links(
    s_m,
    RecordObservation(
      fact_id=@workflow_ledger.FactId("f-reopen"),
      observation=PullRequestStateObserved(
        pr=pr_lib,
        state=Open,
        authoritative=true,
      ),
      provenance=prov_forge2,
    ),
  )
  // And Superseding a Merged observation clears merged status too.
  let (s_sup, _) = must_decide_links(
    s_m,
    CorrectFact(
      fact_id=@workflow_ledger.FactId("f-sup"),
      corrects_fact=@workflow_ledger.FactId("f-m"),
      resolution=Superseded,
      provenance=prov_forge2,
    ),
  )
  @expect.expect_all(s => {
    s.expect(s_m.is_pull_request_merged_undisputed(pr_lib)).to_be_true()
    s.expect(s_reopen.is_pull_request_merged_undisputed(pr_lib)).to_be_false()
    s.expect(s_sup.is_pull_request_merged_undisputed(pr_lib)).to_be_false()
  })
}

///|
test "link event codec round-trips every variant with zero kind or type keys and rejects event_type mismatch" {
  let proj = @app.ProjectId("urn:mc:proj:search-11223344")
  let prov = mk_prov()
  let eff = @workflow_ledger.LedgerEntityRef::Effort(
    project=proj,
    effort_id=@workflow_ledger.EffortId("camp-1"),
    kind=@workflow_ledger.EffortKind::Campaign,
  )
  let pr = @workflow_ledger.PullRequestRef(
    project=proj,
    forge=@workflow_ledger.ForgeHost("github.com"),
    repository=@workflow_ledger.RepositorySlug("acme/search-lib"),
    number=@workflow_ledger.PullRequestNumber(12),
  )
  let run_ref = @workflow_ledger.LiveRunRef(
    project=proj,
    run_id=@app.LiveRunId("run-1"),
  )
  let events : Array[@workflow_ledger.LedgerLinkEvent] = [
    EffortRegistered(
      fact_id=@workflow_ledger.FactId("f-1"),
      project=proj,
      effort_id=@workflow_ledger.EffortId("camp-1"),
      kind=Campaign,
      title=@workflow_ledger.DiscoveryTitle("Search"),
      provenance=prov,
    ),
    LinkAdded(
      fact_id=@workflow_ledger.FactId("f-2"),
      link_id=@workflow_ledger.LinkId("l-1"),
      from_ref=eff,
      to_ref=pr.to_entity_ref(),
      relation=ProducesArtifact,
      provenance=prov,
    ),
    LinkRemoved(
      fact_id=@workflow_ledger.FactId("f-3"),
      link_id=@workflow_ledger.LinkId("l-1"),
      provenance=prov,
    ),
    ObservationRecorded(
      fact_id=@workflow_ledger.FactId("f-4"),
      observation=PullRequestStateObserved(
        pr~,
        state=Merged,
        authoritative=true,
      ),
      provenance=prov,
    ),
    ObservationRecorded(
      fact_id=@workflow_ledger.FactId("f-4b"),
      observation=RunOutcomeObserved(run=run_ref, outcome=Succeeded),
      provenance=prov,
    ),
    FactCorrected(
      fact_id=@workflow_ledger.FactId("f-5"),
      corrects_fact=@workflow_ledger.FactId("f-4"),
      resolution=Disputed(
        authoritative_fact=Some(@workflow_ledger.FactId("f-forge")),
      ),
      provenance=prov,
    ),
  ]
  let eventing_codec = @workflow_ledger.links_event_codec()
  for ev in events {
    let encoded = @workflow_ledger.encode_link_event_json(ev)
    let decoded = @workflow_ledger.decode_link_event_json(encoded)
    let text = encoded.stringify()
    let enc_ev = eventing_codec.encode(ev)
    let dec_ev = eventing_codec.decode(enc_ev.event_type(), enc_ev.payload())
    @expect.expect_all(s => {
      s.expect(decoded).to_equal(ev)
      s.expect(dec_ev).to_equal(ev)
      s.expect(text.contains("\"kind\"")).to_be_false()
      s.expect(text.contains("\"type\"")).to_be_false()
    })
  }
  // Mismatched event_type and non-JSON payload MUST fail closed in links_event_codec!
  let enc0 = eventing_codec.encode(events[0])
  let wrong_type = @eventing.EventType("workflow_ledger.link_removed.v1")
  let bad_tag = Some(eventing_codec.decode(wrong_type, enc0.payload())) catch {
    _ => None
  }
  let bad_payload = Some(
    eventing_codec.decode(
      enc0.event_type(),
      @eventing.Payload::Binary(
        b"raw",
        content_type=@eventing.ContentType("application/octet-stream"),
      ),
    ),
  ) catch {
    @eventing.CodecError::PayloadMismatch(..) => None
    _ => Some(events[0])
  }
  @expect.expect_all(s => {
    s.expect(bad_tag is None).to_be_true()
    s.expect(bad_payload is None).to_be_true()
  })
}

///|
test "observation state cycle with reused local source_revision is preserved while immediate duplicates suppress" {
  let proj = @app.ProjectId("urn:mc:proj:search-11223344")
  let state0 = @workflow_ledger.LedgerLinkState::initial(proj)
  let prov_local = mk_prov(source="github.com", source_revision="local")
  let pr = @workflow_ledger.PullRequestRef(
    project=proj,
    forge=@workflow_ledger.ForgeHost("github.com"),
    repository=@workflow_ledger.RepositorySlug("acme/search-lib"),
    number=@workflow_ledger.PullRequestNumber(12),
  )
  // Open -> ClosedUnmerged -> Open (reopened) -> Merged -> Merged (dup) -> ClosedUnmerged -> Merged
  let (s1, e1) = must_decide_links(
    state0,
    RecordObservation(
      fact_id=@workflow_ledger.FactId("obs-open-1"),
      observation=PullRequestStateObserved(pr~, state=Open, authoritative=true),
      provenance=prov_local,
    ),
  )
  let (s2, e2) = must_decide_links(
    s1,
    RecordObservation(
      fact_id=@workflow_ledger.FactId("obs-closed-1"),
      observation=PullRequestStateObserved(
        pr~,
        state=ClosedUnmerged,
        authoritative=true,
      ),
      provenance=prov_local,
    ),
  )
  let (s3, e3) = must_decide_links(
    s2,
    RecordObservation(
      fact_id=@workflow_ledger.FactId("obs-open-2"),
      observation=PullRequestStateObserved(pr~, state=Open, authoritative=true),
      provenance=prov_local,
    ),
  )
  // Immediate retry of Open with same source_revision="local" IS suppressed.
  let (s3_dup, e3_dup) = must_decide_links(
    s3,
    RecordObservation(
      fact_id=@workflow_ledger.FactId("obs-open-2-dup"),
      observation=PullRequestStateObserved(pr~, state=Open, authoritative=true),
      provenance=prov_local,
    ),
  )
  // Claim ClosedUnmerged against reopened Open MUST conflict (proving s3 is Open, not ClosedUnmerged!).
  let (s4, _) = must_decide_links(
    s3_dup,
    RecordObservation(
      fact_id=@workflow_ledger.FactId("obs-claim-closed"),
      observation=PullRequestStateObserved(
        pr~,
        state=ClosedUnmerged,
        authoritative=false,
      ),
      provenance=mk_prov(source="agent-note", source_revision="local"),
    ),
  )
  @expect.expect_all(s => {
    s.expect(e1.length()).to_equal(1)
    s.expect(e2.length()).to_equal(1)
    s.expect(e3.length()).to_equal(1)
    s.expect(e3_dup.length()).to_equal(0)
    s.expect(s4.discrepancies().length()).to_equal(1)
  })
}

///|
test "retracting or superseding a LinkAdded fact excludes it from active counts while retaining history" {
  let proj = @app.ProjectId("urn:mc:proj:search-11223344")
  let state0 = @workflow_ledger.LedgerLinkState::initial(proj)
  let prov = mk_prov()
  let eff_id = @workflow_ledger.EffortId("camp-offline")
  let eff_ref = @workflow_ledger.LedgerEntityRef::Effort(
    project=proj,
    effort_id=eff_id,
    kind=Campaign,
  )
  let wi_ref = @workflow_ledger.LedgerEntityRef::WorkItem(
    project=proj,
    work_item_id=@workflow_ledger.WorkItemKey("moonbase-1yb.2"),
  )
  let (s1, _) = must_decide_links(
    state0,
    RegisterEffort(
      fact_id=@workflow_ledger.FactId("f-eff"),
      project=proj,
      effort_id=eff_id,
      kind=Campaign,
      title=@workflow_ledger.DiscoveryTitle("Offline Search Campaign"),
      provenance=prov,
    ),
  )
  let (s2, _) = must_decide_links(
    s1,
    AddLink(
      fact_id=@workflow_ledger.FactId("f-link-1"),
      link_id=@workflow_ledger.LinkId("l-wi-camp"),
      from_ref=wi_ref,
      to_ref=eff_ref,
      relation=ContributesTo,
      provenance=prov,
    ),
  )
  let (s3, _) = must_decide_links(
    s2,
    CorrectFact(
      fact_id=@workflow_ledger.FactId("f-retract-link"),
      corrects_fact=@workflow_ledger.FactId("f-link-1"),
      resolution=Retracted,
      provenance=prov,
    ),
  )
  @expect.expect_all(s => {
    s.expect(s2.distinct_work_items_for_effort(eff_id).length()).to_equal(1)
    s.expect(s3.active_links().length()).to_equal(0)
    s.expect(s3.distinct_work_items_for_effort(eff_id).length()).to_equal(0)
    s.expect(s3.groups_for_entity(wi_ref).length()).to_equal(0)
    // Original LinkAdded record remains in full history.
    s.expect(s3.links().length()).to_equal(1)
  })
}

///|
test "retracting a correction restores the earlier observation and clears retracted disputes" {
  let proj = @app.ProjectId("urn:mc:proj:search-11223344")
  let state0 = @workflow_ledger.LedgerLinkState::initial(proj)
  let prov = mk_prov()
  let pr = @workflow_ledger.PullRequestRef(
    project=proj,
    forge=@workflow_ledger.ForgeHost("github.com"),
    repository=@workflow_ledger.RepositorySlug("acme/search-lib"),
    number=@workflow_ledger.PullRequestNumber(12),
  )
  // 1) Observation A (Merged) -> Retracted by B -> B retracted by C => A is active & merged again!
  let (s1, _) = must_decide_links(
    state0,
    RecordObservation(
      fact_id=@workflow_ledger.FactId("obs-a"),
      observation=PullRequestStateObserved(
        pr~,
        state=Merged,
        authoritative=true,
      ),
      provenance=prov,
    ),
  )
  let (s2, _) = must_decide_links(
    s1,
    CorrectFact(
      fact_id=@workflow_ledger.FactId("corr-b"),
      corrects_fact=@workflow_ledger.FactId("obs-a"),
      resolution=Retracted,
      provenance=prov,
    ),
  )
  let (s3, _) = must_decide_links(
    s2,
    CorrectFact(
      fact_id=@workflow_ledger.FactId("corr-c"),
      corrects_fact=@workflow_ledger.FactId("corr-b"),
      resolution=Retracted,
      provenance=prov,
    ),
  )
  // 2) Dispute D on obs-a -> Retracted by E => discrepancy cleared & gate evidence allowed for obs-a!
  let (s4, _) = must_decide_links(
    s3,
    CorrectFact(
      fact_id=@workflow_ledger.FactId("corr-d"),
      corrects_fact=@workflow_ledger.FactId("obs-a"),
      resolution=Disputed(authoritative_fact=None),
      provenance=prov,
    ),
  )
  let (s5, _) = must_decide_links(
    s4,
    CorrectFact(
      fact_id=@workflow_ledger.FactId("corr-e"),
      corrects_fact=@workflow_ledger.FactId("corr-d"),
      resolution=Retracted,
      provenance=prov,
    ),
  )
  let ev_a = @workflow_ledger.EvidenceRef("obs-a")
  let ev_b = @workflow_ledger.EvidenceRef("corr-b")
  @expect.expect_all(s => {
    s.expect(s2.is_pull_request_merged_undisputed(pr)).to_be_false()
    s.expect(s3.is_pull_request_merged_undisputed(pr)).to_be_true()
    s.expect(s3.references_disputed_fact(ev_a)).to_equal(None)
    s
    .expect(s3.references_disputed_fact(ev_b))
    .to_equal(Some(@workflow_ledger.FactId("corr-b")))
    s.expect(s4.discrepancies().length()).to_equal(1)
    s
    .expect(s4.references_disputed_fact(ev_a))
    .to_equal(Some(@workflow_ledger.FactId("obs-a")))
    s.expect(s5.discrepancies().length()).to_equal(0)
    s.expect(s5.references_disputed_fact(ev_a)).to_equal(None)
    s.expect(s5.is_pull_request_merged_undisputed(pr)).to_be_true()
  })
}
