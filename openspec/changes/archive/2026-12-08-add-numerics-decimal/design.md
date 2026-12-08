# Design

## Context

See [proposal.md](proposal.md) for the motivation and the scope.

Observed in the code at the time of this design:

- `Decimal` is in `pkgs/rego/value/decimal.mbt`. It is an opaque struct with a `BigInt` coefficient and a power of ten, always in one canonical form. It imports only `moonbitlang/core/bigint` and `moonbitlang/core/string`. It has `Eq`, `Hash`, `Debug`, `Compare` and `Show`, and no JSON trait.
- `Decimal::round()` rounds to a whole number with a tie away from zero, and its comment names OPA `round`. `Decimal::trunc()` drops the fraction. `Decimal::div` rounds a quotient without an end with the same tie rule. Its comment says 50 significant digits. A scratch copy of the file gave 51 digits for `287 / 3` and for `1 / 3`. OPA v1.23.0 gives `95.666666666666666664` for `287 / 3` (from the adversarial review). The test of Rego thus compares fixed examples with OPA, and not each quotient.
- The power of ten of a `Decimal` is an `Int32`, and no operation checks it. A scratch copy of the file gave two wrong results with no error, on four targets. Sixteen squarings of `1e32768` give a decimal with the text `.1` that compares below `1`. The sum of `1e+1073741824` and `1e-1073741824` is `2e-1073741824`: each of the two powers of ten fits in 32 bits, and their difference does not.
- The parser refuses an exponent of more than 32768. The canonical text of a decimal can have a larger exponent. `1e20000 * 1e20000` writes `1e+40000`. The text `12345e32768`, which the parser accepts, gives a decimal that writes `1.2345e+32772`. The parser refuses the two texts.
- A Rego value writes a number as a bare JSON number (`Value::write_json` in `pkgs/rego/value/codec.mbt`).
- `pkgs/rego/rego.mbt` gives the type again with `pub type Decimal = @value.Decimal`. Other code names it through the value package: the built-ins and the compiler of Rego, `pkgs/server/core/scorecards.mbt`, and three test suites. No code uses `Decimal::round` or `Decimal::trunc` as a function value.
- `moonbitlang/x@0.5.9` has a decimal with a scale of 0 to 28. Its JSON form is a string with the decimal text, with no exponent. Its `round(places)` compares the remainder with half of the divisor, and the `BigInt` remainder of a negative value is negative, so the function drops the digits of a negative value toward zero. The adversarial review ran it: `-2.5` rounds to `-2`.
- `@expect.for_all`, which the law suites use, needs `Arbitrary`, `Shrink` and `Debug` for its input type. `moonbitlang/core/quickcheck` has both traits and an `Arbitrary` for `BigInt`. `tests/rego-laws` has its own `DecimalCase` wrapper with a coefficient in `Int32` and a scale of -4 to 4.
- The publish list starts with `moonrockz/mission-control-contracts`. A script test checks that each module comes after the modules of the list that it imports. It does not see an import of a workspace module that is not in the list: with `moonrockz/numerics` absent from the two copies, the test passes (from the adversarial review). Today each workspace module that a module of the list imports is in the list.
- `moon test <folder>` runs the tests of the package in that folder, and not the tests of the packages below it.
- `Int` and `Int32` are one type in the pinned toolchain. The file writes `Int32`.
- The targets have different limits for a large integer and a long text (from the adversarial review of round 2, Node 24.14.1). On `js`, `1n << 1610612736n` gives `RangeError: Maximum BigInt size exceeded`, so a `BigInt` holds about 323 million decimal digits at most, and a string holds at most 536870888 characters. `native` and the two Wasm targets fail at different sizes, or only when memory is used up.
- Some functions make an integer that is much larger than their operands and their result. `1e+536870912 + 1` needs a coefficient of 536870913 digits. `to_int`, `to_int64` and `rem` make the full integer before they check its range. `div` scales its dividend by a power of ten. `Compare` adds the number of digits and the power of ten in 32 bits.

The worked example in this design: a document has three scored parts with the scores `99.5`, `100` and `87.5`. The scorer adds them, divides the sum by `3` with a rounding to two places, gives the mean to a gate policy as a Rego number, and sends it to the web UI as JSON.

## Goals / Non-Goals

**Goals:**

- A library gets the exact decimal with no dependency on the policy engine.
- Rego and the scores use one decimal type, so a value goes from one to the other with no conversion.
- No result of Rego changes, except that an operation above the digit limit of LIMIT-1 raises an error in place of a value.
- Each requirement is true for the code: where the code has a limit, the requirement states it.

**Non-Goals:**

- The proposal lists the scope. This design adds one limit: the module does not try to be a general numeric library. It gets what Rego has today and what the scores need.

## Decisions

### MOD-1. One new module with one package and no outside dependency

`moonrockz/numerics` is at `pkgs/numerics`. Its root package has `Decimal` and `DecimalError`, so a caller writes `@numerics.Decimal`. It imports only packages of the MoonBit core library: `bigint`, `string`, `json` and `quickcheck`. `decimal.mbt` moves as it is, with its doc comments.

The name `numerics` leaves room for a second number type. A sub-package for `Decimal` now would only make the path longer.

Alternative: the scores depend on `moonrockz/rego` for the type. The shared contracts and the web UI would then get a policy engine that they do not use.

Alternative: `moonbitlang/x/decimal`. Its scale stops at 28, its rounding drops the digits of a negative value toward zero, and Rego would still have its own decimal. The decimal of Rego has no limit on its digits, a test compares its results with OPA v1.23.0, and the repository owns it.

#### Module dependencies after the change

```mermaid
flowchart LR
  numerics["moonrockz/numerics"] --> rego["moonrockz/rego"]
  rego --> okf["moonrockz/okf"]
  rego --> server["moonrockz/mission-control-server"]
  rego --> cli["moonrockz/mission-control-cli"]
  numerics -. "score-resources-from-facts" .-> contracts["moonrockz/mission-control-contracts"]
  numerics -. "score-resources-from-facts" .-> okf
```

The solid arrows are the imports of this change. The two dotted arrows come with the change `score-resources-from-facts`.

### MOD-2. Rego gives the two type names again with a re-export

`pkgs/rego/value` has `pub using @numerics {type Decimal, type DecimalError}`. `pkgs/rego/rego.mbt` keeps its alias as it is.

Scratch tests on moon `0.1.20261126` showed what each form keeps. The `pub using` form was also built and run in a scratch workspace of three modules, on four targets. The adversarial review repeated the test with the same result.

| Use through the value package | `pub using` | `pub type` alias |
| --- | --- | --- |
| The type in a signature, and a method such as `@value.Decimal::from_int(1)` | Works | Works |
| The constructor call `@value.Decimal("0.5")` | Works | Does not build |
| `@value.DecimalError::DivisionByZero` in a pattern | Works | Not tested |
| `@value.DivisionByZero` in a pattern | Does not build | Does not build |

In that workspace, a third module that imports only the Rego packages built with no import of the new module. The repository has 46 constructor calls through the value package in Rego and in the tests, so `pub using` is the form. `using` cannot give an error constructor again, because it reads a name with a capital as a type.

The three lines that match `@value.DivisionByZero`, `@value.NonIntegerModulo` and `@value.InvalidDecimal` are in `pkgs/rego/value/value_test.mbt`. They get the type name. For code outside this repository this is one of the two breaking parts of the change. RND-2 has the other.

Alternative: remove the names from the value package, and each caller imports `moonrockz/numerics`. That changes about 50 call sites and each consumer, for no gain.

### MOD-3. The publish list starts with the new module, and a test finds a missing entry

`moonrockz/numerics` is the first entry of `publish_list` in `scripts/publish.mbtx` and `scripts/release.mbtx`, before `moonrockz/mission-control-contracts`. It imports no module, and the contracts import it in the change `score-resources-from-facts`. The list then needs no second move. The module has the root version, as each workspace module has.

The tests of the publish script get a second check: each member of `moon.work` that a module of the list imports is in the list, before that module. The check that exists compares only the entries of the list, so a release with no entry for the new module would publish a `moonrockz/rego` that has a dependency that is not published. The new check reads the name of each member from its `moon.mod`. A fixture with a missing entry and a fixture with a late entry show that it fails.

The `pull_request` paths of the Release workflow (`.github/workflows/release.yml`) have `pkgs/rego/**` and no path of the new module. The first pull request changes the publish scripts, so the dry run starts. A later pull request that changes only the decimal would skip it. The paths get `pkgs/numerics/**`.

### API-1. The functions that are new or that change

```moonbit
pub fn Decimal::round(self : Decimal, places? : Int = 0) -> Decimal
pub fn Decimal::trunc(self : Decimal, places? : Int = 0) -> Decimal
pub fn Decimal::div_round(self : Decimal, other : Decimal, places~ : Int) -> Decimal raise DecimalError
pub fn Decimal::to_plain_string(self : Decimal) -> String raise DecimalError
pub fn Decimal::add(self : Decimal, other : Decimal) -> Decimal raise DecimalError
pub fn Decimal::sub(self : Decimal, other : Decimal) -> Decimal raise DecimalError
pub fn Decimal::mul(self : Decimal, other : Decimal) -> Decimal raise DecimalError
pub fn Decimal::to_bigint(self : Decimal) -> @bigint.BigInt? raise DecimalError
pub fn Decimal::from_bigint(n : @bigint.BigInt) -> Decimal raise DecimalError
pub let max_digits : Int = 10000000
```

`DecimalError` gets the case `TooManyDigits(digits~ : Int64)` (LIMIT-1). `Decimal` also gets `ToJson`, `@json.FromJson`, `@quickcheck.Arbitrary` and `@quickcheck.Shrink`. Each other function keeps its name and its signature, and its results below the digit limit. `Decimal::Decimal`, `div` and `rem` already raise `DecimalError`, and they can now also raise `TooManyDigits`.

### LIMIT-1. One limit on the digits of an integer, the same on each target

Owner decision of 2026-12-07 (third batch): one limit on the size of an intermediate integer applies, the same on each target. Above it, an operation raises a typed `DecimalError`. Each result is exact, or a typed error.

Owner decision 20 of 2026-12-08 (fourth batch): the inputs of an operation are at most `max_digits`, so an intermediate integer has a known upper limit. The operation makes that intermediate, then checks the result. `from_bigint` raises the error. The Rego integer built-ins check their inputs first. The VM gets its own error case in both modes. The YAML reader does not fall back to a `Double`.

The limit is `max_digits`, 10000000 decimal digits. Each coefficient of a decimal has at most `max_digits` digits, because each function that makes a decimal checks the coefficient of its result, and `from_bigint` checks its input. With inputs of at most `max_digits` digits, the module makes no integer of more than `2 * max_digits + 2` digits. The test and the error are the same on `wasm`, `wasm-gc`, `js` and `native`, so a result never depends on the target.

A function decides in one of two ways, and each way is exact:

- From the lengths alone, when the lengths show that the result is above the limit. The sum of `1e+536870912` and `1` has the coefficient `10^536870912 + 1`, so it has at least 536870913 digits, and the function raises before it makes a power of ten. The same test protects each scale by a power of ten that comes from a power of ten or from `places`: the scaled operand of `add` and `sub`, the dividend of `div` and `div_round`, the whole number of `to_bigint` and `rem`, and the digit characters of `to_plain_string`. The error holds that lower bound.
- From the value, in each other case. The function makes the intermediate, which has at most `2 * max_digits + 2` digits, and then counts the digits of the coefficient of the result. Lengths alone cannot decide `2 * (10^9999999 + 1)`, which has 10000000 digits, and `2 * (10^10000000 - 1)`, which has 10000001 (from the adversarial review of round 3). The error holds the exact number.

What changes in each function:

- `add`, `sub` and `mul` raise `TooManyDigits`. Their signatures change.
- `from_bigint` raises `TooManyDigits` for an input of more than `max_digits` digits, before the normalization. `10^10000000` has 10000001 digits and is refused, although its decimal would be `1e+10000000`. Its signature changes.
- `to_bigint` raises `TooManyDigits` for a whole number of more digits. Its signature changes.
- `to_int` and `to_int64` give no value from the number of digits and the power of ten when these show that the value is out of range. When the number of digits is equal to that of the bound, they compare the values: `2147483647` gives a 32-bit integer, and `2147483648` gives none. Their signatures do not change, and they raise no error.
- `rem` checks the zero divisor, then a fraction, then the digits.
- `round`, `trunc`, `floor` and `ceil` (with and without places) may make `10^n` for a coefficient of `n` digits, which has `n + 1` digits and is inside the bound. Their results have no more digits than the operand plus one, and the result is checked. A point followed by 10000000 digits `9` rounds to `1`, with no error.
- `div_round` checks each scaled operand, the dividend and also the divisor, which grows for a negative number of places. It compares the remainder with the divisor minus the remainder for a tie, so it does not double the remainder.
- `Compare` makes no integer with more digits than its operands. It computes the number of digits plus the power of ten in 64 bits, so a large coefficient cannot wrap the sum.
- `neg`, `abs` and `to_string` make no new digits. `to_string` writes a coefficient of 10000000 digits with power `1` as 10000001 characters: the canonical text has no limit, and the plain notation of the same decimal raises.

The policy engine of Rego (see the `rego/engine` delta):

- Each Rego built-in that computes a whole number checks its inputs before the computation. `bits.lsh` refuses a shift whose result has more than `max_digits` digits before it shifts. `bits.and`, `bits.or`, `bits.xor`, `bits.negate`, `bits.rsh`, `numbers.range` and `numbers.range_step` make a result of at most one digit more than their inputs, and `from_bigint` checks it.
- A built-in that gets `TooManyDigits` raises a new built-in failure that keeps the cause, and not the message `divide by zero`. The VM maps it to the new evaluation error `EvalError::DecimalLimit(name~ : String, digits~ : Int64)`, in the default mode and in the strict mode. In the default mode, each other built-in failure still gives an undefined result, as OPA does: `1 / 0` stays undefined.
- The YAML reader of a Rego value (`Value::from_yaml`) and the JSON reader raise `ValueError::InvalidNumber` with the cause `TooManyDigits`, and do not read the number as a `Double`. Today the YAML reader catches each parser error and reads the `Double`, so a real of 10000001 digits would become `0.5` (from the adversarial review of round 3).

The limit is not the exponent fault of RANGE-1. A product of two compact decimals, such as `1e+536870912` times `1e-536870912`, makes no large integer and gives `1`. The sum `1e+536870912 + 1` needs 536870913 digits and raises.

This is a third breaking item for a caller of `moonrockz/rego`: `add`, `sub`, `mul`, `to_bigint` and `from_bigint` now raise `DecimalError`, and a policy can fail with `EvalError::DecimalLimit`. A caller handles the error, or adds `raise` to its own signature.

Alternative: a limit for each target, at the size where that target fails. A result then depends on the target, and `js` fails with a `RangeError` that is not typed.

Alternative: no limit, and a note in the requirements. A request for an integer that is too large then stops the process on `js`, and can use up the memory of a host on the other targets.

### RANGE-1. The requirements state the range of the power of ten, and the fault stays

The power of ten is an `Int32`, and the arithmetic adds and subtracts two of them with no check (see Context). The owner decided that this campaign does not correct the fault. The issue `moonbase-4of` tracks the correction: a power of ten with no limit, or a typed error at each operation that leaves the range.

Owner decision of 2026-12-07: the range of exact arithmetic is a power of ten with a magnitude of at most `1000000000`. This replaces the words "fits in an `Int32`" of the earlier decision of the same day.

The requirements are true in this range: each power of ten, of the operands and of the result, has a magnitude of at most `1000000000`. In the range, each result is exact, or the digit-limit error of LIMIT-1. The sum and the difference of two such powers fit in 32 bits. The margin of more than 147 million is for the digits that a canonical form or a division moves.

The range is not "each power of ten that fits in 32 bits". The sum of `1e+1073741824` and `1e-1073741824` is wrong, and each of the three powers of ten fits. Inside the range, fourteen squarings of `1e32768` give `1e+536870912`, each square is greater than the square before it, and the product with the fourteenth square of `1e-32768` is `1`.

No score comes near the limit. The parser gives a power of ten of at most 32768 plus the number of digits of the text, so a decimal leaves the range only after about fifteen multiplications of extreme values.

Known fault, which is not a test of this change: sixteen squarings of `1e32768` have the exact power of ten `2147483648`. The stored value wraps. The text of the result is `.1`, and the result compares below `1`. The doc comment of the type states the range and names the issue.

Alternative: correct the fault with the move. The move must change no result of Rego. A correction changes the type of the power of ten, or adds an error to functions that raise none today.

### RND-1. One rounding mode: a tie goes away from zero

`round` and `div_round` use the tie rule that `round()` and `div` already have. The module then has one rule, and `round` with zero places is the function that the Rego built-in `round` calls today. It agrees with OPA v1.23.0 on the tie rule and on the examples that the test of Rego checks, and not on each decimal: for `0.499999999999999999999999999999999999`, OPA gives `1` and the decimal gives `0` (from the adversarial review of round 2). This change keeps the arithmetic of the decimal as it is. `-2.345` rounds to `-2.35`, and `1` divided by `8` with two places is `0.13`.

Alternative: a tie to the even digit, which removes a bias in sums of rounded values. A score is rounded one time at the end, the built-in of Rego must keep its rule, and two rules in one small type are a source of errors.

Alternative: a context with a precision and a mode, as `moonbitstack/moonnum` has. No caller needs it.

### RND-2. The two functions get an optional number of places

`round` and `trunc` get the optional argument `places`, with the default `0`. `d.round()` stays valid and gives the same result. A caller rounds a decimal that is exact: `97.125` with `places=2` is `97.13`. A view that must not show a score higher than it is writes `score.trunc(places=1)`. A caller that divides uses `div_round` (DIV-1), and not `div` and then `round`.

The functions are total. `places` is a 32-bit integer, and each value is valid. A negative number rounds to tens or hundreds: `1250` with `-2` gives `1300`. The number of digits to drop is `-exponent - places`. The function computes it in 64 bits, returns the decimal when the number is zero or less, and returns zero when it is more than the number of digits of the coefficient. It thus never makes a power of ten that is larger than the coefficient. A scratch copy of the type with this rule gave the results that the scenarios of the spec name.

The optional argument is a breaking change for one use. `Decimal::round` and `Decimal::trunc` are no longer valid as function values, such as `values.map(Decimal::round)`: the compiler gives error 4117, `Function with labelled arguments can only be applied directly` (from the adversarial review). The replacements are `d => d.round()` and `d => d.trunc()`. The repository has only calls.

Alternative: new functions with the names `round(places)` and `truncate(places)` of `moonbitlang/x`. MoonBit has no overloads, so `round` needs a second name, and `trunc` and `truncate` would be two names for one operation. This alternative has no breaking change for a function value. The correction that the owner approved on 2026-12-07 keeps the optional argument and adds the two replacements to the note in the release.

Alternative: refuse a negative number of places with an error. That adds an error case and a type for no caller.

### DIV-1. A division with places rounds the exact quotient one time

The scorer has the sum `287` and divides it by `3`: `sum.div_round(count, places=2)` gives `95.67`.

`div` gives at least 50 significant digits. A rounding of that result is a second rounding, and it can go the wrong way. Thirty scores of `90` and one of `89.845 - 1e-60` have the sum `2789.845 - 1e-60`. The exact mean is below `89.995`, so its value with two places is `89.99`. `div` gives exactly `89.995`, and a rounding of that gives `90`. In the change `score-resources-from-facts`, the two values are in different grade bands. A scratch copy of the type with both functions gave `89.99` and `90` on four targets.

`div_round` first uses the exact quotient when it has a finite number of digits: the test of `div` for a divisor with only the factors 2 and 5 left after a reduction. When that quotient has at most `places` decimal places, it is the result, and the function makes no power of ten for `places`: `1` divided by `4` with 2147483647 places is `0.25`. When it has more places, the function rounds it one time with `round`. For each other quotient, `div_round` makes two whole numbers from the two coefficients, the two powers of ten and `places`. It divides them with a remainder, and adds one to the magnitude of the quotient when the remainder is not less than the divisor minus the remainder. It checks each scaled operand against the bound of LIMIT-1 before it makes it: the dividend for a positive shift, and the divisor for a negative shift. It does not call `div`. It raises `DivisionByZero` for a zero divisor, as `div` does. `div` does not change, so no result of Rego changes.

`places` has a label and no default, so each call says how many places it wants. A negative number is valid: `12345` divided by `1` with `-2` gives `12300`. The function computes the shift of the dividend in 64 bits, and returns zero with no large power when the quotient is below half of a unit. For a quotient without an end, the dividend gets about `places` more digits: `1` divided by `3` with 10000000 places raises `TooManyDigits` (LIMIT-1). The scorer gives `2`. The laws of `div_round` take `places` from -30 through 30.

A rounded mean can be outside the interval of its exact entries, by at most half of a unit of the last place: one entry of `97.045` has the mean `97.05`. The rounding is monotonic. The mean with places is thus from the least entry, rounded, through the greatest entry, rounded. `tests/numerics-laws` has this law, and a law of a consumer must compare with the rounded entries.

Alternative: `div` with more digits. Each fixed number of digits has an input that rounds two times.

Alternative: an exact quotient as a fraction. That is a second number type, which is out of scope.

### TEXT-1. A second text form: plain notation

`Decimal::to_plain_string` writes a decimal with no exponent: an optional minus sign, digits, and a fraction when the decimal has one. As the canonical text, it has no zero without a value. `1e-8` is `0.00000001`, and `1e21` is `1000000000000000000000`. The parser reads each plain notation back to an equal decimal, because its limit applies only to an exponent.

For a power of ten from -7 through 20, the plain notation and the canonical text are one text. A points value of the change `score-resources-from-facts` (0 through 100, at most 6 decimal places) is in this interval.

A decimal keeps no spelling. `0.50` and `0.5` are one decimal, and each text form gives `0.5`. A consumer law about text thus compares the decimals, and not the texts.

The length of the plain notation grows with the magnitude of the power of ten. Above `max_digits` digit characters, `to_plain_string` raises `TooManyDigits` (LIMIT-1), so its signature has `raise DecimalError`. The plain notation of `1e+536870912` needs 536870913 characters, which is more than a string on `js` can hold. A caller with a decimal of unknown origin uses the canonical text, which is short for each decimal and does not raise. A points value of `score-resources-from-facts` has at most 9 digit characters, so its plain notation never raises.

The name follows `toPlainString` of the Java `BigDecimal`. `to_string` and `Show` do not change, because Rego writes its numbers with the canonical text.

Alternative: `to_string` gives the plain notation. The text of each Rego number with a large or a small magnitude would change.

### JSON-1. The JSON form is a string with the canonical text

The scorer sends the mean to the web UI. `Decimal` writes `"95.67"`, a JSON string with the text of `to_string`. The reader takes a JSON string and gives the text to the parser of the type, so it also accepts `"95.670"` and each plain notation, and gives the same decimal.

The reader refuses a JSON number. A `Json` value keeps a number as a `Double` with an optional text, so a number that code builds has no exact value, and two forms for one value make two code paths.

For a power of ten from -7 through 20, the JSON string is the plain notation (TEXT-1), which is the form of `moonbitlang/x`. Outside this interval the string can have an exponent, and `moonbitlang/x` writes none. The guarantee is in one direction only: `12e-8` has the power of ten `-8`, and its string is `"0.00000012"`.

Owner decision of 2026-12-07: the JSON writer keeps the canonical text only. A decimal such as `1e-32769` does not read back from its JSON, and this is accepted.

The reader refuses an exponent of more than 32768, as the parser does, also in text that the module wrote. The text `0.`, then 32768 zeros, then `1` is valid for the parser. The writer gives `"1e-32769"` for its decimal, and the reader refuses that string. For a decimal with no limit, this is correct. A reader of text with an exponent needs a limit: the eleven characters `1e999999999` name a number with a thousand million digits, and its sum with `1` must hold each of them. The reader fails with an error, and it never gives a different value. A caller that needs each of its values to read back sets a limit on its own values. The change `score-resources-from-facts` does this: a points value has at most 6 decimal places, so each score is in the interval of TEXT-1.

Alternative: the writer gives the plain notation of each decimal. Each decimal then reads back. But the JSON trait cannot fail, and a decimal with a large power of ten makes a string of that length.

Alternative: the writer gives the plain notation only when the reader refuses the canonical text. The type then has two forms on the wire, and the long string stays possible.

The JSON of a Rego value does not change. The gate policy gets the mean as `Number(mean)`, and Rego writes `95.67` as a number, as OPA does. The requirement in the `rego/engine` delta keeps the two forms apart. Its promise of a valid JSON number applies to a number in the range of RANGE-1: after the known fault, sixteen squarings of `1e32768` in a `Number` write `.1`, which the JSON reader of Rego refuses.

### JSON-2. The type has the JSON traits itself

`CODING_STANDARDS.md` keeps `ToJson` and `FromJson` away from core business types, where the wire form and the invariants differ. `Decimal` is a number, as `Int` is. It has one text form on the wire, and the reader makes the canonical form again. A wire type in the contracts still names the field and its meaning, and a domain type such as `Points` in the change `score-resources-from-facts` gets no JSON trait. The owner of the repository decided this.

Alternative: a `WireDecimal` in the contracts. Each module that sends a decimal would then write the same two functions.

### GEN-1. The generator and the shrinker are in the module

`pkgs/numerics` implements `@quickcheck.Arbitrary` and `@quickcheck.Shrink` for `Decimal`. A trait implementation must be in the package of the type or of the trait, and `@expect.for_all` needs both traits. A law of the scorer can then take a `Decimal` as its input.

The generator takes a `BigInt` coefficient from the core generator and an exponent from -30 to 30. The limit keeps the powers of ten in a sum small and keeps each text inside the limit of the parser. The shrinker gives decimals with a smaller coefficient and an exponent nearer to zero. Both make their values with the functions of the type, so each value is canonical.

`DecimalCase` in `tests/rego-laws` stays. It tests the type through the re-export of MOD-2.

### TEST-1. The tests go with the code, and Rego keeps its comparison with OPA

- `pkgs/numerics` has the unit tests of the type: text, plain notation, arithmetic, the two divisions, order, rounding to places, the JSON form, and the two scenarios of the range.
- `tests/numerics-laws/` has the property laws: the algebra of the arithmetic; the round trip of the canonical text, of the plain notation and of JSON; the laws of `round`, `trunc` and `div_round`, with the monotonic rounding of DIV-1; and the validity of the generator and the shrinker.
- `pkgs/rego/value/value_test.mbt` keeps the test that compares the decimal with OPA v1.23.0, because the comparison is a promise of Rego. Three of its lines change (MOD-2).
- The example of a decimal in a Rego number is in `pkgs/rego/README.mbt.md` and in `tests/rego-acceptance/`. `moonrockz/numerics` cannot have it, because the module must not import `moonrockz/rego`.
- The case with sixteen squarings is not a test (RANGE-1).
- No acceptance suite for the module. Its only behavior that a user sees is the error `DecimalLimit` of a policy, which `tests/rego-acceptance/` tests; the scenarios of the module are unit tests and laws.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Code outside this repository matches an error constructor through the value package | The proposal marks the change as breaking, and the commit has a `BREAKING CHANGE:` footer with the new spelling. |
| Code outside this repository gives `Decimal::round` or `Decimal::trunc` as a function value, and gets compiler error 4117 | The same footer has the replacements `d => d.round()` and `d => d.trunc()`. The repository has only calls. |
| The re-export was tested in scratch workspaces and not in this repository | The first code task makes the move and builds each dependent module on four targets before a new function is added. |
| A decimal outside the range of RANGE-1 gives a wrong result with no error | Not corrected in this change (`moonbase-4of`). The requirements and the doc comment state the range. The code of Rego has the same fault today, so the move adds no fault. A score is between 0 and 100. |
| A decimal whose canonical text has an exponent of more than 32768 does not read back from that text or from its JSON | The reader fails with an error and gives no wrong value. The plain notation of the decimal reads back. A points value has at most 6 decimal places. The limit is not new. |
| A caller divides with `div` and then rounds, and gets a result that was rounded two times | `div_round` exists, and the doc comments of `div` and `round` name it. The change `score-resources-from-facts` uses it for each mean. The case with thirty-one scores is a unit test. |
| `div_round` with a large number of places, or `to_plain_string` for a large power of ten, needs much memory | LIMIT-1: above 10000000 digits each operation raises `TooManyDigits`, the same on each target. An exact quotient that has fewer places than the caller asked for makes no large integer. |
| A caller of `add`, `sub`, `mul`, `to_bigint` or `from_bigint` does not build after the change, because the functions now raise | The breaking change note names the five functions. The callers in this repository handle the error in the task of the limit. |
| A Rego policy that used an integer of more than 10000000 digits now gets the evaluation error `DecimalLimit`, also in the default mode | The value is about 150 times the largest sum of two parsed numbers of short text. No policy or fixture of this repository comes near it. The breaking change note names the error. |
| The canonical text with an exponent is not text that `moonbitlang/x` reads | No code in this repository gives a decimal to `moonbitlang/x`. Conversion functions are out of scope. |
| On macOS, the native check of the full workspace stops at a TLS warning of `tests/cli-downloads/servers_test.mbt` that the base commit also gives (from the adversarial review) | The task of the move compares the result with the base commit and records it as a fault of the base. |

## Migration Plan

1. Add the module, add it to `moon.work`, and move the file. Rego gets the dependency and the re-export. Each dependent module builds with no source change, except the three test lines.
2. Add the module to the other workspace file, the publish list and the documents, with the new check of the publish list.
3. Add the digit limit, with the changes to the callers in Rego. Then add the rounding to places, the division with places, the plain notation, the JSON traits, the generator and the laws.

No file format and no command changes, so a rollback is a revert of the commits.

## Open Questions

- Does a published consumer of `moonrockz/rego` match an error constructor through the value package, or give `round` or `trunc` as a function value? The answer changes only the text of the release note.
- Does `tests/rego-laws` later use the generator of the module in place of `DecimalCase`? Both give valid decimals.
