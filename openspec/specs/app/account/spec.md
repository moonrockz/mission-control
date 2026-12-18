# app/account Specification

## Purpose

Give the strip an account item before Mission Control has user accounts. The item shows a profile of the person who uses this computer, from the identities that the computer already has: the GitHub login, the Git identity, and the user of the operating system. The profiles are a placeholder behind one abstraction, so that a later account model can replace their sources without a change to the UI.

## Requirements

### Requirement: Profile sources
WHEN a client asks for the profiles, the server SHALL give one profile for each source that has an identity: `GitHub` with the login of the GitHub source for `github.com`, which in this version is the active account of `gh`, `Git` with the global `user.name` and `user.email`, and `Local` with the name of the user of the operating system.

#### Scenario: All three sources
- **WHEN** `gh` has an active login `octocat`, the global Git identity is `Mona Lisa <mona@example.com>`, and the user of the operating system is `mona`
- **THEN** the reply has a `GitHub` profile `octocat`, a `Git` profile `Mona Lisa` with `mona@example.com`, and a `Local` profile `mona`

#### Scenario: No gh and no Git identity
- **WHEN** `gh` is not installed and Git has no global `user.name`
- **THEN** the reply has only the `Local` profile

### Requirement: No secrets in profiles
WHEN the server reads a profile source, the server SHALL NOT return a token, a password or another secret to a client. WHERE the GitHub source is the `gh` command, the server SHALL read the login only through `gh auth status` with JSON output and SHALL NOT read a token.

#### Scenario: gh login without a token
- **WHEN** a client asks for the profiles and `gh` has a login
- **THEN** the reply has the login and no field that holds a token

### Requirement: Default profile
The server SHALL mark one profile as the default: the `GitHub` profile, or the `Git` profile when no `GitHub` profile exists, or the `Local` profile otherwise.

#### Scenario: No GitHub login
- **WHEN** the reply has a `Git` profile and a `Local` profile
- **THEN** the `Git` profile is the default

### Requirement: Account item

WHEN a user selects the account item, the UI SHALL show the active display profile, other available profiles, the verified external identities of the Account, the optional linked Individual, My teams, direct and team responsibilities, the default persona, setup actions, and a Sign out control.

#### Scenario: Initials

- **WHEN** the active profile is the Git profile Mona Lisa
- **THEN** the account item shows ML and has the accessible name Account: Mona Lisa (Git)

#### Scenario: Menu

- **WHEN** the user starts with an OS login and has no linked external accounts
- **THEN** Account shows the OS login as the display profile, how to link GitHub, how to continue locally, and the Sign out control

### Requirement: Choice of the active profile
WHEN a user selects a profile in the account menu, the UI SHALL make it the active profile and SHALL keep the choice for the next page of the same browser. WHERE the kept profile is not in the reply, the UI SHALL use the default profile.

#### Scenario: Choice survives a reload
- **WHEN** a user selects the `Local` profile and loads the page again
- **THEN** the account item shows the `Local` profile

#### Scenario: Kept profile is gone
- **WHEN** the kept profile is the `GitHub` profile and `gh` has no login now
- **THEN** the account item shows the default profile

### Requirement: Profile has no effect on data

WHEN a user selects a display profile, the system SHALL keep authorship, runs, identity links and permissions unchanged.

#### Scenario: Comment author

- **WHEN** a user selects a Git profile with a colleague's name
- **THEN** the linked Individual stays the same and the comment author does not change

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

### Requirement: Account vocabulary

The system SHALL distinguish Account, Individual, verified external identity, Principal and default persona in the dictionary and intrinsic Knowledge. The system SHALL define Account as access to one instance and Principal as the actor whose permissions it evaluates.

#### Scenario: Create a colleague

- **WHEN** a user adds a colleague
- **THEN** the directory contains an Individual without a new login, invitation, identity link or permission

#### Scenario: Review the account

- **WHEN** a user opens Account and changes the active display profile or default persona
- **THEN** the Account, Principal, authorship and permissions stay the same

### Requirement: Personal account continuity

WHEN a person uses a personal instance, the system SHALL keep one stable instance Account with or without GitHub. It SHALL preserve existing setup data, links, history, saved credential references and pending credential cleanup across version 1, version 2, version 3, and version 4 files. A verified external identity SHALL belong to at most one Account in each instance.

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

### Requirement: Review repository reads

WHEN a user chooses a linked GitHub identity in Account or native setup, the client SHALL offer an optional repository check with a known or exact owner/name and any nonempty selection of Issues, Discussions and Pull requests. The server SHALL use only the explicitly chosen protected token, device approval or saved credential after checking the current link and matching numeric subject. It SHALL request only confirmed lists, with at most one discarded node identifier each.

#### Scenario: Product review

- **WHEN** Sam starts from selected work and confirms Issues and Discussions
- **THEN** the review shows the login, ID, repository and both lists, no pull requests are queried and Sam can return to the same selection

#### Scenario: Changed authority

- **WHEN** the subject differs or the link is disconnected during review
- **THEN** the check stops without a fallback credential, further list requests or usable results

### Requirement: Independent repository evidence

WHEN a check finishes, the client SHALL show the subject, repository, time and separate results for readable lists including empty lists, public reads, confirmed disabled features, unconfirmed access, operational failures and omitted lists. The check SHALL leave links, grants, storage and tracked work unchanged.

#### Scenario: Mixed access

- **WHEN** issues are readable, discussions are disabled and pull requests return partial data with an error
- **THEN** only issues are readable and each unsuccessful row offers its own next step without exposing provider details

#### Scenario: Retry

- **WHEN** the user cancels, changes the selection or retries
- **THEN** the client discards prior results and late replies and requires fresh review before another check

### Requirement: Copy a GitHub user code

WHILE GitHub device approval is pending, the system SHALL offer explicit copy and copy-and-open actions for the displayed user code in Account and interactive native setup. The system SHALL keep manual entry, cancellation and review available. The system SHALL report success only after the clipboard accepts the write. The system SHALL NOT copy automatically, read or clear the clipboard or put codes in URLs or command arguments.

#### Scenario: Copy only

- **WHEN** the User selects Copy code or presses C in the terminal
- **THEN** the client requests one clipboard write of the displayed user code and stays on the prompt without opening a page

#### Scenario: Copy and open

- **WHEN** the User selects Copy code and open GitHub or presses O in the terminal and copying succeeds
- **THEN** the client requests https://github.com/login/device in a separate browser tab or the system browser and keeps the initiating view available

#### Scenario: Clipboard unavailable

- **WHEN** the clipboard is unavailable or refuses a write
- **THEN** the client gives manual entry guidance without claiming success or opening GitHub automatically

#### Scenario: Approval ends during copying

- **WHEN** a pending web clipboard request finishes after the prompt is retired
- **THEN** the response does not open GitHub or change a later prompt

### Requirement: Starting an Account

WHEN a user sets up or updates their personal Account, the system SHALL let the user start with an OS login or a verified external system login such as GitHub without requiring a password or an invitation.

#### Scenario: Start with an OS login offline

- **WHEN** a user starts a new personal instance with no network connection
- **THEN** the Account starts with the local OS login and works offline immediately

#### Scenario: Start with an external system login

- **WHEN** a user starts their Account by verifying a GitHub login through device approval, a personal access token, or the active GitHub CLI login
- **THEN** the system links the verified external system account to the Account without requiring a directory Individual or password

### Requirement: Individual of an Account

WHEN a user selects or changes the Individual of their Account, the system SHALL show the directory record for review and SHALL save the choice only after a separate confirmation. The system SHALL NOT select an Individual from a name or a login.

#### Scenario: Select an Individual without GitHub

- **WHEN** a user whose Account has no verified external identity selects an existing Individual and confirms the choice
- **THEN** the Account names that Individual after a restart and the directory record is unchanged

#### Scenario: Change the Individual

- **WHEN** a user confirms a different Individual for an Account that has two GitHub links
- **THEN** the Account names the new Individual, keeps both links, and leaves both directory records unchanged

### Requirement: Identities of an Account

WHEN an Account exists, the system SHALL let the user link or remove verified external identities on that Account. It SHALL record each link and each removal in the Account history without secrets.

#### Scenario: Add a GitHub link after an offline start

- **WHEN** a user who started offline with an OS login verifies and confirms a GitHub account
- **THEN** the same Account keeps its earlier setup choices and has the verified GitHub identity across restart

#### Scenario: Record sanitized Account history

- **WHEN** a user links or unlinks an external account
- **THEN** the private Account history records the actor, action, outcome, and time without recording tokens, device codes, or session keys
