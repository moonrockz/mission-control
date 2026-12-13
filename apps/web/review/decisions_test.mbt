// View tests for Wave 7 Task 3.2: Delivery -> Review `Decision & DRY` views
// (`Finding`, `Compare source`, `Scoring rules`, unconfigured fallback, and
// independent review hold alongside a high advisory DRY score).

///|
fn decision_view_ws() -> @app.WorkspaceId {
  @app.WorkspaceId("urn:mc:ws:w-00000001") catch {
    _ => abort("valid ws id")
  }
}

///|
fn decision_view_report(
  configured_dry~ : Bool = true,
  allow~ : Bool = false,
) -> @app.WorkspaceDecisionReport {
  let ws = decision_view_ws()
  let replay : @app.DecisionReplayEvidence = {
    policy_id: "mc.decisions/0.1.0",
    policy_digest: "sha256:0000999900009999000099990000999900009999000099990000999900009999",
    input_digest: "sha256:aaaa1111aaaa1111aaaa1111aaaa1111aaaa1111aaaa1111aaaa1111aaaa1111",
    canonical_input_json: "{\"workspace\":\"northwind\"}",
    allow,
    advisory_only_dry: true,
    mandatory_checks: [
      {
        name: "reviews.required",
        rego_rule: "data.mc.decisions.reviews_complete",
        passed: allow,
        mandatory: true,
        detail: if allow {
          "Approved by distinct accountable reviewer."
        } else {
          "Waiting on required accountable approval."
        },
      },
    ],
    advisory_checks: [
      {
        name: "dry.advisory",
        rego_rule: "data.mc.decisions.dry_advisory",
        passed: true,
        mandatory: false,
        detail: "Score 96/100 (report-only; never blocks).",
      },
    ],
    blocking_reasons: if allow {
      []
    } else {
      ["Required independent review approval is still pending"]
    },
    advisory_reasons: [],
    reviews_summary: {
      configured: true,
      problem_count: 0,
      required_count: 1,
      satisfied_count: if allow {
        1
      } else {
        0
      },
      pending_count: if allow {
        0
      } else {
        1
      },
      blocked_count: 0,
      approvals_complete: allow,
      effective_tier: 2,
      missing_approvals: if allow {
        []
      } else {
        ["ADR-08 (Accountable)"]
      },
    },
  }
  let dry : @app.DryDecisionSummary? = if configured_dry {
    Some({
      change_score: Some(96),
      score_complete: true,
      coverage: "full",
      advisory_only: true,
      rubric: {
        version: "dry-rubric/0.1",
        body: 45,
        signature: 20,
        visibility: 10,
        dependency: 10,
        targets: 5,
        compatible: 10,
        debit: 4,
        require_references: true,
      },
      dimensions: [
        {
          name: "Change reuse",
          status: Assessed(
            points=96,
            max_points=100,
            detail="1 low-impact copy candidate found.",
          ),
        },
        {
          name: "Unchanged repository debt",
          status: NotAssessed(
            reason="Pre-existing copies never penalize this change.",
          ),
        },
      ],
      findings: [
        {
          id: "dry-copy-1",
          status: "advisory",
          title: "Reuse existing invoice formatter",
          explanation: "Both modules format invoice totals identically.",
          action: "Reuse shared helper",
          match_confidence: 91,
          reuse_confidence: 88,
          debit: 4,
          candidate_site: {
            file: "pkgs/billing/new_fmt.mbt",
            name: "format_total",
            revision: "worktree",
            start_line: 14,
            end_line: 15,
            start_offset: 0,
            end_offset: 50,
            caller_count: Some(1),
            reference_coverage: "full",
            snippet_lines: [
              {
                line_number: 14,
                text: "fn format_total(cents : Int) -> String {",
                highlighted: true,
              },
              {
                line_number: 15,
                text: "  \"$\" + cents.to_string()",
                highlighted: true,
              },
            ],
            snippet_note: None,
          },
          target_site: {
            file: "pkgs/shared/money.mbt",
            name: "format_money",
            revision: "main",
            start_line: 4,
            end_line: 5,
            start_offset: 0,
            end_offset: 50,
            caller_count: Some(6),
            reference_coverage: "full",
            snippet_lines: [
              {
                line_number: 4,
                text: "fn format_money(cents : Int) -> String {",
                highlighted: true,
              },
              {
                line_number: 5,
                text: "  \"$\" + cents.to_string()",
                highlighted: true,
              },
            ],
            snippet_note: None,
          },
          evidence_bullets: ["Identical currency rounding and prefix rules."],
          contrary_facts: [],
          missing_checks: [],
          contributions: [
            {
              factor: "body",
              points: 45,
              max_points: 45,
              detail: "Exact rounding sequence",
            },
          ],
        },
      ],
      missing: [],
      diagnostic: None,
    })
  } else {
    None
  }
  {
    workspace: ws,
    configured_dry,
    configured_reviews: true,
    dry_report: dry,
    items: [
      {
        item_id: "urn:mc:intent:invoice-cleanup",
        slug: "invoice-cleanup",
        title: "Invoice cleanup",
        stage: "review",
        replay,
      },
    ],
    workspace_replay: replay,
    problems: [],
  }
}

///|
fn decision_view_model(
  report : @app.WorkspaceDecisionReport,
  sub_tab~ : @state.DecisionSubTab = Finding,
) -> @state.Model raise {
  let project = @app.ProjectId("urn:mc:proj:p-00000001")
  let ws : @app.Workspace = {
    id: decision_view_ws(),
    name: @app.WorkspaceName("main"),
    path: "/code/northwind",
    position: OnLine(
      line=@app.LineName("main"),
      revision=@app.RevisionId("0123456789abcdef0123456789abcdef01234567"),
    ),
    backend: @app.BackendId::git(),
    folder: Present,
    opened: None,
  }
  let mut model = @state.Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    window=Wide,
  )
  for
    msg in [
      @state.ConnectionChanged(Connected),
      HashChanged(ProjectRoute(project)),
      WorkspacesListed(
        project,
        Populated(@app.WorkspaceSet([ws], default_id=ws.id)),
      ),
      ReviewSurfaceChosen(ReviewDecision),
      DecisionLoaded(ws.id, 1, report),
      DecisionSubTabChosen(sub_tab),
    ] {
    model = @state.step(model, msg).0
  }
  model
}

///|
let decision_no_emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)

///|
test "Finding view shows high advisory DRY score alongside independent review hold" {
  let model = decision_view_model(
    decision_view_report(configured_dry=true, allow=false),
    sub_tab=Finding,
  )
  let html = whole_html(@review.live_decision_surface(model, decision_no_emit))
  assert_true(html.contains("Reuse existing invoice formatter"))
  assert_true(html.contains("96"))
  assert_true(html.contains("Hold"))
  assert_true(
    html.contains("Required independent review approval is still pending"),
  )
  assert_true(html.contains("Compare source"))
  assert_true(html.contains("Scoring rules"))
}

///|
test "Compare source view renders side-by-side line-numbered snapshot snippets" {
  let model = decision_view_model(
    decision_view_report(configured_dry=true, allow=false),
    sub_tab=CompareSource,
  )
  let html = whole_html(@review.live_decision_surface(model, decision_no_emit))
  assert_true(html.contains("pkgs/billing/new_fmt.mbt"))
  assert_true(html.contains("pkgs/shared/money.mbt"))
  assert_true(html.contains("format_total"))
  assert_true(html.contains("format_money"))
}

///|
test "Scoring rules view shows live Rego replay digests, checks, and honest rubric dimensions" {
  let model = decision_view_model(
    decision_view_report(configured_dry=true, allow=false),
    sub_tab=ScoringRules,
  )
  let html = whole_html(@review.live_decision_surface(model, decision_no_emit))
  assert_true(html.contains("mc.decisions/0.1.0"))
  assert_true(html.contains("sha256:00009999"))
  assert_true(html.contains("sha256:aaaa1111"))
  assert_true(html.contains("Unchanged repository debt"))
  assert_true(html.contains("Pre-existing copies never penalize this change."))
}

///|
test "Unconfigured DRY workspace falls back honestly without fake scores while preserving Rego replay" {
  let model = decision_view_model(
    decision_view_report(configured_dry=false, allow=true),
    sub_tab=Finding,
  )
  let html = whole_html(@review.live_decision_surface(model, decision_no_emit))
  assert_true(
    html.contains("not configured") || html.contains("Not configured"),
  )
  assert_true(html.contains("Allow"))
}
