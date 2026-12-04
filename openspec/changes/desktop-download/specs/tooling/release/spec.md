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

### Requirement: Desktop builds of a pull request
WHEN a pull request changes the desktop app, its installation or the release files, the workflow SHALL build and check the app of each platform, and SHALL publish nothing.

#### Scenario: Change of the docs
- **WHEN** a pull request changes only files in `docs/`
- **THEN** the workflow does not build the app
