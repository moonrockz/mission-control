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
