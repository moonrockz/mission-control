///|
/// Maximum number of decimal digits allowed in a `Decimal` coefficient, a
/// parsed text, a converted whole number, or a plain notation string.
pub let max_digits : Int32 = 10000000

///|
let max_digits_i64 : Int64 = 10000000L

///|
/// Raised when parsing or evaluating a `Decimal` breaks a rule.
#derive(Eq, Debug)
pub(all) suberror DecimalError {
  /// The text is not a valid Rego decimal or scientific number.
  InvalidDecimal(text~ : String)
  /// Division or remainder by zero.
  DivisionByZero
  /// Remainder requires integer operands.
  NonIntegerModulo
  /// Non-finite IEEE-754 float (NaN or Infinity).
  NonFiniteFloat
  /// The operation requires an integer or plain decimal text of more than
  /// `max_digits` decimal digits. `digits` holds at least the number of digits
  /// required.
  TooManyDigits(digits~ : Int64)
}

///|
pub impl Show for DecimalError with fn output(self, logger) {
  match self {
    InvalidDecimal(text~) => logger.write_string("invalid decimal `\{text}`")
    DivisionByZero => logger.write_string("division by zero")
    NonIntegerModulo => logger.write_string("modulo requires integer operands")
    NonFiniteFloat => logger.write_string("non-finite floating-point value")
    TooManyDigits(digits~) =>
      logger.write_string(
        "decimal exceeds maximum of \{max_digits} digits (needs at least \{digits})",
      )
  }
}

///|
/// Exact arbitrary-precision decimal number represented canonically as
/// `coeff * 10^exp`. Invariant: if `coeff == 0`, then `exp == 0` and `neg == false`;
/// otherwise `coeff` is not divisible by 10, and `coeff` has at most
/// `max_digits` (10000000) decimal digits. Structural equality therefore equals
/// mathematical equality (`1 == 1.0 == 1e0`).
///
/// Results are exact (or raise `TooManyDigits` when an integer or plain text
/// would exceed `max_digits` digits) while the power of ten of each operand and
/// of the result has a magnitude of at most 1000000000. Outside that range,
/// `exp` can wrap silently in 32-bit arithmetic (tracked by issue
/// `moonbase-4of`).
#derive(Eq, Hash, Debug)
struct Decimal {
  neg : Bool
  limbs : ReadOnlyArray[UInt32]
  exp : Int32
}

///|
let big_zero : @bigint.BigInt = @bigint.BigInt::from_int(0)

///|
let big_one : @bigint.BigInt = @bigint.BigInt::from_int(1)

///|
let big_five : @bigint.BigInt = @bigint.BigInt::from_int(5)

///|
/// Computes `5^n` for `n >= 0` using MSB-first binary exponentiation so that
/// every non-squaring step is an `O(N)` single-limb multiply by 5.
fn pow5_bigint(n : Int32) -> @bigint.BigInt {
  if n <= 0 {
    return big_one
  }
  let mut top = 30
  while top > 0 && ((n >> top) & 1) == 0 {
    top -= 1
  }
  let mut result = big_one
  let mut bit = top
  while bit >= 0 {
    result = result * result
    if ((n >> bit) & 1) == 1 {
      result = result * big_five
    }
    bit -= 1
  }
  result
}

///|
fn pow10_bigint(n : Int32) -> @bigint.BigInt {
  if n <= 0 {
    return big_one
  }
  pow5_bigint(n) << n
}

///|
/// Returns the number of trailing zero bits of a positive `BigInt` in O(N) on
/// every target (avoiding `BigInt::ctz`'s 1-bit-at-a-time loop on `js`).
fn count_trailing_zero_bits(abs_n : @bigint.BigInt) -> Int32 {
  if abs_n.is_zero() || (abs_n & big_one) != big_zero {
    return 0
  }
  (abs_n ^ (abs_n - big_one)).bit_length() - 1
}

///|
/// Raises `TooManyDigits` when `|n|` has more than `max_digits` decimal digits,
/// without building an integer larger than `pow10(max_digits)`.
fn check_bigint_digits(n : @bigint.BigInt) -> Unit raise DecimalError {
  if n.is_zero() {
    return
  }
  let abs_n = if n < big_zero { -n } else { n }
  let bits = abs_n.bit_length()
  if bits > 200000000 {
    let min_digits = (bits.to_int64() - 1L) * 301029L / 1000000L + 1L
    raise TooManyDigits(digits=min_digits)
  }
  let lo = (bits.to_int64() - 1L) * 30102999566L / 100000000000L + 1L
  if lo > max_digits_i64 {
    raise TooManyDigits(digits=lo)
  }
  let hi = bits.to_int64() * 30102999567L / 100000000000L + 1L
  if hi > max_digits_i64 && abs_n >= pow10_bigint(max_digits) {
    raise TooManyDigits(digits=max_digits_i64 + 1L)
  }
}

///|
fn Decimal::normalize(
  neg : Bool,
  limbs : ReadOnlyArray[UInt32],
  exp : Int32,
) -> Decimal {
  if limbs.is_empty() {
    return { neg: false, limbs: [], exp: 0, }
  }
  let (stripped, zeros) = limbs_strip_trailing_zeros(limbs)
  { neg, limbs: stripped, exp: exp + zeros, }
}

///|
fn Decimal::normalize_checked(
  neg : Bool,
  limbs : ReadOnlyArray[UInt32],
  exp : Int32,
) -> Decimal raise DecimalError {
  let d = Decimal::normalize(neg, limbs, exp)
  let dlen = limbs_digit_len(d.limbs)
  if dlen > max_digits {
    raise TooManyDigits(digits=dlen.to_int64())
  }
  d
}

///|
/// Zero (`0`).
pub fn Decimal::zero() -> Decimal {
  { neg: false, limbs: [], exp: 0, }
}

///|
/// One (`1`).
pub fn Decimal::one() -> Decimal {
  { neg: false, limbs: [1U], exp: 0, }
}

///|
/// Constructs a `Decimal` from a 32-bit integer.
pub fn Decimal::from_int(n : Int32) -> Decimal {
  Decimal::from_int64(n.to_int64())
}

///|
/// Constructs a `Decimal` from a 64-bit integer.
pub fn Decimal::from_int64(n : Int64) -> Decimal {
  if n == 0L {
    return Decimal::zero()
  }
  let neg = n < 0L
  let mag = if n == -9223372036854775808L {
    9223372036854775808UL
  } else if neg {
    (-n).reinterpret_as_uint64()
  } else {
    n.reinterpret_as_uint64()
  }
  Decimal::normalize(neg, limbs_from_u64(mag), 0)
}

///|
/// Constructs a `Decimal` from an arbitrary-precision `BigInt`.
/// Raises `TooManyDigits` when `n` has more than `max_digits` decimal digits,
/// checked before normalization.
pub fn Decimal::from_bigint(n : @bigint.BigInt) -> Decimal raise DecimalError {
  check_bigint_digits(n)
  if n.is_zero() {
    return Decimal::zero()
  }
  let neg = n < big_zero
  let abs_n = if neg { -n } else { n }
  if abs_n.bit_length() <= 64 {
    return Decimal::normalize(neg, limbs_from_u64(abs_n.to_uint64()), 0)
  }
  // Fast path for exact powers of ten (such as 10^9999999) without full
  // base-2 -> base-10 string conversion.
  let tz2 = count_trailing_zero_bits(abs_n)
  if tz2 >= 100 {
    let odd = abs_n >> tz2
    let odd_bits = odd.bit_length().to_int64()
    let expected = tz2.to_int64() * 2321928095L / 1000000000L + 1L
    if odd_bits >= expected - 1L &&
      odd_bits <= expected + 1L &&
      odd == pow5_bigint(tz2) {
      return { neg, limbs: [1U], exp: tz2, }
    }
  }
  let digits = abs_n.to_string()
  let limbs = limbs_from_digit_slices(digits, 0, digits.length(), 0, 0)
  Decimal::normalize(neg, limbs, 0)
}

///|
/// Constructs a `Decimal` from a finite IEEE-754 `Double`.
pub fn Decimal::from_double(n : Double) -> Decimal raise DecimalError {
  if n.is_nan() || n.is_inf() {
    raise NonFiniteFloat
  }
  Decimal::Decimal(n.to_string())
}

///|
/// Parses a Rego numeric string (optional leading `+`/`-`, integer/fraction,
/// optional scientific exponent `e`/`E` with magnitude at most 32768) into a
/// canonical `Decimal`. Raises `TooManyDigits` when the text has more than
/// `max_digits` digits.
pub fn Decimal::Decimal(text : String) -> Decimal raise DecimalError {
  let len = text.length()
  if len == 0 {
    raise InvalidDecimal(text~)
  }
  let mut i = 0
  let mut neg = false
  if text.code_unit_at(i).to_int() == 0x2D {
    neg = true
    i += 1
  } else if text.code_unit_at(i).to_int() == 0x2B {
    i += 1
  }
  if i >= len {
    raise InvalidDecimal(text~)
  }
  let int_start = i
  while i < len {
    let c = text.code_unit_at(i).to_int()
    if c >= 0x30 && c <= 0x39 {
      i += 1
    } else {
      break
    }
  }
  let int_end = i
  let int_digits = int_end - int_start
  let mut frac_start = i
  let mut frac_end = i
  let mut frac_digits = 0
  if i < len && text.code_unit_at(i).to_int() == 0x2E {
    i += 1
    frac_start = i
    while i < len {
      let c = text.code_unit_at(i).to_int()
      if c >= 0x30 && c <= 0x39 {
        i += 1
      } else {
        break
      }
    }
    frac_end = i
    frac_digits = frac_end - frac_start
    if frac_digits == 0 && int_digits == 0 {
      raise InvalidDecimal(text~)
    }
  }
  if int_digits == 0 && frac_digits == 0 {
    raise InvalidDecimal(text~)
  }
  let mut exp = -frac_digits
  if i < len {
    let ch = text.code_unit_at(i).to_int()
    if ch == 0x65 || ch == 0x45 {
      i += 1
      let mut exp_neg = false
      if i < len {
        let s = text.code_unit_at(i).to_int()
        if s == 0x2D {
          exp_neg = true
          i += 1
        } else if s == 0x2B {
          i += 1
        }
      }
      let exp_start = i
      let mut exp_val = 0
      while i < len {
        let c = text.code_unit_at(i).to_int()
        if c >= 0x30 && c <= 0x39 {
          if exp_val <= 32768 {
            exp_val = exp_val * 10 + (c - 0x30)
          }
          i += 1
        } else {
          break
        }
      }
      if i == exp_start || exp_val > 32768 {
        raise InvalidDecimal(text~)
      }
      exp += if exp_neg { -exp_val } else { exp_val }
    }
  }
  if i != len {
    raise InvalidDecimal(text~)
  }
  let total_digits = int_digits.to_int64() + frac_digits.to_int64()
  if total_digits > max_digits_i64 {
    raise TooManyDigits(digits=total_digits)
  }
  let limbs = limbs_from_digit_slices(
    text, int_start, int_end, frac_start, frac_end,
  )
  Decimal::normalize(neg, limbs, exp)
}

///|
/// Reports whether this decimal is zero.
pub fn Decimal::is_zero(self : Decimal) -> Bool {
  self.limbs.is_empty()
}

///|
/// Reports whether this decimal is strictly negative.
pub fn Decimal::is_negative(self : Decimal) -> Bool {
  self.neg && !self.limbs.is_empty()
}

///|
/// Reports whether this decimal has no fractional part.
pub fn Decimal::is_integer(self : Decimal) -> Bool {
  self.exp >= 0
}

///|
/// Returns the exact `BigInt` value when this decimal is an integer.
/// Raises `TooManyDigits` when the integer has more than `max_digits` digits.
pub fn Decimal::to_bigint(self : Decimal) -> @bigint.BigInt? raise DecimalError {
  if self.exp < 0 {
    return None
  }
  if self.is_zero() {
    return Some(big_zero)
  }
  let total_digits = limbs_digit_len(self.limbs).to_int64() +
    self.exp.to_int64()
  if total_digits > max_digits_i64 {
    raise TooManyDigits(digits=total_digits)
  }
  let base_val = limbs_to_bigint(self.limbs)
  let mag = if self.exp > 0 {
    base_val * pow10_bigint(self.exp)
  } else {
    base_val
  }
  Some(if self.neg { -mag } else { mag })
}

///|
/// Returns the exact 64-bit integer value when this decimal is an integer in
/// the `Int64` range.
pub fn Decimal::to_int64(self : Decimal) -> Int64? {
  if self.exp < 0 {
    return None
  }
  if self.is_zero() {
    return Some(0L)
  }
  let total_digits = limbs_digit_len(self.limbs).to_int64() +
    self.exp.to_int64()
  // Int64 bounds (-9223372036854775808..=9223372036854775807) have 19 digits.
  if total_digits > 19L {
    return None
  }
  let scaled = limbs_shift_left_digits(self.limbs, self.exp)
  // Convert at most 3 base-10^9 limbs to UInt64 (19 digits <= 9.99e18 < 2^64).
  let mut mag = 0UL
  let mut i = scaled.length() - 1
  while i >= 0 {
    mag = mag * limb_base64 + scaled[i].to_uint64()
    i -= 1
  }
  if self.neg {
    if mag > 9223372036854775808UL {
      return None
    }
    if mag == 9223372036854775808UL {
      return Some(-9223372036854775808L)
    }
    Some(-mag.reinterpret_as_int64())
  } else {
    if mag > 9223372036854775807UL {
      return None
    }
    Some(mag.reinterpret_as_int64())
  }
}

///|
/// Returns the exact 32-bit integer value when this decimal is an integer in
/// the `Int32` range.
pub fn Decimal::to_int(self : Decimal) -> Int32? {
  if self.exp < 0 {
    return None
  }
  if self.is_zero() {
    return Some(0)
  }
  let total_digits = limbs_digit_len(self.limbs).to_int64() +
    self.exp.to_int64()
  // Int32 bounds (-2147483648..=2147483647) have 10 digits.
  if total_digits > 10L {
    return None
  }
  guard self.to_int64() is Some(v) else { return None }
  if v < -2147483648L || v > 2147483647L {
    return None
  }
  Some(v.to_int())
}

///|
/// Converts this decimal to an approximate IEEE-754 `Double`.
pub fn Decimal::to_double(self : Decimal) -> Double {
  @string.parse_double(self.to_string()) catch {
    _ => 0.0
  }
}

///|
/// Negates this decimal.
pub fn Decimal::neg(self : Decimal) -> Decimal {
  if self.is_zero() {
    self
  } else {
    { neg: !self.neg, limbs: self.limbs, exp: self.exp, }
  }
}

///|
/// Absolute value of this decimal.
pub fn Decimal::abs(self : Decimal) -> Decimal {
  if self.is_negative() {
    self.neg()
  } else {
    self
  }
}

///|
/// Total mathematical order on `Decimal`.
pub impl Compare for Decimal with fn compare(self, other) {
  let s1 = if self.is_zero() { 0 } else if self.neg { -1 } else { 1 }
  let s2 = if other.is_zero() { 0 } else if other.neg { -1 } else { 1 }
  if s1 != s2 {
    return s1.compare(s2)
  }
  if s1 == 0 {
    return 0
  }
  // Fast magnitude check by decimal order (digit_len + exp) in 64 bits.
  let mag1 = limbs_digit_len(self.limbs).to_int64() + self.exp.to_int64()
  let mag2 = limbs_digit_len(other.limbs).to_int64() + other.exp.to_int64()
  if mag1 != mag2 {
    return if s1 > 0 { mag1.compare(mag2) } else { mag2.compare(mag1) }
  }
  let mag_cmp = if self.exp == other.exp {
    limbs_cmp(self.limbs, other.limbs)
  } else if self.exp > other.exp {
    let scaled = limbs_shift_left_digits(self.limbs, self.exp - other.exp)
    limbs_cmp(scaled, other.limbs)
  } else {
    let scaled = limbs_shift_left_digits(other.limbs, other.exp - self.exp)
    limbs_cmp(self.limbs, scaled)
  }
  if s1 > 0 {
    mag_cmp
  } else {
    -mag_cmp
  }
}

///|
pub extend Decimal with Compare::{compare}

///|
fn add_signed_limbs(
  neg1 : Bool,
  a : ReadOnlyArray[UInt32],
  neg2 : Bool,
  b : ReadOnlyArray[UInt32],
  exp : Int32,
) -> Decimal raise DecimalError {
  if neg1 == neg2 {
    Decimal::normalize_checked(neg1, limbs_add(a, b), exp)
  } else {
    let cmp = limbs_cmp(a, b)
    if cmp == 0 {
      Decimal::zero()
    } else if cmp > 0 {
      Decimal::normalize_checked(neg1, limbs_sub(a, b), exp)
    } else {
      Decimal::normalize_checked(neg2, limbs_sub(b, a), exp)
    }
  }
}

///|
/// Exact decimal addition. Raises `TooManyDigits` when the result coefficient
/// would exceed `max_digits` decimal digits.
pub fn Decimal::add(
  self : Decimal,
  other : Decimal,
) -> Decimal raise DecimalError {
  if self.is_zero() {
    return other
  }
  if other.is_zero() {
    return self
  }
  if self.exp == other.exp {
    return add_signed_limbs(
      self.neg,
      self.limbs,
      other.neg,
      other.limbs,
      self.exp,
    )
  }
  let (hi, lo) = if self.exp > other.exp {
    (self, other)
  } else {
    (other, self)
  }
  let diff = hi.exp.to_int64() - lo.exp.to_int64()
  let scaled_hi_len = limbs_digit_len(hi.limbs).to_int64() + diff
  let same_sign = hi.neg == lo.neg
  // Because `lo` is canonical (`lo.limbs[0] % 10 != 0`) and `diff > 0`, the
  // sum `hi * 10^diff + lo` has no trailing decimal zeros.
  if same_sign {
    if scaled_hi_len > max_digits_i64 {
      raise TooManyDigits(digits=scaled_hi_len)
    }
  } else if scaled_hi_len - 1L > max_digits_i64 {
    raise TooManyDigits(digits=scaled_hi_len - 1L)
  }
  let scaled = limbs_shift_left_digits(hi.limbs, diff.to_int())
  add_signed_limbs(hi.neg, scaled, lo.neg, lo.limbs, lo.exp)
}

///|
/// Exact decimal subtraction. Raises `TooManyDigits` when the result
/// coefficient would exceed `max_digits` decimal digits.
pub fn Decimal::sub(
  self : Decimal,
  other : Decimal,
) -> Decimal raise DecimalError {
  self.add(other.neg())
}

///|
/// Exact decimal multiplication. Raises `TooManyDigits` when the result
/// coefficient would exceed `max_digits` decimal digits.
pub fn Decimal::mul(
  self : Decimal,
  other : Decimal,
) -> Decimal raise DecimalError {
  if self.is_zero() || other.is_zero() {
    return Decimal::zero()
  }
  Decimal::normalize_checked(
    self.neg != other.neg,
    limbs_mul(self.limbs, other.limbs),
    self.exp + other.exp,
  )
}

///|
/// Exact decimal division when terminating, else rounded to at least 50
/// significant digits (half away from zero). Raises `DivisionByZero` when
/// `other` is zero, or `TooManyDigits` when the result coefficient would
/// exceed `max_digits` decimal digits.
///
/// To divide and round directly to a fixed number of decimal places without
/// double rounding, use `Decimal::div_round`.
pub fn Decimal::div(
  self : Decimal,
  other : Decimal,
) -> Decimal raise DecimalError {
  if other.is_zero() {
    raise DivisionByZero
  }
  if self.is_zero() {
    return Decimal::zero()
  }
  let neg = self.neg != other.neg
  let num = self.limbs
  let den = other.limbs
  // Check if den divides evenly into a power of 10 (factors only of 2 and 5).
  let (d_no2, twos) = limbs_strip_twos(den)
  let (d, fives) = limbs_strip_fives(d_no2)
  let (q0, rem0) = limbs_div_mod(num, d)
  if rem0.is_empty() {
    let (q_abs, result_exp) = if twos >= fives {
      let extra_5 = twos - fives
      let (q0_rem, cancel) = limbs_strip_twos_capped(q0, extra_5)
      let p5_exp = extra_5 - cancel
      let min_digits = limbs_digit_len(q0_rem).to_int64() -
        1L +
        p5_exp.to_int64() * 698970004L / 1000000000L +
        1L
      if min_digits > max_digits_i64 {
        raise TooManyDigits(digits=min_digits)
      }
      let scaled = if p5_exp > 0 {
        limbs_mul(q0_rem, limbs_pow_u32(5U, p5_exp))
      } else {
        q0_rem
      }
      (scaled, self.exp - other.exp - twos + cancel)
    } else {
      let extra_2 = fives - twos
      let (q0_rem, cancel) = limbs_strip_fives_capped(q0, extra_2)
      let p2_exp = extra_2 - cancel
      let min_digits = limbs_digit_len(q0_rem).to_int64() -
        1L +
        p2_exp.to_int64() * 301029995L / 1000000000L +
        1L
      if min_digits > max_digits_i64 {
        raise TooManyDigits(digits=min_digits)
      }
      let scaled = if p2_exp > 0 {
        limbs_mul(q0_rem, limbs_pow_u32(2U, p2_exp))
      } else {
        q0_rem
      }
      (scaled, self.exp - other.exp - fives + cancel)
    }
    return Decimal::normalize_checked(neg, q_abs, result_exp)
  }
  // Non-terminating decimal: compute 50 significant digits with rounding.
  let sig_digits = 50
  let num_len = limbs_digit_len(num)
  let den_len = limbs_digit_len(den)
  let shift = sig_digits + den_len - num_len + 1
  let k = if shift > 0 { shift } else { 1 }
  let scaled_num = limbs_shift_left_digits(num, k)
  let (q, rem) = limbs_div_mod(scaled_num, den)
  let q_rounded = if limbs_cmp(rem, limbs_sub(den, rem)) >= 0 {
    limbs_add_u32(q, 1U)
  } else {
    q
  }
  Decimal::normalize_checked(neg, q_rounded, self.exp - other.exp - k)
}

///|
/// Divides `self` by `other` and rounds the exact quotient once to `places`
/// decimal places (half away from zero). Negative `places` rounds to tens,
/// hundreds, and higher powers of ten.
///
/// Raises `DivisionByZero` when `other` is zero, or `TooManyDigits` when the
/// scaled operand or rounded coefficient would exceed `max_digits` digits.
pub fn Decimal::div_round(
  self : Decimal,
  other : Decimal,
  places~ : Int32,
) -> Decimal raise DecimalError {
  if other.is_zero() {
    raise DivisionByZero
  }
  if self.is_zero() {
    return Decimal::zero()
  }
  let neg = self.neg != other.neg
  let num = self.limbs
  let den = other.limbs
  // Fast path: if the exact quotient terminates (divisor has only factors of 2
  // and 5 after cancellation) and fits within `max_digits`, return it directly
  // when it has at most `places` decimal places, or round it once with `round`.
  let (d_no2, twos) = limbs_strip_twos(den)
  let (d, fives) = limbs_strip_fives(d_no2)
  let (q0, rem0) = limbs_div_mod(num, d)
  if rem0.is_empty() {
    let target_exp = -places.to_int64()
    if twos >= fives {
      let extra_5 = twos - fives
      let (q0_rem, cancel) = limbs_strip_twos_capped(q0, extra_5)
      let p5_exp = extra_5 - cancel
      let exact_exp = self.exp.to_int64() -
        other.exp.to_int64() -
        twos.to_int64() +
        cancel.to_int64()
      let min_digits = limbs_digit_len(q0_rem).to_int64() -
        1L +
        p5_exp.to_int64() * 698970004L / 1000000000L +
        1L
      if min_digits <= max_digits_i64 {
        let scaled = if p5_exp > 0 {
          limbs_mul(q0_rem, limbs_pow_u32(5U, p5_exp))
        } else {
          q0_rem
        }
        let exact = Decimal::normalize(neg, scaled, exact_exp.to_int())
        if exact_exp >= target_exp {
          let dlen = limbs_digit_len(exact.limbs)
          if dlen > max_digits {
            raise TooManyDigits(digits=dlen.to_int64())
          }
          return exact
        }
        let rounded = exact.round(places~)
        let dlen = limbs_digit_len(rounded.limbs)
        if dlen > max_digits {
          raise TooManyDigits(digits=dlen.to_int64())
        }
        return rounded
      } else if exact_exp >= target_exp {
        raise TooManyDigits(digits=min_digits)
      }
    } else {
      let extra_2 = fives - twos
      let (q0_rem, cancel) = limbs_strip_fives_capped(q0, extra_2)
      let p2_exp = extra_2 - cancel
      let exact_exp = self.exp.to_int64() -
        other.exp.to_int64() -
        fives.to_int64() +
        cancel.to_int64()
      let min_digits = limbs_digit_len(q0_rem).to_int64() -
        1L +
        p2_exp.to_int64() * 301029995L / 1000000000L +
        1L
      if min_digits <= max_digits_i64 {
        let scaled = if p2_exp > 0 {
          limbs_mul(q0_rem, limbs_pow_u32(2U, p2_exp))
        } else {
          q0_rem
        }
        let exact = Decimal::normalize(neg, scaled, exact_exp.to_int())
        if exact_exp >= target_exp {
          let dlen = limbs_digit_len(exact.limbs)
          if dlen > max_digits {
            raise TooManyDigits(digits=dlen.to_int64())
          }
          return exact
        }
        let rounded = exact.round(places~)
        let dlen = limbs_digit_len(rounded.limbs)
        if dlen > max_digits {
          raise TooManyDigits(digits=dlen.to_int64())
        }
        return rounded
      } else if exact_exp >= target_exp {
        raise TooManyDigits(digits=min_digits)
      }
    }
  }
  // General exact integer quotient and remainder for rounding once to `places`.
  let shift = self.exp.to_int64() - other.exp.to_int64() + places.to_int64()
  let num_len = limbs_digit_len(num).to_int64()
  let den_len = limbs_digit_len(den).to_int64()
  // If exact scaled ratio < 0.1 < 0.5, it rounds directly to zero with no scaling.
  if num_len + shift < den_len - 1L {
    return Decimal::zero()
  }
  let (scaled_num, scaled_den) = if shift >= 0L {
    let scaled_num_len = num_len + shift
    if scaled_num_len > max_digits_i64 {
      raise TooManyDigits(digits=scaled_num_len)
    }
    (limbs_shift_left_digits(num, shift.to_int()), den)
  } else {
    let neg_shift = -shift
    let scaled_den_len = den_len + neg_shift
    if scaled_den_len > 2L * max_digits_i64 + 2L {
      raise TooManyDigits(digits=scaled_den_len)
    }
    (num, limbs_shift_left_digits(den, neg_shift.to_int()))
  }
  let (q, rem) = limbs_div_mod(scaled_num, scaled_den)
  let q_rounded = if limbs_cmp(rem, limbs_sub(scaled_den, rem)) >= 0 {
    limbs_add_u32(q, 1U)
  } else {
    q
  }
  Decimal::normalize_checked(neg, q_rounded, -places)
}

///|
/// Integer remainder (`a % b`). Raises `DivisionByZero` if `other` is zero,
/// `NonIntegerModulo` if either operand has a fractional part, or
/// `TooManyDigits` if either operand exceeds `max_digits` digits as a whole
/// number.
pub fn Decimal::rem(
  self : Decimal,
  other : Decimal,
) -> Decimal raise DecimalError {
  if other.is_zero() {
    raise DivisionByZero
  }
  if !self.is_integer() || !other.is_integer() {
    raise NonIntegerModulo
  }
  if self.is_zero() {
    return Decimal::zero()
  }
  let self_digits = limbs_digit_len(self.limbs).to_int64() + self.exp.to_int64()
  if self_digits > max_digits_i64 {
    raise TooManyDigits(digits=self_digits)
  }
  let other_digits = limbs_digit_len(other.limbs).to_int64() +
    other.exp.to_int64()
  if other_digits > max_digits_i64 {
    raise TooManyDigits(digits=other_digits)
  }
  let a = limbs_shift_left_digits(self.limbs, self.exp)
  let b = limbs_shift_left_digits(other.limbs, other.exp)
  let (_, r) = limbs_div_mod(a, b)
  Decimal::normalize(self.neg, r, 0)
}

///|
/// Floor to the greatest integer less than or equal to `self`.
pub fn Decimal::floor(self : Decimal) -> Decimal {
  if self.exp >= 0 {
    return self
  }
  let drop = -self.exp.to_int64()
  let dlen = limbs_digit_len(self.limbs).to_int64()
  if dlen <= drop {
    return if self.neg { Decimal::from_int(-1) } else { Decimal::zero() }
  }
  let k = drop.to_int()
  let q = limbs_div_pow10(self.limbs, k)
  let has_rem = limbs_has_nonzero_low_digits(self.limbs, k)
  if self.neg && has_rem {
    Decimal::normalize(true, limbs_add_u32(q, 1U), 0)
  } else {
    Decimal::normalize(self.neg, q, 0)
  }
}

///|
/// Ceiling to the smallest integer greater than or equal to `self`.
pub fn Decimal::ceil(self : Decimal) -> Decimal {
  if self.exp >= 0 {
    return self
  }
  let drop = -self.exp.to_int64()
  let dlen = limbs_digit_len(self.limbs).to_int64()
  if dlen <= drop {
    return if self.neg { Decimal::zero() } else { Decimal::one() }
  }
  let k = drop.to_int()
  let q = limbs_div_pow10(self.limbs, k)
  let has_rem = limbs_has_nonzero_low_digits(self.limbs, k)
  if !self.neg && has_rem {
    Decimal::normalize(false, limbs_add_u32(q, 1U), 0)
  } else {
    Decimal::normalize(self.neg, q, 0)
  }
}

///|
/// Rounds to `places` decimal places (default `0`, whole number), half away
/// from zero (matching OPA `round`). Negative `places` rounds to tens,
/// hundreds, and higher powers of ten. Total for all 32-bit `places`.
///
/// To divide and round to decimal places in one step without double rounding,
/// use `Decimal::div_round`.
pub fn Decimal::round(self : Decimal, places~ : Int32 = 0) -> Decimal {
  if self.is_zero() {
    return self
  }
  let drop = -self.exp.to_int64() - places.to_int64()
  if drop <= 0L {
    return self
  }
  let dlen = limbs_digit_len(self.limbs).to_int64()
  if dlen < drop {
    return Decimal::zero()
  }
  let k = drop.to_int()
  let result_exp = (self.exp.to_int64() + drop).to_int()
  let rounds_away = limbs_digit_at(self.limbs, k - 1) >= 5U
  if dlen == drop {
    return if rounds_away {
      Decimal::normalize(self.neg, [1U], result_exp)
    } else {
      Decimal::zero()
    }
  }
  let q = limbs_div_pow10(self.limbs, k)
  if rounds_away {
    Decimal::normalize(self.neg, limbs_add_u32(q, 1U), result_exp)
  } else {
    Decimal::normalize(self.neg, q, result_exp)
  }
}

///|
/// Truncates this decimal toward zero at `places` decimal places (default `0`,
/// discarding fractional digits). Negative `places` truncates to tens,
/// hundreds, and higher powers of ten. Total for all 32-bit `places`.
pub fn Decimal::trunc(self : Decimal, places~ : Int32 = 0) -> Decimal {
  if self.is_zero() {
    return self
  }
  let drop = -self.exp.to_int64() - places.to_int64()
  if drop <= 0L {
    return self
  }
  let dlen = limbs_digit_len(self.limbs).to_int64()
  if dlen <= drop {
    return Decimal::zero()
  }
  let result_exp = (self.exp.to_int64() + drop).to_int()
  Decimal::normalize(
    self.neg,
    limbs_div_pow10(self.limbs, drop.to_int()),
    result_exp,
  )
}

///|
/// Formats the decimal in plain notation with no exponent (an optional `-`,
/// digits, and an optional fraction, with no trailing fractional zeros).
///
/// Raises `TooManyDigits` when the plain text requires more than `max_digits`
/// digit characters. For powers of ten from `-7` through `20` (where it does
/// not raise), this equals `to_string()`.
pub fn Decimal::to_plain_string(self : Decimal) -> String raise DecimalError {
  if self.is_zero() {
    return "0"
  }
  let dlen = limbs_digit_len(self.limbs).to_int64()
  if self.exp >= 0 {
    let total_digits = dlen + self.exp.to_int64()
    if total_digits > max_digits_i64 {
      raise TooManyDigits(digits=total_digits)
    }
    let cap = total_digits.to_int() + (if self.neg { 1 } else { 0 })
    let buf = StringBuilder(capacity=cap)
    if self.neg {
      buf.write_char('-')
    }
    limbs_write_digits(self.limbs, buf)
    for _ in 0..<self.exp {
      buf.write_char('0')
    }
    return buf.to_string()
  }
  let frac = -self.exp.to_int64()
  if frac < dlen {
    let digits = limbs_to_digit_string(self.limbs)
    let split = (dlen - frac).to_int()
    let cap = dlen.to_int() + 1 + (if self.neg { 1 } else { 0 })
    let buf = StringBuilder(capacity=cap)
    if self.neg {
      buf.write_char('-')
    }
    buf.write_string(digits[:split].to_owned())
    buf.write_char('.')
    buf.write_string(digits[split:].to_owned())
    return buf.to_string()
  }
  let total_digits = 1L + frac
  if total_digits > max_digits_i64 {
    raise TooManyDigits(digits=total_digits)
  }
  let cap = total_digits.to_int() + 1 + (if self.neg { 1 } else { 0 })
  let buf = StringBuilder(capacity=cap)
  if self.neg {
    buf.write_char('-')
  }
  buf.write_string("0.")
  let leading_zeros = (frac - dlen).to_int()
  for _ in 0..<leading_zeros {
    buf.write_char('0')
  }
  limbs_write_digits(self.limbs, buf)
  buf.to_string()
}

///|
/// Formats the decimal as canonical Rego/JSON numeric text.
pub fn Decimal::to_string(self : Decimal) -> String {
  if self.is_zero() {
    return "0"
  }
  let digits = limbs_to_digit_string(self.limbs)
  let dlen = digits.length()
  let buf = StringBuilder()
  if self.neg {
    buf.write_char('-')
  }
  if self.exp >= 0 {
    if self.exp <= 20 {
      buf.write_string(digits)
      for _ in 0..<self.exp {
        buf.write_char('0')
      }
    } else {
      // Scientific notation for very large exponents
      buf.write_string(digits[:1].to_owned())
      if dlen > 1 {
        buf.write_char('.')
        buf.write_string(digits[1:].to_owned())
      }
      buf.write_string("e+\{self.exp + dlen - 1}")
    }
  } else {
    let frac = -self.exp
    if frac < dlen {
      let split = dlen - frac
      buf.write_string(digits[:split].to_owned())
      buf.write_char('.')
      buf.write_string(digits[split:].to_owned())
    } else if frac - dlen <= 6 {
      buf.write_string("0.")
      for _ in 0..<(frac - dlen) {
        buf.write_char('0')
      }
      buf.write_string(digits)
    } else {
      let sci_exp = dlen - 1 - frac
      buf.write_string(digits[:1].to_owned())
      if dlen > 1 {
        buf.write_char('.')
        buf.write_string(digits[1:].to_owned())
      }
      buf.write_string("e\{sci_exp}")
    }
  }
  buf.to_string()
}

///|
pub impl Show for Decimal with fn output(self, logger) {
  logger.write_string(self.to_string())
}

///|
/// Encodes this decimal as a JSON string containing its canonical text
/// (`self.to_string()`), for example `"95.67"`.
pub impl ToJson for Decimal with fn to_json(self) {
  Json::string(self.to_string())
}

///|
pub extend Decimal with ToJson::{to_json}

///|
/// Decodes a `Decimal` from a JSON string using `Decimal::Decimal`.
///
/// Refuses non-string JSON values (including JSON numbers) and any text that
/// the parser refuses (including exponents with magnitude above 32768 and texts
/// with more than `max_digits` digits), raising a `@json.JsonDecodeError` that
/// carries the JSON path.
pub impl @json.FromJson for Decimal with fn from_json(json, context) {
  match json {
    String(text) =>
      Decimal::Decimal(text) catch {
        err => raise context.error("Decimal::from_json: \{err}")
      }
    _ => raise context.error("Decimal::from_json: expected string")
  }
}
