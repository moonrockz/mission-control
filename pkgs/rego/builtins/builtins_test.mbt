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
      Number(d) => {
        let doubled = d.mul(@value.Decimal::from_int(2)) catch {
          _ => return Ok(None)
        }
        Ok(Some(Number(doubled)))
      }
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
  let reg = @builtins.BuiltinRegistry::standard()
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
  let reg = @builtins.BuiltinRegistry::standard()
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

///|
test "Tier-2 encodings, URIs, semver and units built-ins" {
  let reg = @builtins.BuiltinRegistry::standard()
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

  // Base64 & Base64url & Hex
  assert_eq(
    call("base64.encode", [@value.Value::String("hello")]),
    Some(@value.Value::String("aGVsbG8=")),
  )
  assert_eq(
    call("base64.decode", [@value.Value::String("aGVsbG8=")]),
    Some(@value.Value::String("hello")),
  )
  assert_eq(
    call("base64.is_valid", [@value.Value::String("abc")]),
    Some(@value.Value::Bool(false)),
  )
  assert_eq(
    call("base64url.encode_no_pad", [@value.Value::String("hello")]),
    Some(@value.Value::String("aGVsbG8")),
  )
  assert_eq(
    call("base64url.decode", [@value.Value::String("aGVsbG8")]),
    Some(@value.Value::String("hello")),
  )
  assert_eq(
    call("hex.encode", [@value.Value::String("ok")]),
    Some(@value.Value::String("6f6b")),
  )
  assert_eq(
    call("hex.decode", [@value.Value::String("6f6b")]),
    Some(@value.Value::String("ok")),
  )

  // URL query & URI
  assert_eq(
    call("urlquery.encode", [@value.Value::String("a=b+1")]),
    Some(@value.Value::String("a%3Db%2B1")),
  )
  assert_eq(
    call("urlquery.decode", [@value.Value::String("a%3Db%2B1")]),
    Some(@value.Value::String("a=b+1")),
  )
  assert_eq(
    call("urlquery.decode_object", [
      @value.Value::String("a=1&a=2&b=hello+world"),
    ]),
    Some(
      @value.Value::string_object([
        (
          "a",
          @value.Value::array([
            @value.Value::String("1"),
            @value.Value::String("2"),
          ]),
        ),
        ("b", @value.Value::array([@value.Value::String("hello world")])),
      ]),
    ),
  )
  assert_eq(
    call("uri.parse", [@value.Value::String("https://example.com:8443/p?q=1#f")]),
    Some(
      @value.Value::string_object([
        ("scheme", @value.Value::String("https")),
        ("hostname", @value.Value::String("example.com")),
        ("port", @value.Value::String("8443")),
        ("path", @value.Value::String("/p")),
        ("raw_path", @value.Value::String("/p")),
        ("raw_query", @value.Value::String("q=1")),
        ("fragment", @value.Value::String("f")),
      ]),
    ),
  )
  assert_eq(
    call("uri.is_valid", [@value.Value::String("http://exa%6dple.com/")]),
    Some(@value.Value::Bool(false)),
  )

  // Semver & Units
  assert_eq(
    call("semver.is_valid", [@value.Value::String("1.2.3-rc.1+build.01")]),
    Some(@value.Value::Bool(true)),
  )
  assert_eq(
    call("semver.is_valid", [@value.Value::String("1.02.3")]),
    Some(@value.Value::Bool(false)),
  )
  assert_eq(
    call("semver.compare", [
      @value.Value::String("1.0.0-alpha.1"),
      @value.Value::String("1.0.0-alpha.beta"),
    ]),
    Some(@value.Value::int(-1)),
  )
  assert_eq(
    call("semver.compare", [
      @value.Value::String("1.2.3+01"),
      @value.Value::String("1.2.3+2"),
    ]),
    Some(@value.Value::int(0)),
  )
  assert_eq(
    call("units.parse", [@value.Value::String("500m")]),
    Some(@value.Value::Number(@value.Decimal("0.5"))),
  )
  assert_eq(
    call("units.parse_bytes", [@value.Value::String("1.1KiB")]),
    Some(@value.Value::int(1126)),
  )
}

///|
test "Tier-2 linear-time RE2 regex and glob built-ins" {
  let reg = @builtins.BuiltinRegistry::standard()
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
    call("regex.is_valid", [@value.Value::String("^[a-z]+$")]),
    Some(@value.Value::Bool(true)),
  )
  assert_eq(
    call("regex.is_valid", [@value.Value::String("[unclosed")]),
    Some(@value.Value::Bool(false)),
  )
  assert_eq(
    call("regex.match", [
      @value.Value::String("^ADR-[0-9]{4}$"),
      @value.Value::String("ADR-0042"),
    ]),
    Some(@value.Value::Bool(true)),
  )
  assert_eq(
    call("regex.find_n", [
      @value.Value::String("a."),
      @value.Value::String("paranormal"),
      @value.Value::int(2),
    ]),
    Some(
      @value.Value::array([
        @value.Value::String("ar"),
        @value.Value::String("an"),
      ]),
    ),
  )
  assert_eq(
    call("regex.find_all_string_submatch_n", [
      @value.Value::String("([a-z]+)=([0-9]+)"),
      @value.Value::String("a=1 b=2"),
      @value.Value::int(-1),
    ]),
    Some(
      @value.Value::array([
        @value.Value::array([
          @value.Value::String("a=1"),
          @value.Value::String("a"),
          @value.Value::String("1"),
        ]),
        @value.Value::array([
          @value.Value::String("b=2"),
          @value.Value::String("b"),
          @value.Value::String("2"),
        ]),
      ]),
    ),
  )
  assert_eq(
    call("regex.replace", [
      @value.Value::String("foo"),
      @value.Value::String("(foo)"),
      @value.Value::String("$1$1"),
    ]),
    Some(@value.Value::String("foofoo")),
  )
  assert_eq(
    call("regex.split", [
      @value.Value::String("a"),
      @value.Value::String("banana"),
    ]),
    Some(
      @value.Value::array([
        @value.Value::String("b"),
        @value.Value::String("n"),
        @value.Value::String("n"),
        @value.Value::String(""),
      ]),
    ),
  )
  assert_eq(
    call("regex.template_match", [
      @value.Value::String("urn:foo:{.*}"),
      @value.Value::String("urn:foo:bar:baz"),
      @value.Value::String("{"),
      @value.Value::String("}"),
    ]),
    Some(@value.Value::Bool(true)),
  )
  assert_eq(
    call("regex.globs_match", [
      @value.Value::String("a.a.[0-9]+z"),
      @value.Value::String(".b.b2359825792*594823z"),
    ]),
    Some(@value.Value::Bool(true)),
  )
  assert_eq(
    call("regex.globs_match", [
      @value.Value::String("[a-z]+"),
      @value.Value::String("[0-9]*"),
    ]),
    Some(@value.Value::Bool(false)),
  )
  // Linear-time ReDoS safety: (a?)^28 a^28 on "a"^28 finishes instantaneously.
  let pat_buf = StringBuilder()
  let txt_buf = StringBuilder()
  for _ in 0..<28 {
    pat_buf.write_string("a?")
    txt_buf.write_char('a')
  }
  for _ in 0..<28 {
    pat_buf.write_char('a')
  }
  assert_eq(
    call("regex.match", [
      @value.Value::String(pat_buf.to_string()),
      @value.Value::String(txt_buf.to_string()),
    ]),
    Some(@value.Value::Bool(true)),
  )

  // Glob built-ins
  assert_eq(
    call("glob.match", [
      @value.Value::String("docs/**/*.{md,yaml}"),
      @value.Value::array([@value.Value::String("/")]),
      @value.Value::String("docs/adr/001.md"),
    ]),
    Some(@value.Value::Bool(true)),
  )
  assert_eq(
    call("glob.match", [
      @value.Value::String("*"),
      @value.Value::array([]),
      @value.Value::String("foo.bar"),
    ]),
    Some(@value.Value::Bool(false)),
  )
  assert_eq(
    call("glob.match", [
      @value.Value::String("*"),
      @value.Value::Null,
      @value.Value::String("foo.bar"),
    ]),
    Some(@value.Value::Bool(true)),
  )
  assert_eq(
    call("glob.quote_meta", [@value.Value::String("*.github.com")]),
    Some(@value.Value::String("\\*.github.com")),
  )
}

///|
test "Tier-2 time, rand, uuid, render_template and rego.parse_module built-ins" {
  let reg = @builtins.BuiltinRegistry::standard()
  let ctx = @builtins.BuiltinContext::empty()
    .with_clock(@builtins.Clock::from_unix_nanos(1700000000000000000L))
    .with_random_seed(@builtins.RandomSeed::from_u64(42UL))
  let call = fn(
    name : String,
    args : Array[@value.Value],
  ) -> @value.Value? raise {
    guard reg.lookup(name) is Some(entry) else {
      fail("missing builtin \{name}")
    }
    entry.call(args, ctx)
  }

  // Time
  assert_eq(
    call("time.parse_rfc3339_ns", [
      @value.Value::String("2017-06-02T19:00:00-07:00"),
    ]),
    Some(@value.Value::Number(@value.Decimal("1496455200000000000"))),
  )
  assert_eq(
    call("time.parse_duration_ns", [@value.Value::String("1d2h")]),
    Some(@value.Value::Number(@value.Decimal("93600000000000"))),
  )
  let jan31 = @value.Value::Number(@value.Decimal("1706702400000000000")) // 2024-01-31T12:00:00Z
  guard call("time.add_date", [
      jan31,
      @value.Value::int(0),
      @value.Value::int(1),
      @value.Value::int(0),
    ])
    is Some(added) else {
    fail("add_date failed")
  }
  assert_eq(
    call("time.date", [added]),
    Some(
      @value.Value::array([
        @value.Value::int(2024),
        @value.Value::int(3),
        @value.Value::int(2),
      ]),
    ),
  )
  assert_eq(
    call("time.weekday", [@value.Value::int(0)]),
    Some(@value.Value::String("Thursday")),
  )
  assert_eq(
    call("time.format", [
      @value.Value::array([
        @value.Value::Number(@value.Decimal("1670006453141828752")),
        @value.Value::String("Asia/Kolkata"),
        @value.Value::String("RFC1123Z"),
      ]),
    ]),
    Some(@value.Value::String("Sat, 03 Dec 2022 00:10:53 +0530")),
  )

  // Deterministic rand.intn and uuid.rfc4122 + uuid.parse
  let r1 = call("rand.intn", [@value.Value::String("k"), @value.Value::int(100)])
  let r2 = call("rand.intn", [@value.Value::String("k"), @value.Value::int(100)])
  assert_eq(r1, r2)
  let u1 = call("uuid.rfc4122", [@value.Value::String("k")])
  let u2 = call("uuid.rfc4122", [@value.Value::String("k")])
  assert_eq(u1, u2)
  guard u1 is Some(u_str) else { fail("expected uuid") }
  assert_eq(
    call("uuid.parse", [u_str]),
    Some(
      @value.Value::string_object([
        ("variant", @value.Value::String("RFC4122")),
        ("version", @value.Value::int(4)),
      ]),
    ),
  )

  // strings.render_template
  assert_eq(
    call("strings.render_template", [
      @value.Value::String(
        "{{range $i, $name := .names}}{{if $i}},{{end}}hello {{$name}}{{end}}",
      ),
      @value.Value::string_object([
        (
          "names",
          @value.Value::array([
            @value.Value::String("ada"),
            @value.Value::String("linus"),
          ]),
        ),
      ]),
    ]),
    Some(@value.Value::String("hello ada,hello linus")),
  )

  // rego.parse_module
  guard call("rego.parse_module", [
      @value.Value::String("x.rego"),
      @value.Value::String("package foo.bar\np := 1\n"),
    ])
    is Some(Object(mod_obj)) else {
    fail("expected parsed module object")
  }
  assert_true(mod_obj.get_string("package") is Some(_))
}

///|
test "built-ins enforce decimal digit limit and preserve TooManyDigits cause" {
  let reg = @builtins.BuiltinRegistry::standard()
  let ctx = @builtins.BuiltinContext::empty()
  fn call_raw(
    name : String,
    args : Array[@value.Value],
  ) -> @value.Value? raise @builtins.BuiltinError {
    guard reg.lookup(name) is Some(entry) else {
      raise @builtins.EvalFailure(name~, message="missing builtin \{name}")
    }
    entry.call(args, ctx)
  }

  let buf = StringBuilder(capacity=10000000)
  for _ in 0..<10000000 {
    buf.write_char('9')
  }
  let max_nines = @value.Value::Number(@value.Decimal(buf.to_string()))

  // mul overflow
  try call_raw("mul", [max_nines, @value.Value::int(2)]) catch {
    @builtins.DecimalLimit(name~, digits~) => {
      assert_eq(name, "mul")
      assert_eq(digits, 10000001L)
    }
    other => fail("expected DecimalLimit for mul, got \{other}")
  } noraise {
    _ => fail("expected DecimalLimit for mul")
  }

  // div overflow with non-zero divisor must report DecimalLimit, not divide by zero
  try
    call_raw("div", [max_nines, @value.Value::Number(@value.Decimal("0.5"))])
  catch {
    @builtins.DecimalLimit(name~, digits~) => {
      assert_eq(name, "div")
      assert_eq(digits, 10000001L)
    }
    other => fail("expected DecimalLimit for div, got \{other}")
  } noraise {
    _ => fail("expected DecimalLimit for div")
  }

  // div by zero still reports EvalFailure("div", "divide by zero")
  try call_raw("div", [@value.Value::int(1), @value.Value::int(0)]) catch {
    @builtins.EvalFailure(name~, message~) => {
      assert_eq(name, "div")
      assert_eq(message, "divide by zero")
    }
    other => fail("expected EvalFailure for 1/0, got \{other}")
  } noraise {
    _ => fail("expected EvalFailure for 1/0")
  }

  // bits.lsh refuses huge shift before computing 2^40000000
  try
    call_raw("bits.lsh", [@value.Value::int(1), @value.Value::int(40000000)])
  catch {
    @builtins.DecimalLimit(name~, digits~) => {
      assert_eq(name, "bits.lsh")
      assert_true(digits > 10000000L)
    }
    other => fail("expected DecimalLimit for bits.lsh, got \{other}")
  } noraise {
    _ => fail("expected DecimalLimit for bits.lsh")
  }

  // bits.negate on 10000000 nines -> -(10^10000000) -> 10000001 digits
  try call_raw("bits.negate", [max_nines]) catch {
    @builtins.DecimalLimit(name~, digits~) => {
      assert_eq(name, "bits.negate")
      assert_eq(digits, 10000001L)
    }
    other => fail("expected DecimalLimit for bits.negate, got \{other}")
  } noraise {
    _ => fail("expected DecimalLimit for bits.negate")
  }

  // numbers.range checks oversized whole-number input before converting to BigInt
  let mut huge_exp = @value.Decimal("1e32768")
  for _ in 0..<14 {
    huge_exp = huge_exp.mul(huge_exp)
  }
  let huge_val = @value.Value::Number(huge_exp)
  try call_raw("numbers.range", [huge_val, huge_val]) catch {
    @builtins.DecimalLimit(name~, digits~) => {
      assert_eq(name, "numbers.range")
      assert_eq(digits, 536870913L)
    }
    other => fail("expected DecimalLimit for numbers.range, got \{other}")
  } noraise {
    _ => fail("expected DecimalLimit for numbers.range")
  }

  // bits.lsh with shift above Int32::max_value raises DecimalLimit for non-zero x, returns 0 for 0
  let huge_shift = @value.Value::Number(@value.Decimal("3000000000"))
  assert_eq(
    call_raw("bits.lsh", [@value.Value::int(0), huge_shift]),
    Some(@value.Value::int(0)),
  )
  try call_raw("bits.lsh", [@value.Value::int(1), huge_shift]) catch {
    @builtins.DecimalLimit(name~, digits~) => {
      assert_eq(name, "bits.lsh")
      assert_true(digits > 10000000L)
    }
    other =>
      fail("expected DecimalLimit for bits.lsh(1, 3000000000), got \{other}")
  } noraise {
    _ => fail("expected DecimalLimit for bits.lsh(1, 3000000000)")
  }

  // json.unmarshal, json.is_valid, yaml.unmarshal, yaml.is_valid propagate DecimalLimit
  let over_buf = StringBuilder(capacity=10000003)
  over_buf.write_string("0.5")
  for _ in 0..<9999998 {
    over_buf.write_char('0')
  }
  over_buf.write_char('1')
  let over_num_str = over_buf.to_string()
  for
    bname in [
      "json.unmarshal", "json.is_valid", "yaml.unmarshal", "yaml.is_valid",
    ] {
    try call_raw(bname, [@value.Value::String(over_num_str)]) catch {
      @builtins.DecimalLimit(name~, digits~) => {
        assert_eq(name, bname)
        assert_eq(digits, 10000001L)
      }
      other => fail("expected DecimalLimit for \{bname}, got \{other}")
    } noraise {
      _ => fail("expected DecimalLimit for \{bname}")
    }
  }

  // units.parse and units.parse_bytes propagate DecimalLimit
  let over_unit = @value.Value::String(over_num_str + "K")
  for bname in ["units.parse", "units.parse_bytes"] {
    try call_raw(bname, [over_unit]) catch {
      @builtins.DecimalLimit(name~, digits~) => {
        assert_eq(name, bname)
        assert_eq(digits, 10000001L)
      }
      other => fail("expected DecimalLimit for \{bname}, got \{other}")
    } noraise {
      _ => fail("expected DecimalLimit for \{bname}")
    }
  }

  // strings.render_template and rego.parse_module propagate DecimalLimit
  try
    call_raw("strings.render_template", [
      @value.Value::String("{{ " + over_num_str + " }}"),
      @value.Value::object([]),
    ])
  catch {
    @builtins.DecimalLimit(name~, digits~) => {
      assert_eq(name, "strings.render_template")
      assert_eq(digits, 10000001L)
    }
    other =>
      fail("expected DecimalLimit for strings.render_template, got \{other}")
  } noraise {
    _ => fail("expected DecimalLimit for strings.render_template")
  }
  try
    call_raw("rego.parse_module", [
      @value.Value::String("x.rego"),
      @value.Value::String("package p\nx := " + over_num_str + "\n"),
    ])
  catch {
    @builtins.DecimalLimit(name~, digits~) => {
      assert_eq(name, "rego.parse_module")
      assert_eq(digits, 10000001L)
    }
    other => fail("expected DecimalLimit for rego.parse_module, got \{other}")
  } noraise {
    _ => fail("expected DecimalLimit for rego.parse_module")
  }
}
