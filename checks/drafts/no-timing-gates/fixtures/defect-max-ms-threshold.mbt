// Defect fixture: max_*_ms threshold assertion.
fn example_max_ms_defect(max_hub_ping_ms : Int64, limit_ms : Int64) -> Unit {
  s.expect(
    max_hub_ping_ms <= limit_ms,
    label="max_hub_ping_ms",
  ).to_equal(true)
}
