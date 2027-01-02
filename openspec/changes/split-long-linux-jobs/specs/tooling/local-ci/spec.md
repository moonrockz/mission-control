# Spec Delta

## ADDED Requirements

### Requirement: Steps of a split job
WHERE a job that `ci-ok` needs has parts, the local CI proxy SHALL run the step of each part at the level `full`.

#### Scenario: Browser parts
- **WHEN** a user runs `mise run ci:local -- --level full`
- **THEN** the proxy runs the browser checks one time for each of Chromium, WebKit and Firefox

#### Scenario: New part in the workflow
- **WHEN** a change adds a part to the workflow and not to the coverage table
- **THEN** the coverage test of the proxy fails and names the step
