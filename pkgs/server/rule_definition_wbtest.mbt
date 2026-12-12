// White-box server integration tests for `read_rule_definition` and
// `WirePlannedRule.definition_kind` populated by `read_rule_plan`.

///|
async fn call_rule_definition(
  app : App,
  workspace : @app.WorkspaceRef,
  target : @app.WireRuleDefinitionTarget,
) -> @app.WireRuleDefinitionReply {
  let req : @app.ReadRuleDefinition = { workspace, target, }
  let raw = app.call(@app.read_rule_definition.name(), req.to_json())
  let reply : @app.WireRuleDefinitionReply = @json.from_json(raw)
  let roundtrip : @app.WireRuleDefinitionReply = @json.from_json(
    reply.to_json(),
  )
  assert_eq(roundtrip, reply)
  reply
}

///|
async test "read_rule_definition serves root YAML pack, root Rego policy, bundle pack, built-in gates, and BuiltInEngine" {
  let root_pack =
    #|pack: team-decisions
    #|rules:
    #|  - name: decision-needs-owner
    #|    severity: error
    #|    select: { type: Decision }
    #|    require: { fields: [owner] }
    #|
  let root_rego =
    #|package okf.review
    #|
    #|# METADATA
    #|# title: Draft needs summary
    #|# custom:
    #|#   okf:
    #|#     rule: draft-needs-summary
    #|#     severity: warn
    #|deny contains finding if {
    #|  some doc in input.documents
    #|  doc.status == "draft"
    #|  not doc.fields.summary
    #|  finding := { "bundle": doc.bundle, "path": doc.path, "message": "draft missing summary" }
    #|}
    #|
  let design_pack =
    #|pack: design-team
    #|rules:
    #|  - name: design-needs-context
    #|    severity: warn
    #|    select: { type: Guide }
    #|    section: Context
    #|
  with_workspace_app(
    "rule-def-e2e",
    async fn(ws_dir) {
      let rules_dir = below(ws_dir, "rules")
      let policies_dir = below(ws_dir, "policies")
      let design_dir = below(ws_dir, "design")
      let design_rules = below(design_dir, "rules")
      mkdir_p(rules_dir)
      mkdir_p(policies_dir)
      mkdir_p(design_dir)
      mkdir_p(design_rules)
      @fs.write_file(
        below(ws_dir, "mission-control.toml"),
        (
          #|[kb]
          #|use = ["rules/decisions.yaml", "policies/review.rego"]
          #|
        ),
      )
      @fs.write_file(below(rules_dir, "decisions.yaml"), root_pack)
      @fs.write_file(below(policies_dir, "review.rego"), root_rego)
      @fs.write_file(
        below(design_dir, "index.md"),
        (
          #|---
          #|okf_version: "0.3"
          #|x-mission-control:
          #|  use:
          #|    - rules/team.yaml
          #|---
          #|# Design
          #|
        ),
      )
      @fs.write_file(below(design_rules, "team.yaml"), design_pack)
    },
    async fn(app, ws_ref, ws_dir) {
      let root_plan = expect_rule_plan(app, ws_ref, PolicyRoot)
      let design_sid = @core.workspace_bundle_source_id(
        ws_ref.workspace,
        "design",
      )
      let design_plan = expect_rule_plan(app, ws_ref, Bundle(source=design_sid))

      // 1. `read_rule_plan` tags declarative vs built-in rules accurately.
      let yaml_rule = rpw_find_rule(root_plan, "decision-needs-owner")
      assert_eq(yaml_rule.definition_kind, Some(YamlRulePack))
      let rego_rule = rpw_find_rule(root_plan, "draft-needs-summary")
      assert_eq(rego_rule.definition_kind, Some(RegoPolicy))
      let merge_rule = rpw_find_rule(root_plan, "rule-override-refused")
      assert_eq(merge_rule.definition_kind, None)
      let bundle_rule = rpw_find_rule(design_plan, "design-needs-context")
      assert_eq(bundle_rule.definition_kind, Some(YamlRulePack))

      // 2. Root YAML rule pack extraction.
      let r_yaml = call_rule_definition(
        app,
        ws_ref,
        @app.WireRuleDefinitionTarget::rule(
          policy=yaml_rule.policy,
          name=yaml_rule.name,
        ),
      )
      guard r_yaml
        is Source(
          kind=YamlRulePack,
          language=Yaml,
          source=yaml_src,
          path=Some("rules/decisions.yaml"),
          span=Some(yaml_span),
          ..
        ) else {
        fail("expected YamlRulePack source, got \{@debug.to_string(r_yaml)}")
      }
      assert_eq(yaml_span.start_line(), 3)
      assert_eq(yaml_span.end_line(), 6)
      assert_true(yaml_src.contains("decision-needs-owner"))

      // 3. Root standalone Rego policy extraction.
      let r_rego = call_rule_definition(
        app,
        ws_ref,
        @app.WireRuleDefinitionTarget::rule(
          policy=rego_rule.policy,
          name=rego_rule.name,
        ),
      )
      guard r_rego
        is Source(
          kind=RegoPolicy,
          language=Rego,
          source=rego_src,
          path=Some("policies/review.rego"),
          span=Some(rego_span),
          ..
        ) else {
        fail("expected RegoPolicy source, got \{@debug.to_string(r_rego)}")
      }
      assert_eq(rego_span.start_line(), 3)
      assert_eq(rego_span.end_line(), 14)
      assert_true(rego_src.contains("draft-needs-summary"))
      assert_true(rego_src.contains("deny contains finding if"))

      // 4. Bundle-layer YAML rule pack extraction.
      let r_bundle = call_rule_definition(
        app,
        ws_ref,
        @app.WireRuleDefinitionTarget::rule(
          policy=bundle_rule.policy,
          name=bundle_rule.name,
        ),
      )
      guard r_bundle
        is Source(
          kind=YamlRulePack,
          language=Yaml,
          source=bundle_src,
          path=Some("design/rules/team.yaml"),
          span=Some(bundle_span),
          ..
        ) else {
        fail(
          "expected bundle YamlRulePack source, got \{@debug.to_string(r_bundle)}",
        )
      }
      assert_eq(bundle_span.start_line(), 3)
      assert_eq(bundle_span.end_line(), 6)
      assert_true(bundle_src.contains("design-needs-context"))

      // 5. Built-in mc.gates extraction.
      let r_gate = call_rule_definition(
        app,
        ws_ref,
        @app.WireRuleDefinitionTarget::gate(name="Scorecard Floor"),
      )
      guard r_gate
        is Source(
          kind=BuiltInRego,
          language=Rego,
          source=gate_src,
          path=None,
          span=Some(_),
          ..
        ) else {
        fail(
          "expected BuiltInRego gate source, got \{@debug.to_string(r_gate)}",
        )
      }
      assert_true(gate_src.contains("score_floor_ok"))

      // 6. Built-in native engine rule returns BuiltInEngine cleanly.
      let r_builtin = call_rule_definition(
        app,
        ws_ref,
        @app.WireRuleDefinitionTarget::rule(
          policy=merge_rule.policy,
          name=merge_rule.name,
        ),
      )
      assert_true(r_builtin is BuiltInEngine(..))

      // 7. Undeclared workspace files (.env, secrets.yaml, unregistered packs,
      // .git/config, traversal, and absolute paths) return NotFound BEFORE
      // touching the filesystem (zero existence, size, or YAML key oracle).
      let unreg_dir = below(ws_dir, "unregistered")
      let git_dir = below(ws_dir, ".git")
      mkdir_p(unreg_dir)
      mkdir_p(git_dir)
      @fs.write_file(below(ws_dir, ".env"), "STRIPE_SECRET=sk_live_12345\n")
      @fs.write_file(
        below(ws_dir, "secrets.yaml"),
        "stripe_secret_key: sk_live_12345\n",
      )
      @fs.write_file(
        below(unreg_dir, "pack.yaml"),
        (
          #|pack: secret-pack
          #|rules:
          #|  - name: leaked-rule
          #|    severity: error
          #|    section: Summary
          #|
        ),
      )
      @fs.write_file(
        below(git_dir, "config"),
        "[core]\n\trepositoryformatversion = 0\n",
      )
      let undeclared_targets : Array[(String, String)] = [
        ("root:pack:.env", "x"),
        ("root:pack:secrets.yaml", "x"),
        ("root:pack:unregistered/pack.yaml", "leaked-rule"),
        ("root:rego:.git/config", "x"),
        ("root:pack:../../etc/passwd", "anything"),
        ("root:pack:\{ws_dir}/rules/decisions.yaml", "decision-needs-owner"),
      ]
      for pair in undeclared_targets {
        let (pol, rname) = pair
        let r_un = call_rule_definition(
          app,
          ws_ref,
          @app.WireRuleDefinitionTarget::rule(policy=pol, name=rname),
        )
        guard r_un is NotFound(reason~) else {
          fail(
            "expected NotFound for undeclared `\{pol}`, got \{@debug.to_string(r_un)}",
          )
        }
        assert_false(reason.contains("stripe_secret_key"))
        assert_false(reason.contains("STRIPE_SECRET"))
      }

      // 8. Defense in depth: even if committed config explicitly declares an
      // escaping path, C14 containment still refuses it with Unavailable.
      @fs.write_file(
        below(ws_dir, "mission-control.toml"),
        (
          #|[kb]
          #|use = ["rules/decisions.yaml", "../../etc/passwd"]
          #|
        ),
      )
      let r_escape = call_rule_definition(
        app,
        ws_ref,
        @app.WireRuleDefinitionTarget::rule(
          policy="root:pack:../../etc/passwd",
          name="anything",
        ),
      )
      assert_true(r_escape is Unavailable(..))
    },
  )
}
