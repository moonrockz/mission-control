///|
fn mk_desc(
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
struct ModelPolicyWorld {
  descriptors : Array[@agents_core.ModelDescriptor]
  mut catalog_error : String
  mut available : Array[@model_policy.ExactModelSelector]
  mut use_all_available : Bool
  mut workspace : @model_policy.PolicyLayer?
  workflow_chain : Array[@model_policy.PolicyLayer]
  mut stage : @model_policy.PolicyLayer?
  mut step : @model_policy.PolicyLayer?
  run_chain : Array[@model_policy.PolicyLayer]
  prior_steps : Array[@model_policy.PriorStepSelection]
  mut step_budget : @rego_vm.StepBudget
  mut outcome : @model_policy.ResolutionOutcome?
  mut other_outcome : @model_policy.ResolutionOutcome?
  mut widening_error : String
  mut resource_error : String
}

///|
fn ModelPolicyWorld::ModelPolicyWorld() -> ModelPolicyWorld {
  {
    descriptors: [],
    catalog_error: "",
    available: [],
    use_all_available: true,
    workspace: None,
    workflow_chain: [],
    stage: None,
    step: None,
    run_chain: [],
    prior_steps: [],
    step_budget: @rego_vm.StepBudget::default(),
    outcome: None,
    other_outcome: None,
    widening_error: "",
    resource_error: "",
  }
}

///|
fn ModelPolicyWorld::current_catalog(
  self : ModelPolicyWorld,
) -> @model_policy.ModelCatalog raise {
  @model_policy.ModelCatalog(self.descriptors[:])
}

///|
fn ModelPolicyWorld::current_stack(
  self : ModelPolicyWorld,
) -> @model_policy.PolicyStack {
  match (self.workspace, self.stage, self.step) {
    (Some(w), Some(st), Some(sp)) =>
      @model_policy.PolicyStack(
        workspace=w,
        workflow_chain=self.workflow_chain[:],
        stage=st,
        step=sp,
        run_chain=self.run_chain[:],
      )
    (Some(w), Some(st), None) =>
      @model_policy.PolicyStack(
        workspace=w,
        workflow_chain=self.workflow_chain[:],
        stage=st,
        run_chain=self.run_chain[:],
      )
    (Some(w), None, Some(sp)) =>
      @model_policy.PolicyStack(
        workspace=w,
        workflow_chain=self.workflow_chain[:],
        step=sp,
        run_chain=self.run_chain[:],
      )
    (Some(w), None, None) =>
      @model_policy.PolicyStack(
        workspace=w,
        workflow_chain=self.workflow_chain[:],
        run_chain=self.run_chain[:],
      )
    (None, Some(st), Some(sp)) =>
      @model_policy.PolicyStack(
        workflow_chain=self.workflow_chain[:],
        stage=st,
        step=sp,
        run_chain=self.run_chain[:],
      )
    (None, Some(st), None) =>
      @model_policy.PolicyStack(
        workflow_chain=self.workflow_chain[:],
        stage=st,
        run_chain=self.run_chain[:],
      )
    (None, None, Some(sp)) =>
      @model_policy.PolicyStack(
        workflow_chain=self.workflow_chain[:],
        step=sp,
        run_chain=self.run_chain[:],
      )
    (None, None, None) =>
      @model_policy.PolicyStack(
        workflow_chain=self.workflow_chain[:],
        run_chain=self.run_chain[:],
      )
  }
}

///|
fn ModelPolicyWorld::resolve_with_catalog(
  self : ModelPolicyWorld,
  catalog : @model_policy.ModelCatalog,
) -> @model_policy.ResolutionOutcome {
  let avail = if self.use_all_available {
    @model_policy.all_catalog_available(catalog)
  } else {
    ReadOnlyArray::from_array(self.available)
  }
  @model_policy.resolve_model(
    @model_policy.ResolutionRequest(
      catalog~,
      available=avail[:],
      stack=self.current_stack(),
      prior_steps=self.prior_steps[:],
      step_budget=self.step_budget,
    ),
  )
}

///|
fn parse_level(name : String) -> @model_policy.PolicyLevel raise {
  match name {
    "Workspace" => @model_policy.Workspace
    "Workflow" => @model_policy.Workflow
    "Stage" => @model_policy.Stage
    "Step" => @model_policy.Step
    "Run" => @model_policy.Run
    _ => fail("unknown policy level: \{name}")
  }
}

///|
impl @moonspec.World for ModelPolicyWorld with fn configure(self, setup) {
  setup.given4(
    "a cataloged model for provider {string} named {string} with family {string} and version {string}",
    (provider : String, id : String, family : String, version : String) => {
      self.descriptors.push(mk_desc(provider, id, Some(family), Some(version)))
    },
  )
  setup.given2("a raw uncataloged model for provider {string} named {string}", (
    provider : String,
    id : String,
  ) => self.descriptors.push(mk_desc(provider, id, None, None)))
  setup.given1("only model {string} is available at runtime", (
    shorthand : String,
  ) => {
    self.use_all_available = false
    self.available = [
      @model_policy.ExactModelSelector::parse_shorthand(shorthand),
    ]
  })
  setup.given3("a {string} policy layer {string} with YAML:", (
    level_name : String,
    layer_id : String,
    doc : @moonspec.DocString,
  ) => {
    let policy = @model_policy.parse_level_policy_yaml(doc.content)
    let layer = @model_policy.PolicyLayer(
      layer_id=@model_policy.LayerId(layer_id),
      policy~,
    )
    match parse_level(level_name) {
      Workspace => self.workspace = Some(layer)
      Workflow => self.workflow_chain.push(layer)
      Stage => self.stage = Some(layer)
      Step => self.step = Some(layer)
      Run => self.run_chain.push(layer)
    }
  })
  setup.given4(
    "prior step {string} selected provider {string} model {string} with family {string}",
    (step_name : String, provider : String, id : String, family : String) => {
      self.prior_steps.push(
        @model_policy.PriorStepSelection(
          reference=@model_policy.StepReference(step_name),
          descriptor=mk_desc(provider, id, Some(family), Some("1.0")),
        ),
      )
    },
  )
  setup.given1("an aggregate VM step budget of {int}", (limit : Int32) => {
    self.step_budget = @rego_vm.StepBudget(limit)
  })
  setup.when0("model policy resolution runs", () => {
    let catalog = self.current_catalog()
    self.outcome = Some(self.resolve_with_catalog(catalog))
  })
  setup.when0("model policy resolution runs on reversed catalog order", () => {
    let catalog = self.current_catalog()
    self.outcome = Some(self.resolve_with_catalog(catalog))
    let rev = self.descriptors.rev()
    let rev_catalog = @model_policy.ModelCatalog(rev[:])
    self.other_outcome = Some(self.resolve_with_catalog(rev_catalog))
  })
  setup.when0("building the model catalog", () => {
    try {
      let _ = @model_policy.ModelCatalog(self.descriptors[:])
      self.catalog_error = ""
    } catch {
      @model_policy.ConflictingMetadata(provider~, id~) =>
        self.catalog_error = "ConflictingMetadata(\{provider}, \{id})"
      @model_policy.CatalogTooLarge(max~, actual~) =>
        self.catalog_error = "CatalogTooLarge(\{max}, \{actual})"
    }
  })
  setup.when1("checking narrowing compatibility of update YAML:", (
    doc : @moonspec.DocString,
  ) => {
    let catalog = self.current_catalog()
    let ceiling = @model_policy.EffectiveCeiling::from_stack(
      catalog,
      self.current_stack(),
      prior_steps=self.prior_steps[:],
      step_budget=self.step_budget,
    )
    let update_policy = @model_policy.parse_level_policy_yaml(doc.content)
    try {
      let _ = @model_policy.check_narrowing_compatible(
        ceiling,
        update_policy,
        prior_steps=self.prior_steps[:],
      )
      self.widening_error = ""
    } catch {
      @model_policy.ExcludedModelReallowed(..) =>
        self.widening_error = "ExcludedModelReallowed"
      @model_policy.OutsideHigherAllowlist(..) =>
        self.widening_error = "OutsideHigherAllowlist"
      @model_policy.InvalidDefault(..) => self.widening_error = "InvalidDefault"
      @model_policy.EvaluationBlocked(..) =>
        self.widening_error = "EvaluationBlocked"
    }
  })
  setup.when1("a hostile resource bound {string} is tested", (kind : String) => {
    match kind {
      "catalog-257" => {
        let items : Array[@agents_core.ModelDescriptor] = []
        for i in 0..<257 {
          items.push(mk_desc("codex", "m-\{i}", Some("gpt"), Some("1.0")))
        }
        try {
          let _ = @model_policy.ModelCatalog(items[:])
          self.resource_error = ""
        } catch {
          @model_policy.CatalogTooLarge(max=256, actual=257) =>
            self.resource_error = "CatalogTooLarge(256)"
          err => self.resource_error = "\{err}"
        }
      }
      "rego-65kiB" => {
        let src = "package p\n# " + "x".repeat(65_540) + "\nallow := true\n"
        try {
          let _ = @model_policy.RegoModelPolicy(src)
          self.resource_error = ""
        } catch {
          @model_policy.RegoSourceTooLarge(max_bytes=65536, ..) =>
            self.resource_error = "RegoSourceTooLarge(65536)"
          err => self.resource_error = "\{err}"
        }
      }
      "glob-depth-17" => {
        let pat = "{".repeat(17) + "a" + "}".repeat(17)
        try {
          let _ = @pattern.GlobPattern::compile(pat)
          self.resource_error = ""
        } catch {
          @pattern.NestingTooDeep(max_depth=16) =>
            self.resource_error = "NestingTooDeep(16)"
          err => self.resource_error = "\{err}"
        }
      }
      "regex-nfa-2049" =>
        try {
          let _ = @pattern.RegexPattern::compile("((a{20}){20}){20}")
          self.resource_error = ""
        } catch {
          @pattern.ProgramTooLarge(max_instructions=2048) =>
            self.resource_error = "ProgramTooLarge(2048)"
          err => self.resource_error = "\{err}"
        }
      _ => fail("unknown hostile bound kind: \{kind}")
    }
  })
  setup.then1("the approved model is {string}", (expected : String) => {
    guard self.outcome is Some(@model_policy.Selected(approved)) else {
      fail("expected Selected outcome")
    }
    let actual = "\{approved.provider()}/\{approved.model_id()}"
    let audit = approved.audit()
    let rt = @model_policy.decode_model_audit_record_string(
      @model_policy.encode_model_audit_record_string(audit),
    )
    @expect.expect_all(s => {
      s.expect(actual).to_equal(expected)
      s.expect(audit.trace().length()).to_equal(5)
      s.expect(audit.blocked_reason()).to_equal(None)
      s.expect(rt).to_equal(audit)
    })
  })
  setup.then2("resolution is blocked with {string} at {string}", (
    reason_kind : String,
    source_name : String,
  ) => {
    guard self.outcome is Some(@model_policy.Blocked(item)) else {
      fail("expected Blocked outcome")
    }
    let actual_kind = match item.reason() {
      @model_policy.DefaultUnknown(..) => "DefaultUnknown"
      @model_policy.DefaultExcluded(..) => "DefaultExcluded"
      @model_policy.DefaultUnavailable(..) => "DefaultUnavailable"
      @model_policy.NoAllowedModel(..) => "NoAllowedModel"
      @model_policy.NoDefaultConfigured(..) => "NoDefaultConfigured"
      @model_policy.PriorStepMissing(..) => "PriorStepMissing"
      @model_policy.RegoEvaluationError(
        detail=@model_policy.BuiltinFailure(..),
        ..
      ) => "BuiltinFailure"
      @model_policy.RegoEvaluationError(
        detail=@model_policy.BudgetExceeded(..),
        ..
      ) => "BudgetExceeded"
      @model_policy.RegoEvaluationError(..) => "RegoEvaluationError"
      @model_policy.ResourceLimitExceeded(..) => "ResourceLimitExceeded"
    }
    let actual_source = match item.blocking_source() {
      @model_policy.PolicyLevel(lv) => lv.label()
      @model_policy.RuntimeAvailability => "RuntimeAvailability"
    }
    let rt = @model_policy.decode_blocked_action_item_string(
      @model_policy.encode_blocked_action_item_string(item),
    )
    @expect.expect_all(s => {
      s.expect(actual_kind).to_equal(reason_kind)
      s.expect(actual_source).to_equal(source_name)
      s.expect(item.audit().trace().length()).to_equal(5)
      s.expect(!item.suggested_actions().is_empty()).to_equal(true)
      s.expect(rt).to_equal(item)
    })
  })
  setup.then2("audit level {string} has status {string}", (
    level_name : String,
    expected_status : String,
  ) => {
    guard self.outcome is Some(outcome) else { fail("no resolution outcome") }
    let target = parse_level(level_name)
    let mut found = ""
    for entry in outcome.audit().trace() {
      if entry.level() == target {
        found = match entry.status() {
          @model_policy.Evaluated(_) => "Evaluated"
          @model_policy.Blocked(_) => "Blocked"
          @model_policy.NotEvaluated => "NotEvaluated"
        }
      }
    }
    @expect.expect(found).to_equal(expected_status)
  })
  setup.then2("audit level {string} recorded {int} layers", (
    level_name : String,
    expected_count : Int32,
  ) => {
    guard self.outcome is Some(outcome) else { fail("no resolution outcome") }
    let target = parse_level(level_name)
    let mut count = -1
    for entry in outcome.audit().trace() {
      if entry.level() == target {
        count = match entry.status() {
          @model_policy.Evaluated(sum) => sum.layer_traces().length()
          @model_policy.Blocked(sum) => sum.layer_traces().length()
          @model_policy.NotEvaluated => 0
        }
      }
    }
    @expect.expect(count).to_equal(expected_count)
  })
  setup.then1("catalog construction fails with {string}", (expected : String) => {
    @expect.expect(self.catalog_error).to_equal(expected)
  })
  setup.then1("narrowing compatibility fails with {string}", (expected : String) => {
    @expect.expect(self.widening_error).to_equal(expected)
  })
  setup.then1("the hostile resource check fails with {string}", (
    expected : String,
  ) => @expect.expect(self.resource_error).to_equal(expected))
  setup.then0("both catalog orders produce identical outcomes and audit JSON", () => {
    guard self.outcome is Some(a) else { fail("missing outcome a") }
    guard self.other_outcome is Some(b) else { fail("missing outcome b") }
    let json_a = @model_policy.encode_model_audit_record_string(a.audit())
    let json_b = @model_policy.encode_model_audit_record_string(b.audit())
    @expect.expect_all(s => {
      s.expect(a).to_equal(b)
      s.expect(json_a).to_equal(json_b)
    })
  })
}

///|
let model_policy_feature : String =
  #|Feature: Five-level AI model selection policy evaluation
  #|
  #|  Scenario: Multi-stage implement to review workflow enforces family separation
  #|    Given a cataloged model for provider "claude" named "claude-sonnet-4.6" with family "claude" and version "4.6"
  #|    And a cataloged model for provider "codex" named "gpt-5.4" with family "gpt" and version "5.4"
  #|    And a cataloged model for provider "codex" named "gpt-5-preview" with family "gpt" and version "5.0-preview"
  #|    And a "Workspace" policy layer "ws-eng" with YAML:
  #|      """
  #|      default: claude/claude-sonnet-4.6
  #|      allow:
  #|        - provider: claude
  #|        - provider: codex
  #|      exclude:
  #|        - id: "*-preview*"
  #|      """
  #|    And a "Stage" policy layer "stage-review" with YAML:
  #|      """
  #|      default:
  #|        provider: codex
  #|        id: gpt-5.4
  #|      different-family-from: implement
  #|      """
  #|    And prior step "implement" selected provider "claude" model "claude-sonnet-4.6" with family "claude"
  #|    When model policy resolution runs
  #|    Then the approved model is "codex/gpt-5.4"
  #|    And audit level "Workspace" has status "Evaluated"
  #|    And audit level "Run" has status "Evaluated"
  #|
  #|  Scenario: Nested workflow and run chains preserve provenance and reject widening updates
  #|    Given a cataloged model for provider "claude" named "claude-sonnet-4.6" with family "claude" and version "4.6"
  #|    And a cataloged model for provider "codex" named "gpt-5.4" with family "gpt" and version "5.4"
  #|    And a cataloged model for provider "codex" named "gpt-4o-mini" with family "gpt" and version "4o"
  #|    And a "Workflow" policy layer "wf-outer" with YAML:
  #|      """
  #|      allow:
  #|        - provider: claude
  #|        - provider: codex
  #|      """
  #|    And a "Workflow" policy layer "wf-inner" with YAML:
  #|      """
  #|      allow:
  #|        - provider: codex
  #|      """
  #|    And a "Run" policy layer "run-parent" with YAML:
  #|      """
  #|      exclude:
  #|        - id: "gpt-4o-mini"
  #|      """
  #|    And a "Run" policy layer "run-child" with YAML:
  #|      """
  #|      default: codex/gpt-5.4
  #|      """
  #|    When model policy resolution runs
  #|    Then the approved model is "codex/gpt-5.4"
  #|    And audit level "Workflow" recorded 2 layers
  #|    And audit level "Run" recorded 2 layers
  #|    When checking narrowing compatibility of update YAML:
  #|      """
  #|      allow:
  #|        - provider: codex
  #|          id: "gpt-4o-mini"
  #|      """
  #|    Then narrowing compatibility fails with "ExcludedModelReallowed"
  #|
  #|  Scenario: Absent family metadata is excluded fail-closed while scoped provider exclude preserves unrelated raw models
  #|    Given a raw uncataloged model for provider "codex" named "custom-gpt"
  #|    And a raw uncataloged model for provider "claude" named "custom-claude"
  #|    And a "Workspace" policy layer "ws-fail-closed" with YAML:
  #|      """
  #|      exclude:
  #|        - provider: codex
  #|          family: gpt
  #|      """
  #|    When model policy resolution runs
  #|    Then the approved model is "claude/custom-claude"
  #|
  #|  Scenario: Conflicting catalog metadata for same provider and id is rejected
  #|    Given a cataloged model for provider "codex" named "gpt-5.4" with family "gpt" and version "5.4"
  #|    And a raw uncataloged model for provider "codex" named "gpt-5.4"
  #|    When building the model catalog
  #|    Then catalog construction fails with "ConflictingMetadata(codex, gpt-5.4)"
  #|
  #|  Scenario: Failing built-in inside Rego deny rule fails closed across all targets
  #|    Given a cataloged model for provider "codex" named "gpt-5.4" with family "gpt" and version "5.4"
  #|    And a "Stage" policy layer "stage-rego" with YAML:
  #|      """
  #|      rego: |
  #|        package model.policy
  #|        deny contains "bad" if {
  #|          glob.match("[unclosed", null, input.candidate.id)
  #|        }
  #|      """
  #|    When model policy resolution runs
  #|    Then resolution is blocked with "BuiltinFailure" at "stage"
  #|    And audit level "Stage" has status "Blocked"
  #|    And audit level "Step" has status "NotEvaluated"
  #|    And audit level "Run" has status "NotEvaluated"
  #|
  #|  Scenario: Workspace Rego budget exhaustion marks later levels NotEvaluated
  #|    Given a cataloged model for provider "claude" named "claude-sonnet-4.6" with family "claude" and version "4.6"
  #|    And a cataloged model for provider "codex" named "gpt-5.4" with family "gpt" and version "5.4"
  #|    And a cataloged model for provider "gemini" named "gemini-2.5-pro" with family "gemini" and version "2.5"
  #|    And a "Workspace" policy layer "ws-budget" with YAML:
  #|      """
  #|      rego: |
  #|        package model.policy
  #|        deny contains "none" if {
  #|          input.candidate.provider == "never"
  #|          some x in [1, 2, 3, 4]
  #|          x > 10
  #|        }
  #|      """
  #|    And an aggregate VM step budget of 10
  #|    When model policy resolution runs
  #|    Then resolution is blocked with "BudgetExceeded" at "workspace"
  #|    And audit level "Workspace" has status "Blocked"
  #|    And audit level "Workflow" has status "NotEvaluated"
  #|    And audit level "Stage" has status "NotEvaluated"
  #|    And audit level "Step" has status "NotEvaluated"
  #|    And audit level "Run" has status "NotEvaluated"
  #|
  #|  Scenario: Distinct blocked reasons prevent silent fallback for unknown, excluded, and unavailable defaults
  #|    Given a cataloged model for provider "claude" named "claude-sonnet-4.6" with family "claude" and version "4.6"
  #|    And a cataloged model for provider "codex" named "gpt-5.4" with family "gpt" and version "5.4"
  #|    And a "Stage" policy layer "stage-unknown" with YAML:
  #|      """
  #|      default: codex/nonexistent-model
  #|      """
  #|    When model policy resolution runs
  #|    Then resolution is blocked with "DefaultUnknown" at "stage"
  #|
  #|  Scenario: Excluded default fails closed without falling back to higher workspace default
  #|    Given a cataloged model for provider "claude" named "claude-sonnet-4.6" with family "claude" and version "4.6"
  #|    And a cataloged model for provider "codex" named "gpt-5.4" with family "gpt" and version "5.4"
  #|    And a "Workspace" policy layer "ws" with YAML:
  #|      """
  #|      default: claude/claude-sonnet-4.6
  #|      exclude:
  #|        - provider: codex
  #|      """
  #|    And a "Run" policy layer "run-1" with YAML:
  #|      """
  #|      default: codex/gpt-5.4
  #|      """
  #|    When model policy resolution runs
  #|    Then resolution is blocked with "DefaultExcluded" at "workspace"
  #|
  #|  Scenario: Unavailable default fails closed at RuntimeAvailability without fallback
  #|    Given a cataloged model for provider "claude" named "claude-sonnet-4.6" with family "claude" and version "4.6"
  #|    And a cataloged model for provider "codex" named "gpt-5.4" with family "gpt" and version "5.4"
  #|    And only model "claude/claude-sonnet-4.6" is available at runtime
  #|    And a "Stage" policy layer "stage-def" with YAML:
  #|      """
  #|      default: codex/gpt-5.4
  #|      """
  #|    When model policy resolution runs
  #|    Then resolution is blocked with "DefaultUnavailable" at "RuntimeAvailability"
  #|
  #|  Scenario: Zero allowed models blocks with NoAllowedModel at the blocking level
  #|    Given a cataloged model for provider "claude" named "claude-sonnet-4.6" with family "claude" and version "4.6"
  #|    And a "Stage" policy layer "stage-empty" with YAML:
  #|      """
  #|      exclude:
  #|        - provider: claude
  #|      """
  #|    When model policy resolution runs
  #|    Then resolution is blocked with "NoAllowedModel" at "stage"
  #|
  #|  Scenario: Resolution outcome and audit JSON are independent of catalog order
  #|    Given a cataloged model for provider "codex" named "gpt-5.4" with family "gpt" and version "5.4"
  #|    And a cataloged model for provider "claude" named "claude-sonnet-4.6" with family "claude" and version "4.6"
  #|    And a "Workspace" policy layer "ws-order" with YAML:
  #|      """
  #|      default: claude/claude-sonnet-4.6
  #|      """
  #|    When model policy resolution runs on reversed catalog order
  #|    Then both catalog orders produce identical outcomes and audit JSON
  #|
  #|  Scenario: Hostile catalog, Rego source, glob nesting, and NFA expansion limits fail closed
  #|    When a hostile resource bound "catalog-257" is tested
  #|    Then the hostile resource check fails with "CatalogTooLarge(256)"
  #|    When a hostile resource bound "rego-65kiB" is tested
  #|    Then the hostile resource check fails with "RegoSourceTooLarge(65536)"
  #|    When a hostile resource bound "glob-depth-17" is tested
  #|    Then the hostile resource check fails with "NestingTooDeep(16)"
  #|    When a hostile resource bound "regex-nfa-2049" is tested
  #|    Then the hostile resource check fails with "ProgramTooLarge(2048)"
  #|

///|
test "acceptance: five-level workflow model selection policy" {
  let options = @moonspec.RunOptions([
    @moonspec.FeatureSource::Text(
      "features/model-policy.feature", model_policy_feature,
    ),
  ])
  @moonspec.run_or_fail_sync(() => ModelPolicyWorld(), options)
}
