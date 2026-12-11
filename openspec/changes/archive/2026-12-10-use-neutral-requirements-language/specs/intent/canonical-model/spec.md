# Spec Delta

## ADDED Requirements

### Requirement: Role of a requirements specification
The intent library SHALL give one artifact role for a requirements specification. The role SHALL hold one baseline: `Proposed` for a specification that a change proposes, or `Current` for a specification that is accepted. The intent library SHALL give the role the label `Requirements specification` for each baseline, and SHALL give each baseline its label, `Proposed` or `Current`.

#### Scenario: Two baselines
- **WHEN** a caller makes the role of a requirements specification with the baseline `Proposed` and the role with the baseline `Current`
- **THEN** the two roles are not equal, each role has the label `Requirements specification`, and the baselines have the labels `Proposed` and `Current`

#### Scenario: Document of a reading packet by role
- **WHEN** a reading packet has a proposal and a requirements specification with the baseline `Proposed`, and a caller asks for the document with the role of a requirements specification with the baseline `Proposed`
- **THEN** the caller gets the requirements specification

### Requirement: Change of a requirement
The intent library SHALL hold each requirement of a document with its title, its text, its scenarios and no more than one change. The change SHALL be `Added`, `Modified`, `Removed` or `Renamed`. The intent library SHALL hold the earlier title of the requirement in the change `Renamed`. The intent library SHALL accept a requirement that has no change.

#### Scenario: Requirement of a current specification
- **WHEN** a caller makes a requirement with the title `Score floor` and no change
- **THEN** the requirement has the title `Score floor` and no change

#### Scenario: Modified requirement
- **WHEN** a caller makes a requirement with the title `Score floor` and the change `Modified`
- **THEN** the requirement has the change `Modified`

#### Scenario: Renamed requirement
- **WHEN** a caller makes a requirement with the title `Score floor` and the change `Renamed` with the earlier title `Minimum score`
- **THEN** the requirement has the title `Score floor`, and its change gives the earlier title `Minimum score`
