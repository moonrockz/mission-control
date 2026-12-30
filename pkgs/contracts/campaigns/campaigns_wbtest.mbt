///|
/// Builds a synthetic redacted 191-item campaign fixture matching the benchmark
/// distribution (175 active, 16 superseded, 14 Needs decision, 12 redacted,
/// 75 unmatched support reports, and >50 total rule findings with zero cap).
fn synthetic_191_campaign() -> CampaignDetail {
  let items : Array[CampaignItem] = []
  let commitments : Array[CommitmentRow] = []
  let mut needs_decision_count = 0
  let mut superseded_items = 0
  let mut redacted_count = 0
  let mut expiring_soon_count = 0
  for i = 1; i <= 191; i = i + 1 {
    let id = "HUNT-" + i.to_string().pad_start(3, '0')
    let is_superseded = i > 175
    let is_redacted = i <= 12
    let is_needs_decision = !is_superseded && i <= 14
    let is_expiring = !is_superseded && i >= 15 && i <= 20
    if is_superseded {
      superseded_items = superseded_items + 1
    }
    if is_redacted {
      redacted_count = redacted_count + 1
    }
    if is_needs_decision {
      needs_decision_count = needs_decision_count + 1
    }
    if is_expiring {
      expiring_soon_count = expiring_soon_count + 1
    }
    let state = if is_superseded {
      "superseded"
    } else if is_needs_decision {
      "needs_decision"
    } else if is_expiring {
      "accepted_risk"
    } else {
      "approved"
    }
    let extended_count = if i == 15 { 2 } else if is_expiring { 1 } else { 0 }
    let triage : TriageState = if is_expiring {
      {
        status: "accepted_risk",
        owner: "alex",
        jira_key: "",
        duplicate_of: "",
        reason: "Mitigated behind feature gate until Q1 migration",
        expires_on: "2027-01-0" + (i - 14).to_string(),
        extended_count,
        decided_on: Some({
          tier: "CONFIRMED",
          severity: "MAJOR",
          support_weight: 1,
        }),
        verification: None,
      }
    } else {
      TriageState::empty()
    }
    let findings : Array[RuleFinding] = [
      {
        rule_id: "hardening/provenance",
        severity: "info",
        message: "Verified item provenance for \{id}",
        blocking: false,
      },
    ]
    if is_redacted {
      findings.push({
        rule_id: "security/redacted-lock",
        severity: "warning",
        message: "Redacted item: fix-agent launch is hard-blocked.",
        blocking: false,
      })
    }
    let title = if is_redacted {
      "REDACTED"
    } else {
      "Synthetic finding \{id} in checkout flow"
    }
    let item : CampaignItem = {
      id,
      rel_path: "items/\{id}.md",
      title,
      redacted: is_redacted,
      access_request_url: if is_redacted {
        "https://access.example.invalid/request/\{id}"
      } else {
        ""
      },
      kind: if i % 4 == 0 {
        "observability"
      } else {
        "bug"
      },
      severity: if i <= 71 {
        "MAJOR"
      } else {
        "MINOR"
      },
      tier: if i <= 106 {
        "CODE_VERIFIED"
      } else if i <= 188 {
        "CONFIRMED"
      } else {
        "PLAUSIBLE"
      },
      state,
      stage: stage_of(state),
      group: if i % 2 == 0 {
        "billing"
      } else {
        "checkout"
      },
      repo: if i % 3 == 0 {
        "api-core"
      } else {
        "web-edge"
      },
      rank: i,
      support_weight: if i <= 21 {
        2
      } else {
        0
      },
      age_days: i % 45,
      fix_pr: if i >= 21 && i <= 30 {
        "https://github.com/example/repo/pull/\{i}"
      } else {
        ""
      },
      merged_into: if is_superseded {
        "HUNT-001"
      } else {
        ""
      },
      symptom: "Observed intermittent retry storm on \{id}.",
      impact: "Latency spike on checkout path.",
      proposed_fix: "Bound retry backoff with jitter.",
      raw_body: "## Symptom\nObserved intermittent retry storm on \{id}.",
      fingerprint: "sha256-fixture-\{id}",
      triage,
      findings,
      needs_decision: is_needs_decision,
      fix_launch_allowed: !is_redacted,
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
    items.push(item)
    if is_expiring {
      commitments.push({
        item_id: id,
        title,
        redacted: is_redacted,
        kind: "accepted_risk",
        expires_on: triage.expires_on,
        owner: triage.owner,
        reason: triage.reason,
        extended_count,
        must_decide_again: extended_count >= max_risk_extensions,
        pr_url: "",
        pr_status: None,
      })
    }
  }
  {
    summary: {
      id: "synthetic-2026-q4",
      title: "Q4 Checkout & Billing Bug Hunt",
      root_path: "/fixtures/synthetic-2026-q4",
      write_mode: "local-commit",
      total_items: items.length(),
      active_items: items.length() - superseded_items,
      superseded_items,
      needs_decision_count,
      expiring_soon_count,
      redacted_count,
      unmatched_support_reports: 75,
      resurfaced_count: 0,
    },
    items,
    commitments,
    overview: CampaignOverview::empty(),
    history: CampaignHistoryIndex::empty(),
    health: CampaignHealthReport::empty(),
  }
}

///|
test "synthetic 191-item fixture preserves all items, 14 queue, 12 redacted, and >50 findings" {
  let detail = synthetic_191_campaign()
  assert_eq(detail.summary.total_items, 191)
  assert_eq(detail.summary.active_items, 175)
  assert_eq(detail.summary.superseded_items, 16)
  assert_eq(detail.summary.needs_decision_count, 14)
  assert_eq(detail.summary.redacted_count, 12)
  assert_eq(detail.summary.unmatched_support_reports, 75)
  assert_eq(detail.items.length(), 191)
  // Verify NO 50-finding truncation cap across items
  let mut total_findings = 0
  for item in detail.items {
    total_findings = total_findings + item.findings.length()
    if item.redacted {
      assert_eq(item.fix_launch_allowed, false)
    } else {
      assert_eq(item.fix_launch_allowed, true)
    }
  }
  assert_true(total_findings > 191)
  // JSON round-trip preserves full 191-item detail
  let roundtrip : CampaignDetail = @json.from_json(detail.to_json())
  assert_eq(roundtrip.items.length(), 191)
  assert_eq(roundtrip.summary.needs_decision_count, 14)
  assert_eq(roundtrip.commitments.length(), 6)
}

///|
test "validate_decision enforces accepted_risk reason, expiry, and <=2 extension cap" {
  let detail = synthetic_191_campaign()
  let item = detail.items[14] // HUNT-015, extended_count == 2
  // Missing reason & expiry rejected
  let bad_risk : TriageState = {
    ..TriageState::empty(),
    status: "accepted_risk",
  }
  let errs1 = validate_decision(item, bad_risk)
  assert_eq(errs1.length(), 2)
  // Attempting 3rd extension forces "Decide again"
  let third_ext : TriageState = {
    ..item.triage,
    extended_count: 3,
    reason: "Just two more weeks",
  }
  let errs2 = validate_decision(item, third_ext, is_extension=true)
  assert_eq(errs2.length(), 1)
  assert_true(errs2[0].contains("Decide again"))
  // Valid accepted_risk within cap passes
  let ok_risk : TriageState = {
    ..TriageState::empty(),
    status: "accepted_risk",
    reason: "Scheduled for next release window",
    expires_on: "2027-02-01",
    extended_count: 2,
  }
  assert_eq(validate_decision(item, ok_risk).length(), 0)
  // Duplicate uses human-owned triage.duplicate_of and rejects self-reference
  let self_dup : TriageState = {
    ..TriageState::empty(),
    status: "duplicate",
    duplicate_of: item.id,
  }
  assert_eq(validate_decision(item, self_dup).length(), 1)
  let valid_dup : TriageState = {
    ..TriageState::empty(),
    status: "duplicate",
    duplicate_of: "HUNT-001",
  }
  assert_eq(validate_decision(item, valid_dup).length(), 0)
}

///|
test "format_id_only_commit_subject emits IDs only and never leaks titles" {
  let s1 = format_id_only_commit_subject(["HUNT-001", "HUNT-002", "HUNT-001"])
  assert_eq(s1, "triage(campaigns): update 2 items (HUNT-001, HUNT-002)")
  let many = format_id_only_commit_subject([
    "HUNT-001", "HUNT-002", "HUNT-003", "HUNT-004", "HUNT-005", "HUNT-006", "HUNT-007",
    "HUNT-008",
  ])
  assert_eq(
    many, "triage(campaigns): update 8 items (HUNT-001, HUNT-002, HUNT-003, HUNT-004, HUNT-005, HUNT-006, +2 more)",
  )
}

///|
test "evidence snapshot upgrade detection triggers staleness resurfacing" {
  let snap : EvidenceSnapshot = {
    tier: "PLAUSIBLE",
    severity: "MINOR",
    support_weight: 0,
  }
  assert_eq(snap.is_upgraded_by("PLAUSIBLE", "MINOR", 0), false)
  assert_eq(snap.is_upgraded_by("CONFIRMED", "MINOR", 0), true)
  assert_eq(snap.is_upgraded_by("PLAUSIBLE", "MAJOR", 0), true)
  assert_eq(snap.is_upgraded_by("PLAUSIBLE", "MINOR", 3), true)
}
