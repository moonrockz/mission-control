// Pure Change 2 (`moonrockz/mission-control-agents/model_policy`) integration
// for live workflow runs (design LRUN-3).
//
// Zero duplicate glob, cross-step, or Rego matching logic: composes
// `workspace -> workflow_chain -> stage -> step -> parent_run_chain -> run`
// into `@model_policy.PolicyStack` and delegates directly to
// `EffectiveCeiling::from_stack`, `check_narrowing_compatible`, and
// `resolve_model`.

///|
/// Raised when converting a wire policy or parsing a workflow YAML policy fails.
#derive(Eq, Debug)
pub(all) suberror LiveRunPolicyError {
  InvalidPolicy(String)
}

///|
pub fn LiveRunPolicyError::message(self : LiveRunPolicyError) -> String {
  match self {
    InvalidPolicy(reason) => reason
  }
}

///|
/// Converts a wire `WireExactModelSelector` into Change 2's `ExactModelSelector`.
pub fn exact_selector_from_wire(
  sel : @app.WireExactModelSelector,
) -> @model_policy.ExactModelSelector raise LiveRunPolicyError {
  let provider = @agents_core.ProviderId(sel.provider()) catch {
    err =>
      raise InvalidPolicy("invalid provider '\{sel.provider()}': \{Repr(err)}")
  }
  let id = @agents_core.ModelName(sel.id()) catch {
    err => raise InvalidPolicy("invalid model id '\{sel.id()}': \{Repr(err)}")
  }
  @model_policy.ExactModelSelector(provider~, id~) catch {
    err => raise InvalidPolicy("invalid exact model selector: \{err}")
  }
}

///|
/// Converts Change 2's `ExactModelSelector` to wire DTO form.
pub fn exact_selector_to_wire(
  sel : @model_policy.ExactModelSelector,
) -> @app.WireExactModelSelector {
  @app.WireExactModelSelector(
    provider=sel.provider().as_string(),
    id=sel.id().as_string(),
  ) catch {
    _ => abort("valid ExactModelSelector converts to WireExactModelSelector")
  }
}

///|
/// Converts a wire `WirePolicyLayer` into Change 2's `LevelPolicy`.
pub fn level_policy_from_wire(
  wire : @app.WirePolicyLayer,
) -> @model_policy.LevelPolicy raise LiveRunPolicyError {
  let default_model : @model_policy.ExactModelSelector? = match
    wire.default_model {
    Some(sel) => Some(exact_selector_from_wire(sel))
    None => None
  }
  let allow : Array[@model_policy.ModelMatcher] = []
  for m in wire.allow {
    let parsed = @model_policy.ModelMatcher(
      provider?=m.provider(),
      family?=m.family(),
      version?=m.version(),
      id?=m.id(),
    ) catch {
      err => raise InvalidPolicy("invalid allow matcher: \{err}")
    }
    allow.push(parsed)
  }
  let exclude : Array[@model_policy.ModelMatcher] = []
  for m in wire.exclude {
    let parsed = @model_policy.ModelMatcher(
      provider?=m.provider(),
      family?=m.family(),
      version?=m.version(),
      id?=m.id(),
    ) catch {
      err => raise InvalidPolicy("invalid exclude matcher: \{err}")
    }
    exclude.push(parsed)
  }
  let different_family_from : Array[@model_policy.StepReference] = []
  for raw in wire.different_family_from {
    let step_ref = @model_policy.StepReference(raw) catch {
      err =>
        raise InvalidPolicy(
          "invalid different-family-from reference '\{raw}': \{err}",
        )
    }
    different_family_from.push(step_ref)
  }
  let different_model_from : Array[@model_policy.StepReference] = []
  for raw in wire.different_model_from {
    let step_ref = @model_policy.StepReference(raw) catch {
      err =>
        raise InvalidPolicy(
          "invalid different-model-from reference '\{raw}': \{err}",
        )
    }
    different_model_from.push(step_ref)
  }
  let rego : @model_policy.RegoModelPolicy? = match wire.rego_source {
    Some(src) => {
      let compiled = @model_policy.RegoModelPolicy(src) catch {
        err => raise InvalidPolicy("invalid Rego model policy: \{err}")
      }
      Some(compiled)
    }
    None => None
  }
  @model_policy.LevelPolicy(
    default_model?,
    allow=allow[:],
    exclude=exclude[:],
    different_family_from=different_family_from[:],
    different_model_from=different_model_from[:],
    rego?,
  )
}

///|
/// Converts Change 2's `LevelPolicy` into a serializable `WirePolicyLayer`.
pub fn level_policy_to_wire(
  policy : @model_policy.LevelPolicy,
) -> @app.WirePolicyLayer {
  let matcher_to_wire = (m : @model_policy.ModelMatcher) => {
    @app.WireModelMatcher(
      provider?=m.provider_pattern().map(p => p.source()),
      family?=m.family_pattern().map(p => p.source()),
      version?=m.version_pattern().map(p => p.source()),
      id?=m.id_pattern().map(p => p.source()),
    ) catch {
      _ => abort("valid ModelMatcher converts to WireModelMatcher")
    }
  }
  {
    default_model: policy.default_model().map(exact_selector_to_wire),
    allow: ReadOnlyArray::from_array(
      policy.allow().iter().map(matcher_to_wire).collect(),
    ),
    exclude: ReadOnlyArray::from_array(
      policy.exclude().iter().map(matcher_to_wire).collect(),
    ),
    different_family_from: ReadOnlyArray::from_array(
      policy.different_family_from().iter().map(r => r.as_string()).collect(),
    ),
    different_model_from: ReadOnlyArray::from_array(
      policy.different_model_from().iter().map(r => r.as_string()).collect(),
    ),
    rego_source: policy.rego().map(r => r.source()),
  }
}

///|
/// Parses a declarative YAML model policy block into a `PolicyLayer` with
/// provenance `layer_id`.
pub fn parse_policy_layer_yaml(
  layer_id : String,
  yaml : String,
) -> @model_policy.PolicyLayer raise LiveRunPolicyError {
  let id = @model_policy.LayerId(layer_id) catch {
    err => raise InvalidPolicy("invalid layer id '\{layer_id}': \{err}")
  }
  let policy = @model_policy.parse_level_policy_yaml(yaml) catch {
    err =>
      raise InvalidPolicy("invalid model policy YAML in '\{layer_id}': \{err}")
  }
  @model_policy.PolicyLayer(layer_id=id, policy~)
}

///|
/// Wraps a `LevelPolicy` as a `PolicyLayer` with provenance `layer_id`.
pub fn make_policy_layer(
  layer_id : String,
  policy : @model_policy.LevelPolicy,
) -> @model_policy.PolicyLayer raise LiveRunPolicyError {
  let id = @model_policy.LayerId(layer_id) catch {
    err => raise InvalidPolicy("invalid layer id '\{layer_id}': \{err}")
  }
  @model_policy.PolicyLayer(layer_id=id, policy~)
}

///|
/// Builds the default trusted `ModelCatalog` of standard Mission Control agent
/// models across Claude and Codex providers (used when a workspace does not
/// supply a custom catalog).
pub fn default_model_catalog() -> @model_policy.ModelCatalog {
  let make = (provider : String, id : String, family : String, version : String) => {
    let p = @agents_core.ProviderId(provider) catch {
      _ => abort("builtin provider id valid")
    }
    let m = @agents_core.ModelName(id) catch {
      _ => abort("builtin model name valid")
    }
    let f = @agents_core.ModelFamily(family) catch {
      _ => abort("builtin model family valid")
    }
    let v = @agents_core.ModelVersion(version) catch {
      _ => abort("builtin model version valid")
    }
    @agents_core.ModelDescriptor(provider=p, id=m, family=f, version=v)
  }
  let entries : Array[@agents_core.ModelDescriptor] = [
    make("claude", "claude-opus-4.6", "claude", "4.6"),
    make("claude", "claude-sonnet-4.6", "claude", "4.6"),
    make("claude", "claude-haiku-4.5", "claude", "4.5"),
    make("codex", "gpt-5.4", "gpt", "5.4"),
    make("codex", "gpt-5.3-codex", "gpt", "5.3"),
    make("codex", "gpt-5-preview", "gpt", "5.0-preview"),
    make("codex", "gpt-4o", "gpt", "4o"),
    make("codex", "gpt-4o-mini", "gpt", "4o-mini"),
    make("gemini", "gemini-2.5-pro", "gemini", "2.5"),
  ]
  @model_policy.ModelCatalog(entries[:]) catch {
    _ => abort("builtin model catalog is valid")
  }
}

///|
/// Extracts the ordered workflow, stage, and step `PolicyLayer`s from a chain
/// of resolved Change 1 `EffectiveWorkflow`s (outermost ancestor workflow down
/// to active nested workflow), plus the active stage and optional step.
pub fn extract_workflow_policy_layers(
  workflow_chain : ArrayView[@workflows.EffectiveWorkflow],
  stage_id : @workflows.StageId,
  step_id : @workflows.StepId?,
) -> (
  ReadOnlyArray[@model_policy.PolicyLayer],
  @model_policy.PolicyLayer?,
  @model_policy.PolicyLayer?,
) raise LiveRunPolicyError {
  let wf_layers : Array[@model_policy.PolicyLayer] = []
  for wf in workflow_chain {
    if wf.model_policy_yaml is Some(yaml) {
      wf_layers.push(
        parse_policy_layer_yaml("workflow:\{wf.name.to_string()}", yaml),
      )
    }
  }
  let mut stage_layer : @model_policy.PolicyLayer? = None
  let mut step_layer : @model_policy.PolicyLayer? = None
  if workflow_chain.last() is Some(active_wf) {
    if active_wf.stage(stage_id) is Some(stage) {
      if stage.model_policy_yaml is Some(yaml) {
        stage_layer = Some(
          parse_policy_layer_yaml(
            "stage:\{active_wf.name.to_string()}:\{stage.id.to_string()}",
            yaml,
          ),
        )
      }
      if step_id is Some(sid) {
        for st in stage.stage_steps {
          if st.id == sid {
            if st.model_policy_yaml is Some(yaml) {
              step_layer = Some(
                parse_policy_layer_yaml(
                  "step:\{active_wf.name.to_string()}:\{stage.id.to_string()}:\{st.id.to_string()}",
                  yaml,
                ),
              )
            }
            break
          }
        }
      }
    }
  }
  (ReadOnlyArray::from_array(wf_layers), stage_layer, step_layer)
}

///|
/// Composes the full five-level `PolicyStack` in exact order:
/// `workspace -> workflow_chain -> stage -> step -> parent_run_chain -> run`.
pub fn compose_policy_stack(
  workspace? : @model_policy.PolicyLayer,
  workflow_chain~ : ArrayView[@model_policy.PolicyLayer] = [],
  stage? : @model_policy.PolicyLayer,
  step? : @model_policy.PolicyLayer,
  parent_run_chain~ : ArrayView[@model_policy.PolicyLayer] = [],
  run_layers~ : ArrayView[@model_policy.PolicyLayer] = [],
) -> @model_policy.PolicyStack {
  let all_runs : Array[@model_policy.PolicyLayer] = []
  for layer in parent_run_chain {
    all_runs.push(layer)
  }
  for layer in run_layers {
    all_runs.push(layer)
  }
  @model_policy.PolicyStack(
    workspace?,
    workflow_chain~,
    stage?,
    step?,
    run_chain=all_runs[:],
  )
}

///|
/// Authoritative pure model-policy evaluation delegating directly to Change 2's
/// `@model_policy.resolve_model`.
pub fn evaluate_model_policy(
  catalog~ : @model_policy.ModelCatalog,
  available~ : ArrayView[@model_policy.ExactModelSelector],
  stack~ : @model_policy.PolicyStack,
  prior_steps~ : ArrayView[@model_policy.PriorStepSelection] = [],
  context~ : @model_policy.ResolutionContext = @model_policy.ResolutionContext(),
) -> @model_policy.ResolutionOutcome {
  let req = @model_policy.ResolutionRequest(
    catalog~,
    available~,
    stack~,
    prior_steps~,
    context~,
  )
  @model_policy.resolve_model(req)
}

///|
/// Builds a `ResolutionContext` from workflow/stage/step/run identifiers.
pub fn build_resolution_context(
  workflow~ : @app.WireWorkflowName,
  stage~ : @app.WireStageId,
  step? : @app.WireStepId,
  run_id~ : @app.LiveRunId,
) -> @model_policy.ResolutionContext {
  let workflow_id : @model_policy.ScopeId? = Some(
    @model_policy.ScopeId(workflow.to_string()),
  ) catch {
    _ => None
  }
  let stage_id : @model_policy.ScopeId? = Some(
    @model_policy.ScopeId(stage.to_string()),
  ) catch {
    _ => None
  }
  let step_id : @model_policy.ScopeId? = match step {
    Some(s) => Some(@model_policy.ScopeId(s.to_string())) catch { _ => None }
    None => None
  }
  let run_scope : @model_policy.ScopeId? = Some(
    @model_policy.ScopeId(run_id.to_string()),
  ) catch {
    _ => None
  }
  @model_policy.ResolutionContext(
    workflow_id?,
    stage_id?,
    step_id?,
    run_id?=run_scope,
  )
}

///|
/// Builds a compact `WireModelAuditSummary` from a Change 2 `ModelAuditRecord`.
pub fn audit_summary_of(
  record : @model_policy.ModelAuditRecord,
  recorded_at : @app.UnixMillis,
) -> @app.WireModelAuditSummary {
  match record.outcome() {
    Selected(desc) =>
      {
        provider: Some(desc.provider().as_string()),
        model: Some(desc.id().as_string()),
        family: desc.family().map(f => f.as_string()),
        version: desc.version().map(v => v.as_string()),
        outcome: Selected,
        blocked_reason: None,
        recorded_at,
      }
    Blocked(reason) =>
      {
        provider: None,
        model: None,
        family: None,
        version: None,
        outcome: Blocked,
        blocked_reason: Some(block_reason_label(reason)),
        recorded_at,
      }
  }
}

///|
/// Short deterministic reason code/description for a Change 2 `BlockReason`.
pub fn block_reason_label(reason : @model_policy.BlockReason) -> String {
  match reason {
    DefaultUnknown(declared_at~, selector~) =>
      "DefaultUnknown(\{declared_at}: \{selector})"
    DefaultExcluded(blocking_level~, declared_at~, selector~) =>
      "DefaultExcluded(\{selector} declared at \{declared_at}, blocked at \{blocking_level})"
    DefaultUnavailable(declared_at~, selector~) =>
      "DefaultUnavailable(\{selector} declared at \{declared_at})"
    NoAllowedModel(level~) =>
      match level {
        Some(lv) => "NoAllowedModel(\{lv})"
        None => "NoAllowedModel(RuntimeAvailability)"
      }
    NoDefaultConfigured(candidates~) =>
      "NoDefaultConfigured(\{candidates.length()} candidates)"
    PriorStepMissing(level~, reference~) =>
      "PriorStepMissing(\{level}: \{reference})"
    RegoEvaluationError(level~, detail~) =>
      "RegoEvaluationError(\{level}: \{detail})"
    ResourceLimitExceeded(level~, detail~) =>
      match level {
        Some(lv) => "ResourceLimitExceeded(\{lv}: \{detail})"
        None => "ResourceLimitExceeded(\{detail})"
      }
  }
}

///|
pub extend LiveRunPolicyError with Eq::{not_equal, equal}

///|
pub extend LiveRunPolicyError with @debug.Debug::{to_repr}
