///|
fn make_generated_decimal(coeff : @bigint.BigInt, exp : Int32) -> Decimal {
  let base = Decimal::from_bigint(coeff) catch { _ => Decimal::zero() }
  let factor = Decimal("1e\{exp}") catch { _ => Decimal::one() }
  base.mul(factor) catch {
    _ => base
  }
}

///|
/// Generates canonical `Decimal` values with a `BigInt` coefficient from the
/// core generator and an exponent in `-30..=30`, so every generated decimal
/// reads back from its canonical text and keeps sums small.
pub impl @quickcheck.Arbitrary for Decimal with fn arbitrary(size, state) {
  let coeff : @bigint.BigInt = @quickcheck.Arbitrary::arbitrary(size, state)
  let raw_exp : Int32 = @quickcheck.Arbitrary::arbitrary(size, state)
  let exp = raw_exp % 31
  make_generated_decimal(coeff, exp)
}

///|
/// Shrinks a `Decimal` toward zero by shrinking its coefficient and moving its
/// exponent (clamped to `-30..=30`) toward zero. Every shrunk value is built
/// through the canonical operations of `Decimal`.
pub impl @shrink.Shrink for Decimal with fn shrink(self) {
  if self.is_zero() {
    return Iter::empty()
  }
  let mag = limbs_to_bigint(self.limbs)
  let coeff = if self.neg { -mag } else { mag }
  let clamped_exp = if self.exp > 30 {
    30
  } else if self.exp < -30 {
    -30
  } else {
    self.exp
  }
  let shrunk_coeffs = @shrink.Shrink::shrink(coeff)
    .map(c => make_generated_decimal(c, clamped_exp))
    .filter(d => d != self)
  let shrunk_exps = @shrink.Shrink::shrink(clamped_exp)
    .map(e => make_generated_decimal(coeff, e))
    .filter(d => d != self)
  shrunk_coeffs.concat(shrunk_exps)
}
