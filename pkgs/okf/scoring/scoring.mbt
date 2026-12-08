///|
/// Pure scoring core for OKF resources, scored parts, and containers.
///
/// Computes exact decimal scores, grades, scorecards, rule problems, and
/// rubrics without I/O across all four targets (`wasm`, `wasm-gc`, `js`,
/// `native`).
pub let base_score_value : @numerics.Decimal = @numerics.Decimal::from_int(100)

///|
/// The fact key used for built-in containment facts (`urn:mc:fact:member-of`).
pub fn containment_fact_key() -> @view.FactKey {
  @view.FactKey::FactKey("member-of") catch {
    _ => abort("`member-of` is always a valid fact key")
  }
}

///|
/// Letter grade assigned from an exact score against the rubric grade bands.
#derive(Eq, Compare, Hash, Debug)
pub(all) enum Grade {
  A
  B
  C
  D
  F
}
