# Spec Delta

## MODIFIED Requirements

### Requirement: Rule sources
WHEN a user gives `--use VALUE`, the command SHALL turn on the built-in profile with that name, the YAML rule pack at that path, or the standalone `.rego` policy file at that path. IF the value is not the name of a built-in profile and is not the path of a file, THEN the command SHALL print a message that names the value and SHALL exit with 2.

#### Scenario: Built-in profile
- **WHEN** a user runs `mission-control kb validate openspec --use openspec`
- **THEN** the command also runs the rules of the OpenSpec profile

#### Scenario: Rule pack
- **WHEN** a user runs `mission-control kb validate docs --use rules/decisions.yaml`
- **THEN** the command also runs the rules of that rule pack

#### Scenario: Standalone Rego policy file
- **WHEN** a user runs `mission-control kb validate docs --use rules/decisions.rego`
- **THEN** the command compiles and runs the exported OKF rules of that `.rego` policy file
