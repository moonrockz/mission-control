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
The strip SHALL show at its bottom an account item with the initials of the active profile. WHEN a user selects the account item, the UI SHALL show a menu with each profile, its source, the mark of the active profile, and a text that says that accounts are not ready.

#### Scenario: Initials
- **WHEN** the active profile is the `Git` profile `Mona Lisa`
- **THEN** the account item shows `ML` and has the accessible name `Account: Mona Lisa (Git)`

#### Scenario: Menu
- **WHEN** a user selects the account item
- **THEN** the menu lists the profiles with their sources and says that accounts are not ready

### Requirement: Choice of the active profile
WHEN a user selects a profile in the account menu, the UI SHALL make it the active profile and SHALL keep the choice for the next page of the same browser. WHERE the kept profile is not in the reply, the UI SHALL use the default profile.

#### Scenario: Choice survives a reload
- **WHEN** a user selects the `Local` profile and loads the page again
- **THEN** the account item shows the `Local` profile

#### Scenario: Kept profile is gone
- **WHEN** the kept profile is the `GitHub` profile and `gh` has no login now
- **THEN** the account item shows the default profile

### Requirement: Profile has no effect on data
WHILE profiles are a placeholder, the active profile SHALL NOT change the author of a comment, the runs, or another value that the server writes or derives.

#### Scenario: Comment author
- **WHEN** a user selects the `GitHub` profile and adds a comment
- **THEN** the author of the comment is the same as before the selection
