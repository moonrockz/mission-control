---
title: Try a workflow change on selected runs
summary: Preview a temporary rule, compare check requests and handle issues left open after rollback.
status: proposed
---
# Try a workflow change on selected runs

Would a longer cooldown reduce repeated checks? Try five minutes instead
of one on runs A and B for two hours. Run C keeps its current rule.
The workflow file stays unchanged.

For browser and CLI steps, see [the improvement workbench](improvement-workbench.md).
This guide covers the embedded server. Start with a
[reviewed improvement plan](improvement-plans.md). Move the plan from
Draft to Trial decision. Keep the project journals outside the workspace.

## Prepare the host

Create `WorkflowTrials` with the project's `ImprovementService` and
`TriggerExecution`. Use the same live run service, authority and clock
for both. Keep the clock synchronized.

- Grant the human owner `improvement.trial` and `improvement.read` for
  the project, plan and selected runs. Allow reading the plan's evidence,
  run logs and contributing automation sources.
- Keep the usual [trigger permissions](trigger-authorization.md). A trial
  cannot authorize a check or issue on its own.
- Implement `TriggerProviders.prepare_trial` for external actions. Wait for
  capacity there without sending anything. Return true only when the
  adapter can hand off the action before its first wait. The default
  leaves external work queued.

## Approve the exact change

1. Call `preview` with the plan ID, A and B, the replacement rule,
   start time, duration and end time. Leave `replaces` empty for a new trial.
2. Check each run's pinned version, rule, source layer and baseline.
   Use an active run and a rule that allows overrides. Keep the same
   action, source and inherited restrictions.
3. Have the owner call `approve` with that request and preview. A change
   to the rule, selection or times needs a fresh preview and approval.

Approval at 9 am for a 10 am start stays pending. A late start at
10:15 am still ends at noon. If either run changed before activation,
review the whole selection again. To replace an active trial, supply
its ID in `replaces`. The old limits apply until the replacement starts.

## Compare the results

Call `report` with the preview ID. Compare the same measure for each
participant in both periods.

| Field | What to check |
| --- | --- |
| Baseline | The preceding trial-length period up to preview, limited by run age. |
| Observed | From activation until now, completion or rollback. |
| Rate | Admitted check requests divided by active hours. Blocked time and suppressed requests do not count. |
| Coverage | Check the request IDs and completed checks. No rate means missing evidence or no active time. |

For example, two requests in half an active hour give four per hour.
Review suppressions and late results separately before drawing a conclusion.
If the trial worked, [review the change for promotion](workflow-promotion.md).
The trial deadline still applies during review.

## Stop and recover

Call `cancel` with the trial ID to restore the remaining participants now.
At the deadline the server restores them automatically. Check the report
for restored or finished runs. Reserved actions cannot start. A provider
that already started can still return a result.

The server checks deadlines on restart and before each journal operation.
A custom host should call `recover` at startup and on each scheduling pass
to activate pending approvals. If recovery fails, check the private journal
and clock before retrying. Keep the original action IDs.

## Decide whether to close an issue

Suppose A opened an issue and B returned another after cancellation.
Both stay open. To close only A's issue, follow these steps.

1. Verify A's repository, issue and opening receipt in the report.
2. Grant `improvement.compensate` on the project, plan, run and that
   exact `CloseIssue` target. Have the owner call `decide_closure`
   for A's effect with `approve=true`.
3. Call `dispatch_closure` with A's attempt ID and the trusted
   `TrialIssues` adapter. Wait for readiness in `prepare_closure`.
   The server checks permission again before sending.

If the result is **Unknown**, use the same attempt ID again. The adapter
looks up the receipt without sending another close. If the report says
**Revoked**, the closure was blocked. B needs a separate decision.
