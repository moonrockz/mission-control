///|
fn compile_test_sources(
  sources : Array[String],
) -> @compile.CompiledPolicy raise {
  let mods : Array[@ast.Module] = []
  for src in sources {
    mods.push(@ast.lower_module(@syntax.parse_module_cst(src)))
  }
  @compile.compile_modules(mods, @builtins.BuiltinRegistry::standard())
}

///|
test "run_tests classifies Pass, Fail, Skip and Error with isolated StepBudget" {
  let policy_src =
    #|package auth
    #|allow if { input.role == "admin" }
    #|
  let test_src =
    #|package auth_test
    #|import data.auth
    #|
    #|test_admin_allowed if {
    #|  auth.allow with input as {"role": "admin"}
    #|}
    #|
    #|test_guest_denied if {
    #|  not auth.allow with input as {"role": "guest"}
    #|}
    #|
    #|test_failing_false := false
    #|
    #|test_failing_undefined if {
    #|  1 == 2
    #|}
    #|
    #|todo_test_pending if {
    #|  false
    #|}
    #|
    #|test_conflict := 1 if { true }
    #|test_conflict := 2 if { true }
    #|
  let policy = compile_test_sources([policy_src, test_src])
  let report = @testing.run_tests(policy)

  assert_eq(report.total_count(), 6)
  assert_eq(report.passed_count(), 2)
  assert_eq(report.failed_count(), 2)
  assert_eq(report.skipped_count(), 1)
  assert_eq(report.error_count(), 1)
  assert_false(report.all_passed())

  // Deterministic sorted order by qualified name
  let names : Array[String] = []
  for r in report.results() {
    names.push(r.qualified_name())
  }
  assert_eq(names, [
    "data.auth_test.test_admin_allowed", "data.auth_test.test_conflict", "data.auth_test.test_failing_false",
    "data.auth_test.test_failing_undefined", "data.auth_test.test_guest_denied",
    "data.auth_test.todo_test_pending",
  ])
  assert_true(report.results()[0].is_passed())
  assert_true(report.results()[1].is_error())
  assert_true(report.results()[2].is_failed())
  assert_true(report.results()[3].is_failed())
  assert_true(report.results()[4].is_passed())
  assert_true(report.results()[5].is_skipped())
}

///|
test "run_tests prefix filter and per-test StepBudget isolation" {
  let src =
    #|package suite
    #|
    #|test_alpha if {
    #|  semver.compare("1.10.0", "1.2.0") > 0
    #|  regex.match(`^ADR-[0-9]{4}$`, "ADR-0042")
    #|  glob.match("docs/**/*.md", ["/"], "docs/adr/0042.md")
    #|}
    #|
    #|test_beta_budget if {
    #|  count([x | some x in numbers.range(1, 500)]) == 500
    #|}
    #|
  let policy = compile_test_sources([src])
  let filtered = @testing.run_tests(
    policy,
    filter=@testing.TestFilter::prefix("data.suite.test_alpha"),
  )
  assert_eq(filtered.total_count(), 1)
  assert_true(filtered.all_passed())
  assert_eq(filtered.results()[0].rule_name(), "test_alpha")

  // Tight step budget trips test_beta_budget while leaving test_alpha passing.
  let tight_opts = @vm.EngineOptions::default().with_step_budget(
    @vm.StepBudget(200),
  )
  let budgeted = @testing.run_tests(policy, options=tight_opts)
  assert_eq(budgeted.total_count(), 2)
  assert_eq(budgeted.passed_count(), 1)
  assert_eq(budgeted.error_count(), 1)
  assert_true(budgeted.results()[1].status() is Error(BudgetExceeded(..)))
}
