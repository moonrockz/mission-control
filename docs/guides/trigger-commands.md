---
title: Inspect a trigger and decide a request
summary: Find the rule pinned to a run, review a pending decision and retry a command safely.
status: proposed
---
# Inspect a trigger and decide a request

A budget review can ask you a question or request permission to act. Check
the run and the pinned rule before you answer. A trigger can have different
revisions on two branches.

These commands require a server with an authenticated trigger session.
Ask the host operator to [configure the server](trigger-authorization.md)
for your project. An older server or one without a session returns an error.

Use [`mission-control improve`](improvement-workbench.md) to review
evidence, preview a trial and inspect each run after a change.

## Find the rule

Run the commands from the project folder. You can also pass a project as
the last argument. Replace the capitalized values with the references
from your results.

```text
mission-control trigger list
mission-control trigger show KEY --run RUN_ID
mission-control trigger history --rule KEY --run RUN_ID
```

Compare the declared policy with the effective one. A host can require
approval even when the file says `automatic`. The list shows your access,
the latest visible result and the next known due time in UTC. The history
orders decisions as the server recorded them, even when times match.
An input or output reference identifies evidence without exposing the file
or provider response.

The list gives you the run ID, qualified key, revision and pause state.
Use the full key so two nested workflows with the same local rule name
stay distinct. If a key matches more than one run, select one with
`--run`. History requires audit access.

## Preview a match

Use `--dry-run` to check the current observation without queuing work.
The reply shows whether the source matched, whether the conditions held,
the operation, the policy and the required and missing rights.

```text
mission-control trigger evaluate KEY --run RUN_ID --revision REVISION --dry-run
```

To try a budget crossing, add `--sample` and pass this JSON as one argument.

```json
{"stage":"review","event":"CommitBudget"}
```

A missing fact can leave a condition unknown. A preview gives no
permission to act. To queue a real observation, remove both `--sample` and
`--dry-run`. The server uses its own observation and returns the same
request ID for a repeated evaluation of that occurrence.

## Review and save a file edit

Use the workspace ID and project ID of the branch you want to edit. Pass
the draft below as one JSON argument. Replace the example IDs, file and
workflow with yours. The file must already belong to the selected layer.

```json
{
  "workspace": {
    "project": "urn:mc:proj:docs",
    "workspace": "urn:mc:ws:main-89abcdef"
  },
  "workflow": "build",
  "file": ".mission-control/workflows/build.yaml",
  "policy_root": false,
  "create": true,
  "definition": "id: lint\non: {event: run.started}\naction: {kind: run_check, check: lint}\npolicy: automatic"
}
```

Set `create` to `false` to replace a declaration with the same ID.
Set `policy_root` to `true` only for a pack selected by the project policy.

```text
mission-control trigger preview --draft DRAFT
mission-control trigger save --draft DRAFT --review REVIEW --issued MS --mutation ID
```

Compare the removed and inserted lines and the effective rule before you
save. Use the exact draft, review digest and issue time from the preview.
Choose a fresh mutation ID of 64 lowercase hexadecimal digits. The review
expires in five minutes. If the file changes, keep the draft and preview
it again. Saving makes no Git commit.

## Adopt a saved change

Saving a workflow pack affects future runs. To change a running workflow,
review the new revision for that run first. Use the saved revision in both
commands. Repeat the review for each run you want to change.

```text
mission-control trigger preview KEY --run RUN_ID --revision SAVED_REVISION
```

Check the previous revision and the proposed definition. Queued requests
listed as obsolete will close. Work already in flight may still finish.
If adoption is available, use the review digest and issue time within
five minutes. Choose a fresh 64-digit lowercase hexadecimal mutation ID.

```text
mission-control trigger adopt KEY --run RUN_ID --revision SAVED_REVISION --review REVIEW --issued MS --mutation ID
```

If the run, pack layers or affected requests change, review the change
again. A lost reply is different. Retry the exact command with the same ID
to get the stored receipt.

## Decide a request

1. Run `mission-control approval list --run RUN_ID`. Check the operation,
   destination, worker and expiry. Compare the rule revision with the one
   you inspected. Leave the request pending if you cannot verify the target.
2. Copy the request ID and review digest. Choose a fresh mutation ID of
   64 lowercase hexadecimal digits. Keep that ID until you get a reply.
3. Run the command below. Substitute `reject` for `approve` to refuse the
   request. The first valid decision wins.

```text
mission-control approval approve KEY --run RUN_ID --revision REVISION --request REQUEST --review REVIEW --mutation ID
```

A question needs a response, separate from permission to start work.
Use `mission-control action list` and `mission-control action show REQUEST`
to read the pending item. Send the response to that exact request.

```text
mission-control action respond KEY --request REQUEST --answer "Split the change" --run RUN_ID --revision REVISION --mutation ID
```

An accepted answer leaves the pending list. You can read it in history
with audit and response permission.

## Pause a rule or revoke a grant

A pause affects the qualified rule across its live runs. Work already
started can finish. Use `resume` with a new mutation ID to lift the pause.

```text
mission-control trigger pause KEY --run RUN_ID --revision REVISION --mutation ID
```

For owner pre-authorization, use `grant` with the same selection, a new ID
and `--expires MS` in Unix milliseconds. Keep the returned grant reference.
Use `revoke` with a new ID and `--grant REFERENCE` to withdraw that exception.

## Retry a lost reply

Repeat the exact command with the same mutation ID. With current read
permission you get the original receipt, even after a restart. Changing the
request while reusing the ID causes a conflict. A retry cannot restore a
revoked grant.

Add `--format jsonl` to read versioned `trigger.entry`, `trigger.edit`
or `trigger.receipt` records. Check the exit code before using the result. Invalid arguments
exit with 2. A refusal or an unavailable server exits with 1 and writes a
diagnostic to standard error.

## Next steps

See [Trigger authorization](trigger-authorization.md) for owner limits and
[Recover a trigger action](trigger-execution.md) for uncertain outcomes.
