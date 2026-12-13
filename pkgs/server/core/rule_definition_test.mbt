///|
test "ParsedRulePolicyKey parses root, bundle, gate, and built-in keys and raises typed errors" {
  let design_sid = @app.SourceId::SourceId("urn:mc:src:design-3f9a12c0")
  assert_eq(
    @core.ParsedRulePolicyKey("root:pack:rules/decisions.yaml"),
    RootYamlPack(path=@core.NonEmptyPolicySegment("rules/decisions.yaml")),
  )
  assert_eq(
    @core.ParsedRulePolicyKey("root:pack:rules/decisions.yaml#2"),
    RootYamlPack(path=@core.NonEmptyPolicySegment("rules/decisions.yaml")),
  )
  assert_eq(
    @core.ParsedRulePolicyKey("root:rego:policies/review.rego"),
    RootRegoPolicy(path=@core.NonEmptyPolicySegment("policies/review.rego")),
  )
  assert_eq(
    @core.ParsedRulePolicyKey(
      "bundle:urn:mc:src:design-3f9a12c0:pack:rules/team.yaml",
    ),
    BundleYamlPack(
      source=design_sid,
      path=@core.NonEmptyPolicySegment("rules/team.yaml"),
    ),
  )
  assert_eq(
    @core.ParsedRulePolicyKey(
      "bundle:urn:mc:src:design-3f9a12c0:rego:policies/team.rego",
    ),
    BundleRegoPolicy(
      source=design_sid,
      path=@core.NonEmptyPolicySegment("policies/team.rego"),
    ),
  )
  assert_eq(@core.ParsedRulePolicyKey("root:gates"), GatePolicyKey)
  assert_eq(
    @core.ParsedRulePolicyKey("root:profile:openspec"),
    BuiltInEnginePolicy(label=@core.NonEmptyPolicySegment("profile openspec")),
  )
  assert_eq(
    @core.ParsedRulePolicyKey("root:set:okf-v0.3"),
    BuiltInEnginePolicy(
      label=@core.NonEmptyPolicySegment("built-in rule set okf-v0.3"),
    ),
  )
  assert_eq(
    @core.ParsedRulePolicyKey("root:merge"),
    BuiltInEnginePolicy(label=@core.NonEmptyPolicySegment("merge rules")),
  )

  // Typed parse errors for invalid policy keys.
  assert_true(
    (Ok(@core.ParsedRulePolicyKey("   ")) catch { e => Err(e) })
    is Err(BlankPolicyKey(_)),
  )
  assert_true(
    (Ok(@core.ParsedRulePolicyKey("root:pack:")) catch { e => Err(e) })
    is Err(EmptyPolicyPath(_)),
  )
  assert_true(
    (Ok(@core.ParsedRulePolicyKey("root:profile:")) catch { e => Err(e) })
    is Err(EmptyPolicyLabel(_)),
  )
  assert_true(
    (Ok(@core.ParsedRulePolicyKey("bundle:not-a-urn:pack:a.yaml")) catch {
      e => Err(e)
    })
    is Err(InvalidBundleSourceId(..)),
  )
  assert_true(
    (Ok(@core.ParsedRulePolicyKey("root:unknown:foo")) catch { e => Err(e) })
    is Err(UnrecognizedPolicyKey(_)),
  )

  assert_eq(
    @core.definition_kind_for_policy_key("root:pack:rules/decisions.yaml"),
    Some(@app.WireRuleDefinitionKind::YamlRulePack),
  )
  assert_eq(
    @core.definition_kind_for_policy_key("root:rego:policies/review.rego"),
    Some(@app.WireRuleDefinitionKind::RegoPolicy),
  )
  assert_eq(
    @core.definition_kind_for_policy_key("root:gates"),
    Some(@app.WireRuleDefinitionKind::BuiltInRego),
  )
  assert_eq(@core.definition_kind_for_policy_key("root:profile:openspec"), None)
  assert_eq(@core.definition_kind_for_policy_key("root:merge"), None)
}

///|
test "extract_yaml_rule_definition isolates exact rule entry with 1-based line span" {
  let pack_yaml =
    #|pack: team-decisions
    #|vocabulary:
    #|  - key: owner
    #|    description: Team that owns the decision
    #|rules:
    #|  # Ensure accepted decisions name an owner
    #|  - name: decision-needs-owner
    #|    severity: error
    #|    select: { type: Decision }
    #|    require: { fields: [owner, status] }
    #|
    #|  # Titles must be unique across decisions
    #|  - severity: warn
    #|    name: "unique-decision-titles"
    #|    select: { type: Decision }
    #|    unique: title
    #|tests:
    #|  - fixture: fixtures/missing-owner
    #|    expect: []
    #|
  let first = @core.extract_yaml_rule_definition(
    path="rules/decisions.yaml",
    raw_text=pack_yaml,
    rule_name="decision-needs-owner",
  )
  guard first
    is Source(
      kind=YamlRulePack,
      language=Yaml,
      source~,
      path=Some("rules/decisions.yaml"),
      span=Some(span1),
      digest=Some(_),
      note=None,
    ) else {
    fail(
      "expected Source for decision-needs-owner, got \{@debug.to_string(first)}",
    )
  }
  assert_eq(span1.start_line(), 7)
  assert_eq(span1.end_line(), 10)
  assert_true(source.has_prefix("  - name: decision-needs-owner"))
  assert_true(source.has_suffix("require: { fields: [owner, status] }"))
  assert_false(source.contains("unique-decision-titles"))

  let second = @core.extract_yaml_rule_definition(
    path="rules/decisions.yaml",
    raw_text=pack_yaml,
    rule_name="unique-decision-titles",
  )
  guard second
    is Source(
      kind=YamlRulePack,
      language=Yaml,
      source=second_src,
      span=Some(span2),
      ..
    ) else {
    fail(
      "expected Source for unique-decision-titles, got \{@debug.to_string(second)}",
    )
  }
  assert_eq(span2.start_line(), 13)
  assert_eq(span2.end_line(), 16)
  assert_true(second_src.contains("unique-decision-titles"))
  assert_true(second_src.contains("unique: title"))
  assert_false(second_src.contains("tests:"))

  let missing = @core.extract_yaml_rule_definition(
    path="rules/decisions.yaml",
    raw_text=pack_yaml,
    rule_name="no-such-rule",
  )
  assert_true(missing is NotFound(..))

  let broken = @core.extract_yaml_rule_definition(
    path="rules/broken.yaml",
    raw_text="pack: broken\nrules:\n  - name: Bad_Name\n",
    rule_name="Bad_Name",
  )
  assert_true(broken is Unavailable(path=Some("rules/broken.yaml"), ..))
}

///|
test "extract_rego_rule_definition isolates METADATA block, opa fmt tabs, and raw strings" {
  let rego_src =
    #|package okf.decisions
    #|
    #|# METADATA
    #|# title: Accepted decision needs owner
    #|# custom:
    #|#   okf:
    #|#     rule: decision-needs-owner
    #|#     severity: error
    #|deny contains finding if {
    #|	some doc in input.documents
    #|	doc.type == "Decision"
    #|	not doc.fields.owner
    #|	template := `example { unmatched brace
    #|second line }`
    #|	finding := { "bundle": doc.bundle, "path": doc.path, "message": template }
    #|}
    #|
    #|# METADATA
    #|# title: Draft decision notice
    #|# custom:
    #|#   okf:
    #|#     rule: draft-decision-note
    #|#     severity: info
    #|warn contains finding if {
    #|  some doc in input.documents
    #|  doc.status == "draft"
    #|  finding := { "bundle": doc.bundle, "path": doc.path, "message": "still draft" }
    #|}
    #|
  let r1 = @core.extract_rego_rule_definition(
    path="policies/decisions.rego",
    raw_text=rego_src,
    rule_name="decision-needs-owner",
  )
  guard r1
    is Source(
      kind=RegoPolicy,
      language=Rego,
      source=src1,
      path=Some("policies/decisions.rego"),
      span=Some(span1),
      digest=Some(_),
      note=None,
    ) else {
    fail(
      "expected Source for decision-needs-owner, got \{@debug.to_string(r1)}",
    )
  }
  assert_eq(span1.start_line(), 3)
  assert_eq(span1.end_line(), 16)
  assert_true(src1.contains("rule: decision-needs-owner"))
  assert_true(src1.contains("second line }"))
  assert_true(src1.contains("\"message\": template"))
  assert_false(src1.contains("draft-decision-note"))

  let r2 = @core.extract_rego_rule_definition(
    path="policies/decisions.rego",
    raw_text=rego_src,
    rule_name="draft-decision-note",
  )
  guard r2
    is Source(kind=RegoPolicy, language=Rego, source=src2, span=Some(span2), ..) else {
    fail("expected Source for draft-decision-note, got \{@debug.to_string(r2)}")
  }
  assert_eq(span2.start_line(), 18)
  assert_eq(span2.end_line(), 28)
  assert_true(src2.contains("warn contains finding if"))
  assert_false(src2.contains("decision-needs-owner"))
}

///|
test "extract_gate_definition resolves mc.gates by display name, rego rule, and allow" {
  let by_display = @core.extract_gate_definition("Scorecard Floor")
  let by_rego = @core.extract_gate_definition("score_floor_ok")
  assert_eq(by_display, by_rego)
  guard by_display
    is Source(
      kind=BuiltInRego,
      language=Rego,
      source~,
      path=None,
      span=Some(span),
      digest=Some(_),
      note=Some(_),
    ) else {
    fail(
      "expected Source for Scorecard Floor, got \{@debug.to_string(by_display)}",
    )
  }
  assert_eq(span.start_line(), 3)
  assert_eq(span.end_line(), 10)
  assert_true(source.contains("default score_floor_ok := false"))
  assert_true(source.contains("input.score >= input.min_scorecard"))
  assert_false(source.contains("error_findings_ok"))

  let allow_def = @core.extract_gate_definition("allow")
  guard allow_def
    is Source(kind=BuiltInRego, language=Rego, source=allow_src, ..) else {
    fail("expected Source for allow")
  }
  assert_true(allow_src.contains("default allow := false"))
  assert_true(allow_src.contains("tasks_ok"))

  assert_true(@core.extract_gate_definition("no-such-gate") is NotFound(..))
}

///|
test "ParsedRulePolicyKey rejects absolute paths and picks earliest bundle separator" {
  let abs_unix : Result[@core.ParsedRulePolicyKey, @core.PolicyKeyParseError] = Ok(
    @core.ParsedRulePolicyKey("root:pack:/etc/passwd"),
  ) catch {
    e => Err(e)
  }
  assert_true(abs_unix is Err(AbsolutePolicyPath(_)))

  let abs_win : Result[@core.ParsedRulePolicyKey, @core.PolicyKeyParseError] = Ok(
    @core.ParsedRulePolicyKey("root:rego:C:\\rules\\a.rego"),
  ) catch {
    e => Err(e)
  }
  assert_true(abs_win is Err(AbsolutePolicyPath(_)))

  let bundle_rego = @core.ParsedRulePolicyKey(
    "bundle:urn:mc:src:design-3f9a12c0:rego:policies/foo:pack:bar.rego",
  )
  guard bundle_rego is BundleRegoPolicy(source~, path~) else {
    fail("expected BundleRegoPolicy, got \{@debug.to_string(bundle_rego)}")
  }
  assert_eq(source.to_string(), "urn:mc:src:design-3f9a12c0")
  assert_eq(path.as_str(), "policies/foo:pack:bar.rego")
}

///|
test "extract_yaml_rule_definition handles quoted flow mappings, multi-line flow, and rego trailing comments" {
  let flow_yaml =
    #|pack: demo
    #|rules:	# tab comment
    #|  - { description: "see, name: other-rule, for details", name: first-rule, severity: error, section: Context }
    #|  - { name: other-rule, severity: warn, section: Summary }
    #|  - {
    #|      "name" : multiline-flow,
    #|      severity: info,
    #|      section: Notes
    #|    }
    #|
  let other = @core.extract_yaml_rule_definition(
    path="rules/flow.yaml",
    raw_text=flow_yaml,
    rule_name="other-rule",
  )
  guard other is Source(span=Some(other_span), source=other_src, ..) else {
    fail("expected Source for other-rule, got \{@debug.to_string(other)}")
  }
  assert_eq(other_span.start_line(), 4)
  assert_eq(other_span.end_line(), 4)
  assert_true(other_src.contains("name: other-rule"))
  assert_false(other_src.contains("first-rule"))

  let multi = @core.extract_yaml_rule_definition(
    path="rules/flow.yaml",
    raw_text=flow_yaml,
    rule_name="multiline-flow",
  )
  guard multi is Source(span=Some(multi_span), source=multi_src, ..) else {
    fail("expected Source for multiline-flow, got \{@debug.to_string(multi)}")
  }
  assert_eq(multi_span.start_line(), 5)
  assert_eq(multi_span.end_line(), 9)
  assert_true(multi_src.contains("multiline-flow"))

  let rego_block_yaml =
    #|pack: demo
    #|rules:
    #|  - name: rego-rule
    #|    severity: error
    #|    select:
    #|      type: Decision
    #|    rego: |
    #|      package mc.rule
    #|      deny contains msg if {
    #|        msg := "missing"
    #|      }
    #|      # trailing rego comment
    #|  # comment belonging to next-rule
    #|  - name: next-rule
    #|    severity: warn
    #|    select:
    #|      type: Decision
    #|    section: Context
    #|
  let rego_rule = @core.extract_yaml_rule_definition(
    path="rules/rego-block.yaml",
    raw_text=rego_block_yaml,
    rule_name="rego-rule",
  )
  guard rego_rule is Source(span=Some(rb_span), source=rb_src, ..) else {
    fail("expected Source for rego-rule, got \{@debug.to_string(rego_rule)}")
  }
  assert_eq(rb_span.start_line(), 3)
  assert_eq(rb_span.end_line(), 12)
  assert_true(rb_src.contains("# trailing rego comment"))
  assert_false(rb_src.contains("# comment belonging to next-rule"))
}

///|
test "extract_rego_rule_definition handles multi-line object head, else, dotted ref heads, and indented rules" {
  let rego_src =
    #|package okf.review
    #|
    #|# METADATA
    #|# custom:
    #|#   okf:
    #|#     rule: split-if-rule
    #|#     severity: error
    #|deny contains {
    #|  "bundle": doc.bundle,
    #|  "path": doc.path,
    #|  "message": "m",
    #|} if {
    #|  some doc in input.documents
    #|  doc.type == "Decision"
    #|}
    #|
    #|helper_ok(doc) if {
    #|  doc.status == "accepted"
    #|}
    #|
    #|  # METADATA
    #|  # custom:
    #|  #   okf:
    #|  #     rule: indented-rule
    #|  #     severity: warn
    #|  warn contains finding if {
    #|    some doc in input.documents
    #|    finding := { "bundle": doc.bundle, "path": doc.path, "message": "w" }
    #|  }
    #|
    #|  indented_helper(doc) if {
    #|    doc.status == "draft"
    #|  }
    #|
  let r_split = @core.extract_rego_rule_definition(
    path="policies/review.rego",
    raw_text=rego_src,
    rule_name="split-if-rule",
  )
  guard r_split is Source(span=Some(sp1), source=src1, ..) else {
    fail("expected Source for split-if-rule, got \{@debug.to_string(r_split)}")
  }
  assert_eq(sp1.start_line(), 3)
  assert_eq(sp1.end_line(), 15)
  assert_true(src1.contains("doc.type == \"Decision\""))
  assert_false(src1.contains("helper_ok"))

  let r_ind = @core.extract_rego_rule_definition(
    path="policies/review.rego",
    raw_text=rego_src,
    rule_name="indented-rule",
  )
  guard r_ind is Source(span=Some(sp2), source=src2, ..) else {
    fail("expected Source for indented-rule, got \{@debug.to_string(r_ind)}")
  }
  assert_eq(sp2.start_line(), 21)
  assert_eq(sp2.end_line(), 29)
  assert_true(src2.contains("warn contains finding"))
  assert_false(src2.contains("indented_helper"))
}

///|
test "extract_rego_rule_definition includes closing bracket of multiline array-valued rule" {
  let rego_src =
    #|package okf.array_rule
    #|
    #|# METADATA
    #|# custom:
    #|#   okf:
    #|#     rule: array-rule
    #|#     severity: error
    #|deny := [
    #|  {
    #|    "bundle": doc.bundle,
    #|    "path": doc.path,
    #|    "message": "missing owner",
    #|  } |
    #|    some doc in input.documents
    #|    not doc.fields.owner
    #|]
    #|
    #|# METADATA
    #|# custom:
    #|#   okf:
    #|#     rule: follow-up-rule
    #|#     severity: warn
    #|warn contains finding if {
    #|  some doc in input.documents
    #|  finding := { "bundle": doc.bundle, "path": doc.path, "message": "w" }
    #|}
    #|
  let r = @core.extract_rego_rule_definition(
    path="policies/array.rego",
    raw_text=rego_src,
    rule_name="array-rule",
  )
  guard r is Source(span=Some(sp), source=src, note=None, ..) else {
    fail("expected Source for array-rule, got \{@debug.to_string(r)}")
  }
  assert_eq(sp.start_line(), 3)
  assert_eq(sp.end_line(), 16)
  assert_true(src.has_suffix("]"))
  assert_false(src.contains("follow-up-rule"))
}
