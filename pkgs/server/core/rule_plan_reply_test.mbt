// Unit tests for pure server rule-plan reply assembly, policy summaries,
// pack/Rego test runners, work limits, gate descriptions, and live findings
// grouping (Tasks 4.1 & 4.2: SRV-1 through SRV-6, WIRE-1).

///|
fn rp_ws() -> @app.WorkspaceId {
  @app.WorkspaceId("urn:mc:ws:rules-11223344") catch {
    _ => abort("valid workspace id")
  }
}

///|
fn rp_dec(s : String) -> @numerics.Decimal {
  @numerics.Decimal(s) catch {
    _ => abort("invalid decimal: \{s}")
  }
}

///|
fn rp_origin(s : String) -> @packs.PackOrigin {
  @packs.PackOrigin(s) catch {
    _ => abort("valid origin: \{s}")
  }
}

///|
fn rp_roundtrip(reply : @app.WireRulePlanReply) -> @app.WireRulePlanReply raise {
  let encoded = reply.to_json()
  let decoded : @app.WireRulePlanReply = @json.from_json(encoded)
  assert_eq(decoded, reply)
  decoded
}

///|
fn rp_expect_plan(
  reply : @app.WireRulePlanReply,
) -> @app.WorkspaceRulePlan raise {
  guard rp_roundtrip(reply) is Plan(plan) else {
    fail("expected Plan reply, got \{@debug.to_string(reply)}")
  }
  plan
}

///|
fn rp_find_policy(
  plan : @app.WorkspaceRulePlan,
  key : String,
) -> @app.WirePolicy raise {
  match plan.policies.iter().find_first(p => p.key == key) {
    Some(p) => p
    None => fail("policy `\{key}` not found in reply")
  }
}

///|
fn rp_find_rule(
  plan : @app.WorkspaceRulePlan,
  name : String,
) -> @app.WirePlannedRule raise {
  match plan.rules.iter().find_first(r => r.name == name) {
    Some(r) => r
    None => fail("rule `\{name}` not found in reply")
  }
}

///|
fn rp_empty_gates() -> @app.WireGatePolicy {
  let ws_id = rp_ws()
  let intent : @app.WorkspaceIntent = {
    workspace: ws_id,
    items: [],
    specs: [],
    diagnostics: [],
  }
  let dict : @app.WorkspaceDictionary = {
    workspace: ws_id,
    graphs: [],
    concepts: [],
    findings: [],
    ambiguities: [],
    problems: [],
  }
  let eval_res : Result[@core.WorkspaceScorecards, String] = Ok(
    @core.evaluate_sdlc_pure(
      ws_id,
      intent,
      dict,
      @core.WorkspaceWorkflow::default(),
    ),
  ) catch {
    err => Err("\{err}")
  }
  @core.wire_gate_policy_of(eval_res)
}

///|
fn rp_load_bundle(
  root_rel : String,
  files : Array[(String, String)],
  openspec? : @openspec.OpenSpecProfile,
) -> @okf.Bundle raise {
  let set = @okf.DocumentSet::of_texts(files[:])
  let label_str = if root_rel.is_empty() { "." } else { root_rel }
  let label = @okf.BundleLabel(label_str)
  let root = if root_rel.is_empty() {
    @okf.StoreDir::root()
  } else {
    @okf.StoreDir(root_rel)
  }
  match openspec {
    Some(os) => @knowledge.load_bundle(set, root~, label~, profiles=[os])
    None => @okf.load_bundle(set, root~, label~)
  }
}

///|
let rp_decisions_yaml : String =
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
  #|

///|
let rp_review_rego : String =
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
let rp_team_design_yaml : String =
  #|pack: team-design
  #|rules:
  #|  - name: design-decision-needs-owner
  #|    description: Design decisions require an owner and reviewer.
  #|    severity: warn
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
test "gate description table matches every gate rule in default_rego_gate_policy" {
  let compiled = @rego.compile_sources([@core.default_gate_policy_text()])
  let rego_gates : Array[String] = []
  for path in compiled.rule_paths() {
    if path.length() == 3 &&
      path[0] == "mc" &&
      path[1] == "gates" &&
      path[2] != "allow" {
      rego_gates.push(path[2])
    }
  }
  let table_rules : Array[String] = @core.default_gate_specs
    .iter()
    .map(s => s.rego_rule)
    .collect()
  // Every rule in Rego has one row in `default_gate_specs`, and vice versa.
  assert_eq(rego_gates.length(), table_rules.length())
  for r in rego_gates {
    assert_true(table_rules.contains(r))
  }
  for t in table_rules {
    assert_true(rego_gates.contains(t))
  }
  let names : Array[String] = @core.default_gate_specs
    .iter()
    .map(s => s.name)
    .collect()
  assert_eq(names, [
    "Scorecard Floor", "Error Findings", "Reading Packet Artifacts", "Data Dictionary Hygiene",
    "Task Completion",
  ])
  for spec in @core.default_gate_specs {
    assert_true(spec.in_allow)
    assert_true(!spec.description.is_empty())
  }
  let digest = @core.default_gate_policy_digest()
  assert_true(digest.has_prefix("fnv1a64:"))
  assert_eq(
    digest,
    @text.fingerprint(@text.document_text(@core.default_gate_policy_text())).as_str(),
  )
  // Unavailable gate policy preserves digest and every gate row.
  let unavail = @core.wire_gate_policy_of(Err("scoring failed"))
  assert_eq(unavail.digest, digest)
  assert_eq(unavail.gates.length(), 5)
  for g in unavail.gates {
    assert_eq(g.failing, Unavailable(reason="scoring failed"))
  }
}

///|
test "RulePlanLimits smart constructor enforces non-negative work limits and positive reply limit" {
  let def = @core.RulePlanLimits::default()
  assert_eq(def.max_fixture_files(), 2_000)
  assert_eq(def.max_fixture_bytes(), 16_777_216L)
  assert_eq(def.max_rego_test_steps(), 10_000_000L)
  assert_eq(def.max_reply_bytes(), 8_388_608L)
  // Zero work limits are allowed (useful to trigger immediate LimitReached).
  let zero_work = @core.RulePlanLimits(
    max_fixture_files=0,
    max_fixture_bytes=0L,
    max_rego_test_steps=0L,
    max_reply_bytes=1L,
    max_extension_loads=0,
  )
  assert_eq(zero_work.max_fixture_files(), 0)
  assert_eq(zero_work.max_extension_loads(), 0)
  assert_eq(zero_work.max_reply_bytes(), 1L)
  let neg_files : Result[@core.RulePlanLimits, @core.RulePlanLimitsError] = Ok(
    @core.RulePlanLimits(max_fixture_files=-1),
  ) catch {
    err => Err(err)
  }
  assert_eq(neg_files, Err(NegativeLimit(field=MaxFixtureFiles, value=-1L)))
  let neg_bytes : Result[@core.RulePlanLimits, @core.RulePlanLimitsError] = Ok(
    @core.RulePlanLimits(max_fixture_bytes=-1L),
  ) catch {
    err => Err(err)
  }
  assert_eq(neg_bytes, Err(NegativeLimit(field=MaxFixtureBytes, value=-1L)))
  let neg_steps : Result[@core.RulePlanLimits, @core.RulePlanLimitsError] = Ok(
    @core.RulePlanLimits(max_rego_test_steps=-1L),
  ) catch {
    err => Err(err)
  }
  assert_eq(neg_steps, Err(NegativeLimit(field=MaxRegoTestSteps, value=-1L)))
  let zero_reply : Result[@core.RulePlanLimits, @core.RulePlanLimitsError] = Ok(
    @core.RulePlanLimits(max_reply_bytes=0L),
  ) catch {
    err => Err(err)
  }
  assert_eq(zero_reply, Err(NonPositiveReplyLimit(value=0L)))
  assert_eq(def.max_extension_loads(), 32)
  let neg_loads : Result[@core.RulePlanLimits, @core.RulePlanLimitsError] = Ok(
    @core.RulePlanLimits(max_extension_loads=-1),
  ) catch {
    err => Err(err)
  }
  assert_eq(neg_loads, Err(NegativeLimit(field=MaxExtensionLoads, value=-1L)))
}

///|
test "Bundles of a rule plan reply: code-point order and bundle without settings" {
  let ws_id = rp_ws()
  let openspec = @openspec.OpenSpecProfile()
  let dict = @core.DictionaryProfile(findings=[], audited_paths=[])
  let policy = @core.build_server_policy_layer(
    @packs.KbSettings::empty(),
    openspec~,
    dictionary=dict,
  )
  let root_plan = @packs.RulePlan::merge(
    [@knowledge.okf_v03_conformance(), @knowledge.advisory()],
    policy,
    [],
  )
  let b_ops = rp_load_bundle("ops", [
    ("ops/index.md", "---\nokf_version: \"0.3\"\n---\n# Ops\n"),
  ])
  let b_design = rp_load_bundle("design", [
    (
      "design/index.md", "---\nokf_version: \"0.3\"\nx-mission-control:\n  severity:\n    link-broken: error\n---\n# Design\n",
    ),
  ])
  let b_api = rp_load_bundle("design/api", [
    ("design/api/index.md", "---\nokf_version: \"0.3\"\n---\n# API\n"),
  ])
  let (design_own, _) = @packs.KbSettings::of_bundle(b_design)
  let design_plan = @packs.RulePlan::merge(
    [@knowledge.okf_v03_conformance(), @knowledge.advisory()],
    policy,
    [
      @packs.Layer::bundle(
        b_design.label(),
        severities=design_own.severities[:],
        provenance=design_own.origins[:],
      ),
    ],
  )
  // Pass bundles intentionally unsorted: ops, design/api, design.
  let plan = rp_expect_plan(
    @core.build_workspace_rule_plan(
      workspace=ws_id,
      scope=PolicyRoot,
      root=@core.RulePlanRootInput(plan=root_plan),
      bundles=[
        @core.RulePlanBundleInput(
          root_rel="ops",
          source=@core.workspace_bundle_source_id(ws_id, "ops"),
          bundle=b_ops,
          plan=root_plan,
          has_layer=false,
        ),
        @core.RulePlanBundleInput(
          root_rel="design/api",
          source=@core.workspace_bundle_source_id(ws_id, "design/api"),
          bundle=b_api,
          plan=root_plan,
          has_layer=false,
        ),
        @core.RulePlanBundleInput(
          root_rel="design",
          source=@core.workspace_bundle_source_id(ws_id, "design"),
          bundle=b_design,
          plan=design_plan,
          has_layer=true,
          own_settings=design_own,
        ),
      ],
      gates=rp_empty_gates(),
    ),
  )
  let locs = plan.bundles.iter().map(b => b.location).collect()
  assert_eq(locs, ["design", "design/api", "ops"])
  assert_eq(plan.bundles[0].has_layer, true)
  assert_eq(plan.bundles[1].has_layer, false)
  assert_eq(plan.bundles[2].has_layer, false)
  // No policy entry for `ops` or `design/api`, while `design` has BundleSettings with change_count 1.
  let design_sid = @core.workspace_bundle_source_id(ws_id, "design")
  let design_settings = rp_find_policy(plan, "bundle:\{design_sid}:settings")
  assert_eq(design_settings.kind, BundleSettings)
  assert_eq(design_settings.name, "design/index.md")
  assert_eq(design_settings.change_count, Some(1))
  assert_eq(design_settings.declared_rule_count, 0)
  assert_false(
    plan.policies
    .iter()
    .any(p => {
      p.layer == BundleLayer(label="ops") ||
      p.layer == BundleLayer(label="design/api")
    }),
  )
}

///|
test "Plans of a policy and Policies of a workspace: OKF v0.2 vs v0.3, bundle openspec profile, root pack won by okf-v0.2" {
  let ws_id = rp_ws()
  let openspec = @openspec.OpenSpecProfile()
  let dict = @core.DictionaryProfile(findings=[], audited_paths=[])
  let custom_pack_yaml =
    #|pack: custom
    #|rules:
    #|  - name: concept-no-frontmatter
    #|    severity: warn
    #|    select: { type: Decision }
    #|    require: { fields: [owner] }
    #|
  let custom_load = @packs.PackLoad::read(
    rp_origin("rules/custom.yaml"),
    custom_pack_yaml,
  )
  let cfg_toml =
    #|[kb]
    #|use = ["rules/custom.yaml"]
    #|
  guard @core.parse_committed_project_kb_settings([
      ("mission-control.toml", cfg_toml),
    ])
    is Loaded(settings=root_settings, ..) else {
    fail("expected config load")
  }
  let policy = @core.build_server_policy_layer(
    root_settings,
    openspec~,
    dictionary=dict,
    ordered_root_sources=[PackSource(custom_load)],
  )
  let root_plan = @packs.RulePlan::merge(
    [@knowledge.okf_v03_conformance(), @knowledge.advisory()],
    policy,
    [],
  )
  let b_old = rp_load_bundle("old", [
    ("old/index.md", "---\nokf_version: \"0.2\"\n---\n# Old\n"),
    ("old/doc.md", "# No frontmatter\n"),
  ])
  let b_older = rp_load_bundle("older", [
    ("older/index.md", "---\nokf_version: \"0.2\"\n---\n# Older\n"),
  ])
  let b_new = rp_load_bundle(
    "new",
    [
      (
        "new/index.md", "---\nokf_version: \"0.3\"\nx-mission-control:\n  use: [openspec]\n---\n# New\n",
      ),
    ],
    openspec~,
  )
  let (new_own, _) = @packs.KbSettings::of_bundle(b_new)
  let old_plan = @packs.RulePlan::merge(
    [@knowledge.okf_v02_conformance(), @knowledge.advisory()],
    policy,
    [],
  )
  let older_plan = @packs.RulePlan::merge(
    [@knowledge.okf_v02_conformance(), @knowledge.advisory()],
    policy,
    [],
  )
  let new_plan = @packs.RulePlan::merge(
    [@knowledge.okf_v03_conformance(), @knowledge.advisory()],
    policy,
    [@packs.Layer::bundle(b_new.label())],
  )
  let old_sid = @core.workspace_bundle_source_id(ws_id, "old")
  let older_sid = @core.workspace_bundle_source_id(ws_id, "older")
  let new_sid = @core.workspace_bundle_source_id(ws_id, "new")
  let root_file_inputs : Array[@core.PolicyFileInput] = [
    Read(
      path="rules/custom.yaml",
      is_rego=false,
      raw_text=custom_pack_yaml,
      admission_refusal=None,
      fixtures=[],
      companion_rego_test=Absent,
    ),
  ]
  let bundle_inputs : Array[@core.RulePlanBundleInput] = [
    @core.RulePlanBundleInput(
      root_rel="old",
      source=old_sid,
      bundle=b_old,
      plan=old_plan,
      has_layer=false,
    ),
    @core.RulePlanBundleInput(
      root_rel="older",
      source=older_sid,
      bundle=b_older,
      plan=older_plan,
      has_layer=false,
    ),
    @core.RulePlanBundleInput(
      root_rel="new",
      source=new_sid,
      bundle=b_new,
      plan=new_plan,
      has_layer=true,
      own_settings=new_own,
    ),
  ]

  let root_reply = rp_expect_plan(
    @core.build_workspace_rule_plan(
      workspace=ws_id,
      scope=PolicyRoot,
      root=@core.RulePlanRootInput(
        plan=root_plan,
        settings=root_settings,
        file_inputs=ReadOnlyArray::from_array(root_file_inputs),
      ),
      bundles=ReadOnlyArray::from_array(bundle_inputs),
      gates=rp_empty_gates(),
    ),
  )
  let old_reply = rp_expect_plan(
    @core.build_workspace_rule_plan(
      workspace=ws_id,
      scope=Bundle(source=old_sid),
      root=@core.RulePlanRootInput(
        plan=root_plan,
        settings=root_settings,
        file_inputs=ReadOnlyArray::from_array(root_file_inputs),
      ),
      bundles=ReadOnlyArray::from_array(bundle_inputs),
      gates=rp_empty_gates(),
    ),
  )
  let new_reply = rp_expect_plan(
    @core.build_workspace_rule_plan(
      workspace=ws_id,
      scope=Bundle(source=new_sid),
      root=@core.RulePlanRootInput(
        plan=root_plan,
        settings=root_settings,
        file_inputs=ReadOnlyArray::from_array(root_file_inputs),
      ),
      bundles=ReadOnlyArray::from_array(bundle_inputs),
      gates=rp_empty_gates(),
    ),
  )

  // Policies list is identical across scopes.
  assert_eq(root_reply.policies, old_reply.policies)
  assert_eq(root_reply.policies, new_reply.policies)

  // okf-v0.2 is NOT in root_plan, and is in [old, older] in bundle order.
  let v02 = rp_find_policy(root_reply, "root:set:okf-v0.2")
  assert_eq(v02.in_root_plan, false)
  assert_eq(v02.in_bundle_plans, [old_sid, older_sid])
  let v03 = rp_find_policy(root_reply, "root:set:okf-v0.3")
  assert_eq(v03.in_root_plan, true)
  assert_eq(v03.in_bundle_plans, [new_sid])

  // Bundle `new` naming `openspec` profile gets a Profile policy with its declared rule count and 0 rules in bundle plan.
  let root_os_pol = rp_find_policy(new_reply, "root:profile:openspec")
  let new_os = rp_find_policy(new_reply, "bundle:\{new_sid}:profile:openspec")
  assert_eq(new_os.kind, Profile)
  assert_eq(new_os.declared_rule_count, root_os_pol.declared_rule_count)
  assert_true(new_os.declared_rule_count >= 3)
  assert_eq(new_os.rules_can_have_weight, false)
  let new_os_rules = new_reply.rules
    .iter()
    .filter(r => r.policy == new_os.key)
    .collect()
  assert_eq(new_os_rules.length(), 0)
  let root_os_rules = new_reply.rules
    .iter()
    .filter(r => r.policy == "root:profile:openspec")
    .collect()
  assert_eq(root_os_rules.length(), root_os_pol.declared_rule_count)

  // Root pack `rules/custom.yaml` declares 1 rule; wins in `new`, loses to `okf-v0.2` in `old` with DuplicateDefinition.
  let custom_pol = rp_find_policy(root_reply, "root:pack:rules/custom.yaml")
  assert_eq(custom_pol.declared_rule_count, 1)
  assert_eq(
    rp_find_rule(new_reply, "concept-no-frontmatter").policy,
    "root:pack:rules/custom.yaml",
  )
  assert_eq(
    rp_find_rule(old_reply, "concept-no-frontmatter").policy,
    "root:set:okf-v0.2",
  )
  assert_true(
    old_reply.problems
    .iter()
    .any(p => {
      p ==
      DuplicateDefinition(
        rule="concept-no-frontmatter",
        source="rules/custom.yaml",
        layer=PolicyRoot,
      )
    }),
  )
}

///|
test "Policies of the design.md example: change count, score notes, counted facts, and merge rules first" {
  let ws_id = rp_ws()
  let openspec = @openspec.OpenSpecProfile()
  let dict = @core.DictionaryProfile(findings=[], audited_paths=[])
  let cfg_toml =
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
  guard @core.parse_committed_project_kb_settings([
      ("mission-control.toml", cfg_toml),
    ])
    is Loaded(settings=root_settings, ..) else {
    fail("expected config load")
  }
  let dec_load = @packs.PackLoad::read(
    rp_origin("rules/decisions.yaml"),
    rp_decisions_yaml,
  )
  let rev_load = @packs.RegoPolicyLoad::read(
    rp_origin("policies/review.rego"),
    rp_review_rego,
  )
  let td_load = @packs.PackLoad::read(
    rp_origin("rules/team-design.yaml"),
    rp_team_design_yaml,
  )
  let policy = @core.build_server_policy_layer(
    root_settings,
    openspec~,
    dictionary=dict,
    ordered_root_sources=[PackSource(dec_load), RegoSource(rev_load)],
  )
  let root_plan = @packs.RulePlan::merge(
    [@knowledge.okf_v03_conformance(), @knowledge.advisory()],
    policy,
    [],
  )
  let b_design = rp_load_bundle("design", [
    (
      "design/index.md", "---\nokf_version: \"0.3\"\nx-mission-control:\n  use: [rules/team-design.yaml]\n---\n# Design\n",
    ),
  ])
  let (design_own, _) = @packs.KbSettings::of_bundle(b_design)
  let design_plan = @packs.RulePlan::merge(
    [@knowledge.okf_v03_conformance(), @knowledge.advisory()],
    policy,
    [
      @packs.Layer::bundle(
        b_design.label(),
        sources=[PackSource(td_load)],
        provenance=design_own.origins[:],
      ),
    ],
  )
  let design_sid = @core.workspace_bundle_source_id(ws_id, "design")
  let root_file_inputs : Array[@core.PolicyFileInput] = [
    Read(
      path="rules/decisions.yaml",
      is_rego=false,
      raw_text=rp_decisions_yaml,
      admission_refusal=None,
      fixtures=[],
      companion_rego_test=Absent,
    ),
    Read(
      path="policies/review.rego",
      is_rego=true,
      raw_text=rp_review_rego,
      admission_refusal=None,
      fixtures=[],
      companion_rego_test=Absent,
    ),
  ]
  let design_file_inputs : Array[@core.PolicyFileInput] = [
    Read(
      path="rules/team-design.yaml",
      is_rego=false,
      raw_text=rp_team_design_yaml,
      admission_refusal=None,
      fixtures=[],
      companion_rego_test=Absent,
    ),
  ]

  let root_reply = rp_expect_plan(
    @core.build_workspace_rule_plan(
      workspace=ws_id,
      scope=PolicyRoot,
      root=@core.RulePlanRootInput(
        plan=root_plan,
        settings=root_settings,
        file_inputs=ReadOnlyArray::from_array(root_file_inputs),
      ),
      bundles=[
        @core.RulePlanBundleInput(
          root_rel="design",
          source=design_sid,
          bundle=b_design,
          plan=design_plan,
          has_layer=true,
          own_settings=design_own,
          file_inputs=design_file_inputs[:],
        ),
      ],
      gates=rp_empty_gates(),
    ),
  )

  // Merge rules appear FIRST in the rule list.
  assert_eq(root_reply.rules[0].name, "rule-override-refused")
  assert_eq(root_reply.rules[0].policy, "root:merge")
  assert_eq(root_reply.rules[0].counted, MergeDecisions)
  assert_eq(root_reply.rules[1].name, "rule-disabled")
  assert_eq(root_reply.rules[2].name, "rule-pack-invalid")
  assert_eq(root_reply.rules[3].name, "rego-classifier-failed")
  assert_eq(root_reply.rules[3].counted, ClassifierProblems)

  // Configuration has exactly 4 setting changes (NOT built-in Default marks).
  let cfg_pol = rp_find_policy(root_reply, "root:config")
  assert_eq(cfg_pol.change_count, Some(4))
  assert_eq(cfg_pol.files, Some(["mission-control.toml"]))

  // Built-in profiles have file: None.
  assert_eq(rp_find_policy(root_reply, "root:profile:openspec").file, None)
  assert_eq(rp_find_policy(root_reply, "root:set:openspec-quality").file, None)
  assert_eq(rp_find_policy(root_reply, "root:profile:dictionary").file, None)

  // Root packs/rego have rules_can_have_weight: true and declared counts.
  let dec_pol = rp_find_policy(root_reply, "root:pack:rules/decisions.yaml")
  assert_eq(dec_pol.declared_rule_count, 2)
  assert_eq(dec_pol.rules_can_have_weight, true)
  let rev_pol = rp_find_policy(root_reply, "root:rego:policies/review.rego")
  assert_eq(rev_pol.declared_rule_count, 1)
  assert_eq(rev_pol.rules_can_have_weight, true)

  // Bundle pack has rules_can_have_weight: false and replaces_scoring: [decision-needs-owner (5)].
  let td_pol = rp_find_policy(
    root_reply,
    "bundle:\{design_sid}:pack:rules/team-design.yaml",
  )
  assert_eq(td_pol.declared_rule_count, 3)
  assert_eq(td_pol.rules_can_have_weight, false)
  assert_eq(td_pol.replaces_scoring, [
    { rule: "decision-needs-owner", weight: rp_dec("5"), },
  ])

  // Requirement-scenario-limit has weight 0.5, default 0.25, TrustedBy(PolicyRoot), selector & check texts.
  let rsl = rp_find_rule(root_reply, "requirement-scenario-limit")
  assert_eq(rsl.default_weight, rp_dec("0.25"))
  assert_eq(rsl.weight, rp_dec("0.5"))
  assert_eq(rsl.weight_layer, Some(PolicyRoot))
  assert_eq(rsl.counted, TrustedBy(PolicyRoot))
  assert_true(rsl.selector_text is Some(_))
  assert_true(rsl.check_text.contains("parts:"))

  // Built-in profile rule has no selector_text and profile check_text.
  let no_scen = rp_find_rule(root_reply, "openspec-requirement-no-scenario")
  assert_eq(no_scen.selector_text, None)
  assert_true(no_scen.check_text.contains("profile openspec"))

  // Disabled rule state.
  let fuk = rp_find_rule(root_reply, "frontmatter-unknown-key")
  assert_eq(fuk.state, TurnedOff(by=PolicyRoot))
}

///|
test "Summary of a policy file, TooLarge, pack tests, and Rego tests compared with @rego.run_tests" {
  let ws_id = rp_ws()
  let openspec = @openspec.OpenSpecProfile()
  let dict = @core.DictionaryProfile(findings=[], audited_paths=[])

  let pack_with_tests =
    #|pack: tested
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
    #|  - fixture: tests/fail
    #|    expect:
    #|      - rule: decision-needs-owner
    #|        path: /other.md
    #|
  let zero_pack_yaml =
    #|pack: zero
    #|rules:
    #|  - name: zero-rule
    #|    severity: info
    #|    select: { type: Decision }
    #|    require: { fields: [owner] }
    #|
  let rego_self_test =
    #|package mc.self
    #|
    #|# METADATA
    #|# scope: rule
    #|# custom:
    #|#   okf:
    #|#     rule: self-rego-rule
    #|#     severity: warn
    #|deny contains msg if {
    #|  false
    #|  msg := {"path": "x", "message": "never"}
    #|}
    #|
    #|test_main if {
    #|  1 == 1
    #|}
    #|
  let rego_companion_test =
    #|package mc.review
    #|
    #|test_one if { 1 == 1 }
    #|test_two if { 2 == 2 }
    #|test_three if { 3 == 3 }
    #|todo_test_later if { false }
    #|
  let rego_bad_test =
    #|package mc.review
    #|test_broken if { ??? }
    #|

  // Compare with `@rego.run_tests` (what `kb rules test` runs).
  let cli_self_report = @rego.run_tests(@rego.compile_sources([rego_self_test]))
  let cli_comp_report = @rego.run_tests(
    @rego.compile_sources([rp_review_rego, rego_companion_test]),
  )

  let root_file_inputs : Array[@core.PolicyFileInput] = [
    Read(
      path="rules/tested.yaml",
      is_rego=false,
      raw_text=pack_with_tests,
      admission_refusal=None,
      fixtures=[
        (
          "tests/pass",
          Loaded([
            ("index.md", "---\nokf_version: \"0.3\"\n---\n# T\n"),
            ("a.md", "---\ntype: Decision\ntitle: D\n---\n# D\n"),
          ]),
        ),
        (
          "tests/missing",
          Failed(
            path="tests/missing",
            reason="fixture folder not found: `tests/missing`",
          ),
        ),
        (
          "tests/fail",
          Loaded([
            ("index.md", "---\nokf_version: \"0.3\"\n---\n# T\n"),
            ("a.md", "---\ntype: Decision\ntitle: D\n---\n# D\n"),
          ]),
        ),
      ],
      companion_rego_test=Absent,
    ),
    Read(
      path="rules/zero.yaml",
      is_rego=false,
      raw_text=zero_pack_yaml,
      admission_refusal=None,
      fixtures=[],
      companion_rego_test=Absent,
    ),
    TooLarge(
      path="rules/huge.yaml",
      is_rego=false,
      size_bytes=262145L,
      limit_bytes=262144L,
    ),
    Unreadable(
      path="rules/gone.yaml",
      is_rego=false,
      reason="file not found: `rules/gone.yaml`",
    ),
    Read(
      path="policies/self.rego",
      is_rego=true,
      raw_text=rego_self_test,
      admission_refusal=None,
      fixtures=[],
      companion_rego_test=Absent,
    ),
    Read(
      path="policies/review.rego",
      is_rego=true,
      raw_text=rp_review_rego,
      admission_refusal=None,
      fixtures=[],
      companion_rego_test=Loaded(
        path="policies/review_test.rego",
        raw_text=rego_companion_test,
      ),
    ),
    Read(
      path="policies/badtest.rego",
      is_rego=true,
      raw_text=rp_review_rego,
      admission_refusal=None,
      fixtures=[],
      companion_rego_test=Loaded(
        path="policies/badtest_test.rego",
        raw_text=rego_bad_test,
      ),
    ),
    Read(
      path="policies/refusedtest.rego",
      is_rego=true,
      raw_text=rp_review_rego,
      admission_refusal=None,
      fixtures=[],
      companion_rego_test=Refused(
        path="policies/refusedtest_test.rego",
        reason="refused escaping symlink",
      ),
    ),
  ]

  let policy = @core.build_server_policy_layer(
    @packs.KbSettings::empty(),
    openspec~,
    dictionary=dict,
  )
  let root_plan = @packs.RulePlan::merge(
    [@knowledge.okf_v03_conformance(), @knowledge.advisory()],
    policy,
    [],
  )
  let plan = rp_expect_plan(
    @core.build_workspace_rule_plan(
      workspace=ws_id,
      scope=PolicyRoot,
      root=@core.RulePlanRootInput(
        plan=root_plan,
        file_inputs=ReadOnlyArray::from_array(root_file_inputs),
      ),
      gates=rp_empty_gates(),
    ),
  )

  // Pack tests: 1 passed, 1 failed, 1 error (missing fixture) + File problem naming fixture.
  let tested_pol = rp_find_policy(plan, "root:pack:rules/tested.yaml")
  assert_eq(
    tested_pol.file,
    Some(
      Read(
        check=Passed,
        tests=Ran(passed=1, failed=1, skipped=0, errors=1, not_run=None),
        digest=@text.fingerprint(@text.document_text(pack_with_tests)).as_str(),
      ),
    ),
  )
  assert_true(
    plan.problems.iter().any(p => p is File(path="tests/missing", ..)),
  )

  // Root pack with only weight-0 rule still has rules_can_have_weight = true and tests = NoTests.
  let zero_pol = rp_find_policy(plan, "root:pack:rules/zero.yaml")
  assert_eq(zero_pol.rules_can_have_weight, true)
  assert_eq(
    zero_pol.file,
    Some(
      Read(
        check=Passed,
        tests=NoTests,
        digest=@text.fingerprint(@text.document_text(zero_pack_yaml)).as_str(),
      ),
    ),
  )

  // TooLarge policy file has exact size & limit and no check/tests/digest.
  let huge_pol = rp_find_policy(plan, "root:pack:rules/huge.yaml")
  assert_eq(huge_pol.declared_rule_count, 0)
  assert_eq(
    huge_pol.file,
    Some(
      TooLarge(path="rules/huge.yaml", size_bytes=262145L, limit_bytes=262144L),
    ),
  )

  // Unreadable policy file.
  let gone_pol = rp_find_policy(plan, "root:pack:rules/gone.yaml")
  assert_eq(
    gone_pol.file,
    Some(
      Unreadable(
        path="rules/gone.yaml",
        reason="file not found: `rules/gone.yaml`",
      ),
    ),
  )

  // Rego test in policy itself matches `@rego.run_tests`.
  let self_pol = rp_find_policy(plan, "root:rego:policies/self.rego")
  assert_eq(
    self_pol.file,
    Some(
      Read(
        check=Passed,
        tests=Ran(
          passed=cli_self_report.passed_count(),
          failed=cli_self_report.failed_count(),
          skipped=cli_self_report.skipped_count(),
          errors=cli_self_report.error_count(),
          not_run=None,
        ),
        digest=@text.fingerprint(@text.document_text(rego_self_test)).as_str(),
      ),
    ),
  )

  // Rego companion test file matches `@rego.run_tests`: 3 passed, 1 skipped.
  let comp_pol = rp_find_policy(plan, "root:rego:policies/review.rego")
  assert_eq(
    comp_pol.file,
    Some(
      Read(
        check=Passed,
        tests=Ran(
          passed=cli_comp_report.passed_count(),
          failed=cli_comp_report.failed_count(),
          skipped=cli_comp_report.skipped_count(),
          errors=cli_comp_report.error_count(),
          not_run=None,
        ),
        digest=@text.fingerprint(@text.document_text(rp_review_rego)).as_str(),
      ),
    ),
  )

  // Rego companion compile error -> check Passed + SuiteError.
  let bad_pol = rp_find_policy(plan, "root:rego:policies/badtest.rego")
  guard bad_pol.file is Some(Read(check=Passed, tests=SuiteError(message~), ..)) else {
    fail(
      "expected SuiteError for badtest.rego, got \{@debug.to_string(bad_pol.file)}",
    )
  }
  assert_true(!message.is_empty())

  // Rego companion refused -> check Passed + NotRun(InputUnavailable) + File problem.
  let ref_pol = rp_find_policy(plan, "root:rego:policies/refusedtest.rego")
  assert_eq(
    ref_pol.file,
    Some(
      Read(
        check=Passed,
        tests=NotRun(InputUnavailable),
        digest=@text.fingerprint(@text.document_text(rp_review_rego)).as_str(),
      ),
    ),
  )
  assert_true(
    plan.problems
    .iter()
    .any(p => p is File(path="policies/refusedtest_test.rego", ..)),
  )
}

///|
test "Work limits: Rego test step limit mid-suite, omitted tests with 51 findings, reply size omitting findings, and TooLarge reply" {
  let ws_id = rp_ws()
  let openspec = @openspec.OpenSpecProfile()
  let dict = @core.DictionaryProfile(findings=[], audited_paths=[])
  let two_test_rego =
    #|package mc.lim
    #|
    #|# METADATA
    #|# scope: rule
    #|# custom:
    #|#   okf:
    #|#     rule: lim-rule
    #|#     severity: warn
    #|deny contains msg if {
    #|  false
    #|  msg := {"path": "x", "message": "never"}
    #|}
    #|
    #|test_a if {
    #|  x := [i | some i in [1, 2, 3, 4, 5]]
    #|  count(x) == 5
    #|}
    #|
    #|test_b if {
    #|  y := [i | some i in [1, 2, 3, 4, 5]]
    #|  count(y) == 5
    #|}
    #|
  // Measure exact steps of test_a using eval_rule_counted so the test limit is
  // strictly between steps(test_a) and steps(test_a) + steps(test_b).
  let compiled = @rego.compile_sources([two_test_rego])
  let (_, steps_a) = @rego_vm.eval_rule_counted(compiled, [
    "mc", "lim", "test_a",
  ])
  let (_, steps_b) = @rego_vm.eval_rule_counted(compiled, [
    "mc", "lim", "test_b",
  ])
  let mid_steps = steps_a.to_int64() + (steps_b / 2).to_int64()
  assert_true(mid_steps > steps_a.to_int64())
  assert_true(mid_steps < (steps_a + steps_b).to_int64())

  // Create a bundle with 51 broken links so `link-broken` has 51 findings.
  let broken_lines = StringBuilder()
  broken_lines.write_string("---\ntype: Guide\ntitle: Links\n---\n# Links\n\n")
  for i in 1..<=51 {
    broken_lines.write_string("See [missing \{i}](./missing-\{i}.md).\n")
  }
  let b_links = rp_load_bundle("links", [
    ("links/index.md", "---\nokf_version: \"0.3\"\n---\n# Links\n"),
    ("links/doc.md", broken_lines.to_string()),
  ])
  let policy = @core.build_server_policy_layer(
    @packs.KbSettings::empty(),
    openspec~,
    dictionary=dict,
  )
  let root_plan = @packs.RulePlan::merge(
    [@knowledge.okf_v03_conformance(), @knowledge.advisory()],
    policy,
    [],
  )
  let links_sid = @core.workspace_bundle_source_id(ws_id, "links")
  let bundle_inputs : Array[@core.RulePlanBundleInput] = [
    @core.RulePlanBundleInput(
      root_rel="links",
      source=links_sid,
      bundle=b_links,
      plan=root_plan,
      has_layer=false,
    ),
  ]
  let file_inputs : Array[@core.PolicyFileInput] = [
    Read(
      path="policies/review.rego",
      is_rego=true,
      raw_text=two_test_rego,
      admission_refusal=None,
      fixtures=[],
      companion_rego_test=Absent,
    ),
  ]

  // 1. Mid-suite Rego step limit: 1 passed, 1 not_run(LimitReached); omitted Tests only, so link-broken keeps all 50 of 51 findings.
  let step_limited = rp_expect_plan(
    @core.build_workspace_rule_plan(
      workspace=ws_id,
      scope=PolicyRoot,
      root=@core.RulePlanRootInput(
        plan=root_plan,
        file_inputs=ReadOnlyArray::from_array(file_inputs),
      ),
      bundles=ReadOnlyArray::from_array(bundle_inputs),
      gates=rp_empty_gates(),
      options=@core.RulePlanEvalOptions(
        limits=@core.RulePlanLimits(max_rego_test_steps=mid_steps),
      ),
    ),
  )
  let rev_pol = rp_find_policy(step_limited, "root:rego:policies/review.rego")
  assert_eq(
    rev_pol.file,
    Some(
      Read(
        check=Passed,
        tests=Ran(
          passed=1,
          failed=0,
          skipped=0,
          errors=0,
          not_run=Some({ count: 1, reason: LimitReached, }),
        ),
        digest=@text.fingerprint(@text.document_text(two_test_rego)).as_str(),
      ),
    ),
  )
  assert_eq(
    step_limited.completeness,
    Incomplete(omitted=[Tests(["root:rego:policies/review.rego"])]),
  )
  let lb_full = rp_find_rule(step_limited, "link-broken")
  assert_eq(lb_full.finding_count, 51)
  assert_eq(lb_full.findings.length(), 50)

  // 2. Reply size limit that omits findings (just below full encoded size, above 0-findings size).
  let full_bytes = @utf8.encode(
      @app.WireRulePlanReply::Plan(step_limited).to_json().stringify(),
    )
    .length()
    .to_int64()
  let trimmed_reply = rp_expect_plan(
    @core.build_workspace_rule_plan(
      workspace=ws_id,
      scope=PolicyRoot,
      root=@core.RulePlanRootInput(
        plan=root_plan,
        file_inputs=ReadOnlyArray::from_array(file_inputs),
      ),
      bundles=ReadOnlyArray::from_array(bundle_inputs),
      gates=rp_empty_gates(),
      options=@core.RulePlanEvalOptions(
        limits=@core.RulePlanLimits(
          max_rego_test_steps=mid_steps,
          max_reply_bytes=full_bytes - 500L,
        ),
      ),
    ),
  )
  let lb_trimmed = rp_find_rule(trimmed_reply, "link-broken")
  assert_eq(lb_trimmed.finding_count, 51)
  assert_true(lb_trimmed.findings.length() < 50)
  assert_true(
    match trimmed_reply.completeness {
      Incomplete(omitted~) => omitted.iter().any(o => o is Findings)
      Complete => false
    },
  )

  // 3. Reply limit smaller than the structural plan -> TooLarge reply.
  let tl_reply = @core.build_workspace_rule_plan(
    workspace=ws_id,
    scope=PolicyRoot,
    root=@core.RulePlanRootInput(
      plan=root_plan,
      file_inputs=ReadOnlyArray::from_array(file_inputs),
    ),
    bundles=ReadOnlyArray::from_array(bundle_inputs),
    gates=rp_empty_gates(),
    options=@core.RulePlanEvalOptions(
      limits=@core.RulePlanLimits(max_reply_bytes=500L),
    ),
  )
  guard rp_roundtrip(tl_reply)
    is TooLarge(limit_bytes=500L, size_bytes~, policies~, rules~) else {
    fail("expected TooLarge, got \{@debug.to_string(tl_reply)}")
  }
  assert_true(size_bytes > 500L)
  assert_eq(policies, step_limited.policies.length())
  assert_eq(rules, step_limited.rules.length())
}

///|
test "Task 4.2 Findings: 120 findings capped to 50 sorted, bundle weight override in PolicyRoot, OKF v0.2 vs v0.3 isolation, pack error line 3, Rego budget failure, and replaced rule-pack-invalid" {
  let ws_id = rp_ws()
  let openspec = @openspec.OpenSpecProfile()
  let dict = @core.DictionaryProfile(findings=[], audited_paths=[])

  // 1. 120 non-EARS requirements in openspec bundle -> finding_count 120, first 50 sorted by (path, line, message).
  let spec_buf = StringBuilder()
  spec_buf.write_string("# Spec\n\n## Requirements\n\n")
  for i in 1..<=120 {
    spec_buf.write_string(
      "### Requirement: Req \{i}\nThe system does thing \{i} without EARS.\n\n#### Scenario: S\{i}\n- **WHEN** x\n- **THEN** y\n\n",
    )
  }
  let b_os = rp_load_bundle(
    "openspec",
    [("openspec/specs/big/spec.md", spec_buf.to_string())],
    openspec~,
  )

  // 2. Bundle `design` raises weight of `requirement-scenario-limit` to 2 (from root 0.5).
  let cfg_toml =
    #|[kb]
    #|use = ["openspec", "rules/decisions.yaml", "policies/slow.rego"]
    #|overridable = ["requirement-scenario-limit"]
    #|
    #|[kb.weight]
    #|requirement-scenario-limit = "0.5"
    #|
  guard @core.parse_committed_project_kb_settings([
      ("mission-control.toml", cfg_toml),
    ])
    is Loaded(settings=root_settings, ..) else {
    fail("expected config load")
  }
  // Standalone Rego rule with tiny budget=1 so it exceeds its step limit and reports a PolicyFile finding with 0 points and no line.
  let slow_rego =
    #|package mc.slow
    #|
    #|# METADATA
    #|# scope: rule
    #|# custom:
    #|#   okf:
    #|#     rule: review-open-question
    #|#     severity: warn
    #|#     budget: 1
    #|deny contains msg if {
    #|  some doc in input.documents
    #|  some i in [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]
    #|  i > 0
    #|  msg := {"path": doc.path, "message": "slow"}
    #|}
    #|
  let dec_load = @packs.PackLoad::read(
    rp_origin("rules/decisions.yaml"),
    rp_decisions_yaml,
  )
  let slow_load = @packs.RegoPolicyLoad::read(
    rp_origin("policies/slow.rego"),
    slow_rego,
  )
  let policy = @core.build_server_policy_layer(
    root_settings,
    openspec~,
    dictionary=dict,
    ordered_root_sources=[PackSource(dec_load), RegoSource(slow_load)],
  )
  let root_plan = @packs.RulePlan::merge(
    [@knowledge.okf_v03_conformance(), @knowledge.advisory()],
    policy,
    [],
  )

  // Broken bundle pack on line 3 in `design`, plus bundle weight override `requirement-scenario-limit: 2`.
  let broken_pack_yaml = "pack: broken\nrules:\n  - name: Bad_Name\n    severity: warn\n"
  let broken_load = @packs.PackLoad::read(
    rp_origin("rules/team-design.yaml"),
    broken_pack_yaml,
  )
  let b_design = rp_load_bundle(
    "design",
    [
      (
        "design/index.md", "---\nokf_version: \"0.3\"\nx-mission-control:\n  use: [openspec, rules/team-design.yaml]\n  weight:\n    requirement-scenario-limit: \"2\"\n---\n# Design\n",
      ),
      (
        "design/changes/c1/specs/cap/spec.md", "# Delta\n\n## ADDED Requirements\n\n### Requirement: Too Many Scenarios\nWHEN x, the system SHALL y.\n\n#### Scenario: One\n- **WHEN** a\n- **THEN** b\n\n#### Scenario: Two\n- **WHEN** a\n- **THEN** b\n\n#### Scenario: Three\n- **WHEN** a\n- **THEN** b\n\n#### Scenario: Four\n- **WHEN** a\n- **THEN** b\n",
      ),
    ],
    openspec~,
  )
  let (design_own, _) = @packs.KbSettings::of_bundle(b_design)
  let design_plan = @packs.RulePlan::merge(
    [@knowledge.okf_v03_conformance(), @knowledge.advisory()],
    policy,
    [
      @packs.Layer::bundle(
        b_design.label(),
        sources=[PackSource(broken_load)],
        weights=design_own.weights[:],
        provenance=design_own.origins[:],
      ),
    ],
  )

  // Two OKF version bundles (`old` v0.2 and `new` v0.3) each with invalid frontmatter in `a.md` and `old` having a concept without frontmatter.
  let b_old = rp_load_bundle("old", [
    ("old/index.md", "---\nokf_version: \"0.2\"\n---\n# Old\n"),
    ("old/bad.md", "---\n: invalid: [yaml\n---\n# Bad\n"),
    ("old/plain.md", "# Plain concept without frontmatter\n"),
  ])
  let b_new = rp_load_bundle("new", [
    ("new/index.md", "---\nokf_version: \"0.3\"\n---\n# New\n"),
    ("new/bad.md", "---\n: invalid: [yaml\n---\n# Bad\n"),
  ])
  let old_plan = @packs.RulePlan::merge(
    [@knowledge.okf_v02_conformance(), @knowledge.advisory()],
    policy,
    [],
  )
  let new_plan = @packs.RulePlan::merge(
    [@knowledge.okf_v03_conformance(), @knowledge.advisory()],
    policy,
    [],
  )

  let os_sid = @core.workspace_bundle_source_id(ws_id, "openspec")
  let design_sid = @core.workspace_bundle_source_id(ws_id, "design")
  let old_sid = @core.workspace_bundle_source_id(ws_id, "old")
  let new_sid = @core.workspace_bundle_source_id(ws_id, "new")
  let bundle_inputs : Array[@core.RulePlanBundleInput] = [
    @core.RulePlanBundleInput(
      root_rel="openspec",
      source=os_sid,
      bundle=b_os,
      plan=root_plan,
      has_layer=false,
    ),
    @core.RulePlanBundleInput(
      root_rel="design",
      source=design_sid,
      bundle=b_design,
      plan=design_plan,
      has_layer=true,
      own_settings=design_own,
      file_inputs=[
        Read(
          path="rules/team-design.yaml",
          is_rego=false,
          raw_text=broken_pack_yaml,
          admission_refusal=None,
          fixtures=[],
          companion_rego_test=Absent,
        ),
      ],
    ),
    @core.RulePlanBundleInput(
      root_rel="old",
      source=old_sid,
      bundle=b_old,
      plan=old_plan,
      has_layer=false,
    ),
    @core.RulePlanBundleInput(
      root_rel="new",
      source=new_sid,
      bundle=b_new,
      plan=new_plan,
      has_layer=false,
    ),
  ]
  let root_files : Array[@core.PolicyFileInput] = [
    Read(
      path="rules/decisions.yaml",
      is_rego=false,
      raw_text=rp_decisions_yaml,
      admission_refusal=None,
      fixtures=[],
      companion_rego_test=Absent,
    ),
    Read(
      path="policies/slow.rego",
      is_rego=true,
      raw_text=slow_rego,
      admission_refusal=None,
      fixtures=[],
      companion_rego_test=Absent,
    ),
  ]

  let root_reply = rp_expect_plan(
    @core.build_workspace_rule_plan(
      workspace=ws_id,
      scope=PolicyRoot,
      root=@core.RulePlanRootInput(
        plan=root_plan,
        settings=root_settings,
        file_inputs=ReadOnlyArray::from_array(root_files),
      ),
      bundles=ReadOnlyArray::from_array(bundle_inputs),
      gates=rp_empty_gates(),
    ),
  )

  // 120 findings of openspec-requirement-not-ears -> count 120, 50 findings in line order.
  let ears_rule = rp_find_rule(root_reply, "openspec-requirement-not-ears")
  assert_eq(ears_rule.finding_count, 120)
  assert_eq(ears_rule.findings.length(), 50)
  for i in 1..<ears_rule.findings.length() {
    let prev = ears_rule.findings[i - 1].line.unwrap_or(0)
    let cur = ears_rule.findings[i].line.unwrap_or(0)
    assert_true(prev <= cur)
  }

  // Bundle `design` finding of `requirement-scenario-limit` carries Bundle(design_sid) and 2 points in PolicyRoot reply!
  let rsl = rp_find_rule(root_reply, "requirement-scenario-limit")
  assert_eq(rsl.finding_count, 1)
  assert_eq(rsl.findings[0].evaluated_in, Bundle(source=design_sid))
  assert_eq(rsl.findings[0].points, rp_dec("2"))
  assert_eq(
    rsl.findings[0].subject,
    Document(path="design/changes/c1/specs/cap/spec.md"),
  )

  // Rego rule hitting step budget produces a PolicyFile finding with no line and 0 points.
  let slow_rule = rp_find_rule(root_reply, "review-open-question")
  assert_true(slow_rule.finding_count >= 1)
  assert_true(
    slow_rule.findings
    .iter()
    .any(f => {
      f.subject == PolicyFile(path="policies/slow.rego") &&
      f.line is None &&
      f.points == rp_dec("0")
    }),
  )

  // Pack parse error on line 3 in `design`: appears in `rule-pack-invalid` with line 3 and 0 points.
  let pack_inv_root = rp_find_rule(root_reply, "rule-pack-invalid")
  assert_true(
    pack_inv_root.findings
    .iter()
    .any(f => {
      f.subject == PolicyFile(path="rules/team-design.yaml") &&
      f.line == Some(3) &&
      f.points == rp_dec("0") &&
      f.evaluated_in == Bundle(source=design_sid)
    }),
  )

  // Sibling bundle `new` does NOT have `rule-pack-invalid` finding for `design`'s broken pack.
  let new_reply = rp_expect_plan(
    @core.build_workspace_rule_plan(
      workspace=ws_id,
      scope=Bundle(source=new_sid),
      root=@core.RulePlanRootInput(
        plan=root_plan,
        settings=root_settings,
        file_inputs=ReadOnlyArray::from_array(root_files),
      ),
      bundles=ReadOnlyArray::from_array(bundle_inputs),
      gates=rp_empty_gates(),
    ),
  )
  let pack_inv_new = rp_find_rule(new_reply, "rule-pack-invalid")
  assert_eq(pack_inv_new.finding_count, 0)

  // `concept-no-frontmatter` (okf-v0.2 only) is NOT in PolicyRoot reply, but IS in `old` reply with 1 finding.
  assert_false(
    root_reply.rules.iter().any(r => r.name == "concept-no-frontmatter"),
  )
  let old_reply = rp_expect_plan(
    @core.build_workspace_rule_plan(
      workspace=ws_id,
      scope=Bundle(source=old_sid),
      root=@core.RulePlanRootInput(
        plan=root_plan,
        settings=root_settings,
        file_inputs=ReadOnlyArray::from_array(root_files),
      ),
      bundles=ReadOnlyArray::from_array(bundle_inputs),
      gates=rp_empty_gates(),
    ),
  )
  let cnf_old = rp_find_rule(old_reply, "concept-no-frontmatter")
  assert_eq(cnf_old.policy, "root:set:okf-v0.2")
  assert_true(cnf_old.finding_count >= 1)

  // `frontmatter-invalid` grouped by `(policy_key, rule_name)`: `old` gets `old/bad.md` under `okf-v0.2`,
  // `new` gets `new/bad.md` under `okf-v0.3`, and `PolicyRoot` gets ONLY `new/bad.md` under `okf-v0.3`.
  let fi_old = rp_find_rule(old_reply, "frontmatter-invalid")
  assert_eq(fi_old.policy, "root:set:okf-v0.2")
  assert_true(
    fi_old.findings.iter().any(f => f.subject == Document(path="old/bad.md")),
  )
  assert_false(
    fi_old.findings.iter().any(f => f.subject == Document(path="new/bad.md")),
  )
  let fi_new = rp_find_rule(new_reply, "frontmatter-invalid")
  assert_eq(fi_new.policy, "root:set:okf-v0.3")
  assert_true(
    fi_new.findings.iter().any(f => f.subject == Document(path="new/bad.md")),
  )
  assert_false(
    fi_new.findings.iter().any(f => f.subject == Document(path="old/bad.md")),
  )
  let fi_root = rp_find_rule(root_reply, "frontmatter-invalid")
  assert_eq(fi_root.policy, "root:set:okf-v0.3")
  assert_true(
    fi_root.findings.iter().any(f => f.subject == Document(path="new/bad.md")),
  )
  assert_false(
    fi_root.findings.iter().any(f => f.subject == Document(path="old/bad.md")),
  )
}

///|
test "Task 4.2 Findings of merge rules: rego-classifier-failed weight refused, 0 points, fails Error Findings gate; replaced rule-pack-invalid has 0 findings" {
  let ws_id = rp_ws()
  let openspec = @openspec.OpenSpecProfile()
  let dict = @core.DictionaryProfile(findings=[], audited_paths=[])

  // 1. Config tries to give `rego-classifier-failed` weight 5; a Rego classifier fails on a live change document.
  let bad_classifier_pack =
    #|pack: bad-cls
    #|classify:
    #|  - name: crash-cls
    #|    rego: |
    #|      package cls.crash
    #|      facts := "not-an-array"
    #|rules: []
    #|
  let replace_inv_pack =
    #|pack: own-invalid
    #|rules:
    #|  - name: team-pack-invalid
    #|    severity: warn
    #|    replaces: rule-pack-invalid
    #|    select: { type: Decision }
    #|    require: { fields: [owner] }
    #|
  let broken_pack = "pack: broken\nrules:\n  - name: Bad_Name\n"
  let cfg_toml =
    #|[kb]
    #|use = ["openspec", "rules/bad-cls.yaml", "rules/own-invalid.yaml", "rules/broken.yaml"]
    #|
    #|[kb.weight]
    #|rego-classifier-failed = "5"
    #|
  guard @core.parse_committed_project_kb_settings([
      ("mission-control.toml", cfg_toml),
    ])
    is Loaded(settings=root_settings, ..) else {
    fail("expected config load")
  }
  let bad_cls_load = @packs.PackLoad::read(
    rp_origin("rules/bad-cls.yaml"),
    bad_classifier_pack,
  )
  let rep_inv_load = @packs.PackLoad::read(
    rp_origin("rules/own-invalid.yaml"),
    replace_inv_pack,
  )
  let broken_load = @packs.PackLoad::read(
    rp_origin("rules/broken.yaml"),
    broken_pack,
  )
  let policy = @core.build_server_policy_layer(
    root_settings,
    openspec~,
    dictionary=dict,
    ordered_root_sources=[
      PackSource(bad_cls_load),
      PackSource(rep_inv_load),
      PackSource(broken_load),
    ],
  )
  let root_plan = @packs.RulePlan::merge(
    [@knowledge.okf_v03_conformance(), @knowledge.advisory()],
    policy,
    [],
  )
  let doc_path = "openspec/changes/add-status/proposal.md"
  let doc_text = "# Add Status\n\nSummary paragraph.\n"
  let b_os = rp_load_bundle("openspec", [(doc_path, doc_text)], openspec~)
  let item_id = Show::to_string(
    @core.live_intent_id_for_path(ws_id, doc_path).unwrap(),
  )
  let intent : @app.WorkspaceIntent = {
    workspace: ws_id,
    items: [
      {
        id: item_id,
        slug: "add-status",
        title: "Add Status",
        adapter: @app.AdapterId::openspec(),
        stage: "implement",
        status: Active,
        origin_path: "openspec/changes/add-status",
        task_progress: { completed: 1, total: 1, },
        packet: {
          documents: [
            {
              step: 1,
              role: Proposal,
              title: "Add Status",
              path: doc_path,
              summary: "Summary",
              review: None,
              source_lines: ["# Add Status", "", "Summary paragraph."],
              requirements: [],
              tasks: [],
            },
          ],
        },
      },
    ],
    specs: [],
    diagnostics: [],
  }
  let ws_dict : @app.WorkspaceDictionary = {
    workspace: ws_id,
    graphs: [],
    concepts: [],
    findings: [],
    ambiguities: [],
    problems: [],
  }
  let scorecards = @core.evaluate_workspace_scorecards(
    workspace=ws_id,
    intent~,
    dict=ws_dict,
    workflow=@core.WorkspaceWorkflow::default(),
    root_plan~,
    bundles=[
      @core.ScoringBundleInput(root_rel="openspec", bundle=b_os, plan=root_plan),
    ],
  )
  let gates = @core.wire_gate_policy_of(Ok(scorecards))
  let os_sid = @core.workspace_bundle_source_id(ws_id, "openspec")
  let reply = rp_expect_plan(
    @core.build_workspace_rule_plan(
      workspace=ws_id,
      scope=PolicyRoot,
      root=@core.RulePlanRootInput(plan=root_plan, settings=root_settings, file_inputs=[
        Read(
          path="rules/bad-cls.yaml",
          is_rego=false,
          raw_text=bad_classifier_pack,
          admission_refusal=None,
          fixtures=[],
          companion_rego_test=Absent,
        ),
        Read(
          path="rules/own-invalid.yaml",
          is_rego=false,
          raw_text=replace_inv_pack,
          admission_refusal=None,
          fixtures=[],
          companion_rego_test=Absent,
        ),
        Read(
          path="rules/broken.yaml",
          is_rego=false,
          raw_text=broken_pack,
          admission_refusal=None,
          fixtures=[],
          companion_rego_test=Absent,
        ),
      ]),
      bundles=[
        @core.RulePlanBundleInput(
          root_rel="openspec",
          source=os_sid,
          bundle=b_os,
          plan=root_plan,
          has_layer=false,
        ),
      ],
      gates~,
    ),
  )

  // `rego-classifier-failed` keeps effective weight 0, refused weight step, error finding with 0 points.
  let rcf = rp_find_rule(reply, "rego-classifier-failed")
  assert_eq(rcf.weight, rp_dec("0"))
  assert_true(
    rcf.steps[0].changes
    .iter()
    .any(c => c.result == Refused(MergeRuleTakesNoPoints)),
  )
  assert_eq(rcf.finding_count, 1)
  assert_eq(rcf.findings[0].severity, Error)
  assert_eq(rcf.findings[0].points, rp_dec("0"))
  assert_eq(rcf.findings[0].subject, Document(path=doc_path))

  // `Error Findings` gate lists `item_id` (`add-status`) as failing!
  let err_gate = reply.gates.gates
    .iter()
    .find_first(g => g.name == "Error Findings")
    .unwrap()
  assert_eq(err_gate.failing, Evaluated([item_id]))

  // Because `team-pack-invalid` replaced `rule-pack-invalid`, `rule-pack-invalid` has 0 findings,
  // while `rules/broken.yaml` keeps its failed check and File problem!
  let rpi = rp_find_rule(reply, "rule-pack-invalid")
  assert_eq(rpi.state, Replaced(by="team-pack-invalid"))
  assert_eq(rpi.finding_count, 0)
  let broken_pol = rp_find_policy(reply, "root:pack:rules/broken.yaml")
  assert_true(
    match broken_pol.file {
      Some(Read(check=Failed(line=3, ..), tests=NotRun(CheckFailed), ..)) =>
        true
      _ => false
    },
  )
  assert_true(
    reply.problems.iter().any(p => p is File(path="rules/broken.yaml", ..)),
  )
}

///|
test "workspace_bundle_source_id raises TreePathError on >256 chars and build_workspace_rule_plan raises RulePlanScopeError on unknown bundle" {
  let ws_id = rp_ws()
  let long_rel = "\{"a".repeat(130)}/\{"b".repeat(130)}"
  assert_eq(long_rel.length(), 261)
  let bad_sid : Result[@app.SourceId, @app.TreePathError] = Ok(
    @core.workspace_bundle_source_id(ws_id, long_rel),
  ) catch {
    err => Err(err)
  }
  assert_true(bad_sid is Err(_))

  let missing_sid = @core.workspace_bundle_source_id(ws_id, "missing")
  let empty_plan = @packs.RulePlan::merge(
    [@knowledge.okf_v03_conformance()],
    @packs.PolicyLayer(),
    [],
  )
  let scope_res : Result[@app.WireRulePlanReply, @core.RulePlanScopeError] = Ok(
    @core.build_workspace_rule_plan(
      workspace=ws_id,
      scope=Bundle(source=missing_sid),
      root=@core.RulePlanRootInput(plan=empty_plan),
      gates=rp_empty_gates(),
    ),
  ) catch {
    err => Err(err)
  }
  assert_eq(scope_res, Err(UnknownBundleScope(source=missing_sid)))
}

///|
test "SRV-6 max_rego_test_steps caps YAML pack rego rule checks and records LimitReached" {
  let ws_id = rp_ws()
  let rego_pack_yaml =
    #|pack: rego-steps
    #|rules:
    #|  - name: heavy-rego-check
    #|    description: Expensive embedded Rego check.
    #|    severity: warn
    #|    select: { type: Decision }
    #|    rego: |
    #|      package pack.heavy
    #|      deny contains msg if {
    #|        xs := [i | some i in numbers.range(1, 50)]
    #|        count(xs) == 50
    #|        msg := "heavy hit"
    #|      }
    #|tests:
    #|  - fixture: tests/one
    #|    expect:
    #|      - rule: heavy-rego-check
    #|        path: /a.md
    #|  - fixture: tests/two
    #|    expect:
    #|      - rule: heavy-rego-check
    #|        path: /a.md
    #|
  let fixture_files : ReadOnlyArray[(String, String)] = ReadOnlyArray::from_array([
      ("index.md", "---\nokf_version: \"0.3\"\n---\n# Fixture\n"),
      ("a.md", "---\ntype: Decision\n---\n# Decision\n"),
    ],
  )
  let pack_load = @packs.PackLoad::read(
    rp_origin("rules/rego-steps.yaml"),
    rego_pack_yaml,
  )
  let policy_layer = @packs.PolicyLayer(sources=[PackSource(pack_load)])
  let root_plan = @packs.RulePlan::merge(
    [@knowledge.okf_v03_conformance()],
    policy_layer,
    [],
  )
  let file_input : @core.PolicyFileInput = Read(
    path="rules/rego-steps.yaml",
    is_rego=false,
    raw_text=rego_pack_yaml,
    admission_refusal=None,
    fixtures=[
      ("tests/one", Loaded(fixture_files)),
      ("tests/two", Loaded(fixture_files)),
    ],
    companion_rego_test=Absent,
  )

  // 1. Tiny budget (50 steps) halts test 0 -> NotRun(LimitReached) + Incomplete(Tests).
  let capped_first = rp_expect_plan(
    @core.build_workspace_rule_plan(
      workspace=ws_id,
      scope=PolicyRoot,
      root=@core.RulePlanRootInput(plan=root_plan, file_inputs=[file_input]),
      gates=rp_empty_gates(),
      options=@core.RulePlanEvalOptions(
        limits=@core.RulePlanLimits(max_rego_test_steps=50L),
      ),
    ),
  )
  let pol0 = rp_find_policy(capped_first, "root:pack:rules/rego-steps.yaml")
  guard pol0.file is Some(Read(check=Passed, tests=NotRun(LimitReached), ..)) else {
    fail("expected NotRun(LimitReached), got \{@debug.to_string(pol0.file)}")
  }
  assert_eq(
    capped_first.completeness,
    Incomplete(omitted=[Tests(["root:pack:rules/rego-steps.yaml"])]),
  )

  // 2. Generous budget passes both tests with Complete reply.
  let full = rp_expect_plan(
    @core.build_workspace_rule_plan(
      workspace=ws_id,
      scope=PolicyRoot,
      root=@core.RulePlanRootInput(plan=root_plan, file_inputs=[file_input]),
      gates=rp_empty_gates(),
    ),
  )
  let pol_full = rp_find_policy(full, "root:pack:rules/rego-steps.yaml")
  guard pol_full.file
    is Some(
      Read(
        check=Passed,
        tests=Ran(passed=2, failed=0, skipped=0, errors=0, not_run=None),
        ..
      ),
    ) else {
    fail(
      "expected 2 passing pack rego tests, got \{@debug.to_string(pol_full.file)}",
    )
  }
  assert_eq(full.completeness, Complete)

  // 3. Mid-sized budget (enough for test 0, not test 1) passes test 0 and marks test 1 LimitReached.
  let partial = rp_expect_plan(
    @core.build_workspace_rule_plan(
      workspace=ws_id,
      scope=PolicyRoot,
      root=@core.RulePlanRootInput(plan=root_plan, file_inputs=[file_input]),
      gates=rp_empty_gates(),
      options=@core.RulePlanEvalOptions(
        limits=@core.RulePlanLimits(max_rego_test_steps=350L),
      ),
    ),
  )
  let pol_part = rp_find_policy(partial, "root:pack:rules/rego-steps.yaml")
  guard pol_part.file
    is Some(
      Read(
        check=Passed,
        tests=Ran(
          passed=1,
          failed=0,
          skipped=0,
          errors=0,
          not_run=Some({ count: 1, reason: LimitReached, }),
        ),
        ..
      ),
    ) else {
    fail(
      "expected 1 passed + 1 not_run(LimitReached), got \{@debug.to_string(pol_part.file)}",
    )
  }
  assert_eq(
    partial.completeness,
    Incomplete(omitted=[Tests(["root:pack:rules/rego-steps.yaml"])]),
  )
}

///|
test "SRV-6 stripping tests on a 0-finding plan does not falsely list Findings in completeness" {
  let ws_id = rp_ws()
  let rego_with_test =
    #|package mc.clean
    #|
    #|# METADATA
    #|# scope: rule
    #|# description: Never fires on clean workspace.
    #|# custom:
    #|#   okf:
    #|#     rule: clean-check
    #|#     severity: warn
    #|deny contains msg if {
    #|  false
    #|  msg := "never"
    #|}
    #|test_clean_pass if {
    #|  true
    #|}
    #|
  let rego_load = @packs.RegoPolicyLoad::read(
    rp_origin("policies/clean.rego"),
    rego_with_test,
  )
  let policy_layer = @packs.PolicyLayer(sources=[RegoSource(rego_load)])
  let root_plan = @packs.RulePlan::merge(
    [@knowledge.okf_v03_conformance()],
    policy_layer,
    [],
  )
  // Companion test fails compilation with a long SuiteError message (naming an
  // undefined 200-char function) so stripping test results strictly shrinks the
  // encoded reply size even after adding `completeness: Incomplete(omitted=[Tests(...)])`.
  let long_bad_companion = "package mc.clean\ntest_x if {\n  unknown_fn_" +
    "x".repeat(200) +
    "(1)\n}\n"
  let file_input : @core.PolicyFileInput = Read(
    path="policies/clean.rego",
    is_rego=true,
    raw_text=rego_with_test,
    admission_refusal=None,
    fixtures=[],
    companion_rego_test=Loaded(
      path="policies/clean_test.rego",
      raw_text=long_bad_companion,
    ),
  )
  // Full reply has 0 findings and SuiteError(..), which encodes larger than NotRun(LimitReached).
  let full = rp_expect_plan(
    @core.build_workspace_rule_plan(
      workspace=ws_id,
      scope=PolicyRoot,
      root=@core.RulePlanRootInput(plan=root_plan, file_inputs=[file_input]),
      gates=rp_empty_gates(),
    ),
  )
  assert_true(full.rules.iter().all(r => r.finding_count == 0))
  let full_bytes = @utf8.encode(
      @app.WireRulePlanReply::Plan(full).to_json().stringify(),
    )
    .length()
    .to_int64()
  // Set max_reply_bytes 1 byte smaller than the full reply so tests are stripped while structural plan fits.
  let stripped = rp_expect_plan(
    @core.build_workspace_rule_plan(
      workspace=ws_id,
      scope=PolicyRoot,
      root=@core.RulePlanRootInput(plan=root_plan, file_inputs=[file_input]),
      gates=rp_empty_gates(),
      options=@core.RulePlanEvalOptions(
        limits=@core.RulePlanLimits(max_reply_bytes=full_bytes - 1L),
      ),
    ),
  )
  let pol = rp_find_policy(stripped, "root:rego:policies/clean.rego")
  guard pol.file is Some(Read(check=Passed, tests=NotRun(LimitReached), ..)) else {
    fail(
      "expected stripped tests=NotRun(LimitReached), got \{@debug.to_string(pol.file)}",
    )
  }
  // Must list ONLY Tests and NOT Findings because the plan had 0 findings!
  assert_eq(
    stripped.completeness,
    Incomplete(omitted=[Tests(["root:rego:policies/clean.rego"])]),
  )
}

///|
test "PolicyRoot non-document deduplication preserves bundle's own failing pack with same relative path" {
  let ws_id = rp_ws()
  let bad_yaml = "pack: dup\nrules:\n  - name: Bad_Name\n"
  let root_load = @packs.PackLoad::read(rp_origin("rules/bad.yaml"), bad_yaml)
  let bundle_load = @packs.PackLoad::read(rp_origin("rules/bad.yaml"), bad_yaml)
  let policy_layer = @packs.PolicyLayer(sources=[PackSource(root_load)])
  let root_plan = @packs.RulePlan::merge(
    [@knowledge.okf_v03_conformance()],
    policy_layer,
    [],
  )
  let design_bundle = rp_load_bundle("design", [
    ("design/index.md", "---\nokf_version: \"0.3\"\n---\n# Design\n"),
  ])
  let design_layer = @packs.Layer::bundle(design_bundle.label(), sources=[
    PackSource(bundle_load),
  ])
  let design_plan = @packs.RulePlan::merge(
    [@knowledge.okf_v03_conformance()],
    policy_layer,
    [design_layer],
  )
  let design_sid = @core.workspace_bundle_source_id(ws_id, "design")
  let design_own : @packs.KbSettings = {
    ..@packs.KbSettings::empty(),
    uses: [PackPath("rules/bad.yaml")],
  }
  let fin : @core.PolicyFileInput = Read(
    path="rules/bad.yaml",
    is_rego=false,
    raw_text=bad_yaml,
    admission_refusal=None,
    fixtures=[],
    companion_rego_test=Absent,
  )
  let reply = rp_expect_plan(
    @core.build_workspace_rule_plan(
      workspace=ws_id,
      scope=PolicyRoot,
      root=@core.RulePlanRootInput(plan=root_plan, file_inputs=[fin]),
      bundles=[
        @core.RulePlanBundleInput(
          root_rel="design",
          source=design_sid,
          bundle=design_bundle,
          plan=design_plan,
          has_layer=true,
          own_settings=design_own,
          file_inputs=[fin],
        ),
      ],
      gates=rp_empty_gates(),
    ),
  )
  let rpi = rp_find_rule(reply, "rule-pack-invalid")
  assert_eq(rpi.finding_count, 2)
  assert_true(
    rpi.findings
    .iter()
    .any(f => {
      f.subject == PolicyFile(path="rules/bad.yaml") &&
      f.evaluated_in == PolicyRoot
    }),
  )
  assert_true(
    rpi.findings
    .iter()
    .any(f => {
      f.subject == PolicyFile(path="rules/bad.yaml") &&
      f.evaluated_in == Bundle(source=design_sid)
    }),
  )
}

///|
/// A call port of the check of the example that gives one fixed reply.
priv struct RpCheckPort {
  reply : String
}

///|
impl @extension.ExtensionPort for RpCheckPort with fn call(self, _, _) {
  @utf8.encode(self.reply)
}

///|
impl @extension.ExtensionPort for RpCheckPort with fn stop_reason(_) {
  None
}

///|
test "Findings now of a rule: points of a finding of an extension check" {
  let ws_id = rp_ws()
  let pack_yaml =
    #|pack: team-notes
    #|classify:
    #|  - name: release-note-fixes
    #|    in: { type: Release Note }
    #|    match: { kind: paragraph }
    #|    assert: { type: Fix }
    #|rules:
    #|  - name: release-note-fix-has-ticket
    #|    severity: warn
    #|    weight: "8"
    #|    select: { type: Release Note, part: { type: Fix } }
    #|    extension: team-checks
    #|
  let cfg_toml =
    #|[kb]
    #|use = ["rules/notes.yaml"]
    #|overridable = ["release-note-fix-has-ticket"]
    #|
  guard @core.parse_committed_project_kb_settings([
      ("mission-control.toml", cfg_toml),
    ])
    is Loaded(settings=root_settings, ..) else {
    fail("expected config load")
  }
  let policy = @core.build_server_policy_layer(
    root_settings,
    openspec=@openspec.OpenSpecProfile(),
    dictionary=@core.DictionaryProfile(findings=[], audited_paths=[]),
    ordered_root_sources=[
      PackSource(
        @packs.PackLoad::read(rp_origin("rules/notes.yaml"), pack_yaml),
      ),
    ],
  )
  // The check gives the first fix two findings that differ only in their points, the
  // second fix a finding with no points, and the third fix a finding with 6 points.
  let port = RpCheckPort::{
    reply: "{\"findings\":[{\"part\":\"0.0\",\"message\":\"a\",\"points\":\"2\"},{\"part\":\"0.0\",\"message\":\"a\",\"points\":\"1\"},{\"part\":\"0.1\",\"message\":\"b\"},{\"part\":\"0.2\",\"message\":\"c\",\"points\":\"6\"}]}",
  }
  let extensions = @packs.ExtensionSource(() => {
    @extension.ExtensionSet(_ => Some(Loaded(port)))
  })
  let rule_sets = [@knowledge.okf_v03_conformance(), @knowledge.advisory()]
  let root_plan = @packs.RulePlan::merge(rule_sets, policy, [], extensions~)
  let note = "---\ntype: Release Note\ntitle: Release\ndescription: A release\n---\n## Fixes\n\nPAY-1042 No crash on start.\n\nFaster start of the app.\n\nFaster export.\n"
  let b_notes = rp_load_bundle("notes", [
    ("notes/index.md", "---\nokf_version: \"0.3\"\n---\n# Notes\n"),
    ("notes/releases/1.5.md", note),
  ])
  // The bundle `design` sets the weight of the rule to 4.
  let b_design = rp_load_bundle("design", [
    (
      "design/index.md", "---\nokf_version: \"0.3\"\nx-mission-control:\n  weight:\n    release-note-fix-has-ticket: \"4\"\n---\n# Design\n",
    ),
    ("design/releases/1.5.md", note),
  ])
  let (design_own, _) = @packs.KbSettings::of_bundle(b_design)
  let design_plan = @packs.RulePlan::merge(
    rule_sets,
    policy,
    [
      @packs.Layer::bundle(
        b_design.label(),
        weights=design_own.weights[:],
        provenance=design_own.origins[:],
      ),
    ],
    extensions~,
  )
  let bundle_inputs : Array[@core.RulePlanBundleInput] = [
    @core.RulePlanBundleInput(
      root_rel="design",
      source=@core.workspace_bundle_source_id(ws_id, "design"),
      bundle=b_design,
      plan=design_plan,
      has_layer=true,
      own_settings=design_own,
    ),
    @core.RulePlanBundleInput(
      root_rel="notes",
      source=@core.workspace_bundle_source_id(ws_id, "notes"),
      bundle=b_notes,
      plan=root_plan,
      has_layer=false,
    ),
  ]
  let root_files : Array[@core.PolicyFileInput] = [
    Read(
      path="rules/notes.yaml",
      is_rego=false,
      raw_text=pack_yaml,
      admission_refusal=None,
      fixtures=[],
      companion_rego_test=Absent,
    ),
  ]
  let reply = rp_expect_plan(
    @core.build_workspace_rule_plan(
      workspace=ws_id,
      scope=PolicyRoot,
      root=@core.RulePlanRootInput(
        plan=root_plan,
        settings=root_settings,
        file_inputs=ReadOnlyArray::from_array(root_files),
      ),
      bundles=ReadOnlyArray::from_array(bundle_inputs),
      gates=rp_empty_gates(),
    ),
  )
  let rule = rp_find_rule(reply, "release-note-fix-has-ticket")
  let found : Array[(String, Int32, String, String)] = rule.findings
    .iter()
    .map(finding => {
      let path = match finding.subject {
        Document(path~) => path
        _ => "not a document"
      }
      (path, finding.line.unwrap_or(0), finding.message, "\{finding.points}")
    })
    .collect()
  // A finding has the points of its check, or the weight of its rule in its bundle when
  // the check gives no points or more points. These are its points in a scorecard (the
  // tests "Scoring rules" of `moonrockz/mission-control-knowledge/scoring`). Two findings that differ only in
  // their points are in the order of their points.
  assert_eq(found, [
    ("design/releases/1.5.md", 8, "a", "1"),
    ("design/releases/1.5.md", 8, "a", "2"),
    ("design/releases/1.5.md", 10, "b", "4"),
    ("design/releases/1.5.md", 12, "c", "4"),
    ("notes/releases/1.5.md", 8, "a", "1"),
    ("notes/releases/1.5.md", 8, "a", "2"),
    ("notes/releases/1.5.md", 10, "b", "8"),
    ("notes/releases/1.5.md", 12, "c", "6"),
  ])
}

// The tests of a rule pack with extensions on the server: the scenarios of the ADDED
// requirements of `app/rule-views` in the change `run-extensions-in-rule-tests`.

///|
/// A call port of a test case on the server. The check gives the finding `PAY-1042 is
/// still open` on the fix `0.0` of a note that names `PAY-1042`, and the classifier gives
/// the fact `type: Fix` to the fix `0.0` of a note that names a ticket. A request with
/// the text `instruction-limit` reaches the instruction limit, and a request with the text
/// `guest-error` gets the error `ticket table is absent` of the guest.
priv struct RtcPort {
  log : Array[String]
}

///|
impl @extension.ExtensionPort for RtcPort with fn call(self, _, request) {
  let text = @utf8.decode_lossy(request)
  self.log.push(text)
  if text.contains("instruction-limit") {
    raise InstructionLimit
  }
  if text.contains("guest-error") {
    raise Guest(@extension.GuestMessage("ticket table is absent"))
  }
  let reply = if text.has_prefix("{\"classifier\"") {
    if text.contains("PAY-") {
      "{\"facts\":[{\"part\":\"0.0\",\"key\":\"type\",\"value\":\"Fix\"}]}"
    } else {
      "{\"facts\":[]}"
    }
  } else if text.contains("PAY-1042") {
    "{\"findings\":[{\"part\":\"0.0\",\"message\":\"PAY-1042 is still open\"}]}"
  } else {
    "{\"findings\":[]}"
  }
  @utf8.encode(reply)
}

///|
impl @extension.ExtensionPort for RtcPort with fn stop_reason(_) {
  None
}

///|
/// The source of the extensions of a server that declares the names that a test gives.
/// It counts each question of its sets, and each question for a declared name gives a
/// new port.
priv struct RtcSource {
  names : Array[String]
  unavailable : @extension.UnavailableReason?
  log : Array[String]
  mut questions : Int32
}

///|
fn RtcSource::new(
  names~ : Array[String] = ["team-checks"],
  unavailable? : @extension.UnavailableReason,
) -> RtcSource {
  { names, unavailable, log: [], questions: 0, }
}

///|
fn RtcSource::source(self : RtcSource) -> @packs.ExtensionSource {
  @packs.ExtensionSource(() => {
    @extension.ExtensionSet(name => {
      self.questions += 1
      guard self.names.contains(name.as_str()) else { return None }
      match self.unavailable {
        Some(reason) => Some(Unavailable(reason))
        None => Some(Loaded(RtcPort::{ log: self.log, }))
      }
    })
  })
}

///|
/// The pack of the example of `okf/extension-checks` without its tests.
let rtc_check_pack : String =
  #|pack: team-notes
  #|classify:
  #|  - name: release-note-fixes
  #|    in: { type: Release Note }
  #|    match: { kind: paragraph }
  #|    assert: { type: Fix }
  #|rules:
  #|  - name: release-note-fix-has-ticket
  #|    severity: warn
  #|    weight: "8"
  #|    select: { type: Release Note, part: { type: Fix } }
  #|    extension: team-checks
  #|

///|
/// A pack with the classifier of `team-facts` and the check of `team-checks`.
let rtc_two_extensions_pack : String =
  #|pack: team-notes
  #|classify:
  #|  - name: release-note-fixes
  #|    in: { type: Release Note }
  #|    extension: team-facts
  #|rules:
  #|  - name: release-note-fix-has-ticket
  #|    severity: warn
  #|    weight: "8"
  #|    select: { type: Release Note, part: { type: Fix } }
  #|    extension: team-checks
  #|

///|
/// The test cases of a pack: each pair is a fixture and the paths of the expected
/// findings of `rule`.
fn rtc_tests(rule : String, cases : Array[(String, Array[String])]) -> String {
  let buf = StringBuilder()
  buf.write_string("tests:\n")
  for case_ in cases {
    let (fixture, paths) = case_
    buf.write_string("  - fixture: \{fixture}\n")
    if paths.is_empty() {
      buf.write_string("    expect: []\n")
    } else {
      buf.write_string("    expect:\n")
      for path in paths {
        buf.write_string("      - { rule: \{rule}, path: \{path} }\n")
      }
    }
  }
  buf.to_string()
}

///|
/// A fixture with the bundle `notes` and release notes whose only fix starts with the
/// text that the caller gives.
fn rtc_fixture(notes : Array[(String, String)]) -> @core.PackFixtureSnapshot {
  let files : Array[(String, String)] = [
    ("notes/index.md", "---\nokf_version: \"0.3\"\n---\n# Notes\n"),
  ]
  for note in notes {
    let (name, fix) = note
    files.push(
      (
        "notes/releases/\{name}.md",
        "---\ntype: Release Note\n---\n## Fixes\n\n\{fix} No crash on start.\n",
      ),
    )
  }
  Loaded(ReadOnlyArray::from_array(files))
}

///|
/// A pack file of the policy root as the shell reads it, with its fixtures.
fn rtc_input(
  path : String,
  yaml : String,
  fixtures : Array[(String, @core.PackFixtureSnapshot)],
) -> @core.PolicyFileInput {
  Read(
    path~,
    is_rego=false,
    raw_text=yaml,
    admission_refusal=None,
    fixtures=ReadOnlyArray::from_array(fixtures),
    companion_rego_test=Absent,
  )
}

///|
/// The reply of the policy root for the pack files that the caller gives.
fn rtc_reply(
  inputs : Array[(String, String, Array[(String, @core.PackFixtureSnapshot)])],
  source : RtcSource,
  limits~ : @core.RulePlanLimits = @core.RulePlanLimits::default(),
  classifier_limits~ : @packs.RegoClassifierLimits = @packs.RegoClassifierLimits::default(),
) -> @app.WorkspaceRulePlan raise {
  let sources : Array[@packs.RuleSource] = inputs.map(input => {
    PackSource(@packs.PackLoad::read(rp_origin(input.0), input.1))
  })
  let root_plan = @packs.RulePlan::merge(
    [@knowledge.okf_v03_conformance()],
    @packs.PolicyLayer(sources~),
    [],
  )
  rp_expect_plan(
    @core.build_workspace_rule_plan(
      workspace=rp_ws(),
      scope=PolicyRoot,
      root=@core.RulePlanRootInput(
        plan=root_plan,
        file_inputs=ReadOnlyArray::from_array(
          inputs.map(input => rtc_input(input.0, input.1, input.2)),
        ),
      ),
      gates=rp_empty_gates(),
      options=@core.RulePlanEvalOptions(
        limits~,
        classifier_limits~,
        test_extensions=source.source(),
      ),
    ),
  )
}

///|
/// The test results of a pack file of the policy root.
fn rtc_tests_of(
  plan : @app.WorkspaceRulePlan,
  path : String,
) -> @app.WirePolicyTests raise {
  guard rp_find_policy(plan, "root:pack:\{path}").file
    is Some(Read(check=Passed, tests~, ..)) else {
    fail("expected a read pack `\{path}`")
  }
  tests
}

///|
/// The problems of a reply that name a fixture, as pairs of the fixture and the reason.
fn rtc_fixture_problems(
  plan : @app.WorkspaceRulePlan,
) -> Array[(String, String)] {
  plan.problems
  .iter()
  .filter_map(problem => {
    match problem {
      File(path~, reason~) if path.has_prefix("fixtures/") =>
        Some((path, reason))
      _ => None
    }
  })
  .collect()
}

///|
test "Extensions in the tests of a rule pack: test case of an extension check" {
  let source = RtcSource::new()
  let yaml = rtc_check_pack +
    rtc_tests("release-note-fix-has-ticket", [
      ("fixtures/open", ["/releases/1.4.md"]),
    ])
  let plan = rtc_reply(
    [
      (
        "rules/notes.yaml",
        yaml,
        [("fixtures/open", rtc_fixture([("1.4", "PAY-1042")]))],
      ),
    ],
    source,
  )
  assert_eq(
    rtc_tests_of(plan, "rules/notes.yaml"),
    Ran(passed=1, failed=0, skipped=0, errors=0, not_run=None),
  )
  assert_eq(rtc_fixture_problems(plan), [])
  assert_eq(source.log.length(), 1)
}

///|
test "Extension fault in the tests of a rule pack: call that reaches a limit" {
  let source = RtcSource::new()
  let yaml = rtc_check_pack +
    rtc_tests("release-note-fix-has-ticket", [("fixtures/open", [])])
  let plan = rtc_reply(
    [
      (
        "rules/notes.yaml",
        yaml,
        [
          (
            "fixtures/open",
            rtc_fixture([
              ("1.4", "PAY-2000"),
              ("1.5", "PAY-2001 instruction-limit"),
            ]),
          ),
        ],
      ),
    ],
    source,
  )
  assert_eq(
    rtc_tests_of(plan, "rules/notes.yaml"),
    Ran(passed=0, failed=0, skipped=0, errors=1, not_run=None),
  )
  assert_eq(rtc_fixture_problems(plan), [
    (
      "fixtures/open", "/releases/1.5.md in the bundle notes: extension team-checks: the call reached the instruction limit",
    ),
  ])
}

///|
test "Extension fault in the tests of a rule pack: two test cases on one fixture" {
  let source = RtcSource::new(unavailable=NoPermit("the permit is `deny`"))
  let yaml = rtc_check_pack +
    rtc_tests("release-note-fix-has-ticket", [
      ("fixtures/open", []),
      ("fixtures/open", []),
    ])
  let plan = rtc_reply(
    [
      (
        "rules/notes.yaml",
        yaml,
        [("fixtures/open", rtc_fixture([("1.4", "PAY-2000")]))],
      ),
    ],
    source,
  )
  let problems = rtc_fixture_problems(plan)
  assert_eq(
    rtc_tests_of(plan, "rules/notes.yaml"),
    Ran(passed=0, failed=0, skipped=0, errors=2, not_run=None),
  )
  assert_eq(problems.length(), 1)
  assert_true(
    problems
    .iter()
    .all(problem => {
      problem.0 == "fixtures/open" &&
      problem.1.contains("team-checks") &&
      problem.1.contains("the permit is `deny`")
    }),
    msg=@debug.to_string(problems),
  )
  assert_eq(source.log.length(), 0)
}

///|
test "Extension fault in the tests of a rule pack: more than eight faults" {
  let source = RtcSource::new()
  let yaml = rtc_check_pack +
    rtc_tests("release-note-fix-has-ticket", [("fixtures/many", [])])
  let notes = Array::makei(20, index => {
    let name = if index + 1 < 10 { "1.0\{index + 1}" } else { "1.\{index + 1}" }
    (name, "PAY-2000 guest-error")
  })
  let plan = rtc_reply(
    [("rules/notes.yaml", yaml, [("fixtures/many", rtc_fixture(notes))])],
    source,
  )
  let expected = Array::makei(8, index => {
    (
      "fixtures/many",
      "/releases/1.0\{index + 1}.md in the bundle notes: extension team-checks: it reported the error: ticket table is absent",
    )
  })
  expected.push(("fixtures/many", "12 more faults"))
  assert_eq(
    rtc_tests_of(plan, "rules/notes.yaml"),
    Ran(passed=0, failed=0, skipped=0, errors=1, not_run=None),
  )
  assert_eq(rtc_fixture_problems(plan), expected)
}

///|
test "Extension fault in the tests of a rule pack: server without a host" {
  let source = RtcSource::new(unavailable=NoHost)
  let yaml = rtc_check_pack +
    rtc_tests("release-note-fix-has-ticket", [
      ("fixtures/open", ["/releases/1.4.md"]),
      ("fixtures/closed", []),
    ])
  let plan = rtc_reply(
    [
      (
        "rules/notes.yaml",
        yaml,
        [
          ("fixtures/open", rtc_fixture([("1.4", "PAY-1042")])),
          ("fixtures/closed", rtc_fixture([("1.4", "PAY-2000")])),
        ],
      ),
    ],
    source,
  )
  assert_eq(
    rtc_tests_of(plan, "rules/notes.yaml"),
    Ran(passed=0, failed=0, skipped=0, errors=2, not_run=None),
  )
  assert_eq(rtc_fixture_problems(plan), [
    (
      "fixtures/open", "the extension `team-checks` is unavailable: the program has no extension host",
    ),
    (
      "fixtures/closed", "the extension `team-checks` is unavailable: the program has no extension host",
    ),
  ])
}

///|
test "Extensions in the tests of a rule pack: classifier limits of the server" {
  let source = RtcSource::new()
  let yaml =
    #|pack: team-notes
    #|classify:
    #|  - name: release-note-work
    #|    in: { type: Release Note }
    #|    rego: |
    #|      package work
    #|      facts contains {"part": p.key, "key": "type", "value": "Fix"} if {
    #|        some p in input.parts
    #|        p.kind == "paragraph"
    #|      }
    #|rules:
    #|  - name: release-note-fix-has-ticket
    #|    severity: warn
    #|    weight: "8"
    #|    select: { type: Release Note, part: { type: Fix } }
    #|    extension: team-checks
    #|
  let yaml = yaml +
    rtc_tests("release-note-fix-has-ticket", [
      ("fixtures/open", ["/releases/1.4.md"]),
    ])
  let inputs = [
    (
      "rules/notes.yaml",
      yaml,
      [("fixtures/open", rtc_fixture([("1.4", "PAY-1042")]))],
    ),
  ]
  let wide = rtc_reply(inputs, source)
  let narrow = rtc_reply(
    inputs,
    source,
    classifier_limits=@packs.RegoClassifierLimits(per_classifier_steps=1),
  )
  assert_eq(
    rtc_tests_of(wide, "rules/notes.yaml"),
    Ran(passed=1, failed=0, skipped=0, errors=0, not_run=None),
  )
  assert_eq(
    rtc_tests_of(narrow, "rules/notes.yaml"),
    Ran(passed=0, failed=0, skipped=0, errors=1, not_run=None),
  )
}

///|
test "Limit of the extension loads of a request: limit of four loads" {
  let source = RtcSource::new(names=["team-checks", "team-facts"])
  let yaml = rtc_two_extensions_pack +
    rtc_tests("release-note-fix-has-ticket", [
      ("fixtures/open", ["/releases/1.4.md"]),
      ("fixtures/open", ["/releases/1.4.md"]),
      ("fixtures/open", ["/releases/1.4.md"]),
    ])
  let plan = rtc_reply(
    [
      (
        "rules/notes.yaml",
        yaml,
        [("fixtures/open", rtc_fixture([("1.4", "PAY-1042")]))],
      ),
    ],
    source,
    limits=@core.RulePlanLimits(max_extension_loads=4),
  )
  assert_eq(
    rtc_tests_of(plan, "rules/notes.yaml"),
    Ran(
      passed=2,
      failed=0,
      skipped=0,
      errors=0,
      not_run=Some({ count: 1, reason: LimitReached, }),
    ),
  )
  assert_eq(
    plan.completeness,
    Incomplete(omitted=[Tests(["root:pack:rules/notes.yaml"])]),
  )
  assert_eq(source.questions, 4)
}

///|
test "Limit of the extension loads of a request: fixture that cannot be read" {
  let source = RtcSource::new()
  let yaml = rtc_check_pack +
    rtc_tests("release-note-fix-has-ticket", [
      ("fixtures/absent", []),
      ("fixtures/open", ["/releases/1.4.md"]),
    ])
  let plan = rtc_reply(
    [
      (
        "rules/notes.yaml",
        yaml,
        [
          (
            "fixtures/absent",
            Failed(path="fixtures/absent", reason="no such folder"),
          ),
          ("fixtures/open", rtc_fixture([("1.4", "PAY-1042")])),
        ],
      ),
    ],
    source,
    limits=@core.RulePlanLimits(max_extension_loads=1),
  )
  assert_eq(
    rtc_tests_of(plan, "rules/notes.yaml"),
    Ran(passed=1, failed=0, skipped=0, errors=1, not_run=None),
  )
}

///|
test "Limit of the extension loads of a request: pack without an extension after the limit" {
  let source = RtcSource::new()
  let notes = rtc_check_pack +
    rtc_tests("release-note-fix-has-ticket", [
      ("fixtures/open", ["/releases/1.4.md"]),
      ("fixtures/open", ["/releases/1.4.md"]),
    ])
  let decisions =
    #|pack: decisions
    #|rules:
    #|  - name: decision-needs-owner
    #|    severity: warn
    #|    select: { type: Decision }
    #|    require: { fields: [owner] }
    #|
  let decisions = decisions +
    rtc_tests(
      "decision-needs-owner",
      Array::make(6, ("fixtures/decision", ["/a.md"])),
    )
  let decision_fixture : @core.PackFixtureSnapshot = Loaded([
    ("index.md", "---\nokf_version: \"0.3\"\n---\n# Fixture\n"),
    ("a.md", "---\ntype: Decision\n---\n# Decision\n"),
  ])
  let plan = rtc_reply(
    [
      (
        "rules/notes.yaml",
        notes,
        [("fixtures/open", rtc_fixture([("1.4", "PAY-1042")]))],
      ),
      (
        "rules/decisions.yaml",
        decisions,
        [("fixtures/decision", decision_fixture)],
      ),
    ],
    source,
    limits=@core.RulePlanLimits(max_extension_loads=1),
  )
  assert_eq(
    rtc_tests_of(plan, "rules/notes.yaml"),
    Ran(
      passed=1,
      failed=0,
      skipped=0,
      errors=0,
      not_run=Some({ count: 1, reason: LimitReached, }),
    ),
  )
  assert_eq(
    rtc_tests_of(plan, "rules/decisions.yaml"),
    Ran(passed=6, failed=0, skipped=0, errors=0, not_run=None),
  )
}

///|
test "Limit of the extension loads of a request: refused pack after the limit" {
  let source = RtcSource::new(names=["team-checks", "team-facts"])
  let two = rtc_two_extensions_pack +
    rtc_tests("release-note-fix-has-ticket", [
      ("fixtures/open", ["/releases/1.4.md"]),
    ])
  // A pack with 65 extension checks, one more than the merge admits: its fixture plan
  // has no use, so its test case needs no load.
  let refused = StringBuilder()
  refused.write_string("pack: many-checks\nrules:\n")
  for index in 0..<65 {
    refused.write_string(
      "  - name: check-\{index}\n    select: { type: Release Note }\n    extension: team-checks\n",
    )
  }
  refused.write_string(rtc_tests("check-0", [("fixtures/open", [])]))
  let fixture = rtc_fixture([("1.4", "PAY-1042")])
  let plan = rtc_reply(
    [
      ("rules/notes.yaml", two, [("fixtures/open", fixture)]),
      ("rules/many.yaml", refused.to_string(), [("fixtures/open", fixture)]),
    ],
    source,
    limits=@core.RulePlanLimits(max_extension_loads=1),
  )
  assert_eq(rtc_tests_of(plan, "rules/notes.yaml"), NotRun(LimitReached))
  assert_eq(rtc_tests_of(plan, "rules/many.yaml"), NotRun(LimitReached))
  assert_eq(source.questions, 0)
}

///|
test "Extensions in the tests of a rule pack: only a pack with a test case uses its extensions" {
  let with_tests = rtc_check_pack +
    rtc_tests("release-note-fix-has-ticket", [("fixtures/open", [])])
  let uses = @core.pack_test_extension_uses(
    [
      rtc_input("rules/untested.yaml", rtc_check_pack, []),
      rtc_input("rules/notes.yaml", with_tests, []),
      rtc_input("rules/again.yaml", with_tests, []),
    ],
    PolicyRoot,
  )
  assert_eq(uses.map(use_ => use_.name.as_str()), ["team-checks"])
  assert_eq(
    @core.pack_test_extension_uses(
      [rtc_input("rules/untested.yaml", rtc_check_pack, [])],
      PolicyRoot,
    ),
    [],
  )
}

///|
test "an invalid later scope preserves the earlier selectors and origin" {
  guard @core.parse_committed_project_kb_settings([
      (
        "mission-control.yaml", "kb:\n  scope:\n    stray-markdown:\n      targets: ['tree:kb']\n      exclude: ['tree:kb/generated']\n",
      ),
      (
        "mission-control.toml", "[kb.scope.stray-markdown]\ntargets = [\"tree:../other\"]\n",
      ),
    ])
    is Loaded(settings~, problems~, ..) else {
    fail("expected parsed settings")
  }
  assert_eq(problems.length(), 1)
  assert_eq(problems[0].origin, Some("mission-control.toml"))
  assert_eq(problems[0].key, "kb.scope.stray-markdown.targets")
  assert_eq(settings.scopes.length(), 2)
  for setting in settings.scopes {
    assert_eq(setting.origin, Some("mission-control.yaml"))
  }
  let plan = @packs.RulePlan::merge(
    [@knowledge.advisory()],
    @packs.PolicyLayer(scopes=settings.scopes),
    [],
  )
  assert_true(plan.includes_stray("kb/a.md"))
  assert_false(plan.includes_stray("kb/generated/a.md"))
  assert_false(plan.includes_stray("AGENTS.md"))
}

///|
test "value-equal scope decisions across layers mark only the winning entry Effective" {
  let rule_name = @knowledge.RuleName("link-broken")
  let sel = @packs.TargetSelector("tree:kb")
  let root_plan = @packs.RulePlan::merge(
    [@knowledge.advisory()],
    @packs.PolicyLayer(
      scopes=[{ field: Targets(rule_name), selectors: [sel], origin: None, }],
      overridable=[rule_name],
    ),
    [
      @packs.Layer::bundle(@okf.BundleLabel("kb"), scopes=[
        { field: Targets(rule_name), selectors: [sel], origin: None, },
      ]),
    ],
  )
  let reply = rp_expect_plan(
    @core.build_workspace_rule_plan(
      workspace=rp_ws(),
      scope=PolicyRoot,
      root=@core.RulePlanRootInput(plan=root_plan, file_inputs=[]),
      gates=rp_empty_gates(),
    ),
  )
  let rule = reply.rules
    .iter()
    .find_first(r => r.name == "link-broken")
    .unwrap()
  assert_eq(rule.scope_history.length(), 2)
  assert_eq(rule.scope_history[0].field, @app.WireScopeField::Targets)
  assert_eq(rule.scope_history[0].outcome, @app.WireScopeOutcome::Superseded)
  assert_eq(rule.scope_history[1].field, @app.WireScopeField::Targets)
  assert_eq(rule.scope_history[1].outcome, @app.WireScopeOutcome::Effective)
}
