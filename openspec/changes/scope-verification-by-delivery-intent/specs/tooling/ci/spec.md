## MODIFIED Requirements

### Requirement: Code that already passed

WHEN an eligible same-repository pull request has a complete prior pass for a selected slice with identical inputs, the CI workflow SHALL reuse that slice, run the always-on validators and run each newly required or invalidated check. The workflow SHALL exclude only proven independent inputs from a slice key.

#### Scenario: Task tick after a full run
- **WHEN** the full CI passed for a code pull request and the next push only ticks a task
- **THEN** no build or test job outside the always-on validators runs and `ci-ok` passes

#### Scenario: Task tick after a failure
- **WHEN** the Linux slice failed and the next push only ticks a task
- **THEN** the Linux slice runs again and separate valid passes remain eligible

#### Scenario: Main moved
- **WHEN** other code merged into main changes a slice input before a later push
- **THEN** the affected slice runs again against the combined tree

### Requirement: Unknown scope

IF the CI workflow cannot establish the change scope, THEN the CI workflow SHALL run the normal jobs selected for the event. WHEN the workflow proves a preparation or guide-only change, the workflow SHALL select its applicable checks independently of prior results. IF a selected check has no safe earlier result, THEN the workflow SHALL run it.

#### Scenario: First push of a branch
- **WHEN** the comparison commit for a push to main is missing
- **THEN** every Linux job runs

#### Scenario: Pull request from a fork
- **WHEN** a code pull request comes from a fork and the next push only ticks a task
- **THEN** every selected job runs without relying on earlier evidence

#### Scenario: Merge group
- **WHEN** the CI workflow runs for a merge group
- **THEN** every Linux job runs

#### Scenario: Run by hand
- **WHEN** a person starts the CI workflow by hand
- **THEN** every job matching the selected slices runs, with Linux as the default

#### Scenario: Mixed change without a prior pass
- **WHEN** a pull request with program and guide edits has no complete evidence for the program
- **THEN** normal program checks and applicable documentation checks run

## ADDED Requirements

### Requirement: Verified preparation changes

WHEN a same-repository pull request or push to main contains only approved guide prose or a verified version update and its release notes, the CI workflow SHALL run lint, validation and applicable documentation, version and packaging checks while skipping unrelated suites. The CI workflow SHALL require these selected checks for `ci-ok` and SHALL preserve explicitly requested platform coverage.

#### Scenario: Correcting one guide on a first push
- **WHEN** an author edits only a guide outside executable examples, generated inputs and fixtures
- **THEN** the site build, links and applicable documentation checks run without unrelated native, launch or extension tests

#### Scenario: A complete version change on a first push
- **WHEN** the changed manifests, sibling imports, source literals, snapshots and tutorial tags exactly match the release writer for one version and the release notes match that version
- **THEN** the version checks and affected version reporting, packaging and documentation checks run without a full platform rehearsal

#### Scenario: Incomplete or mixed preparation
- **WHEN** a version bump also changes a third-party dependency, executable expression, file mode, unrecognized path or unexpected source line
- **THEN** normal code coverage runs and any inconsistency in the versions remains a validation failure

#### Scenario: An untrusted or ambiguous comparison
- **WHEN** a fork proposes a version update, a required comparison is unavailable or the version writer changes
- **THEN** normal code coverage runs without a preparation exemption

#### Scenario: Publication after preparation
- **WHEN** a prepared revision becomes the actual release candidate
- **THEN** publication requires all existing release checks and cannot reuse a preparation result as release verification

### Requirement: Separate evidence for documentation

WHEN eligible prose changes after the same pull request has passed a code slice, the CI workflow SHALL check the changed documentation and reuse that slice only if all its other inputs are unchanged. The CI workflow SHALL keep a preparation or documentation pass separate from complete code slice records.

#### Scenario: Mixed branch with a subsequent prose correction
- **WHEN** a pull request still includes code in its merge diff but only eligible guide prose changed since the last complete Linux pass
- **THEN** the site checks run and the prior Linux result can cover the unchanged program

#### Scenario: Newly selected target
- **WHEN** a reviewer adds a Windows label after a Linux pass
- **THEN** the Linux pass cannot satisfy the requested Windows job

#### Scenario: Failed preparation
- **WHEN** a required documentation or version check fails, is cancelled or does not run
- **THEN** `ci-ok` fails and no complete slice record is saved
