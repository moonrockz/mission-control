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
    set_aside_records: 0,
    set_aside_discoveries: 0,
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

///|
test "the text of a damaged line has no control characters and a limit" {
  // A terminal would obey the escape sequence.
  assert_eq(
    damaged_text_line("{\"v\":1\u{1b}[2J\u{9b}31m\t}"),
    "{\"v\":1\u{FFFD}[2J\u{FFFD}31m\u{FFFD}}",
  )
  let long = damaged_text_line("a".repeat(500))
  assert_eq(long, "\{"a".repeat(160)}…")
  assert_eq(damaged_text_line("b".repeat(160)), "b".repeat(160))
}

///|
test "the text of a check names each place and each choice" {
  let twelve = @app.WireStreamPosition(12L)
  let finding : @app.WireLedgerFinding = {
    problem: MissingRecords,
    fault: Some(Damaged),
    file: "d_search.jsonl",
    stream: Some(Discovery(discovery_id=@app.WireDiscoveryId("search"))),
    line: None,
    positions: Some({ first: twelve, last: @app.WireStreamPosition(14L), }),
    reason: "no line has these positions",
    text: None,
    choices: [Restore, SetAside],
  }
  let check : @app.WireLedgerCheck = {
    project: @app.ProjectId("urn:mc:proj:search-11223344"),
    records: 1,
    fault: Some(Damaged),
    findings: [
      finding,
      {
        ..finding,
        problem: DamagedReceipts,
        file: "publication_receipts.json",
        stream: None,
        positions: None,
        reason: "it is not valid JSON",
        choices: [Rebuild],
      },
    ],
    copies: [
      UnfinishedWrite(
        copy="unfinished-1700000000000-1-a.jsonl",
        file="a.jsonl",
        saved_at=@app.UnixMillis(1_700_000_000_000L),
      ),
    ],
    repairs: [
      {
        repair_id: @app.WireRepairId("rep-1"),
        producer: @app.WireProducerRef("pm:alex"),
        recorded_at: @app.UnixMillis(1_700_000_005_000L),
        automatic: false,
        records_restored: 0,
        records_set_aside: 1,
        set_aside_discoveries: 0,
        copy_folder: "repairs/rep-1",
        undone_at: None,
        undone_by: None,
      },
    ],
    last_auto_repair: None,
  }
  debug_inspect(
    ledger_check_text("search", check),
    content=(
      #|"The private ledger of search has 2 problems. 1 record is readable.\n\nDiscovery search, records 12 to 14: missing\n  Where: d_search.jsonl\n  Cause: no line has these positions\n  Choices: restore the record, if the project published it\n           set the record aside, so that the other records stay readable\n\nReceipts of the publication: damaged file\n  Where: publication_receipts.json\n  Cause: it is not valid JSON\n  Choices: build the file again from the records\n\nCopies of unfinished writes:\n  2023-11-14T22:13:20.000Z  a.jsonl  unfinished-1700000000000-1-a.jsonl\n\nRepairs:\n  rep-1  2023-11-14T22:13:25.000Z  pm:alex  restored=0  set-aside=1  copies=repairs/rep-1"
    ),
  )
}

///|
test "repair preview prints the full confirmation command with choices and digest" {
  let digest = @app.WirePreviewDigest(
    "sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
  )
  let cmd = build_ledger_repair_confirm_command(
    Some("search"),
    None,
    ["g_links.jsonl:12=set-aside"],
    @app.WireProducerRef("pm:alex"),
    Some(@app.WireRationale("Lost line 12")),
    None,
    digest,
  )
  assert_eq(
    cmd, "mission-control ledger repair confirm --project search --digest sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef --choice g_links.jsonl:12=set-aside --producer pm:alex --reason 'Lost line 12'",
  )
  // Leading-dash project name uses `--project` so it never parses as an option (`P2-5`).
  let dash_cmd = build_ledger_repair_confirm_command(
    Some("-demo"),
    None,
    [],
    @app.WireProducerRef("user"),
    None,
    None,
    digest,
  )
  assert_true(dash_cmd.contains("--project -demo"))
}

///|
test "P2-4 & P2-5: shell_quote_if_needed quotes safely for Posix and Windows and earlier server versions are refused with stop instruction" {
  assert_eq(shell_quote_if_needed("pm:alex", platform=Linux), "pm:alex")
  assert_eq(shell_quote_if_needed("$HOME", platform=Linux), "'$HOME'")
  assert_eq(shell_quote_if_needed("`uname`", platform=Linux), "'`uname`'")
  assert_eq(shell_quote_if_needed("a!b&c|d", platform=Linux), "'a!b&c|d'")
  assert_eq(shell_quote_if_needed("it's", platform=Linux), "'it'\\''s'")
  assert_eq(
    shell_quote_if_needed("C:\\Users\\Alice Smith\\proj", platform=Windows),
    "'C:\\Users\\Alice Smith\\proj'",
  )
  assert_eq(shell_quote_if_needed("it's $1", platform=Windows), "'it''s $1'")
  assert_eq(shell_quote_if_needed("@proj", platform=Windows), "'@proj'")
  assert_eq(shell_quote_if_needed("=proj", platform=MacOs), "'=proj'")
  assert_eq(
    shell_quote_if_needed("g_links.jsonl@12=set-aside", platform=Windows),
    "g_links.jsonl@12=set-aside",
  )

  let earlier = check_repair_server_version(
    @contracts.Version("0.18.0"),
    @contracts.Version("0.19.0"),
    " --instance dev",
  )
  guard earlier is Some(msg) else { fail("expected refusal for v0.18.0") }
  assert_true(msg.contains("0.18.0"))
  assert_true(msg.contains("mission-control stop --instance dev"))
  assert_eq(
    check_repair_server_version(
      @contracts.Version("0.19.0"),
      @contracts.Version("0.19.0"),
      "",
    ),
    None,
  )
}
