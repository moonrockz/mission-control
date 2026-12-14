---
title: Make a trial change permanent
summary: Review a workflow change, check who moved after merge and choose which other runs should adopt it.
status: proposed
---
# Make a trial change permanent

Runs A and B tried a longer cooldown. The checks still passed and the
team saw fewer duplicate requests. You want future runs to use the new
rule. Run C needs to finish on its original settings.

For browser and CLI steps, see [the improvement workbench](improvement-workbench.md).
This guide covers the embedded server. Start with the
[trial report](workflow-trials.md). Check each run's active time,
completed checks and missing evidence before you decide.

## Review the change

1. Call `preview` on `WorkflowPromotions` with the trial ID. Check the
   comparison, file diff, base revision and proposed rule.
2. Look at the affected runs. A and B can move automatically if they
   still match at merge. C stays on its original rule.
3. Have the project owner call `approve` with the exact preview. If the
   evidence, source or runs changed, inspect a new preview.
4. Call `prepare` with the decision ID. Follow the repository's normal
   human review and merge process. Keep that ID for recovery.

**The trial deadline still applies.** An open request gives A and B
no extra time. A protected source requires help from the repository owner.

## Check the result

After merge, synchronize the checkout and call `reconcile` with the
decision ID. Use `report` to see the review receipt and each visible
outcome. If work remains after an interruption, call `reconcile` again
with the same ID.

| Result | What happens next |
| --- | --- |
| Applied | A keeps its new rule even after the deadline. Progress and unrelated rules stay intact. |
| RolledBack | B reached expiry first. Review a new selection to move B. |
| Excluded | C continues with its existing workflow, including after restart. |
| Stale or Incompatible | Check the stage, rule revisions and original workflow inputs before a fresh preview. |
| Unauthorized | Check current permission. Restore access before reviewing a new selection. |
| Superseded | Check the current branch for a revert or replacement. Leave the pin in place. |

A skipped participant keeps the original rollback deadline. Reversing a
permanent change needs another reviewed change. Existing runs keep their
pins until a separate decision moves them.

## Choose another run

For selective adoption, have an authorized person call
`preview_adoption` with the promotion ID and the run IDs to move.
For example, select B and leave C out. Check the exclusions and conflicts.
Call `select` with that preview and `reconcile` with the new decision ID.
A skipped run needs a fresh preview.

## Connect a repository

Construct `WorkflowPromotions` with the project's `WorkflowTrials`, a
trusted `PromotionRepository` and the synchronized project folder.
The embedding host supplies this adapter. Grant `improvement.read`
and the relevant `improvement.promote` or `improvement.adopt` rights
on the project, plan, workflow source, runs and rules. Check read access
to the run logs and supporting evidence.

- Resolve the owning repository, branch, layer and path. Prepare the
  patch once per project and decision ID against the approved base.
- Supply verified human review and merge revisions. A squash can have
  a different commit ID if both snapshots match the approved inputs.
  Include inherited packs and settings. A local edit cannot prove review.
- Hold the authoritative branch and checkout stable during each
  `with_head` callback. If synchronization fails, retry after refreshing
  the checkout. A delayed notification can arrive after a revert.

New runs read the synchronized source directly. A temporary trial rule
never supplies a missing workflow file.
