///|
/// Detailed cause of a fail-closed Rego evaluation error.
#derive(Eq, Debug)
pub(all) enum RegoEvalErrorDetail {
  /// The shared aggregate VM step budget was exhausted.
  BudgetExceeded(limit~ : Int32, consumed~ : Int32)
  /// A built-in failed under mandatory `strict_builtin_errors = true`.
  BuiltinFailure(name~ : String, message~ : String)
  /// A Rego rule produced conflicting values at runtime.
  VmConflict(path~ : String, message~ : String)
  /// An arithmetic built-in exceeded the decimal digit limit.
  DecimalLimit(name~ : String, digits~ : Int64)
  /// A Rego entrypoint returned a value outside the boolean `allow` or
  /// string-set `deny` contract.
  InvalidOutputShape(entrypoint~ : String, expected~ : String, actual~ : String)
}

///|
pub impl Show for RegoEvalErrorDetail with fn output(self, logger) {
  match self {
    BudgetExceeded(limit~, consumed~) =>
      logger.write_string(
        "BudgetExceeded (consumed \{consumed} of \{limit} steps)",
      )
    BuiltinFailure(name~, message~) =>
      logger.write_string("BuiltinFailure in `\{name}`: \{message}")
    VmConflict(path~, message~) =>
      logger.write_string("VmConflict at `\{path}`: \{message}")
    DecimalLimit(name~, digits~) =>
      logger.write_string("DecimalLimit in `\{name}` (\{digits} digits)")
    InvalidOutputShape(entrypoint~, expected~, actual~) =>
      logger.write_string(
        "InvalidOutputShape from `\{entrypoint}`: expected \{expected}, got \{actual}",
      )
  }
}

///|
/// Distinct typed reason explaining why model resolution failed closed.
#derive(Eq, Debug)
pub(all) enum BlockReason {
  /// The effective exact default is absent from the trusted `ModelCatalog`.
  DefaultUnknown(declared_at~ : PolicyLevel, selector~ : ExactModelSelector)
  /// The effective exact default is cataloged but excluded by policy.
  DefaultExcluded(
    blocking_level~ : PolicyLevel,
    declared_at~ : PolicyLevel,
    selector~ : ExactModelSelector,
  )
  /// The effective exact default is allowed by policy but unavailable at runtime.
  DefaultUnavailable(declared_at~ : PolicyLevel, selector~ : ExactModelSelector)
  /// Zero candidates survived policy narrowing (at `Some(level)`) or runtime
  /// availability intersection (`None`).
  NoAllowedModel(level~ : PolicyLevel?)
  /// Multiple allowed and available candidates remain without any declared
  /// exact default.
  NoDefaultConfigured(candidates~ : ReadOnlyArray[@agents_core.ModelDescriptor])
  /// A cross-step relation referenced a prior stage or step absent from
  /// `prior_steps`.
  PriorStepMissing(level~ : PolicyLevel, reference~ : StepReference)
  /// Evaluating a layer's Rego policy failed closed.
  RegoEvaluationError(level~ : PolicyLevel, detail~ : RegoEvalErrorDetail)
  /// A resource limit was exceeded during resolution.
  ResourceLimitExceeded(level~ : PolicyLevel?, detail~ : String)
}

///|
/// Provenance trace for a single `PolicyLayer` inside a level (supporting
/// multiple layers in `workflow_chain` and `run_chain`).
#derive(Eq, Debug)
pub struct LayerEvaluationTrace {
  priv layer_id : LayerId
  priv candidates_before : Int32
  priv candidates_after : Int32
  priv matched_excludes : ReadOnlyArray[String]
  priv cross_step_denials : ReadOnlyArray[String]
  priv rego_denials : ReadOnlyArray[String]
  priv rego_steps_consumed : Int32
}

///|
/// Returns the provenance layer identifier.
pub fn LayerEvaluationTrace::layer_id(self : LayerEvaluationTrace) -> LayerId {
  self.layer_id
}

///|
/// Returns the surviving candidate count entering this layer.
pub fn LayerEvaluationTrace::candidates_before(
  self : LayerEvaluationTrace,
) -> Int32 {
  self.candidates_before
}

///|
/// Returns the surviving candidate count leaving this layer.
pub fn LayerEvaluationTrace::candidates_after(
  self : LayerEvaluationTrace,
) -> Int32 {
  self.candidates_after
}

///|
/// Returns descriptions of YAML `exclude` rules that removed candidates in this
/// layer.
pub fn LayerEvaluationTrace::matched_excludes(
  self : LayerEvaluationTrace,
) -> ReadOnlyArray[String] {
  self.matched_excludes
}

///|
/// Returns descriptions of cross-step (`different-family-from` /
/// `different-model-from`) denials in this layer.
pub fn LayerEvaluationTrace::cross_step_denials(
  self : LayerEvaluationTrace,
) -> ReadOnlyArray[String] {
  self.cross_step_denials
}

///|
/// Returns Rego denial reasons recorded in this layer.
pub fn LayerEvaluationTrace::rego_denials(
  self : LayerEvaluationTrace,
) -> ReadOnlyArray[String] {
  self.rego_denials
}

///|
/// Returns total Rego VM steps consumed by this layer.
pub fn LayerEvaluationTrace::rego_steps_consumed(
  self : LayerEvaluationTrace,
) -> Int32 {
  self.rego_steps_consumed
}

///|
/// Summary for a policy level that finished evaluation.
#derive(Eq, Debug)
pub struct LevelEvaluationSummary {
  priv layer_traces : ReadOnlyArray[LayerEvaluationTrace]
  priv candidates_before : Int32
  priv candidates_after : Int32
  priv rego_steps_consumed : Int32
}

///|
/// Returns per-layer traces evaluated at this level.
pub fn LevelEvaluationSummary::layer_traces(
  self : LevelEvaluationSummary,
) -> ReadOnlyArray[LayerEvaluationTrace] {
  self.layer_traces
}

///|
/// Returns the candidate count entering this level.
pub fn LevelEvaluationSummary::candidates_before(
  self : LevelEvaluationSummary,
) -> Int32 {
  self.candidates_before
}

///|
/// Returns the candidate count leaving this level.
pub fn LevelEvaluationSummary::candidates_after(
  self : LevelEvaluationSummary,
) -> Int32 {
  self.candidates_after
}

///|
/// Returns total Rego VM steps consumed at this level.
pub fn LevelEvaluationSummary::rego_steps_consumed(
  self : LevelEvaluationSummary,
) -> Int32 {
  self.rego_steps_consumed
}

///|
/// Summary for a policy level that halted resolution fail-closed.
#derive(Eq, Debug)
pub struct LevelBlockedSummary {
  priv layer_traces : ReadOnlyArray[LayerEvaluationTrace]
  priv candidates_before : Int32
  priv rego_steps_consumed : Int32
  priv reason : BlockReason
}

///|
/// Returns per-layer traces recorded up to the blocking halt at this level.
pub fn LevelBlockedSummary::layer_traces(
  self : LevelBlockedSummary,
) -> ReadOnlyArray[LayerEvaluationTrace] {
  self.layer_traces
}

///|
/// Returns the candidate count entering this level.
pub fn LevelBlockedSummary::candidates_before(
  self : LevelBlockedSummary,
) -> Int32 {
  self.candidates_before
}

///|
/// Returns total Rego VM steps consumed at this level prior to blocking.
pub fn LevelBlockedSummary::rego_steps_consumed(
  self : LevelBlockedSummary,
) -> Int32 {
  self.rego_steps_consumed
}

///|
/// Returns the `BlockReason` that halted evaluation at this level.
pub fn LevelBlockedSummary::reason(self : LevelBlockedSummary) -> BlockReason {
  self.reason
}

///|
/// Explicit execution status of one level inside `ModelAuditRecord::trace`.
#derive(Eq, Debug)
pub(all) enum LevelTraceStatus {
  Evaluated(LevelEvaluationSummary)
  Blocked(LevelBlockedSummary)
  NotEvaluated
}

///|
/// One ordered level entry (`Workspace..Run`) inside `ModelAuditRecord::trace`.
#derive(Eq, Debug)
pub struct LevelEvaluationTrace {
  priv level : PolicyLevel
  priv status : LevelTraceStatus
}

///|
/// Returns the policy level for this trace entry.
pub fn LevelEvaluationTrace::level(self : LevelEvaluationTrace) -> PolicyLevel {
  self.level
}

///|
/// Returns the explicit status (`Evaluated | Blocked | NotEvaluated`) for this
/// level.
pub fn LevelEvaluationTrace::status(
  self : LevelEvaluationTrace,
) -> LevelTraceStatus {
  self.status
}

///|
/// Records the narrowest declared exact default discovered in the policy stack.
#derive(Eq, Debug)
pub struct EffectiveDefaultRecord {
  priv level : PolicyLevel
  priv layer_id : LayerId?
  priv selector : ExactModelSelector
}

///|
/// Returns the level where the effective default was declared.
pub fn EffectiveDefaultRecord::level(
  self : EffectiveDefaultRecord,
) -> PolicyLevel {
  self.level
}

///|
/// Returns the provenance layer id where the effective default was declared.
pub fn EffectiveDefaultRecord::layer_id(
  self : EffectiveDefaultRecord,
) -> LayerId? {
  self.layer_id
}

///|
/// Returns the exact `(provider, id)` selector.
pub fn EffectiveDefaultRecord::selector(
  self : EffectiveDefaultRecord,
) -> ExactModelSelector {
  self.selector
}

///|
/// Exclusive outcome recorded inside a `ModelAuditRecord`, making
/// contradictory `(Some(resolved), Some(blocked_reason))` and `(None, None)`
/// states unrepresentable.
#derive(Eq, Debug)
pub(all) enum AuditOutcome {
  Selected(@agents_core.ModelDescriptor)
  Blocked(BlockReason)
}

///|
/// Immutable structured five-level audit record emitted by every model
/// resolution attempt.
///
/// `trace` always contains exactly five entries in `Workspace`, `Workflow`,
/// `Stage`, `Step`, `Run` order and is consistent with `outcome`.
#derive(Eq, Debug)
pub struct ModelAuditRecord {
  priv context : ResolutionContext
  priv outcome : AuditOutcome
  priv effective_default : EffectiveDefaultRecord?
  priv trace : ReadOnlyArray[LevelEvaluationTrace]
}

///|
/// Returns the resolution context attached to this audit record.
pub fn ModelAuditRecord::context(self : ModelAuditRecord) -> ResolutionContext {
  self.context
}

///|
/// Returns the exclusive resolution outcome (`Selected` or `Blocked`).
pub fn ModelAuditRecord::outcome(self : ModelAuditRecord) -> AuditOutcome {
  self.outcome
}

///|
/// Returns the selected `ModelDescriptor` when resolution succeeded, or `None`
/// when blocked.
pub fn ModelAuditRecord::resolved(
  self : ModelAuditRecord,
) -> @agents_core.ModelDescriptor? {
  match self.outcome {
    Selected(desc) => Some(desc)
    Blocked(_) => None
  }
}

///|
/// Returns the effective default declaration, if any layer declared `default`.
pub fn ModelAuditRecord::effective_default(
  self : ModelAuditRecord,
) -> EffectiveDefaultRecord? {
  self.effective_default
}

///|
/// Returns the five ordered level trace entries (`Workspace..Run`).
pub fn ModelAuditRecord::trace(
  self : ModelAuditRecord,
) -> ReadOnlyArray[LevelEvaluationTrace] {
  self.trace
}

///|
/// Returns the blocking reason when resolution failed closed, or `None` when
/// selected.
pub fn ModelAuditRecord::blocked_reason(
  self : ModelAuditRecord,
) -> BlockReason? {
  match self.outcome {
    Selected(_) => None
    Blocked(reason) => Some(reason)
  }
}

///|
/// Package-opaque immutable proof value constructible only by successful
/// `resolve_model` evaluation.
#derive(Eq, Debug)
pub struct ApprovedModelSelection {
  priv descriptor : @agents_core.ModelDescriptor
  priv audit : ModelAuditRecord
}

///|
/// Returns the approved model descriptor.
pub fn ApprovedModelSelection::descriptor(
  self : ApprovedModelSelection,
) -> @agents_core.ModelDescriptor {
  self.descriptor
}

///|
/// Returns the approved provider identifier.
pub fn ApprovedModelSelection::provider(
  self : ApprovedModelSelection,
) -> @agents_core.ProviderId {
  self.descriptor.provider()
}

///|
/// Returns the approved model identifier.
pub fn ApprovedModelSelection::model_id(
  self : ApprovedModelSelection,
) -> @agents_core.ModelName {
  self.descriptor.id()
}

///|
/// Returns the complete five-level audit record for this selection.
pub fn ApprovedModelSelection::audit(
  self : ApprovedModelSelection,
) -> ModelAuditRecord {
  self.audit
}

///|
/// Immutable fail-closed owner action item emitted when model selection is
/// blocked.
#derive(Eq, Debug)
pub struct BlockedActionItem {
  priv blocking_source : BlockingSource
  priv reason : BlockReason
  priv summary : String
  priv suggested_actions : ReadOnlyArray[String]
  priv audit : ModelAuditRecord
}

///|
/// Returns the blocking source (`PolicyLevel` or `RuntimeAvailability`).
pub fn BlockedActionItem::blocking_source(
  self : BlockedActionItem,
) -> BlockingSource {
  self.blocking_source
}

///|
/// Returns the distinct typed `BlockReason`.
pub fn BlockedActionItem::reason(self : BlockedActionItem) -> BlockReason {
  self.reason
}

///|
/// Returns the human-readable summary naming the blocking level and reason.
pub fn BlockedActionItem::summary(self : BlockedActionItem) -> String {
  self.summary
}

///|
/// Returns non-empty owner remediation next steps.
pub fn BlockedActionItem::suggested_actions(
  self : BlockedActionItem,
) -> ReadOnlyArray[String] {
  self.suggested_actions
}

///|
/// Returns the five-level audit record accompanying this blocked item.
pub fn BlockedActionItem::audit(self : BlockedActionItem) -> ModelAuditRecord {
  self.audit
}

///|
/// Outcome of pure five-level model policy resolution.
#derive(Eq, Debug)
pub(all) enum ResolutionOutcome {
  Selected(ApprovedModelSelection)
  Blocked(BlockedActionItem)
}

///|
/// Returns the `ModelAuditRecord` carried by either outcome branch.
pub fn ResolutionOutcome::audit(self : ResolutionOutcome) -> ModelAuditRecord {
  match self {
    Selected(selection) => selection.audit()
    Blocked(item) => item.audit()
  }
}
