# Design

## Context

The run event store protects the structural workflow digest. External services cannot commit a result in the same operation as the run store. See the [proposal](proposal.md) and [requirements](specs/app/trigger-execution/spec.md).

## Goals / Non-Goals

**Goals**

Make the action and its recovery visible to the owner. A verdict is a structured recommendation with a reason and, when needed, one question. This delivery manager recommendation is distinct from the artifact kind Review verdict, which records the result of an independent review.

**Non-Goals**

Execution does not grant permission, automatically change scope or guarantee exactly one external effect after an ambiguous reply.

## Decisions

### EXE-1. Reserve work before dispatch

In this example the line budget is intact, so the sixth commit causes an Off plan observation. One pure decision maps the observation, pinned rule and current facts to a suppression, a pending decision or a reserved attempt. Commit the observation and all recipient run and rule revisions with the shared cursor before acknowledging input. For each recipient, persist the key from the [requirements](specs/app/trigger-execution/spec.md) and its disposition under a project lock. Resume unfinished recipients after interruption. Represent a polled crossing by its persisted transition identity. Explicit evaluation of the same observation reuses that identity.

Use a private versioned append-only stream outside Git with the same containment and recovery rules as the live run store. Serialize admissions across workers and instances using expected versions. Store references to input artifacts, outputs, decision and cause. Reject repeated ancestors and bound chain depth. Correlate observed writes with declared outputs and fingerprints. Where the writer is unknown, enforce a rate limit and suspend repeated cycles for review.

### EXE-2. Recover without repeating a side effect

The [attempt lifecycle](#attempt-lifecycle) keeps uncertain work visible. Before dispatch, serialize the final relevance, pause and authority checks with the start record. A pause blocks every later start. No worker holds the store lock while awaiting a provider. A provider without a verifiable receipt or idempotency key cannot get a blind retry.

#### Attempt lifecycle

```mermaid
stateDiagram-v2
    [*] --> Reserved: match
    Reserved --> Pending: approval needed
    Pending --> Reserved: approved
    Pending --> Closed: rejected or obsolete
    Reserved --> Paused: pause
    Paused --> Reserved: resume and recheck
    Reserved --> Closed: stale or refused
    Reserved --> Started: permitted start
    Started --> Closed: known result
    Started --> Uncertain: lost result
    Uncertain --> Closed: result verified
    Uncertain --> Reserved: proven safe retry
```

### EXE-3. Use typed execution adapters

Until the authorization change is available, disable production dispatch and use deterministic providers in tests. Resolve checks through a trusted registry. Route agent work through the durable session service with model and budget checks. For delivery-manager accept only `continue`, `cut_scope` or `ask_owner`, a reason and exactly one question for the last case. Store the verdict against the run and create a decision item when needed. Validate issue destinations and retain the provider receipt. An action item is pending work with a stable reference and resolution history.

### EXE-4. Adopt a reviewed set

Persist the selected definitions and revision references at run start. Use a prepared immutable snapshot before the run append and bind it by run ID only when the start commits. A missing required snapshot stops automation. Legacy runs start with an empty set. Never reconstruct a pinned definition from today's files.

An adoption compares the preview, current set and run version, then records each selected run's outcome. Reject stale targets and show partial results per run. Invalidate replaced requests and baseline new subscriptions at adoption. Preserve unchanged cursors. Keep pause state separate, keyed by project, workflow and stable rule ID across revisions. Resume checks relevance again. Terminal runs accept only their matching terminal event and no new recurring work.

### TST-1. Verification choice

Generate event sequences to test deterministic replay and independent rule reservations. Race and interruption tests cover the storage and adapter boundaries that a proof of the pure evaluator alone would omit.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A worker can stop after a provider accepts work. | Use durable receipts and show uncertain results until an authorized reconciliation. |

## Migration Plan

Deploy storage with dispatch off. Retain records across rollback. Disable dispatch and reject unsupported versions without resetting history.
