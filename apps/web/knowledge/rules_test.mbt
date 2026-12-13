// Unit tests for Knowledge -> Rules view rendering, special entries, keyboard
// ARIA attributes, Refresh button wiring, and narrow picker (Tasks 5.2, 6.1–6.3).

///|
fn rules_dec(text : String) -> @numerics.Decimal {
  try! @numerics.Decimal(text)
}

///|
fn rules_src(id : String) -> @app.SourceId {
  try! @app.SourceId(id)
}

///|
fn open_rules_live_model() -> (@state.Model, @app.WorkspaceId) raise {
  let project = @app.ProjectId("urn:mc:proj:p-00000001")
  let ws_id = @app.WorkspaceId("urn:mc:ws:w-00000001")
  let w1 : @app.Workspace = {
    id: ws_id,
    name: @app.WorkspaceName("main"),
    path: "/code/payments",
    position: Unversioned,
    backend: @app.BackendId::folder(),
    folder: Present,
    opened: None,
  }
  let mut model = @state.Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    window=Wide,
  )
  for
    msg in [
      @state.Msg::ConnectionChanged(Connected),
      ProjectsListed([kb_test_project(project)]),
      HashChanged(WorkspaceRoute(project, ws_id)),
      WorkspacesListed(
        project,
        Populated(@app.WorkspaceSet([w1], default_id=ws_id)),
      ),
      ActionChosen(SetKnowledgeView(Rules)),
    ] {
    model = @state.step(model, msg).0
  }
  (model, ws_id)
}

///|
fn example_rule_plans() -> (
  @app.WorkspaceRulePlan,
  @app.WorkspaceRulePlan,
  @app.SourceId,
  @app.SourceId,
  @app.SourceId,
) {
  let design_src = rules_src("urn:mc:src:design-3f9a12c0")
  let notes_src = rules_src("urn:mc:src:notes-44444444")
  let old_src = rules_src("urn:mc:src:old-11111111")
  let older_src = rules_src("urn:mc:src:older-22222222")
  let bundles : ReadOnlyArray[@app.WireRuleBundle] = [
    {
      source: design_src,
      location: "design",
      label: "design",
      has_layer: true,
    },
    { source: notes_src, location: "notes", label: "notes", has_layer: false, },
    { source: old_src, location: "old", label: "old", has_layer: false, },
    { source: older_src, location: "older", label: "older", has_layer: false, },
  ]
  let policies : ReadOnlyArray[@app.WirePolicy] = [
    {
      key: "root:mission-control.toml",
      name: "mission-control.toml",
      kind: Configuration,
      layer: PolicyRoot,
      declared_rule_count: 0,
      change_count: Some(4),
      files: Some(["mission-control.toml", "mission-control.yaml"]),
      rules_can_have_weight: false,
      replaces_scoring: [],
      in_root_plan: true,
      in_bundle_plans: [design_src, notes_src, old_src, older_src],
      file: None,
    },
    {
      key: "root:merge",
      name: "merge",
      kind: MergeRules,
      layer: PolicyRoot,
      declared_rule_count: 4,
      change_count: None,
      files: None,
      rules_can_have_weight: false,
      replaces_scoring: [],
      in_root_plan: true,
      in_bundle_plans: [design_src, notes_src, old_src, older_src],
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
      in_bundle_plans: [design_src, notes_src, old_src, older_src],
      file: None,
    },
    {
      key: "root:openspec",
      name: "openspec",
      kind: Profile,
      layer: PolicyRoot,
      declared_rule_count: 2,
      change_count: None,
      files: None,
      rules_can_have_weight: true,
      replaces_scoring: [],
      in_root_plan: true,
      in_bundle_plans: [design_src, notes_src, old_src, older_src],
      file: None,
    },
    {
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
    },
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
      in_bundle_plans: [design_src, notes_src],
      file: Some(
        Read(
          check=Passed,
          tests=Ran(passed=6, failed=0, skipped=0, errors=0, not_run=None),
          digest="fnv1a64:9f2c41e07b3d5a18",
        ),
      ),
    },
    {
      key: "root:rules/huge.yaml",
      name: "rules/huge.yaml",
      kind: RulePack,
      layer: PolicyRoot,
      declared_rule_count: 0,
      change_count: None,
      files: None,
      rules_can_have_weight: true,
      replaces_scoring: [],
      in_root_plan: true,
      in_bundle_plans: [],
      file: Some(
        TooLarge(
          path="rules/huge.yaml",
          size_bytes=262145L,
          limit_bytes=262144L,
        ),
      ),
    },
    {
      key: "bundle:design:openspec",
      name: "openspec",
      kind: Profile,
      layer: BundleLayer(label="design"),
      declared_rule_count: 3,
      change_count: None,
      files: None,
      rules_can_have_weight: false,
      replaces_scoring: [],
      in_root_plan: false,
      in_bundle_plans: [design_src],
      file: None,
    },
    {
      key: "bundle:design:rules/team-design.yaml",
      name: "rules/team-design.yaml",
      kind: RulePack,
      layer: BundleLayer(label="design"),
      declared_rule_count: 3,
      change_count: None,
      files: None,
      rules_can_have_weight: false,
      replaces_scoring: [
        { rule: "decision-needs-owner", weight: rules_dec("5"), },
      ],
      in_root_plan: false,
      in_bundle_plans: [design_src],
      file: Some(
        Read(check=Passed, tests=NoTests, digest="fnv1a64:1b70c2a011223344"),
      ),
    },
    {
      key: "root:mc.gates",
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
    },
  ]

  let many_findings : Array[@app.WireRuleFinding] = []
  for i in 0..<50 {
    many_findings.push({
      subject: Document(path="openspec/specs/req-\{i}.md"),
      line: Some(i + 1),
      evaluated_in: PolicyRoot,
      severity: Error,
      message: "Requirement not in EARS form",
      points: rules_dec("0"),
    })
  }

  let r_merge_clf : @app.WirePlannedRule = {
    name: "rego-classifier-failed",
    description: Some("A Rego classifier failed during evaluation."),
    policy: "root:merge",
    defined_in: PolicyRoot,
    default_severity: Error,
    severity: Error,
    severity_layer: None,
    default_weight: rules_dec("0"),
    weight: rules_dec("0"),
    weight_layer: None,
    state: Active,
    overridable: false,
    counted: ClassifierProblems,
    scope_history: [],
    selector_text: None,
    check_text: "Check in the code of merge",
    definition_kind: None,
    steps: [
      {
        layer: PolicyRoot,
        changes: [
          {
            change: SetWeight(weight=rules_dec("5")),
            source: Setting(file="mission-control.toml", key="kb.weight"),
            result: Refused(MergeRuleTakesNoPoints),
          },
        ],
      },
    ],
    finding_count: 1,
    findings: [
      {
        subject: Configuration(path="mission-control.toml"),
        line: None,
        evaluated_in: PolicyRoot,
        severity: Error,
        message: "Weight refused for merge rule",
        points: rules_dec("0"),
      },
    ],
  }
  let r_link : @app.WirePlannedRule = {
    name: "link-broken",
    description: Some("A markdown link target is missing."),
    policy: "root:advisory",
    defined_in: PolicyRoot,
    default_severity: Warning,
    severity: Error,
    severity_layer: Some(PolicyRoot),
    default_weight: rules_dec("0"),
    weight: rules_dec("0"),
    weight_layer: None,
    state: Active,
    overridable: true,
    counted: TrustedBy(PolicyRoot),
    scope_history: [],
    selector_text: None,
    check_text: "Check in the code of advisory",
    definition_kind: None,
    steps: [
      {
        layer: PolicyRoot,
        changes: [
          {
            change: SetSeverity(severity=Error),
            source: Setting(file="mission-control.toml", key="kb.severity"),
            result: Applied,
          },
        ],
      },
    ],
    finding_count: 0,
    findings: [],
  }
  let r_off : @app.WirePlannedRule = {
    name: "frontmatter-unknown-key",
    description: Some("Unknown frontmatter key."),
    policy: "root:advisory",
    defined_in: PolicyRoot,
    default_severity: Warning,
    severity: Warning,
    severity_layer: None,
    default_weight: rules_dec("0"),
    weight: rules_dec("0"),
    weight_layer: None,
    state: TurnedOff(by=PolicyRoot),
    overridable: true,
    counted: TrustedBy(PolicyRoot),
    scope_history: [],
    selector_text: None,
    check_text: "Check in the code of advisory",
    definition_kind: None,
    steps: [
      {
        layer: PolicyRoot,
        changes: [
          {
            change: TurnOff,
            source: Setting(file="mission-control.yaml", key="kb.disable"),
            result: Applied,
          },
        ],
      },
    ],
    finding_count: 0,
    findings: [],
  }
  let r_ears : @app.WirePlannedRule = {
    name: "openspec-requirement-not-ears",
    description: Some("Requirement must use EARS syntax."),
    policy: "root:openspec",
    defined_in: PolicyRoot,
    default_severity: Error,
    severity: Error,
    severity_layer: None,
    default_weight: rules_dec("0"),
    weight: rules_dec("0"),
    weight_layer: None,
    state: Active,
    overridable: false,
    counted: TrustedBy(PolicyRoot),
    scope_history: [],
    selector_text: None,
    check_text: "Check in the code of the profile openspec",
    definition_kind: None,
    steps: [{ layer: PolicyRoot, changes: [], }],
    finding_count: 120,
    findings: ReadOnlyArray::from_array(many_findings[:]),
  }
  let r_scen : @app.WirePlannedRule = {
    name: "requirement-scenario-limit",
    description: Some("A requirement has more than three scenarios."),
    policy: "root:rules/decisions.yaml",
    defined_in: PolicyRoot,
    default_severity: Info,
    severity: Info,
    severity_layer: None,
    default_weight: rules_dec("0.25"),
    weight: rules_dec("0.5"),
    weight_layer: Some(PolicyRoot),
    state: Active,
    overridable: false,
    counted: TrustedBy(PolicyRoot),
    scope_history: [],
    selector_text: Some(
      "{ type: Requirements Specification, baseline: proposed, part: { type: Requirement } }",
    ),
    check_text: "parts: { of: { type: Scenario }, min: 0, max: 3 }",
    definition_kind: Some(YamlRulePack),
    steps: [
      {
        layer: PolicyRoot,
        changes: [
          {
            change: SetWeight(weight=rules_dec("0.5")),
            source: Setting(file="mission-control.toml", key="kb.weight"),
            result: Applied,
          },
        ],
      },
    ],
    finding_count: 4,
    findings: [
      {
        subject: Document(path="openspec/specs/okf/rule-packs/spec.md"),
        line: Some(102),
        evaluated_in: Bundle(source=design_src),
        severity: Info,
        message: "Too many scenarios",
        points: rules_dec("0.5"),
      },
      {
        subject: Document(path="openspec/specs/okf/rule-packs/spec.md"),
        line: Some(120),
        evaluated_in: PolicyRoot,
        severity: Info,
        message: "Too many scenarios",
        points: rules_dec("0.5"),
      },
      {
        subject: Document(path="openspec/specs/okf/rule-packs/spec.md"),
        line: Some(140),
        evaluated_in: PolicyRoot,
        severity: Info,
        message: "Too many scenarios",
        points: rules_dec("0.5"),
      },
      {
        subject: Document(path="openspec/specs/okf/rule-packs/spec.md"),
        line: Some(160),
        evaluated_in: PolicyRoot,
        severity: Info,
        message: "Too many scenarios",
        points: rules_dec("0.5"),
      },
    ],
  }
  let r_owner : @app.WirePlannedRule = {
    name: "decision-needs-owner",
    description: Some("A decision needs an owner."),
    policy: "root:rules/decisions.yaml",
    defined_in: PolicyRoot,
    default_severity: Warning,
    severity: Warning,
    severity_layer: None,
    default_weight: rules_dec("5"),
    weight: rules_dec("5"),
    weight_layer: None,
    state: Active,
    overridable: true,
    counted: TrustedBy(PolicyRoot),
    scope_history: [],
    selector_text: None,
    check_text: "frontmatter: { required: [owner] }",
    definition_kind: Some(YamlRulePack),
    steps: [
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
    finding_count: 0,
    findings: [],
  }

  let gates : @app.WireGatePolicy = {
    digest: "fnv1a64:fedcba9876543210",
    gates: [
      {
        name: "Error Findings",
        description: "Blocks changes with error findings.",
        in_allow: true,
        failing: Evaluated(["add-status"]),
      },
    ],
  }

  let root_plan : @app.WorkspaceRulePlan = {
    scope: PolicyRoot,
    bundles,
    policies,
    rules: [r_merge_clf, r_link, r_off, r_ears, r_owner, r_scen],
    gates,
    problems: [
      Setting(
        path="mission-control.toml",
        key="kb.severity.link-broken",
        message="invalid severity value",
      ),
    ],
    completeness: Complete,
  }

  // Bundle `design` plan with refused replacement + later replacement of requesting rule + self-check.
  let r_protected_a : @app.WirePlannedRule = {
    name: "openspec-requirement-no-shall",
    description: Some("Requirement has no SHALL."),
    policy: "root:openspec",
    defined_in: PolicyRoot,
    default_severity: Error,
    severity: Error,
    severity_layer: None,
    default_weight: rules_dec("12"),
    weight: rules_dec("12"),
    weight_layer: None,
    state: Active,
    overridable: false,
    counted: TrustedBy(PolicyRoot),
    scope_history: [],
    selector_text: None,
    check_text: "Check in the code of the profile openspec",
    definition_kind: None,
    steps: [
      { layer: PolicyRoot, changes: [], },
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
    finding_count: 0,
    findings: [],
  }
  let r_wording_replaced : @app.WirePlannedRule = {
    name: "design-requirement-wording",
    description: Some("Custom wording rule."),
    policy: "bundle:design:rules/team-design.yaml",
    defined_in: BundleLayer(label="design"),
    default_severity: Warning,
    severity: Warning,
    severity_layer: None,
    default_weight: rules_dec("0"),
    weight: rules_dec("0"),
    weight_layer: None,
    state: Replaced(by="design-requirement-wording-v2"),
    overridable: false,
    counted: TrustedBy(BundleLayer(label="design")),
    scope_history: [],
    selector_text: None,
    check_text: "pattern: MUST",
    definition_kind: Some(YamlRulePack),
    steps: [
      { layer: PolicyRoot, changes: [], },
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
    finding_count: 0,
    findings: [],
  }
  let r_self_check : @app.WirePlannedRule = {
    name: "self-check",
    description: Some("Rule that names itself."),
    policy: "bundle:design:rules/team-design.yaml",
    defined_in: BundleLayer(label="design"),
    default_severity: Warning,
    severity: Warning,
    severity_layer: None,
    default_weight: rules_dec("0"),
    weight: rules_dec("0"),
    weight_layer: None,
    state: Active,
    overridable: false,
    counted: TrustedBy(BundleLayer(label="design")),
    scope_history: [],
    selector_text: None,
    check_text: "pattern: TODO",
    definition_kind: Some(YamlRulePack),
    steps: [
      { layer: PolicyRoot, changes: [], },
      {
        layer: BundleLayer(label="design"),
        changes: [
          {
            change: Replaces(rule="self-check"),
            source: RuleDefinition(source="rules/team-design.yaml"),
            result: NotApplied(TargetIsSelf),
          },
        ],
      },
    ],
    finding_count: 0,
    findings: [],
  }
  let design_plan : @app.WorkspaceRulePlan = {
    scope: Bundle(source=design_src),
    bundles,
    policies,
    rules: [r_protected_a, r_wording_replaced, r_self_check],
    gates: {
      digest: "fnv1a64:fedcba9876543210",
      gates: [
        {
          name: "Error Findings",
          description: "Blocks changes with error findings.",
          in_allow: true,
          failing: Unavailable(reason="snapshot evaluation failed"),
        },
      ],
    },
    problems: [],
    completeness: Complete,
  }
  (root_plan, design_plan, design_src, old_src, older_src)
}

///|
test "view_switch shows Data Dictionary, Knowledge Base, and Rules using SetKnowledgeView" {
  let sent : Array[@state.Action] = []
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(msg => {
    if msg is ActionChosen(action) {
      sent.push(action)
    }
    @cmd.none
  })
  let html = @knowledge.view_switch(Rules, emit).render_to_string()
  guard html.find("Data Dictionary") is Some(a) &&
    html.find("Knowledge Base") is Some(b) &&
    html.find("Rules") is Some(c) else {
    fail("view_switch missing one of the three Knowledge views")
  }
  assert_true(a < b && b < c)
  assert_eq(sent, [
    SetKnowledgeView(Dictionary),
    SetKnowledgeView(KnowledgeBase),
    SetKnowledgeView(Rules),
  ])
}

///|
test "sample workspace Rules view states it needs a live workspace" {
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  let ws = @state.MockupWorkspace::seed()
  let pid = @app.ProjectId("urn:mc:proj:p-00000001")
  let base0 = @state.Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    window=Wide,
  )
  let base1 = @state.step(base0, ProjectsListed([kb_test_project(pid)])).0
  let base2 = @state.step(base1, HashChanged(ProjectRoute(pid))).0
  let (model, fx) = @state.step(base2, ActionChosen(SetKnowledgeView(Rules)))
  assert_false(fx.iter().any(e => e is Call(ReadRulePlan(_, _, _))))
  let view = @knowledge.view(model, ws, emit)
  assert_true(view.navigation is None)
  assert_true(view.inspector.is_empty())
  assert_true(view.canvas.render_to_string().contains("needs a live workspace"))
}

///|
test "Rules view renders 3 panes, policy header, short digest, chips, rule/layers/findings tabs, special entries, and narrow picker" {
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  let ws = @state.MockupWorkspace::seed()
  let (model0, ws_id) = open_rules_live_model()
  // Loading state renders aria-busy="true".
  let loading_html = @knowledge.view(model0, ws, emit).canvas.render_to_string()
  assert_true(loading_html.contains("aria-busy=\"true\""))

  let (root_plan, design_plan, design_src, old_src, _older_src) = example_rule_plans()
  let (model, _) = @state.step(
    model0,
    RulePlanRead(ws_id, PolicyRoot, 1, Plan(root_plan)),
  )
  let pv = @knowledge.view(model, ws, emit)
  // 3-pane layout: navigation dock panel `policies` (Shield), canvas, NO inspector.
  guard pv.navigation is Some(nav) else { fail("expected policies nav panel") }
  assert_eq(nav.id, "policies")
  assert_eq(nav.icon, Shield)
  assert_eq(nav.label, "Policies")
  assert_true(pv.inspector.is_empty())

  let full_html = whole_html(pv)
  // Policy list groups & narrow picker optgroups.
  assert_true(full_html.contains("All rules"))
  assert_true(full_html.contains("id=\"mc-rules-policy-picker\""))
  assert_true(full_html.contains("<optgroup label=\"Policy root\""))
  assert_true(full_html.contains("<optgroup label=\"design\""))
  assert_true(full_html.contains("<optgroup label=\"Gates\""))
  // All rules scope picker includes bundle without settings (`notes`).
  assert_true(full_html.contains("Policy root"))
  assert_true(full_html.contains(">notes<"))
  // Problem notice rendered.
  assert_true(full_html.contains("mission-control.toml"))
  // Refresh button rendered.
  assert_true(full_html.contains("id=\"mc-rules-refresh\""))
  assert_true(full_html.contains(">Refresh<"))
  // Keyboard/ARIA attributes present.
  assert_true(full_html.contains("role=\"listbox\""))
  assert_true(full_html.contains("role=\"option\""))
  assert_true(full_html.contains("role=\"tablist\""))
  assert_true(full_html.contains("role=\"tab\""))
  assert_true(full_html.contains("id=\"mc-rules-detail-heading\""))
  assert_true(full_html.contains("tabindex=\"-1\""))

  // Select `rules/decisions.yaml` and inspect header + `requirement-scenario-limit`.
  let dec_key = try! @state.PolicyKey("root:rules/decisions.yaml")
  let (m_dec, _) = @state.step(model, RulesPolicyChosen(Policy(dec_key)))
  let (m_scen, _) = @state.step(
    m_dec,
    RulesRuleSelected(
      @state.SelectedRule(
        policy=dec_key,
        name=try! @state.RuleName("requirement-scenario-limit"),
      ),
    ),
  )
  let scen_html = @knowledge.view(m_scen, ws, emit).canvas.render_to_string()
  assert_true(scen_html.contains("Check passed"))
  assert_true(scen_html.contains("6 of 6 tests pass"))
  assert_true(scen_html.contains("9f2c41e"))
  assert_true(scen_html.contains("fnv1a64:9f2c41e07b3d5a18"))
  assert_true(
    scen_html.contains(
      "The policy root names this rule pack, so its rules can have a weight.",
    ),
  )
  assert_true(scen_html.contains("0.5 points"))
  assert_true(scen_html.contains("Findings 4"))
  assert_true(
    scen_html.contains(
      "{ type: Requirements Specification, baseline: proposed, part: { type: Requirement } }",
    ),
  )
  assert_true(
    scen_html.contains("parts: { of: { type: Scenario }, min: 0, max: 3 }"),
  )
  assert_true(
    scen_html.contains("The document, built-in code and the policy root"),
  )

  // Layers tab in PolicyRoot scope shows hint and no bundle step (VIEW-10).
  let (m_layers, _) = @state.step(m_scen, RulesTabChosen(LayersTab))
  let layers_html = @knowledge.view(m_layers, ws, emit).canvas.render_to_string()
  assert_true(layers_html.contains("kb.weight of mission-control.toml"))
  assert_true(
    layers_html.contains("Select the scope of a bundle to see its layer"),
  )

  // Findings tab shows path, line, bundle scope `design`, `policy root`, and `-0.5`.
  let (m_findings, _) = @state.step(m_scen, RulesTabChosen(FindingsTab))
  let findings_html = @knowledge.view(m_findings, ws, emit).canvas.render_to_string()
  assert_true(findings_html.contains("openspec/specs/okf/rule-packs/spec.md"))
  assert_true(findings_html.contains("mc-finding-open"))
  assert_true(findings_html.contains("line 102"))
  assert_true(findings_html.contains(">design<"))
  assert_true(findings_html.contains(">policy root<"))
  assert_true(findings_html.contains("-0.5"))

  // Findings over 50 limit (`openspec-requirement-not-ears` with 120 findings -> `and 70 more`).
  let os_key = try! @state.PolicyKey("root:openspec")
  let (m_os, _) = @state.step(m_findings, RulesPolicyChosen(Policy(os_key)))
  let (m_ears, _) = @state.step(
    m_os,
    RulesRuleSelected(
      @state.SelectedRule(
        policy=os_key,
        name=try! @state.RuleName("openspec-requirement-not-ears"),
      ),
    ),
  )
  let ears_html = @knowledge.view(m_ears, ws, emit).canvas.render_to_string()
  assert_true(ears_html.contains("and 70 more"))

  // Policy that is too large (`rules/huge.yaml`): shows `too large`, sizes, NO digest/check/tests.
  let huge_key = try! @state.PolicyKey("root:rules/huge.yaml")
  let (m_huge, _) = @state.step(model, RulesPolicyChosen(Policy(huge_key)))
  let huge_html = @knowledge.view(m_huge, ws, emit).canvas.render_to_string()
  assert_true(huge_html.contains("too large"))
  assert_true(huge_html.contains("262145"))
  assert_true(huge_html.contains("262144"))
  assert_false(huge_html.contains("fnv1a64:"))
  assert_false(huge_html.contains("Check passed"))

  // Configuration entry shows committed files (`mission-control.toml`, `mission-control.yaml`) and `4 changes`.
  let cfg_key = try! @state.PolicyKey("root:mission-control.toml")
  let (m_cfg, _) = @state.step(model, RulesPolicyChosen(Policy(cfg_key)))
  let cfg_html = @knowledge.view(m_cfg, ws, emit).canvas.render_to_string()
  assert_true(cfg_html.contains("4 changes"))
  assert_true(cfg_html.contains("mission-control.toml, mission-control.yaml"))

  // Merge entry (`merge`): `rego-classifier-failed` shows `no points` pill, refused weight step, plain config subject without link.
  let merge_key = try! @state.PolicyKey("root:merge")
  let (m_merge, _) = @state.step(model, RulesPolicyChosen(Policy(merge_key)))
  let merge_html = @knowledge.view(m_merge, ws, emit).canvas.render_to_string()
  assert_true(merge_html.contains("no points"))
  assert_true(
    merge_html.contains(
      "The classifier problems of each origin that is not the document",
    ),
  )
  let (m_merge_layers, _) = @state.step(m_merge, RulesTabChosen(LayersTab))
  let merge_layers_html = @knowledge.view(m_merge_layers, ws, emit).canvas.render_to_string()
  assert_true(merge_layers_html.contains("a rule of the merge takes no points"))
  let (m_merge_findings, _) = @state.step(m_merge, RulesTabChosen(FindingsTab))
  let merge_findings_html = @knowledge.view(m_merge_findings, ws, emit).canvas.render_to_string()
  assert_true(merge_findings_html.contains("mission-control.toml"))
  assert_false(merge_findings_html.contains("<a "))

  // Turned-off rule (`frontmatter-unknown-key`) & raised severity (`link-broken`).
  let adv_key = try! @state.PolicyKey("root:advisory")
  let (m_adv, _) = @state.step(model, RulesPolicyChosen(Policy(adv_key)))
  let (m_off, _) = @state.step(
    m_adv,
    RulesRuleSelected(
      @state.SelectedRule(
        policy=adv_key,
        name=try! @state.RuleName("frontmatter-unknown-key"),
      ),
    ),
  )
  let off_html = @knowledge.view(m_off, ws, emit).canvas.render_to_string()
  assert_true(off_html.contains("The configuration turns this rule off"))
  assert_true(off_html.contains("does not run"))
  let (m_link, _) = @state.step(
    m_adv,
    RulesRuleSelected(
      @state.SelectedRule(
        policy=adv_key,
        name=try! @state.RuleName("link-broken"),
      ),
    ),
  )
  let link_html = @knowledge.view(m_link, ws, emit).canvas.render_to_string()
  assert_true(link_html.contains("error, default warning"))
  assert_true(link_html.contains(">none<"))

  // Gate policy entry (`mc.gates`): shows description, required by allow, and failing item `add-status`.
  let gates_key = try! @state.PolicyKey("root:mc.gates")
  let (m_gates, _) = @state.step(model, RulesPolicyChosen(Policy(gates_key)))
  let gates_html = @knowledge.view(m_gates, ws, emit).canvas.render_to_string()
  assert_true(gates_html.contains("Blocks changes with error findings."))
  assert_true(gates_html.contains("Required by allow"))
  assert_true(gates_html.contains("add-status"))

  // Bundle `design` pack, bundle profile, refused replacement with later replacement of requesting rule, self-check, unavailable gates.
  let design_pack_key = try! @state.PolicyKey(
    "bundle:design:rules/team-design.yaml",
  )
  let (m_d0, _) = @state.step(model, RulesPolicyChosen(Policy(design_pack_key)))
  let (m_d, _) = @state.step(
    m_d0,
    RulePlanRead(ws_id, Bundle(source=design_src), 1, Plan(design_plan)),
  )
  let d_html = @knowledge.view(m_d, ws, emit).canvas.render_to_string()
  assert_true(d_html.contains("have no weight"))
  assert_true(d_html.contains("decision-needs-owner"))
  assert_true(d_html.contains("weight 5"))
  assert_true(d_html.contains("replacement refused"))
  assert_true(d_html.contains("no weight"))

  // Bundle profile (`bundle:design:openspec`): product code note + declared vs in-plan rule counts.
  let design_prof_key = try! @state.PolicyKey("bundle:design:openspec")
  let (m_dp, _) = @state.step(m_d, RulesPolicyChosen(Policy(design_prof_key)))
  let dp_html = @knowledge.view(m_dp, ws, emit).canvas.render_to_string()
  assert_true(dp_html.contains("product code and can change a score"))
  assert_true(dp_html.contains("Declares 3 rules, 0 in this plan"))

  // Refused replacement where requesting rule B (`design-requirement-wording`) was later replaced -> A runs, B does not run!
  let (m_all_d, _) = @state.step(m_d, RulesPolicyChosen(AllRules))
  let (m_a, _) = @state.step(
    m_all_d,
    RulesRuleSelected(
      @state.SelectedRule(
        policy=os_key,
        name=try! @state.RuleName("openspec-requirement-no-shall"),
      ),
    ),
  )
  let a_html = @knowledge.view(m_a, ws, emit).canvas.render_to_string()
  assert_true(
    a_html.contains(
      "openspec-requirement-no-shall runs, and design-requirement-wording does not run.",
    ),
  )

  // Self-check rule in Layers tab shows `Not applied: the rule names itself`.
  let (m_sc, _) = @state.step(
    m_d,
    RulesRuleSelected(
      @state.SelectedRule(
        policy=design_pack_key,
        name=try! @state.RuleName("self-check"),
      ),
    ),
  )
  let (m_sc_l, _) = @state.step(m_sc, RulesTabChosen(LayersTab))
  let sc_html = @knowledge.view(m_sc_l, ws, emit).canvas.render_to_string()
  assert_true(sc_html.contains("Not applied: the rule names itself"))
  assert_false(
    sc_html.contains("Select the scope of a bundle to see its layer"),
  )

  // Unavailable gates in bundle plan.
  let (m_d_gates, _) = @state.step(
    m_d,
    RulePlanRead(
      ws_id,
      PolicyRoot,
      1,
      Plan({ ..root_plan, gates: design_plan.gates, }),
    ),
  )
  let (m_dg, _) = @state.step(m_d_gates, RulesPolicyChosen(Policy(gates_key)))
  let dg_html = @knowledge.view(m_dg, ws, emit).canvas.render_to_string()
  assert_true(dg_html.contains("Failing items are not available"))
  assert_false(dg_html.contains("add-status"))

  // VIEW-11: `okf-v0.2` visible selected scope is `old` in header scope picker.
  let v02_key = try! @state.PolicyKey("root:okf-v0.2")
  let (m_v02_0, _) = @state.step(model, RulesPolicyChosen(Policy(v02_key)))
  assert_eq(m_v02_0.rule_plans.scope, Bundle(source=old_src))
  let old_plan : @app.WorkspaceRulePlan = {
    ..root_plan,
    scope: Bundle(source=old_src),
  }
  let (m_v02, _) = @state.step(
    m_v02_0,
    RulePlanRead(ws_id, Bundle(source=old_src), 1, Plan(old_plan)),
  )
  let v02_html = @knowledge.view(m_v02, ws, emit).canvas.render_to_string()
  assert_true(v02_html.contains("id=\"mc-rules-scope-picker\""))
  assert_true(
    v02_html.contains("value=\"urn:mc:src:old-11111111\" selected") ||
    v02_html.contains("selected=\"\" value=\"urn:mc:src:old-11111111\"") ||
    v02_html.contains("value=\"urn:mc:src:old-11111111\" selected=\"\""),
  )
  assert_true(v02_html.contains(">old<"))
  assert_true(v02_html.contains(">older<"))
  // Policy absent from root plan uses neutral score wording (not "The policy root names this ...").
  assert_true(
    v02_html.contains("The rules of this built-in rule set can have a weight."),
  )
  assert_false(v02_html.contains("The policy root names this"))
}

///|
test "TooLarge reply, Refused reply, Undecodable reply, and rendered Refresh button" {
  let ws = @state.MockupWorkspace::seed()
  let (model0, ws_id) = open_rules_live_model()
  let (root_plan, _, _, _, _) = example_rule_plans()

  // Notice of a plan that is too large: limit, size, policies, rules, NO panes.
  let (m_large, _) = @state.step(
    model0,
    RulePlanRead(
      ws_id,
      PolicyRoot,
      1,
      TooLarge(limit_bytes=8388608L, size_bytes=9300000L, policies=40, rules=40),
    ),
  )
  let pv_large = @knowledge.view(m_large, ws, @cmd.Emit(_ => @cmd.none))
  assert_true(pv_large.navigation is None)
  let large_html = pv_large.canvas.render_to_string()
  assert_true(large_html.contains("8388608"))
  assert_true(large_html.contains("9300000"))
  assert_true(large_html.contains("40 policies"))
  assert_true(large_html.contains("40 rules"))
  assert_false(large_html.contains("role=\"listbox\""))

  // Refused reply.
  let (m_ref, _) = @state.step(
    model0,
    RulePlanFailed(ws_id, PolicyRoot, 1, "unknown source ID"),
  )
  let ref_html = @knowledge.view(m_ref, ws, @cmd.Emit(_ => @cmd.none)).canvas.render_to_string()
  assert_true(ref_html.contains("unknown source ID"))

  // Undecodable reply.
  let (m_bad, _) = @state.step(
    model0,
    RulePlanDecodeFailed(ws_id, PolicyRoot, 1, "bad json"),
  )
  let bad_html = @knowledge.view(m_bad, ws, @cmd.Emit(_ => @cmd.none)).canvas.render_to_string()
  assert_true(bad_html.contains("read_rule_plan"))
  assert_true(bad_html.contains("Load the page again"))

  // Rendered Refresh button wires `RulesRefreshRequested` through `emit`.
  let (m_ready, _) = @state.step(
    model0,
    RulePlanRead(ws_id, PolicyRoot, 1, Plan(root_plan)),
  )
  let mut saw_refresh = false
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(msg => {
    if msg is RulesRefreshRequested {
      saw_refresh = true
    }
    @cmd.none
  })
  let ready_html = @knowledge.view(m_ready, ws, emit).canvas.render_to_string()
  assert_true(ready_html.contains("id=\"mc-rules-refresh\""))
  assert_true(saw_refresh)
}

///|
test "Configuration and BundleSettings headers show only their own files' Setting problems" {
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  let ws = @state.MockupWorkspace::seed()
  let (model0, ws_id) = open_rules_live_model()
  let design_src = rules_src("urn:mc:src:design-3f9a12c0")
  let cfg_policy : @app.WirePolicy = {
    key: "root:mission-control.toml",
    name: "mission-control.toml",
    kind: Configuration,
    layer: PolicyRoot,
    declared_rule_count: 0,
    change_count: Some(1),
    files: Some(["mission-control.toml"]),
    rules_can_have_weight: false,
    replaces_scoring: [],
    in_root_plan: true,
    in_bundle_plans: [design_src],
    file: None,
  }
  let bundle_cfg_policy : @app.WirePolicy = {
    key: "bundle:design:design/index.md",
    name: "design/index.md",
    kind: BundleSettings,
    layer: BundleLayer(label="design"),
    declared_rule_count: 0,
    change_count: Some(1),
    files: Some(["design/index.md"]),
    rules_can_have_weight: false,
    replaces_scoring: [],
    in_root_plan: false,
    in_bundle_plans: [design_src],
    file: None,
  }
  let problems : ReadOnlyArray[@app.WireRulePlanProblem] = [
    Setting(
      path="mission-control.toml",
      key="kb.severity.root",
      message="root setting fault",
    ),
    Setting(
      path="design/index.md",
      key="x-mission-control.severity.bundle",
      message="bundle setting fault",
    ),
  ]
  let plan : @app.WorkspaceRulePlan = {
    scope: Bundle(source=design_src),
    bundles: [
      {
        source: design_src,
        location: "design",
        label: "design",
        has_layer: true,
      },
    ],
    policies: [cfg_policy, bundle_cfg_policy],
    rules: [],
    gates: { digest: "fnv1a64:0123456789abcdef", gates: [], },
    problems,
    completeness: Complete,
  }
  let root_plan : @app.WorkspaceRulePlan = { ..plan, scope: PolicyRoot, }
  let (m1, _) = @state.step(
    model0,
    RulePlanRead(ws_id, PolicyRoot, 1, Plan(root_plan)),
  )
  let extract_header = (canvas_html : String) => {
    guard canvas_html.find("class=\"mc-rules-policy-header\"") is Some(start) else {
      return ""
    }
    let tail = canvas_html[start:].to_owned()
    match tail.find("class=\"mc-rules-chips\"") {
      Some(end) => tail[:end].to_owned()
      None => tail
    }
  }

  // Configuration header renders only the `mission-control.toml` Setting problem.
  let (m_cfg, _) = @state.step(
    m1,
    RulesPolicyChosen(Policy(try! @state.PolicyKey(cfg_policy.key))),
  )
  let cfg_header = extract_header(
    @knowledge.view(m_cfg, ws, emit).canvas.render_to_string(),
  )
  assert_true(cfg_header.contains("root setting fault"))
  assert_false(cfg_header.contains("bundle setting fault"))

  // BundleSettings header renders only the `design/index.md` Setting problem.
  let (m_b0, _) = @state.step(
    m1,
    RulesPolicyChosen(Policy(try! @state.PolicyKey(bundle_cfg_policy.key))),
  )
  let (m_b, _) = @state.step(
    m_b0,
    RulePlanRead(ws_id, Bundle(source=design_src), 1, Plan(plan)),
  )
  let bundle_header = extract_header(
    @knowledge.view(m_b, ws, emit).canvas.render_to_string(),
  )
  assert_true(bundle_header.contains("bundle setting fault"))
  assert_false(bundle_header.contains("root setting fault"))
}

///|
test "RulePlanRefused and RulePlanUndecodable preserve Policies navigation; bundle RulePlanTooLarge offers Policy root recovery" {
  let ws = @state.MockupWorkspace::seed()
  let (model0, ws_id) = open_rules_live_model()
  let (root_plan, _, design_src, _, _) = example_rule_plans()
  let (m_root, _) = @state.step(
    model0,
    RulePlanRead(ws_id, PolicyRoot, 1, Plan(root_plan)),
  )

  // Switch to bundle `design` and fail with `RulePlanRefused`: navigation stays visible.
  let (m_b_loading, _) = @state.step(
    m_root,
    RulesScopeChosen(Bundle(source=design_src)),
  )
  let (m_refused, _) = @state.step(
    m_b_loading,
    RulePlanFailed(ws_id, Bundle(source=design_src), 1, "bundle unavailable"),
  )
  let pv_refused = @knowledge.view(m_refused, ws, @cmd.Emit(_ => @cmd.none))
  assert_true(pv_refused.navigation is Some(_))
  assert_true(
    pv_refused.canvas.render_to_string().contains("bundle unavailable"),
  )

  // Refresh bundle `design` and fail with `RulePlanUndecodable`: navigation stays visible.
  let (m_b_ref, _) = @state.step(m_refused, RulesRefreshRequested)
  let (m_undec, _) = @state.step(
    m_b_ref,
    RulePlanDecodeFailed(ws_id, Bundle(source=design_src), 2, "bad json"),
  )
  let pv_undec = @knowledge.view(m_undec, ws, @cmd.Emit(_ => @cmd.none))
  assert_true(pv_undec.navigation is Some(_))
  assert_true(pv_undec.canvas.render_to_string().contains("read_rule_plan"))

  // Refresh bundle `design` and receive `RulePlanTooLarge`: no navigation pane,
  // but a "Policy root" recovery button dispatching `RulesScopeChosen(PolicyRoot)`.
  let (m_b_ref2, _) = @state.step(m_undec, RulesRefreshRequested)
  let (m_large, _) = @state.step(
    m_b_ref2,
    RulePlanRead(
      ws_id,
      Bundle(source=design_src),
      3,
      TooLarge(limit_bytes=8388608L, size_bytes=9100000L, policies=12, rules=50),
    ),
  )
  let mut saw_policy_root = false
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(msg => {
    if msg is RulesScopeChosen(PolicyRoot) {
      saw_policy_root = true
    }
    @cmd.none
  })
  let pv_large = @knowledge.view(m_large, ws, emit)
  assert_true(pv_large.navigation is None)
  let large_html = pv_large.canvas.render_to_string()
  assert_true(large_html.contains("Policy root"))
  assert_true(saw_policy_root)

  // Contrast: `RulePlanTooLarge` on `PolicyRoot` does not render the "Policy root" button.
  let (m_root_ref, _) = @state.step(m_root, RulesRefreshRequested)
  let (m_root_large, _) = @state.step(
    m_root_ref,
    RulePlanRead(
      ws_id,
      PolicyRoot,
      2,
      TooLarge(limit_bytes=8388608L, size_bytes=9100000L, policies=12, rules=50),
    ),
  )
  let root_large_html = @knowledge.view(
    m_root_large,
    ws,
    @cmd.Emit(_ => @cmd.none),
  ).canvas.render_to_string()
  assert_false(root_large_html.contains("mc-rules-back-to-root"))
}

///|
test "Rules view enables Enlist agent only for editable workspace rule packs and disables built-in, All rules, and gates" {
  let (model0, ws_id) = open_rules_live_model()
  let (root_plan, design_plan, design_src, old_src, _) = example_rule_plans()
  let ws = @state.MockupWorkspace::seed()
  let m_root = @state.step(
      model0,
      RulePlanRead(ws_id, PolicyRoot, 1, Plan(root_plan)),
    ).0
  // All rules -> Enlist agent disabled on All rules, while New rule pack is enabled!
  let all_html = @knowledge.view(m_root, ws, @cmd.Emit(_ => @cmd.none)).canvas.render_to_string()
  assert_true(all_html.contains("data-enlist-rule-disabled=\"readonly\""))
  assert_false(all_html.contains("data-enlist-rule-pack="))
  assert_true(all_html.contains("data-new-rule-pack=\"true\""))
  assert_true(all_html.contains("id=\"mc-new-rule-pack\""))

  // Built-in rule set (`okf-v0.2`) -> Enlist disabled, New rule pack enabled.
  let m_builtin = @state.step(
      m_root,
      RulesPolicyChosen(Policy(try! @state.PolicyKey("root:okf-v0.2"))),
    ).0
  let m_builtin_ready = @state.step(
      m_builtin,
      RulePlanRead(
        ws_id,
        Bundle(source=old_src),
        1,
        Plan({ ..design_plan, scope: Bundle(source=old_src), }),
      ),
    ).0
  let builtin_html = @knowledge.view(
    m_builtin_ready,
    ws,
    @cmd.Emit(_ => @cmd.none),
  ).canvas.render_to_string()
  assert_true(builtin_html.contains("data-enlist-rule-disabled=\"readonly\""))
  assert_false(builtin_html.contains("data-enlist-rule-pack="))
  assert_true(builtin_html.contains("data-new-rule-pack=\"true\""))

  // Gate policy (`root:mc.gates`) -> Enlist disabled, New rule pack enabled.
  let m_gates = @state.step(
      m_root,
      RulesPolicyChosen(Policy(try! @state.PolicyKey("root:mc.gates"))),
    ).0
  let gates_html = @knowledge.view(m_gates, ws, @cmd.Emit(_ => @cmd.none)).canvas.render_to_string()
  assert_true(gates_html.contains("data-enlist-rule-disabled=\"readonly\""))
  assert_false(gates_html.contains("data-enlist-rule-pack="))
  assert_true(gates_html.contains("data-new-rule-pack=\"true\""))

  // Editable workspace rule pack (`root:rules/decisions.yaml`) -> both enabled!
  let m_pack = @state.step(
      m_root,
      RulesPolicyChosen(
        Policy(try! @state.PolicyKey("root:rules/decisions.yaml")),
      ),
    ).0
  let pack_html = @knowledge.view(m_pack, ws, @cmd.Emit(_ => @cmd.none)).canvas.render_to_string()
  assert_true(
    pack_html.contains("data-enlist-rule-pack=\"rules/decisions.yaml\""),
  )
  assert_false(pack_html.contains("data-enlist-rule-disabled="))
  assert_true(pack_html.contains("data-new-rule-pack=\"true\""))

  // Nested bundle rule pack (`bundle:design:rules/team-design.yaml`) resolves
  // against the `design` bundle folder (`design/rules/team-design.yaml`).
  let m_bundle_pack = @state.step(
      m_root,
      RulesPolicyChosen(
        Policy(try! @state.PolicyKey("bundle:design:rules/team-design.yaml")),
      ),
    ).0
  let m_bundle_pack_ready = @state.step(
      m_bundle_pack,
      RulePlanRead(ws_id, Bundle(source=design_src), 1, Plan(design_plan)),
    ).0
  let bundle_pack_html = @knowledge.view(
    m_bundle_pack_ready,
    ws,
    @cmd.Emit(_ => @cmd.none),
  ).canvas.render_to_string()
  assert_true(
    bundle_pack_html.contains(
      "data-enlist-rule-pack=\"design/rules/team-design.yaml\"",
    ),
  )
  assert_false(bundle_pack_html.contains("data-enlist-rule-disabled="))
}

///|
test "Rules view renders Definition tab with code viewer for declarative rules and gates, and omits it for built-in rules" {
  let (base_model, ws_id) = open_rules_live_model()
  let (root_plan, _, _, _, _) = example_rule_plans()
  let ws = @state.MockupWorkspace::seed()
  let m_ready = @state.step(
      base_model,
      RulePlanRead(ws_id, PolicyRoot, 1, Plan(root_plan)),
    ).0

  // Default selected rule is a built-in merge rule -> Definition tab omitted, With definition chip shows 2.
  let builtin_html = @knowledge.view(m_ready, ws, @cmd.Emit(_ => @cmd.none)).canvas.render_to_string()
  assert_true(builtin_html.contains("With definition 2"))
  assert_false(builtin_html.contains("id=\"mc-rules-tab-definition\""))

  // Select a YAML pack rule (`decision-needs-owner`) -> Definition tab appears!
  let sel = @state.SelectedRule(
    policy=try! @state.PolicyKey("root:rules/decisions.yaml"),
    name=try! @state.RuleName("decision-needs-owner"),
  )
  let m_pack_rule = @state.step(m_ready, RulesRuleSelected(sel)).0
  let m_def_tab = @state.step(m_pack_rule, RulesTabChosen(DefinitionTab)).0
  let def_target = try! @app.WireRuleDefinitionTarget::rule(
    policy="root:rules/decisions.yaml",
    name="decision-needs-owner",
  )
  let yaml_reply : @app.WireRuleDefinitionReply = Source(
    kind=YamlRulePack,
    language=Yaml,
    source="  - name: decision-needs-owner\n    severity: warn\n    require: { fields: [owner] }",
    path=Some("rules/decisions.yaml"),
    span=Some(try! @app.WireLineSpan(start_line=3, end_line=5)),
    digest=Some("fnv1a64:0123456789abcdef"),
    note=None,
  )
  let m_def_ready = @state.step(
      m_def_tab,
      RuleDefinitionRead(ws_id, def_target, 1, yaml_reply),
    ).0
  let def_html = @knowledge.view(m_def_ready, ws, @cmd.Emit(_ => @cmd.none)).canvas.render_to_string()
  assert_true(def_html.contains("id=\"mc-rules-tab-definition\""))
  assert_true(def_html.contains("rules/decisions.yaml"))
  assert_true(def_html.contains("lines 3–5"))
  assert_true(def_html.contains("mc-code-viewer"))
  assert_true(def_html.contains("YAML"))
  assert_true(
    def_html.contains("id=\"\{@state.rules_definition_copy_id(def_target)}\""),
  )

  // Gate policy (`root:mc.gates`) -> Gate | Definition tabs render Rego code viewer with sanitized copy ID!
  let m_gates = @state.step(
      m_ready,
      RulesPolicyChosen(Policy(try! @state.PolicyKey("root:mc.gates"))),
    ).0
  let m_gate_def = @state.step(m_gates, RulesGateTabChosen(GateDefinitionTab)).0
  let gate_target = try! @app.WireRuleDefinitionTarget::gate(
    name="Error Findings",
  )
  let gate_reply : @app.WireRuleDefinitionReply = Source(
    kind=BuiltInRego,
    language=Rego,
    source="default error_findings_ok := false\nerror_findings_ok if { input.error_findings == 0 }",
    path=None,
    span=Some(try! @app.WireLineSpan(start_line=12, end_line=15)),
    digest=Some("fnv1a64:fedcba9876543210"),
    note=Some("Built-in mc.gates Rego policy"),
  )
  let m_gate_ready = @state.step(
      m_gate_def,
      RuleDefinitionRead(ws_id, gate_target, 1, gate_reply),
    ).0
  let gate_html = @knowledge.view(m_gate_ready, ws, @cmd.Emit(_ => @cmd.none)).canvas.render_to_string()
  assert_true(gate_html.contains("id=\"mc-rules-gate-tab-definition\""))
  assert_true(gate_html.contains("mc.gates"))
  assert_true(gate_html.contains("lines 12–15"))
  assert_true(gate_html.contains("Rego"))
  let gate_copy_id = @state.rules_definition_copy_id(gate_target)
  assert_false(gate_copy_id.contains(" "))
  assert_true(gate_html.contains("id=\"\{gate_copy_id}\""))
}
