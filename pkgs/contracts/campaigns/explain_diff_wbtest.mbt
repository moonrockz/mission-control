///|
test "is_safe_route_id accepts normal IDs and rejects traversal or injection tokens" {
  assert_true(is_safe_route_id("HUNT-001"))
  assert_true(is_safe_route_id("q4_hunt.v1"))
  assert_true(is_safe_route_id("item-42"))
  assert_false(is_safe_route_id(""))
  assert_false(is_safe_route_id(".."))
  assert_false(is_safe_route_id("a..b"))
  assert_false(is_safe_route_id("-flag"))
  assert_false(is_safe_route_id(".hidden"))
  assert_false(is_safe_route_id("a/b"))
  assert_false(is_safe_route_id("a\\b"))
  assert_false(is_safe_route_id("a?b=1"))
  assert_false(is_safe_route_id("a%2fb"))
}

///|
test "ExplainDiffRequest and ExplainDiffReport round-trip through JSON" {
  let req : ExplainDiffRequest = {
    mode: "agent",
    force: true,
    allow_fallback: true,
    expected_fingerprint: "abc123",
    staged_triage: Some({
      ..TriageState::empty(),
      status: "approved",
      owner: "alex",
    }),
  }
  let req_back : ExplainDiffRequest = try! @json.from_json(
    @json.parse(req.to_json().stringify()),
  )
  assert_eq(req_back, req)
  let rep : ExplainDiffReport = {
    campaign_id: "q4-hunt",
    item_id: "HUNT-001",
    status: "ready",
    mode: "deterministic",
    requested_mode: "agent",
    source_kind: "git_commit",
    source_label: "commit deadbeef",
    diff_sha: "0123456789abcdef",
    item_fingerprint: "abc123",
    cache_key: "fedcba9876543210",
    cache_hit: true,
    agent_available: false,
    fallback_reason: "agent_not_configured",
    template_version: "explain-diff-v1",
    stats: {
      files_changed: 2,
      additions: 14,
      deletions: 3,
      hunks: 2,
      risk_level: "high",
      truncated: false,
    },
    html: "<!doctype html><html><body>ok</body></html>",
    skill_prompt: "/explain-diff-html campaign=q4-hunt item=HUNT-001",
  }
  let rep_back : ExplainDiffReport = try! @json.from_json(
    @json.parse(rep.to_json().stringify()),
  )
  assert_eq(rep_back, rep)
}
