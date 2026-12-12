# Spec Delta

## ADDED Requirements

### Requirement: Workflow packs of the delivery flows
The repository SHALL have one workflow pack for the standard flow, `.mission-control/workflows/standard-flow.yaml`, and one for the CI-optimized campaign flow, `.mission-control/workflows/ci-optimized-campaign-flow.yaml`. Each pack SHALL be a definition of `okf/workflow-packs` with tests. The task `mise run test` SHALL parse each of the two packs, SHALL merge it with no problem and SHALL run its tests.

#### Scenario: Pack test that fails
- **WHEN** a contributor removes the entry `proposal` from `requires` of the stage `propose` in `standard-flow.yaml`, and a test of the pack expects the status of that entry
- **THEN** `mise run test` fails and names the pack and the test

#### Scenario: Pack that does not parse
- **WHEN** a contributor gives a stage of `ci-optimized-campaign-flow.yaml` the identifier `Wave Gate`
- **THEN** `mise run test` fails and names the file, the line and the identifier

#### Scenario: Packs that pass
- **WHEN** a contributor runs `mise run test` with the two packs of the repository as they are
- **THEN** each pack parses, merges with no problem, and each of its tests passes

### Requirement: Guide and the workflow packs of the delivery flows
The guide SHALL name the two workflow packs of the delivery flows, and SHALL state that the guide wins when a pack and the guide disagree.

#### Scenario: Guide names the packs
- **WHEN** a reader opens `Delivery flows` in `SOFTWARE_FACTORY.md`
- **THEN** the guide names the two pack files and states that the guide wins when they disagree
