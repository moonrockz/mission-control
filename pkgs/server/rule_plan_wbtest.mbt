// White-box operation tests for `read_rule_plan`: C14 bounded fixture and
// policy-file reads, companion Rego test reads, scope validation, live gate
// evaluation, SRV-6 limits, and agreement with `read_scorecard`
// (Tasks 4.3 & 4.4; also executed on Linux, Windows, and macOS by
// `.github/workflows/smoke-tests.yml`).

///|
fn rpw_dec(s : String) -> @numerics.Decimal {
  @numerics.Decimal(s) catch {
    _ => abort("invalid decimal: \{s}")
  }
}

///|
async fn call_rule_plan(
  app : App,
  workspace : @app.WorkspaceRef,
  scope : @app.WireRuleScope,
) -> @app.WireRulePlanReply {
  let req : @app.ReadRulePlan = { workspace, scope, }
  let raw = app.call(@app.read_rule_plan.name(), req.to_json())
  let reply : @app.WireRulePlanReply = @json.from_json(raw)
  // Verify strict round-trip decoding on every live server reply.
  let roundtrip : @app.WireRulePlanReply = @json.from_json(reply.to_json())
  assert_eq(roundtrip, reply)
  reply
}

///|
async fn expect_rule_plan(
  app : App,
  workspace : @app.WorkspaceRef,
  scope : @app.WireRuleScope,
) -> @app.WorkspaceRulePlan {
  guard call_rule_plan(app, workspace, scope) is Plan(plan) else {
    fail("expected Plan reply from read_rule_plan")
  }
  plan
}

///|
fn rpw_find_policy(
  plan : @app.WorkspaceRulePlan,
  key : String,
) -> @app.WirePolicy raise {
  match plan.policies.iter().find_first(p => p.key == key) {
    Some(p) => p
    None => fail("policy `\{key}` not found")
  }
}

///|
fn rpw_find_rule(
  plan : @app.WorkspaceRulePlan,
  name : String,
) -> @app.WirePlannedRule raise {
  match plan.rules.iter().find_first(r => r.name == name) {
    Some(r) => r
    None => fail("rule `\{name}` not found")
  }
}

///|
let wb_decisions_yaml : String =
  #|pack: decisions
  #|rules:
  #|  - name: decision-needs-owner
  #|    description: Every decision must name an owner.
  #|    severity: warn
  #|    weight: 5
  #|    select: { type: Decision }
  #|    require: { fields: [owner] }
  #|  - name: requirement-scenario-limit
  #|    description: A requirement has more than three scenarios.
  #|    severity: info
  #|    weight: 0.25
  #|    select: { type: Requirements Specification, baseline: proposed, part: { type: Requirement } }
  #|    parts: { of: { type: Scenario }, min: 0, max: 3 }
  #|tests:
  #|  - fixture: tests/owner
  #|    expect:
  #|      - rule: decision-needs-owner
  #|        path: /a.md
  #|

///|
let wb_review_rego : String =
  #|package mc.review
  #|
  #|# METADATA
  #|# scope: rule
  #|# description: Flags open questions in decisions.
  #|# custom:
  #|#   okf:
  #|#     rule: review-open-question
  #|#     severity: warn
  #|deny contains msg if {
  #|  some doc in input.documents
  #|  contains(doc.body, "OPEN QUESTION")
  #|  msg := {"path": doc.path, "message": "document contains an open question"}
  #|}
  #|

///|
let wb_review_test_rego : String =
  #|package mc.review
  #|
  #|test_flags_open_question if {
  #|  count(deny) == 1 with input as {"documents": [{"path": "/a.md", "body": "OPEN QUESTION: who?"}]}
  #|}
  #|
  #|test_clean_doc if {
  #|  count(deny) == 0 with input as {"documents": [{"path": "/a.md", "body": "All resolved."}]}
  #|}
  #|
  #|todo_test_future if {
  #|  false
  #|}
  #|

///|
let wb_team_design_yaml : String =
  #|pack: team-design
  #|rules:
  #|  - name: design-decision-needs-owner
  #|    description: Design decisions require an owner and reviewer.
  #|    severity: warn
  #|    weight: 2
  #|    replaces: decision-needs-owner
  #|    select: { type: Decision }
  #|    require: { fields: [owner, reviewer] }
  #|  - name: design-diagram-needs-caption
  #|    description: Every design diagram requires a caption.
  #|    severity: info
  #|    select: { type: Diagram }
  #|    require: { fields: [caption] }
  #|  - name: design-requirement-wording
  #|    description: Checks wording of requirements.
  #|    severity: warn
  #|    replaces: openspec-requirement-no-shall
  #|    select: { type: Requirements Specification, baseline: current }
  #|    section: Requirements
  #|

///|
async test "Task 4.3 & 4.4: design.md example, Same rules as the score, score changed by replacement, digest match, and read-only" {
  with_workspace_app(
    "rp-example",
    async fn(ws_dir) {
      @fs.write_file(
        below(ws_dir, "mission-control.toml"),
        (
          #|[kb]
          #|use = ["openspec", "rules/decisions.yaml", "policies/review.rego"]
          #|overridable = ["decision-needs-owner"]
          #|disable = ["frontmatter-unknown-key"]
          #|
          #|[kb.severity]
          #|link-broken = "error"
          #|
          #|[kb.weight]
          #|requirement-scenario-limit = "0.5"
          #|
        ),
      )
      // Root rule pack + passing fixture
      let rules_dir = below(ws_dir, "rules")
      mkdir_p(rules_dir)
      @fs.write_file(below(rules_dir, "decisions.yaml"), wb_decisions_yaml)
      let tests_dir = below(rules_dir, "tests")
      mkdir_p(tests_dir)
      let owner_dir = below(tests_dir, "owner")
      mkdir_p(owner_dir)
      @fs.write_file(
        below(owner_dir, "index.md"),
        "---\nokf_version: \"0.3\"\n---\n# Owner Fixture\n",
      )
      @fs.write_file(
        below(owner_dir, "a.md"),
        "---\ntype: Decision\ntitle: D1\n---\n# D1\n",
      )

      // Standalone Rego policy + companion test file
      let pol_dir = below(ws_dir, "policies")
      mkdir_p(pol_dir)
      @fs.write_file(below(pol_dir, "review.rego"), wb_review_rego)
      @fs.write_file(below(pol_dir, "review_test.rego"), wb_review_test_rego)

      // Bundle `design` with bundle layer + pack
      let design_dir = below(ws_dir, "design")
      mkdir_p(design_dir)
      let design_rules = below(design_dir, "rules")
      mkdir_p(design_rules)
      @fs.write_file(
        below(design_dir, "index.md"),
        "---\nokf_version: \"0.3\"\nx-mission-control:\n  use:\n    - rules/team-design.yaml\n---\n# Design\n",
      )
      @fs.write_file(
        below(design_rules, "team-design.yaml"),
        wb_team_design_yaml,
      )
      // A Decision doc in `design` missing `owner`: would lose 5 pts under PolicyRoot,
      // but in `design` `decision-needs-owner` is replaced by weight-0 `design-decision-needs-owner`.
      @fs.write_file(
        below(design_dir, "adr-1.md"),
        "---\ntype: Decision\ntitle: ADR 1\n---\n# ADR 1\n",
      )

      // OpenSpec tree with a change for `requirement-scenario-limit`
      let os_dir = below(ws_dir, "openspec")
      mkdir_p(os_dir)
      let changes_dir = below(os_dir, "changes")
      mkdir_p(changes_dir)
      let chg = below(changes_dir, "add-thing")
      mkdir_p(chg)
      @fs.write_file(
        below(chg, "proposal.md"),
        "# Add Thing\n\nSummary paragraph.\n",
      )
      @fs.write_file(below(chg, "design.md"), "# Design\n\nDesign paragraph.\n")
    },
    async fn(app, ws_ref, ws_dir) {
      let res_log = below(below(ws_dir, ".mission-control"), "resources.jsonl")
      assert_false(@fs.exists(res_log))

      let root_plan = expect_rule_plan(app, ws_ref, PolicyRoot)
      let design_sid = @core.workspace_bundle_source_id(
        ws_ref.workspace,
        "design",
      )
      let design_plan = expect_rule_plan(app, ws_ref, Bundle(source=design_sid))

      // Read-only guarantee: no resources.jsonl created.
      assert_false(@fs.exists(res_log))

      // Policies list is identical across scopes.
      assert_eq(root_plan.policies, design_plan.policies)
      assert_eq(root_plan.bundles, design_plan.bundles)
      assert_eq(root_plan.bundles.iter().map(b => b.location).collect(), [
        "design", "openspec", "rules/tests/owner",
      ])

      // PolicyRoot: link-broken has effective Error, default Warning, severity_layer PolicyRoot.
      let lb = rpw_find_rule(root_plan, "link-broken")
      assert_eq(lb.default_severity, Warning)
      assert_eq(lb.severity, Error)
      assert_eq(lb.severity_layer, Some(PolicyRoot))

      // Digest of rules/decisions.yaml matches read_document_text bit-for-bit!
      let doc_txt : @app.DocumentText = @json.from_json(
        app.call(
          @app.read_document_text.name(),
          @app.ReadDocumentText::{
            workspace: ws_ref,
            path: "rules/decisions.yaml",
          }.to_json(),
        ),
      )
      let dec_pol = rpw_find_policy(root_plan, "root:pack:rules/decisions.yaml")
      assert_eq(
        dec_pol.file,
        Some(
          Read(
            check=Passed,
            tests=Ran(passed=1, failed=0, skipped=0, errors=0, not_run=None),
            digest=doc_txt.fingerprint,
          ),
        ),
      )

      // Rego policy companion test file: 2 passed, 1 skipped.
      let rev_pol = rpw_find_policy(root_plan, "root:rego:policies/review.rego")
      guard rev_pol.file
        is Some(
          Read(
            check=Passed,
            tests=Ran(passed=2, failed=0, skipped=1, errors=0, not_run=None),
            ..
          ),
        ) else {
        fail("expected 2 passed, 1 skipped for policies/review.rego")
      }

      // Bundle `design`: design-decision-needs-owner is Active (default weight 2, effective 0),
      // decision-needs-owner is Replaced, and openspec-requirement-no-shall replacement is Refused(NotOverridable).
      let ddno = rpw_find_rule(design_plan, "design-decision-needs-owner")
      assert_eq(ddno.state, Active)
      assert_eq(ddno.default_weight, rpw_dec("2"))
      assert_eq(ddno.weight, rpw_dec("0"))
      let dno = rpw_find_rule(design_plan, "decision-needs-owner")
      assert_eq(dno.state, Replaced(by="design-decision-needs-owner"))
      let noshall = rpw_find_rule(design_plan, "openspec-requirement-no-shall")
      let drw = rpw_find_rule(design_plan, "design-requirement-wording")
      assert_eq(noshall.state, Active)
      assert_eq(drw.state, Active)
      assert_true(
        noshall.steps[1].changes
        .iter()
        .any(c => {
          c.change == ReplacedBy(rule="design-requirement-wording") &&
          c.source == RuleDefinition(source="rules/team-design.yaml") &&
          c.result == Refused(NotOverridable)
        }),
      )
      assert_true(
        drw.steps[1].changes
        .iter()
        .any(c => {
          c.change == Replaces(rule="openspec-requirement-no-shall") &&
          c.source == RuleDefinition(source="rules/team-design.yaml") &&
          c.result == Refused(NotOverridable)
        }),
      )
      let td_pol = rpw_find_policy(
        design_plan,
        "bundle:\{design_sid}:pack:rules/team-design.yaml",
      )
      assert_eq(td_pol.rules_can_have_weight, false)
      assert_eq(td_pol.replaces_scoring, [
        { rule: "decision-needs-owner", weight: rpw_dec("5"), },
      ])

      // Task 4.4 ("Same rules as the score"): read_scorecard rubric matches read_rule_plan weights 1-to-1!
      let ws_sc : @app.ScorecardReply = @json.from_json(
        app.call(
          @app.read_scorecard.name(),
          @app.ReadScorecardRequest::{ workspace: ws_ref, target: Workspace, }.to_json(),
        ),
      )
      let root_scoring : Array[(String, @numerics.Decimal)] = root_plan.rules
        .iter()
        .filter(r => r.state is Active && r.weight > @numerics.Decimal::zero())
        .map(r => (r.name, r.weight))
        .collect()
      let ws_rubric_rules : Array[(String, @numerics.Decimal)] = ws_sc.rubric.rules
        .iter()
        .map(r => (r.rule, r.weight))
        .collect()
      assert_eq(root_scoring, ws_rubric_rules)
      // Specifically verify requirement-scenario-limit = 0.5 in both.
      assert_eq(
        rpw_find_rule(root_plan, "requirement-scenario-limit").weight,
        rpw_dec("0.5"),
      )
      assert_true(
        ws_sc.rubric.rules
        .iter()
        .any(r => {
          r.rule == "requirement-scenario-limit" && r.weight == rpw_dec("0.5")
        }),
      )

      // Verify bundle `design` scorecard matches `design_plan` scoring rules AND `design/adr-1.md` does NOT lose 5 pts.
      let adr_sc : @app.ScorecardReply = @json.from_json(
        app.call(
          @app.read_scorecard.name(),
          @app.ReadScorecardRequest::{
            workspace: ws_ref,
            target: Document(path="design/adr-1.md"),
          }.to_json(),
        ),
      )
      let design_scoring : Array[(String, @numerics.Decimal)] = design_plan.rules
        .iter()
        .filter(r => r.state is Active && r.weight > @numerics.Decimal::zero())
        .map(r => (r.name, r.weight))
        .collect()
      let adr_rubric_rules : Array[(String, @numerics.Decimal)] = adr_sc.rubric.rules
        .iter()
        .map(r => (r.rule, r.weight))
        .collect()
      assert_eq(design_scoring, adr_rubric_rules)
      // `decision-needs-owner` is replaced by weight-0 rule, so `adr-1.md` has no 5-point deduction.
      assert_false(
        adr_sc.findings
        .iter()
        .any(f => {
          f.rule == "decision-needs-owner" &&
          f.points > @numerics.Decimal::zero()
        }),
      )
      assert_false(@fs.exists(res_log))
    },
  )
}

///|
async test "Scope of read_rule_plan: refuses unknown source ID and mount bundle at same location" {
  with_workspace_app(
    "rp-scope",
    async fn(ws_dir) {
      let design_dir = below(ws_dir, "design")
      mkdir_p(design_dir)
      @fs.write_file(
        below(design_dir, "index.md"),
        "---\nokf_version: \"0.3\"\n---\n# Workspace Design\n",
      )
    },
    async fn(app, ws_ref, _ws_dir) {
      // Workspace-tree `design` succeeds.
      let ws_design_sid = @core.workspace_bundle_source_id(
        ws_ref.workspace,
        "design",
      )
      let ok_plan = expect_rule_plan(app, ws_ref, Bundle(source=ws_design_sid))
      assert_eq(ok_plan.scope, Bundle(source=ws_design_sid))

      // Mount bundle at the exact same location `design` has a different SourceId and is refused.
      let mount_sid = @core.source_id_bundle(
        ws_ref.workspace,
        @app.BundleContainer::Mount(
          @app.SourceId("urn:mc:src:external-kb-11223344"),
        ),
        @app.BundleLocation::Subpath(@app.TreePath("design")),
        @app.SourceName("design"),
      )
      assert_true(mount_sid != ws_design_sid)
      let mount_err : String? = try {
        let _ = call_rule_plan(app, ws_ref, Bundle(source=mount_sid))
        None
      } catch {
        Refusal(msg) => Some(msg)
        other => fail("expected Refusal, got \{other}")
      }
      guard mount_err is Some(mmsg) else {
        fail("expected mount scope refusal")
      }
      assert_true(mmsg.contains(mount_sid.to_string()))

      // Unknown source ID is refused with a message naming that ID.
      let bogus_sid = @app.SourceId("urn:mc:src:no-such-bundle-00000000")
      let bogus_err : String? = try {
        let _ = call_rule_plan(app, ws_ref, Bundle(source=bogus_sid))
        None
      } catch {
        Refusal(msg) => Some(msg)
        other => fail("expected Refusal, got \{other}")
      }
      guard bogus_err is Some(bmsg) else {
        fail("expected unknown scope refusal")
      }
      assert_true(bmsg.contains("urn:mc:src:no-such-bundle-00000000"))
    },
  )
}

///|
async test "Layer steps, sibling bundles with different decisions, stray doc, self-check, and two sources of permit" {
  with_workspace_app(
    "rp-siblings",
    async fn(ws_dir) {
      @fs.write_file(
        below(ws_dir, "mission-control.toml"),
        (
          #|[kb]
          #|use = ["rules/decisions.yaml"]
          #|overridable = ["link-broken"]
          #|trust_lower_facts = ["decision-needs-owner"]
          #|
          #|[kb.severity]
          #|link-broken = "warn"
          #|
        ),
      )
      let rules_dir = below(ws_dir, "rules")
      mkdir_p(rules_dir)
      @fs.write_file(
        below(rules_dir, "decisions.yaml"),
        (
          #|pack: decisions
          #|rules:
          #|  - name: decision-needs-owner
          #|    severity: warn
          #|    trust-lower-facts: true
          #|    select: { type: Decision }
          #|    require: { fields: [owner] }
          #|
        ),
      )
      // Bundle `design`: raises link-broken to error, sets unknown rule, defines self-check replacing self-check.
      let design_dir = below(ws_dir, "design")
      mkdir_p(design_dir)
      let design_rules = below(design_dir, "rules")
      mkdir_p(design_rules)
      @fs.write_file(
        below(design_dir, "index.md"),
        (
          #|---
          #|okf_version: "0.3"
          #|x-mission-control:
          #|  use:
          #|    - rules/self.yaml
          #|  severity:
          #|    link-broken: error
          #|    no-such-rule: error
          #|---
          #|# Design
          #|
        ),
      )
      @fs.write_file(
        below(design_rules, "self.yaml"),
        (
          #|pack: self
          #|rules:
          #|  - name: self-check
          #|    severity: warn
          #|    replaces: self-check
          #|    select: { type: Decision }
          #|    require: { fields: [owner] }
          #|
        ),
      )
      // Bundle `ops`: no bundle layer.
      let ops_dir = below(ws_dir, "ops")
      mkdir_p(ops_dir)
      @fs.write_file(
        below(ops_dir, "index.md"),
        "---\nokf_version: \"0.3\"\n---\n# Ops\n",
      )
      // Stray document outside every bundle.
      let notes_dir = below(ws_dir, "notes")
      mkdir_p(notes_dir)
      @fs.write_file(below(notes_dir, "stray.md"), "# Stray Note\n\nHello.\n")
    },
    async fn(app, ws_ref, _ws_dir) {
      let root_plan = expect_rule_plan(app, ws_ref, PolicyRoot)
      // PolicyRoot scope has ONLY the PolicyRoot step for link-broken (no bundle layer step).
      let lb_root = rpw_find_rule(root_plan, "link-broken")
      assert_eq(lb_root.severity, Warning)
      assert_eq(lb_root.steps.length(), 1)
      assert_eq(lb_root.steps[0].layer, PolicyRoot)
      assert_true(
        lb_root.steps[0].changes
        .iter()
        .any(c => {
          c.change == SetSeverity(severity=Warning) &&
          c.source == Setting(file="mission-control.toml", key="kb.severity") &&
          c.result == Applied
        }),
      )

      // Two sources of `trust_lower_facts` permit on decision-needs-owner.
      let dno = rpw_find_rule(root_plan, "decision-needs-owner")
      assert_eq(dno.counted, EachFact)
      let permits = dno.steps[0].changes
        .iter()
        .filter(c => c.change == PermitLowerFacts && c.result == Applied)
        .collect()
      assert_eq(permits.length(), 2)
      assert_true(
        permits
        .iter()
        .any(c => c.source == RuleDefinition(source="rules/decisions.yaml")),
      )
      assert_true(
        permits
        .iter()
        .any(c => {
          c.source ==
          Setting(file="mission-control.toml", key="kb.trust_lower_facts")
        }),
      )

      // Stray document outside every bundle produces a PolicyRoot finding.
      assert_true(
        root_plan.rules
        .iter()
        .any(r => {
          r.findings
          .iter()
          .any(f => {
            f.subject == Document(path="notes/stray.md") &&
            f.evaluated_in == PolicyRoot
          })
        }),
      )

      // Bundle `design` scope: self-check has NotApplied(TargetIsSelf), no-such-rule is UnknownRule.
      let design_sid = @core.workspace_bundle_source_id(
        ws_ref.workspace,
        "design",
      )
      let design_plan = expect_rule_plan(app, ws_ref, Bundle(source=design_sid))
      let sc = rpw_find_rule(design_plan, "self-check")
      assert_eq(sc.state, Active)
      assert_eq(sc.steps.length(), 2)
      assert_true(
        sc.steps[1].changes
        .iter()
        .any(c => {
          c.change == Replaces(rule="self-check") &&
          c.result == NotApplied(TargetIsSelf)
        }),
      )
      assert_true(
        design_plan.problems
        .iter()
        .any(p => {
          match p {
            UnknownRule(
              rule="no-such-rule",
              layer=BundleLayer(label="design"),
              ..
            ) => true
            _ => false
          }
        }),
      )
    },
  )
}

///|
async test "Gates in a rule plan reply: item starts to fail Error Findings, starts to pass, and Unavailable on scoring error" {
  with_workspace_app(
    "rp-gates",
    async fn(ws_dir) {
      let os_dir = below(ws_dir, "openspec")
      let changes_dir = below(os_dir, "changes")
      let chg = below(changes_dir, "add-status")
      let specs = below(chg, "specs")
      let cap = below(specs, "status")
      mkdir_p(os_dir)
      mkdir_p(changes_dir)
      mkdir_p(chg)
      mkdir_p(specs)
      mkdir_p(cap)
      @fs.write_file(below(chg, "proposal.md"), "# Add Status\n\nSummary.\n")
      @fs.write_file(
        below(cap, "spec.md"),
        "# Status Delta\n\n## ADDED Requirements\n\n### Requirement: Emit status\nWHEN called, the server SHALL emit status.\n\n#### Scenario: Ok\n- **WHEN** called\n- **THEN** ok\n",
      )
    },
    async fn(app, ws_ref, ws_dir) {
      let spec_file = below(
        below(
          below(below(below(ws_dir, "openspec"), "changes"), "add-status"),
          "specs",
        ),
        "status",
      )
      let spec_path = below(spec_file, "spec.md")
      let item_id = Show::to_string(
        @core.live_intent_id_for_path(
          ws_ref.workspace,
          "openspec/changes/add-status/proposal.md",
        ).unwrap(),
      )

      // 1. Clean: add-status passes Error Findings.
      let p1 = expect_rule_plan(app, ws_ref, PolicyRoot)
      let g1 = p1.gates.gates
        .iter()
        .find_first(g => g.name == "Error Findings")
        .unwrap()
      assert_eq(g1.failing, Evaluated([]))

      // 2. Introduce an error finding (missing SHALL in requirement -> openspec-requirement-no-shall is Error).
      @fs.write_file(
        spec_path, "# Status Delta\n\n## ADDED Requirements\n\n### Requirement: Emit status\nThe server emits status.\n\n#### Scenario: Ok\n- **WHEN** called\n- **THEN** ok\n",
      )
      let p2 = expect_rule_plan(app, ws_ref, PolicyRoot)
      let g2 = p2.gates.gates
        .iter()
        .find_first(g => g.name == "Error Findings")
        .unwrap()
      assert_eq(g2.failing, Evaluated([item_id]))

      // 3. Fix the error finding -> add-status passes Error Findings again.
      @fs.write_file(
        spec_path, "# Status Delta\n\n## ADDED Requirements\n\n### Requirement: Emit status\nWHEN called, the server SHALL emit status.\n\n#### Scenario: Ok\n- **WHEN** called\n- **THEN** ok\n",
      )
      let p3 = expect_rule_plan(app, ws_ref, PolicyRoot)
      let g3 = p3.gates.gates
        .iter()
        .find_first(g => g.name == "Error Findings")
        .unwrap()
      assert_eq(g3.failing, Evaluated([]))

      // 4. Scoring failure -> gates report Unavailable while rule plan succeeds.
      app.scoring_error_hook.val = Some(_ => {
        Some(
          @scoring.ScoringError::Arithmetic(
            target="test",
            error=@numerics.DecimalError::DivisionByZero,
          ),
        )
      })
      let p4 = expect_rule_plan(app, ws_ref, PolicyRoot)
      for gate in p4.gates.gates {
        assert_true(gate.failing is Unavailable(..))
      }
      app.scoring_error_hook.val = None
    },
  )
}

///|
async test "Bounded reads: fixtures (pass, missing, escaping symlink, unreadable), escaping Rego test symlink, and 262145-byte pack reads 0 bytes" {
  with_case(async fn(case) {
    let platform = test_platform()
    let ws_dir = case.make("rp-bounded-ws")
    let outside_dir = case.make("rp-bounded-outside")
    @fs.write_file(
      below(outside_dir, "index.md"),
      "---\nokf_version: \"0.3\"\n---\n# Secret Outside\n",
    )
    @fs.write_file(
      below(outside_dir, "a.md"),
      "---\ntype: Decision\ntitle: Secret\n---\n# Secret\n",
    )
    @fs.write_file(
      below(outside_dir, "secret_test.rego"),
      "package mc.review\ntest_secret if { true }\n",
    )

    @fs.write_file(
      below(ws_dir, "mission-control.toml"),
      (
        #|[kb]
        #|use = ["rules/fixtures.yaml", "rules/huge.yaml", "policies/review.rego"]
        #|
      ),
    )
    let rules_dir = below(ws_dir, "rules")
    mkdir_p(rules_dir)
    let tests_dir = below(rules_dir, "tests")
    mkdir_p(tests_dir)
    // 1. Passing fixture
    let pass_dir = below(tests_dir, "pass")
    mkdir_p(pass_dir)
    @fs.write_file(
      below(pass_dir, "index.md"),
      "---\nokf_version: \"0.3\"\n---\n# Pass\n",
    )
    @fs.write_file(
      below(pass_dir, "a.md"),
      "---\ntype: Decision\ntitle: A\n---\n# A\n",
    )
    // 2. Escaping directory symlink (junction on Windows, needs no privilege!)
    @fs.symlink(target=outside_dir, below(tests_dir, "escape"))
    // 3. Unreadable fixture file (POSIX only; Windows ACLs don't support chmod 000)
    let test_unreadable = !(@async.platform is Windows)
    let unread_dir = below(tests_dir, "unreadable")
    if test_unreadable {
      mkdir_p(unread_dir)
      @fs.write_file(
        below(unread_dir, "index.md"),
        "---\nokf_version: \"0.3\"\n---\n# Unreadable\n",
      )
      @fs.write_file(below(unread_dir, "a.md"), "---\ntype: Decision\n---\n")
      @fs.chmod(below(unread_dir, "a.md"), 0o000)
    }
    defer @async.protect_from_cancel(() => {
      if test_unreadable {
        @fs.chmod(below(unread_dir, "a.md"), 0o644) catch {
          _ => ()
        }
      }
    })

    let pack_yaml = if test_unreadable {
      (
        #|pack: fix
        #|rules:
        #|  - name: decision-needs-owner
        #|    severity: warn
        #|    select: { type: Decision }
        #|    require: { fields: [owner] }
        #|tests:
        #|  - fixture: tests/pass
        #|    expect:
        #|      - rule: decision-needs-owner
        #|        path: /a.md
        #|  - fixture: tests/missing
        #|    expect: []
        #|  - fixture: tests/escape
        #|    expect: []
        #|  - fixture: tests/unreadable
        #|    expect: []
        #|
      )
    } else {
      (
        #|pack: fix
        #|rules:
        #|  - name: decision-needs-owner
        #|    severity: warn
        #|    select: { type: Decision }
        #|    require: { fields: [owner] }
        #|tests:
        #|  - fixture: tests/pass
        #|    expect:
        #|      - rule: decision-needs-owner
        #|        path: /a.md
        #|  - fixture: tests/missing
        #|    expect: []
        #|  - fixture: tests/escape
        #|    expect: []
        #|
      )
    }
    @fs.write_file(below(rules_dir, "fixtures.yaml"), pack_yaml)

    // Oversized policy file: exact 262,145 bytes.
    let huge_buf = StringBuilder()
    huge_buf.write_string("pack: huge\nrules: []\n# ")
    while huge_buf.to_string().length() < 262_145 {
      huge_buf.write_string("aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa")
    }
    let huge_text = huge_buf.to_string().unsafe_substring(start=0, end=262_145)
    assert_eq(huge_text.length(), 262_145)
    @fs.write_file(below(rules_dir, "huge.yaml"), huge_text)

    // Standalone Rego policy with escaping companion `_test.rego` (via symlinked directory or file).
    let pol_dir = below(ws_dir, "policies")
    mkdir_p(pol_dir)
    @fs.write_file(below(pol_dir, "review.rego"), wb_review_rego)
    let mut created_rego_link = false
    try {
      @fs.symlink(
        target=below(outside_dir, "secret_test.rego"),
        below(pol_dir, "review_test.rego"),
        force_symlink=true,
      )
      created_rego_link = true
    } catch {
      // Windows raises ERROR_PRIVILEGE_NOT_HELD (1314) when file symlinks
      // require Developer Mode or elevated privileges; skip only that check.
      @os_error.OSError(1314, ..) if @async.platform is Windows => ()
      err => raise err
    }

    let ws_path = @core.FolderPath::FolderPath(ws_dir, platform)
    let ws_id = @core.workspace_id_of(ws_path)
    let (list1, admission, _) = @core.ProjectList::empty().admit(
      PlainFolder(@core.ValidatedFolder::of_path(ws_path)),
      title=@app.ProjectTitle::ProjectTitle("rp-bounded"),
      caption=None,
      millis(1000L),
    )
    let proj_id = match admission {
      Added(entry, _) | Existing(entry, _) => entry.id
    }
    @async.with_task_group(async fn(group) {
      let app = App(
        case.app.folder,
        case.app.version,
        list1,
        states=FolderStates(group, check=folder_state),
        machine=RealMachine::RealMachine(group) as &Machine,
        publish=(_, _) => (),
        has_view=_ => false,
        stop=() => (),
        now=case.app.now,
      )
      let opened_files : Array[String] = []
      app.on_policy_file_read.val = Some(path => opened_files.push(path))
      let ws_ref : @app.WorkspaceRef = { project: proj_id, workspace: ws_id, }
      let plan = expect_rule_plan(app, ws_ref, PolicyRoot)

      // 262,145-byte pack MUST NOT be opened or read (0 bytes read!).
      assert_false(opened_files.contains("rules/huge.yaml"))
      assert_true(opened_files.contains("rules/fixtures.yaml"))
      let huge_pol = rpw_find_policy(plan, "root:pack:rules/huge.yaml")
      assert_eq(
        huge_pol.file,
        Some(
          TooLarge(
            path="rules/huge.yaml",
            size_bytes=262145L,
            limit_bytes=262144L,
          ),
        ),
      )
      let rpi = rpw_find_rule(plan, "rule-pack-invalid")
      assert_true(
        rpi.findings
        .iter()
        .any(f => {
          f.subject == PolicyFile(path="rules/huge.yaml") &&
          f.line is None &&
          f.message.contains("262144")
        }),
      )

      // Fixture tests: 1 passed, errors for missing, escaping symlink, and unreadable file!
      let fix_pol = rpw_find_policy(plan, "root:pack:rules/fixtures.yaml")
      let expected_errors = if test_unreadable { 3 } else { 2 }
      guard fix_pol.file
        is Some(
          Read(
            check=Passed,
            tests=Ran(passed=1, failed=0, skipped=0, errors~, not_run=None),
            ..
          ),
        ) else {
        fail("expected Ran tests for rules/fixtures.yaml")
      }
      assert_eq(errors, expected_errors)
      assert_true(
        plan.problems.iter().any(p => p is File(path="tests/missing", ..)),
      )
      assert_true(
        plan.problems.iter().any(p => p is File(path="tests/escape", ..)),
      )
      if test_unreadable {
        assert_true(
          plan.problems
          .iter()
          .any(p => p is File(path="tests/unreadable/a.md", ..)),
        )
      }

      // Escaping Rego companion test file -> NotRun(InputUnavailable) + File problem naming it.
      if created_rego_link {
        let rev_pol = rpw_find_policy(plan, "root:rego:policies/review.rego")
        guard rev_pol.file
          is Some(Read(check=Passed, tests=NotRun(InputUnavailable), ..)) else {
          fail("expected NotRun(InputUnavailable) for escaping _test.rego")
        }
        assert_true(
          plan.problems
          .iter()
          .any(p => p is File(path="policies/review_test.rego", ..)),
        )
      }
    })
  })
}

///|
async test "Invalid settings, ignored local/user config, broken config TOML, bundle index > 2 MiB, sibling broken pack, replaced rule-pack-invalid, and TooLarge reply" {
  // 1. Invalid severity setting + ignored mission-control.local.toml + ignored user config.
  with_case(async fn(case) {
    let platform = test_platform()
    let ws_dir = case.make("rp-invalid-cfg")
    let fake_home = case.make("rp-fake-home")
    let user_cfg_dir = below(below(fake_home, ".config"), "mission-control")
    mkdir_p(below(fake_home, ".config"))
    mkdir_p(user_cfg_dir)
    @fs.write_file(
      below(user_cfg_dir, "config.toml"),
      "[kb.weight]\nlink-broken = \"9\"\n",
    )
    @fs.write_file(
      below(ws_dir, "mission-control.toml"),
      "[kb.severity]\nlink-broken = \"loud\"\n",
    )
    @fs.write_file(
      below(ws_dir, "mission-control.local.toml"),
      "[kb.weight]\nlink-broken = \"7\"\n",
    )
    let ws_path = @core.FolderPath::FolderPath(ws_dir, platform)
    let ws_id = @core.workspace_id_of(ws_path)
    let (list1, admission, _) = @core.ProjectList::empty().admit(
      PlainFolder(@core.ValidatedFolder::of_path(ws_path)),
      title=@app.ProjectTitle::ProjectTitle("rp-invalid-cfg"),
      caption=None,
      millis(1000L),
    )
    let proj_id = match admission {
      Added(entry, _) | Existing(entry, _) => entry.id
    }
    let host_env : @core.HostEnv = {
      platform,
      system_config_dir: None,
      user_config_dir: Some(
        @core.FolderPath::FolderPath(user_cfg_dir, platform),
      ),
      env_vars: [
        ("HOME", fake_home),
        ("XDG_CONFIG_HOME", below(fake_home, ".config")),
        ("APPDATA", fake_home),
      ],
    }
    @async.with_task_group(async fn(group) {
      let app = App(
        case.app.folder,
        case.app.version,
        list1,
        states=FolderStates(group, check=folder_state),
        machine=RealMachine::RealMachine(group) as &Machine,
        host_env~,
        publish=(_, _) => (),
        has_view=_ => false,
        stop=() => (),
        now=case.app.now,
      )
      let ws_ref : @app.WorkspaceRef = { project: proj_id, workspace: ws_id, }
      let plan = expect_rule_plan(app, ws_ref, PolicyRoot)
      // Invalid severity problem names mission-control.toml and link-broken; link-broken keeps default Warning and weight 0.
      assert_true(
        plan.problems
        .iter()
        .any(p => {
          match p {
            Setting(path="mission-control.toml", key~, ..) =>
              key.contains("link-broken")
            _ => false
          }
        }),
      )
      let lb = rpw_find_rule(plan, "link-broken")
      assert_eq(lb.severity, Warning)
      assert_eq(lb.weight, rpw_dec("0"))
      // Local override and user config files are NEVER in root:config.files.
      let cfg_pol = rpw_find_policy(plan, "root:config")
      assert_eq(cfg_pol.files, Some(["mission-control.toml"]))
    })
  })

  // 2. Unparseable mission-control.toml + bundle index > 2 MiB + TooLarge reply.
  with_workspace_app(
    "rp-broken-toml-and-big-index",
    async fn(ws_dir) {
      @fs.write_file(below(ws_dir, "mission-control.toml"), "[kb\nbroken = =")
      let design_dir = below(ws_dir, "design")
      mkdir_p(design_dir)
      // > 2 MiB index.md (2,097,152 + 100 bytes).
      let big = StringBuilder()
      big.write_string(
        "---\nokf_version: \"0.3\"\nx-mission-control:\n  severity:\n    link-broken: error\n---\n# Huge\n",
      )
      let chunk = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef\n"
      for _ in 0..<32800 {
        big.write_string(chunk)
      }
      @fs.write_file(below(design_dir, "index.md"), big.to_string())
      @fs.write_file(
        below(design_dir, "a.md"),
        "---\ntype: Guide\ntitle: A\n---\n# A\n",
      )
    },
    async fn(app, ws_ref, _ws_dir) {
      let design_sid = @core.workspace_bundle_source_id(
        ws_ref.workspace,
        "design",
      )
      let plan = expect_rule_plan(app, ws_ref, Bundle(source=design_sid))
      // Broken TOML recorded as File problem naming mission-control.toml and in root:config.files.
      assert_true(
        plan.problems
        .iter()
        .any(p => p is File(path="mission-control.toml", ..)),
      )
      assert_eq(
        rpw_find_policy(plan, "root:config").files,
        Some(["mission-control.toml"]),
      )
      // Bundle `design` with > 2 MiB index.md: in bundles with has_layer=false, no design policy group, File problem naming design/index.md & 2 MiB.
      let d_bundle = plan.bundles
        .iter()
        .find_first(b => b.source == design_sid)
        .unwrap()
      assert_eq(d_bundle.has_layer, false)
      assert_false(
        plan.policies.iter().any(p => p.layer == BundleLayer(label="design")),
      )
      assert_true(
        plan.problems
        .iter()
        .any(p => {
          match p {
            File(path="design/index.md", reason~) => reason.contains("2 MiB")
            _ => false
          }
        }),
      )
      // Verify agreement with read_scorecard for a document of `design` (same problem naming design/index.md & 2 MiB).
      let sc_design : @app.ScorecardReply = @json.from_json(
        app.call(
          @app.read_scorecard.name(),
          @app.ReadScorecardRequest::{
            workspace: ws_ref,
            target: Document(path="design/a.md"),
          }.to_json(),
        ),
      )
      assert_true(
        sc_design.problems
        .iter()
        .any(p => p.contains("design/index.md") && p.contains("2 MiB")),
      )

      // Reply above size limit -> WireRulePlanReply::TooLarge (same scope).
      app.rule_plan_limits.val = @core.RulePlanLimits(max_reply_bytes=500L)
      let tl = call_rule_plan(app, ws_ref, Bundle(source=design_sid))
      guard tl is TooLarge(limit_bytes=500L, size_bytes~, policies~, rules~) else {
        fail("expected TooLarge reply")
      }
      assert_true(size_bytes > 500L)
      assert_eq(policies, plan.policies.length())
      assert_eq(rules, plan.rules.length())
      app.rule_plan_limits.val = @core.RulePlanLimits::default()
    },
  )

  // 3. Invalid pack in sibling bundle `ops` vs `design`, and root pack replacing `rule-pack-invalid`.
  with_workspace_app(
    "rp-invalid-packs",
    async fn(ws_dir) {
      @fs.write_file(
        below(ws_dir, "mission-control.toml"),
        "[kb]\nuse = [\"rules/own-invalid.yaml\", \"rules/bad-root.yaml\"]\n",
      )
      let rules_dir = below(ws_dir, "rules")
      mkdir_p(rules_dir)
      @fs.write_file(
        below(rules_dir, "own-invalid.yaml"),
        (
          #|pack: own-invalid
          #|rules:
          #|  - name: team-pack-invalid
          #|    severity: warn
          #|    replaces: rule-pack-invalid
          #|    select: { type: Decision }
          #|    require: { fields: [owner] }
          #|
        ),
      )
      @fs.write_file(
        below(rules_dir, "bad-root.yaml"),
        "pack: bad-root\nrules:\n  - name: Bad_Root\n",
      )
      let design_dir = below(ws_dir, "design")
      mkdir_p(design_dir)
      @fs.write_file(
        below(design_dir, "index.md"),
        "---\nokf_version: \"0.3\"\n---\n# Design\n",
      )
      let ops_dir = below(ws_dir, "ops")
      mkdir_p(ops_dir)
      let ops_rules = below(ops_dir, "rules")
      mkdir_p(ops_rules)
      @fs.write_file(
        below(ops_dir, "index.md"),
        "---\nokf_version: \"0.3\"\nx-mission-control:\n  use: [rules/ops.yaml]\n---\n# Ops\n",
      )
      @fs.write_file(
        below(ops_rules, "ops.yaml"),
        "pack: ops\nrules:\n  - name: Bad_Ops\n",
      )
    },
    async fn(app, ws_ref, _ws_dir) {
      let design_sid = @core.workspace_bundle_source_id(
        ws_ref.workspace,
        "design",
      )
      let ops_sid = @core.workspace_bundle_source_id(ws_ref.workspace, "ops")
      let design_plan = expect_rule_plan(app, ws_ref, Bundle(source=design_sid))
      // Sibling `ops` broken pack is listed with failed check and File problem,
      // and `rule-pack-invalid` has 0 findings (both because it's a sibling AND because root replaced it).
      let ops_pol = rpw_find_policy(
        design_plan,
        "bundle:\{ops_sid}:pack:rules/ops.yaml",
      )
      assert_true(
        match ops_pol.file {
          Some(Read(check=Failed(line=3, ..), tests=NotRun(CheckFailed), ..)) =>
            true
          _ => false
        },
      )
      let bad_root_pol = rpw_find_policy(
        design_plan, "root:pack:rules/bad-root.yaml",
      )
      assert_true(
        match bad_root_pol.file {
          Some(Read(check=Failed(line=3, ..), tests=NotRun(CheckFailed), ..)) =>
            true
          _ => false
        },
      )
      assert_true(
        design_plan.problems
        .iter()
        .any(p => p is File(path="rules/bad-root.yaml", ..)),
      )
      assert_true(
        design_plan.problems
        .iter()
        .any(p => p is File(path="rules/ops.yaml", ..)),
      )
      let rpi = rpw_find_rule(design_plan, "rule-pack-invalid")
      assert_eq(rpi.state, Replaced(by="team-pack-invalid"))
      assert_eq(rpi.finding_count, 0)
    },
  )
}

///|
test "parent_folder_of_pack resolves both POSIX slash and Windows backslash pack paths" {
  let posix_root = @core.FolderPath("/ws", @core.Platform::Linux)
  assert_eq(
    parent_folder_of_pack(posix_root, "rules/decisions.yaml").map(p => {
      p.to_string()
    }),
    Some("/ws/rules"),
  )
  assert_eq(
    parent_folder_of_pack(posix_root, "decisions.yaml").map(p => p.to_string()),
    Some("/ws"),
  )
  let win_root = @core.FolderPath("C:\\ws", @core.Platform::Windows)
  assert_eq(
    parent_folder_of_pack(win_root, "rules\\decisions.yaml").map(p => {
      p.to_string()
    }),
    Some("C:\\ws\\rules"),
  )
  assert_eq(
    parent_folder_of_pack(win_root, "rules/sub/decisions.yaml").map(p => {
      p.to_string()
    }),
    Some("C:\\ws\\rules\\sub"),
  )
  assert_eq(
    parent_folder_of_pack(win_root, "decisions.yaml").map(p => p.to_string()),
    Some("C:\\ws"),
  )
}

///|
async test "read_rule_plan handles >256-char nested bundle root_rel without aborting" {
  // On Windows without long-path support, creating a >260-char nested directory
  // may fail at OS level; the pure TreePathError path is also covered in
  // `pkgs/server/core/rule_plan_reply_test.mbt`.
  let seg_a = "a".repeat(130)
  let seg_b = "b".repeat(130)
  let long_rel = "\{seg_a}/\{seg_b}"
  assert_eq(long_rel.length(), 261)
  let created_long = Ref(false)
  with_workspace_app(
    "rp-long-bundle",
    async fn(ws_dir) {
      let valid_dir = below(ws_dir, "docs")
      mkdir_p(valid_dir)
      @fs.write_file(
        below(valid_dir, "index.md"),
        "---\nokf_version: \"0.3\"\n---\n# Docs\n",
      )
      let dir_a = below(ws_dir, seg_a)
      let dir_b = below(dir_a, seg_b)
      try {
        mkdir_p(dir_a)
        mkdir_p(dir_b)
        @fs.write_file(
          below(dir_b, "index.md"),
          "---\nokf_version: \"0.3\"\n---\n# Deep\n",
        )
        created_long.val = true
      } catch {
        _ if @async.platform is Windows => ()
        err => raise err
      }
    },
    async fn(app, ws_ref, _ws_dir) {
      let plan = expect_rule_plan(app, ws_ref, PolicyRoot)
      // Valid bundle is still present and `read_rule_plan` did not abort.
      assert_true(plan.bundles.iter().any(b => b.location == "docs"))
      if created_long.val {
        assert_false(plan.bundles.iter().any(b => b.location == long_rel))
        assert_true(
          plan.problems
          .iter()
          .any(p => p is File(path~, ..) && path == "\{long_rel}/index.md"),
        )
      }
    },
  )
}

///|
async test "read_rule_plan confines dictionary auditing to committed in-workspace sources only" {
  with_case(async fn(case) {
    let platform = test_platform()
    let ws_dir = case.make("rp-dict-committed")
    let local_dict = below(ws_dir, "local-glossary")
    mkdir_p(local_dict)
    @fs.write_file(
      below(local_dict, "local.ttl"),
      (
        #|@prefix skos: <http://www.w3.org/2004/02/skos/core#> .
        #|@prefix owl: <http://www.w3.org/2002/07/owl#> .
        #|@prefix loc: <https://local.example/dict/> .
        #|loc:pan a skos:Concept ;
        #|  skos:prefLabel "Primary Account Number" .
        #|loc:cc-old a skos:Concept ;
        #|  skos:prefLabel "LOCAL_OLD_TERM" ;
        #|  owl:deprecated true ;
        #|  skos:related loc:pan .
      ),
    )
    let user_dict = case.make("user-dict")
    @fs.write_file(
      below(user_dict, "org.ttl"),
      (
        #|@prefix skos: <http://www.w3.org/2004/02/skos/core#> .
        #|@prefix owl: <http://www.w3.org/2002/07/owl#> .
        #|@prefix org: <https://org.example/dict/> .
        #|org:pan a skos:Concept ;
        #|  skos:prefLabel "Account Number" .
        #|org:legacy a skos:Concept ;
        #|  skos:prefLabel "USER_OLD_TERM" ;
        #|  owl:deprecated true ;
        #|  skos:related org:pan .
      ),
    )
    // Committed project config has no dictionary mounts; local override and user
    // config add dictionary mounts that must NOT affect `read_rule_plan`!
    @fs.write_file(below(ws_dir, "mission-control.toml"), "[kb]\n")
    let local_mount_toml =
      #|[workspace.mounts.local-dict]
      #|kind = "folder"
      #|role = "dictionary"
      #|path = "local-glossary"
      #|
    @fs.write_file(
      below(ws_dir, "mission-control.local.toml"),
      local_mount_toml,
    )
    @fs.write_file(below(ws_dir, "mission-control.user.toml"), local_mount_toml)
    let user_cfg_dir = case.make("rp-user-cfg")
    @fs.write_file(
      below(user_cfg_dir, "mission-control.toml"),
      (
        $|[workspace.mounts.user-dict]
        $|kind = "folder"
        $|role = "dictionary"
        $|path = "\{user_dict.replace_all(old="\\", new="\\\\")}"
        $|
      ),
    )
    let os_dir = below(ws_dir, "openspec")
    let changes_dir = below(os_dir, "changes")
    let chg_dir = below(changes_dir, "audit")
    mkdir_p(os_dir)
    mkdir_p(changes_dir)
    mkdir_p(chg_dir)
    @fs.write_file(
      below(chg_dir, "proposal.md"),
      "# Audit\n\nMentions LOCAL_OLD_TERM and USER_OLD_TERM in prose.\n",
    )
    @fs.write_file(below(chg_dir, "design.md"), "# Design\n\nDesign details.\n")
    let ws_path = @core.FolderPath::FolderPath(ws_dir, platform)
    let ws_id = @core.workspace_id_of(ws_path)
    let (list1, admission, _) = @core.ProjectList::empty().admit(
      PlainFolder(@core.ValidatedFolder::of_path(ws_path)),
      title=@app.ProjectTitle::ProjectTitle("rp-dict-committed"),
      caption=None,
      millis(1000L),
    )
    let proj_id = match admission {
      Added(entry, _) | Existing(entry, _) => entry.id
    }
    let host_env : @core.HostEnv = {
      platform,
      system_config_dir: None,
      user_config_dir: Some(
        @core.FolderPath::FolderPath(user_cfg_dir, platform),
      ),
      env_vars: [],
    }
    @async.with_task_group(async fn(group) {
      let app = App(
        case.app.folder,
        case.app.version,
        list1,
        states=FolderStates(group, check=folder_state),
        machine=RealMachine::RealMachine(group) as &Machine,
        host_env~,
        publish=(_, _) => (),
        has_view=_ => false,
        stop=() => (),
        now=case.app.now,
      )
      let ws_ref : @app.WorkspaceRef = { project: proj_id, workspace: ws_id, }
      // Sanity check: the interactive dictionary view DOES see both mounted dictionaries.
      let full_dict : @app.WorkspaceDictionary = @json.from_json(
        app.call(@app.list_workspace_dictionary.name(), ws_ref.to_json()),
      )
      guard full_dict.findings.length() >= 2 else {
        fail(
          "expected >= 2 findings in full_dict, got \{@debug.to_string(full_dict)}",
        )
      }

      // `read_rule_plan` MUST ignore both local and user mounts!
      let plan = expect_rule_plan(app, ws_ref, PolicyRoot)
      let dep_rule = rpw_find_rule(plan, "dictionary-deprecated-synonym")
      assert_eq(dep_rule.finding_count, 0)
      let dict_gate = plan.gates.gates
        .iter()
        .find_first(g => g.name == "Data Dictionary Hygiene")
        .unwrap()
      assert_eq(dict_gate.failing, Evaluated([]))
    })
  })
}

///|
async test "Symlink existence oracle eliminated across policy, companion Rego, and fixture readers" {
  with_case(async fn(case) {
    let platform = test_platform()
    let ws_dir = case.make("rp-symlink-oracle")
    let outside_dir = case.make("rp-outside-oracle")
    @fs.write_file(
      below(outside_dir, "exists.yaml"),
      "pack: secret\nrules: []\n",
    )
    @fs.write_file(
      below(outside_dir, "exists_test.rego"),
      "package mc.review\ntest_x if { true }\n",
    )
    let outside_fixture = below(outside_dir, "exists_dir")
    mkdir_p(outside_fixture)
    @fs.write_file(
      below(outside_fixture, "index.md"),
      "---\nokf_version: \"0.3\"\n---\n# Outside\n",
    )

    let rules_dir = below(ws_dir, "rules")
    let tests_dir = below(rules_dir, "tests")
    let pol_dir = below(ws_dir, "policies")
    let fix_inside = below(tests_dir, "inside")
    mkdir_p(rules_dir)
    mkdir_p(tests_dir)
    mkdir_p(pol_dir)
    mkdir_p(fix_inside)
    @fs.write_file(
      below(fix_inside, "index.md"),
      "---\nokf_version: \"0.3\"\n---\n# Inside\n",
    )

    // Directory symlink -> outside_dir (junction on Windows, needs no privilege).
    @fs.symlink(target=outside_dir, below(ws_dir, "sym_dir"))

    // File symlinks (may require elevated privilege on Windows).
    let mut created_file_links = false
    try {
      @fs.symlink(
        target=below(outside_dir, "exists.yaml"),
        below(rules_dir, "link_exists.yaml"),
        force_symlink=true,
      )
      @fs.symlink(
        target=below(outside_dir, "missing.yaml"),
        below(rules_dir, "link_missing.yaml"),
        force_symlink=true,
      )
      @fs.symlink(
        target=below(outside_dir, "exists_test.rego"),
        below(pol_dir, "p1_test.rego"),
        force_symlink=true,
      )
      @fs.symlink(
        target=below(outside_dir, "missing_test.rego"),
        below(pol_dir, "p2_test.rego"),
        force_symlink=true,
      )
      @fs.symlink(
        target=outside_fixture,
        below(rules_dir, "tests/dir_exists"),
        force_symlink=true,
      )
      @fs.symlink(
        target=below(outside_dir, "missing_dir"),
        below(rules_dir, "tests/dir_missing"),
        force_symlink=true,
      )
      @fs.symlink(
        target=below(outside_dir, "exists.yaml"),
        below(fix_inside, "entry_exists.md"),
        force_symlink=true,
      )
      @fs.symlink(
        target=below(outside_dir, "missing.yaml"),
        below(fix_inside, "entry_missing.md"),
        force_symlink=true,
      )
      created_file_links = true
    } catch {
      // Windows raises ERROR_PRIVILEGE_NOT_HELD (1314) when file symlinks
      // require Developer Mode or elevated privileges; skip only file-link checks.
      @os_error.OSError(1314, ..) if @async.platform is Windows => ()
      err => raise err
    }

    let ws_path = @core.FolderPath::FolderPath(ws_dir, platform)
    let real_ws = real_path(ws_path)
    let rules_path = @core.FolderPath::resolve("rules", ws_path)
    let limits = @core.RulePlanLimits::default()

    // 1. Ancestor symlink_dir/exists vs symlink_dir/missing -> uniform OutsideRoot!
    let anc_exists = inspect_policy_file_checked(
      display_path="sym_dir/probe.yaml",
      @core.FolderPath::resolve("sym_dir/exists.yaml", ws_path),
      ws_path,
      real_ws,
    )
    let anc_missing = inspect_policy_file_checked(
      display_path="sym_dir/probe.yaml",
      @core.FolderPath::resolve("sym_dir/missing.yaml", ws_path),
      ws_path,
      real_ws,
    )
    guard anc_exists is InspectRefused(r_anc_e) else {
      fail("expected InspectRefused for sym_dir/exists.yaml")
    }
    guard anc_missing is InspectRefused(r_anc_m) else {
      fail("expected InspectRefused for sym_dir/missing.yaml")
    }
    assert_true(r_anc_e.contains("escapes"))
    assert_false(r_anc_e.contains(ws_dir), msg=r_anc_e)
    assert_false(r_anc_e.contains(real_ws.to_string()), msg=r_anc_e)
    assert_false(r_anc_e.contains(outside_dir), msg=r_anc_e)
    assert_eq(r_anc_e, r_anc_m)

    // 2. Companion Rego test under escaping symlink_dir/missing MUST return Refused (NOT Absent)!
    let comp_anc_exists = read_companion_rego_test_bounded(
      "sym_dir/exists.rego", ws_path, real_ws,
    )
    let comp_anc_missing = read_companion_rego_test_bounded(
      "sym_dir/nonexistent.rego", ws_path, real_ws,
    )
    guard comp_anc_exists is Refused(reason=r_ae, ..) else {
      fail("expected Refused for sym_dir/exists_test.rego")
    }
    guard comp_anc_missing is Refused(reason=r_am, ..) else {
      fail(
        "expected Refused (not Absent) for sym_dir/nonexistent_test.rego, got \{@debug.to_string(comp_anc_missing)}",
      )
    }
    assert_true(r_ae.contains("escapes"))
    assert_true(r_am.contains("escapes"))

    // 3. Fixture directory under escaping ancestor symlink_dir/exists_dir vs symlink_dir/missing_dir -> uniform OutsideRoot!
    let fix_anc_exists = read_fixture_directory_bounded(
      "../sym_dir/exists_dir",
      rules_path,
      ws_path,
      real_ws,
      limits,
      { files_read: 0, dirs_scanned: 0, bytes_read: 0L, },
    )
    let fix_anc_missing = read_fixture_directory_bounded(
      "../sym_dir/missing_dir",
      rules_path,
      ws_path,
      real_ws,
      limits,
      { files_read: 0, dirs_scanned: 0, bytes_read: 0L, },
    )
    guard fix_anc_exists is Failed(reason=f_ae, ..) else {
      fail("expected Failed for ../sym_dir/exists_dir")
    }
    guard fix_anc_missing is Failed(reason=f_am, ..) else {
      fail("expected Failed for ../sym_dir/missing_dir")
    }
    assert_true(f_ae.contains("escapes"))
    assert_true(f_am.contains("escapes"))
    assert_false(f_ae.contains(ws_dir), msg=f_ae)
    assert_false(f_ae.contains(real_ws.to_string()), msg=f_ae)
    assert_false(f_ae.contains(outside_dir), msg=f_ae)
    assert_false(f_am.contains("not found"))

    if created_file_links {
      // 4. Leaf policy symlink -> /outside/exists vs -> /outside/missing: identical OutsideRoot!
      let leaf_exists = inspect_policy_file_checked(
        display_path="rules/probe.yaml",
        @core.FolderPath::resolve("rules/link_exists.yaml", ws_path),
        ws_path,
        real_ws,
      )
      let leaf_missing = inspect_policy_file_checked(
        display_path="rules/probe.yaml",
        @core.FolderPath::resolve("rules/link_missing.yaml", ws_path),
        ws_path,
        real_ws,
      )
      guard leaf_exists is InspectRefused(r_le) else {
        fail("expected InspectRefused for rules/link_exists.yaml")
      }
      guard leaf_missing is InspectRefused(r_lm) else {
        fail("expected InspectRefused for rules/link_missing.yaml")
      }
      assert_true(r_le.contains("escapes"))
      assert_eq(r_le, r_lm)

      // 5. Companion Rego symlink -> /outside/exists vs -> /outside/missing: both Refused with OutsideRoot!
      let comp_exists = read_companion_rego_test_bounded(
        "policies/p1.rego", ws_path, real_ws,
      )
      let comp_missing = read_companion_rego_test_bounded(
        "policies/p2.rego", ws_path, real_ws,
      )
      guard comp_exists is Refused(reason=r_ce, ..) else {
        fail("expected Refused for policies/p1_test.rego")
      }
      guard comp_missing is Refused(reason=r_cm, ..) else {
        fail("expected Refused for policies/p2_test.rego")
      }
      assert_true(r_ce.contains("escapes"))
      assert_true(r_cm.contains("escapes"))
      assert_false(r_cm.contains("does not exist"))

      // 6. Fixture dir symlink -> /outside/exists_dir vs -> /outside/missing_dir: both Failed with OutsideRoot!
      let fix_leaf_exists = read_fixture_directory_bounded(
        "tests/dir_exists",
        rules_path,
        ws_path,
        real_ws,
        limits,
        { files_read: 0, dirs_scanned: 0, bytes_read: 0L, },
      )
      let fix_leaf_missing = read_fixture_directory_bounded(
        "tests/dir_missing",
        rules_path,
        ws_path,
        real_ws,
        limits,
        { files_read: 0, dirs_scanned: 0, bytes_read: 0L, },
      )
      guard fix_leaf_exists is Failed(reason=r_fle, ..) else {
        fail("expected Failed for tests/dir_exists")
      }
      guard fix_leaf_missing is Failed(reason=r_flm, ..) else {
        fail("expected Failed for tests/dir_missing")
      }
      assert_true(r_fle.contains("escapes"))
      assert_true(r_flm.contains("escapes"))
      assert_false(r_flm.contains("not found"))

      // 7. Fixture entry symlink -> /outside/missing.yaml returns OutsideRoot (never "does not exist")!
      @fs.remove(below(fix_inside, "entry_exists.md"))
      let fix_entry_missing = read_fixture_directory_bounded(
        "tests/inside",
        rules_path,
        ws_path,
        real_ws,
        limits,
        { files_read: 0, dirs_scanned: 0, bytes_read: 0L, },
      )
      guard fix_entry_missing is Failed(reason=r_em, ..) else {
        fail("expected Failed for fixture with dangling escaping entry")
      }
      assert_true(r_em.contains("escapes"))
      assert_false(r_em.contains(ws_dir), msg=r_em)
      assert_false(r_em.contains(real_ws.to_string()), msg=r_em)
      assert_false(r_em.contains(outside_dir), msg=r_em)
      assert_false(r_em.contains("does not exist"))
    }
  })
}

///|
async test "Policy file > 2 MiB emits ADMIT-1 262144-byte SourceTooLarge and reads 0 bytes" {
  with_workspace_app(
    "rp-over-2mib",
    async fn(ws_dir) {
      @fs.write_file(
        below(ws_dir, "mission-control.toml"),
        "[kb]\nuse = [\"rules/giant.yaml\"]\n",
      )
      let rules_dir = below(ws_dir, "rules")
      mkdir_p(rules_dir)
      let target_size = 2_097_153
      let header = "pack: giant\nrules: []\n# "
      let pad = "a".repeat(target_size - header.length())
      let giant_text = header + pad
      assert_eq(giant_text.length(), target_size)
      @fs.write_file(below(rules_dir, "giant.yaml"), giant_text)
    },
    async fn(app, ws_ref, _ws_dir) {
      let opened : Array[String] = []
      app.on_policy_file_read.val = Some(p => opened.push(p))
      let plan = expect_rule_plan(app, ws_ref, PolicyRoot)
      assert_false(opened.contains("rules/giant.yaml"))
      let giant_pol = rpw_find_policy(plan, "root:pack:rules/giant.yaml")
      assert_eq(
        giant_pol.file,
        Some(
          TooLarge(
            path="rules/giant.yaml",
            size_bytes=2_097_153L,
            limit_bytes=262_144L,
          ),
        ),
      )
      let rpi = rpw_find_rule(plan, "rule-pack-invalid")
      assert_true(
        rpi.findings
        .iter()
        .any(f => {
          f.subject == PolicyFile(path="rules/giant.yaml") &&
          f.line is None &&
          f.message.contains("262144") &&
          !f.message.contains("2097152")
        }),
      )
    },
  )
}

///|
async test "read_fixture_directory_bounded bounds empty subdirectories with LimitReached" {
  with_workspace_app(
    "rp-empty-subdirs",
    async fn(ws_dir) {
      @fs.write_file(
        below(ws_dir, "mission-control.toml"),
        "[kb]\nuse = [\"rules/dirs.yaml\"]\n",
      )
      let rules_dir = below(ws_dir, "rules")
      let tests_dir = below(rules_dir, "tests")
      let fix_one = below(tests_dir, "empty_dirs")
      let fix_two = below(tests_dir, "later")
      mkdir_p(rules_dir)
      mkdir_p(tests_dir)
      mkdir_p(fix_one)
      mkdir_p(fix_two)
      for i in 0..<8 {
        mkdir_p(below(fix_one, "d\{i}"))
      }
      @fs.write_file(
        below(fix_two, "index.md"),
        "---\nokf_version: \"0.3\"\n---\n# Later\n",
      )
      @fs.write_file(
        below(rules_dir, "dirs.yaml"),
        (
          #|pack: dirs
          #|rules:
          #|  - name: decision-needs-owner
          #|    severity: warn
          #|    select: { type: Decision }
          #|    require: { fields: [owner] }
          #|tests:
          #|  - fixture: tests/empty_dirs
          #|    expect: []
          #|  - fixture: tests/later
          #|    expect: []
          #|
        ),
      )
    },
    async fn(app, ws_ref, _ws_dir) {
      app.rule_plan_limits.val = @core.RulePlanLimits(max_fixture_files=3)
      let plan = expect_rule_plan(app, ws_ref, PolicyRoot)
      let pol = rpw_find_policy(plan, "root:pack:rules/dirs.yaml")
      guard pol.file is Some(Read(check=Passed, tests=NotRun(LimitReached), ..)) else {
        fail("expected NotRun(LimitReached), got \{@debug.to_string(pol.file)}")
      }
      assert_eq(
        plan.completeness,
        Incomplete(omitted=[Tests(["root:pack:rules/dirs.yaml"])]),
      )
    },
  )
}
