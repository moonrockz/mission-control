///|
test "Campaign Overview renders Context Strip, XSS-safe Charter Markdown, Scope, Operations, Links, and safe navigation" {
  let base = @state.Model(
    surface=Browser,
    instance=try! @app.InstanceName("test"),
    primary_sidebar=Shown,
    window=Wide,
  )
  let detail : @camp.CampaignDetail = {
    summary: {
      id: "q1-auth",
      title: "Q1 Auth Hardening",
      root_path: "/tmp/q1-auth",
      write_mode: "local-commit",
      total_items: 2,
      active_items: 2,
      superseded_items: 0,
      needs_decision_count: 0,
      expiring_soon_count: 0,
      redacted_count: 1,
      unmatched_support_reports: 0,
      resurfaced_count: 0,
    },
    items: [],
    commitments: [],
    overview: {
      declared: true,
      summary: "Systematic review of auth and session boundaries.",
      status: "active",
      phase: "Wave 2 · Triage",
      owners: ["@alice", "@bob", "@carol"],
      window: {
        start: "2027-01-05",
        end: "2027-03-31",
        review_date: "2027-02-01",
      },
      effort_id: "q1-auth",
      charter_source_path: "CHARTER.md",
      charter_markdown: "# Charter\n\nSafe prose with <script>alert(1)</script> and [bad](javascript:alert(1)).",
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
        triage_policy: "Human decision required before fix PR.",
        skills: ["/explain-diff-html"],
      },
      links: [
        {
          kind: "roadmap",
          target_ref: "kb/plans:/security.md",
          label: "2027 Security Roadmap",
          status: "resolved",
          source: "declared",
          workspace_project: "",
          workspace_name: "",
          bundle_label: "kb/plans",
          document_path: "/security.md",
          target_id: "kb/plans:/security.md",
          archived: false,
          reason: "",
        },
        {
          kind: "automation",
          target_ref: "nightly-hunt-export",
          label: "Nightly Hunt Export",
          status: "resolved",
          source: "declared",
          workspace_project: "",
          workspace_name: "",
          bundle_label: "",
          document_path: "",
          target_id: "nightly-hunt-export",
          archived: false,
          reason: "",
        },
        {
          kind: "milestone",
          target_ref: "kb/plans:/missing.md",
          label: "Missing Milestone",
          status: "unresolved",
          source: "declared",
          workspace_project: "",
          workspace_name: "",
          bundle_label: "",
          document_path: "",
          target_id: "",
          archived: false,
          reason: "Not found in registered workspaces.",
        },
        {
          kind: "external",
          target_ref: "https://status.example.invalid/security",
          label: "Status Dashboard",
          status: "external",
          source: "declared",
          workspace_project: "",
          workspace_name: "",
          bundle_label: "",
          document_path: "",
          target_id: "",
          archived: false,
          reason: "",
        },
      ],
      live_matches: [
        {
          kind: "run",
          id: "q1-auth-wave-2",
          title: "q1-auth-wave-2",
          status: "campaign",
          workspace_project: "",
          workspace_name: "",
        },
      ],
      rollups: {
        by_stage: [{ stage: "approved", label: "Approved", count: 2, }],
        by_severity: [{ severity: "CRITICAL", count: 1, }],
        by_group: [{ name: "auth", count: 1, }],
        by_repo: [{ name: "org/auth-service", count: 1, }],
        other_groups_count: 0,
        other_repos_count: 0,
        sla: {
          overdue_count: 0,
          due_soon_count: 0,
          missing_expiry_count: 0,
          policy_overdue_count: 1,
          extensions_at_cap_count: 0,
          blocking_findings_count: 0,
          redacted_excluded_count: 1,
        },
        explain_diff_agent_configured: false,
        latest_commit: Some({
          sha_short: "a1b2c3d",
          committed_at: "2027-01-20T12:00:00Z",
          author_name: "Campaign Steward",
          subject: "triage(campaigns): update 2 items (HUNT-001, HUNT-002)",
          subject_redacted: false,
        }),
      },
      problems: [],
    },
    history: @camp.CampaignHistoryIndex::empty(),
    health: @camp.CampaignHealthReport::empty(),
  }
  // When needs_decision_count == 0, default sub-tab switches cleanly to Overview!
  let (m1, _) = @state.step(base, Campaigns(DetailLoaded(detail)))
  assert_eq(m1.campaigns.sub_tab, @state.CampaignsSubTab::OverviewSubTab)
  let html = view(m1, @cmd.Emit(_ => @cmd.none)).render_to_string()
  assert_true(html.contains("mc-camp-ctx-strip"))
  assert_true(html.contains("Wave 2"))
  assert_true(html.contains("@alice, @bob +1"))
  assert_true(html.contains("2027 Security Roadmap"))
  assert_true(html.contains("Missing Milestone"))
  assert_true(html.contains("Unresolved"))
  assert_true(html.contains("rel=\"noopener noreferrer\""))
  assert_true(html.contains("Scope — What's Included"))
  assert_true(html.contains("How It's Run"))
  assert_true(html.contains("Max 2 extensions (enforced)"))
  assert_true(html.contains("1 restricted item(s) excluded"))
  // XSS guard: raw `<script>` tag and `javascript:` href MUST NOT exist in rendered HTML!
  assert_false(html.contains("<script>"))
  assert_false(html.contains("href=\"javascript:"))
  // Clicking Automation context link bypasses `ProcessViewChosen` strip guard!
  let (m_auto, _) = @state.step(
    m1,
    Campaigns(OpenContextLink(detail.overview.links[1])),
  )
  assert_eq(m_auto.strip, @state.StripItem::Process)
  assert_eq(m_auto.process_view, @state.ProcessView::Automation)
  assert_eq(m_auto.campaigns.active_tab, false)
  // Clicking Roadmap context link switches to Delivery > Roadmaps
  let (m_rm, _) = @state.step(
    m1,
    Campaigns(OpenContextLink(detail.overview.links[0])),
  )
  assert_eq(m_rm.strip, @state.StripItem::Delivery)
  assert_eq(m_rm.campaigns.active_tab, false)
  assert_eq(m_rm.roadmap.roadmap, Some("kb/plans:/security.md"))
  // Clicking Unresolved link is a strict no-op
  let (m_unres, fx_unres) = @state.step(
    m1,
    Campaigns(OpenContextLink(detail.overview.links[2])),
  )
  assert_eq(m_unres, m1)
  assert_eq(fx_unres.length(), 0)
  // Clicking Hotspot bucket switches to Register filtered by bucket
  let (m_hot, _) = @state.step(
    m1,
    Campaigns(JumpToRegisterBucket(GroupByRepo, "org/auth-service")),
  )
  assert_eq(m_hot.campaigns.sub_tab, @state.CampaignsSubTab::RegisterSubTab)
  assert_eq(m_hot.campaigns.search_query, "org/auth-service")
}
