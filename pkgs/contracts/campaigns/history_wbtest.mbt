///|
test "Phase 2 history contracts round-trip cleanly through JSON" {
  let hist : CampaignHistoryIndex = {
    head_sha: "abcdef0123456789",
    generated_at: "2026-12-30",
    events: [
      {
        commit_sha: "abcdef0123456789",
        short_sha: "abcdef0",
        committed_at: "2026-12-30T10:00:00Z",
        author: "Sam",
        item_id: "HUNT-001",
        kind: "triage_changed",
        from_stage: "needs_decision",
        to_stage: "approved",
        summary: "Triaged HUNT-001: Needs decision → Approved",
        redacted: false,
      },
    ],
    delta: {
      cursor_sha: "1111111",
      head_sha: "abcdef0123456789",
      compare_mode: "cursor",
      new_items: 1,
      stage_transitions: 2,
      resurfaced_items: 1,
      triage_commits: 1,
      has_changes: true,
    },
    stale_limits: StaleLimits::defaults(),
    rank_rubric: {
      formula: "severity*40 + tier*30",
      weights: [("severity", "40%")],
    },
    stalled_prs: [
      {
        item_id: "HUNT-002",
        title: "Stalled fix PR",
        redacted: false,
        pr_url: "https://github.com/acme/api/pull/77",
        days_idle: 10,
        owner: "sam",
        pr_status: None,
      },
    ],
    stuck_clusters: [
      {
        bucket_kind: "repo",
        bucket_name: "api-core",
        stale_count: 2,
        red_count: 1,
        amber_count: 1,
        item_ids: ["HUNT-001", "HUNT-002"],
      },
    ],
  }
  let decoded : CampaignHistoryIndex = @json.from_json(hist.to_json())
  assert_eq(decoded, hist)
  let fix_req : FixRunLaunchRequest = { confirmed: true, workflow: "bugfix", }
  assert_eq(@json.from_json(fix_req.to_json()), fix_req)
  let fix_res : FixRunLaunchResult = {
    ok: true,
    run_id: "lr-1",
    workflow: "bugfix",
    stage: "plan",
    status: "Active",
    error: "",
  }
  assert_eq(@json.from_json(fix_res.to_json()), fix_res)
}
