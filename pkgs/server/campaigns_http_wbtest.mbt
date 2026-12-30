///|
test "is_local_api_request_line routes explain-diff POST to local API while keeping GET on site router" {
  assert_true(
    is_local_api_request_line(
      "POST /api/campaigns/q4-hunt/items/HUNT-001/explain-diff HTTP/1.1",
    ),
  )
  assert_false(
    is_local_api_request_line(
      "GET /api/campaigns/q4-hunt/items/HUNT-001/explain-diff HTTP/1.1",
    ),
  )
  assert_true(
    is_local_api_request_line(
      "POST /api/campaigns/q4-hunt/stage-preview HTTP/1.1",
    ),
  )
  assert_true(
    is_local_api_request_line("POST /api/campaigns/q4-hunt/commit HTTP/1.1"),
  )
  assert_true(
    is_local_api_request_line("POST /api/campaigns/q4-hunt/pr-status HTTP/1.1"),
  )
  assert_true(
    is_local_api_request_line("POST /api/campaigns/q4-hunt/cursor HTTP/1.1"),
  )
  assert_true(
    is_local_api_request_line(
      "POST /api/campaigns/q4-hunt/items/HUNT-001/fix-run HTTP/1.1",
    ),
  )
  assert_eq(
    parse_fix_run_subroute("q4-hunt/items/HUNT-001/fix-run"),
    Some(("q4-hunt", "HUNT-001")),
  )
  assert_eq(parse_fix_run_subroute("../bad/items/HUNT-001/fix-run"), None)
  assert_false(is_local_api_request_line("GET /api/campaigns/q4-hunt HTTP/1.1"))
}

///|
test "parse_explain_diff_subroute validates campaign and item identifiers strictly" {
  assert_eq(
    parse_explain_diff_subroute("q4-hunt/items/HUNT-001/explain-diff"),
    Some(("q4-hunt", "HUNT-001")),
  )
  assert_eq(parse_explain_diff_subroute("q4-hunt"), None)
  assert_eq(
    parse_explain_diff_subroute("../evil/items/HUNT-001/explain-diff"),
    None,
  )
  assert_eq(
    parse_explain_diff_subroute("q4-hunt/items/..bad/explain-diff"),
    None,
  )
  assert_eq(
    parse_explain_diff_subroute("q4-hunt/items/-flag/explain-diff"),
    None,
  )
}

///|
test "campaign context helpers match workspace paths and OKF document refs cleanly" {
  assert_true(
    workspace_matches_campaign("/tmp/ws", "/tmp/ws/campaigns/q1-auth"),
  )
  assert_true(workspace_matches_campaign("/tmp/ws/", "/tmp/ws"))
  assert_false(
    workspace_matches_campaign("/tmp/ws", "/tmp/ws-other/campaigns/q1-auth"),
  )
  assert_true(
    link_matches_doc(
      "kb/plans:/security.md", "kb/plans", "/security.md", "kb/plans:/security.md",
      "Security Roadmap", "kb/plans", "/security.md",
    ),
  )
  assert_true(
    link_matches_doc(
      "Security Roadmap", "", "", "kb/plans:/security.md", "Security Roadmap", "kb/plans",
      "/security.md",
    ),
  )
  assert_false(
    link_matches_doc(
      "kb/plans:/other.md", "kb/plans", "/other.md", "kb/plans:/security.md", "Security Roadmap",
      "kb/plans", "/security.md",
    ),
  )
}
