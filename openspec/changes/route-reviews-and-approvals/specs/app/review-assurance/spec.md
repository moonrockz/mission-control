# app/review-assurance Specification

## Purpose

Route workflow review requests to the appropriate participants and determine which responses satisfy a workflow activity for a specific artifact revision.

## ADDED Requirements

### Requirement: Scoped RACI assignments and delegation
WHEN a workflow requests participation for an artifact and revision, the system SHALL resolve `Responsible`, `Accountable`, `Consulted`, and `Informed` rules against the participant directory, SHALL record the target, active delegation, policy version, and selection reason, and SHALL route any unresolved or emptied target to the workflow owner.

#### Scenario: Different responsibilities across product and engineering workflows
- **WHEN** one person is `Consulted` as designated contact for a team on PRD-12 revision `v3`, `Responsible` on engineering requirements ENG-27 revision `v2`, `Accountable` as component architect on ADR-08 revision `v4`, and `Informed` on published ADR-05
- **THEN** assignment resolution produces distinct requests for PRD-12 (`Advise`), ENG-27 (`ReviewVerdict`), and ADR-08 (`ExplicitApproval`) with their selection reasons, and records ADR-05 as a `NoticeOnly` entry with zero pending action

#### Scenario: Unresolved or emptied target escalates to workflow owner
- **WHEN** a review rule targets a team or organizational role whose active eligible set is empty
- **THEN** assignment resolution routes the request to `workflow_owner` and does not satisfy `AllMembers`, `AnyMember`, or `Quorum` with zero responses

### Requirement: Participation rules, authority snapshots, and idempotence
WHEN a review response is submitted, the system SHALL check exact `idempotency_key` matches first, SHALL evaluate actor and delegated authority at response time and persist the authority snapshot, SHALL credit only role-compatible positive responses while holding on outstanding blocking responses, and SHALL enforce distinct actors and distinct principals across `Quorum` and `RoleCombination`.

#### Scenario: Negative responses never satisfy a verdict or approval
- **WHEN** two eligible reviewers submit `RequestChanges` under a `Quorum(2)` rule
- **THEN** the request stays blocked as `BlockedByResponse` and never evaluates as satisfied until each actor's latest response clears the block

#### Scenario: One person or principal-delegate pair fills at most one place
- **WHEN** a `RoleCombination` or `Quorum(2)` rule requires distinct actors and either one actor holding two roles responds twice or a principal and their own delegate both approve
- **THEN** at most one required place is filled and the remaining requirement stays visible

#### Scenario: Authority is checked at response time and preserved after later departure
- **WHEN** an authorized member approves `v4` and later leaves the team, whereas a second member loses authority before responding
- **THEN** the first member's approval remains credited via its recorded authority snapshot and the second member's response is rejected with `AuthorityDenied`

#### Scenario: Lost-reply duplicate retry returns Duplicate even after revision advances
- **WHEN** a response with `idempotency_key = k1` is accepted on `v3`, the target later moves to `v4`, and the client retries the exact same submission with `k1`
- **THEN** the system returns `Duplicate` with the original record and appends no new entry

### Requirement: Three-valued reviewer independence
WHEN the system evaluates separation of duties against the stricter of declared and policy-required assurance tiers (`SeparateActors`, `IndependentReview`, or `IndependentHumanApproval`) and optional extra conditions, the system SHALL classify each condition as `Verified`, `Failed`, or `Unverified` with evidence references, SHALL treat unknown authorship as `Unverified`, and SHALL credit a response only when every required condition is `Verified`.

#### Scenario: Different model without fresh-context proof remains unverified
- **WHEN** an `IndependentReview` check evaluates an AI reviewer using a different model from the author but `context_preparation` is `UnknownContext`
- **THEN** the fresh-context condition is `Unverified` and the required review stays pending

#### Scenario: Author or author delegate fails separation of duties
- **WHEN** an author approves their own revision from a new session or through a delegate representing the author
- **THEN** the independence check returns `Failed` and cannot satisfy the review

#### Scenario: Unknown authorship stays unverified
- **WHEN** a review request has no verified author identity
- **THEN** separation of duties returns `Unverified` rather than `Verified`

#### Scenario: AI reviewer cannot satisfy independent human approval
- **WHEN** `IndependentHumanApproval` is required on an `Accountable` or `Responsible` request and an independent AI agent submits `Approve`
- **THEN** the human-approval condition returns `Failed` and explicit human approval remains required

### Requirement: Revision-bound decision history
WHEN a review target moves to a new revision or governing policy changes, the system SHALL preserve earlier decisions in history, SHALL NOT credit an earlier revision's response to the active revision, and SHALL reject non-duplicate submissions referencing a stale revision with `StaleRevision`.

#### Scenario: Approval for version 3 cannot fulfill version 4
- **WHEN** ADR-08 has a recorded `Approve` decision for revision `v3` and the active review target is revision `v4`
- **THEN** the `v3` approval remains visible in history marked as historical, `v4` remains pending, and a new submission with `expected_revision = "v3"` returns `StaleRevision(expected="v4", received="v3")`
