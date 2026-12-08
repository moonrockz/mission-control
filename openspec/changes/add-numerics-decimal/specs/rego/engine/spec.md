# Spec Delta

## ADDED Requirements

### Requirement: Shared decimal type for Rego numbers
The library SHALL represent each Rego number with the decimal type of `moonrockz/numerics`, and SHALL give that type and its error type by the names that the value package had before. WHILE the power of ten of a Rego number is in the range that `moonrockz/numerics` states, the library SHALL write that number as a JSON number in the JSON of a Rego value. The library SHALL NOT use the JSON string form of the numerics module in the JSON of a Rego value.

#### Scenario: A host passes a decimal into a policy with no conversion
- **WHEN** a host makes the decimal of `95.67` with `moonrockz/numerics` and puts it into a Rego `Number` value of an input document
- **THEN** the code needs no conversion function, and the policy expression `input.score == 95.67` is true

#### Scenario: The two JSON forms stay apart
- **WHEN** the library writes a Rego object with the number `95.67` as JSON, and the numerics module writes the same decimal as JSON
- **THEN** the Rego JSON has the number `95.67`, and the numerics JSON is the string `"95.67"`

#### Scenario: Code that names the type through the value package still builds
- **WHEN** a module that imports only `moonrockz/rego` makes a decimal from text with the type name of the value package and calls its arithmetic
- **THEN** the module builds on four targets with no import of `moonrockz/numerics`

### Requirement: Digit limit in policy evaluation
WHEN a built-in or a step of the policy engine gets the digit-limit error of `moonrockz/numerics`, the policy engine SHALL stop the evaluation with the evaluation error `DecimalLimit`, which names the built-in or the operator and the number of digits, in the default mode and in the strict mode of built-in errors. The policy engine SHALL NOT give an undefined result or a division-by-zero error for the digit-limit error.

#### Scenario: An oversized product in the default mode
- **WHEN** the engine evaluates `input.n * 2` with the default options, where `input.n` is a number of 10000000 digits `9`
- **THEN** the evaluation fails with `DecimalLimit`, which names the multiplication and the number 10000001, and the result is not undefined

#### Scenario: An oversized quotient with a divisor that is not zero, in the strict mode
- **WHEN** the engine evaluates `input.n / 0.5` with strict built-in errors, where `input.n` is a number of 10000000 digits `9`
- **THEN** the evaluation fails with `DecimalLimit`, which names the division, and not with a division-by-zero error

#### Scenario: Division by zero keeps its behavior
- **WHEN** the engine evaluates `1 / 0` with the default options, and with strict built-in errors
- **THEN** the result is undefined with the default options, and the evaluation fails with a built-in error that names `div` with strict built-in errors, as before this change

### Requirement: Digit limit in Rego integer built-ins and readers
Each Rego built-in that computes a whole number SHALL check its inputs before it computes, so that it makes no integer of more than 2 times `max_digits` plus 2 digits, and SHALL give the digit-limit error for a result above `max_digits`. WHEN the library reads a JSON or a YAML number whose text raises the digit-limit error, the library SHALL raise the error for a number that is not valid with that cause, and SHALL NOT read the number as a floating-point value.

#### Scenario: A shift that is too large is refused before it is computed
- **WHEN** the engine evaluates `bits.lsh(1, 40000000)`
- **THEN** the evaluation fails with `DecimalLimit` that names `bits.lsh`, and the built-in makes no integer of 2 to the power 40000000

#### Scenario: A negation whose result has too many digits
- **WHEN** the engine evaluates `bits.negate(input.n)`, where `input.n` is a number of 10000000 digits `9`
- **THEN** the evaluation fails with `DecimalLimit` that names `bits.negate` and the number 10000001

#### Scenario: A YAML real with too many digits
- **WHEN** the library reads a YAML real whose text is `0.5`, then 9999998 digits `0`, then `1`
- **THEN** the read raises the error for a number that is not valid, with `TooManyDigits` as its cause, and gives no value `0.5`
