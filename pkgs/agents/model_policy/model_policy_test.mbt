///|
fn desc(
  provider : String,
  id : String,
  family? : String,
  version? : String,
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
fn sel(
  provider : String,
  id : String,
) -> @model_policy.ExactModelSelector raise {
  @model_policy.ExactModelSelector(
    provider=@agents_core.ProviderId(provider),
    id=@agents_core.ModelName(id),
  )
}

///|
fn sample_catalog() -> @model_policy.ModelCatalog raise {
  @model_policy.ModelCatalog([
    desc("claude", "claude-sonnet-4.6", family="claude", version="4.6"),
    desc("claude", "claude-opus-4.6", family="claude", version="4.6"),
    desc("claude", "claude-haiku-4.5", family="claude", version="4.5"),
    desc("codex", "gpt-5.4", family="gpt", version="5.4"),
    desc("codex", "gpt-5-preview", family="gpt", version="5.0-preview"),
    desc("codex", "gpt-4o-mini", family="gpt", version="4o"),
    desc("gemini", "gemini-2.5-pro", family="gemini", version="2.5"),
  ])
}

///|
test "ModelCatalog enforces 256 cap, rejects conflicting metadata, and canonicalizes order" {
  // Duplicate identical entries deduplicate cleanly in canonical order.
  let a = desc("codex", "gpt-5.4", family="gpt", version="5.4")
  let b = desc("claude", "claude-sonnet-4.6", family="claude", version="4.6")
  let cat1 = @model_policy.ModelCatalog([a, b, a])
  let cat2 = @model_policy.ModelCatalog([b, a])

  // Conflicting metadata (stripped None family/version vs cataloged) is rejected.
  let stripped = desc("codex", "gpt-5.4")
  let conflict_ok = try {
    let _ = @model_policy.ModelCatalog([a, stripped])
    false
  } catch {
    @model_policy.ConflictingMetadata(provider~, id~) =>
      provider.as_string() == "codex" && id.as_string() == "gpt-5.4"
    _ => false
  }

  // Boundary: 256 unique candidates succeeds; 257 fails with CatalogTooLarge.
  let exact_256 : Array[@agents_core.ModelDescriptor] = []
  for i in 0..<256 {
    exact_256.push(desc("codex", "model-\{i}", family="gpt", version="1.0"))
  }
  let ok_256 = @model_policy.ModelCatalog(exact_256).length() == 256

  let over_256 : Array[@agents_core.ModelDescriptor] = exact_256
    .iter()
    .collect()
  over_256.push(desc("codex", "model-256", family="gpt", version="1.0"))
  let err_257 = try {
    let _ = @model_policy.ModelCatalog(over_256)
    false
  } catch {
    @model_policy.CatalogTooLarge(max=256, actual=257) => true
    _ => false
  }

  @expect.expect_all(s => {
    s.expect(cat1).to_equal(cat2)
    s.expect(cat1.length()).to_equal(2)
    s.expect(cat1.entries()[0].provider().as_string()).to_equal("claude")
    s.expect(conflict_ok).to_equal(true)
    s.expect(ok_256).to_equal(true)
    s.expect(err_257).to_equal(true)
  })
}

///|
test "parse_level_policy_yaml parses valid YAML and rejects wildcards, unknown/duplicate keys, empty matchers, and >64 KiB Rego" {
  let valid_yaml =
    #|default: codex/gpt-5.4
    #|allow:
    #|  - family: gpt
    #|  - family: gemini
    #|exclude:
    #|  - id: "*-preview*"
    #|different-family-from: implement
    #|
  let parsed = @model_policy.parse_level_policy_yaml(valid_yaml)

  let wildcard_default = try {
    let _ = @model_policy.parse_level_policy_yaml(
      "default:\n  provider: codex\n  id: \"gpt-*\"\n",
    )
    false
  } catch {
    @model_policy.InvalidDefaultSelector(..) => true
    _ => false
  }

  let family_default = try {
    let _ = @model_policy.parse_level_policy_yaml(
      "default:\n  family: claude\n",
    )
    false
  } catch {
    @model_policy.InvalidDefaultSelector(..) => true
    _ => false
  }

  let unknown_key = try {
    let _ = @model_policy.parse_level_policy_yaml("fallback: claude/sonnet\n")
    false
  } catch {
    @model_policy.UnknownYamlKey(key="fallback", line=1) => true
    _ => false
  }

  let dup_key = try {
    let _ = @model_policy.parse_level_policy_yaml(
      "default: codex/gpt-5.4\ndefault: claude/claude-sonnet-4.6\n",
    )
    false
  } catch {
    @model_policy.DuplicateYamlKey(key="default", line=2) => true
    _ => false
  }

  let empty_matcher = try {
    let _ = @model_policy.parse_level_policy_yaml("allow:\n  - {}\n")
    false
  } catch {
    @model_policy.EmptyMatcher(..) => true
    _ => false
  }

  let huge_comment = "a".repeat(65_540)
  let huge_rego_src = "package p\n# \{huge_comment}\nallow := true\n"
  let huge_rego = try {
    let _ = @model_policy.RegoModelPolicy(huge_rego_src)
    false
  } catch {
    @model_policy.RegoSourceTooLarge(max_bytes=65536, ..) => true
    _ => false
  }

  let bad_glob = try {
    let _ = @model_policy.parse_level_policy_yaml(
      "allow:\n  - id: \"[unclosed\"\n",
    )
    false
  } catch {
    @model_policy.InvalidGlobPattern(field="id", ..) => true
    _ => false
  }

  @expect.expect_all(s => {
    s.expect(parsed.default_model()).to_equal(Some(sel("codex", "gpt-5.4")))
    s.expect(parsed.allow().length()).to_equal(2)
    s.expect(parsed.exclude().length()).to_equal(1)
    s.expect(parsed.different_family_from().length()).to_equal(1)
    s.expect(wildcard_default).to_equal(true)
    s.expect(family_default).to_equal(true)
    s.expect(unknown_key).to_equal(true)
    s.expect(dup_key).to_equal(true)
    s.expect(empty_matcher).to_equal(true)
    s.expect(huge_rego).to_equal(true)
    s.expect(bad_glob).to_equal(true)
  })
}

///|
test "asymmetric fail-closed metadata matching blocks absent family on exclude and rejects on allow" {
  let raw_codex = desc("codex", "gpt-5.4")
  let raw_claude = desc("claude", "custom-claude")
  let fam_allow = @model_policy.ModelMatcher(family="codex")
  let fam_exclude = @model_policy.ModelMatcher(family="codex")
  let scoped_exclude = @model_policy.ModelMatcher(
    provider="codex",
    family="gpt",
  )
  let raw_provider_id = @model_policy.ModelMatcher(
    provider="claude",
    id="*-claude",
  )

  @expect.expect_all(s => {
    s.expect(fam_allow.matches_allow(raw_codex)).to_equal(false)
    s.expect(fam_exclude.matches_exclude(raw_codex)).to_equal(true)
    s.expect(scoped_exclude.matches_exclude(raw_codex)).to_equal(true)
    s.expect(scoped_exclude.matches_exclude(raw_claude)).to_equal(false)
    s.expect(raw_provider_id.matches_allow(raw_claude)).to_equal(true)
  })
}

///|
test "five-level monotonic narrowing, nested chains, cross-step separation, and check_narrowing_compatible" {
  let catalog = sample_catalog()
  let ws_yaml =
    #|default: claude/claude-sonnet-4.6
    #|allow:
    #|  - provider: claude
    #|  - provider: codex
    #|exclude:
    #|  - id: "*-preview*"
    #|
  let ws_policy = @model_policy.parse_level_policy_yaml(ws_yaml)
  let outer_wf_yaml =
    #|allow:
    #|  - provider: claude
    #|  - provider: codex
    #|
  let outer_wf = @model_policy.parse_level_policy_yaml(outer_wf_yaml)
  let inner_wf_yaml =
    #|exclude:
    #|  - id: "claude-haiku-*"
    #|
  let inner_wf = @model_policy.parse_level_policy_yaml(inner_wf_yaml)
  let review_stage_yaml =
    #|default:
    #|  provider: codex
    #|  id: gpt-5.4
    #|different-family-from: implement
    #|
  let review_stage = @model_policy.parse_level_policy_yaml(review_stage_yaml)
  let parent_run_yaml =
    #|exclude:
    #|  - id: "gpt-4o-mini"
    #|
  let parent_run = @model_policy.parse_level_policy_yaml(parent_run_yaml)
  let child_run_yaml =
    #|allow:
    #|  - provider: codex
    #|    id: "gpt-5.4"
    #|
  let child_run = @model_policy.parse_level_policy_yaml(child_run_yaml)

  let stack = @model_policy.PolicyStack(
    workspace=@model_policy.PolicyLayer(
      layer_id=@model_policy.LayerId("ws-main"),
      policy=ws_policy,
    ),
    workflow_chain=[
      @model_policy.PolicyLayer(
        layer_id=@model_policy.LayerId("wf-outer"),
        policy=outer_wf,
      ),
      @model_policy.PolicyLayer(
        layer_id=@model_policy.LayerId("wf-inner"),
        policy=inner_wf,
      ),
    ],
    stage=@model_policy.PolicyLayer(
      layer_id=@model_policy.LayerId("stage-review"),
      policy=review_stage,
    ),
    run_chain=[
      @model_policy.PolicyLayer(
        layer_id=@model_policy.LayerId("run-parent"),
        policy=parent_run,
      ),
      @model_policy.PolicyLayer(
        layer_id=@model_policy.LayerId("run-child"),
        policy=child_run,
      ),
    ],
  )
  let prior = [
    @model_policy.PriorStepSelection(
      reference=@model_policy.StepReference("implement"),
      descriptor=desc(
        "claude",
        "claude-sonnet-4.6",
        family="claude",
        version="4.6",
      ),
    ),
  ]
  let ctx = @model_policy.ResolutionContext(
    workflow_id=@model_policy.ScopeId("wf-inner"),
    stage_id=@model_policy.ScopeId("review"),
    step_id=@model_policy.ScopeId("adversarial-review"),
    run_id=@model_policy.ScopeId("run-child"),
  )
  let outcome = @model_policy.resolve_model(
    @model_policy.ResolutionRequest(
      catalog~,
      available=@model_policy.all_catalog_available(catalog)[:],
      stack~,
      prior_steps=prior[:],
      context=ctx,
    ),
  )

  guard outcome is @model_policy.Selected(approved) else {
    fail("expected Selected outcome")
  }
  let audit = approved.audit()
  let roundtrip = @model_policy.decode_model_audit_record_string(
    @model_policy.encode_model_audit_record_string(audit),
  )

  // Verify check_narrowing_compatible rejects re-allowing parent-excluded model.
  let parent_ceiling = @model_policy.EffectiveCeiling::from_layers(catalog, [
    ws_policy, parent_run,
  ])
  let widening_yaml =
    #|allow:
    #|  - provider: codex
    #|    id: "gpt-4o-mini"
    #|
  let widening_attempt = @model_policy.parse_level_policy_yaml(widening_yaml)
  let widening_blocked = try {
    let _ = @model_policy.check_narrowing_compatible(
      parent_ceiling, widening_attempt,
    )
    false
  } catch {
    @model_policy.ExcludedModelReallowed(..) => true
    _ => false
  }
  let compatible_yaml =
    #|exclude:
    #|  - id: "claude-haiku-*"
    #|
  let compatible_update = @model_policy.parse_level_policy_yaml(compatible_yaml)
  let narrow_ok = try {
    let _ = @model_policy.check_narrowing_compatible(
      parent_ceiling, compatible_update,
    )
    true
  } catch {
    _ => false
  }

  let wf_layers = match audit.trace()[1].status() {
    @model_policy.Evaluated(sum) => sum.layer_traces().length()
    _ => -1
  }
  let run_layers = match audit.trace()[4].status() {
    @model_policy.Evaluated(sum) => sum.layer_traces().length()
    _ => -1
  }

  @expect.expect_all(s => {
    s.expect(approved.provider().as_string()).to_equal("codex")
    s.expect(approved.model_id().as_string()).to_equal("gpt-5.4")
    s.expect(audit.trace().length()).to_equal(5)
    s.expect(wf_layers).to_equal(2)
    s.expect(run_layers).to_equal(2)
    s.expect(audit.blocked_reason()).to_equal(None)
    s.expect(roundtrip).to_equal(audit)
    s.expect(widening_blocked).to_equal(true)
    s.expect(narrow_ok).to_equal(true)
  })
}

///|
test "Rego strict built-in failure and shared aggregate StepBudget fail closed with honest 5-level NotEvaluated trace" {
  let catalog = sample_catalog()

  // 1. Failing built-in inside Rego deny rule fails closed (must not silently allow).
  let bad_builtin_src =
    #|package model.policy
    #|deny contains "bad" if {
    #|  glob.match("[unclosed", null, input.candidate.id)
    #|}
  let bad_builtin_rego = @model_policy.RegoModelPolicy(bad_builtin_src)
  let bad_stack = @model_policy.PolicyStack(
    stage=@model_policy.PolicyLayer(
      layer_id=@model_policy.LayerId("stage-check"),
      policy=@model_policy.LevelPolicy(rego=bad_builtin_rego),
    ),
  )
  let bad_outcome = @model_policy.resolve_model(
    @model_policy.ResolutionRequest(
      catalog~,
      available=@model_policy.all_catalog_available(catalog)[:],
      stack=bad_stack,
    ),
  )
  let builtin_blocked = match bad_outcome {
    @model_policy.Blocked(item) =>
      match item.reason() {
        @model_policy.RegoEvaluationError(
          level=@model_policy.Stage,
          detail=@model_policy.BuiltinFailure(name="glob.match", ..),
        ) => true
        _ => false
      }
    _ => false
  }

  // 2. Hostile pattern exceeding PatternLimits inside Rego fails closed.
  let hostile_src =
    #|package model.policy
    #|deny contains "hostile" if {
    #|  regex.match("((a{20}){20}){20}", input.candidate.id)
    #|}
  let hostile_rego = @model_policy.RegoModelPolicy(hostile_src)
  let hostile_stack = @model_policy.PolicyStack(
    step=@model_policy.PolicyLayer(
      layer_id=@model_policy.LayerId("step-hostile"),
      policy=@model_policy.LevelPolicy(rego=hostile_rego),
    ),
  )
  let hostile_outcome = @model_policy.resolve_model(
    @model_policy.ResolutionRequest(
      catalog~,
      available=@model_policy.all_catalog_available(catalog)[:],
      stack=hostile_stack,
    ),
  )
  let hostile_blocked = match hostile_outcome {
    @model_policy.Blocked(item) =>
      match item.reason() {
        @model_policy.RegoEvaluationError(
          level=@model_policy.Step,
          detail=@model_policy.BuiltinFailure(name="regex.match", ..),
        ) => true
        _ => false
      }
    _ => false
  }

  // 3. Workspace Rego aggregate budget exhaustion marks Workspace=Blocked and Workflow..Run=NotEvaluated.
  let work_src =
    #|package model.policy
    #|deny contains "none" if {
    #|  input.candidate.provider == "never"
    #|  some x in [1, 2, 3, 4, 5]
    #|  x > 10
    #|}
  let work_rego = @model_policy.RegoModelPolicy(work_src)
  let ws_budget_stack = @model_policy.PolicyStack(
    workspace=@model_policy.PolicyLayer(
      layer_id=@model_policy.LayerId("ws-budget"),
      policy=@model_policy.LevelPolicy(rego=work_rego),
    ),
  )
  // Measure single-candidate steps to pick a tight multi-candidate aggregate budget.
  let single_cat = @model_policy.ModelCatalog([
    desc("claude", "claude-sonnet-4.6", family="claude", version="4.6"),
  ])
  let probe = @model_policy.resolve_model(
    @model_policy.ResolutionRequest(
      catalog=single_cat,
      available=@model_policy.all_catalog_available(single_cat)[:],
      stack=ws_budget_stack,
    ),
  )
  let one_cand_steps = match probe.audit().trace()[0].status() {
    @model_policy.Evaluated(sum) => sum.rego_steps_consumed()
    _ => 10
  }
  // Allow enough budget for 2 candidates, not 7 -> must halt before all 7 complete.
  let tight_budget = @rego_vm.StepBudget(one_cand_steps * 2 + 1)
  let budget_outcome = @model_policy.resolve_model(
    @model_policy.ResolutionRequest(
      catalog~,
      available=@model_policy.all_catalog_available(catalog)[:],
      stack=ws_budget_stack,
      step_budget=tight_budget,
    ),
  )
  guard budget_outcome is @model_policy.Blocked(budget_item) else {
    fail("expected Blocked on workspace aggregate budget exhaustion")
  }
  let budget_trace = budget_item.audit().trace()
  let blocked_rt = @model_policy.decode_blocked_action_item_string(
    @model_policy.encode_blocked_action_item_string(budget_item),
  )

  // 4. Invalid Rego output shape blocks fail-closed.
  let bad_shape_src =
    #|package model.policy
    #|allow := 42
  let bad_shape_rego = @model_policy.RegoModelPolicy(bad_shape_src)
  let bad_shape_outcome = @model_policy.resolve_model(
    @model_policy.ResolutionRequest(
      catalog=single_cat,
      available=@model_policy.all_catalog_available(single_cat)[:],
      stack=@model_policy.PolicyStack(
        step=@model_policy.PolicyLayer(
          layer_id=@model_policy.LayerId("step-shape"),
          policy=@model_policy.LevelPolicy(rego=bad_shape_rego),
        ),
      ),
    ),
  )
  let shape_blocked = match bad_shape_outcome {
    @model_policy.Blocked(item) =>
      item.reason()
      is @model_policy.RegoEvaluationError(
        level=@model_policy.Step,
        detail=@model_policy.InvalidOutputShape(entrypoint="allow", ..),
      )
    _ => false
  }

  @expect.expect_all(s => {
    s.expect(bad_builtin_rego.strict_builtin_errors()).to_equal(true)
    s.expect(builtin_blocked).to_equal(true)
    s.expect(hostile_blocked).to_equal(true)
    s
    .expect(
      budget_item.reason()
      is @model_policy.RegoEvaluationError(
        level=@model_policy.Workspace,
        detail=@model_policy.BudgetExceeded(..),
      ),
    )
    .to_equal(true)
    s.expect(budget_trace.length()).to_equal(5)
    s
    .expect(budget_trace[0].status() is @model_policy.Blocked(_))
    .to_equal(true)
    s.expect(budget_trace[1].status()).to_equal(@model_policy.NotEvaluated)
    s.expect(budget_trace[2].status()).to_equal(@model_policy.NotEvaluated)
    s.expect(budget_trace[3].status()).to_equal(@model_policy.NotEvaluated)
    s.expect(budget_trace[4].status()).to_equal(@model_policy.NotEvaluated)
    s.expect(blocked_rt).to_equal(budget_item)
    s.expect(shape_blocked).to_equal(true)
  })
}

///|
test "distinct blocked reasons: DefaultUnknown, DefaultExcluded, DefaultUnavailable, NoAllowedModel, NoDefaultConfigured, PriorStepMissing" {
  let catalog = sample_catalog()
  let all_avail = @model_policy.all_catalog_available(catalog)

  // DefaultUnknown
  let unknown_res = @model_policy.resolve_model(
    @model_policy.ResolutionRequest(
      catalog~,
      available=all_avail[:],
      stack=@model_policy.PolicyStack(
        stage=@model_policy.PolicyLayer(
          layer_id=@model_policy.LayerId("stage-1"),
          policy=@model_policy.LevelPolicy(
            default_model=sel("codex", "nonexistent"),
          ),
        ),
      ),
    ),
  )

  // DefaultExcluded without fallback to workspace default
  let excluded_res = @model_policy.resolve_model(
    @model_policy.ResolutionRequest(
      catalog~,
      available=all_avail[:],
      stack=@model_policy.PolicyStack(
        workspace=@model_policy.PolicyLayer(
          layer_id=@model_policy.LayerId("ws"),
          policy=@model_policy.LevelPolicy(
            default_model=sel("claude", "claude-sonnet-4.6"),
            exclude=[@model_policy.ModelMatcher(provider="codex")],
          ),
        ),
        run_chain=[
          @model_policy.PolicyLayer(
            layer_id=@model_policy.LayerId("run-1"),
            policy=@model_policy.LevelPolicy(
              default_model=sel("codex", "gpt-5.4"),
            ),
          ),
        ],
      ),
    ),
  )

  // DefaultUnavailable without fallback
  let unavail_res = @model_policy.resolve_model(
    @model_policy.ResolutionRequest(
      catalog~,
      available=[sel("claude", "claude-sonnet-4.6")],
      stack=@model_policy.PolicyStack(
        stage=@model_policy.PolicyLayer(
          layer_id=@model_policy.LayerId("stage-1"),
          policy=@model_policy.LevelPolicy(
            default_model=sel("codex", "gpt-5.4"),
          ),
        ),
      ),
    ),
  )

  // NoAllowedModel at Stage via different-family-from: implement
  let single_claude = @model_policy.ModelCatalog([
    desc("claude", "claude-sonnet-4.6", family="claude", version="4.6"),
  ])
  let no_allowed_res = @model_policy.resolve_model(
    @model_policy.ResolutionRequest(
      catalog=single_claude,
      available=@model_policy.all_catalog_available(single_claude)[:],
      stack=@model_policy.PolicyStack(
        stage=@model_policy.PolicyLayer(
          layer_id=@model_policy.LayerId("stage-review"),
          policy=@model_policy.LevelPolicy(different_family_from=[
            @model_policy.StepReference("implement"),
          ]),
        ),
      ),
      prior_steps=[
        @model_policy.PriorStepSelection(
          reference=@model_policy.StepReference("implement"),
          descriptor=desc(
            "claude",
            "claude-opus-4.6",
            family="claude",
            version="4.6",
          ),
        ),
      ],
    ),
  )

  // NoDefaultConfigured when >1 allowed available candidates remain
  let no_def_res = @model_policy.resolve_model(
    @model_policy.ResolutionRequest(
      catalog~,
      available=all_avail[:],
      stack=@model_policy.PolicyStack::empty(),
    ),
  )

  // PriorStepMissing
  let missing_prior_res = @model_policy.resolve_model(
    @model_policy.ResolutionRequest(
      catalog~,
      available=all_avail[:],
      stack=@model_policy.PolicyStack(
        stage=@model_policy.PolicyLayer(
          layer_id=@model_policy.LayerId("stage-review"),
          policy=@model_policy.LevelPolicy(different_family_from=[
            @model_policy.StepReference("implement"),
          ]),
        ),
      ),
    ),
  )

  // Unique allowed available candidate resolves without default
  let unique_res = @model_policy.resolve_model(
    @model_policy.ResolutionRequest(
      catalog=single_claude,
      available=@model_policy.all_catalog_available(single_claude)[:],
      stack=@model_policy.PolicyStack::empty(),
    ),
  )

  let no_allowed_ok = match no_allowed_res {
    @model_policy.Blocked(item) =>
      item.blocking_source() == @model_policy.PolicyLevel(@model_policy.Stage) &&
      item.reason() ==
      @model_policy.NoAllowedModel(level=Some(@model_policy.Stage)) &&
      item.summary().contains("stage") &&
      item.summary().contains("different-family-from: implement") &&
      !item.suggested_actions().is_empty()
    _ => false
  }

  @expect.expect_all(s => {
    s
    .expect(
      match unknown_res {
        @model_policy.Blocked(i) =>
          i.reason()
          is @model_policy.DefaultUnknown(declared_at=@model_policy.Stage, ..)
        _ => false
      },
    )
    .to_equal(true)
    s
    .expect(
      match excluded_res {
        @model_policy.Blocked(i) =>
          i.reason()
          is @model_policy.DefaultExcluded(
            blocking_level=@model_policy.Workspace,
            declared_at=@model_policy.Run,
            ..
          )
        _ => false
      },
    )
    .to_equal(true)
    s
    .expect(
      match unavail_res {
        @model_policy.Blocked(i) =>
          i.blocking_source() == @model_policy.RuntimeAvailability &&
          i.reason()
          is @model_policy.DefaultUnavailable(
            declared_at=@model_policy.Stage,
            ..
          )
        _ => false
      },
    )
    .to_equal(true)
    s.expect(no_allowed_ok).to_equal(true)
    s
    .expect(
      match no_def_res {
        @model_policy.Blocked(i) =>
          i.reason() is @model_policy.NoDefaultConfigured(..)
        _ => false
      },
    )
    .to_equal(true)
    s
    .expect(
      match missing_prior_res {
        @model_policy.Blocked(i) =>
          i.reason()
          is @model_policy.PriorStepMissing(level=@model_policy.Stage, ..)
        _ => false
      },
    )
    .to_equal(true)
    s
    .expect(
      match unique_res {
        @model_policy.Selected(a) =>
          a.model_id().as_string() == "claude-sonnet-4.6"
        _ => false
      },
    )
    .to_equal(true)
  })
}

///|
test "EffectiveCeiling narrows cross-step relations and strict aggregate-budgeted Rego identically to resolve_model" {
  let catalog = sample_catalog()
  let all_avail = @model_policy.all_catalog_available(catalog)
  let prior = [
    @model_policy.PriorStepSelection(
      reference=@model_policy.StepReference("implement"),
      descriptor=desc(
        "claude",
        "claude-sonnet-4.6",
        family="claude",
        version="4.6",
      ),
    ),
  ]
  let rego_src =
    #|package model.policy
    #|deny contains "block-mini" if {
    #|  input.candidate.id == "gpt-4o-mini"
    #|}
  let rego_policy = @model_policy.RegoModelPolicy(rego_src)
  let ancestor_stage = @model_policy.LevelPolicy(
    different_family_from=[@model_policy.StepReference("implement")],
    rego=rego_policy,
  )
  let ceiling = @model_policy.EffectiveCeiling::from_layers(
    catalog,
    [ancestor_stage],
    level=@model_policy.Stage,
    prior_steps=prior[:],
  )

  // Attempting to re-allow a cross-step-denied claude model or Rego-denied gpt-4o-mini must fail.
  let reallow_cross = try {
    let _ = @model_policy.check_narrowing_compatible(
      ceiling,
      @model_policy.LevelPolicy(allow=[
        @model_policy.ModelMatcher(provider="claude", id="claude-sonnet-4.6"),
      ]),
      prior_steps=prior[:],
    )
    false
  } catch {
    @model_policy.ExcludedModelReallowed(descriptor~) =>
      descriptor.id().as_string() == "claude-sonnet-4.6"
    _ => false
  }
  let reallow_rego = try {
    let _ = @model_policy.check_narrowing_compatible(
      ceiling,
      @model_policy.LevelPolicy(default_model=sel("codex", "gpt-4o-mini")),
      prior_steps=prior[:],
    )
    false
  } catch {
    @model_policy.ExcludedModelReallowed(descriptor~) =>
      descriptor.id().as_string() == "gpt-4o-mini"
    _ => false
  }

  // Missing prior step or Rego budget exhaustion in EffectiveCeiling fails closed with EvaluationBlocked.
  let missing_prior_blocked = try {
    let _ = @model_policy.EffectiveCeiling::from_layers(
      catalog,
      [ancestor_stage],
      level=@model_policy.Stage,
    )
    false
  } catch {
    @model_policy.EvaluationBlocked(
      reason=@model_policy.PriorStepMissing(level=@model_policy.Stage, ..),
    ) => true
    _ => false
  }
  let tight_budget_blocked = try {
    let _ = @model_policy.EffectiveCeiling::from_layers(
      catalog,
      [ancestor_stage],
      level=@model_policy.Stage,
      prior_steps=prior[:],
      step_budget=@rego_vm.StepBudget(1),
    )
    false
  } catch {
    @model_policy.EvaluationBlocked(
      reason=@model_policy.RegoEvaluationError(
        level=@model_policy.Stage,
        detail=@model_policy.BudgetExceeded(..),
      ),
    ) => true
    _ => false
  }

  // Verify every catalog descriptor agrees between EffectiveCeiling::surviving and resolve_model.
  let mut exact_agreement = true
  for d in catalog.entries() {
    let target = sel(d.provider().as_string(), d.id().as_string())
    let res = @model_policy.resolve_model(
      @model_policy.ResolutionRequest(
        catalog~,
        available=all_avail[:],
        stack=@model_policy.PolicyStack(
          stage=@model_policy.PolicyLayer(
            layer_id=@model_policy.LayerId("stage-review"),
            policy=ancestor_stage,
          ),
          run_chain=[
            @model_policy.PolicyLayer(
              layer_id=@model_policy.LayerId("run-pick"),
              policy=@model_policy.LevelPolicy(default_model=target),
            ),
          ],
        ),
        prior_steps=prior[:],
      ),
    )
    let in_ceiling = ceiling.surviving().contains(d)
    let is_selected = res is @model_policy.Selected(_)
    if in_ceiling != is_selected {
      exact_agreement = false
    }
  }

  @expect.expect_all(s => {
    s.expect(reallow_cross).to_equal(true)
    s.expect(reallow_rego).to_equal(true)
    s.expect(missing_prior_blocked).to_equal(true)
    s.expect(tight_budget_blocked).to_equal(true)
    s.expect(exact_agreement).to_equal(true)
    s.expect(ceiling.steps_consumed() > 0).to_equal(true)
  })
}

///|
test "ModelAuditRecord JSON decoding rejects contradictory outcomes and inconsistent traces" {
  let eval_level = fn(level_name : String) -> String {
    "{\"level\":\"\{level_name}\",\"status\":{\"Evaluated\":{\"layer_traces\":[],\"candidates_before\":1,\"candidates_after\":1,\"rego_steps_consumed\":0}}}"
  }
  let all_eval_trace = "[" +
    eval_level("Workspace") +
    "," +
    eval_level("Workflow") +
    "," +
    eval_level("Stage") +
    "," +
    eval_level("Step") +
    "," +
    eval_level("Run") +
    "]"
  let blocked_ws_trace = "[{\"level\":\"Workspace\",\"status\":{\"Blocked\":{\"layer_traces\":[],\"candidates_before\":1,\"rego_steps_consumed\":0,\"reason\":{\"PriorStepMissing\":{\"level\":\"Workspace\",\"reference\":\"impl\"}}}}},{\"level\":\"Workflow\",\"status\":\"NotEvaluated\"},{\"level\":\"Stage\",\"status\":\"NotEvaluated\"},{\"level\":\"Step\",\"status\":\"NotEvaluated\"},{\"level\":\"Run\",\"status\":\"NotEvaluated\"}]"
  let bad_after_blocked_trace = "[{\"level\":\"Workspace\",\"status\":{\"Blocked\":{\"layer_traces\":[],\"candidates_before\":1,\"rego_steps_consumed\":0,\"reason\":{\"PriorStepMissing\":{\"level\":\"Workspace\",\"reference\":\"impl\"}}}}}," +
    eval_level("Workflow") +
    ",{\"level\":\"Stage\",\"status\":\"NotEvaluated\"},{\"level\":\"Step\",\"status\":\"NotEvaluated\"},{\"level\":\"Run\",\"status\":\"NotEvaluated\"}]"
  let ctx_json = "{\"workflow_id\":null,\"stage_id\":null,\"step_id\":null,\"run_id\":null}"
  let desc_json = "{\"schema_version\":1,\"provider\":\"claude\",\"family\":\"claude\",\"version\":\"4.6\",\"id\":\"claude-sonnet-4.6\"}"
  let prior_missing_json = "{\"PriorStepMissing\":{\"level\":\"Workspace\",\"reference\":\"impl\"}}"

  // 1. Both resolved and blocked_reason present.
  let both_json = "{\"schema_version\":1,\"context\":\{ctx_json},\"resolved\":\{desc_json},\"effective_default\":null,\"trace\":\{all_eval_trace},\"blocked_reason\":\{prior_missing_json}}"
  let rejects_both = try {
    let _ = @model_policy.decode_model_audit_record_string(both_json)
    false
  } catch {
    @model_policy.MalformedPayload(..) => true
    _ => false
  }

  // 2. Neither resolved nor blocked_reason present.
  let neither_json = "{\"schema_version\":1,\"context\":\{ctx_json},\"resolved\":null,\"effective_default\":null,\"trace\":\{all_eval_trace},\"blocked_reason\":null}"
  let rejects_neither = try {
    let _ = @model_policy.decode_model_audit_record_string(neither_json)
    false
  } catch {
    @model_policy.MalformedPayload(..) => true
    _ => false
  }

  // 3. Early-halt blocked outcome with all-Evaluated traces.
  let blocked_all_eval_json = "{\"schema_version\":1,\"context\":\{ctx_json},\"resolved\":null,\"effective_default\":null,\"trace\":\{all_eval_trace},\"blocked_reason\":\{prior_missing_json}}"
  let rejects_blocked_all_eval = try {
    let _ = @model_policy.decode_model_audit_record_string(
      blocked_all_eval_json,
    )
    false
  } catch {
    @model_policy.MalformedPayload(..) => true
    _ => false
  }

  // 4. Selected outcome with a Blocked level trace.
  let selected_with_blocked_json = "{\"schema_version\":1,\"context\":\{ctx_json},\"resolved\":\{desc_json},\"effective_default\":null,\"trace\":\{blocked_ws_trace},\"blocked_reason\":null}"
  let rejects_selected_blocked = try {
    let _ = @model_policy.decode_model_audit_record_string(
      selected_with_blocked_json,
    )
    false
  } catch {
    @model_policy.MalformedPayload(..) => true
    _ => false
  }

  // 5. Blocked outcome with an Evaluated level after a Blocked level.
  let eval_after_blocked_json = "{\"schema_version\":1,\"context\":\{ctx_json},\"resolved\":null,\"effective_default\":null,\"trace\":\{bad_after_blocked_trace},\"blocked_reason\":\{prior_missing_json}}"
  let rejects_eval_after_blocked = try {
    let _ = @model_policy.decode_model_audit_record_string(
      eval_after_blocked_json,
    )
    false
  } catch {
    @model_policy.MalformedPayload(..) => true
    _ => false
  }

  // 6. Valid early-halt blocked audit JSON decodes cleanly.
  let valid_blocked_json = "{\"schema_version\":1,\"context\":\{ctx_json},\"resolved\":null,\"effective_default\":null,\"trace\":\{blocked_ws_trace},\"blocked_reason\":\{prior_missing_json}}"
  let decoded_valid = @model_policy.decode_model_audit_record_string(
    valid_blocked_json,
  )

  // 7. Selected outcome with zero final survivors is rejected.
  let zero_eval = "{\"Evaluated\":{\"layer_traces\":[],\"candidates_before\":0,\"candidates_after\":0,\"rego_steps_consumed\":0}}"
  let zero_trace = "[{\"level\":\"Workspace\",\"status\":\{zero_eval}},{\"level\":\"Workflow\",\"status\":\{zero_eval}},{\"level\":\"Stage\",\"status\":\{zero_eval}},{\"level\":\"Step\",\"status\":\{zero_eval}},{\"level\":\"Run\",\"status\":\{zero_eval}}]"
  let selected_zero_json = "{\"schema_version\":1,\"context\":\{ctx_json},\"resolved\":\{desc_json},\"effective_default\":null,\"trace\":\{zero_trace},\"blocked_reason\":null}"
  let rejects_selected_zero = try {
    let _ = @model_policy.decode_model_audit_record_string(selected_zero_json)
    false
  } catch {
    @model_policy.MalformedPayload(..) => true
    _ => false
  }

  // 8. Negative candidate counts are rejected.
  let neg_eval = "{\"Evaluated\":{\"layer_traces\":[],\"candidates_before\":-1,\"candidates_after\":-1,\"rego_steps_consumed\":0}}"
  let neg_trace = "[{\"level\":\"Workspace\",\"status\":\{neg_eval}},{\"level\":\"Workflow\",\"status\":\{neg_eval}},{\"level\":\"Stage\",\"status\":\{neg_eval}},{\"level\":\"Step\",\"status\":\{neg_eval}},{\"level\":\"Run\",\"status\":\{neg_eval}}]"
  let neg_json = "{\"schema_version\":1,\"context\":\{ctx_json},\"resolved\":\{desc_json},\"effective_default\":null,\"trace\":\{neg_trace},\"blocked_reason\":null}"
  let rejects_negative = try {
    let _ = @model_policy.decode_model_audit_record_string(neg_json)
    false
  } catch {
    @model_policy.MalformedPayload(..) => true
    _ => false
  }

  // 9. Increasing candidate counts across levels break monotonic narrowing.
  let one_eval = "{\"Evaluated\":{\"layer_traces\":[],\"candidates_before\":1,\"candidates_after\":1,\"rego_steps_consumed\":0}}"
  let two_eval = "{\"Evaluated\":{\"layer_traces\":[],\"candidates_before\":2,\"candidates_after\":2,\"rego_steps_consumed\":0}}"
  let increasing_trace = "[{\"level\":\"Workspace\",\"status\":\{one_eval}},{\"level\":\"Workflow\",\"status\":\{two_eval}},{\"level\":\"Stage\",\"status\":\{two_eval}},{\"level\":\"Step\",\"status\":\{two_eval}},{\"level\":\"Run\",\"status\":\{two_eval}}]"
  let increasing_json = "{\"schema_version\":1,\"context\":\{ctx_json},\"resolved\":\{desc_json},\"effective_default\":null,\"trace\":\{increasing_trace},\"blocked_reason\":null}"
  let rejects_increasing = try {
    let _ = @model_policy.decode_model_audit_record_string(increasing_json)
    false
  } catch {
    @model_policy.MalformedPayload(..) => true
    _ => false
  }

  // 10. Layer-level non-monotonic count (after > before) is rejected.
  let bad_layer = "{\"layer_id\":\"l1\",\"candidates_before\":1,\"candidates_after\":2,\"matched_excludes\":[],\"cross_step_denials\":[],\"rego_denials\":[],\"rego_steps_consumed\":0}"
  let bad_layer_eval = "{\"Evaluated\":{\"layer_traces\":[\{bad_layer}],\"candidates_before\":1,\"candidates_after\":1,\"rego_steps_consumed\":0}}"
  let bad_layer_trace = "[{\"level\":\"Workspace\",\"status\":\{bad_layer_eval}},{\"level\":\"Workflow\",\"status\":\{one_eval}},{\"level\":\"Stage\",\"status\":\{one_eval}},{\"level\":\"Step\",\"status\":\{one_eval}},{\"level\":\"Run\",\"status\":\{one_eval}}]"
  let bad_layer_json = "{\"schema_version\":1,\"context\":\{ctx_json},\"resolved\":\{desc_json},\"effective_default\":null,\"trace\":\{bad_layer_trace},\"blocked_reason\":null}"
  let rejects_bad_layer = try {
    let _ = @model_policy.decode_model_audit_record_string(bad_layer_json)
    false
  } catch {
    @model_policy.MalformedPayload(..) => true
    _ => false
  }

  @expect.expect_all(s => {
    s.expect(rejects_both).to_equal(true)
    s.expect(rejects_neither).to_equal(true)
    s.expect(rejects_blocked_all_eval).to_equal(true)
    s.expect(rejects_selected_blocked).to_equal(true)
    s.expect(rejects_eval_after_blocked).to_equal(true)
    s.expect(rejects_selected_zero).to_equal(true)
    s.expect(rejects_negative).to_equal(true)
    s.expect(rejects_increasing).to_equal(true)
    s.expect(rejects_bad_layer).to_equal(true)
    s
    .expect(
      decoded_valid.outcome()
      is @model_policy.Blocked(
        @model_policy.PriorStepMissing(level=@model_policy.Workspace, ..),
      ),
    )
    .to_equal(true)
  })
}
