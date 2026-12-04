## ADDED Requirements

### Requirement: Command for Windows on ARM
WHEN the Release workflow releases a version after 0.6.0, the GitHub release SHALL have `mission-control-windows-arm64.zip` with a command that starts on Windows on ARM. WHEN the release files are built, the workflow SHALL start this command on a machine with Windows on ARM. IF the command does not start, THEN the workflow SHALL publish nothing.

#### Scenario: Installation with mise
- **WHEN** a user on Windows on ARM runs `mise use -g github:moonrockz/mission-control`
- **THEN** mise installs `mission-control-windows-arm64.zip`, and `mission-control version` gives the version of the release

#### Scenario: Release before this file
- **WHEN** a maintainer runs `mise run release:status` and the newest release is v0.6.0
- **THEN** the check does not ask for `mission-control-windows-arm64.zip`
