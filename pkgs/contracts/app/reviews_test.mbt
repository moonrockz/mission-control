///|
test "reviews wire DTOs and SubmitReviewResponseReply variants round-trip JSON deterministically" {
  let ws = @app.WorkspaceId("urn:mc:ws:demo-main-12345678")
  let proj = @app.ProjectId("urn:mc:proj:demo-12345678")
  let decision : @app.ReviewDecisionRecord = {
    idempotency_key: "key-1",
    request_id: "req-adr-08",
    artifact_revision: "v3",
    policy_version: "pol-v2",
    actual_actor: "ada",
    actor_display_name: "Ada Lovelace",
    actor_authority_kind: Authenticated,
    represented_principal: "alex",
    delegation_id: Some("del-1"),
    selection_reason: "Component Architect on ADR-08",
    authority_basis: "Delegated from alex (del-1)",
    response_kind: Approve,
    independence_status: Verified,
    independence_summary: "All Tier 3 checks verified",
    note: "Approved previous revision",
    recorded_at_ms: 1734000000000L,
    is_historical: true,
    trusted_writer_source: "history-log",
  }
  let req_summary : @app.ReviewRequestSummary = {
    id: "req-adr-08",
    artifact_id: "ADR-08",
    artifact_title: "Switch queue persistence to append-only log",
    artifact_kind: "ADR",
    artifact_path: Some("kb/adrs/adr-08.md"),
    revision: "v4",
    raci_role: Accountable,
    action_label: "Decide",
    workflow_trail: "Architecture · ADR approval",
    requester: "Sam",
    author: Some("sam"),
    selection_reason: "Component Architect for Queue Engine",
    assignment_source: "Role: Component Architect",
    authority_statement: "Authorized as Component Architect",
    policy_version: "pol-v2",
    question: "Approve the revised persistence contract for v4?",
    progress_effect: "Required before implementation wave starts.",
    previous_revision_label: Some("v3"),
    previous_revision_summary: "Stored snapshots in SQLite.",
    requested_change_summary: "Append-only JSONL with torn-line recovery.",
    linked_product: Some("Mission Control"),
    linked_capability: Some("Review routing"),
    linked_component: Some("Queue Engine"),
    can_respond: true,
    cannot_respond_reason: None,
    participation: {
      rule_label: "Quorum (1)",
      satisfied: false,
      blocked: false,
      credited_count: 0,
      required_count: 1,
      outstanding_roles: ["component-architect"],
      summary: "Awaiting explicit approval on v4",
    },
    independence: {
      required_tier: 3,
      required_tier_label: "Tier 3 · Independent human approval",
      policy_enforced: true,
      status: Verified,
      summary: "All Tier 3 independence checks verified",
      conditions: [
        {
          condition: "Separate actors",
          status: Verified,
          detail: "ada != sam",
          evidence_ref: Some("actor:ada!=sam"),
        },
        {
          condition: "Independent human approval",
          status: Verified,
          detail: "Human approver",
          evidence_ref: Some("human:ada"),
        },
      ],
    },
    decisions: [decision],
  }
  let notice : @app.ReviewNotice = {
    id: "notice-adr-05",
    artifact_id: "ADR-05",
    artifact_title: "Published naming convention",
    artifact_kind: "ADR",
    artifact_path: Some("kb/adrs/adr-05.md"),
    revision: "v1",
    workflow_trail: "Architecture · Published",
    selection_reason: "Informed subscriber",
    summary: "No response needed",
    recorded_at_ms: 1734000001000L,
  }
  let report : @app.WorkspaceReviewsReport = {
    workspace: ws,
    configured: true,
    actor: Authenticated(login="ada", sources=[GitHub]),
    requests: [req_summary],
    recent_notices: [notice],
    problems: [],
  }
  let report_roundtrip : @app.WorkspaceReviewsReport = @json.from_json(
    report.to_json(),
  )
  assert_eq(report_roundtrip, report)

  let submit_req : @app.SubmitReviewResponse = {
    workspace: { project: proj, workspace: ws, },
    request_id: "req-adr-08",
    expected_revision: "v4",
    idempotency_key: "key-2",
    response_kind: ReturnForRevision,
    note: "Clarify rollback",
  }
  let submit_roundtrip : @app.SubmitReviewResponse = @json.from_json(
    submit_req.to_json(),
  )
  assert_eq(submit_roundtrip, submit_req)

  let replies : Array[@app.SubmitReviewResponseReply] = [
    Accepted(record=decision, report~),
    Duplicate(record=decision, report~),
    StaleRevision(expected="v4", received="v3", report~),
    IdempotencyConflict(idempotency_key="key-1", reason="note differs"),
    AuthorityDenied(reason="actor has no active authority"),
    Unavailable(reason="workspace reviews not configured"),
  ]
  for reply in replies {
    let encoded = reply.to_json()
    guard encoded is Object(map) && map.length() == 1 else {
      fail("expected constructor-wrapper JSON object")
    }
    let decoded : @app.SubmitReviewResponseReply = @json.from_json(encoded)
    assert_eq(decoded, reply)
  }
}
