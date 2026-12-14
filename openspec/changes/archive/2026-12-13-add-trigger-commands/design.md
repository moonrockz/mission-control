# Design

## Context

The CLI and UI share server operations. Existing run audit output has a separate versioned contract. See the [proposal](proposal.md) and [requirements](specs/cli/triggers/spec.md).

## Goals / Non-Goals

**Goals**

Make one action reachable from either client and give scripts stable results. Review mutations against exact versions.

**Non-Goals**

Do not change existing run output or let clients supply the resulting authority.

## Decisions

### CMD-1. Use one request path

A user inspects `trigger history` for the budget rule, opens the matching item and calls `action respond`. Pass the selected project, run and stable item references to the same handler used by Home. Check current actor and resource access before reading. Use typed request and reply values in the contracts module. Keep the domain and storage types separate. Add versioned schemas for trigger, approval and action records with one keyed variant per payload. Use standard output for results and standard error for diagnostics. Define a nonzero failure exit and preserve existing commands.

Use a caller-scoped mutation ID and a digest of the request. Recheck access before returning an earlier reply. Derive pending items from stored requests. Record an answer once and route it to the original question. Closing a trigger item cannot resolve a separate model-policy block.

### CMD-2. Preview without an executor

Use the same pure matching and policy decisions for a proposed definition, a sample event or a current observation. Show missing facts as unknown. A sample can enter only the preview path. Construct no effect adapter for simulation. A real evaluation reads an authoritative occurrence and passes through normal reservation. Separate command paths prevent a simulated check result from becoming live input.

### CMD-3. Review a precise edit

For the budget rule, return a field diff, a text diff and resolved permissions. Build a bounded edit for the chosen trigger under the selected editable layer. Preserve comments and unrelated bytes. Refuse ambiguous YAML edits with a field reason. Parse the entire proposed file and resolve the effective pack again. Include the source version, other layer revisions, actor, target and proposed bytes in a short-lived review reference.

On save, verify the path and all inputs again under a write lock. Use the existing workspace write guard and atomic replacement. Reject on conflict and preserve the user's draft. Save for future runs only. Preview adoption separately with the exact selected run versions, the resulting rule sets and requests that will become obsolete. Require confirmation and return one outcome per run. Pause and resume target live state without a file edit.

### TST-1. Verification choice

Compile both clients against the same contract types. Additional declarations would duplicate these signatures. Use schema fixtures, round trips and a real CLI to check behavior across versions.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A client retries after an uncertain response. | Look up the original result by request ID and verify its payload. Reject conflicting reuse. |

## Migration Plan

Advertise support through the shared contract. Report unsupported operations on older servers. Keep legacy schemas intact and disable the new commands on rollback.
