# Spec Delta

## ADDED Requirements

### Requirement: Split CI job in the checks of a build
WHEN the fast-track workflow reads a run of `ci.yml`, the fast-track workflow SHALL report the check `Test (native)` as passed only when each of its parts succeeded in that run, and as failed when one of its parts failed. The workflow SHALL report each browser from the part of that browser only.

#### Scenario: One part of the native tests failed
- **WHEN** the part `modules` succeeded and the part `suites` failed in the same run
- **THEN** the release page names `Test (native)` as failed, for each order of the jobs in the answer of GitHub

#### Scenario: One browser failed
- **WHEN** the part `webkit` failed, and the parts `chromium` and `firefox` succeeded
- **THEN** the release page names `WebKit` as failed, and `Chromium` and `Firefox` as passed

#### Scenario: Cancelled part
- **WHEN** the part `suites` succeeded and the part `modules` was cancelled
- **THEN** the workflow does not report `Test (native)` as passed
