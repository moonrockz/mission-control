///|
fn law_gate_facts(
  score : Int32,
  min_scorecard : Int32,
  error_findings : Int32,
  audit_findings : Int32,
) -> @app.WireRegoGateFacts {
  let d = @numerics.Decimal::from_int(score)
  {
    scored: true,
    score: Some(d),
    lowest_member_score: Some(d),
    member_count: 1,
    error_findings,
    rule_problems: 0,
    min_scorecard,
    stage: "implement",
    artifact_count: 2,
    tasks_completed: 2,
    tasks_total: 2,
    audit_findings,
    require_security_gate: false,
  }
}

///|
test "law: high DRY score never overrides missing approval or error finding" {
  @expect.for_all(
    (seed : TripleSeed) => {
      let s = pick(seed.a, 1000)
      let dry_score = 80 + s % 21
      let min_floor = 60 + pick(seed.b, 25)
      let score = 85 + pick(seed.c, 16)
      let missing_approval = s % 2 == 0
      let error_count = if missing_approval { 0 } else { 1 + s % 5 }
      let reviews : @app.DecisionReviewsSummaryDto = if missing_approval {
        {
          configured: true,
          problem_count: 0,
          required_count: 1,
          satisfied_count: 0,
          pending_count: 1,
          blocked_count: 0,
          approvals_complete: false,
          effective_tier: 2,
          missing_approvals: ["rev-1"],
        }
      } else {
        {
          configured: false,
          problem_count: 0,
          required_count: 0,
          satisfied_count: 0,
          pending_count: 0,
          blocked_count: 0,
          approvals_complete: true,
          effective_tier: 0,
          missing_approvals: [],
        }
      }
      let dry : @core.DryDecisionFacts = {
        present: true,
        change_score: Some(dry_score),
        score_complete: true,
        coverage: "complete",
        finding_count: 0,
        actionable_finding_count: 0,
        max_match_confidence: 0,
        max_reuse_confidence: 0,
        missing_count: 0,
        advisory_only: true,
      }
      let input = @core.rego_decision_input_of(
        law_gate_facts(score, min_floor, error_count, 0),
        reviews,
        dry,
      )
      match @core.evaluate_decision_replay(input) {
        Ok(ev) =>
          @expect.expect_all(st => {
            st.expect(ev.allow).to_equal(false)
            st.expect(@core.verify_decision_replay(ev)).to_equal(Verified)
          })
        Err(err) => fail(err)
      }
    },
    count=60U,
    max_size=20U,
  )
}

///|
test "law: advisory DRY findings never flip allow when mandatory gates pass" {
  @expect.for_all(
    (seed : TripleSeed) => {
      let actionable = pick(seed.a, 8)
      let missing = pick(seed.b, 3)
      let cov = if pick(seed.c, 2) == 0 { "partial" } else { "complete" }
      let dry : @core.DryDecisionFacts = {
        present: true,
        change_score: if missing == 0 {
          Some(if actionable * 10 >= 100 { 0 } else { 100 - actionable * 10 })
        } else {
          None
        },
        score_complete: missing == 0,
        coverage: cov,
        finding_count: actionable + pick(seed.c, 3),
        actionable_finding_count: actionable,
        max_match_confidence: if actionable > 0 {
          80
        } else {
          0
        },
        max_reuse_confidence: if actionable > 0 {
          92
        } else {
          0
        },
        missing_count: missing,
        advisory_only: true,
      }
      let reviews : @app.DecisionReviewsSummaryDto = {
        configured: true,
        problem_count: 0,
        required_count: 1,
        satisfied_count: 1,
        pending_count: 0,
        blocked_count: 0,
        approvals_complete: true,
        effective_tier: 2,
        missing_approvals: [],
      }
      let input = @core.rego_decision_input_of(
        law_gate_facts(95, 85, 0, 0),
        reviews,
        dry,
      )
      match @core.evaluate_decision_replay(input) {
        Ok(ev) => {
          let req_flag = ev.advisory_checks
            .iter()
            .any(c => {
              c.rego_rule == "data.mc.decisions.dry_decision_requested" &&
              c.passed == (actionable > 0)
            })
          let drifted = @core.verify_decision_replay({ ..ev, allow: false, })
            is VerdictDrift(..)
          @expect.expect_all(st => {
            st.expect(ev.allow).to_equal(true)
            st.expect(req_flag).to_equal(true)
            st.expect(@core.verify_decision_replay(ev)).to_equal(Verified)
            st.expect(drifted).to_equal(true)
          })
        }
        Err(err) => fail(err)
      }
    },
    count=60U,
    max_size=20U,
  )
}

///|
test "law: review gate evaluation is actor-invariant across all actor configurations" {
  let fixture_json =
    #|{
    #|  "workflow_owner": "owner",
    #|  "directory": {
    #|    "actors": [
    #|      { "id": "author", "display_name": "Author", "kind": "human", "active": true },
    #|      { "id": "rev1", "display_name": "Rev 1", "kind": "human", "active": true },
    #|      { "id": "watcher", "display_name": "Watcher", "kind": "human", "active": true },
    #|      { "id": "owner", "display_name": "Owner", "kind": "human", "active": true }
    #|    ],
    #|    "roles": [
    #|      { "role": "arch", "actor": "rev1" },
    #|      { "role": "obs", "actor": "watcher" }
    #|    ]
    #|  },
    #|  "rules": [
    #|    {
    #|      "id": "r-arch",
    #|      "policy_version": "v1",
    #|      "role": "accountable",
    #|      "target": { "kind": "role", "id": "arch" },
    #|      "participation": "any_member",
    #|      "required_tier": 2
    #|    },
    #|    {
    #|      "id": "r-obs",
    #|      "policy_version": "v1",
    #|      "role": "informed",
    #|      "target": { "kind": "role", "id": "obs" },
    #|      "participation": "any_member",
    #|      "required_tier": 1
    #|    }
    #|  ],
    #|  "requests": [
    #|    {
    #|      "id": "req-1",
    #|      "artifact_id": "item-1",
    #|      "artifact_title": "Item 1",
    #|      "artifact_kind": "Proposal",
    #|      "revision": "r1",
    #|      "author": "author",
    #|      "authored_revision": "r1",
    #|      "required_tier": 2,
    #|      "activity": "review"
    #|    }
    #|  ]
    #|}
  let fixture = match @core.parse_reviews_fixture(fixture_json) {
    Ok(f) => f
    Err(e) => fail(e)
  }
  let actors : Array[(String?, String?)] = [
    (None, None),
    (Some("author"), None),
    (Some("rev1"), None),
    (Some("watcher"), None),
    (None, Some("watcher")),
    (Some("unknown-user"), Some("rev1")),
  ]
  @expect.for_all(
    (seed : TripleSeed) => {
      let a = actors[pick(seed.a, actors.length())]
      let b = actors[pick(seed.b, actors.length())]
      let make = (pair : (String?, String?)) => @core.WorkspaceReviewsInputs::{
        reviews_config: {
          reviews_fixture: Some("fixtures/reviews.json"),
          actor: pair.0,
          problems: [],
        },
        work_config: @core.WorkspaceWorkConfig::defaults(),
        policy_rules: [],
        catalog_products: None,
        authenticated_login: pair.1,
        fixture: Some(fixture),
        problems: [],
      }
      @expect.expect(
        @core.evaluate_workspace_review_gates(make(a), [], [], 1000L),
      ).to_equal(@core.evaluate_workspace_review_gates(make(b), [], [], 1000L))
    },
    count=50U,
    max_size=20U,
  )
}

///|
test "law: complete DRY change_score equals max(0, 100 - sum(debit))" {
  let shared = "pub fn calc(x : Int, y : Int) -> Int {\n  let t = x + y\n  let z = t * 3\n  z - 1\n}\n"
  @expect.for_all(
    (seed : TripleSeed) => {
      let copies = pick(seed.a, 4)
      let files : Array[Json] = [
        {
          "side": "base",
          "repo": "demo",
          "revision": "base",
          "id": "urn:mc:res:01jf2m00000000000000000001",
          "path": "src/base.mbt",
          "language": "moonbit",
          "package_name": "demo/base",
          "targets": ["native"],
          "text": shared,
        },
        {
          "side": "candidate",
          "repo": "demo",
          "revision": "head",
          "id": "urn:mc:res:01jf2m00000000000000000001",
          "path": "src/base.mbt",
          "language": "moonbit",
          "package_name": "demo/base",
          "targets": ["native"],
          "text": shared,
        },
      ]
      for i in 0..<copies {
        let id = "urn:mc:res:01jf2m0000000000000000001\{i}"
        files.push({
          "side": "candidate",
          "repo": "demo",
          "revision": "head",
          "id": id,
          "path": "src/copy_\{i}.mbt",
          "language": "moonbit",
          "package_name": "demo/c\{i}",
          "targets": ["native"],
          "dependencies": { "demo/base": "allow:declared" },
          "text": "fn copy_\{i}(x : Int, y : Int) -> Int {\n  let t = x + y\n  let z = t * 3\n  z - 1\n}\n",
        })
      }
      let snap : Json = { "format": 1, "files": files }
      match @core.assess_dry_snapshot_text(snap.stringify()) {
        Ok(summary) => {
          let mut total_debit = 0
          for f in summary.findings {
            total_debit += f.debit
          }
          let expected = if total_debit >= 100 { 0 } else { 100 - total_debit }
          @expect.expect_all(st => {
            st.expect(summary.score_complete).to_equal(true)
            st.expect(summary.change_score).to_equal(Some(expected))
          })
        }
        Err(err) => fail(err)
      }
    },
    count=30U,
    max_size=20U,
  )
}
