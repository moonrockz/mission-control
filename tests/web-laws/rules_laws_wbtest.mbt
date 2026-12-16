// Property-based domain laws for the Rules view projection, selection, and
// generation ordering (TEST-1, Task 5.3).

///|
#derive(Debug)
priv struct GeneratedRuleSpec {
  policy_index : Int32
  name_index : Int32
  state_kind : Int32 // 0 = Active, 1 = TurnedOff, 2 = Replaced
  weight_code : Int32 // 0 = 0, 1 = 0.25, 2 = 0.5, 3 = 5, 4 = 12
  step_mask : Int32 // bitmask of generated step changes
}

///|
#derive(Debug)
priv struct GeneratedPlanSample {
  rules : Array[GeneratedRuleSpec]
  choice_index : Int32 // 0 = AllRules, 1..=N = policy index
  filter_index : Int32 // 0..=4
  select_index : Int32 // index into plan rules before filter/reply
  gen_current : Int32 // 2..=6 so 1..<gen_current is always non-empty
  gen_stale_delta : Int32 // offset into 1..<gen_current
  use_bundle_scope : Bool // false = PolicyRoot, true = Bundle(design)
}

///|
impl @quickcheck.Arbitrary for GeneratedRuleSpec with fn arbitrary(_size, rs) {
  let a = rs.split().next_uint64()
  let b = rs.split().next_uint64()
  {
    policy_index: (a % 5UL).to_int(),
    name_index: ((a >> 8) % 24UL).to_int(),
    state_kind: ((a >> 16) % 3UL).to_int(),
    weight_code: (b % 5UL).to_int(),
    step_mask: ((b >> 8) % 64UL).to_int(),
  }
}

///|
impl @quickcheck.Arbitrary for GeneratedPlanSample with fn arbitrary(size, rs) {
  let count_bound = if size < 1 { 1 } else if size > 12 { 12 } else { size }
  let r0 = rs.split().next_uint64()
  let count = (r0 % (count_bound + 1).to_uint64()).to_int()
  let rules : Array[GeneratedRuleSpec] = []
  for _ in 0..<count {
    rules.push(@quickcheck.Arbitrary::arbitrary(size, rs.split()))
  }
  let r1 = rs.split().next_uint64()
  let r2 = rs.split().next_uint64()
  {
    rules,
    choice_index: (r1 % 7UL).to_int(),
    filter_index: ((r1 >> 8) % 5UL).to_int(),
    select_index: ((r1 >> 16) % 16UL).to_int(),
    gen_current: (r2 % 5UL + 2UL).to_int(),
    gen_stale_delta: ((r2 >> 8) % 5UL).to_int(),
    use_bundle_scope: ((r2 >> 16) & 1UL) == 1UL,
  }
}

///|
impl @shrink.Shrink for GeneratedPlanSample with fn shrink(self) {
  let out : Array[GeneratedPlanSample] = []
  if !self.rules.is_empty() {
    let shorter = self.rules.copy()
    shorter.pop() |> ignore
    out.push({ ..self, rules: shorter, })
  }
  if self.choice_index > 0 {
    out.push({ ..self, choice_index: 0, })
  }
  if self.filter_index > 0 {
    out.push({ ..self, filter_index: 0, })
  }
  out.iter()
}

///|
fn law_decimal(code : Int32) -> @numerics.Decimal {
  let text = match code {
    0 => "0"
    1 => "0.25"
    2 => "0.5"
    3 => "5"
    _ => "12"
  }
  try! @numerics.Decimal(text)
}

///|
fn law_filter(idx : Int32) -> @state.RuleFilter {
  match idx % 5 {
    0 => AnyRule
    1 => ScoringRules
    2 => ChangedRules
    3 => WithDefinitionRules
    _ => InactiveRules
  }
}

///|
fn law_build_plan(
  sample : GeneratedPlanSample,
) -> (@app.WorkspaceRulePlan, @state.PolicyChoice) {
  let bundle_src = try! @app.SourceId("urn:mc:src:design-11111111")
  let policy_keys : Array[String] = [
    "root:advisory", "root:openspec", "root:rules/decisions.yaml", "root:merge",
    "bundle:urn:mc:src:design-11111111:rules/team-design.yaml",
  ]
  let policies : Array[@app.WirePolicy] = [
    {
      key: "root:mission-control.toml",
      name: "mission-control.toml",
      kind: Configuration,
      layer: PolicyRoot,
      declared_rule_count: 0,
      change_count: Some(0),
      files: Some(["mission-control.toml"]),
      rules_can_have_weight: false,
      replaces_scoring: [],
      in_root_plan: true,
      in_bundle_plans: [bundle_src],
      file: None,
    },
    {
      key: policy_keys[0],
      name: "advisory",
      kind: BuiltInRuleSet,
      layer: PolicyRoot,
      declared_rule_count: 3,
      change_count: None,
      files: None,
      rules_can_have_weight: true,
      replaces_scoring: [],
      in_root_plan: true,
      in_bundle_plans: [bundle_src],
      file: None,
    },
    {
      key: policy_keys[1],
      name: "openspec",
      kind: Profile,
      layer: PolicyRoot,
      declared_rule_count: 3,
      change_count: None,
      files: None,
      rules_can_have_weight: true,
      replaces_scoring: [],
      in_root_plan: true,
      in_bundle_plans: [bundle_src],
      file: None,
    },
    {
      key: policy_keys[2],
      name: "rules/decisions.yaml",
      kind: RulePack,
      layer: PolicyRoot,
      declared_rule_count: 2,
      change_count: None,
      files: None,
      rules_can_have_weight: true,
      replaces_scoring: [],
      in_root_plan: true,
      in_bundle_plans: [bundle_src],
      file: None,
    },
    {
      key: policy_keys[3],
      name: "merge",
      kind: MergeRules,
      layer: PolicyRoot,
      declared_rule_count: 4,
      change_count: None,
      files: None,
      rules_can_have_weight: false,
      replaces_scoring: [],
      in_root_plan: true,
      in_bundle_plans: [bundle_src],
      file: None,
    },
    {
      key: policy_keys[4],
      name: "rules/team-design.yaml",
      kind: RulePack,
      layer: BundleLayer(label="design"),
      declared_rule_count: 2,
      change_count: None,
      files: None,
      rules_can_have_weight: false,
      replaces_scoring: [],
      in_root_plan: false,
      in_bundle_plans: [bundle_src],
      file: None,
    },
  ]
  let rules : Array[@app.WirePlannedRule] = []
  let used_names : Map[String, Bool] = Map([])
  for i, spec in sample.rules {
    let p_idx = spec.policy_index % policy_keys.length()
    let p_key = policy_keys[p_idx]
    let raw_name = "rule-\{spec.name_index}-\{i}"
    if used_names.contains(raw_name) {
      continue
    }
    used_names[raw_name] = true
    let is_merge = p_idx == 3
    let is_bundle = p_idx == 4
    let defined_in : @app.WireRuleLayer = if is_bundle {
      BundleLayer(label="design")
    } else {
      PolicyRoot
    }
    let state : @app.WireRuleState = match spec.state_kind % 3 {
      0 => Active
      1 => TurnedOff(by=PolicyRoot)
      _ => Replaced(by="other-rule")
    }
    let weight = if is_merge || is_bundle {
      @numerics.Decimal::zero()
    } else {
      law_decimal(spec.weight_code)
    }
    let root_changes : Array[@app.WireStepChange] = []
    let bundle_changes : Array[@app.WireStepChange] = []
    let m = spec.step_mask
    if (m & 1) != 0 {
      root_changes.push({
        change: SetSeverity(severity=Error),
        source: Setting(file="mission-control.toml", key="kb.severity"),
        result: Applied,
      })
    }
    if (m & 2) != 0 {
      root_changes.push({
        change: MarkOverridable,
        source: Default(source="advisory"),
        result: Applied,
      })
    }
    if (m & 4) != 0 {
      root_changes.push({
        change: PermitLowerFacts,
        source: RuleDefinition(source="rules/decisions.yaml"),
        result: Applied,
      })
    }
    if (m & 8) != 0 {
      bundle_changes.push({
        change: Replaces(rule="target-rule"),
        source: RuleDefinition(source="rules/team-design.yaml"),
        result: Refused(NotOverridable),
      })
    }
    if (m & 16) != 0 {
      bundle_changes.push({
        change: ReplacedBy(rule="replacer-rule"),
        source: RuleDefinition(source="rules/team-design.yaml"),
        result: Applied,
      })
    }
    if (m & 32) != 0 {
      bundle_changes.push({
        change: SetWeight(weight=law_decimal(3)),
        source: Setting(file="design/index.md", key="x-mission-control.weight"),
        result: Refused(NoWeightAtRoot),
      })
    }
    let steps : ReadOnlyArray[@app.WireLayerStep] = [
      {
        layer: PolicyRoot,
        changes: ReadOnlyArray::from_array(root_changes[:]),
      },
      {
        layer: BundleLayer(label="design"),
        changes: ReadOnlyArray::from_array(bundle_changes[:]),
      },
    ]
    rules.push({
      name: raw_name,
      description: Some("Rule \{raw_name}"),
      policy: p_key,
      defined_in,
      default_severity: Warning,
      severity: if (m & 1) != 0 {
        Error
      } else {
        Warning
      },
      severity_layer: if (m & 1) != 0 {
        Some(PolicyRoot)
      } else {
        None
      },
      default_weight: weight,
      weight,
      weight_layer: None,
      state,
      overridable: (m & 2) != 0,
      counted: if is_merge {
        MergeDecisions
      } else {
        TrustedBy(defined_in)
      },
      scope_history: [],
      selector_text: None,
      check_text: "Check in code",
      definition_kind: if p_key.contains(".yaml") {
        Some(YamlRulePack)
      } else {
        None
      },
      steps,
      finding_count: 0,
      findings: [],
    })
  }
  let plan : @app.WorkspaceRulePlan = {
    scope: Bundle(source=bundle_src),
    bundles: [
      {
        source: bundle_src,
        location: "design",
        label: "design",
        has_layer: true,
      },
    ],
    policies: ReadOnlyArray::from_array(policies[:]),
    rules: ReadOnlyArray::from_array(rules[:]),
    gates: { digest: "fnv1a64:0123456789abcdef", gates: [], },
    problems: [],
    completeness: Complete,
  }
  let choice : @state.PolicyChoice = match sample.choice_index % 7 {
    0 => AllRules
    i => Policy(try! @state.PolicyKey(policies[i - 1].key))
  }
  (plan, choice)
}

///|
test "law: chip counts match row counts, Scoring/Changed predicates, and merge order" {
  @expect.for_all(
    (sample : GeneratedPlanSample) => {
      let (plan, choice) = law_build_plan(sample)
      let all_proj = @state.project_rule_list(plan, choice, AnyRule)
      let scoring_proj = @state.project_rule_list(plan, choice, ScoringRules)
      let changed_proj = @state.project_rule_list(plan, choice, ChangedRules)
      let with_def_proj = @state.project_rule_list(
        plan,
        choice,
        WithDefinitionRules,
      )
      let inactive_proj = @state.project_rule_list(plan, choice, InactiveRules)
      // Index of each rule in plan.rules (the canonical merge order).
      let order_of = (rule : @app.WirePlannedRule) => {
        let mut found = -1
        for i, r in plan.rules {
          if r.policy == rule.policy && r.name == rule.name {
            found = i
            break
          }
        }
        found
      }
      let is_in_merge_order = (rows : ReadOnlyArray[@app.WirePlannedRule]) => {
        let mut prev = -1
        for r in rows {
          let idx = order_of(r)
          if idx <= prev {
            return false
          }
          prev = idx
        }
        true
      }
      let expected_changed = (rule : @app.WirePlannedRule) => {
        let mut has = false
        for step in rule.steps {
          for sc in step.changes {
            if sc.source is Setting(..) ||
              sc.change is (Replaces(..) | ReplacedBy(..)) {
              has = true
            }
          }
        }
        has
      }
      @expect.expect_all(s => {
        // 1. Chip count equals the number of rows shown by that chip.
        s.expect(all_proj.counts.all).to_equal(all_proj.rows.length())
        s.expect(all_proj.counts.scoring).to_equal(scoring_proj.rows.length())
        s.expect(all_proj.counts.changed).to_equal(changed_proj.rows.length())
        s
        .expect(all_proj.counts.with_definition)
        .to_equal(with_def_proj.rows.length())
        s.expect(all_proj.counts.inactive).to_equal(inactive_proj.rows.length())
        // All five projections report identical chip counts for the same choice.
        s.expect(scoring_proj.counts).to_equal(all_proj.counts)
        s.expect(changed_proj.counts).to_equal(all_proj.counts)
        s.expect(with_def_proj.counts).to_equal(all_proj.counts)
        s.expect(inactive_proj.counts).to_equal(all_proj.counts)
        // 2. Scoring rows are exactly active rules with effective weight > 0.
        for r in scoring_proj.rows {
          s
          .expect(r.state is Active && r.weight > @numerics.Decimal::zero())
          .to_equal(true)
        }
        for r in all_proj.rows {
          let in_scoring = scoring_proj.rows
            .iter()
            .any(sr => sr.policy == r.policy && sr.name == r.name)
          s
          .expect(in_scoring)
          .to_equal(r.state is Active && r.weight > @numerics.Decimal::zero())
        }
        // 3. Changed rows are exactly rules with a Setting change or replacement.
        for r in all_proj.rows {
          let in_changed = changed_proj.rows
            .iter()
            .any(cr => cr.policy == r.policy && cr.name == r.name)
          s.expect(in_changed).to_equal(expected_changed(r))
        }
        // 3b. WithDefinition rows are exactly rules with `definition_kind is Some(_)`.
        for r in all_proj.rows {
          let in_with_def = with_def_proj.rows
            .iter()
            .any(dr => dr.policy == r.policy && dr.name == r.name)
          s.expect(in_with_def).to_equal(r.definition_kind is Some(_))
        }
        // 4. Every projection preserves merge order.
        s.expect(is_in_merge_order(all_proj.rows)).to_equal(true)
        s.expect(is_in_merge_order(scoring_proj.rows)).to_equal(true)
        s.expect(is_in_merge_order(changed_proj.rows)).to_equal(true)
        s.expect(is_in_merge_order(with_def_proj.rows)).to_equal(true)
        s.expect(is_in_merge_order(inactive_proj.rows)).to_equal(true)
      })
    },
    count=160,
    max_size=12,
    max_shrinks=50,
    seed=2026120802UL,
  )
}

///|
fn open_rules_model_for_law() -> (@state.Model, @app.WorkspaceId) {
  let pid = try! @app.ProjectId("urn:mc:proj:p-00000001")
  let ws_id = try! @app.WorkspaceId("urn:mc:ws:w-00000001")
  let proj : @app.Project = {
    id: pid,
    name: "demo",
    title: try! @app.ProjectTitle("demo"),
    caption: None,
    demo: false,
    registration: None,
    parent: None,
    path: "/code/demo",
    folder: Present,
    backend: @app.BackendId::folder(),
    added: @app.UnixMillis::zero(),
    opened: None,
  }
  let ws : @app.Workspace = {
    id: ws_id,
    name: try! @app.WorkspaceName("main"),
    path: "/code/demo",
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
  let msgs : Array[@state.Msg] = [
    ConnectionChanged(Connected),
    ProjectsListed([proj]),
    HashChanged(WorkspaceRoute(pid, ws_id)),
    WorkspacesListed(
      pid,
      Populated(try! @app.WorkspaceSet([ws], default_id=ws_id)),
    ),
    ActionChosen(SetKnowledgeView(Rules)),
  ]
  for msg in msgs {
    model = @state.step(model, msg).0
  }
  (model, ws_id)
}

///|
test "law: selected rule is always a visible row or list is empty, and older generation reply changes no model" {
  @expect.for_all(
    (sample : GeneratedPlanSample) => {
      let (plan, choice) = law_build_plan(sample)
      let bundle_src = try! @app.SourceId("urn:mc:src:design-11111111")
      let target_scope : @app.WireRuleScope = if sample.use_bundle_scope {
        Bundle(source=bundle_src)
      } else {
        PolicyRoot
      }
      let scoped_plan : @app.WorkspaceRulePlan = {
        ..plan,
        scope: target_scope,
      }
      let (base, ws_id) = open_rules_model_for_law()
      // Move to `target_scope` (starts generation 1 for that scope) and drive
      // generation to `sample.gen_current` via Refresh requests.
      let mut model = if sample.use_bundle_scope {
        @state.step(base, RulesScopeChosen(target_scope)).0
      } else {
        base
      }
      for _ in 1..<sample.gen_current {
        model = @state.step(model, RulesRefreshRequested).0
      }
      // Deliver current generation reply for `target_scope`.
      let (after_reply, _) = @state.step(
        model,
        RulePlanRead(ws_id, target_scope, sample.gen_current, Plan(scoped_plan)),
      )
      // Select a policy choice that stays in `target_scope`.
      let bundle_pack_key = try! @state.PolicyKey(
        "bundle:urn:mc:src:design-11111111:rules/team-design.yaml",
      )
      let scoped_choice : @state.PolicyChoice = match choice {
        Policy(pk) =>
          match
            scoped_plan.policies.iter().find_first(p => p.key == pk.as_str()) {
            Some(p) if @state.target_scope_for_policy(
                scoped_plan, p, target_scope,
              ) ==
              target_scope => Policy(pk)
            _ =>
              if sample.use_bundle_scope && sample.choice_index % 2 == 1 {
                Policy(bundle_pack_key)
              } else {
                AllRules
              }
          }
        AllRules => AllRules
      }
      let (after_policy, _) = @state.step(
        after_reply,
        RulesPolicyChosen(scoped_choice),
      )
      // Exercise `sample.select_index` via `RulesRuleSelected` before filtering.
      let unfiltered = @state.project_rule_list(
        scoped_plan,
        scoped_choice,
        AnyRule,
      )
      let (after_select, picked_rule) : (@state.Model, @state.SelectedRule?) = if !unfiltered.rows.is_empty() {
        let pick_idx = sample.select_index % unfiltered.rows.length()
        match @state.SelectedRule::of_rule(unfiltered.rows[pick_idx]) {
          Some(sel) =>
            (@state.step(after_policy, RulesRuleSelected(sel)).0, Some(sel))
          None => (after_policy, None)
        }
      } else {
        (after_policy, None)
      }
      let filter = law_filter(sample.filter_index)
      let (after_filter, _) = @state.step(
        after_select,
        RulesFilterChosen(filter),
      )
      let proj = @state.project_rule_list(scoped_plan, scoped_choice, filter)
      // Now send a stale reply with positive generation strictly in `1..<sample.gen_current`.
      let stale_gen = if sample.gen_current <= 1 {
        0
      } else {
        1 + sample.gen_stale_delta % (sample.gen_current - 1)
      }
      let stale_plan : @app.WorkspaceRulePlan = {
        ..scoped_plan,
        rules: [],
        problems: [File(path="stale.yaml", reason="stale")],
      }
      let (after_stale, stale_fx) = @state.step(
        after_filter,
        RulePlanRead(ws_id, target_scope, stale_gen, Plan(stale_plan)),
      )
      @expect.expect_all(s => {
        s.expect(after_filter.rule_plans.scope).to_equal(target_scope)
        s
        .expect(stale_gen >= 1 && stale_gen < sample.gen_current)
        .to_equal(true)
        // 4. Selected rule is a row of the visible list, or the list is empty;
        //    and if the pre-filter selected rule survived the filter, it stays selected.
        if proj.rows.is_empty() {
          s.expect(after_filter.rule_plans.selected_rule).to_equal(None)
        } else {
          let is_member = match after_filter.rule_plans.selected_rule {
            Some(sr) => proj.rows.iter().any(r => sr.matches(r))
            None => false
          }
          s.expect(is_member).to_equal(true)
          if picked_rule is Some(picked) &&
            proj.rows.iter().any(r => picked.matches(r)) {
            s
            .expect(after_filter.rule_plans.selected_rule)
            .to_equal(Some(picked))
          }
        }
        // 5. Older generation reply changes no model and emits no effects.
        s.expect(after_stale).to_equal(after_filter)
        s.expect(stale_fx.length()).to_equal(0)
      })
    },
    count=120,
    max_size=10,
    max_shrinks=40,
    seed=2026120803UL,
  )
}

///|
#derive(Debug)
priv struct GeneratedDefinitionSample {
  is_gate : Bool
  start_line : Int32
  line_delta : Int32
  is_rego : Bool
  stale_delta : Int32
}

///|
impl @quickcheck.Arbitrary for GeneratedDefinitionSample with fn arbitrary(
  _size,
  rs,
) {
  let a = rs.split().next_uint64()
  let b = rs.split().next_uint64()
  {
    is_gate: (a & 1UL) == 1UL,
    start_line: ((a >> 4) % 500UL + 1UL).to_int(),
    line_delta: ((a >> 16) % 80UL).to_int(),
    is_rego: (b & 1UL) == 1UL,
    stale_delta: ((b >> 4) % 4UL + 1UL).to_int(),
  }
}

///|
impl @shrink.Shrink for GeneratedDefinitionSample with fn shrink(self) {
  let out : Array[GeneratedDefinitionSample] = []
  if self.start_line > 1 {
    out.push({ ..self, start_line: 1, })
  }
  if self.line_delta > 0 {
    out.push({ ..self, line_delta: 0, })
  }
  out.iter()
}

///|
test "law: WireRuleDefinition codecs round-trip and stale RuleDefinitionRead replies are ignored" {
  @expect.for_all(
    (sample : GeneratedDefinitionSample) => {
      let target : @app.WireRuleDefinitionTarget = if sample.is_gate {
        try! @app.WireRuleDefinitionTarget::gate(name="Scorecard Floor")
      } else {
        try! @app.WireRuleDefinitionTarget::rule(
          policy="root:pack:rules/decisions.yaml",
          name="decision-needs-owner",
        )
      }
      let span = try! @app.WireLineSpan(
        start_line=sample.start_line,
        end_line=sample.start_line + sample.line_delta,
      )
      let reply : @app.WireRuleDefinitionReply = Source(
        kind=if sample.is_gate {
          BuiltInRego
        } else if sample.is_rego {
          RegoPolicy
        } else {
          YamlRulePack
        },
        language=if sample.is_gate || sample.is_rego { Rego } else { Yaml },
        source="rule_body",
        path=if sample.is_gate { None } else { Some("rules/decisions.yaml") },
        span=Some(span),
        digest=Some("fnv1a64:0123456789abcdef"),
        note=None,
      )
      let target_rt : @app.WireRuleDefinitionTarget = try! @json.from_json(
        target.to_json(),
      )
      let span_rt : @app.WireLineSpan = try! @json.from_json(span.to_json())
      let reply_rt : @app.WireRuleDefinitionReply = try! @json.from_json(
        reply.to_json(),
      )
      // Stale generation discard law for RuleDefinitionRead.
      let (m0, ws_id) = open_rules_model_for_law()
      let (m_stale, fx_stale) = @state.step(
        m0,
        RuleDefinitionRead(ws_id, target, sample.stale_delta, reply),
      )
      @expect.expect_all(s => {
        s.expect(target_rt).to_equal(target)
        s.expect(span_rt).to_equal(span)
        s.expect(reply_rt).to_equal(reply)
        s
        .expect(
          @state.rules_definition_copy_id(target).contains(" "),
          label="sanitized copy id has no spaces",
        )
        .to_equal(false)
        // Without a matching in-flight generation (current is 0), any positive
        // generation reply is discarded without mutating state.
        s.expect(m_stale).to_equal(m0)
        s.expect(fx_stale.length()).to_equal(0)
      })
    },
    count=120,
    max_size=10,
    max_shrinks=30,
    seed=2026121201UL,
  )
}
