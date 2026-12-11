# Spec Delta

## ADDED Requirements

### Requirement: Local CI proxy in the guide
The guide SHALL name `mise run ci:local` in "Execution environments" as the command that runs the CI checks on a local machine, with its levels and its option for a Linux container. The guide SHALL state that a run of the proxy is evidence and does not replace a CI job or `ci-ok`.

#### Scenario: Agent without GitHub CI
- **WHEN** an agent reads "Execution environments" to run the CI checks without GitHub
- **THEN** it finds `mise run ci:local`, the levels `wave`, `check` and `full`, and the option `--linux`

#### Scenario: Evidence and not CI
- **WHEN** a full level run of the proxy passes
- **THEN** the guide still requires `ci-ok` for the merge of a pull request

### Requirement: Gate of a squash wave with the local CI proxy
WHEN the orchestrator of a CI-optimized campaign gates a squash wave, the guide SHALL tell it to run `mise run ci:local` on the integration branch, on the platform that runs the work. The guide SHALL state that the option `--linux` is optional, and SHALL tell the orchestrator to put the text report in the body of the squash commit and in the comment on the issue of the campaign.

#### Scenario: Squash wave on Windows
- **WHEN** the orchestrator runs on Windows and the wave level of the proxy passes
- **THEN** the orchestrator keeps the squash wave and puts the report, with the commit, the platform and the architecture, in the body of the squash commit and in the comment on the issue of the campaign

#### Scenario: No container runtime
- **WHEN** the orchestrator gives `--linux` and the report shows the Linux run as unavailable
- **THEN** the squash wave passes its gate on the result of the native run, and the record keeps the reason

### Requirement: Full level as optional evidence
The guide SHALL state that the `Strict` gate runs `mise run check`, which is the `check` level of the proxy. The guide SHALL state that `mise run ci:local -- --level full` is optional evidence before a pull request, and SHALL NOT make it a part of a gate.

#### Scenario: Final pull request of a campaign
- **WHEN** the orchestrator prepares the final pull request of a CI-optimized campaign
- **THEN** the gate is `Strict` with `mise run check`, and a full level run is evidence that the orchestrator can add to the description of the pull request
