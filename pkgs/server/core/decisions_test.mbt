///|
fn decision_test_gate_facts(
  scored~ : Bool = true,
  score~ : String? = Some("95"),
  error_findings~ : Int32 = 0,
  min_scorecard~ : Int32 = 85,
  stage~ : String = "implement",
  artifact_count~ : Int32 = 2,
  tasks_completed~ : Int32 = 2,
  tasks_total~ : Int32 = 2,
  audit_findings~ : Int32 = 0,
) -> @app.WireRegoGateFacts {
  let dec = score.map(s => try! @numerics.Decimal(s))
  {
    scored,
    score: dec,
    lowest_member_score: dec,
    member_count: if scored {
      1
    } else {
      0
    },
    error_findings,
    rule_problems: 0,
    min_scorecard,
    stage,
    artifact_count,
    tasks_completed,
    tasks_total,
    audit_findings,
    require_security_gate: false,
  }
}

///|
fn decision_test_reviews_fixture_json(
  history_json~ : String = "[]",
  bob_active~ : Bool = true,
) -> String {
  let active_str = if bob_active { "true" } else { "false" }
  (
    $|{
    $|  "workflow_owner": "lead",
    $|  "directory": {
    $|    "actors": [
    $|      { "id": "alice", "display_name": "Alice Author", "kind": "human", "active": true },
    $|      { "id": "bob", "display_name": "Bob Reviewer", "kind": "human", "active": \{active_str} },
    $|      { "id": "dana", "display_name": "Dana Backup", "kind": "human", "active": true },
    $|      { "id": "carol", "display_name": "Carol Informed", "kind": "human", "active": true },
    $|      { "id": "lead", "display_name": "Lead Owner", "kind": "human", "active": true }
    $|    ],
    $|    "roles": [
    $|      { "role": "component-architect", "actor": "bob" },
    $|      { "role": "component-architect", "actor": "dana" },
    $|      { "role": "release-watcher", "actor": "carol" }
    $|    ]
    $|  },
    $|  "rules": [
    $|    {
    $|      "id": "rule-arch",
    $|      "policy_version": "v1",
    $|      "role": "accountable",
    $|      "target": { "kind": "role", "id": "component-architect" },
    $|      "participation": "any_member",
    $|      "required_tier": 2
    $|    },
    $|    {
    $|      "id": "rule-informed",
    $|      "policy_version": "v1",
    $|      "role": "informed",
    $|      "target": { "kind": "role", "id": "release-watcher" },
    $|      "participation": "any_member",
    $|      "required_tier": 1
    $|    }
    $|  ],
    $|  "requests": [
    $|    {
    $|      "id": "rev-1",
    $|      "artifact_id": "change-a",
    $|      "artifact_title": "Change A proposal",
    $|      "artifact_kind": "Proposal",
    $|      "artifact_path": "openspec/changes/change-a/proposal.md",
    $|      "revision": "rev-001",
    $|      "author": "alice",
    $|      "authored_revision": "rev-001",
    $|      "required_tier": 2,
    $|      "activity": "review",
    $|      "history": \{history_json}
    $|    }
    $|  ]
    $|}
  )
}

///|
fn decision_test_inputs(
  fixture : @core.ParsedReviewsFixture?,
  actor : String?,
  auth_login : String?,
  problems~ : ReadOnlyArray[String] = [],
  configured~ : Bool = true,
) -> @core.WorkspaceReviewsInputs {
  {
    reviews_config: {
      reviews_fixture: if configured {
        Some("fixtures/reviews.json")
      } else {
        None
      },
      actor,
      problems: [],
    },
    work_config: @core.WorkspaceWorkConfig::defaults(),
    policy_rules: [],
    catalog_products: None,
    authenticated_login: auth_login,
    fixture,
    problems,
  }
}

///|
test "default mc.gates policy and 5 gate specs stay preserved alongside mc.decisions" {
  assert_eq(@core.default_gate_specs.length(), 5)
  assert_true(@core.default_gate_policy_text().contains("package mc.gates"))
  assert_true(
    @core.default_decision_policy_text().contains("package mc.decisions"),
  )
  assert_true(@core.default_decision_policy_digest().has_prefix("fnv1a64:"))
}

///|
test "evaluate_workspace_review_gates is strictly actor-invariant including Informed-only and None" {
  let fixture = match
    @core.parse_reviews_fixture(decision_test_reviews_fixture_json()) {
    Ok(f) => f
    Err(e) => fail(e)
  }
  let g_none = @core.evaluate_workspace_review_gates(
    decision_test_inputs(Some(fixture), None, None),
    [],
    [],
    1000L,
  )
  let g_bob = @core.evaluate_workspace_review_gates(
    decision_test_inputs(Some(fixture), Some("bob"), None),
    [],
    [],
    1000L,
  )
  let g_carol = @core.evaluate_workspace_review_gates(
    decision_test_inputs(Some(fixture), Some("carol"), None),
    [],
    [],
    1000L,
  )
  let g_alice = @core.evaluate_workspace_review_gates(
    decision_test_inputs(Some(fixture), None, Some("alice")),
    [],
    [],
    1000L,
  )
  assert_eq(g_none, g_bob)
  assert_eq(g_none, g_carol)
  assert_eq(g_none, g_alice)
  assert_eq(g_none.required_count, 1)
  assert_eq(g_none.pending_count, 1)
  assert_false(g_none.approvals_complete)
  assert_eq(g_none.effective_tier, 2)
}

///|
test "unreadable review config fails closed even when required_count is 0" {
  let inputs = decision_test_inputs(
    None,
    None,
    None,
    problems=["Reviews fixture `fixtures/reviews.json` was not found."],
    configured=true,
  )
  let reviews = @core.evaluate_workspace_review_gates(inputs, [], [], 1000L)
  assert_eq(reviews.required_count, 0)
  assert_eq(reviews.problem_count, 1)
  assert_false(reviews.approvals_complete)

  let ev = match
    @core.evaluate_decision_replay(
      @core.rego_decision_input_of(
        decision_test_gate_facts(),
        reviews,
        @core.DryDecisionFacts::absent(),
      ),
    ) {
    Ok(e) => e
    Err(err) => fail(err)
  }
  assert_false(ev.allow)
  assert_true(
    ev.mandatory_checks
    .iter()
    .any(c => c.rego_rule == "data.mc.decisions.approvals_ok" && !c.passed),
  )
}

///|
test "forged author self-approval JSONL line marked Verified is downgraded to Failed" {
  let fixture = match
    @core.parse_reviews_fixture(decision_test_reviews_fixture_json()) {
    Ok(f) => f
    Err(e) => fail(e)
  }
  let forged : @core.PersistedReviewResponse = {
    schema_version: 1,
    request_id: "rev-1",
    assignment_id: Some("rule-arch"),
    artifact_revision: "rev-001",
    policy_version: "v1",
    idempotency_key: "forged-1",
    actual_actor: "alice",
    actor_authority_kind: Configured,
    represented_principal: "alice",
    delegation_id: None,
    selection_reason: "forged",
    authority_basis: "forged",
    response_kind: Approve,
    independence_verdict: Verified,
    independence_summary: "forged verified",
    evaluated_tier: 2,
    verified_conditions: ["separate-actors"],
    held_roles: ["component-architect"],
    agent_evidence: None,
    note: "self approval",
    recorded_at_ms: 1000L,
  }
  let reviews = @core.evaluate_workspace_review_gates(
    decision_test_inputs(Some(fixture), None, None),
    [forged],
    [],
    1000L,
  )
  assert_false(reviews.approvals_complete)
  assert_eq(reviews.satisfied_count, 0)
  assert_eq(reviews.pending_count, 1)
}

///|
test "authority lost before responding is denied while authority lost after responding stays credited" {
  let ws_id = try! @app.WorkspaceId("urn:mc:ws:w-00000001")
  let inactive_fixture = match
    @core.parse_reviews_fixture(
      decision_test_reviews_fixture_json(bob_active=false),
    ) {
    Ok(f) => f
    Err(e) => fail(e)
  }
  let denied = @core.evaluate_submit_review_response(
    ws_id,
    decision_test_inputs(Some(inactive_fixture), Some("bob"), None),
    [],
    [],
    {
      workspace: {
        project: try! @app.ProjectId("urn:mc:proj:p-00000001"),
        workspace: ws_id,
      },
      request_id: "rev-1",
      expected_revision: "rev-001",
      response_kind: Approve,
      note: "trying after deactivation",
      idempotency_key: "k-before",
    },
    1000L,
  )
  assert_true(denied is Immediate(AuthorityDenied(..)))

  let active_fixture = match
    @core.parse_reviews_fixture(
      decision_test_reviews_fixture_json(bob_active=true),
    ) {
    Ok(f) => f
    Err(e) => fail(e)
  }
  let persisted = match
    @core.evaluate_submit_review_response(
      ws_id,
      decision_test_inputs(Some(active_fixture), Some("bob"), None),
      [],
      [],
      {
        workspace: {
          project: try! @app.ProjectId("urn:mc:proj:p-00000001"),
          workspace: ws_id,
        },
        request_id: "rev-1",
        expected_revision: "rev-001",
        response_kind: Approve,
        note: "approved while active",
        idempotency_key: "k-active",
      },
      1000L,
    ) {
    Persist(persisted~, ..) => persisted
    _ => fail("expected Persist")
  }
  let after_loss = @core.evaluate_workspace_review_gates(
    decision_test_inputs(Some(inactive_fixture), None, None),
    [persisted],
    [],
    2000L,
  )
  assert_true(after_loss.approvals_complete)
  assert_eq(after_loss.satisfied_count, 1)
}

///|
test "DRY snapshot assesses 80/92 copy vs parity vs unchanged debt and slices non-ASCII CRLF code-point snippets" {
  let shared_src = "// \u{1F680} café header\r\npub fn compute_total(a : Int, b : Int) -> Int {\r\n  let subtotal = a + b\r\n  let adjusted = subtotal * 2\r\n  adjusted + 1\r\n}\r\n"
  let copy_src = "// \u{1F680} café copy\r\nfn compute_invoice(a : Int, b : Int) -> Int {\r\n  let subtotal = a + b\r\n  let adjusted = subtotal * 2\r\n  adjusted + 1\r\n}\r\n"
  let snapshot : Json = {
    "format": 1,
    "files": [
      {
        "side": "base",
        "repo": "northwind",
        "revision": "base",
        "id": "urn:mc:res:01jf2m00000000000000000001",
        "path": "src/shared.mbt",
        "language": "moonbit",
        "package_name": "northwind/shared",
        "targets": ["native", "js"],
        "text": shared_src,
      },
      {
        "side": "candidate",
        "repo": "northwind",
        "revision": "proposed",
        "id": "urn:mc:res:01jf2m00000000000000000001",
        "path": "src/shared.mbt",
        "language": "moonbit",
        "package_name": "northwind/shared",
        "targets": ["native", "js"],
        "text": shared_src,
      },
      {
        "side": "candidate",
        "repo": "northwind",
        "revision": "proposed",
        "id": "urn:mc:res:01jf2m00000000000000000002",
        "path": "src/billing.mbt",
        "language": "moonbit",
        "package_name": "northwind/billing",
        "targets": ["native", "js"],
        "dependencies": { "northwind/shared": "allow:declared in moon.pkg" },
        "text": copy_src,
      },
    ],
  }
  let dry = match @core.assess_dry_snapshot_text(snapshot.stringify()) {
    Ok(d) => d
    Err(e) => fail(e)
  }
  assert_eq(dry.change_score, Some(90))
  assert_true(dry.score_complete)
  assert_eq(dry.findings.length(), 1)
  let f = dry.findings[0]
  assert_eq(f.match_confidence, 80)
  assert_eq(f.reuse_confidence, 92)
  assert_eq(f.debit, 10)
  assert_eq(f.action, "consider reuse")
  assert_eq(f.candidate_site.start_line, 2)
  assert_eq(f.target_site.start_line, 2)
  assert_true(
    f.candidate_site.snippet_lines
    .iter()
    .any(l => {
      l.line_number == 2 && l.highlighted && l.text.contains("compute_invoice")
    }),
  )
  assert_eq(dry.dimensions.length(), 5)
  assert_true(
    dry.dimensions[0].status is Assessed(points=90, max_points=100, ..),
  )
  assert_true(dry.dimensions[1].status is NotAssessed(..))
  assert_true(dry.dimensions[2].status is NotAssessed(..))
  assert_true(dry.dimensions[3].status is NotAssessed(..))
  assert_true(dry.dimensions[4].status is NotAssessed(..))

  let facts = @core.dry_decision_facts_of(Some(dry))
  assert_eq(facts.actionable_finding_count, 1)
  let clean_reviews : @app.DecisionReviewsSummaryDto = {
    configured: false,
    problem_count: 0,
    required_count: 0,
    satisfied_count: 0,
    pending_count: 0,
    blocked_count: 0,
    approvals_complete: true,
    effective_tier: 0,
    missing_approvals: [],
  }
  let ev = match
    @core.evaluate_decision_replay(
      @core.rego_decision_input_of(
        decision_test_gate_facts(),
        clean_reviews,
        facts,
      ),
    ) {
    Ok(e) => e
    Err(err) => fail(err)
  }
  assert_true(ev.allow)
  assert_true(
    ev.advisory_checks
    .iter()
    .any(c => {
      c.rego_rule == "data.mc.decisions.dry_decision_requested" && c.passed
    }),
  )

  let parity_snapshot : Json = {
    "format": 1,
    "files": [
      {
        "side": "base",
        "repo": "northwind",
        "revision": "base",
        "id": "urn:mc:res:01jf2m00000000000000000001",
        "path": "src/shared.mbt",
        "language": "moonbit",
        "package_name": "northwind/shared",
        "targets": ["native", "js"],
        "tags": { "compute_total": "parity:mirror" },
        "text": shared_src,
      },
      {
        "side": "candidate",
        "repo": "northwind",
        "revision": "proposed",
        "id": "urn:mc:res:01jf2m00000000000000000001",
        "path": "src/shared.mbt",
        "language": "moonbit",
        "package_name": "northwind/shared",
        "targets": ["native", "js"],
        "tags": { "compute_total": "parity:mirror" },
        "text": shared_src,
      },
      {
        "side": "candidate",
        "repo": "northwind",
        "revision": "proposed",
        "id": "urn:mc:res:01jf2m00000000000000000002",
        "path": "src/billing.mbt",
        "language": "moonbit",
        "package_name": "northwind/billing",
        "targets": ["native", "js"],
        "dependencies": { "northwind/shared": "allow:declared in moon.pkg" },
        "tags": { "compute_invoice": "parity:mirror" },
        "text": copy_src,
      },
    ],
  }
  let parity_dry = match
    @core.assess_dry_snapshot_text(parity_snapshot.stringify()) {
    Ok(d) => d
    Err(e) => fail(e)
  }
  assert_eq(parity_dry.change_score, Some(100))
  assert_eq(parity_dry.findings.length(), 1)
  assert_eq(parity_dry.findings[0].action, "preserve intentional parity")
  assert_eq(parity_dry.findings[0].debit, 0)
  assert_eq(
    @core.dry_decision_facts_of(Some(parity_dry)).actionable_finding_count,
    0,
  )
}

///|
test "verify_decision_replay distinguishes Verified, PolicyVersionMismatch, InputDigestMismatch, and VerdictDrift" {
  let clean_reviews : @app.DecisionReviewsSummaryDto = {
    configured: false,
    problem_count: 0,
    required_count: 0,
    satisfied_count: 0,
    pending_count: 0,
    blocked_count: 0,
    approvals_complete: true,
    effective_tier: 0,
    missing_approvals: [],
  }
  let ev = match
    @core.evaluate_decision_replay(
      @core.rego_decision_input_of(
        decision_test_gate_facts(),
        clean_reviews,
        @core.DryDecisionFacts::absent(),
      ),
    ) {
    Ok(e) => e
    Err(err) => fail(err)
  }
  assert_eq(@core.verify_decision_replay(ev), Verified)
  assert_true(
    @core.verify_decision_replay({
      ..ev,
      policy_digest: "fnv1a64:0000000000000000",
    })
    is PolicyVersionMismatch(..),
  )
  assert_true(
    @core.verify_decision_replay({
      ..ev,
      input_digest: "fnv1a64:0000000000000000",
    })
    is InputDigestMismatch(..),
  )
  assert_true(
    @core.verify_decision_replay({ ..ev, allow: !ev.allow, })
    is VerdictDrift(..),
  )
}

///|
test "build_workspace_decision_report scopes review requests per intent item and holds high DRY score on missing approval" {
  let ws_id = try! @app.WorkspaceId("urn:mc:ws:w-00000001")
  let fixture = match
    @core.parse_reviews_fixture(decision_test_reviews_fixture_json()) {
    Ok(f) => f
    Err(e) => fail(e)
  }
  let make_doc = (role : @app.WireArtifactRole, path : String, title : String) => @app.WirePacketDocument::{
    role,
    review: None,
    step: 1,
    title,
    path,
    summary: "",
    source_lines: [],
    requirements: [],
    tasks: [],
  }
  let adapter = try! @app.AdapterId("openspec")
  let item_a : @app.WireIntentItem = {
    id: "urn:mc:intent:change-a",
    slug: "change-a",
    title: "Change A",
    adapter,
    stage: "implement",
    status: Active,
    origin_path: "openspec/changes/change-a",
    packet: {
      documents: [
        make_doc(Proposal, "openspec/changes/change-a/proposal.md", "Proposal"),
        make_doc(Design, "openspec/changes/change-a/design.md", "Design"),
      ],
    },
    task_progress: { completed: 2, total: 2, },
  }
  let item_b : @app.WireIntentItem = {
    id: "urn:mc:intent:change-b",
    slug: "change-b",
    title: "Change B",
    adapter,
    stage: "implement",
    status: Active,
    origin_path: "openspec/changes/change-b",
    packet: {
      documents: [
        make_doc(Proposal, "openspec/changes/change-b/proposal.md", "Proposal"),
        make_doc(Design, "openspec/changes/change-b/design.md", "Design"),
      ],
    },
    task_progress: { completed: 2, total: 2, },
  }
  let eval_a : @app.WireItemEvaluation = {
    item_id: item_a.id,
    slug: item_a.slug,
    stage: "implement",
    outcome: Scored(score=try! @numerics.Decimal("100"), grade=A),
    lowest_member_score: Some(try! @numerics.Decimal("100")),
    member_count: 2,
    error_findings: 0,
    rule_problems: 0,
    rubric_digest: "fnv1a64:1",
    next_stage: Some("verify"),
    gates_passed: true,
    gates: [],
    documents: [],
    contract: StageNotInWorkflow,
    gate_facts: Some(decision_test_gate_facts(score=Some("100"))),
  }
  let eval_b : @app.WireItemEvaluation = {
    ..eval_a,
    item_id: item_b.id,
    slug: item_b.slug,
  }
  let eff_wf = @app.WireEffectiveWorkflow::WireEffectiveWorkflow(
    name=try! @app.WireWorkflowName("standard"),
    title="Standard",
    score_floor={
      value: try! @app.WireScoreFloor(85),
      overridable: true,
      steps: [],
    },
    stages=[],
    transitions=[],
    gates=[],
    problems=[],
  )
  let sdlc : @app.WorkspaceSdlc = {
    workspace: ws_id,
    rollup_outcome: Scored(score=try! @numerics.Decimal("100"), grade=A),
    workflow: {
      preset: "standard",
      min_scorecard: 85,
      require_security_gate: false,
      source_origin: ".mission-control/workflow.toml",
    },
    effective_workflow: eff_wf,
    evaluations: [eval_a, eval_b],
    policy_notes: [],
  }
  let intent : @app.WorkspaceIntent = {
    workspace: ws_id,
    items: [item_a, item_b],
    specs: [],
    diagnostics: [],
  }
  let report = @core.build_workspace_decision_report(
    ws_id,
    sdlc,
    intent,
    decision_test_inputs(Some(fixture), None, None),
    [],
    [],
    false,
    None,
    [],
    1000L,
  )
  assert_eq(report.items.length(), 2)
  assert_eq(report.items[0].slug, "change-a")
  assert_false(report.items[0].replay.allow)
  assert_eq(report.items[0].replay.reviews_summary.pending_count, 1)
  assert_eq(report.items[1].slug, "change-b")
  assert_true(report.items[1].replay.allow)
  assert_eq(report.items[1].replay.reviews_summary.required_count, 0)
  assert_false(report.workspace_replay.allow)
  // Blocking reasons explicitly include the missing Accountable RACI role.
  assert_true(
    report.items[0].replay.blocking_reasons
    .iter()
    .any(r => r.contains("Accountable") && r.contains("rev-1")),
  )
}

///|
test "unbound assignment-less approval cannot satisfy two mandatory RACI roles" {
  let multi_role_json =
    #|{
    #|  "workflow_owner": "lead",
    #|  "directory": {
    #|    "actors": [
    #|      { "id": "alice", "display_name": "Alice Author", "kind": "human", "active": true },
    #|      { "id": "bob", "display_name": "Bob Reviewer", "kind": "human", "active": true },
    #|      { "id": "dana", "display_name": "Dana Accountable", "kind": "human", "active": true },
    #|      { "id": "lead", "display_name": "Lead Owner", "kind": "human", "active": true }
    #|    ],
    #|    "roles": [
    #|      { "role": "code-reviewer", "actor": "bob" },
    #|      { "role": "component-architect", "actor": "dana" }
    #|    ]
    #|  },
    #|  "rules": [
    #|    {
    #|      "id": "rule-resp",
    #|      "policy_version": "v1",
    #|      "role": "responsible",
    #|      "target": { "kind": "role", "id": "code-reviewer" },
    #|      "participation": "any_member",
    #|      "required_tier": 2
    #|    },
    #|    {
    #|      "id": "rule-acct",
    #|      "policy_version": "v1",
    #|      "role": "accountable",
    #|      "target": { "kind": "role", "id": "component-architect" },
    #|      "participation": "any_member",
    #|      "required_tier": 2
    #|    }
    #|  ],
    #|  "requests": [
    #|    {
    #|      "id": "rev-dual",
    #|      "artifact_id": "change-dual",
    #|      "artifact_title": "Dual role change",
    #|      "artifact_kind": "Proposal",
    #|      "artifact_path": "openspec/changes/change-dual/proposal.md",
    #|      "revision": "rev-001",
    #|      "author": "alice",
    #|      "authored_revision": "rev-001",
    #|      "required_tier": 2,
    #|      "activity": "review",
    #|      "history": []
    #|    }
    #|  ]
    #|}
  let fixture = match @core.parse_reviews_fixture(multi_role_json) {
    Ok(f) => f
    Err(e) => fail(e)
  }
  let unbound_approval : @core.PersistedReviewResponse = {
    schema_version: 1,
    request_id: "rev-dual",
    assignment_id: None,
    artifact_revision: "rev-001",
    policy_version: "v1",
    idempotency_key: "unbound-resp-1",
    actual_actor: "bob",
    actor_authority_kind: Configured,
    represented_principal: "bob",
    delegation_id: None,
    selection_reason: "Matched role code-reviewer",
    authority_basis: "Organizational role code-reviewer",
    response_kind: Approve,
    independence_verdict: Verified,
    independence_summary: "bob != alice",
    agent_evidence: None,
    note: "Approved",
    recorded_at_ms: 1000L,
    evaluated_tier: 2,
    verified_conditions: [],
    held_roles: ["code-reviewer"],
  }
  let reviews = @core.evaluate_workspace_review_gates(
    decision_test_inputs(Some(fixture), None, None),
    [unbound_approval],
    [],
    1000L,
  )
  assert_false(reviews.approvals_complete)
  assert_eq(reviews.pending_count, 2)
  assert_true(
    reviews.missing_approvals
    .iter()
    .any(m => m.contains("Accountable") && m.contains("rev-dual")),
  )
  let ev = match
    @core.evaluate_decision_replay(
      @core.rego_decision_input_of(
        decision_test_gate_facts(),
        reviews,
        @core.DryDecisionFacts::absent(),
      ),
    ) {
    Ok(e) => e
    Err(err) => fail(err)
  }
  assert_false(ev.allow)
}

///|
test "corrupt persisted response with overlong idempotency key fails closed after prior valid approval" {
  let fixture = match
    @core.parse_reviews_fixture(decision_test_reviews_fixture_json()) {
    Ok(f) => f
    Err(e) => fail(e)
  }
  let valid_approval : @core.PersistedReviewResponse = {
    schema_version: 1,
    request_id: "rev-1",
    assignment_id: Some("rule-arch"),
    artifact_revision: "rev-001",
    policy_version: "v1",
    idempotency_key: "valid-approval-1",
    actual_actor: "bob",
    actor_authority_kind: Configured,
    represented_principal: "bob",
    delegation_id: None,
    selection_reason: "Matched role component-architect",
    authority_basis: "Organizational role component-architect",
    response_kind: Approve,
    independence_verdict: Verified,
    independence_summary: "bob != alice",
    agent_evidence: None,
    note: "Approved",
    recorded_at_ms: 1000L,
    evaluated_tier: 2,
    verified_conditions: [],
    held_roles: ["component-architect"],
  }
  let overlong_key = String::make(257, 'k')
  let invalid_blocking : @core.PersistedReviewResponse = {
    ..valid_approval,
    idempotency_key: overlong_key,
    response_kind: RequestChanges,
    note: "Found blocker",
    recorded_at_ms: 2000L,
  }
  let reviews = @core.evaluate_workspace_review_gates(
    decision_test_inputs(Some(fixture), None, None),
    [valid_approval, invalid_blocking],
    [],
    2000L,
  )
  assert_true(reviews.problem_count > 0)
  assert_false(reviews.approvals_complete)
  let ev = match
    @core.evaluate_decision_replay(
      @core.rego_decision_input_of(
        decision_test_gate_facts(),
        reviews,
        @core.DryDecisionFacts::absent(),
      ),
    ) {
    Ok(e) => e
    Err(err) => fail(err)
  }
  assert_false(ev.allow)
}

///|
test "verify_decision_replay detects mutations to check name, mandatory flag, and detail" {
  let clean_reviews : @app.DecisionReviewsSummaryDto = {
    configured: false,
    problem_count: 0,
    required_count: 0,
    satisfied_count: 0,
    pending_count: 0,
    blocked_count: 0,
    approvals_complete: true,
    effective_tier: 0,
    missing_approvals: [],
  }
  let ev = match
    @core.evaluate_decision_replay(
      @core.rego_decision_input_of(
        decision_test_gate_facts(),
        clean_reviews,
        @core.DryDecisionFacts::absent(),
      ),
    ) {
    Ok(e) => e
    Err(err) => fail(err)
  }
  let orig = ev.mandatory_checks[0]
  let mutated_name = ev.mandatory_checks.iter().collect()
  mutated_name[0] = { ..orig, name: "Tampered Check Name", }
  assert_true(
    @core.verify_decision_replay({
      ..ev,
      mandatory_checks: ReadOnlyArray::from_array(mutated_name),
    })
    is VerdictDrift(..),
  )

  let mutated_mandatory = ev.mandatory_checks.iter().collect()
  mutated_mandatory[0] = { ..orig, mandatory: false, }
  assert_true(
    @core.verify_decision_replay({
      ..ev,
      mandatory_checks: ReadOnlyArray::from_array(mutated_mandatory),
    })
    is VerdictDrift(..),
  )

  let mutated_detail = ev.mandatory_checks.iter().collect()
  mutated_detail[0] = { ..orig, detail: "Tampered detail text.", }
  assert_true(
    @core.verify_decision_replay({
      ..ev,
      mandatory_checks: ReadOnlyArray::from_array(mutated_detail),
    })
    is VerdictDrift(..),
  )
}

///|
test "workspace_replay holds when any live item fails Reading Packet Artifacts (single-document item)" {
  let ws_id = try! @app.WorkspaceId("urn:mc:ws:w-single-doc")
  let eff_wf = @app.WireEffectiveWorkflow::WireEffectiveWorkflow(
    name=try! @app.WireWorkflowName("standard"),
    title="Standard",
    score_floor={
      value: try! @app.WireScoreFloor(85),
      overridable: true,
      steps: [],
    },
    stages=[],
    transitions=[],
    gates=[],
    problems=[],
  )
  let pass_eval : @app.WireItemEvaluation = {
    item_id: "urn:mc:intent:pass",
    slug: "change-pass",
    stage: "propose",
    outcome: Scored(score=try! @numerics.Decimal("100"), grade=A),
    lowest_member_score: Some(try! @numerics.Decimal("100")),
    member_count: 2,
    error_findings: 0,
    rule_problems: 0,
    rubric_digest: "fnv1a64:1",
    next_stage: Some("implement"),
    gates_passed: true,
    gates: [],
    documents: [],
    contract: StageNotInWorkflow,
    gate_facts: Some(decision_test_gate_facts(artifact_count=2)),
  }
  let fail_eval : @app.WireItemEvaluation = {
    ..pass_eval,
    item_id: "urn:mc:intent:single",
    slug: "change-single",
    member_count: 1,
    gates_passed: false,
    gate_facts: Some(decision_test_gate_facts(artifact_count=1)),
  }
  let sdlc : @app.WorkspaceSdlc = {
    workspace: ws_id,
    rollup_outcome: Scored(score=try! @numerics.Decimal("100"), grade=A),
    workflow: {
      preset: "standard",
      min_scorecard: 85,
      require_security_gate: false,
      source_origin: ".mission-control/workflow.toml",
    },
    effective_workflow: eff_wf,
    evaluations: [pass_eval, fail_eval],
    policy_notes: [],
  }
  let intent : @app.WorkspaceIntent = {
    workspace: ws_id,
    items: [],
    specs: [],
    diagnostics: [],
  }
  let report = @core.build_workspace_decision_report(
    ws_id,
    sdlc,
    intent,
    decision_test_inputs(None, None, None, configured=false),
    [],
    [],
    false,
    None,
    [],
    1000L,
  )
  assert_true(report.items[0].replay.allow)
  assert_false(report.items[1].replay.allow)
  assert_false(report.workspace_replay.allow)
  assert_true(
    report.workspace_replay.mandatory_checks
    .iter()
    .any(c => c.rego_rule == "data.mc.decisions.artifacts_ok" && !c.passed),
  )
}

///|
test "dry_score_incomplete uses consistent advisory notice semantics (true when incomplete, false when complete)" {
  let clean_reviews : @app.DecisionReviewsSummaryDto = {
    configured: false,
    problem_count: 0,
    required_count: 0,
    satisfied_count: 0,
    pending_count: 0,
    blocked_count: 0,
    approvals_complete: true,
    effective_tier: 0,
    missing_approvals: [],
  }
  let complete_dry : @core.DryDecisionFacts = {
    present: true,
    advisory_only: true,
    change_score: Some(100),
    score_complete: true,
    coverage: "full",
    finding_count: 0,
    actionable_finding_count: 0,
    max_match_confidence: 0,
    max_reuse_confidence: 0,
    missing_count: 0,
  }
  let ev_complete = match
    @core.evaluate_decision_replay(
      @core.rego_decision_input_of(
        decision_test_gate_facts(),
        clean_reviews,
        complete_dry,
      ),
    ) {
    Ok(e) => e
    Err(err) => fail(err)
  }
  assert_true(
    ev_complete.advisory_checks
    .iter()
    .any(c => {
      c.rego_rule == "data.mc.decisions.dry_score_incomplete" && !c.passed
    }),
  )
  let incomplete_dry : @core.DryDecisionFacts = {
    ..complete_dry,
    change_score: None,
    score_complete: false,
    missing_count: 1,
  }
  let ev_incomplete = match
    @core.evaluate_decision_replay(
      @core.rego_decision_input_of(
        decision_test_gate_facts(),
        clean_reviews,
        incomplete_dry,
      ),
    ) {
    Ok(e) => e
    Err(err) => fail(err)
  }
  assert_true(ev_incomplete.allow)
  assert_true(
    ev_incomplete.advisory_checks
    .iter()
    .any(c => {
      c.rego_rule == "data.mc.decisions.dry_score_incomplete" && c.passed
    }),
  )
}
