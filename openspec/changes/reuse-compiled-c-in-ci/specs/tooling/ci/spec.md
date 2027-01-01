# Spec Delta

## ADDED Requirements

### Requirement: Reuse of compiled C
WHEN the job `build`, `test-browser` or `smoke-tests-linux` must compile a C file, and the compiler store has a result for the same inputs, the CI workflow SHALL use the stored result and SHALL NOT compile the file again.

#### Scenario: Change of only a test
- **WHEN** a pull request changes only `pkgs/server/agent_orientation_wbtest.mbt`, and the store has the result for the C of the release command
- **THEN** `build`, `test-browser` and `smoke-tests-linux` do not compile the C of the release command

#### Scenario: Change of the command
- **WHEN** a pull request changes the C of the release command
- **THEN** each of the three jobs compiles it, and the next run of that pull request with the same C reuses the result

### Requirement: Inputs of a stored result
The CI workflow SHALL use a stored result only when the C source, the content of each included header, the compiler options and the version that the compiler reports are equal to the inputs of that result.

#### Scenario: Moved line
- **WHEN** a source comment moves the lines of a MoonBit function, so that a line number in the C changes
- **THEN** the job compiles the C file

#### Scenario: Changed header
- **WHEN** the C source is equal and the content of an included header is different
- **THEN** the job compiles the C file

#### Scenario: Changed option
- **WHEN** the C source is equal and the optimization level is different
- **THEN** the job compiles the C file

#### Scenario: Update of the compiler
- **WHEN** the file `clang` is equal and `clang --version` reports a different package version
- **THEN** the job compiles the C file

### Requirement: Tests with a stored result
WHEN a job uses a stored result, the job SHALL make the C from the sources of its checkout, link its own program and run each test that it runs without the store.

#### Scenario: Browser job with a stored result
- **WHEN** `test-browser` uses the stored result for the release command
- **THEN** it links the command and runs every browser suite in the three engines

### Requirement: Compiler store that is not available
IF a job cannot install the store tool, restore the store, compile a test file through it or save it, THEN the job SHALL compile each C file without the store and run its tests, and SHALL write a warning.

#### Scenario: Download of the tool fails
- **WHEN** the download of the store tool fails in `test-browser`
- **THEN** the job writes a warning, compiles the command with `clang`, and its result is the result of its tests

#### Scenario: Folder without write access
- **WHEN** the store tool starts, but it cannot write to the folder of the store
- **THEN** the compile of the test file fails, the job writes a warning, and the job compiles with `clang`

#### Scenario: Save fails
- **WHEN** `build` passes and GitHub does not accept the saved store
- **THEN** `build` passes and writes a warning

#### Scenario: No store for the first run
- **WHEN** GitHub has no saved store
- **THEN** each job compiles the command, and `build` saves the store

#### Scenario: Job without the store
- **WHEN** the setup action installs the tools for the job `lint` or for a release job
- **THEN** it does not install the store tool

### Requirement: One writer of the compiler store
The CI workflow SHALL save the compiler store only in the job `build`, and only when that job compiled a C file that was not in the store. The store SHALL have a maximum size of 500 MB.

#### Scenario: All results reused
- **WHEN** `build` reused a stored result for each C file
- **THEN** it does not save the store

#### Scenario: Failure after the compile
- **WHEN** `build` compiled the command and a later package has a build error
- **THEN** `build` fails and still saves the store, so that the next push reuses the result for the command

### Requirement: Maximum age of a stored result
The CI workflow SHALL use a stored result only in the calendar week, in UTC, in which a job compiled it.

#### Scenario: First run of a week
- **WHEN** the first Linux run of a calendar week starts, and the store of the week before has a result for each C file
- **THEN** the three jobs compile the command, and `build` saves a store for the new week

#### Scenario: Pull request that is open for two weeks
- **WHEN** a pull request has its own store from the week before, and its C did not change
- **THEN** its first run in the new week does not read that store

### Requirement: Release builds without the compiler store
The workflows that build or verify release files SHALL compile without the compiler store.

#### Scenario: Release after a run with stored results
- **WHEN** the Release workflow builds the native binaries of a commit whose CI run used stored results
- **THEN** each binary build starts its C compiler for each C file

#### Scenario: Store in a file that a release workflow uses
- **WHEN** a contributor adds the compiler store to `.github/actions/fast-track-build`, which the fast-track workflow uses through `fast-track-target.yml`
- **THEN** `mise run test:scripts` fails and names the release workflow and the file

#### Scenario: Store on by default in the smoke tests
- **WHEN** a contributor changes the default of the store input of `.github/actions/smoke-tests` to on
- **THEN** `mise run test:scripts` fails

### Requirement: Visible use of the compiler store
WHEN a job with the compiler store ends its build, the job SHALL write the number of reused results, the number of new results, and if it compiled the release command, to the run summary.

#### Scenario: Maintainer looks for the reason of a long job
- **WHEN** a maintainer opens a run in which `test-browser` took 38 minutes
- **THEN** the summary shows that the job compiled the release command
