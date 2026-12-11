# Spec Delta

## MODIFIED Requirements

### Requirement: Scarce-runner testing and review discipline
The testing skill (`test-director`) with `.agents/factory/local.md` SHALL keep OS-agnostic tests on Linux, limit `.github/actions/smoke-tests` to OS-dependent tests, and apply the minimal `ci:*` label on OS-specific pull requests. The code review skill (`code-review`) with `.agents/factory/local.md` SHALL flag scarce-runner budget violations and OS-agnostic smoke tests.

#### Scenario: Pull request touching OS-specific code
- **WHEN** an agent prepares a pull request that changes `apps/desktop-host/` or process-launch code and reads `.agents/skills/test-director/references/strict-mode.md` and `.agents/factory/local.md`
- **THEN** the guidance instructs the agent to run local cross-platform checks and apply the minimal matching `ci:*` label on the pull request

#### Scenario: Code review of a workflow regression
- **WHEN** a reviewer checks a pull request that adds a separate `macos-latest` job or an OS-agnostic unit test to `.github/actions/smoke-tests` against `.agents/skills/code-review/SKILL.md` and `.agents/factory/local.md`
- **THEN** the checklist flags the scarce-runner budget violation or non-platform smoke test as a finding
