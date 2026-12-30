///|
test "CampaignOverview JSON round-trip and legacy CampaignDetail backwards compatibility" {
  let overview : CampaignOverview = {
    declared: true,
    summary: "Audit auth and session handling ahead of beta.",
    status: "active",
    phase: "Wave 2",
    owners: ["@alice", "@bob"],
    window: {
      start: "2027-01-05",
      end: "2027-03-31",
      review_date: "2027-02-01",
    },
    effort_id: "q1-auth",
    charter_source_path: "CHARTER.md",
    charter_markdown: "# Charter\n\nKeep auth boundaries crisp.",
    charter_has_frontmatter: false,
    charter_truncated: false,
    scope: {
      repos: ["org/auth-service"],
      surfaces: ["OAuth callback"],
      include_rules: ["src/auth/**"],
      exclude_rules: ["src/legacy/**"],
      sources: ["hunt-exporter-v3"],
      severity_policy: [
        { severity: "CRITICAL", sla_days: 7, action: "Immediate fix PR", },
      ],
    },
    operations: {
      cadence: "Weekly Tuesday triage",
      triage_policy: "Human decision before fix PR.",
      skills: ["/explain-diff-html"],
    },
    links: [
      {
        kind: "roadmap",
        target_ref: "kb/plans:/security.md",
        label: "2027 Security Roadmap",
        status: "resolved",
        source: "declared",
        workspace_project: "proj-1",
        workspace_name: "ws-1",
        bundle_label: "kb/plans",
        document_path: "/security.md",
        target_id: "kb/plans:/security.md",
        archived: false,
        reason: "",
      },
    ],
    live_matches: [
      {
        kind: "run",
        id: "run-1",
        title: "q1-auth-wave-2",
        status: "active",
        workspace_project: "proj-1",
        workspace_name: "ws-1",
      },
    ],
    rollups: CampaignOverviewRollups::empty(),
    problems: [],
  }
  let encoded = overview.to_json()
  let decoded : CampaignOverview = @json.from_json(encoded)
  assert_eq(decoded, overview)
  // Legacy CampaignDetail JSON omitting `overview` must parse cleanly.
  let legacy_json : Json = {
    "summary": {
      "id": "legacy-hunt",
      "title": "Legacy Hunt",
      "root_path": "/tmp/legacy",
      "write_mode": "local-commit",
      "total_items": 0,
      "active_items": 0,
      "superseded_items": 0,
      "needs_decision_count": 0,
      "expiring_soon_count": 0,
      "redacted_count": 0,
      "unmatched_support_reports": 0,
    },
    "items": [],
    "commitments": [],
  }
  let legacy_detail : CampaignDetail = @json.from_json(legacy_json)
  assert_eq(legacy_detail.summary.id, "legacy-hunt")
  assert_eq(legacy_detail.overview, CampaignOverview::empty())
}

///|
test "is_safe_http_url and is_safe_id_only_subject enforce strict security rules" {
  assert_true(is_safe_http_url("https://status.example.invalid/security"))
  assert_true(is_safe_http_url("http://localhost:8080/dashboard"))
  assert_false(is_safe_http_url("javascript:alert(1)"))
  assert_false(is_safe_http_url("data:text/html,<script>alert(1)</script>"))
  assert_false(is_safe_http_url("vbscript:msgbox(1)"))
  assert_false(is_safe_http_url("//evil.example.invalid/phish"))
  assert_false(is_safe_http_url("https://example.invalid/a b"))
  assert_false(is_safe_http_url(""))
  assert_true(
    is_safe_id_only_subject("triage(campaigns): update 1 item (HUNT-001)"),
  )
  assert_true(
    is_safe_id_only_subject(
      "triage(campaigns): update 8 items (HUNT-001, HUNT-002, +6 more)",
    ),
  )
  assert_true(is_safe_id_only_subject("triage(campaigns): update 0 items"))
  assert_false(
    is_safe_id_only_subject("fix: leak secret auth token title in commit"),
  )
  assert_false(
    is_safe_id_only_subject(
      "triage(campaigns): update 1 item (HUNT-001 secret title)",
    ),
  )
}

///|
test "compute_overview_rollups excludes redacted items from breakdowns and computes SLA boundaries" {
  let secret_sentinel = "TOP_SECRET_SENTINEL_9981"
  let redacted_item : CampaignItem = {
    id: "HUNT-SEC-1",
    rel_path: "items/HUNT-SEC-1.md",
    title: "REDACTED",
    redacted: true,
    access_request_url: "https://access.example.invalid/1",
    kind: "security",
    severity: "CRITICAL",
    tier: "CODE_VERIFIED",
    state: "needs_decision",
    stage: "needs_decision",
    group: secret_sentinel,
    repo: secret_sentinel,
    rank: 1,
    support_weight: 3,
    age_days: 99,
    fix_pr: "",
    merged_into: "",
    symptom: secret_sentinel,
    impact: "",
    proposed_fix: "",
    raw_body: "",
    fingerprint: "fp-sec",
    triage: TriageState::empty(),
    findings: [
      {
        rule_id: "security/redacted-lock",
        severity: "warning",
        message: "Locked",
        blocking: false,
      },
    ],
    needs_decision: true,
    fix_launch_allowed: false,
    pr_status: None,
    resurfaced: false,
    resurfaced_reason: "",
    locations: [],
    aging: None,
    live_runs: [],
    root_cause_id: "",
    root_cause_tier: "",
    defect_class: "",
    components: [],
  }
  let normal_item : CampaignItem = {
    id: "HUNT-002",
    rel_path: "items/HUNT-002.md",
    title: "Checkout timeout retry storm",
    redacted: false,
    access_request_url: "",
    kind: "bug",
    severity: "MAJOR",
    tier: "CONFIRMED",
    state: "needs_decision",
    stage: "needs_decision",
    group: "checkout",
    repo: "web-edge",
    rank: 2,
    support_weight: 1,
    age_days: 31,
    fix_pr: "",
    merged_into: "",
    symptom: "Retry storm.",
    impact: "",
    proposed_fix: "",
    raw_body: "",
    fingerprint: "fp-2",
    triage: TriageState::empty(),
    findings: [
      {
        rule_id: "hardening/accepted-risk-reason",
        severity: "error",
        message: "Missing reason",
        blocking: true,
      },
    ],
    needs_decision: true,
    fix_launch_allowed: true,
    pr_status: None,
    resurfaced: false,
    resurfaced_reason: "",
    locations: [],
    aging: None,
    live_runs: [],
    root_cause_id: "",
    root_cause_tier: "",
    defect_class: "",
    components: [],
  }
  let commitments : Array[CommitmentRow] = [
    {
      item_id: "HUNT-010",
      title: "Overdue item",
      redacted: false,
      kind: "accepted_risk",
      expires_on: "2027-01-10",
      owner: "alex",
      reason: "Behind flag",
      extended_count: 2,
      must_decide_again: true,
      pr_url: "",
      pr_status: None,
    },
    {
      item_id: "HUNT-011",
      title: "Due soon item",
      redacted: false,
      kind: "accepted_risk",
      expires_on: "2027-01-29",
      owner: "alex",
      reason: "Scheduled",
      extended_count: 1,
      must_decide_again: false,
      pr_url: "",
      pr_status: None,
    },
    {
      item_id: "HUNT-012",
      title: "Missing expiry",
      redacted: false,
      kind: "accepted_risk",
      expires_on: "",
      owner: "alex",
      reason: "Legacy",
      extended_count: 0,
      must_decide_again: false,
      pr_url: "",
      pr_status: None,
    },
  ]
  let scope : CampaignScope = {
    ..CampaignScope::empty(),
    severity_policy: [
      { severity: "CRITICAL", sla_days: 7, action: "Immediate", },
      { severity: "MAJOR", sla_days: 30, action: "Scheduled", },
    ],
  }
  let rollups = compute_overview_rollups(
    [redacted_item, normal_item],
    commitments,
    scope,
    "2027-01-15",
    explain_diff_agent_configured=true,
  )
  // Redacted sentinel MUST NEVER appear anywhere in serialized rollups JSON!
  let serialized = rollups.to_json().stringify()
  assert_false(serialized.contains(secret_sentinel))
  // Redacted item counted in stage total & redacted_excluded_count, NOT severity/repo/group/SLA
  assert_eq(rollups.sla.redacted_excluded_count, 1)
  assert_eq(rollups.sla.policy_overdue_count, 1)
  assert_eq(rollups.sla.overdue_count, 1)
  assert_eq(rollups.sla.due_soon_count, 1)
  assert_eq(rollups.sla.missing_expiry_count, 1)
  assert_eq(rollups.sla.extensions_at_cap_count, 1)
  assert_eq(rollups.sla.blocking_findings_count, 1)
  assert_eq(rollups.by_severity.length(), 1)
  assert_eq(rollups.by_severity[0].severity, "MAJOR")
  assert_eq(rollups.by_repo.length(), 1)
  assert_eq(rollups.by_repo[0].name, "web-edge")
  assert_eq(rollups.by_group.length(), 1)
  assert_eq(rollups.by_group[0].name, "checkout")
}
