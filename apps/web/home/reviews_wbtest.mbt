// Rendered HTML tests for Wave 6 Task 5.1 (`Home / My reviews` and Approval
// revision-comparison view).

///|
fn reviews_model_with(
  requests : ReadOnlyArray[@app.ReviewRequestSummary],
  notices~ : ReadOnlyArray[@app.ReviewNotice] = [],
) -> Model raise {
  let proj = project_of(1, "mission-control")
  let ws_id = @app.WorkspaceId("urn:mc:ws:w-00000001")
  let ws : @app.Workspace = {
    id: ws_id,
    name: @app.WorkspaceName("main"),
    path: "/code/mission-control",
    backend: @app.BackendId::git(),
    folder: Present,
    position: Unversioned,
    opened: None,
  }
  let mut model = @state.Model(
    surface=Browser,
    instance=@app.InstanceName::dev(),
    primary_sidebar=Shown,
    window=Wide,
  )
  let msgs : Array[Msg] = [
    ConnectionChanged(Connected),
    ProjectsListed([proj]),
    WorkspacesListed(
      proj.id,
      Populated(@app.WorkspaceSet([ws], default_id=ws_id)),
    ),
    ActionChosen(SetHomeView(MyReviews)),
  ]
  for msg in msgs {
    let (next, _) = @state.step(model, msg)
    model = next
  }
  let epoch = model.reviews_epoch(proj.id)
  let report : @app.WorkspaceReviewsReport = {
    workspace: ws_id,
    configured: true,
    actor: ConfiguredActor(actor="ada"),
    requests,
    recent_notices: notices,
    problems: [],
  }
  let (next, _) = @state.step(model, ReviewsListed(proj.id, epoch, report))
  next
}

///|
fn sample_view_request(
  id~ : String,
  artifact_id~ : String,
  raci_role~ : @app.ReviewRaciRole,
  revision~ : String = "v4",
  decisions~ : ReadOnlyArray[@app.ReviewDecisionRecord] = [],
) -> @app.ReviewRequestSummary {
  {
    id,
    artifact_id,
    artifact_title: "Route reviews and approvals",
    artifact_kind: "ADR",
    artifact_path: Some("kb/adr/008-reviews.md"),
    revision,
    raci_role,
    action_label: raci_role.action_label(),
    workflow_trail: "Feature delivery -> Review",
    requester: "grace",
    author: Some("linus"),
    selection_reason: "Matched accountable policy rule",
    assignment_source: "review-policy.toml",
    authority_statement: "Product Architecture Owner",
    policy_version: "pol-v2",
    question: "Approve the independence verification rules?",
    progress_effect: "Unblocks landing wave approval.",
    previous_revision_label: Some("v3"),
    previous_revision_summary: "Allowed self-approval on local changes.",
    requested_change_summary: "Requires independent tier-2 verification on shared packages.",
    linked_product: Some("/products/mission-control/product.md"),
    linked_capability: Some("/capabilities/review-routing.md"),
    linked_component: Some("/components/reviews-engine.md"),
    can_respond: true,
    cannot_respond_reason: None,
    participation: {
      rule_label: "Single accountable approval",
      satisfied: false,
      blocked: false,
      credited_count: 0,
      required_count: 1,
      outstanding_roles: [raci_role.label()],
      summary: "Waiting for accountable decision.",
    },
    independence: {
      required_tier: 2,
      required_tier_label: "Tier 2 · Independent",
      policy_enforced: true,
      status: Verified,
      summary: "Independent reviewer verified.",
      conditions: [
        {
          condition: "distinct-author",
          status: Verified,
          detail: "linus != ada",
          evidence_ref: None,
        },
      ],
    },
    decisions,
  }
}

///|
test "My reviews renders distinct RACI action badges and Recent notices with zero action buttons" {
  let prd = sample_view_request(
    id="rev-prd",
    artifact_id="PRD-12",
    raci_role=Consulted,
    revision="v2",
  )
  let adr = sample_view_request(
    id="rev-adr",
    artifact_id="ADR-08",
    raci_role=Accountable,
    revision="v4",
  )
  let notice : @app.ReviewNotice = {
    id: "not-adr-05",
    artifact_id: "ADR-05",
    artifact_title: "Workspace policy floor",
    artifact_kind: "ADR",
    artifact_path: Some("kb/adr/005-floor.md"),
    revision: "v1",
    workflow_trail: "Feature delivery -> Informed",
    selection_reason: "Informed subscriber",
    summary: "Policy floor merged.",
    recorded_at_ms: 1_700_000_000_000L,
  }
  let model = reviews_model_with([prd, adr], notices=[notice])
  let html = home_view(model, @cmd.Emit(_ => @cmd.none)).render_to_string()

  assert_true(html.contains("Today"))
  assert_true(html.contains("My reviews"))
  assert_true(html.contains("PRD-12"))
  assert_true(html.contains("Advise"))
  assert_true(html.contains("ADR-08"))
  assert_true(html.contains("Decide"))
  assert_true(html.contains("Recent"))
  assert_true(html.contains("ADR-05"))

  // Verify the Recent informed notices section renders ZERO <button> elements.
  guard html.find("mc-review-recent") is Some(recent_idx) else {
    fail("expected mc-review-recent section")
  }
  let recent_slice = html[recent_idx:].to_owned()
  guard recent_slice.find("</section>") is Some(end_idx) else {
    fail("expected closing </section> for mc-reviews-recent")
  }
  let recent_section = recent_slice[:end_idx].to_owned()
  assert_false(
    recent_section.contains("<button"),
    msg="Informed Recent section must contain zero action buttons",
  )
}

///|
test "Approval comparison view renders Previous vs Requested change, historical badge, independence card, and stale alert" {
  let prior : @app.ReviewDecisionRecord = {
    idempotency_key: "hist-1",
    request_id: "rev-adr",
    artifact_revision: "v3",
    policy_version: "pol-v1",
    actual_actor: "ada",
    actor_display_name: "Ada",
    actor_authority_kind: Configured,
    represented_principal: "ada",
    delegation_id: None,
    selection_reason: "Accountable owner",
    authority_basis: "review-policy.toml",
    response_kind: Approve,
    independence_status: Verified,
    independence_summary: "Verified",
    note: "Approved v3.",
    recorded_at_ms: 1_699_000_000_000L,
    is_historical: true,
    trusted_writer_source: "mission-control-server",
  }
  let adr = sample_view_request(
    id="rev-adr",
    artifact_id="ADR-08",
    raci_role=Accountable,
    revision="v4",
    decisions=[prior],
  )
  let delegated = {
    ..prior,
    represented_principal: "grace",
    delegation_id: Some("one"),
  }
  let visible = {
    ..adr,
    decisions: [delegated],
    can_respond: false,
    authority_statement: "Read-only mode (no active actor)",
  }
  let responsibilities = review_responsibilities(
    reviews_model_with([visible]).home_reviews(),
  ).render_to_string()
  assert_true(
    responsibilities.contains("Read only · Read-only mode (no active actor)"),
  )
  assert_true(
    responsibilities.contains("Delegated decision · Ada on behalf of grace"),
  )
  assert_false(responsibilities.contains("<button"))
  let pid = project_of(1, "mission-control").id
  let ws_id = @app.WorkspaceId("urn:mc:ws:w-00000001")
  let rev_ref : @state.ReviewRef = {
    project: pid,
    workspace: ws_id,
    request_id: "rev-adr",
  }
  let mut model = reviews_model_with([adr])
  let (m1, _) = @state.step(model, ReviewSelected(rev_ref, "v4"))
  let (m2, _) = @state.step(m1, ReviewComparisonOpened(rev_ref, "v4"))
  let (m3, _) = @state.step(
    m2,
    ReviewDraftChanged("Confirming tier-2 independence."),
  )
  let (m3b, _) = @state.step(
    m3,
    ReviewResponseSubmitted(rev_ref, "v3", Approve),
  )
  let refreshed : @app.WorkspaceReviewsReport = {
    workspace: ws_id,
    configured: true,
    actor: ConfiguredActor(actor="ada"),
    requests: [adr],
    recent_notices: [],
    problems: [],
  }
  let (m4, _) = @state.step(
    m3b,
    ReviewResponseReplied(
      m3b.review_submit_seq,
      rev_ref,
      StaleRevision(expected="v4", received="v3", report=refreshed),
    ),
  )
  model = m4

  let html = home_view(model, @cmd.Emit(_ => @cmd.none)).render_to_string()
  assert_true(html.contains("All reviews"))
  assert_true(html.contains("Allowed self-approval on local changes."))
  assert_true(
    html.contains(
      "Requires independent tier-2 verification on shared packages.",
    ),
  )
  assert_true(html.contains("Does not fulfill v4"))
  assert_true(html.contains("Tier 2 · Independent"))
  assert_true(html.contains("Policy floor"))
  assert_true(html.contains("Confirming tier-2 independence."))
  assert_true(html.contains("v4"))
  assert_true(html.contains("v3"))
}
