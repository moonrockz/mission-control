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
test "switching HomePersona preserves review selection, approval mode, draft note, and permissions" {
  let (view, ws) = home_reviews_view()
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
  view.send(ReviewSelected("rev-adr", "v4"))
  view.send(ReviewComparisonOpened("rev-adr", "v4"))
  view.send(ReviewDraftChanged("Need rollback metric before approval."))

  for persona in HomePersona::all() {
    view.send(ActionChosen(SetHomePersona(persona)))
    assert_eq(view.model.home_view, HomeView::MyReviews)
    assert_eq(view.model.selected_review_id, Some("rev-adr"))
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
  view.send(ReviewComparisonOpened("rev-adr", "v4"))
  assert_true(view.model.approval_view_open)

  let _ = view.take_page()
  view.send(ReviewComparisonClosed)
  assert_false(view.model.approval_view_open)
  assert_true(
    view.take_page().iter().any(p => p == Focus(ReviewItem("rev-adr"))),
  )
}

///|
test "StaleRevision preserves draft note, refreshes revision, and never auto-submits" {
  let (view, ws) = home_reviews_view()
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
  view.send(ReviewSelected("rev-adr", "v3"))
  view.send(ReviewComparisonOpened("rev-adr", "v3"))
  view.send(ReviewDraftChanged("Approve once rollback test is cited."))

  view.send(ReviewResponseSubmitted(id(1), ws.id, "rev-adr", "v3", Approve))
  let call = view.take("submit_review_response")
  assert_true(call.request.contains("\"expected_revision\":\"v3\""))
  assert_true(call.request.contains("Approve once rollback test is cited."))

  let refreshed = sample_reviews_report(ws.id, requests=[v4])
  view.send(
    ReviewResponseReplied(
      id(1),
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
test "Accepted response clears draft note and updates report in place" {
  let (view, ws) = home_reviews_view()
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
  view.send(ReviewSelected("rev-adr", "v4"))
  view.send(ReviewDraftChanged("Looks solid."))
  view.send(ReviewResponseSubmitted(id(1), ws.id, "rev-adr", "v4", Approve))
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
    ReviewResponseReplied(id(1), Accepted(record=decision, report=updated)),
  )

  assert_eq(view.model.review_draft_note, "")
  assert_true(view.model.review_submit_state is Submitted("Approve", "v4"))
  assert_eq(view.model.home_reviews().requests[0].request.decisions.length(), 1)
}
