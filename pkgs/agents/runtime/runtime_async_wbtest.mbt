///|
async test "runtime serializes concurrent turn commands" {
  scenario_concurrent_turn_serialization()
}

///|
async test "runtime fans out committed batches in order despite failing subscriber" {
  scenario_mediator_fanout_and_failing_subscriber()
}

///|
async test "runtime restores projections on restart and survives checkpoint failure" {
  scenario_projection_restart_and_checkpoint_failure()
}
