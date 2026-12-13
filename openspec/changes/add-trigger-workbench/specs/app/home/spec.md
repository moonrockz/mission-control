# Spec Delta

## MODIFIED Requirements

### Requirement: Action items panel
The Today view SHALL show connected work in `Action items` when `[work]` has sources and open non-draft pull requests otherwise. The panel SHALL also list each active `Stuck` or `Off plan` run and each distinct open trigger request on an active run. Each item SHALL have one primary control, `Open` or workspace navigation for work, `Show` for a run or `Review` for a request. The UI SHALL also offer permitted decisions and a run link for each trigger request.

#### Scenario: Pull request to review
- **WHEN** zero personal work sources are configured and the tracked open pull request #121 is not a draft
- **THEN** the panel has a review item for #121 with the control `Open` opening it on its host

#### Scenario: Pull request of a branch that is not fetched
- **WHEN** zero personal work sources are configured and the user requests repository activity and the open pull request #130 is not a draft and no run has its branch
- **THEN** the panel has a review item for #130 with the control `Open`

#### Scenario: Stuck change
- **WHEN** the run `add-factory-situation-ledger` has the health `Stuck`
- **THEN** the panel has an item that says it is done and not archived, with the control `Show` opening `Delivery` on that run

#### Scenario: Connected GitHub and Jira fixture queue with explicit deduplication
- **WHEN** `[work]` enables `github_assignments = true` and a `jira_fixture`, and a GitHub PR (`activity = "pull-request-review"`, `revision = <sha>`) matches a Jira item carrying an explicit link to that PR with the same `activity` and `revision` alongside a distinct Jira task
- **THEN** the panel counts the linked pair once while preserving both source links, shows the distinct Jira task separately, never falls back to unconfigured repository PRs, and offers one primary control per item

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
