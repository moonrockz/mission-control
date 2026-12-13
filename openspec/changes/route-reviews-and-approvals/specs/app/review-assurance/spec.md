# app/review-assurance Specification

## Purpose

Route workflow review requests to the appropriate participants and determine which responses satisfy a workflow activity for a specific artifact revision.

## ADDED Requirements

### Requirement: Scoped RACI assignments and delegation
WHEN a workflow requests participation for an artifact and revision, the system SHALL resolve `Responsible`, `Accountable`, `Consulted`, and `Informed` assignments from applicable organization, suite, product, component, capability, stage, step, and artifact rules against the participant directory, SHALL record the selected person, team, organizational role, AI agent, active delegation, and selection reason, and SHALL route any unresolved target to the workflow owner.

#### Scenario: Different responsibilities across product and engineering workflows
- **WHEN** one person is `Consulted` as designated contact for a team on PRD-12 revision `v3`, `Responsible` on engineering requirements ENG-27 revision `v2`, `Accountable` as component architect on ADR-08 revision `v4`, and `Informed` on published ADR-05
- **THEN** assignment resolution produces distinct requests for PRD-12 (`Advise`), ENG-27 (`ReviewVerdict`), and ADR-08 (`ExplicitApproval`) with their selection reasons, and records ADR-05 as a `NoticeOnly` entry with zero pending action

#### Scenario: Unresolved target escalates to workflow owner
- **WHEN** a review rule targets an organizational role that currently has zero active holders and no active delegate
- **THEN** assignment resolution routes the request to the directory's `workflow_owner` with an explicit unresolved-fallback reason

### Requirement: Participation rules, authority re-checks, and idempotence
WHEN a review response is recorded, the system SHALL recheck the actual actor and any delegated authority against the current directory at response time, SHALL evaluate `Designated`, `AnyMember`, `AllMembers`, `Quorum`, or `RoleCombination` participation rules enforcing distinct actors where required, SHALL distinguish `Advice`, `ReviewVerdict`, and `ExplicitApproval`, and SHALL make duplicate submissions with the same `idempotency_key` idempotent.

#### Scenario: One person holding two required roles fills at most one place
- **WHEN** a `RoleCombination` rule requires distinct actors for `component-architect` and `engineering-lead` and one actor holding both roles responds twice
- **THEN** at most one required place is filled, the remaining role stays visible in outstanding requirements, and the request remains pending

#### Scenario: Lost authority at response time cannot fulfill approval
- **WHEN** an assigned actor loses their organizational role or team membership before submitting a response
- **THEN** the response is rejected from satisfying the approval while the earlier assignment remains preserved in history

#### Scenario: Duplicate submission with identical idempotency key does not inflate quorum
- **WHEN** an actor submits the same response twice with the same `idempotency_key` under a `Quorum(2)` rule
- **THEN** the second submission returns `Duplicate`, adds no duplicate history record, and quorum count remains 1

### Requirement: Three-valued reviewer independence
WHEN the system evaluates separation of duties against a required assurance tier (`SeparateActors`, `IndependentReview`, or `IndependentHumanApproval`) and optional extra conditions (`SeparateModelFamily`, `SeparateProvider`, `SeparateSupervisor`, `RequireHumanApproval`), the system SHALL classify each condition as `Verified`, `Failed`, or `Unverified` with cited evidence references, and SHALL require every applicable condition to be `Verified` before crediting the response.

#### Scenario: Different model without fresh-context proof remains unverified
- **WHEN** an `IndependentReview` check evaluates an AI reviewer using a different model from the author but `context_preparation` is `UnknownContext`
- **THEN** the fresh-context condition is `Unverified` and the required review stays pending

#### Scenario: Agent reviewing its own authored revision fails independence
- **WHEN** an `IndependentReview` check evaluates an AI reviewer whose `authored_revisions` includes the active revision, even from a new session identifier
- **THEN** the independence check returns `Failed` and cannot satisfy the review

#### Scenario: AI reviewer cannot satisfy independent human approval
- **WHEN** an `IndependentHumanApproval` tier is required and an independent AI agent submits an approval with a verified fresh context
- **THEN** the human-approval condition returns `Failed` and explicit approval from an independent authorized human remains required

### Requirement: Revision-bound decision history
WHEN a review target moves to a new revision or governing policy changes, the system SHALL preserve earlier decisions in history, SHALL NOT credit an earlier revision's response to the active revision, and SHALL reject submissions referencing a stale revision with `StaleRevision`.

#### Scenario: Approval for version 3 cannot fulfill version 4
- **WHEN** ADR-08 has a recorded `Approve` decision for revision `v3` and the active review target is revision `v4`
- **THEN** the `v3` approval remains visible in history marked as historical, `v4` remains pending, and a submission with `expected_revision = "v3"` returns `StaleRevision(expected="v4", received="v3")`
