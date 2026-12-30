///|
test "parse_github_pr_url validates strict GitHub PR URLs and rejects injection" {
  assert_eq(
    parse_github_pr_url("https://github.com/moonrockz/mission-control/pull/314"),
    Some(("moonrockz", "mission-control", 314)),
  )
  assert_eq(
    parse_github_pr_url("https://github.com/acme/api.v2/pull/42?w=1#files"),
    Some(("acme", "api.v2", 42)),
  )
  assert_eq(parse_github_pr_url("http://github.com/acme/api/pull/42"), None)
  assert_eq(parse_github_pr_url("https://evil.example/acme/api/pull/42"), None)
  assert_eq(parse_github_pr_url("https://github.com/-flag/api/pull/42"), None)
  assert_eq(parse_github_pr_url("https://github.com/acme/../api/pull/42"), None)
  assert_eq(parse_github_pr_url("https://github.com/acme/api/issues/42"), None)
  assert_eq(parse_github_pr_url("https://github.com/acme/api/pull/0"), None)
}

///|
test "PrStatusSnapshot labels and JSON round-trip preserve all fields" {
  let snap : PrStatusSnapshot = {
    pr_url: "https://github.com/acme/api/pull/42",
    state: "OPEN",
    is_draft: true,
    review_decision: "CHANGES_REQUESTED",
    checks_state: "FAILED",
    head_ref_oid: "a1b2c3d4",
    merged_at: "",
    updated_at: "2026-12-30T15:00:00Z",
    observed_at: "2026-12-30T16:00:00Z",
    stale: true,
    error: "offline",
  }
  assert_eq(snap.state_label(), "Draft")
  assert_eq(snap.checks_label(), "CI fail")
  assert_eq(snap.review_label(), "Changes req")
  let decoded : PrStatusSnapshot = @json.from_json(snap.to_json())
  assert_eq(decoded, snap)
  let resp : PrStatusRefreshResponse = {
    statuses: Map([(snap.pr_url, snap)]),
    observed_at: "2026-12-30T16:00:00Z",
    live_available: false,
    error: "offline",
  }
  let decoded_resp : PrStatusRefreshResponse = @json.from_json(resp.to_json())
  assert_eq(decoded_resp, resp)
}
