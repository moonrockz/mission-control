# Spec Delta

## ADDED Requirements

### Requirement: Parts of the native tests
WHEN the Linux jobs run, the CI workflow SHALL run the native tests in two parts on separate machines: the part `suites` with each test package under `tests/`, and the part `modules` with each other test package.

#### Scenario: New package
- **WHEN** a pull request adds the package `pkgs/server/new` with native tests to a module of the workspace
- **THEN** the part `modules` runs its tests, and the part `suites` does not

#### Scenario: Same tests as before
- **WHEN** both parts run for the same files as one run of `mise run test -- native`
- **THEN** the sum of the tests of both parts is the number of tests of that one run

#### Scenario: Memory of a machine
- **WHEN** a part builds and runs its test programs
- **THEN** it has the limit of two test jobs at the same time

### Requirement: Parts of the browser checks
WHEN the browser checks run in the Linux jobs, the CI workflow SHALL run the checks of each of Chromium, WebKit and Firefox on a separate machine, with the release `mission-control` command.

#### Scenario: Checks of one browser
- **WHEN** the part `webkit` runs
- **THEN** it runs the browser store checks, the UI checks, the policy modules and the two launch checks in WebKit, and no check in a different browser

#### Scenario: Independent change
- **WHEN** the change is independent of the browser suites
- **THEN** no part of `test-browser` runs, and the run is not a complete Linux pass

### Requirement: Complete parts
IF the parts that `.github/workflows/ci.yml` runs are not exactly the parts that the test script or the browser script knows, THEN the script tests SHALL fail and name the difference.

#### Scenario: Missing browser
- **WHEN** a change removes `firefox` from the parts of `test-browser`, and the browser script still has Firefox
- **THEN** the script tests fail and name `firefox`

#### Scenario: Part that is not used
- **WHEN** the steps of `test` do not give the part of the machine to the test command
- **THEN** the script tests fail

### Requirement: Failure of one part
WHEN one part of a split job fails, the CI workflow SHALL let the other parts finish, and `ci-ok` SHALL fail.

#### Scenario: Failure in Firefox
- **WHEN** a UI check fails only in Firefox
- **THEN** the parts `chromium` and `webkit` finish with their own results, and `ci-ok` fails and names `test-browser`

### Requirement: Split job in a complete Linux pass
The CI workflow SHALL count a split job as passed in the search for a pull request pass or for a direct pass only when the run has each part of that job and each part succeeded.

#### Scenario: Missing part
- **WHEN** the list of jobs of a run has the parts `chromium` and `webkit` with a success and has no part `firefox`
- **THEN** the run is not a complete Linux pass

#### Scenario: Skipped job
- **WHEN** GitHub lists a skipped split job one time, with a name that has no part
- **THEN** the run is not a complete Linux pass

### Requirement: One command for all parts
WHEN a person runs `mise run test` without a part, or `mise run test:browser` without an engine, the command SHALL run each part. IF a person gives a part or an engine that does not exist, THEN the command SHALL run no test, SHALL name the possible values, and SHALL end with the exit code 2.

#### Scenario: Full native tests
- **WHEN** a person runs `mise run test -- native`
- **THEN** the command runs the packages of `suites` and of `modules`

#### Scenario: Unknown engine
- **WHEN** a person runs `mise run test:browser -- --engine safari`
- **THEN** no browser starts, the message names `chromium`, `webkit` and `firefox`, and the exit code is 2
