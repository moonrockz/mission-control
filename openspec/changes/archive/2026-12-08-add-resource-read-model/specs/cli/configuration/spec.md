# Spec Delta

## ADDED Requirements

### Requirement: Trusted facts permit in the configuration
The command SHALL accept the key `trust_lower_facts` in the `kb` section of the configuration, with a list of rule names, and SHALL give each named rule the permit to count the facts of lower layers. IF the key `x-mission-control` of a bundle has the key `trust_lower_facts`, THEN the command SHALL report a finding that names the key and SHALL give no permit.

#### Scenario: Permit for a rule of the configuration
- **WHEN** the project file has `kb.trust_lower_facts = ["requirement-needs-scenario"]`, a classifier rule of the bundle `team-x` gives the type `Scenario` to the one list of the requirement `Score floor`, and a user runs `mission-control kb validate`
- **THEN** the command reports no `requirement-needs-scenario` finding for `Score floor`

#### Scenario: No permit
- **WHEN** the configuration does not have the key, the pack of `requirement-needs-scenario` does not have `trust-lower-facts`, and the same classifier rule of the bundle `team-x` names the same list
- **THEN** the command reports one `requirement-needs-scenario` finding for `Score floor`

#### Scenario: Key in a bundle
- **WHEN** the root `index.md` of the bundle `team-x` has `x-mission-control: { trust_lower_facts: [requirement-needs-scenario] }`
- **THEN** the command reports a finding that names `x-mission-control.trust_lower_facts`, and the rule does not count the facts of `team-x`

## MODIFIED Requirements

### Requirement: Knowledge settings
The command SHALL read the `kb` section of the configuration. The section SHALL accept the keys `use`, `severity`, `disable`, `overridable` and `trust_lower_facts`. IF the section has another key, THEN the command SHALL report a finding that names the key and its file.

#### Scenario: Misspelled key
- **WHEN** the project file has the key `kb.sevrity`
- **THEN** the command reports a finding that names `kb.sevrity` and the project file

#### Scenario: Permit key is a known key
- **WHEN** the project file has `kb.trust_lower_facts = ["requirement-needs-scenario"]`
- **THEN** the command reports no finding about an unknown key
