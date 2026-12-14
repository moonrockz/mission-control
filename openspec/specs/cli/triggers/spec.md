# cli/triggers Specification

## Purpose

Give people and scripts the same view of trigger definitions, pending decisions and execution history as the web UI.

## Requirements

### Requirement: Shared operations
The CLI SHALL use the same server commands as the UI for `trigger list`, `show`, `history`, `evaluate`, `preview`, `save`, `adopt`, `pause`, `resume`, `grant` and `revoke`, `approval list`, `approve` and `reject`, and `action list`, `show` and `respond`. The server SHALL resolve each target within an explicit or unambiguous project and run scope.

#### Scenario: Ambiguous target
- **WHEN** a name refers to two runs and no run identifier selects one
- **THEN** the command reports the ambiguity without writing

#### Scenario: One decision
- **WHEN** a person rejects an approval through the CLI
- **THEN** the next UI read shows the same reason and no open request

#### Scenario: Owner response
- **WHEN** the user answers a delivery manager question
- **THEN** the answer is attached to the original item once and the worker rechecks authority before any follow-up

### Requirement: Evaluation preview
WHEN a user selects `trigger evaluate --dry-run`, the server SHALL evaluate a supplied sample or current observation and report the matched rule, conditions, proposed action, required permissions and reasons without dispatch, writes to run state, approvals, checkpoints or cooldowns.

#### Scenario: Simulated budget crossing
- **WHEN** a user supplies an Off plan event for a rule that needs approval
- **THEN** the preview explains the request and creates no action item

#### Scenario: Explicit evaluation
- **WHEN** a permitted user evaluates the real crossing without dry run
- **THEN** the usual deduplication, policy and audit rules apply

### Requirement: Review before write
WHEN a user previews a definition or adoption, the server SHALL validate the proposed rule, return a diff and describe the effect on runs and pending work. The server SHALL bind a write to the reviewed content, target, selection and current versions. The server SHALL refuse stale or unauthorized writes without overwriting unrelated edits.

#### Scenario: Concurrent edit
- **WHEN** a comment changes in the source pack between preview and save
- **THEN** the save request fails and preserves the other edit

#### Scenario: Unselected run
- **WHEN** a user attempts to add a run after reviewing the adoption
- **THEN** the server requests a new preview

#### Scenario: Save for future runs
- **WHEN** a user saves the reviewed change without adoption
- **THEN** the file changes, existing runs keep their revisions and no Git commit is made

### Requirement: Script results
The CLI SHALL provide readable text and versioned JSONL for trigger, approval and action commands, including stable references, safe reason codes and a nonzero exit for invalid input, refusal, conflict or unavailable service. The server SHALL return a stored result for the same caller, mutation ID and payload only with current read permission. The server SHALL refuse replay without that permission.

#### Scenario: Lost acknowledgement
- **WHEN** a client repeats the same approval after a connection failure
- **THEN** the same decision is returned and only one action is eligible

#### Scenario: Revoked between attempts
- **WHEN** a caller loses read permission before retrying an accepted approval
- **THEN** the server returns a safe refusal without the stored reply or another effect

#### Scenario: Reused request ID
- **WHEN** a client changes the payload of a previous mutation ID
- **THEN** the command reports a conflict and performs no new work
