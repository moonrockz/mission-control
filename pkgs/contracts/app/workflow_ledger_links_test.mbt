// Smart-constructor boundary tests and JSON codec round-trip tests for Group 2
// workflow ledger wire contracts (`pkgs/contracts/app/workflow_ledger_links.mbt`).

///|
test "workflow ledger link wire smart constructors enforce exact boundaries and reject dot segments" {
  // Valid boundaries (min & max lengths)
  assert_eq(@app.WireEffortId("a").to_string(), "a")
  assert_eq(@app.WireEffortId("a".repeat(64)).to_string(), "a".repeat(64))
  assert_eq(@app.WireWorkItemKey("w").to_string(), "w")
  assert_eq(@app.WireWorkItemKey("w".repeat(96)).to_string(), "w".repeat(96))
  assert_eq(@app.WireForgeHost("a").to_string(), "a")
  assert_eq(@app.WireForgeHost("a".repeat(128)).to_string(), "a".repeat(128))
  assert_eq(
    @app.WireRepositorySlug("acme/search-lib").to_string(),
    "acme/search-lib",
  )
  assert_eq(@app.WirePullRequestNumber(1).to_int(), 1)
  assert_eq(@app.WireReleaseTag("v1.0.0").to_string(), "v1.0.0")
  assert_eq(@app.WireReleaseTag("v".repeat(128)).to_string(), "v".repeat(128))
  assert_eq(@app.WireSourceAuthorityId("g").to_string(), "g")
  assert_eq(
    @app.WireSourceAuthorityId("g".repeat(128)).to_string(),
    "g".repeat(128),
  )
  assert_eq(@app.WireSourceRevision("r").to_string(), "r")
  assert_eq(
    @app.WireSourceRevision("r".repeat(128)).to_string(),
    "r".repeat(128),
  )
  assert_eq(@app.WireLinkId("l").to_string(), "l")
  assert_eq(@app.WireLinkId("l".repeat(96)).to_string(), "l".repeat(96))

  // Reject empty, over-length, and dot-segment repository slugs
  let bad_effort_empty = Some(@app.WireEffortId("")) catch { _ => None }
  let bad_effort_long = Some(@app.WireEffortId("a".repeat(65))) catch {
    _ => None
  }
  let bad_wi_empty = Some(@app.WireWorkItemKey("")) catch { _ => None }
  let bad_wi_long = Some(@app.WireWorkItemKey("w".repeat(97))) catch {
    _ => None
  }
  let bad_host_empty = Some(@app.WireForgeHost("")) catch { _ => None }
  let bad_host_long = Some(@app.WireForgeHost("a".repeat(129))) catch {
    _ => None
  }
  let bad_repo_parent = Some(@app.WireRepositorySlug("../search")) catch {
    _ => None
  }
  let bad_repo_child = Some(@app.WireRepositorySlug("acme/..")) catch {
    _ => None
  }
  let bad_repo_dots = Some(@app.WireRepositorySlug("./.")) catch { _ => None }
  let bad_pr_zero = Some(@app.WirePullRequestNumber(0)) catch { _ => None }
  let bad_tag_empty = Some(@app.WireReleaseTag("")) catch { _ => None }
  let bad_tag_long = Some(@app.WireReleaseTag("v".repeat(129))) catch {
    _ => None
  }
  let bad_src_empty = Some(@app.WireSourceAuthorityId("")) catch { _ => None }
  let bad_rev_empty = Some(@app.WireSourceRevision("")) catch { _ => None }
  let bad_link_empty = Some(@app.WireLinkId("")) catch { _ => None }
  let bad_link_long = Some(@app.WireLinkId("l".repeat(97))) catch { _ => None }
  assert_true(bad_effort_empty is None)
  assert_true(bad_effort_long is None)
  assert_true(bad_wi_empty is None)
  assert_true(bad_wi_long is None)
  assert_true(bad_host_empty is None)
  assert_true(bad_host_long is None)
  assert_true(bad_repo_parent is None)
  assert_true(bad_repo_child is None)
  assert_true(bad_repo_dots is None)
  assert_true(bad_pr_zero is None)
  assert_true(bad_tag_empty is None)
  assert_true(bad_tag_long is None)
  assert_true(bad_src_empty is None)
  assert_true(bad_rev_empty is None)
  assert_true(bad_link_empty is None)
  assert_true(bad_link_long is None)
}

///|
test "WireLedgerLinksView round-trips through JSON and discrepancy rejects can_authorize_gate=true" {
  let proj = @app.ProjectId("urn:mc:proj:search-11223344")
  let ts = @app.UnixMillis(1_765_700_000_000L)
  let prov : @app.WireObservationProvenance = {
    producer: @app.WireProducerRef("forge:github"),
    source: @app.WireSourceAuthorityId("github.com"),
    source_revision: @app.WireSourceRevision("rev-1"),
    observed_at: ts,
    effective_at: Some(ts),
    rationale: @app.WireRationale("Verified forge state"),
  }
  let pr_ref : @app.WirePullRequestRef = {
    project: proj,
    forge: @app.WireForgeHost("github.com"),
    repository: @app.WireRepositorySlug("acme/search-lib"),
    number: @app.WirePullRequestNumber(12),
  }
  let rel_ref : @app.WireReleaseRef = {
    project: proj,
    forge: @app.WireForgeHost("github.com"),
    repository: @app.WireRepositorySlug("acme/search-cli"),
    tag: @app.WireReleaseTag("v1.4.0"),
  }
  let rev_ref : @app.WireDiscoveryRevisionRef = {
    project: proj,
    discovery_id: @app.WireDiscoveryId("offline-search"),
    revision: @app.WireRevisionNumber(3),
  }
  let run_ref : @app.WireLiveRunRef = {
    project: proj,
    run_id: @app.LiveRunId("run-1"),
  }
  let view : @app.WireLedgerLinksView = {
    project: proj,
    efforts: [
      {
        fact_id: @app.WireFactId("f-eff-1"),
        project: proj,
        effort_id: @app.WireEffortId("camp-offline"),
        effort_kind: Campaign,
        title: @app.WireDiscoveryTitle("Offline Search Campaign"),
        provenance: prov,
        distinct_work_item_count: 1,
        distinct_run_count: 1,
        distinct_pull_request_count: 1,
        distinct_merged_pr_count: 0,
        linked_runs: [@app.LiveRunId("run-1")],
        linked_pull_requests: [pr_ref.to_entity_ref()],
      },
    ],
    links: [
      {
        fact_id: @app.WireFactId("f-lnk-1"),
        link_id: @app.WireLinkId("l-1"),
        from_ref: run_ref.to_entity_ref(),
        to_ref: pr_ref.to_entity_ref(),
        relation: ProducesArtifact,
        lifecycle: Active,
        provenance: prov,
      },
    ],
    observations: [
      {
        fact_id: @app.WireFactId("f-obs-1"),
        observation: PullRequestStateObserved(
          pr=pr_ref,
          state=Open,
          authoritative=true,
        ),
        provenance: prov,
        disputed: false,
      },
      {
        fact_id: @app.WireFactId("f-obs-2"),
        observation: RunOutcomeObserved(run=run_ref, outcome=Succeeded),
        provenance: prov,
        disputed: false,
      },
      {
        fact_id: @app.WireFactId("f-obs-3"),
        observation: ReleasePublished(
          release=rel_ref,
          delivered_revision=Some(rev_ref),
        ),
        provenance: prov,
        disputed: false,
      },
    ],
    discrepancies: [
      {
        subject: pr_ref.to_entity_ref(),
        claim_fact_id: @app.WireFactId("f-claim-1"),
        authoritative_fact_id: Some(@app.WireFactId("f-obs-1")),
        reason: "Claim conflicts with forge",
        can_authorize_gate: false,
      },
    ],
    corrections: [
      {
        fact_id: @app.WireFactId("f-corr-1"),
        corrects_fact: @app.WireFactId("f-claim-1"),
        resolution: Disputed(
          authoritative_fact=Some(@app.WireFactId("f-obs-1")),
        ),
        provenance: prov,
      },
    ],
    release_outcomes: [
      {
        release: rel_ref,
        delivered_revision: Some(rev_ref),
        outcome: Unknown,
        feedback_discoveries: [@app.WireDiscoveryId("battery-indexing")],
      },
    ],
    freshness: {
      local_sequence: 5L,
      journal_configured: false,
      publication_state: LocalOnly,
      verified_at: ts,
    },
  }
  let reply : @app.LedgerLinksReply = Ready(view~)
  let raw = reply.to_json().stringify()
  assert_false(raw.contains("\"kind\""))
  assert_false(raw.contains("\"type\""))
  let decoded : @app.LedgerLinksReply = @json.from_json(@json.parse(raw))
  assert_eq(decoded, reply)

  // WireLedgerDiscrepancyRecord::from_json MUST reject can_authorize_gate: true
  let forged = Json::object({
    "subject": pr_ref.to_entity_ref().to_json(),
    "claim_fact_id": Json::string("f-claim-1"),
    "reason": Json::string("forged"),
    "can_authorize_gate": Json::boolean(true),
  })
  let forged_res : @app.WireLedgerDiscrepancyRecord? = Some(
    @json.from_json(forged),
  ) catch {
    _ => None
  }
  assert_true(forged_res is None)
}
