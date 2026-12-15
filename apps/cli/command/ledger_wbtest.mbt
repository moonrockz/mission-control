// Whitebox tests for CLI workflow ledger text formatters (`apps/cli/command/ledger.mbt`).

///|
test "ledger_report_history_text renders effort summaries, paths, blockers, and discrepancies for filtered efforts" {
  let project = @app.ProjectId("urn:mc:proj:search-11223344")
  let ts = @app.UnixMillis(1_765_700_000_000L)
  let freshness : @app.WireReportFreshness = {
    scope: Private,
    index_backend: Sqlite,
    projection_schema_version: 1,
    coverage: Complete,
    published_commit_id: None,
    stream_progress: [
      LocalStream(
        stream=@app.WireStreamKey("g_links"),
        sequence=@app.WireStreamPosition(5L),
      ),
    ],
    pending_conflicts: [],
    verified_at: ts,
  }
  let eff_alpha : @app.WireEffortProgressItem = {
    effort_id: @app.WireEffortId("camp-alpha"),
    kind: Campaign,
    title: @app.WireDiscoveryTitle("Alpha Campaign"),
    contributing_efforts: [],
    delivered_revisions: [
      {
        discovery_id: @app.WireDiscoveryId("offline-search"),
        revision: @app.WireRevisionNumber(3),
        paths: [["effort:camp-alpha", "discovery:offline-search@r3"]],
      },
    ],
    distinct_work_items: [@app.WireWorkItemKey("WI-1")],
    distinct_runs: [@app.LiveRunId("run-alpha")],
    distinct_prs: [
      {
        pr: {
          project,
          forge: @app.WireForgeHost("github.com"),
          repository: @app.WireRepositorySlug("acme/alpha"),
          number: @app.WirePullRequestNumber(12),
        },
        state: Some(Merged),
        authoritative: true,
        paths: [["effort:camp-alpha", "pr:github.com/acme/alpha#12"]],
      },
    ],
    distinct_artifacts: [],
    distinct_work_count: 1,
    distinct_run_count: 1,
    distinct_pr_count: 1,
    distinct_artifact_count: 0,
    blockers: ["Live run 'run-alpha' last outcome is Failed."],
    discrepancies: [
      {
        subject: PullRequest(
          project~,
          forge=@app.WireForgeHost("github.com"),
          repository=@app.WireRepositorySlug("acme/alpha"),
          number=@app.WirePullRequestNumber(12),
        ),
        claim_fact_id: @app.WireFactId("f-claim"),
        authoritative_fact_id: Some(@app.WireFactId("f-auth")),
        reason: "Forge reports Open while claim reports Merged",
        can_authorize_gate: false,
      },
    ],
  }
  let eff_beta : @app.WireEffortProgressItem = {
    effort_id: @app.WireEffortId("camp-beta"),
    kind: FeaturePush,
    title: @app.WireDiscoveryTitle("Beta Push"),
    contributing_efforts: [],
    delivered_revisions: [],
    distinct_work_items: [],
    distinct_runs: [],
    distinct_prs: [],
    distinct_artifacts: [],
    distinct_work_count: 0,
    distinct_run_count: 0,
    distinct_pr_count: 0,
    distinct_artifact_count: 0,
    blockers: [],
    discrepancies: [],
  }
  let full_report : @app.WireHistoryReportView = {
    project,
    filter_discovery: None,
    filter_effort: None,
    discoveries: [],
    efforts: [eff_alpha, eff_beta],
    timeline: [],
    unresolved_decisions: [],
    freshness,
  }
  let filtered_report : @app.WireHistoryReportView = {
    ..full_report,
    filter_effort: Some(@app.WireEffortId("camp-alpha")),
    efforts: [eff_alpha],
  }
  let full_text = ledger_report_history_text(full_report)
  let filtered_text = ledger_report_history_text(filtered_report)
  assert_true(full_text.contains("Efforts (2):"))
  assert_true(full_text.contains("camp-alpha"))
  assert_true(full_text.contains("camp-beta"))
  assert_true(filtered_text.contains("Filter effort: camp-alpha"))
  assert_true(filtered_text.contains("Efforts (1):"))
  assert_true(
    filtered_text.contains(
      "camp-alpha [Campaign] Alpha Campaign  work=1 runs=1 prs=1 artifacts=0",
    ),
  )
  assert_true(filtered_text.contains("acme/alpha#12 [Merged]"))
  assert_true(filtered_text.contains("delivers: offline-search@r3"))
  assert_true(
    filtered_text.contains(
      "blocker: Live run 'run-alpha' last outcome is Failed.",
    ),
  )
  assert_true(
    filtered_text.contains("discrepancy: pr:github.com/acme/alpha#12"),
  )
  assert_false(filtered_text.contains("camp-beta"))
}
