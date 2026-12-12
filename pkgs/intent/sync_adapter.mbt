// Open-closed `IntentSyncAdapter` trait and functional wrapper for pluggable
// product-to-framework intent synchronization without performing I/O.

///|
/// Open extension point for SDD frameworks that support adopt, materialize,
/// and reconcile planning alongside read-only `IntentAdapter` projections.
/// Implementations are pure, perform zero I/O, and run on all four targets.
pub(open) trait IntentSyncAdapter {
  /// Stable lowercase identifier of this sync adapter (for example `"openspec"`
  /// or `"superpowers"`).
  fn adapter_id(Self) -> AdapterId
  /// Plans importing an unlinked framework artifact into a product knowledge
  /// bundle as a `Product Intent` document.
  fn plan_adopt(Self, AdoptInput) -> AdoptPlan raise IntentSyncError
  /// Plans generating native framework artifacts from a `Ready` product intent
  /// document with portable `mc-intent:` back-links.
  fn plan_materialize(Self, MaterializeInput) -> MaterializePlan raise IntentSyncError
  /// Plans a reviewable reconcile draft with explicit conflict reporting and a
  /// canonical `DraftDigest`.
  fn plan_reconcile(Self, ReconcileInput) -> ReconcileDraft raise IntentSyncError
}

///|
/// Functional wrapper turning three closures into an `IntentSyncAdapter` for
/// lightweight composition and testing.
pub struct FnIntentSyncAdapter {
  priv id : AdapterId
  priv adopt_fn : (AdoptInput) -> AdoptPlan raise IntentSyncError
  priv materialize_fn : (MaterializeInput) -> MaterializePlan raise IntentSyncError
  priv reconcile_fn : (ReconcileInput) -> ReconcileDraft raise IntentSyncError
}

///|
/// Constructs a functional `IntentSyncAdapter`.
pub fn FnIntentSyncAdapter::FnIntentSyncAdapter(
  id~ : AdapterId,
  adopt~ : (AdoptInput) -> AdoptPlan raise IntentSyncError,
  materialize~ : (MaterializeInput) -> MaterializePlan raise IntentSyncError,
  reconcile~ : (ReconcileInput) -> ReconcileDraft raise IntentSyncError,
) -> FnIntentSyncAdapter {
  { id, adopt_fn: adopt, materialize_fn: materialize, reconcile_fn: reconcile, }
}

///|
pub impl IntentSyncAdapter for FnIntentSyncAdapter with fn adapter_id(self) {
  self.id
}

///|
pub impl IntentSyncAdapter for FnIntentSyncAdapter with fn plan_adopt(
  self,
  input,
) {
  (self.adopt_fn)(input)
}

///|
pub impl IntentSyncAdapter for FnIntentSyncAdapter with fn plan_materialize(
  self,
  input,
) {
  (self.materialize_fn)(input)
}

///|
pub impl IntentSyncAdapter for FnIntentSyncAdapter with fn plan_reconcile(
  self,
  input,
) {
  (self.reconcile_fn)(input)
}

///|
pub extend FnIntentSyncAdapter with IntentSyncAdapter::{
  adapter_id,
  plan_adopt,
  plan_materialize,
  plan_reconcile,
}
