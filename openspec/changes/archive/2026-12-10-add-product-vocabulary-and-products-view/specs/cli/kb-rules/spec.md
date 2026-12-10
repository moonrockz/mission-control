# Spec Delta

## MODIFIED Requirements

### Requirement: Profile list
WHEN a user runs `mission-control kb profiles list`, the command SHALL print the name and the description of each built-in profile, including `openspec` and `product`. WHEN a user runs `mission-control kb profiles show NAME`, the command SHALL print the vocabulary keys and the rule names of that profile.

#### Scenario: OpenSpec profile
- **WHEN** a user runs `mission-control kb profiles list`
- **THEN** the list contains the profile `openspec`

#### Scenario: Product profile
- **WHEN** a user runs `mission-control kb profiles list` and `mission-control kb profiles show product`
- **THEN** the list contains `product` and `show product` prints its vocabulary keys and rule names

#### Scenario: Unknown profile
- **WHEN** a user runs `mission-control kb profiles show nope`
- **THEN** the command prints a message that names `nope` and exits with 1
