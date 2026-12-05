# Spec Delta

## MODIFIED Requirements

### Requirement: Desktop builds of a pull request
WHEN a pull request changes the desktop app, its installation or the release files, the workflow SHALL build and check the app of each platform one time for each different code of the pull request (see `tooling/ci`), and SHALL publish nothing.

#### Scenario: Change of the docs
- **WHEN** a pull request changes only files in `docs/`
- **THEN** the workflow does not build the app

#### Scenario: Same code again
- **WHEN** the builds and the checks of the app passed for a pull request, and the next push only ticks a task
- **THEN** the workflow does not build the app again
