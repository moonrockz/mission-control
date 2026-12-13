///|
let sample_reviews_fixture_json : String =
  #|{
  #|  "workflow_owner": "owner-lead",
  #|  "directory": {
  #|    "actors": [
  #|      {"id": "ada", "display_name": "Ada Lovelace", "kind": "human", "active": true},
  #|      {"id": "kim", "display_name": "Kim Lee", "kind": "human", "active": true},
  #|      {"id": "sam", "display_name": "Sam Rivera", "kind": "human", "active": true},
  #|      {"id": "bot-reviewer", "display_name": "Bot Reviewer", "kind": "ai_agent", "active": true},
  #|      {"id": "owner-lead", "display_name": "Owner Lead", "kind": "human", "active": true}
  #|    ],
  #|    "teams": [
  #|      {"team": "platform", "actor": "ada", "is_designated_contact": true},
  #|      {"team": "platform", "actor": "kim", "is_designated_contact": false}
  #|    ],
  #|    "roles": [
  #|      {"role": "component-architect", "actor": "ada"},
  #|      {"role": "component-architect", "actor": "kim"},
  #|      {"role": "component-architect", "actor": "sam"},
  #|      {"role": "component-architect", "actor": "bot-reviewer"}
  #|    ],
  #|    "delegations": []
  #|  },
  #|  "rules": [
  #|    {
  #|      "id": "rule-adr-08",
  #|      "policy_version": "pol-v2",
  #|      "role": "Accountable",
  #|      "target": {"kind": "role", "id": "component-architect"},
  #|      "participation": {"kind": "quorum", "required": 1},
  #|      "required_tier": 1,
  #|      "scope": {"artifact_ref": "ADR-08"},
  #|      "rationale": "Component architect approves ADR-08"
  #|    },
  #|    {
  #|      "id": "rule-adr-05-informed",
  #|      "policy_version": "pol-v2",
  #|      "role": "Informed",
  #|      "target": {"kind": "team", "id": "platform"},
  #|      "participation": "any_member",
  #|      "required_tier": 1,
  #|      "scope": {"artifact_ref": "ADR-05"},
  #|      "rationale": "Platform team is informed on ADR-05"
  #|    },
  #|    {
  #|      "id": "rule-unknown-author",
  #|      "policy_version": "pol-v2",
  #|      "role": "Responsible",
  #|      "target": {"kind": "person", "id": "ada"},
  #|      "participation": "any_member",
  #|      "required_tier": 1,
  #|      "scope": {"artifact_ref": "ENG-99"},
  #|      "rationale": "Ada reviews ENG-99"
  #|    }
  #|  ],
  #|  "requests": [
  #|    {
  #|      "id": "req-adr-08",
  #|      "artifact_id": "ADR-08",
  #|      "artifact_title": "Append-only review history",
  #|      "artifact_kind": "ADR",
  #|      "artifact_path": "kb/adrs/adr-08.md",
  #|      "revision": "v4",
  #|      "author": "sam",
  #|      "policy_version": "pol-v2",
  #|      "required_tier": 1,
  #|      "activity": "adr-approval",
  #|      "previous_revision_label": "v3",
  #|      "previous_revision_summary": "In-memory only",
  #|      "requested_change_summary": "Append-only JSONL with locks",
  #|      "workflow_trail": "Architecture · ADR approval",
  #|      "requester": "Sam",
  #|      "question": "Approve append-only history?",
  #|      "progress_effect": "Unblocks Wave 6 implementation.",
  #|      "linked_product": "mission-control",
  #|      "linked_component": "server",
  #|      "history": [
  #|        {
  #|          "schema_version": 1,
  #|          "request_id": "req-adr-08",
  #|          "artifact_revision": "v3",
  #|          "policy_version": "pol-v1",
  #|          "idempotency_key": "hist-v3",
  #|          "actual_actor": "ada",
  #|          "actor_authority_kind": "Authenticated",
  #|          "represented_principal": "ada",
  #|          "selection_reason": "Component architect approves ADR-08",
  #|          "authority_basis": "Direct role holder",
  #|          "response_kind": "Approve",
  #|          "independence_verdict": "Verified",
  #|          "independence_summary": "Verified",
  #|          "note": "Looks good on v3",
  #|          "recorded_at_ms": "1733000000000"
  #|        }
  #|      ]
  #|    },
  #|    {
  #|      "id": "req-adr-05",
  #|      "artifact_id": "ADR-05",
  #|      "artifact_title": "Published naming rules",
  #|      "artifact_kind": "ADR",
  #|      "revision": "v1",
  #|      "author": "sam",
  #|      "policy_version": "pol-v2",
  #|      "required_tier": 1,
  #|      "activity": "publish",
  #|      "workflow_trail": "Architecture · Published",
  #|      "requester": "Sam",
  #|      "question": "Published notice"
  #|    },
  #|    {
  #|      "id": "req-eng-99",
  #|      "artifact_id": "ENG-99",
  #|      "artifact_title": "Imported draft without author",
  #|      "artifact_kind": "Requirements",
  #|      "revision": "v1",
  #|      "policy_version": "pol-v2",
  #|      "required_tier": 1,
  #|      "activity": "engineering-review",
  #|      "workflow_trail": "Engineering · Review",
  #|      "requester": "Import",
  #|      "question": "Verify imported draft"
  #|    }
  #|  ],
  #|  "notices": []
  #|}

///|
test "parse_workspace_reviews_config layers mission-control.toml and mission-control.local.toml" {
  let cfg = @core.parse_workspace_reviews_config([
    (
      "mission-control.toml", "[reviews]\nreviews_fixture = \"fixtures/reviews.json\"\nactor = \"ada\"\n",
    ),
    ("mission-control.local.toml", "[reviews]\nactor = \"kim\"\n"),
  ])
  assert_eq(cfg.reviews_fixture, Some("fixtures/reviews.json"))
  assert_eq(cfg.actor, Some("kim"))
  assert_eq(cfg.problems.length(), 0)
}

///|
test "authenticated login always overrides configured [reviews] actor and records Authenticated" {
  let ws = @app.WorkspaceId("urn:mc:ws:demo-main-12345678")
  let proj = @app.ProjectId("urn:mc:proj:demo-12345678")
  let fixture = match @core.parse_reviews_fixture(sample_reviews_fixture_json) {
    Ok(f) => f
    Err(e) => fail(e)
  }
  let inputs : @core.WorkspaceReviewsInputs = {
    reviews_config: {
      reviews_fixture: Some("fixtures/reviews.json"),
      actor: Some("ada"),
      problems: [],
    },
    work_config: {
      github_assignments: true,
      jira_fixture: None,
      actor: Some("sam"),
      problems: [],
    },
    policy_rules: [],
    catalog_products: None,
    authenticated_login: Some("kim"),
    fixture: Some(fixture),
    problems: [],
  }
  assert_eq(
    @core.resolve_reviews_actor(inputs),
    Authenticated(login="kim", sources=[GitHub]),
  )
  let eval = @core.evaluate_submit_review_response(
    ws,
    inputs,
    [],
    [],
    {
      workspace: { project: proj, workspace: ws, },
      request_id: "req-adr-08",
      expected_revision: "v4",
      idempotency_key: "key-kim-1",
      response_kind: Approve,
      note: "Approved by kim",
    },
    1_734_000_000_000L,
  )
  guard eval is Persist(persisted~, reply=Accepted(record~, ..)) else {
    fail("expected Persist(Accepted)")
  }
  assert_eq(persisted.actual_actor, "kim")
  assert_eq(persisted.actor_authority_kind, Authenticated)
  assert_eq(record.actual_actor, "kim")
  assert_eq(record.actor_authority_kind, Authenticated)
}

///|
test "Wave 5 policy floor raises required tier, author self-approval is rejected, and unknown author is Unverified" {
  let ws = @app.WorkspaceId("urn:mc:ws:demo-main-12345678")
  let proj = @app.ProjectId("urn:mc:proj:demo-12345678")
  let fixture = match @core.parse_reviews_fixture(sample_reviews_fixture_json) {
    Ok(f) => f
    Err(e) => fail(e)
  }
  let policy_cfg = @core.parse_workspace_policy_config([
    (
      "mission-control.toml", "[[policy.activities]]\nactivity = \"adr-approval\"\nminimum_assurance = 3\n",
    ),
  ])
  // 1. Bot reviewer attempts Tier 3 (raised from fixture Tier 1 by policy) -> AuthorityDenied
  let bot_inputs : @core.WorkspaceReviewsInputs = {
    reviews_config: {
      reviews_fixture: Some("fixtures/reviews.json"),
      actor: Some("bot-reviewer"),
      problems: [],
    },
    work_config: @core.WorkspaceWorkConfig::defaults(),
    policy_rules: policy_cfg.all_rules(),
    catalog_products: None,
    authenticated_login: None,
    fixture: Some(fixture),
    problems: [],
  }
  let bot_report = @core.build_workspace_reviews_report(
    ws,
    bot_inputs,
    [],
    [],
    1_734_000_000_000L,
  )
  let adr_bot = bot_report.requests
    .iter()
    .find_first(r => r.id == "req-adr-08")
    .unwrap()
  assert_eq(adr_bot.independence.required_tier, 3)
  assert_true(adr_bot.independence.policy_enforced)
  assert_eq(adr_bot.independence.status, Failed)
  assert_false(adr_bot.can_respond)
  let bot_submit = @core.evaluate_submit_review_response(
    ws,
    bot_inputs,
    [],
    [],
    {
      workspace: { project: proj, workspace: ws, },
      request_id: "req-adr-08",
      expected_revision: "v4",
      idempotency_key: "key-bot-1",
      response_kind: Approve,
      note: "AI approval attempt",
    },
    1_734_000_000_000L,
  )
  assert_true(bot_submit is Immediate(AuthorityDenied(..)))

  // 2. Author Sam attempts self-approval -> AuthorityDenied
  let sam_inputs : @core.WorkspaceReviewsInputs = {
    ..bot_inputs,
    reviews_config: {
      reviews_fixture: Some("fixtures/reviews.json"),
      actor: Some("sam"),
      problems: [],
    },
  }
  let sam_submit = @core.evaluate_submit_review_response(
    ws,
    sam_inputs,
    [],
    [],
    {
      workspace: { project: proj, workspace: ws, },
      request_id: "req-adr-08",
      expected_revision: "v4",
      idempotency_key: "key-sam-1",
      response_kind: Approve,
      note: "Self approval",
    },
    1_734_000_000_000L,
  )
  assert_true(sam_submit is Immediate(AuthorityDenied(..)))

  // 3. Unknown author (ENG-99) reports Unverified (never Verified) and Informed ADR-05 lands in recent_notices
  let ada_inputs : @core.WorkspaceReviewsInputs = {
    ..bot_inputs,
    reviews_config: {
      reviews_fixture: Some("fixtures/reviews.json"),
      actor: Some("ada"),
      problems: [],
    },
  }
  let ada_report = @core.build_workspace_reviews_report(
    ws,
    ada_inputs,
    [],
    [],
    1_734_000_000_000L,
  )
  let eng99 = ada_report.requests
    .iter()
    .find_first(r => r.id == "req-eng-99")
    .unwrap()
  assert_eq(eng99.author, None)
  assert_eq(eng99.independence.status, Unverified)
  // Informed ADR-05 is in recent_notices, NOT in pending requests
  assert_true(
    ada_report.requests.iter().find_first(r => r.artifact_id == "ADR-05")
    is None,
  )
  assert_true(
    ada_report.recent_notices
    .iter()
    .any(n => n.artifact_id == "ADR-05" && n.summary == "No response needed"),
  )
  // Historical v3 approval on ADR-08 is preserved with is_historical = true and does not satisfy v4
  let adr_ada = ada_report.requests
    .iter()
    .find_first(r => r.id == "req-adr-08")
    .unwrap()
  assert_eq(adr_ada.decisions.length(), 1)
  assert_true(adr_ada.decisions[0].is_historical)
  assert_false(adr_ada.participation.satisfied)
}

///|
test "lost-reply Duplicate returns Duplicate even after revision advances, and JSONL tolerates torn trailing line" {
  let ws = @app.WorkspaceId("urn:mc:ws:demo-main-12345678")
  let proj = @app.ProjectId("urn:mc:proj:demo-12345678")
  let fixture = match @core.parse_reviews_fixture(sample_reviews_fixture_json) {
    Ok(f) => f
    Err(e) => fail(e)
  }
  let inputs : @core.WorkspaceReviewsInputs = {
    reviews_config: {
      reviews_fixture: Some("fixtures/reviews.json"),
      actor: Some("ada"),
      problems: [],
    },
    work_config: @core.WorkspaceWorkConfig::defaults(),
    policy_rules: [],
    catalog_products: None,
    authenticated_login: None,
    fixture: Some(fixture),
    problems: [],
  }
  // Persisted record from earlier revision v3 (fixture is now at v4!)
  let prior : @core.PersistedReviewResponse = {
    schema_version: 1,
    request_id: "req-adr-08",
    artifact_revision: "v3",
    policy_version: "pol-v2",
    idempotency_key: "key-v3-retry",
    actual_actor: "ada",
    actor_authority_kind: Configured,
    represented_principal: "ada",
    delegation_id: None,
    selection_reason: "Component architect approves ADR-08",
    authority_basis: "Direct role holder",
    response_kind: Approve,
    independence_verdict: Verified,
    independence_summary: "Verified",
    evaluated_tier: 1,
    verified_conditions: ["separate-actors"],
    held_roles: ["component-architect"],
    agent_evidence: None,
    note: "Approved v3",
    recorded_at_ms: 1_733_500_000_000L,
  }
  // Exact retry with key-v3-retry returns Duplicate (NOT StaleRevision!)
  let retry = @core.evaluate_submit_review_response(
    ws,
    inputs,
    [prior],
    [],
    {
      workspace: { project: proj, workspace: ws, },
      request_id: "req-adr-08",
      expected_revision: "v3",
      idempotency_key: "key-v3-retry",
      response_kind: Approve,
      note: "Approved v3",
    },
    1_734_000_000_000L,
  )
  assert_true(retry is Immediate(Duplicate(..)))

  // Different note with same key -> IdempotencyConflict
  let conflict = @core.evaluate_submit_review_response(
    ws,
    inputs,
    [prior],
    [],
    {
      workspace: { project: proj, workspace: ws, },
      request_id: "req-adr-08",
      expected_revision: "v3",
      idempotency_key: "key-v3-retry",
      response_kind: Approve,
      note: "Changed note",
    },
    1_734_000_000_000L,
  )
  assert_true(conflict is Immediate(IdempotencyConflict(..)))

  // Fresh key on stale revision v3 -> StaleRevision(expected="v4", received="v3")
  let stale = @core.evaluate_submit_review_response(
    ws,
    inputs,
    [prior],
    [],
    {
      workspace: { project: proj, workspace: ws, },
      request_id: "req-adr-08",
      expected_revision: "v3",
      idempotency_key: "key-brand-new",
      response_kind: Approve,
      note: "Stale submission",
    },
    1_734_000_000_000L,
  )
  assert_true(
    stale is Immediate(StaleRevision(expected="v4", received="v3", ..)),
  )

  // JSONL parser handles valid line + torn trailing line without crashing
  let raw_log = prior.to_jsonl_line() + "\n{\"schema_version\":1,\"truncated"
  let (parsed, problems) = @core.parse_reviews_history_jsonl(raw_log)
  assert_eq(parsed.length(), 1)
  assert_eq(parsed[0], prior)
  assert_eq(problems.length(), 1)
  assert_true(problems[0].contains("torn trailing line"))
}

///|
test "parse_reviews_fixture rejects invalid required_tier, unknown actor kind, unknown extra_conditions, and invalid quorum bounds" {
  // Invalid required_tier (number out of range / fractional / unknown string)
  assert_true(
    @core.parse_reviews_fixture(
      "{\"rules\":[{\"role\":\"Accountable\",\"target\":{\"kind\":\"person\",\"id\":\"ada\"},\"required_tier\":9}]}",
    )
    is Err(_),
  )
  assert_true(
    @core.parse_reviews_fixture(
      "{\"rules\":[{\"role\":\"Accountable\",\"target\":{\"kind\":\"person\",\"id\":\"ada\"},\"required_tier\":2.5}]}",
    )
    is Err(_),
  )
  assert_true(
    @core.parse_reviews_fixture(
      "{\"rules\":[{\"role\":\"Accountable\",\"target\":{\"kind\":\"person\",\"id\":\"ada\"},\"required_tier\":\"bogus\"}]}",
    )
    is Err(_),
  )
  // Unknown actor kind
  assert_true(
    @core.parse_reviews_fixture(
      "{\"directory\":{\"actors\":[{\"id\":\"ada\",\"kind\":\"robot\"}]}}",
    )
    is Err(_),
  )
  // Unknown extra condition
  assert_true(
    @core.parse_reviews_fixture(
      "{\"rules\":[{\"role\":\"Accountable\",\"target\":{\"kind\":\"person\",\"id\":\"ada\"},\"extra_conditions\":[\"mystery-check\"]}]}",
    )
    is Err(_),
  )
  // Invalid quorum required (0 / fractional / missing)
  assert_true(
    @core.parse_reviews_fixture(
      "{\"rules\":[{\"role\":\"Accountable\",\"target\":{\"kind\":\"person\",\"id\":\"ada\"},\"participation\":{\"kind\":\"quorum\",\"required\":0}}]}",
    )
    is Err(_),
  )
  assert_true(
    @core.parse_reviews_fixture(
      "{\"rules\":[{\"role\":\"Accountable\",\"target\":{\"kind\":\"person\",\"id\":\"ada\"},\"participation\":{\"kind\":\"quorum\",\"required\":1.5}}]}",
    )
    is Err(_),
  )
  // Empty role_combination required_roles
  assert_true(
    @core.parse_reviews_fixture(
      "{\"rules\":[{\"role\":\"Accountable\",\"target\":{\"kind\":\"person\",\"id\":\"ada\"},\"participation\":{\"kind\":\"role_combination\",\"required_roles\":[]}}]}",
    )
    is Err(_),
  )
}

///|
test "submit_review_response enforces single-boundary IdempotencyKey max length (256 accepted, 257 rejected)" {
  let ws = @app.WorkspaceId("urn:mc:ws:demo-main-12345678")
  let proj = @app.ProjectId("urn:mc:proj:demo-12345678")
  let fixture = match @core.parse_reviews_fixture(sample_reviews_fixture_json) {
    Ok(f) => f
    Err(e) => fail(e)
  }
  let inputs : @core.WorkspaceReviewsInputs = {
    reviews_config: {
      reviews_fixture: Some("fixtures/reviews.json"),
      actor: Some("ada"),
      problems: [],
    },
    work_config: @core.WorkspaceWorkConfig::defaults(),
    policy_rules: [],
    catalog_products: None,
    authenticated_login: None,
    fixture: Some(fixture),
    problems: [],
  }
  let key_256 = String::make(256, 'a')
  let key_257 = String::make(257, 'a')
  let ok_eval = @core.evaluate_submit_review_response(
    ws,
    inputs,
    [],
    [],
    {
      workspace: { project: proj, workspace: ws, },
      request_id: "req-adr-08",
      expected_revision: "v4",
      idempotency_key: key_256,
      response_kind: Approve,
      note: "256-char key ok",
    },
    1_734_000_000_000L,
  )
  guard ok_eval is Persist(persisted~, reply=Accepted(report~, ..)) else {
    fail("256-char idempotency key must be accepted")
  }
  assert_eq(persisted.idempotency_key, key_256)
  // Every accepted record MUST remain projectable into participation!
  let adr = report.requests
    .iter()
    .find_first(r => r.id == "req-adr-08")
    .unwrap()
  assert_true(adr.participation.satisfied)

  let bad_eval = @core.evaluate_submit_review_response(
    ws,
    inputs,
    [],
    [],
    {
      workspace: { project: proj, workspace: ws, },
      request_id: "req-adr-08",
      expected_revision: "v4",
      idempotency_key: key_257,
      response_kind: Approve,
      note: "257-char key rejected",
    },
    1_734_000_000_000L,
  )
  assert_true(bad_eval is Immediate(IdempotencyConflict(..)))
}
