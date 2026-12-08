///|
test "wasm-gc virtual driver serializes concurrent turn commands" {
  @driver.run_virtual(scenario_concurrent_turn_serialization)
}

///|
test "wasm-gc virtual driver fans out committed batches in order despite failing subscriber" {
  @driver.run_virtual(scenario_mediator_fanout_and_failing_subscriber)
}

///|
test "wasm-gc virtual driver restores projections on restart and survives checkpoint failure" {
  @driver.run_virtual(scenario_projection_restart_and_checkpoint_failure)
}
