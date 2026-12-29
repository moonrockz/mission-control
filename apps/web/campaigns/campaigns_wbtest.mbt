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
test "CampaignsSubTab supports ARIA arrow-key roving across Overview, Register, and Commitments" {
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
    Some(@state.CampaignsSubTab::OverviewSubTab),
  )
  assert_eq(
    @state.CampaignsSubTab::OverviewSubTab.move_tab("ArrowLeft"),
    Some(@state.CampaignsSubTab::CommitmentsSubTab),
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
    },
    items: [item1],
    commitments: [
      {
        item_id: "HUNT-015",
        title: "Retry storm accepted risk",
        redacted: false,
        kind: "accepted_risk",
        expires_on: "2027-01-15",
        owner: "jeff",
        reason: "Behind gate",
        extended_count: 2,
        must_decide_again: true,
        pr_url: "https://github.com/example/repo/pull/15",
      },
    ],
    overview: @camp.CampaignOverview::empty(),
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
    },
    items: [redacted_item, normal_item],
    commitments: [],
    overview: @camp.CampaignOverview::empty(),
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
