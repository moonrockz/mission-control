# app/feedback-outcomes Specification

## Purpose

A report can concern a different product from the place where a person saw the problem. A merged change alone cannot prove the experience improved.

## Requirements

### Requirement: Reviewed outcomes and voluntary waves

The server SHALL bind human acceptance to a learning revision with accessible citations and preserve the decision history.

#### Scenario: One observation informs two intents

- **WHEN** one observation informs two intents
- **THEN** a person can refine, combine, defer or dismiss a claim, link accepted outcomes to new or existing intents and group them without creating a campaign. Editing a claim requires fresh acceptance.

### Requirement: Separate dispatch authority

The server SHALL check the current actor, reviewed revisions, destination, attachments, intent links and return steps before recording explicit authorization for the exact preview.

#### Scenario: A provider is absent

- **WHEN** a provider is absent
- **THEN** an authorized owner can prepare a reviewable handoff. No delivery is reported until actual evidence identifies the delivery. A stale or unauthorized request has no effect.

### Requirement: Return check history

The server SHALL record each outcome against its delivered revision, environment, original journey, evidence and decision and retain earlier attempts.

#### Scenario: Two outcomes share a merge

- **WHEN** two outcomes share a merge
- **THEN** neither is verified by the merge. A failed check reopens only its outcome with linked evidence. A retry cannot erase that attempt.

### Requirement: Uncertain handoff
IF receipt of a dispatch is uncertain, THEN the server SHALL require reconciliation or idempotent provider confirmation before any retry.

#### Scenario: Lost response
- **WHEN** a provider accepts a request and its response is lost before restart
- **THEN** the same request cannot create a second dispatch and remains unconfirmed until reconciled

### Requirement: Personal responsibility
The server SHALL derive pending decisions and checks from verified identity and explicit responsibility under current access.

#### Scenario: Two readers
- **WHEN** two people can read a report but only one is responsible
- **THEN** only that person receives the action and neither receives it after revocation or if unassigned
