///|
test "BuiltinName and BuiltinRegistry enforce invariants and immutability" {
  let valid = @builtins.BuiltinName("custom.double")
  assert_eq(valid.to_string(), "custom.double")

  let mut rejected = false
  try {
    let _ = @builtins.BuiltinName("bad..name")
  } catch {
    @builtins.InvalidName(text="bad..name") => rejected = true
    _ => fail("unexpected")
  }
  assert_true(rejected)

  let mut neg_arity = false
  try {
    let _ = @builtins.BuiltinArity::fixed(-1)
  } catch {
    @builtins.InvalidArity(arity=-1) => neg_arity = true
    _ => fail("unexpected")
  }
  assert_true(neg_arity)

  let base = @builtins.BuiltinRegistry::tier1()
  let extended = base.with_builtin(valid, @builtins.BuiltinArity::fixed(1), (
    args,
    _,
  ) => {
    match args[0] {
      Number(d) => Ok(Some(Number(d.mul(@value.Decimal::from_int(2)))))
      _ => Ok(None)
    }
  })
  assert_false(base.contains(valid))
  assert_true(extended.contains(valid))
  guard extended.get(valid) is Some(entry) else { fail("missing") }
  assert_eq(
    entry.signature(),
    @builtins.BuiltinSignature(valid, @builtins.BuiltinArity::fixed(1)),
  )
  assert_eq(
    entry.call([@value.Value::int(21)], @builtins.BuiltinContext::empty()),
    Some(@value.Value::int(42)),
  )
}

///|
test "Tier-1 aggregates, numbers, bitwise, objects, arrays and sets" {
  let reg = @builtins.BuiltinRegistry::tier1()
  let ctx = @builtins.BuiltinContext::empty()
  let call = fn(
    name : String,
    args : Array[@value.Value],
  ) -> @value.Value? raise {
    guard reg.lookup(name) is Some(entry) else {
      fail("missing builtin \{name}")
    }
    entry.call(args, ctx)
  }

  assert_eq(
    call("count", [@value.Value::String("héllo")]),
    Some(@value.Value::int(5)),
  )
  assert_eq(
    call("sum", [
      @value.Value::array([
        @value.Value::Number(@value.Decimal("0.1")),
        @value.Value::Number(@value.Decimal("0.2")),
      ]),
    ]),
    Some(@value.Value::Number(@value.Decimal("0.3"))),
  )
  assert_eq(
    call("numbers.range", [@value.Value::int(3), @value.Value::int(1)]),
    Some(
      @value.Value::array([
        @value.Value::int(3),
        @value.Value::int(2),
        @value.Value::int(1),
      ]),
    ),
  )
  assert_eq(
    call("bits.lsh", [@value.Value::int(1), @value.Value::int(3)]),
    Some(@value.Value::int(8)),
  )
  assert_eq(
    call("object.union", [
      @value.Value::string_object([("a", @value.Value::int(1))]),
      @value.Value::string_object([("b", @value.Value::int(2))]),
    ]),
    Some(
      @value.Value::string_object([
        ("a", @value.Value::int(1)),
        ("b", @value.Value::int(2)),
      ]),
    ),
  )
  // Soft undefined on wrong type
  assert_eq(call("sum", [@value.Value::String("not-a-list")]), None)
}

///|
test "Tier-1 strings, sprintf, graph.reachable, walk, json/yaml and metadata" {
  let reg = @builtins.BuiltinRegistry::tier1()
  let meta = @value.Value::string_object([
    ("scope", @value.Value::String("rule")),
    ("title", @value.Value::String("Check owner")),
  ])
  let ctx = @builtins.BuiltinContext::with_metadata(
    rule_metadata=Some(meta),
    chain_metadata=Some(@value.Value::array([meta])),
  )
  let call = fn(
    name : String,
    args : Array[@value.Value],
  ) -> @value.Value? raise {
    guard reg.lookup(name) is Some(entry) else {
      fail("missing builtin \{name}")
    }
    entry.call(args, ctx)
  }

  assert_eq(
    call("sprintf", [
      @value.Value::String("%s=%d (%.2f)"),
      @value.Value::array([
        @value.Value::String("x"),
        @value.Value::int(7),
        @value.Value::Number(@value.Decimal("1.5")),
      ]),
    ]),
    Some(@value.Value::String("x=7 (1.50)")),
  )
  let graph = @value.Value::string_object([
    ("a", @value.Value::array([@value.Value::String("b")])),
    ("b", @value.Value::array([@value.Value::String("c")])),
    ("c", @value.Value::array([])),
  ])
  assert_eq(
    call("graph.reachable", [
      graph,
      @value.Value::set([@value.Value::String("a")]),
    ]),
    Some(
      @value.Value::set([
        @value.Value::String("a"),
        @value.Value::String("b"),
        @value.Value::String("c"),
      ]),
    ),
  )
  assert_eq(
    call("json.unmarshal", [@value.Value::String("{\"k\":1}")]),
    Some(@value.Value::string_object([("k", @value.Value::int(1))])),
  )
  assert_eq(call("rego.metadata.rule", []), Some(meta))
}

///|
test "Clock, UnixNanos, RandomSeed and standard vs tier1 registry isolation" {
  let nanos = @builtins.UnixNanos(1700000000000000000L)
  assert_eq(nanos.to_int64(), 1700000000000000000L)
  let clock = @builtins.Clock(nanos)
  assert_eq(clock.unix_nanos(), 1700000000000000000L)
  assert_eq(@builtins.Clock::epoch().unix_nanos(), 0L)
  assert_eq(
    @builtins.Clock::from_unix_nanos(42L).now(),
    @builtins.UnixNanos(42L),
  )

  let seed = @builtins.RandomSeed::from_u64(12345UL)
  assert_eq(seed.to_u64(), 12345UL)
  assert_eq(@builtins.RandomSeed(12345UL), seed)

  let ctx = @builtins.BuiltinContext::empty()
    .with_clock(clock)
    .with_random_seed(seed)
  assert_eq(ctx.clock(), clock)
  assert_eq(ctx.random_seed(), seed)

  let tier1 = @builtins.BuiltinRegistry::tier1()
  let standard = @builtins.BuiltinRegistry::standard()
  let now_name = @builtins.BuiltinName("time.now_ns")
  let count_name = @builtins.BuiltinName("count")
  assert_true(tier1.contains(count_name))
  assert_false(tier1.contains(now_name))
  assert_true(standard.contains(count_name))
  assert_true(standard.contains(now_name))

  guard standard.get(now_name) is Some(entry) else {
    fail("missing time.now_ns")
  }
  assert_eq(
    entry.call([], ctx),
    Some(@value.Value::Number(@value.Decimal("1700000000000000000"))),
  )
}
