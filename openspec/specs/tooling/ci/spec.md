# tooling/ci Specification

## Purpose
Give each change the checks that can find a fault in it, so that a change of only the requirements gets a result in minutes and a change of the code always gets the full tests before a merge. A merge needs only results that the change can control, and a release needs the results of each system.

The requirement files are `openspec/changes/`, `openspec/specs/` and `openspec/ears.yaml`. Each other file of the repository is a code file, also a guide or a workflow.

## Requirements

### Requirement: Change of only requirements
WHEN a pull request or a push to `main` changes only requirement files, the CI workflow SHALL run the lint, validate and requirement checks, and SHALL skip each other job.

#### Scenario: Archive of a change
- **WHEN** a pull request moves a folder from `openspec/changes/` to `openspec/changes/archive/` and updates `openspec/specs/`
- **THEN** the lint job runs, no build or test job runs, and `ci-ok` passes

#### Scenario: Requirement and code
- **WHEN** a pull request changes `openspec/specs/cli/launch/spec.md` and `apps/cli/main.mbt`
- **THEN** every job runs

#### Scenario: Schema of the proposals
- **WHEN** a pull request changes only `openspec/schemas/mission-control/schema.yaml`
- **THEN** every job runs

#### Scenario: File that leaves the code
- **WHEN** a pull request moves `docs/guides/desktop.md` to `openspec/specs/desktop.md`
- **THEN** every job runs

### Requirement: Code that already passed
WHEN a pull request comes from a branch of this repository, and the code files of its run are the same as in an earlier run of the same pull request that passed, the CI workflow SHALL run the lint, validate and requirement checks, and SHALL skip each other job that has a passed result for this code.

#### Scenario: Task tick after a full run
- **WHEN** the full CI passed for a code pull request, and the next push only ticks a task in `tasks.md`
- **THEN** no build or test job runs, and `ci-ok` passes

#### Scenario: Task tick after a failure
- **WHEN** a test job failed for a code pull request, and the next push only ticks a task
- **THEN** every job runs

#### Scenario: Main moved
- **WHEN** the full CI passed for a code pull request, other code was merged into `main`, and the next push only ticks a task
- **THEN** every job runs, because the merged code is different

### Requirement: Unknown scope
IF the CI workflow cannot find the changed files or a safe earlier result, THEN the CI workflow SHALL run every job.

#### Scenario: First push of a branch
- **WHEN** the commit before a push to `main` is not in the history
- **THEN** every job runs

#### Scenario: Pull request from a fork
- **WHEN** the full CI passed for a pull request from a fork that changes code, and the next push only ticks a task
- **THEN** every job runs, because an earlier run of a fork is no safe evidence

#### Scenario: Merge group
- **WHEN** the CI workflow runs for a merge group
- **THEN** every job runs

#### Scenario: Run by hand
- **WHEN** a person starts the CI workflow by hand
- **THEN** every job runs

### Requirement: Requirement checks
The CI workflow SHALL validate all OpenSpec changes and specs in strict mode in each run, and SHALL run the acceptance tests that read the `openspec/` tree of the repository in each run.

#### Scenario: Requirement without a scenario
- **WHEN** a pull request adds a requirement without a scenario
- **THEN** the lint job fails, and `ci-ok` fails

#### Scenario: Requirement not in EARS form
- **WHEN** a pull request changes only requirement files, and one requirement sentence is not in EARS form
- **THEN** the lint job fails, and `ci-ok` fails

### Requirement: Only a complete result counts
The CI workflow SHALL record the code of a pull request run as passed only when every job that `ci-ok` needs passed, and SHALL record the macOS smoke tests separately, only when they passed.

#### Scenario: No Windows machine
- **WHEN** GitHub cancels the launch job on Windows because no machine is free, and the next push only ticks a task
- **THEN** every job that `ci-ok` needs runs, because the earlier result is not complete

#### Scenario: No macOS machine
- **WHEN** every job that `ci-ok` needs passed, GitHub cancels a macOS job because no machine is free, and the next push only ticks a task
- **THEN** the macOS smoke tests run again, and no other build or test job runs

#### Scenario: Cancelled run
- **WHEN** a new push cancels a run
- **THEN** the cancelled run does not count as an earlier result

### Requirement: Result of ci-ok
The check `ci-ok` SHALL fail when a CI job fails or is cancelled, and SHALL NOT include the smoke tests on macOS.

#### Scenario: Failure on Windows
- **WHEN** a launch scenario fails on Windows
- **THEN** `ci-ok` fails and names the group of the smoke tests

#### Scenario: No macOS machine for a merge
- **WHEN** GitHub has no macOS machine, and each other job passed
- **THEN** `ci-ok` passes, and it does not wait for the macOS jobs

#### Scenario: Failure on macOS
- **WHEN** a launch scenario fails on macOS, and each other job passed
- **THEN** `ci-ok` passes, and the check of the macOS smoke tests is red in the pull request

### Requirement: Merge into main
The repository SHALL accept a change of `main` only when `ci-ok` passed for it. WHERE an administrator merges a pull request, the repository SHALL allow the merge without `ci-ok`.

#### Scenario: Failed test
- **WHEN** `ci-ok` failed for a pull request, and a person without the administrator role merges it
- **THEN** GitHub refuses the merge

#### Scenario: Decision of an administrator
- **WHEN** GitHub cancels the Windows jobs because no machine is free, and an administrator chooses to merge without the rule
- **THEN** GitHub merges the pull request

#### Scenario: Direct push
- **WHEN** a person pushes a new commit directly to `main`
- **THEN** GitHub refuses the push

### Requirement: Release dry run of the same code
WHEN a pull request comes from a branch of this repository, and the code files of its run are the same as in an earlier Release dry run of the same pull request that passed, the Release workflow SHALL run only its plan job.

#### Scenario: Task tick after a dry run
- **WHEN** the dry run passed for a pull request that changes `scripts/dist.mbtx`, and the next push only ticks a task
- **THEN** the workflow builds no binary and no desktop app

#### Scenario: Real release
- **WHEN** the version changes on `main`
- **THEN** every job of the Release workflow runs, also when a dry run passed before

### Requirement: Smoke tests before a release
WHEN the Release workflow releases a version, the Release workflow SHALL publish only after the smoke tests passed on macOS and Windows.

#### Scenario: Fault on macOS that was merged
- **WHEN** a pull request was merged with a failed launch scenario on macOS, and the next release starts
- **THEN** the smoke tests fail, and the workflow publishes no module and creates no GitHub release

#### Scenario: No macOS machine for a release
- **WHEN** GitHub cancels the macOS smoke tests of a release, and a person runs the failed jobs again
- **THEN** the release continues after they pass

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
