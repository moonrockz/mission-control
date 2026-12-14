# Design

## Context

Trigger adoption in `pkgs/server/trigger_execution` changes a run's trigger snapshot. A workflow promotion also needs proof of the reviewed source revision and a compatibility check on the rest of each active run.

See the [proposal](proposal.md) and [requirements](specs/app/workflow-promotion/spec.md).

## Goals / Non-Goals

**Goals**

Show the owner exactly which change becomes permanent. Make each transition auditable and safe to resume.

**Non-Goals**

Keep repository merge authority with the existing review process. Leave unrelated runs pinned.

## Decisions

### PRM-1. Preview before approval

The trial reduced check requests per active hour on A and B. Show the evidence and gaps alongside the one to five minute cooldown diff. Resolve its owning repository, branch, layer, path, base content and effective workflow. Bind the preview to these facts, the plan and trial, normalized change, expected result, each participant's pin and relevant stage state. Identify eligible participants, conflicts and unaffected runs such as C. Changes to the preview require a fresh decision.

Collect a separate human owner decision. Prepare a reviewable Git change against the owning source. Use the repository's review and merge evidence. A local edit or green check alone cannot prove human review. If the source is protected or has no writable owner, explain the limitation and leave the trial bounded.

### PRM-2. Verify the authoritative merge

Use the [promotion sequence](#promotion-sequence). Verify that the reviewed revision corresponds to the merged change on the intended branch. Resolve the merged workflow with its inherited inputs and compare the approved source change and effective result. Accept a squash with equivalent reviewed content. Refuse mismatched or unavailable proof and request a new preview. An unrelated source update follows ordinary resolution and cannot count as this promotion.

Treat a merge event as a request to synchronize. Before each automatic or selective transition, resolve the current authoritative branch and inherited inputs again and compare them to the approved effective result. Bind the commit to that synchronized source version. On a concurrent update, repeat the check. If the promotion was reverted or replaced, record a superseded result and skip the run. If synchronization fails, leave the run pinned and retry only after a fresh check.

New starts resolve the current source after synchronization. Never substitute a trial overlay for a missing source. Keep the trial deadline in force throughout review and synchronization.

#### Promotion sequence

```mermaid
sequenceDiagram
  Owner->>Server: Approve preview
  Server->>Repository: Prepare reviewable change
  Reviewer->>Repository: Review exact change
  Repository-->>Server: Merged revision and review evidence
  Server->>Server: Verify source and compare each run
  Server-->>Owner: Report transitions and skips
```

### ADP-1. Commit one decision per run

Use a stable key for the promotion, run and preview. Under the same writer as rollback, recheck current actor and delegated permissions, active trial membership, exact trial content, pin, stage compatibility and deadline. Atomically install the new pin, retire the overlay and record the transition. Suppress queued trial work and keep in-flight attribution. Preserve progress, unaffected trigger baselines and history. Reject incompatible changes instead of resetting the run.

If A qualifies, move A once. If B changed or lost authority, record a safe reason and leave rollback intact. After a crash, resume unprocessed decisions with fresh checks. If expiry wins, B is no longer eligible for automatic transition. Never extend a trial to await a merge.

### ADP-2. Select other runs

Offer a fresh impact preview for C and any eligible restored run. Require an authorized person's explicit selection. Use the same revision, compatibility and authority checks against the promoted target and the previewed run. A stale preview yields a skip and a fresh preview request. Record actor, grantor when applicable, source and run revisions, decision, time and outcome including exclusions. A bulk replacement would erase intentional pins. Use the verified definitions from RUN-2 of add-improvement-plans for every unchanged pin after restart. Store the new definition before committing an adoption. Selective adoption changes a run's revision. The existing dictionary term Adopt describes importing a framework artifact and remains separate.

### TST-1. Test competing decisions

Use a repository fixture with an open change, an altered merge, a matching squash and duplicate delivery. Interleave expiry and adoption on A, B and C and check the persisted outcomes.

Source resolution, restart and expiry races decide the result. Use generated laws and boundary fixtures for these checks. A pure `moon prove` model would omit those effects. Reserve `declare` for separately agreed API signatures. This design specifies behavior.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Inherited definitions changed | Compare resolved content as well as the source change. |
| The review provider is unavailable | Retain pending evidence and let the original deadline apply. |

## Migration Plan

Enable preview before writes. Existing pins stay in place. On disablement stop transitions and retain per-run results. Reverse a permanent source change through a new reviewed change. Do not silently restore old pins.
