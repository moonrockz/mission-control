# Spec Delta

## MODIFIED Requirements

### Requirement: Cost of a pull request in CI
The guide SHALL state the CI runs that each pull request of the campaign flow causes: Linux-only default runs for its pushes and for the push to `main` after its merge, and optional non-Linux slices (`ci:windows`, `ci:macos`, `ci:binaries`, `ci:full`) selected by pull request labels with per-slice cache reuse on re-runs. The guide SHALL state that a requirements pull request that also changes a file that is not a requirement file gets a Linux code run.

#### Scenario: Wave with one push
- **WHEN** an integration pull request has code, carries no `ci:*` label, gets one push, and merges
- **THEN** the guide gives two Linux-only CI runs for it (one for the pull request and one for the push to `main`) and zero macOS or Windows runner acquisitions

#### Scenario: Merge of an up-to-date pull request in reuse mode
- **WHEN** the reuse mode is `reuse` and the pull request pass is proven for the tree of the merge
- **THEN** the guide gives one Linux code run for the pull request and a run of only the lint job for the push to `main`

#### Scenario: Later push with the same code
- **WHEN** an integration pull request comes from a branch of this repository, a run of the pull request passed and saved its slice records, and a later push changes only a tick in `tasks.md`, so the code of the merge with `main` is the same
- **THEN** the guide gives a light run for that push

#### Scenario: Requirements merged into main
- **WHEN** the Linux run of an integration pull request passed, a change of only requirement files merged into `main`, and a later push changes only a tick in `tasks.md`
- **THEN** the guide gives a light run for that push, because the code of the merge did not change

#### Scenario: No record of the passed code
- **WHEN** a later push of an integration pull request changes only a tick in `tasks.md`, and CI has no record of a passed Linux run for that code in the pull request
- **THEN** the guide gives a Linux code run for that push

#### Scenario: macOS record
- **WHEN** a pull request has code that passed the Linux slice, and a contributor adds the label `ci:macos` and selects "Re-run all jobs"
- **THEN** the guide says that the scope planner reads the live label, reuses the passed Linux slice record, and runs only `smoke-tests-macos`

#### Scenario: Later push after main moved
- **WHEN** the run of an integration pull request passed, other code merged into `main`, and a later push changes only a tick in `tasks.md`
- **THEN** the guide applies Linux coverage to the combined change, including browser selection and any labeled slices

#### Scenario: Pull request from a fork
- **WHEN** a pull request with code comes from a fork, and a later push changes only a tick in `tasks.md`
- **THEN** the guide gives a full Linux run for that push

#### Scenario: Requirements pull request from a fork
- **WHEN** a pull request from a fork changes only `openspec/changes/`
- **THEN** the guide gives a light run for each push

#### Scenario: Requirements pull request with a guide
- **WHEN** a requirements pull request changes `openspec/changes/` and `SOFTWARE_FACTORY.md`
- **THEN** the guide gives a Linux code run for the pull request, and for the push to `main` a Linux code run or a proven pull request pass

#### Scenario: Requirements only
- **WHEN** a requirements pull request changes only `openspec/changes/`, `openspec/specs/` and `openspec/ears.yaml`
- **THEN** the guide gives a light run for each push and a light run for the push to `main`
