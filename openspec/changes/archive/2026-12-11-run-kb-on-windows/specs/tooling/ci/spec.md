# Spec Delta

## MODIFIED Requirements

### Requirement: Extension run before a release
WHEN the Release workflow has built the archives, the Release workflow SHALL run `mission-control kb validate` with the program of each archive for Linux, macOS and Windows, on a runner of the system of that archive, in a project whose rule pack has an extension classifier with a real module. The Release workflow SHALL publish only after each of these runs reported the findings that the facts of the module give.

#### Scenario: Program that does not run the module
- **WHEN** the program of the archive `darwin-arm64` reports `rego-classifier-failed` or `extension-unavailable` for the project of the check
- **THEN** the workflow publishes no module and creates no GitHub release

#### Scenario: Dry run of a pull request
- **WHEN** a pull request changes code, and its Release dry run builds the archives
- **THEN** the dry run runs the module with the program of each archive for Linux, macOS and Windows

#### Scenario: Archive for Windows
- **WHEN** the Release workflow has built the archive `windows-arm64`
- **THEN** the check of that archive runs `mission-control kb validate` on a Windows ARM64 runner, and the workflow publishes only after it reported the findings of the module

## ADDED Requirements

### Requirement: Knowledge commands in the smoke tests on Windows
WHEN the smoke tests run on Windows, the CI workflow SHALL run the launch scenarios of the `kb` commands with the real command in the native and the wasm forms, and the tests of the file system stores of `moonrockz/okf` on the native target.

#### Scenario: Launch scenario of kb validate on Windows
- **WHEN** a pull request breaks the read of a drive path by `mission-control kb validate`
- **THEN** the launch job of the smoke tests on Windows fails, and `ci-ok` fails

#### Scenario: Machine store on Windows
- **WHEN** a pull request breaks the machine store for the layout of Windows drives
- **THEN** the smoke tests on Windows fail in the tests of the file system stores
