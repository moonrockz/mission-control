///|
test "Exact decimal in one canonical form" {
  // A sum has no rounding error
  let sum = @numerics.Decimal("0.1").add(@numerics.Decimal("0.2"))
  assert_eq(sum, @numerics.Decimal("0.3"))

  // Equal values are equal decimals with the same hash
  let d1 = @numerics.Decimal("1")
  let d2 = @numerics.Decimal("1.0")
  let d3 = @numerics.Decimal("1.000")
  let d4 = @numerics.Decimal("1e0")
  assert_eq(d1, d2)
  assert_eq(d2, d3)
  assert_eq(d3, d4)
  assert_eq(Hash::hash(d1), Hash::hash(d2))
  assert_eq(Hash::hash(d2), Hash::hash(d3))
  assert_eq(Hash::hash(d3), Hash::hash(d4))

  // A large whole number keeps each digit
  let diff = @numerics.Decimal("9007199254740993").sub(
    @numerics.Decimal("9007199254740992"),
  )
  assert_eq(diff, @numerics.Decimal("1"))
}

///|
test "Range of the power of ten" {
  // A product with a large power of ten
  let mut pos = @numerics.Decimal("1e32768")
  for _ in 0..<14 {
    let next = pos.mul(pos)
    assert_true(next.compare(pos) > 0)
    pos = next
  }
  assert_eq(pos.to_string(), "1e+536870912")

  // Two decimals at opposite sides of the range
  let mut neg_exp = @numerics.Decimal("1e-32768")
  for _ in 0..<14 {
    neg_exp = neg_exp.mul(neg_exp)
  }
  assert_eq(pos.mul(neg_exp), @numerics.Decimal("1"))
  assert_true(pos.compare(neg_exp) > 0)

  // A sum in the range with too many digits
  try pos.add(@numerics.Decimal("1")) catch {
    @numerics.DecimalError::TooManyDigits(digits~) =>
      assert_eq(digits, 536870913L)
    other => fail("expected TooManyDigits, got \{other}")
  } noraise {
    _ => fail("expected TooManyDigits for 1e+536870912 + 1")
  }
}

///|
fn repeat_char(ch : Char, count : Int32) -> String {
  let buf = StringBuilder(capacity=count)
  for _ in 0..<count {
    buf.write_char(ch)
  }
  buf.to_string()
}

///|
fn decimal_1e10000000() -> @numerics.Decimal raise @numerics.DecimalError {
  // 320 * 31250 = 10000000
  let step = @numerics.Decimal("1e31250")
  let mut acc = @numerics.Decimal::one()
  for _ in 0..<320 {
    acc = acc.mul(step)
  }
  acc
}

///|
test "Limit on the digits of an integer: 10M-digit boundary, carry, rounding, and BigInt conversions" {
  assert_eq(@numerics.max_digits, 10000000)

  // Scenario: The limit and the error on each target
  let p = decimal_1e10000000()
  assert_eq(p.to_string(), "1e+10000000")
  let p_tenth = p.mul(@numerics.Decimal("0.1")) // 10^9999999
  let one = @numerics.Decimal::one()
  let two = @numerics.Decimal("2")

  let ok_sum = p_tenth.add(one) // 10^9999999 + 1 (10000000 digits)
  assert_true(ok_sum.compare(p_tenth) > 0)
  assert_true(ok_sum.compare(p) < 0)
  assert_eq(ok_sum.sub(p_tenth), one)

  try p.add(one) catch {
    @numerics.DecimalError::TooManyDigits(digits~) =>
      assert_eq(digits, 10000001L)
    other => fail("expected TooManyDigits, got \{other}")
  } noraise {
    _ => fail("expected TooManyDigits for 1e+10000000 + 1")
  }

  // Scenario: A carry decides the limit
  // d1 = 10^9999999 + 1 (10000000 digits), d2 = 10^10000000 - 1 (10000000 digits)
  let d1 = ok_sum
  let d2 = p.sub(one)
  let d1_x2 = d1.mul(two)
  let d1_plus_d1 = d1.add(d1)
  assert_eq(d1_x2, d1_plus_d1)
  assert_true(d1_x2.compare(p_tenth) > 0)
  assert_true(d1_x2.compare(p) < 0)
  assert_eq(d1_x2.sub(p_tenth.mul(two)), two)

  try d2.mul(two) catch {
    @numerics.DecimalError::TooManyDigits(digits~) =>
      assert_eq(digits, 10000001L)
    other => fail("expected TooManyDigits, got \{other}")
  } noraise {
    _ => fail("expected TooManyDigits for 2 * (10^10000000 - 1)")
  }

  try d2.add(d2) catch {
    @numerics.DecimalError::TooManyDigits(digits~) =>
      assert_eq(digits, 10000001L)
    other => fail("expected TooManyDigits, got \{other}")
  } noraise {
    _ =>
      fail("expected TooManyDigits for (10^10000000 - 1) + (10^10000000 - 1)")
  }

  // Scenario: Rounding of a coefficient with the most digits
  let buf = StringBuilder(capacity=10000001)
  buf.write_char('.')
  for _ in 0..<10000000 {
    buf.write_char('9')
  }
  let frac_nines = @numerics.Decimal(buf.to_string())
  assert_eq(frac_nines.round(), @numerics.Decimal("1"))
  assert_eq(frac_nines.ceil(), @numerics.Decimal("1"))
  assert_eq(frac_nines.floor(), @numerics.Decimal("0"))
  assert_eq(frac_nines.trunc(), @numerics.Decimal("0"))

  // Scenario: A whole number of any size above the limit
  guard p_tenth.to_bigint() is Some(big_10_9999999) else {
    fail("expected Some(BigInt) for 10^9999999")
  }
  let big_ten = @bigint.BigInt::from_int(10)
  let big_10_10000000 = big_10_9999999 * big_ten
  let big_10_10000000_plus_1 = big_10_10000000 + @bigint.BigInt::from_int(1)

  try @numerics.Decimal::from_bigint(big_10_10000000) catch {
    @numerics.DecimalError::TooManyDigits(digits~) =>
      assert_eq(digits, 10000001L)
    other => fail("expected TooManyDigits, got \{other}")
  } noraise {
    _ => fail("expected TooManyDigits for from_bigint(10^10000000)")
  }

  try @numerics.Decimal::from_bigint(big_10_10000000_plus_1) catch {
    @numerics.DecimalError::TooManyDigits(digits~) =>
      assert_eq(digits, 10000001L)
    other => fail("expected TooManyDigits, got \{other}")
  } noraise {
    _ => fail("expected TooManyDigits for from_bigint(10^10000000 + 1)")
  }

  let res = @numerics.Decimal::from_bigint(big_10_9999999)
  assert_eq(res, p_tenth)
  assert_eq(res.to_string(), "1e+9999999")

  // Scenario: A parsed text with too many digits
  let too_long = repeat_char('9', 10000001)
  try @numerics.Decimal(too_long) catch {
    @numerics.DecimalError::TooManyDigits(digits~) =>
      assert_eq(digits, 10000001L)
    other => fail("expected TooManyDigits, got \{other}")
  } noraise {
    _ => fail("expected TooManyDigits for 10000001 nines")
  }

  // Scenario: The canonical text has no limit (d2 * 10 = 10000000 '9's then '0')
  let times_ten = d2.mul(@numerics.Decimal("10"))
  let text = times_ten.to_string()
  assert_eq(text.length(), 10000001)
  assert_eq(text.code_unit_at(0).to_int(), 0x39)
  assert_eq(text.code_unit_at(9999999).to_int(), 0x39)
  assert_eq(text.code_unit_at(10000000).to_int(), 0x30)
}

///|
test "Limit on the digits of an integer: huge exponent conversions and rem" {
  let mut pos = @numerics.Decimal("1e32768")
  for _ in 0..<14 {
    pos = pos.mul(pos)
  }

  try pos.to_bigint() catch {
    @numerics.DecimalError::TooManyDigits(digits~) =>
      assert_eq(digits, 536870913L)
    other => fail("expected TooManyDigits, got \{other}")
  } noraise {
    _ => fail("expected TooManyDigits for to_bigint")
  }

  try pos.rem(@numerics.Decimal("1")) catch {
    @numerics.DecimalError::TooManyDigits(digits~) =>
      assert_eq(digits, 536870913L)
    other => fail("expected TooManyDigits, got \{other}")
  } noraise {
    _ => fail("expected TooManyDigits for rem")
  }

  // Small conversions need no large integer
  assert_eq(pos.to_int(), None)
  assert_eq(pos.to_int64(), None)

  // A different error of the operation comes first
  try pos.rem(@numerics.Decimal("0")) catch {
    @numerics.DecimalError::DivisionByZero => ()
    other => fail("expected DivisionByZero, got \{other}")
  } noraise {
    _ => fail("expected DivisionByZero")
  }

  try @numerics.Decimal("1.5").rem(pos) catch {
    @numerics.DecimalError::NonIntegerModulo => ()
    other => fail("expected NonIntegerModulo, got \{other}")
  } noraise {
    _ => fail("expected NonIntegerModulo")
  }
}

///|
test "Decimal text parsing" {
  // Text with a sign, a fraction and an exponent
  assert_eq(@numerics.Decimal("-12.50"), @numerics.Decimal("-12.5"))
  assert_eq(@numerics.Decimal("+.5"), @numerics.Decimal("0.5"))
  assert_eq(@numerics.Decimal("1e3"), @numerics.Decimal("1000"))

  // Text with no digit after the decimal point
  assert_eq(@numerics.Decimal("1."), @numerics.Decimal("1"))
  assert_eq(@numerics.Decimal("1.e2"), @numerics.Decimal("100"))
  assert_eq(@numerics.Decimal("-.5"), @numerics.Decimal("-0.5"))

  // Text that is not a number is refused and the error holds the text
  for bad in ["abc", "", ".", "+", "1e", "1.2.3"] {
    try @numerics.Decimal(bad) catch {
      @numerics.DecimalError::InvalidDecimal(text~) => assert_eq(text, bad)
      other => fail("expected InvalidDecimal for `\{bad}`, got \{other}")
    } noraise {
      _ => fail("expected InvalidDecimal for `\{bad}`")
    }
  }

  // Exponent boundary: 32768 accepted, 32769 refused
  assert_eq(@numerics.Decimal("1e32768").to_string(), "1e+32768")
  try @numerics.Decimal("1e32769") catch {
    @numerics.DecimalError::InvalidDecimal(text~) => assert_eq(text, "1e32769")
    other => fail("expected InvalidDecimal, got \{other}")
  } noraise {
    _ => fail("expected InvalidDecimal for 1e32769")
  }
}

///|
test "Canonical decimal text" {
  // Canonical text has no digits without a value
  assert_eq(@numerics.Decimal("-12.50").to_string(), "-12.5")
  assert_eq(@numerics.Decimal("+.5").to_string(), "0.5")
  assert_eq(@numerics.Decimal("1e3").to_string(), "1000")

  // Very small and very large values use an exponent
  assert_eq(@numerics.Decimal("0.0000001").to_string(), "0.0000001")
  assert_eq(@numerics.Decimal("1e-8").to_string(), "1e-8")
  assert_eq(@numerics.Decimal("1e20").to_string(), "100000000000000000000")
  assert_eq(@numerics.Decimal("1e21").to_string(), "1e+21")

  // Canonical text reads back
  let q = @numerics.Decimal("287").div(@numerics.Decimal("3"))
  assert_eq(@numerics.Decimal(q.to_string()), q)

  // A product above the limit of the parser
  let big_prod = @numerics.Decimal("1e20000").mul(@numerics.Decimal("1e20000"))
  assert_eq(big_prod.to_string(), "1e+40000")
  try @numerics.Decimal(big_prod.to_string()) catch {
    @numerics.DecimalError::InvalidDecimal(text~) => assert_eq(text, "1e+40000")
    other => fail("expected InvalidDecimal, got \{other}")
  } noraise {
    _ => fail("expected InvalidDecimal for 1e+40000")
  }

  // Text that the parser accepts can have canonical text that the parser refuses
  let parsed = @numerics.Decimal("12345e32768")
  assert_eq(parsed.to_string(), "1.2345e+32772")
  try @numerics.Decimal(parsed.to_string()) catch {
    @numerics.DecimalError::InvalidDecimal(text~) =>
      assert_eq(text, "1.2345e+32772")
    other => fail("expected InvalidDecimal, got \{other}")
  } noraise {
    _ => fail("expected InvalidDecimal for 1.2345e+32772")
  }
}

///|
test "Exact arithmetic" {
  assert_eq(
    @numerics.Decimal("1.5").sub(@numerics.Decimal("2.75")),
    @numerics.Decimal("-1.25"),
  )
  let big = @numerics.Decimal("9007199254740993")
  assert_eq(big.mul(big), @numerics.Decimal("81129638414606699710187514626049"))
}

///|
test "Division" {
  // Exact terminating quotient
  assert_eq(
    @numerics.Decimal("1").div(@numerics.Decimal("4")),
    @numerics.Decimal("0.25"),
  )

  // Non-terminating quotient is rounded to at least 50 significant digits
  let q = @numerics.Decimal("287").div(@numerics.Decimal("3"))
  let text = q.to_string()
  assert_true(text.has_prefix("95."))
  let frac = text[3:].to_owned()
  assert_true(frac.length() >= 48)
  for i in 0..<(frac.length() - 1) {
    assert_eq(frac.code_unit_at(i).to_int(), 0x36) // '6'
  }
  assert_eq(frac.code_unit_at(frac.length() - 1).to_int(), 0x37) // '7'

  // Division by zero
  try @numerics.Decimal("1").div(@numerics.Decimal("0")) catch {
    @numerics.DecimalError::DivisionByZero => ()
    other => fail("expected DivisionByZero, got \{other}")
  } noraise {
    _ => fail("expected DivisionByZero")
  }
}

///|
test "Remainder of whole numbers" {
  assert_eq(
    @numerics.Decimal("7").rem(@numerics.Decimal("3")),
    @numerics.Decimal("1"),
  )

  try @numerics.Decimal("7.5").rem(@numerics.Decimal("2")) catch {
    @numerics.DecimalError::NonIntegerModulo => ()
    other => fail("expected NonIntegerModulo, got \{other}")
  } noraise {
    _ => fail("expected NonIntegerModulo")
  }

  try @numerics.Decimal("7").rem(@numerics.Decimal("2.5")) catch {
    @numerics.DecimalError::NonIntegerModulo => ()
    other => fail("expected NonIntegerModulo, got \{other}")
  } noraise {
    _ => fail("expected NonIntegerModulo")
  }

  // Zero divisor comes before a fraction
  try @numerics.Decimal("7.5").rem(@numerics.Decimal("0")) catch {
    @numerics.DecimalError::DivisionByZero => ()
    other => fail("expected DivisionByZero, got \{other}")
  } noraise {
    _ => fail("expected DivisionByZero")
  }
}

///|
test "Order of decimals" {
  let values = [
    @numerics.Decimal("10"),
    @numerics.Decimal("9.5"),
    @numerics.Decimal("-3"),
    @numerics.Decimal("1e1"),
  ]
  values.sort()
  assert_eq(values, [
    @numerics.Decimal("-3"),
    @numerics.Decimal("9.5"),
    @numerics.Decimal("10"),
    @numerics.Decimal("1e1"),
  ])
  assert_eq(values[2].compare(values[3]), 0)
  assert_eq(values[2], values[3])
}

///|
test "Floor and ceiling" {
  let d = @numerics.Decimal("-1.5")
  assert_eq(d.floor(), @numerics.Decimal("-2"))
  assert_eq(d.ceil(), @numerics.Decimal("-1"))
  assert_eq(@numerics.Decimal("1.5").floor(), @numerics.Decimal("1"))
  assert_eq(@numerics.Decimal("1.5").ceil(), @numerics.Decimal("2"))
  assert_eq(@numerics.Decimal("3").floor(), @numerics.Decimal("3"))
  assert_eq(@numerics.Decimal("3").ceil(), @numerics.Decimal("3"))
}

///|
test "Conversion from machine numbers" {
  assert_eq(
    @numerics.Decimal::from_int64(-9223372036854775808L).to_string(),
    "-9223372036854775808",
  )
  let big = @string.parse_bigint("123456789012345678901234567890"[:])
  assert_eq(
    @numerics.Decimal::from_bigint(big).to_string(),
    "123456789012345678901234567890",
  )
  assert_eq(@numerics.Decimal::from_int(-42).to_string(), "-42")

  let nan = 0.0 / 0.0
  let pos_inf = 1.0 / 0.0
  let neg_inf = -1.0 / 0.0
  for non_finite in [nan, pos_inf, neg_inf] {
    try @numerics.Decimal::from_double(non_finite) catch {
      @numerics.DecimalError::NonFiniteFloat => ()
      other => fail("expected NonFiniteFloat, got \{other}")
    } noraise {
      _ => fail("expected NonFiniteFloat")
    }
  }
}

///|
test "Conversion to machine numbers" {
  assert_eq(@numerics.Decimal("42").to_int(), Some(42))
  assert_eq(@numerics.Decimal("42.5").to_int(), None)
  assert_eq(@numerics.Decimal("2147483648").to_int(), None)
  assert_eq(@numerics.Decimal("2147483648").to_int64(), Some(2147483648L))
  assert_eq(@numerics.Decimal("2147483647").to_int(), Some(2147483647))
  assert_eq(
    @numerics.Decimal("42").to_bigint(),
    Some(@bigint.BigInt::from_int(42)),
  )
  assert_eq(@numerics.Decimal("42.5").to_bigint(), None)
}
