# Spec Delta

## MODIFIED Requirements

### Requirement: Profile sources
WHEN a personal user asks for the profiles, the server SHALL give one profile for each source that has an identity: `GitHub` with the login of the GitHub source for `github.com`, which in this version is the active account of `gh`, `Git` with the global `user.name` and `user.email`, and `Local` with the name of the user of the operating system. WHERE the instance is shared, the server SHALL return only the signed-in Account's own display information.

#### Scenario: All three sources
- **WHEN** the personal instance runs with `gh` signed in as `octocat`, global Git identity `Mona Lisa <mona@example.com>` and operating system user `mona`
- **THEN** the reply has a `GitHub` profile `octocat`, a `Git` profile `Mona Lisa` with `mona@example.com`, and a `Local` profile `mona`

#### Scenario: No gh and no Git identity
- **WHEN** a personal user has no `gh` installation and Git has no global `user.name`
- **THEN** the reply has only the `Local` profile

#### Scenario: Host profile isolation

- **WHEN** Lee signs in to a shared instance running under Sam's operating system login
- **THEN** Lee receives no host login, Git email, GitHub CLI profile or saved choice from Sam

### Requirement: Default profile
WHERE the instance is personal, the server SHALL mark one profile as the default: the `GitHub` profile, or the `Git` profile when no `GitHub` profile exists, or the `Local` profile otherwise. WHERE the instance is shared, the server SHALL default to the signed-in user's display name.

#### Scenario: No GitHub login
- **WHEN** the reply has a `Git` profile and a `Local` profile
- **THEN** the `Git` profile is the default

### Requirement: Account item

WHEN a signed-in user selects the account item, the UI SHALL show the active display profile, other available profiles, the linked Individual, verified identities, My teams, direct and team responsibilities, the default persona and permitted setup actions for that Account. It SHALL offer sign-out and show the instance and current sign-in method.

#### Scenario: Initials

- **WHEN** the active profile is the Git profile Mona Lisa
- **THEN** the account item shows ML and has the accessible name Account: Mona Lisa (Git)

#### Scenario: Menu

- **WHEN** the user has only a local display name
- **THEN** Account shows how to connect GitHub and how to continue without a link

### Requirement: Choice of the active profile
WHEN a user selects a profile in the account menu, the UI SHALL make it the active profile and SHALL keep the choice for the next page of the same browser for the same instance and Account. WHERE the kept profile is not in the reply, the UI SHALL use the default profile.

#### Scenario: Choice survives a reload
- **WHEN** a user selects the `Local` profile and loads the page again
- **THEN** the account item shows the `Local` profile

#### Scenario: Kept profile is gone
- **WHEN** the kept profile is the `GitHub` profile and `gh` has no login now
- **THEN** the account item shows the default profile

### Requirement: Personal account continuity

WHEN a person uses a personal instance, the system SHALL keep a stable instance Account with or without GitHub. It SHALL preserve existing setup data, links and history. A verified identity SHALL belong to at most one Account in each instance.

#### Scenario: Existing offline instance

- **WHEN** a user opens a version 1 or version 2 setup without a network connection or GitHub CLI
- **THEN** the user can continue locally and keeps all existing links, directory records and choices through the next save and restart

#### Scenario: Independent instances

- **WHEN** a user verifies the same GitHub ID on another instance
- **THEN** the other instance requires its own confirmation and imports no memberships, assignments, credentials or permissions

#### Scenario: Last link

- **WHEN** another permitted sign-in method remains and the user confirms removal of the last GitHub link
- **THEN** local access, the Account and its history remain available and the instance stops using that credential

#### Scenario: Upgrade a linked Account

- **WHEN** the first signed-in user opens a personal instance with version 3 setup data
- **THEN** the Account ID, existing subjects, link history, saved credential references and pending cleanup survive the next save and restart

### Requirement: GitHub verification choices

WHEN a personal user opens Account or the CLI setup command, the system SHALL offer GitHub App device authorization first, a personal access token (PAT), the current GitHub CLI login and a way to continue locally. Each method SHALL show the GitHub login, stable ID and proposed Individual for review before a link can change. WHERE the instance is shared, the server SHALL exclude the host's GitHub CLI login and allow only methods enabled for the signed-in Account.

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

WHEN a user confirms a link, the server SHALL verify the subject again with the selected method and compare the provider and stable ID with the review. It SHALL refuse stale reviews and subjects linked to another Account here. WHERE the instance is personal, the server SHALL require separate confirmation to select an existing Individual. WHERE the instance is shared, the server SHALL refuse to browse or claim unrelated Individuals through link operations.

#### Scenario: GitHub account changes

- **WHEN** the active GitHub user changes between review and save or verification fails
- **THEN** the server refuses the link and keeps all saved data

#### Scenario: Multiple identities

- **WHEN** another permitted method remains and a user verifies another GitHub identity and confirms the link
- **THEN** both identities refer to the same Individual and the user can remove either link without losing the Individual or relationships

#### Scenario: Same name

- **WHEN** a verified personal user sees two Individuals with the same name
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

#### Scenario: Shared directory claim after registration

- **WHEN** a self-registered user links GitHub and sends the identifier of another Individual directly to the confirmation endpoint
- **THEN** the review discloses no unrelated records and the server refuses the association without changing either record

## ADDED Requirements

### Requirement: Account isolation

WHEN a user reads or changes an Account, the system SHALL use the authenticated Account of the current instance. It SHALL isolate personal choices, verified identities, credential reuse and cleanup by Account. It SHALL preserve the common directory and enforce the current permissions for shared data.

#### Scenario: Two clients

- **WHEN** Sam and Lee set different personas and Lee updates a link
- **THEN** both see their own choices after restart and Sam's links and storage state remain unchanged

#### Scenario: Changed Account during review

- **WHEN** Sam starts a link and Lee signs in before confirmation in the same client
- **THEN** Lee cannot complete Sam's review and no credential is saved for either Account

### Requirement: Enabled subject binding

WHEN the server receives GitHub sign-in proof for an existing link, the server SHALL require a separately confirmed, enabled sign-in binding for that exact Account and subject generation. It SHALL keep migrated and newly linked subjects disabled for sign-in by default. WHEN a method is disabled, replaced or removed, the server SHALL revoke sessions and discard outstanding approvals for that generation.

#### Scenario: Two migrated subjects

- **WHEN** the owner enables only one of two existing GitHub links for sign-in and proves the other through device approval
- **THEN** the other link cannot sign in or start a new registration even if its subject is eligible for first sign-in

#### Scenario: Disable during sign-in

- **WHEN** a user disables a method while a sign-in for it awaits provider approval and then enables it again
- **THEN** old sessions lose access and the late reply cannot establish a session for the new generation

### Requirement: Shared directory association

WHERE an instance is shared, the server SHALL allow association to an existing Individual only during acceptance of a matching invitation bound to that unclaimed record and revision. It SHALL reject attempts to create the association by other setup, link or directory operations.

#### Scenario: Bypass the invitation

- **WHEN** a user submits an existing Individual through a setup edit without a matching invitation
- **THEN** the server refuses the change even if the user can edit that directory entry

### Requirement: Usable sign-in methods

WHEN a user adds a sign-in method, the system SHALL require fresh proof for the current Account and the new method before confirmation. The system SHALL refuse a method or policy change that would leave any active Account with no permitted verified sign-in method. A directory record, display profile or saved token SHALL NOT count as a method.

#### Scenario: Last provider link

- **WHEN** a shared user who signs in only with GitHub tries to disconnect the last subject
- **THEN** the system preserves the link and explains how to establish another method first

#### Scenario: Concurrent removals

- **WHEN** two clients try to remove different methods and each saw the other method at review
- **THEN** at least one verified method remains usable and the refused change leaves a record of the outcome

#### Scenario: Separate instances

- **WHEN** Sam signs in to one instance with a subject also linked in another instance
- **THEN** the other instance receives no session, grants or account changes
