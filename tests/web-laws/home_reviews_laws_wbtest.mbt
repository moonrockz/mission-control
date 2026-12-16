// Property-based domain laws for Wave 6 Task 5.1:
// - Switching `HomePersona` in any order preserves `HomeView::MyReviews`,
//   selected review id/revision, approval comparison flag, draft note, and
//   pending review count
// - `StaleRevision` always preserves arbitrary non-empty draft notes and emits
//   zero auto-submit RPCs

///|
#derive(Debug)
priv struct ReviewLawSeed {
  s : UInt64
}

///|
impl @quickcheck.Arbitrary for ReviewLawSeed with fn arbitrary(size, rs) {
  let _ = size
  { s: rs.next_uint64(), }
}

///|
impl @shrink.Shrink for ReviewLawSeed

///|
fn law_review_model() -> (@state.Model, @app.ProjectId, @app.WorkspaceId) {
  let pid = @app.ProjectId("urn:mc:proj:p-00000001") catch {
    _ => abort("valid pid")
  }
  let wid = @app.WorkspaceId("urn:mc:ws:w-00000001") catch {
    _ => abort("valid wid")
  }
  let proj : @app.Project = {
    id: pid,
    title: @app.ProjectTitle("demo") catch {
      _ => abort("valid title")
    },
    caption: None,
    name: "demo",
    demo: false,
    registration: Some({ count: 1, pending: false, revision: "r1", }),
    parent: None,
    backend: @app.BackendId::git(),
    path: "/code/demo",
    folder: Present,
    added: @app.UnixMillis::zero(),
    opened: None,
  }
  let ws : @app.Workspace = {
    id: wid,
    name: @app.WorkspaceName("main") catch {
      _ => abort("valid ws name")
    },
    path: "/code/demo",
    backend: @app.BackendId::git(),
    folder: Present,
    position: Unversioned,
    opened: None,
  }
  let m0 = @state.Model(
    surface=Browser,
    instance=@app.InstanceName("demo") catch { _ => abort("valid inst") },
    primary_sidebar=Shown,
    window=Wide,
  )
  let (m1, _) = @state.step(m0, ConnectionChanged(Connected))
  let (m2, _) = @state.step(m1, ProjectsListed([proj]))
  let (m3, _) = @state.step(
    m2,
    WorkspacesListed(
      pid,
      Populated(
        @app.WorkspaceSet([ws], default_id=wid) catch {
          _ => abort("valid ws set")
        },
      ),
    ),
  )
  let req : @app.ReviewRequestSummary = {
    id: "rev-1",
    artifact_id: "ADR-08",
    artifact_title: "Review routing",
    artifact_kind: "ADR",
    artifact_path: Some("kb/adr/008.md"),
    revision: "v3",
    raci_role: Accountable,
    action_label: "Decide",
    workflow_trail: "Delivery -> Review",
    requester: "grace",
    author: Some("linus"),
    selection_reason: "Accountable owner",
    assignment_source: "review-policy.toml",
    authority_statement: "Architecture Owner",
    policy_version: "pol-v1",
    question: "Approve ADR-08?",
    progress_effect: "Unblocks merge.",
    previous_revision_label: Some("v2"),
    previous_revision_summary: "Prior summary",
    requested_change_summary: "Requested summary",
    linked_product: None,
    linked_capability: None,
    linked_component: None,
    can_respond: true,
    cannot_respond_reason: None,
    participation: {
      rule_label: "Single approval",
      satisfied: false,
      blocked: false,
      credited_count: 0,
      required_count: 1,
      outstanding_roles: ["Accountable"],
      summary: "Pending",
    },
    independence: {
      required_tier: 2,
      required_tier_label: "Tier 2",
      policy_enforced: true,
      status: Verified,
      summary: "Verified",
      conditions: [],
    },
    decisions: [],
  }
  let report : @app.WorkspaceReviewsReport = {
    workspace: wid,
    configured: true,
    actor: ConfiguredActor(actor="ada"),
    requests: [req],
    recent_notices: [],
    problems: [],
  }
  let target : @state.ReviewRef = {
    project: pid,
    workspace: wid,
    request_id: "rev-1",
  }
  let seq = m3.reviews_epoch(pid)
  let (m4, _) = @state.step(m3, ReviewsListed(pid, seq, report))
  let (m5, _) = @state.step(m4, ActionChosen(SetHomeView(MyReviews)))
  let (m6, _) = @state.step(m5, ReviewSelected(target, "v3"))
  let (m7, _) = @state.step(m6, ReviewComparisonOpened(target, "v3"))
  (m7, pid, wid)
}

///|
test "law: switching HomePersona preserves My reviews selection, draft note, and permissions" {
  @expect.for_all((seed : ReviewLawSeed) => {
    let (start, pid, wid) = law_review_model()
    let target : @state.ReviewRef = {
      project: pid,
      workspace: wid,
      request_id: "rev-1",
    }
    let draft = "note-\{seed.s}"
    let (m0, _) = @state.step(start, ReviewDraftChanged(draft))
    let mut model = m0
    let personas = @state.HomePersona::all()
    let mut state = seed.s
    for _ in 0..<8 {
      state = state ^ (state << 13)
      state = state ^ (state >> 7)
      state = state ^ (state << 17)
      let idx = (state % personas.length().to_uint64()).to_int()
      let (next, _) = @state.step(
        model,
        ActionChosen(SetHomePersona(personas[idx])),
      )
      model = next
      assert_eq(model.home_view, @state.HomeView::MyReviews)
      assert_eq(model.selected_review, Some(target))
      assert_eq(model.selected_review_revision, Some("v3"))
      assert_true(model.approval_view_open)
      assert_eq(model.review_draft_note, draft)
      assert_eq(model.pending_review_count(), 1)
    }
  })
}

///|
test "law: StaleRevision preserves arbitrary draft notes and emits zero auto-submit effects" {
  @expect.for_all((seed : ReviewLawSeed) => {
    let (start, pid, wid) = law_review_model()
    let target : @state.ReviewRef = {
      project: pid,
      workspace: wid,
      request_id: "rev-1",
    }
    let draft = "draft-\{seed.s}"
    let next_rev = "v\{(seed.s % 90UL + 4UL).to_string()}"
    let (m0, _) = @state.step(start, ReviewDraftChanged(draft))
    let (m_sub, _) = @state.step(
      m0,
      ReviewResponseSubmitted(target, "v3", Approve),
    )
    let req = m_sub.home_reviews().requests[0].request
    let updated_report : @app.WorkspaceReviewsReport = {
      workspace: wid,
      configured: true,
      actor: ConfiguredActor(actor="ada"),
      requests: [{ ..req, revision: next_rev, }],
      recent_notices: [],
      problems: [],
    }
    let (m1, effects) = @state.step(
      m_sub,
      ReviewResponseReplied(
        m_sub.review_submit_seq,
        target,
        StaleRevision(expected=next_rev, received="v3", report=updated_report),
      ),
    )
    assert_eq(m1.review_draft_note, draft)
    assert_eq(m1.selected_review_revision, Some(next_rev))
    assert_eq(effects.length(), 0)
  })
}
