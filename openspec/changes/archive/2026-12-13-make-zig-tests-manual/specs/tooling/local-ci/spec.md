# Spec Delta

## MODIFIED Requirements

### Requirement: Full level
WHEN the level is `full`, the local CI proxy SHALL run each step of the jobs that `ci-ok` in `.github/workflows/ci.yml` needs, and of the workflows that those jobs call, that the coverage table marks as a check.

#### Scenario: Jobs that run locally
- **WHEN** a user runs `mise run ci:local -- --level full`
- **THEN** the proxy runs the mise steps of the jobs `lint`, `build`, `build-portable`, `test`, `test-portable`, `test-scripts`, `test-browser` and `test-rego-wasm`, and the check steps of `smoke-tests` and `site`

#### Scenario: Full level has the check level
- **WHEN** the tests of the proxy compare the levels
- **THEN** each task of the `check` level is the task of a step of the `full` level

#### Scenario: Manual compiler diagnostic
- **WHEN** a user selects the wave, check or full level
- **THEN** the plan includes the normal native tests and omits `test:native-zig`
- **AND** the user can still request the alternate compiler explicitly with `mise run test:native-zig`
