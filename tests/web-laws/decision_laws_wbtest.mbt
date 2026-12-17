// Property-based domain laws for Wave 7 Task 3.1:
// - `DecisionSubTabMoved` always sets the requested sub-tab and emits a matching
//   `FocusElementId(tab.tab_id())` across arbitrary navigation sequences
// - Stale epoch monotonicity law: any `DecisionLoaded` or `DecisionFailed` whose
//   sequence number is `< current_epoch` leaves `decision` strictly unchanged

///|
#derive(Debug)
priv struct DecisionLawSeed {
  s : UInt64
}

///|
impl @quickcheck.Arbitrary for DecisionLawSeed with fn arbitrary(size, rs) {
  let _ = size
  { s: rs.next_uint64(), }
}

///|
impl @shrink.Shrink for DecisionLawSeed

///|
fn law_decision_model() -> (@state.Model, @app.ProjectId, @app.WorkspaceId) {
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
  let (m3, _) = @state.step(m2, HashChanged(ProjectRoute(pid)))
  let (m4, _) = @state.step(
    m3,
    WorkspacesListed(
      pid,
      Populated(
        @app.WorkspaceSet([ws], default_id=wid) catch {
          _ => abort("valid ws set")
        },
      ),
    ),
  )
  let (m5, _) = @state.step(m4, ReviewSurfaceChosen(ReviewDecision))
  (m5, pid, wid)
}

///|
fn law_decision_report(
  ws : @app.WorkspaceId,
  allow : Bool,
) -> @app.WorkspaceDecisionReport {
  let replay : @app.DecisionReplayEvidence = {
    policy_id: "mc.decisions/0.1.0",
    policy_digest: "sha256:0000",
    input_digest: "sha256:1111",
    canonical_input_json: "{}",
    allow,
    advisory_only_dry: true,
    mandatory_checks: [],
    advisory_checks: [],
    blocking_reasons: [],
    advisory_reasons: [],
    reviews_summary: {
      configured: false,
      problem_count: 0,
      required_count: 0,
      satisfied_count: 0,
      pending_count: 0,
      blocked_count: 0,
      approvals_complete: true,
      effective_tier: 1,
      missing_approvals: [],
    },
  }
  {
    workspace: ws,
    configured_dry: false,
    configured_reviews: false,
    dry_report: None,
    items: [],
    workspace_replay: replay,
    problems: [],
  }
}

///|
test "law: DecisionSubTabMoved always focuses the exact moved-to tab across arbitrary sequences" {
  @expect.for_all((seed : DecisionLawSeed) => {
    let (m0, _, _) = law_decision_model()
    let tabs = @state.DecisionSubTab::all()
    let mut cur = m0
    let mut state = seed.s
    for _ in 0..<8 {
      state = state ^ (state << 13)
      state = state ^ (state >> 7)
      state = state ^ (state << 17)
      let target = tabs[(state % tabs.length().to_uint64()).to_int()]
      let (next, effs) = @state.step(cur, DecisionSubTabMoved(target))
      assert_eq(next.decision.sub_tab, target)
      assert_true(effs.iter().any(e => e == FocusElementId(target.tab_id())))
      cur = next
    }
  })
}

///|
test "law: stale decision replies strictly older than current epoch never overwrite state" {
  @expect.for_all((seed : DecisionLawSeed) => {
    let (m0, _, wid) = law_decision_model()
    let refreshes = 1 + (seed.s % 4UL).to_int()
    let mut cur = m0
    for _ in 0..<refreshes {
      cur = @state.step(cur, DecisionRefreshRequested).0
    }
    let epoch = cur.decision_epoch(wid)
    assert_true(epoch > 0)
    let stale_seq : Int32 = (seed.s % epoch.to_uint64()).to_int()
    if stale_seq < epoch {
      let (after_loaded, _) = @state.step(
        cur,
        DecisionLoaded(wid, stale_seq, law_decision_report(wid, true)),
      )
      let (after_failed, _) = @state.step(
        cur,
        DecisionFailed(wid, stale_seq, "stale error"),
      )
      assert_eq(after_loaded.decision, cur.decision)
      assert_eq(after_failed.decision, cur.decision)
    }
  })
}
