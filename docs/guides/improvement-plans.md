---
title: Review a learning and draft a plan
summary: Check a claim against the facts, choose where a plan runs and recover a draft after an interruption.
status: proposed
---
# Review a learning and draft a plan

Two builds failed within an hour. Would a longer cooldown reduce retries?
First check the [evidence](improvement-evidence.md). A person must accept
a specific **learning revision** before anyone can use it in a plan.

This guide is for operators who embed the Mission Control server. Use
`ImprovementService` with a private instance folder and a verified caller.
The standalone command supplies no authority.

## Propose a learning

Choose one way to collect the claim.

| Source | What to supply |
| --- | --- |
| Pattern | Configure `TriggerHost.patterns` with a rule revision, subject, start, end, minimum count and claim. The worker counts distinct failed attempts from the start up to but excluding the end. |
| Person | Call `suggest` with a request ID, observation keys and the claim. |
| Agent | Pass an agent to `suggest` with the selected keys. Its reply must cite observations from that selection. |

For example, set the minimum to two. A build and a trigger receipt for
the same attempt count once. Replaying the same window and evidence
preserves the reviewer's decision.

## Review the evidence

Call `learnings` to see each revision with its cited observations.
Check the attempt IDs and the times. A claim about the cause of a failure
can still be wrong even when the count is right.

Use `decide_learning` with the revision you inspected.

- **Accept** makes that revision available for drafting.
- **Dismiss** keeps the decision and prevents use in a plan.
- **Refine** creates a pending revision. An accepted version remains
  available to plans that cite it.
- **Merge** replaces two pending claims with one pending revision.
  Follow its two predecessor links to see both histories.

If someone changed a pending claim, reload it before deciding. A worker
cannot accept a learning, even with the review permission.

## Choose where the plan runs

Call `draft` with a stable request ID and the accepted revision IDs.
Supply the change and baseline measure directly or ask an agent for
both. The agent must return the same revision IDs.

| Start | What to check |
| --- | --- |
| Child | Select the active product lifecycle run in Improve and pass its current version. Its pinned stage must declare `improvement-v1`. |
| Independent | Select a product or work item in the project. The plan becomes a root Change. Completed source runs stay closed. |

A stale parent stops the request. Refresh it or explicitly choose an
independent start. Retry an interrupted submission with the same request
ID and inputs. Use `plan` with the returned run ID to see the proposed
change, measure, origin and accepted revisions. When the owner is ready,
[preview a workflow trial](workflow-trials.md).

## Configure a trigger

Place this rule in the lifecycle pack's `triggers` list. Replace the example
ID with an accepted revision from the same project.

```yaml
- id: review-retries
  on: {event: run.stage_entered, stage: improve}
  action:
    kind: draft_improvement
    mode: child
    target: current
    learnings: ["aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"]
    change: Raise the cooldown from one minute to five
    measure: Compare retries per active hour
  policy: approval_required
```

For an independent start, use `mode: independent` and
`target: {product: editor}` or `target: {work: task-1}`.
The worker needs approval or matching pre-authorization for this
action. Check the new run in Draft. **No draft starts a trial.**

## Check access

Register project and source permissions with the
[trigger host](trigger-authorization.md). Grant `improvement.propose`
to each producer and `improvement.review` to reviewers. Grant
`improvement.read` for the project, sources and supporting references.
For assistance also grant `improvement.assist` on the project and sources.

Grant `improvement.draft` on the project and the exact plan target.
Grant read access to that target for plan inspection. A trigger also
needs `trigger.draft-improvement` on its rule and run. Configure
`evidence_available` to verify backing references before drafting.
If a reference disappears, restore it and recheck access. When calling
`ImprovementService` directly, provide the same lookup as `available`.

## Recover a pinned run

Keep the private project journal in your backups. It holds the workflow
packs and settings used at start, including nested definitions. Later
edits can show drift while the run continues under its original definition.

If you see `WorkflowDigestMismatch`, restore the original packs and settings
for a missing legacy copy, or restore the verified journal from backup.
Retry the operation and check that the digest stayed the same. An older
parent without the child declaration can still finish its own work.
