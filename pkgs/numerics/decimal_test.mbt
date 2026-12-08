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

  // Scenario: The canonical text has no limit, and the plain notation has
  let times_ten = d2.mul(@numerics.Decimal("10"))
  let text = times_ten.to_string()
  assert_eq(text.length(), 10000001)
  assert_eq(text.code_unit_at(0).to_int(), 0x39)
  assert_eq(text.code_unit_at(9999999).to_int(), 0x39)
  assert_eq(text.code_unit_at(10000000).to_int(), 0x30)
  try times_ten.to_plain_string() catch {
    @numerics.DecimalError::TooManyDigits(digits~) =>
      assert_eq(digits, 10000001L)
    other => fail("expected TooManyDigits for to_plain_string, got \{other}")
  } noraise {
    _ => fail("expected TooManyDigits for to_plain_string")
  }

  // Scenario: A divisor that grows when it is scaled
  // u = 10^9999999, divide (9u + 1) by (u + 1) with -1 places -> 10
  let nine_u_plus_1 = p_tenth.mul(@numerics.Decimal("9")).add(one)
  let u_plus_1 = p_tenth.add(one)
  assert_eq(
    nine_u_plus_1.div_round(u_plus_1, places=-1),
    @numerics.Decimal("10"),
  )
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

///|
test "Rounding to decimal places" {
  // An exact value rounds to two places
  assert_eq(
    @numerics.Decimal("97.125").round(places=2),
    @numerics.Decimal("97.13"),
  )
  assert_eq(
    @numerics.Decimal("97.124").round(places=2),
    @numerics.Decimal("97.12"),
  )

  // A tie rounds away from zero
  assert_eq(
    @numerics.Decimal("2.345").round(places=2),
    @numerics.Decimal("2.35"),
  )
  assert_eq(
    @numerics.Decimal("-2.345").round(places=2),
    @numerics.Decimal("-2.35"),
  )
  assert_eq(@numerics.Decimal("2.5").round(), @numerics.Decimal("3"))
  assert_eq(@numerics.Decimal("-2.5").round(), @numerics.Decimal("-3"))

  // More places than the decimal has
  assert_eq(@numerics.Decimal("2.5").round(places=5), @numerics.Decimal("2.5"))

  // A negative number of places rounds to tens and hundreds
  assert_eq(
    @numerics.Decimal("1250").round(places=-2),
    @numerics.Decimal("1300"),
  )
  assert_eq(
    @numerics.Decimal("1249").round(places=-2),
    @numerics.Decimal("1200"),
  )
  assert_eq(@numerics.Decimal("49").round(places=-2), @numerics.Decimal("0"))
  assert_eq(@numerics.Decimal("50").round(places=-2), @numerics.Decimal("100"))
  assert_eq(
    @numerics.Decimal("-50").round(places=-2),
    @numerics.Decimal("-100"),
  )

  // The largest and the smallest number of places
  assert_eq(
    @numerics.Decimal("7.5").round(places=2147483647),
    @numerics.Decimal("7.5"),
  )
  assert_eq(
    @numerics.Decimal("7").round(places=-2147483648),
    @numerics.Decimal("0"),
  )
}

///|
test "Truncation to decimal places" {
  // Truncation never increases the magnitude
  assert_eq(
    @numerics.Decimal("95.669").trunc(places=1),
    @numerics.Decimal("95.6"),
  )
  assert_eq(
    @numerics.Decimal("-95.669").trunc(places=1),
    @numerics.Decimal("-95.6"),
  )
  assert_eq(
    @numerics.Decimal("99.999").trunc(places=2),
    @numerics.Decimal("99.99"),
  )

  // Truncation with no number of places gives a whole number
  assert_eq(@numerics.Decimal("95.669").trunc(), @numerics.Decimal("95"))

  // Truncation to hundreds
  assert_eq(
    @numerics.Decimal("1299").trunc(places=-2),
    @numerics.Decimal("1200"),
  )
  assert_eq(
    @numerics.Decimal("-1299").trunc(places=-2),
    @numerics.Decimal("-1200"),
  )

  // Extreme places values
  assert_eq(
    @numerics.Decimal("7.5").trunc(places=2147483647),
    @numerics.Decimal("7.5"),
  )
  assert_eq(
    @numerics.Decimal("7").trunc(places=-2147483648),
    @numerics.Decimal("0"),
  )
}

///|
test "Division rounded to decimal places" {
  // A mean of three scores
  assert_eq(
    @numerics.Decimal("287").div_round(@numerics.Decimal("3"), places=2),
    @numerics.Decimal("95.67"),
  )

  // A quotient just below a tie is not rounded two times
  let mut sum = @numerics.Decimal::zero()
  let ninety = @numerics.Decimal("90")
  for _ in 0..<30 {
    sum = sum.add(ninety)
  }
  let last = @numerics.Decimal("89.845").sub(@numerics.Decimal("1e-60"))
  sum = sum.add(last)
  let count = @numerics.Decimal("31")
  assert_eq(sum.div_round(count, places=2), @numerics.Decimal("89.99"))
  // Verify two-step div + round would have double-rounded to 90
  assert_eq(sum.div(count).round(places=2), @numerics.Decimal("90"))

  // A tie rounds away from zero
  assert_eq(
    @numerics.Decimal("1").div_round(@numerics.Decimal("8"), places=2),
    @numerics.Decimal("0.13"),
  )
  assert_eq(
    @numerics.Decimal("-1").div_round(@numerics.Decimal("8"), places=2),
    @numerics.Decimal("-0.13"),
  )
  assert_eq(
    @numerics.Decimal("7").div_round(@numerics.Decimal("2"), places=0),
    @numerics.Decimal("4"),
  )
  assert_eq(
    @numerics.Decimal("-7").div_round(@numerics.Decimal("2"), places=0),
    @numerics.Decimal("-4"),
  )

  // An exact quotient with fewer places
  assert_eq(
    @numerics.Decimal("1").div_round(@numerics.Decimal("4"), places=5),
    @numerics.Decimal("0.25"),
  )

  // A negative number of places
  assert_eq(
    @numerics.Decimal("12345").div_round(@numerics.Decimal("1"), places=-2),
    @numerics.Decimal("12300"),
  )
  assert_eq(
    @numerics.Decimal("1250").div_round(@numerics.Decimal("1"), places=-2),
    @numerics.Decimal("1300"),
  )

  // The result can be greater than the dividend of a division by one
  assert_eq(
    @numerics.Decimal("97.045").div_round(@numerics.Decimal("1"), places=2),
    @numerics.Decimal("97.05"),
  )
  assert_eq(
    @numerics.Decimal("97.045").div_round(@numerics.Decimal("1"), places=2),
    @numerics.Decimal("97.045").round(places=2),
  )

  // An exact quotient with a very large number of places
  assert_eq(
    @numerics.Decimal("1").div_round(@numerics.Decimal("4"), places=2147483647),
    @numerics.Decimal("0.25"),
  )

  // A quotient without an end with too many places
  try
    @numerics.Decimal("1").div_round(@numerics.Decimal("3"), places=10000000)
  catch {
    @numerics.DecimalError::TooManyDigits(digits~) =>
      assert_true(digits > 10000000L)
    other => fail("expected TooManyDigits, got \{other}")
  } noraise {
    _ => fail("expected TooManyDigits for 1/3 with 10000000 places")
  }

  // Division by zero with places
  try @numerics.Decimal("1").div_round(@numerics.Decimal("0"), places=2) catch {
    @numerics.DecimalError::DivisionByZero => ()
    other => fail("expected DivisionByZero, got \{other}")
  } noraise {
    _ => fail("expected DivisionByZero")
  }
}

///|
test "Plain notation" {
  // Plain notation has no exponent
  assert_eq(
    @numerics.Decimal("1e21").to_plain_string(),
    "1000000000000000000000",
  )
  assert_eq(@numerics.Decimal("1e-8").to_plain_string(), "0.00000001")
  assert_eq(@numerics.Decimal("-1e-8").to_plain_string(), "-0.00000001")

  // Plain notation has no digits without a value
  assert_eq(@numerics.Decimal("-12.50").to_plain_string(), "-12.5")
  assert_eq(@numerics.Decimal("+.5").to_plain_string(), "0.5")
  assert_eq(@numerics.Decimal("1e3").to_plain_string(), "1000")
  assert_eq(@numerics.Decimal("0.0").to_plain_string(), "0")

  // Plain notation reads back where the canonical text does not
  let d = @numerics.Decimal("12345e32768")
  let plain = d.to_plain_string()
  assert_eq(plain.length(), 32773)
  for i in 0..<plain.length() {
    let c = plain.code_unit_at(i).to_int()
    assert_true(c >= 0x30 && c <= 0x39)
  }
  assert_eq(@numerics.Decimal(plain), d)

  // A value with at most six decimal places has one text
  for text in ["0.000001", "95.67", "100"] {
    let val = @numerics.Decimal(text)
    assert_eq(val.to_plain_string(), text)
    assert_eq(val.to_string(), text)
  }

  // Plain notation with too many digits
  let mut pos = @numerics.Decimal("1e32768")
  for _ in 0..<14 {
    pos = pos.mul(pos)
  }
  try pos.to_plain_string() catch {
    @numerics.DecimalError::TooManyDigits(digits~) =>
      assert_eq(digits, 536870913L)
    other => fail("expected TooManyDigits, got \{other}")
  } noraise {
    _ => fail("expected TooManyDigits for 1e+536870912.to_plain_string()")
  }
}

///|
test "JSON form of a decimal" {
  // A decimal becomes a JSON string
  assert_eq(@numerics.Decimal("95.67").to_json(), Json::string("95.67"))

  // A value with at most six decimal places has no exponent in JSON
  for text in ["0.000001", "0.5", "100"] {
    let d = @numerics.Decimal(text)
    assert_eq(d.to_json(), Json::string(text))
    assert_eq(d.to_json(), Json::string(d.to_plain_string()))
  }

  // The JSON form reads back to an equal decimal
  let q = @numerics.Decimal("287").div(@numerics.Decimal("3"))
  let round_tripped : @numerics.Decimal = @json.from_json(q.to_json())
  assert_eq(round_tripped, q)

  // Text that is not canonical is accepted
  let d_half : @numerics.Decimal = @json.from_json(Json::string("0.50"))
  assert_eq(d_half, @numerics.Decimal("0.5"))
  let d_small : @numerics.Decimal = @json.from_json(Json::string("0.00000001"))
  assert_eq(d_small, @numerics.Decimal("1e-8"))

  // A JSON number is refused with a decode error whose path names the field
  let obj_json = @json.parse("{\"score\": 0.5}")
  try {
    let _ : Map[String, @numerics.Decimal] = @json.from_json(obj_json)
  } catch {
    @json.JsonDecodeError((path, _)) =>
      assert_true(path.to_string().contains("score"))
  } noraise {
    _ => fail("expected JsonDecodeError for JSON number in field `score`")
  }

  // A JSON string that is not a decimal is refused
  try {
    let _ : @numerics.Decimal = @json.from_json(Json::string("abc"))
  } catch {
    @json.JsonDecodeError(_) => ()
  } noraise {
    _ => fail("expected JsonDecodeError for \"abc\"")
  }

  // The reader refuses an exponent above the limit, also in text that the module wrote
  let buf = StringBuilder(capacity=32771)
  buf.write_string("0.")
  for _ in 0..<32768 {
    buf.write_char('0')
  }
  buf.write_char('1')
  let tiny = @numerics.Decimal(buf.to_string())
  let tiny_json = tiny.to_json()
  assert_eq(tiny_json, Json::string("1e-32769"))
  try {
    let _ : @numerics.Decimal = @json.from_json(tiny_json)
  } catch {
    @json.JsonDecodeError(_) => ()
  } noraise {
    _ => fail("expected JsonDecodeError for \"1e-32769\"")
  }
}

///|
test "Generator and shrinker produce 200 canonical decimals that read back from canonical text" {
  let gen : @quickcheck.Generator[@numerics.Decimal] = @quickcheck.spawn()
  let samples = gen.samples(count=200, size=30, seed=20261208UL)
  assert_eq(samples.length(), 200)
  for d in samples {
    let text = d.to_string()
    let reparsed = @numerics.Decimal(text)
    assert_eq(reparsed, d)
    assert_eq(reparsed.to_string(), text)
    let mut shrink_count = 0
    for s in @shrink.Shrink::shrink(d) {
      let s_text = s.to_string()
      let s_reparsed = @numerics.Decimal(s_text)
      assert_eq(s_reparsed, s)
      assert_eq(s_reparsed.to_string(), s_text)
      shrink_count += 1
      if shrink_count >= 16 {
        break
      }
    }
  }
}
