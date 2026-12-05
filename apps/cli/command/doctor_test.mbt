///|
async test "doctor passes on clean environment and emits doctor.check and doctor.summary JSONL records" {
  let outcome = @command.execute(["doctor", "--format", "jsonl"], host())
  assert_eq(outcome.exit.to_int(), 0)
  let lines = stdout(outcome)
  assert_true(lines.length() >= 4)
  let last = @output.Line::parse(lines[lines.length() - 1])
  guard last.record() is DoctorSummary(summary) else {
    fail("expected final doctor.summary record")
  }
  assert_true(summary.ok)
  assert_eq(summary.failed.to_int(), 0)
}

///|
async test "doctor reports config parse failure and exits with 1" {
  let outcome = @command.execute(
    ["doctor"],
    host(files=[("/w/mission-control.toml", "not valid toml = [[[")]),
  )
  assert_eq(outcome.exit.to_int(), 1)
  let out_text = stdout(outcome).join("\n")
  assert_true(out_text.contains("[FAIL] config/config-parse"))
}

///|
async test "doctor supports --fix and --help" {
  let fixed = @command.execute(["doctor", "--fix"], host())
  assert_eq(fixed.exit.to_int(), 0)
  assert_true(stdout(fixed).join("\n").contains("repair/auto-fix"))
  let help = @command.execute(["doctor", "--help"], host())
  assert_eq(help.exit.to_int(), 0)
  assert_true(stdout(help).join("\n").contains("--fix"))
}
