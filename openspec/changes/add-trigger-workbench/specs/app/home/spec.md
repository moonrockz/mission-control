# Spec Delta

## MODIFIED Requirements

### Requirement: Action items panel
The Today view SHALL show the panel `Action items` with one item per open non-draft pull request, active `Stuck` or `Off plan` run and distinct open trigger request on an active run. The UI SHALL keep the single `Open` control for a pull request on its host and `Show` for a run in Delivery. The UI SHALL show permitted decision controls and a link to the run for each trigger request.

#### Scenario: Pull request to review
- **WHEN** the open pull request #121 is not a draft
- **THEN** the panel has a review item for #121 with the control `Open`

#### Scenario: Pull request of a branch that is not fetched
- **WHEN** the open pull request #130 is not a draft and no run has its branch
- **THEN** the panel has a review item for #130

#### Scenario: Stuck change
- **WHEN** the run `add-factory-situation-ledger` has the health `Stuck`
- **THEN** the panel has an item that says it is done and not archived, with the control `Show`

#### Scenario: Waiting for an owner
- **WHEN** the owner opens Today with one pending approval on an active run
- **THEN** the panel offers review, approve and reject for that request and counts it once

## ADDED Requirements

### Requirement: Trigger results in Today
WHEN an active run has a trigger result, the UI SHALL show its latest verdict or notice with the run and list open approvals, questions, scope decisions, overdue work, missing artifacts and failures needing intervention as action items. The UI SHALL remove resolved requests from the count and keep their history accessible in Delivery.

#### Scenario: Continue
- **WHEN** the delivery manager returns continue
- **THEN** Today shows the verdict without another action item

#### Scenario: Answer in a terminal
- **WHEN** an owner answers a question in the CLI and Today refreshes
- **THEN** the question leaves the pending count and the run history shows the answer

#### Scenario: Parked question
- **WHEN** a run with a pending question becomes parked
- **THEN** Today excludes the question from both the panel and count and authorized users can still open its history in Delivery
