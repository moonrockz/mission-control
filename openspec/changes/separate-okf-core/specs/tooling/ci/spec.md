## MODIFIED Requirements

### Requirement: Knowledge commands in the smoke tests on Windows
WHEN the smoke tests run on Windows, the CI workflow SHALL run the launch scenarios of the `kb` commands with the real command in the native and the wasm forms, and the tests of the file system stores of `moonrockz/mission-control-knowledge` on the native target.

#### Scenario: Launch scenario of kb validate on Windows
- **WHEN** a pull request breaks the read of a drive path by `mission-control kb validate`
- **THEN** the launch job of the smoke tests on Windows fails, and `ci-ok` fails

#### Scenario: Machine store on Windows
- **WHEN** a pull request breaks the machine store for the layout of Windows drives
- **THEN** the smoke tests on Windows fail in the tests of the file system stores
