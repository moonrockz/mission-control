# Spec Delta

## MODIFIED Requirements

### Requirement: Explicit publication
WHEN a user requests publication, the system SHALL preview and publish only explicitly selected shareable fields under `wf/` streams to the configured state journal branch (defaulting to `__mission-control__`, while honoring an explicit legacy `[workflow_ledger].branch` such as `workflow-ledger`) and distinguish local, pending, published and conflict results.

#### Scenario: Private run
- **WHEN** a local run contains a prompt, raw log, private path and a blocked action
- **THEN** none of those fields or the raw live run enter the preview or Git tree and the original remains outside Git

#### Scenario: Offline retry
- **WHEN** a user retries the same selected batch after losing connectivity
- **THEN** the batch stays pending until acknowledged and appears once on the shared branch

#### Scenario: Rejected reconciliation
- **WHEN** a second clone proposes an incompatible disposition of the same revision
- **THEN** both histories remain recoverable and the rejected decision stays out of shared reports

#### Scenario: Default consolidated branch publication
- **WHEN** a repository enables `[state_store]` with default settings and confirms a workflow ledger publication preview
- **THEN** the shareable facts publish under `wf/` streams on `__mission-control__` without disturbing other namespaces

#### Scenario: Legacy explicit workflow-ledger branch preserved
- **WHEN** a repository explicitly sets `[workflow_ledger] enabled = true` and `branch = "workflow-ledger"` without configuring `[state_store]`
- **THEN** publication continues targeting `workflow-ledger` without silent migration
