# app/improvement-plans Specification

## Purpose

Turn evidence into claims a person can review and use accepted learnings to draft a plan in a live workflow.

## Requirements

### Requirement: Proposals with citations

WHEN a configured pattern reaches its threshold, an agent proposes a claim or a person groups evidence, the server SHALL create a pending learning only with accessible supporting observations and its origin.

#### Scenario: Count distinct attempts

- **WHEN** a rule requires two failures and one failure is replayed
- **THEN** the rule waits for a second distinct failure

#### Scenario: Agent citation

- **WHEN** an agent cites an observation outside the permitted selection
- **THEN** the server refuses the proposal without disclosing that observation

### Requirement: Human review

WHEN an authorized person reviews a learning, the server SHALL show the cited evidence and support refinement, merging, dismissal and explicit acceptance of the reviewed revision with decision history.

#### Scenario: Manual claim

- **WHEN** the author saves a conclusion
- **THEN** the proposal stays pending until a person explicitly accepts it

#### Scenario: Merged claims

- **WHEN** a reviewer combines two proposals
- **THEN** the new pending claim retains both histories and their distinct citations

#### Scenario: Changed claim

- **WHEN** the claim changes after review begins
- **THEN** the earlier decision cannot accept the new revision

#### Scenario: Dismissal

- **WHEN** a reviewer dismisses a proposal
- **THEN** a replay does not undo dismissal or allow its use in a plan

### Requirement: Two ways to start a run

WHEN a plan starts from accepted learnings, the server SHALL create a visible improvement workflow run either under the active lifecycle Improve stage or independently for a valid target, with the same dashboard, trigger and decision behavior.

#### Scenario: Child run

- **WHEN** a person starts a plan in the active Improve stage
- **THEN** the plan links to that parent and stage

#### Scenario: Independent run

- **WHEN** a person selects evidence from two completed runs in the project
- **THEN** the plan starts without a parent and both source runs stay closed

#### Scenario: Stale parent

- **WHEN** the parent leaves Improve before submission
- **THEN** the server refuses the child start without silently switching modes

### Requirement: Drafts have no authority

WHEN a person drafts a plan, asks an agent to draft it or configures a trigger to start a draft in either mode, the server SHALL require current access and accepted learning revisions and produce only a draft with its origin, proposed change and measure.

#### Scenario: Trigger replay

- **WHEN** a trigger repeats the same request after restart
- **THEN** one draft exists and no trial starts

#### Scenario: Human boundary

- **WHEN** a pre-authorized trigger or agent requests trial approval
- **THEN** the server refuses and leaves the decision to a human owner

#### Scenario: Incomplete evidence

- **WHEN** a selected learning is pending or its evidence is no longer accessible
- **THEN** drafting stops before any agent receives the data
