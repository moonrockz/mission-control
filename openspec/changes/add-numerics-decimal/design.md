# Design

## Context

See [proposal.md](proposal.md) for the motivation and the scope.

Observed in the code at the time of this design:

- `Decimal` is in `pkgs/rego/value/decimal.mbt`. It is an opaque struct with a `BigInt` coefficient and a power of ten, always in one canonical form. It imports only `moonbitlang/core/bigint` and `moonbitlang/core/string`. It has `Eq`, `Hash`, `Debug`, `Compare` and `Show`, and no JSON trait.
- `Decimal::round()` rounds to a whole number with a tie away from zero, and its comment names OPA `round`. `Decimal::trunc()` drops the fraction. `Decimal::div` rounds a quotient without an end with the same tie rule. Its comment says 50 significant digits. A scratch copy of the file gave 51 digits for `287 / 3` and for `1 / 3`.
- The parser refuses an exponent of more than 32768. A product can have a larger exponent: `1e20000 * 1e20000` writes `1e+40000`, and the parser refuses that text.
- A Rego value writes a number as a bare JSON number (`Value::write_json` in `pkgs/rego/value/codec.mbt`).
- `pkgs/rego/rego.mbt` gives the type again with `pub type Decimal = @value.Decimal`. Other code names it through the value package: the built-ins and the compiler of Rego, `pkgs/server/core/scorecards.mbt`, and three test suites.
- `moonbitlang/x@0.5.9` has a decimal with a scale of 0 to 28. Its JSON form is a string with the decimal text. Its `round(places)` compares the remainder with half of the divisor. The `BigInt` remainder of `-25` and `10` is `-5` (tested), so for a negative value that comparison is false and the function drops the digits toward zero. This comes from its source; the function was not run.
- `@expect.for_all`, which the law suites use, needs `Arbitrary`, `Shrink` and `Debug` for its input type. `moonbitlang/core/quickcheck` has both traits and an `Arbitrary` for `BigInt`. `tests/rego-laws` has its own `DecimalCase` wrapper with a coefficient in `Int32` and a scale of -4 to 4.
- The publish list starts with `moonrockz/mission-control-contracts`. A script test checks that each module comes after the modules that it imports.

The worked example in this design: a document has three scored parts with the scores `99.5`, `100` and `87.5`. The scorer adds them, divides by `3`, rounds the mean to two places, gives the mean to a gate policy as a Rego number, and sends it to the web UI as JSON.

## Goals / Non-Goals

**Goals:**

- A library gets the exact decimal with no dependency on the policy engine.
- Rego and the scores use one decimal type, so a value goes from one to the other with no conversion.
- No result of Rego changes.

**Non-Goals:**

- The proposal lists the scope. This design adds one limit: the module does not try to be a general numeric library. It gets what Rego has today and what the scores need.

## Decisions

### MOD-1. One new module with one package and no outside dependency

`moonrockz/numerics` is at `pkgs/numerics`. Its root package has `Decimal` and `DecimalError`, so a caller writes `@numerics.Decimal`. It imports only packages of the MoonBit core library: `bigint`, `string`, `json` and `quickcheck`. `decimal.mbt` moves as it is, with its doc comments.

The name `numerics` leaves room for a second number type. A sub-package for `Decimal` now would only make the path longer.

Alternative: the scores depend on `moonrockz/rego` for the type. The shared contracts and the web UI would then get a policy engine that they do not use.

Alternative: `moonbitlang/x/decimal`. Its scale stops at 28, its rounding drops the digits of a negative value toward zero, and Rego would still have its own decimal. The decimal of Rego is exact with no limit, its results are compared with OPA v1.23.0, and the repository owns it.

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

Scratch tests on moon `0.1.20261126` showed what each form keeps. The `pub using` form was also built and run in a scratch workspace of three modules, on four targets.

| Use through the value package | `pub using` | `pub type` alias |
| --- | --- | --- |
| The type in a signature, and a method such as `@value.Decimal::from_int(1)` | Works | Works |
| The constructor call `@value.Decimal("0.5")` | Works | Does not build |
| `@value.DecimalError::DivisionByZero` in a pattern | Works | Not tested |
| `@value.DivisionByZero` in a pattern | Does not build | Does not build |

In that workspace, a third module that imports only the Rego packages built with no import of the new module. The repository has 46 constructor calls through the value package in Rego and in the tests, so `pub using` is the form. `using` cannot give an error constructor again, because it reads a name with a capital as a type.

The three lines that match `@value.DivisionByZero`, `@value.NonIntegerModulo` and `@value.InvalidDecimal` are in `pkgs/rego/value/value_test.mbt`. They get the type name. For code outside this repository this is the breaking part of the change.

Alternative: remove the names from the value package, and each caller imports `moonrockz/numerics`. That changes about 50 call sites and each consumer, for no gain.

### MOD-3. The publish list starts with the new module

`moonrockz/numerics` is the first entry of `publish_list` in `scripts/publish.mbtx` and `scripts/release.mbtx`, before `moonrockz/mission-control-contracts`. It imports no module, and the contracts import it in the change `score-resources-from-facts`. The list then needs no second move. The module has the root version, as each workspace module has.

### RND-1. One rounding mode: a tie goes away from zero

The scorer has the sum `287` and divides it by `3`. The quotient has no end, so `div` gives `95.666...667`. The scorer rounds it to two places and gets `95.67`.

`round` to a number of places uses the tie rule that `round()` and `div` already have. The module then has one rule, and `round` with zero places is the function that the Rego built-in `round` calls today, which agrees with OPA. `-2.345` rounds to `-2.35`.

Alternative: a tie to the even digit, which removes a bias in sums of rounded values. A score is rounded one time at the end, the built-in of Rego must keep its rule, and two rules in one small type are a source of errors.

Alternative: a context with a precision and a mode, as `moonbitstack/moonnum` has. No caller needs it.

### RND-2. The two functions get an optional number of places

`round` and `trunc` get the optional argument `places`, with the default `0`. `d.round()` stays valid and gives the same result. The scorer writes `mean.round(places=2)`. A view that must not show a score higher than it is writes `score.trunc(places=1)`.

The functions are total. `places` is a 32-bit integer, and each value is valid. A negative number rounds to tens or hundreds: `1250` with `-2` gives `1300`. The number of digits to drop is `-exponent - places`. The function computes it in 64 bits, returns the decimal when the number is zero or less, and returns zero when it is more than the number of digits of the coefficient. It thus never makes a power of ten that is larger than the coefficient. A scratch copy of the type with this rule gave the results that the scenarios of the spec name.

Alternative: new functions with the names `round(places)` and `truncate(places)` of `moonbitlang/x`. MoonBit has no overloads, so `round` needs a second name, and `trunc` and `truncate` would be two names for one operation.

Alternative: refuse a negative number of places with an error. That adds an error case and a type for no caller.

### JSON-1. The JSON form is a string with the canonical text

The scorer sends the mean to the web UI. `Decimal` writes `"95.67"`, a JSON string with the text of `to_string`. The reader takes a JSON string and gives the text to the parser of the type, so it also accepts `"95.670"` and gives the same decimal.

The reader refuses a JSON number. A `Json` value keeps a number as a `Double` with an optional text, so a number that code builds has no exact value, and two forms for one value make two code paths.

This is the form of `moonbitlang/x`, with one difference: the canonical text uses an exponent for a whole number with more than 20 zeros at its end and for a value with more than six zeros after the decimal point, and `moonbitlang/x` writes no exponent. A score is between 0 and 100 with two places, so its text has no exponent.

The JSON of a Rego value does not change. The gate policy gets the mean as `Number(mean)`, and Rego writes `95.67` as a number, as OPA does. The requirement in the `rego/engine` delta keeps the two forms apart.

### JSON-2. The type has the JSON traits itself

`CODING_STANDARDS.md` keeps `ToJson` and `FromJson` away from core business types, where the wire form and the invariants differ. `Decimal` is a number, as `Int` is. It has one text form, and the reader makes the canonical form again. A wire type in the contracts still names the field and its meaning, and a domain type such as `Points` in the change `score-resources-from-facts` gets no JSON trait. The owner of the repository decided this.

Alternative: a `WireDecimal` in the contracts. Each module that sends a decimal would then write the same two functions.

### GEN-1. The generator and the shrinker are in the module

`pkgs/numerics` implements `@quickcheck.Arbitrary` and `@quickcheck.Shrink` for `Decimal`. A trait implementation must be in the package of the type or of the trait, and `@expect.for_all` needs both traits. A law of the scorer can then take a `Decimal` as its input.

The generator takes a `BigInt` coefficient from the core generator and an exponent from -30 to 30. The limit keeps the powers of ten in a sum small and keeps each text inside the limit of the parser. The shrinker gives decimals with a smaller coefficient and an exponent nearer to zero. Both make their values with the functions of the type, so each value is canonical.

`DecimalCase` in `tests/rego-laws` stays. It tests the type through the re-export of MOD-2.

### TEST-1. The tests go with the code, and Rego keeps its comparison with OPA

- `pkgs/numerics` has the unit tests of the type: text, arithmetic, order, rounding to places, the JSON form.
- `tests/numerics-laws/` has the property laws: the algebra of the arithmetic, the round trip of text and of JSON, the laws of `round` and `trunc`, and the validity of the generator and the shrinker.
- `pkgs/rego/value/value_test.mbt` keeps the test that compares the decimal with OPA v1.23.0, because the comparison is a promise of Rego. Three of its lines change (MOD-2).
- No acceptance suite. The module has no behavior that a user sees; the scenarios of the spec are unit tests and laws.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Code outside this repository matches an error constructor through the value package | The proposal marks the change as breaking, and the commit has a `BREAKING CHANGE:` footer with the new spelling. |
| The re-export was tested in a scratch workspace and not in this repository | The first code task makes the move and builds each dependent module on four targets before a new function is added. |
| A function value of `round` or `trunc` changes its type | The repository has only calls. Outside code that passes the function wraps it in a lambda. |
| A decimal with an exponent of more than 32768 does not read back from its text or its JSON | The reader fails with an error and gives no wrong value. A score is between 0 and 100. The limit is not new. |
| The mean is rounded two times: to at least 50 digits by `div`, then to two places | A different result needs a run of more than 40 equal digits `9` in the quotient, which needs a divisor of more than `10^40`. |
| The canonical text with an exponent is not text that `moonbitlang/x` reads | No code in this repository gives a decimal to `moonbitlang/x`. Conversion functions are out of scope. |

## Migration Plan

1. Add the module and move the file. Rego gets the dependency and the re-export. Each dependent module builds with no source change, except the three test lines.
2. Add the rounding to places, the JSON traits, the generator and the laws.
3. Add the module to the workspace files, the publish list and the documents.

No file format and no command changes, so a rollback is a revert of the commits.

## Open Questions

- Does a published consumer of `moonrockz/rego` match an error constructor through the value package? The answer changes only the text of the release note.
- Does `tests/rego-laws` later use the generator of the module in place of `DecimalCase`? Both give valid decimals.
