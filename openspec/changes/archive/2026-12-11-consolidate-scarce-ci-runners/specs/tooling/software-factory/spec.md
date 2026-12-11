# Spec Delta

## ADDED Requirements

### Requirement: Scarce-runner testing and review discipline
The testing skill (`.agents/skills/test-director/`) SHALL direct contributors to keep OS-agnostic tests on Linux, limit `.github/actions/smoke-tests` to OS-dependent tests, and apply the minimal matching `ci:*` label on OS-specific pull requests. The code review skill (`.agents/skills/code-review/SKILL.md`) SHALL require reviewers to flag scarce-runner budget violations and OS-agnostic smoke tests.

#### Scenario: Pull request touching OS-specific code
- **WHEN** an agent prepares a pull request that changes `apps/desktop-host/` or process-launch code and reads `.agents/skills/test-director/references/strict-mode.md`
- **THEN** the guidance instructs the agent to run local cross-platform checks and apply the minimal matching `ci:*` label on the pull request

#### Scenario: Code review of a workflow regression
- **WHEN** a reviewer checks a pull request that adds a separate `macos-latest` job or an OS-agnostic unit test to `.github/actions/smoke-tests` against `.agents/skills/code-review/SKILL.md`
- **THEN** the checklist flags the scarce-runner budget violation or non-platform smoke test as a finding

## MODIFIED Requirements

### Requirement: Cost of a pull request in CI
The guide SHALL state the CI runs that each pull request of the campaign flow causes: Linux-only default runs for its pushes and for the push to `main` after its merge, and optional non-Linux slices (`ci:windows`, `ci:macos`, `ci:binaries`, `ci:full`) selected by pull request labels with per-slice cache reuse on re-runs. The guide SHALL state that a requirements pull request that also changes a file that is not a requirement file gets a Linux code run.

#### Scenario: Wave with one push
- **WHEN** an integration pull request has code, carries no `ci:*` label, gets one push, and merges
- **THEN** the guide gives two Linux-only CI runs for it (one for the pull request and one for the push to `main`) and zero macOS or Windows runner acquisitions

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
- **THEN** the guide gives a full Linux run (plus any labeled slices) for that push

#### Scenario: Pull request from a fork
- **WHEN** a pull request with code comes from a fork, and a later push changes only a tick in `tasks.md`
- **THEN** the guide gives a full Linux run for that push

#### Scenario: Requirements pull request from a fork
- **WHEN** a pull request from a fork changes only `openspec/changes/`
- **THEN** the guide gives a light run for each push

#### Scenario: Requirements pull request with a guide
- **WHEN** a requirements pull request changes `openspec/changes/` and `SOFTWARE_FACTORY.md`
- **THEN** the guide gives a Linux code run for the pull request and a Linux code run for the push to `main`

#### Scenario: Requirements only
- **WHEN** a requirements pull request changes only `openspec/changes/`, `openspec/specs/` and `openspec/ears.yaml`
- **THEN** the guide gives a light run for each push and a light run for the push to `main`

### Requirement: Runs on other systems
The guide SHALL state that, in the campaign flow, a run of a check on a system of a user is an option and not a gate, unless the user asks for strict checks on each system. The guide SHALL state that such a run does not replace a CI job (except where an administrator explicitly invokes a release smoke override). The repository SHALL NOT name the machine of one user in a guide, a requirement or a script.

#### Scenario: Long queue for macOS
- **WHEN** the queue for a macOS machine is long, and a user has a macOS machine in a shared environment for agents
- **THEN** the agent can run the steps of `.github/actions/smoke-tests` on that machine, and says in the pull request which system and which commit it used

#### Scenario: Evidence and not a gate
- **WHEN** such a run passes on a macOS machine of a user
- **THEN** `ci-ok` is still the gate for the merge, and normal releases still require macOS and Windows smoke tests unless an administrator explicitly invokes `skip_macos_smoke` or `skip_windows_smoke`

#### Scenario: No name of a machine
- **WHEN** a contributor adds a system of one user to the guide
- **THEN** the text names the system, such as macOS, and not the machine
