///|
test "DecisionReplayVerification and WorkspaceDecisionReport round-trip through JSON" {
  let verifications : Array[@app.DecisionReplayVerification] = [
    Verified,
    PolicyVersionMismatch(
      recorded="fnv1a64:0000000000000001",
      current="fnv1a64:0000000000000002",
    ),
    InputDigestMismatch(
      recorded="fnv1a64:0000000000000003",
      computed="fnv1a64:0000000000000004",
    ),
    VerdictDrift(details=["allow changed from true to false"]),
  ]
  for v in verifications {
    let rt : @app.DecisionReplayVerification = @json.from_json(
      @json.parse(v.to_json().stringify()),
    )
    assert_eq(rt, v)
  }

  let reviews : @app.DecisionReviewsSummaryDto = {
    configured: true,
    problem_count: 0,
    required_count: 1,
    satisfied_count: 0,
    pending_count: 1,
    blocked_count: 0,
    approvals_complete: false,
    effective_tier: 2,
    missing_approvals: ["rev-1 (component-architect)"],
  }
  let replay : @app.DecisionReplayEvidence = {
    policy_id: "mc.decisions/1",
    policy_digest: "fnv1a64:1111111111111111",
    input_digest: "fnv1a64:2222222222222222",
    canonical_input_json: "{\"score\":100}",
    allow: false,
    advisory_only_dry: true,
    mandatory_checks: [
      {
        name: "approvals_ok",
        rego_rule: "data.mc.decisions.approvals_ok",
        passed: false,
        mandatory: true,
        detail: "1 required review approval still pending.",
      },
    ],
    advisory_checks: [
      {
        name: "dry_decision_requested",
        rego_rule: "data.mc.decisions.dry_decision_requested",
        passed: true,
        mandatory: false,
        detail: "1 actionable DRY finding requests a review decision.",
      },
    ],
    blocking_reasons: [
      "approvals_ok: 1 required review approval still pending.",
    ],
    advisory_reasons: [
      "dry_decision_requested: 1 actionable DRY finding requests a review decision.",
    ],
    reviews_summary: reviews,
  }
  let dry : @app.DryDecisionSummary = {
    change_score: Some(90),
    score_complete: true,
    coverage: "partial",
    advisory_only: true,
    rubric: {
      version: "dry-trial/1",
      body: 60,
      signature: 20,
      visibility: 30,
      dependency: 30,
      targets: 20,
      compatible: 12,
      debit: 10,
      require_references: false,
    },
    dimensions: [
      {
        name: "Implementation",
        status: Assessed(
          points=90,
          max_points=100,
          detail="100 - 10 debit from 1 finding",
        ),
      },
      {
        name: "Abstraction reuse",
        status: NotAssessed(reason="Not assessed in dry-trial/1"),
      },
      {
        name: "Resolution",
        status: Incomplete(reason="Missing required check"),
      },
    ],
    findings: [
      {
        id: "dry-1",
        status: "advisory",
        title: "Possible reuse of format_money",
        explanation: "Body and signature match an existing visible helper.",
        action: "consider reuse",
        match_confidence: 80,
        reuse_confidence: 92,
        debit: 10,
        candidate_site: {
          file: "src/billing.mbt",
          name: "format_invoice_money",
          revision: "proposed",
          start_line: 10,
          end_line: 12,
          start_offset: 120,
          end_offset: 190,
          caller_count: Some(1),
          reference_coverage: "partial",
          snippet_lines: [
            {
              line_number: 10,
              text: "fn format_invoice_money() {",
              highlighted: true,
            },
          ],
          snippet_note: None,
        },
        target_site: {
          file: "src/shared.mbt",
          name: "format_money",
          revision: "base",
          start_line: 4,
          end_line: 6,
          start_offset: 40,
          end_offset: 100,
          caller_count: None,
          reference_coverage: "partial",
          snippet_lines: [
            {
              line_number: 4,
              text: "pub fn format_money() {",
              highlighted: true,
            },
          ],
          snippet_note: Some("Trimmed to 12 lines"),
        },
        evidence_bullets: ["Normalized bodies match."],
        contrary_facts: ["Reference counts are partial."],
        missing_checks: ["cross-module callers"],
        contributions: [
          {
            factor: "body",
            points: 60,
            max_points: 60,
            detail: "Normalized bodies match",
          },
        ],
      },
    ],
    missing: [],
    diagnostic: None,
  }
  let report : @app.WorkspaceDecisionReport = {
    workspace: @app.WorkspaceId("urn:mc:ws:w-00000001"),
    configured_dry: true,
    configured_reviews: true,
    dry_report: Some(dry),
    items: [
      {
        item_id: "urn:mc:intent:checkout-1",
        slug: "checkout-1",
        title: "Checkout validation",
        stage: "review",
        replay,
      },
    ],
    workspace_replay: replay,
    problems: [],
  }
  let decoded : @app.WorkspaceDecisionReport = @json.from_json(
    @json.parse(report.to_json().stringify()),
  )
  assert_eq(decoded, report)
  assert_eq(@app.read_workspace_decision.name(), "read_workspace_decision")
}

///|
test "WireItemEvaluation decodes with and without additive gate_facts" {
  let facts : @app.WireRegoGateFacts = {
    scored: true,
    score: Some(try! @numerics.Decimal("92")),
    lowest_member_score: Some(try! @numerics.Decimal("90")),
    member_count: 2,
    error_findings: 0,
    rule_problems: 0,
    min_scorecard: 85,
    stage: "implement",
    artifact_count: 3,
    tasks_completed: 2,
    tasks_total: 4,
    audit_findings: 0,
    require_security_gate: false,
  }
  let item : @app.WireItemEvaluation = {
    item_id: "urn:mc:intent:c-1",
    slug: "c-1",
    stage: "implement",
    outcome: Scored(score=try! @numerics.Decimal("92"), grade=A),
    lowest_member_score: Some(try! @numerics.Decimal("90")),
    member_count: 2,
    error_findings: 0,
    rule_problems: 0,
    rubric_digest: "fnv1a64:1234",
    next_stage: Some("verify"),
    gates_passed: true,
    gates: [],
    documents: [],
    contract: StageNotInWorkflow,
    gate_facts: Some(facts),
  }
  let rt : @app.WireItemEvaluation = @json.from_json(
    @json.parse(item.to_json().stringify()),
  )
  assert_eq(rt, item)
  guard item.to_json() is Object(obj) else { fail("expected object") }
  obj.remove("gate_facts")
  let legacy : @app.WireItemEvaluation = @json.from_json(Json::object(obj))
  assert_eq(legacy.gate_facts, None)
}
