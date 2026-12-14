// Whitebox state tests for Wave 6 Task 5.1:
// - Per-project `reviews_epochs` guarding stale out-of-order replies
// - `ReviewsFailed` preserves last report and emits zero immediate replacement RPCs
// - Distinct RACI roles (`Consulted`, `Responsible`, `Accountable`) and `Informed`
//   recent notices excluded from pending review count
// - Switching `HomePersona` preserves review selection, approval view, draft note,
//   and actor permissions
// - Keyboard sub-tab roving focus (`HomeSubTabMoved`) and Approval view return
//   focus restoration (`Focus(ReviewItem(id))`)
// - `StaleRevision` preserves draft note, refreshes active revision, sets alert,
//   and emits zero auto-submit RPCs

///|
fn sample_review_request(
  id~ : String,
  artifact_id~ : String,
  artifact_title~ : String,
  raci_role~ : @app.ReviewRaciRole,
  revision~ : String = "v1",
  can_respond~ : Bool = true,
  decisions~ : ReadOnlyArray[@app.ReviewDecisionRecord] = [],
) -> @app.ReviewRequestSummary {
  {
    id,
    artifact_id,
    artifact_title,
    artifact_kind: "ADR",
    artifact_path: Some("kb/adr/\{artifact_id}.md"),
    revision,
    raci_role,
    action_label: raci_role.action_label(),
    workflow_trail: "Feature delivery -> Review",
    requester: "ada",
    author: Some("grace"),
    selection_reason: "Matched role rule for \{raci_role.label()}",
    assignment_source: "review-policy.toml",
    authority_statement: "Delegated authority for \{artifact_id}",
    policy_version: "pol-v1",
    question: "Confirm scope and assurance criteria for \{artifact_id}.",
    progress_effect: "Advances workflow to Ready when satisfied.",
    previous_revision_label: Some("v3"),
    previous_revision_summary: "Initial draft before policy floor update.",
    requested_change_summary: "Adds independent verification and rollback check.",
    linked_product: Some("/products/mission-control/product.md"),
    linked_capability: Some("/capabilities/review-routing.md"),
    linked_component: Some("/components/reviews-engine.md"),
    can_respond,
    cannot_respond_reason: if can_respond {
      None
    } else {
      Some("Read-only preview")
    },
    participation: {
      rule_label: "Single accountable approval",
      satisfied: false,
      blocked: false,
      credited_count: 0,
      required_count: 1,
      outstanding_roles: [raci_role.label()],
      summary: "Waiting for \{raci_role.label()} response",
    },
    independence: {
      required_tier: 2,
      required_tier_label: "Tier 2 · Independent",
      policy_enforced: true,
      status: Verified,
      summary: "Author and reviewer identities are distinct.",
      conditions: [
        {
          condition: "distinct-author",
          status: Verified,
          detail: "grace != ada",
          evidence_ref: Some("session://rev-1"),
        },
      ],
    },
    decisions,
  }
}

///|
fn sample_review_notice(
  id~ : String,
  artifact_id~ : String,
  artifact_title~ : String,
) -> @app.ReviewNotice {
  {
    id,
    artifact_id,
    artifact_title,
    artifact_kind: "ADR",
    artifact_path: Some("kb/adr/\{artifact_id}.md"),
    revision: "v2",
    workflow_trail: "Feature delivery -> Informed",
    selection_reason: "Subscribed as Informed stakeholder",
    summary: "Accepted with verified independence.",
    recorded_at_ms: 1_700_000_000_000L,
  }
}

///|
fn sample_reviews_report(
  workspace : @app.WorkspaceId,
  requests~ : ReadOnlyArray[@app.ReviewRequestSummary],
  recent_notices~ : ReadOnlyArray[@app.ReviewNotice] = [],
  actor~ : @app.WorkActorSummary = ConfiguredActor(actor="ada"),
) -> @app.WorkspaceReviewsReport {
  {
    workspace,
    configured: true,
    actor,
    requests,
    recent_notices,
    problems: [],
  }
}

///|
fn home_reviews_view() -> (TestView, @app.Workspace) raise {
  let view = TestView(strip=Home)
  view.send(ConnectionChanged(Connected))
  view.reply("app_info", info())
  let proj = registered_project(1, "/code/p1")
  view.send(ProjectsListed([proj]))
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
test "People refreshes reviews on entry to Responsibilities and shares the Home scope" {
  let (view, ws) = home_reviews_view()
  let request = sample_review_request(
    id="rev-1",
    artifact_id="ADR-08",
    artifact_title="Route reviews and approvals",
    raci_role=Accountable,
    revision="v4",
  )
  let report = sample_reviews_report(ws.id, requests=[request])
  view.send(ReviewsListed(id(1), 1, report))
  let directory = { ..view.model, strip: People, setup: Setup::initial(), }
  let (roles, _) = step(directory, SetupChanged(Browse(Roles)))
  assert_eq(roles.reviews_epoch(id(1)), 1)
  let (people, effects) = step(roles, SetupChanged(Browse(Responsibilities)))
  assert_eq(people.reviews_epoch(id(1)), 2)
  assert_true(effects.iter().any(e => e is Call(ReadWorkspaceReviews(_, 2))))
  assert_eq(people.home_reviews().requests, view.model.home_reviews().requests)
  let (updated, _) = step(
    people,
    ReviewsListed(id(1), 2, sample_reviews_report(ws.id, requests=[])),
  )
  assert_true(updated.home_reviews().requests.is_empty())
  assert_false(updated.home_reviews().waiting)
}

///|
test "per-project reviews_epochs discards stale replies and ReviewsFailed does not retry immediately" {
  let (view, ws) = home_reviews_view()
  assert_eq(view.model.reviews_epoch(id(1)), 1)
  assert_true(view.model.reviews_load(id(1)) is Some(ReviewsWaiting(1, None)))

  let r1 = sample_review_request(
    id="rev-1",
    artifact_id="ADR-08",
    artifact_title="Route reviews and approvals",
    raci_role=Accountable,
    revision="v4",
  )
  let rep_v1 = sample_reviews_report(ws.id, requests=[r1])
  view.send(ReviewsListed(id(1), 1, rep_v1))
  assert_true(view.model.reviews_load(id(1)) is Some(ReviewsReady(1, _)))
  assert_eq(view.model.pending_review_count(), 1)

  // Refresh bumps epoch to 2 and preserves last report while waiting.
  view.send(HomeRefreshDue)
  assert_eq(view.model.reviews_epoch(id(1)), 2)
  assert_true(
    view.model.reviews_load(id(1)) is Some(ReviewsWaiting(2, Some(_))),
  )

  // Stale epoch-1 reply must be discarded.
  let stale = sample_reviews_report(ws.id, requests=[])
  view.send(ReviewsListed(id(1), 1, stale))
  assert_true(
    view.model.reviews_load(id(1)) is Some(ReviewsWaiting(2, Some(_))),
  )
  assert_eq(view.model.pending_review_count(), 1)

  // ReviewsFailed on epoch 2 preserves the last known report and emits ZERO
  // replacement ReadWorkspaceReviews RPCs (no retry loop).
  let pending_before = view
    .waiting()
    .iter()
    .filter(route => route == @app.wire_name("list_workspace_reviews"))
    .count()
  view.send(ReviewsFailed(id(1), 2, "reviews fixture unreadable"))
  assert_true(
    view.model.reviews_load(id(1))
    is Some(ReviewsFailed(2, "reviews fixture unreadable", Some(_))),
  )
  let pending_after = view
    .waiting()
    .iter()
    .filter(route => route == @app.wire_name("list_workspace_reviews"))
    .count()
  assert_eq(
    pending_after,
    pending_before,
    msg="ReviewsFailed must not trigger an immediate replacement RPC",
  )
  assert_eq(view.model.home_reviews().failures.length(), 1)
  assert_eq(view.model.pending_review_count(), 1)
}

///|
test "Home / My reviews separates RACI pending requests from Informed recent notices" {
  let (view, ws) = home_reviews_view()
  let consulted = sample_review_request(
    id="rev-prd",
    artifact_id="PRD-12",
    artifact_title="Review queue UX",
    raci_role=Consulted,
  )
  let responsible = sample_review_request(
    id="rev-eng",
    artifact_id="ENG-27",
    artifact_title="Participation rules",
    raci_role=Responsible,
  )
  let accountable = sample_review_request(
    id="rev-adr",
    artifact_id="ADR-08",
    artifact_title="Independence verification",
    raci_role=Accountable,
    revision="v4",
  )
  let informed = sample_review_notice(
    id="not-adr",
    artifact_id="ADR-05",
    artifact_title="Workspace policy floor",
  )
  let report = sample_reviews_report(
    ws.id,
    requests=[consulted, responsible, accountable],
    recent_notices=[informed],
  )
  view.send(ReviewsListed(id(1), 1, report))
  view.send(ActionChosen(SetHomeView(MyReviews)))

  assert_eq(view.model.home_view, HomeView::MyReviews)
  let facts = view.model.home_reviews()
  assert_eq(facts.requests.length(), 3)
  assert_eq(facts.recent_notices.length(), 1)
  // Informed notices NEVER inflate pending review count.
  assert_eq(view.model.pending_review_count(), 3)
  assert_eq(facts.requests[0].request.raci_role, Consulted)
  assert_eq(facts.requests[1].request.raci_role, Responsible)
  assert_eq(facts.requests[2].request.raci_role, Accountable)
}

///|
fn review_ref_of(
  project : @app.ProjectId,
  workspace : @app.WorkspaceId,
  request_id : String,
) -> ReviewRef {
  { project, workspace, request_id, }
}

///|
test "switching HomePersona preserves review selection, approval mode, draft note, and permissions" {
  let (view, ws) = home_reviews_view()
  let target = review_ref_of(id(1), ws.id, "rev-adr")
  let r1 = sample_review_request(
    id="rev-adr",
    artifact_id="ADR-08",
    artifact_title="Independence verification",
    raci_role=Accountable,
    revision="v4",
  )
  let report = sample_reviews_report(ws.id, requests=[r1])
  view.send(ReviewsListed(id(1), 1, report))
  view.send(ActionChosen(SetHomeView(MyReviews)))
  view.send(ReviewSelected(target, "v4"))
  view.send(ReviewComparisonOpened(target, "v4"))
  view.send(ReviewDraftChanged("Need rollback metric before approval."))

  for persona in HomePersona::all() {
    view.send(ActionChosen(SetHomePersona(persona)))
    assert_eq(view.model.home_view, HomeView::MyReviews)
    assert_eq(view.model.selected_review, Some(target))
    assert_eq(view.model.selected_review_revision, Some("v4"))
    assert_true(view.model.approval_view_open)
    assert_eq(
      view.model.review_draft_note,
      "Need rollback metric before approval.",
    )
    assert_true(view.model.home_reviews().requests[0].request.can_respond)
  }
}

///|
test "sub-tab keyboard navigation and Approval return restore focus predictably" {
  let (view, ws) = home_reviews_view()
  let target = review_ref_of(id(1), ws.id, "rev-adr")
  let r1 = sample_review_request(
    id="rev-adr",
    artifact_id="ADR-08",
    artifact_title="Independence verification",
    raci_role=Accountable,
    revision="v4",
  )
  view.send(
    ReviewsListed(id(1), 1, sample_reviews_report(ws.id, requests=[r1])),
  )
  let _ = view.take_page()

  view.send(HomeSubTabMoved(MyReviews))
  assert_eq(view.model.home_view, HomeView::MyReviews)
  assert_true(
    view.take_page().iter().any(p => p == Focus(HomeSubTab(MyReviews))),
  )

  view.send(ReviewDetailsToggled)
  assert_true(view.model.review_details_expanded)
  view.send(ReviewComparisonOpened(target, "v4"))
  assert_true(view.model.approval_view_open)

  let _ = view.take_page()
  view.send(ReviewComparisonClosed)
  assert_false(view.model.approval_view_open)
  assert_true(view.take_page().iter().any(p => p == Focus(ReviewItem(target))))
}

///|
test "StaleRevision preserves draft note, refreshes revision, and never auto-submits" {
  let (view, ws) = home_reviews_view()
  let target = review_ref_of(id(1), ws.id, "rev-adr")
  let v3 = sample_review_request(
    id="rev-adr",
    artifact_id="ADR-08",
    artifact_title="Independence verification",
    raci_role=Accountable,
    revision="v3",
  )
  let v4 = sample_review_request(
    id="rev-adr",
    artifact_id="ADR-08",
    artifact_title="Independence verification",
    raci_role=Accountable,
    revision="v4",
  )
  view.send(
    ReviewsListed(id(1), 1, sample_reviews_report(ws.id, requests=[v3])),
  )
  view.send(ActionChosen(SetHomeView(MyReviews)))
  view.send(ReviewSelected(target, "v3"))
  view.send(ReviewComparisonOpened(target, "v3"))
  view.send(ReviewDraftChanged("Approve once rollback test is cited."))

  view.send(ReviewResponseSubmitted(target, "v3", Approve))
  let op_id = view.model.review_submit_seq
  let call = view.take("submit_review_response")
  assert_true(call.request.contains("\"expected_revision\":\"v3\""))
  assert_true(call.request.contains("Approve once rollback test is cited."))

  let refreshed = sample_reviews_report(ws.id, requests=[v4])
  view.send(
    ReviewResponseReplied(
      op_id,
      target,
      StaleRevision(expected="v4", received="v3", report=refreshed),
    ),
  )

  // Draft note MUST be preserved verbatim, active revision refreshed to v4,
  // alert surfaced, and ZERO auto-submit calls emitted.
  assert_eq(
    view.model.review_draft_note,
    "Approve once rollback test is cited.",
  )
  assert_eq(view.model.selected_review_revision, Some("v4"))
  assert_true(
    view.model.review_submit_state
    is StaleRevisionNotice(expected="v4", received="v3"),
  )
  assert_false(
    view.waiting().contains(@app.wire_name("submit_review_response")),
    msg="StaleRevision must never auto-submit",
  )
}

///|
test "Accepted response clears draft note, updates report, and bumps read epoch to block stale list replies" {
  let (view, ws) = home_reviews_view()
  let target = review_ref_of(id(1), ws.id, "rev-adr")
  let r1 = sample_review_request(
    id="rev-adr",
    artifact_id="ADR-08",
    artifact_title="Independence verification",
    raci_role=Accountable,
    revision="v4",
  )
  view.send(
    ReviewsListed(id(1), 1, sample_reviews_report(ws.id, requests=[r1])),
  )
  view.send(ActionChosen(SetHomeView(MyReviews)))
  view.send(ReviewSelected(target, "v4"))
  view.send(ReviewDraftChanged("Looks solid."))
  // Start an in-flight list refresh on epoch 2 BEFORE submission completes.
  view.send(HomeRefreshDue)
  assert_eq(view.model.reviews_epoch(id(1)), 2)

  view.send(ReviewResponseSubmitted(target, "v4", Approve))
  let op_id = view.model.review_submit_seq
  let _ = view.take("submit_review_response")

  let decision : @app.ReviewDecisionRecord = {
    idempotency_key: "key-1",
    request_id: "rev-adr",
    artifact_revision: "v4",
    policy_version: "pol-v1",
    actual_actor: "ada",
    actor_display_name: "Ada",
    actor_authority_kind: Configured,
    represented_principal: "ada",
    delegation_id: None,
    selection_reason: "Matched role rule",
    authority_basis: "review-policy.toml",
    response_kind: Approve,
    independence_status: Verified,
    independence_summary: "Verified",
    note: "Looks solid.",
    recorded_at_ms: 1_700_000_000_000L,
    is_historical: false,
    trusted_writer_source: "mission-control-server",
  }
  let updated = sample_reviews_report(ws.id, requests=[
    { ..r1, decisions: [decision], },
  ])
  view.send(
    ReviewResponseReplied(
      op_id,
      target,
      Accepted(record=decision, report=updated),
    ),
  )

  assert_eq(view.model.review_draft_note, "")
  assert_true(view.model.review_submit_state is Submitted("Approve", "v4"))
  assert_eq(view.model.home_reviews().requests[0].request.decisions.length(), 1)
  // Epoch advanced past 2 so late epoch-2 list reply CANNOT clobber accepted report!
  assert_eq(view.model.reviews_epoch(id(1)), 3)
  view.send(
    ReviewsListed(id(1), 2, sample_reviews_report(ws.id, requests=[r1])),
  )
  assert_eq(view.model.home_reviews().requests[0].request.decisions.length(), 1)
}

///|
test "P1-5: two projects with identical request_id keep independent selection, submission workspace, and DOM focus ids" {
  let view = TestView(strip=Home)
  view.send(ConnectionChanged(Connected))
  view.reply("app_info", info())
  let p1 = registered_project(1, "/code/alpha")
  let p2 = registered_project(2, "/code/beta")
  view.send(ProjectsListed([p1, p2]))
  let ws1 = sample_workspace(1, "alpha-main", "/code/alpha", branch="main")
  let ws2 = sample_workspace(2, "beta-main", "/code/beta", branch="main")
  view.send(
    WorkspacesListed(
      id(1),
      Populated(@app.WorkspaceSet([ws1], default_id=ws1.id)),
    ),
  )
  view.send(
    WorkspacesListed(
      id(2),
      Populated(@app.WorkspaceSet([ws2], default_id=ws2.id)),
    ),
  )
  let r1 = sample_review_request(
    id="req-adr-08",
    artifact_id="ADR-08",
    artifact_title="Alpha ADR-08",
    raci_role=Accountable,
    revision="v2",
  )
  let r2 = sample_review_request(
    id="req-adr-08",
    artifact_id="ADR-08",
    artifact_title="Beta ADR-08",
    raci_role=Accountable,
    revision="v5",
  )
  view.send(
    ReviewsListed(id(1), 1, sample_reviews_report(ws1.id, requests=[r1])),
  )
  view.send(
    ReviewsListed(id(2), 1, sample_reviews_report(ws2.id, requests=[r2])),
  )
  view.send(ActionChosen(SetHomeView(MyReviews)))

  let ref1 = review_ref_of(id(1), ws1.id, "req-adr-08")
  let ref2 = review_ref_of(id(2), ws2.id, "req-adr-08")
  assert_not_eq(review_item_dom_id(ref1), review_item_dom_id(ref2))

  assert_eq(view.model.pending_review_count(), 2)
  view.send(TodayProjectChosen(Some(id(2))))
  assert_eq(view.model.pending_review_count(), 1)
  assert_eq(view.model.home_reviews().requests.length(), 1)
  view.send(TodayProjectChosen(None))
  // Select project 2's req-adr-08 -> selected_request resolves to Beta, NOT Alpha!
  view.send(ReviewSelected(ref2, "v5"))
  view.send(ReviewComparisonOpened(ref2, "v5"))
  let facts = view.model.home_reviews()
  guard facts.selected_request is Some(sel) else { fail("expected selection") }
  assert_eq(sel.project.id, id(2))
  assert_eq(sel.request.artifact_title, "Beta ADR-08")

  view.send(ReviewDraftChanged("For Beta"))
  view.send(TodayProjectChosen(Some(id(1))))
  assert_eq(view.model.today_project, None)
  assert_true(view.model.home_scope_locked())
  // Submission targets project 2's workspace!
  view.send(ReviewResponseSubmitted(ref2, "v5", Approve))
  let call = view.take("submit_review_response")
  assert_true(call.request.contains(ws2.id.to_string()))
  assert_false(call.request.contains(ws1.id.to_string()))

  guard view.model.pending_review_submit is Some(pending) else {
    fail("missing response")
  }
  for
    change in [
      ProjectsListed([p1]),
      ReviewsListed(
        id(2),
        view.model.reviews_epoch(id(2)),
        sample_reviews_report(ws2.id, requests=[]),
      ),
    ] {
    let (removed, effects) = step(view.model, change)
    assert_eq(removed.review_draft_note, "")
    assert_false(removed.approval_view_open)
    assert_true(removed.pending_review_submit is None)
    assert_false(removed.home_scope_locked())
    assert_true(
      effects.iter().any(f => f is KeepFocusOn(HomeSubTab(MyReviews))),
    )
    assert_eq(
      removed.home_reviews().selected_request.map(r => r.ref_key()),
      Some(ref1),
    )
    let (late, _) = step(
      removed,
      ReviewResponseFailed(pending.op_id, ref2, "late"),
    )
    assert_true(late.review_submit_state is SubmitIdle)
    let (filtered, _) = step(late, TodayProjectChosen(Some(id(1))))
    assert_eq(filtered.today_project, Some(id(1)))
  }
  // Closing restores focus to project 2's unique DOM id!
  let _ = view.take_page()
  view.send(ReviewComparisonClosed)
  assert_true(view.take_page().iter().any(p => p == Focus(ReviewItem(ref2))))
}

///|
test "P1-6 & P2-2: lost-reply retry retains exact idempotency_key, independent sessions differ, and delayed reply for A never clears B's draft" {
  // 1. Independent sessions with different client_nonce values produce distinct keys.
  let m_a = Model(
    surface=Browser,
    instance=@app.InstanceName::dev(),
    primary_sidebar=Shown,
    window=Wide,
    client_nonce="session-alpha",
  )
  let m_b = Model(
    surface=Browser,
    instance=@app.InstanceName::dev(),
    primary_sidebar=Shown,
    window=Wide,
    client_nonce="session-beta",
  )
  let ws_id = @app.WorkspaceId("urn:mc:ws:w-00000001")
  let ref_a = review_ref_of(id(1), ws_id, "rev-a")
  let ref_b = review_ref_of(id(1), ws_id, "rev-b")
  let (_, fx_a) = step(m_a, ReviewResponseSubmitted(ref_a, "v4", Approve))
  let (_, fx_b) = step(m_b, ReviewResponseSubmitted(ref_a, "v4", Approve))
  guard fx_a[0] is Call(SubmitReviewResponse(_, _, cmd_a)) else {
    fail("expected SubmitReviewResponse A")
  }
  guard fx_b[0] is Call(SubmitReviewResponse(_, _, cmd_b)) else {
    fail("expected SubmitReviewResponse B")
  }
  assert_not_eq(cmd_a.idempotency_key, cmd_b.idempotency_key)

  // 2. Retrying after ReviewResponseFailed reuses the EXACT SAME idempotency_key!
  let (m1, fx1) = step(m_a, ReviewDraftChanged("Exact retry note"))
  let _ = fx1
  let (m2, fx2) = step(m1, ReviewResponseSubmitted(ref_a, "v4", Approve))
  guard fx2[0] is Call(SubmitReviewResponse(op1, _, cmd1)) else {
    fail("expected first submit")
  }
  let (m3, _) = step(m2, ReviewResponseFailed(op1, ref_a, "network timeout"))
  assert_true(m3.review_submit_state is SubmitError("network timeout"))
  let (m4, fx4) = step(m3, ReviewResponseSubmitted(ref_a, "v4", Approve))
  guard fx4[0] is Call(SubmitReviewResponse(op2, _, cmd2)) else {
    fail("expected retry submit")
  }
  assert_eq(op2, op1)
  assert_eq(cmd2.idempotency_key, cmd1.idempotency_key)

  // 3. Delayed Accepted reply for A after switching to B NEVER clears B's draft!
  let (m5, _) = step(m4, ReviewSelected(ref_b, "v9"))
  let (m6, _) = step(m5, ReviewDraftChanged("Draft belonging to B"))
  let dec_a : @app.ReviewDecisionRecord = {
    idempotency_key: cmd1.idempotency_key,
    request_id: "rev-a",
    artifact_revision: "v4",
    policy_version: "pol-v1",
    actual_actor: "ada",
    actor_display_name: "Ada",
    actor_authority_kind: Configured,
    represented_principal: "ada",
    delegation_id: None,
    selection_reason: "Role",
    authority_basis: "Role",
    response_kind: Approve,
    independence_status: Verified,
    independence_summary: "Verified",
    note: "Exact retry note",
    recorded_at_ms: 1_700_000_000_000L,
    is_historical: false,
    trusted_writer_source: "history-log",
  }
  let rep = sample_reviews_report(ws_id, requests=[])
  let (retry, _) = step(
    m4,
    ReviewResponseReplied(op2, ref_a, Duplicate(record=dec_a, report=rep)),
  )
  assert_true(
    retry.review_submit_state is Submitted("Approve (already recorded)", "v4"),
  )
  let (view, ws) = home_reviews_view()
  assert_eq(ws.id, ws_id)
  let a = sample_review_request(
    id="rev-a",
    artifact_id="A",
    artifact_title="A",
    raci_role=Accountable,
    revision="v4",
  )
  let b = sample_review_request(
    id="rev-b",
    artifact_id="B",
    artifact_title="B",
    raci_role=Accountable,
    revision="v9",
  )
  view.send(
    ReviewsListed(id(1), 1, sample_reviews_report(ws.id, requests=[a, b])),
  )
  let (editing, _) = step(view.model, ReviewSelected(ref_b, "v9"))
  let (draft, _) = step(editing, ReviewDraftChanged(m6.review_draft_note))
  let (waiting, effects) = step(
    draft,
    ReviewResponseReplied(op1, ref_a, Accepted(record=dec_a, report=rep)),
  )
  assert_eq(waiting.pending_review_count(), 2)
  assert_true(
    effects.iter().any(effect => effect is Call(ReadWorkspaceReviews(_, 2))),
  )
  let (m7, _) = step(
    waiting,
    ReviewsListed(id(1), 2, sample_reviews_report(ws.id, requests=[b])),
  )
  assert_eq(m7.pending_review_count(), 1)
  assert_eq(m7.selected_review, Some(ref_b))
  assert_eq(m7.selected_review_revision, Some("v9"))
  assert_eq(m7.review_draft_note, "Draft belonging to B")
}

///|
test "editing draft note while Submitting preserves in-flight correlation so replies always settle" {
  let m0 = Model(
    surface=Browser,
    instance=@app.InstanceName::dev(),
    primary_sidebar=Shown,
    window=Wide,
    client_nonce="session-flight",
  )
  let ws_id = @app.WorkspaceId("urn:mc:ws:w-00000001")
  let ref_a = review_ref_of(id(1), ws_id, "rev-a")

  // 1. Submit and receive a draft edit mid-flight before Accepted arrives
  let (m1, _) = step(m0, ReviewDraftChanged("Initial note"))
  let (m2, fx2) = step(m1, ReviewResponseSubmitted(ref_a, "v4", Approve))
  guard fx2[0] is Call(SubmitReviewResponse(op1, _, cmd1)) else {
    fail("expected SubmitReviewResponse")
  }
  assert_true(m2.review_submit_state is Submitting("rev-a", Approve))
  let (m3, _) = step(m2, ReviewDraftChanged("Edited while submitting"))
  assert_true(m3.pending_review_submit is Some(_))
  assert_true(m3.review_submit_state is Submitting("rev-a", Approve))
  let dec_a : @app.ReviewDecisionRecord = {
    idempotency_key: cmd1.idempotency_key,
    request_id: "rev-a",
    artifact_revision: "v4",
    policy_version: "pol-v1",
    actual_actor: "ada",
    actor_display_name: "Ada",
    actor_authority_kind: Configured,
    represented_principal: "ada",
    delegation_id: None,
    selection_reason: "Role",
    authority_basis: "Role",
    response_kind: Approve,
    independence_status: Verified,
    independence_summary: "Verified",
    note: "Initial note",
    recorded_at_ms: 1_700_000_000_000L,
    is_historical: false,
    trusted_writer_source: "history-log",
  }
  let (m4, _) = step(
    m3,
    ReviewResponseReplied(
      op1,
      ref_a,
      Accepted(record=dec_a, report=sample_reviews_report(ws_id, requests=[])),
    ),
  )
  assert_true(m4.review_submit_state is Submitted("Approve", "v4"))
  assert_true(m4.pending_review_submit is None)

  // 2. Submit and receive a draft edit mid-flight before Failure arrives -> settles to SubmitError
  let (f1, fx_f1) = step(m4, ReviewResponseSubmitted(ref_a, "v4", Approve))
  guard fx_f1[0] is Call(SubmitReviewResponse(op_f, _, cmd_f1)) else {
    fail("expected SubmitReviewResponse")
  }
  let (f2, _) = step(f1, ReviewDraftChanged("Mid-flight edit before error"))
  let (f3, _) = step(f2, ReviewResponseFailed(op_f, ref_a, "connection lost"))
  assert_true(f3.review_submit_state is SubmitError("connection lost"))

  // 3. Editing AFTER failure clears pending_review_submit so next submit allocates a fresh key
  let (f4, _) = step(f3, ReviewDraftChanged("Revised note after failure"))
  assert_true(f4.pending_review_submit is None)
  let (_, fx_f5) = step(f4, ReviewResponseSubmitted(ref_a, "v4", Approve))
  guard fx_f5[0] is Call(SubmitReviewResponse(_, _, cmd_f2)) else {
    fail("expected fresh SubmitReviewResponse")
  }
  assert_not_eq(cmd_f2.idempotency_key, cmd_f1.idempotency_key)
}
