# Spec Delta

## ADDED Requirements

### Requirement: Extension run before a release
WHEN the Release workflow has built the archives, the Release workflow SHALL run `mission-control kb validate` with the program of each archive for Linux and macOS, on a runner of the system of that archive, in a project whose rule pack has an extension classifier with a real module. The Release workflow SHALL publish only after each of these runs reported the findings that the facts of the module give.

#### Scenario: Program that does not run the module
- **WHEN** the program of the archive `darwin-arm64` reports `rego-classifier-failed` or `extension-unavailable` for the project of the check
- **THEN** the workflow publishes no module and creates no GitHub release

#### Scenario: Dry run of a pull request
- **WHEN** a pull request changes code, and its Release dry run builds the archives
- **THEN** the dry run runs the module with the program of each archive for Linux and macOS

#### Scenario: Archive for Windows
- **WHEN** the Release workflow has built the archive `windows-x64`
- **THEN** the check of that archive runs only `mission-control version` with its program
