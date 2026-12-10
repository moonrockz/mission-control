# Spec Delta

## MODIFIED Requirements

### Requirement: Classifier rules in packs
The library SHALL parse the key `classify` of a rule pack into a list of classifier rules, each with a name and either a part pattern with the facts that it gives, a Rego module with its target rule and optional budget, or the name of an extension. IF a classifier rule breaks a rule of the format, THEN the library SHALL raise a typed error that names the broken rule and the line.

#### Scenario: Valid pack
- **WHEN** a caller parses the example pack of this capability
- **THEN** the pack has the name `team-runbooks` and two classifier rules

#### Scenario: Unknown key in a classifier rule
- **WHEN** a classifier rule of the pack has the key `asserts` instead of `assert`
- **THEN** the parse raises an error that names `asserts` and its line

#### Scenario: Rego classifier rule in a pack
- **WHEN** a classifier rule of a pack has the key `rego` with a valid Rego module that defines `facts`
- **THEN** the pack parses and includes that Rego classifier rule at its position in `classify`

#### Scenario: Extension classifier rule in a pack
- **WHEN** a classifier rule of a pack has the key `extension` with the value `team-facts`
- **THEN** the pack parses and includes that extension classifier rule at its position in `classify`
