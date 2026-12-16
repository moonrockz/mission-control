// View tests for Wave 7 Task 3.2: Delivery -> Review `Delivery checks` views
// (`Results`, `Repeated code`, `Compare source`, unconfigured fallback, and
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
        name: "DRY Review Decision Requested",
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
  sub_tab~ : @state.DecisionSubTab = Results,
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
fn checks_html(
  report : @app.WorkspaceDecisionReport,
  sub_tab : @state.DecisionSubTab,
) -> String raise {
  whole_html(
    @review.live_decision_surface(
      decision_view_model(report, sub_tab~),
      decision_no_emit,
    ),
  )
}

///|
fn assert_in_order(html : String, texts : Array[String]) -> Unit raise {
  let mut from = 0
  for text in texts {
    guard html[from:].find(text) is Some(at) else {
      fail("`\{text}` is not after the text before it")
    }
    from += at + text.length()
  }
}

///|
test "Results has the checks that did not pass, the other checks, the advice and the digests in this order" {
  let held = decision_view_report(configured_dry=true, allow=false)
  let check = held.items[0].replay.mandatory_checks[0]
  let replay = {
    ..held.items[0].replay,
    mandatory_checks: [
      { ..check, name: "Scorecard Floor", passed: true, detail: "Score 100.", },
      { ..check, name: "Review Approvals", },
    ],
    blocking_reasons: ["Review Approvals: \{check.detail}"],
  }
  let html = checks_html(
    { ..held, items: [{ ..held.items[0], replay, }], },
    Results,
  )
  assert_in_order(html, [
    "Can this change be delivered, and does it repeat existing code?",
    "Results",
    "Repeated code",
    "Compare source",
    "Required checks",
    "Hold",
    "1 of 2 did not pass",
    "Review Approvals",
    check.detail,
    "Scorecard Floor",
    "Pass",
    "Advice",
    "DRY, do not repeat yourself",
    "DRY Review Decision Requested",
    "Decision replay",
    "mc.decisions/0.1.0",
    "sha256:00009999",
    "sha256:aaaa1111",
    "DRY score",
    "96 out of 100",
    "Change reuse",
    "96 / 100",
    "Unchanged repository debt",
    "Pre-existing copies never penalize this change.",
    "Not assessed",
  ])
  // The row has the reason, so no list repeats it.
  assert_eq(times(html, check.detail), 1)
}

///|
test "each tab has the words of DRY at its first use" {
  let report = decision_view_report(configured_dry=true, allow=false)
  for tab in [@state.DecisionSubTab::Results, RepeatedCode] {
    let html = checks_html(report, tab)
    guard html.find("DRY") is Some(at) else { fail("no DRY in \{tab.label()}") }
    assert_true(html[at:].has_prefix("DRY, do not repeat yourself"))
  }
}

///|
test "a snapshot that did not load is not called a missing snapshot" {
  let report = {
    ..decision_view_report(configured_dry=false, allow=true),
    configured_dry: true,
    problems: ["fixtures/dry-snapshot.json: not found"],
  }
  let html = checks_html(report, RepeatedCode)
  assert_true(html.contains("The snapshot could not be loaded"))
  assert_false(html.contains("not checked in this workspace"))
  assert_true(
    checks_html(report, Results).contains("The snapshot could not be loaded"),
  )
}

///|
test "a failed load is announced below the name of the screen" {
  let mut model = decision_view_model(
    decision_view_report(configured_dry=true, allow=true),
  )
  guard model.active_workspace_id() is Some(ws) else { fail("no workspace") }
  for
    msg in [
      @state.DecisionRefreshRequested,
      DecisionFailed(ws, 2, "the server stopped"),
    ] {
    model = @state.step(model, msg).0
  }
  let html = whole_html(@review.live_decision_surface(model, decision_no_emit))
  assert_in_order(html, [
    "Invoice cleanup", "role=\"alert\"", "the server stopped", "Required checks",
  ])
}

///|
test "the landing entry counts the changes on hold when there are several" {
  let held = decision_view_report(configured_dry=true, allow=false)
  let item = held.items[0]
  let allowed = {
    ..item,
    slug: "other",
    item_id: "urn:mc:intent:other",
    replay: { ..item.replay, allow: true, },
  }
  let entry = (items : ReadOnlyArray[@app.ItemDecisionReplay]) => {
    whole_html(
      @review.live_view(
        @state.step(
          decision_view_model({ ..held, items, }),
          ReviewSurfaceChosen(ReviewLanding),
        ).0,
        { workspace: held.workspace, items: [], specs: [], diagnostics: [], },
        Structured,
        decision_no_emit,
      ),
    )
  }
  assert_true(entry([item, allowed]).contains("1 of 2 changes on hold"))
  assert_true(entry([item]).contains(">Hold<"))
  assert_true(entry([allowed, allowed]).contains(">Allow<"))
}

///|
test "Results shows a reason that no check has" {
  let html = checks_html(
    decision_view_report(configured_dry=true, allow=false),
    Results,
  )
  assert_true(
    html.contains("Required independent review approval is still pending"),
  )
}

///|
test "Repeated code shows the finding, its confidence and factors, and that the advice does not change a hold" {
  let html = checks_html(
    decision_view_report(configured_dry=true, allow=false),
    RepeatedCode,
  )
  assert_in_order(html, [
    "Reuse existing invoice formatter", "pkgs/billing/new_fmt.mbt", "pkgs/shared/money.mbt",
    "How the confidence was counted", "Exact rounding sequence", "45 / 45", "Compare source",
    "DRY, do not repeat yourself", "96 out of 100", "Advice only", "Match confidence",
    "91/100", "Reuse confidence", "88/100", "Result of the required checks", "Hold",
    "Explain the score",
  ])
}

///|
test "Compare source view renders side-by-side line-numbered snapshot snippets" {
  let html = checks_html(
    decision_view_report(configured_dry=true, allow=false),
    CompareSource,
  )
  assert_true(html.contains("pkgs/billing/new_fmt.mbt"))
  assert_true(html.contains("pkgs/shared/money.mbt"))
  assert_true(html.contains("format_total"))
  assert_true(html.contains("format_money"))
}

///|
test "a workspace without a DRY snapshot has complete results and no score" {
  let report = decision_view_report(configured_dry=false, allow=true)
  let results = checks_html(report, Results)
  assert_in_order(results, [
    "Required checks", "Allow", "1 of 1 passed", "Advice", "Repeated code is not checked in this workspace.",
    "Decision replay",
  ])
  let repeated = checks_html(report, RepeatedCode)
  assert_true(repeated.contains("Repeated code is not checked"))
  for html in [results, repeated] {
    assert_false(html.contains("out of 100"))
  }
}
