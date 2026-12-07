# Proposal

## Why

A score in Mission Control is a whole number, and the points of a finding are whole numbers. A rule that costs half a point is not possible, and the mean of the scores of the parts of a document loses its fraction in an integer division.

The repository already has an exact decimal number. It is in the Rego library (`pkgs/rego/value/decimal.mbt`), where it is the number of a Rego value, and its results are compared with OPA v1.23.0. Code that needs an exact number but no policy engine must today depend on `moonrockz/rego` to get it. The shared contracts must not do that.

Example: a document has three scored parts with the scores `99.5`, `100` and `87.5`. The mean is `287 / 3`, which is `95.666...`. The scorecard needs `95.67`, the gate policy needs the same number as a Rego value, and the web UI needs it from JSON with no loss. One decimal type must do the three.

This change is the first of the campaign for the resource read model and scoring (epic `moonbase-1g5`). It has no behavior that a user sees. The change `score-resources-from-facts` uses it.

## What Changes

- A new library module, `moonrockz/numerics` (`pkgs/numerics`), has the exact `Decimal` and its error type. The code moves from `pkgs/rego/value/decimal.mbt` with no change to its results.
- `moonrockz/rego` depends on the new module. Its package `value` gives the same two type names again, so `@value.Decimal` and `@value.DecimalError` stay valid.
- `Decimal` gets a JSON form: a JSON string that holds its canonical text, for example `"95.67"`. A Rego value keeps its JSON number, for example `95.67`.
- `Decimal` can be rounded and truncated to a number of decimal places. A tie rounds away from zero, as the current rounding to a whole number does.
- The module gives a generator and a shrinker of decimals, so a law suite can take a decimal as its input.
- A new law suite, `tests/numerics-laws/`, has the laws of the type.
- **BREAKING**: a constructor of `DecimalError` that is written with the package name of Rego, such as `@value.DivisionByZero`, is no longer valid. Write `@value.DecimalError::DivisionByZero`, or import `moonrockz/numerics`. The repository has three such lines, all in one test file.

Out of scope:

- `Points`, scores, grades, the rubric and the wire types of a scorecard. They are in the change `score-resources-from-facts`.
- The dependency of `moonrockz/mission-control-contracts` on `moonrockz/numerics`. It comes with the first wire type that needs it.
- A different number type, such as a fraction, a fixed-point number or a big float.
- A decimal context with a precision and a choice of rounding modes. The module has one rounding mode.
- A change to the numbers of Rego: their arithmetic, their text and the JSON of a Rego value stay as they are.
- A change to the limit of the parser, which refuses an exponent of more than 32768.
- Conversion functions to and from the decimal of `moonbitlang/x` or of `moonrockz/ion`.
- The removal of the `DecimalCase` generator in `tests/rego-laws`. It stays, and it tests the type through the Rego package.

## Capabilities

### New Capabilities

- `numerics/decimal`: The exact decimal number: its canonical form, its text, its arithmetic, its order, its rounding to decimal places, its JSON form, and its generator for property tests.

### Modified Capabilities

- `rego/engine`: A new requirement. A Rego number is the decimal of `moonrockz/numerics`, and a Rego value keeps its JSON number.

## Tracking

- Bead `moonbase-1g5.1` tracks the planning artifacts of this change. Its epic is `moonbase-1g5`.
- The task groups get their own issues when the tasks are approved.

## Impact

- New published module: `moonrockz/numerics` (`pkgs/numerics`), pure, on four targets, with no dependency outside the MoonBit core library. Add it to `moon.work`, to `apps/desktop-host/moon.work`, and as the first entry of the publish list in `scripts/publish.mbtx` and `scripts/release.mbtx`. Add it to `README.md`, `docs/guides/product-layout.md` and `docs/guides/release-process.md`.
- `moonrockz/rego`: a new dependency on `moonrockz/numerics`. `pkgs/rego/value/decimal.mbt` goes away, and the package gives the two type names again. The functions that round and truncate get an optional number of places. A call without it gives the same result as before.
- `moonrockz/okf`, `moonrockz/mission-control-server` and `moonrockz/mission-control-cli` depend on `moonrockz/rego`. They build with no change to their source.
- `moonrockz/mission-control-tests`: a new dependency on `moonrockz/numerics`, and the new suite `tests/numerics-laws/`. Three lines of `pkgs/rego/value/value_test.mbt` change.
- `tests/README.md` and the test catalog of the `test-director` skill get the new suite.
- No change to a file format, to a command, to the JSON of a Rego value or to the web UI. `pkgs/server/ui/bundle.mbt` does not change, because `apps/web` does not use Rego.
