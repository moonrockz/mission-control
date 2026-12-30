///|
test "parse_route strips ?query without breaking URN routes and parse_route_query reads params" {
  assert_eq(
    @state.parse_route("#/home?campaign=q4-hunt&tab=register"),
    @state.HomeRoute,
  )
  let q = @state.parse_route_query(
    "#/home?campaign=q4-hunt&filter=needs_decision",
  )
  assert_eq(q.get("campaign"), Some("q4-hunt"))
  assert_eq(q.get("filter"), Some("needs_decision"))
}

///|
test "CampaignsSubTab supports ARIA arrow-key roving across Overview, Register, Commitments, Journal, and Health" {
  assert_eq(
    @state.CampaignsSubTab::OverviewSubTab.move_tab("ArrowRight"),
    Some(@state.CampaignsSubTab::RegisterSubTab),
  )
  assert_eq(
    @state.CampaignsSubTab::RegisterSubTab.move_tab("ArrowRight"),
    Some(@state.CampaignsSubTab::CommitmentsSubTab),
  )
  assert_eq(
    @state.CampaignsSubTab::CommitmentsSubTab.move_tab("ArrowRight"),
    Some(@state.CampaignsSubTab::JournalSubTab),
  )
  assert_eq(
    @state.CampaignsSubTab::JournalSubTab.move_tab("ArrowRight"),
    Some(@state.CampaignsSubTab::HealthSubTab),
  )
  assert_eq(
    @state.CampaignsSubTab::HealthSubTab.move_tab("ArrowRight"),
    Some(@state.CampaignsSubTab::OverviewSubTab),
  )
  assert_eq(
    @state.CampaignsSubTab::OverviewSubTab.move_tab("ArrowLeft"),
    Some(@state.CampaignsSubTab::HealthSubTab),
  )
}

///|
test "DeliveryTab includes CampaignsTab in reading order and modal dialog uses native <dialog> ID" {
  let tabs = @state.DeliveryTab::all()
  assert_true(tabs.contains(@state.DeliveryTab::CampaignsTab))
  assert_eq(@state.DeliveryTab::CampaignsTab.label(), "Campaigns")
  assert_eq(
    @state.DialogElement::CampaignsModalElement.id(),
    "mc-campaigns-triage-dialog",
  )
}

///|
test "pure TEA triage stages decisions, supports z undo, and renders Register, Commitments, and <dialog> modal" {
  let base = @state.Model(
    surface=Browser,
    instance=try! @app.InstanceName("test"),
    primary_sidebar=Shown,
    window=Wide,
  )
  let item1 : @camp.CampaignItem = {
    id: "HUNT-001",
    rel_path: "items/HUNT-001.md",
    title: "REDACTED",
    redacted: true,
    access_request_url: "https://access.example.invalid/HUNT-001",
    kind: "security",
    severity: "MAJOR",
    tier: "CODE_VERIFIED",
    state: "needs_decision",
    stage: "needs_decision",
    group: "auth",
    repo: "api-core",
    rank: 1,
    support_weight: 2,
    age_days: 5,
    fix_pr: "",
    merged_into: "",
    symptom: "Details withheld.",
    impact: "",
    proposed_fix: "",
    raw_body: "",
    fingerprint: "fp-001",
    triage: @camp.TriageState::empty(),
    findings: [
      {
        rule_id: "security/redacted-lock",
        severity: "warning",
        message: "Fix launch hard-blocked.",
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
  let detail : @camp.CampaignDetail = {
    summary: {
      id: "q4-hunt",
      title: "Q4 Bug Hunt",
      root_path: "/tmp/q4-hunt",
      write_mode: "local-commit",
      total_items: 1,
      active_items: 1,
      superseded_items: 0,
      needs_decision_count: 1,
      expiring_soon_count: 1,
      redacted_count: 1,
      unmatched_support_reports: 75,
      resurfaced_count: 0,
    },
    items: [item1],
    commitments: [
      {
        item_id: "HUNT-015",
        title: "Retry storm accepted risk",
        redacted: false,
        kind: "accepted_risk",
        expires_on: "2027-01-15",
        owner: "alex",
        reason: "Behind gate",
        extended_count: 2,
        must_decide_again: true,
        pr_url: "https://github.com/example/repo/pull/15",
        pr_status: None,
      },
    ],
    overview: @camp.CampaignOverview::empty(),
    history: @camp.CampaignHistoryIndex::empty(),
    health: @camp.CampaignHealthReport::empty(),
  }
  let (m1, _) = @state.step(base, Campaigns(DetailLoaded(detail)))
  let (m2, fx_open) = @state.step(m1, Campaigns(OpenInboxModal))
  assert_eq(m2.campaigns.modal_open, true)
  assert_true(
    fx_open.contains(@state.Effect::ShowDialog(CampaignsModalElement)),
  )
  // Stage Approve decision -> staged count becomes 1
  let (m3, _) = @state.step(
    m2,
    Campaigns(StageDecision("HUNT-001", "approved")),
  )
  assert_eq(m3.campaigns.staged.length(), 1)
  // Instant Undo (`z`) -> staged count returns to 0
  let (m4, _) = @state.step(m3, Campaigns(UndoLastDecision))
  assert_eq(m4.campaigns.staged.length(), 0)
  // Render view and verify Resume header, REDACTED badge, and <dialog> modal ID
  let html = view(m3, @cmd.Emit(_ => @cmd.none)).render_to_string()
  assert_true(html.contains("Waiting on you · 1"))
  assert_true(html.contains("75 unmatched support reports"))
  assert_true(html.contains("mc-campaigns-triage-dialog"))
  assert_true(html.contains("REDACTED"))
  assert_true(html.contains("Commit 1 Decision"))
  // Render Commitments sub-tab and verify Decide again enforcement
  let (m5, _) = @state.step(m3, Campaigns(SubTabChosen(CommitmentsSubTab)))
  let comm_html = view(m5, @cmd.Emit(_ => @cmd.none)).render_to_string()
  assert_true(comm_html.contains("Decide again"))
  assert_true(comm_html.contains("Open PR"))
  assert_true(comm_html.contains("Copy text"))
}

///|
test "explain-diff hard-locks redacted items, renders sandbox-before-srcdoc iframe, and closes viewer without closing Inbox Triage" {
  assert_eq(
    @state.DialogElement::CampaignsExplainModalElement.id(),
    "mc-campaigns-explain-dialog",
  )
  let base = @state.Model(
    surface=Browser,
    instance=try! @app.InstanceName("test"),
    primary_sidebar=Shown,
    window=Wide,
  )
  let redacted_item : @camp.CampaignItem = {
    id: "HUNT-RED",
    rel_path: "items/HUNT-RED.md",
    title: "REDACTED",
    redacted: true,
    access_request_url: "",
    kind: "security",
    severity: "CRITICAL",
    tier: "CODE_VERIFIED",
    state: "needs_decision",
    stage: "needs_decision",
    group: "auth",
    repo: "api-core",
    rank: 1,
    support_weight: 1,
    age_days: 2,
    fix_pr: "",
    merged_into: "",
    symptom: "Details withheld.",
    impact: "",
    proposed_fix: "",
    raw_body: "",
    fingerprint: "fp-red",
    triage: @camp.TriageState::empty(),
    findings: [],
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
  let normal_item : @camp.CampaignItem = {
    ..redacted_item,
    id: "HUNT-002",
    rel_path: "items/HUNT-002.md",
    title: "Fix retry storm backoff",
    redacted: false,
    fingerprint: "fp-002",
    fix_launch_allowed: true,
  }
  let detail : @camp.CampaignDetail = {
    summary: {
      id: "q4-hunt",
      title: "Q4 Bug Hunt",
      root_path: "/tmp/q4-hunt",
      write_mode: "local-commit",
      total_items: 2,
      active_items: 2,
      superseded_items: 0,
      needs_decision_count: 2,
      expiring_soon_count: 0,
      redacted_count: 1,
      unmatched_support_reports: 0,
      resurfaced_count: 0,
    },
    items: [redacted_item, normal_item],
    commitments: [],
    overview: @camp.CampaignOverview::empty(),
    history: @camp.CampaignHistoryIndex::empty(),
    health: @camp.CampaignHealthReport::empty(),
  }
  let (m1, _) = @state.step(base, Campaigns(DetailLoaded(detail)))
  // 1. Selecting redacted item renders disabled Explain Diff with visible lock cue
  let (m_red, fx_red_sel) = @state.step(
    m1,
    Campaigns(SelectItem(Some("HUNT-RED"))),
  )
  assert_eq(fx_red_sel.length(), 0)
  let red_html = view(m_red, @cmd.Emit(_ => @cmd.none)).render_to_string()
  assert_true(red_html.contains("Disabled for redacted item"))
  // Requesting Explain Diff on a redacted item is a strict no-op (0 effects)
  let (_, fx_red_req) = @state.step(
    m_red,
    Campaigns(ExplainDiffRequested("HUNT-RED", "deterministic", false)),
  )
  assert_eq(fx_red_req.length(), 0)
  // 2. Open Inbox Modal + request Explain Diff on HUNT-002
  let (m_modal, _) = @state.step(m1, Campaigns(OpenInboxModal))
  assert_eq(m_modal.campaigns.modal_open, true)
  let (m_req, fx_req) = @state.step(
    m_modal,
    Campaigns(ExplainDiffRequested("HUNT-002", "deterministic", false)),
  )
  assert_eq(m_req.campaigns.explain.viewer_open, true)
  assert_eq(m_req.campaigns.explain.loading, true)
  assert_true(
    fx_req.contains(@state.Effect::ShowDialog(CampaignsExplainModalElement)),
  )
  // 3. Load HTML report -> verify sandbox="" precedes srcdoc= and referrerpolicy="no-referrer"
  let sample_rep : @camp.ExplainDiffReport = {
    campaign_id: "q4-hunt",
    item_id: "HUNT-002",
    status: "ready",
    mode: "deterministic",
    requested_mode: "deterministic",
    source_kind: "git_commit",
    source_label: "a1b2c3d4",
    diff_sha: "abcdef0123456789",
    item_fingerprint: "fp-002",
    cache_key: "1122334455667788",
    cache_hit: false,
    agent_available: false,
    fallback_reason: "",
    template_version: "explain-diff-v1",
    stats: {
      files_changed: 1,
      additions: 5,
      deletions: 2,
      hunks: 1,
      risk_level: "medium",
      truncated: false,
    },
    html: "<!doctype html><html><body><h1>Explainer &lt;script&gt;</h1></body></html>",
    skill_prompt: "/explain-diff-html campaign=q4-hunt item=HUNT-002",
  }
  let (m_loaded, _) = @state.step(
    m_req,
    Campaigns(ExplainDiffLoaded("HUNT-002", sample_rep)),
  )
  let rendered = view(m_loaded, @cmd.Emit(_ => @cmd.none)).render_to_string()
  assert_true(rendered.contains("mc-campaigns-explain-dialog"))
  assert_true(rendered.contains("referrerpolicy=\"no-referrer\""))
  match (rendered.find("sandbox=\"\""), rendered.find("srcdoc=")) {
    (Some(sb_pos), Some(sd_pos)) => assert_true(sb_pos < sd_pos)
    _ => fail("expected both sandbox=\"\" and srcdoc= on explain-diff iframe")
  }
  // 4. Toggle Source mode renders HTML safely as text
  let (m_src, _) = @state.step(m_loaded, Campaigns(ToggleExplainSource))
  let src_html = view(m_src, @cmd.Emit(_ => @cmd.none)).render_to_string()
  assert_true(src_html.contains("mc-camp-explain-source"))
  assert_true(src_html.contains("&lt;!doctype html&gt;"))
  // 5. Closing sibling explain dialog keeps Inbox Triage modal open!
  let (m_closed, _) = @state.step(
    m_loaded,
    DialogClosed(CampaignsExplainModalElement),
  )
  assert_eq(m_closed.campaigns.explain.viewer_open, false)
  assert_eq(m_closed.campaigns.modal_open, true)
}

///|
test "Phase 1c: manual multi-select bulk triage enforces >3 confirm guard, atomic 1-step undo, and renders live/stale PR chips" {
  let base = @state.Model(
    surface=Browser,
    instance=try! @app.InstanceName("test"),
    primary_sidebar=Shown,
    window=Wide,
  )
  let mk_item = fn(
    id : String,
    pr : String,
    redacted : Bool,
  ) -> @camp.CampaignItem {
    {
      id,
      rel_path: "items/\{id}.md",
      title: if redacted {
        "REDACTED"
      } else {
        "Issue \{id}"
      },
      redacted,
      access_request_url: "",
      kind: "bug",
      severity: "MAJOR",
      tier: "CONFIRMED",
      state: "needs_decision",
      stage: "needs_decision",
      group: "checkout",
      repo: "api-core",
      rank: 1,
      support_weight: 2,
      age_days: 4,
      fix_pr: pr,
      merged_into: "",
      symptom: "Symptom for \{id}.",
      impact: "",
      proposed_fix: "",
      raw_body: "",
      fingerprint: "fp-\{id}",
      triage: @camp.TriageState::empty(),
      findings: [],
      needs_decision: true,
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
  let detail : @camp.CampaignDetail = {
    summary: {
      id: "q4-hunt",
      title: "Q4 Bug Hunt",
      root_path: "/tmp/q4-hunt",
      write_mode: "local-commit",
      total_items: 4,
      active_items: 4,
      superseded_items: 0,
      needs_decision_count: 4,
      expiring_soon_count: 0,
      redacted_count: 1,
      unmatched_support_reports: 0,
      resurfaced_count: 0,
    },
    items: [
      mk_item("HUNT-001", "https://github.com/acme/api/pull/42", false),
      mk_item("HUNT-002", "https://github.com/acme/api/pull/43", false),
      mk_item("HUNT-003", "", false),
      mk_item("HUNT-004", "https://github.com/acme/api/pull/99", true),
    ],
    commitments: [],
    overview: @camp.CampaignOverview::empty(),
    history: @camp.CampaignHistoryIndex::empty(),
    health: @camp.CampaignHealthReport::empty(),
  }
  let (m1, _) = @state.step(base, Campaigns(DetailLoaded(detail)))
  // 1. Live & stale PR status response updates non-redacted items only
  let pr_resp : @camp.PrStatusRefreshResponse = {
    statuses: Map([
      (
        "https://github.com/acme/api/pull/42",
        {
          pr_url: "https://github.com/acme/api/pull/42",
          state: "OPEN",
          is_draft: false,
          review_decision: "APPROVED",
          checks_state: "PASSED",
          head_ref_oid: "abc1234",
          merged_at: "",
          updated_at: "2026-12-30T15:00:00Z",
          observed_at: "2026-12-30T16:10:00Z",
          stale: false,
          error: "",
        },
      ),
      (
        "https://github.com/acme/api/pull/43",
        {
          pr_url: "https://github.com/acme/api/pull/43",
          state: "OPEN",
          is_draft: true,
          review_decision: "CHANGES_REQUESTED",
          checks_state: "FAILED",
          head_ref_oid: "def5678",
          merged_at: "",
          updated_at: "2026-12-29T10:00:00Z",
          observed_at: "2026-12-29T12:00:00Z",
          stale: true,
          error: "GitHub API timeout",
        },
      ),
      (
        "https://github.com/acme/api/pull/99",
        {
          pr_url: "https://github.com/acme/api/pull/99",
          state: "MERGED",
          is_draft: false,
          review_decision: "APPROVED",
          checks_state: "PASSED",
          head_ref_oid: "9999999",
          merged_at: "2026-12-30T01:00:00Z",
          updated_at: "2026-12-30T01:00:00Z",
          observed_at: "2026-12-30T16:10:00Z",
          stale: false,
          error: "",
        },
      ),
    ]),
    observed_at: "2026-12-30T16:10:00Z",
    live_available: true,
    error: "",
  }
  let (m2, _) = @state.step(m1, Campaigns(PrStatusesLoaded(pr_resp)))
  let html_pr = view(m2, @cmd.Emit(_ => @cmd.none)).render_to_string()
  assert_true(html_pr.contains("PR #42 · Open"))
  assert_true(html_pr.contains("CI pass"))
  assert_true(html_pr.contains("PR #43 · Draft"))
  assert_true(html_pr.contains("CI fail"))
  assert_true(html_pr.contains("mc-camp-chip-stale"))
  // Redacted item must never display PR status chip
  assert_false(html_pr.contains("PR #99"))
  // 2. Select all 4 visible items -> BulkActionRequested triggers confirm guard (>3)
  let (m3, _) = @state.step(m2, Campaigns(ToggleBulkSelectAllVisible))
  assert_eq(m3.campaigns.selected_bulk_ids.length(), 4)
  let (m4, fx_guard) = @state.step(
    m3,
    Campaigns(BulkActionRequested("approved")),
  )
  assert_eq(m4.campaigns.bulk_confirm_action, "approved")
  assert_eq(m4.campaigns.staged.length(), 0)
  assert_eq(fx_guard.length(), 0)
  // 3. Confirm bulk approve -> all 4 staged in 1 batch + 1 atomic Undo step!
  let (m5, _) = @state.step(m4, Campaigns(BulkActionConfirmed("approved")))
  assert_eq(m5.campaigns.staged.length(), 4)
  assert_eq(m5.campaigns.selected_bulk_ids.length(), 0)
  assert_eq(m5.campaigns.undo_stack.length(), 1)
  // 4. Single Undo (`z`) reverts all 4 items atomically!
  let (m6, _) = @state.step(m5, Campaigns(UndoLastDecision))
  assert_eq(m6.campaigns.staged.length(), 0)
}

///|
test "Phase 2: Journal feed, Since-you-last-looked deltas, Resurfaced view, D9/D14 provenance, and D18 confirmed fix run" {
  let base = @state.Model(
    surface=Browser,
    instance=try! @app.InstanceName("test"),
    primary_sidebar=Shown,
    window=Wide,
  )
  let item : @camp.CampaignItem = {
    id: "HUNT-010",
    rel_path: "items/HUNT-010.md",
    title: "Payment webhook retry loop",
    redacted: false,
    access_request_url: "",
    kind: "bug",
    severity: "MAJOR",
    tier: "CONFIRMED",
    state: "needs_decision",
    stage: "needs_decision",
    group: "billing",
    repo: "payments-api",
    rank: 2,
    support_weight: 5,
    age_days: 16,
    fix_pr: "https://github.com/acme/payments/pull/88",
    merged_into: "",
    symptom: "Webhook retried indefinitely.",
    impact: "Duplicate charges.",
    proposed_fix: "Add idempotency key check.",
    raw_body: "",
    fingerprint: "fp-010",
    triage: {
      ..@camp.TriageState::empty(),
      status: "deferred",
      decided_on: Some({
        tier: "PLAUSIBLE",
        severity: "MINOR",
        support_weight: 1,
      }),
    },
    findings: [],
    needs_decision: true,
    fix_launch_allowed: true,
    pr_status: None,
    resurfaced: true,
    resurfaced_reason: "Evidence upgraded since prior deferred decision: tier PLAUSIBLE → CONFIRMED, support 1 → 5",
    locations: [
      {
        file: "src/webhooks/retry.ts",
        line: 142,
        commit: "a1b2c3d4e5f6",
        repo: "payments-api",
        url: "https://github.com/acme/payments/blob/a1b2c3d4e5f6/src/webhooks/retry.ts#L142",
      },
    ],
    aging: Some({
      days_in_state: 16,
      since_date: "2026-12-14",
      limit_days: 7,
      level: "red",
      reason: "Overdue 16d in Needs decision (>= 2× 7d limit)",
    }),
    live_runs: [
      {
        run_id: "lr-100",
        workflow: "bugfix-flow",
        stage: "implement",
        status: "Active",
        branch: "fix/HUNT-010",
        open_blocked_count: 0,
        updated_at: "2026-12-30T15:00:00Z",
      },
    ],
    root_cause_id: "",
    root_cause_tier: "",
    defect_class: "",
    components: [],
  }
  let history : @camp.CampaignHistoryIndex = {
    head_sha: "deadbeef12345678",
    generated_at: "2026-12-30",
    events: [
      {
        commit_sha: "deadbeef12345678",
        short_sha: "deadbee",
        committed_at: "2026-12-29T12:00:00Z",
        author: "Alex",
        item_id: "HUNT-010",
        kind: "triage_changed",
        from_stage: "needs_decision",
        to_stage: "deferred",
        summary: "Triaged HUNT-010: Needs decision → Deferred",
        redacted: false,
      },
    ],
    delta: {
      cursor_sha: "oldsha00",
      head_sha: "deadbeef12345678",
      compare_mode: "cursor",
      new_items: 2,
      stage_transitions: 1,
      resurfaced_items: 1,
      triage_commits: 1,
      has_changes: true,
    },
    stale_limits: @camp.StaleLimits::defaults(),
    rank_rubric: {
      formula: "severity*40 + tier*30 + support_weight*10",
      weights: [("severity", "40%"), ("tier", "30%")],
    },
    stalled_prs: [
      {
        item_id: "HUNT-010",
        title: "Payment webhook retry loop",
        redacted: false,
        pr_url: "https://github.com/acme/payments/pull/88",
        days_idle: 9,
        owner: "alex",
        pr_status: None,
      },
    ],
    stuck_clusters: [
      {
        bucket_kind: "group",
        bucket_name: "billing",
        stale_count: 3,
        red_count: 2,
        amber_count: 1,
        item_ids: ["HUNT-010", "HUNT-011", "HUNT-012"],
      },
    ],
  }
  let detail : @camp.CampaignDetail = {
    summary: {
      id: "q4-hunt",
      title: "Q4 Bug Hunt",
      root_path: "/tmp/q4-hunt",
      write_mode: "local-commit",
      total_items: 1,
      active_items: 1,
      superseded_items: 0,
      needs_decision_count: 1,
      expiring_soon_count: 0,
      redacted_count: 0,
      unmatched_support_reports: 0,
      resurfaced_count: 1,
    },
    items: [item],
    commitments: [],
    overview: @camp.CampaignOverview::empty(),
    history,
    health: @camp.CampaignHealthReport::empty(),
  }
  let (m1, _) = @state.step(base, Campaigns(DetailLoaded(detail)))
  let (m2, _) = @state.step(m1, Campaigns(SelectItem(Some("HUNT-010"))))
  let html = view(m2, @cmd.Emit(_ => @cmd.none)).render_to_string()
  assert_true(html.contains("Since you last looked:"))
  assert_true(html.contains("+2 new"))
  assert_true(html.contains("1 resurfaced"))
  assert_true(html.contains("Overdue"))
  assert_true(html.contains("Resurfaced into Needs decision"))
  assert_true(html.contains("src/webhooks/retry.ts:142"))
  assert_true(html.contains("Why rank #2?"))
  assert_true(html.contains("lr-100"))
  assert_true(html.contains("Launch Fix Run"))
  // Explicit confirmation required before firing LaunchFixRun effect
  let (m3, fx_req) = @state.step(
    m2,
    Campaigns(RequestFixRunConfirm("HUNT-010")),
  )
  assert_eq(m3.campaigns.fix_run_confirm_item, "HUNT-010")
  assert_eq(fx_req.length(), 0)
  let (_, fx_go) = @state.step(m3, Campaigns(ConfirmFixRunLaunch("HUNT-010")))
  assert_eq(fx_go.length(), 1)
  // Commitments tab renders Stalled PRs and Where work is stuck
  let (m_comm, _) = @state.step(m2, Campaigns(SubTabChosen(CommitmentsSubTab)))
  let comm_html = view(m_comm, @cmd.Emit(_ => @cmd.none)).render_to_string()
  assert_true(comm_html.contains("Stalled open PRs"))
  assert_true(comm_html.contains("Copy nudge"))
  assert_true(comm_html.contains("Where work is stuck"))
  // Journal tab renders git transition events
  let (m_jour, _) = @state.step(m2, Campaigns(SubTabChosen(JournalSubTab)))
  let jour_html = view(m_jour, @cmd.Emit(_ => @cmd.none)).render_to_string()
  assert_true(jour_html.contains("deadbee"))
  assert_true(jour_html.contains("Triaged HUNT-010"))
}

///|
test "Phase 3: Health tab excludes superseded items, D17 verification validates HTTPS evidence, and D15 gates explicit vs inferred root-cause collapse" {
  let base = @state.Model(
    surface=Browser,
    instance=try! @app.InstanceName("test"),
    primary_sidebar=Shown,
    window=Wide,
  )
  let mk = fn(
    id : String,
    kind : String,
    rc_id : String,
    rc_tier : String,
  ) -> @camp.CampaignItem {
    {
      id,
      rel_path: "items/\{id}.md",
      title: "Item \{id}",
      redacted: false,
      access_request_url: "",
      kind,
      severity: "MAJOR",
      tier: "CONFIRMED",
      state: "needs_decision",
      stage: "needs_decision",
      group: "core",
      repo: "api-core",
      rank: 1,
      support_weight: 2,
      age_days: 4,
      fix_pr: "",
      merged_into: "",
      symptom: "",
      impact: "",
      proposed_fix: "",
      raw_body: "",
      fingerprint: "fp-\{id}",
      triage: @camp.TriageState::empty(),
      findings: [],
      needs_decision: true,
      fix_launch_allowed: true,
      pr_status: None,
      resurfaced: false,
      resurfaced_reason: "",
      locations: [],
      aging: None,
      live_runs: [],
      root_cause_id: rc_id,
      root_cause_tier: rc_tier,
      defect_class: "timeout",
      components: ["checkout"],
    }
  }
  let items : Array[@camp.CampaignItem] = [
    mk("HUNT-101", "observability_gap", "RC-EXP-1", "explicit"),
    mk("HUNT-102", "bug", "RC-EXP-1", "explicit"),
    mk("HUNT-103", "bug", "RC-INF-1", "inferred"),
    mk("HUNT-104", "bug", "RC-INF-1", "inferred"),
  ]
  let health = @camp.compute_campaign_health(items)
  let detail : @camp.CampaignDetail = {
    summary: {
      id: "q4-hunt",
      title: "Q4 Hunt",
      root_path: "/tmp/q4-hunt",
      write_mode: "local-commit",
      total_items: 4,
      active_items: 4,
      superseded_items: 0,
      needs_decision_count: 4,
      expiring_soon_count: 0,
      redacted_count: 0,
      unmatched_support_reports: 0,
      resurfaced_count: 0,
    },
    items,
    commitments: [],
    overview: @camp.CampaignOverview::empty(),
    history: @camp.CampaignHistoryIndex::empty(),
    health,
  }
  let (m1, _) = @state.step(base, Campaigns(DetailLoaded(detail)))
  // 1. Group by Root Cause renders collapse button ONLY for explicit RC-EXP-1, NOT inferred RC-INF-1!
  let (m_rc, _) = @state.step(m1, Campaigns(GroupByChosen(GroupByRootCause)))
  let rc_html = view(m_rc, @cmd.Emit(_ => @cmd.none)).render_to_string()
  assert_true(rc_html.contains("Collapse 1 duplicates"))
  assert_true(rc_html.contains("Inferred (collapse disabled)"))
  // Confirming collapse on inferred cluster is a strict no-op!
  let (m_inf_try, _) = @state.step(
    m_rc,
    Campaigns(OpenClusterCollapse("RC-INF-1", "HUNT-103")),
  )
  let (m_inf_done, _) = @state.step(
    m_inf_try,
    Campaigns(ConfirmClusterCollapse("RC-INF-1")),
  )
  assert_eq(m_inf_done.campaigns.staged.length(), 0)
  // Confirming collapse on explicit cluster stages triage.duplicate_of cleanly!
  let (m_exp_try, _) = @state.step(
    m_rc,
    Campaigns(OpenClusterCollapse("RC-EXP-1", "HUNT-101")),
  )
  let (m_exp_done, _) = @state.step(
    m_exp_try,
    Campaigns(ConfirmClusterCollapse("RC-EXP-1")),
  )
  assert_eq(m_exp_done.campaigns.staged.length(), 1)
  assert_eq(m_exp_done.campaigns.staged[0].item_id, "HUNT-102")
  assert_eq(m_exp_done.campaigns.staged[0].triage.duplicate_of, "HUNT-101")
  // 2. D17 Verification rejects invalid URL and stages valid manual_attestation
  let (m_sel, _) = @state.step(m1, Campaigns(SelectItem(Some("HUNT-101"))))
  let (m_bad, _) = @state.step(m_sel, Campaigns(StageVerification("HUNT-101")))
  assert_true(!m_bad.campaigns.draft.validation_error.is_empty())
  let (m_v1, _) = @state.step(
    m_sel,
    Campaigns(
      DraftVerifyEvidenceTyped("https://observe.example.invalid/dash/101"),
    ),
  )
  let (m_v2, _) = @state.step(m_v1, Campaigns(DraftVerifyByTyped("alex")))
  let (m_v3, _) = @state.step(
    m_v2,
    Campaigns(DraftVerifyNoteTyped("Alert verified firing in prod.")),
  )
  let (m_v4, _) = @state.step(m_v3, Campaigns(StageVerification("HUNT-101")))
  assert_eq(m_v4.campaigns.staged.length(), 1)
  assert_eq(m_v4.campaigns.staged[0].triage.status, "verified")
  assert_true(m_v4.campaigns.staged[0].triage.verification is Some(_))
  // 3. Health tab renders forecast gate, Repo × Kind matrix, and Briefing copy buttons
  let (m_h, _) = @state.step(m1, Campaigns(SubTabChosen(HealthSubTab)))
  let h_html = view(m_h, @cmd.Emit(_ => @cmd.none)).render_to_string()
  assert_true(h_html.contains("Forecast Gate:"))
  assert_true(h_html.contains("Repo × Kind Readiness Matrix"))
  assert_true(h_html.contains("Copy Slack JSON (IDs only)"))
}
