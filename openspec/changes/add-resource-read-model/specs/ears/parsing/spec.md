# Spec Delta

## ADDED Requirements

### Requirement: Role ranges
The library SHALL give, for each parsed requirement, the range in the input of each of its roles: each precondition, the trigger, the feature, the system, the modal verb and the response. Each role range SHALL be inside the source range of the requirement.

#### Scenario: Event-driven sentence
- **WHEN** a caller parses `WHEN a score is below the floor, the gate SHALL fail.`
- **THEN** the trigger has the range of `WHEN a score is below the floor`, the system has the range of `the gate`, the modal verb has the range of `SHALL`, and the response has the range of `fail`

#### Scenario: Pronoun as the system
- **WHEN** a caller parses `The store SHALL list files. It SHALL sort them by path.`
- **THEN** the system of the second requirement has the range of the word `It`
