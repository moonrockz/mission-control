///|
fn non_neg_mod(x : Int32, m : Int32) -> Int32 {
  let r = x % m
  if r < 0 {
    r + m
  } else {
    r
  }
}

///|
fn make_desc(
  provider : String,
  id : String,
  family : String?,
  version : String?,
) -> @agents_core.ModelDescriptor raise {
  let p = @agents_core.ProviderId(provider)
  let m = @agents_core.ModelName(id)
  match (family, version) {
    (Some(f), Some(v)) =>
      @agents_core.ModelDescriptor(
        provider=p,
        id=m,
        family=@agents_core.ModelFamily(f),
        version=@agents_core.ModelVersion(v),
      )
    (Some(f), None) =>
      @agents_core.ModelDescriptor(
        provider=p,
        id=m,
        family=@agents_core.ModelFamily(f),
      )
    (None, Some(v)) =>
      @agents_core.ModelDescriptor(
        provider=p,
        id=m,
        version=@agents_core.ModelVersion(v),
      )
    (None, None) => @agents_core.ModelDescriptor::from_raw(provider=p, id=m)
  }
}

///|
fn universe_descriptors() -> Array[@agents_core.ModelDescriptor] raise {
  [
    make_desc("claude", "claude-sonnet-4.6", Some("claude"), Some("4.6")),
    make_desc("claude", "claude-opus-4.6", Some("claude"), Some("4.6")),
    make_desc("claude", "claude-haiku-4.5", Some("claude"), Some("4.5")),
    make_desc("codex", "gpt-5.4", Some("gpt"), Some("5.4")),
    make_desc("codex", "gpt-5-preview", Some("gpt"), Some("5.0-preview")),
    make_desc("codex", "gpt-4o-mini", Some("gpt"), Some("4o")),
    make_desc("gemini", "gemini-2.5-pro", Some("gemini"), Some("2.5")),
    make_desc("custom", "local-proxy", None, None),
  ]
}

///|
#derive(Debug)
priv struct PolicyScenarioSeed {
  catalog_mask : Int32
  perm_seed : Int32
  avail_mask : Int32
  ws_allow_idx : Int32
  ws_exclude_idx : Int32
  wf1_allow_idx : Int32
  wf2_exclude_idx : Int32
  stage_exclude_idx : Int32
  run1_exclude_idx : Int32
  run2_allow_idx : Int32
  default_idx : Int32
}

///|
impl @quickcheck.Arbitrary for PolicyScenarioSeed with fn arbitrary(size, state) {
  let g = () => @quickcheck.Arbitrary::arbitrary(size, state)
  {
    catalog_mask: non_neg_mod(g(), 255) + 1,
    perm_seed: non_neg_mod(g(), 10000),
    avail_mask: non_neg_mod(g(), 256),
    ws_allow_idx: non_neg_mod(g(), 5),
    ws_exclude_idx: non_neg_mod(g(), 5),
    wf1_allow_idx: non_neg_mod(g(), 5),
    wf2_exclude_idx: non_neg_mod(g(), 5),
    stage_exclude_idx: non_neg_mod(g(), 5),
    run1_exclude_idx: non_neg_mod(g(), 5),
    run2_allow_idx: non_neg_mod(g(), 5),
    default_idx: non_neg_mod(g(), 10),
  }
}

///|
impl @shrink.Shrink for PolicyScenarioSeed with fn shrink(self) {
  if self.catalog_mask == 1 && self.ws_allow_idx == 0 {
    Iter::empty()
  } else {
    Iter::singleton({
      catalog_mask: 1,
      perm_seed: 0,
      avail_mask: 1,
      ws_allow_idx: 0,
      ws_exclude_idx: 0,
      wf1_allow_idx: 0,
      wf2_exclude_idx: 0,
      stage_exclude_idx: 0,
      run1_exclude_idx: 0,
      run2_allow_idx: 0,
      default_idx: 0,
    })
  }
}

///|
fn pick_matcher(idx : Int32) -> Array[@model_policy.ModelMatcher] raise {
  match idx {
    0 => []
    1 => [@model_policy.ModelMatcher(provider="claude")]
    2 => [@model_policy.ModelMatcher(family="gpt")]
    3 => [@model_policy.ModelMatcher(id="*-preview*")]
    _ =>
      [
        @model_policy.ModelMatcher(provider="claude"),
        @model_policy.ModelMatcher(provider="codex"),
      ]
  }
}

///|
fn build_catalog_subset(
  mask : Int32,
  perm_seed : Int32,
) -> Array[@agents_core.ModelDescriptor] raise {
  let all = universe_descriptors()
  let picked : Array[@agents_core.ModelDescriptor] = []
  for i in 0..<all.length() {
    if ((mask >> i) & 1) == 1 {
      picked.push(all[i])
    }
  }
  if picked.is_empty() {
    picked.push(all[0])
  }
  // Deterministic Fisher-Yates shuffle from perm_seed.
  let mut s = perm_seed
  let mut i = picked.length() - 1
  while i > 0 {
    s = (s * 1103515245 + 12345) & 0x7FFF_FFFF
    let j = s % (i + 1)
    let tmp = picked[i]
    picked[i] = picked[j]
    picked[j] = tmp
    i -= 1
  }
  picked
}

///|
fn build_availability(
  mask : Int32,
) -> Array[@model_policy.ExactModelSelector] raise {
  let all = universe_descriptors()
  let out : Array[@model_policy.ExactModelSelector] = []
  for i in 0..<all.length() {
    if ((mask >> i) & 1) == 1 {
      out.push(
        @model_policy.ExactModelSelector(
          provider=all[i].provider(),
          id=all[i].id(),
        ),
      )
    }
  }
  out
}

///|
fn build_default(idx : Int32) -> @model_policy.ExactModelSelector? raise {
  let all = universe_descriptors()
  if idx < all.length() {
    Some(
      @model_policy.ExactModelSelector(
        provider=all[idx].provider(),
        id=all[idx].id(),
      ),
    )
  } else if idx == all.length() {
    Some(
      @model_policy.ExactModelSelector(
        provider=@agents_core.ProviderId("codex"),
        id=@agents_core.ModelName("unknown-model"),
      ),
    )
  } else {
    None
  }
}

///|
fn build_stack(seed : PolicyScenarioSeed) -> @model_policy.PolicyStack raise {
  let def = build_default(seed.default_idx)
  let ws_policy = match def {
    Some(d) =>
      @model_policy.LevelPolicy(
        default_model=d,
        allow=pick_matcher(seed.ws_allow_idx)[:],
        exclude=pick_matcher(seed.ws_exclude_idx)[:],
      )
    None =>
      @model_policy.LevelPolicy(
        allow=pick_matcher(seed.ws_allow_idx)[:],
        exclude=pick_matcher(seed.ws_exclude_idx)[:],
      )
  }
  @model_policy.PolicyStack(
    workspace=@model_policy.PolicyLayer(
      layer_id=@model_policy.LayerId("ws"),
      policy=ws_policy,
    ),
    workflow_chain=[
      @model_policy.PolicyLayer(
        layer_id=@model_policy.LayerId("wf-outer"),
        policy=@model_policy.LevelPolicy(
          allow=pick_matcher(seed.wf1_allow_idx)[:],
        ),
      ),
      @model_policy.PolicyLayer(
        layer_id=@model_policy.LayerId("wf-inner"),
        policy=@model_policy.LevelPolicy(
          exclude=pick_matcher(seed.wf2_exclude_idx)[:],
        ),
      ),
    ],
    stage=@model_policy.PolicyLayer(
      layer_id=@model_policy.LayerId("stage-1"),
      policy=@model_policy.LevelPolicy(
        exclude=pick_matcher(seed.stage_exclude_idx)[:],
      ),
    ),
    run_chain=[
      @model_policy.PolicyLayer(
        layer_id=@model_policy.LayerId("run-parent"),
        policy=@model_policy.LevelPolicy(
          exclude=pick_matcher(seed.run1_exclude_idx)[:],
        ),
      ),
      @model_policy.PolicyLayer(
        layer_id=@model_policy.LayerId("run-child"),
        policy=@model_policy.LevelPolicy(
          allow=pick_matcher(seed.run2_allow_idx)[:],
        ),
      ),
    ],
  )
}

///|
test "law: monotonic narrowing across chains, catalog-order independence, and audit JSON round-trip" {
  @expect.for_all(count=60, max_size=20, seed=2026121101, (
    scenario : PolicyScenarioSeed,
  ) => {
    let subset_a = build_catalog_subset(
      scenario.catalog_mask,
      scenario.perm_seed,
    )
    let subset_b = build_catalog_subset(
      scenario.catalog_mask,
      scenario.perm_seed + 7919,
    )
    let cat_a = @model_policy.ModelCatalog(subset_a[:])
    let cat_b = @model_policy.ModelCatalog(subset_b[:])
    let avail = build_availability(scenario.avail_mask)
    let stack = build_stack(scenario)

    let out_a = @model_policy.resolve_model(
      @model_policy.ResolutionRequest(catalog=cat_a, available=avail[:], stack~),
    )
    let out_b = @model_policy.resolve_model(
      @model_policy.ResolutionRequest(catalog=cat_b, available=avail[:], stack~),
    )

    let audit_a = out_a.audit()
    let json_a = @model_policy.encode_model_audit_record_string(audit_a)
    let json_b = @model_policy.encode_model_audit_record_string(out_b.audit())
    let decoded = @model_policy.decode_model_audit_record_string(json_a)

    // Verify monotonic non-increasing candidate counts across all 5 levels & inner layers.
    let mut prev = cat_a.length()
    let mut monotonic = true
    for entry in audit_a.trace() {
      match entry.status() {
        @model_policy.Evaluated(sum) => {
          if sum.candidates_before() != prev ||
            sum.candidates_after() > sum.candidates_before() {
            monotonic = false
          }
          let mut layer_prev = sum.candidates_before()
          for lt in sum.layer_traces() {
            if lt.candidates_before() != layer_prev ||
              lt.candidates_after() > lt.candidates_before() {
              monotonic = false
            }
            layer_prev = lt.candidates_after()
          }
          prev = sum.candidates_after()
        }
        _ => monotonic = false
      }
    }

    @expect.expect_all(s => {
      s.expect(cat_a).to_equal(cat_b)
      s.expect(out_a).to_equal(out_b)
      s.expect(json_a).to_equal(json_b)
      s.expect(decoded).to_equal(audit_a)
      s.expect(audit_a.trace().length()).to_equal(5)
      s.expect(monotonic).to_equal(true)
    })
  })
}

///|
test "law: check_narrowing_compatible agrees with resolve_model and enforces exclude-over-allow dominance" {
  @expect.for_all(count=50, max_size=20, seed=2026121102, (
    scenario : PolicyScenarioSeed,
  ) => {
    let cat = @model_policy.ModelCatalog(
      build_catalog_subset(scenario.catalog_mask, 0)[:],
    )
    let parent_policy = @model_policy.LevelPolicy(
      allow=pick_matcher(scenario.ws_allow_idx)[:],
      exclude=pick_matcher(scenario.ws_exclude_idx)[:],
    )
    let candidate_layer = @model_policy.LevelPolicy(
      allow=pick_matcher(scenario.run2_allow_idx)[:],
      exclude=pick_matcher(scenario.run1_exclude_idx)[:],
    )
    let ceiling = @model_policy.EffectiveCeiling::from_layers(cat, [
      parent_policy,
    ])

    let all_avail = @model_policy.all_catalog_available(cat)
    // Check exclude-over-allow dominance: no model excluded by parent_policy can be selected
    // even if candidate_layer sets it as default or allows it.
    let mut dominance_holds = true
    for excl in ceiling.excluded() {
      let sel = @model_policy.ExactModelSelector(
        provider=excl.provider(),
        id=excl.id(),
      )
      let child_trying_override = @model_policy.LevelPolicy(default_model=sel, allow=[
        @model_policy.ModelMatcher(
          provider=excl.provider().as_string(),
          id=excl.id().as_string(),
        ),
      ])
      let rejected_by_check = try {
        let _ = @model_policy.check_narrowing_compatible(
          ceiling, child_trying_override,
        )
        false
      } catch {
        @model_policy.ExcludedModelReallowed(..) => true
        _ => false
      }
      let res = @model_policy.resolve_model(
        @model_policy.ResolutionRequest(
          catalog=cat,
          available=all_avail[:],
          stack=@model_policy.PolicyStack(
            workspace=@model_policy.PolicyLayer(
              layer_id=@model_policy.LayerId("ws"),
              policy=parent_policy,
            ),
            run_chain=[
              @model_policy.PolicyLayer(
                layer_id=@model_policy.LayerId("run-child"),
                policy=child_trying_override,
              ),
            ],
          ),
        ),
      )
      if !rejected_by_check || !(res is @model_policy.Blocked(_)) {
        dominance_holds = false
      }
    }

    // When check_narrowing_compatible succeeds, every surviving candidate in the narrowed ceiling
    // can be selected when set as exact default, and no non-surviving candidate can be selected.
    let mut compat_equiv = true
    try
      @model_policy.check_narrowing_compatible(ceiling, candidate_layer)
    catch {
      _ => ()
    } noraise {
      narrowed =>
        for desc in cat.entries() {
          let sel = @model_policy.ExactModelSelector(
            provider=desc.provider(),
            id=desc.id(),
          )
          let res = @model_policy.resolve_model(
            @model_policy.ResolutionRequest(
              catalog=cat,
              available=all_avail[:],
              stack=@model_policy.PolicyStack(
                workspace=@model_policy.PolicyLayer(
                  layer_id=@model_policy.LayerId("ws"),
                  policy=parent_policy,
                ),
                run_chain=[
                  @model_policy.PolicyLayer(
                    layer_id=@model_policy.LayerId("run-update"),
                    policy=candidate_layer,
                  ),
                  @model_policy.PolicyLayer(
                    layer_id=@model_policy.LayerId("run-def"),
                    policy=@model_policy.LevelPolicy(default_model=sel),
                  ),
                ],
              ),
            ),
          )
          let in_narrowed = narrowed.surviving().contains(desc)
          let selected = res is @model_policy.Selected(_)
          if in_narrowed != selected {
            compat_equiv = false
          }
        }
    }

    @expect.expect_all(s => {
      s.expect(dominance_holds).to_equal(true)
      s.expect(compat_equiv).to_equal(true)
    })
  })
}

///|
#derive(Debug)
priv struct RawMetaCase {
  provider_idx : Int32
  id_suffix : Int32
  constrain_family : Bool
  constrain_version : Bool
}

///|
impl @quickcheck.Arbitrary for RawMetaCase with fn arbitrary(size, state) {
  let g = () => @quickcheck.Arbitrary::arbitrary(size, state)
  let b = () => @quickcheck.Arbitrary::arbitrary(size, state)
  let cf : Bool = b()
  let cv : Bool = if cf { b() } else { true }
  {
    provider_idx: non_neg_mod(g(), 3),
    id_suffix: non_neg_mod(g(), 100),
    constrain_family: cf,
    constrain_version: cv,
  }
}

///|
impl @shrink.Shrink for RawMetaCase with fn shrink(self) {
  if self.provider_idx == 0 && self.id_suffix == 0 {
    Iter::empty()
  } else {
    Iter::singleton({
      provider_idx: 0,
      id_suffix: 0,
      constrain_family: true,
      constrain_version: false,
    })
  }
}

///|
test "law: fail-closed None metadata is excluded when family/version is constrained and rejected by allow" {
  @expect.for_all(count=60, max_size=20, seed=2026121103, (tc : RawMetaCase) => {
    let provider = match tc.provider_idx {
      0 => "claude"
      1 => "codex"
      _ => "custom"
    }
    let raw = make_desc(provider, "raw-\{tc.id_suffix}", None, None)
    let matcher = match (tc.constrain_family, tc.constrain_version) {
      (true, true) => @model_policy.ModelMatcher(family="gpt", version="5.*")
      (true, false) => @model_policy.ModelMatcher(family="gpt")
      (false, true) => @model_policy.ModelMatcher(version="5.*")
      (false, false) => @model_policy.ModelMatcher(family="gpt")
    }
    @expect.expect_all(s => {
      s.expect(matcher.matches_allow(raw)).to_equal(false)
      s.expect(matcher.matches_exclude(raw)).to_equal(true)
    })
  })
}

///|
#derive(Debug)
priv struct GlobPair {
  pat_idx : Int32
  input_idx : Int32
}

///|
impl @quickcheck.Arbitrary for GlobPair with fn arbitrary(size, state) {
  let a : Int32 = @quickcheck.Arbitrary::arbitrary(size, state)
  let b : Int32 = @quickcheck.Arbitrary::arbitrary(size, state)
  { pat_idx: non_neg_mod(a, 6), input_idx: non_neg_mod(b, 8), }
}

///|
impl @shrink.Shrink for GlobPair with fn shrink(self) {
  if self.pat_idx == 0 && self.input_idx == 0 {
    Iter::empty()
  } else {
    Iter::singleton({ pat_idx: 0, input_idx: 0, })
  }
}

///|
test "law: YAML ModelMatcher glob semantics equal Rego glob.match across all targets" {
  let patterns = [
    "claude-{sonnet,opus}-4.*", "gpt-5*", "*-preview*", "gemini-?.?-pro", "claude-[hs]*-4.[56]",
    "*",
  ]
  let inputs = [
    "claude-sonnet-4.6", "claude-opus-4.5", "claude-haiku-4.5", "gpt-5.4", "gpt-5-preview",
    "gemini-2.5-pro", "gemini-2.5-flash", "custom-local-v1",
  ]
  let rego_mod = @rego.compile_sources([
    "package test_glob\nmatched if { glob.match(input.pat, null, input.val) }\n",
  ])
  @expect.for_all(count=60, max_size=20, seed=2026121104, (gp : GlobPair) => {
    let pat = patterns[gp.pat_idx]
    let val = inputs[gp.input_idx]
    let matcher = @model_policy.ModelMatcher(id=pat)
    let descriptor = make_desc("codex", val, None, None)
    let yaml_hit = matcher.matches_allow(descriptor)
    let rego_input = @rego_value.Value::string_object([
      ("pat", @rego_value.Value::String(pat)),
      ("val", @rego_value.Value::String(val)),
    ])
    let rego_hit = match
      @rego.eval_rule(
        rego_mod,
        ["test_glob", "matched"],
        input=Some(rego_input),
      ) {
      Some(@rego_value.Value::Bool(true)) => true
      _ => false
    }
    @expect.expect(yaml_hit).to_equal(rego_hit)
  })
}

///|
test "law: Rego never widens higher YAML exclusions, strict built-in errors fail closed, and aggregate budget bounds evaluation" {
  let cat = @model_policy.ModelCatalog(universe_descriptors()[:])
  let all_avail = @model_policy.all_catalog_available(cat)

  // 1. Rego allow := true never widens a workspace exclusion.
  let permissive_rego = @model_policy.RegoModelPolicy(
    "package mp\nallow := true\n",
  )
  let excluded_sel = @model_policy.ExactModelSelector(
    provider=@agents_core.ProviderId("codex"),
    id=@agents_core.ModelName("gpt-4o-mini"),
  )
  let non_widening = @model_policy.resolve_model(
    @model_policy.ResolutionRequest(
      catalog=cat,
      available=all_avail[:],
      stack=@model_policy.PolicyStack(
        workspace=@model_policy.PolicyLayer(
          layer_id=@model_policy.LayerId("ws"),
          policy=@model_policy.LevelPolicy(exclude=[
            @model_policy.ModelMatcher(provider="codex", id="gpt-4o-mini"),
          ]),
        ),
        step=@model_policy.PolicyLayer(
          layer_id=@model_policy.LayerId("step"),
          policy=@model_policy.LevelPolicy(
            default_model=excluded_sel,
            rego=permissive_rego,
          ),
        ),
      ),
    ),
  )

  // 2. Failing built-in in Rego deny rule always fails closed with BuiltinFailure.
  let div_zero_rego = @model_policy.RegoModelPolicy(
    "package mp\ndeny contains \"boom\" if { x := 1 / 0; x == 0 }\n",
  )
  let strict_fail = @model_policy.resolve_model(
    @model_policy.ResolutionRequest(
      catalog=cat,
      available=all_avail[:],
      stack=@model_policy.PolicyStack(
        stage=@model_policy.PolicyLayer(
          layer_id=@model_policy.LayerId("stage"),
          policy=@model_policy.LevelPolicy(rego=div_zero_rego),
        ),
      ),
    ),
  )

  // 3. Aggregate budget bounds total steps consumed across all candidates.
  let budget_limit = 100
  let bounded_outcome = @model_policy.resolve_model(
    @model_policy.ResolutionRequest(
      catalog=cat,
      available=all_avail[:],
      stack=@model_policy.PolicyStack(
        workspace=@model_policy.PolicyLayer(
          layer_id=@model_policy.LayerId("ws"),
          policy=@model_policy.LevelPolicy(rego=permissive_rego),
        ),
      ),
      step_budget=@rego_vm.StepBudget(budget_limit),
    ),
  )
  let mut total_steps = 0
  for entry in bounded_outcome.audit().trace() {
    match entry.status() {
      @model_policy.Evaluated(sum) => total_steps += sum.rego_steps_consumed()
      @model_policy.Blocked(sum) => total_steps += sum.rego_steps_consumed()
      @model_policy.NotEvaluated => ()
    }
  }

  @expect.expect_all(s => {
    s
    .expect(
      match non_widening {
        @model_policy.Blocked(i) =>
          i.reason()
          is @model_policy.DefaultExcluded(
            blocking_level=@model_policy.Workspace,
            ..
          )
        _ => false
      },
    )
    .to_equal(true)
    s
    .expect(
      match strict_fail {
        @model_policy.Blocked(i) =>
          i.reason()
          is @model_policy.RegoEvaluationError(
            level=@model_policy.Stage,
            detail=@model_policy.BuiltinFailure(..),
          )
        _ => false
      },
    )
    .to_equal(true)
    s.expect(total_steps <= budget_limit).to_equal(true)
  })
}

///|
test "law: hostile pattern limits fail closed without stack exhaustion" {
  let too_long = "a".repeat(257)
  let too_deep_glob = "{".repeat(17) + "a" + "}".repeat(17)
  let too_deep_re = "(".repeat(17) + "a" + ")".repeat(17)
  let too_large_nfa = "((a{20}){20}){20}"

  let e1 = try {
    let _ = @pattern.GlobPattern::compile(too_long)
    false
  } catch {
    @pattern.PatternTooLong(max_bytes=256, actual_bytes=257) => true
    _ => false
  }
  let e2 = try {
    let _ = @pattern.GlobPattern::compile(too_deep_glob)
    false
  } catch {
    @pattern.NestingTooDeep(max_depth=16) => true
    _ => false
  }
  let e3 = try {
    let _ = @pattern.RegexPattern::compile(too_deep_re)
    false
  } catch {
    @pattern.NestingTooDeep(max_depth=16) => true
    _ => false
  }
  let e4 = try {
    let _ = @pattern.RegexPattern::compile(too_large_nfa)
    false
  } catch {
    @pattern.ProgramTooLarge(max_instructions=2048) => true
    _ => false
  }

  @expect.expect_all(s => {
    s.expect(e1).to_equal(true)
    s.expect(e2).to_equal(true)
    s.expect(e3).to_equal(true)
    s.expect(e4).to_equal(true)
  })
}

///|
test "law: EffectiveCeiling::from_stack agrees with resolve_model under cross-step and Rego denials" {
  let rego_deny_preview = @model_policy.RegoModelPolicy(
    "package mp\ndeny contains \"no-mini\" if { input.candidate.id == \"gpt-4o-mini\" }\n",
  )
  let prior = [
    @model_policy.PriorStepSelection(
      reference=@model_policy.StepReference("implement"),
      descriptor=make_desc(
        "claude",
        "claude-sonnet-4.6",
        Some("claude"),
        Some("4.6"),
      ),
    ),
  ]
  @expect.for_all(count=40, max_size=20, seed=2026121105, (
    scenario : PolicyScenarioSeed,
  ) => {
    let cat = @model_policy.ModelCatalog(
      build_catalog_subset(scenario.catalog_mask, scenario.perm_seed)[:],
    )
    let all_avail = @model_policy.all_catalog_available(cat)
    let stack = @model_policy.PolicyStack(
      workspace=@model_policy.PolicyLayer(
        layer_id=@model_policy.LayerId("ws"),
        policy=@model_policy.LevelPolicy(
          allow=pick_matcher(scenario.ws_allow_idx)[:],
          exclude=pick_matcher(scenario.ws_exclude_idx)[:],
        ),
      ),
      stage=@model_policy.PolicyLayer(
        layer_id=@model_policy.LayerId("stage-review"),
        policy=@model_policy.LevelPolicy(
          different_family_from=[@model_policy.StepReference("implement")],
          rego=rego_deny_preview,
        ),
      ),
      run_chain=[
        @model_policy.PolicyLayer(
          layer_id=@model_policy.LayerId("run-1"),
          policy=@model_policy.LevelPolicy(
            exclude=pick_matcher(scenario.run1_exclude_idx)[:],
          ),
        ),
      ],
    )
    let ceiling = @model_policy.EffectiveCeiling::from_stack(
      cat,
      stack,
      prior_steps=prior[:],
    )
    let mut agrees = true
    for d in cat.entries() {
      let sel = @model_policy.ExactModelSelector(
        provider=d.provider(),
        id=d.id(),
      )
      let res = @model_policy.resolve_model(
        @model_policy.ResolutionRequest(
          catalog=cat,
          available=all_avail[:],
          stack=@model_policy.PolicyStack(
            workspace=stack.workspace().unwrap(),
            stage=stack.stage().unwrap(),
            run_chain=[
              stack.run_chain()[0],
              @model_policy.PolicyLayer(
                layer_id=@model_policy.LayerId("run-def"),
                policy=@model_policy.LevelPolicy(default_model=sel),
              ),
            ],
          ),
          prior_steps=prior[:],
        ),
      )
      let in_ceiling = ceiling.surviving().contains(d)
      let selected = res is @model_policy.Selected(_)
      if in_ceiling != selected {
        agrees = false
      }
    }
    @expect.expect(agrees).to_equal(true)
  })
}
