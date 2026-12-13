---
title: Recover a trigger action
summary: Find out whether a trigger started work, what survived a restart and when a retry is safe.
status: proposed
---
# Recover a trigger action

If a server stops while opening an issue, check the recorded outcome before you
try again. The issue might already exist.

This guide explains the records that the trigger service keeps for a run.
The examples assume the operator has [configured a trigger host](trigger-authorization.md)
and registered a permitted provider. The standalone command supplies neither.

## Find out what happened

Start with the run, trigger revision and occurrence. A second report of the
same occurrence leads to the same request. Two rules for the same crossing
have separate requests, so one can finish while the other waits.

| Record | What to do |
| --- | --- |
| Suppressed | Check the reason. For a cooldown, use the next eligible time to check a later occurrence. |
| Reserved | The server can check whether the request still applies. No action has started. |
| Pending | Check which decision the request needs. An approval still requires current permission at the start. |
| Started | Let the provider finish. A pause leaves this work in progress. |
| Uncertain | Check the provider for a receipt before you consider a retry. |
| Closed | Read the result, such as the check report or the issue reference. An action item can still need a resolution. |

## Recover after an interruption

1. Keep the private project history. The server can use it to finish delivery
   to each rule, even if it stopped between two reservations.
2. For an uncertain issue, look for the original request in the configured
   repository. A verified receipt closes that request without a second issue.
3. If the provider can prove that another attempt is safe, the server can
   reserve the same request again. It checks permission, pause and current
   conditions before another start.

A timeout alone never permits a retry. Without evidence, leave the request
uncertain for review. Repeating the observation cannot force a retry.

## Read a budget verdict

Suppose a branch stays within its line budget and goes from five to six
commits after delivery. It enters **Off plan**. A delivery manager can
recommend that you continue, cut the scope or answer one question.

Each verdict needs a reason. For example, “The guide would take a separate
commit. Keep the guide in this change?” asks for one owner decision. Record
your answer against that request. An invalid response records a failure.
No verdict changes the scope or advances the run by itself.

## Control queued work

- **Pause** blocks new starts for that trigger in the project and workflow
  across revisions. A restart preserves the pause and any work already started.
- **Resume** allows a fresh check. If the condition cleared, the queued request
  closes as obsolete.
- **Adopt** changes only the runs you selected. Review a stale run again.
  Replaced rules lose their queued requests. Unchanged rules keep their
  observation positions.

The snapshot's `baseline` gives the first eligible event sequence, inclusive.
An original rule starts at sequence 1. A new or changed rule starts at the
reviewed run version plus one. For example, adoption at version 1 starts at
sequence 2, so the rule cannot replay `run.started`.

File and calendar sources use `adopted_at` to exclude earlier changes and
schedule slots. An original rule uses the run start time. An unchanged rule
keeps its previous time when you adopt another rule.

## Next steps

See [Workflow packs](workflow-packs.md) for workflow definitions and
[Web UI and projects](web-ui.md) for branch health and action items.
