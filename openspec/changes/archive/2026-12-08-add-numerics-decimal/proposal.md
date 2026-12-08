# Proposal

## Why

A score in Mission Control is a whole number, and the points of a finding are whole numbers. A rule that costs half a point is not possible, and the mean of the scores of the parts of a document loses its fraction in an integer division.

The repository already has an exact decimal number. It is in the Rego library (`pkgs/rego/value/decimal.mbt`), where it is the number of a Rego value, and a test of Rego compares fixed results with OPA v1.23.0. Code that needs an exact number but no policy engine must today depend on `moonrockz/rego` to get it. The shared contracts must not do that.

Example: a document has three scored parts with the scores `99.5`, `100` and `87.5`. The mean is `287 / 3`, which is `95.666...`. The scorecard needs `95.67`, the gate policy needs the same number as a Rego value, and the web UI needs it from JSON with no loss. One decimal type must do the three.

This change is the first of the campaign for the resource read model and scoring (epic `moonbase-1g5`). It has one behavior that a user sees: a Rego policy that needs an integer of more than 10000000 digits fails with the new evaluation error `DecimalLimit`, in place of a value. The change `score-resources-from-facts` uses it.

## What Changes

- A new library module, `moonrockz/numerics` (`pkgs/numerics`), has the exact `Decimal` and its error type. The code moves from `pkgs/rego/value/decimal.mbt` with no change to its results.
- `moonrockz/rego` depends on the new module. Its package `value` gives the same two type names again, so `@value.Decimal` and `@value.DecimalError` stay valid.
- `Decimal` gets a JSON form: a JSON string that holds its canonical text, for example `"95.67"`. A Rego value keeps its JSON number, for example `95.67`.
- `Decimal` can be rounded and truncated to a number of decimal places. A tie rounds away from zero, as the current rounding to a whole number does.
- `Decimal` gets a division with a rounding to a number of decimal places, `div_round`. It rounds the exact quotient one time. The current `div` gives at least 50 significant digits and does not change, so a `div` and then a rounding can round two times: thirty scores of `90` and one of `89.845 - 1e-60` have a mean that rounds to `89.99`, and the two steps give `90`.
- `Decimal` gets a plain notation with no exponent, `to_plain_string`, next to its canonical text. It raises the digit-limit error for a text of more than 10000000 digits. The canonical text of `1e-8` is `1e-8`, and its plain notation is `0.00000001`.
- The requirements state the range in which the results are correct: each power of ten has a magnitude of at most 1000000000. Outside this range the current code can give a wrong result with no error. This change does not correct that fault. The issue `moonbase-4of` tracks the correction.
- One limit, `max_digits`, of 10000000 decimal digits applies to each integer that an operation makes, the same on each target. Above it, the operation raises the new error `TooManyDigits` and makes no integer, so each result is exact or a typed error. Without the limit, `1e+536870912 + 1` needs a coefficient that a `BigInt` on `js` cannot hold, and the process stops with an error that is not typed.
- The module gives a generator and a shrinker of decimals, so a law suite can take a decimal as its input.
- A new law suite, `tests/numerics-laws/`, has the laws of the type.
- The tests of the publish script fail when a module of the publish list imports a workspace module that the list does not have. Today they pass when `moonrockz/numerics` is absent from the two copies of the list.
- **BREAKING**: a constructor of `DecimalError` that is written with the package name of Rego, such as `@value.DivisionByZero`, is no longer valid. Write `@value.DecimalError::DivisionByZero`, or import `moonrockz/numerics`. The repository has three such lines, all in one test file.
- **BREAKING**: `Decimal::round` and `Decimal::trunc` are no longer valid as function values, such as the argument of `map`, because each gets an optional argument (compiler error 4117). Write `d => d.round()` and `d => d.trunc()`. The repository has no such use.
- **BREAKING**: `Decimal::add`, `Decimal::sub`, `Decimal::mul`, `Decimal::to_bigint` and `Decimal::from_bigint` now raise `DecimalError` (the digit limit). A caller handles the error or adds `raise` to its signature. The callers in Rego change in this change. A Rego policy that needs an integer of more than 10000000 digits fails with the new evaluation error `DecimalLimit` in the default mode and in the strict mode, and not with an undefined result.

Out of scope:

- `Points`, scores, grades, the rubric and the wire types of a scorecard. They are in the change `score-resources-from-facts`.
- The dependency of `moonrockz/mission-control-contracts` on `moonrockz/numerics`. It comes with the first wire type that needs it.
- A different number type, such as a fraction, a fixed-point number or a big float.
- A decimal context with a precision and a choice of rounding modes. The module has one rounding mode.
- A change to the numbers of Rego below the digit limit: their arithmetic, their text and the JSON of a Rego value stay as they are.
- The correction of the exponent fault (issue `moonbase-4of`): an exponent with no limit, or a typed error at each operation that leaves the range.
- A change to the limit of the parser, which refuses an exponent of more than 32768. The JSON reader has the same limit.
- A limit on the number of decimal places of a points value. It is in the change `score-resources-from-facts`.
- Conversion functions to and from the decimal of `moonbitlang/x` or of `moonrockz/ion`.
- The removal of the `DecimalCase` generator in `tests/rego-laws`. It stays, and it tests the type through the Rego package.

## Capabilities

### New Capabilities

- `numerics/decimal`: The exact decimal number: its canonical form, the range of its power of ten, its canonical text and its plain notation, its arithmetic, its division with a rounding to decimal places, its order, its rounding to decimal places, its JSON form, and its generator for property tests.

### Modified Capabilities

- `rego/engine`: Three new requirements. A Rego number is the decimal of `moonrockz/numerics`, and a Rego value keeps its JSON number. The digit limit gives the evaluation error `DecimalLimit` in each mode. The integer built-ins check their inputs, and the JSON and YAML readers do not read a number above the limit as a `Double`.
- `tooling/release`: A new requirement. The publish list has each workspace module that a module of the list imports, before that module.

## Tracking

- Bead `moonbase-1g5.1` tracks the planning artifacts of this change. Its epic is `moonbase-1g5`.
- The task groups get their own issues when the tasks are approved.

## Impact

- New published module: `moonrockz/numerics` (`pkgs/numerics`), pure, on four targets, with no dependency outside the MoonBit core library. Add it to `moon.work`, to `apps/desktop-host/moon.work`, and as the first entry of the publish list in `scripts/publish.mbtx` and `scripts/release.mbtx`. Add it to `README.md`, `docs/guides/product-layout.md` and `docs/guides/release-process.md`.
- `moonrockz/rego`: a new dependency on `moonrockz/numerics`. `pkgs/rego/value/decimal.mbt` goes away, and the package gives the two type names again. The functions that round and truncate get an optional number of places. A call without it gives the same result as before. The callers of `add`, `sub`, `mul` and `to_bigint` in Rego handle the new error. `pkgs/rego/README.mbt.md` gets a checked example of a decimal of `moonrockz/numerics` in a Rego number.
- `moonrockz/okf`, `moonrockz/mission-control-server` and `moonrockz/mission-control-cli` depend on `moonrockz/rego`. They build with no change to their source, except where a caller uses `add`, `sub`, `mul` or `to_bigint` of the decimal.
- `moonrockz/mission-control-tests`: a new dependency on `moonrockz/numerics`, and the new suite `tests/numerics-laws/`. Three lines of `pkgs/rego/value/value_test.mbt` change.
- `tests/README.md` and the test catalog of the `test-director` skill get the new suite.
- `scripts/publish.mbtx` and `scripts/features/publish.feature`: the new check of the publish list, with a fixture that has a missing entry.
- `.github/workflows/release.yml`: the path `pkgs/numerics/**` starts the release dry run of a pull request, as `pkgs/rego/**` does.
- No change to a file format, to a command, to the JSON of a Rego value or to the web UI. `pkgs/server/ui/bundle.mbt` does not change, because `apps/web` does not use Rego.
