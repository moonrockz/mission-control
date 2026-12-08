///|
test "Decimal exact arithmetic and normalization match OPA v1.23.0" {
  let a = @value.Decimal("0.1")
  let b = @value.Decimal("0.2")
  let c = @value.Decimal("0.3")
  assert_eq(a.add(b), c)
  assert_eq(c.to_string(), "0.3")

  // Normalization makes 1 == 1.0 == 1e0 == 1.000
  let n1 = @value.Decimal("1")
  let n2 = @value.Decimal("1.0")
  let n3 = @value.Decimal("1e0")
  assert_eq(n1, n2)
  assert_eq(n2, n3)

  // >53-bit integer precision preserved
  let big1 = @value.Decimal("9007199254740993")
  let big2 = @value.Decimal("9007199254740992")
  assert_not_eq(big1, big2)
  assert_eq(big1.sub(big2), @value.Decimal::one())

  // Exact division and floor/ceil/round
  assert_eq(
    @value.Decimal("1").div(@value.Decimal("4")),
    @value.Decimal("0.25"),
  )
  assert_eq(@value.Decimal("-1.5").floor(), @value.Decimal("-2"))
  assert_eq(@value.Decimal("-1.5").ceil(), @value.Decimal("-1"))
  assert_eq(@value.Decimal("-1.5").round(), @value.Decimal("-2"))
  assert_eq(@value.Decimal("1.5").round(), @value.Decimal("2"))
  assert_eq(@value.Decimal("7").rem(@value.Decimal("3")), @value.Decimal("1"))

  // Error boundaries
  let mut div0 = false
  try {
    let _ = @value.Decimal("1").div(@value.Decimal::zero())
  } catch {
    @value.DecimalError::DivisionByZero => div0 = true
    _ => fail("unexpected")
  }
  assert_true(div0)

  let mut non_int_mod = false
  try {
    let _ = @value.Decimal("1.5").rem(@value.Decimal("1"))
  } catch {
    @value.DecimalError::NonIntegerModulo => non_int_mod = true
    _ => fail("unexpected")
  }
  assert_true(non_int_mod)

  let mut bad = false
  try {
    let _ = @value.Decimal("abc")
  } catch {
    @value.DecimalError::InvalidDecimal(text="abc") => bad = true
    _ => fail("unexpected")
  }
  assert_true(bad)
}

///|
test "Value total ordering, set deduplication, template formatting and codecs" {
  let mixed : Array[@value.Value] = [
    @value.Value::int(1),
    @value.Value::String("a"),
    @value.Value::Bool(true),
    @value.Value::Null,
    @value.Value::array([]),
    @value.Value::object([]),
    @value.Value::set([]),
    @value.Value::Bool(false),
  ]
  mixed.sort()
  assert_eq(mixed, [
    @value.Value::Null,
    @value.Value::Bool(false),
    @value.Value::Bool(true),
    @value.Value::int(1),
    @value.Value::String("a"),
    @value.Value::array([]),
    @value.Value::object([]),
    @value.Value::set([]),
  ])

  // Set deduplicates 1, 1.0, 1e0
  let s = @value.RegoSet::of([
    @value.Value::Number(@value.Decimal("1")),
    @value.Value::Number(@value.Decimal("1.0")),
    @value.Value::Number(@value.Decimal("1e0")),
  ])
  assert_eq(s.length(), 1)
  assert_true(s.contains(@value.Value::int(1)))

  // Template string formatting matches OPA v1.23.0
  assert_eq(@value.Value::String("foo").format_template(), "foo")
  assert_eq(@value.Value::set([]).format_template(), "set()")
  assert_eq(
    @value.Value::array([
      @value.Value::int(42),
      @value.Value::String("foo"),
      @value.Value::Null,
    ]).format_template(),
    "[42, \"foo\", null]",
  )

  // JSON exact round-trip including >53-bit integer
  let j = @value.Value::from_json_string(
    "{\"big\":9007199254740993,\"dec\":0.1,\"ok\":true}",
  )
  assert_eq(
    j.to_json_string(),
    "{\"big\":9007199254740993,\"dec\":0.1,\"ok\":true}",
  )
  let y = @value.Value::from_yaml_string("a: 1\nb: [true, null]\n")
  assert_eq(y.to_json_string(), "{\"a\":1,\"b\":[true,null]}")
  let _ = @bigint.BigInt::from_int(1)
}

///|
test "JSON and Rego texts keep characters above U+FFFF" {
  let face = "a\u{1F600}b"
  let text = @value.Value::String(face)
  assert_eq(text.to_json_string(), "\"a\u{1F600}b\"")
  assert_eq(text.format_rego(), "\"a\u{1F600}b\"")
  let key = @value.Value::string_object([(face, @value.Value::int(1))])
  assert_eq(key.to_json_string(), "{\"a\u{1F600}b\":1}")
  assert_eq(key.format_rego(), "{\"a\u{1F600}b\": 1}")
  assert_eq(@value.Value::from_json_string(text.to_json_string()), text)
}

///|
test "JSON input keeps characters above U+FFFF beside an escape" {
  assert_eq(
    @value.Value::from_json_string("\"\\u0041\u{1F600}\""),
    @value.Value::String("A\u{1F600}"),
  )
  assert_eq(
    @value.Value::from_json_string("\"\\ud83d\\ude00\""),
    @value.Value::String("\u{1F600}"),
  )
}

///|
test "half of a surrogate pair becomes U+FFFD in JSON and Rego texts" {
  for half in [0xD83D, 0xDE00] {
    let text = StringBuilder()
    text.write_char('a')
    text.write_char(half.unsafe_to_char())
    text.write_char('b')
    let value = @value.Value::String(text.to_string())
    assert_eq(value.to_json_string(), "\"a\u{FFFD}b\"")
    assert_eq(value.format_rego(), "\"a\u{FFFD}b\"")
  }
}

///|
test "YAML and JSON readers reject numbers above max_digits with TooManyDigits and no Double fallback" {
  // "0.5" + 9999998 zeros + "1" has 10000001 digits (above max_digits).
  let buf = StringBuilder(capacity=10000003)
  buf.write_string("0.5")
  for _ in 0..<9999998 {
    buf.write_char('0')
  }
  buf.write_char('1')
  let oversized = buf.to_string()

  try @value.Value::from_yaml_string(oversized) catch {
    @value.InvalidNumber(@value.DecimalError::TooManyDigits(digits~)) =>
      assert_eq(digits, 10000001L)
    other => fail("expected InvalidNumber(TooManyDigits), got \{other}")
  } noraise {
    val => fail("expected YAML reader to reject oversized real, got \{val}")
  }

  try @value.Value::from_json_string(oversized) catch {
    @value.InvalidNumber(@value.DecimalError::TooManyDigits(digits~)) =>
      assert_eq(digits, 10000001L)
    other => fail("expected InvalidNumber(TooManyDigits), got \{other}")
  } noraise {
    val => fail("expected JSON reader to reject oversized number, got \{val}")
  }
}

///|
test "Rego value JSON keeps bare JSON numbers apart from numerics JSON strings" {
  let score = @numerics.Decimal("95.67")
  let rego_obj = @value.Value::string_object([("score", Number(score))])
  assert_eq(rego_obj.to_json_string(), "{\"score\":95.67}")
  assert_eq(score.to_json().stringify(), "\"95.67\"")
}
