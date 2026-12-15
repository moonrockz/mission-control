# app/workflow-promotion Specification

## Purpose

Make a reviewed workflow change permanent after merge and protect the revisions of runs already in progress.

## Requirements

### Requirement: Promotion review

WHEN an owner considers promotion, the server SHALL show the trial comparison, proposed source change, affected revisions, eligible automatic transitions, other runs and conflicts before collecting a separate human owner approval.

#### Scenario: Review before consent

- **WHEN** A matches and B changed revision
- **THEN** the owner sees A as eligible and the reason B cannot move automatically

#### Scenario: Independent decision

- **WHEN** the change has only trial approval
- **THEN** the server cannot promote it

### Requirement: Verified merge

WHEN the approved workflow change passes human review and merges into its authoritative source, the server SHALL verify the merged change against the approval and resolve the promoted revision for new runs.

#### Scenario: Pending change

- **WHEN** the owner approves an open change request
- **THEN** the source remains unchanged by the trial and the original deadline still applies

#### Scenario: Different content

- **WHEN** the merged change differs from the approved change
- **THEN** the server reports a mismatch and performs no automatic transition under that approval

#### Scenario: Superseded merge

- **WHEN** a merge notification arrives after a revert or the source changes before an adoption
- **THEN** the server checks the current effective workflow, records a superseded result for a mismatch and leaves participants subject to rollback

#### Scenario: New run

- **WHEN** a new run resolves the workflow after verified merge
- **THEN** the run starts on the promoted revision without a separate adoption decision

### Requirement: Automatic transition

WHEN the server confirms a matching promotion, the server SHALL transition each still active trial participant without a second adoption decision only if the change matches the trial exactly and the current effective source, authority, compatibility and the reviewed run revision still permit it.

#### Scenario: Eligible participant

- **WHEN** the exact trial change merges while A still matches the preview
- **THEN** A moves directly to the promoted revision once and later trial expiry leaves it intact

#### Scenario: Race with expiry

- **WHEN** rollback takes effect before merge confirmation
- **THEN** the former participant stays on its restored revision and is eligible only for selective adoption

### Requirement: Selective adoption

WHEN an authorized person previews and selects existing runs for adoption, the server SHALL apply the promoted revision only to those selected runs that still pass the current effective source, preview revision, compatibility and current permission checks.

#### Scenario: Selection

- **WHEN** C and D are eligible and only C is selected
- **THEN** C adopts and D stays pinned

#### Scenario: Restart with a prior pin

- **WHEN** an unselected run resumes after the promoted definition changes the workflow structure
- **THEN** it can advance using its verified original definition and current permissions

#### Scenario: Stale preview

- **WHEN** C changes revision after preview
- **THEN** C is skipped and the server requests a fresh preview

### Requirement: Individual outcomes

WHEN the server evaluates a run for transition or adoption, the server SHALL record the decision, actor, revisions, result and reason for that run and preserve the rollback deadline for participants that did not transition.

#### Scenario: Mixed results

- **WHEN** A qualifies but permission for B was revoked
- **THEN** A moves once, B is skipped with a safe reason and B rolls back at expiry

#### Scenario: Recovery

- **WHEN** the server restarts after committing A but before checking B
- **THEN** A keeps one transition and the server rechecks B against current conditions
