# Spec Delta

## MODIFIED Requirements

### Requirement: Personal GitHub links

WHEN a user confirms a link, the server SHALL verify the current GitHub user again with the selected method, compare the provider and stable identifier with the reviewed identity and require separate confirmation to use an existing Individual. The server SHALL refuse a stale review or a link to another Account in this instance.

#### Scenario: GitHub account changes

- **WHEN** the active GitHub user changes between review and save or verification fails
- **THEN** the server refuses the link and keeps all saved data

#### Scenario: Multiple identities

- **WHEN** a user verifies another GitHub identity and confirms the link
- **THEN** both identities refer to the same Individual and the user can remove either link without losing the Individual or relationships

#### Scenario: Same name

- **WHEN** a verified user sees two Individuals with the same name
- **THEN** the user can inspect their identifiers and relationships and neither match is automatic

#### Scenario: Login changes

- **WHEN** a user confirms a new verification of a linked GitHub ID under a new login
- **THEN** the Account shows the current login once and keeps the same Individual

#### Scenario: Review changes

- **WHEN** another client changes the target or its relationships after review
- **THEN** confirmation fails without overwriting that change and the user can review the current facts

#### Scenario: A newer link replaces the reviewed link

- **WHEN** a second client links, disconnects or recreates the same GitHub identity after review
- **THEN** the original confirmation or removal fails and preserves the newer link and storage choice

### Requirement: Account vocabulary

The system SHALL distinguish Account, Individual, verified external identity, Principal and default persona in the dictionary and intrinsic Knowledge. The system SHALL define Account as access to one instance and Principal as the actor whose permissions it evaluates.

#### Scenario: Create a colleague

- **WHEN** a user adds a colleague
- **THEN** the directory contains an Individual without a new login, invitation, identity link or permission

#### Scenario: Review the account

- **WHEN** a user opens Account and changes the active display profile or default persona
- **THEN** the Account, Principal, authorship and permissions stay the same

## ADDED Requirements

### Requirement: Personal account continuity

WHEN a person uses a personal instance, the system SHALL keep a stable instance Account with or without GitHub. It SHALL preserve existing setup data, links and history. A verified identity SHALL belong to at most one Account in each instance.

#### Scenario: Existing offline instance

- **WHEN** a user opens a version 1 or version 2 setup without a network connection or GitHub CLI
- **THEN** the user can continue locally and keeps all existing links, directory records and choices through the next save and restart

#### Scenario: Independent instances

- **WHEN** a user verifies the same GitHub ID on another instance
- **THEN** the other instance requires its own confirmation and imports no memberships, assignments, credentials or permissions

#### Scenario: Last link

- **WHEN** the user confirms removal of the last GitHub link
- **THEN** local access, the Account and its history remain available and the instance stops using that credential

### Requirement: GitHub verification choices

WHEN the user opens Account or the CLI setup command, the system SHALL offer GitHub App device authorization first, a personal access token (PAT), the current GitHub CLI login and a way to continue locally. Each method SHALL show the GitHub login, stable ID and proposed Individual for review before a link can change.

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

### Requirement: Verification lifetime

WHILE a GitHub verification is in progress, the system SHALL limit it to the initiating client and instance, enforce the provider polling interval and expiry, and accept at most one confirmation. It SHALL discard late results after cancellation, refusal, expiry or restart.

#### Scenario: Provider asks the app to slow down

- **WHEN** GitHub reports pending approval and then requests a longer interval
- **THEN** the next poll respects the longer interval and polling stops at expiry

#### Scenario: Cancel during verification

- **WHEN** the user cancels before confirmation and a pending request succeeds later
- **THEN** the system discards the result and saves no link or credential

#### Scenario: Review reuse

- **WHEN** a different client submits the review or the initiating client submits it after completion or restart
- **THEN** the server refuses the request and leaves the Account unchanged

### Requirement: Credential protection

The system SHALL keep GitHub credentials temporary by default. It SHALL accept a PAT only through protected input and SHALL keep credentials and device codes out of profiles, setup data, command arguments, logs, browser storage, diagnostics and audit records. The system SHALL display the short user code only in the initiating view while approval is pending.

#### Scenario: No secure store

- **WHEN** the system cannot use a secure credential store
- **THEN** it offers temporary verification, explains the limitation and writes no credential to disk

#### Scenario: Save and remove

- **WHEN** the user explicitly saves a credential for reuse and later disconnects that identity
- **THEN** the system removes its own stored credential for that instance and link without disturbing another link or the external provider account

#### Scenario: Store failure

- **WHEN** secure save or deletion fails
- **THEN** the system reports the actual link and storage states, disables use of any obsolete credential and offers a safe retry

#### Scenario: Record link changes

- **WHEN** a user connects, updates or disconnects an identity
- **THEN** the instance records the actor, Account, provider subject, action, outcome and time without recording secrets
