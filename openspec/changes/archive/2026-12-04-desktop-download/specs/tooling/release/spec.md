# Spec Delta

## ADDED Requirements

### Requirement: Release files of the desktop app
WHEN the Release workflow releases a version, the GitHub release SHALL have `desktop.json` and the archives of the app and of the engine for each platform of the app. The workflow SHALL NOT mark the release as complete without one of these files.

#### Scenario: One build fails
- **WHEN** the build of the app for `darwin-arm64` fails
- **THEN** the workflow creates no release, and "Re-run failed jobs" continues the release after the cause is gone

#### Scenario: Release without the app
- **WHEN** the GitHub release of the newest version has no `desktop.json`
- **THEN** `mise run release:status` fails and names the file

### Requirement: Check of the desktop app before a release
WHEN the files of the desktop app are built, the workflow SHALL install the app of each platform from these files with the command of the release, on a machine that did not build it, and SHALL check that the server of the app answers with the version of the release. IF a check fails, THEN the workflow SHALL publish nothing.

#### Scenario: File that is missing in an archive
- **WHEN** an archive of the app does not have its program
- **THEN** the check of this platform fails, and the workflow publishes nothing

### Requirement: Command that can make an encrypted connection
The command in the release archive of each platform of the app SHALL make encrypted connections to GitHub. WHEN the release files are built, the workflow SHALL check this with a request to GitHub from the command of each of these platforms. IF a check fails, THEN the workflow SHALL publish nothing.

#### Scenario: Command that cannot load OpenSSL
- **WHEN** `mission-control-linux-x64.tar.gz` has a static command, which cannot load OpenSSL
- **THEN** the check of `linux-x64` fails, and the workflow publishes nothing

### Requirement: Commands for Linux x64
WHEN the Release workflow releases a version, the GitHub release SHALL have `mission-control-linux-x64.tar.gz` with a command for glibc 2.31 and later, and `mission-control-linux-x64-musl.tar.gz` with a static command.

#### Scenario: Linux without glibc
- **WHEN** a user starts the command of `mission-control-linux-x64-musl.tar.gz` on Alpine
- **THEN** the command starts, and needs no library of the system

### Requirement: Desktop builds of a pull request
WHEN a pull request changes the desktop app, its installation or the release files, the workflow SHALL build and check the app of each platform, and SHALL publish nothing.

#### Scenario: Change of the docs
- **WHEN** a pull request changes only files in `docs/`
- **THEN** the workflow does not build the app
