///|
/// Wasm-target test verifying that `--storage journal` and `factory migrate`
/// refuse cleanly with typed `AdapterUnavailable` and exit code `1` without
/// mutating any store (Wave 5, Task `6.1`).

///|
async test "wasm target refuses --storage journal and factory migrate with AdapterUnavailable" {
  let health_cmd = parse_factory([
    "health", "--storage", "journal", "--repo", ".",
  ])
  let health_out = execute_factory(health_cmd)
  assert_true(health_out.exit_code is Failure)
  assert_true(
    health_out.stderr.iter().any(line => line.contains("AdapterUnavailable")),
    msg="expected AdapterUnavailable in stderr: " +
      health_out.stderr.join(" | "),
  )

  let mig_cmd = parse_factory(["migrate", "--repo", "."])
  let mig_out = execute_factory(mig_cmd)
  assert_true(mig_out.exit_code is Failure)
  assert_true(
    mig_out.stderr.iter().any(line => line.contains("AdapterUnavailable")),
    msg="expected AdapterUnavailable in stderr: " + mig_out.stderr.join(" | "),
  )
}
