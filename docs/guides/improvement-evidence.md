---
title: Check the evidence for a workflow change
summary: Distinguish retries from repeated reports and check which records a reviewer can see.
status: proposed
---
# Check the evidence for a workflow change

A check failed twice, but you have three reports. Before you change the
workflow, find out how many times the check actually ran. This guide is for
operators who embed Mission Control and [configure a trigger host](trigger-authorization.md).
The standalone command supplies no authority or evidence providers.

## Count the attempts

Suppose a trigger requests a build. CI reports a failure for attempt 1,
the trigger records the same failure, and a retry fails on attempt 2.

| Record | What it tells you |
| --- | --- |
| CI, attempt 1 | The first build failed. |
| Trigger receipt for attempt 1 | The trigger saw the same failure. Keep the link to the receipt. |
| CI, attempt 2 | A separate build failed. Count it once more. |

The review shows three observations and two failed attempts. The provider,
repository, check and attempt must all match to link two reports. Use the
host's `check_attempt` lookup to supply that identity from a receipt.
A pull request summary with no attempt ID cannot increase this count.

## Connect the sources

Use a private instance folder outside Git. The host stores records in
`improvement-evidence` under that folder. It reads committed run events and
closed trigger attempts, including delivery manager verdicts. A verdict
keeps the time when the provider result entered the journal. Health,
budget and pull request checks have their own checkpoints. They can
record changes even when no trigger requests an action.

Use `ImprovementService.collect` for individual CI attempts, other delivery
reports and late trial results. Supply a stable occurrence, event time,
subject and evidence reference. For a trial, keep the trial, participant,
phase and action together. A late result leaves the run closed.

Use `feedback` for a [general or contextual report](feedback-outcomes.md). The server gets the
author from the verified person. Repeat the same request ID only for the
same feedback and subject. A changed submission with the same identity
causes a conflict and preserves the first report.

## Check permissions

The host checks Moon-Lander on the project and each source and subject.
Use `improvement_resource` to register those resources with the policy.
Only an explicit allow permits the operation.

| Operation | Who needs it |
| --- | --- |
| `improvement.collect` | The worker that records a source. Give it access to the run and its step subjects. |
| `improvement.contribute` | The verified person or agent worker who submits feedback. |
| `improvement.read` | The reviewer and anyone who cites a supporting reference. Register each supporting reference separately. |

Call `review` again before using evidence. If the reviewer loses CI access in
the example, only the trigger receipt remains and the count falls to one.
If a supporting reference becomes restricted, the server hides the feedback
that cites it. A missing log can still have an authorized record. Use the
host's availability lookup to flag links that cannot be opened.

## Recover a missing report

After a restart, the collector resumes from the last committed run sequence.
The server stores each fact and its position together. If an acknowledgement
was lost, resend the same batch. A repeat adds no observations.

If a run range is missing, restore the source history and retry collection.
For a missed sample, check the provider history before drawing a conclusion.
Keep a journal from a newer server intact until a compatible reader is
available.

## Next steps

1. Open `ImprovementService` with the same private `improvement-evidence`
   directory, registered workspace roots and current project authority.
2. Call `review` with the verified reader. Check unavailable links against
   the source before you use the count.
3. See [Recover a trigger action](trigger-execution.md) before repeating
   work that may already have finished.
4. [Review a learning and draft a plan](improvement-plans.md) when the
   evidence supports a change.
