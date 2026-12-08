# Spec Delta

## ADDED Requirements

### Requirement: Publish list has each imported workspace module
The publish list SHALL have each module of the workspace that a module of the list imports, at a position before the module that imports it. IF a module of the list imports a module of the workspace that is not in the list or that comes after it, THEN the tests of the publish script SHALL fail and SHALL name the two modules.

#### Scenario: An imported module is not in the list
- **WHEN** the tests of the publish script run the check with a fixture in which `moonrockz/numerics` is a member of the workspace, `moonrockz/rego` imports it, and no copy of the list has `moonrockz/numerics`
- **THEN** the check reports that `moonrockz/rego` imports `moonrockz/numerics`, which is not in the list

#### Scenario: An imported module comes later in the list
- **WHEN** the tests of the publish script run the check with a fixture in which `moonrockz/rego` comes before `moonrockz/numerics`
- **THEN** the check reports that `moonrockz/rego` imports `moonrockz/numerics`, which comes later

#### Scenario: A module outside the workspace is not necessary in the list
- **WHEN** the tests of the publish script run the check with a fixture in which a module of the list imports `moonbitlang/x`, which is not a member of the workspace
- **THEN** the check reports nothing for that import

#### Scenario: The lists of the repository
- **WHEN** the tests of the publish script read `moon.work`, the `moon.mod` file of each member and the publish list
- **THEN** the check reports nothing
