# Design

## Context

Live runs have ordered events. Git provides branch metrics. The agent runtime compares checkout manifests at two points in time. See the [proposal](proposal.md) and [requirements](specs/app/trigger-sources/spec.md).

## Goals / Non-Goals

**Goals**

Produce stable observations for each bound live run without a browser. Make the costs of scans and remote checks bounded.

**Non-Goals**

Transient changes that leave no evidence between scans cannot be recovered. There is no always-on service when the server is stopped.

## Decisions

### SRC-1. Observe the run once

For a budget review, use the same health and budget functions as Delivery. If the line budget has not been exceeded, a change from five commits to six can produce a health transition and a budget crossing. One trigger selects one event. A repeated sample of the same state produces neither. Record the previous known state and a transition counter. Preserve it on missing data. A return below budget allows another crossing later.

Use post-commit notifications to wake a reader of the run stream. Use the committed sequence number as identity and map the start, advance, step, block and terminal records to rule events. Periodically resume at the durable cursor to cover lost wakeups. Group bounded Git and check queries by repository and head revision. Use capped backoff on failure. Ignore late replies for old heads. Keep a Git-only row visible without guessing a live run binding.

### SRC-2. Compare complete observations

Use bounded polling as the portable baseline. A platform notification can request an earlier scan. Resolve relative globs under the bound worktree or an owner-approved root alias. Treat `*` as one segment pattern and `**` as recursive. Exclusions win. Reject absolute patterns and parent segments. Exclude Git metadata and live state. Check the current permit and physical containment at access. Skip links, junctions and special files. Refuse an observation if the platform cannot enforce the boundary.

Compare complete fingerprints after a quiet interval. Use a unique removed and added fingerprint for a rename. A move across the filter is an addition or deletion. An incomplete, denied or interrupted scan keeps the old snapshot. Do not interpret missing access as removal. Bound each pass by entries, bytes and elapsed time and expose incomplete coverage.

### SRC-3. Recover a deadline

For a review due after 24 hours, keep the start of the current continuous condition. Clearing it cancels that occurrence. After downtime or a missed observation, use the original start only with a complete stream proving continuity. Otherwise begin a new interval at the first known sample. Key a recurring occurrence by rule, zone and local calendar slot. Use an explicit clock and zone provider. Reject unsupported zones at validation. Skip gaps and choose the earlier instant for overlaps.

At restart preserve unseen run events and the net changes since the last complete scan. Collapse missed schedule slots to the latest with a skipped count. Advance a cursor only with a durable observation and its complete list of rule recipients. Track each recipient until reservation or suppression. A first binding takes a baseline for files and polled state and starts the run stream at its binding event.

### TST-1. Verification choice

Test observer contracts with fake clocks and complete and broken event histories. Real folder tests must establish platform behavior that a pure proof cannot cover.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Polling may miss short-lived changes. | Expose the last successful check, missed slots and unavailable sources. Use stream events when available. |

## Migration Plan

Start observers only for permitted subscriptions. Stop them before downgrade and retain versioned checkpoints outside Git. A missing checkpoint for an existing subscription requires reconciliation.

### Terms for source recovery

The delivery model dictionary names the event record an **Observation**. A **Subscription** binds the source to revisions of triggers for one run. A **Handoff** carries one observation and all of its matching recipients. Acknowledging the handoff means the server can recover every recipient. It does not grant permission to perform an action.
