// Whitebox state tests for Wave 7 Task 3.1:
// - Per-workspace `decision.epochs` guards stale out-of-order replies
// - `DecisionFailed` preserves last report and does not auto-retry
// - `TodayOpenWorkDecision` navigates to Delivery -> Review (`ReviewDecision`),
//   activates the requested sub-tab, and sets `return_to_today_work`
// - Keyboard roving focus (`DecisionSubTabMoved`) updates active sub-tab and
//   emits `FocusElementId(tab.tab_id())`
// - Item and finding selection stay bounded to the active report

///|
fn sample_decision_replay(allow~ : Bool = false) -> @app.DecisionReplayEvidence {
  {
    policy_id: "mc.decisions/0.1.0",
    policy_digest: "sha256:0000000000000000000000000000000000000000000000000000000000000001",
    input_digest: "sha256:1111111111111111111111111111111111111111111111111111111111111111",
    canonical_input_json: "{\"workspace\":\"w1\"}",
    allow,
    advisory_only_dry: true,
    mandatory_checks: [
      {
        name: "reviews.required",
        rego_rule: "data.mc.decisions.reviews_complete",
        passed: allow,
        mandatory: true,
        detail: if allow {
          "All required approvals recorded."
        } else {
          "1 required review approval still pending."
        },
      },
    ],
    advisory_checks: [
      {
        name: "dry.advisory",
        rego_rule: "data.mc.decisions.dry_advisory",
        passed: true,
        mandatory: false,
        detail: "Change score 92/100 (report-only; never blocks).",
      },
    ],
    blocking_reasons: if allow {
      []
    } else {
      ["Pending independent review approval"]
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
}

///|
fn sample_dry_summary(
  change_score~ : Int32? = Some(92),
  finding_ids~ : ReadOnlyArray[String] = ["dry-1", "dry-2"],
) -> @app.DryDecisionSummary {
  let findings : Array[@app.DryFindingDetail] = []
  for fid in finding_ids {
    findings.push({
      id: fid,
      status: "advisory",
      title: "Shared parser helper (\{fid})",
      explanation: "Duplicated parsing loop across two packages.",
      action: "Extract shared helper",
      match_confidence: 88,
      reuse_confidence: 85,
      debit: 8,
      candidate_site: {
        file: "pkgs/a/parser.mbt",
        name: "parse_header",
        revision: "worktree",
        start_line: 10,
        end_line: 11,
        start_offset: 0,
        end_offset: 40,
        caller_count: Some(1),
        reference_coverage: "full",
        snippet_lines: [
          {
            line_number: 10,
            text: "fn parse_header(s : String) -> String {",
            highlighted: true,
          },
          { line_number: 11, text: "  s.trim()", highlighted: true, },
        ],
        snippet_note: None,
      },
      target_site: {
        file: "pkgs/b/parser.mbt",
        name: "parse_header_v1",
        revision: "main",
        start_line: 20,
        end_line: 21,
        start_offset: 0,
        end_offset: 42,
        caller_count: Some(4),
        reference_coverage: "full",
        snippet_lines: [
          {
            line_number: 20,
            text: "fn parse_header_v1(s : String) -> String {",
            highlighted: true,
          },
          { line_number: 21, text: "  s.trim()", highlighted: true, },
        ],
        snippet_note: None,
      },
      evidence_bullets: ["Matching token walk and boundary checks."],
      contrary_facts: [],
      missing_checks: [],
      contributions: [
        {
          factor: "body",
          points: 40,
          max_points: 45,
          detail: "Shared control flow",
        },
      ],
    })
  }
  {
    change_score,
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
      debit: 8,
      require_references: true,
    },
    dimensions: [
      {
        name: "Change reuse",
        status: Assessed(
          points=92,
          max_points=100,
          detail="Measured directly from snapshot diff.",
        ),
      },
    ],
    findings: ReadOnlyArray::from_array(findings),
    missing: [],
    diagnostic: None,
  }
}

///|
fn sample_decision_report(
  workspace : @app.WorkspaceId,
  allow~ : Bool = false,
  configured_dry~ : Bool = true,
) -> @app.WorkspaceDecisionReport {
  let replay = sample_decision_replay(allow~)
  {
    workspace,
    configured_dry,
    configured_reviews: true,
    dry_report: if configured_dry {
      Some(sample_dry_summary())
    } else {
      None
    },
    items: [
      {
        item_id: "urn:mc:intent:explain-and-replay-decisions",
        slug: "explain-and-replay-decisions",
        title: "Explain and replay decisions",
        stage: "review",
        replay,
      },
      {
        item_id: "urn:mc:intent:second-change",
        slug: "second-change",
        title: "Second change",
        stage: "review",
        replay: sample_decision_replay(allow=true),
      },
    ],
    workspace_replay: replay,
    problems: [],
  }
}

///|
fn decision_test_view() -> (TestView, @app.Workspace) raise {
  let view = TestView(strip=Delivery)
  view.send(ConnectionChanged(Connected))
  view.reply("app_info", info())
  let proj = registered_project(1, "/code/p1")
  view.send(ProjectsListed([proj]))
  view.send(HashChanged(ProjectRoute(id(1))))
  let ws = sample_workspace(1, "ws-1", "/code/p1", branch="main")
  view.send(
    WorkspacesListed(
      id(1),
      Populated(@app.WorkspaceSet([ws], default_id=ws.id)),
    ),
  )
  (view, ws)
}

///|
test "per-workspace decision epoch guards stale replies and DecisionFailed preserves last report without auto-retry" {
  let (view, ws) = decision_test_view()
  assert_eq(view.model.decision_epoch(ws.id), 0)
  assert_true(view.model.decision_load(ws.id) is None)

  view.send(ReviewSurfaceChosen(ReviewDecision))
  assert_eq(view.model.decision_epoch(ws.id), 1)
  assert_true(view.model.decision_load(ws.id) is Some(DecisionWaiting(1, None)))

  let r1 = sample_decision_report(ws.id, allow=false)
  view.send(DecisionLoaded(ws.id, 1, r1))
  assert_true(view.model.decision_load(ws.id) is Some(DecisionReady(1, _)))
  assert_eq(
    view.model.selected_decision_item_slug(),
    Some("explain-and-replay-decisions"),
  )
  assert_eq(view.model.selected_decision_finding_id(), Some("dry-1"))

  view.send(DecisionRefreshRequested)
  assert_eq(view.model.decision_epoch(ws.id), 2)
  assert_true(
    view.model.decision_load(ws.id) is Some(DecisionWaiting(2, Some(_))),
  )

  let stale = sample_decision_report(ws.id, allow=true)
  view.send(DecisionLoaded(ws.id, 1, stale))
  assert_true(
    view.model.decision_load(ws.id) is Some(DecisionWaiting(2, Some(_))),
  )

  let (m_after_fail, eff_fail) = step(
    view.model,
    DecisionFailed(ws.id, 2, "network timeout"),
  )
  assert_eq(eff_fail.length(), 0)
  assert_true(
    m_after_fail.decision_load(ws.id)
    is Some(DecisionFailed(2, "network timeout", Some(_))),
  )
  let (_, eff_reenter) = step(m_after_fail, ReviewSurfaceChosen(ReviewDecision))
  assert_false(
    eff_reenter.iter().any(e => e is Call(ReadWorkspaceDecision(_, _))),
  )
}

///|
test "TodayOpenWorkDecision opens Delivery ReviewDecision on requested sub-tab and sets Today return bar" {
  let (view, ws) = decision_test_view()
  view.send(HashChanged(HomeRoute))
  assert_eq(view.model.strip, Home)

  view.send(TodayOpenWorkDecision(id(1), ws.id, "PR-42", CompareSource))
  assert_eq(view.model.strip, Delivery)
  assert_eq(view.model.review_surface, ReviewDecision)
  assert_eq(view.model.decision.sub_tab, CompareSource)
  assert_eq(view.model.return_to_today_work, Some("PR-42"))
  assert_eq(view.model.decision_epoch(ws.id), 1)

  view.send(ReturnToFocusedTodayWork)
  assert_eq(view.model.strip, Home)
  assert_eq(view.model.return_to_today_work, None)
}

///|
test "DecisionSubTabMoved shifts active sub-tab and emits matching FocusElementId" {
  let (view, _) = decision_test_view()
  view.send(ReviewSurfaceChosen(ReviewDecision))
  assert_eq(view.model.decision.sub_tab, Results)

  let (m1, eff1) = step(view.model, DecisionSubTabMoved(CompareSource))
  assert_eq(m1.decision.sub_tab, CompareSource)
  assert_true(eff1.iter().any(e => e == FocusElementId(CompareSource.tab_id())))

  let (m2, eff2) = step(m1, DecisionSubTabMoved(RepeatedCode))
  assert_eq(m2.decision.sub_tab, RepeatedCode)
  assert_true(eff2.iter().any(e => e == FocusElementId(RepeatedCode.tab_id())))

  let (m3, eff3) = step(m2, DecisionSubTabMoved(Results))
  assert_eq(m3.decision.sub_tab, Results)
  assert_true(eff3.iter().any(e => e == FocusElementId(Results.tab_id())))
}

///|
test "DecisionItemSelected and DecisionFindingSelected update active selections cleanly" {
  let (view, ws) = decision_test_view()
  view.send(ReviewSurfaceChosen(ReviewDecision))
  view.send(DecisionLoaded(ws.id, 1, sample_decision_report(ws.id)))
  view.send(DecisionItemSelected(Some("second-change")))
  view.send(DecisionFindingSelected("dry-2"))
  assert_eq(view.model.selected_decision_item_slug(), Some("second-change"))
  assert_eq(view.model.selected_decision_finding_id(), Some("dry-2"))
}

///|
test "late current-epoch decision reply for workspace A never overwrites active selection in workspace B" {
  let view = TestView(strip=Delivery)
  view.send(ConnectionChanged(Connected))
  view.reply("app_info", info())
  let p1 = registered_project(1, "/code/p1")
  let p2 = registered_project(2, "/code/p2")
  view.send(ProjectsListed([p1, p2]))
  let ws_a = sample_workspace(1, "ws-a", "/code/p1", branch="main")
  let ws_b = sample_workspace(2, "ws-b", "/code/p2", branch="main")
  view.send(
    WorkspacesListed(
      id(1),
      Populated(@app.WorkspaceSet([ws_a], default_id=ws_a.id)),
    ),
  )
  view.send(
    WorkspacesListed(
      id(2),
      Populated(@app.WorkspaceSet([ws_b], default_id=ws_b.id)),
    ),
  )
  // Start request on workspace A (epoch 1) without answering yet.
  view.send(HashChanged(ProjectRoute(id(1))))
  view.send(ReviewSurfaceChosen(ReviewDecision))
  assert_eq(view.model.decision_epoch(ws_a.id), 1)

  // Switch to workspace B, load B's report, and select finding dry-2.
  view.send(HashChanged(ProjectRoute(id(2))))
  view.send(ReviewSurfaceChosen(ReviewDecision))
  assert_eq(view.model.decision_epoch(ws_b.id), 1)
  view.send(DecisionLoaded(ws_b.id, 1, sample_decision_report(ws_b.id)))
  view.send(DecisionItemSelected(Some("second-change")))
  view.send(DecisionFindingSelected("dry-2"))
  assert_eq(view.model.selected_decision_item_slug(), Some("second-change"))
  assert_eq(view.model.selected_decision_finding_id(), Some("dry-2"))

  // Late reply for workspace A (valid epoch 1!) arrives while viewing B:
  // B's selected item and finding MUST stay intact.
  view.send(DecisionLoaded(ws_a.id, 1, sample_decision_report(ws_a.id)))
  assert_eq(view.model.selected_decision_item_slug(), Some("second-change"))
  assert_eq(view.model.selected_decision_finding_id(), Some("dry-2"))
}

///|
test "TodayOpenWorkDecision cold navigation preserves non-first requested item until decision report loads" {
  // 1. Requested by slug before any decision report is loaded
  let (view_slug, ws1) = decision_test_view()
  view_slug.send(HashChanged(HomeRoute))
  view_slug.send(TodayOpenWorkDecision(id(1), ws1.id, "second-change", Results))
  assert_eq(view_slug.model.decision_epoch(ws1.id), 1)
  assert_true(
    view_slug.model.decision_load(ws1.id) is Some(DecisionWaiting(1, None)),
  )
  assert_eq(
    view_slug.model.selected_decision_item_slug(),
    Some("second-change"),
  )

  let rep1 = sample_decision_report(ws1.id, allow=false)
  view_slug.send(DecisionLoaded(ws1.id, 1, rep1))
  assert_eq(
    view_slug.model.selected_decision_item_slug(),
    Some("second-change"),
  )
  match view_slug.model.decision_subject(rep1) {
    ChangeResult(item) => {
      assert_eq(item.slug, "second-change")
      assert_true(item.replay.allow)
    }
    _ => fail("expected second-change item to be selected")
  }

  // 2. Requested by canonical item_id before any decision report is loaded
  let (view_id, ws2) = decision_test_view()
  view_id.send(HashChanged(HomeRoute))
  view_id.send(
    TodayOpenWorkDecision(
      id(1),
      ws2.id,
      "urn:mc:intent:second-change",
      CompareSource,
    ),
  )
  let rep2 = sample_decision_report(ws2.id, allow=false)
  view_id.send(DecisionLoaded(ws2.id, 1, rep2))
  assert_eq(view_id.model.selected_decision_item_slug(), Some("second-change"))
  match view_id.model.decision_subject(rep2) {
    ChangeResult(item) => {
      assert_eq(item.slug, "second-change")
      assert_true(item.replay.allow)
    }
    _ => fail("expected second-change item to resolve from item_id")
  }
}

///|
test "disconnect clears pending decision loads so reconnecting on another surface recovers cleanly" {
  // 1. Cold DecisionWaiting interrupted by disconnect while navigating away
  let (view, ws) = decision_test_view()
  view.send(ReviewSurfaceChosen(ReviewDecision))
  assert_eq(view.model.decision_epoch(ws.id), 1)
  assert_true(view.model.decision_load(ws.id) is Some(DecisionWaiting(1, None)))

  // Navigate away to Home, drop connection, reconnect while still on Home.
  view.send(HashChanged(HomeRoute))
  view.send(ConnectionChanged(Reconnecting))
  assert_true(view.model.decision_load(ws.id) is None)
  assert_eq(view.model.decision_epoch(ws.id), 2)

  // Interrupted epoch-1 reply arrives late and is ignored.
  view.send(ConnectionChanged(Connected))
  view.send(DecisionLoaded(ws.id, 1, sample_decision_report(ws.id)))
  assert_true(view.model.decision_load(ws.id) is None)

  // Returning to Delivery -> Review -> Delivery checks re-issues the RPC.
  view.send(HashChanged(ProjectRoute(id(1))))
  let (m_back, eff_back) = step(view.model, ReviewSurfaceChosen(ReviewDecision))
  assert_eq(m_back.decision_epoch(ws.id), 3)
  assert_true(m_back.decision_load(ws.id) is Some(DecisionWaiting(3, None)))
  assert_true(eff_back.iter().any(e => e is Call(ReadWorkspaceDecision(_, 3))))

  // 2. Warm refresh DecisionWaiting(_, Some(last)) restores DecisionReady on disconnect
  //    so the cached report stays visible and Refresh is no longer stuck disabled.
  let (m_loaded, _) = step(
    m_back,
    DecisionLoaded(ws.id, 3, sample_decision_report(ws.id, allow=false)),
  )
  let (m_refresh, _) = step(m_loaded, DecisionRefreshRequested)
  assert_true(
    m_refresh.decision_load(ws.id) is Some(DecisionWaiting(4, Some(_))),
  )
  let (m_drop, _) = step(m_refresh, ConnectionChanged(Reconnecting))
  assert_true(m_drop.decision_load(ws.id) is Some(DecisionReady(4, _)))
  assert_false(
    m_drop.decision_load(ws.id).map(DecisionLoad::is_waiting).unwrap_or(false),
  )
  assert_eq(m_drop.decision_epoch(ws.id), 5)
}

///|
/// The reader of Review with one document for each change.
fn decision_intent(
  ws : @app.WorkspaceId,
  slugs : Array[String],
) -> @app.WorkspaceIntent {
  let intent = comments_intent(ws)
  let template = intent.items[0]
  {
    ..intent,
    items: ReadOnlyArray::from_array(
      slugs.map(slug => {
        ..template,
        id: "urn:mc:intent:\{slug}",
        slug,
        title: "Title of \{slug}",
      }),
    ),
  }
}

///|
test "Delivery checks opens at Results, and for the change of the open document" {
  let (view, ws) = decision_test_view()
  let first = "explain-and-replay-decisions"
  view.send(
    IntentListed(ws.id, decision_intent(ws.id, [first, "second-change"])),
  )
  view.send(ReviewSurfaceChosen(ReviewDecision))
  view.send(DecisionLoaded(ws.id, 1, sample_decision_report(ws.id)))
  assert_true(view.model.decision_document() is None)

  // The reader has the second change open, and the screen had the first one last.
  view.send(DecisionItemSelected(Some(first)))
  view.send(DecisionSubTabChosen(CompareSource))
  view.send(LivePacketOpened("urn:mc:intent:second-change", 0))
  let (opened, effects) = step(view.model, ReviewSurfaceChosen(ReviewDecision))
  assert_eq(opened.selected_decision_item_slug(), Some("second-change"))
  assert_eq(opened.decision.sub_tab, Results)
  assert_true(opened.decision_document() is Some({ title: "Add thing", .. }))
  // The document can be newer than the report, and the title takes the focus.
  assert_true(effects.iter().any(e => e is Call(ReadWorkspaceDecision(_, 2))))
  assert_true(effects.iter().any(e => e == FocusElementId(decision_title_id)))

  // The landing page has no open document, so the last change stays.
  view.send(ReviewSurfaceChosen(ReviewDecision))
  view.send(DecisionSubTabChosen(RepeatedCode))
  view.send(ReviewSurfaceChosen(ReviewLanding))
  view.send(ReviewSurfaceChosen(ReviewDecision))
  assert_eq(view.model.selected_decision_item_slug(), Some("second-change"))
  assert_eq(view.model.decision.sub_tab, Results)
  assert_true(view.model.decision_document() is None)

  // A current specification belongs to no change, and it has a way back.
  view.send(DecisionItemSelected(Some(first)))
  view.send(LiveSpecOpened(0))
  view.send(ReviewSurfaceChosen(ReviewDecision))
  assert_eq(view.model.selected_decision_item_slug(), Some(first))
  assert_true(view.model.decision_document() is Some({ title: "Commands", .. }))
}

///|
test "a change without a result never shows the result of a different change" {
  let (view, ws) = decision_test_view()
  view.send(IntentListed(ws.id, decision_intent(ws.id, ["new-change"])))
  view.send(ReviewSurfaceChosen(ReviewDecision))
  let report = sample_decision_report(ws.id)
  view.send(DecisionLoaded(ws.id, 1, report))
  view.send(LivePacketOpened("urn:mc:intent:new-change", 0))
  view.send(ReviewSurfaceChosen(ReviewDecision))
  let no_result = DecisionSubject::NoResult(title="Title of new-change")
  assert_eq(view.model.decision_subject(report), no_result)
  // The new report does not have the change either.
  view.send(DecisionLoaded(ws.id, 2, report))
  assert_eq(view.model.decision_subject(report), no_result)
  // The user can still look at a different change.
  view.send(DecisionItemSelected(Some("second-change")))
  assert_eq(view.model.decision_subject(report), ChangeResult(report.items[1]))
}

///|
test "a work item without a change keeps the last selected change" {
  let (view, ws) = decision_test_view()
  view.send(ReviewSurfaceChosen(ReviewDecision))
  view.send(DecisionLoaded(ws.id, 1, sample_decision_report(ws.id)))
  view.send(DecisionItemSelected(Some("second-change")))
  view.send(TodayOpenWorkDecision(id(1), ws.id, "NW-42", RepeatedCode))
  assert_eq(view.model.selected_decision_item_slug(), Some("second-change"))
  assert_eq(view.model.decision.sub_tab, RepeatedCode)
}

///|
test "Delivery checks opens at Results in a different workspace" {
  let (view, ws) = decision_test_view()
  let other = sample_workspace(2, "ws-2", "/code/p1-2", branch="feat/other")
  view.send(
    WorkspacesListed(
      id(1),
      Populated(@app.WorkspaceSet([ws, other], default_id=ws.id)),
    ),
  )
  view.send(ReviewSurfaceChosen(ReviewDecision))
  view.send(DecisionSubTabChosen(CompareSource))
  view.send(HashChanged(WorkspaceRoute(id(1), other.id)))
  view.send(ReviewSurfaceChosen(ReviewLanding))
  view.send(ReviewSurfaceChosen(ReviewDecision))
  assert_eq(view.model.active_workspace_id(), Some(other.id))
  assert_eq(view.model.decision.sub_tab, Results)
}
