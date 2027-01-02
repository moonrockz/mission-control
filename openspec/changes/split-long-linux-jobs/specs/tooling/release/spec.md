# Spec Delta

## ADDED Requirements

### Requirement: Split CI job in a release plan
WHEN the release plan reads a run of `ci.yml` for the candidate, the release plan SHALL count a split job, such as `Test (native)` or `Test browser (chromium, webkit, firefox)`, as passed only when the run has each part of that job and each part succeeded.

#### Scenario: One browser is missing
- **WHEN** the run has a success for Chromium and WebKit, and no result for Firefox
- **THEN** the plan does not use that run for `test-browser`, and the Release workflow runs all three browsers

#### Scenario: All parts passed
- **WHEN** each part of `Test (native)` and of the browser job succeeded, with each other Linux job and `ci-ok`
- **THEN** the plan uses that run for `validate` and for `test-browser`
