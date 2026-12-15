# app/workflow-ledger Specification

## Purpose

Trace a product idea from discovery through refinement, delivery and feedback. A campaign can deliver one revision while the product team continues to refine a later revision.

## Requirements

### Requirement: Intent before delivery
WHEN a user records discovery, refinement, a decision, deferral or withdrawal, the ledger SHALL retain the stable intent identity, revision, producer, time, source reference and approved rationale without requiring a branch, change or live run.

#### Scenario: Deferred idea
- **WHEN** a researcher records an idea and later defers it with a reason
- **THEN** the history shows both facts and no delivery run is created

#### Scenario: Refinement
- **WHEN** a team replaces a draft with a new revision
- **THEN** the earlier revision remains addressable and the history identifies the revision it preceded

### Requirement: Ready handoff
WHEN a user offers an intent revision for delivery, the ledger SHALL require the current Ready revision and evidence for the applicable workflow gate and bind the decision to the exact source digest and workflow digest.

#### Scenario: Changed input
- **WHEN** a user requests handoff for revision 3 after revision 4 replaces it
- **THEN** the ledger refuses stale evidence and records no new handoff

#### Scenario: Failed gate
- **WHEN** a Ready document lacks evidence for a required gate
- **THEN** the user receives the unmet condition and cannot establish a handoff through the ledger

#### Scenario: Delivery starts
- **WHEN** a change takes revision 3 and the author later refines revision 4
- **THEN** the change still refers to revision 3 and revision 4 requires its own readiness decision

### Requirement: Independent relationships
WHEN a user links an effort, work item, run, intent revision or artifact, the ledger SHALL retain typed, project-qualified identities and relationship history without altering the live run hierarchy.

#### Scenario: Overlapping groups
- **WHEN** one campaign change contributes to an epic, a sprint, a spree and a feature push
- **THEN** each group can find that change and its run has only its original execution parent

#### Scenario: Two repositories
- **WHEN** pull request 12 in each of two repositories contributes to one effort
- **THEN** both references remain distinct and removing one link preserves its earlier history

#### Scenario: Another attempt
- **WHEN** a team starts a second run of a campaign
- **THEN** the campaign retains both run identities and outcomes

### Requirement: Source authority
WHEN the ledger records a delivery or outcome observation, the system SHALL identify the source, source revision and observation time, suppress repeated identical facts and preserve corrections and subsequent feedback.

#### Scenario: Release and feedback
- **WHEN** a merged pull request appears twice and a release later produces a new discovery
- **THEN** the report counts one merge and links the discovery to its originating release and intent revision

#### Scenario: Disagreement
- **WHEN** a recorded merge claim conflicts with current forge evidence
- **THEN** the report exposes the discrepancy without changing forge status or authorizing a gate

### Requirement: Explicit publication
WHEN a user requests publication, the system SHALL preview and publish only explicitly selected shareable fields to the configured workflow journal and distinguish local, pending, published and conflict results.

#### Scenario: Private run
- **WHEN** a local run contains a prompt, raw log, private path and a blocked action
- **THEN** none of those fields or the raw live run enter the preview or Git tree and the original remains outside Git

#### Scenario: Offline retry
- **WHEN** a user retries the same selected batch after losing connectivity
- **THEN** the batch stays pending until acknowledged and appears once on the shared branch

#### Scenario: Rejected reconciliation
- **WHEN** a second clone proposes an incompatible disposition of the same revision
- **THEN** both histories remain recoverable and the rejected decision stays out of shared reports

### Requirement: Opt-in access
WHEN a user reads ledger status or requests a portable report through the CLI, the system SHALL return project-scoped text or versioned JSON with source freshness and perform no implicit publication.

#### Scenario: Disabled journal
- **WHEN** a project has no shared journal configured
- **THEN** a local query leaves Git references, the factory ledger, live runs and forge records unchanged

#### Scenario: Unavailable adapter
- **WHEN** a target lacks a requested persistence adapter
- **THEN** the operation reports the unsupported capability without changing another store
