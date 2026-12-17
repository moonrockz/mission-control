# Spec Delta

## MODIFIED Requirements

### Requirement: Account item

WHEN a user selects the account item, the UI SHALL show the active display profile, other available profiles, how the user started the Account, the email address and the verified external identities of the Account, the optional linked Individual, My teams, direct and team responsibilities, the default persona, setup actions, and a Sign out control.

#### Scenario: Initials

- **WHEN** the active profile is the Git profile Mona Lisa
- **THEN** the account item shows ML and has the accessible name Account: Mona Lisa (Git)

#### Scenario: Menu

- **WHEN** the user starts with an OS login and has no linked external accounts
- **THEN** Account shows the starting OS login, how to set an email or link GitHub, how to continue locally, and the Sign out control

### Requirement: Personal account continuity

WHEN a person uses a personal instance, the system SHALL keep one stable instance Account with or without GitHub or an email address. It SHALL preserve existing setup data, links, history, saved credential references and pending credential cleanup across version 1, version 2, version 3, and version 4 files. A verified external identity SHALL belong to at most one Account in each instance.

#### Scenario: Existing offline instance

- **WHEN** a user opens a version 1, version 2, or version 3 setup without a network connection or GitHub CLI
- **THEN** the user can continue locally and a status read leaves the file unchanged
- **AND** the next save, or the completion of a pending credential cleanup at a server start, keeps a copy of the old file, writes version 4 and keeps all existing links, directory records, choices, saved credential references and pending cleanup across restart

#### Scenario: First save from two clients

- **WHEN** two clients make the first change of the same version 1, version 2, or version 3 setup at the same time
- **THEN** the instance has one Account and keeps both saved changes, or refuses one of them without a partial save

#### Scenario: Independent instances

- **WHEN** a user verifies the same GitHub ID on another instance
- **THEN** the other instance requires its own confirmation and imports no memberships, assignments, credentials, or permissions

#### Scenario: Last link

- **WHEN** the user confirms removal of the last GitHub link
- **THEN** local access, the Account and its history remain available and the instance stops using that credential

### Requirement: GitHub verification choices

WHEN the user opens Account or the CLI setup command, the system SHALL offer GitHub App device authorization first, a personal access token (PAT), the current GitHub CLI login and a way to continue locally. Each method SHALL show the GitHub login, the stable ID and any proposed Individual for review before a link can change.

#### Scenario: Device approval

- **WHEN** the user selects device authorization on a computer without the GitHub CLI
- **THEN** the initiating view shows the GitHub verification address, user code, expiry and cancel action
- **AND** approval on GitHub leads to review with no automatic link or permission change

#### Scenario: PAT verification

- **WHEN** a user supplies a PAT through protected input
- **THEN** the system verifies the authenticated GitHub user and requires confirmation without signing the user in to Mission Control or granting repository access

#### Scenario: Existing command

- **WHEN** the user chooses the active GitHub CLI login
- **THEN** the system uses the personal login, refuses automation overrides and leaves GitHub CLI credentials under its control

#### Scenario: Invalid verification

- **WHEN** GitHub denies access or supplies an invalid user response
- **THEN** the user can retry or continue locally and no method silently replaces the selected method

### Requirement: Personal GitHub links

WHEN a user confirms a link, the server SHALL verify the current GitHub user again with the selected method, compare the provider and stable identifier with the reviewed identity, and allow linking with or without an associated Individual. WHERE the user selects an existing Individual, the server SHALL require separate confirmation. The server SHALL refuse a stale review or a link to another Account in this instance.

#### Scenario: GitHub account changes

- **WHEN** the active GitHub user changes between review and save or verification fails
- **THEN** the server refuses the link and keeps all saved data

#### Scenario: Link without an Individual

- **WHEN** a user confirms a verified GitHub link without choosing a directory Individual
- **THEN** the server saves the verified GitHub identity on the Account without creating or altering any directory Individual

#### Scenario: Multiple identities

- **WHEN** a user verifies another GitHub identity and confirms the link
- **THEN** both identities belong to the same Account and the user can remove either link without losing the Account, optional Individual, or relationships

#### Scenario: Same name

- **WHEN** a verified user sees two Individuals with the same name
- **THEN** the user can inspect their identifiers and relationships and neither match is automatic

#### Scenario: Login changes

- **WHEN** a user confirms a new verification of a linked GitHub ID under a new login
- **THEN** the Account shows the current login once and keeps the same Account and optional Individual

#### Scenario: Review changes

- **WHEN** another client changes the target or its relationships after review
- **THEN** confirmation fails without overwriting that change and the user can review the current facts

#### Scenario: A newer link replaces the reviewed link

- **WHEN** a second client links, disconnects, or recreates the same GitHub identity after review
- **THEN** the original confirmation or removal fails and preserves the newer link and storage choice

## ADDED Requirements

### Requirement: Starting an Account

WHEN a user sets up or updates their personal Account, the system SHALL let the user start with an OS login, a specific email address, or a verified external system login such as GitHub without requiring a password or an invitation.

#### Scenario: Start with an OS login offline

- **WHEN** a user starts a new personal instance with no network connection
- **THEN** the Account starts with the local OS login and works offline immediately

#### Scenario: Start with a specific email address

- **WHEN** a user enters `sam@example.com` as their starting Account identity in Account settings or CLI setup
- **THEN** the system validates and stores the normalized email address as an unverified local Account identity without asking for a password or sending email

#### Scenario: Reject an invalid email address

- **WHEN** a user submits `not-an-email` as an Account email address
- **THEN** the system refuses the input and leaves the saved Account unchanged

#### Scenario: Start with an external system login

- **WHEN** a user starts their Account by verifying a GitHub login through device approval, a personal access token, or the active GitHub CLI login
- **THEN** the system records the verified external system account as the starting identity without requiring a directory Individual or password

### Requirement: Individual of an Account

WHEN a user selects or changes the Individual of their Account, the system SHALL show the directory record for review and SHALL save the choice only after a separate confirmation. The system SHALL NOT select an Individual from a name, a login or an email address.

#### Scenario: Select an Individual without GitHub

- **WHEN** a user whose Account has no verified external identity selects an existing Individual and confirms the choice
- **THEN** the Account names that Individual after a restart and the directory record is unchanged

#### Scenario: Change the Individual

- **WHEN** a user confirms a different Individual for an Account that has two GitHub links
- **THEN** the Account names the new Individual, keeps both links, and leaves both directory records unchanged

### Requirement: Identities of an Account

WHEN an Account exists, the system SHALL let the user link or remove verified external identities and set or clear one email address on that Account. It SHALL record each change in the Account history without secrets.

#### Scenario: Add a GitHub link after starting with email

- **WHEN** a user who started with `sam@example.com` verifies and confirms a GitHub account
- **THEN** the Account keeps both the email address and the verified GitHub identity across restart

#### Scenario: Record sanitized Account history

- **WHEN** a user changes their starting identity or links or unlinks an external account
- **THEN** the private Account history records the actor, action, outcome, and time without recording tokens, device codes, or session keys
