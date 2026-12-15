# Spec Delta

## ADDED Requirements

### Requirement: Retain the verified workflow for a live run

WHEN a run starts or adopts a workflow revision, the server SHALL retain the verified resolved definition for its pin so later source changes and restarts preserve its ability to advance under current permissions.

#### Scenario: Existing parent across an upgrade

- **WHEN** a parent started before Improve declared a child and the server restarts with the new pack
- **THEN** the parent can advance under its original verified definition and cannot implicitly start the new child

#### Scenario: Missing legacy definition

- **WHEN** a legacy run has no saved definition and no available definition matches its digest
- **THEN** the server refuses advancement with a reason and recovery guidance and preserves the original pin
