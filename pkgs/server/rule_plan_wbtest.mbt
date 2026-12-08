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
  #|    select: { type: Spec Delta, part: { type: Requirement } }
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
  #|    select: { type: Specification }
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

      // OpenSpec tree with a spec delta triggering `requirement-scenario-limit`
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
