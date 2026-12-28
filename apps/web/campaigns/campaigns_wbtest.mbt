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
test "CampaignsSubTab supports ARIA arrow-key roving across Register and Commitments" {
  assert_eq(
    @state.CampaignsSubTab::RegisterSubTab.move_tab("ArrowRight"),
    Some(@state.CampaignsSubTab::CommitmentsSubTab),
  )
  assert_eq(
    @state.CampaignsSubTab::CommitmentsSubTab.move_tab("ArrowRight"),
    Some(@state.CampaignsSubTab::RegisterSubTab),
  )
  assert_eq(
    @state.CampaignsSubTab::RegisterSubTab.move_tab("ArrowLeft"),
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
