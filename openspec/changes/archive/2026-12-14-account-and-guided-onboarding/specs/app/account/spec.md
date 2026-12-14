# Spec Delta

## MODIFIED Requirements

### Requirement: Account item

WHEN a user selects the account item, the UI SHALL show the active display profile, other available profiles, the linked Individual, verified identities, My teams, direct and team responsibilities, the default persona and setup actions.

#### Scenario: Initials

- **WHEN** the active profile is the Git profile Mona Lisa
- **THEN** the account item shows ML and has the accessible name Account: Mona Lisa (Git)

#### Scenario: Menu

- **WHEN** the user has only a local display name
- **THEN** Account shows how to connect GitHub and how to continue without a link

### Requirement: Profile has no effect on data

WHEN a user selects a display profile, the system SHALL keep authorship, runs, identity links and permissions unchanged.

#### Scenario: Comment author

- **WHEN** a user selects a Git profile with a colleague's name
- **THEN** the linked Individual stays the same and the comment author does not change

## ADDED Requirements

### Requirement: Personal GitHub links

WHEN a user links an identity, the server SHALL verify the current GitHub user, compare its stable identifier with the reviewed identity and require separate confirmation to use an existing Individual.

#### Scenario: GitHub account changes

- **WHEN** the active GitHub user changes between review and save or verification fails
- **THEN** the server refuses the link and keeps all saved data

#### Scenario: Multiple identities

- **WHEN** a user verifies another GitHub identity and confirms the link
- **THEN** both identities refer to the same Individual and the user can remove either link without losing the Individual or relationships

#### Scenario: Same name

- **WHEN** a verified user sees two Individuals with the same name
- **THEN** the user can inspect their identifiers and relationships and neither match is automatic

### Requirement: Account vocabulary

The system SHALL distinguish Account, Individual, verified external identity and default persona in the dictionary and intrinsic Knowledge.

#### Scenario: Create a colleague

- **WHEN** a user adds a colleague
- **THEN** the directory contains an Individual without a new login, invitation, identity link or permission
