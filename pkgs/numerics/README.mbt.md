# moonrockz/numerics

Exact arbitrary-precision decimal arithmetic for Mission Control. The module has no dependency outside the MoonBit core library, does no I/O, and builds and tests on `wasm`, `wasm-gc`, `js` and `native`.

`Decimal` stores each value in one canonical form, with a coefficient of at most `max_digits` (`10000000`) decimal digits. Operations whose result or scaled operand exceeds `max_digits` raise `DecimalError::TooManyDigits`.

## Sum, rounded mean and JSON

Add exact decimals, divide with `div_round` to round the exact quotient one time with ties away from zero, and write or read the canonical JSON string form:

```mbt check
///|
test "sum three scores, compute the rounded mean, and round-trip JSON" {
  let a = @numerics.Decimal("99.5")
  let b = @numerics.Decimal("100")
  let c = @numerics.Decimal("87.5")
  let sum = a.add(b).add(c)
  assert_eq(sum.to_string(), "287")

  let mean = sum.div_round(@numerics.Decimal::from_int(3), places=2)
  assert_eq(mean.to_string(), "95.67")

  let encoded = mean.to_json()
  assert_eq(encoded, Json::string("95.67"))
  let decoded : @numerics.Decimal = @json.from_json(encoded)
  assert_eq(decoded, mean)
}
```

## Plain notation and canonical text

`to_string` writes scientific notation when the power of ten is outside the canonical plain window (`-7` through `20`). `to_plain_string` writes plain decimal digits with no exponent, and raises `DecimalError::TooManyDigits` when the output needs more than `max_digits` digit characters.

```mbt check
///|
test "compare plain notation and canonical text of 1e-8" {
  let small = @numerics.Decimal("1e-8")
  assert_eq(small.to_plain_string(), "0.00000001")
  assert_eq(small.to_string(), "1e-8")
  assert_eq(@numerics.Decimal(small.to_plain_string()), small)
}
```

## Rounding and truncation

`round` and `trunc` take an optional `places` argument with default `0`. Negative places round or truncate to tens, hundreds, and larger powers of ten.

```mbt check
///|
test "round and truncate decimals to places" {
  assert_eq(@numerics.Decimal("97.125").round(places=2).to_string(), "97.13")
  assert_eq(@numerics.Decimal("-2.345").round(places=2).to_string(), "-2.35")
  assert_eq(@numerics.Decimal("97.19").trunc(places=1).to_string(), "97.1")
  assert_eq(@numerics.Decimal("1250").round(places=-2).to_string(), "1300")
}
```

For an example that puts a `@numerics.Decimal` directly into a Rego `Number`, see [`pkgs/rego/README.mbt.md`](../rego/README.mbt.md).
