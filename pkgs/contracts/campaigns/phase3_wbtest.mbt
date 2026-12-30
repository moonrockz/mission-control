///|
test "Phase 3 contracts: compute_campaign_health excludes superseded items, gates forecast < 30, validates D17 verification, and redaction-safe Slack briefing omits titles" {
  let mk = fn(
    id : String,
    kind : String,
    state : String,
    merged_into : String,
    redacted : Bool,
    verified : Bool,
  ) -> CampaignItem {
    let ver : VerificationAttestation? = if verified {
      Some({
        method_: "manual_attestation",
        validation_evidence: "https://observe.example.invalid/dash/1",
        verified_by: "alex",
        verified_at: "2026-12-30",
        deploy_sha: "abc1234",
        note: "Confirmed alert firing in staging.",
      })
    } else {
      None
    }
    {
      id,
      rel_path: "items/\{id}.md",
      title: if redacted {
        "REDACTED"
      } else {
        "Secret-free title \{id}"
      },
      redacted,
      access_request_url: "",
      kind,
      severity: "MAJOR",
      tier: "CONFIRMED",
      state,
      stage: stage_of(state),
      group: "core",
      repo: "api-core",
      rank: 1,
      support_weight: 2,
      age_days: 5,
      fix_pr: "",
      merged_into,
      symptom: "",
      impact: "",
      proposed_fix: "",
      raw_body: "",
      fingerprint: "fp-\{id}",
      triage: { ..TriageState::empty(), verification: ver, },
      findings: [],
      needs_decision: state == "needs_decision",
      fix_launch_allowed: !redacted,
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
  }
  let items : Array[CampaignItem] = [
    mk("HUNT-001", "bug", "resolved", "", false, true),
    mk("HUNT-002", "observability_gap", "resolved", "", false, false),
    mk("HUNT-003", "security", "needs_decision", "", true, false),
    // Superseded items MUST be excluded from real_closures!
    mk("HUNT-004", "bug", "superseded", "HUNT-001", false, false),
    mk("HUNT-005", "bug", "closed", "HUNT-001", false, false),
  ]
  let health = compute_campaign_health(items)
  assert_eq(health.active_total, 3)
  assert_eq(health.superseded_excluded, 2)
  assert_eq(health.real_closures, 2)
  assert_eq(health.verified_closures, 1)
  assert_eq(health.open_active, 1)
  assert_eq(health.forecast_eligible, false)
  assert_true(health.forecast_message.contains("2 / 30"))
  // Per-kind verification validation rejects non-HTTPS URLs & missing note
  let bad_ver : VerificationAttestation = {
    method_: "manual_attestation",
    validation_evidence: "javascript:alert(1)",
    verified_by: "",
    verified_at: "",
    deploy_sha: "",
    note: "",
  }
  let errs = validate_verification(bad_ver)
  assert_true(errs.length() >= 3)
  // Redaction-safe Slack briefing carries IDs & counts ONLY (zero titles!)
  let detail : CampaignDetail = {
    summary: {
      id: "q4-hunt",
      title: "Q4 Hunt",
      root_path: "/tmp/q4-hunt",
      write_mode: "local-commit",
      total_items: 5,
      active_items: 3,
      superseded_items: 2,
      needs_decision_count: 1,
      expiring_soon_count: 0,
      redacted_count: 1,
      unmatched_support_reports: 75,
      resurfaced_count: 0,
    },
    items,
    commitments: [],
    overview: CampaignOverview::empty(),
    history: CampaignHistoryIndex::empty(),
    health,
  }
  let briefing = build_campaign_briefing(detail)
  let slack_json = format_briefing_slack_json(briefing)
  assert_true(slack_json.contains("HUNT-003"))
  assert_true(slack_json.contains("2 superseded excluded"))
  assert_false(slack_json.contains("Secret-free title"))
  // Round-trip JSON
  let decoded : CampaignBriefing = @json.from_json(briefing.to_json())
  assert_eq(decoded, briefing)
}
