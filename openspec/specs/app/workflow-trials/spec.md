# app/workflow-trials Specification

## Purpose

Let a human owner test a workflow change on selected runs for a limited time and restore prior behavior without losing completed work.

## Requirements

### Requirement: Approval of an exact trial

WHEN a trial is requested, the server SHALL require explicit human owner approval of the exact plan revision, change, selected eligible runs and their revisions, duration, end time and baseline before activation.

#### Scenario: Changed proposal

- **WHEN** the change, selected runs or duration differs from the approved proposal
- **THEN** the change stays inactive pending fresh review and approval

#### Scenario: Stale selection

- **WHEN** a selected run changes revision or becomes ineligible before activation
- **THEN** the server refuses activation and requests an updated selection

#### Scenario: No implicit approval

- **WHEN** an agent submits a plan with an accepted learning
- **THEN** no trial starts

### Requirement: Existing workflow controls

WHEN a trial change is previewed or activated, the server SHALL enforce workflow layer restrictions and reject protected overrides and authority expansion even with owner approval.

#### Scenario: Protected trigger

- **WHEN** a workspace trial attempts to replace a protected rule
- **THEN** the original rule stays effective and no trial action starts

### Requirement: Isolated execution

WHILE a trial is active, the server SHALL apply its change only to selected runs from the approved start inclusive to the end exclusive and preserve the source definition and each original configuration.

#### Scenario: Approved interval

- **WHEN** the owner approves a two-hour trial at 09:00 for 10:00 through 12:00
- **THEN** the original configuration applies before 10:00, the trial can activate at 10:00 and the trial cannot dispatch at 12:00

#### Scenario: Different runs

- **WHEN** A and B participate and C uses the same workflow
- **THEN** only A and B use the temporary change and the workflow file is unchanged

#### Scenario: Conflict

- **WHEN** a second trial would overwrite a participant's active change
- **THEN** the server prevents the conflict and identifies the affected selection

### Requirement: Comparable results

WHEN the owner inspects a trial, the server SHALL compare results with the recorded baseline using the same measure and show the period, sample size, evidence and gaps.

#### Scenario: Insufficient observations

- **WHEN** a participant has no completed checks
- **THEN** the comparison shows missing evidence instead of an improvement

### Requirement: Immediate rollback

WHEN an owner cancels a trial or the deadline is reached, the server SHALL immediately restore each remaining participant's pre-trial configuration and prevent any queued trial action from starting, including during recovery.

#### Scenario: Expiry while offline

- **WHEN** the server restarts after the deadline with a queued issue request
- **THEN** the original configuration applies before use and the issue request never starts

#### Scenario: Cancellation

- **WHEN** a worker has reserved an action without starting it when cancellation takes effect
- **THEN** the reservation cannot start the action

#### Scenario: Partial promotion

- **WHEN** A has transitioned to a merged revision and B was skipped
- **THEN** expiry restores only B and preserves A's promoted revision

### Requirement: Effects in progress

WHEN rollback takes effect, the server SHALL let started actions finish safely, preserve completed work, external effects and history, and flag effects that need human attention.

#### Scenario: Late completion

- **WHEN** an issue creation already in progress succeeds after cancellation
- **THEN** the record includes the issue and its outcome and no automatic closure occurs

### Requirement: Separate compensation decisions

WHEN a compensating action is requested, the server SHALL require explicit human authorization specific to the action and effect and current permission at execution, and record the decision and result.

#### Scenario: Individual effects

- **WHEN** a person authorizes closing one of two issues
- **THEN** only the named issue can be closed and replay cannot close it twice

#### Scenario: Revoked authority

- **WHEN** an authorized compensation has not started when permission is withdrawn
- **THEN** the server blocks execution and records the reason
