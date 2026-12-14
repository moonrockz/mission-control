## MODIFIED Requirements

### Requirement: Single full local gate

WHEN an author prepares a pull request, the testing guidance SHALL define Strict for landing as a review of applicable evidence, require the existing hooks and focused checks for affected behavior, and reserve the full local check for explicit requests or uncertain scope. The testing guidance SHALL preserve conditional checks for changed platforms and the required `ci-ok` result before merge.

#### Scenario: Complete Strict sequence
- **WHEN** the owner requests full local verification
- **THEN** the author uses `mise run check` once with the applicable conditional checks and records the outcome including failures

#### Scenario: Graduation to Strict
- **WHEN** an author finishes development in Focused or Rapid Prototyping mode
- **THEN** the author satisfies the existing test and review obligations for affected behavior and identifies the remaining checks that required CI will run

#### Scenario: Failed or invalidated check
- **WHEN** a check fails or relevant inputs change
- **THEN** the author reruns the affected checks and reports the original failure, retry scope and result separately

#### Scenario: Missing shared coverage
- **WHEN** a changed capability requires a test which no selected CI job covers
- **THEN** the author obtains that evidence locally or selects a CI job that runs the test before merging

## ADDED Requirements

### Requirement: Reuse of verification evidence

WHEN checking a delivery decision, the testing guidance SHALL require a successful result for the same check, target, environment, toolchain, options and complete relevant inputs. IF evidence is incomplete or its inputs cannot be established, THEN the testing guidance SHALL require the affected suite to run. The guidance SHALL distinguish local evidence from the results required by branch protection.

#### Scenario: Documentation edit after a successful native run
- **WHEN** an author corrects guide prose outside the inputs of the native suite
- **THEN** the author runs the documentation checks and retains the native result with its original revision and a reason for reuse

#### Scenario: Changes to a dependency
- **WHEN** the target branch changes a shared library consumed by two suites
- **THEN** both suites lose their prior evidence even if their own test files are unchanged

#### Scenario: Isolated retry
- **WHEN** an individual timed-out scenario passes under its original limits
- **THEN** the report distinguishes the isolated pass from a clean suite run and does not treat it as a complete CI cache record
