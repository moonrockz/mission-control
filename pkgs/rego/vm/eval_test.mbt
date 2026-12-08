///|
fn eval_policy_query(
  modules_src : Array[String],
  query_src : String,
  input~ : @value.Value? = None,
  data~ : @value.Value = @value.Value::Object(@value.RegoObject::empty()),
  options~ : @vm.EngineOptions = @vm.EngineOptions::default(),
) -> @vm.EvalResult raise {
  let mods : Array[@ast.Module] = []
  for src in modules_src {
    mods.push(@ast.lower_module(@syntax.parse_module_cst(src)))
  }
  let policy = @compile.compile_modules(mods, options.builtins())
  let q = @compile.compile_query(
    @ast.lower_query(@syntax.parse_query_cst(query_src)),
    policy,
  )
  @vm.eval_query(policy, q, input~, data~, options~)
}

///|
test "StepBudget rejects non-positive limits and halts runaway evaluation" {
  let mut bad_zero = false
  try {
    let _ = @vm.StepBudget(0)
  } catch {
    @vm.InvalidBudget(limit=0) => bad_zero = true
    _ => fail("unexpected")
  }
  assert_true(bad_zero)

  let mut bad_neg = false
  try {
    let _ = @vm.StepBudget(-5)
  } catch {
    @vm.InvalidBudget(limit=-5) => bad_neg = true
    _ => fail("unexpected")
  }
  assert_true(bad_neg)

  let tight = @vm.EngineOptions::default().with_step_budget(@vm.StepBudget(5))
  let mut hit_budget = false
  try {
    let _ = eval_policy_query(
      [],
      "[x | some x in numbers.range(1, 50)]",
      options=tight,
    )
  } catch {
    @vm.BudgetExceeded(limit=5) => hit_budget = true
    _ => fail("unexpected")
  }
  assert_true(hit_budget)
}

///|
test "exact decimals, ordering, unification, backtracking, comprehensions and every" {
  // Exact decimal arithmetic & large integers
  let r1 = eval_policy_query([], "0.1 + 0.2 == 0.3")
  assert_eq(r1.first_value(), Some(@value.Value::Bool(true)))

  let r2 = eval_policy_query([], "9007199254740993 == 9007199254740992")
  assert_true(r2.is_empty())

  let r3 = eval_policy_query([], "sort([1, \"a\", true, null, [], {}, set()])")
  assert_eq(
    r3.first_value(),
    Some(
      @value.Value::array([
        @value.Value::Null,
        @value.Value::Bool(true),
        @value.Value::int(1),
        @value.Value::String("a"),
        @value.Value::array([]),
        @value.Value::Object(@value.RegoObject::empty()),
        @value.Value::Set(@value.RegoSet::empty()),
      ]),
    ),
  )

  let r4 = eval_policy_query([], "count({1, 1.0, 1e0})")
  assert_eq(r4.first_value(), Some(@value.Value::int(1)))

  // Reordered unification
  let r5 = eval_policy_query([], "x == 2; x = y; y = 2")
  assert_eq(r5.length(), 1)
  assert_eq(r5.rows()[0].get("x"), Some(@value.Value::int(2)))
  assert_eq(r5.rows()[0].get("y"), Some(@value.Value::int(2)))

  // Structural unification + backtracking
  let r6 = eval_policy_query([], "some x in [[1, 10], [2, 20]]; [2, v] = x")
  assert_eq(r6.length(), 1)
  assert_eq(r6.rows()[0].get("v"), Some(@value.Value::int(20)))

  // Comprehension + every + walk
  let r7 = eval_policy_query([], "[y | some x in [1, 2, 3]; y := x * 2]")
  assert_eq(
    r7.first_value(),
    Some(
      @value.Value::array([
        @value.Value::int(2),
        @value.Value::int(4),
        @value.Value::int(6),
      ]),
    ),
  )

  let r8 = eval_policy_query([], "every x in [2, 4, 6] { x % 2 == 0 }")
  assert_true(r8.is_defined())

  let r9 = eval_policy_query([], "[p | walk({\"a\": [1]}, [p, _])]")
  assert_eq(
    r9.first_value(),
    Some(
      @value.Value::array([
        @value.Value::array([]),
        @value.Value::array([@value.Value::String("a")]),
        @value.Value::array([@value.Value::String("a"), @value.Value::int(0)]),
      ]),
    ),
  )
}

///|
test "rules, conflicts, defaults, general ref heads, template strings, with and metadata" {
  // Complete conflict
  let conflict_mod =
    #|package c
    #|p := 1 if { true }
    #|p := 2 if { true }
    #|
  let mut got_conflict = false
  try {
    let _ = eval_policy_query([conflict_mod], "data.c.p")
  } catch {
    @vm.Conflict(..) => got_conflict = true
    _ => fail("unexpected")
  }
  assert_true(got_conflict)

  // Unmatched partial set returns empty set, general ref head merges with static data,
  // else chain, template strings, scoped `with` (including built-in mock), and metadata
  let mod_src =
    #|package test
    #|# METADATA
    #|# title: Check owner
    #|meta_info := rego.metadata.rule()
    #|deny contains msg if { false; msg := "bad" }
    #|a.y := 2
    #|default tier := "none"
    #|tier := "high" if {
    #|  input.score > 90
    #|} else := "low" if {
    #|  input.score > 0
    #|}
    #|msg_missing := $"user={input.missing}"
    #|msg_list := $"{[1, "a", true]}"
    #|is_admin if { input.admin }
    #|check_with := [first, second] if {
    #|  first := is_admin with input.admin as true
    #|  not is_admin
    #|  second := true
    #|}
    #|mock_count(_) := 99
    #|mocked_len := n if {
    #|  n := count([1, 2]) with count as mock_count
    #|}
    #|
  let static_data = @value.Value::string_object([
    (
      "test",
      @value.Value::string_object([
        ("a", @value.Value::string_object([("x", @value.Value::int(1))])),
      ]),
    ),
  ])
  let input_doc = @value.Value::string_object([
    ("admin", @value.Value::Bool(false)),
    ("score", @value.Value::int(50)),
  ])

  let deny_res = eval_policy_query(
    [mod_src],
    "data.test.deny",
    input=Some(input_doc),
    data=static_data,
  )
  assert_eq(
    deny_res.first_value(),
    Some(@value.Value::Set(@value.RegoSet::empty())),
  )

  let merged_a = eval_policy_query(
    [mod_src],
    "data.test.a",
    input=Some(input_doc),
    data=static_data,
  )
  assert_eq(
    merged_a.first_value(),
    Some(
      @value.Value::string_object([
        ("x", @value.Value::int(1)),
        ("y", @value.Value::int(2)),
      ]),
    ),
  )

  let tier_res = eval_policy_query(
    [mod_src],
    "data.test.tier",
    input=Some(input_doc),
    data=static_data,
  )
  assert_eq(tier_res.first_value(), Some(@value.Value::String("low")))

  let tmpl_missing = eval_policy_query(
    [mod_src],
    "data.test.msg_missing",
    input=Some(input_doc),
    data=static_data,
  )
  assert_eq(
    tmpl_missing.first_value(),
    Some(@value.Value::String("user=<undefined>")),
  )

  let tmpl_list = eval_policy_query(
    [mod_src],
    "data.test.msg_list",
    input=Some(input_doc),
    data=static_data,
  )
  assert_eq(
    tmpl_list.first_value(),
    Some(@value.Value::String("[1, \"a\", true]")),
  )

  let with_res = eval_policy_query(
    [mod_src],
    "data.test.check_with",
    input=Some(input_doc),
    data=static_data,
  )
  assert_eq(
    with_res.first_value(),
    Some(
      @value.Value::array([@value.Value::Bool(true), @value.Value::Bool(true)]),
    ),
  )

  let mock_res = eval_policy_query(
    [mod_src],
    "data.test.mocked_len",
    input=Some(input_doc),
    data=static_data,
  )
  assert_eq(mock_res.first_value(), Some(@value.Value::int(99)))

  let meta_res = eval_policy_query(
    [mod_src],
    "data.test.meta_info",
    input=Some(input_doc),
    data=static_data,
  )
  assert_eq(
    meta_res.first_value(),
    Some(
      @value.Value::string_object([
        ("scope", @value.Value::String("rule")),
        ("title", @value.Value::String("Check owner")),
      ]),
    ),
  )
}

///|
test "EngineOptions injects deterministic Clock and RandomSeed into VM evaluation" {
  let mod_src =
    #|package clocktest
    #|t := time.now_ns()
    #|
  let opts = @vm.EngineOptions::default()
    .with_clock(@builtins.Clock::from_unix_nanos(1700000000000000000L))
    .with_random_seed(@builtins.RandomSeed::from_u64(99UL))
  assert_eq(opts.clock().unix_nanos(), 1700000000000000000L)
  assert_eq(opts.random_seed().to_u64(), 99UL)

  let res1 = eval_policy_query([mod_src], "data.clocktest.t", options=opts)
  let res2 = eval_policy_query([mod_src], "data.clocktest.t", options=opts)
  let expected = Some(
    @value.Value::Number(@value.Decimal("1700000000000000000")),
  )
  assert_eq(res1.first_value(), expected)
  assert_eq(res2.first_value(), expected)
}

///|
test "numbers.range and numbers.range_step honor StepBudget without huge allocation" {
  let opts = @vm.EngineOptions::default().with_step_budget(@vm.StepBudget(50))
  let huge_range : Result[@vm.EvalResult, @vm.EvalError] = Ok(
    eval_policy_query(
      [],
      "x := numbers.range(0, 100000000000000000000)",
      options=opts,
    ),
  ) catch {
    @vm.BudgetExceeded(limit~) => Err(@vm.BudgetExceeded(limit~))
    err => raise err
  }
  assert_eq(huge_range, Err(@vm.BudgetExceeded(limit=50)))

  let huge_step : Result[@vm.EvalResult, @vm.EvalError] = Ok(
    eval_policy_query(
      [],
      "x := numbers.range_step(0, 100000000000000000000, 1)",
      options=opts,
    ),
  ) catch {
    @vm.BudgetExceeded(limit~) => Err(@vm.BudgetExceeded(limit~))
    err => raise err
  }
  assert_eq(huge_step, Err(@vm.BudgetExceeded(limit=50)))

  let small_ok = eval_policy_query(
    [],
    "numbers.range_step(0, 10, 5)",
    options=opts,
  )
  assert_eq(
    small_ok.first_value(),
    Some(
      @value.Value::array([
        @value.Value::int(0),
        @value.Value::int(5),
        @value.Value::int(10),
      ]),
    ),
  )
}

///|
test "VM raises DecimalLimit in both default and strict modes while preserving division-by-zero behavior" {
  let buf = StringBuilder(capacity=10000000)
  for _ in 0..<10000000 {
    buf.write_char('9')
  }
  let n_val = @value.Value::Number(@value.Decimal(buf.to_string()))
  let inp = Some(@value.Value::string_object([("n", n_val)]))
  let strict = @vm.EngineOptions::default().with_strict_builtin_errors(true)

  // Oversized product in default mode -> DecimalLimit (not undefined)
  try eval_policy_query([], "input.n * 2", input=inp) catch {
    @vm.DecimalLimit(name~, digits~) => {
      assert_eq(name, "mul")
      assert_eq(digits, 10000001L)
    }
    other => fail("expected DecimalLimit, got \{other}")
  } noraise {
    _ => fail("expected DecimalLimit for input.n * 2")
  }

  // Oversized quotient with non-zero divisor in strict mode -> DecimalLimit (not BuiltinFailure)
  try eval_policy_query([], "input.n / 0.5", input=inp, options=strict) catch {
    @vm.DecimalLimit(name~, digits~) => {
      assert_eq(name, "div")
      assert_eq(digits, 10000001L)
    }
    other => fail("expected DecimalLimit, got \{other}")
  } noraise {
    _ => fail("expected DecimalLimit for input.n / 0.5")
  }

  // Division by zero keeps its behavior in default and strict modes
  let div0_default = eval_policy_query([], "1 / 0")
  assert_true(div0_default.is_empty())
  try eval_policy_query([], "1 / 0", options=strict) catch {
    @vm.BuiltinFailure(name~, ..) => assert_eq(name, "div")
    other => fail("expected BuiltinFailure for 1 / 0, got \{other}")
  } noraise {
    _ => fail("expected BuiltinFailure for 1 / 0 in strict mode")
  }

  // bits.lsh refuses oversized shift before computing
  try eval_policy_query([], "bits.lsh(1, 40000000)") catch {
    @vm.DecimalLimit(name~, digits~) => {
      assert_eq(name, "bits.lsh")
      assert_true(digits > 10000000L)
    }
    other => fail("expected DecimalLimit for bits.lsh, got \{other}")
  } noraise {
    _ => fail("expected DecimalLimit for bits.lsh")
  }

  // bits.negate on 10000000 nines -> DecimalLimit
  try eval_policy_query([], "bits.negate(input.n)", input=inp) catch {
    @vm.DecimalLimit(name~, digits~) => {
      assert_eq(name, "bits.negate")
      assert_eq(digits, 10000001L)
    }
    other => fail("expected DecimalLimit for bits.negate, got \{other}")
  } noraise {
    _ => fail("expected DecimalLimit for bits.negate")
  }
}

///|
test "eval_rule_counted returns exact step counts on success and BudgetExceeded" {
  let src =
    #|package counted
    #|ok if {
    #|  xs := [i | some i in [1, 2, 3, 4]]
    #|  count(xs) == 4
    #|}
    #|
  let parsed = @syntax.parse_module_cst(src)
  let mod = @ast.lower_module(parsed)
  let compiled = @compile.compile_modules(
    [mod],
    @vm.EngineOptions::default().builtins(),
  )
  let (res_ok, steps_ok) = @vm.eval_rule_counted(compiled, ["counted", "ok"])
  assert_eq(res_ok, Ok(Some(@value.Value::Bool(true))))
  assert_true(steps_ok > 0)
  let tight = @vm.EngineOptions::default().with_step_budget(@vm.StepBudget(2))
  let (res_lim, steps_lim) = @vm.eval_rule_counted(
    compiled,
    ["counted", "ok"],
    options=tight,
  )
  assert_eq(res_lim, Err(@vm.BudgetExceeded(limit=2)))
  assert_eq(steps_lim, 2)
}

///|
test "bits.lsh honors StepBudget without computing oversized shift" {
  let opts = @vm.EngineOptions::default().with_step_budget(@vm.StepBudget(50))
  // 1 << 100000 has ~30,103 digits (below Decimal max_digits) but exceeds 50 steps.
  let huge_lsh : Result[@vm.EvalResult, @vm.EvalError] = Ok(
    eval_policy_query([], "x := bits.lsh(1, 100000)", options=opts),
  ) catch {
    @vm.BudgetExceeded(limit~) => Err(@vm.BudgetExceeded(limit~))
    other => fail("expected BudgetExceeded for bits.lsh, got \{other}")
  }
  assert_eq(huge_lsh, Err(@vm.BudgetExceeded(limit=50)))
  // Moderate shift within budget still succeeds and charges proportional steps.
  let src =
    #|package lsh_budget
    #|ok := bits.lsh(1, 100)
    #|
  let parsed = @syntax.parse_module_cst(src)
  let mod = @ast.lower_module(parsed)
  let compiled = @compile.compile_modules(
    [mod],
    @vm.EngineOptions::default().builtins(),
  )
  let (res_ok, used) = @vm.eval_rule_counted(
    compiled,
    ["lsh_budget", "ok"],
    options=opts,
  )
  assert_true(res_ok is Ok(Some(_)))
  // 100 * log10(2) == 30 digits charged on top of VM steps.
  assert_true(used >= 30)
}
