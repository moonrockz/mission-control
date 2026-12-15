---
title: Set limits for a trigger
summary: Give a worker a specific right, check what it can do and revoke an exception before the next action.
status: proposed
---
# Set limits for a trigger

A report appears in a folder. You want a worker to run a check, but you want
to review each issue it opens. Give the worker only the rights it needs for
each step.

If you embed the server, pass a `TriggerHost` to `@server.serve` or
`@shell.run` with the `trigger_host` argument. The standalone command
supplies no host. Without one the server starts no trigger actions.

## Configure the host

1. Keep the owner identity and policy outside workspace settings. Verify the
   owner and worker separately. A display profile, Git name or file change
   gives no permission.
2. Register the project, run, trigger and destination with Moon-Lander.
   Grant each operation on the exact resources it needs. Use a subtree grant
   only when the worker needs the same right on all children.
3. Supply a current worker identity and policy at dispatch. Keep the
   project journal outside Git. If the server cannot save a decision, the
   action stays blocked.

For the report, grant observation on the run, trigger and folder. The host
also needs to permit the physical folder. To send the file to an agent,
check disclosure on that folder separately. Permission to observe covers
the change alone.

## Connect a run

Use the host callbacks to supply current information. Prepare local snapshots
before a call. A lookup inside a journal transaction must never wait for
a network service.

- Use `caller` to bind verified evidence to one control call or connected
  view. A connection ID only identifies the call site. Return `None` if
  you cannot verify who made the request.
- Use `authority` to load the project policy and separate Moon-Lander
  access providers for the owner and worker. Keep the worker's identity
  separate from the person who granted it rights.
- Use `worktree` to select a registered folder for the run. Use `permit`
  for each file root. Return true from `first` only when durable records
  prove the subscription is new. Lost records require reconciliation.
- Use `facts` for current health, checks and artifact status. The server
  checks the committed stage and step again at dispatch. Use `continuity`
  to prove how long a condition has held across a gap.
- Use `binding` for the action limits, disclosure scope, input digest and
  expiry. Register the permitted implementations in `providers`. The
  worker asks for a receipt after an interrupted start.

## Choose how an action starts

The workflow and host can impose stricter limits. Every start still needs
current permission on the run, trigger and destination.

| Work | Default | What to expect |
| --- | --- | --- |
| Trusted read-only check or local action item | Automatic | The worker can start after the rights check. |
| Budgeted read-only delivery verdict | Automatic | The model and turn limits still apply. |
| Other read-only review | Notify | The journal records a notice without creating an approval request. |
| Open an issue or write to the workspace | Approval required | Review one request or grant a specific exception in advance. |
| Prohibited action | Prohibited | An approval cannot permit the action. |

## Choose one approval or a pre-authorization

- **One approval** covers the reviewed action, worker, inputs and revisions.
  The first valid answer wins. The server consumes the approval when it
  records the start. A changed issue body needs a new review.
- **Pre-authorization** lets a worker repeat a bounded action on the selected
  run. Only the verified owner with delegation rights can issue it. Set an
  expiry within the owner's authority. A recipient cannot delegate it again.

Revoke the exception to require a fresh decision on later work. If you also
remove the worker's right to open issues, the server refuses the action.
Revocation leaves work that already started in progress.

## Verify a decision after restart

For example, queue an issue, remove the worker's right and restart the
worker. Check the restricted audit history for the request and run. Expect
a refusal and no new issue. If the policy service is unavailable, expect
an indeterminate result and no provider call.

The audit identifies the operation, time, rule revision, decision and safe
reason. It uses opaque references for the actor, grantor and resource.
Keep file contents, credentials and provider claims out of the record.

## Link a document in history

Use `packet` to return the document the caller can read now for the exact
request and reference. Return `None` when access changes. History shows
a link only for a registered workspace and a unique step and role in the
reading packet. It includes a digest of the path and omits the source text.

## Next steps

See [Trigger sources](trigger-sources.md) for recovery after missed scans
and [Recover a trigger action](trigger-execution.md) for provider receipts.
To compare attempts, [check the evidence for a workflow change](improvement-evidence.md).
