// Unit tests for Rules view state transitions, chip projections, palette
// actions, keyboard handlers, and focus recovery (Tasks 5.1, 5.2, 6.2).

///|
fn dec(text : String) -> @numerics.Decimal {
  try! @numerics.Decimal(text)
}

///|
fn src(id : String) -> @app.SourceId {
  try! @app.SourceId(id)
}

///|
fn sample_rule(
  name~ : String,
  policy~ : String,
  defined_in~ : @app.WireRuleLayer = PolicyRoot,
  severity~ : @app.WireRuleSeverity = Warning,
  weight~ : String = "0",
  state~ : @app.WireRuleState = Active,
  overridable~ : Bool = false,
  definition_kind~ : @app.WireRuleDefinitionKind? = None,
  steps~ : ReadOnlyArray[@app.WireLayerStep] = [],
) -> @app.WirePlannedRule {
  {
    name,
    description: Some("Description of \{name}"),
    policy,
    defined_in,
    default_severity: severity,
    severity,
    severity_layer: None,
    default_weight: dec(weight),
    weight: dec(weight),
    weight_layer: None,
    state,
    overridable,
    counted: TrustedBy(defined_in),
    scope_history: [],
    selector_text: None,
    check_text: "Check in code",
    definition_kind,
    steps,
    finding_count: 0,
    findings: [],
  }
}

///|
fn sample_plan(
  scope~ : @app.WireRuleScope,
  policies~ : ReadOnlyArray[@app.WirePolicy],
  rules~ : ReadOnlyArray[@app.WirePlannedRule],
  bundles~ : ReadOnlyArray[@app.WireRuleBundle] = [],
) -> @app.WorkspaceRulePlan {
  {
    scope,
    bundles,
    policies,
    rules,
    gates: {
      digest: "fnv1a64:0123456789abcdef",
      gates: [
        {
          name: "Error Findings",
          description: "No error findings.",
          in_allow: true,
          failing: Evaluated([]),
        },
      ],
    },
    problems: [],
    completeness: Complete,
  }
}

///|
fn rules_test_workspace(
  view : TestView,
  ws_id : @app.WorkspaceId,
  name : String,
) -> @app.Workspace raise {
  ignore(view)
  {
    id: ws_id,
    name: @app.WorkspaceName(name),
    path: "/code/research",
    position: Unversioned,
    backend: @app.BackendId::folder(),
    folder: Present,
    opened: None,
  }
}

///|
fn open_live_rules_view() -> (TestView, @app.WorkspaceId) raise {
  let view = connected_view()
  let ws_id = @app.WorkspaceId("urn:mc:ws:w-00000001")
  let ws = rules_test_workspace(view, ws_id, "main")
  view.send(HashChanged(WorkspaceRoute(id(1), ws_id)))
  view.reply(
    "list_workspaces",
    @app.ProjectWorkspaces::Populated(@app.WorkspaceSet([ws], default_id=ws_id)),
  )
  // Clear initial workspace RPCs unrelated to rule plans.
  view.app.calls.clear()
  view.take_page() |> ignore
  view.send(ActionChosen(SetKnowledgeView(Rules)))
  (view, ws_id)
}

///|
fn sel_of_rule(rule : @app.WirePlannedRule) -> SelectedRule {
  SelectedRule::of_rule(rule).unwrap()
}

///|
test "PolicyKey, RuleName, and GateName smart constructors reject blank and control chars without sentinels" {
  let ok = try! PolicyKey("root:rules/decisions.yaml")
  assert_eq(ok.as_str(), "root:rules/decisions.yaml")
  assert_eq(PolicyKey::of_wire("root:rules/decisions.yaml"), Some(ok))
  assert_eq(PolicyKey::of_wire(""), None)
  assert_eq(PolicyKey::of_wire("   "), None)
  assert_eq(PolicyKey::of_wire("root:\npack"), None)
  let empty_err = try {
    ignore(PolicyKey("   "))
    None
  } catch {
    e => Some(e)
  }
  assert_eq(empty_err, Some(Empty))
  let ctrl_err = try {
    ignore(PolicyKey("root:\npack"))
    None
  } catch {
    e => Some(e)
  }
  assert_true(ctrl_err is Some(ContainsControlChar(_)))

  let r_ok = try! RuleName("decision-needs-owner")
  assert_eq(r_ok.as_str(), "decision-needs-owner")
  assert_eq(RuleName::of_wire("decision-needs-owner"), Some(r_ok))
  assert_eq(RuleName::of_wire("   "), None)
  assert_eq(RuleName::of_wire("bad\trule"), None)
  let r_empty = try {
    ignore(RuleName(""))
    None
  } catch {
    e => Some(e)
  }
  assert_eq(r_empty, Some(Empty))

  let g_ok = try! GateName("Error Findings")
  assert_eq(g_ok.as_str(), "Error Findings")
  assert_eq(GateName::of_wire("Error Findings"), Some(g_ok))
  assert_eq(GateName::of_wire("   "), None)
  assert_eq(GateName::of_wire("gate\n1"), None)
  let g_ctrl = try {
    ignore(GateName("gate\n1"))
    None
  } catch {
    e => Some(e)
  }
  assert_true(g_ctrl is Some(ContainsControlChar(_)))
}

///|
test "chip counts, Marks that are not changes, Refused replacement, and Weighted rules that do not run" {
  let design_src = src("urn:mc:src:design-3f9a12c0")
  let policies : ReadOnlyArray[@app.WirePolicy] = [
    {
      key: "root:rules/decisions.yaml",
      name: "rules/decisions.yaml",
      kind: RulePack,
      layer: PolicyRoot,
      declared_rule_count: 2,
      change_count: None,
      files: None,
      rules_can_have_weight: true,
      replaces_scoring: [],
      in_root_plan: true,
      in_bundle_plans: [design_src],
      file: None,
    },
    {
      key: "root:advisory",
      name: "advisory",
      kind: BuiltInRuleSet,
      layer: PolicyRoot,
      declared_rule_count: 3,
      change_count: None,
      files: None,
      rules_can_have_weight: true,
      replaces_scoring: [],
      in_root_plan: true,
      in_bundle_plans: [design_src],
      file: None,
    },
    {
      key: "root:openspec",
      name: "openspec",
      kind: Profile,
      layer: PolicyRoot,
      declared_rule_count: 1,
      change_count: None,
      files: None,
      rules_can_have_weight: true,
      replaces_scoring: [],
      in_root_plan: true,
      in_bundle_plans: [design_src],
      file: None,
    },
    {
      key: "bundle:design:rules/team-design.yaml",
      name: "rules/team-design.yaml",
      kind: RulePack,
      layer: BundleLayer(label="design"),
      declared_rule_count: 1,
      change_count: None,
      files: None,
      rules_can_have_weight: false,
      replaces_scoring: [],
      in_root_plan: false,
      in_bundle_plans: [design_src],
      file: None,
    },
  ]
  // Scenario: Counts of the chips on `rules/decisions.yaml`
  let r_owner = sample_rule(
    name="decision-needs-owner",
    policy="root:rules/decisions.yaml",
    weight="5",
    overridable=true,
    steps=[
      {
        layer: PolicyRoot,
        changes: [
          {
            change: MarkOverridable,
            source: Setting(file="mission-control.toml", key="kb.overridable"),
            result: Applied,
          },
        ],
      },
    ],
  )
  let r_scen = sample_rule(
    name="requirement-scenario-limit",
    policy="root:rules/decisions.yaml",
    severity=Info,
    weight="0.5",
    steps=[
      {
        layer: PolicyRoot,
        changes: [
          {
            change: SetWeight(weight=dec("0.5")),
            source: Setting(file="mission-control.toml", key="kb.weight"),
            result: Applied,
          },
        ],
      },
    ],
  )
  let root_plan = sample_plan(scope=PolicyRoot, policies~, rules=[
    r_owner, r_scen,
  ])
  let dec_proj = project_rule_list(
    root_plan,
    Policy(try! PolicyKey("root:rules/decisions.yaml")),
    AnyRule,
  )
  assert_eq(dec_proj.counts, {
    all: 2,
    scoring: 2,
    changed: 2,
    with_definition: 0,
    inactive: 0,
  })

  // Scenario: Marks that are not changes (RuleDefinition & Default marks do not count)
  let r_pack_mark = sample_rule(
    name="requirement-scenario-limit",
    policy="root:rules/decisions.yaml",
    weight="0.25",
    overridable=true,
    steps=[
      {
        layer: PolicyRoot,
        changes: [
          {
            change: MarkOverridable,
            source: RuleDefinition(source="rules/decisions.yaml"),
            result: Applied,
          },
        ],
      },
    ],
  )
  let r_default_mark = sample_rule(
    name="concept-missing-title",
    policy="root:advisory",
    overridable=true,
    steps=[
      {
        layer: PolicyRoot,
        changes: [
          {
            change: MarkOverridable,
            source: Default(source="advisory"),
            result: Applied,
          },
        ],
      },
    ],
  )
  let marks_plan = sample_plan(scope=PolicyRoot, policies~, rules=[
    r_pack_mark, r_default_mark,
  ])
  let marks_changed = project_rule_list(marks_plan, AllRules, ChangedRules)
  assert_eq(marks_changed.rows.length(), 0)
  assert_eq(marks_changed.counts.changed, 0)

  // Scenarios: Refused replacement in the chip & Weighted rules that do not run
  let r_link_off = sample_rule(
    name="link-broken",
    policy="root:advisory",
    weight="8",
    state=TurnedOff(by=PolicyRoot),
    steps=[
      {
        layer: PolicyRoot,
        changes: [
          {
            change: SetWeight(weight=dec("8")),
            source: Setting(file="mission-control.toml", key="kb.weight"),
            result: Applied,
          },
          {
            change: TurnOff,
            source: Setting(file="mission-control.toml", key="kb.disable"),
            result: Applied,
          },
        ],
      },
    ],
  )
  let r_owner_replaced = sample_rule(
    name="decision-needs-owner",
    policy="root:rules/decisions.yaml",
    weight="5",
    state=Replaced(by="design-decision-needs-owner"),
    steps=[
      {
        layer: BundleLayer(label="design"),
        changes: [
          {
            change: ReplacedBy(rule="design-decision-needs-owner"),
            source: RuleDefinition(source="rules/team-design.yaml"),
            result: Applied,
          },
        ],
      },
    ],
  )
  let r_shall = sample_rule(
    name="openspec-requirement-no-shall",
    policy="root:openspec",
    severity=Error,
    weight="12",
    steps=[
      {
        layer: BundleLayer(label="design"),
        changes: [
          {
            change: ReplacedBy(rule="design-requirement-wording"),
            source: RuleDefinition(source="rules/team-design.yaml"),
            result: Refused(NotOverridable),
          },
        ],
      },
    ],
  )
  let r_wording = sample_rule(
    name="design-requirement-wording",
    policy="bundle:design:rules/team-design.yaml",
    defined_in=BundleLayer(label="design"),
    weight="0",
    steps=[
      {
        layer: BundleLayer(label="design"),
        changes: [
          {
            change: Replaces(rule="openspec-requirement-no-shall"),
            source: RuleDefinition(source="rules/team-design.yaml"),
            result: Refused(NotOverridable),
          },
        ],
      },
    ],
  )
  let bundle_plan = sample_plan(scope=Bundle(source=design_src), policies~, rules=[
    r_link_off, r_owner_replaced, r_shall, r_wording,
  ])
  let scoring = project_rule_list(bundle_plan, AllRules, ScoringRules)
  assert_eq(scoring.rows.map(r => r.name), ["openspec-requirement-no-shall"])
  let changed = project_rule_list(bundle_plan, AllRules, ChangedRules)
  assert_true(
    changed.rows.iter().any(r => r.name == "openspec-requirement-no-shall"),
  )
  assert_true(
    changed.rows.iter().any(r => r.name == "design-requirement-wording"),
  )
}

///|
test "scope caching, VIEW-11 bundle fallback, refresh, generation ordering, workspace switch, and late non-selected reply" {
  let (view, ws1) = open_live_rules_view()
  // Opening Rules issues exactly one read for PolicyRoot (generation 1).
  assert_eq(view.waiting(), ["app:read_rule_plan"])
  let design_src = src("urn:mc:src:design-3f9a12c0")
  let old_src = src("urn:mc:src:old-11111111")
  let older_src = src("urn:mc:src:older-22222222")
  let bundles : ReadOnlyArray[@app.WireRuleBundle] = [
    {
      source: design_src,
      location: "design",
      label: "design",
      has_layer: true,
    },
    { source: old_src, location: "old", label: "old", has_layer: false, },
    { source: older_src, location: "older", label: "older", has_layer: false, },
  ]
  let p_dec : @app.WirePolicy = {
    key: "root:rules/decisions.yaml",
    name: "rules/decisions.yaml",
    kind: RulePack,
    layer: PolicyRoot,
    declared_rule_count: 1,
    change_count: None,
    files: None,
    rules_can_have_weight: true,
    replaces_scoring: [],
    in_root_plan: true,
    in_bundle_plans: [design_src],
    file: None,
  }
  let p_rev : @app.WirePolicy = {
    key: "root:policies/review.rego",
    name: "policies/review.rego",
    kind: RegoPolicy,
    layer: PolicyRoot,
    declared_rule_count: 1,
    change_count: None,
    files: None,
    rules_can_have_weight: true,
    replaces_scoring: [],
    in_root_plan: true,
    in_bundle_plans: [design_src],
    file: None,
  }
  let p_v02 : @app.WirePolicy = {
    key: "root:okf-v0.2",
    name: "okf-v0.2",
    kind: BuiltInRuleSet,
    layer: PolicyRoot,
    declared_rule_count: 1,
    change_count: None,
    files: None,
    rules_can_have_weight: true,
    replaces_scoring: [],
    in_root_plan: false,
    in_bundle_plans: [old_src, older_src],
    file: None,
  }
  let p_design : @app.WirePolicy = {
    key: "bundle:design:rules/team-design.yaml",
    name: "rules/team-design.yaml",
    kind: RulePack,
    layer: BundleLayer(label="design"),
    declared_rule_count: 2,
    change_count: None,
    files: None,
    rules_can_have_weight: false,
    replaces_scoring: [],
    in_root_plan: false,
    in_bundle_plans: [design_src],
    file: None,
  }
  let r_root_dec = sample_rule(
    name="decision-needs-owner",
    policy=p_dec.key,
    weight="5",
  )
  let r_root_rev = sample_rule(
    name="review-open-question",
    policy=p_rev.key,
    weight="4",
  )
  let r_root_off = sample_rule(
    name="frontmatter-unknown-key",
    policy=p_dec.key,
    state=TurnedOff(by=PolicyRoot),
  )
  let r_design_1 = sample_rule(
    name="design-decision-needs-owner",
    policy=p_design.key,
    defined_in=BundleLayer(label="design"),
  )
  let r_design_2 = sample_rule(
    name="design-diagram-needs-caption",
    policy=p_design.key,
    defined_in=BundleLayer(label="design"),
  )
  let root_plan = sample_plan(
    scope=PolicyRoot,
    policies=[p_dec, p_rev, p_v02, p_design],
    rules=[r_root_dec, r_root_rev, r_root_off],
    bundles~,
  )
  let design_plan = sample_plan(
    scope=Bundle(source=design_src),
    policies=[p_dec, p_rev, p_v02, p_design],
    rules=[r_design_1, r_design_2],
    bundles~,
  )
  view.reply("read_rule_plan", @app.WireRulePlanReply::Plan(root_plan))
  assert_eq(view.model.rule_plans.policy, AllRules)
  assert_eq(view.model.rule_plans.scope, PolicyRoot)

  // Scenario: Filter that hides the selected rule -> selects first visible rule & focuses it.
  view.send(RulesRuleSelected(sel_of_rule(r_root_dec)))
  view.take_page() |> ignore
  view.send(RulesFilterChosen(InactiveRules))
  assert_eq(view.model.rule_plans.selected_rule, Some(sel_of_rule(r_root_off)))
  assert_eq(view.take_page(), [Focus(RulesRuleOption(sel_of_rule(r_root_off)))])
  view.send(RulesFilterChosen(AnyRule))

  // Scenario: Kept tab of the rule detail when selecting a different rule.
  view.send(RulesTabChosen(LayersTab))
  view.send(RulesRuleSelected(sel_of_rule(r_root_rev)))
  assert_eq(view.model.rule_plans.tab, LayersTab)

  // Scenario: Scope that was read before (`rules/team-design.yaml` -> `rules/decisions.yaml` -> `rules/team-design.yaml`).
  view.send(RulesPolicyChosen(Policy(try! PolicyKey(p_design.key))))
  assert_eq(view.model.rule_plans.scope, Bundle(source=design_src))
  assert_eq(view.waiting(), ["app:read_rule_plan"])
  view.reply("read_rule_plan", @app.WireRulePlanReply::Plan(design_plan))
  // Back to root pack (already cached -> 0 calls).
  view.send(RulesPolicyChosen(Policy(try! PolicyKey(p_dec.key))))
  assert_eq(view.model.rule_plans.scope, PolicyRoot)
  assert_eq(view.waiting(), [])
  // Back to design pack (already cached -> 0 calls).
  view.send(RulesPolicyChosen(Policy(try! PolicyKey(p_design.key))))
  assert_eq(view.model.rule_plans.scope, Bundle(source=design_src))
  assert_eq(view.waiting(), [])

  // Scenario: Policy that only the plans of bundles have (`okf-v0.2` -> first bundle `old`).
  view.send(RulesPolicyChosen(Policy(try! PolicyKey(p_v02.key))))
  assert_eq(view.model.rule_plans.scope, Bundle(source=old_src))
  assert_eq(view.waiting(), ["app:read_rule_plan"])
  let old_call = view.take("read_rule_plan")
  assert_true(old_call.request.contains("urn:mc:src:old-11111111"))

  // Scenario: Late reply of a scope that is not selected.
  view.send(RulesPolicyChosen(Policy(try! PolicyKey(p_dec.key))))
  assert_eq(view.model.rule_plans.scope, PolicyRoot)
  view.send(RulesRefreshRequested) // gen 2 on PolicyRoot
  let root_refresh_call = view.take("read_rule_plan")
  // User switches to design pack & selects `design-diagram-needs-caption`.
  view.send(RulesPolicyChosen(Policy(try! PolicyKey(p_design.key))))
  let cap_sel = sel_of_rule(r_design_2)
  view.send(RulesRuleSelected(cap_sel))
  view.take_page() |> ignore
  // Now the PolicyRoot refresh reply arrives late!
  let updated_root = sample_plan(
    scope=PolicyRoot,
    policies=[p_dec, p_rev, p_v02, p_design],
    rules=[r_root_dec],
    bundles~,
  )
  (root_refresh_call.success)(
    @app.WireRulePlanReply::Plan(updated_root).to_json().stringify(),
  )
  // PolicyRoot cache updated, but design selection & focus untouched!
  assert_eq(
    view.model.rule_plan_load(ws1, PolicyRoot),
    Some(RulePlanReady(updated_root)),
  )
  assert_eq(view.model.rule_plans.scope, Bundle(source=design_src))
  assert_eq(view.model.rule_plans.selected_rule, Some(cap_sel))
  assert_eq(view.take_page(), [])

  // Scenario: Reply without the focused rule -> selects first rule & focuses it.
  view.send(RulesRefreshRequested)
  let design_refresh = view.take("read_rule_plan")
  let design_without_cap = sample_plan(
    scope=Bundle(source=design_src),
    policies=[p_dec, p_rev, p_v02, p_design],
    rules=[r_design_1],
    bundles~,
  )
  view.take_page() |> ignore
  (design_refresh.success)(
    @app.WireRulePlanReply::Plan(design_without_cap).to_json().stringify(),
  )
  assert_eq(view.model.rule_plans.selected_rule, Some(sel_of_rule(r_design_1)))
  assert_eq(view.take_page(), [Focus(RulesRuleOption(sel_of_rule(r_design_1)))])

  // Scenario: Policy added before selection keeps selection by key; Policy removed falls back to AllRules.
  view.send(RulesPolicyChosen(Policy(try! PolicyKey(p_rev.key))))
  assert_eq(view.model.rule_plans.scope, PolicyRoot)
  let p_extra : @app.WirePolicy = {
    key: "root:rules/extra.yaml",
    name: "rules/extra.yaml",
    kind: RulePack,
    layer: PolicyRoot,
    declared_rule_count: 0,
    change_count: None,
    files: None,
    rules_can_have_weight: true,
    replaces_scoring: [],
    in_root_plan: true,
    in_bundle_plans: [],
    file: None,
  }
  view.send(RulesRefreshRequested)
  view.reply(
    "read_rule_plan",
    @app.WireRulePlanReply::Plan(
      sample_plan(
        scope=PolicyRoot,
        policies=[p_extra, p_dec, p_rev, p_v02, p_design],
        rules=[r_root_rev],
        bundles~,
      ),
    ),
  )
  assert_eq(view.model.rule_plans.policy, Policy(try! PolicyKey(p_rev.key)))
  // Now remove `policies/review.rego`.
  view.send(RulesRefreshRequested)
  view.take_page() |> ignore
  view.reply(
    "read_rule_plan",
    @app.WireRulePlanReply::Plan(
      sample_plan(
        scope=PolicyRoot,
        policies=[p_extra, p_dec, p_v02, p_design],
        rules=[r_root_dec],
        bundles~,
      ),
    ),
  )
  assert_eq(view.model.rule_plans.policy, AllRules)

  // Scenario: Replies in reverse order (two Refresh calls; second arrives before first).
  view.send(RulesRefreshRequested)
  let first_call = view.take("read_rule_plan")
  view.send(RulesRefreshRequested)
  let second_call = view.take("read_rule_plan")
  let plan_second = sample_plan(
    scope=PolicyRoot,
    policies=[p_dec],
    rules=[r_root_dec],
    bundles~,
  )
  let plan_first = sample_plan(
    scope=PolicyRoot,
    policies=[p_dec],
    rules=[],
    bundles~,
  )
  (second_call.success)(
    @app.WireRulePlanReply::Plan(plan_second).to_json().stringify(),
  )
  (first_call.success)(
    @app.WireRulePlanReply::Plan(plan_first).to_json().stringify(),
  )
  assert_eq(
    view.model.rule_plan_load(ws1, PolicyRoot),
    Some(RulePlanReady(plan_second)),
  )

  // Scenario: Reply that the UI cannot decode -> Undecodable + notice naming `read_rule_plan`.
  view.send(RulesRefreshRequested)
  let bad_call = view.take("read_rule_plan")
  (bad_call.success)("{\"Plan\":{\"not\":\"valid\"}}")
  assert_eq(
    view.model.rule_plan_load(ws1, PolicyRoot),
    Some(RulePlanUndecodable),
  )
  guard view.model.notice is Some(notice) else {
    fail("expected decode failure notice")
  }
  assert_true(notice.contains("read_rule_plan"))
  assert_true(lower_case(notice).contains("load the page again"))

  // Scenario: Reply after a change of workspace -> old workspace reply dropped.
  view.send(RulesRefreshRequested)
  let main_call = view.take("read_rule_plan")
  let ws2 = @app.WorkspaceId("urn:mc:ws:w-00000002")
  let ws1_val = rules_test_workspace(view, ws1, "main")
  let ws2_val = rules_test_workspace(view, ws2, "review")
  view.send(
    WorkspacesListed(
      id(1),
      Populated(@app.WorkspaceSet([ws1_val, ws2_val], default_id=ws1)),
    ),
  )
  view.send(ActionChosen(OpenWorkspace(project(1, "/code/research"), ws2_val)))
  // Old workspace loads dropped!
  assert_eq(view.model.rule_plan_load(ws1, PolicyRoot), None)
  (main_call.success)(
    @app.WireRulePlanReply::Plan(plan_second).to_json().stringify(),
  )
  assert_eq(view.model.rule_plan_load(ws1, PolicyRoot), None)
}

///|
test "Knowledge views in the palette: Open Rules from palette and no open project" {
  // Scenario: No open project -> palette has no Knowledge view actions.
  let empty = TestView()
  empty.send(ConnectionChanged(Connected))
  empty.send(ProjectsListed([]))
  empty.send(PaletteOpened)
  assert_false(
    empty.model.results("").iter().any(a => a is SetKnowledgeView(_)),
  )

  // Scenario: Open Rules from the palette while in Plan.
  let view = connected_view()
  view.send(HashChanged(ProjectRoute(id(1))))
  assert_eq(view.model.perspective, Plan)
  let nav_titles = view.model.results("Navigation:").map(Action::display_title)
  assert_true(nav_titles.contains("Navigation: Open Data Dictionary"))
  assert_true(nav_titles.contains("Navigation: Open Knowledge Base"))
  assert_true(nav_titles.contains("Navigation: Open Rules"))
  view.send(PaletteOpened)
  view.send(PaletteTyped("rules"))
  assert_eq(view.selected(), Some(KnowledgeViewId(Rules)))
  view.enter()
  assert_eq(view.model.dialog, NoDialog)
  assert_eq(view.model.perspective, Knowledge)
  assert_eq(view.model.knowledge_view, Rules)
  // Navigation history recorded so Back returns to Plan.
  view.send(ActionChosen(NavigateBack))
  assert_eq(view.model.perspective, Plan)
}

///|
test "pure keyboard handlers for policy list, rule list, gate list, and detail tabs" {
  let k1 = try! PolicyKey("root:a")
  let k2 = try! PolicyKey("root:b")
  let p_opts : ReadOnlyArray[PolicyChoice] = [AllRules, Policy(k1), Policy(k2)]
  assert_true(
    rules_policy_key_msg(
      key="ArrowDown",
      composing=false,
      ctrl=false,
      alt=false,
      meta=false,
      shift=false,
      p_opts,
      AllRules,
    )
    is Some(RulesPolicyKeyMoved(c)) &&
    c == Policy(k1),
  )
  assert_true(
    rules_policy_key_msg(
      key="End",
      composing=false,
      ctrl=false,
      alt=false,
      meta=false,
      shift=false,
      p_opts,
      AllRules,
    )
    is Some(RulesPolicyKeyMoved(c)) &&
    c == Policy(k2),
  )
  assert_true(
    rules_policy_key_msg(
      key="Home",
      composing=false,
      ctrl=false,
      alt=false,
      meta=false,
      shift=false,
      p_opts,
      Policy(k2),
    )
    is Some(RulesPolicyKeyMoved(AllRules)),
  )
  assert_true(
    rules_policy_key_msg(
      key="ArrowDown",
      composing=true,
      ctrl=false,
      alt=false,
      meta=false,
      shift=false,
      p_opts,
      AllRules,
    )
    is None,
  )

  let r1 = SelectedRule(policy=k1, name=try! RuleName("decision-needs-owner"))
  let r2 = SelectedRule(
    policy=k1,
    name=try! RuleName("requirement-scenario-limit"),
  )
  let r_opts : ReadOnlyArray[SelectedRule] = [r1, r2]
  assert_true(
    rules_rule_key_msg(
      key="ArrowDown",
      composing=false,
      ctrl=false,
      alt=false,
      meta=false,
      shift=false,
      r_opts,
      Some(r1),
    )
    is Some(RulesRuleKeyMoved(sel)) &&
    sel == r2,
  )
  assert_true(
    rules_rule_key_msg(
      key="Enter",
      composing=false,
      ctrl=false,
      alt=false,
      meta=false,
      shift=false,
      r_opts,
      Some(r1),
    )
    is Some(RulesDetailFocused),
  )

  let g1 = try! GateName("Error Findings")
  let g2 = try! GateName("Score Threshold")
  let g_opts : ReadOnlyArray[GateName] = [g1, g2]
  assert_true(
    rules_gate_key_msg(
      key="ArrowDown",
      composing=false,
      ctrl=false,
      alt=false,
      meta=false,
      shift=false,
      g_opts,
      Some(g1),
    )
    is Some(RulesGateKeyMoved(gn)) &&
    gn == g2,
  )

  assert_true(
    rules_tab_key_msg(
      key="ArrowRight",
      composing=false,
      ctrl=false,
      alt=false,
      meta=false,
      shift=false,
      RuleTab,
    )
    is Some(RulesTabKeyMoved(LayersTab)),
  )
  assert_true(
    rules_tab_key_msg(
      key="ArrowLeft",
      composing=false,
      ctrl=false,
      alt=false,
      meta=false,
      shift=false,
      RuleTab,
    )
    is Some(RulesTabKeyMoved(FindingsTab)),
  )
  assert_true(
    rules_tab_key_msg(
      key="End",
      composing=false,
      ctrl=false,
      alt=false,
      meta=false,
      shift=false,
      RuleTab,
    )
    is Some(RulesTabKeyMoved(FindingsTab)),
  )

  // Enter on a rule emits Focus(RulesDetailHeading); tab move emits Focus(RulesDetailTab(_)).
  let (view, _) = open_live_rules_view()
  view.take_page() |> ignore
  view.send(RulesDetailFocused)
  assert_eq(view.take_page(), [Focus(RulesDetailHeading)])
  view.send(RulesTabKeyMoved(LayersTab))
  assert_eq(view.model.rule_plans.tab, LayersTab)
  assert_eq(view.take_page(), [Focus(RulesDetailTab(LayersTab))])
}

///|
test "selecting okf-v0.2 while current scope is Bundle(older) switches to first bundle Bundle(old)" {
  let (view, _) = open_live_rules_view()
  let old_src = src("urn:mc:src:old-11111111")
  let older_src = src("urn:mc:src:older-22222222")
  let bundles : ReadOnlyArray[@app.WireRuleBundle] = [
    { source: old_src, location: "old", label: "old", has_layer: false, },
    { source: older_src, location: "older", label: "older", has_layer: false, },
  ]
  // Note: `in_bundle_plans` intentionally lists `older_src` before `old_src` to
  // verify `plan.bundles` order governs the first matching bundle.
  let p_v02 : @app.WirePolicy = {
    key: "root:okf-v0.2",
    name: "okf-v0.2",
    kind: BuiltInRuleSet,
    layer: PolicyRoot,
    declared_rule_count: 1,
    change_count: None,
    files: None,
    rules_can_have_weight: true,
    replaces_scoring: [],
    in_root_plan: false,
    in_bundle_plans: [older_src, old_src],
    file: None,
  }
  let root_plan = sample_plan(
    scope=PolicyRoot,
    policies=[p_v02],
    rules=[],
    bundles~,
  )
  let older_plan = sample_plan(
    scope=Bundle(source=older_src),
    policies=[p_v02],
    rules=[],
    bundles~,
  )
  view.reply("read_rule_plan", @app.WireRulePlanReply::Plan(root_plan))
  // Switch to `Bundle(older)` while on `AllRules`.
  view.send(RulesScopeChosen(Bundle(source=older_src)))
  view.reply("read_rule_plan", @app.WireRulePlanReply::Plan(older_plan))
  assert_eq(view.model.rule_plans.scope, Bundle(source=older_src))
  assert_eq(view.model.rule_plans.policy, AllRules)

  // Selecting `okf-v0.2` must switch to `Bundle(old)` (first bundle in `plan.bundles`).
  let v02_key = try! PolicyKey("root:okf-v0.2")
  view.send(RulesPolicyChosen(Policy(v02_key)))
  assert_eq(view.model.rule_plans.scope, Bundle(source=old_src))
  assert_eq(view.model.rule_plans.policy, Policy(v02_key))

  // While already on `okf-v0.2`, switching scope via the header scope picker to
  // `Bundle(older)` and re-clicking `okf-v0.2` is a no-op that preserves `Bundle(older)`.
  view.send(RulesScopeChosen(Bundle(source=older_src)))
  assert_eq(view.model.rule_plans.scope, Bundle(source=older_src))
  view.send(RulesPolicyChosen(Policy(v02_key)))
  assert_eq(view.model.rule_plans.scope, Bundle(source=older_src))
}

///|
test "PolicyListFocus does not move focus to rule list or heading when reply drops selected rule" {
  let (view, _) = open_live_rules_view()
  let p_dec : @app.WirePolicy = {
    key: "root:rules/decisions.yaml",
    name: "rules/decisions.yaml",
    kind: RulePack,
    layer: PolicyRoot,
    declared_rule_count: 2,
    change_count: None,
    files: None,
    rules_can_have_weight: true,
    replaces_scoring: [],
    in_root_plan: true,
    in_bundle_plans: [],
    file: None,
  }
  let r1 = sample_rule(name="rule-a", policy=p_dec.key)
  let r2 = sample_rule(name="rule-b", policy=p_dec.key)
  let plan1 = sample_plan(scope=PolicyRoot, policies=[p_dec], rules=[r1, r2])
  view.reply("read_rule_plan", @app.WireRulePlanReply::Plan(plan1))

  let dec_key = try! PolicyKey(p_dec.key)
  view.send(RulesPolicyChosen(Policy(dec_key)))
  view.send(RulesRuleSelected(sel_of_rule(r2)))
  view.send(RulesListFocused(PolicyListFocus))
  view.take_page() |> ignore

  // Refresh with a plan that keeps `p_dec` but drops its selected rule `r2`.
  view.send(RulesRefreshRequested)
  let plan2 = sample_plan(scope=PolicyRoot, policies=[p_dec], rules=[r1])
  view.reply("read_rule_plan", @app.WireRulePlanReply::Plan(plan2))
  assert_eq(view.model.rule_plans.policy, Policy(dec_key))
  assert_eq(view.model.rule_plans.selected_rule, Some(sel_of_rule(r1)))
  assert_eq(view.take_page(), [])

  // Refresh again dropping all rules of `p_dec` (still keeping `p_dec`): still no focus steal.
  view.send(RulesRefreshRequested)
  let plan3 = sample_plan(scope=PolicyRoot, policies=[p_dec], rules=[])
  view.reply("read_rule_plan", @app.WireRulePlanReply::Plan(plan3))
  assert_eq(view.model.rule_plans.selected_rule, None)
  assert_eq(view.take_page(), [])

  // Refresh dropping `p_dec` itself under PolicyListFocus: moves focus to `AllRules` option.
  view.send(RulesRefreshRequested)
  let plan4 = sample_plan(scope=PolicyRoot, policies=[], rules=[])
  view.reply("read_rule_plan", @app.WireRulePlanReply::Plan(plan4))
  assert_eq(view.model.rule_plans.policy, AllRules)
  assert_eq(view.take_page(), [Focus(RulesPolicyOption(AllRules))])
}

///|
test "RulePlanReady clears stale rule_plan_decode_notice after decode failure recovery" {
  let (view, ws_id) = open_live_rules_view()
  let bad_call = view.take("read_rule_plan")
  (bad_call.success)("{\"Plan\":{\"not\":\"valid\"}}")
  assert_eq(
    view.model.rule_plan_load(ws_id, PolicyRoot),
    Some(RulePlanUndecodable),
  )
  assert_eq(view.model.notice, Some(rule_plan_decode_notice()))

  // Recover via Refresh + valid Plan reply -> notice cleared to None.
  view.send(RulesRefreshRequested)
  let good_plan = sample_plan(scope=PolicyRoot, policies=[], rules=[])
  view.reply("read_rule_plan", @app.WireRulePlanReply::Plan(good_plan))
  assert_eq(
    view.model.rule_plan_load(ws_id, PolicyRoot),
    Some(RulePlanReady(good_plan)),
  )
  assert_eq(view.model.notice, None)
}

///|
test "workspace switch A -> B -> A preserves rule plan generations and ignores delayed reply from first visit" {
  let view = connected_view()
  let ws_a_id = @app.WorkspaceId("urn:mc:ws:w-00000001")
  let ws_b_id = @app.WorkspaceId("urn:mc:ws:w-00000002")
  let ws_a = rules_test_workspace(view, ws_a_id, "main")
  let ws_b = rules_test_workspace(view, ws_b_id, "feature")
  view.send(HashChanged(WorkspaceRoute(id(1), ws_a_id)))
  view.reply(
    "list_workspaces",
    @app.ProjectWorkspaces::Populated(
      @app.WorkspaceSet([ws_a, ws_b], default_id=ws_a_id),
    ),
  )
  view.app.calls.clear()
  view.take_page() |> ignore

  // Visit Rules in workspace A; leave its first read_rule_plan request pending.
  view.send(ActionChosen(SetKnowledgeView(Rules)))
  let call_a1 = view.take("read_rule_plan")

  // Switch to workspace B while A's request is still in flight.
  view.send(HashChanged(WorkspaceRoute(id(1), ws_b_id)))
  let _call_b1 = view.take("read_rule_plan")
  view.app.calls.clear()

  // Switch back to workspace A; A must receive a strictly newer generation.
  view.send(HashChanged(WorkspaceRoute(id(1), ws_a_id)))
  let call_a2 = view.take("read_rule_plan")

  let p_stale : @app.WirePolicy = {
    key: "root:rules/stale.yaml",
    name: "rules/stale.yaml",
    kind: RulePack,
    layer: PolicyRoot,
    declared_rule_count: 1,
    change_count: None,
    files: None,
    rules_can_have_weight: true,
    replaces_scoring: [],
    in_root_plan: true,
    in_bundle_plans: [],
    file: None,
  }
  let p_fresh : @app.WirePolicy = {
    key: "root:rules/fresh.yaml",
    name: "rules/fresh.yaml",
    kind: RulePack,
    layer: PolicyRoot,
    declared_rule_count: 1,
    change_count: None,
    files: None,
    rules_can_have_weight: true,
    replaces_scoring: [],
    in_root_plan: true,
    in_bundle_plans: [],
    file: None,
  }
  let stale_plan = sample_plan(scope=PolicyRoot, policies=[p_stale], rules=[
    sample_rule(name="stale-rule", policy=p_stale.key),
  ])
  let fresh_plan = sample_plan(scope=PolicyRoot, policies=[p_fresh], rules=[
    sample_rule(name="fresh-rule", policy=p_fresh.key),
  ])

  // Deliver the newer reply first, then the original delayed reply last.
  (call_a2.success)(
    @app.WireRulePlanReply::Plan(fresh_plan).to_json().stringify(),
  )
  assert_eq(
    view.model.rule_plan_load(ws_a_id, PolicyRoot),
    Some(RulePlanReady(fresh_plan)),
  )

  (call_a1.success)(
    @app.WireRulePlanReply::Plan(stale_plan).to_json().stringify(),
  )
  assert_eq(
    view.model.rule_plan_load(ws_a_id, PolicyRoot),
    Some(RulePlanReady(fresh_plan)),
  )

  // Delayed failure from the original visit is also ignored.
  (call_a1.failure)("stale network timeout")
  assert_eq(
    view.model.rule_plan_load(ws_a_id, PolicyRoot),
    Some(RulePlanReady(fresh_plan)),
  )
}

///|
test "With definition filter chip, on-demand Definition tab fetch, cache reuse, and Problems rule pill" {
  let (view, ws_id) = open_live_rules_view()
  let _ = view.take("read_rule_plan")

  let p_pack : @app.WirePolicy = {
    key: "root:pack:rules/decisions.yaml",
    name: "rules/decisions.yaml",
    kind: RulePack,
    layer: PolicyRoot,
    declared_rule_count: 1,
    change_count: None,
    files: None,
    rules_can_have_weight: true,
    replaces_scoring: [],
    in_root_plan: true,
    in_bundle_plans: [],
    file: None,
  }
  let p_builtin : @app.WirePolicy = {
    key: "root:profile:openspec",
    name: "openspec",
    kind: Profile,
    layer: PolicyRoot,
    declared_rule_count: 1,
    change_count: None,
    files: None,
    rules_can_have_weight: true,
    replaces_scoring: [],
    in_root_plan: true,
    in_bundle_plans: [],
    file: None,
  }
  let p_gates : @app.WirePolicy = {
    key: "root:gates",
    name: "mc.gates",
    kind: GatePolicy,
    layer: PolicyRoot,
    declared_rule_count: 0,
    change_count: None,
    files: None,
    rules_can_have_weight: false,
    replaces_scoring: [],
    in_root_plan: true,
    in_bundle_plans: [],
    file: None,
  }
  let r_builtin = sample_rule(
    name="openspec-requirement-not-ears",
    policy=p_builtin.key,
  )
  let r_pack = sample_rule(
    name="decision-needs-owner",
    policy=p_pack.key,
    definition_kind=Some(YamlRulePack),
  )
  let plan = sample_plan(
    scope=PolicyRoot,
    policies=[p_builtin, p_pack, p_gates],
    rules=[r_builtin, r_pack],
  )
  view.send(
    RulePlanRead(
      ws_id,
      @app.WireRuleScope::PolicyRoot,
      1,
      @app.WireRulePlanReply::Plan(plan),
    ),
  )

  // WithDefinitionRules chip isolates only rules with declarative definitions.
  let proj = project_rule_list(plan, AllRules, WithDefinitionRules)
  assert_eq(proj.counts.all, 2)
  assert_eq(proj.counts.with_definition, 1)
  assert_eq(proj.rows.length(), 1)
  assert_eq(proj.rows[0].name, "decision-needs-owner")

  // Keyboard tab traversal visits DefinitionTab when has_definition=true and skips it when false.
  assert_eq(
    RuleTab::RuleTab.move_tab("ArrowRight", has_definition=true),
    Some(DefinitionTab),
  )
  assert_eq(
    RuleTab::DefinitionTab.move_tab("ArrowRight", has_definition=true),
    Some(LayersTab),
  )
  assert_eq(
    RuleTab::RuleTab.move_tab("ArrowRight", has_definition=false),
    Some(LayersTab),
  )

  // Filtering to WithDefinitionRules selects `decision-needs-owner` and does NOT fetch until DefinitionTab opens.
  view.send(RulesFilterChosen(WithDefinitionRules))
  assert_false(view.waiting().contains("app:read_rule_definition"))

  // Opening DefinitionTab triggers one on-demand `read_rule_definition` call.
  view.send(RulesTabChosen(DefinitionTab))
  assert_true(view.waiting().contains("app:read_rule_definition"))
  let def_call = view.take("read_rule_definition")
  let rule_target = try! @app.WireRuleDefinitionTarget::rule(
    policy=p_pack.key,
    name="decision-needs-owner",
  )
  let reply : @app.WireRuleDefinitionReply = Source(
    kind=YamlRulePack,
    language=Yaml,
    source="  - name: decision-needs-owner\n    severity: warn",
    path=Some("rules/decisions.yaml"),
    span=Some(try! @app.WireLineSpan(start_line=3, end_line=4)),
    digest=Some("fnv1a64:0123456789abcdef"),
    note=None,
  )
  (def_call.success)(reply.to_json().stringify())
  assert_eq(
    view.model.active_rule_definition_load(rule_target),
    Some(RuleDefinitionReady(reply)),
  )

  // Leaving and returning to DefinitionTab serves from cache without a second RPC.
  view.send(RulesTabChosen(RuleTab))
  view.send(RulesTabChosen(DefinitionTab))
  assert_false(view.waiting().contains("app:read_rule_definition"))

  // Refresh invalidates cached definitions so they re-fetch once the refreshed plan arrives.
  view.send(RulesRefreshRequested)
  let _ = view.take("read_rule_plan")
  assert_eq(view.model.active_rule_definition_load(rule_target), None)
  view.send(
    RulePlanRead(
      ws_id,
      @app.WireRuleScope::PolicyRoot,
      2,
      @app.WireRulePlanReply::Plan(plan),
    ),
  )
  assert_true(view.waiting().contains("app:read_rule_definition"))
  let _ = view.take("read_rule_definition")

  // Switching to Gates and opening GateDefinitionTab fetches `Gate(name="Error Findings")`.
  view.send(RulesPolicyChosen(Policy(try! PolicyKey(p_gates.key))))
  view.send(RulesGateTabChosen(GateDefinitionTab))
  assert_true(view.waiting().contains("app:read_rule_definition"))
  let gate_call = view.take("read_rule_definition")
  assert_true(gate_call.request.contains("Error Findings"))

  // Clicking a rule pill from Problems (`ProblemRuleOpened`) switches back to AllRules and selects the rule.
  view.send(ActionChosen(SetPerspective(Review)))
  view.send(
    ProblemRuleOpened(
      try! RuleName("decision-needs-owner"),
      Document(path="kb/decisions/0001.md"),
    ),
  )
  assert_eq(view.model.perspective, Knowledge)
  assert_eq(view.model.knowledge_view, Rules)
  assert_eq(
    view.model.rule_plans.selected_rule,
    Some(
      SelectedRule(
        policy=try! PolicyKey(p_pack.key),
        name=try! RuleName("decision-needs-owner"),
      ),
    ),
  )

  // Clicking a bundle-layer rule pill from Problems switches to that bundle scope and selects the rule.
  let design_sid = src("urn:mc:src:design-3f9a12c0")
  let bundle_pack_key = "bundle:urn:mc:src:design-3f9a12c0:pack:rules/team.yaml"
  let p_bundle_pack : @app.WirePolicy = {
    key: bundle_pack_key,
    name: "rules/team.yaml",
    kind: RulePack,
    layer: BundleLayer(label="design"),
    declared_rule_count: 1,
    change_count: None,
    files: None,
    rules_can_have_weight: false,
    replaces_scoring: [],
    in_root_plan: false,
    in_bundle_plans: [design_sid],
    file: None,
  }
  let root_with_bundle = sample_plan(
    scope=PolicyRoot,
    policies=[p_builtin, p_pack, p_bundle_pack, p_gates],
    rules=[r_builtin, r_pack],
    bundles=[
      {
        source: design_sid,
        location: "design",
        label: "design",
        has_layer: true,
      },
    ],
  )
  let r_bundle = sample_rule(
    name="design-needs-context",
    policy=bundle_pack_key,
    defined_in=BundleLayer(label="design"),
    definition_kind=Some(YamlRulePack),
  )
  let design_plan = sample_plan(
    scope=Bundle(source=design_sid),
    policies=[p_builtin, p_pack, p_bundle_pack, p_gates],
    rules=[r_builtin, r_pack, r_bundle],
    bundles=[
      {
        source: design_sid,
        location: "design",
        label: "design",
        has_layer: true,
      },
    ],
  )
  view.send(RulesRefreshRequested)
  let _ = view.take("read_rule_plan")
  view.send(
    RulePlanRead(
      ws_id,
      @app.WireRuleScope::PolicyRoot,
      3,
      @app.WireRulePlanReply::Plan(root_with_bundle),
    ),
  )
  let _ = view.take("read_rule_definition")
  view.send(ActionChosen(SetPerspective(Review)))
  view.send(
    ProblemRuleOpened(
      try! RuleName("design-needs-context"),
      Document(path="design/guide.md"),
    ),
  )
  assert_eq(view.model.rule_plans.scope, Bundle(source=design_sid))
  let _ = view.take("read_rule_plan")
  view.send(
    RulePlanRead(
      ws_id,
      Bundle(source=design_sid),
      1,
      @app.WireRulePlanReply::Plan(design_plan),
    ),
  )
  assert_eq(
    view.model.rule_plans.selected_rule,
    Some(
      SelectedRule(
        policy=try! PolicyKey(bundle_pack_key),
        name=try! RuleName("design-needs-context"),
      ),
    ),
  )
}

///|
test "workspace reset and config save invalidate cached rule definitions and refetch" {
  let (view, ws_id) = open_live_rules_view()
  let _ = view.take("read_rule_plan")
  let p_pack : @app.WirePolicy = {
    key: "root:pack:rules/decisions.yaml",
    name: "rules/decisions.yaml",
    kind: RulePack,
    layer: PolicyRoot,
    declared_rule_count: 1,
    change_count: None,
    files: None,
    rules_can_have_weight: true,
    replaces_scoring: [],
    in_root_plan: true,
    in_bundle_plans: [],
    file: None,
  }
  let r_pack = sample_rule(
    name="decision-needs-owner",
    policy=p_pack.key,
    definition_kind=Some(YamlRulePack),
  )
  let plan = sample_plan(scope=PolicyRoot, policies=[p_pack], rules=[r_pack])
  view.send(
    RulePlanRead(
      ws_id,
      @app.WireRuleScope::PolicyRoot,
      1,
      @app.WireRulePlanReply::Plan(plan),
    ),
  )
  view.send(RulesTabChosen(DefinitionTab))
  let target = try! @app.WireRuleDefinitionTarget::rule(
    policy=p_pack.key,
    name=r_pack.name,
  )
  let _ = view.take("read_rule_definition")
  let v1_reply = @app.WireRuleDefinitionReply::Source(
    kind=YamlRulePack,
    language=Yaml,
    source="- name: decision-needs-owner\n  severity: error",
    path=Some("rules/decisions.yaml"),
    span=Some(try! @app.WireLineSpan(start_line=1, end_line=2)),
    digest=Some("fnv1a64:0000000000000001"),
    note=None,
  )
  view.send(RuleDefinitionRead(ws_id, target, 1, v1_reply))
  assert_eq(
    view.model.rule_plans.definition_load_of({ workspace: ws_id, target, }),
    Some(RuleDefinitionReady(v1_reply)),
  )

  // Workspace reset clears cached rule plans & definitions and triggers fresh fetches.
  view.app.calls.clear()
  let reset_mutation : @app.WorkspaceMutation = {
    project: id(1),
    action: "reset",
    workspace: Some(ws_id),
    detail: "Workspace reset.",
    workspaces: @app.ProjectWorkspaces::Populated(
      @app.WorkspaceSet(
        [rules_test_workspace(view, ws_id, "main")],
        default_id=ws_id,
      ),
    ),
  }
  view.send(WorkspaceMutated(1, reset_mutation))
  assert_eq(
    view.model.rule_plans.definition_load_of({ workspace: ws_id, target, }),
    None,
  )
  view.reply("read_rule_plan", @app.WireRulePlanReply::Plan(plan))
  assert_eq(
    view.model.rule_plans.definition_load_of({ workspace: ws_id, target, }),
    Some(RuleDefinitionLoading),
  )
  view.reply("read_rule_definition", v1_reply)
  assert_eq(
    view.model.rule_plans.definition_load_of({ workspace: ws_id, target, }),
    Some(RuleDefinitionReady(v1_reply)),
  )

  // Saving workspace config also invalidates cached rule plans & definitions.
  view.app.calls.clear()
  let cfg_files : @app.WorkspaceConfigFiles = {
    entries: [],
    effective_ui: {
      nav_panel: RightSecondary,
      panels: {
        navigation: Secondary,
        inspector: Secondary,
        project: Secondary,
      },
      dictionary: @app.DictionaryDisplayConfig::default(),
      source_kind: ProjectFile,
      source_origin: None,
      dictionary_source_kind: Default,
      dictionary_source_origin: None,
      scopes: [],
      problems: [],
    },
  }
  view.send(
    ConfigFileSaved(
      view.model.active_workspace_ref(),
      Project,
      "[kb]\n",
      cfg_files,
    ),
  )
  assert_eq(
    view.model.rule_plans.definition_load_of({ workspace: ws_id, target, }),
    None,
  )
  view.reply("read_rule_plan", @app.WireRulePlanReply::Plan(plan))
  assert_eq(
    view.model.rule_plans.definition_load_of({ workspace: ws_id, target, }),
    Some(RuleDefinitionLoading),
  )
  let _ = view.take("read_rule_definition")
}

///|
test "stale RuleDefinitionRead replies are ignored across reconnect and A->B->A workspace switch" {
  let view = connected_view()
  let ws_a_id = @app.WorkspaceId("urn:mc:ws:w-00000001")
  let ws_b_id = @app.WorkspaceId("urn:mc:ws:w-00000002")
  let ws_a = rules_test_workspace(view, ws_a_id, "main")
  let ws_b = rules_test_workspace(view, ws_b_id, "review")
  view.send(HashChanged(WorkspaceRoute(id(1), ws_a_id)))
  view.reply(
    "list_workspaces",
    @app.ProjectWorkspaces::Populated(
      @app.WorkspaceSet([ws_a, ws_b], default_id=ws_a_id),
    ),
  )
  view.app.calls.clear()
  view.take_page() |> ignore
  view.send(ActionChosen(SetKnowledgeView(Rules)))
  let _ = view.take("read_rule_plan")

  let p_pack : @app.WirePolicy = {
    key: "root:pack:rules/decisions.yaml",
    name: "rules/decisions.yaml",
    kind: RulePack,
    layer: PolicyRoot,
    declared_rule_count: 1,
    change_count: None,
    files: None,
    rules_can_have_weight: true,
    replaces_scoring: [],
    in_root_plan: true,
    in_bundle_plans: [],
    file: None,
  }
  let r_pack = sample_rule(
    name="decision-needs-owner",
    policy=p_pack.key,
    definition_kind=Some(YamlRulePack),
  )
  let plan = sample_plan(scope=PolicyRoot, policies=[p_pack], rules=[r_pack])
  view.send(
    RulePlanRead(
      ws_a_id,
      @app.WireRuleScope::PolicyRoot,
      1,
      @app.WireRulePlanReply::Plan(plan),
    ),
  )
  let target = try! @app.WireRuleDefinitionTarget::rule(
    policy=p_pack.key,
    name=r_pack.name,
  )
  let stale_reply = @app.WireRuleDefinitionReply::Source(
    kind=YamlRulePack,
    language=Yaml,
    source="- name: stale",
    path=Some("rules/decisions.yaml"),
    span=Some(try! @app.WireLineSpan(start_line=1, end_line=1)),
    digest=None,
    note=None,
  )

  // Case 1: Reconnect race — drop connection while gen=1 is in flight.
  view.send(RulesTabChosen(DefinitionTab))
  let def_call_1 = view.take("read_rule_definition")
  view.send(ConnectionChanged(Reconnecting))
  // Late reply from before disconnect must be ignored and must not poison cache.
  (def_call_1.success)(stale_reply.to_json().stringify())
  assert_eq(
    view.model.rule_plans.definition_load_of({ workspace: ws_a_id, target, }),
    None,
  )
  // Reconnect triggers a fresh read with bumped generation (2).
  view.app.calls.clear()
  view.send(ConnectionChanged(Connected))
  let _ = view.take("read_rule_definition")
  // Even after reconnecting, a delayed gen=1 reply is still rejected.
  (def_call_1.success)(stale_reply.to_json().stringify())
  assert_eq(
    view.model.rule_plans.definition_load_of({ workspace: ws_a_id, target, }),
    Some(RuleDefinitionLoading),
  )

  // Case 2: A -> B -> A workspace switch race while gen=2 is in flight.
  view.send(HashChanged(WorkspaceRoute(id(1), ws_b_id)))
  let _ = view.take("read_rule_plan")
  view.app.calls.clear()
  view.send(HashChanged(WorkspaceRoute(id(1), ws_a_id)))
  let _ = view.take("read_rule_plan")
  // Now back on workspace A, on RuleTab (no Definition RPC yet).
  // Deliver delayed gen=2 reply from visit 1: must be dropped!
  view.send(RuleDefinitionRead(ws_a_id, target, 2, stale_reply))
  assert_eq(
    view.model.rule_plans.definition_load_of({ workspace: ws_a_id, target, }),
    None,
  )
}

///|
test "ProblemRuleOpened switches between bundles defining a rule with the same name" {
  let (view, _ws_id) = open_live_rules_view()
  let _ = view.take("read_rule_plan")

  let design_sid = src("urn:mc:src:design-3f9a12c0")
  let ops_sid = src("urn:mc:src:ops-7a8b9c0d")
  let design_key = "bundle:urn:mc:src:design-3f9a12c0:pack:rules/team.yaml"
  let ops_key = "bundle:urn:mc:src:ops-7a8b9c0d:pack:rules/team.yaml"
  let bundles : ReadOnlyArray[@app.WireRuleBundle] = [
    {
      source: design_sid,
      location: "design",
      label: "design",
      has_layer: true,
    },
    { source: ops_sid, location: "ops", label: "ops", has_layer: true, },
  ]
  let p_design : @app.WirePolicy = {
    key: design_key,
    name: "rules/team.yaml",
    kind: RulePack,
    layer: BundleLayer(label="design"),
    declared_rule_count: 1,
    change_count: None,
    files: None,
    rules_can_have_weight: false,
    replaces_scoring: [],
    in_root_plan: false,
    in_bundle_plans: [design_sid],
    file: None,
  }
  let p_ops : @app.WirePolicy = {
    key: ops_key,
    name: "rules/team.yaml",
    kind: RulePack,
    layer: BundleLayer(label="ops"),
    declared_rule_count: 1,
    change_count: None,
    files: None,
    rules_can_have_weight: false,
    replaces_scoring: [],
    in_root_plan: false,
    in_bundle_plans: [ops_sid],
    file: None,
  }
  let r_design = sample_rule(
    name="shared-team-rule",
    policy=design_key,
    defined_in=BundleLayer(label="design"),
    definition_kind=Some(YamlRulePack),
  )
  let r_ops = sample_rule(
    name="shared-team-rule",
    policy=ops_key,
    defined_in=BundleLayer(label="ops"),
    definition_kind=Some(YamlRulePack),
  )
  let root_plan = sample_plan(
    scope=PolicyRoot,
    policies=[p_design, p_ops],
    rules=[],
    bundles~,
  )
  let design_plan = sample_plan(
    scope=Bundle(source=design_sid),
    policies=[p_design, p_ops],
    rules=[r_design],
    bundles~,
  )
  let ops_plan = sample_plan(
    scope=Bundle(source=ops_sid),
    policies=[p_design, p_ops],
    rules=[r_ops],
    bundles~,
  )

  // Start in design bundle scope with shared-team-rule selected.
  view.send(
    RulePlanRead(
      view.model.active_workspace_id().unwrap(),
      PolicyRoot,
      1,
      @app.WireRulePlanReply::Plan(root_plan),
    ),
  )
  view.send(
    ProblemRuleOpened(
      try! RuleName("shared-team-rule"),
      Document(path="design/guide.md"),
    ),
  )
  assert_eq(view.model.rule_plans.scope, Bundle(source=design_sid))
  view.reply("read_rule_plan", @app.WireRulePlanReply::Plan(design_plan))
  assert_eq(
    view.model.rule_plans.selected_rule,
    Some(
      SelectedRule(
        policy=try! PolicyKey(design_key),
        name=try! RuleName("shared-team-rule"),
      ),
    ),
  )

  // Now click a Problems rule pill for the SAME rule name in ops bundle:
  // must switch scope to ops and select ops's policy key, NOT stay on design.
  view.send(ActionChosen(SetPerspective(Review)))
  view.send(
    ProblemRuleOpened(
      try! RuleName("shared-team-rule"),
      Document(path="ops/runbook.md"),
    ),
  )
  assert_eq(view.model.rule_plans.scope, Bundle(source=ops_sid))
  view.reply("read_rule_plan", @app.WireRulePlanReply::Plan(ops_plan))
  assert_eq(
    view.model.rule_plans.selected_rule,
    Some(
      SelectedRule(
        policy=try! PolicyKey(ops_key),
        name=try! RuleName("shared-team-rule"),
      ),
    ),
  )
}
