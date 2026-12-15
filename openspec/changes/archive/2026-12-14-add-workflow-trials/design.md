# Design

## Context

`pkgs/server/trigger_execution` already pins trigger rules and journals action attempts. A temporary workflow change needs a reversible choice of configuration as well as control over work already reserved by the runtime.

See the [proposal](proposal.md) and [requirements](specs/app/workflow-trials/spec.md).

## Goals / Non-Goals

**Goals**

Test a change on A and B for two hours. Leave C and the source file untouched. Make rollback effective even if a worker or timer stops.

**Non-Goals**

Leave completed stages, recorded events and external effects intact. A trial cannot rewrite history.

## Decisions

### TRL-1. Approve an immutable selection

Preview a typed change against the resolved workflow of each selected run. For example, change a check trigger cooldown from one minute to five. Bind the proposed change to its originating layer. At preview and activation use the normal workflow resolver to reject protected overrides and expanded authority, even with owner approval. Compute a digest over that layer, the plan revision, canonical change, participant IDs and pinned configuration revisions, baseline, start, duration and absolute end. Require a positive duration and consistent times. Capture the baseline of check requests per active hour with its period, numerator, denominator and evidence.

Require a verified human owner and current Allow for the plan and each target. An early approval remains pending until the approved start. Activate only within the approved interval. A late activation leaves the end fixed. Under the project writer, recheck activity, pins, authority, compatibility and deadline. Reject the whole start on any conflict. Require fresh approval for any revision, scope or time change. Keep the prior approved limits until replacement or cancellation. A replacement closes the old trial and activates a new reviewed selection without inheriting its authority.

### TRL-2. Resolve a temporary configuration

Commit the participant set, original immutable pins and proposed configurations in one durable activation record. Require server time at or after the start and strictly before the end. Consult that record for every read, scheduling decision and dispatch. Avoid file edits and inverse patches that might discard other changes. Block conflicting adoption while the overlay is active. Preserve unaffected rules and their cursors. Separate temporary rule revisions and queues from the original ones. On restoration resume original behavior from the boundary without replaying trial events. Refuse changes that would make the current stage or restoration invalid.

Use the [participant lifecycle](#participant-lifecycle) independently for each run. Completion ends temporary behavior and keeps the evidence. Compare baseline and trial windows with the same measure. Show sample size, missing data and late outcomes separately.

#### Participant lifecycle

```mermaid
stateDiagram-v2
  [*] --> Proposed
  Proposed --> Active: owner approves and guards pass
  Active --> Restored: cancel or expire
  Active --> Promoted: exact verified transition
  Active --> Finished: run ends
```

### TRL-3. Fence every start at rollback

Tag every derived request, reservation and retry with its trial and participant. Serialize the final permission check and start with cancellation and transition. Under the same guard, check the active generation, pause, current authority and server time at or after the start and strictly before the end. Hand off to the provider at this boundary. Never count a queue reservation as a start. Release the guard before waiting for a result. Require a fresh check for deferred provider starts.

Cancellation records a durable stop. Expiry follows from time even if the timer is late. Never reactivate an expired generation. Before serving after restart, reconcile stops and deadlines, suppress unstarted trial work and recover recorded starts by stable action ID. If time or journal state is uncertain, block trial dispatch. Reconcile an uncertain provider outcome or flag it for inspection. Blind retries can duplicate issues.

### EFF-1. Keep effects and authorize each remedy

Record late completions against the original attempt. Flag an issue that may need closing. Present one compensation request per effect and exact operation. Require an explicit human decision and recheck authority at dispatch. Persist a single-use reference and reconcile uncertain outcomes. A rollback or trial grant cannot satisfy this request.

### TST-1. Exercise both orders

Use a controlled clock and a provider entry barrier. Generate cancellation, expiry, promotion, restart and completion interleavings. Assert that no queued work starts after the boundary and a prior start retains its outcome.

A clock, durable stops and provider entry determine whether work starts. Use generated laws and boundary fixtures for these checks. A pure `moon prove` model would omit those effects. Reserve `declare` for separately agreed API signatures. This design specifies behavior.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| The server misses a deadline while offline | Check time on recovery and each use. Persist terminal decisions. |
| A trial leaks through derived work | Carry the trial identity through retries and reject missing provenance. |

## Migration Plan

Install the journal reader and dispatch guards before enabling starts. Treat older runs as having no trial. Before downgrade, stop new starts, roll back active trials, suppress queues and reconcile outstanding effects. Keep the records.
