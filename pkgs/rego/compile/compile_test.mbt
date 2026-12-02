///|
fn parse_mod(src : String) -> @ast.Module raise {
  @ast.lower_module(@syntax.parse_module_cst(src))
}

///|
fn parse_q(src : String) -> @ast.Query raise {
  @ast.lower_query(@syntax.parse_query_cst(src))
}

///|
test "multi-module resolution, imports, general ref heads and conflict checks" {
  let lib_src =
    #|package lib
    #|f(x) := x + 1
    #|
  let lib = parse_mod(lib_src)
  let app_src =
    #|package app
    #|import data.lib as l
    #|import input.user as u
    #|p := l.f(2) if { u.ok }
    #|a.b.c := 10
    #|a.b[k] := v if { some k, v in {"x": 1} }
    #|
  let app = parse_mod(app_src)
  let policy = @compile.compile_modules(
    [lib, app],
    @builtins.BuiltinRegistry::tier1(),
  )
  assert_true(policy.lookup_node(["lib", "f"]) is Some(Function(arity=1, ..)))
  assert_true(policy.lookup_node(["app", "p"]) is Some(Complete(..)))
  assert_true(policy.lookup_node(["app", "a", "b"]) is Some(VirtualObject(..)))
  assert_true(policy.lookup_node(["app", "a", "b", "c"]) is Some(Complete(..)))

  // Duplicate import alias rejected
  let dup_src =
    #|package bad
    #|import data.a as x
    #|import data.b as x
    #|p := 1
    #|
  let dup_imp = parse_mod(dup_src)
  let mut got_dup = false
  try {
    let _ = @compile.compile_modules(
      [dup_imp],
      @builtins.BuiltinRegistry::tier1(),
    )
  } catch {
    @compile.DuplicateImportAlias(alias_name="x", ..) => got_dup = true
    _ => fail("unexpected error")
  }
  assert_true(got_dup)

  // Conflicting rule kind rejected (complete vs partial set)
  let conflict_src =
    #|package bad
    #|p := 1
    #|p contains 2
    #|
  let conflict_mod = parse_mod(conflict_src)
  let mut got_conflict = false
  try {
    let _ = @compile.compile_modules(
      [conflict_mod],
      @builtins.BuiltinRegistry::tier1(),
    )
  } catch {
    @compile.ConflictingRuleKind(..) => got_conflict = true
    _ => fail("unexpected error")
  }
  assert_true(got_conflict)
}

///|
test "variable safety, scheduling reordering, cycle detection and stratification" {
  let empty_policy = @compile.compile_modules(
    [],
    @builtins.BuiltinRegistry::tier1(),
  )

  // Reordering `x == 2; x = y; y = 2` schedules `y = 2`, then `x = y`, then `x == 2`.
  let q = @compile.compile_query(parse_q("x == 2; x = y; y = 2"), empty_policy)
  assert_eq(q.output_bindings().length(), 2)
  assert_true(q.body().length() >= 4)
  assert_true(q.body()[0] is Unify(..))

  // Structural pairwise unification `[a, 2] = [1, b]` is safe
  let q2 = @compile.compile_query(parse_q("[a, 2] = [1, b]"), empty_policy)
  assert_eq(q2.output_bindings().length(), 2)

  // Unsafe variable in rule head rejected
  let unsafe_src =
    #|package test
    #|p := x if { input.ok }
    #|
  let unsafe_mod = parse_mod(unsafe_src)
  let mut got_unsafe = false
  try {
    let _ = @compile.compile_modules(
      [unsafe_mod],
      @builtins.BuiltinRegistry::tier1(),
    )
  } catch {
    @compile.UnsafeVar(name="x", ..) => got_unsafe = true
    _ => fail("unexpected error")
  }
  assert_true(got_unsafe)

  // Mutual rule cycle rejected
  let cyclic_src =
    #|package test
    #|p if { q }
    #|q if { p }
    #|
  let cyclic_mod = parse_mod(cyclic_src)
  let mut got_cycle = false
  try {
    let _ = @compile.compile_modules(
      [cyclic_mod],
      @builtins.BuiltinRegistry::tier1(),
    )
  } catch {
    @compile.CyclicRule(cycle~, ..) => got_cycle = cycle.length() >= 3
    _ => fail("unexpected error")
  }
  assert_true(got_cycle)

  // Unstratified recursion through negation rejected
  let unstrat_src =
    #|package test
    #|p if { not q }
    #|q if { p }
    #|
  let unstrat_mod = parse_mod(unstrat_src)
  let mut got_unstrat = false
  try {
    let _ = @compile.compile_modules(
      [unstrat_mod],
      @builtins.BuiltinRegistry::tier1(),
    )
  } catch {
    @compile.UnstratifiedNegation(cycle~, ..) =>
      got_unstrat = cycle.length() >= 3
    _ => fail("unexpected error")
  }
  assert_true(got_unstrat)
}

///|
test "Plan IR emission for every, comprehensions, template strings, with and else" {
  let demo_src =
    #|package demo
    #|# METADATA
    #|# title: Check items
    #|all_even if {
    #|  every x in input.nums { x % 2 == 0 }
    #|}
    #|doubled := [y | some x in [1, 2, 3]; y := x * 2]
    #|msg := $"user={input.user}"
    #|tiered := "high" if {
    #|  input.score > 90
    #|} else := "low" if {
    #|  input.score > 0
    #|} else := "none"
    #|mocked if {
    #|  all_even with input.nums as [2, 4]
    #|}
    #|
  let mod = parse_mod(demo_src)
  let policy = @compile.compile_modules(
    [mod],
    @builtins.BuiltinRegistry::tier1(),
  )
  guard policy.lookup_node(["demo", "all_even"]) is Some(Complete(clauses~, ..)) else {
    fail("missing all_even")
  }
  assert_eq(clauses.length(), 1)
  assert_true(clauses[0].rule_metadata is Some(_))
  let mut has_assert_coll = false
  let mut has_not = false
  fn scan_stmts(stmts : ReadOnlyArray[@compile.Stmt]) -> Unit {
    for st in stmts {
      match st {
        AssertCollection(_) => has_assert_coll = true
        Not(_) => has_not = true
        Block(inner) => scan_stmts(inner)
        _ => ()
      }
    }
  }
  scan_stmts(clauses[0].body)
  assert_true(has_assert_coll)
  assert_true(has_not)

  guard policy.lookup_node(["demo", "tiered"])
    is Some(Complete(clauses=t_clauses, ..)) else {
    fail("missing tiered")
  }
  assert_eq(t_clauses[0].else_branches.length(), 2)

  guard policy.lookup_node(["demo", "mocked"])
    is Some(Complete(clauses=m_clauses, ..)) else {
    fail("missing mocked")
  }
  let mut has_with = false
  for st in m_clauses[0].body {
    if st is With(..) {
      has_with = true
    }
  }
  assert_true(has_with)
}
